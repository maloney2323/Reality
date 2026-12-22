-- Passive install only: no config changes, authority, work claims or transport.
DO $passive$ BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'ISOLATED_DATABASE_REQUIRED';
 END IF;
 IF current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true)='true' THEN
  RAISE EXCEPTION 'PASSIVE_INSTALL_REQUIRES_DIAGNOSTIC_DELIVERY_OFF';
 END IF;
END $passive$;

-- Use the existing Continuity condition/event inbox and signed release wake.
-- This scope never creates a release, grants authority, or calls a provider.
ALTER TABLE reality_internal.final_loop_resume_conditions_v1
 DROP CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check,
 ADD CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
  'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION',
  'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION'));
ALTER TABLE reality_internal.final_loop_resume_events_v1
 DROP CONSTRAINT final_loop_resume_events_v1_signal_kind_check,
 ADD CONSTRAINT final_loop_resume_events_v1_signal_kind_check CHECK(signal_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
  'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION',
  'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION'));

-- Reusable evidence of exact recorded Start Job consent. An action name is
-- chosen by the trusted caller; no receipt from this reader is a claim.
CREATE OR REPLACE FUNCTION reality_internal.read_start_job_internal_action_v1(
 p_owner uuid,p_shift uuid,p_plan text,p_maintenance uuid,p_source text,p_action text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $action$
DECLARE w record; entry jsonb; authz jsonb; computed text; sorted_sources text; action_list text;
 version text:='EXACT_INTERNAL_MAINTENANCE_START_V1'; test_window_starts timestamptz;
BEGIN
 IF current_user NOT IN ('service_role','postgres') OR p_owner IS NULL OR p_shift IS NULL OR p_maintenance IS NULL
  OR coalesce(p_plan,'') !~ '^sha256:[a-f0-9]{64}$' OR coalesce(p_action,'') NOT IN
  ('INVESTIGATE','BUILD_PRIVATE_CANDIDATE','STAGE_PRIVATE_CANDIDATE','VERIFY_INDEPENDENTLY',
   'REFINE_PRIVATE_CANDIDATE','RUN_FROZEN_TEST_IN_ISOLATION','RETEST_IN_ISOLATION')
 THEN RETURN NULL;END IF;
 SELECT x.source_scope,s.authorized_at,s.planned_start_at,s.planned_end_at INTO STRICT w
 FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s USING (owner_id,shift_id,plan_fingerprint)
 WHERE x.owner_id=p_owner AND x.shift_id=p_shift AND x.plan_fingerprint=p_plan AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.authorized_at IS NOT NULL
  AND s.closed_at IS NULL AND s.planned_start_at<=statement_timestamp() AND s.planned_end_at>statement_timestamp();
 IF jsonb_typeof(w.source_scope) IS DISTINCT FROM 'array' OR jsonb_array_length(w.source_scope) NOT BETWEEN 1 AND 4
 THEN RETURN NULL;END IF;
 SELECT z INTO STRICT entry FROM jsonb_array_elements(w.source_scope) z
 WHERE z->>'maintenance_id'=p_maintenance::text AND z->>'source_ref'=p_source;
 authz:=entry->'internal_start_scope_v1';
 test_window_starts:=w.authorized_at;
 IF authz ? 'frozen_test_window_anchor' OR authz ? 'frozen_test_window_starts_at' THEN
  version:='EXACT_INTERNAL_MAINTENANCE_START_V2';
  test_window_starts:=GREATEST(w.authorized_at,w.planned_start_at);
  IF authz->>'frozen_test_window_anchor' IS DISTINCT FROM 'SCHEDULED_START_OR_AUTHORIZATION'
   OR (authz->>'frozen_test_window_starts_at')::timestamptz IS DISTINCT FROM test_window_starts
  THEN RETURN NULL;END IF;
 END IF;
 IF NOT coalesce(authz @> jsonb_build_object('actions',jsonb_build_array(p_action),'private_only',true,
  'installation_authorized',false,'production_changed',false),false)
  OR coalesce(authz->>'scope_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(w.source_scope) z WHERE z->'internal_start_scope_v1' IS DISTINCT FROM authz
   OR coalesce(z->>'maintenance_id','') !~ '^[a-f0-9-]{36}$' OR coalesce(z->>'origin_shift_id','') !~ '^[a-f0-9-]{36}$'
   OR coalesce(z->>'source_ref','') !~ '^https://github[.]com/maloney2323/Reality/(issues|pull)/[1-9][0-9]*$'
   OR coalesce(z->>'independent_review_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$')
 THEN RETURN NULL;END IF;
 SELECT string_agg(concat_ws('|',z->>'maintenance_id',z->>'origin_shift_id',z->>'source_ref',
  z->>'independent_review_receipt_sha256'),';' ORDER BY (z->>'maintenance_id') COLLATE "C")
 INTO sorted_sources FROM jsonb_array_elements(w.source_scope) z;
 SELECT string_agg(a.key,',' ORDER BY a.n) INTO action_list
 FROM jsonb_array_elements_text(authz->'actions') WITH ORDINALITY a(key,n);
 computed:='sha256:'||encode(sha256(convert_to(version||'|'||p_owner::text||'|'||
  p_plan||'|'||action_list||'|'||sorted_sources,'UTF8')),'hex');
 IF computed IS DISTINCT FROM authz->>'scope_sha256' THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('origin','OWNER_EXACT_START_JOB_SCOPE','scope_sha256',computed,'action',p_action,
  'owner_id',p_owner,'shift_id',p_shift,'maintenance_id',p_maintenance,'source_ref',p_source,
  'authorized_at',w.authorized_at,'planned_end_at',w.planned_end_at,'frozen_test_window_starts_at',test_window_starts,'claim_derived',false,'installation_authorized',false);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END $action$;
REVOKE ALL ON FUNCTION reality_internal.read_start_job_internal_action_v1(uuid,uuid,text,uuid,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_start_job_internal_action_v1(uuid,uuid,text,uuid,text,text)
 TO service_role;

-- CI-only candidate, based on the live isolate's existing qualifier.
-- Install only as part of an independently qualified isolate release.
-- Do not execute on Benchmark: qualify and bind the isolated database instead.
CREATE OR REPLACE FUNCTION reality_internal.read_isolated_diagnostic_preparation_authority_v1(
 p_owner uuid,p_shift uuid,p_plan text,p_maintenance uuid,p_source text,p_review text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $isolated_authority$
DECLARE b jsonb; f jsonb; entry jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role')
  OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR coalesce(p_review,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 -- Both capabilities already belong to the exact Start Job scope. This
 -- reader doesn't grant either or turn a historical checkpoint into consent.
 b:=reality_internal.read_start_job_internal_action_v1(p_owner,p_shift,p_plan,p_maintenance,p_source,'BUILD_PRIVATE_CANDIDATE');
 f:=reality_internal.read_start_job_internal_action_v1(p_owner,p_shift,p_plan,p_maintenance,p_source,'RUN_FROZEN_TEST_IN_ISOLATION');
 IF NOT coalesce(b @> jsonb_build_object('origin','OWNER_EXACT_START_JOB_SCOPE','owner_id',p_owner,
  'shift_id',p_shift,'maintenance_id',p_maintenance,'source_ref',p_source,'action','BUILD_PRIVATE_CANDIDATE',
  'claim_derived',false,'installation_authorized',false),false)
 OR NOT coalesce(f @> jsonb_build_object('origin','OWNER_EXACT_START_JOB_SCOPE','owner_id',p_owner,
  'shift_id',p_shift,'maintenance_id',p_maintenance,'source_ref',p_source,'action','RUN_FROZEN_TEST_IN_ISOLATION',
  'claim_derived',false,'installation_authorized',false),false)
 OR b->>'scope_sha256' IS DISTINCT FROM f->>'scope_sha256'
 OR coalesce(b->>'scope_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR (f->>'frozen_test_window_starts_at')::timestamptz>clock_timestamp()
 OR LEAST((f->>'planned_end_at')::timestamptz,(f->>'frozen_test_window_starts_at')::timestamptz+interval '4 hours')<=clock_timestamp()
 THEN RETURN NULL;END IF;
 SELECT z INTO STRICT entry FROM reality_internal.governed_employee_completion_warrants_v1 w
 CROSS JOIN LATERAL jsonb_array_elements(w.source_scope) z
 WHERE w.owner_id=p_owner AND w.shift_id=p_shift AND w.plan_fingerprint=p_plan AND w.state='ACTIVE'
 AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 AND z->>'maintenance_id'=p_maintenance::text AND z->>'source_ref'=p_source
 AND z->>'origin_shift_id'=p_shift::text AND z->>'independent_review_receipt_sha256'=p_review
 AND z->'internal_start_scope_v1'->>'scope_sha256'=b->>'scope_sha256';
 RETURN jsonb_build_object('grant_receipt_sha256',b->>'scope_sha256','origin','OWNER_EXACT_START_JOB_SCOPE',
  'owner_id',p_owner,'shift_id',p_shift,'maintenance_id',p_maintenance,'source_ref',p_source,
  'review_receipt_sha256',p_review,'read_only',true,'execution_authorized',false,'installation_authorized',false);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END $isolated_authority$;
REVOKE ALL ON FUNCTION reality_internal.read_isolated_diagnostic_preparation_authority_v1(uuid,uuid,text,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_isolated_diagnostic_preparation_authority_v1(uuid,uuid,text,uuid,text,text) TO service_role;
CREATE OR REPLACE FUNCTION reality_internal.read_isolate_exact_diagnostic_test_scope_v1(p_shift_id uuid, p_original_work_id text DEFAULT NULL::text, p_review_receipt_sha256 text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
 SET join_collapse_limit TO '1'
AS $function$
 WITH requested_reviews AS MATERIALIZED (
  SELECT ir.incident_id FROM reality_internal.shift_continuity_independent_reviews_v1 ir
  WHERE ir.shift_id=p_shift_id AND ir.status='SOURCE_MATCHED_NEEDS_FROZEN_TEST'
   AND (p_original_work_id IS NULL OR ir.original_work_id=p_original_work_id)
   AND (p_review_receipt_sha256 IS NULL OR ir.receipt_sha256=p_review_receipt_sha256)
 ), current_demands AS MATERIALIZED (
  SELECT d.* FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
  WHERE EXISTS(SELECT 1 FROM requested_reviews)
 ), eligible AS MATERIALIZED (
 SELECT pg_catalog.jsonb_build_object(
  'schema','reality-qualified-diagnostic-test-scope-v1',
  'status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
  'owner_id',r.owner_id,'shift_id',r.shift_id,'original_work_id',r.original_work_id,'source_ref',r.source_ref,
  'maintenance_id',m.incident_id,'source_head_sha',r.frozen_source_head_sha,
  'source_proof_sha256',d.source_evidence->>'source_proof_sha256',
  'continuity_root_id',d.source_evidence->>'continuity_root_id',
  'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision,
  'review_receipt_sha256',r.receipt_sha256,'investigation_receipt_sha256',r.investigation_receipt_sha256,
  'review_worker_run_id',r.worker_run_id,'diagnostic_evidence_sha256',i.evidence_sha256,
  'grant_receipt_sha256',gr.g->>'grant_receipt_sha256','authority_basis','OWNER_EXACT_START_JOB_SCOPE',
  'registered_existing_capability','RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED',
  'test_preparation_authorized',true,'local_read_only_test_authorized',true,
  'ci_provider_dispatch_authorized',false,'external_publication_authorized',false,
  'execution_authorized',false,'installation_authorized',false,'business_execution_authorized',false,
  'original_job_completed',false,'production_changed',false,'replay_authorized',false,
  'root_cause_verified',false,'frozen_red_verified',false,'read_only',true,
  'next_action','QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',
  'unresolved_proof_gates',d.source_evidence->'unresolved_proof_gates') AS value
 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.incident_id=m.incident_id
  AND i.owner_id=m.owner_id AND i.shift_id=m.origin_shift_id
  AND i.investigation_receipt_sha256=m.investigation_receipt_sha256
 JOIN reality_internal.shift_continuity_independent_reviews_v1 r ON r.incident_id=i.incident_id
  AND r.owner_id=i.owner_id AND r.shift_id=i.shift_id AND r.original_work_id=m.original_customer_work_id
  AND r.source_ref=m.source_ref AND r.receipt_sha256=m.independent_review_receipt_sha256
  AND r.investigation_receipt_sha256=i.investigation_receipt_sha256 AND r.reviewer=i.independent_reviewer
  AND r.status='SOURCE_MATCHED_NEEDS_FROZEN_TEST' AND r.source_head_sha=r.frozen_source_head_sha
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.event_id=r.review_event_id
  AND ev.owner_id=r.owner_id AND ev.shift_id=r.shift_id AND ev.original_work_id=r.original_work_id
  AND ev.source_ref=r.source_ref AND ev.continuity_head_sha256=r.continuity_head_sha256
  AND ev.state='SHADOW_OBSERVED' AND ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
  AND ev.source_receipt_sha256=r.investigation_receipt_sha256 AND ev.previous_receipt_sha256=i.evidence_sha256
  AND ev.governed_wake_worker_run_id=r.worker_run_id
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=r.worker_run_id
  AND run.status='COMPLETED' AND run.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION'
  AND run.finished_at>=r.completed_at
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.owner_id=r.owner_id AND wake.shift_id=r.shift_id AND wake.release_claim_id=ev.release_continuation_claim_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
  AND 'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'=any(wake.registered_capabilities)
 JOIN reality_internal.governed_worker_release_approvals_v1 rel ON rel.claim_id=wake.release_claim_id
  AND rel.owner_id=r.owner_id AND rel.shift_id=r.shift_id AND rel.release_sha=wake.running_release_sha
  AND rel.state='CLAIMED_ONCE' AND rel.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND rel.provider_alias_observed_at>=rel.claimed_at AND rel.provider_alias_observed_at<=run.started_at
  AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
  AND rel.runtime_scope @> '{"diagnostic_only":true,"diagnostic_review_continuation_v1":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND rel.runtime_scope @> '{"target_environment":"ISOLATED_PREVIEW","runtime_database_project_ref":"txqgqqievsttobujcsli"}'::jsonb
  AND rel.approved_at IS NOT NULL AND rel.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.claimed_at>=rel.approved_at AND rel.expires_at>run.finished_at
  AND rel.runtime_scope->>'diagnostic_incident_id'=i.incident_id::text
  AND rel.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
  AND rel.runtime_scope->>'original_work_id'=r.original_work_id AND rel.runtime_scope->>'source_ref'=r.source_ref
 JOIN current_demands d
  ON d.owner_id=r.owner_id AND d.shift_id=r.shift_id
  AND (d.evidence_key=i.evidence_key OR (
   -- A new qualifier snapshot can change its receipt after a completed
   -- interruption review. Keep the original frozen evidence, and rebind
   -- only against the same currently qualified source and durable handoff.
   d.evidence_key=i.source_evidence->>'prior_qualified_demand_key'
   AND i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
   AND NOT EXISTS(SELECT 1 FROM current_demands exact_d
     WHERE exact_d.owner_id=r.owner_id AND exact_d.shift_id=r.shift_id AND exact_d.evidence_key=i.evidence_key)
   AND d.source_evidence->>'continuity_root_id'=i.source_evidence->>'continuity_root_id'
   AND d.source_evidence->>'source_proof_sha256'=i.source_evidence->>'source_proof_sha256'
   AND d.source_evidence->>'acceptance_contract_sha256'=i.source_evidence->>'acceptance_contract_sha256'
   AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 old
    WHERE old.event_id::text=i.source_evidence->'interrupted_operation_receipt'->>'event_id'
     AND old.owner_id=r.owner_id AND old.shift_id=r.shift_id AND old.original_work_id=r.original_work_id
     AND old.source_ref=r.source_ref AND old.continuity_head_sha256=ev.continuity_head_sha256
     AND old.continuity_revision=ev.continuity_revision AND old.state='SHADOW_STALE'
     AND old.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
     AND old.predispatch_delivery_recovery_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-interrupted-test-to-review-handoff-v1','prior_event_id',old.event_id,
      'incident_id',i.incident_id,'investigation_receipt_sha256',r.investigation_receipt_sha256,
      'investigation_worker_run_id',r.independent_verdict->>'investigation_worker_run_id',
      'interruption_receipt_sha256',i.source_evidence->'interrupted_operation_receipt'->>'receipt_sha256',
      'replay_authorized',false,'execution_authorized',false,'provider_outcome_verified',false,
      'original_job_completed',false,'production_changed',false)
     AND old.predispatch_delivery_recovery_receipt->>'receipt_sha256'='sha256:'||
      pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((old.predispatch_delivery_recovery_receipt-'receipt_sha256')::text,'UTF8')),'hex'))
  ))
  AND d.source_evidence->>'original_work_id'=r.original_work_id AND d.source_evidence->>'source_ref'=r.source_ref
  AND d.source_evidence->>'source_head_sha'=r.frozen_source_head_sha
  AND d.source_evidence->>'continuity_head_sha256'=ev.continuity_head_sha256
  AND d.source_evidence->>'continuity_revision'=ev.continuity_revision::text
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=r.shift_id AND s.owner_id=r.owner_id
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
  AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp()
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
  AND w.plan_fingerprint=s.plan_fingerprint AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 CROSS JOIN LATERAL (SELECT reality_internal.read_isolated_diagnostic_preparation_authority_v1(
   r.owner_id,r.shift_id,w.plan_fingerprint,m.incident_id,r.source_ref,r.receipt_sha256) AS g) gr
 WHERE current_user IN ('postgres','service_role') AND reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE AND r.shift_id=p_shift_id
  AND (p_original_work_id IS NULL OR r.original_work_id=p_original_work_id)
  AND (p_review_receipt_sha256 IS NULL OR r.receipt_sha256=p_review_receipt_sha256)
  -- A consumed test handoff is historical, never an eligible retry.
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 old
   WHERE old.owner_id=r.owner_id AND old.shift_id=r.shift_id AND old.original_work_id=r.original_work_id
    AND old.source_ref=r.source_ref AND old.continuity_head_sha256=ev.continuity_head_sha256
    AND old.continuity_revision=ev.continuity_revision AND old.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
    AND old.source_receipt_sha256=r.receipt_sha256 AND old.previous_receipt_sha256=r.investigation_receipt_sha256
    AND old.state='SHADOW_STALE'
    AND old.predispatch_delivery_recovery_receipt @> pg_catalog.jsonb_build_object(
     'schema','reality-interrupted-test-to-review-handoff-v1','prior_event_id',old.event_id,
     'replay_authorized',false,'execution_authorized',false,'provider_outcome_verified',false,
     'original_job_completed',false,'production_changed',false)
    AND old.predispatch_delivery_recovery_receipt->>'receipt_sha256'='sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((old.predispatch_delivery_recovery_receipt-'receipt_sha256')::text,'UTF8')),'hex'))
  AND m.maintenance_kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND m.original_customer_work_id=r.original_work_id
  AND m.phase IN ('BLOCKED_NEEDS_OWNER_AUTHORITY','OPEN_NEEDS_FROZEN_SOURCE_REPRODUCTION')
  AND m.independent_frozen_test_receipt_sha256 IS NULL AND m.exact_install_approval_receipt_sha256 IS NULL
  AND m.repaired_capability_receipt_sha256 IS NULL AND m.original_job_completed=false AND m.production_changed=false
  AND m.installation_authorized_by_discovery=false AND m.external_action_authorized_by_discovery=false
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND i.source_evidence->>'schema'='reality-qualifier-architecture-blocker-v1'
  AND i.assigned_function_id<>i.reviewer_function_id
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  AND r.independent_verdict @> '{"evidence_kind":"QUALIFIER_ARCHITECTURE_DIAGNOSTIC","root_cause_verified":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false,"replay_authorized":false}'::jsonb
  AND r.independent_verdict->>'review_worker_run_id'=run.run_id::text
  AND r.independent_verdict->>'investigation_worker_run_id'<>run.run_id::text
  AND r.receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(r.independent_verdict::text,'UTF8')),'hex')
  AND gr.g IS NOT NULL
  AND gr.g->>'grant_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
 )
 SELECT CASE WHEN count(*)=1 THEN (pg_catalog.jsonb_agg(value)->0) ELSE NULL END FROM eligible;
$function$;

REVOKE ALL ON FUNCTION reality_internal.read_isolate_exact_diagnostic_test_scope_v1(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_isolate_exact_diagnostic_test_scope_v1(uuid,text,text) TO service_role;

-- CI-only isolated adaptation of the existing exact diagnostic staging/claim.
-- No release or authority is created here. The already approved, independently
-- observed release and current Start Job scope must independently match.
CREATE UNIQUE INDEX IF NOT EXISTS final_loop_diagnostic_test_preparation_once_v1
 ON reality_internal.final_loop_resume_events_v1(shift_id,original_work_id,source_receipt_sha256)
 WHERE signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION';

CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_test_release_scope_v1(p_release_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $test_release$
DECLARE a record; d jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 rel
 WHERE rel.claim_id=p_release_claim AND rel.state='CLAIMED_ONCE'
  AND rel.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND rel.approved_at IS NOT NULL AND rel.claimed_at>=rel.approved_at
  AND rel.expires_at>clock_timestamp()
  AND coalesce(rel.runtime_scope->>'grant_receipt_sha256','')~'^sha256:[a-f0-9]{64}$'
  AND rel.provider_alias_observed_at>=rel.claimed_at
  AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
  AND rel.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.runtime_scope @> '{"diagnostic_only":true,"diagnostic_test_preparation_v1":true,"target_environment":"ISOLATED_PREVIEW","runtime_database_project_ref":"txqgqqievsttobujcsli","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND rel.runtime_scope->>'release_sha'=rel.release_sha AND rel.runtime_scope->>'release_ref'=rel.release_ref
  AND rel.runtime_scope->>'owner_id'=rel.owner_id::text AND rel.runtime_scope->>'shift_id'=rel.shift_id::text
  AND rel.runtime_scope->>'scheduled_alias'=rel.scheduled_alias
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=rel.scheduled_alias AND newer.provider_alias_observed_at>rel.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=reality_internal.read_isolate_exact_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',a.runtime_scope->>'diagnostic_review_receipt_sha256');
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','maintenance_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'review_receipt_sha256',a.runtime_scope->>'diagnostic_review_receipt_sha256',
  'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',a.runtime_scope->'continuity_revision','next_action','QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',
  'read_only',true,'test_preparation_authorized',true,'local_read_only_test_authorized',true,
  'ci_provider_dispatch_authorized',false,'external_publication_authorized',false,
  'execution_authorized',false,'installation_authorized',false,'business_execution_authorized',false,
  'original_job_completed',false,'production_changed',false,'replay_authorized',false,
  'root_cause_verified',false,'frozen_red_verified',false),false)
 OR d->>'authority_basis' IS DISTINCT FROM 'OWNER_EXACT_START_JOB_SCOPE'
 OR d->>'grant_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'grant_receipt_sha256'
 THEN RETURN NULL;END IF;
 RETURN d;
END $test_release$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_test_release_scope_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_diagnostic_test_release_scope_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_diagnostic_test_preparation_v1(p_release_claim uuid)
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $test_stage$
DECLARE d jsonb; ev uuid; m record; causal text; rebound boolean:=false;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 d:=reality_internal.read_diagnostic_test_release_scope_v1(p_release_claim);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT * INTO m FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE incident_id=(d->>'maintenance_id')::uuid AND owner_id=(d->>'owner_id')::uuid
  AND origin_shift_id=(d->>'shift_id')::uuid AND phase='BLOCKED_NEEDS_OWNER_AUTHORITY'
  AND recovery_state='READY_FOR_BUILD' AND frozen_test_build IS NULL
  AND claimed_shift_id IS NULL AND pg_catalog.jsonb_array_length(build_attempt_receipts)=0
 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT event_id INTO ev FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.shift_id=m.origin_shift_id AND e.owner_id=m.owner_id AND e.original_work_id=m.original_customer_work_id
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND e.source_receipt_sha256=d->>'review_receipt_sha256'
  AND e.release_continuation_claim_id=p_release_claim AND e.state='SHADOW_PENDING'
  AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL;
 IF FOUND THEN RETURN ev;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.shift_id=m.origin_shift_id AND e.original_work_id=m.original_customer_work_id AND
  (e.state='SHADOW_PENDING' OR (e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND e.source_receipt_sha256=d->>'review_receipt_sha256')))
 THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1(shift_id,owner_id,original_work_id,source_ref,
  condition_kind,subscribed_receipt_sha256,continuity_head_sha256,continuity_revision,next_qualified_action,
  unresolved_proof_gates,proposed_transition,state)
 VALUES(m.origin_shift_id,m.owner_id,m.original_customer_work_id,m.source_ref,'VERIFIED_DIAGNOSTIC_TEST_PREPARATION',
  d->>'investigation_receipt_sha256',d->>'continuity_head_sha256',(d->>'continuity_revision')::bigint,
  'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',d->'unresolved_proof_gates','RECOVER','SUSPENDED') ON CONFLICT DO NOTHING;
 -- The existing condition is a mutable subscription; its historical
 -- delivery and signed interruption remain immutable. Move the frontier
 -- only to the distinctly reviewed successor, never replay the old test.
 UPDATE reality_internal.final_loop_resume_conditions_v1 c
 SET subscribed_receipt_sha256=d->>'investigation_receipt_sha256'
 WHERE c.owner_id=m.owner_id AND c.shift_id=m.origin_shift_id AND c.original_work_id=m.original_customer_work_id
  AND c.source_ref=m.source_ref AND c.condition_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND c.continuity_head_sha256=d->>'continuity_head_sha256' AND c.continuity_revision=(d->>'continuity_revision')::bigint
  AND c.next_qualified_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
  AND c.state='SUSPENDED' AND c.subscribed_receipt_sha256<>d->>'investigation_receipt_sha256'
  AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 old
   JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.incident_id=m.incident_id
    AND i.owner_id=m.owner_id AND i.shift_id=m.origin_shift_id
    AND i.source_evidence->'interrupted_operation_receipt'->>'event_id'=old.event_id::text
   JOIN reality_internal.shift_continuity_independent_reviews_v1 ir ON ir.incident_id=i.incident_id
    AND ir.receipt_sha256=d->>'review_receipt_sha256'
    AND ir.investigation_receipt_sha256=d->>'investigation_receipt_sha256'
    AND ir.owner_id=m.owner_id AND ir.shift_id=m.origin_shift_id
   WHERE old.owner_id=c.owner_id AND old.shift_id=c.shift_id AND old.original_work_id=c.original_work_id
    AND old.source_ref=c.source_ref AND old.continuity_head_sha256=c.continuity_head_sha256
    AND old.continuity_revision=c.continuity_revision AND old.previous_receipt_sha256=c.subscribed_receipt_sha256
    AND old.signal_kind=c.condition_kind AND old.state='SHADOW_STALE'
    AND old.predispatch_delivery_recovery_receipt @> pg_catalog.jsonb_build_object(
     'schema','reality-interrupted-test-to-review-handoff-v1','prior_event_id',old.event_id,
     'incident_id',m.incident_id,'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
     'interruption_receipt_sha256',i.source_evidence->'interrupted_operation_receipt'->>'receipt_sha256',
     'replay_authorized',false,'execution_authorized',false,'provider_outcome_verified',false,
     'original_job_completed',false,'production_changed',false)
    AND old.predispatch_delivery_recovery_receipt->>'receipt_sha256'='sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((old.predispatch_delivery_recovery_receipt-'receipt_sha256')::text,'UTF8')),'hex'));
 rebound:=FOUND;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
  WHERE c.shift_id=m.origin_shift_id AND c.owner_id=m.owner_id AND c.original_work_id=m.original_customer_work_id
   AND c.source_ref=m.source_ref AND c.condition_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
   AND c.subscribed_receipt_sha256=d->>'investigation_receipt_sha256'
   AND c.continuity_head_sha256=d->>'continuity_head_sha256' AND c.continuity_revision=(d->>'continuity_revision')::bigint
   AND c.next_qualified_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC' AND c.state='SUSPENDED') THEN
  IF rebound THEN RAISE EXCEPTION 'DIAGNOSTIC_TEST_SUCCESSOR_SUBSCRIPTION_UNVERIFIED';END IF;
  RETURN NULL;END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  m.origin_shift_id::text||'|'||m.original_customer_work_id||'|'||(d->>'continuity_head_sha256')||'|'||
  (d->>'continuity_revision')||'|'||(d->>'investigation_receipt_sha256')||'|'||(d->>'review_receipt_sha256'),'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
  source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
  signal_next_action,release_continuation_claim_id)
 VALUES(m.origin_shift_id,m.owner_id,m.original_customer_work_id,m.source_ref,'VERIFIED_DIAGNOSTIC_TEST_PREPARATION',
  d->>'review_receipt_sha256',d->>'investigation_receipt_sha256',causal,d->>'continuity_head_sha256',
  (d->>'continuity_revision')::bigint,'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',p_release_claim)
 ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 IF rebound AND ev IS NULL THEN RAISE EXCEPTION 'DIAGNOSTIC_TEST_SUCCESSOR_NOT_STAGED';END IF;
 RETURN ev;
