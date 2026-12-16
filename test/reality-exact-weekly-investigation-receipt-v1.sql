\set ON_ERROR_STOP on
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END $$;
-- Match the existing hosted service role in this disposable PostgreSQL fixture.
-- Save and restore the role attribute because Actions reuses the cluster.
SELECT rolbypassrls AS prior_service_bypass FROM pg_roles WHERE rolname='service_role' \gset
ALTER ROLE service_role BYPASSRLS;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 owner_id uuid,shift_id uuid PRIMARY KEY,plan_fingerprint text,authorized_at timestamptz,
 closed_at timestamptz,status text,planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 owner_id uuid,shift_id uuid,plan_fingerprint text,state text,mode text);
CREATE TABLE reality_internal.next_week_employee_source_snapshots_v1(
 week_start date,prepared_at timestamptz,source_scope text,source_sha256 text,
 open_issues jsonb,open_issue_count integer,source_complete boolean,
 shift_execution_authorized boolean,installation_authorized boolean);
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\ir ../supabase/migrations/20261113_worker_active_weekly_investigations_v1.sql
\ir ../sql/reality-exact-weekly-investigation-receipt-v1.sql
INSERT INTO reality_internal.governed_employee_shifts_v1
 SELECT x.owner_id::uuid,x.shift_id::uuid,'sha256:'||repeat('a',64),
  clock_timestamp(),NULL,'RUNNING',clock_timestamp()-interval '1 minute','infinity'
 FROM (VALUES
  ('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa','bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb'),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','dddddddd-dddd-4ddd-8ddd-dddddddddddd')) x(owner_id,shift_id);
INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 SELECT owner_id,shift_id,plan_fingerprint,'ACTIVE','UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
 FROM reality_internal.governed_employee_shifts_v1;
INSERT INTO reality_internal.next_week_employee_source_snapshots_v1
 SELECT timezone('America/New_York',clock_timestamp())::date,clock_timestamp(),'maloney2323/Reality',repeat('b',64),
 jsonb_agg(jsonb_build_object('issue_url','https://github.com/maloney2323/Reality/issues/'||n,'issue_number',n,
  'qualification',jsonb_build_object('employee','Riley','evidence','GITHUB_CURRENT_OPEN_ISSUE_READBACK',
   'status','CURRENT_OWNER_OBJECTIVE_NEEDS_EXACT_TASK','executable_original',false,
   'execution_authorized',false,'installation_authorized',false))),2,true,false,false
 FROM (VALUES(185),(201)) v(n);
SET ROLE service_role;
DO $$
DECLARE
 own uuid:='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
 sh uuid:='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
 other_owner uuid:='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
 plan text:='sha256:'||repeat('a',64); snap text:=repeat('b',64);
 src text:='https://github.com/maloney2323/Reality/issues/185';
 r jsonb; r2 jsonb; at timestamptz:=clock_timestamp();
BEGIN
 BEGIN
  PERFORM public.reality_read_exact_shift_weekly_investigation_v1(other_owner,sh,plan,snap,src,'Riley');
  RAISE EXCEPTION 'foreign owner accepted';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'WEEKLY_INVESTIGATION_SIGNED_SHIFT_REQUIRED' THEN RAISE; END IF;
 END;
 BEGIN
  PERFORM public.reality_read_exact_shift_weekly_investigation_v1(own,sh,plan,repeat('0',64),src,'Riley');
  RAISE EXCEPTION 'stale snapshot accepted';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'WEEKLY_INVESTIGATION_SNAPSHOT_SCOPE_UNVERIFIED' THEN RAISE; END IF;
 END;
 BEGIN
  PERFORM public.reality_read_exact_shift_weekly_investigation_v1(own,sh,plan,snap,src,'Taylor');
  RAISE EXCEPTION 'wrong employee accepted';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'WEEKLY_INVESTIGATION_EXACT_UNSETTLED_ASSIGNMENT_REQUIRED' THEN RAISE; END IF;
 END;
 FOR i IN 1..2 LOOP
  r2:=public.reality_record_exact_shift_weekly_investigation_v1(own,sh,plan,snap,src,'Riley',185,
   at,'sha256:'||repeat('c',64),'sha256:'||repeat('d',64),NULL,'NO_RUN_LINK',
   'CURRENT_SOURCE_INSPECTED_EXACT_TASK_REQUIRES_TEST');
  IF r2->>'owner_id' IS DISTINCT FROM own::text OR r2->>'shift_id' IS DISTINCT FROM sh::text OR
     r2->'executable_original_admitted' IS DISTINCT FROM 'false'::jsonb OR
     r2->'installation_authorized' IS DISTINCT FROM 'false'::jsonb OR
     (i=2 AND r2->>'investigation_receipt_ref' IS DISTINCT FROM r->>'investigation_receipt_ref')
  THEN RAISE EXCEPTION 'receipt scope or idempotency failed'; END IF;
  r:=r2;
 END LOOP;
 IF (SELECT count(*) FROM reality_internal.weekly_employee_investigation_receipts_v1)<>1 THEN
  RAISE EXCEPTION 'duplicate receipt committed';
 END IF;
 r:=public.reality_read_exact_shift_weekly_investigation_v1(own,sh,plan,snap,
    'https://github.com/maloney2323/Reality/issues/201','Riley');
 IF r->'items' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'neighbor receipt returned'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED' WHERE shift_id=sh;
 BEGIN
  PERFORM public.reality_record_exact_shift_weekly_investigation_v1(own,sh,plan,snap,src,'Riley',185,
   at,'sha256:'||repeat('c',64),'sha256:'||repeat('d',64),NULL,'NO_RUN_LINK',
   'CURRENT_SOURCE_INSPECTED_EXACT_TASK_REQUIRES_TEST');
  RAISE EXCEPTION 'revoked authority accepted';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'WEEKLY_INVESTIGATION_SIGNED_SHIFT_REQUIRED' THEN RAISE; END IF;
 END;
END $$;
RESET ROLE;
DO $$ BEGIN
 IF has_function_privilege('authenticated',
  'public.reality_read_exact_shift_weekly_investigation_v1(uuid,uuid,text,text,text,text)','EXECUTE') OR
    has_function_privilege('anon',
  'public.reality_record_exact_shift_weekly_investigation_v1(uuid,uuid,text,text,text,text,integer,timestamptz,text,text,bigint,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'non-service role can call exact weekly investigation'; END IF;
END $$;

-- Exercise the same producer and receiver using an ephemeral queue stub.
CREATE SCHEMA vault;
CREATE TABLE vault.decrypted_secrets(name text,decrypted_secret text);
INSERT INTO vault.decrypted_secrets VALUES
 ('reality_riley_preview_worker_token_20261107',repeat('a',64)),
 ('reality_riley_preview_vercel_bypass_20261107','synthetic-only');
CREATE SCHEMA net;
CREATE TABLE net.captured_weekly_wake(id bigserial PRIMARY KEY,url text,headers jsonb);
CREATE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer)
RETURNS bigint LANGUAGE sql AS $$
 INSERT INTO net.captured_weekly_wake(url,headers) VALUES($1,$3) RETURNING id
$$;
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 claim_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,state text,expires_at timestamptz,
 capability_key text,approval_receipt_sha256 text,release_sha text,runtime_scope jsonb,
 provider_alias_observed_at timestamptz,provider_alias_observed_deployment_id text,
 claimed_at timestamptz,scheduled_alias text
);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 worker_key text PRIMARY KEY,claim_id uuid,released_at timestamptz,
 lease_expires_at timestamptz,claimed_at timestamptz,next_wake_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(
 run_id uuid PRIMARY KEY,started_at timestamptz,finished_at timestamptz,status text);
