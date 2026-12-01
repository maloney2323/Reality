-- Connector qualification is evidence only. Reuse the canonical source
-- graph and exact shift-worldline WORK record; a separate accepted goal
-- by itself is not proof of linkage to the current shift.
BEGIN;
CREATE OR REPLACE FUNCTION reality_internal.read_connector_continuity_qualification_v1(
 p_owner uuid,p_shift uuid,p_root uuid,p_head text,p_revision bigint,p_job jsonb
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE witness jsonb; w jsonb; p record; ev record; scope jsonb; binding jsonb;
 action text; source text; work text; proof text; n integer; snapshot jsonb;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'CONNECTOR_CONTINUITY_SERVICE_ONLY'; END IF;
 source:=p_job->>'source_ref';work:=p_job->>'original_work_id';proof:=p_job->>'source_proof_sha256';
 IF p_owner IS NULL OR p_shift IS NULL OR p_root IS NULL OR p_head IS NULL
 OR p_head!~'^sha256:[a-f0-9]{64}$' OR p_revision IS NULL OR p_revision<1
 OR p_job->>'original_kind' IS DISTINCT FROM 'REAL_REGISTERED_BUSINESS_ORIGINAL'
 OR p_job->>'independent_source_proof_verified' IS DISTINCT FROM 'true'
 OR coalesce(p_job->>'source_step_index','')!~'^[2-5]$' THEN RETURN NULL; END IF;
 witness:=reality_internal.read_final_loop_connector_source_witness_v1(p_owner,p_shift,source,(p_job->>'source_step_index')::int);
 w:=witness->'source_witness';
 IF witness->>'status' IS DISTINCT FROM 'EXACT_CONNECTOR_ORIGINAL_SOURCE_OBSERVED'
 OR witness->>'original_work_id' IS DISTINCT FROM work
 OR witness->>'source_proof_sha256' IS DISTINCT FROM proof
 OR proof IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w::text,'UTF8')),'hex')
 THEN RETURN NULL; END IF;
 -- Require the original's independently established shift linkage, not
 -- merely a verified goal elsewhere or a model-generated source string.
 SELECT count(*) INTO n FROM public.universe_events u
 JOIN public.universe_events prior ON prior.event_id=u.parent_event_id
 AND prior.continuity_root_id=u.continuity_root_id AND prior.worldline_id=u.worldline_id
 WHERE u.continuity_root_id=p_root AND u.event_kind='WORK' AND u.epistemic_status='VERIFIED'
 AND u.payload->>'owner_id'=p_owner::text AND u.payload->>'shift_id'=p_shift::text
 AND u.payload->>'original_work_id'=work AND u.payload->>'original_source_ref'=source
 AND u.payload->>'source_proof_sha256'=proof
 AND u.payload->>'acceptance_contract_sha256'=w->>'acceptance_contract_sha256'
 AND u.payload->>'goal_event_id'=w->>'goal_event_id'
 AND u.payload->>'original_job_completed'='false'
 AND u.payload->>'next_external_action_authorized_by_classification'='false'
 AND u.provenance->>'authoritative_source'='service_role_existing_signed_shift'
 AND u.evidence_refs ? proof AND u.evidence_refs ? (w->>'goal_content_sha256')
 AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
 AND u.lineage_hash~'^[a-f0-9]{64}$'
 AND u.provenance->'continuity_spine'->>'prior_lineage_hash'=prior.lineage_hash;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT b.* INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.packet_id::text=w->>'packet_id' AND b.owner_id=p_owner AND b.shift_id=p_shift
 AND b.original_work_id=work AND b.source_ref=source
 AND b.payload_sha256=w->>'payload_sha256' AND b.approval_receipt_sha256=w->>'approval_receipt_sha256';
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Never project a new action over already independently settled work.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_original_independent_final_receipts_v1 f
 WHERE f.owner_id=p_owner AND f.shift_id=p_shift AND f.original_work_id=work AND f.source_ref=source
 AND f.outcome='SUCCEEDED') THEN RETURN NULL; END IF;
 IF p.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY' THEN
  scope:=p.provider_attempt_scope;binding:=p.provider_reservation_binding;
  IF binding->>'schema' IS DISTINCT FROM 'reality-canonical-provider-reservation-v1'
  OR binding->>'continuity_root_id' IS DISTINCT FROM p_root::text
  OR coalesce(binding->>'continuity_revision','')!~'^[1-9][0-9]*$'
  OR (binding->>'continuity_revision')::numeric>p_revision
  OR binding->>'provider_key_sha256' IS DISTINCT FROM w->>'provider_review_key_sha256'
  OR binding->>'payload_sha256' IS DISTINCT FROM p.payload_sha256
  OR scope->>'reservation_receipt_sha256' IS DISTINCT FROM
     'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(binding::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT 1 FROM public.universe_events u
   WHERE u.continuity_root_id=p_root AND u.payload->>'owner_id'=p_owner::text
   AND u.payload->>'shift_id'=p_shift::text AND 'sha256:'||u.lineage_hash=binding->>'continuity_head_sha256')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 a
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=a.worker_run_id
   WHERE a.worker_run_id=p.reserved_worker_run_id AND a.owner_id=p_owner AND a.shift_id=p_shift
   AND a.operating_lane='NORMAL_SIGNED_SHIFT' AND a.worker_lease_id::text=binding->>'publisher_worker_lease_id'
   AND a.release_claim_id::text=binding->>'release_claim_id' AND a.running_release_sha=binding->>'release_sha'
   AND a.release_receipt_sha256=binding->>'release_receipt_sha256')
  THEN RETURN NULL; END IF;
  action:='RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY';
 ELSIF p.authority_state='APPROVED_ONE_USE_NOT_EXECUTED' AND p.provider_attempt_scope IS NULL
 AND p.provider_reservation_binding IS NULL THEN
  action:='QUALIFY_EXACT_PROVIDER_REGISTRATION_AND_DISPATCH_NO_REPLAY';
 ELSE RETURN NULL; END IF;
 snapshot:=pg_catalog.jsonb_build_object(
 'schema','reality-governed-qualifier-connector-proof-v1','owner_id',p_owner,'shift_id',p_shift,
 'original_candidate_work_id',work,'source_ref',source,'source_proof_sha256',proof,
 'source_proof_bound',true,'lineage_packet_found',true,'continuity_root_id',p_root,
 'continuity_head_sha256',p_head,'continuity_revision',p_revision,'provider_review_key_sha256',w->>'provider_review_key_sha256',
 'goal_event_id',w->>'goal_event_id','acceptance_contract_sha256',w->>'acceptance_contract_sha256',
 'packet_id',p.packet_id,'reservation_receipt_sha256',scope->>'reservation_receipt_sha256',
 'next_action',action,'unsatisfied_gates',pg_catalog.jsonb_build_array(
 CASE WHEN scope IS NULL THEN 'EXACT_PROVIDER_REGISTRATION_AND_DISPATCH_REQUIRED' ELSE 'INDEPENDENT_PROVIDER_OUTCOME_REQUIRED' END),
 'claim_created',false,'execution_authorized',false,'owner_approval_granted',false,'warrant_modified',false,
 'original_job_completed',false,'production_changed',false);
 RETURN snapshot;
