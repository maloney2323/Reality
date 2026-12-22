BEGIN;
CREATE SCHEMA reality_internal;
DO $roles$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END$roles$;
-- This disposable PostgreSQL container is not provisioned by Supabase.
-- Match the server-only built-in role; never grant this to user-facing roles.
ALTER ROLE service_role BYPASSRLS;
CREATE TABLE reality_internal.riley_unattended_repair_originals_v1(
 original_work_id text PRIMARY KEY,owner_id uuid,shift_id uuid,issue_url text,shift_source_proof_sha256 text,
 phase text,exact_approval_receipt_ref text,original_settlement_receipt_ref text,production_changed boolean);
CREATE TABLE reality_internal.riley_auto_corrective_ci_proofs_v1(
 original_work_id text,owner_id uuid,shift_id uuid,model_response_id text,proposed_sha256 text,
 conclusion text,independent_run_id bigint,independent_run_url text,tested_commit_sha text,checked_at timestamptz);
CREATE TABLE reality_internal.riley_native_model_revisions_v1(
 original_work_id text,owner_id uuid,shift_id uuid,model_response_id text,proposed_source_sha256 text,source_path text);
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,state text,
 signal_next_action text,governed_wake_worker_run_id uuid,release_continuation_claim_id uuid,
 governed_wake_request_id bigint,governed_wake_queued_at timestamptz,source_receipt_sha256 text,
 continuity_head_sha256 text,continuity_revision bigint,observed_at timestamptz,
 governed_wake_requested_at timestamptz,signal_kind text,previous_receipt_sha256 text,event_causality_sha256 text,
 CONSTRAINT final_loop_resume_events_v1_signal_kind_check CHECK(signal_kind IN ('QUALIFIER_PROOF_CHANGED','VERIFIED_INVESTIGATION_REVIEW','VERIFIED_DIAGNOSTIC_TEST_PREPARATION')));
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN event_id SET DEFAULT gen_random_uuid();
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN state SET DEFAULT 'SHADOW_PENDING';
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,condition_kind text,
 continuity_head_sha256 text,continuity_revision bigint,subscribed_receipt_sha256 text,next_qualified_action text,
 unresolved_proof_gates jsonb,proposed_transition text,state text,last_signaled_receipt_sha256 text,updated_at timestamptz,
 PRIMARY KEY(shift_id,original_work_id,condition_kind),
 CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind IN ('QUALIFIER_PROOF_CHANGED','VERIFIED_DIAGNOSTIC_TEST_PREPARATION')));
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,release_claim_id uuid,worker_lease_id uuid,
 running_release_sha text,registered_capabilities text[],recorded_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,
 planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb);
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$SELECT current_setting('fixture.uid')::uuid$$;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS $$SELECT current_setting('fixture.identity')='matched'$$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT current_setting('fixture.guard')::jsonb$$;
CREATE TABLE reality_internal.riley_same_original_recovery_attempts_v2(owner_id uuid,shift_id uuid,original_work_id text,attempt_number integer,phase text,ci_conclusion text,ci_verified_at timestamptz,ci_run_id bigint,ci_commit_sha text,proposed_source_sha256 text,ci_run_url text);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 request_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),owner_id uuid,shift_id uuid,scheduled_alias text,release_sha text,release_ref text,capability_key text,
 previous_release_sha text,previous_release_ref text, independent_ci_run_id bigint,provider_release_proof_sha256 text,independent_isolation_proof_sha256 text,
 proposal_fingerprint text UNIQUE,state text DEFAULT 'PREPARED',prepared_at timestamptz DEFAULT clock_timestamp(),expires_at timestamptz,approved_at timestamptz,
 approval_receipt_sha256 text,claim_id uuid UNIQUE,claimed_at timestamptz,runtime_scope jsonb,provider_alias_observed_at timestamptz,
 provider_alias_observed_deployment_id text,UNIQUE(shift_id,release_sha,capability_key,scheduled_alias));
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT ON ALL TABLES IN SCHEMA reality_internal TO service_role;

