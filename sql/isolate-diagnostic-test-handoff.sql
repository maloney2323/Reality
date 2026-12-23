-- Bind lease acquisition, actual run, native claim and pulse atomically.
-- The ordinary cooldown remains for unrelated work. Only the same released
-- review may transfer its lease to its separately qualified next event.
CREATE OR REPLACE FUNCTION public.reality_receive_isolate_diagnostic_test_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,
 p_worker uuid,p_lease uuid,p_plan text,p_deployment text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $receive$
DECLARE prev uuid; d jsonb; r jsonb; pulse jsonb; admission jsonb; stamp timestamptz;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
 OR current_setting('reality.runtime.isolated_checkpoint_wake_enabled',true) IS DISTINCT FROM 'true'
 OR current_setting('reality.runtime.isolated_checkpoint_release_sha',true) IS DISTINCT FROM p_release_sha
 OR current_setting('reality.runtime.isolated_diagnostic_test_deployment_id',true) IS DISTINCT FROM p_deployment
 OR p_worker IS NULL OR p_lease IS NULL THEN RETURN NULL; END IF;
 SELECT w.worker_lease_id,scope.value INTO STRICT prev,d
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
 CROSS JOIN LATERAL (SELECT reality_internal.read_diagnostic_test_release_scope_v1(a.claim_id) AS value) scope
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id::text=scope.value->>'review_worker_run_id'
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.shift_id=p_shift AND e.governed_wake_nonce=p_nonce
 AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND e.state='SHADOW_PENDING'
 AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_request_id IS NOT NULL
 AND e.governed_wake_queued_at>clock_timestamp()-interval '5 minutes'
 AND a.runtime_scope->>'authority_lane'='ISOLATED_EXACT_DIAGNOSTIC_TEST_PREPARATION'
 AND a.runtime_scope->>'plan_fingerprint'=p_plan AND a.release_sha=p_release_sha
 AND a.provider_alias_observed_deployment_id=p_deployment AND w.owner_id=p_owner AND w.shift_id=p_shift
 AND w.worker_run_id<>p_worker AND w.worker_lease_id<>p_lease
 AND scope.value->>'original_work_id'=e.original_work_id AND scope.value->>'review_receipt_sha256'=e.source_receipt_sha256
 FOR UPDATE OF e SKIP LOCKED;
 IF jsonb_typeof(d->'unresolved_proof_gates') IS DISTINCT FROM 'array'
 OR jsonb_array_length(d->'unresolved_proof_gates') NOT BETWEEN 1 AND 40
 OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(d->'unresolved_proof_gates') k WHERE k IS NULL OR k!~'^[A-Z][A-Z0-9_]{3,120}$')
 OR coalesce(d->>'source_ref','')!~'^https://github[.]com/maloney2323/Reality/pull/[1-9][0-9]*$'
 THEN RETURN NULL;END IF;
 admission:=public.reality_claim_governed_shift_worker_run_v1(p_lease);
 IF admission->>'status'='WAKE_COALESCED_ACTIVE_OR_COOLDOWN' THEN
  stamp:=clock_timestamp();
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 l
   SET claim_id=p_lease,claimed_at=stamp,lease_expires_at=stamp+interval '6 minutes',
    next_wake_at=greatest(l.next_wake_at,stamp),released_at=NULL
   WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.claim_id=prev
   AND l.released_at IS NOT NULL AND l.lease_expires_at<=stamp AND l.released_at<=stamp
   AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 review
    WHERE review.run_id::text=d->>'review_worker_run_id' AND review.status='COMPLETED'
     AND review.started_at>=l.claimed_at AND review.finished_at<=l.released_at);
  IF NOT FOUND THEN RETURN NULL; END IF;
 ELSIF admission->>'status' IS DISTINCT FROM 'WAKE_CLAIMED' OR admission->>'claim_id' IS DISTINCT FROM p_lease::text
 THEN RAISE EXCEPTION 'DIAGNOSTIC_LEASE_UNVERIFIED';END IF;
 r:=public.reality_record_signed_worker_actual_run_v1(p_worker,'STARTED','EXACT_DIAGNOSTIC_FROZEN_TEST_PREPARATION');
 IF r->>'status' IS DISTINCT FROM 'SIGNED_WORKER_RUN_STARTED' OR r->>'run_id' IS DISTINCT FROM p_worker::text THEN RAISE EXCEPTION 'DIAGNOSTIC_RUN_UNVERIFIED';END IF;
 r:=public.reality_claim_isolate_diagnostic_test_worker_v1(p_owner,p_shift,p_event,p_nonce,p_release_sha,p_worker,p_lease,p_plan,p_deployment);
 IF r->>'status' IS DISTINCT FROM 'ISOLATED_DIAGNOSTIC_TEST_WORKER_CLAIMED' OR r->'scope' IS DISTINCT FROM d THEN RAISE EXCEPTION 'DIAGNOSTIC_ADMISSION_UNVERIFIED';END IF;
 pulse:=public.reality_record_employee_shift_worker_pulse_v1(p_shift,'WAKE_RECEIVED',NULL);
 IF pulse->>'status' IS DISTINCT FROM 'SHIFT_WORKER_PULSE_DURABLY_RECORDED' OR pulse->>'shift_id' IS DISTINCT FROM p_shift::text
 OR pulse->>'worker_status' IS DISTINCT FROM 'WAKE_RECEIVED' THEN RAISE EXCEPTION 'DIAGNOSTIC_PULSE_UNVERIFIED';END IF;
 RETURN r;
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $receive$;
REVOKE ALL ON FUNCTION public.reality_receive_isolate_diagnostic_test_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_receive_isolate_diagnostic_test_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text) TO service_role;
