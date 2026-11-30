-- Candidate only: restore existing preflight/digest/packet preparation for an active bounded business shift.
-- Install after source admission claim/broker, with current function definitions independently compared.
-- No owner approval, execution, provider effect or settlement is granted by this package.
BEGIN;
CREATE OR REPLACE FUNCTION
 reality_internal.final_loop_pr_review_acceptance_digest_v1(p_plan_id uuid)
RETURNS text LANGUAGE sql STABLE SECURITY INVOKER
SET search_path TO '' AS $goal$
 SELECT 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(pg_catalog.jsonb_build_object(
   'version','reality-final-loop-pr-review-acceptance-contract-v1',
   'owner_id',p.owner_id,
   'shift_id',p.shift_id,
   'original_work_id',p.parent_original_work_id,
   'source_ref',p.source_ref,
   'source_proof_sha256',p.source_proof_sha256,
   'source_manifest_sha256',p.source_manifest_sha256,
   'expected_outcome','INDEPENDENTLY_DELIVERED_AND_VERIFIED_PR_REVIEW',
   'required_child_proof','INDEPENDENT_ALL_SCOPES_AND_INTEGRATION',
   'required_parent_proof','EXACT_DELIVERY_AND_UNIVERSE_RECONCILIATION',
   'execution_scope','READ_ONLY_REVIEW_UNTIL_SEPARATE_PUBLICATION_APPROVAL',
   'prohibited_effects',pg_catalog.jsonb_build_array(
    'PRODUCTION_INSTALL','UNAUTHORIZED_GITHUB_WRITE')
   )::text,'UTF8')),'hex')
 FROM reality_internal.final_loop_pr_source_plans_v1 p
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.shift_id=p.shift_id AND s.owner_id=p.owner_id
  AND s.plan_fingerprint=p.plan_fingerprint
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
  AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.riley_pr_review_originals_v1 r
  ON r.original_work_id=p.parent_original_work_id
  AND r.shift_id=p.shift_id AND r.owner_id=p.owner_id
  AND r.source_ref=p.source_ref AND r.source_proof_sha256=p.source_proof_sha256
 JOIN reality_internal.governed_employee_shift_steps_v1 step
  ON step.shift_id=p.shift_id AND step.source_ref=p.source_ref
  AND step.proof_sha256=p.source_proof_sha256 AND step.state='SOURCE_CHECKED'
 WHERE p.plan_id=p_plan_id AND p.parent_original_work_id IS NOT NULL
  AND p.state='PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.planned_start_at<=pg_catalog.clock_timestamp()
  AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND (s.planned_end_at='infinity'::timestamptz OR w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS')
  AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND w.state='ACTIVE' AND w.mode IN (
   'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',
   'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item
   WHERE item->>'source_ref'=p.source_ref)
  AND r.phase='BLOCKED'
  AND r.model_response_id IS NULL AND r.review_body IS NULL
  AND r.provider_comment_id IS NULL AND r.settlement_receipt_id IS NULL
 LIMIT 1
$goal$;
CREATE OR REPLACE FUNCTION public.reality_prepare_final_loop_child_approval_v1(
 p_plan_id uuid,p_acceptance_contract_sha256 text,p_worker_run_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE v_plan record;v_id uuid;v_fingerprint text;v_packet record;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'FINAL_LOOP_CHILD_APPROVAL_SERVICE_ONLY'; END IF;
 IF p_plan_id IS NULL OR p_worker_run_id IS NULL OR
  coalesce(p_acceptance_contract_sha256,'') !~
   '^sha256:[a-f0-9]{64}$' THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_CHILD_APPROVAL_INVALID_INPUT',
   'owner_approval_granted',false,'execution_authorized',false);END IF;
 SELECT p.* INTO v_plan
 FROM reality_internal.final_loop_pr_source_plans_v1 p
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.shift_id=p.shift_id AND s.owner_id=p.owner_id
  AND s.plan_fingerprint=p.plan_fingerprint
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
  AND w.plan_fingerprint=s.plan_fingerprint
 WHERE p.plan_id=p_plan_id AND p.parent_original_work_id IS NOT NULL
  AND p.state='PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
  AND s.planned_start_at<=pg_catalog.clock_timestamp()
  AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND (s.planned_end_at='infinity'::timestamptz OR w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS')
  AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND w.state='ACTIVE' AND w.mode IN ('UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',
   'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')
  AND EXISTS(SELECT 1 FROM
    reality_internal.riley_pr_review_originals_v1 parent
   WHERE parent.shift_id=p.shift_id AND parent.owner_id=p.owner_id
    AND parent.original_work_id=p.parent_original_work_id
    AND parent.source_ref=p.source_ref AND parent.phase='BLOCKED'
    AND parent.model_response_id IS NULL AND parent.review_body IS NULL
    AND parent.provider_comment_id IS NULL
    AND parent.settlement_receipt_id IS NULL)
  AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
   WHERE r.run_id=p_worker_run_id AND r.status='STARTED'
    AND r.finished_at IS NULL
    AND r.started_at>=pg_catalog.clock_timestamp()-interval '10 minutes')
  -- Bounded business shifts may prepare a packet in the exact consumed
  -- admission event only. This does not authorize model or provider effects.
  AND (s.planned_end_at='infinity'::timestamptz OR EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 sw
    ON sw.release_claim_id=a.claim_id AND sw.worker_run_id=p_worker_run_id
    AND sw.owner_id=p.owner_id AND sw.shift_id=p.shift_id
    AND sw.worker_lease_id=a.source_admission_worker_lease_id
    AND sw.running_release_sha=a.release_sha
   JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=sw.worker_lease_id
   WHERE a.owner_id=p.owner_id AND a.shift_id=p.shift_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'
    AND a.source_admission_event_id=p.plan_id AND a.source_admission_worker_run_id=p_worker_run_id
    AND a.source_admission_nonce IS NOT NULL AND a.source_admission_network_request_id>0
    AND a.runtime_scope->>'source_ref'=p.source_ref AND a.runtime_scope->>'plan_fingerprint'=p.plan_fingerprint
    AND a.runtime_scope->>'source_manifest_sha256'=p.source_manifest_sha256
    AND a.runtime_scope->>'source_proof_sha256'=p.source_proof_sha256
    AND a.runtime_scope->>'source_head_sha'=p.source_head_sha
    AND a.runtime_scope->>'source_plan_digest_sha256'=p.database_plan_digest_sha256
    AND 'PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET'=ANY(sw.registered_capabilities)
    AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()))
  -- Derived from the actual signed original, never a model-provided
  -- customer goal. OWNER ACCEPTANCE IS STILL PENDING at this point.
  AND p_acceptance_contract_sha256=
   reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id);
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_INDEPENDENT_PARENT_ACCEPTANCE_OR_SOURCE_NOT_VERIFIED',
   'owner_approval_granted',false,'execution_authorized',false,
   'new_original_created',false,'original_job_completed',false);END IF;
 v_fingerprint:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(pg_catalog.jsonb_build_object(
   'plan_id',v_plan.plan_id,'shift_id',v_plan.shift_id,
   'owner_id',v_plan.owner_id,
   'parent_original_work_id',v_plan.parent_original_work_id,
   'source_manifest_sha256',v_plan.source_manifest_sha256,
   'acceptance_contract_sha256',p_acceptance_contract_sha256,
   'effect','READ_ONLY_INTERNAL_PR_REVIEW')::text,'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_child_approval_packets_v1
 (plan_id,shift_id,owner_id,parent_original_work_id,source_ref,
  source_manifest_sha256,acceptance_contract_sha256,proposal_fingerprint)
 VALUES(v_plan.plan_id,v_plan.shift_id,v_plan.owner_id,
  v_plan.parent_original_work_id,v_plan.source_ref,
  v_plan.source_manifest_sha256,p_acceptance_contract_sha256,v_fingerprint)
 ON CONFLICT(plan_id,acceptance_contract_sha256) DO NOTHING
 RETURNING packet_id INTO v_id;
 SELECT * INTO v_packet
 FROM reality_internal.final_loop_child_approval_packets_v1
 WHERE plan_id=p_plan_id AND
  acceptance_contract_sha256=p_acceptance_contract_sha256;
 IF NOT FOUND OR v_packet.proposal_fingerprint<>v_fingerprint THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_CHILD_APPROVAL_PACKET_CONFLICT_NO_REPLAY',
   'owner_approval_granted',false,'execution_authorized',false);END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status',CASE WHEN v_packet.state='AWAITING_EXACT_OWNER_APPROVAL'
   THEN 'FINAL_LOOP_CHILD_EXACT_OWNER_APPROVAL_REQUIRED'
   ELSE 'FINAL_LOOP_CHILD_PACKET_ALREADY_AUTHORIZED_OR_RESERVED' END,
  'packet_id',v_packet.packet_id,'owner_id',v_packet.owner_id,
  'shift_id',v_packet.shift_id,
  'parent_original_work_id',v_packet.parent_original_work_id,
  'source_ref',v_packet.source_ref,
  'source_manifest_sha256',v_packet.source_manifest_sha256,
  'acceptance_contract_sha256',v_packet.acceptance_contract_sha256,
  'proposal_fingerprint',v_packet.proposal_fingerprint,
  'effect_type',v_packet.authority_effect,
  'owner_approval_granted',v_packet.state<>'AWAITING_EXACT_OWNER_APPROVAL',
  'execution_authorized',false,'original_job_completed',false);
