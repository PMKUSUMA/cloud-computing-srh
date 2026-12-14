-- How far behind is the ops view? Run this in BigQuery before the board.
-- Target: 60 minutes. The alerts fire at 30. The clean table is refreshed every 15.
--   minutes_since_last_raw_event    time since the newest event reached ocean_events_raw
--   minutes_since_last_clean_event  the same for ocean_events_clean, which dashboards read
--   p95_seconds_event_to_bigquery   last hour: from the event happening to it being in BigQuery
--   events_last_hour                how many events that is based on
-- Every filter is on publish_time, so only the last day's partitions are read.
SELECT
  (SELECT TIMESTAMP_DIFF(CURRENT_TIMESTAMP(), MAX(publish_time), MINUTE)
     FROM `freight.ocean_events_raw`
    WHERE publish_time > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY)) AS minutes_since_last_raw_event,
  (SELECT TIMESTAMP_DIFF(CURRENT_TIMESTAMP(), MAX(publish_time), MINUTE)
     FROM `freight.ocean_events_clean`
    WHERE publish_time > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY)) AS minutes_since_last_clean_event,
  APPROX_QUANTILES(TIMESTAMP_DIFF(publish_time, event_time, SECOND), 100)[OFFSET(95)]
    AS p95_seconds_event_to_bigquery,
  COUNT(*) AS events_last_hour
FROM `freight.ocean_events_clean`
WHERE publish_time > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 HOUR)
