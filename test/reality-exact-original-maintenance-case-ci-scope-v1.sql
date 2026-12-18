\set ON_ERROR_STOP on
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
END $roles$;
CREATE SCHEMA reality_internal;
SET LOCAL search_path=reality_internal,public;
CREATE TABLE governed_employee_shifts_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,
 closed_at timestamptz,authorized_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz,status text);
CREATE TABLE governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,
 source_scope jsonb,state text,mode text);
CREATE TABLE governed_employee_shift_worker_pulses_v1(shift_id uuid,owner_id uuid,last_worker_status text,last_worker_seen_at timestamptz);
CREATE TABLE signed_worker_actual_runs_v1(run_id uuid,status text,started_at timestamptz);
CREATE TABLE owner_internal_maintenance_jobs_v1(incident_id uuid primary key,owner_id uuid,origin_shift_id uuid,claimed_shift_id uuid,source_ref text,
 independent_review_receipt_sha256 text,independent_failure_baseline_receipt_sha256 text,independent_frozen_test_receipt_sha256 text,
 exact_install_approval_receipt_sha256 text,repaired_capability_receipt_sha256 text,original_job_completed boolean,
 production_changed boolean,phase text,failure_baseline_kind text);
CREATE TABLE owner_maintenance_signed_repair_handoffs_v1(maintenance_id uuid,owner_id uuid,origin_shift_id uuid,shift_id uuid,
 source_ref text,existing_original_work_id text,source_epoch_receipt_sha256 text,handoff_receipt_sha256 text,independent_baseline_receipt_sha256 text);
INSERT INTO governed_employee_shifts_v1 VALUES ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002',
 'plan',NULL,now(),now()-interval '1 hour',now()+interval '1 hour','RUNNING');
INSERT INTO governed_employee_shift_worker_pulses_v1 SELECT shift_id,owner_id,'WAKE_RECEIVED',now() FROM governed_employee_shifts_v1;
INSERT INTO signed_worker_actual_runs_v1 VALUES ('00000000-0000-0000-0000-000000000003','STARTED',now());
INSERT INTO owner_internal_maintenance_jobs_v1
 SELECT ('00000000-0000-0000-0000-00000000000'||i)::uuid,owner_id,shift_id,shift_id,
 'https://github.com/maloney2323/Reality/pull/1','review-'||i,'baseline-'||i,
 NULL,NULL,NULL,false,false,'OPEN_NEEDS_FROZEN_SOURCE_REPRODUCTION','HISTORICAL_SOURCE_EPOCH_MISMATCH_INDEPENDENTLY_REOBSERVED'
 FROM governed_employee_shifts_v1 CROSS JOIN generate_series(4,5) i;
INSERT INTO owner_maintenance_signed_repair_handoffs_v1
 SELECT incident_id,owner_id,origin_shift_id,claimed_shift_id,source_ref,
 CASE WHEN incident_id::text LIKE '%5' THEN 'work:'||repeat('5',32) ELSE NULL END,
 'epoch-'||right(incident_id::text,1),'handoff-'||right(incident_id::text,1),independent_failure_baseline_receipt_sha256
 FROM owner_internal_maintenance_jobs_v1;
INSERT INTO governed_employee_completion_warrants_v1
 SELECT s.shift_id,s.owner_id,s.plan_fingerprint,(SELECT jsonb_agg(jsonb_build_object(
 'maintenance_id',m.incident_id,'origin_shift_id',m.origin_shift_id,'source_ref',m.source_ref,
 'independent_review_receipt_sha256',m.independent_review_receipt_sha256)) FROM owner_internal_maintenance_jobs_v1 m),
 'ACTIVE','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' FROM governed_employee_shifts_v1 s;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\ir ../supabase/migrations/20261120172000_existing_shift_sourcecase_ci_attestation_v1.sql
\ir ../supabase/migrations/20261209031500_exact_original_maintenance_case_ci_scope_v1.sql
DO $acl$ BEGIN
 IF has_function_privilege('authenticated','public.reality_read_signed_existing_maintenance_case_ci_scope_v1(uuid,uuid)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.reality_read_signed_existing_maintenance_case_ci_scope_v1(uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'case CI ACL changed'; END IF;
END $acl$;
SET LOCAL ROLE service_role;
DO $proof$
DECLARE p jsonb;
BEGIN
 p:=public.reality_read_signed_existing_maintenance_case_ci_scope_v1(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000003');
 IF p->>'status' IS DISTINCT FROM 'SIGNED_EXISTING_MAINTENANCE_CASE_CI_INDEPENDENT_REVIEW_READY'
 OR p->>'case_count' IS DISTINCT FROM '2'
 OR p->'cases'->0->'existing_original_work_id' IS DISTINCT FROM 'null'::jsonb
 OR p->'cases'->1->>'existing_original_work_id' IS DISTINCT FROM 'work:'||repeat('5',32)
 OR p->'cases'->1->>'source_epoch_receipt_sha256' IS DISTINCT FROM 'epoch-5'
 OR p->>'installation_authorized' IS DISTINCT FROM 'false'
 OR p->>'original_job_completed' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'wrong exact original evidence %',p; END IF;
END $proof$;
ROLLBACK;
