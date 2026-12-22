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
