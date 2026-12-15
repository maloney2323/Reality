-- Disposable PostgreSQL contract test. Synthetic canonical claim and worker
-- witnesses exercise the real archive RPC. Signature verification is tested
-- by the Node reviewer against the actual fixture; these bytes are NOT proof.
DO $$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END$$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.shift_continuity_independent_reviews_v1(
 incident_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,qualified_job_id uuid,claim_id uuid,worker_run_id uuid,
 source_ref text,previously_reviewed_sha256 text,investigation_receipt_sha256 text,claimed_at timestamptz,status text,
 original_work_id text,continuity_head_sha256 text,review_event_id uuid,frozen_source_head_sha text,
 independent_verdict jsonb,receipt_sha256 text,completed_at timestamptz,
 CONSTRAINT shift_continuity_direct_original_review_scope_v1 CHECK(
 (qualified_job_id IS NOT NULL AND previously_reviewed_sha256 IS NOT NULL AND original_work_id IS NULL AND review_event_id IS NULL AND frozen_source_head_sha IS NULL)
 OR (qualified_job_id IS NULL AND previously_reviewed_sha256 IS NULL AND original_work_id IS NOT NULL
 AND original_work_id~'^work:[a-f0-9]{32}$' AND continuity_head_sha256 IS NOT NULL
 AND continuity_head_sha256~'^sha256:[a-f0-9]{64}$' AND review_event_id IS NOT NULL
 AND frozen_source_head_sha IS NOT NULL AND frozen_source_head_sha~'^[a-f0-9]{40}$')));
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(incident_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,phase text,investigation_receipt_sha256 text,source_evidence jsonb);
CREATE TABLE reality_internal.final_loop_resume_events_v1(event_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,continuity_head_sha256 text,state text,signal_kind text,governed_wake_worker_run_id uuid,source_receipt_sha256 text,continuity_revision bigint);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid PRIMARY KEY,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id uuid,owner_id uuid,shift_id uuid,running_release_sha text,operating_lane text,worker_lease_id uuid);
CREATE FUNCTION public.fid(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$SELECT (lpad(n::text,8,'0')||'-1111-4111-8111-111111111111')::uuid$$;
CREATE FUNCTION public.fhash(n text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT 'sha256:'||repeat(n,64)$$;
-- Existing legacy review stays valid after the extension.
INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(incident_id,qualified_job_id,previously_reviewed_sha256)
 VALUES(public.fid(90),public.fid(91),public.fhash('a'));
\ir ../sql/reality-final-loop-provider-review-evidence-v1.sql
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
SET ROLE service_role;
DO $$
DECLARE scope jsonb; binding jsonb; evidence jsonb; observations jsonb; receipt jsonb; first_digest text;
BEGIN
 scope:=jsonb_build_object('provider_id','isolated-transactional','owner_id',public.fid(1),'shift_id',public.fid(2),
 'original_work_id','work:'||repeat('a',32),'effect_id',public.fid(3),'attempt_nonce',public.fid(4),
 'payload_sha256',public.fhash('b'),'reservation_receipt_sha256',public.fhash('c'));
 binding:=jsonb_build_object('schema','reality-canonical-provider-review-scope-v1','provider_scope',scope,
 'publisher_worker_run_id',public.fid(5),'provider_key_sha256',public.fhash('d'),
 'continuity_revision',7,'release_sha',repeat('a',40));
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1 VALUES
 (public.fid(6),public.fid(1),public.fid(2),'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',public.fhash('e'),jsonb_build_object('provider_review_scope',binding));
 INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(
 incident_id,owner_id,shift_id,claim_id,worker_run_id,source_ref,investigation_receipt_sha256,claimed_at,status,
 original_work_id,continuity_head_sha256,review_event_id,provider_review_scope)
 VALUES(public.fid(6),public.fid(1),public.fid(2),public.fid(7),public.fid(8),
 'connector:isolated-transactional:'||public.fid(3),public.fhash('e'),clock_timestamp(),'REVIEW_CLAIMED',
 scope->>'original_work_id',public.fhash('f'),public.fid(9),binding);
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(public.fid(9),public.fid(1),public.fid(2),scope->>'original_work_id',
 'connector:isolated-transactional:'||public.fid(3),public.fhash('f'),'SHADOW_PENDING','VERIFIED_INVESTIGATION_REVIEW',public.fid(8),public.fhash('e'),7);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(public.fid(5),'FAILED',clock_timestamp(),clock_timestamp()-interval '2 seconds'),(public.fid(8),'STARTED',NULL,clock_timestamp());
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(public.fid(18),'preview-governed-employee-shift-worker',NULL,clock_timestamp()+interval '3 minutes',clock_timestamp()-interval '1 second');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
 (public.fid(5),public.fid(1),public.fid(2),repeat('a',40),'NORMAL_SIGNED_SHIFT',public.fid(15)),
 (public.fid(8),public.fid(1),public.fid(2),repeat('a',40),'NORMAL_SIGNED_SHIFT',public.fid(18));
 SELECT jsonb_agg(jsonb_build_object('challenge',public.fid(n),'verified_at','2026-01-01T00:00:00Z',
  'envelope',jsonb_build_object('receipt',scope||jsonb_build_object('schema','reality-provider-attempt-observation-v1',
  'challenge',public.fid(n),'state','FENCED_UNCOMMITTED','effect_count',0,'sequence',1,'committed_attempt_nonce',NULL,
  'observed_at','2026-01-01T00:00:00Z'),'signature',repeat('A',86)||'==')) ORDER BY n)
 INTO observations FROM generate_series(10,11) n;
 evidence:=jsonb_build_object('schema','reality-archived-provider-review-evidence-v1','provider_scope',scope,
 'publisher_worker_run_id',public.fid(5),'review_worker_run_id',public.fid(8),'investigation_receipt_sha256',public.fhash('e'),
 'provider_key_sha256',public.fhash('d'),'signed_provider_observations',observations,
 'provider_observation_receipt_sha256s',jsonb_build_array(public.fhash('a'),public.fhash('b')));
 BEGIN
  PERFORM public.reality_record_claimed_provider_review_evidence_v1(public.fid(6),public.fid(7),public.fid(5),public.fid(9),evidence);
  RAISE EXCEPTION 'TEST_WRONG_WORKER_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM='TEST_WRONG_WORKER_ACCEPTED' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.reality_record_claimed_provider_review_evidence_v1(public.fid(6),public.fid(7),public.fid(8),public.fid(9),jsonb_set(evidence,'{provider_scope,original_work_id}',to_jsonb('work:'||repeat('b',32))));
  RAISE EXCEPTION 'TEST_WRONG_ORIGINAL_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM='TEST_WRONG_ORIGINAL_ACCEPTED' THEN RAISE; END IF; END;
 receipt:=public.reality_record_claimed_provider_review_evidence_v1(public.fid(6),public.fid(7),public.fid(8),public.fid(9),evidence);
 IF receipt->>'status'<>'SIGNED_PROVIDER_EVIDENCE_ARCHIVED_NOT_QUALIFIED' OR receipt->'provider_observation_evidence'<>evidence
 OR receipt->>'provider_outcome_verified'<>'false' OR receipt->>'new_attempt_authorized'<>'false' THEN RAISE EXCEPTION 'ARCHIVE_RECEIPT_INVALID'; END IF;
 first_digest:=receipt->>'provider_observation_evidence_sha256';
 receipt:=public.reality_record_claimed_provider_review_evidence_v1(public.fid(6),public.fid(7),public.fid(8),public.fid(9),evidence);
 IF receipt->>'provider_observation_evidence_sha256'<>first_digest THEN RAISE EXCEPTION 'ARCHIVE_IDEMPOTENCY_FAILED'; END IF;
 BEGIN
  PERFORM public.reality_record_claimed_provider_review_evidence_v1(public.fid(6),public.fid(7),public.fid(8),public.fid(9),
   jsonb_set(evidence,'{provider_observation_receipt_sha256s,0}',to_jsonb(public.fhash('c'))));
  RAISE EXCEPTION 'TEST_ARCHIVE_OVERWRITE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM='TEST_ARCHIVE_OVERWRITE_ACCEPTED' THEN RAISE; END IF; END;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE incident_id=public.fid(6) AND provider_observation_evidence=evidence AND status='REVIEW_CLAIMED'
 AND receipt_sha256 IS NULL AND independent_verdict IS NULL AND completed_at IS NULL)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=public.fid(9) AND state='SHADOW_PENDING')
 THEN RAISE EXCEPTION 'ARCHIVE_IMPROPERLY_ADVANCED_CANONICAL_REVIEW'; END IF;
