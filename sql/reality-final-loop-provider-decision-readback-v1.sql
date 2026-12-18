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
 'ppf_frozen_effect_expectation',b->'ppf_effect_expectation','ppf_reserved_at',p.reserved_at,
 'read_only',true,'provider_outcome_verified',false,'execution_authorized',false,'replay_authorized',false,
 'new_attempt_authorized',false,'original_job_completed',false,'production_changed',false);
END $$;
REVOKE ALL ON FUNCTION public.reality_read_claimed_provider_decision_evidence_v1(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_claimed_provider_decision_evidence_v1(uuid,uuid,uuid,uuid) TO service_role;

-- Retain the fresh proof pair on the existing independent review row.
-- This is an immutable evidence record, NOT an authority or settlement receipt.
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD COLUMN IF NOT EXISTS provider_decision_evidence jsonb,
 ADD COLUMN IF NOT EXISTS provider_decision_evidence_sha256 text,
 ADD COLUMN IF NOT EXISTS provider_decision_recorded_at timestamptz;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD CONSTRAINT provider_decision_evidence_binding_v1 CHECK (
 (provider_decision_evidence IS NULL AND provider_decision_evidence_sha256 IS NULL AND provider_decision_recorded_at IS NULL)
 OR ((provider_observation_evidence IS NOT NULL AND provider_decision_recorded_at IS NOT NULL
 AND provider_decision_evidence->>'archive_sha256'=provider_observation_evidence_sha256
 AND provider_decision_evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(provider_decision_evidence::text,'UTF8')),'hex')) IS TRUE));
CREATE OR REPLACE FUNCTION reality_internal.preserve_provider_decision_evidence_v1()
 RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
BEGIN
 IF OLD.provider_decision_evidence IS NOT NULL AND (
 NEW.provider_decision_evidence IS DISTINCT FROM OLD.provider_decision_evidence OR
 NEW.provider_decision_evidence_sha256 IS DISTINCT FROM OLD.provider_decision_evidence_sha256 OR
 NEW.provider_decision_recorded_at IS DISTINCT FROM OLD.provider_decision_recorded_at)
 THEN RAISE EXCEPTION 'IMMUTABLE_PROVIDER_DECISION_EVIDENCE'; END IF;
 RETURN NEW;
END $fn$;
CREATE TRIGGER preserve_provider_decision_evidence_v1 BEFORE UPDATE
 ON reality_internal.shift_continuity_independent_reviews_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.preserve_provider_decision_evidence_v1();
