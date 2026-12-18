-- Ephemeral PostgreSQL only. Represents native catalog columns used by the
-- scoped policy; no production definitions or data are changed by this test.
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE public.universe_events(
 "payload" jsonb,
 "event_id" uuid,
 "created_at" timestamp with time zone,
 "event_kind" text,
 "provenance" jsonb,
 "entity_type" text,
 "worldline_id" uuid,
 "epistemic_status" text,
 "continuity_root_id" uuid
);
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 "state" text,
 "event_id" uuid,
 "owner_id" uuid,
 "shift_id" uuid,
 "created_at" timestamp with time zone,
 "source_ref" text,
 "signal_kind" text,
 "original_work_id" text,
 "signal_next_action" text,
 "continuity_revision" bigint,
 "governed_wake_nonce" uuid,
 "source_receipt_sha256" text,
 "continuity_head_sha256" text,
 "event_causality_sha256" text,
 "previous_receipt_sha256" text,
 "governed_wake_request_id" bigint,
 "governed_wake_worker_run_id" uuid,
 "release_continuation_claim_id" uuid
);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 "mode" text,
 "state" text,
 "owner_id" uuid,
 "shift_id" uuid,
 "source_scope" jsonb,
 "authorized_at" timestamp with time zone,
 "plan_fingerprint" text
);
CREATE TABLE reality_internal.governed_employee_original_claims_v1(
 "phase" text,
 "claim_id" uuid,
 "owner_id" uuid,
 "shift_id" uuid,
 "created_at" timestamp with time zone,
 "source_ref" text,
 "original_work_id" text,
 "source_proof_sha256" text
);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(
 "state" text,
 "attempts" integer,
 "claim_id" uuid,
 "shift_id" uuid,
 "claimed_at" timestamp with time zone,
 "source_ref" text,
 "step_index" smallint,
 "proof_sha256" text,
 "source_status" text
);
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 "status" text,
 "owner_id" uuid,
 "shift_id" uuid,
 "closed_at" timestamp with time zone,
 "created_at" timestamp with time zone,
 "authorized_at" timestamp with time zone,
 "planned_end_at" timestamp with time zone,
 "plan_fingerprint" text,
 "planned_start_at" timestamp with time zone
);
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1(
 "outcome" text,
 "owner_id" uuid,
 "shift_id" uuid,
 "receipt_id" uuid,
 "source_ref" text,
 "recorded_at" timestamp with time zone,
 "original_work_id" text,
 "production_changed" boolean,
 "source_proof_sha256" text,
 "final_evidence_sha256" text
);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 "claim_id" uuid,
 "claimed_at" timestamp with time zone,
 "worker_key" text,
 "released_at" timestamp with time zone,
 "lease_expires_at" timestamp with time zone
);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 "owner_id" uuid,
 "shift_id" uuid,
 "recorded_at" timestamp with time zone,
 "worker_run_id" uuid,
 "operating_lane" text,
 "worker_lease_id" uuid,
 "release_claim_id" uuid,
 "running_release_ref" text,
 "running_release_sha" text,
 "registered_capabilities" text[]
);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 "state" text,
 "claim_id" uuid,
 "owner_id" uuid,
 "shift_id" uuid,
 "claimed_at" timestamp with time zone,
 "release_ref" text,
 "release_sha" text,
 "runtime_scope" jsonb,
 "capability_key" text,
 "scheduled_alias" text,
 "provider_alias_observed_at" timestamp with time zone,
 "provider_alias_observed_deployment_id" text
);
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(
 "phase" text,
 "claim_id" uuid,
 "owner_id" uuid,
 "created_at" timestamp with time zone,
 "source_ref" text,
 "incident_id" uuid,
 "origin_shift_id" uuid,
 "claimed_shift_id" uuid,
 "maintenance_kind" text,
 "production_changed" boolean,
 "original_job_completed" boolean,
 "independent_review_status" text,
 "original_customer_work_id" text,
 "independent_review_receipt_sha256" text,
 "independent_frozen_test_receipt_sha256" text
);
CREATE TABLE reality_internal.owner_maintenance_external_regression_evidence_v1(
 "owner_id" uuid,
 "shift_id" uuid,
 "source_ref" text,
 "github_run_id" bigint,
 "maintenance_id" uuid,
 "staging_receipt_sha256" text,
 "source_epoch_receipt_sha256" text
);
CREATE TABLE reality_internal.owner_maintenance_external_regression_signed_reviews_v1(
 "owner_id" uuid,
 "shift_id" uuid,
 "source_ref" text,
 "github_run_id" bigint,
 "worker_run_id" uuid,
 "maintenance_id" uuid,
 "evidence_verdict" text,
 "final_receipt_sha256" text,
 "staging_receipt_sha256" text,
 "source_epoch_receipt_sha256" text
);
CREATE TABLE reality_internal.owner_maintenance_independent_case_ci_v1(
 "owner_id" uuid,
 "shift_id" uuid,
 "source_ref" text,
 "github_run_id" bigint,
 "maintenance_id" uuid,
 "production_changed" boolean,
 "source_epoch_receipt_sha256" text,
 "case_specific_ci_receipt_sha256" text
);
CREATE TABLE reality_internal.owner_maintenance_signed_repair_handoffs_v1(
 "owner_id" uuid,
 "shift_id" uuid,
 "source_ref" text,
 "recorded_at" timestamp with time zone,
 "maintenance_id" uuid,
 "origin_shift_id" uuid,
 "production_changed" boolean,
 "handoff_receipt_sha256" text,
 "original_job_completed" boolean,
 "installation_authorized" boolean,
 "existing_original_work_id" text,
 "source_epoch_receipt_sha256" text,
 "independent_baseline_receipt_sha256" text,
 "independent_diagnostic_receipt_sha256" text
);
CREATE TABLE reality_internal.riley_pr_review_originals_v1(
 "phase" text,
 "attempts" integer,
 "claim_id" uuid,
 "owner_id" uuid,
 "shift_id" uuid,
 "created_at" timestamp with time zone,
 "source_ref" text,
 "original_work_id" text,
 "model_response_id" text,
 "provider_comment_id" bigint,
 "source_proof_sha256" text
);
CREATE TABLE reality_internal.signed_maintenance_ci_source_epochs_v1(
 "owner_id" uuid,
 "shift_id" uuid,
 "source_ref" text,
 "recorded_at" timestamp with time zone,
 "epoch_status" text,
 "worker_run_id" uuid,
 "maintenance_id" uuid,
 "receipt_sha256" text,
 "independent_review_receipt_sha256" text
);
CREATE TABLE reality_internal.signed_original_lineage_packets_v1(
 "state" text,
 "evidence" jsonb,
 "owner_id" uuid,
 "shift_id" uuid,
 "packet_id" uuid,
 "created_at" timestamp with time zone,
 "source_ref" text,
 "maintenance_id" uuid,
 "evidence_sha256" text,
 "source_claim_id" uuid,
 "original_work_id" text,
 "production_changed" boolean,
 "installation_authorized" boolean,
 "original_customer_claim_admitted" boolean,
 "independent_final_receipt_verified" boolean,
 "canonical_customer_original_verified" boolean
);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(
 "run_id" uuid,
 "status" text,
 "started_at" timestamp with time zone,
 "finished_at" timestamp with time zone
);
ALTER TABLE reality_internal.signed_original_lineage_packets_v1
 ALTER COLUMN packet_id SET DEFAULT gen_random_uuid(),ALTER COLUMN created_at SET DEFAULT now(),
 ALTER COLUMN original_customer_claim_admitted SET DEFAULT false,ALTER COLUMN canonical_customer_original_verified SET DEFAULT false,
 ALTER COLUMN independent_final_receipt_verified SET DEFAULT false,ALTER COLUMN installation_authorized SET DEFAULT false,
 ALTER COLUMN production_changed SET DEFAULT false,
 ADD UNIQUE(shift_id,original_work_id,source_ref,source_claim_id);
CREATE TABLE reality_internal.lineage_shared_guard_fixture(shift_id uuid PRIMARY KEY,guard jsonb);
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT guard FROM reality_internal.lineage_shared_guard_fixture WHERE shift_id=$1 $$;
CREATE FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,uuid,text)
RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT NULL::jsonb $$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT ON public.universe_events TO service_role;
