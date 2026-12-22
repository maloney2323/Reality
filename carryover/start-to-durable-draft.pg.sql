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
 CONSTRAINT final_loop_resume_events_v1_signal_kind_check CHECK(signal_kind IN ('QUALIFIER_PROOF_CHANGED','VERIFIED_INVESTIGATION_REVIEW')));
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN event_id SET DEFAULT gen_random_uuid();
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN state SET DEFAULT 'SHADOW_PENDING';
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,condition_kind text,
 continuity_head_sha256 text,continuity_revision bigint,subscribed_receipt_sha256 text,next_qualified_action text,
 unresolved_proof_gates jsonb,proposed_transition text,state text,last_signaled_receipt_sha256 text,updated_at timestamptz,
 PRIMARY KEY(shift_id,original_work_id,condition_kind),
 CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind IN ('QUALIFIER_PROOF_CHANGED')));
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
\ir ../sql/isolate-evidence.sql
\ir ../migration/hosted-release-claim.sql
\ir ../sql/isolate-release.sql
\ir ../sql/isolate-owner-approval-protection.sql
GRANT INSERT,UPDATE ON reality_internal.governed_worker_release_approvals_v1 TO service_role;
GRANT UPDATE ON reality_internal.final_loop_resume_events_v1 TO service_role;

ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN created_at timestamptz DEFAULT clock_timestamp();
ALTER TABLE reality_internal.governed_signed_worker_release_wakes_v1 ADD COLUMN running_release_ref text,
  ADD COLUMN release_receipt_sha256 text;
GRANT INSERT ON reality_internal.governed_signed_worker_release_wakes_v1 TO service_role;
CREATE SCHEMA vault;
CREATE TABLE vault.decrypted_secrets(name text PRIMARY KEY,decrypted_secret text);
INSERT INTO vault.decrypted_secrets VALUES
 ('reality_final_loop_isolated_worker_url_v1','https://prep-isolate.vercel.app/api/reality/governed-employee-shift-worker'),
 ('reality_final_loop_isolated_worker_token_v1',repeat('f',64)),('reality_final_loop_isolated_worker_bypass_v1','fixture-only-key');
CREATE SCHEMA net;
CREATE TABLE net.fixture_transport(id bigint GENERATED ALWAYS AS IDENTITY, url text, headers jsonb, body jsonb);
CREATE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer)
 RETURNS bigint LANGUAGE sql AS $capture$
 INSERT INTO net.fixture_transport(url,headers,body) SELECT $1,$3,$2 WHERE current_setting('fixture.drop_enqueue',true) IS DISTINCT FROM 'yes' RETURNING id
 $capture$;
ALTER TABLE reality_internal.owner_internal_maintenance_jobs_v1
 ADD COLUMN independent_failure_baseline_receipt_sha256 text,
 ADD COLUMN build_reentry_not_before timestamptz, ADD COLUMN created_at timestamptz DEFAULT clock_timestamp();
CREATE TABLE reality_internal.governed_employee_shift_worker_pulses_v1(
 owner_id uuid,shift_id uuid,last_worker_status text,last_worker_seen_at timestamptz);
GRANT SELECT ON reality_internal.governed_employee_shift_worker_pulses_v1 TO service_role;
GRANT UPDATE ON reality_internal.owner_internal_maintenance_jobs_v1 TO service_role;
\ir ../migration/hosted-builder-baseline.sql

