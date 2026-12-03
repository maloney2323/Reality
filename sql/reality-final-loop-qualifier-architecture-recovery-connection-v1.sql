-- Coordinated development candidate: existing Qualifier -> existing incident ledger -> existing investigation claimant.
-- Install only with matching worker validator, independent qualification and exact benchmark authorization.
-- The old provider-reservation / suspension proof paths are unchanged. No external publication.
BEGIN;
-- A bounded evidence adapter for the EXISTING scheduled Qualifier and investigation
-- claimant. No scheduler, executor, job table, warrant, dispatch or install grant.
CREATE OR REPLACE FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id uuid)
RETURNS TABLE(owner_id uuid,shift_id uuid,evidence_key text,source_evidence jsonb)
LANGUAGE sql SECURITY INVOKER SET search_path TO '' AS $demand$
with qualified as materialized (
 select r.owner_id,p.shift_id,p.parent_original_work_id,p.source_ref,p.source_proof_sha256,p.source_head_sha,p.plan_id,
 r.reconciliation_receipt_sha256,r.reconciliation_snapshot,r.reconciliation_next_action,
 public.reality_read_current_final_loop_proof_envelope_v1(p.shift_id) as proof
 from reality_internal.owner_continuity_qualification_routes_v1 r
 join reality_internal.final_loop_pr_source_plans_v1 p on p.plan_id::text=r.reconciliation_snapshot->>'plan_id' and p.owner_id=r.owner_id and p.source_ref=r.source_ref
 join reality_internal.governed_employee_shifts_v1 s on s.shift_id=p.shift_id and s.owner_id=p.owner_id and s.plan_fingerprint=p.plan_fingerprint
 join reality_internal.governed_employee_completion_warrants_v1 w on w.shift_id=s.shift_id and w.owner_id=s.owner_id and w.plan_fingerprint=s.plan_fingerprint
 join reality_internal.riley_pr_review_originals_v1 o on o.shift_id=p.shift_id and o.owner_id=p.owner_id and o.original_work_id=p.parent_original_work_id and o.source_ref=p.source_ref and o.source_proof_sha256=p.source_proof_sha256
 join reality_internal.governed_employee_shift_steps_v1 st on st.shift_id=s.shift_id and st.source_ref=p.source_ref and st.proof_sha256=p.source_proof_sha256 and st.state='SOURCE_CHECKED'
 where (p_shift_id is null or p.shift_id=p_shift_id)
 and r.intake_family='SIGNED_SHIFT_SOURCE' and r.intake_key=p.shift_id::text||':'||st.step_index::text
 and r.reconciliation_checked_at between pg_catalog.clock_timestamp()-interval '20 minutes' and pg_catalog.clock_timestamp()+interval '1 minute'
 and r.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(r.reconciliation_snapshot::text,'UTF8')),'hex')
 and r.reconciliation_snapshot->>'schema'='reality-governed-qualifier-cross-layer-proof-v1'
 and r.reconciliation_snapshot->>'owner_id'=p.owner_id::text and r.reconciliation_snapshot->>'shift_id'=p.shift_id::text
 and r.reconciliation_snapshot->>'original_candidate_work_id'=p.parent_original_work_id and r.reconciliation_snapshot->>'source_ref'=p.source_ref
 and r.reconciliation_snapshot->>'source_head_sha'=p.source_head_sha and r.reconciliation_snapshot->>'source_proof_bound'='true'
 and r.reconciliation_snapshot->>'lineage_packet_found'='false' and r.reconciliation_snapshot->'unsatisfied_gates' ? 'SOURCE_LINEAGE_UNVERIFIED'
 -- The existing exact maintenance scope permits investigation of its own
 -- missing evidence, not execution of a customer original. Retain the
 -- previously accepted review path for other warrant modes; do not infer
 -- business acceptance or authority from the diagnostic demand.
 and (w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
      or (w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
       and r.reconciliation_snapshot->>'exact_goal_event_verified'='true'
       and r.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'))
 and r.reconciliation_snapshot->>'expected_acceptance_contract_sha256'~'^sha256:[a-f0-9]{64}
 and r.reconciliation_snapshot->>'original_final_receipt_verified'='false' and r.reconciliation_snapshot->>'execution_authorized'='false'
 and r.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY' and r.reconciliation_snapshot->>'next_action'=r.reconciliation_next_action
 and s.authorized_at is not null and s.closed_at is null and s.planned_start_at<=pg_catalog.clock_timestamp() and s.planned_end_at>pg_catalog.clock_timestamp()
 and s.status in ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK') and w.state='ACTIVE' and w.authorized_at is not null
 and exists(select 1 from pg_catalog.jsonb_array_elements(w.source_scope) z where z->>'source_ref'=p.source_ref and z->>'step_index'=st.step_index::text)
 and o.phase='BLOCKED' and o.attempts=0 and o.model_response_id is null and o.review_body is null and o.provider_comment_id is null and o.settlement_receipt_id is null
), ready as materialized (
 select q.* from qualified q where q.proof->>'status'='FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
 and q.proof->>'owner_id'=q.owner_id::text and q.proof->>'shift_id'=q.shift_id::text
 and q.proof->>'independent_owner_scope_verified'='true' and q.proof->>'execution_authorized'='false'
 and q.proof->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$' and q.proof->>'revision'~'^[1-9][0-9]*$'
 and exists(select 1 from pg_catalog.jsonb_array_elements(q.proof->'jobs') j where j->>'source_ref'=q.source_ref and j->>'original_work_id'=q.parent_original_work_id and j->>'source_proof_sha256'=q.source_proof_sha256 and j->>'independent_source_proof_verified'='true' and j->>'source_phase'='BLOCKED')
), identity as (
 select q.*,pg_catalog.jsonb_build_object(
 'owner_id',q.owner_id,'shift_id',q.shift_id,'original_work_id',q.parent_original_work_id,'source_ref',q.source_ref,'plan_id',q.plan_id,
 'source_proof_sha256',q.source_proof_sha256,'source_head_sha',q.source_head_sha,
 'continuity_root_id',q.proof->>'continuity_root_id','continuity_head_sha256',q.proof->>'continuity_head_sha256','continuity_revision',q.proof->>'revision',
 'acceptance_contract_sha256',q.reconciliation_snapshot->>'expected_acceptance_contract_sha256',
 'blocker_code','QUALIFIER_SOURCE_LINEAGE_CONNECTION_UNVERIFIED'
 ) as binding, public.reality_read_final_loop_shared_continuity_guard_v1(q.shift_id) as guard
 from ready q
), evidence as (
 select a.owner_id,a.shift_id,pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a.binding::text,'UTF8')),'hex') as evidence_key,
 a.binding||pg_catalog.jsonb_build_object(
 'schema','reality-qualifier-architecture-blocker-v1',
 'qualifier_receipt_sha256',a.reconciliation_receipt_sha256,
 'unresolved_proof_gates',a.reconciliation_snapshot->'unsatisfied_gates',
 'diagnostic_scope',case when a.reconciliation_snapshot->>'warrant_mode'='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   then 'EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY' else 'EXISTING_ACCEPTED_REVIEW_INVESTIGATION_ONLY' end,
 'exact_goal_event_verified',a.reconciliation_snapshot->'exact_goal_event_verified',
 'exact_acceptance_approval_verified',a.reconciliation_snapshot->'exact_acceptance_approval_verified',
 'next_qualified_action',a.reconciliation_next_action,
 'required_capability_review','REUSE_CONNECT_ACTIVATE_OR_REPAIR_BEFORE_BUILD',
 'investigation_only',true,'root_cause_verified',false,'replay_authorized',false,
 'original_job_completed',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false,
 'signal_origin_anchor',case when a.guard->>'first_signal_anchor_verified'='true'
 and a.guard->>'owner_id'=a.owner_id::text and a.guard->>'shift_id'=a.shift_id::text
 and a.guard->>'continuity_root_id'=a.proof->>'continuity_root_id'
 and a.guard->>'continuity_head_sha256'=a.proof->>'continuity_head_sha256'
 and a.guard->>'revision'=a.proof->>'revision' and a.guard->>'execution_authorized'='false'
 then a.guard->'shift_signal_anchor' else null end,
 'signal_integrity_state','INDETERMINATE_MISSING_EVIDENCE',
 'raw_original_intent_preserved',null
 ) as source_evidence from identity a
) select e.owner_id,e.shift_id,e.evidence_key,e.source_evidence from evidence e;
$demand$;
REVOKE ALL ON FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(uuid) TO postgres,service_role;

