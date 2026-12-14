# Platform design for SHP02 · Nordic Home

**Targets:** freshness 1 hour · reliability 75% on time on every lane · budget $90/month
**Lanes (ocean):** NLRTM → USHOU · DEHAM → USNYC · KRPUS → USLGB · SGSIN → BEANR

```mermaid
flowchart LR
    subgraph speed["Speed layer (near-live, target: under 1 hour)"]
    events["Shipment events<br/>LIVE"] --> broker["Pub/Sub<br/>LIVE"] --> bqlive["BigQuery live<br/>(Pub/Sub BigQuery subscription)<br/>LIVE"] --> ops["Ops view<br/>LIVE"]
    bqlive --> alert["Late-shipment alert<br/>(lanes below 75%)<br/>LIVE"]
  end
  subgraph batch["Batch layer (daily)"]
    files["Rate files<br/>BATCH"] --> gcs["Cloud Storage<br/>BATCH"] --> dataproc["Dataproc (on a schedule)<br/>BATCH"] --> bqcurated["BigQuery curated<br/>BATCH"] --> exec["Exec view<br/>BATCH"]
  end
```

## Live vs batch
- **Live:** shipment tracking events, Pub/Sub and BigQuery live table, and the ops view. Nordic Home needs data no more than 1 hour old, so events can be written to BigQuery as they arrive.
- **Batch:** carrier rate files, Cloud Storage, Dataproc, curated BigQuery and the exec view. Carriers send rate files once a day, so there is no benefit in processing them faster.

## Changes from the reference platform
- **Removed Kafka:** Pub/Sub alone is enough. Kafka on GKE costs about $193 a month at list price (node plus cluster fee), more than double the $90 budget, and our volume and 1-hour target don't justify it.
- **Removed Dataflow:** a streaming Dataflow job runs 24/7 and would cost about $125 a month, more than the whole $90 budget. A Pub/Sub BigQuery subscription writes events straight into BigQuery with no job to run, and easily meets a 1-hour freshness target.
- **Dataproc runs only on a schedule:** the cluster is created for the daily rate-file job and deleted afterwards, so we pay for minutes, not for a cluster that sits idle.
- **Added late-shipment view/alert (reliability):** Nordic Home plans store openings around container arrivals, so the ops view should highlight lanes below the 75% on-time target. See `docs/metrics.md` for the lanes that miss it.

## Cost
Total: about $22 a month at list price, with no free tier (about $15 if rate files are loaded with a BigQuery load job instead of Dataproc). See `docs/cost-estimate.md`.
