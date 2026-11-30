-- Extend the existing packet and child fence. One bounded corrective
-- decision, one distinct corrective preparation per rejected scope.
ALTER TABLE reality_internal.final_loop_child_approval_packets_v1 ADD COLUMN IF NOT EXISTS corrective_recovery_approval jsonb;
ALTER TABLE reality_internal.final_loop_child_review_work_v1 ADD COLUMN IF NOT EXISTS corrective_prepare_fence jsonb;

CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_corrective_candidate_v1(p_shift_id uuid,p_plan_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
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
 WHERE x.claim_id::text=ap->>'release_claim_id' AND x.owner_id=a.owner_id AND x.shift_id=a.shift_id
 AND x.state='CLAIMED_ONCE' AND x.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND x.release_sha=ap->>'release_sha' AND x.provider_alias_observed_at>=x.claimed_at
 AND x.provider_alias_observed_deployment_id=x.runtime_scope->>'target_deployment_id'
 AND x.runtime_scope->>'continuity_head_sha256'=q->>'continuity_head_sha256'
 AND x.runtime_scope->>'continuity_revision'=q->>'continuity_revision'
 AND x.runtime_scope->>'original_work_id'=a.parent_original_work_id AND x.runtime_scope->>'source_ref'=a.source_ref
 AND x.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND x.runtime_scope->>'independent_gateway_ci_verified'='true'
 AND x.runtime_scope->>'child_execution_enabled'='false' AND x.runtime_scope->>'parent_delivery_enabled'='false'
 AND x.runtime_scope->>'production_changed'='false';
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
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_corrective_candidate_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_corrective_candidate_v1(uuid,uuid) TO service_role;

-- Evidence archival is immutable. A consumed correction cannot be reset
-- or retried even if the provider produces another rejected response.
CREATE OR REPLACE FUNCTION reality_internal.guard_final_loop_recovery_approval_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  IF OLD.same_obligation_recovery_approval IS NOT NULL OR OLD.corrective_recovery_approval IS NOT NULL THEN RAISE EXCEPTION 'FINAL_LOOP_RECOVERY_APPROVAL_IMMUTABLE';END IF;
  RETURN OLD;
 END IF;
 IF OLD.corrective_recovery_approval IS NOT NULL AND NEW.corrective_recovery_approval IS DISTINCT FROM OLD.corrective_recovery_approval
 THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_APPROVAL_IMMUTABLE';END IF;
 IF OLD.same_obligation_recovery_approval IS NOT NULL AND
    (NEW.same_obligation_recovery_approval IS DISTINCT FROM OLD.same_obligation_recovery_approval
     OR NEW.owner_approval_receipt_sha256 IS DISTINCT FROM OLD.owner_approval_receipt_sha256
     OR NEW.owner_approval_request_id IS DISTINCT FROM OLD.owner_approval_request_id
     OR NEW.packet_id IS DISTINCT FROM OLD.packet_id OR NEW.plan_id IS DISTINCT FROM OLD.plan_id)
 THEN RAISE EXCEPTION 'FINAL_LOOP_RECOVERY_APPROVAL_IMMUTABLE';END IF;
 RETURN NEW;
END $function$
;
CREATE OR REPLACE FUNCTION reality_internal.guard_final_loop_historical_prepare_fence_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  IF OLD.historical_prepare_fence IS NOT NULL OR OLD.corrective_prepare_fence IS NOT NULL THEN RAISE EXCEPTION 'FINAL_LOOP_HISTORICAL_INVOCATION_CANNOT_BE_DELETED';END IF;
  RETURN OLD;
 END IF;
 IF OLD.corrective_prepare_fence IS NOT NULL AND
  (NEW.corrective_prepare_fence IS DISTINCT FROM OLD.corrective_prepare_fence
  OR NEW.canonical_prepare_invocation_id::text=OLD.corrective_prepare_fence->>'invocation_id'
  OR NEW.canonical_verify_invocation_id::text=OLD.corrective_prepare_fence->>'invocation_id'
  OR NEW.claimant_worker_run_id::text=OLD.corrective_prepare_fence->>'worker_run_id'
  OR NEW.canonical_verify_invocation_run_id::text=OLD.corrective_prepare_fence->>'worker_run_id')
 THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_PREPARATION_FENCE_IMMUTABLE';END IF;
 IF OLD.corrective_prepare_fence IS NULL AND NEW.corrective_prepare_fence IS NOT NULL THEN
  -- Only the exact one-use archive transition may change the active pointer.
  IF current_user<>'service_role' OR OLD.historical_prepare_fence IS NULL OR OLD.phase<>'CLAIMED'
   OR NEW.historical_prepare_fence IS DISTINCT FROM OLD.historical_prepare_fence
   OR OLD.model_response_id IS NOT NULL OR OLD.review_body IS NOT NULL OR OLD.review_sha256 IS NOT NULL
   OR OLD.canonical_verify_invocation_id IS NOT NULL OR OLD.independent_review_receipt_sha256 IS NOT NULL
   OR NEW.corrective_prepare_fence->>'schema' IS DISTINCT FROM 'reality-final-loop-corrective-preparation-fence-v1'
   OR NEW.corrective_prepare_fence->>'invocation_id' IS DISTINCT FROM OLD.canonical_prepare_invocation_id::text
   OR NEW.corrective_prepare_fence->>'worker_run_id' IS DISTINCT FROM OLD.claimant_worker_run_id::text
   OR NEW.corrective_prepare_fence->>'claim_id' IS DISTINCT FROM OLD.claim_id::text
   OR NEW.corrective_prepare_fence->'rejection_receipts' IS DISTINCT FROM OLD.advisory_rejection_receipts
   OR NEW.corrective_prepare_fence->>'provider_outcome' IS DISTINCT FROM 'KNOWN_RESPONSE_REJECTED'
   OR NEW.corrective_prepare_fence->>'replay_authorized' IS DISTINCT FROM 'false'
   OR NEW.phase<>'ADMITTED' OR NEW.canonical_prepare_invocation_id IS NOT NULL OR NEW.claimant_worker_run_id IS NOT NULL
   OR NEW.advisory_rejection_receipts IS DISTINCT FROM '{}'::jsonb
   OR (to_jsonb(NEW)-ARRAY['corrective_prepare_fence','phase','canonical_prepare_invocation_id','claimant_worker_run_id','claimed_at','updated_at','advisory_rejection_receipts'])
     IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['corrective_prepare_fence','phase','canonical_prepare_invocation_id','claimant_worker_run_id','claimed_at','updated_at','advisory_rejection_receipts'])
   OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_approval_packets_v1 a
    CROSS JOIN LATERAL pg_catalog.jsonb_array_elements(a.corrective_recovery_approval->'qualification'->'rejections') r
    WHERE a.packet_id=OLD.packet_id AND a.corrective_recovery_approval->>'approved'='true'
    AND a.corrective_recovery_approval->>'approval_receipt_sha256'=NEW.corrective_prepare_fence->>'corrective_approval_receipt_sha256'
    AND r->>'child_work_id'=OLD.child_work_id AND r->>'scope_sha256'=OLD.scope_sha256
    AND r->>'rejected_invocation_id'=OLD.canonical_prepare_invocation_id::text
    AND r->>'signed_worker_run_id'=OLD.claimant_worker_run_id::text
    AND r->>'rejection_receipt_sha256'=OLD.advisory_rejection_receipts->'PREPARE'->>'observation_receipt_sha256')
  THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_ARCHIVE_SCOPE_INVALID';END IF;
  RETURN NEW;
 END IF;
 IF OLD.historical_prepare_fence IS NOT NULL AND
  (NEW.historical_prepare_fence IS DISTINCT FROM OLD.historical_prepare_fence
   OR NEW.child_work_id IS DISTINCT FROM OLD.child_work_id
   OR NEW.parent_original_work_id IS DISTINCT FROM OLD.parent_original_work_id
   OR NEW.owner_id IS DISTINCT FROM OLD.owner_id OR NEW.shift_id IS DISTINCT FROM OLD.shift_id
   OR NEW.plan_id IS DISTINCT FROM OLD.plan_id OR NEW.packet_id IS DISTINCT FROM OLD.packet_id
   OR NEW.scope_sha256 IS DISTINCT FROM OLD.scope_sha256 OR NEW.scope_index IS DISTINCT FROM OLD.scope_index
   OR NEW.source_head_sha IS DISTINCT FROM OLD.source_head_sha
   OR NEW.source_manifest_sha256 IS DISTINCT FROM OLD.source_manifest_sha256
   OR NEW.acceptance_contract_sha256 IS DISTINCT FROM OLD.acceptance_contract_sha256
   OR NEW.premodel_recovery_count IS DISTINCT FROM OLD.premodel_recovery_count
   OR NEW.canonical_prepare_invocation_id::text=OLD.historical_prepare_fence->>'invocation_id'
   OR NEW.canonical_verify_invocation_id::text=OLD.historical_prepare_fence->>'invocation_id'
   OR NEW.claimant_worker_run_id::text=OLD.historical_prepare_fence->>'worker_run_id'
   OR NEW.canonical_verify_invocation_run_id::text=OLD.historical_prepare_fence->>'worker_run_id'
   OR (OLD.canonical_prepare_invocation_id IS NOT NULL AND NEW.canonical_prepare_invocation_id IS DISTINCT FROM OLD.canonical_prepare_invocation_id)
   OR (OLD.canonical_verify_invocation_id IS NOT NULL AND NEW.canonical_verify_invocation_id IS DISTINCT FROM OLD.canonical_verify_invocation_id)
   OR (OLD.phase<>'ADMITTED' AND NEW.claim_id IS DISTINCT FROM OLD.claim_id)
   OR (OLD.claimant_worker_run_id IS NOT NULL AND NEW.claimant_worker_run_id IS DISTINCT FROM OLD.claimant_worker_run_id)
   OR NEW.phase='ADMITTED')
 THEN RAISE EXCEPTION 'FINAL_LOOP_HISTORICAL_INVOCATION_OR_CONTINUATION_IMMUTABLE';END IF;
 IF OLD.historical_prepare_fence IS NULL AND NEW.historical_prepare_fence IS NULL
  AND OLD.canonical_prepare_invocation_id IS NOT NULL
  AND NEW.canonical_prepare_invocation_id IS DISTINCT FROM OLD.canonical_prepare_invocation_id
 THEN RAISE EXCEPTION 'FINAL_LOOP_CONSUMED_PREPARATION_FENCE_IMMUTABLE';END IF;
 IF OLD.historical_prepare_fence IS NULL AND NEW.historical_prepare_fence IS NOT NULL THEN
  IF OLD.phase<>'CLAIMED' OR OLD.canonical_prepare_invocation_id IS NULL
    OR OLD.model_response_id IS NOT NULL OR OLD.review_body IS NOT NULL OR OLD.review_sha256 IS NOT NULL
    OR OLD.canonical_verify_invocation_id IS NOT NULL OR OLD.independent_review_receipt_sha256 IS NOT NULL
    OR NEW.historical_prepare_fence->>'invocation_id' IS DISTINCT FROM OLD.canonical_prepare_invocation_id::text
    OR NEW.historical_prepare_fence->>'worker_run_id' IS DISTINCT FROM OLD.claimant_worker_run_id::text
    OR NEW.historical_prepare_fence->>'claim_id' IS DISTINCT FROM OLD.claim_id::text
    OR NEW.historical_prepare_fence->>'replay_authorized' IS DISTINCT FROM 'false'
    OR NEW.historical_prepare_fence->>'provider_outcome' IS DISTINCT FROM 'UNKNOWN'
    OR NEW.historical_prepare_fence->>'premodel_recovery_count' IS DISTINCT FROM OLD.premodel_recovery_count::text
    OR NEW.premodel_recovery_count IS DISTINCT FROM OLD.premodel_recovery_count
    OR NEW.phase<>'ADMITTED' OR NEW.canonical_prepare_invocation_id IS NOT NULL
    OR NEW.claimant_worker_run_id IS NOT NULL
    OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_approval_packets_v1 a
      WHERE a.packet_id=OLD.packet_id AND a.same_obligation_recovery_approval->>'approval_receipt_sha256'=
       NEW.historical_prepare_fence->>'continuation_approval_receipt_sha256')
  THEN RAISE EXCEPTION 'FINAL_LOOP_HISTORICAL_INVOCATION_ARCHIVE_INVALID';END IF;
 END IF;
 RETURN NEW;
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_owner_approve_final_loop_child_v1(p_owner_id uuid, p_packet_id uuid, p_proposal_fingerprint text, p_manifest_sha256 text, p_approval_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v_packet record;v_plan record;v_receipt text;v_recovery jsonb;v_proposal jsonb;v_approval jsonb; v_corrective jsonb; v_release record;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'FINAL_LOOP_CHILD_OWNER_CHAT_SERVICE_REQUIRED';END IF;
 IF p_owner_id IS NULL OR p_packet_id IS NULL OR p_approval_request_id IS NULL
  OR coalesce(p_proposal_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_manifest_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_CHILD_APPROVAL_INPUT_INVALID',
  'approved',false,'execution_authorized',false); END IF;
 SELECT * INTO v_packet FROM
 reality_internal.final_loop_child_approval_packets_v1
 WHERE packet_id=p_packet_id FOR UPDATE;
 -- An additional budget must be explicitly authorized against the current
 -- qualified rejection evidence and exact active release. It cannot replace
 -- either prior approval or reset the previous budget.
 IF FOUND AND v_packet.owner_id=p_owner_id AND v_packet.source_manifest_sha256=p_manifest_sha256
 AND v_packet.state='EFFECT_RESERVED_RECONCILE_ONLY' AND v_packet.same_obligation_recovery_approval IS NOT NULL
 AND v_packet.corrective_recovery_approval IS NULL
 AND p_approval_request_id IS DISTINCT FROM v_packet.owner_approval_request_id
 AND p_approval_request_id::text IS DISTINCT FROM v_packet.same_obligation_recovery_approval->>'owner_approval_request_id'
 THEN
  v_corrective:=public.reality_read_final_loop_child_recovery_v1(v_packet.shift_id,v_packet.plan_id)->'corrective_recovery_qualification';
  IF v_corrective->>'qualification_sha256'=p_proposal_fingerprint THEN
   IF v_corrective->>'status' IS DISTINCT FROM 'CORRECTIVE_STRATEGY_QUALIFIED_ADDITIONAL_AUTHORITY_REQUIRED'
   OR v_corrective->>'owner_id' IS DISTINCT FROM p_owner_id::text OR v_corrective->>'packet_id' IS DISTINCT FROM p_packet_id::text
   OR v_corrective->>'source_manifest_sha256' IS DISTINCT FROM p_manifest_sha256
   OR v_corrective->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
   OR v_corrective->'budget'->>'remaining_prepares' IS DISTINCT FROM '0'
   OR v_corrective->'budget'->>'additional_verify_authority_required' IS DISTINCT FROM '0'
   OR v_corrective->'budget'->>'additional_prepare_authority_required' IS DISTINCT FROM pg_catalog.jsonb_array_length(v_corrective->'rejections')::text
   OR v_corrective->'budget'->>'required_prepares_to_finish' IS DISTINCT FROM pg_catalog.jsonb_array_length(v_corrective->'rejections')::text
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
    JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
    WHERE s.shift_id=v_packet.shift_id AND s.owner_id=p_owner_id AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND w.state='ACTIVE'
    AND s.planned_end_at>pg_catalog.clock_timestamp())
   THEN RETURN pg_catalog.jsonb_build_object('status','FINAL_LOOP_CORRECTIVE_DECISION_NOT_CURRENT','approved',false,'execution_authorized',false);END IF;
   SELECT a.* INTO v_release FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.owner_id=p_owner_id AND a.shift_id=v_packet.shift_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND a.runtime_scope->>'continuity_head_sha256'=v_corrective->>'continuity_head_sha256'
    AND a.runtime_scope->>'continuity_revision'=v_corrective->>'continuity_revision'
    AND a.runtime_scope->>'original_work_id'=v_packet.parent_original_work_id AND a.runtime_scope->>'source_ref'=v_packet.source_ref
    AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
    AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
    AND a.runtime_scope->>'independent_gateway_ci_verified'='true'
    AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
    AND a.runtime_scope->>'production_changed'='false'
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.owner_id=a.owner_id AND newer.shift_id=a.shift_id AND newer.capability_key=a.capability_key
     AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
    ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
   IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','FINAL_LOOP_CORRECTIVE_RELEASE_NOT_CURRENT','approved',false,'execution_authorized',false);END IF;
   v_approval:=pg_catalog.jsonb_build_object('schema','reality-final-loop-corrective-recovery-approval-v1',
    'qualification',v_corrective,'owner_approval_request_id',p_approval_request_id,
    'release_claim_id',v_release.claim_id,'release_sha',v_release.release_sha,'approved',true,
    'additional_prepare_calls',(v_corrective->'budget'->>'additional_prepare_authority_required')::int,'additional_verify_calls',0,
    'historical_invocation_replay_authorized',false,'original_job_completed',false,'production_changed',false);
   v_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(v_approval::text,'UTF8')),'hex');
   UPDATE reality_internal.final_loop_child_approval_packets_v1 SET corrective_recovery_approval=v_approval||pg_catalog.jsonb_build_object('approval_receipt_sha256',v_receipt)
   WHERE packet_id=p_packet_id AND corrective_recovery_approval IS NULL;
   IF NOT FOUND THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_APPROVAL_RACE';END IF;
   RETURN pg_catalog.jsonb_build_object('status','FINAL_LOOP_CORRECTIVE_RECOVERY_APPROVED_ONCE','packet_id',p_packet_id,
    'owner_id',p_owner_id,'shift_id',v_packet.shift_id,'parent_original_work_id',v_packet.parent_original_work_id,'source_ref',v_packet.source_ref,
    'source_manifest_sha256',p_manifest_sha256,'proposal_sha256',p_proposal_fingerprint,'approval_receipt_sha256',v_receipt,
    'approved',true,'execution_authorized',false,'historical_invocation_replay_authorized',false,'child_originals_admitted',0,
    'original_job_completed',false,'production_changed',false);
  END IF;
 END IF;
 -- The existing authenticated owner service may accept the exact recovery
 -- fingerprint, not reuse the first goal approval as a new model budget.
 IF FOUND AND v_packet.owner_id=p_owner_id AND v_packet.source_manifest_sha256=p_manifest_sha256
  AND v_packet.state='EFFECT_RESERVED_RECONCILE_ONLY'
  AND v_packet.owner_approval_receipt_sha256 IS NOT NULL
  AND v_packet.same_obligation_recovery_approval IS NULL
  AND p_approval_request_id IS DISTINCT FROM v_packet.owner_approval_request_id
  AND p_proposal_fingerprint IS DISTINCT FROM v_packet.proposal_fingerprint THEN
  v_recovery:=public.reality_read_final_loop_child_recovery_v1(v_packet.shift_id,v_packet.plan_id)->'recovery_qualification';
  v_proposal:=v_recovery->'proposal';
  IF v_recovery->>'status' IS DISTINCT FROM 'SAME_ORIGINAL_MISSING_REVIEW_WORK_QUALIFIED_FOR_EXACT_OWNER_DECISION'
   OR v_recovery->>'proposal_sha256' IS DISTINCT FROM p_proposal_fingerprint
   OR v_proposal->>'owner_id' IS DISTINCT FROM p_owner_id::text
   OR v_proposal->>'packet_id' IS DISTINCT FROM p_packet_id::text
   OR v_proposal->>'source_manifest_sha256' IS DISTINCT FROM p_manifest_sha256
   OR v_proposal->>'prior_owner_approval_receipt_sha256' IS DISTINCT FROM v_packet.owner_approval_receipt_sha256
   OR v_proposal->'terminal_recovery_history'->>'remaining_attempts' IS DISTINCT FROM '0'
   OR v_proposal->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
   OR v_proposal->>'new_budget_authorized' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
     JOIN reality_internal.governed_employee_completion_warrants_v1 w
      ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
     WHERE s.shift_id=v_packet.shift_id AND s.owner_id=p_owner_id
      AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND w.state='ACTIVE')
  THEN RETURN pg_catalog.jsonb_build_object('status','FINAL_LOOP_SAME_OBLIGATION_RECOVERY_APPROVAL_STALE','approved',false,'execution_authorized',false);END IF;
  v_approval:=pg_catalog.jsonb_build_object('schema','reality-final-loop-same-obligation-recovery-approval-v1',
   'proposal',v_proposal,'proposal_sha256',p_proposal_fingerprint,'owner_approval_request_id',p_approval_request_id,
   'approved',true,'historical_invocation_replay_authorized',false,'original_job_completed',false,'production_changed',false);
  v_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(v_approval::text,'UTF8')),'hex');
  UPDATE reality_internal.final_loop_child_approval_packets_v1
   SET same_obligation_recovery_approval=v_approval||pg_catalog.jsonb_build_object('approval_receipt_sha256',v_receipt)
   WHERE packet_id=p_packet_id AND same_obligation_recovery_approval IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'FINAL_LOOP_SAME_OBLIGATION_RECOVERY_APPROVAL_RACE';END IF;
  RETURN pg_catalog.jsonb_build_object('status','FINAL_LOOP_SAME_OBLIGATION_RECOVERY_APPROVED_ONCE',
   'packet_id',p_packet_id,'owner_id',p_owner_id,'shift_id',v_packet.shift_id,
   'parent_original_work_id',v_packet.parent_original_work_id,'source_ref',v_packet.source_ref,
   'source_manifest_sha256',p_manifest_sha256,'acceptance_contract_sha256',v_packet.acceptance_contract_sha256,
   'proposal_sha256',p_proposal_fingerprint,'approval_receipt_sha256',v_receipt,
   'approved',true,'execution_authorized',false,'historical_invocation_replay_authorized',false,
   'child_originals_admitted',0,'original_job_completed',false,'production_changed',false);
 END IF;
 IF NOT FOUND OR v_packet.owner_id<>p_owner_id
  OR v_packet.proposal_fingerprint<>p_proposal_fingerprint
  OR v_packet.source_manifest_sha256<>p_manifest_sha256
  OR v_packet.state<>'AWAITING_EXACT_OWNER_APPROVAL'
  OR v_packet.approved_at IS NOT NULL
  OR v_packet.owner_approval_receipt_sha256 IS NOT NULL
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_CHILD_APPROVAL_NOT_CURRENT_OR_ALREADY_USED',
  'approved',false,'execution_authorized',false);END IF;
 SELECT * INTO v_plan FROM reality_internal.final_loop_pr_source_plans_v1
 WHERE plan_id=v_packet.plan_id AND owner_id=p_owner_id
  AND source_manifest_sha256=p_manifest_sha256
  AND parent_original_work_id=v_packet.parent_original_work_id;
 IF NOT FOUND OR NOT EXISTS(
  SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
  JOIN reality_internal.governed_employee_completion_warrants_v1 w
   ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
  WHERE s.shift_id=v_packet.shift_id AND s.owner_id=p_owner_id
   AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
   AND s.planned_end_at='infinity'::timestamptz AND w.state='ACTIVE')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 r
   WHERE r.shift_id=v_packet.shift_id
    AND r.original_work_id=v_packet.parent_original_work_id
    AND r.owner_id=p_owner_id AND r.phase='BLOCKED'
    AND r.provider_comment_id IS NULL AND r.settlement_receipt_id IS NULL)
  OR v_packet.acceptance_contract_sha256 IS DISTINCT FROM
   reality_internal.final_loop_pr_review_acceptance_digest_v1(v_plan.plan_id)
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_CHILD_APPROVAL_PARENT_ACCEPTANCE_STALE',
  'approved',false,'execution_authorized',false);END IF;
 v_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(pg_catalog.jsonb_build_object(
   'packet_id',v_packet.packet_id,'owner_id',p_owner_id,
   'proposal_fingerprint',v_packet.proposal_fingerprint,
   'manifest_sha256',v_packet.source_manifest_sha256,
   'acceptance_contract_sha256',v_packet.acceptance_contract_sha256,
   'approval_request_id',p_approval_request_id)::text,'UTF8')),'hex');
 UPDATE reality_internal.final_loop_child_approval_packets_v1
 SET state='APPROVED_ONCE',owner_approval_request_id=p_approval_request_id,
  owner_approval_receipt_sha256=v_receipt,
  approved_at=pg_catalog.clock_timestamp()
 WHERE packet_id=p_packet_id AND state='AWAITING_EXACT_OWNER_APPROVAL';
 RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_EXACT_CHILD_REVIEW_OWNER_APPROVED_ONCE',
  'packet_id',v_packet.packet_id,'owner_id',p_owner_id,
  'shift_id',v_packet.shift_id,
  'parent_original_work_id',v_packet.parent_original_work_id,
  'source_ref',v_packet.source_ref,
  'source_manifest_sha256',v_packet.source_manifest_sha256,
  'acceptance_contract_sha256',v_packet.acceptance_contract_sha256,
  'approval_receipt_sha256',v_receipt,
  'approved',true,'execution_authorized',false,
  'child_originals_admitted',0,'original_job_completed',false,
  'production_changed',false);
