-- Read back the actual immutable archived review within the existing
-- independently signed reviewer claim. SQL verifies identity and digest,
-- never cryptographic signature truth. No transition, authority or mutation.
BEGIN;
CREATE OR REPLACE FUNCTION public.reality_read_claimed_provider_decision_evidence_v1(
 p_incident_id uuid,p_claim_id uuid,p_worker_run_id uuid,p_event_id uuid
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE r record; p record; s jsonb; b jsonb; g jsonb; a jsonb; v_hash text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'PROVIDER_DECISION_READBACK_SERVICE_ONLY'; END IF;
 SELECT v.* INTO r FROM reality_internal.shift_continuity_independent_reviews_v1 v
 JOIN reality_internal.final_loop_resume_events_v1 e ON e.event_id=v.review_event_id
 AND e.owner_id=v.owner_id AND e.shift_id=v.shift_id AND e.original_work_id=v.original_work_id
 AND e.source_ref=v.source_ref AND e.continuity_head_sha256=v.continuity_head_sha256
 AND e.continuity_revision::text=v.provider_review_scope->>'continuity_revision'
 AND e.previous_receipt_sha256=v.provider_review_scope->'provider_scope'->>'reservation_receipt_sha256'
 AND e.source_receipt_sha256=v.investigation_receipt_sha256
 AND e.governed_wake_worker_run_id=v.worker_run_id AND e.state='SHADOW_PENDING'
 AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.incident_id=v.incident_id
 AND i.owner_id=v.owner_id AND i.shift_id=v.shift_id AND i.source_evidence->'provider_review_scope'=v.provider_review_scope
 AND i.investigation_receipt_sha256=v.investigation_receipt_sha256
 AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=v.worker_run_id
 AND w.owner_id=v.owner_id AND w.shift_id=v.shift_id AND w.release_claim_id=e.release_continuation_claim_id
 AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND w.running_release_sha=v.provider_review_scope->>'release_sha'
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id AND run.status='STARTED' AND run.finished_at IS NULL
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
 AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.started_at>=l.claimed_at
 WHERE v.incident_id=p_incident_id AND v.claim_id=p_claim_id AND v.worker_run_id=p_worker_run_id
 AND v.review_event_id=p_event_id AND v.status='REVIEW_CLAIMED' AND v.provider_review_scope IS NOT NULL
 AND v.frozen_source_head_sha IS NULL AND v.provider_observation_evidence IS NOT NULL
 AND v.provider_observation_recorded_at>=v.claimed_at AND v.claimed_at>pg_catalog.clock_timestamp()-interval '3 minutes';
 IF NOT FOUND THEN RETURN NULL;END IF;
 s:=r.provider_review_scope;a:=r.provider_observation_evidence;
 SELECT v.* INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 v
 WHERE v.owner_id=r.owner_id AND v.shift_id=r.shift_id AND v.original_work_id=r.original_work_id
 AND v.source_ref=r.source_ref AND v.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND v.provider_attempt_scope=s->'provider_scope' AND v.reserved_worker_run_id::text=s->>'publisher_worker_run_id'
 AND v.provider_reservation_binding->>'provider_key_sha256'=s->>'provider_key_sha256'
 AND v.provider_attempt_scope->>'reservation_receipt_sha256'=
 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(v.provider_reservation_binding::text,'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL;END IF;
 b:=p.provider_reservation_binding;
 v_hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a::text,'UTF8')),'hex');
 IF v_hash IS DISTINCT FROM r.provider_observation_evidence_sha256
 OR a->>'schema' IS DISTINCT FROM 'reality-archived-provider-review-evidence-v1'
 OR a->'provider_scope' IS DISTINCT FROM p.provider_attempt_scope
 OR a->>'provider_key_sha256' IS DISTINCT FROM s->>'provider_key_sha256'
 OR a->>'publisher_worker_run_id' IS DISTINCT FROM p.reserved_worker_run_id::text
 OR a->>'review_worker_run_id' IS DISTINCT FROM p_worker_run_id::text
 OR a->>'investigation_receipt_sha256' IS DISTINCT FROM r.investigation_receipt_sha256
 OR s->>'publisher_worker_run_id'=p_worker_run_id::text OR s->>'investigation_worker_run_id'=p_worker_run_id::text
 THEN RETURN NULL;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(r.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM r.owner_id::text OR g->>'shift_id' IS DISTINCT FROM r.shift_id::text
 OR g->>'continuity_head_sha256' IS DISTINCT FROM r.continuity_head_sha256
 OR g->>'revision' IS DISTINCT FROM s->>'continuity_revision'
 OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') o
 WHERE o->>'original_work_id'=r.original_work_id AND o->>'source_ref'=r.source_ref
 AND o->>'continuity_identity_verified'='true' AND o->>'source_proof_verified'='true'
 AND o->>'qualifier_digest_verified'='true' AND o->>'independent_original_outcome_verified'='false'
 AND o->>'next_qualified_action'='RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY')<>1
 THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_ARCHIVED_PROVIDER_DECISION_EVIDENCE_READ_BACK',
 'incident_id',r.incident_id,'claim_id',r.claim_id,'worker_run_id',r.worker_run_id,'event_id',r.review_event_id,
 'provider_scope',p.provider_attempt_scope,'provider_key_sha256',s->>'provider_key_sha256',
 'investigation_receipt_sha256',r.investigation_receipt_sha256,'publisher_worker_run_id',p.reserved_worker_run_id,
 'continuity_head_sha256',r.continuity_head_sha256,'continuity_revision',(s->>'continuity_revision')::bigint,
 'provider_observation_evidence_sha256',v_hash,'provider_observation_evidence',a,
 'read_only',true,'provider_outcome_verified',false,'execution_authorized',false,'replay_authorized',false,
 'new_attempt_authorized',false,'original_job_completed',false,'production_changed',false);
END $$;
REVOKE ALL ON FUNCTION public.reality_read_claimed_provider_decision_evidence_v1(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_claimed_provider_decision_evidence_v1(uuid,uuid,uuid,uuid) TO service_role;
COMMIT;
