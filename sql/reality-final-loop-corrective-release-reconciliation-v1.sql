-- Preserve the original signed corrective decision. Only an exact,
-- independently authorized successor release may inherit its unused budget.
-- The existing event receipt is the immutable transport reconciliation proof.
CREATE OR REPLACE FUNCTION reality_internal.final_loop_corrective_release_binding_v1(p_packet_id uuid,p_claim_id uuid)
RETURNS boolean LANGUAGE sql SET search_path TO '' AS $fn$
 SELECT EXISTS(
 SELECT 1 FROM reality_internal.final_loop_child_approval_packets_v1 packet
 JOIN reality_internal.governed_worker_release_approvals_v1 old
  ON old.claim_id::text=packet.corrective_recovery_approval->>'release_claim_id'
  AND old.release_sha=packet.corrective_recovery_approval->>'release_sha'
  AND old.owner_id=packet.owner_id AND old.shift_id=packet.shift_id
 JOIN reality_internal.governed_worker_release_approvals_v1 successor
  ON successor.claim_id=p_claim_id AND successor.owner_id=old.owner_id AND successor.shift_id=old.shift_id
 JOIN reality_internal.final_loop_resume_events_v1 e ON e.release_continuation_claim_id=successor.claim_id
  AND e.owner_id=packet.owner_id AND e.shift_id=packet.shift_id AND e.original_work_id=packet.parent_original_work_id
  AND e.source_ref=packet.source_ref
 CROSS JOIN LATERAL (SELECT e.predispatch_delivery_recovery_receipt AS v) h
 WHERE current_user IN ('postgres','service_role') AND packet.packet_id=p_packet_id
 AND old.state='CLAIMED_ONCE' AND successor.state='CLAIMED_ONCE'
 AND old.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' AND successor.capability_key=old.capability_key
 AND successor.provider_alias_observed_at>=successor.claimed_at
 AND old.provider_alias_observed_at>=old.claimed_at
 AND successor.provider_alias_observed_at>old.provider_alias_observed_at
 AND successor.provider_alias_observed_deployment_id=successor.runtime_scope->>'target_deployment_id'
 AND old.provider_alias_observed_deployment_id=old.runtime_scope->>'target_deployment_id'
 AND successor.scheduled_alias=old.scheduled_alias
 AND successor.runtime_scope->>'original_work_id'=packet.parent_original_work_id
 AND successor.runtime_scope->>'source_ref'=packet.source_ref
 AND successor.runtime_scope->>'plan_fingerprint'=old.runtime_scope->>'plan_fingerprint'
 AND successor.runtime_scope->>'continuity_root_id'=old.runtime_scope->>'continuity_root_id'
 AND successor.runtime_scope->>'continuity_head_sha256'=old.runtime_scope->>'continuity_head_sha256'
 AND successor.runtime_scope->>'continuity_revision'=old.runtime_scope->>'continuity_revision'
 AND successor.runtime_scope->>'qualifier_receipt_sha256'=old.runtime_scope->>'qualifier_receipt_sha256'
 AND successor.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND successor.runtime_scope->>'independent_gateway_ci_verified'='true'
 AND successor.runtime_scope->>'independent_qualification_branch_verified'='true'
 AND successor.runtime_scope->>'child_execution_enabled'='false'
 AND successor.runtime_scope->>'parent_delivery_enabled'='false'
 AND successor.runtime_scope->>'production_changed'='false'
 AND packet.corrective_recovery_approval->>'approval_receipt_sha256'=e.previous_receipt_sha256
 AND e.continuity_head_sha256=successor.runtime_scope->>'continuity_head_sha256'
 AND e.continuity_revision::text=successor.runtime_scope->>'continuity_revision'
 AND e.source_receipt_sha256=successor.runtime_scope->>'qualifier_receipt_sha256'
 AND h.v->>'schema'='reality-final-loop-corrective-release-delivery-reconciliation-v1'
 AND h.v->>'event_id'=e.event_id::text AND h.v->>'packet_id'=packet.packet_id::text
 AND h.v->>'original_work_id'=packet.parent_original_work_id
 AND h.v->>'event_causality_sha256'=e.event_causality_sha256
 AND h.v->>'previous_release_claim_id'=old.claim_id::text AND h.v->>'previous_release_sha'=old.release_sha
 AND h.v->>'successor_release_claim_id'=successor.claim_id::text AND h.v->>'successor_release_sha'=successor.release_sha
 AND h.v->>'corrective_approval_receipt_sha256'=packet.corrective_recovery_approval->>'approval_receipt_sha256'
 AND h.v->>'successor_release_approval_receipt_sha256'=successor.approval_receipt_sha256
 AND h.v->>'previous_http_status'='503' AND h.v->>'signed_worker_admitted'='false'
 AND h.v->>'model_invocation_replay_authorized'='false' AND h.v->>'new_owner_authority'='false'
 AND h.v->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((h.v-'receipt_sha256')::text,'UTF8')),'hex')
 )
