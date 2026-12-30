-- Qualified read-only projection correction. Derived from the installed canonical readers.
-- No mutation of settlement, receipt, qualifier history or execution permissions.
-- Read-only terminal receipt witness; no new authority, queue, or execution lane.
CREATE OR REPLACE FUNCTION reality_internal.has_reconciled_final_loop_terminal_return_v1(
 p_shift_id uuid,p_owner_id uuid,p_work text,p_source text,p_root uuid,p_scope text,p_revision bigint)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO '' AS $terminal$
 SELECT EXISTS(
  SELECT 1
  FROM reality_internal.final_loop_transition_receipts_v1 t
  JOIN reality_internal.final_loop_resume_events_v1 e
   ON e.shift_id=t.shift_id AND e.owner_id=t.owner_id AND e.original_work_id=t.original_work_id
    AND e.source_ref=t.source_ref AND e.governed_wake_worker_run_id=t.worker_run_id
    AND e.continuity_revision=t.expected_revision AND e.continuity_head_sha256=t.continuity_head_sha256
    AND e.parent_continuation_stage='RETURN' AND e.state='SHADOW_OBSERVED' AND e.observed_at IS NOT NULL
  JOIN reality_internal.final_loop_parent_deliveries_v1 d
   ON d.shift_id=t.shift_id AND d.owner_id=t.owner_id AND d.parent_original_work_id=t.original_work_id
    AND d.source_ref=t.source_ref AND d.status='SETTLED' AND d.original_settlement_receipt_id IS NOT NULL
    AND d.provider_comment_id IS NOT NULL AND d.delivery_body_sha256=d.independent_provider_body_sha256
    AND d.delivery_body_sha256~'^sha256:[a-f0-9]{64}$'
  JOIN reality_internal.riley_pr_review_originals_v1 o
   ON o.shift_id=d.shift_id AND o.owner_id=d.owner_id AND o.original_work_id=d.parent_original_work_id
    AND o.source_ref=d.source_ref AND o.phase='SETTLED' AND o.settlement_receipt_id=d.original_settlement_receipt_id
    AND o.provider_comment_id=d.provider_comment_id AND o.independent_provider_digest=d.delivery_body_sha256
  JOIN public.universe_events u
   ON u.continuity_root_id=t.continuity_root_id
    AND u.entity_type='reality_final_loop_verified_cross_worldline_return_v1'
    AND u.event_kind='OUTCOME' AND u.epistemic_status='VERIFIED'
    AND u.payload->>'shift_id'=t.shift_id::text AND u.payload->>'owner_id'=t.owner_id::text
    AND u.payload->>'original_work_id'=t.original_work_id AND u.payload->>'source_ref'=t.source_ref
    AND u.payload->>'delivery_id'=d.delivery_id::text
    AND u.payload->>'independent_parent_settlement_receipt_id'=d.original_settlement_receipt_id::text
    AND u.payload->>'source_universe_outcome_event_id'=d.universe_outcome_event_id::text
    AND u.payload->>'independent_verifier_worker_run_id'=d.independent_verifier_worker_run_id::text
    AND u.payload->>'cross_scope_receipt_sha256'=d.cross_scope_receipt_sha256
    AND u.payload->>'independent_outcome_verified'='true' AND u.payload->>'original_job_completed'='true'
    AND u.payload->>'new_authority_granted'='false' AND u.payload->>'effect_executed_by_this_return'='false'
    AND u.payload->>'production_changed'='false'
    AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
       public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
  JOIN public.universe_events prior ON prior.event_id=u.parent_event_id
   AND prior.continuity_root_id=u.continuity_root_id AND prior.worldline_id=u.worldline_id
   AND 'sha256:'||prior.lineage_hash=t.continuity_head_sha256
  WHERE current_user IN ('service_role','postgres')
   AND t.shift_id=p_shift_id AND t.owner_id=p_owner_id AND t.original_work_id=p_work AND t.source_ref=p_source
   AND t.continuity_root_id=p_root AND t.frozen_shift_scope_sha256=p_scope AND t.expected_revision<p_revision
   AND t.decision='REFRESH' AND t.reason_code='VERIFIED_TERMINAL_RETURN_RECONCILED'
   AND t.receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.jsonb_build_object('shift_id',t.shift_id,'owner_id',t.owner_id,'original_work_id',t.original_work_id,
     'source_ref',t.source_ref,'plan_fingerprint',t.plan_fingerprint,'frozen_shift_scope_sha256',t.frozen_shift_scope_sha256,
     'continuity_root_id',t.continuity_root_id,'continuity_head_sha256',t.continuity_head_sha256,
     'expected_revision',t.expected_revision,'worker_run_id',t.worker_run_id,'decision',t.decision,'reason_code',t.reason_code)::text,'UTF8')),'hex')
 );
