# Lambda vs. Kappa: Carrier Reliability Table

| Metric | Lambda: batch job | Kappa: replay |
| --- | --- | --- |
| How long to rebuild the table? | ~4 min Dataproc cluster creation + Spark job execution | Replay from earliest Kafka offset until lag = 0 + drain (~35–40 min total) + ~1s BigQuery query |
| What does it cost to run? | Ephemeral 4-vCPU Dataproc cluster (`e2-standard-4`, 30m max-idle) + GCS archive read | Dataflow streaming workers during replay + BigQuery table storage & SQL query |
| How much code to maintain? | Shared `reliability.sql` + PySpark batch job & Dataproc setup | Shared `reliability.sql` + existing Beam streaming pipeline with `--replay` flag |
| Do the tables match? | Yes on all valid `(carrier, arrival_date)` rows; batch includes a `NULL \| NULL` row (81 arrived) from unparsed/malformed raw archive records that streaming drops | Yes on all valid `(carrier, arrival_date)` rows; drops malformed records during `parse_event` before BigQuery |

## Findings & Why They Differ
- **Matching rows:** Every carrier and arrival date (`2026-11-25`, `2026-12-03`, `2026-12-04` across `ATL`, `BLC`, `HRZ`, `KST`, `NWL`, and `ORS`) produced identical `shipments_arrived` counts and `on_time_share` values because both paths executed `reliability.sql`.
- **The `NULL` row:** Spark read raw events from `gs://cc-kusuma-raw/events/` including records with missing/null `carrier` or `arrival_date`, whereas the replay path ran through the streaming parser (`parse_event`), which filters out bad/incomplete events.
- **Where the 81 came from (found in Session 9):** they were not broken records but a partner feed that uses `carrier_code` and `occurred_at` instead of `carrier` and `event_time`. One `COALESCE` in the silver layer put them under the right carriers (`docs/week-3.md`).

## Choice for Launch Customer
For a launch customer, I would choose **Kappa** (streaming + replay), keeping `reliability.sql` as the single aggregation query. It avoids maintaining a separate batch processing codebase and cluster workflow for the same business logic, reuses the streaming pipeline for historical rebuilds, and enforces consistent event parsing before downstream reporting.

## Update: why my design is Lambda after all

After costing it at list price with no free tier (`docs/cost-estimate.md`), a 24/7 streaming job (Dataflow, about $125 a month) plus Kafka on GKE (about $193 a month) didn't fit Nordic Home's $90 budget. So ADR 001 keeps a simplified Lambda design: Pub/Sub straight into BigQuery for events, and a daily batch for rate files. `reliability.sql` still runs once, in BigQuery, over the events, so the single-query benefit I wanted from Kappa is kept.
