# On-call runbook

Who: whoever is on the on-call rota this week. All alerts go to the on-call group, and each alert's text links here.

## Alert: ocean events waiting more than 30 minutes (freshness)
Half of Nordic Home's 1-hour target, so you hear before the customer does.
1. Pub/Sub → subscription `ocean-events-to-bigquery`: is it in an error state? The usual causes are a schema mismatch (a new field) or missing permissions.
2. After 5 failed tries a message goes to `ocean-events-dead-letter`; read one from `ocean-events-dead-letter-debug`. A new event shape (like the partner feed with `carrier_code`) needs a fix in the MERGE query (`platform/sql/ocean_events_clean.sql`), not in the data.
3. Run `platform/sql/freshness.sql`. If the newest raw event is recent but the newest clean one is over 15 minutes old, the dedup MERGE is failing: BigQuery → Scheduled queries → run history (a failed run also emails the owner). If both are recent, the problem is the dashboard, not the data.
4. Nothing is lost while you fix it: the topic keeps messages for 7 days.

## Alert: no new ocean events for 30 minutes (freshness)
Nothing is being published, so there's no backlog and the alert above stays green.
1. Are the producers running? Did a carrier change its feed, its credentials or its topic name?
2. Run `platform/sql/freshness.sql` to see when the last event arrived, and tell Nordic Home's ops team if it will pass 1 hour.

## Alert: API error rate or latency
1. Cloud Run → service → Logs. Is one shipper getting 429 (its quota)? That's working as designed; tell its account manager.
2. Errors for everyone: check the latest deployment; roll back in Cloud Run to the previous revision, then fix through a pull request.

## Alert: budget at 50%, 90% or forecast over 100%
1. Billing → Reports, grouped by service, credits unticked. BigQuery queries are the usual cause: find the job in the BigQuery job history that scanned the most.
2. A budget alert stops nothing. If something unexpected is running, stop it through a pull request (or by hand only in an emergency, and write down what you did).

## A whole region is down
1. Check the Google Cloud status page.
2. Run the "DR" pipeline: Terraform with `region = <second region>`, then the load job that rebuilds `events_raw` from the dual-region archive. Expect about 2 hours.
3. Point the dashboards and the API at the new region.

## A shipper leaves and asks for deletion
Follow ADR 003: remove it from `shippers.yaml` (pull request), run the deletion script, check that its archive prefix and rows are gone. Must be complete within 30 days; record the date.