END $test_stage$;
REVOKE ALL ON FUNCTION reality_internal.stage_diagnostic_test_preparation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Called only after the existing signed isolate claim has validated the live
-- worker lease, active warrant, preview binding and release SHA.
CREATE OR REPLACE FUNCTION reality_internal.claim_diagnostic_test_preparation_event_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,p_worker uuid,p_lease uuid,p_plan text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $test_claim$
DECLARE e record; d jsonb; n integer;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR NOT EXISTS(
  SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker
  WHERE s.owner_id=p_owner AND s.shift_id=p_shift AND s.plan_fingerprint=p_plan AND s.closed_at IS NULL
   AND s.authorized_at IS NOT NULL AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>clock_timestamp()
   AND r.status='STARTED' AND r.finished_at IS NULL AND r.started_at>=l.claimed_at
   AND r.started_at>clock_timestamp()-interval '3 minutes') THEN RETURN NULL;END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
 WHERE ev.event_id=p_event AND ev.owner_id=p_owner AND ev.shift_id=p_shift AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND ev.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC' AND ev.state='SHADOW_PENDING'
  AND ev.governed_wake_nonce=p_nonce AND ev.governed_wake_request_id IS NOT NULL AND ev.governed_wake_worker_run_id IS NULL
  AND ev.governed_wake_queued_at>clock_timestamp()-interval '5 minutes'
  AND ev.parent_continuation_stage IS NULL AND ev.ledger_return_condition_sha256 IS NULL
  AND a.owner_id=p_owner AND a.shift_id=p_shift AND a.release_sha=p_release_sha AND a.runtime_scope->>'diagnostic_test_preparation_v1'='true'
  AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||ev.continuity_revision::text||'|'||
    ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
  AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
   WHERE c.shift_id=ev.shift_id AND c.owner_id=ev.owner_id AND c.original_work_id=ev.original_work_id
   AND c.source_ref=ev.source_ref AND c.condition_kind=ev.signal_kind AND c.state='SUSPENDED'
   AND c.continuity_head_sha256=ev.continuity_head_sha256 AND c.continuity_revision=ev.continuity_revision
   AND c.subscribed_receipt_sha256=ev.previous_receipt_sha256 AND c.next_qualified_action=ev.signal_next_action)
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=reality_internal.read_diagnostic_test_release_scope_v1(e.release_continuation_claim_id);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object('owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
  'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'review_receipt_sha256',e.source_receipt_sha256,'investigation_receipt_sha256',e.previous_receipt_sha256),false)
  OR d->>'review_worker_run_id'=p_worker::text THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker
 WHERE event_id=p_event AND governed_wake_worker_run_id IS NULL;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN d;
END $test_claim$;
REVOKE ALL ON FUNCTION reality_internal.claim_diagnostic_test_preparation_event_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.claim_diagnostic_test_preparation_event_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text) TO service_role;

