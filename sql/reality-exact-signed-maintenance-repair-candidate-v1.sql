
-- Canonical candidate workers must use this event-bound claim. The older
-- three-argument discovery RPC is not a fallback for a signed event.
CREATE OR REPLACE FUNCTION public.reality_claim_exact_signed_maintenance_repair_candidate_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_release_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $exact_candidate$
DECLARE v record; c record; g jsonb;
 no_claim constant jsonb:=pg_catalog.jsonb_build_object(
  'status','NO_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_READY',
  'model_invocation_authorized',false,'installation_authorized',false,
  'production_changed',false,'original_job_completed',false,'new_shift_started',false);
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_CANDIDATE_SIGNED_SERVICE_REQUIRED';END IF;
 IF p_event_id IS NULL OR p_worker_run_id IS NULL OR p_lease_id IS NULL
  OR coalesce(p_release_sha,'')!~'^[a-f0-9]{40}$' THEN RETURN no_claim;END IF;
 BEGIN
  SELECT e.event_id,e.continuity_head_sha256,e.continuity_revision,a.runtime_scope,a.claim_id AS release_claim_id,
   h.*,m.maintenance_kind,m.failure_baseline_kind,r.receipt_sha256 AS review_sha256,r.source_head_sha,
   l.lease_expires_at INTO STRICT v
  FROM reality_internal.final_loop_resume_events_v1 e
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 sw
   ON sw.worker_run_id=p_worker_run_id AND sw.worker_lease_id=p_lease_id AND sw.owner_id=e.owner_id
   AND sw.shift_id=e.shift_id AND sw.release_claim_id=e.release_continuation_claim_id
   AND sw.running_release_sha=p_release_sha AND sw.operating_lane='NORMAL_SIGNED_SHIFT'
   AND e.signal_next_action=ANY(sw.registered_capabilities)
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=sw.worker_lease_id
   AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
   AND l.lease_expires_at>pg_catalog.clock_timestamp()
  JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=sw.worker_run_id
   AND run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>=l.claimed_at
  JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=sw.release_claim_id
   AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.state='CLAIMED_ONCE'
   AND a.release_sha=p_release_sha AND a.release_ref=sw.running_release_ref
   AND a.capability_key='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE'
   AND a.provider_alias_observed_at>=a.claimed_at
   AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
   AND a.runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","diagnostic_only":false,"production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,"independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb
  JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=e.shift_id AND s.owner_id=e.owner_id
   AND s.plan_fingerprint=a.runtime_scope->>'plan_fingerprint' AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
   AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id
   AND w.plan_fingerprint=s.plan_fingerprint AND w.state='ACTIVE' AND w.authorized_at IS NOT NULL
   AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  JOIN reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
   ON h.owner_id=e.owner_id AND h.shift_id=e.shift_id AND h.existing_original_work_id=e.original_work_id
   AND h.source_ref=e.source_ref AND h.handoff_receipt_sha256=e.previous_receipt_sha256
   AND h.maintenance_id::text=a.runtime_scope->>'maintenance_id'
   AND h.work_phase='NEEDS_CASE_SPECIFIC_FROZEN_RED' AND h.installation_authorized=false
   AND h.original_job_completed=false AND h.production_changed=false
  JOIN reality_internal.owner_internal_maintenance_jobs_v1 m ON m.incident_id=h.maintenance_id
   AND m.owner_id=h.owner_id AND m.claimed_shift_id=h.shift_id AND m.origin_shift_id=h.origin_shift_id AND m.source_ref=h.source_ref
   AND m.independent_review_receipt_sha256=e.source_receipt_sha256
   AND m.independent_failure_baseline_receipt_sha256=h.independent_baseline_receipt_sha256
   AND m.independent_frozen_test_receipt_sha256 IS NULL AND m.repaired_capability_receipt_sha256 IS NULL
   AND m.exact_install_approval_receipt_sha256 IS NULL AND m.original_job_completed=false AND m.production_changed=false
  JOIN reality_internal.shift_continuity_independent_reviews_v1 r ON r.receipt_sha256=e.source_receipt_sha256
   AND r.owner_id=e.owner_id AND r.shift_id=e.shift_id AND r.original_work_id=e.original_work_id AND r.source_ref=e.source_ref
   AND r.continuity_head_sha256=e.continuity_head_sha256
   AND r.status='SOURCE_MATCHED_NEEDS_FROZEN_TEST' AND r.completed_at IS NOT NULL AND r.worker_run_id<>p_worker_run_id
   AND r.source_head_sha=a.runtime_scope->>'source_head_sha' AND r.source_head_sha~'^[a-f0-9]{40}$'
   AND r.receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(r.independent_verdict::text,'UTF8')),'hex')
   AND r.installation_authorized=false AND r.production_changed=false AND r.original_job_completed=false
  JOIN reality_internal.signed_worker_actual_runs_v1 reviewer ON reviewer.run_id=r.worker_run_id
   AND reviewer.status='COMPLETED' AND reviewer.finished_at IS NOT NULL
  WHERE e.event_id=p_event_id AND e.governed_wake_worker_run_id=p_worker_run_id
   AND e.state='SHADOW_PENDING' AND e.governed_wake_nonce IS NOT NULL AND e.governed_wake_request_id IS NOT NULL
   AND e.signal_kind='QUALIFIER_PROOF_CHANGED' AND e.signal_next_action='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE'
   AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
    e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
   AND a.runtime_scope @> pg_catalog.jsonb_build_object(
    'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
    'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
    'independent_review_receipt_sha256',e.source_receipt_sha256,'source_epoch_receipt_sha256',h.source_epoch_receipt_sha256)
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item
    WHERE item @> pg_catalog.jsonb_build_object('maintenance_id',h.maintenance_id,'origin_shift_id',h.origin_shift_id,
     'source_ref',h.source_ref,'independent_review_receipt_sha256',e.source_receipt_sha256))
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
    WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
  -- Handoffs are append-only; the service role has no UPDATE on that table.
  FOR UPDATE OF e,l,w,m;
 EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS THEN RETURN no_claim;
 END;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(v.shift_id);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
   'owner_id',v.owner_id,'shift_id',v.shift_id,'continuity_root_id',v.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',v.continuity_head_sha256,'revision',v.continuity_revision,
   'worldline_parent_links_verified',true,'unverified_handoffs',0,'execution_authorized',false,'production_changed',false),false)
  OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') o
   WHERE o @> pg_catalog.jsonb_build_object('original_work_id',v.existing_original_work_id,'source_ref',v.source_ref,
    'continuity_identity_verified',true,'qualifier_digest_verified',true,'source_proof_verified',true,
    'independent_original_outcome_verified',false))<>1
  OR v.lease_expires_at<=pg_catalog.clock_timestamp()
 THEN RETURN no_claim;END IF;
 INSERT INTO reality_internal.owner_maintenance_repair_candidates_v1(
  maintenance_id,owner_id,shift_id,source_ref,source_handoff_sha256,signed_worker_run_id,release_sha)
 VALUES(v.maintenance_id,v.owner_id,v.shift_id,v.source_ref,v.handoff_receipt_sha256,p_worker_run_id,p_release_sha)
 ON CONFLICT(maintenance_id) DO NOTHING RETURNING * INTO c;
 IF NOT FOUND THEN RETURN no_claim||pg_catalog.jsonb_build_object(
  'status','SIGNED_MAINTENANCE_MODEL_CANDIDATE_ALREADY_CLAIMED_NO_REPLAY','maintenance_id',v.maintenance_id);END IF;
 RETURN no_claim||pg_catalog.jsonb_build_object('status','EXISTING_SIGNED_MAINTENANCE_MODEL_CANDIDATE_LEASED',
  'event_id',v.event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,'release_claim_id',v.release_claim_id,
  'maintenance_id',v.maintenance_id,'shift_id',v.shift_id,'owner_id',v.owner_id,'source_ref',v.source_ref,
  'original_work_id',v.existing_original_work_id,'source_head_sha',v.source_head_sha,'source_handoff_sha256',v.handoff_receipt_sha256,
  'continuity_head_sha256',v.continuity_head_sha256,'continuity_revision',v.continuity_revision,
  'continuity_root_id',v.runtime_scope->>'continuity_root_id','independent_review_receipt_sha256',v.review_sha256,
  'maintenance_kind',v.maintenance_kind,'historical_failure_kind',v.failure_baseline_kind,
  'independent_baseline_receipt_sha256',v.independent_baseline_receipt_sha256,
  'independent_diagnostic_receipt_sha256',v.independent_diagnostic_receipt_sha256,
  'source_epoch_receipt_sha256',v.source_epoch_receipt_sha256,
  'request_id',c.request_id,'release_sha',p_release_sha,'model_invocation_authorized',true,
  'independent_frozen_red_verified',false,'independent_ci_verified',false);
END $exact_candidate$;
REVOKE ALL ON FUNCTION public.reality_claim_exact_signed_maintenance_repair_candidate_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_exact_signed_maintenance_repair_candidate_v1(uuid,uuid,uuid,text) TO service_role;
