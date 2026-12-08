-- Isolated benchmark candidate. Do not activate without independent release qualification.
DO $anchor$
BEGIN
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.pg_get_functiondef('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM '45bac0ae5776235415beb3ad726ca40ea5d9026a0d8cdae509ced1256c260691'
 THEN RAISE EXCEPTION 'SUCCESSOR_PREPARATION_BASELINE_CHANGED'; END IF;
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.pg_get_functiondef('reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM '9dff6a5a4787d9e7409f619d49f97e6d012f32503ce01691c5addd754d91e4d8'
 THEN RAISE EXCEPTION 'SUCCESSOR_PREPARATION_BASELINE_CHANGED'; END IF;
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.pg_get_functiondef('public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM 'c0be14f6e2add4d5b89385667eebe75e4c8bd6354b47aec622e64ecd9a57bb30'
 THEN RAISE EXCEPTION 'SUCCESSOR_PREPARATION_BASELINE_CHANGED'; END IF;
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.pg_get_functiondef('reality_internal.watch_governed_wake_outbox_v1()'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM '8e278880d209b9b90c2fc8de3025bedc20a2bdc519676d70db504d1c0c41c51e'
 THEN RAISE EXCEPTION 'SUCCESSOR_PREPARATION_BASELINE_CHANGED'; END IF;
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.pg_get_functiondef('public.reality_read_qualifier_architecture_diagnostic_v1(uuid)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM '0bd5d1cb59872b5a06367902e10c7033263b12be41a1ce9d18135fe2c42c578d'
 THEN RAISE EXCEPTION 'SUCCESSOR_PREPARATION_BASELINE_CHANGED'; END IF;
END $anchor$;
CREATE OR REPLACE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE result jsonb; n integer; t jsonb;
BEGIN
 IF current_user NOT IN ('service_role','postgres') OR p_shift_id IS NULL THEN
  RETURN pg_catalog.jsonb_build_object('status','DIAGNOSTIC_SCOPE_UNAVAILABLE','execution_authorized',false);
 END IF;
 SELECT count(*)::integer,pg_catalog.jsonb_agg(
  pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
   'owner_id',d.owner_id,'shift_id',d.shift_id,'original_work_id',d.source_evidence->>'original_work_id',
   'source_ref',d.source_evidence->>'source_ref','plan_fingerprint',s.plan_fingerprint,
   'continuity_root_id',d.source_evidence->>'continuity_root_id',
   'continuity_head_sha256',d.source_evidence->>'continuity_head_sha256',
   'continuity_revision',(d.source_evidence->>'continuity_revision')::bigint,
   'qualifier_receipt_sha256',d.source_evidence->>'qualifier_receipt_sha256',
   'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
   'diagnostic_only',true,'read_only',true,'execution_authorized',false,
   'replay_authorized',false,'installation_authorized',false,'original_job_completed',false,
   'production_changed',false,'signal_integrity_state','INDETERMINATE_MISSING_EVIDENCE')||CASE WHEN d.successor_gap THEN
   pg_catalog.jsonb_build_object('maintenance_successor_gap',d.source_evidence->'maintenance_successor_gap') ELSE '{}'::jsonb END) -> 0
 INTO n,result
 FROM (
 SELECT q.owner_id,q.shift_id,q.evidence_key,q.source_evidence,false AS successor_gap
 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) q
 UNION ALL
 SELECT q.owner_id,q.shift_id,q.evidence_key,q.source_evidence,true AS successor_gap
 FROM reality_internal.read_maintenance_successor_gap_demands_v1(p_shift_id) q
 ) d
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i
  ON i.owner_id=d.owner_id AND i.shift_id=d.shift_id AND i.evidence_key=d.evidence_key
  AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.owner_id=d.owner_id AND s.shift_id=d.shift_id
 WHERE d.source_evidence->>'diagnostic_scope'='EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY'
  AND ((i.phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE') AND i.investigation_attempts<3
   AND (i.next_investigation_at IS NULL OR i.next_investigation_at<=pg_catalog.clock_timestamp()))
   OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
    AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 ir WHERE ir.incident_id=i.incident_id)
    AND reality_internal.read_final_loop_verified_investigation_v1(i.owner_id,i.shift_id,
     i.source_evidence->>'original_work_id',i.source_evidence->>'source_ref',
     i.source_evidence->>'continuity_head_sha256',(i.source_evidence->>'continuity_revision')::bigint) @>
      pg_catalog.jsonb_build_object('evidence_kind','QUALIFIER_ARCHITECTURE_DIAGNOSTIC','incident_id',i.incident_id)))
  AND i.source_evidence->>'schema'='reality-qualifier-architecture-blocker-v1'
  AND (NOT d.successor_gap OR (i.phase='DETECTED' AND i.investigation_attempts=0
   AND i.source_evidence->'maintenance_successor_gap'=d.source_evidence->'maintenance_successor_gap'
   AND i.source_evidence->>'source_proof_sha256'=d.source_evidence->>'source_proof_sha256'
   AND i.source_evidence->>'acceptance_contract_sha256'=d.source_evidence->>'acceptance_contract_sha256'))
  AND i.source_evidence->>'investigation_only'='true'
  AND i.source_evidence->>'execution_authorized'='false'
  AND i.source_evidence->>'replay_authorized'='false'
  AND i.source_evidence->>'installation_authorized'='false'
  AND i.source_evidence->>'original_job_completed'='false'
  AND i.source_evidence->>'production_changed'='false'
  AND i.source_evidence->>'original_work_id'=d.source_evidence->>'original_work_id'
  AND i.source_evidence->>'source_ref'=d.source_evidence->>'source_ref'
  AND i.source_evidence->>'continuity_root_id'=d.source_evidence->>'continuity_root_id'
  AND i.source_evidence->>'continuity_head_sha256'=d.source_evidence->>'continuity_head_sha256'
  AND i.source_evidence->>'continuity_revision'=d.source_evidence->>'continuity_revision'
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex');
 IF n=0 THEN
  -- The reviewed diagnostic is a distinct proof demand, never authority for
  -- external CI, installation, or business execution.
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NOT NULL THEN
   t:=reality_internal.read_qualified_diagnostic_test_scope_v1(p_shift_id,NULL,NULL);
   IF t->>'status'='EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED' AND EXISTS(
    SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
    WHERE m.incident_id::text=t->>'maintenance_id' AND m.recovery_state='READY_FOR_BUILD'
     AND m.claimed_shift_id IS NULL AND m.frozen_test_build IS NULL
     AND pg_catalog.jsonb_array_length(m.build_attempt_receipts)=0)
   THEN
    SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',s.owner_id,'shift_id',s.shift_id,
      'original_work_id',t->>'original_work_id','source_ref',t->>'source_ref','plan_fingerprint',s.plan_fingerprint,
      'continuity_root_id',t->>'continuity_root_id','continuity_head_sha256',t->>'continuity_head_sha256',
      'continuity_revision',t->'continuity_revision','qualifier_receipt_sha256',q.reconciliation_receipt_sha256,
      'diagnostic_incident_id',t->>'maintenance_id','diagnostic_evidence_sha256',t->>'diagnostic_evidence_sha256',
      'diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',t->>'review_receipt_sha256',
      'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false,
      'installation_authorized',false,'original_job_completed',false,'production_changed',false,
      'signal_integrity_state','INDETERMINATE_MISSING_EVIDENCE'))->0 INTO n,result
    FROM reality_internal.governed_employee_shifts_v1 s
    JOIN reality_internal.owner_continuity_qualification_routes_v1 q ON q.owner_id=s.owner_id
     AND q.intake_family='SIGNED_SHIFT_SOURCE' AND q.source_ref=t->>'source_ref'
     AND q.reconciliation_snapshot->>'shift_id'=s.shift_id::text
     AND q.reconciliation_snapshot->>'original_candidate_work_id'=t->>'original_work_id'
     AND q.reconciliation_snapshot->'qualified_diagnostic_test_scope'=t
     AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
     AND q.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
    WHERE s.shift_id=p_shift_id AND s.owner_id::text=t->>'owner_id';
   END IF;
  END IF;
 END IF;
 IF n<>1 THEN RETURN pg_catalog.jsonb_build_object('status','DIAGNOSTIC_SCOPE_UNAVAILABLE','execution_authorized',false);END IF;
 RETURN result;
END $function$
;

