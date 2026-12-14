# ADR 006: Shipper API on API Gateway and Cloud Run, served from a cache

## Status
Proposed

Date: 2026-12-13

## Context
Larger shippers want to pull their own shipment status and carrier reliability into their systems, authenticated, and only ever their own. One shipper's heavy use must not slow down the others. BigQuery on-demand bills at least 10 MB per query, so sending every API call straight to BigQuery would make heavy use expensive, and every shipper would share BigQuery's capacity.

## Options considered
1. **Shippers query BigQuery directly** with their own accounts: no code, but each shipper's costs and load land on us, and it's harder to control.
2. **API Gateway + Cloud Run, reading BigQuery with a short cache:** authentication and a quota per shipper at the gateway; the service reads only through the row-level security of ADR 003.
3. **Apigee:** full API management, but its pricing is far above this budget.

## Decision
We chose **Option 2**.
- Each shipper has a service account and an API key. API Gateway checks the signed token (authentication) and enforces a **quota per API key** (for example 600 requests a minute). A shipper that goes over gets HTTP 429; the others are not affected.
- Cloud Run scales from zero up to a maximum number of instances, and reads with the caller's shipper identity, so the row access policies decide what it sees.
- Results are cached for 5 minutes per shipper and endpoint (status freshness is 1 hour anyway), so BigQuery gets at most 25 shippers × 12 refreshes an hour per endpoint, however many calls arrive.
- Endpoints: `GET /v1/shipments?status=open`, `GET /v1/shipments/{id}`, `GET /v1/reliability?lane=...&from=...`.

## Consequences
- **Cost:** for about 1 million calls a month: API Gateway about $3, Cloud Run about $5, BigQuery behind the cache about $10. About $18 a month, shared by every shipper.
- **Freshness:** at most 5 minutes of cache on top of seconds; inside 1 hour.
- **Complexity:** one small service, keys to rotate, quotas to tune.
- **What gets harder:** a shipper that wants push (webhooks) instead of pull would need a Pub/Sub push subscription per shipper.
