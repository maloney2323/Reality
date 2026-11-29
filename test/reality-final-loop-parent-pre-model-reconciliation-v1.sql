-- Disposable PostgreSQL test of the real reconciliation function.
-- The existing canonical reader and notifier are stubbed only at their boundary.
BEGIN;
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(worker_key text PRIMARY KEY,released_at timestamptz,lease_expires_at timestamptz);
CREATE TABLE reality_internal.final_loop_resume_events_v1(event_id uuid PRIMARY KEY,state text,observed_at timestamptz,parent_continuation_stage text,governed_wake_worker_run_id uuid,governed_wake_request_id bigint,governed_wake_nonce text,governed_wake_queued_at timestamptz,predispatch_delivery_recovery_receipt jsonb,shift_id uuid,owner_id uuid,original_work_id text,source_ref text,release_continuation_claim_id uuid,continuity_head_sha256 text,continuity_revision bigint,previous_receipt_sha256 text,source_receipt_sha256 text,governed_wake_requested_at timestamptz);
CREATE TABLE reality_internal.final_loop_parent_integration_batches_v1(batch_id uuid PRIMARY KEY,phase text,claim_id uuid NOT NULL DEFAULT gen_random_uuid(),verifier_worker_run_id uuid,shift_id uuid,owner_id uuid,parent_original_work_id text,claim_started_at timestamptz,evidence jsonb,cross_scope_receipt_sha256 text,verified_at timestamptz,plan_id uuid,verified_child_receipts_sha256 text,source_manifest_sha256 text,acceptance_contract_sha256 text,updated_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid PRIMARY KEY,status text,finished_at timestamptz,worker_stage text,started_at timestamptz);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid PRIMARY KEY,state text,shift_id uuid,owner_id uuid,release_sha text,provider_alias_observed_deployment_id text,provider_alias_observed_at timestamptz,claimed_at timestamptz,previous_release_sha text,capability_key text,scheduled_alias text,runtime_scope jsonb,approval_receipt_sha256 text);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id uuid,release_claim_id uuid,running_release_sha text,shift_id uuid,owner_id uuid,operating_lane text);
CREATE TABLE reality_internal.final_loop_parent_deliveries_v1(plan_id uuid);
CREATE TABLE reality_internal.final_loop_transition_receipts_v1(worker_run_id uuid);
CREATE TABLE reality_internal.final_loop_child_review_work_v1(claimant_worker_run_id uuid,independent_verifier_run_id uuid,canonical_verify_invocation_run_id uuid);
CREATE TABLE reality_internal.fixture_notification_count(n int);
INSERT INTO reality_internal.fixture_notification_count VALUES(0);
CREATE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(uuid) RETURNS bigint LANGUAGE plpgsql AS $$BEGIN UPDATE reality_internal.fixture_notification_count SET n=n+1;RETURN 42;END$$;
CREATE FUNCTION reality_internal.read_final_loop_parent_continuation_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('stage','INTEGRATE_PREPARE','original_work_id','work:'||repeat('a',32),'prior_receipt_sha256','prior','qualifier_receipt_sha256','qualifier','source_manifest_sha256','manifest','acceptance_contract_sha256','acceptance')
 WHERE EXISTS(SELECT 1 FROM reality_internal.final_loop_parent_integration_batches_v1 WHERE phase='READY')
