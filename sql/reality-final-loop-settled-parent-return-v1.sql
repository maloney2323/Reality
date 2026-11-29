-- Update only the existing parent continuation reader. No new execution lane or authority.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_parent_continuation_v1(p_release_claim_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE a record; packet record; plan record; d record; g jsonb; ob jsonb; r jsonb; children_digest text; batch_digest text; verified_count int; stage text; prior text;
BEGIN
 IF current_user NOT IN ('postgres','service_role') THEN RETURN NULL;END IF;
 SELECT x.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE x.claim_id=p_release_claim_id AND x.state='CLAIMED_ONCE'
 AND x.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND x.provider_alias_observed_at>=x.claimed_at AND x.provider_alias_observed_deployment_id=x.runtime_scope->>'target_deployment_id'
 AND x.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
 AND x.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND x.runtime_scope->>'independent_gateway_ci_verified'='true'
 AND x.runtime_scope->>'independent_qualification_branch_verified'='true'
 AND x.runtime_scope->>'child_execution_enabled'='false' AND x.runtime_scope->>'parent_delivery_enabled'='false'
 AND x.runtime_scope->>'production_changed'='false'
 AND x.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
 AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.planned_end_at>pg_catalog.clock_timestamp()
 AND w.state='ACTIVE' AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=x.runtime_scope->>'source_ref')
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
 WHERE newer.owner_id=x.owner_id AND newer.shift_id=x.shift_id AND newer.capability_key=x.capability_key
 AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>x.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT * INTO packet FROM reality_internal.final_loop_child_approval_packets_v1 x
 WHERE x.owner_id=a.owner_id AND x.shift_id=a.shift_id AND x.parent_original_work_id=a.runtime_scope->>'original_work_id'
 AND x.source_ref=a.runtime_scope->>'source_ref' AND x.state='EFFECT_RESERVED_RECONCILE_ONLY'
 AND x.authority_effect='READ_ONLY_INTERNAL_PR_REVIEW' AND x.owner_approval_receipt_sha256~'^sha256:[a-f0-9]{64}$';
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT * INTO plan FROM reality_internal.final_loop_pr_source_plans_v1 x
 WHERE x.plan_id=packet.plan_id AND x.owner_id=packet.owner_id AND x.shift_id=packet.shift_id
 AND x.parent_original_work_id=packet.parent_original_work_id AND x.source_ref=packet.source_ref
 AND x.source_manifest_sha256=packet.source_manifest_sha256;
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(a.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM a.owner_id::text OR g->>'shift_id' IS DISTINCT FROM a.shift_id::text
 OR g->>'continuity_root_id' IS DISTINCT FROM a.runtime_scope->>'continuity_root_id'
 OR g->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
 OR g->>'revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
 OR g->>'worldline_parent_links_verified' IS DISTINCT FROM 'true' OR g->>'unverified_handoffs' IS DISTINCT FROM '0'
 OR g->>'execution_authorized' IS DISTINCT FROM 'false' OR g->>'production_changed' IS DISTINCT FROM 'false'
 THEN RETURN NULL;END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(g->'obligations') x
 WHERE x->>'original_work_id'=packet.parent_original_work_id AND x->>'source_ref'=packet.source_ref
 AND x->>'qualifier_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
 AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
 AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false';
 IF NOT FOUND THEN RETURN NULL;END IF;
 -- Settled parent evidence cannot re-enter the BLOCKED-only admission
 -- digest. Qualify only the receipt return using existing immutable proof.
 SELECT delivery.* INTO d FROM reality_internal.final_loop_parent_deliveries_v1 delivery
 WHERE delivery.plan_id=plan.plan_id AND delivery.packet_id=packet.packet_id AND delivery.status='SETTLED';
 IF FOUND THEN
  IF d.owner_id IS DISTINCT FROM packet.owner_id OR d.shift_id IS DISTINCT FROM packet.shift_id
   OR d.parent_original_work_id IS DISTINCT FROM packet.parent_original_work_id
   OR d.source_ref IS DISTINCT FROM packet.source_ref
   OR d.source_manifest_sha256 IS DISTINCT FROM packet.source_manifest_sha256
   OR d.source_head_sha IS DISTINCT FROM plan.source_head_sha
   OR d.acceptance_contract_sha256 IS DISTINCT FROM packet.acceptance_contract_sha256
   OR d.settled_at IS NULL OR d.original_settlement_receipt_id IS NULL
   OR d.provider_comment_id IS NULL OR d.provider_comment_url IS NULL
   OR d.owner_approved_at IS NULL OR coalesce(d.owner_publication_receipt_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
   OR coalesce(d.cross_scope_receipt_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
   OR coalesce(d.delivery_body_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
   OR d.independent_provider_body_sha256 IS DISTINCT FROM d.delivery_body_sha256
   OR d.independent_verifier_worker_run_id IS NULL OR d.publisher_worker_run_id IS NULL
   OR d.independent_verifier_worker_run_id=d.publisher_worker_run_id
   OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 s
     WHERE s.run_id=d.independent_verifier_worker_run_id AND s.status='COMPLETED' AND s.finished_at IS NOT NULL)
   OR NOT EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 o
     WHERE o.shift_id=d.shift_id AND o.owner_id=d.owner_id AND o.original_work_id=d.parent_original_work_id
      AND o.source_ref=d.source_ref AND o.phase='SETTLED' AND o.settlement_receipt_id=d.original_settlement_receipt_id
      AND o.provider_comment_id=d.provider_comment_id AND o.provider_comment_url=d.provider_comment_url
      AND o.independent_provider_digest=d.delivery_body_sha256)
   OR NOT EXISTS(SELECT 1 FROM public.universe_events goal JOIN public.universe_events outcome
     ON outcome.event_id=d.universe_outcome_event_id AND outcome.parent_event_id=goal.event_id
     WHERE goal.event_id=d.universe_goal_event_id AND goal.epistemic_status='VERIFIED' AND goal.event_kind='WORK'
      AND goal.continuity_root_id=d.shift_id AND goal.worldline_id=d.plan_id
      AND goal.payload->>'original_work_id'=d.parent_original_work_id
      AND goal.payload->>'owner_id'=d.owner_id::text
      AND goal.payload->>'acceptance_contract_sha256'=d.acceptance_contract_sha256
      AND outcome.epistemic_status='VERIFIED' AND outcome.event_kind='OUTCOME'
      AND outcome.entity_type='reality_final_loop_verified_original_outcome_v1'
      AND outcome.continuity_root_id=d.shift_id AND outcome.worldline_id=d.plan_id
      AND outcome.payload->>'schema'='reality-final-loop-verified-pr-review-outcome-v1'
      AND outcome.payload->>'original_work_id'=d.parent_original_work_id
      AND outcome.payload->>'owner_id'=d.owner_id::text AND outcome.payload->>'shift_id'=d.shift_id::text
      AND outcome.payload->>'source_ref'=d.source_ref AND outcome.payload->>'source_head_sha'=d.source_head_sha
      AND outcome.payload->>'source_manifest_sha256'=d.source_manifest_sha256
      AND outcome.payload->>'acceptance_contract_sha256'=d.acceptance_contract_sha256
      AND outcome.payload->>'provider_comment_url'=d.provider_comment_url
      AND outcome.payload->>'provider_comment_body_sha256'=d.delivery_body_sha256
      AND outcome.payload->>'owner_publication_receipt_sha256'=d.owner_publication_receipt_sha256
      AND outcome.payload->>'independent_cross_scope_receipt_sha256'=d.cross_scope_receipt_sha256
      AND outcome.payload->>'independent_verifier_worker_run_id'=d.independent_verifier_worker_run_id::text
      AND outcome.payload->>'independent_outcome_verified'='true'
      AND outcome.payload->>'original_job_completed'='true' AND outcome.payload->>'production_changed'='false'
      AND outcome.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
       public.reality_continuity_canonical_json_v1(outcome.payload),'UTF8')),'hex'))
   OR EXISTS(SELECT 1 FROM public.universe_events already
      WHERE already.continuity_root_id=(g->>'continuity_root_id')::uuid
       AND already.entity_type='reality_final_loop_verified_cross_worldline_return_v1'
       AND already.payload->>'delivery_id'=d.delivery_id::text)
   OR EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c WHERE c.plan_id=plan.plan_id
      AND (c.packet_id<>packet.packet_id OR c.phase<>'INDEPENDENTLY_VERIFIED'
       OR c.independent_review_receipt_sha256 IS NULL OR NOT EXISTS(SELECT 1
       FROM pg_catalog.jsonb_array_elements(ob->'independent_child_receipt_readback') z
       WHERE z->'receipt'->>'independent_review_receipt_sha256'=c.independent_review_receipt_sha256)))
  THEN RETURN NULL;END IF;
  SELECT count(*),'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_agg(
    pg_catalog.jsonb_build_object('scope_index',c.scope_index,'child_work_id',c.child_work_id,'receipt',c.independent_review_receipt_sha256)
    ORDER BY c.scope_index)::text,'UTF8')),'hex')
  INTO verified_count,children_digest FROM reality_internal.final_loop_child_review_work_v1 c
  WHERE c.plan_id=plan.plan_id AND c.packet_id=packet.packet_id AND c.phase='INDEPENDENTLY_VERIFIED';
  IF verified_count<>plan.proposed_scope_count THEN RETURN NULL;END IF;
  stage:='RETURN';
  prior:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    d.original_settlement_receipt_id::text||'|'||d.cross_scope_receipt_sha256,'UTF8')),'hex');
  RETURN pg_catalog.jsonb_build_object('stage',stage,'owner_id',packet.owner_id,'shift_id',packet.shift_id,
   'plan_id',plan.plan_id,'packet_id',packet.packet_id,'original_work_id',packet.parent_original_work_id,'source_ref',packet.source_ref,
   'source_manifest_sha256',packet.source_manifest_sha256,'source_head_sha',plan.source_head_sha,'acceptance_contract_sha256',packet.acceptance_contract_sha256,
   'release_claim_id',a.claim_id,'release_sha',a.release_sha,'continuity_root_id',g->>'continuity_root_id',
   'continuity_head_sha256',g->>'continuity_head_sha256','continuity_revision',g->'revision',
   'qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256','current_qualifier_receipt_sha256',ob->>'qualifier_receipt_sha256',
   'parent_settlement_receipt_id',d.original_settlement_receipt_id,'delivery_id',d.delivery_id,
   'prior_receipt_sha256',prior,'child_receipts_sha256',children_digest,'verified_children',verified_count,
   'cross_scope_verified',true,'new_authority_granted',false,'original_job_completed',false,'production_changed',false);
 END IF;
 -- Only a receipt-only settled RETURN may survive a changed qualifier.
 -- Every non-settled parent execution still requires its exact release digest.
 IF ob->>'qualifier_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'qualifier_receipt_sha256'
 THEN RETURN NULL;END IF;
 r:=public.reality_read_final_loop_child_recovery_v1(packet.shift_id,packet.plan_id);
 IF r->>'status' IS DISTINCT FROM 'FINAL_LOOP_CANONICAL_CHILD_RECOVERY_PROOF_NOT_PARENT_SETTLEMENT'
 OR r->>'independent_service_readback_verified' IS DISTINCT FROM 'true'
 OR r->'capacity'->>'independently_attested' IS DISTINCT FROM 'true'
 OR r->>'provider_effect_uncertain' IS DISTINCT FROM 'false'
 OR r->>'acceptance_contract_sha256' IS DISTINCT FROM packet.acceptance_contract_sha256
 OR pg_catalog.jsonb_array_length(r->'children')<>plan.proposed_scope_count
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c WHERE c.plan_id=plan.plan_id
 AND (c.packet_id<>packet.packet_id OR c.phase<>'INDEPENDENTLY_VERIFIED'
 OR c.independent_review_receipt_sha256 IS NULL OR NOT EXISTS(SELECT 1
 FROM pg_catalog.jsonb_array_elements(ob->'independent_child_receipt_readback') z
 WHERE z->'receipt'->>'independent_review_receipt_sha256'=c.independent_review_receipt_sha256)))
 THEN RETURN NULL;END IF;
 SELECT count(*),'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_agg(
 pg_catalog.jsonb_build_object('scope_index',c.scope_index,'child_work_id',c.child_work_id,'receipt',c.independent_review_receipt_sha256) ORDER BY c.scope_index)::text,'UTF8')),'hex')
 INTO verified_count,children_digest FROM reality_internal.final_loop_child_review_work_v1 c
 WHERE c.plan_id=plan.plan_id AND c.packet_id=packet.packet_id AND c.phase='INDEPENDENTLY_VERIFIED';
 IF verified_count<>plan.proposed_scope_count THEN RETURN NULL;END IF;
 SELECT * INTO d FROM reality_internal.final_loop_parent_deliveries_v1 WHERE plan_id=plan.plan_id AND packet_id=packet.packet_id;
 IF FOUND THEN
  IF d.owner_id<>packet.owner_id OR d.shift_id<>packet.shift_id OR d.parent_original_work_id<>packet.parent_original_work_id
   OR d.source_ref<>packet.source_ref OR d.source_manifest_sha256<>packet.source_manifest_sha256
   OR d.acceptance_contract_sha256<>packet.acceptance_contract_sha256
   OR d.cross_scope_receipt_sha256 IS DISTINCT FROM r->'cross_scope'->>'receipt_sha256'
   OR r->'cross_scope'->>'independently_verified' IS DISTINCT FROM 'true' THEN RETURN NULL;END IF;
  IF d.status='APPROVED_ONCE' AND d.publication_claim_id IS NULL AND d.owner_publication_receipt_sha256~'^sha256:[a-f0-9]{64}$' THEN
   stage:='PUBLISH';prior:=d.owner_publication_receipt_sha256;
  ELSIF d.status='POST_RESERVED_RECONCILE_ONLY' AND d.publication_claim_id IS NOT NULL
   AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 s WHERE s.run_id=d.publisher_worker_run_id AND s.status IN ('COMPLETED','FAILED') AND s.finished_at IS NOT NULL) THEN
   stage:='VERIFY';prior:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(d.publication_claim_id::text||'|'||d.owner_publication_receipt_sha256,'UTF8')),'hex');
  ELSIF d.status='SETTLED' AND d.original_settlement_receipt_id IS NOT NULL
   AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 s WHERE s.run_id=d.independent_verifier_worker_run_id AND s.status='COMPLETED' AND s.finished_at IS NOT NULL) THEN
   stage:='RETURN';prior:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(d.original_settlement_receipt_id::text||'|'||d.cross_scope_receipt_sha256,'UTF8')),'hex');
  ELSE RETURN NULL;END IF;
 ELSE
  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_parent_integration_batches_v1 i WHERE i.plan_id=plan.plan_id AND i.phase NOT IN ('READY','VERIFIED')) THEN RETURN NULL;END IF;
  SELECT 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(coalesce(pg_catalog.jsonb_agg(
    pg_catalog.jsonb_build_object('batch_index',i.batch_index,'receipt',i.cross_scope_receipt_sha256) ORDER BY i.batch_index),'[]'::jsonb)::text,'UTF8')),'hex')
  INTO batch_digest FROM reality_internal.final_loop_parent_integration_batches_v1 i WHERE i.plan_id=plan.plan_id AND i.phase='VERIFIED';
  stage:='INTEGRATE_PREPARE';
  prior:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(children_digest||'|'||batch_digest,'UTF8')),'hex');
 END IF;
 RETURN pg_catalog.jsonb_build_object('stage',stage,'owner_id',packet.owner_id,'shift_id',packet.shift_id,
 'plan_id',packet.plan_id,'packet_id',packet.packet_id,'original_work_id',packet.parent_original_work_id,'source_ref',packet.source_ref,
 'source_manifest_sha256',packet.source_manifest_sha256,'source_head_sha',plan.source_head_sha,'acceptance_contract_sha256',packet.acceptance_contract_sha256,
 'release_claim_id',a.claim_id,'release_sha',a.release_sha,'continuity_root_id',g->>'continuity_root_id',
 'continuity_head_sha256',g->>'continuity_head_sha256','continuity_revision',g->'revision','qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256',
 'prior_receipt_sha256',prior,'child_receipts_sha256',children_digest,'verified_children',verified_count,
 'cross_scope_verified',coalesce((r->'cross_scope'->>'independently_verified')::boolean,false),
 'new_authority_granted',false,'original_job_completed',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_parent_continuation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_parent_continuation_v1(uuid) TO service_role;

-- Existing event staging: only the settled evidence return may retire a proven unconsumed obsolete signal.
CREATE OR REPLACE FUNCTION reality_internal.stage_final_loop_parent_continuation_v1(p_release_claim_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE s jsonb; sub record; fresh uuid; causal text; stale record; history jsonb;
BEGIN
 s:=reality_internal.read_final_loop_parent_continuation_v1(p_release_claim_id);
 IF s IS NULL THEN RETURN NULL;END IF;
 IF s->>'stage'='RETURN' THEN
  -- Preserve a later unconsumed maintenance signal as history; it cannot
  -- outrank an independently settled original. Never retire a dispatched
  -- event, a distinct original, a different revision, or unknown effects.
  SELECT * INTO sub FROM reality_internal.final_loop_resume_conditions_v1 c
   WHERE c.owner_id::text=s->>'owner_id' AND c.shift_id::text=s->>'shift_id'
    AND c.original_work_id=s->>'original_work_id' AND c.source_ref=s->>'source_ref'
    AND c.condition_kind='QUALIFIER_PROOF_CHANGED' AND c.state IN ('SUSPENDED','SHADOW_SIGNALED')
    AND c.continuity_head_sha256=s->>'continuity_head_sha256'
    AND c.continuity_revision::text=s->>'continuity_revision' FOR UPDATE;
  IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.shift_id=sub.shift_id AND e.original_work_id=sub.original_work_id
     AND e.parent_continuation_stage='RETURN' AND e.previous_receipt_sha256=s->>'prior_receipt_sha256')
  THEN RETURN NULL;END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=sub.shift_id AND e.state='SHADOW_PENDING') THEN
   IF current_user<>'postgres' OR sub.state<>'SHADOW_SIGNALED' THEN RETURN NULL;END IF;
   SELECT * INTO stale FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.shift_id=sub.shift_id AND e.owner_id=sub.owner_id AND e.original_work_id=sub.original_work_id
     AND e.source_ref=sub.source_ref AND e.state='SHADOW_PENDING' AND e.observed_at IS NULL
     AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
     AND e.signal_next_action='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
     AND e.continuity_head_sha256=sub.continuity_head_sha256 AND e.continuity_revision=sub.continuity_revision
     AND e.source_receipt_sha256=s->>'current_qualifier_receipt_sha256'
     AND e.source_receipt_sha256=sub.last_signaled_receipt_sha256
     AND e.previous_receipt_sha256=sub.subscribed_receipt_sha256
     AND e.release_continuation_claim_id IS NULL AND e.parent_continuation_stage IS NULL
     AND e.ledger_return_condition_sha256 IS NULL AND e.governed_wake_request_id IS NULL
     AND e.governed_wake_nonce IS NULL AND e.governed_wake_queued_at IS NULL
     AND e.governed_wake_worker_run_id IS NULL AND e.predispatch_delivery_recovery_receipt IS NULL
     AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
       e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
       e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
    FOR UPDATE;
   IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
       WHERE e.shift_id=sub.shift_id AND e.state='SHADOW_PENDING' AND e.event_id<>stale.event_id)
   THEN RETURN NULL;END IF;
   history:=pg_catalog.jsonb_build_object('schema','reality-final-loop-settled-parent-obsolete-predispatch-signal-v1',
    'event_id',stale.event_id,'original_work_id',stale.original_work_id,'source_ref',stale.source_ref,
    'source_receipt_sha256',stale.source_receipt_sha256,'previous_receipt_sha256',stale.previous_receipt_sha256,
    'continuity_head_sha256',stale.continuity_head_sha256,'continuity_revision',stale.continuity_revision,
    'parent_settlement_receipt_id',s->>'parent_settlement_receipt_id','delivery_id',s->>'delivery_id',
    'successor_release_claim_id',p_release_claim_id,'no_worker_dispatched',true,'new_authority_granted',false,
    'replay_authorized',false,'production_changed',false);
   UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_STALE',
    predispatch_delivery_recovery_receipt=history||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(history::text,'UTF8')),'hex'))
    WHERE event_id=stale.event_id AND state='SHADOW_PENDING' AND governed_wake_request_id IS NULL
     AND governed_wake_worker_run_id IS NULL AND predispatch_delivery_recovery_receipt IS NULL;
   IF NOT FOUND THEN RAISE EXCEPTION 'SETTLED_PARENT_OBSOLETE_SIGNAL_RACE';END IF;
  END IF;
  UPDATE reality_internal.final_loop_resume_conditions_v1 SET state='SUSPENDED',updated_at=pg_catalog.clock_timestamp()
   WHERE shift_id=sub.shift_id AND original_work_id=sub.original_work_id AND condition_kind=sub.condition_kind;
 END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id::text=s->>'shift_id'
 AND (e.state='SHADOW_PENDING' OR (e.original_work_id=s->>'original_work_id'
 AND e.parent_continuation_stage=s->>'stage' AND e.previous_receipt_sha256=s->>'prior_receipt_sha256'))) THEN RETURN NULL;END IF;
 SELECT * INTO sub FROM reality_internal.final_loop_resume_conditions_v1 c
 WHERE c.owner_id::text=s->>'owner_id' AND c.shift_id::text=s->>'shift_id' AND c.original_work_id=s->>'original_work_id'
 AND c.source_ref=s->>'source_ref' AND c.condition_kind='QUALIFIER_PROOF_CHANGED' AND c.state='SUSPENDED'
 AND c.continuity_head_sha256=s->>'continuity_head_sha256' AND c.continuity_revision::text=s->>'continuity_revision' FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=sub.shift_id AND e.state='SHADOW_PENDING') THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_conditions_v1 SET subscribed_receipt_sha256=s->>'prior_receipt_sha256',updated_at=pg_catalog.clock_timestamp()
 WHERE shift_id=sub.shift_id AND original_work_id=sub.original_work_id AND condition_kind=sub.condition_kind;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(sub.shift_id::text||'|'||sub.original_work_id||'|'||sub.continuity_head_sha256||'|'||sub.continuity_revision::text||'|'||(s->>'prior_receipt_sha256')||'|'||(s->>'qualifier_receipt_sha256'),'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,source_receipt_sha256,
 previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,signal_next_action,release_continuation_claim_id,parent_continuation_stage)
 VALUES(sub.shift_id,sub.owner_id,sub.original_work_id,sub.source_ref,'QUALIFIER_PROOF_CHANGED',s->>'qualifier_receipt_sha256',
 s->>'prior_receipt_sha256',causal,sub.continuity_head_sha256,sub.continuity_revision,'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',p_release_claim_id,s->>'stage')
 ON CONFLICT DO NOTHING RETURNING event_id INTO fresh;
 IF fresh IS NULL THEN RAISE EXCEPTION 'FINAL_LOOP_PARENT_CONTINUATION_DUPLICATE';END IF;
 RETURN fresh;
