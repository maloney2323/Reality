-- Benchmark-only operator reconciliation of a positively evidenced pre-model
-- parent integration failure. The provider checkpoint must be independently
-- retrieved and reviewed outside this RPC; this RPC is NOT a log verifier.
-- No automatic approval, model invocation, publication or original settlement.
-- Use only with exact owner authorization for the frozen evidence and repair.
CREATE OR REPLACE FUNCTION reality_internal.reconcile_parent_integration_pre_model_failure_v1(
 p_event_id uuid,p_batch_id uuid,p_failed_run_id uuid,p_successor_claim_id uuid,
 p_provider_witness jsonb,p_witness_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $fn$
DECLARE e record;b record;r record;l record;a record;n record;w record;
 s jsonb;g jsonb;history jsonb;receipt text;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'PARENT_INTEGRATION_RECONCILIATION_ADMIN_ONLY';END IF;
 IF p_provider_witness IS NULL OR jsonb_typeof(p_provider_witness)<>'object'
 OR pg_catalog.length(p_provider_witness::text)>8000
 OR p_witness_sha256 IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_provider_witness::text,'UTF8')),'hex')
 OR p_provider_witness->>'status' IS DISTINCT FROM 'FINAL_LOOP_PARENT_INTEGRATION_PROVIDER_OR_PATCH_UNVERIFIED'
 OR p_provider_witness->>'worker_run_id' IS DISTINCT FROM p_failed_run_id::text
 OR p_provider_witness->>'event_id' IS DISTINCT FROM p_event_id::text
 OR p_provider_witness->>'batch_id' IS DISTINCT FROM p_batch_id::text
 OR p_provider_witness->>'log_source' IS DISTINCT FROM 'VERCEL_RUNTIME_LOG'
 OR coalesce(p_provider_witness->>'request_id','') !~ '^[A-Za-z0-9_-]{10,160}$'
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_EXACT_EXTERNAL_WITNESS_REQUIRED';END IF;
 SELECT * INTO l FROM reality_internal.governed_preview_shift_worker_leases_v1
 WHERE worker_key='preview-governed-employee-shift-worker' FOR UPDATE;
 IF NOT FOUND OR l.released_at IS NULL OR l.lease_expires_at>pg_catalog.clock_timestamp()
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_LIVE_LEASE_NO_REPLAY';END IF;
 SELECT * INTO e FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=p_event_id FOR UPDATE;
 IF NOT FOUND OR e.state<>'SHADOW_PENDING' OR e.observed_at IS NOT NULL
 OR e.parent_continuation_stage IS DISTINCT FROM 'INTEGRATE_PREPARE'
 OR e.governed_wake_worker_run_id IS DISTINCT FROM p_failed_run_id
 OR e.governed_wake_request_id IS NULL OR e.governed_wake_nonce IS NULL OR e.governed_wake_queued_at IS NULL
 OR e.predispatch_delivery_recovery_receipt IS NOT NULL
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_PENDING_EVENT_NOT_EXACT';END IF;
 SELECT * INTO b FROM reality_internal.final_loop_parent_integration_batches_v1 WHERE batch_id=p_batch_id FOR UPDATE;
 IF NOT FOUND OR b.phase<>'CLAIMED' OR b.claim_id IS NULL OR b.verifier_worker_run_id IS DISTINCT FROM p_failed_run_id
 OR b.shift_id<>e.shift_id OR b.owner_id<>e.owner_id OR b.parent_original_work_id<>e.original_work_id
 OR b.claim_started_at IS NULL OR b.evidence IS NOT NULL OR b.cross_scope_receipt_sha256 IS NOT NULL OR b.verified_at IS NOT NULL
 OR p_provider_witness->>'integration_claim_id' IS DISTINCT FROM b.claim_id::text
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_CLAIM_NOT_UNSETTLED';END IF;
 SELECT * INTO r FROM reality_internal.signed_worker_actual_runs_v1 WHERE run_id=p_failed_run_id;
 IF NOT FOUND OR r.status<>'COMPLETED' OR r.finished_at IS NULL
 OR r.worker_stage<>'WORKER_RESPONSE_PUBLICATION' OR r.started_at<e.governed_wake_queued_at
 OR b.claim_started_at<r.started_at OR b.claim_started_at>r.finished_at OR l.released_at<r.finished_at
 OR p_provider_witness->>'observed_at' IS NULL
 OR (p_provider_witness->>'observed_at')::timestamptz NOT BETWEEN b.claim_started_at AND r.finished_at
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_TERMINAL_RUN_NOT_VERIFIED';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=e.release_continuation_claim_id;
 IF NOT FOUND OR a.state<>'CLAIMED_ONCE' OR a.shift_id<>e.shift_id OR a.owner_id<>e.owner_id
 OR p_provider_witness->>'release_sha' IS DISTINCT FROM a.release_sha
 OR p_provider_witness->>'deployment_id' IS DISTINCT FROM a.provider_alias_observed_deployment_id
 OR a.provider_alias_observed_at IS NULL OR a.provider_alias_observed_at<a.claimed_at
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_FAILED_RELEASE_NOT_VERIFIED';END IF;
 SELECT * INTO w FROM reality_internal.governed_signed_worker_release_wakes_v1 WHERE worker_run_id=p_failed_run_id;
 IF NOT FOUND OR w.release_claim_id<>a.claim_id OR w.running_release_sha<>a.release_sha
 OR w.shift_id<>e.shift_id OR w.owner_id<>e.owner_id OR w.operating_lane<>'NORMAL_SIGNED_SHIFT'
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_SIGNED_WAKE_NOT_VERIFIED';END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_parent_deliveries_v1 d WHERE d.plan_id=b.plan_id)
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 t WHERE t.worker_run_id=p_failed_run_id)
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c WHERE c.claimant_worker_run_id=p_failed_run_id OR c.independent_verifier_run_id=p_failed_run_id OR c.canonical_verify_invocation_run_id=p_failed_run_id)
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_OTHER_EFFECT_PRESENT_NO_REPLAY';END IF;
 SELECT * INTO n FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=p_successor_claim_id;
 IF NOT FOUND OR n.state<>'CLAIMED_ONCE' OR n.claim_id=a.claim_id OR n.previous_release_sha<>a.release_sha
 OR n.release_sha=a.release_sha OR n.approval_receipt_sha256 IS NULL
 OR n.shift_id<>e.shift_id OR n.owner_id<>e.owner_id OR n.capability_key<>a.capability_key
 OR n.scheduled_alias<>a.scheduled_alias OR n.provider_alias_observed_at IS NULL OR n.provider_alias_observed_at<=a.provider_alias_observed_at
 OR n.provider_alias_observed_deployment_id IS DISTINCT FROM n.runtime_scope->>'target_deployment_id'
 OR n.runtime_scope->>'original_work_id' IS DISTINCT FROM e.original_work_id
 OR n.runtime_scope->>'source_ref' IS DISTINCT FROM e.source_ref
 OR n.runtime_scope->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
 OR n.runtime_scope->>'continuity_revision' IS DISTINCT FROM e.continuity_revision::text
 OR n.runtime_scope->>'production_changed' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_CORRECTED_RELEASE_NOT_ACTIVE';END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 other WHERE other.shift_id=e.shift_id AND other.state='SHADOW_PENDING' AND other.event_id<>e.event_id)
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_OTHER_PENDING_EVENT_NO_REPLAY';END IF;
 -- Archive the original attempt in the existing immutable recovery receipt
 -- before assigning any successor. Old run/claim identities never authorize it.
 history:=pg_catalog.jsonb_build_object('schema','reality-final-loop-parent-pre-model-reconciliation-v1',
 'event_id',e.event_id,'batch_id',b.batch_id,'old_claim_id',b.claim_id,'old_run_id',r.run_id,
 'old_claim_started_at',b.claim_started_at,'old_finished_at',r.finished_at,
 'old_release_claim_id',a.claim_id,'successor_release_claim_id',n.claim_id,
 'previous_request_id',e.governed_wake_request_id,'previous_nonce',e.governed_wake_nonce,
 'previous_queued_at',e.governed_wake_queued_at,'verified_child_receipts_sha256',b.verified_child_receipts_sha256,
 'external_operator_witness',p_provider_witness,'external_witness_sha256',p_witness_sha256,
 'external_witness_independently_validated_by_database',false,
 'model_invocation_replay_authorized',false,'new_owner_authority',false,'original_job_completed',false);
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(history::text,'UTF8')),'hex');
 UPDATE reality_internal.final_loop_parent_integration_batches_v1 SET phase='READY',claim_id=pg_catalog.gen_random_uuid(),
 verifier_worker_run_id=NULL,claim_started_at=NULL,updated_at=pg_catalog.clock_timestamp()
 WHERE batch_id=b.batch_id AND phase='CLAIMED' AND claim_id=b.claim_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'PARENT_INTEGRATION_BATCH_RECONCILIATION_RACE';END IF;
 -- Existing parent continuation reader rechecks all original authority and
 -- child receipts; any failure rolls the entire reconciliation back.
 s:=reality_internal.read_final_loop_parent_continuation_v1(n.claim_id);
 IF s IS NULL OR s->>'stage' IS DISTINCT FROM 'INTEGRATE_PREPARE'
 OR s->>'original_work_id' IS DISTINCT FROM e.original_work_id
 OR s->>'prior_receipt_sha256' IS DISTINCT FROM e.previous_receipt_sha256
 OR s->>'qualifier_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
 OR s->>'source_manifest_sha256' IS DISTINCT FROM b.source_manifest_sha256
 OR s->>'acceptance_contract_sha256' IS DISTINCT FROM b.acceptance_contract_sha256
 THEN RAISE EXCEPTION 'PARENT_INTEGRATION_SAME_ORIGINAL_PROOF_NOT_CURRENT';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET
 predispatch_delivery_recovery_receipt=history||pg_catalog.jsonb_build_object('receipt_sha256',receipt),
 release_continuation_claim_id=n.claim_id,governed_wake_request_id=NULL,
 governed_wake_worker_run_id=NULL,governed_wake_nonce=NULL,governed_wake_queued_at=NULL,
 governed_wake_requested_at=pg_catalog.clock_timestamp()
 WHERE event_id=e.event_id AND governed_wake_worker_run_id=p_failed_run_id AND predispatch_delivery_recovery_receipt IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'PARENT_INTEGRATION_EVENT_RECONCILIATION_RACE';END IF;
 RETURN pg_catalog.jsonb_build_object('status','PARENT_INTEGRATION_EXISTING_EVENT_RECONCILED',
 'event_id',e.event_id,'batch_id',b.batch_id,'receipt_sha256',receipt,
 'wake_request_id',reality_internal.notify_final_loop_governed_trigger_v1(e.shift_id),
 'model_invocation_replay_authorized',false,'new_owner_authority',false,'original_job_completed',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_parent_integration_pre_model_failure_v1(uuid,uuid,uuid,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
