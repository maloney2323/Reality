-- Draft read adapter for the existing exact attempt ledger; no effects.
CREATE OR REPLACE FUNCTION public.reality_read_exact_same_original_recovery_ci_candidate_v2(p_expected jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE g jsonb; r record;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RECOVERY_CI_SERVICE_ONLY'; END IF;
 g:=public.reality_read_current_shift_execution_graph_v1();
 IF g->>'status' IS DISTINCT FROM 'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'
  OR g->>'installation_authorized' IS DISTINCT FROM 'false' OR g->>'production_changed' IS DISTINCT FROM 'false'
 THEN RETURN jsonb_build_object('status','NO_OWNER_WARRANTED_RECOVERY_PATCH_FOR_CI',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false); END IF;
 IF p_expected IS NULL OR jsonb_typeof(p_expected)<>'object'
  OR coalesce(p_expected->>'attempt_id','')!~'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR p_expected->>'owner_id' IS DISTINCT FROM g->>'owner_id' OR p_expected->>'shift_id' IS DISTINCT FROM g->>'shift_id'
 THEN RETURN jsonb_build_object('status','NO_OWNER_WARRANTED_RECOVERY_PATCH_FOR_CI',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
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
 RETURN jsonb_build_object('status','NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);
WHEN TOO_MANY_ROWS THEN RAISE EXCEPTION 'RECOVERY_CI_MULTIPLE_CANDIDATES_NO_DISPATCH';
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_exact_same_original_recovery_ci_candidate_v2(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_same_original_recovery_ci_candidate_v2(jsonb) TO service_role;

