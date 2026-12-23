\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_github_trial_owner_reviews_v1 (
 trial_id uuid PRIMARY KEY, owner_id uuid NOT NULL, deployment_id text NOT NULL,
 review_from timestamptz NOT NULL, expires_at timestamptz NOT NULL,
 approved_at timestamptz, approval_receipt_sha256 text, approved_session_sha256 text, revoked_at timestamptz,
 revoked_session_sha256 text, startup_capture_id uuid, startup_requested_at timestamptz, startup_queued_at timestamptz,
 advisory_review_scope text,
 UNIQUE(owner_id,deployment_id), CHECK(expires_at>review_from AND expires_at<=review_from+interval '30 minutes'));
CREATE TABLE reality_internal.isolate_ppf_openai_trial_v1 (
 singleton boolean NOT NULL DEFAULT true CHECK(singleton), trial_id uuid NOT NULL UNIQUE, owner_id uuid NOT NULL,
 deployment_id text NOT NULL, capability_sha256 text NOT NULL, approved_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK(expires_at>approved_at AND expires_at<=approved_at+interval '30 minutes'),
 revoked_at timestamptz, reserved_microusd integer NOT NULL DEFAULT 0, reserved_calls integer NOT NULL DEFAULT 0,
 reserved_input_tokens integer NOT NULL DEFAULT 0, reserved_output_tokens integer NOT NULL DEFAULT 0,
 EXCLUDE USING gist(tstzrange(approved_at,expires_at,'[)') WITH &&));
CREATE TABLE reality_internal.isolate_ppf_openai_trial_calls_v1 (
 trial_id uuid REFERENCES reality_internal.isolate_ppf_openai_trial_v1(trial_id),
 attempt_id uuid, lane text, request_sha256 text, input_tokens integer, max_output_tokens integer,
 reserved_microusd integer, PRIMARY KEY(trial_id,attempt_id));
CREATE TABLE reality_internal.isolate_github_evidence_capture_intents_v1 (
 capture_id uuid PRIMARY KEY,trial_id uuid NOT NULL REFERENCES reality_internal.isolate_ppf_openai_trial_v1(trial_id),
 owner_id uuid,scope_id uuid,scope_revision text,repository_id text,delegation_activated_at timestamptz,
 allowed_from timestamptz,expires_at timestamptz,revoked_at timestamptz,event_id uuid);
CREATE TABLE reality_internal.external_universe_inquiry_v1 (
 event_id uuid,claim_until timestamptz,claim_id uuid,receipt jsonb,provider_handoff jsonb NOT NULL DEFAULT '{}'::jsonb);
INSERT INTO reality_internal.isolate_github_trial_owner_reviews_v1(trial_id,owner_id,deployment_id,review_from,expires_at,
 approved_at,approval_receipt_sha256,approved_session_sha256)
 VALUES('10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002','dpl_HistoricalFixture',
 now()-interval '2 hours',now()-interval '90 minutes',now()-interval '115 minutes','sha256:'||repeat('b',64),'sha256:'||repeat('c',64));
INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,
 expires_at,reserved_calls,reserved_microusd,reserved_input_tokens,reserved_output_tokens)
 SELECT trial_id,owner_id,deployment_id,'sha256:'||repeat('e',64),approved_at,expires_at,1,49705,2499,1450
 FROM reality_internal.isolate_github_trial_owner_reviews_v1;
\ir hosted-reference.sql
CREATE TRIGGER owner_binding BEFORE INSERT OR UPDATE OF trial_id,owner_id,deployment_id,capability_sha256,
 approved_at,expires_at,revoked_at ON reality_internal.isolate_ppf_openai_trial_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1();
CREATE TRIGGER owner_review BEFORE INSERT OR UPDATE ON reality_internal.isolate_github_trial_owner_reviews_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.protect_isolate_github_trial_owner_review_v1();
CREATE TRIGGER first_capture BEFORE INSERT OR UPDATE OF startup_capture_id,startup_requested_at,startup_queued_at
 ON reality_internal.isolate_github_trial_owner_reviews_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.protect_isolate_github_first_capture_v1();
\set trial_id 10000000-0000-4000-8000-000000000003
\set deployment_id dpl_ExactPreviewNext
SELECT 'sha256:'||encode(sha256(convert_to(repeat('a',64),'UTF8')),'hex') AS capability_digest \gset
\ir ../ops/isolate-discovery/stage-pending-review.sql
\ir ../ops/isolate-discovery/stage-pending-review.sql
\set ON_ERROR_STOP off
\ir ../ops/isolate-discovery/arm-approved-trial.sql
\set ON_ERROR_STOP on
DO $test$
DECLARE state jsonb; new_review jsonb; steps jsonb;
 owner_id uuid:='10000000-0000-4000-8000-000000000002';
 planned uuid:='10000000-0000-4000-8000-000000000003';
 owner_session text:='sha256:'||repeat('d',64);
 preview text:='dpl_ExactPreviewNext';
