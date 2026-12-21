# Freight platform for SHP02 Nordic Home

Kusuma · Cloud Computing and Data Architectures · SRH University Hamburg · winter 2026

Nordic Home is an ocean-only furniture chain that plans store openings around container arrivals. In the workshops I built and measured the full reference platform. For Nordic Home I run a much lighter design: Pub/Sub straight into BigQuery, a 15-minute clean-up step, and nothing that bills by the hour. All of it is one Terraform folder, [`platform/`](platform/). For the evolution brief I propose **v2**, the same design for 25 shippers.

| Target | Nordic Home needs | My design ([`platform/`](platform/)) | v2 for 25 shippers |
|---|---|---|---|
| Freshness | Data at most **1 hour** old | Measured: events in BigQuery in **111 s** (p95). By design the clean table is refreshed every **15 minutes**, so at most about 17 minutes old, once the schedule deploys (see below); alerts at 30 minutes | Same path, per shipper |
| Reliability | **75% on time** on every lane | Measured: 3 of 4 lanes miss it because of the carriers, not the data ([metrics.md](docs/metrics.md)) | Daily arrival predictions and frozen quarterly scorecards |
| Budget | **$90 a month**, list price, no credits | About **$15 a month** (the workshop platform would be about $333) | About **$131 a month for all 25**, $5.25 per shipper against $45 |
| Staying up | 99.5% (new in the brief) | Managed, multi-zone services only | Survives a zone; a region loss costs at most about 25 minutes of data |

All costs are list prices with no free tier and no credits ([cost-estimate.md](docs/cost-estimate.md)).

## Where to find everything

| What | Where |
|---|---|
| Report (sections 1 to 5) | [docs/report.md](docs/report.md) · [Word version to download](docs/report.docx) |
| My design, diagram and details | [docs/architecture/platform.md](docs/architecture/platform.md) |
| v2 for 25 shippers | [docs/architecture/v2.md](docs/architecture/v2.md) · [picture](docs/architecture/v2.png) |
| Decisions (ADRs) | [001 Lambda](docs/adr/001-processing-pattern.md) · [002 BigQuery, not Databricks](docs/adr/002-bigquery-not-databricks.md) · [003 25 shippers, one set of tables](docs/adr/003-multi-tenant-data.md) · [004 managed services for 99.5%](docs/adr/004-serverless-for-availability.md) · [005 environments and CI](docs/adr/005-environments-and-pipeline.md) · [006 shipper API](docs/adr/006-shipper-api.md) · [007 market benchmark](docs/adr/007-market-benchmark.md) · [008 arrival predictions](docs/adr/008-arrival-predictions.md) · [009 frozen scorecards](docs/adr/009-frozen-scorecards.md) |
| Cost now and at 25 shippers | [docs/cost-estimate.md](docs/cost-estimate.md) |
| Board questions: data separation, 30% over budget | [docs/board-answers.md](docs/board-answers.md) |
| What changes for v2, and moving there without losing data | [impact.md](docs/redesign/impact.md) · [migration-plan.md](docs/redesign/migration-plan.md) |
| When an alert fires | [docs/runbook.md](docs/runbook.md) |
| Prompts I used | [project/prompts](project/prompts/README.md) |
| Board presentation and evidence screenshots | [slides](project/presentation/nordic-home-board_Kusuma.pptx) · [screenshots](project/presentation/nordic-home-evidence-screenshots.docx) |
| The course itself (schedule, sessions, brief) | [COURSE_OVERVIEW.md](COURSE_OVERVIEW.md) · [sessions/](sessions/) · [project/](project/) |

## Monitoring: how I would hear that the platform is stale

My launch customer is Nordic Home (SHP02), with a freshness target of 1 hour. Two alert policies in Cloud Monitoring (Terraform in `platform/`) email me at **30 minutes**, half of the target, so I hear before the customer does:

