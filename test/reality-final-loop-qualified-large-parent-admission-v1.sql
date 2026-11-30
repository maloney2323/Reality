\set ON_ERROR_STOP on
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
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid primary key,owner_id uuid,plan_fingerprint text,state text,mode text,source_scope jsonb);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(shift_id uuid,step_index int,state text,source_status text,source_ref text,proof jsonb,proof_sha256 text,primary key(shift_id,step_index));
CREATE TABLE reality_internal.riley_pr_review_originals_v1(shift_id uuid,owner_id uuid,original_work_id text unique,source_ref text,source_proof_sha256 text,phase text,attempts int,primary key(shift_id,source_ref));
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid primary key,status text,started_at timestamptz,finished_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid primary key,worker_key text,claimed_at timestamptz,lease_expires_at timestamptz,released_at timestamptz);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid primary key,owner_id uuid,shift_id uuid,state text,capability_key text,release_sha text,release_ref text,approval_receipt_sha256 text,runtime_scope jsonb);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id uuid primary key,owner_id uuid,shift_id uuid,operating_lane text,registered_capabilities text[],running_release_sha text,running_release_ref text,release_receipt_sha256 text,release_claim_id uuid,worker_lease_id uuid);
\ir ../sql/reality-final-loop-pr-source-plans-v1.sql
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(sh uuid) RETURNS jsonb LANGUAGE sql AS $guard$
 SELECT jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',s.owner_id,'shift_id',s.shift_id,
 'continuity_root_id','00000000-0000-4000-8000-000000000010','continuity_head_sha256','sha256:'||repeat('e',64),'revision',3,
 'first_signal_anchor_verified',true,'worldline_parent_links_verified',true,'shift_scope_authority_event_present',true,
 'unverified_handoffs',0,'execution_authorized',false,'production_changed',false,
 'obligations',jsonb_build_array(jsonb_build_object('source_ref',t.source_ref,'original_work_id',null,'status','SOURCE_NOT_ADMITTED',
 'source_proof_verified',true,'continuity_identity_verified',true,'execution_permitted_by_handoff',false)))
 FROM reality_internal.governed_employee_shifts_v1 s JOIN reality_internal.governed_employee_shift_steps_v1 t ON t.shift_id=s.shift_id WHERE s.shift_id=sh
$guard$;
\ir ../sql/reality-final-loop-qualified-large-parent-admission-v1.sql
\ir ../sql/reality-final-loop-source-admission-scope-v1.sql
CREATE FUNCTION public.fid(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$ SELECT ('00000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid $$;
CREATE FUNCTION public.fhash(c text) RETURNS text LANGUAGE sql IMMUTABLE AS $$ SELECT 'sha256:'||repeat(c,64) $$;
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(fid(1),fid(2),fhash('a'),'RUNNING',now()-interval '1 minute',null,now()-interval '1 minute',now()+interval '7 hours');
INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(fid(1),fid(2),fhash('a'),'ACTIVE','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',jsonb_build_array(jsonb_build_object('step_index',2,'source_ref','https://github.com/maloney2323/Reality/pull/999')));
INSERT INTO reality_internal.governed_employee_shift_steps_v1
 SELECT fid(1),2,'SOURCE_CHECKED','OPEN_PULL_REQUEST','https://github.com/maloney2323/Reality/pull/999',proof,'sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex')
 FROM (SELECT jsonb_build_object('kind','GITHUB_SOURCE_READBACK','source_url','https://github.com/maloney2323/Reality/pull/999','provider_status','OPEN_PULL_REQUEST','read_only',true,'production_changed',false) proof) q;
INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(fid(3),'COMPLETED',now()-interval '3 minutes',now()-interval '1 minute'),(fid(4),'STARTED',now(),null);
INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(fid(5),'preview-governed-employee-shift-worker',now()-interval '1 second',now()+interval '2 minutes',null);
INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(fid(6),fid(2),fid(1),'CLAIMED_ONCE','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL',repeat('a',40),'fixture-release',fhash('b'),jsonb_build_object('plan_fingerprint',fhash('a'),'source_ref','https://github.com/maloney2323/Reality/pull/999','source_manifest_sha256',fhash('c'),'target_environment','CANONICAL_BENCHMARK_PREVIEW','production_changed',false));
INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(fid(4),fid(2),fid(1),'NORMAL_SIGNED_SHIFT',ARRAY['ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'],repeat('a',40),'fixture-release',fhash('d'),fid(6),fid(5));
INSERT INTO reality_internal.final_loop_pr_source_plans_v1(plan_id,shift_id,owner_id,plan_fingerprint,source_ref,source_proof_sha256,parent_original_work_id,parent_source_phase,source_head_sha,source_base_sha,source_manifest_sha256,database_plan_digest_sha256,file_count,proposed_scope_count,source_plan,staging_worker_run_id,staged_at)
 SELECT fid(7),fid(1),fid(2),fhash('a'),t.source_ref,t.proof_sha256,null,'NOT_ADMITTED',repeat('b',40),repeat('c',40),fhash('c'),'sha256:'||encode(sha256(convert_to(p::text,'UTF8')),'hex'),9,2,p,fid(3),now()-interval '2 minutes'
 FROM reality_internal.governed_employee_shift_steps_v1 t CROSS JOIN LATERAL (SELECT jsonb_build_object('status','FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING','native_phase','NOT_ADMITTED','original_work_id',null,'source_manifest_complete',true,'source_manifest_sha256',fhash('c'),'frozen_source_proof_sha256',t.proof_sha256,'source_ref',t.source_ref,'owner_id',fid(2),'shift_id',fid(1)) p) q;
UPDATE reality_internal.governed_worker_release_approvals_v1 a SET runtime_scope=a.runtime_scope||jsonb_build_object(
 'source_plan_id',p.plan_id,'source_plan_digest_sha256',p.database_plan_digest_sha256,'source_proof_sha256',p.source_proof_sha256,
 'capability_key','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL','owner_id',p.owner_id,'shift_id',p.shift_id,'original_work_id',null,'continuity_root_id',fid(10),'continuity_head_sha256',fhash('e'),'continuity_revision',3,'source_head_sha',p.source_head_sha)
 FROM reality_internal.final_loop_pr_source_plans_v1 p WHERE p.plan_id=fid(7);
GRANT SELECT ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT EXECUTE ON FUNCTION public.fid(int),public.fhash(text) TO service_role;
SET ROLE service_role;
DO $$DECLARE p jsonb;r jsonb;BEGIN
 SELECT source_plan INTO p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7);
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_EXACT_BUSINESS_WARRANT_REQUIRED' THEN RAISE EXCEPTION 'MAINTENANCE_WARRANT_BYPASSED: %',r;END IF;
 IF reality_internal.source_admission_scope_current_v1(fid(2),fid(1),(SELECT runtime_scope FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=fid(6))) IS DISTINCT FROM false THEN RAISE EXCEPTION 'MAINTENANCE_SCOPE_BYPASSED';END IF;
