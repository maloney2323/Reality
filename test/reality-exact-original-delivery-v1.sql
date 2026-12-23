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
 worker_run_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,release_claim_id uuid,worker_lease_id uuid,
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
 claimed_at timestamptz,capability_key text,runtime_scope jsonb,scheduled_alias text,provider_alias_observed_deployment_id text,approval_receipt_sha256 text,expires_at timestamptz NOT NULL, UNIQUE(claim_id), UNIQUE(shift_id,release_sha,capability_key,scheduled_alias));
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
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
END $function$;

CREATE OR REPLACE FUNCTION public.reality_read_general_original_install_scope_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
END $function$;

CREATE OR REPLACE FUNCTION public.reality_read_general_original_postinstall_scope_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
END $function$;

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
\ir ../sql/reality-canonical-json.sql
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
\ir ../sql/reality-exact-original-delivery-v1.sql
DO $grants$ BEGIN
 IF has_function_privilege('authenticated','public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'CUSTOMER_ROLE_CAN_CLAIM_INSTALL';END IF;
END $grants$;
-- Exercise release of the attested worker lease.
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
\ir ../sql/reality-qualified-release-wake.sql
CREATE TRIGGER fixture_exact_settlement_release AFTER UPDATE OF released_at
 ON reality_internal.governed_preview_shift_worker_leases_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
-- Disposable PostgreSQL only. Simulate the authenticated session, never the approval.
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS
 $$SELECT current_setting('fixture.owner_id')::uuid$$;
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql AS
 $$SELECT jsonb_build_object('role',current_setting('fixture.jwt_role'),'is_anonymous',false)$$;
ALTER TABLE reality_internal.governed_employee_shifts_v1 ADD COLUMN status text DEFAULT 'RUNNING';
ALTER TABLE reality_internal.riley_unattended_repair_originals_v1
 ADD COLUMN candidate_commit_sha text, ADD COLUMN candidate_artifact_sha256 text,
 ADD COLUMN independent_proof_run_id bigint, ADD COLUMN model_response_id text;
CREATE TABLE reality_internal.riley_same_original_recovery_attempts_v2(
 attempt_id uuid PRIMARY KEY, original_work_id text,owner_id uuid,shift_id uuid,phase text,
 ci_conclusion text,ci_run_id bigint,candidate_staged_commit_sha text,proposed_source_sha256 text,model_response_id text);
ALTER TABLE reality_internal.governed_original_install_approvals_v1
 ALTER COLUMN approval_id SET DEFAULT gen_random_uuid(), ALTER COLUMN approved_at SET DEFAULT clock_timestamp(),
 ADD PRIMARY KEY(approval_id), ADD UNIQUE(request_id), ADD UNIQUE(original_work_id), ADD UNIQUE(attempt_id);
REVOKE INSERT,UPDATE,DELETE,TRUNCATE ON reality_internal.governed_original_install_approvals_v1 FROM service_role;
CREATE OR REPLACE FUNCTION public.reality_owner_approve_general_original_install_v1(
 p_original_work_id text,p_attempt_id uuid,p_candidate_commit_sha text,
 p_artifact_sha256 text,p_intent text,p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE r reality_internal.governed_original_install_reviews_v1%rowtype;
 j reality_internal.riley_unattended_repair_originals_v1%rowtype;
 a reality_internal.riley_same_original_recovery_attempts_v2%rowtype;
 v reality_internal.governed_original_install_approvals_v1%rowtype;
 g jsonb; v_owner uuid:=auth.uid();
BEGIN
 IF auth.jwt()->>'role' IS DISTINCT FROM 'authenticated'
  OR coalesce(auth.jwt()->>'is_anonymous','false')='true'
  OR v_owner IS NULL OR p_request_id IS NULL
  OR p_original_work_id IS NULL OR p_artifact_sha256 IS NULL OR p_candidate_commit_sha IS NULL
  OR p_intent IS DISTINCT FROM 'OWNER_APPROVE_EXACT_INDEPENDENTLY_VERIFIED_ISOLATED_REPAIR'
  OR p_original_work_id!~'^work:[a-f0-9]{32}$'
  OR p_candidate_commit_sha!~'^[a-f0-9]{40}$'
  OR p_artifact_sha256!~'^sha256:[a-f0-9]{64}$'
  OR p_attempt_id IS NULL
 THEN RAISE EXCEPTION 'GENERAL_ORIGINAL_EXPLICIT_SIGNED_OWNER_CLICK_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.governed_original_install_reviews_v1
 WHERE original_work_id=p_original_work_id FOR UPDATE;
 IF NOT FOUND OR r.owner_id IS DISTINCT FROM v_owner OR r.attempt_id IS DISTINCT FROM p_attempt_id OR
   r.candidate_commit_sha IS DISTINCT FROM p_candidate_commit_sha OR
   r.candidate_artifact_sha256 IS DISTINCT FROM p_artifact_sha256
 THEN RAISE EXCEPTION 'GENERAL_ORIGINAL_OWNER_EXACT_ARTIFACT_SCOPE_DRIFT';END IF;
 SELECT * INTO v FROM reality_internal.governed_original_install_approvals_v1
 WHERE original_work_id=r.original_work_id;
 IF FOUND THEN
  IF v.request_id<>p_request_id OR v.owner_id<>v_owner OR
    v.attempt_id<>r.attempt_id OR v.artifact_sha256<>r.candidate_artifact_sha256 OR
    v.candidate_commit_sha<>r.candidate_commit_sha
  THEN RAISE EXCEPTION 'GENERAL_ORIGINAL_EXACT_APPROVAL_ALREADY_CONSUMED';END IF;
  RETURN jsonb_build_object('status','GENERAL_ORIGINAL_SAME_APPROVAL_ALREADY_RECORDED',
    'original_work_id',v.original_work_id,'shift_id',v.shift_id,
    'approval_id',v.approval_id,'approval_recorded',true,
    'installation_authorized',true,'installation_completed',r.installed_commit_sha IS NOT NULL,
    'original_job_completed',r.original_final_receipt_id IS NOT NULL,
    'no_third_confirmation',true,'production_changed',false);
 END IF;
 IF r.phase IS DISTINCT FROM 'READY_FOR_EXACT_OWNER_APPROVAL' OR
    r.isolated_github_write_verified IS DISTINCT FROM true OR
    r.preview_auto_deploy_verified IS DISTINCT FROM true OR
    r.same_original_execution_and_settlement_contract_verified IS DISTINCT FROM true OR
    r.approval_receipt_id IS NOT NULL OR r.approved_at IS NOT NULL OR
    r.installation_fenced_at IS NOT NULL OR r.installed_commit_sha IS NOT NULL OR
    r.original_final_receipt_id IS NOT NULL OR
    NOT EXISTS(
      SELECT 1 FROM reality_internal.governed_employee_shifts_v1 active_shift
      JOIN reality_internal.governed_employee_completion_warrants_v1 warrant
        ON warrant.shift_id=active_shift.shift_id
         AND warrant.owner_id=active_shift.owner_id
         AND warrant.plan_fingerprint=active_shift.plan_fingerprint
      WHERE active_shift.shift_id=r.shift_id AND
       active_shift.owner_id=v_owner AND
       active_shift.authorized_at IS NOT NULL AND
       active_shift.closed_at IS NULL AND
       active_shift.planned_start_at<=clock_timestamp() AND
       active_shift.planned_end_at='infinity'::timestamptz AND
       active_shift.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
       AND warrant.state='ACTIVE')
 THEN RAISE EXCEPTION 'GENERAL_ORIGINAL_PREAPPROVAL_RELEASE_CONTINUATION_NOT_VERIFIED';END IF;
 SELECT * INTO j FROM reality_internal.riley_unattended_repair_originals_v1
 WHERE original_work_id=r.original_work_id AND shift_id=r.shift_id AND owner_id=r.owner_id
 FOR UPDATE;
 SELECT * INTO a FROM reality_internal.riley_same_original_recovery_attempts_v2
 WHERE attempt_id=r.attempt_id AND original_work_id=r.original_work_id
  AND owner_id=r.owner_id AND shift_id=r.shift_id;
 IF NOT FOUND OR j.original_work_id IS NULL OR
  j.phase IS DISTINCT FROM 'SOURCE_ADMITTED' OR j.installed IS DISTINCT FROM false OR
  j.production_changed IS DISTINCT FROM false OR
  j.issue_url IS DISTINCT FROM r.source_ref OR
  j.shift_source_proof_sha256 IS DISTINCT FROM r.source_proof_sha256 OR
  j.exact_approval_receipt_ref IS NOT NULL OR
  j.original_settlement_receipt_ref IS NOT NULL OR
  a.phase IS DISTINCT FROM 'CI_PASSED' OR a.ci_conclusion IS DISTINCT FROM 'success' OR
  a.ci_run_id IS NULL OR a.ci_run_id IS DISTINCT FROM r.independent_frozen_run_id OR
  a.candidate_staged_commit_sha IS DISTINCT FROM r.candidate_commit_sha OR
  a.proposed_source_sha256 IS DISTINCT FROM r.candidate_artifact_sha256
 THEN RAISE EXCEPTION 'GENERAL_ORIGINAL_VERIFIED_SOURCE_JOB_DRIFT';END IF;
 INSERT INTO reality_internal.governed_original_install_approvals_v1(
  request_id,original_work_id,attempt_id,owner_id,shift_id,
  candidate_commit_sha,artifact_sha256,expected_installed_blob_sha,isolated_branch)
 VALUES(p_request_id,r.original_work_id,r.attempt_id,v_owner,r.shift_id,
  r.candidate_commit_sha,r.candidate_artifact_sha256,
  r.expected_installed_blob_sha,r.exact_install_target_branch)
 RETURNING * INTO v;
 UPDATE reality_internal.riley_unattended_repair_originals_v1 SET
  phase='CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL',
  candidate_commit_sha=r.candidate_commit_sha,
  candidate_artifact_sha256=r.candidate_artifact_sha256,
  independent_proof_run_id=r.independent_frozen_run_id,
  model_response_id=a.model_response_id,
  exact_approval_receipt_ref=
   'supabase:governed_original_install_approvals_v1:'||v.approval_id::text
 WHERE original_work_id=r.original_work_id AND phase='SOURCE_ADMITTED'
   AND exact_approval_receipt_ref IS NULL AND installed=false;
 IF NOT FOUND THEN RAISE EXCEPTION 'GENERAL_ORIGINAL_APPROVAL_TO_SOURCE_JOB_ATOMIC_RACE';END IF;
 UPDATE reality_internal.governed_original_install_reviews_v1 SET
  phase='OWNER_APPROVED',approval_receipt_id=v.approval_id,
  approved_at=v.approved_at,updated_at=clock_timestamp()
 WHERE original_work_id=r.original_work_id AND phase='READY_FOR_EXACT_OWNER_APPROVAL'
  AND approval_receipt_id IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'GENERAL_ORIGINAL_APPROVAL_TO_INSTALL_REVIEW_ATOMIC_RACE';END IF;
 RETURN jsonb_build_object('status','GENERAL_ORIGINAL_OWNER_APPROVED_AUTO_CONTINUATION',
  'original_work_id',r.original_work_id,'shift_id',r.shift_id,
  'attempt_id',r.attempt_id,'approval_id',v.approval_id,
  'candidate_commit_sha',r.candidate_commit_sha,
  'artifact_sha256',r.candidate_artifact_sha256,
  'approval_recorded',true,'installation_authorized',true,
  'installation_completed',false,'original_job_completed',false,
  'production_changed',false,'no_third_confirmation',true);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_owner_approve_general_original_install_v1(
 text,uuid,text,text,text,uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_approve_general_original_install_v1(
 text,uuid,text,text,text,uuid) TO authenticated;


DO $acl$ BEGIN
 IF has_table_privilege('service_role','reality_internal.governed_original_install_approvals_v1','INSERT,UPDATE,DELETE,TRUNCATE')
 OR has_function_privilege('service_role','public.reality_owner_approve_general_original_install_v1(text,uuid,text,text,text,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'SERVICE_OWNER_BOUNDARY_FAILED'; END IF;
END $acl$;

DO $case$
<<exact_fixture>>
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); e uuid:=gen_random_uuid(); run_id uuid:=gen_random_uuid();
 l uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); root uuid:=gen_random_uuid(); ar uuid; ar2 uuid; request_key uuid:=gen_random_uuid();
 intent text:='OWNER_APPROVE_EXACT_INDEPENDENTLY_VERIFIED_ISOLATED_REPAIR';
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
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(s,o,digest,now(),null,now()-interval '1 hour','infinity'::timestamptz,'RUNNING');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(s,o,digest,'ACTIVE','[]'::jsonb);

 INSERT INTO reality_internal.riley_unattended_repair_originals_v1
 (original_work_id,owner_id,shift_id,issue_url,shift_source_proof_sha256,phase,installed,production_changed)
 VALUES(work,o,s,src,digest,'SOURCE_ADMITTED',false,false),(other_work,o,s,other_src,digest,'SOURCE_ADMITTED',false,false);
 INSERT INTO reality_internal.riley_same_original_recovery_attempts_v2 VALUES
 (attempt,work,o,s,'CI_PASSED','success',90001,candidate,digest,'resp_fixture'),
 (attempt2,other_work,o,s,'CI_PASSED','success',90002,candidate,digest,'resp_other');
 INSERT INTO reality_internal.governed_original_install_reviews_v1(
 original_work_id,owner_id,shift_id,source_ref,source_proof_sha256,attempt_id,independent_frozen_run_id,phase,
 candidate_commit_sha,candidate_artifact_sha256,isolated_github_write_verified,preview_auto_deploy_verified,
 same_original_execution_and_settlement_contract_verified,expected_installed_blob_sha,exact_install_target_branch)
 VALUES(work,o,s,src,digest,attempt,90001,'READY_FOR_EXACT_OWNER_APPROVAL',candidate,digest,true,true,true,installed_commit,'reality/test-isolated'),
 (other_work,o,s,other_src,digest,attempt2,90002,'READY_FOR_EXACT_OWNER_APPROVAL',candidate,digest,true,true,true,installed_commit,'reality/test-other');
 PERFORM set_config('fixture.jwt_role','authenticated',true);
 PERFORM set_config('fixture.owner_id',gen_random_uuid()::text,true);
 SET LOCAL ROLE authenticated;
 BEGIN
  PERFORM public.reality_owner_approve_general_original_install_v1(work,attempt,candidate,digest,intent,request_key);
  RAISE EXCEPTION 'FOREIGN_OWNER_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'GENERAL_ORIGINAL_OWNER_EXACT_ARTIFACT_SCOPE_DRIFT' THEN RAISE; END IF;
 END;
 PERFORM set_config('fixture.owner_id',o::text,true);
 BEGIN
  PERFORM public.reality_owner_approve_general_original_install_v1(work,attempt,candidate,digest,NULL,request_key);
  RAISE EXCEPTION 'NULL_CLICK_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'GENERAL_ORIGINAL_EXPLICIT_SIGNED_OWNER_CLICK_REQUIRED' THEN RAISE; END IF;
 END;
 answer:=public.reality_owner_approve_general_original_install_v1(work,attempt,candidate,digest,intent,request_key);
 ar:=(answer->>'approval_id')::uuid;
 IF ar IS NULL OR answer->>'status' IS DISTINCT FROM 'GENERAL_ORIGINAL_OWNER_APPROVED_AUTO_CONTINUATION'
 THEN RAISE EXCEPTION 'NO_OWNER_RECEIPT'; END IF;
 answer:=public.reality_owner_approve_general_original_install_v1(work,attempt,candidate,digest,intent,request_key);
 IF answer->>'approval_id' IS DISTINCT FROM ar::text OR answer->>'status' IS DISTINCT FROM 'GENERAL_ORIGINAL_SAME_APPROVAL_ALREADY_RECORDED'
 THEN RAISE EXCEPTION 'DUPLICATE_APPROVAL'; END IF;
 answer:=public.reality_owner_approve_general_original_install_v1(other_work,attempt2,candidate,digest,intent,gen_random_uuid());
 ar2:=(answer->>'approval_id')::uuid;
 IF ar2 IS NULL OR ar2=ar THEN RAISE EXCEPTION 'OTHER_OWNER_RECEIPT_MISSING'; END IF;
 SET LOCAL ROLE service_role;
 IF (SELECT count(*) FROM reality_internal.governed_original_install_approvals_v1)<>2 THEN RAISE EXCEPTION 'WRONG_APPROVAL_COUNT'; END IF;
 -- Existing synthetic worker-release witness and wake start here.
 cfg:=jsonb_build_object('target_environment','CANONICAL_BENCHMARK_PREVIEW','exact_runtime_database_contract_verified',true,
  'exact_original_delivery_stage','INSTALL','owner_id',o,'shift_id',s,'original_work_id',work,'source_ref',src,
  'source_proof_sha256',digest,'plan_fingerprint',digest,'continuity_root_id',root,'continuity_head_sha256',digest,
  'continuity_revision',2,'delivery_evidence_sha256',digest,'install_approval_receipt_id',ar,
  'attempt_id',attempt,'candidate_commit_sha',candidate,'candidate_artifact_sha256',digest,
  'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,'target_deployment_id','fixture');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(c,o,s,release_sha,'CLAIMED_ONCE',now(),now(),action,cfg,'fixture','fixture',digest,clock_timestamp()+interval '2 minutes');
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
 BEGIN
  PERFORM public.reality_claim_general_original_install_v1(candidate,e,run_id,gen_random_uuid());
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
  failed:=true;
 END;
 IF NOT failed THEN RAISE EXCEPTION 'WRONG_LEASE_FENCED_INSTALL';END IF;
 BEGIN
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()-interval '1 second' WHERE claim_id=c;
  PERFORM public.reality_read_general_original_install_scope_v1(e,run_id,l);
  RAISE EXCEPTION 'EXPIRED_RELEASE_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE; END IF;
 END;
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
  clock_timestamp(),now(),action,cfg||'{"exact_original_delivery_stage":"SETTLE"}','fixture','fixture',digest,clock_timestamp()+interval '2 minutes');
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
 BEGIN
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()-interval '1 second' WHERE claim_id=c;
  IF public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,receipt,digest) IS NOT NULL
  THEN RAISE EXCEPTION 'EXPIRED_WORKER_READ'; END IF;
  RAISE SQLSTATE 'ZX003';
 EXCEPTION WHEN SQLSTATE 'ZX003' THEN NULL;
 END;
 answer:=public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,receipt,digest);
 IF NOT coalesce(answer @> jsonb_build_object('worker_event_id',e,'worker_run_id',run_id,'final_receipt_id',receipt,
  'continuity_revision',4,'read_only',true,'replay_authorized',false),false)
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,gen_random_uuid(),receipt,digest) IS NOT NULL
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,gen_random_uuid(),digest) IS NOT NULL
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,receipt,'sha256:'||repeat('e',64)) IS NOT NULL
 THEN RAISE EXCEPTION 'SIGNED_WORKER_SETTLEMENT_READBACK_BOUNDARY_FAILED: %',answer;END IF;
 IF answer ? 'verified_experience_anchor' THEN RAISE EXCEPTION 'RUN_NOT_ATTESTED_BUT_LEARNING_PUBLISHED';END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
  finished_at=greatest(clock_timestamp(),(SELECT max(assertion_time) FROM public.universe_events WHERE entity_id=receipt))
 WHERE reality_internal.signed_worker_actual_runs_v1.run_id=exact_fixture.run_id;
 answer:=reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,src);
 IF answer#>>'{verified_experience,independent_verifier_worker_run_id}' IS DISTINCT FROM run_id::text
  OR answer#>>'{verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}' IS NULL
  OR answer#>>'{verified_experience_anchor,source_outcome_event_id}'=answer#>>'{verified_experience_anchor,return_event_id}'
 THEN RAISE EXCEPTION 'ANCHORED_GENERAL_LEARNING_NOT_INDEPENDENTLY_READ_BACK: %',answer;END IF;
 -- Synthetic fixture IDs only. Cross-check this precise record with Universe.
 RAISE NOTICE 'NATIVE_FIXTURE_RETURN=%',answer;
 BEGIN
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED' WHERE shift_id=s;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=l;
  IF EXISTS(SELECT 1 FROM reality_internal.fixture_settlement_handoff_log WHERE kind='qualified_input')
  THEN RAISE EXCEPTION 'REVOKED_WARRANT_ADVANCED'; END IF;
  RAISE SQLSTATE 'ZX004';
 EXCEPTION WHEN SQLSTATE 'ZX004' THEN NULL;
 END;
 IF pg_catalog.to_regclass('reality_internal.fixture_settlement_handoff_log') IS NOT NULL THEN
  BEGIN
  IF EXISTS(SELECT 1 FROM reality_internal.fixture_settlement_handoff_log WHERE kind='qualified_input')
   THEN RAISE EXCEPTION 'INSTALL_RELEASE_MISTAKEN_FOR_VERIFIED_LEARNING';END IF;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1
   SET released_at=greatest(clock_timestamp(),(SELECT finished_at FROM reality_internal.signed_worker_actual_runs_v1
    WHERE reality_internal.signed_worker_actual_runs_v1.run_id=exact_fixture.run_id)) WHERE claim_id=l;
  IF (SELECT count(*) FROM reality_internal.fixture_settlement_handoff_log WHERE kind='qualified_input' AND shift_id=s)<>1
   THEN RAISE EXCEPTION 'ATTESTED_LEARNING_NOT_RETURNED_TO_EXISTING_QUALIFIER';END IF;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=released_at WHERE claim_id=l;
  IF (SELECT count(*) FROM reality_internal.fixture_settlement_handoff_log WHERE kind='qualified_input')<>1
   THEN RAISE EXCEPTION 'EXACT_SETTLEMENT_RELEASE_REPLAYED_QUALIFICATION';END IF;
  -- Restore the fixture lease for the independent corruption assertions below.
  RAISE SQLSTATE 'ZX001' USING MESSAGE='ROLL_BACK_ISOLATED_RELEASE_OBSERVATION_ONLY';
  EXCEPTION WHEN SQLSTATE 'ZX001' THEN NULL;
  END;
 END IF;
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
  BEGIN
  INSERT INTO reality_internal.governed_worker_release_approvals_v1(
   claim_id,owner_id,shift_id,release_sha,state,provider_alias_observed_at,claimed_at,capability_key,runtime_scope,
   scheduled_alias,provider_alias_observed_deployment_id,approval_receipt_sha256,expires_at)
  VALUES(later_release,o,s,release_sha,'CLAIMED_ONCE',clock_timestamp(),now(),action,
   cfg||jsonb_build_object('exact_original_delivery_stage','SETTLE','continuity_head_sha256',later_head,
    'continuity_revision',4),'fixture','fixture',digest,clock_timestamp()+interval '2 minutes');
   RAISE EXCEPTION 'DUPLICATE_RELEASE_REACCEPTED';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
  -- A distinct synthetic deployment may only read the durable return.
  INSERT INTO reality_internal.governed_worker_release_approvals_v1(
   claim_id,owner_id,shift_id,release_sha,state,provider_alias_observed_at,claimed_at,capability_key,runtime_scope,
   scheduled_alias,provider_alias_observed_deployment_id,approval_receipt_sha256,expires_at)
  VALUES(later_release,o,s,repeat('4',40),'CLAIMED_ONCE',clock_timestamp(),now(),action,
   cfg||jsonb_build_object('exact_original_delivery_stage','SETTLE','continuity_head_sha256',later_head,
    'continuity_revision',4,'target_deployment_id','fixture-later'),'fixture','fixture-later',digest,clock_timestamp()+interval '2 minutes');
  INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1
   VALUES(later_lease,'preview-governed-employee-shift-worker',null,now()+interval '1 minute',now());
  INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(later_run,'STARTED',null,clock_timestamp());
  INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(
   worker_run_id,owner_id,shift_id,release_claim_id,worker_lease_id,running_release_sha,registered_capabilities,recorded_at)
  VALUES(later_run,o,s,later_release,later_lease,repeat('4',40),ARRAY[action],clock_timestamp());
  INSERT INTO reality_internal.final_loop_resume_events_v1(
   event_id,owner_id,shift_id,original_work_id,source_ref,state,signal_next_action,
   governed_wake_worker_run_id,release_continuation_claim_id,governed_wake_request_id,governed_wake_queued_at,
   source_receipt_sha256,continuity_head_sha256,continuity_revision,signal_kind,previous_receipt_sha256)
  VALUES(later_event,o,s,work,src,'SHADOW_PENDING',action,later_run,later_release,79,now(),digest,later_head,4,
   'QUALIFIER_PROOF_CHANGED',digest);
 BEGIN
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()-interval '1 second' WHERE claim_id=later_release;
  PERFORM public.reality_reconcile_exact_general_original_universe_return_v1(later_event,later_run,later_lease,receipt,digest);
  RAISE EXCEPTION 'EXPIRED_RELEASE_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE; END IF;
 END;
  BEGIN
   UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_deployment_id='different' WHERE claim_id=later_release;
   PERFORM public.reality_reconcile_exact_general_original_universe_return_v1(later_event,later_run,later_lease,receipt,digest);
   RAISE EXCEPTION 'WRONG_DEPLOYMENT_ACCEPTED';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE; END IF;
  END;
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
END $case$;
ROLLBACK;
