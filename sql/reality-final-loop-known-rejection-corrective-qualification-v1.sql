-- Qualify a known structured preparation rejection on the existing child
-- recovery readback. No model calls, retries, new authority or state mutation.
CREATE OR REPLACE FUNCTION reality_internal.qualify_final_loop_known_rejection_v1(
 p_shift_id uuid,p_plan_id uuid,p_guard jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE a record;c record;r jsonb;obs jsonb;spine jsonb;ob jsonb;
 approval jsonb;proposal jsonb;result jsonb;items jsonb:='[]'::jsonb;
 total_scopes integer;prepared_used integer;verify_used integer;missing_prepare integer;missing_verify integer;
 prepare_limit integer;verify_limit integer;scope_list jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_QUALIFICATION_SERVICE_ONLY'; END IF;
 SELECT x.* INTO a FROM reality_internal.final_loop_child_approval_packets_v1 x
 WHERE x.shift_id=p_shift_id AND x.plan_id=p_plan_id AND x.state='EFFECT_RESERVED_RECONCILE_ONLY'
 AND x.authority_effect='READ_ONLY_INTERNAL_PR_REVIEW' AND x.same_obligation_recovery_approval IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL;END IF;
 approval:=a.same_obligation_recovery_approval;proposal:=approval->'proposal';
 IF approval->>'approved' IS DISTINCT FROM 'true'
 OR approval->>'approval_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((approval-'approval_receipt_sha256')::text,'UTF8')),'hex')
 OR approval->>'proposal_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proposal::text,'UTF8')),'hex')
 OR proposal->>'owner_id' IS DISTINCT FROM a.owner_id::text
 OR proposal->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR proposal->>'packet_id' IS DISTINCT FROM a.packet_id::text
 OR proposal->>'plan_id' IS DISTINCT FROM p_plan_id::text
 OR proposal->>'original_work_id' IS DISTINCT FROM a.parent_original_work_id
 OR proposal->>'source_manifest_sha256' IS DISTINCT FROM a.source_manifest_sha256
 OR proposal->>'acceptance_contract_sha256' IS DISTINCT FROM a.acceptance_contract_sha256
 OR approval->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
 OR proposal->>'prior_owner_approval_receipt_sha256' IS DISTINCT FROM a.owner_approval_receipt_sha256
 OR proposal->>'source_ref' IS DISTINCT FROM a.source_ref
 OR proposal->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(proposal->'unfinished_scopes') IS DISTINCT FROM 'array'
 THEN RETURN NULL;END IF;
 scope_list:=proposal->'unfinished_scopes';
 total_scopes:=pg_catalog.jsonb_array_length(scope_list);
 IF total_scopes<1 OR total_scopes>63
 OR proposal->>'proposed_max_new_prepare_calls' IS DISTINCT FROM total_scopes::text
 OR proposal->>'proposed_max_new_independent_verify_calls' IS DISTINCT FROM total_scopes::text
 OR proposal->>'proposed_max_new_provider_calls' IS DISTINCT FROM (2*total_scopes)::text
 THEN RETURN NULL;END IF;
 prepare_limit:=total_scopes;verify_limit:=total_scopes;
 -- Only the internally read current guard may qualify the receipt. The
 -- public caller cannot supply a guard or an executable correction.
 IF p_guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR p_guard->>'owner_id' IS DISTINCT FROM a.owner_id::text
 OR p_guard->>'shift_id' IS DISTINCT FROM p_shift_id::text
 OR p_guard->>'continuity_root_id' IS DISTINCT FROM proposal->>'continuity_root_id'
 OR p_guard->>'worldline_parent_links_verified' IS DISTINCT FROM 'true'
 OR p_guard->>'unverified_handoffs' IS DISTINCT FROM '0'
 OR p_guard->>'no_new_executable_authority' IS DISTINCT FROM 'true'
 OR p_guard->>'execution_authorized' IS DISTINCT FROM 'false'
 OR p_guard->>'original_job_completed' IS DISTINCT FROM 'false'
 OR p_guard->>'production_changed' IS DISTINCT FROM 'false'
 THEN RETURN NULL;END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(p_guard->'obligations') x
 WHERE x->>'original_work_id'=a.parent_original_work_id AND x->>'source_ref'=a.source_ref
 AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
 AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false';
 IF NOT FOUND THEN RETURN NULL;END IF;
 spine:=ob->'execution_spine_readback';
 IF spine->>'status' IS DISTINCT FROM 'SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
 OR spine->>'canonical_return_committed' IS DISTINCT FROM 'true'
 OR spine->>'canonical_return_head_sha256' IS DISTINCT FROM p_guard->>'continuity_head_sha256'
 OR spine->>'replay_authorized' IS DISTINCT FROM 'false'
 THEN RETURN NULL;END IF;
 -- Count the bounded continuation calls conservatively by durable invocation
 -- fences, including rejected responses. Never treat a rejection as free.
 SELECT count(*) FILTER(WHERE ch.historical_prepare_fence IS NOT NULL AND ch.canonical_prepare_invocation_id IS NOT NULL),
 count(*) FILTER(WHERE ch.historical_prepare_fence IS NOT NULL AND ch.canonical_verify_invocation_id IS NOT NULL),
 count(*) FILTER(WHERE ch.phase<>'INDEPENDENTLY_VERIFIED' AND ch.model_response_id IS NULL),
 count(*) FILTER(WHERE ch.phase<>'INDEPENDENTLY_VERIFIED')
 INTO prepared_used,verify_used,missing_prepare,missing_verify
 FROM reality_internal.final_loop_child_review_work_v1 ch
 JOIN LATERAL pg_catalog.jsonb_array_elements(scope_list) s
 ON s->>'child_work_id'=ch.child_work_id AND s->>'scope_sha256'=ch.scope_sha256
 AND s->>'scope_index'=ch.scope_index::text
 WHERE ch.packet_id=a.packet_id AND ch.plan_id=p_plan_id AND ch.shift_id=p_shift_id
 AND ch.owner_id=a.owner_id AND ch.parent_original_work_id=a.parent_original_work_id;
 IF (SELECT count(*) FROM reality_internal.final_loop_child_review_work_v1 ch
 JOIN LATERAL pg_catalog.jsonb_array_elements(scope_list) s ON s->>'child_work_id'=ch.child_work_id AND s->>'scope_sha256'=ch.scope_sha256
 WHERE ch.packet_id=a.packet_id AND ch.plan_id=p_plan_id AND ch.shift_id=p_shift_id
 AND ch.owner_id=a.owner_id AND ch.parent_original_work_id=a.parent_original_work_id)<>total_scopes
 OR prepared_used>prepare_limit OR verify_used>verify_limit THEN RETURN NULL;END IF;
 FOR c IN SELECT ch.* FROM reality_internal.final_loop_child_review_work_v1 ch
 WHERE ch.packet_id=a.packet_id AND ch.plan_id=p_plan_id AND ch.shift_id=p_shift_id
 AND ch.owner_id=a.owner_id AND ch.parent_original_work_id=a.parent_original_work_id
 AND ch.phase='CLAIMED' AND ch.model_response_id IS NULL AND ch.review_body IS NULL
 AND ch.review_sha256 IS NULL AND ch.canonical_verify_invocation_id IS NULL
 AND ch.historical_prepare_fence->>'continuation_approval_receipt_sha256'=approval->>'approval_receipt_sha256'
 AND ch.advisory_rejection_receipts ? 'PREPARE'
 ORDER BY ch.scope_index
 LOOP
  r:=c.advisory_rejection_receipts->'PREPARE';
  IF r->>'schema' IS DISTINCT FROM 'reality-final-loop-advisory-rejection-evidence-v1'
   OR r->>'reason' IS DISTINCT FROM 'STRUCTURED_FILE_REVIEW_INVALID_OR_INCOMPLETE'
   OR r->>'observation_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((r-'observation_receipt_sha256')::text,'UTF8')),'hex')
   OR r->>'child_work_id' IS DISTINCT FROM c.child_work_id OR r->>'parent_original_work_id' IS DISTINCT FROM c.parent_original_work_id
   OR r->>'scope_sha256' IS DISTINCT FROM c.scope_sha256 OR r->>'source_head_sha' IS DISTINCT FROM c.source_head_sha
   OR r->>'source_manifest_sha256' IS DISTINCT FROM c.source_manifest_sha256
   OR r->>'owner_id' IS DISTINCT FROM a.owner_id::text OR r->>'shift_id' IS DISTINCT FROM p_shift_id::text
   OR r->>'packet_id' IS DISTINCT FROM a.packet_id::text OR r->>'plan_id' IS DISTINCT FROM p_plan_id::text
   OR r->>'mode' IS DISTINCT FROM 'PREPARE' OR r->>'invocation_id' IS DISTINCT FROM c.canonical_prepare_invocation_id::text
   OR r->>'worker_run_id' IS DISTINCT FROM c.claimant_worker_run_id::text
   OR r->>'owner_approval_receipt_sha256' IS DISTINCT FROM a.owner_approval_receipt_sha256
   OR r->>'observation_only' IS DISTINCT FROM 'true' OR r->>'accepted_artifact' IS DISTINCT FROM 'false'
   OR r->>'independent_recovery_verified' IS DISTINCT FROM 'false'
   OR r->>'original_job_completed' IS DISTINCT FROM 'false' OR r->>'production_changed' IS DISTINCT FROM 'false'
   OR r->>'continuity_root_id' IS DISTINCT FROM p_guard->>'continuity_root_id'
   OR r->>'provider_effect_replay_authorized' IS DISTINCT FROM 'false'
   OR r->>'independent_verification_committed' IS DISTINCT FROM 'false'
   OR coalesce(r->>'candidate_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(r->>'response_id_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(r->>'provider_evidence_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 run WHERE run.run_id=c.claimant_worker_run_id
   AND run.status='COMPLETED' AND run.finished_at IS NOT NULL)
  THEN CONTINUE;END IF;
  SELECT x INTO obs FROM pg_catalog.jsonb_array_elements(spine->'observations') x
  WHERE x->>'child_work_id'=c.child_work_id AND x->>'scope_sha256'=c.scope_sha256
   AND x->>'invocation_id'=r->>'invocation_id' AND x->>'worker_run_id'=r->>'worker_run_id'
   AND x->>'event_revision'=r->>'continuity_revision' AND x->>'event_head_sha256'=r->>'continuity_head_sha256'
   AND x->>'worker_completed'='true' AND x->>'model_artifact_recorded'='false' AND x->>'replay_authorized'='false';
  IF NOT FOUND THEN CONTINUE;END IF;
  items:=items||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
   'child_work_id',c.child_work_id,'scope_index',c.scope_index,'scope_sha256',c.scope_sha256,
   'rejection_receipt_sha256',r->>'observation_receipt_sha256','rejected_invocation_id',r->>'invocation_id',
   'signed_worker_run_id',r->>'worker_run_id','source_event_id',obs->>'event_id',
   'disposition','KNOWN_RESPONSE_REJECTED_NO_ACCEPTED_ARTIFACT',
   'diagnosis','STRUCTURED_REVIEW_CONTRACT_NOT_SATISFIED',
   'exact_missing_field_or_format_unknown',true,'raw_response_retained',false,
   'corrective_strategy','FRESH_SOURCE_BOUND_STRICT_STRUCTURED_REVIEW_THEN_DISTINCT_INDEPENDENT_VERIFICATION',
   'new_prepare_call_required',true,'historical_invocation_replay_authorized',false));
 END LOOP;
 IF pg_catalog.jsonb_array_length(items)=0 THEN RETURN NULL;END IF;
 result:=pg_catalog.jsonb_build_object(
  'schema','reality-final-loop-known-rejection-qualification-v1',
  'status',CASE WHEN missing_prepare>prepare_limit-prepared_used OR missing_verify>verify_limit-verify_used
    THEN 'CORRECTIVE_STRATEGY_QUALIFIED_ADDITIONAL_AUTHORITY_REQUIRED'
    ELSE 'CORRECTIVE_STRATEGY_QUALIFIED_EXECUTOR_ACCEPTANCE_REQUIRED' END,
  'owner_id',a.owner_id,'shift_id',p_shift_id,'plan_id',p_plan_id,'packet_id',a.packet_id,
  'original_work_id',a.parent_original_work_id,'source_manifest_sha256',a.source_manifest_sha256,
  'acceptance_contract_sha256',a.acceptance_contract_sha256,'continuity_root_id',p_guard->'continuity_root_id',
  'continuity_head_sha256',p_guard->'continuity_head_sha256','continuity_revision',p_guard->'revision',
  'prior_approval_receipt_sha256',approval->>'approval_receipt_sha256',
  'rejections',items,'budget',pg_catalog.jsonb_build_object(
   'approved_prepares',prepare_limit,'approved_verifications',verify_limit,
   'prepare_fences_consumed',prepared_used,'verify_fences_consumed',verify_used,
   'remaining_prepares',prepare_limit-prepared_used,'remaining_verifications',verify_limit-verify_used,
   'required_prepares_to_finish',missing_prepare,'required_verifications_to_finish',missing_verify,
   'additional_prepare_authority_required',greatest(0,missing_prepare-(prepare_limit-prepared_used)),
   'additional_verify_authority_required',greatest(0,missing_verify-(verify_limit-verify_used))),
  'fresh_source_readback_required',true,'independent_verification_required',true,
  'new_owner_authority',false,'new_attempt_authorized',false,'execution_authorized',false,
  'historical_invocation_replay_authorized',false,'original_job_completed',false,'production_changed',false);
 RETURN result||pg_catalog.jsonb_build_object('qualification_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(result::text,'UTF8')),'hex'));
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.qualify_final_loop_known_rejection_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.qualify_final_loop_known_rejection_v1(uuid,uuid,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_final_loop_child_recovery_v1(p_shift_id uuid, p_plan_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v_plan record;v_packet record;v_children jsonb;v_count integer;
 v_capacity boolean:=false;v_run_count integer:=0;
 v_capacity_receipt text;
 v_integration_count integer:=0;v_integration_verified integer:=0;
 v_integration_receipt text;
 v_guard jsonb;v_obligation jsonb;v_spine jsonb;v_candidates jsonb:='[]'::jsonb;
 v_missing int:=0;v_uncertain int:=0;v_recovery_proposal jsonb;v_proposal_sha256 text;
 v_budget jsonb;v_recovery_status text:='NO_UNFINISHED_SCOPES';
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'FINAL_LOOP_CHILD_RECOVERY_SERVICE_ONLY'; END IF;
 SELECT p.* INTO v_plan FROM reality_internal.final_loop_pr_source_plans_v1 p
 WHERE p.shift_id=p_shift_id AND p.plan_id=p_plan_id
  AND p.parent_original_work_id IS NOT NULL;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_SOURCE_PLAN_NOT_ADMITTED',
  'independent_service_readback_verified',false);END IF;
 SELECT a.* INTO v_packet FROM
  reality_internal.final_loop_child_approval_packets_v1 a
 WHERE a.plan_id=p_plan_id AND a.shift_id=p_shift_id
  AND a.state='EFFECT_RESERVED_RECONCILE_ONLY'
  AND a.owner_approval_receipt_sha256 IS NOT NULL;
 IF NOT FOUND OR v_packet.acceptance_contract_sha256 IS DISTINCT FROM
  reality_internal.final_loop_pr_review_acceptance_digest_v1(v_plan.plan_id)
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_CHILD_ACCEPTANCE_NOT_VERIFIED',
  'independent_service_readback_verified',false); END IF;
 SELECT pg_catalog.count(*),coalesce(pg_catalog.jsonb_agg(
  pg_catalog.jsonb_build_object(
   'index',c.scope_index,'scope_sha256',c.scope_sha256,
   'parent_original_work_id',c.parent_original_work_id,
   'source_manifest_sha256',c.source_manifest_sha256,
   'acceptance_contract_sha256',c.acceptance_contract_sha256,
   'phase',CASE
    WHEN c.phase='INDEPENDENTLY_VERIFIED' THEN 'VERIFIED'
    WHEN c.phase='EFFECT_UNCERTAIN' OR disposition.state IN
     ('TERMINAL_PREPARE_PROVIDER_OUTCOME_UNKNOWN','TERMINAL_VERIFY_PROVIDER_OUTCOME_UNKNOWN')
    THEN 'EFFECT_UNCERTAIN'
    ELSE 'ADMITTED' END,
   'invocation_disposition',disposition.state,
   'historical_prepare_fence',c.historical_prepare_fence,
   'active_claim_id',c.claim_id,
   'canonical_prepare_invocation_id',c.canonical_prepare_invocation_id,
   'canonical_verify_invocation_id',c.canonical_verify_invocation_id,
   'preparation_worker_run_id',c.claimant_worker_run_id,
   'verification_worker_run_id',c.canonical_verify_invocation_run_id,
   'prepared_artifact_available',c.model_response_id IS NOT NULL AND c.review_body IS NOT NULL
      AND c.review_sha256 IS NOT NULL,
   'provider_effect_replay_authorized',false,
   'new_attempt_authorized',false,
   'child_original_work_id',c.child_work_id,
   'independently_verified',c.phase='INDEPENDENTLY_VERIFIED',
   'verifier_independent',c.phase='INDEPENDENTLY_VERIFIED'
    AND c.independent_verifier_run_id<>c.claimant_worker_run_id,
   'independent_receipt_sha256',c.independent_review_receipt_sha256,
   'advisory_rejection_receipts',c.advisory_rejection_receipts,
   'canonical_continuity_binding',CASE WHEN c.phase='INDEPENDENTLY_VERIFIED'
    AND c.verifier_evidence ? 'canonical_continuity_root_id'
    THEN pg_catalog.jsonb_build_object(
     'continuity_root_id',c.verifier_evidence->'canonical_continuity_root_id',
     'continuity_head_sha256',c.verifier_evidence->'canonical_continuity_head_sha256',
     'revision',c.verifier_evidence->'canonical_continuity_revision',
     'owner_approval_receipt_sha256',c.verifier_evidence->'canonical_owner_approval_receipt_sha256')
    ELSE NULL END
  ) ORDER BY c.scope_index),'[]'::jsonb)
 INTO v_count,v_children FROM reality_internal.final_loop_child_review_work_v1 c
 CROSS JOIN LATERAL (SELECT CASE
   WHEN c.phase='INDEPENDENTLY_VERIFIED' THEN 'INDEPENDENTLY_VERIFIED'
   WHEN c.canonical_verify_invocation_id IS NOT NULL AND c.independent_review_receipt_sha256 IS NULL
    AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
      WHERE r.run_id=c.canonical_verify_invocation_run_id AND r.status IN ('COMPLETED','FAILED')
      AND r.finished_at IS NOT NULL)
    THEN 'TERMINAL_VERIFY_PROVIDER_OUTCOME_UNKNOWN'
   WHEN c.canonical_verify_invocation_id IS NOT NULL THEN 'VERIFY_INVOCATION_FENCED_AWAITING_EVIDENCE'
   WHEN c.phase IN ('PREPARED','SOURCE_ARTIFACT_CHECKED') AND c.model_response_id IS NOT NULL
    AND c.review_body IS NOT NULL AND c.review_sha256 IS NOT NULL THEN 'PREPARED_ARTIFACT_AVAILABLE'
   WHEN c.canonical_prepare_invocation_id IS NOT NULL AND c.model_response_id IS NULL
    AND c.review_body IS NULL AND c.review_sha256 IS NULL
    AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
      WHERE r.run_id=c.claimant_worker_run_id AND r.status IN ('COMPLETED','FAILED')
      AND r.finished_at IS NOT NULL)
    THEN 'TERMINAL_PREPARE_PROVIDER_OUTCOME_UNKNOWN'
   WHEN c.canonical_prepare_invocation_id IS NOT NULL THEN 'PREPARE_INVOCATION_FENCED_AWAITING_EVIDENCE'
   WHEN c.phase='EFFECT_UNCERTAIN' THEN 'LEGACY_EFFECT_UNCERTAIN'
   WHEN c.phase='CLAIMED' THEN 'CLAIMED_NO_CANONICAL_INVOCATION_OBSERVED'
   ELSE 'NO_CANONICAL_INVOCATION_OBSERVED' END AS state) disposition
 WHERE c.plan_id=v_plan.plan_id AND c.packet_id=v_packet.packet_id
  AND c.owner_id=v_plan.owner_id AND c.shift_id=v_plan.shift_id
  AND c.parent_original_work_id=v_plan.parent_original_work_id
  AND c.source_manifest_sha256=v_plan.source_manifest_sha256;
 IF v_count<>v_plan.proposed_scope_count THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_CHILDREN_NOT_ATOMICALLY_ADMITTED',
   'independent_service_readback_verified',false);END IF;
 -- An interrupted invocation is an evidence disposition, not a new
 -- original or an authorization to erase the original invocation fence.
 SELECT count(*) FILTER(WHERE x->>'independently_verified'<>'true'),
        count(*) FILTER(WHERE x->>'phase'='EFFECT_UNCERTAIN')
 INTO v_missing,v_uncertain FROM pg_catalog.jsonb_array_elements(v_children) x;
 IF v_missing>0 THEN v_recovery_status:='UNFINISHED_SCOPES_EXIST'; END IF;
 IF v_uncertain>0 THEN
  v_recovery_status:='HISTORICAL_INVOCATIONS_REQUIRE_EVIDENCE_RECONCILIATION_NO_REPLAY';
  -- Use the existing independently returned invocation observations and
  -- exact current Continuity identity; missing artifacts alone prove no
  -- provider outcome. This reader cannot reset a budget or allocate work.
  v_guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
  SELECT x INTO v_obligation FROM pg_catalog.jsonb_array_elements(v_guard->'obligations') x
  WHERE x->>'original_work_id'=v_plan.parent_original_work_id AND x->>'source_ref'=v_plan.source_ref
    AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
    AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false';
  v_spine:=v_obligation->'execution_spine_readback';
  SELECT q.reconciliation_snapshot->'recovery_terminal_history' INTO v_budget
  FROM reality_internal.owner_continuity_qualification_routes_v1 q
  WHERE q.owner_id=v_plan.owner_id AND q.source_ref=v_plan.source_ref AND q.intake_family='SIGNED_SHIFT_SOURCE'
   AND q.reconciliation_snapshot->>'shift_id'=p_shift_id::text
   AND q.reconciliation_snapshot->>'original_candidate_work_id'=v_plan.parent_original_work_id
   AND q.reconciliation_receipt_sha256=v_obligation->>'qualifier_receipt_sha256'
   AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
  ORDER BY q.reconciliation_checked_at DESC LIMIT 1;
  IF v_guard->>'status'='FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
    AND v_guard->>'owner_id'=v_plan.owner_id::text AND v_guard->>'shift_id'=p_shift_id::text
    AND v_guard->>'no_new_executable_authority'='true' AND v_guard->>'execution_authorized'='false'
    AND v_guard->>'original_job_completed'='false' AND v_guard->>'production_changed'='false'
    AND v_guard->>'worldline_parent_links_verified'='true' AND v_guard->>'unverified_handoffs'='0'
    AND v_spine->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
    AND v_spine->>'canonical_return_committed'='true'
    AND v_spine->>'replay_authorized'='false' AND v_spine->>'provider_outcome_verified'='false'
    AND v_budget->>'remaining_attempts'='0' AND v_budget->>'new_attempt_authorized'='false'
    AND v_budget->>'replay_permitted'='false'
    AND v_packet.same_obligation_recovery_approval IS NULL
    AND v_packet.authority_effect='READ_ONLY_INTERNAL_PR_REVIEW'
    AND v_packet.source_manifest_sha256=v_plan.source_manifest_sha256
    AND v_packet.owner_approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
    AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
      WHERE ev.shift_id=p_shift_id AND ev.state='SHADOW_PENDING')
  THEN
   SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
     'child_work_id',x->>'child_original_work_id','scope_index',x->'index',
     'scope_sha256',x->>'scope_sha256','file_count',scope->'file_count',
     'historical_invocation_id',x->>'canonical_prepare_invocation_id',
     'historical_worker_run_id',x->>'preparation_worker_run_id',
     'historical_worker_status',CASE WHEN obs->>'worker_completed'='true' THEN 'COMPLETED' ELSE 'FAILED' END,
     'historical_event_id',obs->>'event_id','historical_release_sha',obs->>'release_sha',
     'historical_provider_outcome','UNKNOWN','historical_invocation_replay_authorized',false,
     'new_work_required','PREPARE_AND_INDEPENDENTLY_VERIFY_MISSING_SCOPE',
     'new_attempt_authorized',false,'fresh_exact_source_readback_required',true)
      ORDER BY (x->>'index')::int),'[]'::jsonb) INTO v_candidates
   FROM pg_catalog.jsonb_array_elements(v_children) x
   JOIN LATERAL pg_catalog.jsonb_array_elements(v_spine->'observations') obs
    ON obs->>'child_work_id'=x->>'child_original_work_id' AND obs->>'scope_sha256'=x->>'scope_sha256'
    AND obs->>'invocation_id'=x->>'canonical_prepare_invocation_id'
    AND obs->>'worker_run_id'=x->>'preparation_worker_run_id'
    AND obs->>'model_artifact_recorded'='false' AND obs->>'provider_outcome_verified'='false'
    AND obs->>'replay_authorized'='false'
    AND (obs->>'worker_completed'='true' OR (obs->>'worker_terminal_status'='FAILED'
      AND obs->>'worker_failure_attested'='true' AND obs->>'provider_outcome_unknown'='true'))
   JOIN LATERAL pg_catalog.jsonb_array_elements(v_plan.source_plan->'bounded_scopes') scope
    ON scope->>'index'=x->>'index' AND scope->>'proposed_scope_sha256'=x->>'scope_sha256'
   WHERE x->>'invocation_disposition'='TERMINAL_PREPARE_PROVIDER_OUTCOME_UNKNOWN'
    AND x->>'canonical_verify_invocation_id' IS NULL;
   IF pg_catalog.jsonb_array_length(v_candidates)=v_missing
    AND (SELECT count(DISTINCT x->>'child_work_id') FROM pg_catalog.jsonb_array_elements(v_candidates) x)=v_missing
   THEN
    v_recovery_status:='SAME_ORIGINAL_MISSING_REVIEW_WORK_QUALIFIED_FOR_EXACT_OWNER_DECISION';
    v_recovery_proposal:=pg_catalog.jsonb_build_object(
     'schema','reality-final-loop-same-obligation-recovery-qualification-v1',
     'owner_id',v_plan.owner_id,'shift_id',p_shift_id,'original_work_id',v_plan.parent_original_work_id,
     'source_ref',v_plan.source_ref,'source_head_sha',v_plan.source_head_sha,
     'source_manifest_sha256',v_plan.source_manifest_sha256,'plan_id',p_plan_id,'packet_id',v_packet.packet_id,
     'acceptance_contract_sha256',v_packet.acceptance_contract_sha256,
     'prior_owner_approval_receipt_sha256',v_packet.owner_approval_receipt_sha256,
     'continuity_root_id',v_guard->'continuity_root_id','continuity_head_sha256',v_guard->'continuity_head_sha256',
     'continuity_revision',v_guard->'revision','historical_observation_sha256',v_spine->'observation_sha256',
     'historical_return_event_id',v_spine->'canonical_return_event_id',
     'terminal_recovery_history',v_budget,'unfinished_scopes',v_candidates,
     'missing_scope_count',v_missing,'preserved_verified_scope_count',v_count-v_missing,
     'proposed_max_new_prepare_calls',v_missing,'proposed_max_new_independent_verify_calls',v_missing,
     'proposed_max_new_provider_calls',2*v_missing,
     'prior_budget_preserved',true,'fresh_source_readback_required',true,
     'distinct_invocation_ids_required',true,'historical_invocation_replay_authorized',false,
     'new_attempt_authorized',false,'new_budget_authorized',false,'execution_authorized',false,
     'original_job_completed',false,'production_changed',false,
     'requires_exact_owner_authority_and_existing_executor_acceptance',true);
    v_proposal_sha256:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(v_recovery_proposal::text,'UTF8')),'hex');
   END IF;
  END IF;
 END IF;
 -- Capacity is witnessed by actual separate signed worker records,
 -- not inferred from an owner approval receipt or proposed scope count.
 SELECT count(*) INTO v_run_count FROM
  reality_internal.final_loop_child_review_work_v1 c
 WHERE c.plan_id=v_plan.plan_id AND c.claimant_worker_run_id IS NOT NULL;
 v_capacity:=v_run_count=v_plan.proposed_scope_count AND NOT EXISTS(
  SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
  WHERE c.plan_id=v_plan.plan_id AND
   (NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
     WHERE r.run_id=c.claimant_worker_run_id AND r.started_at IS NOT NULL)
    OR (c.phase='INDEPENDENTLY_VERIFIED' AND
      (c.independent_verifier_run_id=c.claimant_worker_run_id OR
       NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 vr
        WHERE vr.run_id=c.independent_verifier_run_id
         AND vr.started_at IS NOT NULL)))));
 SELECT CASE WHEN v_capacity THEN
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'scope_index',c.scope_index,'run_id',c.claimant_worker_run_id,
    'verifier_run_id',c.independent_verifier_run_id,
    'phase',c.phase) ORDER BY c.scope_index)::text,'UTF8')),'hex')
  ELSE null END INTO v_capacity_receipt
 FROM reality_internal.final_loop_child_review_work_v1 c
 WHERE c.plan_id=v_plan.plan_id;
 -- Full nonoverlapping integration batches are proof obligations of this
 -- same parent. Their receipts are not final customer outcome receipts.
 SELECT pg_catalog.count(*),
  pg_catalog.count(*) FILTER (WHERE
   i.phase='VERIFIED'
   AND i.cross_scope_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
   AND i.evidence->>'independent_provider_readback'='true'
   AND i.evidence->>'all_child_receipts_verified'='true'
   AND i.first_scope_index=i.batch_index*6
   AND i.last_scope_index=least(
    v_plan.proposed_scope_count-1,i.batch_index*6+5)
   AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
    WHERE r.run_id=i.verifier_worker_run_id AND r.started_at IS NOT NULL)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
    WHERE c.plan_id=v_plan.plan_id
     AND c.scope_index BETWEEN i.first_scope_index AND i.last_scope_index
     AND (c.claimant_worker_run_id=i.verifier_worker_run_id
      OR c.independent_verifier_run_id=i.verifier_worker_run_id))
  )
 INTO v_integration_count,v_integration_verified
 FROM reality_internal.final_loop_parent_integration_batches_v1 i
 WHERE i.plan_id=v_plan.plan_id AND i.packet_id=v_packet.packet_id
  AND i.owner_id=v_plan.owner_id AND i.shift_id=v_plan.shift_id
  AND i.parent_original_work_id=v_plan.parent_original_work_id
  AND i.source_manifest_sha256=v_plan.source_manifest_sha256
  AND i.source_head_sha=v_plan.source_head_sha
  AND i.acceptance_contract_sha256=v_packet.acceptance_contract_sha256;
 IF v_capacity AND v_integration_count=(v_plan.proposed_scope_count+5)/6
  AND v_integration_verified=v_integration_count
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
   WHERE c.plan_id=v_plan.plan_id
    AND c.phase<>'INDEPENDENTLY_VERIFIED') THEN
  SELECT 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'batch_index',i.batch_index,
    'receipt_sha256',i.cross_scope_receipt_sha256,
    'verified_child_receipts_sha256',i.verified_child_receipts_sha256
   ) ORDER BY i.batch_index)::text,'UTF8')),'hex')
  INTO v_integration_receipt
  FROM reality_internal.final_loop_parent_integration_batches_v1 i
  WHERE i.plan_id=v_plan.plan_id AND i.packet_id=v_packet.packet_id;
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'schema','reality-final-loop-independent-child-readback-v1',
  'status','FINAL_LOOP_CANONICAL_CHILD_RECOVERY_PROOF_NOT_PARENT_SETTLEMENT',
  'owner_id',v_plan.owner_id,'shift_id',v_plan.shift_id,
  'parent_original_work_id',v_plan.parent_original_work_id,
  'parent_source_ref',v_plan.source_ref,
  'source_manifest_sha256',v_plan.source_manifest_sha256,
  'source_head_sha',v_plan.source_head_sha,
  'acceptance_contract_sha256',v_packet.acceptance_contract_sha256,
  'independent_service_readback_verified',true,
  'authority',pg_catalog.jsonb_build_object(
   'owner_id',v_plan.owner_id,
   'parent_original_work_id',v_plan.parent_original_work_id,
   'acceptance_contract_sha256',v_packet.acceptance_contract_sha256,
   'independently_verified',true,
   'receipt_sha256',v_packet.owner_approval_receipt_sha256,
   'permitted_effects',pg_catalog.jsonb_build_array('READ','PREPARE'),
   'requested_effects',pg_catalog.jsonb_build_array('READ')),
  'capacity',pg_catalog.jsonb_build_object(
   'independently_attested',v_capacity,
   'signed_worker_observed',v_capacity,
   'scheduled_worker_observed',v_capacity,
   'receipt_sha256',v_capacity_receipt),
  'provider_effect_uncertain',v_uncertain>0,
  'historical_provider_outcome_uncertain',EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c WHERE c.plan_id=v_plan.plan_id AND c.historical_prepare_fence IS NOT NULL),
  'approved_recovery_candidate',reality_internal.read_final_loop_approved_recovery_candidate_v1(p_shift_id,p_plan_id),
  'approved_recovery_receipt_sha256',v_packet.same_obligation_recovery_approval->>'approval_receipt_sha256',
  'recovery_qualification',pg_catalog.jsonb_build_object(
   'status',v_recovery_status,'unfinished_scope_count',v_missing,'uncertain_scope_count',v_uncertain,
   'proposal',v_recovery_proposal,'proposal_sha256',v_proposal_sha256,
   'execution_authorized',false,'new_attempt_authorized',false,'replay_authorized',false),
  'corrective_recovery_qualification',reality_internal.qualify_final_loop_known_rejection_v1(p_shift_id,p_plan_id,v_guard),
  'children',v_children,
  'cross_scope',pg_catalog.jsonb_build_object(
   'independently_verified',v_integration_receipt IS NOT NULL,
   'receipt_sha256',v_integration_receipt,
   'verified_batch_count',v_integration_verified,
   'required_batch_count',(v_plan.proposed_scope_count+5)/6),
  'parent_obligation_remains_open',true,
  'parent_outcome_verified',false,
  'universe_reconciled',false,'parent_settlement_committed',false,
  'original_job_completed',false,'production_changed',false);
END $function$
;
