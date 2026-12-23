\set ON_ERROR_STOP on
CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role;
CREATE SCHEMA auth;CREATE SCHEMA reality_internal;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS 'select nullif(current_setting(''test.uid'',true),'''')::uuid';
CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql AS 'select current_setting(''test.role'',true)';
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql AS 'select current_setting(''test.jwt'',true)::jsonb';
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'select true';
CREATE FUNCTION reality_internal.is_current_issued_work_verifier_policy_v1(uuid,uuid,uuid) RETURNS boolean LANGUAGE sql AS 'select current_setting(''test.policy'',true)=''active''';
CREATE TABLE reality_internal.isolate_work_verifier_issued_scope_v1(target_event_id uuid,owner_id uuid,target_receipt_sha256 text,batch_approval_receipt_sha256 text,source_grant_id uuid);
CREATE TABLE reality_internal.isolate_external_outcome_verifier_v1(capability_sha256 text,source_grant_id uuid,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_approved_output_policy_v1(owner_id uuid,inventory_sha256 text,deployment_id text,approval_receipt_sha256 text,manifest_sha256 text,policy_sha256 text);
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(owner_id uuid,inventory_sha256 text,deployment_id text,approval_receipt_sha256 text,manifest_sha256 text,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.fixture_receipts(target uuid PRIMARY KEY,receipt text);
CREATE FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb) RETURNS jsonb
LANGUAGE plpgsql AS $legacy$
BEGIN
 IF $5='record' THEN INSERT INTO reality_internal.fixture_receipts VALUES($3,$4) ON CONFLICT DO NOTHING; END IF;
 RETURN jsonb_build_object('phase',$5,'receipt',$4);
END $legacy$;
REVOKE ALL ON FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb) FROM public,authenticated;
\i /repo/phase-one-verifier-scoped-ledger/ledger.sql
DO $test$
DECLARE
 owner_id uuid:='11111111-1111-4111-8111-111111111111';
 target_id uuid:='22222222-2222-4222-8222-222222222222';
 grant_id uuid:='33333333-3333-4333-8333-333333333333';
 machine uuid:='44444444-4444-4444-8444-444444444444';
 cap text:=repeat('a',64); r text:='sha256:'||repeat('b',64);
 inv text:='sha256:'||repeat('c',64); man text:='sha256:'||repeat('d',64);
 pol text:='sha256:'||repeat('e',64); appr text:='sha256:'||repeat('f',64);
BEGIN
 IF has_function_privilege('anon','public.reality_exact_work_verifier_ledger_v1(text,uuid,uuid,text,text,jsonb)','EXECUTE')
 OR has_function_privilege('service_role','public.reality_exact_work_verifier_ledger_v1(text,uuid,uuid,text,text,jsonb)','EXECUTE')
 OR has_table_privilege('authenticated','reality_internal.isolate_work_verifier_ledger_identity_v1','INSERT')
 THEN RAISE EXCEPTION 'verifier identity privileges are too broad'; END IF;
 PERFORM set_config('test.uid',machine::text,true),set_config('test.role','authenticated',true),
  set_config('test.jwt','{"app_metadata":{"reality_principal":"exact_work_verifier_v1"}}',true),set_config('test.policy','active',true);
 INSERT INTO reality_internal.isolate_work_verifier_ledger_identity_v1 VALUES(machine,owner_id,inv,man,pol,now()+interval '1 hour',NULL);
 INSERT INTO reality_internal.isolate_work_verifier_issued_scope_v1 VALUES(target_id,owner_id,r,appr,grant_id);
 INSERT INTO reality_internal.isolate_external_outcome_verifier_v1 VALUES(
 'sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'),grant_id,now()+interval '1 hour',NULL);
 INSERT INTO reality_internal.isolate_work_approved_output_policy_v1 VALUES(owner_id,inv,'dpl_fixture',appr,man,pol);
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(owner_id,inv,'dpl_fixture',appr,man,now()+interval '1 hour',NULL);
 EXECUTE 'SET LOCAL ROLE authenticated';
 IF public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,r,'allowance','{}')->>'phase' IS DISTINCT FROM 'allowance'
 OR public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,r,'target','{}')->>'phase' IS DISTINCT FROM 'target'
 OR public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,r,'dispatch','{}') IS NOT NULL
 OR public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,inv,'record','{}') IS NOT NULL
 OR public.reality_exact_work_verifier_ledger_v1(repeat('c',64),owner_id,target_id,r,'record','{}') IS NOT NULL
 OR public.reality_exact_work_verifier_ledger_v1(cap,owner_id,machine,r,'record','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'scope mismatch or privileged phase admitted'; END IF;
 PERFORM set_config('test.uid',grant_id::text,true);
 IF public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,r,'record','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'unbound machine admitted'; END IF;
 PERFORM set_config('test.uid',machine::text,true);
 FOR n IN 1..2 LOOP
 IF public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,r,'record','{}')->>'phase' IS DISTINCT FROM 'record'
 THEN RAISE EXCEPTION 'valid machine recording failed'; END IF;
 END LOOP;
 EXECUTE 'RESET ROLE';
 IF (SELECT count(*) FROM reality_internal.fixture_receipts)<>1 THEN RAISE EXCEPTION 'receipt replay duplicated write'; END IF;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=now();
 IF public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,r,'target','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'revoked batch admitted'; END IF;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=NULL,expires_at=now()-interval '1 second';
 IF public.reality_exact_work_verifier_ledger_v1(cap,owner_id,target_id,r,'record','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'expired batch admitted'; END IF;
 RAISE NOTICE 'Exact verifier role, batch/capability binding, scope rejection and replay passed';
END $test$;
