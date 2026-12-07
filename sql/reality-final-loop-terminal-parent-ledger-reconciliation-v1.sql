-- Reconcile the existing ledger using the independently verified OUTCOME.
-- No new work, provider action, worker, authority or historical run rewrite.
ALTER TABLE reality_internal.final_loop_transition_receipts_v1
 DROP CONSTRAINT final_loop_transition_receipts_v1_reason_code_check,
 ADD CONSTRAINT final_loop_transition_receipts_v1_reason_code_check
 CHECK (reason_code IN ('CANONICAL_ACCEPTANCE_PENDING','EPISTEMIC_PROOF_STALE',
 'AUTHORITY_NOT_VERIFIED','CAPACITY_NOT_VERIFIED','PROVIDER_EFFECT_UNCERTAIN',
 'BLOCKER_ATTESTATION_PENDING','CONTINUITY_REOBSERVATION_REQUIRED',
 'VERIFIED_TERMINAL_RETURN_RECONCILED'));

CREATE OR REPLACE FUNCTION reality_internal.reconcile_final_loop_terminal_parent_ledger_v1(
 p_shift_id uuid,p_worker_run_id uuid,p_historical boolean)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE s record; ev record; r record; a record; d record; u record;
 g jsonb; after_g jsonb; body jsonb; digest text; receipt uuid;
 expected_subs bigint; rebound bigint; observed bigint; stamp timestamptz;
 prior_head text; current_head text;
