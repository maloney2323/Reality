-- Coordinated development candidate: existing Qualifier -> existing incident ledger -> existing investigation claimant.
-- Install only with matching worker validator, independent qualification and exact benchmark authorization.
-- The old provider-reservation / suspension proof paths are unchanged. No external publication.
BEGIN;
-- A bounded evidence adapter for the EXISTING scheduled Qualifier and investigation
-- claimant. No scheduler, executor, job table, warrant, dispatch or install grant.
CREATE OR REPLACE FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id uuid)
RETURNS TABLE(owner_id uuid,shift_id uuid,evidence_key text,source_evidence jsonb)
LANGUAGE sql SECURITY INVOKER SET search_path TO '' AS $demand$
with qualified as materialized (
 select r.owner_id,p.shift_id,p.parent_original_work_id,p.source_ref,p.source_proof_sha256,p.source_head_sha,p.plan_id,
 r.reconciliation_receipt_sha256,r.reconciliation_snapshot,r.reconciliation_next_action,
 public.reality_read_current_final_loop_proof_envelope_v1(p.shift_id) as proof
 from reality_internal.owner_continuity_qualification_routes_v1 r
 join reality_internal.final_loop_pr_source_plans_v1 p on p.plan_id::text=r.reconciliation_snapshot->>'plan_id' and p.owner_id=r.owner_id and p.source_ref=r.source_ref
 join reality_internal.governed_employee_shifts_v1 s on s.shift_id=p.shift_id and s.owner_id=p.owner_id and s.plan_fingerprint=p.plan_fingerprint
 join reality_internal.governed_employee_completion_warrants_v1 w on w.shift_id=s.shift_id and w.owner_id=s.owner_id and w.plan_fingerprint=s.plan_fingerprint
 join reality_internal.riley_pr_review_originals_v1 o on o.shift_id=p.shift_id and o.owner_id=p.owner_id and o.original_work_id=p.parent_original_work_id and o.source_ref=p.source_ref and o.source_proof_sha256=p.source_proof_sha256
 join reality_internal.governed_employee_shift_steps_v1 st on st.shift_id=s.shift_id and st.source_ref=p.source_ref and st.proof_sha256=p.source_proof_sha256 and st.state='SOURCE_CHECKED'
 where (p_shift_id is null or p.shift_id=p_shift_id)
 and r.intake_family='SIGNED_SHIFT_SOURCE' and r.intake_key=p.shift_id::text||':'||st.step_index::text
 and r.reconciliation_checked_at between pg_catalog.clock_timestamp()-interval '20 minutes' and pg_catalog.clock_timestamp()+interval '1 minute'
 and r.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(r.reconciliation_snapshot::text,'UTF8')),'hex')
 and r.reconciliation_snapshot->>'schema'='reality-governed-qualifier-cross-layer-proof-v1'
 and r.reconciliation_snapshot->>'owner_id'=p.owner_id::text and r.reconciliation_snapshot->>'shift_id'=p.shift_id::text
 and r.reconciliation_snapshot->>'original_candidate_work_id'=p.parent_original_work_id and r.reconciliation_snapshot->>'source_ref'=p.source_ref
 and r.reconciliation_snapshot->>'source_head_sha'=p.source_head_sha and r.reconciliation_snapshot->>'source_proof_bound'='true'
 and r.reconciliation_snapshot->>'lineage_packet_found'='false' and r.reconciliation_snapshot->'unsatisfied_gates' ? 'SOURCE_LINEAGE_UNVERIFIED'
 -- The existing exact maintenance scope permits investigation of its own
 -- missing evidence, not execution of a customer original. Retain the
 -- previously accepted review path for other warrant modes; do not infer
 -- business acceptance or authority from the diagnostic demand.
 and (w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
      or (w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
       and r.reconciliation_snapshot->>'exact_goal_event_verified'='true'
       and r.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'))
 and r.reconciliation_snapshot->>'expected_acceptance_contract_sha256'~'^sha256:[a-f0-9]{64}$'
 and r.reconciliation_snapshot->>'expected_acceptance_contract_sha256'=
     reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id)
 and r.reconciliation_snapshot->>'warrant_mode'=w.mode
 and r.reconciliation_snapshot->>'original_final_receipt_verified'='false' and r.reconciliation_snapshot->>'execution_authorized'='false'
 and r.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY' and r.reconciliation_snapshot->>'next_action'=r.reconciliation_next_action
 and s.authorized_at is not null and s.closed_at is null and s.planned_start_at<=pg_catalog.clock_timestamp() and s.planned_end_at>pg_catalog.clock_timestamp()
 and s.status in ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK') and w.state='ACTIVE' and w.authorized_at is not null
 and exists(select 1 from pg_catalog.jsonb_array_elements(w.source_scope) z where z->>'source_ref'=p.source_ref and z->>'step_index'=st.step_index::text)
 and o.phase='BLOCKED' and o.attempts=0 and o.model_response_id is null and o.review_body is null and o.provider_comment_id is null and o.settlement_receipt_id is null
), ready as materialized (
 select q.* from qualified q where q.proof->>'status'='FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
 and q.proof->>'owner_id'=q.owner_id::text and q.proof->>'shift_id'=q.shift_id::text
 and q.proof->>'independent_owner_scope_verified'='true' and q.proof->>'execution_authorized'='false'
 and q.proof->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$' and q.proof->>'revision'~'^[1-9][0-9]*$'
 and exists(select 1 from pg_catalog.jsonb_array_elements(q.proof->'jobs') j where j->>'source_ref'=q.source_ref and j->>'original_work_id'=q.parent_original_work_id and j->>'source_proof_sha256'=q.source_proof_sha256 and j->>'independent_source_proof_verified'='true' and j->>'source_phase'='BLOCKED')
), identity as (
 select q.*,pg_catalog.jsonb_build_object(
 'owner_id',q.owner_id,'shift_id',q.shift_id,'original_work_id',q.parent_original_work_id,'source_ref',q.source_ref,'plan_id',q.plan_id,
 'source_proof_sha256',q.source_proof_sha256,'source_head_sha',q.source_head_sha,
 'continuity_root_id',q.proof->>'continuity_root_id','continuity_head_sha256',q.proof->>'continuity_head_sha256','continuity_revision',q.proof->>'revision',
 'acceptance_contract_sha256',q.reconciliation_snapshot->>'expected_acceptance_contract_sha256',
 'blocker_code','QUALIFIER_SOURCE_LINEAGE_CONNECTION_UNVERIFIED'
 ) as binding, public.reality_read_final_loop_shared_continuity_guard_v1(q.shift_id) as guard
 from ready q
), evidence as (
 select a.owner_id,a.shift_id,pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a.binding::text,'UTF8')),'hex') as evidence_key,
 a.binding||pg_catalog.jsonb_build_object(
 'schema','reality-qualifier-architecture-blocker-v1',
 'qualifier_receipt_sha256',a.reconciliation_receipt_sha256,
 'unresolved_proof_gates',a.reconciliation_snapshot->'unsatisfied_gates',
 'diagnostic_scope',case when a.reconciliation_snapshot->>'warrant_mode'='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   then 'EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY' else 'EXISTING_ACCEPTED_REVIEW_INVESTIGATION_ONLY' end,
 'exact_goal_event_verified',a.reconciliation_snapshot->'exact_goal_event_verified',
 'exact_acceptance_approval_verified',a.reconciliation_snapshot->'exact_acceptance_approval_verified',
 'next_qualified_action',a.reconciliation_next_action,
 'required_capability_review','REUSE_CONNECT_ACTIVATE_OR_REPAIR_BEFORE_BUILD',
 'investigation_only',true,'root_cause_verified',false,'replay_authorized',false,
 'original_job_completed',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false,
 'signal_origin_anchor',case when a.guard->>'first_signal_anchor_verified'='true'
 and a.guard->>'owner_id'=a.owner_id::text and a.guard->>'shift_id'=a.shift_id::text
 and a.guard->>'continuity_root_id'=a.proof->>'continuity_root_id'
 and a.guard->>'continuity_head_sha256'=a.proof->>'continuity_head_sha256'
 and a.guard->>'revision'=a.proof->>'revision' and a.guard->>'execution_authorized'='false'
 then a.guard->'shift_signal_anchor' else null end,
 'signal_integrity_state','INDETERMINATE_MISSING_EVIDENCE',
 'raw_original_intent_preserved',null
 ) as source_evidence from identity a
) select e.owner_id,e.shift_id,e.evidence_key,e.source_evidence from evidence e
 UNION ALL
 SELECT i.owner_id,i.shift_id,i.evidence_key,i.source_evidence
 FROM evidence e
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=e.owner_id AND i.shift_id=e.shift_id
  AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND i.source_evidence->>'schema'='reality-qualifier-architecture-blocker-v1'
  AND i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
  AND i.source_evidence->>'prior_qualified_demand_key'=e.evidence_key
  AND i.source_evidence->>'original_work_id'=e.source_evidence->>'original_work_id'
  AND i.source_evidence->>'source_ref'=e.source_evidence->>'source_ref'
  AND i.source_evidence->>'source_head_sha'=e.source_evidence->>'source_head_sha'
  AND i.source_evidence->>'continuity_root_id'=e.source_evidence->>'continuity_root_id'
  AND i.source_evidence->>'continuity_head_sha256'=e.source_evidence->>'continuity_head_sha256'
  AND i.source_evidence->>'continuity_revision'=e.source_evidence->>'continuity_revision'
  AND i.source_evidence->>'qualifier_receipt_sha256'=e.source_evidence->>'qualifier_receipt_sha256'
  AND i.source_evidence @> '{"investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","provider_outcome_verified":false,"provider_nonexecution_verified":false,"prior_attempt_cannot_commit":false,"new_attempt_authorized":false,"replay_authorized":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
 JOIN reality_internal.signed_worker_actual_runs_v1 run
  ON run.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
  AND run.status='FAILED' AND run.finished_at IS NOT NULL
  AND run.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
  AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex')
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=run.run_id
  AND w.owner_id=i.owner_id AND w.shift_id=i.shift_id AND w.worker_lease_id=i.source_claim_id
  AND w.release_receipt_sha256=run.interrupted_evidence_failure_v1->>'release_receipt_sha256'
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=run.run_id
  AND ev.event_id::text=run.interrupted_evidence_failure_v1->>'event_id'
  AND ev.event_causality_sha256=run.interrupted_evidence_failure_v1->>'event_causality_sha256'
  AND ev.owner_id=i.owner_id AND ev.shift_id=i.shift_id AND ev.release_continuation_claim_id=w.release_claim_id
  AND ev.original_work_id=e.source_evidence->>'original_work_id' AND ev.source_ref=e.source_evidence->>'source_ref'
 -- An expired acknowledgement of an observed diagnostic is still incident
 -- history. Its already recorded investigation must advance to review, not
 -- spawn a duplicate investigation and displace the same original.
 WHERE NOT (ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND ev.state='SHADOW_OBSERVED'
  AND run.interrupted_evidence_failure_v1 @> pg_catalog.jsonb_build_object(
   'event_state','SHADOW_OBSERVED','source_receipt_sha256',ev.source_receipt_sha256,
   'previous_receipt_sha256',ev.previous_receipt_sha256,'release_claim_id',w.release_claim_id,
   'lease_claim_id',w.worker_lease_id,'provider_outcome_verified',false,'replay_authorized',false,
   'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false)
  AND (run.interrupted_evidence_failure_v1->>'lease_expires_at')::timestamptz>=ev.observed_at
  AND (run.interrupted_evidence_failure_v1->>'lease_expires_at')::timestamptz<=run.finished_at
  AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 observed_i
   WHERE observed_i.owner_id=ev.owner_id AND observed_i.shift_id=ev.shift_id
    AND observed_i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    AND observed_i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
    AND observed_i.evidence_sha256=ev.source_receipt_sha256
    AND observed_i.source_evidence->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256
    AND observed_i.investigated_at<=ev.observed_at
    AND observed_i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(observed_i.source_evidence::text,'UTF8')),'hex')
    AND observed_i.investigation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     pg_catalog.jsonb_build_object('owner_id',observed_i.owner_id,'incident_id',observed_i.incident_id,
      'evidence_sha256',observed_i.evidence_sha256,'model_response_id',observed_i.model_response_id,
      'assigned_employee',observed_i.assigned_employee,'reviewer',observed_i.independent_reviewer,
      'diagnosis',observed_i.diagnosis,'proposed_upgrade',observed_i.proposed_upgrade,
      'required_independent_test',observed_i.independent_test_requirement,'limitations',observed_i.limitations,
      'new_original_jobs_created',0,'installation_authorized',false)::text,'UTF8')),'hex'))
  AND 'REQUALIFY_EXISTING_CONTINUITY_SOURCE'=ANY(w.registered_capabilities));
$demand$;
REVOKE ALL ON FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(uuid) TO postgres,service_role;

-- Existing exact incident and fresh qualifier demand are the only diagnostic
-- release input. This projection is not a claim or a completed handoff.
CREATE OR REPLACE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(p_shift_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $diagnostic$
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
   'production_changed',false,'signal_integrity_state','INDETERMINATE_MISSING_EVIDENCE')) -> 0
 INTO n,result
 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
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
END $diagnostic$;
REVOKE ALL ON FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(uuid) TO service_role;

-- A distinct evidence-only event type on the SAME Continuity inbox. This
-- cannot be consumed as an ordinary resume or a verified execution receipt.
ALTER TABLE reality_internal.final_loop_resume_conditions_v1 DROP CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check;
ALTER TABLE reality_internal.final_loop_resume_conditions_v1 ADD CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check
 CHECK(condition_kind IN ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
 'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION','QUALIFIER_DIAGNOSTIC_DEMAND'));
ALTER TABLE reality_internal.final_loop_resume_events_v1 DROP CONSTRAINT final_loop_resume_events_v1_signal_kind_check;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD CONSTRAINT final_loop_resume_events_v1_signal_kind_check
 CHECK(signal_kind IN ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
 'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION','QUALIFIER_DIAGNOSTIC_DEMAND'));

CREATE OR REPLACE FUNCTION reality_internal.read_qualifier_diagnostic_release_v1(p_release_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $diagnostic_release$
DECLARE a record; d jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_release_claim IS NULL THEN RETURN NULL;END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.claim_id=p_release_claim AND r.state='CLAIMED_ONCE'
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.runtime_scope->>'diagnostic_only'='true'
  AND r.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND r.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND r.release_sha~'^[a-f0-9]{40}$'
  AND r.runtime_scope->>'release_sha'=r.release_sha
  AND r.runtime_scope->>'release_ref'=r.release_ref
  AND r.runtime_scope->>'owner_id'=r.owner_id::text
  AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND r.runtime_scope->>'capability_key'=r.capability_key
  AND r.scheduled_alias=r.runtime_scope->>'scheduled_alias'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
  AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
  AND r.runtime_scope->>'runtime_same_shift_verified'='true'
  AND r.runtime_scope->>'independent_qualification_branch_verified'='true'
  AND r.runtime_scope->>'independent_gateway_ci_verified'='true'
  AND r.runtime_scope->>'child_execution_enabled'='false'
  AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'plan_fingerprint',a.runtime_scope->>'plan_fingerprint','continuity_root_id',a.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',a.runtime_scope->'continuity_revision',
  'qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('release_claim_id',a.claim_id,'release_sha',a.release_sha,'release_ref',a.release_ref);
END $diagnostic_release$;
REVOKE ALL ON FUNCTION reality_internal.read_qualifier_diagnostic_release_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_qualifier_diagnostic_release_v1(uuid) TO postgres,service_role;

-- Exact terminal diagnostic claim recovery; this is not provider replay.
CREATE OR REPLACE FUNCTION reality_internal.read_failed_qualifier_diagnostic_retry_v1(p_release_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $failed_diagnostic_retry$
DECLARE n integer; proof jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_release_claim IS NULL THEN RETURN NULL;END IF;
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-failed-qualifier-diagnostic-retry-v1','owner_id',e.owner_id,'shift_id',e.shift_id,
  'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
  'failed_event_id',e.event_id,'failed_worker_run_id',r.run_id,'failed_release_claim_id',a.claim_id,'failed_release_sha',a.release_sha,
  'failed_event_causality_sha256',e.event_causality_sha256,'failed_release_receipt_sha256',w.release_receipt_sha256,
  'failed_worker_lease_id',l.claim_id,'failed_worker_finished_at',r.finished_at,'failed_worker_lease_released_at',l.released_at,
  'attempts_used',i.investigation_attempts,'remaining_investigation_attempts',3-i.investigation_attempts,
  'last_investigation_failure',i.investigation_failure_history->-1,
  'diagnostic_only',true,'investigation_claim_observed_absent',false,'investigation_receipt_absent',true,
  'provider_outcome_verified',false,'provider_nonexecution_verified',false,'new_attempt_authorized',false,
  'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,proof
 FROM reality_internal.governed_worker_release_approvals_v1 a
 JOIN reality_internal.final_loop_resume_events_v1 e ON e.release_continuation_claim_id=a.claim_id
  AND e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=a.runtime_scope->>'original_work_id'
  AND e.source_ref=a.runtime_scope->>'source_ref' AND e.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
  AND e.continuity_revision::text=a.runtime_scope->>'continuity_revision'
  AND e.source_receipt_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
  AND e.previous_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
  AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.signal_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
  AND e.state='SHADOW_PENDING' AND e.observed_at IS NULL AND e.governed_wake_request_id IS NOT NULL
  AND e.predispatch_delivery_recovery_receipt IS NULL AND e.event_causality_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
  AND i.owner_id=e.owner_id AND i.shift_id=e.shift_id AND i.evidence_sha256=e.source_receipt_sha256
  AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND i.phase='BLOCKED_NEEDS_EVIDENCE'
  AND i.investigation_attempts BETWEEN 1 AND 2 AND i.investigation_lease_id IS NOT NULL
  AND i.investigation_receipt_sha256 IS NULL AND i.next_investigation_at<=pg_catalog.clock_timestamp()
  AND i.source_evidence @> '{"schema":"reality-qualifier-architecture-blocker-v1","investigation_only":true,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
  AND i.source_evidence->>'owner_id'=e.owner_id::text AND i.source_evidence->>'shift_id'=e.shift_id::text
  AND i.source_evidence->>'original_work_id'=e.original_work_id AND i.source_evidence->>'source_ref'=e.source_ref
  AND i.source_evidence->>'continuity_head_sha256'=e.continuity_head_sha256
  AND i.source_evidence->>'continuity_revision'=e.continuity_revision::text
  AND i.source_evidence->>'qualifier_receipt_sha256'=e.previous_receipt_sha256
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  AND CASE WHEN pg_catalog.jsonb_typeof(i.investigation_failure_history)='array'
   THEN pg_catalog.jsonb_array_length(i.investigation_failure_history)=i.investigation_attempts ELSE false END
  AND i.investigation_failure_history->-1->>'attempt'=i.investigation_attempts::text
  AND i.investigation_failure_history->-1->>'lease_id'=i.investigation_lease_id::text
  AND i.investigation_failure_history->-1->>'failure_reason'~'^[A-Z][A-Z0-9_]{4,110}$'
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=e.governed_wake_worker_run_id
  AND r.status='FAILED' AND r.worker_stage='EXACT_QUALIFIER_DIAGNOSTIC_INVESTIGATION'
  AND r.started_at>=e.governed_wake_queued_at AND r.finished_at>=r.started_at
  AND i.investigation_claimed_at BETWEEN r.started_at AND r.finished_at
  AND (i.investigation_failure_history->-1->>'failed_at')::timestamptz>=i.investigation_claimed_at
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
  AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=a.claim_id
  AND w.running_release_sha=a.release_sha AND w.operating_lane='NORMAL_SIGNED_SHIFT'
  AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker'
  AND l.released_at>=r.finished_at AND l.lease_expires_at<=pg_catalog.clock_timestamp()
 WHERE a.claim_id=p_release_claim AND a.state='CLAIMED_ONCE'
  AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND a.provider_alias_observed_at>=a.claimed_at
  AND a.runtime_scope @> '{"diagnostic_only":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND a.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND a.runtime_scope->>'diagnostic_review_receipt_sha256' IS NULL
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 t WHERE t.worker_run_id=r.run_id)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
   WHERE c.claimant_worker_run_id=r.run_id OR c.canonical_verify_invocation_run_id=r.run_id OR c.independent_verifier_run_id=r.run_id)
  AND (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 prior
   WHERE prior.owner_id=e.owner_id AND prior.shift_id=e.shift_id AND prior.original_work_id=e.original_work_id
    AND prior.signal_kind=e.signal_kind AND prior.source_receipt_sha256=e.source_receipt_sha256)<3
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 prior
   WHERE prior.owner_id=e.owner_id AND prior.shift_id=e.shift_id AND prior.original_work_id=e.original_work_id
    AND prior.signal_kind=e.signal_kind AND prior.source_receipt_sha256=e.source_receipt_sha256
    AND prior.event_id<>e.event_id AND prior.state<>'SHADOW_STALE');
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN proof||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex'));
END $failed_diagnostic_retry$;
REVOKE ALL ON FUNCTION reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid) TO postgres,service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_qualifier_diagnostic_event_v1(p_release_claim uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $stage_diagnostic$
DECLARE d jsonb; fresh uuid; causal text; prev text; receipt text; sh uuid; own uuid; rev bigint;
 predecessor record; return_evidence jsonb; return_digest text; transport_preclaim boolean:=false; failed_retry jsonb;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 d:=reality_internal.read_qualifier_diagnostic_release_v1(p_release_claim);
 IF d IS NULL THEN RETURN NULL;END IF;
 sh:=(d->>'shift_id')::uuid;own:=(d->>'owner_id')::uuid;rev:=(d->>'continuity_revision')::bigint;
 prev:=d->>'qualifier_receipt_sha256';receipt:=d->>'diagnostic_evidence_sha256';
 IF prev IS NULL OR receipt IS NULL OR prev=receipt THEN RETURN NULL;END IF;
 -- Preserve the consumed delivery. A different independently qualified
 -- release may stage ONE successor for the same diagnostic evidence only
 -- when the previous run demonstrably never claimed the investigation.
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.owner_id=own AND e.shift_id=sh AND e.original_work_id=d->>'original_work_id'
  AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.source_receipt_sha256=receipt)
 THEN
  SELECT e.event_id INTO fresh FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.owner_id=own AND e.shift_id=sh AND e.original_work_id=d->>'original_work_id'
   AND e.source_ref=d->>'source_ref' AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
   AND e.source_receipt_sha256=receipt AND e.previous_receipt_sha256=prev
   AND e.release_continuation_claim_id=p_release_claim AND e.state='SHADOW_PENDING'
   AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL;
  IF fresh IS NOT NULL THEN RETURN fresh; END IF;
  -- No reset of nonce, attempt count, incident evidence or prior claim.
  -- Unknown post-claim effects, unchanged candidates and exhausted bounds hold.
  SELECT e.event_id,e.event_causality_sha256,r.run_id,r.finished_at,
   oldrel.release_sha,oldrel.claim_id,e.governed_wake_request_id,
   w.release_receipt_sha256 INTO predecessor
  FROM reality_internal.final_loop_resume_events_v1 e
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=e.governed_wake_worker_run_id
   AND r.status='FAILED' AND r.worker_stage='EXACT_QUALIFIER_DIAGNOSTIC_INVESTIGATION'
   AND r.finished_at IS NOT NULL AND r.started_at>=e.governed_wake_queued_at
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
   AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
   AND w.release_claim_id=e.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
   AND l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at>=r.finished_at AND l.lease_expires_at<=pg_catalog.clock_timestamp()
  JOIN reality_internal.governed_worker_release_approvals_v1 oldrel ON oldrel.claim_id=w.release_claim_id
   AND oldrel.owner_id=e.owner_id AND oldrel.shift_id=e.shift_id AND oldrel.release_sha=w.running_release_sha
   AND oldrel.state='CLAIMED_ONCE' AND oldrel.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
   AND oldrel.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
   AND oldrel.runtime_scope->>'diagnostic_evidence_sha256'=receipt
  JOIN reality_internal.governed_worker_release_approvals_v1 newrel ON newrel.claim_id=p_release_claim
   AND newrel.owner_id=e.owner_id AND newrel.shift_id=e.shift_id AND newrel.release_sha<>oldrel.release_sha
   AND newrel.prepared_at>r.finished_at AND newrel.provider_alias_observed_at>=newrel.claimed_at
   AND newrel.independent_ci_run_id IS NOT NULL
   AND newrel.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i
   ON i.incident_id=(d->>'diagnostic_incident_id')::uuid AND i.owner_id=e.owner_id AND i.shift_id=e.shift_id
   AND i.evidence_sha256=receipt AND i.phase='DETECTED' AND i.investigation_attempts=0
   AND i.investigation_lease_id IS NULL AND i.investigation_receipt_sha256 IS NULL
  WHERE e.owner_id=own AND e.shift_id=sh AND e.original_work_id=d->>'original_work_id'
   AND e.source_ref=d->>'source_ref' AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
   AND e.source_receipt_sha256=receipt AND e.previous_receipt_sha256=prev
   AND e.continuity_head_sha256=d->>'continuity_head_sha256' AND e.continuity_revision=rev
   AND e.state='SHADOW_PENDING' AND e.observed_at IS NULL AND e.governed_wake_request_id IS NOT NULL
   AND e.release_continuation_claim_id<>p_release_claim
   AND e.predispatch_delivery_recovery_receipt IS NULL
   AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 prior
    WHERE prior.owner_id=own AND prior.shift_id=sh AND prior.original_work_id=e.original_work_id
    AND prior.signal_kind=e.signal_kind AND prior.source_receipt_sha256=receipt AND prior.event_id<>e.event_id)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 t WHERE t.worker_run_id=r.run_id)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
    WHERE c.claimant_worker_run_id=r.run_id OR c.canonical_verify_invocation_run_id=r.run_id OR c.independent_verifier_run_id=r.run_id)
  FOR UPDATE OF e,i;
  IF NOT FOUND THEN
   -- An already claimed but failed diagnostic has a separate proof path.
   SELECT e.event_id,e.event_causality_sha256,r.run_id,r.finished_at,
    oldrel.release_sha,oldrel.claim_id,e.governed_wake_request_id,w.release_receipt_sha256,
    p.value AS retry_proof INTO predecessor
   FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.governed_worker_release_approvals_v1 oldrel ON oldrel.claim_id=e.release_continuation_claim_id
   JOIN reality_internal.governed_worker_release_approvals_v1 newrel ON newrel.claim_id=p_release_claim
    AND newrel.owner_id=e.owner_id AND newrel.shift_id=e.shift_id AND newrel.release_sha<>oldrel.release_sha
    AND newrel.previous_release_sha=oldrel.release_sha AND newrel.previous_release_ref=oldrel.release_ref
    AND newrel.scheduled_alias=oldrel.scheduled_alias AND newrel.state='CLAIMED_ONCE'
    AND newrel.provider_alias_observed_at>=newrel.claimed_at
    AND newrel.provider_alias_observed_deployment_id=newrel.runtime_scope->>'target_deployment_id'
    AND newrel.runtime_scope->>'rollback_previous_deployment_id'=oldrel.provider_alias_observed_deployment_id
    AND newrel.independent_ci_run_id>0 AND newrel.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=e.governed_wake_worker_run_id
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id AND w.release_claim_id=oldrel.claim_id
   JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.incident_id::text=d->>'diagnostic_incident_id'
    AND i.owner_id=e.owner_id AND i.shift_id=e.shift_id AND i.evidence_sha256=receipt
   CROSS JOIN LATERAL (SELECT reality_internal.read_failed_qualifier_diagnostic_retry_v1(oldrel.claim_id) AS value) p
   WHERE e.owner_id=own AND e.shift_id=sh AND e.original_work_id=d->>'original_work_id'
    AND e.source_ref=d->>'source_ref' AND e.continuity_head_sha256=d->>'continuity_head_sha256' AND e.continuity_revision=rev
    AND e.source_receipt_sha256=receipt AND e.previous_receipt_sha256=prev
    AND p.value->>'failed_event_id'=e.event_id::text AND p.value->>'diagnostic_incident_id'=i.incident_id::text
    AND p.value->>'diagnostic_evidence_sha256'=receipt AND p.value->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND newrel.prepared_at>(p.value->'last_investigation_failure'->>'failed_at')::timestamptz
    AND oldrel.activation_dispatch->'diagnostic_retry_preparation' @> pg_catalog.jsonb_build_object(
     'state','QUEUED','preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY','target_commit',newrel.release_sha,
     'target_deployment',newrel.runtime_scope->>'target_deployment_id','diagnostic_incident_id',i.incident_id,
     'diagnostic_evidence_sha256',receipt,'retry_receipt_sha256',p.value->>'receipt_sha256',
     'execution_authorized',false,'production_changed',false)
    AND oldrel.activation_dispatch->'diagnostic_retry_preparation'->>'authenticated_at' IS NOT NULL
    AND (oldrel.activation_dispatch->'diagnostic_retry_preparation'->>'authenticated_at')::timestamptz<=newrel.prepared_at
   FOR UPDATE OF e,i;
   IF FOUND THEN failed_retry:=predecessor.retry_proof;END IF;
  END IF;
  IF predecessor.event_id IS NULL THEN
   -- An expired, unclaimed diagnostic event is fenced against a late claim.
   -- Preserve transport evidence; a 503 does not establish an external effect.
   SELECT e.event_id,e.event_causality_sha256,NULL::uuid AS run_id,h.created AS finished_at,
    oldrel.release_sha,oldrel.claim_id,e.governed_wake_request_id,NULL::text AS release_receipt_sha256
   INTO predecessor
   FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.governed_worker_release_approvals_v1 oldrel ON oldrel.claim_id=e.release_continuation_claim_id
    AND oldrel.owner_id=e.owner_id AND oldrel.shift_id=e.shift_id AND oldrel.state='CLAIMED_ONCE'
    AND oldrel.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND oldrel.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
    AND oldrel.runtime_scope->>'diagnostic_evidence_sha256'=receipt
    AND oldrel.provider_alias_observed_at>=oldrel.claimed_at
   JOIN net._http_response h ON h.id=e.governed_wake_request_id
    AND h.status_code=503 AND h.timed_out IS FALSE AND h.error_msg IS NULL
    AND h.created>=e.governed_wake_queued_at AND h.created<=e.governed_wake_queued_at+interval '2 minutes'
    AND CASE WHEN h.content IS JSON THEN h.content::jsonb @>
      '{"ok":false,"error":"SHIFT_WORKER_PROVIDER_OR_DATABASE_UNVERIFIED","work_completed":false,"production_changed":false,"installation_authorized":false,"registered_capability_checkpoint":null}'::jsonb ELSE false END
   JOIN reality_internal.governed_worker_release_approvals_v1 newrel ON newrel.claim_id=p_release_claim
    AND newrel.owner_id=e.owner_id AND newrel.shift_id=e.shift_id AND newrel.release_sha<>oldrel.release_sha
    AND newrel.prepared_at>h.created AND newrel.provider_alias_observed_at>=newrel.claimed_at
    AND newrel.independent_ci_run_id IS NOT NULL AND newrel.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
   JOIN reality_internal.owner_shift_continuity_incidents_v1 i
    ON i.incident_id=(d->>'diagnostic_incident_id')::uuid AND i.owner_id=e.owner_id AND i.shift_id=e.shift_id
    AND i.evidence_sha256=receipt AND i.phase='DETECTED' AND i.investigation_attempts=0
    AND i.investigation_lease_id IS NULL AND i.investigation_receipt_sha256 IS NULL
   WHERE e.owner_id=own AND e.shift_id=sh AND e.original_work_id=d->>'original_work_id'
    AND e.source_ref=d->>'source_ref' AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
    AND e.source_receipt_sha256=receipt AND e.previous_receipt_sha256=prev
    AND e.continuity_head_sha256=d->>'continuity_head_sha256' AND e.continuity_revision=rev
    AND e.state='SHADOW_PENDING' AND e.observed_at IS NULL AND e.governed_wake_request_id IS NOT NULL
    AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at<=pg_catalog.clock_timestamp()-interval '5 minutes'
    AND e.release_continuation_claim_id<>p_release_claim AND e.predispatch_delivery_recovery_receipt IS NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
      WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
       AND l.lease_expires_at>pg_catalog.clock_timestamp())
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
      WHERE w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id)
    AND (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 prior
      WHERE prior.owner_id=own AND prior.shift_id=sh AND prior.original_work_id=e.original_work_id
       AND prior.signal_kind=e.signal_kind AND prior.source_receipt_sha256=receipt)<3
    AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 prior
      WHERE prior.owner_id=own AND prior.shift_id=sh AND prior.original_work_id=e.original_work_id
       AND prior.signal_kind=e.signal_kind AND prior.source_receipt_sha256=receipt
       AND prior.event_id<>e.event_id AND prior.state<>'SHADOW_STALE')
   FOR UPDATE OF e,i;
   IF NOT FOUND THEN RETURN NULL;END IF;
   transport_preclaim:=true;
  END IF;
  -- A receipt records the exact interrupted attempt, not proof of repair.
  return_evidence:=pg_catalog.jsonb_build_object(
   'schema','reality-diagnostic-preclaim-delivery-recovery-v1','event_id',predecessor.event_id,
   'event_causality_sha256',predecessor.event_causality_sha256,'owner_id',own,'shift_id',sh,
   'original_work_id',d->>'original_work_id','source_ref',d->>'source_ref',
   'diagnostic_evidence_sha256',receipt,'failed_run_id',predecessor.run_id,
   'failed_finished_at',predecessor.finished_at,'previous_release_claim_id',predecessor.claim_id,
   'previous_release_sha',predecessor.release_sha,'previous_request_id',predecessor.governed_wake_request_id,
   'previous_release_receipt_sha256',predecessor.release_receipt_sha256,
   'successor_release_claim_id',p_release_claim,'successor_release_sha',d->>'release_sha',
   'investigation_claim_observed_absent',true,'new_owner_authority',false,
   'replay_authorized',false,'execution_authorized',false,'original_job_completed',false);
  IF failed_retry IS NOT NULL THEN
   return_evidence:=return_evidence||pg_catalog.jsonb_build_object(
    'schema','reality-diagnostic-failed-investigation-recovery-v1',
    'delivery_classification','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY',
    'investigation_claim_observed_absent',false,'failed_investigation_retry_receipt',failed_retry,
    'previous_attempt_count_preserved',true,'diagnostic_only',true,'provider_outcome_verified',false,
    'provider_nonexecution_verified',false,'new_attempt_authorized',false);
  END IF;
  IF transport_preclaim THEN
   return_evidence:=return_evidence||pg_catalog.jsonb_build_object(
    'delivery_classification','EXPIRED_UNCLAIMED_DIAGNOSTIC_HTTP_503',
    'provider_http_status',503,'provider_effect_verified',false,
    'canonical_investigation_claim_absent',true,'previous_nonce_expired',true);
  END IF;
  return_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(return_evidence::text,'UTF8')),'hex');
 END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1(shift_id,owner_id,original_work_id,source_ref,condition_kind,
 subscribed_receipt_sha256,continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition,state)
 VALUES(sh,own,d->>'original_work_id',d->>'source_ref','QUALIFIER_DIAGNOSTIC_DEMAND',
 prev,d->>'continuity_head_sha256',rev,'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY',
 pg_catalog.jsonb_build_array('SOURCE_LINEAGE_UNVERIFIED'),'RECOVER','SUSPENDED') ON CONFLICT DO NOTHING;
 -- Rebind the existing subscription only for a newly authenticated
 -- interruption successor. The prior observed event retains its original
 -- qualification receipt; the failed attempt remains fenced and unchanged.
 IF return_digest IS NULL AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
  WHERE c.owner_id=own AND c.shift_id=sh AND c.original_work_id=d->>'original_work_id'
   AND c.source_ref=d->>'source_ref' AND c.condition_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
   AND c.continuity_head_sha256=d->>'continuity_head_sha256' AND c.continuity_revision=rev
   AND c.state='SUSPENDED' AND c.subscribed_receipt_sha256<>prev)
 AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
  WHERE ev.owner_id=own AND ev.shift_id=sh AND ev.original_work_id=d->>'original_work_id'
   AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND ev.source_receipt_sha256=receipt) THEN
  UPDATE reality_internal.final_loop_resume_conditions_v1 c
  SET subscribed_receipt_sha256=prev
  WHERE c.owner_id=own AND c.shift_id=sh AND c.original_work_id=d->>'original_work_id'
   AND c.source_ref=d->>'source_ref' AND c.condition_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
   AND c.continuity_head_sha256=d->>'continuity_head_sha256' AND c.continuity_revision=rev
   AND c.state='SUSPENDED' AND c.next_qualified_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
   AND c.subscribed_receipt_sha256<>prev
   AND EXISTS(
    SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newrel
    JOIN reality_internal.governed_worker_release_approvals_v1 oldrel
     ON oldrel.owner_id=newrel.owner_id AND oldrel.shift_id=newrel.shift_id
     AND oldrel.release_sha=newrel.previous_release_sha AND oldrel.release_ref=newrel.previous_release_ref
     AND oldrel.scheduled_alias=newrel.scheduled_alias
     AND oldrel.provider_alias_observed_at>=oldrel.claimed_at AND oldrel.provider_alias_observed_at<newrel.prepared_at
     AND oldrel.provider_alias_observed_deployment_id=newrel.runtime_scope->>'rollback_previous_deployment_id'
     AND oldrel.state='CLAIMED_ONCE' AND oldrel.capability_key=newrel.capability_key
    JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=own AND i.shift_id=sh
     AND i.incident_id::text=d->>'diagnostic_incident_id' AND i.evidence_sha256=receipt
     AND i.phase='DETECTED' AND i.investigation_attempts=0
     AND i.investigation_lease_id IS NULL AND i.investigation_receipt_sha256 IS NULL
     AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id::text=i.source_evidence->'interrupted_operation_receipt'->>'run_id'
     AND r.status='FAILED' AND r.finished_at IS NOT NULL
     AND r.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=r.run_id
     AND wake.owner_id=own AND wake.shift_id=sh AND wake.release_claim_id=oldrel.claim_id
     AND wake.running_release_sha=oldrel.release_sha AND wake.release_receipt_sha256=r.interrupted_evidence_failure_v1->>'release_receipt_sha256'
    JOIN reality_internal.final_loop_resume_events_v1 prior
     ON prior.owner_id=own AND prior.shift_id=sh AND prior.original_work_id=c.original_work_id
     AND prior.source_ref=c.source_ref AND prior.continuity_head_sha256=c.continuity_head_sha256
     AND prior.continuity_revision=c.continuity_revision AND prior.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
     AND prior.previous_receipt_sha256=c.subscribed_receipt_sha256
     AND prior.source_receipt_sha256=oldrel.runtime_scope->>'diagnostic_evidence_sha256'
     AND prior.state='SHADOW_OBSERVED'
    WHERE newrel.claim_id=p_release_claim AND newrel.owner_id=own AND newrel.shift_id=sh
     AND newrel.state='CLAIMED_ONCE' AND newrel.provider_alias_observed_at>=newrel.claimed_at
     AND newrel.provider_alias_observed_deployment_id=newrel.runtime_scope->>'target_deployment_id'
     AND newrel.runtime_scope->>'diagnostic_incident_id'=d->>'diagnostic_incident_id'
     AND newrel.runtime_scope->>'diagnostic_evidence_sha256'=receipt
     AND oldrel.runtime_scope->>'original_work_id'=c.original_work_id AND oldrel.runtime_scope->>'source_ref'=c.source_ref
     AND oldrel.runtime_scope->>'continuity_head_sha256'=c.continuity_head_sha256
     AND oldrel.runtime_scope->>'continuity_revision'=rev::text
     AND oldrel.runtime_scope->>'diagnostic_incident_id'<>d->>'diagnostic_incident_id'
     AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","replay_authorized":false,"execution_authorized":false}'::jsonb
     AND i.source_evidence->>'original_work_id'=c.original_work_id AND i.source_evidence->>'source_ref'=c.source_ref
     AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
     AND r.interrupted_evidence_failure_v1->>'release_claim_id'=oldrel.claim_id::text
     AND r.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.interrupted_evidence_failure_v1-'receipt_sha256'::text)::text,'UTF8')),'hex')
     AND oldrel.activation_dispatch->'interruption_preparation' @> pg_catalog.jsonb_build_object(
      'state','QUEUED','preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR','target_commit',newrel.release_sha,
      'target_deployment',newrel.runtime_scope->>'target_deployment_id','diagnostic_incident_id',i.incident_id,
      'diagnostic_evidence_sha256',receipt,'interruption_receipt_sha256',r.interrupted_evidence_failure_v1->>'receipt_sha256',
      'execution_authorized',false,'production_changed',false)
     AND oldrel.activation_dispatch->'interruption_preparation'->>'authenticated_at' IS NOT NULL
     AND (oldrel.activation_dispatch->'interruption_preparation'->>'authenticated_at')::timestamptz<=newrel.prepared_at
   );
 END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
  WHERE c.owner_id=own AND c.shift_id=sh AND c.original_work_id=d->>'original_work_id'
  AND c.source_ref=d->>'source_ref' AND c.condition_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
  AND c.subscribed_receipt_sha256=prev AND c.continuity_head_sha256=d->>'continuity_head_sha256'
  AND c.continuity_revision=rev AND c.next_qualified_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
  AND c.state='SUSPENDED') THEN RETURN NULL;END IF;
 -- Mutate the old event only after the exact subscription is rechecked.
 -- The old event and its successor are committed together or neither is.
 IF return_digest IS NOT NULL THEN
  UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_STALE',
   predispatch_delivery_recovery_receipt=return_evidence||pg_catalog.jsonb_build_object('receipt_sha256',return_digest)
  WHERE event_id=predecessor.event_id AND state='SHADOW_PENDING' AND predispatch_delivery_recovery_receipt IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'DIAGNOSTIC_PRECLAIM_RETURN_RACE';END IF;
 END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  sh::text||'|'||(d->>'original_work_id')||'|'||(d->>'continuity_head_sha256')||'|'||rev::text||'|'||prev||'|'||receipt||coalesce('|'||return_digest,''),'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
 source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
 signal_next_action,release_continuation_claim_id)
 VALUES(sh,own,d->>'original_work_id',d->>'source_ref','QUALIFIER_DIAGNOSTIC_DEMAND',receipt,prev,causal,
 d->>'continuity_head_sha256',rev,'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY',p_release_claim)
 ON CONFLICT DO NOTHING RETURNING event_id INTO fresh;
 IF return_digest IS NOT NULL AND fresh IS NULL THEN RAISE EXCEPTION 'DIAGNOSTIC_SUCCESSOR_NOT_STAGED';END IF;
 RETURN fresh;
END $stage_diagnostic$;
REVOKE ALL ON FUNCTION reality_internal.stage_qualifier_diagnostic_event_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_claim_qualifier_architecture_diagnostic_v1(p_shift_id uuid,p_worker_run_id uuid,p_event_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $claim_diagnostic$
DECLARE e record; d jsonb; i reality_internal.owner_shift_continuity_incidents_v1%ROWTYPE;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'DIAGNOSTIC_CLAIM_SERVICE_ONLY';END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id=p_worker_run_id AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.release_claim_id=ev.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
  AND 'REQUALIFY_EXISTING_CONTINUITY_SOURCE'=ANY(w.registered_capabilities)
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id AND run.status='STARTED' AND run.finished_at IS NULL
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.started_at>=l.claimed_at
 WHERE ev.shift_id=p_shift_id AND ev.event_id=p_event_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.state='SHADOW_PENDING' AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
  AND ev.signal_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
  AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
 FOR UPDATE OF ev,l,run;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  WHERE w.worker_run_id=p_worker_run_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 d:=reality_internal.read_qualifier_diagnostic_release_v1(e.release_continuation_claim_id);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object('owner_id',e.owner_id,'shift_id',e.shift_id,
  'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'qualifier_receipt_sha256',e.previous_receipt_sha256,
  'diagnostic_evidence_sha256',e.source_receipt_sha256,'diagnostic_only',true,'execution_authorized',false),false)
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 -- Compare-and-set the EXISTING incident; the immutable evidence stays intact.
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET phase='INVESTIGATION_CLAIMED',
  investigation_lease_id=pg_catalog.gen_random_uuid(),investigation_claimed_at=pg_catalog.clock_timestamp(),
  investigation_attempts=investigation_attempts+1,next_investigation_at=NULL
 WHERE incident_id=(d->>'diagnostic_incident_id')::uuid AND owner_id=e.owner_id AND shift_id=e.shift_id
  AND evidence_sha256=e.source_receipt_sha256 AND phase IN ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
  AND investigation_attempts<3 AND (next_investigation_at IS NULL OR next_investigation_at<=pg_catalog.clock_timestamp())
 RETURNING * INTO i;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
  'kind',i.kind,'source_claim_id',i.source_claim_id,'source_evidence',i.source_evidence,
  'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,'first_detected_at',i.first_detected_at,
  'investigation_attempt',i.investigation_attempts,'failed_source_ref',e.source_ref,
  'previous_failure_reason',i.limitations,'failure_history',i.investigation_failure_history,
  'diagnostic_only',true,'diagnostic_event_id',p_event_id,'diagnostic_worker_run_id',p_worker_run_id,
  'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY','model_inquiry_authorized',true,
  'new_original_jobs_created',0,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $claim_diagnostic$;
REVOKE ALL ON FUNCTION public.reality_claim_qualifier_architecture_diagnostic_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_qualifier_architecture_diagnostic_v1(uuid,uuid,uuid) TO service_role;

-- Read back the same persisted investigation receipt. This observes a
-- diagnostic result, not independently proved root cause or original settlement.
CREATE OR REPLACE FUNCTION public.reality_observe_qualifier_architecture_diagnostic_v1(
 p_shift_id uuid,p_event_id uuid,p_worker_run_id uuid,p_incident_id uuid,p_receipt_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $observe_diagnostic$
DECLARE e record; i reality_internal.owner_shift_continuity_incidents_v1%ROWTYPE; proof jsonb; computed text; n int;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'DIAGNOSTIC_OBSERVATION_SERVICE_ONLY';END IF;
 SELECT ev.*,a.runtime_scope INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id=p_worker_run_id AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.release_claim_id=ev.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_worker_release_approvals_v1 a
  ON a.claim_id=w.release_claim_id AND a.owner_id=w.owner_id AND a.shift_id=w.shift_id
  AND a.release_sha=w.running_release_sha AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.runtime_scope->>'diagnostic_only'='true' AND a.state='CLAIMED_ONCE'
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.started_at>=l.claimed_at
 WHERE ev.shift_id=p_shift_id AND ev.event_id=p_event_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.state='SHADOW_PENDING' AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
  AND ev.signal_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
  AND a.runtime_scope->>'diagnostic_incident_id'=p_incident_id::text
  AND a.runtime_scope->>'diagnostic_evidence_sha256'=ev.source_receipt_sha256
 FOR UPDATE OF ev,l,r;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','DIAGNOSTIC_EVENT_READBACK_UNVERIFIED','execution_authorized',false);END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1
 WHERE incident_id=p_incident_id AND owner_id=e.owner_id AND shift_id=e.shift_id
  AND kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND investigation_receipt_sha256=p_receipt_sha256 AND evidence_sha256=e.source_receipt_sha256
  AND source_evidence->>'schema'='reality-qualifier-architecture-blocker-v1'
  AND source_evidence->>'original_work_id'=e.original_work_id AND source_evidence->>'source_ref'=e.source_ref
  AND source_evidence->>'continuity_head_sha256'=e.continuity_head_sha256
  AND source_evidence->>'continuity_revision'=e.continuity_revision::text
  AND source_evidence->>'investigation_only'='true' AND source_evidence->>'execution_authorized'='false'
  AND source_evidence->>'replay_authorized'='false' AND source_evidence->>'original_job_completed'='false'
  AND evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(source_evidence::text,'UTF8')),'hex')
 FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','DIAGNOSTIC_RECEIPT_READBACK_UNVERIFIED','execution_authorized',false);END IF;
 proof:=pg_catalog.jsonb_build_object('owner_id',i.owner_id,'incident_id',i.incident_id,
  'evidence_sha256',i.evidence_sha256,'model_response_id',i.model_response_id,
  'assigned_employee',i.assigned_employee,'reviewer',i.independent_reviewer,
  'diagnosis',i.diagnosis,'proposed_upgrade',i.proposed_upgrade,
  'required_independent_test',i.independent_test_requirement,'limitations',i.limitations,
  'new_original_jobs_created',0,'installation_authorized',false);
 computed:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex');
 IF computed IS DISTINCT FROM p_receipt_sha256 THEN RETURN pg_catalog.jsonb_build_object('status','DIAGNOSTIC_RECEIPT_HASH_MISMATCH','execution_authorized',false);END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  WHERE w.worker_run_id=p_worker_run_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RETURN pg_catalog.jsonb_build_object('status','DIAGNOSTIC_WORKER_LEASE_EXPIRED_RECONCILE_ONLY','execution_authorized',false);END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_worker_run_id;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'DIAGNOSTIC_OBSERVATION_CAS_FAILED';END IF;
 RETURN pg_catalog.jsonb_build_object('status','DIAGNOSTIC_INVESTIGATION_RECEIPT_READ_BACK_ORIGINAL_OPEN',
  'event_id',p_event_id,'worker_run_id',p_worker_run_id,'incident_id',p_incident_id,
  'investigation_receipt_sha256',computed,'independent_root_cause_verified',false,
  'independent_review_required',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false);
END $observe_diagnostic$;
REVOKE ALL ON FUNCTION public.reality_observe_qualifier_architecture_diagnostic_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_observe_qualifier_architecture_diagnostic_v1(uuid,uuid,uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.reconcile_current_qualification_proofs_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_seen integer:=0; v_changed integer:=0; v_return record; v_proposal jsonb; v_prepared integer:=0;
begin
  if current_user <> 'postgres' then
    raise exception 'QUALIFIER_RECONCILIATION_SCHEDULED_POSTGRES_ONLY';
  end if;
  -- Reconcile consumed admission receipts before classifying current
  -- obligations. The same proposal adapter rechecks exact signed identity,
  -- scope, current Continuity and the native original; it never grants review
  -- execution. This also repairs missed immediate returns without a new wake.
  FOR v_return IN
    SELECT DISTINCT p.plan_id,p.shift_id,a.source_admission_worker_run_id AS run_id,
      reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id) AS digest
    FROM reality_internal.final_loop_pr_source_plans_v1 p
    JOIN reality_internal.governed_worker_release_approvals_v1 a
      ON a.source_admission_event_id=p.plan_id AND a.owner_id=p.owner_id AND a.shift_id=p.shift_id
    JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=a.source_admission_worker_run_id
    WHERE (p_shift_id IS NULL OR p.shift_id=p_shift_id)
      AND p.parent_original_work_id IS NOT NULL AND p.parent_source_phase='BLOCKED'
      AND a.state='CLAIMED_ONCE' AND r.status='COMPLETED'
      AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_approval_packets_v1 x
        WHERE x.plan_id=p.plan_id)
  LOOP
    IF v_return.digest IS NOT NULL THEN
      v_proposal:=public.reality_prepare_final_loop_child_approval_v1(v_return.plan_id,v_return.digest,v_return.run_id);
      IF v_proposal->>'status'='FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED'
       AND v_proposal->>'owner_approval_granted'='false'
       AND v_proposal->>'execution_authorized'='false' THEN
        v_prepared:=v_prepared+1;
      END IF;
    END IF;
  END LOOP;
  -- This extends existing qualification routing with a current independent
  -- proof inventory. It does not admit originals, grant authority, execute
  -- models, replay an existing receipt, or modify an established warrant.
  with candidates as (
    select p.plan_id,p.shift_id,p.owner_id,p.source_ref,
      p.parent_original_work_id,p.source_proof_sha256,
      p.source_manifest_sha256,p.source_head_sha,p.state plan_state,
      s.plan_fingerprint,s.status shift_status,
      w.mode warrant_mode,w.state warrant_state,
      st.step_index,st.proof_sha256 shift_source_sha,
      reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id)
        acceptance_digest
    from reality_internal.final_loop_pr_source_plans_v1 p
    join reality_internal.governed_employee_shifts_v1 s
      on s.shift_id=p.shift_id and s.owner_id=p.owner_id
       and s.plan_fingerprint=p.plan_fingerprint
    join reality_internal.governed_employee_completion_warrants_v1 w
      on w.shift_id=p.shift_id and w.owner_id=p.owner_id
       and w.plan_fingerprint=s.plan_fingerprint and w.state='ACTIVE'
    join reality_internal.governed_employee_shift_steps_v1 st
      on st.shift_id=p.shift_id and st.source_ref=p.source_ref
       and st.state='SOURCE_CHECKED'
    where (p_shift_id is null or p.shift_id=p_shift_id)
      and p.parent_original_work_id ~ '^work:[a-f0-9]{32}$'
      and p.state='PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'
      and s.closed_at is null and s.authorized_at is not null
      and s.planned_start_at<=pg_catalog.clock_timestamp()
      and s.planned_end_at>pg_catalog.clock_timestamp()
      and s.status in ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  ), observed as (
    select c.*,
      accepted.scope as accepted_review_scope,
      learning.input as verified_learning_input,
      coalesce((select count(*)=1 from pg_catalog.jsonb_array_elements(learning.input->'verified_learning') l
       where l->>'original_work_id'=c.parent_original_work_id and l->>'source_ref'=c.source_ref),false)
       as settled_learning_no_replay,
      coalesce(recovery.exact_history,'null'::jsonb) as recovery_terminal_history,
      (recovery.exact_history is not null) as recovery_terminal_boundary,
      (c.source_proof_sha256=c.shift_source_sha) source_proof_bound,
      exists(select 1 from reality_internal.signed_original_lineage_packets_v1 l
        where l.shift_id=c.shift_id and l.owner_id=c.owner_id
        and l.source_ref=c.source_ref and
        l.original_work_id=c.parent_original_work_id) lineage_packet_found,
      exists(select 1 from public.universe_events e
        where e.epistemic_status='VERIFIED'
        and e.payload->>'original_work_id'=c.parent_original_work_id
        and e.payload->>'source_ref'=c.source_ref
        and e.payload->>'acceptance_contract_sha256'=c.acceptance_digest
        and (e.payload->>'owner_id'=c.owner_id::text
             or e.payload->>'principal_id'=c.owner_id::text)
        and e.continuity_root_id=c.shift_id
        and e.worldline_id=c.plan_id) exact_goal_event_verified,
      exists(select 1 from reality_internal.final_loop_child_approval_packets_v1 a
        where a.owner_id=c.owner_id and a.shift_id=c.shift_id
        and a.plan_id=c.plan_id
        and a.parent_original_work_id=c.parent_original_work_id
        and a.acceptance_contract_sha256=c.acceptance_digest
        and a.owner_approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
        and a.state in ('APPROVED_ONCE','EFFECT_RESERVED_RECONCILE_ONLY'))
         exact_acceptance_approval_verified,
      exists(select 1 from reality_internal.governed_employee_original_claims_v1 x
        where x.shift_id=c.shift_id and x.owner_id=c.owner_id
        and x.source_ref=c.source_ref
        and x.original_work_id=c.parent_original_work_id)
         original_claim_admitted,
      exists(select 1 from reality_internal.signed_maintenance_executor_claims_v1 m
        where m.shift_id=c.shift_id and m.owner_id=c.owner_id
        and m.source_ref=c.source_ref and m.state='COMPLETED'
        and m.ci_independent_verified_at is not null)
         prior_independent_maintenance_diagnostic_completed,
      exists(select 1 from reality_internal.owner_maintenance_independent_case_ci_v1 ci
        where ci.shift_id=c.shift_id and ci.owner_id=c.owner_id
        and ci.source_ref=c.source_ref
        and ci.source_epoch_frozen_red_verified=true)
         case_specific_frozen_red_verified,
      exists(select 1 from reality_internal.governed_original_independent_final_receipts_v1 f
        where f.shift_id=c.shift_id and f.owner_id=c.owner_id
        and f.original_work_id=c.parent_original_work_id
        and f.source_ref=c.source_ref and f.outcome='SUCCEEDED'
        and f.final_evidence_sha256 ~ '^sha256:[a-f0-9]{64}$')
         original_final_receipt_verified
    from candidates c
    -- The same prior verified Universe return informs both current routing
    -- and the next qualification receipt. Older installs without the reader
    -- retain their existing proof path; no synthetic learning is supplied.
    left join lateral (
      select case when pg_catalog.to_regprocedure('reality_internal.read_current_qualification_learning_v1(uuid,uuid,uuid,text,bigint)') is not null
       then reality_internal.read_current_qualification_learning_v1(c.owner_id,c.shift_id,NULL,NULL,NULL)
       else null end as input
    ) learning on true
    -- Reuse the exact canonical preflight proof, not an owner approval
    -- inferred from maintenance or an independently accepted source alone.
    left join lateral (
      select case when count(*)=1 then pg_catalog.jsonb_agg(p.value->'canonical_review_handoff')->0 else null end as scope
      from pg_catalog.jsonb_array_elements(
        reality_internal.read_final_loop_child_approval_preflight_v1(c.shift_id)->'plans') p(value)
      where p.value->>'plan_id'=c.plan_id::text
       and p.value->>'independent_goal_acceptance_verified'='true'
       and p.value->>'owner_approval_claim_window_current'='true'
       and p.value->>'owner_approval_expired'='false'
       and p.value->>'child_review_automatically_authorized'='false'
       and p.value->'canonical_review_handoff'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
       and p.value->'canonical_review_handoff'->>'owner_id'=c.owner_id::text
       and p.value->'canonical_review_handoff'->>'shift_id'=c.shift_id::text
       and p.value->'canonical_review_handoff'->>'parent_original_work_id'=c.parent_original_work_id
       and p.value->'canonical_review_handoff'->>'source_ref'=c.source_ref
       and p.value->'canonical_review_handoff'->>'plan_fingerprint'=c.plan_fingerprint
       and p.value->'canonical_review_handoff'->>'source_proof_sha256'=c.source_proof_sha256
       and p.value->'canonical_review_handoff'->>'source_head_sha'=c.source_head_sha
       and p.value->'canonical_review_handoff'->>'source_manifest_sha256'=c.source_manifest_sha256
       and p.value->'canonical_review_handoff'->>'acceptance_contract_sha256'=c.acceptance_digest
       and p.value->'canonical_review_handoff'->>'execution_authorized'='false'
    ) accepted on true
    -- Same existing owner, shift, original and exact maintenance warrant.
    -- A terminal builder outcome remains open work, but is NOT replayable.
    left join lateral (
      select pg_catalog.jsonb_build_object(
        'maintenance_id',m.incident_id,
        'original_work_id',h.existing_original_work_id,
        'last_attempt_receipt_sha256',m.frozen_test_build->>'receipt_sha256',
        'last_decision_receipt_sha256',m.build_recovery_decisions->-1->>'receipt_sha256',
        'terminal_reason',m.frozen_test_build->>'state',
        'attempt_count',pg_catalog.jsonb_array_length(m.build_attempt_receipts),
        'remaining_attempts',greatest(0,3-pg_catalog.jsonb_array_length(m.build_attempt_receipts)),
        'prior_bound_evidence_payload_present',m.frozen_test_build->'scope'?'failure_evidence',
        'independent_baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256,
        'independent_diagnostic_receipt_sha256',h.independent_diagnostic_receipt_sha256,
        'replay_permitted',false,'new_attempt_authorized',false,
        'fresh_causal_failure_verified',false
      ) exact_history
      from reality_internal.owner_internal_maintenance_jobs_v1 m
      join reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
        on h.maintenance_id=m.incident_id and h.owner_id=m.owner_id
       and h.shift_id=c.shift_id and h.source_ref=m.source_ref
       and h.existing_original_work_id=c.parent_original_work_id
      join reality_internal.governed_employee_completion_warrants_v1 mw
        on mw.shift_id=c.shift_id and mw.owner_id=c.owner_id
       and mw.plan_fingerprint=c.plan_fingerprint and mw.state='ACTIVE'
       and mw.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
      where m.owner_id=c.owner_id and m.claimed_shift_id=c.shift_id
       and m.source_ref=c.source_ref and m.recovery_state='TERMINAL_BOUNDARY'
       and not m.original_job_completed
       and m.frozen_test_build->'scope'->>'existing_original_work_id'=c.parent_original_work_id
       and m.frozen_test_build->'scope'->>'authority_receipt_sha256'=h.handoff_receipt_sha256
       and m.frozen_test_build->'scope'->>'authority_basis'='SIGNED_EXISTING_WARRANT'
       and m.frozen_test_build->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
       and m.frozen_test_build->>'receipt_sha256'=m.build_attempt_receipts->-1->>'receipt_sha256'
       and m.frozen_test_build->>'receipt_sha256'=m.build_recovery_decisions->-1->>'prior_receipt_sha256'
       and m.build_recovery_decisions->-1->>'state'='TERMINAL_BOUNDARY'
       and m.build_recovery_decisions->-1->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
       and m.independent_failure_baseline_receipt_sha256~'^sha256:[a-f0-9]{64}$'
       and h.independent_diagnostic_receipt_sha256~'^sha256:[a-f0-9]{64}$'
       and exists(select 1 from pg_catalog.jsonb_array_elements(mw.source_scope) w
        where w->>'source_ref'=m.source_ref and w->>'maintenance_id'=m.incident_id::text
          and w->>'origin_shift_id'=m.origin_shift_id::text
          and w->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256)
      order by m.incident_id limit 1
    ) recovery on true
  ), decision as (
    select o.*,
      (o.warrant_mode in (
        'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
        'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
      )) internal_maintenance_scope_allowed,
      (o.warrant_mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS')
         business_original_warrant_present,
      case
        when o.original_final_receipt_verified or o.settled_learning_no_replay
          then 'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'
        when not o.source_proof_bound or not o.lineage_packet_found
          then 'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
        when not o.case_specific_frozen_red_verified and o.recovery_terminal_boundary
          then 'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
        when not o.case_specific_frozen_red_verified
             and o.prior_independent_maintenance_diagnostic_completed
          then 'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'
        when not o.case_specific_frozen_red_verified
          then 'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI'
        when not o.exact_goal_event_verified
             or not o.exact_acceptance_approval_verified
          then 'RECONCILE_EXISTING_EXACT_GOAL_ACCEPTANCE_NO_REPLAY'
        when o.warrant_mode<>'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
          then 'REPORT_EXACT_BUSINESS_ORIGINAL_WARRANT_MISMATCH'
        when not o.original_claim_admitted
          then 'INDEPENDENTLY_ADMIT_EXISTING_SOURCE_BACKED_ORIGINAL'
        else 'USE_EXISTING_REGISTERED_FINAL_LOOP_CONTINUATION'
      end as prior_next_action,
      (o.accepted_review_scope is not null and o.source_proof_bound
       and o.lineage_packet_found and o.exact_goal_event_verified
       and o.exact_acceptance_approval_verified
       and not o.original_final_receipt_verified and not o.settled_learning_no_replay) as review_scope_qualified
    from observed o
  ), categorized as (
    select d.*,
     count(*) filter(where d.review_scope_qualified) over(partition by d.owner_id,d.shift_id) as qualified_review_count,
     case when d.review_scope_qualified then 'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      else d.prior_next_action end as next_action
    from decision d
  ), assembled as (
    select d.*,pg_catalog.jsonb_build_object(
      'schema','reality-governed-qualifier-cross-layer-proof-v1',
      'shift_id',d.shift_id,'owner_id',d.owner_id,
      'plan_id',d.plan_id,'source_ref',d.source_ref,
      'original_candidate_work_id',d.parent_original_work_id,
      'source_manifest_sha256',d.source_manifest_sha256,
      'source_head_sha',d.source_head_sha,
      'expected_acceptance_contract_sha256',d.acceptance_digest,
      'source_proof_bound',d.source_proof_bound,
      'lineage_packet_found',d.lineage_packet_found,
      'recovery_terminal_boundary',d.recovery_terminal_boundary,
      'recovery_terminal_history',d.recovery_terminal_history,
      -- Retain the old maintenance decision and exhausted attempt history.
      -- Choosing read-only review qualification never restarts that repair.
      'maintenance_recovery_next_action',case when d.prior_next_action in
       ('QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY',
        'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
        'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI') then d.prior_next_action else null end,
      'review_scope_qualified',d.review_scope_qualified,
      'review_authority_scope',case when d.review_scope_qualified
       then 'EXACT_ACCEPTED_READ_ONLY_REVIEW' else null end,
      'accepted_review_scope',case when d.review_scope_qualified then d.accepted_review_scope else null end,
      'prior_independent_maintenance_diagnostic_completed',
         d.prior_independent_maintenance_diagnostic_completed,
      'case_specific_frozen_red_verified',d.case_specific_frozen_red_verified,
      'exact_goal_event_verified',d.exact_goal_event_verified,
      'exact_acceptance_approval_verified',
         d.exact_acceptance_approval_verified,
      'warrant_mode',d.warrant_mode,
      'internal_maintenance_scope_allowed',d.internal_maintenance_scope_allowed,
      'business_original_warrant_present',d.business_original_warrant_present,
      'original_claim_admitted',d.original_claim_admitted,
      'original_final_receipt_verified',d.original_final_receipt_verified,
      'unsatisfied_gates',(select coalesce(pg_catalog.jsonb_agg(gate order by priority),'[]'::jsonb)
        from (values
          (1,'SOURCE_PROOF_MISMATCH',not d.source_proof_bound),
          (2,'SOURCE_LINEAGE_UNVERIFIED',not d.lineage_packet_found),
          (3,'CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED',not d.case_specific_frozen_red_verified),
          (4,'OWNER_GOAL_ACCEPTANCE_EVENT_MISSING',not d.exact_goal_event_verified),
          (8,'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED',d.recovery_terminal_boundary and not d.case_specific_frozen_red_verified),
          (5,'EXACT_ACCEPTANCE_APPROVAL_MISSING',not d.exact_acceptance_approval_verified),
          (6,'BUSINESS_ORIGINAL_WARRANT_MISMATCH',not d.business_original_warrant_present),
          (7,'ORIGINAL_CLAIM_NOT_ADMITTED',not d.original_claim_admitted),
          (9,'EXACT_CANONICAL_REVIEW_CLAIM_REQUIRED',d.review_scope_qualified)
         ) as gates(priority,gate,unmet) where unmet and not d.original_final_receipt_verified and not d.settled_learning_no_replay),
      'next_action',d.next_action,
      'claim_created',false,'owner_approval_granted',false,
      'warrant_modified',false,'execution_authorized',false,
      'production_changed',false
    ) || case when d.verified_learning_input is null then '{}'::jsonb else
      pg_catalog.jsonb_build_object('verified_learning_input',d.verified_learning_input,
       'settled_learning_no_replay_applied',d.settled_learning_no_replay) end
      || case when chat.intent_receipt is null then '{}'::jsonb else
      pg_catalog.jsonb_build_object('authenticated_chat_continuation',chat.intent_receipt) end
      || case when reviewed.review_input is null then '{}'::jsonb else
      pg_catalog.jsonb_build_object('independently_reviewed_diagnostic_input',reviewed.review_input) end
      || case when diagnostic_test.test_scope is null then '{}'::jsonb else
      pg_catalog.jsonb_build_object('qualified_diagnostic_test_scope',diagnostic_test.test_scope,
       'diagnostic_test_preflight',pg_catalog.jsonb_build_object(
        'schema','reality-read-only-diagnostic-qualification-test-v1',
        'status','EXACT_REVIEW_AND_AUTHORITY_PREFLIGHT_PASSED',
        'review_receipt_sha256',diagnostic_test.test_scope->>'review_receipt_sha256',
        'same_original_selected',true,'historical_repair_proof_inherited',false,
        'wrong_original_rejected',true,'wrong_review_receipt_rejected',true,
        'frozen_ci_red_verified',false,'root_cause_verified',false,
        'ci_provider_dispatch_authorized',false,'installation_authorized',false,'business_execution_authorized',false,
        'production_changed',false,'original_job_completed',false)) end as snapshot
    from categorized d
    -- Chat supplies only a new independently read saved-intent receipt. Its
    -- text does not supply a review result, a warrant or the source identity.
    -- If several original reviews are qualified, do not guess the target.
    left join lateral (
      select pg_catalog.jsonb_build_object(
       'owner_id',w.owner_id,'shift_id',w.shift_id,'request_id',w.request_id,
       'conversation_id',w.conversation_id,'message_id',i.message_id,
       'message_sha256',i.message_sha256,'original_work_id',d.parent_original_work_id,
       'source_ref',d.source_ref,'intent_only',true,'execution_authorized',false
      ) as intent_receipt
      from reality_internal.owner_chat_existing_shift_wakes_v1 w
      join reality_internal.chat_work_handoffs_v1 i on i.owner_id=w.owner_id
       and i.request_id=w.request_id and i.conversation_id=w.conversation_id
       and w.chat_source_ref='supabase:reality_chat_messages:'||i.message_id::text
      join public.reality_chat_messages m on m.id=i.message_id and m.user_id=i.owner_id
       and m.request_id=i.request_id and m.conversation_id=i.conversation_id and m.role='user'
      join reality_internal.governed_employee_shifts_v1 sh on sh.shift_id=w.shift_id
       and sh.owner_id=w.owner_id and sh.plan_fingerprint=d.plan_fingerprint
      where d.review_scope_qualified and d.qualified_review_count=1
       and w.owner_id=d.owner_id and w.shift_id=d.shift_id
       and w.queued_at>=sh.authorized_at and i.created_at>=sh.authorized_at
       and m.created_at>=sh.authorized_at
       and i.message_sha256=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(m.content,'UTF8')),'hex')
       and not exists(select 1 from reality_internal.owner_chat_existing_shift_wakes_v1 newer
         where newer.owner_id=w.owner_id and newer.shift_id=w.shift_id
          and (newer.queued_at,newer.request_id)>(w.queued_at,w.request_id))
      limit 1
    ) chat on true
    -- A completed distinct review informs the next qualification. It does
    -- not establish lineage, root cause, repair, new authority or settlement.
    left join lateral (
     select pg_catalog.jsonb_build_object('schema','reality-qualifier-independent-diagnostic-input-v1',
      'incident_id',i.incident_id,'investigation_receipt_sha256',i.investigation_receipt_sha256,
      'review_receipt_sha256',r.receipt_sha256,'review_worker_run_id',run.run_id,
      'source_head_sha',r.source_head_sha,'status',r.status,
      'next_action',r.independent_verdict->>'next_action','root_cause_verified',false,
      'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,
      'production_changed',false) review_input
     from reality_internal.shift_continuity_independent_reviews_v1 r
     join reality_internal.owner_shift_continuity_incidents_v1 i on i.incident_id=r.incident_id
      and i.owner_id=r.owner_id and i.shift_id=r.shift_id and i.investigation_receipt_sha256=r.investigation_receipt_sha256
      and i.source_evidence->>'schema'='reality-qualifier-architecture-blocker-v1'
     join reality_internal.final_loop_resume_events_v1 ev on ev.event_id=r.review_event_id
      and ev.owner_id=r.owner_id and ev.shift_id=r.shift_id and ev.original_work_id=r.original_work_id
      and ev.source_ref=r.source_ref and ev.continuity_head_sha256=r.continuity_head_sha256
      and ev.state='SHADOW_OBSERVED' and ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
      and ev.governed_wake_worker_run_id=r.worker_run_id and ev.source_receipt_sha256=i.investigation_receipt_sha256
      and ev.previous_receipt_sha256=i.evidence_sha256
     join reality_internal.signed_worker_actual_runs_v1 run on run.run_id=r.worker_run_id
      and run.status='COMPLETED' and run.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION'
      and run.finished_at>=r.completed_at
     join reality_internal.governed_signed_worker_release_wakes_v1 wake on wake.worker_run_id=run.run_id
      and wake.owner_id=r.owner_id and wake.shift_id=r.shift_id and wake.release_claim_id=ev.release_continuation_claim_id
      and wake.operating_lane='NORMAL_SIGNED_SHIFT'
      and 'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'=any(wake.registered_capabilities)
     where r.owner_id=d.owner_id and r.shift_id=d.shift_id and r.original_work_id=d.parent_original_work_id
      and r.source_ref=d.source_ref and r.frozen_source_head_sha=d.source_head_sha
      and r.status in ('SOURCE_MATCHED_NEEDS_FROZEN_TEST','SOURCE_CHANGED_NEEDS_FROZEN_TEST')
      and r.receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(r.independent_verdict::text,'UTF8')),'hex')
      and r.independent_verdict @> '{"evidence_kind":"QUALIFIER_ARCHITECTURE_DIAGNOSTIC","root_cause_verified":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false,"replay_authorized":false}'::jsonb
      and r.independent_verdict->>'review_worker_run_id'=run.run_id::text
      and r.independent_verdict->>'investigation_worker_run_id'<>run.run_id::text
     order by r.completed_at desc limit 1
    ) reviewed on true
    left join lateral (
     -- Execute existing scope validation against the exact reviewed source
     -- and two negative controls. These are read-only qualification tests,
     -- not independently executed case-specific frozen CI or a repair.
     select candidate.test_scope from (
      select reality_internal.read_qualified_diagnostic_test_scope_v1(d.shift_id,d.parent_original_work_id,
       reviewed.review_input->>'review_receipt_sha256') test_scope
      where reviewed.review_input->>'status'='SOURCE_MATCHED_NEEDS_FROZEN_TEST'
     ) candidate
     where candidate.test_scope->>'owner_id'=d.owner_id::text
      and candidate.test_scope->>'source_ref'=d.source_ref
      and candidate.test_scope->>'original_work_id'=d.parent_original_work_id
      and candidate.test_scope->>'review_receipt_sha256'=reviewed.review_input->>'review_receipt_sha256'
      and reality_internal.read_qualified_diagnostic_test_scope_v1(d.shift_id,
       'work:'||case when d.parent_original_work_id='work:'||repeat('0',32) then repeat('1',32) else repeat('0',32) end,
       reviewed.review_input->>'review_receipt_sha256') is null
      and reality_internal.read_qualified_diagnostic_test_scope_v1(d.shift_id,d.parent_original_work_id,
       'sha256:'||case when reviewed.review_input->>'review_receipt_sha256'='sha256:'||repeat('0',64) then repeat('1',64) else repeat('0',64) end) is null
    ) diagnostic_test on true
  ), signed as (
    select a.*, 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
      pg_catalog.convert_to(a.snapshot::text,'UTF8')),'hex') receipt_hash
    from assembled a
  ), changed as (
    update reality_internal.owner_continuity_qualification_routes_v1 r
    set reconciliation_receipt_sha256=s.receipt_hash,
      reconciliation_snapshot=s.snapshot,
      reconciliation_next_action=s.next_action,
      reconciliation_checked_at=pg_catalog.clock_timestamp()
    from signed s
    where r.owner_id=s.owner_id
      and r.intake_family='SIGNED_SHIFT_SOURCE'
      and r.intake_key=s.shift_id::text||':'||s.step_index::text
      and r.source_ref=s.source_ref
      and (r.reconciliation_receipt_sha256 is distinct from s.receipt_hash
        or (p_shift_id is not null and r.reconciliation_checked_at < pg_catalog.clock_timestamp()-interval '10 minutes')
        or (p_shift_id is null and r.reconciliation_checked_at < pg_catalog.clock_timestamp()-interval '15 minutes')
        or r.reconciliation_checked_at is null)
    returning r.owner_id,r.reconciliation_receipt_sha256,r.reconciliation_next_action
  ) select count(*)::integer into v_changed from changed;

  v_changed:=v_changed+reality_internal.reconcile_connector_qualification_proofs_v1(p_shift_id);

  -- A missing legacy lineage packet is evidence for investigation, not a
  -- prerequisite for making that investigation visible. The same original
  -- and same source/Continuity epoch have exactly one incident; a changed
  -- chat/qualifier heartbeat cannot create a new investigation budget.
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(
   owner_id,shift_id,kind,evidence_key,evidence_sha256,error_summary,source_evidence)
  SELECT d.owner_id,d.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',d.evidence_key,
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(d.source_evidence::text,'UTF8')),'hex'),
   'Current independently bound original has an unresolved lineage connection. Inspect existing capability and admission evidence before proposing repair; no effect or new authority.',
   d.source_evidence
  FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
  ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;


  -- Independently reviewed obligations are discovered through the existing
  -- maintenance ledger. The observer is discovery-only and cannot extend
  -- the existing warrant or reuse historical proof as a fresh RED.
  IF pg_catalog.to_regprocedure('reality_internal.observe_verified_internal_maintenance_work_v1()') IS NOT NULL
    AND EXISTS(SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 qr
      WHERE qr.intake_family='SIGNED_SHIFT_SOURCE'
       AND (p_shift_id IS NULL OR qr.reconciliation_snapshot->>'shift_id'=p_shift_id::text)
       AND qr.reconciliation_snapshot->'independently_reviewed_diagnostic_input'->>'status'='SOURCE_MATCHED_NEEDS_FROZEN_TEST'
       AND NOT EXISTS(SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
        WHERE m.incident_id::text=qr.reconciliation_snapshot->'independently_reviewed_diagnostic_input'->>'incident_id'))
  THEN PERFORM reality_internal.observe_verified_internal_maintenance_work_v1();END IF;

  select count(*)::integer into v_seen
  from reality_internal.owner_continuity_qualification_routes_v1 r
  where r.intake_family='SIGNED_SHIFT_SOURCE'
    and r.reconciliation_receipt_sha256 is not null
    and r.reconciliation_checked_at > pg_catalog.clock_timestamp()-interval '24 hours';
  return pg_catalog.jsonb_build_object(
    'status','GOVERNED_QUALIFIER_PROOF_RECONCILIATION_COMPLETE',
    'reconciled_sources_last_24h',v_seen,
    'updated_sources',v_changed,
    'pending_owner_proposals_reobserved',v_prepared,
    'scope','EVIDENCE_ONLY_NO_AUTHORITY_CHANGE',
    'automatic_execution_authorized',false,
    'new_original_admitted',false,
    'warrant_changed',false,
    'production_changed',false);
end;
$function$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_current_qualification_proofs_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare i reality_internal.owner_shift_continuity_incidents_v1%rowtype;
 s record;
begin
 if current_user<>'service_role' or p_shift_id is null then
  raise exception 'CONTINUITY_INVESTIGATION_SIGNED_SERVICE_REQUIRED';end if;
 select a.owner_id,a.shift_id into s
 from reality_internal.governed_employee_shifts_v1 a
 join reality_internal.governed_employee_shift_worker_pulses_v1 wake
  on wake.shift_id=a.shift_id and wake.owner_id=a.owner_id
 where a.shift_id=p_shift_id and a.status in
   ('RUNNING','QUEUED','AWAITING_EXACT_ORIGINAL_WORK')
   and a.closed_at is null and a.authorized_at is not null
   and a.planned_start_at<=clock_timestamp()
   and a.planned_end_at>clock_timestamp()
   and wake.last_worker_status='WAKE_RECEIVED'
   and wake.last_worker_seen_at>clock_timestamp()-interval '3 minutes';
 if not found then return pg_catalog.jsonb_build_object(
  'status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);end if;
 select * into i from reality_internal.owner_shift_continuity_incidents_v1
 where shift_id=p_shift_id and owner_id=s.owner_id
  and kind<>'SIGNED_MAINTENANCE_BUILDER_FAILED'
  and phase in ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
  and (investigation_attempts<3 or (investigation_attempts=3
   and remediation_granted_at is not null and remediation_used_at is null
   and remediation_release_commit~'^[a-f0-9]{40}$'
   and remediation_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   and remediation_ci_run_id is not null))
  and (kind<>'SIGNED_CHAT_RECOVERY_REVIEW_STALLED' or (
   source_evidence->>'investigation_only'='true'
   and evidence_sha256='sha256:'||pg_catalog.encode(
       extensions.digest(source_evidence::text,'sha256'),'hex')
   and exists(select 1 from reality_internal.genuine_capability_queue_v1 g
     where g.owner_id=owner_shift_continuity_incidents_v1.owner_id
      and g.trigger_id::text=source_evidence->>'trigger_id'
      and g.claim_id=owner_shift_continuity_incidents_v1.source_claim_id
      and g.original_work_id=source_evidence->>'original_work_id'
      and g.qualified_candidate->>'candidate_sha256'=source_evidence->>'candidate_sha256'
      and g.qualification_receipt->>'target_review_failure_receipt_sha256'=
       source_evidence->>'failure_receipt_sha256'
      and g.phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEW_UNVERIFIED'
      and g.quarantine_receipt_sha256 is null)))
  and (kind<>'SIGNED_CHAT_RECOVERY_SYNTAX_STALLED' or (
   source_evidence->>'schema'='reality-signed-chat-syntax-incident-source-v1'
   and source_evidence->>'investigation_only'='true'
   and evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(source_evidence::text,'sha256'),'hex')
   and source_evidence=reality_internal.signed_chat_syntax_exhaustion_evidence_v1((source_evidence->>'trigger_id')::uuid,p_shift_id)))
  and (kind<>'SIGNED_CHAT_RECOVERY_MODEL_REJECTED' or (
   source_evidence->>'schema'='reality-signed-rejected-source-incident-v1'
   and source_evidence->>'investigation_only'='true'
   and source_evidence->>'source_candidate_executed'='false'
   and evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(source_evidence::text,'sha256'),'hex')
   and source_evidence=reality_internal.signed_chat_model_rejection_evidence_v1(
    (source_evidence->>'trigger_id')::uuid,p_shift_id)))
  and (kind<>'SIGNED_GOVERNED_TRANSITION_STALLED' or (
   source_evidence->>'schema'='reality-source-bound-unsettled-transition-v1'
   and source_evidence->>'transition_family'='SIGNED_CHAT_DEVELOPMENT_RECOVERY'
   and source_evidence->>'investigation_only'='true'
   and source_evidence->>'provider_effect_known'='false'
   and source_evidence->>'provider_effect_replayed'='false'
   and evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(source_evidence::text,'sha256'),'hex')
   and source_evidence=reality_internal.signed_chat_fenced_transition_evidence_v1(
    (source_evidence->>'trigger_id')::uuid,p_shift_id)))
  and (kind<>'SIGNED_INFRASTRUCTURE_PROVISIONING_FAILED' or (
   source_evidence->>'schema'='reality-signed-infrastructure-incident-v1'
   and source_evidence->>'owner_id'=s.owner_id::text
   and source_evidence->>'shift_id'=p_shift_id::text
   and source_evidence->>'investigation_only'='true'
   and source_evidence->>'root_cause_verified'='false'
   and source_evidence->>'original_job_completed'='false'
   and source_evidence->>'installation_authorized'='false'
   and source_evidence->>'production_changed'='false'
   and evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
      pg_catalog.convert_to(source_evidence::text,'UTF8')),'hex')
   and exists(select 1 from reality_internal.final_loop_pr_source_plans_v1 p
    join reality_internal.governed_employee_completion_warrants_v1 w
      on w.shift_id=p.shift_id and w.owner_id=p.owner_id and w.plan_fingerprint=p.plan_fingerprint
    join reality_internal.owner_internal_maintenance_jobs_v1 m
      on m.owner_id=p.owner_id and m.claimed_shift_id=p.shift_id and m.source_ref=p.source_ref
    join reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
      on h.maintenance_id=m.incident_id and h.owner_id=m.owner_id and h.shift_id=p.shift_id
      and h.source_ref=p.source_ref and h.existing_original_work_id=p.parent_original_work_id
    where p.owner_id=s.owner_id and p.shift_id=p_shift_id
     and p.parent_original_work_id=source_evidence->>'original_work_id'
     and p.source_ref=source_evidence->>'source_ref'
     and w.state='ACTIVE' and w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
     and m.original_job_completed=false and m.production_changed=false
     and exists(select 1 from pg_catalog.jsonb_array_elements(w.source_scope) ws
       where ws->>'maintenance_id'=m.incident_id::text and ws->>'source_ref'=m.source_ref
        and ws->>'origin_shift_id'=m.origin_shift_id::text
        and ws->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256))))
  -- New pre-dispatch evidence-only variant: reobserve the same current
  -- original and authority scope. Do not claim a stale or settled incident.
  and (kind<>'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    or source_evidence->>'schema' IS DISTINCT FROM 'reality-qualifier-architecture-blocker-v1'
    or (source_evidence->>'investigation_only'='true'
      and source_evidence->>'execution_authorized'='false'
      and source_evidence->>'installation_authorized'='false'
      and source_evidence->>'replay_authorized'='false'
      and evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(source_evidence::text,'UTF8')),'hex')
      and exists(select 1 from reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
       where d.owner_id=owner_shift_continuity_incidents_v1.owner_id
       and d.shift_id=owner_shift_continuity_incidents_v1.shift_id
       and d.evidence_key=owner_shift_continuity_incidents_v1.evidence_key
       and d.source_evidence->>'original_work_id'=owner_shift_continuity_incidents_v1.source_evidence->>'original_work_id'
       and d.source_evidence->>'source_ref'=owner_shift_continuity_incidents_v1.source_evidence->>'source_ref')))
  and (next_investigation_at is null or next_investigation_at<=clock_timestamp())
 order by first_detected_at limit 1 for update skip locked;
 if not found then return pg_catalog.jsonb_build_object(
  'status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);end if;
 update reality_internal.owner_shift_continuity_incidents_v1
 set phase='INVESTIGATION_CLAIMED',investigation_lease_id=gen_random_uuid(),
  investigation_claimed_at=clock_timestamp(),
  investigation_attempts=investigation_attempts+1,
  next_investigation_at=null,
  remediation_used_at=case when i.investigation_attempts=3 then clock_timestamp()
   else remediation_used_at end
 where incident_id=i.incident_id returning * into i;
 return pg_catalog.jsonb_build_object(
  'status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,
  'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
  'kind',i.kind,'source_claim_id',i.source_claim_id,
  'source_evidence',i.source_evidence,
  'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,
  'first_detected_at',i.first_detected_at,
  'investigation_attempt',i.investigation_attempts,
  'remediation_release_commit',i.remediation_release_commit,
  'remediation_ci_run_id',i.remediation_ci_run_id,
  'remediation_receipt_sha256',i.remediation_receipt_sha256,
  'previous_failure_reason',i.limitations,
  'failure_history',i.investigation_failure_history,
  'qualified_job_id',i.qualified_job_id,
  'failed_source_ref',coalesce(
   (select j.source_ref from reality_internal.owner_qualified_employee_evidence_jobs_v1 j
    where j.job_id=i.qualified_job_id and j.owner_id=i.owner_id and j.shift_id=i.shift_id),
   (select t.source_ref from reality_internal.employee_temporal_inquiries_v1 t
    where i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
     and t.claim_id=i.source_claim_id and t.owner_id=i.owner_id
     and t.phase='RECORDED' and t.provider_proof_sha256~'^sha256:[a-f0-9]{64}$'
    limit 1)),
  'failed_job_phase',(select j.phase from reality_internal.owner_qualified_employee_evidence_jobs_v1 j where j.job_id=i.qualified_job_id),
  'failed_job_blocker',(select j.blocker from reality_internal.owner_qualified_employee_evidence_jobs_v1 j where j.job_id=i.qualified_job_id),
  'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY',
  'model_inquiry_authorized',true,'new_original_jobs_created',0,
  'execution_authorized',false,'installation_authorized',false,
  'production_changed',false);
end $function$;
REVOKE ALL ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid) TO service_role;
-- Consolidated delivery recovery; existing runtime definitions with only exact recovery digest and alias fence changes.
CREATE OR REPLACE FUNCTION public.reality_claim_canonical_governed_wake_v1(p_owner_id uuid, p_shift_id uuid, p_plan_fingerprint text, p_event_id uuid, p_nonce uuid, p_kind text, p_release_sha text, p_worker_run_id uuid, p_lease_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE n int:=0; claimed_event reality_internal.final_loop_resume_events_v1%ROWTYPE; investigation_only boolean:=false; reserved_provider_investigation boolean:=false; independent_review_only boolean:=false; terminal_technical_evidence_only boolean:=false; ledger_return_only boolean:=false; evidence jsonb; ledger_condition jsonb; ledger_context jsonb:='{}'::jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CANONICAL_WAKE_SERVICE_ONLY';END IF;
 IF p_kind='SOURCE_ADMISSION' THEN
  RETURN reality_internal.claim_exact_source_admission_event_v1(p_owner_id,p_shift_id,p_plan_fingerprint,p_event_id,p_nonce,p_release_sha,p_worker_run_id,p_lease_id);
 END IF;
 IF p_nonce IS NULL OR p_event_id IS NULL OR p_kind IS NULL OR p_kind NOT IN('START','RESUME','RESUME_WITH_LEDGER_RETURN','DIAGNOSTIC')
 OR coalesce(p_release_sha,'') !~ '^[a-f0-9]{40}$'
 OR coalesce(p_plan_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.owner_id=s.owner_id AND a.shift_id=s.shift_id
 WHERE s.owner_id=p_owner_id AND s.shift_id=p_shift_id AND s.plan_fingerprint=p_plan_fingerprint
 AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.planned_start_at<=pg_catalog.clock_timestamp()
 AND s.planned_end_at>pg_catalog.clock_timestamp() AND w.state='ACTIVE'
 AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.status='STARTED' AND r.finished_at IS NULL
 AND r.started_at>=l.claimed_at AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 AND a.state='CLAIMED_ONCE' AND a.release_sha=p_release_sha
 AND a.capability_key<>'ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'
 AND ((p_kind='DIAGNOSTIC' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
       AND a.runtime_scope->>'diagnostic_only'='true' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')
      OR (p_kind<>'DIAGNOSTIC' AND a.runtime_scope->>'diagnostic_only' IS DISTINCT FROM 'true'))
 AND (s.planned_end_at='infinity'::timestamptz OR (w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
  AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' AND p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN')))
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false'
 AND a.runtime_scope->>'parent_delivery_enabled'='false')
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='START' AND p_event_id=p_shift_id THEN
 UPDATE reality_internal.governed_employee_completion_warrants_v1 w
 SET governed_start_worker_run_id=p_worker_run_id
 WHERE w.owner_id=p_owner_id AND w.shift_id=p_shift_id AND w.plan_fingerprint=p_plan_fingerprint
 AND w.state='ACTIVE' AND w.governed_start_nonce=p_nonce AND w.governed_start_request_id IS NOT NULL
 AND w.governed_start_worker_run_id IS NULL AND w.governed_start_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes';
 GET DIAGNOSTICS n=ROW_COUNT;
 ELSIF p_kind='DIAGNOSTIC' THEN
  -- The maintenance diagnostic release may carry a distinct independently
  -- reviewed evidence event, never a business or ordinary resume claim.
  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
    WHERE ev.event_id=p_event_id AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
      AND ev.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY') THEN
   evidence:=reality_internal.claim_saved_signed_builder_triage_wake_v1(
    p_owner_id,p_shift_id,p_event_id,p_nonce,p_release_sha,p_worker_run_id,p_lease_id,p_plan_fingerprint);
   IF evidence IS NOT NULL THEN
    n:=1;
    ledger_context:=pg_catalog.jsonb_build_object('builder_failure_triage_only',true,'owner_id',p_owner_id,
     'builder_failure_triage_scope',evidence,'replay_authorized',false,'installation_authorized',false);
   END IF;
  ELSIF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
    WHERE ev.event_id=p_event_id AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION') THEN
   evidence:=reality_internal.claim_diagnostic_test_preparation_event_v1(p_owner_id,p_shift_id,p_event_id,p_nonce,p_release_sha,p_worker_run_id,p_lease_id,p_plan_fingerprint);
   IF evidence IS NOT NULL THEN
    n:=1;
    ledger_context:=pg_catalog.jsonb_build_object('diagnostic_test_preparation_only',true,'owner_id',p_owner_id,
     'original_work_id',evidence->>'original_work_id','source_ref',evidence->>'source_ref',
     'diagnostic_test_scope',evidence,'replay_authorized',false,'installation_authorized',false);
   END IF;
  ELSIF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
    WHERE ev.event_id=p_event_id AND ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW') THEN
   SELECT ev.* INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 ev
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
     AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.release_sha=p_release_sha
     AND a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
     AND a.runtime_scope->>'diagnostic_only'='true' AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
     AND a.runtime_scope->>'original_work_id'=ev.original_work_id AND a.runtime_scope->>'source_ref'=ev.source_ref
     AND a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
     AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text
     AND a.runtime_scope->>'diagnostic_evidence_sha256'=ev.previous_receipt_sha256
     AND a.provider_alias_observed_at>=a.claimed_at
    WHERE ev.event_id=p_event_id AND ev.owner_id=p_owner_id AND ev.shift_id=p_shift_id
     AND ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
     AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND ev.state='SHADOW_PENDING' AND ev.governed_wake_nonce=p_nonce AND ev.governed_wake_request_id IS NOT NULL
     AND ev.governed_wake_worker_run_id IS NULL AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
     AND ev.parent_continuation_stage IS NULL AND ev.ledger_return_condition_sha256 IS NULL
     AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
      ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||ev.continuity_revision::text||'|'||
      ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
     AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
      WHERE c.owner_id=ev.owner_id AND c.shift_id=ev.shift_id AND c.original_work_id=ev.original_work_id
       AND c.source_ref=ev.source_ref AND c.condition_kind=ev.signal_kind AND c.continuity_revision=ev.continuity_revision
       AND c.continuity_head_sha256=ev.continuity_head_sha256 AND c.subscribed_receipt_sha256=ev.previous_receipt_sha256
       AND c.next_qualified_action=ev.signal_next_action AND c.state='SUSPENDED')
    FOR UPDATE OF ev;
   IF FOUND THEN
    evidence:=reality_internal.read_final_loop_verified_investigation_v1(p_owner_id,p_shift_id,
     claimed_event.original_work_id,claimed_event.source_ref,claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
    IF evidence->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
     AND evidence->>'investigation_receipt_sha256'=claimed_event.source_receipt_sha256
     AND evidence->>'review_predecessor_receipt_sha256'=claimed_event.previous_receipt_sha256
     AND evidence->>'investigation_worker_run_id'<>p_worker_run_id::text
     AND reality_internal.read_qualifier_diagnostic_release_v1(claimed_event.release_continuation_claim_id) IS NOT NULL THEN
     UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker_run_id
      WHERE event_id=p_event_id AND governed_wake_worker_run_id IS NULL;
     GET DIAGNOSTICS n=ROW_COUNT;
     IF n=1 THEN independent_review_only:=true;
      ledger_context:=pg_catalog.jsonb_build_object('maintenance_diagnostic_review',true,'owner_id',p_owner_id,
       'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
       'investigation_receipt_sha256',claimed_event.source_receipt_sha256,'replay_authorized',false,'installation_authorized',false);
     END IF;
    END IF;
   END IF;
  ELSE
  SELECT e.* INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
    AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=p_release_sha
   WHERE e.owner_id=p_owner_id AND e.shift_id=p_shift_id AND e.event_id=p_event_id
    AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.signal_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
    AND e.state='SHADOW_PENDING' AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
    AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
    AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
    AND (e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
     e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
    OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 p
     WHERE p.owner_id=e.owner_id AND p.shift_id=e.shift_id AND p.original_work_id=e.original_work_id
      AND p.source_ref=e.source_ref AND p.signal_kind=e.signal_kind AND p.state='SHADOW_STALE'
      AND p.continuity_head_sha256=e.continuity_head_sha256 AND p.continuity_revision=e.continuity_revision
      AND p.previous_receipt_sha256=e.previous_receipt_sha256 AND p.source_receipt_sha256=e.source_receipt_sha256
      AND p.predispatch_delivery_recovery_receipt->>'event_id'=p.event_id::text
      AND p.predispatch_delivery_recovery_receipt->>'previous_release_claim_id'=p.release_continuation_claim_id::text
      AND p.predispatch_delivery_recovery_receipt->>'successor_release_claim_id'=e.release_continuation_claim_id::text
      AND p.predispatch_delivery_recovery_receipt->>'successor_release_sha'=a.release_sha
      AND p.predispatch_delivery_recovery_receipt @> '{"new_owner_authority":false,"replay_authorized":false,"execution_authorized":false,"original_job_completed":false}'::jsonb
      AND (p.predispatch_delivery_recovery_receipt->>'investigation_claim_observed_absent'='true'
       OR (p.predispatch_delivery_recovery_receipt @> '{"schema":"reality-diagnostic-failed-investigation-recovery-v1","delivery_classification":"FAILED_DIAGNOSTIC_INVESTIGATION_RETRY","investigation_claim_observed_absent":false,"previous_attempt_count_preserved":true,"diagnostic_only":true,"provider_outcome_verified":false,"provider_nonexecution_verified":false,"new_attempt_authorized":false}'::jsonb
        AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
         JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p.governed_wake_worker_run_id
          AND run.status='FAILED' AND run.finished_at IS NOT NULL AND run.worker_stage='EXACT_QUALIFIER_DIAGNOSTIC_INVESTIGATION'
         CROSS JOIN LATERAL (SELECT p.predispatch_delivery_recovery_receipt->'failed_investigation_retry_receipt' AS proof) r
         WHERE i.owner_id=e.owner_id AND i.shift_id=e.shift_id AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
          AND i.evidence_sha256=e.source_receipt_sha256 AND i.phase='BLOCKED_NEEDS_EVIDENCE'
          AND i.investigation_attempts BETWEEN 1 AND 2 AND i.investigation_receipt_sha256 IS NULL
          AND i.next_investigation_at<=pg_catalog.clock_timestamp()
          AND i.investigation_failure_history->-1=r.proof->'last_investigation_failure'
          AND r.proof @> pg_catalog.jsonb_build_object(
           'schema','reality-failed-qualifier-diagnostic-retry-v1','owner_id',e.owner_id,'shift_id',e.shift_id,
           'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,
           'continuity_revision',e.continuity_revision,'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
           'failed_event_id',p.event_id,'failed_worker_run_id',run.run_id,'failed_release_claim_id',p.release_continuation_claim_id,
           'failed_event_causality_sha256',p.event_causality_sha256,'attempts_used',i.investigation_attempts,
           'remaining_investigation_attempts',3-i.investigation_attempts,'diagnostic_only',true,'investigation_claim_observed_absent',false,
           'investigation_receipt_absent',true,'provider_outcome_verified',false,'provider_nonexecution_verified',false,
           'new_attempt_authorized',false,'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false)
          AND r.proof->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.proof-'receipt_sha256')::text,'UTF8')),'hex')
          AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 t WHERE t.worker_run_id=run.run_id)
          AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
           WHERE c.claimant_worker_run_id=run.run_id OR c.canonical_verify_invocation_run_id=run.run_id OR c.independent_verifier_run_id=run.run_id)
        )))
      AND p.predispatch_delivery_recovery_receipt->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((p.predispatch_delivery_recovery_receipt-'receipt_sha256')::text,'UTF8')),'hex')
      AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
      e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
     e.previous_receipt_sha256||'|'||e.source_receipt_sha256||'|'||(p.predispatch_delivery_recovery_receipt->>'receipt_sha256'),'UTF8')),'hex')))
    AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 k
     WHERE k.owner_id=e.owner_id AND k.shift_id=e.shift_id AND k.original_work_id=e.original_work_id
     AND k.source_ref=e.source_ref AND k.condition_kind=e.signal_kind AND k.continuity_revision=e.continuity_revision
     AND k.continuity_head_sha256=e.continuity_head_sha256 AND k.subscribed_receipt_sha256=e.previous_receipt_sha256
     AND k.next_qualified_action=e.signal_next_action)
   FOR UPDATE OF e;
  IF FOUND THEN
   evidence:=reality_internal.read_qualifier_diagnostic_release_v1(claimed_event.release_continuation_claim_id);
   IF coalesce(evidence @> pg_catalog.jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,
    'plan_fingerprint',p_plan_fingerprint,'release_sha',p_release_sha,
    'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
    'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision,
    'qualifier_receipt_sha256',claimed_event.previous_receipt_sha256,'diagnostic_evidence_sha256',claimed_event.source_receipt_sha256,
    'diagnostic_only',true,'execution_authorized',false,'replay_authorized',false),false) THEN
    UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker_run_id
     WHERE event_id=p_event_id AND governed_wake_worker_run_id IS NULL;
    GET DIAGNOSTICS n=ROW_COUNT;
    IF n=1 THEN ledger_context:=pg_catalog.jsonb_build_object('diagnostic_only',true,
     'diagnostic_incident_id',evidence->>'diagnostic_incident_id','diagnostic_evidence_sha256',claimed_event.source_receipt_sha256,
     'owner_id',p_owner_id,'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
     'replay_authorized',false,'installation_authorized',false);END IF;
   END IF;
  END IF;
  END IF; -- diagnostic maintenance review vs first investigation
 ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id
 WHERE e.owner_id=p_owner_id AND e.shift_id=p_shift_id AND e.event_id=p_event_id
 AND e.state='SHADOW_PENDING' AND e.signal_kind NOT IN ('QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION') AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
 -- An older worker cannot claim a ledger-only event or fall through to ordinary work.
 AND (e.ledger_return_condition_sha256 IS NULL OR p_kind='RESUME_WITH_LEDGER_RETURN')
 AND (e.release_continuation_claim_id IS NULL OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.claim_id=e.release_continuation_claim_id AND a.release_sha=p_release_sha AND a.state='CLAIMED_ONCE'
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.runtime_scope->>'original_work_id'=e.original_work_id
  AND a.runtime_scope->>'source_ref'=e.source_ref AND a.provider_alias_observed_at>=a.claimed_at))
 AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
 AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
  WHERE c.owner_id=e.owner_id AND c.shift_id=e.shift_id AND c.original_work_id=e.original_work_id AND c.source_ref=e.source_ref
  AND c.condition_kind=e.signal_kind AND c.continuity_revision=e.continuity_revision
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.subscribed_receipt_sha256=e.previous_receipt_sha256);
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n=1 THEN
  SELECT * INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.event_id=p_event_id AND e.governed_wake_worker_run_id=p_worker_run_id;
  IF claimed_event.parent_continuation_stage IS NOT NULL THEN
   evidence:=reality_internal.read_final_loop_parent_continuation_v1(claimed_event.release_continuation_claim_id);
   IF claimed_event.ledger_return_condition_sha256 IS NOT NULL
    OR claimed_event.signal_kind IS DISTINCT FROM 'QUALIFIER_PROOF_CHANGED'
    OR claimed_event.signal_next_action IS DISTINCT FROM 'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR NOT coalesce(evidence @> pg_catalog.jsonb_build_object(
     'stage',claimed_event.parent_continuation_stage,'owner_id',claimed_event.owner_id,'shift_id',claimed_event.shift_id,
     'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
     'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision,
     'prior_receipt_sha256',claimed_event.previous_receipt_sha256,'qualifier_receipt_sha256',claimed_event.source_receipt_sha256,
     'release_claim_id',claimed_event.release_continuation_claim_id,'release_sha',p_release_sha,
     'new_authority_granted',false,'production_changed',false),false)
   THEN RAISE EXCEPTION 'PARENT_CONTINUATION_CLAIM_PROOF_UNVERIFIED';END IF;
  ELSIF claimed_event.ledger_return_condition_sha256 IS NOT NULL THEN
   -- An existing release is never a substitute for event-specific proof.
   -- Re-evaluate the verifier condition after the one-use event is claimed.
   ledger_condition:=reality_internal.read_final_loop_ledger_return_condition_v1(
    claimed_event.shift_id,claimed_event.release_continuation_claim_id,
    claimed_event.event_id,p_worker_run_id);
   IF ledger_condition->>'condition_sha256' IS DISTINCT FROM claimed_event.ledger_return_condition_sha256
   THEN RAISE EXCEPTION 'LEDGER_RETURN_CLAIM_PROOF_UNVERIFIED';END IF;
   ledger_return_only:=true;
   ledger_context:=pg_catalog.jsonb_build_object('original_work_id',claimed_event.original_work_id,
    'source_ref',claimed_event.source_ref,'continuity_head_sha256',claimed_event.continuity_head_sha256,
    'continuity_revision',claimed_event.continuity_revision,'observation_sha256',ledger_condition->>'observation_sha256');
  ELSIF claimed_event.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' THEN
   evidence:=reality_internal.read_final_loop_reserved_provider_investigation_v1(claimed_event.owner_id,claimed_event.shift_id,
    claimed_event.original_work_id,claimed_event.source_ref,claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   IF claimed_event.signal_next_action IS DISTINCT FROM 'INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM evidence->>'receipt_sha256'
    OR claimed_event.previous_receipt_sha256 IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
    OR evidence->>'execution_authorized' IS DISTINCT FROM 'false'
    OR evidence->>'new_attempt_authorized' IS DISTINCT FROM 'false'
    OR evidence->>'replay_authorized' IS DISTINCT FROM 'false'
    OR evidence->>'publisher_worker_run_id'=p_worker_run_id::text
   THEN RAISE EXCEPTION 'RESERVED_PROVIDER_INVESTIGATION_CLAIM_PROOF_UNVERIFIED';END IF;
   investigation_only:=true;reserved_provider_investigation:=true;
  ELSIF claimed_event.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' THEN
   IF claimed_event.signal_next_action<>'INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM (reality_internal.read_final_loop_verified_suspension_v1(
      claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
      claimed_event.continuity_head_sha256,claimed_event.continuity_revision)->>'receipt_sha256')
   THEN RAISE EXCEPTION 'SUSPENSION_INVESTIGATION_CLAIM_PROOF_UNVERIFIED';END IF;
   investigation_only:=true;
  ELSIF claimed_event.signal_kind='VERIFIED_INVESTIGATION_REVIEW' THEN
   IF claimed_event.source_ref LIKE 'connector:%' THEN
    evidence:=reality_internal.read_final_loop_verified_provider_investigation_v1(
      claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
      claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   ELSE
    evidence:=reality_internal.read_final_loop_verified_investigation_v1(
      claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
      claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   END IF;
   IF claimed_event.signal_next_action<>'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM evidence->>'investigation_receipt_sha256'
    OR claimed_event.previous_receipt_sha256 IS DISTINCT FROM (CASE WHEN claimed_event.source_ref LIKE 'connector:%' THEN evidence->>'reservation_receipt_sha256' ELSE evidence->>'suspension_receipt_sha256' END)
    OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
   THEN RAISE EXCEPTION 'INDEPENDENT_INVESTIGATION_REVIEW_CLAIM_PROOF_UNVERIFIED';END IF;
   independent_review_only:=true;
  ELSIF claimed_event.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' THEN
   evidence:=reality_internal.read_final_loop_verified_terminal_review_v1(
    claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
    claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   IF claimed_event.signal_next_action<>'READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM evidence->>'review_receipt_sha256'
    OR claimed_event.previous_receipt_sha256 IS DISTINCT FROM evidence->>'investigation_receipt_sha256'
    OR evidence->>'review_worker_run_id'=p_worker_run_id::text
    OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
   THEN RAISE EXCEPTION 'TERMINAL_TECHNICAL_EVIDENCE_CLAIM_PROOF_UNVERIFIED';END IF;
   terminal_technical_evidence_only:=true;
  END IF;
 END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status',CASE WHEN n=1 THEN 'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED' ELSE 'CANONICAL_GOVERNED_WAKE_MISSING_STALE_OR_CONSUMED' END,
 'event_id',p_event_id,'worker_run_id',p_worker_run_id,'shift_id',p_shift_id,
 'investigation_only',investigation_only,'reserved_provider_investigation',reserved_provider_investigation,'independent_review_only',independent_review_only,'terminal_technical_evidence_only',terminal_technical_evidence_only,
 'parent_continuation_stage',CASE WHEN n=1 AND p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN claimed_event.parent_continuation_stage ELSE NULL END,
 'ledger_return_only',ledger_return_only,
 'execution_authorized',false,'original_job_completed',false,'production_changed',false)||ledger_context;
END $function$;
-- A diagnostic delivery that never crossed its canonical claim boundary may
-- be re-notified once after the exact old nonce expires. This is transport
-- reconciliation, not a retry of the investigation or any provider effect.
-- The existing release ledger preserves both delivery identities.
CREATE OR REPLACE FUNCTION reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(p_release_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $unclaimed_delivery$
DECLARE d jsonb; proof jsonb; n integer;
BEGIN
 IF current_user<>'postgres' OR p_release_claim IS NULL THEN RETURN NULL;END IF;
 d:=reality_internal.read_qualifier_diagnostic_release_v1(p_release_claim);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-unclaimed-diagnostic-delivery-recovery-v1','event_id',e.event_id,
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
  'release_claim_id',a.claim_id,'release_sha',a.release_sha,'event_causality_sha256',e.event_causality_sha256,
  'previous_network_request_id',e.governed_wake_request_id,'previous_nonce',e.governed_wake_nonce,
  'previous_queued_at',e.governed_wake_queued_at,'provider_response_at',h.created,
  'provider_http_status',h.status_code,'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(h.content,'UTF8')),'hex'),
  'prior_retry_recovery_receipt_sha256',p.predispatch_delivery_recovery_receipt->>'receipt_sha256',
  'investigation_attempts_preserved',i.investigation_attempts,
  'canonical_claim_observed_absent',true,'previous_nonce_expired',true,
  'diagnostic_only',true,'provider_outcome_verified',false,'provider_nonexecution_verified',false,
  'new_attempt_authorized',false,'replay_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false))->0
 INTO n,proof
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.claim_id=p_release_claim
  AND a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.runtime_scope @> '{"diagnostic_only":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.activation_dispatch->'unclaimed_diagnostic_delivery_recovery' IS NULL
 JOIN reality_internal.final_loop_resume_events_v1 p ON p.owner_id=e.owner_id AND p.shift_id=e.shift_id
  AND p.original_work_id=e.original_work_id AND p.source_ref=e.source_ref AND p.signal_kind=e.signal_kind
  AND p.state='SHADOW_STALE' AND p.continuity_head_sha256=e.continuity_head_sha256 AND p.continuity_revision=e.continuity_revision
  AND p.previous_receipt_sha256=e.previous_receipt_sha256 AND p.source_receipt_sha256=e.source_receipt_sha256
  AND p.predispatch_delivery_recovery_receipt @> pg_catalog.jsonb_build_object(
   'schema','reality-diagnostic-failed-investigation-recovery-v1','event_id',p.event_id,
   'previous_release_claim_id',p.release_continuation_claim_id,'successor_release_claim_id',a.claim_id,
   'successor_release_sha',a.release_sha,'previous_attempt_count_preserved',true,'diagnostic_only',true,
   'investigation_claim_observed_absent',false,'new_owner_authority',false,'new_attempt_authorized',false,
   'provider_outcome_verified',false,'provider_nonexecution_verified',false,'replay_authorized',false,
   'execution_authorized',false,'original_job_completed',false)
  AND p.predispatch_delivery_recovery_receipt->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((p.predispatch_delivery_recovery_receipt-'receipt_sha256')::text,'UTF8')),'hex')
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=e.owner_id AND i.shift_id=e.shift_id
  AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id' AND i.evidence_sha256=e.source_receipt_sha256
  AND i.phase='BLOCKED_NEEDS_EVIDENCE' AND i.investigation_attempts BETWEEN 1 AND 2
  AND i.investigation_receipt_sha256 IS NULL AND i.next_investigation_at<=pg_catalog.clock_timestamp()
  AND p.predispatch_delivery_recovery_receipt->'failed_investigation_retry_receipt'->>'attempts_used'=i.investigation_attempts::text
  AND p.predispatch_delivery_recovery_receipt->'failed_investigation_retry_receipt'->'last_investigation_failure'=i.investigation_failure_history->-1
 JOIN net._http_response h ON h.id=e.governed_wake_request_id AND h.status_code=503 AND h.timed_out IS FALSE
  AND pg_catalog.to_jsonb(h)->>'error_msg' IS NULL
  AND h.created>=e.governed_wake_queued_at AND h.created<=e.governed_wake_queued_at+interval '2 minutes'
  AND CASE WHEN h.content IS JSON THEN h.content::jsonb @>
   '{"ok":false,"error":"SHIFT_WORKER_PROVIDER_OR_DATABASE_UNVERIFIED","work_completed":false,"production_changed":false,"installation_authorized":false,"registered_capability_checkpoint":null}'::jsonb ELSE false END
 WHERE e.state='SHADOW_PENDING' AND e.observed_at IS NULL AND e.governed_wake_worker_run_id IS NULL
  AND e.predispatch_delivery_recovery_receipt IS NULL AND e.governed_wake_nonce IS NOT NULL
  AND e.governed_wake_queued_at<=pg_catalog.clock_timestamp()-interval '5 minutes'
  AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.signal_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
  AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
  AND e.owner_id::text=d->>'owner_id' AND e.shift_id::text=d->>'shift_id'
  AND e.original_work_id=d->>'original_work_id' AND e.source_ref=d->>'source_ref'
  AND e.continuity_head_sha256=d->>'continuity_head_sha256' AND e.continuity_revision::text=d->>'continuity_revision'
  AND e.previous_receipt_sha256=d->>'qualifier_receipt_sha256' AND e.source_receipt_sha256=d->>'diagnostic_evidence_sha256'
  AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
   e.previous_receipt_sha256||'|'||e.source_receipt_sha256||'|'||(p.predispatch_delivery_recovery_receipt->>'receipt_sha256'),'UTF8')),'hex')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 wake WHERE wake.release_claim_id=a.claim_id)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
    WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
  AND NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 run
    WHERE run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>=e.governed_wake_queued_at)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 other
    WHERE other.owner_id=e.owner_id AND other.shift_id=e.shift_id AND other.original_work_id=e.original_work_id
      AND other.signal_kind=e.signal_kind AND other.source_receipt_sha256=e.source_receipt_sha256
      AND other.event_id<>e.event_id AND other.state<>'SHADOW_STALE');
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN proof||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex'));
END $unclaimed_delivery$;
REVOKE ALL ON FUNCTION reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Reuse the exact present-state proof that authorized delivery of the
-- independently observed successor. This clears only the older transport
-- fence, not the old outcome or the current worker's normal work warrant.
CREATE OR REPLACE FUNCTION reality_internal.read_observed_successor_wake_predecessor_v1(p_prior_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $wake_predecessor_proof$
DECLARE a record; proof jsonb; result jsonb; n integer; stamp timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF current_user<>'postgres' OR p_prior_id IS NULL THEN RETURN NULL;END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_prior_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND r.runtime_scope->>'diagnostic_only'='true'
  AND r.provider_alias_observed_at IS NULL AND r.provider_alias_observed_deployment_id IS NULL
  AND r.claimed_at<r.expires_at AND r.expires_at+interval '2 minutes'<stamp
  AND r.activation_dispatch#>>'{recovery_qualification,classification}'='CLAIMED_ACTIVATION_OUTCOME_UNKNOWN'
  AND r.activation_dispatch->>'network_request_id'~'^[1-9][0-9]{0,17}$'
  AND NOT coalesce((pg_catalog.to_jsonb(r)->'activation_authority') ? 'rollback_claim_id',false)
  AND NOT EXISTS(SELECT 1 FROM net.http_request_queue q WHERE q.id::text=r.activation_dispatch->>'network_request_id')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.release_claim_id=r.claim_id);
 IF NOT FOUND THEN RETURN NULL;END IF;

 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'schema','reality-wake-observed-successor-predecessor-v1','status','EXACT_OBSERVED_SUCCESSOR_CAN_REENTER_WAKE_CHECKS',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'historical_outcome','UNKNOWN',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'source_ref',b.runtime_scope->>'source_ref',
  'original_work_id',b.runtime_scope->>'original_work_id','successor_request_id',b.request_id,
  'successor_claim_id',b.claim_id,'observed_deployment',b.provider_alias_observed_deployment_id,
  'present_worker_receipt_sha256',p.v->>'receipt_sha256','read_only',true,
  'replay_authorized',false,'execution_authorized',false,'production_changed',false))->0
 INTO n,result
 FROM reality_internal.governed_worker_release_approvals_v1 b
 CROSS JOIN LATERAL (SELECT b.activation_dispatch->'present_worker_verification_receipt' AS v) p
 WHERE b.request_id<>a.request_id AND b.owner_id=a.owner_id AND b.shift_id=a.shift_id AND b.scheduled_alias=a.scheduled_alias
  AND b.capability_key=a.capability_key AND b.state='CLAIMED_ONCE' AND b.claim_id IS NOT NULL
  AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$' AND b.proposal_fingerprint~'^sha256:[a-f0-9]{64}$'
  AND b.release_sha<>a.release_sha AND b.prepared_at>a.claimed_at AND b.claimed_at>=b.prepared_at
  AND b.provider_alias_observed_at>=b.claimed_at AND b.provider_alias_observed_at<=stamp
  AND b.provider_alias_observed_deployment_id=b.runtime_scope->>'target_deployment_id'
  AND b.runtime_scope->>'target_deployment_id'<>a.runtime_scope->>'target_deployment_id'
  AND b.runtime_scope @> pg_catalog.jsonb_build_object(
   'diagnostic_only',true,'diagnostic_test_preparation_v1',true,
   'target_environment','CANONICAL_BENCHMARK_PREVIEW','runtime_database_project_ref','hvkfreoagbrphwghjajw',
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,
   'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
   'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
   'continuity_revision',a.runtime_scope->'continuity_revision')
  AND p.v @> pg_catalog.jsonb_build_object(
   'schema','reality-present-worker-verifier-receipt-v1','status','PRESENT_WORKER_EVIDENCE_VERIFIED_NO_ACTIVATION',
   'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'old_outcome','UNKNOWN',
   'prepared_request_id',b.request_id,'prepared_proposal_fingerprint',b.proposal_fingerprint,'old_write_window_expired',true,
   'read_only',true,'activation_authorized',false,'execution_authorized',false,'replay_authorized',false,'production_changed',false)
  AND p.v->'worker_observation' @> pg_catalog.jsonb_build_object(
   'owner_id',b.owner_id,'shift_id',b.shift_id,'scheduled_alias',b.scheduled_alias,
   'prepared_request_id',b.request_id,'prepared_proposal_fingerprint',b.proposal_fingerprint,
   'claimed_activation_recovery_receipt_sha256',a.activation_dispatch#>>'{recovery_qualification,receipt_sha256}',
   'original_work_id',b.runtime_scope->>'original_work_id','source_ref',b.runtime_scope->>'source_ref',
   'continuity_root_id',b.runtime_scope->>'continuity_root_id','continuity_head_sha256',b.runtime_scope->>'continuity_head_sha256',
   'continuity_revision',b.runtime_scope->'continuity_revision',
   'observed_deployment_id',b.runtime_scope->>'rollback_previous_deployment_id',
   'observed_release_sha',b.previous_release_sha,'observed_release_ref',b.previous_release_ref,
   'historical_activation_outcome_verified',false,'activation_authorized',false,'execution_authorized',false,'replay_authorized',false,'production_changed',false)
  AND p.v->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((p.v-'receipt_sha256'::text)::text,'UTF8')),'hex')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=b.scheduled_alias AND newer.provider_alias_observed_at>b.provider_alias_observed_at);
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN result;
END $wake_predecessor_proof$;
REVOKE ALL ON FUNCTION reality_internal.read_observed_successor_wake_predecessor_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid DEFAULT NULL::uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w record; l record; e record; target text; token text; bypass text;
        req bigint; now_at timestamptz:=pg_catalog.clock_timestamp(); is_start boolean;
        approved_sha text; nonce uuid; wake_event_id uuid; release_claim uuid; review_release boolean:=false; admission_release boolean:=false; admission record; diagnostic_release boolean:=false; triage_release boolean:=false; diagnostic record; diagnostic_event uuid; activation_request uuid; activation_result jsonb; delivery_recovery jsonb;
BEGIN
 -- Both existing release activation and Final Loop notifications coordinate
 -- on the same stable worker alias. An unavailable fence is not permission.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended(
  'reality:qualified-activation:reality-signed-worker-maloney2323-5310s-projects.vercel.app',0)) THEN RETURN NULL;END IF;
 -- Reuse the existing Vault credentials; never expose or copy their values.
 -- Transport is deliberately inert until an independently qualified canonical
 -- release is activated, its completed signed worker receipt is observed, and
 -- the exact release is pinned in the canonical transport configuration.
 SELECT max(decrypted_secret) FILTER (WHERE name='reality_final_loop_canonical_worker_url_v1'),
        max(decrypted_secret) FILTER (WHERE name='reality_riley_preview_worker_token_20261107'),
        max(decrypted_secret) FILTER (WHERE name='reality_riley_preview_vercel_bypass_20261107'),
        max(decrypted_secret) FILTER (WHERE name='reality_final_loop_canonical_worker_release_sha_v1')
 INTO target,token,bypass,approved_sha FROM vault.decrypted_secrets
 WHERE name IN ('reality_final_loop_canonical_worker_url_v1','reality_riley_preview_worker_token_20261107',
 'reality_riley_preview_vercel_bypass_20261107','reality_final_loop_canonical_worker_release_sha_v1');
 IF token IS NULL OR token !~ '^[a-f0-9]{64}$'
 OR bypass IS NULL OR length(bypass)<10 THEN RETURN NULL; END IF;
 -- Never preempt the actual running worker. The release trigger drains a new
 -- event after its lease is released, not after an arbitrary cooldown.
 BEGIN
  SELECT * INTO l FROM reality_internal.governed_preview_shift_worker_leases_v1
  WHERE worker_key='preview-governed-employee-shift-worker' FOR UPDATE NOWAIT;
  IF FOUND AND l.lease_expires_at>pg_catalog.clock_timestamp() THEN RETURN NULL;END IF;
 EXCEPTION WHEN lock_not_available THEN RETURN NULL;
 END;
 now_at:=pg_catalog.clock_timestamp();
 -- A release switch already queued or uncertain owns the transport boundary.
 -- Never wake the prior alias until its independent provider readback exists.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
   AND a.provider_alias_observed_at IS NULL
   AND reality_internal.read_diagnostic_activation_present_eligibility_v1(a.request_id,NULL,NULL) IS NULL
   AND reality_internal.read_observed_successor_wake_predecessor_v1(a.request_id) IS NULL
   AND pg_catalog.to_jsonb(a)->'activation_dispatch'->>'state' IN
     ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')
   -- A terminal prior diagnostic activation cannot fence a newer exact
   -- alias readback for the same obligation. Its historical outcome remains unknown.
   AND NOT (a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND a.runtime_scope->>'diagnostic_only'='true'
    AND EXISTS(SELECT 1 FROM net._http_response h
     JOIN reality_internal.governed_worker_release_approvals_v1 newer
       ON newer.scheduled_alias=a.scheduled_alias AND newer.owner_id=a.owner_id AND newer.shift_id=a.shift_id
       AND newer.capability_key=a.capability_key AND newer.state='CLAIMED_ONCE'
       AND newer.runtime_scope->>'diagnostic_only'='true'
       AND newer.runtime_scope->>'original_work_id'=a.runtime_scope->>'original_work_id'
       AND newer.runtime_scope->>'source_ref'=a.runtime_scope->>'source_ref'
       AND newer.runtime_scope->>'diagnostic_evidence_sha256'=a.runtime_scope->>'diagnostic_evidence_sha256'
       AND newer.provider_alias_observed_at>=newer.claimed_at
       AND newer.provider_alias_observed_deployment_id=newer.runtime_scope->>'target_deployment_id'
       AND newer.prepared_at>h.created AND newer.claimed_at>a.claimed_at
       AND newer.independent_ci_run_id IS NOT NULL AND newer.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
     WHERE h.id::text=a.activation_dispatch->>'network_request_id'
      AND h.status_code=503 AND h.timed_out IS FALSE AND h.error_msg IS NULL
      AND CASE WHEN h.content IS JSON THEN h.content::jsonb->>'status'='GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED' ELSE false END))) THEN RETURN NULL;END IF;
 -- A released worker can unblock an already-qualified activation. Reuse the
 -- exact packet and its existing independent grant check; no browser, replay,
 -- new trigger, or authority is introduced. Ambiguous packets are not chosen.
 IF pg_catalog.to_regprocedure('reality_internal.notify_qualified_benchmark_activation_v1(uuid)') IS NOT NULL THEN
  SELECT (pg_catalog.array_agg(a.request_id))[1] INTO activation_request
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
    AND (p_shift_id IS NULL OR a.shift_id=p_shift_id) AND a.state='PREPARED'
    AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND a.expires_at>now_at
    AND a.claim_id IS NULL AND a.approval_receipt_sha256 IS NULL
    AND pg_catalog.to_jsonb(a)->>'activation_dispatch' IS NULL
   HAVING count(*)=1;
  IF activation_request IS NOT NULL THEN
   activation_result:=reality_internal.notify_qualified_benchmark_activation_v1(activation_request);
   IF activation_result->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY',
      'EARLIER_ACTIVATION_DELIVERY_RECONCILIATION_REQUIRED','ACTIVATION_TRANSPORT_ALREADY_CLAIMED') THEN RETURN NULL;END IF;
  END IF;
 END IF;
 -- Select only the independently observed current alias binding. The same
 -- broker and worker lease are used before or after an original exists.
 -- A diagnostic release has a separate evidence-only event, using the same
 -- single-flight broker, alias, nonce, transport and existing incident.
 SELECT a.* INTO diagnostic FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND a.runtime_scope->>'diagnostic_only'='true'
 AND a.state='CLAIMED_ONCE'
 AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.provider_alias_observed_at>=a.claimed_at
 AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  diagnostic_release:=true;
  IF p_shift_id IS NOT NULL AND p_shift_id<>diagnostic.shift_id THEN RETURN NULL;END IF;
  SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
   WHERE x.owner_id=diagnostic.owner_id AND x.shift_id=diagnostic.shift_id
   AND x.plan_fingerprint=diagnostic.runtime_scope->>'plan_fingerprint'
   AND x.state='ACTIVE' AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   FOR UPDATE OF x SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  release_claim:=diagnostic.claim_id;
  triage_release:=diagnostic.runtime_scope->>'builder_failure_triage_v1'='true';
  IF triage_release THEN
   -- The exact stage helper rechecks the signed receipt and observed release.
   -- No generic fallback or transport retry is permitted in this lane.
   IF coalesce(diagnostic.runtime_scope->>'builder_failure_triage_proof_sha256','') !~ '^sha256:[a-f0-9]{64}
   diagnostic_event:=reality_internal.stage_diagnostic_test_preparation_v1(release_claim);
  ELSE
   IF diagnostic.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
    diagnostic_event:=reality_internal.stage_final_loop_independent_investigation_review_v1(diagnostic.request_id);
   END IF;
   IF diagnostic_event IS NULL THEN
    diagnostic_event:=reality_internal.stage_qualifier_diagnostic_event_v1(release_claim);
   END IF;
  END IF;
  IF diagnostic_event IS NULL AND diagnostic.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
   delivery_recovery:=reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(release_claim);
   IF delivery_recovery IS NOT NULL THEN diagnostic_event:=(delivery_recovery->>'event_id')::uuid;END IF;
  END IF;
  IF diagnostic_event IS NULL THEN
   IF diagnostic.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    AND pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
    PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(diagnostic.request_id);
   END IF;
   RETURN NULL;
  END IF;
  SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
   WHERE ev.event_id=diagnostic_event AND ev.owner_id=w.owner_id AND ev.shift_id=w.shift_id
   AND ((triage_release IS TRUE AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
     AND ev.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY'
     AND ev.source_receipt_sha256=diagnostic.runtime_scope->>'builder_failure_receipt_sha256')
    OR (triage_release IS NOT TRUE AND
     ((diagnostic.runtime_scope->>'diagnostic_test_preparation_v1'='true' AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
       AND ev.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC')
    OR (diagnostic.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' AND
     (ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' OR
      (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND diagnostic.runtime_scope->>'diagnostic_review_continuation_v1'='true'))))))
   AND ev.release_continuation_claim_id=release_claim AND ev.state='SHADOW_PENDING'
   AND ev.governed_wake_worker_run_id IS NULL
   AND (ev.governed_wake_request_id IS NULL OR
    (delivery_recovery IS NOT NULL AND ev.governed_wake_request_id::text=delivery_recovery->>'previous_network_request_id'
     AND ev.governed_wake_nonce::text=delivery_recovery->>'previous_nonce'))
   FOR UPDATE OF ev SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  target:='https://'||diagnostic.scheduled_alias||'/api/reality/governed-employee-shift-worker';
  approved_sha:=diagnostic.release_sha;
  is_start:=false;
 ELSE
 SELECT a.* INTO admission FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL' AND a.state='CLAIMED_ONCE'
 AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.provider_alias_observed_at>=a.claimed_at
 AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  admission_release:=true;
  IF p_shift_id IS NOT NULL AND p_shift_id<>admission.shift_id THEN RETURN NULL;END IF;
  IF admission.source_admission_network_request_id IS NOT NULL OR
   NOT coalesce(reality_internal.source_admission_release_authority_current_v1(admission.claim_id),false) THEN RETURN NULL;END IF;
  IF NOT coalesce(reality_internal.source_admission_scope_current_v1(admission.owner_id,admission.shift_id,admission.runtime_scope),false)
  OR admission.runtime_scope->>'runtime_database_project_ref' IS DISTINCT FROM 'hvkfreoagbrphwghjajw'
  OR admission.runtime_scope->>'child_execution_enabled' IS DISTINCT FROM 'false'
  OR admission.runtime_scope->>'parent_delivery_enabled' IS DISTINCT FROM 'false'
  THEN RETURN NULL;END IF;
  SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
  WHERE x.owner_id=admission.owner_id AND x.shift_id=admission.shift_id
  AND x.plan_fingerprint=admission.runtime_scope->>'plan_fingerprint'
  AND x.state='ACTIVE' AND (x.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' OR
   (x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND (admission.runtime_scope->>'additional_source_authority'='EXACT_SOURCE_ADMISSION_ONLY' AND admission.runtime_scope->>'additional_source_authority_minutes'='480')))
  FOR UPDATE OF x SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  release_claim:=admission.claim_id;
  SELECT a.* INTO admission FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.claim_id=release_claim AND a.source_admission_network_request_id IS NULL
  FOR UPDATE OF a SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  IF NOT coalesce(reality_internal.source_admission_scope_current_v1(admission.owner_id,admission.shift_id,admission.runtime_scope),false)
   OR NOT coalesce(reality_internal.source_admission_release_authority_current_v1(admission.claim_id),false) THEN RETURN NULL;END IF;
  target:='https://'||admission.scheduled_alias||'/api/reality/governed-employee-shift-worker';
  approved_sha:=admission.release_sha;
  is_start:=false;
 ELSE
 IF (SELECT count(*) FROM reality_internal.governed_employee_shifts_v1 s
     JOIN reality_internal.governed_employee_completion_warrants_v1 x
       ON x.shift_id=s.shift_id AND x.owner_id=s.owner_id AND x.plan_fingerprint=s.plan_fingerprint
     WHERE s.closed_at IS NULL AND s.authorized_at IS NOT NULL
       AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
       AND s.planned_start_at<=now_at AND s.planned_end_at>now_at
       AND (s.planned_end_at='infinity'::timestamptz OR (x.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' AND EXISTS(
        SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
        WHERE a.owner_id=s.owner_id AND a.shift_id=s.shift_id AND a.state='CLAIMED_ONCE'
         AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
         AND a.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
         AND a.provider_alias_observed_at>=a.claimed_at
         AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
         AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
          WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
       AND x.state='ACTIVE')<>1 THEN RETURN NULL; END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE (p_shift_id IS NULL OR x.shift_id=p_shift_id)
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
  AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=now_at AND s.planned_end_at>now_at
  AND (s.planned_end_at='infinity'::timestamptz OR (x.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' AND EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=s.owner_id AND a.shift_id=s.shift_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND a.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
    AND a.provider_alias_observed_at>=a.claimed_at
    AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
  AND x.state='ACTIVE' AND x.mode IN ('UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',
   'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')
  AND x.plan_fingerprint ~ '^sha256:[a-f0-9]{64}$'
 FOR UPDATE OF x SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- A verified one-use review release supplies its own pinned alias/commit.
 -- The provider GET readback is recorded only by the trusted release
 -- controller after delivery. The receiver still must attest before work.
 SELECT a.claim_id,a.release_sha INTO release_claim,approved_sha
 FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=w.owner_id AND a.shift_id=w.shift_id
 AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND a.state='CLAIMED_ONCE' AND a.claim_id IS NOT NULL
 AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.provider_alias_observed_at>=a.claimed_at
 AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false'
 AND a.runtime_scope->>'parent_delivery_enabled'='false'
 AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  review_release:=true;
  target:='https://'||'reality-signed-worker-maloney2323-5310s-projects.vercel.app'||'/api/reality/governed-employee-shift-worker';
 ELSE
 -- A finite business warrant cannot fall through to the generic legacy wake.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 sh
  WHERE sh.shift_id=w.shift_id AND sh.planned_end_at<>'infinity'::timestamptz) THEN RETURN NULL;END IF;
 -- Legacy releases still require their existing Vault pin and completed witness.
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_canonical_worker_url_v1'),
        max(decrypted_secret) FILTER(WHERE name='reality_final_loop_canonical_worker_release_sha_v1')
 INTO target,approved_sha FROM vault.decrypted_secrets
 WHERE name IN('reality_final_loop_canonical_worker_url_v1','reality_final_loop_canonical_worker_release_sha_v1');
 IF target IS DISTINCT FROM 'https://reality-signed-worker-maloney2323-5310s-projects.vercel.app/api/reality/governed-employee-shift-worker'
 OR approved_sha IS NULL OR approved_sha !~ '^[a-f0-9]{40}$' THEN RETURN NULL; END IF;
 SELECT a.claim_id INTO release_claim FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.release_sha=approved_sha
 AND a.state='CLAIMED_ONCE' AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 AND EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v
   JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=v.worker_run_id
   WHERE v.release_claim_id=a.claim_id AND v.owner_id=w.owner_id AND v.shift_id=w.shift_id
   AND v.running_release_sha=a.release_sha AND v.running_release_ref=a.release_ref
   AND a.capability_key=ANY(v.registered_capabilities) AND run.status='COMPLETED'
   AND run.worker_stage='WORKER_RESPONSE_PUBLICATION' AND run.finished_at IS NOT NULL)
 ORDER BY a.claimed_at DESC LIMIT 1;
 IF NOT FOUND THEN RETURN NULL;END IF;
 END IF;
 is_start:=NOT review_release AND w.governed_start_requested_at IS NOT NULL AND w.governed_start_request_id IS NULL
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shift_worker_pulses_v1 p
   WHERE p.shift_id=w.shift_id AND p.owner_id=w.owner_id
    AND p.last_worker_seen_at>=w.governed_start_requested_at);
 IF NOT is_start THEN
  IF review_release AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' THEN
   PERFORM reality_internal.stage_final_loop_reserved_provider_investigation_v1(release_claim);
  END IF;
  -- Reuse the existing event inbox; one new current source receipt is a hint.
  -- The receiver MUST run the shared Continuity guard and governed policy again.
  SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
  JOIN reality_internal.final_loop_resume_conditions_v1 c
   ON c.owner_id=ev.owner_id AND c.shift_id=ev.shift_id AND c.original_work_id=ev.original_work_id
    AND c.source_ref=ev.source_ref AND c.condition_kind=ev.signal_kind
    AND c.continuity_revision=ev.continuity_revision
    AND c.continuity_head_sha256=ev.continuity_head_sha256
    AND c.subscribed_receipt_sha256=ev.previous_receipt_sha256
  WHERE ev.shift_id=w.shift_id AND ev.owner_id=w.owner_id AND ev.state='SHADOW_PENDING'
   AND ev.governed_wake_requested_at IS NOT NULL AND ev.governed_wake_request_id IS NULL
   AND (ev.release_continuation_claim_id IS NULL OR (review_release AND ev.release_continuation_claim_id=release_claim))
   AND ev.source_receipt_sha256<>ev.previous_receipt_sha256
   AND (NOT review_release OR (
    ((ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM')
     OR (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND ev.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim))
    AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
     WHERE a.claim_id=release_claim AND a.runtime_scope->>'original_work_id'=ev.original_work_id
     AND a.runtime_scope->>'source_ref'=ev.source_ref)))
   -- A distinct current qualifier receipt at a terminal boundary can request
   -- evidence-only investigation. The worker MUST preserve the hard budget;
   -- the existing verifier route cannot dispatch old CI for this action.
   AND ((ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND review_release
     AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY' AND ev.release_continuation_claim_id=release_claim) OR
    ev.signal_kind='INDEPENDENT_FROZEN_CI_RECEIPT' OR
    (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND review_release
     AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND review_release
     AND ev.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action IN
     ('VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
      'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY',
      'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM')))
   AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||
    ev.continuity_revision::text||'|'||ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item
    WHERE item->>'source_ref'=ev.source_ref)
   -- The settled receipt return is not new review or maintenance authority.
   -- Its exact current proof, not the mutable maintenance qualifier, gates
   -- this one signed delivery. All other routes retain their old predicates.
   AND ((ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND review_release
     AND ev.parent_continuation_stage IS NULL AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
     AND reality_internal.read_final_loop_reserved_provider_investigation_v1(ev.owner_id,ev.shift_id,ev.original_work_id,
       ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision) @>
       pg_catalog.jsonb_build_object('receipt_sha256',ev.source_receipt_sha256,'qualifier_receipt_sha256',ev.previous_receipt_sha256,
        'execution_authorized',false,'new_attempt_authorized',false,'replay_authorized',false))
    OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.parent_continuation_stage IS NULL AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
     AND ev.source_ref LIKE 'connector:%'
     AND reality_internal.read_final_loop_verified_provider_investigation_v1(ev.owner_id,ev.shift_id,ev.original_work_id,
       ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision) @>
       pg_catalog.jsonb_build_object('investigation_receipt_sha256',ev.source_receipt_sha256,'reservation_receipt_sha256',ev.previous_receipt_sha256,
        'execution_authorized',false,'new_attempt_authorized',false,'replay_authorized',false))
    OR (ev.parent_continuation_stage IN ('INTEGRATE_PREPARE','PUBLISH','VERIFY','RETURN') AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND reality_internal.read_final_loop_parent_continuation_v1(release_claim) @>
       pg_catalog.jsonb_build_object('stage',ev.parent_continuation_stage,'shift_id',ev.shift_id,'owner_id',ev.owner_id,
        'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
        'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision,
        'prior_receipt_sha256',ev.previous_receipt_sha256,'qualifier_receipt_sha256',ev.source_receipt_sha256,
        'new_authority_granted',false,'production_changed',false))
    OR (ev.parent_continuation_stage IS NULL AND ((ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND EXISTS(
     SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
     WHERE q.owner_id=ev.owner_id AND q.source_ref=ev.source_ref
      AND q.reconciliation_receipt_sha256=ev.source_receipt_sha256
      AND q.reconciliation_snapshot->>'shift_id'=ev.shift_id::text
      AND q.reconciliation_snapshot->>'original_candidate_work_id'=ev.original_work_id
      AND q.reconciliation_next_action=ev.signal_next_action
      AND (
       (ev.signal_next_action='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'
        AND NOT coalesce(q.reconciliation_snapshot->'unsatisfied_gates' ? 'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED',false))
       OR (ev.signal_next_action='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
        AND q.reconciliation_snapshot->>'recovery_terminal_boundary'='true'
        AND q.reconciliation_snapshot->'unsatisfied_gates' ? 'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'original_work_id'=ev.original_work_id
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'remaining_attempts'='0'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'replay_permitted'='false'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'new_attempt_authorized'='false'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'last_attempt_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'last_decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$')
       -- A different, independently accepted review effect may qualify
       -- even when its maintenance strategy is terminal. Do not transport
       -- it through an unqualified maintenance/packet-only release.
       OR (ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
        AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
        AND q.reconciliation_snapshot->>'review_authority_scope'='EXACT_ACCEPTED_READ_ONLY_REVIEW'
        AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
        AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'owner_id'=ev.owner_id::text
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'shift_id'=ev.shift_id::text
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'parent_original_work_id'=ev.original_work_id
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_ref'=ev.source_ref
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'plan_fingerprint'=w.plan_fingerprint
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'execution_authorized'='false'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'owner_approval_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
        AND pg_catalog.to_regprocedure('public.reality_claim_final_loop_child_review_v1(uuid,uuid,jsonb)') IS NOT NULL
        AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
         WHERE a.claim_id=release_claim AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id
          AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
          AND a.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
          AND a.runtime_scope->>'original_work_id'=ev.original_work_id
          AND a.runtime_scope->>'source_ref'=ev.source_ref
          AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
          AND a.runtime_scope->>'independent_qualification_branch_verified'='true'
          AND a.runtime_scope->>'independent_gateway_ci_verified'='true'
          AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
          AND a.provider_alias_observed_at>=a.claimed_at
          AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
          AND a.runtime_scope->>'child_execution_enabled'='false'
          AND a.runtime_scope->>'parent_delivery_enabled'='false'
          AND a.runtime_scope->>'production_changed'='false'
          AND a.independent_isolation_proof_sha256 ~ '^sha256:[a-f0-9]{64}$')))
      AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
        pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
    )) OR (ev.signal_kind='INDEPENDENT_FROZEN_CI_RECEIPT' AND EXISTS(
     SELECT 1 FROM reality_internal.owner_maintenance_independent_case_ci_v1 ci
     WHERE ci.owner_id=ev.owner_id AND ci.shift_id=ev.shift_id AND ci.source_ref=ev.source_ref
      AND ci.case_specific_ci_receipt_sha256=ev.source_receipt_sha256
      AND ci.source_epoch_frozen_red_verified AND ci.code_correction_green_verified
      AND NOT ci.original_customer_job_completed AND NOT ci.artifact_installation_authorized
      AND NOT ci.production_changed))
    OR (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_suspension_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
        AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))
        AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256))
    OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_investigation_v1(
       ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'investigation_receipt_sha256')
     AND ev.previous_receipt_sha256=(reality_internal.read_final_loop_verified_investigation_v1(
       ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'suspension_receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
      WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
       AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))))
    OR (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_terminal_review_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'review_receipt_sha256')
     AND ev.previous_receipt_sha256=(reality_internal.read_final_loop_verified_terminal_review_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'investigation_receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
        AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))))
   )))
  ORDER BY ev.created_at,ev.event_id LIMIT 1 FOR UPDATE OF ev SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
 END IF;
 END IF; -- end legacy original-bound selection
 END IF; -- end diagnostic vs existing release selection
 -- A new authorized start or current evidence can clear only the idle cooldown.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET next_wake_at=now_at WHERE worker_key='preview-governed-employee-shift-worker'
  AND lease_expires_at<=now_at;
 nonce:=pg_catalog.gen_random_uuid();
 -- A pre-original event has no legacy resume row. PL/pgSQL must not
 -- resolve fields of an unassigned record in a CASE expression.
 IF admission_release THEN
  wake_event_id:=(admission.runtime_scope->>'source_plan_id')::uuid;
 ELSIF is_start THEN
  wake_event_id:=w.shift_id;
 ELSE
  wake_event_id:=e.event_id;
 END IF;
 req:=net.http_post(url:=target,body:='{}'::jsonb,headers:=pg_catalog.jsonb_build_object(
  'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,
  'Content-Type','application/json','x-reality-governed-owner-id',w.owner_id::text,
  'x-reality-governed-shift-id',w.shift_id::text,'x-reality-governed-plan-fingerprint',w.plan_fingerprint,
  'x-reality-governed-event-id',wake_event_id::text,'x-reality-governed-wake-nonce',nonce::text,
  'x-reality-governed-wake-kind',CASE WHEN diagnostic_release THEN 'DIAGNOSTIC' WHEN admission_release THEN 'SOURCE_ADMISSION' WHEN is_start THEN 'START' ELSE 'RESUME' END,
  'x-reality-governed-release-sha',approved_sha),
  timeout_milliseconds:=45000);
 IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'GOVERNED_WAKE_TRANSPORT_UNVERIFIED';END IF;
 IF admission_release THEN
  UPDATE reality_internal.governed_worker_release_approvals_v1
  SET source_admission_event_id=wake_event_id,source_admission_nonce=nonce,
   source_admission_network_request_id=req,source_admission_queued_at=now_at
  WHERE claim_id=admission.claim_id AND source_admission_network_request_id IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SOURCE_ADMISSION_QUEUE_RACE_NO_REPLAY';END IF;
 ELSIF is_start THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_request_id=req,governed_start_queued_at=now_at,governed_start_nonce=nonce WHERE shift_id=w.shift_id;
 ELSE
  IF delivery_recovery IS NOT NULL THEN
   -- Keep the expired delivery and exact proof in the existing release
   -- ledger. Only the new nonce can claim the unconsumed event. Queue and
   -- evidence are committed together; no incident attempt is reset.
   UPDATE reality_internal.governed_worker_release_approvals_v1
   SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(
    'unclaimed_diagnostic_delivery_recovery',delivery_recovery||pg_catalog.jsonb_build_object(
     'replacement_network_request_id',req,'replacement_nonce',nonce,'replacement_queued_at',now_at))
   WHERE claim_id=release_claim AND activation_dispatch->'unclaimed_diagnostic_delivery_recovery' IS NULL;
   IF NOT FOUND THEN RAISE EXCEPTION 'DIAGNOSTIC_DELIVERY_RECOVERY_ALREADY_CONSUMED';END IF;
  END IF;
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_request_id=req,governed_wake_queued_at=now_at,governed_wake_nonce=nonce WHERE event_id=e.event_id
    AND governed_wake_worker_run_id IS NULL
    AND (delivery_recovery IS NULL OR (governed_wake_request_id::text=delivery_recovery->>'previous_network_request_id'
      AND governed_wake_nonce::text=delivery_recovery->>'previous_nonce'));
  IF NOT FOUND THEN RAISE EXCEPTION 'GOVERNED_WAKE_EVENT_QUEUE_CONFLICT';END IF;
 END IF;
 RETURN req;
END $function$;
-- Exact independent review evidence connection; legacy suspension paths retained.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_verified_investigation_v1(p_owner_id uuid, p_shift_id uuid, p_original_work_id text, p_source_ref text, p_head text, p_revision bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 WITH suspension AS MATERIALIZED (
  SELECT reality_internal.read_final_loop_verified_suspension_v1(p_owner_id,p_shift_id,p_original_work_id,p_source_ref,p_head,p_revision) AS value
 ), legacy AS MATERIALIZED (
 SELECT pg_catalog.jsonb_build_object('incident_id',i.incident_id,
  'investigation_receipt_sha256',i.investigation_receipt_sha256,'investigation_worker_run_id',run.run_id,
  'investigation_event_id',ev.event_id,'suspension_receipt_sha256',ev.source_receipt_sha256,
  'frozen_source_head_sha',q.reconciliation_snapshot->>'source_head_sha',
  'unresolved_proof_gates',q.reconciliation_snapshot->'unsatisfied_gates') AS value
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.event_id::text=i.source_evidence->>'event_id'
  AND ev.owner_id=i.owner_id AND ev.shift_id=i.shift_id AND ev.original_work_id=p_original_work_id
  AND ev.source_ref=p_source_ref AND ev.continuity_head_sha256=p_head AND ev.continuity_revision=p_revision
  AND ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
  AND ev.state='SHADOW_OBSERVED' AND ev.observed_at>=i.investigated_at
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=ev.governed_wake_worker_run_id
  AND run.status='COMPLETED' AND run.finished_at>=ev.observed_at
  AND run.worker_stage='SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.release_claim_id=ev.release_continuation_claim_id AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.owner_continuity_qualification_routes_v1 q ON q.owner_id=i.owner_id AND q.source_ref=p_source_ref
  AND q.reconciliation_snapshot->>'shift_id'=p_shift_id::text
  AND q.reconciliation_snapshot->>'original_candidate_work_id'=p_original_work_id
  AND q.reconciliation_snapshot->>'source_proof_bound'='true'
  AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
  AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
  AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_head_sha'=q.reconciliation_snapshot->>'source_head_sha'
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'parent_original_work_id'=p_original_work_id
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_ref'=p_source_ref
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'execution_authorized'='false'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'remaining_attempts'='0'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'replay_permitted'='false'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'new_attempt_authorized'='false'
  AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
 CROSS JOIN suspension sus
 WHERE i.owner_id=p_owner_id AND i.shift_id=p_shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF' AND i.qualified_job_id IS NULL
  AND i.reviewer_function_id IS NOT NULL AND i.reviewer_function_id<>i.assigned_function_id
  AND i.source_evidence->>'original_work_id'=p_original_work_id
  AND i.source_evidence->>'source_ref'=p_source_ref AND i.source_evidence->>'continuity_head_sha256'=p_head
  AND i.source_evidence->>'worker_run_id'=run.run_id::text
  AND i.source_evidence->>'verified_suspension_receipt_sha256'=ev.source_receipt_sha256
  AND i.source_evidence->>'previous_attempt_budget_preserved'='true'
  AND i.source_evidence->>'replay_authorized'='false' AND i.source_evidence->>'new_attempt_authorized'='false'
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  AND i.investigation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_object('owner_id',i.owner_id,'incident_id',i.incident_id,
    'evidence_sha256',i.evidence_sha256,'model_response_id',i.model_response_id,
    'assigned_employee',i.assigned_employee,'reviewer',i.independent_reviewer,
    'diagnosis',i.diagnosis,'proposed_upgrade',i.proposed_upgrade,
    'required_independent_test',i.independent_test_requirement,'limitations',i.limitations,
    'new_original_jobs_created',0,'installation_authorized',false)::text,'UTF8')),'hex')
  AND ev.source_receipt_sha256=(sus.value->>'receipt_sha256')
 ORDER BY q.reconciliation_checked_at DESC NULLS LAST,i.investigated_at DESC LIMIT 1
), current_guard AS MATERIALIZED (
 SELECT public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id) AS value WHERE NOT EXISTS(SELECT 1 FROM legacy)
 AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
  WHERE i.owner_id=p_owner_id AND i.shift_id=p_shift_id
   AND i.source_evidence->>'original_work_id'=p_original_work_id
   AND i.source_evidence->>'source_ref'=p_source_ref AND i.source_evidence->>'continuity_head_sha256'=p_head
   AND i.source_evidence->>'continuity_revision'=p_revision::text
   AND i.source_evidence->>'blocker_code'='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED'
   AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF')
), current_invocation AS (
 SELECT pg_catalog.jsonb_build_object('incident_id',i.incident_id,
  'investigation_receipt_sha256',i.investigation_receipt_sha256,'investigation_worker_run_id',run.run_id,
  'investigation_event_id',ev.event_id,'suspension_receipt_sha256',tr.receipt_sha256,
  'frozen_source_head_sha',q.reconciliation_snapshot->>'source_head_sha',
  'unresolved_proof_gates',q.reconciliation_snapshot->'unsatisfied_gates',
  'evidence_kind','RETURNED_UNRESOLVED_INVOCATION','qualifier_receipt_sha256',ev.source_receipt_sha256,
  'invocation_observation_sha256',sp.value->>'observation_sha256') AS value
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.event_id::text=i.source_evidence->>'event_id'
  AND ev.owner_id=i.owner_id AND ev.shift_id=i.shift_id AND ev.original_work_id=p_original_work_id
  AND ev.source_ref=p_source_ref AND ev.continuity_head_sha256=p_head AND ev.continuity_revision=p_revision
  AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND ev.state IN ('SHADOW_PENDING','SHADOW_STALE') AND ev.observed_at IS NULL
  AND ev.governed_wake_request_id IS NOT NULL
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=ev.governed_wake_worker_run_id
  AND run.status='COMPLETED' AND run.finished_at>=i.investigated_at
  AND run.started_at<=i.investigated_at AND run.worker_stage='WORKER_RESPONSE_PUBLICATION'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.release_claim_id=ev.release_continuation_claim_id AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=wake.release_claim_id
  AND a.owner_id=i.owner_id AND a.shift_id=i.shift_id AND a.state='CLAIMED_ONCE'
  AND a.release_sha=wake.running_release_sha AND a.release_ref=wake.running_release_ref
  AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_at<=run.started_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'original_work_id'=p_original_work_id AND a.runtime_scope->>'source_ref'=p_source_ref
  AND a.runtime_scope->>'continuity_head_sha256'=p_head AND a.runtime_scope->>'continuity_revision'=p_revision::text
  AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.source_receipt_sha256
  AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
  AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
  AND a.runtime_scope->>'production_changed'='false'
 JOIN reality_internal.owner_continuity_qualification_routes_v1 q ON q.owner_id=i.owner_id AND q.source_ref=p_source_ref
  AND q.reconciliation_receipt_sha256=ev.source_receipt_sha256
  AND q.reconciliation_snapshot->>'shift_id'=p_shift_id::text
  AND q.reconciliation_snapshot->>'original_candidate_work_id'=p_original_work_id
  AND q.reconciliation_snapshot->>'source_proof_bound'='true'
  AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
  AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
  AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_head_sha'=q.reconciliation_snapshot->>'source_head_sha'
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'parent_original_work_id'=p_original_work_id
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_ref'=p_source_ref
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'execution_authorized'='false'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'remaining_attempts'='0'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'replay_permitted'='false'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'new_attempt_authorized'='false'
  AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
 CROSS JOIN current_guard g
 CROSS JOIN LATERAL pg_catalog.jsonb_array_elements(coalesce(g.value->'obligations','[]'::jsonb)) ob(value)
 CROSS JOIN LATERAL (SELECT ob.value->'execution_spine_readback' AS value) sp
 JOIN public.universe_events u ON u.continuity_root_id::text=g.value->>'continuity_root_id'
  AND 'sha256:'||u.lineage_hash=p_head AND u.entity_type='reality_final_loop_terminal_technical_observation_v1'
  AND u.epistemic_status='OBSERVED' AND u.parent_event_id::text=sp.value->>'canonical_return_event_id'
  AND u.payload->>'prior_head_sha256'=sp.value->>'canonical_return_head_sha256'
  AND u.payload->>'prior_revision'=(p_revision-1)::text
  AND u.payload->>'owner_id'=p_owner_id::text AND u.payload->>'shift_id'=p_shift_id::text
  AND u.payload->>'original_work_id'=p_original_work_id AND u.payload->>'source_ref'=p_source_ref
  AND u.payload->>'technical_evidence_only'='true' AND u.payload->>'original_job_completed'='false'
  AND u.payload->>'provider_outcome_verified'='false' AND u.payload->>'execution_authorized'='false'
  AND u.payload->>'replay_authorized'='false' AND u.payload->>'new_attempt_authorized'='false'
  AND u.payload->>'production_changed'='false' AND u.payload->>'previous_attempt_budget_preserved'='true'
  AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
 JOIN reality_internal.shift_continuity_independent_reviews_v1 prior ON prior.receipt_sha256=u.payload->>'review_receipt_sha256'
  AND prior.owner_id=p_owner_id AND prior.shift_id=p_shift_id AND prior.original_work_id=p_original_work_id
  AND prior.source_ref=p_source_ref AND prior.continuity_head_sha256=sp.value->>'canonical_return_head_sha256'
  AND prior.status='SOURCE_MATCHED_NEEDS_FROZEN_TEST' AND prior.source_head_sha=prior.frozen_source_head_sha
  AND prior.frozen_source_head_sha=q.reconciliation_snapshot->>'source_head_sha'
  AND prior.investigation_receipt_sha256=u.payload->>'investigation_receipt_sha256'
  AND prior.independent_verdict->>'original_job_completed'='false'
  AND prior.independent_verdict->>'replay_authorized'='false'
  AND prior.receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prior.independent_verdict::text,'UTF8')),'hex')
 JOIN reality_internal.final_loop_transition_receipts_v1 tr ON tr.receipt_sha256=prior.independent_verdict->>'suspension_receipt_sha256'
  AND tr.owner_id=p_owner_id AND tr.shift_id=p_shift_id AND tr.original_work_id=p_original_work_id AND tr.source_ref=p_source_ref
  AND tr.continuity_root_id=u.continuity_root_id AND tr.expected_revision=p_revision-2
  AND tr.decision='SUSPEND' AND tr.reason_code='PROVIDER_EFFECT_UNCERTAIN'
 WHERE i.owner_id=p_owner_id AND i.shift_id=p_shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF' AND i.qualified_job_id IS NULL
  AND i.reviewer_function_id IS NOT NULL AND i.reviewer_function_id<>i.assigned_function_id
  AND i.source_evidence->>'blocker_code'='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED'
  AND i.source_evidence->>'original_work_id'=p_original_work_id AND i.source_evidence->>'source_ref'=p_source_ref
  AND i.source_evidence->>'continuity_head_sha256'=p_head AND i.source_evidence->>'continuity_revision'=p_revision::text
  AND i.source_evidence->>'continuity_root_id'=g.value->>'continuity_root_id'
  AND i.source_evidence->>'worker_run_id'=run.run_id::text AND i.source_evidence->>'release_sha'=wake.running_release_sha
  AND i.source_evidence->>'release_receipt_sha256'=wake.release_receipt_sha256
  AND i.source_evidence->>'investigation_only'='true' AND i.source_evidence->>'provider_outcome_verified'='false'
  AND i.source_evidence->>'original_job_completed'='false' AND i.source_evidence->>'installation_authorized'='false'
  AND i.source_evidence->>'production_changed'='false' AND i.source_evidence->>'previous_attempt_budget_preserved'='true'
  AND i.source_evidence->>'replay_authorized'='false' AND i.source_evidence->>'new_attempt_authorized'='false'
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  AND i.investigation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_object('owner_id',i.owner_id,'incident_id',i.incident_id,
    'evidence_sha256',i.evidence_sha256,'model_response_id',i.model_response_id,
    'assigned_employee',i.assigned_employee,'reviewer',i.independent_reviewer,
    'diagnosis',i.diagnosis,'proposed_upgrade',i.proposed_upgrade,
    'required_independent_test',i.independent_test_requirement,'limitations',i.limitations,
    'new_original_jobs_created',0,'installation_authorized',false)::text,'UTF8')),'hex')
  AND g.value->>'status'='FINAL_LOOP_SHARED_CONTINUITY_CHECKED' AND g.value->>'owner_id'=p_owner_id::text
  AND g.value->>'shift_id'=p_shift_id::text AND g.value->>'continuity_head_sha256'=p_head AND g.value->>'revision'=p_revision::text
  AND g.value->>'execution_authorized'='false'
  AND ob.value->>'original_work_id'=p_original_work_id AND ob.value->>'source_ref'=p_source_ref
  AND ob.value->>'continuity_identity_verified'='true' AND ob.value->>'qualifier_digest_verified'='true'
  AND ob.value->>'qualifier_receipt_sha256'=q.reconciliation_receipt_sha256
  AND ob.value->>'next_qualified_action'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND ob.value->>'independent_original_outcome_verified'='false'
  AND sp.value->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
  AND sp.value->>'canonical_return_committed'='true' AND sp.value->>'execution_authorized'='false'
  AND sp.value->>'replay_authorized'='false' AND sp.value->>'original_job_completed'='false'
  AND sp.value->>'observation_sha256'=i.source_evidence->>'invocation_observation_sha256'
  AND sp.value->>'canonical_return_event_id'=i.source_evidence->>'canonical_return_event_id'
  AND sp.value->>'canonical_return_head_sha256'=i.source_evidence->>'canonical_return_head_sha256'
  AND sp.value->'observations'=i.source_evidence->'invocation_observations'
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(sp.value->'observations','[]'::jsonb)) x(value)
   WHERE x.value->>'model_artifact_recorded'='false' AND x.value->>'provider_outcome_verified'='false'
    AND x.value->>'replay_authorized'='false' AND x.value->>'worker_completed'='true')
 ORDER BY i.investigated_at DESC LIMIT 1

)
 , qualifier_diagnostic AS MATERIALIZED (
 SELECT pg_catalog.jsonb_build_object(
  'evidence_kind','QUALIFIER_ARCHITECTURE_DIAGNOSTIC',
  'incident_id',i.incident_id,'investigation_receipt_sha256',i.investigation_receipt_sha256,
  'investigation_worker_run_id',run.run_id,'investigation_event_id',ev.event_id,
  'review_predecessor_receipt_sha256',ev.source_receipt_sha256,
  'qualifier_receipt_sha256',ev.previous_receipt_sha256,
  'frozen_source_head_sha',i.source_evidence->>'source_head_sha',
  'unresolved_proof_gates',i.source_evidence->'unresolved_proof_gates',
  'root_cause_verified',false,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false) AS value
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.owner_id=i.owner_id AND ev.shift_id=i.shift_id
  AND ev.original_work_id=p_original_work_id AND ev.source_ref=p_source_ref
  AND ev.continuity_head_sha256=p_head AND ev.continuity_revision=p_revision
  AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
  AND ev.signal_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
  AND ev.source_receipt_sha256=i.evidence_sha256
  AND ev.previous_receipt_sha256=i.source_evidence->>'qualifier_receipt_sha256'
  AND ev.state='SHADOW_OBSERVED' AND ev.observed_at>=i.investigated_at
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=ev.governed_wake_worker_run_id
  AND run.started_at<=i.investigated_at
  AND (
   (run.status='COMPLETED' AND run.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION'
    AND run.finished_at>=ev.observed_at)
   OR
   -- The observed, digest-checked investigation is evidence for review only.
   -- A durable interruption of an already-observed investigation is not a
   -- failed investigation. Preserve FAILED and unknown provider outcome.
   (run.status='FAILED' AND run.worker_stage='SHIFT_DB_BOUNDARY' AND run.finished_at>=ev.observed_at
    AND EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 sw
     WHERE sw.worker_run_id=run.run_id AND sw.owner_id=i.owner_id AND sw.shift_id=i.shift_id
      AND sw.release_claim_id=ev.release_continuation_claim_id
      AND run.interrupted_evidence_failure_v1 @> pg_catalog.jsonb_build_object(
       'schema','reality-signed-worker-interruption-v1','reason','LEASE_EXPIRED_UNSETTLED',
       'run_id',run.run_id,'owner_id',i.owner_id,'shift_id',i.shift_id,'original_work_id',ev.original_work_id,
       'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision::text,'lease_claim_id',sw.worker_lease_id,
       'release_claim_id',sw.release_claim_id,'release_sha',sw.running_release_sha,
       'release_receipt_sha256',sw.release_receipt_sha256,'event_id',ev.event_id,'event_state','SHADOW_OBSERVED',
       'signal_kind','QUALIFIER_DIAGNOSTIC_DEMAND','event_causality_sha256',ev.event_causality_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'worker_terminal_acknowledgement_observed',false,'worker_outcome','OUTCOME_UNKNOWN',
       'provider_outcome_verified',false,'replay_authorized',false,'execution_authorized',false,
       'installation_authorized',false,'original_job_completed',false,'production_changed',false)
      AND (run.interrupted_evidence_failure_v1->>'lease_expires_at')::timestamptz>=ev.observed_at
      AND (run.interrupted_evidence_failure_v1->>'lease_expires_at')::timestamptz<=run.finished_at
      AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(
       pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256')::text,'UTF8')),'hex')
      AND NOT EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1 reserved
       WHERE reserved.reserved_worker_run_id=run.run_id AND reserved.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY')))
   OR
   -- A released worker cannot invalidate the same receipt merely by missing its terminal acknowledgment.
   (run.status='STARTED' AND run.finished_at IS NULL AND run.worker_stage='SHIFT_DB_BOUNDARY'
    AND (
     (EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
      JOIN reality_internal.governed_signed_worker_release_wakes_v1 sw ON sw.worker_lease_id=l.claim_id
       AND sw.worker_run_id=run.run_id AND sw.release_claim_id=ev.release_continuation_claim_id
      WHERE l.worker_key='preview-governed-employee-shift-worker'
       AND l.released_at>=ev.observed_at AND l.lease_expires_at<=pg_catalog.statement_timestamp()
       AND l.released_at<=pg_catalog.statement_timestamp())
      AND NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 newer
       WHERE newer.started_at>run.started_at))
     OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 old
      CROSS JOIN LATERAL (SELECT old.predispatch_delivery_recovery_receipt AS proof) p
      JOIN reality_internal.governed_signed_worker_release_wakes_v1 sw ON sw.worker_run_id=run.run_id
       AND sw.release_claim_id=ev.release_continuation_claim_id
      WHERE old.event_id::text=i.source_evidence->'interrupted_operation_receipt'->>'event_id'
       AND old.owner_id=i.owner_id AND old.shift_id=i.shift_id AND old.original_work_id=ev.original_work_id
       AND old.source_ref=ev.source_ref AND old.continuity_head_sha256=ev.continuity_head_sha256
       AND old.continuity_revision=ev.continuity_revision AND old.state='SHADOW_STALE'
       AND p.proof @> pg_catalog.jsonb_build_object('schema','reality-interrupted-test-to-review-handoff-v1',
        'prior_event_id',old.event_id,'incident_id',i.incident_id,'investigation_event_id',ev.event_id,
        'investigation_worker_run_id',run.run_id,'investigation_receipt_sha256',i.investigation_receipt_sha256,
        'investigation_lease_id',sw.worker_lease_id,'release_claim_id',sw.release_claim_id,
        'interruption_receipt_sha256',i.source_evidence->'interrupted_operation_receipt'->>'receipt_sha256',
        'replay_authorized',false,'execution_authorized',false,'provider_outcome_verified',false,
        'original_job_completed',false,'production_changed',false)
       AND (p.proof->>'lease_released_at')::timestamptz>=ev.observed_at
       AND (p.proof->>'lease_expires_at')::timestamptz<=(p.proof->>'recorded_at')::timestamptz
       AND (p.proof->>'lease_released_at')::timestamptz<=(p.proof->>'recorded_at')::timestamptz
       AND p.proof->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((p.proof-'receipt_sha256')::text,'UTF8')),'hex'))
    ))
  )
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=ev.release_continuation_claim_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT' AND wake.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND 'REQUALIFY_EXISTING_CONTINUITY_SOURCE'=ANY(wake.registered_capabilities)
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=wake.release_claim_id
  AND a.owner_id=i.owner_id AND a.shift_id=i.shift_id AND a.release_sha=wake.running_release_sha
  AND a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_at<=run.started_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'diagnostic_only'='true' AND a.runtime_scope->>'diagnostic_incident_id'=i.incident_id::text
  AND a.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
  AND a.runtime_scope->>'original_work_id'=ev.original_work_id AND a.runtime_scope->>'source_ref'=ev.source_ref
  AND a.runtime_scope->>'continuity_head_sha256'=p_head AND a.runtime_scope->>'continuity_revision'=p_revision::text
  AND a.runtime_scope->>'production_changed'='false' AND a.runtime_scope->>'child_execution_enabled'='false'
  AND a.runtime_scope->>'parent_delivery_enabled'='false'
 WHERE i.owner_id=p_owner_id AND i.shift_id=p_shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF' AND i.qualified_job_id IS NULL
  AND i.investigation_attempts>0 AND i.reviewer_function_id IS NOT NULL AND i.reviewer_function_id<>i.assigned_function_id
  AND i.source_evidence @> '{"schema":"reality-qualifier-architecture-blocker-v1","diagnostic_scope":"EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY","investigation_only":true,"root_cause_verified":false,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
  AND i.source_evidence->>'owner_id'=p_owner_id::text AND i.source_evidence->>'shift_id'=p_shift_id::text
  AND i.source_evidence->>'original_work_id'=p_original_work_id AND i.source_evidence->>'source_ref'=p_source_ref
  AND i.source_evidence->>'continuity_head_sha256'=p_head AND i.source_evidence->>'continuity_revision'=p_revision::text
  AND i.source_evidence->>'source_head_sha'~'^[a-f0-9]{40}$'
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  AND i.investigation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_object('owner_id',i.owner_id,'incident_id',i.incident_id,
    'evidence_sha256',i.evidence_sha256,'model_response_id',i.model_response_id,'assigned_employee',i.assigned_employee,
    'reviewer',i.independent_reviewer,'diagnosis',i.diagnosis,'proposed_upgrade',i.proposed_upgrade,
    'required_independent_test',i.independent_test_requirement,'limitations',i.limitations,
    'new_original_jobs_created',0,'installation_authorized',false)::text,'UTF8')),'hex')
  AND EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
   WHERE d.owner_id=i.owner_id AND d.shift_id=i.shift_id AND d.evidence_key=i.evidence_key
    AND d.source_evidence->>'original_work_id'=p_original_work_id AND d.source_evidence->>'source_ref'=p_source_ref
    AND d.source_evidence->>'source_head_sha'=i.source_evidence->>'source_head_sha'
    AND d.source_evidence->>'continuity_head_sha256'=p_head AND d.source_evidence->>'continuity_revision'=p_revision::text)
 ORDER BY i.investigated_at DESC LIMIT 1
 )
 SELECT value FROM legacy UNION ALL SELECT value FROM current_invocation UNION ALL SELECT value FROM qualifier_diagnostic LIMIT 1;
$function$;
CREATE OR REPLACE FUNCTION reality_internal.stage_final_loop_independent_investigation_review_v1(p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE successor jsonb; a record; evidence jsonb; sub record; fresh_id uuid; causal text; current_invocation boolean;
 prior record; handoff jsonb; stamp timestamptz;
BEGIN
 -- Diagnostic maintenance reviews reuse the existing independent-review event
 -- and worker, but must never consume business-review authority.
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.runtime_scope->>'diagnostic_only'='true'
  AND r.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.runtime_scope->>'child_execution_enabled'='false' AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF FOUND THEN
  IF reality_internal.read_qualifier_diagnostic_release_v1(a.claim_id) IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
  IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
   OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
   OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
   THEN RETURN NULL;END IF;
  SELECT c.* INTO sub FROM reality_internal.final_loop_resume_conditions_v1 c
   WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.original_work_id=a.runtime_scope->>'original_work_id' AND c.source_ref=a.runtime_scope->>'source_ref'
    AND c.condition_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
    AND c.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
    AND c.continuity_revision::text=a.runtime_scope->>'continuity_revision' AND c.state='SUSPENDED'
    AND c.subscribed_receipt_sha256=evidence->>'qualifier_receipt_sha256'
   FOR UPDATE;
  IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r
    WHERE r.incident_id=(evidence->>'incident_id')::uuid) THEN RETURN NULL;END IF;
  SELECT e.event_id INTO fresh_id FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
    AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND e.source_receipt_sha256=evidence->>'investigation_receipt_sha256'
    AND e.release_continuation_claim_id=a.claim_id AND e.state='SHADOW_PENDING'
    AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL;
  IF FOUND THEN RETURN fresh_id;END IF;
  -- Reconcile a consumed, interrupted read-only test delivery to a distinct
  -- investigation review. Never assert provider nonexecution or replay the test.
  -- The signed interruption, observed investigation, old review and unused
  -- build budget must agree before the historical event is fenced.
  IF current_user='postgres' AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
      AND e.state='SHADOW_PENDING') THEN
   stamp:=pg_catalog.clock_timestamp();
   SELECT old.event_id AS event_id, old.event_causality_sha256, old.governed_wake_worker_run_id AS old_run_id,
    old.governed_wake_request_id AS old_request_id, old.release_continuation_claim_id AS old_claim_id,
    r.interrupted_evidence_failure_v1 AS interruption, prior_review.previous_receipt_sha256 AS old_review_predecessor,
    l.claim_id AS lease_id,l.released_at,l.lease_expires_at,
    investigation_run.interrupted_evidence_failure_v1->>'receipt_sha256' AS investigation_ack_loss_receipt
   INTO prior
   FROM reality_internal.owner_shift_continuity_incidents_v1 i
   JOIN reality_internal.final_loop_resume_events_v1 old
    ON old.event_id::text=i.source_evidence->'interrupted_operation_receipt'->>'event_id'
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=old.governed_wake_worker_run_id
    AND r.status='FAILED' AND r.finished_at IS NOT NULL
    AND r.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 old_wake ON old_wake.worker_run_id=r.run_id
    AND old_wake.owner_id=old.owner_id AND old_wake.shift_id=old.shift_id
    AND old_wake.release_claim_id=old.release_continuation_claim_id
    AND old_wake.release_receipt_sha256=r.interrupted_evidence_failure_v1->>'release_receipt_sha256'
   JOIN reality_internal.governed_worker_release_approvals_v1 old_release ON old_release.claim_id=old_wake.release_claim_id
    AND old_release.owner_id=old.owner_id AND old_release.shift_id=old.shift_id
    AND old_release.release_sha=old_wake.running_release_sha AND old_release.state='CLAIMED_ONCE'
    AND old_release.runtime_scope @> '{"diagnostic_only":true,"diagnostic_test_preparation_v1":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   JOIN reality_internal.shift_continuity_independent_reviews_v1 review ON review.receipt_sha256=old.source_receipt_sha256
    AND review.investigation_receipt_sha256=old.previous_receipt_sha256 AND review.owner_id=old.owner_id
    AND review.shift_id=old.shift_id AND review.original_work_id=old.original_work_id AND review.completed_at IS NOT NULL
   JOIN reality_internal.final_loop_resume_events_v1 prior_review ON prior_review.event_id=review.review_event_id
    AND prior_review.state='SHADOW_OBSERVED' AND prior_review.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND prior_review.source_receipt_sha256=old.previous_receipt_sha256
    AND prior_review.owner_id=old.owner_id AND prior_review.shift_id=old.shift_id
    AND prior_review.original_work_id=old.original_work_id AND prior_review.source_ref=old.source_ref
   JOIN reality_internal.owner_internal_maintenance_jobs_v1 m ON m.incident_id=review.incident_id
    AND m.owner_id=old.owner_id AND m.origin_shift_id=old.shift_id AND m.original_customer_work_id=old.original_work_id
    AND m.phase='BLOCKED_NEEDS_OWNER_AUTHORITY' AND m.recovery_state='READY_FOR_BUILD'
    AND m.frozen_test_build IS NULL AND m.claimed_shift_id IS NULL AND pg_catalog.jsonb_array_length(m.build_attempt_receipts)=0
   JOIN reality_internal.final_loop_resume_events_v1 observed ON observed.event_id::text=evidence->>'investigation_event_id'
    AND observed.state='SHADOW_OBSERVED' AND observed.governed_wake_worker_run_id::text=evidence->>'investigation_worker_run_id'
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 sw ON sw.worker_run_id=observed.governed_wake_worker_run_id
    AND sw.release_claim_id=a.claim_id AND sw.owner_id=a.owner_id AND sw.shift_id=a.shift_id
   JOIN reality_internal.signed_worker_actual_runs_v1 investigation_run ON investigation_run.run_id=sw.worker_run_id
   JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=sw.worker_lease_id
    AND l.worker_key='preview-governed-employee-shift-worker' AND l.lease_expires_at<=stamp
    AND ((l.released_at>=observed.observed_at AND l.released_at<=stamp)
     OR (investigation_run.status='FAILED' AND investigation_run.finished_at>=l.lease_expires_at
      AND l.lease_expires_at>=observed.observed_at
      AND investigation_run.interrupted_evidence_failure_v1 @> pg_catalog.jsonb_build_object(
       'schema','reality-signed-worker-interruption-v1','reason','LEASE_EXPIRED_UNSETTLED',
       'run_id',sw.worker_run_id,'lease_claim_id',l.claim_id,'release_claim_id',sw.release_claim_id,
       'release_receipt_sha256',sw.release_receipt_sha256,'event_id',observed.event_id,'event_state','SHADOW_OBSERVED',
       'event_causality_sha256',observed.event_causality_sha256,'source_receipt_sha256',observed.source_receipt_sha256,
       'previous_receipt_sha256',observed.previous_receipt_sha256,
       'worker_terminal_acknowledgement_observed',false,'provider_outcome_verified',false,
       'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,
       'original_job_completed',false,'production_changed',false)
      AND (investigation_run.interrupted_evidence_failure_v1->>'lease_expires_at')::timestamptz=l.lease_expires_at
      AND investigation_run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||
       pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
        (investigation_run.interrupted_evidence_failure_v1-'receipt_sha256')::text,'UTF8')),'hex')))
   WHERE i.incident_id::text=evidence->>'incident_id' AND i.owner_id=a.owner_id AND i.shift_id=a.shift_id
    AND i.investigation_receipt_sha256=evidence->>'investigation_receipt_sha256'
    AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","replay_authorized":false,"execution_authorized":false}'::jsonb
    AND old.owner_id=a.owner_id AND old.shift_id=a.shift_id AND old.original_work_id=sub.original_work_id
    AND old.source_ref=sub.source_ref AND old.continuity_head_sha256=sub.continuity_head_sha256
    AND old.continuity_revision=sub.continuity_revision AND old.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
    AND old.state='SHADOW_PENDING' AND old.observed_at IS NULL AND old.predispatch_delivery_recovery_receipt IS NULL
    AND old.governed_wake_request_id IS NOT NULL AND old.governed_wake_nonce IS NOT NULL
    AND old.release_continuation_claim_id<>a.claim_id
    AND r.interrupted_evidence_failure_v1 @> pg_catalog.jsonb_build_object('event_id',old.event_id,'run_id',r.run_id,
     'release_claim_id',old.release_continuation_claim_id,'network_request_id',old.governed_wake_request_id,
     'event_causality_sha256',old.event_causality_sha256,'source_receipt_sha256',old.source_receipt_sha256,
     'previous_receipt_sha256',old.previous_receipt_sha256,'provider_outcome_verified',false,'replay_authorized',false,
     'new_attempt_authorized',false,'original_job_completed',false,'production_changed',false)
    AND r.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.interrupted_evidence_failure_v1-'receipt_sha256')::text,'UTF8')),'hex')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 other
     WHERE other.owner_id=old.owner_id AND other.shift_id=old.shift_id AND other.original_work_id=old.original_work_id
      AND other.state='SHADOW_PENDING' AND other.event_id<>old.event_id)
   FOR UPDATE OF old,m,l;
   IF NOT FOUND THEN RETURN NULL;END IF;
   handoff:=pg_catalog.jsonb_build_object('schema','reality-interrupted-test-to-review-handoff-v1',
    'prior_event_id',prior.event_id,'prior_event_causality_sha256',prior.event_causality_sha256,
    'prior_run_id',prior.old_run_id,'prior_request_id',prior.old_request_id,'prior_release_claim_id',prior.old_claim_id,
    'interruption_receipt_sha256',prior.interruption->>'receipt_sha256','incident_id',evidence->>'incident_id',
    'investigation_event_id',evidence->>'investigation_event_id','investigation_worker_run_id',evidence->>'investigation_worker_run_id',
    'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256','investigation_lease_id',prior.lease_id,
    'release_claim_id',a.claim_id,'lease_released_at',prior.released_at,'lease_expires_at',prior.lease_expires_at,'recorded_at',stamp,
    'investigation_acknowledgement_loss_receipt_sha256',prior.investigation_ack_loss_receipt,
    'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'provider_outcome_verified',false,
    'original_job_completed',false,'production_changed',false,'previous_attempt_budget_preserved',true);
   UPDATE reality_internal.final_loop_resume_conditions_v1 c SET subscribed_receipt_sha256=evidence->>'review_predecessor_receipt_sha256'
   WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=sub.original_work_id
    AND c.source_ref=sub.source_ref AND c.continuity_head_sha256=sub.continuity_head_sha256
    AND c.continuity_revision=sub.continuity_revision AND c.condition_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND c.state='SUSPENDED' AND c.subscribed_receipt_sha256=prior.old_review_predecessor;
   IF NOT FOUND THEN RETURN NULL;END IF;
   UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_STALE',
    predispatch_delivery_recovery_receipt=handoff||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(handoff::text,'UTF8')),'hex'))
   WHERE event_id=prior.event_id AND state='SHADOW_PENDING' AND predispatch_delivery_recovery_receipt IS NULL;
   IF NOT FOUND THEN RAISE EXCEPTION 'INTERRUPTED_TEST_REVIEW_HANDOFF_RACE';END IF;
  END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
     AND (e.state='SHADOW_PENDING' OR (e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
      AND e.source_receipt_sha256=evidence->>'investigation_receipt_sha256'))) THEN RETURN NULL;END IF;
  INSERT INTO reality_internal.final_loop_resume_conditions_v1(shift_id,owner_id,original_work_id,source_ref,condition_kind,
   subscribed_receipt_sha256,continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition,state)
  VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
   evidence->>'review_predecessor_receipt_sha256',sub.continuity_head_sha256,sub.continuity_revision,
   'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',evidence->'unresolved_proof_gates','RECOVER','SUSPENDED')
  ON CONFLICT DO NOTHING;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
    WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=sub.original_work_id
     AND c.source_ref=sub.source_ref AND c.condition_kind='VERIFIED_INVESTIGATION_REVIEW'
     AND c.continuity_head_sha256=sub.continuity_head_sha256 AND c.continuity_revision=sub.continuity_revision
     AND c.subscribed_receipt_sha256=evidence->>'review_predecessor_receipt_sha256' AND c.state='SUSPENDED')
    THEN IF handoff IS NOT NULL THEN RAISE EXCEPTION 'INTERRUPTED_TEST_REVIEW_SUBSCRIPTION_UNVERIFIED';END IF;RETURN NULL;END IF;
  causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   a.shift_id::text||'|'||sub.original_work_id||'|'||sub.continuity_head_sha256||'|'||
   sub.continuity_revision::text||'|'||(evidence->>'review_predecessor_receipt_sha256')||'|'||
   (evidence->>'investigation_receipt_sha256'),'UTF8')),'hex');
  INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
   source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
   signal_next_action,release_continuation_claim_id)
  VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
   evidence->>'investigation_receipt_sha256',evidence->>'review_predecessor_receipt_sha256',causal,
   sub.continuity_head_sha256,sub.continuity_revision,'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',a.claim_id)
  ON CONFLICT DO NOTHING RETURNING event_id INTO fresh_id;
  IF handoff IS NOT NULL AND fresh_id IS NULL THEN RAISE EXCEPTION 'INTERRUPTED_TEST_REVIEW_SUCCESSOR_NOT_STAGED';END IF;
  RETURN fresh_id;
 END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
  AND r.runtime_scope->>'exact_runtime_database_contract_verified'='true'
  AND r.runtime_scope->>'child_execution_enabled'='false' AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.owner_id=r.owner_id AND newer.shift_id=r.shift_id AND newer.capability_key=r.capability_key
    AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 successor:=reality_internal.read_final_loop_release_successor_scope_v1(a.claim_id);
 IF successor IS NOT NULL THEN a.runtime_scope:=a.runtime_scope||pg_catalog.jsonb_build_object('continuity_head_sha256',successor->>'continuity_head_sha256','continuity_revision',(successor->>'continuity_revision')::bigint); END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence IS NULL THEN RETURN NULL;END IF;
 current_invocation:=coalesce(evidence->>'evidence_kind'='RETURNED_UNRESOLVED_INVOCATION',false);
 SELECT * INTO sub FROM reality_internal.final_loop_resume_conditions_v1 c
 WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=a.runtime_scope->>'original_work_id'
  AND c.source_ref=a.runtime_scope->>'source_ref' AND c.condition_kind='QUALIFIER_PROOF_CHANGED'
  AND c.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
  AND c.continuity_revision::text=a.runtime_scope->>'continuity_revision'
  AND (c.state='SUSPENDED' OR (current_invocation AND c.state='SHADOW_SIGNALED'
   AND c.last_signaled_receipt_sha256=evidence->>'qualifier_receipt_sha256'))
 FOR UPDATE;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
   AND ((e.state='SHADOW_PENDING' AND NOT coalesce((current_invocation AND e.owner_id=a.owner_id AND e.source_ref=sub.source_ref
    AND e.continuity_head_sha256=sub.continuity_head_sha256 AND e.continuity_revision=sub.continuity_revision
    AND e.signal_kind='QUALIFIER_PROOF_CHANGED' AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND e.source_receipt_sha256=evidence->>'qualifier_receipt_sha256'
    AND e.previous_receipt_sha256=sub.subscribed_receipt_sha256 AND e.governed_wake_request_id IS NOT NULL
    AND e.observed_at IS NULL AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
     JOIN reality_internal.governed_worker_release_approvals_v1 rel ON rel.claim_id=w.release_claim_id
     WHERE r.run_id=e.governed_wake_worker_run_id AND r.status='COMPLETED' AND r.finished_at IS NOT NULL
      AND r.worker_stage='WORKER_RESPONSE_PUBLICATION' AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
      AND w.release_claim_id=e.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND rel.owner_id=e.owner_id AND rel.shift_id=e.shift_id AND rel.state='CLAIMED_ONCE'
      AND rel.release_sha=w.running_release_sha AND rel.release_ref=w.running_release_ref
      AND rel.provider_alias_observed_at>=rel.claimed_at AND rel.provider_alias_observed_at<=r.started_at
      AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
      AND w.release_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
      AND rel.runtime_scope->>'original_work_id'=e.original_work_id
      AND rel.runtime_scope->>'source_ref'=e.source_ref AND rel.runtime_scope->>'child_execution_enabled'='false'
      AND rel.runtime_scope->>'parent_delivery_enabled'='false' AND rel.runtime_scope->>'production_changed'='false')),false)) OR (e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND e.source_receipt_sha256=evidence->>'investigation_receipt_sha256'))) THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1(shift_id,owner_id,original_work_id,source_ref,condition_kind,
  subscribed_receipt_sha256,continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition,state)
 VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
  evidence->>'suspension_receipt_sha256',sub.continuity_head_sha256,sub.continuity_revision,
  'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',evidence->'unresolved_proof_gates','RECOVER','SUSPENDED')
 ON CONFLICT(shift_id,original_work_id,condition_kind) DO UPDATE SET subscribed_receipt_sha256=EXCLUDED.subscribed_receipt_sha256,updated_at=pg_catalog.clock_timestamp()
 WHERE successor IS NOT NULL AND final_loop_resume_conditions_v1.owner_id=EXCLUDED.owner_id
 AND final_loop_resume_conditions_v1.source_ref=EXCLUDED.source_ref
 AND final_loop_resume_conditions_v1.continuity_head_sha256=EXCLUDED.continuity_head_sha256
 AND final_loop_resume_conditions_v1.continuity_revision=EXCLUDED.continuity_revision
 AND final_loop_resume_conditions_v1.state='SUSPENDED'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=EXCLUDED.shift_id
 AND e.original_work_id=EXCLUDED.original_work_id AND e.signal_kind=EXCLUDED.condition_kind
 AND e.continuity_revision=EXCLUDED.continuity_revision);
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
  WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=sub.original_work_id
   AND c.source_ref=sub.source_ref AND c.condition_kind='VERIFIED_INVESTIGATION_REVIEW'
   AND c.continuity_head_sha256=sub.continuity_head_sha256 AND c.continuity_revision=sub.continuity_revision
   AND c.subscribed_receipt_sha256=evidence->>'suspension_receipt_sha256') THEN RETURN NULL;END IF;
 -- Completed, already consumed qualifier deliveries are historical only.
 -- Keep their nonce, worker, claim and receipt intact; do not infer provider success.
 IF current_invocation THEN
  UPDATE reality_internal.final_loop_resume_events_v1 e SET state='SHADOW_STALE'
  WHERE e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id AND e.state='SHADOW_PENDING'
   AND (current_invocation AND e.owner_id=a.owner_id AND e.source_ref=sub.source_ref
    AND e.continuity_head_sha256=sub.continuity_head_sha256 AND e.continuity_revision=sub.continuity_revision
    AND e.signal_kind='QUALIFIER_PROOF_CHANGED' AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND e.source_receipt_sha256=evidence->>'qualifier_receipt_sha256'
    AND e.previous_receipt_sha256=sub.subscribed_receipt_sha256 AND e.governed_wake_request_id IS NOT NULL
    AND e.observed_at IS NULL AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
     JOIN reality_internal.governed_worker_release_approvals_v1 rel ON rel.claim_id=w.release_claim_id
     WHERE r.run_id=e.governed_wake_worker_run_id AND r.status='COMPLETED' AND r.finished_at IS NOT NULL
      AND r.worker_stage='WORKER_RESPONSE_PUBLICATION' AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
      AND w.release_claim_id=e.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND rel.owner_id=e.owner_id AND rel.shift_id=e.shift_id AND rel.state='CLAIMED_ONCE'
      AND rel.release_sha=w.running_release_sha AND rel.release_ref=w.running_release_ref
      AND rel.provider_alias_observed_at>=rel.claimed_at AND rel.provider_alias_observed_at<=r.started_at
      AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
      AND w.release_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
      AND rel.runtime_scope->>'original_work_id'=e.original_work_id
      AND rel.runtime_scope->>'source_ref'=e.source_ref AND rel.runtime_scope->>'child_execution_enabled'='false'
      AND rel.runtime_scope->>'parent_delivery_enabled'='false' AND rel.runtime_scope->>'production_changed'='false'));
 END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  a.shift_id::text||'|'||sub.original_work_id||'|'||sub.continuity_head_sha256||'|'||
  sub.continuity_revision::text||'|'||(evidence->>'suspension_receipt_sha256')||'|'||
  (evidence->>'investigation_receipt_sha256'),'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
  source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
  signal_next_action,release_continuation_claim_id)
 VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
  evidence->>'investigation_receipt_sha256',evidence->>'suspension_receipt_sha256',causal,sub.continuity_head_sha256,
  sub.continuity_revision,'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',a.claim_id)
 ON CONFLICT DO NOTHING RETURNING event_id INTO fresh_id;
 IF current_invocation AND fresh_id IS NULL THEN RAISE EXCEPTION 'CURRENT_INVOCATION_REVIEW_NOT_STAGED';END IF;
 RETURN fresh_id;
END $function$;
CREATE OR REPLACE FUNCTION public.reality_claim_shift_continuity_independent_review_v1(p_shift_id uuid, p_worker_run_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE e record; i record; evidence jsonb; frozen text; v_id uuid;
 p record; s jsonb; scope jsonb; guard jsonb; v_key text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_INDEPENDENT_CONTINUITY_REVIEW_REQUIRED';END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.owner_id=ev.owner_id AND wake.shift_id=ev.shift_id AND wake.release_claim_id=ev.release_continuation_claim_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.shift_id=ev.shift_id AND pulse.owner_id=ev.owner_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
  AND ev.state='SHADOW_PENDING' AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;

 -- A generic review is evidence-only, bound to the existing reserved
 -- business effect and canonical signed event. It cannot claim execution.
 IF e.source_ref LIKE 'connector:%' THEN
  SELECT inc.* INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
  WHERE inc.owner_id=e.owner_id AND inc.shift_id=e.shift_id AND inc.qualified_job_id IS NULL
   AND inc.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
   AND inc.investigation_receipt_sha256=e.source_receipt_sha256
   AND inc.independent_reviewer IS NOT NULL AND inc.reviewer_function_id IS NOT NULL
   AND inc.reviewer_function_id<>inc.assigned_function_id
   AND inc.source_evidence->'provider_review_scope'->>'schema'='reality-canonical-provider-review-scope-v1'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=inc.incident_id)
  FOR UPDATE OF inc;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY','installation_authorized',false,'original_job_completed',false,'production_changed',false); END IF;
  s:=i.source_evidence->'provider_review_scope'; scope:=s->'provider_scope';
  IF scope->>'owner_id' IS DISTINCT FROM e.owner_id::text
   OR scope->>'shift_id' IS DISTINCT FROM e.shift_id::text
   OR scope->>'original_work_id' IS DISTINCT FROM e.original_work_id
   OR e.source_ref IS DISTINCT FROM 'connector:'||(scope->>'provider_id')||':'||(scope->>'effect_id')
   OR coalesce(scope->>'provider_id','')!~'^[a-z][a-z0-9_-]{2,63}$'
   OR coalesce(scope->>'effect_id','')!~'^[a-f0-9-]{36}$'
   OR coalesce(scope->>'attempt_nonce','')!~'^[a-f0-9-]{36}$'
   OR scope->>'reservation_receipt_sha256' IS DISTINCT FROM e.previous_receipt_sha256
   OR s->>'continuity_revision' IS DISTINCT FROM e.continuity_revision::text
   OR s->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
   OR coalesce(s->>'provider_key_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(s->>'release_sha','')!~'^[a-f0-9]{40}$'
   OR s->>'publisher_worker_run_id'=p_worker_run_id::text
   OR s->>'investigation_worker_run_id'=p_worker_run_id::text
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
    JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
    WHERE w.worker_run_id=p_worker_run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     AND w.release_claim_id=e.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
     AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>clock_timestamp() AND r.started_at>=l.claimed_at)
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=p_worker_run_id AND w.running_release_sha=s->>'release_sha')
   THEN RAISE EXCEPTION 'GENERIC_PROVIDER_REVIEW_SCOPE_DRIFT'; END IF;
  -- Reservation scope is frozen by the original effect reservation writer,
  -- never supplied by the model or by this review claim.
  SELECT b.* INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
  WHERE b.owner_id=e.owner_id AND b.shift_id=e.shift_id AND b.original_work_id=e.original_work_id
   AND b.source_ref=e.source_ref AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
   AND b.reserved_worker_run_id::text=s->>'publisher_worker_run_id'
   AND b.payload_sha256=scope->>'payload_sha256' AND b.provider_attempt_scope=scope
   AND b.provider_reservation_binding->>'schema'='reality-canonical-provider-reservation-v1'
   AND b.provider_reservation_binding->>'provider_key_sha256'=s->>'provider_key_sha256'
   AND b.provider_reservation_binding->>'publisher_worker_run_id'=s->>'publisher_worker_run_id'
   AND b.provider_reservation_binding->>'release_sha'=s->>'release_sha'
   AND b.provider_reservation_binding->>'attempt_nonce'=scope->>'attempt_nonce'
   AND b.provider_reservation_binding->>'effect_id'=scope->>'effect_id'
   AND b.provider_reservation_binding->>'payload_sha256'=scope->>'payload_sha256'
   AND scope->>'reservation_receipt_sha256'=
      'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(b.provider_reservation_binding::text,'UTF8')),'hex')
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.reserved_at IS NOT NULL
  FOR UPDATE OF b;
  IF NOT FOUND THEN RAISE EXCEPTION 'FROZEN_ORIGINAL_PROVIDER_RESERVATION_REQUIRED'; END IF;
  SELECT a.provider_review_key_sha256 INTO v_key
  FROM reality_internal.business_original_executor_contracts_v1 a
  WHERE a.registered_execution_adapter=p.registered_execution_adapter AND a.provider_id=scope->>'provider_id'
   AND a.job_class=p.job_class AND a.enabled IS TRUE AND a.supported_effect_types ? p.effect_type
   AND a.evidence_checked_at>clock_timestamp()-interval '30 days'
   AND a.independently_verified_acceptance_sha256~'^sha256:[a-f0-9]{64}$'
   AND a.provider_review_key_sha256=s->>'provider_key_sha256';
  IF NOT FOUND OR v_key IS NULL THEN RAISE EXCEPTION 'QUALIFIED_PROVIDER_KEY_REQUIRED'; END IF;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 w
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 a ON a.worker_run_id=w.run_id
    WHERE w.run_id::text=s->>'publisher_worker_run_id' AND w.status IN('COMPLETED','FAILED') AND w.finished_at IS NOT NULL
     AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.running_release_sha=s->>'release_sha' AND a.operating_lane='NORMAL_SIGNED_SHIFT')
   OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 w
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 a ON a.worker_run_id=w.run_id
    WHERE w.run_id::text=s->>'investigation_worker_run_id' AND w.status='COMPLETED' AND w.finished_at IS NOT NULL
     AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.running_release_sha=s->>'release_sha' AND a.operating_lane='NORMAL_SIGNED_SHIFT')
   THEN RAISE EXCEPTION 'GENERIC_PROVIDER_PRIOR_SIGNED_RUNS_REQUIRED'; END IF;
  guard:=public.reality_read_final_loop_shared_continuity_guard_v1(e.shift_id);
  IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
   OR guard->>'owner_id' IS DISTINCT FROM e.owner_id::text OR guard->>'shift_id' IS DISTINCT FROM e.shift_id::text
   OR guard->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
   OR guard->>'revision' IS DISTINCT FROM e.continuity_revision::text
   OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
   OR (SELECT count(*) FROM jsonb_array_elements(guard->'obligations') o
       WHERE o->>'original_work_id'=e.original_work_id AND o->>'source_ref'=e.source_ref
       AND o->>'continuity_identity_verified'='true' AND o->>'source_proof_verified'='true'
       AND o->>'qualifier_digest_verified'='true' AND o->>'independent_original_outcome_verified'='false')<>1
   THEN RAISE EXCEPTION 'GENERIC_PROVIDER_CONTINUITY_READBACK_REQUIRED'; END IF;
  v_id:=pg_catalog.gen_random_uuid();
  INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(
   incident_id,owner_id,shift_id,qualified_job_id,claim_id,worker_run_id,reviewer,reviewer_function_id,
   source_ref,previously_reviewed_sha256,investigation_receipt_sha256,original_work_id,continuity_head_sha256,
   review_event_id,frozen_source_head_sha,provider_review_scope)
  VALUES(i.incident_id,e.owner_id,e.shift_id,NULL,v_id,p_worker_run_id,i.independent_reviewer,i.reviewer_function_id,
   e.source_ref,NULL,i.investigation_receipt_sha256,e.original_work_id,e.continuity_head_sha256,e.event_id,NULL,s);
  RETURN jsonb_build_object('status','SIGNED_CONTINUITY_PROVIDER_REVIEW_CLAIMED','incident_id',i.incident_id,
   'owner_id',e.owner_id,'shift_id',e.shift_id,'job_id',NULL,'claim_id',v_id,'worker_run_id',p_worker_run_id,
   'event_id',e.event_id,'reviewer',i.independent_reviewer,'reviewer_function_id',i.reviewer_function_id,
   'source_ref',e.source_ref,'original_work_id',e.original_work_id,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'provider_scope',scope,'provider_key_sha256',v_key,
   'publisher_worker_run_id',s->>'publisher_worker_run_id','investigation_receipt_sha256',i.investigation_receipt_sha256,
   'installation_authorized',false,'execution_authorized',false,'replay_authorized',false,'new_attempt_authorized',false,
   'original_job_completed',false,'production_changed',false);
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);
 IF evidence IS NULL OR evidence->>'investigation_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR coalesce(evidence->>'review_predecessor_receipt_sha256',evidence->>'suspension_receipt_sha256') IS DISTINCT FROM e.previous_receipt_sha256
  OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
 SELECT inc.* INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.incident_id=(evidence->>'incident_id')::uuid AND inc.qualified_job_id IS NULL
  AND inc.independent_reviewer IS NOT NULL AND inc.reviewer_function_id IS NOT NULL
  AND inc.reviewer_function_id<>inc.assigned_function_id
  AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=inc.incident_id)
 FOR UPDATE OF inc;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
 frozen:=evidence->>'frozen_source_head_sha';
 IF frozen IS NULL OR frozen!~'^[a-f0-9]{40}$' THEN RAISE EXCEPTION 'DIRECT_ORIGINAL_REVIEW_FROZEN_HEAD_UNVERIFIED';END IF;
 v_id:=pg_catalog.gen_random_uuid();
 INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(
  incident_id,owner_id,shift_id,qualified_job_id,claim_id,worker_run_id,reviewer,reviewer_function_id,
  source_ref,previously_reviewed_sha256,investigation_receipt_sha256,original_work_id,continuity_head_sha256,review_event_id,frozen_source_head_sha)
 VALUES(i.incident_id,e.owner_id,e.shift_id,NULL,v_id,p_worker_run_id,i.independent_reviewer,i.reviewer_function_id,
  e.source_ref,NULL,i.investigation_receipt_sha256,e.original_work_id,e.continuity_head_sha256,e.event_id,frozen);
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_CONTINUITY_ORIGINAL_REVIEW_CLAIMED','incident_id',i.incident_id,
  'owner_id',e.owner_id,'shift_id',e.shift_id,'job_id',NULL,'claim_id',v_id,'worker_run_id',p_worker_run_id,
  'investigation_worker_run_id',evidence->>'investigation_worker_run_id','event_id',e.event_id,
  'reviewer',i.independent_reviewer,'reviewer_function_id',i.reviewer_function_id,'source_ref',e.source_ref,
  'original_work_id',e.original_work_id,'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'frozen_source_head_sha',frozen,'investigation_receipt_sha256',i.investigation_receipt_sha256,
  'installation_authorized',false,'execution_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'production_changed',false);
END $function$;
CREATE OR REPLACE FUNCTION public.reality_record_shift_continuity_independent_review_v1(p_incident_id uuid, p_claim_id uuid, p_worker_run_id uuid, p_source_ref text, p_provider_sha256 text, p_checked_at timestamp with time zone, p_event_id uuid, p_source_head_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE r reality_internal.shift_continuity_independent_reviews_v1%ROWTYPE;
 e record; evidence jsonb; verdict jsonb; v_status text; v_receipt text;
BEGIN
 IF current_user<>'service_role' OR p_provider_sha256 IS NULL OR p_provider_sha256!~'^sha256:[a-f0-9]{64}$'
 OR p_source_head_sha IS NULL OR p_source_head_sha!~'^[a-f0-9]{40}$'
 OR p_checked_at IS NULL OR p_checked_at<pg_catalog.clock_timestamp()-interval '3 minutes'
 OR p_checked_at>pg_catalog.clock_timestamp()+interval '1 minute'
 THEN RAISE EXCEPTION 'CONTINUITY_PROVIDER_PROOF_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE incident_id=p_incident_id AND claim_id=p_claim_id AND worker_run_id=p_worker_run_id
  AND source_ref=p_source_ref AND review_event_id=p_event_id AND qualified_job_id IS NULL
  AND status='REVIEW_CLAIMED' AND claimed_at>pg_catalog.clock_timestamp()-interval '3 minutes' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_LEASE_INVALID';END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=run.run_id
  AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.started_at>=l.claimed_at
 WHERE ev.event_id=p_event_id AND ev.owner_id=r.owner_id AND ev.shift_id=r.shift_id
  AND ev.original_work_id=r.original_work_id AND ev.source_ref=r.source_ref
  AND ev.continuity_head_sha256=r.continuity_head_sha256 AND ev.state='SHADOW_PENDING'
  AND ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.governed_wake_worker_run_id=p_worker_run_id
 FOR UPDATE OF ev,l,run;
 IF NOT FOUND THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_EVENT_UNVERIFIED';END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);
 IF evidence IS NULL OR evidence->>'investigation_receipt_sha256' IS DISTINCT FROM r.investigation_receipt_sha256
  OR evidence->>'investigation_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR coalesce(evidence->>'review_predecessor_receipt_sha256',evidence->>'suspension_receipt_sha256') IS DISTINCT FROM e.previous_receipt_sha256
  OR evidence->>'frozen_source_head_sha' IS DISTINCT FROM r.frozen_source_head_sha
  OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
 THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_SOURCE_DRIFT';END IF;
 v_status:=CASE WHEN p_source_head_sha=r.frozen_source_head_sha THEN 'SOURCE_MATCHED_NEEDS_FROZEN_TEST'
  ELSE 'SOURCE_CHANGED_NEEDS_FROZEN_TEST' END;
 verdict:=pg_catalog.jsonb_build_object('schema','reality-direct-original-independent-investigation-review-v1',
  'incident_id',r.incident_id,'claim_id',r.claim_id,'owner_id',r.owner_id,'shift_id',r.shift_id,
  'original_work_id',r.original_work_id,'source_ref',r.source_ref,'continuity_head_sha256',r.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'review_event_id',p_event_id,'review_worker_run_id',p_worker_run_id,
  'investigation_worker_run_id',evidence->>'investigation_worker_run_id',
  'investigation_receipt_sha256',r.investigation_receipt_sha256,
  'frozen_source_head_sha',r.frozen_source_head_sha,'observed_source_head_sha',p_source_head_sha,
  'provider_proof_sha256',p_provider_sha256,'provider_checked_at',p_checked_at,
  'reviewer_function_id',r.reviewer_function_id,'review_status',v_status,
  'unresolved_proof_gates',evidence->'unresolved_proof_gates',
  'recommendation_disposition','ADVISORY_ONLY_NO_AUTHORITY_OR_REPLAY',
  'next_action',CASE WHEN v_status='SOURCE_MATCHED_NEEDS_FROZEN_TEST'
    THEN 'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
    ELSE 'INDEPENDENTLY_QUALIFY_NEW_SOURCE_EPOCH_NO_REPLAY' END,
  'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'replay_authorized',false,
  'root_cause_verified',false,'repair_executed',false,'original_job_completed',false,
  'installation_authorized',false,'execution_authorized',false,'production_changed',false)
 || CASE WHEN evidence->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC' THEN
   pg_catalog.jsonb_build_object('evidence_kind','QUALIFIER_ARCHITECTURE_DIAGNOSTIC',
    'review_predecessor_receipt_sha256',e.previous_receipt_sha256,
    'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY')
  ELSE pg_catalog.jsonb_build_object('suspension_receipt_sha256',e.previous_receipt_sha256) END;
 v_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(verdict::text,'UTF8')),'hex');
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  WHERE w.worker_run_id=p_worker_run_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_LEASE_INVALID';END IF;
 UPDATE reality_internal.shift_continuity_independent_reviews_v1
 SET status=v_status,current_provider_sha256=p_provider_sha256,provider_checked_at=p_checked_at,
  source_head_sha=p_source_head_sha,receipt_sha256=v_receipt,independent_verdict=verdict,completed_at=pg_catalog.clock_timestamp()
 WHERE incident_id=r.incident_id AND status='REVIEW_CLAIMED';
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_worker_run_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_EVENT_CAS_FAILED';END IF;
 RETURN verdict||pg_catalog.jsonb_build_object('status',v_status,'job_id',NULL,'reviewer',r.reviewer,
  'independent_review_receipt_sha256',v_receipt);
END $function$;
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

CREATE OR REPLACE FUNCTION reality_internal.observe_verified_internal_maintenance_work_v1()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare inserted integer; diagnostic_inserted integer;
begin
 if current_user not in('postgres','service_role')
 then raise exception 'MAINTENANCE_VERIFIED_OBSERVER_SERVICE_REQUIRED';end if;
 -- The observations MUST have been independently reviewed on a different
 -- signed worker. Model diagnosis alone NEVER creates an executable job.
 insert into reality_internal.owner_internal_maintenance_jobs_v1(
  incident_id,owner_id,origin_shift_id,maintenance_kind,
  assignee,independent_reviewer,source_ref,
  independent_review_status,independent_review_receipt_sha256,
  investigation_receipt_sha256,phase)
 select i.incident_id,i.owner_id,i.shift_id,i.kind,
  i.assigned_employee,i.independent_reviewer,
  case when i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
    then b.source_ref else r.source_ref end,
  case when i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
    then b.status else r.status end,
  case when i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
    then b.receipt_sha256 else r.receipt_sha256 end,
  i.investigation_receipt_sha256,
  case when i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
    then 'OPEN_NEEDS_BUSINESS_WORK_ROOT_CAUSE'
    else 'OPEN_NEEDS_FROZEN_SOURCE_REPRODUCTION' end
 from reality_internal.owner_shift_continuity_incidents_v1 i
 join reality_internal.governed_employee_shifts_v1 shift
  on shift.shift_id=i.shift_id and shift.owner_id=i.owner_id
 left join reality_internal.shift_business_qualification_reviews_v1 b
  on b.incident_id=i.incident_id and b.owner_id=i.owner_id
   and b.shift_id=i.shift_id
 left join reality_internal.shift_continuity_independent_reviews_v1 r
  on r.incident_id=i.incident_id and r.owner_id=i.owner_id
   and r.shift_id=i.shift_id
 where i.kind in('EMPLOYEE_QUALIFICATION_HANDOFF_STALLED',
    'QUALIFIED_EVIDENCE_JOB_BLOCKED')
  and i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  and i.investigation_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  and i.assigned_employee is not null
  and i.independent_reviewer is not null
  and i.assigned_function_id<>i.reviewer_function_id
  and i.repair_executed=false and i.installation_authorized=false
  and i.production_changed=false
  and (
   (i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
     and b.status='NO_ORIGINAL_ADMISSION_CONFIRMED'
     and b.completed_at is not null and b.original_claim_count=0
     and b.prior_inquiry_count>=2
     and b.reviewer=i.independent_reviewer
     and b.receipt_sha256~'^sha256:[a-f0-9]{64}$'
     and b.original_job_completed=false and b.repair_executed=false
     and b.installation_authorized=false and b.production_changed=false)
   or
   (i.kind='QUALIFIED_EVIDENCE_JOB_BLOCKED'
     and r.status='SOURCE_CHANGED_NEEDS_FROZEN_TEST'
     and r.completed_at is not null and r.reviewer=i.independent_reviewer
     and r.previously_reviewed_sha256<>r.current_provider_sha256
     and r.receipt_sha256~'^sha256:[a-f0-9]{64}$'
     and r.original_job_completed=false
     and r.installation_authorized=false and r.production_changed=false)
   )
 on conflict(incident_id) do nothing;
 get diagnostics inserted=row_count;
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
 where i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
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
 get diagnostics diagnostic_inserted=row_count;
 return inserted+diagnostic_inserted;
end $function$;
-- Resolve ONLY the independently reviewed, still-open diagnostic's exact
-- original and source. The existing standing grant permits diagnostic
-- preparation/read-only technical checks, not CI publication, code
-- installation, a new attempt on the original, or business admission.
CREATE OR REPLACE FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(
 p_shift_id uuid,p_original_work_id text DEFAULT NULL,p_review_receipt_sha256 text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql SET search_path=''
-- Preserve the explicit join order for this evidence-only scope. Searching
-- alternate join orders was measured to consume the signed RPC budget.
SET join_collapse_limit=1 AS $diagnostic_test_scope$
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
  'grant_receipt_sha256',gr.g->>'grant_receipt_sha256','authority_basis','STANDING_DIAGNOSTIC_MAINTENANCE_GRANT',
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
 CROSS JOIN LATERAL (SELECT w.benchmark_activation_delegation_history->-1 AS g) gr
 WHERE current_user IN ('postgres','service_role') AND r.shift_id=p_shift_id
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
  AND gr.g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
   'owner_id',r.owner_id,'shift_id',r.shift_id,'plan_fingerprint',w.plan_fingerprint,
   'source_ref',r.source_ref,'original_work_id',r.original_work_id,
   'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false)
  AND (gr.g->>'expires_at')::timestamptz>clock_timestamp()
  AND gr.g->>'grant_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((gr.g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  AND gr.g->>'source_scope_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=r.source_ref)
  AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 consent
   WHERE consent.request_id::text=gr.g->>'consent_request_id' AND consent.owner_id=r.owner_id
    AND consent.shift_id=r.shift_id AND consent.proposal_fingerprint=gr.g->>'consent_proposal_fingerprint'
    AND rel.prepared_at>=consent.prepared_at)
 )
 SELECT CASE WHEN count(*)=1 THEN (pg_catalog.jsonb_agg(value)->0) ELSE NULL END FROM eligible;
$diagnostic_test_scope$;
REVOKE ALL ON FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_same_original_postmaintenance_gate_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v record; v_receipt record; v_warrant record;
 v_review record; v_staged record; v_epoch record; v_diagnostic_test_scope jsonb;
BEGIN
 IF current_user<>'service_role' OR p_shift_id IS NULL
 THEN RAISE EXCEPTION 'SAME_ORIGINAL_GATE_SERVICE_REQUIRED'; END IF;
 -- Resolve the exact reviewed diagnostic before the legacy shift-wide
 -- projection. Never select the oldest settled original or inherit its RED.
 v_diagnostic_test_scope:=reality_internal.read_qualified_diagnostic_test_scope_v1(p_shift_id,NULL,NULL);
 IF v_diagnostic_test_scope IS NOT NULL THEN
  RETURN v_diagnostic_test_scope||pg_catalog.jsonb_build_object(
   'status','EXISTING_ORIGINAL_QUALIFIED_DIAGNOSTIC_TEST_PREPARATION',
   'phase','BLOCKED','warrant_mode','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
   'new_job_created',false,'independent_final_receipt_verified',false,
   'case_specific_maintenance_ci_red_attested',false,
   'canonical_owner_business_original_missing',true);
 END IF;
 SELECT s.shift_id,s.owner_id,s.status,
  o.original_work_id,o.source_ref,o.phase,o.attempts,
  o.model_response_id,o.provider_comment_id
 INTO v
 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.riley_pr_review_originals_v1 o
  ON o.shift_id=s.shift_id AND o.owner_id=s.owner_id
 WHERE s.shift_id=p_shift_id ORDER BY o.created_at LIMIT 1;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
   'status','NO_EXISTING_SAME_ORIGINAL_FOR_SHIFT',
   'original_job_completed',false,'independent_final_receipt_verified',false,
   'new_job_created',false,'installation_authorized',false); END IF;
 SELECT w.mode,w.state,w.source_scope INTO v_warrant
 FROM reality_internal.governed_employee_completion_warrants_v1 w
 WHERE w.shift_id=p_shift_id AND w.owner_id=v.owner_id LIMIT 1;
 SELECT f.receipt_id,f.original_work_id,f.outcome,f.final_evidence_sha256
 INTO v_receipt
 FROM reality_internal.governed_original_independent_final_receipts_v1 f
 WHERE f.shift_id=p_shift_id AND f.owner_id=v.owner_id
  AND f.original_work_id=v.original_work_id
  AND f.source_ref=v.source_ref
 ORDER BY f.recorded_at DESC LIMIT 1;
 SELECT x.maintenance_id,x.staging_receipt_sha256
 INTO v_staged
 FROM reality_internal.owner_maintenance_external_regression_evidence_v1 x
 WHERE x.shift_id=p_shift_id AND x.owner_id=v.owner_id
  AND x.source_ref=v.source_ref LIMIT 1;
 SELECT r.maintenance_id,r.final_receipt_sha256,r.evidence_verdict
 INTO v_review
 FROM reality_internal.owner_maintenance_external_regression_signed_reviews_v1 r
 WHERE r.shift_id=p_shift_id AND r.owner_id=v.owner_id
  AND r.source_ref=v.source_ref LIMIT 1;
 SELECT e.epoch_status,e.receipt_sha256,e.maintenance_id
 INTO v_epoch
 FROM reality_internal.signed_maintenance_ci_source_epochs_v1 e
 JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
  ON m.incident_id=e.maintenance_id AND m.owner_id=e.owner_id
  AND m.source_ref=e.source_ref
 WHERE e.shift_id=p_shift_id AND e.owner_id=v.owner_id
  AND e.source_ref=v.source_ref
 ORDER BY e.recorded_at DESC LIMIT 1;
 RETURN pg_catalog.jsonb_build_object(
 'status',CASE
  WHEN v_receipt.outcome='SUCCEEDED' AND
   v_receipt.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
   THEN 'EXISTING_ORIGINAL_HAS_INDEPENDENT_FINAL_RECEIPT'
  WHEN v_warrant.state='ACTIVE' AND EXISTS (
   SELECT 1 FROM pg_catalog.jsonb_array_elements(
    CASE WHEN pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
     THEN v_warrant.source_scope ELSE '[]'::jsonb END
   ) AS scope(entry)
   JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
    ON m.owner_id=v.owner_id AND m.source_ref=v.source_ref
    AND m.incident_id::text=scope.entry->>'maintenance_id'
   WHERE scope.entry->>'source_ref'=v.source_ref
    AND scope.entry->>'origin_shift_id'=m.origin_shift_id::text
    AND scope.entry->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256
    AND m.original_job_completed IS FALSE
    AND m.production_changed IS FALSE
    AND v_warrant.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  ) THEN 'EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE'
  WHEN v_warrant.mode<>'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' OR
   v_warrant.state<>'ACTIVE' OR v_warrant.mode IS NULL
   THEN 'EXISTING_ORIGINAL_NOT_AUTHORIZED_BY_MAINTENANCE_SHIFT'
  WHEN v.phase='BLOCKED'
   THEN 'EXISTING_ORIGINAL_BLOCKED_REQUALIFICATION_REQUIRED'
  ELSE 'EXISTING_ORIGINAL_GOVERNED_EXECUTION_REQUIRES_FRESH_ACCEPTANCE'
 END,
 'shift_id',v.shift_id,'owner_id',v.owner_id,
 'original_work_id',v.original_work_id,'source_ref',v.source_ref,
 'phase',v.phase,'attempts',v.attempts,'warrant_mode',v_warrant.mode,
 'existing_maintenance_id',v_staged.maintenance_id,
 'staged_external_evidence_sha256',v_staged.staging_receipt_sha256,
 'signed_external_review_receipt_sha256',v_review.final_receipt_sha256,
 'canonical_owner_business_original_missing',
 EXISTS (
  SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
  WHERE m.owner_id=v.owner_id AND m.claimed_shift_id=p_shift_id
   AND m.source_ref=v.source_ref
   AND m.maintenance_kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
   AND m.original_customer_work_id IS NULL
   AND m.independent_review_status='NO_ORIGINAL_ADMISSION_CONFIRMED'
   AND NOT EXISTS (
    SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c
    WHERE c.owner_id=m.owner_id AND c.source_ref=m.source_ref
     AND c.shift_id IN(m.origin_shift_id,p_shift_id))
 ),
 'case_specific_maintenance_ci_red_attested',
 coalesce((select count(*)>0
 from reality_internal.owner_maintenance_independent_case_ci_v1 proof
 join reality_internal.owner_internal_maintenance_jobs_v1 m
  on m.incident_id=proof.maintenance_id
  and m.owner_id=proof.owner_id and m.source_ref=proof.source_ref
  and m.independent_frozen_test_receipt_sha256=proof.case_specific_ci_receipt_sha256
 where proof.shift_id=p_shift_id and proof.owner_id=v.owner_id
  and proof.source_ref=v.source_ref),false),
 'scoped_maintenance_case_ci_receipts',
 coalesce((
  select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
   'maintenance_id',proof.maintenance_id,
   'source_ref',proof.source_ref,
   'github_run_id',proof.github_run_id,
   'case_specific_ci_receipt_sha256',proof.case_specific_ci_receipt_sha256,
   'frozen_source_red_verified',true,
   'corrected_code_green_verified',true,
   'repair_installed',false,
   'original_job_completed',false
  ) order by proof.maintenance_id)
  from reality_internal.owner_maintenance_independent_case_ci_v1 proof
  join reality_internal.owner_internal_maintenance_jobs_v1 m
   on m.incident_id=proof.maintenance_id and m.owner_id=proof.owner_id
   and m.source_ref=proof.source_ref and m.claimed_shift_id=p_shift_id
   and m.independent_frozen_test_receipt_sha256=proof.case_specific_ci_receipt_sha256
  where proof.owner_id=v.owner_id and proof.shift_id=p_shift_id
   and v_warrant.state='ACTIVE'
   and exists(select 1 from pg_catalog.jsonb_array_elements(
    case when pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
    then v_warrant.source_scope else '[]'::jsonb end) scope(entry)
    where scope.entry->>'maintenance_id'=proof.maintenance_id::text
     and scope.entry->>'source_ref'=proof.source_ref)
 ),'[]'::jsonb),
 'maintenance_source_epoch_status',v_epoch.epoch_status,
 'maintenance_source_epoch_receipt_sha256',v_epoch.receipt_sha256,
 'next_action',CASE
  WHEN v_epoch.epoch_status='SOURCE_EPOCH_CHANGED_REQUALIFICATION_REQUIRED'
   THEN 'REQUALIFY_CHANGED_MAINTENANCE_SOURCE_BEFORE_CI'
  WHEN v_epoch.epoch_status='SOURCE_EPOCH_ATTESTED_EXECUTABLE_RED_REQUIRED'
   AND EXISTS (
    SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
    JOIN pg_catalog.jsonb_array_elements(
     CASE WHEN pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
      THEN v_warrant.source_scope ELSE '[]'::jsonb END
    ) scope(entry)
     ON scope.entry->>'maintenance_id'=m.incident_id::text
     AND scope.entry->>'source_ref'=m.source_ref
     AND scope.entry->>'origin_shift_id'=m.origin_shift_id::text
     AND scope.entry->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256
    WHERE m.owner_id=v.owner_id AND m.claimed_shift_id=p_shift_id
     AND m.source_ref=v.source_ref
     AND m.maintenance_kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
     AND m.independent_review_status='NO_ORIGINAL_ADMISSION_CONFIRMED'
     AND m.original_customer_work_id IS NULL
     AND m.independent_frozen_test_receipt_sha256 IS NULL
     AND m.original_job_completed=false AND m.production_changed=false
     AND NOT EXISTS (
      SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c
      WHERE c.owner_id=m.owner_id
       AND c.source_ref=m.source_ref
       AND c.shift_id IN(m.origin_shift_id,p_shift_id))
   )
   THEN 'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI'
  WHEN v_epoch.epoch_status='SOURCE_EPOCH_ATTESTED_EXECUTABLE_RED_REQUIRED'
   THEN 'RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED'
  WHEN v_review.final_receipt_sha256 IS NOT NULL THEN
  'CASE_SPECIFIC_CI_RED_AND_EXACT_ORIGINAL_EXECUTION_AUTHORITY_REQUIRED'
  WHEN v_staged.staging_receipt_sha256 IS NOT NULL THEN
  'SIGNED_INDEPENDENT_GITHUB_REVIEW_AND_ORIGINAL_AUTHORITY_REQUIRED'
  ELSE 'ORIGINAL_GOVERNANCE_AND_SOURCE_QUALIFICATION_REQUIRED' END,
 'independent_final_receipt_id',v_receipt.receipt_id,
 'independent_final_receipt_verified',
  coalesce(v_receipt.outcome='SUCCEEDED' AND
   v_receipt.final_evidence_sha256~'^sha256:[a-f0-9]{64}$',false),
 'original_job_completed',coalesce(v_receipt.outcome='SUCCEEDED' AND
   v_receipt.final_evidence_sha256~'^sha256:[a-f0-9]{64}$',false),
 'new_job_created',false,'installation_authorized',false,
 'production_changed',false,'read_only',true);
END $function$;

-- Source-bound diagnostic continuation: a qualified review can request exactly
-- one inert test draft from the existing signed worker. No RED verdict, repair,
-- installation, business execution or external CI dispatch is inferred.
ALTER TABLE reality_internal.final_loop_resume_conditions_v1
 DROP CONSTRAINT IF EXISTS final_loop_resume_conditions_v1_condition_kind_check;
ALTER TABLE reality_internal.final_loop_resume_conditions_v1
 ADD CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
 'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION',
 'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION'));
ALTER TABLE reality_internal.final_loop_resume_events_v1
 DROP CONSTRAINT IF EXISTS final_loop_resume_events_v1_signal_kind_check;
ALTER TABLE reality_internal.final_loop_resume_events_v1
 ADD CONSTRAINT final_loop_resume_events_v1_signal_kind_check CHECK(signal_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
 'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION',
 'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION'));
CREATE UNIQUE INDEX IF NOT EXISTS final_loop_diagnostic_test_preparation_once_v1
 ON reality_internal.final_loop_resume_events_v1(shift_id,original_work_id,source_receipt_sha256)
 WHERE signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION';

CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_test_release_scope_v1(p_release_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $test_release$
DECLARE a record; d jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 rel
 WHERE rel.claim_id=p_release_claim AND rel.state='CLAIMED_ONCE'
  AND rel.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND rel.provider_alias_observed_at>=rel.claimed_at
  AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
  AND rel.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.runtime_scope @> '{"diagnostic_only":true,"diagnostic_test_preparation_v1":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND rel.runtime_scope->>'release_sha'=rel.release_sha AND rel.runtime_scope->>'release_ref'=rel.release_ref
  AND rel.runtime_scope->>'owner_id'=rel.owner_id::text AND rel.runtime_scope->>'shift_id'=rel.shift_id::text
  AND rel.runtime_scope->>'scheduled_alias'=rel.scheduled_alias
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=rel.scheduled_alias AND newer.provider_alias_observed_at>rel.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',a.runtime_scope->>'diagnostic_review_receipt_sha256');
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
  'root_cause_verified',false,'frozen_red_verified',false),false) THEN RETURN NULL;END IF;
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

-- Called only after the existing canonical claim has validated the live
-- worker lease, active warrant, preview binding and release SHA.
CREATE OR REPLACE FUNCTION reality_internal.claim_diagnostic_test_preparation_event_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,p_worker uuid,p_lease uuid,p_plan text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $test_claim$
DECLARE e record; d jsonb; n integer;
BEGIN
 IF current_user<>'service_role' OR NOT EXISTS(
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


-- Exact signed diagnostic test preparation. The receipt is inert draft data,
-- not authority for external CI, execution, installation, or settlement.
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
 AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 actual_run
 WHERE actual_run.run_id=p_worker_run_id AND actual_run.status='STARTED' AND actual_run.finished_at IS NULL
 AND actual_run.started_at>pg_catalog.clock_timestamp()-interval '3 minutes');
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

CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE ledger_stage jsonb; demand record; child_return jsonb;
BEGIN
 -- Preserve reserved provider uncertainty on actual terminal worker records.
 -- No new notification route, no direct HTTP call, no execution grant.
 IF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
  IF OLD.status='STARTED' AND NEW.status IN ('COMPLETED','FAILED') THEN
   -- Retain terminal worker history even if incident projection fails.
   -- The existing lease release retries only this idempotent readback.
   BEGIN
    PERFORM reality_internal.reconcile_terminal_provider_reservation_v1(NEW.run_id);
   EXCEPTION WHEN query_canceled OR OTHERS THEN
    RAISE WARNING 'PROVIDER_RESERVATION_INCIDENT_PENDING_DURABLE_RESERVATION_RETAINED';
   END;
  END IF;
  -- An exact, observed diagnostic investigation has already returned its
  -- evidence. Do not make its terminal acknowledgement depend on another
  -- full graph reconciliation in the same transaction. The existing lease
  -- release still drives the governed continuation, with no new wake source.
  IF OLD.status='STARTED' AND NEW.status='COMPLETED'
   AND NEW.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION'
   AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=NEW.run_id
     AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
     AND a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope @> '{"diagnostic_only":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
    WHERE ev.governed_wake_worker_run_id=NEW.run_id AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
     AND ev.state='SHADOW_OBSERVED' AND ev.observed_at<=NEW.finished_at)
   THEN RETURN NEW;END IF;
  -- Preserve the exact legacy trigger admission conditions.
  IF NOT (OLD.status='STARTED' AND NEW.status='COMPLETED'
   AND NEW.worker_stage IN ('SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION',
    'INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION',
    'SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','LEDGER_RETURN_RESPONSE_PUBLICATION',
    'TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION','DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION','DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION')) THEN RETURN NEW; END IF;
 END IF;
 -- Reuse the existing governed qualifier on receipt of a saved continuation.
 -- This is not a second executor, a direct HTTP wake, or an authority grant.
 IF TG_TABLE_NAME='owner_chat_existing_shift_wakes_v1' THEN
  BEGIN
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'CHAT_CONTINUATION_QUALIFICATION_PENDING_DURABLE_INTENT_RETAINED';
  END;
  RETURN NEW;
 END IF;
 IF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_requested_at=pg_catalog.clock_timestamp() WHERE shift_id=NEW.shift_id;
 ELSIF TG_TABLE_NAME='final_loop_resume_events_v1' THEN
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_requested_at=pg_catalog.clock_timestamp() WHERE event_id=NEW.event_id;
 END IF;
 -- Notification failures must not roll back durable authorization or evidence.
 BEGIN
  IF TG_TABLE_NAME='final_loop_child_approval_packets_v1' THEN
   -- Exact authenticated approval is a proof demand, never a direct model call.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
    AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
  ELSIF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
   IF NEW.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND NEW.runtime_scope->>'diagnostic_only'='true' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;
   IF NEW.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL' THEN
    -- This is not an original-bound continuation. Do not synthesize one.
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;
   -- An exact staged operator witness can be consumed only after the
   -- already-authorized successor release is independently observed.
   -- The existing reconciliation function owns the single notifier call.
   IF reality_internal.try_staged_parent_integration_recovery_v1(NEW.shift_id,NEW.claim_id)
   THEN RETURN NEW;END IF;
   -- A verified release observation is a concrete proof demand. Recompute the
   -- existing source inventory for this shift before either continuation path.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   IF NEW.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' THEN
    ledger_stage:=public.reality_stage_final_loop_ledger_return_v1(NEW.shift_id,NEW.claim_id);
   END IF;
   -- The qualified evidence-return route takes precedence. Never create an
   -- ordinary continuation alongside the distinct evidence-only event.
   IF coalesce(ledger_stage->>'status','') NOT IN
    ('LEDGER_RETURN_EVENT_STAGED','LEDGER_RETURN_CONDITION_ALREADY_STAGED_NO_REPLAY') THEN
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(NEW.request_id);
   END IF;
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  ELSIF TG_TABLE_NAME='final_loop_parent_deliveries_v1' THEN
   -- A new external publication approval is a distinct proof demand.
   IF NEW.status='APPROVED_ONCE' AND OLD.status='AWAITING_EXACT_PUBLICATION_APPROVAL' THEN
    PERFORM reality_internal.stage_final_loop_parent_continuation_v1(a.claim_id)
    FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
   END IF;
  ELSIF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
   -- Every durably completed signed capability returns to the existing
   -- Qualifier under its witnessed owner/shift. No fixed next action, no
   -- replay of the consumed claim, and no new execution authority.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' THEN
    BEGIN
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
     FROM reality_internal.governed_signed_worker_release_wakes_v1 w
     WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$';
    EXCEPTION WHEN OTHERS THEN
     RAISE WARNING 'COMPLETED_CAPABILITY_QUALIFICATION_RETURN_PENDING';
    END;
   END IF;
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND EXISTS(SELECT 1
     FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.parent_continuation_stage IS NOT NULL) THEN
    PERFORM reality_internal.finish_final_loop_parent_continuation_v1(NEW.run_id);
    RETURN NEW;
   END IF;
   -- Restore the previously qualified technical-evidence -> original review return.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
    PERFORM reality_internal.stage_final_loop_verified_review_return_v1(NEW.run_id);
   END IF;
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='LEDGER_RETURN_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
     AND reality_internal.read_final_loop_release_successor_scope_v1(a.claim_id) IS NOT NULL;
   END IF;
   -- Return the actual independent receipt on the same signed completion.
   -- No model call, worker dispatch, new authority or parent settlement.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' THEN
    FOR demand IN SELECT DISTINCT e.shift_id,e.original_work_id,e.continuity_head_sha256,e.continuity_revision
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.final_loop_child_review_work_v1 c ON c.independent_verifier_run_id=NEW.run_id
      AND c.canonical_verify_invocation_run_id=NEW.run_id AND c.shift_id=e.shift_id
      AND c.parent_original_work_id=e.original_work_id AND c.phase='INDEPENDENTLY_VERIFIED'
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     child_return:=public.reality_return_final_loop_invocation_observations_v1(demand.shift_id,
       demand.original_work_id,NEW.run_id,demand.continuity_head_sha256,demand.continuity_revision);
    END LOOP;
   END IF;
   -- A completed signed worker with an unobserved qualifier event is a
   -- proof demand, not permission to rerun that worker or its provider effect.
   -- Recompute for the exact witnessed shift before trying the existing
   -- evidence-only stage. Its verifier independently checks the complete scope.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','WORKER_RESPONSE_PUBLICATION') THEN
    FOR demand IN
     SELECT DISTINCT e.shift_id,a.claim_id
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
      ON w.worker_run_id=NEW.run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     JOIN reality_internal.governed_worker_release_approvals_v1 a
      ON a.claim_id=w.release_claim_id AND a.claim_id=e.release_continuation_claim_id
       AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=w.running_release_sha
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
      AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
      AND e.ledger_return_condition_sha256 IS NULL
      AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND a.state='CLAIMED_ONCE' AND a.provider_alias_observed_at IS NOT NULL
      AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     PERFORM public.reality_stage_final_loop_ledger_return_v1(demand.shift_id,demand.claim_id);
    END LOOP;
   END IF;
   -- A returned preparation or independently verified receipt may
   -- stage exactly one subsequent event; all checks are repeated.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('LEDGER_RETURN_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION') THEN
    PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   END IF;
   -- Only a completed investigation may request a distinct review run.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND (NEW.worker_stage='SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION'
     OR (NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' AND EXISTS(
       SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
        WHERE i.source_evidence->>'worker_run_id'=NEW.run_id::text
         AND i.source_evidence->>'blocker_code'='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED'
         AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'))) THEN
    PERFORM reality_internal.stage_final_loop_independent_investigation_review_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   ELSIF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.stage_final_loop_terminal_technical_evidence_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   END IF;
  ELSIF TG_TABLE_NAME='governed_preview_shift_worker_leases_v1' THEN
   IF NEW.claim_id IS DISTINCT FROM OLD.claim_id THEN
    -- The old lease identity remains observable in OLD during replacement.
    PERFORM reality_internal.reconcile_expired_provider_worker_v1(
     OLD.claim_id,OLD.claimed_at,OLD.lease_expires_at,OLD.released_at);
   END IF;
   IF NEW.released_at IS NOT NULL AND OLD.released_at IS DISTINCT FROM NEW.released_at THEN
    PERFORM reality_internal.reconcile_terminal_provider_reservation_v1(w.worker_run_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_lease_id=NEW.claim_id;
    -- A lease-release event is the existing missed-wake recovery boundary.
    -- Never create a second scheduler or repeat a consumed claim.
    IF reality_internal.try_staged_parent_integration_recovery_v1(NULL,NULL)
    THEN RETURN NEW;END IF;
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL);
   END IF;
  ELSE
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN query_canceled OR OTHERS THEN
  -- A bounded continuation failure must not discard the outer durable
  -- acknowledgment. The existing watchdog reconciles the saved frontier.
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED SQLSTATE=%',SQLSTATE;
 END;
 RETURN NEW;
END $function$;
CREATE OR REPLACE FUNCTION reality_internal.canonical_worker_release_scope_current_v1(p_owner_id uuid, p_shift_id uuid, p_scheduled_alias text, p_scope jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
   ('REQUALIFY_EXISTING_CONTINUITY_SOURCE','PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL')
  OR (p_scope->>'capability_key'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' AND (
   coalesce(p_scope->>'isolated_deployment_id','') !~ '^dpl_[A-Za-z0-9_-]{8,75}$'
   OR p_scope->>'isolated_deployment_id'=p_scope->>'target_deployment_id'
   OR coalesce(p_scope->>'isolated_transport_host','') !~ '^[-a-z0-9]+[.]vercel[.]app$'
   OR coalesce(p_scope->>'independent_transport_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$'))
 THEN RETURN false; END IF;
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
  IF coalesce(p_scope->>'diagnostic_test_preparation_v1'='true',false) IS DISTINCT FROM coalesce(diagnostic->>'diagnostic_test_preparation_v1'='true',false)
   OR p_scope->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM diagnostic->>'diagnostic_review_receipt_sha256' THEN RETURN false;END IF;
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
  AND (p_scope->>'capability_key'<>'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' OR
       o->>'next_qualified_action'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM');
 IF n<>1 THEN RETURN false;END IF;
 END IF;
 END IF; -- diagnostic vs original full handoff
 s:=public.reality_read_governed_worker_release_schedule_v1((p_scope->>'cron_job_id')::bigint);
 RETURN s->>'status'='GOVERNED_RELEASE_CRON_SCHEDULE_READ_ONLY'
  AND s->>'host'=p_scheduled_alias AND s->>'active'='true'
  AND s->>'credential_values_exposed'='false' AND s->>'method'='POST'
  AND s->>'endpoint_path'='/api/reality/governed-employee-shift-worker'
  AND s->>'read_only'='true';
END $function$;
COMMIT;

-- The watchdog can stage delayed triage only on a separately qualified,
-- observed worker release. Test preparation alone is never this capability.
CREATE OR REPLACE FUNCTION reality_internal.stage_saved_signed_builder_triage_wake_v1(
 p_release_claim uuid,p_shift_id uuid,p_incident_id uuid,p_failure_sha256 text)
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $saved_builder_triage_wake$
DECLARE d jsonb; target record; causal text; event_id_found uuid; original_key text;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 d:=reality_internal.read_saved_signed_builder_failure_for_triage_v1(p_shift_id,p_incident_id,p_failure_sha256);
 IF d IS NULL THEN RETURN NULL;END IF;
 original_key:=d->>'original_work_id';
 SELECT a.* INTO target
 FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.claim_id=p_release_claim AND a.shift_id=p_shift_id AND a.owner_id=(d->>'owner_id')::uuid
  AND a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.request_id IS NOT NULL AND a.independent_ci_run_id IS NOT NULL
  AND a.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object(
   'diagnostic_only',true,'builder_failure_triage_v1',true,
   'builder_failure_receipt_sha256',p_failure_sha256,'builder_failure_incident_id',p_incident_id,'original_work_id',original_key,
   'source_ref',d->>'source_ref','continuity_head_sha256',d->>'prior_continuity_head_sha256',
   'continuity_revision',(d->>'prior_continuity_revision')::bigint,
   'runtime_database_project_ref','hvkfreoagbrphwghjajw',
   'production_changed',false,'child_execution_enabled',false,'parent_delivery_enabled',false)
  AND NOT EXISTS (SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_build_object(
  'action','TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY','shift_id',p_shift_id,'original_work_id',original_key,
  'incident_id',p_incident_id,'failure_receipt_sha256',p_failure_sha256)::text,'UTF8')),'hex');
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended(
  'reality:exact-saved-builder-triage:'||causal,0)) THEN RETURN NULL;END IF;
 SELECT e.event_id INTO event_id_found FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.shift_id=p_shift_id AND e.original_work_id=original_key AND e.event_causality_sha256=causal
  AND e.owner_id=target.owner_id AND e.release_continuation_claim_id=p_release_claim AND e.state='SHADOW_PENDING'
  AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL;
 IF FOUND THEN RETURN event_id_found;END IF;
 IF EXISTS (SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.shift_id=p_shift_id AND e.original_work_id=original_key
    AND (e.event_causality_sha256=causal OR e.state='SHADOW_PENDING')) THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
  source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
  signal_next_action,release_continuation_claim_id)
 VALUES(p_shift_id,target.owner_id,original_key,d->>'source_ref','VERIFIED_DIAGNOSTIC_TEST_PREPARATION',
  p_failure_sha256,d->>'authority_receipt_sha256',causal,d->>'prior_continuity_head_sha256',
  (d->>'prior_continuity_revision')::bigint,'TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY',p_release_claim)
 ON CONFLICT DO NOTHING RETURNING event_id INTO event_id_found;
 RETURN event_id_found;
END $saved_builder_triage_wake$;
REVOKE ALL ON FUNCTION reality_internal.stage_saved_signed_builder_triage_wake_v1(uuid,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- No generic incident fallback. An observed triage release must identify one
-- exact incident, receipt, owner and original before the watchdog stages a wake.
CREATE OR REPLACE FUNCTION reality_internal.stage_watchdog_saved_builder_triage_v1()
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $watchdog_saved_builder_triage$
DECLARE exact record; n integer; candidates jsonb;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
   'claim_id',a.claim_id,'shift_id',a.shift_id,'incident_id',i.incident_id,'failure_sha256',i.source_evidence->>'failure_receipt_sha256'))
 INTO n,candidates
 FROM reality_internal.governed_worker_release_approvals_v1 a
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=a.owner_id AND i.shift_id=a.shift_id
  AND i.kind='SIGNED_MAINTENANCE_BUILDER_FAILED' AND i.phase='DETECTED'
  AND i.investigation_attempts=0 AND i.investigation_lease_id IS NULL
  AND i.incident_id::text=a.runtime_scope->>'builder_failure_incident_id'
  AND i.source_evidence->>'failure_receipt_sha256'=a.runtime_scope->>'builder_failure_receipt_sha256'
 WHERE a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
  AND a.state='CLAIMED_ONCE' AND a.claim_id IS NOT NULL
  AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.runtime_scope @> '{"diagnostic_only":true,"builder_failure_triage_v1":true,"runtime_database_project_ref":"hvkfreoagbrphwghjajw"}'::jsonb
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND NOT EXISTS (SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at);
 IF n<>1 THEN RETURN NULL;END IF;
 SELECT * INTO exact FROM pg_catalog.jsonb_to_record(candidates->0)
  AS x(claim_id uuid,shift_id uuid,incident_id uuid,failure_sha256 text);
 RETURN reality_internal.stage_saved_signed_builder_triage_wake_v1(exact.claim_id,exact.shift_id,exact.incident_id,exact.failure_sha256);
END $watchdog_saved_builder_triage$;
REVOKE ALL ON FUNCTION reality_internal.stage_watchdog_saved_builder_triage_v1()
 FROM PUBLIC,anon,authenticated,service_role;

-- Claim only the evidence wake. The durable failure remains untouched, so a
-- worker exit cannot turn this claim into authorization to read or retry.
CREATE OR REPLACE FUNCTION reality_internal.claim_saved_signed_builder_triage_wake_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,p_worker uuid,p_lease uuid,p_plan text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $claim_saved_builder_triage$
DECLARE ev record; d jsonb; causal text; n integer;
BEGIN
 IF current_user<>'service_role' OR p_nonce IS NULL OR NOT EXISTS(
  SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker
  WHERE s.owner_id=p_owner AND s.shift_id=p_shift AND s.plan_fingerprint=p_plan AND s.closed_at IS NULL
   AND s.authorized_at IS NOT NULL AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
   AND r.status='STARTED' AND r.finished_at IS NULL AND r.started_at>=l.claimed_at
   AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes') THEN RETURN NULL;END IF;
 SELECT e.*,i.incident_id AS builder_incident_id INTO ev
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=p_release_sha
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.shift_id=e.shift_id AND i.owner_id=e.owner_id
  AND i.incident_id::text=a.runtime_scope->>'builder_failure_incident_id'
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.shift_id=p_shift
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND e.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY'
  AND e.state='SHADOW_PENDING' AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
  AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
  AND a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.independent_ci_run_id IS NOT NULL AND a.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object(
   'diagnostic_only',true,'builder_failure_triage_v1',true,'builder_failure_receipt_sha256',e.source_receipt_sha256,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'plan_fingerprint',p_plan,'runtime_database_project_ref','hvkfreoagbrphwghjajw',
   'production_changed',false,'child_execution_enabled',false,'parent_delivery_enabled',false)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 FOR UPDATE OF e SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=reality_internal.read_saved_signed_builder_failure_for_triage_v1(p_shift,ev.builder_incident_id,ev.source_receipt_sha256);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object(
  'owner_id',p_owner,'shift_id',p_shift,'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
  'failure_receipt_sha256',ev.source_receipt_sha256,'authority_receipt_sha256',ev.previous_receipt_sha256,
  'prior_continuity_head_sha256',ev.continuity_head_sha256,'prior_continuity_revision',ev.continuity_revision,
  'read_only',true,'source_read_authorized',false,'replay_authorized',false),false)
  OR d->>'failed_worker_run_id'=p_worker::text THEN RETURN NULL;END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_build_object(
  'action','TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY','shift_id',p_shift,'original_work_id',ev.original_work_id,
  'incident_id',ev.builder_incident_id,'failure_receipt_sha256',ev.source_receipt_sha256)::text,'UTF8')),'hex');
 IF ev.event_causality_sha256 IS DISTINCT FROM causal THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker
 WHERE event_id=p_event AND governed_wake_worker_run_id IS NULL;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('event_id',p_event,'triage_worker_run_id',p_worker,'triage_worker_lease_id',p_lease,
  'triage_worker_release_sha',p_release_sha,'triage_release_claim_id',ev.release_continuation_claim_id);
END $claim_saved_builder_triage$;
REVOKE ALL ON FUNCTION reality_internal.claim_saved_signed_builder_triage_wake_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.claim_saved_signed_builder_triage_wake_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text)
 TO service_role;
GRANT EXECUTE ON FUNCTION reality_internal.read_saved_signed_builder_failure_for_triage_v1(uuid,uuid,text)
 TO service_role;
 THEN RETURN NULL;END IF;
   diagnostic_event:=reality_internal.stage_watchdog_saved_builder_triage_v1();
   IF diagnostic_event IS NULL THEN RETURN NULL;END IF;
  ELSIF diagnostic.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   diagnostic_event:=reality_internal.stage_diagnostic_test_preparation_v1(release_claim);
  ELSE
   IF diagnostic.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
    diagnostic_event:=reality_internal.stage_final_loop_independent_investigation_review_v1(diagnostic.request_id);
   END IF;
   IF diagnostic_event IS NULL THEN
    diagnostic_event:=reality_internal.stage_qualifier_diagnostic_event_v1(release_claim);
   END IF;
  END IF;
  IF diagnostic_event IS NULL AND diagnostic.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' THEN
   delivery_recovery:=reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(release_claim);
   IF delivery_recovery IS NOT NULL THEN diagnostic_event:=(delivery_recovery->>'event_id')::uuid;END IF;
  END IF;
  IF diagnostic_event IS NULL THEN
   IF diagnostic.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
    AND pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
    PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(diagnostic.request_id);
   END IF;
   RETURN NULL;
  END IF;
  SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
   WHERE ev.event_id=diagnostic_event AND ev.owner_id=w.owner_id AND ev.shift_id=w.shift_id
   AND ((diagnostic.runtime_scope->>'diagnostic_test_preparation_v1'='true' AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION')
    OR (diagnostic.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true' AND
     (ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' OR
      (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND diagnostic.runtime_scope->>'diagnostic_review_continuation_v1'='true'))))
   AND ev.release_continuation_claim_id=release_claim AND ev.state='SHADOW_PENDING'
   AND ev.governed_wake_worker_run_id IS NULL
   AND (ev.governed_wake_request_id IS NULL OR
    (delivery_recovery IS NOT NULL AND ev.governed_wake_request_id::text=delivery_recovery->>'previous_network_request_id'
     AND ev.governed_wake_nonce::text=delivery_recovery->>'previous_nonce'))
   FOR UPDATE OF ev SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  target:='https://'||diagnostic.scheduled_alias||'/api/reality/governed-employee-shift-worker';
  approved_sha:=diagnostic.release_sha;
  is_start:=false;
 ELSE
 SELECT a.* INTO admission FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL' AND a.state='CLAIMED_ONCE'
 AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.provider_alias_observed_at>=a.claimed_at
 AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  admission_release:=true;
  IF p_shift_id IS NOT NULL AND p_shift_id<>admission.shift_id THEN RETURN NULL;END IF;
  IF admission.source_admission_network_request_id IS NOT NULL OR
   NOT coalesce(reality_internal.source_admission_release_authority_current_v1(admission.claim_id),false) THEN RETURN NULL;END IF;
  IF NOT coalesce(reality_internal.source_admission_scope_current_v1(admission.owner_id,admission.shift_id,admission.runtime_scope),false)
  OR admission.runtime_scope->>'runtime_database_project_ref' IS DISTINCT FROM 'hvkfreoagbrphwghjajw'
  OR admission.runtime_scope->>'child_execution_enabled' IS DISTINCT FROM 'false'
  OR admission.runtime_scope->>'parent_delivery_enabled' IS DISTINCT FROM 'false'
  THEN RETURN NULL;END IF;
  SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
  WHERE x.owner_id=admission.owner_id AND x.shift_id=admission.shift_id
  AND x.plan_fingerprint=admission.runtime_scope->>'plan_fingerprint'
  AND x.state='ACTIVE' AND (x.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' OR
   (x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND (admission.runtime_scope->>'additional_source_authority'='EXACT_SOURCE_ADMISSION_ONLY' AND admission.runtime_scope->>'additional_source_authority_minutes'='480')))
  FOR UPDATE OF x SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  release_claim:=admission.claim_id;
  SELECT a.* INTO admission FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.claim_id=release_claim AND a.source_admission_network_request_id IS NULL
  FOR UPDATE OF a SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  IF NOT coalesce(reality_internal.source_admission_scope_current_v1(admission.owner_id,admission.shift_id,admission.runtime_scope),false)
   OR NOT coalesce(reality_internal.source_admission_release_authority_current_v1(admission.claim_id),false) THEN RETURN NULL;END IF;
  target:='https://'||admission.scheduled_alias||'/api/reality/governed-employee-shift-worker';
  approved_sha:=admission.release_sha;
  is_start:=false;
 ELSE
 IF (SELECT count(*) FROM reality_internal.governed_employee_shifts_v1 s
     JOIN reality_internal.governed_employee_completion_warrants_v1 x
       ON x.shift_id=s.shift_id AND x.owner_id=s.owner_id AND x.plan_fingerprint=s.plan_fingerprint
     WHERE s.closed_at IS NULL AND s.authorized_at IS NOT NULL
       AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
       AND s.planned_start_at<=now_at AND s.planned_end_at>now_at
       AND (s.planned_end_at='infinity'::timestamptz OR (x.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' AND EXISTS(
        SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
        WHERE a.owner_id=s.owner_id AND a.shift_id=s.shift_id AND a.state='CLAIMED_ONCE'
         AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
         AND a.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
         AND a.provider_alias_observed_at>=a.claimed_at
         AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
         AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
          WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
       AND x.state='ACTIVE')<>1 THEN RETURN NULL; END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE (p_shift_id IS NULL OR x.shift_id=p_shift_id)
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
  AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=now_at AND s.planned_end_at>now_at
  AND (s.planned_end_at='infinity'::timestamptz OR (x.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' AND EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=s.owner_id AND a.shift_id=s.shift_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND a.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
    AND a.provider_alias_observed_at>=a.claimed_at
    AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
  AND x.state='ACTIVE' AND x.mode IN ('UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',
   'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')
  AND x.plan_fingerprint ~ '^sha256:[a-f0-9]{64}$'
 FOR UPDATE OF x SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- A verified one-use review release supplies its own pinned alias/commit.
 -- The provider GET readback is recorded only by the trusted release
 -- controller after delivery. The receiver still must attest before work.
 SELECT a.claim_id,a.release_sha INTO release_claim,approved_sha
 FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=w.owner_id AND a.shift_id=w.shift_id
 AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND a.state='CLAIMED_ONCE' AND a.claim_id IS NOT NULL
 AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.provider_alias_observed_at>=a.claimed_at
 AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false'
 AND a.runtime_scope->>'parent_delivery_enabled'='false'
 AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  review_release:=true;
  target:='https://'||'reality-signed-worker-maloney2323-5310s-projects.vercel.app'||'/api/reality/governed-employee-shift-worker';
 ELSE
 -- A finite business warrant cannot fall through to the generic legacy wake.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 sh
  WHERE sh.shift_id=w.shift_id AND sh.planned_end_at<>'infinity'::timestamptz) THEN RETURN NULL;END IF;
 -- Legacy releases still require their existing Vault pin and completed witness.
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_canonical_worker_url_v1'),
        max(decrypted_secret) FILTER(WHERE name='reality_final_loop_canonical_worker_release_sha_v1')
 INTO target,approved_sha FROM vault.decrypted_secrets
 WHERE name IN('reality_final_loop_canonical_worker_url_v1','reality_final_loop_canonical_worker_release_sha_v1');
 IF target IS DISTINCT FROM 'https://reality-signed-worker-maloney2323-5310s-projects.vercel.app/api/reality/governed-employee-shift-worker'
 OR approved_sha IS NULL OR approved_sha !~ '^[a-f0-9]{40}$' THEN RETURN NULL; END IF;
 SELECT a.claim_id INTO release_claim FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.release_sha=approved_sha
 AND a.state='CLAIMED_ONCE' AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 AND EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v
   JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=v.worker_run_id
   WHERE v.release_claim_id=a.claim_id AND v.owner_id=w.owner_id AND v.shift_id=w.shift_id
   AND v.running_release_sha=a.release_sha AND v.running_release_ref=a.release_ref
   AND a.capability_key=ANY(v.registered_capabilities) AND run.status='COMPLETED'
   AND run.worker_stage='WORKER_RESPONSE_PUBLICATION' AND run.finished_at IS NOT NULL)
 ORDER BY a.claimed_at DESC LIMIT 1;
 IF NOT FOUND THEN RETURN NULL;END IF;
 END IF;
 is_start:=NOT review_release AND w.governed_start_requested_at IS NOT NULL AND w.governed_start_request_id IS NULL
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shift_worker_pulses_v1 p
   WHERE p.shift_id=w.shift_id AND p.owner_id=w.owner_id
    AND p.last_worker_seen_at>=w.governed_start_requested_at);
 IF NOT is_start THEN
  IF review_release AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' THEN
   PERFORM reality_internal.stage_final_loop_reserved_provider_investigation_v1(release_claim);
  END IF;
  -- Reuse the existing event inbox; one new current source receipt is a hint.
  -- The receiver MUST run the shared Continuity guard and governed policy again.
  SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
  JOIN reality_internal.final_loop_resume_conditions_v1 c
   ON c.owner_id=ev.owner_id AND c.shift_id=ev.shift_id AND c.original_work_id=ev.original_work_id
    AND c.source_ref=ev.source_ref AND c.condition_kind=ev.signal_kind
    AND c.continuity_revision=ev.continuity_revision
    AND c.continuity_head_sha256=ev.continuity_head_sha256
    AND c.subscribed_receipt_sha256=ev.previous_receipt_sha256
  WHERE ev.shift_id=w.shift_id AND ev.owner_id=w.owner_id AND ev.state='SHADOW_PENDING'
   AND ev.governed_wake_requested_at IS NOT NULL AND ev.governed_wake_request_id IS NULL
   AND (ev.release_continuation_claim_id IS NULL OR (review_release AND ev.release_continuation_claim_id=release_claim))
   AND ev.source_receipt_sha256<>ev.previous_receipt_sha256
   AND (NOT review_release OR (
    ((ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM')
     OR (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND ev.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim))
    AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
     WHERE a.claim_id=release_claim AND a.runtime_scope->>'original_work_id'=ev.original_work_id
     AND a.runtime_scope->>'source_ref'=ev.source_ref)))
   -- A distinct current qualifier receipt at a terminal boundary can request
   -- evidence-only investigation. The worker MUST preserve the hard budget;
   -- the existing verifier route cannot dispatch old CI for this action.
   AND ((ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND review_release
     AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY' AND ev.release_continuation_claim_id=release_claim) OR
    ev.signal_kind='INDEPENDENT_FROZEN_CI_RECEIPT' OR
    (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND review_release
     AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND review_release
     AND ev.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action IN
     ('VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
      'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY',
      'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM')))
   AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||
    ev.continuity_revision::text||'|'||ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item
    WHERE item->>'source_ref'=ev.source_ref)
   -- The settled receipt return is not new review or maintenance authority.
   -- Its exact current proof, not the mutable maintenance qualifier, gates
   -- this one signed delivery. All other routes retain their old predicates.
   AND ((ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND review_release
     AND ev.parent_continuation_stage IS NULL AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
     AND reality_internal.read_final_loop_reserved_provider_investigation_v1(ev.owner_id,ev.shift_id,ev.original_work_id,
       ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision) @>
       pg_catalog.jsonb_build_object('receipt_sha256',ev.source_receipt_sha256,'qualifier_receipt_sha256',ev.previous_receipt_sha256,
        'execution_authorized',false,'new_attempt_authorized',false,'replay_authorized',false))
    OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.parent_continuation_stage IS NULL AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
     AND ev.source_ref LIKE 'connector:%'
     AND reality_internal.read_final_loop_verified_provider_investigation_v1(ev.owner_id,ev.shift_id,ev.original_work_id,
       ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision) @>
       pg_catalog.jsonb_build_object('investigation_receipt_sha256',ev.source_receipt_sha256,'reservation_receipt_sha256',ev.previous_receipt_sha256,
        'execution_authorized',false,'new_attempt_authorized',false,'replay_authorized',false))
    OR (ev.parent_continuation_stage IN ('INTEGRATE_PREPARE','PUBLISH','VERIFY','RETURN') AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND reality_internal.read_final_loop_parent_continuation_v1(release_claim) @>
       pg_catalog.jsonb_build_object('stage',ev.parent_continuation_stage,'shift_id',ev.shift_id,'owner_id',ev.owner_id,
        'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
        'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision,
        'prior_receipt_sha256',ev.previous_receipt_sha256,'qualifier_receipt_sha256',ev.source_receipt_sha256,
        'new_authority_granted',false,'production_changed',false))
    OR (ev.parent_continuation_stage IS NULL AND ((ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND EXISTS(
     SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
     WHERE q.owner_id=ev.owner_id AND q.source_ref=ev.source_ref
      AND q.reconciliation_receipt_sha256=ev.source_receipt_sha256
      AND q.reconciliation_snapshot->>'shift_id'=ev.shift_id::text
      AND q.reconciliation_snapshot->>'original_candidate_work_id'=ev.original_work_id
      AND q.reconciliation_next_action=ev.signal_next_action
      AND (
       (ev.signal_next_action='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'
        AND NOT coalesce(q.reconciliation_snapshot->'unsatisfied_gates' ? 'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED',false))
       OR (ev.signal_next_action='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
        AND q.reconciliation_snapshot->>'recovery_terminal_boundary'='true'
        AND q.reconciliation_snapshot->'unsatisfied_gates' ? 'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'original_work_id'=ev.original_work_id
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'remaining_attempts'='0'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'replay_permitted'='false'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'new_attempt_authorized'='false'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'last_attempt_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'last_decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$')
       -- A different, independently accepted review effect may qualify
       -- even when its maintenance strategy is terminal. Do not transport
       -- it through an unqualified maintenance/packet-only release.
       OR (ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
        AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
        AND q.reconciliation_snapshot->>'review_authority_scope'='EXACT_ACCEPTED_READ_ONLY_REVIEW'
        AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
        AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'owner_id'=ev.owner_id::text
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'shift_id'=ev.shift_id::text
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'parent_original_work_id'=ev.original_work_id
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_ref'=ev.source_ref
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'plan_fingerprint'=w.plan_fingerprint
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'execution_authorized'='false'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'owner_approval_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
        AND pg_catalog.to_regprocedure('public.reality_claim_final_loop_child_review_v1(uuid,uuid,jsonb)') IS NOT NULL
        AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
         WHERE a.claim_id=release_claim AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id
          AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
          AND a.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
          AND a.runtime_scope->>'original_work_id'=ev.original_work_id
          AND a.runtime_scope->>'source_ref'=ev.source_ref
          AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
          AND a.runtime_scope->>'independent_qualification_branch_verified'='true'
          AND a.runtime_scope->>'independent_gateway_ci_verified'='true'
          AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
          AND a.provider_alias_observed_at>=a.claimed_at
          AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
          AND a.runtime_scope->>'child_execution_enabled'='false'
          AND a.runtime_scope->>'parent_delivery_enabled'='false'
          AND a.runtime_scope->>'production_changed'='false'
          AND a.independent_isolation_proof_sha256 ~ '^sha256:[a-f0-9]{64}$')))
      AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
        pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
    )) OR (ev.signal_kind='INDEPENDENT_FROZEN_CI_RECEIPT' AND EXISTS(
     SELECT 1 FROM reality_internal.owner_maintenance_independent_case_ci_v1 ci
     WHERE ci.owner_id=ev.owner_id AND ci.shift_id=ev.shift_id AND ci.source_ref=ev.source_ref
      AND ci.case_specific_ci_receipt_sha256=ev.source_receipt_sha256
      AND ci.source_epoch_frozen_red_verified AND ci.code_correction_green_verified
      AND NOT ci.original_customer_job_completed AND NOT ci.artifact_installation_authorized
      AND NOT ci.production_changed))
    OR (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_suspension_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
        AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))
        AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256))
    OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_investigation_v1(
       ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'investigation_receipt_sha256')
     AND ev.previous_receipt_sha256=(reality_internal.read_final_loop_verified_investigation_v1(
       ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'suspension_receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
      WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
       AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))))
    OR (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_terminal_review_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'review_receipt_sha256')
     AND ev.previous_receipt_sha256=(reality_internal.read_final_loop_verified_terminal_review_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'investigation_receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
        AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))))
   )))
  ORDER BY ev.created_at,ev.event_id LIMIT 1 FOR UPDATE OF ev SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
 END IF;
 END IF; -- end legacy original-bound selection
 END IF; -- end diagnostic vs existing release selection
 -- A new authorized start or current evidence can clear only the idle cooldown.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET next_wake_at=now_at WHERE worker_key='preview-governed-employee-shift-worker'
  AND lease_expires_at<=now_at;
 nonce:=pg_catalog.gen_random_uuid();
 -- A pre-original event has no legacy resume row. PL/pgSQL must not
 -- resolve fields of an unassigned record in a CASE expression.
 IF admission_release THEN
  wake_event_id:=(admission.runtime_scope->>'source_plan_id')::uuid;
 ELSIF is_start THEN
  wake_event_id:=w.shift_id;
 ELSE
  wake_event_id:=e.event_id;
 END IF;
 req:=net.http_post(url:=target,body:='{}'::jsonb,headers:=pg_catalog.jsonb_build_object(
  'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,
  'Content-Type','application/json','x-reality-governed-owner-id',w.owner_id::text,
  'x-reality-governed-shift-id',w.shift_id::text,'x-reality-governed-plan-fingerprint',w.plan_fingerprint,
  'x-reality-governed-event-id',wake_event_id::text,'x-reality-governed-wake-nonce',nonce::text,
  'x-reality-governed-wake-kind',CASE WHEN diagnostic_release THEN 'DIAGNOSTIC' WHEN admission_release THEN 'SOURCE_ADMISSION' WHEN is_start THEN 'START' ELSE 'RESUME' END,
  'x-reality-governed-release-sha',approved_sha),
  timeout_milliseconds:=45000);
 IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'GOVERNED_WAKE_TRANSPORT_UNVERIFIED';END IF;
 IF admission_release THEN
  UPDATE reality_internal.governed_worker_release_approvals_v1
  SET source_admission_event_id=wake_event_id,source_admission_nonce=nonce,
   source_admission_network_request_id=req,source_admission_queued_at=now_at
  WHERE claim_id=admission.claim_id AND source_admission_network_request_id IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SOURCE_ADMISSION_QUEUE_RACE_NO_REPLAY';END IF;
 ELSIF is_start THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_request_id=req,governed_start_queued_at=now_at,governed_start_nonce=nonce WHERE shift_id=w.shift_id;
 ELSE
  IF delivery_recovery IS NOT NULL THEN
   -- Keep the expired delivery and exact proof in the existing release
   -- ledger. Only the new nonce can claim the unconsumed event. Queue and
   -- evidence are committed together; no incident attempt is reset.
   UPDATE reality_internal.governed_worker_release_approvals_v1
   SET activation_dispatch=coalesce(activation_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object(
    'unclaimed_diagnostic_delivery_recovery',delivery_recovery||pg_catalog.jsonb_build_object(
     'replacement_network_request_id',req,'replacement_nonce',nonce,'replacement_queued_at',now_at))
   WHERE claim_id=release_claim AND activation_dispatch->'unclaimed_diagnostic_delivery_recovery' IS NULL;
   IF NOT FOUND THEN RAISE EXCEPTION 'DIAGNOSTIC_DELIVERY_RECOVERY_ALREADY_CONSUMED';END IF;
  END IF;
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_request_id=req,governed_wake_queued_at=now_at,governed_wake_nonce=nonce WHERE event_id=e.event_id
    AND governed_wake_worker_run_id IS NULL
    AND (delivery_recovery IS NULL OR (governed_wake_request_id::text=delivery_recovery->>'previous_network_request_id'
      AND governed_wake_nonce::text=delivery_recovery->>'previous_nonce'));
  IF NOT FOUND THEN RAISE EXCEPTION 'GOVERNED_WAKE_EVENT_QUEUE_CONFLICT';END IF;
 END IF;
 RETURN req;
END $function$;
-- Exact independent review evidence connection; legacy suspension paths retained.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_verified_investigation_v1(p_owner_id uuid, p_shift_id uuid, p_original_work_id text, p_source_ref text, p_head text, p_revision bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 WITH suspension AS MATERIALIZED (
  SELECT reality_internal.read_final_loop_verified_suspension_v1(p_owner_id,p_shift_id,p_original_work_id,p_source_ref,p_head,p_revision) AS value
 ), legacy AS MATERIALIZED (
 SELECT pg_catalog.jsonb_build_object('incident_id',i.incident_id,
  'investigation_receipt_sha256',i.investigation_receipt_sha256,'investigation_worker_run_id',run.run_id,
  'investigation_event_id',ev.event_id,'suspension_receipt_sha256',ev.source_receipt_sha256,
  'frozen_source_head_sha',q.reconciliation_snapshot->>'source_head_sha',
  'unresolved_proof_gates',q.reconciliation_snapshot->'unsatisfied_gates') AS value
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.event_id::text=i.source_evidence->>'event_id'
  AND ev.owner_id=i.owner_id AND ev.shift_id=i.shift_id AND ev.original_work_id=p_original_work_id
  AND ev.source_ref=p_source_ref AND ev.continuity_head_sha256=p_head AND ev.continuity_revision=p_revision
  AND ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
  AND ev.state='SHADOW_OBSERVED' AND ev.observed_at>=i.investigated_at
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=ev.governed_wake_worker_run_id
  AND run.status='COMPLETED' AND run.finished_at>=ev.observed_at
  AND run.worker_stage='SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.release_claim_id=ev.release_continuation_claim_id AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.owner_continuity_qualification_routes_v1 q ON q.owner_id=i.owner_id AND q.source_ref=p_source_ref
  AND q.reconciliation_snapshot->>'shift_id'=p_shift_id::text
  AND q.reconciliation_snapshot->>'original_candidate_work_id'=p_original_work_id
  AND q.reconciliation_snapshot->>'source_proof_bound'='true'
  AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
  AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
  AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_head_sha'=q.reconciliation_snapshot->>'source_head_sha'
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'parent_original_work_id'=p_original_work_id
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_ref'=p_source_ref
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'execution_authorized'='false'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'remaining_attempts'='0'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'replay_permitted'='false'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'new_attempt_authorized'='false'
  AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
 CROSS JOIN suspension sus
 WHERE i.owner_id=p_owner_id AND i.shift_id=p_shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF' AND i.qualified_job_id IS NULL
  AND i.reviewer_function_id IS NOT NULL AND i.reviewer_function_id<>i.assigned_function_id
  AND i.source_evidence->>'original_work_id'=p_original_work_id
  AND i.source_evidence->>'source_ref'=p_source_ref AND i.source_evidence->>'continuity_head_sha256'=p_head
  AND i.source_evidence->>'worker_run_id'=run.run_id::text
  AND i.source_evidence->>'verified_suspension_receipt_sha256'=ev.source_receipt_sha256
  AND i.source_evidence->>'previous_attempt_budget_preserved'='true'
  AND i.source_evidence->>'replay_authorized'='false' AND i.source_evidence->>'new_attempt_authorized'='false'
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  AND i.investigation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_object('owner_id',i.owner_id,'incident_id',i.incident_id,
    'evidence_sha256',i.evidence_sha256,'model_response_id',i.model_response_id,
    'assigned_employee',i.assigned_employee,'reviewer',i.independent_reviewer,
    'diagnosis',i.diagnosis,'proposed_upgrade',i.proposed_upgrade,
    'required_independent_test',i.independent_test_requirement,'limitations',i.limitations,
    'new_original_jobs_created',0,'installation_authorized',false)::text,'UTF8')),'hex')
  AND ev.source_receipt_sha256=(sus.value->>'receipt_sha256')
 ORDER BY q.reconciliation_checked_at DESC NULLS LAST,i.investigated_at DESC LIMIT 1
), current_guard AS MATERIALIZED (
 SELECT public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id) AS value WHERE NOT EXISTS(SELECT 1 FROM legacy)
 AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
  WHERE i.owner_id=p_owner_id AND i.shift_id=p_shift_id
   AND i.source_evidence->>'original_work_id'=p_original_work_id
   AND i.source_evidence->>'source_ref'=p_source_ref AND i.source_evidence->>'continuity_head_sha256'=p_head
   AND i.source_evidence->>'continuity_revision'=p_revision::text
   AND i.source_evidence->>'blocker_code'='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED'
   AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF')
), current_invocation AS (
 SELECT pg_catalog.jsonb_build_object('incident_id',i.incident_id,
  'investigation_receipt_sha256',i.investigation_receipt_sha256,'investigation_worker_run_id',run.run_id,
  'investigation_event_id',ev.event_id,'suspension_receipt_sha256',tr.receipt_sha256,
  'frozen_source_head_sha',q.reconciliation_snapshot->>'source_head_sha',
  'unresolved_proof_gates',q.reconciliation_snapshot->'unsatisfied_gates',
  'evidence_kind','RETURNED_UNRESOLVED_INVOCATION','qualifier_receipt_sha256',ev.source_receipt_sha256,
  'invocation_observation_sha256',sp.value->>'observation_sha256') AS value
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.event_id::text=i.source_evidence->>'event_id'
  AND ev.owner_id=i.owner_id AND ev.shift_id=i.shift_id AND ev.original_work_id=p_original_work_id
  AND ev.source_ref=p_source_ref AND ev.continuity_head_sha256=p_head AND ev.continuity_revision=p_revision
  AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND ev.state IN ('SHADOW_PENDING','SHADOW_STALE') AND ev.observed_at IS NULL
  AND ev.governed_wake_request_id IS NOT NULL
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=ev.governed_wake_worker_run_id
  AND run.status='COMPLETED' AND run.finished_at>=i.investigated_at
  AND run.started_at<=i.investigated_at AND run.worker_stage='WORKER_RESPONSE_PUBLICATION'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.release_claim_id=ev.release_continuation_claim_id AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=wake.release_claim_id
  AND a.owner_id=i.owner_id AND a.shift_id=i.shift_id AND a.state='CLAIMED_ONCE'
  AND a.release_sha=wake.running_release_sha AND a.release_ref=wake.running_release_ref
  AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_at<=run.started_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'original_work_id'=p_original_work_id AND a.runtime_scope->>'source_ref'=p_source_ref
  AND a.runtime_scope->>'continuity_head_sha256'=p_head AND a.runtime_scope->>'continuity_revision'=p_revision::text
  AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.source_receipt_sha256
  AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
  AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
  AND a.runtime_scope->>'production_changed'='false'
 JOIN reality_internal.owner_continuity_qualification_routes_v1 q ON q.owner_id=i.owner_id AND q.source_ref=p_source_ref
  AND q.reconciliation_receipt_sha256=ev.source_receipt_sha256
  AND q.reconciliation_snapshot->>'shift_id'=p_shift_id::text
  AND q.reconciliation_snapshot->>'original_candidate_work_id'=p_original_work_id
  AND q.reconciliation_snapshot->>'source_proof_bound'='true'
  AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
  AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
  AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_head_sha'=q.reconciliation_snapshot->>'source_head_sha'
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'parent_original_work_id'=p_original_work_id
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_ref'=p_source_ref
  AND q.reconciliation_snapshot->'accepted_review_scope'->>'execution_authorized'='false'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'remaining_attempts'='0'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'replay_permitted'='false'
  AND q.reconciliation_snapshot->'recovery_terminal_history'->>'new_attempt_authorized'='false'
  AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
 CROSS JOIN current_guard g
 CROSS JOIN LATERAL pg_catalog.jsonb_array_elements(coalesce(g.value->'obligations','[]'::jsonb)) ob(value)
 CROSS JOIN LATERAL (SELECT ob.value->'execution_spine_readback' AS value) sp
 JOIN public.universe_events u ON u.continuity_root_id::text=g.value->>'continuity_root_id'
  AND 'sha256:'||u.lineage_hash=p_head AND u.entity_type='reality_final_loop_terminal_technical_observation_v1'
  AND u.epistemic_status='OBSERVED' AND u.parent_event_id::text=sp.value->>'canonical_return_event_id'
  AND u.payload->>'prior_head_sha256'=sp.value->>'canonical_return_head_sha256'
  AND u.payload->>'prior_revision'=(p_revision-1)::text
  AND u.payload->>'owner_id'=p_owner_id::text AND u.payload->>'shift_id'=p_shift_id::text
  AND u.payload->>'original_work_id'=p_original_work_id AND u.payload->>'source_ref'=p_source_ref
  AND u.payload->>'technical_evidence_only'='true' AND u.payload->>'original_job_completed'='false'
  AND u.payload->>'provider_outcome_verified'='false' AND u.payload->>'execution_authorized'='false'
  AND u.payload->>'replay_authorized'='false' AND u.payload->>'new_attempt_authorized'='false'
  AND u.payload->>'production_changed'='false' AND u.payload->>'previous_attempt_budget_preserved'='true'
  AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
 JOIN reality_internal.shift_continuity_independent_reviews_v1 prior ON prior.receipt_sha256=u.payload->>'review_receipt_sha256'
  AND prior.owner_id=p_owner_id AND prior.shift_id=p_shift_id AND prior.original_work_id=p_original_work_id
  AND prior.source_ref=p_source_ref AND prior.continuity_head_sha256=sp.value->>'canonical_return_head_sha256'
  AND prior.status='SOURCE_MATCHED_NEEDS_FROZEN_TEST' AND prior.source_head_sha=prior.frozen_source_head_sha
  AND prior.frozen_source_head_sha=q.reconciliation_snapshot->>'source_head_sha'
  AND prior.investigation_receipt_sha256=u.payload->>'investigation_receipt_sha256'
  AND prior.independent_verdict->>'original_job_completed'='false'
  AND prior.independent_verdict->>'replay_authorized'='false'
  AND prior.receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prior.independent_verdict::text,'UTF8')),'hex')
 JOIN reality_internal.final_loop_transition_receipts_v1 tr ON tr.receipt_sha256=prior.independent_verdict->>'suspension_receipt_sha256'
  AND tr.owner_id=p_owner_id AND tr.shift_id=p_shift_id AND tr.original_work_id=p_original_work_id AND tr.source_ref=p_source_ref
  AND tr.continuity_root_id=u.continuity_root_id AND tr.expected_revision=p_revision-2
  AND tr.decision='SUSPEND' AND tr.reason_code='PROVIDER_EFFECT_UNCERTAIN'
 WHERE i.owner_id=p_owner_id AND i.shift_id=p_shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF' AND i.qualified_job_id IS NULL
  AND i.reviewer_function_id IS NOT NULL AND i.reviewer_function_id<>i.assigned_function_id
  AND i.source_evidence->>'blocker_code'='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED'
  AND i.source_evidence->>'original_work_id'=p_original_work_id AND i.source_evidence->>'source_ref'=p_source_ref
  AND i.source_evidence->>'continuity_head_sha256'=p_head AND i.source_evidence->>'continuity_revision'=p_revision::text
  AND i.source_evidence->>'continuity_root_id'=g.value->>'continuity_root_id'
  AND i.source_evidence->>'worker_run_id'=run.run_id::text AND i.source_evidence->>'release_sha'=wake.running_release_sha
  AND i.source_evidence->>'release_receipt_sha256'=wake.release_receipt_sha256
  AND i.source_evidence->>'investigation_only'='true' AND i.source_evidence->>'provider_outcome_verified'='false'
  AND i.source_evidence->>'original_job_completed'='false' AND i.source_evidence->>'installation_authorized'='false'
  AND i.source_evidence->>'production_changed'='false' AND i.source_evidence->>'previous_attempt_budget_preserved'='true'
  AND i.source_evidence->>'replay_authorized'='false' AND i.source_evidence->>'new_attempt_authorized'='false'
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  AND i.investigation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_object('owner_id',i.owner_id,'incident_id',i.incident_id,
    'evidence_sha256',i.evidence_sha256,'model_response_id',i.model_response_id,
    'assigned_employee',i.assigned_employee,'reviewer',i.independent_reviewer,
    'diagnosis',i.diagnosis,'proposed_upgrade',i.proposed_upgrade,
    'required_independent_test',i.independent_test_requirement,'limitations',i.limitations,
    'new_original_jobs_created',0,'installation_authorized',false)::text,'UTF8')),'hex')
  AND g.value->>'status'='FINAL_LOOP_SHARED_CONTINUITY_CHECKED' AND g.value->>'owner_id'=p_owner_id::text
  AND g.value->>'shift_id'=p_shift_id::text AND g.value->>'continuity_head_sha256'=p_head AND g.value->>'revision'=p_revision::text
  AND g.value->>'execution_authorized'='false'
  AND ob.value->>'original_work_id'=p_original_work_id AND ob.value->>'source_ref'=p_source_ref
  AND ob.value->>'continuity_identity_verified'='true' AND ob.value->>'qualifier_digest_verified'='true'
  AND ob.value->>'qualifier_receipt_sha256'=q.reconciliation_receipt_sha256
  AND ob.value->>'next_qualified_action'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND ob.value->>'independent_original_outcome_verified'='false'
  AND sp.value->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
  AND sp.value->>'canonical_return_committed'='true' AND sp.value->>'execution_authorized'='false'
  AND sp.value->>'replay_authorized'='false' AND sp.value->>'original_job_completed'='false'
  AND sp.value->>'observation_sha256'=i.source_evidence->>'invocation_observation_sha256'
  AND sp.value->>'canonical_return_event_id'=i.source_evidence->>'canonical_return_event_id'
  AND sp.value->>'canonical_return_head_sha256'=i.source_evidence->>'canonical_return_head_sha256'
  AND sp.value->'observations'=i.source_evidence->'invocation_observations'
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(sp.value->'observations','[]'::jsonb)) x(value)
   WHERE x.value->>'model_artifact_recorded'='false' AND x.value->>'provider_outcome_verified'='false'
    AND x.value->>'replay_authorized'='false' AND x.value->>'worker_completed'='true')
 ORDER BY i.investigated_at DESC LIMIT 1

)
 , qualifier_diagnostic AS MATERIALIZED (
 SELECT pg_catalog.jsonb_build_object(
  'evidence_kind','QUALIFIER_ARCHITECTURE_DIAGNOSTIC',
  'incident_id',i.incident_id,'investigation_receipt_sha256',i.investigation_receipt_sha256,
  'investigation_worker_run_id',run.run_id,'investigation_event_id',ev.event_id,
  'review_predecessor_receipt_sha256',ev.source_receipt_sha256,
  'qualifier_receipt_sha256',ev.previous_receipt_sha256,
  'frozen_source_head_sha',i.source_evidence->>'source_head_sha',
  'unresolved_proof_gates',i.source_evidence->'unresolved_proof_gates',
  'root_cause_verified',false,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false) AS value
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.owner_id=i.owner_id AND ev.shift_id=i.shift_id
  AND ev.original_work_id=p_original_work_id AND ev.source_ref=p_source_ref
  AND ev.continuity_head_sha256=p_head AND ev.continuity_revision=p_revision
  AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
  AND ev.signal_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
  AND ev.source_receipt_sha256=i.evidence_sha256
  AND ev.previous_receipt_sha256=i.source_evidence->>'qualifier_receipt_sha256'
  AND ev.state='SHADOW_OBSERVED' AND ev.observed_at>=i.investigated_at
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=ev.governed_wake_worker_run_id
  AND run.started_at<=i.investigated_at
  AND (
   (run.status='COMPLETED' AND run.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION'
    AND run.finished_at>=ev.observed_at)
   OR
   -- The observed, digest-checked investigation is evidence for review only.
   -- A durable interruption of an already-observed investigation is not a
   -- failed investigation. Preserve FAILED and unknown provider outcome.
   (run.status='FAILED' AND run.worker_stage='SHIFT_DB_BOUNDARY' AND run.finished_at>=ev.observed_at
    AND EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 sw
     WHERE sw.worker_run_id=run.run_id AND sw.owner_id=i.owner_id AND sw.shift_id=i.shift_id
      AND sw.release_claim_id=ev.release_continuation_claim_id
      AND run.interrupted_evidence_failure_v1 @> pg_catalog.jsonb_build_object(
       'schema','reality-signed-worker-interruption-v1','reason','LEASE_EXPIRED_UNSETTLED',
       'run_id',run.run_id,'owner_id',i.owner_id,'shift_id',i.shift_id,'original_work_id',ev.original_work_id,
       'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision::text,'lease_claim_id',sw.worker_lease_id,
       'release_claim_id',sw.release_claim_id,'release_sha',sw.running_release_sha,
       'release_receipt_sha256',sw.release_receipt_sha256,'event_id',ev.event_id,'event_state','SHADOW_OBSERVED',
       'signal_kind','QUALIFIER_DIAGNOSTIC_DEMAND','event_causality_sha256',ev.event_causality_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'worker_terminal_acknowledgement_observed',false,'worker_outcome','OUTCOME_UNKNOWN',
       'provider_outcome_verified',false,'replay_authorized',false,'execution_authorized',false,
       'installation_authorized',false,'original_job_completed',false,'production_changed',false)
      AND (run.interrupted_evidence_failure_v1->>'lease_expires_at')::timestamptz>=ev.observed_at
      AND (run.interrupted_evidence_failure_v1->>'lease_expires_at')::timestamptz<=run.finished_at
      AND run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(
       pg_catalog.sha256(pg_catalog.convert_to((run.interrupted_evidence_failure_v1-'receipt_sha256')::text,'UTF8')),'hex')
      AND NOT EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1 reserved
       WHERE reserved.reserved_worker_run_id=run.run_id AND reserved.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY')))
   OR
   -- A released worker cannot invalidate the same receipt merely by missing its terminal acknowledgment.
   (run.status='STARTED' AND run.finished_at IS NULL AND run.worker_stage='SHIFT_DB_BOUNDARY'
    AND (
     (EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
      JOIN reality_internal.governed_signed_worker_release_wakes_v1 sw ON sw.worker_lease_id=l.claim_id
       AND sw.worker_run_id=run.run_id AND sw.release_claim_id=ev.release_continuation_claim_id
      WHERE l.worker_key='preview-governed-employee-shift-worker'
       AND l.released_at>=ev.observed_at AND l.lease_expires_at<=pg_catalog.statement_timestamp()
       AND l.released_at<=pg_catalog.statement_timestamp())
      AND NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 newer
       WHERE newer.started_at>run.started_at))
     OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 old
      CROSS JOIN LATERAL (SELECT old.predispatch_delivery_recovery_receipt AS proof) p
      JOIN reality_internal.governed_signed_worker_release_wakes_v1 sw ON sw.worker_run_id=run.run_id
       AND sw.release_claim_id=ev.release_continuation_claim_id
      WHERE old.event_id::text=i.source_evidence->'interrupted_operation_receipt'->>'event_id'
       AND old.owner_id=i.owner_id AND old.shift_id=i.shift_id AND old.original_work_id=ev.original_work_id
       AND old.source_ref=ev.source_ref AND old.continuity_head_sha256=ev.continuity_head_sha256
       AND old.continuity_revision=ev.continuity_revision AND old.state='SHADOW_STALE'
       AND p.proof @> pg_catalog.jsonb_build_object('schema','reality-interrupted-test-to-review-handoff-v1',
        'prior_event_id',old.event_id,'incident_id',i.incident_id,'investigation_event_id',ev.event_id,
        'investigation_worker_run_id',run.run_id,'investigation_receipt_sha256',i.investigation_receipt_sha256,
        'investigation_lease_id',sw.worker_lease_id,'release_claim_id',sw.release_claim_id,
        'interruption_receipt_sha256',i.source_evidence->'interrupted_operation_receipt'->>'receipt_sha256',
        'replay_authorized',false,'execution_authorized',false,'provider_outcome_verified',false,
        'original_job_completed',false,'production_changed',false)
       AND (p.proof->>'lease_released_at')::timestamptz>=ev.observed_at
       AND (p.proof->>'lease_expires_at')::timestamptz<=(p.proof->>'recorded_at')::timestamptz
       AND (p.proof->>'lease_released_at')::timestamptz<=(p.proof->>'recorded_at')::timestamptz
       AND p.proof->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((p.proof-'receipt_sha256')::text,'UTF8')),'hex'))
    ))
  )
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.owner_id=i.owner_id AND wake.shift_id=i.shift_id AND wake.release_claim_id=ev.release_continuation_claim_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT' AND wake.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND 'REQUALIFY_EXISTING_CONTINUITY_SOURCE'=ANY(wake.registered_capabilities)
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=wake.release_claim_id
  AND a.owner_id=i.owner_id AND a.shift_id=i.shift_id AND a.release_sha=wake.running_release_sha
  AND a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_at<=run.started_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'diagnostic_only'='true' AND a.runtime_scope->>'diagnostic_incident_id'=i.incident_id::text
  AND a.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
  AND a.runtime_scope->>'original_work_id'=ev.original_work_id AND a.runtime_scope->>'source_ref'=ev.source_ref
  AND a.runtime_scope->>'continuity_head_sha256'=p_head AND a.runtime_scope->>'continuity_revision'=p_revision::text
  AND a.runtime_scope->>'production_changed'='false' AND a.runtime_scope->>'child_execution_enabled'='false'
  AND a.runtime_scope->>'parent_delivery_enabled'='false'
 WHERE i.owner_id=p_owner_id AND i.shift_id=p_shift_id AND i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF' AND i.qualified_job_id IS NULL
  AND i.investigation_attempts>0 AND i.reviewer_function_id IS NOT NULL AND i.reviewer_function_id<>i.assigned_function_id
  AND i.source_evidence @> '{"schema":"reality-qualifier-architecture-blocker-v1","diagnostic_scope":"EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY","investigation_only":true,"root_cause_verified":false,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
  AND i.source_evidence->>'owner_id'=p_owner_id::text AND i.source_evidence->>'shift_id'=p_shift_id::text
  AND i.source_evidence->>'original_work_id'=p_original_work_id AND i.source_evidence->>'source_ref'=p_source_ref
  AND i.source_evidence->>'continuity_head_sha256'=p_head AND i.source_evidence->>'continuity_revision'=p_revision::text
  AND i.source_evidence->>'source_head_sha'~'^[a-f0-9]{40}$'
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  AND i.investigation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_object('owner_id',i.owner_id,'incident_id',i.incident_id,
    'evidence_sha256',i.evidence_sha256,'model_response_id',i.model_response_id,'assigned_employee',i.assigned_employee,
    'reviewer',i.independent_reviewer,'diagnosis',i.diagnosis,'proposed_upgrade',i.proposed_upgrade,
    'required_independent_test',i.independent_test_requirement,'limitations',i.limitations,
    'new_original_jobs_created',0,'installation_authorized',false)::text,'UTF8')),'hex')
  AND EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
   WHERE d.owner_id=i.owner_id AND d.shift_id=i.shift_id AND d.evidence_key=i.evidence_key
    AND d.source_evidence->>'original_work_id'=p_original_work_id AND d.source_evidence->>'source_ref'=p_source_ref
    AND d.source_evidence->>'source_head_sha'=i.source_evidence->>'source_head_sha'
    AND d.source_evidence->>'continuity_head_sha256'=p_head AND d.source_evidence->>'continuity_revision'=p_revision::text)
 ORDER BY i.investigated_at DESC LIMIT 1
 )
 SELECT value FROM legacy UNION ALL SELECT value FROM current_invocation UNION ALL SELECT value FROM qualifier_diagnostic LIMIT 1;
$function$;
CREATE OR REPLACE FUNCTION reality_internal.stage_final_loop_independent_investigation_review_v1(p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE successor jsonb; a record; evidence jsonb; sub record; fresh_id uuid; causal text; current_invocation boolean;
 prior record; handoff jsonb; stamp timestamptz;
BEGIN
 -- Diagnostic maintenance reviews reuse the existing independent-review event
 -- and worker, but must never consume business-review authority.
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.runtime_scope->>'diagnostic_only'='true'
  AND r.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.runtime_scope->>'child_execution_enabled'='false' AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF FOUND THEN
  IF reality_internal.read_qualifier_diagnostic_release_v1(a.claim_id) IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
  IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
   OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
   OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
   THEN RETURN NULL;END IF;
  SELECT c.* INTO sub FROM reality_internal.final_loop_resume_conditions_v1 c
   WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.original_work_id=a.runtime_scope->>'original_work_id' AND c.source_ref=a.runtime_scope->>'source_ref'
    AND c.condition_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
    AND c.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
    AND c.continuity_revision::text=a.runtime_scope->>'continuity_revision' AND c.state='SUSPENDED'
    AND c.subscribed_receipt_sha256=evidence->>'qualifier_receipt_sha256'
   FOR UPDATE;
  IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r
    WHERE r.incident_id=(evidence->>'incident_id')::uuid) THEN RETURN NULL;END IF;
  SELECT e.event_id INTO fresh_id FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
    AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND e.source_receipt_sha256=evidence->>'investigation_receipt_sha256'
    AND e.release_continuation_claim_id=a.claim_id AND e.state='SHADOW_PENDING'
    AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL;
  IF FOUND THEN RETURN fresh_id;END IF;
  -- Reconcile a consumed, interrupted read-only test delivery to a distinct
  -- investigation review. Never assert provider nonexecution or replay the test.
  -- The signed interruption, observed investigation, old review and unused
  -- build budget must agree before the historical event is fenced.
  IF current_user='postgres' AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
      AND e.state='SHADOW_PENDING') THEN
   stamp:=pg_catalog.clock_timestamp();
   SELECT old.event_id AS event_id, old.event_causality_sha256, old.governed_wake_worker_run_id AS old_run_id,
    old.governed_wake_request_id AS old_request_id, old.release_continuation_claim_id AS old_claim_id,
    r.interrupted_evidence_failure_v1 AS interruption, prior_review.previous_receipt_sha256 AS old_review_predecessor,
    l.claim_id AS lease_id,l.released_at,l.lease_expires_at,
    investigation_run.interrupted_evidence_failure_v1->>'receipt_sha256' AS investigation_ack_loss_receipt
   INTO prior
   FROM reality_internal.owner_shift_continuity_incidents_v1 i
   JOIN reality_internal.final_loop_resume_events_v1 old
    ON old.event_id::text=i.source_evidence->'interrupted_operation_receipt'->>'event_id'
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=old.governed_wake_worker_run_id
    AND r.status='FAILED' AND r.finished_at IS NOT NULL
    AND r.interrupted_evidence_failure_v1=i.source_evidence->'interrupted_operation_receipt'
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 old_wake ON old_wake.worker_run_id=r.run_id
    AND old_wake.owner_id=old.owner_id AND old_wake.shift_id=old.shift_id
    AND old_wake.release_claim_id=old.release_continuation_claim_id
    AND old_wake.release_receipt_sha256=r.interrupted_evidence_failure_v1->>'release_receipt_sha256'
   JOIN reality_internal.governed_worker_release_approvals_v1 old_release ON old_release.claim_id=old_wake.release_claim_id
    AND old_release.owner_id=old.owner_id AND old_release.shift_id=old.shift_id
    AND old_release.release_sha=old_wake.running_release_sha AND old_release.state='CLAIMED_ONCE'
    AND old_release.runtime_scope @> '{"diagnostic_only":true,"diagnostic_test_preparation_v1":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
   JOIN reality_internal.shift_continuity_independent_reviews_v1 review ON review.receipt_sha256=old.source_receipt_sha256
    AND review.investigation_receipt_sha256=old.previous_receipt_sha256 AND review.owner_id=old.owner_id
    AND review.shift_id=old.shift_id AND review.original_work_id=old.original_work_id AND review.completed_at IS NOT NULL
   JOIN reality_internal.final_loop_resume_events_v1 prior_review ON prior_review.event_id=review.review_event_id
    AND prior_review.state='SHADOW_OBSERVED' AND prior_review.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND prior_review.source_receipt_sha256=old.previous_receipt_sha256
    AND prior_review.owner_id=old.owner_id AND prior_review.shift_id=old.shift_id
    AND prior_review.original_work_id=old.original_work_id AND prior_review.source_ref=old.source_ref
   JOIN reality_internal.owner_internal_maintenance_jobs_v1 m ON m.incident_id=review.incident_id
    AND m.owner_id=old.owner_id AND m.origin_shift_id=old.shift_id AND m.original_customer_work_id=old.original_work_id
    AND m.phase='BLOCKED_NEEDS_OWNER_AUTHORITY' AND m.recovery_state='READY_FOR_BUILD'
    AND m.frozen_test_build IS NULL AND m.claimed_shift_id IS NULL AND pg_catalog.jsonb_array_length(m.build_attempt_receipts)=0
   JOIN reality_internal.final_loop_resume_events_v1 observed ON observed.event_id::text=evidence->>'investigation_event_id'
    AND observed.state='SHADOW_OBSERVED' AND observed.governed_wake_worker_run_id::text=evidence->>'investigation_worker_run_id'
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 sw ON sw.worker_run_id=observed.governed_wake_worker_run_id
    AND sw.release_claim_id=a.claim_id AND sw.owner_id=a.owner_id AND sw.shift_id=a.shift_id
   JOIN reality_internal.signed_worker_actual_runs_v1 investigation_run ON investigation_run.run_id=sw.worker_run_id
   JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=sw.worker_lease_id
    AND l.worker_key='preview-governed-employee-shift-worker' AND l.lease_expires_at<=stamp
    AND ((l.released_at>=observed.observed_at AND l.released_at<=stamp)
     OR (investigation_run.status='FAILED' AND investigation_run.finished_at>=l.lease_expires_at
      AND l.lease_expires_at>=observed.observed_at
      AND investigation_run.interrupted_evidence_failure_v1 @> pg_catalog.jsonb_build_object(
       'schema','reality-signed-worker-interruption-v1','reason','LEASE_EXPIRED_UNSETTLED',
       'run_id',sw.worker_run_id,'lease_claim_id',l.claim_id,'release_claim_id',sw.release_claim_id,
       'release_receipt_sha256',sw.release_receipt_sha256,'event_id',observed.event_id,'event_state','SHADOW_OBSERVED',
       'event_causality_sha256',observed.event_causality_sha256,'source_receipt_sha256',observed.source_receipt_sha256,
       'previous_receipt_sha256',observed.previous_receipt_sha256,
       'worker_terminal_acknowledgement_observed',false,'provider_outcome_verified',false,
       'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,
       'original_job_completed',false,'production_changed',false)
      AND (investigation_run.interrupted_evidence_failure_v1->>'lease_expires_at')::timestamptz=l.lease_expires_at
      AND investigation_run.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||
       pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
        (investigation_run.interrupted_evidence_failure_v1-'receipt_sha256')::text,'UTF8')),'hex')))
   WHERE i.incident_id::text=evidence->>'incident_id' AND i.owner_id=a.owner_id AND i.shift_id=a.shift_id
    AND i.investigation_receipt_sha256=evidence->>'investigation_receipt_sha256'
    AND i.source_evidence @> '{"blocker_code":"LEASE_EXPIRED_UNSETTLED","investigation_only":true,"worker_outcome":"OUTCOME_UNKNOWN","replay_authorized":false,"execution_authorized":false}'::jsonb
    AND old.owner_id=a.owner_id AND old.shift_id=a.shift_id AND old.original_work_id=sub.original_work_id
    AND old.source_ref=sub.source_ref AND old.continuity_head_sha256=sub.continuity_head_sha256
    AND old.continuity_revision=sub.continuity_revision AND old.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
    AND old.state='SHADOW_PENDING' AND old.observed_at IS NULL AND old.predispatch_delivery_recovery_receipt IS NULL
    AND old.governed_wake_request_id IS NOT NULL AND old.governed_wake_nonce IS NOT NULL
    AND old.release_continuation_claim_id<>a.claim_id
    AND r.interrupted_evidence_failure_v1 @> pg_catalog.jsonb_build_object('event_id',old.event_id,'run_id',r.run_id,
     'release_claim_id',old.release_continuation_claim_id,'network_request_id',old.governed_wake_request_id,
     'event_causality_sha256',old.event_causality_sha256,'source_receipt_sha256',old.source_receipt_sha256,
     'previous_receipt_sha256',old.previous_receipt_sha256,'provider_outcome_verified',false,'replay_authorized',false,
     'new_attempt_authorized',false,'original_job_completed',false,'production_changed',false)
    AND r.interrupted_evidence_failure_v1->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r.interrupted_evidence_failure_v1-'receipt_sha256')::text,'UTF8')),'hex')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 other
     WHERE other.owner_id=old.owner_id AND other.shift_id=old.shift_id AND other.original_work_id=old.original_work_id
      AND other.state='SHADOW_PENDING' AND other.event_id<>old.event_id)
   FOR UPDATE OF old,m,l;
   IF NOT FOUND THEN RETURN NULL;END IF;
   handoff:=pg_catalog.jsonb_build_object('schema','reality-interrupted-test-to-review-handoff-v1',
    'prior_event_id',prior.event_id,'prior_event_causality_sha256',prior.event_causality_sha256,
    'prior_run_id',prior.old_run_id,'prior_request_id',prior.old_request_id,'prior_release_claim_id',prior.old_claim_id,
    'interruption_receipt_sha256',prior.interruption->>'receipt_sha256','incident_id',evidence->>'incident_id',
    'investigation_event_id',evidence->>'investigation_event_id','investigation_worker_run_id',evidence->>'investigation_worker_run_id',
    'investigation_receipt_sha256',evidence->>'investigation_receipt_sha256','investigation_lease_id',prior.lease_id,
    'release_claim_id',a.claim_id,'lease_released_at',prior.released_at,'lease_expires_at',prior.lease_expires_at,'recorded_at',stamp,
    'investigation_acknowledgement_loss_receipt_sha256',prior.investigation_ack_loss_receipt,
    'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'provider_outcome_verified',false,
    'original_job_completed',false,'production_changed',false,'previous_attempt_budget_preserved',true);
   UPDATE reality_internal.final_loop_resume_conditions_v1 c SET subscribed_receipt_sha256=evidence->>'review_predecessor_receipt_sha256'
   WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=sub.original_work_id
    AND c.source_ref=sub.source_ref AND c.continuity_head_sha256=sub.continuity_head_sha256
    AND c.continuity_revision=sub.continuity_revision AND c.condition_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND c.state='SUSPENDED' AND c.subscribed_receipt_sha256=prior.old_review_predecessor;
   IF NOT FOUND THEN RETURN NULL;END IF;
   UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_STALE',
    predispatch_delivery_recovery_receipt=handoff||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(handoff::text,'UTF8')),'hex'))
   WHERE event_id=prior.event_id AND state='SHADOW_PENDING' AND predispatch_delivery_recovery_receipt IS NULL;
   IF NOT FOUND THEN RAISE EXCEPTION 'INTERRUPTED_TEST_REVIEW_HANDOFF_RACE';END IF;
  END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
     AND (e.state='SHADOW_PENDING' OR (e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
      AND e.source_receipt_sha256=evidence->>'investigation_receipt_sha256'))) THEN RETURN NULL;END IF;
  INSERT INTO reality_internal.final_loop_resume_conditions_v1(shift_id,owner_id,original_work_id,source_ref,condition_kind,
   subscribed_receipt_sha256,continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition,state)
  VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
   evidence->>'review_predecessor_receipt_sha256',sub.continuity_head_sha256,sub.continuity_revision,
   'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',evidence->'unresolved_proof_gates','RECOVER','SUSPENDED')
  ON CONFLICT DO NOTHING;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
    WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=sub.original_work_id
     AND c.source_ref=sub.source_ref AND c.condition_kind='VERIFIED_INVESTIGATION_REVIEW'
     AND c.continuity_head_sha256=sub.continuity_head_sha256 AND c.continuity_revision=sub.continuity_revision
     AND c.subscribed_receipt_sha256=evidence->>'review_predecessor_receipt_sha256' AND c.state='SUSPENDED')
    THEN IF handoff IS NOT NULL THEN RAISE EXCEPTION 'INTERRUPTED_TEST_REVIEW_SUBSCRIPTION_UNVERIFIED';END IF;RETURN NULL;END IF;
  causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   a.shift_id::text||'|'||sub.original_work_id||'|'||sub.continuity_head_sha256||'|'||
   sub.continuity_revision::text||'|'||(evidence->>'review_predecessor_receipt_sha256')||'|'||
   (evidence->>'investigation_receipt_sha256'),'UTF8')),'hex');
  INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
   source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
   signal_next_action,release_continuation_claim_id)
  VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
   evidence->>'investigation_receipt_sha256',evidence->>'review_predecessor_receipt_sha256',causal,
   sub.continuity_head_sha256,sub.continuity_revision,'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',a.claim_id)
  ON CONFLICT DO NOTHING RETURNING event_id INTO fresh_id;
  IF handoff IS NOT NULL AND fresh_id IS NULL THEN RAISE EXCEPTION 'INTERRUPTED_TEST_REVIEW_SUCCESSOR_NOT_STAGED';END IF;
  RETURN fresh_id;
 END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
  AND r.runtime_scope->>'exact_runtime_database_contract_verified'='true'
  AND r.runtime_scope->>'child_execution_enabled'='false' AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.owner_id=r.owner_id AND newer.shift_id=r.shift_id AND newer.capability_key=r.capability_key
    AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 successor:=reality_internal.read_final_loop_release_successor_scope_v1(a.claim_id);
 IF successor IS NOT NULL THEN a.runtime_scope:=a.runtime_scope||pg_catalog.jsonb_build_object('continuity_head_sha256',successor->>'continuity_head_sha256','continuity_revision',(successor->>'continuity_revision')::bigint); END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF evidence IS NULL THEN RETURN NULL;END IF;
 current_invocation:=coalesce(evidence->>'evidence_kind'='RETURNED_UNRESOLVED_INVOCATION',false);
 SELECT * INTO sub FROM reality_internal.final_loop_resume_conditions_v1 c
 WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=a.runtime_scope->>'original_work_id'
  AND c.source_ref=a.runtime_scope->>'source_ref' AND c.condition_kind='QUALIFIER_PROOF_CHANGED'
  AND c.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
  AND c.continuity_revision::text=a.runtime_scope->>'continuity_revision'
  AND (c.state='SUSPENDED' OR (current_invocation AND c.state='SHADOW_SIGNALED'
   AND c.last_signaled_receipt_sha256=evidence->>'qualifier_receipt_sha256'))
 FOR UPDATE;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
   AND ((e.state='SHADOW_PENDING' AND NOT coalesce((current_invocation AND e.owner_id=a.owner_id AND e.source_ref=sub.source_ref
    AND e.continuity_head_sha256=sub.continuity_head_sha256 AND e.continuity_revision=sub.continuity_revision
    AND e.signal_kind='QUALIFIER_PROOF_CHANGED' AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND e.source_receipt_sha256=evidence->>'qualifier_receipt_sha256'
    AND e.previous_receipt_sha256=sub.subscribed_receipt_sha256 AND e.governed_wake_request_id IS NOT NULL
    AND e.observed_at IS NULL AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
     JOIN reality_internal.governed_worker_release_approvals_v1 rel ON rel.claim_id=w.release_claim_id
     WHERE r.run_id=e.governed_wake_worker_run_id AND r.status='COMPLETED' AND r.finished_at IS NOT NULL
      AND r.worker_stage='WORKER_RESPONSE_PUBLICATION' AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
      AND w.release_claim_id=e.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND rel.owner_id=e.owner_id AND rel.shift_id=e.shift_id AND rel.state='CLAIMED_ONCE'
      AND rel.release_sha=w.running_release_sha AND rel.release_ref=w.running_release_ref
      AND rel.provider_alias_observed_at>=rel.claimed_at AND rel.provider_alias_observed_at<=r.started_at
      AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
      AND w.release_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
      AND rel.runtime_scope->>'original_work_id'=e.original_work_id
      AND rel.runtime_scope->>'source_ref'=e.source_ref AND rel.runtime_scope->>'child_execution_enabled'='false'
      AND rel.runtime_scope->>'parent_delivery_enabled'='false' AND rel.runtime_scope->>'production_changed'='false')),false)) OR (e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND e.source_receipt_sha256=evidence->>'investigation_receipt_sha256'))) THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1(shift_id,owner_id,original_work_id,source_ref,condition_kind,
  subscribed_receipt_sha256,continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition,state)
 VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
  evidence->>'suspension_receipt_sha256',sub.continuity_head_sha256,sub.continuity_revision,
  'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',evidence->'unresolved_proof_gates','RECOVER','SUSPENDED')
 ON CONFLICT(shift_id,original_work_id,condition_kind) DO UPDATE SET subscribed_receipt_sha256=EXCLUDED.subscribed_receipt_sha256,updated_at=pg_catalog.clock_timestamp()
 WHERE successor IS NOT NULL AND final_loop_resume_conditions_v1.owner_id=EXCLUDED.owner_id
 AND final_loop_resume_conditions_v1.source_ref=EXCLUDED.source_ref
 AND final_loop_resume_conditions_v1.continuity_head_sha256=EXCLUDED.continuity_head_sha256
 AND final_loop_resume_conditions_v1.continuity_revision=EXCLUDED.continuity_revision
 AND final_loop_resume_conditions_v1.state='SUSPENDED'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=EXCLUDED.shift_id
 AND e.original_work_id=EXCLUDED.original_work_id AND e.signal_kind=EXCLUDED.condition_kind
 AND e.continuity_revision=EXCLUDED.continuity_revision);
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
  WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=sub.original_work_id
   AND c.source_ref=sub.source_ref AND c.condition_kind='VERIFIED_INVESTIGATION_REVIEW'
   AND c.continuity_head_sha256=sub.continuity_head_sha256 AND c.continuity_revision=sub.continuity_revision
   AND c.subscribed_receipt_sha256=evidence->>'suspension_receipt_sha256') THEN RETURN NULL;END IF;
 -- Completed, already consumed qualifier deliveries are historical only.
 -- Keep their nonce, worker, claim and receipt intact; do not infer provider success.
 IF current_invocation THEN
  UPDATE reality_internal.final_loop_resume_events_v1 e SET state='SHADOW_STALE'
  WHERE e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id AND e.state='SHADOW_PENDING'
   AND (current_invocation AND e.owner_id=a.owner_id AND e.source_ref=sub.source_ref
    AND e.continuity_head_sha256=sub.continuity_head_sha256 AND e.continuity_revision=sub.continuity_revision
    AND e.signal_kind='QUALIFIER_PROOF_CHANGED' AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND e.source_receipt_sha256=evidence->>'qualifier_receipt_sha256'
    AND e.previous_receipt_sha256=sub.subscribed_receipt_sha256 AND e.governed_wake_request_id IS NOT NULL
    AND e.observed_at IS NULL AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
     JOIN reality_internal.governed_worker_release_approvals_v1 rel ON rel.claim_id=w.release_claim_id
     WHERE r.run_id=e.governed_wake_worker_run_id AND r.status='COMPLETED' AND r.finished_at IS NOT NULL
      AND r.worker_stage='WORKER_RESPONSE_PUBLICATION' AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
      AND w.release_claim_id=e.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND rel.owner_id=e.owner_id AND rel.shift_id=e.shift_id AND rel.state='CLAIMED_ONCE'
      AND rel.release_sha=w.running_release_sha AND rel.release_ref=w.running_release_ref
      AND rel.provider_alias_observed_at>=rel.claimed_at AND rel.provider_alias_observed_at<=r.started_at
      AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
      AND w.release_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
      AND rel.runtime_scope->>'original_work_id'=e.original_work_id
      AND rel.runtime_scope->>'source_ref'=e.source_ref AND rel.runtime_scope->>'child_execution_enabled'='false'
      AND rel.runtime_scope->>'parent_delivery_enabled'='false' AND rel.runtime_scope->>'production_changed'='false'));
 END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  a.shift_id::text||'|'||sub.original_work_id||'|'||sub.continuity_head_sha256||'|'||
  sub.continuity_revision::text||'|'||(evidence->>'suspension_receipt_sha256')||'|'||
  (evidence->>'investigation_receipt_sha256'),'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
  source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
  signal_next_action,release_continuation_claim_id)
 VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
  evidence->>'investigation_receipt_sha256',evidence->>'suspension_receipt_sha256',causal,sub.continuity_head_sha256,
  sub.continuity_revision,'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',a.claim_id)
 ON CONFLICT DO NOTHING RETURNING event_id INTO fresh_id;
 IF current_invocation AND fresh_id IS NULL THEN RAISE EXCEPTION 'CURRENT_INVOCATION_REVIEW_NOT_STAGED';END IF;
 RETURN fresh_id;
END $function$;
CREATE OR REPLACE FUNCTION public.reality_claim_shift_continuity_independent_review_v1(p_shift_id uuid, p_worker_run_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE e record; i record; evidence jsonb; frozen text; v_id uuid;
 p record; s jsonb; scope jsonb; guard jsonb; v_key text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_INDEPENDENT_CONTINUITY_REVIEW_REQUIRED';END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.owner_id=ev.owner_id AND wake.shift_id=ev.shift_id AND wake.release_claim_id=ev.release_continuation_claim_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.shift_id=ev.shift_id AND pulse.owner_id=ev.owner_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
  AND ev.state='SHADOW_PENDING' AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;

 -- A generic review is evidence-only, bound to the existing reserved
 -- business effect and canonical signed event. It cannot claim execution.
 IF e.source_ref LIKE 'connector:%' THEN
  SELECT inc.* INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
  WHERE inc.owner_id=e.owner_id AND inc.shift_id=e.shift_id AND inc.qualified_job_id IS NULL
   AND inc.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
   AND inc.investigation_receipt_sha256=e.source_receipt_sha256
   AND inc.independent_reviewer IS NOT NULL AND inc.reviewer_function_id IS NOT NULL
   AND inc.reviewer_function_id<>inc.assigned_function_id
   AND inc.source_evidence->'provider_review_scope'->>'schema'='reality-canonical-provider-review-scope-v1'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=inc.incident_id)
  FOR UPDATE OF inc;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY','installation_authorized',false,'original_job_completed',false,'production_changed',false); END IF;
  s:=i.source_evidence->'provider_review_scope'; scope:=s->'provider_scope';
  IF scope->>'owner_id' IS DISTINCT FROM e.owner_id::text
   OR scope->>'shift_id' IS DISTINCT FROM e.shift_id::text
   OR scope->>'original_work_id' IS DISTINCT FROM e.original_work_id
   OR e.source_ref IS DISTINCT FROM 'connector:'||(scope->>'provider_id')||':'||(scope->>'effect_id')
   OR coalesce(scope->>'provider_id','')!~'^[a-z][a-z0-9_-]{2,63}$'
   OR coalesce(scope->>'effect_id','')!~'^[a-f0-9-]{36}$'
   OR coalesce(scope->>'attempt_nonce','')!~'^[a-f0-9-]{36}$'
   OR scope->>'reservation_receipt_sha256' IS DISTINCT FROM e.previous_receipt_sha256
   OR s->>'continuity_revision' IS DISTINCT FROM e.continuity_revision::text
   OR s->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
   OR coalesce(s->>'provider_key_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(s->>'release_sha','')!~'^[a-f0-9]{40}$'
   OR s->>'publisher_worker_run_id'=p_worker_run_id::text
   OR s->>'investigation_worker_run_id'=p_worker_run_id::text
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
    JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
    WHERE w.worker_run_id=p_worker_run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     AND w.release_claim_id=e.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
     AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>clock_timestamp() AND r.started_at>=l.claimed_at)
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=p_worker_run_id AND w.running_release_sha=s->>'release_sha')
   THEN RAISE EXCEPTION 'GENERIC_PROVIDER_REVIEW_SCOPE_DRIFT'; END IF;
  -- Reservation scope is frozen by the original effect reservation writer,
  -- never supplied by the model or by this review claim.
  SELECT b.* INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
  WHERE b.owner_id=e.owner_id AND b.shift_id=e.shift_id AND b.original_work_id=e.original_work_id
   AND b.source_ref=e.source_ref AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
   AND b.reserved_worker_run_id::text=s->>'publisher_worker_run_id'
   AND b.payload_sha256=scope->>'payload_sha256' AND b.provider_attempt_scope=scope
   AND b.provider_reservation_binding->>'schema'='reality-canonical-provider-reservation-v1'
   AND b.provider_reservation_binding->>'provider_key_sha256'=s->>'provider_key_sha256'
   AND b.provider_reservation_binding->>'publisher_worker_run_id'=s->>'publisher_worker_run_id'
   AND b.provider_reservation_binding->>'release_sha'=s->>'release_sha'
   AND b.provider_reservation_binding->>'attempt_nonce'=scope->>'attempt_nonce'
   AND b.provider_reservation_binding->>'effect_id'=scope->>'effect_id'
   AND b.provider_reservation_binding->>'payload_sha256'=scope->>'payload_sha256'
   AND scope->>'reservation_receipt_sha256'=
      'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(b.provider_reservation_binding::text,'UTF8')),'hex')
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.reserved_at IS NOT NULL
  FOR UPDATE OF b;
  IF NOT FOUND THEN RAISE EXCEPTION 'FROZEN_ORIGINAL_PROVIDER_RESERVATION_REQUIRED'; END IF;
  SELECT a.provider_review_key_sha256 INTO v_key
  FROM reality_internal.business_original_executor_contracts_v1 a
  WHERE a.registered_execution_adapter=p.registered_execution_adapter AND a.provider_id=scope->>'provider_id'
   AND a.job_class=p.job_class AND a.enabled IS TRUE AND a.supported_effect_types ? p.effect_type
   AND a.evidence_checked_at>clock_timestamp()-interval '30 days'
   AND a.independently_verified_acceptance_sha256~'^sha256:[a-f0-9]{64}$'
   AND a.provider_review_key_sha256=s->>'provider_key_sha256';
  IF NOT FOUND OR v_key IS NULL THEN RAISE EXCEPTION 'QUALIFIED_PROVIDER_KEY_REQUIRED'; END IF;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 w
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 a ON a.worker_run_id=w.run_id
    WHERE w.run_id::text=s->>'publisher_worker_run_id' AND w.status IN('COMPLETED','FAILED') AND w.finished_at IS NOT NULL
     AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.running_release_sha=s->>'release_sha' AND a.operating_lane='NORMAL_SIGNED_SHIFT')
   OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 w
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 a ON a.worker_run_id=w.run_id
    WHERE w.run_id::text=s->>'investigation_worker_run_id' AND w.status='COMPLETED' AND w.finished_at IS NOT NULL
     AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.running_release_sha=s->>'release_sha' AND a.operating_lane='NORMAL_SIGNED_SHIFT')
   THEN RAISE EXCEPTION 'GENERIC_PROVIDER_PRIOR_SIGNED_RUNS_REQUIRED'; END IF;
  guard:=public.reality_read_final_loop_shared_continuity_guard_v1(e.shift_id);
  IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
   OR guard->>'owner_id' IS DISTINCT FROM e.owner_id::text OR guard->>'shift_id' IS DISTINCT FROM e.shift_id::text
   OR guard->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
   OR guard->>'revision' IS DISTINCT FROM e.continuity_revision::text
   OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
   OR (SELECT count(*) FROM jsonb_array_elements(guard->'obligations') o
       WHERE o->>'original_work_id'=e.original_work_id AND o->>'source_ref'=e.source_ref
       AND o->>'continuity_identity_verified'='true' AND o->>'source_proof_verified'='true'
       AND o->>'qualifier_digest_verified'='true' AND o->>'independent_original_outcome_verified'='false')<>1
   THEN RAISE EXCEPTION 'GENERIC_PROVIDER_CONTINUITY_READBACK_REQUIRED'; END IF;
  v_id:=pg_catalog.gen_random_uuid();
  INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(
   incident_id,owner_id,shift_id,qualified_job_id,claim_id,worker_run_id,reviewer,reviewer_function_id,
   source_ref,previously_reviewed_sha256,investigation_receipt_sha256,original_work_id,continuity_head_sha256,
   review_event_id,frozen_source_head_sha,provider_review_scope)
  VALUES(i.incident_id,e.owner_id,e.shift_id,NULL,v_id,p_worker_run_id,i.independent_reviewer,i.reviewer_function_id,
   e.source_ref,NULL,i.investigation_receipt_sha256,e.original_work_id,e.continuity_head_sha256,e.event_id,NULL,s);
  RETURN jsonb_build_object('status','SIGNED_CONTINUITY_PROVIDER_REVIEW_CLAIMED','incident_id',i.incident_id,
   'owner_id',e.owner_id,'shift_id',e.shift_id,'job_id',NULL,'claim_id',v_id,'worker_run_id',p_worker_run_id,
   'event_id',e.event_id,'reviewer',i.independent_reviewer,'reviewer_function_id',i.reviewer_function_id,
   'source_ref',e.source_ref,'original_work_id',e.original_work_id,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'provider_scope',scope,'provider_key_sha256',v_key,
   'publisher_worker_run_id',s->>'publisher_worker_run_id','investigation_receipt_sha256',i.investigation_receipt_sha256,
   'installation_authorized',false,'execution_authorized',false,'replay_authorized',false,'new_attempt_authorized',false,
   'original_job_completed',false,'production_changed',false);
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);
 IF evidence IS NULL OR evidence->>'investigation_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR coalesce(evidence->>'review_predecessor_receipt_sha256',evidence->>'suspension_receipt_sha256') IS DISTINCT FROM e.previous_receipt_sha256
  OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
 SELECT inc.* INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.incident_id=(evidence->>'incident_id')::uuid AND inc.qualified_job_id IS NULL
  AND inc.independent_reviewer IS NOT NULL AND inc.reviewer_function_id IS NOT NULL
  AND inc.reviewer_function_id<>inc.assigned_function_id
  AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=inc.incident_id)
 FOR UPDATE OF inc;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
 frozen:=evidence->>'frozen_source_head_sha';
 IF frozen IS NULL OR frozen!~'^[a-f0-9]{40}$' THEN RAISE EXCEPTION 'DIRECT_ORIGINAL_REVIEW_FROZEN_HEAD_UNVERIFIED';END IF;
 v_id:=pg_catalog.gen_random_uuid();
 INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(
  incident_id,owner_id,shift_id,qualified_job_id,claim_id,worker_run_id,reviewer,reviewer_function_id,
  source_ref,previously_reviewed_sha256,investigation_receipt_sha256,original_work_id,continuity_head_sha256,review_event_id,frozen_source_head_sha)
 VALUES(i.incident_id,e.owner_id,e.shift_id,NULL,v_id,p_worker_run_id,i.independent_reviewer,i.reviewer_function_id,
  e.source_ref,NULL,i.investigation_receipt_sha256,e.original_work_id,e.continuity_head_sha256,e.event_id,frozen);
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_CONTINUITY_ORIGINAL_REVIEW_CLAIMED','incident_id',i.incident_id,
  'owner_id',e.owner_id,'shift_id',e.shift_id,'job_id',NULL,'claim_id',v_id,'worker_run_id',p_worker_run_id,
  'investigation_worker_run_id',evidence->>'investigation_worker_run_id','event_id',e.event_id,
  'reviewer',i.independent_reviewer,'reviewer_function_id',i.reviewer_function_id,'source_ref',e.source_ref,
  'original_work_id',e.original_work_id,'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'frozen_source_head_sha',frozen,'investigation_receipt_sha256',i.investigation_receipt_sha256,
  'installation_authorized',false,'execution_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'production_changed',false);
END $function$;
CREATE OR REPLACE FUNCTION public.reality_record_shift_continuity_independent_review_v1(p_incident_id uuid, p_claim_id uuid, p_worker_run_id uuid, p_source_ref text, p_provider_sha256 text, p_checked_at timestamp with time zone, p_event_id uuid, p_source_head_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE r reality_internal.shift_continuity_independent_reviews_v1%ROWTYPE;
 e record; evidence jsonb; verdict jsonb; v_status text; v_receipt text;
BEGIN
 IF current_user<>'service_role' OR p_provider_sha256 IS NULL OR p_provider_sha256!~'^sha256:[a-f0-9]{64}$'
 OR p_source_head_sha IS NULL OR p_source_head_sha!~'^[a-f0-9]{40}$'
 OR p_checked_at IS NULL OR p_checked_at<pg_catalog.clock_timestamp()-interval '3 minutes'
 OR p_checked_at>pg_catalog.clock_timestamp()+interval '1 minute'
 THEN RAISE EXCEPTION 'CONTINUITY_PROVIDER_PROOF_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE incident_id=p_incident_id AND claim_id=p_claim_id AND worker_run_id=p_worker_run_id
  AND source_ref=p_source_ref AND review_event_id=p_event_id AND qualified_job_id IS NULL
  AND status='REVIEW_CLAIMED' AND claimed_at>pg_catalog.clock_timestamp()-interval '3 minutes' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_LEASE_INVALID';END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=run.run_id
  AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.started_at>=l.claimed_at
 WHERE ev.event_id=p_event_id AND ev.owner_id=r.owner_id AND ev.shift_id=r.shift_id
  AND ev.original_work_id=r.original_work_id AND ev.source_ref=r.source_ref
  AND ev.continuity_head_sha256=r.continuity_head_sha256 AND ev.state='SHADOW_PENDING'
  AND ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.governed_wake_worker_run_id=p_worker_run_id
 FOR UPDATE OF ev,l,run;
 IF NOT FOUND THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_EVENT_UNVERIFIED';END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);
 IF evidence IS NULL OR evidence->>'investigation_receipt_sha256' IS DISTINCT FROM r.investigation_receipt_sha256
  OR evidence->>'investigation_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR coalesce(evidence->>'review_predecessor_receipt_sha256',evidence->>'suspension_receipt_sha256') IS DISTINCT FROM e.previous_receipt_sha256
  OR evidence->>'frozen_source_head_sha' IS DISTINCT FROM r.frozen_source_head_sha
  OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
 THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_SOURCE_DRIFT';END IF;
 v_status:=CASE WHEN p_source_head_sha=r.frozen_source_head_sha THEN 'SOURCE_MATCHED_NEEDS_FROZEN_TEST'
  ELSE 'SOURCE_CHANGED_NEEDS_FROZEN_TEST' END;
 verdict:=pg_catalog.jsonb_build_object('schema','reality-direct-original-independent-investigation-review-v1',
  'incident_id',r.incident_id,'claim_id',r.claim_id,'owner_id',r.owner_id,'shift_id',r.shift_id,
  'original_work_id',r.original_work_id,'source_ref',r.source_ref,'continuity_head_sha256',r.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'review_event_id',p_event_id,'review_worker_run_id',p_worker_run_id,
  'investigation_worker_run_id',evidence->>'investigation_worker_run_id',
  'investigation_receipt_sha256',r.investigation_receipt_sha256,
  'frozen_source_head_sha',r.frozen_source_head_sha,'observed_source_head_sha',p_source_head_sha,
  'provider_proof_sha256',p_provider_sha256,'provider_checked_at',p_checked_at,
  'reviewer_function_id',r.reviewer_function_id,'review_status',v_status,
  'unresolved_proof_gates',evidence->'unresolved_proof_gates',
  'recommendation_disposition','ADVISORY_ONLY_NO_AUTHORITY_OR_REPLAY',
  'next_action',CASE WHEN v_status='SOURCE_MATCHED_NEEDS_FROZEN_TEST'
    THEN 'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
    ELSE 'INDEPENDENTLY_QUALIFY_NEW_SOURCE_EPOCH_NO_REPLAY' END,
  'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'replay_authorized',false,
  'root_cause_verified',false,'repair_executed',false,'original_job_completed',false,
  'installation_authorized',false,'execution_authorized',false,'production_changed',false)
 || CASE WHEN evidence->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC' THEN
   pg_catalog.jsonb_build_object('evidence_kind','QUALIFIER_ARCHITECTURE_DIAGNOSTIC',
    'review_predecessor_receipt_sha256',e.previous_receipt_sha256,
    'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY')
  ELSE pg_catalog.jsonb_build_object('suspension_receipt_sha256',e.previous_receipt_sha256) END;
 v_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(verdict::text,'UTF8')),'hex');
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  WHERE w.worker_run_id=p_worker_run_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_LEASE_INVALID';END IF;
 UPDATE reality_internal.shift_continuity_independent_reviews_v1
 SET status=v_status,current_provider_sha256=p_provider_sha256,provider_checked_at=p_checked_at,
  source_head_sha=p_source_head_sha,receipt_sha256=v_receipt,independent_verdict=verdict,completed_at=pg_catalog.clock_timestamp()
 WHERE incident_id=r.incident_id AND status='REVIEW_CLAIMED';
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_worker_run_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_EVENT_CAS_FAILED';END IF;
 RETURN verdict||pg_catalog.jsonb_build_object('status',v_status,'job_id',NULL,'reviewer',r.reviewer,
  'independent_review_receipt_sha256',v_receipt);
END $function$;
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

CREATE OR REPLACE FUNCTION reality_internal.observe_verified_internal_maintenance_work_v1()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare inserted integer; diagnostic_inserted integer;
begin
 if current_user not in('postgres','service_role')
 then raise exception 'MAINTENANCE_VERIFIED_OBSERVER_SERVICE_REQUIRED';end if;
 -- The observations MUST have been independently reviewed on a different
 -- signed worker. Model diagnosis alone NEVER creates an executable job.
 insert into reality_internal.owner_internal_maintenance_jobs_v1(
  incident_id,owner_id,origin_shift_id,maintenance_kind,
  assignee,independent_reviewer,source_ref,
  independent_review_status,independent_review_receipt_sha256,
  investigation_receipt_sha256,phase)
 select i.incident_id,i.owner_id,i.shift_id,i.kind,
  i.assigned_employee,i.independent_reviewer,
  case when i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
    then b.source_ref else r.source_ref end,
  case when i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
    then b.status else r.status end,
  case when i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
    then b.receipt_sha256 else r.receipt_sha256 end,
  i.investigation_receipt_sha256,
  case when i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
    then 'OPEN_NEEDS_BUSINESS_WORK_ROOT_CAUSE'
    else 'OPEN_NEEDS_FROZEN_SOURCE_REPRODUCTION' end
 from reality_internal.owner_shift_continuity_incidents_v1 i
 join reality_internal.governed_employee_shifts_v1 shift
  on shift.shift_id=i.shift_id and shift.owner_id=i.owner_id
 left join reality_internal.shift_business_qualification_reviews_v1 b
  on b.incident_id=i.incident_id and b.owner_id=i.owner_id
   and b.shift_id=i.shift_id
 left join reality_internal.shift_continuity_independent_reviews_v1 r
  on r.incident_id=i.incident_id and r.owner_id=i.owner_id
   and r.shift_id=i.shift_id
 where i.kind in('EMPLOYEE_QUALIFICATION_HANDOFF_STALLED',
    'QUALIFIED_EVIDENCE_JOB_BLOCKED')
  and i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  and i.investigation_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  and i.assigned_employee is not null
  and i.independent_reviewer is not null
  and i.assigned_function_id<>i.reviewer_function_id
  and i.repair_executed=false and i.installation_authorized=false
  and i.production_changed=false
  and (
   (i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
     and b.status='NO_ORIGINAL_ADMISSION_CONFIRMED'
     and b.completed_at is not null and b.original_claim_count=0
     and b.prior_inquiry_count>=2
     and b.reviewer=i.independent_reviewer
     and b.receipt_sha256~'^sha256:[a-f0-9]{64}$'
     and b.original_job_completed=false and b.repair_executed=false
     and b.installation_authorized=false and b.production_changed=false)
   or
   (i.kind='QUALIFIED_EVIDENCE_JOB_BLOCKED'
     and r.status='SOURCE_CHANGED_NEEDS_FROZEN_TEST'
     and r.completed_at is not null and r.reviewer=i.independent_reviewer
     and r.previously_reviewed_sha256<>r.current_provider_sha256
     and r.receipt_sha256~'^sha256:[a-f0-9]{64}$'
     and r.original_job_completed=false
     and r.installation_authorized=false and r.production_changed=false)
   )
 on conflict(incident_id) do nothing;
 get diagnostics inserted=row_count;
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
 where i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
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
 get diagnostics diagnostic_inserted=row_count;
 return inserted+diagnostic_inserted;
end $function$;
-- Resolve ONLY the independently reviewed, still-open diagnostic's exact
-- original and source. The existing standing grant permits diagnostic
-- preparation/read-only technical checks, not CI publication, code
-- installation, a new attempt on the original, or business admission.
CREATE OR REPLACE FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(
 p_shift_id uuid,p_original_work_id text DEFAULT NULL,p_review_receipt_sha256 text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql SET search_path=''
-- Preserve the explicit join order for this evidence-only scope. Searching
-- alternate join orders was measured to consume the signed RPC budget.
SET join_collapse_limit=1 AS $diagnostic_test_scope$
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
  'grant_receipt_sha256',gr.g->>'grant_receipt_sha256','authority_basis','STANDING_DIAGNOSTIC_MAINTENANCE_GRANT',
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
 CROSS JOIN LATERAL (SELECT w.benchmark_activation_delegation_history->-1 AS g) gr
 WHERE current_user IN ('postgres','service_role') AND r.shift_id=p_shift_id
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
  AND gr.g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
   'owner_id',r.owner_id,'shift_id',r.shift_id,'plan_fingerprint',w.plan_fingerprint,
   'source_ref',r.source_ref,'original_work_id',r.original_work_id,
   'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false)
  AND (gr.g->>'expires_at')::timestamptz>clock_timestamp()
  AND gr.g->>'grant_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((gr.g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  AND gr.g->>'source_scope_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=r.source_ref)
  AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 consent
   WHERE consent.request_id::text=gr.g->>'consent_request_id' AND consent.owner_id=r.owner_id
    AND consent.shift_id=r.shift_id AND consent.proposal_fingerprint=gr.g->>'consent_proposal_fingerprint'
    AND rel.prepared_at>=consent.prepared_at)
 )
 SELECT CASE WHEN count(*)=1 THEN (pg_catalog.jsonb_agg(value)->0) ELSE NULL END FROM eligible;
$diagnostic_test_scope$;
REVOKE ALL ON FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_same_original_postmaintenance_gate_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v record; v_receipt record; v_warrant record;
 v_review record; v_staged record; v_epoch record; v_diagnostic_test_scope jsonb;
BEGIN
 IF current_user<>'service_role' OR p_shift_id IS NULL
 THEN RAISE EXCEPTION 'SAME_ORIGINAL_GATE_SERVICE_REQUIRED'; END IF;
 -- Resolve the exact reviewed diagnostic before the legacy shift-wide
 -- projection. Never select the oldest settled original or inherit its RED.
 v_diagnostic_test_scope:=reality_internal.read_qualified_diagnostic_test_scope_v1(p_shift_id,NULL,NULL);
 IF v_diagnostic_test_scope IS NOT NULL THEN
  RETURN v_diagnostic_test_scope||pg_catalog.jsonb_build_object(
   'status','EXISTING_ORIGINAL_QUALIFIED_DIAGNOSTIC_TEST_PREPARATION',
   'phase','BLOCKED','warrant_mode','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
   'new_job_created',false,'independent_final_receipt_verified',false,
   'case_specific_maintenance_ci_red_attested',false,
   'canonical_owner_business_original_missing',true);
 END IF;
 SELECT s.shift_id,s.owner_id,s.status,
  o.original_work_id,o.source_ref,o.phase,o.attempts,
  o.model_response_id,o.provider_comment_id
 INTO v
 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.riley_pr_review_originals_v1 o
  ON o.shift_id=s.shift_id AND o.owner_id=s.owner_id
 WHERE s.shift_id=p_shift_id ORDER BY o.created_at LIMIT 1;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
   'status','NO_EXISTING_SAME_ORIGINAL_FOR_SHIFT',
   'original_job_completed',false,'independent_final_receipt_verified',false,
   'new_job_created',false,'installation_authorized',false); END IF;
 SELECT w.mode,w.state,w.source_scope INTO v_warrant
 FROM reality_internal.governed_employee_completion_warrants_v1 w
 WHERE w.shift_id=p_shift_id AND w.owner_id=v.owner_id LIMIT 1;
 SELECT f.receipt_id,f.original_work_id,f.outcome,f.final_evidence_sha256
 INTO v_receipt
 FROM reality_internal.governed_original_independent_final_receipts_v1 f
 WHERE f.shift_id=p_shift_id AND f.owner_id=v.owner_id
  AND f.original_work_id=v.original_work_id
  AND f.source_ref=v.source_ref
 ORDER BY f.recorded_at DESC LIMIT 1;
 SELECT x.maintenance_id,x.staging_receipt_sha256
 INTO v_staged
 FROM reality_internal.owner_maintenance_external_regression_evidence_v1 x
 WHERE x.shift_id=p_shift_id AND x.owner_id=v.owner_id
  AND x.source_ref=v.source_ref LIMIT 1;
 SELECT r.maintenance_id,r.final_receipt_sha256,r.evidence_verdict
 INTO v_review
 FROM reality_internal.owner_maintenance_external_regression_signed_reviews_v1 r
 WHERE r.shift_id=p_shift_id AND r.owner_id=v.owner_id
  AND r.source_ref=v.source_ref LIMIT 1;
 SELECT e.epoch_status,e.receipt_sha256,e.maintenance_id
 INTO v_epoch
 FROM reality_internal.signed_maintenance_ci_source_epochs_v1 e
 JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
  ON m.incident_id=e.maintenance_id AND m.owner_id=e.owner_id
  AND m.source_ref=e.source_ref
 WHERE e.shift_id=p_shift_id AND e.owner_id=v.owner_id
  AND e.source_ref=v.source_ref
 ORDER BY e.recorded_at DESC LIMIT 1;
 RETURN pg_catalog.jsonb_build_object(
 'status',CASE
  WHEN v_receipt.outcome='SUCCEEDED' AND
   v_receipt.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
   THEN 'EXISTING_ORIGINAL_HAS_INDEPENDENT_FINAL_RECEIPT'
  WHEN v_warrant.state='ACTIVE' AND EXISTS (
   SELECT 1 FROM pg_catalog.jsonb_array_elements(
    CASE WHEN pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
     THEN v_warrant.source_scope ELSE '[]'::jsonb END
   ) AS scope(entry)
   JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
    ON m.owner_id=v.owner_id AND m.source_ref=v.source_ref
    AND m.incident_id::text=scope.entry->>'maintenance_id'
   WHERE scope.entry->>'source_ref'=v.source_ref
    AND scope.entry->>'origin_shift_id'=m.origin_shift_id::text
    AND scope.entry->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256
    AND m.original_job_completed IS FALSE
    AND m.production_changed IS FALSE
    AND v_warrant.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  ) THEN 'EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE'
  WHEN v_warrant.mode<>'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' OR
   v_warrant.state<>'ACTIVE' OR v_warrant.mode IS NULL
   THEN 'EXISTING_ORIGINAL_NOT_AUTHORIZED_BY_MAINTENANCE_SHIFT'
  WHEN v.phase='BLOCKED'
   THEN 'EXISTING_ORIGINAL_BLOCKED_REQUALIFICATION_REQUIRED'
  ELSE 'EXISTING_ORIGINAL_GOVERNED_EXECUTION_REQUIRES_FRESH_ACCEPTANCE'
 END,
 'shift_id',v.shift_id,'owner_id',v.owner_id,
 'original_work_id',v.original_work_id,'source_ref',v.source_ref,
 'phase',v.phase,'attempts',v.attempts,'warrant_mode',v_warrant.mode,
 'existing_maintenance_id',v_staged.maintenance_id,
 'staged_external_evidence_sha256',v_staged.staging_receipt_sha256,
 'signed_external_review_receipt_sha256',v_review.final_receipt_sha256,
 'canonical_owner_business_original_missing',
 EXISTS (
  SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
  WHERE m.owner_id=v.owner_id AND m.claimed_shift_id=p_shift_id
   AND m.source_ref=v.source_ref
   AND m.maintenance_kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
   AND m.original_customer_work_id IS NULL
   AND m.independent_review_status='NO_ORIGINAL_ADMISSION_CONFIRMED'
   AND NOT EXISTS (
    SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c
    WHERE c.owner_id=m.owner_id AND c.source_ref=m.source_ref
     AND c.shift_id IN(m.origin_shift_id,p_shift_id))
 ),
 'case_specific_maintenance_ci_red_attested',
 coalesce((select count(*)>0
 from reality_internal.owner_maintenance_independent_case_ci_v1 proof
 join reality_internal.owner_internal_maintenance_jobs_v1 m
  on m.incident_id=proof.maintenance_id
  and m.owner_id=proof.owner_id and m.source_ref=proof.source_ref
  and m.independent_frozen_test_receipt_sha256=proof.case_specific_ci_receipt_sha256
 where proof.shift_id=p_shift_id and proof.owner_id=v.owner_id
  and proof.source_ref=v.source_ref),false),
 'scoped_maintenance_case_ci_receipts',
 coalesce((
  select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
   'maintenance_id',proof.maintenance_id,
   'source_ref',proof.source_ref,
   'github_run_id',proof.github_run_id,
   'case_specific_ci_receipt_sha256',proof.case_specific_ci_receipt_sha256,
   'frozen_source_red_verified',true,
   'corrected_code_green_verified',true,
   'repair_installed',false,
   'original_job_completed',false
  ) order by proof.maintenance_id)
  from reality_internal.owner_maintenance_independent_case_ci_v1 proof
  join reality_internal.owner_internal_maintenance_jobs_v1 m
   on m.incident_id=proof.maintenance_id and m.owner_id=proof.owner_id
   and m.source_ref=proof.source_ref and m.claimed_shift_id=p_shift_id
   and m.independent_frozen_test_receipt_sha256=proof.case_specific_ci_receipt_sha256
  where proof.owner_id=v.owner_id and proof.shift_id=p_shift_id
   and v_warrant.state='ACTIVE'
   and exists(select 1 from pg_catalog.jsonb_array_elements(
    case when pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
    then v_warrant.source_scope else '[]'::jsonb end) scope(entry)
    where scope.entry->>'maintenance_id'=proof.maintenance_id::text
     and scope.entry->>'source_ref'=proof.source_ref)
 ),'[]'::jsonb),
 'maintenance_source_epoch_status',v_epoch.epoch_status,
 'maintenance_source_epoch_receipt_sha256',v_epoch.receipt_sha256,
 'next_action',CASE
  WHEN v_epoch.epoch_status='SOURCE_EPOCH_CHANGED_REQUALIFICATION_REQUIRED'
   THEN 'REQUALIFY_CHANGED_MAINTENANCE_SOURCE_BEFORE_CI'
  WHEN v_epoch.epoch_status='SOURCE_EPOCH_ATTESTED_EXECUTABLE_RED_REQUIRED'
   AND EXISTS (
    SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
    JOIN pg_catalog.jsonb_array_elements(
     CASE WHEN pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
      THEN v_warrant.source_scope ELSE '[]'::jsonb END
    ) scope(entry)
     ON scope.entry->>'maintenance_id'=m.incident_id::text
     AND scope.entry->>'source_ref'=m.source_ref
     AND scope.entry->>'origin_shift_id'=m.origin_shift_id::text
     AND scope.entry->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256
    WHERE m.owner_id=v.owner_id AND m.claimed_shift_id=p_shift_id
     AND m.source_ref=v.source_ref
     AND m.maintenance_kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
     AND m.independent_review_status='NO_ORIGINAL_ADMISSION_CONFIRMED'
     AND m.original_customer_work_id IS NULL
     AND m.independent_frozen_test_receipt_sha256 IS NULL
     AND m.original_job_completed=false AND m.production_changed=false
     AND NOT EXISTS (
      SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c
      WHERE c.owner_id=m.owner_id
       AND c.source_ref=m.source_ref
       AND c.shift_id IN(m.origin_shift_id,p_shift_id))
   )
   THEN 'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI'
  WHEN v_epoch.epoch_status='SOURCE_EPOCH_ATTESTED_EXECUTABLE_RED_REQUIRED'
   THEN 'RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED'
  WHEN v_review.final_receipt_sha256 IS NOT NULL THEN
  'CASE_SPECIFIC_CI_RED_AND_EXACT_ORIGINAL_EXECUTION_AUTHORITY_REQUIRED'
  WHEN v_staged.staging_receipt_sha256 IS NOT NULL THEN
  'SIGNED_INDEPENDENT_GITHUB_REVIEW_AND_ORIGINAL_AUTHORITY_REQUIRED'
  ELSE 'ORIGINAL_GOVERNANCE_AND_SOURCE_QUALIFICATION_REQUIRED' END,
 'independent_final_receipt_id',v_receipt.receipt_id,
 'independent_final_receipt_verified',
  coalesce(v_receipt.outcome='SUCCEEDED' AND
   v_receipt.final_evidence_sha256~'^sha256:[a-f0-9]{64}$',false),
 'original_job_completed',coalesce(v_receipt.outcome='SUCCEEDED' AND
   v_receipt.final_evidence_sha256~'^sha256:[a-f0-9]{64}$',false),
 'new_job_created',false,'installation_authorized',false,
 'production_changed',false,'read_only',true);
END $function$;

-- Source-bound diagnostic continuation: a qualified review can request exactly
-- one inert test draft from the existing signed worker. No RED verdict, repair,
-- installation, business execution or external CI dispatch is inferred.
ALTER TABLE reality_internal.final_loop_resume_conditions_v1
 DROP CONSTRAINT IF EXISTS final_loop_resume_conditions_v1_condition_kind_check;
ALTER TABLE reality_internal.final_loop_resume_conditions_v1
 ADD CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
 'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION',
 'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION'));
ALTER TABLE reality_internal.final_loop_resume_events_v1
 DROP CONSTRAINT IF EXISTS final_loop_resume_events_v1_signal_kind_check;
ALTER TABLE reality_internal.final_loop_resume_events_v1
 ADD CONSTRAINT final_loop_resume_events_v1_signal_kind_check CHECK(signal_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
 'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION',
 'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION'));
CREATE UNIQUE INDEX IF NOT EXISTS final_loop_diagnostic_test_preparation_once_v1
 ON reality_internal.final_loop_resume_events_v1(shift_id,original_work_id,source_receipt_sha256)
 WHERE signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION';

CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_test_release_scope_v1(p_release_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $test_release$
DECLARE a record; d jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 rel
 WHERE rel.claim_id=p_release_claim AND rel.state='CLAIMED_ONCE'
  AND rel.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND rel.provider_alias_observed_at>=rel.claimed_at
  AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
  AND rel.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.runtime_scope @> '{"diagnostic_only":true,"diagnostic_test_preparation_v1":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND rel.runtime_scope->>'release_sha'=rel.release_sha AND rel.runtime_scope->>'release_ref'=rel.release_ref
  AND rel.runtime_scope->>'owner_id'=rel.owner_id::text AND rel.runtime_scope->>'shift_id'=rel.shift_id::text
  AND rel.runtime_scope->>'scheduled_alias'=rel.scheduled_alias
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=rel.scheduled_alias AND newer.provider_alias_observed_at>rel.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',a.runtime_scope->>'diagnostic_review_receipt_sha256');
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
  'root_cause_verified',false,'frozen_red_verified',false),false) THEN RETURN NULL;END IF;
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

-- Called only after the existing canonical claim has validated the live
-- worker lease, active warrant, preview binding and release SHA.
CREATE OR REPLACE FUNCTION reality_internal.claim_diagnostic_test_preparation_event_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,p_worker uuid,p_lease uuid,p_plan text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $test_claim$
DECLARE e record; d jsonb; n integer;
BEGIN
 IF current_user<>'service_role' OR NOT EXISTS(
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


-- Exact signed diagnostic test preparation. The receipt is inert draft data,
-- not authority for external CI, execution, installation, or settlement.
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
 AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 actual_run
 WHERE actual_run.run_id=p_worker_run_id AND actual_run.status='STARTED' AND actual_run.finished_at IS NULL
 AND actual_run.started_at>pg_catalog.clock_timestamp()-interval '3 minutes');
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

CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE ledger_stage jsonb; demand record; child_return jsonb;
BEGIN
 -- Preserve reserved provider uncertainty on actual terminal worker records.
 -- No new notification route, no direct HTTP call, no execution grant.
 IF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
  IF OLD.status='STARTED' AND NEW.status IN ('COMPLETED','FAILED') THEN
   -- Retain terminal worker history even if incident projection fails.
   -- The existing lease release retries only this idempotent readback.
   BEGIN
    PERFORM reality_internal.reconcile_terminal_provider_reservation_v1(NEW.run_id);
   EXCEPTION WHEN query_canceled OR OTHERS THEN
    RAISE WARNING 'PROVIDER_RESERVATION_INCIDENT_PENDING_DURABLE_RESERVATION_RETAINED';
   END;
  END IF;
  -- An exact, observed diagnostic investigation has already returned its
  -- evidence. Do not make its terminal acknowledgement depend on another
  -- full graph reconciliation in the same transaction. The existing lease
  -- release still drives the governed continuation, with no new wake source.
  IF OLD.status='STARTED' AND NEW.status='COMPLETED'
   AND NEW.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION'
   AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=NEW.run_id
     AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
     AND a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope @> '{"diagnostic_only":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
    WHERE ev.governed_wake_worker_run_id=NEW.run_id AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
     AND ev.state='SHADOW_OBSERVED' AND ev.observed_at<=NEW.finished_at)
   THEN RETURN NEW;END IF;
  -- Preserve the exact legacy trigger admission conditions.
  IF NOT (OLD.status='STARTED' AND NEW.status='COMPLETED'
   AND NEW.worker_stage IN ('SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION',
    'INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION',
    'SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','LEDGER_RETURN_RESPONSE_PUBLICATION',
    'TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION','DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION','DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION')) THEN RETURN NEW; END IF;
 END IF;
 -- Reuse the existing governed qualifier on receipt of a saved continuation.
 -- This is not a second executor, a direct HTTP wake, or an authority grant.
 IF TG_TABLE_NAME='owner_chat_existing_shift_wakes_v1' THEN
  BEGIN
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'CHAT_CONTINUATION_QUALIFICATION_PENDING_DURABLE_INTENT_RETAINED';
  END;
  RETURN NEW;
 END IF;
 IF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_requested_at=pg_catalog.clock_timestamp() WHERE shift_id=NEW.shift_id;
 ELSIF TG_TABLE_NAME='final_loop_resume_events_v1' THEN
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_requested_at=pg_catalog.clock_timestamp() WHERE event_id=NEW.event_id;
 END IF;
 -- Notification failures must not roll back durable authorization or evidence.
 BEGIN
  IF TG_TABLE_NAME='final_loop_child_approval_packets_v1' THEN
   -- Exact authenticated approval is a proof demand, never a direct model call.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
    AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
  ELSIF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
   IF NEW.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND NEW.runtime_scope->>'diagnostic_only'='true' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;
   IF NEW.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL' THEN
    -- This is not an original-bound continuation. Do not synthesize one.
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;
   -- An exact staged operator witness can be consumed only after the
   -- already-authorized successor release is independently observed.
   -- The existing reconciliation function owns the single notifier call.
   IF reality_internal.try_staged_parent_integration_recovery_v1(NEW.shift_id,NEW.claim_id)
   THEN RETURN NEW;END IF;
   -- A verified release observation is a concrete proof demand. Recompute the
   -- existing source inventory for this shift before either continuation path.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   IF NEW.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' THEN
    ledger_stage:=public.reality_stage_final_loop_ledger_return_v1(NEW.shift_id,NEW.claim_id);
   END IF;
   -- The qualified evidence-return route takes precedence. Never create an
   -- ordinary continuation alongside the distinct evidence-only event.
   IF coalesce(ledger_stage->>'status','') NOT IN
    ('LEDGER_RETURN_EVENT_STAGED','LEDGER_RETURN_CONDITION_ALREADY_STAGED_NO_REPLAY') THEN
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(NEW.request_id);
   END IF;
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  ELSIF TG_TABLE_NAME='final_loop_parent_deliveries_v1' THEN
   -- A new external publication approval is a distinct proof demand.
   IF NEW.status='APPROVED_ONCE' AND OLD.status='AWAITING_EXACT_PUBLICATION_APPROVAL' THEN
    PERFORM reality_internal.stage_final_loop_parent_continuation_v1(a.claim_id)
    FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
   END IF;
  ELSIF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
   -- Every durably completed signed capability returns to the existing
   -- Qualifier under its witnessed owner/shift. No fixed next action, no
   -- replay of the consumed claim, and no new execution authority.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' THEN
    BEGIN
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
     FROM reality_internal.governed_signed_worker_release_wakes_v1 w
     WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$';
    EXCEPTION WHEN OTHERS THEN
     RAISE WARNING 'COMPLETED_CAPABILITY_QUALIFICATION_RETURN_PENDING';
    END;
   END IF;
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND EXISTS(SELECT 1
     FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.parent_continuation_stage IS NOT NULL) THEN
    PERFORM reality_internal.finish_final_loop_parent_continuation_v1(NEW.run_id);
    RETURN NEW;
   END IF;
   -- Restore the previously qualified technical-evidence -> original review return.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
    PERFORM reality_internal.stage_final_loop_verified_review_return_v1(NEW.run_id);
   END IF;
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='LEDGER_RETURN_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
     AND reality_internal.read_final_loop_release_successor_scope_v1(a.claim_id) IS NOT NULL;
   END IF;
   -- Return the actual independent receipt on the same signed completion.
   -- No model call, worker dispatch, new authority or parent settlement.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' THEN
    FOR demand IN SELECT DISTINCT e.shift_id,e.original_work_id,e.continuity_head_sha256,e.continuity_revision
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.final_loop_child_review_work_v1 c ON c.independent_verifier_run_id=NEW.run_id
      AND c.canonical_verify_invocation_run_id=NEW.run_id AND c.shift_id=e.shift_id
      AND c.parent_original_work_id=e.original_work_id AND c.phase='INDEPENDENTLY_VERIFIED'
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     child_return:=public.reality_return_final_loop_invocation_observations_v1(demand.shift_id,
       demand.original_work_id,NEW.run_id,demand.continuity_head_sha256,demand.continuity_revision);
    END LOOP;
   END IF;
   -- A completed signed worker with an unobserved qualifier event is a
   -- proof demand, not permission to rerun that worker or its provider effect.
   -- Recompute for the exact witnessed shift before trying the existing
   -- evidence-only stage. Its verifier independently checks the complete scope.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','WORKER_RESPONSE_PUBLICATION') THEN
    FOR demand IN
     SELECT DISTINCT e.shift_id,a.claim_id
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
      ON w.worker_run_id=NEW.run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     JOIN reality_internal.governed_worker_release_approvals_v1 a
      ON a.claim_id=w.release_claim_id AND a.claim_id=e.release_continuation_claim_id
       AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=w.running_release_sha
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
      AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
      AND e.ledger_return_condition_sha256 IS NULL
      AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND a.state='CLAIMED_ONCE' AND a.provider_alias_observed_at IS NOT NULL
      AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     PERFORM public.reality_stage_final_loop_ledger_return_v1(demand.shift_id,demand.claim_id);
    END LOOP;
   END IF;
   -- A returned preparation or independently verified receipt may
   -- stage exactly one subsequent event; all checks are repeated.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('LEDGER_RETURN_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION') THEN
    PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   END IF;
   -- Only a completed investigation may request a distinct review run.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND (NEW.worker_stage='SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION'
     OR (NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' AND EXISTS(
       SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
        WHERE i.source_evidence->>'worker_run_id'=NEW.run_id::text
         AND i.source_evidence->>'blocker_code'='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED'
         AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'))) THEN
    PERFORM reality_internal.stage_final_loop_independent_investigation_review_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   ELSIF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.stage_final_loop_terminal_technical_evidence_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   END IF;
  ELSIF TG_TABLE_NAME='governed_preview_shift_worker_leases_v1' THEN
   IF NEW.claim_id IS DISTINCT FROM OLD.claim_id THEN
    -- The old lease identity remains observable in OLD during replacement.
    PERFORM reality_internal.reconcile_expired_provider_worker_v1(
     OLD.claim_id,OLD.claimed_at,OLD.lease_expires_at,OLD.released_at);
   END IF;
   IF NEW.released_at IS NOT NULL AND OLD.released_at IS DISTINCT FROM NEW.released_at THEN
    PERFORM reality_internal.reconcile_terminal_provider_reservation_v1(w.worker_run_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_lease_id=NEW.claim_id;
    -- A lease-release event is the existing missed-wake recovery boundary.
    -- Never create a second scheduler or repeat a consumed claim.
    IF reality_internal.try_staged_parent_integration_recovery_v1(NULL,NULL)
    THEN RETURN NEW;END IF;
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL);
   END IF;
  ELSE
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN query_canceled OR OTHERS THEN
  -- A bounded continuation failure must not discard the outer durable
  -- acknowledgment. The existing watchdog reconciles the saved frontier.
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED SQLSTATE=%',SQLSTATE;
 END;
 RETURN NEW;
END $function$;
CREATE OR REPLACE FUNCTION reality_internal.canonical_worker_release_scope_current_v1(p_owner_id uuid, p_shift_id uuid, p_scheduled_alias text, p_scope jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
   ('REQUALIFY_EXISTING_CONTINUITY_SOURCE','PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL')
  OR (p_scope->>'capability_key'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' AND (
   coalesce(p_scope->>'isolated_deployment_id','') !~ '^dpl_[A-Za-z0-9_-]{8,75}$'
   OR p_scope->>'isolated_deployment_id'=p_scope->>'target_deployment_id'
   OR coalesce(p_scope->>'isolated_transport_host','') !~ '^[-a-z0-9]+[.]vercel[.]app$'
   OR coalesce(p_scope->>'independent_transport_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$'))
 THEN RETURN false; END IF;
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
  IF coalesce(p_scope->>'diagnostic_test_preparation_v1'='true',false) IS DISTINCT FROM coalesce(diagnostic->>'diagnostic_test_preparation_v1'='true',false)
   OR p_scope->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM diagnostic->>'diagnostic_review_receipt_sha256' THEN RETURN false;END IF;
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
  AND (p_scope->>'capability_key'<>'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' OR
       o->>'next_qualified_action'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM');
 IF n<>1 THEN RETURN false;END IF;
 END IF;
 END IF; -- diagnostic vs original full handoff
 s:=public.reality_read_governed_worker_release_schedule_v1((p_scope->>'cron_job_id')::bigint);
 RETURN s->>'status'='GOVERNED_RELEASE_CRON_SCHEDULE_READ_ONLY'
  AND s->>'host'=p_scheduled_alias AND s->>'active'='true'
  AND s->>'credential_values_exposed'='false' AND s->>'method'='POST'
  AND s->>'endpoint_path'='/api/reality/governed-employee-shift-worker'
  AND s->>'read_only'='true';
END $function$;
COMMIT;

-- The watchdog can stage delayed triage only on a separately qualified,
-- observed worker release. Test preparation alone is never this capability.
CREATE OR REPLACE FUNCTION reality_internal.stage_saved_signed_builder_triage_wake_v1(
 p_release_claim uuid,p_shift_id uuid,p_incident_id uuid,p_failure_sha256 text)
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $saved_builder_triage_wake$
DECLARE d jsonb; target record; causal text; event_id_found uuid; original_key text;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 d:=reality_internal.read_saved_signed_builder_failure_for_triage_v1(p_shift_id,p_incident_id,p_failure_sha256);
 IF d IS NULL THEN RETURN NULL;END IF;
 original_key:=d->>'original_work_id';
 SELECT a.* INTO target
 FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.claim_id=p_release_claim AND a.shift_id=p_shift_id AND a.owner_id=(d->>'owner_id')::uuid
  AND a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.request_id IS NOT NULL AND a.independent_ci_run_id IS NOT NULL
  AND a.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object(
   'diagnostic_only',true,'builder_failure_triage_v1',true,
   'builder_failure_receipt_sha256',p_failure_sha256,'builder_failure_incident_id',p_incident_id,'original_work_id',original_key,
   'source_ref',d->>'source_ref','continuity_head_sha256',d->>'prior_continuity_head_sha256',
   'continuity_revision',(d->>'prior_continuity_revision')::bigint,
   'runtime_database_project_ref','hvkfreoagbrphwghjajw',
   'production_changed',false,'child_execution_enabled',false,'parent_delivery_enabled',false)
  AND NOT EXISTS (SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_build_object(
  'action','TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY','shift_id',p_shift_id,'original_work_id',original_key,
  'incident_id',p_incident_id,'failure_receipt_sha256',p_failure_sha256)::text,'UTF8')),'hex');
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended(
  'reality:exact-saved-builder-triage:'||causal,0)) THEN RETURN NULL;END IF;
 SELECT e.event_id INTO event_id_found FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.shift_id=p_shift_id AND e.original_work_id=original_key AND e.event_causality_sha256=causal
  AND e.owner_id=target.owner_id AND e.release_continuation_claim_id=p_release_claim AND e.state='SHADOW_PENDING'
  AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL;
 IF FOUND THEN RETURN event_id_found;END IF;
 IF EXISTS (SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.shift_id=p_shift_id AND e.original_work_id=original_key
    AND (e.event_causality_sha256=causal OR e.state='SHADOW_PENDING')) THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
  source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
  signal_next_action,release_continuation_claim_id)
 VALUES(p_shift_id,target.owner_id,original_key,d->>'source_ref','VERIFIED_DIAGNOSTIC_TEST_PREPARATION',
  p_failure_sha256,d->>'authority_receipt_sha256',causal,d->>'prior_continuity_head_sha256',
  (d->>'prior_continuity_revision')::bigint,'TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY',p_release_claim)
 ON CONFLICT DO NOTHING RETURNING event_id INTO event_id_found;
 RETURN event_id_found;
END $saved_builder_triage_wake$;
REVOKE ALL ON FUNCTION reality_internal.stage_saved_signed_builder_triage_wake_v1(uuid,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- No generic incident fallback. An observed triage release must identify one
-- exact incident, receipt, owner and original before the watchdog stages a wake.
CREATE OR REPLACE FUNCTION reality_internal.stage_watchdog_saved_builder_triage_v1()
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $watchdog_saved_builder_triage$
DECLARE exact record; n integer; candidates jsonb;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
   'claim_id',a.claim_id,'shift_id',a.shift_id,'incident_id',i.incident_id,'failure_sha256',i.source_evidence->>'failure_receipt_sha256'))
 INTO n,candidates
 FROM reality_internal.governed_worker_release_approvals_v1 a
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=a.owner_id AND i.shift_id=a.shift_id
  AND i.kind='SIGNED_MAINTENANCE_BUILDER_FAILED' AND i.phase='DETECTED'
  AND i.investigation_attempts=0 AND i.investigation_lease_id IS NULL
  AND i.incident_id::text=a.runtime_scope->>'builder_failure_incident_id'
  AND i.source_evidence->>'failure_receipt_sha256'=a.runtime_scope->>'builder_failure_receipt_sha256'
 WHERE a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
  AND a.state='CLAIMED_ONCE' AND a.claim_id IS NOT NULL
  AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.runtime_scope @> '{"diagnostic_only":true,"builder_failure_triage_v1":true,"runtime_database_project_ref":"hvkfreoagbrphwghjajw"}'::jsonb
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND NOT EXISTS (SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at);
 IF n<>1 THEN RETURN NULL;END IF;
 SELECT * INTO exact FROM pg_catalog.jsonb_to_record(candidates->0)
  AS x(claim_id uuid,shift_id uuid,incident_id uuid,failure_sha256 text);
 RETURN reality_internal.stage_saved_signed_builder_triage_wake_v1(exact.claim_id,exact.shift_id,exact.incident_id,exact.failure_sha256);
END $watchdog_saved_builder_triage$;
REVOKE ALL ON FUNCTION reality_internal.stage_watchdog_saved_builder_triage_v1()
 FROM PUBLIC,anon,authenticated,service_role;

-- Claim only the evidence wake. The durable failure remains untouched, so a
-- worker exit cannot turn this claim into authorization to read or retry.
CREATE OR REPLACE FUNCTION reality_internal.claim_saved_signed_builder_triage_wake_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,p_worker uuid,p_lease uuid,p_plan text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $claim_saved_builder_triage$
DECLARE ev record; d jsonb; causal text; n integer;
BEGIN
 IF current_user<>'service_role' OR p_nonce IS NULL OR NOT EXISTS(
  SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker
  WHERE s.owner_id=p_owner AND s.shift_id=p_shift AND s.plan_fingerprint=p_plan AND s.closed_at IS NULL
   AND s.authorized_at IS NOT NULL AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
   AND r.status='STARTED' AND r.finished_at IS NULL AND r.started_at>=l.claimed_at
   AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes') THEN RETURN NULL;END IF;
 SELECT e.*,i.incident_id AS builder_incident_id INTO ev
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=p_release_sha
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.shift_id=e.shift_id AND i.owner_id=e.owner_id
  AND i.incident_id::text=a.runtime_scope->>'builder_failure_incident_id'
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.shift_id=p_shift
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND e.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY'
  AND e.state='SHADOW_PENDING' AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
  AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
  AND a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.independent_ci_run_id IS NOT NULL AND a.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object(
   'diagnostic_only',true,'builder_failure_triage_v1',true,'builder_failure_receipt_sha256',e.source_receipt_sha256,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'plan_fingerprint',p_plan,'runtime_database_project_ref','hvkfreoagbrphwghjajw',
   'production_changed',false,'child_execution_enabled',false,'parent_delivery_enabled',false)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 FOR UPDATE OF e SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=reality_internal.read_saved_signed_builder_failure_for_triage_v1(p_shift,ev.builder_incident_id,ev.source_receipt_sha256);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object(
  'owner_id',p_owner,'shift_id',p_shift,'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
  'failure_receipt_sha256',ev.source_receipt_sha256,'authority_receipt_sha256',ev.previous_receipt_sha256,
  'prior_continuity_head_sha256',ev.continuity_head_sha256,'prior_continuity_revision',ev.continuity_revision,
  'read_only',true,'source_read_authorized',false,'replay_authorized',false),false)
  OR d->>'failed_worker_run_id'=p_worker::text THEN RETURN NULL;END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_build_object(
  'action','TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY','shift_id',p_shift,'original_work_id',ev.original_work_id,
  'incident_id',ev.builder_incident_id,'failure_receipt_sha256',ev.source_receipt_sha256)::text,'UTF8')),'hex');
 IF ev.event_causality_sha256 IS DISTINCT FROM causal THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker
 WHERE event_id=p_event AND governed_wake_worker_run_id IS NULL;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('event_id',p_event,'triage_worker_run_id',p_worker,'triage_worker_lease_id',p_lease,
  'triage_worker_release_sha',p_release_sha,'triage_release_claim_id',ev.release_continuation_claim_id);
END $claim_saved_builder_triage$;
REVOKE ALL ON FUNCTION reality_internal.claim_saved_signed_builder_triage_wake_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.claim_saved_signed_builder_triage_wake_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text)
 TO service_role;
GRANT EXECUTE ON FUNCTION reality_internal.read_saved_signed_builder_failure_for_triage_v1(uuid,uuid,text)
 TO service_role;
