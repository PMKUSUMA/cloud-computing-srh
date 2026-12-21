# Project report: a freight-analytics platform for Nordic Home (SHP02)

Launch customer: **SHP02 · Nordic Home**, an ocean-only furniture chain that plans store openings around container arrivals.
Targets: freshness **1 hour** · reliability **75% on time on every lane** · budget **$90 per month**.
Lanes: NLRTM → USHOU · DEHAM → USNYC · KRPUS → USLGB · SGSIN → BEANR.
All costs are at list price, with no free tier and no credits.

## 1. Architecture and why

The platform has two sources that behave differently: shipment events arrive all the time, and carrier rate files arrive once a day. So I kept two paths (a simplified Lambda design, [ADR 001](adr/001-processing-pattern.md), diagram in [architecture/platform.md](architecture/platform.md)):

- **Speed path:** ocean events → Pub/Sub topic `ocean-events` → BigQuery subscription → `ocean_events_raw` → every 15 minutes a MERGE into the clean table (dedup on `event_id`, partner-feed fix) → ops view, plus a late-shipment view that highlights lanes under 75%.
- **Batch path:** rate files → Cloud Storage → daily BigQuery load (no cluster) → curated BigQuery tables → exec view.

All of it is one Terraform folder, `platform/`, with a dead-letter topic and two freshness alerts.

In the workshops I also built the full reference platform (Kafka on GKE, Dataflow, Dataproc, Databricks), and I used it to measure what Nordic Home actually needs. A 1-hour freshness target doesn't need stream processing, and the delays that matter are measured in tens of hours, so the simplest design that meets the target is the right one for this customer.

## 2. Service choices and tradeoffs

| Choice | Instead of | Why | What I give up |
|---|---|---|---|
| Pub/Sub | Kafka on GKE | Managed, multi-zone, bills per message. Kafka needs a cluster that bills every hour (about $193 a month with the cluster fee) and that I operate myself. | Kafka's long replay. Pub/Sub seek over 7 days and the raw archive cover reprocessing. |
| Pub/Sub BigQuery subscription | Dataflow streaming | No job to run; events are in BigQuery within about 2 minutes (111 s at p95, measured). A 24/7 Dataflow worker is about $125 a month. | In-flight windowing and enrichment; cleaning and dedup move into BigQuery SQL. |
| BigQuery as the serving layer ([ADR 002](adr/002-bigquery-not-databricks.md)) | A lakehouse on Databricks | Data is small (about 144,000 events, 6 MB), serverless, and where dashboards read. | Delta time travel; BigQuery time travel (up to 7 days) partly replaces it. |
| Daily BigQuery load for rate files | Dataproc on a schedule (Session 8) | Rate files are a few MB a day. Load jobs have no charge and no cluster to start; Dataproc for 20 minutes a day is about $7 a month. | Spark, if rate files ever need heavy processing. |
| Terraform, GitHub Actions CI, Cloud Monitoring | Clicking in the console | Repeatable, reviewed, and I hear about problems before the customer does. | More setup up front. |

## 3. What I tried, what failed, what I changed

- **Duplicates (Session 6):** 623 messages but only 583 distinct `event_id`s. Pub/Sub gives each duplicate its own message ID, so it can't detect them. **Change:** the clean table keeps the first copy of each `event_id` (`platform/sql/ocean_events_clean.sql`).
- **Kafka broker failure (Session 5):** deleting a broker kept writes working, because 2 of 3 replicas stayed in sync (`min.insync.replicas=2`), and the broker rejoined by itself. It showed Kafka can survive failures, but also how much there is to operate.
- **Dataflow (Session 7):** measured 2 seconds behind, against a 1-hour target, while billing every hour. The raw archive had about 1,426 tiny files, which is slow for Spark. **Change:** I would not run Dataflow 24/7 for this customer.
- **Lambda vs Kappa (Session 8):** both paths matched on every carrier and date, except a batch-only row of 81 arrivals with no carrier.
- **Lakehouse (Session 9):** those 81 arrivals came from a partner feed using `carrier_code` and `occurred_at`. One `COALESCE` in the silver layer fixed the schema drift and put them under the right carriers. **Change:** the same `COALESCE` is in the clean table's MERGE.
- **CI (Session 10):** a badly formatted Terraform change failed `terraform fmt -check`; I fixed it before merging. The budget alert fired on 10 December: the workshop platform, left on, would cost far more than the budget.
- **Freshness test (16 December):** two things failed. Terraform could not create the scheduled MERGE (`google_bigquery_data_transfer_config`): a credential error, because the BigQuery Data Transfer Service needs a service account to run the query. And the MERGE itself failed, because it used `new` as an alias, which is a reserved word in BigQuery. **Workaround:** I renamed the alias to `src` and ran the MERGE by hand (2,921 rows) before measuring. **Changed:** the alias is now `src` in `platform/sql/ocean_events_clean.sql`. **Still to change:** give the transfer config a `service_account_name` in Terraform.

