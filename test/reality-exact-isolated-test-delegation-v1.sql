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
ROLLBACK;