CREATE OR REPLACE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; w record; g jsonb; evidence jsonb; d jsonb; interruption jsonb; failed_retry jsonb; recovered record; recovery_count integer; recovery_request_id uuid;
BEGIN
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.provider_alias_observed_at IS NOT NULL
  AND r.runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND r.runtime_scope->>'target_deployment_id'~'^dpl_[A-Za-z0-9_-]{8,75}$'
  AND r.release_sha~'^[a-f0-9]{40}$' AND r.release_ref~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
  AND r.runtime_scope->>'owner_id'=r.owner_id::text AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=a.shift_id AND x.owner_id=a.owner_id AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND x.plan_fingerprint=a.runtime_scope->>'plan_fingerprint'
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
  'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
  OR (g->>'expires_at')::timestamptz<=clock_timestamp()
  OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=a.runtime_scope->>'source_ref')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 c
   WHERE c.request_id::text=g->>'consent_request_id' AND c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.proposal_fingerprint=g->>'consent_proposal_fingerprint' AND a.prepared_at>=c.prepared_at)
  THEN RETURN NULL;END IF;

 -- A new signed builder failure uses the same qualified preparation
 -- transport, without falling through to a historical review receipt.
 IF pg_catalog.to_regprocedure('public.reality_read_current_saved_builder_triage_release_evidence_v1(uuid)') IS NOT NULL THEN
  d:=public.reality_read_current_saved_builder_triage_release_evidence_v1(a.shift_id);
  IF coalesce(d @> pg_catalog.jsonb_build_object(
   'status','CURRENT_SAVED_BUILDER_TRIAGE_RELEASE_EVIDENCE_VERIFIED','builder_failure_triage_v1',true,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',w.plan_fingerprint,
   'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
   'failed_worker_release_sha',a.release_sha,'builder_failure_authority_sha256',g->>'grant_receipt_sha256',
   'read_only',true,'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
   'original_job_completed',false,'production_changed',false),false)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.runtime_scope->>'builder_failure_receipt_sha256'=d->>'builder_failure_receipt_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN d||pg_catalog.jsonb_build_object(
    'prior_request_id',a.request_id,'prior_release_sha',a.release_sha,'release_ref',a.release_ref,
    'preparation_kind','SIGNED_BUILDER_FAILURE_TRIAGE','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  IF d->>'status' IN ('CURRENT_SAVED_BUILDER_TRIAGE_RELEASE_EVIDENCE_VERIFIED','AMBIGUOUS_CURRENT_SAVED_BUILDER_TRIAGE_FAILURE')
  THEN RETURN NULL;END IF;
 END IF;

 -- A distinct successor investigation is bounded by the recorded triage
 -- receipt and the already checked standing grant. No retry of that triage.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'plan_fingerprint',w.plan_fingerprint,'continuity_root_id',a.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false,
  'maintenance_successor_gap',pg_catalog.jsonb_build_object(
   'schema','reality-signed-maintenance-successor-gap-v1','triage_release_claim_id',a.claim_id,
   'investigation_only',true,'replay_authorized',false,'execution_authorized',false)),false)
 AND d->>'diagnostic_incident_id'~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}~'^sha256:[a-f0-9]{64}$'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
 THEN RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'preparation_kind','EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION',
   'successor_gap_receipt_sha256',d#>>'{maintenance_successor_gap,investigation_receipt_sha256}',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   THEN RETURN NULL;END IF;
  -- Reuse the independently verified frozen review. Only a precisely
  -- qualified, consumed activation gap may seed a distinct preparation.
  -- The provider outcome and the old activation fence remain unchanged.
  SELECT count(*)::integer,min(p.request_id::text)::uuid INTO recovery_count,recovery_request_id
  FROM reality_internal.governed_worker_release_approvals_v1 p
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i
   ON i.owner_id=p.owner_id AND i.shift_id=p.shift_id
   AND i.incident_id::text=p.activation_dispatch->'recovery_qualification'->>'incident_id'
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.state='CLAIMED_ONCE' AND p.claim_id IS NOT NULL AND p.provider_alias_observed_at IS NULL
   AND p.provider_alias_observed_deployment_id IS NULL AND p.expires_at<clock_timestamp()-interval '2 minutes'
   AND p.previous_release_sha=a.release_sha AND p.previous_release_ref=a.release_ref
   AND p.runtime_scope->>'rollback_previous_deployment_id'=a.runtime_scope->>'target_deployment_id'
   AND p.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256','original_work_id',d->>'original_work_id',
    'source_ref',d->>'source_ref','continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','diagnostic_only',true,'production_changed',false)
   AND p.activation_dispatch->'recovery_qualification' @> pg_catalog.jsonb_build_object(
    'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','classification','CLAIMED_ACTIVATION_OUTCOME_UNKNOWN',
    'request_id',p.request_id,'claim_id',p.claim_id,'owner_id',p.owner_id,'shift_id',p.shift_id,
    'approval_receipt_sha256',p.approval_receipt_sha256,'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
    'continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','source_evidence_sha256',i.evidence_sha256,
    'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY','historical_claim_preserved',true,
    'provider_effect_verified',false,'provider_nonexecution_verified',false,'new_activation_authorized',false,
    'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false)
   AND p.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((p.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND i.source_evidence=((p.activation_dispatch->'claimed_activation_gap_observation')-'receipt_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v WHERE v.release_claim_id=p.claim_id);
  IF recovery_count=1 THEN
   SELECT p.request_id,p.release_sha,p.runtime_scope->>'target_deployment_id' AS deployment,
    p.activation_dispatch->'recovery_qualification'->>'receipt_sha256' AS receipt
    INTO recovered FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.request_id=recovery_request_id;
   IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.request_id<>recovered.request_id AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
    'claimed_activation_recovery_receipt_sha256',recovered.receipt,'interrupted_activation_request_id',recovered.request_id,
    'interrupted_activation_commit',recovered.release_sha,'interrupted_activation_deployment',recovered.deployment);
  END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $function$
;

CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text; expired_successor record; expiry_receipt jsonb; claimed_preauth_followup boolean:=false; prior_expiry_binding text; prior_timeout jsonb; after_timeout_expiry boolean:=false;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE WHEN d->>'claimed_activation_recovery_receipt_sha256' IS NOT NULL THEN 'claimed_activation_successor_preparation' ELSE CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION' THEN 'successor_gap_preparation' ELSE 'review_preparation' END END;
 evidence_key:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'claimed_activation_recovery_receipt_sha256' WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'successor_gap_preparation' THEN 'successor_gap_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'reality:benchmark-claimed-activation-successor-preparation:v1' WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' WHEN 'saved_builder_triage_preparation' THEN 'reality:benchmark-saved-builder-triage-preparation:v1' WHEN 'successor_gap_preparation' THEN 'reality:benchmark-successor-gap-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 -- A previously sent successor-gap preparation is never replayed.
 IF marker_key='successor_gap_preparation' AND marker IS NOT NULL THEN RETURN NULL;END IF;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 -- Resolve an expired owner-approved preparation before evaluating any fresh send.
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL
  AND pg_catalog.jsonb_typeof(history)='array' AND pg_catalog.jsonb_array_length(history)=2
  AND NOT (marker ? 'authenticated_at') THEN
  IF marker ? 'return_observation' THEN
   -- An expired delivery that never authenticated did not create a preparation.
   -- One new signed delivery may carry the same scoped consent; no new grant.
   restart_binding:=reality_internal.read_benchmark_unstarted_preparation_delivery_fence_v1(
    a.request_id,history||pg_catalog.jsonb_build_array(marker),d);
   IF restart_binding IS NULL THEN RETURN NULL;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   marker:=NULL;
  ELSE
   returned:=reality_internal.read_owner_preparation_transport_timeout_v1(a.request_id,marker,history,d);
   IF returned IS NOT NULL THEN
    UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=pg_catalog.jsonb_set(activation_dispatch,ARRAY[marker_key],marker||pg_catalog.jsonb_build_object('return_observation',returned))
    WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   RETURN NULL;
  END IF;
 END IF;
 -- No second preparation delivery on an unresolved saved failure, even if
 -- the latest provider response is missing or the old signature expired.
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL AND pg_catalog.jsonb_array_length(history)=1 THEN
  restart_receipt:=reality_internal.read_owner_fresh_preparation_binding_v1(a.request_id,marker,d);
  IF restart_receipt IS NULL OR marker->>'authenticated_at' IS NULL
   OR marker->>'issued_at'!~'^[0-9]{1,18}$' OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id::text=marker->>'network_request_id')
  THEN RETURN NULL;END IF;
  restart_binding:=restart_receipt->>'authority_receipt_sha256';
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('owner_fresh_preparation_binding',restart_receipt));
  marker:=NULL;
 END IF;
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL THEN
  -- Reuse the older controller's exact pre-switch rejection pattern. Only
  -- one fresh preparation is possible, after the old signed request expires.
  IF pg_catalog.jsonb_typeof(history) IS DISTINCT FROM 'array' OR pg_catalog.jsonb_array_length(history)<>0
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
    'state','QUEUED','preparation_kind','SIGNED_BUILDER_FAILURE_TRIAGE',
    'builder_failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
    'diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256',
    'grant_receipt_sha256',d->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false),false)
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR coalesce(marker->>'issued_at','')!~'^[0-9]{1,18}$'
   OR marker->>'queued_at' IS NULL OR marker->>'authenticated_at' IS NULL
   OR coalesce(marker->>'target_commit','')!~'^[a-f0-9]{40}$'
   OR coalesce(marker->>'target_deployment','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR EXISTS(SELECT 1 FROM net.http_request_queue p WHERE p.id=(marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 q
    WHERE q.owner_id=a.owner_id AND q.shift_id=a.shift_id AND q.scheduled_alias=a.scheduled_alias
     AND q.request_id<>a.request_id AND q.prepared_at>=(marker->>'queued_at')::timestamptz
     AND q.runtime_scope->>'original_work_id'=d->>'original_work_id'
     AND q.runtime_scope->>'source_ref'=d->>'source_ref')
  THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response p WHERE p.id=(marker->>'network_request_id')::bigint
   AND p.status_code=409 AND p.timed_out IS FALSE AND p.error_msg IS NULL
   AND p.created>=(marker->>'queued_at')::timestamptz AND p.created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND OR NOT (hret.content IS JSON) THEN RETURN NULL; END IF;
  b:=hret.content::jsonb;
  IF NOT coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","qualification_status":"EXISTING_GOVERNED_BROKER_READBACK_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
  returned:=pg_catalog.jsonb_build_object('schema','reality-saved-builder-preparation-rejection-v1',
   'status','EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH',
   'prior_request_id',a.request_id,'shift_id',a.shift_id,'failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
   'previous_network_request_id',marker->>'network_request_id','previous_target_commit',marker->>'target_commit',
   'previous_target_deployment',marker->>'target_deployment','grant_receipt_sha256',d->>'grant_receipt_sha256',
   'controller_response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
   'observed_at',hret.created,'preparation_only',true,'old_request_replay_permitted',false,
   'successor_packet_observed_absent',true,'release_switch_attempted',false,'execution_authorized',false,'production_changed',false);
  restart_binding:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex');
  history:=pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned||
   pg_catalog.jsonb_build_object('receipt_sha256',restart_binding)));
  marker:=NULL;
 END IF;
 IF marker_key='claimed_activation_successor_preparation' AND marker IS NOT NULL
  AND NOT (marker ? 'authenticated_at') THEN
  -- A replacement that failed before authentication is not another expired
  -- prepared packet. Reuse the existing exact timeout recovery only once,
  -- and only when it extends the already verified expiry observation.
  expiry_receipt:=history->0->'return_observation';
  prior_expiry_binding:=marker->>'restart_reconciliation_receipt_sha256';
  IF history IS NULL OR pg_catalog.jsonb_typeof(history)<>'array' THEN RETURN NULL;END IF;
  IF pg_catalog.jsonb_array_length(history)<>1
   OR prior_expiry_binding IS NULL
   OR NOT coalesce(expiry_receipt @> pg_catalog.jsonb_build_object(
    'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED','schema','reality-expired-unclaimed-diagnostic-successor-v1',
    'prior_preparation_request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
    'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'historical_activation_outcome_verified',false,'production_changed',false),false)
   OR expiry_receipt->>'receipt_sha256' IS DISTINCT FROM prior_expiry_binding
   OR prior_expiry_binding IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((expiry_receipt-'receipt_sha256'::text)::text,'UTF8')),'hex')
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
    'state','QUEUED','preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false,
    'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
    'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
    'grant_receipt_sha256',d->>'grant_receipt_sha256'),false)
   OR marker->>'queued_at' IS NULL
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
  THEN RETURN NULL;END IF;
  IF EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(marker->>'network_request_id')::bigint)
  THEN RETURN NULL;END IF;
  claimed_preauth_followup:=true;
 END IF;
 IF marker_key='claimed_activation_successor_preparation' AND marker IS NOT NULL AND NOT claimed_preauth_followup THEN
  -- Allow at most one more renewal after the verified timeout recovery
  -- has actually prepared a packet, and then that exact packet expires
  -- untouched. Never erase prior receipts or reopen the old activation.
  IF pg_catalog.jsonb_typeof(history)='array' AND pg_catalog.jsonb_array_length(history)=2 THEN
   expiry_receipt:=history->0->'return_observation';
   prior_timeout:=history->1->'return_observation';
   after_timeout_expiry:=coalesce(
    expiry_receipt->>'status'='EXPIRED_UNCLAIMED_PREPARATION_FENCED'
    AND expiry_receipt->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((expiry_receipt-'receipt_sha256'::text)::text,'UTF8')),'hex')
    AND prior_timeout @> pg_catalog.jsonb_build_object(
     'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','schema','reality-preparation-authentication-timeout-reconciliation-v1',
     'request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
     'previous_expiry_receipt_sha256',expiry_receipt->>'receipt_sha256',
     'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
     'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false)
    AND prior_timeout->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    AND prior_timeout->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((prior_timeout-'receipt_sha256'::text)::text,'UTF8')),'hex'),false);
  END IF;
  -- The earlier preparation *did* return a packet. Retire only that
  -- exact, elapsed, unclaimed packet and archive its one-use transport.
  -- This cannot resolve the earlier ambiguous activation or replay it.
  IF marker->>'state' IS DISTINCT FROM 'QUEUED'
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
     'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false,
     'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
     evidence_key,d->>evidence_key,'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
     'grant_receipt_sha256',d->>'grant_receipt_sha256'),false)
   OR coalesce(marker->>'target_commit','')!~'^[a-f0-9]{40}$'
   OR coalesce(marker->>'target_deployment','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(marker->>'issued_at','')!~'^[0-9]{1,18}$'
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>'authenticated_at' IS NULL OR marker->>'queued_at' IS NULL
   OR (marker->>'authenticated_at')::timestamptz<(marker->>'queued_at')::timestamptz
   OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR (history IS DISTINCT FROM '[]'::jsonb AND NOT after_timeout_expiry)
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(marker->>'network_request_id')::bigint)
  THEN RETURN NULL;END IF;
  SELECT p.* INTO expired_successor FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.previous_release_sha=a.release_sha AND p.previous_release_ref=a.release_ref
   AND p.release_ref=a.release_ref AND p.release_sha=marker->>'target_commit'
   AND p.runtime_scope->>'target_deployment_id'=marker->>'target_deployment'
   AND p.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,
    'diagnostic_test_preparation_v1',true,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
    'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
    'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
    'production_changed',false)
   AND p.prepared_at>=(marker->>'authenticated_at')::timestamptz
   AND p.state='PREPARED' AND p.expires_at<=stamp
   AND p.claim_id IS NULL AND p.claimed_at IS NULL AND p.approval_receipt_sha256 IS NULL
   AND p.activation_dispatch IS NULL AND p.provider_alias_observed_at IS NULL AND p.provider_alias_observed_deployment_id IS NULL
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v
    WHERE v.owner_id=p.owner_id AND v.shift_id=p.shift_id AND v.running_release_sha=p.release_sha)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
    WHERE other.owner_id=p.owner_id AND other.shift_id=p.shift_id AND other.scheduled_alias=p.scheduled_alias
     AND other.request_id<>p.request_id AND other.request_id<>a.request_id
     AND other.request_id::text<>d->>'interrupted_activation_request_id'
     AND other.runtime_scope->>'original_work_id'=d->>'original_work_id'
     AND other.runtime_scope->>'source_ref'=d->>'source_ref'
     AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256'
     AND other.state<>'EXPIRED_UNAPPROVED')
  FOR UPDATE OF p SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  expiry_receipt:=pg_catalog.jsonb_build_object(
   'schema','reality-expired-unclaimed-diagnostic-successor-v1',
   'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED',
   'prior_preparation_request_id',a.request_id,'expired_successor_request_id',expired_successor.request_id,
   'expired_successor_fingerprint',expired_successor.proposal_fingerprint,
   'previous_target_commit',expired_successor.release_sha,'previous_target_deployment',marker->>'target_deployment',
   'expired_at',expired_successor.expires_at,'observed_at',stamp,
   'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
   'preparation_only',true,'replay_authorized',false,'execution_authorized',false,
   'historical_activation_outcome_verified',false,'production_changed',false);
  IF after_timeout_expiry THEN
   expiry_receipt:=expiry_receipt||pg_catalog.jsonb_build_object('previous_timeout_receipt_sha256',prior_timeout->>'receipt_sha256');
  END IF;
  expiry_receipt:=expiry_receipt||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(expiry_receipt::text,'UTF8')),'hex'));
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET state='EXPIRED_UNAPPROVED'
   WHERE request_id=expired_successor.request_id AND state='PREPARED';
  IF NOT FOUND THEN RETURN NULL;END IF;
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',expiry_receipt));
  restart_binding:=expiry_receipt->>'receipt_sha256';
  marker:=NULL;
 END IF;
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' AND NOT claimed_preauth_followup THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF claimed_preauth_followup AND NOT preauth_timeout THEN RETURN NULL;END IF;
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   IF claimed_preauth_followup THEN
    returned:=returned||pg_catalog.jsonb_build_object(
     'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','previous_expiry_receipt_sha256',prior_expiry_binding,
     'interrupted_activation_request_id',d->>'interrupted_activation_request_id');
   END IF;
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
   IF claimed_preauth_followup THEN restart_binding:=returned->>'receipt_sha256';END IF;
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF marker_key='claimed_activation_successor_preparation' THEN marker:=marker||pg_catalog.jsonb_build_object('interrupted_activation_request_id',d->>'interrupted_activation_request_id','investigation_receipt_sha256',d->>'investigation_receipt_sha256','preparation_only',true,'replay_authorized',false);END IF;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $function$
;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid, p_proposal_fingerprint text, p_intent text, p_issued_at bigint, p_signature text, p_target_commit text, p_target_deployment text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR', 'OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;


 IF p_intent='OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
   AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","diagnostic_only":true,"production_changed":false}'::jsonb
  FOR UPDATE;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'timeout_effect_observation';
  d:=a.activation_dispatch->'recovery_qualification';
  IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
   OR marker->>'qualification_sha256' IS DISTINCT FROM d->>'receipt_sha256'
   OR coalesce(d->>'receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(pg_catalog.concat_ws('|','reality:benchmark-activation-timeout-observation:v1',
    a.request_id::text,a.proposal_fingerprint,a.release_ref,marker->>'host',d->>'receipt_sha256',p_issued_at::text),p_signature)
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('timeout_effect_observation',marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp())) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,
   'proposal_fingerprint',a.proposal_fingerprint,'owner_id',a.owner_id,'shift_id',a.shift_id,'intent',p_intent,
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,
   'scheduled_alias',a.scheduled_alias,'recovery_qualification_sha256',d->>'receipt_sha256',
   'read_only',true,'execution_authorized',false,'production_changed',false);
 END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE WHEN d->>'claimed_activation_recovery_receipt_sha256' IS NOT NULL THEN 'claimed_activation_successor_preparation' ELSE CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION' THEN 'successor_gap_preparation' ELSE 'review_preparation' END END;
 evidence_key:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'claimed_activation_recovery_receipt_sha256' WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'successor_gap_preparation' THEN 'successor_gap_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'reality:benchmark-claimed-activation-successor-preparation:v1' WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' WHEN 'saved_builder_triage_preparation' THEN 'reality:benchmark-saved-builder-triage-preparation:v1' WHEN 'successor_gap_preparation' THEN 'reality:benchmark-successor-gap-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='claimed_activation_successor_preparation' AND (marker->>'interrupted_activation_request_id' IS DISTINCT FROM d->>'interrupted_activation_request_id' OR marker->>'investigation_receipt_sha256' IS DISTINCT FROM d->>'investigation_receipt_sha256' OR p_target_commit=d->>'interrupted_activation_commit' OR p_target_deployment=d->>'interrupted_activation_deployment' OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior WHERE prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='claimed_activation_successor_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND (
    NOT EXISTS(
     SELECT 1
     FROM (SELECT a.activation_dispatch->'claimed_activation_successor_preparation_history' AS h) archive
     CROSS JOIN LATERAL (SELECT archive.h->0->'return_observation' AS expiry, archive.h->1->'return_observation' AS tm, archive.h->2->'return_observation' AS final_expiry) observed
     WHERE observed.expiry->>'status'='EXPIRED_UNCLAIMED_PREPARATION_FENCED'
      AND observed.expiry->>'receipt_sha256'=
       'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.expiry-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND (
       (archive.h->1 IS NULL AND observed.expiry->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256')
       OR (observed.tm @> pg_catalog.jsonb_build_object(
        'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','schema','reality-preparation-authentication-timeout-reconciliation-v1',
        'request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
        'previous_expiry_receipt_sha256',observed.expiry->>'receipt_sha256',
        'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
        'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false)
        AND observed.tm->>'receipt_sha256'=
         'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.tm-'receipt_sha256'::text)::text,'UTF8')),'hex')
        AND (
         (archive.h->2 IS NULL AND observed.tm->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256')
         OR (archive.h->3 IS NULL AND observed.final_expiry @> pg_catalog.jsonb_build_object(
          'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED','schema','reality-expired-unclaimed-diagnostic-successor-v1',
          'prior_preparation_request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
          'previous_timeout_receipt_sha256',observed.tm->>'receipt_sha256',
          'preparation_only',true,'replay_authorized',false,'execution_authorized',false,
          'historical_activation_outcome_verified',false,'production_changed',false)
          AND observed.final_expiry->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
          AND observed.final_expiry->>'receipt_sha256'=
           'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.final_expiry-'receipt_sha256'::text)::text,'UTF8')),'hex'))
        ))
      ))
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'claimed_activation_successor_preparation_history','[]'::jsonb)) old
     WHERE old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  IF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256'
   AND pg_catalog.jsonb_array_length(a.activation_dispatch->'saved_builder_triage_preparation_history')=3 THEN
   IF reality_internal.read_benchmark_unstarted_preparation_delivery_fence_v1(
      a.request_id,a.activation_dispatch->'saved_builder_triage_preparation_history',d)
      IS DISTINCT FROM marker->>'restart_reconciliation_receipt_sha256'
    OR coalesce(marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
    OR p_issued_at <= (a.activation_dispatch#>>'{saved_builder_triage_preparation_history,2,issued_at}')::bigint+120
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(a.activation_dispatch->'saved_builder_triage_preparation_history') h
              WHERE h->>'target_commit'=p_target_commit OR h->>'target_deployment'=p_target_deployment)
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  ELSIF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256'
   AND pg_catalog.jsonb_array_length(a.activation_dispatch->'saved_builder_triage_preparation_history')=2 THEN
   IF NOT EXISTS(SELECT 1 FROM (
    SELECT a.activation_dispatch#>'{saved_builder_triage_preparation_history,1}' AS old) x
    WHERE x.old#>>'{owner_fresh_preparation_binding,authority_receipt_sha256}'=marker->>'restart_reconciliation_receipt_sha256'
      AND x.old->'owner_fresh_preparation_binding'=reality_internal.read_owner_fresh_preparation_binding_v1(a.request_id,x.old,d)
      AND p_target_commit IS DISTINCT FROM x.old->>'target_commit'
      AND p_target_deployment IS DISTINCT FROM x.old->>'target_deployment'
      AND p_target_commit IS DISTINCT FROM a.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,target_commit}'
      AND p_target_deployment IS DISTINCT FROM a.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,target_deployment}')
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  ELSIF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(
   SELECT 1 FROM (SELECT a.activation_dispatch->'saved_builder_triage_preparation_history' AS h) previous
   CROSS JOIN LATERAL (SELECT previous.h->0 AS prior,previous.h->0->'return_observation' AS proof) p
   WHERE pg_catalog.jsonb_typeof(previous.h)='array' AND pg_catalog.jsonb_array_length(previous.h)=1
    AND p.proof @> pg_catalog.jsonb_build_object(
     'schema','reality-saved-builder-preparation-rejection-v1','status','EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH',
     'prior_request_id',a.request_id,'shift_id',a.shift_id,'failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
     'grant_receipt_sha256',d->>'grant_receipt_sha256','previous_network_request_id',p.prior->>'network_request_id',
     'previous_target_commit',p.prior->>'target_commit','previous_target_deployment',p.prior->>'target_deployment',
     'old_request_replay_permitted',false,'successor_packet_observed_absent',true,'release_switch_attempted',false,
     'preparation_only',true,'execution_authorized',false,'production_changed',false)
    AND p.proof->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    AND p.proof->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((p.proof-'receipt_sha256'::text)::text,'UTF8')),'hex')
    AND p_target_commit IS DISTINCT FROM p.prior->>'target_commit'
    AND p_target_deployment IS DISTINCT FROM p.prior->>'target_deployment'
  ) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key='claimed_activation_successor_preparation' THEN pg_catalog.jsonb_build_object('investigation_receipt_sha256',d->>'investigation_receipt_sha256') ELSE '{}'::jsonb END||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END
   ||CASE WHEN marker_key='successor_gap_preparation' THEN pg_catalog.jsonb_build_object(
    'continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','qualifier_receipt_sha256',d->>'qualifier_receipt_sha256')
   ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $function$
;

CREATE OR REPLACE FUNCTION reality_internal.watch_governed_wake_outbox_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE stalled reality_internal.governed_execution_wake_outbox_v1%rowtype;
        count_stalled integer:=0;
BEGIN
 -- Existing watchdog observes only expired reserved-provider worker leases.
 -- No provider mutation or new scheduled execution is introduced.
 BEGIN
  PERFORM reality_internal.reconcile_expired_provider_worker_v1(
   l.claim_id,l.claimed_at,l.lease_expires_at,l.released_at)
  FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at<=pg_catalog.clock_timestamp()
  FOR UPDATE OF l SKIP LOCKED;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'EXPIRED_PROVIDER_RESERVATION_RECONCILIATION_PENDING';
 END;
 -- The existing watchdog may requalify a durable evidence demand after
 -- expiry. It never issues a provider operation or resets a consumed event.
 BEGIN
  PERFORM reality_internal.notify_final_loop_governed_trigger_v1(d.shift_id)
  FROM (SELECT DISTINCT i.shift_id FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    AND (i.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
     OR (i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.owner_id=i.owner_id AND a.shift_id=i.shift_id AND a.state='CLAIMED_ONCE'
        AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
        AND a.runtime_scope->>'diagnostic_only'='true'
        AND a.runtime_scope->>'diagnostic_incident_id'=i.incident_id::text
        AND a.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
        AND a.provider_alias_observed_at>=a.claimed_at
        AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
        AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
         WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
    AND i.phase IN ('DETECTED','INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=i.incident_id)
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
     WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp())) d;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'RESERVED_PROVIDER_INVESTIGATION_WAKE_PENDING_DURABLE_EVIDENCE_RETAINED';
 END;
 -- Reuse the existing preparation controller for a durably observed interruption.
 BEGIN
  IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
   PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND a.runtime_scope->>'diagnostic_only'='true' AND a.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
    AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.phase='DETECTED'
      AND i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND i.source_evidence->'interrupted_operation_receipt'->>'release_claim_id'=a.claim_id::text);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'INTERRUPTION_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
 END;
 -- An eligible successor gap enters the existing signed preparation
 -- transport. The controller independently qualifies the target release.
 BEGIN
  PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id)
  FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.state='CLAIMED_ONCE' AND a.runtime_scope->>'builder_failure_triage_v1'='true'
   AND a.provider_alias_observed_at IS NOT NULL
   AND NOT (coalesce(a.activation_dispatch,'{}'::jsonb) ? 'successor_gap_preparation')
   AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
    WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.phase='DETECTED'
     AND i.investigation_attempts=0 AND i.source_evidence#>>'{maintenance_successor_gap,triage_release_claim_id}'=a.claim_id::text)
   AND reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id)->>'preparation_kind'
      ='EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION';
 EXCEPTION WHEN query_canceled OR OTHERS THEN
  RAISE WARNING 'EXACT_SUCCESSOR_PREPARATION_PENDING_DURABLE_INCIDENT_RETAINED';
 END;
 FOR stalled IN SELECT * FROM reality_internal.governed_execution_wake_outbox_v1
 WHERE wake_state IN ('WORKER_ALIVE','GOVERNANCE_READY','EXECUTING')
   AND dispatch_lease_expires_at<clock_timestamp()
 FOR UPDATE SKIP LOCKED LOOP
  UPDATE reality_internal.governed_execution_wake_outbox_v1
  SET wake_state='ESCALATED',updated_at=clock_timestamp()
  WHERE approval_id=stalled.approval_id;
  INSERT INTO reality_internal.governed_execution_wake_events_v1
   (approval_id,dispatch_fence,wake_state,detail)
  VALUES(stalled.approval_id,stalled.dispatch_fence,'ESCALATED',
   jsonb_build_object('reason','SIGNED_WORKER_STALLED_EFFECTS_UNKNOWN',
    'automatic_execution_retry',false));
  count_stalled:=count_stalled+1;
 END LOOP;
 IF EXISTS (SELECT 1 FROM reality_internal.governed_execution_wake_outbox_v1
   WHERE (wake_state IN ('WAKE_PENDING','RETRY_PENDING')
      AND next_attempt_at<=now())
    OR (wake_state IN ('DISPATCH_CLAIMED','DISPATCH_ACCEPTED')
      AND dispatch_lease_expires_at<=now())) THEN
  BEGIN
   PERFORM reality_internal.send_governed_wake_hint_v1('watchdog');
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'REALITY_WAKE_WATCHDOG_NOTIFICATION_FAILED_RETRY_PERSISTED';
  END;
  RETURN 'WAKE_HINT_REQUESTED_STALLED_'||count_stalled;
 END IF;
 IF count_stalled>0 THEN RETURN 'STALE_WORKERS_ESCALATED_'||count_stalled; END IF;
 RETURN 'NO_WAKE_DUE';
