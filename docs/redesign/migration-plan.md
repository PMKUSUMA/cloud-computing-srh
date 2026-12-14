# Migration plan

From today's platform to the redesign ([architecture/v2.md](../architecture/v2.md)), without losing data.

**Today:** ocean events through Kafka on GKE and air events through Pub/Sub; one Dataflow job writes `freight.live_events` and the raw archive `gs://cc-kusuma-raw/events/`; Dataproc for batch; Terraform state in Cloud Shell; one project.

## Phases

| Phase | What changes | What keeps running meanwhile | How you know it worked | How you'd undo it |
|---|---|---|---|---|
| 1 | Terraform state moves to a versioned GCS bucket; dev and prod projects; pipeline with plan on pull requests and apply on merge ([ADR 005](../adr/005-environments-and-pipeline.md)) | The whole current platform, unchanged | `terraform plan` shows no changes after `terraform init -migrate-state` | Keep the old state file; point the backend back to it |
| 2 | New dual-region archive and one Cloud Storage subscription per shipper; topic retention turned on so new subscriptions can seek back | Kafka, Dataflow and the old archive | Daily count of events per shipper: new archive = old archive | Delete the new subscriptions; the old archive is untouched |
| 3 | Backfill: a one-off job copies the old archive into the new layout, split by `shipper_id`; lines with no shipper go to `quarantine/` | Everything, including the old archive | Rows per day: old = new + quarantine; checksums on a sample of files | Delete the new prefixes and run it again |
| 4 | Ocean events published to Pub/Sub **as well as** Kafka for at least 3 days (dual write); `events_raw` filled by the BigQuery subscription | Kafka and Dataflow still feed `live_events` and the dashboards | Per day and shipper: events in `events_raw` = events in `live_events` | Stop the dual write; Kafka still keeps 30 days |
| 5 | Dedup views, row-level security per shipper, history loaded from the backfilled archive; on-time per lane rebuilt with `platform/sql/on_time_per_lane.sql` | Dashboards still read the old tables | Old and new reliability tables match on every carrier and date (as in Week 3); CI test: one shipper sees zero rows of another | Drop the new tables; nothing reads them yet |
| 6 | Dashboards switch to the new tables; the old dataset becomes read-only for 30 days | Old dataset kept as a fallback | Freshness alert stays green; both dashboards show the same numbers | Point the dashboards back |
| 7 | **Drain** (not cancel) Dataflow; stop the dual write; delete GKE, Kafka and the Dataproc schedule | New path only | The last Kafka offset of each partition is in the archive; the last day's event count matches | Old Terraform is in git history; `terraform apply` brings it back (the archive holds the data) |
| 8 | New features: predictions, scorecards, then API, then benchmark | New platform | Each has its own test in CI | Each is its own Terraform module and can be turned off |
| 9 | Onboard shippers 8 to 25, one pull request each to `shippers.yaml` | Everything | That shipper's events land in its own prefix, and only its users can read them | Revert the pull request |

**Riskiest step:** phase 7, switching off Kafka and Dataflow, because events in flight could be lost. That's why the job is drained (it finishes what it has read before it stops), the dual write runs for 3 days first, and counts must match before anything is deleted.

## The data

- **What moves, and how:** history is rebuilt from the raw archive (phase 3), not copied table by table. New events arrive through Pub/Sub. Kafka's topic is not copied: Dataflow already wrote every message to the archive, and the 3-day dual write covers the switch.
- **How you check nothing was lost:** event counts per day and per shipper (old archive vs new, `live_events` vs `events_raw`), and the reliability table built both ways must match, as it did in Week 3. Partner-feed rows (`carrier_code`, `occurred_at`) are fixed with the same `COALESCE` as the Session 9 silver layer, so the 81 arrivals keep their carriers.
- **What you delete, and when:** the old GKE cluster, Kafka disks and Dataflow job in phase 7; the old dataset and archive 30 days after phase 6, once nothing has needed them. A departing shipper's data: deleted within 30 days with the runbook in [ADR 003](../adr/003-multi-tenant-data.md) (its archive prefix, its rows, its scorecards and predictions).

## Cost while you migrate

Old and new run side by side from phase 2 to phase 7, about **2 to 3 weeks**. At list price the old platform costs about $333 a month, so about $80 a week, and the new one about $131 a month at full size (less while only Nordic Home is on it). The overlap costs roughly **$160 to $240 in total**, once. Keeping it short matters: every extra week with Kafka and Dataflow running costs about $80.
