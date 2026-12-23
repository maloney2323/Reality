\set ON_ERROR_STOP on
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal; CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_backlog_baseline_v1(owner_id uuid,source_inventory_sha256 text,
 manifest_sha256 text,finding_count integer,PRIMARY KEY(owner_id,source_inventory_sha256));
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 approval_receipt_sha256 text,manifest_sha256 text,readiness_sha256 text,approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.fixture_vault(key uuid,secret jsonb);
CREATE TABLE reality_internal.fixture_live_composite(owner_id uuid,inventory_sha256 text,deployment_id text,readiness_sha256 text,expires_at timestamptz);
CREATE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(uuid) RETURNS jsonb LANGUAGE sql AS
 'SELECT secret FROM reality_internal.fixture_vault WHERE key=$1';
CREATE FUNCTION reality_internal.read_current_work_archive_intent_v1(uuid,text,text,text) RETURNS jsonb LANGUAGE sql AS
 'SELECT jsonb_build_object(''status'',''CURRENT_EXACT_WORK_ARCHIVE_INTENT'',''manifest_sha256'',manifest_sha256,
  ''approval_receipt_sha256'',approval_receipt_sha256,''expires_at'',expires_at,''execution_authorized'',false,''provider_fresh_read_authorized'',false)
 FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE (owner_id,inventory_sha256,deployment_id,approval_receipt_sha256)=($1,$2,$3,$4)
  AND revoked_at IS NULL AND expires_at>clock_timestamp()';
CREATE FUNCTION reality_internal.read_current_work_composite_readiness_v1(uuid,text,text,text) RETURNS timestamptz LANGUAGE sql AS
 'SELECT expires_at FROM reality_internal.fixture_live_composite WHERE (owner_id,inventory_sha256,deployment_id,readiness_sha256)=($1,$2,$3,$4)
 AND expires_at>clock_timestamp()';
\ir reality-isolate-work-archive-signed-bridge-v1.sql

-- Disposable donor stub: verify exact issuer wire bytes before generating the
-- same canonical envelope as the source RPC. This never reads a real donor.
CREATE FUNCTION reality_internal.fixture_archive_reply(a jsonb,s text,scope text,inject_members boolean DEFAULT false)
 RETURNS jsonb LANGUAGE plpgsql AS $donor$
DECLARE q jsonb; req text; rec text; sign text; m jsonb;
BEGIN
 req:=concat_ws(chr(10),'reality-work-archive-request-v1',a->>'p_phase','hvkfreoagbrphwghjajw','txqgqqievsttobujcsli',
  a->>'p_owner',a->>'p_inventory',a->>'p_deployment',a->>'p_manifest',a->>'p_key_id',coalesce(a->>'p_approval','-'),
  a->>'p_nonce',a->>'p_expires');
 IF a->>'p_mac' IS DISTINCT FROM encode(extensions.hmac(convert_to(req,'UTF8'),decode(s,'hex'),'sha256'),'hex')
 THEN RAISE EXCEPTION 'request ABI signature mismatch'; END IF;
 q:=jsonb_build_object('status',CASE a->>'p_phase' WHEN 'challenge' THEN 'SIGNED_ARCHIVE_CAPABILITY_CONFIRMED'
  ELSE 'SIGNED_FROZEN_WORK_ARCHIVE_EXPORTED' END,'source_project_ref','hvkfreoagbrphwghjajw','destination_project_ref','txqgqqievsttobujcsli',
  'owner_id',a->'p_owner','inventory_sha256',a->'p_inventory','deployment_id',a->'p_deployment','manifest_sha256',a->'p_manifest',
  'key_id',a->'p_key_id','approval_receipt_sha256',a->'p_approval','nonce',a->'p_nonce','expires',a->'p_expires',
  'source_scope_sha256',scope,'archive_data_read',a->>'p_phase'='export','execution_authorized',false);
 IF a->>'p_phase'='challenge' THEN
  q:=q||jsonb_build_object('capability_valid_until',(a->>'p_expires')::bigint+60);
 END IF;
 IF a->>'p_phase'='export' OR inject_members THEN
  SELECT jsonb_agg(jsonb_build_object('original',i)) INTO m FROM generate_series(1,128) g(i);
  q:=q||jsonb_build_object('members',m);
 END IF;
 rec:='sha256:'||encode(sha256(convert_to(q::text,'UTF8')),'hex');
 sign:=encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-archive-response-v1',req,rec),'UTF8'),decode(s,'hex'),'sha256'),'hex');
 RETURN jsonb_build_object('payload',q,'receipt_sha256',rec,'mac',sign);
END $donor$;

BEGIN;
DO $test$
DECLARE own uuid:=gen_random_uuid(); other uuid:=gen_random_uuid(); slot uuid:=gen_random_uuid(); vault_id uuid:=gen_random_uuid();
 inv text:='sha256:'||repeat('a',64); man text:='sha256:'||repeat('b',64); scope text:='sha256:'||repeat('c',64);
 receipt text:='sha256:'||repeat('d',64); readiness text:='sha256:'||repeat('e',64); key text:=repeat('7',64);
 dep text:='dpl_ExactArchiveFixture'; t timestamptz:=clock_timestamp(); until_at timestamptz:=t+interval '10 minutes';
 packet jsonb; request jsonb; challenge jsonb; proof jsonb; allowed jsonb; export jsonb; validated jsonb;
