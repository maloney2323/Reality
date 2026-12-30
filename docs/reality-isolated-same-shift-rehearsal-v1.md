# RLT-01: Reality release-readiness check after a lost receipt reply

**Status: prepared for owner review.** This document neither authorizes execution nor starts a shift, registers a claim, approves an installation, schedules a wake, or constitutes verified settlement.

## The original job

Reality is the first customer. The original job is to produce one independently verifiable readiness result for the isolated signed receipt handoff. The repair is a prerequisite, not the original job. The result may be HOLD: test success alone is not evidence of original completion or release readiness.

| Input | Exact scope |
| --- | --- |
| Workspace | Existing isolated preview and its associated isolated database; no new environment |
| Baseline code | `5bee2c738c3943b3093154ecf99fe21d4c86c348` |
| Candidate code | `335b7673a69d6325d77d3ddfa977fdd54f40fd1a` (already installed on the isolate preview; no promotion requested) |
| Frozen test | `test/reality-signed-original-lineage-no-replay-v1.test.js`, Git blob `57339a5fd80b085f6bf678a4aefc8f284b33a3f6` |
| Existing CI evidence | [Signed handoff qualification](https://github.com/maloney2323/Reality/actions/runs/50121226119) and [independent verifier qualification](https://github.com/maloney2323/Reality/actions/runs/50121226168), both draft CI, not hosted settlement |
| Target | One original, one test shift, one existing governed worker lane, one independently verified terminal result |

## Qualification sequence (after owner approval)

1. Confirm in Reality Chat the exact draft, scope, isolated environment, and original identity before starting. Let the normal admission path assign the identifiers. Refuse missing, stale, or mismatched authority. Never seed a signed wake or settlement just to make the test pass.
2. In a disposable qualification checkout, execute the same frozen test on the baseline and candidate. The controlled interruption is a committed test receipt whose acknowledgement is lost. Require the baseline to fail for that reason and the candidate to pass on the same test blob. The fault is confined to the test adapter; do not interrupt an actual database, disable controls, or inject it into a shared runtime. Keep both artifacts.
3. In the hosted isolate, require the signed worker and independent verifier to bind the test outcome to the same original, scope and artifact. The saved receipt must be read back without another repair dispatch. Do not claim that the CI test itself exercised hosted continuation. Preserve the same original and shift through completion of the outstanding release-readiness result; no operator nudge between the repair proof and original resumption.
4. Pass only when the Ledger has an independently readable final receipt for the original result and the outcome returns to Universe with its evidence lineage. A repeated delivery must not create a second claim, dispatch, or final receipt. Record HOLD and the first broken handoff when a required proof is missing or the worker cannot continue under the existing authority.

No live #308, no production change, no release promotion, no provider-credit use for preparation, no CEO activation, and no frozen PPF benchmark changes. A later install or expansion of authority is not covered by this draft.

## Owner review request for Reality Chat

> Prepare an isolated test shift for Reality’s own release-readiness check, RLT-01. Use the pinned rehearsal plan and let me review the exact scope before anything starts. No production, no live #308, and no release promotion.
