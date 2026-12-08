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
 claimed_at timestamptz,capability_key text,runtime_scope jsonb,scheduled_alias text,provider_alias_observed_deployment_id text,approval_receipt_sha256 text);
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
ALTER DEFAULT PRIVILEGES GRANT EXECUTE ON FUNCTIONS TO service_role;
CREATE FUNCTION public.reality_read_current_shift_execution_graph_v1() RETURNS jsonb LANGUAGE sql
 AS $$SELECT current_setting('reality.fixture_recovery_graph')::jsonb$$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) RETURNS jsonb LANGUAGE sql
 AS $$SELECT current_setting('reality.fixture_recovery_guard')::jsonb$$;

ALTER TABLE reality_internal.riley_unattended_repair_originals_v1 ADD COLUMN installed boolean;
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1(receipt_id uuid, original_work_id text, owner_id uuid, shift_id uuid, attempt_id uuid, approval_receipt_id uuid, source_ref text, source_proof_sha256 text, candidate_commit_sha text, candidate_artifact_sha256 text, frozen_candidate_run_id bigint, installed_commit_sha text, installed_source_blob_sha text, independent_original_acceptance_run_id bigint, independent_gateway_run_id bigint, vercel_deployment_status_id bigint, official_vercel_app_check_run_id bigint, official_vercel_app_id bigint, final_evidence_sha256 text, outcome text, human_baseline_hours numeric, actual_human_minutes numeric, actual_automation_cost_usd numeric, net_verified_labor_savings_usd numeric, roi_verification_status text, production_changed boolean, recorded_at timestamp with time zone);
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

CREATE TABLE public.universe_events(event_id uuid PRIMARY KEY,event_kind text,entity_type text,entity_id uuid,
 continuity_root_id uuid,worldline_id uuid,parent_event_id uuid,effective_time timestamptz,assertion_time timestamptz,
 epistemic_status text,payload jsonb,evidence_refs jsonb,provenance jsonb,content_hash text,lineage_hash text);
GRANT SELECT,INSERT,UPDATE ON public.universe_events TO service_role;
CREATE FUNCTION public.reality_continuity_canonical_json_v1(value jsonb) RETURNS text LANGUAGE sql IMMUTABLE
 AS $$SELECT value::text$$;
\ir ../sql/reality-exact-original-delivery-v1.sql
DO $grants$ BEGIN
 IF has_function_privilege('authenticated','public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'CUSTOMER_ROLE_CAN_CLAIM_INSTALL';END IF;
END $grants$;
SET LOCAL ROLE service_role;
DO $case$
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); e uuid:=gen_random_uuid(); run_id uuid:=gen_random_uuid();
 l uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); root uuid:=gen_random_uuid(); ar uuid:=gen_random_uuid(); ar2 uuid:=gen_random_uuid();
 attempt uuid:=gen_random_uuid(); attempt2 uuid:=gen_random_uuid(); receipt uuid:=gen_random_uuid();
 cfg jsonb; guard jsonb; answer jsonb;
 work text:='work:'||repeat('a',32); other_work text:='work:'||repeat('b',32);
 src text:='https://github.com/maloney2323/Reality/issues/901'; other_src text:='https://github.com/maloney2323/Reality/issues/902';
 digest text:='sha256:'||repeat('c',64); installed_commit text:=repeat('3',40); candidate text:=repeat('2',40); release_sha text:=repeat('1',40);
 action text:='INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'; failed boolean:=false;
