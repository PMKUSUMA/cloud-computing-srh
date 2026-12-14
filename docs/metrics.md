# Metrics: SHP02 · Nordic Home

On time = arrived no more than 24 hours after planned arrival. This is the platform's only definition of on time; the query is [`platform/sql/on_time_per_lane.sql`](../platform/sql/on_time_per_lane.sql).
Reliability target: **75% on time on every lane**.

| Lane | Trade lane | Shipments | Avg delay (h) | On-time % | Target | Meets target? |
|---|---|---|---|---|---|---|
| KRPUS → USLGB | Transpacific | 35 | 55.5 | 45.7 | 75% | ❌ No |
| NLRTM → USHOU | Transatlantic | 38 | 42.3 | 63.2 | 75% | ❌ No |
| DEHAM → USNYC | Transatlantic | 30 | 53.8 | 63.3 | 75% | ❌ No |
| SGSIN → BEANR | Asia-North Europe | 28 | 6.6 | 100.0 | 75% | ✅ Yes |

## Which carriers drive the misses?

Carriers with the most shipments on each failing lane:

| Lane | Carrier | Shipments | On-time % |
|---|---|---|---|
| KRPUS → USLGB | HRZ | 21 | 61.9 |
| KRPUS → USLGB | NWL | 9 | 0.0 |
| NLRTM → USHOU | HRZ | 22 | 77.3 |
| NLRTM → USHOU | NWL | 6 | 66.7 |
| DEHAM → USNYC | HRZ | 16 | 50.0 |
| DEHAM → USNYC | KST | 6 | 50.0 |

## Findings
- **KRPUS → USLGB is the worst lane (45.7%).** NWL has 0% on time over 9 shipments (avg delay 74.7 h), and HRZ, which carries most of the volume, reaches only 61.9%.
- **DEHAM → USNYC:** HRZ carries 16 of 30 shipments at only 50% on time.
- **NLRTM → USHOU:** HRZ meets the target (77.3%), but small carriers ATL and ORS have 0% on time (very few shipments, so treat these with caution).
- **SGSIN → BEANR meets the target at 100%** with every carrier.
- **NWL is inconsistent across lanes:** 100% on DEHAM → USNYC and SGSIN → BEANR, but 0% on KRPUS → USLGB.
- **Caveat:** many carrier/lane combinations have fewer than 5 shipments, so those percentages are weak evidence.

## Can each lane reach 75% with today's carriers?

Same data and the same 24-hour rule as above. "Best carrier" counts only carriers with at least 5 shipments on the lane.

| Lane | Today | Best carrier (5+ shipments) | 75% reachable by moving volume? | 75% of arrivals within |
|---|---|---|---|---|
| KRPUS → USLGB | 45.7% | HRZ 61.9% (21) | **No.** KST 66.7% (3) and ORS 100% (1) are too few to trust | 96 h of schedule |
| NLRTM → USHOU | 63.2% | HRZ 77.3% (22) | Yes, just: all volume on HRZ | 96 h |
| DEHAM → USNYC | 63.3% | NWL 100% (5) | Only on weak evidence: 5 shipments | 96 h |
| SGSIN → BEANR | 100% | every carrier | Already met | 12 h |

- With 30 to 38 shipments per lane, one shipment moves a lane by about 3 points.
- **KRPUS → USLGB can't reach 75% with today's carriers.** Dropping NWL leaves HRZ at about 62%.
- **What the platform does about it:** on the three failing lanes, 75% of containers arrived within 96 hours of their scheduled arrival. So Nordic Home should plan a store opening at least 4 days after the scheduled arrival on those lanes, and use the late-shipment view to watch the ships that are still at sea.