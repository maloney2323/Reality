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
 FROM reality_internal.governed_employee_shift_steps_v1 t CROSS JOIN LATERAL (SELECT jsonb_build_object('status','FULL_DRAFT_MANIFEST_READ_REVIEW_AUTHORITY_PENDING','native_phase','NOT_ADMITTED','original_work_id',null,'source_manifest_complete',true,'source_manifest_sha256',fhash('c'),'frozen_source_proof_sha256',t.proof_sha256,'source_ref',t.source_ref,'owner_id',fid(2),'shift_id',fid(1)) p) q;
UPDATE reality_internal.governed_worker_release_approvals_v1 a SET runtime_scope=a.runtime_scope||jsonb_build_object(
 'source_plan_id',p.plan_id,'source_plan_digest_sha256',p.database_plan_digest_sha256,'source_proof_sha256',p.source_proof_sha256,
 'capability_key','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL','owner_id',p.owner_id,'shift_id',p.shift_id,'original_work_id',null,'continuity_root_id',fid(10),'continuity_head_sha256',fhash('e'),'continuity_revision',3,'source_head_sha',p.source_head_sha)
 FROM reality_internal.final_loop_pr_source_plans_v1 p WHERE p.plan_id=fid(7);
-- Disposable broker fixture: the actual transport functions use a fake pg_net
-- endpoint, with no real secrets or network effects.
CREATE SCHEMA vault;
CREATE SCHEMA net;
CREATE TABLE vault.decrypted_secrets(name text,decrypted_secret text);
INSERT INTO vault.decrypted_secrets VALUES
 ('reality_riley_preview_worker_token_20261107',repeat('a',64)),
 ('reality_riley_preview_vercel_bypass_20261107','fixture-only-bypass');
CREATE TABLE net.fake_requests(id bigint GENERATED ALWAYS AS IDENTITY,target text,headers jsonb);
CREATE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer)
 RETURNS bigint LANGUAGE sql AS 'INSERT INTO net.fake_requests(target,headers) VALUES(url,headers) RETURNING id';
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN request_id uuid, ADD COLUMN scheduled_alias text,
 ADD COLUMN provider_alias_observed_at timestamptz, ADD COLUMN provider_alias_observed_deployment_id text,
 ADD COLUMN claimed_at timestamptz, ADD COLUMN approved_at timestamptz, ADD COLUMN expires_at timestamptz, ADD COLUMN proposal_fingerprint text;
ALTER TABLE reality_internal.governed_preview_shift_worker_leases_v1 ADD COLUMN next_wake_at timestamptz;
CREATE TABLE reality_internal.final_loop_resume_events_v1(event_id uuid,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,
 signal_kind text,source_receipt_sha256 text,previous_receipt_sha256 text,continuity_head_sha256 text,
 continuity_revision bigint,signal_next_action text,ledger_return_condition_sha256 text,release_continuation_claim_id uuid,
 parent_continuation_stage text,governed_wake_worker_run_id uuid,state text);
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(sh uuid) RETURNS jsonb LANGUAGE sql AS $proof$
 SELECT jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
 'owner_id',s.owner_id,'shift_id',s.shift_id,'plan_fingerprint',s.plan_fingerprint,
 'continuity_root_id','00000000-0000-4000-8000-000000000010','continuity_head_sha256','sha256:'||repeat('e',64),
 'revision',3,'frozen_shift_scope_sha256','sha256:'||repeat('9',64))
 FROM reality_internal.governed_employee_shifts_v1 s WHERE s.shift_id=sh
$proof$;
CREATE FUNCTION public.reality_read_governed_worker_release_schedule_v1(bigint) RETURNS jsonb LANGUAGE sql AS $schedule$
 SELECT jsonb_build_object('status','GOVERNED_RELEASE_CRON_SCHEDULE_READ_ONLY',
 'host','reality-signed-worker-maloney2323-5310s-projects.vercel.app','active',true,'credential_values_exposed',false,
 'method','POST','endpoint_path','/api/reality/governed-employee-shift-worker','read_only',true)
$schedule$;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET request_id=fid(13),
 scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app',claimed_at=clock_timestamp()-interval '1 minute',
 runtime_scope=runtime_scope||jsonb_build_object(
 'scheduled_alias','reality-signed-worker-maloney2323-5310s-projects.vercel.app',
 'runtime_database_project_ref','hvkfreoagbrphwghjajw','qualification_database_project_ref','abcdefghijklmnopqrst',
 'target_deployment_id','dpl_fixture0001','runtime_same_shift_verified',true,
 'independent_qualification_branch_verified',true,'independent_gateway_ci_verified',true,
 'child_execution_enabled',false,'parent_delivery_enabled',false,'cron_job_id',1,'gateway_ci_run_id',2,
 'admission_ci_run_id',3,'independent_admission_ci_verified',true);