GRANT SELECT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\ir ../sql/reality-signed-weekly-investigation-v1.sql
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';
INSERT INTO reality_internal.governed_worker_release_approvals_v1
 SELECT '11111111-1111-4111-8111-111111111111',s.owner_id,s.shift_id,'CLAIMED_ONCE',
 clock_timestamp()+interval '10 minutes','WEEKLY_SOURCE_INVESTIGATION_EVIDENCE_ONLY',
 'sha256:'||repeat('e',64),repeat('f',40),jsonb_build_object(
 'target_environment','CANONICAL_BENCHMARK_PREVIEW','runtime_database_project_ref','hvkfreoagbrphwghjajw',
 'independent_qualification_branch_verified',true,'independent_gateway_ci_verified',true,
 'exact_runtime_database_contract_verified',true,'child_execution_enabled',false,'parent_delivery_enabled',false,
 'production_changed',false,'target_deployment_id','dpl_synthetic_only','plan_fingerprint',s.plan_fingerprint,
 'snapshot_sha256',repeat('b',64),'source_ref','https://github.com/maloney2323/Reality/issues/201','employee','Riley'),
 NULL,NULL,clock_timestamp()-interval '1 minute','reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 FROM reality_internal.governed_employee_shifts_v1 s WHERE s.owner_id='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1
 VALUES('preview-governed-employee-shift-worker','22222222-2222-4222-8222-222222222222',NULL,
 clock_timestamp()+interval '2 minutes',clock_timestamp(),clock_timestamp());
UPDATE reality_internal.governed_worker_release_approvals_v1
 SET provider_alias_observed_at=clock_timestamp(),provider_alias_observed_deployment_id='dpl_synthetic_only';
DO $$ BEGIN
 IF (SELECT count(*) FROM net.captured_weekly_wake)<>0 OR NOT EXISTS(
  SELECT 1 FROM reality_internal.signed_weekly_investigation_wakes_v1 WHERE request_id IS NULL)
 THEN RAISE EXCEPTION 'busy worker lost or received pending exact wake'; END IF;
