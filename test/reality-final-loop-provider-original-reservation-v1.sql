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
 IF binding->'ppf_effect_expectation' IS DISTINCT FROM pg_catalog.jsonb_build_object(
    'schema','reality-frozen-provider-effect-expectation-v1',
    'expected_state','COMMITTED','expected_effect_count',1,
    'condition','EXACT_RESERVED_EFFECT_ON_APPROVED_PAYLOAD',
    'not_a_model_forecast',true)
 THEN RAISE EXCEPTION 'PROVIDER_EFFECT_EXPECTATION_NOT_FROZEN_BEFORE_EXECUTION';END IF;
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

-- A real FAILED notification and a fresh, independently bound lease still
-- cannot reacquire this consumed authorization. No external provider is used.
SET ROLE service_role;
DO $failed_retry$
DECLARE witness jsonb; refusal jsonb; before_binding jsonb; before_attempt jsonb;
BEGIN
 BEGIN
  SELECT provider_reservation_binding,provider_attempt_scope INTO STRICT before_binding,before_attempt
  FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=public.fid(5);
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp()
   WHERE claim_id=public.fid(17);
  INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1
   (claim_id,worker_key,released_at,lease_expires_at,claimed_at)
   VALUES(public.fid(96),'preview-governed-employee-shift-worker',NULL,clock_timestamp()+interval '3 minutes',clock_timestamp());
  INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,started_at,worker_stage)
   VALUES(public.fid(97),'STARTED',clock_timestamp(),'FAILED_PROVIDER_OUTCOME_RECONCILIATION');
  witness:=public.reality_record_signed_worker_release_wake_v1(public.fid(97),public.fid(1),public.fid(2),repeat('a',40),
   'fixture/qualified',ARRAY['VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'],public.fid(96),'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM');
  IF witness->>'worker_lease_id' IS DISTINCT FROM public.fid(96)::text
   THEN RAISE EXCEPTION 'SUCCESSOR_LEASE_WITNESS_MISSING'; END IF;
  refusal:=public.reality_claim_approved_business_original_effect_v1(public.fid(5),public.fid(97),'reality_transactional_v1');
  IF refusal->>'status' IS DISTINCT FROM 'EXACT_BUSINESS_EFFECT_NOT_APPROVED_OR_ALREADY_RESERVED_NO_REPLAY'
   OR refusal->>'effect_reserved' IS DISTINCT FROM 'false' OR refusal->>'execution_authorized' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1
      WHERE packet_id=public.fid(5) AND reserved_worker_run_id=public.fid(7)
      AND authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
      AND provider_reservation_binding=before_binding AND provider_attempt_scope=before_attempt)
   THEN RAISE EXCEPTION 'FAILED_PROVIDER_OUTCOME_AUTHORIZED_REPLAY'; END IF;
  RAISE EXCEPTION 'EXPECTED_DISPOSABLE_SUCCESSOR_LEASE_ROLLBACK';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM<>'EXPECTED_DISPOSABLE_SUCCESSOR_LEASE_ROLLBACK' THEN RAISE; END IF;
 END;
END $failed_retry$;
RESET ROLE;
SELECT 'FAILED_PROVIDER_OUTCOME_STAYS_UNREPLAYABLE_ACROSS_SIGNED_LEASES' AS result;



-- Actual owner execution graph with a connector source. These are disposable
-- canonical source/goal/consent witnesses, not a live provider admission.
ALTER TABLE reality_internal.governed_employee_shifts_v1
 ADD COLUMN plan_fingerprint text, ADD COLUMN planned_start_at timestamptz,
 ADD COLUMN planned_end_at timestamptz, ADD COLUMN status text;
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 owner_id uuid,shift_id uuid,plan_fingerprint text,source_scope jsonb,state text,mode text);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(
 shift_id uuid,step_index smallint,source_ref text,source_status text,state text,proof_sha256 text,proof jsonb);
ALTER TABLE reality_internal.owner_continuity_qualification_routes_v1
 ADD COLUMN intake_family text, ADD COLUMN intake_key text, ADD COLUMN last_checked_at timestamptz;
CREATE TABLE reality_internal.owner_continuous_qualification_inbox_v1(
 owner_id uuid,intake_family text,intake_key text,source_ref text,evidence_fingerprint text,
 terminal_observation boolean,last_seen_at timestamptz);
CREATE TABLE reality_internal.owner_connector_setup_requests_v1(
 owner_id uuid,provider_id text,credential_saved boolean,oauth_consent_granted boolean,provider_access_verified boolean);
CREATE TABLE public.universe_events(event_id uuid, event_kind text, epistemic_status text,
 continuity_root_id uuid,worldline_id uuid,payload jsonb,provenance jsonb,content_hash text,lineage_hash text,evidence_refs jsonb);
CREATE FUNCTION public.reality_continuity_canonical_json_v1(jsonb)
 RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT $1::text$$;
-- Legacy graph's unchanged CASE subquery requires its original table even
-- though this test selects only a connector source.
CREATE TABLE reality_internal.riley_commit_reference_triage_originals_v1(
 final_receipt_id uuid,shift_id uuid,owner_id uuid,source_ref text,source_proof_sha256 text,
 original_work_id text,phase text,execution_origin text,provider_comment_id bigint,production_changed boolean);