END $$;
RESET ROLE;
SELECT 'CLAIM_BOUND_PROVIDER_REVIEW_EVIDENCE_ARCHIVED_NO_AUTHORITY' AS result;

-- Extend the disposable fixture with the actual canonical claim branch.
-- Upstream reservation, incident and guard witnesses are synthetic; this is
-- not a live provider admission or a zero-touch benchmark.
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD COLUMN reviewer text, ADD COLUMN reviewer_function_id text;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ALTER COLUMN claimed_at SET DEFAULT clock_timestamp(), ALTER COLUMN status SET DEFAULT 'REVIEW_CLAIMED';
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1
 ADD COLUMN qualified_job_id uuid, ADD COLUMN independent_reviewer text,
 ADD COLUMN reviewer_function_id text, ADD COLUMN assigned_function_id text;
ALTER TABLE reality_internal.final_loop_resume_events_v1
 ADD COLUMN previous_receipt_sha256 text, ADD COLUMN release_continuation_claim_id uuid, ADD COLUMN signal_next_action text,
 ADD COLUMN governed_wake_queued_at timestamptz;
ALTER TABLE reality_internal.governed_signed_worker_release_wakes_v1 ADD COLUMN release_claim_id uuid;
CREATE TABLE reality_internal.governed_employee_shift_worker_pulses_v1(shift_id uuid,owner_id uuid,last_worker_status text,last_worker_seen_at timestamptz);
CREATE TABLE reality_internal.owner_business_original_effect_approvals_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,authority_state text,reserved_worker_run_id uuid,
 payload_sha256 text,approval_receipt_sha256 text,reserved_at timestamptz,registered_execution_adapter text,job_class text,effect_type text);
CREATE TABLE reality_internal.business_original_executor_contracts_v1(
 registered_execution_adapter text,provider_id text,job_class text,enabled boolean,supported_effect_types jsonb,
 evidence_checked_at timestamptz,independently_verified_acceptance_sha256 text);
CREATE FUNCTION reality_internal.read_final_loop_verified_investigation_v1(uuid,uuid,text,text,text,bigint)
 RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id uuid)
 RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',e.owner_id,'shift_id',e.shift_id,
 'continuity_head_sha256',e.continuity_head_sha256,'continuity_root_id',public.fid(66),'revision',e.continuity_revision,'execution_authorized',false,
 'obligations',jsonb_build_array(jsonb_build_object('original_work_id',e.original_work_id,'source_ref',e.source_ref,
 'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,'independent_original_outcome_verified',false,'next_qualified_action','RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY')))
 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=p_shift_id
 $$;
\ir ../sql/reality-final-loop-provider-review-claim-v1.sql
GRANT SELECT,INSERT,UPDATE,DELETE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
SET ROLE service_role;
DO $$
DECLARE s jsonb; scope jsonb; claimed jsonb; frozen_binding jsonb;
BEGIN
 SELECT provider_review_scope INTO s FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=public.fid(6);
 scope:=jsonb_set(s->'provider_scope','{payload_sha256}',to_jsonb('sha256:'||encode(sha256(convert_to('one frozen logical effect','UTF8')),'hex')));
 frozen_binding:=jsonb_build_object('schema','reality-canonical-provider-reservation-v1',
 'provider_key_sha256',s->>'provider_key_sha256','publisher_worker_run_id',s->>'publisher_worker_run_id',
 'release_sha',s->>'release_sha','attempt_nonce',scope->>'attempt_nonce','effect_id',scope->>'effect_id',
 'payload_sha256',scope->>'payload_sha256','continuity_root_id',public.fid(66),
 'ppf_effect_expectation',pg_catalog.jsonb_build_object(
  'schema','reality-frozen-provider-effect-expectation-v1','expected_state','COMMITTED',
  'expected_effect_count',1,'condition','EXACT_RESERVED_EFFECT_ON_APPROVED_PAYLOAD','not_a_model_forecast',true));
 scope:=jsonb_set(scope,'{reservation_receipt_sha256}',to_jsonb('sha256:'||encode(sha256(convert_to(frozen_binding::text,'UTF8')),'hex')));
 s:=s||jsonb_build_object('provider_scope',scope,'continuity_head_sha256',public.fhash('f'),'investigation_worker_run_id',public.fid(12));
 -- Disposable test reset only: never delete live review history.
 DELETE FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=public.fid(6);
 UPDATE reality_internal.owner_shift_continuity_incidents_v1
 SET source_evidence=jsonb_build_object('provider_review_scope',s),
 independent_reviewer='Independent',reviewer_function_id='independent',assigned_function_id='investigator'
 WHERE incident_id=public.fid(6);
 UPDATE reality_internal.final_loop_resume_events_v1 SET release_continuation_claim_id=public.fid(13),
 signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',governed_wake_queued_at=clock_timestamp(),
 previous_receipt_sha256=scope->>'reservation_receipt_sha256' WHERE event_id=public.fid(9);
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET started_at=clock_timestamp() WHERE run_id=public.fid(8);
 UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET release_claim_id=public.fid(13) WHERE worker_run_id=public.fid(8);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,finished_at,started_at)
 VALUES(public.fid(12),'COMPLETED',clock_timestamp(),clock_timestamp()-interval '1 second');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id,owner_id,shift_id,running_release_sha,operating_lane,release_claim_id)
 VALUES(public.fid(12),public.fid(1),public.fid(2),repeat('a',40),'NORMAL_SIGNED_SHIFT',public.fid(14));
 INSERT INTO reality_internal.governed_employee_shift_worker_pulses_v1 VALUES(public.fid(2),public.fid(1),'WAKE_RECEIVED',clock_timestamp());
 INSERT INTO reality_internal.owner_business_original_effect_approvals_v1
 VALUES(public.fid(1),public.fid(2),scope->>'original_work_id','connector:isolated-transactional:'||public.fid(3),
 'PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY',public.fid(5),scope->>'payload_sha256',public.fhash('a'),clock_timestamp()-interval '2 seconds',
 'reality_transactional_v1','benchmark','INTERNAL_DRAFT',scope,frozen_binding);
 INSERT INTO reality_internal.business_original_executor_contracts_v1 VALUES
 ('reality_transactional_v1','isolated-transactional','benchmark',true,'["INTERNAL_DRAFT"]',clock_timestamp(),public.fhash('a'),public.fhash('d'));
 BEGIN
  UPDATE reality_internal.owner_business_original_effect_approvals_v1 SET provider_attempt_scope=NULL;
  PERFORM public.reality_claim_shift_continuity_independent_review_v1(public.fid(2),public.fid(8),public.fid(9));
  RAISE EXCEPTION 'TEST_MISSING_FROZEN_SCOPE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM='TEST_MISSING_FROZEN_SCOPE_ACCEPTED' OR SQLERRM<>'FROZEN_ORIGINAL_PROVIDER_RESERVATION_REQUIRED' THEN RAISE; END IF; END;
 BEGIN
  UPDATE reality_internal.business_original_executor_contracts_v1 SET provider_review_key_sha256=public.fhash('f');
  PERFORM public.reality_claim_shift_continuity_independent_review_v1(public.fid(2),public.fid(8),public.fid(9));
  RAISE EXCEPTION 'TEST_WRONG_KEY_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM='TEST_WRONG_KEY_ACCEPTED' OR SQLERRM<>'QUALIFIED_PROVIDER_KEY_REQUIRED' THEN RAISE; END IF; END;
 claimed:=public.reality_claim_shift_continuity_independent_review_v1(public.fid(2),public.fid(8),public.fid(9));
 IF claimed->>'status'<>'SIGNED_CONTINUITY_PROVIDER_REVIEW_CLAIMED' OR claimed->'provider_scope'<>scope
 OR claimed->>'new_attempt_authorized'<>'false' OR claimed->>'execution_authorized'<>'false'
 OR claimed->>'original_job_completed'<>'false' THEN RAISE EXCEPTION 'GENERIC_CLAIM_RECEIPT_INVALID';END IF;
 IF (public.reality_claim_shift_continuity_independent_review_v1(public.fid(2),public.fid(8),public.fid(9)))->>'status'
 <>'NO_CONTINUITY_INDEPENDENT_REVIEW_READY' THEN RAISE EXCEPTION 'GENERIC_DUPLICATE_CLAIM_ACCEPTED';END IF;