END $$;
REVOKE ALL ON FUNCTION reality_internal.read_connector_continuity_qualification_v1(uuid,uuid,uuid,text,bigint,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_connector_continuity_qualification_v1(uuid,uuid,uuid,text,bigint,jsonb) TO service_role;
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
 qualifier_ok boolean; has_ci boolean; has_original boolean; has_final boolean;
 has_universe boolean; has_pending_event boolean; has_checkpoint boolean;
 terminal_reconciled boolean;
 v_action text;v_verifier_receipt text;v_qualifier_receipt text;v_gates jsonb;
 v_observation jsonb;v_fingerprint text;v_mismatches integer:=0;

 v_signal_count integer;v_verification_count integer;v_authority_count integer;
 v_broken_links integer;v_worldline_count integer;v_work_event boolean;
 v_work text;v_source text;v_qual_next text;
 v_fenced_count integer;v_observations jsonb;v_observation_count integer;
 connector_snapshot jsonb; connector_digest text; provider_terminal jsonb;
 v_invocation_observation_hash text;v_return_event uuid;v_return_head text;
 v_signal_anchor jsonb;v_original_anchor jsonb;v_item jsonb;v_bound_items jsonb:='[]'::jsonb;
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
   -- Keep the shared shift/root/worldline checks above for every domain.
   -- Connector proof is rederived from current records and matched to the
   -- existing qualifier receipt. No maintenance evidence is substituted.
   IF j->>'original_kind'='REAL_REGISTERED_BUSINESS_ORIGINAL' OR v_source LIKE 'connector:%' THEN
    provider_terminal:=NULL;
    IF pg_catalog.to_regprocedure('reality_internal.read_provider_neutral_original_settlement_v1(uuid,uuid,text)') IS NOT NULL THEN
     provider_terminal:=reality_internal.read_provider_neutral_original_settlement_v1(v_owner,p_shift_id,v_source);
    END IF;
    IF provider_terminal->>'status'='INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK'
     AND provider_terminal#>>'{receipt,original_work_id}'=v_work
     AND provider_terminal#>>'{receipt,source_proof_sha256}'=j->>'source_proof_sha256'
     AND provider_terminal#>>'{receipt,continuity_root_id}'=v_root::text
     AND (provider_terminal#>>'{receipt,prior_revision}')::bigint<v_revision
    THEN
     v_items:=v_items||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'original_work_id',v_work,'source_ref',v_source,'status','INDEPENDENTLY_SETTLED_WITH_UNIVERSE',
      'source_proof_verified',true,'original_work_universe_event_verified',true,'continuity_identity_verified',true,
      'qualifier_digest_verified',true,'qualifier_receipt_sha256',provider_terminal#>>'{receipt,qualifier_receipt_sha256}',
      'next_qualified_action','READ_VERIFIED_PROVIDER_ORIGINAL_SETTLEMENT_NO_REPLAY','unresolved_proof_gates','[]'::jsonb,
      'terminal_ledger_reconciled',true,'internal_maintenance_independent_frozen_ci_verified',false,'canonical_business_original_admitted',true,
      'original_claim_admitted',true,'independent_original_outcome_verified',true,'universe_return_verified',true,'provider_outcome_verified',true,
      'provider_terminal_receipt',provider_terminal,'execution_permitted_by_handoff',false,'executor_authorized_by_observation',false,
      'independent_verification_does_not_grant_owner_authority',true,'independent_child_receipt_readback','[]'::jsonb));
     CONTINUE;
    END IF;
    connector_snapshot:=reality_internal.read_connector_continuity_qualification_v1(
      v_owner,p_shift_id,v_root,v_head,v_revision,j);
    connector_digest:=CASE WHEN connector_snapshot IS NOT NULL THEN 'sha256:'||
      pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(connector_snapshot::text,'UTF8')),'hex') END;
    SELECT r.* INTO q FROM reality_internal.owner_continuity_qualification_routes_v1 r
    WHERE r.owner_id=v_owner AND r.original_work_id=v_work AND r.source_ref=v_source
     AND r.reconciliation_snapshot=connector_snapshot AND r.reconciliation_receipt_sha256=connector_digest
     AND r.reconciliation_next_action=connector_snapshot->>'next_action'
     AND r.reconciliation_checked_at>=pg_catalog.clock_timestamp()-interval '30 minutes';
    qualifier_ok:=FOUND AND connector_snapshot IS NOT NULL;
    IF NOT qualifier_ok THEN v_mismatches:=v_mismatches+1; END IF;
    v_items:=v_items||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
     'original_work_id',v_work,'source_ref',v_source,
     'status',CASE WHEN qualifier_ok THEN 'CONTINUITY_OPEN_PENDING_PROOFS' ELSE 'CONNECTOR_QUALIFIER_CHAIN_UNVERIFIED' END,
     'source_proof_verified',j->>'independent_source_proof_verified'='true',
     'original_work_universe_event_verified',connector_snapshot IS NOT NULL,
     'continuity_identity_verified',true,'qualifier_digest_verified',qualifier_ok,
     'qualifier_receipt_sha256',CASE WHEN qualifier_ok THEN connector_digest END,
     'next_qualified_action',CASE WHEN qualifier_ok THEN connector_snapshot->>'next_action' END,
     'unresolved_proof_gates',CASE WHEN qualifier_ok THEN connector_snapshot->'unsatisfied_gates'
       ELSE '["CONNECTOR_CONTINUITY_OR_QUALIFIER_PROOF_UNVERIFIED"]'::jsonb END,
     'terminal_ledger_reconciled',false,'internal_maintenance_independent_frozen_ci_verified',false,
     'canonical_business_original_admitted',connector_snapshot IS NOT NULL,
     'original_claim_admitted',EXISTS(SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c
       WHERE c.shift_id=p_shift_id AND c.owner_id=v_owner AND c.original_work_id=v_work AND c.source_ref=v_source),
     'independent_original_outcome_verified',false,'universe_return_verified',false,
     'provider_outcome_verified',false,'execution_permitted_by_handoff',false,
     'executor_authorized_by_observation',false,'independent_verification_does_not_grant_owner_authority',true,
     'independent_child_receipt_readback','[]'::jsonb));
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
   qualifier_ok:=FOUND;
   qualifier_ok:=qualifier_ok
    AND q.reconciliation_checked_at>=pg_catalog.clock_timestamp()-interval '30 minutes'
    AND q.reconciliation_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
    AND q.reconciliation_receipt_sha256=
      'sha256:'||pg_catalog.encode(pg_catalog.sha256(
        pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
    AND q.reconciliation_snapshot->>'schema'=
      'reality-governed-qualifier-cross-layer-proof-v1'
    AND q.reconciliation_snapshot->>'source_ref'=v_source
    AND q.reconciliation_snapshot->>'next_action'=q.reconciliation_next_action
    AND q.reconciliation_snapshot->>'source_proof_bound'='true'
    AND q.reconciliation_snapshot->>'lineage_packet_found'='true';
   qualifier_ok:=coalesce(qualifier_ok,false);
   v_action:=CASE WHEN qualifier_ok THEN q.reconciliation_next_action ELSE null END;
   v_qualifier_receipt:=CASE WHEN qualifier_ok THEN q.reconciliation_receipt_sha256 ELSE null END;
   v_gates:=CASE WHEN qualifier_ok THEN
    coalesce(q.reconciliation_snapshot->'unsatisfied_gates','[]'::jsonb)
    ELSE '["QUALIFIER_PROOF_UNVERIFIED"]'::jsonb END;
   SELECT EXISTS(
      SELECT 1 FROM reality_internal.owner_maintenance_independent_case_ci_v1 ci
      JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
       ON m.incident_id=ci.maintenance_id AND m.owner_id=ci.owner_id
        AND m.claimed_shift_id=ci.shift_id AND m.source_ref=ci.source_ref
      WHERE ci.shift_id=p_shift_id AND ci.owner_id=v_owner AND ci.source_ref=v_source
        AND ci.source_epoch_frozen_red_verified=true
        AND ci.code_correction_green_verified=true
        AND ci.original_customer_job_completed=false
        AND ci.artifact_installation_authorized=false
        AND ci.production_changed=false
        AND ci.case_specific_ci_receipt_sha256~'^sha256:[a-f0-9]{64}$'
        AND ci.github_artifact_digest~'^sha256:[a-f0-9]{64}$'
        AND ci.independently_reviewing_worker_run_id IS DISTINCT FROM
          (SELECT c.worker_run_id
           FROM reality_internal.signed_maintenance_executor_claims_v1 c
           WHERE c.maintenance_id=ci.maintenance_id LIMIT 1)
   ) INTO has_ci;
   SELECT ci.case_specific_ci_receipt_sha256 INTO v_verifier_receipt
   FROM reality_internal.owner_maintenance_independent_case_ci_v1 ci
   WHERE has_ci=true AND ci.shift_id=p_shift_id AND ci.owner_id=v_owner
    AND ci.source_ref=v_source AND ci.source_epoch_frozen_red_verified=true
    AND ci.code_correction_green_verified=true
    AND ci.original_customer_job_completed=false
    AND ci.artifact_installation_authorized=false
    AND ci.production_changed=false
   ORDER BY ci.reviewed_at DESC LIMIT 1;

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
   -- A properly settled native parent is independently verified original
   -- work. Never infer original completion from a maintenance diagnostic.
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
     AND reality_internal.has_reconciled_final_loop_terminal_return_v1(
       p_shift_id,v_owner,v_work,v_source,v_root,v_scope,v_revision),false);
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
     'terminal_ledger_reconciled',terminal_reconciled,
     'next_qualified_action',v_action,
     'unresolved_proof_gates',v_gates,
     'internal_maintenance_independent_frozen_ci_verified',has_ci,
     'internal_maintenance_verifier_receipt_sha256',v_verifier_receipt,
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
 -- Project the existing immutable signal anchor, never mint an origin
 -- from a later model, worker, or settlement receipt. This is a diagnostic
 -- extension of the existing guard; missing legacy data stays unknown.
 SELECT pg_catalog.jsonb_build_object(
  'event_id',e.event_id,'worldline_id',e.worldline_id,
  'content_sha256','sha256:'||e.content_hash,
  'lineage_sha256','sha256:'||e.lineage_hash,
  'packet_id',CASE WHEN e.payload->>'packet_id' ~ '^rsp:[a-f0-9]{32}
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
REVOKE ALL ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) TO service_role;

-- The event broker consumes this exact proof of uncertainty. It is not a
-- legacy maintenance suspension, a provider nonexecution receipt, or a claim.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(
 p_owner_id uuid,p_shift_id uuid,p_original_work_id text,p_source_ref text,p_head text,p_revision bigint
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE guard jsonb; ob jsonb; p record; i record; w record; binding jsonb; scope jsonb;
 n integer; evidence jsonb; cause_digest text;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'PROVIDER_INVESTIGATION_READBACK_SERVICE_ONLY'; END IF;
 IF p_owner_id IS NULL OR p_shift_id IS NULL OR p_original_work_id IS NULL
 OR p_original_work_id!~'^work:[a-f0-9]{32}$' OR p_source_ref IS NULL OR p_source_ref NOT LIKE 'connector:%'
 OR p_head IS NULL OR p_head!~'^sha256:[a-f0-9]{64}$' OR p_revision IS NULL OR p_revision<1
 THEN RETURN NULL;END IF;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR guard->>'owner_id' IS DISTINCT FROM p_owner_id::text OR guard->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR guard->>'continuity_head_sha256' IS DISTINCT FROM p_head OR guard->>'revision' IS DISTINCT FROM p_revision::text
 OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(guard->'obligations') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF ob->>'source_proof_verified' IS DISTINCT FROM 'true' OR ob->>'continuity_identity_verified' IS DISTINCT FROM 'true'
 OR ob->>'original_work_universe_event_verified' IS DISTINCT FROM 'true'
 OR ob->>'canonical_business_original_admitted' IS DISTINCT FROM 'true'
 OR ob->>'qualifier_digest_verified' IS DISTINCT FROM 'true'
 OR coalesce(ob->>'qualifier_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR ob->>'next_qualified_action' IS DISTINCT FROM 'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
 OR ob->>'independent_original_outcome_verified' IS DISTINCT FROM 'false'
 OR ob->>'execution_permitted_by_handoff' IS DISTINCT FROM 'false'
 OR ob->>'terminal_ledger_reconciled' IS DISTINCT FROM 'false'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref
 AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND b.provider_attempt_scope IS NOT NULL AND b.provider_reservation_binding IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 binding:=p.provider_reservation_binding;scope:=p.provider_attempt_scope;
 SELECT * INTO w FROM reality_internal.signed_worker_actual_runs_v1 r
 WHERE r.run_id=p.reserved_worker_run_id AND r.status IN ('FAILED','COMPLETED') AND r.finished_at IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
 WHERE l.claim_id::text=binding->>'publisher_worker_lease_id' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED';
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.phase='DETECTED' AND inc.investigation_attempts=0
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
 AND inc.source_evidence->'provider_scope'=scope AND inc.source_evidence->'provider_reservation_binding'=binding
 AND inc.source_evidence->>'owner_id'=p_owner_id::text AND inc.source_evidence->>'shift_id'=p_shift_id::text
 AND inc.source_evidence->>'original_work_id'=p_original_work_id AND inc.source_evidence->>'source_ref'=p_source_ref
 AND inc.source_evidence->>'packet_id'=p.packet_id::text
 AND inc.source_evidence->>'publisher_worker_run_id'=w.run_id::text
 AND inc.source_evidence->>'publisher_terminal_status'=w.status
 AND inc.source_evidence->'publisher_finished_at'=pg_catalog.to_jsonb(w.finished_at)
 AND inc.source_evidence->'publisher_interruption_evidence'=coalesce(w.interrupted_evidence_failure_v1,'null'::jsonb)
 AND inc.source_evidence->>'provider_state'='RESERVED_OUTCOME_UNRESOLVED'
 AND inc.source_evidence->>'provider_outcome_verified'='false'
 AND inc.source_evidence->>'provider_nonexecution_verified'='false'
 AND inc.source_evidence->>'execution_authorized'='false'
 AND inc.source_evidence->>'replay_authorized'='false'
 AND inc.source_evidence->>'new_attempt_authorized'='false'
 AND inc.source_evidence->>'original_job_completed'='false'
 AND inc.source_evidence->>'production_changed'='false'
 AND inc.repair_executed IS FALSE AND inc.installation_authorized IS FALSE AND inc.production_changed IS FALSE
 AND inc.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(inc.source_evidence::text,'UTF8')),'hex')
 AND inc.evidence_key=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 'reserved-provider-outcome|'||p.packet_id::text||'|'||(scope->>'reservation_receipt_sha256'),'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r
 WHERE r.incident_id=i.incident_id) THEN RETURN NULL; END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-reserved-provider-investigation-proof-v1',
 'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',p_original_work_id,'source_ref',p_source_ref,
 'continuity_root_id',guard->>'continuity_root_id','continuity_head_sha256',p_head,'continuity_revision',p_revision,
 'qualifier_receipt_sha256',ob->>'qualifier_receipt_sha256','incident_id',i.incident_id,'incident_evidence_sha256',i.evidence_sha256,
 'packet_id',p.packet_id,'provider_scope',scope,'provider_key_sha256',binding->>'provider_key_sha256',
 'publisher_worker_run_id',w.run_id,'publisher_worker_lease_id',binding->>'publisher_worker_lease_id',
 'publisher_terminal_status',w.status,'publisher_release_receipt_sha256',binding->>'release_receipt_sha256',
 'publisher_release_sha',binding->>'release_sha',
 'provider_state','RESERVED_OUTCOME_UNRESOLVED','unresolved_proof_gates',ob->'unresolved_proof_gates',
 'next_action','RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY','investigation_only',true,'read_only',true,
 'provider_outcome_verified',false,'provider_nonexecution_verified',false,'execution_authorized',false,
 'replay_authorized',false,'new_attempt_authorized',false,'original_job_completed',false,
 'installation_authorized',false,'production_changed',false);
 cause_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 RETURN evidence||pg_catalog.jsonb_build_object('status','EXACT_RESERVED_PROVIDER_INVESTIGATION_EVIDENCE_VERIFIED','receipt_sha256',cause_digest);