END $function$
;
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_evidence_sha256'~'^sha256:[a-f0-9]{64}~'^sha256:[a-f0-9]{64}$'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
 THEN RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'preparation_kind','EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION',
   'successor_gap_receipt_sha256',d#>>'{maintenance_successor_gap,investigation_receipt_sha256}',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   THEN RETURN NULL;END IF;
  -- Reuse the independently verified frozen review. Only a precisely
  -- qualified, consumed activation gap may seed a distinct preparation.
  -- The provider outcome and the old activation fence remain unchanged.
  SELECT count(*)::integer,min(p.request_id::text)::uuid INTO recovery_count,recovery_request_id
  FROM reality_internal.governed_worker_release_approvals_v1 p
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i
   ON i.owner_id=p.owner_id AND i.shift_id=p.shift_id
   AND i.incident_id::text=p.activation_dispatch->'recovery_qualification'->>'incident_id'
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.state='CLAIMED_ONCE' AND p.claim_id IS NOT NULL AND p.provider_alias_observed_at IS NULL
   AND p.provider_alias_observed_deployment_id IS NULL AND p.expires_at<clock_timestamp()-interval '2 minutes'
   AND p.previous_release_sha=a.release_sha AND p.previous_release_ref=a.release_ref
   AND p.runtime_scope->>'rollback_previous_deployment_id'=a.runtime_scope->>'target_deployment_id'
   AND p.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256','original_work_id',d->>'original_work_id',
    'source_ref',d->>'source_ref','continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','diagnostic_only',true,'production_changed',false)
   AND p.activation_dispatch->'recovery_qualification' @> pg_catalog.jsonb_build_object(
    'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','classification','CLAIMED_ACTIVATION_OUTCOME_UNKNOWN',
    'request_id',p.request_id,'claim_id',p.claim_id,'owner_id',p.owner_id,'shift_id',p.shift_id,
    'approval_receipt_sha256',p.approval_receipt_sha256,'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
    'continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','source_evidence_sha256',i.evidence_sha256,
    'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY','historical_claim_preserved',true,
    'provider_effect_verified',false,'provider_nonexecution_verified',false,'new_activation_authorized',false,
    'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false)
   AND p.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((p.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND i.source_evidence=((p.activation_dispatch->'claimed_activation_gap_observation')-'receipt_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v WHERE v.release_claim_id=p.claim_id);
  IF recovery_count=1 THEN
   SELECT p.request_id,p.release_sha,p.runtime_scope->>'target_deployment_id' AS deployment,
    p.activation_dispatch->'recovery_qualification'->>'receipt_sha256' AS receipt
    INTO recovered FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.request_id=recovery_request_id;
   IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.request_id<>recovered.request_id AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
    'claimed_activation_recovery_receipt_sha256',recovered.receipt,'interrupted_activation_request_id',recovered.request_id,
    'interrupted_activation_commit',recovered.release_sha,'interrupted_activation_deployment',recovered.deployment);
  END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $function$
;

CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text; expired_successor record; expiry_receipt jsonb; claimed_preauth_followup boolean:=false; prior_expiry_binding text; prior_timeout jsonb; after_timeout_expiry boolean:=false;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE WHEN d->>'claimed_activation_recovery_receipt_sha256' IS NOT NULL THEN 'claimed_activation_successor_preparation' ELSE CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION' THEN 'successor_gap_preparation' ELSE 'review_preparation' END END;
 evidence_key:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'claimed_activation_recovery_receipt_sha256' WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'successor_gap_preparation' THEN 'successor_gap_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'reality:benchmark-claimed-activation-successor-preparation:v1' WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' WHEN 'saved_builder_triage_preparation' THEN 'reality:benchmark-saved-builder-triage-preparation:v1' WHEN 'successor_gap_preparation' THEN 'reality:benchmark-successor-gap-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 -- A previously sent successor-gap preparation is never replayed.
 IF marker_key='successor_gap_preparation' AND marker IS NOT NULL THEN RETURN NULL;END IF;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 -- Resolve an expired owner-approved preparation before evaluating any fresh send.
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL
  AND pg_catalog.jsonb_typeof(history)='array' AND pg_catalog.jsonb_array_length(history)=2
  AND NOT (marker ? 'authenticated_at') THEN
  IF marker ? 'return_observation' THEN
   -- An expired delivery that never authenticated did not create a preparation.
   -- One new signed delivery may carry the same scoped consent; no new grant.
   restart_binding:=reality_internal.read_benchmark_unstarted_preparation_delivery_fence_v1(
    a.request_id,history||pg_catalog.jsonb_build_array(marker),d);
   IF restart_binding IS NULL THEN RETURN NULL;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   marker:=NULL;
  ELSE
   returned:=reality_internal.read_owner_preparation_transport_timeout_v1(a.request_id,marker,history,d);
   IF returned IS NOT NULL THEN
    UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=pg_catalog.jsonb_set(activation_dispatch,ARRAY[marker_key],marker||pg_catalog.jsonb_build_object('return_observation',returned))
    WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   RETURN NULL;
  END IF;
 END IF;
 -- No second preparation delivery on an unresolved saved failure, even if
 -- the latest provider response is missing or the old signature expired.
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL AND pg_catalog.jsonb_array_length(history)=1 THEN
  restart_receipt:=reality_internal.read_owner_fresh_preparation_binding_v1(a.request_id,marker,d);
  IF restart_receipt IS NULL OR marker->>'authenticated_at' IS NULL
   OR marker->>'issued_at'!~'^[0-9]{1,18}$' OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id::text=marker->>'network_request_id')
  THEN RETURN NULL;END IF;
  restart_binding:=restart_receipt->>'authority_receipt_sha256';
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('owner_fresh_preparation_binding',restart_receipt));
  marker:=NULL;
 END IF;
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL THEN
  -- Reuse the older controller's exact pre-switch rejection pattern. Only
  -- one fresh preparation is possible, after the old signed request expires.
  IF pg_catalog.jsonb_typeof(history) IS DISTINCT FROM 'array' OR pg_catalog.jsonb_array_length(history)<>0
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
    'state','QUEUED','preparation_kind','SIGNED_BUILDER_FAILURE_TRIAGE',
    'builder_failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
    'diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256',
    'grant_receipt_sha256',d->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false),false)
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR coalesce(marker->>'issued_at','')!~'^[0-9]{1,18}$'
   OR marker->>'queued_at' IS NULL OR marker->>'authenticated_at' IS NULL
   OR coalesce(marker->>'target_commit','')!~'^[a-f0-9]{40}$'
   OR coalesce(marker->>'target_deployment','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR EXISTS(SELECT 1 FROM net.http_request_queue p WHERE p.id=(marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 q
    WHERE q.owner_id=a.owner_id AND q.shift_id=a.shift_id AND q.scheduled_alias=a.scheduled_alias
     AND q.request_id<>a.request_id AND q.prepared_at>=(marker->>'queued_at')::timestamptz
     AND q.runtime_scope->>'original_work_id'=d->>'original_work_id'
     AND q.runtime_scope->>'source_ref'=d->>'source_ref')
  THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response p WHERE p.id=(marker->>'network_request_id')::bigint
   AND p.status_code=409 AND p.timed_out IS FALSE AND p.error_msg IS NULL
   AND p.created>=(marker->>'queued_at')::timestamptz AND p.created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND OR NOT (hret.content IS JSON) THEN RETURN NULL; END IF;
  b:=hret.content::jsonb;
  IF NOT coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","qualification_status":"EXISTING_GOVERNED_BROKER_READBACK_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
  returned:=pg_catalog.jsonb_build_object('schema','reality-saved-builder-preparation-rejection-v1',
   'status','EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH',
   'prior_request_id',a.request_id,'shift_id',a.shift_id,'failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
   'previous_network_request_id',marker->>'network_request_id','previous_target_commit',marker->>'target_commit',
   'previous_target_deployment',marker->>'target_deployment','grant_receipt_sha256',d->>'grant_receipt_sha256',
   'controller_response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
   'observed_at',hret.created,'preparation_only',true,'old_request_replay_permitted',false,
   'successor_packet_observed_absent',true,'release_switch_attempted',false,'execution_authorized',false,'production_changed',false);
  restart_binding:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex');
  history:=pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned||
   pg_catalog.jsonb_build_object('receipt_sha256',restart_binding)));
  marker:=NULL;
 END IF;
 IF marker_key='claimed_activation_successor_preparation' AND marker IS NOT NULL
  AND NOT (marker ? 'authenticated_at') THEN
  -- A replacement that failed before authentication is not another expired
  -- prepared packet. Reuse the existing exact timeout recovery only once,
  -- and only when it extends the already verified expiry observation.
  expiry_receipt:=history->0->'return_observation';
  prior_expiry_binding:=marker->>'restart_reconciliation_receipt_sha256';
  IF history IS NULL OR pg_catalog.jsonb_typeof(history)<>'array' THEN RETURN NULL;END IF;
  IF pg_catalog.jsonb_array_length(history)<>1
   OR prior_expiry_binding IS NULL
   OR NOT coalesce(expiry_receipt @> pg_catalog.jsonb_build_object(
    'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED','schema','reality-expired-unclaimed-diagnostic-successor-v1',
    'prior_preparation_request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
    'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'historical_activation_outcome_verified',false,'production_changed',false),false)
   OR expiry_receipt->>'receipt_sha256' IS DISTINCT FROM prior_expiry_binding
   OR prior_expiry_binding IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((expiry_receipt-'receipt_sha256'::text)::text,'UTF8')),'hex')
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
    'state','QUEUED','preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false,
    'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
    'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
    'grant_receipt_sha256',d->>'grant_receipt_sha256'),false)
   OR marker->>'queued_at' IS NULL
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
  THEN RETURN NULL;END IF;
  IF EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(marker->>'network_request_id')::bigint)
  THEN RETURN NULL;END IF;
  claimed_preauth_followup:=true;
 END IF;
 IF marker_key='claimed_activation_successor_preparation' AND marker IS NOT NULL AND NOT claimed_preauth_followup THEN
  -- Allow at most one more renewal after the verified timeout recovery
  -- has actually prepared a packet, and then that exact packet expires
  -- untouched. Never erase prior receipts or reopen the old activation.
  IF pg_catalog.jsonb_typeof(history)='array' AND pg_catalog.jsonb_array_length(history)=2 THEN
   expiry_receipt:=history->0->'return_observation';
   prior_timeout:=history->1->'return_observation';
   after_timeout_expiry:=coalesce(
    expiry_receipt->>'status'='EXPIRED_UNCLAIMED_PREPARATION_FENCED'
    AND expiry_receipt->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((expiry_receipt-'receipt_sha256'::text)::text,'UTF8')),'hex')
    AND prior_timeout @> pg_catalog.jsonb_build_object(
     'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','schema','reality-preparation-authentication-timeout-reconciliation-v1',
     'request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
     'previous_expiry_receipt_sha256',expiry_receipt->>'receipt_sha256',
     'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
     'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false)
    AND prior_timeout->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    AND prior_timeout->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((prior_timeout-'receipt_sha256'::text)::text,'UTF8')),'hex'),false);
  END IF;
  -- The earlier preparation *did* return a packet. Retire only that
  -- exact, elapsed, unclaimed packet and archive its one-use transport.
  -- This cannot resolve the earlier ambiguous activation or replay it.
  IF marker->>'state' IS DISTINCT FROM 'QUEUED'
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
     'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false,
     'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
     evidence_key,d->>evidence_key,'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
     'grant_receipt_sha256',d->>'grant_receipt_sha256'),false)
   OR coalesce(marker->>'target_commit','')!~'^[a-f0-9]{40}$'
   OR coalesce(marker->>'target_deployment','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(marker->>'issued_at','')!~'^[0-9]{1,18}$'
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>'authenticated_at' IS NULL OR marker->>'queued_at' IS NULL
   OR (marker->>'authenticated_at')::timestamptz<(marker->>'queued_at')::timestamptz
   OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR (history IS DISTINCT FROM '[]'::jsonb AND NOT after_timeout_expiry)
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(marker->>'network_request_id')::bigint)
  THEN RETURN NULL;END IF;
  SELECT p.* INTO expired_successor FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.previous_release_sha=a.release_sha AND p.previous_release_ref=a.release_ref
   AND p.release_ref=a.release_ref AND p.release_sha=marker->>'target_commit'
   AND p.runtime_scope->>'target_deployment_id'=marker->>'target_deployment'
   AND p.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,
    'diagnostic_test_preparation_v1',true,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
    'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
    'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
    'production_changed',false)
   AND p.prepared_at>=(marker->>'authenticated_at')::timestamptz
   AND p.state='PREPARED' AND p.expires_at<=stamp
   AND p.claim_id IS NULL AND p.claimed_at IS NULL AND p.approval_receipt_sha256 IS NULL
   AND p.activation_dispatch IS NULL AND p.provider_alias_observed_at IS NULL AND p.provider_alias_observed_deployment_id IS NULL
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v
    WHERE v.owner_id=p.owner_id AND v.shift_id=p.shift_id AND v.running_release_sha=p.release_sha)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
    WHERE other.owner_id=p.owner_id AND other.shift_id=p.shift_id AND other.scheduled_alias=p.scheduled_alias
     AND other.request_id<>p.request_id AND other.request_id<>a.request_id
     AND other.request_id::text<>d->>'interrupted_activation_request_id'
     AND other.runtime_scope->>'original_work_id'=d->>'original_work_id'
     AND other.runtime_scope->>'source_ref'=d->>'source_ref'
     AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256'
     AND other.state<>'EXPIRED_UNAPPROVED')
  FOR UPDATE OF p SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  expiry_receipt:=pg_catalog.jsonb_build_object(
   'schema','reality-expired-unclaimed-diagnostic-successor-v1',
   'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED',
   'prior_preparation_request_id',a.request_id,'expired_successor_request_id',expired_successor.request_id,
   'expired_successor_fingerprint',expired_successor.proposal_fingerprint,
   'previous_target_commit',expired_successor.release_sha,'previous_target_deployment',marker->>'target_deployment',
   'expired_at',expired_successor.expires_at,'observed_at',stamp,
   'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
   'preparation_only',true,'replay_authorized',false,'execution_authorized',false,
   'historical_activation_outcome_verified',false,'production_changed',false);
  IF after_timeout_expiry THEN
   expiry_receipt:=expiry_receipt||pg_catalog.jsonb_build_object('previous_timeout_receipt_sha256',prior_timeout->>'receipt_sha256');
  END IF;
  expiry_receipt:=expiry_receipt||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(expiry_receipt::text,'UTF8')),'hex'));
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET state='EXPIRED_UNAPPROVED'
   WHERE request_id=expired_successor.request_id AND state='PREPARED';
  IF NOT FOUND THEN RETURN NULL;END IF;
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',expiry_receipt));
  restart_binding:=expiry_receipt->>'receipt_sha256';
  marker:=NULL;
 END IF;
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' AND NOT claimed_preauth_followup THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF claimed_preauth_followup AND NOT preauth_timeout THEN RETURN NULL;END IF;
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   IF claimed_preauth_followup THEN
    returned:=returned||pg_catalog.jsonb_build_object(
     'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','previous_expiry_receipt_sha256',prior_expiry_binding,
     'interrupted_activation_request_id',d->>'interrupted_activation_request_id');
   END IF;
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
   IF claimed_preauth_followup THEN restart_binding:=returned->>'receipt_sha256';END IF;
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF marker_key='claimed_activation_successor_preparation' THEN marker:=marker||pg_catalog.jsonb_build_object('interrupted_activation_request_id',d->>'interrupted_activation_request_id','investigation_receipt_sha256',d->>'investigation_receipt_sha256','preparation_only',true,'replay_authorized',false);END IF;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $function$
;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid, p_proposal_fingerprint text, p_intent text, p_issued_at bigint, p_signature text, p_target_commit text, p_target_deployment text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR', 'OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;


 IF p_intent='OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
   AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","diagnostic_only":true,"production_changed":false}'::jsonb
  FOR UPDATE;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'timeout_effect_observation';
  d:=a.activation_dispatch->'recovery_qualification';
  IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
   OR marker->>'qualification_sha256' IS DISTINCT FROM d->>'receipt_sha256'
   OR coalesce(d->>'receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(pg_catalog.concat_ws('|','reality:benchmark-activation-timeout-observation:v1',
    a.request_id::text,a.proposal_fingerprint,a.release_ref,marker->>'host',d->>'receipt_sha256',p_issued_at::text),p_signature)
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('timeout_effect_observation',marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp())) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,
   'proposal_fingerprint',a.proposal_fingerprint,'owner_id',a.owner_id,'shift_id',a.shift_id,'intent',p_intent,
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,
   'scheduled_alias',a.scheduled_alias,'recovery_qualification_sha256',d->>'receipt_sha256',
   'read_only',true,'execution_authorized',false,'production_changed',false);
 END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE WHEN d->>'claimed_activation_recovery_receipt_sha256' IS NOT NULL THEN 'claimed_activation_successor_preparation' ELSE CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION' THEN 'successor_gap_preparation' ELSE 'review_preparation' END END;
 evidence_key:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'claimed_activation_recovery_receipt_sha256' WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'successor_gap_preparation' THEN 'successor_gap_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'reality:benchmark-claimed-activation-successor-preparation:v1' WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' WHEN 'saved_builder_triage_preparation' THEN 'reality:benchmark-saved-builder-triage-preparation:v1' WHEN 'successor_gap_preparation' THEN 'reality:benchmark-successor-gap-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='claimed_activation_successor_preparation' AND (marker->>'interrupted_activation_request_id' IS DISTINCT FROM d->>'interrupted_activation_request_id' OR marker->>'investigation_receipt_sha256' IS DISTINCT FROM d->>'investigation_receipt_sha256' OR p_target_commit=d->>'interrupted_activation_commit' OR p_target_deployment=d->>'interrupted_activation_deployment' OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior WHERE prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='claimed_activation_successor_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND (
    NOT EXISTS(
     SELECT 1
     FROM (SELECT a.activation_dispatch->'claimed_activation_successor_preparation_history' AS h) archive
     CROSS JOIN LATERAL (SELECT archive.h->0->'return_observation' AS expiry, archive.h->1->'return_observation' AS tm, archive.h->2->'return_observation' AS final_expiry) observed
     WHERE observed.expiry->>'status'='EXPIRED_UNCLAIMED_PREPARATION_FENCED'
      AND observed.expiry->>'receipt_sha256'=
       'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.expiry-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND (
       (archive.h->1 IS NULL AND observed.expiry->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256')
       OR (observed.tm @> pg_catalog.jsonb_build_object(
        'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','schema','reality-preparation-authentication-timeout-reconciliation-v1',
        'request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
        'previous_expiry_receipt_sha256',observed.expiry->>'receipt_sha256',
        'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
        'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false)
        AND observed.tm->>'receipt_sha256'=
         'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.tm-'receipt_sha256'::text)::text,'UTF8')),'hex')
        AND (
         (archive.h->2 IS NULL AND observed.tm->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256')
         OR (archive.h->3 IS NULL AND observed.final_expiry @> pg_catalog.jsonb_build_object(
          'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED','schema','reality-expired-unclaimed-diagnostic-successor-v1',
          'prior_preparation_request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
          'previous_timeout_receipt_sha256',observed.tm->>'receipt_sha256',
          'preparation_only',true,'replay_authorized',false,'execution_authorized',false,
          'historical_activation_outcome_verified',false,'production_changed',false)
          AND observed.final_expiry->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
          AND observed.final_expiry->>'receipt_sha256'=
           'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.final_expiry-'receipt_sha256'::text)::text,'UTF8')),'hex'))
        ))
      ))
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'claimed_activation_successor_preparation_history','[]'::jsonb)) old
     WHERE old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  IF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256'
   AND pg_catalog.jsonb_array_length(a.activation_dispatch->'saved_builder_triage_preparation_history')=3 THEN
   IF reality_internal.read_benchmark_unstarted_preparation_delivery_fence_v1(
      a.request_id,a.activation_dispatch->'saved_builder_triage_preparation_history',d)
      IS DISTINCT FROM marker->>'restart_reconciliation_receipt_sha256'
    OR coalesce(marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
    OR p_issued_at <= (a.activation_dispatch#>>'{saved_builder_triage_preparation_history,2,issued_at}')::bigint+120
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(a.activation_dispatch->'saved_builder_triage_preparation_history') h
              WHERE h->>'target_commit'=p_target_commit OR h->>'target_deployment'=p_target_deployment)
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  ELSIF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256'
   AND pg_catalog.jsonb_array_length(a.activation_dispatch->'saved_builder_triage_preparation_history')=2 THEN
   IF NOT EXISTS(SELECT 1 FROM (
    SELECT a.activation_dispatch#>'{saved_builder_triage_preparation_history,1}' AS old) x
    WHERE x.old#>>'{owner_fresh_preparation_binding,authority_receipt_sha256}'=marker->>'restart_reconciliation_receipt_sha256'
      AND x.old->'owner_fresh_preparation_binding'=reality_internal.read_owner_fresh_preparation_binding_v1(a.request_id,x.old,d)
      AND p_target_commit IS DISTINCT FROM x.old->>'target_commit'
      AND p_target_deployment IS DISTINCT FROM x.old->>'target_deployment'
      AND p_target_commit IS DISTINCT FROM a.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,target_commit}'
      AND p_target_deployment IS DISTINCT FROM a.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,target_deployment}')
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  ELSIF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(
   SELECT 1 FROM (SELECT a.activation_dispatch->'saved_builder_triage_preparation_history' AS h) previous
   CROSS JOIN LATERAL (SELECT previous.h->0 AS prior,previous.h->0->'return_observation' AS proof) p
   WHERE pg_catalog.jsonb_typeof(previous.h)='array' AND pg_catalog.jsonb_array_length(previous.h)=1
    AND p.proof @> pg_catalog.jsonb_build_object(
     'schema','reality-saved-builder-preparation-rejection-v1','status','EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH',
     'prior_request_id',a.request_id,'shift_id',a.shift_id,'failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
     'grant_receipt_sha256',d->>'grant_receipt_sha256','previous_network_request_id',p.prior->>'network_request_id',
     'previous_target_commit',p.prior->>'target_commit','previous_target_deployment',p.prior->>'target_deployment',
     'old_request_replay_permitted',false,'successor_packet_observed_absent',true,'release_switch_attempted',false,
     'preparation_only',true,'execution_authorized',false,'production_changed',false)
    AND p.proof->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    AND p.proof->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((p.proof-'receipt_sha256'::text)::text,'UTF8')),'hex')
    AND p_target_commit IS DISTINCT FROM p.prior->>'target_commit'
    AND p_target_deployment IS DISTINCT FROM p.prior->>'target_deployment'
  ) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key='claimed_activation_successor_preparation' THEN pg_catalog.jsonb_build_object('investigation_receipt_sha256',d->>'investigation_receipt_sha256') ELSE '{}'::jsonb END||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END
   ||CASE WHEN marker_key='successor_gap_preparation' THEN pg_catalog.jsonb_build_object(
    'continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','qualifier_receipt_sha256',d->>'qualifier_receipt_sha256')
   ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $function$
;

CREATE OR REPLACE FUNCTION reality_internal.watch_governed_wake_outbox_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE stalled reality_internal.governed_execution_wake_outbox_v1%rowtype;
        count_stalled integer:=0;
BEGIN
 -- Existing watchdog observes only expired reserved-provider worker leases.
 -- No provider mutation or new scheduled execution is introduced.
 BEGIN
  PERFORM reality_internal.reconcile_expired_provider_worker_v1(
   l.claim_id,l.claimed_at,l.lease_expires_at,l.released_at)
  FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at<=pg_catalog.clock_timestamp()
  FOR UPDATE OF l SKIP LOCKED;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'EXPIRED_PROVIDER_RESERVATION_RECONCILIATION_PENDING';
 END;
 -- The existing watchdog may requalify a durable evidence demand after
 -- expiry. It never issues a provider operation or resets a consumed event.
 BEGIN
  PERFORM reality_internal.notify_final_loop_governed_trigger_v1(d.shift_id)
  FROM (SELECT DISTINCT i.shift_id FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    AND (i.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
     OR (i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.owner_id=i.owner_id AND a.shift_id=i.shift_id AND a.state='CLAIMED_ONCE'
        AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
        AND a.runtime_scope->>'diagnostic_only'='true'
        AND a.runtime_scope->>'diagnostic_incident_id'=i.incident_id::text
        AND a.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
        AND a.provider_alias_observed_at>=a.claimed_at
        AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
        AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
         WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
    AND i.phase IN ('DETECTED','INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=i.incident_id)
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
     WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp())) d;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'RESERVED_PROVIDER_INVESTIGATION_WAKE_PENDING_DURABLE_EVIDENCE_RETAINED';
 END;
 -- Reuse the existing preparation controller for a durably observed interruption.
 BEGIN
  IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
   PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND a.runtime_scope->>'diagnostic_only'='true' AND a.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
    AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.phase='DETECTED'
      AND i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND i.source_evidence->'interrupted_operation_receipt'->>'release_claim_id'=a.claim_id::text);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'INTERRUPTION_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
 END;
 -- An eligible successor gap enters the existing signed preparation
 -- transport. The controller independently qualifies the target release.
 BEGIN
  PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id)
  FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.state='CLAIMED_ONCE' AND a.runtime_scope->>'builder_failure_triage_v1'='true'
   AND a.provider_alias_observed_at IS NOT NULL
   AND NOT (coalesce(a.activation_dispatch,'{}'::jsonb) ? 'successor_gap_preparation')
   AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
    WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.phase='DETECTED'
     AND i.investigation_attempts=0 AND i.source_evidence#>>'{maintenance_successor_gap,triage_release_claim_id}'=a.claim_id::text)
   AND reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id)->>'preparation_kind'
      ='EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION';
 EXCEPTION WHEN query_canceled OR OTHERS THEN
  RAISE WARNING 'EXACT_SUCCESSOR_PREPARATION_PENDING_DURABLE_INCIDENT_RETAINED';
 END;
 FOR stalled IN SELECT * FROM reality_internal.governed_execution_wake_outbox_v1
 WHERE wake_state IN ('WORKER_ALIVE','GOVERNANCE_READY','EXECUTING')
   AND dispatch_lease_expires_at<clock_timestamp()
 FOR UPDATE SKIP LOCKED LOOP
  UPDATE reality_internal.governed_execution_wake_outbox_v1
  SET wake_state='ESCALATED',updated_at=clock_timestamp()
  WHERE approval_id=stalled.approval_id;
  INSERT INTO reality_internal.governed_execution_wake_events_v1
   (approval_id,dispatch_fence,wake_state,detail)
  VALUES(stalled.approval_id,stalled.dispatch_fence,'ESCALATED',
   jsonb_build_object('reason','SIGNED_WORKER_STALLED_EFFECTS_UNKNOWN',
    'automatic_execution_retry',false));
  count_stalled:=count_stalled+1;
 END LOOP;
 IF EXISTS (SELECT 1 FROM reality_internal.governed_execution_wake_outbox_v1
   WHERE (wake_state IN ('WAKE_PENDING','RETRY_PENDING')
      AND next_attempt_at<=now())
    OR (wake_state IN ('DISPATCH_CLAIMED','DISPATCH_ACCEPTED')
      AND dispatch_lease_expires_at<=now())) THEN
  BEGIN
   PERFORM reality_internal.send_governed_wake_hint_v1('watchdog');
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'REALITY_WAKE_WATCHDOG_NOTIFICATION_FAILED_RETRY_PERSISTED';
  END;
  RETURN 'WAKE_HINT_REQUESTED_STALLED_'||count_stalled;
 END IF;
 IF count_stalled>0 THEN RETURN 'STALE_WORKERS_ESCALATED_'||count_stalled; END IF;
 RETURN 'NO_WAKE_DUE';