END$$;
RESET ROLE;
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS';
-- Missing claim and foreign lease are separate negative controls.
SET ROLE service_role;
DO $$DECLARE s jsonb;BEGIN
 SELECT runtime_scope INTO STRICT s FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=fid(6);
 IF reality_internal.source_admission_scope_current_v1(fid(2),fid(1),s) IS DISTINCT FROM true THEN RAISE EXCEPTION 'BUSINESS_SOURCE_SCOPE_NOT_QUALIFIED';END IF;
 IF reality_internal.source_admission_scope_current_v1(fid(2),fid(1),s||jsonb_build_object('source_head_sha',repeat('f',40))) IS DISTINCT FROM false THEN RAISE EXCEPTION 'SOURCE_HEAD_DRIFT_BYPASSED';END IF;
END$$;
RESET ROLE;
SET ROLE service_role;
DO $DECLARE p jsonb;r jsonb;BEGIN
 SELECT source_plan INTO STRICT p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7);
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_REGISTERED_SIGNED_ADMISSION_CAPABILITY_REQUIRED'
 THEN RAISE EXCEPTION 'UNCLAIMED_SOURCE_EVENT_BYPASSED: %',r;END IF;
END$;
RESET ROLE;
-- Fixture-only broker evidence, not proof of the actual emitter.
UPDATE reality_internal.governed_worker_release_approvals_v1
 SET source_admission_event_id=fid(7),source_admission_nonce=fid(11),
 source_admission_network_request_id=1,source_admission_queued_at=now()-interval '10 seconds',
 source_admission_worker_run_id=fid(4),source_admission_worker_lease_id=fid(12);
SET ROLE service_role;
DO $DECLARE p jsonb;r jsonb;BEGIN
 SELECT source_plan INTO STRICT p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7);
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_REGISTERED_SIGNED_ADMISSION_CAPABILITY_REQUIRED'
 THEN RAISE EXCEPTION 'FOREIGN_SOURCE_EVENT_LEASE_BYPASSED: %',r;END IF;
END$;
RESET ROLE;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET source_admission_worker_lease_id=fid(5);
UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=jsonb_set(runtime_scope,'{continuity_revision}','2');
SET ROLE service_role;
DO $$DECLARE p jsonb;r jsonb;BEGIN
 SELECT source_plan INTO STRICT p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7);
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_REGISTERED_SIGNED_ADMISSION_CAPABILITY_REQUIRED' THEN RAISE EXCEPTION 'STALE_CONTINUITY_RELEASE_BYPASSED: %',r;END IF;
END$$;
RESET ROLE;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=jsonb_set(runtime_scope,'{continuity_revision}','3');
SET ROLE service_role;
DO $$DECLARE p jsonb;r jsonb;BEGIN
 SELECT source_plan INTO STRICT p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7);
 IF p IS NULL OR jsonb_typeof(p)<>'object' THEN RAISE EXCEPTION 'FIXTURE_SERVICE_ROLE_MANIFEST_READ_FAILED';END IF;
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p||'{"native_phase":"CLAIMED"}'::jsonb);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_INDEPENDENT_CURRENT_MANIFEST_REQUIRED' THEN RAISE EXCEPTION 'DRIFT_BYPASSED: %',r;END IF;
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_NATIVE_ORIGINAL_BOUND_PENDING_ACCEPTANCE' OR r->>'execution_authorized' IS DISTINCT FROM 'false'
 OR (SELECT count(*) FROM reality_internal.riley_pr_review_originals_v1 WHERE phase='BLOCKED' AND attempts=0)<>1
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7) AND parent_original_work_id=r->>'original_work_id' AND source_plan=p)
 THEN RAISE EXCEPTION 'ATOMIC_PARENT_ADMISSION_FAILED: %',r;END IF;
 IF public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p)->>'status' IS DISTINCT FROM 'LARGE_PARENT_ALREADY_BOUND_NO_REPLAY'
 THEN RAISE EXCEPTION 'DUPLICATE_PARENT_ADMISSION';END IF;
END$$;
RESET ROLE;
