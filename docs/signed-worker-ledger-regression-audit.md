# Signed worker contract audit: draft #502

Baseline: `b54331483e1d493826acd6fb111d88466d5c4e75` (the PR base).
Audited draft: `93206b6749cfc87fd25dd2754cfc9f8d261d1750`. The full Ledger run
`50087632188` failed main governance (69 failures), while inquiry PostgreSQL
passed. All seven legacy calls below were in the same worker at the base.
None was in the draft worker, and they were already absent at `6900bef`.
This pins the divergence to the thin-worker change or earlier work on that
branch, not to the latest Universe PPF bindings. It does not prove the exact
first introducing commit.

| Legacy contract | What the signed worker actually reaches now | Disposition |
| --- | --- | --- |
| `advanceExistingOwnerIncidentOriginal` | The old adapter remains in source; its claim takes no exact event arguments. Current original-lineage staging explicitly requires `original_claim_admitted:false` and does not preserve the legacy incident-to-original recovery receipt. | Unqualified handoff. Do not reattach the old global next-item claim behind an unrelated wake. Verify exact saved incident/observation/original identity at claim, durable continuation, and no second claim on repeat delivery. |
| `executeOneRegisteredMaintenanceAction` | A claimed `REQUALIFY_EXISTING_CONTINUITY_SOURCE` event runs Universe source diagnosis; an independently reviewed case uses a separate exact current-source handler. | Replaced for those signed source capabilities. Ordinary maintenance-adapter parity is not established by those lanes. |
| `executeOneRegisteredMaintenanceCiWake` | Exact prepared dispatch, independent process observation and verdict return are separate signed branches. Existing-case CI evidence return has its own exact signed branch. | These branches exist; they do not prove every older warrant reaches an equivalent prepared or case-evidence event. The corrective CI scope test fixture was missing real v2 readback fields; the independent scope check remains mandatory. |
| `advanceOneSignedInternalMaintenanceJob` | Exact Universe diagnostic, current-source, prepared CI and saved builder operations run through separate claimed lanes. | Replaced in part. A registered operation without a matching claimed adapter is intentionally held. Classify each former internal operation by its authority, event entry and receipt before claiming parity. |
| `advanceSignedExistingMaintenanceRepairHandoff` | Case CI evidence can return to Continuity. Original lineage evidence is staged separately and cannot admit the original. | No equivalence proven for independently confirmed diagnostic → exact repair preparation and same original continuation. |
| `requalifyOneChangedEmployeeSource` | The source requalification and historical-review current-source handlers accept exact signed claims. | Replacement exists at the consumer; producer coverage of legacy changed-source events still needs proof. |
| `scheduleOneStandingOperationalRecovery` | One existing lease-release mechanism can dispatch eligible staged successors; the worker can record narrowly scoped no-progress observations. | Broad scheduling on worker entry is deliberately absent. Prove that a changed condition produces an eligible exact successor with no polling, lost-wake replay or unrelated work claim. |
| `reality_read_next_signed_business_effect_handoff_v1` | The SQL and RPC boundary remain; the thin-worker route no longer reads it. Exact Chat goal output verifies a saved goal/evidence receipt, not a one-use business effect. | Confirmed removal of the old real read-only worker observation. Preserve the rule that no effect can be claimed without a verified registered handler. Qualify any restoration using an existing signed exact scope rather than using an unrestricted next-item lookup. |

`EXACT_SIGNED_CAPABILITY_ADAPTER_NOT_CONNECTED` is not success: the worker
records an unconnected exact adapter and does not execute a broad shift.
Not running a legacy multi-lane batch is an expected architectural difference.
Losing a distinct eligible sibling event, its obligations/receipts, or the
ability to pursue it after an unrelated failure would be a behavioral regression.
That distinction requires fixture proof through the signed worker and its existing
delivery/lease boundary, not changes to old string assertions in bulk.

The old homepage polling check and v0.1 hidden-world fixture conflict with
newer behavior. Neither is evidence that the frozen PPF benchmark changed.
Do not add polling, change frozen benchmark cases or reuse live #308 for proof.

## Follow-up: same-original signed return and legacy identity

The active `PREPARE_EXACT_SAME_ORIGINAL_RECOVERY` adapter now reads a
committed draft receipt if its write reply is lost. The database independently
matches the observed event, attempt, request, the signed release, and its live
worker lease. The adapter additionally checks the exact original, source
and prior failure evidence, model response and proposed bytes. An unverified
read stays pending without repeating the write or model call. This returns an
uninstalled proposal to existing Continuity, not a retest or settlement.

Do not wire the old owner-wide incident selector back into this signed lane.
`observe_owner_worker_cron_failures_v1` reads PostgreSQL cron job/run IDs,
while `reality_record_genuine_worker_failure_v1` records GitHub Actions
job/run IDs verified by the broker. The legacy incident reconciler compares
those raw integers. Matching numbers, owner and proximity cannot prove
the same failure across provider namespaces. An independently verified link
between the specific scheduler execution and its corresponding GitHub run
is required before treating that old incident as evidence for an original.
The old incident path and one-use business-effect observation are still
separate; this commit does not restore them or touch any live work.
