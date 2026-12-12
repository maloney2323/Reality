\set ON_ERROR_STOP on
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
  claim_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,state text,capability_key text,release_sha text,
  provider_alias_observed_at timestamptz,claimed_at timestamptz,expires_at timestamptz,scheduled_alias text,
  provider_alias_observed_deployment_id text,runtime_scope jsonb);
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 owner_id uuid,shift_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,
 planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(owner_id uuid,shift_id uuid,plan_fingerprint text,state text,mode text);
CREATE TABLE reality_internal.owner_maintenance_verified_artifact_handoffs_v1(
 owner_id uuid,shift_id uuid,maintenance_id uuid,source_ref text,exact_candidate_commit_sha text,
 candidate_source_blob_sha text,source_case_ci_receipt_sha256 text,review_receipt_sha256 text,
 github_artifact_digest text,observed_worker_run_id uuid,target_review_worker_run_id uuid,target_review_receipt_sha256 text);
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(
 owner_id uuid,claimed_shift_id uuid,incident_id uuid,source_ref text,independent_frozen_test_receipt_sha256 text,
 original_job_completed boolean,production_changed boolean,exact_install_approval_receipt_sha256 text);
CREATE TABLE reality_internal.owner_maintenance_independent_case_ci_v1(
 owner_id uuid,shift_id uuid,maintenance_id uuid,source_ref text,case_specific_ci_receipt_sha256 text,
 source_epoch_frozen_red_verified boolean,code_correction_green_verified boolean);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid, status text,finished_at timestamptz);
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,condition_kind text CHECK(condition_kind='QUALIFIER_PROOF_CHANGED'),
 continuity_head_sha256 text,continuity_revision bigint,subscribed_receipt_sha256 text,next_qualified_action text,
 unresolved_proof_gates jsonb,proposed_transition text,state text,last_signaled_receipt_sha256 text,updated_at timestamptz,
 UNIQUE(shift_id,original_work_id,condition_kind));
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),owner_id uuid,shift_id uuid,original_work_id text,source_ref text,
 signal_kind text CHECK(signal_kind='QUALIFIER_PROOF_CHANGED'),continuity_head_sha256 text,continuity_revision bigint,
 previous_receipt_sha256 text,source_receipt_sha256 text,event_causality_sha256 text,signal_next_action text,
 release_continuation_claim_id uuid,governed_wake_requested_at timestamptz,
 governed_wake_worker_run_id uuid,state text DEFAULT 'SHADOW_PENDING',observed_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,released_at timestamptz,lease_expires_at timestamptz);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid,worker_lease_id uuid,release_claim_id uuid,owner_id uuid,shift_id uuid,running_release_sha text,registered_capabilities text[]);
CREATE TABLE reality_internal.target_wake_fixture(shift_id uuid,proof jsonb,event_id uuid,reviewer uuid,lease uuid,release_sha text,verdict text);
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(uuid) RETURNS jsonb
 LANGUAGE sql AS $$ SELECT proof FROM reality_internal.target_wake_fixture WHERE shift_id=$1 $$;
\ir ../sql/reality-exact-maintenance-install-target-review-wake-v1.sql
\ir ../sql/reality-exact-maintenance-install-target-review-wake-v1.sql
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;

DO $fixture$
DECLARE own uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid(); rel uuid:=gen_random_uuid(); maint uuid:=gen_random_uuid();
 producer uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid(); root uuid:=gen_random_uuid();
 work text:='work:'||repeat('c',32); plan text:='sha256:'||repeat('a',64); head text:='sha256:'||repeat('b',64);
 src text:='https://github.com/maloney2323/Reality/pull/201'; sha text:=repeat('e',40); blob text:=repeat('c',40);
 prior text:='sha256:'||repeat('1',64); proof text:='sha256:'||repeat('2',64); digest text:='sha256:'||repeat('3',64);
 verdict text:='sha256:'||repeat('4',64); ev uuid; a jsonb; scope jsonb; world jsonb;
 cap text:='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW';
