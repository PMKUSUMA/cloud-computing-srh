# Two board questions, answered

Short answers I'd give at the architecture board, with the details behind them.

## 1. "Row-level security: what if one policy is wrong and a shipper sees another's data?"

**Short answer:** shippers never get access to the shared tables except through a row access policy, and BigQuery's default is "no rows". So a missing policy shows a shipper nothing. It doesn't show them everything. A test in CI proves it on every change. If the board still wants a harder wall, views per shipper are my fallback, and they reuse the same tables.

Why it's safe enough ([ADR 003](adr/003-multi-tenant-data.md)):

- **Deny by default.** Once a table has any row access policy, a user who matches no policy gets zero rows. A forgotten policy fails closed.
- **Generated, not hand-written.** Every shipper's group and policy comes from one line in `shippers.yaml` through Terraform `for_each`. Nobody types a `WHERE shipper_id = ...` by hand, so there's no copy-paste mistake to make.
- **Shippers read as themselves.** Dashboards and the API use the shipper's own identity, so the filter is applied by BigQuery, not by our code. Company staff use a separate admin group.
- **Tested on every pull request.** A CI test signs in as a test user of one shipper and checks it gets zero rows from another shipper. A wrong policy can't reach prod without a red build.
- **Changes only through the pipeline** ([ADR 005](adr/005-environments-and-pipeline.md)): no one edits policies in the console.

**Fallback if the board wants more:** one dataset of authorized views per shipper (`shipper_SHP02`, ...), each view filtered on `shipper_id`, and shippers get access only to their own dataset, never to the shared tables. It's the same data and the same Terraform list, so the change is small. The cost is 25 datasets of views to keep in step. A separate project per shipper (strongest wall) is only needed if a shipper asks for its own encryption keys or region.

## 2. "You are 30% over budget. What do you do?"

**Short answer:** find the line that grew, which is almost certainly BigQuery queries, cap it, and leave freshness, deduplication and the alerts alone. They are the reason the platform exists.

Context: today Nordic Home's design costs about $15 against $90, and v2 about $131 against $1,125 ([cost-estimate.md](cost-estimate.md)), so 30% over means something went wrong, not that the design is too big. The budget alert emails at 50% and 90%, and when the forecast passes 100%, so I'd see it coming mid-month.

In order:

1. **Find the cause (day 1).** Billing report by service and SKU, then `INFORMATION_SCHEMA.JOBS` for the biggest queries by user. The usual cause is a dashboard that scans all history on every refresh.
2. **Cap the runaway query (same day).** Set a custom BigQuery quota (bytes queried per day) per user and per project, and a "maximum bytes billed" on the dashboard and API queries. A bad query then fails instead of costing money.
3. **Make the common queries cheaper (this week).** Every dashboard filters on date (the tables are partitioned by day and clustered by `shipper_id`), the ops view is pre-computed every 15 minutes instead of on each refresh, and the API cache goes from 5 to 15 minutes.
4. **Trim what nobody sees (this week).** Move archive files older than 30 days to Coldline, run the dev environment only during working hours, and cut CI to plan-only on branches.
5. **Only if still over: trade a target, and say so.** Run the clean-up MERGE every 30 minutes instead of 15 (still inside the 1-hour target), or drop turbo replication on the archive (saves a few dollars, but a region loss could lose hours of data instead of about 25 minutes). This needs the customer's agreement, because it changes what we promised.

**What I would not cut:** the dedup and partner-feed fix (without them the reliability numbers are wrong), the two freshness alerts, and the raw archive (it's the only way to rebuild after a mistake).