\ir ../sql/reality-final-loop-connector-source-graph-v1.sql
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON public.universe_events TO service_role;
SET ROLE service_role;
DO $$
DECLARE p record; goal jsonb; witness jsonb; graph jsonb; prior_digest text; source text;
BEGIN
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=public.fid(5);
 source:=p.source_ref;
 UPDATE reality_internal.governed_employee_shifts_v1 SET plan_fingerprint=public.fhash('a'),
 planned_start_at=clock_timestamp()-interval '1 minute',planned_end_at='infinity',status='RUNNING';
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES
 (p.owner_id,p.shift_id,public.fhash('a'),jsonb_build_array(jsonb_build_object('step_index',2,'source_ref',source)),
 'ACTIVE','UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS');
 INSERT INTO reality_internal.governed_employee_shift_steps_v1 VALUES(p.shift_id,2,source,'UNVERIFIED','QUEUED',NULL,NULL);
 UPDATE reality_internal.owner_continuity_qualification_routes_v1
 SET intake_family='BUSINESS_SOURCE',intake_key='exact-source',last_checked_at=clock_timestamp();
 INSERT INTO reality_internal.owner_continuous_qualification_inbox_v1 VALUES
 (p.owner_id,'BUSINESS_SOURCE','exact-source',source,p.source_epoch_fingerprint,false,clock_timestamp());
 INSERT INTO reality_internal.owner_connector_setup_requests_v1 VALUES(p.owner_id,'isolated-transactional',true,true,true);
 goal:=jsonb_build_object('principal_id',p.owner_id,'original_work_id',p.original_work_id,
 'source_ref',source,'acceptance_contract_sha256',public.fhash('b'));
 INSERT INTO public.universe_events VALUES(public.fid(20),'WORK','VERIFIED',public.fid(21),public.fid(22),
 goal,'{}',''||encode(sha256(convert_to(public.reality_continuity_canonical_json_v1(goal),'UTF8')),'hex'),
 repeat('c',64),jsonb_build_array('independent-goal-acceptance'));
 witness:=reality_internal.read_final_loop_connector_source_witness_v1(p.owner_id,p.shift_id,source,2);
 graph:=public.reality_read_owner_shift_execution_graph_v1(p.owner_id,p.shift_id);
 prior_digest:=witness->>'source_proof_sha256';
 IF witness->>'status' IS DISTINCT FROM 'EXACT_CONNECTOR_ORIGINAL_SOURCE_OBSERVED'
 OR prior_digest IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((witness->'source_witness')::text,'UTF8')),'hex')
 OR graph#>>'{jobs,0,original_kind}' IS DISTINCT FROM 'REAL_REGISTERED_BUSINESS_ORIGINAL'
 OR graph#>>'{jobs,0,original_work_id}' IS DISTINCT FROM p.original_work_id
 OR graph#>>'{jobs,0,source_proof_sha256}' IS DISTINCT FROM prior_digest
 OR graph#>>'{jobs,0,independent_source_proof_verified}' IS DISTINCT FROM 'true'
 OR graph#>>'{jobs,0,next_governed_action}' IS DISTINCT FROM 'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
 OR graph#>>'{jobs,0,provider_effect_claimed_by_graph}' IS DISTINCT FROM 'false'
 OR graph->>'original_job_completed_by_graph' IS DISTINCT FROM 'false'
 OR witness->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'CONNECTOR_SOURCE_GRAPH_PROJECTION_UNVERIFIED'; END IF;
 IF reality_internal.read_final_loop_connector_source_witness_v1(public.fid(99),p.shift_id,source,2) IS NOT NULL
 OR reality_internal.read_final_loop_connector_source_witness_v1(p.owner_id,p.shift_id,source,3) IS NOT NULL
 THEN RAISE EXCEPTION 'CROSS_SCOPE_CONNECTOR_WITNESS_ACCEPTED'; END IF;
 UPDATE reality_internal.owner_connector_setup_requests_v1 SET provider_access_verified=false;
 graph:=public.reality_read_owner_shift_execution_graph_v1(p.owner_id,p.shift_id);
 IF graph#>>'{jobs,0,independent_source_proof_verified}' IS DISTINCT FROM 'false'
 OR graph#>>'{jobs,0,original_work_id}' IS NOT NULL THEN RAISE EXCEPTION 'UNVERIFIED_CONNECTOR_ACCEPTED'; END IF;
 UPDATE reality_internal.owner_connector_setup_requests_v1 SET provider_access_verified=true;
 UPDATE public.universe_events SET content_hash=repeat('d',64);
 IF reality_internal.read_final_loop_connector_source_witness_v1(p.owner_id,p.shift_id,source,2) IS NOT NULL
 THEN RAISE EXCEPTION 'TAMPERED_GOAL_ACCEPTED'; END IF;
 UPDATE public.universe_events SET content_hash=encode(sha256(convert_to(public.reality_continuity_canonical_json_v1(goal),'UTF8')),'hex');
 UPDATE reality_internal.owner_continuous_qualification_inbox_v1 SET evidence_fingerprint=repeat('a',64);
 IF reality_internal.read_final_loop_connector_source_witness_v1(p.owner_id,p.shift_id,source,2) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_SOURCE_EPOCH_ACCEPTED'; END IF;
 UPDATE reality_internal.owner_continuous_qualification_inbox_v1 SET evidence_fingerprint=p.source_epoch_fingerprint;
 IF (reality_internal.read_final_loop_connector_source_witness_v1(p.owner_id,p.shift_id,source,2))->>'source_proof_sha256'
 IS DISTINCT FROM prior_digest THEN RAISE EXCEPTION 'SAME_SOURCE_WITNESS_IDENTITY_DRIFT'; END IF;
END $$;
RESET ROLE;
SELECT 'CONNECTOR_ORIGINAL_GRAPH_SOURCE_WITNESS_NO_AUTHORITY_VERIFIED' AS result;


