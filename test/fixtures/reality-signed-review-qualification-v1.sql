-- Empty neighboring ledgers for the real Qualifier. No approvals, past
-- settlements, external jobs, completed tests, or qualification outcomes.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN source_admission_event_id uuid,ADD COLUMN source_admission_worker_run_id uuid;
ALTER TABLE reality_internal.final_loop_pr_source_plans_v1
 ADD COLUMN parent_source_phase text DEFAULT 'BLOCKED',ADD COLUMN source_manifest_sha256 text,
 ADD COLUMN state text DEFAULT 'PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION';
ALTER TABLE reality_internal.final_loop_child_approval_packets_v1
 ADD COLUMN plan_id uuid,ADD COLUMN owner_id uuid,ADD COLUMN shift_id uuid,ADD COLUMN parent_original_work_id text,
 ADD COLUMN acceptance_contract_sha256 text,ADD COLUMN owner_approval_receipt_sha256 text,ADD COLUMN authority_effect text,
 ADD COLUMN approved_at timestamptz,ADD COLUMN owner_approval_request_id uuid,ADD COLUMN source_manifest_sha256 text;
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1
 ADD COLUMN repair_executed boolean DEFAULT false,ADD COLUMN installation_authorized boolean DEFAULT false,
 ADD COLUMN production_changed boolean DEFAULT false;
ALTER TABLE reality_internal.governed_original_independent_final_receipts_v1
 ADD COLUMN source_ref text,ADD COLUMN outcome text,ADD COLUMN final_evidence_sha256 text;
ALTER TABLE reality_internal.owner_internal_maintenance_jobs_v1
 ALTER COLUMN recovery_state SET DEFAULT 'READY_FOR_BUILD',ALTER COLUMN build_attempt_receipts SET DEFAULT '[]'::jsonb,
 ADD PRIMARY KEY(incident_id),ADD COLUMN build_recovery_decisions jsonb,ADD COLUMN independent_failure_baseline_receipt_sha256 text,
 ADD COLUMN assignee text,ADD COLUMN independent_reviewer text,ADD COLUMN independent_review_status text,
 ALTER COLUMN original_job_completed SET DEFAULT false,ALTER COLUMN production_changed SET DEFAULT false,
 ALTER COLUMN external_action_authorized_by_discovery SET DEFAULT false,ALTER COLUMN installation_authorized_by_discovery SET DEFAULT false;
ALTER TABLE reality_internal.riley_pr_review_originals_v1 ADD COLUMN claim_id uuid;
CREATE TABLE reality_internal.owner_maintenance_independent_case_ci_v1(maintenance_id uuid,owner_id uuid,shift_id uuid,
 source_ref text,signed_repair_handoff_receipt_sha256 text,source_epoch_receipt_sha256 text,source_epoch_frozen_red_verified boolean,
 code_correction_green_verified boolean,artifact_installation_authorized boolean,original_customer_job_completed boolean,production_changed boolean);
CREATE TABLE reality_internal.owner_maintenance_signed_repair_handoffs_v1(maintenance_id uuid,owner_id uuid,shift_id uuid,
 source_ref text,handoff_receipt_sha256 text,source_epoch_receipt_sha256 text,existing_original_work_id text,independent_diagnostic_receipt_sha256 text);
CREATE TABLE reality_internal.signed_original_lineage_packets_v1(shift_id uuid,owner_id uuid,source_ref text,original_work_id text);
CREATE TABLE reality_internal.governed_employee_original_claims_v1(shift_id uuid,owner_id uuid,source_ref text,original_work_id text);
CREATE TABLE reality_internal.signed_maintenance_executor_claims_v1(shift_id uuid,owner_id uuid,source_ref text,state text,ci_independent_verified_at timestamptz);
CREATE TABLE reality_internal.shift_business_qualification_reviews_v1(incident_id uuid,owner_id uuid,shift_id uuid,source_ref text,
 status text,completed_at timestamptz,original_claim_count integer,prior_inquiry_count integer,reviewer text,receipt_sha256 text,
 original_job_completed boolean,repair_executed boolean,installation_authorized boolean,production_changed boolean);
CREATE TABLE reality_internal.owner_chat_existing_shift_wakes_v1(owner_id uuid,shift_id uuid,request_id uuid,conversation_id uuid,
 chat_source_ref text,queued_at timestamptz);
CREATE TABLE reality_internal.chat_work_handoffs_v1(owner_id uuid,request_id uuid,conversation_id uuid,message_id uuid,message_sha256 text,created_at timestamptz);
CREATE TABLE public.reality_chat_messages(id uuid,user_id uuid,request_id uuid,conversation_id uuid,role text,created_at timestamptz,content text);
CREATE FUNCTION reality_internal.read_current_qualification_learning_v1(uuid,uuid,uuid,text,bigint) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
CREATE FUNCTION reality_internal.read_terminal_universe_return_for_qualification_v1(uuid,uuid,text,text) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
CREATE FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
CREATE FUNCTION reality_internal.read_final_loop_child_approval_preflight_v1(uuid) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
CREATE FUNCTION reality_internal.reconcile_connector_qualification_proofs_v1(uuid) RETURNS integer LANGUAGE sql AS 'SELECT 0';