BEGIN
 a:=jsonb_build_object('owner_id',own,'shift_id',sh,'maintenance_id',maint,'source_ref',src,
  'candidate_commit_sha',sha,'candidate_source_blob_sha',blob,'case_ci_receipt_sha256',prior,
  'artifact_receipt_sha256',proof,'github_artifact_digest',digest);
 scope:=jsonb_build_object('maintenance_target_review_only',true,'target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'runtime_database_project_ref','hvkfreoagbrphwghjajw','owner_id',own,'shift_id',sh,'plan_fingerprint',plan,
  'target_deployment_id','dpl_fixture','original_work_id',work,'source_ref',src,'maintenance_id',maint,
  'continuity_root_id',root,'continuity_head_sha256',head,'continuity_revision',9,'exact_target_review_artifact',a,
  'child_execution_enabled',false,'parent_delivery_enabled',false,'installation_authorized',false,'production_changed',false);
 world:=jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING','owner_id',own,'shift_id',sh,
  'continuity_root_id',root,'continuity_head_sha256',head,'revision',9,'read_only',true,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,
  'jobs',jsonb_build_array(jsonb_build_object('original_work_id',work,'source_ref',src)));
 INSERT INTO reality_internal.target_wake_fixture VALUES(sh,world,NULL,reviewer,lease,sha,verdict);
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(own,sh,plan,now(),NULL,now()-interval '1 minute','infinity');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(own,sh,plan,'ACTIVE','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(rel,own,sh,'PREPARED',cap,sha,now(),now()-interval '1 second',
  now()+interval '5 minutes','reality-signed-worker-maloney2323-5310s-projects.vercel.app','dpl_fixture',scope);
 INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1 VALUES(own,sh,maint,src,prior,false,false,NULL);
 INSERT INTO reality_internal.owner_maintenance_independent_case_ci_v1 VALUES(own,sh,maint,src,prior,true,true);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(producer,'COMPLETED',now()),(reviewer,'STARTED',NULL);
 INSERT INTO reality_internal.owner_maintenance_verified_artifact_handoffs_v1 VALUES(own,sh,maint,src,sha,blob,prior,proof,digest,producer,NULL,NULL);
 IF reality_internal.stage_exact_maintenance_target_review_wake_v1(rel) IS NOT NULL THEN RAISE EXCEPTION 'UNACTIVATED_TARGET_REVIEW_WOKE';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='CLAIMED_ONCE',
  runtime_scope=jsonb_set(scope,'{exact_target_review_artifact,artifact_receipt_sha256}',to_jsonb(verdict)) WHERE claim_id=rel;
 IF reality_internal.stage_exact_maintenance_target_review_wake_v1(rel) IS NOT NULL THEN RAISE EXCEPTION 'FOREIGN_ARTIFACT_WOKE_TARGET_REVIEW';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=scope WHERE claim_id=rel;
 UPDATE reality_internal.target_wake_fixture SET proof=jsonb_set(world,'{revision}','10'::jsonb) WHERE shift_id=sh;
 IF reality_internal.stage_exact_maintenance_target_review_wake_v1(rel) IS NOT NULL THEN RAISE EXCEPTION 'STALE_CONTINUITY_WOKE_TARGET_REVIEW';END IF;
 UPDATE reality_internal.target_wake_fixture SET proof=world WHERE shift_id=sh;
 ev:=reality_internal.stage_exact_maintenance_target_review_wake_v1(rel);
 IF ev IS NULL OR (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=ev AND owner_id=own AND shift_id=sh
   AND original_work_id=work AND source_ref=src AND source_receipt_sha256=proof AND previous_receipt_sha256=prior
   AND release_continuation_claim_id=rel AND signal_next_action=cap)<>1
 THEN RAISE EXCEPTION 'EXACT_TARGET_REVIEW_NOT_STAGED';END IF;
 IF reality_internal.stage_exact_maintenance_target_review_wake_v1(rel) IS NOT NULL THEN RAISE EXCEPTION 'TARGET_REVIEW_WAKE_DUPLICATED';END IF;
 UPDATE reality_internal.target_wake_fixture SET event_id=ev WHERE shift_id=sh;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=reviewer WHERE event_id=ev;
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(lease,NULL,now()+interval '5 minutes');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(reviewer,lease,rel,own,sh,sha,ARRAY[cap]);
 UPDATE reality_internal.owner_maintenance_verified_artifact_handoffs_v1 SET target_review_worker_run_id=reviewer,target_review_receipt_sha256=verdict WHERE maintenance_id=maint;
END $fixture$;
SET LOCAL ROLE service_role;
DO $ack$
DECLARE w record; out jsonb;
BEGIN
 SELECT * INTO STRICT w FROM reality_internal.target_wake_fixture;
 IF public.reality_ack_exact_maintenance_target_review_wake_v1(w.event_id,w.reviewer,w.lease,w.release_sha,'sha256:'||repeat('0',64)) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_TARGET_REVIEW_RECEIPT_ACKED';END IF;
 out:=public.reality_ack_exact_maintenance_target_review_wake_v1(w.event_id,w.reviewer,w.lease,w.release_sha,w.verdict);
 IF NOT coalesce(out @> '{"status":"EXACT_MAINTENANCE_TARGET_REVIEW_RECEIPT_REOBSERVED","installation_authorized":false,"owner_approval_ready":false,"original_job_completed":false}'::jsonb,false)
 THEN RAISE EXCEPTION 'EXACT_TARGET_REVIEW_ACK_MISSING';END IF;
 IF public.reality_ack_exact_maintenance_target_review_wake_v1(w.event_id,w.reviewer,w.lease,w.release_sha,w.verdict) IS NOT NULL
 THEN RAISE EXCEPTION 'TARGET_REVIEW_ACK_REPLAYED';END IF;