\ir ../sql/reality-final-loop-source-admission-release-scope-v1.sql
\ir ../sql/reality-final-loop-source-admission-claim-v1.sql
-- Test-only observation doubles for the existing reservation and parent
-- reconciliation adapters. Their actual implementations are exercised in
-- the separate provider-reservation fixture; this fixture proves composition
-- with the same source-admission broker and its signed trigger.
CREATE TABLE reality_internal.fixture_wake_reconciliation_calls(kind text,identity uuid);
CREATE FUNCTION reality_internal.reconcile_terminal_provider_reservation_v1(p_run_id uuid)
 RETURNS integer LANGUAGE plpgsql AS $fixture$BEGIN INSERT INTO reality_internal.fixture_wake_reconciliation_calls VALUES('TERMINAL',p_run_id); RETURN 0; END$fixture$;
CREATE FUNCTION reality_internal.reconcile_expired_provider_worker_v1(p_lease_id uuid,p_claimed_at timestamptz,p_expires_at timestamptz,p_released_at timestamptz)
 RETURNS integer LANGUAGE plpgsql AS $fixture$BEGIN INSERT INTO reality_internal.fixture_wake_reconciliation_calls VALUES('EXPIRED_LEASE',p_lease_id); RETURN 0; END$fixture$;
CREATE FUNCTION reality_internal.try_staged_parent_integration_recovery_v1(p_shift_id uuid,p_successor_claim_id uuid)
 RETURNS boolean LANGUAGE plpgsql AS $fixture$BEGIN INSERT INTO reality_internal.fixture_wake_reconciliation_calls VALUES('PARENT',p_successor_claim_id); RETURN false; END$fixture$;
\ir ../sql/reality-final-loop-source-admission-broker-v1.sql
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT jsonb_build_object('role',current_setting('request.jwt.claim.role',true)) $$;
\ir ../sql/reality-final-loop-midshift-source-admission-approval-v1.sql
CREATE TRIGGER fixture_existing_alias_observed AFTER UPDATE OF provider_alias_observed_at ON reality_internal.governed_worker_release_approvals_v1
 FOR EACH ROW WHEN (OLD.provider_alias_observed_at IS NULL AND NEW.provider_alias_observed_at IS NOT NULL)
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
CREATE TRIGGER fixture_existing_lease_release AFTER UPDATE OF released_at,claim_id ON reality_internal.governed_preview_shift_worker_leases_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
GRANT SELECT ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT UPDATE ON reality_internal.governed_worker_release_approvals_v1 TO service_role;
GRANT EXECUTE ON FUNCTION public.fid(int),public.fhash(text) TO service_role;
SET ROLE service_role;
DO $$DECLARE p jsonb;r jsonb;BEGIN
 SELECT source_plan INTO p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7);
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_EXACT_BUSINESS_WARRANT_REQUIRED' THEN RAISE EXCEPTION 'MAINTENANCE_WARRANT_BYPASSED: %',r;END IF;
 IF reality_internal.source_admission_scope_current_v1(fid(2),fid(1),(SELECT runtime_scope FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=fid(6))) IS DISTINCT FROM false THEN RAISE EXCEPTION 'MAINTENANCE_SCOPE_BYPASSED';END IF;
END$$;
RESET ROLE;
-- Real authenticated approval function, on the same immutable maintenance
-- warrant. Generic approval, wrong principal, missing claim and expiry fail.
BEGIN;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='PREPARED',approved_at=NULL,expires_at=clock_timestamp()+interval '15 minutes',proposal_fingerprint=fhash('7'),
 runtime_scope=runtime_scope||jsonb_build_object('additional_source_authority','EXACT_SOURCE_ADMISSION_ONLY','additional_source_authority_minutes',480);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',true),set_config('request.jwt.claim.sub',fid(99)::text,true);
DO $$DECLARE r jsonb;BEGIN
 r:=public.reality_owner_approve_governed_signed_worker_release_v1(fid(13),fhash('7'),'APPROVE_EXACT_SOURCE_ADMISSION_RELEASE');
 IF r->>'owner_approval_granted' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'FOREIGN_OWNER_SOURCE_AUTHORITY';END IF;
