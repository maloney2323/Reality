\set ON_ERROR_STOP on
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE SCHEMA vault;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE FUNCTION reality_internal.frozen_work_archive_exact_source_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE vault.decrypted_secrets(id uuid PRIMARY KEY,decrypted_secret text);
CREATE TABLE reality_internal.frozen_work_archive_source_binding_v1(key_id uuid PRIMARY KEY,owner_id uuid,source_owner_id uuid,
 inventory_sha256 text,deployment_id text,manifest_sha256 text,vault_key_id uuid,opaque_members jsonb,
 bound_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.employee_discovery_observations_v1(owner_id uuid,source_ref text,source_identity text,evidence_sha256 text,
 source_family text,disposition text,first_discovered_at timestamptz,production_changed boolean DEFAULT false);
CREATE TABLE reality_internal.riley_native_independent_final_receipts_v1(owner_id uuid,source_ref text,production_changed boolean);
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1(owner_id uuid,original_work_id text,receipt_id uuid PRIMARY KEY,
 source_ref text,final_evidence_sha256 text,outcome text,recorded_at timestamptz,production_changed boolean);
ALTER TABLE reality_internal.governed_original_independent_final_receipts_v1 ENABLE ROW LEVEL SECURITY;
\ir benchmark-receipt.sql
\ir benchmark-historical-resolve.draft.sql
BEGIN;
DO $test$
DECLARE a uuid:=gen_random_uuid(); d uuid:=gen_random_uuid(); k uuid:=gen_random_uuid(); ak uuid:=gen_random_uuid();
 vk uuid:=gen_random_uuid(); avk uuid:=gen_random_uuid(); n uuid:=gen_random_uuid(); r uuid:=gen_random_uuid();
 t timestamptz:=clock_timestamp(); until_at bigint:=floor(extract(epoch from t))::bigint+40;
 inv text:='sha256:'||repeat('1',64); man text:='sha256:'||repeat('2',64); app text:='sha256:'||repeat('3',64);
 proof text:='sha256:'||repeat('4',64); evidence text:='sha256:'||repeat('5',64); seed text:=repeat('8',64);
 dep text:='dpl_ExactHistoricalFixture'; src text:='https://example.test/issues/1';
 member text:='sha256:'||encode(sha256(convert_to('github:issue:1','UTF8')),'hex');
 prefix text; req text; mac text; out jsonb;
BEGIN
 INSERT INTO vault.decrypted_secrets VALUES(vk,jsonb_build_object('purpose','EXACT_BENCHMARK_WORK_VERIFIER_V1','seed',seed)::text);
 INSERT INTO reality_internal.frozen_work_archive_source_binding_v1 VALUES(ak,a,d,inv,dep,man,avk,
  jsonb_build_array(jsonb_build_array(member,evidence,'GITHUB_ISSUE','SETTLED_NO_REPLAY',t)),t-interval '1 min',t+interval '10 min',NULL);
 INSERT INTO reality_internal.work_historical_receipt_scope_v1 VALUES(k,ak,vk,proof,t+interval '10 min',NULL);
 prefix:=concat_ws(chr(10),'hvkfreoagbrphwghjajw','txqgqqievsttobujcsli',a::text,inv,dep,man,k::text);
 req:=concat_ws(chr(10),'reality-work-verifier-receipt-request-v1','challenge',prefix,'-',n::text,until_at::text,'-','-','-');
 mac:=encode(extensions.hmac(convert_to(req,'UTF8'),decode(seed,'hex'),'sha256'),'hex');
 out:=public.reality_work_verifier_receipt_v1('challenge',a,inv,dep,man,k,NULL,n,until_at,NULL,NULL,NULL,mac);
 IF out#>>'{payload,status}' IS DISTINCT FROM 'SIGNED_WORK_VERIFIER_CAPABILITY_CONFIRMED'
 OR (out->'payload')?'evidence' OR out#>'{payload,receipt_read}' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'challenge leaked or required data'; END IF;
 INSERT INTO reality_internal.work_historical_receipt_member_v1 VALUES(k,member,'original-1',r,src,d);
 INSERT INTO reality_internal.employee_discovery_observations_v1 VALUES(d,src,'github:issue:1',evidence,'GITHUB_ISSUE','SETTLED_NO_REPLAY',t);
 INSERT INTO reality_internal.governed_original_independent_final_receipts_v1 VALUES(d,'original-1',r,src,evidence,'SUCCEEDED',t,false);
 req:=concat_ws(chr(10),'reality-work-verifier-receipt-request-v1','read',prefix,app,n::text,until_at::text,member,'original-1',r::text);
 mac:=encode(extensions.hmac(convert_to(req,'UTF8'),decode(seed,'hex'),'sha256'),'hex');
 IF public.reality_work_verifier_receipt_v1('read',a,inv,dep,man,k,NULL,n,until_at,member,'original-1',r,mac) IS NOT NULL
 OR public.reality_work_verifier_receipt_v1('read',a,inv,dep,man,k,app,n,until_at,member,'original-2',r,mac) IS NOT NULL
 THEN RAISE EXCEPTION 'unsigned or wrong original accepted'; END IF;
 out:=public.reality_work_verifier_receipt_v1('read',a,inv,dep,man,k,app,n,until_at,member,'original-1',r,mac);
 IF out#>>'{payload,status}' IS DISTINCT FROM 'SIGNED_WORK_HISTORICAL_RECEIPT_READ'
 OR out#>>'{payload,evidence,final_evidence_sha256}' IS DISTINCT FROM evidence
 OR out#>'{payload,job_readiness_verified}' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'historical read absent or promoted readiness'; END IF;
 DELETE FROM reality_internal.work_historical_receipt_member_v1;
 req:=concat_ws(chr(10),'reality-work-verifier-receipt-request-v1','resolve',prefix,app,n::text,until_at::text,member,'-','-');
 mac:=encode(extensions.hmac(convert_to(req,'UTF8'),decode(seed,'hex'),'sha256'),'hex');
 out:=public.reality_work_verifier_receipt_v1('resolve',a,inv,dep,man,k,app,n,until_at,member,NULL,NULL,mac);
 IF out#>>'{payload,benchmark_receipt_id}' IS DISTINCT FROM r::text
 OR out#>'{payload,job_readiness_verified}' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'hash-only exact resolution failed'; END IF;
 INSERT INTO reality_internal.riley_native_independent_final_receipts_v1 VALUES(d,src,false);
 out:=public.reality_work_verifier_receipt_v1('resolve',a,inv,dep,man,k,app,n,until_at,member,NULL,NULL,mac);
 IF out#>>'{payload,status}' IS DISTINCT FROM 'HISTORICAL_RECEIPT_HOLD' OR (out->'payload')?'evidence'
 THEN RAISE EXCEPTION 'cross-family ambiguity leaked evidence'; END IF;
 DELETE FROM reality_internal.riley_native_independent_final_receipts_v1;
 INSERT INTO reality_internal.governed_original_independent_final_receipts_v1 VALUES(d,'original-2',gen_random_uuid(),src,evidence,'SUCCEEDED',t,false);
 out:=public.reality_work_verifier_receipt_v1('resolve',a,inv,dep,man,k,app,n,until_at,member,NULL,NULL,mac);
 IF out#>>'{payload,status}' IS DISTINCT FROM 'HISTORICAL_RECEIPT_HOLD' OR (out->'payload')?'evidence'
 THEN RAISE EXCEPTION 'same-family ambiguity leaked evidence'; END IF;
 UPDATE reality_internal.work_historical_receipt_scope_v1 SET revoked_at=clock_timestamp();
 IF public.reality_work_verifier_receipt_v1('resolve',a,inv,dep,man,k,app,n,until_at,member,NULL,NULL,mac) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked scope served receipt'; END IF;
 RAISE NOTICE 'PASS no-data challenge, exact signed historical receipt and revocation';
END $test$;
ROLLBACK;