END $function$;
REVOKE ALL ON FUNCTION reality_internal.stage_final_loop_parent_continuation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.stage_final_loop_parent_continuation_v1(uuid) TO service_role;

-- Existing notifier: exact settled evidence-only continuation, no new transport.
CREATE OR REPLACE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid DEFAULT NULL::uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w record; l record; e record; target text; token text; bypass text;
        req bigint; now_at timestamptz:=pg_catalog.clock_timestamp(); is_start boolean;
        approved_sha text; nonce uuid; wake_event_id uuid; release_claim uuid; review_release boolean:=false;
BEGIN
 -- Reuse the existing Vault credentials; never expose or copy their values.
 -- Transport is deliberately inert until an independently qualified canonical
 -- release is activated, its completed signed worker receipt is observed, and
 -- the exact release is pinned in the canonical transport configuration.
 SELECT max(decrypted_secret) FILTER (WHERE name='reality_final_loop_canonical_worker_url_v1'),
        max(decrypted_secret) FILTER (WHERE name='reality_riley_preview_worker_token_20261107'),
        max(decrypted_secret) FILTER (WHERE name='reality_riley_preview_vercel_bypass_20261107'),
        max(decrypted_secret) FILTER (WHERE name='reality_final_loop_canonical_worker_release_sha_v1')
 INTO target,token,bypass,approved_sha FROM vault.decrypted_secrets
 WHERE name IN ('reality_final_loop_canonical_worker_url_v1','reality_riley_preview_worker_token_20261107',
 'reality_riley_preview_vercel_bypass_20261107','reality_final_loop_canonical_worker_release_sha_v1');
 IF token IS NULL OR token !~ '^[a-f0-9]{64}$'
 OR bypass IS NULL OR length(bypass)<10 THEN RETURN NULL; END IF;
 -- Never preempt the actual running worker. The release trigger drains a new
 -- event after its lease is released, not after an arbitrary cooldown.
 SELECT * INTO l FROM reality_internal.governed_preview_shift_worker_leases_v1
 WHERE worker_key='preview-governed-employee-shift-worker' FOR UPDATE;
 -- Refresh the clock after waiting for the lease row: a release may have
 -- committed while this notifier was waiting for that same row lock.
 IF FOUND AND l.lease_expires_at>pg_catalog.clock_timestamp() THEN RETURN NULL;END IF;
 now_at:=pg_catalog.clock_timestamp();
 IF (SELECT count(*) FROM reality_internal.governed_employee_shifts_v1 s
     JOIN reality_internal.governed_employee_completion_warrants_v1 x
       ON x.shift_id=s.shift_id AND x.owner_id=s.owner_id AND x.plan_fingerprint=s.plan_fingerprint
     WHERE s.closed_at IS NULL AND s.authorized_at IS NOT NULL
       AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
       AND s.planned_start_at<=now_at AND s.planned_end_at='infinity'::timestamptz
       AND x.state='ACTIVE')<>1 THEN RETURN NULL; END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE (p_shift_id IS NULL OR x.shift_id=p_shift_id)
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
  AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=now_at AND s.planned_end_at='infinity'::timestamptz
  AND x.state='ACTIVE' AND x.mode IN ('UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',
   'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')
  AND x.plan_fingerprint ~ '^sha256:[a-f0-9]{64}$'
 FOR UPDATE OF x SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- A verified one-use review release supplies its own pinned alias/commit.
 -- The provider GET readback is recorded only by the trusted release
 -- controller after delivery. The receiver still must attest before work.
 SELECT a.claim_id,a.release_sha INTO release_claim,approved_sha
 FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=w.owner_id AND a.shift_id=w.shift_id
 AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND a.state='CLAIMED_ONCE' AND a.claim_id IS NOT NULL
 AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.provider_alias_observed_at>=a.claimed_at
 AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false'
 AND a.runtime_scope->>'parent_delivery_enabled'='false'
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  review_release:=true;
  target:='https://'||'reality-signed-worker-maloney2323-5310s-projects.vercel.app'||'/api/reality/governed-employee-shift-worker';
 ELSE
 -- Legacy releases still require their existing Vault pin and completed witness.
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_canonical_worker_url_v1'),
        max(decrypted_secret) FILTER(WHERE name='reality_final_loop_canonical_worker_release_sha_v1')
 INTO target,approved_sha FROM vault.decrypted_secrets
 WHERE name IN('reality_final_loop_canonical_worker_url_v1','reality_final_loop_canonical_worker_release_sha_v1');
 IF target IS DISTINCT FROM 'https://reality-signed-worker-maloney2323-5310s-projects.vercel.app/api/reality/governed-employee-shift-worker'
 OR approved_sha IS NULL OR approved_sha !~ '^[a-f0-9]{40}$' THEN RETURN NULL; END IF;
 SELECT a.claim_id INTO release_claim FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.release_sha=approved_sha
 AND a.state='CLAIMED_ONCE' AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 AND EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v
   JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=v.worker_run_id
   WHERE v.release_claim_id=a.claim_id AND v.owner_id=w.owner_id AND v.shift_id=w.shift_id
   AND v.running_release_sha=a.release_sha AND v.running_release_ref=a.release_ref
   AND a.capability_key=ANY(v.registered_capabilities) AND run.status='COMPLETED'
   AND run.worker_stage='WORKER_RESPONSE_PUBLICATION' AND run.finished_at IS NOT NULL)
 ORDER BY a.claimed_at DESC LIMIT 1;
 IF NOT FOUND THEN RETURN NULL;END IF;
 END IF;
 is_start:=NOT review_release AND w.governed_start_requested_at IS NOT NULL AND w.governed_start_request_id IS NULL
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shift_worker_pulses_v1 p
   WHERE p.shift_id=w.shift_id AND p.owner_id=w.owner_id
    AND p.last_worker_seen_at>=w.governed_start_requested_at);
 IF NOT is_start THEN
  -- Reuse the existing event inbox; one new current source receipt is a hint.
  -- The receiver MUST run the shared Continuity guard and governed policy again.
  SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
  JOIN reality_internal.final_loop_resume_conditions_v1 c
   ON c.owner_id=ev.owner_id AND c.shift_id=ev.shift_id AND c.original_work_id=ev.original_work_id
    AND c.source_ref=ev.source_ref AND c.condition_kind=ev.signal_kind
    AND c.continuity_revision=ev.continuity_revision
    AND c.continuity_head_sha256=ev.continuity_head_sha256
    AND c.subscribed_receipt_sha256=ev.previous_receipt_sha256
  WHERE ev.shift_id=w.shift_id AND ev.owner_id=w.owner_id AND ev.state='SHADOW_PENDING'
   AND ev.governed_wake_requested_at IS NOT NULL AND ev.governed_wake_request_id IS NULL
   AND (ev.release_continuation_claim_id IS NULL OR (review_release AND ev.release_continuation_claim_id=release_claim))
   AND ev.source_receipt_sha256<>ev.previous_receipt_sha256
   AND (NOT review_release OR (
    ((ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM')
     OR (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND ev.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim))
    AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
     WHERE a.claim_id=release_claim AND a.runtime_scope->>'original_work_id'=ev.original_work_id
     AND a.runtime_scope->>'source_ref'=ev.source_ref)))
   -- A distinct current qualifier receipt at a terminal boundary can request
   -- evidence-only investigation. The worker MUST preserve the hard budget;
   -- the existing verifier route cannot dispatch old CI for this action.
   AND (ev.signal_kind='INDEPENDENT_FROZEN_CI_RECEIPT' OR
    (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND review_release
     AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND review_release
     AND ev.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action IN
     ('VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
      'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY',
      'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM')))
   AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||
    ev.continuity_revision::text||'|'||ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item
    WHERE item->>'source_ref'=ev.source_ref)
   -- The settled receipt return is not new review or maintenance authority.
   -- Its exact current proof, not the mutable maintenance qualifier, gates
   -- this one signed delivery. All other routes retain their old predicates.
   AND ((ev.parent_continuation_stage='RETURN' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND reality_internal.read_final_loop_parent_continuation_v1(release_claim) @>
       pg_catalog.jsonb_build_object('stage','RETURN','shift_id',ev.shift_id,'owner_id',ev.owner_id,
        'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
        'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision,
        'prior_receipt_sha256',ev.previous_receipt_sha256,'qualifier_receipt_sha256',ev.source_receipt_sha256,
        'new_authority_granted',false,'production_changed',false))
    OR (ev.parent_continuation_stage IS DISTINCT FROM 'RETURN' AND ((ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND EXISTS(
     SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
     WHERE q.owner_id=ev.owner_id AND q.source_ref=ev.source_ref
      AND q.reconciliation_receipt_sha256=ev.source_receipt_sha256
      AND q.reconciliation_snapshot->>'shift_id'=ev.shift_id::text
      AND q.reconciliation_snapshot->>'original_candidate_work_id'=ev.original_work_id
      AND q.reconciliation_next_action=ev.signal_next_action
      AND (
       (ev.signal_next_action='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'
        AND NOT coalesce(q.reconciliation_snapshot->'unsatisfied_gates' ? 'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED',false))
       OR (ev.signal_next_action='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
        AND q.reconciliation_snapshot->>'recovery_terminal_boundary'='true'
        AND q.reconciliation_snapshot->'unsatisfied_gates' ? 'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'original_work_id'=ev.original_work_id
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'remaining_attempts'='0'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'replay_permitted'='false'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'new_attempt_authorized'='false'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'last_attempt_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'last_decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$')
       -- A different, independently accepted review effect may qualify
       -- even when its maintenance strategy is terminal. Do not transport
       -- it through an unqualified maintenance/packet-only release.
       OR (ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
        AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
        AND q.reconciliation_snapshot->>'review_authority_scope'='EXACT_ACCEPTED_READ_ONLY_REVIEW'
        AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
        AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'owner_id'=ev.owner_id::text
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'shift_id'=ev.shift_id::text
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'parent_original_work_id'=ev.original_work_id
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_ref'=ev.source_ref
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'plan_fingerprint'=w.plan_fingerprint
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'execution_authorized'='false'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'owner_approval_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
        AND pg_catalog.to_regprocedure('public.reality_claim_final_loop_child_review_v1(uuid,uuid,jsonb)') IS NOT NULL
        AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
         WHERE a.claim_id=release_claim AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id
          AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
          AND a.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
          AND a.runtime_scope->>'original_work_id'=ev.original_work_id
          AND a.runtime_scope->>'source_ref'=ev.source_ref
          AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
          AND a.runtime_scope->>'independent_qualification_branch_verified'='true'
          AND a.runtime_scope->>'independent_gateway_ci_verified'='true'
          AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
          AND a.provider_alias_observed_at>=a.claimed_at
          AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
          AND a.runtime_scope->>'child_execution_enabled'='false'
          AND a.runtime_scope->>'parent_delivery_enabled'='false'
          AND a.runtime_scope->>'production_changed'='false'
          AND a.independent_isolation_proof_sha256 ~ '^sha256:[a-f0-9]{64}$')))
      AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
        pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
    )) OR (ev.signal_kind='INDEPENDENT_FROZEN_CI_RECEIPT' AND EXISTS(
     SELECT 1 FROM reality_internal.owner_maintenance_independent_case_ci_v1 ci
     WHERE ci.owner_id=ev.owner_id AND ci.shift_id=ev.shift_id AND ci.source_ref=ev.source_ref
      AND ci.case_specific_ci_receipt_sha256=ev.source_receipt_sha256
      AND ci.source_epoch_frozen_red_verified AND ci.code_correction_green_verified
      AND NOT ci.original_customer_job_completed AND NOT ci.artifact_installation_authorized
      AND NOT ci.production_changed))
    OR (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_suspension_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
        AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))
        AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256))
    OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_investigation_v1(
       ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'investigation_receipt_sha256')
     AND ev.previous_receipt_sha256=(reality_internal.read_final_loop_verified_investigation_v1(
       ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'suspension_receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
      WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
       AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))))
    OR (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_terminal_review_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'review_receipt_sha256')
     AND ev.previous_receipt_sha256=(reality_internal.read_final_loop_verified_terminal_review_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'investigation_receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
        AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))))
   )))
  ORDER BY ev.created_at,ev.event_id LIMIT 1 FOR UPDATE OF ev SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
 END IF;
 -- A new authorized start or current evidence can clear only the idle cooldown.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET next_wake_at=now_at WHERE worker_key='preview-governed-employee-shift-worker'
  AND lease_expires_at<=now_at;
 nonce:=pg_catalog.gen_random_uuid();
 wake_event_id:=CASE WHEN is_start THEN w.shift_id ELSE e.event_id END;
 req:=net.http_post(url:=target,body:='{}'::jsonb,headers:=pg_catalog.jsonb_build_object(
  'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,
  'Content-Type','application/json','x-reality-governed-owner-id',w.owner_id::text,
  'x-reality-governed-shift-id',w.shift_id::text,'x-reality-governed-plan-fingerprint',w.plan_fingerprint,
  'x-reality-governed-event-id',wake_event_id::text,'x-reality-governed-wake-nonce',nonce::text,
  'x-reality-governed-wake-kind',CASE WHEN is_start THEN 'START' ELSE 'RESUME' END,
  'x-reality-governed-release-sha',approved_sha),
  timeout_milliseconds:=45000);
 IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'GOVERNED_WAKE_TRANSPORT_UNVERIFIED';END IF;
 IF is_start THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_request_id=req,governed_start_queued_at=now_at,governed_start_nonce=nonce WHERE shift_id=w.shift_id;
 ELSE
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_request_id=req,governed_wake_queued_at=now_at,governed_wake_nonce=nonce WHERE event_id=e.event_id;
 END IF;
 RETURN req;