END $function$
;
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_approved_recovery_candidate_v1(p_shift_id uuid, p_plan_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; g jsonb; ob jsonb; e jsonb; q jsonb; approval jsonb; proposal jsonb; candidate jsonb; c record;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RETURN NULL;END IF;
 candidate:=reality_internal.read_final_loop_corrective_candidate_v1(p_shift_id,p_plan_id);
 IF candidate IS NOT NULL THEN RETURN candidate;END IF;
 SELECT packet.* INTO a FROM reality_internal.final_loop_child_approval_packets_v1 packet
 WHERE packet.shift_id=p_shift_id AND packet.plan_id=p_plan_id AND packet.state='EFFECT_RESERVED_RECONCILE_ONLY'
 AND packet.authority_effect='READ_ONLY_INTERNAL_PR_REVIEW' AND packet.same_obligation_recovery_approval IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL;END IF;
 approval:=a.same_obligation_recovery_approval;proposal:=approval->'proposal';
 IF approval->>'schema' IS DISTINCT FROM 'reality-final-loop-same-obligation-recovery-approval-v1'
 OR approval->>'approval_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((approval-'approval_receipt_sha256')::text,'UTF8')),'hex')
 OR approval->>'proposal_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proposal::text,'UTF8')),'hex')
 OR approval->>'owner_approval_request_id' IS NULL OR approval->>'owner_approval_request_id'=a.owner_approval_request_id::text
 OR approval->>'approved' IS DISTINCT FROM 'true' OR approval->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
 OR proposal->>'owner_id' IS DISTINCT FROM a.owner_id::text OR proposal->>'shift_id' IS DISTINCT FROM a.shift_id::text
 OR proposal->>'plan_id' IS DISTINCT FROM a.plan_id::text OR proposal->>'packet_id' IS DISTINCT FROM a.packet_id::text
 OR proposal->>'original_work_id' IS DISTINCT FROM a.parent_original_work_id OR proposal->>'source_ref' IS DISTINCT FROM a.source_ref
 OR proposal->>'source_manifest_sha256' IS DISTINCT FROM a.source_manifest_sha256
 OR proposal->>'acceptance_contract_sha256' IS DISTINCT FROM a.acceptance_contract_sha256
 OR proposal->>'prior_owner_approval_receipt_sha256' IS DISTINCT FROM a.owner_approval_receipt_sha256
 OR proposal->'terminal_recovery_history'->>'remaining_attempts' IS DISTINCT FROM '0'
 OR proposal->'terminal_recovery_history'->>'new_attempt_authorized' IS DISTINCT FROM 'false'
 OR proposal->>'historical_invocation_replay_authorized' IS DISTINCT FROM 'false'
 OR proposal->>'new_budget_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(proposal->'unfinished_scopes') IS DISTINCT FROM 'array'
 OR pg_catalog.jsonb_array_length(proposal->'unfinished_scopes')<1
 OR proposal->>'proposed_max_new_prepare_calls' IS DISTINCT FROM pg_catalog.jsonb_array_length(proposal->'unfinished_scopes')::text
 OR proposal->>'proposed_max_new_independent_verify_calls' IS DISTINCT FROM pg_catalog.jsonb_array_length(proposal->'unfinished_scopes')::text
 OR proposal->>'proposed_max_new_provider_calls' IS DISTINCT FROM (2*pg_catalog.jsonb_array_length(proposal->'unfinished_scopes'))::text
 THEN RETURN NULL;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM a.owner_id::text OR g->>'continuity_root_id' IS DISTINCT FROM proposal->>'continuity_root_id'
 OR g->>'no_new_executable_authority' IS DISTINCT FROM 'true' OR g->>'execution_authorized' IS DISTINCT FROM 'false'
 OR g->>'original_job_completed' IS DISTINCT FROM 'false' OR g->>'production_changed' IS DISTINCT FROM 'false'
 OR g->>'worldline_parent_links_verified' IS DISTINCT FROM 'true' OR g->>'unverified_handoffs' IS DISTINCT FROM '0'
 THEN RETURN NULL;END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(g->'obligations') x
 WHERE x->>'original_work_id'=a.parent_original_work_id AND x->>'source_ref'=a.source_ref
 AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
 AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false';
 e:=ob->'execution_spine_readback';
 IF e->>'status' IS DISTINCT FROM 'SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
 OR e->>'canonical_return_committed' IS DISTINCT FROM 'true'
 OR e->>'replay_authorized' IS DISTINCT FROM 'false'
 OR e->>'provider_outcome_verified' IS DISTINCT FROM 'false'
 THEN RETURN NULL;END IF;
 -- Do not allocate preparation while a current preparation or independent
 -- verification needs readback, or after an interrupted continuation.
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 ch WHERE ch.packet_id=a.packet_id
  AND (ch.phase IN ('ADMITTED','PREPARED','SOURCE_ARTIFACT_CHECKED')
   OR (ch.historical_prepare_fence IS NOT NULL AND ch.phase<>'INDEPENDENTLY_VERIFIED'
     AND NOT reality_internal.final_loop_known_prepare_rejection_returned_v1(ch.child_work_id,a.packet_id,e))))
 THEN RETURN NULL;END IF;
 -- The prior approval already covers one distinct preparation per scope.
 IF (SELECT count(*) FROM reality_internal.final_loop_child_review_work_v1 ch
  WHERE ch.packet_id=a.packet_id AND ch.historical_prepare_fence IS NOT NULL
  AND ch.canonical_prepare_invocation_id IS NOT NULL)>=pg_catalog.jsonb_array_length(proposal->'unfinished_scopes')
 THEN RETURN NULL;END IF;
 SELECT ch.*, x AS proposed_scope INTO c
 FROM reality_internal.final_loop_child_review_work_v1 ch
 JOIN LATERAL pg_catalog.jsonb_array_elements(proposal->'unfinished_scopes') x
  ON x->>'child_work_id'=ch.child_work_id AND x->>'scope_sha256'=ch.scope_sha256 AND x->>'scope_index'=ch.scope_index::text
  AND x->>'historical_invocation_id'=ch.canonical_prepare_invocation_id::text
  AND x->>'historical_worker_run_id'=ch.claimant_worker_run_id::text
 WHERE ch.packet_id=a.packet_id AND ch.plan_id=a.plan_id AND ch.owner_id=a.owner_id AND ch.shift_id=a.shift_id
 AND ch.parent_original_work_id=a.parent_original_work_id AND ch.source_head_sha=proposal->>'source_head_sha'
 AND ch.source_manifest_sha256=a.source_manifest_sha256 AND ch.acceptance_contract_sha256=a.acceptance_contract_sha256
 AND ch.phase='CLAIMED' AND ch.historical_prepare_fence IS NULL AND ch.premodel_recovery_count=1
 AND ch.model_response_id IS NULL AND ch.review_body IS NULL AND ch.review_sha256 IS NULL
 AND ch.canonical_verify_invocation_id IS NULL AND ch.independent_review_receipt_sha256 IS NULL
 AND x->>'historical_provider_outcome'='UNKNOWN' AND x->>'historical_invocation_replay_authorized'='false'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(e->'observations') z
  WHERE z->>'child_work_id'=ch.child_work_id AND z->>'scope_sha256'=ch.scope_sha256
   AND z->>'invocation_id'=ch.canonical_prepare_invocation_id::text AND z->>'worker_run_id'=ch.claimant_worker_run_id::text
   AND z->>'event_id'=x->>'historical_event_id' AND z->>'release_sha'=x->>'historical_release_sha'
   AND z->>'model_artifact_recorded'='false' AND z->>'provider_outcome_verified'='false' AND z->>'replay_authorized'='false')
 ORDER BY ch.scope_index LIMIT 1;
 IF NOT FOUND THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('child_work_id',c.child_work_id,'scope_sha256',c.scope_sha256,
  'scope_index',c.scope_index,'historical_invocation_id',c.canonical_prepare_invocation_id,'historical_worker_run_id',c.claimant_worker_run_id,
  'proposal_sha256',approval->>'proposal_sha256','approval_receipt_sha256',approval->>'approval_receipt_sha256',
  'continuity_head_sha256',g->>'continuity_head_sha256','continuity_revision',g->'revision',
  'historical_invocation_replay_authorized',false,'new_original_admitted',false,'execution_authorized',false);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_claim_final_loop_child_review_v1(p_shift_id uuid, p_worker_run_id uuid, p_canonical_handoff jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE h jsonb:=p_canonical_handoff; scope_check jsonb; c jsonb; continuation jsonb; archive jsonb; previous record;
BEGIN
 scope_check:=reality_internal.check_final_loop_canonical_child_scope_v1(p_shift_id,p_worker_run_id,h);
 IF scope_check->>'status' IS DISTINCT FROM 'FINAL_LOOP_CANONICAL_CHILD_SCOPE_CURRENT'
 THEN RETURN scope_check;END IF;
 -- Only the exact already approved bounded scope can change its active
 -- claim pointer. The complete old fence remains immutable on the SAME child.
 continuation:=reality_internal.read_final_loop_approved_recovery_candidate_v1(p_shift_id,(h->>'plan_id')::uuid);
 IF continuation IS NOT NULL AND continuation ? 'corrective_approval_receipt_sha256' THEN
  IF continuation->>'continuity_head_sha256' IS DISTINCT FROM h->>'continuity_head_sha256'
   OR continuation->>'continuity_revision' IS DISTINCT FROM h->>'revision'
   OR continuation->>'historical_worker_run_id'=p_worker_run_id::text
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    WHERE w.worker_run_id=p_worker_run_id AND w.release_claim_id::text=continuation->>'release_claim_id'
     AND w.owner_id::text=h->>'owner_id' AND w.shift_id=p_shift_id)
  THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_CONTINUATION_SCOPE_DRIFT';END IF;
  SELECT * INTO previous FROM reality_internal.final_loop_child_review_work_v1 x
   WHERE x.child_work_id=continuation->>'child_work_id' AND x.packet_id::text=h->>'packet_id'
    AND x.plan_id::text=h->>'plan_id' AND x.shift_id=p_shift_id
    AND x.canonical_prepare_invocation_id::text=continuation->>'historical_invocation_id'
    AND x.claimant_worker_run_id::text=continuation->>'historical_worker_run_id'
    AND x.advisory_rejection_receipts->'PREPARE'->>'observation_receipt_sha256'=continuation->>'rejection_receipt_sha256'
    AND x.historical_prepare_fence IS NOT NULL AND x.corrective_prepare_fence IS NULL AND x.phase='CLAIMED' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_CLAIM_RACE';END IF;
  archive:=pg_catalog.jsonb_build_object('schema','reality-final-loop-corrective-preparation-fence-v1',
   'claim_id',previous.claim_id,'worker_run_id',previous.claimant_worker_run_id,'invocation_id',previous.canonical_prepare_invocation_id,
   'claimed_at',previous.claimed_at,'rejection_receipts',previous.advisory_rejection_receipts,
   'provider_outcome','KNOWN_RESPONSE_REJECTED','replay_authorized',false,
   'corrective_approval_receipt_sha256',continuation->>'corrective_approval_receipt_sha256',
   'qualification_sha256',continuation->>'proposal_sha256','original_job_completed',false,'production_changed',false);
  UPDATE reality_internal.final_loop_child_review_work_v1 SET corrective_prepare_fence=archive,phase='ADMITTED',
   canonical_prepare_invocation_id=NULL,claimant_worker_run_id=NULL,claimed_at=NULL,advisory_rejection_receipts='{}'::jsonb,
   updated_at=pg_catalog.clock_timestamp()
  WHERE child_work_id=previous.child_work_id AND corrective_prepare_fence IS NULL AND phase='CLAIMED';
  IF NOT FOUND THEN RAISE EXCEPTION 'FINAL_LOOP_CORRECTIVE_ARCHIVE_RACE';END IF;
 ELSIF continuation IS NOT NULL THEN
  IF continuation->>'continuity_head_sha256' IS DISTINCT FROM h->>'continuity_head_sha256'
   OR continuation->>'continuity_revision' IS DISTINCT FROM h->>'revision'
   OR continuation->>'historical_worker_run_id'=p_worker_run_id::text
  THEN RAISE EXCEPTION 'FINAL_LOOP_RECOVERY_CONTINUATION_SCOPE_DRIFT';END IF;
  SELECT * INTO previous FROM reality_internal.final_loop_child_review_work_v1 x
   WHERE x.child_work_id=continuation->>'child_work_id' AND x.packet_id::text=h->>'packet_id'
    AND x.plan_id::text=h->>'plan_id' AND x.shift_id=p_shift_id
    AND x.canonical_prepare_invocation_id::text=continuation->>'historical_invocation_id'
    AND x.claimant_worker_run_id::text=continuation->>'historical_worker_run_id'
    AND x.historical_prepare_fence IS NULL AND x.phase='CLAIMED' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'FINAL_LOOP_RECOVERY_CONTINUATION_CLAIM_RACE';END IF;
  archive:=pg_catalog.jsonb_build_object('schema','reality-final-loop-historical-preparation-fence-v1',
    'claim_id',previous.claim_id,'worker_run_id',previous.claimant_worker_run_id,
    'invocation_id',previous.canonical_prepare_invocation_id,'claimed_at',previous.claimed_at,
    'premodel_recovery_count',previous.premodel_recovery_count,'provider_outcome','UNKNOWN',
    'replay_authorized',false,'continuation_proposal_sha256',continuation->>'proposal_sha256',
    'continuation_approval_receipt_sha256',continuation->>'approval_receipt_sha256',
    'historical_observation_preserved',true,'original_job_completed',false,'production_changed',false);
  UPDATE reality_internal.final_loop_child_review_work_v1 SET historical_prepare_fence=archive,
    phase='ADMITTED',canonical_prepare_invocation_id=NULL,claimant_worker_run_id=NULL,claimed_at=NULL,
    updated_at=pg_catalog.clock_timestamp()
  WHERE child_work_id=previous.child_work_id AND historical_prepare_fence IS NULL AND phase='CLAIMED';
  IF NOT FOUND THEN RAISE EXCEPTION 'FINAL_LOOP_RECOVERY_CONTINUATION_ARCHIVE_RACE';END IF;
 END IF;
 -- Reuse the existing transactional allocator. If its selection differs,
 -- raise and roll back ALL changes; no other parent can be reserved.
 c:=public.reality_claim_final_loop_child_review_v1(p_shift_id,p_worker_run_id);
 IF c->>'status' IS DISTINCT FROM 'FINAL_LOOP_EXACT_SIGNED_CHILD_CLAIMED_ONCE'
  OR c->>'owner_id' IS DISTINCT FROM h->>'owner_id'
  OR c->>'shift_id' IS DISTINCT FROM h->>'shift_id'
  OR c->>'parent_original_work_id' IS DISTINCT FROM h->>'parent_original_work_id'
  OR c->>'source_ref' IS DISTINCT FROM h->>'source_ref'
  OR c->>'source_head_sha' IS DISTINCT FROM h->>'source_head_sha'
  OR c->>'source_proof_sha256' IS DISTINCT FROM h->>'source_proof_sha256'
  OR c->>'source_manifest_sha256' IS DISTINCT FROM h->>'source_manifest_sha256'
  OR c->>'acceptance_contract_sha256' IS DISTINCT FROM h->>'acceptance_contract_sha256'
  OR c->>'approval_receipt_sha256' IS DISTINCT FROM h->>'owner_approval_receipt_sha256'
  OR c->>'claimant_worker_run_id' IS DISTINCT FROM p_worker_run_id::text
  OR c->>'original_job_completed' IS DISTINCT FROM 'false'
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(h->'scope_fingerprints') s
    WHERE s->>'index'=c->>'scope_index' AND s->>'scope_sha256'=c->>'scope_sha256')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 x
    WHERE x.child_work_id=c->>'child_work_id' AND x.packet_id::text=h->>'packet_id'
     AND x.plan_id::text=h->>'plan_id' AND x.claim_id::text=c->>'claim_id'
     AND x.claimant_worker_run_id=p_worker_run_id AND x.phase='CLAIMED')
 THEN RAISE EXCEPTION 'FINAL_LOOP_CANONICAL_CHILD_ATOMIC_CLAIM_SCOPE_MISMATCH';END IF;
 IF continuation IS NOT NULL THEN
  IF c->>'child_work_id' IS DISTINCT FROM continuation->>'child_work_id'
   OR c->>'claim_id' IS NOT DISTINCT FROM previous.claim_id::text
   OR c->>'claimant_worker_run_id' IS NOT DISTINCT FROM previous.claimant_worker_run_id::text
  THEN RAISE EXCEPTION 'FINAL_LOOP_RECOVERY_CONTINUATION_WRONG_CHILD_NO_REPLAY';END IF;
  IF continuation ? 'corrective_approval_receipt_sha256' THEN
   c:=c||pg_catalog.jsonb_build_object('corrective_continuation',continuation,'corrective_prepare_fence',archive,
    'historical_prepare_fence',previous.historical_prepare_fence,'historical_invocation_replay_authorized',false);
  ELSE
  c:=c||pg_catalog.jsonb_build_object('same_obligation_continuation',continuation,
   'historical_prepare_fence',archive,'historical_invocation_replay_authorized',false);
  END IF;
 END IF;
 -- Carry a reference to the SAME claim. It is not a bearer token or
 -- a permission to invoke a model without fresh canonical readback.
 RETURN c||pg_catalog.jsonb_build_object(
  'canonical_scope_bound',true,'canonical_claim_required',true,
  'continuity_root_id',h->'continuity_root_id',
  'continuity_head_sha256',h->'continuity_head_sha256','revision',h->'revision',
  'packet_id',h->'packet_id','plan_id',h->'plan_id',
  'execution_authorized',false,'isolated_model_invoked',false,
  'original_job_completed',false,'production_changed',false);