END $$;
RESET ROLE;
SELECT 'EXACT_GENERIC_PROVIDER_REVIEW_CLAIM_NO_AUTHORITY_VERIFIED' AS result;

-- Existing claim and archive with controlled upstream witnesses. SQL readback
-- validates scope/hash/lease, not the dummy signatures in this fixture.
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT nullif(current_setting('fixture.owner',true),'')::uuid $$;
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('role','authenticated','is_anonymous',false) $$;
\ir ../sql/reality-final-loop-provider-decision-readback-v1.sql
SET ROLE service_role;
DO $$
DECLARE r record; scope jsonb; observations jsonb; evidence jsonb; receipt jsonb; got jsonb; fresh jsonb; decision jsonb; digests jsonb;
 stamp text:=to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
BEGIN
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=public.fid(6);
 scope:=r.provider_review_scope->'provider_scope';
 IF public.reality_read_claimed_provider_decision_evidence_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id) IS NOT NULL
 THEN RAISE EXCEPTION 'MISSING_ARCHIVE_ACCEPTED_FOR_DECISION';END IF;
 SELECT jsonb_agg(jsonb_build_object('challenge',public.fid(n),'verified_at',stamp,
  'envelope',jsonb_build_object('receipt',scope||jsonb_build_object('schema','reality-provider-attempt-observation-v1',
  'challenge',public.fid(n),'state','FENCED_UNCOMMITTED','effect_count',0,'sequence',1,'committed_attempt_nonce',NULL,
  'observed_at',stamp),'signature',repeat('A',86)||'==')) ORDER BY n)
 INTO observations FROM generate_series(20,21) n;
 evidence:=jsonb_build_object('schema','reality-archived-provider-review-evidence-v1','provider_scope',scope,
 'publisher_worker_run_id',r.provider_review_scope->>'publisher_worker_run_id','review_worker_run_id',r.worker_run_id,
 'investigation_receipt_sha256',r.investigation_receipt_sha256,'provider_key_sha256',r.provider_review_scope->>'provider_key_sha256',
 'signed_provider_observations',observations,'provider_observation_receipt_sha256s',jsonb_build_array(public.fhash('a'),public.fhash('b')));
 receipt:=public.reality_record_claimed_provider_review_evidence_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id,evidence);
 got:=public.reality_read_claimed_provider_decision_evidence_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id);
 IF got->>'status' IS DISTINCT FROM 'EXACT_ARCHIVED_PROVIDER_DECISION_EVIDENCE_READ_BACK'
 OR got->'provider_observation_evidence' IS DISTINCT FROM evidence
 OR got->>'provider_observation_evidence_sha256' IS DISTINCT FROM receipt->>'provider_observation_evidence_sha256'
 OR got->>'provider_outcome_verified' IS DISTINCT FROM 'false'
 OR got->>'execution_authorized' IS DISTINCT FROM 'false'
 OR got->>'new_attempt_authorized' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'EXACT_DECISION_ARCHIVE_READBACK_INVALID %',got;END IF;
 IF public.reality_read_claimed_provider_decision_evidence_v1(r.incident_id,public.fid(99),r.worker_run_id,r.review_event_id) IS NOT NULL
 OR public.reality_read_claimed_provider_decision_evidence_v1(r.incident_id,r.claim_id,public.fid(5),r.review_event_id) IS NOT NULL
 THEN RAISE EXCEPTION 'CROSS_CLAIM_DECISION_EVIDENCE_ACCEPTED';END IF;
 SELECT jsonb_agg(jsonb_build_object('challenge',public.fid(n),'verified_at',stamp,
  'envelope',jsonb_build_object('receipt',scope||jsonb_build_object('schema','reality-provider-attempt-observation-v1',
  'challenge',public.fid(n),'state','FENCED_UNCOMMITTED','effect_count',0,'sequence',1,'committed_attempt_nonce',NULL,
  'observed_at',stamp),'signature',repeat('A',86)||'==')) ORDER BY n)
 INTO fresh FROM generate_series(30,31) n;
 digests:=jsonb_build_array(public.fhash('c'),public.fhash('d'));
 BEGIN
  PERFORM public.reality_record_claimed_provider_decision_evidence_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id,
   got->>'provider_observation_evidence_sha256',observations,digests);
  RAISE EXCEPTION 'TEST_REUSED_CHALLENGE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PROVIDER_DECISION_FRESH_ENVELOPE_REQUIRED' THEN RAISE; END IF; END;
 decision:=public.reality_record_claimed_provider_decision_evidence_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id,
  got->>'provider_observation_evidence_sha256',fresh,digests);
 IF decision->>'status' IS DISTINCT FROM 'PROVIDER_DECISION_EVIDENCE_ARCHIVED_NOT_AUTHORIZED'
 OR decision->>'execution_authorized' IS DISTINCT FROM 'false' OR decision->>'new_attempt_authorized' IS DISTINCT FROM 'false'
 OR decision->>'original_job_completed' IS DISTINCT FROM 'false'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=r.incident_id
  AND provider_decision_evidence_sha256=decision->>'provider_decision_evidence_sha256' AND status='REVIEW_CLAIMED'
  AND independent_verdict IS NULL AND receipt_sha256 IS NULL AND completed_at IS NULL)
 THEN RAISE EXCEPTION 'DURABLE_DECISION_EVIDENCE_INVALID'; END IF;
 IF public.reality_record_claimed_provider_decision_evidence_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id,
  got->>'provider_observation_evidence_sha256',fresh,digests) IS DISTINCT FROM decision
 THEN RAISE EXCEPTION 'DECISION_ARCHIVE_NOT_IDEMPOTENT'; END IF;
 BEGIN
  PERFORM public.reality_record_claimed_provider_decision_evidence_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id,
   got->>'provider_observation_evidence_sha256',fresh,jsonb_build_array(public.fhash('d'),public.fhash('c')));
  RAISE EXCEPTION 'TEST_DECISION_OVERWRITE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'IMMUTABLE_PROVIDER_DECISION_EVIDENCE_CONFLICT' THEN RAISE; END IF; END;
 got:=public.reality_prepare_claimed_provider_transition_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id,
  decision->>'provider_decision_evidence_sha256');
 IF got->>'status' IS DISTINCT FROM 'PROVIDER_TRANSITION_PREPARATION_DURABLY_RECORDED'
 OR got#>>'{preparation,required_transition}' IS DISTINCT FROM 'QUALIFY_BOUNDED_ATOMIC_SUCCESSOR_AUTHORITY'
 OR got#>>'{preparation,ppf_effect_comparison,status}' IS DISTINCT FROM 'FROZEN_EFFECT_EXPECTATION_NOT_REALIZED'
 OR got#>>'{preparation,ppf_effect_comparison,observed_state}' IS DISTINCT FROM 'FENCED_UNCOMMITTED'
 OR got#>>'{preparation,ppf_effect_comparison,execution_authorized}' IS DISTINCT FROM 'false'
 OR got#>>'{preparation,additional_exact_recovery_authority_required}' IS DISTINCT FROM 'true'
 OR got#>>'{preparation,recovery_grant_issued}' IS DISTINCT FROM 'false'
 OR got#>>'{preparation,settlement_receipt_issued}' IS DISTINCT FROM 'false'
 OR got#>>'{preparation,initial_approval_preserved}' IS DISTINCT FROM 'true'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1
  WHERE incident_id=r.incident_id AND provider_transition_preparation_sha256=got->>'preparation_sha256'
  AND status='REVIEW_CLAIMED' AND independent_verdict IS NULL AND completed_at IS NULL)
 THEN RAISE EXCEPTION 'DURABLE_PROVIDER_TRANSITION_PREPARATION_INVALID'; END IF;
 IF public.reality_prepare_claimed_provider_transition_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id,
  decision->>'provider_decision_evidence_sha256') IS DISTINCT FROM got
 THEN RAISE EXCEPTION 'PROVIDER_TRANSITION_PREPARATION_NOT_IDEMPOTENT'; END IF;
 BEGIN
  PERFORM public.reality_prepare_claimed_provider_transition_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id,public.fhash('9'));
  RAISE EXCEPTION 'TEST_WRONG_DECISION_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PROVIDER_TRANSITION_PREPARATION_ARCHIVE_OR_HEAD_DRIFT' THEN RAISE;END IF;END;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=public.fid(18);
 IF public.reality_read_claimed_provider_decision_evidence_v1(r.incident_id,r.claim_id,r.worker_run_id,r.review_event_id) IS NOT NULL
 THEN RAISE EXCEPTION 'RELEASED_REVIEW_LEASE_ACCEPTED_FOR_DECISION';END IF;
