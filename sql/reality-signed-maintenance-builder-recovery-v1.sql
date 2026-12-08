-- Existing signed maintenance work and Continuity incident admission.
ALTER TABLE reality_internal.owner_internal_maintenance_jobs_v1
 ADD COLUMN IF NOT EXISTS recovery_state text NOT NULL DEFAULT 'READY_FOR_BUILD',
 ADD COLUMN IF NOT EXISTS build_attempt_receipts jsonb NOT NULL DEFAULT '[]'::jsonb,
 ADD COLUMN IF NOT EXISTS build_reentry_not_before timestamptz,
 ADD COLUMN IF NOT EXISTS build_recovery_decisions jsonb NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE reality_internal.owner_internal_maintenance_jobs_v1
 ADD CONSTRAINT signed_builder_recovery_state_v1 CHECK(recovery_state IN ('READY_FOR_BUILD','CLAIM_ACTIVE','FAILED_PENDING_TRIAGE','REENTRY_AUTHORIZED','CANDIDATE_READY','TERMINAL_BOUNDARY')),
 ADD CONSTRAINT signed_builder_attempt_history_v1 CHECK(jsonb_typeof(build_attempt_receipts)='array' AND jsonb_array_length(build_attempt_receipts)<=3),
 ADD CONSTRAINT signed_builder_decision_history_v1 CHECK(jsonb_typeof(build_recovery_decisions)='array' AND jsonb_array_length(build_recovery_decisions)<=3);
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 DROP CONSTRAINT owner_shift_continuity_incidents_v1_kind_check;
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 ADD CONSTRAINT owner_shift_continuity_incidents_v1_kind_check CHECK(kind IN (
 'ELIGIBLE_WORK_NO_DISPATCH','EMPLOYEE_INQUIRY_CLAIM_STALE','QUALIFIED_EVIDENCE_JOB_BLOCKED','EMPLOYEE_QUALIFICATION_HANDOFF_STALLED',
 'SIGNED_SHIFT_REPEATED_NO_PROGRESS','SIGNED_CHAT_RECOVERY_REVIEW_STALLED','SIGNED_CHAT_RECOVERY_SYNTAX_STALLED',
 'SIGNED_CHAT_RECOVERY_MODEL_REJECTED','SIGNED_GOVERNED_TRANSITION_STALLED','SIGNED_MAINTENANCE_BUILDER_FAILED'));
CREATE OR REPLACE FUNCTION reality_internal.admit_signed_builder_failure_v1()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $fn$
DECLARE b jsonb:=NEW.frozen_test_build;e jsonb;key text;h text;
BEGIN
 IF b IS NULL THEN RETURN NEW;END IF;
 IF b->>'state'='CLAIMED' THEN NEW.recovery_state:='CLAIM_ACTIVE';RETURN NEW;END IF;
 IF b->>'state' NOT IN ('DRAFT','PROVIDER_UNVERIFIED','INSUFFICIENT_EVIDENCE') OR
 coalesce(b->>'receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$' OR
 b->'scope'->>'maintenance_id' IS DISTINCT FROM NEW.incident_id::text OR
 b->'scope'->>'owner_id' IS DISTINCT FROM NEW.owner_id::text OR
 b->'scope'->>'shift_id' IS DISTINCT FROM NEW.claimed_shift_id::text OR
 b->'scope'->>'source_ref' IS DISTINCT FROM NEW.source_ref THEN
 RAISE EXCEPTION 'BUILDER_ATTEMPT_SCOPE_INVALID';END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(NEW.build_attempt_receipts) x WHERE x->>'receipt_sha256'=b->>'receipt_sha256') THEN RETURN NEW;END IF;
 NEW.build_attempt_receipts:=NEW.build_attempt_receipts||pg_catalog.jsonb_build_array(b);
 IF b->>'state'='DRAFT' THEN NEW.recovery_state:='CANDIDATE_READY';RETURN NEW;END IF;
 NEW.recovery_state:='FAILED_PENDING_TRIAGE';
 e:=pg_catalog.jsonb_build_object('schema','reality-signed-maintenance-builder-failure-v1','maintenance_id',NEW.incident_id,
 'attempt_id',b->>'request_id','source_ref',NEW.source_ref,'failure_receipt_sha256',b->>'receipt_sha256',
 'observed_state',b->>'state','error_class',coalesce(b->'candidate'->'provider_diagnostic'->>'error_class','UNKNOWN_PROVIDER_OUTCOME'),
 'failure_reason',b->'candidate'->>'reason','source_release_sha',b->'scope'->>'release_sha','authority_receipt_sha256',b->'scope'->>'authority_receipt_sha256',
 'investigation_only',true,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 key:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(NEW.incident_id::text||':'||coalesce(b->>'request_id','')||':'||(b->>'receipt_sha256'),'UTF8')),'hex');
 h:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(e::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,source_claim_id,error_summary,evidence_sha256,source_evidence)
 VALUES(NEW.owner_id,NEW.claimed_shift_id,'SIGNED_MAINTENANCE_BUILDER_FAILED',key,(b->>'request_id')::uuid,
 'Signed maintenance builder attempt failed; investigate exact provider evidence before governed reentry.',h,e)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
 RETURN NEW;