BEGIN
 IF p_shift_id IS NULL OR p_worker_run_id IS NULL OR p_historical IS NULL
 OR (p_historical AND current_user<>'postgres')
 OR (NOT p_historical AND current_user<>'service_role') THEN
  RAISE EXCEPTION 'TERMINAL_PARENT_LEDGER_EXACT_ROLE_REQUIRED';END IF;
 SELECT sh.shift_id,sh.owner_id,sh.plan_fingerprint INTO s
 FROM reality_internal.governed_employee_shifts_v1 sh
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.shift_id=sh.shift_id AND w.owner_id=sh.owner_id AND w.plan_fingerprint=sh.plan_fingerprint
 WHERE sh.shift_id=p_shift_id AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL
 AND sh.planned_end_at>pg_catalog.clock_timestamp() AND w.state='ACTIVE'
 AND w.authorized_at IS NOT NULL FOR UPDATE OF sh;
 IF NOT FOUND THEN RAISE EXCEPTION 'TERMINAL_PARENT_LEDGER_SHIFT_NOT_CURRENT';END IF;
 SELECT * INTO r FROM reality_internal.signed_worker_actual_runs_v1
 WHERE run_id=p_worker_run_id AND started_at IS NOT NULL
 AND ((p_historical AND status='FAILED' AND finished_at IS NOT NULL
 AND worker_stage='EXACT_CLAIMED_REVIEW_CONTINUITY_RETURN_FENCE')
 OR (NOT p_historical AND status='STARTED' AND finished_at IS NULL
 AND started_at>=pg_catalog.clock_timestamp()-interval '10 minutes'));
 IF NOT FOUND THEN RAISE EXCEPTION 'TERMINAL_PARENT_LEDGER_SIGNED_RUN_REQUIRED';END IF;
 SELECT e.* INTO STRICT ev FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.shift_id=s.shift_id AND e.owner_id=s.owner_id
 AND e.governed_wake_worker_run_id=p_worker_run_id AND e.parent_continuation_stage='RETURN'
 AND e.signal_kind='QUALIFIER_PROOF_CHANGED' AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND e.governed_wake_nonce IS NOT NULL AND e.governed_wake_request_id IS NOT NULL
 AND e.governed_wake_queued_at<=r.started_at AND e.release_continuation_claim_id IS NOT NULL FOR UPDATE;
 SELECT x.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 x
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.release_claim_id=x.claim_id
 WHERE x.claim_id=ev.release_continuation_claim_id AND x.shift_id=s.shift_id
 AND x.owner_id=s.owner_id AND x.state='CLAIMED_ONCE'
 AND x.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND w.worker_run_id=p_worker_run_id AND w.owner_id=s.owner_id AND w.shift_id=s.shift_id
 AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND w.running_release_sha=x.release_sha
 AND w.running_release_ref=x.release_ref
 AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 AND x.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 AND x.provider_alias_observed_at>=x.claimed_at AND x.provider_alias_observed_at<=r.started_at
 AND x.provider_alias_observed_deployment_id=x.runtime_scope->>'target_deployment_id'
 AND x.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
 AND x.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND x.runtime_scope->>'independent_gateway_ci_verified'='true'
 AND x.runtime_scope->>'independent_qualification_branch_verified'='true'
 AND x.runtime_scope->>'production_changed'='false'
 AND x.runtime_scope->>'child_execution_enabled'='false'
 AND x.runtime_scope->>'parent_delivery_enabled'='false'
 AND x.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
 AND x.runtime_scope->>'original_work_id'=ev.original_work_id
 AND x.runtime_scope->>'source_ref'=ev.source_ref
 AND x.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
 AND x.runtime_scope->>'continuity_revision'=ev.continuity_revision::text
 AND x.runtime_scope->>'qualifier_receipt_sha256'=ev.source_receipt_sha256;
 IF ev.event_causality_sha256 IS DISTINCT FROM
 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||
 ev.continuity_revision::text||'|'||ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
 THEN RAISE EXCEPTION 'TERMINAL_PARENT_LEDGER_EVENT_DIGEST_MISMATCH';END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(s.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM s.owner_id::text OR g->>'shift_id' IS DISTINCT FROM s.shift_id::text
 OR g->>'continuity_root_id' IS DISTINCT FROM a.runtime_scope->>'continuity_root_id'
 OR g->>'worldline_parent_links_verified' IS DISTINCT FROM 'true'
 OR g->>'unverified_handoffs' IS DISTINCT FROM '0'
 OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 OR g->>'production_changed' IS DISTINCT FROM 'false'
 OR coalesce(g->>'frozen_shift_scope_sha256','') !~ '^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'TERMINAL_PARENT_LEDGER_SHARED_GUARD_UNVERIFIED';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(g->'obligations') ob
 WHERE ob->>'original_work_id'=ev.original_work_id AND ob->>'source_ref'=ev.source_ref
 AND ob->>'status'='INDEPENDENTLY_SETTLED_WITH_UNIVERSE'
 AND ob->>'source_proof_verified'='true' AND ob->>'continuity_identity_verified'='true'
 AND ob->>'independent_original_outcome_verified'='true' AND ob->>'universe_return_verified'='true')
 THEN RAISE EXCEPTION 'TERMINAL_PARENT_LEDGER_INDEPENDENT_OUTCOME_REQUIRED';END IF;
 SELECT delivery.* INTO STRICT d FROM reality_internal.final_loop_parent_deliveries_v1 delivery
 WHERE delivery.shift_id=s.shift_id AND delivery.owner_id=s.owner_id
 AND delivery.parent_original_work_id=ev.original_work_id AND delivery.source_ref=ev.source_ref
 AND delivery.status='SETTLED' AND delivery.settled_at IS NOT NULL
 AND delivery.original_settlement_receipt_id IS NOT NULL AND delivery.owner_approved_at IS NOT NULL
 AND delivery.independent_provider_body_sha256=delivery.delivery_body_sha256
 AND delivery.independent_verifier_worker_run_id<>delivery.publisher_worker_run_id
 AND ev.previous_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 delivery.original_settlement_receipt_id::text||'|'||delivery.cross_scope_receipt_sha256,'UTF8')),'hex');
 SELECT e.* INTO STRICT u FROM public.universe_events e
 JOIN public.universe_events prior ON prior.event_id=e.parent_event_id
 AND prior.continuity_root_id=e.continuity_root_id AND prior.worldline_id=e.worldline_id
 WHERE e.continuity_root_id::text=g->>'continuity_root_id'
 AND e.event_kind='OUTCOME' AND e.entity_type='reality_final_loop_verified_cross_worldline_return_v1'
 AND e.epistemic_status='VERIFIED' AND e.payload->>'delivery_id'=d.delivery_id::text
 AND e.payload->>'owner_id'=s.owner_id::text AND e.payload->>'shift_id'=s.shift_id::text
 AND e.payload->>'original_work_id'=ev.original_work_id AND e.payload->>'source_ref'=ev.source_ref
 AND e.payload->>'source_universe_outcome_event_id'=d.universe_outcome_event_id::text
 AND e.payload->>'independent_parent_settlement_receipt_id'=d.original_settlement_receipt_id::text
 AND e.payload->>'independent_verifier_worker_run_id'=d.independent_verifier_worker_run_id::text
 AND e.payload->>'independent_outcome_verified'='true' AND e.payload->>'original_job_completed'='true'
 AND e.payload->>'effect_executed_by_this_return'='false' AND e.payload->>'new_authority_granted'='false'
 AND e.payload->>'production_changed'='false'
 AND 'sha256:'||prior.lineage_hash=ev.continuity_head_sha256
 AND e.provenance->>'source'='INDEPENDENT_PARENT_TO_CANONICAL_CONTINUITY_RECONCILIATION'
 AND e.provenance->'continuity_spine'->>'prior_lineage_hash'=prior.lineage_hash
 AND e.provenance->'continuity_spine'->>'source_event_id'=prior.event_id::text
 AND e.provenance->'continuity_spine'->>'transformation_receipt_id'=d.original_settlement_receipt_id::text
 AND e.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 public.reality_continuity_canonical_json_v1(e.payload),'UTF8')),'hex')
 AND e.assertion_time>=r.started_at AND e.assertion_time<=coalesce(r.finished_at,pg_catalog.clock_timestamp());
 prior_head:=ev.continuity_head_sha256;current_head:='sha256:'||u.lineage_hash;
 body:=pg_catalog.jsonb_build_object('shift_id',s.shift_id,'owner_id',s.owner_id,
 'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'plan_fingerprint',s.plan_fingerprint,
 'frozen_shift_scope_sha256',g->>'frozen_shift_scope_sha256','continuity_root_id',u.continuity_root_id,
 'continuity_head_sha256',prior_head,'expected_revision',ev.continuity_revision,
 'worker_run_id',p_worker_run_id,'decision','REFRESH','reason_code','VERIFIED_TERMINAL_RETURN_RECONCILED');
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body::text,'UTF8')),'hex');
 IF ev.state='SHADOW_OBSERVED' AND EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 t
 WHERE t.shift_id=s.shift_id AND t.original_work_id=ev.original_work_id AND t.receipt_sha256=digest)
 THEN RETURN pg_catalog.jsonb_build_object('status','TERMINAL_PARENT_LEDGER_ALREADY_RECONCILED_NO_REPLAY',
 'transition_committed',false,'new_effect_executed',false,'new_authority_granted',false);END IF;
 IF ev.state IS DISTINCT FROM 'SHADOW_PENDING' OR ev.observed_at IS NOT NULL
 OR g->>'continuity_head_sha256' IS DISTINCT FROM current_head
 OR g->>'revision' IS DISTINCT FROM ev.continuity_revision::text
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 other
 WHERE other.shift_id=s.shift_id AND other.state='SHADOW_PENDING' AND other.event_id<>ev.event_id)
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 sub
 WHERE sub.shift_id=s.shift_id AND (sub.owner_id<>s.owner_id
 OR sub.continuity_revision<>ev.continuity_revision OR sub.continuity_head_sha256<>prior_head
 OR sub.state<>'SUSPENDED'))
 THEN RAISE EXCEPTION 'TERMINAL_PARENT_LEDGER_CAUSAL_SCOPE_CHANGED_NO_REPLAY';END IF;
 SELECT count(*) INTO expected_subs FROM reality_internal.final_loop_resume_conditions_v1 WHERE shift_id=s.shift_id;
 IF expected_subs<1 THEN RAISE EXCEPTION 'TERMINAL_PARENT_LEDGER_SUBSCRIPTION_REQUIRED';END IF;
 stamp:=pg_catalog.clock_timestamp();
 INSERT INTO reality_internal.final_loop_transition_receipts_v1
 (shift_id,owner_id,original_work_id,source_ref,plan_fingerprint,frozen_shift_scope_sha256,
 continuity_root_id,continuity_head_sha256,expected_revision,worker_run_id,decision,reason_code,receipt_sha256)
 VALUES(s.shift_id,s.owner_id,ev.original_work_id,ev.source_ref,s.plan_fingerprint,
 g->>'frozen_shift_scope_sha256',u.continuity_root_id,prior_head,ev.continuity_revision,p_worker_run_id,
 'REFRESH','VERIFIED_TERMINAL_RETURN_RECONCILED',digest) RETURNING receipt_id INTO receipt;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=stamp
 WHERE event_id=ev.event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_worker_run_id;
 GET DIAGNOSTICS observed=ROW_COUNT;
 UPDATE reality_internal.final_loop_resume_conditions_v1 SET
 continuity_head_sha256=current_head,continuity_revision=ev.continuity_revision+1,updated_at=stamp
 WHERE shift_id=s.shift_id AND owner_id=s.owner_id AND state='SUSPENDED'
 AND continuity_head_sha256=prior_head AND continuity_revision=ev.continuity_revision;
 GET DIAGNOSTICS rebound=ROW_COUNT;
 after_g:=public.reality_read_final_loop_shared_continuity_guard_v1(s.shift_id);
 IF observed<>1 OR rebound<>expected_subs
 OR after_g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR after_g->>'revision' IS DISTINCT FROM (ev.continuity_revision+1)::text
 OR after_g->>'continuity_head_sha256' IS DISTINCT FROM current_head
 OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(after_g->'obligations') x
 WHERE x->>'original_work_id'=ev.original_work_id AND x->>'source_ref'=ev.source_ref
 AND x->>'independent_original_outcome_verified'='true' AND x->>'universe_return_verified'='true')
 THEN RAISE EXCEPTION 'TERMINAL_PARENT_LEDGER_ATOMIC_READBACK_FAILED';END IF;
 RETURN pg_catalog.jsonb_build_object('status','TERMINAL_PARENT_LEDGER_RECONCILED',
 'transition_committed',true,'receipt_id',receipt,'receipt_sha256',digest,'return_event_id',u.event_id,
 'observed_resume_event_id',ev.event_id,'revision',ev.continuity_revision+1,'rebound_subscriptions',rebound,
 'source_worker_status',r.status,'historical_worker_status_preserved',true,
 'new_effect_executed',false,'new_authority_granted',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_final_loop_terminal_parent_ledger_v1(uuid,uuid,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.reconcile_final_loop_terminal_parent_ledger_v1(uuid,uuid,boolean) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_reconcile_verified_parent_universe_return_v1(p_shift_id uuid, p_worker_run_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 v_shift record; v_proof jsonb; d record; v_tail record;
 v_root uuid; v_head text; v_now timestamptz; v_iso text;
 v_event uuid; v_payload jsonb; v_refs jsonb;v_provenance jsonb;
 v_basis jsonb;v_content_hash text;v_lineage_hash text;v_terminal_ledger jsonb;
BEGIN
 IF current_user='postgres' THEN
  RETURN reality_internal.reconcile_final_loop_terminal_parent_ledger_v1(p_shift_id,p_worker_run_id,true);END IF;
 IF current_user<>'service_role' THEN
   RAISE EXCEPTION 'FINAL_LOOP_VERIFIED_PARENT_RETURN_SERVICE_ONLY';END IF;
 IF p_shift_id IS NULL OR p_worker_run_id IS NULL THEN
   RETURN pg_catalog.jsonb_build_object(
     'status','FINAL_LOOP_VERIFIED_PARENT_RETURN_EXACT_SIGNED_SCOPE_REQUIRED',
     'return_appended',false,'execution_authorized',false,
     'original_job_completed',false);END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
     WHERE r.run_id=p_worker_run_id AND r.status='STARTED'
       AND r.finished_at IS NULL
       AND r.started_at>=pg_catalog.clock_timestamp()-interval '10 minutes') THEN
   RETURN pg_catalog.jsonb_build_object(
     'status','FINAL_LOOP_VERIFIED_PARENT_RETURN_ACTIVE_SIGNED_RUN_REQUIRED',
     'return_appended',false,'execution_authorized',false,
     'original_job_completed',false);END IF;
 SELECT s.shift_id,s.owner_id,s.plan_fingerprint
 INTO v_shift
 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
   AND w.plan_fingerprint=s.plan_fingerprint
 WHERE s.shift_id=p_shift_id AND s.authorized_at IS NOT NULL
   AND s.closed_at IS NULL AND s.planned_start_at<=pg_catalog.clock_timestamp()
  AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND (s.planned_end_at='infinity'::timestamptz OR w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS')
   AND s.status IN('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
   AND w.state='ACTIVE' AND w.authorized_at IS NOT NULL
 FOR UPDATE OF s;
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_VERIFIED_PARENT_RETURN_EXISTING_SHIFT_REQUIRED',
   'return_appended',false,'execution_authorized',false,
   'original_job_completed',false);END IF;
 v_proof:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 IF v_proof->>'status'<>
     'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
   OR v_proof->>'owner_id'<>v_shift.owner_id::text
   OR v_proof->>'shift_id'<>p_shift_id::text
   OR v_proof->>'plan_fingerprint'<>v_shift.plan_fingerprint
   OR v_proof->>'execution_authorized'<>'false'
   OR v_proof->>'production_changed'<>'false'
   OR v_proof->>'continuity_head_sha256' !~ '^sha256:[a-f0-9]{64}$'
   OR pg_catalog.jsonb_typeof(v_proof->'jobs')<>'array' THEN
   RETURN pg_catalog.jsonb_build_object(
    'status','FINAL_LOOP_VERIFIED_PARENT_RETURN_CANONICAL_PROOF_UNVERIFIED',
    'return_appended',false,'execution_authorized',false,
    'original_job_completed',false);END IF;
 v_root:=(v_proof->>'continuity_root_id')::uuid;
 v_head:=v_proof->>'continuity_head_sha256';
 -- Do not allow an independent verified goal workline to override the
 -- canonical shift root. Every candidate must be a REAL previously
 -- settled, owner-approved parent with a different signed verifier.
 SELECT delivery.*
 INTO d FROM reality_internal.final_loop_parent_deliveries_v1 delivery
 JOIN public.universe_events outcome
 ON outcome.event_id=delivery.universe_outcome_event_id
  AND outcome.continuity_root_id=delivery.shift_id
  AND outcome.worldline_id=delivery.plan_id
  AND outcome.parent_event_id=delivery.universe_goal_event_id
  AND outcome.event_kind='OUTCOME'
  AND outcome.entity_type='reality_final_loop_verified_original_outcome_v1'
  AND outcome.epistemic_status='VERIFIED'
  AND outcome.payload->>'schema'=
    'reality-final-loop-verified-pr-review-outcome-v1'
  AND outcome.payload->>'owner_id'=delivery.owner_id::text
  AND outcome.payload->>'shift_id'=delivery.shift_id::text
  AND outcome.payload->>'original_work_id'=delivery.parent_original_work_id
  AND outcome.payload->>'source_ref'=delivery.source_ref
  AND outcome.payload->>'source_head_sha'=delivery.source_head_sha
  AND outcome.payload->>'source_manifest_sha256'=delivery.source_manifest_sha256
  AND outcome.payload->>'acceptance_contract_sha256'=delivery.acceptance_contract_sha256
  AND outcome.payload->>'independent_verifier_worker_run_id'=
    delivery.independent_verifier_worker_run_id::text
  AND outcome.payload->>'provider_comment_url'=delivery.provider_comment_url
  AND outcome.payload->>'independent_outcome_verified'='true'
  AND outcome.payload->>'original_job_completed'='true'
  AND outcome.payload->>'production_changed'='false'
  AND outcome.provenance->>'source'=
    'SIGNED_FINAL_LOOP_OWNER_APPROVAL_GITHUB_PROVIDER_READBACK'
  AND outcome.content_hash=pg_catalog.encode(pg_catalog.sha256(
    pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(
      outcome.payload),'UTF8')),'hex')
  AND outcome.lineage_hash~'^[a-f0-9]{64}$'
 JOIN public.universe_events goal
 ON goal.event_id=delivery.universe_goal_event_id
   AND goal.continuity_root_id=delivery.shift_id
   AND goal.worldline_id=delivery.plan_id
   AND goal.parent_event_id IS NULL AND goal.event_kind='WORK'
   AND goal.epistemic_status='VERIFIED'
   AND goal.payload->>'owner_id'=delivery.owner_id::text
   AND goal.payload->>'original_work_id'=delivery.parent_original_work_id
   AND goal.payload->>'acceptance_contract_sha256'=
     delivery.acceptance_contract_sha256
 JOIN reality_internal.signed_worker_actual_runs_v1 independent_run
 ON independent_run.run_id=delivery.independent_verifier_worker_run_id
   AND independent_run.started_at IS NOT NULL
   AND independent_run.status='COMPLETED'
 WHERE delivery.shift_id=p_shift_id
   AND delivery.owner_id=v_shift.owner_id
   AND EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 sh
    JOIN reality_internal.governed_employee_completion_warrants_v1 w
     ON w.shift_id=sh.shift_id AND w.owner_id=sh.owner_id AND w.plan_fingerprint=sh.plan_fingerprint
    WHERE sh.shift_id=delivery.shift_id AND sh.owner_id=delivery.owner_id AND w.state='ACTIVE'
     AND (sh.planned_end_at='infinity'::timestamptz OR (w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
      AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) x WHERE x->>'source_ref'=delivery.source_ref))))
   AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_worker_run_id
     AND e.parent_continuation_stage='RETURN' AND e.state='SHADOW_PENDING' AND e.owner_id=delivery.owner_id
     AND e.shift_id=delivery.shift_id AND e.original_work_id=delivery.parent_original_work_id AND e.source_ref=delivery.source_ref)
   AND delivery.status='SETTLED'
   AND delivery.settled_at IS NOT NULL
   AND delivery.original_settlement_receipt_id IS NOT NULL
   AND delivery.independent_verifier_worker_run_id IS NOT NULL
   AND delivery.independent_verifier_worker_run_id IS DISTINCT FROM
       delivery.publisher_worker_run_id
   AND delivery.owner_approved_at IS NOT NULL
   AND delivery.owner_publication_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND delivery.cross_scope_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND delivery.acceptance_contract_sha256~'^sha256:[a-f0-9]{64}$'
   AND delivery.source_manifest_sha256~'^sha256:[a-f0-9]{64}$'
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_proof->'jobs') j
       WHERE j.value->>'source_ref'=delivery.source_ref
         AND j.value->>'original_work_id'=delivery.parent_original_work_id
         AND j.value->>'independent_source_proof_verified'='true')
   AND NOT EXISTS(SELECT 1 FROM public.universe_events already
    WHERE already.continuity_root_id=v_root
      AND already.entity_type='reality_final_loop_verified_cross_worldline_return_v1'
      AND already.event_kind='OUTCOME'
      AND already.payload->>'delivery_id'=delivery.delivery_id::text)
 ORDER BY delivery.settled_at,delivery.delivery_id LIMIT 1;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_NO_NEW_INDEPENDENTLY_SETTLED_PARENT_TO_RETURN',
   'read_only',true,'return_appended',false,
   'execution_authorized',false,'original_job_completed',false);END IF;
 -- Serialize all cross-worldline returns on the existing canonical root.
 -- The Universe's unique successor index rejects concurrent forks.
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
   'reality:canonical-continuity-return:'||v_root::text,0));
 IF EXISTS(SELECT 1 FROM public.universe_events already
    WHERE already.continuity_root_id=v_root
      AND already.entity_type='reality_final_loop_verified_cross_worldline_return_v1'
      AND already.payload->>'delivery_id'=d.delivery_id::text) THEN
   RETURN pg_catalog.jsonb_build_object(
    'status','FINAL_LOOP_PARENT_ALREADY_RETURNED_NO_REPLAY',
    'read_only',true,'return_appended',false,
    'execution_authorized',false,'original_job_completed',false);END IF;
 SELECT event_id,worldline_id,lineage_hash INTO v_tail
 FROM public.universe_events e WHERE e.continuity_root_id=v_root
  AND e.payload->>'owner_id'=v_shift.owner_id::text
  AND e.payload->>'shift_id'=p_shift_id::text
 ORDER BY e.assertion_time DESC,e.event_id DESC LIMIT 1 FOR UPDATE;
 IF NOT FOUND OR 'sha256:'||v_tail.lineage_hash<>v_head OR
   v_tail.worldline_id IS NULL THEN RETURN pg_catalog.jsonb_build_object(
    'status','FINAL_LOOP_PARENT_RETURN_CANONICAL_HEAD_CHANGED_NO_REPLAY',
    'return_appended',false,'execution_authorized',false,
    'original_job_completed',false);END IF;
 v_now:=pg_catalog.clock_timestamp();
 v_iso:=pg_catalog.to_char(v_now AT TIME ZONE 'UTC',
   'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
 v_event:=pg_catalog.gen_random_uuid();
 v_payload:=pg_catalog.jsonb_build_object(
   'schema','reality-final-loop-cross-worldline-verified-return-v1',
   'owner_id',v_shift.owner_id,'shift_id',p_shift_id,
   'original_work_id',d.parent_original_work_id,
   'source_ref',d.source_ref,'delivery_id',d.delivery_id,
   'source_universe_outcome_event_id',d.universe_outcome_event_id,
   'source_universe_goal_event_id',d.universe_goal_event_id,
   'source_worldline_id',d.plan_id,
   'independent_parent_settlement_receipt_id',d.original_settlement_receipt_id,
   'cross_scope_receipt_sha256',d.cross_scope_receipt_sha256,
   'owner_publication_receipt_sha256',d.owner_publication_receipt_sha256,
   'independent_verifier_worker_run_id',d.independent_verifier_worker_run_id,
   'independent_outcome_verified',true,
   'original_job_completed',true,'production_changed',false,
   'new_authority_granted',false,
   'effect_executed_by_this_return',false,
   'verified_experience',pg_catalog.jsonb_build_object(
     'schema','reality-final-loop-verified-experience-v1',
     'owner_id',v_shift.owner_id,'shift_id',p_shift_id,
     'original_work_id',d.parent_original_work_id,'source_ref',d.source_ref,
     'source_outcome_event_id',d.universe_outcome_event_id,
     'parent_settlement_receipt_id',d.original_settlement_receipt_id,
     'independent_verifier_worker_run_id',d.independent_verifier_worker_run_id,
     'observation','ORIGINAL_INDEPENDENTLY_SETTLED',
     'verification_status','VERIFIED','result','SUCCESS','expected',true,
     'policy_mutation_authorized',false,'capability_improvement_measured',false,
     'execution_authorized',false,'production_changed',false));
 v_payload:=v_payload||pg_catalog.jsonb_build_object('learning_chain',
   reality_internal.build_verified_settlement_learning_v1(v_payload->'verified_experience',v_event,v_root,v_tail.worldline_id,v_tail.lineage_hash));
 v_refs:=pg_catalog.jsonb_build_array(
   'supabase:final_loop_parent_deliveries_v1:'||d.delivery_id::text,
   'supabase:universe_events:'||d.universe_outcome_event_id::text,
   d.source_ref,d.cross_scope_receipt_sha256,d.owner_publication_receipt_sha256);
 v_provenance:=pg_catalog.jsonb_build_object(
   'source','INDEPENDENT_PARENT_TO_CANONICAL_CONTINUITY_RECONCILIATION',
   'principal_id',v_shift.owner_id,
   'independent_verifier_worker_run_id',d.independent_verifier_worker_run_id,
   'continuity_spine',pg_catalog.jsonb_build_object(
    'version','reality-continuity-spine-v2.1',
    'source_event_id',v_tail.event_id::text,
    'prior_lineage_hash',v_tail.lineage_hash,
    'transformation_receipt_id',d.original_settlement_receipt_id::text));
 v_content_hash:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(v_payload),'UTF8')),'hex');
 v_basis:=pg_catalog.jsonb_build_object(
   'spine_version','reality-continuity-spine-v2.1',
   'continuity_root_id',v_root::text,
   'worldline_id',v_tail.worldline_id::text,
   'parent_event_id',v_tail.event_id,
   'prior_lineage_hash',v_tail.lineage_hash,
   'stage','OUTCOME','entity_id',d.plan_id::text,
   'evidence_refs',v_refs,'transformation_receipt_id',
     d.original_settlement_receipt_id::text,
   'effective_time',v_iso,'assertion_time',v_iso,
   'epistemic_status','VERIFIED',
   'payload',v_payload,'provenance',v_provenance);
 v_lineage_hash:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(v_basis),'UTF8')),'hex');
 INSERT INTO public.universe_events(
   event_id,event_kind,entity_type,entity_id,
   continuity_root_id,worldline_id,parent_event_id,
   effective_time,assertion_time,epistemic_status,
   payload,evidence_refs,provenance,content_hash,lineage_hash)
 VALUES(v_event,'OUTCOME',
  'reality_final_loop_verified_cross_worldline_return_v1',
  d.plan_id,v_root,v_tail.worldline_id,v_tail.event_id,
  v_now,v_now,'VERIFIED',v_payload,v_refs,v_provenance,
  v_content_hash,v_lineage_hash);
 v_terminal_ledger:=reality_internal.reconcile_final_loop_terminal_parent_ledger_v1(p_shift_id,p_worker_run_id,false);
 IF v_terminal_ledger->>'status' IS DISTINCT FROM 'TERMINAL_PARENT_LEDGER_RECONCILED'
 THEN RAISE EXCEPTION 'FINAL_LOOP_PARENT_TERMINAL_LEDGER_NOT_RECONCILED';END IF;
 RETURN pg_catalog.jsonb_build_object(
  'schema','reality-final-loop-independent-cross-worldline-return-v1',
  'status','FINAL_LOOP_VERIFIED_PARENT_RETURN_DURABLY_RECONCILED',
  'owner_id',v_shift.owner_id,'shift_id',p_shift_id,
  'original_work_id',d.parent_original_work_id,'source_ref',d.source_ref,
  'source_parent_delivery_id',d.delivery_id,
  'source_verified_universe_event_id',d.universe_outcome_event_id,
  'continuity_root_id',v_root,'canonical_universe_return_event_id',v_event,
  'same_original_independently_verified',true,
  'return_appended',true,'new_effect_executed',false,
  'new_authority_granted',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false,
  'shift_completed',false,'terminal_ledger',v_terminal_ledger);
