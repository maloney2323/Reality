# Isolated diagnostic preparation rehearsal

The CI workflow applies isolate-governed-worker.patch to the isolate application at
4b6e6275a9910c89348c9aff172012c8328db9f2. The older PR 502
isolated-diagnostic-delivery.patch is superseded. Never stack the two patches.

The standalone SQL suite exercises migration constraints, review discovery,
conflicts, duplicate reconciliation, lease fencing, permissions and rollback.
The combined application test skips those explicit producer calls. A completed
signed review starts scoped discovery and release derivation. The test drops the
first notification and requires lease release to redeliver the event through
the existing notifier. The signed HTTP handler must pass Governed Auto Trigger,
claim once and record one private draft. The original remains open.

This is a disposable PostgreSQL rehearsal. The review, reconciliation snapshot,
current demand, Start Job warrant, deployment proof and graph are fixtures.
HTTP delivery, source content and model responses are simulated. No test here
approves live work, executes a corrective test or establishes settlement.

Do not deploy this sparse branch or apply fixture SQL to hosted data. A passive
release needs a full application build and migration against the isolate schema,
including the Start Job reader, signed diagnostic build event reader, builder
and permission checks. Verify a distinct release and deployment independently.
Keep delivery off until the exact authorized review and trusted release binding
are present. Preserve Benchmark and the existing review observer.
