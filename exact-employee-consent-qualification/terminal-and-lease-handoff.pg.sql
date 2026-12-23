\set ON_ERROR_STOP on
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
 CONSTRAINT final_loop_resume_events_v1_signal_kind_check CHECK(signal_kind='QUALIFIER_PROOF_CHANGED'));
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN event_id SET DEFAULT gen_random_uuid();
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN state SET DEFAULT 'SHADOW_PENDING';
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,condition_kind text,
 continuity_head_sha256 text,continuity_revision bigint,subscribed_receipt_sha256 text,next_qualified_action text,
 unresolved_proof_gates jsonb,proposed_transition text,state text,last_signaled_receipt_sha256 text,updated_at timestamptz,
 PRIMARY KEY(shift_id,original_work_id,condition_kind),
 CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind='QUALIFIER_PROOF_CHANGED'));
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid,owner_id uuid,shift_id uuid,release_claim_id uuid,worker_lease_id uuid,
 running_release_sha text,registered_capabilities text[],recorded_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,
 planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 claim_id uuid,owner_id uuid,shift_id uuid,release_sha text,state text,provider_alias_observed_at timestamptz,
 claimed_at timestamptz,capability_key text,runtime_scope jsonb,scheduled_alias text,provider_alias_observed_deployment_id text,approval_receipt_sha256 text,expires_at timestamptz NOT NULL DEFAULT (clock_timestamp() + interval '30 minutes'));
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
ALTER DEFAULT PRIVILEGES GRANT EXECUTE ON FUNCTIONS TO service_role;
CREATE FUNCTION public.reality_read_current_shift_execution_graph_v1() RETURNS jsonb LANGUAGE sql
 AS $$SELECT current_setting('reality.fixture_recovery_graph')::jsonb$$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) RETURNS jsonb LANGUAGE sql
 AS $$SELECT current_setting('reality.fixture_recovery_guard')::jsonb$$;
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(uuid) RETURNS jsonb LANGUAGE sql
 AS $$SELECT current_setting('reality.fixture_recovery_guard')::jsonb||
 jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
  'read_only',true,'independent_owner_scope_verified',true,'execution_authorized',false)$$;

ALTER TABLE reality_internal.riley_unattended_repair_originals_v1 ADD COLUMN installed boolean;
-- Mirror the real defaults in 20261115_general_original_independent_postinstall_settlement_v1.sql.
-- The production writer omits these columns; readback still requires a succeeded receipt.
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1(receipt_id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(), original_work_id text, owner_id uuid, shift_id uuid, attempt_id uuid, approval_receipt_id uuid, source_ref text, source_proof_sha256 text, candidate_commit_sha text, candidate_artifact_sha256 text, frozen_candidate_run_id bigint, installed_commit_sha text, installed_source_blob_sha text, independent_original_acceptance_run_id bigint, independent_gateway_run_id bigint, vercel_deployment_status_id bigint, official_vercel_app_check_run_id bigint, official_vercel_app_id bigint, final_evidence_sha256 text, outcome text NOT NULL DEFAULT 'SUCCEEDED' CHECK(outcome='SUCCEEDED'), human_baseline_hours numeric, actual_human_minutes numeric, actual_automation_cost_usd numeric, net_verified_labor_savings_usd numeric, roi_verification_status text, production_changed boolean, recorded_at timestamp with time zone NOT NULL DEFAULT clock_timestamp());
CREATE TABLE reality_internal.governed_original_install_approvals_v1(approval_id uuid, request_id uuid, original_work_id text, attempt_id uuid, owner_id uuid, shift_id uuid, candidate_commit_sha text, artifact_sha256 text, expected_installed_blob_sha text, isolated_branch text, approved_at timestamp with time zone);
CREATE TABLE reality_internal.governed_original_install_reviews_v1(original_work_id text, attempt_id uuid, owner_id uuid, shift_id uuid, source_ref text, source_proof_sha256 text, source_file_path text, candidate_commit_sha text, candidate_artifact_sha256 text, independent_frozen_run_id bigint, independent_frozen_attestation_pr bigint, exact_install_target_branch text, expected_preinstall_blob_sha text, expected_installed_blob_sha text, integrated_test_commit_sha text, integrated_test_run_id bigint, integrated_test_pr bigint, phase text, isolated_github_write_verified boolean, preview_auto_deploy_verified boolean, same_original_execution_and_settlement_contract_verified boolean, approval_receipt_id uuid, approved_at timestamp with time zone, installation_fenced_at timestamp with time zone, installed_commit_sha text, original_final_receipt_id uuid, created_at timestamp with time zone, updated_at timestamp with time zone, install_expected_parent_commit_sha text);
GRANT SELECT,UPDATE,INSERT ON ALL TABLES IN SCHEMA reality_internal TO service_role;
CREATE OR REPLACE FUNCTION public.reality_claim_general_original_install_v1(p_expected_head_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE r reality_internal.governed_original_install_reviews_v1%rowtype;
 j reality_internal.riley_unattended_repair_originals_v1%rowtype;
 v reality_internal.governed_original_install_approvals_v1%rowtype;
 g jsonb;n int;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'GENERAL_INSTALL_SERVICE_ONLY';END IF;
 IF coalesce(p_expected_head_sha,'')!~'^[a-f0-9]{40}$' THEN
  RAISE EXCEPTION 'GENERAL_INSTALL_TRUSTED_PROVIDER_PARENT_SHA_REQUIRED';END IF;
 SELECT count(*) INTO n FROM reality_internal.governed_original_install_reviews_v1
 WHERE phase IN ('OWNER_APPROVED','INSTALL_INTENT_FENCED','SOURCE_INSTALLED','DEPLOYMENT_VERIFIED');
 IF n=0 THEN RETURN jsonb_build_object('status','GENERAL_INSTALL_NO_EXACT_OWNER_APPROVAL_NO_WRITE',
  'installation_authorized',false,'source_installed',false,
  'original_job_completed',false,'production_changed',false);END IF;
 IF n>1 THEN RAISE EXCEPTION 'GENERAL_INSTALL_MULTIPLE_APPROVED_ORIGINALS_REQUIRE_FENCING';END IF;
 SELECT * INTO r FROM reality_internal.governed_original_install_reviews_v1
 WHERE phase IN ('OWNER_APPROVED','INSTALL_INTENT_FENCED','SOURCE_INSTALLED','DEPLOYMENT_VERIFIED')
 FOR UPDATE;
 SELECT * INTO v FROM reality_internal.governed_original_install_approvals_v1
 WHERE approval_id=r.approval_receipt_id;
 SELECT * INTO j FROM reality_internal.riley_unattended_repair_originals_v1
 WHERE original_work_id=r.original_work_id FOR UPDATE;
 IF NOT FOUND OR v.approval_id IS NULL OR v.original_work_id<>r.original_work_id OR
   v.attempt_id<>r.attempt_id OR v.shift_id<>r.shift_id OR v.owner_id<>r.owner_id OR
   v.candidate_commit_sha<>r.candidate_commit_sha OR
   v.artifact_sha256<>r.candidate_artifact_sha256 OR
   v.expected_installed_blob_sha<>r.expected_installed_blob_sha OR
   v.isolated_branch<>r.exact_install_target_branch OR
   j.original_work_id<>r.original_work_id OR j.shift_id<>r.shift_id OR
   j.owner_id<>r.owner_id OR
   j.exact_approval_receipt_ref IS DISTINCT FROM
     'supabase:governed_original_install_approvals_v1:'||v.approval_id::text OR
   j.original_settlement_receipt_ref IS NOT NULL OR
   j.production_changed IS DISTINCT FROM false OR
   r.approved_at IS NULL OR r.approval_receipt_id IS NULL OR
   r.isolated_github_write_verified IS DISTINCT FROM true OR
   r.preview_auto_deploy_verified IS DISTINCT FROM true OR
   r.same_original_execution_and_settlement_contract_verified IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'GENERAL_INSTALL_DURABLE_OWNER_WARRANT_DRIFT';END IF;
 IF r.phase='SOURCE_INSTALLED' OR r.phase='DEPLOYMENT_VERIFIED' THEN
  RETURN jsonb_build_object('status','GENERAL_INSTALL_SOURCE_INSTALLED_READBACK_ONLY',
   'original_work_id',r.original_work_id,'shift_id',r.shift_id,
   'installed_commit_sha',r.installed_commit_sha,
   'source_installed',true,'installation_authorized',true,
   'original_job_completed',false,'production_changed',false);
 END IF;
 IF r.phase='INSTALL_INTENT_FENCED' THEN
  RETURN jsonb_build_object('status','GENERAL_INSTALL_INTENT_ALREADY_FENCED_READBACK_ONLY',
   'original_work_id',r.original_work_id,'shift_id',r.shift_id,
   'attempt_id',r.attempt_id,'target_branch',r.exact_install_target_branch,
   'target_path',r.source_file_path,
   'expected_preinstall_blob_sha',r.expected_preinstall_blob_sha,
   'expected_parent_commit_sha',r.install_expected_parent_commit_sha,
   'expected_installed_blob_sha',r.expected_installed_blob_sha,
   'candidate_commit_sha',r.candidate_commit_sha,
   'candidate_artifact_sha256',r.candidate_artifact_sha256,
   'installation_authorized',true,'source_installed',false,
   'original_job_completed',false,'production_changed',false);
 END IF;
 g:=public.reality_read_current_shift_execution_graph_v1();
 IF g->>'status'<>'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED' OR
    g->>'shift_id'<>r.shift_id::text OR g->>'owner_id'<>r.owner_id::text OR
    g->>'production_changed'<>'false' OR
    j.phase<>'CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL' OR
    j.installed IS DISTINCT FROM false OR
    r.installation_fenced_at IS NOT NULL OR
    r.installed_commit_sha IS NOT NULL
 THEN RAISE EXCEPTION 'GENERAL_INSTALL_CURRENT_APPROVAL_OR_SHIFT_DRIFT';END IF;
 UPDATE reality_internal.governed_original_install_reviews_v1
 SET phase='INSTALL_INTENT_FENCED',installation_fenced_at=clock_timestamp(),
     install_expected_parent_commit_sha=p_expected_head_sha,
     updated_at=clock_timestamp()
 WHERE original_work_id=r.original_work_id AND phase='OWNER_APPROVED'
 AND installation_fenced_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'GENERAL_INSTALL_INTENT_ATOMIC_FENCE_RACE';END IF;
 RETURN jsonb_build_object('status','GENERAL_INSTALL_EXACT_ONCE_OWNER_APPROVED_SOURCE_WRITE_FENCED',
  'original_work_id',r.original_work_id,'shift_id',r.shift_id,
  'attempt_id',r.attempt_id,'approval_receipt_id',r.approval_receipt_id,
  'target_branch',r.exact_install_target_branch,'target_path',r.source_file_path,
  'expected_preinstall_blob_sha',r.expected_preinstall_blob_sha,
  'expected_parent_commit_sha',p_expected_head_sha,
  'expected_installed_blob_sha',r.expected_installed_blob_sha,
  'candidate_commit_sha',r.candidate_commit_sha,
  'candidate_artifact_sha256',r.candidate_artifact_sha256,
  'installation_authorized',true,'source_installed',false,
  'original_job_completed',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_claim_general_original_install_v1(text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_read_general_original_install_scope_v1()
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE g jsonb; r reality_internal.governed_original_install_reviews_v1%rowtype;
 v reality_internal.governed_original_install_approvals_v1%rowtype; n int;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'GENERAL_INSTALL_READ_SERVICE_ONLY';END IF;
 g:=public.reality_read_current_shift_execution_graph_v1();
 IF g->>'status'<>'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED' OR
    g->>'production_changed'<>'false'
 THEN RETURN jsonb_build_object('status','GENERAL_INSTALL_AUTHORIZED_SHIFT_NOT_CURRENT',
  'installation_authorized',false,'source_installed',false,
  'original_job_completed',false,'production_changed',false);END IF;
 SELECT count(*) INTO n FROM reality_internal.governed_original_install_reviews_v1
 WHERE owner_id=(g->>'owner_id')::uuid AND shift_id=(g->>'shift_id')::uuid
  AND phase IN ('OWNER_APPROVED','INSTALL_INTENT_FENCED',
   'SOURCE_INSTALLED','DEPLOYMENT_VERIFIED');
 IF n=0 THEN RETURN jsonb_build_object('status','GENERAL_INSTALL_AWAITING_EXACT_OWNER_APPROVAL',
   'installation_authorized',false,'source_installed',false,
   'original_job_completed',false,'production_changed',false);END IF;
 IF n<>1 THEN RAISE EXCEPTION 'GENERAL_INSTALL_MULTIPLE_OWNER_WARRANTS_NOT_SUPPORTED';END IF;
 SELECT * INTO r FROM reality_internal.governed_original_install_reviews_v1
 WHERE owner_id=(g->>'owner_id')::uuid AND shift_id=(g->>'shift_id')::uuid
  AND phase IN ('OWNER_APPROVED','INSTALL_INTENT_FENCED',
   'SOURCE_INSTALLED','DEPLOYMENT_VERIFIED');
 SELECT * INTO v FROM reality_internal.governed_original_install_approvals_v1
 WHERE approval_id=r.approval_receipt_id;
 IF NOT FOUND OR v.owner_id<>r.owner_id OR v.shift_id<>r.shift_id
  OR v.attempt_id<>r.attempt_id OR v.original_work_id<>r.original_work_id
  OR v.artifact_sha256<>r.candidate_artifact_sha256 OR
  v.candidate_commit_sha<>r.candidate_commit_sha OR
  v.expected_installed_blob_sha<>r.expected_installed_blob_sha OR
  v.isolated_branch<>r.exact_install_target_branch OR
  r.approved_at IS NULL OR r.approval_receipt_id IS NULL OR
  r.isolated_github_write_verified IS DISTINCT FROM true OR
  r.preview_auto_deploy_verified IS DISTINCT FROM true OR
  r.same_original_execution_and_settlement_contract_verified IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'GENERAL_INSTALL_CURRENT_EXACT_OWNER_APPROVAL_DRIFT';END IF;
 IF NOT EXISTS (SELECT 1 FROM reality_internal.riley_unattended_repair_originals_v1 j
  WHERE j.original_work_id=r.original_work_id AND j.owner_id=r.owner_id
   AND j.shift_id=r.shift_id AND j.phase='CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL'
   AND j.installed=false AND j.production_changed=false
   AND j.original_settlement_receipt_ref IS NULL
   AND j.exact_approval_receipt_ref=
    'supabase:governed_original_install_approvals_v1:'||v.approval_id::text)
 THEN RAISE EXCEPTION 'GENERAL_INSTALL_ORIGINAL_APPROVAL_SOURCE_DRIFT';END IF;
 RETURN jsonb_build_object('status','GENERAL_INSTALL_OWNER_APPROVED_SOURCE_SCOPE',
 'phase',r.phase,'original_work_id',r.original_work_id,
 'owner_id',r.owner_id,'shift_id',r.shift_id,
 'attempt_id',r.attempt_id,'approval_receipt_id',r.approval_receipt_id,
 'target_branch',r.exact_install_target_branch,'target_path',r.source_file_path,
 'expected_preinstall_blob_sha',r.expected_preinstall_blob_sha,
 'expected_installed_blob_sha',r.expected_installed_blob_sha,
 'expected_parent_commit_sha',r.install_expected_parent_commit_sha,
 'installed_commit_sha',r.installed_commit_sha,
 'candidate_commit_sha',r.candidate_commit_sha,
 'candidate_artifact_sha256',r.candidate_artifact_sha256,
 'installation_authorized',true,
 'source_installed',(r.installed_commit_sha IS NOT NULL),
 'original_job_completed',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_general_original_install_scope_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_read_general_original_postinstall_scope_v1()
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE r reality_internal.governed_original_install_reviews_v1%rowtype;
v reality_internal.governed_original_install_approvals_v1%rowtype;g jsonb;n int;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'GENERAL_POSTINSTALL_SCOPE_SERVICE_ONLY';END IF;
 g:=public.reality_read_current_shift_execution_graph_v1();
 IF g->>'status'<>'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'
   OR g->>'production_changed'<>'false'
 THEN RETURN jsonb_build_object('status','GENERAL_POSTINSTALL_OWNER_SHIFT_NOT_CURRENT',
  'original_job_completed',false,'production_changed',false);END IF;
 SELECT count(*) INTO n FROM reality_internal.governed_original_install_reviews_v1
 WHERE owner_id=(g->>'owner_id')::uuid AND shift_id=(g->>'shift_id')::uuid
  AND phase IN ('SOURCE_INSTALLED','DEPLOYMENT_VERIFIED','ORIGINAL_SETTLED');
 IF n=0 THEN RETURN jsonb_build_object('status','GENERAL_POSTINSTALL_NO_INSTALLED_ORIGINAL',
  'original_job_completed',false,'production_changed',false);END IF;
 IF n<>1 THEN RAISE EXCEPTION 'GENERAL_POSTINSTALL_ORIGINAL_NOT_UNIQUE';END IF;
 SELECT * INTO r FROM reality_internal.governed_original_install_reviews_v1
 WHERE owner_id=(g->>'owner_id')::uuid AND shift_id=(g->>'shift_id')::uuid
  AND phase IN ('SOURCE_INSTALLED','DEPLOYMENT_VERIFIED','ORIGINAL_SETTLED');
 SELECT * INTO v FROM reality_internal.governed_original_install_approvals_v1
 WHERE approval_id=r.approval_receipt_id;
 IF NOT FOUND OR v.owner_id<>r.owner_id OR v.shift_id<>r.shift_id
  OR v.original_work_id<>r.original_work_id OR v.attempt_id<>r.attempt_id OR
   v.candidate_commit_sha<>r.candidate_commit_sha
  OR v.artifact_sha256<>r.candidate_artifact_sha256
  OR r.installed_commit_sha IS NULL
  OR r.installed_commit_sha=r.candidate_commit_sha OR
  r.install_expected_parent_commit_sha IS NULL OR
  r.approval_receipt_id IS NULL OR r.approved_at IS NULL OR
  r.installation_fenced_at IS NULL OR
  r.isolated_github_write_verified IS DISTINCT FROM true OR
  r.preview_auto_deploy_verified IS DISTINCT FROM true OR
  r.same_original_execution_and_settlement_contract_verified IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'GENERAL_POSTINSTALL_SIGNED_OWNER_APPROVED_RELEASE_DRIFT';END IF;
 IF r.phase='ORIGINAL_SETTLED' THEN
 RETURN jsonb_build_object('status','GENERAL_POSTINSTALL_ALREADY_SETTLED',
  'original_work_id',r.original_work_id,'final_receipt_id',r.original_final_receipt_id,
  'original_job_completed',r.original_final_receipt_id IS NOT NULL,
  'production_changed',false); END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.riley_unattended_repair_originals_v1 j
  WHERE j.original_work_id=r.original_work_id AND j.owner_id=r.owner_id
  AND j.shift_id=r.shift_id AND j.phase='CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL'
  AND j.installed=false AND j.production_changed=false
  AND j.exact_approval_receipt_ref='supabase:governed_original_install_approvals_v1:'||v.approval_id::text
  AND j.original_settlement_receipt_ref IS NULL)
 THEN RAISE EXCEPTION 'GENERAL_POSTINSTALL_ORIGINAL_NOT_CONTINUING';END IF;
 RETURN jsonb_build_object('status','GENERAL_POSTINSTALL_EXACT_ORIGINAL_PROVIDER_VERIFICATION_ELIGIBLE',
  'original_work_id',r.original_work_id,'owner_id',r.owner_id,'shift_id',r.shift_id,
  'attempt_id',r.attempt_id,'approval_receipt_id',v.approval_id,
  'source_ref',r.source_ref,'source_proof_sha256',r.source_proof_sha256,
  'candidate_commit_sha',r.candidate_commit_sha,
  'candidate_artifact_sha256',r.candidate_artifact_sha256,
  'frozen_candidate_run_id',r.independent_frozen_run_id,
  'integrated_test_run_id',r.integrated_test_run_id,
  'integrated_test_commit_sha',r.integrated_test_commit_sha,
  'expected_parent_commit_sha',r.install_expected_parent_commit_sha,
  'installed_commit_sha',r.installed_commit_sha,
  'installed_source_blob_sha',r.expected_installed_blob_sha,
  'target_branch',r.exact_install_target_branch,'target_path',r.source_file_path,
  'original_job_completed',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_general_original_postinstall_scope_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_independent_settlement_v1(p_attempt_id uuid, p_installed_commit_sha text, p_source_blob_sha text, p_original_acceptance_run_id bigint, p_gateway_run_id bigint, p_vercel_status_id bigint, p_vercel_app_check_id bigint, p_vercel_app_id bigint, p_final_evidence_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE r reality_internal.governed_original_install_reviews_v1%rowtype;
 j reality_internal.riley_unattended_repair_originals_v1%rowtype;
 a reality_internal.governed_original_install_approvals_v1%rowtype;
 v reality_internal.governed_original_independent_final_receipts_v1%rowtype;g jsonb;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'GENERAL_SETTLEMENT_SERVICE_ONLY';END IF;
 IF p_attempt_id IS NULL OR p_installed_commit_sha!~'^[a-f0-9]{40}$'
  OR p_source_blob_sha!~'^[a-f0-9]{40}$'
  OR p_final_evidence_sha256!~'^sha256:[a-f0-9]{64}$'
  OR p_original_acceptance_run_id<=10000 OR p_gateway_run_id<=10000
  OR p_vercel_status_id<=0 OR p_vercel_app_check_id<=0 OR p_vercel_app_id<=0
  OR p_original_acceptance_run_id=p_gateway_run_id
 THEN RAISE EXCEPTION 'GENERAL_SETTLEMENT_INDEPENDENT_EVIDENCE_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.governed_original_install_reviews_v1
 WHERE attempt_id=p_attempt_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GENERAL_SETTLEMENT_SOURCE_WARRANT_NOT_FOUND';END IF;
 SELECT * INTO v FROM reality_internal.governed_original_independent_final_receipts_v1
 WHERE original_work_id=r.original_work_id;
 IF FOUND THEN
  IF v.attempt_id<>p_attempt_id OR v.installed_commit_sha<>p_installed_commit_sha
   OR v.installed_source_blob_sha<>p_source_blob_sha
   OR v.independent_original_acceptance_run_id<>p_original_acceptance_run_id
   OR v.independent_gateway_run_id<>p_gateway_run_id
   OR v.vercel_deployment_status_id<>p_vercel_status_id
   OR v.official_vercel_app_check_run_id<>p_vercel_app_check_id
   OR v.official_vercel_app_id<>p_vercel_app_id
   OR v.final_evidence_sha256<>p_final_evidence_sha256
  THEN RAISE EXCEPTION 'GENERAL_SETTLEMENT_FINAL_RECEIPT_REPLAY_CONFLICT';END IF;
  RETURN jsonb_build_object('status','GENERAL_ORIGINAL_ALREADY_INDEPENDENTLY_SETTLED',
   'original_work_id',v.original_work_id,'final_receipt_id',v.receipt_id,
   'original_job_completed',true,'production_changed',false,
   'roi_verified',false,'roi_status',v.roi_verification_status);END IF;
 g:=public.reality_read_current_shift_execution_graph_v1();
 SELECT * INTO j FROM reality_internal.riley_unattended_repair_originals_v1
 WHERE original_work_id=r.original_work_id FOR UPDATE;
 SELECT * INTO a FROM reality_internal.governed_original_install_approvals_v1
 WHERE approval_id=r.approval_receipt_id;
 IF NOT FOUND OR r.phase NOT IN ('SOURCE_INSTALLED','DEPLOYMENT_VERIFIED')
  OR r.installed_commit_sha<>p_installed_commit_sha
  OR r.expected_installed_blob_sha<>p_source_blob_sha
  OR r.installation_fenced_at IS NULL OR r.approved_at IS NULL
  OR r.original_final_receipt_id IS NOT NULL OR
  r.isolated_github_write_verified IS DISTINCT FROM true OR
  r.preview_auto_deploy_verified IS DISTINCT FROM true OR
  r.same_original_execution_and_settlement_contract_verified IS DISTINCT FROM true
  OR a.original_work_id<>r.original_work_id OR a.owner_id<>r.owner_id OR
  a.shift_id<>r.shift_id OR a.attempt_id<>r.attempt_id OR
  a.artifact_sha256<>r.candidate_artifact_sha256 OR
  j.original_work_id<>r.original_work_id OR j.owner_id<>r.owner_id OR
  j.shift_id<>r.shift_id OR
  j.phase<>'CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL' OR
  j.installed IS DISTINCT FROM false OR j.production_changed IS DISTINCT FROM false OR
  j.original_settlement_receipt_ref IS NOT NULL OR
  j.exact_approval_receipt_ref IS DISTINCT FROM
   'supabase:governed_original_install_approvals_v1:'||a.approval_id::text OR
  g->>'status'<>'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED' OR
  g->>'owner_id'<>r.owner_id::text OR g->>'shift_id'<>r.shift_id::text OR
  g->>'production_changed'<>'false'
 THEN RAISE EXCEPTION 'GENERAL_SETTLEMENT_ORIGINAL_APPROVAL_OR_RELEASE_DRIFT';END IF;
 INSERT INTO reality_internal.governed_original_independent_final_receipts_v1(
  original_work_id,owner_id,shift_id,attempt_id,approval_receipt_id,
  source_ref,source_proof_sha256,candidate_commit_sha,candidate_artifact_sha256,
  frozen_candidate_run_id,installed_commit_sha,installed_source_blob_sha,
  independent_original_acceptance_run_id,independent_gateway_run_id,
  vercel_deployment_status_id,official_vercel_app_check_run_id,
  official_vercel_app_id,final_evidence_sha256,
  human_baseline_hours,actual_human_minutes,actual_automation_cost_usd,
  net_verified_labor_savings_usd,roi_verification_status,production_changed)
 VALUES(r.original_work_id,r.owner_id,r.shift_id,r.attempt_id,r.approval_receipt_id,
  r.source_ref,r.source_proof_sha256,r.candidate_commit_sha,r.candidate_artifact_sha256,
  r.independent_frozen_run_id,r.installed_commit_sha,r.expected_installed_blob_sha,
  p_original_acceptance_run_id,p_gateway_run_id,
  p_vercel_status_id,p_vercel_app_check_id,p_vercel_app_id,p_final_evidence_sha256,
  NULL,NULL,NULL,NULL,'NOT_MEASURED',false)
 RETURNING * INTO v;
 UPDATE reality_internal.riley_unattended_repair_originals_v1
 SET phase='SETTLED',installed=true,
     original_settlement_receipt_ref=
      'supabase:governed_original_independent_final_receipts_v1:'||v.receipt_id::text
 WHERE original_work_id=r.original_work_id
   AND phase='CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL' AND installed=false
   AND original_settlement_receipt_ref IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'GENERAL_SETTLEMENT_SAME_ORIGINAL_ATOMIC_RACE';END IF;
 UPDATE reality_internal.governed_original_install_reviews_v1
 SET phase='ORIGINAL_SETTLED',original_final_receipt_id=v.receipt_id,
     updated_at=clock_timestamp()
 WHERE original_work_id=r.original_work_id
   AND phase IN ('SOURCE_INSTALLED','DEPLOYMENT_VERIFIED')
   AND original_final_receipt_id IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'GENERAL_SETTLEMENT_FINAL_WARRANT_ATOMIC_RACE';END IF;
 RETURN jsonb_build_object('status','GENERAL_ORIGINAL_INDEPENDENTLY_SETTLED_WITH_FINAL_RECEIPT',
  'original_work_id',r.original_work_id,'shift_id',r.shift_id,
  'approval_receipt_id',a.approval_id,
  'installed_commit_sha',r.installed_commit_sha,
  'original_acceptance_run_id',p_original_acceptance_run_id,
  'vercel_deployment_status_id',p_vercel_status_id,
  'final_receipt_id',v.receipt_id,'final_receipt_sha256',p_final_evidence_sha256,
  'original_job_completed',true,'production_changed',false,
  'roi_verified',false,'roi_status','NOT_MEASURED',
  'no_third_confirmation',true);
END $function$;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_installed_source_v1(
 p_attempt_id uuid,p_installed_commit_sha text,p_source_blob_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE r reality_internal.governed_original_install_reviews_v1%rowtype;
 j reality_internal.riley_unattended_repair_originals_v1%rowtype;
 v reality_internal.governed_original_install_approvals_v1%rowtype;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'GENERAL_INSTALL_RECEIPT_SERVICE_ONLY';END IF;
 IF p_attempt_id IS NULL OR p_installed_commit_sha!~'^[a-f0-9]{40}$' OR
  p_source_blob_sha!~'^[a-f0-9]{40}$'
 THEN RAISE EXCEPTION 'GENERAL_INSTALL_EXACT_PROVIDER_SHA_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.governed_original_install_reviews_v1
 WHERE attempt_id=p_attempt_id FOR UPDATE;
 SELECT * INTO j FROM reality_internal.riley_unattended_repair_originals_v1
 WHERE original_work_id=r.original_work_id FOR UPDATE;
 SELECT * INTO v FROM reality_internal.governed_original_install_approvals_v1
 WHERE approval_id=r.approval_receipt_id;
 IF NOT FOUND OR r.original_work_id IS NULL OR v.approval_id IS NULL OR
   r.approved_at IS NULL OR r.installation_fenced_at IS NULL OR
   r.install_expected_parent_commit_sha IS NULL OR
   p_installed_commit_sha=r.install_expected_parent_commit_sha OR
   p_source_blob_sha<>r.expected_installed_blob_sha OR
   p_installed_commit_sha=r.candidate_commit_sha OR
   v.owner_id<>r.owner_id OR v.shift_id<>r.shift_id OR
   v.original_work_id<>r.original_work_id OR v.attempt_id<>r.attempt_id OR
   j.original_work_id<>r.original_work_id OR
   j.owner_id<>r.owner_id OR j.shift_id<>r.shift_id OR
   j.phase<>'CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL' OR
   j.installed IS DISTINCT FROM false OR
   j.original_settlement_receipt_ref IS NOT NULL OR
   j.exact_approval_receipt_ref IS DISTINCT FROM
     'supabase:governed_original_install_approvals_v1:'||v.approval_id::text
 THEN RAISE EXCEPTION 'GENERAL_INSTALL_INDEPENDENT_READBACK_OWNER_SCOPE_DRIFT';END IF;
 IF r.phase='SOURCE_INSTALLED' THEN
  IF r.installed_commit_sha<>p_installed_commit_sha THEN
   RAISE EXCEPTION 'GENERAL_INSTALL_PROVIDER_REPLAY_CONFLICT';END IF;
 ELSE
  IF r.phase<>'INSTALL_INTENT_FENCED' OR r.installed_commit_sha IS NOT NULL THEN
   RAISE EXCEPTION 'GENERAL_INSTALL_PROBE_NOT_EXACT_ONCE';END IF;
  UPDATE reality_internal.governed_original_install_reviews_v1
   SET phase='SOURCE_INSTALLED',installed_commit_sha=p_installed_commit_sha,
       updated_at=clock_timestamp()
   WHERE original_work_id=r.original_work_id AND phase='INSTALL_INTENT_FENCED';
  IF NOT FOUND THEN RAISE EXCEPTION 'GENERAL_INSTALL_SOURCE_RECEIPT_ATOMIC_RACE';END IF;
 END IF;
 RETURN jsonb_build_object('status','GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT',
  'original_work_id',r.original_work_id,'shift_id',r.shift_id,
  'attempt_id',r.attempt_id,'installed_commit_sha',p_installed_commit_sha,
  'source_blob_sha',p_source_blob_sha,
  'source_installed',true,'installation_authorized',true,
  'original_job_completed',false,'production_changed',false);
END $fn$;

CREATE TABLE public.universe_events(event_id uuid PRIMARY KEY,event_kind text,entity_type text,entity_id uuid,
 continuity_root_id uuid,worldline_id uuid,parent_event_id uuid,effective_time timestamptz,assertion_time timestamptz,
 epistemic_status text,payload jsonb,evidence_refs jsonb,provenance jsonb,content_hash text,lineage_hash text);
GRANT SELECT,INSERT,UPDATE ON public.universe_events TO service_role;
CREATE FUNCTION public.reality_continuity_canonical_json_v1(value jsonb) RETURNS text LANGUAGE sql IMMUTABLE
 AS $$SELECT value::text$$;
CREATE OR REPLACE FUNCTION reality_internal.build_verified_settlement_learning_v1(
 e jsonb, event_id uuid, root_id uuid, worldline_id uuid, prior_lineage text)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path TO '' AS $learning$
DECLARE refs jsonb; outcome jsonb; delta jsonb; experience_hash text;
BEGIN
 IF e->>'schema' IS DISTINCT FROM 'reality-final-loop-verified-experience-v1'
 OR e->>'verification_status' IS DISTINCT FROM 'VERIFIED'
 OR e->>'observation' IS DISTINCT FROM 'ORIGINAL_INDEPENDENTLY_SETTLED'
 OR e->>'policy_mutation_authorized' IS DISTINCT FROM 'false'
 OR e->>'execution_authorized' IS DISTINCT FROM 'false'
 OR e->>'capability_improvement_measured' IS DISTINCT FROM 'false'
 OR e->>'production_changed' IS DISTINCT FROM 'false'
 OR e->>'original_work_id' !~ '^work:[a-f0-9]{32}$'
 OR event_id IS NULL OR root_id IS NULL OR worldline_id IS NULL
 OR COALESCE(prior_lineage,'') !~ '^[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'LEARNING_REQUIRES_CANONICAL_VERIFIED_EXPERIENCE';
 END IF;
 experience_hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(e),'UTF8')),'hex');
 refs:=pg_catalog.jsonb_build_array(e->>'source_ref','universe-event:'||event_id::text,
  'universe-event:'||(e->>'source_outcome_event_id'),
  'independent-settlement:'||(e->>'parent_settlement_receipt_id'),experience_hash,'sha256:'||prior_lineage);
 outcome:=pg_catalog.jsonb_build_object(
  'chain_version','0.1.1','kind','VERIFIED_OUTCOME','outcome_id',e->>'source_outcome_event_id',
  'execution_receipt_hash',NULL,'verification_basis','CANONICAL_INDEPENDENT_SETTLEMENT_EXPERIENCE',
  'settlement_experience_content_sha256',experience_hash,'settlement_return_event_id',event_id,
  'target_observation_id',e->>'source_outcome_event_id','independent_verification_id',e->>'parent_settlement_receipt_id',
  'verification_result','VERIFIED_INDEPENDENT_SETTLEMENT','evidence_references',refs,
  'prior_state_id','sha256:'||prior_lineage,'prior_state_kind','CANONICAL_CONTINUITY_LEDGER_HEAD_NOT_MODEL_STATE',
  'world_id',e->>'shift_id','world_id_kind','SIGNED_SHIFT_SCOPE','continuity_root_id',root_id,'worldline_id',worldline_id);
 outcome:=outcome||pg_catalog.jsonb_build_object('outcome_hash',pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(outcome),'UTF8')),'hex'));
 delta:=pg_catalog.jsonb_build_object('chain_version','0.1.1','kind','LEARNING_DELTA',
  'learning_delta_id','learning-delta:'||event_id::text,'source_outcome_id',outcome->>'outcome_id',
  'source_outcome_hash',outcome->>'outcome_hash','prior_state_id',outcome->>'prior_state_id',
  'world_id',outcome->>'world_id','continuity_root_id',root_id,'worldline_id',worldline_id,
  'changed_claims',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
    'kind','VERIFIED_ORIGINAL_SETTLEMENT','original_work_id',e->>'original_work_id','source_ref',e->>'source_ref',
    'source_outcome_event_id',e->>'source_outcome_event_id','disposition','DO_NOT_REPLAY_SETTLED_ORIGINAL')),
  'capability_effects','[]'::jsonb,'falsification_results','[]'::jsonb,'evidence_references',refs,'prior_learning_hash',NULL);
 delta:=delta||pg_catalog.jsonb_build_object('learning_delta_hash',pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(delta),'UTF8')),'hex'));
 RETURN pg_catalog.jsonb_build_object('verified_outcome',outcome,'learning_delta',delta);
