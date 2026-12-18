
-- Read a reviewed incident only when its native evidence is already bound to
-- the very same signed source and current Continuity revision. Missing causal
-- identity must remain a blocked diagnostic, even on a one-job shift.
CREATE OR REPLACE FUNCTION public.reality_read_exact_reviewed_recovery_source_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_release_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $review$
DECLARE b record; g jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_REVIEWED_RECOVERY_SERVICE_REQUIRED';END IF;
 SELECT e.event_id,e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision,
  i.incident_id,i.investigation_receipt_sha256,a.independent_review_receipt_sha256,i.source_evidence->>'continuity_root_id' AS root_id
 INTO STRICT b FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.worker_run_id=p_run
  AND w.running_release_sha=p_release_sha AND w.worker_lease_id=p_lease AND w.release_claim_id=e.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND e.signal_next_action=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 current_run ON current_run.run_id=p_run
  AND current_run.status='STARTED' AND current_run.started_at>=l.claimed_at AND current_run.finished_at IS NULL
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=e.owner_id AND i.shift_id=e.shift_id
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND i.investigation_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND i.source_evidence @> pg_catalog.jsonb_build_object('original_work_id',e.original_work_id,
   'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision)
  AND i.source_evidence->>'continuity_root_id'~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  AND NOT i.repair_executed AND NOT i.installation_authorized AND NOT i.production_changed
 JOIN reality_internal.shift_continuity_recovery_actions_v1 a ON a.owner_id=i.owner_id AND a.shift_id=i.shift_id
  AND a.incident_id=i.incident_id AND a.investigation_receipt_sha256=i.investigation_receipt_sha256
  AND a.review_worker_run_id<>a.action_worker_run_id AND a.review_recorded_at IS NOT NULL
  AND a.independent_review_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.signed_worker_actual_runs_v1 reviewer ON reviewer.run_id=a.review_worker_run_id AND reviewer.status='COMPLETED'
  AND reviewer.finished_at IS NOT NULL
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state IN('SHADOW_PENDING','SHADOW_OBSERVED')
  AND e.governed_wake_request_id IS NOT NULL AND e.governed_wake_nonce IS NOT NULL
  AND e.signal_kind='QUALIFIER_PROOF_CHANGED' AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(b.shift_id);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
  'owner_id',b.owner_id,'shift_id',b.shift_id,'continuity_root_id',b.root_id,
  'continuity_head_sha256',b.continuity_head_sha256,'revision',b.continuity_revision,
  'worldline_parent_links_verified',true,'unverified_handoffs',0,'execution_authorized',false),false)
 OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') x WHERE
  x @> pg_catalog.jsonb_build_object('original_work_id',b.original_work_id,'source_ref',b.source_ref,
   'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,
   'independent_original_outcome_verified',false))<>1 THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_REVIEWED_RECOVERY_SOURCE_BOUND_READ_ONLY',
  'event_id',b.event_id,'owner_id',b.owner_id,'shift_id',b.shift_id,'original_work_id',b.original_work_id,
  'source_ref',b.source_ref,'continuity_root_id',b.root_id,'continuity_head_sha256',b.continuity_head_sha256,
  'incident_id',b.incident_id,'investigation_receipt_sha256',b.investigation_receipt_sha256,
  'independent_review_receipt_sha256',b.independent_review_receipt_sha256,
  'read_only',true,'execution_authorized',false,'original_job_completed',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS THEN RETURN NULL;
END $review$;
REVOKE ALL ON FUNCTION public.reality_read_exact_reviewed_recovery_source_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_reviewed_recovery_source_v1(uuid,uuid,uuid,text) TO service_role;