CREATE OR REPLACE FUNCTION public.reality_record_claimed_provider_decision_evidence_v1(
 p_incident_id uuid,p_claim_id uuid,p_worker_run_id uuid,p_event_id uuid,p_archive_sha256 text,p_observations jsonb,p_receipts jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE r reality_internal.shift_continuity_independent_reviews_v1%rowtype;
 v jsonb; a jsonb; s jsonb; o jsonb; rec jsonb; h jsonb; f text; n int:=0;
 body jsonb; digest text; state text; seq text;
BEGIN
 IF current_user<>'service_role' OR coalesce(p_archive_sha256,'')!~'^sha256:[a-f0-9]{64}$'

 OR pg_catalog.jsonb_typeof(p_observations) IS DISTINCT FROM 'array'
 OR pg_catalog.jsonb_typeof(p_receipts) IS DISTINCT FROM 'array'
 OR pg_catalog.octet_length(p_observations::text)>18000
 THEN RAISE EXCEPTION 'PROVIDER_DECISION_EVIDENCE_SCOPE_REQUIRED'; END IF;
 IF pg_catalog.jsonb_array_length(p_observations)<>2 OR pg_catalog.jsonb_array_length(p_receipts)<>2
 THEN RAISE EXCEPTION 'PROVIDER_DECISION_PAIR_REQUIRED'; END IF;
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE incident_id=p_incident_id AND claim_id=p_claim_id AND worker_run_id=p_worker_run_id
 AND review_event_id=p_event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_DECISION_CLAIM_REQUIRED'; END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=p_event_id FOR UPDATE;
 v:=public.reality_read_claimed_provider_decision_evidence_v1(p_incident_id,p_claim_id,p_worker_run_id,p_event_id);
 IF v IS NULL OR v->>'provider_observation_evidence_sha256' IS DISTINCT FROM p_archive_sha256
 THEN RAISE EXCEPTION 'PROVIDER_DECISION_CANONICAL_ARCHIVE_REQUIRED'; END IF;
 a:=v->'provider_observation_evidence';s:=v->'provider_scope';
 state:=a#>>'{signed_provider_observations,0,envelope,receipt,state}';
 seq:=a#>>'{signed_provider_observations,0,envelope,receipt,sequence}';
 IF state IS NULL OR state NOT IN ('COMMITTED','FENCED_UNCOMMITTED') OR coalesce(seq,'')!~'^[0-9]+$'

 OR p_observations#>>'{0,challenge}' IS NOT DISTINCT FROM p_observations#>>'{1,challenge}'
 THEN RAISE EXCEPTION 'PROVIDER_DECISION_TERMINAL_PAIR_REQUIRED'; END IF;
 FOR o IN SELECT value FROM pg_catalog.jsonb_array_elements(p_observations) LOOP
  rec:=o->'envelope'->'receipt';
  IF coalesce(o->>'challenge','')!~'^[a-f0-9-]{36}$'

   OR rec->>'challenge' IS DISTINCT FROM o->>'challenge'
   OR rec->>'schema' IS DISTINCT FROM 'reality-provider-attempt-observation-v1'
   OR coalesce(o->'envelope'->>'signature','')!~'^[A-Za-z0-9+/]{86}==$'

   OR coalesce(o->>'verified_at','')!~'^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
   OR coalesce(p_receipts->>n,'')!~'^sha256:[a-f0-9]{64}$'

   OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(a->'signed_provider_observations') old WHERE old->>'challenge'=o->>'challenge')
   OR rec->>'state' IS DISTINCT FROM state OR rec->>'sequence' IS DISTINCT FROM seq
   OR (state='COMMITTED' AND (rec->>'effect_count' IS DISTINCT FROM '1' OR rec->>'committed_attempt_nonce' IS DISTINCT FROM s->>'attempt_nonce'))
   OR (state='FENCED_UNCOMMITTED' AND (rec->>'effect_count' IS DISTINCT FROM '0' OR rec->>'committed_attempt_nonce' IS NOT NULL))
  THEN RAISE EXCEPTION 'PROVIDER_DECISION_FRESH_ENVELOPE_REQUIRED'; END IF;
  FOREACH f IN ARRAY ARRAY['provider_id','owner_id','shift_id','original_work_id','reservation_receipt_sha256','effect_id','attempt_nonce','payload_sha256'] LOOP
   IF rec->>f IS NULL OR rec->>f IS DISTINCT FROM s->>f THEN RAISE EXCEPTION 'PROVIDER_DECISION_ENVELOPE_SCOPE_DRIFT'; END IF;
  END LOOP;
  n:=n+1;
 END LOOP;
 body:=pg_catalog.jsonb_build_object('schema','reality-provider-decision-evidence-v1','archive_sha256',p_archive_sha256,
 'provider_scope',s,'provider_key_sha256',v->>'provider_key_sha256','continuity_head_sha256',v->>'continuity_head_sha256',
 'continuity_revision',v->'continuity_revision','incident_id',p_incident_id,'claim_id',p_claim_id,'worker_run_id',p_worker_run_id,
 'event_id',p_event_id,'signed_provider_observations',p_observations,'provider_observation_receipt_sha256s',p_receipts);
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body::text,'UTF8')),'hex');
 IF r.provider_decision_evidence IS NOT NULL THEN
  IF r.provider_decision_evidence IS DISTINCT FROM body OR r.provider_decision_evidence_sha256 IS DISTINCT FROM digest
  THEN RAISE EXCEPTION 'IMMUTABLE_PROVIDER_DECISION_EVIDENCE_CONFLICT'; END IF;
 ELSE
  UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET provider_decision_evidence=body,
  provider_decision_evidence_sha256=digest,provider_decision_recorded_at=pg_catalog.clock_timestamp()
  WHERE incident_id=p_incident_id AND claim_id=p_claim_id AND provider_decision_evidence IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_DECISION_EVIDENCE_CAS_FAILED'; END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status','PROVIDER_DECISION_EVIDENCE_ARCHIVED_NOT_AUTHORIZED',
 'incident_id',p_incident_id,'claim_id',p_claim_id,'worker_run_id',p_worker_run_id,'event_id',p_event_id,
 'provider_decision_evidence_sha256',digest,'provider_decision_evidence',body,
 'execution_authorized',false,'replay_authorized',false,'new_attempt_authorized',false,'original_job_completed',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_record_claimed_provider_decision_evidence_v1(uuid,uuid,uuid,uuid,text,jsonb,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_claimed_provider_decision_evidence_v1(uuid,uuid,uuid,uuid,text,jsonb,jsonb) TO service_role;

-- A durable, typed preparation on the existing independent review row, not a
-- second job/receipt ledger. The signed pair is immutable evidence, not a
-- substitute for cryptographic verification, owner authority or acceptance.
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD COLUMN IF NOT EXISTS provider_transition_preparation jsonb,
 ADD COLUMN IF NOT EXISTS provider_transition_preparation_sha256 text;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD CONSTRAINT provider_transition_preparation_binding_v1 CHECK (
 (provider_transition_preparation IS NULL AND provider_transition_preparation_sha256 IS NULL)
 OR ((provider_decision_evidence IS NOT NULL AND
 provider_transition_preparation->>'decision_evidence_sha256'=provider_decision_evidence_sha256 AND
 provider_transition_preparation->>'execution_authorized'='false' AND
 provider_transition_preparation->>'recovery_grant_issued'='false' AND
 provider_transition_preparation->>'settlement_receipt_issued'='false' AND
 provider_transition_preparation_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
 pg_catalog.convert_to(provider_transition_preparation::text,'UTF8')),'hex')) IS TRUE));
