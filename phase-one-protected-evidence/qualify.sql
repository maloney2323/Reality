\set ON_ERROR_STOP on
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'select true';
CREATE TABLE reality_internal.external_outcome_source_allowance_v1(source_grant_id uuid PRIMARY KEY);
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1(receipt_id uuid PRIMARY KEY,owner_id uuid,original_work_id text,installed_commit_sha text,production_changed bool, recorded_at timestamptz,final_evidence_sha256 text,outcome text);
CREATE FUNCTION public.reality_exact_work_verifier_ledger_v1(text,uuid,uuid,text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $stub$
 SELECT CASE WHEN $1=current_setting('fixture.cap',true)
 AND $2::text=current_setting('fixture.owner',true) AND $3::text=current_setting('fixture.target',true)
 AND $4=current_setting('fixture.receipt',true) AND $5='allowance'
 THEN current_setting('fixture.allowance',true)::jsonb ELSE NULL END
$stub$;
\i /repo/phase-one-protected-evidence/settlement-reader.sql
DO $test$
DECLARE o uuid:='11111111-1111-4111-8111-111111111111';t uuid:='22222222-2222-4222-8222-222222222222';
 g uuid:='33333333-3333-4333-8333-333333333333'; rid uuid:='44444444-4444-4444-8444-444444444444';
 other uuid:='55555555-5555-4555-8555-555555555555'; w text:='work:'||repeat('1',32); rev text:=repeat('a',40);
 cap text:=repeat('1',64);r text:='sha256:'||repeat('2',64);c text:='sha256:'||repeat('3',64);
BEGIN
 IF has_table_privilege('authenticated','reality_internal.isolate_exact_settlement_evidence_locator_v1','INSERT')
 OR has_function_privilege('anon','public.reality_read_exact_work_settlement_evidence_v1(text,uuid,uuid,text)','EXECUTE')
 THEN RAISE EXCEPTION 'excess authority'; END IF;
 PERFORM set_config('fixture.cap',cap,true),set_config('fixture.owner',o::text,true),set_config('fixture.target',t::text,true),
 set_config('fixture.receipt',r,true),set_config('fixture.allowance',jsonb_build_object('source_system','reality-independent-work-review',
  'source_grant_id',g,'target_receipt_sha256',r,'target_claim_sha256',c,'source_ref','separate-source')::text,true);
 INSERT INTO reality_internal.external_outcome_source_allowance_v1 VALUES(g);
 INSERT INTO reality_internal.isolate_exact_settlement_evidence_locator_v1 VALUES(g,c,'separate-source',w,rev,rid,now()+interval '2 minutes',NULL);
 INSERT INTO reality_internal.governed_original_independent_final_receipts_v1 VALUES(other,o,w,rev,false,now(),'other-evidence','COMPLETE');
 IF public.reality_read_exact_work_settlement_evidence_v1(cap,o,t,r)->>'status' IS DISTINCT FROM 'SOURCE_INCONCLUSIVE'
 OR public.reality_read_exact_work_settlement_evidence_v1(cap,other,t,r) IS NOT NULL
 OR public.reality_read_exact_work_settlement_evidence_v1(repeat('0',64),o,t,r) IS NOT NULL
 THEN RAISE EXCEPTION 'unsupported or foreign scope admitted'; END IF;
 INSERT INTO reality_internal.governed_original_independent_final_receipts_v1 VALUES(rid,o,w,rev,false,now(),'expected-evidence','COMPLETE');
 IF public.reality_read_exact_work_settlement_evidence_v1(cap,o,t,r)->>'receipt_digest' IS DISTINCT FROM 'expected-evidence'
 THEN RAISE EXCEPTION 'exact silent receipt read failed'; END IF;
 UPDATE reality_internal.isolate_exact_settlement_evidence_locator_v1 SET revoked_at=now();
 IF public.reality_read_exact_work_settlement_evidence_v1(cap,o,t,r) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked source locator admitted'; END IF;
 RAISE NOTICE 'protected settlement: exact match, foreign scope, inconclusive and revocation passed';
END $test$;
