-- Candidate extension of the EXISTING independent review ledger.
-- Stores signed provider evidence as historical evidence only. No authority,
-- verification verdict, event observation, settlement or successor is created.
-- The separate canonical generic claim producer must still be qualified.
BEGIN;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD COLUMN IF NOT EXISTS provider_review_scope jsonb,
 ADD COLUMN IF NOT EXISTS provider_observation_evidence jsonb,
 ADD COLUMN IF NOT EXISTS provider_observation_evidence_sha256 text,
 ADD COLUMN IF NOT EXISTS provider_observation_recorded_at timestamptz;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 DROP CONSTRAINT shift_continuity_direct_original_review_scope_v1;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD CONSTRAINT shift_continuity_direct_original_review_scope_v1 CHECK (
 (provider_review_scope IS NULL AND (
  (qualified_job_id IS NOT NULL AND previously_reviewed_sha256 IS NOT NULL AND original_work_id IS NULL AND review_event_id IS NULL AND frozen_source_head_sha IS NULL)
  OR (qualified_job_id IS NULL AND previously_reviewed_sha256 IS NULL AND original_work_id IS NOT NULL
    AND original_work_id~'^work:[a-f0-9]{32}$' AND continuity_head_sha256 IS NOT NULL
    AND continuity_head_sha256~'^sha256:[a-f0-9]{64}$' AND review_event_id IS NOT NULL
    AND frozen_source_head_sha IS NOT NULL AND frozen_source_head_sha~'^[a-f0-9]{40}$')))
 OR (provider_review_scope IS NOT NULL AND qualified_job_id IS NULL AND previously_reviewed_sha256 IS NULL
    AND original_work_id IS NOT NULL AND original_work_id~'^work:[a-f0-9]{32}$'
    AND continuity_head_sha256 IS NOT NULL AND continuity_head_sha256~'^sha256:[a-f0-9]{64}$'
    AND review_event_id IS NOT NULL AND frozen_source_head_sha IS NULL
    AND source_ref LIKE 'connector:%' AND jsonb_typeof(provider_review_scope)='object'
    AND coalesce(provider_review_scope->>'schema','')='reality-canonical-provider-review-scope-v1'));
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD CONSTRAINT shift_provider_observation_evidence_consistency_v1 CHECK (
 (provider_observation_evidence IS NULL AND provider_observation_evidence_sha256 IS NULL AND provider_observation_recorded_at IS NULL)
 OR (provider_review_scope IS NOT NULL AND provider_observation_evidence IS NOT NULL
    AND jsonb_typeof(provider_observation_evidence)='object'
    AND provider_observation_evidence_sha256 IS NOT NULL AND provider_observation_evidence_sha256~'^sha256:[a-f0-9]{64}$'
    AND provider_observation_recorded_at IS NOT NULL
    AND provider_observation_evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(provider_observation_evidence::text,'UTF8')),'hex')));