-- Exact adapter and qualifier, using the saved Start Job authority reader and
-- the installed qualifier's full evidence joins. Mock only the database
-- continuity identity and current-demand reader (the provider/qualifier output).
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1 ADD COLUMN mode text;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN predispatch_delivery_recovery_receipt jsonb,
 ADD COLUMN governed_wake_nonce uuid, ADD COLUMN parent_continuation_stage text, ADD COLUMN ledger_return_condition_sha256 text;
ALTER TABLE reality_internal.signed_worker_actual_runs_v1 ADD COLUMN worker_stage text;
ALTER TABLE reality_internal.governed_signed_worker_release_wakes_v1 ADD COLUMN operating_lane text;
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(
 incident_id uuid,owner_id uuid,origin_shift_id uuid,investigation_receipt_sha256 text, original_customer_work_id text,
 source_ref text,independent_review_receipt_sha256 text,maintenance_kind text,phase text,
 independent_frozen_test_receipt_sha256 text,exact_install_approval_receipt_sha256 text,repaired_capability_receipt_sha256 text,
 original_job_completed boolean,production_changed boolean,installation_authorized_by_discovery boolean,external_action_authorized_by_discovery boolean);
ALTER TABLE reality_internal.owner_internal_maintenance_jobs_v1 ADD COLUMN recovery_state text DEFAULT 'READY_FOR_BUILD',
 ADD COLUMN frozen_test_build jsonb, ADD COLUMN claimed_shift_id uuid, ADD COLUMN build_attempt_receipts jsonb DEFAULT '[]'::jsonb;
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(
 incident_id uuid,owner_id uuid,shift_id uuid,investigation_receipt_sha256 text,independent_reviewer text,
 evidence_sha256 text,evidence_key text,source_evidence jsonb,phase text,kind text,assigned_function_id text,reviewer_function_id text);
CREATE TABLE reality_internal.shift_continuity_independent_reviews_v1(
 incident_id uuid,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,receipt_sha256 text,
 investigation_receipt_sha256 text,reviewer text,status text,source_head_sha text,frozen_source_head_sha text,
 review_event_id uuid,continuity_head_sha256 text,worker_run_id uuid,completed_at timestamptz,independent_verdict jsonb);
CREATE TABLE reality_internal.fixture_current_demands(owner_id uuid,shift_id uuid,evidence_key text,source_evidence jsonb);
CREATE FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift uuid)
RETURNS SETOF reality_internal.fixture_current_demands LANGUAGE sql STABLE AS $d$
 SELECT * FROM reality_internal.fixture_current_demands WHERE shift_id=p_shift
$d$;
GRANT SELECT ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\ir ../sql/start-job-authority-reference.sql
\ir ../sql/isolate-diagnostic-test-qualification.sql
\ir ../sql/isolate-diagnostic-test-stage.sql
\ir ../sql/isolate-diagnostic-test-delivery.sql
\ir ../sql/signed-release-claim-reference.sql
\ir ../sql/isolate-release.sql
\ir ../sql/isolate-owner-approval-protection.sql
GRANT INSERT,UPDATE ON reality_internal.governed_worker_release_approvals_v1 TO service_role;
GRANT UPDATE ON reality_internal.final_loop_resume_events_v1 TO service_role;
DO $test$
DECLARE o uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid(); maint uuid:=gen_random_uuid();
 worker uuid:=gen_random_uuid(); prev_worker uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid();
 rel uuid:=gen_random_uuid(); root uuid:=gen_random_uuid();
 prep_rel uuid; prep_ev uuid; prep_request uuid; conflict_ev uuid:=gen_random_uuid(); approval jsonb; delivery jsonb; nonce uuid:=gen_random_uuid(); prep_worker uuid:=gen_random_uuid(); prep_lease uuid:=gen_random_uuid();
 prep_sha text:=repeat('d',40); prep_scope jsonb;
 work text:='work:'||repeat('b',32); h text:='sha256:'||repeat('a',64);
 src text:='https://github.com/maloney2323/Reality/issues/901'; sha text:=repeat('c',40);
 verdict jsonb; review text; source_ev jsonb; evhash text; warrant_scope jsonb; entry jsonb; proof jsonb; digest text; actions text[];
 now_at timestamptz:=statement_timestamp(); observed_result jsonb;