END $function$
;
 AND d->>'qualifier_receipt_sha256'~'^sha256:[a-f0-9]{64}~'^sha256:[a-f0-9]{64}$'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
 THEN RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'preparation_kind','EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION',
   'successor_gap_receipt_sha256',d#>>'{maintenance_successor_gap,investigation_receipt_sha256}',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   THEN RETURN NULL;END IF;
  -- Reuse the independently verified frozen review. Only a precisely
  -- qualified, consumed activation gap may seed a distinct preparation.
  -- The provider outcome and the old activation fence remain unchanged.
  SELECT count(*)::integer,min(p.request_id::text)::uuid INTO recovery_count,recovery_request_id
  FROM reality_internal.governed_worker_release_approvals_v1 p
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i
   ON i.owner_id=p.owner_id AND i.shift_id=p.shift_id
   AND i.incident_id::text=p.activation_dispatch->'recovery_qualification'->>'incident_id'
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.state='CLAIMED_ONCE' AND p.claim_id IS NOT NULL AND p.provider_alias_observed_at IS NULL
   AND p.provider_alias_observed_deployment_id IS NULL AND p.expires_at<clock_timestamp()-interval '2 minutes'
   AND p.previous_release_sha=a.release_sha AND p.previous_release_ref=a.release_ref
   AND p.runtime_scope->>'rollback_previous_deployment_id'=a.runtime_scope->>'target_deployment_id'
   AND p.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256','original_work_id',d->>'original_work_id',
    'source_ref',d->>'source_ref','continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','diagnostic_only',true,'production_changed',false)
   AND p.activation_dispatch->'recovery_qualification' @> pg_catalog.jsonb_build_object(
    'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','classification','CLAIMED_ACTIVATION_OUTCOME_UNKNOWN',
    'request_id',p.request_id,'claim_id',p.claim_id,'owner_id',p.owner_id,'shift_id',p.shift_id,
    'approval_receipt_sha256',p.approval_receipt_sha256,'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
    'continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','source_evidence_sha256',i.evidence_sha256,
    'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY','historical_claim_preserved',true,
    'provider_effect_verified',false,'provider_nonexecution_verified',false,'new_activation_authorized',false,
    'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false)
   AND p.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((p.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND i.source_evidence=((p.activation_dispatch->'claimed_activation_gap_observation')-'receipt_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v WHERE v.release_claim_id=p.claim_id);
  IF recovery_count=1 THEN
   SELECT p.request_id,p.release_sha,p.runtime_scope->>'target_deployment_id' AS deployment,
    p.activation_dispatch->'recovery_qualification'->>'receipt_sha256' AS receipt
    INTO recovered FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.request_id=recovery_request_id;
   IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.request_id<>recovered.request_id AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
    'claimed_activation_recovery_receipt_sha256',recovered.receipt,'interrupted_activation_request_id',recovered.request_id,
    'interrupted_activation_commit',recovered.release_sha,'interrupted_activation_deployment',recovered.deployment);
  END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $function$
;

CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text; expired_successor record; expiry_receipt jsonb; claimed_preauth_followup boolean:=false; prior_expiry_binding text; prior_timeout jsonb; after_timeout_expiry boolean:=false;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE WHEN d->>'claimed_activation_recovery_receipt_sha256' IS NOT NULL THEN 'claimed_activation_successor_preparation' ELSE CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION' THEN 'successor_gap_preparation' ELSE 'review_preparation' END END;
 evidence_key:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'claimed_activation_recovery_receipt_sha256' WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'successor_gap_preparation' THEN 'successor_gap_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'reality:benchmark-claimed-activation-successor-preparation:v1' WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' WHEN 'saved_builder_triage_preparation' THEN 'reality:benchmark-saved-builder-triage-preparation:v1' WHEN 'successor_gap_preparation' THEN 'reality:benchmark-successor-gap-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 -- A previously sent successor-gap preparation is never replayed.
 IF marker_key='successor_gap_preparation' AND marker IS NOT NULL THEN RETURN NULL;END IF;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 -- Resolve an expired owner-approved preparation before evaluating any fresh send.
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL
  AND pg_catalog.jsonb_typeof(history)='array' AND pg_catalog.jsonb_array_length(history)=2
  AND NOT (marker ? 'authenticated_at') THEN
  IF marker ? 'return_observation' THEN
   -- An expired delivery that never authenticated did not create a preparation.
   -- One new signed delivery may carry the same scoped consent; no new grant.
   restart_binding:=reality_internal.read_benchmark_unstarted_preparation_delivery_fence_v1(
    a.request_id,history||pg_catalog.jsonb_build_array(marker),d);
   IF restart_binding IS NULL THEN RETURN NULL;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   marker:=NULL;
  ELSE
   returned:=reality_internal.read_owner_preparation_transport_timeout_v1(a.request_id,marker,history,d);
   IF returned IS NOT NULL THEN
    UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=pg_catalog.jsonb_set(activation_dispatch,ARRAY[marker_key],marker||pg_catalog.jsonb_build_object('return_observation',returned))
    WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   RETURN NULL;
  END IF;
 END IF;
 -- No second preparation delivery on an unresolved saved failure, even if
 -- the latest provider response is missing or the old signature expired.
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL AND pg_catalog.jsonb_array_length(history)=1 THEN
  restart_receipt:=reality_internal.read_owner_fresh_preparation_binding_v1(a.request_id,marker,d);
  IF restart_receipt IS NULL OR marker->>'authenticated_at' IS NULL
   OR marker->>'issued_at'!~'^[0-9]{1,18}$' OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id::text=marker->>'network_request_id')
  THEN RETURN NULL;END IF;
  restart_binding:=restart_receipt->>'authority_receipt_sha256';
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('owner_fresh_preparation_binding',restart_receipt));
  marker:=NULL;
 END IF;
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL THEN
  -- Reuse the older controller's exact pre-switch rejection pattern. Only
  -- one fresh preparation is possible, after the old signed request expires.
  IF pg_catalog.jsonb_typeof(history) IS DISTINCT FROM 'array' OR pg_catalog.jsonb_array_length(history)<>0
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
    'state','QUEUED','preparation_kind','SIGNED_BUILDER_FAILURE_TRIAGE',
    'builder_failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
    'diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256',
    'grant_receipt_sha256',d->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false),false)
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR coalesce(marker->>'issued_at','')!~'^[0-9]{1,18}$'
   OR marker->>'queued_at' IS NULL OR marker->>'authenticated_at' IS NULL
   OR coalesce(marker->>'target_commit','')!~'^[a-f0-9]{40}$'
   OR coalesce(marker->>'target_deployment','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR EXISTS(SELECT 1 FROM net.http_request_queue p WHERE p.id=(marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 q
    WHERE q.owner_id=a.owner_id AND q.shift_id=a.shift_id AND q.scheduled_alias=a.scheduled_alias
     AND q.request_id<>a.request_id AND q.prepared_at>=(marker->>'queued_at')::timestamptz
     AND q.runtime_scope->>'original_work_id'=d->>'original_work_id'
     AND q.runtime_scope->>'source_ref'=d->>'source_ref')
  THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response p WHERE p.id=(marker->>'network_request_id')::bigint
   AND p.status_code=409 AND p.timed_out IS FALSE AND p.error_msg IS NULL
   AND p.created>=(marker->>'queued_at')::timestamptz AND p.created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND OR NOT (hret.content IS JSON) THEN RETURN NULL; END IF;
  b:=hret.content::jsonb;
  IF NOT coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","qualification_status":"EXISTING_GOVERNED_BROKER_READBACK_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
  returned:=pg_catalog.jsonb_build_object('schema','reality-saved-builder-preparation-rejection-v1',
   'status','EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH',
   'prior_request_id',a.request_id,'shift_id',a.shift_id,'failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
   'previous_network_request_id',marker->>'network_request_id','previous_target_commit',marker->>'target_commit',
   'previous_target_deployment',marker->>'target_deployment','grant_receipt_sha256',d->>'grant_receipt_sha256',
   'controller_response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
   'observed_at',hret.created,'preparation_only',true,'old_request_replay_permitted',false,
   'successor_packet_observed_absent',true,'release_switch_attempted',false,'execution_authorized',false,'production_changed',false);
  restart_binding:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex');
  history:=pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned||
   pg_catalog.jsonb_build_object('receipt_sha256',restart_binding)));
  marker:=NULL;
 END IF;
 IF marker_key='claimed_activation_successor_preparation' AND marker IS NOT NULL
  AND NOT (marker ? 'authenticated_at') THEN
  -- A replacement that failed before authentication is not another expired
  -- prepared packet. Reuse the existing exact timeout recovery only once,
  -- and only when it extends the already verified expiry observation.
  expiry_receipt:=history->0->'return_observation';
  prior_expiry_binding:=marker->>'restart_reconciliation_receipt_sha256';
  IF history IS NULL OR pg_catalog.jsonb_typeof(history)<>'array' THEN RETURN NULL;END IF;
  IF pg_catalog.jsonb_array_length(history)<>1
   OR prior_expiry_binding IS NULL
   OR NOT coalesce(expiry_receipt @> pg_catalog.jsonb_build_object(
    'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED','schema','reality-expired-unclaimed-diagnostic-successor-v1',
    'prior_preparation_request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
    'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'historical_activation_outcome_verified',false,'production_changed',false),false)
   OR expiry_receipt->>'receipt_sha256' IS DISTINCT FROM prior_expiry_binding
   OR prior_expiry_binding IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((expiry_receipt-'receipt_sha256'::text)::text,'UTF8')),'hex')
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
    'state','QUEUED','preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false,
    'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
    'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
    'grant_receipt_sha256',d->>'grant_receipt_sha256'),false)
   OR marker->>'queued_at' IS NULL
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
  THEN RETURN NULL;END IF;
  IF EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(marker->>'network_request_id')::bigint)
  THEN RETURN NULL;END IF;
  claimed_preauth_followup:=true;
 END IF;
 IF marker_key='claimed_activation_successor_preparation' AND marker IS NOT NULL AND NOT claimed_preauth_followup THEN
  -- Allow at most one more renewal after the verified timeout recovery
  -- has actually prepared a packet, and then that exact packet expires
  -- untouched. Never erase prior receipts or reopen the old activation.
  IF pg_catalog.jsonb_typeof(history)='array' AND pg_catalog.jsonb_array_length(history)=2 THEN
   expiry_receipt:=history->0->'return_observation';
   prior_timeout:=history->1->'return_observation';
   after_timeout_expiry:=coalesce(
    expiry_receipt->>'status'='EXPIRED_UNCLAIMED_PREPARATION_FENCED'
    AND expiry_receipt->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((expiry_receipt-'receipt_sha256'::text)::text,'UTF8')),'hex')
    AND prior_timeout @> pg_catalog.jsonb_build_object(
     'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','schema','reality-preparation-authentication-timeout-reconciliation-v1',
     'request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
     'previous_expiry_receipt_sha256',expiry_receipt->>'receipt_sha256',
     'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
     'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false)
    AND prior_timeout->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    AND prior_timeout->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((prior_timeout-'receipt_sha256'::text)::text,'UTF8')),'hex'),false);
  END IF;
  -- The earlier preparation *did* return a packet. Retire only that
  -- exact, elapsed, unclaimed packet and archive its one-use transport.
  -- This cannot resolve the earlier ambiguous activation or replay it.
  IF marker->>'state' IS DISTINCT FROM 'QUEUED'
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
     'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false,
     'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
     evidence_key,d->>evidence_key,'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
     'grant_receipt_sha256',d->>'grant_receipt_sha256'),false)
   OR coalesce(marker->>'target_commit','')!~'^[a-f0-9]{40}$'
   OR coalesce(marker->>'target_deployment','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(marker->>'issued_at','')!~'^[0-9]{1,18}$'
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>'authenticated_at' IS NULL OR marker->>'queued_at' IS NULL
   OR (marker->>'authenticated_at')::timestamptz<(marker->>'queued_at')::timestamptz
   OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR (history IS DISTINCT FROM '[]'::jsonb AND NOT after_timeout_expiry)
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(marker->>'network_request_id')::bigint)
  THEN RETURN NULL;END IF;
  SELECT p.* INTO expired_successor FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.previous_release_sha=a.release_sha AND p.previous_release_ref=a.release_ref
   AND p.release_ref=a.release_ref AND p.release_sha=marker->>'target_commit'
   AND p.runtime_scope->>'target_deployment_id'=marker->>'target_deployment'
   AND p.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,
    'diagnostic_test_preparation_v1',true,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
    'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
    'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
    'production_changed',false)
   AND p.prepared_at>=(marker->>'authenticated_at')::timestamptz
   AND p.state='PREPARED' AND p.expires_at<=stamp
   AND p.claim_id IS NULL AND p.claimed_at IS NULL AND p.approval_receipt_sha256 IS NULL
   AND p.activation_dispatch IS NULL AND p.provider_alias_observed_at IS NULL AND p.provider_alias_observed_deployment_id IS NULL
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v
    WHERE v.owner_id=p.owner_id AND v.shift_id=p.shift_id AND v.running_release_sha=p.release_sha)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
    WHERE other.owner_id=p.owner_id AND other.shift_id=p.shift_id AND other.scheduled_alias=p.scheduled_alias
     AND other.request_id<>p.request_id AND other.request_id<>a.request_id
     AND other.request_id::text<>d->>'interrupted_activation_request_id'
     AND other.runtime_scope->>'original_work_id'=d->>'original_work_id'
     AND other.runtime_scope->>'source_ref'=d->>'source_ref'
     AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256'
     AND other.state<>'EXPIRED_UNAPPROVED')
  FOR UPDATE OF p SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  expiry_receipt:=pg_catalog.jsonb_build_object(
   'schema','reality-expired-unclaimed-diagnostic-successor-v1',
   'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED',
   'prior_preparation_request_id',a.request_id,'expired_successor_request_id',expired_successor.request_id,
   'expired_successor_fingerprint',expired_successor.proposal_fingerprint,
   'previous_target_commit',expired_successor.release_sha,'previous_target_deployment',marker->>'target_deployment',
   'expired_at',expired_successor.expires_at,'observed_at',stamp,
   'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
   'preparation_only',true,'replay_authorized',false,'execution_authorized',false,
   'historical_activation_outcome_verified',false,'production_changed',false);
  IF after_timeout_expiry THEN
   expiry_receipt:=expiry_receipt||pg_catalog.jsonb_build_object('previous_timeout_receipt_sha256',prior_timeout->>'receipt_sha256');
  END IF;
  expiry_receipt:=expiry_receipt||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(expiry_receipt::text,'UTF8')),'hex'));
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET state='EXPIRED_UNAPPROVED'
   WHERE request_id=expired_successor.request_id AND state='PREPARED';
  IF NOT FOUND THEN RETURN NULL;END IF;
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',expiry_receipt));
  restart_binding:=expiry_receipt->>'receipt_sha256';
  marker:=NULL;
 END IF;
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' AND NOT claimed_preauth_followup THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF claimed_preauth_followup AND NOT preauth_timeout THEN RETURN NULL;END IF;
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   IF claimed_preauth_followup THEN
    returned:=returned||pg_catalog.jsonb_build_object(
     'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','previous_expiry_receipt_sha256',prior_expiry_binding,
     'interrupted_activation_request_id',d->>'interrupted_activation_request_id');
   END IF;
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
   IF claimed_preauth_followup THEN restart_binding:=returned->>'receipt_sha256';END IF;
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF marker_key='claimed_activation_successor_preparation' THEN marker:=marker||pg_catalog.jsonb_build_object('interrupted_activation_request_id',d->>'interrupted_activation_request_id','investigation_receipt_sha256',d->>'investigation_receipt_sha256','preparation_only',true,'replay_authorized',false);END IF;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $function$
;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid, p_proposal_fingerprint text, p_intent text, p_issued_at bigint, p_signature text, p_target_commit text, p_target_deployment text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR', 'OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;


 IF p_intent='OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
   AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","diagnostic_only":true,"production_changed":false}'::jsonb
  FOR UPDATE;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'timeout_effect_observation';
  d:=a.activation_dispatch->'recovery_qualification';
  IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
   OR marker->>'qualification_sha256' IS DISTINCT FROM d->>'receipt_sha256'
   OR coalesce(d->>'receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(pg_catalog.concat_ws('|','reality:benchmark-activation-timeout-observation:v1',
    a.request_id::text,a.proposal_fingerprint,a.release_ref,marker->>'host',d->>'receipt_sha256',p_issued_at::text),p_signature)
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('timeout_effect_observation',marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp())) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,
   'proposal_fingerprint',a.proposal_fingerprint,'owner_id',a.owner_id,'shift_id',a.shift_id,'intent',p_intent,
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,
   'scheduled_alias',a.scheduled_alias,'recovery_qualification_sha256',d->>'receipt_sha256',
   'read_only',true,'execution_authorized',false,'production_changed',false);
 END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE WHEN d->>'claimed_activation_recovery_receipt_sha256' IS NOT NULL THEN 'claimed_activation_successor_preparation' ELSE CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION' THEN 'successor_gap_preparation' ELSE 'review_preparation' END END;
 evidence_key:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'claimed_activation_recovery_receipt_sha256' WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'successor_gap_preparation' THEN 'successor_gap_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'reality:benchmark-claimed-activation-successor-preparation:v1' WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' WHEN 'saved_builder_triage_preparation' THEN 'reality:benchmark-saved-builder-triage-preparation:v1' WHEN 'successor_gap_preparation' THEN 'reality:benchmark-successor-gap-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='claimed_activation_successor_preparation' AND (marker->>'interrupted_activation_request_id' IS DISTINCT FROM d->>'interrupted_activation_request_id' OR marker->>'investigation_receipt_sha256' IS DISTINCT FROM d->>'investigation_receipt_sha256' OR p_target_commit=d->>'interrupted_activation_commit' OR p_target_deployment=d->>'interrupted_activation_deployment' OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior WHERE prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='claimed_activation_successor_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND (
    NOT EXISTS(
     SELECT 1
     FROM (SELECT a.activation_dispatch->'claimed_activation_successor_preparation_history' AS h) archive
     CROSS JOIN LATERAL (SELECT archive.h->0->'return_observation' AS expiry, archive.h->1->'return_observation' AS tm, archive.h->2->'return_observation' AS final_expiry) observed
     WHERE observed.expiry->>'status'='EXPIRED_UNCLAIMED_PREPARATION_FENCED'
      AND observed.expiry->>'receipt_sha256'=
       'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.expiry-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND (
       (archive.h->1 IS NULL AND observed.expiry->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256')
       OR (observed.tm @> pg_catalog.jsonb_build_object(
        'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','schema','reality-preparation-authentication-timeout-reconciliation-v1',
        'request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
        'previous_expiry_receipt_sha256',observed.expiry->>'receipt_sha256',
        'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
        'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false)
        AND observed.tm->>'receipt_sha256'=
         'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.tm-'receipt_sha256'::text)::text,'UTF8')),'hex')
        AND (
         (archive.h->2 IS NULL AND observed.tm->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256')
         OR (archive.h->3 IS NULL AND observed.final_expiry @> pg_catalog.jsonb_build_object(
          'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED','schema','reality-expired-unclaimed-diagnostic-successor-v1',
          'prior_preparation_request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
          'previous_timeout_receipt_sha256',observed.tm->>'receipt_sha256',
          'preparation_only',true,'replay_authorized',false,'execution_authorized',false,
          'historical_activation_outcome_verified',false,'production_changed',false)
          AND observed.final_expiry->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
          AND observed.final_expiry->>'receipt_sha256'=
           'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.final_expiry-'receipt_sha256'::text)::text,'UTF8')),'hex'))
        ))
      ))
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'claimed_activation_successor_preparation_history','[]'::jsonb)) old
     WHERE old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  IF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256'
   AND pg_catalog.jsonb_array_length(a.activation_dispatch->'saved_builder_triage_preparation_history')=3 THEN
   IF reality_internal.read_benchmark_unstarted_preparation_delivery_fence_v1(
      a.request_id,a.activation_dispatch->'saved_builder_triage_preparation_history',d)
      IS DISTINCT FROM marker->>'restart_reconciliation_receipt_sha256'
    OR coalesce(marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
    OR p_issued_at <= (a.activation_dispatch#>>'{saved_builder_triage_preparation_history,2,issued_at}')::bigint+120
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(a.activation_dispatch->'saved_builder_triage_preparation_history') h
              WHERE h->>'target_commit'=p_target_commit OR h->>'target_deployment'=p_target_deployment)
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  ELSIF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256'
   AND pg_catalog.jsonb_array_length(a.activation_dispatch->'saved_builder_triage_preparation_history')=2 THEN
   IF NOT EXISTS(SELECT 1 FROM (
    SELECT a.activation_dispatch#>'{saved_builder_triage_preparation_history,1}' AS old) x
    WHERE x.old#>>'{owner_fresh_preparation_binding,authority_receipt_sha256}'=marker->>'restart_reconciliation_receipt_sha256'
      AND x.old->'owner_fresh_preparation_binding'=reality_internal.read_owner_fresh_preparation_binding_v1(a.request_id,x.old,d)
      AND p_target_commit IS DISTINCT FROM x.old->>'target_commit'
      AND p_target_deployment IS DISTINCT FROM x.old->>'target_deployment'
      AND p_target_commit IS DISTINCT FROM a.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,target_commit}'
      AND p_target_deployment IS DISTINCT FROM a.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,target_deployment}')
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  ELSIF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(
   SELECT 1 FROM (SELECT a.activation_dispatch->'saved_builder_triage_preparation_history' AS h) previous
   CROSS JOIN LATERAL (SELECT previous.h->0 AS prior,previous.h->0->'return_observation' AS proof) p
   WHERE pg_catalog.jsonb_typeof(previous.h)='array' AND pg_catalog.jsonb_array_length(previous.h)=1
    AND p.proof @> pg_catalog.jsonb_build_object(
     'schema','reality-saved-builder-preparation-rejection-v1','status','EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH',
     'prior_request_id',a.request_id,'shift_id',a.shift_id,'failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
     'grant_receipt_sha256',d->>'grant_receipt_sha256','previous_network_request_id',p.prior->>'network_request_id',
     'previous_target_commit',p.prior->>'target_commit','previous_target_deployment',p.prior->>'target_deployment',
     'old_request_replay_permitted',false,'successor_packet_observed_absent',true,'release_switch_attempted',false,
     'preparation_only',true,'execution_authorized',false,'production_changed',false)
    AND p.proof->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    AND p.proof->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((p.proof-'receipt_sha256'::text)::text,'UTF8')),'hex')
    AND p_target_commit IS DISTINCT FROM p.prior->>'target_commit'
    AND p_target_deployment IS DISTINCT FROM p.prior->>'target_deployment'
  ) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key='claimed_activation_successor_preparation' THEN pg_catalog.jsonb_build_object('investigation_receipt_sha256',d->>'investigation_receipt_sha256') ELSE '{}'::jsonb END||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END
   ||CASE WHEN marker_key='successor_gap_preparation' THEN pg_catalog.jsonb_build_object(
    'continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','qualifier_receipt_sha256',d->>'qualifier_receipt_sha256')
   ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $function$
;

CREATE OR REPLACE FUNCTION reality_internal.watch_governed_wake_outbox_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE stalled reality_internal.governed_execution_wake_outbox_v1%rowtype;
        count_stalled integer:=0;
BEGIN
 -- Existing watchdog observes only expired reserved-provider worker leases.
 -- No provider mutation or new scheduled execution is introduced.
 BEGIN
  PERFORM reality_internal.reconcile_expired_provider_worker_v1(
   l.claim_id,l.claimed_at,l.lease_expires_at,l.released_at)
  FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at<=pg_catalog.clock_timestamp()
  FOR UPDATE OF l SKIP LOCKED;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'EXPIRED_PROVIDER_RESERVATION_RECONCILIATION_PENDING';
 END;
 -- The existing watchdog may requalify a durable evidence demand after
 -- expiry. It never issues a provider operation or resets a consumed event.
 BEGIN
  PERFORM reality_internal.notify_final_loop_governed_trigger_v1(d.shift_id)
  FROM (SELECT DISTINCT i.shift_id FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    AND (i.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
     OR (i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.owner_id=i.owner_id AND a.shift_id=i.shift_id AND a.state='CLAIMED_ONCE'
        AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
        AND a.runtime_scope->>'diagnostic_only'='true'
        AND a.runtime_scope->>'diagnostic_incident_id'=i.incident_id::text
        AND a.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
        AND a.provider_alias_observed_at>=a.claimed_at
        AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
        AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
         WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
    AND i.phase IN ('DETECTED','INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=i.incident_id)
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
     WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp())) d;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'RESERVED_PROVIDER_INVESTIGATION_WAKE_PENDING_DURABLE_EVIDENCE_RETAINED';
 END;
 -- Reuse the existing preparation controller for a durably observed interruption.
 BEGIN
  IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
   PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND a.runtime_scope->>'diagnostic_only'='true' AND a.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
    AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.phase='DETECTED'
      AND i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND i.source_evidence->'interrupted_operation_receipt'->>'release_claim_id'=a.claim_id::text);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'INTERRUPTION_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
 END;
 -- An eligible successor gap enters the existing signed preparation
 -- transport. The controller independently qualifies the target release.
 BEGIN
  PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id)
  FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.state='CLAIMED_ONCE' AND a.runtime_scope->>'builder_failure_triage_v1'='true'
   AND a.provider_alias_observed_at IS NOT NULL
   AND NOT (coalesce(a.activation_dispatch,'{}'::jsonb) ? 'successor_gap_preparation')
   AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
    WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.phase='DETECTED'
     AND i.investigation_attempts=0 AND i.source_evidence#>>'{maintenance_successor_gap,triage_release_claim_id}'=a.claim_id::text)
   AND reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id)->>'preparation_kind'
      ='EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION';
 EXCEPTION WHEN query_canceled OR OTHERS THEN
  RAISE WARNING 'EXACT_SUCCESSOR_PREPARATION_PENDING_DURABLE_INCIDENT_RETAINED';
 END;
 FOR stalled IN SELECT * FROM reality_internal.governed_execution_wake_outbox_v1
 WHERE wake_state IN ('WORKER_ALIVE','GOVERNANCE_READY','EXECUTING')
   AND dispatch_lease_expires_at<clock_timestamp()
 FOR UPDATE SKIP LOCKED LOOP
  UPDATE reality_internal.governed_execution_wake_outbox_v1
  SET wake_state='ESCALATED',updated_at=clock_timestamp()
  WHERE approval_id=stalled.approval_id;
  INSERT INTO reality_internal.governed_execution_wake_events_v1
   (approval_id,dispatch_fence,wake_state,detail)
  VALUES(stalled.approval_id,stalled.dispatch_fence,'ESCALATED',
   jsonb_build_object('reason','SIGNED_WORKER_STALLED_EFFECTS_UNKNOWN',
    'automatic_execution_retry',false));
  count_stalled:=count_stalled+1;
 END LOOP;
 IF EXISTS (SELECT 1 FROM reality_internal.governed_execution_wake_outbox_v1
   WHERE (wake_state IN ('WAKE_PENDING','RETRY_PENDING')
      AND next_attempt_at<=now())
    OR (wake_state IN ('DISPATCH_CLAIMED','DISPATCH_ACCEPTED')
      AND dispatch_lease_expires_at<=now())) THEN
  BEGIN
   PERFORM reality_internal.send_governed_wake_hint_v1('watchdog');
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'REALITY_WAKE_WATCHDOG_NOTIFICATION_FAILED_RETRY_PERSISTED';
  END;
  RETURN 'WAKE_HINT_REQUESTED_STALLED_'||count_stalled;
 END IF;
 IF count_stalled>0 THEN RETURN 'STALE_WORKERS_ESCALATED_'||count_stalled; END IF;
 RETURN 'NO_WAKE_DUE';
