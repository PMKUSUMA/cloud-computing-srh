# ADR 002: BigQuery as the serving layer, not a Databricks lakehouse

## Status
Accepted

Date: 2026-12-04

## Context
Shipper: SHP02 Nordic Home. Targets: freshness 1 hour, 75% on time on every lane, budget $90 per month at list price, with no free tier and no credits.

In Session 9 I built the same carrier reliability table as a lakehouse on Databricks Free Edition: bronze (143,872 raw messages), silver (143,836 cleaned and deduplicated rows) and gold (carrier reliability). It found the cause of the 81 arrivals with no carrier: a partner feed that uses `carrier_code` and `occurred_at`. One `COALESCE` in silver fixed it. Delta time travel let me undo a bad overwrite, and MLflow tracked two delay models (accuracy 0.735 with the carrier, against 0.551 for always saying "on time").

The data is small: about 144,000 events, about 6 MB. BigQuery already holds the reliability tables, and it is where the ops and exec views read.

## Options considered
1. **BigQuery only:** serverless, already in the platform, billed per query and per GB stored. Cleaning rules live in SQL views.
2. **Databricks lakehouse next to BigQuery:** bronze, silver and gold in Delta tables, with time travel and MLflow. A second platform to pay for, secure and run. The Free Edition is for learning, not production.
3. **Databricks instead of BigQuery:** one lakehouse for everything, but the dashboards and the Pub/Sub BigQuery subscription would have to move too.

## Decision
We chose **Option 1, BigQuery only**, and we keep the lessons from the lakehouse:
- the silver cleaning rules (the `COALESCE` for the partner feed, and dedup on `event_id`) become a BigQuery view;
- the raw archive in Cloud Storage plays the role of bronze, so any table can be rebuilt;
- BigQuery time travel (up to 7 days) covers recovering from a bad write.

## Consequences
- **Cost:** BigQuery storage and queries at this size are a few dollars a month. A production Databricks workspace would add compute billed per DBU on top of the cloud machines, plus a second set of permissions.
- **Freshness:** unchanged. Events reach BigQuery within seconds through the Pub/Sub BigQuery subscription.
- **Complexity:** one platform to secure and monitor instead of two.
- **What gets harder:** model work (MLflow-style experiment tracking) and Delta's long time travel. If raw formats or ML work grow, a lakehouse becomes worth revisiting.
