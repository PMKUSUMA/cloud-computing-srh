# Platform design for SHP02 · Nordic Home

**Targets:** freshness 1 hour · reliability 75% on time on every lane · budget $90/month
**Lanes (ocean):** NLRTM → USHOU · DEHAM → USNYC · KRPUS → USLGB · SGSIN → BEANR

```mermaid
flowchart LR
    subgraph speed["Speed layer (near-live, target: under 1 hour)"]
    events["Ocean shipment events<br/>LIVE"] --> broker["Pub/Sub ocean-events<br/>LIVE"] --> bqlive["BigQuery ocean_events_raw<br/>(Pub/Sub BigQuery subscription)<br/>LIVE"] --> clean["ocean_events_clean table<br/>(dedup MERGE every 15 min)<br/>LIVE"] --> ops["Ops view<br/>LIVE"]
    clean --> alert["Late-shipment alert<br/>(lanes below 75%)<br/>LIVE"]
  end
  subgraph batch["Batch layer (daily)"]
    files["Rate files<br/>BATCH"] --> gcs["Cloud Storage<br/>BATCH"] --> load["Daily BigQuery load<br/>BATCH"] --> bqcurated["BigQuery curated<br/>BATCH"] --> exec["Exec view<br/>BATCH"]
  end
```

## Live vs batch
- **Live:** shipment tracking events, Pub/Sub and BigQuery live table, and the ops view. Nordic Home needs data no more than 1 hour old, so events can be written to BigQuery as they arrive.
- **Batch:** carrier rate files, Cloud Storage, a daily BigQuery load, curated BigQuery and the exec view. Carriers send rate files once a day, so there is no benefit in processing them faster.

## Changes from the reference platform
- **Removed Kafka:** Pub/Sub alone is enough. Kafka on GKE costs about $193 a month at list price (node plus cluster fee), more than double the $90 budget, and our volume and 1-hour target don't justify it.
- **Removed Dataflow:** a streaming Dataflow job runs 24/7 and would cost about $125 a month, more than the whole $90 budget. A Pub/Sub BigQuery subscription writes events straight into BigQuery with no job to run, and easily meets a 1-hour freshness target.
- **Removed Dataproc:** rate files are a few MB a day, so a daily BigQuery load (no charge, no cluster) replaces the Session 8 Spark job (about $7 a month even on a schedule).
- **Added a clean table:** every 15 minutes a scheduled MERGE copies new events into `ocean_events_clean`, removing duplicates on `event_id` and fixing the partner feed (`carrier_code`, `occurred_at`), the jobs Dataflow and the Session 9 silver layer did before. It's a table, not a view, so dashboards can use the day partitions: a view that deduplicates with a window function makes every query scan all history. The cost is up to 15 minutes of delay, against a 1-hour target.
- **Added late-shipment view/alert (reliability):** Nordic Home plans store openings around container arrivals, so the ops view should highlight lanes below the 75% on-time target. See `docs/metrics.md` for the lanes that miss it.

## Cost
Total: about $15 a month at list price, with no free tier. See `docs/cost-estimate.md`.

## Where it is in code
Everything above is in one Terraform folder, [`platform/`](../../platform/): the topic, the BigQuery subscription with a dead-letter topic, the raw table, the clean table and its 15-minute MERGE ([`platform/sql/ocean_events_clean.sql`](../../platform/sql/ocean_events_clean.sql)), the daily rate-file load, two freshness alerts and the $90 budget.
