-- Reuse the existing immutable resume event and governed wake trigger.
-- No new executor, scheduling loop, release authority or provider publication.
-- An administrator stages independently retrieved evidence only; the existing
-- exact owner approval and observed successor release remain mandatory.
ALTER TABLE reality_internal.final_loop_resume_events_v1
 ADD COLUMN IF NOT EXISTS parent_pre_model_recovery_witness jsonb;

CREATE OR REPLACE FUNCTION reality_internal.freeze_final_loop_predispatch_recovery_v1()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $fn$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.parent_pre_model_recovery_witness IS NOT NULL OR NEW.predispatch_delivery_recovery_receipt IS NOT NULL
  THEN RAISE EXCEPTION 'FINAL_LOOP_RECOVERY_EVIDENCE_MUST_BE_STAGED_AFTER_INSERT';END IF;
  RETURN NEW;
 END IF;
 IF OLD.predispatch_delivery_recovery_receipt IS NULL AND NEW.predispatch_delivery_recovery_receipt IS NOT NULL AND current_user<>'postgres'
 THEN RAISE EXCEPTION 'FINAL_LOOP_PREDISPATCH_RECOVERY_ADMIN_ONLY'; END IF;
 IF OLD.predispatch_delivery_recovery_receipt IS NOT NULL
  AND NEW.predispatch_delivery_recovery_receipt IS DISTINCT FROM OLD.predispatch_delivery_recovery_receipt
 THEN RAISE EXCEPTION 'FINAL_LOOP_PREDISPATCH_RECOVERY_RECEIPT_IMMUTABLE'; END IF;
 IF OLD.parent_pre_model_recovery_witness IS DISTINCT FROM NEW.parent_pre_model_recovery_witness THEN
  IF current_user<>'postgres' THEN RAISE EXCEPTION 'PARENT_RECOVERY_WITNESS_ADMIN_ONLY';END IF;
  IF OLD.parent_pre_model_recovery_witness IS NOT NULL THEN RAISE EXCEPTION 'PARENT_RECOVERY_WITNESS_IMMUTABLE';END IF;
 END IF;
 RETURN NEW;
END $fn$;
DROP TRIGGER IF EXISTS freeze_final_loop_predispatch_recovery_v1 ON reality_internal.final_loop_resume_events_v1;
CREATE TRIGGER freeze_final_loop_predispatch_recovery_v1 BEFORE INSERT OR UPDATE
 ON reality_internal.final_loop_resume_events_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.freeze_final_loop_predispatch_recovery_v1();

