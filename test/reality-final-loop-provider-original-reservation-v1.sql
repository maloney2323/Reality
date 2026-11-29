-- Disposable PostgreSQL regression for the actual original approval claim.
-- The preflight, source admission and continuity readback are fixture
-- witnesses; this does not admit or execute live work.
DO $$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END$$;
CREATE SCHEMA reality_internal;
CREATE FUNCTION public.fid(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$SELECT (lpad(n::text,8,'0')||'-1111-4111-8111-111111111111')::uuid$$;
CREATE FUNCTION public.fhash(n text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT 'sha256:'||repeat(n,64)$$;
CREATE TABLE reality_internal.owner_business_original_effect_approvals_v1(
 packet_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,original_work_id text,continuity_ref text,
 source_ref text,source_epoch_fingerprint text,job_class text,effect_type text,target_ref text,
 payload_sha256 text,registered_execution_adapter text,authority_state text,approval_request_id uuid,
 approval_receipt_sha256 text,approved_at timestamptz,reserved_worker_run_id uuid,reserved_at timestamptz,
 effect_payload text,provider_attempt_scope jsonb);
CREATE TABLE reality_internal.business_original_executor_contracts_v1(
 registered_execution_adapter text,provider_id text,job_class text,enabled boolean,supported_effect_types jsonb,
 evidence_checked_at timestamptz,independently_verified_acceptance_sha256 text,
 effect_authority_policy_sha256 text,provider_review_key_sha256 text);
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(
 owner_id uuid,original_work_id text,source_ref text,continuity_ref text,source_epoch_fingerprint text);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(
 run_id uuid PRIMARY KEY,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,operating_lane text,release_claim_id uuid,running_release_sha text,release_receipt_sha256 text,
 running_release_ref text,registered_capabilities text[]);
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid,owner_id uuid,authorized_at timestamptz,closed_at timestamptz);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid,owner_id uuid,shift_id uuid,claimed_at timestamptz,
 release_sha text,release_ref text,capability_key text,state text,runtime_scope jsonb);
CREATE TABLE reality_internal.governed_employee_shift_worker_pulses_v1(owner_id uuid,shift_id uuid,last_worker_status text,last_worker_seen_at timestamptz);
CREATE TABLE reality_internal.reservation_fixture_witnesses(warrant_ok boolean,continuity_ok boolean);
INSERT INTO reality_internal.reservation_fixture_witnesses VALUES(true,true);
CREATE FUNCTION public.reality_read_owner_exact_business_effect_preflight_v1(uuid,text,text,text)
 RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','OWNER_EXACT_BUSINESS_EFFECT_AUTHORITY_PREFLIGHT',
 'shift_id',public.fid(2),'canonical_original_admission_verified',true,'canonical_source_current',true,
 'exact_business_shift_warrant_verified',w.warrant_ok,'consented_business_provider_verified',true,
 'registered_executor_independently_verified',true,'independent_final_original_already_present',false,
 'registered_executor_adapter','reality_transactional_v1')
 FROM reality_internal.reservation_fixture_witnesses w
 $$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
 RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',public.fid(1),
 'shift_id',public.fid(2),'execution_authorized',false,'continuity_root_id',public.fid(3),
 'continuity_head_sha256',public.fhash('a'),'revision',7,
 'obligations',jsonb_build_array(jsonb_build_object('original_work_id','work:'||repeat('b',32),
 'source_ref','connector:isolated-transactional:'||public.fid(4),'continuity_identity_verified',w.continuity_ok,
 'source_proof_verified',true,'qualifier_digest_verified',true,'independent_original_outcome_verified',false)))
 FROM reality_internal.reservation_fixture_witnesses w
 $$;