$$;
\ir ../sql/reality-final-loop-parent-pre-model-reconciliation-v1.sql
CREATE FUNCTION pg_temp.id(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$SELECT (lpad(n::text,8,'0')||'-1111-4111-8111-111111111111')::uuid$$;
INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES('preview-governed-employee-shift-worker','2026-11-29 01:44:25+00','2026-11-29 01:44:25+00');
INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(pg_temp.id(1),'SHADOW_PENDING',NULL,'INTEGRATE_PREPARE',pg_temp.id(2),10,'nonce','2026-11-29 01:44:17+00',NULL,pg_temp.id(3),pg_temp.id(4),'work:'||repeat('a',32),'https://github.com/maloney2323/Reality/pull/99',pg_temp.id(5),'head',21,'prior','qualifier',NULL);
INSERT INTO reality_internal.final_loop_parent_integration_batches_v1 VALUES(pg_temp.id(6),'CLAIMED',pg_temp.id(7),pg_temp.id(2),pg_temp.id(3),pg_temp.id(4),'work:'||repeat('a',32),'2026-11-29 01:44:22+00',NULL,NULL,NULL,pg_temp.id(8),'children','manifest','acceptance',NULL);
INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(pg_temp.id(2),'COMPLETED','2026-11-29 01:44:24+00','WORKER_RESPONSE_PUBLICATION','2026-11-29 01:44:18+00');
INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES
 (pg_temp.id(5),'CLAIMED_ONCE',pg_temp.id(3),pg_temp.id(4),repeat('a',40),'dpl_old','2026-11-29 01:44:16+00','2026-11-29 01:44:14+00',repeat('c',40),'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','reality-fixture.vercel.app','{}','approved'),
 (pg_temp.id(9),'CLAIMED_ONCE',pg_temp.id(3),pg_temp.id(4),repeat('b',40),'dpl_new','2026-11-29 01:44:30+00','2026-11-29 01:44:29+00',repeat('a',40),'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','reality-fixture.vercel.app',jsonb_build_object('target_deployment_id','dpl_new','original_work_id','work:'||repeat('a',32),'source_ref','https://github.com/maloney2323/Reality/pull/99','continuity_head_sha256','head','continuity_revision',21,'production_changed',false),'approved');
INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(pg_temp.id(2),pg_temp.id(5),repeat('a',40),pg_temp.id(3),pg_temp.id(4),'NORMAL_SIGNED_SHIFT');
DO $$
DECLARE w jsonb; h text; result jsonb;
BEGIN
 w:=jsonb_build_object('status','FINAL_LOOP_PARENT_INTEGRATION_PROVIDER_OR_PATCH_UNVERIFIED','log_source','VERCEL_RUNTIME_LOG','request_id','fixture-request-123','event_id',pg_temp.id(1),'batch_id',pg_temp.id(6),'worker_run_id',pg_temp.id(2),'integration_claim_id',pg_temp.id(7),'observed_at','2026-11-29 01:44:23+00','release_sha',repeat('a',40),'deployment_id','dpl_old');
 h:='sha256:'||encode(sha256(convert_to(w::text,'UTF8')),'hex');
 BEGIN
  PERFORM reality_internal.reconcile_parent_integration_pre_model_failure_v1(pg_temp.id(1),pg_temp.id(6),pg_temp.id(2),pg_temp.id(9),w,'bad');
  RAISE EXCEPTION 'BAD_WITNESS_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PARENT_INTEGRATION_EXACT_EXTERNAL_WITNESS_REQUIRED' THEN RAISE;END IF;END;
 INSERT INTO reality_internal.final_loop_transition_receipts_v1 VALUES(pg_temp.id(2));
 BEGIN
  PERFORM reality_internal.reconcile_parent_integration_pre_model_failure_v1(pg_temp.id(1),pg_temp.id(6),pg_temp.id(2),pg_temp.id(9),w,h);
  RAISE EXCEPTION 'OTHER_EFFECT_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PARENT_INTEGRATION_OTHER_EFFECT_PRESENT_NO_REPLAY' THEN RAISE;END IF;END;
 DELETE FROM reality_internal.final_loop_transition_receipts_v1;
 BEGIN
  PERFORM reality_internal.reconcile_parent_integration_pre_model_failure_v1(pg_temp.id(1),pg_temp.id(6),pg_temp.id(2),pg_temp.id(5),w,h);
  RAISE EXCEPTION 'OLD_RELEASE_REPLAY_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PARENT_INTEGRATION_CORRECTED_RELEASE_NOT_ACTIVE' THEN RAISE;END IF;END;
 result:=reality_internal.reconcile_parent_integration_pre_model_failure_v1(pg_temp.id(1),pg_temp.id(6),pg_temp.id(2),pg_temp.id(9),w,h);
 IF result->>'status'<>'PARENT_INTEGRATION_EXISTING_EVENT_RECONCILED' OR result->>'model_invocation_replay_authorized'<>'false' THEN RAISE EXCEPTION 'SAME_EVENT_RECONCILIATION_FAILED';END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=pg_temp.id(1) AND release_continuation_claim_id=pg_temp.id(9) AND governed_wake_worker_run_id IS NULL AND predispatch_delivery_recovery_receipt->>'old_claim_id'=pg_temp.id(7)::text AND predispatch_delivery_recovery_receipt->>'old_run_id'=pg_temp.id(2)::text)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_parent_integration_batches_v1 WHERE batch_id=pg_temp.id(6) AND phase='READY' AND claim_id IS NOT NULL AND claim_id<>pg_temp.id(7) AND verified_child_receipts_sha256='children')
 OR (SELECT n FROM reality_internal.fixture_notification_count)<>1 THEN RAISE EXCEPTION 'ORIGINAL_IDENTITY_OR_HISTORY_LOST';END IF;
 BEGIN
  PERFORM reality_internal.reconcile_parent_integration_pre_model_failure_v1(pg_temp.id(1),pg_temp.id(6),pg_temp.id(2),pg_temp.id(9),w,h);
  RAISE EXCEPTION 'RECONCILIATION_REPLAY_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'PARENT_INTEGRATION_PENDING_EVENT_NOT_EXACT' THEN RAISE;END IF;END;
END $$;
SELECT 'PARENT_INTEGRATION_RECONCILIATION_VERIFIED';
ROLLBACK;