END $$;
RESET ROLE;
SELECT 'CANONICAL_PROVIDER_DECISION_ARCHIVE_READBACK_NO_AUTHORITY_VERIFIED' AS result;

-- Disposable owner JWT and current source/shift witnesses for the real grant
-- writer. They do not simulate a live authorization or prove a signature.
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,
 authorized_at timestamptz,closed_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz,status text);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,
 source_scope jsonb,state text,mode text);
ALTER TABLE reality_internal.owner_business_original_effect_approvals_v1
 ADD COLUMN packet_id uuid,ADD COLUMN approval_request_id uuid,ADD COLUMN effect_payload text,
 ADD COLUMN source_epoch_fingerprint text,ADD COLUMN target_ref text;
-- The second disposable claim used the actual immutable payload digest.
-- Populate the additional real packet columns before testing the grant.
UPDATE reality_internal.owner_business_original_effect_approvals_v1 SET
 packet_id=public.fid(56),approval_request_id=public.fid(57),effect_payload='one frozen logical effect',
 source_epoch_fingerprint=repeat('a',64),target_ref='isolated-target';
UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp() WHERE run_id=public.fid(8);
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES
 (public.fid(2),public.fid(1),public.fhash('a'),clock_timestamp(),NULL,clock_timestamp()-interval '1 minute',clock_timestamp()+interval '1 hour','RUNNING');
INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 SELECT public.fid(2),public.fid(1),public.fhash('a'),jsonb_build_array(jsonb_build_object('source_ref',source_ref,'step_index',2)),
 'ACTIVE','UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' FROM reality_internal.owner_business_original_effect_approvals_v1;
CREATE FUNCTION reality_internal.read_final_loop_connector_source_witness_v1(uuid,uuid,text,integer)
 RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','EXACT_CONNECTOR_ORIGINAL_SOURCE_OBSERVED','original_work_id',a.original_work_id,
 'source_witness',jsonb_build_object('packet_id',a.packet_id,'payload_sha256',a.payload_sha256,
 'approval_receipt_sha256',a.approval_receipt_sha256,'source_epoch_fingerprint',a.source_epoch_fingerprint,
 'provider_review_key_sha256',a.provider_reservation_binding->>'provider_key_sha256'))
 FROM reality_internal.owner_business_original_effect_approvals_v1 a
 WHERE a.owner_id=$1 AND a.shift_id=$2 AND a.source_ref=$3 AND $4=2 $$;
GRANT USAGE ON SCHEMA auth TO authenticated;
SELECT set_config('fixture.owner',public.fid(1)::text,false);
SET ROLE authenticated;
DO $$
BEGIN
 BEGIN
  PERFORM public.reality_owner_grant_one_provider_successor_v1(public.fid(6),public.fhash('9'),public.fid(55),
   'OWNER_APPROVE_ONE_EXACT_FENCED_PROVIDER_SUCCESSOR');
  RAISE EXCEPTION 'TEST_WRONG_PREPARATION_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PROVIDER_RECOVERY_EXACT_PREPARATION_REQUIRED' THEN RAISE;END IF;END;