CREATE OR REPLACE FUNCTION reality_internal.reconcile_current_qualification_proofs_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_seen integer:=0; v_changed integer:=0; v_return record; v_proposal jsonb; v_prepared integer:=0;
begin
  if current_user <> 'postgres' then
    raise exception 'QUALIFIER_RECONCILIATION_SCHEDULED_POSTGRES_ONLY';
  end if;
  -- Reconcile consumed admission receipts before classifying current
  -- obligations. The same proposal adapter rechecks exact signed identity,
  -- scope, current Continuity and the native original; it never grants review
  -- execution. This also repairs missed immediate returns without a new wake.
  FOR v_return IN
    SELECT DISTINCT p.plan_id,p.shift_id,a.source_admission_worker_run_id AS run_id,
      reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id) AS digest
    FROM reality_internal.final_loop_pr_source_plans_v1 p
    JOIN reality_internal.governed_worker_release_approvals_v1 a
      ON a.source_admission_event_id=p.plan_id AND a.owner_id=p.owner_id AND a.shift_id=p.shift_id
    JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=a.source_admission_worker_run_id
    WHERE (p_shift_id IS NULL OR p.shift_id=p_shift_id)
      AND p.parent_original_work_id IS NOT NULL AND p.parent_source_phase='BLOCKED'
      AND a.state='CLAIMED_ONCE' AND r.status='COMPLETED'
      AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_approval_packets_v1 x
        WHERE x.plan_id=p.plan_id)
  LOOP
    IF v_return.digest IS NOT NULL THEN
      v_proposal:=public.reality_prepare_final_loop_child_approval_v1(v_return.plan_id,v_return.digest,v_return.run_id);
      IF v_proposal->>'status'='FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED'
       AND v_proposal->>'owner_approval_granted'='false'
       AND v_proposal->>'execution_authorized'='false' THEN
        v_prepared:=v_prepared+1;
      END IF;
    END IF;
  END LOOP;
  -- This extends existing qualification routing with a current independent
  -- proof inventory. It does not admit originals, grant authority, execute
  -- models, replay an existing receipt, or modify an established warrant.
  with candidates as (
    select p.plan_id,p.shift_id,p.owner_id,p.source_ref,
      p.parent_original_work_id,p.source_proof_sha256,
      p.source_manifest_sha256,p.source_head_sha,p.state plan_state,
      s.plan_fingerprint,s.status shift_status,
      w.mode warrant_mode,w.state warrant_state,
      st.step_index,st.proof_sha256 shift_source_sha,
      reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id)
        acceptance_digest
    from reality_internal.final_loop_pr_source_plans_v1 p
    join reality_internal.governed_employee_shifts_v1 s
      on s.shift_id=p.shift_id and s.owner_id=p.owner_id
       and s.plan_fingerprint=p.plan_fingerprint
    join reality_internal.governed_employee_completion_warrants_v1 w
      on w.shift_id=p.shift_id and w.owner_id=p.owner_id
       and w.plan_fingerprint=s.plan_fingerprint and w.state='ACTIVE'
    join reality_internal.governed_employee_shift_steps_v1 st
      on st.shift_id=p.shift_id and st.source_ref=p.source_ref
       and st.state='SOURCE_CHECKED'
    where (p_shift_id is null or p.shift_id=p_shift_id)
      and p.parent_original_work_id ~ '^work:[a-f0-9]{32}$'
      and p.state='PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'
      and s.closed_at is null and s.authorized_at is not null
      and s.planned_start_at<=pg_catalog.clock_timestamp()
      and s.planned_end_at>pg_catalog.clock_timestamp()
      and s.status in ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  ), observed as (
    select c.*,
      accepted.scope as accepted_review_scope,
      learning.input as verified_learning_input,
      coalesce((select count(*)=1 from pg_catalog.jsonb_array_elements(learning.input->'verified_learning') l
       where l->>'original_work_id'=c.parent_original_work_id and l->>'source_ref'=c.source_ref),false)
       as settled_learning_no_replay,
      coalesce(recovery.exact_history,'null'::jsonb) as recovery_terminal_history,
      (recovery.exact_history is not null) as recovery_terminal_boundary,
      (c.source_proof_sha256=c.shift_source_sha) source_proof_bound,
      exists(select 1 from reality_internal.signed_original_lineage_packets_v1 l
        where l.shift_id=c.shift_id and l.owner_id=c.owner_id
        and l.source_ref=c.source_ref and
        l.original_work_id=c.parent_original_work_id) lineage_packet_found,
      exists(select 1 from public.universe_events e
        where e.epistemic_status='VERIFIED'
        and e.payload->>'original_work_id'=c.parent_original_work_id
        and e.payload->>'source_ref'=c.source_ref
        and e.payload->>'acceptance_contract_sha256'=c.acceptance_digest
        and (e.payload->>'owner_id'=c.owner_id::text
             or e.payload->>'principal_id'=c.owner_id::text)
        and e.continuity_root_id=c.shift_id
        and e.worldline_id=c.plan_id) exact_goal_event_verified,
      exists(select 1 from reality_internal.final_loop_child_approval_packets_v1 a
        where a.owner_id=c.owner_id and a.shift_id=c.shift_id
        and a.plan_id=c.plan_id
        and a.parent_original_work_id=c.parent_original_work_id
        and a.acceptance_contract_sha256=c.acceptance_digest
        and a.owner_approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
        and a.state in ('APPROVED_ONCE','EFFECT_RESERVED_RECONCILE_ONLY'))
         exact_acceptance_approval_verified,
      exists(select 1 from reality_internal.governed_employee_original_claims_v1 x
        where x.shift_id=c.shift_id and x.owner_id=c.owner_id
        and x.source_ref=c.source_ref
        and x.original_work_id=c.parent_original_work_id)
         original_claim_admitted,
      exists(select 1 from reality_internal.signed_maintenance_executor_claims_v1 m
        where m.shift_id=c.shift_id and m.owner_id=c.owner_id
        and m.source_ref=c.source_ref and m.state='COMPLETED'
        and m.ci_independent_verified_at is not null)
         prior_independent_maintenance_diagnostic_completed,
      exists(select 1 from reality_internal.owner_maintenance_independent_case_ci_v1 ci
        where ci.shift_id=c.shift_id and ci.owner_id=c.owner_id
        and ci.source_ref=c.source_ref
        and ci.source_epoch_frozen_red_verified=true)
         case_specific_frozen_red_verified,
      exists(select 1 from reality_internal.governed_original_independent_final_receipts_v1 f
        where f.shift_id=c.shift_id and f.owner_id=c.owner_id
        and f.original_work_id=c.parent_original_work_id
        and f.source_ref=c.source_ref and f.outcome='SUCCEEDED'
        and f.final_evidence_sha256 ~ '^sha256:[a-f0-9]{64}$')
         original_final_receipt_verified
    from candidates c
    -- The same prior verified Universe return informs both current routing
    -- and the next qualification receipt. Older installs without the reader
    -- retain their existing proof path; no synthetic learning is supplied.
    left join lateral (
      select case when pg_catalog.to_regprocedure('reality_internal.read_current_qualification_learning_v1(uuid,uuid,uuid,text,bigint)') is not null
       then reality_internal.read_current_qualification_learning_v1(c.owner_id,c.shift_id,NULL,NULL,NULL)
       else null end as input
    ) learning on true
    -- Reuse the exact canonical preflight proof, not an owner approval
    -- inferred from maintenance or an independently accepted source alone.
    left join lateral (
      select case when count(*)=1 then pg_catalog.jsonb_agg(p.value->'canonical_review_handoff')->0 else null end as scope
      from pg_catalog.jsonb_array_elements(
        reality_internal.read_final_loop_child_approval_preflight_v1(c.shift_id)->'plans') p(value)
      where p.value->>'plan_id'=c.plan_id::text
       and p.value->>'independent_goal_acceptance_verified'='true'
       and p.value->>'owner_approval_claim_window_current'='true'
       and p.value->>'owner_approval_expired'='false'
       and p.value->>'child_review_automatically_authorized'='false'
       and p.value->'canonical_review_handoff'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
       and p.value->'canonical_review_handoff'->>'owner_id'=c.owner_id::text
       and p.value->'canonical_review_handoff'->>'shift_id'=c.shift_id::text
       and p.value->'canonical_review_handoff'->>'parent_original_work_id'=c.parent_original_work_id
       and p.value->'canonical_review_handoff'->>'source_ref'=c.source_ref
       and p.value->'canonical_review_handoff'->>'plan_fingerprint'=c.plan_fingerprint
       and p.value->'canonical_review_handoff'->>'source_proof_sha256'=c.source_proof_sha256
       and p.value->'canonical_review_handoff'->>'source_head_sha'=c.source_head_sha
       and p.value->'canonical_review_handoff'->>'source_manifest_sha256'=c.source_manifest_sha256
       and p.value->'canonical_review_handoff'->>'acceptance_contract_sha256'=c.acceptance_digest
       and p.value->'canonical_review_handoff'->>'execution_authorized'='false'
    ) accepted on true
    -- Same existing owner, shift, original and exact maintenance warrant.
    -- A terminal builder outcome remains open work, but is NOT replayable.
    left join lateral (
      select pg_catalog.jsonb_build_object(
        'maintenance_id',m.incident_id,
        'original_work_id',h.existing_original_work_id,
        'last_attempt_receipt_sha256',m.frozen_test_build->>'receipt_sha256',
        'last_decision_receipt_sha256',m.build_recovery_decisions->-1->>'receipt_sha256',
        'terminal_reason',m.frozen_test_build->>'state',
        'attempt_count',pg_catalog.jsonb_array_length(m.build_attempt_receipts),
        'remaining_attempts',greatest(0,3-pg_catalog.jsonb_array_length(m.build_attempt_receipts)),
        'prior_bound_evidence_payload_present',m.frozen_test_build->'scope'?'failure_evidence',
        'independent_baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256,
        'independent_diagnostic_receipt_sha256',h.independent_diagnostic_receipt_sha256,
        'replay_permitted',false,'new_attempt_authorized',false,
        'fresh_causal_failure_verified',false
      ) exact_history
      from reality_internal.owner_internal_maintenance_jobs_v1 m
      join reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
        on h.maintenance_id=m.incident_id and h.owner_id=m.owner_id
       and h.shift_id=c.shift_id and h.source_ref=m.source_ref
       and h.existing_original_work_id=c.parent_original_work_id
      join reality_internal.governed_employee_completion_warrants_v1 mw
        on mw.shift_id=c.shift_id and mw.owner_id=c.owner_id
       and mw.plan_fingerprint=c.plan_fingerprint and mw.state='ACTIVE'
       and mw.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
      where m.owner_id=c.owner_id and m.claimed_shift_id=c.shift_id
       and m.source_ref=c.source_ref and m.recovery_state='TERMINAL_BOUNDARY'
       and not m.original_job_completed
       and m.frozen_test_build->'scope'->>'existing_original_work_id'=c.parent_original_work_id
       and m.frozen_test_build->'scope'->>'authority_receipt_sha256'=h.handoff_receipt_sha256
       and m.frozen_test_build->'scope'->>'authority_basis'='SIGNED_EXISTING_WARRANT'
       and m.frozen_test_build->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
       and m.frozen_test_build->>'receipt_sha256'=m.build_attempt_receipts->-1->>'receipt_sha256'
       and m.frozen_test_build->>'receipt_sha256'=m.build_recovery_decisions->-1->>'prior_receipt_sha256'
       and m.build_recovery_decisions->-1->>'state'='TERMINAL_BOUNDARY'
       and m.build_recovery_decisions->-1->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
       and m.independent_failure_baseline_receipt_sha256~'^sha256:[a-f0-9]{64}$'
       and h.independent_diagnostic_receipt_sha256~'^sha256:[a-f0-9]{64}$'
       and exists(select 1 from pg_catalog.jsonb_array_elements(mw.source_scope) w
        where w->>'source_ref'=m.source_ref and w->>'maintenance_id'=m.incident_id::text
          and w->>'origin_shift_id'=m.origin_shift_id::text
          and w->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256)
      order by m.incident_id limit 1
    ) recovery on true
  ), decision as (
    select o.*,
      (o.warrant_mode in (
        'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
        'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
      )) internal_maintenance_scope_allowed,
      (o.warrant_mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS')
         business_original_warrant_present,
      case
        when o.original_final_receipt_verified or o.settled_learning_no_replay
          then 'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'
        when not o.source_proof_bound or not o.lineage_packet_found
          then 'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
        when not o.case_specific_frozen_red_verified and o.recovery_terminal_boundary
          then 'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
        when not o.case_specific_frozen_red_verified
             and o.prior_independent_maintenance_diagnostic_completed
          then 'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'
        when not o.case_specific_frozen_red_verified
          then 'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI'
        when not o.exact_goal_event_verified
             or not o.exact_acceptance_approval_verified
          then 'RECONCILE_EXISTING_EXACT_GOAL_ACCEPTANCE_NO_REPLAY'
        when o.warrant_mode<>'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
          then 'REPORT_EXACT_BUSINESS_ORIGINAL_WARRANT_MISMATCH'
        when not o.original_claim_admitted
          then 'INDEPENDENTLY_ADMIT_EXISTING_SOURCE_BACKED_ORIGINAL'
        else 'USE_EXISTING_REGISTERED_FINAL_LOOP_CONTINUATION'
      end as prior_next_action,
      (o.accepted_review_scope is not null and o.source_proof_bound
       and o.lineage_packet_found and o.exact_goal_event_verified
       and o.exact_acceptance_approval_verified
       and not o.original_final_receipt_verified and not o.settled_learning_no_replay) as review_scope_qualified
    from observed o
  ), categorized as (
    select d.*,
     count(*) filter(where d.review_scope_qualified) over(partition by d.owner_id,d.shift_id) as qualified_review_count,
     case when d.review_scope_qualified then 'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      else d.prior_next_action end as next_action
    from decision d
  ), assembled as (
    select d.*,pg_catalog.jsonb_build_object(
      'schema','reality-governed-qualifier-cross-layer-proof-v1',
      'shift_id',d.shift_id,'owner_id',d.owner_id,
      'plan_id',d.plan_id,'source_ref',d.source_ref,
      'original_candidate_work_id',d.parent_original_work_id,
      'source_manifest_sha256',d.source_manifest_sha256,
      'source_head_sha',d.source_head_sha,
      'expected_acceptance_contract_sha256',d.acceptance_digest,
      'source_proof_bound',d.source_proof_bound,
      'lineage_packet_found',d.lineage_packet_found,
      'recovery_terminal_boundary',d.recovery_terminal_boundary,
      'recovery_terminal_history',d.recovery_terminal_history,
      -- Retain the old maintenance decision and exhausted attempt history.
      -- Choosing read-only review qualification never restarts that repair.
      'maintenance_recovery_next_action',case when d.prior_next_action in
       ('QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY',
        'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
        'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI') then d.prior_next_action else null end,
      'review_scope_qualified',d.review_scope_qualified,
      'review_authority_scope',case when d.review_scope_qualified
       then 'EXACT_ACCEPTED_READ_ONLY_REVIEW' else null end,
      'accepted_review_scope',case when d.review_scope_qualified then d.accepted_review_scope else null end,
      'prior_independent_maintenance_diagnostic_completed',
         d.prior_independent_maintenance_diagnostic_completed,
      'case_specific_frozen_red_verified',d.case_specific_frozen_red_verified,
      'exact_goal_event_verified',d.exact_goal_event_verified,
      'exact_acceptance_approval_verified',
         d.exact_acceptance_approval_verified,
      'warrant_mode',d.warrant_mode,
      'internal_maintenance_scope_allowed',d.internal_maintenance_scope_allowed,
      'business_original_warrant_present',d.business_original_warrant_present,
      'original_claim_admitted',d.original_claim_admitted,
      'original_final_receipt_verified',d.original_final_receipt_verified,
      'unsatisfied_gates',(select coalesce(pg_catalog.jsonb_agg(gate order by priority),'[]'::jsonb)
        from (values
          (1,'SOURCE_PROOF_MISMATCH',not d.source_proof_bound),
          (2,'SOURCE_LINEAGE_UNVERIFIED',not d.lineage_packet_found),
          (3,'CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED',not d.case_specific_frozen_red_verified),
          (4,'OWNER_GOAL_ACCEPTANCE_EVENT_MISSING',not d.exact_goal_event_verified),
          (8,'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED',d.recovery_terminal_boundary and not d.case_specific_frozen_red_verified),
          (5,'EXACT_ACCEPTANCE_APPROVAL_MISSING',not d.exact_acceptance_approval_verified),
          (6,'BUSINESS_ORIGINAL_WARRANT_MISMATCH',not d.business_original_warrant_present),
          (7,'ORIGINAL_CLAIM_NOT_ADMITTED',not d.original_claim_admitted),
          (9,'EXACT_CANONICAL_REVIEW_CLAIM_REQUIRED',d.review_scope_qualified)
         ) as gates(priority,gate,unmet) where unmet and not d.original_final_receipt_verified and not d.settled_learning_no_replay),
      'next_action',d.next_action,
      'claim_created',false,'owner_approval_granted',false,
      'warrant_modified',false,'execution_authorized',false,
      'production_changed',false
    ) || case when d.verified_learning_input is null then '{}'::jsonb else
      pg_catalog.jsonb_build_object('verified_learning_input',d.verified_learning_input,
       'settled_learning_no_replay_applied',d.settled_learning_no_replay) end
      || case when chat.intent_receipt is null then '{}'::jsonb else
      pg_catalog.jsonb_build_object('authenticated_chat_continuation',chat.intent_receipt) end as snapshot
    from categorized d
    -- Chat supplies only a new independently read saved-intent receipt. Its
    -- text does not supply a review result, a warrant or the source identity.
    -- If several original reviews are qualified, do not guess the target.
    left join lateral (
      select pg_catalog.jsonb_build_object(
       'owner_id',w.owner_id,'shift_id',w.shift_id,'request_id',w.request_id,
       'conversation_id',w.conversation_id,'message_id',i.message_id,
       'message_sha256',i.message_sha256,'original_work_id',d.parent_original_work_id,
       'source_ref',d.source_ref,'intent_only',true,'execution_authorized',false
      ) as intent_receipt
      from reality_internal.owner_chat_existing_shift_wakes_v1 w
      join reality_internal.chat_work_handoffs_v1 i on i.owner_id=w.owner_id
       and i.request_id=w.request_id and i.conversation_id=w.conversation_id
       and w.chat_source_ref='supabase:reality_chat_messages:'||i.message_id::text
      join public.reality_chat_messages m on m.id=i.message_id and m.user_id=i.owner_id
       and m.request_id=i.request_id and m.conversation_id=i.conversation_id and m.role='user'
      join reality_internal.governed_employee_shifts_v1 sh on sh.shift_id=w.shift_id
       and sh.owner_id=w.owner_id and sh.plan_fingerprint=d.plan_fingerprint
      where d.review_scope_qualified and d.qualified_review_count=1
       and w.owner_id=d.owner_id and w.shift_id=d.shift_id
       and w.queued_at>=sh.authorized_at and i.created_at>=sh.authorized_at
       and m.created_at>=sh.authorized_at
       and i.message_sha256=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(m.content,'UTF8')),'hex')
       and not exists(select 1 from reality_internal.owner_chat_existing_shift_wakes_v1 newer
         where newer.owner_id=w.owner_id and newer.shift_id=w.shift_id
          and (newer.queued_at,newer.request_id)>(w.queued_at,w.request_id))
      limit 1
    ) chat on true
  ), signed as (
    select a.*, 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
      pg_catalog.convert_to(a.snapshot::text,'UTF8')),'hex') receipt_hash
    from assembled a
  ), changed as (
    update reality_internal.owner_continuity_qualification_routes_v1 r
    set reconciliation_receipt_sha256=s.receipt_hash,
      reconciliation_snapshot=s.snapshot,
      reconciliation_next_action=s.next_action,
      reconciliation_checked_at=pg_catalog.clock_timestamp()
    from signed s
    where r.owner_id=s.owner_id
      and r.intake_family='SIGNED_SHIFT_SOURCE'
      and r.intake_key=s.shift_id::text||':'||s.step_index::text
      and r.source_ref=s.source_ref
      and (r.reconciliation_receipt_sha256 is distinct from s.receipt_hash
        or (p_shift_id is not null and r.reconciliation_checked_at < pg_catalog.clock_timestamp()-interval '10 minutes')
        or (p_shift_id is null and r.reconciliation_checked_at < pg_catalog.clock_timestamp()-interval '15 minutes')
        or r.reconciliation_checked_at is null)
    returning r.owner_id,r.reconciliation_receipt_sha256,r.reconciliation_next_action
  ) select count(*)::integer into v_changed from changed;

  v_changed:=v_changed+reality_internal.reconcile_connector_qualification_proofs_v1(p_shift_id);

  -- A missing legacy lineage packet is evidence for investigation, not a
  -- prerequisite for making that investigation visible. The same original
  -- and same source/Continuity epoch have exactly one incident; a changed
  -- chat/qualifier heartbeat cannot create a new investigation budget.
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(
   owner_id,shift_id,kind,evidence_key,evidence_sha256,error_summary,source_evidence)
  SELECT d.owner_id,d.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',d.evidence_key,
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(d.source_evidence::text,'UTF8')),'hex'),
   'Current independently bound original has an unresolved lineage connection. Inspect existing capability and admission evidence before proposing repair; no effect or new authority.',
   d.source_evidence
  FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
  ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;


  select count(*)::integer into v_seen
  from reality_internal.owner_continuity_qualification_routes_v1 r
  where r.intake_family='SIGNED_SHIFT_SOURCE'
    and r.reconciliation_receipt_sha256 is not null
    and r.reconciliation_checked_at > pg_catalog.clock_timestamp()-interval '24 hours';
  return pg_catalog.jsonb_build_object(
    'status','GOVERNED_QUALIFIER_PROOF_RECONCILIATION_COMPLETE',
    'reconciled_sources_last_24h',v_seen,
    'updated_sources',v_changed,
    'pending_owner_proposals_reobserved',v_prepared,
    'scope','EVIDENCE_ONLY_NO_AUTHORITY_CHANGE',
    'automatic_execution_authorized',false,
    'new_original_admitted',false,
    'warrant_changed',false,
    'production_changed',false);