CREATE OR REPLACE FUNCTION reality_internal.preserve_provider_transition_preparation_v1()
 RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
BEGIN
 IF OLD.provider_transition_preparation IS NOT NULL AND (
 NEW.provider_transition_preparation IS DISTINCT FROM OLD.provider_transition_preparation OR
 NEW.provider_transition_preparation_sha256 IS DISTINCT FROM OLD.provider_transition_preparation_sha256)
 THEN RAISE EXCEPTION 'IMMUTABLE_PROVIDER_TRANSITION_PREPARATION'; END IF;
 RETURN NEW;
END $fn$;
CREATE TRIGGER preserve_provider_transition_preparation_v1 BEFORE UPDATE
 ON reality_internal.shift_continuity_independent_reviews_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.preserve_provider_transition_preparation_v1();

-- The signed reviewer has already verified the provider signatures twice.
-- This RPC independently rechecks identity and the archived digest under
-- the same active claim/lease and locks the event, then freezes the required
-- next transition on that review. No effect or new wake is authorized.
CREATE OR REPLACE FUNCTION public.reality_prepare_claimed_provider_transition_v1(
 p_incident_id uuid,p_claim_id uuid,p_worker_run_id uuid,p_event_id uuid,p_decision_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE r reality_internal.shift_continuity_independent_reviews_v1%rowtype;
 v jsonb; b jsonb; s jsonb; state text; body jsonb; digest text;
BEGIN
 IF current_user<>'service_role' OR coalesce(p_decision_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'PROVIDER_TRANSITION_PREPARATION_EXACT_SCOPE_REQUIRED'; END IF;
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE incident_id=p_incident_id AND claim_id=p_claim_id AND worker_run_id=p_worker_run_id
 AND review_event_id=p_event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_TRANSITION_PREPARATION_CLAIM_REQUIRED'; END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=p_event_id FOR UPDATE;
 v:=public.reality_read_claimed_provider_decision_evidence_v1(p_incident_id,p_claim_id,p_worker_run_id,p_event_id);
 b:=r.provider_decision_evidence;s:=v->'provider_scope';
 IF v IS NULL OR b IS NULL OR r.provider_decision_evidence_sha256 IS DISTINCT FROM p_decision_sha256
 OR p_decision_sha256 IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(b::text,'UTF8')),'hex')
 OR b->>'archive_sha256' IS DISTINCT FROM v->>'provider_observation_evidence_sha256'
 OR b->'provider_scope' IS DISTINCT FROM s
 OR b->>'provider_key_sha256' IS DISTINCT FROM v->>'provider_key_sha256'
 OR b->>'continuity_head_sha256' IS DISTINCT FROM v->>'continuity_head_sha256'
 OR b->'continuity_revision' IS DISTINCT FROM v->'continuity_revision'
 OR b->>'incident_id' IS DISTINCT FROM p_incident_id::text OR b->>'claim_id' IS DISTINCT FROM p_claim_id::text
 OR b->>'worker_run_id' IS DISTINCT FROM p_worker_run_id::text OR b->>'event_id' IS DISTINCT FROM p_event_id::text
 THEN RAISE EXCEPTION 'PROVIDER_TRANSITION_PREPARATION_ARCHIVE_OR_HEAD_DRIFT'; END IF;
 state:=b#>>'{signed_provider_observations,0,envelope,receipt,state}';
 IF state IS NULL OR state NOT IN ('COMMITTED','FENCED_UNCOMMITTED')
 OR b#>>'{signed_provider_observations,1,envelope,receipt,state}' IS DISTINCT FROM state
 OR b#>>'{signed_provider_observations,0,challenge}' IS NOT DISTINCT FROM b#>>'{signed_provider_observations,1,challenge}'
 OR b#>>'{provider_observation_receipt_sha256s,0}' IS NOT DISTINCT FROM b#>>'{provider_observation_receipt_sha256s,1}'
 THEN RAISE EXCEPTION 'PROVIDER_TRANSITION_PREPARATION_TERMINAL_PAIR_REQUIRED';END IF;
 body:=pg_catalog.jsonb_build_object('schema','reality-provider-transition-preparation-v1',
 'decision_evidence_sha256',p_decision_sha256,'owner_id',r.owner_id,'shift_id',r.shift_id,
 'original_work_id',r.original_work_id,'source_ref',r.source_ref,'provider_scope',s,
 'continuity_head_sha256',v->>'continuity_head_sha256','continuity_revision',v->'continuity_revision',
 'incident_id',p_incident_id,'claim_id',p_claim_id,'worker_run_id',p_worker_run_id,'event_id',p_event_id,
 'archived_post_state',state,
 'required_transition',CASE WHEN state='COMMITTED' THEN 'QUALIFY_PROVIDER_NEUTRAL_ORIGINAL_SETTLEMENT'
 ELSE 'QUALIFY_BOUNDED_ATOMIC_SUCCESSOR_AUTHORITY' END,
 'additional_exact_recovery_authority_required',state='FENCED_UNCOMMITTED',
 'independent_original_acceptance_required',state='COMMITTED',
 'provider_signature_reverification_required_before_transition',true,
 'initial_approval_preserved',true,'original_obligation_remains_open',true,
 'execution_authorized',false,'replay_authorized',false,'new_attempt_authorized',false,
 'recovery_grant_issued',false,'settlement_receipt_issued',false,'verified_learning_eligible',false,
 'original_job_completed',false,'production_changed',false);
 -- The comparison is part of the existing archived signed-review receipt,
 -- not a transition authorization or a retrospective model forecast.
 IF v->'ppf_frozen_effect_expectation'=pg_catalog.jsonb_build_object(
    'schema','reality-frozen-provider-effect-expectation-v1',
    'expected_state','COMMITTED','expected_effect_count',1,
    'condition','EXACT_RESERVED_EFFECT_ON_APPROVED_PAYLOAD','not_a_model_forecast',true)
 AND v->>'ppf_reserved_at' IS NOT NULL
 AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(b->'signed_provider_observations') x
  WHERE NOT coalesce((x#>>'{envelope,receipt,observed_at}')::timestamptz>(v->>'ppf_reserved_at')::timestamptz,false)
   OR x#>>'{envelope,receipt,effect_count}' IS DISTINCT FROM CASE WHEN state='COMMITTED' THEN '1' ELSE '0' END)
 THEN
  body:=body||pg_catalog.jsonb_build_object('ppf_effect_comparison',pg_catalog.jsonb_build_object(
   'status',CASE WHEN state='COMMITTED' THEN 'FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION'
    ELSE 'FROZEN_EFFECT_EXPECTATION_NOT_REALIZED' END,
   'expectation_ref',s->>'reservation_receipt_sha256','decision_evidence_ref',p_decision_sha256,
   'expected_state','COMMITTED','observed_state',state,'expected_effect_count',1,
   'observed_effect_count',CASE WHEN state='COMMITTED' THEN 1 ELSE 0 END,
   'not_a_model_forecast',true,'causal_influence_verified',false,'execution_authorized',false));
 END IF;
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body::text,'UTF8')),'hex');
 IF r.provider_transition_preparation IS NOT NULL THEN
  IF r.provider_transition_preparation IS DISTINCT FROM body OR r.provider_transition_preparation_sha256 IS DISTINCT FROM digest
  THEN RAISE EXCEPTION 'PROVIDER_TRANSITION_PREPARATION_CONFLICT'; END IF;
 ELSE
  UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET
   provider_transition_preparation=body,provider_transition_preparation_sha256=digest
  WHERE incident_id=p_incident_id AND claim_id=p_claim_id AND provider_transition_preparation IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_TRANSITION_PREPARATION_CAS_LOST'; END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status','PROVIDER_TRANSITION_PREPARATION_DURABLY_RECORDED',
 'preparation',body,'preparation_sha256',digest,'execution_authorized',false,'original_job_completed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_prepare_claimed_provider_transition_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_prepare_claimed_provider_transition_v1(uuid,uuid,uuid,uuid,text) TO service_role;