END $$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) TO service_role;
COMMIT;
 THEN e.payload->>'packet_id' END,
  'raw_content_digest',CASE WHEN e.payload->>'raw_content_digest' ~ '^sha256:[a-f0-9]{64}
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
REVOKE ALL ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) TO service_role;

-- The event broker consumes this exact proof of uncertainty. It is not a
-- legacy maintenance suspension, a provider nonexecution receipt, or a claim.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(
 p_owner_id uuid,p_shift_id uuid,p_original_work_id text,p_source_ref text,p_head text,p_revision bigint
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE guard jsonb; ob jsonb; p record; i record; w record; binding jsonb; scope jsonb;
 n integer; evidence jsonb; cause_digest text;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'PROVIDER_INVESTIGATION_READBACK_SERVICE_ONLY'; END IF;
 IF p_owner_id IS NULL OR p_shift_id IS NULL OR p_original_work_id IS NULL
 OR p_original_work_id!~'^work:[a-f0-9]{32}$' OR p_source_ref IS NULL OR p_source_ref NOT LIKE 'connector:%'
 OR p_head IS NULL OR p_head!~'^sha256:[a-f0-9]{64}$' OR p_revision IS NULL OR p_revision<1
 THEN RETURN NULL;END IF;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR guard->>'owner_id' IS DISTINCT FROM p_owner_id::text OR guard->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR guard->>'continuity_head_sha256' IS DISTINCT FROM p_head OR guard->>'revision' IS DISTINCT FROM p_revision::text
 OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(guard->'obligations') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF ob->>'source_proof_verified' IS DISTINCT FROM 'true' OR ob->>'continuity_identity_verified' IS DISTINCT FROM 'true'
 OR ob->>'original_work_universe_event_verified' IS DISTINCT FROM 'true'
 OR ob->>'canonical_business_original_admitted' IS DISTINCT FROM 'true'
 OR ob->>'qualifier_digest_verified' IS DISTINCT FROM 'true'
 OR coalesce(ob->>'qualifier_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR ob->>'next_qualified_action' IS DISTINCT FROM 'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
 OR ob->>'independent_original_outcome_verified' IS DISTINCT FROM 'false'
 OR ob->>'execution_permitted_by_handoff' IS DISTINCT FROM 'false'
 OR ob->>'terminal_ledger_reconciled' IS DISTINCT FROM 'false'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref
 AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND b.provider_attempt_scope IS NOT NULL AND b.provider_reservation_binding IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 binding:=p.provider_reservation_binding;scope:=p.provider_attempt_scope;
 SELECT * INTO w FROM reality_internal.signed_worker_actual_runs_v1 r
 WHERE r.run_id=p.reserved_worker_run_id AND r.status IN ('FAILED','COMPLETED') AND r.finished_at IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
 WHERE l.claim_id::text=binding->>'publisher_worker_lease_id' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED';
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.phase='DETECTED' AND inc.investigation_attempts=0
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
 AND inc.source_evidence->'provider_scope'=scope AND inc.source_evidence->'provider_reservation_binding'=binding
 AND inc.source_evidence->>'owner_id'=p_owner_id::text AND inc.source_evidence->>'shift_id'=p_shift_id::text
 AND inc.source_evidence->>'original_work_id'=p_original_work_id AND inc.source_evidence->>'source_ref'=p_source_ref
 AND inc.source_evidence->>'packet_id'=p.packet_id::text
 AND inc.source_evidence->>'publisher_worker_run_id'=w.run_id::text
 AND inc.source_evidence->>'publisher_terminal_status'=w.status
 AND inc.source_evidence->'publisher_finished_at'=pg_catalog.to_jsonb(w.finished_at)
 AND inc.source_evidence->'publisher_interruption_evidence'=coalesce(w.interrupted_evidence_failure_v1,'null'::jsonb)
 AND inc.source_evidence->>'provider_state'='RESERVED_OUTCOME_UNRESOLVED'
 AND inc.source_evidence->>'provider_outcome_verified'='false'
 AND inc.source_evidence->>'provider_nonexecution_verified'='false'
 AND inc.source_evidence->>'execution_authorized'='false'
 AND inc.source_evidence->>'replay_authorized'='false'
 AND inc.source_evidence->>'new_attempt_authorized'='false'
 AND inc.source_evidence->>'original_job_completed'='false'
 AND inc.source_evidence->>'production_changed'='false'
 AND inc.repair_executed IS FALSE AND inc.installation_authorized IS FALSE AND inc.production_changed IS FALSE
 AND inc.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(inc.source_evidence::text,'UTF8')),'hex')
 AND inc.evidence_key=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 'reserved-provider-outcome|'||p.packet_id::text||'|'||(scope->>'reservation_receipt_sha256'),'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r
 WHERE r.incident_id=i.incident_id) THEN RETURN NULL; END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-reserved-provider-investigation-proof-v1',
 'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',p_original_work_id,'source_ref',p_source_ref,
 'continuity_root_id',guard->>'continuity_root_id','continuity_head_sha256',p_head,'continuity_revision',p_revision,
 'qualifier_receipt_sha256',ob->>'qualifier_receipt_sha256','incident_id',i.incident_id,'incident_evidence_sha256',i.evidence_sha256,
 'packet_id',p.packet_id,'provider_scope',scope,'provider_key_sha256',binding->>'provider_key_sha256',
 'publisher_worker_run_id',w.run_id,'publisher_worker_lease_id',binding->>'publisher_worker_lease_id',
 'publisher_terminal_status',w.status,'publisher_release_receipt_sha256',binding->>'release_receipt_sha256',
 'publisher_release_sha',binding->>'release_sha',
 'provider_state','RESERVED_OUTCOME_UNRESOLVED','unresolved_proof_gates',ob->'unresolved_proof_gates',
 'next_action','RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY','investigation_only',true,'read_only',true,
 'provider_outcome_verified',false,'provider_nonexecution_verified',false,'execution_authorized',false,
 'replay_authorized',false,'new_attempt_authorized',false,'original_job_completed',false,
 'installation_authorized',false,'production_changed',false);
 cause_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 RETURN evidence||pg_catalog.jsonb_build_object('status','EXACT_RESERVED_PROVIDER_INVESTIGATION_EVIDENCE_VERIFIED','receipt_sha256',cause_digest);
