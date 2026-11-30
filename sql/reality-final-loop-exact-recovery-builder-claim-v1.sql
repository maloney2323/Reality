-- Extend the existing signed maintenance builder's claim, not its ledger.
-- Only the exact first acquisition for a frozen recovery contract. Reuse
-- existing source authority, request, candidate writer and attempt receipts.
-- Install after signed-maintenance-builder-recovery and proof recovery ledger.
BEGIN;
CREATE OR REPLACE FUNCTION public.reality_claim_signed_maintenance_frozen_test_draft_v1(
 p_shift_id uuid,p_worker_run_id uuid,p_release_sha text,p_exact_recovery jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE c record;m record;v jsonb;g jsonb;lease jsonb;no_result jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FROZEN_TEST_BUILD_SERVICE_ONLY';END IF;
 no_result:=pg_catalog.jsonb_build_object('status','NO_NEW_SIGNED_FROZEN_TEST_DRAFT_READY',
 'model_invocation_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 IF pg_catalog.jsonb_typeof(p_exact_recovery) IS DISTINCT FROM 'object'
 OR pg_catalog.length(p_exact_recovery::text)>1800 OR p_exact_recovery->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR coalesce(p_release_sha,'')!~'^[a-f0-9]{40}$'
 OR coalesce(p_exact_recovery->>'contract_id','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_exact_recovery->>'freeze_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_exact_recovery->>'diagnostic_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_exact_recovery->>'maintenance_id','')!~'^[a-f0-9-]{36}$' THEN RETURN no_result;END IF;
 SELECT r.* INTO c FROM reality_internal.final_loop_recovery_contracts_v1 r
 WHERE r.contract_id=p_exact_recovery->>'contract_id' AND r.shift_id=p_shift_id
 AND r.owner_id::text=p_exact_recovery->>'owner_id' AND r.obligation_id=p_exact_recovery->>'original_work_id'
 AND r.source_ref=p_exact_recovery->>'source_ref' AND r.freeze_receipt_sha256=p_exact_recovery->>'freeze_receipt_sha256'
 AND r.phase='FROZEN_EVIDENCE_ONLY' AND r.blocker_kind='CASE_SPECIFIC_FROZEN_RED_MISSING'
 AND r.blocker_class='EVIDENCE' AND r.frozen_scope='ORIGINAL_SOURCE_BOUND_MAINTENANCE'
 AND (r.budget->>'max_attempts')::int>=1 AND (r.budget->>'max_wall_seconds')::int>=120
 AND (r.budget->>'max_cost_units')::int>=1 FOR UPDATE;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.final_loop_recovery_strategy_attempts_v1 a WHERE a.contract_id=c.contract_id)
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_recovery_proofs_v1 a WHERE a.contract_id=c.contract_id)
 THEN RETURN no_result;END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
 WHERE r.run_id=p_worker_run_id AND r.status='STARTED' AND r.finished_at IS NULL
 AND w.owner_id=c.owner_id AND w.shift_id=p_shift_id AND w.running_release_sha=p_release_sha
 AND w.operating_lane='NORMAL_SIGNED_SHIFT') THEN RETURN no_result;END IF;
 SELECT j.* INTO m FROM reality_internal.owner_internal_maintenance_jobs_v1 j
 WHERE j.incident_id::text=p_exact_recovery->>'maintenance_id' AND j.owner_id=c.owner_id AND j.claimed_shift_id=p_shift_id
 AND j.source_ref=c.source_ref AND j.recovery_state='READY_FOR_BUILD' AND j.frozen_test_build IS NULL
 AND j.build_attempt_receipts='[]'::jsonb AND j.build_recovery_decisions='[]'::jsonb
 AND j.original_job_completed=false AND j.production_changed=false FOR UPDATE;
 IF NOT FOUND THEN RETURN no_result;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED' OR g->>'owner_id' IS DISTINCT FROM c.owner_id::text
 OR g->>'shift_id' IS DISTINCT FROM c.shift_id::text OR g->>'continuity_root_id' IS DISTINCT FROM c.continuity_root_id::text
 OR g->>'continuity_head_sha256' IS DISTINCT FROM c.continuity_head_sha256 OR g->>'revision' IS DISTINCT FROM c.continuity_revision::text
 OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') o
 WHERE o->>'original_work_id'=c.obligation_id AND o->>'source_ref'=c.source_ref
 AND o->>'continuity_identity_verified'='true' AND o->>'qualifier_digest_verified'='true'
 AND o->>'qualifier_receipt_sha256'=c.blocker_evidence_sha256
 AND o->>'independent_original_outcome_verified'='false'
 AND o->'unresolved_proof_gates' ? 'CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED'
 AND NOT(o->'unresolved_proof_gates' ? 'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED'))<>1
 THEN RETURN no_result;END IF;
 -- Exact existing maintenance scope rechecks active warrant and diagnostic.
 v:=reality_internal.signed_frozen_test_build_scope_v1(p_shift_id,m.incident_id,p_worker_run_id,p_release_sha);
 IF v IS NULL OR v->>'owner_id' IS DISTINCT FROM c.owner_id::text OR v->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR v->>'maintenance_id' IS DISTINCT FROM m.incident_id::text OR v->>'source_ref' IS DISTINCT FROM c.source_ref
 OR v->>'existing_original_work_id' IS DISTINCT FROM c.obligation_id
 OR v->>'independent_diagnostic_receipt_sha256' IS DISTINCT FROM p_exact_recovery->>'diagnostic_receipt_sha256'
 OR v->>'authority_basis' IS DISTINCT FROM 'SIGNED_EXISTING_WARRANT'
 OR v->>'action' IS DISTINCT FROM 'RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE'
 THEN RETURN no_result;END IF;
 -- Scope bytes remain compatible with existing independent source broker.
 -- Existing immutable request and result record keep the original attempt
 -- budget; no registration, proof credit or second strategy claim is made.
 lease:=pg_catalog.jsonb_build_object('state','CLAIMED','request_id',pg_catalog.gen_random_uuid(),
 'worker_run_id',p_worker_run_id,'scope',v,'claimed_at',pg_catalog.clock_timestamp(),'attempt_number',1,
 'recovery_contract_id',c.contract_id,'recovery_freeze_receipt_sha256',c.freeze_receipt_sha256);
 UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET frozen_test_build=lease,recovery_state='CLAIM_ACTIVE',
 build_reentry_not_before=NULL WHERE incident_id=m.incident_id AND frozen_test_build IS NULL AND recovery_state='READY_FOR_BUILD';
 IF NOT FOUND THEN RETURN no_result;END IF;
 RETURN v||pg_catalog.jsonb_build_object('status','SIGNED_FROZEN_TEST_DRAFT_LEASED','request_id',lease->>'request_id',
 'recovery_contract_id',c.contract_id,'recovery_freeze_receipt_sha256',c.freeze_receipt_sha256,
 'model_invocation_authorized',true,'independent_ci_verified',false,'installation_authorized',false,
 'original_job_completed',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_claim_signed_maintenance_frozen_test_draft_v1(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_signed_maintenance_frozen_test_draft_v1(uuid,uuid,text,jsonb) TO service_role;
COMMIT;