CREATE OR REPLACE FUNCTION public.reality_record_claimed_provider_review_evidence_v1(
 p_incident_id uuid,p_claim_id uuid,p_worker_run_id uuid,p_event_id uuid,p_evidence jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $$
DECLARE r reality_internal.shift_continuity_independent_reviews_v1%rowtype;
 i reality_internal.owner_shift_continuity_incidents_v1%rowtype;
 e reality_internal.final_loop_resume_events_v1%rowtype;
 s jsonb; o jsonb; rec jsonb; digest text; field text; observed_count int:=0;
BEGIN
 IF current_user<>'service_role' OR p_incident_id IS NULL OR p_claim_id IS NULL OR p_worker_run_id IS NULL
 OR p_event_id IS NULL OR p_evidence IS NULL OR pg_catalog.jsonb_typeof(p_evidence)<>'object'
 OR pg_catalog.octet_length(p_evidence::text)>18000 THEN RAISE EXCEPTION 'EXACT_PROVIDER_REVIEW_EVIDENCE_SCOPE_REQUIRED'; END IF;
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE incident_id=p_incident_id AND claim_id=p_claim_id AND worker_run_id=p_worker_run_id AND review_event_id=p_event_id
 AND provider_review_scope IS NOT NULL AND frozen_source_head_sha IS NULL AND status='REVIEW_CLAIMED'
 AND claimed_at>pg_catalog.clock_timestamp()-interval '3 minutes' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'CANONICAL_GENERIC_PROVIDER_REVIEW_CLAIM_REQUIRED'; END IF;
 s:=r.provider_review_scope;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1
 WHERE incident_id=r.incident_id AND owner_id=r.owner_id AND shift_id=r.shift_id
 AND phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
 AND investigation_receipt_sha256=r.investigation_receipt_sha256
 AND source_evidence->'provider_review_scope'=s;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_REVIEW_INCIDENT_SCOPE_DRIFT'; END IF;
 SELECT * INTO e FROM reality_internal.final_loop_resume_events_v1
 WHERE event_id=p_event_id AND owner_id=r.owner_id AND shift_id=r.shift_id
 AND original_work_id=r.original_work_id AND source_ref=r.source_ref
 AND continuity_head_sha256=r.continuity_head_sha256 AND state='SHADOW_PENDING'
 AND signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND governed_wake_worker_run_id=p_worker_run_id
 AND source_receipt_sha256=r.investigation_receipt_sha256 FOR UPDATE;
 IF NOT FOUND OR s->>'continuity_revision' IS DISTINCT FROM e.continuity_revision::text THEN
  RAISE EXCEPTION 'PROVIDER_REVIEW_EVENT_UNVERIFIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 w
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 a ON a.worker_run_id=w.run_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=a.worker_lease_id
  AND w.started_at>=l.claimed_at
 WHERE w.run_id=p_worker_run_id AND w.status='STARTED' AND w.finished_at IS NULL
 AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 AND a.owner_id=r.owner_id AND a.shift_id=r.shift_id AND a.running_release_sha=s->>'release_sha'
 AND a.operating_lane='NORMAL_SIGNED_SHIFT') THEN RAISE EXCEPTION 'PROVIDER_REVIEW_SIGNED_WORKER_LEASE_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 w
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 a ON a.worker_run_id=w.run_id
 WHERE w.run_id::text=s->>'publisher_worker_run_id' AND w.run_id<>p_worker_run_id
 AND w.status IN('COMPLETED','FAILED') AND w.finished_at IS NOT NULL
 AND a.owner_id=r.owner_id AND a.shift_id=r.shift_id AND a.running_release_sha=s->>'release_sha'
 AND a.operating_lane='NORMAL_SIGNED_SHIFT') THEN RAISE EXCEPTION 'DISTINCT_PROVIDER_PUBLISHER_WITNESS_REQUIRED'; END IF;
 IF s->'provider_scope'->>'owner_id' IS DISTINCT FROM r.owner_id::text
 OR s->'provider_scope'->>'shift_id' IS DISTINCT FROM r.shift_id::text
 OR s->'provider_scope'->>'original_work_id' IS DISTINCT FROM r.original_work_id
 OR r.source_ref IS DISTINCT FROM 'connector:'||(s->'provider_scope'->>'provider_id')||':'||(s->'provider_scope'->>'effect_id')
 OR coalesce(s->'provider_scope'->>'reservation_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(s->>'provider_key_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR p_evidence->>'schema' IS DISTINCT FROM 'reality-archived-provider-review-evidence-v1'
 OR p_evidence->'provider_scope' IS DISTINCT FROM s->'provider_scope'
 OR p_evidence->>'publisher_worker_run_id' IS DISTINCT FROM s->>'publisher_worker_run_id'
 OR p_evidence->>'review_worker_run_id' IS DISTINCT FROM p_worker_run_id::text
 OR p_evidence->>'investigation_receipt_sha256' IS DISTINCT FROM r.investigation_receipt_sha256
 OR p_evidence->>'provider_key_sha256' IS DISTINCT FROM s->>'provider_key_sha256'
 OR pg_catalog.jsonb_typeof(p_evidence->'signed_provider_observations') IS DISTINCT FROM 'array'
 OR pg_catalog.jsonb_typeof(p_evidence->'provider_observation_receipt_sha256s') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'PROVIDER_REVIEW_EVIDENCE_BINDING_REQUIRED'; END IF;
 IF pg_catalog.jsonb_array_length(p_evidence->'signed_provider_observations')<>2
 OR pg_catalog.jsonb_array_length(p_evidence->'provider_observation_receipt_sha256s')<>2
 OR p_evidence#>>'{signed_provider_observations,0,challenge}' IS NOT DISTINCT FROM p_evidence#>>'{signed_provider_observations,1,challenge}'
 THEN RAISE EXCEPTION 'DISTINCT_PROVIDER_OBSERVATIONS_REQUIRED'; END IF;
 FOR o IN SELECT value FROM pg_catalog.jsonb_array_elements(p_evidence->'signed_provider_observations') LOOP
  rec:=o->'envelope'->'receipt';
  IF coalesce(o->>'challenge','')!~'^[a-f0-9-]{36}$'
   OR rec->>'challenge' IS DISTINCT FROM o->>'challenge'
   OR rec->>'schema' IS DISTINCT FROM 'reality-provider-attempt-observation-v1'
   OR coalesce(o->'envelope'->>'signature','')!~'^[A-Za-z0-9+/]{86}==$'
   OR coalesce(o->>'verified_at','')!~'^\d{4}-\d{2}-\d{2}T'
   OR coalesce(p_evidence->'provider_observation_receipt_sha256s'->>observed_count,'')!~'^sha256:[a-f0-9]{64}$'
   THEN RAISE EXCEPTION 'PROVIDER_SIGNED_ENVELOPE_REQUIRED'; END IF;
  FOREACH field IN ARRAY ARRAY['provider_id','owner_id','shift_id','original_work_id','reservation_receipt_sha256','effect_id','attempt_nonce','payload_sha256'] LOOP
   IF rec->>field IS NULL OR rec->>field IS DISTINCT FROM s->'provider_scope'->>field THEN
    RAISE EXCEPTION 'PROVIDER_ENVELOPE_SCOPE_DRIFT'; END IF;
  END LOOP;
  observed_count:=observed_count+1;
 END LOOP;
 -- No claim of cryptographic verification by SQL: retain complete signed bytes
 -- and require independent key/signature revalidation before any later action.
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_evidence::text,'UTF8')),'hex');
 IF r.provider_observation_evidence IS NOT NULL THEN
  IF r.provider_observation_evidence_sha256 IS DISTINCT FROM digest OR r.provider_observation_evidence IS DISTINCT FROM p_evidence
   THEN RAISE EXCEPTION 'IMMUTABLE_PROVIDER_REVIEW_EVIDENCE_CONFLICT'; END IF;
 ELSE
  UPDATE reality_internal.shift_continuity_independent_reviews_v1
  SET provider_observation_evidence=p_evidence,provider_observation_evidence_sha256=digest,
      provider_observation_recorded_at=pg_catalog.clock_timestamp()
  WHERE incident_id=r.incident_id AND claim_id=p_claim_id AND provider_observation_evidence IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_REVIEW_EVIDENCE_CAS_FAILED'; END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_PROVIDER_EVIDENCE_ARCHIVED_NOT_QUALIFIED',
  'incident_id',r.incident_id,'claim_id',r.claim_id,'worker_run_id',p_worker_run_id,'event_id',p_event_id,
  'provider_observation_evidence_sha256',digest,'provider_observation_evidence',p_evidence,
  'provider_outcome_verified',false,'provider_nonexecution_verified',false,
  'execution_authorized',false,'new_attempt_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
END $$;
REVOKE ALL ON FUNCTION public.reality_record_claimed_provider_review_evidence_v1(uuid,uuid,uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_claimed_provider_review_evidence_v1(uuid,uuid,uuid,uuid,jsonb) TO service_role;
COMMIT;
