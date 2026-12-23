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
CREATE OR REPLACE FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(p_shift_id uuid, p_original_work_id text DEFAULT NULL::text, p_review_receipt_sha256 text DEFAULT NULL::text)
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

REVOKE ALL ON FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text) TO service_role;