END $ack$;
RESET ROLE;
-- Test the real alias-observation function without installing the provider
-- notifier in this fixture. Its timestamp is the one-use trigger input.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN request_id uuid NOT NULL DEFAULT gen_random_uuid(), ADD COLUMN release_ref text,
 ADD COLUMN approval_receipt_sha256 text, ADD COLUMN approved_at timestamptz;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN governed_wake_request_id bigint;
CREATE FUNCTION reality_internal.canonical_worker_release_scope_current_v1(uuid,uuid,text,jsonb)
RETURNS boolean LANGUAGE sql AS $$
 SELECT EXISTS(SELECT 1 FROM reality_internal.target_wake_fixture f WHERE f.shift_id=$2
  AND f.proof->>'owner_id'=$1::text AND f.proof->>'continuity_head_sha256'=$4->>'continuity_head_sha256'
  AND f.proof->>'revision'=$4->>'continuity_revision')
$$;
UPDATE reality_internal.governed_worker_release_approvals_v1
 SET provider_alias_observed_at=NULL,provider_alias_observed_deployment_id=NULL,
 release_ref='fixture/exact-target-review',approval_receipt_sha256='sha256:'||repeat('5',64),
 approved_at=claimed_at-interval '1 second';
SET LOCAL ROLE service_role;
DO $observe$
DECLARE w record; x jsonb; observed_at timestamptz;
BEGIN
 SELECT * INTO STRICT w FROM reality_internal.governed_worker_release_approvals_v1;
 x:=public.reality_record_exact_target_reviewer_alias_v1(w.owner_id,w.shift_id,w.release_sha,
  w.release_ref,w.scheduled_alias,'dpl_fixture','sha256:'||repeat('0',64));
 IF x->>'status' IS DISTINCT FROM 'EXACT_TARGET_REVIEWER_ALIAS_CLAIM_UNVERIFIED_NO_REPLAY'
 THEN RAISE EXCEPTION 'WRONG_REVIEW_APPROVAL_OBSERVED';END IF;
 x:=public.reality_record_exact_target_reviewer_alias_v1(w.owner_id,w.shift_id,w.release_sha,
  w.release_ref,w.scheduled_alias,'dpl_fixture',w.approval_receipt_sha256);
 IF NOT coalesce(x @> '{"status":"EXACT_TARGET_REVIEWER_ALIAS_OBSERVED","execution_authorized":false,"installation_authorized":false,"wake_queued":false}'::jsonb,false)
 THEN RAISE EXCEPTION 'EXACT_REVIEW_ALIAS_NOT_OBSERVED';END IF;
 SELECT a.provider_alias_observed_at INTO STRICT observed_at FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.request_id=w.request_id;
 x:=public.reality_record_exact_target_reviewer_alias_v1(w.owner_id,w.shift_id,w.release_sha,
  w.release_ref,w.scheduled_alias,'dpl_fixture',w.approval_receipt_sha256);
 IF NOT coalesce(x @> '{"status":"EXACT_TARGET_REVIEWER_ALIAS_ALREADY_OBSERVED_NO_REPLAY","execution_authorized":false,"installation_authorized":false,"wake_queued":false}'::jsonb,false)
  OR observed_at IS NULL
  OR observed_at IS DISTINCT FROM (SELECT a.provider_alias_observed_at FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=w.request_id)
 THEN RAISE EXCEPTION 'EXACT_REVIEW_OBSERVATION_NOT_IDEMPOTENT';END IF;
 x:=public.reality_record_exact_target_reviewer_alias_v1(w.owner_id,w.shift_id,w.release_sha,
  w.release_ref,w.scheduled_alias,'dpl_wrong',w.approval_receipt_sha256);
 IF x->>'status' IS DISTINCT FROM 'EXACT_TARGET_REVIEWER_ALIAS_CLAIM_UNVERIFIED_NO_REPLAY'
 THEN RAISE EXCEPTION 'WRONG_REVIEW_DEPLOYMENT_OBSERVED';END IF;
END $observe$;
RESET ROLE;
SELECT 'EXACT_ARTIFACT_WAKES_DISTINCT_TARGET_REVIEW_ONCE_WITH_NO_INSTALL_AUTHORITY';
ROLLBACK;