-- Isolate-only continuation of the existing signed-release observation route.
-- Claim precedes any provider effect. An independent readback and native
-- event staging commit together; this routine never changes a provider alias.
CREATE OR REPLACE FUNCTION reality_internal.record_isolate_diagnostic_test_delivery_v1(
 p_owner_id uuid,p_shift_id uuid,p_release_sha text,p_release_ref text,
 p_scheduled_alias text,p_deployment_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $delivery$
DECLARE a record; e uuid; d jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL;END IF;
 BEGIN
 SELECT * INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.release_sha=p_release_sha
 AND r.release_ref=p_release_ref AND r.scheduled_alias=p_scheduled_alias
 AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND r.state='CLAIMED_ONCE'
 AND r.claim_id IS NOT NULL AND r.approved_at IS NOT NULL AND r.claimed_at>=r.approved_at
 AND r.expires_at>clock_timestamp()
 AND r.runtime_scope @> '{"target_environment":"ISOLATED_PREVIEW","runtime_database_project_ref":"txqgqqievsttobujcsli","diagnostic_only":true,"diagnostic_test_preparation_v1":true}'::jsonb
 AND r.runtime_scope->>'target_deployment_id'=p_deployment_id
 FOR UPDATE;
 EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
 END;
 -- Serialize with revocation and shift closure. Read the live warrant again
 -- inside the same transaction, not a cached qualification from the route.
 PERFORM 1 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE s.owner_id=p_owner_id AND s.shift_id=p_shift_id AND s.closed_at IS NULL
 AND s.planned_end_at>clock_timestamp() AND w.state='ACTIVE' FOR UPDATE OF s,w;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF a.provider_alias_observed_at IS NOT NULL THEN
  -- Lost acknowledgement: recover the same durable event, without a second
  -- write or a new wake. A revoked or superseded approval cannot advance.
  d:=reality_internal.read_diagnostic_test_release_scope_v1(a.claim_id);
  IF d IS NULL OR a.provider_alias_observed_deployment_id IS DISTINCT FROM p_deployment_id THEN RETURN NULL;END IF;
  BEGIN
  SELECT event_id INTO STRICT e FROM reality_internal.final_loop_resume_events_v1
  WHERE release_continuation_claim_id=a.claim_id AND signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND owner_id=p_owner_id AND shift_id=p_shift_id AND original_work_id=d->>'original_work_id'
  AND source_receipt_sha256=d->>'review_receipt_sha256';
  EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
  END;
 ELSE
  IF a.provider_alias_observed_deployment_id IS NOT NULL THEN RETURN NULL;END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1
  SET provider_alias_observed_at=clock_timestamp(),provider_alias_observed_deployment_id=p_deployment_id
  WHERE request_id=a.request_id AND provider_alias_observed_at IS NULL;
  IF NOT FOUND THEN RETURN NULL;END IF;
  e:=reality_internal.stage_diagnostic_test_preparation_v1(a.claim_id);
  IF e IS NULL THEN RAISE EXCEPTION 'ISOLATE_DIAGNOSTIC_TEST_DELIVERY_NOT_STAGED';END IF;
 END IF;
 RETURN jsonb_build_object('status','ISOLATED_DIAGNOSTIC_TEST_DELIVERY_RECORDED','claim_id',a.claim_id,
 'event_id',e,'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
 'release_sha',p_release_sha,'release_ref',p_release_ref,'scheduled_alias',p_scheduled_alias,'deployment_id',p_deployment_id,
 'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false,'replay_authorized',false);
END $delivery$;
REVOKE ALL ON FUNCTION reality_internal.record_isolate_diagnostic_test_delivery_v1(uuid,uuid,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.record_isolate_diagnostic_test_delivery_v1(uuid,uuid,text,text,text,text) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_record_isolate_diagnostic_test_delivery_v1(
 p_owner_id uuid,p_shift_id uuid,p_release_sha text,p_release_ref text,p_scheduled_alias text,p_deployment_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $rpc$
BEGIN
 IF current_user<>'service_role' THEN RETURN NULL;END IF;
 RETURN reality_internal.record_isolate_diagnostic_test_delivery_v1(
 p_owner_id,p_shift_id,p_release_sha,p_release_ref,p_scheduled_alias,p_deployment_id);
END $rpc$;
REVOKE ALL ON FUNCTION public.reality_record_isolate_diagnostic_test_delivery_v1(uuid,uuid,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_isolate_diagnostic_test_delivery_v1(uuid,uuid,text,text,text,text) TO service_role;

-- Existing Start Job scope can fund preparation only, not external CI or install.
-- Call exclusively from the trusted independent qualification adapter.
CREATE OR REPLACE FUNCTION reality_internal.derive_isolate_diagnostic_test_release_v1(
 p_owner uuid,p_shift uuid,p_original text,p_review text,p_target jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $derive$
DECLARE d jsonb; g jsonb; s record; r reality_internal.governed_worker_release_approvals_v1%ROWTYPE;
  binding jsonb; authority jsonb; fp text; approval text; stamp timestamptz; cutoff timestamptz;
  cap constant text:='REQUALIFY_EXISTING_CONTINUITY_SOURCE';
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
  OR coalesce(p_original,'')!~'^work:[a-f0-9]{32}$' OR coalesce(p_review,'')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_qualification',true),'')=''
  OR p_target IS DISTINCT FROM pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_qualification',true)::jsonb
  OR NOT coalesce(p_target@>'{"preview_only":true,"independent_ci_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"production_changed":false}'::jsonb,false)
  OR p_target->>'release_sha' IS DISTINCT FROM pg_catalog.current_setting('reality.runtime.isolated_checkpoint_release_sha',true)
  OR p_target->>'deployment_id' IS DISTINCT FROM pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_deployment_id',true)
  OR coalesce(p_target->>'release_sha','')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target->>'deployment_id','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
  OR coalesce(p_target->>'release_ref','')!~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
  OR coalesce(p_target->>'scheduled_alias','')!~'^[a-z0-9-]{6,145}[.]vercel[.]app$'
  OR coalesce(p_target->>'provider_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(p_target->>'isolation_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(p_target->>'independent_ci_run_id','')!~'^[1-9][0-9]{0,17}$'
 THEN RETURN NULL;END IF;
 -- The live warrant and shift, not a caller-supplied grant, own expiry.
 SELECT sh.plan_fingerprint,sh.planned_end_at INTO STRICT s
 FROM reality_internal.governed_employee_shifts_v1 sh
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=sh.owner_id
  AND w.shift_id=sh.shift_id AND w.plan_fingerprint=sh.plan_fingerprint
 WHERE sh.owner_id=p_owner AND sh.shift_id=p_shift AND w.state='ACTIVE'
  AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL
  AND sh.planned_start_at<=pg_catalog.clock_timestamp() AND sh.planned_end_at>pg_catalog.clock_timestamp()
 FOR UPDATE OF sh,w;
 d:=reality_internal.read_isolate_exact_diagnostic_test_scope_v1(p_shift,p_original,p_review);
 IF NOT coalesce(d@>pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_original,
  'review_receipt_sha256',p_review,'authority_basis','OWNER_EXACT_START_JOB_SCOPE',
  'status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED','read_only',true,'execution_authorized',false,
  'installation_authorized',false,'ci_provider_dispatch_authorized',false,'external_publication_authorized',false),false)
 THEN RETURN NULL;END IF;
 g:=reality_internal.read_start_job_internal_action_v1(p_owner,p_shift,s.plan_fingerprint,
  (d->>'maintenance_id')::uuid,d->>'source_ref','RUN_FROZEN_TEST_IN_ISOLATION');
 IF g->>'scope_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
  OR coalesce(d->>'grant_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR g->>'frozen_test_window_starts_at' IS NULL OR g->>'planned_end_at' IS NULL THEN RETURN NULL;END IF;
 stamp:=pg_catalog.clock_timestamp();
 cutoff:=LEAST(s.planned_end_at,(g->>'planned_end_at')::timestamptz,
  (g->>'frozen_test_window_starts_at')::timestamptz+interval '4 hours',stamp+interval '15 minutes');
 IF cutoff<=stamp THEN RETURN NULL;END IF;
 binding:=pg_catalog.jsonb_build_object(
  'authority_lane','ISOLATED_EXACT_DIAGNOSTIC_TEST_PREPARATION','target_environment','ISOLATED_PREVIEW',
  'runtime_database_project_ref','txqgqqievsttobujcsli','diagnostic_only',true,'diagnostic_test_preparation_v1',true,
  'runtime_same_shift_verified',true,'independent_qualification_branch_verified',true,
  'independent_gateway_ci_verified',true,'independent_diagnostic_ci_verified',true,
  'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,
  'owner_id',p_owner,'shift_id',p_shift,'plan_fingerprint',s.plan_fingerprint,'original_work_id',p_original,
  'source_ref',d->>'source_ref','diagnostic_review_receipt_sha256',p_review,'diagnostic_incident_id',d->>'maintenance_id',
  'diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256','continuity_root_id',d->>'continuity_root_id',
  'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
  'grant_receipt_sha256',d->>'grant_receipt_sha256','release_sha',p_target->>'release_sha',
  'release_ref',p_target->>'release_ref','scheduled_alias',p_target->>'scheduled_alias',
  'target_deployment_id',p_target->>'deployment_id','provider_release_proof_sha256',p_target->>'provider_proof_sha256',
  'independent_isolation_proof_sha256',p_target->>'isolation_proof_sha256','independent_ci_run_id',p_target->'independent_ci_run_id',
  'execution_authorized',false,'replay_authorized',false,'installation_authorized',false);
 fp:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.jsonb_build_array('exact-isolate-test-release-v1',binding)::text,'UTF8')),'hex');
 authority:=pg_catalog.jsonb_build_object('origin','OWNER_EXACT_START_JOB_SCOPE',
  'scope_sha256',d->>'grant_receipt_sha256','review_receipt_sha256',p_review,
  'action','RUN_FROZEN_TEST_IN_ISOLATION','preparation_only',true);
 -- Start from durable evidence, not a manually constructed release row.
 -- No alias assignment is allowed: the exact target is already observed.
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(owner_id,shift_id,scheduled_alias,release_sha,release_ref,
  capability_key,previous_release_sha,previous_release_ref,independent_ci_run_id,provider_release_proof_sha256,
  independent_isolation_proof_sha256,proposal_fingerprint,runtime_scope,expires_at)
 VALUES(p_owner,p_shift,binding->>'scheduled_alias',binding->>'release_sha',binding->>'release_ref',cap,
  binding->>'release_sha',binding->>'release_ref',(p_target->>'independent_ci_run_id')::bigint,
  p_target->>'provider_proof_sha256',p_target->>'isolation_proof_sha256',fp,binding,cutoff) ON CONFLICT DO NOTHING;
 SELECT a.* INTO STRICT r FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=p_owner AND a.shift_id=p_shift AND a.proposal_fingerprint=fp AND a.runtime_scope=binding
  AND a.state IN ('PREPARED','APPROVED_ONCE','CLAIMED_ONCE') AND a.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
 IF r.state='PREPARED' THEN
  approval:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_array(r.request_id,fp,authority)::text,'UTF8')),'hex');
  UPDATE reality_internal.governed_worker_release_approvals_v1
  SET state='APPROVED_ONCE',approval_receipt_sha256=approval,approved_at=pg_catalog.clock_timestamp()
  WHERE request_id=r.request_id AND state='PREPARED' AND approval_receipt_sha256 IS NULL AND claim_id IS NULL
  RETURNING * INTO STRICT r;
 END IF;
 RETURN pg_catalog.jsonb_build_object('request_id',r.request_id,'state',r.state,'claim_id',r.claim_id,'scope',binding);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation OR invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END $derive$;
REVOKE ALL ON FUNCTION reality_internal.derive_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.derive_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_produce_isolate_diagnostic_test_release_v1(
 p_owner uuid,p_shift uuid,p_original text,p_review text,p_target jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $produce$
DECLARE prepared jsonb; b jsonb; claimed jsonb; delivered jsonb;
BEGIN
 IF current_user<>'service_role' THEN RETURN NULL;END IF;
 prepared:=reality_internal.derive_isolate_diagnostic_test_release_v1(p_owner,p_shift,p_original,p_review,p_target);
 IF prepared IS NULL THEN RETURN NULL;END IF;
 b:=prepared->'scope';
 IF prepared->>'state'='APPROVED_ONCE' THEN
  claimed:=public.reality_claim_governed_signed_worker_release_v1(p_owner,p_shift,b->>'release_sha',b->>'release_ref',
   'REQUALIFY_EXISTING_CONTINUITY_SOURCE',b->>'scheduled_alias',b->>'release_sha',b->>'release_ref',
   (b->>'independent_ci_run_id')::bigint);
  IF claimed->>'status' IS DISTINCT FROM 'EXACT_SIGNED_CAPABILITY_DELIVERY_CLAIMED' THEN
   RAISE EXCEPTION 'ISOLATE_DIAGNOSTIC_TEST_PRODUCED_RELEASE_NOT_CLAIMED';
  END IF;
 END IF;
 delivered:=public.reality_record_isolate_diagnostic_test_delivery_v1(p_owner,p_shift,b->>'release_sha',b->>'release_ref',
  b->>'scheduled_alias',b->>'target_deployment_id');
 IF delivered->>'status' IS DISTINCT FROM 'ISOLATED_DIAGNOSTIC_TEST_DELIVERY_RECORDED'
  OR delivered->>'original_work_id' IS DISTINCT FROM p_original THEN
  RAISE EXCEPTION 'ISOLATE_DIAGNOSTIC_TEST_PRODUCED_RELEASE_NOT_STAGED';
 END IF;
 RETURN delivered;
END $produce$;
REVOKE ALL ON FUNCTION public.reality_produce_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_produce_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb) TO service_role;

-- Acquire only exact authority and lease locks through a bounded definer;
-- do not grant service_role broad UPDATE on the owner warrant or shift.
CREATE OR REPLACE FUNCTION reality_internal.lock_isolate_diagnostic_test_worker_v1(
 p_owner uuid,p_shift uuid,p_worker uuid,p_lease uuid,p_plan text
) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $lock$
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
 THEN RETURN false;END IF;
 PERFORM 1 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker
 WHERE s.shift_id=p_shift AND s.owner_id=p_owner AND s.plan_fingerprint=p_plan
  AND w.state='ACTIVE' AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.status='STARTED' AND r.finished_at IS NULL
  AND r.worker_stage='EXACT_DIAGNOSTIC_FROZEN_TEST_PREPARATION' AND r.started_at>=l.claimed_at
 FOR UPDATE OF s,w,l,r;
 RETURN FOUND;
END $lock$;
REVOKE ALL ON FUNCTION reality_internal.lock_isolate_diagnostic_test_worker_v1(uuid,uuid,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.lock_isolate_diagnostic_test_worker_v1(uuid,uuid,uuid,uuid,text)
 TO service_role;
-- Isolate-only receiver. Runtime flags remain off in a passive package.
-- Claim and existing signed-worker witness are one transaction.
CREATE OR REPLACE FUNCTION public.reality_claim_isolate_diagnostic_test_worker_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,
 p_worker uuid,p_lease uuid,p_plan text,p_deployment text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $receive$
DECLARE d jsonb; rel record; caps text[]; fingerprint text;
BEGIN
 IF current_user<>'service_role'
  OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
 THEN RETURN NULL;END IF;
 SELECT a.claim_id,a.release_ref INTO STRICT rel
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a
  ON a.claim_id=e.release_continuation_claim_id AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.shift_id=p_shift
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND a.release_sha=p_release_sha
  AND a.provider_alias_observed_deployment_id=p_deployment
  AND a.runtime_scope->>'target_deployment_id'=p_deployment;
 IF reality_internal.lock_isolate_diagnostic_test_worker_v1(p_owner,p_shift,p_worker,p_lease,p_plan)
  IS DISTINCT FROM true THEN RETURN NULL;END IF;
 d:=reality_internal.claim_diagnostic_test_preparation_event_v1(
  p_owner,p_shift,p_event,p_nonce,p_release_sha,p_worker,p_lease,p_plan);
 IF d IS NULL THEN RETURN NULL;END IF;
 caps:=ARRAY['REQUALIFY_EXISTING_CONTINUITY_SOURCE',d->>'next_action'];
 fingerprint:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|',p_worker::text,p_owner::text,p_shift::text,p_release_sha,rel.release_ref,
   rel.claim_id::text,pg_catalog.array_to_string(caps,',')),'UTF8')),'hex');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id,owner_id,shift_id,
  running_release_sha,running_release_ref,operating_lane,registered_capabilities,release_receipt_sha256,
  release_claim_id,worker_lease_id)
 VALUES(p_worker,p_owner,p_shift,p_release_sha,rel.release_ref,'NORMAL_SIGNED_SHIFT',
  caps,fingerprint,rel.claim_id,p_lease);
 RETURN pg_catalog.jsonb_build_object('status','ISOLATED_DIAGNOSTIC_TEST_WORKER_CLAIMED',
  'owner_id',p_owner,'shift_id',p_shift,'event_id',p_event,'worker_run_id',p_worker,'lease_id',p_lease,
  'release_sha',p_release_sha,'deployment_id',p_deployment,'claim_id',rel.claim_id,'scope',d,
  'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $receive$;
REVOKE ALL ON FUNCTION public.reality_claim_isolate_diagnostic_test_worker_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_isolate_diagnostic_test_worker_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text)
 TO service_role;

