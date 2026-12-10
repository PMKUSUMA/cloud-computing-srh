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

The workshops switch things off at the end of each session. A launch customer platform does not stop, so this estimates it running every hour of a 30-day month (730 hours). These are estimates from list prices: I assumed 1 e2-standard-4 node for GKE (the Session 4 default) and 1 e2-standard-2 streaming Dataflow worker (the Session 7 script). GKE's free tier covers the management fee of one zonal cluster, so I count only the node and disks. Check them with the [pricing calculator](https://cloud.google.com/products/calculator).

| Part of your platform | What runs | Per month |
|---|---|---|
| GKE cluster with Kafka | 1 node e2-standard-4, 730 hours, plus disks (cluster fee covered by the free tier) | about $120 |
| Dataflow streaming job | 1 worker e2-standard-2, 730 hours | about $125 |
| Dataproc (Spark batch) | One 20-minute run a day, then the cluster is deleted | about $7 |
| BigQuery | Reliability tables and dashboard queries | about $2 |
| Cloud Storage and Pub/Sub | Small archive and low message volume | about $1 |
| Networking and Monitoring | Traffic, metrics, dashboard, alert | about $5 |
| **Total** | | **about $260** |

## Against the budget

- Total per month against the budget: about $260 against $45, so **over by about $215** (almost six times the budget). The spend so far points the same way: about EUR 59 in 3.5 weeks, with everything off most of the time, and the budget forecast email says December is on track to pass $45.
- The most expensive parts are the always-on Dataflow job and the GKE node that runs Kafka, about the same size. I need them for sub-minute freshness and for replaying events, but Nordic Home only asks for **1 hour** freshness.
- If I am over, I would change first: replace Kafka on GKE with Pub/Sub, and replace the 24/7 Dataflow job with an hourly batch run (Dataproc or a scheduled BigQuery job). That keeps freshness well inside 1 hour and brings the cost close to the budget. Nordic Home would lose second-by-second updates, which its targets do not ask for, and Kafka replay, but the raw archive in Cloud Storage still lets me reprocess.

## Note on the free tier

The spend table shows usage cost before savings (EUR 59.21). After the free tier, which covered the GKE cluster fee and networking, the real bill for 16 November to 10 December was EUR 19.14, and the trial credits covered that. The production estimate counts the GKE node but not the cluster fee, because the free tier covers one zonal cluster.

## The budget alert fired

On 10 December at 17:43 the budget "Freight platform" (EUR 45 for December, created with Terraform in Session 10) sent me two emails: "50% of budget reached" and "100% of budget expected to be reached" by the end of December. It confirms the estimate above: the workshop platform, left on, costs more than Nordic Home's budget, and the alert tells me before the month ends, not after. Budgets only send emails; they do not stop anything, so I still switch the platform off myself.
