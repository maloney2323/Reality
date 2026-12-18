-- Apply after provider-decision-readback and the canonical connector graph.
-- Existing review/claim/Universe ledgers only. No provider calls or live grants.
BEGIN;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD COLUMN IF NOT EXISTS provider_successor_reservation jsonb,
 ADD COLUMN IF NOT EXISTS provider_successor_reservation_sha256 text,
 ADD COLUMN IF NOT EXISTS provider_original_settlement jsonb,
 ADD COLUMN IF NOT EXISTS provider_original_settlement_sha256 text;
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD CONSTRAINT provider_successor_reservation_binding_v1 CHECK (
 (provider_successor_reservation IS NULL AND provider_successor_reservation_sha256 IS NULL)
 OR ((provider_recovery_grant IS NOT NULL
 AND provider_successor_reservation->>'grant_sha256'=provider_recovery_grant_sha256
 AND provider_successor_reservation->>'prior_attempt_nonce'=provider_recovery_grant->>'prior_attempt_nonce'
 AND provider_successor_reservation->>'successor_nonce'<>provider_recovery_grant->>'prior_attempt_nonce'
 AND provider_successor_reservation->>'execution_authorized'='false'
 AND provider_successor_reservation_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
 pg_catalog.convert_to(provider_successor_reservation::text,'UTF8')),'hex')) IS TRUE));
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD CONSTRAINT provider_original_settlement_binding_v1 CHECK (
 (provider_original_settlement IS NULL AND provider_original_settlement_sha256 IS NULL)
 OR ((provider_transition_preparation->>'archived_post_state'='COMMITTED'
 AND provider_original_settlement->>'preparation_sha256'=provider_transition_preparation_sha256
 AND provider_original_settlement->>'owner_id'=owner_id::text
 AND provider_original_settlement->>'shift_id'=shift_id::text
 AND provider_original_settlement->>'original_work_id'=original_work_id
 AND provider_original_settlement->>'source_ref'=source_ref
 AND provider_original_settlement->>'execution_authorized'='false'
 AND provider_original_settlement_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
 pg_catalog.convert_to(provider_original_settlement::text,'UTF8')),'hex')) IS TRUE));
CREATE UNIQUE INDEX final_loop_provider_original_settlement_once_v1
 ON reality_internal.shift_continuity_independent_reviews_v1(owner_id,original_work_id)
 WHERE provider_original_settlement IS NOT NULL;
CREATE OR REPLACE FUNCTION reality_internal.preserve_provider_terminal_transitions_v1()
 RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
BEGIN
 IF (OLD.provider_successor_reservation IS NOT NULL AND
 (NEW.provider_successor_reservation IS DISTINCT FROM OLD.provider_successor_reservation OR
 NEW.provider_successor_reservation_sha256 IS DISTINCT FROM OLD.provider_successor_reservation_sha256))
 OR (OLD.provider_original_settlement IS NOT NULL AND
 (NEW.provider_original_settlement IS DISTINCT FROM OLD.provider_original_settlement OR
 NEW.provider_original_settlement_sha256 IS DISTINCT FROM OLD.provider_original_settlement_sha256))
 THEN RAISE EXCEPTION 'IMMUTABLE_PROVIDER_TERMINAL_TRANSITION';END IF;
 RETURN NEW;
END $fn$;
CREATE TRIGGER preserve_provider_terminal_transitions_v1 BEFORE UPDATE
 ON reality_internal.shift_continuity_independent_reviews_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.preserve_provider_terminal_transitions_v1();

