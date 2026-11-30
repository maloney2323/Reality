-- Candidate only. Read-only scope qualification; no new authorization.
-- Installed after the source plan table and claim columns.
CREATE OR REPLACE FUNCTION reality_internal.source_admission_scope_current_v1(p_owner_id uuid,p_shift_id uuid,p_scope jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE g jsonb; n int;
BEGIN
 IF current_user NOT IN ('service_role','postgres') OR p_owner_id IS NULL OR p_shift_id IS NULL
 OR pg_catalog.jsonb_typeof(p_scope) IS DISTINCT FROM 'object'
 OR p_scope->>'capability_key' IS DISTINCT FROM 'ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'
 OR p_scope->>'owner_id' IS DISTINCT FROM p_owner_id::text
 OR p_scope->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR p_scope->'original_work_id' IS DISTINCT FROM 'null'::jsonb
 OR coalesce(p_scope->>'source_plan_id','') !~ '^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
 OR coalesce(p_scope->>'source_head_sha','') !~ '^[a-f0-9]{40}$'
 OR coalesce(p_scope->>'source_manifest_sha256','') !~ '^sha256:[a-f0-9]{64}$'
 OR coalesce(p_scope->>'source_plan_digest_sha256','') !~ '^sha256:[a-f0-9]{64}$'
 OR coalesce(p_scope->>'source_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$'
 OR coalesce(p_scope->>'source_ref','') !~ '^https://github[.]com/maloney2323/Reality/pull/[1-9][0-9]*$'
 OR p_scope->>'target_environment' IS DISTINCT FROM 'CANONICAL_BENCHMARK_PREVIEW'
 OR p_scope->>'production_changed' IS DISTINCT FROM 'false'
 THEN RETURN false; END IF;
 SELECT count(*) INTO n FROM reality_internal.final_loop_pr_source_plans_v1 p
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=p.shift_id AND s.owner_id=p.owner_id AND s.plan_fingerprint=p.plan_fingerprint
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.governed_employee_shift_steps_v1 t ON t.shift_id=s.shift_id AND t.source_ref=p.source_ref
 WHERE p.owner_id=p_owner_id AND p.shift_id=p_shift_id
 AND p.plan_id::text=p_scope->>'source_plan_id' AND p.plan_fingerprint=p_scope->>'plan_fingerprint'
 AND p.source_ref=p_scope->>'source_ref' AND p.source_head_sha=p_scope->>'source_head_sha'
 AND p.source_manifest_sha256=p_scope->>'source_manifest_sha256'
 AND p.database_plan_digest_sha256=p_scope->>'source_plan_digest_sha256'
 AND p.database_plan_digest_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p.source_plan::text,'UTF8')),'hex')
 AND p.source_proof_sha256=p_scope->>'source_proof_sha256'
 AND p.parent_original_work_id IS NULL AND p.parent_source_phase='NOT_ADMITTED'
 AND p.state='PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'
 -- The stored inventory may have been observed while draft. This read-only
 -- scope is not permission to review a draft: the signed worker must
 -- independently reobserve current non-draft status before any admission.
 AND p.source_plan->>'status' IN ('FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING','FULL_DRAFT_MANIFEST_READ_REVIEW_AUTHORITY_PENDING')
 AND p.source_plan->>'source_manifest_complete'='true'
 AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
 AND s.status IN ('RUNNING','QUEUED','AWAITING_EXACT_ORIGINAL_WORK')
 AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
 AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
 AND t.step_index BETWEEN 2 AND 5 AND t.state='SOURCE_CHECKED' AND t.source_status='OPEN_PULL_REQUEST'
 AND t.proof_sha256=p.source_proof_sha256
 AND t.proof_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(t.proof::text,'UTF8')),'hex')
 AND t.proof->>'kind'='GITHUB_SOURCE_READBACK' AND t.proof->>'source_url'=p.source_ref
 AND t.proof->>'provider_status'='OPEN_PULL_REQUEST' AND t.proof->>'read_only'='true' AND t.proof->>'production_changed'='false'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) sc WHERE sc->>'source_ref'=p.source_ref AND sc->>'step_index'=t.step_index::text)
 AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r WHERE r.run_id=p.staging_worker_run_id AND r.status='COMPLETED' AND r.finished_at>=p.staged_at);
 IF n<>1 THEN RETURN false; END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM p_owner_id::text OR g->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR g->>'continuity_root_id' IS DISTINCT FROM p_scope->>'continuity_root_id'
 OR g->>'continuity_head_sha256' IS DISTINCT FROM p_scope->>'continuity_head_sha256'
 OR g->>'revision' IS DISTINCT FROM p_scope->>'continuity_revision'
 OR g->>'first_signal_anchor_verified' IS DISTINCT FROM 'true'
 OR g->>'worldline_parent_links_verified' IS DISTINCT FROM 'true'
 OR g->>'shift_scope_authority_event_present' IS DISTINCT FROM 'true'
 OR g->>'unverified_handoffs' IS DISTINCT FROM '0'
 OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 OR g->>'production_changed' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(g->'obligations') IS DISTINCT FROM 'array'
 THEN RETURN false; END IF;
 RETURN (SELECT count(*)=1 FROM pg_catalog.jsonb_array_elements(g->'obligations') o
 WHERE o->>'source_ref'=p_scope->>'source_ref' AND o->>'original_work_id' IS NULL
 AND o->>'status'='SOURCE_NOT_ADMITTED' AND o->>'source_proof_verified'='true'
 AND o->>'continuity_identity_verified'='true' AND o->>'execution_permitted_by_handoff'='false');
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.source_admission_scope_current_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.source_admission_scope_current_v1(uuid,uuid,jsonb) TO service_role;