-- Hosted insert and lease release triggers catch transport failures.
\ir ../test/isolate-hosted-wake-reference.sql
ALTER TABLE reality_internal.governed_preview_shift_worker_leases_v1 ADD COLUMN next_wake_at timestamptz, ADD UNIQUE(worker_key);
ALTER TABLE reality_internal.governed_employee_shifts_v1 ADD COLUMN status text DEFAULT 'RUNNING';
ALTER TABLE reality_internal.signed_worker_actual_runs_v1 ALTER COLUMN started_at SET DEFAULT clock_timestamp(), ADD UNIQUE(run_id);
ALTER TABLE reality_internal.governed_employee_shift_worker_pulses_v1 ADD UNIQUE(shift_id), ADD COLUMN first_worker_seen_at timestamptz, ADD COLUMN last_worker_completed_at timestamptz, ADD COLUMN wake_count int, ADD COLUMN last_worker_safe_result text;
GRANT INSERT,UPDATE ON reality_internal.governed_preview_shift_worker_leases_v1,reality_internal.signed_worker_actual_runs_v1,reality_internal.governed_employee_shift_worker_pulses_v1 TO service_role;
GRANT UPDATE ON reality_internal.governed_employee_shifts_v1 TO service_role;
\ir ../test/isolate-worker-runtime-reference.sql
ALTER TABLE reality_internal.owner_internal_maintenance_jobs_v1
 ADD UNIQUE(incident_id), ADD COLUMN assignee text, ADD COLUMN independent_reviewer text,
 ADD COLUMN independent_review_status text NOT NULL,
 ALTER COLUMN original_job_completed SET DEFAULT false, ALTER COLUMN production_changed SET DEFAULT false,
 ALTER COLUMN installation_authorized_by_discovery SET DEFAULT false, ALTER COLUMN external_action_authorized_by_discovery SET DEFAULT false,
 ADD CONSTRAINT owner_internal_maintenance_jobs_v1_maintenance_kind_check CHECK(maintenance_kind IN ('EMPLOYEE_QUALIFICATION_HANDOFF_STALLED','QUALIFIED_EVIDENCE_JOB_BLOCKED')),
 ADD CONSTRAINT owner_internal_maintenance_jobs_independent_review_status_check CHECK(independent_review_status IN ('NO_ORIGINAL_ADMISSION_CONFIRMED','SOURCE_CHANGED_NEEDS_FROZEN_TEST'));
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 ADD COLUMN assigned_employee text DEFAULT 'investigator',
 ADD COLUMN repair_executed boolean DEFAULT false, ADD COLUMN installation_authorized boolean DEFAULT false, ADD COLUMN production_changed boolean DEFAULT false;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1 ADD COLUMN original_job_completed boolean DEFAULT false,
 ADD COLUMN installation_authorized boolean DEFAULT false, ADD COLUMN production_changed boolean DEFAULT false;
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(owner_id uuid,source_ref text,intake_family text,
 reconciliation_snapshot jsonb,reconciliation_receipt_sha256 text);
SET LOCAL fixture.identity='matched';
\ir ../migration/isolate-passive.sql
DO $passive_assert$ BEGIN
 IF current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true)='true'
 OR NOT has_function_privilege('service_role','public.reality_receive_isolate_diagnostic_test_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text)','execute')
 OR has_function_privilege('authenticated','public.reality_receive_isolate_diagnostic_test_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text)','execute')
 OR has_function_privilege('anon','public.reality_produce_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb)','execute')
 OR EXISTS(SELECT FROM net.fixture_transport) THEN
  RAISE EXCEPTION 'INSTALL_NOT_PASSIVE_OR_SERVICE_SCOPE_CHANGED';
 END IF;
 RAISE NOTICE 'PASS migration passive and signed endpoints restricted';
END $passive_assert$;

ALTER TABLE reality_internal.governed_employee_shifts_v1
 ALTER COLUMN shift_id SET DEFAULT gen_random_uuid(), ALTER COLUMN authorized_at SET DEFAULT statement_timestamp(),
 ALTER COLUMN status SET DEFAULT 'QUEUED', ADD COLUMN source_observed_at timestamptz,
 ADD UNIQUE (owner_id,plan_fingerprint,planned_start_at);
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1
 ALTER COLUMN state SET DEFAULT 'ACTIVE';
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(shift_id uuid,step_index int,stage text,
 source_ref text,source_title text,duration_minutes int,offset_start_minutes int,offset_end_minutes int, source_status text, state text DEFAULT 'QUEUED', proof_sha256 text, proof jsonb);