END $$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) TO service_role;
COMMIT;
 THEN e.payload->>'raw_content_digest' END)
 INTO v_signal_anchor FROM public.universe_events e
 WHERE e.continuity_root_id=v_root AND e.event_kind='RAW_SIGNAL'
  AND e.parent_event_id IS NULL AND e.epistemic_status='OBSERVED'
  AND e.payload->>'owner_id'=v_owner::text AND e.payload->>'shift_id'=p_shift_id::text
  AND e.lineage_hash~'^[a-f0-9]{64}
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
REVOKE ALL ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) TO service_role;

-- The event broker consumes this exact proof of uncertainty. It is not a
-- legacy maintenance suspension, a provider nonexecution receipt, or a claim.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(
 p_owner_id uuid,p_shift_id uuid,p_original_work_id text,p_source_ref text,p_head text,p_revision bigint
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE guard jsonb; ob jsonb; p record; i record; w record; binding jsonb; scope jsonb;
 n integer; evidence jsonb; cause_digest text;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'PROVIDER_INVESTIGATION_READBACK_SERVICE_ONLY'; END IF;
 IF p_owner_id IS NULL OR p_shift_id IS NULL OR p_original_work_id IS NULL
 OR p_original_work_id!~'^work:[a-f0-9]{32}$' OR p_source_ref IS NULL OR p_source_ref NOT LIKE 'connector:%'
 OR p_head IS NULL OR p_head!~'^sha256:[a-f0-9]{64}$' OR p_revision IS NULL OR p_revision<1
 THEN RETURN NULL;END IF;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR guard->>'owner_id' IS DISTINCT FROM p_owner_id::text OR guard->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR guard->>'continuity_head_sha256' IS DISTINCT FROM p_head OR guard->>'revision' IS DISTINCT FROM p_revision::text
 OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(guard->'obligations') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF ob->>'source_proof_verified' IS DISTINCT FROM 'true' OR ob->>'continuity_identity_verified' IS DISTINCT FROM 'true'
 OR ob->>'original_work_universe_event_verified' IS DISTINCT FROM 'true'
 OR ob->>'canonical_business_original_admitted' IS DISTINCT FROM 'true'
 OR ob->>'qualifier_digest_verified' IS DISTINCT FROM 'true'
 OR coalesce(ob->>'qualifier_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR ob->>'next_qualified_action' IS DISTINCT FROM 'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
 OR ob->>'independent_original_outcome_verified' IS DISTINCT FROM 'false'
 OR ob->>'execution_permitted_by_handoff' IS DISTINCT FROM 'false'
 OR ob->>'terminal_ledger_reconciled' IS DISTINCT FROM 'false'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref
 AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND b.provider_attempt_scope IS NOT NULL AND b.provider_reservation_binding IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 binding:=p.provider_reservation_binding;scope:=p.provider_attempt_scope;
 SELECT * INTO w FROM reality_internal.signed_worker_actual_runs_v1 r
 WHERE r.run_id=p.reserved_worker_run_id AND r.status IN ('FAILED','COMPLETED') AND r.finished_at IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
 WHERE l.claim_id::text=binding->>'publisher_worker_lease_id' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED';
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.phase='DETECTED' AND inc.investigation_attempts=0
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
 AND inc.source_evidence->'provider_scope'=scope AND inc.source_evidence->'provider_reservation_binding'=binding
 AND inc.source_evidence->>'owner_id'=p_owner_id::text AND inc.source_evidence->>'shift_id'=p_shift_id::text
 AND inc.source_evidence->>'original_work_id'=p_original_work_id AND inc.source_evidence->>'source_ref'=p_source_ref
 AND inc.source_evidence->>'packet_id'=p.packet_id::text
 AND inc.source_evidence->>'publisher_worker_run_id'=w.run_id::text
 AND inc.source_evidence->>'publisher_terminal_status'=w.status
 AND inc.source_evidence->'publisher_finished_at'=pg_catalog.to_jsonb(w.finished_at)
 AND inc.source_evidence->'publisher_interruption_evidence'=coalesce(w.interrupted_evidence_failure_v1,'null'::jsonb)
 AND inc.source_evidence->>'provider_state'='RESERVED_OUTCOME_UNRESOLVED'
 AND inc.source_evidence->>'provider_outcome_verified'='false'
 AND inc.source_evidence->>'provider_nonexecution_verified'='false'
 AND inc.source_evidence->>'execution_authorized'='false'
 AND inc.source_evidence->>'replay_authorized'='false'
 AND inc.source_evidence->>'new_attempt_authorized'='false'
 AND inc.source_evidence->>'original_job_completed'='false'
 AND inc.source_evidence->>'production_changed'='false'
 AND inc.repair_executed IS FALSE AND inc.installation_authorized IS FALSE AND inc.production_changed IS FALSE
 AND inc.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(inc.source_evidence::text,'UTF8')),'hex')
 AND inc.evidence_key=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 'reserved-provider-outcome|'||p.packet_id::text||'|'||(scope->>'reservation_receipt_sha256'),'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r
 WHERE r.incident_id=i.incident_id) THEN RETURN NULL; END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-reserved-provider-investigation-proof-v1',
 'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',p_original_work_id,'source_ref',p_source_ref,
 'continuity_root_id',guard->>'continuity_root_id','continuity_head_sha256',p_head,'continuity_revision',p_revision,
 'qualifier_receipt_sha256',ob->>'qualifier_receipt_sha256','incident_id',i.incident_id,'incident_evidence_sha256',i.evidence_sha256,
 'packet_id',p.packet_id,'provider_scope',scope,'provider_key_sha256',binding->>'provider_key_sha256',
 'publisher_worker_run_id',w.run_id,'publisher_worker_lease_id',binding->>'publisher_worker_lease_id',
 'publisher_terminal_status',w.status,'publisher_release_receipt_sha256',binding->>'release_receipt_sha256',
 'publisher_release_sha',binding->>'release_sha',
 'provider_state','RESERVED_OUTCOME_UNRESOLVED','unresolved_proof_gates',ob->'unresolved_proof_gates',
 'next_action','RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY','investigation_only',true,'read_only',true,
 'provider_outcome_verified',false,'provider_nonexecution_verified',false,'execution_authorized',false,
 'replay_authorized',false,'new_attempt_authorized',false,'original_job_completed',false,
 'installation_authorized',false,'production_changed',false);
 cause_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 RETURN evidence||pg_catalog.jsonb_build_object('status','EXACT_RESERVED_PROVIDER_INVESTIGATION_EVIDENCE_VERIFIED','receipt_sha256',cause_digest);