-- One explicit, bounded successor grant. Reuse the existing review ledger.
-- No initial approval reset, successor registration, dispatch, or settlement.
-- The authenticated owner may grant one opportunity for the exact same
-- INTERNAL_DRAFT effect; any later execution must independently reverify
-- the signed tombstone and consume the grant under a distinct signed claim.
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD COLUMN IF NOT EXISTS provider_recovery_grant jsonb,
 ADD COLUMN IF NOT EXISTS provider_recovery_grant_sha256 text;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD CONSTRAINT provider_recovery_grant_binding_v1 CHECK (
 (provider_recovery_grant IS NULL AND provider_recovery_grant_sha256 IS NULL)
 OR ((provider_transition_preparation IS NOT NULL AND
 provider_transition_preparation->>'archived_post_state'='FENCED_UNCOMMITTED' AND
 provider_recovery_grant->>'preparation_sha256'=provider_transition_preparation_sha256 AND
 provider_recovery_grant->>'owner_id'=owner_id::text AND
 provider_recovery_grant->>'shift_id'=shift_id::text AND
 provider_recovery_grant->>'original_work_id'=original_work_id AND
 provider_recovery_grant->>'source_ref'=source_ref AND
 provider_recovery_grant->>'maximum_successor_attempts'='1' AND
 provider_recovery_grant->>'execution_authorized'='false' AND
 provider_recovery_grant->>'initial_approval_preserved'='true' AND
 provider_recovery_grant_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
 pg_catalog.convert_to(provider_recovery_grant::text,'UTF8')),'hex')) IS TRUE));