END$$;
SELECT set_config('request.jwt.claim.sub',fid(2)::text,true);
DO $$DECLARE r jsonb;BEGIN
 r:=public.reality_owner_approve_governed_signed_worker_release_v1(fid(13),fhash('7'));
 IF r->>'owner_approval_granted' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'GENERIC_APPROVAL_EXPANDED_AUTHORITY';END IF;
 r:=public.reality_owner_approve_governed_signed_worker_release_v1(fid(13),fhash('7'),'APPROVE_EXACT_SOURCE_ADMISSION_RELEASE');
 IF r->>'status' IS DISTINCT FROM 'EXACT_PREVIEW_RELEASE_OWNER_APPROVED' THEN RAISE EXCEPTION 'EXACT_SOURCE_APPROVAL_REJECTED %',r;END IF;
END$$;
RESET ROLE;
SET LOCAL ROLE service_role;
DO $$DECLARE s jsonb;BEGIN
 SELECT runtime_scope INTO s FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=fid(6);
 IF NOT reality_internal.source_admission_scope_current_v1(fid(2),fid(1),s) OR reality_internal.source_admission_release_authority_current_v1(fid(6))
 THEN RAISE EXCEPTION 'PROPOSAL_OR_UNCLAIMED_APPROVAL_GRANTED_EFFECT';END IF;
END$$;
RESET ROLE;
-- Model the existing release controller's successful one-use claim.
UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='CLAIMED_ONCE',claimed_at=clock_timestamp();
SET LOCAL ROLE service_role;
DO $$BEGIN
 IF NOT reality_internal.source_admission_release_authority_current_v1(fid(6))
 OR (SELECT mode FROM reality_internal.governed_employee_completion_warrants_v1 WHERE shift_id=fid(1))<>'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 THEN RAISE EXCEPTION 'EXACT_MIDSHIFT_SOURCE_AUTHORITY_NOT_BOUND';END IF;
END$$;
RESET ROLE;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET approved_at=clock_timestamp()-interval '8 hours 1 minute';
SET LOCAL ROLE service_role;
DO $$BEGIN IF reality_internal.source_admission_release_authority_current_v1(fid(6)) THEN RAISE EXCEPTION 'EXPIRED_SOURCE_AUTHORITY_ACCEPTED';END IF;END$$;
RESET ROLE;
ROLLBACK;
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
DO $missing_claim$DECLARE p jsonb;r jsonb;BEGIN
 SELECT source_plan INTO STRICT p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7);
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_REGISTERED_SIGNED_ADMISSION_CAPABILITY_REQUIRED'
 THEN RAISE EXCEPTION 'UNCLAIMED_SOURCE_EVENT_BYPASSED: %',r;END IF;
END$missing_claim$;
RESET ROLE;
-- The active lease must prevent delivery even after alias observation.
SET ROLE service_role;
DO $$DECLARE r jsonb; s jsonb;BEGIN
 SELECT runtime_scope INTO STRICT s FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=fid(6);
 IF reality_internal.canonical_worker_release_scope_current_v1(fid(2),fid(1),'reality-signed-worker-maloney2323-5310s-projects.vercel.app',s) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'CANONICAL_SOURCE_RELEASE_SCOPE_NOT_QUALIFIED';END IF;
 r:=public.reality_record_review_release_alias_observation_v1(fid(2),fid(1),repeat('a',40),'fixture-release','reality-signed-worker-maloney2323-5310s-projects.vercel.app','dpl_fixture0001');
 IF r->>'status' IS DISTINCT FROM 'SOURCE_ADMISSION_RELEASE_ALIAS_OBSERVED_GOVERNED_TRIGGER_NOTIFIED'
 OR r->>'wake_queued' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'ALIAS_OBSERVATION_OR_SINGLEFLIGHT_FAILED: %',r;END IF;