$terminal$;
REVOKE ALL ON FUNCTION reality_internal.has_reconciled_final_loop_terminal_return_v1(uuid,uuid,text,text,uuid,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.has_reconciled_final_loop_terminal_return_v1(uuid,uuid,text,text,uuid,text,bigint) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 v_shift record;v_graph jsonb;v_events integer;v_roots integer;
 v_root uuid;v_head text;v_rev bigint;v_scope_hash text;
 v_jobs jsonb:='[]'::jsonb;
 v_governed_handoffs jsonb:='[]'::jsonb;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN
  RAISE EXCEPTION 'FINAL_LOOP_CANONICAL_READER_SERVICE_ONLY'; END IF;
 IF p_shift_id IS NULL THEN
  RETURN jsonb_build_object('status','FINAL_LOOP_EXACT_SHIFT_REQUIRED',
   'read_only',true,'original_job_completed',false); END IF;
 SELECT s.shift_id,s.owner_id,s.plan_fingerprint,w.mode,w.source_scope
 INTO v_shift
 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
  AND w.plan_fingerprint=s.plan_fingerprint
 WHERE s.shift_id=p_shift_id AND s.authorized_at IS NOT NULL
  AND s.closed_at IS NULL AND s.planned_start_at<=pg_catalog.clock_timestamp()
  AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND (s.planned_end_at='infinity'::timestamptz OR w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS')
  AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND w.state='ACTIVE' AND w.authorized_at IS NOT NULL;
 IF NOT FOUND THEN
  RETURN jsonb_build_object('status','FINAL_LOOP_NO_ACTIVE_AUTHORIZED_SHIFT',
   'shift_id',p_shift_id,'read_only',true,
   'execution_authorized',false,'original_job_completed',false,
   'installation_authorized',false,'production_changed',false);
 END IF;
 -- Reuse the real source-graph RPC. It already checks the frozen
 -- shift-source warrant and joins each admitted original by source proof.
 v_graph:=public.reality_read_owner_shift_execution_graph_v1(
  v_shift.owner_id,v_shift.shift_id);
 IF v_graph->>'status'<>'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'
  OR v_graph->>'owner_id'<>v_shift.owner_id::text
  OR v_graph->>'shift_id'<>v_shift.shift_id::text
  OR v_graph->>'plan_fingerprint'<>v_shift.plan_fingerprint
  OR jsonb_typeof(v_graph->'jobs')<>'array' THEN
  RAISE EXCEPTION 'FINAL_LOOP_NATIVE_OWNER_GRAPH_MISMATCH'; END IF;

 -- Select the SHIFT'S ORIGINAL SIGNAL ROOT, not every independent parent
 -- workline. Parent acceptance/settlement uses its own proof root/plan.
 -- Both are valid; only the original signal root drives this controller.
 SELECT count(*),count(DISTINCT e.continuity_root_id)
 INTO v_events,v_roots
 FROM public.universe_events e
 WHERE e.payload->>'owner_id'=v_shift.owner_id::text
   AND e.payload->>'shift_id'=v_shift.shift_id::text
   AND e.continuity_root_id IS NOT NULL
   AND e.event_kind='RAW_SIGNAL'
   AND e.parent_event_id IS NULL
   AND e.epistemic_status='OBSERVED'
   AND e.content_hash~'^[a-f0-9]{64}$'
   AND e.lineage_hash~'^[a-f0-9]{64}$';
 IF v_events<>1 OR v_roots<>1 THEN
  RETURN jsonb_build_object('status','FINAL_LOOP_CANONICAL_FIRST_SIGNAL_ROOT_UNVERIFIED',
   'owner_id',v_shift.owner_id,'shift_id',v_shift.shift_id,
   'read_only',true,'execution_authorized',false,
   'original_job_completed',false); END IF;
 SELECT e.continuity_root_id INTO v_root
 FROM public.universe_events e
 WHERE e.payload->>'owner_id'=v_shift.owner_id::text
   AND e.payload->>'shift_id'=v_shift.shift_id::text
   AND e.event_kind='RAW_SIGNAL' AND e.parent_event_id IS NULL
   AND e.epistemic_status='OBSERVED'
   AND e.content_hash~'^[a-f0-9]{64}$'
   AND e.lineage_hash~'^[a-f0-9]{64}$'
 LIMIT 1;
 SELECT e.lineage_hash INTO v_head
 FROM public.universe_events e
 WHERE e.continuity_root_id=v_root
   AND e.payload->>'owner_id'=v_shift.owner_id::text
   AND e.payload->>'shift_id'=v_shift.shift_id::text
 ORDER BY e.assertion_time DESC,e.event_id DESC LIMIT 1;
 IF v_head IS NULL OR v_head !~ '^[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'FINAL_LOOP_CONTINUITY_LINEAGE_HASH_UNVERIFIED'; END IF;
 v_scope_hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(jsonb_build_object(
   'shift_id',v_shift.shift_id,'owner_id',v_shift.owner_id,
   'plan_fingerprint',v_shift.plan_fingerprint,
   'mode',v_shift.mode,'source_scope',v_shift.source_scope
  )::text,'UTF8')),'hex');
 SELECT count(*)+1 INTO v_rev
 FROM reality_internal.final_loop_transition_receipts_v1 t
 WHERE t.shift_id=v_shift.shift_id AND t.owner_id=v_shift.owner_id;
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'source_ref',j.value->>'source_ref',
  'original_work_id',j.value->>'original_work_id',
  'original_kind',j.value->>'original_kind',
  'source_step_index',(j.value->>'source_step_index')::integer,
  'source_phase',j.value->>'phase',
  'native_next_governed_action',j.value->>'next_governed_action',
  'source_proof_sha256',j.value->>'source_proof_sha256',
  'independent_source_proof_verified',
   j.value->>'independent_source_proof_verified'='true',
  'original_acceptance_verified',false,
  'authority_proof_verified',false,
  'capacity_proof_verified',false,
  'final_outcome_verified',false,
  'settlement_eligible',false,
  'evidence_checkpoint_recorded_on_head',EXISTS(
   SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 t
   WHERE t.shift_id=v_shift.shift_id
    AND t.owner_id=v_shift.owner_id
    AND t.original_work_id=j.value->>'original_work_id'
    AND t.continuity_head_sha256='sha256:'||v_head
    AND t.decision='REFRESH')
 ) ORDER BY (j.value->>'source_step_index')::integer),'[]'::jsonb)
 INTO v_jobs FROM jsonb_array_elements(v_graph->'jobs') j(value);

 -- Canonical read-only handoff projection for the same existing signed
 -- shift, verified source graph, and owner-scoped qualifier. A diagnosis is
 -- not a capability lease, an accepted customer goal, an installation
 -- warrant, or a Final Loop transition receipt.
 SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
   'source_ref',j.value->>'source_ref',
   'original_work_id',j.value->>'original_work_id',
   'source_step_index',j.value->'source_step_index',
   'qualifier_receipt_sha256',r.reconciliation_receipt_sha256,
   'qualifier_checked_at',r.reconciliation_checked_at,
   'qualifier_next_action',r.reconciliation_next_action,
   'unresolved_proof_gates',coalesce(
      r.reconciliation_snapshot->'unsatisfied_gates','[]'::jsonb),
   'independent_source_proof_verified',
      j.value->>'independent_source_proof_verified'='true',
   'proposed_transition',case when (
    v_shift.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
    and r.reconciliation_snapshot->>'internal_maintenance_scope_allowed'='true'
    and r.reconciliation_snapshot->>'case_specific_frozen_red_verified'='false'
    and r.reconciliation_next_action in
      ('VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
       'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI')
    and j.value->>'independent_source_proof_verified'='true'
  ) then 'RECOVER' else 'SUSPEND' end,
   'recovery_authority_scope',case when (
    v_shift.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
    and r.reconciliation_snapshot->>'internal_maintenance_scope_allowed'='true'
    and r.reconciliation_snapshot->>'case_specific_frozen_red_verified'='false'
    and r.reconciliation_next_action in
      ('VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
       'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI')
    and j.value->>'independent_source_proof_verified'='true'
  ) then 'INTERNAL_MAINTENANCE_ONLY' else 'NO_DISPATCH' end,
   'reason_code',case when (
    v_shift.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
    and r.reconciliation_snapshot->>'internal_maintenance_scope_allowed'='true'
    and r.reconciliation_snapshot->>'case_specific_frozen_red_verified'='false'
    and r.reconciliation_next_action in
      ('VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
       'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI')
    and j.value->>'independent_source_proof_verified'='true'
  ) then 'BLOCKER_ATTESTATION_PENDING' when
      r.reconciliation_snapshot->'unsatisfied_gates' ? 'BUSINESS_ORIGINAL_WARRANT_MISMATCH'
      then 'AUTHORITY_NOT_VERIFIED'
      else 'BLOCKER_ATTESTATION_PENDING' end,
   'diagnosis_consumable',true,
   'registered_capability_lease',false,
   'execution_authorized',false,
   'owner_approval_granted',false,
   'original_job_completed',false,
   'production_changed',false
 ) order by (j.value->>'source_step_index')::integer),
 '[]'::jsonb) INTO v_governed_handoffs
 FROM pg_catalog.jsonb_array_elements(v_jobs) j(value)
 JOIN LATERAL(
   select r.reconciliation_receipt_sha256,r.reconciliation_checked_at,
      r.reconciliation_next_action,r.reconciliation_snapshot
   from reality_internal.owner_continuity_qualification_routes_v1 r
   where r.owner_id=v_shift.owner_id
    and r.intake_family='SIGNED_SHIFT_SOURCE'
    and r.source_ref=j.value->>'source_ref'
    and r.reconciliation_checked_at >= pg_catalog.clock_timestamp()-interval '30 minutes'
    and r.reconciliation_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
    and r.reconciliation_next_action is not null
   order by r.reconciliation_checked_at desc,r.intake_key
   limit 1
 ) r on true
 WHERE j.value->>'original_work_id' ~ '^work:[a-f0-9]{32}$'
  and j.value->>'independent_source_proof_verified'='true'
  -- Settled, reconciled work is historical evidence, never a fresh diagnosis.
  and NOT (j.value->>'source_phase'='SETTLED' AND
    reality_internal.has_reconciled_final_loop_terminal_return_v1(v_shift.shift_id,v_shift.owner_id,
      j.value->>'original_work_id',j.value->>'source_ref',v_root,v_scope_hash,v_rev));

 -- IMPORTANT: No existing document reviewed here proves the frozen
 -- customer-original acceptance contract and four proofs as a whole.
 -- The engine must not convert the shift's warrant/scope hash into an
 -- acceptance_contract_sha256 or owner-acceptance=true.
 RETURN jsonb_build_object(
  'schema','reality-final-loop-canonical-proof-readback-v1',
  'status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
  'owner_id',v_shift.owner_id,'shift_id',v_shift.shift_id,
  'plan_fingerprint',v_shift.plan_fingerprint,
  'frozen_shift_scope_sha256',v_scope_hash,
  'continuity_root_id',v_root,
  'continuity_head_sha256','sha256:'||v_head,
  'revision',v_rev,'observed_at',pg_catalog.clock_timestamp(),
  'read_only',true,'independent_owner_scope_verified',true,
  'owner_acceptance_verified',false,'acceptance_frozen',false,
  'acceptance_contract_sha256',null,'jobs',v_jobs,
  'governed_qualification_handoffs',v_governed_handoffs,
  'governed_handoffs_are_authorization',false,
  'missing_proofs',jsonb_build_array(
   'FROZEN_CUSTOMER_ORIGINAL_ACCEPTANCE',
   'EXACT_ORIGINAL_EFFECT_AUTHORITY',
   'SCHEDULED_WORKER_CAPACITY_ATTESTATION',
   'INDEPENDENT_ORIGINAL_OUTCOME_AND_UNIVERSE_RECONCILIATION'),
  'execution_authorized',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false,
  'new_shift_started',false);
