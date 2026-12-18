-- Independent readback of the canonical provider receipt. No provider call,
-- new grant, or write. Historical settlement is not conditional on renewed
-- connector consent. The actual completed verifier and original claim must
-- match the receipt, consumed event, transition and ancestor of current head.
BEGIN;
CREATE OR REPLACE FUNCTION reality_internal.read_provider_neutral_original_settlement_v1(
 p_owner uuid,p_shift uuid,p_source text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE r record; b jsonb; e record; prior record; t record; tail record; res record; v_count integer; basis jsonb; iso text; proof jsonb; observed_at timestamptz;
BEGIN
 IF current_user NOT IN ('service_role','postgres') OR p_owner IS NULL OR p_shift IS NULL OR p_source NOT LIKE 'connector:%'
 THEN RETURN NULL;END IF;
 SELECT count(*) INTO v_count FROM reality_internal.shift_continuity_independent_reviews_v1 x
 WHERE x.owner_id=p_owner AND x.shift_id=p_shift AND x.source_ref=p_source AND x.provider_original_settlement IS NOT NULL;
 IF v_count<>1 THEN RETURN NULL;END IF;
 SELECT x.* INTO r FROM reality_internal.shift_continuity_independent_reviews_v1 x
 WHERE x.owner_id=p_owner AND x.shift_id=p_shift AND x.source_ref=p_source AND x.provider_original_settlement IS NOT NULL;
 b:=r.provider_original_settlement;proof:=r.provider_decision_evidence;
 IF b->>'schema' IS DISTINCT FROM 'reality-provider-neutral-original-settlement-v1'
 OR b->>'owner_id' IS DISTINCT FROM p_owner::text OR b->>'shift_id' IS DISTINCT FROM p_shift::text
 OR b->>'original_work_id' IS DISTINCT FROM r.original_work_id OR b->>'source_ref' IS DISTINCT FROM p_source
 OR b->>'preparation_sha256' IS DISTINCT FROM r.provider_transition_preparation_sha256
 OR b->>'decision_evidence_sha256' IS DISTINCT FROM r.provider_decision_evidence_sha256
 OR b->'provider_scope' IS DISTINCT FROM r.provider_review_scope->'provider_scope'
 OR b->>'provider_key_sha256' IS DISTINCT FROM r.provider_review_scope->>'provider_key_sha256'
 OR b->>'independent_verifier_worker_run_id' IS DISTINCT FROM r.worker_run_id::text
 OR b->>'publisher_worker_run_id' IS DISTINCT FROM r.provider_review_scope->>'publisher_worker_run_id'
 OR b->>'publisher_worker_run_id'=b->>'independent_verifier_worker_run_id'
 OR b->>'review_event_id' IS DISTINCT FROM r.review_event_id::text
 OR b->>'verified_effect_count' IS DISTINCT FROM '1' OR b->>'acceptance_kind' IS DISTINCT FROM 'EXACT_REGISTERED_DRAFT_COMMIT'
 OR b->>'execution_authorized' IS DISTINCT FROM 'false' OR b->>'production_changed' IS DISTINCT FROM 'false'
 OR r.provider_original_settlement_sha256 IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(b::text,'UTF8')),'hex')
 OR r.provider_decision_evidence_sha256 IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex')
 OR r.provider_transition_preparation->>'archived_post_state' IS DISTINCT FROM 'COMMITTED'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 run
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=run.run_id
 WHERE run.run_id=r.worker_run_id AND run.status='COMPLETED' AND run.finished_at>=(b->>'recorded_at')::timestamptz
 AND w.owner_id=p_owner AND w.shift_id=p_shift AND w.operating_lane='NORMAL_SIGNED_SHIFT')
 THEN RETURN NULL;END IF;
 IF b ? 'ppf_effect_comparison' THEN
  SELECT a.* INTO res FROM reality_internal.owner_business_original_effect_approvals_v1 a
  WHERE a.owner_id=p_owner AND a.shift_id=p_shift AND a.original_work_id=r.original_work_id
   AND a.source_ref=p_source AND a.provider_attempt_scope=b->'provider_scope'
   AND a.reserved_worker_run_id::text=b->>'publisher_worker_run_id'
   AND a.provider_attempt_scope->>'reservation_receipt_sha256'=
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a.provider_reservation_binding::text,'UTF8')),'hex');
  IF NOT FOUND OR res.provider_reservation_binding->'ppf_effect_expectation' IS DISTINCT FROM pg_catalog.jsonb_build_object(
    'schema','reality-frozen-provider-effect-expectation-v1',
    'expected_state','COMMITTED','expected_effect_count',1,
    'condition','EXACT_RESERVED_EFFECT_ON_APPROVED_PAYLOAD',
    'not_a_model_forecast',true)
   OR res.reserved_at IS NULL
   OR pg_catalog.jsonb_array_length(proof->'signed_provider_observations') IS DISTINCT FROM 2
   OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(proof->'signed_provider_observations') x
    WHERE NOT coalesce((x#>>'{envelope,receipt,observed_at}')::timestamptz>res.reserved_at,false)
     OR x#>>'{envelope,receipt,state}' IS DISTINCT FROM 'COMMITTED'
     OR x#>>'{envelope,receipt,effect_count}' IS DISTINCT FROM '1'
     OR x#>>'{envelope,receipt,committed_attempt_nonce}' IS DISTINCT FROM res.provider_attempt_scope->>'attempt_nonce')
   OR b->'ppf_effect_comparison' IS DISTINCT FROM pg_catalog.jsonb_build_object(
    'status','FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION',
    'expectation_ref',res.provider_attempt_scope->>'reservation_receipt_sha256','decision_evidence_ref',b->>'decision_evidence_sha256',
    'expected_state','COMMITTED','observed_state','COMMITTED','expected_effect_count',1,'observed_effect_count',1,
    'not_a_model_forecast',true,'causal_influence_verified',false,'execution_authorized',false)
  THEN RETURN NULL;END IF;
  -- These signed times prove when the state was observed, not the time
  -- the effect occurred. The source contract does not attest event time.
  SELECT min((x#>>'{envelope,receipt,observed_at}')::timestamptz) INTO observed_at
   FROM pg_catalog.jsonb_array_elements(proof->'signed_provider_observations') x;
 END IF;
 SELECT u.* INTO e FROM public.universe_events u WHERE u.event_id::text=b->>'universe_event_id' AND u.event_kind='OUTCOME'
 AND u.entity_type='reality_provider_neutral_original_outcome_v1' AND u.epistemic_status='VERIFIED'
 AND u.continuity_root_id::text=b->>'continuity_root_id' AND u.payload->>'owner_id'=p_owner::text
 AND u.payload->>'shift_id'=p_shift::text AND u.payload->>'original_work_id'=r.original_work_id
 AND u.payload->>'source_ref'=p_source AND u.payload->>'settlement_receipt_id'=b->>'receipt_id'
 AND u.payload->>'settlement_sha256'=r.provider_original_settlement_sha256
 AND u.payload->>'acceptance_contract_sha256'=b->>'acceptance_contract_sha256'
 AND u.payload->>'provider_effect_verified'='true' AND u.payload->>'independent_original_acceptance_verified'='true'
 AND u.payload->>'original_job_completed'='true' AND u.payload->>'production_changed'='false' AND u.payload->>'execution_authorized'='false'
 AND u.evidence_refs ? r.provider_original_settlement_sha256 AND u.evidence_refs ? r.provider_decision_evidence_sha256
 AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT u.* INTO prior FROM public.universe_events u WHERE u.event_id=e.parent_event_id AND u.continuity_root_id=e.continuity_root_id
 AND u.worldline_id=e.worldline_id AND 'sha256:'||u.lineage_hash=b->>'prior_head_sha256';
 IF NOT FOUND OR e.provenance#>>'{continuity_spine,prior_lineage_hash}' IS DISTINCT FROM prior.lineage_hash
 OR e.provenance#>>'{continuity_spine,transformation_receipt_id}' IS DISTINCT FROM b->>'receipt_id' THEN RETURN NULL;END IF;
 iso:=pg_catalog.to_char(e.assertion_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
 basis:=pg_catalog.jsonb_build_object('spine_version','reality-continuity-spine-v2.1','continuity_root_id',e.continuity_root_id::text,
 'worldline_id',e.worldline_id::text,'parent_event_id',e.parent_event_id,'prior_lineage_hash',prior.lineage_hash,
 'stage','OUTCOME','entity_id',e.entity_id::text,'evidence_refs',e.evidence_refs,'transformation_receipt_id',b->>'receipt_id',
 'effective_time',iso,'assertion_time',iso,'epistemic_status','VERIFIED','payload',e.payload,'provenance',e.provenance);
 IF e.lineage_hash IS DISTINCT FROM pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(basis),'UTF8')),'hex')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c WHERE c.owner_id=p_owner AND c.shift_id=p_shift
 AND c.original_work_id=r.original_work_id AND c.source_ref=p_source AND c.source_event_id::text=b->>'goal_event_id'
 AND c.source_proof_sha256=b->>'source_proof_sha256' AND c.phase='RECEIPT_INDEPENDENTLY_RECONCILED' AND c.independent_receipt_event_id=e.event_id)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 x WHERE x.event_id=r.review_event_id
 AND x.owner_id=p_owner AND x.shift_id=p_shift AND x.original_work_id=r.original_work_id AND x.source_ref=p_source
 AND x.state='SHADOW_OBSERVED' AND x.governed_wake_worker_run_id=r.worker_run_id AND x.continuity_head_sha256=b->>'prior_head_sha256'
 AND x.continuity_revision::text=b->>'prior_revision')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 x WHERE x.owner_id=p_owner AND x.shift_id=p_shift
 AND x.original_work_id=r.original_work_id AND x.source_ref=p_source AND x.worker_run_id=r.worker_run_id
 AND x.continuity_root_id=e.continuity_root_id AND x.continuity_head_sha256=b->>'prior_head_sha256'
 AND x.expected_revision::text=b->>'prior_revision' AND x.reason_code='VERIFIED_TERMINAL_RETURN_RECONCILED'
 AND x.receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_build_object(
 'shift_id',x.shift_id,'owner_id',x.owner_id,'original_work_id',x.original_work_id,'source_ref',x.source_ref,'plan_fingerprint',x.plan_fingerprint,
 'frozen_shift_scope_sha256',x.frozen_shift_scope_sha256,'continuity_root_id',x.continuity_root_id,'continuity_head_sha256',x.continuity_head_sha256,
 'expected_revision',x.expected_revision,'worker_run_id',x.worker_run_id,'decision',x.decision,'reason_code',x.reason_code)::text,'UTF8')),'hex'))
 THEN RETURN NULL;END IF;
 SELECT u.event_id,u.worldline_id INTO tail FROM public.universe_events u WHERE u.continuity_root_id=e.continuity_root_id
 AND u.payload->>'owner_id'=p_owner::text AND u.payload->>'shift_id'=p_shift::text ORDER BY u.assertion_time DESC,u.event_id DESC LIMIT 1;
 IF NOT FOUND OR tail.worldline_id IS DISTINCT FROM e.worldline_id OR NOT EXISTS(
 WITH RECURSIVE chain(event_id,parent_event_id,depth) AS (
 SELECT u.event_id,u.parent_event_id,1 FROM public.universe_events u WHERE u.event_id=tail.event_id
 UNION ALL SELECT u.event_id,u.parent_event_id,c.depth+1 FROM chain c JOIN public.universe_events u ON u.event_id=c.parent_event_id
 WHERE c.depth<4096 AND u.continuity_root_id=e.continuity_root_id AND u.worldline_id=e.worldline_id)
 SELECT 1 FROM chain WHERE event_id=e.event_id) THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('status','INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK',
 'receipt',b,'receipt_sha256',r.provider_original_settlement_sha256,'verified_experience',e.payload->'verified_experience',
 'chronology',pg_catalog.jsonb_build_object(
  'actual_event_at',NULL,'provider_observed_at',observed_at,
  'independent_verification_recorded_at',b->>'recorded_at','understanding_asserted_at',e.assertion_time),
 'return_head_sha256','sha256:'||e.lineage_hash,'independent_original_outcome_verified',true,'universe_return_verified',true,
 'original_job_completed',true,'read_only',true,'execution_authorized',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.read_provider_neutral_original_settlement_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_provider_neutral_original_settlement_v1(uuid,uuid,text) TO service_role;
COMMIT;
