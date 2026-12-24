# Existing exact settlement reader qualification (fixtures only)

This fixture pair is the inherited no-credit PostgreSQL proof at
`d61136efdece7e0203b43a44a980d99e2700d1a3`, CI run
[51467820412](https://github.com/maloney2323/Reality/actions/runs/51467820412).
The fixture include is relative here; all assertions are unchanged. To rerun, use psql -f qualify.sql in a new disposable local PostgreSQL cluster as postgres. Never apply these fixtures to a hosted database. The sample SQL is not a
candidate migration and must not run automatically; the reviewed isolate
may already contain the exact reader and locator table.

Readiness requires the exact scoped verifier Ledger allowance
`reality_exact_work_verifier_ledger_v1`, an independent authoritative
settlement receipt, and a protected locator provisioned under separately
authorized source governance. The reader `reality_read_exact_work_settlement_evidence_v1`
cannot create a grant, execution receipt, settlement, or lesson.

The Work target staging port in the main runtime is
`reality_stage_isolate_pre_shift_verifier_target_v1`. The reviewed Work
issuer is `reality_request_exact_work_verifier_scope_v1`. Neither is a
durable sender stage/ack writer. The signed wake rehearsal has private
`stageIntent` and `recordWakeAck` dependency ports; no installed RPC
identity for these ports was established. Do not bind substitute or always-
successful implementations. A queue acknowledgement is delivery only, not
independent qualification or execution authority. The production binding
must be established and separately authorized before hosted operation.