BEGIN
 IF (SELECT count(*) FROM reality_internal.isolate_ppf_openai_trial_v1)<>1
 OR EXISTS(SELECT 1 FROM reality_internal.isolate_github_evidence_capture_intents_v1)
 THEN RAISE EXCEPTION 'PENDING_ARMS_OR_STARTS_TRIAL'; END IF;
 state:=public.reality_isolate_github_trial_owner_consent_v1(owner_id,preview,owner_session,'read',NULL);
 IF state->>'state' IS DISTINCT FROM 'PENDING'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.isolate_github_trial_owner_reviews_v1
 WHERE trial_id=planned AND deployment_id=preview AND approved_at IS NULL)
 THEN RAISE EXCEPTION 'STAGED_CARD_NOT_MATCHED'; END IF;
 new_review:=public.reality_isolate_github_trial_owner_consent_v1(owner_id,preview,owner_session,'approve',state->>'scope_fingerprint');
 IF new_review->>'state' IS DISTINCT FROM 'APPROVED' THEN RAISE EXCEPTION 'NATIVE_CONSENT_FAILED'; END IF;
 steps:=public.reality_isolate_github_trial_first_publish_v1(owner_id,preview,planned,owner_session,state->>'scope_fingerprint','read');
 IF steps IS NOT NULL THEN RAISE EXCEPTION 'CONSENT_ALONE_STARTED_RUN'; END IF;
 RAISE NOTICE 'PASS planned deployment only; a pending or approved card cannot start or spend';
END $test$;
\ir ../ops/isolate-discovery/arm-approved-trial.sql
\ir ../ops/isolate-discovery/arm-approved-trial.sql
DO $test$
DECLARE s jsonb; go jsonb; again jsonb; held jsonb; seal text:='sha256:'||repeat('c',64);
 session_owner uuid:='10000000-0000-4000-8000-000000000002'; trial uuid:='10000000-0000-4000-8000-000000000003';
 session text:='sha256:'||repeat('d',64); preview text:='dpl_ExactPreviewNext';
BEGIN
 s:=public.reality_isolate_github_trial_owner_consent_v1(session_owner,preview,session,'read',NULL);
 IF (public.reality_isolate_github_trial_first_publish_v1(session_owner,preview,trial,session,s->>'scope_fingerprint','read')->>'status') IS DISTINCT FROM 'READY'
 OR public.reality_isolate_github_trial_first_publish_v1(session_owner,preview,'10000000-0000-4000-8000-000000000001',session,s->>'scope_fingerprint','start') IS NOT NULL
 OR public.reality_isolate_github_trial_first_publish_v1(session_owner,'dpl_DifferentPreview',trial,session,s->>'scope_fingerprint','start') IS NOT NULL
 OR EXISTS(SELECT 1 FROM reality_internal.isolate_github_trial_owner_reviews_v1 WHERE trial_id=trial AND startup_requested_at IS NOT NULL)
 OR (SELECT count(*) FROM reality_internal.isolate_github_evidence_capture_intents_v1)<>1
 OR public.reality_isolate_reserve_ppf_openai_trial_v1(repeat('a',64),trial,session_owner,preview,'chat',NULL,seal,NULL,400) IS NOT NULL
 THEN RAISE EXCEPTION 'ARM_NOT_EXACT_OR_STARTED'; END IF;
 go:=public.reality_isolate_github_trial_first_publish_v1(session_owner,preview,trial,session,s->>'scope_fingerprint','start');
 again:=public.reality_isolate_github_trial_first_publish_v1(session_owner,preview,trial,session,s->>'scope_fingerprint','start');
 IF go->>'status' IS DISTINCT FROM 'READY_FOR_SEND' OR go IS DISTINCT FROM again THEN RAISE EXCEPTION 'START_NOT_EXACT_ONCE'; END IF;
 IF public.reality_isolate_reserve_ppf_openai_trial_v1(repeat('b',64),trial,session_owner,preview,'chat',NULL,seal,NULL,400) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_ATTESTATION_ACCEPTED'; END IF;
 held:=public.reality_isolate_reserve_ppf_openai_trial_v1(repeat('a',64),trial,session_owner,preview,'chat',
  '10000000-0000-4000-8000-000000000004',seal,1000,400);
 IF held->>'status' IS DISTINCT FROM 'TRIAL_CALL_RESERVED' OR (held->>'total_reserved_microusd')::int<>65125
 THEN RAISE EXCEPTION 'PREVIOUS_METER_WAS_NOT_PRESERVED'; END IF;
 PERFORM public.reality_isolate_github_trial_owner_consent_v1(session_owner,preview,session,'revoke',s->>'scope_fingerprint');
 IF public.reality_isolate_reserve_ppf_openai_trial_v1(repeat('a',64),trial,session_owner,preview,'chat',NULL,seal,NULL,400) IS NOT NULL
 THEN RAISE EXCEPTION 'REVOCATION_NOT_ENFORCED'; END IF;
 RAISE NOTICE 'PASS exact owner consent, dormant cap, separate Start, immutable prior reservations and revocation';
END $test$;
