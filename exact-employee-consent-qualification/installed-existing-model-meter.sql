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
CREATE OR REPLACE FUNCTION reality_internal.external_universe_provider_checkpoint_v1(p_event uuid, p_trial uuid, p_phase text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE u reality_internal.external_universe_inquiry_v1%ROWTYPE; entry jsonb;
 request_digest text:=p->>'request_sha256'; p_attempt uuid;
 p_state text:=p->>'state'; p_response jsonb:=nullif(p->'response','null'::jsonb);
BEGIN
 IF p_event IS NULL OR p_trial IS NULL OR coalesce(p_phase,'') NOT IN ('provider_checkpoint_read','provider_checkpoint_write')
 OR jsonb_typeof(p) IS DISTINCT FROM 'object' OR coalesce(request_digest,'') !~ '^sha256:[0-9a-f]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO u FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=p_event FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 entry:=u.provider_handoff->request_digest;
 IF p_phase='provider_checkpoint_read' THEN
  IF (p-'request_sha256')<>'{}'::jsonb THEN RETURN NULL; END IF;
  IF entry IS NOT NULL THEN
   IF entry->>'state'='COMPLETED' THEN RETURN jsonb_build_object('state','COMPLETED','response',entry->'response'); END IF;
   RETURN jsonb_build_object('state','HELD');
  END IF;
  IF u.claim_until<=clock_timestamp() OR u.receipt IS NOT NULL OR EXISTS(
   SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_calls_v1 c WHERE c.trial_id=p_trial AND c.lane='universe'
    AND (u.provider_handoff->c.request_sha256->>'attempt_id' IS DISTINCT FROM c.attempt_id::text
      OR u.provider_handoff->c.request_sha256->>'claim_id' IS DISTINCT FROM u.claim_id::text
      OR u.provider_handoff->c.request_sha256->>'state' IS DISTINCT FROM 'COMPLETED'))
  THEN RETURN jsonb_build_object('state','HELD'); END IF;
  RETURN jsonb_build_object('state','NEW');
 END IF;
 IF (p-ARRAY['request_sha256','attempt_id','state','response'])<>'{}'::jsonb OR entry IS NULL
  OR coalesce(p->>'attempt_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN RETURN NULL; END IF;
 p_attempt:=(p->>'attempt_id')::uuid;
 IF p_attempt IS NULL OR coalesce(p_state,'') NOT IN
   ('COMPLETED','PROVIDER_OUTCOME_UNKNOWN','PROVIDER_HTTP_FAILURE','PROVIDER_RESPONSE_NOT_USABLE')
 OR (p_state='COMPLETED' AND (jsonb_typeof(p_response) IS DISTINCT FROM 'object'
   OR (p_response-ARRAY['id','model','status','output'])<>'{}'::jsonb
   OR octet_length(p_response::text)>20000
   OR p_response->>'model' IS DISTINCT FROM 'gpt-5.4-2026-03-05'
   OR p_response->>'status' IS DISTINCT FROM 'completed'
   OR coalesce(p_response->>'id','') !~ '^resp_[A-Za-z0-9_-]{1,120}$'
   OR jsonb_typeof(p_response->'output') IS DISTINCT FROM 'array'))
 OR (p_state<>'COMPLETED' AND p_response IS NOT NULL) THEN RETURN NULL; END IF;

 IF (entry->>'attempt_id') IS DISTINCT FROM p_attempt::text OR NOT EXISTS (
  SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_calls_v1 c WHERE c.trial_id=p_trial AND c.attempt_id=p_attempt
   AND c.lane='universe' AND c.request_sha256=request_digest) THEN RETURN NULL; END IF;
 IF entry->>'state'<>'RESERVED' THEN
  IF entry->>'state'=p_state AND (nullif(entry->'response','null'::jsonb)) IS NOT DISTINCT FROM p_response
  THEN RETURN jsonb_build_object('state',p_state); END IF;
  RETURN NULL;
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET provider_handoff=provider_handoff||
  jsonb_build_object(request_digest,entry||jsonb_build_object('state',p_state,'response',p_response,'recorded_at',clock_timestamp()))
 WHERE event_id=p_event;
 RETURN jsonb_build_object('state',p_state);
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
CREATE TRIGGER isolate_github_trial_owner_binding_v1 BEFORE INSERT OR UPDATE OF
 trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at,revoked_at
 ON reality_internal.isolate_ppf_openai_trial_v1 FOR EACH ROW EXECUTE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1();
