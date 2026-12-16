\set ON_ERROR_STOP on
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END $$;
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
