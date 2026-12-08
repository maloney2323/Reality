\set ON_ERROR_STOP on
BEGIN;
DO $role$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
END $role$;
-- The ephemeral PostgreSQL fixture must model Supabase's service role.
-- This is test-only and never part of a deployed migration.
ALTER ROLE service_role BYPASSRLS;
CREATE SCHEMA reality_internal;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid primary key,owner_id uuid,plan_fingerprint text,status text,authorized_at timestamptz,closed_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid primary key,owner_id uuid,plan_fingerprint text,state text,mode text,source_scope jsonb,authorized_at timestamptz);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(shift_id uuid,step_index int,state text,source_status text,source_ref text,proof jsonb,proof_sha256 text,primary key(shift_id,step_index));
CREATE TABLE reality_internal.riley_pr_review_originals_v1(shift_id uuid,owner_id uuid,original_work_id text unique,source_ref text,source_proof_sha256 text,phase text,attempts int,primary key(shift_id,source_ref));
ALTER TABLE reality_internal.riley_pr_review_originals_v1 ADD COLUMN model_response_id text,ADD COLUMN review_body text,ADD COLUMN provider_comment_id text,ADD COLUMN settlement_receipt_id uuid;
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid primary key,status text,started_at timestamptz,finished_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid primary key,worker_key text,claimed_at timestamptz,lease_expires_at timestamptz,released_at timestamptz);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid primary key,owner_id uuid,shift_id uuid,state text,capability_key text,release_sha text,release_ref text,approval_receipt_sha256 text,runtime_scope jsonb);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id uuid primary key,owner_id uuid,shift_id uuid,operating_lane text,registered_capabilities text[],running_release_sha text,running_release_ref text,release_receipt_sha256 text,release_claim_id uuid,worker_lease_id uuid);
\ir ../sql/reality-final-loop-pr-source-plans-v1.sql
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(sh uuid) RETURNS jsonb LANGUAGE sql AS $guard$
 SELECT jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',s.owner_id,'shift_id',s.shift_id,
 'continuity_root_id','00000000-0000-4000-8000-000000000010','continuity_head_sha256','sha256:'||repeat('e',64),'revision',3,
 'first_signal_anchor_verified',true,'worldline_parent_links_verified',true,'shift_scope_authority_event_present',true,
 'frozen_shift_scope_sha256','sha256:'||repeat('9',64),'read_only',true,'no_new_executable_authority',true,'original_job_completed',false,
 'unverified_handoffs',0,'execution_authorized',false,'production_changed',false,
 'obligations',jsonb_build_array(jsonb_build_object('source_ref',t.source_ref,'original_work_id',null,'status','SOURCE_NOT_ADMITTED',
 'source_proof_verified',true,'continuity_identity_verified',true,'execution_permitted_by_handoff',false)))
 FROM reality_internal.governed_employee_shifts_v1 s JOIN reality_internal.governed_employee_shift_steps_v1 t ON t.shift_id=s.shift_id WHERE s.shift_id=sh