END $learning$;
REVOKE ALL ON FUNCTION reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text) TO service_role;
-- Only the fixture's physical cluster may be used. The test toggles a
-- separate scope marker to exercise refusal; it does not change deployments.
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1()
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $binding_fixture$
 SELECT current_setting('fixture.physical_identity_match', true) IS NOT DISTINCT FROM 'yes'
$binding_fixture$;
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN IF NOT EXISTS provider_release_proof_sha256 text;
-- Benchmark candidate. Existing installer/verifier remain responsible for
-- effects and proof. An exact event never supplies owner approval itself.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_general_original_delivery_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_stage text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $binding$
DECLARE x record; g jsonb; action text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_SERVICE_ONLY';END IF;
 action:=CASE p_stage WHEN 'INSTALL' THEN 'INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'
  WHEN 'SETTLE' THEN 'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL' ELSE NULL END;
 IF action IS NULL THEN RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_STAGE_INVALID';END IF;
 SELECT e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision,
  a.runtime_scope,r.attempt_id,r.approval_receipt_id,r.source_proof_sha256 INTO STRICT x
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.final_loop_resume_conditions_v1 c ON c.owner_id=e.owner_id AND c.shift_id=e.shift_id
  AND c.original_work_id=e.original_work_id AND c.source_ref=e.source_ref AND c.condition_kind=e.signal_kind
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.continuity_revision=e.continuity_revision
  AND c.subscribed_receipt_sha256=e.previous_receipt_sha256 AND c.next_qualified_action=action
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=e.governed_wake_worker_run_id
  AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
  AND w.worker_lease_id=p_lease_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=w.running_release_sha
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=e.owner_id AND s.shift_id=e.shift_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 warrant
  ON warrant.owner_id=s.owner_id AND warrant.shift_id=s.shift_id AND warrant.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.governed_original_install_reviews_v1 r ON r.owner_id=e.owner_id AND r.shift_id=e.shift_id
  AND r.original_work_id=e.original_work_id AND r.source_ref=e.source_ref
 JOIN reality_internal.governed_original_install_approvals_v1 approval ON approval.approval_id=r.approval_receipt_id
  AND approval.owner_id=r.owner_id AND approval.shift_id=r.shift_id AND approval.original_work_id=r.original_work_id
  AND approval.attempt_id=r.attempt_id AND approval.candidate_commit_sha=r.candidate_commit_sha
  AND approval.artifact_sha256=r.candidate_artifact_sha256
 WHERE e.event_id=p_event_id AND w.worker_run_id=p_worker_run_id AND e.signal_next_action=action
  AND e.state='SHADOW_PENDING' AND e.governed_wake_request_id IS NOT NULL
  AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.status='STARTED' AND run.finished_at IS NULL
  AND run.started_at>=l.claimed_at AND w.recorded_at>=run.started_at
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND warrant.state='ACTIVE'
  AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND a.state='CLAIMED_ONCE' AND a.capability_key=action AND action=ANY(w.registered_capabilities)
  AND a.expires_at>pg_catalog.clock_timestamp()
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  -- An exact Isolate stage uses its own independently qualified release,
  -- not a renamed Benchmark scope or a historical checkpoint grant.
  AND (a.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
   OR CASE WHEN a.runtime_scope @> '{"target_environment":"ISOLATED_PREVIEW",
      "authority_lane":"ISOLATED_EXACT_ORIGINAL_DELIVERY","read_only":false}'::jsonb
    THEN reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE
     AND a.runtime_scope->>'runtime_database_project_ref'='txqgqqievsttobujcsli'
     AND a.runtime_scope->>'release_sha'=a.release_sha
     AND a.runtime_scope->>'provider_release_proof_sha256'=a.provider_release_proof_sha256
     AND a.runtime_scope->>'independent_isolation_proof_sha256'=a.independent_isolation_proof_sha256
     AND a.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
     AND a.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
     AND a.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
    ELSE false END)
  AND a.runtime_scope @> pg_catalog.jsonb_build_object(
   'exact_runtime_database_contract_verified',true,
   'exact_original_delivery_stage',p_stage,'owner_id',e.owner_id,'shift_id',e.shift_id,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'source_proof_sha256',r.source_proof_sha256,
   'plan_fingerprint',s.plan_fingerprint,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'delivery_evidence_sha256',e.source_receipt_sha256,
   'install_approval_receipt_id',approval.approval_id,'attempt_id',r.attempt_id,
   'candidate_commit_sha',r.candidate_commit_sha,'candidate_artifact_sha256',r.candidate_artifact_sha256,
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.claim_id<>a.claim_id
    AND newer.provider_alias_observed_at>=a.provider_alias_observed_at)
 FOR UPDATE OF e,l,a,warrant,r;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(x.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR g->>'owner_id' IS DISTINCT FROM x.owner_id::text OR g->>'shift_id' IS DISTINCT FROM x.shift_id::text
  OR coalesce(g->>'continuity_root_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR g->>'continuity_root_id' IS DISTINCT FROM x.runtime_scope->>'continuity_root_id'
  OR g->>'continuity_head_sha256' IS DISTINCT FROM x.continuity_head_sha256
  OR g->>'revision' IS DISTINCT FROM x.continuity_revision::text
 THEN RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_CONTINUITY_UNVERIFIED';END IF;
 RETURN pg_catalog.jsonb_build_object('owner_id',x.owner_id,'shift_id',x.shift_id,'original_work_id',x.original_work_id,
  'source_ref',x.source_ref,'source_proof_sha256',x.source_proof_sha256,'attempt_id',x.attempt_id,'approval_receipt_id',x.approval_receipt_id);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED';
END $binding$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_general_original_delivery_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_general_original_delivery_v1(uuid,uuid,uuid,text) TO service_role;

-- Reuse the audited bodies without altering the historical no-scope entry points.
-- Installation on a different baseline fails closed before any overload exists.
DO $exact_versions$
DECLARE body text;
BEGIN
 body:=pg_catalog.pg_get_functiondef('public.reality_claim_general_original_install_v1(text)'::regprocedure);
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body,'UTF8')),'hex')<>'e612773e2bf9e7e35fd3bfa4a60137bc3a795ad23eb60f68c8da44aa2899cf64' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_BASELINE_CHANGED: reality_claim_general_original_install_v1';END IF;
 body:=pg_catalog.replace(body,$fragment$public.reality_claim_general_original_install_v1(p_expected_head_sha text)$fragment$,$fragment$public.reality_claim_general_original_install_v1(p_expected_head_sha text, p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid)$fragment$);
 body:=pg_catalog.replace(body,'DECLARE ','DECLARE binding jsonb; ');
 body:=pg_catalog.replace(body,$fragment$
BEGIN
$fragment$,$fragment$
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
$fragment$);
 body:=pg_catalog.replace(body,$fragment$ WHERE phase IN ('OWNER_APPROVED','INSTALL_INTENT_FENCED','SOURCE_INSTALLED','DEPLOYMENT_VERIFIED')$fragment$,$fragment$ WHERE owner_id=(binding->>'owner_id')::uuid AND shift_id=(binding->>'shift_id')::uuid
  AND original_work_id=binding->>'original_work_id' AND source_ref=binding->>'source_ref'
  AND source_proof_sha256=binding->>'source_proof_sha256'
  AND attempt_id=(binding->>'attempt_id')::uuid AND approval_receipt_id=(binding->>'approval_receipt_id')::uuid AND phase IN ('OWNER_APPROVED','INSTALL_INTENT_FENCED','SOURCE_INSTALLED','DEPLOYMENT_VERIFIED')$fragment$);
 EXECUTE body;
 EXECUTE 'REVOKE ALL ON FUNCTION public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated';
 EXECUTE 'GRANT EXECUTE ON FUNCTION public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid) TO service_role';
 body:=pg_catalog.pg_get_functiondef('public.reality_read_general_original_install_scope_v1()'::regprocedure);
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body,'UTF8')),'hex')<>'507c29c33ec0ebb4a59a0c08bbc83b1c61a0ad587c23f81ba83c67dfd0d69072' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_BASELINE_CHANGED: reality_read_general_original_install_scope_v1';END IF;
 body:=pg_catalog.replace(body,$fragment$public.reality_read_general_original_install_scope_v1()$fragment$,$fragment$public.reality_read_general_original_install_scope_v1(p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid)$fragment$);
 body:=pg_catalog.replace(body,'DECLARE ','DECLARE binding jsonb; ');
 body:=pg_catalog.replace(body,$fragment$
BEGIN
$fragment$,$fragment$
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
$fragment$);
 body:=pg_catalog.replace(body,$fragment$ WHERE owner_id=(g->>'owner_id')::uuid AND shift_id=(g->>'shift_id')::uuid$fragment$,$fragment$ WHERE owner_id=(binding->>'owner_id')::uuid AND shift_id=(binding->>'shift_id')::uuid
  AND original_work_id=binding->>'original_work_id' AND source_ref=binding->>'source_ref'
  AND source_proof_sha256=binding->>'source_proof_sha256'
  AND attempt_id=(binding->>'attempt_id')::uuid AND approval_receipt_id=(binding->>'approval_receipt_id')::uuid$fragment$);
 EXECUTE body;
 EXECUTE 'REVOKE ALL ON FUNCTION public.reality_read_general_original_install_scope_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated';
 EXECUTE 'GRANT EXECUTE ON FUNCTION public.reality_read_general_original_install_scope_v1(uuid,uuid,uuid) TO service_role';
 body:=pg_catalog.pg_get_functiondef('public.reality_read_general_original_postinstall_scope_v1()'::regprocedure);
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body,'UTF8')),'hex')<>'075ae4a8347f334551c69a0856312d0bb6cc310c3809cc91ebedb5115617e422' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_BASELINE_CHANGED: reality_read_general_original_postinstall_scope_v1';END IF;
 body:=pg_catalog.replace(body,$fragment$public.reality_read_general_original_postinstall_scope_v1()$fragment$,$fragment$public.reality_read_general_original_postinstall_scope_v1(p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid)$fragment$);
 body:=pg_catalog.replace(body,'DECLARE ','DECLARE binding jsonb; ');
 body:=pg_catalog.replace(body,$fragment$
BEGIN
$fragment$,$fragment$
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'SETTLE');
$fragment$);
 body:=pg_catalog.replace(body,$fragment$ WHERE owner_id=(g->>'owner_id')::uuid AND shift_id=(g->>'shift_id')::uuid$fragment$,$fragment$ WHERE owner_id=(binding->>'owner_id')::uuid AND shift_id=(binding->>'shift_id')::uuid
  AND original_work_id=binding->>'original_work_id' AND source_ref=binding->>'source_ref'
  AND source_proof_sha256=binding->>'source_proof_sha256'
  AND attempt_id=(binding->>'attempt_id')::uuid AND approval_receipt_id=(binding->>'approval_receipt_id')::uuid$fragment$);
 EXECUTE body;
 EXECUTE 'REVOKE ALL ON FUNCTION public.reality_read_general_original_postinstall_scope_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated';
 EXECUTE 'GRANT EXECUTE ON FUNCTION public.reality_read_general_original_postinstall_scope_v1(uuid,uuid,uuid) TO service_role';