end;
$function$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_current_qualification_proofs_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare i reality_internal.owner_shift_continuity_incidents_v1%rowtype;
 s record;
begin
 if current_user<>'service_role' or p_shift_id is null then
  raise exception 'CONTINUITY_INVESTIGATION_SIGNED_SERVICE_REQUIRED';end if;
 select a.owner_id,a.shift_id into s
 from reality_internal.governed_employee_shifts_v1 a
 join reality_internal.governed_employee_shift_worker_pulses_v1 wake
  on wake.shift_id=a.shift_id and wake.owner_id=a.owner_id
 where a.shift_id=p_shift_id and a.status in
   ('RUNNING','QUEUED','AWAITING_EXACT_ORIGINAL_WORK')
   and a.closed_at is null and a.authorized_at is not null
   and a.planned_start_at<=clock_timestamp()
   and a.planned_end_at>clock_timestamp()
   and wake.last_worker_status='WAKE_RECEIVED'
   and wake.last_worker_seen_at>clock_timestamp()-interval '3 minutes';
 if not found then return pg_catalog.jsonb_build_object(
  'status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);end if;
 select * into i from reality_internal.owner_shift_continuity_incidents_v1
 where shift_id=p_shift_id and owner_id=s.owner_id
  and kind<>'SIGNED_MAINTENANCE_BUILDER_FAILED'
  and phase in ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
  and (investigation_attempts<3 or (investigation_attempts=3
   and remediation_granted_at is not null and remediation_used_at is null
   and remediation_release_commit~'^[a-f0-9]{40}$'
   and remediation_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   and remediation_ci_run_id is not null))
  and (kind<>'SIGNED_CHAT_RECOVERY_REVIEW_STALLED' or (
   source_evidence->>'investigation_only'='true'
   and evidence_sha256='sha256:'||pg_catalog.encode(
       extensions.digest(source_evidence::text,'sha256'),'hex')
   and exists(select 1 from reality_internal.genuine_capability_queue_v1 g
     where g.owner_id=owner_shift_continuity_incidents_v1.owner_id
      and g.trigger_id::text=source_evidence->>'trigger_id'
      and g.claim_id=owner_shift_continuity_incidents_v1.source_claim_id
      and g.original_work_id=source_evidence->>'original_work_id'
      and g.qualified_candidate->>'candidate_sha256'=source_evidence->>'candidate_sha256'
      and g.qualification_receipt->>'target_review_failure_receipt_sha256'=
       source_evidence->>'failure_receipt_sha256'
      and g.phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEW_UNVERIFIED'
      and g.quarantine_receipt_sha256 is null)))
  and (kind<>'SIGNED_CHAT_RECOVERY_SYNTAX_STALLED' or (
   source_evidence->>'schema'='reality-signed-chat-syntax-incident-source-v1'
   and source_evidence->>'investigation_only'='true'
   and evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(source_evidence::text,'sha256'),'hex')
   and source_evidence=reality_internal.signed_chat_syntax_exhaustion_evidence_v1((source_evidence->>'trigger_id')::uuid,p_shift_id)))
  and (kind<>'SIGNED_CHAT_RECOVERY_MODEL_REJECTED' or (
   source_evidence->>'schema'='reality-signed-rejected-source-incident-v1'
   and source_evidence->>'investigation_only'='true'
   and source_evidence->>'source_candidate_executed'='false'
   and evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(source_evidence::text,'sha256'),'hex')
   and source_evidence=reality_internal.signed_chat_model_rejection_evidence_v1(
    (source_evidence->>'trigger_id')::uuid,p_shift_id)))
  and (kind<>'SIGNED_GOVERNED_TRANSITION_STALLED' or (
   source_evidence->>'schema'='reality-source-bound-unsettled-transition-v1'
   and source_evidence->>'transition_family'='SIGNED_CHAT_DEVELOPMENT_RECOVERY'
   and source_evidence->>'investigation_only'='true'
   and source_evidence->>'provider_effect_known'='false'
   and source_evidence->>'provider_effect_replayed'='false'
   and evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(source_evidence::text,'sha256'),'hex')
   and source_evidence=reality_internal.signed_chat_fenced_transition_evidence_v1(
    (source_evidence->>'trigger_id')::uuid,p_shift_id)))
  and (kind<>'SIGNED_INFRASTRUCTURE_PROVISIONING_FAILED' or (
   source_evidence->>'schema'='reality-signed-infrastructure-incident-v1'
   and source_evidence->>'owner_id'=s.owner_id::text
   and source_evidence->>'shift_id'=p_shift_id::text
   and source_evidence->>'investigation_only'='true'
   and source_evidence->>'root_cause_verified'='false'
   and source_evidence->>'original_job_completed'='false'
   and source_evidence->>'installation_authorized'='false'
   and source_evidence->>'production_changed'='false'
   and evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
      pg_catalog.convert_to(source_evidence::text,'UTF8')),'hex')
   and exists(select 1 from reality_internal.final_loop_pr_source_plans_v1 p
    join reality_internal.governed_employee_completion_warrants_v1 w
      on w.shift_id=p.shift_id and w.owner_id=p.owner_id and w.plan_fingerprint=p.plan_fingerprint
    join reality_internal.owner_internal_maintenance_jobs_v1 m
      on m.owner_id=p.owner_id and m.claimed_shift_id=p.shift_id and m.source_ref=p.source_ref
    join reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
      on h.maintenance_id=m.incident_id and h.owner_id=m.owner_id and h.shift_id=p.shift_id
      and h.source_ref=p.source_ref and h.existing_original_work_id=p.parent_original_work_id
    where p.owner_id=s.owner_id and p.shift_id=p_shift_id
     and p.parent_original_work_id=source_evidence->>'original_work_id'
     and p.source_ref=source_evidence->>'source_ref'
     and w.state='ACTIVE' and w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
     and m.original_job_completed=false and m.production_changed=false
     and exists(select 1 from pg_catalog.jsonb_array_elements(w.source_scope) ws
       where ws->>'maintenance_id'=m.incident_id::text and ws->>'source_ref'=m.source_ref
        and ws->>'origin_shift_id'=m.origin_shift_id::text
        and ws->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256))))
  -- New pre-dispatch evidence-only variant: reobserve the same current
  -- original and authority scope. Do not claim a stale or settled incident.
  and (kind<>'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    or source_evidence->>'schema' IS DISTINCT FROM 'reality-qualifier-architecture-blocker-v1'
    or (source_evidence->>'investigation_only'='true'
      and source_evidence->>'execution_authorized'='false'
      and source_evidence->>'installation_authorized'='false'
      and source_evidence->>'replay_authorized'='false'
      and evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(source_evidence::text,'UTF8')),'hex')
      and exists(select 1 from reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
       where d.owner_id=owner_shift_continuity_incidents_v1.owner_id
       and d.shift_id=owner_shift_continuity_incidents_v1.shift_id
       and d.evidence_key=owner_shift_continuity_incidents_v1.evidence_key
       and d.source_evidence->>'original_work_id'=owner_shift_continuity_incidents_v1.source_evidence->>'original_work_id'
       and d.source_evidence->>'source_ref'=owner_shift_continuity_incidents_v1.source_evidence->>'source_ref')))
  and (next_investigation_at is null or next_investigation_at<=clock_timestamp())
 order by first_detected_at limit 1 for update skip locked;
 if not found then return pg_catalog.jsonb_build_object(
  'status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);end if;
 update reality_internal.owner_shift_continuity_incidents_v1
 set phase='INVESTIGATION_CLAIMED',investigation_lease_id=gen_random_uuid(),
  investigation_claimed_at=clock_timestamp(),
  investigation_attempts=investigation_attempts+1,
  next_investigation_at=null,
  remediation_used_at=case when i.investigation_attempts=3 then clock_timestamp()
   else remediation_used_at end
 where incident_id=i.incident_id returning * into i;
 return pg_catalog.jsonb_build_object(
  'status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,
  'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
  'kind',i.kind,'source_claim_id',i.source_claim_id,
  'source_evidence',i.source_evidence,
  'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,
  'first_detected_at',i.first_detected_at,
  'investigation_attempt',i.investigation_attempts,
  'remediation_release_commit',i.remediation_release_commit,
  'remediation_ci_run_id',i.remediation_ci_run_id,
  'remediation_receipt_sha256',i.remediation_receipt_sha256,
  'previous_failure_reason',i.limitations,
  'failure_history',i.investigation_failure_history,
  'qualified_job_id',i.qualified_job_id,
  'failed_source_ref',coalesce(
   (select j.source_ref from reality_internal.owner_qualified_employee_evidence_jobs_v1 j
    where j.job_id=i.qualified_job_id and j.owner_id=i.owner_id and j.shift_id=i.shift_id),
   (select t.source_ref from reality_internal.employee_temporal_inquiries_v1 t
    where i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
     and t.claim_id=i.source_claim_id and t.owner_id=i.owner_id
     and t.phase='RECORDED' and t.provider_proof_sha256~'^sha256:[a-f0-9]{64}$'
    limit 1)),
  'failed_job_phase',(select j.phase from reality_internal.owner_qualified_employee_evidence_jobs_v1 j where j.job_id=i.qualified_job_id),
  'failed_job_blocker',(select j.blocker from reality_internal.owner_qualified_employee_evidence_jobs_v1 j where j.job_id=i.qualified_job_id),
  'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY',
  'model_inquiry_authorized',true,'new_original_jobs_created',0,
  'execution_authorized',false,'installation_authorized',false,
  'production_changed',false);
end $function$;
REVOKE ALL ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid) TO service_role;
COMMIT;

 and r.reconciliation_snapshot->>'expected_acceptance_contract_sha256'=
     reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id)
 and r.reconciliation_snapshot->>'warrant_mode'=w.mode
 and r.reconciliation_snapshot->>'original_final_receipt_verified'='false' and r.reconciliation_snapshot->>'execution_authorized'='false'
 and r.reconciliation_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY' and r.reconciliation_snapshot->>'next_action'=r.reconciliation_next_action
 and s.authorized_at is not null and s.closed_at is null and s.planned_start_at<=pg_catalog.clock_timestamp() and s.planned_end_at>pg_catalog.clock_timestamp()
 and s.status in ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK') and w.state='ACTIVE' and w.authorized_at is not null
 and exists(select 1 from pg_catalog.jsonb_array_elements(w.source_scope) z where z->>'source_ref'=p.source_ref and z->>'step_index'=st.step_index::text)
 and o.phase='BLOCKED' and o.attempts=0 and o.model_response_id is null and o.review_body is null and o.provider_comment_id is null and o.settlement_receipt_id is null
), ready as materialized (
 select q.* from qualified q where q.proof->>'status'='FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
 and q.proof->>'owner_id'=q.owner_id::text and q.proof->>'shift_id'=q.shift_id::text
 and q.proof->>'independent_owner_scope_verified'='true' and q.proof->>'execution_authorized'='false'
 and q.proof->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$' and q.proof->>'revision'~'^[1-9][0-9]*$'
 and exists(select 1 from pg_catalog.jsonb_array_elements(q.proof->'jobs') j where j->>'source_ref'=q.source_ref and j->>'original_work_id'=q.parent_original_work_id and j->>'source_proof_sha256'=q.source_proof_sha256 and j->>'independent_source_proof_verified'='true' and j->>'source_phase'='BLOCKED')
), identity as (
 select q.*,pg_catalog.jsonb_build_object(
 'owner_id',q.owner_id,'shift_id',q.shift_id,'original_work_id',q.parent_original_work_id,'source_ref',q.source_ref,'plan_id',q.plan_id,
 'source_proof_sha256',q.source_proof_sha256,'source_head_sha',q.source_head_sha,
 'continuity_root_id',q.proof->>'continuity_root_id','continuity_head_sha256',q.proof->>'continuity_head_sha256','continuity_revision',q.proof->>'revision',
 'acceptance_contract_sha256',q.reconciliation_snapshot->>'expected_acceptance_contract_sha256',
 'blocker_code','QUALIFIER_SOURCE_LINEAGE_CONNECTION_UNVERIFIED'
 ) as binding, public.reality_read_final_loop_shared_continuity_guard_v1(q.shift_id) as guard
 from ready q
), evidence as (
 select a.owner_id,a.shift_id,pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(a.binding::text,'UTF8')),'hex') as evidence_key,
 a.binding||pg_catalog.jsonb_build_object(
 'schema','reality-qualifier-architecture-blocker-v1',
 'qualifier_receipt_sha256',a.reconciliation_receipt_sha256,
 'unresolved_proof_gates',a.reconciliation_snapshot->'unsatisfied_gates',
 'next_qualified_action',a.reconciliation_next_action,
 'required_capability_review','REUSE_CONNECT_ACTIVATE_OR_REPAIR_BEFORE_BUILD',
 'investigation_only',true,'root_cause_verified',false,'replay_authorized',false,
 'original_job_completed',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false,
 'signal_origin_anchor',case when a.guard->>'first_signal_anchor_verified'='true'
 and a.guard->>'owner_id'=a.owner_id::text and a.guard->>'shift_id'=a.shift_id::text
 and a.guard->>'continuity_root_id'=a.proof->>'continuity_root_id'
 and a.guard->>'continuity_head_sha256'=a.proof->>'continuity_head_sha256'
 and a.guard->>'revision'=a.proof->>'revision' and a.guard->>'execution_authorized'='false'
 then a.guard->'shift_signal_anchor' else null end,
 'signal_integrity_state','INDETERMINATE_MISSING_EVIDENCE',
 'raw_original_intent_preserved',null
 ) as source_evidence from identity a
) select e.owner_id,e.shift_id,e.evidence_key,e.source_evidence from evidence e;
$demand$;
REVOKE ALL ON FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(uuid) TO postgres,service_role;

