# Standing-inquiry isolate preflight

Candidate base: hosted isolate `cbb90ec8e9925263aba20dafb2c8083ed29ab650`. Narrow port from draft `ae04ff306418c5080367a79cdf2312e656603e3a`. This commit is not an installation, approval, activation, or qualification of the hosted service.

## Confirmed blockers as of 2026-12-18

- The isolated database has the owner schedule and delegation tables, but no routines for the live owner capability-gap feed, exact schedule writer, or exact scheduled inquiry and recovery. There are zero current evidence-only standing grants. Do not create a grant, wake or fixture result in the hosted database.
- `20261103_owner_capability_gap_category_intake_v1.sql` needs five relations not present on the isolate: `market_research_receipts_v1`, `market_finding_assessments_v1`, `capability_discovery_audit_sightings_v1`, `verified_candidate_handoffs_v1`, and `verified_capability_receipt_releases_v1`. The two genuine-capability relations it reads were present. Disposable PostgreSQL tests stub the gap feed. Do not deploy that stub, restore whole historical migrations without auditing them for activation side effects, or restore a broad claimant.
- Existing database objects must be checked for compatibility and service-only access before applying the exact SQL. Do not apply fixtures or turn on scheduling. A rollback-only database compatibility probe may follow once real dependencies are assembled.
- A delivered parent can resume a committed schedule after the child queue rejects the publication. It does not prove that the authenticated initiating path automatically recovers a staged proposal if the queue never accepted the first parent message. Qualify that boundary separately. Read back the same durable receipt without another model call, then prove expiry or revocation still blocks advancement.

## Evidence

The exact inquiry and isolated host Node tests pass (14/14, simulated external services) against the isolate-based port. The disposable PostgreSQL job [155534658014](https://github.com/maloney2323/Reality/actions/runs/50410271152/job/155534658014) applies to the source draft, not to a hosted install or this candidate. Production, CEO, RLT-01, and the frozen benchmark are out of scope. Owner authorization to exercise evidence access must come separately through Reality Chat after installation is ready.
