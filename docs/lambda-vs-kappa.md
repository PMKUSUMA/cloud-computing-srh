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

## Choice for Launch Customer
For a launch customer, I would choose **Kappa** (streaming + replay), keeping `reliability.sql` as the single aggregation query. It avoids maintaining a separate batch processing codebase and cluster workflow for the same business logic, reuses the streaming pipeline for historical rebuilds, and enforces consistent event parsing before downstream reporting.