END $function$;

CREATE OR REPLACE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
 SET join_collapse_limit TO '1'
 SET from_collapse_limit TO '1'
AS $function$
DECLARE
 p jsonb; j jsonb; v_items jsonb:='[]'::jsonb; v_owner uuid; v_root uuid;
 v_head text; v_scope text; v_revision bigint;
 q reality_internal.owner_continuity_qualification_routes_v1%rowtype;
 qualifier_ok boolean; qualifier_snapshot_ok boolean; has_ci boolean; has_original boolean; has_final boolean;
 has_universe boolean; has_pending_event boolean; has_checkpoint boolean;
 terminal_reconciled boolean;
 v_action text;v_verifier_receipt text;v_qualifier_receipt text;v_gates jsonb;v_prepared_ci_admission jsonb;
 v_observation jsonb;v_fingerprint text;v_mismatches integer:=0;

 v_signal_count integer;v_verification_count integer;v_authority_count integer;
 v_broken_links integer;v_worldline_count integer;v_work_event boolean;
 v_work text;v_source text;v_qual_next text;
 v_fenced_count integer;v_observations jsonb;v_observation_count integer;
 v_invocation_observation_hash text;v_return_event uuid;v_return_head text; v_learning_application jsonb; v_terminal_return_application jsonb; v_exact_general_return jsonb;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'FINAL_LOOP_SHARED_CONTINUITY_SERVICE_ONLY';END IF;
 IF p_shift_id IS NULL THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_SHARED_CONTINUITY_SHIFT_REQUIRED',
  'read_only',true,'execution_authorized',false);END IF;
 p:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 IF p->>'schema'<>'reality-final-loop-canonical-proof-readback-v1'
   OR p->>'status'<>'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
   OR p->>'read_only'<>'true' OR p->>'independent_owner_scope_verified'<>'true'
   OR p->>'shift_id'<>p_shift_id::text OR p->>'execution_authorized'<>'false'
   OR p->>'installation_authorized'<>'false' OR p->>'original_job_completed'<>'false'
   OR p->>'production_changed'<>'false'
   OR (p->>'owner_id') IS NULL
   OR (p->>'continuity_root_id') IS NULL
   OR (p->>'continuity_head_sha256') !~ '^sha256:[a-f0-9]{64}$'
   OR (p->>'frozen_shift_scope_sha256') !~ '^sha256:[a-f0-9]{64}$'
   OR (p->>'revision')::bigint<1
   OR pg_catalog.jsonb_typeof(p->'jobs')<>'array'
 THEN RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_SHARED_CONTINUITY_CANONICAL_SCOPE_UNVERIFIED',
   'read_only',true,'execution_authorized',false,
   'original_job_completed',false); END IF;
 v_owner:=(p->>'owner_id')::uuid;v_root:=(p->>'continuity_root_id')::uuid;
 v_head:=p->>'continuity_head_sha256';
 v_scope:=p->>'frozen_shift_scope_sha256';
 v_revision:=(p->>'revision')::bigint;

 -- The first Signal Cleaner/qualification input must anchor ONE coherent
 -- parent-linked Universe worldline for the exact signed shift. A valid
 -- hash alone cannot substitute for an unbroken event chain.
 SELECT
  count(*) FILTER(WHERE e.event_kind='RAW_SIGNAL'
    AND e.parent_event_id IS NULL AND e.epistemic_status='OBSERVED'),
  count(*) FILTER(WHERE e.event_kind='VERIFICATION'
    AND e.epistemic_status='VERIFIED'
    AND pg_catalog.jsonb_typeof(e.evidence_refs)='array'
    AND pg_catalog.jsonb_array_length(e.evidence_refs)>0),
  count(*) FILTER(WHERE e.event_kind='AUTHORITY'
    AND e.epistemic_status='VERIFIED'),
  count(*) FILTER(WHERE e.parent_event_id IS NOT NULL AND (
      prior.event_id IS NULL
      OR prior.continuity_root_id IS DISTINCT FROM e.continuity_root_id
      OR prior.worldline_id IS DISTINCT FROM e.worldline_id
      OR prior.created_at>e.created_at
    )),
  count(DISTINCT e.worldline_id)
 INTO v_signal_count,v_verification_count,v_authority_count,
      v_broken_links,v_worldline_count
 FROM public.universe_events e
 LEFT JOIN public.universe_events prior ON prior.event_id=e.parent_event_id
 WHERE e.continuity_root_id=v_root
   AND e.payload->>'owner_id'=v_owner::text
   AND e.payload->>'shift_id'=p_shift_id::text;
 IF v_signal_count<>1 OR v_verification_count<1
   OR v_authority_count<1 OR v_broken_links<>0 OR v_worldline_count<>1
 THEN RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_SHARED_CONTINUITY_FIRST_SIGNAL_OR_WORLDLINE_UNVERIFIED',
   'shift_id',p_shift_id,'owner_id',v_owner,
   'first_signal_count',v_signal_count,
   'verified_evidence_event_count',v_verification_count,
   'authority_scope_event_count',v_authority_count,
   'broken_parent_link_count',v_broken_links,
   'worldline_count',v_worldline_count,
   'read_only',true,'execution_authorized',false,
   'transition_committed',false,'original_job_completed',false);
 END IF;
 FOR j IN SELECT value FROM pg_catalog.jsonb_array_elements(p->'jobs') LOOP
   v_work:=j->>'original_work_id';v_source:=j->>'source_ref';
   IF v_work IS NULL OR v_work !~ '^work:[a-f0-9]{32}$' THEN
    v_items:=v_items||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
     'source_ref',v_source,'original_work_id',null,
     'status','SOURCE_NOT_ADMITTED','source_proof_verified',
       j->>'independent_source_proof_verified'='true',
     'continuity_identity_verified',true,
     'independent_outcome_verified',false,'universe_return_verified',false,
     'execution_permitted_by_handoff',false,'next_action','QUALIFY_ORIGINAL_SOURCE'));
    CONTINUE;
   END IF;
   SELECT r.* INTO q
   FROM reality_internal.owner_continuity_qualification_routes_v1 r
   WHERE r.owner_id=v_owner AND r.intake_family='SIGNED_SHIFT_SOURCE'
    AND r.source_ref=v_source
    AND r.reconciliation_snapshot->>'shift_id'=p_shift_id::text
    AND r.reconciliation_snapshot->>'owner_id'=v_owner::text
    AND r.reconciliation_snapshot->>'original_candidate_work_id'=v_work
   ORDER BY r.reconciliation_checked_at DESC NULLS LAST,r.intake_key
   LIMIT 1;
   qualifier_snapshot_ok:=FOUND;
   qualifier_snapshot_ok:=qualifier_snapshot_ok
    AND q.reconciliation_checked_at>=pg_catalog.clock_timestamp()-interval '30 minutes'
    AND q.reconciliation_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
    AND q.reconciliation_receipt_sha256=
      'sha256:'||pg_catalog.encode(pg_catalog.sha256(
        pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
    AND q.reconciliation_snapshot->>'schema'=
      'reality-governed-qualifier-cross-layer-proof-v1'
    AND q.reconciliation_snapshot->>'source_ref'=v_source
    AND q.reconciliation_snapshot->>'next_action'=q.reconciliation_next_action
    AND q.reconciliation_snapshot->>'source_proof_bound'='true';
   qualifier_ok:=coalesce(qualifier_snapshot_ok AND q.reconciliation_snapshot->>'lineage_packet_found'='true',false);
   v_action:=CASE WHEN qualifier_ok THEN q.reconciliation_next_action ELSE null END;
   v_qualifier_receipt:=CASE WHEN qualifier_ok THEN q.reconciliation_receipt_sha256 ELSE null END;
   v_gates:=CASE WHEN qualifier_ok THEN
    coalesce(q.reconciliation_snapshot->'unsatisfied_gates','[]'::jsonb)
    ELSE '["QUALIFIER_PROOF_UNVERIFIED"]'::jsonb END;
   -- The proof of existence and the returned digest must come from the
   -- SAME incident, original, signed dispatch and distinct verifier.
   SELECT CASE WHEN count(*)=1 THEN min(ci.case_specific_ci_receipt_sha256) END
   INTO v_verifier_receipt
   FROM reality_internal.owner_maintenance_independent_case_ci_v1 ci
   JOIN reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
    ON h.maintenance_id=ci.maintenance_id AND h.owner_id=ci.owner_id AND h.shift_id=ci.shift_id
    AND h.source_ref=ci.source_ref AND h.existing_original_work_id=v_work
    AND h.handoff_receipt_sha256=ci.signed_repair_handoff_receipt_sha256
    AND h.source_epoch_receipt_sha256=ci.source_epoch_receipt_sha256
   JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
    ON m.incident_id=ci.maintenance_id AND m.owner_id=ci.owner_id AND m.claimed_shift_id=ci.shift_id
    AND m.source_ref=ci.source_ref
    AND m.independent_frozen_test_receipt_sha256=ci.case_specific_ci_receipt_sha256
   WHERE ci.shift_id=p_shift_id AND ci.owner_id=v_owner AND ci.source_ref=v_source
    AND ci.source_epoch_frozen_red_verified AND ci.code_correction_green_verified
    AND NOT ci.original_customer_job_completed AND NOT ci.artifact_installation_authorized
    AND NOT ci.production_changed
    AND ci.case_specific_ci_receipt_sha256~'^sha256:[a-f0-9]{64}$'
    AND ci.github_artifact_digest~'^sha256:[a-f0-9]{64}$'
    AND EXISTS(SELECT 1 FROM reality_internal.signed_maintenance_executor_claims_v1 dispatch
     WHERE dispatch.maintenance_id=ci.maintenance_id AND dispatch.owner_id=ci.owner_id
      AND dispatch.shift_id=ci.shift_id AND dispatch.source_ref=ci.source_ref
      AND dispatch.state='COMPLETED' AND dispatch.worker_run_id<>ci.independently_reviewing_worker_run_id);
   has_ci:=v_verifier_receipt IS NOT NULL;
   v_prepared_ci_admission:=NULL;
   IF qualifier_snapshot_ok AND NOT has_ci
    AND q.reconciliation_snapshot->'prepared_frozen_ci_admission' @> pg_catalog.jsonb_build_object(
     'status','EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED',
     'next_qualified_action','INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY',
     'owner_id',v_owner,'shift_id',p_shift_id,'original_work_id',v_work,'source_ref',v_source,
     'continuity_root_id',v_root,'continuity_head_sha256',v_head,'continuity_revision',v_revision,
     'source_proof_sha256',j->>'source_proof_sha256',
     'read_only',true,'independent_admission_verified',false,'historical_dispatch_permitted',false,
     'ci_provider_dispatch_authorized',false,'execution_authorized',false,'replay_authorized',false,
     'external_publication_authorized',false,'installation_authorized',false,
     'original_job_completed',false,'production_changed',false)
   THEN
    v_prepared_ci_admission:=q.reconciliation_snapshot->'prepared_frozen_ci_admission';
   END IF;
   SELECT EXISTS(
    SELECT 1 FROM public.universe_events ev
     WHERE ev.continuity_root_id=v_root AND ev.event_kind='WORK'
       AND ev.epistemic_status='VERIFIED'
       AND ev.payload->>'owner_id'=v_owner::text
       AND ev.payload->>'shift_id'=p_shift_id::text
       AND ev.payload->>'original_work_id'=v_work
       AND ev.payload->>'original_source_ref'=v_source
       AND ev.payload->>'original_job_completed'='false'
       AND ev.payload->>'next_external_action_authorized_by_classification'='false'
       AND ev.provenance->>'authoritative_source'='service_role_existing_signed_shift'
       AND EXISTS(
         SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
         WHERE m.incident_id::text=ev.payload->>'maintenance_id'
           AND m.owner_id=v_owner AND m.claimed_shift_id=p_shift_id)
       AND pg_catalog.jsonb_typeof(ev.evidence_refs)='array'
       AND pg_catalog.jsonb_array_length(ev.evidence_refs)>0
   ) INTO v_work_event;
   SELECT EXISTS(
     SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c
     WHERE c.shift_id=p_shift_id AND c.owner_id=v_owner
      AND c.source_ref=v_source AND c.original_work_id=v_work
   ) INTO has_original;
   SELECT EXISTS(
     SELECT 1 FROM reality_internal.governed_original_independent_final_receipts_v1 f
     WHERE f.shift_id=p_shift_id AND f.owner_id=v_owner AND f.source_ref=v_source
      AND f.original_work_id=v_work AND f.outcome='SUCCEEDED'
      AND f.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
   ) INTO has_final;
   -- Parent goal/outcome is independently verified on its owner-approved
   -- workline. Completion only returns to this exact signed original after
   -- an independently reconciled, parent-linked OUTCOME on the existing
   -- canonical shift worldline. A parent receipt alone is never the return.
   SELECT EXISTS(
    SELECT 1 FROM reality_internal.final_loop_parent_deliveries_v1 d
    JOIN public.universe_events isolated
      ON isolated.event_id=d.universe_outcome_event_id
     AND isolated.continuity_root_id=d.shift_id
     AND isolated.worldline_id=d.plan_id
     AND isolated.parent_event_id=d.universe_goal_event_id
     AND isolated.event_kind='OUTCOME'
     AND isolated.entity_type='reality_final_loop_verified_original_outcome_v1'
     AND isolated.epistemic_status='VERIFIED'
     AND isolated.payload->>'schema'=
       'reality-final-loop-verified-pr-review-outcome-v1'
     AND isolated.payload->>'owner_id'=d.owner_id::text
     AND isolated.payload->>'shift_id'=d.shift_id::text
     AND isolated.payload->>'original_work_id'=d.parent_original_work_id
     AND isolated.payload->>'source_ref'=d.source_ref
     AND isolated.payload->>'source_manifest_sha256'=d.source_manifest_sha256
     AND isolated.payload->>'acceptance_contract_sha256'=d.acceptance_contract_sha256
     AND isolated.payload->>'independent_verifier_worker_run_id'=
       d.independent_verifier_worker_run_id::text
     AND isolated.payload->>'independent_outcome_verified'='true'
     AND isolated.payload->>'original_job_completed'='true'
     AND isolated.payload->>'production_changed'='false'
     AND isolated.content_hash=pg_catalog.encode(pg_catalog.sha256(
       pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(
         isolated.payload),'UTF8')),'hex')
    JOIN public.universe_events returned
      ON returned.continuity_root_id=v_root
     AND returned.worldline_id=(
       SELECT signal.worldline_id FROM public.universe_events signal
        WHERE signal.continuity_root_id=v_root
          AND signal.event_kind='RAW_SIGNAL'
          AND signal.parent_event_id IS NULL
          AND signal.payload->>'owner_id'=v_owner::text
          AND signal.payload->>'shift_id'=p_shift_id::text
        LIMIT 1)
     AND returned.event_kind='OUTCOME'
     AND returned.entity_type='reality_final_loop_verified_cross_worldline_return_v1'
     AND returned.epistemic_status='VERIFIED'
     AND returned.payload->>'schema'=
       'reality-final-loop-cross-worldline-verified-return-v1'
     AND returned.payload->>'owner_id'=d.owner_id::text
     AND returned.payload->>'shift_id'=d.shift_id::text
     AND returned.payload->>'source_ref'=d.source_ref
     AND returned.payload->>'original_work_id'=d.parent_original_work_id
     AND returned.payload->>'delivery_id'=d.delivery_id::text
     AND returned.payload->>'source_universe_outcome_event_id'=
       d.universe_outcome_event_id::text
     AND returned.payload->>'independent_parent_settlement_receipt_id'=
       d.original_settlement_receipt_id::text
     AND returned.payload->>'independent_verifier_worker_run_id'=
       d.independent_verifier_worker_run_id::text
     AND returned.payload->>'cross_scope_receipt_sha256'=d.cross_scope_receipt_sha256
     AND returned.payload->>'independent_outcome_verified'='true'
     AND returned.payload->>'original_job_completed'='true'
     AND returned.payload->>'production_changed'='false'
     AND returned.payload->>'new_authority_granted'='false'
     AND returned.payload->>'effect_executed_by_this_return'='false'
     AND returned.parent_event_id IS NOT NULL
     AND returned.content_hash=pg_catalog.encode(pg_catalog.sha256(
       pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(
         returned.payload),'UTF8')),'hex')
    WHERE d.shift_id=p_shift_id AND d.owner_id=v_owner
      AND d.source_ref=v_source AND d.parent_original_work_id=v_work
      AND d.status='SETTLED' AND d.settled_at IS NOT NULL
      AND d.original_settlement_receipt_id IS NOT NULL
      AND d.universe_goal_event_id IS NOT NULL
      AND d.universe_outcome_event_id IS NOT NULL
      AND d.independent_verifier_worker_run_id IS NOT NULL
      AND d.independent_verifier_worker_run_id IS DISTINCT FROM
        d.publisher_worker_run_id
      AND d.owner_approved_at IS NOT NULL
      AND d.owner_publication_receipt_sha256~'^sha256:[a-f0-9]{64}$'
      AND d.cross_scope_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   ) INTO has_universe;
   -- Exact general repair returns have no provider comment. Verify their
   -- native final receipt and same-worldline event as a distinct source.
   v_exact_general_return:=NULL;
   IF NOT has_universe AND pg_catalog.to_regprocedure(
     'reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text)') IS NOT NULL THEN
    v_exact_general_return:=reality_internal.read_exact_general_original_return_for_qualification_v1(v_owner,p_shift_id,v_work,v_source);
    has_universe:=coalesce(v_exact_general_return @> pg_catalog.jsonb_build_object(
     'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
     'receipt_kind','INDEPENDENT_GENERAL_ORIGINAL_FINAL_RECEIPT','continuity_root_id',v_root,
     'continuity_head_sha256',v_head,'continuity_revision',v_revision,'replay_authorized',false,'execution_authorized',false),false);
    IF NOT has_universe THEN v_exact_general_return:=NULL;END IF;
   END IF;
   -- Technical CI or raw diagnostic evidence cannot be original settlement.
   has_final:=has_final OR has_universe;
   SELECT EXISTS(
     SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
      JOIN reality_internal.final_loop_resume_conditions_v1 s
      ON s.shift_id=e.shift_id AND s.original_work_id=e.original_work_id
       AND s.condition_kind=e.signal_kind
     WHERE e.shift_id=p_shift_id AND e.owner_id=v_owner
      AND e.original_work_id=v_work AND e.source_ref=v_source
      AND e.continuity_revision=v_revision AND e.continuity_head_sha256=v_head
      AND e.state='SHADOW_PENDING'
      AND s.owner_id=v_owner AND s.source_ref=v_source
      AND s.continuity_revision=v_revision AND s.continuity_head_sha256=v_head
   ) INTO has_pending_event;
   SELECT EXISTS(
     SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 t
     WHERE t.shift_id=p_shift_id AND t.owner_id=v_owner
       AND t.original_work_id=v_work AND t.source_ref=v_source
       AND t.continuity_root_id=v_root AND t.continuity_head_sha256=v_head
       AND t.expected_revision<v_revision
   ) INTO has_checkpoint;

   -- Read existing immutable invocation fences, signed worker completions,
   -- exact wake events and approved releases. No provider outcome inferred.
   SELECT count(*) INTO v_fenced_count
   FROM reality_internal.final_loop_child_review_work_v1 c
   WHERE c.owner_id=v_owner AND c.shift_id=p_shift_id
     AND c.parent_original_work_id=v_work AND c.canonical_prepare_invocation_id IS NOT NULL;
   SELECT count(*),coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
     'child_work_id',c.child_work_id,'scope_sha256',c.scope_sha256,
     'invocation_id',c.canonical_prepare_invocation_id,
     'worker_run_id',c.claimant_worker_run_id,'event_id',e.event_id,
     'event_head_sha256',e.continuity_head_sha256,'event_revision',e.continuity_revision,
     'release_sha',w.running_release_sha,'release_receipt_sha256',w.release_receipt_sha256,
     'worker_completed',r.status='COMPLETED','model_artifact_recorded',c.model_response_id IS NOT NULL,
     'provider_outcome_verified',false,'replay_authorized',false
   ) || CASE WHEN r.status='FAILED' THEN pg_catalog.jsonb_build_object(
     'worker_terminal_status','FAILED','worker_failure_stage',r.worker_stage,
     'worker_failure_attested',true,'provider_outcome_unknown',true)
     ELSE '{}'::jsonb END ORDER BY c.scope_index,c.child_work_id),'[]'::jsonb)
   INTO v_observation_count,v_observations
   FROM reality_internal.final_loop_child_review_work_v1 c
   JOIN reality_internal.final_loop_pr_source_plans_v1 cp ON cp.plan_id=c.plan_id
    AND cp.owner_id=c.owner_id AND cp.shift_id=c.shift_id
    AND cp.parent_original_work_id=c.parent_original_work_id AND cp.source_ref=v_source
    AND cp.source_head_sha=c.source_head_sha AND cp.source_manifest_sha256=c.source_manifest_sha256
   JOIN reality_internal.final_loop_child_approval_packets_v1 ca ON ca.packet_id=c.packet_id
    AND ca.owner_id=c.owner_id AND ca.shift_id=c.shift_id AND ca.plan_id=c.plan_id
    AND ca.parent_original_work_id=c.parent_original_work_id
    AND ca.acceptance_contract_sha256=c.acceptance_contract_sha256
    AND ca.authority_effect='READ_ONLY_INTERNAL_PR_REVIEW'
    AND ca.owner_approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=c.claimant_worker_run_id
    AND r.finished_at IS NOT NULL AND r.started_at IS NOT NULL
    AND (r.status='COMPLETED' OR (r.status='FAILED'
      AND r.worker_stage='EXACT_CLAIMED_REVIEW_CONTINUITY_RETURN_FENCE'
      AND r.finished_at>=r.started_at AND c.phase='CLAIMED'
      AND c.model_response_id IS NULL AND c.review_sha256 IS NULL
      AND c.independent_review_receipt_sha256 IS NULL))
   JOIN reality_internal.final_loop_resume_events_v1 e ON e.governed_wake_worker_run_id=r.run_id
    AND e.shift_id=c.shift_id AND e.owner_id=c.owner_id
    AND e.original_work_id=c.parent_original_work_id AND e.source_ref=v_source
    AND e.governed_wake_queued_at IS NOT NULL
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
    AND w.owner_id=c.owner_id AND w.shift_id=c.shift_id
    AND w.operating_lane='NORMAL_SIGNED_SHIFT'
    AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    AND a.owner_id=c.owner_id AND a.shift_id=c.shift_id AND a.release_sha=w.running_release_sha
    AND a.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   WHERE c.owner_id=v_owner AND c.shift_id=p_shift_id
    AND c.parent_original_work_id=v_work AND c.canonical_prepare_invocation_id IS NOT NULL
    -- A failed run is only evidence of its signed terminal worker state.
    -- Require the exact consumed event, release approval and time ordering.
    AND (r.status='COMPLETED' OR (
      e.release_continuation_claim_id=a.claim_id
      AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
      AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      AND e.governed_wake_nonce IS NOT NULL AND e.governed_wake_request_id IS NOT NULL
      AND e.governed_wake_requested_at<=e.governed_wake_queued_at
      AND e.governed_wake_queued_at<=r.started_at
      AND c.claimed_at>=r.started_at AND c.claimed_at<=r.finished_at
      AND a.state='CLAIMED_ONCE' AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_at<=r.started_at
      AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
      AND a.release_ref=w.running_release_ref
      AND a.runtime_scope->>'original_work_id'=c.parent_original_work_id
      AND a.runtime_scope->>'source_ref'=v_source
      AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
      AND a.runtime_scope->>'independent_gateway_ci_verified'='true'
      AND a.runtime_scope->>'independent_qualification_branch_verified'='true'
      AND a.runtime_scope->>'child_execution_enabled'='false'
      AND a.runtime_scope->>'parent_delivery_enabled'='false'
      AND a.runtime_scope->>'production_changed'='false'));

   -- The writer's response is never its own proof. Independently locate
   -- the identical observation set on the same canonical parent chain.
   v_invocation_observation_hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
    pg_catalog.convert_to(v_observations::text,'UTF8')),'hex');
   v_return_event:=NULL;v_return_head:=NULL;
   SELECT u.event_id,'sha256:'||u.lineage_hash INTO v_return_event,v_return_head
   FROM public.universe_events u
   JOIN public.universe_events prior ON prior.event_id=u.parent_event_id
    AND prior.continuity_root_id=u.continuity_root_id AND prior.worldline_id=u.worldline_id
   JOIN reality_internal.final_loop_transition_receipts_v1 tr
    ON tr.shift_id=p_shift_id AND tr.owner_id=v_owner AND tr.original_work_id=v_work
    AND tr.continuity_root_id=v_root AND tr.continuity_head_sha256='sha256:'||prior.lineage_hash
    AND tr.decision='SUSPEND' AND tr.reason_code='PROVIDER_EFFECT_UNCERTAIN'
    AND tr.worker_run_id::text=u.provenance->>'worker_run_id'
   WHERE u.continuity_root_id=v_root AND u.event_kind='OBSERVATION'
    AND u.entity_type='reality_final_loop_invocation_observation_v1' AND u.epistemic_status='OBSERVED'
    AND u.payload->>'owner_id'=v_owner::text AND u.payload->>'shift_id'=p_shift_id::text
    AND u.payload->>'original_work_id'=v_work AND u.payload->>'source_ref'=v_source
    AND u.payload->>'observation_sha256'=v_invocation_observation_hash
    AND u.payload->'invocation_observations'=v_observations
    AND u.payload->>'provider_outcome_verified'='false' AND u.payload->>'original_job_completed'='false'
    AND u.payload->>'execution_authorized'='false' AND u.payload->>'replay_authorized'='false'
    AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
    AND u.lineage_hash~'^[a-f0-9]{64}$'
    AND u.provenance->'continuity_spine'->>'prior_lineage_hash'=prior.lineage_hash
    AND u.provenance->'continuity_spine'->>'source_event_id'=prior.event_id::text
   ORDER BY u.assertion_time DESC,u.event_id DESC LIMIT 1;
   terminal_reconciled:=coalesce(has_final AND has_universe AND v_work_event
     AND j->>'independent_source_proof_verified'='true'
     AND (v_exact_general_return IS NOT NULL OR reality_internal.has_reconciled_final_loop_terminal_return_v1(
       p_shift_id,v_owner,v_work,v_source,v_root,v_scope,v_revision)),false);
   -- Distinguish a stored learning delta from evidence that the next
   -- qualifier actually used that exact prior return on this Continuity.
   v_learning_application:=NULL;
   IF qualifier_ok AND has_final AND has_universe
    AND q.reconciliation_next_action='RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'
    AND q.reconciliation_snapshot->>'settled_learning_no_replay_applied'='true'
    AND q.reconciliation_snapshot->'verified_learning_input' @> pg_catalog.jsonb_build_object(
      'status','VERIFIED_SETTLEMENT_LEARNING_INPUT_READ_ONLY','owner_id',v_owner,'shift_id',p_shift_id,
      'continuity_root_id',v_root,'continuity_head_sha256',v_head,'continuity_revision',v_revision,
      'execution_authorized',false,'policy_mutation_authorized',false,'capability_improvement_measured',false)
    AND pg_catalog.jsonb_typeof(q.reconciliation_snapshot#>'{verified_learning_input,verified_learning}')='array'
   THEN
    SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
     'status','VERIFIED_UNIVERSE_RETURN_APPLIED_TO_NEXT_QUALIFICATION','read_only',true,
     'owner_id',v_owner,'shift_id',p_shift_id,'continuity_root_id',v_root,
     'continuity_head_sha256',v_head,'continuity_revision',v_revision,
     'original_work_id',v_work,'source_ref',v_source,'qualification_receipt_sha256',v_qualifier_receipt,
     'return_event_id',u.event_id,'source_outcome_event_id',u.payload#>>'{verified_experience,source_outcome_event_id}',
     'parent_settlement_receipt_id',l->>'independent_settlement_receipt_id',
     'learning_delta_hash',l->>'learning_delta_hash','next_action','RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY',
     'execution_authorized',false,'policy_mutation_authorized',false,'capability_improvement_measured',false))->0 END
    INTO v_learning_application
    FROM pg_catalog.jsonb_array_elements(q.reconciliation_snapshot#>'{verified_learning_input,verified_learning}') l
    JOIN public.universe_events u ON u.event_id::text=l->>'return_event_id'
     AND u.continuity_root_id=v_root AND u.epistemic_status='VERIFIED' AND u.event_kind='OUTCOME'
     AND u.payload->>'owner_id'=v_owner::text AND u.payload->>'shift_id'=p_shift_id::text
     AND u.payload->>'original_work_id'=v_work AND u.payload->>'source_ref'=v_source
     AND u.payload#>>'{verified_experience,parent_settlement_receipt_id}'=l->>'independent_settlement_receipt_id'
     AND u.payload#>>'{learning_chain,learning_delta,learning_delta_hash}'=l->>'learning_delta_hash'
     AND u.assertion_time<=q.reconciliation_checked_at
    WHERE l->>'original_work_id'=v_work AND l->>'source_ref'=v_source
     AND l->>'disposition'='DO_NOT_REPLAY_SETTLED_ORIGINAL'
     AND l->>'learning_delta_hash'~'^[a-f0-9]{64}$';
   END IF;
   -- Carry the exact terminal return that the current qualifier consumed.
   -- Older verified receipts remain factual no-replay evidence, not learning.
   v_terminal_return_application:=NULL;
   IF qualifier_ok AND terminal_reconciled AND has_universe
    AND q.reconciliation_next_action='RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'
    AND q.reconciliation_snapshot ? 'verified_terminal_universe_return_consumed'
    AND pg_catalog.to_regprocedure('reality_internal.read_terminal_universe_return_for_qualification_v1(uuid,uuid,text,text)') IS NOT NULL
   THEN
    SELECT q.reconciliation_snapshot->'verified_terminal_universe_return_consumed'||
      pg_catalog.jsonb_build_object('qualification_receipt_sha256',v_qualifier_receipt)
    INTO v_terminal_return_application
    WHERE q.reconciliation_snapshot->'verified_terminal_universe_return_consumed'=
      reality_internal.read_terminal_universe_return_for_qualification_v1(v_owner,p_shift_id,v_work,v_source);
   END IF;
   -- Terminal evidence supersedes an old actionable recommendation, never
   -- alters the historical qualifier or marks a fresh qualifier verified.
   IF terminal_reconciled THEN
     v_action:=NULL; v_gates:='[]'::jsonb;
   END IF;
   IF (NOT qualifier_ok AND NOT terminal_reconciled) OR NOT v_work_event OR j->>'independent_source_proof_verified'<>'true'
   THEN v_mismatches:=v_mismatches+1;END IF;
   v_items:=v_items||pg_catalog.jsonb_build_array(
    pg_catalog.jsonb_build_object(
     'original_work_id',v_work,'source_ref',v_source,
     'status',CASE WHEN terminal_reconciled THEN 'INDEPENDENTLY_SETTLED_WITH_UNIVERSE'
      WHEN NOT qualifier_ok THEN 'QUALIFIER_CHAIN_UNVERIFIED'
      WHEN j->>'independent_source_proof_verified'<>'true' THEN 'SOURCE_UNVERIFIED'
      WHEN NOT v_work_event THEN 'FIRST_LAYER_ORIGINAL_CONTINUITY_NOT_PROVEN'
      WHEN has_final AND has_universe THEN 'INDEPENDENTLY_SETTLED_WITH_UNIVERSE'
      ELSE 'CONTINUITY_OPEN_PENDING_PROOFS' END,
     'source_proof_verified',j->>'independent_source_proof_verified'='true',
     'original_work_universe_event_verified',v_work_event,
     'continuity_identity_verified',true,
     'qualifier_digest_verified',qualifier_ok,
     'qualifier_receipt_sha256',v_qualifier_receipt,
     'verified_learning_application',v_learning_application,
     'verified_terminal_return_application',v_terminal_return_application,
     'exact_general_terminal_receipt',v_exact_general_return,
     'terminal_ledger_reconciled',terminal_reconciled,
     'next_qualified_action',v_action,
     'unresolved_proof_gates',v_gates,
     'internal_maintenance_independent_frozen_ci_verified',has_ci,
     'internal_maintenance_verifier_receipt_sha256',v_verifier_receipt,
     'prepared_frozen_ci_admission',CASE WHEN NOT has_final AND NOT terminal_reconciled
      THEN v_prepared_ci_admission ELSE NULL END,
     'original_claim_admitted',has_original,
     'independent_original_outcome_verified',has_final,
     'universe_return_verified',has_universe,
     'execution_spine_readback',pg_catalog.jsonb_build_object(
       'status',CASE WHEN v_fenced_count=0 THEN 'NO_FENCED_CHILD_INVOCATION_OBSERVED'
        WHEN v_fenced_count<>v_observation_count THEN 'SIGNED_INVOCATION_EVIDENCE_RECONCILIATION_REQUIRED'
        WHEN v_return_event IS NOT NULL THEN 'SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
        ELSE 'SIGNED_INVOCATION_OBSERVATIONS_READY_FOR_CANONICAL_RETURN' END,
       'fenced_count',v_fenced_count,'signed_observation_count',v_observation_count,
       'observations',v_observations,
        -- A receipt for a completed subset is historical proof, not proof
        -- that the CURRENT set of fenced invocations has returned.
        'canonical_return_committed',v_return_event IS NOT NULL AND v_fenced_count=v_observation_count AND v_fenced_count>0,
        'observation_sha256',v_invocation_observation_hash,
        'canonical_return_event_id',CASE WHEN v_fenced_count=v_observation_count AND v_fenced_count>0 THEN v_return_event END,
        'canonical_return_head_sha256',CASE WHEN v_fenced_count=v_observation_count AND v_fenced_count>0 THEN v_return_head END,
        'historical_subset_return_event_id',CASE WHEN v_fenced_count<>v_observation_count THEN v_return_event END,
        'historical_subset_return_head_sha256',CASE WHEN v_fenced_count<>v_observation_count THEN v_return_head END,
       'execution_authorized',false,'provider_outcome_verified',false,
       'original_job_completed',false,'replay_authorized',false),
     'same_head_evidence_checkpoint_observed',has_checkpoint,
     'independent_child_receipt_readback',(
      SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('event_id',u.event_id,
        'receipt',u.payload->'independent_child_receipt','uncertain_invocations',u.payload->'uncertain_invocations')
        ORDER BY u.assertion_time,u.event_id),'[]'::jsonb)
      FROM public.universe_events u
      JOIN public.universe_events prior ON prior.event_id=u.parent_event_id
       AND prior.continuity_root_id=u.continuity_root_id AND prior.worldline_id=u.worldline_id
      WHERE u.continuity_root_id=v_root AND u.entity_type='reality_final_loop_independent_child_receipt_observation_v1'
       AND u.epistemic_status='OBSERVED' AND u.payload->>'owner_id'=v_owner::text
       AND u.payload->>'shift_id'=p_shift_id::text AND u.payload->>'original_work_id'=v_work AND u.payload->>'source_ref'=v_source
       AND u.payload->>'original_job_completed'='false' AND u.payload->>'replay_authorized'='false'
       AND u.payload->>'execution_authorized'='false' AND u.payload->>'production_changed'='false'
       AND u.evidence_refs ? (u.payload->'independent_child_receipt'->>'independent_review_receipt_sha256')
       AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
       AND u.payload->'independent_child_receipt'=reality_internal.read_final_loop_verified_child_receipt_v1(
        p_shift_id,v_work,(u.provenance->>'worker_run_id')::uuid,'sha256:'||prior.lineage_hash,
        (u.payload->'independent_child_receipt'->>'prior_revision')::bigint)
       AND EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 tr
        WHERE tr.shift_id=p_shift_id AND tr.owner_id=v_owner AND tr.original_work_id=v_work
         AND tr.continuity_root_id=v_root AND tr.continuity_head_sha256='sha256:'||prior.lineage_hash
         AND tr.worker_run_id::text=u.provenance->>'worker_run_id' AND tr.decision='SUSPEND'
         AND tr.reason_code='PROVIDER_EFFECT_UNCERTAIN')),

     'matching_event_in_shadow',has_pending_event,
     'executor_authorized_by_observation',false,
     'execution_permitted_by_handoff',false,
     'independent_verification_does_not_grant_owner_authority',true
    ));
 END LOOP;
 v_observation:=pg_catalog.jsonb_build_object(
   'schema','reality-shared-cross-layer-continuity-handoff-v1',
   'shift_id',p_shift_id,'owner_id',v_owner,
   'continuity_root_id',v_root,'continuity_head_sha256',v_head,
   'frozen_shift_scope_sha256',v_scope,'revision',v_revision,
   'obligations',v_items,'unverified_handoffs',v_mismatches,
   'first_signal_anchor_verified',true,
   'verified_evidence_event_count',v_verification_count,
   'shift_scope_authority_event_present',true,
   'worldline_parent_links_verified',true);
 v_fingerprint:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(v_observation::text,'UTF8')),'hex');
 RETURN v_observation||pg_catalog.jsonb_build_object(
  'status',CASE WHEN v_mismatches>0 THEN
    'FINAL_LOOP_SHARED_CONTINUITY_HANDOFF_PROOF_GAP'
    ELSE 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED' END,
  'handoff_observation_sha256',v_fingerprint,
  'same_state_same_digest_until_receipt_changes',true,
  'digest_is_not_independent_factual_proof',true,
  'read_only',true,'no_new_executable_authority',true,
  'transition_committed',false,'executor_invoked',false,
  'execution_authorized',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false);
END $function$;

REVOKE ALL ON FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(uuid),public.reality_read_final_loop_shared_continuity_guard_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(uuid),public.reality_read_final_loop_shared_continuity_guard_v1(uuid) TO service_role;