BEGIN
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(own,inv,man,128);
 INSERT INTO reality_internal.isolate_work_archive_donor_binding_v1 VALUES(own,inv,dep,man,scope,slot,vault_id,until_at,NULL);
 INSERT INTO reality_internal.fixture_vault VALUES(vault_id,jsonb_build_object('purpose','EXACT_BENCHMARK_WORK_ARCHIVE_V1','seed',key));
 IF public.reality_mint_exact_work_archive_export_request_v1(own,inv,dep,receipt) IS NOT NULL
  OR public.reality_mint_exact_work_archive_challenge_v1(other,inv,dep) IS NOT NULL
  OR has_function_privilege('authenticated','public.reality_mint_exact_work_archive_export_request_v1(uuid,text,text,text)','EXECUTE')
  OR has_function_privilege('service_role','reality_internal.verify_exact_work_archive_bridge_response_v1(text,uuid,text,text,text,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'unapproved export, foreign challenge or direct application verifier available'; END IF;
 packet:=public.reality_mint_exact_work_archive_challenge_v1(own,inv,dep);
 request:=packet->'rpc_args';
 IF packet->>'status' IS DISTINCT FROM 'EXACT_WORK_ARCHIVE_CHALLENGE_READY'
  OR packet->>'endpoint' IS DISTINCT FROM 'https://hvkfreoagbrphwghjajw.supabase.co/rest/v1/rpc/reality_work_archive_export_v1'
  OR request->>'p_phase' IS DISTINCT FROM 'challenge' OR request->'p_approval' IS DISTINCT FROM 'null'::jsonb
  OR packet::text LIKE '%'||key||'%' OR packet::text LIKE '%'||vault_id::text||'%'
  OR (request->>'p_expires')::bigint>ceil(extract(epoch FROM clock_timestamp()))::bigint+120
  OR packet IS DISTINCT FROM public.reality_mint_exact_work_archive_challenge_v1(own,inv,dep)
 THEN RAISE EXCEPTION 'malformed/replayed unsafe challenge'; END IF;
 challenge:=reality_internal.fixture_archive_reply(request,key,scope);
 IF public.reality_verify_exact_work_archive_challenge_v1(own,inv,dep,
   reality_internal.fixture_archive_reply(request,key,scope,true)) IS NOT NULL
  OR public.reality_verify_exact_work_archive_challenge_v1(own,inv,dep,
   jsonb_set(challenge,'{mac}',to_jsonb(repeat('f',64)))) IS NOT NULL
 THEN RAISE EXCEPTION 'challenge containing records/tampered proof was accepted'; END IF;
 proof:=public.reality_verify_exact_work_archive_challenge_v1(own,inv,dep,challenge);
 IF proof->>'status' IS DISTINCT FROM 'SIGNED_ARCHIVE_CAPABILITY_CURRENT'
  OR proof->>'capability_receipt_sha256' IS DISTINCT FROM challenge->>'receipt_sha256'
  OR proof->'archive_data_read' IS DISTINCT FROM 'false'::jsonb OR proof?'source_key_id' OR proof?'members'
  OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1)
 THEN RAISE EXCEPTION 'zero-data challenge did not produce safe capability'; END IF;
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(own,inv,dep,receipt,man,readiness,t,until_at,NULL);
 IF public.reality_mint_exact_work_archive_export_request_v1(own,inv,dep,receipt) IS NOT NULL
  OR public.reality_mint_exact_work_archive_challenge_v1(own,inv,dep) IS NOT NULL
 THEN RAISE EXCEPTION 'consent alone opened export or allowed dormant proof rotation'; END IF;
 INSERT INTO reality_internal.fixture_live_composite VALUES(own,inv,dep,readiness,(proof->>'expires_at')::timestamptz);
 allowed:=public.reality_mint_exact_work_archive_export_request_v1(own,inv,dep,receipt);
 request:=allowed->'rpc_args';
 IF allowed->>'status' IS DISTINCT FROM 'EXACT_WORK_ARCHIVE_EXPORT_REQUEST_READY'
  OR request->>'p_phase' IS DISTINCT FROM 'export' OR request->>'p_approval' IS DISTINCT FROM receipt
  OR (request->>'p_expires')::bigint>ceil(extract(epoch FROM clock_timestamp()))::bigint+45
  OR allowed::text LIKE '%'||key||'%' OR allowed::text LIKE '%'||vault_id::text||'%'
  OR allowed IS DISTINCT FROM public.reality_mint_exact_work_archive_export_request_v1(own,inv,dep,receipt)
 THEN RAISE EXCEPTION 'incorrect signed export scope/lease'; END IF;
 export:=reality_internal.fixture_archive_reply(request,key,scope);
 IF reality_internal.verify_exact_work_archive_bridge_response_v1('export',own,inv,dep,readiness,export) IS NOT NULL
 OR reality_internal.verify_exact_work_archive_bridge_response_v1('export',own,inv,dep,receipt,
  reality_internal.fixture_archive_reply(request,key,man)) IS NOT NULL
 THEN RAISE EXCEPTION 'wrong approval or source scope accepted'; END IF;
 validated:=reality_internal.verify_exact_work_archive_bridge_response_v1('export',own,inv,dep,receipt,export);
 IF validated->>'receipt_sha256' IS DISTINCT FROM export->>'receipt_sha256'
 OR jsonb_array_length(validated#>'{payload,members}')<>128
 OR NOT reality_internal.seal_exact_work_archive_export_response_v1(own,inv,dep,receipt,export)
 OR public.reality_mint_exact_work_archive_export_request_v1(own,inv,dep,receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'valid donor response did not seal or was replayable'; END IF;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp();
 IF reality_internal.verify_exact_work_archive_bridge_response_v1('export',own,inv,dep,receipt,export) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked consent still accepted a source reply'; END IF;
 RAISE NOTICE 'PASS no-data donor challenge without consent, exact signed export only after current gates, private stage, revocation and no replay';
END $test$;
ROLLBACK;