-- The actual shared guard and connector predicate must require the same
-- structural worldline, exact source proof and durable qualifier receipt.
-- Only the upstream envelope is a fixture; its jobs come from the real graph.
ALTER TABLE public.universe_events ADD COLUMN parent_event_id uuid,
 ADD COLUMN created_at timestamptz DEFAULT clock_timestamp();
ALTER TABLE reality_internal.owner_continuity_qualification_routes_v1
 ADD COLUMN reconciliation_snapshot jsonb,ADD COLUMN reconciliation_receipt_sha256 text,
 ADD COLUMN reconciliation_next_action text,ADD COLUMN reconciliation_checked_at timestamptz;
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,outcome text);
CREATE TABLE reality_internal.governed_employee_original_claims_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text);
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(p_shift uuid)
 RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('schema','reality-final-loop-canonical-proof-readback-v1',
 'status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING','owner_id',public.fid(1),
 'shift_id',p_shift,'continuity_root_id',public.fid(3),'continuity_head_sha256',public.fhash('d'),
 'frozen_shift_scope_sha256',public.fhash('f'),'revision',7,
 'read_only',true,'independent_owner_scope_verified',true,'execution_authorized',false,
 'installation_authorized',false,'original_job_completed',false,'production_changed',false,
 'jobs',public.reality_read_owner_shift_execution_graph_v1(public.fid(1),p_shift)->'jobs')
 $$;
