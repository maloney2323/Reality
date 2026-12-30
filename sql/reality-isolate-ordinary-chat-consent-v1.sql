-- Draft only: exact interactive owner confirmation, no source acquisition,
-- live consent, provider call or ordinary-wide standing authority.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regclass('public.reality_chat_messages') IS NULL
 THEN RAISE EXCEPTION 'ORDINARY_CHAT_ISOLATE_REQUIRED'; END IF;
END $guard$;
CREATE TABLE reality_internal.isolate_ordinary_chat_consents_v1 (
 consent_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 owner_id uuid NOT NULL,deployment_id text NOT NULL,session_sha256 text NOT NULL,
 conversation_id uuid NOT NULL,request_id uuid NOT NULL,message_id uuid NOT NULL,
 content_sha256 text NOT NULL,fingerprint text NOT NULL,
 approved_at timestamptz NOT NULL,expires_at timestamptz NOT NULL,
 lease_id uuid,claimed_at timestamptz,
 UNIQUE(owner_id,conversation_id,request_id),UNIQUE(lease_id),
 CHECK ((lease_id IS NULL)=(claimed_at IS NULL)),CHECK (expires_at>approved_at)
);
CREATE TABLE reality_internal.isolate_ordinary_chat_calls_v1 (
 consent_id uuid NOT NULL REFERENCES reality_internal.isolate_ordinary_chat_consents_v1(consent_id),
 attempt_id uuid NOT NULL,request_sha256 text NOT NULL,
 input_tokens integer NOT NULL CHECK(input_tokens>0),
 max_output_tokens integer NOT NULL CHECK(max_output_tokens BETWEEN 16 AND 4500),
 reserved_microusd integer NOT NULL CHECK(reserved_microusd>0),
 PRIMARY KEY(consent_id,attempt_id),UNIQUE(consent_id,request_sha256)
);
ALTER TABLE reality_internal.isolate_ordinary_chat_consents_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE reality_internal.isolate_ordinary_chat_calls_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_ordinary_chat_consents_v1,reality_internal.isolate_ordinary_chat_calls_v1
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_isolate_ordinary_chat_consent_v1(
 p_owner uuid,p_deployment text,p_session_sha256 text,p_conversation uuid,p_request uuid,
 p_action text,p_fingerprint text,p_message uuid,p_lease uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $approval$
DECLARE
 u public.reality_chat_messages%ROWTYPE;
 c reality_internal.isolate_ordinary_chat_consents_v1%ROWTYPE;
 at_time timestamptz; expiry timestamptz; content_hash text; f text; state text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_conversation IS NULL OR p_request IS NULL
 OR coalesce(p_deployment,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 OR coalesce(p_session_sha256,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_action,'') NOT IN ('read','approve','claim')
 OR (p_action='approve' AND coalesce(p_fingerprint,'')!~'^sha256:[0-9a-f]{64}$')
 OR (p_action<>'approve' AND p_fingerprint IS NOT NULL)
 OR (p_action='claim' AND (p_message IS NULL OR p_lease IS NULL))
 OR (p_action<>'claim' AND (p_message IS NOT NULL OR p_lease IS NOT NULL)) THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('exact-ordinary-chat:'||p_owner::text||':'||p_request::text,0));
 SELECT * INTO u FROM public.reality_chat_messages WHERE user_id=p_owner AND conversation_id=p_conversation
 AND request_id=p_request AND role='user' FOR SHARE;
 IF NOT FOUND OR u.created_at>clock_timestamp() OR char_length(u.content) NOT BETWEEN 1 AND 6000
 OR (SELECT count(*) FROM public.reality_chat_messages WHERE user_id=p_owner AND conversation_id=p_conversation
 AND request_id=p_request)<>1 THEN RETURN NULL; END IF;
 at_time:=clock_timestamp();
 expiry:=u.created_at+interval '30 minutes';
 IF expiry<=at_time THEN RETURN NULL; END IF;
 content_hash:='sha256:'||encode(sha256(convert_to(u.content,'UTF8')),'hex');
 f:='sha256:'||encode(sha256(convert_to(jsonb_build_array('ordinary-chat-exact-consent-v1',p_owner,p_session_sha256,p_deployment,
  p_conversation,p_request,u.id,content_hash,extract(epoch FROM expiry),'gpt-5.4-2026-03-05','shared-1usd-8-calls',
  'private-owner-conversation-and-authorized-context','no-execution-no-tools')::text,'UTF8')),'hex');
 SELECT * INTO c FROM reality_internal.isolate_ordinary_chat_consents_v1 WHERE owner_id=p_owner AND
  conversation_id=p_conversation AND request_id=p_request FOR UPDATE;
 IF FOUND AND(c.fingerprint IS DISTINCT FROM f OR c.expires_at<=at_time) THEN RETURN NULL; END IF;
 IF p_action='claim' THEN
  IF c.consent_id IS NULL OR c.lease_id IS NOT NULL OR p_message<>u.id THEN RETURN NULL; END IF;
  UPDATE reality_internal.isolate_ordinary_chat_consents_v1 SET lease_id=p_lease,claimed_at=at_time
  WHERE consent_id=c.consent_id RETURNING * INTO c;
  state:='ORDINARY_CHAT_CLAIMED';
 ELSIF p_action='approve' THEN
  IF p_fingerprint IS DISTINCT FROM f OR c.lease_id IS NOT NULL THEN RETURN NULL; END IF;
  IF c.consent_id IS NULL THEN
   INSERT INTO reality_internal.isolate_ordinary_chat_consents_v1(owner_id,deployment_id,session_sha256,
    conversation_id,request_id,message_id,content_sha256,fingerprint,approved_at,expires_at)
   VALUES(p_owner,p_deployment,p_session_sha256,p_conversation,p_request,u.id,content_hash,f,at_time,expiry) RETURNING * INTO c;
  END IF;
  state:='ORDINARY_CHAT_APPROVED';
 ELSE
  state:=CASE WHEN c.consent_id IS NULL THEN 'ORDINARY_CHAT_APPROVAL_REQUIRED'
   WHEN c.lease_id IS NOT NULL THEN 'ORDINARY_CHAT_ALREADY_STARTED' ELSE 'ORDINARY_CHAT_APPROVED' END;
 END IF;
 RETURN jsonb_build_object('status',state,'conversation_id',p_conversation,'request_id',p_request,
  'fingerprint',f,'expires_at',expiry,'consent_id',c.consent_id,'lease_id',c.lease_id,
  'execution_authorized',false,'installation_authorized',false,'external_actions_authorized',false);
END $approval$;

CREATE FUNCTION public.reality_isolate_ordinary_chat_meter_v1(
 p_trial uuid,p_owner uuid,p_deployment text,p_lease uuid,p_attempt uuid,
 p_request_sha256 text,p_input_tokens integer,p_max_output_tokens integer
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $meter$
DECLARE c reality_internal.isolate_ordinary_chat_consents_v1%ROWTYPE;
 usd bigint; calls bigint; inp bigint; outp bigint; cost integer;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_trial IS NULL OR p_owner IS NULL OR p_deployment IS NULL OR p_lease IS NULL
 OR coalesce(p_request_sha256,'')!~'^sha256:[0-9a-f]{64}$'
 OR p_max_output_tokens IS NULL OR p_max_output_tokens NOT BETWEEN 16 AND 4500 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('reality:existing-isolate-ppf-shared-budget-v1',0));
 SELECT * INTO c FROM reality_internal.isolate_ordinary_chat_consents_v1 WHERE consent_id=p_trial AND owner_id=p_owner
 AND deployment_id=p_deployment AND lease_id=p_lease AND claimed_at<=clock_timestamp() AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND OR NOT EXISTS(SELECT FROM public.reality_chat_messages u WHERE u.id=c.message_id AND u.user_id=c.owner_id
 AND u.conversation_id=c.conversation_id AND u.request_id=c.request_id AND u.role='user'
 AND c.content_sha256='sha256:'||encode(sha256(convert_to(u.content,'UTF8')),'hex'))
 OR EXISTS(SELECT FROM public.reality_chat_messages u WHERE u.user_id=c.owner_id AND u.conversation_id=c.conversation_id
 AND u.request_id=c.request_id AND u.role='assistant')
 OR EXISTS(SELECT FROM reality_internal.isolate_ordinary_chat_calls_v1 WHERE consent_id=p_trial AND request_sha256=p_request_sha256)
 THEN RETURN NULL; END IF;
 SELECT coalesce(sum(v.usd),0),coalesce(sum(v.calls),0),coalesce(sum(v.inp),0),coalesce(sum(v.outp),0)
 INTO usd,calls,inp,outp FROM (
 SELECT reserved_microusd usd,reserved_calls calls,reserved_input_tokens inp,reserved_output_tokens outp FROM reality_internal.isolate_ppf_openai_trial_v1
 UNION ALL SELECT reserved_microusd,1,input_tokens,max_output_tokens FROM reality_internal.isolate_ordinary_chat_calls_v1
 ) v;
 IF calls>=8 OR outp+p_max_output_tokens>24000 OR inp>=80000 OR usd+(55+248*p_max_output_tokens+9)/10>1000000
 THEN RETURN NULL; END IF;
 IF p_attempt IS NULL AND p_input_tokens IS NULL THEN
  RETURN jsonb_build_object('status','TOKEN_COUNT_ONLY','trial_id',p_trial,'request_sha256',p_request_sha256);
 END IF;
 IF p_attempt IS NULL OR p_input_tokens IS NULL OR p_input_tokens NOT BETWEEN 1 AND 250000 OR inp+p_input_tokens>80000
 THEN RETURN NULL; END IF;
 cost:=(55*p_input_tokens+248*p_max_output_tokens+9)/10;
 IF usd+cost>1000000 OR c.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.isolate_ordinary_chat_calls_v1 VALUES(p_trial,p_attempt,p_request_sha256,p_input_tokens,p_max_output_tokens,cost)
 ON CONFLICT DO NOTHING;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','TRIAL_CALL_RESERVED','trial_id',p_trial,'attempt_id',p_attempt,
 'request_sha256',p_request_sha256,'reserved_microusd',cost,'total_reserved_microusd',usd+cost);
