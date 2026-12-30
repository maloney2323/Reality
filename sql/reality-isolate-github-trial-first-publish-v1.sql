-- Passive migration: no trial, authority, capture, or queue write.
BEGIN;
ALTER TABLE reality_internal.isolate_github_trial_owner_reviews_v1
 ADD COLUMN startup_capture_id uuid REFERENCES reality_internal.isolate_github_evidence_capture_intents_v1(capture_id),
 ADD COLUMN startup_requested_at timestamptz,
 ADD COLUMN startup_queued_at timestamptz,
 ADD CONSTRAINT isolate_github_startup_identity_v1 CHECK (
  (startup_capture_id IS NULL)=(startup_requested_at IS NULL) AND
  (startup_queued_at IS NULL OR (startup_requested_at IS NOT NULL AND startup_queued_at>=startup_requested_at)));
CREATE FUNCTION reality_internal.protect_isolate_github_first_capture_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $protect$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.startup_capture_id IS NOT NULL OR NEW.startup_requested_at IS NOT NULL OR NEW.startup_queued_at IS NOT NULL THEN
   RAISE EXCEPTION 'A staged review cannot inherit a first capture or queue receipt';
  END IF;
  RETURN NEW;
 END IF;
 IF (OLD.startup_capture_id IS NOT NULL AND
     (NEW.startup_capture_id,NEW.startup_requested_at) IS DISTINCT FROM (OLD.startup_capture_id,OLD.startup_requested_at))
  OR (OLD.startup_queued_at IS NOT NULL AND NEW.startup_queued_at IS DISTINCT FROM OLD.startup_queued_at) THEN
  RAISE EXCEPTION 'First GitHub capture identity and delivery receipt are immutable';
 END IF;
 RETURN NEW;
END $protect$;
REVOKE ALL ON FUNCTION reality_internal.protect_isolate_github_first_capture_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER protect_isolate_github_first_capture_v1
BEFORE INSERT OR UPDATE OF startup_capture_id,startup_requested_at,startup_queued_at
ON reality_internal.isolate_github_trial_owner_reviews_v1 FOR EACH ROW
EXECUTE FUNCTION reality_internal.protect_isolate_github_first_capture_v1();
CREATE FUNCTION public.reality_isolate_github_trial_first_publish_v1(
 p_owner uuid,p_deployment text,p_trial uuid,p_session_sha256 text,p_fingerprint text,p_mode text
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $launch$
DECLARE authorized jsonb; ready_count integer; chosen uuid;
 review reality_internal.isolate_github_trial_owner_reviews_v1%ROWTYPE;
BEGIN
 IF p_trial IS NULL OR coalesce(p_mode,'') NOT IN ('read','start','confirm')
  OR coalesce(p_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 -- Reuse the original exact session-bound scope validation and its row lock.
 authorized:=public.reality_isolate_github_trial_owner_consent_v1(
  p_owner,p_deployment,p_session_sha256,'read',NULL);
 IF authorized->>'state' IS DISTINCT FROM 'APPROVED'
  OR authorized->>'scope_fingerprint' IS DISTINCT FROM p_fingerprint THEN RETURN NULL; END IF;
 SELECT * INTO review FROM reality_internal.isolate_github_trial_owner_reviews_v1
  WHERE trial_id=p_trial AND owner_id=p_owner AND deployment_id=p_deployment
   AND approved_session_sha256=p_session_sha256 AND revoked_at IS NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF review.startup_queued_at IS NOT NULL THEN
  RETURN jsonb_build_object('status','QUEUED','queued_at',review.startup_queued_at);
 END IF;
 SELECT count(*),(array_agg(i.capture_id))[1] INTO ready_count,chosen
  FROM reality_internal.isolate_github_evidence_capture_intents_v1 i
  JOIN reality_internal.isolate_ppf_openai_trial_v1 t ON t.trial_id=i.trial_id AND t.owner_id=i.owner_id
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=i.owner_id
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=i.delegation_activated_at
   AND g.enabled AND g.expires_at>clock_timestamp()
  WHERE t.trial_id=p_trial AND i.owner_id=p_owner
   AND t.deployment_id=p_deployment AND t.approved_at=review.approved_at
   AND t.revoked_at IS NULL AND t.expires_at>clock_timestamp()
   AND i.repository_id='1388852445' AND i.revoked_at IS NULL
   AND i.allowed_from<=clock_timestamp() AND i.expires_at>clock_timestamp()
   AND (review.startup_capture_id IS NULL OR review.startup_capture_id=i.capture_id);
 IF ready_count<>1 THEN RETURN NULL; END IF;
 IF p_mode='read' THEN RETURN jsonb_build_object('status','READY'); END IF;
 IF p_mode='confirm' THEN
  IF review.startup_capture_id IS DISTINCT FROM chosen THEN RETURN NULL; END IF;
  UPDATE reality_internal.isolate_github_trial_owner_reviews_v1 SET startup_queued_at=clock_timestamp()
   WHERE trial_id=p_trial RETURNING * INTO review;
  RETURN jsonb_build_object('status','QUEUED','queued_at',review.startup_queued_at);
 END IF;
 IF review.startup_capture_id IS NULL THEN
  UPDATE reality_internal.isolate_github_trial_owner_reviews_v1 SET
   startup_capture_id=chosen,startup_requested_at=clock_timestamp() WHERE trial_id=p_trial;
 END IF;
 -- The opaque capture identity stays server-side. Retries use the same idempotency key.
 RETURN jsonb_build_object('status','READY_FOR_SEND','capture_id',chosen);
END $launch$;
REVOKE ALL ON FUNCTION public.reality_isolate_github_trial_first_publish_v1(uuid,text,uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_github_trial_first_publish_v1(uuid,text,uuid,text,text,text) TO service_role;
COMMIT;
