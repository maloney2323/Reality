-- Candidate for independent benchmark qualification; does not enable a wake or release.
ALTER TABLE reality_internal.riley_same_original_recovery_attempts_v2
 ADD COLUMN IF NOT EXISTS canonical_recovery_event_id uuid;
CREATE UNIQUE INDEX IF NOT EXISTS riley_recovery_one_attempt_per_canonical_event_v2
 ON reality_internal.riley_same_original_recovery_attempts_v2(canonical_recovery_event_id)
 WHERE canonical_recovery_event_id IS NOT NULL;


CREATE OR REPLACE FUNCTION reality_internal.read_exact_same_original_recovery_wake_v2(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $wake$
DECLARE signed record; guard jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RECOVERY_SERVICE_ROLE_ONLY';END IF;
 -- The event, running release and live lease must all independently name
 -- the same existing obligation. An ordinary evidence wake cannot start a model.
 SELECT e.*,a.runtime_scope,w.running_release_sha INTO signed
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id=e.governed_wake_worker_run_id AND w.owner_id=e.owner_id
  AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
  AND w.worker_lease_id=p_lease_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a
  ON a.claim_id=w.release_claim_id AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id
  AND a.release_sha=w.running_release_sha
 JOIN reality_internal.governed_employee_shifts_v1 sh ON sh.shift_id=e.shift_id AND sh.owner_id=e.owner_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 grant_row
  ON grant_row.owner_id=sh.owner_id AND grant_row.shift_id=sh.shift_id AND grant_row.plan_fingerprint=sh.plan_fingerprint
 WHERE e.event_id=p_event_id AND w.worker_run_id=p_worker_run_id
  AND e.state='SHADOW_PENDING' AND e.signal_next_action='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'
  AND e.governed_wake_request_id IS NOT NULL AND e.governed_wake_queued_at>clock_timestamp()-interval '5 minutes'
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>clock_timestamp() AND run.status='STARTED' AND run.finished_at IS NULL
  AND run.started_at>=l.claimed_at AND w.recorded_at>=run.started_at
  AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL
  AND sh.planned_start_at<=clock_timestamp() AND sh.planned_end_at>clock_timestamp() AND grant_row.state='ACTIVE'
  AND a.state='CLAIMED_ONCE' AND a.provider_alias_observed_at>=a.claimed_at
  AND a.capability_key='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'
  AND a.capability_key=ANY(w.registered_capabilities)
  AND a.runtime_scope @> pg_catalog.jsonb_build_object(
   'same_original_recovery_v2',true,'target_environment','CANONICAL_BENCHMARK_PREVIEW',
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'plan_fingerprint',sh.plan_fingerprint,
   'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
   'failed_recovery_evidence_sha256',e.source_receipt_sha256)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 FOR UPDATE OF e,l,a,grant_row;
 IF NOT FOUND THEN RETURN NULL;END IF;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(signed.shift_id);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR guard->>'owner_id' IS DISTINCT FROM signed.owner_id::text
  OR guard->>'shift_id' IS DISTINCT FROM signed.shift_id::text
  OR coalesce(guard->>'continuity_root_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR guard->>'continuity_root_id' IS DISTINCT FROM signed.runtime_scope->>'continuity_root_id'
  OR guard->>'continuity_head_sha256' IS DISTINCT FROM signed.continuity_head_sha256
  OR guard->>'revision' IS DISTINCT FROM signed.continuity_revision::text
 THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object(
  'owner_id',signed.owner_id,'shift_id',signed.shift_id,'original_work_id',signed.original_work_id,
  'source_ref',signed.source_ref,'source_receipt_sha256',signed.source_receipt_sha256,'running_release_sha',signed.running_release_sha,
  'continuity_root_id',guard->>'continuity_root_id','continuity_head_sha256',signed.continuity_head_sha256,
  'continuity_revision',signed.continuity_revision,'runtime_scope',signed.runtime_scope);
END $wake$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_same_original_recovery_wake_v2(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_same_original_recovery_wake_v2(uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_claim_exact_same_original_recovery_v2(p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE g jsonb; signed record; prior record; r record; prev record; active_count integer; evidence_hash text; failure_evidence jsonb; denied jsonb:='{"status":"EXACT_SAME_ORIGINAL_RECOVERY_SCOPE_UNVERIFIED","model_invocation_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb; 
 v_next integer; v_previous uuid; v_failed_run bigint; v_failed_commit text;
 v_failed_hash text; private_maintenance uuid; private_authority jsonb; private_source jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RECOVERY_SERVICE_ROLE_ONLY'; END IF;
 SELECT * INTO signed FROM pg_catalog.jsonb_to_record(
  reality_internal.read_exact_same_original_recovery_wake_v2(p_event_id,p_worker_run_id,p_lease_id)) AS x(
  owner_id uuid,shift_id uuid,original_work_id text,source_ref text,source_receipt_sha256 text,
  running_release_sha text,continuity_root_id uuid,continuity_head_sha256 text,continuity_revision bigint,runtime_scope jsonb);
 IF signed.owner_id IS NULL THEN RETURN denied;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.riley_same_original_recovery_attempts_v2 x
  WHERE x.canonical_recovery_event_id=p_event_id) THEN
  RETURN denied||'{"status":"EXACT_SAME_ORIGINAL_RECOVERY_EVENT_ALREADY_USED"}'::jsonb;
 END IF;
 g:=public.reality_read_current_shift_execution_graph_v1();
 IF g->>'status' IS DISTINCT FROM 'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'
   OR g->>'shift_id' IS DISTINCT FROM signed.shift_id::text OR g->>'owner_id' IS DISTINCT FROM signed.owner_id::text
   OR g->>'installation_authorized' IS DISTINCT FROM 'false'
   OR g->>'production_changed' IS DISTINCT FROM 'false'
   OR g->>'completion_bound' IS DISTINCT FROM 'true'
 THEN RETURN jsonb_build_object('status','NO_VERIFIED_COMPLETION_WARRANT_RECOVERY',
   'model_invocation_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false); END IF;
 -- Use the same signed wake and attempt table for private evidence. The
 -- source and authority are reread under the wake locks; neither the caller
 -- nor the provider receipt can grant refinement by itself.
 IF signed.runtime_scope @> '{"private_recovery_failure_v1":true}'::jsonb THEN
  IF coalesce(signed.runtime_scope->>'maintenance_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
   OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(g->'jobs') j
    WHERE j @> pg_catalog.jsonb_build_object('original_work_id',signed.original_work_id,'source_ref',signed.source_ref,
     'source_proof_sha256',signed.runtime_scope->>'source_proof_sha256','independent_source_proof_verified',true))
  THEN RETURN denied; END IF;
  private_maintenance:=(signed.runtime_scope->>'maintenance_id')::uuid;
  private_authority:=reality_internal.read_start_job_internal_action_v1(signed.owner_id,signed.shift_id,
   signed.runtime_scope->>'plan_fingerprint',private_maintenance,signed.source_ref,'REFINE_PRIVATE_CANDIDATE');
  IF NOT coalesce(private_authority @> '{"origin":"OWNER_EXACT_START_JOB_SCOPE","action":"REFINE_PRIVATE_CANDIDATE","claim_derived":false,"installation_authorized":false}'::jsonb,false)
   OR (private_authority->>'scope_sha256') IS DISTINCT FROM (signed.runtime_scope->>'refinement_scope_sha256')
  THEN RETURN denied; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(signed.original_work_id));
  PERFORM 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
  WHERE m.incident_id=private_maintenance AND m.owner_id=signed.owner_id AND m.claimed_shift_id=signed.shift_id
   AND m.original_customer_work_id=signed.original_work_id AND m.source_ref=signed.source_ref
   AND m.original_job_completed=false AND m.production_changed=false
   AND m.exact_install_approval_receipt_sha256 IS NULL AND m.repaired_capability_receipt_sha256 IS NULL
  FOR UPDATE OF m;
  IF NOT FOUND THEN RETURN denied; END IF;
  failure_evidence:=reality_internal.read_exact_private_recovery_failure_evidence_v1(
   signed.owner_id,signed.shift_id,signed.original_work_id,signed.source_ref,signed.runtime_scope->>'source_proof_sha256',
   signed.continuity_root_id,signed.continuity_head_sha256,signed.continuity_revision);
  IF NOT coalesce(failure_evidence @> pg_catalog.jsonb_build_object(
   'provider','PRIVATE_FROZEN_CI','maintenance_id',private_maintenance,'evidence_sha256',signed.source_receipt_sha256,
   'result','FAILED','read_only',true,'execution_authorized',false),false)
  THEN RETURN denied; END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.riley_same_original_recovery_attempts_v2 a
   WHERE a.original_work_id=signed.original_work_id)
  THEN RETURN denied||'{"status":"EXISTING_SAME_ORIGINAL_RECOVERY_NO_REPLAY"}'::jsonb;END IF;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
   WHERE l.claim_id=p_lease_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
   OR (private_authority->>'planned_end_at')::timestamptz<=pg_catalog.clock_timestamp()
  THEN RETURN denied; END IF;
  private_source:=failure_evidence->'editable_source';
  INSERT INTO reality_internal.riley_same_original_recovery_attempts_v2(
   original_work_id,owner_id,shift_id,attempt_number,source_ref,source_proof_sha256,
   source_path,failed_commit_sha,failed_candidate_sha256,canonical_recovery_event_id,private_maintenance_id,verified_private_failure)
  VALUES(signed.original_work_id,signed.owner_id,signed.shift_id,2,signed.source_ref,signed.runtime_scope->>'source_proof_sha256',
   private_source->>'path',private_source->>'commit_sha',failure_evidence->>'tested_subject_sha256',
   p_event_id,private_maintenance,failure_evidence)
  ON CONFLICT DO NOTHING RETURNING * INTO r;
  IF NOT FOUND THEN RETURN denied||'{"status":"EXISTING_SAME_ORIGINAL_RECOVERY_NO_REPLAY"}'::jsonb;END IF;
  RETURN denied||pg_catalog.jsonb_build_object('status','SAME_ORIGINAL_PRIVATE_RECOVERY_ATTEMPT_RESERVED',
   'attempt_id',r.attempt_id,'request_id',r.request_id,'attempt_number',r.attempt_number,
   'canonical_recovery_event_id',p_event_id,'original_work_id',r.original_work_id,
   'failure_evidence',failure_evidence,'dispatch_authorized',false);
 END IF;
 -- Old verified CI supplies the first recovery failure. Exact owner/source
 -- proof is rechecked from the original authorized execution graph.
 SELECT c.*,j.issue_url,j.shift_source_proof_sha256,v.source_path
 INTO prior
 FROM reality_internal.riley_auto_corrective_ci_proofs_v1 c
 JOIN reality_internal.riley_native_model_revisions_v1 v
  ON v.original_work_id=c.original_work_id AND v.shift_id=c.shift_id
   AND v.owner_id=c.owner_id AND v.model_response_id=c.model_response_id
   AND v.proposed_source_sha256=c.proposed_sha256
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.original_work_id=c.original_work_id AND j.shift_id=c.shift_id
   AND j.owner_id=c.owner_id AND j.phase='SOURCE_ADMITTED'
   AND j.exact_approval_receipt_ref IS NULL
   AND j.original_settlement_receipt_ref IS NULL AND j.production_changed=false
 JOIN LATERAL pg_catalog.jsonb_array_elements(g->'jobs') x
  ON x->>'original_work_id'=j.original_work_id
   AND x->>'source_ref'=j.issue_url
   AND x->>'source_proof_sha256'=j.shift_source_proof_sha256
   AND x->>'original_kind'='REAL_ENGINEERING_REPAIR_ORIGINAL'
   AND x->>'phase'='SOURCE_ADMITTED'
   AND x->>'independent_source_proof_verified'='true'
 WHERE c.owner_id=signed.owner_id AND c.shift_id=signed.shift_id AND c.original_work_id=signed.original_work_id
   AND j.issue_url=signed.source_ref
   AND j.shift_source_proof_sha256=signed.runtime_scope->>'source_proof_sha256'
   AND c.conclusion='failure' AND c.independent_run_id>10000
   AND c.independent_run_url='https://github.com/maloney2323/Reality/actions/runs/'||c.independent_run_id::text
   AND c.tested_commit_sha~'^[a-f0-9]{40}$'
   AND c.proposed_sha256~'^sha256:[a-f0-9]{64}$'
   AND c.checked_at IS NOT NULL
   AND v.source_path~'^src/[a-zA-Z0-9/_-]+[.]js$' AND v.source_path NOT LIKE '%..%'
 ORDER BY c.checked_at ASC,c.original_work_id LIMIT 2;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','NO_INDEPENDENT_FAILED_ORIGINAL_TO_RECOVER',
  'model_invocation_authorized',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false); END IF;
 SELECT count(*) INTO active_count
 FROM reality_internal.riley_auto_corrective_ci_proofs_v1 c
 JOIN reality_internal.riley_unattended_repair_originals_v1 j ON
  j.original_work_id=c.original_work_id AND j.shift_id=c.shift_id
  AND j.owner_id=c.owner_id AND j.phase='SOURCE_ADMITTED'
 WHERE c.owner_id=signed.owner_id AND c.shift_id=signed.shift_id AND c.original_work_id=signed.original_work_id
 AND j.issue_url=signed.source_ref AND c.conclusion='failure'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(g->'jobs') x WHERE
  x->>'original_work_id'=j.original_work_id AND x->>'source_ref'=j.issue_url
  AND x->>'phase'='SOURCE_ADMITTED' AND x->>'independent_source_proof_verified'='true');
 IF active_count<>1 THEN RAISE EXCEPTION 'RECOVERY_AMBIGUOUS_ORIGINALS_NO_DISPATCH'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(prior.original_work_id));
 SELECT * INTO prev FROM reality_internal.riley_same_original_recovery_attempts_v2
 WHERE original_work_id=prior.original_work_id AND owner_id=signed.owner_id AND shift_id=signed.shift_id ORDER BY attempt_number DESC LIMIT 1 FOR UPDATE;
 IF FOUND THEN
  IF prev.phase<>'CI_FAILED' THEN
   RETURN jsonb_build_object('status','EXISTING_SAME_ORIGINAL_RECOVERY_NO_REPLAY',
    'attempt_id',prev.attempt_id,'attempt_number',prev.attempt_number,
    'phase',prev.phase,'original_work_id',prev.original_work_id,
    'shift_id',prev.shift_id,'model_invocation_authorized',false,
    'installation_authorized',false,'original_job_completed',false,'production_changed',false);
  END IF;
  v_next:=prev.attempt_number+1;
  v_previous:=prev.attempt_id;
  v_failed_run:=prev.ci_run_id;v_failed_commit:=prev.ci_commit_sha;
  v_failed_hash:=prev.proposed_source_sha256;
  IF prev.ci_conclusion<>'failure' OR prev.ci_verified_at IS NULL
    OR prev.ci_run_url<>'https://github.com/maloney2323/Reality/actions/runs/'||prev.ci_run_id::text
    OR prev.ci_commit_sha!~'^[a-f0-9]{40}$'
  THEN RAISE EXCEPTION 'RECOVERY_NEXT_ATTEMPT_REQUIRES_VERIFIED_NEGATIVE_PROOF'; END IF;
 ELSE
  v_next:=2;v_previous:=null;
  v_failed_run:=prior.independent_run_id;v_failed_commit:=prior.tested_commit_sha;
  v_failed_hash:=prior.proposed_sha256;
 END IF;
 IF v_next>8 THEN
  RETURN jsonb_build_object('status','RECOVERY_ATTEMPT_BUDGET_REQUIRES_OWNER_REVIEW',
   'original_work_id',prior.original_work_id,'attempts_already_recorded',v_next-1,
   'model_invocation_authorized',false,'installation_authorized',false,
   'original_job_completed',false,'production_changed',false);
 END IF;
 -- Re-read the adapter's exact verified receipt under the existing wake
 -- and attempt locks. The provider proof is shared with release selection;
 -- this claim still owns authority and preserves the same attempt limits.
 failure_evidence:=reality_internal.read_exact_github_recovery_failure_evidence_v2(
  signed.owner_id,signed.shift_id,signed.original_work_id,signed.source_ref,prior.shift_source_proof_sha256);
 evidence_hash:=failure_evidence->>'evidence_sha256';
 IF evidence_hash IS DISTINCT FROM signed.source_receipt_sha256
   OR NOT coalesce(failure_evidence @> pg_catalog.jsonb_build_object(
    'schema','reality-verified-recovery-failure-v1','provider','GITHUB_ACTIONS',
    'tested_commit_sha',v_failed_commit,'tested_subject_sha256',v_failed_hash,
    'tested_subject_kind','PROPOSED_SOURCE_BYTES','result','FAILED','read_only',true,'execution_authorized',false,
    'provider_receipt',pg_catalog.jsonb_build_object('run_id',v_failed_run)),false)
 THEN RETURN denied;END IF;
 INSERT INTO reality_internal.riley_same_original_recovery_attempts_v2(
  original_work_id,owner_id,shift_id,attempt_number,source_ref,source_proof_sha256,
  source_path,prior_attempt_id,failed_run_id,failed_commit_sha,failed_candidate_sha256,canonical_recovery_event_id)
 VALUES(prior.original_work_id,prior.owner_id,prior.shift_id,v_next,
  prior.issue_url,prior.shift_source_proof_sha256,prior.source_path,v_previous,
  v_failed_run,v_failed_commit,v_failed_hash,p_event_id)
 ON CONFLICT DO NOTHING RETURNING * INTO r;
 IF NOT FOUND THEN RAISE EXCEPTION 'RECOVERY_DUPLICATE_OR_CHANGED_PROOF'; END IF;
 RETURN jsonb_build_object('status','SAME_ORIGINAL_RECOVERY_MODEL_LEASED',
  'attempt_id',r.attempt_id,'attempt_number',r.attempt_number,'request_id',r.request_id,
  'canonical_recovery_event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
  'running_release_sha',signed.running_release_sha,
  'continuity_root_id',signed.continuity_root_id,'continuity_head_sha256',signed.continuity_head_sha256,
  'continuity_revision',signed.continuity_revision,'failed_recovery_evidence_sha256',evidence_hash,
  'failure_evidence',failure_evidence,
  'original_work_id',r.original_work_id,'owner_id',r.owner_id,'shift_id',r.shift_id,
  'source_ref',r.source_ref,'source_proof_sha256',r.source_proof_sha256,
  'source_path',r.source_path,'failed_run_id',r.failed_run_id,
  'failed_commit_sha',r.failed_commit_sha,
  'failed_candidate_sha256',r.failed_candidate_sha256,
  'model_invocation_authorized',true,'new_shift_started',false,
  'installation_authorized',false,'original_job_completed',false,
  'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_claim_exact_same_original_recovery_v2(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_exact_same_original_recovery_v2(uuid,uuid,uuid) TO service_role;

-- An expired or changed signed wake cannot record the returned model draft.
-- Atomically consume the private reservation just before sending a model
-- request. The original claim remains the only owner/wake authority.
CREATE OR REPLACE FUNCTION public.reality_claim_exact_same_original_recovery_v2(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_attempt_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $consume$
DECLARE w jsonb; a record; auth jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RECOVERY_SERVICE_ROLE_ONLY';END IF;
 w:=reality_internal.read_exact_same_original_recovery_wake_v2(p_event_id,p_worker_run_id,p_lease_id);
 IF w IS NULL OR w#>>'{runtime_scope,private_recovery_failure_v1}' IS DISTINCT FROM 'true' THEN RETURN NULL; END IF;
 SELECT x.* INTO a FROM reality_internal.riley_same_original_recovery_attempts_v2 x
 WHERE x.attempt_id=p_attempt_id AND x.canonical_recovery_event_id=p_event_id
  AND x.owner_id::text=w->>'owner_id' AND x.shift_id::text=w->>'shift_id' AND x.original_work_id=w->>'original_work_id'
  AND x.source_ref=w->>'source_ref' AND x.source_proof_sha256=w#>>'{runtime_scope,source_proof_sha256}'
  AND x.private_maintenance_id::text=w#>>'{runtime_scope,maintenance_id}'
  AND x.verified_private_failure->>'evidence_sha256'=w->>'source_receipt_sha256'
  AND x.phase='MODEL_LEASED' AND x.lease_expires_at>pg_catalog.clock_timestamp()
  AND x.private_model_claimed_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 auth:=reality_internal.read_start_job_internal_action_v1(a.owner_id,a.shift_id,w#>>'{runtime_scope,plan_fingerprint}',
  a.private_maintenance_id,a.source_ref,'REFINE_PRIVATE_CANDIDATE');
 IF NOT coalesce(auth @> '{"origin":"OWNER_EXACT_START_JOB_SCOPE","action":"REFINE_PRIVATE_CANDIDATE","claim_derived":false,"installation_authorized":false}'::jsonb,false)
  OR auth->>'scope_sha256' IS DISTINCT FROM w#>>'{runtime_scope,refinement_scope_sha256}'
  OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m WHERE m.incident_id=a.private_maintenance_id
   AND m.owner_id=a.owner_id AND m.claimed_shift_id=a.shift_id AND m.original_customer_work_id=a.original_work_id
   AND m.source_ref=a.source_ref AND m.original_job_completed=false AND m.production_changed=false
   AND m.exact_install_approval_receipt_sha256 IS NULL AND m.repaired_capability_receipt_sha256 IS NULL)
 THEN RETURN NULL;END IF;
 UPDATE reality_internal.riley_same_original_recovery_attempts_v2 SET private_model_claimed_at=pg_catalog.clock_timestamp()
 WHERE attempt_id=p_attempt_id AND private_model_claimed_at IS NULL AND lease_expires_at>pg_catalog.clock_timestamp();
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN pg_catalog.jsonb_build_object('status','SAME_ORIGINAL_PRIVATE_MODEL_INVOCATION_CLAIMED_ONCE',
  'attempt_id',a.attempt_id,'request_id',a.request_id,'canonical_recovery_event_id',p_event_id,
  'failure_evidence',a.verified_private_failure,'model_invocation_authorized',true,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);
END $consume$;
REVOKE ALL ON FUNCTION public.reality_claim_exact_same_original_recovery_v2(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_exact_same_original_recovery_v2(uuid,uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_exact_same_original_recovery_patch_v2(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,
 p_attempt_id uuid,p_request_id uuid,p_source_path text,p_base_sha text,
 p_blob_sha text,p_source_file_sha256 text,p_proposed_sha256 text,
 p_model_response_id text,p_find text,p_replace text,p_reason text,p_output_tokens integer
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $patch$
DECLARE w jsonb; receipt jsonb; a record; auth jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RECOVERY_SERVICE_ROLE_ONLY';END IF;
 w:=reality_internal.read_exact_same_original_recovery_wake_v2(p_event_id,p_worker_run_id,p_lease_id);
 IF w#>>'{runtime_scope,private_recovery_failure_v1}'='true' THEN
  SELECT x.* INTO a FROM reality_internal.riley_same_original_recovery_attempts_v2 x
  WHERE x.attempt_id=p_attempt_id AND x.request_id=p_request_id AND x.canonical_recovery_event_id=p_event_id
   AND x.owner_id::text=w->>'owner_id' AND x.shift_id::text=w->>'shift_id'
   AND x.original_work_id=w->>'original_work_id' AND x.source_ref=w->>'source_ref'
   AND x.source_proof_sha256=w#>>'{runtime_scope,source_proof_sha256}'
   AND x.private_maintenance_id::text=w#>>'{runtime_scope,maintenance_id}'
   AND x.verified_private_failure->>'evidence_sha256'=w->>'source_receipt_sha256'
   AND x.private_model_claimed_at IS NOT NULL AND x.lease_expires_at>pg_catalog.clock_timestamp()
   AND x.phase='MODEL_LEASED' FOR UPDATE;
  IF NOT FOUND OR p_base_sha IS DISTINCT FROM a.failed_commit_sha OR p_source_path IS DISTINCT FROM a.source_path
   OR p_blob_sha IS DISTINCT FROM a.verified_private_failure#>>'{editable_source,blob_sha}'
   OR coalesce(p_source_file_sha256,'')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(p_proposed_sha256,'')!~'^sha256:[a-f0-9]{64}$' OR p_proposed_sha256=p_source_file_sha256
   OR coalesce(p_model_response_id,'')!~'^resp_[A-Za-z0-9_-]{4,160}$'
   OR length(coalesce(p_find,'')) NOT BETWEEN 20 AND 12000 OR p_replace IS NULL OR length(p_replace)>16000
   OR p_find=p_replace OR length(coalesce(p_reason,'')) NOT BETWEEN 8 AND 1500
   OR p_output_tokens IS NULL OR p_output_tokens NOT BETWEEN 0 AND 10000
  THEN RAISE EXCEPTION 'RECOVERY_EXACT_PRIVATE_PATCH_SCOPE_CHANGED';END IF;
  auth:=reality_internal.read_start_job_internal_action_v1(a.owner_id,a.shift_id,w#>>'{runtime_scope,plan_fingerprint}',
   a.private_maintenance_id,a.source_ref,'REFINE_PRIVATE_CANDIDATE');
  IF auth IS NULL OR auth->>'scope_sha256' IS DISTINCT FROM w#>>'{runtime_scope,refinement_scope_sha256}'
  THEN RAISE EXCEPTION 'RECOVERY_EXACT_PRIVATE_PATCH_WARRANT_CHANGED';END IF;
  UPDATE reality_internal.riley_same_original_recovery_attempts_v2 SET phase='MODEL_PATCH_RECORDED',
   model_response_id=p_model_response_id,source_commit_sha=p_base_sha,source_blob_sha=p_blob_sha,
   source_file_sha256=p_source_file_sha256,proposed_source_sha256=p_proposed_sha256,
   replacement_find=p_find,replacement_with=p_replace,model_reason=p_reason,
   model_output_tokens=p_output_tokens,model_completed_at=pg_catalog.clock_timestamp()
  WHERE attempt_id=p_attempt_id AND phase='MODEL_LEASED' AND lease_expires_at>pg_catalog.clock_timestamp();
  IF NOT FOUND THEN RAISE EXCEPTION 'RECOVERY_EXACT_PRIVATE_PATCH_LEASE_EXPIRED';END IF;
  receipt:=pg_catalog.jsonb_build_object('status','SAME_ORIGINAL_RECOVERY_PATCH_RECORDED',
   'attempt_id',a.attempt_id,'attempt_number',a.attempt_number,'original_work_id',a.original_work_id,'shift_id',a.shift_id,
   'model_response_id',p_model_response_id,'proposed_sha256',p_proposed_sha256,'independent_tests_passed',false,
   'new_shift_started',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 ELSE
 IF w IS NULL OR p_base_sha IS DISTINCT FROM w->>'running_release_sha' OR NOT EXISTS(
  SELECT 1 FROM reality_internal.riley_same_original_recovery_attempts_v2 legacy_attempt
  WHERE legacy_attempt.canonical_recovery_event_id=p_event_id AND legacy_attempt.attempt_id=p_attempt_id AND legacy_attempt.request_id=p_request_id
   AND legacy_attempt.owner_id::text=w->>'owner_id' AND legacy_attempt.shift_id::text=w->>'shift_id'
   AND legacy_attempt.original_work_id=w->>'original_work_id' AND legacy_attempt.source_ref=w->>'source_ref'
   AND legacy_attempt.source_proof_sha256=w#>>'{runtime_scope,source_proof_sha256}')
 THEN RAISE EXCEPTION 'RECOVERY_EXACT_WAKE_CHANGED_NO_PATCH';END IF;
 receipt:=public.reality_record_same_original_recovery_patch_v2(
  p_attempt_id,p_request_id,p_source_path,p_base_sha,p_blob_sha,p_source_file_sha256,p_proposed_sha256,
  p_model_response_id,p_find,p_replace,p_reason,p_output_tokens);
 IF receipt->>'status' IS DISTINCT FROM 'SAME_ORIGINAL_RECOVERY_PATCH_RECORDED' THEN
  RAISE EXCEPTION 'RECOVERY_EXACT_DRAFT_RETURN_UNVERIFIED';END IF;
 END IF;
 -- The durable draft consumes this wake, not the original customer obligation.
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=clock_timestamp()
 WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'RECOVERY_EXACT_EVENT_RETURN_CONFLICT';END IF;
 RETURN receipt;
END $patch$;
REVOKE ALL ON FUNCTION public.reality_record_exact_same_original_recovery_patch_v2(uuid,uuid,uuid,uuid,uuid,text,text,text,text,text,text,text,text,text,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_same_original_recovery_patch_v2(uuid,uuid,uuid,uuid,uuid,text,text,text,text,text,text,text,text,text,integer) TO service_role;

-- Recover the receipt for a lost reply, not an execution lease. An observed
-- event and its locked-in attempt are independent evidence of the save.
CREATE OR REPLACE FUNCTION public.reality_read_exact_same_original_recovery_patch_v2(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_attempt_id uuid,p_request_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $read_receipt$
DECLARE receipt jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RECOVERY_SERVICE_ROLE_ONLY';END IF;
 SELECT pg_catalog.jsonb_build_object(
  'status','SAME_ORIGINAL_RECOVERY_PATCH_RECORDED','canonical_recovery_event_id',e.event_id,
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
  'source_ref',e.source_ref,'source_proof_sha256',x.source_proof_sha256,
  'failed_recovery_evidence_sha256',e.source_receipt_sha256,'running_release_sha',w.running_release_sha,
  'attempt_id',x.attempt_id,'attempt_number',x.attempt_number,
  'model_response_id',x.model_response_id,'proposed_sha256',x.proposed_source_sha256,
  'read_only',true,'model_invocation_authorized',false,'independent_tests_passed',false,
  'new_shift_started',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false)
 INTO receipt
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.riley_same_original_recovery_attempts_v2 x
  ON x.canonical_recovery_event_id=e.event_id AND x.owner_id=e.owner_id AND x.shift_id=e.shift_id
  AND x.original_work_id=e.original_work_id AND x.source_ref=e.source_ref
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id=e.governed_wake_worker_run_id AND w.owner_id=e.owner_id
  AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
  AND w.worker_lease_id=p_lease_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 runner ON runner.run_id=w.worker_run_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=w.running_release_sha
 WHERE e.event_id=p_event_id AND w.worker_run_id=p_worker_run_id
  AND x.attempt_id=p_attempt_id AND x.request_id=p_request_id AND x.phase='MODEL_PATCH_RECORDED'
  AND x.model_completed_at IS NOT NULL AND x.model_response_id IS NOT NULL AND x.proposed_source_sha256 IS NOT NULL
  AND e.state='SHADOW_OBSERVED' AND e.observed_at>=x.model_completed_at
  AND e.signal_next_action='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND runner.status='STARTED' AND runner.finished_at IS NULL
  AND runner.started_at>=l.claimed_at AND w.recorded_at>=runner.started_at
  AND a.state='CLAIMED_ONCE' AND a.capability_key='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'
  AND a.capability_key=ANY(w.registered_capabilities)
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('target_environment','CANONICAL_BENCHMARK_PREVIEW',
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,
   'source_proof_sha256',x.source_proof_sha256,'failed_recovery_evidence_sha256',e.source_receipt_sha256);
 RETURN receipt;
END $read_receipt$;
REVOKE ALL ON FUNCTION public.reality_read_exact_same_original_recovery_patch_v2(uuid,uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_same_original_recovery_patch_v2(uuid,uuid,uuid,uuid,uuid) TO service_role;