END $fn$;
DROP TRIGGER IF EXISTS signed_builder_failure_receipt_admission_v1 ON reality_internal.owner_internal_maintenance_jobs_v1;
CREATE TRIGGER signed_builder_failure_receipt_admission_v1 BEFORE UPDATE OF frozen_test_build ON reality_internal.owner_internal_maintenance_jobs_v1 FOR EACH ROW EXECUTE FUNCTION reality_internal.admit_signed_builder_failure_v1();
UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET frozen_test_build=frozen_test_build WHERE frozen_test_build IS NOT NULL AND build_attempt_receipts='[]'::jsonb;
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
CREATE OR REPLACE FUNCTION public.reality_claim_signed_maintenance_frozen_test_draft_v1(
 p_shift_id uuid,p_worker_run_id uuid,p_release_sha text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $fn$
DECLARE m record;v jsonb;lease jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FROZEN_TEST_BUILD_SERVICE_ONLY';END IF;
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
END $fn$;

CREATE OR REPLACE FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(p_shift_id uuid,p_worker_run_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $fn$
DECLARE i record;m record;v jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CONTINUITY_INVESTIGATION_SIGNED_SERVICE_REQUIRED';END IF;
 -- An expired claim is not proof of no provider effect. Preserve it, and
 -- report the unresolved outcome; never automatically reissue the call.
 FOR m IN SELECT * FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE claimed_shift_id=p_shift_id AND recovery_state='CLAIM_ACTIVE' AND original_job_completed=false
 AND (frozen_test_build->>'claimed_at')::timestamptz<pg_catalog.clock_timestamp()-interval '3 minutes'
 FOR UPDATE SKIP LOCKED LOOP
  v:=reality_internal.signed_frozen_test_build_scope_v1(p_shift_id,m.incident_id,p_worker_run_id,m.frozen_test_build->'scope'->>'release_sha');
  IF v IS NULL OR v->>'authority_receipt_sha256' IS DISTINCT FROM m.frozen_test_build->'scope'->>'authority_receipt_sha256' THEN CONTINUE;END IF;
  UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET recovery_state='TERMINAL_BOUNDARY'
   WHERE incident_id=m.incident_id;
 END LOOP;
 FOR m IN SELECT * FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE claimed_shift_id=p_shift_id AND recovery_state='FAILED_PENDING_TRIAGE' AND original_job_completed=false
 ORDER BY (frozen_test_build->>'recorded_at') DESC NULLS LAST,incident_id FOR UPDATE SKIP LOCKED LOOP
  v:=reality_internal.signed_frozen_test_build_scope_v1(p_shift_id,m.incident_id,p_worker_run_id,m.frozen_test_build->'scope'->>'release_sha');
  IF v IS NULL OR v->>'authority_receipt_sha256' IS DISTINCT FROM m.frozen_test_build->'scope'->>'authority_receipt_sha256' THEN CONTINUE;END IF;
  SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE owner_id=m.owner_id AND shift_id=p_shift_id
   AND kind='SIGNED_MAINTENANCE_BUILDER_FAILED' AND phase='DETECTED' AND investigation_attempts=0
   AND source_evidence->>'maintenance_id'=m.incident_id::text AND source_evidence->>'failure_receipt_sha256'=m.frozen_test_build->>'receipt_sha256'
   ORDER BY first_detected_at DESC LIMIT 1 FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE;END IF;
  UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET phase='INVESTIGATION_CLAIMED',investigation_lease_id=pg_catalog.gen_random_uuid(),investigation_claimed_at=pg_catalog.clock_timestamp(),investigation_attempts=1
   WHERE incident_id=i.incident_id RETURNING * INTO i;
  RETURN pg_catalog.jsonb_build_object('status','SIGNED_BUILDER_FAILURE_INVESTIGATION_CLAIMED','owner_id',m.owner_id,
   'shift_id',p_shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,'maintenance_id',m.incident_id,
   'source_evidence',i.source_evidence,'evidence_sha256',i.evidence_sha256,'attempt_count',pg_catalog.jsonb_array_length(m.build_attempt_receipts),
   'investigation_only',true,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
 END LOOP;
 RETURN public.reality_claim_next_shift_continuity_investigation_v1(p_shift_id);
END $fn$;
-- Recovery reads a spent build receipt; it must not re-use the
-- builder's READY/CLAIMED gate or reset the attempt to make that gate pass.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_signed_builder_failure_authority_v1(
 p_shift_id uuid,p_maintenance_id uuid,p_worker_run_id uuid,p_failure_receipt_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $builder_failure_authority$
DECLARE v jsonb;
BEGIN
 IF current_user<>'service_role' OR coalesce(p_failure_receipt_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 SELECT m.frozen_test_build->'scope' INTO v
 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=m.claimed_shift_id AND s.owner_id=m.owner_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.shift_id=s.shift_id AND ev.owner_id=s.owner_id
  AND ev.governed_wake_worker_run_id=p_worker_run_id AND ev.state='SHADOW_PENDING'
  AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND ev.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
  AND ev.source_ref=m.source_ref AND ev.original_work_id=m.original_customer_work_id
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=p_worker_run_id
  AND wake.owner_id=m.owner_id AND wake.shift_id=s.shift_id AND wake.release_claim_id=ev.release_continuation_claim_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
  AND 'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'=ANY(wake.registered_capabilities)
 JOIN reality_internal.governed_worker_release_approvals_v1 rel ON rel.claim_id=wake.release_claim_id
  AND rel.owner_id=wake.owner_id AND rel.shift_id=wake.shift_id AND rel.release_sha=wake.running_release_sha
  AND rel.state='CLAIMED_ONCE' AND rel.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND rel.provider_alias_observed_at>=rel.claimed_at AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
  AND rel.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,'diagnostic_test_preparation_v1',true,
   'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
   'continuity_revision',ev.continuity_revision,'production_changed',false,'child_execution_enabled',false,'parent_delivery_enabled',false)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=wake.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=wake.worker_run_id AND r.status='STARTED'
  AND r.finished_at IS NULL AND r.started_at>=l.claimed_at AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 WHERE m.incident_id=p_maintenance_id AND m.claimed_shift_id=p_shift_id AND m.origin_shift_id=p_shift_id
  AND m.recovery_state='FAILED_PENDING_TRIAGE' AND m.original_job_completed=false AND m.production_changed=false
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND m.frozen_test_build->>'worker_run_id'=p_worker_run_id::text
  AND m.frozen_test_build->>'state' IN ('PROVIDER_UNVERIFIED','INSUFFICIENT_EVIDENCE')
  AND m.frozen_test_build->>'receipt_sha256'=p_failure_receipt_sha256
  AND p_failure_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_build_object(
   'scope',m.frozen_test_build->'scope','request_id',m.frozen_test_build->>'request_id','candidate',m.frozen_test_build->'candidate')::text,'UTF8')),'hex')
  AND m.frozen_test_build->'scope' @> pg_catalog.jsonb_build_object('authority_basis','SIGNED_EXISTING_WARRANT',
   'authority_receipt_sha256',w.benchmark_activation_delegation_history#>>'{-1,grant_receipt_sha256}',
   'maintenance_id',m.incident_id,'shift_id',s.shift_id,'owner_id',s.owner_id,'source_ref',m.source_ref,
   'existing_original_work_id',ev.original_work_id,'release_sha',rel.release_sha,'diagnostic_event_id',ev.event_id)
  AND w.benchmark_activation_delegation_history#>>'{-1,state}'='ACTIVE'
  AND (w.benchmark_activation_delegation_history#>>'{-1,expires_at}')::timestamptz>pg_catalog.clock_timestamp()
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=rel.scheduled_alias AND newer.provider_alias_observed_at>rel.provider_alias_observed_at);
 RETURN v;
END $builder_failure_authority$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_signed_builder_failure_authority_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_signed_builder_failure_authority_v1(uuid,uuid,uuid,text) TO service_role;

