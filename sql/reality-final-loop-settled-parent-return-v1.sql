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
 AND x->>'qualifier_receipt_sha256'=a.runtime_scope->>'qualifier_receipt_sha256'
 AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
 AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false';
 IF NOT FOUND THEN RETURN NULL;END IF;
 -- A settled parent is immutable historical evidence, NOT a new child
 -- admission. The admission digest intentionally requires a BLOCKED original.
 -- Requalify the receipt-only RETURN against the already accepted contract,
 -- independently verified children, actual distinct signed verifier and
 -- exact durable provider/Universe proof. No new effect or authority.
 SELECT delivery.* INTO d FROM reality_internal.final_loop_parent_deliveries_v1 delivery
 WHERE delivery.plan_id=plan.plan_id AND delivery.packet_id=packet.packet_id
  AND delivery.status='SETTLED';
 IF FOUND THEN
  IF d.owner_id IS DISTINCT FROM packet.owner_id OR d.shift_id IS DISTINCT FROM packet.shift_id
   OR d.parent_original_work_id IS DISTINCT FROM packet.parent_original_work_id
   OR d.source_ref IS DISTINCT FROM packet.source_ref
   OR d.source_manifest_sha256 IS DISTINCT FROM packet.source_manifest_sha256
   OR d.source_head_sha IS DISTINCT FROM plan.source_head_sha
   OR d.acceptance_contract_sha256 IS DISTINCT FROM packet.acceptance_contract_sha256
   OR d.settled_at IS NULL OR d.original_settlement_receipt_id IS NULL
   OR d.provider_comment_id IS NULL OR d.provider_comment_url IS NULL
   OR d.owner_approved_at IS NULL OR coalesce(d.owner_publication_receipt_sha256,'') !~ '^sha256:[a-f0-9]{64}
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


   OR coalesce(d.cross_scope_receipt_sha256,'') !~ '^sha256:[a-f0-9]{64}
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


   OR coalesce(d.delivery_body_sha256,'') !~ '^sha256:[a-f0-9]{64}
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
   'continuity_head_sha256',g->>'continuity_head_sha256','continuity_revision',g->'revision','qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256',
   'prior_receipt_sha256',prior,'child_receipts_sha256',children_digest,'verified_children',verified_count,
   'cross_scope_verified',true,'new_authority_granted',false,'original_job_completed',false,'production_changed',false);
 END IF;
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