END $$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) TO service_role;
COMMIT;

  AND e.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(e.payload),'UTF8')),'hex');
 FOR v_item IN SELECT value FROM pg_catalog.jsonb_array_elements(v_items) LOOP
  v_original_anchor:=NULL;
  SELECT value INTO j FROM pg_catalog.jsonb_array_elements(p->'jobs')
   WHERE value->>'source_ref'=v_item->>'source_ref';
  IF v_signal_anchor IS NOT NULL AND v_item->>'original_work_id' IS NOT NULL
   AND v_item->>'qualifier_digest_verified'='true'
   AND j->>'independent_source_proof_verified'='true'
   AND j->>'source_proof_sha256'~'^sha256:[a-f0-9]{64}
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
REVOKE ALL ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) TO service_role;

-- The event broker consumes this exact proof of uncertainty. It is not a
-- legacy maintenance suspension, a provider nonexecution receipt, or a claim.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(
 p_owner_id uuid,p_shift_id uuid,p_original_work_id text,p_source_ref text,p_head text,p_revision bigint
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE guard jsonb; ob jsonb; p record; i record; w record; binding jsonb; scope jsonb;
 n integer; evidence jsonb; cause_digest text;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'PROVIDER_INVESTIGATION_READBACK_SERVICE_ONLY'; END IF;
 IF p_owner_id IS NULL OR p_shift_id IS NULL OR p_original_work_id IS NULL
 OR p_original_work_id!~'^work:[a-f0-9]{32}$' OR p_source_ref IS NULL OR p_source_ref NOT LIKE 'connector:%'
 OR p_head IS NULL OR p_head!~'^sha256:[a-f0-9]{64}$' OR p_revision IS NULL OR p_revision<1
 THEN RETURN NULL;END IF;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR guard->>'owner_id' IS DISTINCT FROM p_owner_id::text OR guard->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR guard->>'continuity_head_sha256' IS DISTINCT FROM p_head OR guard->>'revision' IS DISTINCT FROM p_revision::text
 OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(guard->'obligations') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF ob->>'source_proof_verified' IS DISTINCT FROM 'true' OR ob->>'continuity_identity_verified' IS DISTINCT FROM 'true'
 OR ob->>'original_work_universe_event_verified' IS DISTINCT FROM 'true'
 OR ob->>'canonical_business_original_admitted' IS DISTINCT FROM 'true'
 OR ob->>'qualifier_digest_verified' IS DISTINCT FROM 'true'
 OR coalesce(ob->>'qualifier_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR ob->>'next_qualified_action' IS DISTINCT FROM 'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
 OR ob->>'independent_original_outcome_verified' IS DISTINCT FROM 'false'
 OR ob->>'execution_permitted_by_handoff' IS DISTINCT FROM 'false'
 OR ob->>'terminal_ledger_reconciled' IS DISTINCT FROM 'false'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref
 AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND b.provider_attempt_scope IS NOT NULL AND b.provider_reservation_binding IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 binding:=p.provider_reservation_binding;scope:=p.provider_attempt_scope;
 SELECT * INTO w FROM reality_internal.signed_worker_actual_runs_v1 r
 WHERE r.run_id=p.reserved_worker_run_id AND r.status IN ('FAILED','COMPLETED') AND r.finished_at IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
 WHERE l.claim_id::text=binding->>'publisher_worker_lease_id' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED';
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.phase='DETECTED' AND inc.investigation_attempts=0
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
 AND inc.source_evidence->'provider_scope'=scope AND inc.source_evidence->'provider_reservation_binding'=binding
 AND inc.source_evidence->>'owner_id'=p_owner_id::text AND inc.source_evidence->>'shift_id'=p_shift_id::text
 AND inc.source_evidence->>'original_work_id'=p_original_work_id AND inc.source_evidence->>'source_ref'=p_source_ref
 AND inc.source_evidence->>'packet_id'=p.packet_id::text
 AND inc.source_evidence->>'publisher_worker_run_id'=w.run_id::text
 AND inc.source_evidence->>'publisher_terminal_status'=w.status
 AND inc.source_evidence->'publisher_finished_at'=pg_catalog.to_jsonb(w.finished_at)
 AND inc.source_evidence->'publisher_interruption_evidence'=coalesce(w.interrupted_evidence_failure_v1,'null'::jsonb)
 AND inc.source_evidence->>'provider_state'='RESERVED_OUTCOME_UNRESOLVED'
 AND inc.source_evidence->>'provider_outcome_verified'='false'
 AND inc.source_evidence->>'provider_nonexecution_verified'='false'
 AND inc.source_evidence->>'execution_authorized'='false'
 AND inc.source_evidence->>'replay_authorized'='false'
 AND inc.source_evidence->>'new_attempt_authorized'='false'
 AND inc.source_evidence->>'original_job_completed'='false'
 AND inc.source_evidence->>'production_changed'='false'
 AND inc.repair_executed IS FALSE AND inc.installation_authorized IS FALSE AND inc.production_changed IS FALSE
 AND inc.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(inc.source_evidence::text,'UTF8')),'hex')
 AND inc.evidence_key=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 'reserved-provider-outcome|'||p.packet_id::text||'|'||(scope->>'reservation_receipt_sha256'),'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r
 WHERE r.incident_id=i.incident_id) THEN RETURN NULL; END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-reserved-provider-investigation-proof-v1',
 'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',p_original_work_id,'source_ref',p_source_ref,
 'continuity_root_id',guard->>'continuity_root_id','continuity_head_sha256',p_head,'continuity_revision',p_revision,
 'qualifier_receipt_sha256',ob->>'qualifier_receipt_sha256','incident_id',i.incident_id,'incident_evidence_sha256',i.evidence_sha256,
 'packet_id',p.packet_id,'provider_scope',scope,'provider_key_sha256',binding->>'provider_key_sha256',
 'publisher_worker_run_id',w.run_id,'publisher_worker_lease_id',binding->>'publisher_worker_lease_id',
 'publisher_terminal_status',w.status,'publisher_release_receipt_sha256',binding->>'release_receipt_sha256',
 'publisher_release_sha',binding->>'release_sha',
 'provider_state','RESERVED_OUTCOME_UNRESOLVED','unresolved_proof_gates',ob->'unresolved_proof_gates',
 'next_action','RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY','investigation_only',true,'read_only',true,
 'provider_outcome_verified',false,'provider_nonexecution_verified',false,'execution_authorized',false,
 'replay_authorized',false,'new_attempt_authorized',false,'original_job_completed',false,
 'installation_authorized',false,'production_changed',false);
 cause_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 RETURN evidence||pg_catalog.jsonb_build_object('status','EXACT_RESERVED_PROVIDER_INVESTIGATION_EVIDENCE_VERIFIED','receipt_sha256',cause_digest);
