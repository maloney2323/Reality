-- Read-only companion to reality-isolated-checkpoint-source-export-v1.sql.
-- Pass owner_id, shift_id, original_work_id, source_ref, continuity_head_sha256,
-- incident_id, investigation_receipt_sha256 and review_receipt_sha256 via psql -v.
-- These pins must come from the selected direct investigation, never a builder archive.
-- No release credentials, grants or worker claims cross the isolation boundary.
WITH pinned AS (
 SELECT r.owner_id,r.shift_id,r.original_work_id,r.source_ref,r.incident_id,
  r.investigation_receipt_sha256,r.receipt_sha256 AS review_receipt_sha256,
  r.review_event_id,r.source_head_sha,r.continuity_head_sha256,e.continuity_revision,
  i.source_evidence->>'continuity_root_id' AS continuity_root_id,
  i.source_evidence->>'source_proof_sha256' AS source_proof_sha256,
  e.previous_receipt_sha256 AS review_predecessor_receipt_sha256,
  r.independent_verdict->>'schema' AS review_schema,
  l.claim_id IS NOT NULL AS lease_verified
 FROM reality_internal.shift_continuity_independent_reviews_v1 r
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i
  ON i.owner_id=r.owner_id AND i.shift_id=r.shift_id AND i.incident_id=r.incident_id
  AND i.investigation_receipt_sha256=r.investigation_receipt_sha256
  AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND i.assigned_function_id<>r.reviewer_function_id AND i.investigated_at<=r.claimed_at
  AND NOT i.repair_executed AND NOT i.installation_authorized AND NOT i.production_changed
  AND i.evidence_sha256='sha256:'||encode(sha256(convert_to(i.source_evidence::text,'UTF8')),'hex')
 JOIN reality_internal.final_loop_resume_events_v1 e
  ON e.event_id=r.review_event_id AND e.owner_id=r.owner_id AND e.shift_id=r.shift_id
  AND e.original_work_id=r.original_work_id AND e.source_ref=r.source_ref
  AND e.continuity_head_sha256=r.continuity_head_sha256 AND e.state='SHADOW_OBSERVED'
  AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
  AND e.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
  -- Direct reviews use the incident evidence as predecessor, not the investigation hash twice.
  AND e.previous_receipt_sha256=i.evidence_sha256 AND e.source_receipt_sha256=r.investigation_receipt_sha256
  AND e.event_causality_sha256='sha256:'||encode(sha256(convert_to(
   e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||
   e.continuity_revision::text||'|'||e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
  AND e.governed_wake_worker_run_id=r.worker_run_id AND e.governed_wake_request_id IS NOT NULL
  AND e.governed_wake_nonce IS NOT NULL
 JOIN reality_internal.signed_worker_actual_runs_v1 u ON u.run_id=r.worker_run_id
  AND u.status='COMPLETED' AND u.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION'
  AND r.completed_at BETWEEN u.started_at AND u.finished_at
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=u.run_id
  AND w.owner_id=r.owner_id AND w.shift_id=r.shift_id AND w.release_claim_id=e.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND e.signal_next_action=ANY(w.registered_capabilities)
  AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$' AND w.worker_lease_id IS NOT NULL
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.owner_id=r.owner_id AND a.shift_id=r.shift_id AND a.state='CLAIMED_ONCE'
  AND a.release_sha=w.running_release_sha AND a.release_ref=w.running_release_ref
  AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.provider_alias_observed_at BETWEEN a.claimed_at AND u.started_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> jsonb_build_object('diagnostic_only',true,'diagnostic_review_continuation_v1',true,
   'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
   'continuity_root_id',i.source_evidence->>'continuity_root_id','continuity_revision',e.continuity_revision,
   'continuity_head_sha256',r.continuity_head_sha256,'original_work_id',r.original_work_id,'source_ref',r.source_ref,
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
 LEFT JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND u.started_at>=l.claimed_at
  AND u.finished_at<=l.lease_expires_at AND (l.released_at IS NULL OR l.released_at>=u.finished_at)
 WHERE r.owner_id=:'owner_id'::uuid AND r.shift_id=:'shift_id'::uuid
  AND r.original_work_id=:'original_work_id' AND r.source_ref=:'source_ref'
  AND r.continuity_head_sha256=:'continuity_head_sha256' AND r.incident_id=:'incident_id'::uuid
  AND r.investigation_receipt_sha256=:'investigation_receipt_sha256' AND r.receipt_sha256=:'review_receipt_sha256'
  AND r.status='SOURCE_MATCHED_NEEDS_FROZEN_TEST' AND r.source_head_sha=r.frozen_source_head_sha
  AND r.source_head_sha~'^[a-f0-9]{40}$' AND r.investigation_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND r.current_provider_sha256~'^sha256:[a-f0-9]{64}$' AND r.continuity_head_sha256~'^sha256:[a-f0-9]{64}$'
  AND NOT r.installation_authorized AND NOT r.original_job_completed AND NOT r.production_changed
  AND i.source_evidence->>'continuity_root_id' IS NOT NULL
  AND i.source_evidence->>'source_proof_sha256'~'^sha256:[a-f0-9]{64}$'
  AND i.source_evidence->>'continuity_revision'=e.continuity_revision::text
  AND i.source_evidence @> jsonb_build_object('owner_id',r.owner_id,'shift_id',r.shift_id,
   'original_work_id',r.original_work_id,'source_ref',r.source_ref,'source_head_sha',r.source_head_sha,
   'continuity_head_sha256',r.continuity_head_sha256,
   'execution_authorized',false,'replay_authorized',false,'installation_authorized',false)
  AND r.receipt_sha256='sha256:'||encode(sha256(convert_to(r.independent_verdict::text,'UTF8')),'hex')
  AND r.independent_verdict->>'investigation_worker_run_id'<>u.run_id::text
  AND r.independent_verdict @> jsonb_build_object(
   'schema','reality-direct-original-independent-investigation-review-v1',
   'owner_id',r.owner_id,'shift_id',r.shift_id,'original_work_id',r.original_work_id,'source_ref',r.source_ref,
   'incident_id',i.incident_id,'claim_id',r.claim_id,'review_event_id',e.event_id,'review_worker_run_id',u.run_id,
   'reviewer_function_id',r.reviewer_function_id,'review_status',r.status,
   'investigation_receipt_sha256',i.investigation_receipt_sha256,'review_predecessor_receipt_sha256',i.evidence_sha256,
   'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
   'provider_proof_sha256',r.current_provider_sha256,'frozen_source_head_sha',r.source_head_sha,
   'observed_source_head_sha',r.source_head_sha,'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY',
   'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'root_cause_verified',false,
   'repair_executed',false,'execution_authorized',false,'installation_authorized',false,'replay_authorized',false,
   'original_job_completed',false,'production_changed',false)
), result AS (
 SELECT count(*) AS matches, bool_and(lease_verified) AS fenced,
  CASE WHEN count(*)=1 AND bool_and(lease_verified) THEN
   ((jsonb_agg(to_jsonb(pinned))->0)||jsonb_build_object(
    'schema','reality-isolated-direct-review-history-v1','read_only',true,
    'current_execution_target_qualified',false,'execution_authorized',false,
    'new_attempt_authorized',false,'installation_authorized',false,'replay_authorized',false,
    'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'))::text END AS history
 FROM pinned
)
SELECT CASE WHEN matches<>1 THEN 'EXACT_DIRECT_REVIEW_UNVERIFIED'
 WHEN NOT fenced THEN 'REVIEW_LEASE_UNVERIFIED' ELSE 'READ_ONLY_DIRECT_REVIEW_HISTORY' END AS status,
 history,'sha256:'||encode(sha256(convert_to(history,'UTF8')),'hex') AS history_sha256
FROM result;