-- Staging does not consume a claim, grant authority, or dispatch any work.
CREATE OR REPLACE FUNCTION reality_internal.stage_parent_integration_pre_model_witness_v1(
 p_event_id uuid,p_batch_id uuid,p_failed_run_id uuid,p_target_release_sha text,
 p_provider_witness jsonb,p_witness_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE e record;b record;a record;r record;candidate jsonb;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'PARENT_RECOVERY_WITNESS_ADMIN_ONLY';END IF;
 IF p_target_release_sha IS NULL OR p_target_release_sha !~ '^[a-f0-9]{40}$'
 OR p_provider_witness IS NULL OR pg_catalog.jsonb_typeof(p_provider_witness)<>'object'
 OR pg_catalog.length(p_provider_witness::text)>8000
 OR p_witness_sha256 IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_provider_witness::text,'UTF8')),'hex')
 OR p_provider_witness->>'status' IS DISTINCT FROM 'FINAL_LOOP_PARENT_INTEGRATION_PROVIDER_OR_PATCH_UNVERIFIED'
 OR p_provider_witness->>'log_source' IS DISTINCT FROM 'VERCEL_RUNTIME_LOG'
 OR p_provider_witness->>'event_id' IS DISTINCT FROM p_event_id::text
 OR p_provider_witness->>'batch_id' IS DISTINCT FROM p_batch_id::text
 OR p_provider_witness->>'worker_run_id' IS DISTINCT FROM p_failed_run_id::text
 OR coalesce(p_provider_witness->>'request_id','') !~ '^[A-Za-z0-9_-]{10,160}$'
 THEN RAISE EXCEPTION 'PARENT_RECOVERY_EXACT_EXTERNAL_WITNESS_REQUIRED';END IF;
 SELECT * INTO e FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=p_event_id FOR UPDATE;
 IF NOT FOUND OR e.state<>'SHADOW_PENDING' OR e.observed_at IS NOT NULL
 OR e.parent_continuation_stage IS DISTINCT FROM 'INTEGRATE_PREPARE'
 OR e.governed_wake_worker_run_id IS DISTINCT FROM p_failed_run_id
 OR e.predispatch_delivery_recovery_receipt IS NOT NULL
 THEN RAISE EXCEPTION 'PARENT_RECOVERY_PENDING_EVENT_REQUIRED';END IF;
 SELECT * INTO b FROM reality_internal.final_loop_parent_integration_batches_v1 WHERE batch_id=p_batch_id;
 IF NOT FOUND OR b.phase<>'CLAIMED' OR b.verifier_worker_run_id IS DISTINCT FROM p_failed_run_id
 OR b.shift_id<>e.shift_id OR b.owner_id<>e.owner_id OR b.parent_original_work_id<>e.original_work_id
 OR b.claim_id IS NULL OR b.evidence IS NOT NULL OR b.cross_scope_receipt_sha256 IS NOT NULL OR b.verified_at IS NOT NULL
 OR p_provider_witness->>'integration_claim_id' IS DISTINCT FROM b.claim_id::text
 THEN RAISE EXCEPTION 'PARENT_RECOVERY_EXACT_BATCH_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.signed_worker_actual_runs_v1 WHERE run_id=p_failed_run_id;
 IF NOT FOUND OR r.status<>'COMPLETED' OR r.finished_at IS NULL OR r.worker_stage<>'WORKER_RESPONSE_PUBLICATION'
 OR p_provider_witness->>'observed_at' IS NULL
 OR (p_provider_witness->>'observed_at')::timestamptz NOT BETWEEN b.claim_started_at AND r.finished_at
 THEN RAISE EXCEPTION 'PARENT_RECOVERY_TERMINAL_RUN_REQUIRED';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=e.release_continuation_claim_id;
 IF NOT FOUND OR a.state<>'CLAIMED_ONCE' OR a.shift_id<>e.shift_id OR a.owner_id<>e.owner_id
 OR a.release_sha=p_target_release_sha OR a.provider_alias_observed_at IS NULL
 OR p_provider_witness->>'release_sha' IS DISTINCT FROM a.release_sha
 OR p_provider_witness->>'deployment_id' IS DISTINCT FROM a.provider_alias_observed_deployment_id
 THEN RAISE EXCEPTION 'PARENT_RECOVERY_PRIOR_RELEASE_REQUIRED';END IF;
 candidate:=pg_catalog.jsonb_build_object('batch_id',p_batch_id,'failed_run_id',p_failed_run_id,
 'target_release_sha',p_target_release_sha,'prior_release_claim_id',a.claim_id,
 'provider_witness',p_provider_witness,'witness_sha256',p_witness_sha256,
 'external_operator_witness_independently_validated_by_database',false);
 IF e.parent_pre_model_recovery_witness IS NOT NULL THEN
  IF e.parent_pre_model_recovery_witness IS DISTINCT FROM candidate THEN RAISE EXCEPTION 'PARENT_RECOVERY_WITNESS_IMMUTABLE';END IF;
 ELSE
  UPDATE reality_internal.final_loop_resume_events_v1 SET parent_pre_model_recovery_witness=candidate WHERE event_id=p_event_id;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status','PARENT_RECOVERY_WITNESS_STAGED_AWAITING_EXISTING_RELEASE_AUTHORITY',
 'event_id',p_event_id,'target_release_sha',p_target_release_sha,'new_owner_authority',false,'wake_dispatched',false,'original_job_completed',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.stage_parent_integration_pre_model_witness_v1(uuid,uuid,uuid,text,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

-- The existing observed-release/lease-release trigger is the only automatic
-- caller. No arbitrary witness, provider credential, or approval enters here.
CREATE OR REPLACE FUNCTION reality_internal.try_staged_parent_integration_recovery_v1(
 p_shift_id uuid,p_successor_claim_id uuid
) RETURNS boolean LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE candidate record; result jsonb;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'PARENT_RECOVERY_TRIGGER_ONLY';END IF;
 SELECT e.event_id,e.parent_pre_model_recovery_witness AS witness,a.claim_id AS successor
 INTO candidate
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a
 ON a.shift_id=e.shift_id AND a.owner_id=e.owner_id
 AND a.release_sha=e.parent_pre_model_recovery_witness->>'target_release_sha'
 WHERE e.state='SHADOW_PENDING' AND e.parent_continuation_stage='INTEGRATE_PREPARE'
 AND e.parent_pre_model_recovery_witness IS NOT NULL AND e.predispatch_delivery_recovery_receipt IS NULL
 AND e.release_continuation_claim_id::text=e.parent_pre_model_recovery_witness->>'prior_release_claim_id'
 AND a.state='CLAIMED_ONCE' AND a.approval_receipt_sha256 IS NOT NULL AND a.provider_alias_observed_at IS NOT NULL
 AND (p_shift_id IS NULL OR e.shift_id=p_shift_id)
 AND (p_successor_claim_id IS NULL OR a.claim_id=p_successor_claim_id)
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
 WHERE newer.shift_id=a.shift_id AND newer.owner_id=a.owner_id AND newer.capability_key=a.capability_key
 AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 ORDER BY a.provider_alias_observed_at LIMIT 1;
 IF NOT FOUND THEN RETURN false;END IF;
 -- All original scope, no-effect, released lease, and child receipt checks
 -- remain in the independently tested PR #490 function. It dispatches once.
 result:=reality_internal.reconcile_parent_integration_pre_model_failure_v1(
 candidate.event_id,(candidate.witness->>'batch_id')::uuid,(candidate.witness->>'failed_run_id')::uuid,
 candidate.successor,candidate.witness->'provider_witness',candidate.witness->>'witness_sha256');
 RETURN coalesce(result->>'status'='PARENT_INTEGRATION_EXISTING_EVENT_RECONCILED',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.try_staged_parent_integration_recovery_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE ledger_stage jsonb; demand record; child_return jsonb;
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
  IF TG_TABLE_NAME='final_loop_child_approval_packets_v1' THEN
   -- Exact authenticated approval is a proof demand, never a direct model call.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
    AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
  ELSIF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
   -- An exact staged operator witness can be consumed only after the
   -- already-authorized successor release is independently observed.
   -- The existing reconciliation function owns the single notifier call.
   IF reality_internal.try_staged_parent_integration_recovery_v1(NEW.shift_id,NEW.claim_id)
   THEN RETURN NEW;END IF;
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
  ELSIF TG_TABLE_NAME='final_loop_parent_deliveries_v1' THEN
   -- A new external publication approval is a distinct proof demand.
   IF NEW.status='APPROVED_ONCE' AND OLD.status='AWAITING_EXACT_PUBLICATION_APPROVAL' THEN
    PERFORM reality_internal.stage_final_loop_parent_continuation_v1(a.claim_id)
    FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
   END IF;
  ELSIF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND EXISTS(SELECT 1
     FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.parent_continuation_stage IS NOT NULL) THEN
    PERFORM reality_internal.finish_final_loop_parent_continuation_v1(NEW.run_id);
    RETURN NEW;
   END IF;
   -- Return the actual independent receipt on the same signed completion.
   -- No model call, worker dispatch, new authority or parent settlement.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' THEN
    FOR demand IN SELECT DISTINCT e.shift_id,e.original_work_id,e.continuity_head_sha256,e.continuity_revision
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.final_loop_child_review_work_v1 c ON c.independent_verifier_run_id=NEW.run_id
      AND c.canonical_verify_invocation_run_id=NEW.run_id AND c.shift_id=e.shift_id
      AND c.parent_original_work_id=e.original_work_id AND c.phase='INDEPENDENTLY_VERIFIED'
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     child_return:=public.reality_return_final_loop_invocation_observations_v1(demand.shift_id,
       demand.original_work_id,NEW.run_id,demand.continuity_head_sha256,demand.continuity_revision);
    END LOOP;
   END IF;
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
   -- A returned preparation or independently verified receipt may
   -- stage exactly one subsequent event; all checks are repeated.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('LEDGER_RETURN_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION') THEN
    PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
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
    -- A lease-release event is the existing missed-wake recovery boundary.
    -- Never create a second scheduler or repeat a consumed claim.
    IF reality_internal.try_staged_parent_integration_recovery_v1(NULL,NULL)
    THEN RETURN NEW;END IF;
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
