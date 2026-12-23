CREATE OR REPLACE FUNCTION public.reality_isolate_github_trial_owner_consent_v1(p_owner uuid, p_deployment text, p_session_sha256 text, p_action text, p_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 fp:='sha256:'||encode(sha256(convert_to(concat_ws('|',scope_constant,v.advisory_review_scope,v.trial_id::text,p_owner::text,p_deployment,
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
  'approval_receipt',v.approval_receipt_sha256,'advisory_review_scope',v.advisory_review_scope);
END $function$;
