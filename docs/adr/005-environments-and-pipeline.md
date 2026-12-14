# ADR 005: Dev and prod projects, every change through a pull request and a pipeline

## Status
Proposed

Date: 2026-12-13

## Context
Five engineers will work on the platform. Nobody may try a change on the platform shippers use; nothing in production may change by hand, including Terraform; and Terraform state can't stay in files in one person's Cloud Shell. Anyone on call must know what to check at 3 a.m.

Today: one project (cc-kusuma), local Terraform state, and CI that only checks formatting, validation and tests (Session 10). No CD.

## Options considered
1. **One project, separate dataset names for test:** cheap, but a test change can still break production resources and IAM.
2. **Two projects, dev and prod, same Terraform with different variables, CI plus CD:** a test change can't touch production.
3. **Three projects (dev, staging, prod):** safer again, but a third copy to pay for and keep in step.

## Decision
We chose **Option 2**.
- Terraform state lives in a versioned Cloud Storage bucket (GCS backend), with one state per environment and state locking.
- On a pull request, GitHub Actions runs `terraform fmt`, `validate`, the tests (including the row-level security test from ADR 003) and `terraform plan` for dev and prod, and posts the plan on the pull request.
- On merge to `main`, the pipeline applies to dev, runs smoke tests, then applies to prod after one reviewer approves the GitHub environment.
- GitHub authenticates to Google Cloud with Workload Identity Federation, so there are no service account keys to leak. Engineers get read-only access to prod; only the pipeline's service account can change it.
- **On call:** every alert policy has a documentation field that says what to check first and links to `docs/runbook.md`. Alerts go to a shared on-call group, not one person's email.

## Consequences
- **Cost:** dev runs the same managed stack at a small scale, about $15 a month. The state bucket and pipeline cost under $1 (GitHub Actions is included for a public repo; for a private company repo, budget about $10 a month).
- **Freshness:** unchanged.
- **Complexity:** pull request reviews for every change, and two environments to keep in step (the same Terraform keeps them in step).
- **What gets harder:** an urgent fix also goes through the pipeline. That takes about 15 minutes, which the 99.5% target can afford.
