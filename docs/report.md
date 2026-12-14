# Project report: a freight-analytics platform for Nordic Home (SHP02)

Launch customer: **SHP02 · Nordic Home**, an ocean-only furniture chain that plans store openings around container arrivals.
Targets: freshness **1 hour** · reliability **75% on time on every lane** · budget **$90 per month**.
Lanes: NLRTM → USHOU · DEHAM → USNYC · KRPUS → USLGB · SGSIN → BEANR.
All costs are at list price, with no free tier and no credits.

## 1. Architecture and why

The platform has two sources that behave differently: shipment events arrive all the time, and carrier rate files arrive once a day. So I kept two paths (a simplified Lambda design, [ADR 001](adr/001-processing-pattern.md), diagram in [architecture/platform.md](architecture/platform.md)):

- **Speed path:** shipment events → Pub/Sub → BigQuery subscription → BigQuery live table → ops view, plus a late-shipment view that highlights lanes under 75%.
- **Batch path:** rate files → Cloud Storage → daily job → curated BigQuery tables → exec view.

In the workshops I also built the full reference platform (Kafka on GKE, Dataflow, Dataproc, Databricks), and I used it to measure what Nordic Home actually needs. A 1-hour freshness target doesn't need stream processing, and the delays that matter are measured in tens of hours, so the simplest design that meets the target is the right one for this customer.

## 2. Service choices and tradeoffs

| Choice | Instead of | Why | What I give up |
|---|---|---|---|
| Pub/Sub | Kafka on GKE | Managed, multi-zone, bills per message. Kafka needs a cluster that bills every hour (about $193 a month with the cluster fee) and that I operate myself. | Kafka's long replay. Pub/Sub seek over 7 days and the raw archive cover reprocessing. |
| Pub/Sub BigQuery subscription | Dataflow streaming | No job to run; events are in BigQuery within seconds. A 24/7 Dataflow worker is about $125 a month. | In-flight windowing and enrichment; cleaning and dedup move into BigQuery SQL. |
| BigQuery as the serving layer ([ADR 002](adr/002-bigquery-not-databricks.md)) | A lakehouse on Databricks | Data is small (about 144,000 events, 6 MB), serverless, and where dashboards read. | Delta time travel; BigQuery time travel (up to 7 days) partly replaces it. |
| Dataproc on a schedule for rate files | A Dataproc cluster that stays up | The cluster is created for the daily job and deleted afterwards, so I pay for about 20 minutes a day (about $7 a month). | A BigQuery load job and scheduled query would be cheaper still (load jobs have no charge), but I'd lose Spark if rate files ever need heavy processing. |
| Terraform, GitHub Actions CI, Cloud Monitoring | Clicking in the console | Repeatable, reviewed, and I hear about problems before the customer does. | More setup up front. |

## 3. What I tried, what failed, what I changed

- **Duplicates (Session 6):** 623 messages but only 583 distinct `event_id`s. Pub/Sub gives each duplicate its own message ID, so it can't detect them. **Change:** every consumer deduplicates on `event_id`.
- **Kafka broker failure (Session 5):** deleting a broker kept writes working, because 2 of 3 replicas stayed in sync (`min.insync.replicas=2`), and the broker rejoined by itself. It showed Kafka can survive failures, but also how much there is to operate.
- **Dataflow (Session 7):** measured 2 seconds behind, against a 1-hour target, while billing every hour. The raw archive had about 1,426 tiny files, which is slow for Spark. **Change:** I would not run Dataflow 24/7 for this customer.
- **Lambda vs Kappa (Session 8):** both paths matched on every carrier and date, except a batch-only row of 81 arrivals with no carrier.
- **Lakehouse (Session 9):** those 81 arrivals came from a partner feed using `carrier_code` and `occurred_at`. One `COALESCE` in the silver layer fixed the schema drift and put them under the right carriers. **Change:** that cleaning rule goes into the BigQuery view.
- **CI (Session 10):** a badly formatted Terraform change failed `terraform fmt -check`; I fixed it before merging. The budget alert fired on 10 December: the workshop platform, left on, would cost far more than the budget.