CREATE UNIQUE INDEX final_loop_one_provider_recovery_grant_per_original_v1
 ON reality_internal.shift_continuity_independent_reviews_v1(owner_id,original_work_id)
 WHERE provider_recovery_grant IS NOT NULL;
CREATE UNIQUE INDEX final_loop_provider_recovery_owner_request_v1
 ON reality_internal.shift_continuity_independent_reviews_v1((provider_recovery_grant->>'owner_request_id'))
 WHERE provider_recovery_grant IS NOT NULL;
CREATE OR REPLACE FUNCTION reality_internal.preserve_provider_recovery_grant_v1()
 RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
BEGIN
 IF OLD.provider_recovery_grant IS NOT NULL AND (
 NEW.provider_recovery_grant IS DISTINCT FROM OLD.provider_recovery_grant OR
 NEW.provider_recovery_grant_sha256 IS DISTINCT FROM OLD.provider_recovery_grant_sha256)
 THEN RAISE EXCEPTION 'IMMUTABLE_PROVIDER_RECOVERY_GRANT';END IF;
 RETURN NEW;
END $fn$;
CREATE TRIGGER preserve_provider_recovery_grant_v1 BEFORE UPDATE
 ON reality_internal.shift_continuity_independent_reviews_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.preserve_provider_recovery_grant_v1();

