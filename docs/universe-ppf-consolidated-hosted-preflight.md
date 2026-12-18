# Standalone PPF consolidated hosted preflight

Scope: existing isolated preview, read-only inspection, Dec 18 2026. Hosted source `cbb90ec8e9925263aba20dafb2c8083ed29ab650`; draft reference `ae04ff306418c5080367a79cdf2312e656603e3a`; narrow standing-inquiry source candidate `fcb134b4ec0b56cfc318c58220089978b2ddac59`. This commit is not a deployment, grant, or acceptance receipt.

## Test and install together, not one missing component at a time

| Part of the same rollout | Installed vs draft | Dependency and acceptance action |
|---|---|---|
| Standing inquiry, evidence feed, original receipt | Owner schedule and delegation tables installed. Exact writer, broker/proposal recovery, readback and feed routines absent. Five relations needed by the real capability-gap feed and the owner delegation event table are absent. | Restore only real feed dependencies and exact service-only SQL, not the fixture feed or historical activation mechanisms. Prove a stage can recover before the first queue acceptance and that duplicate/lost acknowledgments recover the exact original receipt without another read/model call. CI only proves after the parent was accepted. |
| Business evidence, independent verification, causal reconsideration and learning return | External evidence and independent outcome queue routes exist in the deployed source. Older release and external-outcome RPCs are installed and service-only. Nine tables for forecast, verifier follow-up, correction and reconsideration are absent. The prior Vercel branch has an independent-outcome configuration key; this does not establish a real authorized source or current permission. | Qualify one exact externally established outcome, correction → reconsideration → scoped Learning Chain receipt; retain contradictions and prove withdrawal. Preserve one current source binding per allowed action and no self-verification. |
| Temporal and saved Chat paths | Catalog lists all 17 function names and three tables declared in the saved-request deadlines SQL; this is not a definition/version or runtime match. The 12 written functions in separate business deadline recorder/publication files were absent. Some belong to CEO or paused/rehearsal paths, not the standalone install list. | Trace the existing one-time non-CEO deadline and Chat routes before selecting definitions. Source-level routes are not proof of emission, authorization or automatic delivery. No new shift, scheduler, polling, or cron. |
| Both Signal Cleaners, Continuity and authority | Cleaner and Continuity code exist in the hosted source. The hosted Cleaner lacks `inspectInternalSignalTransfer`, which current draft Auto Trigger, independent Verifier, and Learning Chain call. The existing hosted Continuity core is present, but newer runtime consumers differ. Zero active standing evidence-only grants was observed in the preceding preflight. | Port the matching Cleaner/Verifier/Learning contracts together and test incoming/outgoing meaning, provenance, uncertainty, current authority, exact work and recovery. Then use the existing Reality Chat authorization when the isolated dry run is ready. Never seed receipts, grant permissions out-of-band or spend model credits for schema tests. |

## Installed-object deltas by source file

These are names absent in the live catalog among declarations in audited files. Counts are per file and can overlap; do not treat them as an instruction to install every routine. The five feed dependencies are referenced, not created by the feed function file. Signature, call-graph, grants, activation effects and real source authentication must be checked before a rollout.

| Pinned file | Declared routine names absent | Declared table names absent |
|---|---:|---:|
| `sql/reality-exact-standing-capability-inquiry-broker-v1.sql` | 9 / 9 | 0 / 0 |
| `sql/reality-external-universe-inquiry-v1.sql` | 20 / 33 | 9 / 16 |
| `sql/reality-ppf-business-deadline-publication-v1.sql` | 3 / 3 | 0 / 0 |
| `sql/reality-ppf-business-deadline-recorder-v1.sql` | 9 / 9 | 0 / 0 |
| `sql/reality-ppf-saved-request-deadlines-v1.sql` | 0 / 17 | 0 / 3 |
| `supabase/migrations/20261103_owner_capability_gap_category_intake_v1.sql` | 1 / 1 | 0 / 0 |
| `supabase/migrations/20261117_capability_scheduled_inquiry_execution_v1.sql` | 4 / 4 | 0 / 0 |
| `supabase/migrations/20261117_owner_capability_employee_schedule_v1.sql` | 4 / 4 | 0 / 1 |
| `supabase/migrations/20261117_standing_routine_discovery_delegation_v1.sql` | 3 / 3 | 1 / 2 |

Confirmed missing tables in the audited dependency paths (existing polling-table references intentionally excluded):

- `reality_internal.capability_discovery_audit_sightings_v1`
- `reality_internal.external_outcome_verdict_correction_v1`
- `reality_internal.external_universe_verdict_reconsideration_v1`
- `reality_internal.external_verifier_dependency_evidence_v1`
- `reality_internal.external_verifier_evidence_origin_v1`
- `reality_internal.external_verifier_recheck_candidate_v1`
- `reality_internal.external_verifier_recheck_judgment_v1`
- `reality_internal.external_verifier_source_challenge_v1`
- `reality_internal.market_finding_assessments_v1`
- `reality_internal.market_research_receipts_v1`
- `reality_internal.owner_routine_delegation_events_v1`
- `reality_internal.ppf_exact_forecast_evaluation_v1`
- `reality_internal.ppf_exact_forecast_v1`
- `reality_internal.verified_candidate_handoffs_v1`
- `reality_internal.verified_capability_receipt_releases_v1`

## Release boundary

Use [the read-only catalog preflight](../sql/reality-ppf-isolate-install-preflight.sql) and independently verify the exact preview/database binding. Before deploying, run one combined compatibility qualification of the narrow isolate candidate against the real schema contracts without triggering work. Then qualify authenticated producer → first queue acceptance interruption/recovery → same scoped receipt → independent outcome and learning return, with both Cleaner receipts. The approval and authorized real model exercise are distinct from passive installation. CEO, RLT-01, production, live work and the frozen benchmark remain untouched. A completed catalog audit or a passing build does not close a completion gate.
