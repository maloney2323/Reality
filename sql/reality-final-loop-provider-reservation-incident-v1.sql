-- Existing terminal worker receipt -> durable same-original incident.
-- No provider call, event claim, review verdict, new authority or scheduler.
-- Requires the original reservation migration and existing incident ledger.
BEGIN;
-- A lost acknowledgement is not a verified provider failure. The existing
-- watchdog or expired-lease replacement may reconcile only the exact signed
-- run whose reserved attempt is bound to that lease. The old provider
-- attempt remains RESERVED_RECONCILE_ONLY even if the process later responds.

-- Monotonic run fencing generation; legacy runs begin at generation one.
ALTER TABLE reality_internal.signed_worker_actual_runs_v1
 ADD COLUMN IF NOT EXISTS lease_epoch bigint NOT NULL DEFAULT 1;
-- Existing lease observer: missing liveness is not proof of effect absence.
CREATE OR REPLACE FUNCTION reality_internal.reconcile_expired_signed_worker_v1(
 p_lease_id uuid,p_claimed_at timestamptz,p_expires_at timestamptz,p_released_at timestamptz)
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $expired_signed$
DECLARE k record; ev record; base jsonb; detail jsonb; receipt jsonb; source jsonb; digest text; incident_key text;
 n integer; count_bound integer; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF current_user<>'postgres' OR p_lease_id IS NULL OR p_released_at IS NOT NULL
  OR p_claimed_at IS NULL OR p_expires_at IS NULL OR p_expires_at<=p_claimed_at OR p_expires_at>now_at
 THEN RETURN 0;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
  JOIN reality_internal.owner_business_original_effect_approvals_v1 b ON b.reserved_worker_run_id=w.worker_run_id
   AND b.owner_id=w.owner_id AND b.shift_id=w.shift_id
  WHERE w.worker_lease_id=p_lease_id AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY')
 THEN RETURN 0;END IF;
 SELECT count(*)::integer INTO count_bound FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_lease_id=p_lease_id;
 IF count_bound<>1 THEN RETURN 0;END IF;
 SELECT r.run_id,r.lease_epoch,r.started_at,r.worker_stage,w.owner_id,w.shift_id,w.release_claim_id,w.running_release_sha,
  w.release_receipt_sha256,w.registered_capabilities,a.runtime_scope
 INTO k FROM reality_internal.governed_signed_worker_release_wakes_v1 w
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
  AND r.status='STARTED' AND r.finished_at IS NULL AND r.interrupted_evidence_failure_v1 IS NULL
  AND r.started_at>=p_claimed_at AND r.started_at<=w.recorded_at AND w.recorded_at<=p_expires_at
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.release_sha=w.running_release_sha
  AND a.release_ref=w.running_release_ref AND a.state='CLAIMED_ONCE' AND a.capability_key=ANY(w.registered_capabilities)
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_at<=r.started_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'owner_id'=w.owner_id::text AND a.runtime_scope->>'shift_id'=w.shift_id::text
  AND a.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
  AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
  AND a.runtime_scope->>'production_changed'='false'
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=w.owner_id AND s.shift_id=w.shift_id
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
 WHERE w.worker_lease_id=p_lease_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 AND w.release_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|',w.worker_run_id::text,w.owner_id::text,w.shift_id::text,w.running_release_sha,
   w.running_release_ref,w.release_claim_id::text,pg_catalog.array_to_string(w.registered_capabilities,',')),'UTF8')),'hex')
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.claim_id=p_lease_id AND (l.released_at IS NOT NULL OR l.claimed_at<>p_claimed_at OR l.lease_expires_at<>p_expires_at OR l.lease_expires_at>now_at))
 FOR UPDATE OF r;
 IF NOT FOUND THEN RETURN 0;END IF;
 SELECT e.* INTO ev FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.governed_wake_worker_run_id=k.run_id AND e.release_continuation_claim_id=k.release_claim_id
  AND e.owner_id=k.owner_id AND e.shift_id=k.shift_id
  AND e.original_work_id=k.runtime_scope->>'original_work_id' AND e.source_ref=k.runtime_scope->>'source_ref'
  AND e.continuity_head_sha256=k.runtime_scope->>'continuity_head_sha256'
  AND e.continuity_revision::text=k.runtime_scope->>'continuity_revision'
  AND e.governed_wake_request_id IS NOT NULL AND e.governed_wake_nonce IS NOT NULL
  AND e.event_causality_sha256~'^sha256:[a-f0-9]{64}$' AND e.governed_wake_queued_at<=k.started_at
  AND (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 z WHERE z.governed_wake_worker_run_id=k.run_id)=1;
 detail:=pg_catalog.jsonb_build_object(
  'schema','reality-signed-worker-interruption-v1','reason','LEASE_EXPIRED_UNSETTLED',
  'run_id',k.run_id,'worker_stage',k.worker_stage,'started_at',k.started_at,
  'owner_id',k.owner_id,'shift_id',k.shift_id,'original_work_id',k.runtime_scope->>'original_work_id',
  'source_ref',k.runtime_scope->>'source_ref','continuity_root_id',k.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',k.runtime_scope->>'continuity_head_sha256','continuity_revision',k.runtime_scope->>'continuity_revision',
  'lease_epoch',k.lease_epoch,'superseding_lease_epoch',k.lease_epoch+1,
  'lease_claim_id',p_lease_id,'lease_claimed_at',p_claimed_at,'lease_expires_at',p_expires_at,
  'release_claim_id',k.release_claim_id,'release_sha',k.running_release_sha,'release_receipt_sha256',k.release_receipt_sha256,
  'registered_capabilities',k.registered_capabilities,'event_id',ev.event_id,'event_state',ev.state,
  'signal_kind',ev.signal_kind,'signal_next_action',ev.signal_next_action,
  'event_causality_sha256',ev.event_causality_sha256,'source_receipt_sha256',ev.source_receipt_sha256,
  'previous_receipt_sha256',ev.previous_receipt_sha256,'network_request_id',ev.governed_wake_request_id,
  'observed_at',now_at,'worker_liveness_lost',true,'worker_terminal_acknowledgement_observed',false,
  'worker_outcome','OUTCOME_UNKNOWN','root_cause_verified',false,'provider_outcome_verified',false,
  'provider_nonexecution_verified',false,'prior_attempt_cannot_commit',false,
  'investigation_only',true,'execution_authorized',false,'replay_authorized',false,
  'new_attempt_authorized',false,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 receipt:=detail||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(detail::text,'UTF8')),'hex'));
 IF ev.event_id IS NOT NULL AND pg_catalog.to_regprocedure('reality_internal.read_qualifier_architecture_recovery_demand_v1(uuid)') IS NOT NULL THEN
  SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('evidence_key',d.evidence_key,'evidence',d.source_evidence))->0
  INTO count_bound,base FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(k.shift_id) d
  WHERE d.owner_id=k.owner_id AND d.shift_id=k.shift_id
   AND d.source_evidence->>'blocker_code'='QUALIFIER_SOURCE_LINEAGE_CONNECTION_UNVERIFIED'
   AND d.source_evidence->>'diagnostic_scope'='EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY'
   AND d.source_evidence->>'original_work_id'=ev.original_work_id AND d.source_evidence->>'source_ref'=ev.source_ref
   AND d.source_evidence->>'continuity_head_sha256'=ev.continuity_head_sha256
   AND d.source_evidence->>'continuity_revision'=ev.continuity_revision::text
   AND d.source_evidence->>'continuity_root_id'=k.runtime_scope->>'continuity_root_id';
  IF count_bound<>1 THEN base:=NULL;END IF;
 END IF;
 IF base IS NOT NULL THEN
  source:=(base->'evidence')||pg_catalog.jsonb_build_object('blocker_code','LEASE_EXPIRED_UNSETTLED',
   'interrupted_operation_receipt',receipt,'prior_qualified_demand_key',base->>'evidence_key',
   'worker_outcome','OUTCOME_UNKNOWN','provider_outcome_verified',false,'provider_nonexecution_verified',false,
   'prior_attempt_cannot_commit',false,'new_attempt_authorized',false);
 ELSE
  source:=detail||pg_catalog.jsonb_build_object('blocker_code','LEASE_EXPIRED_UNSETTLED','interrupted_operation_receipt',receipt,
   'next_action','RECONCILE_EXACT_EFFECT_AND_INVESTIGATE_NO_REPLAY','source_qualification_verified',false);
 END IF;
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(source::text,'UTF8')),'hex');
 incident_key:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.concat_ws('|','signed-worker-lease-expired',k.owner_id,k.shift_id,k.run_id,p_lease_id),'UTF8')),'hex');
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='FAILED',finished_at=now_at,interrupted_evidence_failure_v1=receipt,lease_epoch=lease_epoch+1
 WHERE run_id=k.run_id AND lease_epoch=k.lease_epoch AND status='STARTED' AND finished_at IS NULL AND interrupted_evidence_failure_v1 IS NULL;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RETURN 0;END IF;
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,evidence_sha256,source_claim_id,error_summary,source_evidence,
  phase,first_detected_at,last_observed_at,observation_count,investigation_attempts,investigation_failure_history,repair_executed,installation_authorized,production_changed)
 VALUES(k.owner_id,k.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',incident_key,digest,p_lease_id,
  'Signed worker lease expired without terminal acknowledgement. Reconcile effects and investigate without replay.',
  source,'DETECTED',now_at,now_at,1,0,'[]'::jsonb,false,false,false)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'SIGNED_INTERRUPTION_INCIDENT_ATOMIC_ADMISSION_FAILED';END IF;
 RETURN 1;