## 4. Meeting the targets: freshness, reliability, budget

| Target | Result | Met? |
|---|---|---|
| Freshness: 1 hour | **Measured on 16 December** with `platform/sql/freshness.sql`: 2,921 events in the last hour, **111 seconds at the 95th percentile** from the event happening to it being in BigQuery. The clean table was 0 minutes behind, but that was right after I ran the MERGE by hand (see section 3), so it is the best case. With the MERGE on its 15-minute schedule the ops view would be at most about 17 minutes behind (15 + 2), but that part is designed, not measured, because the schedule did not deploy (section 3). The 2 seconds from Session 7 was the Dataflow path I replaced. Alerts fire at 30 minutes. | Yes for raw events: 111 s measured against 3,600 s. Ops view: about 17 minutes by design, once the schedule runs |
| Reliability: 75% on time (arrived ≤ 24 h after schedule) on every lane | SGSIN → BEANR 100%. NLRTM → USHOU 63.2%, DEHAM → USNYC 63.3%, KRPUS → USLGB 45.7%. Measured on all 131 October shipments with `platform/sql/on_time_per_lane.sql` ([metrics.md](metrics.md)). | No, on 3 of 4 lanes |
| Budget: $90 a month | Measured: **EUR 59.21** spent from 16 November to 10 December (Billing → Reports, credits unticked), EUR 36.18 of it the GKE cluster fee while scaled to zero. Estimated at list price, not yet billed for a full month: workshop platform about $333 a month, recommended design about $15 a month ([cost-estimate.md](cost-estimate.md)). | Workshop platform: no ($333). Recommended design: yes, by estimate ($15) |

**Reliability is a carrier problem, not a data problem.** Delays on the failing lanes average 42 to 55 hours, so a faster pipeline doesn't help, and the Session 9 model shows the carrier explains delays (accuracy 0.735, against 0.551 for always saying "on time"). NLRTM → USHOU can reach 75% if all volume goes to HRZ (77.3%), but **KRPUS → USLGB can't with today's carriers**: NWL had 0% over 9 shipments, and the best carrier with at least 5 shipments, HRZ, is at 61.9% ([metrics.md](metrics.md)). One shipment is about 3 points on a lane. I recommend moving volume from NWL to HRZ, finding a new carrier for KRPUS → USLGB, and planning store openings at least 4 days after scheduled arrival on the three failing lanes, because 75% of their containers arrived within 96 hours.

**If volume grows 10 times:** about 2 GB of events a month, or 2 million messages. Ingestion doesn't run out: Pub/Sub and the BigQuery subscription have no machines to size, and the extra volume costs well under $1 a month. What grows first is BigQuery query cost, because a query over all history costs 10 times as much. So the clean table is partitioned by day and clustered by shipper, the dedup MERGE reads only the last day, and dashboards filter on date; next I'd pre-compute the ops view every 15 minutes. Rough bill: $20 to $25 a month, against $90.

**If the bill comes in 30% over budget:** at about $15 against $90 that means something went wrong, almost always a query scanning all history on every dashboard refresh. I'd find it in `INFORMATION_SCHEMA.JOBS`, cap it with a daily BigQuery quota and "maximum bytes billed", and pre-compute the ops view. Only if that isn't enough would I run the MERGE every 30 minutes instead of 15, which is still inside the 1-hour target; Nordic Home would lose some freshness margin, not data. I wouldn't cut the dedup, the alerts or the raw archive ([board-answers.md](board-answers.md)).

## 5. The redesign

The evolution brief turns the platform into a product for 25 shippers, at an average of **$45 per shipper per month** ($1,125 for the platform), with 99.5% availability, a bigger team, a shipper API and a market benchmark. Nordic Home adds two requirements: daily arrival predictions with their accuracy, and quarterly carrier scorecards that never change once sent. Diagram: [architecture/v2.md](architecture/v2.md). Impact of each requirement: [redesign/impact.md](redesign/impact.md).

