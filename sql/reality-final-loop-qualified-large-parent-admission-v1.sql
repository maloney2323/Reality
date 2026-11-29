-- Development candidate: one exact durable native PR parent from an already staged
-- complete manifest, independently reobserved under a registered signed admission
-- capability. No effect, customer acceptance, child claim or policy is granted.
BEGIN;
-- Persist the exact pre-original event on the existing release approval.
-- No new ledger or authority is created by these nullable fields.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN IF NOT EXISTS source_admission_event_id uuid,
 ADD COLUMN IF NOT EXISTS source_admission_nonce uuid,
 ADD COLUMN IF NOT EXISTS source_admission_network_request_id bigint,
 ADD COLUMN IF NOT EXISTS source_admission_queued_at timestamptz,
 ADD COLUMN IF NOT EXISTS source_admission_worker_run_id uuid,
 ADD COLUMN IF NOT EXISTS source_admission_worker_lease_id uuid;
CREATE OR REPLACE FUNCTION public.reality_admit_qualified_large_pr_parent_v1(
 p_plan_id uuid,p_worker_run_id uuid,p_fresh_plan jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE p reality_internal.final_loop_pr_source_plans_v1%ROWTYPE;
 s record;w record;t record;work text;g jsonb;scope jsonb;
BEGIN
 IF pg_catalog.current_setting('role',true) IS DISTINCT FROM 'service_role' THEN
  RAISE EXCEPTION 'LARGE_PARENT_ADMISSION_SIGNED_SERVICE_REQUIRED';END IF;
 SELECT * INTO p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=p_plan_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','LARGE_PARENT_PLAN_NOT_FOUND','original_admitted',false,'execution_authorized',false);END IF;
 -- Lock the existing shift before the manifest, consistent with staging.
 SELECT sh.* INTO s FROM reality_internal.governed_employee_shifts_v1 sh
 WHERE sh.shift_id=p.shift_id AND sh.owner_id=p.owner_id
 AND sh.plan_fingerprint=p.plan_fingerprint AND sh.authorized_at IS NOT NULL
 AND sh.closed_at IS NULL AND sh.planned_start_at<=clock_timestamp()
 AND sh.planned_end_at>clock_timestamp() AND sh.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
 FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','LARGE_PARENT_SHIFT_NOT_CURRENT','original_admitted',false,'execution_authorized',false);END IF;
 SELECT * INTO w FROM reality_internal.governed_employee_completion_warrants_v1
 WHERE shift_id=s.shift_id AND owner_id=s.owner_id AND plan_fingerprint=s.plan_fingerprint
 AND state='ACTIVE' AND mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','LARGE_PARENT_EXACT_BUSINESS_WARRANT_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 SELECT * INTO STRICT p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=p_plan_id FOR UPDATE;
 SELECT step.* INTO t FROM reality_internal.governed_employee_shift_steps_v1 step
 WHERE step.shift_id=s.shift_id AND step.source_ref=p.source_ref AND step.step_index BETWEEN 2 AND 5
 AND step.state='SOURCE_CHECKED' AND step.source_status='OPEN_PULL_REQUEST'
 AND step.proof_sha256=p.source_proof_sha256
 AND step.proof->>'kind'='GITHUB_SOURCE_READBACK' AND step.proof->>'source_url'=p.source_ref
 AND step.proof->>'provider_status'='OPEN_PULL_REQUEST' AND step.proof->>'read_only'='true'
 AND step.proof->>'production_changed'='false'
 AND step.proof_sha256='sha256:'||encode(sha256(convert_to(step.proof::text,'UTF8')),'hex')
 AND EXISTS(SELECT 1 FROM jsonb_array_elements(w.source_scope) sc WHERE sc->>'source_ref'=p.source_ref AND sc->>'step_index'=step.step_index::text);
 IF NOT FOUND OR p.source_ref !~ '^https://github[.]com/maloney2323/Reality/pull/[1-9][0-9]*$'
 THEN RETURN jsonb_build_object('status','LARGE_PARENT_EXACT_SOURCE_WARRANT_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 -- The current shared guard binds the unadmitted source and exact head. A
 -- source plan is an obligation candidate, not an already admitted work ID.
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM p.owner_id::text OR g->>'shift_id' IS DISTINCT FROM p.shift_id::text
 OR coalesce(g->>'continuity_root_id','') !~ '^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
 OR coalesce(g->>'continuity_head_sha256','') !~ '^sha256:[a-f0-9]{64}$'
 OR coalesce(g->>'revision','') !~ '^[1-9][0-9]{0,8}$'
 OR g->>'first_signal_anchor_verified' IS DISTINCT FROM 'true'
 OR g->>'worldline_parent_links_verified' IS DISTINCT FROM 'true'
 OR g->>'shift_scope_authority_event_present' IS DISTINCT FROM 'true'
 OR g->>'unverified_handoffs' IS DISTINCT FROM '0'
 OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 OR g->>'production_changed' IS DISTINCT FROM 'false'
 OR jsonb_typeof(g->'obligations') IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('status','LARGE_PARENT_CURRENT_CONTINUITY_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 -- Neither a caller-selected plan nor a started worker alone is authority.
 -- Require the actual exact release, one-use approval, and unexpired lease.
 SELECT approval.runtime_scope INTO scope FROM reality_internal.governed_signed_worker_release_wakes_v1 x
  JOIN reality_internal.signed_worker_actual_runs_v1 a ON a.run_id=x.worker_run_id
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=x.worker_lease_id
  JOIN reality_internal.governed_worker_release_approvals_v1 approval ON approval.claim_id=x.release_claim_id
  WHERE x.worker_run_id=p_worker_run_id AND x.owner_id=p.owner_id AND x.shift_id=p.shift_id
   AND x.operating_lane='NORMAL_SIGNED_SHIFT'
   AND 'ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'=ANY(x.registered_capabilities)
   AND x.running_release_sha=approval.release_sha AND x.running_release_ref=approval.release_ref
   AND x.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND approval.owner_id=p.owner_id AND approval.shift_id=p.shift_id AND approval.state='CLAIMED_ONCE'
   AND approval.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'
   AND approval.approval_receipt_sha256~'^sha256:[a-f0-9]{64}
   AND approval.runtime_scope->>'plan_fingerprint'=p.plan_fingerprint
   AND approval.runtime_scope->>'source_plan_id'=p.plan_id::text
   AND approval.runtime_scope->>'source_plan_digest_sha256'=p.database_plan_digest_sha256
   AND approval.runtime_scope->>'source_proof_sha256'=p.source_proof_sha256
   AND approval.runtime_scope->>'original_work_id' IS NULL
   AND approval.runtime_scope->>'continuity_root_id'=g->>'continuity_root_id'
   AND approval.runtime_scope->>'continuity_head_sha256'=g->>'continuity_head_sha256'
   AND approval.runtime_scope->>'continuity_revision'=g->>'revision'
   AND approval.runtime_scope->>'source_ref'=p.source_ref
   AND approval.runtime_scope->>'source_manifest_sha256'=p.source_manifest_sha256
   AND approval.runtime_scope->>'source_head_sha'=p.source_head_sha
   AND approval.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
   AND approval.runtime_scope->>'production_changed'='false'
   AND a.status='STARTED' AND a.finished_at IS NULL AND a.started_at>=clock_timestamp()-interval '3 minutes'
   AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
   AND l.lease_expires_at>clock_timestamp() AND a.started_at>=l.claimed_at;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','LARGE_PARENT_REGISTERED_SIGNED_ADMISSION_CAPABILITY_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 work:='work:'||left(encode(sha256(convert_to('reality:riley:pr-review-original-v1:'||p.owner_id::text||':'||
  p.shift_id::text||':'||p.source_ref||':'||p.source_proof_sha256,'UTF8')),'hex'),32);
 IF p.parent_original_work_id IS NOT NULL THEN
  IF p.parent_original_work_id=work AND EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 r WHERE r.original_work_id=work AND r.shift_id=p.shift_id AND r.owner_id=p.owner_id AND r.source_ref=p.source_ref AND r.source_proof_sha256=p.source_proof_sha256)
  THEN RETURN jsonb_build_object('status','LARGE_PARENT_ALREADY_BOUND_NO_REPLAY','original_admitted',false,'original_work_id',work,'execution_authorized',false);END IF;
  RAISE EXCEPTION 'LARGE_PARENT_EXISTING_BINDING_CONFLICT';
 END IF;
 IF (SELECT count(*) FROM jsonb_array_elements(g->'obligations') ob
  WHERE ob->>'source_ref'=p.source_ref AND ob->>'original_work_id' IS NULL
  AND ob->>'status'='SOURCE_NOT_ADMITTED' AND ob->>'source_proof_verified'='true'
  AND ob->>'continuity_identity_verified'='true' AND ob->>'execution_permitted_by_handoff'='false')<>1
 THEN RETURN jsonb_build_object('status','LARGE_PARENT_EXACT_UNADMITTED_CONTINUITY_SOURCE_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 -- A second signed worker must independently reobserve the complete identical
 -- non-draft manifest. The historical source_plan and digest never change.
 IF p.parent_source_phase IS DISTINCT FROM 'NOT_ADMITTED'
 OR p.state IS DISTINCT FROM 'PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'
 OR p.source_plan->>'status' IS DISTINCT FROM 'FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING'
 OR p.source_plan->>'native_phase' IS DISTINCT FROM 'NOT_ADMITTED'
 OR p.source_plan->>'original_work_id' IS NOT NULL
 OR p.source_plan->>'source_manifest_complete' IS DISTINCT FROM 'true'
 OR p.source_plan->>'source_manifest_sha256' IS DISTINCT FROM p.source_manifest_sha256
 OR p.source_plan->>'frozen_source_proof_sha256' IS DISTINCT FROM p.source_proof_sha256
 OR p.source_plan->>'source_ref' IS DISTINCT FROM p.source_ref
 OR p.source_plan->>'owner_id' IS DISTINCT FROM p.owner_id::text
 OR p.source_plan->>'shift_id' IS DISTINCT FROM p.shift_id::text
 OR p.database_plan_digest_sha256 IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(p.source_plan::text,'UTF8')),'hex')
 OR p_fresh_plan IS DISTINCT FROM p.source_plan
 OR p.staging_worker_run_id=p_worker_run_id
 OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 a WHERE a.run_id=p.staging_worker_run_id AND a.status='COMPLETED' AND a.finished_at>=p.staged_at)
 THEN RETURN jsonb_build_object('status','LARGE_PARENT_INDEPENDENT_CURRENT_MANIFEST_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 r WHERE r.shift_id=p.shift_id AND r.source_ref=p.source_ref)
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_pr_source_plans_v1 other WHERE other.shift_id=p.shift_id AND other.source_ref=p.source_ref AND other.plan_id<>p.plan_id AND other.parent_original_work_id IS NOT NULL)
 THEN RETURN jsonb_build_object('status','LARGE_PARENT_EXISTING_ORIGINAL_RECONCILIATION_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 -- Native BLOCKED is intentional: the legacy native <=8-file executor cannot
 -- run this parent. Existing child preflight must independently bind exact
 -- owner acceptance, review scopes, authority and outcome.
 INSERT INTO reality_internal.riley_pr_review_originals_v1
  (shift_id,owner_id,original_work_id,source_ref,source_proof_sha256,phase,attempts)
 VALUES(p.shift_id,p.owner_id,work,p.source_ref,p.source_proof_sha256,'BLOCKED',0);
 UPDATE reality_internal.final_loop_pr_source_plans_v1
 SET parent_original_work_id=work,parent_source_phase='BLOCKED'
 WHERE plan_id=p.plan_id AND parent_original_work_id IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'LARGE_PARENT_BINDING_RACE';END IF;
 RETURN jsonb_build_object('status','LARGE_PARENT_NATIVE_ORIGINAL_BOUND_PENDING_ACCEPTANCE',
  'owner_id',p.owner_id,'shift_id',p.shift_id,'source_ref',p.source_ref,'plan_id',p.plan_id,
  'original_work_id',work,'source_manifest_sha256',p.source_manifest_sha256,
  'original_admitted',true,'original_job_completed',false,'child_original_admitted',false,
  'owner_approval_granted',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_admit_qualified_large_pr_parent_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_admit_qualified_large_pr_parent_v1(uuid,uuid,jsonb) TO service_role;
COMMIT;

   -- A release witness or JS claim alone is not durable source authority.
   AND approval.source_admission_event_id=p.plan_id
   AND approval.source_admission_nonce IS NOT NULL
   AND approval.source_admission_network_request_id>0
   AND approval.source_admission_queued_at<=a.started_at
   AND a.started_at<approval.source_admission_queued_at+interval '5 minutes'
   AND approval.source_admission_worker_run_id=a.run_id
   AND approval.source_admission_worker_lease_id=l.claim_id
   AND approval.runtime_scope->>'plan_fingerprint'=p.plan_fingerprint
   AND approval.runtime_scope->>'source_plan_id'=p.plan_id::text
   AND approval.runtime_scope->>'source_plan_digest_sha256'=p.database_plan_digest_sha256
   AND approval.runtime_scope->>'source_proof_sha256'=p.source_proof_sha256
   AND approval.runtime_scope->>'original_work_id' IS NULL
   AND approval.runtime_scope->>'continuity_root_id'=g->>'continuity_root_id'
   AND approval.runtime_scope->>'continuity_head_sha256'=g->>'continuity_head_sha256'
   AND approval.runtime_scope->>'continuity_revision'=g->>'revision'
   AND approval.runtime_scope->>'source_ref'=p.source_ref
   AND approval.runtime_scope->>'source_manifest_sha256'=p.source_manifest_sha256
   AND approval.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
   AND approval.runtime_scope->>'production_changed'='false'
   AND a.status='STARTED' AND a.finished_at IS NULL AND a.started_at>=clock_timestamp()-interval '3 minutes'
   AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
   AND l.lease_expires_at>clock_timestamp() AND a.started_at>=l.claimed_at;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','LARGE_PARENT_REGISTERED_SIGNED_ADMISSION_CAPABILITY_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 work:='work:'||left(encode(sha256(convert_to('reality:riley:pr-review-original-v1:'||p.owner_id::text||':'||
  p.shift_id::text||':'||p.source_ref||':'||p.source_proof_sha256,'UTF8')),'hex'),32);
 IF p.parent_original_work_id IS NOT NULL THEN
  IF p.parent_original_work_id=work AND EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 r WHERE r.original_work_id=work AND r.shift_id=p.shift_id AND r.owner_id=p.owner_id AND r.source_ref=p.source_ref AND r.source_proof_sha256=p.source_proof_sha256)
  THEN RETURN jsonb_build_object('status','LARGE_PARENT_ALREADY_BOUND_NO_REPLAY','original_admitted',false,'original_work_id',work,'execution_authorized',false);END IF;
  RAISE EXCEPTION 'LARGE_PARENT_EXISTING_BINDING_CONFLICT';
 END IF;
 IF (SELECT count(*) FROM jsonb_array_elements(g->'obligations') ob
  WHERE ob->>'source_ref'=p.source_ref AND ob->>'original_work_id' IS NULL
  AND ob->>'status'='SOURCE_NOT_ADMITTED' AND ob->>'source_proof_verified'='true'
  AND ob->>'continuity_identity_verified'='true' AND ob->>'execution_permitted_by_handoff'='false')<>1
 THEN RETURN jsonb_build_object('status','LARGE_PARENT_EXACT_UNADMITTED_CONTINUITY_SOURCE_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 -- A second signed worker must independently reobserve the complete identical
 -- non-draft manifest. The historical source_plan and digest never change.
 IF p.parent_source_phase IS DISTINCT FROM 'NOT_ADMITTED'
 OR p.state IS DISTINCT FROM 'PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'
 OR p.source_plan->>'status' IS DISTINCT FROM 'FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING'
 OR p.source_plan->>'native_phase' IS DISTINCT FROM 'NOT_ADMITTED'
 OR p.source_plan->>'original_work_id' IS NOT NULL
 OR p.source_plan->>'source_manifest_complete' IS DISTINCT FROM 'true'
 OR p.source_plan->>'source_manifest_sha256' IS DISTINCT FROM p.source_manifest_sha256
 OR p.source_plan->>'frozen_source_proof_sha256' IS DISTINCT FROM p.source_proof_sha256
 OR p.source_plan->>'source_ref' IS DISTINCT FROM p.source_ref
 OR p.source_plan->>'owner_id' IS DISTINCT FROM p.owner_id::text
 OR p.source_plan->>'shift_id' IS DISTINCT FROM p.shift_id::text
 OR p.database_plan_digest_sha256 IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(p.source_plan::text,'UTF8')),'hex')
 OR p_fresh_plan IS DISTINCT FROM p.source_plan
 OR p.staging_worker_run_id=p_worker_run_id
 OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 a WHERE a.run_id=p.staging_worker_run_id AND a.status='COMPLETED' AND a.finished_at>=p.staged_at)
 THEN RETURN jsonb_build_object('status','LARGE_PARENT_INDEPENDENT_CURRENT_MANIFEST_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 r WHERE r.shift_id=p.shift_id AND r.source_ref=p.source_ref)
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_pr_source_plans_v1 other WHERE other.shift_id=p.shift_id AND other.source_ref=p.source_ref AND other.plan_id<>p.plan_id AND other.parent_original_work_id IS NOT NULL)
 THEN RETURN jsonb_build_object('status','LARGE_PARENT_EXISTING_ORIGINAL_RECONCILIATION_REQUIRED','original_admitted',false,'execution_authorized',false);END IF;
 -- Native BLOCKED is intentional: the legacy native <=8-file executor cannot
 -- run this parent. Existing child preflight must independently bind exact
 -- owner acceptance, review scopes, authority and outcome.
 INSERT INTO reality_internal.riley_pr_review_originals_v1
  (shift_id,owner_id,original_work_id,source_ref,source_proof_sha256,phase,attempts)
 VALUES(p.shift_id,p.owner_id,work,p.source_ref,p.source_proof_sha256,'BLOCKED',0);
 UPDATE reality_internal.final_loop_pr_source_plans_v1
 SET parent_original_work_id=work,parent_source_phase='BLOCKED'
 WHERE plan_id=p.plan_id AND parent_original_work_id IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'LARGE_PARENT_BINDING_RACE';END IF;
 RETURN jsonb_build_object('status','LARGE_PARENT_NATIVE_ORIGINAL_BOUND_PENDING_ACCEPTANCE',
  'owner_id',p.owner_id,'shift_id',p.shift_id,'source_ref',p.source_ref,'plan_id',p.plan_id,
  'original_work_id',work,'source_manifest_sha256',p.source_manifest_sha256,
  'original_admitted',true,'original_job_completed',false,'child_original_admitted',false,
  'owner_approval_granted',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_admit_qualified_large_pr_parent_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_admit_qualified_large_pr_parent_v1(uuid,uuid,jsonb) TO service_role;
COMMIT;
