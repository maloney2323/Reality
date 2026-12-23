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
    IF OLD.released_at IS NULL AND NEW.claim_id=OLD.claim_id THEN
     BEGIN
      PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
      FROM reality_internal.governed_signed_worker_release_wakes_v1 w
      JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
       AND r.status='COMPLETED' AND r.finished_at BETWEEN r.started_at AND NEW.released_at
      JOIN reality_internal.final_loop_resume_events_v1 e
       ON e.governed_wake_worker_run_id=r.run_id AND e.owner_id=w.owner_id AND e.shift_id=w.shift_id
       AND e.release_continuation_claim_id=w.release_claim_id AND e.state='SHADOW_OBSERVED'
       AND e.signal_next_action='VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'
       AND e.signal_next_action=ANY(w.registered_capabilities)
      JOIN reality_internal.governed_worker_release_approvals_v1 a
       ON a.claim_id=w.release_claim_id AND a.owner_id=w.owner_id AND a.shift_id=w.shift_id
       AND a.release_sha=w.running_release_sha AND a.capability_key=e.signal_next_action
       AND a.state='CLAIMED_ONCE' AND a.expires_at>pg_catalog.clock_timestamp()
       AND a.provider_alias_observed_at>=a.claimed_at
       AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
       AND a.runtime_scope @> pg_catalog.jsonb_build_object('exact_original_delivery_stage','SETTLE',
        'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
        'source_ref',e.source_ref,'production_changed',false)
      JOIN reality_internal.governed_employee_completion_warrants_v1 g
       ON g.owner_id=w.owner_id AND g.shift_id=w.shift_id AND g.state='ACTIVE'
      JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=g.owner_id AND s.shift_id=g.shift_id
       AND s.plan_fingerprint=g.plan_fingerprint AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
       AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
      CROSS JOIN LATERAL reality_internal.read_exact_general_original_return_for_qualification_v1(
       e.owner_id,e.shift_id,e.original_work_id,e.source_ref) AS t(proof)
      WHERE w.worker_lease_id=NEW.claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
       AND NEW.released_at<=OLD.lease_expires_at
       AND t.proof @> '{"execution_authorized":false,"replay_authorized":false,"read_only":true,"production_changed":false}'::jsonb
       AND t.proof#>>'{verified_experience,independent_verifier_worker_run_id}'=r.run_id::text
       AND t.proof#>>'{verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}' IS NOT NULL
      LIMIT 1;
     EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'SETTLEMENT_QUALIFICATION_PENDING_RECEIPT_RETAINED';
     END;
    END IF;
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL);
   END IF;
  ELSE
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED';
 END;
 RETURN NEW;
END $function$

;
REVOKE ALL ON FUNCTION reality_internal.on_final_loop_governed_wake_v1() FROM PUBLIC,anon,authenticated,service_role;
