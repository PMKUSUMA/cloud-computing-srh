# Week 3: Lambda, Kappa and a lakehouse for the freight customer

## Two versions of the same answer
Both versions compute the same thing: on-time share per carrier per arrival date.

- **Lambda:** a batch layer plus a speed layer. The batch layer is a Spark job on Dataproc that recomputes everything from the full history and writes `carrier_reliability_batch` (19 rows) to BigQuery. The speed layer is the Beam pipeline on Dataflow, reading from Kafka (Strimzi on GKE), and writes `carrier_reliability_stream` (18 rows). Two code paths have to agree.
- **Kappa:** one streaming code path. The Kafka log is the source of truth, and a reprocess is a replay of the log through the same Beam pipeline (142,242 replayed events).

## What yesterday's comparison showed
Batch and stream matched on every carrier and date they both had (for example ATL 2026-12-03 = 1210). They differed in one place. Batch had an extra row with no carrier and no date (81 arrivals). The stream pipeline drops events it cannot attribute, so it never produced that row. Neither version could tell us who those 81 arrivals belonged to.

## What today's gold table adds
The lakehouse has three layers: bronze (raw, 143,872 messages), silver (cleaned and deduplicated, 143,836 rows), gold (carrier reliability).

The 81 arrivals come from a partner feed that uses `carrier_code` and `occurred_at` instead of `carrier` and `event_time`. One `COALESCE` in silver fixes the schema drift. In gold, the 2026-12-04 counts are higher than batch and stream by 11, 11, 23, 15, 12 and 9. That adds up to exactly 81, so the missing arrivals now sit under the right carrier.

Other things the lakehouse gave us:
- **Time travel:** I overwrote silver with one carrier (27,372 rows), then restored the earlier version (143,836 rows). Every version is kept, so a mistake is recoverable.
- **Experiment tracking:** MLflow logged two delay models. With lane, origin and destination only, accuracy was 0.553 (balanced 0.503), no better than the always-on-time baseline of 0.551. Adding the carrier raised it to 0.735 (balanced 0.737). The carrier explains delays, not the route. This shows carriers differ but does not prove the carrier causes the delay.

## Where a lakehouse fits the launch customer, next to BigQuery
**Would fit:**
- Raw events arrive in more than one shape (the partner feed). Bronze keeps everything, and silver is where the fix lives.
- Reprocessing and recovery matter. Time travel and a kept raw layer make a bad transform cheap to undo.
- Model work sits next to the data.

**Would not fit (yet):**
- The data is small (about 144,000 events, 6 MB). BigQuery already holds the reliability tables, is serverless, and is where the customer's dashboards would read.
- A second platform adds cost, skills and another place to secure. Databricks Free Edition is for learning and not for production.
- It does not fix the cost problem from Workshop 7: a 24/7 streaming job is still expensive for this customer.

**Recommendation:** keep BigQuery as the serving layer. Apply the silver cleaning (schema drift, deduplication) in the existing pipeline, and consider a lakehouse only when raw formats or ML work grow.