BEGIN
 PERFORM set_config('fixture.identity','matched',true);
 actions:=ARRAY['INVESTIGATE','BUILD_PRIVATE_CANDIDATE','STAGE_PRIVATE_CANDIDATE','VERIFY_INDEPENDENTLY','REFINE_PRIVATE_CANDIDATE','RUN_FROZEN_TEST_IN_ISOLATION','RETEST_IN_ISOLATION'];
 verdict:=jsonb_build_object('evidence_kind','QUALIFIER_ARCHITECTURE_DIAGNOSTIC','root_cause_verified',false,'execution_authorized',false,
 'installation_authorized',false,'original_job_completed',false,'production_changed',false,'replay_authorized',false,
 'review_worker_run_id',worker,'investigation_worker_run_id',prev_worker);
 review:='sha256:'||encode(sha256(convert_to(verdict::text,'UTF8')),'hex');
 source_ev:=jsonb_build_object('schema','reality-qualifier-architecture-blocker-v1','source_proof_sha256',h,'continuity_root_id',root,
 'original_work_id',work,'source_ref',src,'source_head_sha',sha,'continuity_head_sha256',h,'continuity_revision',4,'unresolved_proof_gates','[]'::jsonb);
 evhash:='sha256:'||encode(sha256(convert_to(source_ev::text,'UTF8')),'hex');
 entry:=jsonb_build_object('maintenance_id',maint,'origin_shift_id',sh,'source_ref',src,'independent_review_receipt_sha256',review);
 digest:='sha256:'||encode(sha256(convert_to('EXACT_INTERNAL_MAINTENANCE_START_V2|'||o::text||'|'||h||'|'||
 array_to_string(actions,',')||'|'||concat_ws('|',maint::text,sh::text,src,review),'UTF8')),'hex');
 warrant_scope:=jsonb_build_array(entry||jsonb_build_object('internal_start_scope_v1',
 jsonb_build_object('scope_sha256',digest,'actions',to_jsonb(actions),'frozen_test_window_anchor','SCHEDULED_START_OR_AUTHORIZATION',
 'frozen_test_window_starts_at',now_at-interval '30 minutes','private_only',true,'installation_authorized',false,'production_changed',false)));
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(sh,o,h,now_at-interval '30 minutes',NULL,now_at-interval '1 hour',now_at+interval '1 hour');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(sh,o,h,'ACTIVE',warrant_scope,'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS');
 INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1(incident_id,owner_id,origin_shift_id,investigation_receipt_sha256,original_customer_work_id,source_ref,independent_review_receipt_sha256,maintenance_kind,phase,independent_frozen_test_receipt_sha256,exact_install_approval_receipt_sha256,repaired_capability_receipt_sha256,original_job_completed,production_changed,installation_authorized_by_discovery,external_action_authorized_by_discovery) VALUES(maint,o,sh,h,work,src,review,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED','BLOCKED_NEEDS_OWNER_AUTHORITY',NULL,NULL,NULL,false,false,false,false);
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1 VALUES(maint,o,sh,h,'reviewer',evhash,'fixture-current',source_ev,
 'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF','SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED','investigator','independent-reviewer');
 INSERT INTO reality_internal.shift_continuity_independent_reviews_v1 VALUES(maint,o,sh,work,src,review,h,'reviewer','SOURCE_MATCHED_NEEDS_FROZEN_TEST',sha,sha,ev,h,worker,now_at-interval '2 minutes',verdict);
 INSERT INTO reality_internal.final_loop_resume_events_v1 (event_id,owner_id,shift_id,original_work_id,source_ref,state,governed_wake_worker_run_id,release_continuation_claim_id,
 source_receipt_sha256,previous_receipt_sha256,continuity_head_sha256,continuity_revision,signal_kind)
 VALUES(ev,o,sh,work,src,'SHADOW_OBSERVED',worker,rel,h,evhash,h,4,'VERIFIED_INVESTIGATION_REVIEW');
 -- The original fixture constrains to one kind; add this existing review kind.
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(worker,'COMPLETED',now_at-interval '1 minute',now_at-interval '3 minutes','INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(worker,o,sh,rel,gen_random_uuid(),sha,
 ARRAY['INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'],now_at-interval '3 minutes','NORMAL_SIGNED_SHIFT');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(owner_id,shift_id,scheduled_alias,release_sha,release_ref,capability_key,
 proposal_fingerprint,state,expires_at,approved_at,approval_receipt_sha256,claim_id,claimed_at,runtime_scope,provider_alias_observed_at,provider_alias_observed_deployment_id)
 VALUES(o,sh,'fixture.vercel.app',sha,'fixture/review','REQUALIFY_EXISTING_CONTINUITY_SOURCE',h,'CLAIMED_ONCE',now_at+interval '15 minutes',
 now_at-interval '5 minutes',h,rel,now_at-interval '4 minutes',
 jsonb_build_object('target_environment','ISOLATED_PREVIEW','runtime_database_project_ref','txqgqqievsttobujcsli','target_deployment_id','dpl_fixture',
 'diagnostic_only',true,'diagnostic_review_continuation_v1',true,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,
 'diagnostic_incident_id',maint,'diagnostic_evidence_sha256',evhash,'original_work_id',work,'source_ref',src),now_at-interval '4 minutes','dpl_fixture');
 INSERT INTO reality_internal.fixture_current_demands VALUES(o,sh,'fixture-current',source_ev);
 SET LOCAL ROLE service_role;
 observed_result:=reality_internal.read_qualified_diagnostic_test_scope_v1(sh,work,review);
 IF NOT coalesce(observed_result @> jsonb_build_object('status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
  'owner_id',o,'shift_id',sh,'original_work_id',work,'maintenance_id',maint,'review_receipt_sha256',review,'grant_receipt_sha256',digest,
  'authority_basis','OWNER_EXACT_START_JOB_SCOPE','read_only',true,'ci_provider_dispatch_authorized',false,'installation_authorized',false,
  'execution_authorized',false,'replay_authorized',false,'original_job_completed',false),false)
 THEN RAISE EXCEPTION 'ISOLATED_SIGNED_REVIEW_DID_NOT_QUALIFY: %',observed_result;END IF;
 IF reality_internal.read_qualified_diagnostic_test_scope_v1(sh,work,'sha256:'||repeat('9',64)) IS NOT NULL THEN RAISE EXCEPTION 'WRONG_REVIEW_QUALIFIED';END IF;
 PERFORM set_config('fixture.identity','wrong',true);
 IF reality_internal.read_qualified_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'WRONG_DB_QUALIFIED';END IF;
 PERFORM set_config('fixture.identity','matched',true);
 RESET ROLE;
 -- Simulate independently qualified target bytes; exercise real owner
 -- approval and existing one-use signed release claim rather than seed a
 -- consumed approval. Provider readback is still synthetic in this fixture.
 prep_scope:=jsonb_build_object('target_environment','ISOLATED_PREVIEW','runtime_database_project_ref','txqgqqievsttobujcsli','target_deployment_id','dpl_prep',
 'diagnostic_only',true,'diagnostic_test_preparation_v1',true,'runtime_same_shift_verified',true,'independent_qualification_branch_verified',true,
 'independent_gateway_ci_verified',true,'independent_diagnostic_ci_verified',true,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,
 'diagnostic_incident_id',maint,'diagnostic_evidence_sha256',evhash,'original_work_id',work,'source_ref',src,
 'release_sha',prep_sha,'release_ref','fixture/prep','scheduled_alias','prep.vercel.app','owner_id',o,'shift_id',sh,'grant_receipt_sha256',digest,
 'diagnostic_review_receipt_sha256',review,'continuity_root_id',root,'continuity_head_sha256',h,'continuity_revision',4);
 SET LOCAL ROLE service_role;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(owner_id,shift_id,scheduled_alias,release_sha,release_ref,capability_key,
 proposal_fingerprint,expires_at,runtime_scope,independent_isolation_proof_sha256,previous_release_sha,previous_release_ref,independent_ci_run_id)
 VALUES(o,sh,'prep.vercel.app',prep_sha,'fixture/prep','REQUALIFY_EXISTING_CONTINUITY_SOURCE','sha256:'||repeat('e',64),now_at+interval '15 minutes',
 prep_scope,h,sha,'fixture/review',42) RETURNING request_id INTO prep_request;
 IF public.reality_record_review_release_alias_observation_v1(o,sh,prep_sha,'fixture/prep','prep.vercel.app','dpl_prep') IS NOT NULL THEN RAISE EXCEPTION 'UNAPPROVED_DELIVERY';END IF;
 SET LOCAL ROLE authenticated;
 PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('fixture.uid',o::text,true);
 approval:=public.reality_owner_approve_governed_signed_worker_release_v1(prep_request,'sha256:'||repeat('e',64));
 IF approval->>'status' IS DISTINCT FROM 'EXACT_PREVIEW_RELEASE_OWNER_APPROVED' THEN RAISE EXCEPTION 'OWNER_APPROVAL_FAILED: %',approval;END IF;
 SET LOCAL ROLE service_role;
 approval:=public.reality_claim_governed_signed_worker_release_v1(o,sh,prep_sha,'fixture/prep','REQUALIFY_EXISTING_CONTINUITY_SOURCE','prep.vercel.app',sha,'fixture/review',42);
 IF approval->>'status' IS DISTINCT FROM 'EXACT_SIGNED_CAPABILITY_DELIVERY_CLAIMED' THEN RAISE EXCEPTION 'RELEASE_CLAIM_FAILED: %',approval;END IF;
 prep_rel:=(approval->>'claim_id')::uuid;
 IF public.reality_record_review_release_alias_observation_v1(o,sh,prep_sha,'fixture/prep','prep.vercel.app','dpl_wrong') IS NOT NULL THEN RAISE EXCEPTION 'WRONG_DEPLOYMENT_STAGED';END IF;
 BEGIN
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_at=clock_timestamp(),provider_alias_observed_deployment_id='dpl_prep' WHERE claim_id=prep_rel;
  RAISE EXCEPTION 'DIRECT_OBSERVATION_ALLOWED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'ISOLATED_TEST_DELIVERY_ATOMIC_RPC_REQUIRED' THEN RAISE;END IF;
 END;
 RESET ROLE;
 -- A grant digest that differs from the existing exact Start Job warrant
 -- must fail atomically, even if the signed release otherwise matches.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=prep_scope||jsonb_build_object('grant_receipt_sha256',h) WHERE claim_id=prep_rel;
 SET LOCAL ROLE service_role;
 BEGIN
  PERFORM public.reality_record_review_release_alias_observation_v1(o,sh,prep_sha,'fixture/prep','prep.vercel.app','dpl_prep');
  RAISE EXCEPTION 'WRONG_GRANT_STAGED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'ISOLATE_DIAGNOSTIC_TEST_DELIVERY_NOT_STAGED' THEN RAISE;END IF;
 END;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=prep_rel AND provider_alias_observed_at IS NOT NULL) THEN RAISE EXCEPTION 'WRONG_GRANT_OBSERVATION_NOT_ROLLED_BACK';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=prep_scope WHERE claim_id=prep_rel;
 IF reality_internal.stage_diagnostic_test_preparation_v1(rel) IS NOT NULL THEN RAISE EXCEPTION 'REVIEW_RELEASE_REUSED_FOR_TEST';END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,shift_id,owner_id,original_work_id,source_ref,state,signal_kind)
 VALUES(conflict_ev,sh,o,work,src,'SHADOW_PENDING','QUALIFIER_PROOF_CHANGED');
 SET LOCAL ROLE service_role;
 BEGIN
  PERFORM public.reality_record_review_release_alias_observation_v1(o,sh,prep_sha,'fixture/prep','prep.vercel.app','dpl_prep');
  RAISE EXCEPTION 'DELIVERY_CONFLICT_NOT_DETECTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'ISOLATE_DIAGNOSTIC_TEST_DELIVERY_NOT_STAGED' THEN RAISE;END IF;
 END;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=prep_rel AND provider_alias_observed_at IS NOT NULL) THEN RAISE EXCEPTION 'OBSERVATION_NOT_ROLLED_BACK';END IF;
 RESET ROLE;
 DELETE FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=conflict_ev;
 SET LOCAL ROLE service_role;
 delivery:=public.reality_record_review_release_alias_observation_v1(o,sh,prep_sha,'fixture/prep','prep.vercel.app','dpl_prep');
 prep_ev:=(delivery->>'event_id')::uuid;
 IF delivery->>'status' IS DISTINCT FROM 'ISOLATED_DIAGNOSTIC_TEST_DELIVERY_RECORDED'
 OR prep_ev IS NULL OR delivery IS DISTINCT FROM public.reality_record_review_release_alias_observation_v1(o,sh,prep_sha,'fixture/prep','prep.vercel.app','dpl_prep')
 OR (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 WHERE signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND original_work_id=work)<>1
 THEN RAISE EXCEPTION 'EXACT_TEST_PREPARATION_NOT_STAGED_ONCE: %',delivery;END IF;
 RAISE NOTICE 'PASS actual owner approval and signed release claim; atomic observed delivery rolls back on staging conflict and recovers same event after lost reply';
 RESET ROLE;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_request_id=1,governed_wake_queued_at=clock_timestamp(),governed_wake_nonce=nonce WHERE event_id=prep_ev;
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(prep_lease,'preview-governed-employee-shift-worker',NULL,now_at+interval '10 minutes',now_at-interval '5 seconds');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(prep_worker,'STARTED',NULL,clock_timestamp(),'FIXTURE_SIGNED_PREPARATION');
 SET LOCAL ROLE service_role;
 IF reality_internal.claim_diagnostic_test_preparation_event_v1(o,sh,prep_ev,gen_random_uuid(),prep_sha,prep_worker,prep_lease,h) IS NOT NULL THEN RAISE EXCEPTION 'WRONG_NONCE_CLAIMED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 SET LOCAL ROLE service_role;
 IF reality_internal.claim_diagnostic_test_preparation_event_v1(o,sh,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h) IS NOT NULL THEN RAISE EXCEPTION 'REVOKED_PREPARATION_CLAIMED';END IF;
 RESET ROLE;
 IF (SELECT governed_wake_worker_run_id FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=prep_ev) IS NOT NULL THEN RAISE EXCEPTION 'REVOKED_EVENT_CONSUMED';END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE claim_id=prep_lease;
 SET LOCAL ROLE service_role;
 IF reality_internal.claim_diagnostic_test_preparation_event_v1(o,sh,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h) IS NOT NULL THEN RAISE EXCEPTION 'EXPIRED_PREPARATION_LEASE_CLAIMED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET lease_expires_at=now_at+interval '10 minutes' WHERE claim_id=prep_lease;
 SET LOCAL ROLE service_role;
 proof:=reality_internal.claim_diagnostic_test_preparation_event_v1(o,sh,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h);
 IF proof IS DISTINCT FROM observed_result OR reality_internal.claim_diagnostic_test_preparation_event_v1(o,sh,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h) IS NOT NULL
 THEN RAISE EXCEPTION 'PREPARATION_CLAIM_OR_DUPLICATE_FAILED: %',proof;END IF;
 RAISE NOTICE 'PASS signed diagnostic test successor staged once and claimed once; review release reuse, wrong grant, nonce, revocation and expired lease denied';
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 SET LOCAL ROLE service_role;
 IF reality_internal.read_qualified_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'REVOKED_QUALIFIED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE',source_scope=jsonb_build_array(entry);
 SET LOCAL ROLE service_role;
 IF reality_internal.read_qualified_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'HISTORICAL_EVIDENCE_USED_AS_PERMISSION';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope=warrant_scope;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||'{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw"}';
 SET LOCAL ROLE service_role;
 IF reality_internal.read_qualified_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'BENCHMARK_RELEASE_REUSED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||'{"target_environment":"ISOLATED_PREVIEW","runtime_database_project_ref":"txqgqqievsttobujcsli"}';
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET independent_verdict=independent_verdict||'{"root_cause_verified":true}';
 SET LOCAL ROLE service_role;
 IF reality_internal.read_qualified_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'TAMPERED_REVIEW_QUALIFIED';END IF;
 RESET ROLE;
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET independent_verdict=verdict;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=now_at-interval '1 second';
 SET LOCAL ROLE service_role;
 IF reality_internal.read_qualified_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'EXPIRED_SHIFT_QUALIFIED';END IF;
 RAISE NOTICE 'PASS isolate signed review -> exact frozen-test preparation scope; deny foreign review, wrong DB, revoked or missing consent, Benchmark binding, tampered verdict and expired shift; no CI or install authority';
END $test$;
RESET ROLE;
ROLLBACK;
