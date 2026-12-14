# ADR 009: Quarterly carrier scorecards frozen when sent, and reproducible

## Status
Proposed

Date: 2026-12-13

## Context
Nordic Home's buyers get on-time performance per carrier per lane every quarter. On time means arrived no more than 24 hours after scheduled arrival, the course rule, as in `platform/sql/on_time_per_lane.sql`. Once a scorecard is sent it never changes, even if late events arrive afterwards. Any past scorecard must be produced again exactly as it was sent. ADR 003 still applies: if Nordic Home leaves, its scorecards are deleted too.

## Options considered
1. **Recompute from current data when asked:** late events would change old scorecards.
2. **Store each sent scorecard as a frozen copy:** a BigQuery table snapshot plus the CSV that was sent.
3. **Store only the CSV:** exact, but can't be queried or explained.

## Decision
We chose **Option 2**, plus a rule that makes it reproducible from the raw data.
- Every event row has `publish_time` from Pub/Sub (written by the BigQuery subscription). The scorecard query uses only events with `publish_time <= cutoff`, where the cutoff is the moment the scorecard was built.
- The query, its cutoff and a checksum of the result go into `scorecard_runs`. The result is saved as a read-only BigQuery table snapshot (`scorecard_SHP02_2026Q4`) and as the sent CSV in the archive under `shipper_id=SHP02/scorecards/`.
- Reproducing an old scorecard: rerun the stored query with the stored cutoff and compare the checksum. It matches because late events have a later `publish_time`.

## Consequences
- **Cost:** a few KB per quarter: effectively $0.
- **Freshness:** quarterly, as asked.
- **Complexity:** one scheduled query a quarter and a checksum test.
- **What gets harder:** if a sent scorecard had a real error, we don't change it. We send a new, corrected scorecard with its own cutoff and record both.