CREATE OR REPLACE FUNCTION reality_internal.reconcile_current_qualification_proofs_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_seen integer:=0; v_changed integer:=0; v_return record; v_proposal jsonb; v_prepared integer:=0;
begin
  if current_user <> 'postgres' then
    raise exception 'QUALIFIER_RECONCILIATION_SCHEDULED_POSTGRES_ONLY';
  end if;
  -- Reconcile consumed admission receipts before classifying current
  -- obligations. The same proposal adapter rechecks exact signed identity,
  -- scope, current Continuity and the native original; it never grants review
  -- execution. This also repairs missed immediate returns without a new wake.
  FOR v_return IN
    SELECT DISTINCT p.plan_id,p.shift_id,a.source_admission_worker_run_id AS run_id,
      reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id) AS digest
    FROM reality_internal.final_loop_pr_source_plans_v1 p
    JOIN reality_internal.governed_worker_release_approvals_v1 a
      ON a.source_admission_event_id=p.plan_id AND a.owner_id=p.owner_id AND a.shift_id=p.shift_id
    JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=a.source_admission_worker_run_id
    WHERE (p_shift_id IS NULL OR p.shift_id=p_shift_id)
      AND p.parent_original_work_id IS NOT NULL AND p.parent_source_phase='BLOCKED'
      AND a.state='CLAIMED_ONCE' AND r.status='COMPLETED'
      AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_approval_packets_v1 x
        WHERE x.plan_id=p.plan_id)
  LOOP
    IF v_return.digest IS NOT NULL THEN
      v_proposal:=public.reality_prepare_final_loop_child_approval_v1(v_return.plan_id,v_return.digest,v_return.run_id);
      IF v_proposal->>'status'='FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED'
       AND v_proposal->>'owner_approval_granted'='false'
       AND v_proposal->>'execution_authorized'='false' THEN
        v_prepared:=v_prepared+1;
      END IF;
    END IF;
  END LOOP;
  -- This extends existing qualification routing with a current independent
  -- proof inventory. It does not admit originals, grant authority, execute
  -- models, replay an existing receipt, or modify an established warrant.
  with candidates as (
    select p.plan_id,p.shift_id,p.owner_id,p.source_ref,
      p.parent_original_work_id,p.source_proof_sha256,
      p.source_manifest_sha256,p.source_head_sha,p.state plan_state,
      s.plan_fingerprint,s.status shift_status,
      w.mode warrant_mode,w.state warrant_state,
      st.step_index,st.proof_sha256 shift_source_sha,
      reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id)
        acceptance_digest
    from reality_internal.final_loop_pr_source_plans_v1 p
    join reality_internal.governed_employee_shifts_v1 s
      on s.shift_id=p.shift_id and s.owner_id=p.owner_id
       and s.plan_fingerprint=p.plan_fingerprint
    join reality_internal.governed_employee_completion_warrants_v1 w
      on w.shift_id=p.shift_id and w.owner_id=p.owner_id
       and w.plan_fingerprint=s.plan_fingerprint and w.state='ACTIVE'
    join reality_internal.governed_employee_shift_steps_v1 st
      on st.shift_id=p.shift_id and st.source_ref=p.source_ref
       and st.state='SOURCE_CHECKED'
    where (p_shift_id is null or p.shift_id=p_shift_id)
      and p.parent_original_work_id ~ '^work:[a-f0-9]{32}$'
      and p.state='PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'
      and s.closed_at is null and s.authorized_at is not null
      and s.planned_start_at<=pg_catalog.clock_timestamp()
      and s.planned_end_at>pg_catalog.clock_timestamp()
      and s.status in ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  ), observed as (
    select c.*,
      accepted.scope as accepted_review_scope,
      learning.input as verified_learning_input,
      coalesce((select count(*)=1 from pg_catalog.jsonb_array_elements(learning.input->'verified_learning') l
       where l->>'original_work_id'=c.parent_original_work_id and l->>'source_ref'=c.source_ref),false)
       as settled_learning_no_replay,
      coalesce(recovery.exact_history,'null'::jsonb) as recovery_terminal_history,
      (recovery.exact_history is not null) as recovery_terminal_boundary,
      (c.source_proof_sha256=c.shift_source_sha) source_proof_bound,
      exists(select 1 from reality_internal.signed_original_lineage_packets_v1 l
        where l.shift_id=c.shift_id and l.owner_id=c.owner_id
        and l.source_ref=c.source_ref and
        l.original_work_id=c.parent_original_work_id) lineage_packet_found,
      exists(select 1 from public.universe_events e
        where e.epistemic_status='VERIFIED'
        and e.payload->>'original_work_id'=c.parent_original_work_id
        and e.payload->>'source_ref'=c.source_ref
        and e.payload->>'acceptance_contract_sha256'=c.acceptance_digest
        and (e.payload->>'owner_id'=c.owner_id::text
             or e.payload->>'principal_id'=c.owner_id::text)
        and e.continuity_root_id=c.shift_id
        and e.worldline_id=c.plan_id) exact_goal_event_verified,
      exists(select 1 from reality_internal.final_loop_child_approval_packets_v1 a
        where a.owner_id=c.owner_id and a.shift_id=c.shift_id
        and a.plan_id=c.plan_id
        and a.parent_original_work_id=c.parent_original_work_id
        and a.acceptance_contract_sha256=c.acceptance_digest
        and a.owner_approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
        and a.state in ('APPROVED_ONCE','EFFECT_RESERVED_RECONCILE_ONLY'))
         exact_acceptance_approval_verified,
      exists(select 1 from reality_internal.governed_employee_original_claims_v1 x
        where x.shift_id=c.shift_id and x.owner_id=c.owner_id
        and x.source_ref=c.source_ref
        and x.original_work_id=c.parent_original_work_id)
         original_claim_admitted,
      exists(select 1 from reality_internal.signed_maintenance_executor_claims_v1 m
        where m.shift_id=c.shift_id and m.owner_id=c.owner_id
        and m.source_ref=c.source_ref and m.state='COMPLETED'
        and m.ci_independent_verified_at is not null)
         prior_independent_maintenance_diagnostic_completed,
      exists(select 1 from reality_internal.owner_maintenance_independent_case_ci_v1 ci
        where ci.shift_id=c.shift_id and ci.owner_id=c.owner_id
        and ci.source_ref=c.source_ref
        and ci.source_epoch_frozen_red_verified=true)
         case_specific_frozen_red_verified,
      exists(select 1 from reality_internal.governed_original_independent_final_receipts_v1 f
        where f.shift_id=c.shift_id and f.owner_id=c.owner_id
        and f.original_work_id=c.parent_original_work_id
        and f.source_ref=c.source_ref and f.outcome='SUCCEEDED'
        and f.final_evidence_sha256 ~ '^sha256:[a-f0-9]{64}$')
         original_final_receipt_verified
    from candidates c
    -- The same prior verified Universe return informs both current routing
    -- and the next qualification receipt. Older installs without the reader
    -- retain their existing proof path; no synthetic learning is supplied.
    left join lateral (
      select case when pg_catalog.to_regprocedure('reality_internal.read_current_qualification_learning_v1(uuid,uuid,uuid,text,bigint)') is not null
       then reality_internal.read_current_qualification_learning_v1(c.owner_id,c.shift_id,NULL,NULL,NULL)
       else null end as input
    ) learning on true
    -- Reuse the exact canonical preflight proof, not an owner approval
    -- inferred from maintenance or an independently accepted source alone.
    left join lateral (
      select case when count(*)=1 then pg_catalog.jsonb_agg(p.value->'canonical_review_handoff')->0 else null end as scope
      from pg_catalog.jsonb_array_elements(
        reality_internal.read_final_loop_child_approval_preflight_v1(c.shift_id)->'plans') p(value)
      where p.value->>'plan_id'=c.plan_id::text
       and p.value->>'independent_goal_acceptance_verified'='true'
       and p.value->>'owner_approval_claim_window_current'='true'
       and p.value->>'owner_approval_expired'='false'
       and p.value->>'child_review_automatically_authorized'='false'
       and p.value->'canonical_review_handoff'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
       and p.value->'canonical_review_handoff'->>'owner_id'=c.owner_id::text
       and p.value->'canonical_review_handoff'->>'shift_id'=c.shift_id::text
       and p.value->'canonical_review_handoff'->>'parent_original_work_id'=c.parent_original_work_id
       and p.value->'canonical_review_handoff'->>'source_ref'=c.source_ref
       and p.value->'canonical_review_handoff'->>'plan_fingerprint'=c.plan_fingerprint
       and p.value->'canonical_review_handoff'->>'source_proof_sha256'=c.source_proof_sha256
       and p.value->'canonical_review_handoff'->>'source_head_sha'=c.source_head_sha
       and p.value->'canonical_review_handoff'->>'source_manifest_sha256'=c.source_manifest_sha256
       and p.value->'canonical_review_handoff'->>'acceptance_contract_sha256'=c.acceptance_digest
       and p.value->'canonical_review_handoff'->>'execution_authorized'='false'
    ) accepted on true
    -- Same existing owner, shift, original and exact maintenance warrant.
    -- A terminal builder outcome remains open work, but is NOT replayable.
    left join lateral (
      select pg_catalog.jsonb_build_object(
        'maintenance_id',m.incident_id,
        'original_work_id',h.existing_original_work_id,
        'last_attempt_receipt_sha256',m.frozen_test_build->>'receipt_sha256',
        'last_decision_receipt_sha256',m.build_recovery_decisions->-1->>'receipt_sha256',
        'terminal_reason',m.frozen_test_build->>'state',
        'attempt_count',pg_catalog.jsonb_array_length(m.build_attempt_receipts),
        'remaining_attempts',greatest(0,3-pg_catalog.jsonb_array_length(m.build_attempt_receipts)),
        'prior_bound_evidence_payload_present',m.frozen_test_build->'scope'?'failure_evidence',
        'independent_baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256,
        'independent_diagnostic_receipt_sha256',h.independent_diagnostic_receipt_sha256,
        'replay_permitted',false,'new_attempt_authorized',false,
        'fresh_causal_failure_verified',false
      ) exact_history
      from reality_internal.owner_internal_maintenance_jobs_v1 m
      join reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
        on h.maintenance_id=m.incident_id and h.owner_id=m.owner_id
       and h.shift_id=c.shift_id and h.source_ref=m.source_ref
       and h.existing_original_work_id=c.parent_original_work_id
      join reality_internal.governed_employee_completion_warrants_v1 mw
        on mw.shift_id=c.shift_id and mw.owner_id=c.owner_id
       and mw.plan_fingerprint=c.plan_fingerprint and mw.state='ACTIVE'
       and mw.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
      where m.owner_id=c.owner_id and m.claimed_shift_id=c.shift_id
       and m.source_ref=c.source_ref and m.recovery_state='TERMINAL_BOUNDARY'
       and not m.original_job_completed
       and m.frozen_test_build->'scope'->>'existing_original_work_id'=c.parent_original_work_id
       and m.frozen_test_build->'scope'->>'authority_receipt_sha256'=h.handoff_receipt_sha256
       and m.frozen_test_build->'scope'->>'authority_basis'='SIGNED_EXISTING_WARRANT'
       and m.frozen_test_build->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
       and m.frozen_test_build->>'receipt_sha256'=m.build_attempt_receipts->-1->>'receipt_sha256'
       and m.frozen_test_build->>'receipt_sha256'=m.build_recovery_decisions->-1->>'prior_receipt_sha256'
       and m.build_recovery_decisions->-1->>'state'='TERMINAL_BOUNDARY'
       and m.build_recovery_decisions->-1->>'receipt_sha256'~'^sha256:[a-f0-9]{64}$'
       and m.independent_failure_baseline_receipt_sha256~'^sha256:[a-f0-9]{64}$'
       and h.independent_diagnostic_receipt_sha256~'^sha256:[a-f0-9]{64}$'
       and exists(select 1 from pg_catalog.jsonb_array_elements(mw.source_scope) w
        where w->>'source_ref'=m.source_ref and w->>'maintenance_id'=m.incident_id::text
          and w->>'origin_shift_id'=m.origin_shift_id::text
          and w->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256)
      order by m.incident_id limit 1
    ) recovery on true
  ), decision as (
    select o.*,
      (o.warrant_mode in (
        'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
        'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
      )) internal_maintenance_scope_allowed,
      (o.warrant_mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS')
         business_original_warrant_present,
      case
        when o.original_final_receipt_verified or o.settled_learning_no_replay
          then 'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'
        when not o.source_proof_bound or not o.lineage_packet_found
          then 'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
        when not o.case_specific_frozen_red_verified and o.recovery_terminal_boundary
          then 'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
        when not o.case_specific_frozen_red_verified
             and o.prior_independent_maintenance_diagnostic_completed
          then 'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'
        when not o.case_specific_frozen_red_verified
          then 'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI'
        when not o.exact_goal_event_verified
             or not o.exact_acceptance_approval_verified
          then 'RECONCILE_EXISTING_EXACT_GOAL_ACCEPTANCE_NO_REPLAY'
        when o.warrant_mode<>'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
          then 'REPORT_EXACT_BUSINESS_ORIGINAL_WARRANT_MISMATCH'
        when not o.original_claim_admitted
          then 'INDEPENDENTLY_ADMIT_EXISTING_SOURCE_BACKED_ORIGINAL'
        else 'USE_EXISTING_REGISTERED_FINAL_LOOP_CONTINUATION'
      end as prior_next_action,
      (o.accepted_review_scope is not null and o.source_proof_bound
       and o.lineage_packet_found and o.exact_goal_event_verified
       and o.exact_acceptance_approval_verified
       and not o.original_final_receipt_verified and not o.settled_learning_no_replay) as review_scope_qualified
    from observed o
  ), categorized as (
    select d.*,
     count(*) filter(where d.review_scope_qualified) over(partition by d.owner_id,d.shift_id) as qualified_review_count,
     case when d.review_scope_qualified then 'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      else d.prior_next_action end as next_action
    from decision d
  ), assembled as (
    select d.*,pg_catalog.jsonb_build_object(
      'schema','reality-governed-qualifier-cross-layer-proof-v1',
      'shift_id',d.shift_id,'owner_id',d.owner_id,
      'plan_id',d.plan_id,'source_ref',d.source_ref,
      'original_candidate_work_id',d.parent_original_work_id,
      'source_manifest_sha256',d.source_manifest_sha256,
      'source_head_sha',d.source_head_sha,
      'expected_acceptance_contract_sha256',d.acceptance_digest,
      'source_proof_bound',d.source_proof_bound,
      'lineage_packet_found',d.lineage_packet_found,
      'recovery_terminal_boundary',d.recovery_terminal_boundary,
      'recovery_terminal_history',d.recovery_terminal_history,
      -- Retain the old maintenance decision and exhausted attempt history.
      -- Choosing read-only review qualification never restarts that repair.
      'maintenance_recovery_next_action',case when d.prior_next_action in
       ('QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY',
        'VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
        'COMPLETE_EXISTING_SIGNED_MAINTENANCE_FROZEN_CI') then d.prior_next_action else null end,
      'review_scope_qualified',d.review_scope_qualified,
      'review_authority_scope',case when d.review_scope_qualified
       then 'EXACT_ACCEPTED_READ_ONLY_REVIEW' else null end,
      'accepted_review_scope',case when d.review_scope_qualified then d.accepted_review_scope else null end,
      'prior_independent_maintenance_diagnostic_completed',
         d.prior_independent_maintenance_diagnostic_completed,
      'case_specific_frozen_red_verified',d.case_specific_frozen_red_verified,
      'exact_goal_event_verified',d.exact_goal_event_verified,
      'exact_acceptance_approval_verified',
         d.exact_acceptance_approval_verified,
      'warrant_mode',d.warrant_mode,
      'internal_maintenance_scope_allowed',d.internal_maintenance_scope_allowed,
      'business_original_warrant_present',d.business_original_warrant_present,
      'original_claim_admitted',d.original_claim_admitted,
      'original_final_receipt_verified',d.original_final_receipt_verified,
      'unsatisfied_gates',(select coalesce(pg_catalog.jsonb_agg(gate order by priority),'[]'::jsonb)
        from (values
          (1,'SOURCE_PROOF_MISMATCH',not d.source_proof_bound),
          (2,'SOURCE_LINEAGE_UNVERIFIED',not d.lineage_packet_found),
          (3,'CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED',not d.case_specific_frozen_red_verified),
          (4,'OWNER_GOAL_ACCEPTANCE_EVENT_MISSING',not d.exact_goal_event_verified),
          (8,'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED',d.recovery_terminal_boundary and not d.case_specific_frozen_red_verified),
          (5,'EXACT_ACCEPTANCE_APPROVAL_MISSING',not d.exact_acceptance_approval_verified),
          (6,'BUSINESS_ORIGINAL_WARRANT_MISMATCH',not d.business_original_warrant_present),
          (7,'ORIGINAL_CLAIM_NOT_ADMITTED',not d.original_claim_admitted),
          (9,'EXACT_CANONICAL_REVIEW_CLAIM_REQUIRED',d.review_scope_qualified)
         ) as gates(priority,gate,unmet) where unmet and not d.original_final_receipt_verified and not d.settled_learning_no_replay),
      'next_action',d.next_action,
      'claim_created',false,'owner_approval_granted',false,
      'warrant_modified',false,'execution_authorized',false,
      'production_changed',false
    ) || case when d.verified_learning_input is null then '{}'::jsonb else
      pg_catalog.jsonb_build_object('verified_learning_input',d.verified_learning_input,
       'settled_learning_no_replay_applied',d.settled_learning_no_replay) end
      || case when chat.intent_receipt is null then '{}'::jsonb else
      pg_catalog.jsonb_build_object('authenticated_chat_continuation',chat.intent_receipt) end as snapshot
    from categorized d
    -- Chat supplies only a new independently read saved-intent receipt. Its
    -- text does not supply a review result, a warrant or the source identity.
    -- If several original reviews are qualified, do not guess the target.
    left join lateral (
      select pg_catalog.jsonb_build_object(
       'owner_id',w.owner_id,'shift_id',w.shift_id,'request_id',w.request_id,
       'conversation_id',w.conversation_id,'message_id',i.message_id,
       'message_sha256',i.message_sha256,'original_work_id',d.parent_original_work_id,
       'source_ref',d.source_ref,'intent_only',true,'execution_authorized',false
      ) as intent_receipt
      from reality_internal.owner_chat_existing_shift_wakes_v1 w
      join reality_internal.chat_work_handoffs_v1 i on i.owner_id=w.owner_id
       and i.request_id=w.request_id and i.conversation_id=w.conversation_id
       and w.chat_source_ref='supabase:reality_chat_messages:'||i.message_id::text
      join public.reality_chat_messages m on m.id=i.message_id and m.user_id=i.owner_id
       and m.request_id=i.request_id and m.conversation_id=i.conversation_id and m.role='user'
      join reality_internal.governed_employee_shifts_v1 sh on sh.shift_id=w.shift_id
       and sh.owner_id=w.owner_id and sh.plan_fingerprint=d.plan_fingerprint
      where d.review_scope_qualified and d.qualified_review_count=1
       and w.owner_id=d.owner_id and w.shift_id=d.shift_id
       and w.queued_at>=sh.authorized_at and i.created_at>=sh.authorized_at
       and m.created_at>=sh.authorized_at
       and i.message_sha256=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(m.content,'UTF8')),'hex')
       and not exists(select 1 from reality_internal.owner_chat_existing_shift_wakes_v1 newer
         where newer.owner_id=w.owner_id and newer.shift_id=w.shift_id
          and (newer.queued_at,newer.request_id)>(w.queued_at,w.request_id))
      limit 1
    ) chat on true
  ), signed as (
    select a.*, 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
      pg_catalog.convert_to(a.snapshot::text,'UTF8')),'hex') receipt_hash
    from assembled a
  ), changed as (
    update reality_internal.owner_continuity_qualification_routes_v1 r
    set reconciliation_receipt_sha256=s.receipt_hash,
      reconciliation_snapshot=s.snapshot,
      reconciliation_next_action=s.next_action,
      reconciliation_checked_at=pg_catalog.clock_timestamp()
    from signed s
    where r.owner_id=s.owner_id
      and r.intake_family='SIGNED_SHIFT_SOURCE'
      and r.intake_key=s.shift_id::text||':'||s.step_index::text
      and r.source_ref=s.source_ref
      and (r.reconciliation_receipt_sha256 is distinct from s.receipt_hash
        or (p_shift_id is not null and r.reconciliation_checked_at < pg_catalog.clock_timestamp()-interval '10 minutes')
        or (p_shift_id is null and r.reconciliation_checked_at < pg_catalog.clock_timestamp()-interval '15 minutes')
        or r.reconciliation_checked_at is null)
    returning r.owner_id,r.reconciliation_receipt_sha256,r.reconciliation_next_action
  ) select count(*)::integer into v_changed from changed;

  v_changed:=v_changed+reality_internal.reconcile_connector_qualification_proofs_v1(p_shift_id);

  -- A missing legacy lineage packet is evidence for investigation, not a
  -- prerequisite for making that investigation visible. The same original
  -- and same source/Continuity epoch have exactly one incident; a changed
  -- chat/qualifier heartbeat cannot create a new investigation budget.
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(
   owner_id,shift_id,kind,evidence_key,evidence_sha256,error_summary,source_evidence)
  SELECT d.owner_id,d.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',d.evidence_key,
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(d.source_evidence::text,'UTF8')),'hex'),
   'Current independently bound original has an unresolved lineage connection. Inspect existing capability and admission evidence before proposing repair; no effect or new authority.',
   d.source_evidence
  FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
  ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;


  select count(*)::integer into v_seen
  from reality_internal.owner_continuity_qualification_routes_v1 r
  where r.intake_family='SIGNED_SHIFT_SOURCE'
    and r.reconciliation_receipt_sha256 is not null
    and r.reconciliation_checked_at > pg_catalog.clock_timestamp()-interval '24 hours';
  return pg_catalog.jsonb_build_object(
    'status','GOVERNED_QUALIFIER_PROOF_RECONCILIATION_COMPLETE',
    'reconciled_sources_last_24h',v_seen,
    'updated_sources',v_changed,
    'pending_owner_proposals_reobserved',v_prepared,
    'scope','EVIDENCE_ONLY_NO_AUTHORITY_CHANGE',
    'automatic_execution_authorized',false,
    'new_original_admitted',false,
    'warrant_changed',false,
    'production_changed',false);