END $exact_versions$;

-- Anchor new exact provider observations on the signed event that recorded
-- them. A reused receipt cannot backfill attribution to a different worker.
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN IF NOT EXISTS exact_original_effect_observation_v1 jsonb;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_independent_settlement_v1(p_attempt_id uuid, p_installed_commit_sha text, p_source_blob_sha text, p_original_acceptance_run_id bigint, p_gateway_run_id bigint, p_vercel_status_id bigint, p_vercel_app_check_id bigint, p_vercel_app_id bigint, p_final_evidence_sha256 text, p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $receipt$
DECLARE scope jsonb; receipt jsonb; observation jsonb;
BEGIN
 scope:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'SETTLE');
 IF p_attempt_id IS DISTINCT FROM (scope->>'attempt_id')::uuid THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_SETTLEMENT_ATTEMPT_MISMATCH';END IF;
 receipt:=public.reality_record_general_original_independent_settlement_v1(
  p_attempt_id,p_installed_commit_sha,p_source_blob_sha,p_original_acceptance_run_id,p_gateway_run_id,
  p_vercel_status_id,p_vercel_app_check_id,p_vercel_app_id,p_final_evidence_sha256);
 IF receipt->>'original_work_id' IS DISTINCT FROM scope->>'original_work_id' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_SETTLEMENT_RECEIPT_MISMATCH';END IF;
 IF receipt->>'status'='GENERAL_ORIGINAL_INDEPENDENTLY_SETTLED_WITH_FINAL_RECEIPT' THEN
  IF coalesce(receipt->>'final_receipt_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
   OR receipt->>'final_receipt_sha256' IS DISTINCT FROM p_final_evidence_sha256
  THEN RAISE EXCEPTION 'EXACT_ORIGINAL_SIGNED_SETTLEMENT_RECEIPT_REQUIRED';END IF;
  observation:=pg_catalog.jsonb_build_object(
   'schema','reality-exact-original-effect-observation-v1','stage','INDEPENDENT_SETTLEMENT',
   'event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
   'owner_id',scope->'owner_id','shift_id',scope->'shift_id','original_work_id',scope->'original_work_id',
   'source_ref',scope->'source_ref','attempt_id',scope->'attempt_id','approval_receipt_id',scope->'approval_receipt_id',
   'installed_commit_sha',p_installed_commit_sha,'source_blob_sha',p_source_blob_sha,'final_receipt_id',receipt->'final_receipt_id',
   'final_receipt_sha256',p_final_evidence_sha256,'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.final_loop_resume_events_v1
  SET exact_original_effect_observation_v1=observation||pg_catalog.jsonb_build_object('observation_sha256',
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(observation),'UTF8')),'hex'))
  WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
   AND exact_original_effect_observation_v1 IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_ORIGINAL_SIGNED_SETTLEMENT_OBSERVATION_UNVERIFIED';END IF;
 END IF;
 RETURN receipt;
END $receipt$;
REVOKE ALL ON FUNCTION public.reality_record_general_original_independent_settlement_v1(uuid,text,text,bigint,bigint,bigint,bigint,bigint,text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_general_original_independent_settlement_v1(uuid,text,text,bigint,bigint,bigint,bigint,bigint,text,uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_installed_source_v1(
 p_attempt_id uuid,p_installed_commit_sha text,p_source_blob_sha text,p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $installed$
DECLARE scope jsonb; receipt jsonb; observation jsonb; fresh boolean;
BEGIN
 scope:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
 IF p_attempt_id IS DISTINCT FROM (scope->>'attempt_id')::uuid THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_INSTALL_ATTEMPT_MISMATCH';END IF;
 SELECT r.phase='INSTALL_INTENT_FENCED' AND r.installed_commit_sha IS NULL INTO fresh
 FROM reality_internal.governed_original_install_reviews_v1 r WHERE r.attempt_id=p_attempt_id;
 receipt:=public.reality_record_general_original_installed_source_v1(p_attempt_id,p_installed_commit_sha,p_source_blob_sha);
 IF receipt->>'original_work_id' IS DISTINCT FROM scope->>'original_work_id' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_INSTALL_RECEIPT_MISMATCH';END IF;
 IF fresh AND receipt @> '{"status":"GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT","source_installed":true,"original_job_completed":false,"production_changed":false}'::jsonb THEN
  observation:=pg_catalog.jsonb_build_object(
   'schema','reality-exact-original-effect-observation-v1','stage','INSTALLED_SOURCE',
   'event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
   'owner_id',scope->'owner_id','shift_id',scope->'shift_id','original_work_id',scope->'original_work_id',
   'source_ref',scope->'source_ref','attempt_id',scope->'attempt_id','approval_receipt_id',scope->'approval_receipt_id',
   'installed_commit_sha',p_installed_commit_sha,'source_blob_sha',p_source_blob_sha,
   'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.final_loop_resume_events_v1
  SET exact_original_effect_observation_v1=observation||pg_catalog.jsonb_build_object('observation_sha256',
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(observation),'UTF8')),'hex'))
  WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
   AND exact_original_effect_observation_v1 IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_ORIGINAL_SIGNED_INSTALL_OBSERVATION_UNVERIFIED';END IF;
 END IF;
 RETURN receipt;
END $installed$;
REVOKE ALL ON FUNCTION public.reality_record_general_original_installed_source_v1(uuid,text,text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_general_original_installed_source_v1(uuid,text,text,uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_fenced_recovery_v1(
 p_attempt_id uuid,p_observed_branch_head text,p_evidence_sha256 text,p_finding text,
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $diagnosis$
DECLARE binding jsonb; receipt jsonb;
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
 IF p_attempt_id IS DISTINCT FROM (binding->>'attempt_id')::uuid THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_RECOVERY_ATTEMPT_MISMATCH';END IF;
 receipt:=public.reality_record_general_original_fenced_recovery_v1(
  p_attempt_id,p_observed_branch_head,p_evidence_sha256,p_finding);
 IF receipt->>'original_work_id' IS DISTINCT FROM binding->>'original_work_id' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_RECOVERY_RECEIPT_MISMATCH';END IF;
 RETURN receipt;
END $diagnosis$;
REVOKE ALL ON FUNCTION public.reality_record_general_original_fenced_recovery_v1(uuid,text,text,text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_general_original_fenced_recovery_v1(uuid,text,text,text,uuid,uuid,uuid) TO service_role;

-- #307's return starts from durable proof, not a response from a worker.
-- This read-only handoff has no permission to mint a final receipt or append
-- a Continuity transition. The existing verifier/return path owns those.
CREATE OR REPLACE FUNCTION public.reality_read_exact_general_original_final_receipt_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_id uuid,p_evidence_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $return$
DECLARE binding jsonb; f record;
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'SETTLE');
 SELECT x.* INTO STRICT f
 FROM reality_internal.governed_original_independent_final_receipts_v1 x
 JOIN reality_internal.governed_original_install_reviews_v1 r
  ON r.original_work_id=x.original_work_id AND r.owner_id=x.owner_id AND r.shift_id=x.shift_id
  AND r.attempt_id=x.attempt_id AND r.approval_receipt_id=x.approval_receipt_id
  AND r.original_final_receipt_id=x.receipt_id AND r.phase='ORIGINAL_SETTLED'
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.owner_id=x.owner_id AND j.shift_id=x.shift_id AND j.original_work_id=x.original_work_id
  AND j.original_settlement_receipt_ref='supabase:governed_original_independent_final_receipts_v1:'||x.receipt_id::text
 WHERE x.receipt_id=p_receipt_id AND (p_evidence_sha256 IS NULL OR x.final_evidence_sha256=p_evidence_sha256)
  AND x.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
  AND x.outcome='SUCCEEDED' AND x.production_changed IS FALSE
  AND x.owner_id=(binding->>'owner_id')::uuid AND x.shift_id=(binding->>'shift_id')::uuid
  AND x.original_work_id=binding->>'original_work_id' AND x.source_ref=binding->>'source_ref'
  AND x.source_proof_sha256=binding->>'source_proof_sha256'
  AND x.attempt_id=(binding->>'attempt_id')::uuid AND x.approval_receipt_id=(binding->>'approval_receipt_id')::uuid;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN',
  'owner_id',f.owner_id,'shift_id',f.shift_id,'original_work_id',f.original_work_id,'source_ref',f.source_ref,
  'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
  'installed_commit_sha',f.installed_commit_sha,'installed_source_blob_sha',f.installed_source_blob_sha,
  'attempt_id',f.attempt_id,'approval_receipt_id',f.approval_receipt_id,'source_proof_sha256',f.source_proof_sha256,
  'original_job_completed',true,'read_only',true,
  'continuity_return_committed',false,'execution_authorized',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
 RETURN '{"status":"EXACT_GENERAL_FINAL_RECEIPT_CONTINUITY_READBACK_UNVERIFIED","read_only":true,"continuity_return_committed":false,"execution_authorized":false,"production_changed":false}'::jsonb;
END $return$;
REVOKE ALL ON FUNCTION public.reality_read_exact_general_original_final_receipt_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_general_original_final_receipt_v1(uuid,uuid,uuid,uuid,text) TO service_role;

-- Reuse the canonical return lock, lineage format and transformation
-- receipt contract used by #307. This is an independently settled
-- engineering original, not a published PR parent or a new effect.
CREATE OR REPLACE FUNCTION public.reality_reconcile_exact_general_original_universe_return_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_id uuid,p_evidence_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $exact_return$
DECLARE proof jsonb; guard jsonb; tail record; receipt_event uuid; prior_count integer;
 root_id uuid; owner_key uuid; shift_key uuid; now_at timestamptz; iso text; payload_json jsonb;
 refs jsonb; provenance_json jsonb; basis jsonb; appended boolean:=false; run_event uuid;
 install_observation jsonb; settle_observation jsonb; expected_identity jsonb; experience jsonb;
 source_fact_id uuid; source_fact_hash text;
BEGIN
 IF coalesce(p_evidence_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'EXACT_GENERAL_RETURN_RECEIPT_DIGEST_REQUIRED';END IF;
 proof:=public.reality_read_exact_general_original_final_receipt_v1(
  p_event_id,p_worker_run_id,p_lease_id,p_receipt_id,p_evidence_sha256);
 IF proof->>'status' IS DISTINCT FROM 'EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN'
  OR proof->>'original_job_completed' IS DISTINCT FROM 'true'
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_DURABLE_RECEIPT_REQUIRED';END IF;
 owner_key:=(proof->>'owner_id')::uuid;shift_key:=(proof->>'shift_id')::uuid;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(shift_key);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR guard->>'owner_id' IS DISTINCT FROM owner_key::text OR guard->>'shift_id' IS DISTINCT FROM shift_key::text
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_CANONICAL_SCOPE_UNVERIFIED';END IF;
 root_id:=(guard->>'continuity_root_id')::uuid;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('reality:canonical-continuity-return:'||root_id::text,0));
 SELECT e.event_id,e.worldline_id,e.lineage_hash,e.assertion_time INTO STRICT tail
 FROM public.universe_events e
 WHERE e.continuity_root_id=root_id AND e.payload->>'owner_id'=owner_key::text
  AND e.payload->>'shift_id'=shift_key::text
 ORDER BY e.assertion_time DESC,e.event_id DESC LIMIT 1 FOR UPDATE;
 IF tail.worldline_id IS NULL OR 'sha256:'||tail.lineage_hash IS DISTINCT FROM guard->>'continuity_head_sha256'
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_HEAD_CHANGED';END IF;
 SELECT count(*)::integer,min(e.event_id::text)::uuid INTO prior_count,receipt_event
 FROM public.universe_events e
 WHERE e.continuity_root_id=root_id AND e.worldline_id=tail.worldline_id
  AND e.entity_type='reality_final_loop_verified_general_original_return_v1'
  AND e.payload->>'final_receipt_id'=p_receipt_id::text;
 IF prior_count>1 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_MULTIPLE_EXISTING';END IF;
 IF prior_count=1 AND NOT EXISTS(
  SELECT 1 FROM public.universe_events e WHERE e.event_id=receipt_event
   AND e.event_kind='OUTCOME' AND e.epistemic_status='VERIFIED'
   AND e.payload @> pg_catalog.jsonb_build_object('owner_id',owner_key,'shift_id',shift_key,
    'original_work_id',proof->>'original_work_id','source_ref',proof->>'source_ref',
    'final_receipt_sha256',p_evidence_sha256,'original_job_completed',true,'effect_executed_by_this_return',false)
   AND e.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    public.reality_continuity_canonical_json_v1(e.payload),'UTF8')),'hex'))
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_EXISTING_RECEIPT_MISMATCH';END IF;
 IF prior_count=0 THEN
  receipt_event:=pg_catalog.gen_random_uuid();
  now_at:=greatest(pg_catalog.clock_timestamp(),tail.assertion_time+interval '1 millisecond');
  iso:=pg_catalog.to_char(now_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
  -- New learning must derive from fresh, independently recorded effects,
  -- not a historical final receipt adopted by this reconciliation worker.
  expected_identity:=pg_catalog.jsonb_build_object(
   'schema','reality-exact-original-effect-observation-v1','owner_id',owner_key,'shift_id',shift_key,
   'original_work_id',proof->'original_work_id','source_ref',proof->'source_ref',
   'attempt_id',proof->'attempt_id','approval_receipt_id',proof->'approval_receipt_id',
   'installed_commit_sha',proof->'installed_commit_sha','source_blob_sha',proof->'installed_source_blob_sha',
   'execution_authorized',false,'production_changed',false);
  SELECT e.exact_original_effect_observation_v1 INTO settle_observation
  FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.event_id=p_event_id AND e.state='SHADOW_PENDING' AND e.governed_wake_worker_run_id=p_worker_run_id
   AND e.exact_original_effect_observation_v1 @> (expected_identity||pg_catalog.jsonb_build_object(
    'stage','INDEPENDENT_SETTLEMENT','event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
    'final_receipt_id',p_receipt_id,'final_receipt_sha256',p_evidence_sha256))
   AND e.exact_original_effect_observation_v1->>'observation_sha256'='sha256:'||
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(
     e.exact_original_effect_observation_v1-'observation_sha256'),'UTF8')),'hex');
  IF settle_observation IS NOT NULL AND
     pg_catalog.to_regprocedure('reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text)') IS NOT NULL THEN
   WITH RECURSIVE ancestry AS (
    SELECT e.event_id,e.parent_event_id,e.lineage_hash,e.provenance,ARRAY[e.event_id] seen
    FROM public.universe_events e WHERE e.event_id=tail.event_id
    UNION ALL
    SELECT e.event_id,e.parent_event_id,e.lineage_hash,e.provenance,a.seen||e.event_id
    FROM ancestry a JOIN public.universe_events e ON e.event_id=a.parent_event_id
     AND e.continuity_root_id=root_id AND e.worldline_id=tail.worldline_id
     AND e.lineage_hash=a.provenance#>>'{continuity_spine,prior_lineage_hash}'
    WHERE NOT e.event_id=ANY(a.seen) AND pg_catalog.cardinality(a.seen)<1024
   )
   SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(e.exact_original_effect_observation_v1)->0 END INTO install_observation
   FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=e.governed_wake_worker_run_id
    AND r.status='COMPLETED' AND r.finished_at IS NOT NULL
   JOIN reality_internal.signed_worker_actual_runs_v1 v ON v.run_id=p_worker_run_id AND v.status='STARTED'
    AND v.started_at>=r.finished_at
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
    AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
    AND 'INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'=ANY(w.registered_capabilities)
   WHERE e.owner_id=owner_key AND e.shift_id=shift_key AND e.original_work_id=proof->>'original_work_id'
    AND e.source_ref=proof->>'source_ref' AND e.signal_next_action='INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'
    AND e.governed_wake_worker_run_id<>p_worker_run_id AND w.worker_lease_id<>p_lease_id
    AND EXISTS(SELECT 1 FROM ancestry a WHERE 'sha256:'||a.lineage_hash=e.continuity_head_sha256)
    AND e.exact_original_effect_observation_v1 @> (expected_identity||pg_catalog.jsonb_build_object(
     'stage','INSTALLED_SOURCE','event_id',e.event_id,'worker_run_id',r.run_id,'lease_id',w.worker_lease_id))
    AND e.exact_original_effect_observation_v1->>'observation_sha256'='sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(
      e.exact_original_effect_observation_v1-'observation_sha256'),'UTF8')),'hex');
  END IF;
  IF install_observation IS NOT NULL THEN
   -- Persist the independent source fact first; the existing Learning
   -- Chain return is its distinct canonical successor, not a renamed fact.
   source_fact_id:=pg_catalog.gen_random_uuid();
   payload_json:=expected_identity||pg_catalog.jsonb_build_object(
    'schema','reality-exact-original-independent-source-outcome-v1','original_job_completed',true,
    'independent_outcome_verified',true,'final_receipt_id',p_receipt_id,'final_receipt_sha256',p_evidence_sha256,
    'install_observation',install_observation,'independent_settlement_observation',settle_observation);
   refs:=pg_catalog.jsonb_build_array(proof->>'source_ref',p_evidence_sha256,
    install_observation->>'observation_sha256',settle_observation->>'observation_sha256');
   provenance_json:=pg_catalog.jsonb_build_object('source','EXACT_SIGNED_INDEPENDENT_ORIGINAL_SETTLEMENT_FACT',
    'principal_id',owner_key,'worker_run_id',p_worker_run_id,
    'continuity_spine',pg_catalog.jsonb_build_object('version','reality-continuity-spine-v2.1',
     'source_event_id',tail.event_id::text,'prior_lineage_hash',tail.lineage_hash,'transformation_receipt_id',p_receipt_id::text));
   basis:=pg_catalog.jsonb_build_object('spine_version','reality-continuity-spine-v2.1',
    'continuity_root_id',root_id::text,'worldline_id',tail.worldline_id::text,
    'parent_event_id',tail.event_id,'prior_lineage_hash',tail.lineage_hash,'stage','OUTCOME','entity_id',p_receipt_id::text,
    'evidence_refs',refs,'transformation_receipt_id',p_receipt_id::text,'effective_time',iso,'assertion_time',iso,
    'epistemic_status','VERIFIED','payload',payload_json,'provenance',provenance_json);
   source_fact_hash:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(basis),'UTF8')),'hex');
   INSERT INTO public.universe_events(event_id,event_kind,entity_type,entity_id,continuity_root_id,worldline_id,parent_event_id,
    effective_time,assertion_time,epistemic_status,payload,evidence_refs,provenance,content_hash,lineage_hash)
   VALUES(source_fact_id,'OUTCOME','reality_exact_general_original_independent_source_outcome_v1',p_receipt_id,root_id,tail.worldline_id,
    tail.event_id,now_at,now_at,'VERIFIED',payload_json,refs,provenance_json,
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(payload_json),'UTF8')),'hex'),source_fact_hash);
   tail.event_id:=source_fact_id;tail.lineage_hash:=source_fact_hash;
   now_at:=greatest(pg_catalog.clock_timestamp(),now_at+interval '1 millisecond');
   iso:=pg_catalog.to_char(now_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
   experience:=pg_catalog.jsonb_build_object('schema','reality-final-loop-verified-experience-v1',
    'owner_id',owner_key,'shift_id',shift_key,'original_work_id',proof->'original_work_id','source_ref',proof->'source_ref',
    'source_outcome_event_id',source_fact_id,'parent_settlement_receipt_id',p_receipt_id,
    'independent_verifier_worker_run_id',p_worker_run_id,'observation','ORIGINAL_INDEPENDENTLY_SETTLED',
    'verification_status','VERIFIED','result','SUCCESS','expected',true,'policy_mutation_authorized',false,
    'capability_improvement_measured',false,'execution_authorized',false,'production_changed',false);
  END IF;
  payload_json:=pg_catalog.jsonb_build_object(
   'schema','reality-final-loop-verified-general-original-return-v1','owner_id',owner_key,'shift_id',shift_key,
   'original_work_id',proof->>'original_work_id','source_ref',proof->>'source_ref','final_receipt_id',p_receipt_id,
   'final_receipt_sha256',p_evidence_sha256,'installed_commit_sha',proof->>'installed_commit_sha',
   'independent_outcome_verified',true,'original_job_completed',true,
   'effect_executed_by_this_return',false,'new_authority_granted',false,'production_changed',false);
  refs:=pg_catalog.jsonb_build_array('supabase:governed_original_independent_final_receipts_v1:'||p_receipt_id::text,
   proof->>'source_ref',p_evidence_sha256);
  IF experience IS NOT NULL THEN
   payload_json:=payload_json||pg_catalog.jsonb_build_object('verified_experience',experience,'learning_chain',
    reality_internal.build_verified_settlement_learning_v1(experience,receipt_event,root_id,tail.worldline_id,tail.lineage_hash));
   refs:=refs||pg_catalog.jsonb_build_array('universe-event:'||source_fact_id::text);
  END IF;
  provenance_json:=pg_catalog.jsonb_build_object('source','INDEPENDENT_GENERAL_SETTLEMENT_TO_CANONICAL_CONTINUITY',
   'principal_id',owner_key,'worker_run_id',p_worker_run_id,
   'continuity_spine',pg_catalog.jsonb_build_object('version','reality-continuity-spine-v2.1',
    'source_event_id',tail.event_id::text,'prior_lineage_hash',tail.lineage_hash,'transformation_receipt_id',p_receipt_id::text));
  basis:=pg_catalog.jsonb_build_object('spine_version','reality-continuity-spine-v2.1',
   'continuity_root_id',root_id::text,'worldline_id',tail.worldline_id::text,
   'parent_event_id',tail.event_id,'prior_lineage_hash',tail.lineage_hash,'stage','OUTCOME','entity_id',p_receipt_id::text,
   'evidence_refs',refs,'transformation_receipt_id',p_receipt_id::text,'effective_time',iso,'assertion_time',iso,
   'epistemic_status','VERIFIED','payload',payload_json,'provenance',provenance_json);
  INSERT INTO public.universe_events(event_id,event_kind,entity_type,entity_id,continuity_root_id,worldline_id,parent_event_id,
   effective_time,assertion_time,epistemic_status,payload,evidence_refs,provenance,content_hash,lineage_hash)
  VALUES(receipt_event,'OUTCOME','reality_final_loop_verified_general_original_return_v1',p_receipt_id,root_id,tail.worldline_id,
   tail.event_id,now_at,now_at,'VERIFIED',payload_json,refs,provenance_json,
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(payload_json),'UTF8')),'hex'),
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(basis),'UTF8')),'hex'));
  appended:=true;
 END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
 RETURNING event_id INTO run_event;
 IF run_event IS NULL THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_WAKE_DRIFT';END IF;
 RETURN proof||pg_catalog.jsonb_build_object(
  'status',CASE WHEN appended THEN 'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED' ELSE 'EXACT_GENERAL_ORIGINAL_RETURN_ALREADY_PRESENT' END,
  'continuity_return_committed',true,'return_appended',appended,'universe_return_event_id',receipt_event,
  'continuity_root_id',root_id,'new_effect_executed',false,'new_authority_granted',false);
