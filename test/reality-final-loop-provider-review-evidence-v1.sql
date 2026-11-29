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
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid PRIMARY KEY,status text,finished_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id uuid,owner_id uuid,shift_id uuid,running_release_sha text,operating_lane text);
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
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(public.fid(5),'FAILED',clock_timestamp()),(public.fid(8),'STARTED',NULL);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(public.fid(8),'preview-governed-employee-shift-worker',NULL,clock_timestamp()+interval '3 minutes');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
 (public.fid(5),public.fid(1),public.fid(2),repeat('a',40),'NORMAL_SIGNED_SHIFT'),
 (public.fid(8),public.fid(1),public.fid(2),repeat('a',40),'NORMAL_SIGNED_SHIFT');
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
