-- Existing signed investigation claimant: preserve the legacy suspension route; bind parent uncertainty to its original publication reservation.
CREATE OR REPLACE FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(p_shift_id uuid, p_worker_run_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE e record; proof jsonb; guard jsonb; suspension jsonb; evidence jsonb; digest text;
 parent_event record; parent_scope jsonb; delivery record; reservation_digest text;
 i reality_internal.owner_shift_continuity_incidents_v1%ROWTYPE;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CONTINUITY_INVESTIGATION_SIGNED_SERVICE_REQUIRED';END IF;
 -- Reuse the exact-event investigation claimant for an unresolved parent
 -- publication. A reservation is evidence of uncertainty, not of absence.
 -- No provider write or retry permission is issued here.
 SELECT ev.* INTO parent_event
 FROM reality_internal.final_loop_resume_events_v1 ev
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id
  AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.parent_continuation_stage='VERIFY'
 FOR UPDATE OF ev;
 IF FOUND THEN
  parent_scope:=public.reality_read_final_loop_claimed_parent_continuation_v1(
    p_shift_id,p_event_id,p_worker_run_id);
  IF parent_scope->>'status' IS DISTINCT FROM 'EXACT_PARENT_CONTINUATION_VERIFIED'
   OR parent_scope->>'stage' IS DISTINCT FROM 'VERIFY'
   OR parent_scope->>'event_id' IS DISTINCT FROM p_event_id::text
   OR parent_scope->>'worker_run_id' IS DISTINCT FROM p_worker_run_id::text
   OR parent_scope->>'owner_id' IS DISTINCT FROM parent_event.owner_id::text
   OR parent_scope->>'shift_id' IS DISTINCT FROM p_shift_id::text
   OR parent_scope->>'original_work_id' IS DISTINCT FROM parent_event.original_work_id
   OR parent_scope->>'source_ref' IS DISTINCT FROM parent_event.source_ref
   OR parent_scope->>'continuity_head_sha256' IS DISTINCT FROM parent_event.continuity_head_sha256
   OR parent_scope->>'continuity_revision' IS DISTINCT FROM parent_event.continuity_revision::text
   OR parent_scope->>'release_claim_id' IS DISTINCT FROM parent_event.release_continuation_claim_id::text
   OR parent_scope->>'original_job_completed' IS DISTINCT FROM 'false'
   OR parent_scope->>'production_changed' IS DISTINCT FROM 'false'
   OR parent_scope->>'new_authority_granted' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
      JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
       AND run.status='STARTED' AND run.finished_at IS NULL
       AND run.started_at>=l.claimed_at
      JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse
       ON pulse.shift_id=p_shift_id AND pulse.owner_id=parent_event.owner_id
       AND pulse.last_worker_status='WAKE_RECEIVED'
       AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
      WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
       AND l.lease_expires_at>pg_catalog.clock_timestamp())
  THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  SELECT d.*,w.running_release_sha,w.release_receipt_sha256 INTO delivery
  FROM reality_internal.final_loop_parent_deliveries_v1 d
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
   ON w.worker_run_id=p_worker_run_id AND w.owner_id=d.owner_id AND w.shift_id=d.shift_id
   AND w.release_claim_id=parent_event.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND w.running_release_sha=parent_scope->>'release_sha' AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64} SELECT ev.*,a.release_sha,a.release_ref,w.release_receipt_sha256 INTO e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.state='CLAIMED_ONCE'
  AND a.runtime_scope->>'original_work_id'=ev.original_work_id AND a.runtime_scope->>'source_ref'=ev.source_ref
  AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
  AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))
  AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
  AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
  AND w.release_claim_id=a.claim_id AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.running_release_sha=a.release_sha AND w.running_release_ref=a.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.shift_id=ev.shift_id AND pulse.owner_id=ev.owner_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.state='SHADOW_PENDING' AND ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION'
  AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
  AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
    WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.started_at>=l.claimed_at)
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 suspension:=reality_internal.read_final_loop_verified_suspension_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,
  e.continuity_head_sha256,e.continuity_revision);
 proof:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF suspension IS NULL OR suspension->>'receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR proof->>'status' IS DISTINCT FROM 'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
  OR proof->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR proof->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR guard->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR guard->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
  OR guard->>'original_job_completed' IS DISTINCT FROM 'false'
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
   WHERE x->>'original_work_id'=e.original_work_id AND x->>'source_ref'=e.source_ref
    AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
    AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false'
    AND x->'execution_spine_readback'->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
    AND x->'execution_spine_readback'->>'canonical_return_event_id'=suspension->>'event_id'
    AND x->'execution_spine_readback'->>'replay_authorized'='false')
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 -- One investigation identity per suspension receipt, including any earlier
 -- same-wake incident; a new release or worker must never reset it.
 IF EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 prior
  WHERE prior.owner_id=e.owner_id AND prior.shift_id=e.shift_id
   AND prior.source_evidence->>'original_work_id'=e.original_work_id
   AND prior.source_evidence->>'verified_suspension_receipt_sha256'=e.source_receipt_sha256)
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-signed-final-loop-blocker-v1',
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
  'continuity_root_id',suspension->>'root_id','continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'event_id',e.event_id,'worker_run_id',p_worker_run_id,
  'release_sha',e.release_sha,'release_receipt_sha256',e.release_receipt_sha256,
  'blocker_code','FINAL_LOOP_VERIFIED_SUSPENSION_INVESTIGATION_REQUIRED',
  'verified_suspension_event_id',suspension->>'event_id','verified_suspension_receipt_id',suspension->>'receipt_id',
  'verified_suspension_receipt_sha256',suspension->>'receipt_sha256',
  'prior_continuity_head_sha256',suspension->>'prior_head_sha256',
  'unresolved_proof_gates',suspension->'unresolved_proof_gates',
  'investigation_only',true,'root_cause_verified',false,'provider_outcome_verified',false,
  'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 digest:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,evidence_sha256,
  error_summary,source_evidence,phase,investigation_lease_id,investigation_claimed_at,investigation_attempts)
 VALUES(e.owner_id,e.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',digest,'sha256:'||digest,
  'Verified suspension: independently investigate distinct evidence; preserve original obligation and exhausted recovery budget. No effect replay.',
  evidence,'INVESTIGATION_CLAIMED',pg_catalog.gen_random_uuid(),pg_catalog.clock_timestamp(),1)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING RETURNING * INTO i;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
  'kind',i.kind,'source_claim_id',i.source_claim_id,'source_evidence',i.source_evidence,
  'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,'first_detected_at',i.first_detected_at,
  'investigation_attempt',i.investigation_attempts,'failed_source_ref',e.source_ref,
  'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY','model_inquiry_authorized',true,
  'new_original_jobs_created',0,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $function$

  JOIN reality_internal.signed_worker_actual_runs_v1 pub ON pub.run_id=d.publisher_worker_run_id
   AND pub.status IN ('COMPLETED','FAILED') AND pub.finished_at IS NOT NULL
  WHERE d.shift_id=p_shift_id AND d.owner_id=parent_event.owner_id
   AND d.parent_original_work_id=parent_event.original_work_id AND d.source_ref=parent_event.source_ref
   AND d.plan_id::text=parent_scope->>'plan_id'
   AND d.source_head_sha=parent_scope->>'source_head_sha'
   AND d.source_manifest_sha256=parent_scope->>'source_manifest_sha256'
   AND d.acceptance_contract_sha256=parent_scope->>'acceptance_contract_sha256'
   AND d.status='POST_RESERVED_RECONCILE_ONLY' AND d.publication_claim_id IS NOT NULL
   AND d.publisher_worker_run_id<>p_worker_run_id AND d.publication_reserved_at IS NOT NULL
   AND d.owner_approved_at IS NOT NULL AND d.owner_publication_receipt_sha256~'^sha256:[a-f0-9]{64} SELECT ev.*,a.release_sha,a.release_ref,w.release_receipt_sha256 INTO e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.state='CLAIMED_ONCE'
  AND a.runtime_scope->>'original_work_id'=ev.original_work_id AND a.runtime_scope->>'source_ref'=ev.source_ref
  AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
  AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))
  AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
  AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
  AND w.release_claim_id=a.claim_id AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.running_release_sha=a.release_sha AND w.running_release_ref=a.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.shift_id=ev.shift_id AND pulse.owner_id=ev.owner_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.state='SHADOW_PENDING' AND ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION'
  AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
  AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
    WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.started_at>=l.claimed_at)
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 suspension:=reality_internal.read_final_loop_verified_suspension_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,
  e.continuity_head_sha256,e.continuity_revision);
 proof:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF suspension IS NULL OR suspension->>'receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR proof->>'status' IS DISTINCT FROM 'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
  OR proof->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR proof->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR guard->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR guard->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
  OR guard->>'original_job_completed' IS DISTINCT FROM 'false'
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
   WHERE x->>'original_work_id'=e.original_work_id AND x->>'source_ref'=e.source_ref
    AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
    AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false'
    AND x->'execution_spine_readback'->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
    AND x->'execution_spine_readback'->>'canonical_return_event_id'=suspension->>'event_id'
    AND x->'execution_spine_readback'->>'replay_authorized'='false')
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 -- One investigation identity per suspension receipt, including any earlier
 -- same-wake incident; a new release or worker must never reset it.
 IF EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 prior
  WHERE prior.owner_id=e.owner_id AND prior.shift_id=e.shift_id
   AND prior.source_evidence->>'original_work_id'=e.original_work_id
   AND prior.source_evidence->>'verified_suspension_receipt_sha256'=e.source_receipt_sha256)
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-signed-final-loop-blocker-v1',
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
  'continuity_root_id',suspension->>'root_id','continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'event_id',e.event_id,'worker_run_id',p_worker_run_id,
  'release_sha',e.release_sha,'release_receipt_sha256',e.release_receipt_sha256,
  'blocker_code','FINAL_LOOP_VERIFIED_SUSPENSION_INVESTIGATION_REQUIRED',
  'verified_suspension_event_id',suspension->>'event_id','verified_suspension_receipt_id',suspension->>'receipt_id',
  'verified_suspension_receipt_sha256',suspension->>'receipt_sha256',
  'prior_continuity_head_sha256',suspension->>'prior_head_sha256',
  'unresolved_proof_gates',suspension->'unresolved_proof_gates',
  'investigation_only',true,'root_cause_verified',false,'provider_outcome_verified',false,
  'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 digest:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,evidence_sha256,
  error_summary,source_evidence,phase,investigation_lease_id,investigation_claimed_at,investigation_attempts)
 VALUES(e.owner_id,e.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',digest,'sha256:'||digest,
  'Verified suspension: independently investigate distinct evidence; preserve original obligation and exhausted recovery budget. No effect replay.',
  evidence,'INVESTIGATION_CLAIMED',pg_catalog.gen_random_uuid(),pg_catalog.clock_timestamp(),1)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING RETURNING * INTO i;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
  'kind',i.kind,'source_claim_id',i.source_claim_id,'source_evidence',i.source_evidence,
  'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,'first_detected_at',i.first_detected_at,
  'investigation_attempt',i.investigation_attempts,'failed_source_ref',e.source_ref,
  'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY','model_inquiry_authorized',true,
  'new_original_jobs_created',0,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $function$

   AND d.delivery_body_sha256~'^sha256:[a-f0-9]{64} SELECT ev.*,a.release_sha,a.release_ref,w.release_receipt_sha256 INTO e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.state='CLAIMED_ONCE'
  AND a.runtime_scope->>'original_work_id'=ev.original_work_id AND a.runtime_scope->>'source_ref'=ev.source_ref
  AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
  AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))
  AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
  AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
  AND w.release_claim_id=a.claim_id AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.running_release_sha=a.release_sha AND w.running_release_ref=a.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.shift_id=ev.shift_id AND pulse.owner_id=ev.owner_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.state='SHADOW_PENDING' AND ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION'
  AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
  AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
    WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.started_at>=l.claimed_at)
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 suspension:=reality_internal.read_final_loop_verified_suspension_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,
  e.continuity_head_sha256,e.continuity_revision);
 proof:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF suspension IS NULL OR suspension->>'receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR proof->>'status' IS DISTINCT FROM 'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
  OR proof->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR proof->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR guard->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR guard->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
  OR guard->>'original_job_completed' IS DISTINCT FROM 'false'
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
   WHERE x->>'original_work_id'=e.original_work_id AND x->>'source_ref'=e.source_ref
    AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
    AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false'
    AND x->'execution_spine_readback'->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
    AND x->'execution_spine_readback'->>'canonical_return_event_id'=suspension->>'event_id'
    AND x->'execution_spine_readback'->>'replay_authorized'='false')
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 -- One investigation identity per suspension receipt, including any earlier
 -- same-wake incident; a new release or worker must never reset it.
 IF EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 prior
  WHERE prior.owner_id=e.owner_id AND prior.shift_id=e.shift_id
   AND prior.source_evidence->>'original_work_id'=e.original_work_id
   AND prior.source_evidence->>'verified_suspension_receipt_sha256'=e.source_receipt_sha256)
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-signed-final-loop-blocker-v1',
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
  'continuity_root_id',suspension->>'root_id','continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'event_id',e.event_id,'worker_run_id',p_worker_run_id,
  'release_sha',e.release_sha,'release_receipt_sha256',e.release_receipt_sha256,
  'blocker_code','FINAL_LOOP_VERIFIED_SUSPENSION_INVESTIGATION_REQUIRED',
  'verified_suspension_event_id',suspension->>'event_id','verified_suspension_receipt_id',suspension->>'receipt_id',
  'verified_suspension_receipt_sha256',suspension->>'receipt_sha256',
  'prior_continuity_head_sha256',suspension->>'prior_head_sha256',
  'unresolved_proof_gates',suspension->'unresolved_proof_gates',
  'investigation_only',true,'root_cause_verified',false,'provider_outcome_verified',false,
  'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 digest:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,evidence_sha256,
  error_summary,source_evidence,phase,investigation_lease_id,investigation_claimed_at,investigation_attempts)
 VALUES(e.owner_id,e.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',digest,'sha256:'||digest,
  'Verified suspension: independently investigate distinct evidence; preserve original obligation and exhausted recovery budget. No effect replay.',
  evidence,'INVESTIGATION_CLAIMED',pg_catalog.gen_random_uuid(),pg_catalog.clock_timestamp(),1)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING RETURNING * INTO i;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
  'kind',i.kind,'source_claim_id',i.source_claim_id,'source_evidence',i.source_evidence,
  'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,'first_detected_at',i.first_detected_at,
  'investigation_attempt',i.investigation_attempts,'failed_source_ref',e.source_ref,
  'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY','model_inquiry_authorized',true,
  'new_original_jobs_created',0,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $function$

   AND d.original_settlement_receipt_id IS NULL AND d.provider_comment_id IS NULL
   AND EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 o
     WHERE o.shift_id=d.shift_id AND o.owner_id=d.owner_id AND o.original_work_id=d.parent_original_work_id
      AND o.source_ref=d.source_ref AND o.phase='BLOCKED' AND o.provider_comment_id IS NULL AND o.settlement_receipt_id IS NULL)
  FOR UPDATE OF d;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  reservation_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   delivery.publication_claim_id::text||'|'||delivery.owner_publication_receipt_sha256,'UTF8')),'hex');
  IF reservation_digest IS DISTINCT FROM parent_event.previous_receipt_sha256
   OR reservation_digest IS DISTINCT FROM parent_scope->>'prior_receipt_sha256'
  THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
  IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
   OR guard->>'owner_id' IS DISTINCT FROM parent_event.owner_id::text
   OR guard->>'shift_id' IS DISTINCT FROM p_shift_id::text
   OR guard->>'continuity_root_id' IS DISTINCT FROM parent_scope->>'continuity_root_id'
   OR guard->>'continuity_head_sha256' IS DISTINCT FROM parent_event.continuity_head_sha256
   OR guard->>'revision' IS DISTINCT FROM parent_event.continuity_revision::text
   OR guard->>'unverified_handoffs' IS DISTINCT FROM '0'
   OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(guard->'obligations','[]'::jsonb)) x
      WHERE x->>'original_work_id'=parent_event.original_work_id AND x->>'source_ref'=parent_event.source_ref
       AND x->>'source_proof_verified'='true' AND x->>'continuity_identity_verified'='true'
       AND x->>'qualifier_digest_verified'='true'
       AND x->>'qualifier_receipt_sha256'=parent_event.source_receipt_sha256
       AND x->>'independent_original_outcome_verified'='false')
  THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  -- One investigation per original reserved publication. Keep evidence of
  -- earlier uncertain attempts instead of issuing a duplicate model lease.
  IF EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 prior
    WHERE prior.owner_id=parent_event.owner_id AND prior.shift_id=p_shift_id
     AND prior.source_evidence->>'original_work_id'=parent_event.original_work_id
     AND prior.source_evidence->>'publication_claim_id'=delivery.publication_claim_id::text)
  THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  evidence:=pg_catalog.jsonb_build_object('schema','reality-signed-final-loop-blocker-v1',
   'owner_id',parent_event.owner_id,'shift_id',p_shift_id,'original_work_id',parent_event.original_work_id,'source_ref',parent_event.source_ref,
   'continuity_root_id',guard->>'continuity_root_id','continuity_head_sha256',parent_event.continuity_head_sha256,
   'continuity_revision',parent_event.continuity_revision,'event_id',p_event_id,'worker_run_id',p_worker_run_id,
   'release_sha',delivery.running_release_sha,'release_receipt_sha256',delivery.release_receipt_sha256,
   'blocker_code','FINAL_LOOP_PARENT_PROVIDER_OUTCOME_INVESTIGATION_REQUIRED',
   'delivery_id',delivery.delivery_id,'publication_claim_id',delivery.publication_claim_id,
   'publisher_worker_run_id',delivery.publisher_worker_run_id,'reservation_receipt_sha256',reservation_digest,
   'source_head_sha',delivery.source_head_sha,'delivery_body_sha256',delivery.delivery_body_sha256,
   'provider_state','RESERVED_OUTCOME_UNRESOLVED','provider_nonexecution_verified',false,
   'investigation_only',true,'root_cause_verified',false,'provider_outcome_verified',false,
   'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'replay_authorized',false,
   'original_job_completed',false,'installation_authorized',false,'production_changed',false);
  digest:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,evidence_sha256,
   error_summary,source_evidence,phase,investigation_lease_id,investigation_claimed_at,investigation_attempts)
  VALUES(parent_event.owner_id,p_shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',digest,'sha256:'||digest,
   'Reserved provider effect is unresolved. Investigate exact source and independently observable outcome; no effect replay or new authority.',
   evidence,'INVESTIGATION_CLAIMED',pg_catalog.gen_random_uuid(),pg_catalog.clock_timestamp(),1)
  ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING RETURNING * INTO i;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  RETURN pg_catalog.jsonb_build_object('status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
   'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
   'kind',i.kind,'source_claim_id',i.source_claim_id,'source_evidence',i.source_evidence,
   'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,'first_detected_at',i.first_detected_at,
   'investigation_attempt',i.investigation_attempts,'failed_source_ref',parent_event.source_ref,
   'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY','model_inquiry_authorized',true,
   'new_original_jobs_created',0,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
 END IF;
 SELECT ev.*,a.release_sha,a.release_ref,w.release_receipt_sha256 INTO e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.state='CLAIMED_ONCE'
  AND a.runtime_scope->>'original_work_id'=ev.original_work_id AND a.runtime_scope->>'source_ref'=ev.source_ref
  AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
  AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))
  AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
  AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
  AND w.release_claim_id=a.claim_id AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.running_release_sha=a.release_sha AND w.running_release_ref=a.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.shift_id=ev.shift_id AND pulse.owner_id=ev.owner_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.state='SHADOW_PENDING' AND ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION'
  AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
  AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
    WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.started_at>=l.claimed_at)
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 suspension:=reality_internal.read_final_loop_verified_suspension_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,
  e.continuity_head_sha256,e.continuity_revision);
 proof:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF suspension IS NULL OR suspension->>'receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR proof->>'status' IS DISTINCT FROM 'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
  OR proof->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR proof->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR guard->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR guard->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
  OR guard->>'original_job_completed' IS DISTINCT FROM 'false'
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
   WHERE x->>'original_work_id'=e.original_work_id AND x->>'source_ref'=e.source_ref
    AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
    AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false'
    AND x->'execution_spine_readback'->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
    AND x->'execution_spine_readback'->>'canonical_return_event_id'=suspension->>'event_id'
    AND x->'execution_spine_readback'->>'replay_authorized'='false')
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 -- One investigation identity per suspension receipt, including any earlier
 -- same-wake incident; a new release or worker must never reset it.
 IF EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 prior
  WHERE prior.owner_id=e.owner_id AND prior.shift_id=e.shift_id
   AND prior.source_evidence->>'original_work_id'=e.original_work_id
   AND prior.source_evidence->>'verified_suspension_receipt_sha256'=e.source_receipt_sha256)
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-signed-final-loop-blocker-v1',
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
  'continuity_root_id',suspension->>'root_id','continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'event_id',e.event_id,'worker_run_id',p_worker_run_id,
  'release_sha',e.release_sha,'release_receipt_sha256',e.release_receipt_sha256,
  'blocker_code','FINAL_LOOP_VERIFIED_SUSPENSION_INVESTIGATION_REQUIRED',
  'verified_suspension_event_id',suspension->>'event_id','verified_suspension_receipt_id',suspension->>'receipt_id',
  'verified_suspension_receipt_sha256',suspension->>'receipt_sha256',
  'prior_continuity_head_sha256',suspension->>'prior_head_sha256',
  'unresolved_proof_gates',suspension->'unresolved_proof_gates',
  'investigation_only',true,'root_cause_verified',false,'provider_outcome_verified',false,
  'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 digest:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,evidence_sha256,
  error_summary,source_evidence,phase,investigation_lease_id,investigation_claimed_at,investigation_attempts)
 VALUES(e.owner_id,e.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',digest,'sha256:'||digest,
  'Verified suspension: independently investigate distinct evidence; preserve original obligation and exhausted recovery budget. No effect replay.',
  evidence,'INVESTIGATION_CLAIMED',pg_catalog.gen_random_uuid(),pg_catalog.clock_timestamp(),1)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING RETURNING * INTO i;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
  'kind',i.kind,'source_claim_id',i.source_claim_id,'source_evidence',i.source_evidence,
  'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,'first_detected_at',i.first_detected_at,
  'investigation_attempt',i.investigation_attempts,'failed_source_ref',e.source_ref,
  'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY','model_inquiry_authorized',true,
  'new_original_jobs_created',0,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $function$;
REVOKE ALL ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid,uuid,uuid) TO service_role;