- **Events are waiting:** the oldest unread event in the subscription `ocean-events-to-bigquery` is older than 30 minutes (BigQuery isn't taking them).
- **Nothing is arriving:** no ocean events were published to `ocean-events` for 30 minutes. The first alert can't see this, because with no messages there is no backlog.

Each email says what to check first, and [docs/runbook.md](docs/runbook.md) has the steps. `platform/sql/freshness.sql` shows how old the newest event is. A budget of $90 per month emails me at 50% and 90% and when the forecast passes 100%.

## My platform for Nordic Home (SHP02)

**What it does:** Nordic Home is an ocean-only furniture chain that plans store openings around container arrivals. The platform gives its ops team a live view of shipment status (no more than 1 hour old) and a late-shipment view of lanes below 75% on time, and gives its executives spend and carrier reliability. Targets: freshness 1 hour, 75% on time on every lane, budget $90 a month at full list price, with no free tier and no credits.

**My design** ([ADR 001](docs/adr/001-processing-pattern.md), details in [docs/architecture/platform.md](docs/architecture/platform.md)):

```mermaid
flowchart LR
  subgraph speed["Speed layer (near-live, target: under 1 hour)"]
    events["Ocean shipment events"] --> broker["Pub/Sub<br/>ocean-events"] --> bqlive["BigQuery ocean_events_raw<br/>(Pub/Sub BigQuery subscription)"] --> clean["ocean_events_clean table<br/>(MERGE every 15 min: dedup, partner-feed fix)"] --> ops["Ops view"]
    clean --> alert["Late-shipment view<br/>(lanes below 75%)"]
  end
  subgraph batch["Batch layer (daily)"]
    files["Rate files"] --> gcs["Cloud Storage"] --> load["Daily BigQuery load<br/>(no cluster)"] --> bqcurated["BigQuery curated"] --> exec["Exec view"]
  end
```

In the workshops I built the full reference platform (Kafka on GKE, Dataflow, Dataproc) and used it to measure what Nordic Home needs. My design drops Kafka and Dataflow: they run 24/7 and would cost about $318 a month, against a $90 budget ([docs/cost-estimate.md](docs/cost-estimate.md)). It also drops Dataproc for rate files: a daily BigQuery load does the same with no cluster. The whole design is one Terraform folder, [`platform/`](platform/), at about $15 a month.

### Deploy from scratch

In Cloud Shell, region `europe-west3`. In each folder, copy `terraform.tfvars.example` to `terraform.tfvars` and fill it in, then run `terraform init` and `terraform apply`.

**My design needs three folders:**

| Step | Folder | What it creates |
|---|---|---|
| 1 | `sessions/01-cloud-architecture-and-gcp-fundamentals/starter` | Raw bucket |
| 2 | `sessions/02-storing-data-in-the-cloud/starter`, then `./load.sh` | BigQuery dataset `freight` and tables, a month of data |
| 3 | `platform/` | Topic `ocean-events` (7-day retention), BigQuery subscription into `ocean_events_raw` with a dead-letter topic, the clean table `ocean_events_clean` (a MERGE every 15 minutes, see the known issue below), the daily rate-file load, two freshness alerts and the $90 budget |

Then send ocean events to it, from `event-generator/` (needs `pip install -r requirements-sinks.txt`):

```bash
python3 -m generator stream --mode ocean --sink pubsub --pubsub-topic "projects/$(gcloud config get-value project)/topics/ocean-events" --duplicates 0.05
```

and check freshness with `bq query --use_legacy_sql=false < platform/sql/freshness.sql`.

**Known issue:** in my test on 16 December, Terraform could not create the 15-minute MERGE schedule, because the BigQuery Data Transfer Service needs a service account to run it. Until `service_account_name` is added to the transfer config, run `platform/sql/ocean_events_clean.sql` by hand in BigQuery (report, section 3).

**Workshop only, not part of my design** (kept as the record of what I built and measured):

| Folder | What it creates | Why it's not in my design |
|---|---|---|
| `sessions/04-docker-and-kubernetes-on-gke/starter` | GKE cluster, node pool, Artifact Registry | Bills every hour ([ADR 001](docs/adr/001-processing-pattern.md)) |
| `sessions/05-kafka-on-gke/starter` | Kafka on GKE (Strimzi) | Pub/Sub replaces it |
| `sessions/06-pub-sub-and-app-engine/starter` | Air topic, air BigQuery subscription, App Engine webhook | Air only; Nordic Home ships by sea |
| `sessions/07-dataflow/starter` | Dataflow streaming job, archive bucket | The BigQuery subscription replaces it |
| `sessions/08-spark-on-dataproc/starter` | Dataproc batch job, reliability table | The daily BigQuery load replaces it |
| `sessions/10-production-readiness-and-project-lab/starter` | Air-events alert, dashboard, budget | `platform/` replaces it: don't apply both, or you get two budgets |

### Switch it off

1. Drain any Dataflow job: `gcloud dataflow jobs drain <JOB_ID> --region europe-west3` (drain finishes the work in flight; cancel would lose it).
2. Remove everything with `terraform destroy` in each folder, in reverse order: `platform/`, then 10, 08, 07, 06, 04, 02, 01. Scaling GKE to zero is not enough: the cluster fee ($0.10 an hour, about $73 a month) keeps running while the cluster exists.
3. Check nothing is left: `gcloud dataflow jobs list --region europe-west3 --status=active` and `gcloud dataproc clusters list --region europe-west3` both print nothing, and **Kubernetes Engine → Clusters** is empty.

### Not in Terraform, and why

- **Kafka inside GKE:** installed with Strimzi YAML and `kubectl` (`sessions/05-kafka-on-gke/starter/kafka/`), because Kafka runs inside the cluster, not as a Google Cloud resource.
- **Dataflow and Dataproc jobs:** started by scripts (`run-on-dataflow.sh`, `run-batch.sh`), because they are jobs that run and stop, not resources that stay.
- **App Engine webhook:** deployed from `sessions/06-pub-sub-and-app-engine/starter/app/` as in the Session 6 workshop.
- **Databricks Free Edition workspace:** set up in the browser (`setup/databricks.md`); it is outside Google Cloud.
- **The Google Cloud project and billing account:** created once in the console (`setup/gcp.md`).