-- One atomic registration reservation; registration is not execution.
-- A completed independent review must have supplied a genuinely fresh
-- fence. Stale evidence requires re-observation, never a replay.
CREATE OR REPLACE FUNCTION public.reality_claim_fenced_provider_successor_v1(
 p_incident_id uuid,p_grant_sha256 text,p_worker_run_id uuid,p_event_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE r reality_internal.shift_continuity_independent_reviews_v1%rowtype;
 gb jsonb; proof jsonb; g jsonb; b record; ev record; body jsonb; digest text;
 stamp timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF current_user<>'service_role' OR p_worker_run_id IS NULL OR p_event_id IS NULL
 OR coalesce(p_grant_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'EXACT_PROVIDER_SUCCESSOR_SIGNED_CLAIM_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1 WHERE incident_id=p_incident_id FOR UPDATE;
 IF NOT FOUND OR r.provider_recovery_grant_sha256 IS DISTINCT FROM p_grant_sha256 OR r.provider_recovery_grant IS NULL
 THEN RAISE EXCEPTION 'EXACT_PROVIDER_RECOVERY_GRANT_REQUIRED';END IF;
 IF r.provider_successor_reservation IS NOT NULL THEN RETURN pg_catalog.jsonb_build_object(
 'status','PROVIDER_SUCCESSOR_ALREADY_RESERVED_RECONCILE_ONLY','registration_permitted',false,'execution_authorized',false);END IF;
 gb:=r.provider_recovery_grant;proof:=r.provider_decision_evidence;
 IF gb->>'preparation_sha256' IS DISTINCT FROM r.provider_transition_preparation_sha256
 OR gb->>'maximum_successor_attempts' IS DISTINCT FROM '1' OR gb->>'effect_type' IS DISTINCT FROM 'INTERNAL_DRAFT'
 OR (gb->>'expires_at')::timestamptz<=stamp OR r.provider_original_settlement IS NOT NULL
 OR r.provider_transition_preparation->>'archived_post_state' IS DISTINCT FROM 'FENCED_UNCOMMITTED'
 OR r.provider_decision_recorded_at IS NULL OR r.provider_decision_recorded_at<stamp-interval '30 seconds'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 run
 WHERE run.run_id=r.worker_run_id AND run.status='COMPLETED' AND run.finished_at IS NOT NULL)
 OR p_worker_run_id=r.worker_run_id OR p_worker_run_id::text=r.provider_review_scope->>'publisher_worker_run_id'
 OR p_worker_run_id::text=r.provider_review_scope->>'investigation_worker_run_id'
 OR pg_catalog.jsonb_array_length(proof->'signed_provider_observations') IS DISTINCT FROM 2
 OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(proof->'signed_provider_observations') x
 WHERE x#>>'{envelope,receipt,state}' IS DISTINCT FROM 'FENCED_UNCOMMITTED'
 OR x#>>'{envelope,receipt,effect_count}' IS DISTINCT FROM '0'
 OR x#>>'{envelope,receipt,attempt_nonce}' IS DISTINCT FROM gb->>'prior_attempt_nonce'
 OR coalesce((x#>>'{envelope,receipt,observed_at}')::timestamptz BETWEEN stamp-interval '30 seconds' AND stamp+interval '5 seconds',false)=false)
 THEN RAISE EXCEPTION 'PROVIDER_SUCCESSOR_FRESH_FENCE_AND_BOUNDED_GRANT_REQUIRED';END IF;
 SELECT e.* INTO ev FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.event_id=p_event_id AND e.owner_id=r.owner_id AND e.shift_id=r.shift_id AND e.original_work_id=r.original_work_id
 AND e.source_ref=r.source_ref AND e.state='SHADOW_PENDING' AND e.governed_wake_worker_run_id=p_worker_run_id
 AND e.signal_next_action='REGISTER_EXACT_FENCED_PROVIDER_SUCCESSOR'
 AND e.source_receipt_sha256=p_grant_sha256 AND e.continuity_head_sha256=gb->>'continuity_head_sha256'
 AND e.continuity_revision::text=gb->>'continuity_revision' FOR UPDATE;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
 WHERE w.worker_run_id=p_worker_run_id AND w.owner_id=r.owner_id AND w.shift_id=r.shift_id
 AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND w.release_claim_id=ev.release_continuation_claim_id
 AND run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>=l.claimed_at
 AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>stamp
 AND a.owner_id=r.owner_id AND a.shift_id=r.shift_id AND a.state='CLAIMED_ONCE'
 AND a.capability_key='REGISTER_EXACT_FENCED_PROVIDER_SUCCESSOR'
 AND a.release_sha=w.running_release_sha AND a.release_ref=w.running_release_ref
 AND a.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
 AND a.runtime_scope->>'original_work_id'=r.original_work_id AND a.runtime_scope->>'source_ref'=r.source_ref
 AND a.runtime_scope->>'provider_role'='register' AND a.runtime_scope->>'recovery_grant_sha256'=p_grant_sha256
 AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$')
 THEN RAISE EXCEPTION 'PROVIDER_SUCCESSOR_EXACT_REGISTER_ROLE_REQUIRED';END IF;
 SELECT p.* INTO b FROM reality_internal.owner_business_original_effect_approvals_v1 p
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=p.shift_id AND s.owner_id=p.owner_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE p.owner_id=r.owner_id AND p.shift_id=r.shift_id AND p.original_work_id=r.original_work_id AND p.source_ref=r.source_ref
 AND p.packet_id::text=gb->>'packet_id' AND p.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND p.provider_attempt_scope=r.provider_review_scope->'provider_scope' AND p.approval_receipt_sha256=gb->>'initial_approval_receipt_sha256'
 AND p.payload_sha256=gb->>'payload_sha256' AND p.target_ref=gb->>'target_ref' AND p.source_epoch_fingerprint=gb->>'source_epoch_fingerprint'
 AND p.payload_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p.effect_payload,'UTF8')),'hex')
 AND p.effect_type='INTERNAL_DRAFT' AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
 AND s.planned_start_at<=stamp AND s.planned_end_at>stamp AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) x WHERE x->>'source_ref'=r.source_ref)
 AND EXISTS(SELECT 1 FROM reality_internal.owner_connector_setup_requests_v1 c WHERE c.owner_id=p.owner_id
 AND c.provider_id=p.provider_attempt_scope->>'provider_id' AND c.credential_saved AND c.oauth_consent_granted AND c.provider_access_verified)
 AND EXISTS(SELECT 1 FROM reality_internal.business_original_executor_contracts_v1 c
 WHERE c.provider_id=p.provider_attempt_scope->>'provider_id' AND c.job_class=p.job_class
 AND c.registered_execution_adapter=p.registered_execution_adapter AND c.enabled AND c.supported_effect_types ? p.effect_type
 AND c.provider_review_key_sha256=gb->>'provider_key_sha256' AND c.evidence_checked_at>=stamp-interval '30 days') FOR UPDATE OF p,s,w;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_SUCCESSOR_ORIGINAL_AUTHORITY_CHANGED';END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(r.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM r.owner_id::text OR g->>'shift_id' IS DISTINCT FROM r.shift_id::text
 OR g->>'continuity_head_sha256' IS DISTINCT FROM gb->>'continuity_head_sha256' OR g->>'revision' IS DISTINCT FROM gb->>'continuity_revision'
 OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') o
 WHERE o->>'original_work_id'=r.original_work_id AND o->>'source_ref'=r.source_ref AND o->>'continuity_identity_verified'='true'
 AND o->>'source_proof_verified'='true' AND o->>'qualifier_digest_verified'='true' AND o->>'independent_original_outcome_verified'='false')<>1
 THEN RAISE EXCEPTION 'PROVIDER_SUCCESSOR_CURRENT_CONTINUITY_REQUIRED';END IF;
 body:=pg_catalog.jsonb_build_object('schema','reality-provider-successor-reservation-v1','grant_sha256',p_grant_sha256,
 'owner_id',r.owner_id,'shift_id',r.shift_id,'original_work_id',r.original_work_id,'source_ref',r.source_ref,
 'prior_attempt_nonce',gb->>'prior_attempt_nonce','successor_nonce',pg_catalog.gen_random_uuid(),'provider_scope',b.provider_attempt_scope,
 'registration_worker_run_id',p_worker_run_id,'registration_event_id',p_event_id,'provider_decision_evidence_sha256',r.provider_decision_evidence_sha256,
 'initial_approval_preserved',true,'registration_only',true,'execution_authorized',false,'original_job_completed',false,'production_changed',false,'reserved_at',stamp);
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body::text,'UTF8')),'hex');
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET provider_successor_reservation=body,
 provider_successor_reservation_sha256=digest WHERE incident_id=r.incident_id AND provider_successor_reservation IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_SUCCESSOR_RESERVATION_CAS_LOST';END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_PROVIDER_SUCCESSOR_REGISTRATION_RESERVED_ONCE',
 'reservation',body,'reservation_sha256',digest,'registration_permitted',true,'execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_claim_fenced_provider_successor_v1(uuid,text,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_fenced_provider_successor_v1(uuid,text,uuid,uuid) TO service_role;

