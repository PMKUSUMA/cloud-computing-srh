# Session 7: speed layer on Dataflow

## What the pipeline does
One Beam pipeline runs on Dataflow. It reads ocean events from Kafka
(topic `ocean-events`) and air events from Pub/Sub (subscription
`air-events-dataflow`). Every raw message is first written unchanged
to the raw bucket as JSON Lines, so the archive holds duplicates and
broken lines too. In parallel, each message is parsed; unusable lines
are dropped instead of crashing the job. Events are stamped with the
time they happened (not the time now), deduplicated by event ID with a
10-minute memory, and written once to `freight.live_events`. Departures
are then counted per port in 5-minute event-time windows and written
to `freight.departures_by_port`, after the watermark passes the end of
each window.

## Freshness: target vs measured
- Launch customer's freshness target: 1 hour (docs/architecture/platform.md)
- Measured `seconds_behind` in `live_events`: 2 seconds, far inside the target
- Data freshness (Job metrics): about 10 minutes (shown as 0.001 w in the console), system latency: about 6 seconds (0.1 min)
- My `seconds_behind` of 2 s is closer to system latency, because both measure how fast one event gets through the pipeline. Data freshness is the age of the oldest event the watermark still waits for, and the 10-minute duplicate memory holds that back. That is why `live_events` is fresh within seconds while `departures_by_port` windows appear much later.
- `departures_by_port` is slower by design: its first rows appeared
  about 15 minutes after launch, because the watermark waits for the
  10-minute duplicate memory.

## One thing I would change
For this customer I would not run this pipeline 24/7. The target is
1 hour, the pipeline delivers 2 seconds, and a streaming Dataflow
worker bills every hour against a $90/month budget (about $125 a month for the worker alone, more than the whole budget). My ADR already
chose a Pub/Sub BigQuery subscription instead of Dataflow for this reason. I would keep Dataflow only
if the target dropped to minutes.

If I did keep it, I would also fix the archive: it wrote about 1,426
files of 1 to 4 messages each (344 to 1,359 bytes), which is slow for
Spark because cost is per file, not per byte. Fewer, larger files
(a fixed number of shards or a longer window) would fix that.
