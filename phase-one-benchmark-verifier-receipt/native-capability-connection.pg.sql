\set ON_ERROR_STOP on
\ir native-receipt.pg.sql
CREATE SCHEMA net;
CREATE TABLE net._http_response(id bigint generated always AS IDENTITY,status_code integer,content_type text,
 timed_out boolean,error_msg text,content text);
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(p_key uuid) RETURNS jsonb LANGUAGE sql AS
 'SELECT decrypted_secret::jsonb FROM vault.decrypted_secrets WHERE id=p_key';
CREATE TABLE reality_internal.isolate_work_archive_donor_binding_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,manifest_sha256 text,key_id uuid,vault_key_id uuid,source_scope_sha256 text,
 expires_at timestamptz,revoked_at timestamptz,PRIMARY KEY(owner_id,inventory_sha256,deployment_id));
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,revoked_at timestamptz,expires_at timestamptz);
-- Same wire ABI. This callback is a fixture, not internet access.
CREATE FUNCTION net.http_post(url text,body jsonb,params jsonb DEFAULT '{}'::jsonb,headers jsonb DEFAULT '{}'::jsonb,timeout_milliseconds integer DEFAULT 5000)
RETURNS bigint LANGUAGE plpgsql AS $mock$
DECLARE result jsonb; rid bigint;
BEGIN
 IF url<>'https://hvkfreoagbrphwghjajw.supabase.co/rest/v1/rpc/reality_work_verifier_receipt_v1'
 OR body->>'p_phase'<>'challenge' OR body->>'p_approval' IS NOT NULL OR body->>'p_receipt' IS NOT NULL
 OR headers?'authorization' THEN RAISE EXCEPTION 'fixture verifier request escaped preapproval scope'; END IF;
 result:=public.reality_work_verifier_receipt_v1(body->>'p_phase',(body->>'p_owner')::uuid,
  body->>'p_inventory',body->>'p_deployment',body->>'p_manifest',(body->>'p_key_id')::uuid,
  body->>'p_approval',(body->>'p_nonce')::uuid,(body->>'p_expires')::bigint,
  body->>'p_member',body->>'p_original',(body->>'p_receipt')::uuid,body->>'p_mac');
 INSERT INTO net._http_response(status_code,content_type,timed_out,content)
 VALUES(200,'application/json',false,result::text) RETURNING id INTO rid;
 RETURN rid;
END $mock$;
\ir isolate-historical-receipt-capability.sql
BEGIN;
DO $test$
DECLARE own uuid:=gen_random_uuid(); ak uuid:=gen_random_uuid(); avk uuid:=gen_random_uuid(); k uuid:=gen_random_uuid(); vk uuid:=gen_random_uuid();
 inv text:='sha256:'||repeat('1',64); man text:='sha256:'||repeat('2',64); ver text:='sha256:'||repeat('3',64);
 arch text:='sha256:'||repeat('4',64); dep text:='dpl_ExactHistoricalChallenge'; h bigint; r jsonb;
BEGIN
 INSERT INTO vault.decrypted_secrets VALUES(vk,jsonb_build_object('purpose','EXACT_BENCHMARK_WORK_VERIFIER_V1','seed',repeat('9',64))::text);
 INSERT INTO reality_internal.frozen_work_archive_source_binding_v1
 VALUES(ak,own,own,inv,dep,man,avk,'[]'::jsonb,clock_timestamp(),clock_timestamp()+interval '10 minutes',NULL);
 INSERT INTO reality_internal.work_historical_receipt_scope_v1 VALUES(k,ak,vk,ver,clock_timestamp()+interval '10 minutes',NULL);
 INSERT INTO reality_internal.isolate_work_archive_donor_binding_v1
 VALUES(own,inv,dep,man,ak,avk,arch,clock_timestamp()+interval '10 minutes',NULL);
 INSERT INTO reality_internal.isolate_work_historical_receipt_capability_v1(
  owner_id,inventory_sha256,deployment_id,manifest_sha256,source_scope_sha256,archive_key_id,key_id,vault_key_id,expires_at)
 VALUES(own,inv,dep,man,ver,ak,k,vk,clock_timestamp()+interval '10 minutes');
 IF has_function_privilege('service_role','reality_internal.dispatch_work_historical_receipt_challenge_v1(uuid,text,text,text)','EXECUTE')
 OR has_function_privilege('authenticated','reality_internal.verify_work_historical_receipt_challenge_v1(uuid,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'diagnostic callable by application'; END IF;
 h:=reality_internal.dispatch_work_historical_receipt_challenge_v1(own,inv,dep,'sb_publishable_fixture_key');
 IF h IS NULL OR h IS DISTINCT FROM reality_internal.dispatch_work_historical_receipt_challenge_v1(own,inv,dep,'sb_publishable_fixture_key')
 THEN RAISE EXCEPTION 'same native diagnostic not recovered'; END IF;
 r:=reality_internal.verify_work_historical_receipt_challenge_v1(own,inv,dep);
 IF r->>'status' IS DISTINCT FROM 'HISTORICAL_RECEIPT_CAPABILITY_VERIFIED' OR r->'receipt_read' IS DISTINCT FROM 'false'::jsonb
 OR r->'job_readiness_verified' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'unsafe or absent hosted proof'; END IF;
 UPDATE net._http_response SET content=jsonb_set(content::jsonb,'{payload,receipt_read}','true'::jsonb)::text WHERE id=h;
 IF reality_internal.verify_work_historical_receipt_challenge_v1(own,inv,dep) IS NOT NULL THEN RAISE EXCEPTION 'tampered proof accepted'; END IF;
END $test$;
ROLLBACK;
