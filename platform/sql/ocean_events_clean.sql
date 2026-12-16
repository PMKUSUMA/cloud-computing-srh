-- Clean ocean events: the "silver" rules from Session 9, run every 15 minutes as a
-- scheduled query that MERGEs new events into the table ocean_events_clean.
--
-- Why a table and not a view: a view that deduplicates with ROW_NUMBER() over the
-- whole raw table can't use the day partitions, because BigQuery can't push a
-- date filter past the window function. Every dashboard query would scan all history.
-- Here the window runs only over the last day of raw data, and dashboards read a
-- table partitioned by day, so a query for today scans only today.
--
-- The rules:
-- 1. Read the event out of the JSON that the BigQuery subscription wrote.
-- 2. COALESCE: the partner feed (schema v2) sends carrier_code and occurred_at
--    instead of carrier and event_time (the 81 arrivals from Week 3).
-- 3. Dedup: Pub/Sub can deliver the same event twice with different message IDs
--    (Session 6: 623 messages, 583 event IDs). Keep the first copy of each event_id,
--    and don't insert an event_id the clean table already has.
-- 4. Drop rows that can't be used (no event_id, shipment, type or time).
--
-- Trade-offs: the clean table is up to 15 minutes behind (target: 60 minutes), and a
-- duplicate that arrives more than a day after the first copy isn't caught
-- (Pub/Sub redeliveries come within minutes).
MERGE `${project_id}.${dataset_id}.ocean_events_clean` AS clean
USING (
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
  WHERE publish_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY) -- only the last day's partitions
    AND JSON_VALUE(data, '$.event_id') IS NOT NULL
    AND JSON_VALUE(data, '$.shipment_id') IS NOT NULL
    AND JSON_VALUE(data, '$.event_type') IS NOT NULL
    AND COALESCE(JSON_VALUE(data, '$.event_time'), JSON_VALUE(data, '$.occurred_at')) IS NOT NULL
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY JSON_VALUE(data, '$.event_id')
    ORDER BY publish_time
  ) = 1
) AS src
ON clean.event_id = src.event_id
  AND clean.publish_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 2 DAY)
WHEN NOT MATCHED THEN
  INSERT (event_id, shipment_id, shipper_id, event_type, carrier, event_time,
          origin, destination, trade_lane, location, publish_time)
  VALUES (src.event_id, src.shipment_id, src.shipper_id, src.event_type, src.carrier, src.event_time,
          src.origin, src.destination, src.trade_lane, src.location, src.publish_time)
