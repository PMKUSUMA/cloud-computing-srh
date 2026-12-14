# Cloud Computing and Data Architectures — SRH Hamburg, Winter 2026

Over five weeks you build a freight-analytics data platform on Google Cloud, layer by layer, then redesign it and defend it at an architecture board.

Sessions run 16:30–19:00 in seminar room 1.4.

## Start here
1. Read the [course overview](COURSE_OVERVIEW.md)
2. [Set up Google Cloud](setup/gcp.md)
3. [Set up Databricks Free Edition](setup/databricks.md)
4. Fork this repo in session 3: your fork holds your own project, and it's what you hand in.

## Schedule
| # | Date | Session |
|---|---|---|
| 01 | 2026-11-16 | [Cloud architecture and GCP fundamentals](sessions/01-cloud-architecture-and-gcp-fundamentals) |
| 02 | 2026-11-18 | [Storing data in the cloud](sessions/02-storing-data-in-the-cloud) |
| 03 | 2026-11-20 | [Batch, streams and architecture patterns](sessions/03-batch-streams-and-architecture-patterns) |
| 04 | 2026-11-23 | [Docker and Kubernetes on GKE](sessions/04-docker-and-kubernetes-on-gke) |
| 05 | 2026-11-25 | [Kafka on GKE](sessions/05-kafka-on-gke) |
| 06 | 2026-11-30 | [Pub/Sub and App Engine](sessions/06-pub-sub-and-app-engine) |
| 07 | 2026-12-02 | [Dataflow](sessions/07-dataflow) |
| 08 | 2026-12-03 | [Spark on Dataproc](sessions/08-spark-on-dataproc) |
| 09 | 2026-12-04 | [Databricks](sessions/09-databricks) |
| 10 | 2026-12-09 | [Production readiness and project lab](sessions/10-production-readiness-and-project-lab) |
| 11 | 2026-12-10 | [Evolution brief](sessions/11-evolution-brief) |
| 12 | 2026-12-11 | [Redesign lab](sessions/12-redesign-lab) |
| 13 | 2026-12-14 | [AI foundations and project lab](sessions/13-ai-foundations-and-project-lab) |
| 14 | 2026-12-16 | [Architecture board: shippers 1-3](sessions/14-architecture-board-shippers-1-3) |
| 15 | 2026-12-18 | [Architecture board: shippers 4-7](sessions/15-architecture-board-shippers-4-7) |

## Repo layout
- `setup/` — account setup guides
- `sessions/` — one folder per session: slides, workshop, starter code, notes
- `project/` — brief, report template, marking criteria
- `architecture/` — reference architecture
- `event-generator/` — the shipment event generator used from session 2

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
    events["Ocean shipment events"] --> broker["Pub/Sub<br/>ocean-events"] --> bqlive["BigQuery ocean_events_raw<br/>(Pub/Sub BigQuery subscription)"] --> clean["ocean_events_clean view<br/>(dedup, partner-feed fix)"] --> ops["Ops view"]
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
| 3 | `platform/` | Topic `ocean-events` (7-day retention), BigQuery subscription into `ocean_events_raw` with a dead-letter topic, the clean view `ocean_events_clean`, the daily rate-file load, two freshness alerts and the $90 budget |

Then send ocean events to it, from `event-generator/` (needs `pip install -r requirements-sinks.txt`):

```bash
python3 -m generator stream --mode ocean --sink pubsub --pubsub-topic "projects/$(gcloud config get-value project)/topics/ocean-events" --duplicates 0.05
```

and check freshness with `bq query --use_legacy_sql=false < platform/sql/freshness.sql`.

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