END$$;
RESET ROLE;
-- Existing lease-release trigger must drain the exact persisted event once.
UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET lease_expires_at=clock_timestamp()-interval '1 second',released_at=clock_timestamp() WHERE claim_id=fid(5);
DO $$DECLARE x record;BEGIN
 SELECT * INTO STRICT x FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=fid(6);
 IF x.source_admission_event_id IS DISTINCT FROM fid(7) OR x.source_admission_nonce IS NULL
 OR x.source_admission_network_request_id IS NULL
 OR (SELECT count(*) FROM net.fake_requests WHERE headers->>'x-reality-governed-wake-kind'='SOURCE_ADMISSION'
 AND headers->>'x-reality-governed-event-id'=fid(7)::text
 AND headers->>'x-reality-governed-wake-nonce'=x.source_admission_nonce::text)<>1
 THEN
  -- Diagnostic only in this disposable fixture. Never let a later manual
  -- invocation turn a failed lease-release trigger into a passing test.
  PERFORM reality_internal.notify_final_loop_governed_trigger_v1(fid(1));
  RAISE EXCEPTION 'SOURCE_ADMISSION_BROKER_TRANSPORT_NOT_QUEUED';
 END IF;
 IF reality_internal.notify_final_loop_governed_trigger_v1(fid(1)) IS NOT NULL
 OR (SELECT count(*) FROM net.fake_requests)<>1 THEN RAISE EXCEPTION 'SOURCE_ADMISSION_DUPLICATE_TRANSPORT';END IF;
END$$;
DO $combined$BEGIN
 IF (SELECT count(*) FROM reality_internal.fixture_wake_reconciliation_calls WHERE kind='TERMINAL' AND identity=fid(4))<>1
 OR (SELECT count(*) FROM reality_internal.fixture_wake_reconciliation_calls WHERE kind='PARENT' AND identity IS NULL)<>1
 THEN RAISE EXCEPTION 'COMBINED_LEASE_RELEASE_RECONCILIATION_LOST';END IF;
END$combined$;
-- Start the fixture receiver after the broker's persisted queue time.
UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=null,claimed_at=clock_timestamp(),lease_expires_at=clock_timestamp()+interval '2 minutes' WHERE claim_id=fid(5);
UPDATE reality_internal.signed_worker_actual_runs_v1 SET started_at=clock_timestamp() WHERE run_id=fid(4);
SET ROLE service_role;
DO $$DECLARE r jsonb; nonce uuid;BEGIN
 SELECT source_admission_nonce INTO STRICT nonce FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=fid(6);
 r:=public.reality_claim_canonical_governed_wake_v1(fid(2),fid(1),fhash('a'),fid(7),fid(11),'SOURCE_ADMISSION',repeat('a',40),fid(4),fid(5));
 IF r->>'status' IS DISTINCT FROM 'SOURCE_ADMISSION_EVENT_NOT_CLAIMED_NO_REPLAY' THEN RAISE EXCEPTION 'FOREIGN_NONCE_BYPASSED: %',r;END IF;
 r:=public.reality_claim_canonical_governed_wake_v1(fid(2),fid(1),fhash('a'),fid(7),nonce,'SOURCE_ADMISSION',repeat('a',40),fid(4),fid(12));
 IF r->>'status' IS DISTINCT FROM 'SOURCE_ADMISSION_EVENT_NOT_CLAIMED_NO_REPLAY' THEN RAISE EXCEPTION 'FOREIGN_LEASE_BYPASSED: %',r;END IF;
 r:=public.reality_claim_canonical_governed_wake_v1(fid(2),fid(1),fhash('a'),fid(7),nonce,'SOURCE_ADMISSION',repeat('a',40),fid(4),fid(5));
 IF r->>'status' IS DISTINCT FROM 'EXACT_SOURCE_ADMISSION_EVENT_CLAIMED' OR r->>'execution_authorized' IS DISTINCT FROM 'false'
 OR r->>'source_plan_id' IS DISTINCT FROM fid(7)::text OR r->>'original_work_id' IS NOT NULL THEN RAISE EXCEPTION 'EXACT_CLAIM_FAILED: %',r;END IF;
 r:=public.reality_claim_canonical_governed_wake_v1(fid(2),fid(1),fhash('a'),fid(7),nonce,'SOURCE_ADMISSION',repeat('a',40),fid(4),fid(5));
 IF r->>'status' IS DISTINCT FROM 'SOURCE_ADMISSION_EVENT_NOT_CLAIMED_NO_REPLAY' THEN RAISE EXCEPTION 'DUPLICATE_NONCE_CLAIM';END IF;
END$$;
RESET ROLE;
-- Deliberately corrupt the fixture lease witness and ensure the final writer
-- independently rejects it even after the broker consumed the event.
UPDATE reality_internal.governed_worker_release_approvals_v1 SET source_admission_worker_lease_id=fid(12);
SET ROLE service_role;
DO $$DECLARE p jsonb;r jsonb;BEGIN
 SELECT source_plan INTO STRICT p FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7);
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_REGISTERED_SIGNED_ADMISSION_CAPABILITY_REQUIRED'
 THEN RAISE EXCEPTION 'FOREIGN_SOURCE_EVENT_LEASE_BYPASSED: %',r;END IF;