$guard$;

ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN claimed_at timestamptz,
 ADD COLUMN provider_alias_observed_at timestamptz,ADD COLUMN provider_alias_observed_deployment_id text,ADD COLUMN scheduled_alias text;
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,continuity_revision bigint,
 continuity_head_sha256 text,release_continuation_claim_id uuid,governed_wake_request_id bigint,
 governed_wake_worker_run_id uuid,signal_next_action text,source_receipt_sha256 text,state text,observed_at timestamptz);
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
CREATE FUNCTION public.fid(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$ SELECT ('00000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid $$;
CREATE FUNCTION public.fhash(c text) RETURNS text LANGUAGE sql IMMUTABLE AS $$ SELECT 'sha256:'||repeat(c,64) $$;
DO $g$ BEGIN
 IF has_function_privilege('authenticated','public.reality_stage_exact_signed_child_source_plan_v1(uuid,uuid,uuid,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'CLIENT_CAN_STAGE_SIGNED_SOURCE';END IF;
END $g$;
SET ROLE service_role;
DO $case$
DECLARE ref text:='https://github.com/maloney2323/Reality/pull/901';work text:='work:'||repeat('1',32);
 cap text:='STAGE_EXACT_SIGNED_CHILD_SOURCE';proof jsonb:='{"open":true}';digest text;
 plan jsonb; groups jsonb; res jsonb; refused boolean;
BEGIN
 digest:='sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex');
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(fid(1),fid(2),fhash('a'),'RUNNING',now(),NULL,now(),'infinity');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 VALUES(fid(1),fid(2),fhash('a'),'ACTIVE','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',jsonb_build_array(jsonb_build_object('source_ref',ref)),now());
 INSERT INTO reality_internal.governed_employee_shift_steps_v1 VALUES(fid(1),2,'SOURCE_CHECKED','OPEN_PULL_REQUEST',ref,proof,digest);
 INSERT INTO reality_internal.riley_pr_review_originals_v1(shift_id,owner_id,original_work_id,source_ref,source_proof_sha256,phase,attempts)
 VALUES(fid(1),fid(2),work,ref,digest,'BLOCKED',0);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(fid(4),'STARTED',now(),NULL);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(fid(5),'preview-governed-employee-shift-worker',now(),now()+interval '2 minutes',NULL);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(fid(6),fid(2),fid(1),'CLAIMED_ONCE',cap,repeat('b',40),'fixture-release',fhash('b'),
 jsonb_build_object('child_source_staging_only',true,'target_environment','CANONICAL_BENCHMARK_PREVIEW','child_execution_enabled',false,
 'parent_delivery_enabled',false,'production_changed',false,'child_source_evidence_sha256',fhash('d'),'target_deployment_id','fixture-deployment',
 'original_work_id',work,'source_ref',ref,'source_proof_sha256',digest,'continuity_revision',3,'continuity_head_sha256',fhash('e'),'continuity_root_id',fid(10)),
 now(),now(),'fixture-deployment','fixture-alias');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1
 VALUES(fid(4),fid(2),fid(1),'NORMAL_SIGNED_SHIFT',ARRAY[cap],repeat('b',40),'fixture-release',fhash('a'),fid(6),fid(5));
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(fid(8),fid(2),fid(1),work,ref,3,fhash('e'),fid(6),99,fid(4),cap,fhash('d'),'SHADOW_PENDING',NULL);
 SELECT jsonb_agg(jsonb_build_object('index',g,'files',files,'file_count',jsonb_array_length(files),
  'proposed_scope_sha256',CASE g WHEN 0 THEN fhash('a') ELSE fhash('b') END,'proposed_only',true,
  'native_child_original_admitted',false,'independent_review_verified',false,'child_execution_authorized',false,
  'source_head_sha',repeat('c',40)) ORDER BY g) INTO groups
 FROM generate_series(0,1) g CROSS JOIN LATERAL
 (SELECT jsonb_agg(jsonb_build_object('path','src/file-'||f||'.js','status','modified','blob_sha',repeat('b',40),
 'patch_proof_verified',false)) files FROM generate_series(g*8+1,least(9,(g+1)*8)) f) packed;
 plan:='{"version":"reality-large-pr-source-qualification-v1","status":"FULL_DRAFT_MANIFEST_READ_REVIEW_AUTHORITY_PENDING","source_manifest_complete":true,"read_only":true,"proposed_only":true,"native_admission_unchanged":true,"parent_obligation_remains_open":true,"worker_claim_consumed":false,"owner_approval_granted":false,"independent_review_completed":false,"cross_scope_review_verified":false,"patch_coverage_verified":false,"original_job_completed":false,"production_changed":false,"installation_authorized":false,"manifest_file_count":9,"bounded_scope_count":2,"native_phase":"BLOCKED"}'::jsonb
  ||jsonb_build_object('owner_id',fid(2),'shift_id',fid(1),'source_ref',ref,'original_work_id',work,'source_manifest_sha256',fhash('c'),
    'live_base_sha',repeat('b',40),'live_head_sha',repeat('c',40),'frozen_source_proof_sha256',digest,'bounded_scopes',groups);
 refused:=false;
 BEGIN PERFORM public.reality_stage_exact_signed_child_source_plan_v1(fid(8),fid(4),fid(5),
   plan||jsonb_build_object('source_ref',ref||'0'));
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_CHILD_SOURCE_EVIDENCE_SCOPE_DRIFT' THEN RAISE;END IF;refused:=true;
 END;
 IF NOT refused OR EXISTS(SELECT 1 FROM reality_internal.final_loop_pr_source_plans_v1)
 THEN RAISE EXCEPTION 'CROSS_SOURCE_STAGING';END IF;
 res:=public.reality_stage_exact_signed_child_source_plan_v1(fid(8),fid(4),fid(5),plan);
 IF NOT coalesce(res @> '{"status":"FINAL_LOOP_SOURCE_PLAN_STAGED_PENDING_GOVERNED_ADMISSION","child_original_admitted":false,"review_executed":false,"new_original_created":false}',false)
  OR (SELECT count(*) FROM reality_internal.final_loop_pr_source_plans_v1 WHERE parent_original_work_id=work AND source_ref=ref)<>1
  OR (SELECT state FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=fid(8))<>'SHADOW_OBSERVED'
 THEN RAISE EXCEPTION 'EXACT_CHILD_SOURCE_STAGE_NOT_ATOMIC %',res;END IF;
 refused:=false;
 BEGIN PERFORM public.reality_stage_exact_signed_child_source_plan_v1(fid(8),fid(4),fid(5),plan);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_CHILD_SOURCE_SIGNED_WAKE_REQUIRED' THEN RAISE;END IF;refused:=true;
 END;
 IF NOT refused THEN RAISE EXCEPTION 'MARKED_SOURCE_WAKE_REPLAYED';END IF;
END $case$;
RESET ROLE;
ROLLBACK;