END $$;
UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET released_at=clock_timestamp(),lease_expires_at=clock_timestamp();
DO $$ BEGIN
 IF (SELECT count(*) FROM net.captured_weekly_wake)<>1 OR NOT EXISTS(
  SELECT 1 FROM net.captured_weekly_wake n
  JOIN reality_internal.signed_weekly_investigation_wakes_v1 d ON d.request_id=n.id
  WHERE n.headers->>'x-reality-governed-wake-kind'='WEEKLY_SOURCE_INVESTIGATION'
   AND n.headers->>'x-reality-governed-wake-nonce'=d.nonce::text
   AND n.headers->>'x-reality-governed-event-id'=d.event_id::text)
 THEN RAISE EXCEPTION 'exact wake was not published on release'; END IF;
END $$;
UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET released_at=NULL,claim_id='33333333-3333-4333-8333-333333333333',
 lease_expires_at=clock_timestamp()+interval '2 minutes',claimed_at=clock_timestamp();
INSERT INTO reality_internal.signed_worker_actual_runs_v1
 VALUES('44444444-4444-4444-8444-444444444444',clock_timestamp(),NULL,'STARTED');
SET ROLE service_role;
DO $$
DECLARE d reality_internal.signed_weekly_investigation_wakes_v1;
 l uuid:='33333333-3333-4333-8333-333333333333'; r uuid:='44444444-4444-4444-8444-444444444444';
 result jsonb;
BEGIN
 SELECT * INTO STRICT d FROM reality_internal.signed_weekly_investigation_wakes_v1;
 result:=public.reality_deliver_exact_weekly_investigation_v1(d.owner_id,d.shift_id,d.plan_fingerprint,
  d.event_id,l,d.release_sha,r,l,'claim',NULL);
 IF result->>'status' IS DISTINCT FROM 'SIGNED_WEEKLY_INVESTIGATION_WITHHELD'
 THEN RAISE EXCEPTION 'wrong nonce admitted'; END IF;
 result:=public.reality_deliver_exact_weekly_investigation_v1(d.owner_id,d.shift_id,d.plan_fingerprint,
  d.event_id,d.nonce,d.release_sha,r,l,'claim',NULL);
 IF result->>'status' IS DISTINCT FROM 'SIGNED_WEEKLY_INVESTIGATION_CLAIMED'
 OR result->>'source_ref' IS DISTINCT FROM 'https://github.com/maloney2323/Reality/issues/201'
 OR result->>'employee' IS DISTINCT FROM 'Riley' OR result->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'exact signed claim not bound'; END IF;
 result:=public.reality_deliver_exact_weekly_investigation_v1(d.owner_id,d.shift_id,d.plan_fingerprint,
  d.event_id,d.nonce,d.release_sha,r,l,'claim',NULL);
 IF result->>'status' IS DISTINCT FROM 'SIGNED_WEEKLY_INVESTIGATION_WITHHELD'
 THEN RAISE EXCEPTION 'same lease claimed event twice'; END IF;
 result:=public.reality_deliver_exact_weekly_investigation_v1(d.owner_id,d.shift_id,d.plan_fingerprint,
  d.event_id,d.nonce,d.release_sha,r,l,'record',jsonb_build_object(
  'issue_number',201,'issue_updated_at',clock_timestamp(),'issue_body_sha256','sha256:'||repeat('c',64),
  'provider_evidence_sha256','sha256:'||repeat('d',64),'evidence_run_id',NULL,'evidence_run_conclusion','NO_RUN_LINK',
  'investigation_status','CURRENT_SOURCE_INSPECTED_EXACT_TASK_REQUIRES_TEST'));
 IF result->>'status' IS DISTINCT FROM 'WEEKLY_EMPLOYEE_PROVIDER_INVESTIGATION_DURABLY_RECORDED'
 THEN RAISE EXCEPTION 'exact assignment not recorded: %',result; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED' WHERE shift_id=d.shift_id;
 BEGIN
  PERFORM public.reality_deliver_exact_weekly_investigation_v1(d.owner_id,d.shift_id,d.plan_fingerprint,
   d.event_id,d.nonce,d.release_sha,r,l,'read',NULL);
  RAISE EXCEPTION 'revoked scope still readable';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'WEEKLY_INVESTIGATION_SIGNED_SHIFT_REQUIRED' THEN RAISE; END IF;
 END;
END $$;
RESET ROLE;
DO $$ BEGIN
 IF has_function_privilege('authenticated','public.reality_deliver_exact_weekly_investigation_v1(uuid,uuid,text,uuid,uuid,text,uuid,uuid,text,jsonb)','EXECUTE')
 OR has_table_privilege('service_role','reality_internal.signed_weekly_investigation_wakes_v1','INSERT')
 THEN RAISE EXCEPTION 'untrusted caller can produce or claim a signed weekly wake'; END IF;
END $$;

\if :prior_service_bypass
\else
ALTER ROLE service_role NOBYPASSRLS;
\endif