\ir ../sql/reality-final-loop-connector-continuity-qualification-v1.sql
\ir ../sql/reality-final-loop-connector-qualifier-reconciliation-v1.sql
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
DO $$
DECLARE p record; w jsonb; j jsonb; body jsonb; basic jsonb; s jsonb; g jsonb; digest text;
BEGIN
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=public.fid(5);
 w:=reality_internal.read_final_loop_connector_source_witness_v1(p.owner_id,p.shift_id,p.source_ref,2);
 j:=public.reality_read_owner_shift_execution_graph_v1(p.owner_id,p.shift_id)#>'{jobs,0}';
 basic:=jsonb_build_object('owner_id',p.owner_id,'shift_id',p.shift_id);
 INSERT INTO public.universe_events(event_id,event_kind,epistemic_status,continuity_root_id,worldline_id,payload,provenance,content_hash,lineage_hash,evidence_refs,parent_event_id)
 VALUES
 (public.fid(30),'RAW_SIGNAL','OBSERVED',public.fid(3),public.fid(31),basic,'{}',repeat('a',64),repeat('a',64),'[]',NULL),
 (public.fid(32),'VERIFICATION','VERIFIED',public.fid(3),public.fid(31),basic,'{}',repeat('b',64),repeat('b',64),'["evidence"]',public.fid(30)),
 (public.fid(33),'AUTHORITY','VERIFIED',public.fid(3),public.fid(31),basic,'{}',repeat('c',64),repeat('c',64),'["authority"]',public.fid(32));
 IF reality_internal.read_connector_continuity_qualification_v1(p.owner_id,p.shift_id,public.fid(3),public.fhash('d'),7,j) IS NOT NULL
 THEN RAISE EXCEPTION 'GOAL_WITHOUT_SHIFT_WORK_LINK_ACCEPTED'; END IF;
 body:=basic||jsonb_build_object('original_work_id',p.original_work_id,'original_source_ref',p.source_ref,
 'source_proof_sha256',w->>'source_proof_sha256','acceptance_contract_sha256',w#>>'{source_witness,acceptance_contract_sha256}',
 'goal_event_id',w#>>'{source_witness,goal_event_id}','original_job_completed',false,
 'next_external_action_authorized_by_classification',false);
 INSERT INTO public.universe_events(event_id,event_kind,epistemic_status,continuity_root_id,worldline_id,payload,provenance,content_hash,lineage_hash,evidence_refs,parent_event_id)
 VALUES(public.fid(34),'WORK','VERIFIED',public.fid(3),public.fid(31),body,
 jsonb_build_object('authoritative_source','service_role_existing_signed_shift','continuity_spine',jsonb_build_object('prior_lineage_hash',repeat('c',64))),
 encode(sha256(convert_to(public.reality_continuity_canonical_json_v1(body),'UTF8')),'hex'),repeat('d',64),
 jsonb_build_array(w->>'source_proof_sha256',w#>>'{source_witness,goal_content_sha256}'),public.fid(33));
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_HANDOFF_PROOF_GAP' THEN RAISE EXCEPTION 'MISSING_QUALIFIER_ACCEPTED'; END IF;
 IF reality_internal.reconcile_connector_qualification_proofs_v1(p.shift_id)<>1 THEN RAISE EXCEPTION 'CONNECTOR_QUALIFIER_NOT_RECORDED';END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g#>>'{obligations,0,next_qualified_action}' IS DISTINCT FROM 'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
 OR g#>>'{obligations,0,qualifier_digest_verified}' IS DISTINCT FROM 'true'
 OR g#>>'{obligations,0,original_work_universe_event_verified}' IS DISTINCT FROM 'true'
 OR g#>>'{obligations,0,original_claim_admitted}' IS DISTINCT FROM 'false'
 OR g#>>'{obligations,0,execution_permitted_by_handoff}' IS DISTINCT FROM 'false'
 OR g#>>'{obligations,0,provider_outcome_verified}' IS DISTINCT FROM 'false'
 OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'CONNECTOR_GUARD_QUALIFICATION_FAILED %',g; END IF;
 digest:=g#>>'{obligations,0,qualifier_receipt_sha256}';
 IF reality_internal.reconcile_connector_qualification_proofs_v1(p.shift_id)<>0
 THEN RAISE EXCEPTION 'UNCHANGED_QUALIFIER_REWRITTEN';END IF;
 UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_receipt_sha256=public.fhash('9');
 IF public.reality_read_final_loop_shared_continuity_guard_v1(p.shift_id)->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_HANDOFF_PROOF_GAP'
 THEN RAISE EXCEPTION 'TAMPERED_QUALIFIER_ACCEPTED';END IF;
 UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_receipt_sha256=digest;
 UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET worker_lease_id=public.fid(99) WHERE worker_run_id=p.reserved_worker_run_id;
 IF public.reality_read_final_loop_shared_continuity_guard_v1(p.shift_id)->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_HANDOFF_PROOF_GAP'
 THEN RAISE EXCEPTION 'WRONG_RESERVATION_LEASE_ACCEPTED';END IF;
 UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET worker_lease_id=public.fid(17) WHERE worker_run_id=p.reserved_worker_run_id;
 UPDATE public.universe_events SET parent_event_id=public.fid(98) WHERE event_id=public.fid(34);
 IF public.reality_read_final_loop_shared_continuity_guard_v1(p.shift_id)->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_FIRST_SIGNAL_OR_WORLDLINE_UNVERIFIED'
 THEN RAISE EXCEPTION 'BROKEN_STRUCTURAL_WORLDLINE_ACCEPTED';END IF;
 UPDATE public.universe_events SET parent_event_id=public.fid(33) WHERE event_id=public.fid(34);
 IF public.reality_read_final_loop_shared_continuity_guard_v1(p.shift_id)->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 THEN RAISE EXCEPTION 'RESTORED_EXACT_PROOF_REJECTED';END IF;
END $$;
SELECT 'CONNECTOR_SHARED_CONTINUITY_DOMAIN_QUALIFICATION_NO_AUTHORITY_VERIFIED' AS result;


-- Readback of the actual trigger-created incident, not a synthetic suspension.
CREATE TABLE reality_internal.shift_continuity_independent_reviews_v1(incident_id uuid);
DO $$
DECLARE p record; i record; r jsonb; body jsonb; old_hash text; old_source jsonb;
BEGIN
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=public.fid(5);
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE source_claim_id=p.packet_id;
 -- A terminal worker with a still-live lease is not dispatchable.
 IF reality_internal.read_final_loop_reserved_provider_investigation_v1(
  p.owner_id,p.shift_id,p.original_work_id,p.source_ref,public.fhash('d'),7) IS NOT NULL
 THEN RAISE EXCEPTION 'LIVE_PUBLISHER_LEASE_ACCEPTED_FOR_INVESTIGATION';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET lease_expires_at=clock_timestamp() WHERE claim_id=public.fid(17);
 r:=reality_internal.read_final_loop_reserved_provider_investigation_v1(
  p.owner_id,p.shift_id,p.original_work_id,p.source_ref,public.fhash('d'),7);
 IF r->>'status' IS DISTINCT FROM 'EXACT_RESERVED_PROVIDER_INVESTIGATION_EVIDENCE_VERIFIED'
 OR r->>'incident_id' IS DISTINCT FROM i.incident_id::text
 OR r->'provider_scope' IS DISTINCT FROM p.provider_attempt_scope
 OR r->>'provider_outcome_verified' IS DISTINCT FROM 'false'
 OR r->>'provider_nonexecution_verified' IS DISTINCT FROM 'false'
 OR r->>'new_attempt_authorized' IS DISTINCT FROM 'false'
 OR r->>'execution_authorized' IS DISTINCT FROM 'false'
 OR r->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((r-'status'-'receipt_sha256')::text,'UTF8')),'hex')
 THEN RAISE EXCEPTION 'EXACT_RESERVED_INVESTIGATION_PROOF_MISSING %',r; END IF;
 IF reality_internal.read_final_loop_reserved_provider_investigation_v1(
  p.owner_id,p.shift_id,p.original_work_id,p.source_ref,public.fhash('d'),8) IS NOT NULL
 OR reality_internal.read_final_loop_reserved_provider_investigation_v1(
  public.fid(99),p.shift_id,p.original_work_id,p.source_ref,public.fhash('d'),7) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_SCOPE_INVESTIGATION_PROOF_ACCEPTED';END IF;
 old_hash:=i.evidence_sha256;old_source:=i.source_evidence;
 -- Even a recomputed hash cannot make an unobserved outcome into a fact.
 body:=jsonb_set(old_source,'{provider_nonexecution_verified}','true'::jsonb);
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET source_evidence=body,
 evidence_sha256='sha256:'||encode(sha256(convert_to(body::text,'UTF8')),'hex') WHERE incident_id=i.incident_id;
 IF reality_internal.read_final_loop_reserved_provider_investigation_v1(
  p.owner_id,p.shift_id,p.original_work_id,p.source_ref,public.fhash('d'),7) IS NOT NULL
 THEN RAISE EXCEPTION 'FORGED_NONEXECUTION_INCIDENT_ACCEPTED';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET source_evidence=old_source,evidence_sha256=old_hash WHERE incident_id=i.incident_id;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET phase='INVESTIGATION_CLAIMED',investigation_attempts=1 WHERE incident_id=i.incident_id;
 IF reality_internal.read_final_loop_reserved_provider_investigation_v1(
  p.owner_id,p.shift_id,p.original_work_id,p.source_ref,public.fhash('d'),7) IS NOT NULL
 THEN RAISE EXCEPTION 'DUPLICATE_INVESTIGATION_ELIGIBILITY_ACCEPTED';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET phase='DETECTED',investigation_attempts=0 WHERE incident_id=i.incident_id;
 IF reality_internal.read_final_loop_reserved_provider_investigation_v1(
  p.owner_id,p.shift_id,p.original_work_id,p.source_ref,public.fhash('d'),7) IS DISTINCT FROM r
 THEN RAISE EXCEPTION 'SAME_RESERVATION_INVESTIGATION_PROOF_DRIFT';END IF;
