-- Passive only: no plans, trial/intake/grant rows, secrets, schedules, or wakes.
BEGIN;
DO $dormant$ BEGIN
 IF EXISTS (SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_v1) THEN
  RAISE EXCEPTION 'Passive qualification requires an empty trial meter';
 END IF;
END $dormant$;
CREATE TABLE reality_internal.isolate_github_trial_owner_reviews_v1 (
 trial_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 deployment_id text NOT NULL CHECK(deployment_id ~ '^dpl_[A-Za-z0-9]{8,96}$'),
 review_from timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK(expires_at>review_from AND expires_at<=review_from+interval '30 minutes'),
 approved_at timestamptz,
 approved_session_sha256 text CHECK(approved_session_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 approval_receipt_sha256 text CHECK(approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 revoked_at timestamptz,
 revoked_session_sha256 text CHECK(revoked_session_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 UNIQUE(owner_id,deployment_id),
 CHECK((approved_at IS NULL)=(approved_session_sha256 IS NULL) AND
       (approved_at IS NULL)=(approval_receipt_sha256 IS NULL)),
 CHECK((revoked_at IS NULL)=(revoked_session_sha256 IS NULL))
);
CREATE FUNCTION reality_internal.protect_isolate_github_trial_owner_review_v1()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path='' AS $protect$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.approved_at IS NOT NULL OR NEW.revoked_at IS NOT NULL THEN
   RAISE EXCEPTION 'A new review must be dormant and undecided';
  END IF;
  RETURN NEW;
 END IF;
 IF (OLD.trial_id,OLD.owner_id,OLD.deployment_id,OLD.review_from,OLD.expires_at)
   IS DISTINCT FROM (NEW.trial_id,NEW.owner_id,NEW.deployment_id,NEW.review_from,NEW.expires_at)
  OR (OLD.approved_at IS NOT NULL AND
      (OLD.approved_at,OLD.approved_session_sha256,OLD.approval_receipt_sha256)
      IS DISTINCT FROM (NEW.approved_at,NEW.approved_session_sha256,NEW.approval_receipt_sha256))
  OR (OLD.revoked_at IS NOT NULL AND
      (OLD.revoked_at,OLD.revoked_session_sha256) IS DISTINCT FROM (NEW.revoked_at,NEW.revoked_session_sha256)) THEN
  RAISE EXCEPTION 'Exact staged review and recorded owner decision are immutable';
 END IF;
 RETURN NEW;
END $protect$;
REVOKE ALL ON FUNCTION reality_internal.protect_isolate_github_trial_owner_review_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER protect_isolate_github_trial_owner_review_v1
BEFORE INSERT OR UPDATE ON reality_internal.isolate_github_trial_owner_reviews_v1 FOR EACH ROW
EXECUTE FUNCTION reality_internal.protect_isolate_github_trial_owner_review_v1();
ALTER TABLE reality_internal.isolate_github_trial_owner_reviews_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_github_trial_owner_reviews_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_isolate_github_trial_owner_consent_v1(
 p_owner uuid,p_deployment text,p_session_sha256 text,p_action text,p_fingerprint text
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $review$
DECLARE
 v reality_internal.isolate_github_trial_owner_reviews_v1%ROWTYPE;
 fp text; approval text; captured_at timestamptz;
 scope_constant constant text:='github-work:1388852445|public-issues-and-prs-read-only|20-each|compact-evidence-and-selected-chat-followup-to-openai|gpt-5.4-2026-03-05|1000000-microusd|8-calls|80000-input|24000-output|isolated-github-only-v1';
BEGIN
 IF p_owner IS NULL OR coalesce(p_deployment,'') !~ '^dpl_[A-Za-z0-9]{8,96}$'
 OR coalesce(p_session_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
 OR coalesce(p_action,'') NOT IN ('read','approve','revoke') THEN RETURN NULL; END IF;
 SELECT * INTO v FROM reality_internal.isolate_github_trial_owner_reviews_v1
  WHERE owner_id=p_owner AND deployment_id=p_deployment FOR UPDATE;
 captured_at:=clock_timestamp();
 IF NOT FOUND OR v.review_from>captured_at OR v.expires_at<=captured_at THEN RETURN NULL; END IF;
 fp:='sha256:'||encode(sha256(convert_to(concat_ws('|',scope_constant,v.trial_id::text,p_owner::text,p_deployment,
      extract(epoch FROM v.expires_at)::text,p_session_sha256),'UTF8')),'hex');
 IF p_action<>'read' AND p_fingerprint IS DISTINCT FROM fp THEN RETURN NULL; END IF;
 IF p_action='approve' THEN
  IF v.revoked_at IS NOT NULL THEN RETURN NULL; END IF;
  IF v.approved_at IS NULL THEN
   approval:='sha256:'||encode(sha256(convert_to(concat_ws('|','owner-consent-v1',fp,extract(epoch FROM captured_at)::text),'UTF8')),'hex');
   UPDATE reality_internal.isolate_github_trial_owner_reviews_v1 SET
    approved_at=captured_at,approved_session_sha256=p_session_sha256,approval_receipt_sha256=approval
    WHERE trial_id=v.trial_id RETURNING * INTO v;
  ELSIF v.approved_session_sha256 IS DISTINCT FROM p_session_sha256 THEN
   RETURN NULL;
  END IF;
 ELSIF p_action='revoke' AND v.revoked_at IS NULL THEN
  UPDATE reality_internal.isolate_github_trial_owner_reviews_v1 SET revoked_at=captured_at,
   revoked_session_sha256=p_session_sha256 WHERE trial_id=v.trial_id RETURNING * INTO v;
  UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET revoked_at=coalesce(revoked_at,captured_at)
   WHERE trial_id=v.trial_id AND owner_id=p_owner AND deployment_id=p_deployment;
  UPDATE reality_internal.isolate_github_evidence_capture_intents_v1
   SET revoked_at=captured_at WHERE trial_id=v.trial_id AND owner_id=p_owner AND revoked_at IS NULL;
 END IF;
 RETURN jsonb_build_object('scope_fingerprint',fp,'expires_at',v.expires_at,
  'state',CASE WHEN v.revoked_at IS NOT NULL THEN 'REVOKED'
               WHEN v.approved_at IS NOT NULL THEN 'APPROVED' ELSE 'PENDING' END,
  'approval_receipt',v.approval_receipt_sha256);
END $review$;
REVOKE ALL ON FUNCTION public.reality_isolate_github_trial_owner_consent_v1(uuid,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_github_trial_owner_consent_v1(uuid,text,text,text,text) TO service_role;

CREATE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path='' AS $binding$
DECLARE consent reality_internal.isolate_github_trial_owner_reviews_v1%ROWTYPE;
BEGIN
 IF TG_OP='UPDATE' THEN
  IF (OLD.trial_id,OLD.owner_id,OLD.deployment_id,OLD.capability_sha256,OLD.approved_at,OLD.expires_at)
      IS DISTINCT FROM
     (NEW.trial_id,NEW.owner_id,NEW.deployment_id,NEW.capability_sha256,NEW.approved_at,NEW.expires_at)
    OR (OLD.revoked_at IS NOT NULL AND OLD.revoked_at IS DISTINCT FROM NEW.revoked_at) THEN
   RAISE EXCEPTION 'Existing trial authority is immutable';
  END IF;
  RETURN NEW;
 END IF;
 -- A concurrent withdrawal serializes with this exact insertion. No authorization
 -- is inherited from named release approval, session state, or an environment flag.
 SELECT * INTO consent FROM reality_internal.isolate_github_trial_owner_reviews_v1
  WHERE trial_id=NEW.trial_id AND owner_id=NEW.owner_id AND deployment_id=NEW.deployment_id
  FOR SHARE;
 IF NOT FOUND OR consent.approval_receipt_sha256 IS NULL OR consent.revoked_at IS NOT NULL
  OR consent.approved_at<>NEW.approved_at OR NEW.approved_at>clock_timestamp()
  OR consent.expires_at<NEW.expires_at OR NEW.expires_at<=clock_timestamp()
  OR NEW.reserved_microusd<>0 OR NEW.reserved_calls<>0
  OR NEW.reserved_input_tokens<>0 OR NEW.reserved_output_tokens<>0 THEN
  RAISE EXCEPTION 'Exact active GitHub trial owner consent required';
 END IF;
 RETURN NEW;
END $binding$;
REVOKE ALL ON FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER isolate_github_trial_owner_binding_v1
BEFORE INSERT OR UPDATE OF trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at,revoked_at
ON reality_internal.isolate_ppf_openai_trial_v1 FOR EACH ROW
EXECUTE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1();
COMMIT;
