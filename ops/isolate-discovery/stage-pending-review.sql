-- Isolate release handoff. Run only after verifying this exact READY Preview,
-- commit, branch, project, owner-review UI and deployed trial-binding probe.
-- psql variables: deployment_id and trial_id (preselected before deployment).
-- This does not update an old review, meter, source grant, or capture.
BEGIN;
SELECT pg_catalog.set_config('reality.ops.pending_trial_preview', :'deployment_id', true);
SELECT pg_catalog.set_config('reality.ops.pending_trial_identity', :'trial_id', true);
DO $pending$
DECLARE
 current_preview text:=pg_catalog.current_setting('reality.ops.pending_trial_preview',true);
 intended_trial uuid:=pg_catalog.current_setting('reality.ops.pending_trial_identity',true)::uuid;
 expected_owner uuid;
 clock_now timestamptz;
BEGIN
 IF current_user<>'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR coalesce(current_preview,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 OR intended_trial IS NULL
 THEN RAISE EXCEPTION 'EXACT_PASSIVE_ISOLATE_PREVIEW_REQUIRED'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('reality-isolate-github-trial-pending-review',74291));
 IF (SELECT coalesce(sum(reserved_microusd),0)>=1000000
     OR coalesce(sum(reserved_calls),0)>=8
     OR coalesce(sum(reserved_input_tokens),0)>=80000
     OR coalesce(sum(reserved_output_tokens),0)>=24000
     FROM reality_internal.isolate_ppf_openai_trial_v1)
 THEN RAISE EXCEPTION 'EXISTING_SHARED_BUDGET_EXHAUSTED'; END IF;
 clock_now:=pg_catalog.clock_timestamp();
 IF EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_v1
   WHERE revoked_at IS NULL AND expires_at>clock_now)
 OR EXISTS(SELECT 1 FROM reality_internal.isolate_github_evidence_capture_intents_v1
   WHERE revoked_at IS NULL AND expires_at>clock_now)
 OR EXISTS(SELECT 1 FROM reality_internal.isolate_github_trial_owner_reviews_v1
   WHERE revoked_at IS NULL AND expires_at>clock_now AND deployment_id<>current_preview)
 THEN RAISE EXCEPTION 'ACTIVE_TRIAL_SCOPE_MUST_NOT_BE_REPLACED'; END IF;
 -- A historical, authenticated owner identifies the destination only.
 -- Neither an old approval nor its authorization is copied.
 SELECT DISTINCT owner_id INTO STRICT expected_owner
 FROM reality_internal.isolate_github_trial_owner_reviews_v1 WHERE approved_at IS NOT NULL;
 INSERT INTO reality_internal.isolate_github_trial_owner_reviews_v1(
  trial_id,owner_id,deployment_id,review_from,expires_at,advisory_review_scope
 )
 VALUES(intended_trial,expected_owner,current_preview,clock_now,
  clock_now+interval '30 minutes','REVIEW_EXACT_CAPTURE_V1')
 ON CONFLICT(owner_id,deployment_id) DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.isolate_github_trial_owner_reviews_v1
   WHERE trial_id=intended_trial AND owner_id=expected_owner AND deployment_id=current_preview AND approved_at IS NULL
    AND approval_receipt_sha256 IS NULL AND approved_session_sha256 IS NULL AND revoked_at IS NULL
    AND startup_capture_id IS NULL AND startup_requested_at IS NULL AND startup_queued_at IS NULL
    AND review_from<=clock_now AND expires_at>clock_now AND advisory_review_scope='REVIEW_EXACT_CAPTURE_V1')
 THEN RAISE EXCEPTION 'EXACT_PENDING_REVIEW_UNAVAILABLE_DO_NOT_REUSE'; END IF;
END $pending$;
COMMIT;