END $expired_signed$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_expired_signed_worker_v1(uuid,timestamptz,timestamptz,timestamptz) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.reconcile_expired_provider_worker_v1(
 p_lease_id uuid,p_claimed_at timestamptz,p_expires_at timestamptz,p_released_at timestamptz
) RETURNS integer LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $$
DECLARE p record; run record; detail jsonb; now_at timestamptz:=pg_catalog.clock_timestamp(); n integer;
BEGIN
 IF current_user<>'postgres' OR p_lease_id IS NULL OR p_released_at IS NOT NULL
 OR p_claimed_at IS NULL OR p_expires_at IS NULL OR p_expires_at<=p_claimed_at
 OR p_expires_at>now_at THEN RETURN 0; END IF;
 SELECT b.*,w.worker_run_id,w.release_receipt_sha256,w.release_claim_id,w.running_release_sha
 INTO p FROM reality_internal.governed_signed_worker_release_wakes_v1 w
 JOIN reality_internal.owner_business_original_effect_approvals_v1 b
  ON b.reserved_worker_run_id=w.worker_run_id AND b.owner_id=w.owner_id AND b.shift_id=w.shift_id
 WHERE w.worker_lease_id=p_lease_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND b.provider_attempt_scope IS NOT NULL AND b.provider_reservation_binding IS NOT NULL
 AND b.provider_reservation_binding->>'publisher_worker_lease_id'=p_lease_id::text
 AND b.provider_reservation_binding->>'publisher_worker_run_id'=w.worker_run_id::text
 AND b.provider_reservation_binding->>'release_receipt_sha256'=w.release_receipt_sha256
 AND b.provider_reservation_binding->>'release_claim_id'=w.release_claim_id::text
 AND b.provider_reservation_binding->>'release_sha'=w.running_release_sha
 AND b.provider_attempt_scope->>'reservation_receipt_sha256'=
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(b.provider_reservation_binding::text,'UTF8')),'hex')
 AND b.reserved_at>=p_claimed_at AND b.reserved_at<=p_expires_at
 FOR UPDATE OF b;
 IF NOT FOUND THEN
  RETURN reality_internal.reconcile_expired_signed_worker_v1(p_lease_id,p_claimed_at,p_expires_at,p_released_at);
 END IF;
 SELECT * INTO run FROM reality_internal.signed_worker_actual_runs_v1 r
 WHERE r.run_id=p.worker_run_id AND r.status='STARTED' AND r.finished_at IS NULL
 AND r.interrupted_evidence_failure_v1 IS NULL AND r.started_at>=p_claimed_at
 AND r.started_at<=p.reserved_at FOR UPDATE;
 IF NOT FOUND THEN RETURN 0; END IF;
 detail:=pg_catalog.jsonb_build_object(
  'schema','reality-interrupted-provider-reservation-v1',
  'reason','SIGNED_PROVIDER_WORKER_LEASE_EXPIRED_ACKNOWLEDGEMENT_MISSING',
  'run_id',run.run_id,'lease_epoch',run.lease_epoch,'superseding_lease_epoch',run.lease_epoch+1,'worker_outcome','OUTCOME_UNKNOWN','worker_stage',run.worker_stage,'owner_id',p.owner_id,'shift_id',p.shift_id,
  'original_work_id',p.original_work_id,'source_ref',p.source_ref,'packet_id',p.packet_id,
  'lease_claim_id',p_lease_id,'lease_claimed_at',p_claimed_at,'lease_expires_at',p_expires_at,
  'release_claim_id',p.release_claim_id,'release_sha',p.running_release_sha,
  'release_receipt_sha256',p.release_receipt_sha256,
  'reservation_receipt_sha256',p.provider_attempt_scope->>'reservation_receipt_sha256',
  'reconciled_at',now_at,'worker_terminal_acknowledgement_observed',false,
  'provider_outcome_verified',false,'provider_nonexecution_verified',false,
  'prior_attempt_cannot_commit',false,'execution_authorized',false,'replay_authorized',false,
  'new_attempt_authorized',false,'original_job_completed',false,'production_changed',false);
 UPDATE reality_internal.signed_worker_actual_runs_v1
 SET status='FAILED',finished_at=now_at,lease_epoch=lease_epoch+1,
 interrupted_evidence_failure_v1=detail||pg_catalog.jsonb_build_object('receipt_sha256',
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(detail::text,'UTF8')),'hex'))
 WHERE run_id=run.run_id AND lease_epoch=run.lease_epoch AND status='STARTED' AND finished_at IS NULL AND interrupted_evidence_failure_v1 IS NULL;
 GET DIAGNOSTICS n=ROW_COUNT;
 RETURN n;