END $function$;
REVOKE ALL ON FUNCTION public.reality_reconcile_verified_parent_universe_return_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_verified_parent_universe_return_v1(uuid,uuid) TO service_role;


-- A verified historical return may stop replay of its own original even
-- when it predates the Learning Chain. Do not rewrite Universe or invent a
-- learning delta. The qualifier records the consumed return separately.
CREATE OR REPLACE FUNCTION reality_internal.read_terminal_universe_return_for_qualification_v1(p_owner uuid,p_shift uuid,p_work text,p_source text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path='' AS $terminal_qualification_return$
DECLARE v jsonb; root_id uuid; current_revision bigint; head text; scope_hash text; proof jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_owner IS NULL OR p_shift IS NULL
  OR coalesce(p_work,'')!~'^work:[a-f0-9]{32}$' OR p_source IS NULL
  OR pg_catalog.to_regprocedure('reality_internal.has_reconciled_final_loop_terminal_return_v1(uuid,uuid,text,text,uuid,text,bigint)') IS NULL
 THEN RETURN NULL;END IF;
 v:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift);
 IF NOT coalesce(v @> pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING','owner_id',p_owner,'shift_id',p_shift,
  'read_only',true,'independent_owner_scope_verified',true,'execution_authorized',false,'production_changed',false),false)
  OR coalesce(v->>'continuity_root_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR coalesce(v->>'continuity_head_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(v->>'frozen_shift_scope_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(v->>'revision','')!~'^[1-9][0-9]{0,14}$'
  OR pg_catalog.jsonb_typeof(v->'jobs') IS DISTINCT FROM 'array'
 THEN RETURN NULL;END IF;
 IF (SELECT count(*) FROM pg_catalog.jsonb_array_elements(v->'jobs') j
  WHERE j @> pg_catalog.jsonb_build_object('original_work_id',p_work,'source_ref',p_source,'independent_source_proof_verified',true))<>1
 THEN RETURN NULL;END IF;
 root_id:=(v->>'continuity_root_id')::uuid; current_revision:=(v->>'revision')::bigint;
 head:=v->>'continuity_head_sha256';scope_hash:=v->>'frozen_shift_scope_sha256';
 IF NOT coalesce(reality_internal.has_reconciled_final_loop_terminal_return_v1(p_shift,p_owner,p_work,p_source,root_id,scope_hash,current_revision),false)
 THEN RETURN NULL;END IF;
 -- Use only the current exact Universe worldline. A matching return from a
 -- fork, another original, or an older owner/shift cannot inform this route.
 WITH RECURSIVE ancestry AS (
  SELECT u.*,ARRAY[u.event_id] AS seen FROM public.universe_events u
  WHERE u.continuity_root_id=root_id AND 'sha256:'||u.lineage_hash=head
   AND u.payload->>'owner_id'=p_owner::text AND u.payload->>'shift_id'=p_shift::text
  UNION ALL
  SELECT u.*,a.seen||u.event_id FROM ancestry a JOIN public.universe_events u
   ON u.event_id=a.parent_event_id AND u.continuity_root_id=root_id AND u.worldline_id=a.worldline_id
   AND u.lineage_hash=a.provenance#>>'{continuity_spine,prior_lineage_hash}'
   WHERE u.payload->>'owner_id'=p_owner::text AND u.payload->>'shift_id'=p_shift::text
    AND NOT u.event_id=ANY(a.seen) AND pg_catalog.cardinality(a.seen)<1024
 )
 SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
  'continuity_root_id',root_id,'continuity_head_sha256',head,'continuity_revision',current_revision,
  'universe_return_event_id',u.event_id,'parent_settlement_receipt_id',d.original_settlement_receipt_id,
  'independent_verifier_worker_run_id',d.independent_verifier_worker_run_id,
  'return_lineage_sha256','sha256:'||u.lineage_hash,'return_content_sha256','sha256:'||u.content_hash,
  'next_action','RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY','read_only',true,'execution_authorized',false,
  'replay_authorized',false,'production_changed',false))->0 END INTO proof
 FROM ancestry u JOIN reality_internal.final_loop_parent_deliveries_v1 d
  ON d.owner_id=p_owner AND d.shift_id=p_shift AND d.parent_original_work_id=p_work AND d.source_ref=p_source AND d.status='SETTLED'
  AND u.payload->>'delivery_id'=d.delivery_id::text
  AND u.payload->>'independent_parent_settlement_receipt_id'=d.original_settlement_receipt_id::text
  AND u.payload->>'source_universe_outcome_event_id'=d.universe_outcome_event_id::text
  AND u.payload->>'independent_verifier_worker_run_id'=d.independent_verifier_worker_run_id::text
 WHERE u.entity_type='reality_final_loop_verified_cross_worldline_return_v1' AND u.event_kind='OUTCOME' AND u.epistemic_status='VERIFIED'
  AND u.payload @> pg_catalog.jsonb_build_object('original_work_id',p_work,'source_ref',p_source,'independent_outcome_verified',true,
   'original_job_completed',true,'new_authority_granted',false,'effect_executed_by_this_return',false,'production_changed',false)
  AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex');
 RETURN proof;
END $terminal_qualification_return$;
REVOKE ALL ON FUNCTION reality_internal.read_terminal_universe_return_for_qualification_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_terminal_universe_return_for_qualification_v1(uuid,uuid,text,text) TO service_role;