END $$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) TO service_role;
COMMIT;

  THEN
   -- An original WORK event is a separate anchor from the shift's first
   -- signal. Require a unique, source-bound, parent-linked existing record.
   SELECT CASE WHEN count(*)=1 THEN (pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'event_id',e.event_id,'content_sha256','sha256:'||e.content_hash,
    'lineage_sha256','sha256:'||e.lineage_hash,
    'assertion_time',e.assertion_time,
    'source_proof_sha256',j->>'source_proof_sha256',
    'goal_event_id',e.payload->>'goal_event_id',
    'acceptance_contract_sha256',e.payload->>'acceptance_contract_sha256')))->0 END
   INTO v_original_anchor FROM public.universe_events e
   JOIN public.universe_events prior ON prior.event_id=e.parent_event_id
    AND prior.continuity_root_id=e.continuity_root_id AND prior.worldline_id=e.worldline_id
   WHERE e.continuity_root_id=v_root AND e.worldline_id::text=v_signal_anchor->>'worldline_id'
    AND e.event_kind='WORK' AND e.epistemic_status='VERIFIED'
    AND e.payload->>'owner_id'=v_owner::text AND e.payload->>'shift_id'=p_shift_id::text
    AND e.payload->>'original_work_id'=v_item->>'original_work_id'
    AND e.payload->>'original_source_ref'=v_item->>'source_ref'
    AND e.payload->>'source_proof_sha256'=j->>'source_proof_sha256'
    AND e.evidence_refs ? (j->>'source_proof_sha256')
    AND e.payload->>'original_job_completed'='false'
    AND e.payload->>'next_external_action_authorized_by_classification'='false'
    AND e.provenance->>'authoritative_source'='service_role_existing_signed_shift'
    AND e.provenance->'continuity_spine'->>'prior_lineage_hash'=prior.lineage_hash
    AND e.lineage_hash~'^[a-f0-9]{64}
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
REVOKE ALL ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) TO service_role;

