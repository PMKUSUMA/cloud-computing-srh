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
- Launch customer's freshness target: <FILL IN from your notes>
- Measured `seconds_behind` in `live_events`: 2 seconds
- Data freshness (Job metrics): <FILL IN>, system latency: <FILL IN>
- `departures_by_port` is slower by design: its first rows appeared
  about 15 minutes after launch, because the watermark waits for the
  10-minute duplicate memory.

## One thing I would change
The archive wrote about 1,426 files, many holding only 1 to 4 messages
(344 to 1,359 bytes each). Reading that many small files is slow for
Spark, because cost is per file, not per byte. I would write fewer,
larger files, for example a fixed number of shards or a longer window
for the archive sink, or compact them in a later job.
