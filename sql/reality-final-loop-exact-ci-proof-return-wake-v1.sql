-- Isolated benchmark candidate. No authorization, release activation, or replay is added.
DO $baseline$
BEGIN
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.pg_get_functiondef('reality_internal.on_final_loop_governed_wake_v1()'::regprocedure),'UTF8')),'hex') <> '8f94067bff53e6722a1c0498101c95bf9eff1a359bbbebd81c2bf864f3436e28'
 THEN RAISE EXCEPTION 'EXACT_CASE_CI_WAKE_BASELINE_CHANGED'; END IF;
END $baseline$;
CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE ledger_stage jsonb; demand record; child_return jsonb;
BEGIN
 -- The existing notifier stages this event inside its normal transport lock.
 -- The insert trigger must not re-enter the notifier on that same event.
 IF TG_TABLE_NAME='final_loop_resume_events_v1' THEN
  IF NEW.signal_kind='VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE' THEN RETURN NEW;END IF;
 END IF;
 -- Preserve reserved provider uncertainty on actual terminal worker records.
 -- No new notification route, no direct HTTP call, no execution grant.
 IF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
  IF OLD.status='STARTED' AND NEW.status IN ('COMPLETED','FAILED') THEN
   -- Retain terminal worker history even if incident projection fails.
   -- The existing lease release retries only this idempotent readback.
   BEGIN
    PERFORM reality_internal.reconcile_terminal_provider_reservation_v1(NEW.run_id);
   EXCEPTION WHEN query_canceled OR OTHERS THEN
    RAISE WARNING 'PROVIDER_RESERVATION_INCIDENT_PENDING_DURABLE_RESERVATION_RETAINED';
   END;
  END IF;
  -- An exact, observed diagnostic investigation has already returned its
  -- evidence. Do not make its terminal acknowledgement depend on another
  -- full graph reconciliation in the same transaction. The existing lease
  -- release still drives the governed continuation, with no new wake source.
  IF OLD.status='STARTED' AND NEW.status='COMPLETED'
   AND NEW.worker_stage='DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION'
   AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=NEW.run_id
     AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
     AND a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope @> '{"diagnostic_only":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
    WHERE ev.governed_wake_worker_run_id=NEW.run_id AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
     AND ev.state='SHADOW_OBSERVED' AND ev.observed_at<=NEW.finished_at)
   THEN RETURN NEW;END IF;
  -- Exact maintenance CI closeout: the independently stored result is
  -- a qualification demand, not authority to repeat CI or install repairs.
  IF OLD.status='STARTED' AND NEW.status='COMPLETED'
   AND NEW.worker_stage='EXACT_SIGNED_CASE_CI_VERIFIER' THEN
   SELECT min(e.shift_id::text)::uuid AS shift_id,count(*)::integer AS matches INTO demand
   FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.owner_maintenance_independent_case_ci_v1 ci
    ON ci.independently_reviewing_worker_run_id=NEW.run_id
    AND ci.owner_id=e.owner_id AND ci.shift_id=e.shift_id AND ci.source_ref=e.source_ref
   JOIN reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
    ON h.maintenance_id=ci.maintenance_id AND h.owner_id=e.owner_id AND h.shift_id=e.shift_id
    AND h.source_ref=e.source_ref AND h.existing_original_work_id=e.original_work_id
    AND h.handoff_receipt_sha256=ci.signed_repair_handoff_receipt_sha256
    AND h.source_epoch_receipt_sha256=ci.source_epoch_receipt_sha256
   JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
    ON m.incident_id=h.maintenance_id AND m.owner_id=e.owner_id AND m.claimed_shift_id=e.shift_id
    AND m.source_ref=e.source_ref AND m.independent_frozen_test_receipt_sha256=ci.case_specific_ci_receipt_sha256
    AND m.original_job_completed IS FALSE AND m.production_changed IS FALSE
   JOIN reality_internal.governed_worker_release_approvals_v1 a
    ON a.claim_id=e.release_continuation_claim_id AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id
    AND a.state='CLAIMED_ONCE' AND a.provider_alias_observed_at>=a.claimed_at
    AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
    AND a.release_sha=ci.corrected_release_sha
   JOIN reality_internal.governed_employee_shifts_v1 sh
    ON sh.shift_id=e.shift_id AND sh.owner_id=e.owner_id AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL
   WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.governed_wake_requested_at IS NOT NULL
    AND e.signal_kind IN ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT')
    AND e.signal_next_action='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'
    AND ci.case_specific_ci_receipt_sha256~'^sha256:[a-f0-9]{64}$'
    AND ci.reviewed_at BETWEEN NEW.started_at AND NEW.finished_at
    AND ci.source_epoch_frozen_red_verified IS TRUE AND ci.code_correction_green_verified IS TRUE
    AND ci.original_customer_job_completed IS FALSE AND ci.artifact_installation_authorized IS FALSE
    AND ci.production_changed IS FALSE;
   IF demand.matches=1 THEN
    BEGIN
     -- The existing qualifier recomputes the lawful next event; the existing
     -- lease release remains responsible for dispatch after singleflight.
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
    EXCEPTION WHEN query_canceled OR OTHERS THEN
     RAISE WARNING 'EXACT_CASE_CI_QUALIFICATION_PENDING_DURABLE_RECEIPT_RETAINED';
    END;
   END IF;
   RETURN NEW;
  END IF;
  -- Preserve the exact legacy trigger admission conditions.
  IF NOT (OLD.status='STARTED' AND NEW.status='COMPLETED'
   AND NEW.worker_stage IN ('SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION',
    'INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION',
    'SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','LEDGER_RETURN_RESPONSE_PUBLICATION',
    'TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION','DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION','DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION')) THEN RETURN NEW; END IF;
 END IF;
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
   IF NEW.capability_key='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;
   IF NEW.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND NEW.runtime_scope->>'diagnostic_only'='true' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;
   IF NEW.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL' THEN
    -- This is not an original-bound continuation. Do not synthesize one.
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;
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
   -- Every durably completed signed capability returns to the existing
   -- Qualifier under its witnessed owner/shift. No fixed next action, no
   -- replay of the consumed claim, and no new execution authority.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' THEN
    BEGIN
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
     FROM reality_internal.governed_signed_worker_release_wakes_v1 w
     WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$';
    EXCEPTION WHEN OTHERS THEN
     RAISE WARNING 'COMPLETED_CAPABILITY_QUALIFICATION_RETURN_PENDING';
    END;
   END IF;
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND EXISTS(SELECT 1
     FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.parent_continuation_stage IS NOT NULL) THEN
    PERFORM reality_internal.finish_final_loop_parent_continuation_v1(NEW.run_id);
    RETURN NEW;
   END IF;
   -- Restore the previously qualified technical-evidence -> original review return.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
    PERFORM reality_internal.stage_final_loop_verified_review_return_v1(NEW.run_id);
   END IF;
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='LEDGER_RETURN_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
     AND reality_internal.read_final_loop_release_successor_scope_v1(a.claim_id) IS NOT NULL;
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
   IF NEW.claim_id IS DISTINCT FROM OLD.claim_id THEN
    -- The old lease identity remains observable in OLD during replacement.
    PERFORM reality_internal.reconcile_expired_provider_worker_v1(
     OLD.claim_id,OLD.claimed_at,OLD.lease_expires_at,OLD.released_at);
   END IF;
   IF NEW.released_at IS NOT NULL AND OLD.released_at IS DISTINCT FROM NEW.released_at THEN
    PERFORM reality_internal.reconcile_terminal_provider_reservation_v1(w.worker_run_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_lease_id=NEW.claim_id;
    -- A lease-release event is the existing missed-wake recovery boundary.
    -- Never create a second scheduler or repeat a consumed claim.
    IF reality_internal.try_staged_parent_integration_recovery_v1(NULL,NULL)
    THEN RETURN NEW;END IF;
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL);
   END IF;
  ELSE
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN query_canceled OR OTHERS THEN
  -- A bounded continuation failure must not discard the outer durable
  -- acknowledgment. The existing watchdog reconciles the saved frontier.
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED SQLSTATE=%',SQLSTATE;
 END;
 RETURN NEW;
END $function$
;