CREATE TABLE reality_internal.riley_commit_reference_triage_originals_v1(shift_id uuid,owner_id uuid,source_ref text,
 source_proof_sha256 text,original_work_id text,phase text,production_changed boolean,final_receipt_id uuid,execution_origin text,provider_comment_id bigint);

CREATE TABLE reality_internal.riley_pr_review_originals_v1(
 shift_id uuid,owner_id uuid,original_work_id text,source_ref text,source_proof_sha256 text,phase text,
 attempts int,model_response_id text,review_body text,provider_comment_id bigint,settlement_receipt_id uuid);
GRANT SELECT,INSERT ON reality_internal.governed_employee_shifts_v1,reality_internal.governed_employee_shift_steps_v1,
 reality_internal.governed_employee_completion_warrants_v1 TO service_role;
GRANT SELECT ON reality_internal.riley_pr_review_originals_v1,reality_internal.riley_commit_reference_triage_originals_v1,
 reality_internal.owner_continuity_qualification_routes_v1 TO service_role;
GRANT UPDATE ON reality_internal.governed_employee_completion_warrants_v1 TO service_role;
\ir ../carryover/canonical-shift-authorizer.sql
\ir ../carryover/hosted-active-graph.sql
\ir ../carryover/continuation-passive.sql
DO $test$
DECLARE o uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid(); run_shift uuid; steps jsonb; maint uuid:=gen_random_uuid();
 worker uuid:=gen_random_uuid(); prev_worker uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid();
 rel uuid:=gen_random_uuid(); root uuid:=gen_random_uuid();
 prep_rel uuid; prep_ev uuid; prep_request uuid; conflict_ev uuid:=gen_random_uuid(); approval jsonb; delivery jsonb; nonce uuid:=gen_random_uuid(); prep_worker uuid:=gen_random_uuid(); prep_lease uuid:=gen_random_uuid();
 prep_sha text:=repeat('d',40); prep_scope jsonb;
 work text:='work:'||repeat('b',32); h text:='sha256:'||repeat('a',64);
 src text:='https://github.com/maloney2323/Reality/pull/901'; sha text:=repeat('c',40);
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
 'original_work_id',work,'source_ref',src,'source_head_sha',sha,'continuity_head_sha256',h,'continuity_revision',4,'unresolved_proof_gates','["INDEPENDENT_FROZEN_CI_RECEIPT_MISSING"]'::jsonb);
 evhash:='sha256:'||encode(sha256(convert_to(source_ev::text,'UTF8')),'hex');
 entry:=jsonb_build_object('maintenance_id',maint,'origin_shift_id',sh,'source_ref',src,'independent_review_receipt_sha256',review);
 digest:='sha256:'||encode(sha256(convert_to('EXACT_INTERNAL_MAINTENANCE_START_V2|'||o::text||'|'||h||'|'||
 array_to_string(actions,',')||'|'||concat_ws('|',maint::text,sh::text,src,review),'UTF8')),'hex');

 INSERT INTO reality_internal.governed_employee_shifts_v1(shift_id,owner_id,plan_fingerprint,authorized_at,closed_at,planned_start_at,planned_end_at,status)
 VALUES(sh,o,h,now_at-interval '30 minutes',NULL,now_at-interval '1 hour',now_at+interval '1 hour','RUNNING');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1 VALUES(maint,o,sh,h,'reviewer',evhash,'fixture-current',source_ev,
 'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF','SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED','investigator','independent-reviewer');
 INSERT INTO reality_internal.shift_continuity_independent_reviews_v1 VALUES(maint,o,sh,work,src,review,h,'reviewer','SOURCE_MATCHED_NEEDS_FROZEN_TEST',sha,sha,ev,h,worker,now_at-interval '2 minutes',verdict);
 INSERT INTO reality_internal.final_loop_resume_events_v1 (event_id,owner_id,shift_id,original_work_id,source_ref,state,governed_wake_worker_run_id,release_continuation_claim_id,
 source_receipt_sha256,previous_receipt_sha256,continuity_head_sha256,continuity_revision,signal_kind)
 VALUES(ev,o,sh,work,src,'SHADOW_OBSERVED',worker,rel,h,evhash,h,4,'VERIFIED_INVESTIGATION_REVIEW');
 -- The original fixture constrains to one kind; add this existing review kind.
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(worker,'STARTED',NULL,now_at-interval '3 minutes','INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(worker,o,sh,rel,conflict_ev,sha,
 ARRAY['INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'],now_at-interval '3 minutes','NORMAL_SIGNED_SHIFT');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(owner_id,shift_id,scheduled_alias,release_sha,release_ref,capability_key,
 proposal_fingerprint,state,expires_at,approved_at,approval_receipt_sha256,claim_id,claimed_at,runtime_scope,provider_alias_observed_at,provider_alias_observed_deployment_id)
 VALUES(o,sh,'fixture.vercel.app',sha,'fixture/review','REQUALIFY_EXISTING_CONTINUITY_SOURCE',h,'CLAIMED_ONCE',now_at+interval '15 minutes',
 now_at-interval '5 minutes',h,rel,now_at-interval '4 minutes',
 jsonb_build_object('target_environment','ISOLATED_PREVIEW','runtime_database_project_ref','txqgqqievsttobujcsli','target_deployment_id','dpl_fixture',
 'diagnostic_only',true,'diagnostic_review_continuation_v1',true,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,
 'diagnostic_incident_id',maint,'diagnostic_evidence_sha256',evhash,'original_work_id',work,'source_ref',src),now_at-interval '4 minutes','dpl_fixture');
 INSERT INTO reality_internal.fixture_current_demands VALUES(o,sh,'fixture-current',source_ev);

 INSERT INTO reality_internal.riley_pr_review_originals_v1 VALUES(sh,o,work,src,h,'BLOCKED',0,NULL,NULL,NULL,NULL);
 proof:=jsonb_build_object('shift_id',sh,'original_candidate_work_id',work,'source_head_sha',sha,
 'independently_reviewed_diagnostic_input',jsonb_build_object('review_receipt_sha256',review,'investigation_receipt_sha256',h));
 INSERT INTO reality_internal.owner_continuity_qualification_routes_v1 VALUES(o,src,'SIGNED_SHIFT_SOURCE',proof,
   'sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex'));
 SET LOCAL ROLE service_role;
 PERFORM public.reality_record_signed_worker_actual_run_v1(worker,'COMPLETED','INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION');
 RESET ROLE;
 IF NOT EXISTS(SELECT FROM reality_internal.owner_internal_maintenance_jobs_v1 WHERE incident_id=maint) THEN RAISE EXCEPTION 'MAINTENANCE_NOT_CREATED_FROM_REVIEW';END IF;
 UPDATE reality_internal.governed_employee_shifts_v1 SET closed_at=clock_timestamp(),status='ENDED_WITH_VERIFIED_JOB' WHERE shift_id=sh;
 -- Simulated independent provider deployment proof only; no corrective release or owner warrant.
 prep_scope:=jsonb_build_object('preview_only',true,'independent_ci_verified',true,
 'independent_gateway_ci_verified',true,'independent_diagnostic_ci_verified',true,'production_changed',false,
 'release_sha',prep_sha,'release_ref','fixture/prep','scheduled_alias','prep-isolate.vercel.app',
 'deployment_id','dpl_fixtureprep','independent_ci_run_id',42,'provider_proof_sha256',h,'isolation_proof_sha256',h);
 PERFORM set_config('reality.runtime.isolated_diagnostic_test_qualification',prep_scope::text,true);
 PERFORM set_config('reality.runtime.isolated_diagnostic_test_delivery_enabled','true',true);
 PERFORM set_config('reality.runtime.isolated_checkpoint_wake_enabled','true',true);
 PERFORM set_config('reality.runtime.isolated_checkpoint_release_sha',prep_sha,true);
 PERFORM set_config('reality.runtime.isolated_diagnostic_test_deployment_id','dpl_fixtureprep',true);
 SELECT jsonb_agg(jsonb_build_object('id',ids[n],'stage',stages[n],'sequence',n,'offset_start_minutes',(n-1)*60,
  'offset_end_minutes',n*60,'planning_minutes',60,'elapsed_minutes_not_human_labor',true)
  || CASE WHEN n=2 THEN jsonb_build_object('candidate',
     jsonb_build_object('finding_type','INTERNAL_MAINTENANCE','source_url',src))
    WHEN n IN (6,7) THEN '{"required_gate":"EXACT_SCOPE"}'::jsonb ELSE '{}'::jsonb END ORDER BY n)
 INTO steps
 FROM (SELECT ARRAY['preflight','issue_validation','failure_reproduction','change_review','additional_triage',
 'governed_execution','independent_acceptance','shift_close'] AS ids,
 ARRAY['SOURCE_RECONCILIATION','VERIFY_OPEN_ISSUE','VERIFY_PROVIDER_EVIDENCE','REVIEW_INDEPENDENT_EVIDENCE',
 'QUALIFY_NEXT_WORK','CONDITIONAL_EXECUTION_WINDOW','CONDITIONAL_VERIFICATION_WINDOW','EVIDENCE_AND_VALUE_REPORT'] AS stages) p
 CROSS JOIN generate_series(1,8) n;
 SET LOCAL ROLE service_role;
 BEGIN
  PERFORM public.reality_authorize_employee_maintenance_continuation_v1(o,h,now_at,now_at,steps,'sha256:'||repeat('9',64));
  RAISE EXCEPTION 'MISMATCHED_APPROVAL_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'EXACT_INTERNAL_START_JOB_CONSENT_SCOPE_CHANGED' THEN RAISE; END IF;END;
 RESET ROLE;
 IF EXISTS(SELECT FROM reality_internal.governed_employee_completion_warrants_v1)
 OR EXISTS(SELECT FROM net.fixture_transport) THEN RAISE EXCEPTION 'BAD_START_NOT_ROLLED_BACK'; END IF;
 SET LOCAL ROLE service_role;
 approval:=public.reality_authorize_employee_maintenance_continuation_v1(o,h,now_at,now_at,steps,digest);
 RESET ROLE;
 run_shift:=(approval->>'shift_id')::uuid;
 IF run_shift IS NULL OR run_shift=sh OR approval->>'internal_scope_sha256' IS DISTINCT FROM digest THEN RAISE EXCEPTION 'ACTUAL_START_NOT_BOUND: %',approval;END IF;
 SELECT event_id,release_continuation_claim_id,governed_wake_nonce INTO STRICT prep_ev,prep_rel,nonce
 FROM reality_internal.final_loop_resume_events_v1 WHERE signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
 AND shift_id=run_shift AND original_work_id=work AND source_receipt_sha256=review AND previous_receipt_sha256=h;
 IF (SELECT count(*) FROM net.fixture_transport)<>1 OR nonce IS NULL
 OR NOT EXISTS(SELECT FROM reality_internal.shift_continuity_independent_reviews_v1
  WHERE worker_run_id=worker AND shift_id=sh AND receipt_sha256=review AND independent_verdict=verdict)
 OR NOT EXISTS(SELECT FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=ev
  AND shift_id=sh AND owner_id=o AND original_work_id=work AND source_receipt_sha256=h
  AND previous_receipt_sha256=evhash AND governed_wake_worker_run_id=worker AND state='SHADOW_OBSERVED')
 OR NOT EXISTS(SELECT FROM reality_internal.governed_employee_shifts_v1 WHERE shift_id=sh AND closed_at IS NOT NULL)
 THEN RAISE EXCEPTION 'AUTOMATIC_RELEASE_NOT_EXACT_OR_REVIEW_CHANGED';END IF;
 RAISE NOTICE 'PASS actual Start Job -> once-only automatic release and notifier; original review unchanged';
 SET LOCAL ROLE service_role;
 IF public.reality_receive_isolate_diagnostic_test_v1(o,sh,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 OR public.reality_receive_isolate_diagnostic_test_v1(o,run_shift,prep_ev,gen_random_uuid(),prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 OR public.reality_receive_isolate_diagnostic_test_v1(gen_random_uuid(),run_shift,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 OR public.reality_receive_isolate_diagnostic_test_v1(o,run_shift,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_wrong_target') IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_ORIGIN_NONCE_OR_OWNER_ACCEPTED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED' WHERE shift_id=run_shift;
 SET LOCAL ROLE service_role;
 IF public.reality_receive_isolate_diagnostic_test_v1(o,run_shift,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_CLAIMED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE' WHERE shift_id=run_shift;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=now_at-interval '1 second' WHERE shift_id=run_shift;
 SET LOCAL ROLE service_role;
 IF public.reality_receive_isolate_diagnostic_test_v1(o,run_shift,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 THEN RAISE EXCEPTION 'EXPIRED_CLAIMED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at='infinity' WHERE shift_id=run_shift;
 UPDATE reality_internal.final_loop_resume_events_v1 SET original_work_id='work:'||repeat('1',32) WHERE event_id=prep_ev;
 SET LOCAL ROLE service_role;
 IF public.reality_receive_isolate_diagnostic_test_v1(o,run_shift,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 THEN RAISE EXCEPTION 'SWAPPED_ORIGINAL_CLAIMED';END IF;
 RESET ROLE;
 UPDATE reality_internal.final_loop_resume_events_v1 SET original_work_id=work WHERE event_id=prep_ev;
 SET LOCAL ROLE service_role;
 proof:=public.reality_receive_isolate_diagnostic_test_v1(o,run_shift,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep');
 IF proof->>'status' IS DISTINCT FROM 'ISOLATED_DIAGNOSTIC_TEST_WORKER_CLAIMED'
 OR proof->'scope'->>'origin_shift_id' IS DISTINCT FROM sh::text
 OR proof->'scope'->>'shift_id' IS DISTINCT FROM run_shift::text
 OR proof->'scope'->>'original_work_id' IS DISTINCT FROM work
 OR proof->'scope'->>'review_receipt_sha256' IS DISTINCT FROM review
 OR public.reality_receive_isolate_diagnostic_test_v1(o,run_shift,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 THEN RAISE EXCEPTION 'WORKER_CARRYOVER_OR_DUPLICATE_FAILED: %',proof;END IF;
 RAISE NOTICE 'PASS exact worker pickup; wrong job, origin, owner, nonce, revoked or expired authority and duplicate denied';
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shift_worker_pulses_v1 WHERE shift_id=run_shift AND last_worker_status='WAKE_RECEIVED') THEN RAISE EXCEPTION 'NATIVE_PULSE_MISSING';END IF;
 RAISE NOTICE 'PASS exact lease handoff across cooldown, foreign lease denied, native worker run and pulse';
 SET LOCAL ROLE service_role;
 DECLARE leased jsonb; saved jsonb; attempt uuid; sample jsonb;
 BEGIN
  leased:=public.reality_claim_signed_maintenance_frozen_test_draft_v1(run_shift,prep_worker,prep_sha);
  IF leased->>'status' IS DISTINCT FROM 'SIGNED_FROZEN_TEST_DRAFT_LEASED' OR leased->>'maintenance_id' IS DISTINCT FROM maint::text
  THEN RAISE EXCEPTION 'PRODUCED_RELEASE_DID_NOT_REACH_DRAFT_BUILDER: %',leased;END IF;
  attempt:=(leased->>'request_id')::uuid;
  IF public.reality_read_signed_maintenance_frozen_test_draft_scope_v1(maint,attempt,prep_sha)->>'status' IS DISTINCT FROM 'SIGNED_MAINTENANCE_CANDIDATE_SOURCE_BROKER_SCOPE_VERIFIED' THEN RAISE EXCEPTION 'BROKER_SCOPE_MISSING';END IF;
  sample:=jsonb_build_object('state','DRAFT','model_response_id','resp_local_fixture','target_path','src/fixture.js',
   'target_blob_sha',repeat('e',40),'test_source',
   'import assert from "node:assert/strict"; import test from "node:test"; test("fixture output", () => assert.equal(1, 1));',
   'expected_failure','Fixture body only. No external model or CI.');

  RESET ROLE;
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED' WHERE shift_id=run_shift;
  SET LOCAL ROLE service_role;
  IF public.reality_record_signed_maintenance_frozen_test_draft_v1(maint,attempt,prep_sha,sample)->>'status'
    IS DISTINCT FROM 'FROZEN_TEST_DRAFT_SCOPE_CHANGED_NO_WRITE'
    OR EXISTS(SELECT FROM reality_internal.owner_internal_maintenance_jobs_v1
      WHERE incident_id=maint AND pg_catalog.jsonb_array_length(build_attempt_receipts)<>0)
  THEN RAISE EXCEPTION 'AUTHORIZED_CLAIM_OUTLIVED_REVOCATION_AT_SAVE'; END IF;
  RESET ROLE;
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE' WHERE shift_id=run_shift;
  SET LOCAL ROLE service_role;
  saved:=public.reality_record_signed_maintenance_frozen_test_draft_v1(maint,attempt,prep_sha,sample);
  IF saved->>'status' IS DISTINCT FROM 'SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED' OR saved->>'draft_state' IS DISTINCT FROM 'DRAFT'
   OR saved->>'independent_ci_verified' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1
      WHERE event_id=prep_ev AND state='SHADOW_OBSERVED' AND governed_wake_worker_run_id=prep_worker)
   OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1
      WHERE incident_id=maint AND recovery_state='CANDIDATE_READY' AND jsonb_array_length(build_attempt_receipts)=1
       AND frozen_test_build->>'receipt_sha256'=saved->>'receipt_sha256')
   OR public.reality_claim_signed_maintenance_frozen_test_draft_v1(run_shift,prep_worker,prep_sha)->>'status'
     IS DISTINCT FROM 'NO_NEW_SIGNED_FROZEN_TEST_DRAFT_READY'
  THEN RAISE EXCEPTION 'GENERATED_DRAFT_NOT_DURABLE_OR_REPLAYED: %',saved;END IF;
  IF public.reality_record_employee_shift_worker_pulse_v1(run_shift,'WAKE_COMPLETED','DIAGNOSTIC_TEST_PREPARATION_RECORDED_ORIGINAL_OPEN')->>'worker_status' IS DISTINCT FROM 'WAKE_COMPLETED'
   OR public.reality_record_signed_worker_actual_run_v1(prep_worker,'COMPLETED','DIAGNOSTIC_TEST_RESPONSE_PUBLICATION')->>'status' IS DISTINCT FROM 'SIGNED_WORKER_RUN_COMPLETED'
   OR public.reality_release_governed_shift_worker_run_v1(prep_lease)->>'status' IS DISTINCT FROM 'WAKE_RELEASED' THEN RAISE EXCEPTION 'NATIVE_CLOSEOUT_FAILED';END IF;
  RAISE NOTICE 'PASS same-original frozen-test draft durably recorded once by the existing builder and journal';
 END;

END $test$;
RESET ROLE;
ROLLBACK;
DO $$BEGIN
 IF pg_catalog.to_regclass('reality_internal.governed_worker_release_approvals_v1') IS NOT NULL
  OR pg_catalog.to_regclass('net.fixture_transport') IS NOT NULL THEN RAISE EXCEPTION 'REHEARSAL_DATABASE_NOT_CLEAN';END IF;
 RAISE NOTICE 'PASS disposable database rollback clean';
END$$;
