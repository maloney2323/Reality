-- Benchmark candidate: read a completed triage observation by its exact
-- event and signed receipt. This does not claim independent review, verify
-- the provider anew, qualify a correction, or let an older incident win.
CREATE OR REPLACE FUNCTION public.reality_read_pinned_builder_triage_review_evidence_v1(
 p_triage_event_id uuid,p_investigation_receipt_sha256 text,
 p_review_event_id uuid DEFAULT NULL,p_review_worker_run_id uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $review_evidence$
DECLARE result jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_triage_event_id IS NULL
  OR (p_review_event_id IS NULL)<>(p_review_worker_run_id IS NULL)
  OR coalesce(p_investigation_receipt_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL;END IF;
 SELECT pg_catalog.jsonb_build_object(
  'status','EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY',
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
  'source_ref',e.source_ref,'incident_id',i.incident_id,'continuity_root_id',a.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'triage_event_id',e.event_id,'triage_worker_run_id',run.run_id,
  'investigation_receipt_sha256',p_investigation_receipt_sha256,'receipt_rechecked_in_ledger',true,
  'pinned_release_sha',obs->>'pinned_release_sha','source_tree_sha',obs->>'source_tree_sha',
  'worker_source_blob_sha',obs->>'worker_source_blob_sha','source_bytes',obs->'source_bytes',
  'read_only',true,'review_authorized_by_reader',false,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false) INTO STRICT result
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=e.governed_wake_worker_run_id
  AND run.status='COMPLETED' AND run.finished_at IS NOT NULL AND run.worker_stage='BUILDER_FAILURE_TRIAGE_RESPONSE_PUBLICATION'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=run.run_id
  AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND e.signal_next_action=ANY(w.registered_capabilities)
  AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND run.started_at>=l.claimed_at
  AND l.released_at>=run.finished_at AND run.finished_at<=l.lease_expires_at
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.release_sha=w.running_release_sha AND a.release_ref=w.running_release_ref
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.state='CLAIMED_ONCE'
  AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_at<=w.recorded_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,'builder_failure_triage_v1',true,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'builder_failure_receipt_sha256',e.source_receipt_sha256,
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
  AND a.runtime_scope->>'continuity_root_id'~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=e.owner_id AND i.shift_id=e.shift_id
  AND i.incident_id::text=a.runtime_scope->>'builder_failure_incident_id'
  AND i.investigation_receipt_sha256=p_investigation_receipt_sha256
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND i.investigated_at BETWEEN run.started_at AND run.finished_at
 JOIN reality_internal.owner_internal_maintenance_jobs_v1 m ON m.owner_id=e.owner_id AND m.claimed_shift_id=e.shift_id
  AND m.recovery_state='FAILED_PENDING_TRIAGE' AND m.frozen_test_build->>'receipt_sha256'=e.source_receipt_sha256
 CROSS JOIN LATERAL pg_catalog.jsonb_array_elements(m.build_recovery_decisions) d(value)
 CROSS JOIN LATERAL (SELECT d.value->'observation' AS obs) src
 WHERE e.event_id=p_triage_event_id AND e.state='SHADOW_OBSERVED'
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND e.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY'
  AND e.governed_wake_request_id IS NOT NULL AND e.governed_wake_nonce IS NOT NULL
  AND d.value @> pg_catalog.jsonb_build_object('incident_id',i.incident_id,'receipt_sha256',p_investigation_receipt_sha256,
   'prior_receipt_sha256',e.source_receipt_sha256,'authority_receipt_sha256',e.previous_receipt_sha256,
   'strategy','INDEPENDENT_SOURCE_PROOF_REVIEW_REQUIRED_NO_REPLAY','state','SOURCE_PROOF_RECORDED',
   'reentry_authorized',false,'original_job_completed',false,'installation_authorized',false,'production_changed',false)
  AND p_investigation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to((d.value-'receipt_sha256')::text,'UTF8')),'hex')
  AND obs @> pg_catalog.jsonb_build_object('event_id',e.event_id,'worker_run_id',run.run_id,'shift_id',e.shift_id,
   'maintenance_id',m.incident_id,'failure_receipt_sha256',e.source_receipt_sha256,
   'source_read_only',true,'execution_authorized',false,'replay_authorized',false,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false)
  AND obs->>'pinned_release_sha'~'^[a-f0-9]{40}$' AND obs->>'source_tree_sha'~'^[a-f0-9]{40}$'
  AND obs->>'worker_source_blob_sha'~'^[a-f0-9]{40}$'
  AND CASE WHEN obs->>'source_bytes'~'^[0-9]{4,6}$' THEN (obs->>'source_bytes')::int BETWEEN 1000 AND 393216 ELSE false END
  AND ((p_review_event_id IS NULL AND NOT EXISTS(
   SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=i.incident_id))
   OR (p_review_event_id IS NOT NULL AND (SELECT count(*) FROM reality_internal.shift_continuity_independent_reviews_v1 r
    JOIN reality_internal.final_loop_resume_events_v1 next ON next.event_id=r.review_event_id
     AND next.owner_id=e.owner_id AND next.shift_id=e.shift_id AND next.original_work_id=e.original_work_id
     AND next.source_ref=e.source_ref AND next.source_receipt_sha256=p_investigation_receipt_sha256
     AND next.continuity_head_sha256=r.continuity_head_sha256 AND next.state='SHADOW_PENDING'
     AND next.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
     AND next.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND next.governed_wake_worker_run_id=p_review_worker_run_id
    JOIN reality_internal.signed_worker_actual_runs_v1 review_run ON review_run.run_id=p_review_worker_run_id
     AND review_run.run_id<>run.run_id AND review_run.status='STARTED' AND review_run.finished_at IS NULL
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 review_wake
     ON review_wake.worker_run_id=review_run.run_id AND review_wake.owner_id=e.owner_id AND review_wake.shift_id=e.shift_id
      AND review_wake.release_claim_id=next.release_continuation_claim_id
      AND review_wake.operating_lane='NORMAL_SIGNED_SHIFT' AND next.signal_next_action=ANY(review_wake.registered_capabilities)
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 review_lease ON review_lease.claim_id=review_wake.worker_lease_id
     AND review_lease.worker_key='preview-governed-employee-shift-worker' AND review_lease.released_at IS NULL
     AND review_lease.lease_expires_at>pg_catalog.statement_timestamp() AND review_run.started_at>=review_lease.claimed_at
    JOIN reality_internal.governed_worker_release_approvals_v1 review_release ON review_release.claim_id=review_wake.release_claim_id
     AND review_release.release_sha=review_wake.running_release_sha AND review_release.release_ref=review_wake.running_release_ref
     AND review_release.owner_id=e.owner_id AND review_release.shift_id=e.shift_id
     AND review_release.state='CLAIMED_ONCE' AND review_release.provider_alias_observed_at>=review_release.claimed_at
     AND review_release.provider_alias_observed_deployment_id=review_release.runtime_scope->>'target_deployment_id'
     AND review_release.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,
      'diagnostic_review_continuation_v1',true,'pinned_builder_triage_event_id',p_triage_event_id,
      'pinned_builder_investigation_receipt_sha256',p_investigation_receipt_sha256,
      'original_work_id',e.original_work_id,'source_ref',e.source_ref,
      'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',next.continuity_head_sha256,
      'continuity_revision',next.continuity_revision,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
    WHERE r.incident_id=i.incident_id AND r.status='REVIEW_CLAIMED' AND r.review_event_id=p_review_event_id
     AND r.worker_run_id=p_review_worker_run_id AND r.investigation_receipt_sha256=p_investigation_receipt_sha256
     AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 other
      WHERE other.incident_id=r.incident_id AND other.status<>'REVIEW_CLAIMED'))=1));
 RETURN result;
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $review_evidence$;
REVOKE ALL ON FUNCTION public.reality_read_pinned_builder_triage_review_evidence_v1(uuid,text,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_pinned_builder_triage_review_evidence_v1(uuid,text,uuid,uuid) TO service_role;