END $function$;
REVOKE ALL ON FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Existing qualifier trigger: never reopen a settled original.
CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_qualifier_receipt_change_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_sub reality_internal.final_loop_resume_conditions_v1%rowtype;
        v_hash text;v_new_event uuid;
BEGIN
 -- Only a NEW independently reconciled digest is a wake condition.
 -- The recurring qualifier's unchanged heartbeat is not an event.
 IF NEW.reconciliation_receipt_sha256 IS NULL OR
    NEW.reconciliation_receipt_sha256=OLD.reconciliation_receipt_sha256 OR
    NEW.reconciliation_receipt_sha256 !~ '^sha256:[a-f0-9]{64}$'
 THEN RETURN NEW; END IF;

 -- The sole trusted scheduled qualifier computes a deterministic receipt
 -- from the canonical JSON snapshot; arbitrary updates are not events.
 IF NEW.intake_family<>'SIGNED_SHIFT_SOURCE'
   OR NEW.reconciliation_snapshot->>'schema'<>'reality-governed-qualifier-cross-layer-proof-v1'
   OR NEW.reconciliation_snapshot->>'next_action'
       IS DISTINCT FROM NEW.reconciliation_next_action
   OR NEW.reconciliation_receipt_sha256 IS DISTINCT FROM
      'sha256:'||pg_catalog.encode(pg_catalog.sha256(
       pg_catalog.convert_to(NEW.reconciliation_snapshot::text,'UTF8')),'hex')
   OR NEW.reconciliation_snapshot->>'shift_id' IS NULL
   OR NEW.reconciliation_snapshot->>'original_candidate_work_id' IS NULL
   OR NEW.reconciliation_snapshot->>'source_proof_bound'<>'true'
   OR NEW.reconciliation_snapshot->>'lineage_packet_found'<>'true'
   OR NEW.reconciliation_snapshot->>'original_final_receipt_verified'<>'false'
   OR NEW.reconciliation_checked_at<pg_catalog.clock_timestamp()-interval '10 minutes'
   OR NEW.reconciliation_checked_at>pg_catalog.clock_timestamp()+interval '1 minute'
 THEN RETURN NEW; END IF;
 IF NEW.reconciliation_snapshot->>'source_ref' IS DISTINCT FROM NEW.source_ref
    OR NEW.reconciliation_snapshot->>'owner_id' IS DISTINCT FROM NEW.owner_id::text
    OR NEW.reconciliation_snapshot->>'shift_id' IS NULL
    OR NEW.reconciliation_next_action IS NULL
 THEN RETURN NEW; END IF;
 -- A completed original has only an evidence return left. A later
 -- maintenance qualification cannot reopen it or consume its budget.
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_parent_deliveries_v1 d
    JOIN reality_internal.riley_pr_review_originals_v1 o ON o.original_work_id=d.parent_original_work_id
      AND o.shift_id=d.shift_id AND o.owner_id=d.owner_id AND o.source_ref=d.source_ref
    JOIN public.universe_events u ON u.event_id=d.universe_outcome_event_id
    WHERE d.owner_id=NEW.owner_id AND d.source_ref=NEW.source_ref
     AND d.shift_id::text=NEW.reconciliation_snapshot->>'shift_id'
     AND d.parent_original_work_id=NEW.reconciliation_snapshot->>'original_candidate_work_id'
     AND d.status='SETTLED' AND o.phase='SETTLED' AND d.original_settlement_receipt_id=o.settlement_receipt_id
     AND d.provider_comment_id=o.provider_comment_id AND d.delivery_body_sha256=o.independent_provider_digest
     AND d.independent_provider_body_sha256=d.delivery_body_sha256
     AND u.epistemic_status='VERIFIED' AND u.parent_event_id=d.universe_goal_event_id
     AND u.payload->>'original_job_completed'='true' AND u.payload->>'original_work_id'=d.parent_original_work_id
     AND u.payload->>'independent_outcome_verified'='true') THEN
   BEGIN
    PERFORM reality_internal.stage_final_loop_parent_continuation_v1(a.claim_id)
     FROM reality_internal.governed_worker_release_approvals_v1 a
     WHERE a.owner_id=NEW.owner_id AND a.shift_id::text=NEW.reconciliation_snapshot->>'shift_id'
      AND a.runtime_scope->>'original_work_id'=NEW.reconciliation_snapshot->>'original_candidate_work_id'
      AND a.runtime_scope->>'source_ref'=NEW.source_ref AND a.state='CLAIMED_ONCE'
      AND a.provider_alias_observed_at IS NOT NULL
     ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
   EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'SETTLED_PARENT_RETURN_PENDING_DURABLE_RECEIPT_RETAINED';
   END;
   RETURN NEW;
 END IF;
 SELECT * INTO v_sub FROM reality_internal.final_loop_resume_conditions_v1 sub
 WHERE sub.owner_id=NEW.owner_id AND sub.source_ref=NEW.source_ref
  AND sub.original_work_id=NEW.reconciliation_snapshot->>'original_candidate_work_id'
  AND sub.shift_id=(NEW.reconciliation_snapshot->>'shift_id')::uuid
  AND sub.condition_kind='QUALIFIER_PROOF_CHANGED'
  AND sub.subscribed_receipt_sha256<>NEW.reconciliation_receipt_sha256
  AND EXISTS(
   SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
   JOIN reality_internal.governed_employee_completion_warrants_v1 w
    ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
     AND w.plan_fingerprint=s.plan_fingerprint
   WHERE s.shift_id=sub.shift_id AND s.owner_id=sub.owner_id
    AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
    AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
    AND w.state='ACTIVE'
  ) FOR UPDATE OF sub;
 IF NOT FOUND THEN RETURN NEW; END IF;
 v_hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  v_sub.shift_id::text||'|'||v_sub.original_work_id||'|'||
  v_sub.continuity_head_sha256||'|'||v_sub.continuity_revision::text||'|'||
  v_sub.subscribed_receipt_sha256||'|'||NEW.reconciliation_receipt_sha256,
  'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1(
  shift_id,owner_id,original_work_id,source_ref,signal_kind,
  source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,
  continuity_head_sha256,continuity_revision,signal_next_action
 ) VALUES(
  v_sub.shift_id,v_sub.owner_id,v_sub.original_work_id,v_sub.source_ref,
  'QUALIFIER_PROOF_CHANGED',NEW.reconciliation_receipt_sha256,
  v_sub.subscribed_receipt_sha256,v_hash,
  v_sub.continuity_head_sha256,v_sub.continuity_revision,
  NEW.reconciliation_next_action
 ) ON CONFLICT DO NOTHING RETURNING event_id INTO v_new_event;
 IF v_new_event IS NOT NULL THEN
  UPDATE reality_internal.final_loop_resume_conditions_v1
  SET state='SHADOW_SIGNALED',
   last_signaled_receipt_sha256=NEW.reconciliation_receipt_sha256,
   updated_at=pg_catalog.clock_timestamp()
  WHERE shift_id=v_sub.shift_id
   AND original_work_id=v_sub.original_work_id
   AND condition_kind=v_sub.condition_kind;
 END IF;
 RETURN NEW;
END $function$;
REVOKE ALL ON FUNCTION reality_internal.on_final_loop_qualifier_receipt_change_v1() FROM PUBLIC,anon,authenticated,service_role;