$fn$;
REVOKE ALL ON FUNCTION reality_internal.final_loop_corrective_release_binding_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.final_loop_corrective_release_binding_v1(uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_bounded_release_chain_v1(p_claim uuid, p_head text, p_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; packet record; approval jsonb; proposal jsonb; v_head text:=p_head; v_rev bigint:=p_revision;
 base_rev bigint; edge record; step_count int:=0; max_steps int; receipt jsonb; last_entity text; last_receipt text; corrective jsonb; cq jsonb; corrective_anchor boolean:=false;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_claim IS NULL OR p_revision IS NULL
  OR coalesce(p_head,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 SELECT x.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 x
 WHERE x.claim_id=p_claim AND x.state='CLAIMED_ONCE'
  AND x.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND x.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND x.provider_alias_observed_at>=x.claimed_at
  AND x.provider_alias_observed_deployment_id=x.runtime_scope->>'target_deployment_id'
  AND x.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
  AND x.runtime_scope->>'exact_runtime_database_contract_verified'='true'
  AND x.runtime_scope->>'independent_gateway_ci_verified'='true'
  AND x.runtime_scope->>'independent_qualification_branch_verified'='true'
  AND x.runtime_scope->>'independent_transport_proof_sha256'~'^sha256:[a-f0-9]{64}$'
  AND x.runtime_scope->>'child_execution_enabled'='false'
  AND x.runtime_scope->>'parent_delivery_enabled'='false'
  AND x.runtime_scope->>'production_changed'='false'
  AND x.runtime_scope->>'continuity_revision'~'^[1-9][0-9]{0,8}$';
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT p.* INTO packet FROM reality_internal.final_loop_child_approval_packets_v1 p
 WHERE p.owner_id=a.owner_id AND p.shift_id=a.shift_id
  AND p.parent_original_work_id=a.runtime_scope->>'original_work_id'
  AND p.source_ref=a.runtime_scope->>'source_ref' AND p.state='EFFECT_RESERVED_RECONCILE_ONLY'
  AND p.authority_effect='READ_ONLY_INTERNAL_PR_REVIEW' AND p.same_obligation_recovery_approval IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL;END IF;
 approval:=packet.same_obligation_recovery_approval;proposal:=approval->'proposal';
 corrective:=packet.corrective_recovery_approval;cq:=corrective->'qualification';
 corrective_anchor:=coalesce(((corrective->>'release_claim_id'=a.claim_id::text
  AND corrective->>'release_sha'=a.release_sha) OR reality_internal.final_loop_corrective_release_binding_v1(packet.packet_id,a.claim_id))
  AND corrective->>'approved'='true'
  AND corrective->>'schema'='reality-final-loop-corrective-recovery-approval-v1'
  AND corrective->>'approval_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((corrective-'approval_receipt_sha256')::text,'UTF8')),'hex')
  AND cq->>'qualification_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((cq-'qualification_sha256')::text,'UTF8')),'hex')
  AND cq->>'prior_approval_receipt_sha256'=approval->>'approval_receipt_sha256'
  AND cq->>'owner_id'=a.owner_id::text AND cq->>'shift_id'=a.shift_id::text
  AND cq->>'packet_id'=packet.packet_id::text AND cq->>'plan_id'=packet.plan_id::text
  AND cq->>'original_work_id'=packet.parent_original_work_id AND cq->>'source_manifest_sha256'=packet.source_manifest_sha256
  AND cq->>'acceptance_contract_sha256'=packet.acceptance_contract_sha256
  AND cq->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
  AND cq->>'continuity_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
  AND cq->>'continuity_revision'=a.runtime_scope->>'continuity_revision'
  AND corrective->>'historical_invocation_replay_authorized'='false'
  AND cq->>'historical_invocation_replay_authorized'='false'
  AND corrective->>'additional_verify_calls'='0'
  AND pg_catalog.jsonb_typeof(cq->'rejections')='array'
  AND corrective->>'additional_prepare_calls'=pg_catalog.jsonb_array_length(cq->'rejections')::text
  AND cq->'budget'->>'additional_prepare_authority_required'=corrective->>'additional_prepare_calls',false);
 IF approval->>'schema' IS DISTINCT FROM 'reality-final-loop-same-obligation-recovery-approval-v1'
  OR approval->>'approval_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((approval-'approval_receipt_sha256')::text,'UTF8')),'hex')
  OR approval->>'proposal_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proposal::text,'UTF8')),'hex')
  OR approval->>'approved' IS DISTINCT FROM 'true' OR approval->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
  OR proposal->>'packet_id' IS DISTINCT FROM packet.packet_id::text OR proposal->>'plan_id' IS DISTINCT FROM packet.plan_id::text
  OR proposal->>'owner_id' IS DISTINCT FROM a.owner_id::text OR proposal->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR proposal->>'original_work_id' IS DISTINCT FROM packet.parent_original_work_id
  OR proposal->>'source_ref' IS DISTINCT FROM packet.source_ref
  OR proposal->>'source_manifest_sha256' IS DISTINCT FROM packet.source_manifest_sha256
  OR proposal->>'acceptance_contract_sha256' IS DISTINCT FROM packet.acceptance_contract_sha256
  OR proposal->>'prior_owner_approval_receipt_sha256' IS DISTINCT FROM packet.owner_approval_receipt_sha256
  OR proposal->>'continuity_root_id' IS DISTINCT FROM a.runtime_scope->>'continuity_root_id'
  OR (NOT corrective_anchor AND (proposal->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR proposal->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'))
  OR proposal->'terminal_recovery_history'->>'remaining_attempts' IS DISTINCT FROM '0'
  OR proposal->'terminal_recovery_history'->>'replay_permitted' IS DISTINCT FROM 'false'
  OR proposal->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
  OR proposal->>'new_budget_authorized' IS DISTINCT FROM 'false'
  OR pg_catalog.jsonb_typeof(proposal->'unfinished_scopes') IS DISTINCT FROM 'array'
 THEN RETURN NULL;END IF;
 base_rev:=(a.runtime_scope->>'continuity_revision')::bigint;
 max_steps:=2*CASE WHEN corrective_anchor THEN pg_catalog.jsonb_array_length(cq->'rejections') ELSE pg_catalog.jsonb_array_length(proposal->'unfinished_scopes') END;
 IF max_steps NOT BETWEEN 2 AND 126 OR v_rev<base_rev OR v_rev-base_rev>max_steps THEN RETURN NULL;END IF;
 WHILE v_rev>base_rev LOOP
  SELECT u.*,prior.lineage_hash AS previous_lineage,tr.receipt_sha256 AS transition_receipt,
    ev.event_id AS signed_event_id,run.run_id AS signed_run_id INTO edge
  FROM public.universe_events u
  JOIN public.universe_events prior ON prior.event_id=u.parent_event_id
    AND prior.continuity_root_id=u.continuity_root_id AND prior.worldline_id=u.worldline_id
  JOIN reality_internal.final_loop_transition_receipts_v1 tr ON tr.owner_id=a.owner_id AND tr.shift_id=a.shift_id
    AND tr.original_work_id=packet.parent_original_work_id AND tr.source_ref=packet.source_ref
    AND tr.continuity_root_id=u.continuity_root_id AND tr.continuity_head_sha256='sha256:'||prior.lineage_hash
    AND tr.expected_revision=v_rev-1 AND tr.worker_run_id::text=u.provenance->>'worker_run_id'
    AND tr.decision='SUSPEND' AND tr.reason_code='PROVIDER_EFFECT_UNCERTAIN'
  JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=tr.worker_run_id
    AND run.status='COMPLETED' AND run.finished_at IS NOT NULL
  JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=run.run_id
    AND ev.shift_id=a.shift_id AND ev.owner_id=a.owner_id AND ev.original_work_id=packet.parent_original_work_id
    AND ev.source_ref=packet.source_ref AND ev.continuity_head_sha256=tr.continuity_head_sha256
    AND ev.continuity_revision=tr.expected_revision AND ev.state='SHADOW_OBSERVED'
    AND ev.release_continuation_claim_id=a.claim_id AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'
    AND ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND ev.source_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
    AND ev.governed_wake_nonce IS NOT NULL AND ev.governed_wake_request_id IS NOT NULL
    AND ev.governed_wake_requested_at<=ev.governed_wake_queued_at AND ev.governed_wake_queued_at<=run.started_at
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
    AND wake.release_claim_id=a.claim_id AND wake.running_release_sha=a.release_sha AND wake.running_release_ref=a.release_ref
    AND wake.owner_id=a.owner_id AND wake.shift_id=a.shift_id AND wake.operating_lane='NORMAL_SIGNED_SHIFT'
    AND wake.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  WHERE 'sha256:'||u.lineage_hash=v_head AND u.continuity_root_id::text=a.runtime_scope->>'continuity_root_id'
    AND u.event_kind='OBSERVATION' AND u.epistemic_status='OBSERVED'
    AND u.entity_type IN ('reality_final_loop_invocation_observation_v1','reality_final_loop_independent_child_receipt_observation_v1')
    AND u.payload->>'owner_id'=a.owner_id::text AND u.payload->>'shift_id'=a.shift_id::text
    AND u.payload->>'original_work_id'=packet.parent_original_work_id AND u.payload->>'source_ref'=packet.source_ref
    AND u.payload->>'execution_authorized'='false' AND u.payload->>'original_job_completed'='false'
    AND u.payload->>'replay_authorized'='false' AND u.payload->>'production_changed'='false'
    AND u.payload->'terminal_recovery_history'=proposal->'terminal_recovery_history'
    AND u.payload->>'observation_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((u.payload->'invocation_observations')::text,'UTF8')),'hex')
    AND u.evidence_refs ? (u.payload->>'observation_sha256')
    AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
    AND u.provenance->'continuity_spine'->>'prior_lineage_hash'=prior.lineage_hash
    AND u.provenance->'continuity_spine'->>'source_event_id'=prior.event_id::text
    AND tr.receipt_sha256~'^sha256:[a-f0-9]{64}$'
    AND (u.entity_type='reality_final_loop_invocation_observation_v1' AND ev.ledger_return_condition_sha256 IS NOT NULL
      AND run.worker_stage='LEDGER_RETURN_RESPONSE_PUBLICATION'
      OR u.entity_type='reality_final_loop_independent_child_receipt_observation_v1' AND ev.ledger_return_condition_sha256 IS NULL
      AND run.worker_stage='WORKER_RESPONSE_PUBLICATION')
  LIMIT 1;
  IF NOT FOUND THEN RETURN NULL;END IF;
  IF edge.entity_type='reality_final_loop_independent_child_receipt_observation_v1' THEN
   receipt:=edge.payload->'independent_child_receipt';
   IF receipt->>'release_claim_id' IS DISTINCT FROM a.claim_id::text
    OR receipt->>'verifier_worker_run_id' IS DISTINCT FROM edge.signed_run_id::text
    OR receipt->>'prior_head_sha256' IS DISTINCT FROM 'sha256:'||edge.previous_lineage
    OR receipt->>'prior_revision' IS DISTINCT FROM (v_rev-1)::text
    OR receipt->>'independently_verified' IS DISTINCT FROM 'true'
    OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
     WHERE c.packet_id=packet.packet_id AND c.child_work_id=receipt->>'child_work_id'
      AND c.scope_sha256=receipt->>'scope_sha256' AND c.phase='INDEPENDENTLY_VERIFIED'
      AND c.independent_review_receipt_sha256=receipt->>'independent_review_receipt_sha256'
      AND c.canonical_verify_invocation_run_id=edge.signed_run_id AND c.canonical_verify_invocation_id::text=receipt->>'verify_invocation_id'
      AND c.canonical_prepare_invocation_id::text=receipt->>'prepare_invocation_id'
      AND c.historical_prepare_fence->>'continuation_approval_receipt_sha256'=approval->>'approval_receipt_sha256')
   THEN RETURN NULL;END IF;
  END IF;
  IF step_count=0 THEN last_entity:=edge.entity_type;last_receipt:=edge.transition_receipt;END IF;
  v_head:='sha256:'||edge.previous_lineage;v_rev:=v_rev-1;step_count:=step_count+1;
 END LOOP;
 IF v_head IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256' THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('release_claim_id',a.claim_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',packet.parent_original_work_id,'source_ref',packet.source_ref,'plan_id',packet.plan_id,'packet_id',packet.packet_id,
  'continuity_head_sha256',p_head,'continuity_revision',p_revision,'qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256',
  'approval_receipt_sha256',approval->>'approval_receipt_sha256','bounded_chain_steps',step_count,
  'corrective_approval_receipt_sha256',CASE WHEN corrective_anchor THEN corrective->>'approval_receipt_sha256' END,
  'last_entity_type',last_entity,'suspension_receipt_sha256',last_receipt,
  'execution_authorized',false,'replay_authorized',false,'production_changed',false);
END $function$
;
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_corrective_candidate_v1(p_shift_id uuid, p_plan_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; ap jsonb; q jsonb; g jsonb; ob jsonb; spine jsonb; c record; scope jsonb; rel record;
BEGIN
 IF current_user NOT IN ('postgres','service_role') THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.final_loop_child_approval_packets_v1 x
 WHERE x.shift_id=p_shift_id AND x.plan_id=p_plan_id AND x.state='EFFECT_RESERVED_RECONCILE_ONLY'
 AND x.authority_effect='READ_ONLY_INTERNAL_PR_REVIEW' AND x.corrective_recovery_approval IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL;END IF;
 ap:=a.corrective_recovery_approval;q:=ap->'qualification';
 IF ap->>'schema' IS DISTINCT FROM 'reality-final-loop-corrective-recovery-approval-v1'
 OR ap->>'approved' IS DISTINCT FROM 'true'
 OR ap->>'approval_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((ap-'approval_receipt_sha256')::text,'UTF8')),'hex')
 OR q->>'qualification_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((q-'qualification_sha256')::text,'UTF8')),'hex')
 OR q->>'packet_id' IS DISTINCT FROM a.packet_id::text OR q->>'owner_id' IS DISTINCT FROM a.owner_id::text
 OR q->>'shift_id' IS DISTINCT FROM p_shift_id::text OR q->>'plan_id' IS DISTINCT FROM p_plan_id::text
 OR q->>'original_work_id' IS DISTINCT FROM a.parent_original_work_id
 OR q->>'source_manifest_sha256' IS DISTINCT FROM a.source_manifest_sha256
 OR q->>'acceptance_contract_sha256' IS DISTINCT FROM a.acceptance_contract_sha256
 OR q->>'prior_approval_receipt_sha256' IS DISTINCT FROM a.same_obligation_recovery_approval->>'approval_receipt_sha256'
 OR ap->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
 OR q->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(q->'rejections') IS DISTINCT FROM 'array'
 OR ap->>'additional_prepare_calls' IS DISTINCT FROM pg_catalog.jsonb_array_length(q->'rejections')::text
 OR ap->>'additional_verify_calls' IS DISTINCT FROM '0'
 OR q->'budget'->>'additional_prepare_authority_required' IS DISTINCT FROM ap->>'additional_prepare_calls'
 THEN RETURN NULL;END IF;
 SELECT * INTO rel FROM reality_internal.governed_worker_release_approvals_v1 x
 WHERE ((x.claim_id::text=ap->>'release_claim_id' AND x.release_sha=ap->>'release_sha')
 OR reality_internal.final_loop_corrective_release_binding_v1(a.packet_id,x.claim_id))
 AND x.owner_id=a.owner_id AND x.shift_id=a.shift_id
 AND x.state='CLAIMED_ONCE' AND x.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND x.provider_alias_observed_at>=x.claimed_at
 AND x.provider_alias_observed_deployment_id=x.runtime_scope->>'target_deployment_id'
 AND x.runtime_scope->>'continuity_head_sha256'=q->>'continuity_head_sha256'
 AND x.runtime_scope->>'continuity_revision'=q->>'continuity_revision'
 AND x.runtime_scope->>'original_work_id'=a.parent_original_work_id AND x.runtime_scope->>'source_ref'=a.source_ref
 AND x.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND x.runtime_scope->>'independent_gateway_ci_verified'='true'
 AND x.runtime_scope->>'child_execution_enabled'='false' AND x.runtime_scope->>'parent_delivery_enabled'='false'
 AND x.runtime_scope->>'production_changed'='false'
 ORDER BY x.provider_alias_observed_at DESC LIMIT 1;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
 WHERE newer.owner_id=rel.owner_id AND newer.shift_id=rel.shift_id AND newer.capability_key=rel.capability_key
 AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>rel.provider_alias_observed_at)
 THEN RETURN NULL;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM a.owner_id::text
 OR g->>'continuity_root_id' IS DISTINCT FROM q->>'continuity_root_id'
 OR g->>'execution_authorized' IS DISTINCT FROM 'false' OR g->>'no_new_executable_authority' IS DISTINCT FROM 'true'
 OR g->>'original_job_completed' IS DISTINCT FROM 'false' OR g->>'production_changed' IS DISTINCT FROM 'false'
 OR g->>'worldline_parent_links_verified' IS DISTINCT FROM 'true' OR g->>'unverified_handoffs' IS DISTINCT FROM '0'
 THEN RETURN NULL;END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(g->'obligations') x
 WHERE x->>'original_work_id'=a.parent_original_work_id AND x->>'source_ref'=a.source_ref
 AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
 AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false';
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF reality_internal.read_final_loop_bounded_release_chain_v1(rel.claim_id,g->>'continuity_head_sha256',(g->>'revision')::bigint)->>'corrective_approval_receipt_sha256'
  IS DISTINCT FROM ap->>'approval_receipt_sha256' THEN RETURN NULL;END IF;
 spine:=ob->'execution_spine_readback';
 IF spine->>'status' IS DISTINCT FROM 'SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
 OR spine->>'canonical_return_committed' IS DISTINCT FROM 'true'
 OR spine->>'replay_authorized' IS DISTINCT FROM 'false'
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 ch
 WHERE ch.packet_id=a.packet_id AND (ch.phase IN ('ADMITTED','PREPARED','SOURCE_ARTIFACT_CHECKED')
 OR (ch.corrective_prepare_fence IS NOT NULL AND ch.phase<>'INDEPENDENTLY_VERIFIED')))
 THEN RETURN NULL;END IF;
 SELECT ch.*,x AS rejected INTO c FROM reality_internal.final_loop_child_review_work_v1 ch
 JOIN LATERAL pg_catalog.jsonb_array_elements(q->'rejections') x
 ON x->>'child_work_id'=ch.child_work_id AND x->>'scope_sha256'=ch.scope_sha256
 AND x->>'scope_index'=ch.scope_index::text
 AND x->>'rejected_invocation_id'=ch.canonical_prepare_invocation_id::text
 AND x->>'signed_worker_run_id'=ch.claimant_worker_run_id::text
 AND x->>'rejection_receipt_sha256'=ch.advisory_rejection_receipts->'PREPARE'->>'observation_receipt_sha256'
 WHERE ch.packet_id=a.packet_id AND ch.plan_id=a.plan_id AND ch.shift_id=p_shift_id AND ch.owner_id=a.owner_id
 AND ch.parent_original_work_id=a.parent_original_work_id AND ch.source_manifest_sha256=a.source_manifest_sha256
 AND ch.acceptance_contract_sha256=a.acceptance_contract_sha256 AND ch.corrective_prepare_fence IS NULL
 AND reality_internal.final_loop_known_prepare_rejection_returned_v1(ch.child_work_id,a.packet_id,spine)
 ORDER BY ch.scope_index LIMIT 1;
 IF NOT FOUND THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('child_work_id',c.child_work_id,'scope_index',c.scope_index,'scope_sha256',c.scope_sha256,
 'historical_invocation_id',c.canonical_prepare_invocation_id,'historical_worker_run_id',c.claimant_worker_run_id,
 'rejection_receipt_sha256',c.rejected->>'rejection_receipt_sha256',
 'proposal_sha256',q->>'qualification_sha256','approval_receipt_sha256',a.same_obligation_recovery_approval->>'approval_receipt_sha256',
 'corrective_approval_receipt_sha256',ap->>'approval_receipt_sha256','release_claim_id',rel.claim_id,
 'continuity_head_sha256',g->>'continuity_head_sha256','continuity_revision',g->'revision',
 'historical_invocation_replay_authorized',false,'new_original_admitted',false,'execution_authorized',false);
END $function$
;
CREATE OR REPLACE FUNCTION reality_internal.reconcile_final_loop_corrective_release_delivery_v1(p_event_id uuid,p_successor_claim_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE e record; old record; successor record; a record; l record; h record; g jsonb; o jsonb; ap jsonb; q jsonb; proof jsonb; digest text; c jsonb;
BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_DELIVERY_RECONCILIATION_ADMIN_ONLY';END IF;
 SELECT * INTO l FROM reality_internal.governed_preview_shift_worker_leases_v1 WHERE worker_key='preview-governed-employee-shift-worker' FOR UPDATE;
 IF NOT FOUND OR l.released_at IS NULL OR l.lease_expires_at>pg_catalog.clock_timestamp() THEN RETURN NULL;END IF;
 SELECT * INTO e FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=p_event_id FOR UPDATE;
 IF NOT FOUND OR e.state<>'SHADOW_PENDING' OR e.observed_at IS NOT NULL
 OR e.governed_wake_worker_run_id IS NOT NULL OR e.governed_wake_request_id IS NULL OR e.governed_wake_nonce IS NULL
 OR e.governed_wake_queued_at IS NULL OR e.predispatch_delivery_recovery_receipt IS NOT NULL
 OR e.signal_kind<>'QUALIFIER_PROOF_CHANGED' OR e.signal_next_action<>'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 OR e.ledger_return_condition_sha256 IS NOT NULL OR e.release_continuation_claim_id IS NULL
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 v WHERE v.shift_id=e.shift_id AND v.state='SHADOW_PENDING' AND v.event_id<>e.event_id)
 OR EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r WHERE r.started_at>=e.governed_wake_queued_at)
 THEN RETURN NULL;END IF;
 SELECT * INTO h FROM net._http_response WHERE id=e.governed_wake_request_id AND status_code=503
 AND timed_out=false AND error_msg IS NULL AND created>=e.governed_wake_queued_at;
 IF NOT FOUND OR h.content::jsonb IS DISTINCT FROM '{"ok":false,"error":"SHIFT_WORKER_PROVIDER_OR_DATABASE_UNVERIFIED","registered_capability_checkpoint":null,"work_completed":false,"installation_authorized":false,"production_changed":false}'::jsonb
 THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.final_loop_child_approval_packets_v1 WHERE owner_id=e.owner_id AND shift_id=e.shift_id
 AND parent_original_work_id=e.original_work_id AND source_ref=e.source_ref AND state='EFFECT_RESERVED_RECONCILE_ONLY'
 AND authority_effect='READ_ONLY_INTERNAL_PR_REVIEW' AND corrective_recovery_approval->>'approval_receipt_sha256'=e.previous_receipt_sha256 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 ap:=a.corrective_recovery_approval;q:=ap->'qualification';
 IF ap->>'approved' IS DISTINCT FROM 'true' OR ap->>'schema' IS DISTINCT FROM 'reality-final-loop-corrective-recovery-approval-v1'
 OR ap->>'approval_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((ap-'approval_receipt_sha256')::text,'UTF8')),'hex')
 OR ap->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false' OR ap->>'additional_verify_calls' IS DISTINCT FROM '0'
 OR q->>'qualification_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((q-'qualification_sha256')::text,'UTF8')),'hex')
 OR q->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256 OR q->>'continuity_revision' IS DISTINCT FROM e.continuity_revision::text
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c WHERE c.packet_id=a.packet_id AND (c.corrective_prepare_fence IS NOT NULL OR c.phase IN ('ADMITTED','PREPARED','SOURCE_ARTIFACT_CHECKED')))
 THEN RETURN NULL;END IF;
 SELECT * INTO old FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=e.release_continuation_claim_id
 AND claim_id::text=ap->>'release_claim_id' AND release_sha=ap->>'release_sha' AND owner_id=e.owner_id AND shift_id=e.shift_id
 AND state='CLAIMED_ONCE' AND capability_key=e.signal_next_action AND provider_alias_observed_at>=claimed_at;
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT * INTO successor FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=p_successor_claim_id
 AND owner_id=e.owner_id AND shift_id=e.shift_id AND state='CLAIMED_ONCE' AND capability_key=e.signal_next_action
 AND provider_alias_observed_at>=claimed_at AND provider_alias_observed_at>old.provider_alias_observed_at
 AND provider_alias_observed_deployment_id=runtime_scope->>'target_deployment_id'
 AND scheduled_alias=old.scheduled_alias AND runtime_scope->>'original_work_id'=e.original_work_id AND runtime_scope->>'source_ref'=e.source_ref
 AND runtime_scope->>'continuity_root_id'=q->>'continuity_root_id'
 AND runtime_scope->>'continuity_head_sha256'=e.continuity_head_sha256 AND runtime_scope->>'continuity_revision'=e.continuity_revision::text
 AND runtime_scope->>'qualifier_receipt_sha256'=e.source_receipt_sha256
 AND runtime_scope->>'exact_runtime_database_contract_verified'='true' AND runtime_scope->>'independent_gateway_ci_verified'='true'
 AND runtime_scope->>'independent_qualification_branch_verified'='true'
 AND runtime_scope->>'child_execution_enabled'='false' AND runtime_scope->>'parent_delivery_enabled'='false'
 AND runtime_scope->>'production_changed'='false';
 IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n WHERE n.owner_id=successor.owner_id AND n.shift_id=successor.shift_id AND n.capability_key=successor.capability_key AND n.state='CLAIMED_ONCE' AND n.provider_alias_observed_at>successor.provider_alias_observed_at)
 THEN RETURN NULL;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(e.shift_id);
 SELECT x INTO o FROM pg_catalog.jsonb_array_elements(g->'obligations') x WHERE x->>'original_work_id'=e.original_work_id AND x->>'source_ref'=e.source_ref
 AND x->>'qualifier_receipt_sha256'=e.source_receipt_sha256 AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
 AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false';
 IF NOT FOUND OR g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256 OR g->>'revision' IS DISTINCT FROM e.continuity_revision::text
 OR g->>'execution_authorized' IS DISTINCT FROM 'false' OR g->>'original_job_completed' IS DISTINCT FROM 'false'
 OR g->>'production_changed' IS DISTINCT FROM 'false'
 OR o->'execution_spine_readback'->>'canonical_return_committed' IS DISTINCT FROM 'true'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 sub WHERE sub.shift_id=e.shift_id AND sub.owner_id=e.owner_id AND sub.original_work_id=e.original_work_id AND sub.source_ref=e.source_ref AND sub.condition_kind=e.signal_kind AND sub.continuity_revision=e.continuity_revision AND sub.continuity_head_sha256=e.continuity_head_sha256 AND sub.subscribed_receipt_sha256=e.previous_receipt_sha256)
 THEN RETURN NULL;END IF;
 proof:=pg_catalog.jsonb_build_object('schema','reality-final-loop-corrective-release-delivery-reconciliation-v1',
 'event_id',e.event_id,'packet_id',a.packet_id,'original_work_id',e.original_work_id,'event_causality_sha256',e.event_causality_sha256,
 'previous_release_claim_id',old.claim_id,'previous_release_sha',old.release_sha,'successor_release_claim_id',successor.claim_id,'successor_release_sha',successor.release_sha,
 'corrective_approval_receipt_sha256',e.previous_receipt_sha256,'successor_release_approval_receipt_sha256',successor.approval_receipt_sha256,
 'previous_request_id',e.governed_wake_request_id,'previous_nonce_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(e.governed_wake_nonce::text,'UTF8')),'hex'),
 'previous_queued_at',e.governed_wake_queued_at,'previous_http_status',h.status_code,'response_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(h.content,'UTF8')),'hex'),
 'signed_worker_admitted',false,'model_invocation_replay_authorized',false,'new_owner_authority',false,'original_job_completed',false,'production_changed',false);
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex');
 UPDATE reality_internal.final_loop_resume_events_v1 SET predispatch_delivery_recovery_receipt=proof||pg_catalog.jsonb_build_object('receipt_sha256',digest),
 release_continuation_claim_id=successor.claim_id,governed_wake_request_id=NULL,governed_wake_nonce=NULL,governed_wake_queued_at=NULL,governed_wake_requested_at=pg_catalog.clock_timestamp()
 WHERE event_id=e.event_id AND governed_wake_worker_run_id IS NULL AND predispatch_delivery_recovery_receipt IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_DELIVERY_RACE';END IF;
 c:=reality_internal.read_final_loop_corrective_candidate_v1(e.shift_id,a.plan_id);
 IF c->>'release_claim_id' IS DISTINCT FROM successor.claim_id::text OR c->>'corrective_approval_receipt_sha256' IS DISTINCT FROM e.previous_receipt_sha256
 OR c->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_SUCCESSOR_CANDIDATE_NOT_QUALIFIED';END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_CORRECTIVE_EVENT_RECONCILED','event_id',e.event_id,'receipt_sha256',digest,'release_claim_id',successor.claim_id,'model_invocation_replay_authorized',false,'new_owner_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_final_loop_corrective_release_delivery_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