END $$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_expired_provider_worker_v1(uuid,timestamptz,timestamptz,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.reconcile_terminal_provider_reservation_v1(p_run_id uuid)
 RETURNS integer LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $$
DECLARE p record; w record; binding jsonb; scope jsonb; incident_evidence jsonb;
 evidence_hash text; incident_key text; added integer:=0; changed integer;
BEGIN
 IF current_user<>'postgres' OR p_run_id IS NULL THEN RETURN 0; END IF;
 SELECT * INTO w FROM reality_internal.signed_worker_actual_runs_v1
 WHERE run_id=p_run_id AND status IN ('COMPLETED','FAILED') AND finished_at IS NOT NULL;
 IF NOT FOUND THEN RETURN 0; END IF;
 FOR p IN SELECT b.* FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.reserved_worker_run_id=p_run_id AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND b.provider_attempt_scope IS NOT NULL AND b.provider_reservation_binding IS NOT NULL
 FOR UPDATE OF b
 LOOP
  binding:=p.provider_reservation_binding; scope:=p.provider_attempt_scope;
  IF binding->>'schema' IS DISTINCT FROM 'reality-canonical-provider-reservation-v1'
   OR binding->>'publisher_worker_run_id' IS DISTINCT FROM p_run_id::text
   OR binding->>'packet_id' IS DISTINCT FROM p.packet_id::text
   OR binding->>'owner_id' IS DISTINCT FROM p.owner_id::text
   OR binding->>'shift_id' IS DISTINCT FROM p.shift_id::text
   OR binding->>'original_work_id' IS DISTINCT FROM p.original_work_id
   OR binding->>'source_ref' IS DISTINCT FROM p.source_ref
   OR binding->>'payload_sha256' IS DISTINCT FROM p.payload_sha256
   OR scope->>'owner_id' IS DISTINCT FROM p.owner_id::text
   OR scope->>'shift_id' IS DISTINCT FROM p.shift_id::text
   OR scope->>'original_work_id' IS DISTINCT FROM p.original_work_id
   OR scope->>'payload_sha256' IS DISTINCT FROM p.payload_sha256
   OR scope->>'attempt_nonce' IS DISTINCT FROM binding->>'attempt_nonce'
   OR scope->>'effect_id' IS DISTINCT FROM binding->>'effect_id'
   OR scope->>'reservation_receipt_sha256' IS DISTINCT FROM
      'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(binding::text,'UTF8')),'hex')
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 a
    WHERE a.worker_run_id=p_run_id AND a.owner_id=p.owner_id AND a.shift_id=p.shift_id
    AND a.operating_lane='NORMAL_SIGNED_SHIFT'
    AND a.release_claim_id::text=binding->>'release_claim_id'
     AND a.worker_lease_id::text=binding->>'publisher_worker_lease_id'
    AND a.running_release_sha=binding->>'release_sha'
    AND a.release_receipt_sha256=binding->>'release_receipt_sha256')
  THEN CONTINUE; END IF;
  -- Do not reinterpret the terminal invocation as provider nonexecution.
  -- One incident per exact reservation, regardless of duplicate notifications.
  incident_evidence:=pg_catalog.jsonb_build_object(
   'schema','reality-signed-final-loop-blocker-v1',
   'blocker_code','FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED',
   'owner_id',p.owner_id,'shift_id',p.shift_id,'original_work_id',p.original_work_id,
   'source_ref',p.source_ref,'packet_id',p.packet_id,
   'publisher_worker_run_id',p_run_id,'publisher_terminal_status',w.status,
   'publisher_finished_at',w.finished_at,
   'publisher_interruption_evidence',w.interrupted_evidence_failure_v1,
   'provider_scope',scope,'provider_reservation_binding',binding,
   'provider_state','RESERVED_OUTCOME_UNRESOLVED',
   'provider_outcome_verified',false,'provider_nonexecution_verified',false,
   'execution_authorized',false,'replay_authorized',false,'new_attempt_authorized',false,
   'original_job_completed',false,'installation_authorized',false,'production_changed',false,
   'next_action','RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY');
  evidence_hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(incident_evidence::text,'UTF8')),'hex');
  incident_key:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   'reserved-provider-outcome|'||p.packet_id::text||'|'||(scope->>'reservation_receipt_sha256'),'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(
   owner_id,shift_id,kind,evidence_key,evidence_sha256,error_summary,source_evidence,
   source_claim_id,phase,first_detected_at,last_observed_at,observation_count,investigation_attempts,
   investigation_failure_history,repair_executed,installation_authorized,production_changed)
  VALUES(p.owner_id,p.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',incident_key,evidence_hash,
   'A terminal signed worker left a reserved provider attempt without independently established outcome.',
   incident_evidence,p.packet_id,'DETECTED',pg_catalog.clock_timestamp(),pg_catalog.clock_timestamp(),1,0,
   '[]'::jsonb,false,false,false)
  ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
  GET DIAGNOSTICS changed=ROW_COUNT;
  added:=added+changed;
 END LOOP;
 RETURN added;