-- The event broker consumes this exact proof of uncertainty. It is not a
-- legacy maintenance suspension, a provider nonexecution receipt, or a claim.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(
 p_owner_id uuid,p_shift_id uuid,p_original_work_id text,p_source_ref text,p_head text,p_revision bigint
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE guard jsonb; ob jsonb; p record; i record; w record; binding jsonb; scope jsonb;
 n integer; evidence jsonb; cause_digest text;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'PROVIDER_INVESTIGATION_READBACK_SERVICE_ONLY'; END IF;
 IF p_owner_id IS NULL OR p_shift_id IS NULL OR p_original_work_id IS NULL
 OR p_original_work_id!~'^work:[a-f0-9]{32}$' OR p_source_ref IS NULL OR p_source_ref NOT LIKE 'connector:%'
 OR p_head IS NULL OR p_head!~'^sha256:[a-f0-9]{64}$' OR p_revision IS NULL OR p_revision<1
 THEN RETURN NULL;END IF;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR guard->>'owner_id' IS DISTINCT FROM p_owner_id::text OR guard->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR guard->>'continuity_head_sha256' IS DISTINCT FROM p_head OR guard->>'revision' IS DISTINCT FROM p_revision::text
 OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(guard->'obligations') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF ob->>'source_proof_verified' IS DISTINCT FROM 'true' OR ob->>'continuity_identity_verified' IS DISTINCT FROM 'true'
 OR ob->>'original_work_universe_event_verified' IS DISTINCT FROM 'true'
 OR ob->>'canonical_business_original_admitted' IS DISTINCT FROM 'true'
 OR ob->>'qualifier_digest_verified' IS DISTINCT FROM 'true'
 OR coalesce(ob->>'qualifier_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR ob->>'next_qualified_action' IS DISTINCT FROM 'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
 OR ob->>'independent_original_outcome_verified' IS DISTINCT FROM 'false'
 OR ob->>'execution_permitted_by_handoff' IS DISTINCT FROM 'false'
 OR ob->>'terminal_ledger_reconciled' IS DISTINCT FROM 'false'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref
 AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND b.provider_attempt_scope IS NOT NULL AND b.provider_reservation_binding IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 binding:=p.provider_reservation_binding;scope:=p.provider_attempt_scope;
 SELECT * INTO w FROM reality_internal.signed_worker_actual_runs_v1 r
 WHERE r.run_id=p.reserved_worker_run_id AND r.status IN ('FAILED','COMPLETED') AND r.finished_at IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
 WHERE l.claim_id::text=binding->>'publisher_worker_lease_id' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED';
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.phase='DETECTED' AND inc.investigation_attempts=0
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
 AND inc.source_evidence->'provider_scope'=scope AND inc.source_evidence->'provider_reservation_binding'=binding
 AND inc.source_evidence->>'owner_id'=p_owner_id::text AND inc.source_evidence->>'shift_id'=p_shift_id::text
 AND inc.source_evidence->>'original_work_id'=p_original_work_id AND inc.source_evidence->>'source_ref'=p_source_ref
 AND inc.source_evidence->>'packet_id'=p.packet_id::text
 AND inc.source_evidence->>'publisher_worker_run_id'=w.run_id::text
 AND inc.source_evidence->>'publisher_terminal_status'=w.status
 AND inc.source_evidence->'publisher_finished_at'=pg_catalog.to_jsonb(w.finished_at)
 AND inc.source_evidence->'publisher_interruption_evidence'=coalesce(w.interrupted_evidence_failure_v1,'null'::jsonb)
 AND inc.source_evidence->>'provider_state'='RESERVED_OUTCOME_UNRESOLVED'
 AND inc.source_evidence->>'provider_outcome_verified'='false'
 AND inc.source_evidence->>'provider_nonexecution_verified'='false'
 AND inc.source_evidence->>'execution_authorized'='false'
 AND inc.source_evidence->>'replay_authorized'='false'
 AND inc.source_evidence->>'new_attempt_authorized'='false'
 AND inc.source_evidence->>'original_job_completed'='false'
 AND inc.source_evidence->>'production_changed'='false'
 AND inc.repair_executed IS FALSE AND inc.installation_authorized IS FALSE AND inc.production_changed IS FALSE
 AND inc.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(inc.source_evidence::text,'UTF8')),'hex')
 AND inc.evidence_key=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 'reserved-provider-outcome|'||p.packet_id::text||'|'||(scope->>'reservation_receipt_sha256'),'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r
 WHERE r.incident_id=i.incident_id) THEN RETURN NULL; END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-reserved-provider-investigation-proof-v1',
 'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',p_original_work_id,'source_ref',p_source_ref,
 'continuity_root_id',guard->>'continuity_root_id','continuity_head_sha256',p_head,'continuity_revision',p_revision,
 'qualifier_receipt_sha256',ob->>'qualifier_receipt_sha256','incident_id',i.incident_id,'incident_evidence_sha256',i.evidence_sha256,
 'packet_id',p.packet_id,'provider_scope',scope,'provider_key_sha256',binding->>'provider_key_sha256',
 'publisher_worker_run_id',w.run_id,'publisher_worker_lease_id',binding->>'publisher_worker_lease_id',
 'publisher_terminal_status',w.status,'publisher_release_receipt_sha256',binding->>'release_receipt_sha256',
 'publisher_release_sha',binding->>'release_sha',
 'provider_state','RESERVED_OUTCOME_UNRESOLVED','unresolved_proof_gates',ob->'unresolved_proof_gates',
 'next_action','RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY','investigation_only',true,'read_only',true,
 'provider_outcome_verified',false,'provider_nonexecution_verified',false,'execution_authorized',false,
 'replay_authorized',false,'new_attempt_authorized',false,'original_job_completed',false,
 'installation_authorized',false,'production_changed',false);
 cause_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 RETURN evidence||pg_catalog.jsonb_build_object('status','EXACT_RESERVED_PROVIDER_INVESTIGATION_EVIDENCE_VERIFIED','receipt_sha256',cause_digest);