END $$;
RESET ROLE;
DO $$BEGIN
 IF EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE provider_recovery_grant IS NOT NULL)
 THEN RAISE EXCEPTION 'INVALID_RECOVERY_GRANT_MINTED';END IF;
END$$;
SELECT 'EXACT_OWNER_RECOVERY_GRANT_NEGATIVE_CONTROL_VERIFIED' AS result;

-- Positive writer check: owner, same original, exact prepared fenced evidence,
-- current source and bounded warrant. Auth fixture cannot prove live consent.
SELECT set_config('fixture.preparation',(SELECT provider_transition_preparation_sha256
 FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=public.fid(6)),false);
SET ROLE authenticated;
DO $$
DECLARE v jsonb; replay jsonb;
BEGIN
 PERFORM set_config('fixture.owner',public.fid(99)::text,false);
 BEGIN
  PERFORM public.reality_owner_grant_one_provider_successor_v1(public.fid(6),current_setting('fixture.preparation'),public.fid(55),
   'OWNER_APPROVE_ONE_EXACT_FENCED_PROVIDER_SUCCESSOR');
  RAISE EXCEPTION 'TEST_FOREIGN_OWNER_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PROVIDER_RECOVERY_EXACT_PREPARATION_REQUIRED' THEN RAISE;END IF;END;
 PERFORM set_config('fixture.owner',public.fid(1)::text,false);
 v:=public.reality_owner_grant_one_provider_successor_v1(public.fid(6),current_setting('fixture.preparation'),public.fid(55),
 'OWNER_APPROVE_ONE_EXACT_FENCED_PROVIDER_SUCCESSOR');
 IF v->>'status' IS DISTINCT FROM 'ONE_EXACT_PROVIDER_RECOVERY_GRANT_RECORDED'
 OR v->>'new_grant_allocated' IS DISTINCT FROM 'true'
 OR v#>>'{grant,maximum_successor_attempts}' IS DISTINCT FROM '1'
 OR v#>>'{grant,execution_authorized}' IS DISTINCT FROM 'false'
 OR v#>>'{grant,new_attempt_reserved}' IS DISTINCT FROM 'false'
 OR v#>>'{grant,initial_approval_preserved}' IS DISTINCT FROM 'true'
 THEN RAISE EXCEPTION 'EXACT_RECOVERY_GRANT_INVALID %',v;END IF;
 replay:=public.reality_owner_grant_one_provider_successor_v1(public.fid(6),current_setting('fixture.preparation'),public.fid(55),
 'OWNER_APPROVE_ONE_EXACT_FENCED_PROVIDER_SUCCESSOR');
 IF replay->>'status' IS DISTINCT FROM 'PROVIDER_RECOVERY_GRANT_ALREADY_RECORDED_NO_REPLAY'
 OR replay->>'new_grant_allocated' IS DISTINCT FROM 'false' OR replay->'grant' IS DISTINCT FROM v->'grant'
 THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_GRANT_REPLAY_ALLOCATED';END IF;
 BEGIN
  PERFORM public.reality_owner_grant_one_provider_successor_v1(public.fid(6),current_setting('fixture.preparation'),public.fid(59),
   'OWNER_APPROVE_ONE_EXACT_FENCED_PROVIDER_SUCCESSOR');
  RAISE EXCEPTION 'TEST_SECOND_GRANT_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PROVIDER_RECOVERY_GRANT_ALREADY_ALLOCATED' THEN RAISE;END IF;END;
END $$;
RESET ROLE;
DO $$BEGIN
 IF (SELECT count(*) FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE provider_recovery_grant IS NOT NULL)<>1
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1
 WHERE authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY' AND reserved_worker_run_id=public.fid(5)
 AND provider_attempt_scope->>'attempt_nonce'=public.fid(4)::text)
 THEN RAISE EXCEPTION 'INITIAL_RESERVATION_NOT_PRESERVED';END IF;
END$$;
SELECT 'ONE_EXACT_PROVIDER_RECOVERY_GRANT_RECORDED_WITHOUT_EXECUTION_VERIFIED' AS result;

-- Candidate migrations compile against the actual disposable review ledger.
-- Existing fixture is fenced, not committed. Neither wrong scope nor a stale
-- fence may allocate a new nonce or manufacture settlement.
\ir ../sql/reality-final-loop-verified-experience-readback-v1.sql
\ir ../sql/reality-final-loop-provider-terminal-transitions-v1.sql
\ir ../sql/reality-final-loop-provider-terminal-readback-v1.sql
SELECT set_config('fixture.grant',(SELECT provider_recovery_grant_sha256
 FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=public.fid(6)),false);
SET ROLE service_role;
DO $$
BEGIN
 BEGIN
  PERFORM public.reality_claim_fenced_provider_successor_v1(public.fid(6),public.fhash('9'),public.fid(88),public.fid(89));
  RAISE EXCEPTION 'TEST_WRONG_GRANT_RESERVED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'EXACT_PROVIDER_RECOVERY_GRANT_REQUIRED' THEN RAISE;END IF;END;
 BEGIN
  PERFORM public.reality_claim_fenced_provider_successor_v1(public.fid(6),current_setting('fixture.grant'),public.fid(8),public.fid(9));
  RAISE EXCEPTION 'TEST_SELF_REGISTERED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PROVIDER_SUCCESSOR_FRESH_FENCE_AND_BOUNDED_GRANT_REQUIRED' THEN RAISE;END IF;END;
 BEGIN
  PERFORM public.reality_settle_claimed_provider_original_v1(public.fid(6),
   (SELECT claim_id FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=public.fid(6)),
   public.fid(8),public.fid(9),current_setting('fixture.preparation'));
  RAISE EXCEPTION 'TEST_FENCED_ORIGINAL_SETTLED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PROVIDER_SETTLEMENT_FRESH_INDEPENDENT_COMMIT_REQUIRED' THEN RAISE;END IF;END;
 IF reality_internal.read_provider_neutral_original_settlement_v1(public.fid(1),public.fid(2),'connector:isolated-transactional:'||public.fid(3)) IS NOT NULL
 OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE provider_successor_reservation IS NOT NULL OR provider_original_settlement IS NOT NULL)
 THEN RAISE EXCEPTION 'INVALID_PROVIDER_TERMINAL_TRANSITION_CREATED';END IF;
END $$;
RESET ROLE;
SELECT 'PROVIDER_TERMINAL_NEGATIVE_CONTROLS_VERIFIED' AS result;

-- Positive atomic settlement on a SECOND disposable original. The provider
-- envelopes here are synthetic database contract witnesses; real signature
-- verification is exercised separately against the transactional host in Node.
CREATE TABLE public.universe_events(event_id uuid PRIMARY KEY,event_kind text,entity_type text,entity_id uuid,
 continuity_root_id uuid,worldline_id uuid,parent_event_id uuid,effective_time timestamptz,assertion_time timestamptz,
 epistemic_status text,payload jsonb,evidence_refs jsonb,provenance jsonb,content_hash text,lineage_hash text);
CREATE FUNCTION public.reality_continuity_canonical_json_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT $1::text$$;
CREATE TABLE reality_internal.governed_employee_original_claims_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,source_event_id uuid,source_proof_sha256 text,
 phase text,independent_receipt_event_id uuid,updated_at timestamptz,PRIMARY KEY(shift_id,original_work_id));
