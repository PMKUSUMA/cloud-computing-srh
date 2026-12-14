# Impact of the evolution brief

Launch customer: SHP02 · Nordic Home (freshness 1 hour, 75% on time on every lane, budget $90 a month; per shipper at 25 shippers: $45)

## Requirement by requirement

| Requirement | What it touches in today's platform | Keep, change, add or remove | Priority |
|---|---|---|---|
| 1. From one shipper to 25 | Every table, the raw archive, the dashboards, IAM | **Change:** shared tables clustered by `shipper_id` with row-level security; archive split by shipper prefix; onboarding by one line in `shippers.yaml`; deletion runbook ([ADR 003](../adr/003-multi-tenant-data.md)) | **Now** |
| 2. Cost per shipper | GKE and Kafka ($193 a month), Dataflow ($125), Dataproc ($7) | **Remove** the always-on parts; everything else bills per use. About $5.25 per shipper against $45 ([cost-estimate.md](../cost-estimate.md)) | **Now** |
| 3. Staying up | The single-zone GKE cluster; the single-region bucket | **Remove** GKE (zonal); **change** to managed multi-zone services; **add** a dual-region archive with turbo replication and a standby region in Terraform ([ADR 004](../adr/004-serverless-for-availability.md)) | **Now** |
| 4. A bigger team | Terraform state in Cloud Shell; CI without CD; alerts to my email | **Add** dev and prod projects, state in a GCS bucket, plan on pull requests and apply on merge, alerts to an on-call group with a [runbook](../runbook.md) ([ADR 005](../adr/005-environments-and-pipeline.md)) | **Now** |
| 5. An API for shippers | Nothing today (only dashboards) | **Add** API Gateway with a quota per shipper, Cloud Run, a 5-minute cache ([ADR 006](../adr/006-shipper-api.md)) | **Later:** dashboards cover today's needs; build it once separation (1) is in place, because the API depends on it |
| 6. A market benchmark | The reliability tables | **Add** a daily table with no `shipper_id`, shown only for lanes with 5+ shippers and none over 50% ([ADR 007](../adr/007-market-benchmark.md)) | **Later:** most lanes won't have 5 shippers until onboarding is well along |
| Nordic Home: daily arrival predictions with last month's accuracy | The Session 9 carrier model; the reliability tables | **Add** a BigQuery ML model retrained every morning, with error per lane and a "don't trust" flag ([ADR 008](../adr/008-arrival-predictions.md)) | **Now:** it's what the launch customer asked for, and it costs about $2 a month |
| Nordic Home: quarterly scorecards that never change | The on-time query (`platform/sql/on_time_per_lane.sql`: arrived ≤ 24 h after schedule) | **Add** frozen snapshot tables built with a `publish_time` cutoff, plus the sent CSV and a checksum ([ADR 009](../adr/009-frozen-scorecards.md)) | **Now:** the first scorecard is due at the end of the quarter |

## Where the requirements pull against each other

- **Deletion within 30 days vs a raw archive we never change, and vs frozen scorecards.** The archive and the scorecards are meant to be permanent, but a departing shipper's data must go. **Decision:** split the archive by shipper prefix so deletion is one prefix, keep BigQuery time travel at 2 days, and treat scorecards as the shipper's data: they're deleted with it. No retention lock on the bucket, because a lock would make deletion impossible.
- **Staying up across a region vs cost per shipper.** A hot copy in a second region would double the bill. **Decision:** a cold standby: dual-region archive (about 25 minutes of data at risk) and Terraform that rebuilds in about 2 hours. **Push back:** a full region loss would use about half a month's 99.5% allowance; I'd promise the recovery time, not that it stays inside the allowance.
- **The benchmark vs no shipper learning anything about another.** More lanes shown is more value, but thin lanes leak. **Decision:** 5+ shippers, no shipper over 50%, compared with the *other* shippers only, rounded to whole percent.
- **An API for heavy users vs everyone else's speed and the BigQuery bill.** **Decision:** a quota per shipper at the gateway and a 5-minute cache, so BigQuery load doesn't grow with calls.
