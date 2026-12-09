BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.final_loop_resume_events_v1(event_id uuid,owner_id uuid,shift_id uuid,
 original_work_id text,source_ref text,continuity_head_sha256 text,continuity_revision bigint,
 release_continuation_claim_id uuid,governed_wake_worker_run_id uuid,governed_wake_request_id bigint,governed_wake_nonce uuid,
 signal_next_action text,signal_kind text,state text,source_receipt_sha256 text,previous_receipt_sha256 text,
 event_causality_sha256 text,observed_at timestamptz);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(owner_id uuid,shift_id uuid,worker_run_id uuid,
 running_release_sha text,worker_lease_id uuid,release_claim_id uuid,operating_lane text,registered_capabilities text[],running_release_ref text);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,worker_key text,
 released_at timestamptz,claimed_at timestamptz,lease_expires_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,started_at timestamptz,finished_at timestamptz);
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(owner_id uuid,shift_id uuid,incident_id uuid,
 phase text,investigation_receipt_sha256 text,source_evidence jsonb,repair_executed boolean,installation_authorized boolean,production_changed boolean);
CREATE TABLE reality_internal.shift_continuity_recovery_actions_v1(owner_id uuid,shift_id uuid,incident_id uuid,
 investigation_receipt_sha256 text,review_worker_run_id uuid,action_worker_run_id uuid,review_recorded_at timestamptz,
 independent_review_receipt_sha256 text);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid,owner_id uuid,shift_id uuid,state text,
 release_sha text,release_ref text,capability_key text,runtime_scope jsonb,claimed_at timestamptz,provider_alias_observed_at timestamptz,
 provider_alias_observed_deployment_id text,scheduled_alias text);
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid,owner_id uuid);
CREATE TABLE reality_internal.governed_employee_shift_worker_pulses_v1(shift_id uuid,owner_id uuid,last_worker_status text,
 last_worker_seen_at timestamptz);
CREATE TABLE reality_internal.genuine_capability_queue_v1(trigger_id uuid PRIMARY KEY,owner_id uuid,source_kind text,
 phase text,updated_at timestamptz,qualification_receipt jsonb,source_ref text,original_work_id text);
CREATE TABLE reality_internal.chat_goal_scope_fixture(attempt_id uuid primary key,context jsonb);
CREATE FUNCTION reality_internal.signed_chat_goal_context_v1(uuid)
RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT context FROM reality_internal.chat_goal_scope_fixture WHERE attempt_id=$1 $$;
CREATE FUNCTION reality_internal.signed_chat_goal_shift_lineage_v1(jsonb,uuid)
RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT true $$;
CREATE FUNCTION reality_internal.signed_chat_goal_active_shift_v1(uuid,uuid)
RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT true $$;
CREATE TABLE reality_internal.exact_recovery_guard_fixture(shift_id uuid PRIMARY KEY,guard jsonb);
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT guard FROM reality_internal.exact_recovery_guard_fixture WHERE shift_id=$1 $$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
