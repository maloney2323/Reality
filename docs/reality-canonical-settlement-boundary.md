# Canonical settlement: isolated no-egress qualification

`sql/reality-isolate-canonical-settlement-readiness-v1.sql` is a passive
candidate for the existing service-role-only canonical append and readback.
The target is the exact function bodies from
`20261102_genuine_universe_settlement_atomic_reconciliation_v1.sql` at
the pinned isolate source revision. The guard rejects a different installed
definition or environment; it is not an installation instruction or proof
the current isolate uses those bodies. There are no grants, new functions,
DDL for evidence, or work/ledger writes in this migration.

The append still requires a consumed, isolated owner approval for each of the
two already settled works, an independently verified provider outcome, and
exact owner/artifact/revision identities. Missing proof fields fail closed.
The exact original must be reachable from the unique current tip during the
append, not merely share the same root and worldline. Reconciliation writes
one terminal event and returns only
`PERSISTED_AWAITING_INDEPENDENT_READBACK`. Existing replay returns the same
append receipt only after validating the existing verified lineage; no replay
opens the original again.

The existing separately callable readback now rechecks parent, original scope,
provider receipt, and recomputes content and lineage hashes. It does not
execute work or create an independent provider result. One readback from a
separate database transaction is not proof that a separate hosted verifier
performed or assessed the work.

Fixture: `test/fixtures/reality-canonical-settlement/qualify.sql`. In a fresh
disposable local PostgreSQL cluster, run as postgres with
`psql -X -v ON_ERROR_STOP=1 -f test/fixtures/reality-canonical-settlement/qualify.sql`.
It loads the exact old production migration into a synthetic schema, then the
candidate, with no network egress or protected records. Coverage: no grants to
clients, missing outcome proof, wrong owner, wrong ancestry, append after
pre-established scoped evidence, separate post-commit readback, same-receipt
replay, and tamper detection. Never run the fixture against a hosted database.

The held collective discovery is not an executed approved original and cannot
enter this settlement RPC itself. A qualifying job, existing owner execution
authority, authorized execution, and independent provider evidence must
precede canonical settlement. Even a correct fixture outcome is not hosted
qualification, automated orchestration, or evidence that verified learning
improves a later decision. Both existing Governed Signal Cleaners and the
separate learning and release gates are unchanged.

Rollback: restore only the two exact pinned predecessor function
definitions, after verifying the current installed function bodies and
obtaining installation authority. Never drop or rewrite reconciliation rows,
provider receipts, or Universe events during rollback; do not restore unsafe
behavior without reviewing dependent callers and authority.
