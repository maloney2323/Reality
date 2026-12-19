# PPF consolidated isolate candidate: schema and signal handoffs

This candidate is not safe to activate or deploy on its own. It builds on the pinned existing isolate and on the earlier narrow standing-inquiry candidate. App, database, and transport must pass the combined qualification before deployment.

Implemented here:
- Private table definitions for the 15 first-pass gaps and the transitive market-stage parent. No change to existing tables, no active triggers, no grants to app users, no public or worker write access from the staged SQL.
- Canonical read-only owner evidence feed, not the test stub. The separate function SQL restores only service-role SELECT on the five dependent feed tables and service-role EXECUTE on the feed.
- Port of the scoped signal inspection onto the existing independent receipt recorder and verified-outcome Learning Chain projection. Both original claims and verdicts retain separate identities. A Cleaner inspection grants neither truth nor authority.

Qualification so far:
- The 12 focused provider-free tests for the existing Cleaner, new transfer cases, and independent readback passed against pinned isolate source plus this candidate.
- Read-only catalog checks on the intended existing isolate found no table-name collisions and confirmed the referenced foreign-key parent keys and access roles exist. The two established feed tables are already readable by the service role.
- No DDL was applied to the isolate. PostgreSQL migration execution, hosted queue wiring, and the full integration suite were not qualified here.

Still required before a coordinated rollout:
1. Finish and qualify the exact writer/broker and current Verifier SQL contracts with these tables, as a single package. Do not use historical scheduled claim/reconcile DDL wholesale; it changes the legacy path. No synthetic data, authority or settlement receipts.
2. Prove the original standing-inquiry producer survives an interruption before the **first** queue acceptance. A retry after the parent event was already accepted does not prove this.
3. Match a real, separately authorized independent source and verify the automatic correction and verified lesson return. Then run the existing authorized hosted test; do not infer owner approval from staging.
4. Keep CEO and RLT-01 paused. Preserve the frozen benchmark. No synthetic runs count as independently verified hosted completion.