END$$;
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
 -- A historical draft inventory remains unchanged. Still-draft and drifted
 -- observations must fail even after the exact admission event was claimed.
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_INDEPENDENT_CURRENT_MANIFEST_REQUIRED' THEN RAISE EXCEPTION 'DRAFT_ADMISSION_BYPASSED: %',r;END IF;
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),jsonb_set(p,'{status}','"FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING"')||'{"native_phase":"CLAIMED"}'::jsonb);
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_INDEPENDENT_CURRENT_MANIFEST_REQUIRED' THEN RAISE EXCEPTION 'DRIFT_BYPASSED: %',r;END IF;
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),jsonb_set(p,'{status}','"FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING"')||jsonb_build_object('source_manifest_sha256',fhash('f')));
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_INDEPENDENT_CURRENT_MANIFEST_REQUIRED' THEN RAISE EXCEPTION 'CHANGED_MANIFEST_BYPASSED: %',r;END IF;
 r:=public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),jsonb_set(p,'{status}','"FULL_MANIFEST_READ_EXACT_ORIGINAL_ADMISSION_PENDING"'));
 IF r->>'status' IS DISTINCT FROM 'LARGE_PARENT_NATIVE_ORIGINAL_BOUND_PENDING_ACCEPTANCE' OR r->>'execution_authorized' IS DISTINCT FROM 'false'
 OR (SELECT count(*) FROM reality_internal.riley_pr_review_originals_v1 WHERE phase='BLOCKED' AND attempts=0)<>1
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_pr_source_plans_v1 WHERE plan_id=fid(7) AND parent_original_work_id=r->>'original_work_id' AND source_plan=p)
 THEN RAISE EXCEPTION 'ATOMIC_PARENT_ADMISSION_FAILED: %',r;END IF;
 IF public.reality_admit_qualified_large_pr_parent_v1(fid(7),fid(4),p)->>'status' IS DISTINCT FROM 'LARGE_PARENT_ALREADY_BOUND_NO_REPLAY'
 THEN RAISE EXCEPTION 'DUPLICATE_PARENT_ADMISSION';END IF;
END$$;
RESET ROLE;

