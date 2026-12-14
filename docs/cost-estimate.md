# Cost estimate

Launch customer: Nordic Home (budget **$90 per month**)

**Rule for this estimate:** the company has no free trial, no credits and no free tier. Every service is counted at its full list price. I treat EUR and USD as roughly equal, as the workshop says.

## What you've spent so far

From **Billing -> Reports**: project cc-kusuma, 16 November to 10 December 2026, grouped by **Service**, with credits and other savings unticked (Usage cost column).

| Service | Spent so far | What it was |
|---|---|---|
| Compute Engine | EUR 13.68 | VMs for the GKE nodes and the Dataproc clusters (Dataproc VMs are billed here) |
| Kubernetes Engine | EUR 36.18 | The GKE cluster fee ($0.10 an hour), charged even while the cluster was scaled to zero |
| Dataflow | EUR 3.91 | The streaming pipeline while it was running |
| Dataproc | EUR 0.00 | No separate line: its VMs are under Compute Engine |
| BigQuery | EUR 0.02 | The reliability tables and a few queries |
| Cloud Storage | EUR 0.72 | The raw event archive |
| Pub/Sub | EUR 0.00 | Small message volume |
| App Engine | EUR 0.00 | Not used |
| Networking | EUR 3.89 | Traffic out of the cluster and the pipeline |
| Cloud Monitoring | EUR 0.81 | Metrics, dashboard and alert |
| **Total** | **EUR 59.21** | About 3.5 weeks, with everything scaled to zero after each session (the cluster fee still ran) |

With no free tier and no credits, **EUR 59.21 is the real cost**. It is not the EUR 19.14 that was left after free-tier savings.

## What the workshop platform would cost for a month in production

A launch customer platform does not stop, so this counts every hour of a 30-day month (730 hours), at list prices. I assumed 1 e2-standard-4 node for GKE (the Session 4 default) and 1 e2-standard-2 streaming Dataflow worker (the Session 7 script).

| Part of the platform | What runs | Per month |
|---|---|---|
| GKE cluster fee | $0.10 per hour × 730 hours, with no free tier to cover it | about $73 |
| GKE node for Kafka | 1 node e2-standard-4, 730 hours, plus disks | about $120 |
| Dataflow streaming job | 1 worker e2-standard-2, 730 hours | about $125 |
| Dataproc (Spark batch) | One 20-minute run a day, then the cluster is deleted | about $7 |
| BigQuery | Reliability tables and dashboard queries | about $2 |
| Cloud Storage and Pub/Sub | Small archive and low message volume | about $1 |
| Networking and Monitoring | Traffic, metrics, dashboard, alert | about $5 |
| **Total** | | **about $333** |

Against the budget, that is about $333 against $90, so **over by about $243** (3.7 times the budget). The two always-on parts, GKE with Kafka ($193) and Dataflow ($125), make up 95% of it.

## The platform I recommend: the simplified design from ADR 001

| Part of the platform | What runs | Per month |
|---|---|---|
| Pub/Sub | Topic, 7 days of retention, about 0.2 GB of events a month (billed at the 1 KB minimum per request) | about $1 |
| Pub/Sub BigQuery subscription | Writes events straight into BigQuery, with no job to run ($50 per TiB) | under $1 |
| BigQuery | Storage (a few GB) and queries for the ops view, exec view, dedup views and the daily rate-file query | about $5 |
| Rate files | Loaded into BigQuery with a load job and a scheduled query (load jobs have no charge) instead of Dataproc | about $0 |
| Cloud Storage | Raw archive (standard class) | about $1 |
| Cloud Monitoring and Logging | Alert on oldest unacked message, dashboard, budget | about $3 |
| Networking | Dashboard traffic | about $3 |
| **Total** | | **about $15** |