CREATE OR REPLACE FUNCTION public.reality_owner_grant_one_provider_successor_v1(
 p_incident_id uuid,p_preparation_sha256 text,p_owner_request_id uuid,p_intent text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE v_owner uuid:=auth.uid(); r reality_internal.shift_continuity_independent_reviews_v1%rowtype;
 b record; sh record; g jsonb; prep jsonb; scope jsonb; witness jsonb; src jsonb;
 body jsonb; digest text; stamp timestamptz:=pg_catalog.clock_timestamp(); expires timestamptz;
BEGIN
 IF v_owner IS NULL OR auth.jwt()->>'role' IS DISTINCT FROM 'authenticated'
 OR coalesce(auth.jwt()->>'is_anonymous','false')<>'false'
 OR p_incident_id IS NULL OR p_owner_request_id IS NULL
 OR p_intent IS DISTINCT FROM 'OWNER_APPROVE_ONE_EXACT_FENCED_PROVIDER_SUCCESSOR'
 OR coalesce(p_preparation_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_EXACT_AUTHENTICATED_OWNER_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE incident_id=p_incident_id AND owner_id=v_owner FOR UPDATE;
 IF NOT FOUND OR r.provider_transition_preparation_sha256 IS DISTINCT FROM p_preparation_sha256
 OR r.provider_transition_preparation IS NULL
 OR p_preparation_sha256 IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
 pg_catalog.convert_to(r.provider_transition_preparation::text,'UTF8')),'hex')
 THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_EXACT_PREPARATION_REQUIRED';END IF;
 -- Repeated owner request reads its existing receipt without new allocation.
 IF r.provider_recovery_grant IS NOT NULL THEN
  IF r.provider_recovery_grant->>'owner_request_id' IS DISTINCT FROM p_owner_request_id::text
  THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_GRANT_ALREADY_ALLOCATED';END IF;
  RETURN pg_catalog.jsonb_build_object('status','PROVIDER_RECOVERY_GRANT_ALREADY_RECORDED_NO_REPLAY',
   'grant',r.provider_recovery_grant,'grant_sha256',r.provider_recovery_grant_sha256,
   'new_grant_allocated',false,'execution_authorized',false,'original_job_completed',false);
 END IF;
 prep:=r.provider_transition_preparation;scope:=prep->'provider_scope';
 IF prep->>'schema' IS DISTINCT FROM 'reality-provider-transition-preparation-v1'
 OR prep->>'archived_post_state' IS DISTINCT FROM 'FENCED_UNCOMMITTED'
 OR prep->>'required_transition' IS DISTINCT FROM 'QUALIFY_BOUNDED_ATOMIC_SUCCESSOR_AUTHORITY'
 OR prep->>'additional_exact_recovery_authority_required' IS DISTINCT FROM 'true'
 OR prep->>'decision_evidence_sha256' IS DISTINCT FROM r.provider_decision_evidence_sha256
 OR prep->>'owner_id' IS DISTINCT FROM v_owner::text OR prep->>'shift_id' IS DISTINCT FROM r.shift_id::text
 OR prep->>'original_work_id' IS DISTINCT FROM r.original_work_id OR prep->>'source_ref' IS DISTINCT FROM r.source_ref
 OR prep->>'execution_authorized' IS DISTINCT FROM 'false'
 OR prep->>'original_obligation_remains_open' IS DISTINCT FROM 'true'
 OR r.provider_decision_recorded_at IS NULL OR r.provider_decision_recorded_at<stamp-interval '30 minutes'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 run
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
  WHERE run.run_id=r.worker_run_id AND run.status='COMPLETED' AND run.finished_at IS NOT NULL
  AND run.finished_at>=r.provider_decision_recorded_at AND wake.owner_id=v_owner AND wake.shift_id=r.shift_id
  AND wake.operating_lane='NORMAL_SIGNED_SHIFT')
 THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_FENCED_SIGNED_REVIEW_REQUIRED';END IF;
 SELECT s.planned_end_at,w.source_scope INTO sh
 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id
 AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE s.shift_id=r.shift_id AND s.owner_id=v_owner AND s.authorized_at IS NOT NULL
 AND s.closed_at IS NULL AND s.planned_start_at<=stamp AND s.planned_end_at>stamp
 AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
 AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' FOR UPDATE OF s,w;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_CURRENT_BUSINESS_WARRANT_REQUIRED';END IF;
 SELECT x INTO src FROM pg_catalog.jsonb_array_elements(sh.source_scope) x
 WHERE x->>'source_ref'=r.source_ref AND coalesce(x->>'step_index','')~'^[2-5]$';
 IF NOT FOUND OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(sh.source_scope) x
 WHERE x->>'source_ref'=r.source_ref)<>1
 THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_EXACT_WARRANT_SOURCE_REQUIRED';END IF;
 SELECT a.* INTO STRICT b FROM reality_internal.owner_business_original_effect_approvals_v1 a
 WHERE a.owner_id=v_owner AND a.shift_id=r.shift_id AND a.original_work_id=r.original_work_id AND a.source_ref=r.source_ref
 AND a.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY' AND a.provider_attempt_scope=scope
 AND a.effect_type='INTERNAL_DRAFT' AND a.approval_request_id IS NOT NULL AND a.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 AND a.payload_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a.effect_payload,'UTF8')),'hex')
 AND a.provider_reservation_binding->>'provider_key_sha256'=r.provider_review_scope->>'provider_key_sha256'
 AND scope->>'reservation_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a.provider_reservation_binding::text,'UTF8')),'hex')
 FOR UPDATE;
 witness:=reality_internal.read_final_loop_connector_source_witness_v1(v_owner,r.shift_id,r.source_ref,(src->>'step_index')::int);
 IF witness->>'status' IS DISTINCT FROM 'EXACT_CONNECTOR_ORIGINAL_SOURCE_OBSERVED'
 OR witness->>'original_work_id' IS DISTINCT FROM r.original_work_id
 OR witness#>>'{source_witness,packet_id}' IS DISTINCT FROM b.packet_id::text
 OR witness#>>'{source_witness,payload_sha256}' IS DISTINCT FROM b.payload_sha256
 OR witness#>>'{source_witness,approval_receipt_sha256}' IS DISTINCT FROM b.approval_receipt_sha256
 OR witness#>>'{source_witness,source_epoch_fingerprint}' IS DISTINCT FROM b.source_epoch_fingerprint
 OR witness#>>'{source_witness,provider_review_key_sha256}' IS DISTINCT FROM r.provider_review_scope->>'provider_key_sha256'
 THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_CURRENT_SOURCE_WITNESS_REQUIRED';END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(r.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM v_owner::text OR g->>'shift_id' IS DISTINCT FROM r.shift_id::text
 OR g->>'continuity_root_id' IS DISTINCT FROM b.provider_reservation_binding->>'continuity_root_id'
 OR g->>'continuity_head_sha256' IS DISTINCT FROM prep->>'continuity_head_sha256'
 OR g->>'revision' IS DISTINCT FROM prep->>'continuity_revision'
 OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') o
 WHERE o->>'source_ref'=r.source_ref AND o->>'original_work_id'=r.original_work_id
 AND o->>'continuity_identity_verified'='true' AND o->>'source_proof_verified'='true'
 AND o->>'qualifier_digest_verified'='true' AND o->>'independent_original_outcome_verified'='false'
 AND o->>'next_qualified_action'='RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY')<>1
 THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_CURRENT_CONTINUITY_REQUIRED';END IF;
 expires:=least(sh.planned_end_at,stamp+interval '30 minutes');
 body:=pg_catalog.jsonb_build_object('schema','reality-bounded-provider-recovery-grant-v1',
 'grant_id',pg_catalog.gen_random_uuid(),'owner_request_id',p_owner_request_id,'owner_id',v_owner,
 'shift_id',r.shift_id,'original_work_id',r.original_work_id,'source_ref',r.source_ref,
 'packet_id',b.packet_id,'initial_approval_receipt_sha256',b.approval_receipt_sha256,
 'initial_approval_preserved',true,'preparation_sha256',p_preparation_sha256,
 'prior_attempt_nonce',scope->>'attempt_nonce','effect_id',scope->>'effect_id',
 'provider_key_sha256',r.provider_review_scope->>'provider_key_sha256',
 'payload_sha256',b.payload_sha256,'target_ref',b.target_ref,'effect_type',b.effect_type,
 'source_epoch_fingerprint',b.source_epoch_fingerprint,'continuity_head_sha256',prep->>'continuity_head_sha256',
 'continuity_revision',prep->'continuity_revision','maximum_successor_attempts',1,
 'granted_at',stamp,'expires_at',expires,'successor_claim_required',true,
 'fresh_independent_provider_fence_required',true,'execution_authorized',false,'replay_authorized',false,
 'new_attempt_reserved',false,'original_job_completed',false,'production_changed',false);
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body::text,'UTF8')),'hex');
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET provider_recovery_grant=body,
 provider_recovery_grant_sha256=digest WHERE incident_id=r.incident_id AND provider_recovery_grant IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_RECOVERY_GRANT_CAS_LOST';END IF;
 RETURN pg_catalog.jsonb_build_object('status','ONE_EXACT_PROVIDER_RECOVERY_GRANT_RECORDED',
 'grant',body,'grant_sha256',digest,'new_grant_allocated',true,'execution_authorized',false,
 'original_job_completed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_owner_grant_one_provider_successor_v1(uuid,text,uuid,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_grant_one_provider_successor_v1(uuid,text,uuid,text) TO authenticated;
COMMIT;
