-- After hosted binding proof and fresh Reality Chat consent only.
-- psql variables: deployment_id, trial_id, capability_digest (never plaintext).
-- No wake, start, token count, provider call, grant expansion, or old row update.
BEGIN;
SELECT pg_catalog.set_config('reality.ops.pending_trial_preview', :'deployment_id', true);
SELECT pg_catalog.set_config('reality.ops.pending_trial_identity', :'trial_id', true);
SELECT pg_catalog.set_config('reality.ops.trial_capability_digest', :'capability_digest', true);
DO $arm$
DECLARE
 chosen_deployment text:=pg_catalog.current_setting('reality.ops.pending_trial_preview',true);
 chosen_trial uuid:=pg_catalog.current_setting('reality.ops.pending_trial_identity',true)::uuid;
 capability_digest text:=pg_catalog.current_setting('reality.ops.trial_capability_digest',true);
 review reality_internal.isolate_github_trial_owner_reviews_v1%ROWTYPE;
 review_state jsonb;
BEGIN
 IF current_user<>'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR coalesce(chosen_deployment,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 OR chosen_trial IS NULL OR coalesce(capability_digest,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'EXACT_PASSIVE_ISOLATE_PREVIEW_REQUIRED'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('reality-isolate-github-trial-pending-review',74291));
 IF (SELECT coalesce(sum(reserved_microusd),0)>=1000000
     OR coalesce(sum(reserved_calls),0)>=8
     OR coalesce(sum(reserved_input_tokens),0)>=80000
     OR coalesce(sum(reserved_output_tokens),0)>=24000
     FROM reality_internal.isolate_ppf_openai_trial_v1)
 THEN RAISE EXCEPTION 'EXISTING_SHARED_BUDGET_EXHAUSTED'; END IF;
 SELECT * INTO STRICT review FROM reality_internal.isolate_github_trial_owner_reviews_v1
 WHERE trial_id=chosen_trial AND deployment_id=chosen_deployment FOR UPDATE;
 IF review.approved_at IS NULL OR review.approved_at>clock_timestamp()
 OR review.approval_receipt_sha256 IS NULL OR review.approved_session_sha256 IS NULL
 OR review.revoked_at IS NOT NULL OR review.expires_at<=clock_timestamp()
 OR review.startup_capture_id IS NOT NULL OR review.startup_requested_at IS NOT NULL
 OR review.startup_queued_at IS NOT NULL
 OR review.advisory_review_scope IS DISTINCT FROM 'REVIEW_EXACT_CAPTURE_V1'
 THEN RAISE EXCEPTION 'EXACT_FRESH_REALITY_CHAT_CONSENT_REQUIRED'; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_v1
    WHERE trial_id<>chosen_trial AND revoked_at IS NULL AND expires_at>clock_timestamp())
 OR EXISTS(SELECT 1 FROM reality_internal.isolate_github_evidence_capture_intents_v1
    WHERE trial_id<>chosen_trial AND revoked_at IS NULL AND expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'OTHER_ACTIVE_TRIAL'; END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE trial_id=chosen_trial) THEN
  INSERT INTO reality_internal.isolate_ppf_openai_trial_v1
   (trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at)
  VALUES (chosen_trial,review.owner_id,chosen_deployment,capability_digest,review.approved_at,review.expires_at);
 END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_v1
   WHERE trial_id=chosen_trial AND owner_id=review.owner_id AND deployment_id=chosen_deployment
    AND capability_sha256=capability_digest AND approved_at=review.approved_at AND expires_at=review.expires_at
    AND revoked_at IS NULL AND reserved_calls=0 AND reserved_microusd=0 AND reserved_input_tokens=0
    AND reserved_output_tokens=0)
 THEN RAISE EXCEPTION 'MATCHING_UNSTARTED_CAP_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.isolate_github_evidence_capture_intents_v1 WHERE trial_id=chosen_trial) THEN
  INSERT INTO reality_internal.isolate_github_evidence_capture_intents_v1
   (capture_id,trial_id,owner_id,scope_id,scope_revision,repository_id,delegation_activated_at,allowed_from,expires_at)
  VALUES (pg_catalog.gen_random_uuid(),chosen_trial,review.owner_id,chosen_trial,review.approval_receipt_sha256,
   '1388852445',review.approved_at,review.approved_at,review.expires_at);
 END IF;
 review_state:=public.reality_isolate_github_trial_owner_consent_v1(
  review.owner_id,chosen_deployment,review.approved_session_sha256,'read',NULL);
 IF review_state->>'state' IS DISTINCT FROM 'APPROVED'
 OR (public.reality_isolate_github_trial_first_publish_v1(
   review.owner_id,chosen_deployment,chosen_trial,review.approved_session_sha256,
   review_state->>'scope_fingerprint','read')->>'status') IS DISTINCT FROM 'READY'
 THEN RAISE EXCEPTION 'EXACT_FIRST_PUBLISH_NOT_READY'; END IF;
END $arm$;
COMMIT;