END $$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_terminal_provider_reservation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE ledger_stage jsonb; demand record; child_return jsonb;
BEGIN
 -- Preserve reserved provider uncertainty on actual terminal worker records.
 -- No new notification route, no direct HTTP call, no execution grant.
 IF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
  IF OLD.status='STARTED' AND NEW.status IN ('COMPLETED','FAILED') THEN
   -- Retain terminal worker history even if incident projection fails.
   -- The existing lease release retries only this idempotent readback.
   BEGIN
    PERFORM reality_internal.reconcile_terminal_provider_reservation_v1(NEW.run_id);
   EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'PROVIDER_RESERVATION_INCIDENT_PENDING_DURABLE_RESERVATION_RETAINED';
   END;
  END IF;
  -- Preserve the exact legacy trigger admission conditions.
  IF NOT (OLD.status='STARTED' AND NEW.status='COMPLETED'
   AND NEW.worker_stage IN ('SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION',
    'INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION',
    'SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','LEDGER_RETURN_RESPONSE_PUBLICATION',
    'TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION')) THEN RETURN NEW; END IF;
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
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED';
 END;
 RETURN NEW;
END $function$
;
DROP TRIGGER IF EXISTS final_loop_governed_release_v1 ON reality_internal.governed_preview_shift_worker_leases_v1;
CREATE TRIGGER final_loop_governed_release_v1 AFTER UPDATE OF released_at,claim_id
 ON reality_internal.governed_preview_shift_worker_leases_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