END $exact_return$;
REVOKE ALL ON FUNCTION public.reality_reconcile_exact_general_original_universe_return_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_exact_general_original_universe_return_v1(uuid,uuid,uuid,uuid,text) TO service_role;

-- Read the native engineering settlement from the same current Universe
-- ancestry as other terminal returns. This is not a release or replay grant.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(
 p_owner uuid,p_shift uuid,p_work text,p_source text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $qualification_return$
DECLARE g jsonb; proof jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_owner IS NULL OR p_shift IS NULL
  OR coalesce(p_work,'')!~'^work:[a-f0-9]{32}$' OR coalesce(p_source,'')=''
 THEN RETURN NULL;END IF;
 -- Read the governing envelope without calling the guard: the guard
 -- itself also consumes this typed terminal receipt.
 g:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
  'owner_id',p_owner,'shift_id',p_shift,'read_only',true,'independent_owner_scope_verified',true,'execution_authorized',false),false)
  OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'jobs') j
   WHERE j @> pg_catalog.jsonb_build_object('original_work_id',p_work,'source_ref',p_source,'independent_source_proof_verified',true))<>1
  OR coalesce(g->>'continuity_root_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR coalesce(g->>'continuity_head_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(g->>'revision','')!~'^[1-9][0-9]{0,14}$'
 THEN RETURN NULL;END IF;
 WITH RECURSIVE ancestry AS (
  SELECT u.*,ARRAY[u.event_id] AS seen FROM public.universe_events u
  WHERE u.continuity_root_id=(g->>'continuity_root_id')::uuid
   AND u.lineage_hash=substring(g->>'continuity_head_sha256' from 8)
   AND u.payload @> pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift)
  UNION ALL
  SELECT u.*,a.seen||u.event_id FROM ancestry a JOIN public.universe_events u
   ON u.event_id=a.parent_event_id AND u.continuity_root_id=a.continuity_root_id AND u.worldline_id=a.worldline_id
    AND u.lineage_hash=a.provenance#>>'{continuity_spine,prior_lineage_hash}'
   WHERE u.payload @> pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift)
    AND NOT u.event_id=ANY(a.seen) AND pg_catalog.cardinality(a.seen)<1024
 )
 SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'receipt_kind','INDEPENDENT_GENERAL_ORIGINAL_FINAL_RECEIPT',
  'owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
  'continuity_root_id',g->>'continuity_root_id','continuity_head_sha256',g->>'continuity_head_sha256',
  'continuity_revision',(g->>'revision')::bigint,'universe_return_event_id',u.event_id,
  'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
  'source_proof_sha256',f.source_proof_sha256,
  'return_lineage_sha256','sha256:'||u.lineage_hash,'return_content_sha256','sha256:'||u.content_hash,
  'next_action','RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY','read_only',true,'execution_authorized',false,
  'replay_authorized',false,'production_changed',false)||
  CASE WHEN learning.anchor IS NOT NULL THEN pg_catalog.jsonb_build_object(
   'verified_experience',u.payload->'verified_experience','verified_experience_anchor',learning.anchor)
  ELSE '{}'::jsonb END)->0 END INTO proof
 FROM ancestry u
 JOIN reality_internal.governed_original_independent_final_receipts_v1 f
  ON f.receipt_id=u.entity_id AND f.owner_id=p_owner AND f.shift_id=p_shift
   AND f.original_work_id=p_work AND f.source_ref=p_source AND f.outcome='SUCCEEDED' AND f.production_changed IS FALSE
   AND f.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.governed_original_install_reviews_v1 r
  ON r.original_work_id=f.original_work_id AND r.shift_id=f.shift_id AND r.owner_id=f.owner_id
   AND r.source_ref=f.source_ref AND r.source_proof_sha256=f.source_proof_sha256
   AND r.attempt_id=f.attempt_id AND r.approval_receipt_id=f.approval_receipt_id
   AND r.original_final_receipt_id=f.receipt_id AND r.phase='ORIGINAL_SETTLED'
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.original_work_id=f.original_work_id AND j.owner_id=f.owner_id AND j.shift_id=f.shift_id
   AND j.original_settlement_receipt_ref='supabase:governed_original_independent_final_receipts_v1:'||f.receipt_id::text
 LEFT JOIN LATERAL (
  SELECT pg_catalog.jsonb_build_object(
   'schema','reality-verified-experience-anchor-v1','owner_id',p_owner,'shift_id',p_shift,
   'original_work_id',p_work,'source_ref',p_source,'source_outcome_event_id',origin.event_id,
   'parent_settlement_receipt_id',f.receipt_id,'independent_verifier_worker_run_id',v.run_id,
   'return_event_id',u.event_id,'parent_event_id',u.parent_event_id,'continuity_root_id',u.continuity_root_id,
   'worldline_id',u.worldline_id,'content_sha256','sha256:'||u.content_hash,'lineage_sha256','sha256:'||u.lineage_hash,
   'prior_lineage_sha256','sha256:'||origin.lineage_hash,'stored_learning',u.payload->'learning_chain',
   'assertion_time',pg_catalog.to_char(u.assertion_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'effective_time',pg_catalog.to_char(u.effective_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'read_only',true,'execution_authorized',false,'policy_mutation_authorized',false) anchor
  FROM ancestry origin
  JOIN reality_internal.signed_worker_actual_runs_v1 v ON v.run_id::text=origin.payload#>>'{independent_settlement_observation,worker_run_id}'
   AND v.status='COMPLETED' AND v.finished_at>=u.assertion_time
  WHERE origin.event_id=u.parent_event_id AND origin.entity_type='reality_exact_general_original_independent_source_outcome_v1'
   AND origin.event_kind='OUTCOME' AND origin.epistemic_status='VERIFIED'
   AND origin.payload @> pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
    'attempt_id',f.attempt_id,'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
    'installed_commit_sha',f.installed_commit_sha,'source_blob_sha',f.installed_source_blob_sha,'independent_outcome_verified',true)
   AND origin.payload#>>'{install_observation,worker_run_id}'<>v.run_id::text
   AND origin.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    public.reality_continuity_canonical_json_v1(origin.payload),'UTF8')),'hex')
   AND u.payload->'verified_experience' @> pg_catalog.jsonb_build_object(
    'owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
    'source_outcome_event_id',origin.event_id,'parent_settlement_receipt_id',f.receipt_id,'independent_verifier_worker_run_id',v.run_id)
   AND CASE WHEN pg_catalog.to_regprocedure('reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text)') IS NOT NULL
     AND u.payload ? 'learning_chain' THEN u.payload->'learning_chain'=reality_internal.build_verified_settlement_learning_v1(
     u.payload->'verified_experience',u.event_id,u.continuity_root_id,u.worldline_id,origin.lineage_hash) ELSE false END
 ) learning ON true
 WHERE u.entity_type='reality_final_loop_verified_general_original_return_v1'
  AND u.event_kind='OUTCOME' AND u.epistemic_status='VERIFIED'
  AND u.payload @> pg_catalog.jsonb_build_object('original_work_id',p_work,'source_ref',p_source,
   'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,'installed_commit_sha',f.installed_commit_sha,
   'independent_outcome_verified',true,'original_job_completed',true,'new_authority_granted',false,
   'effect_executed_by_this_return',false,'production_changed',false)
  AND u.provenance#>>'{continuity_spine,transformation_receipt_id}'=f.receipt_id::text
  AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
  AND u.lineage_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(pg_catalog.jsonb_build_object(
    'spine_version','reality-continuity-spine-v2.1','continuity_root_id',u.continuity_root_id::text,
    'worldline_id',u.worldline_id::text,'parent_event_id',u.parent_event_id,
    'prior_lineage_hash',u.provenance#>>'{continuity_spine,prior_lineage_hash}','stage','OUTCOME','entity_id',f.receipt_id::text,
    'evidence_refs',u.evidence_refs,'transformation_receipt_id',f.receipt_id::text,
    'effective_time',pg_catalog.to_char(u.effective_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'assertion_time',pg_catalog.to_char(u.assertion_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'epistemic_status','VERIFIED','payload',u.payload,'provenance',u.provenance
   )),'UTF8')),'hex');
 RETURN proof;
END $qualification_return$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text) TO service_role;


-- Re-observe a settled result on the current canonical worldline before
-- the original signed worker can acknowledge its wake as complete.
-- This calls the same read-only receipt verifier used by the qualifier.
CREATE OR REPLACE FUNCTION public.reality_read_signed_original_worker_continuity_return_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_id uuid,p_receipt_sha256 text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $worker_continuity_return$
DECLARE e record; verified jsonb;
BEGIN
 IF current_user<>'service_role' OR p_receipt_id IS NULL OR coalesce(p_receipt_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL;END IF;
 SELECT ev.*,a.runtime_scope INTO STRICT e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id=p_worker_run_id AND w.worker_lease_id=p_lease_id
  AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND 'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l
  ON l.claim_id=p_lease_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.statement_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 r
  ON r.run_id=w.worker_run_id AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_worker_release_approvals_v1 a
  ON a.claim_id=w.release_claim_id AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id
  AND a.release_sha=w.running_release_sha AND a.state='CLAIMED_ONCE' AND a.capability_key=ev.signal_next_action
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 WHERE ev.event_id=p_event_id AND ev.governed_wake_worker_run_id=r.run_id AND ev.state='SHADOW_OBSERVED'
  AND ev.signal_next_action='VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('exact_original_delivery_stage','SETTLE',
   'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
   'continuity_revision',ev.continuity_revision,'continuity_head_sha256',ev.continuity_head_sha256)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.claim_id<>a.claim_id
    AND newer.provider_alias_observed_at>=a.provider_alias_observed_at);
 verified:=reality_internal.read_exact_general_original_return_for_qualification_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref);
 IF NOT coalesce(verified @> pg_catalog.jsonb_build_object('status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'final_receipt_id',p_receipt_id,'final_receipt_sha256',p_receipt_sha256,'continuity_root_id',e.runtime_scope->>'continuity_root_id',
  'execution_authorized',false,'replay_authorized',false),false)
  OR (verified->>'continuity_revision')::bigint<e.continuity_revision
  OR ((verified->>'continuity_revision')::bigint=e.continuity_revision
   AND verified->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256)
 THEN RETURN NULL;END IF;
 RETURN verified||pg_catalog.jsonb_build_object('worker_event_id',p_event_id,'worker_run_id',p_worker_run_id);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $worker_continuity_return$;
REVOKE ALL ON FUNCTION public.reality_read_signed_original_worker_continuity_return_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_signed_original_worker_continuity_return_v1(uuid,uuid,uuid,uuid,text) TO service_role;

-- Only for disposable PostgreSQL. Same owner, shift, and original work as
-- the exact install/settle fixture. The provider inputs are seeded test data.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN independent_isolation_proof_sha256 text, ADD COLUMN release_ref text;
CREATE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(p_shift uuid)
RETURNS jsonb LANGUAGE sql AS $$ SELECT current_setting('reality.fixture_diagnostic_scope',true)::jsonb
 WHERE current_setting('reality.fixture_diagnostic_scope',true)::jsonb->>'shift_id'=p_shift::text $$;
-- The exact definition from the isolate is inserted here by the builder.

