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
CREATE OR REPLACE FUNCTION public.reality_isolate_github_trial_first_publish_v1(p_owner uuid, p_deployment text, p_trial uuid, p_session_sha256 text, p_fingerprint text, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 IF review.advisory_review_scope IS DISTINCT FROM 'REVIEW_EXACT_CAPTURE_V1' THEN RETURN NULL; END IF;
 SELECT count(*),(array_agg(i.capture_id))[1] INTO ready_count,chosen
  FROM reality_internal.isolate_github_evidence_capture_intents_v1 i
  JOIN reality_internal.isolate_ppf_openai_trial_v1 t ON t.trial_id=i.trial_id AND t.owner_id=i.owner_id
  WHERE t.trial_id=p_trial AND i.owner_id=p_owner
   AND t.deployment_id=p_deployment AND t.approved_at=review.approved_at
   AND t.revoked_at IS NULL AND t.expires_at>clock_timestamp()
   AND i.repository_id='1388852445' AND i.revoked_at IS NULL
   AND i.scope_id=review.trial_id AND i.scope_revision=review.approval_receipt_sha256
   AND i.delegation_activated_at=review.approved_at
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
END $function$;
CREATE OR REPLACE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
END $function$;
CREATE OR REPLACE FUNCTION reality_internal.protect_isolate_github_trial_owner_review_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.approved_at IS NOT NULL OR NEW.revoked_at IS NOT NULL THEN
   RAISE EXCEPTION 'A new review must be dormant and undecided';
  END IF;
  RETURN NEW;
 END IF;
 IF (OLD.trial_id,OLD.owner_id,OLD.deployment_id,OLD.review_from,OLD.expires_at,OLD.advisory_review_scope)
   IS DISTINCT FROM (NEW.trial_id,NEW.owner_id,NEW.deployment_id,NEW.review_from,NEW.expires_at,NEW.advisory_review_scope)
  OR (OLD.approved_at IS NOT NULL AND
      (OLD.approved_at,OLD.approved_session_sha256,OLD.approval_receipt_sha256)
      IS DISTINCT FROM (NEW.approved_at,NEW.approved_session_sha256,NEW.approval_receipt_sha256))
  OR (OLD.revoked_at IS NOT NULL AND
      (OLD.revoked_at,OLD.revoked_session_sha256) IS DISTINCT FROM (NEW.revoked_at,NEW.revoked_session_sha256)) THEN
  RAISE EXCEPTION 'Exact staged review and recorded owner decision are immutable';
 END IF;
 RETURN NEW;
END $function$;
CREATE OR REPLACE FUNCTION reality_internal.protect_isolate_github_first_capture_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
END $function$;
CREATE OR REPLACE FUNCTION public.reality_isolate_reserve_ppf_openai_trial_v1(p_capability text, p_trial uuid, p_owner uuid, p_deployment text, p_lane text, p_attempt uuid, p_request_sha256 text, p_input_tokens integer, p_max_output_tokens integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE current_row reality_internal.isolate_ppf_openai_trial_v1%ROWTYPE;
 amount integer; total integer;
 prior_usd bigint; prior_calls bigint; prior_input bigint; prior_output bigint; inquiry reality_internal.external_universe_inquiry_v1%ROWTYPE;
BEGIN
 IF p_capability IS NULL OR p_capability !~ '^[a-f0-9]{64}$'
  OR p_trial IS NULL OR p_owner IS NULL OR p_deployment IS NULL OR p_lane IS NULL
  OR p_lane NOT IN ('universe','chat') THEN RETURN NULL; END IF;
 -- A staged budget is not permission to contact the provider. Lock owner consent
 -- before the budget, in the same order used by withdrawal.
 PERFORM 1 FROM reality_internal.isolate_github_trial_owner_reviews_v1 r
 JOIN reality_internal.isolate_github_evidence_capture_intents_v1 i
  ON i.capture_id=r.startup_capture_id AND i.trial_id=r.trial_id AND i.owner_id=r.owner_id
 WHERE r.trial_id=p_trial AND r.owner_id=p_owner AND r.deployment_id=p_deployment
   AND r.approved_at<=clock_timestamp() AND r.startup_requested_at IS NOT NULL
   AND r.approved_at=i.delegation_activated_at AND i.scope_id=r.trial_id
   AND i.scope_revision=r.approval_receipt_sha256 AND i.repository_id='1388852445'
   AND r.revoked_at IS NULL AND i.revoked_at IS NULL AND i.allowed_from<=clock_timestamp()
   AND least(r.expires_at,i.expires_at)>clock_timestamp()
 FOR SHARE OF r;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Serialize shared meter read and reservation across expired/current windows.
 PERFORM pg_advisory_xact_lock(hashtextextended('reality:existing-isolate-ppf-shared-budget-v1',0));
 SELECT * INTO current_row FROM reality_internal.isolate_ppf_openai_trial_v1
 WHERE singleton AND trial_id=p_trial AND owner_id=p_owner AND deployment_id=p_deployment
  AND capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND approved_at<=clock_timestamp() AND expires_at>clock_timestamp()
 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT coalesce(sum(reserved_microusd),0),coalesce(sum(reserved_calls),0),
  coalesce(sum(reserved_input_tokens),0),coalesce(sum(reserved_output_tokens),0)
 INTO prior_usd,prior_calls,prior_input,prior_output
 FROM reality_internal.isolate_ppf_openai_trial_v1;
 IF prior_usd>=1000000 OR prior_calls>=8 OR prior_input>=80000 THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.isolate_github_evidence_capture_intents_v1 i
 JOIN reality_internal.isolate_github_trial_owner_reviews_v1 r ON r.startup_capture_id=i.capture_id
 WHERE r.trial_id=p_trial AND i.trial_id=p_trial AND i.owner_id=p_owner AND i.revoked_at IS NULL
   AND i.expires_at>clock_timestamp() AND r.expires_at>clock_timestamp()
 FOR SHARE OF i;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_lane='universe' THEN
  SELECT u.* INTO inquiry FROM reality_internal.isolate_github_trial_owner_reviews_v1 r
  JOIN reality_internal.isolate_github_evidence_capture_intents_v1 i ON i.capture_id=r.startup_capture_id
  JOIN reality_internal.external_universe_inquiry_v1 u ON u.event_id=i.event_id
  WHERE r.trial_id=p_trial AND u.claim_until>clock_timestamp() AND u.receipt IS NULL FOR UPDATE OF u;
  IF NOT FOUND OR inquiry.provider_handoff ? p_request_sha256 OR EXISTS (
   SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_calls_v1 c WHERE c.trial_id=p_trial AND c.lane='universe'
   AND (inquiry.provider_handoff->c.request_sha256->>'attempt_id' IS DISTINCT FROM c.attempt_id::text
     OR inquiry.provider_handoff->c.request_sha256->>'claim_id' IS DISTINCT FROM inquiry.claim_id::text
     OR inquiry.provider_handoff->c.request_sha256->>'state' IS DISTINCT FROM 'COMPLETED'))
  THEN RETURN NULL; END IF;
 END IF;
 IF p_request_sha256 IS NULL OR p_request_sha256 !~ '^sha256:[a-f0-9]{64}$'
  OR p_max_output_tokens IS NULL OR p_max_output_tokens NOT BETWEEN 16 AND 4500 THEN RETURN NULL; END IF;
 IF p_attempt IS NULL AND p_input_tokens IS NULL THEN
  -- Free input-token count preflight only; this response cannot authorize generation.
  IF prior_usd+(55+248*p_max_output_tokens+9)/10>1000000
   OR prior_output+p_max_output_tokens>24000 THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('status','TOKEN_COUNT_ONLY','trial_id',p_trial,'request_sha256',p_request_sha256);
 END IF;
 IF p_attempt IS NULL OR p_input_tokens IS NULL OR p_input_tokens NOT BETWEEN 1 AND 250000 THEN RETURN NULL; END IF;
 -- USD per M tokens, including long-context rates and residency uplift:
 -- ceil(5.50 * input + 24.80 * maximum output), in integer microdollars.
 -- Inputs are uncached for reservation purposes and output includes reasoning.
 amount:=(55*p_input_tokens+248*p_max_output_tokens+9)/10;
 IF prior_usd+amount>1000000 OR current_row.expires_at<=clock_timestamp()
  OR prior_input+p_input_tokens>80000
  OR prior_output+p_max_output_tokens>24000
  OR EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_calls_v1
   WHERE trial_id=p_trial AND attempt_id=p_attempt) THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.isolate_ppf_openai_trial_calls_v1
  (trial_id,attempt_id,lane,request_sha256,input_tokens,max_output_tokens,reserved_microusd)
 VALUES(p_trial,p_attempt,p_lane,p_request_sha256,p_input_tokens,p_max_output_tokens,amount);
 UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET reserved_microusd=reserved_microusd+amount,
  reserved_calls=reserved_calls+1,reserved_input_tokens=reserved_input_tokens+p_input_tokens,
  reserved_output_tokens=reserved_output_tokens+p_max_output_tokens
  WHERE trial_id=p_trial;
 total:=prior_usd+amount;
 IF p_lane='universe' THEN
  UPDATE reality_internal.external_universe_inquiry_v1 SET provider_handoff=provider_handoff||
   jsonb_build_object(p_request_sha256,jsonb_build_object('state','RESERVED','attempt_id',p_attempt,
    'claim_id',inquiry.claim_id,'reserved_at',clock_timestamp()))
  WHERE event_id=inquiry.event_id AND claim_id=inquiry.claim_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Exact provider checkpoint lost its inquiry claim'; END IF;
 END IF;
 RETURN jsonb_build_object('status','TRIAL_CALL_RESERVED','trial_id',p_trial,'attempt_id',p_attempt,
  'request_sha256',p_request_sha256,'reserved_microusd',amount,'total_reserved_microusd',total);
END $function$;