\ir ../sql/reality-final-loop-provider-worker-lease-binding-v1.sql
\ir ../sql/reality-final-loop-provider-original-reservation-v1.sql
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
SET ROLE service_role;
DO $$
DECLARE receipt jsonb; binding jsonb; attempt jsonb; payload text:='one frozen logical effect';
BEGIN
 INSERT INTO reality_internal.owner_business_original_effect_approvals_v1(
 packet_id,owner_id,shift_id,original_work_id,continuity_ref,source_ref,source_epoch_fingerprint,
 job_class,effect_type,target_ref,payload_sha256,registered_execution_adapter,authority_state,
 approval_request_id,approval_receipt_sha256,approved_at,effect_payload)
 VALUES(public.fid(5),public.fid(1),public.fid(2),'work:'||repeat('b',32),'reality:qualification:'||repeat('e',64),
 'connector:isolated-transactional:'||public.fid(4),repeat('f',64),'benchmark','INTERNAL_DRAFT','isolated-target',
 'sha256:'||encode(sha256(convert_to(payload,'UTF8')),'hex'),'reality_transactional_v1','APPROVED_ONE_USE_NOT_EXECUTED',
 public.fid(6),public.fhash('c'),clock_timestamp(),payload);
 INSERT INTO reality_internal.owner_continuity_qualification_routes_v1
 SELECT owner_id,original_work_id,source_ref,continuity_ref,source_epoch_fingerprint
 FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=public.fid(5);
 INSERT INTO reality_internal.business_original_executor_contracts_v1 VALUES
 ('reality_transactional_v1','isolated-transactional','benchmark',true,'["INTERNAL_DRAFT"]',clock_timestamp(),
 public.fhash('a'),public.fhash('b'),public.fhash('d'));
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(public.fid(17),'preview-governed-employee-shift-worker',NULL,clock_timestamp()+interval '3 minutes',clock_timestamp()-interval '1 second');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(public.fid(7),'STARTED',NULL,clock_timestamp());
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(public.fid(2),public.fid(1),clock_timestamp()-interval '1 minute',NULL);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(public.fid(8),public.fid(1),public.fid(2),clock_timestamp()-interval '1 minute',
 repeat('a',40),'fixture/qualified','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','CLAIMED_ONCE',
 '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw"}');
 INSERT INTO reality_internal.governed_employee_shift_worker_pulses_v1 VALUES(public.fid(1),public.fid(2),'WAKE_RECEIVED',clock_timestamp());
 IF (public.reality_record_signed_worker_release_wake_v1(public.fid(7),public.fid(1),public.fid(2),repeat('a',40),'fixture/qualified',
 ARRAY['VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'],public.fid(17),'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'))->>'worker_lease_id'
 IS DISTINCT FROM public.fid(17)::text THEN RAISE EXCEPTION 'ACTUAL_LEASE_BINDING_WITNESS_MISSING'; END IF;
 BEGIN
  UPDATE reality_internal.reservation_fixture_witnesses SET warrant_ok=false;
  PERFORM public.reality_claim_approved_business_original_effect_v1(public.fid(5),public.fid(7),'reality_transactional_v1');
  RAISE EXCEPTION 'TEST_UNWARRANTED_RESERVATION_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'EXACT_PROVIDER_ORIGINAL_RESERVATION_SCOPE_REQUIRED' THEN RAISE; END IF; END;
 BEGIN
  UPDATE reality_internal.reservation_fixture_witnesses SET continuity_ok=false;
  PERFORM public.reality_claim_approved_business_original_effect_v1(public.fid(5),public.fid(7),'reality_transactional_v1');
  RAISE EXCEPTION 'TEST_BAD_CONTINUITY_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'EXACT_PROVIDER_RESERVATION_CONTINUITY_REQUIRED' THEN RAISE; END IF; END;
 BEGIN
  UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET owner_id=public.fid(9);
  IF (public.reality_claim_approved_business_original_effect_v1(public.fid(5),public.fid(7),'reality_transactional_v1'))->>'status'
   IS DISTINCT FROM 'EXACT_BUSINESS_EFFECT_SIGNED_WORKER_LEASE_REQUIRED' THEN RAISE EXCEPTION 'TEST_CROSS_OWNER_RELEASE_ACCEPTED'; END IF;
  RAISE EXCEPTION 'EXPECTED_NEGATIVE_CONTROL_ROLLBACK';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'EXPECTED_NEGATIVE_CONTROL_ROLLBACK' THEN RAISE; END IF; END;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1
 WHERE packet_id=public.fid(5) AND authority_state='APPROVED_ONE_USE_NOT_EXECUTED' AND provider_attempt_scope IS NULL)
 THEN RAISE EXCEPTION 'NEGATIVE_CONTROL_CONSUMED_APPROVAL'; END IF;
 receipt:=public.reality_claim_approved_business_original_effect_v1(public.fid(5),public.fid(7),'reality_transactional_v1');
 binding:=receipt->'provider_reservation_binding';attempt:=receipt->'provider_attempt_scope';
 IF receipt->>'status' IS DISTINCT FROM 'EXACT_APPROVED_BUSINESS_EFFECT_SINGLE_USE_RESERVED'
 OR receipt->>'execution_authorized' IS DISTINCT FROM 'false' OR receipt->>'new_attempt_authorized' IS DISTINCT FROM 'false'
 OR receipt->>'provider_effect_performed' IS DISTINCT FROM 'false' OR receipt->>'provider_registration_verified' IS DISTINCT FROM 'false'
 OR binding->>'provider_key_sha256' IS DISTINCT FROM public.fhash('d')
 OR binding->>'publisher_worker_lease_id' IS DISTINCT FROM public.fid(17)::text
 OR binding->>'continuity_revision' IS DISTINCT FROM '7' OR attempt->>'effect_id' IS DISTINCT FROM public.fid(4)::text
 OR attempt->>'reservation_receipt_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(binding::text,'UTF8')),'hex')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1
 WHERE packet_id=public.fid(5) AND authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND provider_attempt_scope=attempt AND provider_reservation_binding=binding)
 THEN RAISE EXCEPTION 'ATOMIC_PROVIDER_RESERVATION_RECEIPT_INVALID'; END IF;
 IF (public.reality_claim_approved_business_original_effect_v1(public.fid(5),public.fid(7),'reality_transactional_v1'))->>'status'
 <> 'EXACT_BUSINESS_EFFECT_NOT_APPROVED_OR_ALREADY_RESERVED_NO_REPLAY' THEN RAISE EXCEPTION 'SECOND_RESERVATION_ACCEPTED'; END IF;
 BEGIN
  UPDATE reality_internal.owner_business_original_effect_approvals_v1 SET provider_attempt_scope=NULL,provider_reservation_binding=NULL WHERE packet_id=public.fid(5);
  RAISE EXCEPTION 'TEST_RESERVATION_ERASURE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'ORIGINAL_PROVIDER_RESERVATION_IMMUTABLE' THEN RAISE; END IF; END;
