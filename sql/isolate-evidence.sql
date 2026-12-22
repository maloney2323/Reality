-- Use the existing Continuity condition/event inbox and signed release wake.
-- This scope never creates a release, grants authority, or calls a provider.
ALTER TABLE reality_internal.final_loop_resume_conditions_v1
 DROP CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check,
 ADD CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
  'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION',
  'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION','VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE'));
ALTER TABLE reality_internal.final_loop_resume_events_v1
 DROP CONSTRAINT final_loop_resume_events_v1_signal_kind_check,
 ADD CONSTRAINT final_loop_resume_events_v1_signal_kind_check CHECK(signal_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
  'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION',
  'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION','VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE'));

-- One read-only selector for pre-release qualification and the later
-- signed wake. Only the wake holds the existing per-original lock.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_github_recovery_failure_evidence_v2(
 p_owner uuid,p_shift uuid,original text,source text,source_proof text
) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path='' AS $proof$
DECLARE prior record; failed record; proof text;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_owner IS NULL OR p_shift IS NULL
  OR coalesce(original,'')!~'^work:[a-f0-9]{32}$' OR coalesce(source,'')=''
  OR coalesce(source_proof,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL;END IF;
 -- No shift-wide choice. The original and source are pinned by the signed
 -- release. The verifier's actual failed CI determines the evidence digest.
 PERFORM 1 FROM reality_internal.riley_unattended_repair_originals_v1 o
 WHERE o.owner_id=p_owner AND o.shift_id=p_shift AND o.original_work_id=original
  AND o.issue_url=source AND o.shift_source_proof_sha256=source_proof
  AND o.phase='SOURCE_ADMITTED' AND o.exact_approval_receipt_ref IS NULL
  AND o.original_settlement_receipt_ref IS NULL AND o.production_changed IS FALSE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT * INTO prior FROM reality_internal.riley_same_original_recovery_attempts_v2 x
 WHERE x.owner_id=p_owner AND x.shift_id=p_shift AND x.original_work_id=original
 ORDER BY x.attempt_number DESC LIMIT 1;
 IF FOUND THEN
  IF prior.phase IS DISTINCT FROM 'CI_FAILED' OR prior.ci_conclusion IS DISTINCT FROM 'failure'
   OR prior.ci_verified_at IS NULL OR prior.attempt_number>=8
  THEN RETURN NULL;END IF;
  SELECT prior.ci_run_id AS run_id,prior.ci_commit_sha AS commit_sha,prior.proposed_source_sha256 AS candidate_sha,
   prior.ci_run_url AS run_url INTO failed;
 ELSE
  SELECT p.independent_run_id AS run_id,p.tested_commit_sha AS commit_sha,p.proposed_sha256 AS candidate_sha,
   p.independent_run_url AS run_url INTO STRICT failed FROM reality_internal.riley_auto_corrective_ci_proofs_v1 p
  JOIN reality_internal.riley_native_model_revisions_v1 m
   ON m.original_work_id=p.original_work_id AND m.owner_id=p.owner_id AND m.shift_id=p.shift_id
   AND m.model_response_id=p.model_response_id AND m.proposed_source_sha256=p.proposed_sha256
  WHERE p.owner_id=p_owner AND p.shift_id=p_shift AND p.original_work_id=original AND p.conclusion='failure'
   AND p.checked_at IS NOT NULL AND m.source_path='src/reality-riley-service-original-runtime-v1.js';
 END IF;
 IF failed.run_id IS NULL OR failed.run_id<=10000
  OR failed.run_url IS DISTINCT FROM 'https://github.com/maloney2323/Reality/actions/runs/'||failed.run_id::text
  OR coalesce(failed.commit_sha,'')!~'^[a-f0-9]{40}$' OR coalesce(failed.candidate_sha,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL;END IF;
 proof:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.jsonb_build_object('schema','exact-same-original-ci-failure-v2','original_work_id',original,
   'owner_id',p_owner,'shift_id',p_shift,'source_ref',source,'source_proof_sha256',source_proof,
   'failed_run_id',failed.run_id,'failed_commit_sha',failed.commit_sha,'failed_candidate_sha256',failed.candidate_sha)::text,'UTF8')),'hex');
 RETURN pg_catalog.jsonb_build_object('schema','reality-verified-recovery-failure-v1',
  'provider','GITHUB_ACTIONS','evidence_sha256',proof,'owner_id',p_owner,'shift_id',p_shift,
  'original_work_id',original,'source_ref',source,'source_proof_sha256',source_proof,
  'tested_commit_sha',failed.commit_sha,'tested_subject_sha256',failed.candidate_sha,
  'tested_subject_kind','PROPOSED_SOURCE_BYTES','result','FAILED','read_only',true,'execution_authorized',false,
  'provider_receipt',pg_catalog.jsonb_build_object('run_id',failed.run_id,'run_url',failed.run_url));
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $proof$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_github_recovery_failure_evidence_v2(uuid,uuid,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_github_recovery_failure_evidence_v2(uuid,uuid,text,text,text) TO service_role;

-- Keep the old signed GitHub worker's digest and claim protocol unchanged.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_same_original_recovery_failure_v2(
 p_owner uuid,p_shift uuid,original text,source text,source_proof text
) RETURNS text LANGUAGE sql STABLE SET search_path='' AS $legacy$
 SELECT reality_internal.read_exact_github_recovery_failure_evidence_v2(p_owner,p_shift,original,source,source_proof)->>'evidence_sha256'