CREATE OR REPLACE FUNCTION reality_internal.read_qualifier_diagnostic_release_v1(p_release_claim uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; d jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_release_claim IS NULL THEN RETURN NULL;END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.claim_id=p_release_claim AND r.state='CLAIMED_ONCE'
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.runtime_scope->>'diagnostic_only'='true'
  AND r.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND r.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND r.release_sha~'^[a-f0-9]{40}$'
  AND r.runtime_scope->>'release_sha'=r.release_sha
  AND r.runtime_scope->>'release_ref'=r.release_ref
  AND r.runtime_scope->>'owner_id'=r.owner_id::text
  AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND r.runtime_scope->>'capability_key'=r.capability_key
  AND r.scheduled_alias=r.runtime_scope->>'scheduled_alias'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
  AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
  AND r.runtime_scope->>'runtime_same_shift_verified'='true'
  AND r.runtime_scope->>'independent_qualification_branch_verified'='true'
  AND r.runtime_scope->>'independent_gateway_ci_verified'='true'
  AND r.runtime_scope->>'child_execution_enabled'='false'
  AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'plan_fingerprint',a.runtime_scope->>'plan_fingerprint','continuity_root_id',a.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',a.runtime_scope->'continuity_revision',
  'qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 THEN RETURN NULL;END IF;
 IF d->>'pinned_builder_triage_event_id' IS DISTINCT FROM a.runtime_scope->>'pinned_builder_triage_event_id'
  OR d->>'pinned_builder_investigation_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'pinned_builder_investigation_receipt_sha256'
  OR ((d ? 'pinned_builder_triage_event_id') AND a.runtime_scope->>'diagnostic_review_continuation_v1' IS DISTINCT FROM 'true')
 THEN RETURN NULL;END IF;
 RETURN d||pg_catalog.jsonb_build_object('release_claim_id',a.claim_id,'release_sha',a.release_sha,'release_ref',a.release_ref);
END $function$
;

DO $grants$ BEGIN
 IF has_function_privilege('authenticated','public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'CUSTOMER_ROLE_CAN_CLAIM_INSTALL';END IF;
END $grants$;

ALTER TABLE reality_internal.governed_signed_worker_release_wakes_v1
 ADD COLUMN operating_lane text NOT NULL DEFAULT 'NORMAL_SIGNED_SHIFT';
CREATE TABLE reality_internal.fixture_settlement_handoff_log(kind text NOT NULL,shift_id uuid);
GRANT SELECT ON reality_internal.fixture_settlement_handoff_log TO service_role;
-- Only observe the qualifier and notifier boundaries in this fixture.
-- The real lease trigger and exact terminal proof reader are loaded unchanged.
CREATE FUNCTION reality_internal.reconcile_current_qualification_proofs_v1(p_shift uuid)
 RETURNS void LANGUAGE sql AS 'INSERT INTO reality_internal.fixture_settlement_handoff_log VALUES (''qualified_input'',p_shift)';
CREATE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift uuid)
 RETURNS void LANGUAGE sql AS 'INSERT INTO reality_internal.fixture_settlement_handoff_log VALUES (''wake_scan'',p_shift)';
CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE ledger_stage jsonb; demand record;
BEGIN
 -- Reuse the existing governed qualifier on receipt of a saved continuation.
 -- This is not a second executor, a direct HTTP wake, or an authority grant.
 IF TG_TABLE_NAME='owner_chat_existing_shift_wakes_v1' THEN
  BEGIN
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'CHAT_CONTINUATION_QUALIFICATION_PENDING_DURABLE_INTENT_RETAINED';
  END;
  RETURN NEW;
 END IF;
 IF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_requested_at=pg_catalog.clock_timestamp() WHERE shift_id=NEW.shift_id;
 ELSIF TG_TABLE_NAME='final_loop_resume_events_v1' THEN
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_requested_at=pg_catalog.clock_timestamp() WHERE event_id=NEW.event_id;
 END IF;
 -- Notification failures must not roll back durable authorization or evidence.
 BEGIN
  IF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
   -- A verified release observation is a concrete proof demand. Recompute the
   -- existing source inventory for this shift before either continuation path.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   IF NEW.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' THEN
    ledger_stage:=public.reality_stage_final_loop_ledger_return_v1(NEW.shift_id,NEW.claim_id);
   END IF;
   -- The qualified evidence-return route takes precedence. Never create an
   -- ordinary continuation alongside the distinct evidence-only event.
   IF coalesce(ledger_stage->>'status','') NOT IN
    ('LEDGER_RETURN_EVENT_STAGED','LEDGER_RETURN_CONDITION_ALREADY_STAGED_NO_REPLAY') THEN
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(NEW.request_id);
   END IF;
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  ELSIF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
   -- A completed signed worker with an unobserved qualifier event is a
   -- proof demand, not permission to rerun that worker or its provider effect.
   -- Recompute for the exact witnessed shift before trying the existing
   -- evidence-only stage. Its verifier independently checks the complete scope.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','WORKER_RESPONSE_PUBLICATION') THEN
    FOR demand IN
     SELECT DISTINCT e.shift_id,a.claim_id
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
      ON w.worker_run_id=NEW.run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     JOIN reality_internal.governed_worker_release_approvals_v1 a
      ON a.claim_id=w.release_claim_id AND a.claim_id=e.release_continuation_claim_id
       AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=w.running_release_sha
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
      AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
      AND e.ledger_return_condition_sha256 IS NULL
      AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND a.state='CLAIMED_ONCE' AND a.provider_alias_observed_at IS NOT NULL
      AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     PERFORM public.reality_stage_final_loop_ledger_return_v1(demand.shift_id,demand.claim_id);
    END LOOP;
   END IF;
   -- A completed independently returned ledger observation is the causal demand
   -- for the next evidence-only investigation under the existing release.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='LEDGER_RETURN_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
     AND reality_internal.read_final_loop_release_successor_scope_v1(a.claim_id) IS NOT NULL;
   END IF;
   -- Only a completed investigation may request a distinct review run.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND (NEW.worker_stage='SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION'
     OR (NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' AND EXISTS(
       SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
        WHERE i.source_evidence->>'worker_run_id'=NEW.run_id::text
         AND i.source_evidence->>'blocker_code'='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED'
         AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'))) THEN
    PERFORM reality_internal.stage_final_loop_independent_investigation_review_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   ELSIF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.stage_final_loop_terminal_technical_evidence_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   END IF;
  ELSIF TG_TABLE_NAME='governed_preview_shift_worker_leases_v1' THEN
   IF NEW.released_at IS NOT NULL AND OLD.released_at IS DISTINCT FROM NEW.released_at THEN
    -- Terminal original learning becomes independently readable after the
    -- settlement worker is attested, not when it initially writes the return.
    -- Reuse the existing proof qualifier before the existing wake notifier.
    -- A returned receipt alone supplies no authority for a subsequent action.
    BEGIN
     IF pg_catalog.to_regprocedure('reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text)') IS NOT NULL THEN
      FOR demand IN
       SELECT DISTINCT ev.shift_id
       FROM reality_internal.governed_signed_worker_release_wakes_v1 w
       JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
       JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=w.worker_run_id
        AND ev.owner_id=w.owner_id AND ev.shift_id=w.shift_id AND ev.release_continuation_claim_id=w.release_claim_id
       JOIN LATERAL reality_internal.read_exact_general_original_return_for_qualification_v1(
        ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref) AS checked(proof) ON true
       WHERE w.worker_lease_id=NEW.claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
        AND 'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'=ANY(w.registered_capabilities)
        AND ev.signal_next_action='VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL' AND ev.state='SHADOW_OBSERVED'
        AND r.status='COMPLETED' AND r.finished_at IS NOT NULL AND r.finished_at<=NEW.released_at
        AND checked.proof @> pg_catalog.jsonb_build_object(
         'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
         'execution_authorized',false,'replay_authorized',false)
        AND checked.proof#>>'{verified_experience,independent_verifier_worker_run_id}'=r.run_id::text
        AND checked.proof#>>'{verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}'~'^[a-f0-9]{64}$'
      LOOP
       PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
      END LOOP;
     END IF;
    EXCEPTION WHEN OTHERS THEN
     RAISE WARNING 'SETTLEMENT_SUCCESSOR_QUALIFICATION_PENDING_DURABLE_LEARNING_RETAINED';
    END;
    BEGIN
     IF pg_catalog.to_regprocedure('reality_internal.recompile_exact_returned_chat_rejection_v1(uuid)') IS NOT NULL THEN
      ledger_stage:=reality_internal.recompile_exact_returned_chat_rejection_v1(NEW.claim_id);
      IF ledger_stage->>'status'='SIGNED_CHAT_RECOVERY_SAME_ORIGINAL_GRAPH_CONSTRAINED_SPEC' THEN
       PERFORM reality_internal.reconcile_current_qualification_proofs_v1((ledger_stage->>'shift_id')::uuid);
      END IF;
     END IF;
    EXCEPTION WHEN OTHERS THEN
     RAISE WARNING 'CHAT_REJECTION_SUCCESSOR_QUALIFICATION_PENDING_VERDICT_RETAINED';
    END;
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL);
   END IF;
  ELSE
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED';
 END;
 RETURN NEW;
END $function$;
CREATE TRIGGER fixture_exact_settlement_release AFTER UPDATE OF released_at
 ON reality_internal.governed_preview_shift_worker_leases_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();

SET LOCAL ROLE service_role;
DO $template_acl$ BEGIN

    IF pg_catalog.has_function_privilege('service_role','public.reality_claim_general_original_install_v1(text)','EXECUTE')
       OR pg_catalog.has_function_privilege('authenticated','public.reality_claim_general_original_install_v1(text)','EXECUTE')
       OR pg_catalog.has_function_privilege('anon','public.reality_claim_general_original_install_v1(text)','EXECUTE')
       OR NOT pg_catalog.has_function_privilege('service_role','public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid)','EXECUTE')
       OR pg_catalog.has_function_privilege('authenticated','public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid)','EXECUTE')
       OR pg_catalog.has_function_privilege('anon','public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid)','EXECUTE')
    THEN RAISE EXCEPTION 'LEGACY_OR_EXACT_FUNCTION_EXECUTE_ROLE_MISMATCH: public.reality_claim_general_original_install_v1'; END IF;
    

    IF pg_catalog.has_function_privilege('service_role','public.reality_read_general_original_install_scope_v1()','EXECUTE')
       OR pg_catalog.has_function_privilege('authenticated','public.reality_read_general_original_install_scope_v1()','EXECUTE')
       OR pg_catalog.has_function_privilege('anon','public.reality_read_general_original_install_scope_v1()','EXECUTE')
       OR NOT pg_catalog.has_function_privilege('service_role','public.reality_read_general_original_install_scope_v1(uuid,uuid,uuid)','EXECUTE')
       OR pg_catalog.has_function_privilege('authenticated','public.reality_read_general_original_install_scope_v1(uuid,uuid,uuid)','EXECUTE')
       OR pg_catalog.has_function_privilege('anon','public.reality_read_general_original_install_scope_v1(uuid,uuid,uuid)','EXECUTE')
    THEN RAISE EXCEPTION 'LEGACY_OR_EXACT_FUNCTION_EXECUTE_ROLE_MISMATCH: public.reality_read_general_original_install_scope_v1'; END IF;
    

    IF pg_catalog.has_function_privilege('service_role','public.reality_read_general_original_postinstall_scope_v1()','EXECUTE')
       OR pg_catalog.has_function_privilege('authenticated','public.reality_read_general_original_postinstall_scope_v1()','EXECUTE')
       OR pg_catalog.has_function_privilege('anon','public.reality_read_general_original_postinstall_scope_v1()','EXECUTE')
       OR NOT pg_catalog.has_function_privilege('service_role','public.reality_read_general_original_postinstall_scope_v1(uuid,uuid,uuid)','EXECUTE')
       OR pg_catalog.has_function_privilege('authenticated','public.reality_read_general_original_postinstall_scope_v1(uuid,uuid,uuid)','EXECUTE')
       OR pg_catalog.has_function_privilege('anon','public.reality_read_general_original_postinstall_scope_v1(uuid,uuid,uuid)','EXECUTE')
    THEN RAISE EXCEPTION 'LEGACY_OR_EXACT_FUNCTION_EXECUTE_ROLE_MISMATCH: public.reality_read_general_original_postinstall_scope_v1'; END IF;
    
RAISE WARNING 'LEGACY_INSTALL_TEMPLATES_NOT_CALLABLE_EXACT_OVERLOADS_SERVICE_ONLY';
END $template_acl$;

RESET ROLE;
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN request_id uuid, ADD COLUMN proposal_fingerprint text,
 ADD COLUMN approved_at timestamptz, ADD COLUMN activation_dispatch jsonb;
ALTER TABLE reality_internal.final_loop_resume_events_v1 DROP CONSTRAINT final_loop_resume_events_v1_signal_kind_check;
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(incident_id uuid,owner_id uuid,shift_id uuid,
 evidence_sha256 text,source_evidence jsonb,investigation_receipt_sha256 text);
CREATE TABLE reality_internal.riley_same_original_recovery_attempts_v2(attempt_id uuid,owner_id uuid,shift_id uuid,
 original_work_id text,source_ref text,private_maintenance_id uuid,proposed_source_sha256 text,candidate_staged_commit_sha text,
 phase text,ci_conclusion text,ci_verified_at timestamptz,ci_run_id bigint,claimed_at timestamptz);
CREATE TABLE reality_internal.riley_same_original_frozen_ci_attestations_v1(attempt_id uuid,original_work_id text,
 candidate_commit_sha text,independent_run_id bigint,independent_run_conclusion text);
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(incident_id uuid,owner_id uuid,origin_shift_id uuid,
 original_customer_work_id text,source_ref text,investigation_receipt_sha256 text,independent_review_receipt_sha256 text);
CREATE TABLE reality_internal.shift_continuity_independent_reviews_v1(incident_id uuid,owner_id uuid,shift_id uuid,
 original_work_id text,source_ref text,receipt_sha256 text,investigation_receipt_sha256 text,
 status text,completed_at timestamptz,independent_verdict jsonb,review_event_id uuid,worker_run_id uuid);
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
-- A first investigation is not a retry of an earlier install. Close its
-- queue parent only if the observed terminal correction descends from this
-- exact review, maintenance incident, tested attempt, and approved install.
CREATE OR REPLACE FUNCTION reality_internal.read_isolate_corrected_original_return_v1(p_original_request uuid)
RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $done$
DECLARE p record; terminal jsonb; final_digest text;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR p_original_request IS NULL THEN RETURN NULL;END IF;
 SELECT a.owner_id,a.shift_id,a.runtime_scope AS scope,i.incident_id,i.investigation_receipt_sha256
 INTO STRICT p
 FROM reality_internal.governed_worker_release_approvals_v1 a
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
  AND i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
  AND i.source_evidence->>'original_work_id'=a.runtime_scope->>'original_work_id'
  AND i.source_evidence->>'source_ref'=a.runtime_scope->>'source_ref'
 JOIN reality_internal.final_loop_resume_events_v1 e ON e.event_id::text=a.runtime_scope->>'event_id'
  AND e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=a.runtime_scope->>'original_work_id'
  AND e.source_ref=a.runtime_scope->>'source_ref' AND e.release_continuation_claim_id=a.claim_id
  AND e.state='SHADOW_OBSERVED' AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
  AND e.source_receipt_sha256=i.evidence_sha256
 WHERE a.request_id=p_original_request AND a.state='CLAIMED_ONCE'
  AND a.runtime_scope @> '{"authority_lane":"ISOLATED_EXACT_DIAGNOSTIC","attempt_kind":"INITIAL_DIAGNOSTIC",
    "runtime_database_project_ref":"txqgqqievsttobujcsli","target_environment":"ISOLATED_PREVIEW",
    "replay_authorized":false,"execution_authorized":false,"production_changed":false}'::jsonb;
 terminal:=reality_internal.read_exact_general_original_return_for_qualification_v1(p.owner_id,p.shift_id,
  p.scope->>'original_work_id',p.scope->>'source_ref');
 IF NOT coalesce(terminal @> pg_catalog.jsonb_build_object(
  'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION','owner_id',p.owner_id,'shift_id',p.shift_id,
  'original_work_id',p.scope->>'original_work_id','source_ref',p.scope->>'source_ref','read_only',true,
  'execution_authorized',false,'replay_authorized',false,'production_changed',false),false)
  OR NOT coalesce(terminal->'verified_experience_anchor' @> pg_catalog.jsonb_build_object(
   'owner_id',p.owner_id,'shift_id',p.shift_id,'original_work_id',p.scope->>'original_work_id',
   'source_ref',p.scope->>'source_ref','parent_settlement_receipt_id',terminal->>'final_receipt_id',
   'return_event_id',terminal->>'universe_return_event_id','read_only',true,'execution_authorized',false),false)
  OR coalesce(terminal#>>'{verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}','')!~'^[a-f0-9]{64}$'
 THEN RETURN NULL;END IF;
 SELECT f.final_evidence_sha256 INTO STRICT final_digest
 FROM reality_internal.governed_original_independent_final_receipts_v1 f
 JOIN reality_internal.governed_original_install_reviews_v1 install ON install.owner_id=f.owner_id AND install.shift_id=f.shift_id
  AND install.original_work_id=f.original_work_id AND install.source_ref=f.source_ref
  AND install.attempt_id=f.attempt_id AND install.approval_receipt_id=f.approval_receipt_id
  AND install.original_final_receipt_id=f.receipt_id AND install.phase='ORIGINAL_SETTLED'
 JOIN reality_internal.riley_same_original_recovery_attempts_v2 attempt ON attempt.attempt_id=f.attempt_id
  AND attempt.owner_id=f.owner_id AND attempt.shift_id=f.shift_id AND attempt.original_work_id=f.original_work_id
  AND attempt.source_ref=f.source_ref AND attempt.private_maintenance_id=p.incident_id
  AND attempt.proposed_source_sha256=f.candidate_artifact_sha256 AND attempt.candidate_staged_commit_sha=f.candidate_commit_sha
  AND attempt.phase='CI_PASSED' AND attempt.ci_conclusion='success' AND attempt.ci_verified_at IS NOT NULL
  AND attempt.ci_run_id=f.frozen_candidate_run_id AND attempt.ci_run_id=install.independent_frozen_run_id
 JOIN reality_internal.riley_same_original_frozen_ci_attestations_v1 ci ON ci.attempt_id=attempt.attempt_id
  AND ci.original_work_id=f.original_work_id AND ci.candidate_commit_sha=f.candidate_commit_sha
  AND ci.independent_run_id=attempt.ci_run_id AND ci.independent_run_conclusion='success'
 JOIN reality_internal.owner_internal_maintenance_jobs_v1 maintenance ON maintenance.incident_id=attempt.private_maintenance_id
  AND maintenance.owner_id=f.owner_id AND maintenance.origin_shift_id=f.shift_id AND maintenance.original_customer_work_id=f.original_work_id
  AND maintenance.source_ref=f.source_ref AND maintenance.investigation_receipt_sha256=p.investigation_receipt_sha256
 JOIN reality_internal.shift_continuity_independent_reviews_v1 review ON review.incident_id=maintenance.incident_id
  AND review.owner_id=f.owner_id AND review.shift_id=f.shift_id AND review.original_work_id=f.original_work_id
  AND review.source_ref=f.source_ref AND review.receipt_sha256=maintenance.independent_review_receipt_sha256
  AND review.investigation_receipt_sha256=p.investigation_receipt_sha256 AND review.status='SOURCE_MATCHED_NEEDS_FROZEN_TEST'
  AND review.completed_at<=attempt.claimed_at AND review.receipt_sha256='sha256:'||pg_catalog.encode(
    pg_catalog.sha256(pg_catalog.convert_to(review.independent_verdict::text,'UTF8')),'hex')
 JOIN reality_internal.final_loop_resume_events_v1 rv ON rv.event_id=review.review_event_id
  AND rv.owner_id=review.owner_id AND rv.shift_id=review.shift_id AND rv.original_work_id=review.original_work_id
  AND rv.source_ref=review.source_ref AND rv.state='SHADOW_OBSERVED' AND rv.governed_wake_worker_run_id=review.worker_run_id
 JOIN reality_internal.governed_worker_release_approvals_v1 rr ON rr.claim_id=rv.release_continuation_claim_id
  AND rr.owner_id=rv.owner_id AND rr.shift_id=rv.shift_id AND rr.state='CLAIMED_ONCE'
  AND rr.runtime_scope @> pg_catalog.jsonb_build_object('authority_lane','ISOLATED_EXACT_INDEPENDENT_REVIEW',
   'investigation_request_id',p_original_request,'event_id',rv.event_id,'target_deployment_id',p.scope->>'target_deployment_id',
   'runtime_database_project_ref','txqgqqievsttobujcsli')
 WHERE f.receipt_id::text=terminal->>'final_receipt_id' AND f.final_evidence_sha256=terminal->>'final_receipt_sha256'
  AND f.owner_id=p.owner_id AND f.shift_id=p.shift_id AND f.original_work_id=p.scope->>'original_work_id'
  AND f.source_ref=p.scope->>'source_ref' AND f.outcome='SUCCEEDED' AND f.production_changed IS FALSE;
 RETURN final_digest;
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $done$;
REVOKE ALL ON FUNCTION reality_internal.read_isolate_corrected_original_return_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_isolate_corrected_original_return_v1(uuid) TO service_role;

-- Read-only PostgREST port for the existing authenticated queue callback.
-- Does not deliver, claim or approve work. The signed claim repeats checks.
CREATE OR REPLACE FUNCTION public.reality_read_isolate_diagnostic_approval_delivery_v1(
 p_owner_id uuid,p_shift_id uuid,p_request_id uuid,p_proposal_fingerprint text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $read$
DECLARE a reality_internal.governed_worker_release_approvals_v1%ROWTYPE;
 s jsonb; base jsonb; stamp timestamptz:=pg_catalog.clock_timestamp(); current_attempt text; independent jsonb; terminal jsonb; final_id uuid; continuation text;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR coalesce(p_proposal_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT r.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.request_id=p_request_id
  AND r.proposal_fingerprint=p_proposal_fingerprint
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.runtime_scope @> '{"target_environment":"ISOLATED_PREVIEW","authority_lane":"ISOLATED_EXACT_DIAGNOSTIC",
     "runtime_database_project_ref":"txqgqqievsttobujcsli","diagnostic_only":true,"execution_authorized":false,
     "installation_authorized":false,"replay_authorized":false,"production_changed":false}'::jsonb;
 s:=a.runtime_scope;
 base:=pg_catalog.jsonb_build_object('owner_id',a.owner_id,'shift_id',a.shift_id,'request_id',a.request_id,
  'proposal_fingerprint',a.proposal_fingerprint,'attempt_kind',s->>'attempt_kind','execution_authorized',false,'installation_authorized',false,
  'production_changed',false);
 -- A claim witness stays readable after its authority expires; it cannot
 -- become a second effect or report a finished original.
 IF a.state='CLAIMED_ONCE' AND a.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND a.claim_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.event_id::text=s->>'event_id' AND e.release_continuation_claim_id=a.claim_id
     AND e.governed_wake_worker_run_id IS NOT NULL AND e.owner_id=a.owner_id AND e.shift_id=a.shift_id
     AND e.original_work_id=s->>'original_work_id' AND e.source_ref=s->>'source_ref'
     AND e.previous_receipt_sha256=CASE WHEN s->>'attempt_kind'='INITIAL_DIAGNOSTIC'
       THEN s->>'qualifier_receipt_sha256' ELSE a.approval_receipt_sha256 END
     AND e.source_receipt_sha256=CASE WHEN s->>'attempt_kind'='INITIAL_DIAGNOSTIC'
       THEN s->>'diagnostic_evidence_sha256' ELSE s->>'attempt_evidence_sha256' END)
 THEN
  independent:=a.activation_dispatch->'isolated_independent_source_effect';
  IF a.activation_dispatch#>>'{isolated_diagnostic_claim_checkpoint,receipt_sha256}'~'^sha256:[a-f0-9]{64}$'
   AND coalesce(independent @> pg_catalog.jsonb_build_object(
    'schema','reality-isolate-independent-source-effect-observation-v1','request_id',a.request_id,'claim_id',a.claim_id,
    'checkpoint_sha256',a.activation_dispatch#>>'{isolated_diagnostic_claim_checkpoint,receipt_sha256}',
    'original_work_id',s->>'original_work_id','execution_authorized',false,'replay_authorized',false,'production_changed',false),false)
   AND independent->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    (independent-'receipt_sha256')::text,'UTF8')),'hex')
  THEN
   -- Once the owner-scoped trusted reader observes the terminal Universe
   -- return for this exact prior install attempt, the parent has no work
   -- left to redo. A different attempt's successful receipt is not ours.
   terminal:=reality_internal.read_exact_general_original_return_for_qualification_v1(a.owner_id,a.shift_id,
    s->>'original_work_id',s->>'source_ref');
   IF coalesce(terminal @> pg_catalog.jsonb_build_object(
    'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION','owner_id',a.owner_id,'shift_id',a.shift_id,
    'original_work_id',s->>'original_work_id','source_ref',s->>'source_ref','read_only',true,'execution_authorized',false,
    'replay_authorized',false,'production_changed',false),false)
    AND coalesce(terminal->'verified_experience_anchor' @> pg_catalog.jsonb_build_object(
     'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',s->>'original_work_id',
     'source_ref',s->>'source_ref','parent_settlement_receipt_id',terminal->>'final_receipt_id',
     'return_event_id',terminal->>'universe_return_event_id','read_only',true,'execution_authorized',false),false)
    AND terminal#>>'{verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}'~'^[a-f0-9]{64}$'
    AND terminal->>'final_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND terminal->>'universe_return_event_id'~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
   THEN
    SELECT r.receipt_id INTO final_id FROM reality_internal.governed_original_independent_final_receipts_v1 r
     WHERE r.receipt_id::text=terminal->>'final_receipt_id' AND r.final_evidence_sha256=terminal->>'final_receipt_sha256'
      AND r.owner_id=a.owner_id AND r.shift_id=a.shift_id AND r.original_work_id=s->>'original_work_id'
      AND r.source_ref=s->>'source_ref' AND r.attempt_id::text=independent->>'attempt_id'
      AND r.approval_receipt_id::text=independent->>'approval_receipt_id'
      AND r.installed_commit_sha=independent->>'observed_commit_sha'
      AND r.installed_source_blob_sha=independent->>'source_blob_sha'
      AND r.outcome='SUCCEEDED' AND r.production_changed IS FALSE;
    IF final_id IS NOT NULL THEN continuation:=terminal->>'final_receipt_sha256'; END IF;
   END IF;
  END IF;
  IF s->>'attempt_kind'='INITIAL_DIAGNOSTIC' THEN
   continuation:=reality_internal.read_isolate_corrected_original_return_v1(a.request_id);
  END IF;
  RETURN base||pg_catalog.jsonb_build_object('status','RECOVERY_APPROVAL_WAKE_CLAIMED','event_id',s->>'event_id',
   'approval_receipt_sha256',a.approval_receipt_sha256,'worker_claim_id',a.claim_id,
   'continuation_durable',continuation IS NOT NULL,'continuation_receipt_sha256',continuation,
   'diagnostic_claim_checkpoint_sha256',a.activation_dispatch#>>'{isolated_diagnostic_claim_checkpoint,receipt_sha256}','diagnostic_worker_run_id',a.activation_dispatch#>>'{isolated_diagnostic_claim_checkpoint,worker_run_id}');
 END IF;
 IF a.expires_at<=stamp THEN RETURN base||'{"status":"RECOVERY_APPROVAL_EXPIRED"}'::jsonb; END IF;
 IF NOT EXISTS (
  SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1 w
  JOIN reality_internal.governed_employee_shifts_v1 sh
    ON sh.owner_id=w.owner_id AND sh.shift_id=w.shift_id AND sh.plan_fingerprint=w.plan_fingerprint
  WHERE w.owner_id=a.owner_id AND w.shift_id=a.shift_id AND w.plan_fingerprint=s->>'plan_fingerprint'
   AND w.state='ACTIVE' AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL
   AND sh.planned_start_at<=stamp AND sh.planned_end_at>stamp)
 THEN RETURN base||'{"status":"RECOVERY_APPROVAL_REVOKED"}'::jsonb;END IF;
 current_attempt:=reality_internal.read_current_isolate_diagnostic_attempt_v1(s,a.owner_id,a.shift_id);
 IF current_attempt IS NULL OR current_attempt IS DISTINCT FROM s->>'attempt_evidence_sha256'
 THEN RETURN NULL; END IF;
 IF a.state='PREPARED' AND a.approval_receipt_sha256 IS NULL
 THEN RETURN base||'{"status":"RECOVERY_APPROVAL_PREPARED"}'::jsonb;END IF;
 IF a.state='APPROVED_ONCE' AND a.approved_at IS NOT NULL
  AND a.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND coalesce(s->>'event_id','')~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN base||pg_catalog.jsonb_build_object('status','RECOVERY_APPROVAL_ACTIVE',
  'event_id',s->>'event_id','approval_receipt_sha256',a.approval_receipt_sha256,
  'plan_fingerprint',s->>'plan_fingerprint','wake_nonce',s->>'nonce','release_sha',a.release_sha,
  'deployment_id',s->>'target_deployment_id'); END IF;
 RETURN NULL;
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation OR numeric_value_out_of_range THEN
 RETURN NULL;
END $read$;
REVOKE ALL ON FUNCTION public.reality_read_isolate_diagnostic_approval_delivery_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_isolate_diagnostic_approval_delivery_v1(uuid,uuid,uuid,text) TO service_role;

RESET ROLE;
ALTER TABLE reality_internal.governed_employee_shifts_v1 ADD COLUMN status text NOT NULL DEFAULT 'AWAITING_EXACT_ORIGINAL_WORK';
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1 ADD COLUMN settled_at timestamptz;
CREATE TABLE reality_internal.governed_employee_shift_steps_v1 (
 shift_id uuid,step_index int,source_ref text,proof_sha256 text,state text,source_status text,proof jsonb);
CREATE TABLE reality_internal.genuine_capability_queue_v1 (
 trigger_id uuid PRIMARY KEY,original_work_id text,original_work_event_id uuid,owner_id uuid,conversation_id uuid,
 goal_transition_event_id uuid,gap_event_id uuid,phase text,claim_id uuid,source_ref text);
CREATE TABLE reality_internal.goal_publication_epochs(user_id uuid,conversation_id uuid,last_transition_event_id uuid);
CREATE TABLE reality_internal.genuine_independent_final_receipts_v1(owner_id uuid,original_work_id text);
CREATE TABLE reality_internal.governed_employee_original_claims_v1 (
 shift_id uuid,owner_id uuid,original_work_id text PRIMARY KEY,trigger_id uuid,source_event_id uuid,
 source_ref text,source_proof_sha256 text,claim_id uuid,claim_expires_at timestamptz,phase text DEFAULT 'LEASED_FOR_GOVERNED_EXECUTOR',
 updated_at timestamptz,created_at timestamptz NOT NULL DEFAULT clock_timestamp(),independent_receipt_event_id uuid);
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
-- Native same-shift pickup implementation, exactly as qualified and with no
-- local fake claim or gate response.
CREATE OR REPLACE FUNCTION public.reality_read_shift_capability_wake_v1(p_shift_id uuid, p_original_work_id text, p_trigger_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare v record;v_count integer:=0;v_now timestamptz:=clock_timestamp();
begin
 if current_user<>'service_role' then
  raise exception 'RILEY_WAKE_SERVICE_ROLE_REQUIRED';
 end if;
 if p_shift_id is null or p_trigger_id is null or
    coalesce(p_original_work_id,'') !~ '^work:[a-f0-9]{32}$' then
  return jsonb_build_object('status','NO_ELIGIBLE_SHIFT_CAPABILITY_WAKE');
 end if;
 for v in
  select s.shift_id,q.trigger_id,q.original_work_id,q.gap_event_id,
    t.source_ref,t.proof_sha256
  from reality_internal.governed_employee_shifts_v1 s
  join reality_internal.governed_employee_shift_steps_v1 t
    on t.shift_id=s.shift_id and t.step_index between 2 and 5
  join public.universe_events e
    on e.entity_type='reality_original_source_backed_repair_work'
     and e.epistemic_status='VERIFIED'
     and e.payload->>'owner_id'=s.owner_id::text
     and e.provenance->>'principal_id'=s.owner_id::text
     and e.payload->>'owner_authorized_investigation'='true'
     and e.payload->>'owner_authorized_installation'='false'
     and e.payload->>'original_job_completed'='false'
     and e.payload->>'production_changed'='false'
     and e.payload->>'issue_number'=split_part(t.source_ref,'/issues/',2)
  join reality_internal.genuine_capability_queue_v1 q
    on q.original_work_event_id=e.event_id
     and q.owner_id=s.owner_id
     and q.original_work_id=e.payload->>'original_work_id'
     and q.conversation_id::text=e.provenance->>'conversation_id'
  join reality_internal.goal_publication_epochs epoch
    on epoch.user_id=q.owner_id
     and epoch.conversation_id=q.conversation_id
     and epoch.last_transition_event_id=q.goal_transition_event_id
  join public.universe_events gap
    on gap.event_id=q.gap_event_id and gap.epistemic_status='VERIFIED'
  where s.shift_id=p_shift_id
   and s.status='AWAITING_EXACT_ORIGINAL_WORK'
   and s.closed_at is null and s.authorized_at is not null and s.authorized_at<=v_now
   and s.planned_start_at<=v_now and s.planned_end_at>v_now
   and q.source_ref=t.source_ref
   and q.trigger_id=p_trigger_id
   and q.original_work_id=p_original_work_id
   and q.phase in ('PENDING_FROZEN_REPRODUCTION',
    'EVIDENCE_RECONCILIATION_REQUIRED',
    'FROZEN_REPRODUCED_AWAITING_CANDIDATE')
   and q.claim_id is null
   -- A source-only observation is not enough to allow worker pickup. If this
   -- original is already attributed to another shift, do not rebind it.
   and not exists(select 1 from reality_internal.governed_employee_original_claims_v1 prior
    where prior.original_work_id=q.original_work_id
     and (prior.shift_id is distinct from s.shift_id OR prior.owner_id is distinct from s.owner_id
          OR prior.trigger_id is distinct from q.trigger_id))
   and not exists(select 1 from reality_internal.governed_employee_completion_warrants_v1 w
    where w.shift_id=s.shift_id and (w.owner_id is distinct from s.owner_id OR w.plan_fingerprint is distinct from s.plan_fingerprint
     OR w.state is distinct from 'ACTIVE' OR w.settled_at is not null
     OR not exists(select 1 from jsonb_array_elements(CASE WHEN jsonb_typeof(w.source_scope)='array'
      THEN w.source_scope ELSE '[]'::jsonb END) src WHERE src->>'source_ref'=t.source_ref
      AND src->>'step_index'=t.step_index::text)))
   and t.state='SOURCE_CHECKED' and t.source_status='OPEN_ISSUE'
   and t.source_ref ~
    '^https://github[.]com/maloney2323/Reality/issues/[1-9][0-9]*$'
   and t.proof->>'kind'='GITHUB_SOURCE_READBACK'
   and t.proof->>'source_url'=t.source_ref
   and t.proof->>'provider_status'='OPEN_ISSUE'
   and t.proof->>'provider_checked'='true'
   and t.proof->>'read_only'='true'
   and t.proof->>'production_changed'='false'
   and t.proof_sha256='sha256:'||encode(
     sha256(convert_to(t.proof::text,'UTF8')),'hex')
   and not exists(
    select 1 from reality_internal.genuine_independent_final_receipts_v1 r
    where r.owner_id=q.owner_id
     and r.original_work_id=q.original_work_id)
   and not exists(
    select 1 from public.universe_events settled
    where settled.epistemic_status='VERIFIED'
     and settled.payload->>'owner_id'=s.owner_id::text
     and settled.payload->>'original_work_id'=q.original_work_id
     and settled.payload->>'constitutional_phase'='SETTLED'
     and settled.payload->>'original_job_completed'='true')
 loop
  v_count:=v_count+1;
  if v_count>1 then
   return jsonb_build_object('status','NO_ELIGIBLE_SHIFT_CAPABILITY_WAKE');
  end if;
 end loop;
 if v_count<>1 then
  return jsonb_build_object('status','NO_ELIGIBLE_SHIFT_CAPABILITY_WAKE');
 end if;
 if v.gap_event_id is null then
  return jsonb_build_object('status','NO_ELIGIBLE_SHIFT_CAPABILITY_WAKE');
 end if;
 return jsonb_build_object(
  'status','EXACT_SHIFT_CAPABILITY_WAKE_ELIGIBLE',
  'shift_id',v.shift_id,'original_work_id',v.original_work_id,
  'trigger_id',v.trigger_id,'source_event_id',v.gap_event_id,
  'source_ref',v.source_ref,'source_proof_sha256',v.proof_sha256,
  'existing_job_only',true,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false);
end
$function$;
CREATE OR REPLACE FUNCTION public.reality_claim_exact_shift_original_v1(p_shift_id uuid, p_original_work_id text, p_trigger_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare v_candidate jsonb;v_gate jsonb;v_shift record;v_existing record;
 v_claim uuid:=gen_random_uuid();v_now timestamptz:=clock_timestamp();
begin
 if current_user<>'service_role' then
   raise exception 'SHIFT_ORIGINAL_CLAIM_SERVICE_ROLE_REQUIRED';
 end if;
 if p_shift_id is null or p_trigger_id is null or
    coalesce(p_original_work_id,'') !~ '^work:[a-f0-9]{32}$' then
   return jsonb_build_object('status','EXACT_SHIFT_JOB_CLAIM_DENIED',
    'installation_authorized',false,'production_changed',false);
 end if;
 -- Lock the actual shift before checking the existing queue. A competing
 -- shift claim cannot invent an original work authorization.
 select * into v_shift from reality_internal.governed_employee_shifts_v1
 where shift_id=p_shift_id and status in ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  and planned_start_at<=v_now and planned_end_at>v_now
  and authorized_at is not null and authorized_at<=v_now and closed_at is null
 for update;
 if not found then
  return jsonb_build_object('status','EXACT_SHIFT_JOB_CLAIM_DENIED',
    'installation_authorized',false,'production_changed',false);
 end if;
 -- Serialize with withdrawal of a current completion warrant.
 perform 1 from reality_internal.governed_employee_completion_warrants_v1 w
  where w.shift_id=p_shift_id for share;
 v_gate:=public.reality_read_shift_capability_wake_v1(
   p_shift_id,p_original_work_id,p_trigger_id);
 v_now:=clock_timestamp();
 if v_shift.planned_end_at<=v_now
    or v_gate->>'status' IS DISTINCT FROM 'EXACT_SHIFT_CAPABILITY_WAKE_ELIGIBLE'
    or v_gate->>'shift_id' IS DISTINCT FROM p_shift_id::text
    or v_gate->>'original_work_id' IS DISTINCT FROM p_original_work_id
    or v_gate->>'trigger_id' IS DISTINCT FROM p_trigger_id::text
    or coalesce(v_gate->>'source_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
    or coalesce(v_gate->>'source_ref','') !~ '^https://github[.]com/maloney2323/Reality/issues/[1-9][0-9]*$'
    or coalesce(v_gate->>'source_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$' or
    v_gate->>'existing_job_only' IS DISTINCT FROM 'true' or
    v_gate->>'installation_authorized' IS DISTINCT FROM 'false' or
    v_gate->>'original_job_completed' IS DISTINCT FROM 'false' or
    v_gate->>'production_changed' IS DISTINCT FROM 'false' then
   return jsonb_build_object('status','EXACT_SHIFT_JOB_CLAIM_DENIED',
    'installation_authorized',false,'production_changed',false);
 end if;
 -- Global original-work uniqueness guarantees a different shift cannot
 -- consume the same execution claim, even if a worker restarts.
 insert into reality_internal.governed_employee_original_claims_v1(
    shift_id,owner_id,original_work_id,trigger_id,source_event_id,
    source_ref,source_proof_sha256,claim_id,claim_expires_at)
 values (
    p_shift_id,v_shift.owner_id,p_original_work_id,p_trigger_id,
    (v_gate->>'source_event_id')::uuid,
    v_gate->>'source_ref',v_gate->>'source_proof_sha256',
    v_claim,least(v_shift.planned_end_at,v_now+interval '3 minutes'))
 on conflict do nothing;
 if found then
  return jsonb_build_object('status','EXACT_EXISTING_SHIFT_ORIGINAL_CLAIMED',
   'shift_id',p_shift_id,'original_work_id',p_original_work_id,
   'owner_id',v_shift.owner_id,'trigger_id',p_trigger_id,
   'claim_id',v_claim,'claim_expires_at',least(v_shift.planned_end_at,v_now+interval '3 minutes'),
   'original_execution_completed',false,'owner_installation_authorized',false,
   'production_changed',false);
 end if;
 select * into v_existing from reality_internal.governed_employee_original_claims_v1
 where original_work_id=p_original_work_id AND owner_id=v_shift.owner_id
  AND shift_id=p_shift_id AND trigger_id=p_trigger_id
  AND source_event_id::text=v_gate->>'source_event_id'
  AND source_ref=v_gate->>'source_ref' AND source_proof_sha256=v_gate->>'source_proof_sha256';
 if not found then
  return jsonb_build_object('status','EXACT_SHIFT_JOB_CLAIM_DENIED',
    'installation_authorized',false,'production_changed',false);
 end if;
 return jsonb_build_object(
  'status','ORIGINAL_ALREADY_CLAIMED_NO_AUTOMATIC_REPLAY',
  'shift_id',v_existing.shift_id,'original_work_id',p_original_work_id,
  'existing_phase',v_existing.phase,'claim_id',null,
  'original_execution_completed',false,'owner_installation_authorized',false,
  'production_changed',false);
end
$function$;

CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
 IF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_requested_at=pg_catalog.clock_timestamp() WHERE shift_id=NEW.shift_id;
 ELSIF TG_TABLE_NAME='final_loop_resume_events_v1' THEN
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_requested_at=pg_catalog.clock_timestamp() WHERE event_id=NEW.event_id;
 END IF;
 -- Notification failures must not roll back durable authorization or evidence.
 BEGIN
  IF TG_TABLE_NAME='governed_preview_shift_worker_leases_v1' THEN
   IF NEW.released_at IS NOT NULL AND OLD.released_at IS DISTINCT FROM NEW.released_at THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL);
   END IF;
  ELSE
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED';
 END;
 RETURN NEW;
END $function$;
SELECT set_config('fixture.physical_identity_match','yes',true);
\ir exact-isolated-shift-reconcile-body.sql
SELECT set_config('fixture.physical_identity_match','',true);
SET LOCAL ROLE service_role;
DO $case$
<<exact_fixture>>
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); e uuid:=gen_random_uuid(); run_id uuid:=gen_random_uuid();
 l uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); root uuid:=gen_random_uuid(); ar uuid:=gen_random_uuid(); ar2 uuid:=gen_random_uuid();
 attempt uuid:=gen_random_uuid(); attempt2 uuid:=gen_random_uuid(); receipt uuid;
 install_event uuid; install_run uuid; install_observation jsonb; settle_observation jsonb;
 cfg jsonb; guard jsonb; answer jsonb;
 work text:='work:'||repeat('a',32); other_work text:='work:'||repeat('b',32);
 src text:='https://github.com/maloney2323/Reality/issues/901'; other_src text:='https://github.com/maloney2323/Reality/issues/902';
 digest text:='sha256:'||repeat('c',64); installed_commit text:=repeat('3',40); candidate text:=repeat('2',40); release_sha text:=repeat('1',40);
 action text:='INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'; failed boolean:=false;
BEGIN
 guard:=jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',o,'shift_id',s,
  'continuity_root_id',root,'continuity_head_sha256',digest,'revision',2,
  'jobs',jsonb_build_array(jsonb_build_object('original_work_id',work,'source_ref',src,'independent_source_proof_verified',true)));
 PERFORM set_config('reality.fixture_recovery_guard',guard::text,true);
 PERFORM set_config('reality.fixture_recovery_graph',jsonb_build_object('status','OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
  'owner_id',o,'shift_id',s,'production_changed',false)::text,true);
 cfg:=jsonb_build_object('target_environment','CANONICAL_BENCHMARK_PREVIEW','exact_runtime_database_contract_verified',true,
  'exact_original_delivery_stage','INSTALL','owner_id',o,'shift_id',s,'original_work_id',work,'source_ref',src,
  'source_proof_sha256',digest,'plan_fingerprint',digest,'continuity_root_id',root,'continuity_head_sha256',digest,
  'continuity_revision',2,'delivery_evidence_sha256',digest,'install_approval_receipt_id',ar,
  'attempt_id',attempt,'candidate_commit_sha',candidate,'candidate_artifact_sha256',digest,
  'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,'target_deployment_id','fixture');
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(s,o,digest,now(),null,now()-interval '1 hour',now()+interval '1 hour');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(s,o,digest,'ACTIVE','[]'::jsonb);
 DECLARE
  diagnostic_claim uuid := gen_random_uuid();
  capability text := 'REQUALIFY_EXISTING_CONTINUITY_SOURCE';
  target text := 'fixture-diagnostic-deployment';
  expected jsonb;
  original_db text := 'hvkfreoagbrphwghjajw';
 BEGIN
  expected:=jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
   'owner_id',o,'shift_id',s,'original_work_id',work,'source_ref',src,'plan_fingerprint',digest,
   'continuity_root_id',root,'continuity_head_sha256',digest,'continuity_revision',2,
   'qualifier_receipt_sha256',digest,'diagnostic_incident_id',gen_random_uuid(),'diagnostic_evidence_sha256',digest,
   'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false);
  PERFORM set_config('reality.fixture_diagnostic_scope',expected::text,true);
  INSERT INTO reality_internal.governed_worker_release_approvals_v1(
   claim_id,owner_id,shift_id,release_sha,state,provider_alias_observed_at,claimed_at,capability_key,runtime_scope,
   scheduled_alias,provider_alias_observed_deployment_id,approval_receipt_sha256,independent_isolation_proof_sha256,release_ref)
  VALUES(diagnostic_claim,o,s,release_sha,'CLAIMED_ONCE',clock_timestamp(),now(),capability,
   expected||jsonb_build_object('release_sha',release_sha,'release_ref','fixture-release',
    'capability_key',capability,'scheduled_alias','fixture-diagnostic','target_deployment_id',target,
    'target_environment','ISOLATED_PREVIEW','runtime_database_project_ref','fixture-isolate',
    'runtime_same_shift_verified',true,'independent_qualification_branch_verified',true,
    'independent_gateway_ci_verified',true,'child_execution_enabled',false,'parent_delivery_enabled',false),
   'fixture-diagnostic',target,digest,digest,'fixture-release');
  IF reality_internal.read_qualifier_diagnostic_release_v1(diagnostic_claim) IS NOT NULL
  THEN RAISE EXCEPTION 'ISOLATE_GOT_BENCHMARK_DIAGNOSTIC_AUTHORITY';END IF;
  RAISE WARNING 'INSTALLED_DIAGNOSTIC_READER_REFUSES_ISOLATE_SCOPE';
  -- Validate the negative control: same inputs, except the two bindings.
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||
    jsonb_build_object('target_environment','CANONICAL_BENCHMARK_PREVIEW','runtime_database_project_ref',original_db)
    WHERE claim_id=diagnostic_claim;
  IF NOT coalesce(reality_internal.read_qualifier_diagnostic_release_v1(diagnostic_claim) @> expected,false)
  THEN RAISE EXCEPTION 'DIAGNOSTIC_CONTROL_DID_NOT_ACCEPT_EXACT_FIXTURE';END IF;
  RAISE WARNING 'DIAGNOSTIC_CONTROL_ACCEPTS_SAME_ORIGINAL_AS_READ_ONLY';
  -- Leave no synthetic authority for a later transition, even locally.
  RAISE SQLSTATE 'ZX019' USING MESSAGE='ROLL_BACK_ONLY_DIAGNOSTIC_CONTROL';
 EXCEPTION WHEN SQLSTATE 'ZX019' THEN NULL;
 END;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(c,o,s,release_sha,'CLAIMED_ONCE',now(),now(),action,cfg,'fixture','fixture',digest);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(l,'preview-governed-employee-shift-worker',null,now()+interval '1 minute',now());
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(run_id,'STARTED',null,now());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(run_id,o,s,c,l,release_sha,ARRAY[action],now());
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,owner_id,shift_id,original_work_id,source_ref,state,signal_next_action,
  governed_wake_worker_run_id,release_continuation_claim_id,governed_wake_request_id,governed_wake_queued_at,source_receipt_sha256,
  continuity_head_sha256,continuity_revision,signal_kind,previous_receipt_sha256)
 VALUES(e,o,s,work,src,'SHADOW_PENDING',action,run_id,c,77,now(),digest,digest,2,'QUALIFIER_PROOF_CHANGED',digest);
 INSERT INTO reality_internal.final_loop_resume_conditions_v1(owner_id,shift_id,original_work_id,source_ref,condition_kind,
  continuity_head_sha256,continuity_revision,subscribed_receipt_sha256,next_qualified_action)
 VALUES(o,s,work,src,'QUALIFIER_PROOF_CHANGED',digest,2,digest,action);
 INSERT INTO reality_internal.riley_unattended_repair_originals_v1
 (original_work_id,owner_id,shift_id,issue_url,shift_source_proof_sha256,phase,exact_approval_receipt_ref,installed,production_changed)
 VALUES(work,o,s,src,digest,'CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL','supabase:governed_original_install_approvals_v1:'||ar::text,false,false);
 INSERT INTO reality_internal.governed_original_install_reviews_v1(
  original_work_id,owner_id,shift_id,source_ref,source_proof_sha256,attempt_id,approval_receipt_id,phase,
  candidate_commit_sha,candidate_artifact_sha256,isolated_github_write_verified,preview_auto_deploy_verified,
  same_original_execution_and_settlement_contract_verified,approved_at,expected_installed_blob_sha,exact_install_target_branch)
 VALUES(work,o,s,src,digest,attempt,ar,'OWNER_APPROVED',candidate,digest,true,true,true,now(),installed_commit,'reality/test-isolated'),
  (other_work,o,s,other_src,digest,attempt2,ar2,'OWNER_APPROVED',candidate,digest,true,true,true,now(),installed_commit,'reality/test-other');
 UPDATE reality_internal.governed_original_install_reviews_v1 SET independent_frozen_run_id=22001 WHERE attempt_id=attempt;
 INSERT INTO reality_internal.governed_original_install_approvals_v1(approval_id,owner_id,shift_id,original_work_id,attempt_id,
  candidate_commit_sha,artifact_sha256,expected_installed_blob_sha,isolated_branch)
 VALUES(ar,o,s,work,attempt,candidate,digest,installed_commit,'reality/test-isolated'),
  (ar2,o,s,other_work,attempt2,candidate,digest,installed_commit,'reality/test-other');
 BEGIN
  PERFORM public.reality_claim_general_original_install_v1(candidate,e,run_id,gen_random_uuid());
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
  failed:=true;
 END;
 IF NOT failed THEN RAISE EXCEPTION 'WRONG_LEASE_FENCED_INSTALL';END IF;

 -- Check the genuine gate with only the release environment changed.
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=jsonb_set(runtime_scope,'{target_environment}','"ISOLATED_PREVIEW"') WHERE claim_id=c;
 BEGIN
  PERFORM public.reality_claim_general_original_install_v1(candidate,e,run_id,l);
  RAISE EXCEPTION 'ISOLATE_RELEASE_INCORRECTLY_ACCEPTED_INSTALL';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
 END;
 IF (SELECT phase FROM reality_internal.governed_original_install_reviews_v1 WHERE original_work_id=work) IS DISTINCT FROM 'OWNER_APPROVED'
 OR (SELECT exact_original_effect_observation_v1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e) IS NOT NULL
 THEN RAISE EXCEPTION 'ISOLATE_REJECTION_LEFT_EFFECT_INSTALL';END IF;
 RAISE WARNING 'ISOLATE_SCOPE_REJECTED_WITH_NO_EFFECT_INSTALL';
 -- Restore the original canonical fixture for the positive comparison.
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=jsonb_set(runtime_scope,'{target_environment}','"CANONICAL_BENCHMARK_PREVIEW"') WHERE claim_id=c;

  UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()-interval '1 second' WHERE claim_id=c;
  BEGIN
    PERFORM public.reality_claim_general_original_install_v1(candidate,e,run_id,l);
    RAISE EXCEPTION 'EXPIRED_RELEASE_INCORRECTLY_ACCEPTED_INSTALL';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
  END;
  IF (SELECT phase FROM reality_internal.governed_original_install_reviews_v1 WHERE original_work_id=work) IS DISTINCT FROM 'OWNER_APPROVED'  OR
    (SELECT exact_original_effect_observation_v1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e) IS NOT NULL
    THEN RAISE EXCEPTION 'EXPIRED_RELEASE_LEFT_EFFECT_INSTALL'; END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()+interval '30 minutes' WHERE claim_id=c;
  RAISE WARNING 'EXPIRED_RELEASE_REFUSED_WITH_NO_EFFECT_INSTALL';
  
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET provider_release_proof_sha256=digest, independent_isolation_proof_sha256=digest,
  runtime_scope=runtime_scope||jsonb_build_object('target_environment','ISOLATED_PREVIEW',
  'authority_lane','ISOLATED_EXACT_ORIGINAL_DELIVERY','read_only',false,
  'runtime_database_project_ref','txqgqqievsttobujcsli','release_sha',governed_worker_release_approvals_v1.release_sha,
  'provider_release_proof_sha256',digest,'independent_isolation_proof_sha256',digest)
 WHERE claim_id=c;
 PERFORM set_config('fixture.physical_identity_match','no',true);
 BEGIN
  PERFORM public.reality_claim_general_original_install_v1(candidate,e,run_id,l);
  RAISE EXCEPTION 'WRONG_PHYSICAL_ISOLATE_ACCEPTED_INSTALL';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
 END;
 IF (SELECT phase FROM reality_internal.governed_original_install_reviews_v1 WHERE original_work_id=work) IS DISTINCT FROM 'OWNER_APPROVED' THEN RAISE EXCEPTION 'ISOLATE_DENIAL_LEFT_EFFECT_INSTALL';END IF;
 PERFORM set_config('fixture.physical_identity_match','yes',true);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET independent_isolation_proof_sha256='sha256:'||repeat('f',64) WHERE claim_id=c;
 BEGIN
  PERFORM public.reality_claim_general_original_install_v1(candidate,e,run_id,l);
  RAISE EXCEPTION 'UNVERIFIED_DEPLOYMENT_PROOF_ACCEPTED_INSTALL';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
 END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET independent_isolation_proof_sha256=digest WHERE claim_id=c;
 PERFORM reality_internal.read_exact_general_original_delivery_v1(e,run_id,l,'INSTALL');
 RAISE WARNING 'SIGNED_ISOLATE_INSTALL_GATE_PASSED';
 answer:=public.reality_read_general_original_install_scope_v1(e,run_id,l);
 IF answer->>'original_work_id' IS DISTINCT FROM work OR answer->>'approval_receipt_id' IS DISTINCT FROM ar::text
 THEN RAISE EXCEPTION 'EXACT_READER_SELECTED_OTHER_APPROVAL: %',answer;END IF;
 answer:=public.reality_claim_general_original_install_v1(candidate,e,run_id,l);
 IF answer->>'status' IS DISTINCT FROM 'GENERAL_INSTALL_EXACT_ONCE_OWNER_APPROVED_SOURCE_WRITE_FENCED'
  OR answer->>'original_work_id' IS DISTINCT FROM work
  OR (SELECT phase FROM reality_internal.governed_original_install_reviews_v1 WHERE original_work_id=other_work) IS DISTINCT FROM 'OWNER_APPROVED'
 THEN RAISE EXCEPTION 'EXACT_CLAIM_CHANGED_ANOTHER_ORIGINAL: %',answer;END IF;
 answer:=public.reality_claim_general_original_install_v1(candidate,e,run_id,l);
 IF answer->>'status' IS DISTINCT FROM 'GENERAL_INSTALL_INTENT_ALREADY_FENCED_READBACK_ONLY'
  OR (SELECT phase FROM reality_internal.governed_original_install_reviews_v1 WHERE original_work_id=other_work) IS DISTINCT FROM 'OWNER_APPROVED'
 THEN RAISE EXCEPTION 'REPEATED_SIGNED_INSTALL_CLAIM_GRANTED_PROVIDER_EFFECT: %',answer;END IF;
 -- Installation and settlement are not interchangeable permissions.
 failed:=false;
 BEGIN
  PERFORM public.reality_read_general_original_postinstall_scope_v1(e,run_id,l);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
  failed:=true;
 END;
 IF NOT failed THEN RAISE EXCEPTION 'INSTALL_WAKE_AUTHORIZED_SETTLEMENT';END IF;
 -- Drive the real exact installed-source writer. Re-reading this receipt
 -- cannot reattribute it to a different run or rewrite the observation.
 install_event:=e;install_run:=run_id;
 answer:=public.reality_record_general_original_installed_source_v1(attempt,installed_commit,installed_commit,e,run_id,l);
 SELECT exact_original_effect_observation_v1 INTO install_observation FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=install_event;
 IF NOT coalesce(install_observation @> jsonb_build_object('stage','INSTALLED_SOURCE','worker_run_id',install_run,
  'original_work_id',work,'attempt_id',attempt,'approval_receipt_id',ar,'installed_commit_sha',installed_commit),false)
 THEN RAISE EXCEPTION 'SIGNED_INSTALL_OBSERVATION_MISSING: %',install_observation;END IF;
 PERFORM public.reality_record_general_original_installed_source_v1(attempt,installed_commit,installed_commit,e,run_id,l);
 IF (SELECT exact_original_effect_observation_v1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e)
  IS DISTINCT FROM install_observation THEN RAISE EXCEPTION 'SIGNED_INSTALL_OBSERVATION_REWRITTEN';END IF;
 -- Model a lost installer response: independently read the native durable
 -- installed state before releasing this worker, without claiming it again.
 answer:=public.reality_read_general_original_install_scope_v1(install_event,install_run,l);
 IF NOT coalesce(answer @> jsonb_build_object('status','GENERAL_INSTALL_OWNER_APPROVED_SOURCE_SCOPE',
  'phase','SOURCE_INSTALLED','original_work_id',work,'owner_id',o,'shift_id',s,
  'approval_receipt_id',ar,'attempt_id',attempt,'installed_commit_sha',installed_commit,
  'source_installed',true,'original_job_completed',false,'production_changed',false),false)
 THEN RAISE EXCEPTION 'LOST_INSTALL_REPLY_EXACT_NATIVE_READBACK_MISSING: %',answer;END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 a SET status='COMPLETED',finished_at=clock_timestamp() WHERE a.run_id=install_run;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=l;
 e:=gen_random_uuid();run_id:=gen_random_uuid();l:=gen_random_uuid();c:=gen_random_uuid();
 action:='VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL';
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(c,o,s,release_sha,'CLAIMED_ONCE',
  clock_timestamp(),now(),action,cfg||'{"exact_original_delivery_stage":"SETTLE"}','fixture','fixture',digest);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(l,'preview-governed-employee-shift-worker',null,now()+interval '1 minute',now());
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(run_id,'STARTED',null,clock_timestamp());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(run_id,o,s,c,l,release_sha,ARRAY[action],clock_timestamp());
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,owner_id,shift_id,original_work_id,source_ref,state,signal_next_action,
  governed_wake_worker_run_id,release_continuation_claim_id,governed_wake_request_id,governed_wake_queued_at,source_receipt_sha256,
  continuity_head_sha256,continuity_revision,signal_kind,previous_receipt_sha256)
 VALUES(e,o,s,work,src,'SHADOW_PENDING',action,run_id,c,78,now(),digest,digest,2,'QUALIFIER_PROOF_CHANGED',digest);
 UPDATE reality_internal.final_loop_resume_conditions_v1 SET next_qualified_action=action WHERE original_work_id=work;
 BEGIN
  PERFORM public.reality_record_general_original_independent_settlement_v1(attempt,installed_commit,installed_commit,10001,10001,
   101,102,103,digest,e,run_id,l);
  RAISE EXCEPTION 'EXACT_SETTLEMENT_ACCEPTED_IDENTICAL_PROVIDER_RUNS';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM<>'GENERAL_SETTLEMENT_INDEPENDENT_EVIDENCE_REQUIRED' THEN RAISE;END IF;
 END;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_original_independent_final_receipts_v1 WHERE original_work_id=work)
 OR (SELECT exact_original_effect_observation_v1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e) IS NOT NULL
 THEN RAISE EXCEPTION 'REJECTED_PROVIDER_RUNS_LEFT_SETTLEMENT_EFFECT';END IF;

 -- Check the genuine gate with only the release environment changed.
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=jsonb_set(runtime_scope,'{target_environment}','"ISOLATED_PREVIEW"') WHERE claim_id=c;
 BEGIN
  PERFORM public.reality_record_general_original_independent_settlement_v1(attempt,installed_commit,installed_commit,10001,10002,101,102,103,digest,e,run_id,l);
  RAISE EXCEPTION 'ISOLATE_RELEASE_INCORRECTLY_ACCEPTED_SETTLE';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
 END;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_original_independent_final_receipts_v1 WHERE original_work_id=work)
 OR (SELECT exact_original_effect_observation_v1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e) IS NOT NULL
 THEN RAISE EXCEPTION 'ISOLATE_REJECTION_LEFT_EFFECT_SETTLE';END IF;
 RAISE WARNING 'ISOLATE_SCOPE_REJECTED_WITH_NO_EFFECT_SETTLE';
 -- Restore the original canonical fixture for the positive comparison.
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=jsonb_set(runtime_scope,'{target_environment}','"CANONICAL_BENCHMARK_PREVIEW"') WHERE claim_id=c;

  UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()-interval '1 second' WHERE claim_id=c;
  BEGIN
    PERFORM public.reality_record_general_original_independent_settlement_v1(attempt,installed_commit,installed_commit,10001,10002,101,102,103,digest,e,run_id,l);
    RAISE EXCEPTION 'EXPIRED_RELEASE_INCORRECTLY_ACCEPTED_SETTLE';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
  END;
  IF EXISTS(SELECT 1 FROM reality_internal.governed_original_independent_final_receipts_v1 WHERE original_work_id=work) OR
    (SELECT exact_original_effect_observation_v1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e) IS NOT NULL
    THEN RAISE EXCEPTION 'EXPIRED_RELEASE_LEFT_EFFECT_SETTLE'; END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()+interval '30 minutes' WHERE claim_id=c;
  RAISE WARNING 'EXPIRED_RELEASE_REFUSED_WITH_NO_EFFECT_SETTLE';
  
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET provider_release_proof_sha256=digest, independent_isolation_proof_sha256=digest,
  runtime_scope=runtime_scope||jsonb_build_object('target_environment','ISOLATED_PREVIEW',
  'authority_lane','ISOLATED_EXACT_ORIGINAL_DELIVERY','read_only',false,
  'runtime_database_project_ref','txqgqqievsttobujcsli','release_sha',governed_worker_release_approvals_v1.release_sha,
  'provider_release_proof_sha256',digest,'independent_isolation_proof_sha256',digest)
 WHERE claim_id=c;
 PERFORM set_config('fixture.physical_identity_match','no',true);
 BEGIN
  PERFORM public.reality_record_general_original_independent_settlement_v1(attempt,installed_commit,installed_commit,10001,10002,101,102,103,digest,e,run_id,l);
  RAISE EXCEPTION 'WRONG_PHYSICAL_ISOLATE_ACCEPTED_SETTLE';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
 END;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_original_independent_final_receipts_v1 WHERE original_work_id=work) THEN RAISE EXCEPTION 'ISOLATE_DENIAL_LEFT_EFFECT_SETTLE';END IF;
 PERFORM set_config('fixture.physical_identity_match','yes',true);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET independent_isolation_proof_sha256='sha256:'||repeat('f',64) WHERE claim_id=c;
 BEGIN
  PERFORM public.reality_record_general_original_independent_settlement_v1(attempt,installed_commit,installed_commit,10001,10002,101,102,103,digest,e,run_id,l);
  RAISE EXCEPTION 'UNVERIFIED_DEPLOYMENT_PROOF_ACCEPTED_SETTLE';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
 END;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET independent_isolation_proof_sha256=digest WHERE claim_id=c;
 PERFORM reality_internal.read_exact_general_original_delivery_v1(e,run_id,l,'SETTLE');
 RAISE WARNING 'SIGNED_ISOLATE_SETTLE_GATE_PASSED';
 answer:=public.reality_record_general_original_independent_settlement_v1(attempt,installed_commit,installed_commit,10001,10002,
  101,102,103,digest,e,run_id,l);
 receipt:=(answer->>'final_receipt_id')::uuid;
 SELECT exact_original_effect_observation_v1 INTO settle_observation FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e;
 IF receipt IS NULL OR NOT coalesce(settle_observation @> jsonb_build_object('stage','INDEPENDENT_SETTLEMENT','worker_run_id',run_id,
   'original_work_id',work,'attempt_id',attempt,'approval_receipt_id',ar,'final_receipt_id',receipt,'final_receipt_sha256',digest),false)
  OR settle_observation->>'worker_run_id'=install_observation->>'worker_run_id'
 THEN RAISE EXCEPTION 'INDEPENDENT_SIGNED_SETTLEMENT_OBSERVATION_UNVERIFIED: %',settle_observation;END IF;
 PERFORM public.reality_record_general_original_independent_settlement_v1(attempt,installed_commit,installed_commit,10001,10002,
  101,102,103,digest,e,run_id,l);
 IF (SELECT exact_original_effect_observation_v1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e)
  IS DISTINCT FROM settle_observation THEN RAISE EXCEPTION 'SIGNED_SETTLEMENT_OBSERVATION_REWRITTEN';END IF;
 IF public.reality_read_general_original_postinstall_scope_v1(e,run_id,l)->>'final_receipt_id' IS DISTINCT FROM receipt::text
 THEN RAISE EXCEPTION 'SETTLED_ORIGINAL_NOT_RECOGNIZED';END IF;
 answer:=public.reality_read_exact_general_original_final_receipt_v1(e,run_id,l,receipt,digest);
 IF NOT coalesce(answer @> '{"status":"EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN","continuity_return_committed":false}',false)
  OR public.reality_read_exact_general_original_final_receipt_v1(e,run_id,l,receipt,'sha256:'||repeat('d',64))->>'status'
   IS DISTINCT FROM 'EXACT_GENERAL_FINAL_RECEIPT_CONTINUITY_READBACK_UNVERIFIED'
 THEN RAISE EXCEPTION 'EXACT_RECEIPT_READBACK_REQUIRED: %',answer;END IF;
 INSERT INTO public.universe_events(event_id,event_kind,entity_type,entity_id,continuity_root_id,worldline_id,
  assertion_time,payload,lineage_hash)
 VALUES(gen_random_uuid(),'GOAL','fixture',root,root,root,now(),jsonb_build_object('owner_id',o,'shift_id',s),substring(digest from 8));
 answer:=public.reality_reconcile_exact_general_original_universe_return_v1(e,run_id,l,receipt,digest);
 IF NOT coalesce(answer @> '{"status":"EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED","continuity_return_committed":true,"new_effect_executed":false,"new_authority_granted":false}',false)
  OR (SELECT count(*) FROM public.universe_events WHERE payload->>'final_receipt_id'=receipt::text)<>2
  OR NOT EXISTS(SELECT FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e AND state='SHADOW_OBSERVED')
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_NOT_ATOMIC: %',answer;END IF;
 IF NOT EXISTS(SELECT 1 FROM public.universe_events ret JOIN public.universe_events src_event ON src_event.event_id=ret.parent_event_id
  WHERE ret.event_id=(answer->>'universe_return_event_id')::uuid
   AND src_event.entity_type='reality_exact_general_original_independent_source_outcome_v1'
   AND ret.payload#>>'{verified_experience,source_outcome_event_id}'=src_event.event_id::text
   AND ret.payload#>>'{verified_experience,independent_verifier_worker_run_id}'=run_id::text
   AND ret.payload->'learning_chain'=reality_internal.build_verified_settlement_learning_v1(
    ret.payload->'verified_experience',ret.event_id,root,root,src_event.lineage_hash))
 THEN RAISE EXCEPTION 'GENERAL_SETTLEMENT_AND_LEARNING_ANCHOR_MISSING_OR_UNVERIFIED';END IF;
 failed:=false;
 BEGIN
  PERFORM public.reality_reconcile_exact_general_original_universe_return_v1(e,run_id,l,receipt,digest);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
  failed:=true;
 END;
 IF NOT failed OR (SELECT count(*) FROM public.universe_events WHERE payload->>'final_receipt_id'=receipt::text)<>2
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_REPLAYED';END IF;
 IF reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,src) IS NOT NULL
 THEN RAISE EXCEPTION 'RETURN_NOT_IN_CURRENT_UNIVERSE_ANCESTRY_WAS_USABLE';END IF;
 SELECT guard||jsonb_build_object('continuity_head_sha256','sha256:'||lineage_hash,'revision',4)
 INTO guard FROM public.universe_events WHERE payload->>'final_receipt_id'=receipt::text
 AND entity_type='reality_final_loop_verified_general_original_return_v1';
 PERFORM set_config('reality.fixture_recovery_guard',guard::text,true);
 answer:=reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,src);
 IF NOT coalesce(answer @> jsonb_build_object(
  'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'final_receipt_id',receipt,'final_receipt_sha256',digest,'continuity_revision',4,
  'next_action','RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY','execution_authorized',false,'replay_authorized',false),false)
 THEN RAISE EXCEPTION 'CANONICAL_RETURN_NOT_USABLE_FOR_QUALIFICATION: %',answer;END IF;
 IF reality_internal.read_exact_general_original_return_for_qualification_v1(gen_random_uuid(),s,work,src) IS NOT NULL
  OR reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,other_work,other_src) IS NOT NULL
  OR reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,other_src) IS NOT NULL
 THEN RAISE EXCEPTION 'QUALIFIER_CROSSED_SIGNED_SCOPE';END IF;
 answer:=public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,receipt,digest);
 IF NOT coalesce(answer @> jsonb_build_object('worker_event_id',e,'worker_run_id',run_id,'final_receipt_id',receipt,
  'continuity_revision',4,'read_only',true,'replay_authorized',false),false)
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,gen_random_uuid(),receipt,digest) IS NOT NULL
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,gen_random_uuid(),digest) IS NOT NULL
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,receipt,'sha256:'||repeat('e',64)) IS NOT NULL
 THEN RAISE EXCEPTION 'SIGNED_WORKER_SETTLEMENT_READBACK_BOUNDARY_FAILED: %',answer;END IF;
 IF answer ? 'verified_experience_anchor' THEN RAISE EXCEPTION 'RUN_NOT_ATTESTED_BUT_LEARNING_PUBLISHED';END IF;
 DECLARE next_trigger uuid:=gen_random_uuid(); next_gap uuid:=gen_random_uuid(); next_event uuid:=gen_random_uuid();
  next_goal uuid:=gen_random_uuid(); next_conversation uuid:=gen_random_uuid(); next_proof jsonb;
 BEGIN
  -- Pre-existing eligible work is an input before the first receipt is
  -- returned. The attested settlement does not manufacture or authorize it.
  next_proof:=jsonb_build_object('kind','GITHUB_SOURCE_READBACK','source_url',other_src,
    'provider_status','OPEN_ISSUE','provider_checked',true,'read_only',true,'production_changed',false);
  INSERT INTO reality_internal.governed_employee_shift_steps_v1 VALUES
   (s,3,other_src,'sha256:'||encode(sha256(convert_to(next_proof::text,'UTF8')),'hex'),'SOURCE_CHECKED','OPEN_ISSUE',next_proof);
  INSERT INTO public.universe_events(event_id,entity_type,epistemic_status,payload,provenance)
   VALUES(next_event,'reality_original_source_backed_repair_work','VERIFIED',jsonb_build_object(
    'owner_id',o,'original_work_id',other_work,'issue_number',split_part(other_src,'/issues/',2),
    'owner_authorized_investigation',true,'owner_authorized_installation',false,'original_job_completed',false,
    'production_changed',false),jsonb_build_object('principal_id',o,'conversation_id',next_conversation)),
   (next_gap,'fixture_next_evidence','VERIFIED','{}','{}');
  INSERT INTO reality_internal.goal_publication_epochs VALUES(o,next_conversation,next_goal);
  INSERT INTO reality_internal.genuine_capability_queue_v1 VALUES(next_trigger,other_work,next_event,o,next_conversation,next_goal,
    next_gap,'PENDING_FROZEN_REPRODUCTION',NULL,other_src);
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET source_scope=jsonb_build_array(jsonb_build_object('source_ref',other_src,'step_index',3)) WHERE shift_id=s;
 END;
 INSERT INTO reality_internal.governed_employee_original_claims_v1
 (shift_id,owner_id,original_work_id,trigger_id,source_event_id,source_ref,source_proof_sha256,claim_id,claim_expires_at,phase,created_at)
 VALUES(s,o,work,gen_random_uuid(),gen_random_uuid(),src,digest,gen_random_uuid(),clock_timestamp()+interval '15 minutes',
  'AWAITING_INDEPENDENT_FINAL_SETTLEMENT',now());
 IF public.reality_reconcile_exact_shift_original_receipt_v1(s,work)->>'status' IS DISTINCT FROM 'NO_INDEPENDENT_ORIGINAL_RECEIPT_YET'
 THEN RAISE EXCEPTION 'UNATTESTED_VERIFIER_ADVANCED_SHIFT'; END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
  finished_at=greatest(clock_timestamp(),(SELECT max(assertion_time) FROM public.universe_events WHERE entity_id=receipt))
 WHERE reality_internal.signed_worker_actual_runs_v1.run_id=exact_fixture.run_id;
 answer:=reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,src);
 IF answer#>>'{verified_experience,independent_verifier_worker_run_id}' IS DISTINCT FROM run_id::text
  OR answer#>>'{verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}' IS NULL
  OR answer#>>'{verified_experience_anchor,source_outcome_event_id}'=answer#>>'{verified_experience_anchor,return_event_id}'
 THEN RAISE EXCEPTION 'ANCHORED_GENERAL_LEARNING_NOT_INDEPENDENTLY_READ_BACK: %',answer;END IF;
 DECLARE next_trigger uuid; r1 jsonb; r2 jsonb; p jsonb;
 BEGIN
  SELECT trigger_id INTO STRICT next_trigger FROM reality_internal.genuine_capability_queue_v1 WHERE owner_id=o AND original_work_id=other_work;
  IF (SELECT phase FROM reality_internal.governed_employee_original_claims_v1 WHERE original_work_id=work)
    IS DISTINCT FROM 'AWAITING_INDEPENDENT_FINAL_SETTLEMENT' THEN RAISE EXCEPTION 'EARLY_SHIFT_ADVANCEMENT'; END IF;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=l;
  IF (SELECT count(*) FROM reality_internal.fixture_settlement_handoff_log WHERE kind='wake_scan' AND shift_id=s)<>1
   OR (SELECT phase FROM reality_internal.governed_employee_original_claims_v1 WHERE original_work_id=work)
    IS DISTINCT FROM 'RECEIPT_INDEPENDENTLY_RECONCILED'
  THEN RAISE EXCEPTION 'ATTESTED_SETTLEMENT_DID_NOT_RECONCILE_AND_WAKE_EXACT_SHIFT'; END IF;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=l;
  IF (SELECT count(*) FROM reality_internal.fixture_settlement_handoff_log WHERE kind='wake_scan' AND shift_id=s)<>1
   THEN RAISE EXCEPTION 'DUPLICATE_SHIFT_WAKE_AFTER_RECEIPT'; END IF;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL WHERE claim_id=l;
  r1:=public.reality_reconcile_exact_shift_original_receipt_v1(s,work);
  r2:=public.reality_reconcile_exact_shift_original_receipt_v1(s,work);
  IF r1->>'status' IS DISTINCT FROM 'EXACT_ORIGINAL_RECEIPT_INDEPENDENTLY_RECONCILED'
   OR r1 IS DISTINCT FROM r2 OR r1->>'final_receipt_id' IS DISTINCT FROM receipt::text
   OR r1->>'settlement_event_id' IS DISTINCT FROM answer->>'universe_return_event_id'
   OR r1->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
   OR (SELECT count(*) FROM reality_internal.governed_original_independent_final_receipts_v1 WHERE original_work_id=work)<>1
   OR (SELECT count(*) FROM public.universe_events WHERE entity_id=receipt)<>2
  THEN RAISE EXCEPTION 'EXACT_SAME_SHIFT_RECEIPT_NOT_REUSED: % / %',r1,r2; END IF;
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET state='REVOKED' WHERE shift_id=s;
  IF public.reality_claim_exact_shift_original_v1(s,other_work,next_trigger)->>'status' IS DISTINCT FROM 'EXACT_SHIFT_JOB_CLAIM_DENIED'
    OR public.reality_reconcile_exact_shift_original_receipt_v1(s,work)->'same_shift_continuation_eligible' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'REVOKED_SHIFT_CONTINUED_AFTER_VERIFIED_RECEIPT'; END IF;
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE' WHERE shift_id=s;
  p:=public.reality_claim_exact_shift_original_v1(s,other_work,next_trigger);
  IF p->>'status' IS DISTINCT FROM 'EXACT_EXISTING_SHIFT_ORIGINAL_CLAIMED'
   OR p->>'shift_id' IS DISTINCT FROM s::text OR p->>'original_work_id' IS DISTINCT FROM other_work
   OR p->'original_execution_completed' IS DISTINCT FROM 'false'::jsonb
   OR public.reality_claim_exact_shift_original_v1(s,other_work,next_trigger)->>'status'
    IS DISTINCT FROM 'ORIGINAL_ALREADY_CLAIMED_NO_AUTOMATIC_REPLAY'
   OR (SELECT count(*) FROM reality_internal.governed_employee_original_claims_v1 WHERE shift_id=s)<>2
  THEN RAISE EXCEPTION 'NEXT_ELIGIBLE_ORIGINAL_NOT_CLAIMED_ON_SAME_SHIFT: %',p; END IF;
  RAISE WARNING 'PASS actual native settled return reconciles once and next separately eligible claim stays on the same shift';
 END;
 -- Feed only the diagnostic input into the readback fixture. The terminal
 -- receipt, completed verifier run and Universe learning above are real native writes.
 DECLARE
  q uuid:=gen_random_uuid(); wake uuid:=gen_random_uuid(); dc uuid:=gen_random_uuid();
  proof jsonb; observed jsonb; final_row reality_internal.governed_original_independent_final_receipts_v1%rowtype;
  readback jsonb;
 BEGIN
  SELECT * INTO STRICT final_row FROM reality_internal.governed_original_independent_final_receipts_v1 WHERE receipt_id=receipt;
  proof:=jsonb_build_object('schema','reality-isolate-independent-source-effect-observation-v1',
   'request_id',q,'claim_id',dc,'checkpoint_sha256',digest,'original_work_id',work,'attempt_id',attempt,
   'approval_receipt_id',final_row.approval_receipt_id,'observed_commit_sha',installed_commit,
   'source_blob_sha',final_row.installed_source_blob_sha,'execution_authorized',false,
   'replay_authorized',false,'production_changed',false);
  INSERT INTO reality_internal.governed_worker_release_approvals_v1(
   claim_id,owner_id,shift_id,release_sha,state,capability_key,runtime_scope,request_id,proposal_fingerprint,
   activation_dispatch,approval_receipt_sha256)
  VALUES(dc,o,s,release_sha,'CLAIMED_ONCE','REQUALIFY_EXISTING_CONTINUITY_SOURCE',
   jsonb_build_object('target_environment','ISOLATED_PREVIEW','authority_lane','ISOLATED_EXACT_DIAGNOSTIC',
    'runtime_database_project_ref','txqgqqievsttobujcsli','diagnostic_only',true,'execution_authorized',false,
    'installation_authorized',false,'replay_authorized',false,'production_changed',false,
    'event_id',wake,'original_work_id',work,'source_ref',src,'attempt_evidence_sha256',digest),
   q,digest,jsonb_build_object('isolated_diagnostic_claim_checkpoint',jsonb_build_object('receipt_sha256',digest)),digest);
  INSERT INTO reality_internal.final_loop_resume_events_v1(
   event_id,owner_id,shift_id,original_work_id,source_ref,release_continuation_claim_id,governed_wake_worker_run_id,
   previous_receipt_sha256,source_receipt_sha256) VALUES(wake,o,s,work,src,dc,gen_random_uuid(),digest,digest);
  IF has_function_privilege('authenticated','public.reality_read_isolate_diagnostic_approval_delivery_v1(uuid,uuid,uuid,text)','EXECUTE')
    OR has_function_privilege('anon','public.reality_read_isolate_diagnostic_approval_delivery_v1(uuid,uuid,uuid,text)','EXECUTE')
  THEN RAISE EXCEPTION 'TERMINAL_READBACK_PUBLIC';END IF;
  SET LOCAL ROLE service_role;
  readback:=public.reality_read_isolate_diagnostic_approval_delivery_v1(o,s,q,digest);
  IF readback->>'continuation_durable' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'CLAIM_ONLY_ACK: %',readback;END IF;
  observed:=proof||jsonb_build_object('attempt_id',attempt2);
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   jsonb_build_object('isolated_independent_source_effect',observed||jsonb_build_object(
    'receipt_sha256','sha256:'||encode(sha256(convert_to(observed::text,'UTF8')),'hex'))) WHERE request_id=q;
  readback:=public.reality_read_isolate_diagnostic_approval_delivery_v1(o,s,q,digest);
  IF readback->>'continuation_durable' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'OTHER_ATTEMPT_ACK: %',readback;END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||
   jsonb_build_object('isolated_independent_source_effect',proof||jsonb_build_object(
    'receipt_sha256','sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex'))) WHERE request_id=q;
  readback:=public.reality_read_isolate_diagnostic_approval_delivery_v1(o,s,q,digest);
  IF readback->>'continuation_durable' IS DISTINCT FROM 'true'
   OR readback->>'continuation_receipt_sha256' IS DISTINCT FROM final_row.final_evidence_sha256
   OR readback IS DISTINCT FROM public.reality_read_isolate_diagnostic_approval_delivery_v1(o,s,q,digest)
   OR public.reality_read_isolate_diagnostic_approval_delivery_v1(gen_random_uuid(),s,q,digest) IS NOT NULL
  THEN RAISE EXCEPTION 'EXACT_TERMINAL_READBACK_MISMATCH: %',readback;END IF;

  DECLARE inc uuid:=gen_random_uuid(); rq uuid:=gen_random_uuid(); rev_event uuid:=gen_random_uuid();
   rev_run uuid:=gen_random_uuid(); rev_release uuid:=gen_random_uuid(); review_digest text;
   v jsonb:=jsonb_build_object('fixture','independently checked input');
  BEGIN
   -- Rehearse terminal lineage against the actual settlement and Universe
   -- return above. This fixture supplies predecessor review and CI rows.
   UPDATE reality_internal.final_loop_resume_events_v1 SET signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND',
    state='SHADOW_OBSERVED' WHERE event_id=wake;
   UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||
    jsonb_build_object('attempt_kind','INITIAL_DIAGNOSTIC','diagnostic_incident_id',inc,
     'target_deployment_id','dpl_fixture1234','diagnostic_evidence_sha256',digest,'qualifier_receipt_sha256',digest)
    WHERE request_id=q;
   INSERT INTO reality_internal.owner_shift_continuity_incidents_v1 VALUES(inc,o,s,digest,
    jsonb_build_object('original_work_id',work,'source_ref',src),digest);
   readback:=public.reality_read_isolate_diagnostic_approval_delivery_v1(o,s,q,digest);
   IF readback->>'continuation_durable' IS DISTINCT FROM 'false'
    THEN RAISE EXCEPTION 'UNRELATED_COMPLETION_CLOSED_FIRST_INVESTIGATION';END IF;
   review_digest:='sha256:'||encode(sha256(convert_to(v::text,'UTF8')),'hex');
   INSERT INTO reality_internal.governed_worker_release_approvals_v1(
    claim_id,owner_id,shift_id,release_sha,state,capability_key,runtime_scope,request_id,proposal_fingerprint)
   VALUES(rev_release,o,s,release_sha,'CLAIMED_ONCE','INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',
    jsonb_build_object('authority_lane','ISOLATED_EXACT_INDEPENDENT_REVIEW','investigation_request_id',q,
     'event_id',rev_event,'target_deployment_id','dpl_fixture1234','runtime_database_project_ref','txqgqqievsttobujcsli'),rq,digest);
   INSERT INTO reality_internal.final_loop_resume_events_v1(
    event_id,owner_id,shift_id,original_work_id,source_ref,release_continuation_claim_id,governed_wake_worker_run_id,
    previous_receipt_sha256,source_receipt_sha256,state,signal_kind)
    VALUES(rev_event,o,s,work,src,rev_release,rev_run,digest,digest,'SHADOW_OBSERVED','VERIFIED_INVESTIGATION_REVIEW');
   INSERT INTO reality_internal.shift_continuity_independent_reviews_v1 VALUES(inc,o,s,work,src,review_digest,digest,
    'SOURCE_MATCHED_NEEDS_FROZEN_TEST',clock_timestamp(),v,rev_event,rev_run);
   INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1 VALUES(inc,o,s,work,src,digest,review_digest);
   INSERT INTO reality_internal.riley_same_original_recovery_attempts_v2 VALUES(attempt,o,s,work,src,gen_random_uuid(),
    final_row.candidate_artifact_sha256,final_row.candidate_commit_sha,'CI_PASSED','success',clock_timestamp(),
    final_row.frozen_candidate_run_id,clock_timestamp()+interval '1 second');
   INSERT INTO reality_internal.riley_same_original_frozen_ci_attestations_v1 VALUES(attempt,work,
    final_row.candidate_commit_sha,final_row.frozen_candidate_run_id,'success');
   IF reality_internal.read_isolate_corrected_original_return_v1(q) IS NOT NULL
    THEN RAISE EXCEPTION 'OTHER_MAINTENANCE_INCIDENT_CLOSED_ORIGINAL';END IF;
   UPDATE reality_internal.riley_same_original_recovery_attempts_v2 SET private_maintenance_id=inc;
   UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch-'isolated_independent_source_effect'
    WHERE request_id=q;
   readback:=public.reality_read_isolate_diagnostic_approval_delivery_v1(o,s,q,digest);
   IF readback->>'continuation_durable' IS DISTINCT FROM 'true'
    OR readback->>'continuation_receipt_sha256' IS DISTINCT FROM final_row.final_evidence_sha256
    THEN RAISE EXCEPTION 'EXACT_FIRST_ORIGINAL_RETURN_NOT_ACKED: % / % / %',readback, final_row, (SELECT to_jsonb(r) FROM reality_internal.governed_original_install_reviews_v1 r WHERE r.attempt_id=attempt);END IF;
   RAISE WARNING 'NATIVE_CORRECTED_ORIGINAL_REVIEW_CI_SETTLEMENT_LEARNING_LINEAGE_PASS';
  END;
  -- A finished original is not sufficient to acknowledge a verified-learning return.
  UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='STARTED',finished_at=NULL WHERE reality_internal.signed_worker_actual_runs_v1.run_id=exact_fixture.run_id;
  readback:=public.reality_read_isolate_diagnostic_approval_delivery_v1(o,s,q,digest);
  IF readback->>'continuation_durable' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'UNATTESTED_LEARNING_ACK: %',readback;END IF;
  RAISE SQLSTATE 'ZX003' USING MESSAGE='ROLL_BACK_FIXTURE_READBACK_CHECKS';
 EXCEPTION WHEN SQLSTATE 'ZX003' THEN
  RAISE WARNING 'NATIVE_QUEUE_ACK_EXACT_SETTLEMENT_AND_ATTESTED_LEARNING_PASS';
 END;
 -- A later, separately signed wake can consume the already durable
 -- return, but cannot repeat installation, settlement or append learning.
 DECLARE
  later_event uuid:=gen_random_uuid(); later_run uuid:=gen_random_uuid();
  later_lease uuid:=gen_random_uuid(); later_release uuid:=gen_random_uuid();
  later_head text:=guard->>'continuity_head_sha256'; saved_return uuid;
  resumed jsonb;
 BEGIN
  SELECT event_id INTO STRICT saved_return FROM public.universe_events
  WHERE entity_id=receipt AND entity_type='reality_final_loop_verified_general_original_return_v1';
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1
   SET released_at=pg_catalog.clock_timestamp() WHERE claim_id=l;
  UPDATE reality_internal.final_loop_resume_conditions_v1 SET continuity_head_sha256=later_head,continuity_revision=4
   WHERE original_work_id=work AND owner_id=o AND shift_id=s;
  INSERT INTO reality_internal.governed_worker_release_approvals_v1(
   claim_id,owner_id,shift_id,release_sha,state,provider_alias_observed_at,claimed_at,capability_key,runtime_scope,
   scheduled_alias,provider_alias_observed_deployment_id,approval_receipt_sha256)
  VALUES(later_release,o,s,release_sha,'CLAIMED_ONCE',clock_timestamp(),now(),action,
   cfg||jsonb_build_object('exact_original_delivery_stage','SETTLE','continuity_head_sha256',later_head,
    'continuity_revision',4),'fixture','fixture',digest);
  INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1
   VALUES(later_lease,'preview-governed-employee-shift-worker',null,now()+interval '1 minute',now());
  INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(later_run,'STARTED',null,clock_timestamp());
  INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(
   worker_run_id,owner_id,shift_id,release_claim_id,worker_lease_id,running_release_sha,registered_capabilities,recorded_at)
  VALUES(later_run,o,s,later_release,later_lease,release_sha,ARRAY[action],clock_timestamp());
  INSERT INTO reality_internal.final_loop_resume_events_v1(
   event_id,owner_id,shift_id,original_work_id,source_ref,state,signal_next_action,
   governed_wake_worker_run_id,release_continuation_claim_id,governed_wake_request_id,governed_wake_queued_at,
   source_receipt_sha256,continuity_head_sha256,continuity_revision,signal_kind,previous_receipt_sha256)
  VALUES(later_event,o,s,work,src,'SHADOW_PENDING',action,later_run,later_release,79,now(),digest,later_head,4,
   'QUALIFIER_PROOF_CHANGED',digest);
  resumed:=public.reality_reconcile_exact_general_original_universe_return_v1(later_event,later_run,later_lease,receipt,digest);
  IF NOT coalesce(resumed @> jsonb_build_object('status','EXACT_GENERAL_ORIGINAL_RETURN_ALREADY_PRESENT',
   'shift_id',s,'original_work_id',work,'universe_return_event_id',saved_return,'return_appended',false,
   'new_effect_executed',false,'new_authority_granted',false),false)
   OR (SELECT count(*) FROM public.universe_events WHERE entity_id=receipt)<>2
   OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1
     WHERE event_id=later_event AND state='SHADOW_OBSERVED' AND exact_original_effect_observation_v1 IS NULL)
  THEN RAISE EXCEPTION 'LATER_SIGNED_RETURN_REPLAYED_OR_LOST_EVIDENCE: %',resumed;END IF;
  RAISE SQLSTATE 'ZX002' USING MESSAGE='ROLL_BACK_ISOLATED_LATER_WAKE_ONLY';
 EXCEPTION WHEN SQLSTATE 'ZX002' THEN NULL;
 END;
 UPDATE public.universe_events SET payload=payload||'{"tampered":true}' WHERE entity_id=receipt
  AND entity_type='reality_exact_general_original_independent_source_outcome_v1';
 IF reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,src) ? 'verified_experience_anchor'
 THEN RAISE EXCEPTION 'TAMPERED_INDEPENDENT_SOURCE_OUTCOME_BECAME_VERIFIED_LEARNING';END IF;
 UPDATE public.universe_events SET evidence_refs='[]'::jsonb WHERE entity_id=receipt;
 IF reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,src) IS NOT NULL
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,receipt,digest) IS NOT NULL
 THEN RAISE EXCEPTION 'QUALIFIER_OR_WORKER_ACCEPTED_CHANGED_LINEAGE';END IF;
RAISE WARNING 'DRAFT_ISOLATE_EXACT_DELIVERY_SETTLEMENT_AND_LEARNING_PASSED';
END $case$;
ROLLBACK;






