\set ON_ERROR_STOP on
-- Disposable PostgreSQL, no network. Validates the passive deploy handoff.
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS bool LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_ppf_openai_trial_v1(expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_github_evidence_capture_intents_v1(expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_github_trial_owner_reviews_v1(
 trial_id uuid PRIMARY KEY,owner_id uuid NOT NULL,deployment_id text NOT NULL,
 review_from timestamptz NOT NULL,expires_at timestamptz NOT NULL,
 approved_at timestamptz,approval_receipt_sha256 text,approved_session_sha256 text,revoked_at timestamptz,
 startup_capture_id uuid,startup_requested_at timestamptz,startup_queued_at timestamptz,advisory_review_scope text,
 UNIQUE(owner_id,deployment_id), CHECK(expires_at>review_from AND expires_at<=review_from+interval '30 minutes'));
INSERT INTO reality_internal.isolate_github_trial_owner_reviews_v1(trial_id,owner_id,deployment_id,review_from,expires_at,approved_at,approval_receipt_sha256,approved_session_sha256)
 VALUES(gen_random_uuid(),'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','dpl_oldPreviewProof00',now()-interval '2 hours',now()-interval '90 minutes',
 now()-interval '115 minutes','sha256:'||repeat('b',64),'sha256:'||repeat('c',64));
INSERT INTO reality_internal.isolate_ppf_openai_trial_v1 VALUES(now()-interval '90 minutes',NULL);
CREATE TEMP TABLE previous_readback AS SELECT to_jsonb(r) old FROM reality_internal.isolate_github_trial_owner_reviews_v1 r;
\set deployment_id dpl_newPreviewProof01
\ir ../stage-pending-review.sql
\ir ../stage-pending-review.sql
DO $check$ BEGIN
 IF (SELECT count(*) FROM reality_internal.isolate_github_trial_owner_reviews_v1)<>2 OR
  NOT EXISTS(SELECT FROM reality_internal.isolate_github_trial_owner_reviews_v1 WHERE deployment_id='dpl_newPreviewProof01'
    AND approved_at IS NULL AND approval_receipt_sha256 IS NULL AND startup_capture_id IS NULL
    AND advisory_review_scope='REVIEW_EXACT_CAPTURE_V1' AND expires_at>clock_timestamp())
  OR EXISTS(SELECT FROM previous_readback b WHERE NOT EXISTS(SELECT FROM reality_internal.isolate_github_trial_owner_reviews_v1 r WHERE to_jsonb(r)=b.old))
  OR EXISTS(SELECT FROM reality_internal.isolate_github_evidence_capture_intents_v1)
  OR (SELECT count(*) FROM reality_internal.isolate_ppf_openai_trial_v1)<>1
 THEN RAISE EXCEPTION 'PASSSIVE_REVIEW_BOUNDARY_NOT_PRESERVED'; END IF;
 RAISE NOTICE 'PASS one fresh pending review, old review unchanged, no authorization, meter, or capture created';
END $check$;
\ir hosted-trial-consent-reference.sql
DO $check_preview$
DECLARE r jsonb;
BEGIN
 r:=public.reality_isolate_github_trial_owner_consent_v1(
   'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','dpl_newPreviewProof01','sha256:'||repeat('d',64),'read',NULL);
 IF r->>'state' IS DISTINCT FROM 'PENDING' OR r->>'advisory_review_scope' IS DISTINCT FROM 'REVIEW_EXACT_CAPTURE_V1'
 OR r->>'approval_receipt' IS NOT NULL OR r->>'scope_fingerprint' IS NULL
 THEN RAISE EXCEPTION 'CURRENT_DEPLOYMENT_REVIEW_NOT_READABLE: %',r;END IF;
 IF public.reality_isolate_github_trial_owner_consent_v1(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','dpl_oldPreviewProof00','sha256:'||repeat('d',64),'read',NULL) IS NOT NULL
 OR public.reality_isolate_github_trial_owner_consent_v1(
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','dpl_newPreviewProof01','sha256:'||repeat('d',64),'read',NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'STALE_OR_FOREIGN_OWNER_REVIEW_LEAK'; END IF;
 RAISE NOTICE 'PASS actual owner-card reader returns PENDING on the exact deployment only';
END $check_preview$;
