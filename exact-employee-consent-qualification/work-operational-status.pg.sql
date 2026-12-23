\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE ROLE service_role;
CREATE ROLE anon;
CREATE ROLE authenticated;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.employee_discovery_observations_v1 (
 owner_id uuid,source_identity text,source_ref text,evidence_sha256 text,disposition text,
 qualified_job_created boolean DEFAULT false,shift_authorized boolean DEFAULT false,
 installation_authorized boolean DEFAULT false,production_changed boolean DEFAULT false);
CREATE FUNCTION reality_internal.ppf_employee_material_revision_v1(d reality_internal.employee_discovery_observations_v1)
 RETURNS text LANGUAGE sql AS 'SELECT d.evidence_sha256';
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1 (
 owner_id uuid,original_work_id text,source_ref text,outcome text,final_evidence_sha256 text,production_changed boolean DEFAULT false);
CREATE TABLE reality_internal.external_business_observation_outbox_v1 (
 event_id uuid,owner_id uuid,source_provider text,source_ref text,evidence_receipt_sha256 text,provider_revision_sha256 text);
CREATE TABLE reality_internal.external_observation_source_scope_v1 (
 event_id uuid,owner_id uuid,source_system text,source_ref text,evidence_receipt_sha256 text,revoked_at timestamptz,expires_at timestamptz);
CREATE TABLE reality_internal.governed_employee_shifts_v1 (
 shift_id uuid,owner_id uuid,authorized_at timestamptz,closed_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz,status text);
CREATE TABLE reality_internal.owner_qualified_employee_evidence_jobs_v1 (
 owner_id uuid,shift_id uuid,phase text,installation_authorized boolean,production_changed boolean,qualification_receipt_sha256 text);
CREATE TABLE reality_internal.owner_qualified_chat_original_review_packets_v1 (
 owner_id uuid,review_state text,approved_at timestamptz,approval_receipt_sha256 text,original_work_id text);
\ir ../sql/reality-isolate-owner-work-qualification-status-v1.sql

BEGIN;
INSERT INTO reality_internal.employee_discovery_observations_v1(owner_id,source_identity,source_ref,evidence_sha256,disposition) VALUES
 ('10000000-0000-4000-8000-000000000001','github:issue:188','https://github.com/maloney2323/Reality/issues/188','sha256:'||repeat('1',64),'NEEDS_CURRENT_VALIDATION'),
 ('10000000-0000-4000-8000-000000000001','github:issue:189','https://github.com/maloney2323/Reality/issues/189','sha256:'||repeat('2',64),'NEEDS_CURRENT_VALIDATION'),
 ('10000000-0000-4000-8000-000000000001','github:issue:185','https://github.com/maloney2323/Reality/issues/185','sha256:'||repeat('3',64),'HISTORICAL_REVALIDATION_REQUIRED'),
 ('10000000-0000-4000-8000-000000000002','github:issue:188','https://github.com/maloney2323/Reality/issues/188','sha256:'||repeat('4',64),'NEEDS_CURRENT_VALIDATION');
INSERT INTO reality_internal.governed_original_independent_final_receipts_v1
 VALUES ('10000000-0000-4000-8000-000000000001','work:185','https://github.com/maloney2323/Reality/issues/185','SUCCEEDED','sha256:'||repeat('a',64),false);
INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES
 ('10000000-0000-4000-8000-000000000188','10000000-0000-4000-8000-000000000001','reality-employee-work',
 'provider:reality-employee-work:'||encode(sha256(convert_to('github:issue:188','UTF8')),'hex'),'sha256:'||repeat('e',64),'sha256:'||repeat('1',64));
INSERT INTO reality_internal.external_observation_source_scope_v1
 SELECT e.event_id,e.owner_id,e.source_provider,e.source_ref,e.evidence_receipt_sha256,NULL,clock_timestamp()+interval '1 hour'
 FROM reality_internal.external_business_observation_outbox_v1 e;
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES
 ('10000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001',clock_timestamp()-interval '1 hour',NULL,
 clock_timestamp()-interval '1 hour',clock_timestamp()-interval '1 minute','RUNNING');
INSERT INTO reality_internal.owner_qualified_employee_evidence_jobs_v1 VALUES
 ('10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000003','QUALIFIED_EXECUTABLE',FALSE,FALSE,'sha256:'||repeat('b',64));
SET LOCAL ROLE service_role;
DO $test$
DECLARE p jsonb;
BEGIN
 p:=public.reality_read_owner_work_qualification_status_v1('10000000-0000-4000-8000-000000000001');
 IF p->>'pending_discoveries' IS DISTINCT FROM '2' OR p->>'discoveries_with_current_evidence_binding' IS DISTINCT FROM '1'
  OR p->>'active_shifts' IS DISTINCT FROM '0' OR p->>'qualified_evidence_jobs' IS DISTINCT FROM '0'
  OR p->>'verified_original_completions' IS DISTINCT FROM '1' OR p->'qualified_shift_proposals' IS DISTINCT FROM 'null'::jsonb
  OR p->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  OR has_function_privilege('authenticated','public.reality_read_owner_work_qualification_status_v1(uuid)','EXECUTE')
  OR has_table_privilege('service_role','reality_internal.external_observation_source_scope_v1','SELECT')
 THEN RAISE EXCEPTION 'Work view misstates operational status: %',p; END IF;
 p:=public.reality_read_owner_work_qualification_status_v1('10000000-0000-4000-8000-000000000002');
 IF p->>'pending_discoveries' IS DISTINCT FROM '1' OR p->>'discoveries_with_current_evidence_binding' IS DISTINCT FROM '0'
  OR p->>'verified_original_completions' IS DISTINCT FROM '0' THEN RAISE EXCEPTION 'Work owner scope mixed: %',p; END IF;
 RAISE NOTICE 'PASS isolated owner counts, settled backlog exclusion, current exact grant and expired shift';
END $test$;
ROLLBACK;