END $fn$;
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_child_approval_preflight_v1(
 p_shift_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE v_shift record;v_plans jsonb;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN
  RAISE EXCEPTION 'FINAL_LOOP_CHILD_PREFLIGHT_SERVICE_ONLY';END IF;
 SELECT s.shift_id,s.owner_id,s.plan_fingerprint INTO v_shift FROM
 reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
  AND w.plan_fingerprint=s.plan_fingerprint
 WHERE s.shift_id=p_shift_id AND s.closed_at IS NULL
  AND s.planned_start_at<=pg_catalog.clock_timestamp()
  AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND (s.planned_end_at='infinity'::timestamptz OR w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS')
  AND s.authorized_at IS NOT NULL AND w.state='ACTIVE';
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_CHILD_PREFLIGHT_NO_CURRENT_SIGNED_SHIFT',
  'owner_acceptance_verified',false,'execution_authorized',false); END IF;
 SELECT coalesce(pg_catalog.jsonb_agg(
  pg_catalog.jsonb_build_object(
   'plan_id',p.plan_id,'source_ref',p.source_ref,
   'parent_original_work_id',p.parent_original_work_id,
   'source_manifest_sha256',p.source_manifest_sha256,
   'acceptance_contract_sha256',
    u.acceptance_hash,
   'verified_signed_source_goal_contract_prepared',
    u.acceptance_hash IS NOT NULL,
   'owner_goal_acceptance_pending',u.acceptance_hash IS NOT NULL AND NOT proof.accepted,
   'independent_goal_acceptance_verified',proof.accepted,
   'owner_approval_claim_window_current',proof.current_window,
   'owner_approval_expired',proof.accepted AND NOT proof.current_window,
   'pending_exact_owner_approval',u.acceptance_hash IS NOT NULL AND NOT EXISTS(
    SELECT 1 FROM reality_internal.final_loop_child_approval_packets_v1 a
    WHERE a.plan_id=p.plan_id AND
     a.acceptance_contract_sha256=u.acceptance_hash),
   'existing_exact_owner_packet_pending',u.acceptance_hash IS NOT NULL AND NOT proof.accepted AND EXISTS(
    SELECT 1 FROM reality_internal.final_loop_child_approval_packets_v1 a
    WHERE a.plan_id=p.plan_id AND a.shift_id=p.shift_id AND a.owner_id=p.owner_id
     AND a.parent_original_work_id=p.parent_original_work_id AND a.source_ref=p.source_ref
     AND a.source_manifest_sha256=p.source_manifest_sha256 AND a.acceptance_contract_sha256=u.acceptance_hash
     AND a.state='AWAITING_EXACT_OWNER_APPROVAL' AND a.approved_at IS NULL AND a.owner_approval_receipt_sha256 IS NULL),
   'existing_exact_owner_packet_id',(SELECT a.packet_id FROM reality_internal.final_loop_child_approval_packets_v1 a
    WHERE a.plan_id=p.plan_id AND a.shift_id=p.shift_id AND a.owner_id=p.owner_id
     AND a.parent_original_work_id=p.parent_original_work_id AND a.source_ref=p.source_ref
     AND a.source_manifest_sha256=p.source_manifest_sha256 AND a.acceptance_contract_sha256=u.acceptance_hash
     AND a.state='AWAITING_EXACT_OWNER_APPROVAL' AND a.approved_at IS NULL AND a.owner_approval_receipt_sha256 IS NULL),
   'canonical_review_handoff',CASE WHEN proof.accepted AND proof.current_window
    THEN pg_catalog.jsonb_build_object(
     'schema','reality-canonical-approved-review-scope-v1',
     'packet_id',proof.packet_id,'approval_request_id',proof.approval_request_id,
     'owner_approval_receipt_sha256',proof.approval_receipt,
     'acceptance_event_id',proof.event_id,'acceptance_event_content_hash',proof.event_hash,
     'owner_id',p.owner_id,'shift_id',p.shift_id,'plan_id',p.plan_id,
     'plan_fingerprint',p.plan_fingerprint,'parent_original_work_id',p.parent_original_work_id,
     'source_ref',p.source_ref,'source_head_sha',p.source_head_sha,
     'source_proof_sha256',p.source_proof_sha256,
     'source_manifest_sha256',p.source_manifest_sha256,
     'acceptance_contract_sha256',u.acceptance_hash,
     'scope_count',p.proposed_scope_count,
     'scope_fingerprints',(SELECT pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('index',(item.value->>'index')::integer,
       'scope_sha256',item.value->>'proposed_scope_sha256')
      ORDER BY (item.value->>'index')::integer)
      FROM pg_catalog.jsonb_array_elements(p.source_plan->'bounded_scopes') item(value)),
     'effect_type','READ_ONLY_INTERNAL_PR_REVIEW',
     'canonical_claim_required',true,'execution_authorized',false,
     'original_job_completed',false,'production_changed',false)
    ELSE NULL END,
   'child_review_automatically_authorized',false
  ) ORDER BY p.staged_at),'[]'::jsonb) INTO v_plans
 FROM reality_internal.final_loop_pr_source_plans_v1 p
 CROSS JOIN LATERAL (
  SELECT reality_internal.final_loop_pr_review_acceptance_digest_v1(p.plan_id)
   AS acceptance_hash
 ) u
 CROSS JOIN LATERAL (
  SELECT count(e.event_id)=1 AS accepted,
   min(a.packet_id::text) AS packet_id,
   min(a.owner_approval_request_id::text) AS approval_request_id,
   min(a.owner_approval_receipt_sha256) AS approval_receipt,
   min(e.event_id::text) AS event_id,min(e.content_hash) AS event_hash,
   -- Compatibility field: current means exact accepted scope on an active
   -- signed shift, not time elapsed since the owner accepted the goal.
   count(e.event_id)=1 AND coalesce(bool_and(a.approved_at IS NOT NULL
    AND a.approved_at<=pg_catalog.clock_timestamp()
    AND a.owner_approval_request_id IS NOT NULL),false) AS current_window
  FROM reality_internal.final_loop_child_approval_packets_v1 a
  JOIN public.universe_events e ON e.continuity_root_id=p.shift_id AND e.worldline_id=p.plan_id AND e.entity_id=p.plan_id
  WHERE a.plan_id=p.plan_id AND a.shift_id=p.shift_id AND a.owner_id=p.owner_id
   AND a.source_manifest_sha256=p.source_manifest_sha256 AND a.parent_original_work_id=p.parent_original_work_id AND a.source_ref=p.source_ref
   AND a.acceptance_contract_sha256=u.acceptance_hash
   AND a.state IN ('APPROVED_ONCE','EFFECT_RESERVED_RECONCILE_ONLY')
   AND a.authority_effect='READ_ONLY_INTERNAL_PR_REVIEW'
   AND e.entity_type='reality_final_loop_owner_accepted_goal_v1'
   AND e.epistemic_status='VERIFIED' AND e.event_kind='WORK'
   AND e.payload->>'owner_approval_receipt_sha256'=a.owner_approval_receipt_sha256
   AND e.payload->>'owner_approval_request_id'=a.owner_approval_request_id::text
   AND e.payload->>'acceptance_contract_sha256'=a.acceptance_contract_sha256
   AND e.payload->>'goal_accepted'='true'
   AND e.payload->>'original_job_completed'='false'
   AND e.payload->>'production_changed'='false'
   AND e.payload->>'source_head_sha'=p.source_head_sha
   AND e.payload->>'source_manifest_sha256'=p.source_manifest_sha256
   AND e.payload->>'owner_id'=p.owner_id::text
   AND e.payload->>'shift_id'=p.shift_id::text
   AND e.payload->>'original_work_id'=p.parent_original_work_id
   AND e.payload->>'source_ref'=p.source_ref
   AND e.content_hash=pg_catalog.encode(extensions.digest(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(e.payload),'UTF8'),'sha256'),'hex')
 ) proof
 WHERE p.shift_id=p_shift_id AND p.owner_id=v_shift.owner_id
  AND p.parent_original_work_id IS NOT NULL AND u.acceptance_hash IS NOT NULL;
 RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_CHILD_GOAL_ACCEPTANCE_PREFLIGHT_READ_ONLY',
  'owner_id',v_shift.owner_id,'shift_id',v_shift.shift_id,
  'plan_fingerprint',v_shift.plan_fingerprint,
  'plans',v_plans,'read_only',true,
  'execution_authorized',false,'original_job_completed',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.final_loop_pr_review_acceptance_digest_v1(uuid),reality_internal.read_final_loop_child_approval_preflight_v1(uuid),public.reality_prepare_final_loop_child_approval_v1(uuid,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.final_loop_pr_review_acceptance_digest_v1(uuid),reality_internal.read_final_loop_child_approval_preflight_v1(uuid),public.reality_prepare_final_loop_child_approval_v1(uuid,text,uuid) TO service_role;
COMMIT;
