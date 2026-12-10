-- Candidate replacement of existing canonical scope function only. No release grant.
CREATE OR REPLACE FUNCTION reality_internal.canonical_worker_release_scope_current_v1(
 p_owner_id uuid,p_shift_id uuid,p_scheduled_alias text,p_scope jsonb
) RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE g jsonb; p jsonb; s jsonb; n int; business_review boolean:=false; accepted jsonb; diagnostic jsonb;
 admission boolean:=coalesce(p_scope->>'capability_key'='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL',false);
BEGIN
 IF current_user<>'service_role' OR p_owner_id IS NULL OR p_shift_id IS NULL
  OR pg_catalog.jsonb_typeof(p_scope) IS DISTINCT FROM 'object'
  OR pg_catalog.length(p_scope::text)>4500
  OR p_scope->>'target_environment' IS DISTINCT FROM 'CANONICAL_BENCHMARK_PREVIEW'
  OR p_scope->>'owner_id' IS DISTINCT FROM p_owner_id::text
  OR p_scope->>'shift_id' IS DISTINCT FROM p_shift_id::text
  OR p_scope->>'scheduled_alias' IS DISTINCT FROM p_scheduled_alias
  OR coalesce(p_scope->>'runtime_database_project_ref','') !~ '^[a-z0-9]{20}$'
  OR coalesce(p_scope->>'qualification_database_project_ref','') !~ '^[a-z0-9]{20}$'
  OR p_scope->>'runtime_database_project_ref'=p_scope->>'qualification_database_project_ref'
  OR p_scope->>'runtime_database_project_ref' IS DISTINCT FROM 'hvkfreoagbrphwghjajw'
  OR (admission AND (p_scope->>'independent_admission_ci_verified' IS DISTINCT FROM 'true'
   OR coalesce(p_scope->>'admission_ci_run_id','') !~ '^[1-9][0-9]{0,17}$'
   OR p_scope->>'admission_ci_run_id'=p_scope->>'gateway_ci_run_id'))
  OR (NOT admission AND coalesce(p_scope->>'original_work_id','') !~ '^work:[a-f0-9]{32}$')
  OR coalesce(p_scope->>'source_ref','') !~ '^https://github[.]com/maloney2323/Reality/(issues|pull)/[1-9][0-9]*$'
  OR (NOT admission AND coalesce(p_scope->>'qualifier_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$')
  OR coalesce(p_scope->>'plan_fingerprint','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_scope->>'continuity_head_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_scope->>'continuity_revision','') !~ '^[1-9][0-9]{0,8}$'
  OR coalesce(p_scope->>'cron_job_id','') !~ '^[1-9][0-9]{0,8}$'
  OR coalesce(p_scope->>'gateway_ci_run_id','') !~ '^[1-9][0-9]{0,17}$'
  OR coalesce(p_scope->>'target_deployment_id','') !~ '^dpl_[A-Za-z0-9_-]{8,75}$'
  OR p_scope->>'runtime_same_shift_verified' IS DISTINCT FROM 'true'
  OR p_scope->>'independent_qualification_branch_verified' IS DISTINCT FROM 'true'
  OR p_scope->>'independent_gateway_ci_verified' IS DISTINCT FROM 'true'
  OR p_scope->>'child_execution_enabled' IS DISTINCT FROM 'false'
  OR p_scope->>'parent_delivery_enabled' IS DISTINCT FROM 'false'
  OR p_scope->>'production_changed' IS DISTINCT FROM 'false'
  OR coalesce(p_scope->>'capability_key','') NOT IN
   ('REQUALIFY_EXISTING_CONTINUITY_SOURCE','PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL','INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY','PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW')
  OR (p_scope->>'capability_key'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' AND (
   coalesce(p_scope->>'isolated_deployment_id','') !~ '^dpl_[A-Za-z0-9_-]{8,75}$'
   OR p_scope->>'isolated_deployment_id'=p_scope->>'target_deployment_id'
   OR coalesce(p_scope->>'isolated_transport_host','') !~ '^[-a-z0-9]+[.]vercel[.]app$'
   OR coalesce(p_scope->>'independent_transport_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$'))
 THEN RETURN false; END IF;
 -- Keep older and unrelated approval lanes independent of this migration.
 IF p_scope->>'capability_key'='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY' THEN
  IF pg_catalog.to_regprocedure('reality_internal.exact_prepared_ci_approval_scope_current_v1(uuid,uuid,jsonb)') IS NULL
  THEN RETURN false; END IF;
  IF NOT reality_internal.exact_prepared_ci_approval_scope_current_v1(p_owner_id,p_shift_id,p_scope)
  THEN RETURN false; END IF;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 sh
  JOIN reality_internal.governed_employee_completion_warrants_v1 w
   ON w.shift_id=sh.shift_id AND w.owner_id=sh.owner_id AND w.plan_fingerprint=sh.plan_fingerprint
  WHERE sh.shift_id=p_shift_id AND sh.owner_id=p_owner_id
   AND sh.plan_fingerprint=p_scope->>'plan_fingerprint'
   AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL
   AND sh.planned_start_at<=pg_catalog.clock_timestamp()
   AND sh.planned_end_at>pg_catalog.clock_timestamp()
   AND sh.status IN('RUNNING','QUEUED','AWAITING_EXACT_ORIGINAL_WORK')
   AND w.state='ACTIVE' AND (CASE WHEN admission THEN (w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' OR
    (w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND (p_scope->>'additional_source_authority'='EXACT_SOURCE_ADMISSION_ONLY' AND p_scope->>'additional_source_authority_minutes'='480')))
    ELSE w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
     OR (w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' AND p_scope->>'capability_key'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM') END)
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=p_scope->>'source_ref'))
 THEN RETURN false; END IF;
 SELECT EXISTS(SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1 w
  WHERE w.owner_id=p_owner_id AND w.shift_id=p_shift_id AND w.plan_fingerprint=p_scope->>'plan_fingerprint'
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS') AND NOT admission INTO business_review;
 IF business_review THEN
  accepted:=reality_internal.read_final_loop_child_approval_preflight_v1(p_shift_id);
  IF accepted->>'status' IS DISTINCT FROM 'FINAL_LOOP_CHILD_GOAL_ACCEPTANCE_PREFLIGHT_READ_ONLY'
   OR accepted->>'owner_id' IS DISTINCT FROM p_owner_id::text OR accepted->>'shift_id' IS DISTINCT FROM p_shift_id::text
   OR accepted->>'plan_fingerprint' IS DISTINCT FROM p_scope->>'plan_fingerprint'
   OR accepted->>'execution_authorized' IS DISTINCT FROM 'false'
   OR pg_catalog.jsonb_typeof(accepted->'plans') IS DISTINCT FROM 'array' THEN RETURN false;END IF;
  SELECT count(*) INTO n FROM pg_catalog.jsonb_array_elements(accepted->'plans') a
   WHERE a->>'parent_original_work_id'=p_scope->>'original_work_id' AND a->>'source_ref'=p_scope->>'source_ref'
    AND a->>'independent_goal_acceptance_verified'='true' AND a->>'owner_approval_claim_window_current'='true'
    AND a->'canonical_review_handoff'->>'owner_approval_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND a->'canonical_review_handoff'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
    AND a->'canonical_review_handoff'->>'execution_authorized'='false';
  IF n<>1 THEN RETURN false;END IF;
 END IF;
 -- A diagnostic release is scoped to the exact independently reobserved
 -- maintenance incident, not an execution-qualified handoff. Preserve all
 -- common preview, release, warrant and schedule checks above and below.
 IF p_scope->>'diagnostic_only'='true' THEN
  IF p_scope->>'capability_key' IS DISTINCT FROM 'REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   OR business_review OR p_scope->>'diagnostic_incident_id' IS NULL
   OR p_scope->>'independent_diagnostic_ci_verified' IS DISTINCT FROM 'true'
   OR coalesce(p_scope->>'diagnostic_ci_run_id','') !~ '^[1-9][0-9]{0,17}$'
   OR p_scope->>'diagnostic_ci_run_id'=p_scope->>'gateway_ci_run_id'
   OR coalesce(p_scope->>'diagnostic_evidence_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  THEN RETURN false;END IF;
  diagnostic:=public.reality_read_qualifier_architecture_diagnostic_v1(p_shift_id);
  IF NOT coalesce(diagnostic @> pg_catalog.jsonb_build_object(
   'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',p_owner_id,'shift_id',p_shift_id,
   'original_work_id',p_scope->>'original_work_id','source_ref',p_scope->>'source_ref',
   'plan_fingerprint',p_scope->>'plan_fingerprint','continuity_root_id',p_scope->>'continuity_root_id',
   'continuity_head_sha256',p_scope->>'continuity_head_sha256',
   'continuity_revision',(p_scope->>'continuity_revision')::bigint,
   'qualifier_receipt_sha256',p_scope->>'qualifier_receipt_sha256',
   'diagnostic_incident_id',p_scope->>'diagnostic_incident_id',
   'diagnostic_evidence_sha256',p_scope->>'diagnostic_evidence_sha256',
   'diagnostic_only',true,'read_only',true,'execution_authorized',false,
   'replay_authorized',false,'installation_authorized',false,'original_job_completed',false,
   'production_changed',false),false) THEN RETURN false;END IF;
 ELSE
  -- All ordinary release paths retain their original full proof gates.
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 p:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR g->>'owner_id' IS DISTINCT FROM p_owner_id::text OR g->>'shift_id' IS DISTINCT FROM p_shift_id::text
  OR p->>'status' IS DISTINCT FROM 'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
  OR p->>'owner_id' IS DISTINCT FROM p_owner_id::text OR p->>'shift_id' IS DISTINCT FROM p_shift_id::text
  OR p->>'plan_fingerprint' IS DISTINCT FROM p_scope->>'plan_fingerprint'
  OR g->>'continuity_root_id' IS DISTINCT FROM p_scope->>'continuity_root_id'
  OR g->>'continuity_head_sha256' IS DISTINCT FROM p_scope->>'continuity_head_sha256'
  OR g->>'revision' IS DISTINCT FROM p_scope->>'continuity_revision'
  OR p->>'continuity_root_id' IS DISTINCT FROM g->>'continuity_root_id'
  OR p->>'continuity_head_sha256' IS DISTINCT FROM g->>'continuity_head_sha256'
  OR p->>'revision' IS DISTINCT FROM g->>'revision'
  OR p->>'frozen_shift_scope_sha256' IS DISTINCT FROM g->>'frozen_shift_scope_sha256'
  OR g->>'unverified_handoffs' IS DISTINCT FROM '0'
  OR g->>'first_signal_anchor_verified' IS DISTINCT FROM 'true'
  OR g->>'worldline_parent_links_verified' IS DISTINCT FROM 'true'
  OR g->>'shift_scope_authority_event_present' IS DISTINCT FROM 'true'
  OR g->>'read_only' IS DISTINCT FROM 'true'
  OR g->>'execution_authorized' IS DISTINCT FROM 'false'
  OR g->>'no_new_executable_authority' IS DISTINCT FROM 'true'
  OR g->>'original_job_completed' IS DISTINCT FROM 'false'
  OR g->>'production_changed' IS DISTINCT FROM 'false'
  OR pg_catalog.jsonb_typeof(g->'obligations') IS DISTINCT FROM 'array'
 THEN RETURN false; END IF;
 IF admission THEN
  IF NOT coalesce(reality_internal.source_admission_scope_current_v1(p_owner_id,p_shift_id,p_scope),false) THEN RETURN false;END IF;
 ELSE
 SELECT count(*) INTO n FROM pg_catalog.jsonb_array_elements(g->'obligations') o
 WHERE o->>'original_work_id'=p_scope->>'original_work_id'
  AND o->>'source_ref'=p_scope->>'source_ref'
  AND o->>'qualifier_receipt_sha256'=p_scope->>'qualifier_receipt_sha256'
  AND o->>'qualifier_digest_verified'='true'
  AND o->>'continuity_identity_verified'='true'
  AND o->>'source_proof_verified'='true'
  AND o->>'execution_permitted_by_handoff'='false'
  AND o->>'independent_original_outcome_verified'='false'
  AND (p_scope->>'capability_key'<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY' OR
       o->>'next_qualified_action'='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY')
  AND (p_scope->>'capability_key'<>'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' OR
       o->>'next_qualified_action'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM');
 IF n<>1 THEN RETURN false;END IF;
 IF p_scope->>'capability_key'='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW' THEN
  IF p_scope->>'maintenance_target_review_only' IS DISTINCT FROM 'true'
   OR p_scope->>'installation_authorized' IS DISTINCT FROM 'false'
   OR p_scope->>'diagnostic_only'='true'
   OR p_scope->>'independent_target_review_continuity_ci_verified' IS DISTINCT FROM 'true'
   OR coalesce(p_scope->>'target_review_continuity_ci_run_id','') !~ '^[1-9][0-9]{0,17}
 s:=public.reality_read_governed_worker_release_schedule_v1((p_scope->>'cron_job_id')::bigint);
 RETURN s->>'status'='GOVERNED_RELEASE_CRON_SCHEDULE_READ_ONLY'
  AND s->>'host'=p_scheduled_alias AND s->>'active'='true'
  AND s->>'credential_values_exposed'='false' AND s->>'method'='POST'
  AND s->>'endpoint_path'='/api/reality/governed-employee-shift-worker'
  AND s->>'read_only'='true';
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.canonical_worker_release_scope_current_v1(uuid,uuid,text,jsonb)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.canonical_worker_release_scope_current_v1(uuid,uuid,text,jsonb) TO service_role;

-- Preserve the existing exact approval read contract while separating a
-- current single-use activation window from historical claim evidence.
CREATE OR REPLACE FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(p_owner_id uuid, p_shift_id uuid, p_release_sha text, p_scheduled_alias text, p_capability_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_APPROVAL_READ_SERVICE_ONLY';
 END IF;
 SELECT * INTO a FROM
  reality_internal.governed_worker_release_approvals_v1
 WHERE owner_id=p_owner_id AND shift_id=p_shift_id
   AND release_sha=p_release_sha AND scheduled_alias=p_scheduled_alias
   AND capability_key=p_capability_key
   AND p_capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND ((state='APPROVED_ONCE' AND expires_at>pg_catalog.clock_timestamp()
    AND reality_internal.canonical_worker_release_scope_current_v1(owner_id,shift_id,scheduled_alias,runtime_scope))
    OR (state='CLAIMED_ONCE' AND claim_id IS NOT NULL AND claimed_at IS NOT NULL));
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_OWNER_APPROVAL_NOT_FOUND',
   'owner_approval_granted',false);
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
  'owner_id',a.owner_id,'shift_id',a.shift_id,
  'release_sha',a.release_sha,'release_ref',a.release_ref,
  'scheduled_alias',a.scheduled_alias,
  'capability_key',a.capability_key,
  'receipt_sha256',a.approval_receipt_sha256,
  'approved_at',a.approved_at,'runtime_scope',a.runtime_scope,'claim_id',a.claim_id,'claimed_at',a.claimed_at,'decision_state',a.state,
  -- Historical claimed receipts remain readable after expiry. They are not
  -- reusable activation authority. The provider adapter requires this
  -- separate fresh authorization before the actual external write.
  'activation_expires_at',a.expires_at,
  'activation_claim_current',coalesce(a.state='CLAIMED_ONCE'
    AND a.claim_id IS NOT NULL AND a.claimed_at IS NOT NULL
    AND a.claimed_at>=a.approved_at
    AND a.claimed_at>pg_catalog.clock_timestamp()-interval '60 seconds'
    AND a.claimed_at<=pg_catalog.clock_timestamp()
    AND a.expires_at>pg_catalog.clock_timestamp()
    AND a.provider_alias_observed_at IS NULL
    AND a.provider_alias_observed_deployment_id IS NULL
    AND reality_internal.canonical_worker_release_scope_current_v1(a.owner_id,a.shift_id,a.scheduled_alias,a.runtime_scope),false),
  'target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'production_change_permitted',false);
END $function$;
REVOKE ALL ON FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(uuid,uuid,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(uuid,uuid,text,text,text) TO service_role;

   OR p_scope->>'target_review_continuity_ci_run_id'=p_scope->>'gateway_ci_run_id'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_maintenance_verified_artifact_handoffs_v1 h
    JOIN reality_internal.owner_internal_maintenance_jobs_v1 m ON m.incident_id=h.maintenance_id AND m.owner_id=h.owner_id
     AND m.claimed_shift_id=h.shift_id AND m.source_ref=h.source_ref
    JOIN reality_internal.owner_maintenance_independent_case_ci_v1 ci ON ci.maintenance_id=h.maintenance_id
     AND ci.owner_id=h.owner_id AND ci.shift_id=h.shift_id AND ci.source_ref=h.source_ref
     AND ci.case_specific_ci_receipt_sha256=h.source_case_ci_receipt_sha256
     AND ci.source_epoch_frozen_red_verified=true AND ci.code_correction_green_verified=true
    WHERE h.owner_id=p_owner_id AND h.shift_id=p_shift_id AND h.source_ref=p_scope->>'source_ref'
     AND h.maintenance_id::text=p_scope->>'maintenance_id' AND h.target_review_receipt_sha256 IS NULL
     AND m.independent_frozen_test_receipt_sha256=h.source_case_ci_receipt_sha256
     AND m.original_job_completed=false AND m.production_changed=false AND m.exact_install_approval_receipt_sha256 IS NULL
     AND p_scope->'exact_target_review_artifact'=pg_catalog.jsonb_build_object(
      'owner_id',h.owner_id,'shift_id',h.shift_id,'maintenance_id',h.maintenance_id,'source_ref',h.source_ref,
      'candidate_commit_sha',h.exact_candidate_commit_sha,'candidate_source_blob_sha',h.candidate_source_blob_sha,
      'case_ci_receipt_sha256',h.source_case_ci_receipt_sha256,'artifact_receipt_sha256',h.review_receipt_sha256,
      'github_artifact_digest',h.github_artifact_digest)
     AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(g->'obligations') o
      WHERE o->>'original_work_id'=p_scope->>'original_work_id' AND o->>'source_ref'=h.source_ref
       AND o->>'internal_maintenance_verifier_receipt_sha256'=h.source_case_ci_receipt_sha256
       AND o->>'internal_maintenance_independent_frozen_ci_verified'='true'))
  THEN RETURN false;END IF;
 END IF;
 END IF;
 END IF; -- diagnostic vs original full handoff
 s:=public.reality_read_governed_worker_release_schedule_v1((p_scope->>'cron_job_id')::bigint);
 RETURN s->>'status'='GOVERNED_RELEASE_CRON_SCHEDULE_READ_ONLY'
  AND s->>'host'=p_scheduled_alias AND s->>'active'='true'
  AND s->>'credential_values_exposed'='false' AND s->>'method'='POST'
  AND s->>'endpoint_path'='/api/reality/governed-employee-shift-worker'
  AND s->>'read_only'='true';
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.canonical_worker_release_scope_current_v1(uuid,uuid,text,jsonb)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.canonical_worker_release_scope_current_v1(uuid,uuid,text,jsonb) TO service_role;

-- Preserve the existing exact approval read contract while separating a
-- current single-use activation window from historical claim evidence.
CREATE OR REPLACE FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(p_owner_id uuid, p_shift_id uuid, p_release_sha text, p_scheduled_alias text, p_capability_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_APPROVAL_READ_SERVICE_ONLY';
 END IF;
 SELECT * INTO a FROM
  reality_internal.governed_worker_release_approvals_v1
 WHERE owner_id=p_owner_id AND shift_id=p_shift_id
   AND release_sha=p_release_sha AND scheduled_alias=p_scheduled_alias
   AND capability_key=p_capability_key
   AND p_capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND ((state='APPROVED_ONCE' AND expires_at>pg_catalog.clock_timestamp()
    AND reality_internal.canonical_worker_release_scope_current_v1(owner_id,shift_id,scheduled_alias,runtime_scope))
    OR (state='CLAIMED_ONCE' AND claim_id IS NOT NULL AND claimed_at IS NOT NULL));
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_OWNER_APPROVAL_NOT_FOUND',
   'owner_approval_granted',false);
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
  'owner_id',a.owner_id,'shift_id',a.shift_id,
  'release_sha',a.release_sha,'release_ref',a.release_ref,
  'scheduled_alias',a.scheduled_alias,
  'capability_key',a.capability_key,
  'receipt_sha256',a.approval_receipt_sha256,
  'approved_at',a.approved_at,'runtime_scope',a.runtime_scope,'claim_id',a.claim_id,'claimed_at',a.claimed_at,'decision_state',a.state,
  -- Historical claimed receipts remain readable after expiry. They are not
  -- reusable activation authority. The provider adapter requires this
  -- separate fresh authorization before the actual external write.
  'activation_expires_at',a.expires_at,
  'activation_claim_current',coalesce(a.state='CLAIMED_ONCE'
    AND a.claim_id IS NOT NULL AND a.claimed_at IS NOT NULL
    AND a.claimed_at>=a.approved_at
    AND a.claimed_at>pg_catalog.clock_timestamp()-interval '60 seconds'
    AND a.claimed_at<=pg_catalog.clock_timestamp()
    AND a.expires_at>pg_catalog.clock_timestamp()
    AND a.provider_alias_observed_at IS NULL
    AND a.provider_alias_observed_deployment_id IS NULL
    AND reality_internal.canonical_worker_release_scope_current_v1(a.owner_id,a.shift_id,a.scheduled_alias,a.runtime_scope),false),
  'target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'production_change_permitted',false);
END $function$;
REVOKE ALL ON FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(uuid,uuid,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(uuid,uuid,text,text,text) TO service_role;