CREATE TABLE reality_internal.final_loop_transition_receipts_v1(
 shift_id uuid,owner_id uuid,original_work_id text,source_ref text,plan_fingerprint text,frozen_shift_scope_sha256 text,
 continuity_root_id uuid,continuity_head_sha256 text,expected_revision bigint,worker_run_id uuid,decision text,reason_code text,receipt_sha256 text UNIQUE);
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 shift_id uuid,owner_id uuid,original_work_id text,continuity_head_sha256 text,continuity_revision bigint,state text,updated_at timestamptz);
ALTER TABLE reality_internal.owner_business_original_effect_approvals_v1 ADD COLUMN approved_at timestamptz;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN observed_at timestamptz;
CREATE TABLE reality_internal.provider_terminal_fixture_control(force_readback_failure boolean);
INSERT INTO reality_internal.provider_terminal_fixture_control VALUES(false);
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(uuid)
 RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('continuity_head_sha256','sha256:'||u.lineage_hash,
 'revision',(SELECT count(*)+1 FROM reality_internal.final_loop_transition_receipts_v1 t WHERE t.shift_id=$1)+6+
 (SELECT CASE WHEN force_readback_failure THEN 1 ELSE 0 END FROM reality_internal.provider_terminal_fixture_control))
 FROM public.universe_events u WHERE u.payload->>'shift_id'=$1::text ORDER BY u.assertion_time DESC,u.event_id DESC LIMIT 1
 $$;
CREATE OR REPLACE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id uuid)
 RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',e.owner_id,'shift_id',e.shift_id,
 'continuity_head_sha256',e.continuity_head_sha256,'continuity_root_id',public.fid(166),'revision',e.continuity_revision,
 'frozen_shift_scope_sha256',public.fhash('9'),'execution_authorized',false,
 'obligations',jsonb_build_array(jsonb_build_object('original_work_id',e.original_work_id,'source_ref',e.source_ref,
 'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,
 'qualifier_receipt_sha256',public.fhash('8'),'independent_original_outcome_verified',false,
 'next_qualified_action','RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY')))
 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=p_shift_id
 $$;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON public.universe_events TO service_role;
SET ROLE service_role;
DO $$
DECLARE scope jsonb; binding jsonb; s jsonb; evidence jsonb; observations jsonb; fresh jsonb; archive jsonb; decision jsonb; prep jsonb;
 ct jsonb; goal_payload jsonb; result jsonb; readback jsonb; stamp timestamptz; iso text; work text:='work:'||repeat('c',32);
 source text:='connector:isolated-transactional:'||public.fid(103); head text:=public.fhash('f');