-- An independently signed COMMITTED effect is only sufficient for original
-- acceptance when the preexisting verified goal explicitly froze that exact
-- logical effect and payload as the complete outcome. No invented CI IDs.
CREATE OR REPLACE FUNCTION public.reality_settle_claimed_provider_original_v1(
 p_incident_id uuid,p_claim_id uuid,p_worker_run_id uuid,p_event_id uuid,p_preparation_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE r reality_internal.shift_continuity_independent_reviews_v1%rowtype;
 b record; sh record; c record; goal record; tail record; p jsonb; g jsonb; ob jsonb; sc jsonb; ct jsonb;
 prep jsonb; proof jsonb; body jsonb; digest text; payload jsonb; refs jsonb; provenance jsonb; basis jsonb;
 root uuid; event uuid; receipt uuid; lineage text; content_hash text; iso text; stamp timestamptz;
 checkpoint jsonb; checkpoint_hash text; n bigint; rebound bigint; observed bigint; after_p jsonb;
BEGIN
 IF current_user<>'service_role' OR coalesce(p_preparation_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_EXACT_SERVICE_CLAIM_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE incident_id=p_incident_id AND claim_id=p_claim_id AND worker_run_id=p_worker_run_id AND review_event_id=p_event_id FOR UPDATE;
 IF NOT FOUND OR r.provider_transition_preparation_sha256 IS DISTINCT FROM p_preparation_sha256
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_EXACT_PREPARATION_REQUIRED';END IF;
 IF r.provider_original_settlement IS NOT NULL THEN RETURN pg_catalog.jsonb_build_object(
 'status','PROVIDER_ORIGINAL_ALREADY_RECORDED_READBACK_REQUIRED','settlement_sha256',r.provider_original_settlement_sha256,
 'execution_authorized',false,'original_job_completed',false);END IF;
 prep:=r.provider_transition_preparation;proof:=r.provider_decision_evidence;sc:=prep->'provider_scope';
 p:=public.reality_read_claimed_provider_decision_evidence_v1(p_incident_id,p_claim_id,p_worker_run_id,p_event_id);
 stamp:=pg_catalog.clock_timestamp();
 IF p IS NULL OR prep->>'archived_post_state' IS DISTINCT FROM 'COMMITTED'
 OR prep->>'required_transition' IS DISTINCT FROM 'QUALIFY_PROVIDER_NEUTRAL_ORIGINAL_SETTLEMENT'
 OR prep->>'decision_evidence_sha256' IS DISTINCT FROM r.provider_decision_evidence_sha256
 OR sc IS DISTINCT FROM p->'provider_scope' OR r.provider_recovery_grant IS NOT NULL OR r.provider_successor_reservation IS NOT NULL
 OR r.provider_decision_recorded_at IS NULL OR r.provider_decision_recorded_at<stamp-interval '30 seconds'
 OR pg_catalog.jsonb_array_length(proof->'signed_provider_observations') IS DISTINCT FROM 2
 OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(proof->'signed_provider_observations') x
 WHERE x#>>'{envelope,receipt,state}' IS DISTINCT FROM 'COMMITTED' OR x#>>'{envelope,receipt,effect_count}' IS DISTINCT FROM '1'
 OR x#>>'{envelope,receipt,committed_attempt_nonce}' IS DISTINCT FROM sc->>'attempt_nonce'
 OR coalesce((x#>>'{envelope,receipt,observed_at}')::timestamptz BETWEEN stamp-interval '30 seconds' AND stamp+interval '5 seconds',false)=false)
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_FRESH_INDEPENDENT_COMMIT_REQUIRED';END IF;
 SELECT s.shift_id,s.owner_id,s.plan_fingerprint INTO sh FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE s.shift_id=r.shift_id AND s.owner_id=r.owner_id AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
 AND s.planned_end_at>stamp AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) x WHERE x->>'source_ref'=r.source_ref) FOR UPDATE OF s,w;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_CURRENT_SHIFT_REQUIRED';END IF;
 SELECT a.* INTO STRICT b FROM reality_internal.owner_business_original_effect_approvals_v1 a
 WHERE a.owner_id=r.owner_id AND a.shift_id=r.shift_id AND a.original_work_id=r.original_work_id AND a.source_ref=r.source_ref
 AND a.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY' AND a.provider_attempt_scope=sc AND a.effect_type='INTERNAL_DRAFT'
 AND a.payload_sha256=sc->>'payload_sha256' AND a.payload_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a.effect_payload,'UTF8')),'hex') FOR UPDATE;
 SELECT x.* INTO c FROM reality_internal.governed_employee_original_claims_v1 x
 WHERE x.owner_id=r.owner_id AND x.shift_id=r.shift_id AND x.original_work_id=r.original_work_id AND x.source_ref=r.source_ref
 AND x.independent_receipt_event_id IS NULL AND x.phase IN ('PROVIDER_OUTCOME_RECONCILIATION_REQUIRED','AWAITING_INDEPENDENT_FINAL_SETTLEMENT') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_EXISTING_ORIGINAL_CLAIM_REQUIRED';END IF;
 SELECT u.* INTO goal FROM public.universe_events u WHERE u.event_id=c.source_event_id AND u.event_kind='WORK'
 AND u.epistemic_status='VERIFIED' AND u.payload->>'principal_id'=r.owner_id::text AND u.payload->>'original_work_id'=r.original_work_id
 AND (u.payload->>'source_ref'=r.source_ref OR u.provenance->>'source_ref'=r.source_ref) AND u.assertion_time<=b.approved_at
 AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex');
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_FROZEN_OWNER_GOAL_REQUIRED';END IF;
 ct:=goal.payload->'provider_acceptance_contract';
 IF ct IS DISTINCT FROM pg_catalog.jsonb_build_object('schema','reality-provider-original-acceptance-v1',
 'acceptance_kind','EXACT_REGISTERED_DRAFT_COMMIT','effect_type',b.effect_type,'target_ref',b.target_ref,
 'provider_id',sc->>'provider_id','effect_id',sc->>'effect_id','payload_sha256',b.payload_sha256,'required_state','COMMITTED','required_effect_count',1)
 OR goal.payload->>'acceptance_contract_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
 pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(ct),'UTF8')),'hex')
 THEN RETURN pg_catalog.jsonb_build_object('status','PROVIDER_ORIGINAL_FROZEN_ACCEPTANCE_NOT_ESTABLISHED','execution_authorized',false,'original_job_completed',false);END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(r.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED' OR g->>'owner_id' IS DISTINCT FROM r.owner_id::text
 OR g->>'shift_id' IS DISTINCT FROM r.shift_id::text OR g->>'continuity_head_sha256' IS DISTINCT FROM prep->>'continuity_head_sha256'
 OR g->>'revision' IS DISTINCT FROM prep->>'continuity_revision' OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_CURRENT_CONTINUITY_REQUIRED';END IF;
 SELECT x INTO STRICT ob FROM pg_catalog.jsonb_array_elements(g->'obligations') x WHERE x->>'original_work_id'=r.original_work_id
 AND x->>'source_ref'=r.source_ref AND x->>'continuity_identity_verified'='true' AND x->>'source_proof_verified'='true'
 AND x->>'qualifier_digest_verified'='true' AND x->>'qualifier_receipt_sha256'~'^sha256:[a-f0-9]{64}$' AND x->>'independent_original_outcome_verified'='false';
 root:=(g->>'continuity_root_id')::uuid;
 SELECT u.* INTO tail FROM public.universe_events u WHERE u.continuity_root_id=root AND u.payload->>'owner_id'=r.owner_id::text
 AND u.payload->>'shift_id'=r.shift_id::text ORDER BY u.assertion_time DESC,u.event_id DESC LIMIT 1 FOR UPDATE;
 IF NOT FOUND OR 'sha256:'||tail.lineage_hash IS DISTINCT FROM g->>'continuity_head_sha256' OR tail.worldline_id IS NULL
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_CANONICAL_TAIL_DRIFT';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=r.shift_id AND e.state='SHADOW_PENDING' FOR UPDATE;
 IF (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=r.shift_id AND e.state='SHADOW_PENDING')<>1
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.event_id=p_event_id AND e.state='SHADOW_PENDING' AND e.governed_wake_worker_run_id=p_worker_run_id)
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_PENDING_EVENT_CONFLICT';END IF;
 SELECT count(*) INTO n FROM reality_internal.final_loop_resume_conditions_v1 WHERE shift_id=r.shift_id;
 IF n<1 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 x WHERE x.shift_id=r.shift_id
 AND (x.owner_id<>r.owner_id OR x.continuity_head_sha256<>g->>'continuity_head_sha256' OR x.continuity_revision::text<>g->>'revision'))
 THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_SUBSCRIPTION_DRIFT';END IF;
 event:=pg_catalog.gen_random_uuid();receipt:=pg_catalog.gen_random_uuid();stamp:=pg_catalog.clock_timestamp();
 iso:=pg_catalog.to_char(stamp AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
 body:=pg_catalog.jsonb_build_object('schema','reality-provider-neutral-original-settlement-v1','receipt_id',receipt,
 'owner_id',r.owner_id,'shift_id',r.shift_id,'original_work_id',r.original_work_id,'source_ref',r.source_ref,'preparation_sha256',p_preparation_sha256,
 'decision_evidence_sha256',r.provider_decision_evidence_sha256,'provider_scope',sc,'provider_key_sha256',r.provider_review_scope->>'provider_key_sha256',
 'acceptance_contract_sha256',goal.payload->>'acceptance_contract_sha256','goal_event_id',goal.event_id,'source_proof_sha256',c.source_proof_sha256,
 'qualifier_receipt_sha256',ob->>'qualifier_receipt_sha256','independent_verifier_worker_run_id',p_worker_run_id,'publisher_worker_run_id',b.reserved_worker_run_id,
 'review_event_id',p_event_id,'universe_event_id',event,'continuity_root_id',root,'prior_head_sha256',g->>'continuity_head_sha256',
 'prior_revision',(g->>'revision')::bigint,'verified_effect_count',1,'acceptance_kind','EXACT_REGISTERED_DRAFT_COMMIT',
 'execution_authorized',false,'production_changed',false,'recorded_at',stamp);
 -- Report the frozen expectation only if it predated these observations.
 -- Legacy reservations can settle, but cannot gain retroactive expectations.
 IF b.provider_reservation_binding->'ppf_effect_expectation'=pg_catalog.jsonb_build_object(
    'schema','reality-frozen-provider-effect-expectation-v1',
    'expected_state','COMMITTED','expected_effect_count',1,
    'condition','EXACT_RESERVED_EFFECT_ON_APPROVED_PAYLOAD',
    'not_a_model_forecast',true)
 AND b.reserved_at IS NOT NULL
 AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(proof->'signed_provider_observations') x
  WHERE NOT coalesce((x#>>'{envelope,receipt,observed_at}')::timestamptz>b.reserved_at,false))
 THEN
  body:=body||pg_catalog.jsonb_build_object('ppf_effect_comparison',pg_catalog.jsonb_build_object(
   'status','FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION',
   'expectation_ref',sc->>'reservation_receipt_sha256','decision_evidence_ref',r.provider_decision_evidence_sha256,
   'expected_state','COMMITTED','observed_state','COMMITTED','expected_effect_count',1,'observed_effect_count',1,
   'not_a_model_forecast',true,'causal_influence_verified',false,'execution_authorized',false));
 END IF;
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body::text,'UTF8')),'hex');
 payload:=pg_catalog.jsonb_build_object('schema','reality-provider-neutral-original-outcome-v1','owner_id',r.owner_id,'shift_id',r.shift_id,
 'original_work_id',r.original_work_id,'source_ref',r.source_ref,'settlement_receipt_id',receipt,'settlement_sha256',digest,
 'acceptance_contract_sha256',goal.payload->>'acceptance_contract_sha256','provider_effect_verified',true,
 'independent_original_acceptance_verified',true,'original_job_completed',true,'execution_authorized',false,'production_changed',false,
 'verified_experience',pg_catalog.jsonb_build_object('schema','reality-final-loop-verified-experience-v1','owner_id',r.owner_id,
 'shift_id',r.shift_id,'original_work_id',r.original_work_id,'source_ref',r.source_ref,'source_outcome_event_id',event,
 'parent_settlement_receipt_id',receipt,'independent_verifier_worker_run_id',p_worker_run_id,'observation','ORIGINAL_INDEPENDENTLY_SETTLED',
 'verification_status','VERIFIED','result','SUCCESS','expected',true,'policy_mutation_authorized',false,
 'capability_improvement_measured',false,'execution_authorized',false,'production_changed',false));
 payload:=payload||pg_catalog.jsonb_build_object('learning_chain',
  reality_internal.build_verified_settlement_learning_v1(payload->'verified_experience',event,root,tail.worldline_id,tail.lineage_hash));
 refs:=pg_catalog.jsonb_build_array(digest,r.provider_decision_evidence_sha256,goal.payload->>'acceptance_contract_sha256',c.source_proof_sha256);
 provenance:=pg_catalog.jsonb_build_object('source','SIGNED_INDEPENDENT_PROVIDER_ORIGINAL_ACCEPTANCE','principal_id',r.owner_id,
 'independent_verifier_worker_run_id',p_worker_run_id,'continuity_spine',pg_catalog.jsonb_build_object('version','reality-continuity-spine-v2.1',
 'source_event_id',tail.event_id::text,'prior_lineage_hash',tail.lineage_hash,'transformation_receipt_id',receipt::text));
 content_hash:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(payload),'UTF8')),'hex');
 basis:=pg_catalog.jsonb_build_object('spine_version','reality-continuity-spine-v2.1','continuity_root_id',root::text,'worldline_id',tail.worldline_id::text,
 'parent_event_id',tail.event_id,'prior_lineage_hash',tail.lineage_hash,'stage','OUTCOME','entity_id',event::text,'evidence_refs',refs,
 'transformation_receipt_id',receipt::text,'effective_time',iso,'assertion_time',iso,'epistemic_status','VERIFIED','payload',payload,'provenance',provenance);
 lineage:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(basis),'UTF8')),'hex');
 checkpoint:=pg_catalog.jsonb_build_object('shift_id',r.shift_id,'owner_id',r.owner_id,'original_work_id',r.original_work_id,'source_ref',r.source_ref,
 'plan_fingerprint',sh.plan_fingerprint,'frozen_shift_scope_sha256',g->>'frozen_shift_scope_sha256','continuity_root_id',root,
 'continuity_head_sha256',g->>'continuity_head_sha256','expected_revision',(g->>'revision')::bigint,'worker_run_id',p_worker_run_id,
 'decision','REFRESH','reason_code','VERIFIED_TERMINAL_RETURN_RECONCILED');
 checkpoint_hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(checkpoint::text,'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_transition_receipts_v1(shift_id,owner_id,original_work_id,source_ref,plan_fingerprint,
 frozen_shift_scope_sha256,continuity_root_id,continuity_head_sha256,expected_revision,worker_run_id,decision,reason_code,receipt_sha256)
 VALUES(r.shift_id,r.owner_id,r.original_work_id,r.source_ref,sh.plan_fingerprint,g->>'frozen_shift_scope_sha256',root,
 g->>'continuity_head_sha256',(g->>'revision')::bigint,p_worker_run_id,'REFRESH','VERIFIED_TERMINAL_RETURN_RECONCILED',checkpoint_hash);
 INSERT INTO public.universe_events(event_id,event_kind,entity_type,entity_id,continuity_root_id,worldline_id,parent_event_id,effective_time,
 assertion_time,epistemic_status,payload,evidence_refs,provenance,content_hash,lineage_hash)
 VALUES(event,'OUTCOME','reality_provider_neutral_original_outcome_v1',event,root,tail.worldline_id,tail.event_id,stamp,stamp,
 'VERIFIED',payload,refs,provenance,content_hash,lineage);
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET provider_original_settlement=body,provider_original_settlement_sha256=digest
 WHERE incident_id=r.incident_id AND provider_original_settlement IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_RECEIPT_CAS_LOST';END IF;
 UPDATE reality_internal.governed_employee_original_claims_v1 SET phase='RECEIPT_INDEPENDENTLY_RECONCILED',independent_receipt_event_id=event,updated_at=stamp
 WHERE shift_id=r.shift_id AND owner_id=r.owner_id AND original_work_id=r.original_work_id AND independent_receipt_event_id IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_ORIGINAL_CAS_LOST';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=stamp WHERE event_id=p_event_id
 AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_worker_run_id;
 GET DIAGNOSTICS observed=ROW_COUNT;
 UPDATE reality_internal.final_loop_resume_conditions_v1 SET continuity_head_sha256='sha256:'||lineage,
 continuity_revision=(g->>'revision')::bigint+1,state='SUSPENDED',updated_at=stamp
 WHERE shift_id=r.shift_id AND owner_id=r.owner_id AND continuity_head_sha256=g->>'continuity_head_sha256' AND continuity_revision::text=g->>'revision';
 GET DIAGNOSTICS rebound=ROW_COUNT;
 after_p:=public.reality_read_current_final_loop_proof_envelope_v1(r.shift_id);
 IF observed<>1 OR rebound<>n OR after_p->>'continuity_head_sha256' IS DISTINCT FROM 'sha256:'||lineage
 OR after_p->>'revision' IS DISTINCT FROM ((g->>'revision')::bigint+1)::text THEN RAISE EXCEPTION 'PROVIDER_SETTLEMENT_ATOMIC_RETURN_CAS_FAILED';END IF;
 RETURN pg_catalog.jsonb_build_object('status','PROVIDER_ORIGINAL_SETTLEMENT_COMMITTED_AWAITING_INDEPENDENT_READBACK',
 'receipt_id',receipt,'settlement_sha256',digest,'universe_event_id',event,'continuity_head_sha256','sha256:'||lineage,
 'revision',(g->>'revision')::bigint+1,'execution_authorized',false,'original_job_completed',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_settle_claimed_provider_original_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_settle_claimed_provider_original_v1(uuid,uuid,uuid,uuid,text) TO service_role;
COMMIT;