## 4. Meeting the targets: freshness, reliability, budget

| Target | Result | Met? |
|---|---|---|
| Freshness: 1 hour | Measured 2 seconds behind in `live_events` (Session 7). A BigQuery subscription is also seconds. An alert fires at 30 minutes, half the target. | Yes |
| Reliability: 75% on time on every lane | SGSIN → BEANR 100%. NLRTM → USHOU 63.2%, DEHAM → USNYC 63.3%, KRPUS → USLGB 45.7% ([metrics.md](metrics.md)). | No, on 3 of 4 lanes |
| Budget: $90 a month | Workshop platform about $333 a month; recommended design about $15 a month ([cost-estimate.md](cost-estimate.md)). | Yes, with the recommended design |

**Reliability is a carrier problem, not a data problem.** Average delays on the failing lanes are 42 to 55 hours, so a faster pipeline doesn't help. What the platform can do is show it clearly: on KRPUS → USLGB, carrier NWL had 0% on time over 9 shipments, and HRZ, which carries most of the volume, reached 61.9%. The Session 9 model shows the carrier explains delays (accuracy 0.735 with the carrier, against 0.551 for always saying "on time"). My recommendation to Nordic Home is to move volume away from NWL on that lane and use the late-shipment view to plan openings with a buffer.

## 5. The redesign

The evolution brief turns the platform into a product for 25 shippers, at an average of **$45 per shipper per month** ($1,125 for the platform), with 99.5% availability, a bigger team, a shipper API and a market benchmark. Nordic Home adds two requirements: daily arrival predictions with their accuracy, and quarterly carrier scorecards that never change once sent. Diagram: [architecture/v2.md](architecture/v2.md). Impact of each requirement: [redesign/impact.md](redesign/impact.md).

**Main changes**
- **Managed, multi-zone services only** ([ADR 004](adr/004-serverless-for-availability.md)): Kafka, GKE and Dataflow are removed, so a zone failure doesn't stop anything. A dual-region archive with turbo replication limits a region loss to about 25 minutes of data; recovery in the second region with the same Terraform takes about 2 hours.
- **One set of tables, separated by `shipper_id`** ([ADR 003](adr/003-multi-tenant-data.md)): row-level security in BigQuery, an archive prefix per shipper so deleting a shipper is a prefix delete plus a `DELETE`, and onboarding by adding one line to `shippers.yaml`.
- **Dev and prod, every change through a pull request and a pipeline** ([ADR 005](adr/005-environments-and-pipeline.md)), Terraform state in a bucket, and a [runbook](runbook.md) so anyone on call knows what to check.
- **Shipper API** ([ADR 006](adr/006-shipper-api.md)): API Gateway with authentication and a quota per shipper, Cloud Run, and a 5-minute cache so heavy use by one shipper can't slow the others or run up the BigQuery bill.
- **Market benchmark** ([ADR 007](adr/007-market-benchmark.md)): daily, only for lanes and carriers with at least 5 shippers and no shipper over 50%, compared against the other shippers only.
- **Nordic Home** ([ADR 008](adr/008-arrival-predictions.md), [ADR 009](adr/009-frozen-scorecards.md)): BigQuery ML predictions each morning with last month's error per lane, and scorecards frozen as snapshots that can be rebuilt exactly using an event-time cutoff.

**Cost** ([cost-estimate.md, "Cost at 25 shippers"](cost-estimate.md)): about **$131 a month** including a 20% buffer, so about **$5.25 per shipper** against $45. The 26th shipper adds about $3 a month.

**Migration** ([redesign/migration-plan.md](redesign/migration-plan.md)): the old and new paths run side by side, with counts compared every day, before anything is switched off. Dataflow is drained, not cancelled, and Kafka keeps 30 days of retention as a safety net.

**Priorities:** data separation, deletion, environments and removing GKE come first, because mistakes there can't be undone. The benchmark comes last, because most lanes won't have 5 shippers until onboarding is well along. I push back on one point: a full region loss would use about half of a month's 99.5% allowance, so I'd promise the recovery time, not that a region loss stays inside the allowance.