-- Reuse the exact admitted original, including the same finite business shift.
-- These fixture columns model the existing native review and approval tables.
CREATE TABLE IF NOT EXISTS reality_internal.final_loop_child_approval_packets_v1 (
 packet_id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
 plan_id uuid NOT NULL REFERENCES reality_internal.final_loop_pr_source_plans_v1(plan_id),
 shift_id uuid NOT NULL,
 owner_id uuid NOT NULL,
 parent_original_work_id text NOT NULL CHECK
  (parent_original_work_id ~ '^work:[a-f0-9]{32}$'),
 source_ref text NOT NULL,
 source_manifest_sha256 text NOT NULL CHECK
  (source_manifest_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 acceptance_contract_sha256 text NOT NULL CHECK
  (acceptance_contract_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 authority_effect text NOT NULL DEFAULT 'READ_ONLY_INTERNAL_PR_REVIEW'
  CHECK(authority_effect='READ_ONLY_INTERNAL_PR_REVIEW'),
 state text NOT NULL DEFAULT 'AWAITING_EXACT_OWNER_APPROVAL'
  CHECK(state IN ('AWAITING_EXACT_OWNER_APPROVAL','APPROVED_ONCE',
                  'EFFECT_RESERVED_RECONCILE_ONLY')),
 proposal_fingerprint text NOT NULL CHECK
  (proposal_fingerprint ~ '^sha256:[a-f0-9]{64}$'),
 owner_approval_request_id uuid,
 owner_approval_receipt_sha256 text CHECK
  (owner_approval_receipt_sha256 IS NULL OR
   owner_approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 approved_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
 UNIQUE(plan_id,acceptance_contract_sha256)
);

GRANT SELECT,INSERT,UPDATE ON reality_internal.final_loop_child_approval_packets_v1 TO service_role;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
GRANT USAGE ON SCHEMA extensions TO service_role;
CREATE TABLE public.universe_events(event_id uuid,continuity_root_id uuid,worldline_id uuid,entity_id uuid,entity_type text,epistemic_status text,event_kind text,payload jsonb,content_hash text);
CREATE FUNCTION public.reality_continuity_canonical_json_v1(p jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT p::text$$;
GRANT SELECT ON public.universe_events TO service_role;
ALTER TABLE reality_internal.final_loop_child_approval_packets_v1 ADD COLUMN same_obligation_recovery_approval jsonb, ADD COLUMN corrective_recovery_approval jsonb;
ALTER TABLE public.universe_events ADD COLUMN parent_event_id uuid, ADD COLUMN effective_time timestamptz,ADD COLUMN assertion_time timestamptz,ADD COLUMN evidence_refs jsonb,ADD COLUMN provenance jsonb,ADD COLUMN lineage_hash text;
GRANT INSERT ON public.universe_events TO service_role;
\ir ../sql/reality-final-loop-bounded-original-qualification-v1.sql
CREATE TRIGGER fixture_exact_owner_goal AFTER UPDATE OF state ON reality_internal.final_loop_child_approval_packets_v1
 FOR EACH ROW WHEN (OLD.state IS DISTINCT FROM NEW.state) EXECUTE FUNCTION reality_internal.reality_final_loop_record_owner_goal_acceptance_v1();
UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET registered_capabilities=array_append(registered_capabilities,'PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET') WHERE worker_run_id=fid(4);
-- Exercise the durable return after a committed admission lost its response.
-- Roll back only the disposable test branch to preserve the existing active-run
-- and owner-approval regressions below.
ALTER TABLE reality_internal.signed_worker_actual_runs_v1 ADD COLUMN worker_stage text;
-- Past authorization is evidence, not current authority: test an admission
-- that really completed inside a now-expired exact eight-hour grant.
BEGIN;
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at='infinity'::timestamptz WHERE shift_id=fid(1);
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' WHERE shift_id=fid(1);
UPDATE reality_internal.governed_worker_release_approvals_v1
 SET approved_at=clock_timestamp()-interval '9 hours',claimed_at=clock_timestamp()-interval '9 hours'+interval '1 second',
 provider_alias_observed_at=clock_timestamp()-interval '9 hours'+interval '2 seconds',
 source_admission_queued_at=clock_timestamp()-interval '9 hours'+interval '3 seconds',
 runtime_scope=runtime_scope||jsonb_build_object('additional_source_authority','EXACT_SOURCE_ADMISSION_ONLY','additional_source_authority_minutes',480)
 WHERE claim_id=fid(6);
UPDATE reality_internal.signed_worker_actual_runs_v1
 SET status='COMPLETED',started_at=clock_timestamp()-interval '9 hours'+interval '4 seconds',
 finished_at=clock_timestamp()-interval '9 hours'+interval '30 seconds',worker_stage='WORKER_RESPONSE_PUBLICATION'
 WHERE run_id=fid(4);
DO $$DECLARE d text;r jsonb;BEGIN
 d:=reality_internal.final_loop_pr_review_acceptance_digest_v1(fid(7));
 IF reality_internal.source_admission_release_authority_current_v1(fid(6)) THEN
  RAISE EXCEPTION 'EXPIRED_SOURCE_ADMISSION_REAUTHORIZED';END IF;
 -- A completed run outside the original authorized interval is not proof.
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET finished_at=clock_timestamp()-interval '30 minutes' WHERE run_id=fid(4);
 r:=public.reality_prepare_final_loop_child_approval_v1(fid(7),d,fid(4));
 IF r->>'status' IS DISTINCT FROM 'FINAL_LOOP_INDEPENDENT_PARENT_ACCEPTANCE_OR_SOURCE_NOT_VERIFIED'
  THEN RAISE EXCEPTION 'OUT_OF_WINDOW_ADMISSION_ACCEPTED %',r;END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET finished_at=clock_timestamp()-interval '9 hours'+interval '30 seconds' WHERE run_id=fid(4);
 r:=public.reality_prepare_final_loop_child_approval_v1(fid(7),d,fid(4));
 IF r->>'status' IS DISTINCT FROM 'FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED'
 OR r->>'owner_approval_granted' IS DISTINCT FROM 'false' OR r->>'execution_authorized' IS DISTINCT FROM 'false'
 OR (SELECT count(*) FROM reality_internal.final_loop_child_approval_packets_v1)<>1
 OR (SELECT count(*) FROM reality_internal.riley_pr_review_originals_v1)<>1
 OR (SELECT count(*) FROM net.fake_requests)<>1 OR (SELECT count(*) FROM public.universe_events)<>0
 OR reality_internal.source_admission_release_authority_current_v1(fid(6))
 THEN RAISE EXCEPTION 'EXPIRED_HISTORICAL_ADMISSION_PROPOSAL_INVALID %',r;END IF;
END$$;
ROLLBACK;
BEGIN;
UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp(),worker_stage='WORKER_RESPONSE_PUBLICATION' WHERE run_id=fid(4);
SET LOCAL ROLE service_role;
DO $$DECLARE d text;r jsonb;BEGIN
 d:=reality_internal.final_loop_pr_review_acceptance_digest_v1(fid(7));
 r:=public.reality_prepare_final_loop_child_approval_v1(fid(7),d,fid(4));
 IF r->>'status' IS DISTINCT FROM 'FINAL_LOOP_INDEPENDENT_PARENT_ACCEPTANCE_OR_SOURCE_NOT_VERIFIED' THEN RAISE EXCEPTION 'COMPLETED_RUN_REUSED_AS_ACTIVE_LEASE: %',r;END IF;
END$$;
RESET ROLE;
DO $$DECLARE d text;r jsonb;packet uuid;BEGIN
 d:=reality_internal.final_loop_pr_review_acceptance_digest_v1(fid(7));
 r:=public.reality_prepare_final_loop_child_approval_v1(fid(7),d,fid(3));
 IF r->>'status' IS DISTINCT FROM 'FINAL_LOOP_INDEPENDENT_PARENT_ACCEPTANCE_OR_SOURCE_NOT_VERIFIED' THEN RAISE EXCEPTION 'UNBOUND_COMPLETED_RUN_ACCEPTED: %',r;END IF;
 r:=public.reality_prepare_final_loop_child_approval_v1(fid(7),d,fid(4));
 IF r->>'status' IS DISTINCT FROM 'FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED'
 OR r->>'execution_authorized' IS DISTINCT FROM 'false' OR r->>'owner_approval_granted' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'DURABLE_ADMISSION_RETURN_NOT_PREPARED: %',r;END IF;
 packet:=(r->>'packet_id')::uuid;
 r:=public.reality_prepare_final_loop_child_approval_v1(fid(7),d,fid(4));
 IF r->>'packet_id' IS DISTINCT FROM packet::text
 OR (SELECT count(*) FROM reality_internal.final_loop_child_approval_packets_v1)<>1
 OR (SELECT count(*) FROM reality_internal.riley_pr_review_originals_v1)<>1
 OR (SELECT count(*) FROM net.fake_requests)<>1
 OR (SELECT count(*) FROM public.universe_events)<>0
 THEN RAISE EXCEPTION 'DURABLE_ADMISSION_RETURN_REPLAY_OR_AUTHORITY';END IF;
END$$;
ROLLBACK;
SET ROLE service_role;
DO $$DECLARE d text; b jsonb; p jsonb; packet uuid;BEGIN
 d:=reality_internal.final_loop_pr_review_acceptance_digest_v1(fid(7));
 IF d IS NULL THEN RAISE EXCEPTION 'BOUNDED_ORIGINAL_DIGEST_NOT_RESTORED';END IF;
 b:=reality_internal.read_final_loop_child_approval_preflight_v1(fid(1));
 IF b#>>'{plans,0,pending_exact_owner_approval}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'BOUNDED_ORIGINAL_PREFLIGHT_NOT_RESTORED: %',b;END IF;
 p:=public.reality_prepare_final_loop_child_approval_v1(fid(7),d,fid(3));
 IF p->>'status' IS DISTINCT FROM 'FINAL_LOOP_INDEPENDENT_PARENT_ACCEPTANCE_OR_SOURCE_NOT_VERIFIED' THEN RAISE EXCEPTION 'FOREIGN_WORKER_PACKET_BYPASS: %',p;END IF;
 p:=public.reality_prepare_final_loop_child_approval_v1(fid(7),d,fid(4));
 IF p->>'status' IS DISTINCT FROM 'FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED' OR p->>'execution_authorized' IS DISTINCT FROM 'false' OR p->>'owner_approval_granted' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'BOUNDED_ORIGINAL_PACKET_NOT_RESTORED: %',p;END IF;
 packet:=(p->>'packet_id')::uuid;
 b:=reality_internal.read_final_loop_child_approval_preflight_v1(fid(1));
 IF b#>>'{plans,0,existing_exact_owner_packet_pending}' IS DISTINCT FROM 'true' OR b#>>'{plans,0,existing_exact_owner_packet_id}' IS DISTINCT FROM packet::text OR b#>>'{plans,0,pending_exact_owner_approval}' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'EXISTING_PACKET_READBACK_FAILED: %',b;END IF;
 p:=public.reality_prepare_final_loop_child_approval_v1(fid(7),d,fid(4));
 IF p->>'packet_id' IS DISTINCT FROM packet::text OR (SELECT count(*) FROM reality_internal.final_loop_child_approval_packets_v1)<>1 THEN RAISE EXCEPTION 'DUPLICATE_PACKET';END IF;
END$$;
-- Exact authenticated approval remains a separate decision. The actual
-- transaction and existing Universe trigger are exercised together.
DO $$DECLARE a record;r jsonb;b jsonb;BEGIN
 SELECT * INTO STRICT a FROM reality_internal.final_loop_child_approval_packets_v1;
 r:=public.reality_owner_approve_final_loop_child_v1(fid(99),a.packet_id,a.proposal_fingerprint,a.source_manifest_sha256,fid(23));
 IF r->>'approved' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'FOREIGN_OWNER_APPROVAL_BYPASS';END IF;
 r:=public.reality_owner_approve_final_loop_child_v1(a.owner_id,a.packet_id,a.proposal_fingerprint,a.source_manifest_sha256,fid(23));
 IF r->>'status' IS DISTINCT FROM 'FINAL_LOOP_EXACT_CHILD_REVIEW_OWNER_APPROVED_ONCE' OR r->>'execution_authorized' IS DISTINCT FROM 'false'
  OR (SELECT count(*) FROM public.universe_events WHERE entity_type='reality_final_loop_owner_accepted_goal_v1' AND payload->>'owner_approval_receipt_sha256'=r->>'approval_receipt_sha256')<>1
 THEN RAISE EXCEPTION 'BOUNDED_OWNER_APPROVAL_ATOMIC_EVENT_FAILED: %',r;END IF;
 b:=reality_internal.read_final_loop_child_approval_preflight_v1(fid(1));
 IF b#>>'{plans,0,independent_goal_acceptance_verified}' IS DISTINCT FROM 'true' OR b#>>'{plans,0,canonical_review_handoff,parent_original_work_id}' IS DISTINCT FROM a.parent_original_work_id
 THEN RAISE EXCEPTION 'BOUNDED_APPROVAL_INDEPENDENT_READBACK_FAILED: %',b;END IF;
 r:=public.reality_owner_approve_final_loop_child_v1(a.owner_id,a.packet_id,a.proposal_fingerprint,a.source_manifest_sha256,fid(24));
 IF r->>'approved' IS DISTINCT FROM 'false' OR (SELECT count(*) FROM public.universe_events)<>1 THEN RAISE EXCEPTION 'DUPLICATE_OWNER_ACCEPTANCE';END IF;
END$$;
RESET ROLE;
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=clock_timestamp()-interval '1 second' WHERE shift_id=fid(1);
SET ROLE service_role;
DO $$BEGIN IF reality_internal.final_loop_pr_review_acceptance_digest_v1(fid(7)) IS NOT NULL THEN RAISE EXCEPTION 'EXPIRED_SHIFT_GOAL_BYPASS';END IF;END$$;
RESET ROLE;

-- The same final broker must retain failed-worker reservation reconciliation
-- and old-lease identity after the source event has been consumed.
CREATE TRIGGER fixture_terminal_worker AFTER UPDATE OF status ON reality_internal.signed_worker_actual_runs_v1
 FOR EACH ROW WHEN (OLD.status='STARTED' AND NEW.status IN ('COMPLETED','FAILED'))
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='FAILED',finished_at=clock_timestamp() WHERE run_id=fid(4);
UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET claim_id=fid(12) WHERE claim_id=fid(5);
DO $$BEGIN
 IF (SELECT count(*) FROM reality_internal.fixture_wake_reconciliation_calls WHERE kind='TERMINAL' AND identity=fid(4))<>2
 OR (SELECT count(*) FROM reality_internal.fixture_wake_reconciliation_calls WHERE kind='EXPIRED_LEASE' AND identity=fid(5))<>1
 OR (SELECT count(*) FROM net.fake_requests)<>1
 THEN RAISE EXCEPTION 'COMBINED_WAKE_RECOVERY_OR_REPLAY_REGRESSION';END IF;
END$$;