END $$;
RESET ROLE;
SELECT 'ATOMIC_ORIGINAL_PROVIDER_RESERVATION_NO_REPLAY_VERIFIED' AS result;


-- Exercise the actual terminal notification trigger on the original frozen
-- reservation. The upstream authority/Continuity witnesses remain fixtures.
ALTER TABLE reality_internal.signed_worker_actual_runs_v1 ADD COLUMN worker_stage text,
 ADD COLUMN interrupted_evidence_failure_v1 jsonb;
CREATE TABLE reality_internal.governed_execution_wake_outbox_v1(
 approval_id uuid,wake_state text,dispatch_lease_expires_at timestamptz,next_attempt_at timestamptz,dispatch_fence bigint,updated_at timestamptz);
CREATE TABLE reality_internal.governed_execution_wake_events_v1(approval_id uuid,dispatch_fence bigint,wake_state text,detail jsonb);
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(
 incident_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),owner_id uuid NOT NULL,shift_id uuid NOT NULL,
 kind text NOT NULL,evidence_key text NOT NULL,evidence_sha256 text NOT NULL,error_summary text NOT NULL,
 source_evidence jsonb,source_claim_id uuid,phase text NOT NULL,first_detected_at timestamptz NOT NULL,
 last_observed_at timestamptz NOT NULL,observation_count int NOT NULL,investigation_attempts int NOT NULL,
 investigation_failure_history jsonb NOT NULL,repair_executed boolean NOT NULL,
 installation_authorized boolean NOT NULL,production_changed boolean NOT NULL,
 UNIQUE(owner_id,shift_id,kind,evidence_key));
-- The pre-existing trigger is replaced by the candidate, not duplicated.
CREATE FUNCTION reality_internal.on_final_loop_governed_wake_v1() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$BEGIN RETURN NEW; END $$;
CREATE TRIGGER final_loop_completed_investigation_wake_v1 AFTER UPDATE OF status
 ON reality_internal.signed_worker_actual_runs_v1 FOR EACH ROW
 WHEN (OLD.status='STARTED' AND NEW.status='COMPLETED')
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
\ir ../sql/reality-final-loop-provider-reservation-incident-v1.sql
-- Verify watchdog recovery of a missing acknowledgement, then roll back only
-- this disposable subcase to exercise explicit terminal failure separately.
DO $$
DECLARE r record; p record; i record; detail jsonb; expired_at timestamptz;
BEGIN
 BEGIN
  IF reality_internal.reconcile_expired_provider_worker_v1(public.fid(17),clock_timestamp()-interval '1 minute',clock_timestamp()+interval '1 minute',NULL)<>0
  THEN RAISE EXCEPTION 'LIVE_LEASE_RECONCILED'; END IF;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1
   SET lease_expires_at=clock_timestamp() WHERE claim_id=public.fid(17);
  PERFORM reality_internal.watch_governed_wake_outbox_v1();
  SELECT * INTO r FROM reality_internal.signed_worker_actual_runs_v1 WHERE run_id=public.fid(7);
  SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=public.fid(5);
  SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE source_claim_id=p.packet_id;
  detail:=r.interrupted_evidence_failure_v1;
  IF r.status IS DISTINCT FROM 'FAILED' OR detail->>'reason' IS DISTINCT FROM 'SIGNED_PROVIDER_WORKER_LEASE_EXPIRED_ACKNOWLEDGEMENT_MISSING'
   OR detail->>'lease_claim_id' IS DISTINCT FROM public.fid(17)::text
   OR detail->>'worker_terminal_acknowledgement_observed' IS DISTINCT FROM 'false'
   OR detail->>'prior_attempt_cannot_commit' IS DISTINCT FROM 'false'
   OR detail->>'provider_nonexecution_verified' IS DISTINCT FROM 'false'
   OR detail->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((detail-'receipt_sha256')::text,'UTF8')),'hex')
   OR i.source_evidence->'publisher_interruption_evidence' IS DISTINCT FROM detail
   OR i.source_evidence->>'new_attempt_authorized' IS DISTINCT FROM 'false'
   OR p.authority_state IS DISTINCT FROM 'PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
  THEN RAISE EXCEPTION 'EXPIRED_PROVIDER_WORKER_RECONCILIATION_UNVERIFIED';END IF;
  PERFORM reality_internal.watch_governed_wake_outbox_v1();
  IF (SELECT count(*) FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE source_claim_id=p.packet_id)<>1
  THEN RAISE EXCEPTION 'EXPIRED_PROVIDER_INCIDENT_DUPLICATED';END IF;
  RAISE EXCEPTION 'EXPECTED_DISPOSABLE_WATCHDOG_ROLLBACK';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'EXPECTED_DISPOSABLE_WATCHDOG_ROLLBACK' THEN RAISE;END IF;END;