BEGIN
 guard:=jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',o,'shift_id',s,
  'continuity_root_id',root,'continuity_head_sha256',digest,'revision',2);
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
 answer:=public.reality_read_general_original_install_scope_v1(e,run_id,l);
 IF answer->>'original_work_id' IS DISTINCT FROM work OR answer->>'approval_receipt_id' IS DISTINCT FROM ar::text
 THEN RAISE EXCEPTION 'EXACT_READER_SELECTED_OTHER_APPROVAL: %',answer;END IF;
 answer:=public.reality_claim_general_original_install_v1(candidate,e,run_id,l);
 IF answer->>'status' IS DISTINCT FROM 'GENERAL_INSTALL_EXACT_ONCE_OWNER_APPROVED_SOURCE_WRITE_FENCED'
  OR answer->>'original_work_id' IS DISTINCT FROM work
  OR (SELECT phase FROM reality_internal.governed_original_install_reviews_v1 WHERE original_work_id=other_work) IS DISTINCT FROM 'OWNER_APPROVED'
 THEN RAISE EXCEPTION 'EXACT_CLAIM_CHANGED_ANOTHER_ORIGINAL: %',answer;END IF;
 -- Installation and settlement are not interchangeable permissions.
 failed:=false;
 BEGIN
  PERFORM public.reality_read_general_original_postinstall_scope_v1(e,run_id,l);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
  failed:=true;
 END;
 IF NOT failed THEN RAISE EXCEPTION 'INSTALL_WAKE_AUTHORIZED_SETTLEMENT';END IF;
 -- Model a separate qualified, already settled scope for return testing.
 action:='VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL';
 UPDATE reality_internal.final_loop_resume_events_v1 SET signal_next_action=action WHERE event_id=e;
 UPDATE reality_internal.final_loop_resume_conditions_v1 SET next_qualified_action=action WHERE original_work_id=work;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET capability_key=action,
  runtime_scope=cfg||'{"exact_original_delivery_stage":"SETTLE"}' WHERE claim_id=c;
 UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET registered_capabilities=ARRAY[action] WHERE worker_run_id=run_id;
 UPDATE reality_internal.governed_original_install_reviews_v1 SET phase='ORIGINAL_SETTLED',installed_commit_sha=installed_commit,
  original_final_receipt_id=receipt WHERE original_work_id=work;
 UPDATE reality_internal.riley_unattended_repair_originals_v1
  SET original_settlement_receipt_ref='supabase:governed_original_independent_final_receipts_v1:'||receipt::text WHERE original_work_id=work;
 INSERT INTO reality_internal.governed_original_independent_final_receipts_v1
 (receipt_id,original_work_id,owner_id,shift_id,source_ref,source_proof_sha256,attempt_id,approval_receipt_id,
  installed_commit_sha,final_evidence_sha256,outcome,production_changed)
 VALUES(receipt,work,o,s,src,digest,attempt,ar,installed_commit,digest,'SUCCEEDED',false);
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
  OR (SELECT count(*) FROM public.universe_events WHERE payload->>'final_receipt_id'=receipt::text)<>1
  OR NOT EXISTS(SELECT FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e AND state='SHADOW_OBSERVED')
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_NOT_ATOMIC: %',answer;END IF;
 failed:=false;
 BEGIN
  PERFORM public.reality_reconcile_exact_general_original_universe_return_v1(e,run_id,l,receipt,digest);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED' THEN RAISE;END IF;
  failed:=true;
 END;
 IF NOT failed OR (SELECT count(*) FROM public.universe_events WHERE payload->>'final_receipt_id'=receipt::text)<>1
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_REPLAYED';END IF;
 IF reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,src) IS NOT NULL
 THEN RAISE EXCEPTION 'RETURN_NOT_IN_CURRENT_UNIVERSE_ANCESTRY_WAS_USABLE';END IF;
 SELECT guard||jsonb_build_object('continuity_head_sha256','sha256:'||lineage_hash,'revision',3)
 INTO guard FROM public.universe_events WHERE payload->>'final_receipt_id'=receipt::text;
 PERFORM set_config('reality.fixture_recovery_guard',guard::text,true);
 answer:=reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,src);
 IF NOT coalesce(answer @> jsonb_build_object(
  'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'final_receipt_id',receipt,'final_receipt_sha256',digest,'continuity_revision',3,
  'next_action','RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY','execution_authorized',false,'replay_authorized',false),false)
 THEN RAISE EXCEPTION 'CANONICAL_RETURN_NOT_USABLE_FOR_QUALIFICATION: %',answer;END IF;
 IF reality_internal.read_exact_general_original_return_for_qualification_v1(gen_random_uuid(),s,work,src) IS NOT NULL
  OR reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,other_work,other_src) IS NOT NULL
  OR reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,other_src) IS NOT NULL
 THEN RAISE EXCEPTION 'QUALIFIER_CROSSED_SIGNED_SCOPE';END IF;
 answer:=public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,receipt,digest);
 IF NOT coalesce(answer @> jsonb_build_object('worker_event_id',e,'worker_run_id',run_id,'final_receipt_id',receipt,
  'continuity_revision',3,'read_only',true,'replay_authorized',false),false)
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,gen_random_uuid(),receipt,digest) IS NOT NULL
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,gen_random_uuid(),digest) IS NOT NULL
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,receipt,'sha256:'||repeat('e',64)) IS NOT NULL
 THEN RAISE EXCEPTION 'SIGNED_WORKER_SETTLEMENT_READBACK_BOUNDARY_FAILED: %',answer;END IF;
 UPDATE public.universe_events SET evidence_refs='[]'::jsonb WHERE entity_id=receipt;
 IF reality_internal.read_exact_general_original_return_for_qualification_v1(o,s,work,src) IS NOT NULL
  OR public.reality_read_signed_original_worker_continuity_return_v1(e,run_id,l,receipt,digest) IS NOT NULL
 THEN RAISE EXCEPTION 'QUALIFIER_OR_WORKER_ACCEPTED_CHANGED_LINEAGE';END IF;
END $case$;
ROLLBACK;