BEGIN
 stamp:=clock_timestamp();iso:=to_char(stamp AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
 scope:=jsonb_build_object('provider_id','isolated-transactional','owner_id',public.fid(101),'shift_id',public.fid(102),
 'original_work_id',work,'effect_id',public.fid(103),'attempt_nonce',public.fid(104),
 'payload_sha256','sha256:'||encode(sha256(convert_to('one frozen committed draft','UTF8')),'hex'));
 binding:=jsonb_build_object('schema','reality-canonical-provider-reservation-v1','provider_key_sha256',public.fhash('d'),
 'publisher_worker_run_id',public.fid(105),'release_sha',repeat('a',40),'attempt_nonce',scope->>'attempt_nonce',
 'effect_id',scope->>'effect_id','payload_sha256',scope->>'payload_sha256','continuity_root_id',public.fid(166),
 'ppf_effect_expectation',pg_catalog.jsonb_build_object(
    'schema','reality-frozen-provider-effect-expectation-v1',
    'expected_state','COMMITTED','expected_effect_count',1,
    'condition','EXACT_RESERVED_EFFECT_ON_APPROVED_PAYLOAD',
    'not_a_model_forecast',true));
 scope:=scope||jsonb_build_object('reservation_receipt_sha256','sha256:'||encode(sha256(convert_to(binding::text,'UTF8')),'hex'));
 s:=jsonb_build_object('schema','reality-canonical-provider-review-scope-v1','provider_scope',scope,'publisher_worker_run_id',public.fid(105),
 'provider_key_sha256',public.fhash('d'),'continuity_revision',7,'release_sha',repeat('a',40),
 'continuity_head_sha256',head,'investigation_worker_run_id',public.fid(112));
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(public.fid(102),public.fid(101),public.fhash('a'),
 stamp-interval '1 minute',NULL,stamp-interval '1 minute',stamp+interval '1 hour','RUNNING');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(public.fid(102),public.fid(101),public.fhash('a'),
 jsonb_build_array(jsonb_build_object('source_ref',source,'step_index',2)),'ACTIVE','UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS');
 INSERT INTO reality_internal.owner_business_original_effect_approvals_v1(owner_id,shift_id,original_work_id,source_ref,authority_state,
 reserved_worker_run_id,payload_sha256,approval_receipt_sha256,reserved_at,registered_execution_adapter,job_class,effect_type,
 provider_attempt_scope,provider_reservation_binding,packet_id,approval_request_id,effect_payload,source_epoch_fingerprint,target_ref,approved_at)
 VALUES(public.fid(101),public.fid(102),work,source,'PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY',public.fid(105),
 scope->>'payload_sha256',public.fhash('a'),stamp-interval '2 seconds','reality_transactional_v1','benchmark','INTERNAL_DRAFT',scope,binding,
 public.fid(156),public.fid(157),'one frozen committed draft',repeat('a',64),'isolated-target',stamp);
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(incident_id,owner_id,shift_id,phase,investigation_receipt_sha256,source_evidence)
 VALUES(public.fid(106),public.fid(101),public.fid(102),'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',public.fhash('e'),jsonb_build_object('provider_review_scope',s));
 INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(incident_id,owner_id,shift_id,claim_id,worker_run_id,source_ref,
 investigation_receipt_sha256,claimed_at,status,original_work_id,continuity_head_sha256,review_event_id,provider_review_scope)
 VALUES(public.fid(106),public.fid(101),public.fid(102),public.fid(107),public.fid(108),source,public.fhash('e'),stamp,
 'REVIEW_CLAIMED',work,head,public.fid(109),s);
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,owner_id,shift_id,original_work_id,source_ref,continuity_head_sha256,state,
 signal_kind,governed_wake_worker_run_id,source_receipt_sha256,continuity_revision,previous_receipt_sha256,release_continuation_claim_id,signal_next_action,governed_wake_queued_at)
 VALUES(public.fid(109),public.fid(101),public.fid(102),work,source,head,'SHADOW_PENDING','VERIFIED_INVESTIGATION_REVIEW',public.fid(108),
 public.fhash('e'),7,scope->>'reservation_receipt_sha256',public.fid(113),'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',stamp);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(public.fid(105),'FAILED',stamp-interval '1 second',stamp-interval '2 seconds'),
 (public.fid(108),'STARTED',NULL,stamp);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(public.fid(118),'preview-governed-employee-shift-worker',NULL,
 stamp+interval '3 minutes',stamp-interval '1 second');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id,owner_id,shift_id,running_release_sha,operating_lane,worker_lease_id,release_claim_id)
 VALUES(public.fid(105),public.fid(101),public.fid(102),repeat('a',40),'NORMAL_SIGNED_SHIFT',public.fid(115),public.fid(114)),
 (public.fid(108),public.fid(101),public.fid(102),repeat('a',40),'NORMAL_SIGNED_SHIFT',public.fid(118),public.fid(113));
 INSERT INTO reality_internal.final_loop_resume_conditions_v1 VALUES(public.fid(102),public.fid(101),work,head,7,'SUSPENDED',stamp);
 ct:=jsonb_build_object('schema','reality-provider-original-acceptance-v1','acceptance_kind','EXACT_REGISTERED_DRAFT_COMMIT',
 'effect_type','INTERNAL_DRAFT','target_ref','isolated-target','provider_id',scope->>'provider_id','effect_id',scope->>'effect_id',
 'payload_sha256',scope->>'payload_sha256','required_state','COMMITTED','required_effect_count',1);
 goal_payload:=jsonb_build_object('principal_id',public.fid(101),'original_work_id',work,'source_ref',source,'provider_acceptance_contract',ct,
 'acceptance_contract_sha256','sha256:'||encode(sha256(convert_to(public.reality_continuity_canonical_json_v1(ct),'UTF8')),'hex'));
 INSERT INTO public.universe_events VALUES(public.fid(170),'WORK','fixture_goal',public.fid(170),public.fid(171),public.fid(172),NULL,
 stamp-interval '1 minute',stamp-interval '1 minute','VERIFIED',goal_payload,'[]','{}',
 encode(sha256(convert_to(public.reality_continuity_canonical_json_v1(goal_payload),'UTF8')),'hex'),repeat('2',64));
 INSERT INTO public.universe_events VALUES(public.fid(169),'WORK','fixture_shift_tail',public.fid(169),public.fid(166),public.fid(167),NULL,
 stamp-interval '1 second',stamp-interval '1 second','VERIFIED',jsonb_build_object('owner_id',public.fid(101),'shift_id',public.fid(102)),
 '[]','{}',repeat('3',64),repeat('f',64));
 INSERT INTO reality_internal.governed_employee_original_claims_v1 VALUES(public.fid(101),public.fid(102),work,source,public.fid(170),
 public.fhash('7'),'PROVIDER_OUTCOME_RECONCILIATION_REQUIRED',NULL,stamp);
 SELECT jsonb_agg(jsonb_build_object('challenge',public.fid(n),'verified_at',iso,'envelope',jsonb_build_object('receipt',scope||
 jsonb_build_object('schema','reality-provider-attempt-observation-v1','challenge',public.fid(n),'state','COMMITTED','effect_count',1,
 'sequence',1,'committed_attempt_nonce',scope->>'attempt_nonce','observed_at',iso),'signature',repeat('A',86)||'==')) ORDER BY n)
 INTO observations FROM generate_series(120,121) n;
 evidence:=jsonb_build_object('schema','reality-archived-provider-review-evidence-v1','provider_scope',scope,
 'publisher_worker_run_id',public.fid(105),'review_worker_run_id',public.fid(108),'investigation_receipt_sha256',public.fhash('e'),
 'provider_key_sha256',public.fhash('d'),'signed_provider_observations',observations,'provider_observation_receipt_sha256s',jsonb_build_array(public.fhash('a'),public.fhash('b')));
 archive:=public.reality_record_claimed_provider_review_evidence_v1(public.fid(106),public.fid(107),public.fid(108),public.fid(109),evidence);
 SELECT jsonb_agg(jsonb_build_object('challenge',public.fid(n),'verified_at',iso,'envelope',jsonb_build_object('receipt',scope||
 jsonb_build_object('schema','reality-provider-attempt-observation-v1','challenge',public.fid(n),'state','COMMITTED','effect_count',1,
 'sequence',1,'committed_attempt_nonce',scope->>'attempt_nonce','observed_at',iso),'signature',repeat('A',86)||'==')) ORDER BY n)
 INTO fresh FROM generate_series(130,131) n;
 decision:=public.reality_record_claimed_provider_decision_evidence_v1(public.fid(106),public.fid(107),public.fid(108),public.fid(109),
 archive->>'provider_observation_evidence_sha256',fresh,jsonb_build_array(public.fhash('c'),public.fhash('d')));
 prep:=public.reality_prepare_claimed_provider_transition_v1(public.fid(106),public.fid(107),public.fid(108),public.fid(109),
 decision->>'provider_decision_evidence_sha256');
 IF prep#>>'{preparation,ppf_effect_comparison,status}' IS DISTINCT FROM 'FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION'
 THEN RAISE EXCEPTION 'SIGNATURE_REVIEW_DID_NOT_COMPARE_PRIOR_EXPECTATION';END IF;
 -- Wrong canonical return revision must roll back every write, not just
 -- mark the worker failed after an outcome or receipt already committed.
 BEGIN
  UPDATE reality_internal.provider_terminal_fixture_control SET force_readback_failure=true;
  PERFORM public.reality_settle_claimed_provider_original_v1(public.fid(106),public.fid(107),public.fid(108),public.fid(109),prep->>'preparation_sha256');
  RAISE EXCEPTION 'TEST_BAD_RETURN_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PROVIDER_SETTLEMENT_ATOMIC_RETURN_CAS_FAILED' THEN RAISE;END IF;END;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 WHERE shift_id=public.fid(102))
 OR EXISTS(SELECT 1 FROM public.universe_events WHERE event_kind='OUTCOME')
 OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=public.fid(106) AND provider_original_settlement IS NOT NULL)
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_ROLLBACK_NOT_ATOMIC';END IF;
 result:=public.reality_settle_claimed_provider_original_v1(public.fid(106),public.fid(107),public.fid(108),public.fid(109),prep->>'preparation_sha256');
 IF result->>'status' IS DISTINCT FROM 'PROVIDER_ORIGINAL_SETTLEMENT_COMMITTED_AWAITING_INDEPENDENT_READBACK'
 OR result->>'revision' IS DISTINCT FROM '8' OR result->>'original_job_completed' IS DISTINCT FROM 'false'
 OR result->>'execution_authorized' IS DISTINCT FROM 'false'
 OR reality_internal.read_provider_neutral_original_settlement_v1(public.fid(101),public.fid(102),source) IS NOT NULL
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_BEFORE_VERIFIER_ACK_INVALID %',result;END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp() WHERE run_id=public.fid(108);
 readback:=reality_internal.read_provider_neutral_original_settlement_v1(public.fid(101),public.fid(102),source);
 IF readback->>'status' IS DISTINCT FROM 'INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK'
 OR readback->>'receipt_sha256' IS DISTINCT FROM result->>'settlement_sha256'
 OR readback#>>'{receipt,ppf_effect_comparison,status}' IS DISTINCT FROM 'FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION'
 OR readback#>>'{receipt,ppf_effect_comparison,expectation_ref}' IS DISTINCT FROM scope->>'reservation_receipt_sha256'
 OR readback#>>'{receipt,ppf_effect_comparison,not_a_model_forecast}' IS DISTINCT FROM 'true'
 OR readback#>>'{receipt,universe_event_id}' IS DISTINCT FROM result->>'universe_event_id'
 OR readback#>>'{verified_experience,source_outcome_event_id}' IS DISTINCT FROM result->>'universe_event_id'
 OR NOT EXISTS(SELECT 1 FROM public.universe_events u WHERE u.event_id::text=result->>'universe_event_id'
  AND u.payload->'learning_chain'=reality_internal.build_verified_settlement_learning_v1(
   u.payload->'verified_experience',u.event_id,u.continuity_root_id,u.worldline_id,
   u.provenance#>>'{continuity_spine,prior_lineage_hash}'))
 OR readback->>'original_job_completed' IS DISTINCT FROM 'true'
 OR reality_internal.read_provider_neutral_original_settlement_v1(public.fid(99),public.fid(102),source) IS NOT NULL
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_INDEPENDENT_READBACK_INVALID %',readback;END IF;
 IF public.reality_settle_claimed_provider_original_v1(public.fid(106),public.fid(107),public.fid(108),public.fid(109),prep->>'preparation_sha256')->>'status'
 IS DISTINCT FROM 'PROVIDER_ORIGINAL_ALREADY_RECORDED_READBACK_REQUIRED'
 OR (SELECT count(*) FROM public.universe_events WHERE event_kind='OUTCOME')<>1
 OR (SELECT count(*) FROM reality_internal.final_loop_transition_receipts_v1 WHERE shift_id=public.fid(102))<>1
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 WHERE shift_id=public.fid(102) AND continuity_revision=8
 AND continuity_head_sha256=result->>'continuity_head_sha256')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE owner_id=public.fid(101)
 AND authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY' AND provider_attempt_scope=scope)
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_REPLAY_OR_AUTHORITY_REGRESSION';END IF;
END $$;
RESET ROLE;
SELECT 'PROVIDER_SETTLEMENT_ATOMIC_RETURN_AND_INDEPENDENT_READBACK_VERIFIED' AS result;

-- Same receipt must reach the existing closeout function, without software
-- artifacts, and only after a completed signed worker on the exact shift.
ALTER TABLE reality_internal.governed_employee_shifts_v1 ADD COLUMN created_at timestamptz DEFAULT clock_timestamp(),
 ADD COLUMN close_report jsonb,ADD COLUMN last_progress_at timestamptz;
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1 ADD COLUMN settled_at timestamptz,ADD COLUMN completion_receipt jsonb;
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(shift_id uuid,step_index integer,source_ref text,state text,proof jsonb,proof_sha256 text,completed_at timestamptz);
INSERT INTO reality_internal.governed_employee_shift_steps_v1(shift_id,step_index,source_ref,state) VALUES
 (public.fid(102),1,NULL,'SOURCE_CHECKED'),(public.fid(102),2,'connector:isolated-transactional:'||public.fid(103),'SOURCE_CHECKED'),
 (public.fid(102),6,NULL,'QUEUED'),(public.fid(102),7,NULL,'QUEUED'),(public.fid(102),8,NULL,'QUEUED');
GRANT SELECT,INSERT,UPDATE ON reality_internal.governed_employee_shift_steps_v1 TO service_role;
\ir ../sql/reality-final-loop-provider-shift-closeout-v1.sql
SET ROLE service_role;
DO $$
DECLARE v jsonb;
BEGIN
 BEGIN
  PERFORM public.reality_close_employee_completion_shift_v1(public.fid(1),public.fid(102),public.fid(108));
  RAISE EXCEPTION 'TEST_FOREIGN_SHIFT_CLOSED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'COMPLETION_EXACT_SIGNED_WORKER_REQUIRED' THEN RAISE;END IF;END;
 -- A finite warrant cannot be picked by the legacy global closeout.
 IF public.reality_close_employee_completion_shift_v1()->>'status' IS DISTINCT FROM 'NO_COMPLETION_BOUND_SHIFT_READY'
 THEN RAISE EXCEPTION 'TEST_FINITE_SHIFT_SELECTED_WITHOUT_EXACT_SCOPE';END IF;
 -- Add a second frozen source with no final receipt; one verified job is
 -- insufficient to close the shift. Restore the disposable fixture only.
 BEGIN
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope=source_scope||jsonb_build_array(
   jsonb_build_object('source_ref','connector:isolated-transactional:'||public.fid(199),'step_index',3)) WHERE shift_id=public.fid(102);
  INSERT INTO reality_internal.governed_employee_shift_steps_v1(shift_id,step_index,source_ref,state)
   VALUES(public.fid(102),3,'connector:isolated-transactional:'||public.fid(199),'SOURCE_CHECKED');
  v:=public.reality_close_employee_completion_shift_v1(public.fid(101),public.fid(102),public.fid(108));
  IF v->>'status' IS DISTINCT FROM 'COMPLETION_WAITING_FOR_FINAL_JOB_RECEIPTS'
  OR EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 WHERE shift_id=public.fid(102) AND closed_at IS NOT NULL)
  THEN RAISE EXCEPTION 'TEST_PARTIAL_SHIFT_CLOSED';END IF;
  RAISE EXCEPTION 'ROLL_BACK_DISPOSABLE_EXTRA_SOURCE';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'ROLL_BACK_DISPOSABLE_EXTRA_SOURCE' THEN RAISE;END IF;END;
 v:=public.reality_close_employee_completion_shift_v1(public.fid(101),public.fid(102),public.fid(108));
 IF v->>'status' IS DISTINCT FROM 'EMPLOYEE_SHIFT_EVIDENCE_REPORT'
 OR v->>'authorized_source_job_count' IS DISTINCT FROM '1'
 OR v->>'original_jobs_independently_settled_in_this_shift' IS DISTINCT FROM '1'
 OR v->>'provider_neutral_original_receipt_count' IS DISTINCT FROM '1'
 OR v->>'fully_unattended_shift_verified' IS DISTINCT FROM 'false'
 OR v#>>'{verified_original_receipts,0,receipt_kind}' IS DISTINCT FROM 'PROVIDER_NEUTRAL_ORIGINAL_SETTLEMENT'
 OR v#>>'{verified_original_receipts,0,settlement_receipt_sha256}' IS DISTINCT FROM
  (SELECT provider_original_settlement_sha256 FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=public.fid(106))
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 WHERE shift_id=public.fid(102)
  AND closed_at IS NOT NULL AND status='ENDED_WITH_VERIFIED_JOB' AND close_report=v)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1 WHERE shift_id=public.fid(102)
  AND state='SETTLED' AND completion_receipt=v)
 THEN RAISE EXCEPTION 'PROVIDER_SHIFT_CLOSEOUT_RECEIPT_INVALID %',v;END IF;
 IF public.reality_close_employee_completion_shift_v1(public.fid(101),public.fid(102),public.fid(108))->>'status'
 IS DISTINCT FROM 'NO_COMPLETION_BOUND_SHIFT_READY'
 THEN RAISE EXCEPTION 'TEST_SHIFT_CLOSED_TWICE';END IF;
END $$;
RESET ROLE;
SELECT 'PROVIDER_ORIGINAL_INCLUDED_IN_EXACT_SHIFT_CLOSEOUT_RECEIPT_VERIFIED' AS result;