-- The worker that just recorded a failed build may claim only the
-- recovery incident bound to that exact attempt, never the next unrelated
-- incident in the owner queue. The original attempt remains immutable.
CREATE OR REPLACE FUNCTION public.reality_claim_exact_signed_builder_failure_v1(
 p_shift_id uuid,p_worker_run_id uuid,p_maintenance_id uuid,p_failure_receipt_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $exact_builder_failure$
DECLARE m record; i record; v jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CONTINUITY_INVESTIGATION_SIGNED_SERVICE_REQUIRED';END IF;
 IF p_shift_id IS NULL OR p_worker_run_id IS NULL OR p_maintenance_id IS NULL
  OR coalesce(p_failure_receipt_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BUILDER_FAILURE_UNVERIFIED','execution_authorized',false);END IF;
 SELECT * INTO m FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE incident_id=p_maintenance_id AND claimed_shift_id=p_shift_id AND recovery_state='FAILED_PENDING_TRIAGE'
  AND original_job_completed=false AND frozen_test_build->>'receipt_sha256'=p_failure_receipt_sha256
  AND frozen_test_build->>'worker_run_id'=p_worker_run_id::text
  AND build_attempt_receipts->-1=frozen_test_build
 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_BUILDER_FAILURE_UNVERIFIED','execution_authorized',false);END IF;
 v:=reality_internal.read_exact_signed_builder_failure_authority_v1(p_shift_id,m.incident_id,p_worker_run_id,p_failure_receipt_sha256);
 IF v IS NULL OR v->>'authority_receipt_sha256' IS DISTINCT FROM m.frozen_test_build->'scope'->>'authority_receipt_sha256'
 THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_BUILDER_FAILURE_UNVERIFIED','execution_authorized',false);END IF;
 SELECT x.* INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 x
 WHERE x.owner_id=m.owner_id AND x.shift_id=p_shift_id AND x.kind='SIGNED_MAINTENANCE_BUILDER_FAILED'
  AND x.phase='DETECTED' AND x.investigation_attempts=0 AND x.investigation_lease_id IS NULL
  AND x.source_evidence @> pg_catalog.jsonb_build_object(
   'schema','reality-signed-maintenance-builder-failure-v1','maintenance_id',m.incident_id,
   'attempt_id',m.frozen_test_build->>'request_id','failure_receipt_sha256',p_failure_receipt_sha256,
   'authority_receipt_sha256',v->>'authority_receipt_sha256','source_ref',m.source_ref,
   'investigation_only',true,'original_job_completed',false,'installation_authorized',false,'production_changed',false)
  AND x.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(x.source_evidence::text,'UTF8')),'hex')
 FOR UPDATE OF x SKIP LOCKED;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_BUILDER_FAILURE_UNVERIFIED','execution_authorized',false);END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET phase='INVESTIGATION_CLAIMED',
  investigation_lease_id=pg_catalog.gen_random_uuid(),investigation_claimed_at=pg_catalog.clock_timestamp(),investigation_attempts=1
 WHERE incident_id=i.incident_id AND phase='DETECTED' AND investigation_attempts=0 RETURNING * INTO i;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_BUILDER_FAILURE_UNVERIFIED','execution_authorized',false);END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_BUILDER_FAILURE_INVESTIGATION_CLAIMED','owner_id',m.owner_id,
  'shift_id',p_shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,'maintenance_id',m.incident_id,
  'source_evidence',i.source_evidence,'evidence_sha256',i.evidence_sha256,'attempt_count',pg_catalog.jsonb_array_length(m.build_attempt_receipts),
  'investigation_only',true,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $exact_builder_failure$;