$legacy$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_same_original_recovery_failure_v2(uuid,uuid,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_same_original_recovery_failure_v2(uuid,uuid,text,text,text) TO service_role;

-- Existing canonical release qualification reads this before any packet is
-- prepared. Matching evidence is not an authorization or an activation.
CREATE OR REPLACE FUNCTION public.reality_read_exact_recovery_release_evidence_v2(
 p_owner uuid,p_shift uuid,p_work text,p_source text,p_source_proof text,
 p_root uuid,p_head text,p_revision bigint,p_plan_fingerprint text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $read_release$
DECLARE g jsonb; proof text; matched integer; failure_evidence jsonb; private_failure jsonb; private_authority jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_root IS NULL OR p_revision<1
  OR coalesce(p_head,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_plan_fingerprint,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
  'owner_id',p_owner,'shift_id',p_shift,'continuity_root_id',p_root,'continuity_head_sha256',p_head),false)
  OR g->>'revision' IS DISTINCT FROM p_revision::text
 THEN RETURN NULL;END IF;
 SELECT count(*) INTO matched FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE s.owner_id=p_owner AND s.shift_id=p_shift AND s.plan_fingerprint=p_plan_fingerprint
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.planned_start_at<=pg_catalog.statement_timestamp() AND s.planned_end_at>pg_catalog.statement_timestamp()
  AND w.state='ACTIVE' AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) e
   WHERE e->>'source_ref'=p_source);
 IF matched<>1 THEN RETURN NULL;END IF;
 failure_evidence:=reality_internal.read_exact_github_recovery_failure_evidence_v2(p_owner,p_shift,p_work,p_source,p_source_proof);
 IF pg_catalog.to_regprocedure('reality_internal.read_exact_private_recovery_failure_evidence_v1(uuid,uuid,text,text,text,uuid,text,bigint)') IS NOT NULL THEN
  EXECUTE 'SELECT reality_internal.read_exact_private_recovery_failure_evidence_v1($1,$2,$3,$4,$5,$6,$7,$8)'
   INTO private_failure USING p_owner,p_shift,p_work,p_source,p_source_proof,p_root,p_head,p_revision;
 END IF;
 -- This qualifier may read both providers, but the old GitHub-specific model
 -- lease must never be issued against private evidence. Fail closed if two
 -- different failures could be interpreted as the next input.
 IF failure_evidence IS NOT NULL AND private_failure IS NOT NULL THEN RETURN NULL;END IF;
 IF private_failure IS NOT NULL THEN
  IF coalesce(private_failure->>'maintenance_id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
   OR pg_catalog.to_regprocedure('reality_internal.read_start_job_internal_action_v1(uuid,uuid,text,uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  EXECUTE 'SELECT reality_internal.read_start_job_internal_action_v1($1,$2,$3,$4,$5,$6)'
   INTO private_authority USING p_owner,p_shift,p_plan_fingerprint,(private_failure->>'maintenance_id')::uuid,p_source,'REFINE_PRIVATE_CANDIDATE';
  IF NOT coalesce(private_authority @> '{"origin":"OWNER_EXACT_START_JOB_SCOPE","action":"REFINE_PRIVATE_CANDIDATE","claim_derived":false,"installation_authorized":false}'::jsonb,false)
   OR coalesce(private_authority->>'scope_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(private_authority->>'planned_end_at','')='' OR (private_authority->>'planned_end_at')::timestamptz<=clock_timestamp()
  THEN RETURN NULL;END IF;
 END IF;
 failure_evidence:=coalesce(failure_evidence,private_failure);
 proof:=failure_evidence->>'evidence_sha256';
 IF proof IS NULL OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.owner_id=p_owner AND e.shift_id=p_shift AND e.original_work_id=p_work AND e.source_ref=p_source
   AND e.signal_kind='VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE'
   AND (e.state='SHADOW_PENDING' OR e.source_receipt_sha256=proof))
 THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('status',CASE WHEN private_failure IS NOT NULL
   THEN 'EXACT_PRIVATE_RECOVERY_RELEASE_EVIDENCE_READ_ONLY' ELSE 'EXACT_RECOVERY_RELEASE_EVIDENCE_READ_ONLY' END,
  'failure_evidence',failure_evidence,
  'owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
  'source_proof_sha256',p_source_proof,'continuity_root_id',p_root,'continuity_head_sha256',p_head,
  'continuity_revision',p_revision,'plan_fingerprint',p_plan_fingerprint,'failed_recovery_evidence_sha256',proof,
  'read_only',true,'execution_authorized',false,'release_activated',false,'production_changed',false)
  || CASE WHEN private_failure IS NOT NULL THEN pg_catalog.jsonb_build_object(
   'private_recovery_failure_v1',true,'maintenance_id',private_failure->>'maintenance_id',
   'refinement_scope_sha256',private_authority->>'scope_sha256') ELSE '{}'::jsonb END;
END $read_release$;
REVOKE ALL ON FUNCTION public.reality_read_exact_recovery_release_evidence_v2(uuid,uuid,text,text,text,uuid,text,bigint,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_recovery_release_evidence_v2(uuid,uuid,text,text,text,uuid,text,bigint,text) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_exact_same_original_recovery_wake_v2(p_release_claim_id uuid)
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $exact_recovery$
DECLARE a record; g jsonb; qualification jsonb; original text; source text; source_proof text;
 proof text; rev bigint; h text; ev uuid;
 kind constant text:='VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE';
 action constant text:='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY';
BEGIN
 SELECT ar.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 ar
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=ar.shift_id AND s.owner_id=ar.owner_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE ar.claim_id=p_release_claim_id AND ar.capability_key=action AND ar.state='CLAIMED_ONCE' AND ar.expires_at>pg_catalog.clock_timestamp()
  AND reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE AND ar.runtime_scope->>'runtime_database_project_ref'='txqgqqievsttobujcsli'
  AND ar.provider_alias_observed_at>=ar.claimed_at
  AND ar.provider_alias_observed_deployment_id=ar.runtime_scope->>'target_deployment_id'
  AND ar.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND ar.runtime_scope @> '{"same_original_recovery_v2":true,"target_environment":"ISOLATED_PREVIEW","authority_lane":"ISOLATED_EXACT_RECOVERY","replay_authorized":false,"installation_authorized":false,"exact_runtime_database_contract_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND ar.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
  AND ar.runtime_scope->>'continuity_revision'~'^[1-9][0-9]{0,15}$'
  AND w.state='ACTIVE' AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp()
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) x
   WHERE x->>'source_ref'=ar.runtime_scope->>'source_ref')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n
   WHERE n.scheduled_alias=ar.scheduled_alias AND n.claim_id<>ar.claim_id
    AND n.provider_alias_observed_at>=ar.provider_alias_observed_at)
 FOR UPDATE OF ar;
 original:=a.runtime_scope->>'original_work_id';source:=a.runtime_scope->>'source_ref';
 source_proof:=a.runtime_scope->>'source_proof_sha256';
 rev:=(a.runtime_scope->>'continuity_revision')::bigint;h:=a.runtime_scope->>'continuity_head_sha256';
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(a.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR g->>'owner_id' IS DISTINCT FROM a.owner_id::text OR g->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR coalesce(g->>'continuity_root_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR g->>'continuity_root_id' IS DISTINCT FROM a.runtime_scope->>'continuity_root_id'
  OR g->>'continuity_head_sha256' IS DISTINCT FROM h OR g->>'revision' IS DISTINCT FROM rev::text
 THEN RETURN NULL;END IF;

 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(original));
 IF a.runtime_scope->>'private_recovery_failure_v1'='true' THEN
  qualification:=public.reality_read_exact_recovery_release_evidence_v2(
   a.owner_id,a.shift_id,original,source,source_proof,(g->>'continuity_root_id')::uuid,h,rev,a.runtime_scope->>'plan_fingerprint');
  IF NOT coalesce(qualification @> pg_catalog.jsonb_build_object(
   'status','EXACT_PRIVATE_RECOVERY_RELEASE_EVIDENCE_READ_ONLY','private_recovery_failure_v1',true,
   'maintenance_id',a.runtime_scope->>'maintenance_id','refinement_scope_sha256',a.runtime_scope->>'refinement_scope_sha256',
   'read_only',true,'execution_authorized',false),false)
   OR coalesce(a.runtime_scope->>'refinement_scope_sha256','')!~'^sha256:[a-f0-9]{64}$'
  THEN RETURN NULL;END IF;
  proof:=qualification->>'failed_recovery_evidence_sha256';
 ELSE
  IF a.runtime_scope ? 'private_recovery_failure_v1' OR a.runtime_scope ? 'refinement_scope_sha256' THEN RETURN NULL;END IF;
  proof:=reality_internal.read_exact_same_original_recovery_failure_v2(a.owner_id,a.shift_id,original,source,source_proof);
 END IF;
 IF proof IS NULL THEN RETURN NULL;END IF;
 IF proof IS DISTINCT FROM a.runtime_scope->>'failed_recovery_evidence_sha256'
  OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.original_work_id=original
    AND p.signal_kind=kind AND (p.state='SHADOW_PENDING' OR p.source_receipt_sha256=proof))
 THEN RETURN NULL;END IF;

 INSERT INTO reality_internal.final_loop_resume_conditions_v1
 (owner_id,shift_id,original_work_id,source_ref,condition_kind,continuity_head_sha256,
  continuity_revision,subscribed_receipt_sha256,next_qualified_action,unresolved_proof_gates,proposed_transition,state,last_signaled_receipt_sha256)
 VALUES(a.owner_id,a.shift_id,original,source,kind,h,rev,a.approval_receipt_sha256,action,'[]'::jsonb,'RECOVER','SHADOW_SIGNALED',proof)
 ON CONFLICT(shift_id,original_work_id,condition_kind) DO UPDATE
 SET continuity_head_sha256=excluded.continuity_head_sha256,continuity_revision=excluded.continuity_revision,
  subscribed_receipt_sha256=excluded.subscribed_receipt_sha256,last_signaled_receipt_sha256=excluded.last_signaled_receipt_sha256,
  updated_at=clock_timestamp()
 WHERE final_loop_resume_conditions_v1.owner_id=excluded.owner_id
  AND final_loop_resume_conditions_v1.source_ref=excluded.source_ref
  AND final_loop_resume_conditions_v1.continuity_revision<=excluded.continuity_revision;
 IF NOT FOUND THEN RETURN NULL;END IF;

 INSERT INTO reality_internal.final_loop_resume_events_v1
 (owner_id,shift_id,original_work_id,source_ref,signal_kind,continuity_head_sha256,continuity_revision,
  previous_receipt_sha256,source_receipt_sha256,event_causality_sha256,signal_next_action,release_continuation_claim_id,
  governed_wake_requested_at)
 VALUES(a.owner_id,a.shift_id,original,source,kind,h,rev,a.approval_receipt_sha256,proof,
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   a.shift_id::text||'|'||original||'|'||h||'|'||rev::text||'|'||a.approval_receipt_sha256||'|'||proof,'UTF8')),'hex'),
  action,a.claim_id,clock_timestamp()) ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 RETURN ev;
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $exact_recovery$;
REVOKE ALL ON FUNCTION reality_internal.stage_exact_same_original_recovery_wake_v2(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.stage_exact_same_original_recovery_wake_v2(uuid) TO service_role;