END $$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) TO service_role;
COMMIT;

    AND e.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(e.payload),'UTF8')),'hex');
  END IF;
  v_bound_items:=v_bound_items||pg_catalog.jsonb_build_array(v_item||pg_catalog.jsonb_build_object(
   'original_signal_anchor',v_original_anchor));
 END LOOP;
 v_items:=v_bound_items;
 v_observation:=pg_catalog.jsonb_build_object(
   'schema','reality-shared-cross-layer-continuity-handoff-v1',
   'shift_signal_anchor',v_signal_anchor,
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
REVOKE ALL ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) TO service_role;

-- The event broker consumes this exact proof of uncertainty. It is not a
-- legacy maintenance suspension, a provider nonexecution receipt, or a claim.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(
 p_owner_id uuid,p_shift_id uuid,p_original_work_id text,p_source_ref text,p_head text,p_revision bigint
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE guard jsonb; ob jsonb; p record; i record; w record; binding jsonb; scope jsonb;
 n integer; evidence jsonb; cause_digest text;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'PROVIDER_INVESTIGATION_READBACK_SERVICE_ONLY'; END IF;
 IF p_owner_id IS NULL OR p_shift_id IS NULL OR p_original_work_id IS NULL
 OR p_original_work_id!~'^work:[a-f0-9]{32}$' OR p_source_ref IS NULL OR p_source_ref NOT LIKE 'connector:%'
 OR p_head IS NULL OR p_head!~'^sha256:[a-f0-9]{64}$' OR p_revision IS NULL OR p_revision<1
 THEN RETURN NULL;END IF;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR guard->>'owner_id' IS DISTINCT FROM p_owner_id::text OR guard->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR guard->>'continuity_head_sha256' IS DISTINCT FROM p_head OR guard->>'revision' IS DISTINCT FROM p_revision::text
 OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(guard->'obligations') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
 WHERE x->>'original_work_id'=p_original_work_id AND x->>'source_ref'=p_source_ref;
 IF ob->>'source_proof_verified' IS DISTINCT FROM 'true' OR ob->>'continuity_identity_verified' IS DISTINCT FROM 'true'
 OR ob->>'original_work_universe_event_verified' IS DISTINCT FROM 'true'
 OR ob->>'canonical_business_original_admitted' IS DISTINCT FROM 'true'
 OR ob->>'qualifier_digest_verified' IS DISTINCT FROM 'true'
 OR coalesce(ob->>'qualifier_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR ob->>'next_qualified_action' IS DISTINCT FROM 'RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
 OR ob->>'independent_original_outcome_verified' IS DISTINCT FROM 'false'
 OR ob->>'execution_permitted_by_handoff' IS DISTINCT FROM 'false'
 OR ob->>'terminal_ledger_reconciled' IS DISTINCT FROM 'false'
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref;
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO p FROM reality_internal.owner_business_original_effect_approvals_v1 b
 WHERE b.owner_id=p_owner_id AND b.shift_id=p_shift_id AND b.original_work_id=p_original_work_id AND b.source_ref=p_source_ref
 AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND b.provider_attempt_scope IS NOT NULL AND b.provider_reservation_binding IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 binding:=p.provider_reservation_binding;scope:=p.provider_attempt_scope;
 SELECT * INTO w FROM reality_internal.signed_worker_actual_runs_v1 r
 WHERE r.run_id=p.reserved_worker_run_id AND r.status IN ('FAILED','COMPLETED') AND r.finished_at IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
 WHERE l.claim_id::text=binding->>'publisher_worker_lease_id' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp()) THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED';
 IF n<>1 THEN RETURN NULL; END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner_id AND inc.shift_id=p_shift_id
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.source_claim_id=p.packet_id
 AND inc.phase='DETECTED' AND inc.investigation_attempts=0
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
 AND inc.source_evidence->'provider_scope'=scope AND inc.source_evidence->'provider_reservation_binding'=binding
 AND inc.source_evidence->>'owner_id'=p_owner_id::text AND inc.source_evidence->>'shift_id'=p_shift_id::text
 AND inc.source_evidence->>'original_work_id'=p_original_work_id AND inc.source_evidence->>'source_ref'=p_source_ref
 AND inc.source_evidence->>'packet_id'=p.packet_id::text
 AND inc.source_evidence->>'publisher_worker_run_id'=w.run_id::text
 AND inc.source_evidence->>'publisher_terminal_status'=w.status
 AND inc.source_evidence->'publisher_finished_at'=pg_catalog.to_jsonb(w.finished_at)
 AND inc.source_evidence->'publisher_interruption_evidence'=coalesce(w.interrupted_evidence_failure_v1,'null'::jsonb)
 AND inc.source_evidence->>'provider_state'='RESERVED_OUTCOME_UNRESOLVED'
 AND inc.source_evidence->>'provider_outcome_verified'='false'
 AND inc.source_evidence->>'provider_nonexecution_verified'='false'
 AND inc.source_evidence->>'execution_authorized'='false'
 AND inc.source_evidence->>'replay_authorized'='false'
 AND inc.source_evidence->>'new_attempt_authorized'='false'
 AND inc.source_evidence->>'original_job_completed'='false'
 AND inc.source_evidence->>'production_changed'='false'
 AND inc.repair_executed IS FALSE AND inc.installation_authorized IS FALSE AND inc.production_changed IS FALSE
 AND inc.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(inc.source_evidence::text,'UTF8')),'hex')
 AND inc.evidence_key=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 'reserved-provider-outcome|'||p.packet_id::text||'|'||(scope->>'reservation_receipt_sha256'),'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r
 WHERE r.incident_id=i.incident_id) THEN RETURN NULL; END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-reserved-provider-investigation-proof-v1',
 'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',p_original_work_id,'source_ref',p_source_ref,
 'continuity_root_id',guard->>'continuity_root_id','continuity_head_sha256',p_head,'continuity_revision',p_revision,
 'qualifier_receipt_sha256',ob->>'qualifier_receipt_sha256','incident_id',i.incident_id,'incident_evidence_sha256',i.evidence_sha256,
 'packet_id',p.packet_id,'provider_scope',scope,'provider_key_sha256',binding->>'provider_key_sha256',
 'publisher_worker_run_id',w.run_id,'publisher_worker_lease_id',binding->>'publisher_worker_lease_id',
 'publisher_terminal_status',w.status,'publisher_release_receipt_sha256',binding->>'release_receipt_sha256',
 'publisher_release_sha',binding->>'release_sha',
 'provider_state','RESERVED_OUTCOME_UNRESOLVED','unresolved_proof_gates',ob->'unresolved_proof_gates',
 'next_action','RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY','investigation_only',true,'read_only',true,
 'provider_outcome_verified',false,'provider_nonexecution_verified',false,'execution_authorized',false,
 'replay_authorized',false,'new_attempt_authorized',false,'original_job_completed',false,
 'installation_authorized',false,'production_changed',false);
 cause_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 RETURN evidence||pg_catalog.jsonb_build_object('status','EXACT_RESERVED_PROVIDER_INVESTIGATION_EVIDENCE_VERIFIED','receipt_sha256',cause_digest);
END $$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_reserved_provider_investigation_v1(uuid,uuid,text,text,text,bigint) TO service_role;
COMMIT;
