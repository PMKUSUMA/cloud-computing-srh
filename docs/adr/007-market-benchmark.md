# ADR 007: Daily market benchmark, shown only when a lane has 5 or more shippers

## Status
Proposed

Date: 2026-12-13

## Context
Every shipper should see how its carriers perform against the average across all shippers on the same lanes, refreshed daily. No shipper may learn anything about another. A lane with one or two shippers would give them away: with two shippers, the benchmark minus your own result is the other shipper's result.

## Options considered
1. **Show every lane:** most useful, but leaks on lanes with few shippers.
2. **Show a lane only when at least k other shippers are on it, and no shipper dominates it:** safe for small k, hidden on thin lanes.
3. **Add random noise (differential privacy):** strong guarantee, but harder to explain to shippers and to the board.

## Decision
We chose **Option 2** with these rules, checked in the daily scheduled query:
- The benchmark for lane L and carrier C uses the **last 90 days**, and is shown only if at least **5 different shippers** shipped on L with C, **and** no single shipper has more than **50% of the shipments**.
- Each shipper is compared with the average of the **other** shippers, so it can't subtract itself.
- Values are rounded to whole percent, and a lane that drops below the rules disappears for at least 30 days. This stops someone working out one shipper's result from the change when a shipper joins or leaves.
- The benchmark table has no `shipper_id` column at all, only lane, carrier, on-time % (arrived ≤ 24 h after schedule) and number of shippers (shown as "5+").

## Consequences
- **Cost:** one daily query over 90 days of events: under $1 a month.
- **Freshness:** daily, as the brief asks.
- **Complexity:** one scheduled query and a test that every row has 5 or more shippers.
- **What gets harder:** early on, most lanes have fewer than 5 shippers, so most lanes show "not enough shippers yet". That's why the benchmark comes last in the order of work.