END $$;
SELECT 'EXACT_RESERVED_PROVIDER_INVESTIGATION_ELIGIBILITY_NO_REPLAY_VERIFIED' AS result;


-- Exercise the actual existing notifier, one-use signed receiver, investigator
-- claim/receipt and distinct reviewer event. The network queue is deliberately
-- replaced with a disposable SQL stub. No live provider call, grant or effect.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN approval_receipt_sha256 text,
 ADD COLUMN independent_isolation_proof_sha256 text,ADD COLUMN provider_alias_observed_at timestamptz,
 ADD COLUMN provider_alias_observed_deployment_id text,ADD COLUMN scheduled_alias text;
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1 ADD COLUMN governed_start_requested_at timestamptz,
 ADD COLUMN governed_start_request_id bigint,ADD COLUMN governed_start_queued_at timestamptz,
 ADD COLUMN governed_start_nonce uuid,ADD COLUMN governed_start_worker_run_id uuid;
ALTER TABLE reality_internal.governed_preview_shift_worker_leases_v1 ADD COLUMN next_wake_at timestamptz;
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 ADD COLUMN qualified_job_id uuid,
 ADD COLUMN investigation_lease_id uuid,ADD COLUMN investigation_claimed_at timestamptz,
 ADD COLUMN investigated_at timestamptz,ADD COLUMN assigned_employee text,ADD COLUMN assigned_function_id text,
 ADD COLUMN independent_reviewer text,ADD COLUMN reviewer_function_id text,ADD COLUMN diagnosis text,
 ADD COLUMN proposed_upgrade text,ADD COLUMN independent_test_requirement text,ADD COLUMN limitations text,
 ADD COLUMN model_response_id text,ADD COLUMN investigation_receipt_sha256 text;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1 ADD COLUMN owner_id uuid,ADD COLUMN shift_id uuid,
 ADD COLUMN qualified_job_id uuid,ADD COLUMN claim_id uuid,ADD COLUMN worker_run_id uuid,ADD COLUMN reviewer text,
 ADD COLUMN reviewer_function_id text,ADD COLUMN source_ref text,ADD COLUMN previously_reviewed_sha256 text,
 ADD COLUMN investigation_receipt_sha256 text,ADD COLUMN original_work_id text,ADD COLUMN continuity_head_sha256 text,
 ADD COLUMN review_event_id uuid,ADD COLUMN frozen_source_head_sha text,ADD COLUMN provider_review_scope jsonb,
 ADD COLUMN claimed_at timestamptz DEFAULT clock_timestamp(),ADD COLUMN status text DEFAULT 'REVIEW_CLAIMED';
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 shift_id uuid,owner_id uuid,original_work_id text,source_ref text,condition_kind text,
 subscribed_receipt_sha256 text,continuity_head_sha256 text,continuity_revision bigint,next_qualified_action text,
 unresolved_proof_gates jsonb,proposed_transition text,state text,
 UNIQUE(shift_id,original_work_id,condition_kind),
 CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION','VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE')));
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),shift_id uuid,owner_id uuid,original_work_id text,source_ref text,signal_kind text,
 source_receipt_sha256 text,previous_receipt_sha256 text,event_causality_sha256 text UNIQUE,continuity_head_sha256 text,
 continuity_revision bigint,signal_next_action text,state text DEFAULT 'SHADOW_PENDING',observed_at timestamptz,
 created_at timestamptz DEFAULT clock_timestamp(),governed_wake_requested_at timestamptz,governed_wake_request_id bigint,
 governed_wake_queued_at timestamptz,governed_wake_nonce uuid,governed_wake_worker_run_id uuid,
 release_continuation_claim_id uuid,ledger_return_condition_sha256 text,parent_continuation_stage text,
 CONSTRAINT final_loop_resume_events_v1_signal_kind_check CHECK(signal_kind IN
 ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION','VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE')));
ALTER TABLE reality_internal.final_loop_resume_conditions_v1 ADD CONSTRAINT final_loop_resume_conditions_v1_source_ref_check
 CHECK(source_ref~'^https://github[.]com/[^/]+/[^/]+/(pull|issues)/[1-9][0-9]*$');
CREATE UNIQUE INDEX final_loop_release_continuation_once_v1
 ON reality_internal.final_loop_resume_events_v1(release_continuation_claim_id,continuity_revision)
 WHERE release_continuation_claim_id IS NOT NULL AND ledger_return_condition_sha256 IS NULL
 AND parent_continuation_stage IS NULL AND signal_kind NOT IN ('VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE')
 AND NOT (signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND state='SHADOW_STALE');
CREATE TABLE reality_internal.owner_maintenance_independent_case_ci_v1(owner_id uuid,shift_id uuid,source_ref text,
 case_specific_ci_receipt_sha256 text,source_epoch_frozen_red_verified boolean,code_correction_green_verified boolean,
 original_customer_job_completed boolean,artifact_installation_authorized boolean,production_changed boolean);
-- Legacy domain branches retain their separate regression suites.
CREATE FUNCTION reality_internal.read_final_loop_parent_continuation_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION reality_internal.read_final_loop_verified_suspension_v1(uuid,uuid,text,text,text,bigint) RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION reality_internal.read_final_loop_verified_investigation_v1(uuid,uuid,text,text,text,bigint) RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION reality_internal.read_final_loop_verified_terminal_review_v1(uuid,uuid,text,text,text,bigint) RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION reality_internal.final_loop_release_successor_matches_v1(uuid,uuid,uuid,text,text,text,bigint) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
CREATE FUNCTION reality_internal.read_final_loop_ledger_return_condition_v1(uuid,uuid,uuid,uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION reality_internal.try_staged_parent_integration_recovery_v1(uuid,uuid) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
CREATE FUNCTION reality_internal.stage_final_loop_independent_investigation_review_v1(uuid) RETURNS uuid LANGUAGE sql AS $$SELECT NULL::uuid$$;
CREATE SCHEMA vault;
CREATE TABLE vault.decrypted_secrets(name text,decrypted_secret text);
INSERT INTO vault.decrypted_secrets VALUES
 ('reality_riley_preview_worker_token_20261107',repeat('a',64)),('reality_riley_preview_vercel_bypass_20261107','fixture-only-bypass');
CREATE SCHEMA net;
CREATE TABLE net.fixture_queued_wakes(id bigint GENERATED ALWAYS AS IDENTITY,event_id uuid,nonce uuid,kind text,release_sha text);
CREATE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer) RETURNS bigint
 LANGUAGE plpgsql AS $$
 DECLARE req bigint;BEGIN
 IF url<>'https://reality-signed-worker-maloney2323-5310s-projects.vercel.app/api/reality/governed-employee-shift-worker'
 OR body<>'{}'::jsonb OR headers->>'x-reality-governed-wake-kind'<>'RESUME'
 OR timeout_milliseconds<>45000 THEN RAISE EXCEPTION 'UNEXPECTED_TRANSPORT_SCOPE';END IF;
 INSERT INTO net.fixture_queued_wakes(event_id,nonce,kind,release_sha) VALUES(
 (headers->>'x-reality-governed-event-id')::uuid,(headers->>'x-reality-governed-wake-nonce')::uuid,
 headers->>'x-reality-governed-wake-kind',headers->>'x-reality-governed-release-sha') RETURNING id INTO req;
 RETURN req;END $$;
\ir ../sql/reality-final-loop-reserved-provider-investigation-dispatch-v1.sql
\ir ../sql/reality-final-loop-provider-review-claim-v1.sql
CREATE TRIGGER fixture_existing_event_notifier AFTER INSERT ON reality_internal.final_loop_resume_events_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();

-- Existing investigation receipt writer, exact installed contract for this isolated test.
CREATE OR REPLACE FUNCTION public.reality_record_shift_continuity_investigation_v1(p_owner_id uuid, p_shift_id uuid, p_incident_id uuid, p_lease_id uuid, p_evidence_sha256 text, p_function_id text, p_employee text, p_reviewer_function_id text, p_reviewer text, p_diagnosis text, p_proposed_upgrade text, p_independent_test_requirement text, p_limitations text, p_model_response_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare i reality_internal.owner_shift_continuity_incidents_v1%rowtype;
 proof jsonb;hash text;
begin
 if current_user<>'service_role' or
  p_owner_id is null or p_shift_id is null or
  p_incident_id is null or p_lease_id is null or
  p_evidence_sha256 !~ '^sha256:[a-f0-9]{64}$' or
  p_function_id !~ '^[a-z][a-z0-9_]{2,95}$' or
  p_reviewer_function_id !~ '^[a-z][a-z0-9_]{2,95}$' or
  p_function_id=p_reviewer_function_id or
  length(trim(coalesce(p_employee,''))) not between 2 and 100 or
  length(trim(coalesce(p_reviewer,''))) not between 2 and 100 or
  p_employee=p_reviewer or
  length(trim(coalesce(p_diagnosis,''))) not between 30 and 1500 or
  length(trim(coalesce(p_proposed_upgrade,''))) not between 30 and 1600 or
  length(trim(coalesce(p_independent_test_requirement,''))) not between 30 and 1600 or
  length(trim(coalesce(p_limitations,''))) not between 20 and 1200 or
  p_model_response_id !~ '^resp_[A-Za-z0-9_-]{4,160}$'
 then raise exception 'CONTINUITY_INVESTIGATION_EXACT_SOURCE_PROOF_REQUIRED';end if;
 select * into i from reality_internal.owner_shift_continuity_incidents_v1
 where incident_id=p_incident_id and owner_id=p_owner_id
  and shift_id=p_shift_id and investigation_lease_id=p_lease_id
  and evidence_sha256=p_evidence_sha256 and phase='INVESTIGATION_CLAIMED'
 for update;
 if not found then raise exception 'CONTINUITY_INCIDENT_CLAIM_STALE';end if;
 proof:=pg_catalog.jsonb_build_object(
  'owner_id',i.owner_id,'incident_id',i.incident_id,
  'evidence_sha256',i.evidence_sha256,
  'model_response_id',p_model_response_id,
  'assigned_employee',p_employee,'reviewer',p_reviewer,
  'diagnosis',p_diagnosis,'proposed_upgrade',p_proposed_upgrade,
  'required_independent_test',p_independent_test_requirement,
  'limitations',p_limitations,
  'new_original_jobs_created',0,'installation_authorized',false);
 hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(proof::text,'UTF8')),'hex');
 update reality_internal.owner_shift_continuity_incidents_v1
 set phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',
  assigned_employee=p_employee,assigned_function_id=p_function_id,
  independent_reviewer=p_reviewer,reviewer_function_id=p_reviewer_function_id,
  diagnosis=p_diagnosis,proposed_upgrade=p_proposed_upgrade,
  independent_test_requirement=p_independent_test_requirement,
  limitations=p_limitations,model_response_id=p_model_response_id,
  investigation_receipt_sha256=hash,investigated_at=clock_timestamp()
 where incident_id=i.incident_id and phase='INVESTIGATION_CLAIMED'
 returning * into i;
 return pg_catalog.jsonb_build_object(
  'status','SHIFT_CONTINUITY_INVESTIGATION_RECORDED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,
  'assigned_employee',i.assigned_employee,
  'independent_reviewer',i.independent_reviewer,
  'investigation_receipt_sha256',i.investigation_receipt_sha256,
  'independent_repair_verified',false,
  'new_original_jobs_created',0,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
end $function$
;

GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
-- The release witness is the disposable independently-qualified fixture.
UPDATE reality_internal.governed_worker_release_approvals_v1 a SET
 approval_receipt_sha256=public.fhash('a'),independent_isolation_proof_sha256=public.fhash('b'),
 provider_alias_observed_at=clock_timestamp(),provider_alias_observed_deployment_id='fixture-deployment',
 scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app',
 runtime_scope=runtime_scope||jsonb_build_object(
 'target_deployment_id','fixture-deployment','exact_runtime_database_contract_verified',true,
 'independent_gateway_ci_verified',true,'independent_qualification_branch_verified',true,
 'independent_transport_proof_sha256',public.fhash('c'),'child_execution_enabled',false,'parent_delivery_enabled',false,
 'production_changed',false,'source_ref',p.source_ref,'original_work_id',p.original_work_id,
 'plan_fingerprint',public.fhash('a'),'continuity_head_sha256',public.fhash('d'),'continuity_revision',7)
 FROM reality_internal.owner_business_original_effect_approvals_v1 p WHERE a.claim_id=public.fid(8) AND p.packet_id=public.fid(5);
-- The existing watchdog drives the broker; no event/nonce is inserted by the test operator.
DO $$BEGIN
 PERFORM reality_internal.watch_governed_wake_outbox_v1();
 IF (SELECT count(*) FROM net.fixture_queued_wakes)<>1 OR
 NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e JOIN net.fixture_queued_wakes q
 ON q.event_id=e.event_id AND q.nonce=e.governed_wake_nonce
 WHERE e.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND e.governed_wake_request_id=q.id
 AND e.state='SHADOW_PENDING') THEN RAISE EXCEPTION 'WATCHDOG_PROVIDER_INVESTIGATION_NOT_QUEUED';END IF;
 PERFORM reality_internal.watch_governed_wake_outbox_v1();
 IF (SELECT count(*) FROM net.fixture_queued_wakes)<>1 THEN RAISE EXCEPTION 'DUPLICATE_PROVIDER_WAKE';END IF;