end;
$function$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_current_qualification_proofs_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare i reality_internal.owner_shift_continuity_incidents_v1%rowtype;
 s record;
begin
 if current_user<>'service_role' or p_shift_id is null then
  raise exception 'CONTINUITY_INVESTIGATION_SIGNED_SERVICE_REQUIRED';end if;
 select a.owner_id,a.shift_id into s
 from reality_internal.governed_employee_shifts_v1 a
 join reality_internal.governed_employee_shift_worker_pulses_v1 wake
  on wake.shift_id=a.shift_id and wake.owner_id=a.owner_id
 where a.shift_id=p_shift_id and a.status in
   ('RUNNING','QUEUED','AWAITING_EXACT_ORIGINAL_WORK')
   and a.closed_at is null and a.authorized_at is not null
   and a.planned_start_at<=clock_timestamp()
   and a.planned_end_at>clock_timestamp()
   and wake.last_worker_status='WAKE_RECEIVED'
   and wake.last_worker_seen_at>clock_timestamp()-interval '3 minutes';
 if not found then return pg_catalog.jsonb_build_object(
  'status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);end if;
 select * into i from reality_internal.owner_shift_continuity_incidents_v1
 where shift_id=p_shift_id and owner_id=s.owner_id
  and kind<>'SIGNED_MAINTENANCE_BUILDER_FAILED'
  and phase in ('DETECTED','BLOCKED_NEEDS_EVIDENCE')
  and (investigation_attempts<3 or (investigation_attempts=3
   and remediation_granted_at is not null and remediation_used_at is null
   and remediation_release_commit~'^[a-f0-9]{40}$'
   and remediation_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   and remediation_ci_run_id is not null))
  and (kind<>'SIGNED_CHAT_RECOVERY_REVIEW_STALLED' or (
   source_evidence->>'investigation_only'='true'
   and evidence_sha256='sha256:'||pg_catalog.encode(
       extensions.digest(source_evidence::text,'sha256'),'hex')
   and exists(select 1 from reality_internal.genuine_capability_queue_v1 g
     where g.owner_id=owner_shift_continuity_incidents_v1.owner_id
      and g.trigger_id::text=source_evidence->>'trigger_id'
      and g.claim_id=owner_shift_continuity_incidents_v1.source_claim_id
      and g.original_work_id=source_evidence->>'original_work_id'
      and g.qualified_candidate->>'candidate_sha256'=source_evidence->>'candidate_sha256'
      and g.qualification_receipt->>'target_review_failure_receipt_sha256'=
       source_evidence->>'failure_receipt_sha256'
      and g.phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEW_UNVERIFIED'
      and g.quarantine_receipt_sha256 is null)))
  and (kind<>'SIGNED_CHAT_RECOVERY_SYNTAX_STALLED' or (
   source_evidence->>'schema'='reality-signed-chat-syntax-incident-source-v1'
   and source_evidence->>'investigation_only'='true'
   and evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(source_evidence::text,'sha256'),'hex')
   and source_evidence=reality_internal.signed_chat_syntax_exhaustion_evidence_v1((source_evidence->>'trigger_id')::uuid,p_shift_id)))
  and (kind<>'SIGNED_CHAT_RECOVERY_MODEL_REJECTED' or (
   source_evidence->>'schema'='reality-signed-rejected-source-incident-v1'
   and source_evidence->>'investigation_only'='true'
   and source_evidence->>'source_candidate_executed'='false'
   and evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(source_evidence::text,'sha256'),'hex')
   and source_evidence=reality_internal.signed_chat_model_rejection_evidence_v1(
    (source_evidence->>'trigger_id')::uuid,p_shift_id)))
  and (kind<>'SIGNED_GOVERNED_TRANSITION_STALLED' or (
   source_evidence->>'schema'='reality-source-bound-unsettled-transition-v1'
   and source_evidence->>'transition_family'='SIGNED_CHAT_DEVELOPMENT_RECOVERY'
   and source_evidence->>'investigation_only'='true'
   and source_evidence->>'provider_effect_known'='false'
   and source_evidence->>'provider_effect_replayed'='false'
   and evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(source_evidence::text,'sha256'),'hex')
   and source_evidence=reality_internal.signed_chat_fenced_transition_evidence_v1(
    (source_evidence->>'trigger_id')::uuid,p_shift_id)))
  and (kind<>'SIGNED_INFRASTRUCTURE_PROVISIONING_FAILED' or (
   source_evidence->>'schema'='reality-signed-infrastructure-incident-v1'
   and source_evidence->>'owner_id'=s.owner_id::text
   and source_evidence->>'shift_id'=p_shift_id::text
   and source_evidence->>'investigation_only'='true'
   and source_evidence->>'root_cause_verified'='false'
   and source_evidence->>'original_job_completed'='false'
   and source_evidence->>'installation_authorized'='false'
   and source_evidence->>'production_changed'='false'
   and evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
      pg_catalog.convert_to(source_evidence::text,'UTF8')),'hex')
   and exists(select 1 from reality_internal.final_loop_pr_source_plans_v1 p
    join reality_internal.governed_employee_completion_warrants_v1 w
      on w.shift_id=p.shift_id and w.owner_id=p.owner_id and w.plan_fingerprint=p.plan_fingerprint
    join reality_internal.owner_internal_maintenance_jobs_v1 m
      on m.owner_id=p.owner_id and m.claimed_shift_id=p.shift_id and m.source_ref=p.source_ref
    join reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
      on h.maintenance_id=m.incident_id and h.owner_id=m.owner_id and h.shift_id=p.shift_id
      and h.source_ref=p.source_ref and h.existing_original_work_id=p.parent_original_work_id
    where p.owner_id=s.owner_id and p.shift_id=p_shift_id
     and p.parent_original_work_id=source_evidence->>'original_work_id'
     and p.source_ref=source_evidence->>'source_ref'
     and w.state='ACTIVE' and w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
     and m.original_job_completed=false and m.production_changed=false
     and exists(select 1 from pg_catalog.jsonb_array_elements(w.source_scope) ws
       where ws->>'maintenance_id'=m.incident_id::text and ws->>'source_ref'=m.source_ref
        and ws->>'origin_shift_id'=m.origin_shift_id::text
        and ws->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256))))
  -- New pre-dispatch evidence-only variant: reobserve the same current
  -- original and authority scope. Do not claim a stale or settled incident.
  and (kind<>'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    or source_evidence->>'schema' IS DISTINCT FROM 'reality-qualifier-architecture-blocker-v1'
    or (source_evidence->>'investigation_only'='true'
      and source_evidence->>'execution_authorized'='false'
      and source_evidence->>'installation_authorized'='false'
      and source_evidence->>'replay_authorized'='false'
      and evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(source_evidence::text,'UTF8')),'hex')
      and exists(select 1 from reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
       where d.owner_id=owner_shift_continuity_incidents_v1.owner_id
       and d.shift_id=owner_shift_continuity_incidents_v1.shift_id
       and d.evidence_key=owner_shift_continuity_incidents_v1.evidence_key
       and d.source_evidence->>'original_work_id'=owner_shift_continuity_incidents_v1.source_evidence->>'original_work_id'
       and d.source_evidence->>'source_ref'=owner_shift_continuity_incidents_v1.source_evidence->>'source_ref')))
  and (next_investigation_at is null or next_investigation_at<=clock_timestamp())
 order by first_detected_at limit 1 for update skip locked;
 if not found then return pg_catalog.jsonb_build_object(
  'status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);end if;
 update reality_internal.owner_shift_continuity_incidents_v1
 set phase='INVESTIGATION_CLAIMED',investigation_lease_id=gen_random_uuid(),
  investigation_claimed_at=clock_timestamp(),
  investigation_attempts=investigation_attempts+1,
  next_investigation_at=null,
  remediation_used_at=case when i.investigation_attempts=3 then clock_timestamp()
   else remediation_used_at end
 where incident_id=i.incident_id returning * into i;
 return pg_catalog.jsonb_build_object(
  'status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,
  'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
  'kind',i.kind,'source_claim_id',i.source_claim_id,
  'source_evidence',i.source_evidence,
  'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,
  'first_detected_at',i.first_detected_at,
  'investigation_attempt',i.investigation_attempts,
  'remediation_release_commit',i.remediation_release_commit,
  'remediation_ci_run_id',i.remediation_ci_run_id,
  'remediation_receipt_sha256',i.remediation_receipt_sha256,
  'previous_failure_reason',i.limitations,
  'failure_history',i.investigation_failure_history,
  'qualified_job_id',i.qualified_job_id,
  'failed_source_ref',coalesce(
   (select j.source_ref from reality_internal.owner_qualified_employee_evidence_jobs_v1 j
    where j.job_id=i.qualified_job_id and j.owner_id=i.owner_id and j.shift_id=i.shift_id),
   (select t.source_ref from reality_internal.employee_temporal_inquiries_v1 t
    where i.kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
     and t.claim_id=i.source_claim_id and t.owner_id=i.owner_id
     and t.phase='RECORDED' and t.provider_proof_sha256~'^sha256:[a-f0-9]{64}$'
    limit 1)),
  'failed_job_phase',(select j.phase from reality_internal.owner_qualified_employee_evidence_jobs_v1 j where j.job_id=i.qualified_job_id),
  'failed_job_blocker',(select j.blocker from reality_internal.owner_qualified_employee_evidence_jobs_v1 j where j.job_id=i.qualified_job_id),
  'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY',
  'model_inquiry_authorized',true,'new_original_jobs_created',0,
  'execution_authorized',false,'installation_authorized',false,
  'production_changed',false);
end $function$;
REVOKE ALL ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid) TO service_role;
COMMIT;
