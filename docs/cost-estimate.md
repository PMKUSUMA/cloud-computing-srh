# Cost estimate

Launch customer: Nordic Home (budget $45 per month)

## What you've spent so far

From **Billing -> Reports**: project cc-kusuma, 16 November to 10 December 2026, grouped by **Service**, credits not counted (Usage cost column). The report is in euros; I treat EUR and USD as roughly equal, as the workshop says.

| Service | Spent so far | What it was |
|---|---|---|
| Compute Engine | EUR 13.68 | VMs for the GKE nodes and the Dataproc clusters (Dataproc VMs are billed here) |
| Kubernetes Engine | EUR 36.18 | The GKE cluster that runs Kafka in the workshops |
| Dataflow | EUR 3.91 | The streaming pipeline while it was running |
| Dataproc | EUR 0.00 | No separate line: its VMs are under Compute Engine |
| BigQuery | EUR 0.02 | The reliability tables and a few queries |
| Cloud Storage | EUR 0.72 | The raw event archive |
| Pub/Sub | EUR 0.00 | Small message volume |
| App Engine | EUR 0.00 | Not used |
| Networking | EUR 3.89 | Traffic out of the cluster and the pipeline |
| Cloud Monitoring | EUR 0.81 | Metrics, dashboard and alert |
| **Total** | **EUR 59.21** | About 3.5 weeks, with everything switched off after each session. Free credits paid for all of it. |

## What it would cost for a month in production

The workshops switch things off at the end of each session. A launch customer platform does not stop, so this estimates it running every hour of a 30-day month (730 hours). These are estimates from list prices: I assumed 3 e2-standard-2 nodes for GKE and 1 streaming Dataflow worker. Check them with the [pricing calculator](https://cloud.google.com/products/calculator).

| Part of your platform | What runs | Per month |
|---|---|---|
| GKE cluster with Kafka | 3 nodes, 730 hours, plus the cluster fee | about $150 |
| Dataflow streaming job | 1 worker, 730 hours | about $120 |
| Dataproc (Spark batch) | One 20-minute run a day, then the cluster is deleted | about $7 |
| BigQuery | Reliability tables and dashboard queries | about $2 |
| Cloud Storage and Pub/Sub | Small archive and low message volume | about $1 |
| Networking and Monitoring | Traffic, metrics, dashboard, alert | about $5 |
| **Total** | | **about $285** |

## Against the budget

- Total per month against the budget: about $285 against $45, so **over by about $240** (more than six times the budget). The spend so far points the same way: about EUR 59 in 3.5 weeks, with everything off most of the time, and the budget forecast email says December is on track to pass $45.
- The most expensive part is the GKE cluster that runs Kafka, with the always-on Dataflow job second. I need them for sub-minute freshness and for replaying events, but Nordic Home only asks for **1 hour** freshness.
- If I am over, I would change first: replace Kafka on GKE with Pub/Sub, and replace the 24/7 Dataflow job with an hourly batch run (Dataproc or a scheduled BigQuery job). That keeps freshness well inside 1 hour and brings the cost close to the budget. Nordic Home would lose second-by-second updates, which its targets do not ask for, and Kafka replay, but the raw archive in Cloud Storage still lets me reprocess.
