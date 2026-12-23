\set ON_ERROR_STOP 1
BEGIN;
CREATE SCHEMA IF NOT EXISTS reality_internal;
CREATE SCHEMA IF NOT EXISTS auth;
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
END $$;
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql AS $$ SELECT current_setting('fixture.jwt',true)::jsonb $$;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$ SELECT (auth.jwt()->>'sub')::uuid $$;
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,
 planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,state text,mode text,source_scope jsonb);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 request_id uuid,owner_id uuid,shift_id uuid,proposal_fingerprint text,state text,expires_at timestamptz,
 capability_key text,runtime_scope jsonb,scheduled_alias text,approval_receipt_sha256 text,
 approved_at timestamptz,claim_id uuid);
-- These dependency stubs isolate the new authorization transitions. The
-- separate exact preparation tests exercise the real provider input binding.
CREATE FUNCTION reality_internal.exact_prepared_ci_approval_scope_current_v1(uuid,uuid,jsonb)
 RETURNS boolean LANGUAGE sql AS $$ SELECT $3->>'fixture_independent_proof'='present' $$;
CREATE FUNCTION reality_internal.canonical_worker_release_scope_current_v1(uuid,uuid,text,jsonb)
 RETURNS boolean LANGUAGE sql AS $$ SELECT $4->>'fixture_independent_proof'='present' $$;
\ir ../supabase/migrations/20261210231500_owner_internal_start_job_scope_v1.sql
\ir ../sql/reality-governed-benchmark-activation-delegation-v1.sql
GRANT USAGE ON SCHEMA reality_internal,auth TO service_role,authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA reality_internal TO service_role;
SELECT set_config('fixture.owner','11111111-1111-4111-8111-111111111111',true);
SELECT set_config('fixture.shift','22222222-2222-4222-8222-222222222222',true);
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES
 (current_setting('fixture.shift')::uuid,current_setting('fixture.owner')::uuid,'plan',now(),NULL,now()-interval '1 hour',now()+interval '3 hours');
INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES
 (current_setting('fixture.shift')::uuid,current_setting('fixture.owner')::uuid,'plan','ACTIVE',
  'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS','[{"source_ref":"https://github.com/maloney2323/Reality/pull/7"}]');
DO $$ BEGIN
 FOR i IN 1..6 LOOP
  PERFORM set_config('fixture.request'||i,gen_random_uuid()::text,true);
  INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES
   (current_setting('fixture.request'||i)::uuid,current_setting('fixture.owner')::uuid,current_setting('fixture.shift')::uuid,
    'sha256:'||repeat(i::text,64),'PREPARED',now()+interval '10 minutes',
    'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY',
    jsonb_build_object('plan_fingerprint','plan','source_ref','https://github.com/maloney2323/Reality/pull/7',
     'capability_key','INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY',
     'fixture_independent_proof',CASE WHEN i=6 THEN 'absent' ELSE 'present' END,
     'prepared_ci_runner_proof_sha256','sha256:'||repeat('a',64)),
    'fixture.vercel.app',NULL,NULL,NULL,NULL);
 END LOOP;
END $$;
SET LOCAL ROLE service_role;
DO $$ BEGIN
 IF (public.reality_derive_exact_isolated_maintenance_test_approval_v1(current_setting('fixture.request1')::uuid,
  'sha256:'||repeat('1',64)))->>'status' IS DISTINCT FROM 'ISOLATED_TEST_DELEGATION_OR_SCOPE_NOT_CURRENT'
 THEN RAISE EXCEPTION 'ISOLATED_TEST_GRANTED_WITHOUT_OWNER_CONSENT';END IF;
END $$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('fixture.jwt',jsonb_build_object('role','authenticated','sub','99999999-9999-4999-8999-999999999999')::text,true);
DO $$ BEGIN
 IF (public.reality_owner_delegate_isolated_maintenance_tests_v1(current_setting('fixture.shift')::uuid,
  current_setting('fixture.request1')::uuid,'sha256:'||repeat('1',64),'AUTHORIZE_ISOLATED_MAINTENANCE_TESTS_4H_4'))->>'status'
  IS DISTINCT FROM 'ISOLATED_TEST_PARENT_WARRANT_NOT_CURRENT' THEN RAISE EXCEPTION 'FOREIGN_OWNER_GRANTED_TEST_AUTHORITY';END IF;
