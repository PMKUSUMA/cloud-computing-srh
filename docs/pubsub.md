# Session 6: air events through Pub/Sub

## Webhook
URL: https://cc-kusuma.ey.r.appspot.com

Response to the bad request (mode OCEAN), HTTP 400:

    {"error":"this webhook only accepts AIR events, got mode 'OCEAN'; send OCEAN events through Kafka"}

## Duplicates query (step 6)

| messages | pubsub_message_ids | distinct_events |
|----------|--------------------|-----------------|
| 623      | 623                | 583             |

Over the last 7 days the table holds 623 messages but only 583 distinct
event_ids, so 40 are duplicates. Each duplicate has its own Pub/Sub message ID,
so Pub/Sub can't detect them, and any consumer must deduplicate on event_id.

## Replay
Seeking air-events-debug back to 2026-11-30T17:30:00Z returned messages I had
already acked, in per-shipment order. Seeking only 10 minutes back returned
nothing, because the events were two days old.

## Pub/Sub or Kafka for air events?
For our launch customer's air events I would keep Pub/Sub. It is managed and
costs almost nothing when idle, while Kafka needs a cluster that runs and bills
all the time and that we have to operate ourselves. Ordering is covered by the
shipment_id ordering key, and the BigQuery subscription writes events straight
into a table with no consumer code. The trade-offs are that replay needs
retention configured in advance, and duplicates must be removed downstream on
event_id; for the current volume I accept both.