REVOKE ALL ON FUNCTION public.reality_claim_exact_signed_builder_failure_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_exact_signed_builder_failure_v1(uuid,uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_signed_builder_recovery_decision_v1(p_shift_id uuid,p_worker_run_id uuid,p_incident_id uuid,p_lease_id uuid,p_observation jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $fn$
DECLARE i record;m record;v jsonb;cl text;decision text;strategy text;receipt text;d jsonb;until_at timestamptz;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CONTINUITY_INVESTIGATION_SIGNED_SERVICE_REQUIRED';END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE incident_id=p_incident_id AND shift_id=p_shift_id
 AND kind='SIGNED_MAINTENANCE_BUILDER_FAILED' AND phase='INVESTIGATION_CLAIMED' AND investigation_lease_id=p_lease_id
 AND investigation_claimed_at>pg_catalog.clock_timestamp()-interval '3 minutes';
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BUILDER_RECOVERY_LEASE_UNVERIFIED');END IF;
 SELECT * INTO m FROM reality_internal.owner_internal_maintenance_jobs_v1 WHERE incident_id=(i.source_evidence->>'maintenance_id')::uuid
 AND owner_id=i.owner_id AND claimed_shift_id=p_shift_id AND recovery_state='FAILED_PENDING_TRIAGE'
 AND frozen_test_build->>'receipt_sha256'=i.source_evidence->>'failure_receipt_sha256' FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BUILDER_RECOVERY_SOURCE_CHANGED');END IF;
 v:=reality_internal.signed_frozen_test_build_scope_v1(p_shift_id,m.incident_id,p_worker_run_id,m.frozen_test_build->'scope'->>'release_sha');
 IF v IS NULL THEN v:=reality_internal.read_exact_signed_builder_failure_authority_v1(p_shift_id,m.incident_id,p_worker_run_id,i.source_evidence->>'failure_receipt_sha256');END IF;
 IF v IS NULL OR v->>'authority_receipt_sha256' IS DISTINCT FROM i.source_evidence->>'authority_receipt_sha256' THEN RETURN pg_catalog.jsonb_build_object('status','BUILDER_RECOVERY_AUTHORITY_UNVERIFIED');END IF;
 PERFORM 1 FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE incident_id=p_incident_id AND phase='INVESTIGATION_CLAIMED' AND investigation_lease_id=p_lease_id FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BUILDER_RECOVERY_LEASE_UNVERIFIED');END IF;
 cl:=p_observation->>'error_class';
 IF pg_catalog.jsonb_typeof(p_observation) IS DISTINCT FROM 'object' OR length(p_observation::text)>1500 OR
 coalesce(cl,'') NOT IN ('PROVIDER_READY','AUTH_OR_SECRET_MISSING','QUOTA_EXHAUSTED','RATE_LIMIT','TRANSIENT_INFRA','MODEL_CONFIG_OR_SCHEMA','UNKNOWN_PROVIDER_OUTCOME','SPEC_OR_TEST_FAILURE','SIGNED_SOURCE_BROKER_PROOF_REQUIRED')
 OR coalesce(p_observation->>'model','') !~ '^[A-Za-z0-9._-]{3,80}$'
 OR (cl<>'SIGNED_SOURCE_BROKER_PROOF_REQUIRED' AND coalesce(p_observation->>'probe_kind','')<>'BOUNDED_RESPONSES_SCHEMA_DIAGNOSTIC')
 OR (cl='SIGNED_SOURCE_BROKER_PROOF_REQUIRED' AND (
  p_observation->>'probe_kind' IS DISTINCT FROM 'EXACT_SIGNED_SOURCE_FAILURE_CLASSIFICATION_NO_MODEL'
  OR i.source_evidence->>'failure_reason' IS DISTINCT FROM m.frozen_test_build#>>'{candidate,reason}'
  OR coalesce(i.source_evidence->>'failure_reason','') !~ '^SIGNED_MAINTENANCE_MODEL_SIGNED_SOURCE_BROKER_[A-Z0-9_]{3,90}$'
  OR p_observation->>'failure_receipt_sha256' IS DISTINCT FROM m.frozen_test_build->>'receipt_sha256'
  OR p_observation->>'source_read_verified' IS DISTINCT FROM 'false'))
 OR (cl='PROVIDER_READY' AND (p_observation->>'http_status' IS DISTINCT FROM '200' OR coalesce(p_observation->>'response_id','') !~ '^resp_[A-Za-z0-9_-]{4,160}$'))
 OR (cl='RATE_LIMIT' AND p_observation->>'http_status' IS DISTINCT FROM '429')
 OR (cl='TRANSIENT_INFRA' AND coalesce(p_observation->>'http_status','') NOT IN ('408','500','502','503','504'))
 THEN RAISE EXCEPTION 'BUILDER_RECOVERY_OBSERVATION_INVALID';END IF;
 strategy:=CASE WHEN cl='SIGNED_SOURCE_BROKER_PROOF_REQUIRED' THEN 'REQUIRE_EXACT_SIGNED_SOURCE_READBACK_NO_REPLAY'
  WHEN cl='PROVIDER_READY' THEN 'RETRY_AFTER_FRESH_PROVIDER_PROOF' WHEN cl IN ('RATE_LIMIT','TRANSIENT_INFRA') THEN 'BOUNDED_DELAYED_PROVIDER_RETRY' ELSE 'NO_REPLAY_EVIDENCE_BOUNDARY' END;
 decision:=CASE WHEN pg_catalog.jsonb_array_length(m.build_attempt_receipts)>=3 OR m.frozen_test_build->>'state'='INSUFFICIENT_EVIDENCE' OR cl NOT IN ('PROVIDER_READY','RATE_LIMIT','TRANSIENT_INFRA') THEN 'TERMINAL_BOUNDARY' ELSE 'REENTRY_AUTHORIZED' END;
 until_at:=CASE WHEN decision='REENTRY_AUTHORIZED' THEN pg_catalog.clock_timestamp()+interval '5 minutes' ELSE NULL END;
 d:=pg_catalog.jsonb_build_object('incident_id',p_incident_id,'attempt_id',m.frozen_test_build->>'request_id','prior_receipt_sha256',m.frozen_test_build->>'receipt_sha256',
 'observation',p_observation,'strategy',strategy,'strategy_fingerprint','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(strategy||':'||cl||':'||coalesce(p_observation->>'model','')||':'||(m.frozen_test_build->>'receipt_sha256'),'UTF8')),'hex'),
 'state',decision,'remaining_build_attempts',greatest(0,3-pg_catalog.jsonb_array_length(m.build_attempt_receipts)),'not_before',until_at,
 'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(d::text,'UTF8')),'hex');
 UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET recovery_state=decision,build_reentry_not_before=until_at,
 build_recovery_decisions=build_recovery_decisions||pg_catalog.jsonb_build_array(d||pg_catalog.jsonb_build_object('receipt_sha256',receipt)) WHERE incident_id=m.incident_id;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',diagnosis='Bounded same-provider diagnostic: '||cl,
 proposed_upgrade=strategy,independent_test_requirement='Independent original frozen CI and settlement remain required.',
 limitations='Provider readback does not independently prove the repair or original work.',investigation_receipt_sha256=receipt,investigated_at=pg_catalog.clock_timestamp() WHERE incident_id=p_incident_id;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_BUILDER_RECOVERY_DECISION_RECORDED','incident_id',p_incident_id,'maintenance_id',m.incident_id,
 'recovery_state',decision,'error_class',cl,'strategy',strategy,'receipt_sha256',receipt,'not_before',until_at,
 'original_job_completed',false,'installation_authorized',false,'production_changed',false,'execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.admit_signed_builder_failure_v1(),public.reality_claim_next_shift_continuity_investigation_v1(uuid,uuid),
 public.reality_record_signed_builder_recovery_decision_v1(uuid,uuid,uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.admit_signed_builder_failure_v1(),public.reality_claim_next_shift_continuity_investigation_v1(uuid,uuid),
 public.reality_record_signed_builder_recovery_decision_v1(uuid,uuid,uuid,uuid,jsonb) TO service_role;

-- Reuse the existing temporal read model; do not promote forecast to proof.
CREATE OR REPLACE FUNCTION public.reality_read_owner_shift_handoff_health_v1(p_owner_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 v_shift reality_internal.governed_employee_shifts_v1%rowtype;
 v_worker reality_internal.governed_employee_shift_worker_pulses_v1%rowtype;
 v_scope reality_internal.owner_repair_scope_handoffs_v1%rowtype;
 v_employee_verified integer:=0;
 v_employee_pending integer:=0;
 v_original_claims integer:=0;
 v_original_final integer:=0;
 v_verified_universe integer:=0;
 v_maint jsonb:='[]'::jsonb;
 v_temporal jsonb:='[]'::jsonb;
 v_checked timestamptz:=clock_timestamp();
BEGIN
 IF current_user<>'service_role' OR p_owner_id IS NULL THEN
  RAISE EXCEPTION 'HANDOFF_HEALTH_OWNER_SERVICE_ROLE_ONLY';
 END IF;
 SELECT s.* INTO v_shift
 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
 WHERE s.owner_id=p_owner_id AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND
 s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
 AND w.state='ACTIVE' AND
 w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 ORDER BY s.authorized_at DESC LIMIT 1;
 IF NOT FOUND THEN
  RETURN jsonb_build_object(
   'status','NO_CURRENT_SIGNED_MAINTENANCE_SHIFT_HANDOFF',
   'owner_id',p_owner_id,'checked_at',v_checked,
   'read_only',true,'installation_authorized',false,
   'production_changed',false,'original_job_completed',false,
   'new_shift_started',false,'handoffs','[]'::jsonb);
 END IF;
 SELECT * INTO v_worker
 FROM reality_internal.governed_employee_shift_worker_pulses_v1 p
 WHERE p.shift_id=v_shift.shift_id;
 SELECT count(*) filter(where phase='COMPLETED_INDEPENDENTLY_VERIFIED')::int,
  count(*) filter(where phase<>'COMPLETED_INDEPENDENTLY_VERIFIED')::int
 INTO v_employee_verified,v_employee_pending
 FROM reality_internal.owner_qualified_employee_evidence_jobs_v1 j
 WHERE j.owner_id=p_owner_id AND j.shift_id=v_shift.shift_id;
 SELECT count(*)::int INTO v_original_claims
 FROM reality_internal.governed_employee_original_claims_v1 c
 WHERE c.owner_id=p_owner_id AND c.shift_id=v_shift.shift_id;
 SELECT count(*)::int INTO v_original_final
 FROM reality_internal.governed_original_independent_final_receipts_v1 f
 WHERE f.owner_id=p_owner_id AND f.shift_id=v_shift.shift_id;
 SELECT h.* INTO v_scope FROM reality_internal.owner_repair_scope_handoffs_v1 h
 WHERE h.owner_id=p_owner_id AND h.shift_id=v_shift.shift_id
 ORDER BY h.approved_at DESC NULLS LAST,h.created_at DESC LIMIT 1;
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'source_ref',t.source_ref,
  'older_handoff_phase',t.work_phase,
  'case_ci_artifact_recorded',t.github_run_id IS NOT NULL,
  'independent_artifact_review_recorded',t.review_receipt_sha256 IS NOT NULL,
  'exact_target_review_recorded',t.target_review_receipt_sha256 IS NOT NULL,
  'installation_state',t.install_state,
  'independent_install_verified_at',t.independently_verified_at,
  'status',CASE
   WHEN t.install_state='VERIFIED' AND t.independently_verified_at IS NOT NULL
    THEN 'REPAIR_INDEPENDENTLY_VERIFIED_PREVIEW_ONLY'
   WHEN t.install_state IN ('APPROVED','FENCED','INSTALLED')
    THEN 'REPAIR_INSTALLATION_OR_VERIFICATION_NOT_SETTLED'
   WHEN t.target_review_receipt_sha256 IS NOT NULL
    THEN 'REPAIR_INDEPENDENT_TARGET_REVIEW_RECORDED_INSTALL_NOT_AUTHORIZED'
   WHEN t.review_receipt_sha256 IS NOT NULL
    THEN 'REPAIR_ARTIFACT_REVIEW_RECORDED_TARGET_NOT_READY'
   ELSE 'REPAIR_NEEDS_CASE_SPECIFIC_FROZEN_CI_OR_SOURCE_REQUALIFICATION' END,
  'next_action',CASE
   WHEN t.install_state='VERIFIED' AND t.independently_verified_at IS NOT NULL
    THEN 'RECONCILE_SEPARATE_ORIGINAL_JOB_ACCEPTANCE'
   WHEN t.install_state IN ('APPROVED','FENCED','INSTALLED')
    THEN 'INDEPENDENT_INSTALL_OR_POSTINSTALL_RECONCILIATION'
   WHEN t.target_review_receipt_sha256 IS NOT NULL
    THEN 'CHECK_EXACT_OWNER_INSTALL_AUTHORIZATION'
   WHEN t.review_receipt_sha256 IS NOT NULL
    THEN 'INDEPENDENT_INSTALL_TARGET_REVIEW'
   ELSE 'RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE' END
 ) ORDER BY t.source_ref),'[]'::jsonb)
 INTO v_maint
 FROM (
  SELECT h.source_ref,h.work_phase,a.github_run_id,
   a.review_receipt_sha256,a.target_review_receipt_sha256,
   d.state as install_state,d.independently_verified_at
  FROM reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
  LEFT JOIN reality_internal.owner_maintenance_verified_artifact_handoffs_v1 a
   ON a.maintenance_id=h.maintenance_id AND a.owner_id=h.owner_id
    AND a.shift_id=h.shift_id
  LEFT JOIN reality_internal.owner_signed_maintenance_install_decisions_v1 d
   ON d.maintenance_id=h.maintenance_id AND d.owner_id=h.owner_id
    AND d.shift_id=h.shift_id
  WHERE h.owner_id=p_owner_id AND h.shift_id=v_shift.shift_id
  ORDER BY h.source_ref LIMIT 8
 ) t;
 -- Temporal grounding reads the same owner-scoped ledger.
 SELECT coalesce(jsonb_agg(jsonb_build_object(
   'source_ref',m.source_ref,'maintenance_id',m.incident_id,
   'past',jsonb_build_object(
    'independent_baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256,
    'last_builder_receipt_sha256',m.frozen_test_build->>'receipt_sha256',
    'last_builder_outcome',m.frozen_test_build->>'state',
    'build_attempt_count',jsonb_array_length(m.build_attempt_receipts),
    'last_recovery_decision_receipt_sha256',m.build_recovery_decisions->-1->>'receipt_sha256',
    'last_builder_recorded_at',m.frozen_test_build->>'recorded_at',
    'independent_repair_receipt_sha256',m.repaired_capability_receipt_sha256),
   'present',jsonb_build_object(
    'phase',m.phase,'handling_state',m.handling_state,
    'builder_state',m.frozen_test_build->>'state',
    'recovery_state',m.recovery_state,
    'reentry_not_before',m.build_reentry_not_before,
    'recovery_error_class',m.build_recovery_decisions->-1->'observation'->>'error_class',
    'independent_frozen_red_verified',m.independent_frozen_test_receipt_sha256 IS NOT NULL,
    'original_job_completed',m.original_job_completed,
    'repair_independently_verified',m.repaired_capability_receipt_sha256 IS NOT NULL),
   'future',jsonb_build_object(
    'next_required_action',CASE
     WHEN m.original_job_completed THEN 'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'
     WHEN m.repaired_capability_receipt_sha256 IS NOT NULL THEN 'RECONCILE_SEPARATE_ORIGINAL_JOB_ACCEPTANCE'
     WHEN m.recovery_state='TERMINAL_BOUNDARY' THEN 'REPORT_EXACT_EVIDENCE_OR_RESOURCE_BOUNDARY'
     WHEN m.recovery_state='REENTRY_AUTHORIZED' THEN 'CLAIM_EXISTING_BUILDER_WHEN_REENTRY_DUE'
     WHEN m.recovery_state='FAILED_PENDING_TRIAGE' THEN 'INVESTIGATE_NEW_EVIDENCE_BEFORE_REENTRY'
     WHEN m.frozen_test_build->>'state'='DRAFT' THEN 'INDEPENDENTLY_QUALIFY_AND_RUN_INERT_FROZEN_TEST_CANDIDATE'
     WHEN m.frozen_test_build->>'state'='CLAIMED' THEN 'RECONCILE_ACTIVE_BUILDER_LEASE'
     ELSE 'QUALIFY_REQUIRED_SOURCE_EVIDENCE' END,
    'expected_outcome_verified',false,'execution_authorized',false,
    'installation_authorized',false)
 ) ORDER BY m.source_ref,m.incident_id),'[]'::jsonb)
 INTO v_temporal
 FROM (SELECT j.* FROM reality_internal.owner_internal_maintenance_jobs_v1 j
 WHERE j.owner_id=p_owner_id AND j.claimed_shift_id=v_shift.shift_id
 AND (j.source_ref=v_scope.source_ref OR EXISTS (
   SELECT 1 FROM jsonb_array_elements(v_maint) h
   WHERE h->>'source_ref'=j.source_ref))
 ORDER BY j.source_ref,j.incident_id LIMIT 8) m;
 -- The stored Universe facts are owner- and shift-bound. This is a count
 -- of events marked VERIFIED, NOT a new cryptographic verification or a
 -- customer-original settlement.
 SELECT count(*)::int INTO v_verified_universe
 FROM public.universe_events e
 WHERE e.epistemic_status='VERIFIED'
 AND e.payload->>'owner_id'=p_owner_id::text
 AND e.payload->>'shift_id'=v_shift.shift_id::text
 AND e.event_kind IN ('VERIFICATION','AUTHORITY','WORK');
 RETURN jsonb_build_object(
  'status','SIGNED_OWNER_SHIFT_HANDOFF_HEALTH_READ_ONLY',
  'owner_id',p_owner_id,'checked_at',v_checked,
  'shift_id',v_shift.shift_id,'shift_status',v_shift.status,
  'worker_status',CASE
    WHEN v_worker.last_worker_seen_at IS NOT NULL AND
     v_worker.last_worker_seen_at>v_checked-interval '15 minutes'
     AND v_worker.last_worker_status='WAKE_COMPLETED'
    THEN 'SCHEDULED_WORKER_RECENT_WAKE_COMPLETED'
    ELSE 'SCHEDULED_WORKER_WAKE_STALE_OR_UNVERIFIED' END,
  'last_worker_seen_at',v_worker.last_worker_seen_at,
  'last_worker_completed_at',v_worker.last_worker_completed_at,
  'worker_wake_count',v_worker.wake_count,
  'worker_safe_result',v_worker.last_worker_safe_result,
  'employee_independently_verified_evidence_jobs',v_employee_verified,
  'employee_evidence_jobs_unsettled',v_employee_pending,
  'employee_evidence_is_not_customer_completion',true,
  'repair_scope',CASE WHEN v_scope.handoff_id IS NULL THEN NULL ELSE
   jsonb_build_object(
    'handoff_id',v_scope.handoff_id,
    'source_ref',v_scope.source_ref,
    'state',v_scope.state,
    'work_scope_approved',v_scope.state IN ('APPROVED','SOURCE_RECHECKED'),
    'owner_approval_receipt',v_scope.approval_receipt_sha256,
    'owner_approved_at',v_scope.approved_at,
    'source_rechecked_at',v_scope.continued_at,
    'independent_frozen_ci_after_approval_verified',false,
    'status',CASE v_scope.state
      WHEN 'SOURCE_RECHECKED' THEN 'APPROVED_SOURCE_RECHECKED_NEXT_INDEPENDENT_CI'
      WHEN 'APPROVED' THEN 'APPROVED_AWAITING_SIGNED_SOURCE_RECHECK'
      ELSE 'AWAITING_EXACT_OWNER_WORK_SCOPE_DECISION' END,
    'next_action',CASE v_scope.state
      WHEN 'SOURCE_RECHECKED' THEN 'EXECUTE_NEW_INDEPENDENT_CASE_SPECIFIC_FROZEN_CI'
      WHEN 'APPROVED' THEN 'SIGNED_WORKER_RECHECK_CURRENT_APPROVED_SOURCE'
      ELSE 'OWNER_APPROVE_EXACT_INVESTIGATION_AND_TESTING' END
   ) END,
  'maintenance_handoffs',v_maint,
  'operational_temporal_evidence',v_temporal,
  'operational_temporal_coverage','BOUNDED_CURRENT_SIGNED_MAINTENANCE_SOURCES',
  'original_claim_count',v_original_claims,
  'original_independent_final_receipt_count',v_original_final,
  'original_work_status',CASE
    WHEN v_original_final>0 THEN 'AT_LEAST_ONE_ORIGINAL_FINAL_RECEIPT_RECORDED'
    WHEN v_original_claims>0 THEN 'ORIGINAL_ADMITTED_FINAL_VERIFICATION_PENDING'
    ELSE 'CANONICAL_OWNER_BUSINESS_ORIGINAL_NOT_ADMITTED' END,
  'original_next_action',CASE
    WHEN v_original_final>0 THEN 'VERIFY_ALL_CURRENT_SHIFT_ORIGINALS_SETTLED'
    WHEN v_original_claims>0 THEN 'EXECUTE_AND_INDEPENDENTLY_VERIFY_EXACT_ORIGINAL'
    ELSE 'QUALIFY_SOURCE_BACKED_OWNER_BUSINESS_WORK_WITHOUT_WIDENING_WARRANT' END,
  'universe_verified_event_rows',v_verified_universe,
  'universe_status',CASE
    WHEN v_verified_universe>0 THEN 'OWNER_SHIFT_VERIFIED_REPAIR_EVENTS_STORED_NOT_ORIGINAL_SETTLEMENT'
    ELSE 'NO_CURRENT_OWNER_SHIFT_VERIFIED_UNIVERSE_REPAIR_EVENTS' END,
  'ceo_operational_decision_handoff','NOT_INDEPENDENTLY_ATTESTED_BY_THIS_READ',
  'past_present_future_handoff','SEPARATE_OWNER_TIME_HORIZON_READ_ONLY',
  'next_actor','REALITY',
  'owner_install_approval_required_later',true,
  'owner_work_scope_approval_required_now',
    coalesce(v_scope.state='PREPARED',false),
  'read_only',true,'installation_authorized',false,
  'production_changed',false,'original_job_completed',false,
  'new_shift_started',false
 );
END $function$;

-- Read the saved failure even after its signed worker finished. This is evidence
-- for a future triage wake, not a claim, a source-read grant, or retry authority.
CREATE OR REPLACE FUNCTION reality_internal.read_saved_signed_builder_failure_for_triage_v1(
 p_shift_id uuid,p_builder_incident_id uuid,p_failure_receipt_sha256 text)
RETURNS jsonb LANGUAGE sql STABLE SET search_path='' AS $saved_builder_failure_triage$
 SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(
  pg_catalog.jsonb_build_object(
   'schema','reality-saved-signed-builder-failure-for-triage-v1',
   'owner_id',m.owner_id,'shift_id',s.shift_id,'original_work_id',m.original_customer_work_id,
   'source_ref',m.source_ref,'maintenance_id',m.incident_id,'builder_incident_id',i.incident_id,
   'failed_worker_run_id',r.run_id,'failed_worker_release_sha',old_release.release_sha,
   'failure_receipt_sha256',p_failure_receipt_sha256,
   'authority_receipt_sha256',m.frozen_test_build#>>'{scope,authority_receipt_sha256}',
   'prior_event_id',ev.event_id,'prior_continuity_head_sha256',ev.continuity_head_sha256,
   'prior_continuity_revision',ev.continuity_revision,
   'read_only',true,'investigation_only',true,'source_read_authorized',false,
   'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
   'production_changed',false,'original_job_completed',false))->0 END
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 JOIN reality_internal.owner_internal_maintenance_jobs_v1 m ON m.incident_id::text=i.source_evidence->>'maintenance_id'
  AND m.owner_id=i.owner_id AND m.claimed_shift_id=i.shift_id AND m.origin_shift_id=i.shift_id
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=i.owner_id AND s.shift_id=i.shift_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=s.owner_id
  AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id::text=m.frozen_test_build->>'worker_run_id'
  AND r.status IN ('COMPLETED','FAILED') AND r.finished_at IS NOT NULL
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.event_id::text=m.frozen_test_build#>>'{scope,diagnostic_event_id}'
  AND ev.owner_id=m.owner_id AND ev.shift_id=m.origin_shift_id AND ev.original_work_id=m.original_customer_work_id
  AND ev.source_ref=m.source_ref AND ev.governed_wake_worker_run_id=r.run_id AND ev.state='SHADOW_OBSERVED'
  AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND ev.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=r.run_id
  AND wake.owner_id=m.owner_id AND wake.shift_id=m.origin_shift_id
  AND wake.release_claim_id=ev.release_continuation_claim_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
  AND ev.signal_next_action=ANY(wake.registered_capabilities)
 JOIN reality_internal.governed_worker_release_approvals_v1 old_release ON old_release.claim_id=wake.release_claim_id
  AND old_release.owner_id=m.owner_id AND old_release.shift_id=m.origin_shift_id
  AND old_release.release_sha=wake.running_release_sha AND old_release.state='CLAIMED_ONCE'
  AND old_release.provider_alias_observed_deployment_id=old_release.runtime_scope->>'target_deployment_id'
  AND old_release.provider_alias_observed_at>=old_release.claimed_at
  AND old_release.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,
    'diagnostic_test_preparation_v1',true,'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
    'continuity_revision',ev.continuity_revision,'continuity_head_sha256',ev.continuity_head_sha256,
    'production_changed',false,'child_execution_enabled',false,'parent_delivery_enabled',false)
 WHERE current_user IN ('postgres','service_role')
  AND i.shift_id=p_shift_id AND i.incident_id=p_builder_incident_id
  AND coalesce(p_failure_receipt_sha256,'')~'^sha256:[a-f0-9]{64}$'
  AND i.kind='SIGNED_MAINTENANCE_BUILDER_FAILED' AND i.phase='DETECTED'
  AND i.investigation_attempts=0 AND i.investigation_lease_id IS NULL
  AND m.recovery_state='FAILED_PENDING_TRIAGE' AND m.original_job_completed=false AND m.production_changed=false
  AND m.frozen_test_build->>'state' IN ('PROVIDER_UNVERIFIED','INSUFFICIENT_EVIDENCE')
  AND m.frozen_test_build->>'receipt_sha256'=p_failure_receipt_sha256
  AND m.build_attempt_receipts->-1=m.frozen_test_build
  AND p_failure_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_build_object(
   'scope',m.frozen_test_build->'scope','request_id',m.frozen_test_build->>'request_id',
   'candidate',m.frozen_test_build->'candidate')::text,'UTF8')),'hex')
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(i.source_evidence::text,'UTF8')),'hex')
  AND i.source_evidence @> pg_catalog.jsonb_build_object(
   'schema','reality-signed-maintenance-builder-failure-v1','maintenance_id',m.incident_id,
   'attempt_id',m.frozen_test_build->>'request_id','failure_receipt_sha256',p_failure_receipt_sha256,
   'source_ref',m.source_ref,'investigation_only',true,'original_job_completed',false,
   'installation_authorized',false,'production_changed',false)
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.planned_end_at>pg_catalog.statement_timestamp()
  AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND w.benchmark_activation_delegation_history#>>'{-1,state}'='ACTIVE'
  AND w.benchmark_activation_delegation_history#>>'{-1,grant_receipt_sha256}'~'^sha256:[a-f0-9]{64}$'
  AND (w.benchmark_activation_delegation_history#>>'{-1,expires_at}')::timestamptz>pg_catalog.statement_timestamp()
  AND m.frozen_test_build->'scope' @> pg_catalog.jsonb_build_object(
   'authority_basis','SIGNED_EXISTING_WARRANT',
   'authority_receipt_sha256',w.benchmark_activation_delegation_history#>>'{-1,grant_receipt_sha256}',
   'maintenance_id',m.incident_id,'shift_id',s.shift_id,'owner_id',s.owner_id,'source_ref',m.source_ref,
   'existing_original_work_id',m.original_customer_work_id,'release_sha',old_release.release_sha,'diagnostic_event_id',ev.event_id);
$saved_builder_failure_triage$;
REVOKE ALL ON FUNCTION reality_internal.read_saved_signed_builder_failure_for_triage_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Restricted broker scope. A historical failure alone cannot open provider
-- access: require a new, observed, signed triage wake and a currently held lease.
CREATE OR REPLACE FUNCTION public.reality_read_signed_builder_source_triage_scope_v1(
 p_event_id uuid,p_worker_run_id uuid,p_failure_receipt_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $source_triage_scope$
DECLARE ev record; d jsonb;
BEGIN
 IF current_user<>'service_role' THEN RETURN NULL;END IF;
 SELECT e.*,i.incident_id AS builder_incident_id INTO ev
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=p_worker_run_id
  AND wake.release_claim_id=e.release_continuation_claim_id AND wake.owner_id=e.owner_id AND wake.shift_id=e.shift_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT' AND wake.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND e.signal_next_action=ANY(wake.registered_capabilities)
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=wake.release_claim_id AND a.release_sha=wake.running_release_sha
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_ref=wake.running_release_ref
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=wake.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
  AND r.status='STARTED' AND r.finished_at IS NULL AND r.started_at>=l.claimed_at
  AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.shift_id=e.shift_id AND i.owner_id=e.owner_id
  AND i.incident_id::text=a.runtime_scope->>'builder_failure_incident_id'
 WHERE e.event_id=p_event_id AND e.governed_wake_worker_run_id=p_worker_run_id
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND e.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY'
  AND e.state='SHADOW_PENDING' AND e.source_receipt_sha256=p_failure_receipt_sha256
  AND e.governed_wake_request_id IS NOT NULL AND e.governed_wake_nonce IS NOT NULL
  AND i.source_evidence->>'failure_reason'='SIGNED_MAINTENANCE_MODEL_SIGNED_SOURCE_BROKER_UNVERIFIED'
  AND a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.independent_ci_run_id IS NOT NULL AND a.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object(
   'diagnostic_only',true,'builder_failure_triage_v1',true,'builder_failure_receipt_sha256',p_failure_receipt_sha256,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'runtime_database_project_ref','hvkfreoagbrphwghjajw',
   'production_changed',false,'child_execution_enabled',false,'parent_delivery_enabled',false)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=reality_internal.read_saved_signed_builder_failure_for_triage_v1(ev.shift_id,ev.builder_incident_id,p_failure_receipt_sha256);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object('owner_id',ev.owner_id,'shift_id',ev.shift_id,
  'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
  'prior_continuity_head_sha256',ev.continuity_head_sha256,'prior_continuity_revision',ev.continuity_revision,
  'failure_receipt_sha256',p_failure_receipt_sha256,'authority_receipt_sha256',ev.previous_receipt_sha256),false)
  OR d->>'failed_worker_run_id'=p_worker_run_id::text THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('status','SIGNED_EXACT_BUILDER_SOURCE_TRIAGE_SCOPE_VERIFIED',
  'event_id',p_event_id,'triage_worker_run_id',p_worker_run_id,'source_read_authorized',true);
END $source_triage_scope$;
REVOKE ALL ON FUNCTION public.reality_read_signed_builder_source_triage_scope_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_signed_builder_source_triage_scope_v1(uuid,uuid,text)
 TO service_role;

-- The authenticated source broker submits a fresh provider observation.
-- This receipt does not change build eligibility, attempt count, or warrant.
CREATE OR REPLACE FUNCTION public.reality_record_signed_builder_source_triage_v1(
 p_event_id uuid,p_worker_run_id uuid,p_observation jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $source_triage_receipt$
DECLARE d jsonb; payload jsonb; receipt text; n integer; observed_at timestamptz;
BEGIN
 IF current_user<>'service_role' OR pg_catalog.jsonb_typeof(p_observation) IS DISTINCT FROM 'object'
  OR pg_catalog.length(p_observation::text)>2000 THEN RETURN NULL;END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.event_id=p_event_id
  AND e.governed_wake_worker_run_id=p_worker_run_id AND e.state='SHADOW_PENDING' FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=public.reality_read_signed_builder_source_triage_scope_v1(p_event_id,p_worker_run_id,p_observation->>'failure_receipt_sha256');
 IF d IS NULL OR NOT coalesce(p_observation @> pg_catalog.jsonb_build_object(
  'event_id',p_event_id,'worker_run_id',p_worker_run_id,'maintenance_id',d->>'maintenance_id','shift_id',d->>'shift_id',
  'pinned_release_sha',d->>'failed_worker_release_sha','source_read_only',true,'replay_authorized',false,
  'execution_authorized',false,'installation_authorized',false,'production_changed',false,'original_job_completed',false),false)
  OR coalesce(p_observation->>'source_tree_sha','')!~'^[a-f0-9]{40}$'
  OR coalesce(p_observation->>'worker_source_blob_sha','')!~'^[a-f0-9]{40}$'
  OR pg_catalog.jsonb_typeof(p_observation->'source_bytes') IS DISTINCT FROM 'number'
  OR coalesce(p_observation->>'source_bytes','')!~'^[0-9]{4,6}$'
  OR coalesce(p_observation->>'observed_at','')!~'^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z$'
 THEN RETURN NULL;END IF;
 observed_at:=(p_observation->>'observed_at')::timestamptz;
 IF observed_at<pg_catalog.clock_timestamp()-interval '2 minutes'
  OR observed_at>pg_catalog.clock_timestamp()+interval '10 seconds'
  OR (p_observation->>'source_bytes')::int NOT BETWEEN 1000 AND 524288 THEN RETURN NULL;END IF;
 payload:=pg_catalog.jsonb_build_object(
  'incident_id',d->>'builder_incident_id','prior_receipt_sha256',d->>'failure_receipt_sha256',
  'authority_receipt_sha256',d->>'authority_receipt_sha256','observation',p_observation,
  'strategy','INDEPENDENT_SOURCE_PROOF_REVIEW_REQUIRED_NO_REPLAY','state','SOURCE_PROOF_RECORDED',
  'reentry_authorized',false,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(payload::text,'UTF8')),'hex');
 UPDATE reality_internal.owner_internal_maintenance_jobs_v1 m SET
  build_recovery_decisions=m.build_recovery_decisions||pg_catalog.jsonb_build_array(payload||pg_catalog.jsonb_build_object('receipt_sha256',receipt))
 WHERE m.incident_id=(d->>'maintenance_id')::uuid AND m.owner_id=(d->>'owner_id')::uuid
  AND m.claimed_shift_id=(d->>'shift_id')::uuid AND m.recovery_state='FAILED_PENDING_TRIAGE'
  AND m.frozen_test_build->>'receipt_sha256'=d->>'failure_receipt_sha256';
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RETURN NULL;END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 i SET
  phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',diagnosis='Exact pinned worker source readback recorded.',
  proposed_upgrade='INDEPENDENT_SOURCE_PROOF_REVIEW_REQUIRED_NO_REPLAY',
  independent_test_requirement='Verify this receipt before exact bounded reentry; independent frozen CI remains required.',
  limitations='Source readback does not authorize a retry or complete original work.',
  investigation_receipt_sha256=receipt,investigated_at=pg_catalog.clock_timestamp()
 WHERE i.incident_id=(d->>'builder_incident_id')::uuid AND i.phase='DETECTED' AND i.investigation_attempts=0;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'SOURCE_TRIAGE_INCIDENT_CHANGED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED'
 WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING';
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'SOURCE_TRIAGE_EVENT_CHANGED';END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED',
  'event_id',p_event_id,'worker_run_id',p_worker_run_id,'receipt_sha256',receipt,
  'failure_receipt_sha256',d->>'failure_receipt_sha256','reentry_authorized',false,
  'original_job_completed',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $source_triage_receipt$;
REVOKE ALL ON FUNCTION public.reality_record_signed_builder_source_triage_v1(uuid,uuid,jsonb)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_signed_builder_source_triage_v1(uuid,uuid,jsonb) TO service_role;

-- The release broker reads the same saved failure that the dispatcher will
-- later recheck. This read cannot activate the release or claim the incident.
CREATE OR REPLACE FUNCTION public.reality_read_saved_builder_triage_release_evidence_v1(
 p_shift_id uuid,p_incident_id uuid,p_receipt_sha256 text)
RETURNS jsonb LANGUAGE sql STABLE SET search_path='' AS $triage_release_evidence$
 SELECT CASE WHEN current_user='service_role' THEN
  reality_internal.read_saved_signed_builder_failure_for_triage_v1(p_shift_id,p_incident_id,p_receipt_sha256)
 END;
$triage_release_evidence$;
REVOKE ALL ON FUNCTION public.reality_read_saved_builder_triage_release_evidence_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_saved_builder_triage_release_evidence_v1(uuid,uuid,text) TO service_role;

-- Discover a single saved source-reader failure from the current signed shift.
-- This read cannot select a caller-supplied original, claim work or change authority.
CREATE OR REPLACE FUNCTION public.reality_read_current_saved_builder_triage_release_evidence_v1(p_shift_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $discover_builder_triage$
DECLARE p jsonb; result jsonb; n integer;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RETURN NULL;END IF;
 p:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 IF NOT coalesce(p @> '{"status":"FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING","read_only":true,"independent_owner_scope_verified":true,"owner_acceptance_verified":false,"execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  OR pg_catalog.jsonb_typeof(p->'jobs') IS DISTINCT FROM 'array'
  OR p->>'shift_id' IS DISTINCT FROM p_shift_id::text THEN RETURN NULL;END IF;
 SELECT count(*)::int,pg_catalog.jsonb_agg(d||pg_catalog.jsonb_build_object(
   'status','CURRENT_SAVED_BUILDER_TRIAGE_RELEASE_EVIDENCE_VERIFIED','builder_failure_triage_v1',true,
   'saved_builder_failure_read_only_verified',true,'builder_failure_incident_id',i.incident_id,
   'builder_failure_receipt_sha256',d->>'failure_receipt_sha256',
   'builder_failure_authority_sha256',d->>'authority_receipt_sha256',
   'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
   'continuity_root_id',p->>'continuity_root_id','continuity_head_sha256',p->>'continuity_head_sha256',
   'continuity_revision',p->'revision','plan_fingerprint',p->>'plan_fingerprint',
   'qualifier_receipt_sha256',q.reconciliation_receipt_sha256))->0
 INTO n,result
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 CROSS JOIN LATERAL (SELECT reality_internal.read_saved_signed_builder_failure_for_triage_v1(
  p_shift_id,i.incident_id,i.source_evidence->>'failure_receipt_sha256') AS d) scoped
 JOIN reality_internal.owner_continuity_qualification_routes_v1 q ON q.owner_id=i.owner_id
  AND q.intake_family='SIGNED_SHIFT_SOURCE' AND q.source_ref=d->>'source_ref'
  AND q.reconciliation_snapshot->>'shift_id'=p_shift_id::text
  AND q.reconciliation_snapshot->>'original_candidate_work_id'=d->>'original_work_id'
  AND q.reconciliation_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 WHERE i.shift_id=p_shift_id AND i.owner_id::text=p->>'owner_id'
  AND i.kind='SIGNED_MAINTENANCE_BUILDER_FAILED' AND i.phase='DETECTED' AND i.investigation_attempts=0
  AND i.source_evidence->>'failure_reason'='SIGNED_MAINTENANCE_MODEL_SIGNED_SOURCE_BROKER_UNVERIFIED'
  AND d IS NOT NULL AND d->>'prior_continuity_head_sha256'=p->>'continuity_head_sha256'
  AND d->>'prior_continuity_revision'=p->>'revision'
  AND (SELECT count(*) FROM pg_catalog.jsonb_array_elements(p->'jobs') AS j
   WHERE j->>'original_work_id'=d->>'original_work_id' AND j->>'source_ref'=d->>'source_ref'
    AND j->>'source_phase'='BLOCKED' AND j->>'independent_source_proof_verified'='true')=1;
 IF n=0 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SAVED_BUILDER_TRIAGE_FAILURE',
  'shift_id',p_shift_id,'owner_id',p->>'owner_id','read_only',true,'execution_authorized',false);END IF;
 IF n<>1 THEN RETURN pg_catalog.jsonb_build_object('status','AMBIGUOUS_CURRENT_SAVED_BUILDER_TRIAGE_FAILURE',
  'shift_id',p_shift_id,'owner_id',p->>'owner_id','read_only',true,'execution_authorized',false);END IF;
 RETURN result;
END $discover_builder_triage$;
REVOKE ALL ON FUNCTION public.reality_read_current_saved_builder_triage_release_evidence_v1(uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_current_saved_builder_triage_release_evidence_v1(uuid) TO service_role;
