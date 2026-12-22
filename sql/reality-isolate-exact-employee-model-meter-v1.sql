-- Reuse the existing isolate-wide meter and provider response checkpoint.
-- This migration creates no approval, trial, source row, provider call or verifier allowance.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR encode(sha256(convert_to(pg_get_functiondef('public.reality_isolate_reserve_ppf_openai_trial_v1(text,uuid,uuid,text,text,uuid,text,integer,integer)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM '0e474892df882efeefb4538f3cf55de572c8b5e2f461e2ec4c6e9c0e6deacb50'
 OR encode(sha256(convert_to(pg_get_functiondef('reality_internal.enforce_isolate_github_trial_owner_binding_v1()'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM 'fba5d495611a71187c11dd54b675c47e544a36bb62c00cc852c3a91de865355c'
 THEN RAISE EXCEPTION 'EXACT_MODEL_METER_BASELINE_REQUIRED'; END IF;
END $guard$;

ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD COLUMN exact_reasoning_trial_id uuid REFERENCES reality_internal.isolate_ppf_openai_trial_v1(trial_id);

ALTER TABLE reality_internal.isolate_ppf_openai_trial_v1
 ADD COLUMN exact_employee_checkpoint_id uuid UNIQUE REFERENCES reality_internal.isolate_employee_evidence_consent_v1(checkpoint_id),
 ADD COLUMN exact_employee_reasoning_approval_sha256 text;
ALTER TABLE reality_internal.isolate_ppf_openai_trial_v1 ADD CONSTRAINT exact_employee_reasoning_approval_shape
 CHECK ((exact_employee_checkpoint_id IS NULL AND exact_employee_reasoning_approval_sha256 IS NULL)
 OR (exact_employee_checkpoint_id IS NOT NULL AND exact_employee_reasoning_approval_sha256 IS NOT NULL
  AND exact_employee_reasoning_approval_sha256 ~ '^sha256:[0-9a-f]{64}$'));

-- The approval writer is not installed by this patch. Application roles have
-- no DML privilege on the private consent row, and cannot stage model authority.
ALTER TABLE reality_internal.isolate_employee_evidence_consent_v1
 ADD COLUMN model_trial_id uuid UNIQUE,
 ADD COLUMN model_approved_at timestamptz,
 ADD COLUMN model_approval_receipt_sha256 text;
ALTER TABLE reality_internal.isolate_employee_evidence_consent_v1 ADD CONSTRAINT exact_model_approval_shape
 CHECK ((model_trial_id IS NULL AND model_approved_at IS NULL AND model_approval_receipt_sha256 IS NULL)
  OR (model_trial_id IS NOT NULL AND model_approved_at IS NOT NULL AND approved_at IS NOT NULL AND
   model_approved_at>=approved_at AND model_approved_at<expires_at AND model_approval_receipt_sha256 IS NOT NULL AND
   model_approval_receipt_sha256~'^sha256:[0-9a-f]{64}$'));
-- Only the currently authenticated owner-approval path may eventually fill
-- the new fields. Once written, this trigger protects them as prior evidence.
CREATE OR REPLACE FUNCTION reality_internal.protect_isolate_employee_evidence_consent_v1()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $protect$
BEGIN
 IF TG_OP='UPDATE' AND
  ((to_jsonb(OLD)-ARRAY['approved_at','approved_session_sha256','approval_receipt_sha256','withdrawn_at','model_trial_id','model_approved_at','model_approval_receipt_sha256'])
   IS DISTINCT FROM
   (to_jsonb(NEW)-ARRAY['approved_at','approved_session_sha256','approval_receipt_sha256','withdrawn_at','model_trial_id','model_approved_at','model_approval_receipt_sha256'])
   OR (OLD.approved_at IS NOT NULL AND (OLD.approved_at,OLD.approved_session_sha256,OLD.approval_receipt_sha256)
    IS DISTINCT FROM (NEW.approved_at,NEW.approved_session_sha256,NEW.approval_receipt_sha256))
   OR (OLD.model_trial_id IS NOT NULL AND (OLD.model_trial_id,OLD.model_approved_at,OLD.model_approval_receipt_sha256)
    IS DISTINCT FROM (NEW.model_trial_id,NEW.model_approved_at,NEW.model_approval_receipt_sha256))
   OR (OLD.withdrawn_at IS NOT NULL AND OLD.withdrawn_at IS DISTINCT FROM NEW.withdrawn_at))
 THEN RAISE EXCEPTION 'EXACT_EVIDENCE_CONSENT_IS_IMMUTABLE'; END IF;
 RETURN NEW;
END $protect$;

CREATE OR REPLACE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE consent reality_internal.isolate_github_trial_owner_reviews_v1%ROWTYPE;
 exact_consent reality_internal.isolate_employee_evidence_consent_v1%ROWTYPE;
BEGIN
 IF TG_OP='UPDATE' THEN
  IF (OLD.trial_id,OLD.owner_id,OLD.deployment_id,OLD.capability_sha256,OLD.approved_at,OLD.expires_at)
      IS DISTINCT FROM
     (NEW.trial_id,NEW.owner_id,NEW.deployment_id,NEW.capability_sha256,NEW.approved_at,NEW.expires_at)
    OR (OLD.exact_employee_checkpoint_id,OLD.exact_employee_reasoning_approval_sha256)
      IS DISTINCT FROM (NEW.exact_employee_checkpoint_id,NEW.exact_employee_reasoning_approval_sha256)
    OR (OLD.revoked_at IS NOT NULL AND OLD.revoked_at IS DISTINCT FROM NEW.revoked_at) THEN
   RAISE EXCEPTION 'Existing trial authority is immutable';
  END IF;
  RETURN NEW;
 END IF;
 IF NEW.exact_employee_checkpoint_id IS NOT NULL THEN
  SELECT * INTO exact_consent FROM reality_internal.isolate_employee_evidence_consent_v1
  WHERE checkpoint_id=NEW.exact_employee_checkpoint_id AND owner_id=NEW.owner_id AND deployment_id=NEW.deployment_id
   AND withdrawn_at IS NULL AND approved_at IS NOT NULL AND model_trial_id=NEW.trial_id
   AND model_approved_at=NEW.approved_at AND model_approval_receipt_sha256=NEW.exact_employee_reasoning_approval_sha256
   AND model_approval_receipt_sha256 IS DISTINCT FROM approval_receipt_sha256
  FOR SHARE;
  IF NOT FOUND OR NEW.approved_at>clock_timestamp() OR NEW.approved_at<exact_consent.approved_at
    OR exact_consent.expires_at<NEW.expires_at OR NEW.expires_at<=clock_timestamp() OR NEW.revoked_at IS NOT NULL
    OR NEW.reserved_microusd<>0 OR NEW.reserved_calls<>0
    OR NEW.reserved_input_tokens<>0 OR NEW.reserved_output_tokens<>0
  THEN RAISE EXCEPTION 'Exact active Work model approval required'; END IF;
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
DROP TRIGGER isolate_github_trial_owner_binding_v1 ON reality_internal.isolate_ppf_openai_trial_v1;
CREATE TRIGGER isolate_github_trial_owner_binding_v1 BEFORE INSERT OR UPDATE OF
 trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at,revoked_at,exact_employee_checkpoint_id,exact_employee_reasoning_approval_sha256
 ON reality_internal.isolate_ppf_openai_trial_v1 FOR EACH ROW EXECUTE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1();
CREATE FUNCTION reality_internal.read_exact_employee_model_event_v1(p_capability text,p_trial uuid,p_owner uuid,p_deployment text)
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $bound$
DECLARE
 t reality_internal.isolate_ppf_openai_trial_v1%ROWTYPE;
 c reality_internal.isolate_employee_evidence_consent_v1%ROWTYPE;
 a reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 s record;
 at_time timestamptz;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO t FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE trial_id=p_trial AND owner_id=p_owner
  AND deployment_id=p_deployment AND exact_employee_checkpoint_id IS NOT NULL AND revoked_at IS NULL
  AND capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.isolate_employee_evidence_consent_v1
 WHERE checkpoint_id=t.exact_employee_checkpoint_id AND owner_id=p_owner AND deployment_id=p_deployment;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO s FROM reality_internal.read_external_observation_source_scope_v1(c.evidence_event_id,p_owner,c.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.isolate_employee_evidence_consent_v1 WHERE checkpoint_id=c.checkpoint_id
  AND approved_at=s.grant_activated_at AND scope_id=s.scope_id AND scope_revision=s.scope_revision AND withdrawn_at IS NULL
  AND approved_session_sha256 IS NOT NULL AND approval_receipt_sha256 IS NOT NULL
  AND model_trial_id=t.trial_id AND model_approved_at=t.approved_at
  AND model_approval_receipt_sha256=t.exact_employee_reasoning_approval_sha256 FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=c.evidence_event_id
  AND owner_id=p_owner AND source_provider='reality-employee-work' AND provider_revision_sha256=c.source_revision
  AND evidence_receipt_sha256=c.evidence_receipt_sha256;
 IF NOT FOUND OR a.observation IS NULL OR a.observation IS DISTINCT FROM
  reality_internal.read_ppf_exact_employee_evidence_v1(a.event_id,p_owner,a.source_ref,a.provider_revision_sha256,a.known_at)
 THEN RETURN NULL; END IF;
 at_time:=clock_timestamp();
 IF t.approved_at<c.approved_at OR t.approved_at>at_time OR least(t.expires_at,c.expires_at,s.expires_at)<=at_time
  OR t.expires_at>least(c.expires_at,s.expires_at) OR t.exact_employee_reasoning_approval_sha256=c.approval_receipt_sha256
 THEN RETURN NULL; END IF;
 IF NOT EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1 u WHERE u.event_id=a.event_id
  AND u.source_scope_id=c.scope_id AND u.source_scope_revision=c.scope_revision AND u.grant_activated_at=c.approved_at
  AND u.exact_reasoning_trial_id=t.trial_id AND u.exact_evidence_checkpoint->>'checkpoint_id'=c.checkpoint_id::text
  AND u.exact_evidence_checkpoint->>'evidence_receipt_sha256'=c.evidence_receipt_sha256
  AND u.exact_evidence_checkpoint#>>'{intake_signal,raw_content_digest}'=
    'sha256:'||encode(sha256(convert_to(to_json(a.observation)::text,'UTF8')),'hex')) THEN RETURN NULL; END IF;
 RETURN a.event_id;
END $bound$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_employee_model_event_v1(text,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_isolate_exact_employee_provider_checkpoint_v1(
 p_capability text,p_trial uuid,p_owner uuid,p_deployment text,p_phase text,p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $checkpoint$
DECLARE e uuid;
BEGIN
 IF p_phase IS NULL OR p_phase NOT IN ('provider_checkpoint_read','provider_checkpoint_write') THEN RETURN NULL; END IF;
 e:=reality_internal.read_exact_employee_model_event_v1(p_capability,p_trial,p_owner,p_deployment);
 IF e IS NULL THEN RETURN NULL; END IF;
 -- Lock the existing shared-meter row before the inquiry, as in reservation.
 PERFORM 1 FROM reality_internal.isolate_ppf_openai_trial_v1 t WHERE t.trial_id=p_trial
  AND t.revoked_at IS NULL AND t.expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_provider_checkpoint_v1(e,p_trial,p_phase,p_payload);
END $checkpoint$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_employee_provider_checkpoint_v1(text,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_employee_provider_checkpoint_v1(text,uuid,uuid,text,text,jsonb)
 TO service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_reserve_ppf_openai_trial_v1(p_capability text, p_trial uuid, p_owner uuid, p_deployment text, p_lane text, p_attempt uuid, p_request_sha256 text, p_input_tokens integer, p_max_output_tokens integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE current_row reality_internal.isolate_ppf_openai_trial_v1%ROWTYPE;
 amount integer; total integer;
 prior_usd bigint; prior_calls bigint; prior_input bigint; prior_output bigint; inquiry reality_internal.external_universe_inquiry_v1%ROWTYPE; exact_event uuid; exact_work boolean;
BEGIN
 IF p_capability IS NULL OR p_capability !~ '^[a-f0-9]{64}$'
  OR p_trial IS NULL OR p_owner IS NULL OR p_deployment IS NULL OR p_lane IS NULL
  OR p_lane NOT IN ('universe','chat') THEN RETURN NULL; END IF;
 exact_work:=EXISTS(SELECT FROM reality_internal.isolate_ppf_openai_trial_v1
  WHERE trial_id=p_trial AND exact_employee_checkpoint_id IS NOT NULL);
 IF exact_work THEN
  IF p_lane<>'universe' THEN RETURN NULL; END IF;
  exact_event:=reality_internal.read_exact_employee_model_event_v1(p_capability,p_trial,p_owner,p_deployment);
  IF exact_event IS NULL THEN RETURN NULL; END IF;
 ELSE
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
 END IF;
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
 IF NOT exact_work THEN
 PERFORM 1 FROM reality_internal.isolate_github_evidence_capture_intents_v1 i
 JOIN reality_internal.isolate_github_trial_owner_reviews_v1 r ON r.startup_capture_id=i.capture_id
 WHERE r.trial_id=p_trial AND i.trial_id=p_trial AND i.owner_id=p_owner AND i.revoked_at IS NULL
   AND i.expires_at>clock_timestamp() AND r.expires_at>clock_timestamp()
 FOR SHARE OF i;
 IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 IF p_lane='universe' THEN
  IF exact_work THEN
   SELECT u.* INTO inquiry FROM reality_internal.external_universe_inquiry_v1 u WHERE u.event_id=exact_event
    AND u.exact_reasoning_trial_id=p_trial AND u.claim_id IS NOT NULL AND u.snapshot_sha256 IS NOT NULL AND u.claim_until>clock_timestamp()
    AND u.receipt IS NULL FOR UPDATE OF u;
  ELSE
  SELECT u.* INTO inquiry FROM reality_internal.isolate_github_trial_owner_reviews_v1 r
  JOIN reality_internal.isolate_github_evidence_capture_intents_v1 i ON i.capture_id=r.startup_capture_id
  JOIN reality_internal.external_universe_inquiry_v1 u ON u.event_id=i.event_id
  WHERE r.trial_id=p_trial AND u.claim_until>clock_timestamp() AND u.receipt IS NULL FOR UPDATE OF u;
  END IF;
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
COMMIT;
