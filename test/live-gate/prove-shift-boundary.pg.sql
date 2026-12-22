\set ON_ERROR_STOP 1
BEGIN;
CREATE ROLE service_role;
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid PRIMARY KEY DEFAULT gen_random_uuid(), owner_id uuid NOT NULL,
 plan_fingerprint text NOT NULL, source_observed_at timestamptz NOT NULL,
 planned_start_at timestamptz NOT NULL, planned_end_at timestamptz NOT NULL,
 authorized_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 status text NOT NULL DEFAULT 'QUEUED', closed_at timestamptz,
 UNIQUE(owner_id,plan_fingerprint,planned_start_at)
);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(
 shift_id uuid,step_index int,stage text,source_ref text,source_title text,
 duration_minutes int,offset_start_minutes int,offset_end_minutes int
);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 shift_id uuid PRIMARY KEY,owner_id uuid,plan_fingerprint text,source_scope jsonb,mode text,state text DEFAULT 'ACTIVE'
);
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(
 incident_id uuid PRIMARY KEY,owner_id uuid,origin_shift_id uuid,source_ref text,phase text,
 original_job_completed boolean, production_changed boolean,installation_authorized_by_discovery boolean,
 external_action_authorized_by_discovery boolean,independent_review_receipt_sha256 text
);
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
-- Only the physical project identity check is stubbed. This database is disposable.
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1()
RETURNS boolean LANGUAGE sql AS 'SELECT true';
\ir canonical-shift-authorizer.sql
\ir canonical-maintenance-continuation.sql
\ir canonical-exact-start.sql
\ir installed-preparation-reader.sql
INSERT INTO reality_internal.governed_employee_shifts_v1
 (shift_id,owner_id,plan_fingerprint,source_observed_at,planned_start_at,planned_end_at,closed_at,status)
 VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  'sha256:'||repeat('e',64),now()-interval '9 hours',now()-interval '9 hours',
  now()-interval '1 hour',now()-interval '1 hour','ENDED_WITH_VERIFIED_JOB');
INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1 VALUES
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','https://github.com/maloney2323/Reality/pull/999999',
  'BLOCKED_NEEDS_OWNER_AUTHORITY',false,false,false,false,'sha256:'||repeat('a',64));
SET LOCAL ROLE service_role;
DO $verify$
DECLARE
 own constant uuid:='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
 prior constant uuid:='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
 maint constant uuid:='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
 source constant text:='https://github.com/maloney2323/Reality/pull/999999';
 review text:='sha256:'||repeat('a',64); fingerprint text:='sha256:'||repeat('b',64);
 expected text; steps jsonb; consent jsonb; current_shift uuid; grant_scope jsonb;
 ids text[]:=ARRAY['preflight','issue_validation','failure_reproduction','change_review',
  'additional_triage','governed_execution','independent_acceptance','shift_close'];
 stages text[]:=ARRAY['SOURCE_RECONCILIATION','VERIFY_OPEN_ISSUE','VERIFY_PROVIDER_EVIDENCE',
  'REVIEW_INDEPENDENT_EVIDENCE','QUALIFY_NEXT_WORK','CONDITIONAL_EXECUTION_WINDOW',
  'CONDITIONAL_VERIFICATION_WINDOW','EVIDENCE_AND_VALUE_REPORT'];
BEGIN
 SELECT jsonb_agg(jsonb_build_object(
  'id',ids[n],'stage',stages[n],'sequence',n,'offset_start_minutes',(n-1)*60,
  'offset_end_minutes',n*60,'planning_minutes',60,'elapsed_minutes_not_human_labor',true
 ) || CASE WHEN n=2 THEN jsonb_build_object('candidate',
  jsonb_build_object('finding_type','INTERNAL_MAINTENANCE','source_url',source))
  WHEN n IN (6,7) THEN '{"required_gate":"EXACT_SCOPE"}'::jsonb ELSE '{}'::jsonb END ORDER BY n)
 INTO steps FROM generate_series(1,8) n;
 expected:='sha256:'||encode(sha256(convert_to(
  'EXACT_INTERNAL_MAINTENANCE_START_V2|'||own::text||'|'||fingerprint||
  '|INVESTIGATE,BUILD_PRIVATE_CANDIDATE,STAGE_PRIVATE_CANDIDATE,VERIFY_INDEPENDENTLY,REFINE_PRIVATE_CANDIDATE,RUN_FROZEN_TEST_IN_ISOLATION,RETEST_IN_ISOLATION|'||
  concat_ws('|',maint,prior,source,review),'UTF8')),'hex');
 consent:=public.reality_authorize_employee_maintenance_continuation_v1(
  own,fingerprint,statement_timestamp(),statement_timestamp(),steps,expected);
 current_shift:=(consent->>'shift_id')::uuid;
 IF consent->>'internal_scope_sha256' IS DISTINCT FROM expected OR current_shift IS NULL
   OR current_shift=prior
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1
     WHERE shift_id=prior AND closed_at IS NOT NULL)
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1
     WHERE shift_id=current_shift AND state='ACTIVE'
      AND source_scope->0->>'origin_shift_id'=prior::text)
 THEN RAISE EXCEPTION 'CANONICAL_START_DID_NOT_CARRY_CLOSED_ORIGIN'; END IF;
 grant_scope:=reality_internal.read_start_job_internal_action_v1(
  own,current_shift,fingerprint,maint,source,'RUN_FROZEN_TEST_IN_ISOLATION');
 IF grant_scope->>'scope_sha256' IS DISTINCT FROM expected THEN RAISE EXCEPTION 'EXACT_START_SCOPE_UNREADABLE'; END IF;
 IF reality_internal.read_isolated_diagnostic_preparation_authority_v1(
    own,current_shift,fingerprint,maint,source,review) IS NOT NULL
 THEN RAISE EXCEPTION 'EXPECTED_BASELINE_MISMATCH_NOT_REPRODUCED'; END IF;
 RAISE NOTICE 'CONFIRMED: genuine Start Job bound exact work on a new shift; installed corrective authorization reader rejected its preserved origin shift';
END $verify$;
RESET ROLE;
ROLLBACK;
DO $$BEGIN
 IF to_regnamespace('reality_internal') IS NOT NULL THEN RAISE EXCEPTION 'PROOF_DID_NOT_ROLL_BACK'; END IF;
END$$;