END $$;
-- Simulate a signed receiver starting in the isolated fixture.
UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET claim_id=public.fid(18),
 claimed_at=clock_timestamp(),lease_expires_at=clock_timestamp()+interval '3 minutes',released_at=NULL;
INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,started_at,worker_stage)
 VALUES(public.fid(40),'STARTED',clock_timestamp(),'EXACT_VERIFIED_SUSPENSION_INVESTIGATION');
UPDATE reality_internal.governed_employee_shift_worker_pulses_v1 SET last_worker_status='WAKE_RECEIVED',last_worker_seen_at=clock_timestamp();
SET ROLE service_role;
DO $$
DECLARE e record; c jsonb; i jsonb; receipt jsonb; observed jsonb;
BEGIN
 SELECT * INTO e FROM reality_internal.final_loop_resume_events_v1 WHERE signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION';
 c:=public.reality_claim_canonical_governed_wake_v1(e.owner_id,e.shift_id,public.fhash('a'),e.event_id,public.fid(99),'RESUME',
 repeat('a',40),public.fid(40),public.fid(18));
 IF c->>'status' IS DISTINCT FROM 'CANONICAL_GOVERNED_WAKE_MISSING_STALE_OR_CONSUMED' THEN RAISE EXCEPTION 'WRONG_NONCE_ACCEPTED %',c;END IF;
 c:=public.reality_claim_canonical_governed_wake_v1(e.owner_id,e.shift_id,public.fhash('a'),e.event_id,e.governed_wake_nonce,'RESUME',
 repeat('a',40),public.fid(40),public.fid(18));
 IF c->>'status' IS DISTINCT FROM 'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'
 OR c->>'investigation_only' IS DISTINCT FROM 'true' OR c->>'reserved_provider_investigation' IS DISTINCT FROM 'true'
 OR c->>'execution_authorized' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'CANONICAL_INVESTIGATION_WAKE_UNVERIFIED %',c;END IF;
 c:=public.reality_claim_canonical_governed_wake_v1(e.owner_id,e.shift_id,public.fhash('a'),e.event_id,e.governed_wake_nonce,'RESUME',
 repeat('a',40),public.fid(40),public.fid(18));
 IF c->>'status' IS DISTINCT FROM 'CANONICAL_GOVERNED_WAKE_MISSING_STALE_OR_CONSUMED' THEN RAISE EXCEPTION 'NONCE_REUSED';END IF;
 PERFORM public.reality_record_signed_worker_release_wake_v1(public.fid(40),e.owner_id,e.shift_id,repeat('a',40),'fixture/qualified',
 ARRAY['VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'],public.fid(18),'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM');
 i:=public.reality_claim_next_shift_continuity_investigation_v1(e.shift_id,public.fid(40),e.event_id);
 IF i->>'status' IS DISTINCT FROM 'SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED'
 OR i#>>'{source_evidence,provider_state}' IS DISTINCT FROM 'RESERVED_OUTCOME_UNRESOLVED'
 OR i#>>'{source_evidence,provider_nonexecution_verified}' IS DISTINCT FROM 'false'
 OR i->>'execution_authorized' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'EXACT_INVESTIGATION_INCIDENT_NOT_CLAIMED %',i;END IF;
 BEGIN
  PERFORM public.reality_claim_next_shift_continuity_investigation_v1(e.shift_id,public.fid(40),e.event_id);
  RAISE EXCEPTION 'DUPLICATE_INCIDENT_CLAIM_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'RESERVED_PROVIDER_INVESTIGATION_PROOF_CHANGED' THEN RAISE; END IF;END;
 receipt:=public.reality_record_shift_continuity_investigation_v1(e.owner_id,e.shift_id,(i->>'incident_id')::uuid,(i->>'lease_id')::uuid,
 i->>'evidence_sha256','investigator','Investigator','reviewer','Reviewer',
 'The reserved operation remains unresolved; no effect is independently observed.',
 'Read the provider state independently using the frozen scope and the pinned signing key.',
 'Independently verify the signed observation and preserve the original reservation.',
 'An investigation is not authority or proof of nonexecution.','resp_fixture_investigation');
 observed:=public.reality_observe_final_loop_suspension_investigation_v1(e.shift_id,e.event_id,public.fid(40),
 (i->>'incident_id')::uuid,receipt->>'investigation_receipt_sha256');
 IF observed->>'status' IS DISTINCT FROM 'SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK'
 OR observed->>'new_attempt_authorized' IS DISTINCT FROM 'false' OR observed->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'INVESTIGATION_RETURN_NOT_OBSERVED %',observed;END IF;
