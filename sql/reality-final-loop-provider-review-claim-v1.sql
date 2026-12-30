-- Generic read-only claim branch in the existing signed independent-review RPC.
-- Exact legacy branch preserved. These new fields boot NULL; no provider is
-- registered and no initial attempt or event is admitted by this migration.
BEGIN;
ALTER TABLE reality_internal.owner_business_original_effect_approvals_v1
 ADD COLUMN IF NOT EXISTS provider_attempt_scope jsonb,
 ADD COLUMN IF NOT EXISTS provider_reservation_binding jsonb;
ALTER TABLE reality_internal.business_original_executor_contracts_v1
 ADD COLUMN IF NOT EXISTS provider_review_key_sha256 text;
CREATE OR REPLACE FUNCTION public.reality_claim_shift_continuity_independent_review_v1(p_shift_id uuid, p_worker_run_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE e record; i record; evidence jsonb; frozen text; v_id uuid;
 p record; s jsonb; scope jsonb; guard jsonb; v_key text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_INDEPENDENT_CONTINUITY_REVIEW_REQUIRED';END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  AND wake.owner_id=ev.owner_id AND wake.shift_id=ev.shift_id AND wake.release_claim_id=ev.release_continuation_claim_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.shift_id=ev.shift_id AND pulse.owner_id=ev.owner_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
  AND ev.state='SHADOW_PENDING' AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;

 -- A generic review is evidence-only, bound to the existing reserved
 -- business effect and canonical signed event. It cannot claim execution.
 IF e.source_ref LIKE 'connector:%' THEN
  SELECT inc.* INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
  WHERE inc.owner_id=e.owner_id AND inc.shift_id=e.shift_id AND inc.qualified_job_id IS NULL
   AND inc.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
   AND inc.investigation_receipt_sha256=e.source_receipt_sha256
   AND inc.independent_reviewer IS NOT NULL AND inc.reviewer_function_id IS NOT NULL
   AND inc.reviewer_function_id<>inc.assigned_function_id
   AND inc.source_evidence->'provider_review_scope'->>'schema'='reality-canonical-provider-review-scope-v1'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=inc.incident_id)
  FOR UPDATE OF inc;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY','installation_authorized',false,'original_job_completed',false,'production_changed',false); END IF;
  s:=i.source_evidence->'provider_review_scope'; scope:=s->'provider_scope';
  IF scope->>'owner_id' IS DISTINCT FROM e.owner_id::text
   OR scope->>'shift_id' IS DISTINCT FROM e.shift_id::text
   OR scope->>'original_work_id' IS DISTINCT FROM e.original_work_id
   OR e.source_ref IS DISTINCT FROM 'connector:'||(scope->>'provider_id')||':'||(scope->>'effect_id')
   OR coalesce(scope->>'provider_id','')!~'^[a-z][a-z0-9_-]{2,63}$'
   OR coalesce(scope->>'effect_id','')!~'^[a-f0-9-]{36}$'
   OR coalesce(scope->>'attempt_nonce','')!~'^[a-f0-9-]{36}$'
   OR scope->>'reservation_receipt_sha256' IS DISTINCT FROM e.previous_receipt_sha256
   OR s->>'continuity_revision' IS DISTINCT FROM e.continuity_revision::text
   OR s->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
   OR coalesce(s->>'provider_key_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(s->>'release_sha','')!~'^[a-f0-9]{40}$'
   OR s->>'publisher_worker_run_id'=p_worker_run_id::text
   OR s->>'investigation_worker_run_id'=p_worker_run_id::text
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
    JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
    WHERE w.worker_run_id=p_worker_run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     AND w.release_claim_id=e.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
     AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>clock_timestamp() AND r.started_at>=l.claimed_at)
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=p_worker_run_id AND w.running_release_sha=s->>'release_sha')
   THEN RAISE EXCEPTION 'GENERIC_PROVIDER_REVIEW_SCOPE_DRIFT'; END IF;
  -- Reservation scope is frozen by the original effect reservation writer,
  -- never supplied by the model or by this review claim.
  SELECT b.* INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
  WHERE b.owner_id=e.owner_id AND b.shift_id=e.shift_id AND b.original_work_id=e.original_work_id
   AND b.source_ref=e.source_ref AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
   AND b.reserved_worker_run_id::text=s->>'publisher_worker_run_id'
   AND b.payload_sha256=scope->>'payload_sha256' AND b.provider_attempt_scope=scope
   AND b.provider_reservation_binding->>'schema'='reality-canonical-provider-reservation-v1'
   AND b.provider_reservation_binding->>'provider_key_sha256'=s->>'provider_key_sha256'
   AND b.provider_reservation_binding->>'publisher_worker_run_id'=s->>'publisher_worker_run_id'
   AND b.provider_reservation_binding->>'release_sha'=s->>'release_sha'
   AND b.provider_reservation_binding->>'attempt_nonce'=scope->>'attempt_nonce'
   AND b.provider_reservation_binding->>'effect_id'=scope->>'effect_id'
   AND b.provider_reservation_binding->>'payload_sha256'=scope->>'payload_sha256'
   AND scope->>'reservation_receipt_sha256'=
      'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(b.provider_reservation_binding::text,'UTF8')),'hex')
   AND b.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND b.reserved_at IS NOT NULL
  FOR UPDATE OF b;
  IF NOT FOUND THEN RAISE EXCEPTION 'FROZEN_ORIGINAL_PROVIDER_RESERVATION_REQUIRED'; END IF;
  SELECT a.provider_review_key_sha256 INTO v_key
  FROM reality_internal.business_original_executor_contracts_v1 a
  WHERE a.registered_execution_adapter=p.registered_execution_adapter AND a.provider_id=scope->>'provider_id'
   AND a.job_class=p.job_class AND a.enabled IS TRUE AND a.supported_effect_types ? p.effect_type
   AND a.evidence_checked_at>clock_timestamp()-interval '30 days'
   AND a.independently_verified_acceptance_sha256~'^sha256:[a-f0-9]{64}$'
   AND a.provider_review_key_sha256=s->>'provider_key_sha256';
  IF NOT FOUND OR v_key IS NULL THEN RAISE EXCEPTION 'QUALIFIED_PROVIDER_KEY_REQUIRED'; END IF;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 w
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 a ON a.worker_run_id=w.run_id
    WHERE w.run_id::text=s->>'publisher_worker_run_id' AND w.status IN('COMPLETED','FAILED') AND w.finished_at IS NOT NULL
     AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.running_release_sha=s->>'release_sha' AND a.operating_lane='NORMAL_SIGNED_SHIFT')
   OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 w
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 a ON a.worker_run_id=w.run_id
    WHERE w.run_id::text=s->>'investigation_worker_run_id' AND w.status='COMPLETED' AND w.finished_at IS NOT NULL
     AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.running_release_sha=s->>'release_sha' AND a.operating_lane='NORMAL_SIGNED_SHIFT')
   THEN RAISE EXCEPTION 'GENERIC_PROVIDER_PRIOR_SIGNED_RUNS_REQUIRED'; END IF;
  guard:=public.reality_read_final_loop_shared_continuity_guard_v1(e.shift_id);
  IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
   OR guard->>'owner_id' IS DISTINCT FROM e.owner_id::text OR guard->>'shift_id' IS DISTINCT FROM e.shift_id::text
   OR guard->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
   OR guard->>'revision' IS DISTINCT FROM e.continuity_revision::text
   OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
   OR (SELECT count(*) FROM jsonb_array_elements(guard->'obligations') o
       WHERE o->>'original_work_id'=e.original_work_id AND o->>'source_ref'=e.source_ref
       AND o->>'continuity_identity_verified'='true' AND o->>'source_proof_verified'='true'
       AND o->>'qualifier_digest_verified'='true' AND o->>'independent_original_outcome_verified'='false')<>1
   THEN RAISE EXCEPTION 'GENERIC_PROVIDER_CONTINUITY_READBACK_REQUIRED'; END IF;
  v_id:=pg_catalog.gen_random_uuid();
  INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(
   incident_id,owner_id,shift_id,qualified_job_id,claim_id,worker_run_id,reviewer,reviewer_function_id,
   source_ref,previously_reviewed_sha256,investigation_receipt_sha256,original_work_id,continuity_head_sha256,
   review_event_id,frozen_source_head_sha,provider_review_scope)
  VALUES(i.incident_id,e.owner_id,e.shift_id,NULL,v_id,p_worker_run_id,i.independent_reviewer,i.reviewer_function_id,
   e.source_ref,NULL,i.investigation_receipt_sha256,e.original_work_id,e.continuity_head_sha256,e.event_id,NULL,s);
  RETURN jsonb_build_object('status','SIGNED_CONTINUITY_PROVIDER_REVIEW_CLAIMED','incident_id',i.incident_id,
   'owner_id',e.owner_id,'shift_id',e.shift_id,'job_id',NULL,'claim_id',v_id,'worker_run_id',p_worker_run_id,
   'event_id',e.event_id,'reviewer',i.independent_reviewer,'reviewer_function_id',i.reviewer_function_id,
   'source_ref',e.source_ref,'original_work_id',e.original_work_id,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'provider_scope',scope,'provider_key_sha256',v_key,
   'publisher_worker_run_id',s->>'publisher_worker_run_id','investigation_receipt_sha256',i.investigation_receipt_sha256,
   'installation_authorized',false,'execution_authorized',false,'replay_authorized',false,'new_attempt_authorized',false,
   'original_job_completed',false,'production_changed',false);
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);
 IF evidence IS NULL OR evidence->>'investigation_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR evidence->>'suspension_receipt_sha256' IS DISTINCT FROM e.previous_receipt_sha256
  OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
 SELECT inc.* INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.incident_id=(evidence->>'incident_id')::uuid AND inc.qualified_job_id IS NULL
  AND inc.independent_reviewer IS NOT NULL AND inc.reviewer_function_id IS NOT NULL
  AND inc.reviewer_function_id<>inc.assigned_function_id
  AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=inc.incident_id)
 FOR UPDATE OF inc;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CONTINUITY_INDEPENDENT_REVIEW_READY',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
 frozen:=evidence->>'frozen_source_head_sha';
 IF frozen IS NULL OR frozen!~'^[a-f0-9]{40}$' THEN RAISE EXCEPTION 'DIRECT_ORIGINAL_REVIEW_FROZEN_HEAD_UNVERIFIED';END IF;
 v_id:=pg_catalog.gen_random_uuid();
 INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(
  incident_id,owner_id,shift_id,qualified_job_id,claim_id,worker_run_id,reviewer,reviewer_function_id,
  source_ref,previously_reviewed_sha256,investigation_receipt_sha256,original_work_id,continuity_head_sha256,review_event_id,frozen_source_head_sha)
 VALUES(i.incident_id,e.owner_id,e.shift_id,NULL,v_id,p_worker_run_id,i.independent_reviewer,i.reviewer_function_id,
  e.source_ref,NULL,i.investigation_receipt_sha256,e.original_work_id,e.continuity_head_sha256,e.event_id,frozen);
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_CONTINUITY_ORIGINAL_REVIEW_CLAIMED','incident_id',i.incident_id,
  'owner_id',e.owner_id,'shift_id',e.shift_id,'job_id',NULL,'claim_id',v_id,'worker_run_id',p_worker_run_id,
  'investigation_worker_run_id',evidence->>'investigation_worker_run_id','event_id',e.event_id,
  'reviewer',i.independent_reviewer,'reviewer_function_id',i.reviewer_function_id,'source_ref',e.source_ref,
  'original_work_id',e.original_work_id,'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'frozen_source_head_sha',frozen,'investigation_receipt_sha256',i.investigation_receipt_sha256,
  'installation_authorized',false,'execution_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'production_changed',false);
END $function$
;
REVOKE ALL ON FUNCTION public.reality_claim_shift_continuity_independent_review_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_shift_continuity_independent_review_v1(uuid,uuid,uuid) TO service_role;
COMMIT;