-- Bind lease acquisition, actual run, native claim and pulse atomically.
-- The ordinary cooldown remains for unrelated work. Only the same released
-- review may transfer its lease to its separately qualified next event.
CREATE OR REPLACE FUNCTION public.reality_receive_isolate_diagnostic_test_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,
 p_worker uuid,p_lease uuid,p_plan text,p_deployment text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $receive$
DECLARE prev uuid; d jsonb; r jsonb; pulse jsonb; admission jsonb; stamp timestamptz;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
 OR current_setting('reality.runtime.isolated_checkpoint_wake_enabled',true) IS DISTINCT FROM 'true'
 OR current_setting('reality.runtime.isolated_checkpoint_release_sha',true) IS DISTINCT FROM p_release_sha
 OR current_setting('reality.runtime.isolated_diagnostic_test_deployment_id',true) IS DISTINCT FROM p_deployment
 OR p_worker IS NULL OR p_lease IS NULL THEN RETURN NULL; END IF;
 SELECT w.worker_lease_id,scope.value INTO STRICT prev,d
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
 CROSS JOIN LATERAL (SELECT reality_internal.read_diagnostic_test_release_scope_v1(a.claim_id) AS value) scope
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id::text=scope.value->>'review_worker_run_id'
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.shift_id=p_shift AND e.governed_wake_nonce=p_nonce
 AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND e.state='SHADOW_PENDING'
 AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_request_id IS NOT NULL
 AND e.governed_wake_queued_at>clock_timestamp()-interval '5 minutes'
 AND a.runtime_scope->>'authority_lane'='ISOLATED_EXACT_DIAGNOSTIC_TEST_PREPARATION'
 AND a.runtime_scope->>'plan_fingerprint'=p_plan AND a.release_sha=p_release_sha
 AND a.provider_alias_observed_deployment_id=p_deployment AND w.owner_id=p_owner AND w.shift_id=p_shift
 AND w.worker_run_id<>p_worker AND w.worker_lease_id<>p_lease
 AND scope.value->>'original_work_id'=e.original_work_id AND scope.value->>'review_receipt_sha256'=e.source_receipt_sha256
 FOR UPDATE OF e SKIP LOCKED;
 IF jsonb_typeof(d->'unresolved_proof_gates') IS DISTINCT FROM 'array'
 OR jsonb_array_length(d->'unresolved_proof_gates') NOT BETWEEN 1 AND 40
 OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(d->'unresolved_proof_gates') k WHERE k IS NULL OR k!~'^[A-Z][A-Z0-9_]{3,120}$')
 OR coalesce(d->>'source_ref','')!~'^https://github[.]com/maloney2323/Reality/pull/[1-9][0-9]*$'
 THEN RETURN NULL;END IF;
 admission:=public.reality_claim_governed_shift_worker_run_v1(p_lease);
 IF admission->>'status'='WAKE_COALESCED_ACTIVE_OR_COOLDOWN' THEN
  stamp:=clock_timestamp();
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 l
   SET claim_id=p_lease,claimed_at=stamp,lease_expires_at=stamp+interval '6 minutes',
    next_wake_at=greatest(l.next_wake_at,stamp),released_at=NULL
   WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.claim_id=prev
   AND l.released_at IS NOT NULL AND l.lease_expires_at<=stamp AND l.released_at<=stamp
   AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 review
    WHERE review.run_id::text=d->>'review_worker_run_id' AND review.status='COMPLETED'
     AND review.started_at>=l.claimed_at AND review.finished_at<=l.released_at);
  IF NOT FOUND THEN RETURN NULL; END IF;
 ELSIF admission->>'status' IS DISTINCT FROM 'WAKE_CLAIMED' OR admission->>'claim_id' IS DISTINCT FROM p_lease::text
 THEN RAISE EXCEPTION 'DIAGNOSTIC_LEASE_UNVERIFIED';END IF;
 r:=public.reality_record_signed_worker_actual_run_v1(p_worker,'STARTED','EXACT_DIAGNOSTIC_FROZEN_TEST_PREPARATION');
 IF r->>'status' IS DISTINCT FROM 'SIGNED_WORKER_RUN_STARTED' OR r->>'run_id' IS DISTINCT FROM p_worker::text THEN RAISE EXCEPTION 'DIAGNOSTIC_RUN_UNVERIFIED';END IF;
 r:=public.reality_claim_isolate_diagnostic_test_worker_v1(p_owner,p_shift,p_event,p_nonce,p_release_sha,p_worker,p_lease,p_plan,p_deployment);
 IF r->>'status' IS DISTINCT FROM 'ISOLATED_DIAGNOSTIC_TEST_WORKER_CLAIMED' OR r->'scope' IS DISTINCT FROM d THEN RAISE EXCEPTION 'DIAGNOSTIC_ADMISSION_UNVERIFIED';END IF;
 pulse:=public.reality_record_employee_shift_worker_pulse_v1(p_shift,'WAKE_RECEIVED',NULL);
 IF pulse->>'status' IS DISTINCT FROM 'SHIFT_WORKER_PULSE_DURABLY_RECORDED' OR pulse->>'shift_id' IS DISTINCT FROM p_shift::text
 OR pulse->>'worker_status' IS DISTINCT FROM 'WAKE_RECEIVED' THEN RAISE EXCEPTION 'DIAGNOSTIC_PULSE_UNVERIFIED';END IF;
 RETURN r;
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $receive$;
REVOKE ALL ON FUNCTION public.reality_receive_isolate_diagnostic_test_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_receive_isolate_diagnostic_test_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text) TO service_role;