END $function$
;
 AND d#>>'{maintenance_successor_gap,investigation_receipt_sha256}'~'^sha256:[a-f0-9]{64}$'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
 THEN RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'preparation_kind','EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION',
   'successor_gap_receipt_sha256',d#>>'{maintenance_successor_gap,investigation_receipt_sha256}',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');END IF;

 -- A fresh interruption is a new exact preparation demand, not a completed investigation.
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
  SELECT i.source_evidence->'interrupted_operation_receipt' INTO interruption
  FROM reality_internal.owner_shift_continuity_incidents_v1 i
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
   AND run.status='FAILED' AND run.finished_at IS NOT NULL
   AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
   AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=a.claim_id
   AND wake.running_release_sha=a.release_sha AND wake.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
  WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=d->>'diagnostic_incident_id'
   AND i.phase='DETECTED' AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
   AND i.evidence_sha256=d->>'diagnostic_evidence_sha256'
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
   AND i.source_evidence->>'original_work_id'=d->>'original_work_id' AND i.source_evidence->>'source_ref'=d->>'source_ref'
   AND run.interrupted_evidence_failure_v1->>'release_claim_id'=a.claim_id::text
   AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex');
  IF interruption IS NOT NULL AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
   WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
    AND p.capability_key=a.capability_key AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
    AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR',
    'interruption_receipt_sha256',interruption->>'receipt_sha256','grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
  RETURN NULL;
 END IF;
 -- A failed claimed investigation is neither a fresh interruption nor a
 -- successful review. Reuse the existing preparation transport with its
 -- own receipt and one-use marker, without resetting the attempt budget.
 IF coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
 AND d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
 AND pg_catalog.to_regprocedure('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)') IS NOT NULL THEN
  failed_retry:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(a.claim_id);
  IF failed_retry->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.capability_key=a.capability_key AND p.request_id<>a.request_id AND p.prepared_at>a.prepared_at
     AND p.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE')) THEN
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'retry_receipt_sha256',failed_retry->>'receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
  END IF;
 END IF;
 IF a.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN NULL;END IF;
 IF a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  IF pg_catalog.to_regprocedure('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)') IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',NULL);
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref',
    'original_work_id',a.runtime_scope->>'original_work_id','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256'),false)
   OR evidence->>'status' IS DISTINCT FROM 'EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'
   OR evidence->>'grant_receipt_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   THEN RETURN NULL;END IF;
  -- Reuse the independently verified frozen review. Only a precisely
  -- qualified, consumed activation gap may seed a distinct preparation.
  -- The provider outcome and the old activation fence remain unchanged.
  SELECT count(*)::integer,min(p.request_id::text)::uuid INTO recovery_count,recovery_request_id
  FROM reality_internal.governed_worker_release_approvals_v1 p
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i
   ON i.owner_id=p.owner_id AND i.shift_id=p.shift_id
   AND i.incident_id::text=p.activation_dispatch->'recovery_qualification'->>'incident_id'
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.state='CLAIMED_ONCE' AND p.claim_id IS NOT NULL AND p.provider_alias_observed_at IS NULL
   AND p.provider_alias_observed_deployment_id IS NULL AND p.expires_at<clock_timestamp()-interval '2 minutes'
   AND p.previous_release_sha=a.release_sha AND p.previous_release_ref=a.release_ref
   AND p.runtime_scope->>'rollback_previous_deployment_id'=a.runtime_scope->>'target_deployment_id'
   AND p.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_test_preparation_v1',true,
    'diagnostic_review_receipt_sha256',evidence->>'review_receipt_sha256','original_work_id',d->>'original_work_id',
    'source_ref',d->>'source_ref','continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','diagnostic_only',true,'production_changed',false)
   AND p.activation_dispatch->'recovery_qualification' @> pg_catalog.jsonb_build_object(
    'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','classification','CLAIMED_ACTIVATION_OUTCOME_UNKNOWN',
    'request_id',p.request_id,'claim_id',p.claim_id,'owner_id',p.owner_id,'shift_id',p.shift_id,
    'approval_receipt_sha256',p.approval_receipt_sha256,'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
    'continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','source_evidence_sha256',i.evidence_sha256,
    'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY','historical_claim_preserved',true,
    'provider_effect_verified',false,'provider_nonexecution_verified',false,'new_activation_authorized',false,
    'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false)
   AND p.activation_dispatch->'recovery_qualification'->>'receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(((p.activation_dispatch->'recovery_qualification')-'receipt_sha256'::text-'qualified_at'::text)::text,'UTF8')),'hex')
   AND i.source_evidence=((p.activation_dispatch->'claimed_activation_gap_observation')-'receipt_sha256'::text)
   AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v WHERE v.release_claim_id=p.claim_id);
  IF recovery_count=1 THEN
   SELECT p.request_id,p.release_sha,p.runtime_scope->>'target_deployment_id' AS deployment,
    p.activation_dispatch->'recovery_qualification'->>'receipt_sha256' AS receipt
    INTO recovered FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.request_id=recovery_request_id;
   IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.request_id<>recovered.request_id AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
   RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
    'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
    'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256',
    'claimed_activation_recovery_receipt_sha256',recovered.receipt,'interrupted_activation_request_id',recovered.request_id,
    'interrupted_activation_commit',recovered.release_sha,'interrupted_activation_deployment',recovered.deployment);
  END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
    WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
     AND p.runtime_scope->>'diagnostic_test_preparation_v1'='true'
     AND p.runtime_scope->>'diagnostic_review_receipt_sha256'=evidence->>'review_receipt_sha256'
     AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
   THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
  OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
  OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
  OR coalesce(evidence->>'investigation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 i WHERE i.incident_id=(evidence->>'incident_id')::uuid)
  THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF d->>'status' IS DISTINCT FROM 'EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'
  OR d->>'owner_id' IS DISTINCT FROM a.owner_id::text OR d->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR d->>'original_work_id' IS DISTINCT FROM a.runtime_scope->>'original_work_id'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref'
  OR d->>'diagnostic_incident_id' IS DISTINCT FROM evidence->>'incident_id'
  OR d->>'diagnostic_evidence_sha256' IS DISTINCT FROM evidence->>'review_predecessor_receipt_sha256'
  OR d->>'qualifier_receipt_sha256' IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR NOT coalesce(d @> '{"diagnostic_only":true,"read_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.runtime_scope->>'original_work_id'=d->>'original_work_id'
   AND p.runtime_scope->>'diagnostic_evidence_sha256'=d->>'diagnostic_evidence_sha256'
   AND p.runtime_scope->>'diagnostic_review_continuation_v1'='true'
   AND ((p.state='PREPARED' AND p.expires_at>clock_timestamp()) OR p.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
  'release_ref',a.release_ref,'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256',
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
END $function$
;

CREATE OR REPLACE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; d jsonb; h text; tok text; bypass text; marker jsonb; history jsonb; hret record; b jsonb; stamp timestamptz:=clock_timestamp(); issued bigint; sig text; req bigint; marker_key text; history_key text; evidence_key text; domain text; preauth_timeout boolean:=false; returned jsonb; restart_receipt jsonb; restart_binding text; expired_successor record; expiry_receipt jsonb; claimed_preauth_followup boolean:=false; prior_expiry_binding text; prior_timeout jsonb; after_timeout_expiry boolean:=false;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:qualified-activation:'||a.scheduled_alias,0))
  OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at>stamp) THEN RETURN NULL;END IF;
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_preparation_preview_host_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_release_operator_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO h,tok,bypass FROM vault.decrypted_secrets WHERE name IN
  ('reality_final_loop_release_preparation_preview_host_v1','reality_final_loop_release_operator_token_v1','reality_riley_preview_vercel_bypass_20261107');
 IF coalesce(h,'')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
  OR h=a.scheduled_alias OR coalesce(tok,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 marker_key:=CASE WHEN d->>'claimed_activation_recovery_receipt_sha256' IS NOT NULL THEN 'claimed_activation_successor_preparation' ELSE CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION' THEN 'successor_gap_preparation' ELSE 'review_preparation' END END;
 evidence_key:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'claimed_activation_recovery_receipt_sha256' WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'successor_gap_preparation' THEN 'successor_gap_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'reality:benchmark-claimed-activation-successor-preparation:v1' WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' WHEN 'saved_builder_triage_preparation' THEN 'reality:benchmark-saved-builder-triage-preparation:v1' WHEN 'successor_gap_preparation' THEN 'reality:benchmark-successor-gap-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
 history_key:=marker_key||'_history';
 marker:=a.activation_dispatch->marker_key;
 -- A previously sent successor-gap preparation is never replayed.
 IF marker_key='successor_gap_preparation' AND marker IS NOT NULL THEN RETURN NULL;END IF;
 history:=coalesce(a.activation_dispatch->history_key,'[]'::jsonb);
 -- Resolve an expired owner-approved preparation before evaluating any fresh send.
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL
  AND pg_catalog.jsonb_typeof(history)='array' AND pg_catalog.jsonb_array_length(history)=2
  AND NOT (marker ? 'authenticated_at') THEN
  IF marker ? 'return_observation' THEN
   -- An expired delivery that never authenticated did not create a preparation.
   -- One new signed delivery may carry the same scoped consent; no new grant.
   restart_binding:=reality_internal.read_benchmark_unstarted_preparation_delivery_fence_v1(
    a.request_id,history||pg_catalog.jsonb_build_array(marker),d);
   IF restart_binding IS NULL THEN RETURN NULL;END IF;
   history:=history||pg_catalog.jsonb_build_array(marker);
   marker:=NULL;
  ELSE
   returned:=reality_internal.read_owner_preparation_transport_timeout_v1(a.request_id,marker,history,d);
   IF returned IS NOT NULL THEN
    UPDATE reality_internal.governed_worker_release_approvals_v1
    SET activation_dispatch=pg_catalog.jsonb_set(activation_dispatch,ARRAY[marker_key],marker||pg_catalog.jsonb_build_object('return_observation',returned))
    WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   RETURN NULL;
  END IF;
 END IF;
 -- No second preparation delivery on an unresolved saved failure, even if
 -- the latest provider response is missing or the old signature expired.
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL AND pg_catalog.jsonb_array_length(history)=1 THEN
  restart_receipt:=reality_internal.read_owner_fresh_preparation_binding_v1(a.request_id,marker,d);
  IF restart_receipt IS NULL OR marker->>'authenticated_at' IS NULL
   OR marker->>'issued_at'!~'^[0-9]{1,18}$' OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id::text=marker->>'network_request_id')
  THEN RETURN NULL;END IF;
  restart_binding:=restart_receipt->>'authority_receipt_sha256';
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('owner_fresh_preparation_binding',restart_receipt));
  marker:=NULL;
 END IF;
 IF marker_key='saved_builder_triage_preparation' AND marker IS NOT NULL THEN
  -- Reuse the older controller's exact pre-switch rejection pattern. Only
  -- one fresh preparation is possible, after the old signed request expires.
  IF pg_catalog.jsonb_typeof(history) IS DISTINCT FROM 'array' OR pg_catalog.jsonb_array_length(history)<>0
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
    'state','QUEUED','preparation_kind','SIGNED_BUILDER_FAILURE_TRIAGE',
    'builder_failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
    'diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256',
    'grant_receipt_sha256',d->>'grant_receipt_sha256','execution_authorized',false,'production_changed',false),false)
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR coalesce(marker->>'issued_at','')!~'^[0-9]{1,18}$'
   OR marker->>'queued_at' IS NULL OR marker->>'authenticated_at' IS NULL
   OR coalesce(marker->>'target_commit','')!~'^[a-f0-9]{40}$'
   OR coalesce(marker->>'target_deployment','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR EXISTS(SELECT 1 FROM net.http_request_queue p WHERE p.id=(marker->>'network_request_id')::bigint)
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 q
    WHERE q.owner_id=a.owner_id AND q.shift_id=a.shift_id AND q.scheduled_alias=a.scheduled_alias
     AND q.request_id<>a.request_id AND q.prepared_at>=(marker->>'queued_at')::timestamptz
     AND q.runtime_scope->>'original_work_id'=d->>'original_work_id'
     AND q.runtime_scope->>'source_ref'=d->>'source_ref')
  THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response p WHERE p.id=(marker->>'network_request_id')::bigint
   AND p.status_code=409 AND p.timed_out IS FALSE AND p.error_msg IS NULL
   AND p.created>=(marker->>'queued_at')::timestamptz AND p.created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND OR NOT (hret.content IS JSON) THEN RETURN NULL; END IF;
  b:=hret.content::jsonb;
  IF NOT coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","qualification_status":"EXISTING_GOVERNED_BROKER_READBACK_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false)
  THEN RETURN NULL;END IF;
  returned:=pg_catalog.jsonb_build_object('schema','reality-saved-builder-preparation-rejection-v1',
   'status','EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH',
   'prior_request_id',a.request_id,'shift_id',a.shift_id,'failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
   'previous_network_request_id',marker->>'network_request_id','previous_target_commit',marker->>'target_commit',
   'previous_target_deployment',marker->>'target_deployment','grant_receipt_sha256',d->>'grant_receipt_sha256',
   'controller_response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
   'observed_at',hret.created,'preparation_only',true,'old_request_replay_permitted',false,
   'successor_packet_observed_absent',true,'release_switch_attempted',false,'execution_authorized',false,'production_changed',false);
  restart_binding:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex');
  history:=pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned||
   pg_catalog.jsonb_build_object('receipt_sha256',restart_binding)));
  marker:=NULL;
 END IF;
 IF marker_key='claimed_activation_successor_preparation' AND marker IS NOT NULL
  AND NOT (marker ? 'authenticated_at') THEN
  -- A replacement that failed before authentication is not another expired
  -- prepared packet. Reuse the existing exact timeout recovery only once,
  -- and only when it extends the already verified expiry observation.
  expiry_receipt:=history->0->'return_observation';
  prior_expiry_binding:=marker->>'restart_reconciliation_receipt_sha256';
  IF history IS NULL OR pg_catalog.jsonb_typeof(history)<>'array' THEN RETURN NULL;END IF;
  IF pg_catalog.jsonb_array_length(history)<>1
   OR prior_expiry_binding IS NULL
   OR NOT coalesce(expiry_receipt @> pg_catalog.jsonb_build_object(
    'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED','schema','reality-expired-unclaimed-diagnostic-successor-v1',
    'prior_preparation_request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
    'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'historical_activation_outcome_verified',false,'production_changed',false),false)
   OR expiry_receipt->>'receipt_sha256' IS DISTINCT FROM prior_expiry_binding
   OR prior_expiry_binding IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((expiry_receipt-'receipt_sha256'::text)::text,'UTF8')),'hex')
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
    'state','QUEUED','preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false,
    'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
    'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
    'grant_receipt_sha256',d->>'grant_receipt_sha256'),false)
   OR marker->>'queued_at' IS NULL
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
  THEN RETURN NULL;END IF;
  IF EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(marker->>'network_request_id')::bigint)
  THEN RETURN NULL;END IF;
  claimed_preauth_followup:=true;
 END IF;
 IF marker_key='claimed_activation_successor_preparation' AND marker IS NOT NULL AND NOT claimed_preauth_followup THEN
  -- Allow at most one more renewal after the verified timeout recovery
  -- has actually prepared a packet, and then that exact packet expires
  -- untouched. Never erase prior receipts or reopen the old activation.
  IF pg_catalog.jsonb_typeof(history)='array' AND pg_catalog.jsonb_array_length(history)=2 THEN
   expiry_receipt:=history->0->'return_observation';
   prior_timeout:=history->1->'return_observation';
   after_timeout_expiry:=coalesce(
    expiry_receipt->>'status'='EXPIRED_UNCLAIMED_PREPARATION_FENCED'
    AND expiry_receipt->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((expiry_receipt-'receipt_sha256'::text)::text,'UTF8')),'hex')
    AND prior_timeout @> pg_catalog.jsonb_build_object(
     'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','schema','reality-preparation-authentication-timeout-reconciliation-v1',
     'request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
     'previous_expiry_receipt_sha256',expiry_receipt->>'receipt_sha256',
     'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
     'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false)
    AND prior_timeout->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    AND prior_timeout->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((prior_timeout-'receipt_sha256'::text)::text,'UTF8')),'hex'),false);
  END IF;
  -- The earlier preparation *did* return a packet. Retire only that
  -- exact, elapsed, unclaimed packet and archive its one-use transport.
  -- This cannot resolve the earlier ambiguous activation or replay it.
  IF marker->>'state' IS DISTINCT FROM 'QUEUED'
   OR NOT coalesce(marker @> pg_catalog.jsonb_build_object(
     'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false,
     'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
     evidence_key,d->>evidence_key,'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
     'grant_receipt_sha256',d->>'grant_receipt_sha256'),false)
   OR coalesce(marker->>'target_commit','')!~'^[a-f0-9]{40}$'
   OR coalesce(marker->>'target_deployment','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
   OR coalesce(marker->>'issued_at','')!~'^[0-9]{1,18}$'
   OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>'authenticated_at' IS NULL OR marker->>'queued_at' IS NULL
   OR (marker->>'authenticated_at')::timestamptz<(marker->>'queued_at')::timestamptz
   OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
   OR (history IS DISTINCT FROM '[]'::jsonb AND NOT after_timeout_expiry)
   OR EXISTS(SELECT 1 FROM net.http_request_queue x WHERE x.id=(marker->>'network_request_id')::bigint)
  THEN RETURN NULL;END IF;
  SELECT p.* INTO expired_successor FROM reality_internal.governed_worker_release_approvals_v1 p
  WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id AND p.scheduled_alias=a.scheduled_alias
   AND p.capability_key=a.capability_key AND p.previous_release_sha=a.release_sha AND p.previous_release_ref=a.release_ref
   AND p.release_ref=a.release_ref AND p.release_sha=marker->>'target_commit'
   AND p.runtime_scope->>'target_deployment_id'=marker->>'target_deployment'
   AND p.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,
    'diagnostic_test_preparation_v1',true,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
    'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
    'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
    'production_changed',false)
   AND p.prepared_at>=(marker->>'authenticated_at')::timestamptz
   AND p.state='PREPARED' AND p.expires_at<=stamp
   AND p.claim_id IS NULL AND p.claimed_at IS NULL AND p.approval_receipt_sha256 IS NULL
   AND p.activation_dispatch IS NULL AND p.provider_alias_observed_at IS NULL AND p.provider_alias_observed_deployment_id IS NULL
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v
    WHERE v.owner_id=p.owner_id AND v.shift_id=p.shift_id AND v.running_release_sha=p.release_sha)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 other
    WHERE other.owner_id=p.owner_id AND other.shift_id=p.shift_id AND other.scheduled_alias=p.scheduled_alias
     AND other.request_id<>p.request_id AND other.request_id<>a.request_id
     AND other.request_id::text<>d->>'interrupted_activation_request_id'
     AND other.runtime_scope->>'original_work_id'=d->>'original_work_id'
     AND other.runtime_scope->>'source_ref'=d->>'source_ref'
     AND other.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256'
     AND other.state<>'EXPIRED_UNAPPROVED')
  FOR UPDATE OF p SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  expiry_receipt:=pg_catalog.jsonb_build_object(
   'schema','reality-expired-unclaimed-diagnostic-successor-v1',
   'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED',
   'prior_preparation_request_id',a.request_id,'expired_successor_request_id',expired_successor.request_id,
   'expired_successor_fingerprint',expired_successor.proposal_fingerprint,
   'previous_target_commit',expired_successor.release_sha,'previous_target_deployment',marker->>'target_deployment',
   'expired_at',expired_successor.expires_at,'observed_at',stamp,
   'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
   'preparation_only',true,'replay_authorized',false,'execution_authorized',false,
   'historical_activation_outcome_verified',false,'production_changed',false);
  IF after_timeout_expiry THEN
   expiry_receipt:=expiry_receipt||pg_catalog.jsonb_build_object('previous_timeout_receipt_sha256',prior_timeout->>'receipt_sha256');
  END IF;
  expiry_receipt:=expiry_receipt||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(expiry_receipt::text,'UTF8')),'hex'));
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET state='EXPIRED_UNAPPROVED'
   WHERE request_id=expired_successor.request_id AND state='PREPARED';
  IF NOT FOUND THEN RETURN NULL;END IF;
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',expiry_receipt));
  restart_binding:=expiry_receipt->>'receipt_sha256';
  marker:=NULL;
 END IF;
 IF marker IS NOT NULL THEN
  -- A consumed receipt is never reused. A later, independently observed
  -- database restart may reconcile a distinct authenticated interruption
  -- within the existing history limit and the same preparation-only scope.
  -- A terminal authentication timeout may be reconciled before a fresh
  -- preparation-only delivery if the locked marker proves no committed auth.
  IF marker->>'state'<>'QUEUED' OR coalesce(marker->>'network_request_id','')!~'^[1-9][0-9]{0,17}$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR (marker->>'queued_at')::timestamptz>stamp-interval '5 minutes'
   OR pg_catalog.jsonb_typeof(history)<>'array' OR pg_catalog.jsonb_array_length(history)>=2 THEN RETURN NULL;END IF;
  SELECT * INTO hret FROM net._http_response WHERE id=(marker->>'network_request_id')::bigint
   AND status_code IN (403,409,503) AND timed_out IS FALSE AND error_msg IS NULL
   AND created>=(marker->>'queued_at')::timestamptz AND created<=(marker->>'queued_at')::timestamptz+interval '2 minutes';
  IF NOT FOUND THEN
   -- A missing unlogged transport return after a restart is an observed
   -- continuity gap, not proof that the authenticated operation did not run.
   -- Preserve the qualified frontier and exact evidence for reconciliation.
   IF marker->>'authenticated_at' IS NOT NULL
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND marker->>'issued_at'~'^[0-9]{1,18}$'
    AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
    AND pg_catalog.pg_postmaster_start_time()>(marker->>'authenticated_at')::timestamptz
    AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
    AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    AND NOT EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    AND NOT (marker ? 'restart_gap_observation') THEN
    returned:=pg_catalog.jsonb_build_object(
     'schema','reality-preparation-restart-gap-observation-v1',
     'status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
     'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
     'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
     'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
     'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
     'investigation_receipt_sha256',marker->>'investigation_receipt_sha256',
     'diagnostic_review_receipt_sha256',marker->>'diagnostic_review_receipt_sha256',
     'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
     'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
     'database_started_at',pg_catalog.pg_postmaster_start_time(),'observed_at',stamp,
     'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
     'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
     'replay_authorized',false,'original_job_completed',false,'production_changed',false);
    returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
    UPDATE reality_internal.governed_worker_release_approvals_v1
     SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker||pg_catalog.jsonb_build_object('restart_gap_observation',returned))
     WHERE request_id=a.request_id AND activation_dispatch->marker_key=marker;
   END IF;
   -- Only the exact frozen-test preparation lane can consume a restart
   -- observation. A new preparation is not a replay of the old worker or
   -- an assertion that its provider outcome is known. The existing insert
   -- trigger fences late controller writes to the newly authenticated target.
   restart_receipt:=marker->'restart_gap_observation';
   IF marker_key<>'review_preparation' OR d->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    OR restart_receipt IS NULL
    OR restart_receipt->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=restart_receipt->>'receipt_sha256' OR prior->>'restart_reconciliation_receipt_sha256'=restart_receipt->>'receipt_sha256')
    OR (marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(history) prior WHERE prior->'restart_gap_observation'->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256' AND prior->'return_observation'->>'status'='FRESH_PREPARATION_ONLY_FENCED' AND prior->'return_observation'->>'restart_receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'))
    OR NOT coalesce(restart_receipt @> pg_catalog.jsonb_build_object(
      'schema','reality-preparation-restart-gap-observation-v1','status','INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN',
      'request_id',a.request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
      'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
      'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
      'qualified_frontier',d->>'status','grant_receipt_sha256',d->>'grant_receipt_sha256',
      'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
      'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
      'network_request_id',marker->>'network_request_id','authenticated_at',marker->>'authenticated_at',
      'target_commit',marker->>'target_commit','target_deployment',marker->>'target_deployment',
      'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
      'provider_outcome_verified',false,'execution_authorized',false,'installation_authorized',false,
      'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
    OR restart_receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((restart_receipt-'receipt_sha256')::text,'UTF8')),'hex')
    OR (restart_receipt->>'database_started_at')::timestamptz<=(marker->>'authenticated_at')::timestamptz
    OR (restart_receipt->>'database_started_at')::timestamptz>pg_catalog.pg_postmaster_start_time()
    OR extract(epoch FROM stamp)<=(marker->>'issued_at')::bigint+120
    OR EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id=(marker->>'network_request_id')::bigint)
    OR EXISTS(SELECT 1 FROM net._http_response q WHERE q.id=(marker->>'network_request_id')::bigint AND q.created>=(marker->>'queued_at')::timestamptz)
    OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
      WHERE successor.request_id<>a.request_id AND successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
       AND successor.scheduled_alias=a.scheduled_alias AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
       AND successor.runtime_scope->>'source_ref'=d->>'source_ref'
       AND successor.runtime_scope->>'diagnostic_review_receipt_sha256'=d->>'diagnostic_review_receipt_sha256')
   THEN RETURN NULL;END IF;
   restart_binding:=restart_receipt->>'receipt_sha256';
   returned:=pg_catalog.jsonb_build_object('schema','reality-preparation-restart-reconciliation-v1',
    'restart_receipt_sha256',restart_binding,'status','FRESH_PREPARATION_ONLY_FENCED',
    'request_id',a.request_id,'reconciled_at',stamp,'successor_packet_observed_absent',true,
    'previous_signature_expired',true,'provider_outcome_verified',false,
    'preparation_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false);
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
  ELSE
  -- A recovered preparation can only advance again on new restart evidence,
  -- not on a potentially reused transient HTTP identity.
  IF marker ? 'restart_reconciliation_receipt_sha256' AND NOT claimed_preauth_followup THEN RETURN NULL;END IF;
  BEGIN b:=hret.content::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;END;
  preauth_timeout:=coalesce(hret.status_code=503
   AND NOT (marker ? 'authenticated_at') AND NOT (marker ? 'target_commit') AND NOT (marker ? 'target_deployment')
   AND marker->>'issued_at'~'^[0-9]{1,18}$'
   AND extract(epoch FROM stamp)>(marker->>'issued_at')::bigint+120
   AND marker->>'grant_receipt_sha256'=d->>'grant_receipt_sha256'
   AND b @> '{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 successor
     WHERE successor.owner_id=a.owner_id AND successor.shift_id=a.shift_id
      AND successor.scheduled_alias=a.scheduled_alias AND successor.request_id<>a.request_id
      AND successor.prepared_at>=(marker->>'queued_at')::timestamptz
      AND successor.runtime_scope->>'original_work_id'=d->>'original_work_id'
      AND successor.runtime_scope->>'source_ref'=d->>'source_ref'),false);
  -- The row lock and expired signature fence delayed authentication.
  -- No effect is inferred and no execution is replayed.
  IF claimed_preauth_followup AND NOT preauth_timeout THEN RETURN NULL;END IF;
  IF NOT preauth_timeout THEN
   IF marker->>'authenticated_at' IS NULL THEN RETURN NULL;END IF;
  IF NOT (
   (hret.status_code=409 AND coalesce(b @> '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
   OR (hret.status_code=403 AND marker_key='diagnostic_retry_preparation'
    AND marker->>'target_commit'~'^[a-f0-9]{40}$'
    AND marker->>'target_deployment'~'^dpl_[A-Za-z0-9_-]{8,75}$'
    AND coalesce(b @> '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false))
  ) THEN RETURN NULL;END IF;
  END IF;
  returned:=pg_catalog.jsonb_build_object('http_status',hret.status_code,'observed_at',hret.created,
    'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(hret.content,'UTF8')),'hex'),
    'qualification_status',b->>'qualification_status','release_switch_attempted',false,'execution_authorized',false);
  IF preauth_timeout THEN
   returned:=returned||pg_catalog.jsonb_build_object('schema','reality-preparation-authentication-timeout-reconciliation-v1',
    'request_id',a.request_id,'previous_network_request_id',(marker->>'network_request_id')::bigint,
    'previous_issued_at',(marker->>'issued_at')::bigint,'reconciled_at',stamp,
    'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
    'preparation_only',true,'provider_outcome_verified',false,'replay_authorized',false,
    'original_job_completed',false,'production_changed',false);
   IF claimed_preauth_followup THEN
    returned:=returned||pg_catalog.jsonb_build_object(
     'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','previous_expiry_receipt_sha256',prior_expiry_binding,
     'interrupted_activation_request_id',d->>'interrupted_activation_request_id');
   END IF;
   returned:=returned||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(returned::text,'UTF8')),'hex'));
   IF claimed_preauth_followup THEN restart_binding:=returned->>'receipt_sha256';END IF;
  END IF;
  END IF; -- retained response or independently bound restart observation
  history:=history||pg_catalog.jsonb_build_array(marker||pg_catalog.jsonb_build_object('return_observation',returned));
 END IF;
 issued:=floor(extract(epoch FROM stamp))::bigint;
 sig:=pg_catalog.encode(extensions.hmac(pg_catalog.convert_to(pg_catalog.concat_ws('|',domain,
  'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',a.request_id::text,a.proposal_fingerprint,a.release_ref,h,
  d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_evidence_sha256' END,restart_binding,issued::text),'UTF8'),pg_catalog.convert_to(tok,'UTF8'),'sha256'),'hex');
 marker:=pg_catalog.jsonb_build_object('state','CLAIMED_FOR_QUEUE','issued_at',issued,'controller_host',h,'release_ref',a.release_ref,
  evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','grant_receipt_sha256',d->>'grant_receipt_sha256',
  'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END;
 IF marker_key='claimed_activation_successor_preparation' THEN marker:=marker||pg_catalog.jsonb_build_object('interrupted_activation_request_id',d->>'interrupted_activation_request_id','investigation_receipt_sha256',d->>'investigation_receipt_sha256','preparation_only',true,'replay_authorized',false);END IF;
 IF restart_binding IS NOT NULL THEN marker:=marker||pg_catalog.jsonb_build_object('restart_reconciliation_receipt_sha256',restart_binding);END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(marker_key,marker,history_key,history)
 WHERE request_id=a.request_id;
 BEGIN
  req:=net.http_post(url:='https://'||h||'/api/reality/governed-worker-release-control-plane',
   body:=pg_catalog.jsonb_build_object('intent','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','request_id',a.request_id,
    'proposal_fingerprint',a.proposal_fingerprint,'issued_at',issued,'signature',sig),
   headers:=pg_catalog.jsonb_build_object('Content-Type','application/json')||
    CASE WHEN coalesce(bypass,'')<>'' THEN pg_catalog.jsonb_build_object('x-vercel-protection-bypass',bypass) ELSE '{}'::jsonb END,
   timeout_milliseconds:=65000);
  IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_QUEUE_UNVERIFIED';END IF;
  marker:=marker||pg_catalog.jsonb_build_object('state','QUEUED','network_request_id',req,'queued_at',clock_timestamp());
 EXCEPTION WHEN OTHERS THEN marker:=marker||pg_catalog.jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY');req:=NULL;END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker)
 WHERE request_id=a.request_id;
 RETURN req;
END $function$
;

CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(p_request_id uuid, p_proposal_fingerprint text, p_intent text, p_issued_at bigint, p_signature text, p_target_commit text, p_target_deployment text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; marker jsonb; is_recovery boolean; msg text; d jsonb; marker_key text; evidence_key text; domain text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'RELEASE_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_intent NOT IN ('SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR', 'OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT')
  OR p_request_id IS NULL OR p_issued_at IS NULL OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
  OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$' OR coalesce(p_target_commit,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target_deployment,'')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;


 IF p_intent='OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state IN ('PREPARED','EXPIRED_UNAPPROVED')
   AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
   AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","diagnostic_only":true,"production_changed":false}'::jsonb
  FOR UPDATE;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'timeout_effect_observation';
  d:=a.activation_dispatch->'recovery_qualification';
  IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
   OR marker->>'qualification_sha256' IS DISTINCT FROM d->>'receipt_sha256'
   OR coalesce(d->>'receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(pg_catalog.concat_ws('|','reality:benchmark-activation-timeout-observation:v1',
    a.request_id::text,a.proposal_fingerprint,a.release_ref,marker->>'host',d->>'receipt_sha256',p_issued_at::text),p_signature)
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   pg_catalog.jsonb_build_object('timeout_effect_observation',marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp())) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,
   'proposal_fingerprint',a.proposal_fingerprint,'owner_id',a.owner_id,'shift_id',a.shift_id,'intent',p_intent,
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,
   'scheduled_alias',a.scheduled_alias,'recovery_qualification_sha256',d->>'receipt_sha256',
   'read_only',true,'execution_authorized',false,'production_changed',false);
 END IF;

 -- A preparation request is bound to the previously observed exact
 -- diagnostic and a fresh one-use signature. It cannot enter switch logic.
 IF p_intent='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' THEN
  SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='CLAIMED_ONCE' FOR UPDATE;
  IF NOT FOUND OR abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR a.release_sha=p_target_commit OR a.runtime_scope->>'target_deployment_id'=p_target_deployment
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id);
  marker_key:=CASE WHEN d->>'claimed_activation_recovery_receipt_sha256' IS NOT NULL THEN 'claimed_activation_successor_preparation' ELSE CASE d->>'preparation_kind' WHEN 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' THEN 'interruption_preparation'
  WHEN 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY' THEN 'diagnostic_retry_preparation' WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION' THEN 'successor_gap_preparation' ELSE 'review_preparation' END END;
 evidence_key:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'claimed_activation_recovery_receipt_sha256' WHEN 'interruption_preparation' THEN 'interruption_receipt_sha256'
  WHEN 'diagnostic_retry_preparation' THEN 'retry_receipt_sha256' WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'successor_gap_preparation' THEN 'successor_gap_receipt_sha256' ELSE 'investigation_receipt_sha256' END;
 domain:=CASE marker_key WHEN 'claimed_activation_successor_preparation' THEN 'reality:benchmark-claimed-activation-successor-preparation:v1' WHEN 'interruption_preparation' THEN 'reality:benchmark-interruption-preparation:v1'
  WHEN 'diagnostic_retry_preparation' THEN 'reality:benchmark-diagnostic-retry-preparation:v1' WHEN 'saved_builder_triage_preparation' THEN 'reality:benchmark-saved-builder-triage-preparation:v1' WHEN 'successor_gap_preparation' THEN 'reality:benchmark-successor-gap-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;
  marker:=a.activation_dispatch->marker_key;
  IF d IS NULL OR marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
   OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text OR marker->>'release_ref' IS DISTINCT FROM a.release_ref
   OR coalesce(marker->>'controller_host','')!~'^reality-git-[a-z0-9-]+-maloney2323-5310s-projects[.]vercel[.]app$'
   OR marker->>evidence_key IS DISTINCT FROM d->>evidence_key
   OR marker->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_review_receipt_sha256'
   OR (marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') AND (marker->>'preparation_kind' IS DISTINCT FROM d->>'preparation_kind' OR marker->>'diagnostic_incident_id' IS DISTINCT FROM d->>'diagnostic_incident_id' OR marker->>'diagnostic_evidence_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'))
   OR marker->>'grant_receipt_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
   OR (marker_key='claimed_activation_successor_preparation' AND (marker->>'interrupted_activation_request_id' IS DISTINCT FROM d->>'interrupted_activation_request_id' OR marker->>'investigation_receipt_sha256' IS DISTINCT FROM d->>'investigation_receipt_sha256' OR p_target_commit=d->>'interrupted_activation_commit' OR p_target_deployment=d->>'interrupted_activation_deployment' OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior WHERE prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='claimed_activation_successor_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND (
    NOT EXISTS(
     SELECT 1
     FROM (SELECT a.activation_dispatch->'claimed_activation_successor_preparation_history' AS h) archive
     CROSS JOIN LATERAL (SELECT archive.h->0->'return_observation' AS expiry, archive.h->1->'return_observation' AS tm, archive.h->2->'return_observation' AS final_expiry) observed
     WHERE observed.expiry->>'status'='EXPIRED_UNCLAIMED_PREPARATION_FENCED'
      AND observed.expiry->>'receipt_sha256'=
       'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.expiry-'receipt_sha256'::text)::text,'UTF8')),'hex')
      AND (
       (archive.h->1 IS NULL AND observed.expiry->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256')
       OR (observed.tm @> pg_catalog.jsonb_build_object(
        'status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','schema','reality-preparation-authentication-timeout-reconciliation-v1',
        'request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
        'previous_expiry_receipt_sha256',observed.expiry->>'receipt_sha256',
        'authentication_commit_observed_absent',true,'successor_packet_observed_absent',true,'previous_signature_expired',true,
        'preparation_only',true,'replay_authorized',false,'execution_authorized',false,'production_changed',false)
        AND observed.tm->>'receipt_sha256'=
         'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.tm-'receipt_sha256'::text)::text,'UTF8')),'hex')
        AND (
         (archive.h->2 IS NULL AND observed.tm->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256')
         OR (archive.h->3 IS NULL AND observed.final_expiry @> pg_catalog.jsonb_build_object(
          'status','EXPIRED_UNCLAIMED_PREPARATION_FENCED','schema','reality-expired-unclaimed-diagnostic-successor-v1',
          'prior_preparation_request_id',a.request_id,'interrupted_activation_request_id',d->>'interrupted_activation_request_id',
          'previous_timeout_receipt_sha256',observed.tm->>'receipt_sha256',
          'preparation_only',true,'replay_authorized',false,'execution_authorized',false,
          'historical_activation_outcome_verified',false,'production_changed',false)
          AND observed.final_expiry->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
          AND observed.final_expiry->>'receipt_sha256'=
           'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((observed.final_expiry-'receipt_sha256'::text)::text,'UTF8')),'hex'))
        ))
      ))
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'claimed_activation_successor_preparation_history','[]'::jsonb)) old
     WHERE old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   OR (marker_key='review_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'review_preparation_history','[]'::jsonb)) prior
    WHERE prior ? 'restart_gap_observation'
     AND (prior->>'target_commit'=p_target_commit OR prior->>'target_deployment'=p_target_deployment)))
   OR (marker_key='diagnostic_retry_preparation' AND EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(a.activation_dispatch->'diagnostic_retry_preparation_history','[]'::jsonb)) old
    WHERE old->'return_observation'->>'http_status'='403'
     AND (old->>'target_commit'=p_target_commit OR old->>'target_deployment'=p_target_deployment)))
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  IF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256'
   AND pg_catalog.jsonb_array_length(a.activation_dispatch->'saved_builder_triage_preparation_history')=3 THEN
   IF reality_internal.read_benchmark_unstarted_preparation_delivery_fence_v1(
      a.request_id,a.activation_dispatch->'saved_builder_triage_preparation_history',d)
      IS DISTINCT FROM marker->>'restart_reconciliation_receipt_sha256'
    OR coalesce(marker->>'restart_reconciliation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
    OR p_issued_at <= (a.activation_dispatch#>>'{saved_builder_triage_preparation_history,2,issued_at}')::bigint+120
    OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(a.activation_dispatch->'saved_builder_triage_preparation_history') h
              WHERE h->>'target_commit'=p_target_commit OR h->>'target_deployment'=p_target_deployment)
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  ELSIF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256'
   AND pg_catalog.jsonb_array_length(a.activation_dispatch->'saved_builder_triage_preparation_history')=2 THEN
   IF NOT EXISTS(SELECT 1 FROM (
    SELECT a.activation_dispatch#>'{saved_builder_triage_preparation_history,1}' AS old) x
    WHERE x.old#>>'{owner_fresh_preparation_binding,authority_receipt_sha256}'=marker->>'restart_reconciliation_receipt_sha256'
      AND x.old->'owner_fresh_preparation_binding'=reality_internal.read_owner_fresh_preparation_binding_v1(a.request_id,x.old,d)
      AND p_target_commit IS DISTINCT FROM x.old->>'target_commit'
      AND p_target_deployment IS DISTINCT FROM x.old->>'target_deployment'
      AND p_target_commit IS DISTINCT FROM a.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,target_commit}'
      AND p_target_deployment IS DISTINCT FROM a.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,target_deployment}')
   THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  ELSIF marker_key='saved_builder_triage_preparation' AND marker ? 'restart_reconciliation_receipt_sha256' AND NOT EXISTS(
   SELECT 1 FROM (SELECT a.activation_dispatch->'saved_builder_triage_preparation_history' AS h) previous
   CROSS JOIN LATERAL (SELECT previous.h->0 AS prior,previous.h->0->'return_observation' AS proof) p
   WHERE pg_catalog.jsonb_typeof(previous.h)='array' AND pg_catalog.jsonb_array_length(previous.h)=1
    AND p.proof @> pg_catalog.jsonb_build_object(
     'schema','reality-saved-builder-preparation-rejection-v1','status','EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH',
     'prior_request_id',a.request_id,'shift_id',a.shift_id,'failure_receipt_sha256',d->>'builder_failure_receipt_sha256',
     'grant_receipt_sha256',d->>'grant_receipt_sha256','previous_network_request_id',p.prior->>'network_request_id',
     'previous_target_commit',p.prior->>'target_commit','previous_target_deployment',p.prior->>'target_deployment',
     'old_request_replay_permitted',false,'successor_packet_observed_absent',true,'release_switch_attempted',false,
     'preparation_only',true,'execution_authorized',false,'production_changed',false)
    AND p.proof->>'receipt_sha256'=marker->>'restart_reconciliation_receipt_sha256'
    AND p.proof->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((p.proof-'receipt_sha256'::text)::text,'UTF8')),'hex')
    AND p_target_commit IS DISTINCT FROM p.prior->>'target_commit'
    AND p_target_deployment IS DISTINCT FROM p.prior->>'target_deployment'
  ) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  msg:=pg_catalog.concat_ws('|',domain,p_intent,a.request_id::text,a.proposal_fingerprint,
   a.release_ref,marker->>'controller_host',d->>evidence_key,d->>'diagnostic_review_receipt_sha256',CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_incident_id' END,CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN d->>'diagnostic_evidence_sha256' END,marker->>'restart_reconciliation_receipt_sha256',p_issued_at::text);
  IF abs(extract(epoch FROM pg_catalog.clock_timestamp())-p_issued_at)>120
   OR NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',clock_timestamp(),'target_commit',p_target_commit,'target_deployment',p_target_deployment);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||pg_catalog.jsonb_build_object(marker_key,marker) WHERE request_id=a.request_id;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
   'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',d->>'source_ref','original_work_id',d->>'original_work_id',
   'target_commit',p_target_commit,'target_deployment',p_target_deployment,'target_release_ref',a.release_ref,'intent',p_intent,
   evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true,'execution_authorized',false,'production_changed',false)||CASE WHEN marker_key='claimed_activation_successor_preparation' THEN pg_catalog.jsonb_build_object('investigation_receipt_sha256',d->>'investigation_receipt_sha256') ELSE '{}'::jsonb END||CASE WHEN marker_key IN ('interruption_preparation','diagnostic_retry_preparation','saved_builder_triage_preparation','successor_gap_preparation') THEN pg_catalog.jsonb_build_object('preparation_kind',d->>'preparation_kind','diagnostic_incident_id',d->>'diagnostic_incident_id','diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256') ELSE '{}'::jsonb END
   ||CASE WHEN marker_key='successor_gap_preparation' THEN pg_catalog.jsonb_build_object(
    'continuity_root_id',d->>'continuity_root_id','continuity_head_sha256',d->>'continuity_head_sha256',
    'continuity_revision',d->'continuity_revision','qualifier_receipt_sha256',d->>'qualifier_receipt_sha256')
   ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint
  AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND provider_alias_observed_at IS NULL
  AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 is_recovery:=p_intent='RECOVER_REJECTED_DIAGNOSTIC_RELEASE';
 IF is_recovery THEN
  IF NOT reality_internal.benchmark_rejected_delivery_current_v1(a.request_id) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch->'recovery_transport';
 ELSE
  IF a.state<>'PREPARED' OR a.expires_at<=pg_catalog.clock_timestamp()
   OR p_target_commit<>a.release_sha OR p_target_deployment IS DISTINCT FROM a.runtime_scope->>'target_deployment_id'
   OR reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NULL
  THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
  marker:=a.activation_dispatch;
 END IF;
 IF marker->>'state' IS DISTINCT FROM 'QUEUED' OR marker ? 'authenticated_at'
  OR marker->>'issued_at' IS DISTINCT FROM p_issued_at::text
  OR marker->>'target_commit' IS DISTINCT FROM p_target_commit
  OR marker->>'target_deployment' IS DISTINCT FROM p_target_deployment
 THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 msg:=pg_catalog.concat_ws('|','reality:benchmark-activation-transport:v1',p_intent,a.request_id::text,a.proposal_fingerprint,p_target_commit,p_target_deployment,p_issued_at::text);
 IF NOT reality_internal.verify_benchmark_release_transport_v1(msg,p_signature) THEN RETURN pg_catalog.jsonb_build_object('status','RELEASE_TRANSPORT_UNVERIFIED');END IF;
 marker:=marker||pg_catalog.jsonb_build_object('authenticated_at',pg_catalog.clock_timestamp());
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=CASE WHEN is_recovery
  THEN activation_dispatch||pg_catalog.jsonb_build_object('recovery_transport',marker) ELSE marker END
 WHERE request_id=a.request_id;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED','request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
  'target_commit',p_target_commit,'target_deployment',p_target_deployment,'intent',p_intent,'execution_authorized',false,'production_changed',false);
END $function$
;

CREATE OR REPLACE FUNCTION reality_internal.watch_governed_wake_outbox_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE stalled reality_internal.governed_execution_wake_outbox_v1%rowtype;
        count_stalled integer:=0;
BEGIN
 -- Existing watchdog observes only expired reserved-provider worker leases.
 -- No provider mutation or new scheduled execution is introduced.
 BEGIN
  PERFORM reality_internal.reconcile_expired_provider_worker_v1(
   l.claim_id,l.claimed_at,l.lease_expires_at,l.released_at)
  FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at<=pg_catalog.clock_timestamp()
  FOR UPDATE OF l SKIP LOCKED;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'EXPIRED_PROVIDER_RESERVATION_RECONCILIATION_PENDING';
 END;
 -- The existing watchdog may requalify a durable evidence demand after
 -- expiry. It never issues a provider operation or resets a consumed event.
 BEGIN
  PERFORM reality_internal.notify_final_loop_governed_trigger_v1(d.shift_id)
  FROM (SELECT DISTINCT i.shift_id FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    AND (i.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
     OR (i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.owner_id=i.owner_id AND a.shift_id=i.shift_id AND a.state='CLAIMED_ONCE'
        AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
        AND a.runtime_scope->>'diagnostic_only'='true'
        AND a.runtime_scope->>'diagnostic_incident_id'=i.incident_id::text
        AND a.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
        AND a.provider_alias_observed_at>=a.claimed_at
        AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
        AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
         WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
    AND i.phase IN ('DETECTED','INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=i.incident_id)
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
     WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp())) d;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'RESERVED_PROVIDER_INVESTIGATION_WAKE_PENDING_DURABLE_EVIDENCE_RETAINED';
 END;
 -- Reuse the existing preparation controller for a durably observed interruption.
 BEGIN
  IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
   PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND a.runtime_scope->>'diagnostic_only'='true' AND a.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
    AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.phase='DETECTED'
      AND i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND i.source_evidence->'interrupted_operation_receipt'->>'release_claim_id'=a.claim_id::text);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'INTERRUPTION_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
 END;
 -- An eligible successor gap enters the existing signed preparation
 -- transport. The controller independently qualifies the target release.
 BEGIN
  PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id)
  FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.state='CLAIMED_ONCE' AND a.runtime_scope->>'builder_failure_triage_v1'='true'
   AND a.provider_alias_observed_at IS NOT NULL
   AND NOT (coalesce(a.activation_dispatch,'{}'::jsonb) ? 'successor_gap_preparation')
   AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
    WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.phase='DETECTED'
     AND i.investigation_attempts=0 AND i.source_evidence#>>'{maintenance_successor_gap,triage_release_claim_id}'=a.claim_id::text)
   AND reality_internal.read_benchmark_diagnostic_review_preparation_v1(a.request_id)->>'preparation_kind'
      ='EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION';
 EXCEPTION WHEN query_canceled OR OTHERS THEN
  RAISE WARNING 'EXACT_SUCCESSOR_PREPARATION_PENDING_DURABLE_INCIDENT_RETAINED';
 END;
 FOR stalled IN SELECT * FROM reality_internal.governed_execution_wake_outbox_v1
 WHERE wake_state IN ('WORKER_ALIVE','GOVERNANCE_READY','EXECUTING')
   AND dispatch_lease_expires_at<clock_timestamp()
 FOR UPDATE SKIP LOCKED LOOP
  UPDATE reality_internal.governed_execution_wake_outbox_v1
  SET wake_state='ESCALATED',updated_at=clock_timestamp()
  WHERE approval_id=stalled.approval_id;
  INSERT INTO reality_internal.governed_execution_wake_events_v1
   (approval_id,dispatch_fence,wake_state,detail)
  VALUES(stalled.approval_id,stalled.dispatch_fence,'ESCALATED',
   jsonb_build_object('reason','SIGNED_WORKER_STALLED_EFFECTS_UNKNOWN',
    'automatic_execution_retry',false));
  count_stalled:=count_stalled+1;
 END LOOP;
 IF EXISTS (SELECT 1 FROM reality_internal.governed_execution_wake_outbox_v1
   WHERE (wake_state IN ('WAKE_PENDING','RETRY_PENDING')
      AND next_attempt_at<=now())
    OR (wake_state IN ('DISPATCH_CLAIMED','DISPATCH_ACCEPTED')
      AND dispatch_lease_expires_at<=now())) THEN
  BEGIN
   PERFORM reality_internal.send_governed_wake_hint_v1('watchdog');
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'REALITY_WAKE_WATCHDOG_NOTIFICATION_FAILED_RETRY_PERSISTED';
  END;
  RETURN 'WAKE_HINT_REQUESTED_STALLED_'||count_stalled;
 END IF;
 IF count_stalled>0 THEN RETURN 'STALE_WORKERS_ESCALATED_'||count_stalled; END IF;
 RETURN 'NO_WAKE_DUE';
END $function$
;