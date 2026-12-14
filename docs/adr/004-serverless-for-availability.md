# ADR 004: Managed services only, a dual-region archive and a standby region

## Status
Proposed. Replaces the Kafka and Dataflow parts of the workshop platform; keeps the decision of ADR 001.

Date: 2026-12-13

## Context
The ops view must be available 99.5% of every month (under 3.7 hours of downtime). One zone going down must not take the platform down; today the GKE cluster runs in one zone. Losing a whole region may cost at most 1 hour of data, and we must say how long recovery takes.

Cost: the workshop platform costs about $333 a month at list price (see `docs/cost-estimate.md`), mostly GKE with Kafka ($193 including the $73 cluster fee) and a 24/7 Dataflow worker ($125). Nordic Home's freshness target is 1 hour, and the strictest launch-customer target in the brief is minutes, not seconds.

## Options considered
1. **Keep Kafka and Dataflow, make them multi-zone:** a regional GKE cluster with 3 nodes (one per zone) and Dataflow. About $73 + 3 × $120 + $125 ≈ $560 a month, plus running Kafka ourselves.
2. **Managed, multi-zone services only:** Pub/Sub, BigQuery subscription, BigQuery, Cloud Storage, Cloud Run, API Gateway. Each is already spread across zones by Google. No cluster to run.
3. **Option 2 plus a hot copy in a second region:** everything running twice.

## Decision
We chose **Option 2**, with a cold standby region.
- **Zone failure:** Pub/Sub, BigQuery, Cloud Run and Cloud Storage are regional (multi-zone) services, so losing one zone doesn't stop them.
- **Region failure, data:** producers publish to the Pub/Sub global endpoint, which routes to a working region. The raw archive is a dual-region bucket in the EU with turbo replication (copies within 15 minutes). The Cloud Storage subscriptions close a file every 10 minutes. So at most about 25 minutes of events are lost, inside the 1-hour limit. Curated tables are copied daily to a dataset in the second region.
- **Region failure, recovery:** the same Terraform with `region = <second region>` creates the stack there, then a load job rebuilds `events_raw` from the archive. Target: back within **about 2 hours**. The runbook has the steps, and we practise it once a quarter in dev.
- Rate files: a BigQuery load job and a scheduled query replace the daily Dataproc cluster.

## Consequences
- **Cost:** removes about $318 a month of always-on GKE, Kafka and Dataflow. The dual-region bucket and turbo replication add about $5 a month at today's volume.
- **Freshness:** seconds, against 1 hour.
- **Complexity:** much less to run: no brokers, nodes or job to patch or restart. Dedup on `event_id` moves into a BigQuery view (Pub/Sub can deliver duplicates, as Session 6 showed: 40 of 623).
- **What gets harder:** in-flight processing (windowed alerts in seconds, per-event enrichment) would need Dataflow back. If a future shipper needs that, it's about $125 a month, which 25 shippers can share.
