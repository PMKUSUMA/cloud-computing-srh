-- On time = arrived no more than 24 hours after scheduled arrival (the course rule).
-- This is the platform's only definition of on time: metrics.md, the late-shipment view,
-- the quarterly scorecards (ADR 009) and the benchmark (ADR 007) all use it.
-- It is the Session 3 query (sessions/03-.../starter/delay_per_lane.sql) filled in for
-- Nordic Home, and it gives the numbers in docs/metrics.md.
-- (docs/reliability.sql is a different, workshop-only measure: see its header.)

-- 1. Per lane: is the 75% target met?
SELECT
  b.origin,
  b.destination,
  b.trade_lane,
  COUNT(*) AS shipments,
  ROUND(AVG(DATETIME_DIFF(s.actual_arrival, s.planned_arrival, HOUR)), 1) AS avg_delay_hours,
  ROUND(100 * COUNTIF(DATETIME_DIFF(s.actual_arrival, s.planned_arrival, HOUR) <= 24) / COUNT(*), 1) AS on_time_pct
FROM freight.bookings AS b
JOIN freight.schedules AS s
  ON s.schedule_id = b.schedule_id
WHERE b.shipper_id = 'SHP02'
GROUP BY b.origin, b.destination, b.trade_lane
ORDER BY on_time_pct;

-- 2. Per lane and carrier: which carriers drive the misses?
SELECT
  b.origin,
  b.destination,
  b.carrier_code AS carrier,
  COUNT(*) AS shipments,
  ROUND(100 * COUNTIF(DATETIME_DIFF(s.actual_arrival, s.planned_arrival, HOUR) <= 24) / COUNT(*), 1) AS on_time_pct
FROM freight.bookings AS b
JOIN freight.schedules AS s
  ON s.schedule_id = b.schedule_id
WHERE b.shipper_id = 'SHP02'
GROUP BY b.origin, b.destination, b.carrier_code
ORDER BY b.origin, b.destination, shipments DESC;
