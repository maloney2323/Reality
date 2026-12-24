\set ON_ERROR_STOP on
-- Disposable database ONLY. Use run-native-fixture.sh, never Supabase.
DO $f$ BEGIN
 IF EXISTS(SELECT FROM pg_namespace WHERE nspname='reality_internal') THEN RAISE EXCEPTION 'fixture requires empty disposable cluster'; END IF;
END $f$;
CREATE SCHEMA reality_internal;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean
 LANGUAGE sql AS 'SELECT true';
CREATE TABLE public.universe_events (event_id uuid PRIMARY KEY,
 continuity_root_id uuid NOT NULL, worldline_id uuid NOT NULL, lineage_hash text NOT NULL,parent_event_id uuid);
\ir ../sql/reality-osc-exact-authority-bindings-v1.sql
\ir ../sql/reality-osc-exact-advisory-ledger-v1.sql
\ir ../sql/reality-osc-exact-approval-observation-v1.sql
\ir ../sql/reality-osc-exact-chat-publication-v1.sql
\ir ../sql/reality-osc-current-conversation-v1.sql
CREATE FUNCTION public.fixture_hash(c text) RETURNS text LANGUAGE sql AS 'SELECT ''sha256:''||repeat(c,64)';
DO $native$
DECLARE o uuid:=gen_random_uuid(); z uuid:=gen_random_uuid(); wl uuid:=gen_random_uuid(); e uuid:=gen_random_uuid();
 n uuid:=gen_random_uuid(); ch uuid:=gen_random_uuid(); g uuid:=gen_random_uuid(); tip uuid:=gen_random_uuid();
 k text:=public.fixture_hash('a'); d text:=public.fixture_hash('b'); h text:=public.fixture_hash('c');
 at timestamptz:=clock_timestamp()-interval '5 seconds'; end_at timestamptz:=clock_timestamp()+interval '15 minutes';
 deployment text:='dpl_onlyDisposable1234'; model text:='gpt-5.4-2026-03-05'; loc jsonb; s jsonb; p jsonb;
 scope jsonb; basis jsonb; req jsonb; card jsonb; a jsonb; cp jsonb; q jsonb; r jsonb; receipt jsonb; staged_result jsonb; pointer jsonb; post jsonb; obs jsonb; observed jsonb;
 resp jsonb; advice jsonb:='{"next_judgment":{"disposition":"WAIT"},"owner_conversation":{"message":"Fixture text from saved advisory","why_contact_now":"Fixture rationale","evidence":["fixture-observation"]}}'; first_receipt jsonb; final_receipt jsonb;