-- Isolate candidate. Preserve the existing general discovery and review observers.
DO $guard$ BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'ISOLATED_DATABASE_REQUIRED';
 END IF;
END $guard$;
-- Extend the existing discovery ledger's closed enumeration only.
-- These labels cannot authorize a test, source mutation, or installation.
ALTER TABLE reality_internal.owner_internal_maintenance_jobs_v1
 DROP CONSTRAINT IF EXISTS owner_internal_maintenance_jobs_v1_maintenance_kind_check,
 ADD CONSTRAINT owner_internal_maintenance_jobs_v1_maintenance_kind_check
 CHECK(maintenance_kind IN ('EMPLOYEE_QUALIFICATION_HANDOFF_STALLED','QUALIFIED_EVIDENCE_JOB_BLOCKED','SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'));
ALTER TABLE reality_internal.owner_internal_maintenance_jobs_v1
 DROP CONSTRAINT IF EXISTS owner_internal_maintenance_jobs_independent_review_status_check,
 ADD CONSTRAINT owner_internal_maintenance_jobs_independent_review_status_check
 CHECK(independent_review_status IN ('NO_ORIGINAL_ADMISSION_CONFIRMED','SOURCE_CHANGED_NEEDS_FROZEN_TEST','SOURCE_MATCHED_NEEDS_FROZEN_TEST'));


CREATE OR REPLACE FUNCTION reality_internal.observe_isolate_reviewed_maintenance_v1(p_owner uuid,p_shift uuid,p_review text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $observe$
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN false; END IF;
 -- An independently reviewed architecture diagnostic is a distinct
 -- technical obligation on the SAME original, not a new customer original
 -- and not a continuation of an already settled historical repair.
 -- Discovery may register the existing incident, but the standing
 -- diagnostic activation delegation is not an exact test/execution warrant.
 insert into reality_internal.owner_internal_maintenance_jobs_v1(
  incident_id,owner_id,origin_shift_id,maintenance_kind,
  assignee,independent_reviewer,source_ref,independent_review_status,
  independent_review_receipt_sha256,investigation_receipt_sha256,phase,
  original_customer_work_id)
 select i.incident_id,i.owner_id,i.shift_id,i.kind,
  i.assigned_employee,i.independent_reviewer,r.source_ref,r.status,
  r.receipt_sha256,i.investigation_receipt_sha256,'BLOCKED_NEEDS_OWNER_AUTHORITY',
  r.original_work_id
 from reality_internal.owner_shift_continuity_incidents_v1 i
 join reality_internal.governed_employee_shifts_v1 s on s.shift_id=i.shift_id and s.owner_id=i.owner_id
  and s.closed_at is null and s.authorized_at is not null
  and s.planned_start_at<=pg_catalog.clock_timestamp() and s.planned_end_at>pg_catalog.clock_timestamp()
 join reality_internal.shift_continuity_independent_reviews_v1 r on r.incident_id=i.incident_id
  and r.owner_id=i.owner_id and r.shift_id=i.shift_id
  and r.investigation_receipt_sha256=i.investigation_receipt_sha256
  and r.status='SOURCE_MATCHED_NEEDS_FROZEN_TEST'
  and r.source_head_sha=r.frozen_source_head_sha
  and r.reviewer=i.independent_reviewer
  and r.original_job_completed=false and r.installation_authorized=false and r.production_changed=false
 join reality_internal.final_loop_resume_events_v1 ev on ev.event_id=r.review_event_id
  and ev.owner_id=r.owner_id and ev.shift_id=r.shift_id and ev.original_work_id=r.original_work_id
  and ev.source_ref=r.source_ref and ev.continuity_head_sha256=r.continuity_head_sha256
  and ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' and ev.state='SHADOW_OBSERVED'
  and ev.source_receipt_sha256=i.investigation_receipt_sha256
  and ev.previous_receipt_sha256=i.evidence_sha256 and ev.governed_wake_worker_run_id=r.worker_run_id
 join reality_internal.signed_worker_actual_runs_v1 run on run.run_id=r.worker_run_id
  and run.status='COMPLETED' and run.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION'
  and run.finished_at>=r.completed_at
 join reality_internal.governed_signed_worker_release_wakes_v1 wake on wake.worker_run_id=run.run_id
  and wake.owner_id=r.owner_id and wake.shift_id=r.shift_id and wake.release_claim_id=ev.release_continuation_claim_id
  and wake.operating_lane='NORMAL_SIGNED_SHIFT'
  and 'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'=any(wake.registered_capabilities)
 join reality_internal.governed_worker_release_approvals_v1 a on a.claim_id=wake.release_claim_id
  and a.owner_id=r.owner_id and a.shift_id=r.shift_id and a.state='CLAIMED_ONCE'
  and a.release_sha=wake.running_release_sha and a.provider_alias_observed_at>=a.claimed_at
  and a.provider_alias_observed_at<=run.started_at
  and a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  and a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  and a.runtime_scope @> '{"diagnostic_only":true,"diagnostic_review_continuation_v1":true,"production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false}'::jsonb
  and a.runtime_scope->>'diagnostic_incident_id'=i.incident_id::text
  and a.runtime_scope->>'original_work_id'=r.original_work_id
  and a.runtime_scope->>'source_ref'=r.source_ref
  and a.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
 join reality_internal.owner_continuity_qualification_routes_v1 q on q.owner_id=r.owner_id and q.source_ref=r.source_ref
  and q.intake_family='SIGNED_SHIFT_SOURCE'
  and q.reconciliation_snapshot->>'shift_id'=r.shift_id::text
  and q.reconciliation_snapshot->>'original_candidate_work_id'=r.original_work_id
  and q.reconciliation_snapshot->>'source_head_sha'=r.frozen_source_head_sha
  and q.reconciliation_snapshot->'independently_reviewed_diagnostic_input'->>'review_receipt_sha256'=r.receipt_sha256
  and q.reconciliation_snapshot->'independently_reviewed_diagnostic_input'->>'investigation_receipt_sha256'=i.investigation_receipt_sha256
  and q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
 where i.owner_id=p_owner and i.shift_id=p_shift and r.receipt_sha256=p_review and i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  and i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  and i.source_evidence->>'schema'='reality-qualifier-architecture-blocker-v1'
  and i.source_evidence->>'original_work_id'=r.original_work_id and i.source_evidence->>'source_ref'=r.source_ref
  and i.source_evidence->>'source_head_sha'=r.frozen_source_head_sha
  and i.source_evidence->>'continuity_head_sha256'=ev.continuity_head_sha256
  and i.source_evidence->>'continuity_revision'=ev.continuity_revision::text
  and i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  and i.assigned_employee is not null and i.independent_reviewer is not null
  and i.assigned_function_id<>i.reviewer_function_id
  and i.repair_executed=false and i.installation_authorized=false and i.production_changed=false
  and r.independent_verdict @> '{"evidence_kind":"QUALIFIER_ARCHITECTURE_DIAGNOSTIC","root_cause_verified":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false,"replay_authorized":false}'::jsonb
  and r.independent_verdict->>'review_worker_run_id'=run.run_id::text
  and r.independent_verdict->>'investigation_worker_run_id'<>run.run_id::text
  and r.receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(r.independent_verdict::text,'UTF8')),'hex')
  and r.original_work_id~'^work:[a-f0-9]{32}$'
  and r.source_ref~'^https://github[.]com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[1-9][0-9]*$'
  and not exists(select 1 from reality_internal.owner_internal_maintenance_jobs_v1 already
   where already.incident_id=i.incident_id)
 on conflict(incident_id) do nothing;

 RETURN FOUND;