END $meter$;
REVOKE ALL ON FUNCTION public.reality_isolate_ordinary_chat_consent_v1(uuid,text,text,uuid,uuid,text,text,uuid,uuid),
 public.reality_isolate_ordinary_chat_meter_v1(uuid,uuid,text,uuid,uuid,text,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_ordinary_chat_consent_v1(uuid,text,text,uuid,uuid,text,text,uuid,uuid),
 public.reality_isolate_ordinary_chat_meter_v1(uuid,uuid,text,uuid,uuid,text,integer,integer) TO service_role;

-- Preserve the checked source/owner checks and all old reservations. Update
-- only the shared aggregate, under the same lock, not any discovery admission.
DO $share$
DECLARE code text; old text; newer text;
BEGIN
 code:=pg_get_functiondef('public.reality_isolate_reserve_ppf_openai_trial_v1(text,uuid,uuid,text,text,uuid,text,integer,integer)'::regprocedure);
 old:='FROM reality_internal.isolate_ppf_openai_trial_v1;';
 IF length(code)-length(replace(code,old,''))<>length(old)
 OR position('reality:existing-isolate-ppf-shared-budget-v1' in code)=0
 OR position('prior_usd,prior_calls,prior_input,prior_output' in code)=0
 OR position('read_exact_employee_model_event_v1' in code)=0
 THEN RAISE EXCEPTION 'ORDINARY_CHAT_SHARED_METER_BASELINE_UNEXPECTED'; END IF;
 newer:='FROM (SELECT reserved_microusd,reserved_calls,reserved_input_tokens,reserved_output_tokens
 FROM reality_internal.isolate_ppf_openai_trial_v1 UNION ALL SELECT reserved_microusd,1,input_tokens,max_output_tokens
 FROM reality_internal.isolate_ordinary_chat_calls_v1) meter_sum;';
 EXECUTE replace(code,old,newer);
END $share$;
COMMIT;
