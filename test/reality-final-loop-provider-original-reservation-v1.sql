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
 claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(
 run_id uuid PRIMARY KEY,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid,owner_id uuid,shift_id uuid,operating_lane text,release_claim_id uuid,running_release_sha text,release_receipt_sha256 text);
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
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(public.fid(7),'preview-governed-employee-shift-worker',NULL,clock_timestamp()+interval '3 minutes');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(public.fid(7),'STARTED',NULL,clock_timestamp());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(public.fid(7),public.fid(1),public.fid(2),'NORMAL_SIGNED_SHIFT',public.fid(8),repeat('a',40),public.fhash('e'));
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
  PERFORM public.reality_claim_approved_business_original_effect_v1(public.fid(5),public.fid(7),'reality_transactional_v1');
  RAISE EXCEPTION 'TEST_CROSS_OWNER_RELEASE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'EXACT_PROVIDER_SIGNED_RELEASE_REQUIRED' THEN RAISE; END IF; END;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1
 WHERE packet_id=public.fid(5) AND authority_state='APPROVED_ONE_USE_NOT_EXECUTED' AND provider_attempt_scope IS NULL)
 THEN RAISE EXCEPTION 'NEGATIVE_CONTROL_CONSUMED_APPROVAL'; END IF;
 receipt:=public.reality_claim_approved_business_original_effect_v1(public.fid(5),public.fid(7),'reality_transactional_v1');
 binding:=receipt->'provider_reservation_binding';attempt:=receipt->'provider_attempt_scope';
 IF receipt->>'status' IS DISTINCT FROM 'EXACT_APPROVED_BUSINESS_EFFECT_SINGLE_USE_RESERVED'
 OR receipt->>'execution_authorized' IS DISTINCT FROM 'false' OR receipt->>'new_attempt_authorized' IS DISTINCT FROM 'false'
 OR receipt->>'provider_effect_performed' IS DISTINCT FROM 'false' OR receipt->>'provider_registration_verified' IS DISTINCT FROM 'false'
 OR binding->>'provider_key_sha256' IS DISTINCT FROM public.fhash('d')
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