**Main changes**
- **Processing pattern stays simplified Lambda** (no new ADR, because [ADR 001](adr/001-processing-pattern.md) still holds): one speed path for events, scheduled batch jobs for rate files, predictions, the benchmark and scorecards. Rejected: Kappa, which would need a 24/7 stream job (about $125 a month) for outputs that are only needed daily or quarterly.
- **Managed, multi-zone services only** ([ADR 004](adr/004-serverless-for-availability.md)): Kafka, GKE and Dataflow are removed, so a zone failure doesn't stop anything. Rejected: a regional GKE cluster for Kafka (about $560 a month) and a hot copy in a second region (double the cost). A dual-region archive with turbo replication limits a region loss to about 25 minutes of data; recovery in the second region with the same Terraform takes about 2 hours.
- **One set of tables, separated by `shipper_id`** ([ADR 003](adr/003-multi-tenant-data.md)): row-level security in BigQuery, an archive prefix per shipper so deleting a shipper is a prefix delete plus a `DELETE`, and onboarding by adding one line to `shippers.yaml`. Rejected: one project per shipper (25 copies of everything) and filtering only in dashboard and API code (one missing `WHERE` leaks everyone's data). Fallback if the board wants a harder wall: one dataset of authorized views per shipper ([board-answers.md](board-answers.md)).
- **Dev and prod, every change through a pull request and a pipeline** ([ADR 005](adr/005-environments-and-pipeline.md)), Terraform state in a bucket, and a [runbook](runbook.md) so anyone on call knows what to check. Rejected: one project with test datasets (a test change can still break prod) and a third staging project (another copy to pay for).
- **Shipper API** ([ADR 006](adr/006-shipper-api.md)): API Gateway with authentication and a quota per shipper, Cloud Run, and a 5-minute cache so heavy use by one shipper can't slow the others or run up the BigQuery bill. Rejected: direct BigQuery access for shippers (their load lands on our bill) and Apigee (priced far above the budget).
- **Market benchmark** ([ADR 007](adr/007-market-benchmark.md)): daily, only for lanes and carriers with at least 5 shippers and no shipper over 50%, compared against the other shippers only. Rejected: showing every lane (leaks on thin lanes) and random noise (hard to explain).
- **Nordic Home** ([ADR 008](adr/008-arrival-predictions.md), [ADR 009](adr/009-frozen-scorecards.md)): BigQuery ML predictions each morning with last month's error per lane, and scorecards frozen as snapshots that can be rebuilt exactly using an event-time cutoff. Rejected: Vertex AI (another service to run) and recomputing scorecards on request (late events would change them).

**Cost** ([cost-estimate.md, "Cost at 25 shippers"](cost-estimate.md)): about **$131 a month** including a 20% buffer, so about **$5.25 per shipper** against $45. The 26th shipper adds about $3 a month.

**Migration** ([redesign/migration-plan.md](redesign/migration-plan.md)): the old and new paths run side by side, with counts compared every day, before anything is switched off. Dataflow is drained, not cancelled, and Kafka keeps 30 days of retention as a safety net.

**Priorities:** data separation, deletion, environments and removing GKE come first, because mistakes there can't be undone. The benchmark comes last, because most lanes won't have 5 shippers until onboarding is well along. I push back on one point: a full region loss would use about half of a month's 99.5% allowance, so I'd promise the recovery time, not that a region loss stays inside the allowance.

### What I changed after the board

The board asked for no changes to the design. After my presentation, Shyam asked one question, and I answered it as below.

- **"Did you use Lambda or Kappa in v2, and why?"** I answered Lambda, with these reasons. v2 keeps the simplified Lambda design from [ADR 001](adr/001-processing-pattern.md). The speed path is the same: Pub/Sub straight into BigQuery through a subscription, now with `shipper_id` on every row. The batch path grows: daily rate-file loads, daily arrival predictions, the daily market benchmark and quarterly frozen scorecards all run on a schedule over BigQuery. I rejected Kappa again for v2 because its only gain is one pipeline, and the price is a 24/7 stream job (Dataflow, about $125 a month) to replay daily files and recompute scheduled outputs that no shipper needs faster than daily. Frozen scorecards also fit batch better: they are snapshots cut at a fixed event time, not a live stream result. **What I changed in the report:** the design stays the same, but my v2 diagram and section 5 didn't state the pattern, so I added it as the first line of "Main changes" above.
- **Freshness, stated more honestly.** At the board the ops-view freshness was "at most about 17 minutes". In this report I separate what I measured (111 s at p95 from event to BigQuery) from what is still only designed (the 15-minute MERGE schedule, which did not deploy because the transfer config has no service account yet).