BEGIN
 IF has_function_privilege('service_role','public.reality_osc_chat_confirm_exact_cap_v1(jsonb)','EXECUTE')
   OR has_function_privilege('service_role','public.reality_osc_ingest_verified_wake_v1(uuid,jsonb,jsonb)','EXECUTE')
   OR has_function_privilege('authenticated','public.reality_osc_exact_advisory_ledger_v1(text,jsonb)','EXECUTE')
   OR has_function_privilege('reality_osc_worker','public.reality_osc_list_current_conversation_v1(uuid,uuid)','EXECUTE')
   OR NOT has_function_privilege('reality_osc_chat_issuer','public.reality_osc_list_current_conversation_v1(uuid,uuid)','EXECUTE')
   OR has_function_privilege('service_role','public.reality_osc_read_exact_approval_observation_v1(jsonb)','EXECUTE')
   OR has_function_privilege('service_role','public.reality_osc_exact_advisory_ledger_v1(text,jsonb)','EXECUTE')
   OR has_function_privilege('reality_osc_worker','public.reality_osc_chat_confirm_exact_cap_v1(jsonb)','EXECUTE')
   OR has_function_privilege('reality_osc_wake_intake','public.reality_osc_exact_advisory_ledger_v1(text,jsonb)','EXECUTE')
   OR NOT has_function_privilege('reality_osc_worker','public.reality_osc_issuer_bind_exact_quote_v1(jsonb)','EXECUTE')
   OR NOT has_function_privilege('reality_osc_wake_intake','public.reality_osc_read_exact_approval_observation_v1(jsonb)','EXECUTE')
   OR has_table_privilege('service_role','reality_internal.osc_confirmed_owner_caps_v1','INSERT')
   OR NOT has_function_privilege('reality_osc_wake_intake','public.reality_osc_ingest_verified_wake_v1(uuid,jsonb,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'privilege separation failed'; END IF;
 INSERT INTO public.universe_events VALUES(tip,z,wl,substr(h,8),NULL);
 loc:=jsonb_build_object('eventId',e,'deliveryNonce',n,'deployment',deployment);
 s:=loc||jsonb_build_object('owner',o,'root',z,'worldline',wl,'obligation','system:'||z::text,'head',h,'revision',1,
  'authorityDoc',public.fixture_hash('d'),'ledgerScope',public.fixture_hash('e'),'wake',e,'observedAt',at,
  'subjectKind','SYSTEM_SCOPE','verified_signed_delivery',true,'obligationOpen',false,
  'effect','READ_ONLY_OPERATIONAL_ADVISORY','current',true,'scope_verified',true,'read_only',true,
  'execution_authorized',false,'installation_authorized',false,'expiresAt',end_at,'channelId',ch,
  'deliveryReceipt',public.fixture_hash('f'),'projectionDigest',public.fixture_hash('1'),
  'status','CURRENT_SIGNED_OPERATIONAL_ADVISORY_SCOPE');
 scope:=reality_internal.osc_scope_identity_v1(s);
 p:=scope||jsonb_build_object('canonical',true,'evidence',jsonb_build_array(
  jsonb_build_object('id','fixture-observation','readAuthorized',true,'scopedTo',s->'ledgerScope')));
 IF public.reality_osc_ingest_verified_wake_v1(g,s,p) THEN RAISE EXCEPTION 'admitted without issuer grant'; END IF;
 IF NOT public.reality_osc_issuer_register_read_grant_v1(s||jsonb_build_object('grantId',g,
  'notAfter',end_at,'standingMandate',true,'ownerPolicyMaxCents',50)) THEN RAISE EXCEPTION 'read grant rejected'; END IF;
 IF NOT public.reality_osc_ingest_verified_wake_v1(g,s,p) OR NOT public.reality_osc_ingest_verified_wake_v1(g,s,p)
 OR public.reality_osc_ingest_verified_wake_v1(g,s||jsonb_build_object('projectionDigest',public.fixture_hash('2')),p)
 THEN RAISE EXCEPTION 'duplicate admission mismatch'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('scope',loc) IS DISTINCT FROM s
 OR public.reality_osc_exact_advisory_ledger_v1('scope',loc||jsonb_build_object('deliveryNonce',gen_random_uuid())) IS NOT NULL
 THEN RAISE EXCEPTION 'scope lookup mismatch'; END IF;
 basis:=jsonb_build_object('loc',loc,'scope',scope,'deliveryReceipt',s->>'deliveryReceipt','projectionDigest',s->>'projectionDigest');
 req:=basis||jsonb_build_object('key',k,'requestDigest',d,'model',model,'channelId',ch,
   'provider','OPENAI','effect','READ_ONLY_OPERATIONAL_ADVISORY');
 IF public.reality_osc_exact_advisory_ledger_v1('projection',basis) IS DISTINCT FROM p
 OR (public.reality_osc_exact_advisory_ledger_v1('prepare_reasoning',req)->>'status') IS DISTINCT FROM 'OSC_EXACT_REQUEST_STAGED_NOT_APPROVED'
 OR public.reality_osc_exact_advisory_ledger_v1('read_permit',req) IS NOT NULL
 THEN RAISE EXCEPTION 'projection/pre-approval separation failed'; END IF;
 staged_result:=public.reality_osc_exact_advisory_ledger_v1('prepare_reasoning',req);
 SELECT public.reality_osc_chat_exact_card_v1(o,ch,request_id) INTO card FROM reality_internal.osc_exact_reasoning_requests_v1;
 IF card->>'status' IS DISTINCT FROM 'OSC_EXACT_REASONING_REQUEST_CURRENT'
 OR card->'requestId' IS DISTINCT FROM staged_result->'requestId'
 OR card->'fingerprint' IS DISTINCT FROM staged_result->'fingerprint'
 OR staged_result->>'execution_authorized' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'card missing'; END IF;
 pointer:=jsonb_build_object('requestId',card->'requestId','fingerprint',card->'fingerprint',
  'owner',o,'channelId',ch,'kind','OSC_EXACT_REASONING_APPROVAL');
 IF public.reality_osc_list_exact_chat_pointers_v1(o,ch) IS DISTINCT FROM '[]'::jsonb
 OR public.reality_osc_publish_exact_chat_pointer_v1(pointer||jsonb_build_object('channelId',gen_random_uuid())) IS NOT NULL
 THEN RAISE EXCEPTION 'unpublished or wrong-owner card exposed'; END IF;
 post:=public.reality_osc_publish_exact_chat_pointer_v1(pointer);
 IF post->>'status' IS DISTINCT FROM 'OSC_EXACT_CHAT_APPROVAL_POSTED_OR_RECOVERED'
 OR public.reality_osc_publish_exact_chat_pointer_v1(pointer) IS DISTINCT FROM post
 OR public.reality_osc_list_exact_chat_pointers_v1(o,ch) IS DISTINCT FROM jsonb_build_array(card->'requestId')
 OR public.reality_osc_list_exact_chat_pointers_v1(gen_random_uuid(),ch) IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'card publication lost, duplicated or crossed owner scope'; END IF;
 cp:=jsonb_build_object('owner',o,'channelId',ch,'requestId',card->>'requestId','fingerprint',card->>'fingerprint',
  'requestDigest',d,'capCents',4,'issuerDecisionReceipt',public.fixture_hash('2'),'approvalSurface','REALITY_CHAT','explicitOwnerAction',true);
 obs:=cp||jsonb_build_object('deployment',deployment);
 IF (public.reality_osc_read_exact_approval_observation_v1(obs)->>'status') IS DISTINCT FROM 'OSC_APPROVAL_OR_QUOTE_PENDING'
 OR public.reality_osc_read_exact_approval_observation_v1(obs||jsonb_build_object('owner',gen_random_uuid())) IS NOT NULL
 THEN RAISE EXCEPTION 'early approval observation or owner isolation failed'; END IF;
 IF public.reality_osc_chat_confirm_exact_cap_v1(cp||jsonb_build_object('requestDigest',h)) IS NOT NULL
 THEN RAISE EXCEPTION 'wrong digest was approved'; END IF;
 a:=public.reality_osc_chat_confirm_exact_cap_v1(cp);
 IF a->>'status' IS DISTINCT FROM 'OSC_OWNER_REASONING_APPROVED'
 OR public.reality_osc_chat_confirm_exact_cap_v1(cp) IS DISTINCT FROM a
 OR public.reality_osc_list_exact_chat_pointers_v1(o,ch) IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'exact approval or recovery failed'; END IF;
 req:=req||jsonb_build_object('permitReceipt',a->>'receipt','maxOutputTokens',1200,'requestBytes',8000);
 IF public.reality_osc_exact_advisory_ledger_v1('reserve',req) IS NOT NULL THEN RAISE EXCEPTION 'reserved without quote'; END IF;
 IF (public.reality_osc_read_exact_approval_observation_v1(obs)->>'status') IS DISTINCT FROM 'OSC_EXACT_APPROVAL_AWAITING_QUOTE'
 OR public.reality_osc_read_exact_approval_observation_v1(obs||jsonb_build_object('capCents',8)) IS NOT NULL
 THEN RAISE EXCEPTION 'observation advanced without quote or accepted different cap'; END IF;
 q:=jsonb_build_object('requestId',card->>'requestId','requestDigest',d,'model',model,
   'permitReceipt',a->>'receipt','quoteReceipt',public.fixture_hash('3'),'authority_current',true,
   'priceBasis','openai-gpt54-standard-short-regional-ceiling-v1','inputTokens',6000,'maxOutputTokens',1200,'reserved_microusd',36300);
 IF public.reality_osc_issuer_bind_exact_quote_v1(q||jsonb_build_object('reserved_microusd',1))
 OR public.reality_osc_issuer_bind_exact_quote_v1(q||jsonb_build_object('inputTokens',250000,'reserved_microusd',707300))
 OR NOT public.reality_osc_issuer_bind_exact_quote_v1(q) THEN RAISE EXCEPTION 'cap not enforced'; END IF;
 observed:=public.reality_osc_read_exact_approval_observation_v1(obs);
 IF observed->>'status' IS DISTINCT FROM 'OSC_EXACT_APPROVAL_AND_QUOTE_CURRENT'
 OR observed->>'eventId' IS DISTINCT FROM e::text OR observed->>'deliveryNonce' IS DISTINCT FROM n::text
 OR observed->>'quoteReceipt' IS DISTINCT FROM q->>'quoteReceipt'
 THEN RAISE EXCEPTION 'observation did not resolve exact approved event'; END IF;
 r:=public.reality_osc_exact_advisory_ledger_v1('reserve',req);
 IF r->>'status' IS DISTINCT FROM 'EXACT_NATIVE_METER_INVOKE_ONCE'
 OR public.reality_osc_exact_advisory_ledger_v1('reserve',req) IS NOT NULL THEN RAISE EXCEPTION 'native reservation failed'; END IF;
 req:=req||jsonb_build_object('invocationId',r->>'invocationId');
 IF (public.reality_osc_exact_advisory_ledger_v1('check_invocation',req)->>'status') IS DISTINCT FROM 'OSC_NATIVE_INVOCATION_CURRENT'
 THEN RAISE EXCEPTION 'pre provider recheck failed'; END IF;
 resp:=jsonb_build_object('status','UNTRUSTED_ADVISORY_ONLY','production_changed',false,'data',
  jsonb_build_object('id','resp_disposable1234','model',model,'usage',jsonb_build_object('input_tokens',6000,'output_tokens',200),'output',
   jsonb_build_array(jsonb_build_object('type','message','content',jsonb_build_array(
     jsonb_build_object('type','output_text','text',advice::text))))));
 IF public.reality_osc_exact_advisory_ledger_v1('record_response',req||jsonb_build_object('response',
   jsonb_set(resp,'{data,usage,input_tokens}','6001'::jsonb))) IS NOT NULL
 THEN RAISE EXCEPTION 'provider usage above quoted input accepted'; END IF;
 IF (public.reality_osc_exact_advisory_ledger_v1('record_response',req||jsonb_build_object('response',resp))->>'status')
   IS DISTINCT FROM 'OSC_NATIVE_RESPONSE_RECORDED'
 OR (public.reality_osc_exact_advisory_ledger_v1('reserve',req)->'response') IS DISTINCT FROM resp
 THEN RAISE EXCEPTION 'save and recover failed'; END IF;
 first_receipt:=jsonb_build_object('source_ref','system:'||z::text,'source','OPERATIONAL_CONTINUITY_READBACK',
  'packet_id','rsp:first','raw_content_digest',public.fixture_hash('4'),'execution_authorized',false,'semantic_accuracy_verified',false);
 final_receipt:=jsonb_build_object('source_ref',k,'source','MODEL_INVESTIGATION','parent_packet_id','rsp:first',
  'raw_content_digest',public.fixture_hash('5'),'execution_authorized',false,'semantic_accuracy_verified',false);
 req:=req||jsonb_build_object('first',first_receipt,'final',final_receipt,'input',public.fixture_hash('4'),
  'output',public.fixture_hash('5'),'advisory',advice,'responseId','resp_disposable1234','originalRemainsOpen',true);
 IF public.reality_osc_exact_advisory_ledger_v1('append_advisory',req||jsonb_build_object('advisory','{}'::jsonb)) IS NOT NULL
 THEN RAISE EXCEPTION 'unrelated output accepted'; END IF;
 receipt:=public.reality_osc_exact_advisory_ledger_v1('append_advisory',req);
 IF receipt->>'durable' IS DISTINCT FROM 'true' OR receipt->>'independently_verified' IS DISTINCT FROM 'false'
  OR public.reality_osc_exact_advisory_ledger_v1('read_advisory',req) IS DISTINCT FROM receipt
  OR public.reality_osc_exact_advisory_ledger_v1('append_advisory',req) IS DISTINCT FROM receipt
 THEN RAISE EXCEPTION 'append verification and exact retry failed'; END IF;
 IF jsonb_array_length(public.reality_osc_list_current_conversation_v1(o,ch)) IS DISTINCT FROM 1
 OR public.reality_osc_list_current_conversation_v1(o,ch)->0->'message' IS DISTINCT FROM advice->'owner_conversation'->'message'
 OR public.reality_osc_list_current_conversation_v1(o,ch)->0->'independently_verified' IS DISTINCT FROM 'false'::jsonb
 OR public.reality_osc_list_current_conversation_v1(o,ch)->0->'receipt' IS DISTINCT FROM receipt->'receipt'
 OR public.reality_osc_list_current_conversation_v1(gen_random_uuid(),ch) IS DISTINCT FROM '[]'::jsonb
 OR public.reality_osc_list_current_conversation_v1(o,gen_random_uuid()) IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'conversation projection was not exact, owner-scoped and once'; END IF;
 INSERT INTO public.universe_events VALUES(gen_random_uuid(),z,wl,repeat('6',64),tip);
 IF public.reality_osc_list_current_conversation_v1(o,ch) IS DISTINCT FROM '[]'::jsonb
  OR public.reality_osc_read_exact_approval_observation_v1(obs) IS NOT NULL
  OR public.reality_osc_exact_advisory_ledger_v1('scope',loc) IS NOT NULL
  OR public.reality_osc_chat_exact_card_v1(o,ch,(card->>'requestId')::uuid) IS NOT NULL
 THEN RAISE EXCEPTION 'old head was still current'; END IF;
 IF NOT public.reality_osc_issuer_revoke_exact_v1('READ_GRANT',g::text)
  OR public.reality_osc_exact_advisory_ledger_v1('read_advisory',req) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked grant still readable'; END IF;
 RAISE NOTICE 'PASS: signed ingress boundary, no-job scope, role isolation, exact approval, cap, metering, receipt recovery, drift and revocation';
END
$native$;