END $$;
SELECT set_config('fixture.jwt',jsonb_build_object('role','authenticated','sub',current_setting('fixture.owner'))::text,true);
DO $$ DECLARE g jsonb; BEGIN
 g:=public.reality_owner_delegate_isolated_maintenance_tests_v1(current_setting('fixture.shift')::uuid,
  current_setting('fixture.request6')::uuid,'sha256:'||repeat('6',64),'AUTHORIZE_ISOLATED_MAINTENANCE_TESTS_4H_4');
 IF g->>'status' IS DISTINCT FROM 'ISOLATED_TEST_EXACT_QUALIFIED_PACKET_REQUIRED' THEN RAISE EXCEPTION 'UNQUALIFIED_OWNER_PACKET_GRANTED';END IF;
 g:=public.reality_owner_delegate_isolated_maintenance_tests_v1(current_setting('fixture.shift')::uuid,
  current_setting('fixture.request1')::uuid,'sha256:'||repeat('1',64),'AUTHORIZE_ISOLATED_MAINTENANCE_TESTS_4H_4');
 IF g->>'status' IS DISTINCT FROM 'OWNER_ISOLATED_MAINTENANCE_TEST_DELEGATION_ACTIVE'
  OR g->>'max_test_admissions' IS DISTINCT FROM '4' OR (g->>'expires_at')::timestamptz>now()+interval '3 hours'
  OR NOT g @> '{"installation_permitted":false,"external_publication_permitted":false,"production_permitted":false,"governance_modification_permitted":false}'
 THEN RAISE EXCEPTION 'TEST_DELEGATION_NOT_BOUNDED %',g;END IF;
END $$;
RESET ROLE;
SET LOCAL ROLE service_role;
DO $$ DECLARE r jsonb; BEGIN
 FOR i IN 1..4 LOOP
  r:=public.reality_derive_exact_isolated_maintenance_test_approval_v1(current_setting('fixture.request'||i)::uuid,'sha256:'||repeat(i::text,64));
  IF r->>'status' IS DISTINCT FROM 'EXACT_ISOLATED_TEST_DELEGATED_APPROVAL_RECORDED'
   OR NOT r @> '{"ci_provider_dispatch_authorized":false,"installation_authorized":false,"production_changed":false}'
  THEN RAISE EXCEPTION 'DELEGATED_PACKET_INVALID %',r;END IF;
 END LOOP;
 r:=public.reality_derive_exact_isolated_maintenance_test_approval_v1(current_setting('fixture.request5')::uuid,'sha256:'||repeat('5',64));
 IF r->>'status' IS DISTINCT FROM 'ISOLATED_TEST_DELEGATION_BUDGET_EXHAUSTED' THEN RAISE EXCEPTION 'DELEGATION_EXCEEDED_BUDGET %',r;END IF;
END $$;
RESET ROLE;
SET LOCAL ROLE authenticated;
DO $$ BEGIN
 IF (public.reality_owner_delegate_isolated_maintenance_tests_v1(current_setting('fixture.shift')::uuid,
  NULL,NULL,'REVOKE_ISOLATED_MAINTENANCE_TESTS'))->>'status' IS DISTINCT FROM 'OWNER_ISOLATED_MAINTENANCE_TEST_DELEGATION_REVOKED'
 THEN RAISE EXCEPTION 'OWNER_COULD_NOT_REVOKE';END IF;
END $$;
RESET ROLE;
SET LOCAL ROLE service_role;
DO $$ DECLARE a record; BEGIN
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=current_setting('fixture.request1')::uuid;
 IF reality_internal.current_isolated_maintenance_test_delegation_v1(a.owner_id,a.shift_id,a.runtime_scope) IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_DELEGATION_STILL_CURRENT';END IF;
END $$;
RESET ROLE;
-- Start Job scope takes the existing approval path without creating a
-- separate test delegation. The other fixture above must stay unchanged.
SET LOCAL ROLE service_role;
DO $start_derive$
DECLARE own uuid:='11111111-1111-4111-8111-111111111111'; sh uuid:='22222222-2222-4222-8222-222222222223';
 m uuid:='33333333-3333-4333-8333-333333333333'; src text:='https://github.com/maloney2323/Reality/issues/102';
 original_shift uuid:='44444444-4444-4444-8444-444444444444'; fp text:='sha256:'||repeat('a',64);
 review text:='sha256:'||repeat('b',64); proposal text:='sha256:'||repeat('c',64);
 request uuid:=gen_random_uuid(); invalid uuid:=gen_random_uuid(); retest_request uuid:=gen_random_uuid();
 digest text; scope jsonb; retest_scope jsonb; result jsonb;
 actions constant text[]:=ARRAY['INVESTIGATE','BUILD_PRIVATE_CANDIDATE','STAGE_PRIVATE_CANDIDATE','VERIFY_INDEPENDENTLY',
  'REFINE_PRIVATE_CANDIDATE','RUN_FROZEN_TEST_IN_ISOLATION','RETEST_IN_ISOLATION'];