END $observe$;
REVOKE ALL ON FUNCTION reality_internal.observe_isolate_reviewed_maintenance_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.observe_isolate_reviewed_maintenance_v1(uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_signed_diagnostic_test_build_event_v1(
 p_shift_id uuid,p_worker_run_id uuid,p_release_sha text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $draft_event$
DECLARE e record; d jsonb;
BEGIN
 IF current_user<>'service_role' THEN RETURN NULL;END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=p_worker_run_id
  AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND w.running_release_sha=p_release_sha
  AND 'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'=ANY(w.registered_capabilities)
  AND 'REQUALIFY_EXISTING_CONTINUITY_SOURCE'=ANY(w.registered_capabilities)
  AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.release_sha=w.running_release_sha AND a.release_ref=w.running_release_ref
  AND a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.state='CLAIMED_ONCE'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>clock_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>=l.claimed_at
  AND run.started_at>clock_timestamp()-interval '3 minutes'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.owner_id=w.owner_id AND pulse.shift_id=w.shift_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>clock_timestamp()-interval '3 minutes'
 WHERE ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND ev.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
  AND ev.state='SHADOW_PENDING' AND ev.governed_wake_request_id IS NOT NULL
  AND ev.governed_wake_nonce IS NOT NULL AND ev.parent_continuation_stage IS NULL
  AND ev.ledger_return_condition_sha256 IS NULL;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 ev
   WHERE ev.governed_wake_worker_run_id=p_worker_run_id AND ev.state='SHADOW_PENDING')<>1 THEN RETURN NULL;END IF;
 d:=reality_internal.read_diagnostic_test_release_scope_v1(e.release_continuation_claim_id);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object('owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
  'source_ref',e.source_ref,'review_receipt_sha256',e.source_receipt_sha256,'investigation_receipt_sha256',e.previous_receipt_sha256,
  'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision),false)
 OR d->>'review_worker_run_id'=p_worker_run_id::text THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('action','QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC','authority_basis','SIGNED_EXISTING_WARRANT',
  'authority_receipt_sha256',d->>'grant_receipt_sha256','source_revision',p_release_sha,
  'existing_original_work_id',d->>'original_work_id','maintenance_id',d->>'maintenance_id','owner_id',d->>'owner_id',
  'shift_id',p_shift_id,'source_ref',d->>'source_ref','release_sha',p_release_sha,
  'maintenance_kind','SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED','historical_failure_kind',NULL::text,
  'independent_baseline_receipt_sha256',NULL::text,'independent_diagnostic_receipt_sha256',NULL::text,
  'diagnostic_test_scope',d,'diagnostic_event_id',e.event_id);
END $draft_event$;

REVOKE ALL ON FUNCTION reality_internal.read_signed_diagnostic_test_build_event_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_signed_diagnostic_test_build_event_v1(uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.signed_frozen_test_build_scope_v1(p_shift_id uuid, p_maintenance_id uuid, p_worker_run_id uuid, p_release_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE m record;s record;h record;a record;i record;b record;r record;d record;
 health jsonb;basis jsonb;facts jsonb;failure_evidence jsonb; diagnostic_scope jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FROZEN_TEST_BUILD_SERVICE_ONLY';END IF;
 IF coalesce(p_release_sha,'') !~ '^[a-f0-9]{40}$' THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev WHERE ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION') THEN
  diagnostic_scope:=reality_internal.read_signed_diagnostic_test_build_event_v1(p_shift_id,p_worker_run_id,p_release_sha);
  IF diagnostic_scope->>'maintenance_id' IS DISTINCT FROM p_maintenance_id::text THEN RETURN NULL;END IF;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 candidate_job
   WHERE candidate_job.incident_id=p_maintenance_id AND candidate_job.owner_id::text=diagnostic_scope->>'owner_id'
    AND candidate_job.origin_shift_id=p_shift_id AND candidate_job.maintenance_kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    AND candidate_job.source_ref=diagnostic_scope->>'source_ref' AND candidate_job.original_customer_work_id=diagnostic_scope->>'existing_original_work_id'
    AND candidate_job.phase='BLOCKED_NEEDS_OWNER_AUTHORITY' AND candidate_job.original_job_completed=false AND candidate_job.production_changed=false
    AND candidate_job.independent_frozen_test_receipt_sha256 IS NULL AND candidate_job.exact_install_approval_receipt_sha256 IS NULL
    AND candidate_job.repaired_capability_receipt_sha256 IS NULL AND candidate_job.independent_failure_baseline_receipt_sha256 IS NULL
    AND pg_catalog.jsonb_array_length(candidate_job.build_attempt_receipts)=0
    AND ((candidate_job.recovery_state='READY_FOR_BUILD' AND candidate_job.frozen_test_build IS NULL AND candidate_job.claimed_shift_id IS NULL)
      OR (candidate_job.recovery_state='CLAIM_ACTIVE' AND candidate_job.claimed_shift_id=p_shift_id
       AND candidate_job.frozen_test_build->>'state'='CLAIMED' AND candidate_job.frozen_test_build->>'worker_run_id'=p_worker_run_id::text
       AND candidate_job.frozen_test_build->'scope'=diagnostic_scope))) THEN RETURN NULL;END IF;
  RETURN diagnostic_scope;
 END IF;
 SELECT sh.shift_id,sh.owner_id,w.source_scope INTO s
 FROM reality_internal.governed_employee_shifts_v1 sh
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.shift_id=sh.shift_id AND w.owner_id=sh.owner_id AND w.plan_fingerprint=sh.plan_fingerprint
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse
 ON pulse.shift_id=sh.shift_id AND pulse.owner_id=sh.owner_id
 WHERE sh.shift_id=p_shift_id AND sh.closed_at IS NULL AND sh.authorized_at IS NOT NULL
 AND sh.planned_end_at>pg_catalog.clock_timestamp()
 AND sh.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
 AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 AND pulse.last_worker_status='WAKE_RECEIVED'
 AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
 WHERE r.run_id=p_worker_run_id AND r.status='STARTED' AND r.finished_at IS NULL
 AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes');
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO m FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE incident_id=p_maintenance_id AND owner_id=s.owner_id AND claimed_shift_id=p_shift_id
 AND phase IN ('OPEN_NEEDS_BUSINESS_WORK_ROOT_CAUSE','OPEN_NEEDS_FROZEN_SOURCE_REPRODUCTION')
 AND independent_frozen_test_receipt_sha256 IS NULL AND repaired_capability_receipt_sha256 IS NULL
 AND exact_install_approval_receipt_sha256 IS NULL AND original_job_completed=false
 AND production_changed=false AND independent_failure_baseline_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$';
 IF NOT FOUND THEN RETURN NULL;END IF;
 health:=public.reality_read_owner_shift_handoff_health_v1(s.owner_id);
 IF health->>'status'<>'SIGNED_OWNER_SHIFT_HANDOFF_HEALTH_READ_ONLY'
 OR health->>'shift_id'<>p_shift_id::text THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.owner_repair_scope_handoffs_v1
 WHERE shift_id=p_shift_id AND owner_id=s.owner_id AND source_ref=m.source_ref
 AND state='SOURCE_RECHECKED' AND approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
 AND continued_at IS NOT NULL AND source_file ~ '^src/[A-Za-z0-9_./-]+[.]js$'
 AND candidate_commit_sha ~ '^[a-f0-9]{40}$'
 AND handoff_id::text=health->'repair_scope'->>'handoff_id'
 AND approval_receipt_sha256=health->'repair_scope'->>'owner_approval_receipt'
 AND health->'repair_scope'->>'next_action'='EXECUTE_NEW_INDEPENDENT_CASE_SPECIFIC_FROZEN_CI'
 AND health->'repair_scope'->>'independent_frozen_ci_after_approval_verified'='false'
 AND health->'repair_scope'->>'work_scope_approved'='true';
 IF FOUND THEN
  basis:=pg_catalog.jsonb_build_object('action','EXECUTE_NEW_INDEPENDENT_CASE_SPECIFIC_FROZEN_CI',
   'authority_basis','APPROVED_EXACT_SOURCE_SCOPE','authority_receipt_sha256',a.approval_receipt_sha256,
   'source_revision',a.candidate_commit_sha,'approved_target_path',a.source_file,
   'approved_target_blob_sha',a.candidate_blob_sha,'baseline_run_id',a.baseline_run_id,
   'green_run_id',a.green_run_id,'prior_frozen_test_sha256',a.frozen_test_sha256,
   'work_order_fingerprint',a.work_order_fingerprint);
 ELSE
  SELECT * INTO h FROM reality_internal.owner_maintenance_signed_repair_handoffs_v1
  WHERE maintenance_id=m.incident_id AND owner_id=s.owner_id AND shift_id=p_shift_id
  AND source_ref=m.source_ref AND origin_shift_id=m.origin_shift_id
  AND work_phase='NEEDS_CASE_SPECIFIC_FROZEN_RED'
  AND independent_baseline_receipt_sha256=m.independent_failure_baseline_receipt_sha256
  AND independent_diagnostic_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(s.source_scope) e
    WHERE e->>'maintenance_id'=m.incident_id::text AND e->>'source_ref'=m.source_ref
    AND e->>'origin_shift_id'=m.origin_shift_id::text
    AND e->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256)
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(health->'maintenance_handoffs') e
    WHERE e->>'source_ref'=m.source_ref
    AND e->>'next_action'='RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE'
    AND e->>'case_ci_artifact_recorded'='false');
  IF NOT FOUND THEN RETURN NULL;END IF;
  -- Resolve the existing receipt to its exact historical observation and
  -- investigation. A receipt label alone is not a concrete test input.
  SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1
   WHERE incident_id=m.incident_id AND owner_id=m.owner_id
    AND shift_id=m.origin_shift_id
    AND investigation_receipt_sha256=m.investigation_receipt_sha256
    AND investigation_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
    AND investigated_at IS NOT NULL;
  IF NOT FOUND THEN RETURN NULL;END IF;
  IF m.failure_baseline_kind='HISTORICAL_ZERO_ORIGINAL_CLAIMS_WITH_SIGNED_INQUIRIES' THEN
   SELECT * INTO b FROM reality_internal.shift_business_qualification_reviews_v1
    WHERE incident_id=m.incident_id AND owner_id=m.owner_id
     AND shift_id=m.origin_shift_id AND source_ref=m.source_ref
     AND investigation_receipt_sha256=m.investigation_receipt_sha256
     AND receipt_sha256=m.independent_review_receipt_sha256
     AND reviewer=m.independent_reviewer AND status='NO_ORIGINAL_ADMISSION_CONFIRMED'
     AND original_claim_count=0 AND prior_inquiry_count>=2
     AND original_job_completed=false AND repair_executed=false
     AND installation_authorized=false AND production_changed=false
     AND completed_at IS NOT NULL;
   IF NOT FOUND THEN RETURN NULL;END IF;
   facts:=pg_catalog.jsonb_build_object('review_status',b.status,
    'original_claim_count',b.original_claim_count,'prior_inquiry_count',b.prior_inquiry_count,
    'source_claim_id',b.source_claim_id,'source_provider_sha256',b.current_provider_sha256,
    'reviewed_at',b.completed_at);
  ELSIF m.failure_baseline_kind='HISTORICAL_SOURCE_EPOCH_MISMATCH_INDEPENDENTLY_REOBSERVED' THEN
   SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
    WHERE incident_id=m.incident_id AND owner_id=m.owner_id
     AND shift_id=m.origin_shift_id AND source_ref=m.source_ref
     AND investigation_receipt_sha256=m.investigation_receipt_sha256
     AND receipt_sha256=m.independent_review_receipt_sha256
     AND reviewer=m.independent_reviewer AND status='SOURCE_CHANGED_NEEDS_FROZEN_TEST'
     AND previously_reviewed_sha256<>current_provider_sha256
     AND original_job_completed=false AND installation_authorized=false
     AND production_changed=false AND completed_at IS NOT NULL;
   IF NOT FOUND THEN RETURN NULL;END IF;
   facts:=pg_catalog.jsonb_build_object('review_status',r.status,
    'previously_reviewed_sha256',r.previously_reviewed_sha256,
    'source_provider_sha256',r.current_provider_sha256,'reviewed_at',r.completed_at);
  ELSE RETURN NULL;END IF;
  SELECT * INTO d FROM reality_internal.signed_maintenance_executor_claims_v1
   WHERE maintenance_id=m.incident_id AND owner_id=m.owner_id
    AND shift_id=p_shift_id AND source_ref=m.source_ref
    AND source_epoch_receipt_sha256=h.source_epoch_receipt_sha256
    AND ci_independent_diagnostic_receipt_sha256=h.independent_diagnostic_receipt_sha256
    AND ci_independent_verified_at IS NOT NULL
    AND ci_independent_diagnostic_run_id>0 AND ci_independent_diagnostic_artifact_id>0
    AND ci_independent_artifact_digest ~ '^sha256:[a-f0-9]{64}$';
  IF NOT FOUND THEN RETURN NULL;END IF;
  failure_evidence:=pg_catalog.jsonb_build_object(
   'schema','reality-signed-frozen-test-observation-v1',
   'owner_id',m.owner_id,'shift_id',p_shift_id,'origin_shift_id',m.origin_shift_id,
   'maintenance_id',m.incident_id,'source_ref',m.source_ref,
   'existing_original_work_id',h.existing_original_work_id,
   'historical_failure_kind',m.failure_baseline_kind,
   'baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256,
   'independent_review_receipt_sha256',m.independent_review_receipt_sha256,
   'investigation_receipt_sha256',m.investigation_receipt_sha256,
   'source_epoch_receipt_sha256',h.source_epoch_receipt_sha256,
   'diagnostic_receipt_sha256',h.independent_diagnostic_receipt_sha256,
   'diagnostic_run_id',d.ci_independent_diagnostic_run_id,
   'diagnostic_artifact_id',d.ci_independent_diagnostic_artifact_id,
   'diagnostic_artifact_digest',d.ci_independent_artifact_digest,
   'historical_observation',facts,
   'investigation_hypothesis',pg_catalog.jsonb_build_object(
    'diagnosis',pg_catalog.left(i.diagnosis,1500),
    'proposed_upgrade',pg_catalog.left(i.proposed_upgrade,1600),
    'independent_test_requirement',pg_catalog.left(i.independent_test_requirement,1600),
    'limitations',pg_catalog.left(i.limitations,1500)),
   'historical_observation_only',true,'root_cause_verified',false,
   'frozen_red_verified',false,'original_job_completed',false,'installation_authorized',false);
  basis:=pg_catalog.jsonb_build_object('action','RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE',
   'authority_basis','SIGNED_EXISTING_WARRANT','authority_receipt_sha256',h.handoff_receipt_sha256,
   'source_revision',p_release_sha,'existing_original_work_id',h.existing_original_work_id,
   'source_epoch_receipt_sha256',h.source_epoch_receipt_sha256,
   'independent_diagnostic_receipt_sha256',h.independent_diagnostic_receipt_sha256,
   'failure_evidence',failure_evidence);
 END IF;
 RETURN basis||pg_catalog.jsonb_build_object('maintenance_id',m.incident_id,'owner_id',s.owner_id,
  'shift_id',p_shift_id,'source_ref',m.source_ref,'release_sha',p_release_sha,
  'historical_failure_kind',m.failure_baseline_kind,'maintenance_kind',m.maintenance_kind,
  'independent_baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256);
END $function$;

CREATE OR REPLACE FUNCTION public.reality_claim_signed_maintenance_frozen_test_draft_v1(p_shift_id uuid, p_worker_run_id uuid, p_release_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE m record;v jsonb;lease jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FROZEN_TEST_BUILD_SERVICE_ONLY';END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev WHERE ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION') THEN
  v:=reality_internal.read_signed_diagnostic_test_build_event_v1(p_shift_id,p_worker_run_id,p_release_sha);
  IF v IS NOT NULL THEN
   SELECT incident_id INTO m FROM reality_internal.owner_internal_maintenance_jobs_v1
    WHERE incident_id=(v->>'maintenance_id')::uuid AND claimed_shift_id IS NULL AND frozen_test_build IS NULL
     AND recovery_state='READY_FOR_BUILD' AND pg_catalog.jsonb_array_length(build_attempt_receipts)=0
    FOR UPDATE SKIP LOCKED;
   IF FOUND THEN
    v:=reality_internal.signed_frozen_test_build_scope_v1(p_shift_id,m.incident_id,p_worker_run_id,p_release_sha);
    IF v IS NOT NULL THEN
     lease:=pg_catalog.jsonb_build_object('state','CLAIMED','request_id',pg_catalog.gen_random_uuid(),
      'worker_run_id',p_worker_run_id,'scope',v,'claimed_at',clock_timestamp(),'attempt_number',1);
     UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET frozen_test_build=lease,
      claimed_shift_id=p_shift_id,recovery_state='CLAIM_ACTIVE' WHERE incident_id=m.incident_id;
     RETURN v||pg_catalog.jsonb_build_object('status','SIGNED_FROZEN_TEST_DRAFT_LEASED',
      'request_id',lease->>'request_id','model_invocation_authorized',true,
      'independent_ci_verified',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
    END IF;
   END IF;
  END IF;
  RETURN pg_catalog.jsonb_build_object('status','NO_NEW_SIGNED_FROZEN_TEST_DRAFT_READY',
   'model_invocation_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 END IF;
 FOR m IN SELECT incident_id,recovery_state,frozen_test_build,build_attempt_receipts FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE claimed_shift_id=p_shift_id AND recovery_state IN ('READY_FOR_BUILD','REENTRY_AUTHORIZED') AND original_job_completed=false
 AND (build_reentry_not_before IS NULL OR build_reentry_not_before<=pg_catalog.clock_timestamp())
 AND pg_catalog.jsonb_array_length(build_attempt_receipts)<3
 ORDER BY created_at,incident_id FOR UPDATE SKIP LOCKED LOOP
  v:=reality_internal.signed_frozen_test_build_scope_v1(p_shift_id,m.incident_id,p_worker_run_id,p_release_sha);
  IF v IS NULL THEN CONTINUE;END IF;
  IF m.recovery_state='REENTRY_AUTHORIZED' AND (m.frozen_test_build->'scope'->>'authority_receipt_sha256' IS DISTINCT FROM v->>'authority_receipt_sha256' OR m.frozen_test_build->'scope'->>'source_ref' IS DISTINCT FROM v->>'source_ref') THEN CONTINUE;END IF;
  lease:=pg_catalog.jsonb_build_object('state','CLAIMED','request_id',pg_catalog.gen_random_uuid(),
   'worker_run_id',p_worker_run_id,'scope',v,'claimed_at',pg_catalog.clock_timestamp(),'attempt_number',pg_catalog.jsonb_array_length(m.build_attempt_receipts)+1);
  UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET frozen_test_build=lease,recovery_state='CLAIM_ACTIVE',build_reentry_not_before=NULL WHERE incident_id=m.incident_id;
  RETURN v||pg_catalog.jsonb_build_object('status','SIGNED_FROZEN_TEST_DRAFT_LEASED',
   'request_id',lease->>'request_id','model_invocation_authorized',true,
   'independent_ci_verified',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 END LOOP;
 RETURN pg_catalog.jsonb_build_object('status','NO_NEW_SIGNED_FROZEN_TEST_DRAFT_READY',
  'model_invocation_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
END $function$;

CREATE OR REPLACE FUNCTION public.reality_record_signed_maintenance_frozen_test_draft_v1(p_maintenance_id uuid, p_request_id uuid, p_release_sha text, p_candidate jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE l jsonb;v jsonb;h text;n integer;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FROZEN_TEST_BUILD_SERVICE_ONLY';END IF;
 SELECT frozen_test_build INTO l FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE incident_id=p_maintenance_id FOR UPDATE;
 v:=public.reality_read_signed_maintenance_frozen_test_draft_scope_v1(p_maintenance_id,p_request_id,p_release_sha);
 IF v->>'status' IS DISTINCT FROM 'SIGNED_MAINTENANCE_CANDIDATE_SOURCE_BROKER_SCOPE_VERIFIED'
 THEN RETURN pg_catalog.jsonb_build_object('status','FROZEN_TEST_DRAFT_SCOPE_CHANGED_NO_WRITE');END IF;
 IF pg_catalog.jsonb_typeof(p_candidate) IS DISTINCT FROM 'object' OR length(p_candidate::text)>24000
 OR coalesce(p_candidate->>'state','') NOT IN ('DRAFT','PROVIDER_UNVERIFIED','INSUFFICIENT_EVIDENCE')
 OR (p_candidate->>'state'='DRAFT' AND (
 coalesce(p_candidate->>'model_response_id','') !~ '^resp_[A-Za-z0-9_-]{4,160}$'
 OR coalesce(p_candidate->>'target_path','') !~ '^src/[A-Za-z0-9_./-]+[.]js$'
 OR p_candidate->>'target_path' LIKE '%..%'
 OR coalesce(p_candidate->>'target_blob_sha','') !~ '^[a-f0-9]{40}$'
 OR length(coalesce(p_candidate->>'test_source','')) NOT BETWEEN 100 AND 16000
 OR length(coalesce(p_candidate->>'expected_failure','')) NOT BETWEEN 20 AND 1000
 OR (v->>'approved_target_path' IS NOT NULL AND (v->>'approved_target_path'<>p_candidate->>'target_path'
 OR v->>'approved_target_blob_sha'<>p_candidate->>'target_blob_sha'))))
 THEN RAISE EXCEPTION 'FROZEN_TEST_DRAFT_INVALID';END IF;
 h:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_build_object(
 'scope',l->'scope','request_id',p_request_id,'candidate',p_candidate)::text,'UTF8')),'hex');
 UPDATE reality_internal.owner_internal_maintenance_jobs_v1
 SET frozen_test_build=l||pg_catalog.jsonb_build_object('state',p_candidate->>'state',
 'candidate',p_candidate,'receipt_sha256',h,'recorded_at',pg_catalog.clock_timestamp())
 WHERE incident_id=p_maintenance_id;
 IF v->>'action'='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC' THEN
  IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
   WHERE m.incident_id=p_maintenance_id AND m.claimed_shift_id::text=v->>'shift_id'
    AND m.frozen_test_build->>'receipt_sha256'=h AND m.frozen_test_build->'scope'=l->'scope'
    AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(m.build_attempt_receipts) b WHERE b->>'receipt_sha256'=h AND b=m.frozen_test_build))
  THEN RAISE EXCEPTION 'DIAGNOSTIC_DRAFT_JOURNAL_READBACK_MISMATCH';END IF;
  UPDATE reality_internal.final_loop_resume_events_v1 e SET state='SHADOW_OBSERVED',observed_at=clock_timestamp()
   WHERE e.event_id=(v->>'diagnostic_event_id')::uuid AND e.state='SHADOW_PENDING' AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
    AND e.governed_wake_worker_run_id::text=l->>'worker_run_id'
    AND e.shift_id::text=v->>'shift_id' AND e.owner_id::text=v->>'owner_id'
    AND e.source_receipt_sha256=v->'diagnostic_test_scope'->>'review_receipt_sha256';
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'DIAGNOSTIC_DRAFT_EVENT_RETURN_CAS_FAILED';END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED',
  'maintenance_id',p_maintenance_id,'request_id',p_request_id,'draft_state',p_candidate->>'state',
  'receipt_sha256',h,'independent_ci_verified',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false);
END $function$;

CREATE OR REPLACE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid DEFAULT NULL::uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE a record; target text; pinned_sha text; token text; bypass text;
 req bigint; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_checkpoint_wake_enabled',true) IS DISTINCT FROM 'true'
 THEN RETURN NULL;END IF;
 -- An isolated branch must have its own Vault values. Never fall back to a
 -- shared benchmark host or infer a host from caller-supplied headers.
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_isolated_worker_url_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_isolated_worker_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_isolated_worker_bypass_v1')
 INTO target,token,bypass FROM vault.decrypted_secrets
 WHERE name IN ('reality_final_loop_isolated_worker_url_v1','reality_final_loop_isolated_worker_token_v1',
  'reality_final_loop_isolated_worker_bypass_v1');
 pinned_sha:=pg_catalog.current_setting('reality.runtime.isolated_checkpoint_release_sha',true);
 IF coalesce(token,'') !~ '^[a-f0-9]{64}$' OR pg_catalog.length(coalesce(bypass,''))<10
  OR coalesce(pinned_sha,'') !~ '^[a-f0-9]{40}$'
  OR target IS NULL OR target LIKE 'https://reality-signed-worker-maloney2323-5310s-projects.vercel.app/%'
 THEN RETURN NULL;END IF;
 SELECT x.owner_id,x.shift_id,x.release_sha,x.runtime_scope,e.event_id,
  e.signal_kind,CASE WHEN e.signal_kind IN ('QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION') THEN pg_catalog.gen_random_uuid() ELSE (x.runtime_scope->>'nonce')::uuid END AS wake_nonce
 INTO a FROM reality_internal.governed_worker_release_approvals_v1 x
 JOIN reality_internal.final_loop_resume_events_v1 e
  ON e.shift_id=x.shift_id AND e.owner_id=x.owner_id AND
  (e.event_id::text=x.runtime_scope->>'event_id' OR e.release_continuation_claim_id=x.claim_id)
 JOIN reality_internal.final_loop_resume_conditions_v1 c
  ON c.shift_id=e.shift_id AND c.owner_id=e.owner_id AND c.original_work_id=e.original_work_id
  AND c.source_ref=e.source_ref AND c.condition_kind=e.signal_kind
  AND c.subscribed_receipt_sha256=e.previous_receipt_sha256
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.continuity_revision=e.continuity_revision
 WHERE (p_shift_id IS NULL OR e.shift_id=p_shift_id)
  AND x.approved_at IS NOT NULL AND x.expires_at>now_at
  AND ((x.state='APPROVED_ONCE' AND e.event_id::text=x.runtime_scope->>'event_id'
  AND x.runtime_scope @> '{"authority_lane":"ISOLATED_HISTORICAL_CHECKPOINT","runtime_database_project_ref":"txqgqqievsttobujcsli","execution_wake_claimed":false}'::jsonb

  AND e.previous_receipt_sha256=x.approval_receipt_sha256
  AND e.source_receipt_sha256=x.runtime_scope->>'investigation_receipt_sha256'
  AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND e.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY')
  OR (x.state='CLAIMED_ONCE' AND e.release_continuation_claim_id=x.claim_id
   AND x.runtime_scope @> '{"authority_lane":"ISOLATED_HISTORICAL_CHECKPOINT","runtime_database_project_ref":"txqgqqievsttobujcsli","execution_wake_claimed":true,"source_check_only":true}'::jsonb
   AND NOT (x.runtime_scope ? 'source_check_scope')
   AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.signal_next_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'
   AND c.next_qualified_action=e.signal_next_action
   AND e.previous_receipt_sha256=x.runtime_scope->'independent_review_receipt'->>'independent_review_receipt_sha256'
   AND e.source_receipt_sha256=x.runtime_scope->>'qualifier_receipt_sha256'
   AND x.runtime_scope->'isolated_review_lease_closure' @> pg_catalog.jsonb_build_object(
    'lease_id',x.runtime_scope->>'lease_id','review_worker_run_id',x.runtime_scope->>'worker_run_id',
    'review_receipt_sha256',e.previous_receipt_sha256)
   AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 prior
    WHERE prior.claim_id::text=x.runtime_scope->>'lease_id' AND prior.released_at IS NOT NULL))
  OR (x.state='CLAIMED_ONCE' AND e.release_continuation_claim_id=x.claim_id
   AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
   AND e.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
   AND c.next_qualified_action=e.signal_next_action AND c.state='SUSPENDED'
   AND pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true)='true'
   AND x.provider_alias_observed_deployment_id=
       pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_deployment_id',true)
   AND coalesce(x.runtime_scope->>'plan_fingerprint','')~'^sha256:[a-f0-9]{64}$'
   AND coalesce(reality_internal.read_diagnostic_test_release_scope_v1(x.claim_id)
    @> pg_catalog.jsonb_build_object(
     'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
     'source_ref',e.source_ref,'review_receipt_sha256',e.source_receipt_sha256,
     'investigation_receipt_sha256',e.previous_receipt_sha256,
     'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
     'authority_basis','OWNER_EXACT_START_JOB_SCOPE','execution_authorized',false),false)
   AND EXISTS (SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1 w
    WHERE w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.state='ACTIVE'
     AND w.plan_fingerprint=x.runtime_scope->>'plan_fingerprint')))
  AND x.release_sha=pinned_sha AND target='https://'||x.scheduled_alias||'/api/reality/governed-employee-shift-worker'
  AND e.original_work_id=x.runtime_scope->>'original_work_id'
  AND e.source_ref=x.runtime_scope->>'source_ref'
  AND e.continuity_head_sha256=x.runtime_scope->>'continuity_head_sha256'
  AND e.continuity_revision::text=x.runtime_scope->>'continuity_revision'

  AND e.state='SHADOW_PENDING' AND e.governed_wake_requested_at IS NOT NULL
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
   WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>now_at)
  AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL
 ORDER BY e.created_at LIMIT 1 FOR UPDATE OF e,x SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 req:=net.http_post(url:=target,body:='{}'::jsonb,headers:=pg_catalog.jsonb_build_object(
  'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,'Content-Type','application/json',
  'x-reality-governed-owner-id',a.owner_id,'x-reality-governed-shift-id',a.shift_id,
  'x-reality-governed-plan-fingerprint',a.runtime_scope->>'plan_fingerprint',
  'x-reality-governed-event-id',a.event_id,'x-reality-governed-wake-nonce',a.wake_nonce,
  'x-reality-governed-source-check',CASE WHEN a.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' THEN '1' ELSE '0' END,
  'x-reality-governed-wake-kind','DIAGNOSTIC','x-reality-governed-release-sha',a.release_sha)
  || CASE WHEN a.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' THEN '{"x-reality-isolate-delivery-stage":"DIAGNOSTIC_TEST_PREPARATION"}'::jsonb ELSE '{}'::jsonb END,
  timeout_milliseconds:=45000);
 IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'ISOLATED_CHECKPOINT_WAKE_TRANSPORT_NOT_QUEUED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1
 SET governed_wake_request_id=req,governed_wake_queued_at=now_at,
  governed_wake_nonce=a.wake_nonce WHERE event_id=a.event_id;
 RETURN req;