END $$;
RESET ROLE;
DO $$BEGIN
 PERFORM reality_internal.watch_governed_wake_outbox_v1();
 IF (SELECT count(*) FROM net.fixture_queued_wakes)<>1 THEN RAISE EXCEPTION 'PREMATURE_REVIEW_WAKE';END IF;
END $$;
SET ROLE service_role;
UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp(),
 worker_stage='SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION' WHERE run_id=public.fid(40);
UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp(),lease_expires_at=clock_timestamp()
 WHERE claim_id=public.fid(18);
RESET ROLE;
DO $$BEGIN
 PERFORM reality_internal.watch_governed_wake_outbox_v1();
 IF (SELECT count(*) FROM net.fixture_queued_wakes)<>2 OR
 NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e JOIN net.fixture_queued_wakes q
 ON q.event_id=e.event_id AND q.nonce=e.governed_wake_nonce WHERE e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
 AND e.state='SHADOW_PENDING' AND e.governed_wake_request_id=q.id)
 THEN RAISE EXCEPTION 'DISTINCT_INDEPENDENT_REVIEW_NOT_QUEUED';END IF;
 PERFORM reality_internal.watch_governed_wake_outbox_v1();
 IF (SELECT count(*) FROM net.fixture_queued_wakes)<>2 THEN RAISE EXCEPTION 'DUPLICATE_REVIEW_WAKE';END IF;