BEGIN
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES( sh,own,fp,now(),NULL,now()-interval '1 minute',now()+interval '3 hours');
 digest:='sha256:'||encode(sha256(convert_to(concat_ws('|','EXACT_INTERNAL_MAINTENANCE_START_V1',own,fp,
  array_to_string(actions,','),m,original_shift,src,review),'UTF8')),'hex');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 (shift_id,owner_id,plan_fingerprint,state,mode,source_scope)
 VALUES(sh,own,fp,'ACTIVE','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
  jsonb_build_array(jsonb_build_object('maintenance_id',m,'source_ref',src,'origin_shift_id',original_shift,
   'independent_review_receipt_sha256',review,'internal_start_scope_v1',jsonb_build_object(
    'scope_sha256',digest,'actions',to_jsonb(actions),'private_only',true,'installation_authorized',false,'production_changed',false))));
 scope:=jsonb_build_object('plan_fingerprint',fp,'source_ref',src,'maintenance_id',m,
  'capability_key','INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY','fixture_independent_proof','present',
  'isolated_frozen_ci_only',true,'external_publication_authorized',false,'installation_authorized',false,
  'production_changed',false,'replay_authorized',false);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 (request_id,owner_id,shift_id,proposal_fingerprint,state,expires_at,capability_key,runtime_scope,scheduled_alias)
 VALUES(request,own,sh,proposal,'PREPARED',now()+interval '10 minutes',scope->>'capability_key',scope,'fixture.vercel.app'),
 (invalid,own,sh,proposal,'PREPARED',now()+interval '10 minutes',scope->>'capability_key',scope||'{"installation_authorized":true}','fixture.vercel.app');
 IF reality_internal.read_start_job_internal_action_v1(own,sh,fp,m,src,'APPROVE_INSTALLATION') IS NOT NULL
  OR reality_internal.read_start_job_internal_action_v1(own,sh,fp,m,'https://github.com/maloney2323/Reality/issues/999','RUN_FROZEN_TEST_IN_ISOLATION') IS NOT NULL
  OR (public.reality_derive_exact_isolated_maintenance_test_approval_v1(invalid,proposal))->>'status' IS DISTINCT FROM 'ISOLATED_TEST_DELEGATION_OR_SCOPE_NOT_CURRENT'
 THEN RAISE EXCEPTION 'START_JOB_AUTHORITY_SCOPE_ESCAPED';END IF;
 result:=public.reality_derive_exact_isolated_maintenance_test_approval_v1(request,proposal);
 IF NOT result @> '{"status":"EXACT_ISOLATED_TEST_DELEGATED_APPROVAL_RECORDED","ci_provider_dispatch_authorized":false,"installation_authorized":false}'::jsonb
  OR (SELECT activation_authority->>'origin' FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=request) IS DISTINCT FROM 'OWNER_EXACT_START_JOB_SCOPE'
  OR (public.reality_derive_exact_isolated_maintenance_test_approval_v1(request,proposal))->>'status' IS DISTINCT FROM 'ISOLATED_TEST_PACKET_NOT_CURRENT_NO_REPLAY'
 THEN RAISE EXCEPTION 'START_JOB_APPROVAL_NOT_DERIVED_ONCE %',result;END IF;
 retest_scope:=scope||jsonb_build_object('retest_attempt_id',gen_random_uuid(),
  'retest_identity_sha256','sha256:'||repeat('d',64),'retest_proposed_sha256','sha256:'||repeat('e',64),
  'retest_scope_sha256','sha256:'||repeat('f',64));
 -- A valid but narrower owner grant can authorize the first test, not the retest.
 digest:='sha256:'||encode(sha256(convert_to(concat_ws('|','EXACT_INTERNAL_MAINTENANCE_START_V1',own,fp,
  'RUN_FROZEN_TEST_IN_ISOLATION',m,original_shift,src,review),'UTF8')),'hex');
 UPDATE reality_internal.governed_employee_completion_warrants_v1 w SET source_scope=jsonb_set(w.source_scope,
  '{0,internal_start_scope_v1}',w.source_scope->0->'internal_start_scope_v1'||jsonb_build_object(
   'scope_sha256',digest,'actions',jsonb_build_array('RUN_FROZEN_TEST_IN_ISOLATION'))) WHERE w.shift_id=sh;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 (request_id,owner_id,shift_id,proposal_fingerprint,state,expires_at,capability_key,runtime_scope,scheduled_alias)
 VALUES(retest_request,own,sh,proposal,'PREPARED',now()+interval '10 minutes',
  scope->>'capability_key',retest_scope,'fixture.vercel.app');
 IF reality_internal.current_start_job_isolated_test_grant_v1(own,sh,scope) IS NULL
  OR reality_internal.current_start_job_isolated_test_grant_v1(own,sh,retest_scope) IS NOT NULL
  OR (public.reality_derive_exact_isolated_maintenance_test_approval_v1(retest_request,proposal))->>'status'
   IS DISTINCT FROM 'ISOLATED_TEST_DELEGATION_OR_SCOPE_NOT_CURRENT'
 THEN RAISE EXCEPTION 'ORIGINAL_TEST_GRANT_INHERITED_BY_CORRECTIVE_RETEST';END IF;
 digest:='sha256:'||encode(sha256(convert_to(concat_ws('|','EXACT_INTERNAL_MAINTENANCE_START_V1',own,fp,
  array_to_string(actions,','),m,original_shift,src,review),'UTF8')),'hex');
 UPDATE reality_internal.governed_employee_completion_warrants_v1 w SET source_scope=jsonb_set(w.source_scope,
  '{0,internal_start_scope_v1}',w.source_scope->0->'internal_start_scope_v1'||jsonb_build_object(
   'scope_sha256',digest,'actions',to_jsonb(actions))) WHERE w.shift_id=sh;
 result:=public.reality_derive_exact_isolated_maintenance_test_approval_v1(retest_request,proposal);
 IF result->>'status' IS DISTINCT FROM 'EXACT_ISOLATED_TEST_DELEGATED_APPROVAL_RECORDED'
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1
   WHERE request_id=retest_request AND activation_authority @> jsonb_build_object('action','RETEST_IN_ISOLATION',
    'retest_identity_sha256',retest_scope->>'retest_identity_sha256'))
  OR reality_internal.current_start_job_isolated_test_grant_v1(own,sh,retest_scope-'retest_attempt_id') IS NOT NULL
 THEN RAISE EXCEPTION 'EXACT_CORRECTIVE_RETEST_GRANT_NOT_BOUND %',result;END IF;
 -- An already recorded v1 warrant must not get an extra four hours.
 UPDATE reality_internal.governed_employee_shifts_v1 SET authorized_at=now()-interval '5 hours' WHERE shift_id=sh;
 IF reality_internal.current_start_job_isolated_test_grant_v1(own,sh,scope) IS NOT NULL
 THEN RAISE EXCEPTION 'LEGACY_START_JOB_TEST_WINDOW_EXTENDED';END IF;
 -- Represent a separately confirmed v2 start scheduled five hours after
 -- consent. Its four-hour window starts at the pinned scheduled instant,
 -- remains capped by shift end, and a moved schedule fails closed.
 digest:='sha256:'||encode(sha256(convert_to(concat_ws('|','EXACT_INTERNAL_MAINTENANCE_START_V2',own,fp,
  array_to_string(actions,','),m,original_shift,src,review),'UTF8')),'hex');
 UPDATE reality_internal.governed_employee_completion_warrants_v1 w SET source_scope=jsonb_set(w.source_scope,
  '{0,internal_start_scope_v1}',w.source_scope->0->'internal_start_scope_v1'||jsonb_build_object(
   'scope_sha256',digest,'frozen_test_window_anchor','SCHEDULED_START_OR_AUTHORIZATION',
   'frozen_test_window_starts_at',now()-interval '1 minute')) WHERE w.shift_id=sh;
 result:=reality_internal.current_start_job_isolated_test_grant_v1(own,sh,scope);
 IF result IS NULL OR (result->>'expires_at')::timestamptz IS DISTINCT FROM now()+interval '3 hours'
 THEN RAISE EXCEPTION 'SCHEDULED_START_JOB_WINDOW_OR_SHIFT_CAP_WRONG %',result;END IF;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_start_at=now()-interval '2 minutes' WHERE shift_id=sh;
 IF reality_internal.current_start_job_isolated_test_grant_v1(own,sh,scope) IS NOT NULL
 THEN RAISE EXCEPTION 'CHANGED_SCHEDULE_REUSED_START_JOB_WINDOW';END IF;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_start_at=now()-interval '1 minute' WHERE shift_id=sh;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 x SET source_scope=
  jsonb_set(x.source_scope,'{0,internal_start_scope_v1,actions}',jsonb_build_array('RUN_FROZEN_TEST_IN_ISOLATION'))
 WHERE x.shift_id=sh;
 IF reality_internal.current_start_job_isolated_test_grant_v1(own,sh,scope) IS NOT NULL
 THEN RAISE EXCEPTION 'TAMPERED_START_JOB_SCOPE_REMAINED_CURRENT';END IF;
END $start_derive$;
RESET ROLE;
SELECT 'EXACT_FROZEN_TEST_ONE_USE_APPROVAL_DERIVED_FROM_EXPLICIT_START_JOB_CONSENT';
SELECT 'SCHEDULED_START_JOB_TEST_WINDOW_PRESERVES_OLD_CONSENT_AND_SHIFT_CAP';
ROLLBACK;