END $$;
SELECT 'EXACT_PROVIDER_LEASE_EXPIRY_RECONCILED_NO_EFFECT_REPLAY_VERIFIED' AS result;
GRANT SELECT,UPDATE ON reality_internal.signed_worker_actual_runs_v1 TO service_role;
SET ROLE service_role;
-- A real trigger invocation (not an operator-created incident).
UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='FAILED',
 finished_at=clock_timestamp(),worker_stage='PROVIDER_TRANSPORT_INTERRUPTED'
 WHERE run_id=public.fid(7) AND status='STARTED';
RESET ROLE;
DO $$
DECLARE i record; p record;
BEGIN
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=public.fid(5);
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE source_claim_id=p.packet_id;
 IF NOT FOUND OR i.phase IS DISTINCT FROM 'DETECTED'
 OR i.source_evidence->>'blocker_code' IS DISTINCT FROM 'FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
 OR i.source_evidence->'provider_scope' IS DISTINCT FROM p.provider_attempt_scope
 OR i.source_evidence->'provider_reservation_binding' IS DISTINCT FROM p.provider_reservation_binding
 OR i.source_evidence->>'publisher_terminal_status' IS DISTINCT FROM 'FAILED'
 OR i.source_evidence->>'provider_outcome_verified' IS DISTINCT FROM 'false'
 OR i.source_evidence->>'provider_nonexecution_verified' IS DISTINCT FROM 'false'
 OR i.source_evidence->>'new_attempt_authorized' IS DISTINCT FROM 'false'
 OR i.source_evidence->>'execution_authorized' IS DISTINCT FROM 'false'
 OR i.source_evidence->>'replay_authorized' IS DISTINCT FROM 'false'
 OR i.source_evidence->>'original_job_completed' IS DISTINCT FROM 'false'
 OR i.evidence_sha256 IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(i.source_evidence::text,'UTF8')),'hex')
 OR p.authority_state IS DISTINCT FROM 'PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 THEN RAISE EXCEPTION 'AUTOMATIC_PROVIDER_INCIDENT_MISSING_OR_AUTHORITY_CHANGED'; END IF;
 IF reality_internal.reconcile_terminal_provider_reservation_v1(public.fid(7))<>0
 OR (SELECT count(*) FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE source_claim_id=p.packet_id)<>1
 OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 WHERE run_id=public.fid(7) AND status='FAILED')
 THEN RAISE EXCEPTION 'TERMINAL_PROVIDER_INCIDENT_DUPLICATE_OR_HISTORY_LOST'; END IF;
 IF has_function_privilege('service_role','reality_internal.reconcile_terminal_provider_reservation_v1(uuid)','EXECUTE')
 OR has_function_privilege('authenticated','reality_internal.reconcile_terminal_provider_reservation_v1(uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'PROVIDER_INCIDENT_HELPER_EXPOSED'; END IF;
 -- An unrelated terminal worker cannot create an incident.
 INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,started_at,finished_at,worker_stage)
 VALUES(public.fid(10),'STARTED',clock_timestamp(),NULL,'UNRELATED_WORKER_STAGE');
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='FAILED',finished_at=clock_timestamp()
 WHERE run_id=public.fid(10);
 IF (SELECT count(*) FROM reality_internal.owner_shift_continuity_incidents_v1)<>1
 THEN RAISE EXCEPTION 'UNRELATED_TERMINAL_WORKER_CREATED_INCIDENT'; END IF;
END $$;
SELECT 'TERMINAL_PROVIDER_RESERVATION_AUTOMATIC_INCIDENT_NO_REPLAY_VERIFIED' AS result;