END $$;
UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET claim_id=public.fid(19),claimed_at=clock_timestamp(),
 lease_expires_at=clock_timestamp()+interval '3 minutes',released_at=NULL;
INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,started_at,worker_stage)
 VALUES(public.fid(41),'STARTED',clock_timestamp(),'EXACT_INDEPENDENT_INVESTIGATION_REVIEW');
UPDATE reality_internal.governed_employee_shift_worker_pulses_v1 SET last_worker_status='WAKE_RECEIVED',last_worker_seen_at=clock_timestamp();
SET ROLE service_role;
DO $$
DECLARE e record; c jsonb; review jsonb;
BEGIN
 SELECT * INTO e FROM reality_internal.final_loop_resume_events_v1 WHERE signal_kind='VERIFIED_INVESTIGATION_REVIEW';
 c:=public.reality_claim_canonical_governed_wake_v1(e.owner_id,e.shift_id,public.fhash('a'),e.event_id,e.governed_wake_nonce,'RESUME',
 repeat('a',40),public.fid(41),public.fid(19));
 IF c->>'status' IS DISTINCT FROM 'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'
 OR c->>'independent_review_only' IS DISTINCT FROM 'true' OR c->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'INDEPENDENT_REVIEW_WAKE_UNVERIFIED %',c;END IF;
 PERFORM public.reality_record_signed_worker_release_wake_v1(public.fid(41),e.owner_id,e.shift_id,repeat('a',40),'fixture/qualified',
 ARRAY['VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'],public.fid(19),'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM');
 review:=public.reality_claim_shift_continuity_independent_review_v1(e.shift_id,public.fid(41),e.event_id);
 IF review->>'status' IS DISTINCT FROM 'SIGNED_CONTINUITY_PROVIDER_REVIEW_CLAIMED'
 OR review->>'worker_run_id' IS DISTINCT FROM public.fid(41)::text
 OR review->>'publisher_worker_run_id' IS DISTINCT FROM public.fid(7)::text
 OR review->>'new_attempt_authorized' IS DISTINCT FROM 'false' OR review->>'execution_authorized' IS DISTINCT FROM 'false'
 OR review->>'original_job_completed' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'GENERIC_REVIEW_CLAIM_MISSING %',review;END IF;
END $$;
RESET ROLE;
DO $$BEGIN
 IF (SELECT count(*) FROM reality_internal.owner_shift_continuity_incidents_v1)<>1
 OR (SELECT count(*) FROM reality_internal.shift_continuity_independent_reviews_v1)<>1
 OR (SELECT count(*) FROM net.fixture_queued_wakes)<>2
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=public.fid(5)
 AND authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY')
 THEN RAISE EXCEPTION 'BROKER_DUPLICATED_INCIDENT_OR_CHANGED_AUTHORITY';END IF;
END $$;
SELECT 'AUTOMATIC_PROVIDER_INVESTIGATION_AND_DISTINCT_REVIEW_BROKER_CLAIM_NO_REPLAY_VERIFIED' AS result;
