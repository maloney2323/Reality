\set ON_ERROR_STOP 1
BEGIN;
DO $roles$ BEGIN CREATE ROLE service_role; EXCEPTION WHEN duplicate_object THEN NULL; END $roles$;
DO $roles$ BEGIN CREATE ROLE authenticated; EXCEPTION WHEN duplicate_object THEN NULL; END $roles$;
DO $roles$ BEGIN CREATE ROLE anon; EXCEPTION WHEN duplicate_object THEN NULL; END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 owner_id uuid,shift_id uuid PRIMARY KEY,plan_fingerprint text,planned_start_at timestamptz,authorized_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 owner_id uuid,shift_id uuid PRIMARY KEY,plan_fingerprint text,source_scope jsonb,mode text,state text);
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
-- Fixture for the existing writer: two exact reviewed items are persisted
-- before the scoped overload checks the owner digest in the same transaction.
CREATE FUNCTION public.reality_authorize_employee_maintenance_continuation_v1(uuid,text,timestamptz,timestamptz,jsonb)
RETURNS jsonb LANGUAGE plpgsql AS $base$
DECLARE sh uuid:='00000000-0000-4000-8000-000000000080';
BEGIN
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES($1,sh,$2,$4,statement_timestamp());
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 VALUES($1,sh,$2,$5,'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS','ACTIVE');
 RETURN jsonb_build_object('status','SHIFT_DURABLY_AUTHORIZED','owner_expressed_exact_shift_authority',true,'shift_id',sh);
END $base$;
\ir ../supabase/migrations/20261210231500_owner_internal_start_job_scope_v1.sql
INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 VALUES('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000081',
  'sha256:'||repeat('c',64),'[{"source_ref":"https://github.com/maloney2323/Reality/issues/999"}]'::jsonb,
  'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS','ACTIVE');
SELECT set_config('test.start_job_digest',:'scope_digest',true);
SET LOCAL ROLE service_role;
DO $test$
DECLARE own uuid:='00000000-0000-4000-8000-000000000001'; fp text:='sha256:'||repeat('a',64);
 digest text:=current_setting('test.start_job_digest'); items jsonb; r jsonb;
BEGIN
 SELECT jsonb_agg(jsonb_build_object('maintenance_id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),
  'origin_shift_id','00000000-0000-4000-8000-000000000009','source_ref','https://github.com/maloney2323/Reality/issues/'||n,
  'independent_review_receipt_sha256','sha256:'||repeat('b',64)) ORDER BY n DESC) INTO items FROM generate_series(2,3) n;
 BEGIN
  PERFORM public.reality_authorize_employee_maintenance_continuation_v1(own,fp,now(),now(),items,'sha256:'||repeat('0',64));
  RAISE EXCEPTION 'BAD_SCOPE_CONSENT_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'EXACT_INTERNAL_START_JOB_CONSENT_SCOPE_CHANGED' THEN RAISE; END IF; END;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1
  WHERE shift_id='00000000-0000-4000-8000-000000000080'::uuid)
 THEN RAISE EXCEPTION 'BAD_SCOPE_LEFT_WARRANT'; END IF;
 r:=public.reality_authorize_employee_maintenance_continuation_v1(own,fp,now(),now(),items,digest);
 IF NOT coalesce(r @> jsonb_build_object('internal_scope_sha256',digest,'internal_actions_recorded',true,'installation_authorized',false),false)
  OR (SELECT count(*) FROM reality_internal.governed_employee_completion_warrants_v1 w
   CROSS JOIN LATERAL jsonb_array_elements(w.source_scope) z
   WHERE z->'internal_start_scope_v1' @> jsonb_build_object('scope_sha256',digest,'private_only',true,'installation_authorized',false)
    AND jsonb_array_length(z->'internal_start_scope_v1'->'actions')=7)<>2
 THEN RAISE EXCEPTION 'EXACT_SCOPE_NOT_COMMITTED'; END IF;
 IF (SELECT source_scope FROM reality_internal.governed_employee_completion_warrants_v1
   WHERE shift_id='00000000-0000-4000-8000-000000000081'::uuid)
   IS DISTINCT FROM '[{"source_ref":"https://github.com/maloney2323/Reality/issues/999"}]'::jsonb
 THEN RAISE EXCEPTION 'EXISTING_NARROW_WARRANT_WAS_CHANGED';END IF;
END $test$;
RESET ROLE;
SELECT 'EXACT_START_JOB_ACTION_CONSENT_BOUND_ATOMICALLY_WITHOUT_INSTALL_AUTHORITY';
ROLLBACK;