END $function$;

-- The event only signals a completed review. Existing release checks and
-- Governed Auto Trigger retain exclusive control of delivery and admission.
CREATE OR REPLACE FUNCTION reality_internal.on_isolate_review_closeout_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $closeout$
DECLARE r record; target jsonb; result jsonb;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
  OR pg_catalog.current_setting('reality.runtime.isolated_checkpoint_wake_enabled',true) IS DISTINCT FROM 'true'
 THEN RETURN NEW; END IF;
 target:=nullif(pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_qualification',true),'')::jsonb;
 IF target IS NULL THEN RETURN NEW; END IF;
 SELECT owner_id,shift_id,receipt_sha256,original_work_id INTO STRICT r
 FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE worker_run_id=NEW.run_id AND status='SOURCE_MATCHED_NEEDS_FROZEN_TEST';
 PERFORM reality_internal.observe_isolate_reviewed_maintenance_v1(r.owner_id,r.shift_id,r.receipt_sha256);
 result:=public.reality_produce_isolate_diagnostic_test_release_v1(
   r.owner_id,r.shift_id,r.original_work_id,r.receipt_sha256,target);
 IF result IS NULL THEN RAISE WARNING 'ISOLATE_REVIEW_PENDING_QUALIFICATION'; END IF;
 RETURN NEW;
EXCEPTION WHEN no_data_found THEN RETURN NEW;
 WHEN OTHERS THEN
 -- A delivery failure must never erase the signed review or retry the model.
 RAISE WARNING 'ISOLATE_REVIEW_DELIVERY_PENDING SQLSTATE %',SQLSTATE;
 RETURN NEW;
END $closeout$;
REVOKE ALL ON FUNCTION reality_internal.on_isolate_review_closeout_v1() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER isolate_review_closeout_v1 AFTER UPDATE OF status ON reality_internal.signed_worker_actual_runs_v1
FOR EACH ROW WHEN (OLD.status='STARTED' AND NEW.status='COMPLETED'
 AND NEW.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION')
EXECUTE FUNCTION reality_internal.on_isolate_review_closeout_v1();
