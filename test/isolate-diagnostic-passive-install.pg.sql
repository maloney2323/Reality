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
\ir isolate-hosted-wake-reference.sql
ALTER TABLE reality_internal.governed_preview_shift_worker_leases_v1 ADD COLUMN next_wake_at timestamptz, ADD UNIQUE(worker_key);
ALTER TABLE reality_internal.governed_employee_shifts_v1 ADD COLUMN status text DEFAULT 'RUNNING';
ALTER TABLE reality_internal.signed_worker_actual_runs_v1 ALTER COLUMN started_at SET DEFAULT clock_timestamp(), ADD UNIQUE(run_id);
ALTER TABLE reality_internal.governed_employee_shift_worker_pulses_v1 ADD UNIQUE(shift_id), ADD COLUMN first_worker_seen_at timestamptz, ADD COLUMN last_worker_completed_at timestamptz, ADD COLUMN wake_count int, ADD COLUMN last_worker_safe_result text;
GRANT INSERT,UPDATE ON reality_internal.governed_preview_shift_worker_leases_v1,reality_internal.signed_worker_actual_runs_v1,reality_internal.governed_employee_shift_worker_pulses_v1 TO service_role;
GRANT UPDATE ON reality_internal.governed_employee_shifts_v1 TO service_role;
\ir isolate-worker-runtime-reference.sql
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
DO $test$
DECLARE o uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid(); maint uuid:=gen_random_uuid();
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
 warrant_scope:=jsonb_build_array(entry||jsonb_build_object('internal_start_scope_v1',
 jsonb_build_object('scope_sha256',digest,'actions',to_jsonb(actions),'frozen_test_window_anchor','SCHEDULED_START_OR_AUTHORIZATION',
 'frozen_test_window_starts_at',now_at-interval '30 minutes','private_only',true,'installation_authorized',false,'production_changed',false)));
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(sh,o,h,now_at-interval '30 minutes',NULL,now_at-interval '1 hour',now_at+interval '1 hour');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(sh,o,h,'ACTIVE',warrant_scope,'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS');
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
 BEGIN
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp() WHERE run_id=worker;
 IF reality_internal.observe_isolate_reviewed_maintenance_v1(o,sh,review) THEN RAISE EXCEPTION 'MISSING_ROUTE_ACCEPTED'; END IF;
 proof:=jsonb_build_object('shift_id',sh,'original_candidate_work_id',work,'source_head_sha',sha,
 'independently_reviewed_diagnostic_input',jsonb_build_object('review_receipt_sha256',review,'investigation_receipt_sha256',h));
 INSERT INTO reality_internal.owner_continuity_qualification_routes_v1 VALUES(o,src,'SIGNED_SHIFT_SOURCE',proof,h);
 IF reality_internal.observe_isolate_reviewed_maintenance_v1(o,sh,review) THEN RAISE EXCEPTION 'BAD_DIGEST_ACCEPTED'; END IF;
 UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_receipt_sha256='sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex');
 SET LOCAL ROLE service_role;
 IF NOT reality_internal.observe_isolate_reviewed_maintenance_v1(o,sh,review) THEN RAISE EXCEPTION 'REVIEW_NOT_DISCOVERED'; END IF;
 IF reality_internal.observe_isolate_reviewed_maintenance_v1(o,sh,review) THEN RAISE EXCEPTION 'DUPLICATE_JOB'; END IF;
 RESET ROLE;
 BEGIN
  UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET independent_review_status='UNKNOWN';
  RAISE EXCEPTION 'UNKNOWN_STATUS_ACCEPTED';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
  UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET maintenance_kind='UNKNOWN';
  RAISE EXCEPTION 'UNKNOWN_KIND_ACCEPTED';
 EXCEPTION WHEN check_violation THEN NULL; END;
 RAISE NOTICE 'PASS reviewed maintenance discovery, closed enums and digest checks';
 SET LOCAL ROLE service_role;
 observed_result:=reality_internal.read_isolate_exact_diagnostic_test_scope_v1(sh,work,review);
 IF NOT coalesce(observed_result @> jsonb_build_object('status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
  'owner_id',o,'shift_id',sh,'original_work_id',work,'maintenance_id',maint,'review_receipt_sha256',review,'grant_receipt_sha256',digest,
  'authority_basis','OWNER_EXACT_START_JOB_SCOPE','read_only',true,'ci_provider_dispatch_authorized',false,'installation_authorized',false,
  'execution_authorized',false,'replay_authorized',false,'original_job_completed',false),false)
 THEN RAISE EXCEPTION 'ISOLATED_SIGNED_REVIEW_DID_NOT_QUALIFY: %',observed_result;END IF;
 IF reality_internal.read_isolate_exact_diagnostic_test_scope_v1(sh,work,'sha256:'||repeat('9',64)) IS NOT NULL THEN RAISE EXCEPTION 'WRONG_REVIEW_QUALIFIED';END IF;
 PERFORM set_config('fixture.identity','wrong',true);
 IF reality_internal.read_isolate_exact_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'WRONG_DB_QUALIFIED';END IF;
 PERFORM set_config('fixture.identity','matched',true);
 RESET ROLE;

 -- Only provider qualification inputs are simulated. The producer must
 -- create and consume its own release under the saved Start Job scope.
 prep_scope:=jsonb_build_object('preview_only',true,'independent_ci_verified',true,
  'independent_gateway_ci_verified',true,'independent_diagnostic_ci_verified',true,'production_changed',false,
  'release_sha',prep_sha,'release_ref','fixture/prep','scheduled_alias','prep-isolate.vercel.app',
  'deployment_id','dpl_fixtureprep','independent_ci_run_id',42,'provider_proof_sha256',h,'isolation_proof_sha256',h);
 PERFORM set_config('reality.runtime.isolated_diagnostic_test_qualification',prep_scope::text,true);
 PERFORM set_config('reality.runtime.isolated_diagnostic_test_delivery_enabled','true',true);
 PERFORM set_config('reality.runtime.isolated_checkpoint_wake_enabled','true',true);
 PERFORM set_config('reality.runtime.isolated_checkpoint_release_sha',prep_sha,true);
 PERFORM set_config('reality.runtime.isolated_diagnostic_test_deployment_id','dpl_fixtureprep',true);
 -- Staging conflict must roll back the new release, its claim and notification.
 INSERT INTO reality_internal.final_loop_resume_events_v1
  (event_id,owner_id,shift_id,original_work_id,source_ref,state,signal_kind)
 VALUES(conflict_ev,o,sh,work,src,'SHADOW_PENDING','QUALIFIER_PROOF_CHANGED');
 BEGIN
  SET LOCAL ROLE service_role;
  PERFORM public.reality_produce_isolate_diagnostic_test_release_v1(o,sh,work,review,prep_scope);
  RAISE EXCEPTION 'EXPECTED_PRODUCER_ROLLBACK_NOT_RAISED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'ISOLATE_DIAGNOSTIC_TEST_DELIVERY_NOT_STAGED' THEN RAISE;END IF;
 END;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE release_sha=prep_sha)
  OR EXISTS(SELECT 1 FROM net.fixture_transport) THEN RAISE EXCEPTION 'PRODUCER_PARTIAL_COMMIT';END IF;
 DELETE FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=conflict_ev;
 SET LOCAL ROLE service_role;
 IF public.reality_produce_isolate_diagnostic_test_release_v1(o,sh,work,h,prep_scope) IS NOT NULL OR
    public.reality_produce_isolate_diagnostic_test_release_v1(o,sh,work,review,prep_scope||'{"deployment_id":"dpl_wrongtarget"}') IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_REVIEW_OR_DEPLOYMENT_PRODUCED_RELEASE';END IF;
 RESET ROLE;
 RAISE EXCEPTION 'RESET_QUALIFICATION_FIXTURE';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'RESET_QUALIFICATION_FIXTURE' THEN RAISE; END IF;
 END;
 IF EXISTS(SELECT FROM reality_internal.owner_internal_maintenance_jobs_v1) THEN RAISE EXCEPTION 'JOB_ALREADY_PRESENT'; END IF;
 proof:=jsonb_build_object('shift_id',sh,'original_candidate_work_id',work,'source_head_sha',sha,
 'independently_reviewed_diagnostic_input',jsonb_build_object('review_receipt_sha256',review,'investigation_receipt_sha256',h));
 INSERT INTO reality_internal.owner_continuity_qualification_routes_v1 VALUES(o,src,'SIGNED_SHIFT_SOURCE',proof,h);
 UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_receipt_sha256='sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex');
 -- Only provider qualification inputs are simulated. The producer must
 -- create and consume its own release under the saved Start Job scope.
 prep_scope:=jsonb_build_object('preview_only',true,'independent_ci_verified',true,
  'independent_gateway_ci_verified',true,'independent_diagnostic_ci_verified',true,'production_changed',false,
  'release_sha',prep_sha,'release_ref','fixture/prep','scheduled_alias','prep-isolate.vercel.app',
  'deployment_id','dpl_fixtureprep','independent_ci_run_id',42,'provider_proof_sha256',h,'isolation_proof_sha256',h);
 PERFORM set_config('reality.runtime.isolated_diagnostic_test_qualification',prep_scope::text,true);
 PERFORM set_config('reality.runtime.isolated_diagnostic_test_delivery_enabled','true',true);
 PERFORM set_config('reality.runtime.isolated_checkpoint_wake_enabled','true',true);
 PERFORM set_config('reality.runtime.isolated_checkpoint_release_sha',prep_sha,true);
 PERFORM set_config('reality.runtime.isolated_diagnostic_test_deployment_id','dpl_fixtureprep',true);
 SET LOCAL ROLE service_role;
 PERFORM set_config('fixture.drop_enqueue','yes',true);
 PERFORM public.reality_record_signed_worker_actual_run_v1(worker,'COMPLETED','INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION');
 RESET ROLE;
 IF (SELECT count(*) FROM reality_internal.governed_worker_release_approvals_v1 WHERE release_sha=prep_sha AND state='CLAIMED_ONCE')<>1
  OR (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 WHERE signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION')<>1
 THEN RAISE EXCEPTION 'AUTOMATIC_CLOSEOUT_RELEASE_MISSING'; END IF;
 RAISE NOTICE 'PASS automatic review closeout produced release, claim and event before reconciliation';
 SET LOCAL ROLE service_role;
 delivery:=public.reality_produce_isolate_diagnostic_test_release_v1(o,sh,work,review,prep_scope);
 IF delivery->>'status' IS DISTINCT FROM 'ISOLATED_DIAGNOSTIC_TEST_DELIVERY_RECORDED'
  OR delivery IS DISTINCT FROM public.reality_produce_isolate_diagnostic_test_release_v1(o,sh,work,review,prep_scope)
 THEN RAISE EXCEPTION 'RELEASE_NOT_PRODUCED_EXACTLY_ONCE: %',delivery;END IF;
 RESET ROLE;
 prep_ev:=(delivery->>'event_id')::uuid;
 prep_rel:=(delivery->>'claim_id')::uuid;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=prep_ev
  AND governed_wake_requested_at IS NOT NULL AND governed_wake_request_id IS NULL AND governed_wake_worker_run_id IS NULL)
 OR EXISTS(SELECT 1 FROM net.fixture_transport) THEN RAISE EXCEPTION 'MISSED_NOTIFICATION_NOT_PENDING';END IF;
 PERFORM set_config('fixture.drop_enqueue','no',true);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(conflict_ev,'preview-governed-employee-shift-worker',NULL,now_at+interval '5 minutes',now_at-interval '4 minutes',now_at);
 PERFORM public.reality_release_governed_shift_worker_run_v1(conflict_ev);
 IF public.reality_claim_governed_shift_worker_run_v1(prep_lease)->>'status' IS DISTINCT FROM 'WAKE_COALESCED_ACTIVE_OR_COOLDOWN' THEN RAISE EXCEPTION 'ORDINARY_COOLDOWN_LOST';END IF;
 SET LOCAL ROLE service_role;
 IF delivery IS DISTINCT FROM public.reality_produce_isolate_diagnostic_test_release_v1(o,sh,work,review,prep_scope)
 THEN RAISE EXCEPTION 'RECOVERED_EVENT_CHANGED'; END IF;
 RESET ROLE;
 RAISE NOTICE 'PASS hosted trigger retained unqueued event and lease release recovered original delivery';
 SELECT (headers->>'x-reality-governed-wake-nonce')::uuid INTO STRICT nonce FROM net.fixture_transport
 WHERE headers->>'x-reality-governed-event-id'=prep_ev::text
 AND headers->>'x-reality-isolate-delivery-stage'='DIAGNOSTIC_TEST_PREPARATION';
 IF (SELECT count(*) FROM net.fixture_transport)<>1
  OR (SELECT count(*) FROM reality_internal.governed_worker_release_approvals_v1 WHERE release_sha=prep_sha)<>1
  OR (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 WHERE signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION')<>1
 THEN RAISE EXCEPTION 'PRODUCER_DUPLICATED_PACKET_OR_EVENT';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET claim_id=gen_random_uuid();
 SET LOCAL ROLE service_role;
 IF public.reality_receive_isolate_diagnostic_test_v1(o,sh,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 THEN RAISE EXCEPTION 'FOREIGN_LEASE_TRANSFERRED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET claim_id=conflict_ev;
 SET LOCAL ROLE service_role;
 IF public.reality_receive_isolate_diagnostic_test_v1(o,sh,prep_ev,gen_random_uuid(),prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_NONCE_CLAIMED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 SET LOCAL ROLE service_role;
 IF public.reality_receive_isolate_diagnostic_test_v1(o,sh,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_CLAIMED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';
 SET LOCAL ROLE service_role;
 proof:=public.reality_receive_isolate_diagnostic_test_v1(o,sh,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep');
 IF proof->>'status' IS DISTINCT FROM 'ISOLATED_DIAGNOSTIC_TEST_WORKER_CLAIMED' OR proof->'scope' IS DISTINCT FROM observed_result
  OR public.reality_receive_isolate_diagnostic_test_v1(o,sh,prep_ev,nonce,prep_sha,prep_worker,prep_lease,h,'dpl_fixtureprep') IS NOT NULL
  OR NOT EXISTS (SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1
    WHERE worker_run_id=prep_worker AND release_claim_id=prep_rel AND worker_lease_id=prep_lease)
 THEN RAISE EXCEPTION 'SIGNED_PREPARATION_ADMISSION_OR_DUPLICATE_FAILED: %',proof;END IF;
 RAISE NOTICE 'PASS producer, rollback, notifier transport record, one-use worker claim and preparation scope';
 RESET ROLE;
 -- Process pulse and generated bytes are the HTTP/model boundary fixture,
 -- not a release, claim, draft lease, prepared receipt, or observed event.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shift_worker_pulses_v1 WHERE shift_id=sh AND last_worker_status='WAKE_RECEIVED') THEN RAISE EXCEPTION 'NATIVE_PULSE_MISSING';END IF;
 RAISE NOTICE 'PASS exact lease handoff across cooldown, foreign lease denied, native worker run and pulse';
 SET LOCAL ROLE service_role;
 DECLARE leased jsonb; saved jsonb; attempt uuid; sample jsonb;
 BEGIN
  leased:=public.reality_claim_signed_maintenance_frozen_test_draft_v1(sh,prep_worker,prep_sha);
  IF leased->>'status' IS DISTINCT FROM 'SIGNED_FROZEN_TEST_DRAFT_LEASED' OR leased->>'maintenance_id' IS DISTINCT FROM maint::text
  THEN RAISE EXCEPTION 'PRODUCED_RELEASE_DID_NOT_REACH_DRAFT_BUILDER: %',leased;END IF;
  attempt:=(leased->>'request_id')::uuid;
  IF public.reality_read_signed_maintenance_frozen_test_draft_scope_v1(maint,attempt,prep_sha)->>'status' IS DISTINCT FROM 'SIGNED_MAINTENANCE_CANDIDATE_SOURCE_BROKER_SCOPE_VERIFIED' THEN RAISE EXCEPTION 'BROKER_SCOPE_MISSING';END IF;
  sample:=jsonb_build_object('state','DRAFT','model_response_id','resp_local_fixture','target_path','src/fixture.js',
   'target_blob_sha',repeat('e',40),'test_source',
   'import assert from "node:assert/strict"; import test from "node:test"; test("fixture output", () => assert.equal(1, 1));',
   'expected_failure','Fixture body only. No external model or CI.');
  saved:=public.reality_record_signed_maintenance_frozen_test_draft_v1(maint,attempt,prep_sha,sample);
  IF saved->>'status' IS DISTINCT FROM 'SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED' OR saved->>'draft_state' IS DISTINCT FROM 'DRAFT'
   OR saved->>'independent_ci_verified' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1
      WHERE event_id=prep_ev AND state='SHADOW_OBSERVED' AND governed_wake_worker_run_id=prep_worker)
   OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1
      WHERE incident_id=maint AND recovery_state='CANDIDATE_READY' AND jsonb_array_length(build_attempt_receipts)=1
       AND frozen_test_build->>'receipt_sha256'=saved->>'receipt_sha256')
   OR public.reality_claim_signed_maintenance_frozen_test_draft_v1(sh,prep_worker,prep_sha)->>'status'
     IS DISTINCT FROM 'NO_NEW_SIGNED_FROZEN_TEST_DRAFT_READY'
  THEN RAISE EXCEPTION 'GENERATED_DRAFT_NOT_DURABLE_OR_REPLAYED: %',saved;END IF;
  IF public.reality_record_employee_shift_worker_pulse_v1(sh,'WAKE_COMPLETED','DIAGNOSTIC_TEST_PREPARATION_RECORDED_ORIGINAL_OPEN')->>'worker_status' IS DISTINCT FROM 'WAKE_COMPLETED'
   OR public.reality_record_signed_worker_actual_run_v1(prep_worker,'COMPLETED','DIAGNOSTIC_TEST_RESPONSE_PUBLICATION')->>'status' IS DISTINCT FROM 'SIGNED_WORKER_RUN_COMPLETED'
   OR public.reality_release_governed_shift_worker_run_v1(prep_lease)->>'status' IS DISTINCT FROM 'WAKE_RELEASED' THEN RAISE EXCEPTION 'NATIVE_CLOSEOUT_FAILED';END IF;
  RAISE NOTICE 'PASS same-original frozen-test draft durably recorded once by the existing builder and journal';
 END;

 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 SET LOCAL ROLE service_role;
 IF reality_internal.read_isolate_exact_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'REVOKED_QUALIFIED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE',source_scope=jsonb_build_array(entry);
 SET LOCAL ROLE service_role;
 IF reality_internal.read_isolate_exact_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'HISTORICAL_EVIDENCE_USED_AS_PERMISSION';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope=warrant_scope;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||'{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw"}';
 SET LOCAL ROLE service_role;
 IF reality_internal.read_isolate_exact_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'BENCHMARK_RELEASE_REUSED';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||'{"target_environment":"ISOLATED_PREVIEW","runtime_database_project_ref":"txqgqqievsttobujcsli"}';
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET independent_verdict=independent_verdict||'{"root_cause_verified":true}';
 SET LOCAL ROLE service_role;
 IF reality_internal.read_isolate_exact_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'TAMPERED_REVIEW_QUALIFIED';END IF;
 RESET ROLE;
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET independent_verdict=verdict;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=now_at-interval '1 second';
 SET LOCAL ROLE service_role;
 IF reality_internal.read_isolate_exact_diagnostic_test_scope_v1(sh,work,review) IS NOT NULL THEN RAISE EXCEPTION 'EXPIRED_SHIFT_QUALIFIED';END IF;
 RAISE NOTICE 'PASS isolate signed review -> exact frozen-test preparation scope; deny foreign review, wrong DB, revoked or missing consent, Benchmark binding, tampered verdict and expired shift; no CI or install authority';
END $test$;
RESET ROLE;
ROLLBACK;

DO $$BEGIN
 IF pg_catalog.to_regclass('reality_internal.governed_worker_release_approvals_v1') IS NOT NULL
  OR pg_catalog.to_regclass('net.fixture_transport') IS NOT NULL THEN RAISE EXCEPTION 'REHEARSAL_DATABASE_NOT_CLEAN';END IF;
 RAISE NOTICE 'PASS disposable database rollback clean';
END$$;