END $function$
;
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
   'corrective_prepare_fence',c.corrective_prepare_fence,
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
  'corrective_approval_receipt_sha256',v_packet.corrective_recovery_approval->>'approval_receipt_sha256',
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
CREATE OR REPLACE FUNCTION public.reality_fence_final_loop_child_transport_v1(p_child_work_id text, p_claim_id uuid, p_worker_run_id uuid, p_mode text, p_invocation_id uuid, p_begin boolean, p_canonical_handoff jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a jsonb; n integer; v reality_internal.final_loop_child_review_work_v1%rowtype;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FINAL_LOOP_CHILD_TRANSPORT_SERVICE_ONLY';END IF;
 IF p_begin IS NULL OR p_invocation_id IS NULL OR p_worker_run_id IS NULL
  OR coalesce(p_child_work_id,'') !~ '^work:[a-f0-9]{32}$'
  OR coalesce(p_mode,'') NOT IN ('PREPARE','VERIFY')
  OR (p_mode='PREPARE' AND p_claim_id IS NULL)
  OR (p_mode='VERIFY' AND p_claim_id IS NOT NULL)
 THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_SCOPE_INVALID');END IF;
 -- Existing canonical scope and release guard takes the shift/warrant lock.
 IF p_mode='PREPARE' THEN
  a:=public.reality_read_final_loop_child_model_scope_v1(
   p_child_work_id,p_claim_id,p_worker_run_id,p_canonical_handoff);
  IF a->>'status' IS DISTINCT FROM 'FINAL_LOOP_CHILD_CURRENT_SIGNED_MODEL_READBACK'
   OR a->>'model_authorized' IS DISTINCT FROM 'true'
  THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_AUTHORITY_UNVERIFIED');END IF;
 ELSE
  a:=public.reality_read_final_loop_child_verify_v1(
   (p_canonical_handoff->>'shift_id')::uuid,p_worker_run_id,p_canonical_handoff);
  IF a->>'status' IS DISTINCT FROM 'FINAL_LOOP_INDEPENDENT_CHILD_VERIFICATION_CANDIDATE'
   OR a->>'child_work_id' IS DISTINCT FROM p_child_work_id
   OR a->>'independent_verifier_run_id' IS DISTINCT FROM p_worker_run_id::text
  THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_VERIFIER_UNVERIFIED');END IF;
 END IF;
 SELECT * INTO v FROM reality_internal.final_loop_child_review_work_v1 c
 WHERE c.child_work_id=p_child_work_id FOR UPDATE;
 IF NOT FOUND OR NOT reality_internal.final_loop_canonical_child_matches_v1(p_child_work_id,p_canonical_handoff)
 THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_ORIGINAL_DRIFT');END IF;
 -- A distinct continuation must never consume a historical invocation ID,
 -- even if a delayed signed request arrives after the new claim exists.
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
  WHERE c.historical_prepare_fence->>'invocation_id'=p_invocation_id::text OR c.corrective_prepare_fence->>'invocation_id'=p_invocation_id::text)
 THEN RETURN pg_catalog.jsonb_build_object('status','FINAL_LOOP_CHILD_HISTORICAL_INVOCATION_NO_REPLAY');END IF;
 IF p_mode='PREPARE' THEN
  IF v.phase<>'CLAIMED' OR v.claim_id IS DISTINCT FROM p_claim_id
   OR v.claimant_worker_run_id IS DISTINCT FROM p_worker_run_id
  THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_CLAIM_DRIFT');END IF;
  IF p_begin THEN
   UPDATE reality_internal.final_loop_child_review_work_v1
   SET canonical_prepare_invocation_id=p_invocation_id,
    -- Existing premodel recovery must NOT readmit a possibly invoked model.
    premodel_recovery_count=greatest(premodel_recovery_count,1)
   WHERE child_work_id=p_child_work_id AND canonical_prepare_invocation_id IS NULL
    AND phase='CLAIMED' AND claim_id=p_claim_id AND claimant_worker_run_id=p_worker_run_id;
   GET DIAGNOSTICS n=ROW_COUNT;
   IF n<>1 THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_ALREADY_FENCED_NO_REPLAY');END IF;
  ELSIF v.canonical_prepare_invocation_id IS DISTINCT FROM p_invocation_id
  THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_INVOCATION_MISMATCH');END IF;
 ELSE
  IF v.phase<>'PREPARED' OR v.claimant_worker_run_id=p_worker_run_id
  THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_VERIFIER_DRIFT');END IF;
  IF p_begin THEN
   UPDATE reality_internal.final_loop_child_review_work_v1
   SET canonical_verify_invocation_id=p_invocation_id,
    canonical_verify_invocation_run_id=p_worker_run_id
   WHERE child_work_id=p_child_work_id AND phase='PREPARED'
    AND canonical_verify_invocation_id IS NULL AND claimant_worker_run_id<>p_worker_run_id;
   GET DIAGNOSTICS n=ROW_COUNT;
   IF n<>1 THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_ALREADY_FENCED_NO_REPLAY');END IF;
  ELSIF v.canonical_verify_invocation_id IS DISTINCT FROM p_invocation_id
   OR v.canonical_verify_invocation_run_id IS DISTINCT FROM p_worker_run_id
  THEN RETURN jsonb_build_object('status','FINAL_LOOP_CHILD_TRANSPORT_INVOCATION_MISMATCH');END IF;
 END IF;
 RETURN a;
