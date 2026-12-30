-- Draft read adapter for the existing exact attempt ledger; no effects.
CREATE OR REPLACE FUNCTION public.reality_read_exact_same_original_recovery_ci_candidate_v2(p_expected jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE g jsonb; r record; guard jsonb; authority jsonb; stage_scope jsonb;
BEGIN
 IF current_user<>'service_role' AND NOT (current_user='postgres' AND
   coalesce(p_expected @> '{"provider":"PRIVATE_FROZEN_CI","require_private_stage":true}',false))
 THEN RAISE EXCEPTION 'RECOVERY_CI_SERVICE_ONLY'; END IF;
 g:=public.reality_read_current_shift_execution_graph_v1();
 IF g->>'status' IS DISTINCT FROM 'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'
  OR g->>'installation_authorized' IS DISTINCT FROM 'false' OR g->>'production_changed' IS DISTINCT FROM 'false'
 THEN RETURN jsonb_build_object('status','NO_OWNER_WARRANTED_RECOVERY_PATCH_FOR_CI',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false); END IF;
 -- The controller discovers only the correction for an exact previously
 -- verified failure. A missing/ambiguous candidate produces no direction.
 IF p_expected @> '{"provider":"PRIVATE_FROZEN_CI","discover_closed_correction":true}'::jsonb THEN
  IF p_expected->>'owner_id' IS DISTINCT FROM g->>'owner_id'
   OR p_expected->>'shift_id' IS DISTINCT FROM g->>'shift_id'
   OR coalesce(p_expected->>'maintenance_id','')!~'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
   OR coalesce(p_expected->>'frozen_test_source_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(p_expected->>'preparation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(p_expected->>'failure_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  THEN RETURN NULL;END IF;
  SELECT x.* INTO STRICT r FROM reality_internal.riley_same_original_recovery_attempts_v2 x
  WHERE x.owner_id::text=p_expected->>'owner_id' AND x.shift_id::text=p_expected->>'shift_id'
   AND x.original_work_id=p_expected->>'original_work_id' AND x.source_ref=p_expected->>'source_ref'
   AND x.private_maintenance_id::text=p_expected->>'maintenance_id' AND x.phase='MODEL_PATCH_RECORDED'
   AND x.source_commit_sha=p_expected->>'source_commit_sha'
   AND x.verified_private_failure->>'evidence_sha256'=p_expected->>'failure_receipt_sha256'
   AND x.verified_private_failure#>>'{provider_receipt,preparation_receipt_sha256}'=p_expected->>'preparation_receipt_sha256'
   AND x.verified_private_failure#>>'{provider_receipt,frozen_test_source_sha256}'=p_expected->>'frozen_test_source_sha256';
  guard:=public.reality_read_exact_same_original_recovery_ci_candidate_v2(pg_catalog.jsonb_build_object(
   'provider','PRIVATE_FROZEN_CI','require_private_stage',true,'attempt_id',r.attempt_id,
   'attempt_number',r.attempt_number,'owner_id',r.owner_id,'shift_id',r.shift_id,'original_work_id',r.original_work_id,
   'source_commit_sha',r.source_commit_sha,'proposed_sha256',r.proposed_source_sha256,'model_response_id',r.model_response_id));
  IF guard IS NULL THEN RETURN NULL;END IF;
  RETURN guard-ARRAY['find','replace','source_file_sha256'];
 END IF;
 IF p_expected IS NULL OR jsonb_typeof(p_expected)<>'object'
  OR coalesce(p_expected->>'attempt_id','')!~'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR p_expected->>'owner_id' IS DISTINCT FROM g->>'owner_id' OR p_expected->>'shift_id' IS DISTINCT FROM g->>'shift_id'
 THEN RETURN jsonb_build_object('status','NO_OWNER_WARRANTED_RECOVERY_PATCH_FOR_CI',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
 -- The private branch is a read adapter only. The correction must come
 -- from the completed existing builder, with the original frozen test and
 -- independently verified failure intact. It never grants a test claim.
 IF p_expected->>'provider'='PRIVATE_FROZEN_CI' THEN
  SELECT a.*,ev.continuity_head_sha256,ev.continuity_revision,rel.runtime_scope INTO STRICT r
  FROM reality_internal.riley_same_original_recovery_attempts_v2 a
  JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.event_id=a.canonical_recovery_event_id
   AND ev.owner_id=a.owner_id AND ev.shift_id=a.shift_id AND ev.original_work_id=a.original_work_id
   AND ev.source_ref=a.source_ref AND ev.source_receipt_sha256=a.verified_private_failure->>'evidence_sha256'
   AND ev.signal_kind='VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE'
   AND ev.signal_next_action='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=ev.governed_wake_worker_run_id
   AND wake.owner_id=a.owner_id AND wake.shift_id=a.shift_id AND wake.release_claim_id=ev.release_continuation_claim_id
   AND wake.operating_lane='NORMAL_SIGNED_SHIFT' AND ev.signal_next_action=ANY(wake.registered_capabilities)
  JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=wake.worker_run_id
   AND run.status='COMPLETED' AND run.worker_stage='WORKER_RESPONSE_PUBLICATION' AND run.finished_at>=a.private_model_claimed_at
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 lease ON lease.claim_id=wake.worker_lease_id
   AND lease.worker_key='preview-governed-employee-shift-worker' AND lease.released_at>=run.finished_at
   AND run.started_at>=lease.claimed_at AND run.finished_at<=lease.lease_expires_at
  JOIN reality_internal.governed_worker_release_approvals_v1 rel ON rel.claim_id=wake.release_claim_id
   AND rel.owner_id=a.owner_id AND rel.shift_id=a.shift_id AND rel.state='CLAIMED_ONCE'
   AND rel.capability_key='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'
   AND rel.release_sha=wake.running_release_sha AND rel.release_ref=wake.running_release_ref
   AND rel.approval_receipt_sha256=ev.previous_receipt_sha256
   AND rel.runtime_scope @> pg_catalog.jsonb_build_object('private_recovery_failure_v1',true,
    'maintenance_id',a.private_maintenance_id,'failed_recovery_evidence_sha256',ev.source_receipt_sha256)
  JOIN reality_internal.owner_internal_maintenance_jobs_v1 m ON m.incident_id=a.private_maintenance_id
   AND m.owner_id=a.owner_id AND m.claimed_shift_id=a.shift_id AND m.source_ref=a.source_ref
   AND m.original_customer_work_id=a.original_work_id AND m.original_job_completed=false AND m.production_changed=false
   AND m.exact_install_approval_receipt_sha256 IS NULL AND m.repaired_capability_receipt_sha256 IS NULL
  WHERE a.attempt_id::text=p_expected->>'attempt_id' AND a.attempt_number::text=p_expected->>'attempt_number'
   AND a.owner_id::text=p_expected->>'owner_id' AND a.shift_id::text=p_expected->>'shift_id'
   AND a.original_work_id=p_expected->>'original_work_id' AND a.source_commit_sha=p_expected->>'source_commit_sha'
   AND a.proposed_source_sha256=p_expected->>'proposed_sha256' AND a.model_response_id=p_expected->>'model_response_id'
   AND a.private_maintenance_id IS NOT NULL AND a.private_model_claimed_at IS NOT NULL AND a.failed_run_id IS NULL
   AND a.phase='MODEL_PATCH_RECORDED'
   AND a.verified_private_failure @> '{"provider":"PRIVATE_FROZEN_CI","result":"FAILED","read_only":true,"execution_authorized":false}'::jsonb
   AND a.source_path=a.verified_private_failure#>>'{editable_source,path}'
   AND a.source_commit_sha=a.verified_private_failure#>>'{editable_source,commit_sha}'
   AND a.source_blob_sha=a.verified_private_failure#>>'{editable_source,blob_sha}'
   AND a.verified_private_failure#>>'{provider_receipt,frozen_test_source_sha256}'~'^sha256:[a-f0-9]{64}$'
   AND a.verified_private_failure#>>'{provider_receipt,frozen_test_source_sha256}'=
    a.verified_private_failure#>>'{editable_source,frozen_test_source_sha256}'
   AND a.source_file_sha256 IS DISTINCT FROM a.proposed_source_sha256
   AND a.replacement_find IS NOT NULL AND a.replacement_with IS NOT NULL
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(g->'jobs') x
    WHERE x @> pg_catalog.jsonb_build_object('original_work_id',a.original_work_id,'source_ref',a.source_ref,
      'source_proof_sha256',a.source_proof_sha256,'independent_source_proof_verified',true));
  guard:=public.reality_read_final_loop_shared_continuity_guard_v1(r.shift_id);
  IF NOT coalesce(guard @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',r.owner_id,
   'shift_id',r.shift_id,'continuity_root_id',r.runtime_scope->>'continuity_root_id','continuity_head_sha256',r.continuity_head_sha256),false)
   OR guard->>'revision' IS DISTINCT FROM r.continuity_revision::text
  THEN RETURN NULL;END IF;
  authority:=reality_internal.read_start_job_internal_action_v1(r.owner_id,r.shift_id,
   r.runtime_scope->>'plan_fingerprint',r.private_maintenance_id,r.source_ref,'RETEST_IN_ISOLATION');
  IF NOT coalesce(authority @> '{"origin":"OWNER_EXACT_START_JOB_SCOPE","action":"RETEST_IN_ISOLATION","claim_derived":false,"installation_authorized":false}'::jsonb,false)
   OR coalesce(authority->>'scope_sha256','')!~'^sha256:[a-f0-9]{64}$'
  THEN RETURN NULL;END IF;
  IF p_expected->'require_private_stage'='true'::jsonb THEN
   stage_scope:=reality_internal.read_start_job_internal_action_v1(r.owner_id,r.shift_id,
    r.runtime_scope->>'plan_fingerprint',r.private_maintenance_id,r.source_ref,'STAGE_PRIVATE_CANDIDATE');
   IF NOT coalesce(stage_scope @> '{"origin":"OWNER_EXACT_START_JOB_SCOPE","action":"STAGE_PRIVATE_CANDIDATE","claim_derived":false,"installation_authorized":false}'::jsonb,false)
    OR stage_scope->>'scope_sha256' IS DISTINCT FROM authority->>'scope_sha256'
   THEN RETURN NULL;END IF;
  END IF;
  RETURN pg_catalog.jsonb_build_object('status','SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION',
   'attempt_id',r.attempt_id,'attempt_number',r.attempt_number,'owner_id',r.owner_id,'shift_id',r.shift_id,
   'original_work_id',r.original_work_id,'source_ref',r.source_ref,'maintenance_id',r.private_maintenance_id,
   'source_path',r.source_path,'source_commit_sha',r.source_commit_sha,'source_blob_sha',r.source_blob_sha,
   'source_file_sha256',r.source_file_sha256,'proposed_sha256',r.proposed_source_sha256,'model_response_id',r.model_response_id,
   'failure_receipt_sha256',r.verified_private_failure->>'evidence_sha256',
   'preparation_receipt_sha256',r.verified_private_failure#>>'{provider_receipt,preparation_receipt_sha256}',
   'frozen_test_source_sha256',r.verified_private_failure#>>'{provider_receipt,frozen_test_source_sha256}',
   'retest_scope_sha256',authority->>'scope_sha256','private_stage_scope_verified',stage_scope IS NOT NULL,'find',r.replacement_find,'replace',r.replacement_with,
   'read_only',true,'dispatch_authorized',false,'installation_authorized',false,'original_job_completed',false,
   'production_changed',false);
 END IF;
 IF p_expected ? 'provider' AND p_expected->>'provider' IS DISTINCT FROM 'GITHUB_ACTIONS' THEN RETURN NULL;END IF;
 SELECT a.* INTO STRICT r
 FROM reality_internal.riley_same_original_recovery_attempts_v2 a
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.original_work_id=a.original_work_id AND j.shift_id=a.shift_id
  AND j.owner_id=a.owner_id AND j.issue_url=a.source_ref
  AND j.shift_source_proof_sha256=a.source_proof_sha256
  AND j.phase='SOURCE_ADMITTED' AND j.production_changed=false
  AND j.exact_approval_receipt_ref IS NULL AND j.original_settlement_receipt_ref IS NULL
 WHERE a.shift_id=(g->>'shift_id')::uuid AND a.owner_id=(g->>'owner_id')::uuid
  -- This is the existing GitHub transport, not the private verifier's result path.
  AND a.failed_run_id IS NOT NULL
  AND a.attempt_id::text=p_expected->>'attempt_id'
  AND a.attempt_number::text=p_expected->>'attempt_number'
  AND a.original_work_id=p_expected->>'original_work_id'
  AND a.source_commit_sha=p_expected->>'source_commit_sha'
  AND a.proposed_source_sha256=p_expected->>'proposed_sha256'
  AND a.model_response_id=p_expected->>'model_response_id'
  AND a.phase IN ('MODEL_PATCH_RECORDED','CANDIDATE_STAGED','CI_FAILED','CI_PASSED')
  AND a.model_response_id ~ '^resp_[A-Za-z0-9_-]{4,160}$'
  AND a.source_commit_sha ~ '^[a-f0-9]{40}$'
  AND a.source_blob_sha ~ '^[a-f0-9]{40}$'
  AND a.proposed_source_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(g->'jobs') x
   WHERE x->>'original_work_id'=a.original_work_id
    AND x->>'source_ref'=a.source_ref
    AND x->>'source_proof_sha256'=a.source_proof_sha256
    AND x->>'original_kind'='REAL_ENGINEERING_REPAIR_ORIGINAL'
    AND x->>'phase'='SOURCE_ADMITTED'
    AND x->>'independent_source_proof_verified'='true');
 IF r.source_path<>'src/reality-riley-service-original-runtime-v1.js'
   OR r.replacement_find IS NULL OR r.replacement_with IS NULL
   OR r.attempt_number<2 OR r.attempt_number>8
 THEN RAISE EXCEPTION 'RECOVERY_CI_EXACT_SOURCE_PATH_AND_EDIT_REQUIRED'; END IF;
 -- A lost response after the terminal write must not trigger provider replay.
 -- Return only the existing pinned receipt, never edit bytes or a candidate grant.
 IF r.phase IN ('CI_FAILED','CI_PASSED') THEN
  IF r.ci_conclusion IS DISTINCT FROM (CASE WHEN r.phase='CI_FAILED' THEN 'failure' ELSE 'success' END)
   OR r.ci_verified_at IS NULL
   OR r.ci_run_id IS NULL OR r.ci_run_id<=10000
   OR r.ci_run_url IS DISTINCT FROM 'https://github.com/maloney2323/Reality/actions/runs/'||r.ci_run_id::text
   OR coalesce(r.ci_commit_sha,'') !~ '^[a-f0-9]{40}$'
   OR r.ci_commit_sha IS DISTINCT FROM r.candidate_staged_commit_sha
  THEN RAISE EXCEPTION 'RECOVERY_CI_TERMINAL_RECEIPT_MISMATCH'; END IF;
  RETURN jsonb_build_object(
   'status','SAME_ORIGINAL_RECOVERY_CI_TERMINAL_RECEIPT_READ_ONLY',
   'attempt_id',r.attempt_id,'attempt_number',r.attempt_number,
   'original_work_id',r.original_work_id,'shift_id',r.shift_id,'owner_id',r.owner_id,
   'source_commit_sha',r.source_commit_sha,'proposed_sha256',r.proposed_source_sha256,
   'model_response_id',r.model_response_id,'candidate_commit_sha',r.ci_commit_sha,
   'independent_run_id',r.ci_run_id,'independent_run_url',r.ci_run_url,
   'ci_conclusion',r.ci_conclusion,'read_only',true,'independent_ci_verified',true,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 END IF;
 RETURN jsonb_build_object(
  'status','SAME_ORIGINAL_RECOVERY_CANDIDATE_READY_FOR_CI',
  'attempt_id',r.attempt_id,'attempt_number',r.attempt_number,
  'attempt_phase',r.phase,'original_work_id',r.original_work_id,
  'shift_id',r.shift_id,'owner_id',r.owner_id,'source_ref',r.source_ref,
  'source_proof_sha256',r.source_proof_sha256,
  'source_path',r.source_path,'source_commit_sha',r.source_commit_sha,
  'source_blob_sha',r.source_blob_sha,'model_response_id',r.model_response_id,
  'proposed_sha256',r.proposed_source_sha256,
  'find',r.replacement_find,'replace',r.replacement_with,
  'candidate_staged_branch',r.candidate_staged_branch,
  'candidate_staged_commit_sha',r.candidate_staged_commit_sha,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);
EXCEPTION WHEN NO_DATA_FOUND THEN
 IF p_expected->>'provider'='PRIVATE_FROZEN_CI' THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('status','NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);
WHEN TOO_MANY_ROWS THEN RAISE EXCEPTION 'RECOVERY_CI_MULTIPLE_CANDIDATES_NO_DISPATCH';
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_exact_same_original_recovery_ci_candidate_v2(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_same_original_recovery_ci_candidate_v2(jsonb) TO service_role;

