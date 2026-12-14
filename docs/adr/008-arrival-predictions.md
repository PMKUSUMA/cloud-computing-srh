# ADR 008: Nordic Home's daily arrival predictions with BigQuery ML

## Status
Proposed

Date: 2026-12-13

## Context
Nordic Home plans store openings around container arrivals and wants to see delays coming: every morning, a predicted arrival date for each open container, with how accurate last month's predictions were, so its planners know when to trust them.

Evidence: in Session 9 a model with lane, origin and destination only was no better than always saying "on time" (accuracy 0.553 against 0.551). Adding the carrier raised it to 0.735. The carrier explains delays; the route alone does not. 3 of Nordic Home's 4 lanes miss 75% on time, with average delays of 42 to 55 hours (`docs/metrics.md`).

## Options considered
1. **Carrier and lane averages:** predicted arrival = scheduled arrival + the average delay for that carrier on that lane. Simple and explainable.
2. **BigQuery ML regression model** (boosted trees) on carrier, lane, month and the events so far (for example a DELAYED event): trained where the data already is.
3. **Vertex AI:** more model choices, but another service to run and pay for.

## Decision
We chose **Option 2**, with Option 1 as the baseline it must beat.
- A scheduled query at 05:00 retrains on the last 12 months, predicts the arrival date for every open Nordic Home shipment, and writes `predictions_daily` (with `shipper_id`, so row-level security applies).
- The same table holds **last month's accuracy per lane**: mean absolute error in hours and the share of predictions within 24 hours. A lane where the model doesn't beat the baseline is marked "don't trust".
- Every prediction is kept, so accuracy is measured on what we actually predicted, not on a later rerun.

## Consequences
- **Cost:** the data is a few MB, so training and predicting cost cents a day: about $2 a month.
- **Freshness:** once a day, as asked. Events from the last hour are included.
- **Complexity:** one model, one scheduled query, and a check that accuracy is reported.
- **What gets harder:** the model shows that carriers differ, not why. If planners want reasons, we'd need more data (port congestion, weather).
