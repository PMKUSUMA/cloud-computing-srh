# Prompts I used, and what I changed

The AI tool was Claude, in a Claude project, from 11 to 14 December 2026. These are my key prompts, quoted as I typed them, with what came back and what I kept, changed or rejected. The AI wrote scripts that edit text files only. I ran each one myself in Cloud Shell and pushed the changes. Nothing was deployed to Google Cloud by the AI.

## 1. Budget change (11 December)

> okay previously it was only 45 my professor changed it to 90 today for redesign part it is 1125

- **Output:** a script (`apply_budget_90.py`) that changed the budget from $45 to $90 in the cost estimate, README, ADRs and report, with costs at full list price and no free tier.
- **What I changed:** the AI was working from the old $45 budget. I corrected it to the new numbers from class.

## 2. Workshop 11, the redesign (14 December)

> THIS IS WORKSHOP 11 GUIDE ME HOW TO DO IT WILL IT COST MONEY AS I SAID I SHOULDNOT BE USING FREE TRAIL CREDITS

> IS SESSIO11_redesign.py correct

> does it satisfy everything the professor asked for

- **Output:** `session11_redesign.py`, which wrote the impact table, the v2 diagram, ADRs 003 to 009, the cost at 25 shippers, the migration plan, the runbook and report section 5.
- **What I kept or rejected:** it skipped the optional "prove one piece" stretch, because that would start paid services. I kept that decision.

## 3. Checking the cost (14 December)

> WHY IT IS SO LESS IS IT FOR 1 SHIPPER OR 25

> I GUESS IT IS WRONG

- **Output:** $15 a month is Nordic Home alone, and $131 a month is the redesign for all 25 shippers (about $5.25 each).
- **What I changed:** nothing. I challenged the number, and it was right. I need to explain the difference between the two tables at the board.

## 4. Alternatives (14 December)

> IS THERE ANY OTHER METHOD RATHER THAN THE ORIGINAL ONE U PROPOSEED

> OUT OF ALL WHICH  MEETS THE REQUIREMENTS THE BEST

- **Output:** a comparison of keeping Kafka and Dataflow, Dataflow only, one project per shipper, and Databricks.
- **What I kept:** these are the rejected options in ADRs 003 and 004.

## 5. The reliability target (14 December)

> CANT THIS BE SOLVED

> HOW IS THIS CALCULATED AND HOW CAN I MAKE ALL THESE WORK POSSINLE I MEAN REST 3 LANES AS WELL

- **Output:** the target can't be met by changing the data or the 24-hour rule, only by Nordic Home's choice of carriers and a planning buffer.
- **What I changed:** I kept the real numbers. The answer said my `reliability.sql` computes the on-time rate, which was wrong: that query counts DELAYED events. Later I made one definition of on time everywhere (prompt 7).

## 6. Strict review (14 December)

```text
Act as a strict but constructive Cloud Computing professor and solutions architect grading my project.
[...]
Please rate my project out of 100 across these categories:
1. Architecture & Design Fit (25 pts) [...]
2. Scalability, Reliability & Fault Tolerance (20 pts) [...]
3. Security, IAM & Governance (15 pts) [...]
4. Automation & Reproducibility (15 pts) [...]
5. Cost Awareness & Observability (15 pts) [...]
6. Clarity & Engineering Rigor (10 pts) [...]
Rules for your review:
- Be candid and point out flaws, edge cases, or over-engineering—do not just flatter the work.
- For every point deducted, explain *why* and give a concrete fix.
- End with 3 tough defense/viva questions I should be ready to answer.
```

- **Output:** 66 out of 100. The review found that ocean events never reached BigQuery in my recommended design, that my alert watched an air subscription, that there was no Terraform for my own design, some security gaps, and that the reliability advice didn't reach 75%.
- **What I changed** (prompt: `except 4 change all`): I applied fixes 1, 2, 3 and 5. That added the `platform/` Terraform, the alerts on the ocean path, the dedup SQL and the reliability arithmetic. I chose not to apply fix 4 (security) yet.

## 7. Second review (14 December)

I asked the same prompt again. The output was 79 out of 100.

> HOW TO FIX THESE 3

- **What I changed:** the second review found a problem in the AI's own first fix. The dedup view scanned the whole raw table on every query. It's now a table filled by a MERGE every 15 minutes, so queries only read the days they need. I also added a 10-times-volume answer to the report, this file, and one definition of on time (`platform/sql/on_time_per_lane.sql`).
