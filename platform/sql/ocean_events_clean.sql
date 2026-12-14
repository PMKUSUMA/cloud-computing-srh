-- Clean ocean events: the "silver" rules from Session 9, as a BigQuery view.
-- 1. Read the event out of the JSON that the BigQuery subscription wrote.
-- 2. COALESCE: the partner feed (schema v2) sends carrier_code and occurred_at
--    instead of carrier and event_time. Without this, its arrivals have no carrier
--    (the 81 arrivals from Week 3).
-- 3. Dedup: Pub/Sub can deliver the same event twice with different message IDs
--    (Session 6: 623 messages, 583 event IDs), so keep the first copy of each event_id.
-- 4. Drop rows that can't be used (no event_id, shipment, type or time).
SELECT
  JSON_VALUE(data, '$.event_id') AS event_id,
  JSON_VALUE(data, '$.shipment_id') AS shipment_id,
  JSON_VALUE(data, '$.shipper_id') AS shipper_id,
  JSON_VALUE(data, '$.event_type') AS event_type,
  COALESCE(JSON_VALUE(data, '$.carrier'), JSON_VALUE(data, '$.carrier_code')) AS carrier,
  COALESCE(
    SAFE_CAST(JSON_VALUE(data, '$.event_time') AS TIMESTAMP),
    SAFE_CAST(JSON_VALUE(data, '$.occurred_at') AS TIMESTAMP)
  ) AS event_time,
  JSON_VALUE(data, '$.origin') AS origin,
  JSON_VALUE(data, '$.destination') AS destination,
  JSON_VALUE(data, '$.trade_lane') AS trade_lane,
  JSON_VALUE(data, '$.location') AS location,
  publish_time
FROM `${project_id}.${dataset_id}.ocean_events_raw`
WHERE JSON_VALUE(data, '$.event_id') IS NOT NULL
  AND JSON_VALUE(data, '$.shipment_id') IS NOT NULL
  AND JSON_VALUE(data, '$.event_type') IS NOT NULL
  AND COALESCE(JSON_VALUE(data, '$.event_time'), JSON_VALUE(data, '$.occurred_at')) IS NOT NULL
QUALIFY ROW_NUMBER() OVER (
  PARTITION BY JSON_VALUE(data, '$.event_id')
  ORDER BY publish_time
) = 1