END $function$
;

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
 corrective_anchor:=coalesce(corrective->>'release_claim_id'=a.claim_id::text
  AND corrective->>'release_sha'=a.release_sha AND corrective->>'approved'='true'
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
CREATE OR REPLACE FUNCTION reality_internal.stage_final_loop_bounded_recovery_continuation_v1(p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; g jsonb; ob jsonb; spine jsonb; chain jsonb; candidate jsonb; packet record;
 qsub record; head_event record; prepared record; previous_digest text; qualifier text; causal text; fresh uuid;
BEGIN
 IF current_user<>'postgres' OR p_request_id IS NULL THEN RETURN NULL;END IF;
 SELECT x.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
   AND w.plan_fingerprint=s.plan_fingerprint
 WHERE x.request_id=p_request_id AND x.state='CLAIMED_ONCE'
  AND x.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND x.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND s.planned_start_at<=pg_catalog.clock_timestamp()
  AND w.state='ACTIVE' AND w.mode IN ('UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS','UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS')
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=x.runtime_scope->>'source_ref')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.owner_id=x.owner_id AND newer.shift_id=x.shift_id AND newer.capability_key=x.capability_key
   AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>x.provider_alias_observed_at)
 FOR UPDATE OF s,w;
 IF NOT FOUND THEN RETURN NULL;END IF;
 -- The maintenance lane does not depend on the business acceptance reader.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1 w
  WHERE w.owner_id=a.owner_id AND w.shift_id=a.shift_id AND w.plan_fingerprint=a.runtime_scope->>'plan_fingerprint'
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS') THEN
  IF NOT EXISTS(
     SELECT 1 FROM pg_catalog.jsonb_array_elements(reality_internal.read_final_loop_child_approval_preflight_v1(a.shift_id)->'plans') q
     WHERE q->>'parent_original_work_id'=a.runtime_scope->>'original_work_id'
      AND q->>'source_ref'=a.runtime_scope->>'source_ref'
      AND q->>'independent_goal_acceptance_verified'='true'
      AND q->>'owner_approval_claim_window_current'='true'
      AND q->'canonical_review_handoff'->>'owner_id'=a.owner_id::text
      AND q->'canonical_review_handoff'->>'shift_id'=a.shift_id::text
      AND q->'canonical_review_handoff'->>'plan_fingerprint'=(a.runtime_scope->>'plan_fingerprint')
      AND q->'canonical_review_handoff'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
      AND q->'canonical_review_handoff'->>'owner_approval_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
      AND q->'canonical_review_handoff'->>'execution_authorized'='false') THEN RETURN NULL;END IF;
 END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(a.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR g->>'owner_id' IS DISTINCT FROM a.owner_id::text OR g->>'shift_id' IS DISTINCT FROM a.shift_id::text
  OR g->>'unverified_handoffs' IS DISTINCT FROM '0' OR g->>'worldline_parent_links_verified' IS DISTINCT FROM 'true'
  OR g->>'no_new_executable_authority' IS DISTINCT FROM 'true' OR g->>'original_job_completed' IS DISTINCT FROM 'false'
  OR g->>'execution_authorized' IS DISTINCT FROM 'false' OR g->>'production_changed' IS DISTINCT FROM 'false'
 THEN RETURN NULL;END IF;
 chain:=reality_internal.read_final_loop_bounded_release_chain_v1(a.claim_id,g->>'continuity_head_sha256',(g->>'revision')::bigint);
 IF chain IS NULL THEN RETURN NULL;END IF;
 SELECT x INTO ob FROM pg_catalog.jsonb_array_elements(g->'obligations') x
 WHERE x->>'original_work_id'=chain->>'original_work_id' AND x->>'source_ref'=chain->>'source_ref'
  AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true' AND x->>'source_proof_verified'='true'
  AND x->>'next_qualified_action'='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND x->>'independent_original_outcome_verified'='false'
  AND x->>'qualifier_receipt_sha256'=chain->>'qualifier_receipt_sha256';
 IF NOT FOUND THEN RETURN NULL;END IF;
 spine:=ob->'execution_spine_readback';qualifier:=ob->>'qualifier_receipt_sha256';
 IF spine->>'status' IS DISTINCT FROM 'SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
  OR spine->>'canonical_return_committed' IS DISTINCT FROM 'true' OR spine->>'replay_authorized' IS DISTINCT FROM 'false'
  OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=a.shift_id AND e.state='SHADOW_PENDING')
  OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=a.shift_id
     AND e.original_work_id=chain->>'original_work_id' AND e.release_continuation_claim_id=a.claim_id
     AND e.continuity_revision=(g->>'revision')::bigint)
 THEN RETURN NULL;END IF;
 SELECT * INTO packet FROM reality_internal.final_loop_child_approval_packets_v1
 WHERE packet_id=(chain->>'packet_id')::uuid AND plan_id=(chain->>'plan_id')::uuid;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF (chain->>'bounded_chain_steps')::int=0 OR chain->>'last_entity_type'='reality_final_loop_independent_child_receipt_observation_v1' THEN
  candidate:=reality_internal.read_final_loop_approved_recovery_candidate_v1(a.shift_id,packet.plan_id);
  IF candidate IS NULL OR candidate->>'approval_receipt_sha256' IS DISTINCT FROM chain->>'approval_receipt_sha256'
   OR candidate->>'continuity_head_sha256' IS DISTINCT FROM g->>'continuity_head_sha256'
   OR candidate->>'continuity_revision' IS DISTINCT FROM g->>'revision'
   OR candidate->>'corrective_approval_receipt_sha256' IS DISTINCT FROM chain->>'corrective_approval_receipt_sha256' THEN RETURN NULL;END IF;
  IF (chain->>'bounded_chain_steps')::int=0 THEN
   previous_digest:=coalesce(chain->>'corrective_approval_receipt_sha256',chain->>'approval_receipt_sha256');
  ELSE
   SELECT u.* INTO head_event FROM public.universe_events u
   WHERE u.continuity_root_id::text=g->>'continuity_root_id' AND 'sha256:'||u.lineage_hash=g->>'continuity_head_sha256'
    AND u.entity_type='reality_final_loop_independent_child_receipt_observation_v1'
    AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(ob->'independent_child_receipt_readback') rr
     WHERE rr->>'event_id'=u.event_id::text AND rr->'receipt'=u.payload->'independent_child_receipt');
   IF NOT FOUND THEN RETURN NULL;END IF;
   previous_digest:=head_event.payload->'independent_child_receipt'->>'independent_review_receipt_sha256';
  END IF;
 ELSIF chain->>'last_entity_type'='reality_final_loop_invocation_observation_v1' THEN
  -- Only the prepared, approved continuation may enter the existing verifier.
  SELECT c.* INTO prepared FROM reality_internal.final_loop_child_review_work_v1 c
  JOIN reality_internal.signed_worker_actual_runs_v1 prep ON prep.run_id=c.claimant_worker_run_id
   AND prep.status='COMPLETED' AND prep.finished_at IS NOT NULL
  WHERE c.packet_id=packet.packet_id AND c.phase='PREPARED'
   AND c.historical_prepare_fence->>'continuation_approval_receipt_sha256'=chain->>'approval_receipt_sha256'
   AND (chain->>'corrective_approval_receipt_sha256' IS NULL OR c.corrective_prepare_fence->>'corrective_approval_receipt_sha256'=chain->>'corrective_approval_receipt_sha256')
   AND c.canonical_verify_invocation_id IS NULL AND c.independent_review_receipt_sha256 IS NULL
   AND c.canonical_prepare_invocation_id IS NOT NULL AND c.model_response_id IS NOT NULL
   AND c.review_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(c.review_body,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(spine->'observations') x
    WHERE x->>'child_work_id'=c.child_work_id AND x->>'scope_sha256'=c.scope_sha256
     AND x->>'invocation_id'=c.canonical_prepare_invocation_id::text AND x->>'worker_run_id'=prep.run_id::text
     AND x->>'model_artifact_recorded'='true' AND x->>'worker_completed'='true' AND x->>'replay_authorized'='false')
   FOR UPDATE OF c;
  IF NOT FOUND THEN
   -- A returned known rejection cannot authorize a second preparation of
   -- that scope. Continue an entirely different unused approved scope only.
   IF spine->>'canonical_return_head_sha256' IS DISTINCT FROM g->>'continuity_head_sha256'
    OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 ch
     WHERE ch.packet_id=packet.packet_id
      AND reality_internal.final_loop_known_prepare_rejection_returned_v1(ch.child_work_id,packet.packet_id,spine))
   THEN RETURN NULL;END IF;
   candidate:=reality_internal.read_final_loop_approved_recovery_candidate_v1(a.shift_id,packet.plan_id);
   IF candidate IS NULL OR candidate->>'approval_receipt_sha256' IS DISTINCT FROM chain->>'approval_receipt_sha256'
    OR candidate->>'continuity_head_sha256' IS DISTINCT FROM g->>'continuity_head_sha256'
    OR candidate->>'continuity_revision' IS DISTINCT FROM g->>'revision'
   THEN RETURN NULL;END IF;
  ELSE
   IF (SELECT count(*) FROM reality_internal.final_loop_child_review_work_v1 c
   WHERE c.packet_id=packet.packet_id AND c.phase IN ('ADMITTED','PREPARED'))<>1
   OR spine->>'canonical_return_head_sha256' IS DISTINCT FROM g->>'continuity_head_sha256'
   THEN RETURN NULL;END IF;
  END IF;
  previous_digest:=spine->>'observation_sha256';
 ELSE RETURN NULL;END IF;
 IF coalesce(previous_digest,'')!~'^sha256:[a-f0-9]{64}$' OR previous_digest=qualifier THEN RETURN NULL;END IF;
 SELECT * INTO qsub FROM reality_internal.final_loop_resume_conditions_v1 sub
 WHERE sub.shift_id=a.shift_id AND sub.owner_id=a.owner_id AND sub.original_work_id=chain->>'original_work_id'
  AND sub.source_ref=chain->>'source_ref' AND sub.condition_kind='QUALIFIER_PROOF_CHANGED' AND sub.state='SUSPENDED'
  AND sub.continuity_head_sha256=g->>'continuity_head_sha256' AND sub.continuity_revision=(g->>'revision')::bigint
  AND sub.subscribed_receipt_sha256=qualifier
 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_conditions_v1 SET subscribed_receipt_sha256=previous_digest,updated_at=pg_catalog.clock_timestamp()
 WHERE shift_id=qsub.shift_id AND original_work_id=qsub.original_work_id AND condition_kind=qsub.condition_kind
  AND subscribed_receipt_sha256=qualifier;
 IF NOT FOUND THEN RAISE EXCEPTION 'BOUNDED_CONTINUATION_SUBSCRIPTION_RACE';END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  qsub.shift_id::text||'|'||qsub.original_work_id||'|'||qsub.continuity_head_sha256||'|'||
  qsub.continuity_revision::text||'|'||previous_digest||'|'||qualifier,'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
  source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
  signal_next_action,release_continuation_claim_id)
 VALUES(qsub.shift_id,qsub.owner_id,qsub.original_work_id,qsub.source_ref,'QUALIFIER_PROOF_CHANGED',
  qualifier,previous_digest,causal,qsub.continuity_head_sha256,qsub.continuity_revision,
  'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',a.claim_id)
 ON CONFLICT DO NOTHING RETURNING event_id INTO fresh;
 IF fresh IS NULL THEN RAISE EXCEPTION 'BOUNDED_CONTINUATION_EVENT_NOT_STAGED';END IF;
 RETURN fresh;
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_read_owner_final_loop_child_approvals_v1(p_owner_id uuid, p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v_plans jsonb;
BEGIN
 IF current_user<>'service_role' OR p_owner_id IS NULL
  OR p_shift_id IS NULL THEN
  RAISE EXCEPTION 'FINAL_LOOP_CHILD_OWNER_READBACK_SERVICE_ONLY'; END IF;
 SELECT coalesce(pg_catalog.jsonb_agg(
  pg_catalog.jsonb_build_object(
   'packet_id',a.packet_id,'source_ref',a.source_ref,
   'source_manifest_sha256',a.source_manifest_sha256,
   'parent_original_work_id',a.parent_original_work_id,
   'approval_fingerprint',a.proposal_fingerprint,
   'acceptance_contract_sha256',a.acceptance_contract_sha256,
   'effect_type',a.authority_effect,
   'file_count',p.file_count,
   'proposed_scope_count',p.proposed_scope_count,
   'state',a.state,
   'approved',a.state<>'AWAITING_EXACT_OWNER_APPROVAL',
   'recovery_qualification',q.readback->'recovery_qualification',
   'corrective_recovery_qualification',CASE WHEN a.corrective_recovery_approval IS NULL THEN q.readback->'corrective_recovery_qualification' ELSE NULL END,
   'corrective_recovery_approval',CASE WHEN a.corrective_recovery_approval IS NOT NULL THEN pg_catalog.jsonb_build_object(
    'approved',a.corrective_recovery_approval->'approved',
    'proposal_sha256',a.corrective_recovery_approval->'qualification'->>'qualification_sha256',
    'approval_receipt_sha256',a.corrective_recovery_approval->>'approval_receipt_sha256',
    'additional_prepare_calls',a.corrective_recovery_approval->'additional_prepare_calls',
    'additional_verify_calls',a.corrective_recovery_approval->'additional_verify_calls',
    'historical_invocation_replay_authorized',false) ELSE NULL END,
   'recovery_approval',CASE WHEN a.same_obligation_recovery_approval IS NOT NULL THEN
    pg_catalog.jsonb_build_object('approved',a.same_obligation_recovery_approval->'approved',
     'proposal_sha256',a.same_obligation_recovery_approval->>'proposal_sha256',
     'approval_receipt_sha256',a.same_obligation_recovery_approval->>'approval_receipt_sha256',
     'historical_invocation_replay_authorized',false) ELSE NULL END,
   'original_job_completed',false
  ) ORDER BY a.created_at),'[]'::jsonb) INTO v_plans
 FROM reality_internal.final_loop_child_approval_packets_v1 a
 JOIN reality_internal.final_loop_pr_source_plans_v1 p
  ON p.plan_id=a.plan_id AND p.shift_id=a.shift_id
  AND p.owner_id=a.owner_id
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.shift_id=a.shift_id AND s.owner_id=a.owner_id
 LEFT JOIN LATERAL (SELECT CASE WHEN a.state='EFFECT_RESERVED_RECONCILE_ONLY'
    AND EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
       JOIN reality_internal.signed_worker_actual_runs_v1 r
        ON r.run_id=CASE WHEN c.canonical_verify_invocation_id IS NOT NULL THEN c.canonical_verify_invocation_run_id ELSE c.claimant_worker_run_id END
       WHERE c.plan_id=a.plan_id AND c.packet_id=a.packet_id AND c.owner_id=a.owner_id AND c.shift_id=a.shift_id
       AND c.phase<>'INDEPENDENTLY_VERIFIED' AND (c.canonical_prepare_invocation_id IS NOT NULL OR c.canonical_verify_invocation_id IS NOT NULL)
       AND r.status IN ('COMPLETED','FAILED') AND r.finished_at IS NOT NULL)
    THEN public.reality_read_final_loop_child_recovery_v1(a.shift_id,a.plan_id) ELSE NULL END AS readback OFFSET 0) q ON true
 WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id
  AND s.closed_at IS NULL;
 RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_OWNER_EXACT_CHILD_APPROVALS_READ_ONLY',
  'owner_id',p_owner_id,'shift_id',p_shift_id,
  'packets',v_plans,'read_only',true,
  'execution_authorized',false,'original_job_completed',false);
END $function$
;
-- Use the existing event handler, not a parallel dispatch mechanism.
DROP TRIGGER IF EXISTS final_loop_corrective_owner_approval_wake_v1 ON reality_internal.final_loop_child_approval_packets_v1;
CREATE TRIGGER final_loop_corrective_owner_approval_wake_v1 AFTER UPDATE OF corrective_recovery_approval
 ON reality_internal.final_loop_child_approval_packets_v1 FOR EACH ROW
 WHEN (OLD.corrective_recovery_approval IS NULL AND NEW.corrective_recovery_approval IS NOT NULL)
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