- About **$15 against $90**: well inside the budget, with room for growth.
- Freshness: a BigQuery subscription makes events queryable within seconds, against a 1-hour target.
- What Nordic Home loses: second-by-second windowed results (it doesn't ask for them) and Kafka replay. Pub/Sub seek (7 days of retention) and the raw archive in Cloud Storage still let me reprocess.
- If I keep Dataproc for the rate files instead of a BigQuery load job, add about $7: still about $22.

## Note on the budget alert

On 10 December at 17:43 the budget "Freight platform" (EUR 45 for December, created with Terraform in Session 10) sent two emails: "50% of budget reached" and "100% of budget expected to be reached". The budget is now $90: `platform/` sets the Terraform budget to 90 (in the billing account's currency) and keeps the 50%, 90% and 100% forecast thresholds. A budget only sends emails; it never stops anything, so I still switch the workshop resources off myself.

Prices are list prices from the Google Cloud pricing pages (December 2026). Check them in the [pricing calculator](https://cloud.google.com/products/calculator).

## Cost at 25 shippers (the redesign)

From the evolution brief: the average cost **per shipper** may be at most **half of Nordic Home's budget: $45 per month**, so $1,125 a month for all 25. Same rule as above: list prices, no free tier, no credits. Design in [architecture/v2.md](architecture/v2.md).

Volume assumption: about four times today's events (the brief), roughly 1 GB of events a month for all 25 shippers. Kafka, GKE, Dataflow and Dataproc are gone ([ADR 004](adr/004-serverless-for-availability.md)), so nothing runs 24/7 on a VM.

| Part | Shared or per shipper | Per month, all 25 | Per shipper |
|---|---|---|---|
| Pub/Sub topic, global endpoint, 7 days of retention | Per shipper (grows with events) | $2 | $0.08 |
| 1 BigQuery subscription + 25 Cloud Storage subscriptions ($50/TiB) | Per shipper | $2 | $0.08 |
| BigQuery storage (raw and curated, 2 days of time travel) | Per shipper | $1 | $0.04 |
| BigQuery queries: ops and exec views, dedup views, rate files, scorecards (about 4 TiB at $6.25/TiB) | Per shipper | $25 | $1.00 |
| Raw archive: dual-region bucket, turbo replication, file writes | Per shipper | $8 | $0.32 |
| Shipper API: API Gateway, Cloud Run, BigQuery behind a 5-minute cache ([ADR 006](adr/006-shipper-api.md)) | Per shipper (grows with calls) | $18 | $0.72 |
| Networking out (API and dashboards) | Per shipper | $10 | $0.40 |
| BigQuery ML for Nordic Home's predictions ([ADR 008](adr/008-arrival-predictions.md)) | Shared | $2 | $0.08 |
| Market benchmark, daily query ([ADR 007](adr/007-market-benchmark.md)) | Shared | under $1 | $0.04 |
| Cloud Monitoring, Logging, uptime checks | Shared | $10 | $0.40 |
| Artifact Registry, Secret Manager, Cloud Scheduler, Terraform state bucket | Shared | $3 | $0.12 |
| Standby region: daily copy of curated tables ([ADR 004](adr/004-serverless-for-availability.md)) | Shared | $3 | $0.12 |
| Dev environment, same stack at a small scale ([ADR 005](adr/005-environments-and-pipeline.md)) | Shared | $15 | $0.60 |
| CI/CD minutes for a private company repo | Shared | $10 | $0.40 |
| Buffer (about 20%) for growth and mistakes | Shared | $21 | $0.84 |
| **Total** | | **about $131** | **about $5.25** |

- **Against the budget:** about $5.25 per shipper against $45, so about 12% of the $1,125. One platform shared by 25 is cheaper per shipper than Nordic Home alone today (about $15 a month).
- **The 26th shipper:** only the per-shipper lines grow: $66 ÷ 25 ≈ **about $3 a month** (one more subscription and archive prefix, its events, queries, API calls and traffic). No new cluster, job or project; onboarding is one entry in `shippers.yaml` ([ADR 003](adr/003-multi-tenant-data.md)).
- **What was removed, at list price:** GKE cluster fee $73, Kafka node $120 (about $360 for three zones), Dataflow worker $125, Dataproc $7. **About $325 a month saved**, or about $565 compared with a multi-zone Kafka cluster.
- **What I'd buy with the headroom, only if a requirement needs it:** Dataflow back (about $125 a month, $5 per shipper) if a shipper needs alerts within minutes; BigQuery capacity reservations if queries grow past about $200 a month.
- **Biggest risk to this estimate:** BigQuery queries. A dashboard that scans everything on every refresh could multiply that line. Tables are partitioned by day and clustered by `shipper_id`, and the budget alert warns at 50% and 90%.