DROP TRIGGER final_loop_completed_investigation_wake_v1 ON reality_internal.signed_worker_actual_runs_v1;
CREATE TRIGGER final_loop_completed_investigation_wake_v1 AFTER UPDATE OF status
 ON reality_internal.signed_worker_actual_runs_v1 FOR EACH ROW
 WHEN (OLD.status='STARTED' AND NEW.status IN ('COMPLETED','FAILED'))
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
CREATE OR REPLACE FUNCTION reality_internal.watch_governed_wake_outbox_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE stalled reality_internal.governed_execution_wake_outbox_v1%rowtype;
        count_stalled integer:=0;
BEGIN
 -- Existing watchdog observes expired signed worker leases across operations.
 -- No provider mutation or new scheduled execution is introduced.
 BEGIN
  PERFORM reality_internal.reconcile_expired_provider_worker_v1(
   l.claim_id,l.claimed_at,l.lease_expires_at,l.released_at)
  FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at<=pg_catalog.clock_timestamp()
  FOR UPDATE OF l SKIP LOCKED;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'EXPIRED_PROVIDER_RESERVATION_RECONCILIATION_PENDING';
 END;
 FOR stalled IN SELECT * FROM reality_internal.governed_execution_wake_outbox_v1
 WHERE wake_state IN ('WORKER_ALIVE','GOVERNANCE_READY','EXECUTING')
   AND dispatch_lease_expires_at<clock_timestamp()
 FOR UPDATE SKIP LOCKED LOOP
  UPDATE reality_internal.governed_execution_wake_outbox_v1
  SET wake_state='ESCALATED',updated_at=clock_timestamp()
  WHERE approval_id=stalled.approval_id;
  INSERT INTO reality_internal.governed_execution_wake_events_v1
   (approval_id,dispatch_fence,wake_state,detail)
  VALUES(stalled.approval_id,stalled.dispatch_fence,'ESCALATED',
   jsonb_build_object('reason','SIGNED_WORKER_STALLED_EFFECTS_UNKNOWN',
    'automatic_execution_retry',false));
  count_stalled:=count_stalled+1;
 END LOOP;
 IF EXISTS (SELECT 1 FROM reality_internal.governed_execution_wake_outbox_v1
   WHERE (wake_state IN ('WAKE_PENDING','RETRY_PENDING')
      AND next_attempt_at<=now())
    OR (wake_state IN ('DISPATCH_CLAIMED','DISPATCH_ACCEPTED')
      AND dispatch_lease_expires_at<=now())) THEN
  BEGIN
   PERFORM reality_internal.send_governed_wake_hint_v1('watchdog');
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'REALITY_WAKE_WATCHDOG_NOTIFICATION_FAILED_RETRY_PERSISTED';
  END;
  RETURN 'WAKE_HINT_REQUESTED_STALLED_'||count_stalled;
 END IF;
 IF count_stalled>0 THEN RETURN 'STALE_WORKERS_ESCALATED_'||count_stalled; END IF;
 RETURN 'NO_WAKE_DUE';
END $function$
;
COMMIT;
