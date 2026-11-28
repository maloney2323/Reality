
-- Restore the existing parent lifecycle to the canonical event worker.
-- No new executor, workline, approval ledger, or scheduled worker.
ALTER TABLE reality_internal.final_loop_resume_events_v1
 ADD COLUMN IF NOT EXISTS parent_continuation_stage text
 CHECK(parent_continuation_stage IN ('INTEGRATE_PREPARE','PUBLISH','VERIFY','RETURN'));
DROP INDEX IF EXISTS reality_internal.final_loop_release_continuation_once_v1;
CREATE UNIQUE INDEX final_loop_release_continuation_once_v1
 ON reality_internal.final_loop_resume_events_v1(release_continuation_claim_id,continuity_revision)
 WHERE release_continuation_claim_id IS NOT NULL AND ledger_return_condition_sha256 IS NULL
 AND parent_continuation_stage IS NULL
 AND signal_kind NOT IN ('VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE')
 AND NOT(signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND state='SHADOW_STALE');
CREATE UNIQUE INDEX IF NOT EXISTS final_loop_parent_continuation_once_v1
 ON reality_internal.final_loop_resume_events_v1(shift_id,original_work_id,parent_continuation_stage,previous_receipt_sha256)
 WHERE parent_continuation_stage IS NOT NULL;

-- Read only the exact current release, original, and independently returned
-- child receipts. Old release anchors cannot enable this restored connection.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_parent_continuation_v1(p_release_claim_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE a record; packet record; plan record; d record; g jsonb; ob jsonb; r jsonb; children_digest text; batch_digest text; verified_count int; stage text; prior text;
BEGIN
 IF current_user<>'service_role' THEN RETURN NULL;END IF;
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

CREATE OR REPLACE FUNCTION reality_internal.stage_final_loop_parent_continuation_v1(p_release_claim_id uuid)
RETURNS uuid LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE s jsonb; sub record; fresh uuid; causal text;
BEGIN
 s:=reality_internal.read_final_loop_parent_continuation_v1(p_release_claim_id);
 IF s IS NULL THEN RETURN NULL;END IF;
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
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.stage_final_loop_parent_continuation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.stage_final_loop_parent_continuation_v1(uuid) TO service_role;

-- An actual claimed event, not caller-supplied mode, selects the existing
-- parent handler. The event and release witness must be independently read.
CREATE OR REPLACE FUNCTION public.reality_read_final_loop_claimed_parent_continuation_v1(p_shift_id uuid,p_event_id uuid,p_worker_run_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE e record; s jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FINAL_LOOP_PARENT_CONTINUATION_SERVICE_ONLY';END IF;
 SELECT * INTO e FROM reality_internal.final_loop_resume_events_v1 WHERE shift_id=p_shift_id AND event_id=p_event_id;
 IF NOT FOUND OR e.parent_continuation_stage IS NULL THEN RETURN pg_catalog.jsonb_build_object('status','NOT_PARENT_CONTINUATION');END IF;
 IF e.state<>'SHADOW_PENDING' OR e.governed_wake_worker_run_id IS DISTINCT FROM p_worker_run_id
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
 WHERE w.worker_run_id=p_worker_run_id AND w.release_claim_id=e.release_continuation_claim_id AND w.shift_id=e.shift_id AND w.owner_id=e.owner_id
 AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND r.status='STARTED' AND r.finished_at IS NULL)
 THEN RETURN pg_catalog.jsonb_build_object('status','PARENT_CONTINUATION_UNVERIFIED');END IF;
 s:=reality_internal.read_final_loop_parent_continuation_v1(e.release_continuation_claim_id);
 IF s IS NULL OR s->>'stage' IS DISTINCT FROM e.parent_continuation_stage
 OR s->>'original_work_id' IS DISTINCT FROM e.original_work_id OR s->>'source_ref' IS DISTINCT FROM e.source_ref
 OR s->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256 OR s->>'continuity_revision' IS DISTINCT FROM e.continuity_revision::text
 OR s->>'prior_receipt_sha256' IS DISTINCT FROM e.previous_receipt_sha256 OR s->>'qualifier_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
 THEN RETURN pg_catalog.jsonb_build_object('status','PARENT_CONTINUATION_UNVERIFIED');END IF;
 RETURN s||pg_catalog.jsonb_build_object('status','EXACT_PARENT_CONTINUATION_VERIFIED','event_id',e.event_id,'worker_run_id',p_worker_run_id);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_final_loop_claimed_parent_continuation_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_final_loop_claimed_parent_continuation_v1(uuid,uuid,uuid) TO service_role;

-- Observe a parent event only from durable state, after its signed run
-- completed. The existing lease-release notifier delivers the next event.
CREATE OR REPLACE FUNCTION reality_internal.finish_final_loop_parent_continuation_v1(p_worker_run_id uuid)
RETURNS boolean LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE e record; d record; progressed boolean:=false; next_scope jsonb;
BEGIN
 IF current_user<>'service_role' THEN RETURN false;END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=ev.governed_wake_worker_run_id
 WHERE r.run_id=p_worker_run_id AND r.status='COMPLETED' AND r.finished_at IS NOT NULL
 AND ev.parent_continuation_stage IS NOT NULL AND ev.state='SHADOW_PENDING' FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN false;END IF;
 SELECT * INTO d FROM reality_internal.final_loop_parent_deliveries_v1 x WHERE x.shift_id=e.shift_id AND x.owner_id=e.owner_id AND x.parent_original_work_id=e.original_work_id AND x.source_ref=e.source_ref;
 IF e.parent_continuation_stage='INTEGRATE_PREPARE' THEN
  progressed:=EXISTS(SELECT 1 FROM reality_internal.final_loop_parent_integration_batches_v1 i
   WHERE i.shift_id=e.shift_id AND i.parent_original_work_id=e.original_work_id AND i.owner_id=e.owner_id
   AND i.verifier_worker_run_id=p_worker_run_id AND i.phase='VERIFIED' AND i.cross_scope_receipt_sha256~'^sha256:[a-f0-9]{64}$')
   OR coalesce(d.status='AWAITING_EXACT_PUBLICATION_APPROVAL' AND d.prepared_at>=e.created_at,false);
 ELSIF e.parent_continuation_stage='PUBLISH' THEN
  progressed:=coalesce(d.status='POST_RESERVED_RECONCILE_ONLY' AND d.publisher_worker_run_id=p_worker_run_id AND d.publication_claim_id IS NOT NULL,false);
 ELSIF e.parent_continuation_stage='VERIFY' THEN
  progressed:=coalesce(d.status='SETTLED' AND d.independent_verifier_worker_run_id=p_worker_run_id AND d.original_settlement_receipt_id IS NOT NULL,false);
 ELSIF e.parent_continuation_stage='RETURN' THEN
  progressed:=EXISTS(SELECT 1 FROM public.universe_events u WHERE u.continuity_root_id::text=(SELECT a.runtime_scope->>'continuity_root_id' FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.claim_id=e.release_continuation_claim_id)
    AND u.entity_type='reality_final_loop_verified_cross_worldline_return_v1' AND u.epistemic_status='VERIFIED'
    AND u.payload->>'delivery_id'=d.delivery_id::text AND u.payload->>'original_work_id'=e.original_work_id
    AND u.payload->>'independent_parent_settlement_receipt_id'=d.original_settlement_receipt_id::text AND u.payload->>'original_job_completed'='true');
 END IF;
 IF NOT progressed THEN RETURN false;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=e.event_id AND state='SHADOW_PENDING';
 IF e.parent_continuation_stage<>'RETURN' THEN
  PERFORM reality_internal.stage_final_loop_parent_continuation_v1(e.release_continuation_claim_id);
 END IF;
 RETURN true;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.finish_final_loop_parent_continuation_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.finish_final_loop_parent_continuation_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_final_loop_release_continuation_v1(p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE successor jsonb; a record; old_event record; fresh_id uuid; suspension jsonb; qsub record; causal text;
 lease_row record; interrupted record; interruption jsonb; reconciled_at timestamptz;
 prepared record; returned record; guard jsonb; observation_hash text;
BEGIN
 -- Exact owner-approved bounded continuation takes precedence only when
 -- the same current ledger head and immutable release qualify it.
 fresh_id:=reality_internal.stage_final_loop_bounded_recovery_continuation_v1(p_request_id);
 IF fresh_id IS NOT NULL THEN RETURN fresh_id;END IF;
 fresh_id:=reality_internal.stage_final_loop_parent_continuation_v1((SELECT claim_id FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id));
 IF fresh_id IS NOT NULL THEN RETURN fresh_id;END IF;
 -- Prefer the next existing verified investigation over any old review attempt.
 fresh_id:=reality_internal.stage_final_loop_terminal_technical_evidence_v1(p_request_id);
 IF fresh_id IS NOT NULL THEN RETURN fresh_id;END IF;
 fresh_id:=reality_internal.stage_final_loop_independent_investigation_review_v1(p_request_id);
 IF fresh_id IS NOT NULL THEN RETURN fresh_id;END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
 AND r.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND r.approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
 AND r.provider_alias_observed_at>=r.claimed_at
 AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
 AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
 AND r.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND r.runtime_scope->>'independent_gateway_ci_verified'='true'
 AND r.runtime_scope->>'independent_qualification_branch_verified'='true'
 AND r.runtime_scope->>'independent_transport_proof_sha256' ~ '^sha256:[a-f0-9]{64}$'
 AND r.runtime_scope->>'child_execution_enabled'='false'
 AND r.runtime_scope->>'parent_delivery_enabled'='false'
 AND r.runtime_scope->>'production_changed'='false'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.owner_id=r.owner_id AND newer.shift_id=r.shift_id
   AND newer.capability_key=r.capability_key AND newer.state='CLAIMED_ONCE'
   AND newer.provider_alias_observed_at>r.provider_alias_observed_at)
 AND (NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.release_continuation_claim_id=r.claim_id)
  OR reality_internal.read_final_loop_release_successor_scope_v1(r.claim_id) IS NOT NULL)
 AND EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
  JOIN reality_internal.governed_employee_completion_warrants_v1 w
   ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
  WHERE s.owner_id=r.owner_id AND s.shift_id=r.shift_id AND s.plan_fingerprint=r.runtime_scope->>'plan_fingerprint'
   AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
   AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=r.runtime_scope->>'source_ref'))
 AND EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
  JOIN reality_internal.final_loop_child_approval_packets_v1 p ON p.packet_id=c.packet_id
  WHERE c.owner_id=r.owner_id AND c.shift_id=r.shift_id AND c.parent_original_work_id=r.runtime_scope->>'original_work_id'
   AND p.source_ref=r.runtime_scope->>'source_ref' AND p.state='EFFECT_RESERVED_RECONCILE_ONLY'
   AND ((c.phase='ADMITTED' AND c.canonical_prepare_invocation_id IS NULL AND c.model_response_id IS NULL)
     OR (c.phase='PREPARED' AND c.canonical_verify_invocation_id IS NULL AND c.independent_review_receipt_sha256 IS NULL)));
 IF NOT FOUND THEN RETURN NULL; END IF;
 successor:=reality_internal.read_final_loop_release_successor_scope_v1(a.claim_id);
 IF successor IS NOT NULL THEN a.runtime_scope:=a.runtime_scope||pg_catalog.jsonb_build_object('continuity_head_sha256',successor->>'continuity_head_sha256','continuity_revision',(successor->>'continuity_revision')::bigint); END IF;
 -- A prepared artifact takes precedence over another investigation of
 -- unresolved sibling invocations. The existing successor proof binds the
 -- returned observation to this consumed release and immutable original.
 -- Never allocate another preparation through this verifier continuation.
 IF successor IS NOT NULL AND EXISTS(SELECT 1
  FROM reality_internal.final_loop_child_review_work_v1 c
  JOIN reality_internal.final_loop_child_approval_packets_v1 packet ON packet.packet_id=c.packet_id
  WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id
   AND c.parent_original_work_id=a.runtime_scope->>'original_work_id'
   AND packet.source_ref=a.runtime_scope->>'source_ref'
   AND c.phase='PREPARED') THEN
  guard:=public.reality_read_final_loop_shared_continuity_guard_v1(a.shift_id);
  SELECT u.* INTO returned FROM public.universe_events u
   WHERE u.continuity_root_id::text=a.runtime_scope->>'continuity_root_id'
    AND 'sha256:'||u.lineage_hash=a.runtime_scope->>'continuity_head_sha256'
    AND u.entity_type='reality_final_loop_invocation_observation_v1'
    AND u.epistemic_status='OBSERVED'
    AND u.payload->>'owner_id'=a.owner_id::text AND u.payload->>'shift_id'=a.shift_id::text
    AND u.payload->>'original_work_id'=a.runtime_scope->>'original_work_id'
    AND u.payload->>'source_ref'=a.runtime_scope->>'source_ref'
    AND u.payload->>'provider_outcome_verified'='false'
    AND u.payload->>'original_job_completed'='false'
    AND u.payload->>'execution_authorized'='false' AND u.payload->>'replay_authorized'='false'
    AND u.payload->>'production_changed'='false'
    AND u.payload->'terminal_recovery_history'->>'remaining_attempts'='0'
    AND u.payload->'terminal_recovery_history'->>'replay_permitted'='false';
  IF NOT FOUND THEN RETURN NULL;END IF;
  observation_hash:=returned.payload->>'observation_sha256';
  IF observation_hash IS NULL OR observation_hash!~'^sha256:[a-f0-9]{64}$'
   OR pg_catalog.jsonb_typeof(returned.payload->'invocation_observations') IS DISTINCT FROM 'array'
   OR observation_hash IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
    pg_catalog.convert_to((returned.payload->'invocation_observations')::text,'UTF8')),'hex')
   OR NOT returned.evidence_refs ? observation_hash
   OR guard->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
   OR guard->>'revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
   OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(guard->'obligations') ob
    WHERE ob->>'original_work_id'=a.runtime_scope->>'original_work_id'
     AND ob->>'source_ref'=a.runtime_scope->>'source_ref'
     AND ob->>'qualifier_receipt_sha256'=a.runtime_scope->>'qualifier_receipt_sha256'
     AND ob->'execution_spine_readback'->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
     AND ob->'execution_spine_readback'->>'canonical_return_committed'='true'
     AND ob->'execution_spine_readback'->>'canonical_return_event_id'=returned.event_id::text
     AND ob->'execution_spine_readback'->>'canonical_return_head_sha256'=a.runtime_scope->>'continuity_head_sha256'
     AND ob->'execution_spine_readback'->>'observation_sha256'=observation_hash
     AND ob->'execution_spine_readback'->>'replay_authorized'='false')
  THEN RETURN NULL;END IF;
  -- Exactly one prepared, unverified artifact, matching the observation
  -- and completed signed preparation. Do not schedule new preparation.
  IF (SELECT count(*) FROM reality_internal.final_loop_child_review_work_v1 c
    JOIN reality_internal.final_loop_child_approval_packets_v1 packet ON packet.packet_id=c.packet_id
    WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id
     AND c.parent_original_work_id=a.runtime_scope->>'original_work_id'
     AND packet.source_ref=a.runtime_scope->>'source_ref'
     AND c.phase IN ('ADMITTED','PREPARED'))<>1 THEN RETURN NULL;END IF;
  SELECT c.* INTO prepared FROM reality_internal.final_loop_child_review_work_v1 c
   JOIN reality_internal.final_loop_child_approval_packets_v1 packet ON packet.packet_id=c.packet_id
   JOIN reality_internal.signed_worker_actual_runs_v1 prep_run ON prep_run.run_id=c.claimant_worker_run_id
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 prep_wake
    ON prep_wake.worker_run_id=prep_run.run_id AND prep_wake.release_claim_id=a.claim_id
    AND prep_wake.owner_id=c.owner_id AND prep_wake.shift_id=c.shift_id
    AND prep_wake.running_release_sha=a.release_sha AND prep_wake.running_release_ref=a.release_ref
   WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.parent_original_work_id=a.runtime_scope->>'original_work_id'
    AND packet.source_ref=a.runtime_scope->>'source_ref' AND packet.state='EFFECT_RESERVED_RECONCILE_ONLY'
    AND c.phase='PREPARED' AND c.canonical_prepare_invocation_id IS NOT NULL
    AND c.model_response_id IS NOT NULL AND c.review_sha256~'^sha256:[a-f0-9]{64}$'
    AND c.canonical_verify_invocation_id IS NULL AND c.canonical_verify_invocation_run_id IS NULL
    AND c.independent_review_receipt_sha256 IS NULL
    AND prep_run.status='COMPLETED' AND prep_run.finished_at IS NOT NULL
    AND prep_wake.operating_lane='NORMAL_SIGNED_SHIFT'
    AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(returned.payload->'invocation_observations') x
     WHERE x->>'child_work_id'=c.child_work_id::text AND x->>'scope_sha256'=c.scope_sha256
      AND x->>'invocation_id'=c.canonical_prepare_invocation_id::text
      AND x->>'worker_run_id'=prep_run.run_id::text AND x->>'release_sha'=a.release_sha
      AND x->>'release_receipt_sha256'=prep_wake.release_receipt_sha256
      AND x->>'model_artifact_recorded'='true' AND x->>'worker_completed'='true'
      AND x->>'provider_outcome_verified'='false' AND x->>'replay_authorized'='false')
   FOR UPDATE OF c;
  IF NOT FOUND THEN RETURN NULL;END IF;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
   WHERE q.owner_id=a.owner_id AND q.source_ref=a.runtime_scope->>'source_ref'
    AND q.reconciliation_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
    AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
      pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
    AND q.reconciliation_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND q.reconciliation_snapshot->>'shift_id'=a.shift_id::text
    AND q.reconciliation_snapshot->>'original_candidate_work_id'=a.runtime_scope->>'original_work_id'
    AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
    AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
    AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
    AND q.reconciliation_snapshot->'accepted_review_scope'->>'packet_id'=prepared.packet_id::text
    AND q.reconciliation_snapshot->'accepted_review_scope'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
    AND q.reconciliation_snapshot->'accepted_review_scope'->>'execution_authorized'='false'
    AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(
      q.reconciliation_snapshot->'accepted_review_scope'->'scope_fingerprints') x
      WHERE x->>'scope_sha256'=prepared.scope_sha256)
    AND q.reconciliation_checked_at>=pg_catalog.clock_timestamp()-interval '10 minutes')
  THEN RETURN NULL;END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.shift_id=a.shift_id AND e.original_work_id=prepared.parent_original_work_id
    AND (e.state='SHADOW_PENDING' OR (e.release_continuation_claim_id=a.claim_id
      AND e.continuity_revision::text=a.runtime_scope->>'continuity_revision')))
  THEN RETURN NULL;END IF;
  SELECT * INTO qsub FROM reality_internal.final_loop_resume_conditions_v1 sub
   WHERE sub.owner_id=a.owner_id AND sub.shift_id=a.shift_id
    AND sub.original_work_id=prepared.parent_original_work_id
    AND sub.source_ref=a.runtime_scope->>'source_ref' AND sub.condition_kind='QUALIFIER_PROOF_CHANGED'
    AND sub.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
    AND sub.continuity_revision::text=a.runtime_scope->>'continuity_revision'
    AND sub.state='SUSPENDED' AND sub.subscribed_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
   FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL;END IF;
  UPDATE reality_internal.final_loop_resume_conditions_v1 SET subscribed_receipt_sha256=observation_hash,
   updated_at=pg_catalog.clock_timestamp()
   WHERE shift_id=qsub.shift_id AND original_work_id=qsub.original_work_id AND condition_kind=qsub.condition_kind;
  causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   qsub.shift_id::text||'|'||qsub.original_work_id||'|'||qsub.continuity_head_sha256||'|'||
   qsub.continuity_revision::text||'|'||observation_hash||'|'||(a.runtime_scope->>'qualifier_receipt_sha256'),'UTF8')),'hex');
  INSERT INTO reality_internal.final_loop_resume_events_v1(
   shift_id,owner_id,original_work_id,source_ref,signal_kind,source_receipt_sha256,previous_receipt_sha256,
   event_causality_sha256,continuity_head_sha256,continuity_revision,signal_next_action,release_continuation_claim_id)
  VALUES(qsub.shift_id,qsub.owner_id,qsub.original_work_id,qsub.source_ref,'QUALIFIER_PROOF_CHANGED',
   a.runtime_scope->>'qualifier_receipt_sha256',observation_hash,causal,qsub.continuity_head_sha256,
   qsub.continuity_revision,'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',a.claim_id)
  ON CONFLICT DO NOTHING RETURNING event_id INTO fresh_id;
  IF fresh_id IS NULL THEN RAISE EXCEPTION 'PREPARED_REVIEW_VERIFIER_CONTINUATION_NOT_STAGED';END IF;
  RETURN fresh_id;
 END IF;
 -- Catch up from the independently observed current successor only after
 -- exact release approval and provider readback; never fake a qualifier delta.
 suspension:=reality_internal.read_final_loop_verified_suspension_v1(a.owner_id,a.shift_id,
  a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
  a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
 IF suspension IS NOT NULL AND (suspension->>'prior_release_sha'<>a.release_sha OR successor IS NOT NULL) THEN
  SELECT * INTO qsub FROM reality_internal.final_loop_resume_conditions_v1 sub
   WHERE sub.owner_id=a.owner_id AND sub.shift_id=a.shift_id AND sub.original_work_id=a.runtime_scope->>'original_work_id'
    AND sub.source_ref=a.runtime_scope->>'source_ref' AND sub.condition_kind='QUALIFIER_PROOF_CHANGED'
    AND sub.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
    AND sub.continuity_revision::text=a.runtime_scope->>'continuity_revision'
    AND sub.subscribed_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
    AND sub.state='SUSPENDED' FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL;END IF;
  -- Reuse the same release and suspension only after a terminal HTTP failure,
  -- expired singleton lease, and negative claim/receipt readback. Never replay
  -- a claimed investigation or any original provider invocation.
  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 prior
   WHERE prior.shift_id=a.shift_id AND prior.original_work_id=qsub.original_work_id
    AND (prior.state='SHADOW_PENDING' OR (prior.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION'
     AND prior.source_receipt_sha256=suspension->>'receipt_sha256'))) THEN
   SELECT * INTO lease_row FROM reality_internal.governed_preview_shift_worker_leases_v1
    WHERE worker_key='preview-governed-employee-shift-worker'
     AND released_at IS NULL AND lease_expires_at<pg_catalog.clock_timestamp()
    FOR UPDATE SKIP LOCKED;
   IF NOT FOUND THEN RETURN NULL;END IF;
   SELECT e.*,run.run_id AS interrupted_run,run.worker_stage AS interrupted_stage,
    http.status_code AS http_status,http.created AS http_created,
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(http.content,'UTF8')),'hex') AS http_sha
   INTO interrupted
   FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=e.governed_wake_worker_run_id
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=run.run_id
    AND wake.release_claim_id=a.claim_id AND wake.running_release_sha=a.release_sha
    AND wake.running_release_ref=a.release_ref AND wake.owner_id=e.owner_id AND wake.shift_id=e.shift_id
    AND wake.operating_lane='NORMAL_SIGNED_SHIFT' AND wake.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.owner_id=e.owner_id AND pulse.shift_id=e.shift_id
   JOIN net._http_response http ON http.id=e.governed_wake_request_id
   WHERE successor IS NOT NULL AND e.owner_id=a.owner_id AND e.shift_id=a.shift_id
    AND e.original_work_id=qsub.original_work_id AND e.source_ref=qsub.source_ref
    AND e.release_continuation_claim_id=a.claim_id
    AND e.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION'
    AND e.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
    AND e.source_receipt_sha256=suspension->>'receipt_sha256'
    AND e.previous_receipt_sha256=qsub.subscribed_receipt_sha256
    AND e.continuity_head_sha256=qsub.continuity_head_sha256 AND e.continuity_revision=qsub.continuity_revision
    AND e.state='SHADOW_PENDING' AND e.observed_at IS NULL AND e.governed_wake_nonce IS NOT NULL
    AND e.governed_wake_requested_at<=e.governed_wake_queued_at
    AND run.status='STARTED' AND run.finished_at IS NULL AND run.worker_stage='SHIFT_DB_BOUNDARY'
    AND run.interrupted_evidence_failure_v1 IS NULL
    AND lease_row.claimed_at>=e.governed_wake_queued_at AND run.started_at>=lease_row.claimed_at
    AND run.started_at<lease_row.lease_expires_at
    AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at BETWEEN run.started_at AND lease_row.lease_expires_at
    AND (pulse.last_worker_completed_at IS NULL OR pulse.last_worker_completed_at<run.started_at)
    AND http.status_code=503 AND http.timed_out IS FALSE AND http.content_type ILIKE 'application/json%'
    AND http.created BETWEEN e.governed_wake_queued_at AND lease_row.lease_expires_at
    AND (CASE WHEN http.content IS JSON OBJECT THEN http.content::jsonb ELSE '{}'::jsonb END)
      @> '{"ok":false,"error":"SHIFT_WORKER_PROVIDER_OR_DATABASE_UNVERIFIED","registered_capability_checkpoint":null,"work_completed":false,"installation_authorized":false,"production_changed":false}'::jsonb
    AND (SELECT count(*) FROM net._http_response h WHERE h.id=e.governed_wake_request_id)=1
    AND NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 newer WHERE newer.run_id<>run.run_id AND newer.started_at>=run.started_at)
    AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 other WHERE other.shift_id=e.shift_id
     AND other.original_work_id=e.original_work_id AND other.event_id<>e.event_id AND
     (other.state='SHADOW_PENDING' OR (other.signal_kind=e.signal_kind AND other.source_receipt_sha256=e.source_receipt_sha256)))
    AND NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i WHERE i.owner_id=e.owner_id AND i.shift_id=e.shift_id
      AND (i.source_evidence->>'event_id'=e.event_id::text OR i.source_evidence->>'worker_run_id'=run.run_id::text
       OR (i.source_evidence->>'original_work_id'=e.original_work_id AND i.source_evidence->>'verified_suspension_receipt_sha256'=e.source_receipt_sha256)))
    AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c WHERE c.claimant_worker_run_id=run.run_id OR c.canonical_verify_invocation_run_id=run.run_id)
    AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 t WHERE t.worker_run_id=run.run_id)
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_original_independent_final_receipts_v1 t WHERE t.owner_id=e.owner_id AND t.shift_id=e.shift_id AND t.original_work_id=e.original_work_id)
   FOR UPDATE OF e,run;
   IF NOT FOUND THEN RETURN NULL;END IF;
   reconciled_at:=pg_catalog.clock_timestamp();
   interruption:=pg_catalog.jsonb_build_object('schema','reality-interrupted-evidence-failure-v1',
    'owner_id',interrupted.owner_id,'shift_id',interrupted.shift_id,'original_work_id',interrupted.original_work_id,
    'source_ref',interrupted.source_ref,'continuity_head_sha256',interrupted.continuity_head_sha256,
    'continuity_revision',interrupted.continuity_revision,'event_id',interrupted.event_id,'run_id',interrupted.interrupted_run,
    'request_id',interrupted.governed_wake_request_id,'nonce',interrupted.governed_wake_nonce,'release_claim_id',a.claim_id,
    'release_sha',a.release_sha,'lease_claim_id',lease_row.claim_id,'lease_expires_at',lease_row.lease_expires_at,
    'recorded_worker_stage',interrupted.interrupted_stage,'provider_response_status',interrupted.http_status,
    'provider_response_recorded_at',interrupted.http_created,'provider_response_sha256',interrupted.http_sha,
    'reconciled_at',reconciled_at,'investigation_claim_observed',false,'original_job_completed',false,
    'provider_outcome_verified',false,'replay_authorized',false,'new_attempt_authorized',false,
    'previous_attempt_budget_preserved',true,'installation_authorized',false,'production_changed',false);
   UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='FAILED',finished_at=reconciled_at,
    interrupted_evidence_failure_v1=interruption||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(interruption::text,'UTF8')),'hex'))
    WHERE run_id=interrupted.interrupted_run AND status='STARTED' AND finished_at IS NULL AND interrupted_evidence_failure_v1 IS NULL;
   IF NOT FOUND THEN RAISE EXCEPTION 'INVESTIGATION_INTERRUPTION_RUN_RACE';END IF;
   UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_STALE'
    WHERE event_id=interrupted.event_id AND state='SHADOW_PENDING' AND observed_at IS NULL;
   IF NOT FOUND THEN RAISE EXCEPTION 'INVESTIGATION_INTERRUPTION_EVENT_RACE';END IF;
   INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
    source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
    signal_next_action,release_continuation_claim_id)
   VALUES(interrupted.shift_id,interrupted.owner_id,interrupted.original_work_id,interrupted.source_ref,interrupted.signal_kind,
    interrupted.source_receipt_sha256,interrupted.previous_receipt_sha256,interrupted.event_causality_sha256,
    interrupted.continuity_head_sha256,interrupted.continuity_revision,interrupted.signal_next_action,a.claim_id)
   ON CONFLICT DO NOTHING RETURNING event_id INTO fresh_id;
   IF fresh_id IS NULL THEN RAISE EXCEPTION 'INVESTIGATION_INTERRUPTION_CONTINUATION_NOT_STAGED';END IF;
   RETURN fresh_id;
  END IF;
  INSERT INTO reality_internal.final_loop_resume_conditions_v1(
   shift_id,owner_id,original_work_id,source_ref,condition_kind,subscribed_receipt_sha256,
   continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition,state)
  VALUES(a.shift_id,a.owner_id,qsub.original_work_id,qsub.source_ref,'VERIFIED_SUSPENSION_INVESTIGATION',
   qsub.subscribed_receipt_sha256,qsub.continuity_head_sha256,qsub.continuity_revision,
   'INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY',suspension->'unresolved_proof_gates','RECOVER','SUSPENDED')
  ON CONFLICT(shift_id,original_work_id,condition_kind) DO UPDATE SET subscribed_receipt_sha256=EXCLUDED.subscribed_receipt_sha256,updated_at=pg_catalog.clock_timestamp()
 WHERE successor IS NOT NULL AND final_loop_resume_conditions_v1.owner_id=EXCLUDED.owner_id
 AND final_loop_resume_conditions_v1.source_ref=EXCLUDED.source_ref
 AND final_loop_resume_conditions_v1.continuity_head_sha256=EXCLUDED.continuity_head_sha256
 AND final_loop_resume_conditions_v1.continuity_revision=EXCLUDED.continuity_revision
 AND final_loop_resume_conditions_v1.state='SUSPENDED'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.shift_id=EXCLUDED.shift_id
 AND e.original_work_id=EXCLUDED.original_work_id AND e.signal_kind=EXCLUDED.condition_kind
 AND e.continuity_revision=EXCLUDED.continuity_revision);
  IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 sub
    WHERE sub.shift_id=a.shift_id AND sub.owner_id=a.owner_id AND sub.original_work_id=qsub.original_work_id
     AND sub.condition_kind='VERIFIED_SUSPENSION_INVESTIGATION'
     AND sub.continuity_head_sha256=qsub.continuity_head_sha256 AND sub.continuity_revision=qsub.continuity_revision
     AND sub.subscribed_receipt_sha256=qsub.subscribed_receipt_sha256) THEN RETURN NULL;END IF;
  causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   a.shift_id::text||'|'||qsub.original_work_id||'|'||qsub.continuity_head_sha256||'|'||
   qsub.continuity_revision::text||'|'||qsub.subscribed_receipt_sha256||'|'||(suspension->>'receipt_sha256'),'UTF8')),'hex');
  INSERT INTO reality_internal.final_loop_resume_events_v1(
   shift_id,owner_id,original_work_id,source_ref,signal_kind,source_receipt_sha256,previous_receipt_sha256,
   event_causality_sha256,continuity_head_sha256,continuity_revision,signal_next_action,release_continuation_claim_id)
  VALUES(a.shift_id,a.owner_id,qsub.original_work_id,qsub.source_ref,'VERIFIED_SUSPENSION_INVESTIGATION',
   suspension->>'receipt_sha256',qsub.subscribed_receipt_sha256,causal,qsub.continuity_head_sha256,
   qsub.continuity_revision,'INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY',a.claim_id)
  ON CONFLICT DO NOTHING RETURNING event_id INTO fresh_id;
  RETURN fresh_id;
 END IF;
 IF successor IS NOT NULL THEN RETURN NULL; END IF;
 SELECT e.*,run.status AS prior_run_status INTO old_event FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.final_loop_resume_conditions_v1 c
  ON c.shift_id=e.shift_id AND c.owner_id=e.owner_id AND c.original_work_id=e.original_work_id
   AND c.condition_kind=e.signal_kind AND c.source_ref=e.source_ref
   AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.continuity_revision=e.continuity_revision
   AND c.subscribed_receipt_sha256=e.previous_receipt_sha256
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=e.governed_wake_worker_run_id
 LEFT JOIN reality_internal.governed_signed_worker_release_wakes_v1 prev ON prev.worker_run_id=run.run_id
 WHERE e.shift_id=a.shift_id AND e.owner_id=a.owner_id AND e.original_work_id=a.runtime_scope->>'original_work_id'
  AND e.source_ref=a.runtime_scope->>'source_ref' AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
  AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
  AND e.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
  AND e.continuity_revision::text=a.runtime_scope->>'continuity_revision'
  AND e.source_receipt_sha256=a.runtime_scope->>'qualifier_receipt_sha256'
  AND e.governed_wake_request_id IS NOT NULL AND run.finished_at IS NOT NULL
  AND (
   (run.status='COMPLETED' AND prev.running_release_sha<>a.release_sha
    AND prev.owner_id=a.owner_id AND prev.shift_id=a.shift_id)
   OR (
    -- A durably claimed wake may fail before its release witness and before
    -- any business/model executor. Never infer successful provider effects.
    run.status='FAILED'
    AND run.worker_stage='SHARED_CONTINUITY_VERIFIER_PREEXECUTION_FENCE'
    AND e.state='SHADOW_PENDING' AND e.observed_at IS NULL
    AND e.governed_wake_nonce IS NOT NULL AND e.governed_wake_queued_at IS NOT NULL
    AND run.started_at>=e.governed_wake_queued_at
    AND run.started_at<e.governed_wake_queued_at+interval '5 minutes'
    AND run.finished_at>=run.started_at AND run.finished_at<a.claimed_at
    AND (prev.worker_run_id IS NULL OR (prev.owner_id=a.owner_id
     AND prev.shift_id=a.shift_id AND prev.running_release_sha<>a.release_sha))
    AND (e.release_continuation_claim_id IS NULL OR EXISTS(
      SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 prior
      WHERE prior.claim_id=e.release_continuation_claim_id AND prior.owner_id=a.owner_id
      AND prior.shift_id=a.shift_id AND prior.state='CLAIMED_ONCE'
      AND prior.release_sha<>a.release_sha AND prior.provider_alias_observed_at<=run.started_at
      AND prior.runtime_scope->>'original_work_id'=e.original_work_id
      AND prior.runtime_scope->>'source_ref'=e.source_ref))
    AND c.state IN ('SUSPENDED','SHADOW_SIGNALED')
    AND c.next_qualified_action=e.signal_next_action
    AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
      e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||
      e.continuity_revision::text||'|'||e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 child
      WHERE child.claimant_worker_run_id=run.run_id OR child.canonical_verify_invocation_run_id=run.run_id)
    AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 receipt
      WHERE receipt.worker_run_id=run.run_id)
   ))
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 pending
   WHERE pending.shift_id=e.shift_id AND pending.original_work_id=e.original_work_id
    AND pending.signal_kind=e.signal_kind AND pending.source_receipt_sha256=e.source_receipt_sha256
    AND pending.state='SHADOW_PENDING' AND pending.governed_wake_worker_run_id IS NULL)
  AND EXISTS(SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
   WHERE q.owner_id=e.owner_id AND q.source_ref=e.source_ref
    AND q.reconciliation_receipt_sha256=e.source_receipt_sha256
    AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
    AND q.reconciliation_next_action=e.signal_next_action
    AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
    AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
    AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
    AND q.reconciliation_snapshot->>'shift_id'=e.shift_id::text
    AND q.reconciliation_snapshot->>'original_candidate_work_id'=e.original_work_id
    AND q.reconciliation_checked_at>=pg_catalog.clock_timestamp()-interval '10 minutes')
 ORDER BY run.finished_at DESC LIMIT 1 FOR UPDATE OF e;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- The source digest and causality still identify the exact independently
 -- qualified obligation. The additional FK is the distinct operational condition.
 INSERT INTO reality_internal.final_loop_resume_events_v1(
  shift_id,owner_id,original_work_id,source_ref,signal_kind,source_receipt_sha256,
  previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
  signal_next_action,release_continuation_claim_id)
 VALUES(old_event.shift_id,old_event.owner_id,old_event.original_work_id,old_event.source_ref,
  old_event.signal_kind,old_event.source_receipt_sha256,old_event.previous_receipt_sha256,
  old_event.event_causality_sha256,old_event.continuity_head_sha256,old_event.continuity_revision,
  old_event.signal_next_action,a.claim_id)
 ON CONFLICT DO NOTHING RETURNING event_id INTO fresh_id;
 IF fresh_id IS NOT NULL AND old_event.prior_run_status='FAILED' THEN
  -- The old request, consumed nonce, run and proof remain historical.
  UPDATE reality_internal.final_loop_resume_events_v1
  SET state='SHADOW_STALE' WHERE event_id=old_event.event_id
   AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=old_event.governed_wake_worker_run_id;
 END IF;
 RETURN fresh_id;
END $function$
;
CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE ledger_stage jsonb; demand record; child_return jsonb;
BEGIN
 -- Reuse the existing governed qualifier on receipt of a saved continuation.
 -- This is not a second executor, a direct HTTP wake, or an authority grant.
 IF TG_TABLE_NAME='owner_chat_existing_shift_wakes_v1' THEN
  BEGIN
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'CHAT_CONTINUATION_QUALIFICATION_PENDING_DURABLE_INTENT_RETAINED';
  END;
  RETURN NEW;
 END IF;
 IF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_requested_at=pg_catalog.clock_timestamp() WHERE shift_id=NEW.shift_id;
 ELSIF TG_TABLE_NAME='final_loop_resume_events_v1' THEN
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_requested_at=pg_catalog.clock_timestamp() WHERE event_id=NEW.event_id;
 END IF;
 -- Notification failures must not roll back durable authorization or evidence.
 BEGIN
  IF TG_TABLE_NAME='final_loop_child_approval_packets_v1' THEN
   -- Exact authenticated approval is a proof demand, never a direct model call.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
    AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
  ELSIF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
   -- A verified release observation is a concrete proof demand. Recompute the
   -- existing source inventory for this shift before either continuation path.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   IF NEW.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' THEN
    ledger_stage:=public.reality_stage_final_loop_ledger_return_v1(NEW.shift_id,NEW.claim_id);
   END IF;
   -- The qualified evidence-return route takes precedence. Never create an
   -- ordinary continuation alongside the distinct evidence-only event.
   IF coalesce(ledger_stage->>'status','') NOT IN
    ('LEDGER_RETURN_EVENT_STAGED','LEDGER_RETURN_CONDITION_ALREADY_STAGED_NO_REPLAY') THEN
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(NEW.request_id);
   END IF;
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  ELSIF TG_TABLE_NAME='final_loop_parent_deliveries_v1' THEN
   -- A new external publication approval is a distinct proof demand.
   IF NEW.status='APPROVED_ONCE' AND OLD.status='AWAITING_EXACT_PUBLICATION_APPROVAL' THEN
    PERFORM reality_internal.stage_final_loop_parent_continuation_v1(a.claim_id)
    FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
   END IF;
  ELSIF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND EXISTS(SELECT 1
     FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.parent_continuation_stage IS NOT NULL) THEN
    PERFORM reality_internal.finish_final_loop_parent_continuation_v1(NEW.run_id);
    RETURN NEW;
   END IF;
   -- Return the actual independent receipt on the same signed completion.
   -- No model call, worker dispatch, new authority or parent settlement.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' THEN
    FOR demand IN SELECT DISTINCT e.shift_id,e.original_work_id,e.continuity_head_sha256,e.continuity_revision
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.final_loop_child_review_work_v1 c ON c.independent_verifier_run_id=NEW.run_id
      AND c.canonical_verify_invocation_run_id=NEW.run_id AND c.shift_id=e.shift_id
      AND c.parent_original_work_id=e.original_work_id AND c.phase='INDEPENDENTLY_VERIFIED'
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     child_return:=public.reality_return_final_loop_invocation_observations_v1(demand.shift_id,
       demand.original_work_id,NEW.run_id,demand.continuity_head_sha256,demand.continuity_revision);
    END LOOP;
   END IF;
   -- A completed signed worker with an unobserved qualifier event is a
   -- proof demand, not permission to rerun that worker or its provider effect.
   -- Recompute for the exact witnessed shift before trying the existing
   -- evidence-only stage. Its verifier independently checks the complete scope.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','WORKER_RESPONSE_PUBLICATION') THEN
    FOR demand IN
     SELECT DISTINCT e.shift_id,a.claim_id
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
      ON w.worker_run_id=NEW.run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     JOIN reality_internal.governed_worker_release_approvals_v1 a
      ON a.claim_id=w.release_claim_id AND a.claim_id=e.release_continuation_claim_id
       AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=w.running_release_sha
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
      AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
      AND e.ledger_return_condition_sha256 IS NULL
      AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND a.state='CLAIMED_ONCE' AND a.provider_alias_observed_at IS NOT NULL
      AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     PERFORM public.reality_stage_final_loop_ledger_return_v1(demand.shift_id,demand.claim_id);
    END LOOP;
   END IF;
   -- A returned preparation or independently verified receipt may
   -- stage exactly one subsequent event; all checks are repeated.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('LEDGER_RETURN_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION') THEN
    PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   END IF;
   -- Only a completed investigation may request a distinct review run.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND (NEW.worker_stage='SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION'
     OR (NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' AND EXISTS(
       SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
        WHERE i.source_evidence->>'worker_run_id'=NEW.run_id::text
         AND i.source_evidence->>'blocker_code'='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED'
         AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'))) THEN
    PERFORM reality_internal.stage_final_loop_independent_investigation_review_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   ELSIF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.stage_final_loop_terminal_technical_evidence_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   END IF;
  ELSIF TG_TABLE_NAME='governed_preview_shift_worker_leases_v1' THEN
   IF NEW.released_at IS NOT NULL AND OLD.released_at IS DISTINCT FROM NEW.released_at THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL);
   END IF;
  ELSE
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED';
 END;
 RETURN NEW;
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_claim_final_loop_parent_integration_v1(p_shift_id uuid, p_worker_run_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v_packet record;v_plan record;v_batch record;
 v_expected integer;v_count integer;v_i integer;v_reviews jsonb;
 v_children_sha text;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'FINAL_LOOP_INTEGRATION_CLAIM_SERVICE_ONLY'; END IF;
 IF p_shift_id IS NULL OR p_worker_run_id IS NULL OR
  NOT EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
   WHERE r.run_id=p_worker_run_id AND r.status='STARTED'
    AND r.finished_at IS NULL
    AND r.started_at>=pg_catalog.clock_timestamp()-interval '10 minutes')
 THEN RETURN pg_catalog.jsonb_build_object('status','FINAL_LOOP_INTEGRATION_SIGNED_RUN_REQUIRED',
  'integration_claimed',false,'parent_original_completed',false);END IF;
 SELECT a.* INTO v_packet FROM
 reality_internal.final_loop_child_approval_packets_v1 a
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.shift_id=a.shift_id AND s.owner_id=a.owner_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
  AND w.plan_fingerprint=s.plan_fingerprint
 WHERE a.shift_id=p_shift_id
  AND (NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_worker_run_id AND e.parent_continuation_stage IS NOT NULL)
   OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_worker_run_id
    AND e.parent_continuation_stage='INTEGRATE_PREPARE' AND e.owner_id=a.owner_id AND e.shift_id=a.shift_id
    AND e.original_work_id=a.parent_original_work_id AND e.source_ref=a.source_ref AND e.state='SHADOW_PENDING'))
  AND a.state='EFFECT_RESERVED_RECONCILE_ONLY'
  AND a.owner_approval_receipt_sha256 IS NOT NULL
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
  AND s.planned_end_at='infinity'::timestamptz
  AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND w.state='ACTIVE' AND w.mode IN ('UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',
   'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')
  AND EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 r
   WHERE r.original_work_id=a.parent_original_work_id
    AND r.shift_id=a.shift_id AND r.owner_id=a.owner_id
    AND r.phase='BLOCKED' AND r.provider_comment_id IS NULL
    AND r.settlement_receipt_id IS NULL)
  AND a.acceptance_contract_sha256=
   reality_internal.final_loop_pr_review_acceptance_digest_v1(a.plan_id)
  -- The separate owner click is recorded by the packet; a proposed
  -- contract alone can never authorize a child or integration model effect.
  AND a.owner_approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
 ORDER BY a.approved_at,a.packet_id LIMIT 1
 FOR UPDATE OF a SKIP LOCKED;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_NO_OWNER_ACCEPTED_PARENT_INTEGRATION_READY',
  'integration_claimed',false,'parent_original_completed',false);END IF;
 SELECT * INTO v_plan FROM reality_internal.final_loop_pr_source_plans_v1 p
 WHERE p.plan_id=v_packet.plan_id
  AND p.owner_id=v_packet.owner_id AND p.shift_id=v_packet.shift_id
  AND p.parent_original_work_id=v_packet.parent_original_work_id
  AND p.source_manifest_sha256=v_packet.source_manifest_sha256;
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_INTEGRATION_PARENT_PLAN_DRIFT',
   'integration_claimed',false,'parent_original_completed',false);END IF;
 v_expected:=v_plan.proposed_scope_count;
 SELECT pg_catalog.count(*) INTO v_count
 FROM reality_internal.final_loop_child_review_work_v1 c
 WHERE c.plan_id=v_plan.plan_id AND c.packet_id=v_packet.packet_id
  AND c.phase='INDEPENDENTLY_VERIFIED'
  AND c.independent_verifier_run_id<>c.claimant_worker_run_id
  AND c.independent_review_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND c.source_head_sha=v_plan.source_head_sha
  AND c.source_manifest_sha256=v_plan.source_manifest_sha256
  AND c.acceptance_contract_sha256=v_packet.acceptance_contract_sha256;
 IF v_count<>v_expected OR EXISTS(
  SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
  WHERE c.plan_id=v_plan.plan_id AND c.phase<>'INDEPENDENTLY_VERIFIED') THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_INTEGRATION_ALL_CHILD_RECEIPTS_REQUIRED',
   'independently_verified_children',v_count,
   'expected_children',v_expected,'integration_claimed',false,
   'parent_original_completed',false);END IF;
 FOR v_i IN 0..((v_expected-1)/6) LOOP
  INSERT INTO reality_internal.final_loop_parent_integration_batches_v1
    (plan_id,packet_id,owner_id,shift_id,parent_original_work_id,
     source_manifest_sha256,source_head_sha,acceptance_contract_sha256,
     batch_index,first_scope_index,last_scope_index)
  VALUES(v_plan.plan_id,v_packet.packet_id,v_packet.owner_id,
   v_packet.shift_id,v_packet.parent_original_work_id,
   v_plan.source_manifest_sha256,v_plan.source_head_sha,
   v_packet.acceptance_contract_sha256,v_i,v_i*6,
   least(v_expected-1,(v_i*6)+5))
  ON CONFLICT DO NOTHING;
 END LOOP;
 SELECT i.* INTO v_batch FROM reality_internal.final_loop_parent_integration_batches_v1 i
 WHERE i.plan_id=v_plan.plan_id AND i.packet_id=v_packet.packet_id
  AND i.phase='READY'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
   WHERE c.plan_id=i.plan_id
    AND c.scope_index BETWEEN i.first_scope_index AND i.last_scope_index
    AND (c.claimant_worker_run_id=p_worker_run_id
     OR c.independent_verifier_run_id=p_worker_run_id))
 ORDER BY i.batch_index LIMIT 1 FOR UPDATE OF i SKIP LOCKED;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_INTEGRATION_BATCHES_ALREADY_CLAIMED_OR_VERIFIED',
  'integration_claimed',false,'parent_original_completed',false);END IF;
 SELECT 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'index',c.scope_index,'child_work_id',c.child_work_id,
    'review_sha256',c.review_sha256,
    'independent_receipt_sha256',c.independent_review_receipt_sha256
   ) ORDER BY c.scope_index)::text,'UTF8')),'hex')
 INTO v_children_sha
 FROM reality_internal.final_loop_child_review_work_v1 c
 WHERE c.plan_id=v_batch.plan_id
  AND c.scope_index BETWEEN v_batch.first_scope_index AND v_batch.last_scope_index;
 UPDATE reality_internal.final_loop_parent_integration_batches_v1
 SET phase='CLAIMED',verifier_worker_run_id=p_worker_run_id,
  claim_id=pg_catalog.gen_random_uuid(),
  claim_started_at=pg_catalog.clock_timestamp(),
  verified_child_receipts_sha256=v_children_sha,
  updated_at=pg_catalog.clock_timestamp()
 WHERE batch_id=v_batch.batch_id AND phase='READY'
 RETURNING * INTO v_batch;
 SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'index',c.scope_index,'child_work_id',c.child_work_id,
  'review_excerpt',pg_catalog.left(c.review_body,1300),
  'review_sha256',c.review_sha256,
  'independent_receipt_sha256',c.independent_review_receipt_sha256,
  'scope_sha256',c.scope_sha256,
  'files',v_plan.source_plan->'bounded_scopes'->c.scope_index->'files'
 ) ORDER BY c.scope_index) INTO v_reviews
 FROM reality_internal.final_loop_child_review_work_v1 c
 WHERE c.plan_id=v_batch.plan_id
  AND c.scope_index BETWEEN v_batch.first_scope_index AND v_batch.last_scope_index;
 RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_INTEGRATION_EXACT_BATCH_CLAIMED',
  'batch_id',v_batch.batch_id,'claim_id',v_batch.claim_id,
  'owner_id',v_batch.owner_id,'shift_id',v_batch.shift_id,
  'worker_run_id',p_worker_run_id,'plan_id',v_batch.plan_id,
  'parent_original_work_id',v_batch.parent_original_work_id,
  'source_ref',v_plan.source_ref,'source_proof_sha256',v_plan.source_proof_sha256,
  'source_head_sha',v_batch.source_head_sha,
  'source_base_sha',v_plan.source_base_sha,
  'source_manifest_sha256',v_batch.source_manifest_sha256,
  'acceptance_contract_sha256',v_batch.acceptance_contract_sha256,
  'batch_index',v_batch.batch_index,
  'first_scope_index',v_batch.first_scope_index,
  'last_scope_index',v_batch.last_scope_index,
  'verified_child_receipts_sha256',v_children_sha,
  'reviews',v_reviews,'integration_claimed',true,
  'model_called',false,'parent_original_completed',false,
  'external_effect_performed',false,'production_changed',false);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_claim_final_loop_parent_publish_v1(p_shift_id uuid, p_worker_run_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE d record;p record;v_rec jsonb;v_claim uuid;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'FINAL_LOOP_PARENT_PUBLISH_SERVICE_ONLY';END IF;
 IF p_shift_id IS NULL OR p_worker_run_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
  WHERE r.run_id=p_worker_run_id AND r.status='STARTED'
   AND r.finished_at IS NULL
   AND r.started_at>=pg_catalog.clock_timestamp()-interval '10 minutes')
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_PUBLISH_SIGNED_WORKER_REQUIRED',
  'publication_effect_reserved',false,'original_job_completed',false);END IF;
 SELECT * INTO d FROM reality_internal.final_loop_parent_deliveries_v1
 WHERE shift_id=p_shift_id AND status='APPROVED_ONCE'
 AND (NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_worker_run_id AND e.parent_continuation_stage IS NOT NULL)
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_worker_run_id
 AND e.parent_continuation_stage='PUBLISH' AND e.owner_id=final_loop_parent_deliveries_v1.owner_id AND e.shift_id=p_shift_id
 AND e.original_work_id=final_loop_parent_deliveries_v1.parent_original_work_id AND e.source_ref=final_loop_parent_deliveries_v1.source_ref
 AND e.previous_receipt_sha256=final_loop_parent_deliveries_v1.owner_publication_receipt_sha256 AND e.state='SHADOW_PENDING'))
  AND owner_publication_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND publication_claim_id IS NULL AND publisher_worker_run_id IS NULL
  AND EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
   JOIN reality_internal.governed_employee_completion_warrants_v1 w
    ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
    AND w.plan_fingerprint=s.plan_fingerprint
   WHERE s.shift_id=p_shift_id AND s.owner_id=
    reality_internal.final_loop_parent_deliveries_v1.owner_id
    AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
    AND s.planned_end_at='infinity'::timestamptz AND w.state='ACTIVE')
 ORDER BY owner_approved_at,delivery_id LIMIT 1 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_NO_EXACT_PARENT_PUBLICATION_APPROVED',
  'publication_effect_reserved',false,'original_job_completed',false);END IF;
 SELECT * INTO p FROM reality_internal.final_loop_pr_source_plans_v1
 WHERE plan_id=d.plan_id AND owner_id=d.owner_id AND shift_id=d.shift_id
  AND parent_original_work_id=d.parent_original_work_id
  AND source_head_sha=d.source_head_sha
  AND source_manifest_sha256=d.source_manifest_sha256;
 v_rec:=public.reality_read_final_loop_child_recovery_v1(d.shift_id,d.plan_id);
 IF p.plan_id IS NULL OR
  v_rec->'cross_scope'->>'receipt_sha256'<>
    d.cross_scope_receipt_sha256 OR
  v_rec->'cross_scope'->>'independently_verified'<>'true' OR
  v_rec->>'provider_effect_uncertain'<>'false' OR
  NOT EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 r
   WHERE r.original_work_id=d.parent_original_work_id
    AND r.shift_id=d.shift_id AND r.owner_id=d.owner_id
    AND r.phase='BLOCKED' AND r.provider_comment_id IS NULL
    AND r.settlement_receipt_id IS NULL)
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_PUBLICATION_CURRENT_PROOFS_MISSING',
  'publication_effect_reserved',false,'original_job_completed',false);END IF;
 v_claim:=pg_catalog.gen_random_uuid();
 UPDATE reality_internal.final_loop_parent_deliveries_v1
 SET status='POST_RESERVED_RECONCILE_ONLY',
  publication_claim_id=v_claim,
  publisher_worker_run_id=p_worker_run_id,
  publication_reserved_at=pg_catalog.clock_timestamp()
 WHERE delivery_id=d.delivery_id AND status='APPROVED_ONCE';
 RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_GITHUB_WRITE_RESERVED_ONCE',
  'delivery_id',d.delivery_id,'claim_id',v_claim,
  'owner_id',d.owner_id,'shift_id',d.shift_id,
  'publisher_worker_run_id',p_worker_run_id,
  'parent_original_work_id',d.parent_original_work_id,
  'source_ref',d.source_ref,'source_head_sha',d.source_head_sha,
  'source_base_sha',p.source_base_sha,
  'source_proof_sha256',p.source_proof_sha256,
  'source_manifest_sha256',d.source_manifest_sha256,
  'delivery_body',d.delivery_body,
  'delivery_body_sha256',d.delivery_body_sha256,
  'approval_receipt_sha256',d.owner_publication_receipt_sha256,
  'publication_effect_reserved',true,'external_effect_performed',false,
  'original_job_completed',false,'production_changed',false);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_read_final_loop_parent_publish_verify_v1(p_shift_id uuid, p_verifier_worker_run_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE d record;p record;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'FINAL_LOOP_PARENT_PROVIDER_VERIFIER_SERVICE_ONLY';END IF;
 IF p_shift_id IS NULL OR p_verifier_worker_run_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
  WHERE r.run_id=p_verifier_worker_run_id AND r.status='STARTED'
   AND r.finished_at IS NULL
   AND r.started_at>=pg_catalog.clock_timestamp()-interval '10 minutes')
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_PROVIDER_SIGNED_VERIFIER_REQUIRED',
  'read_only',true,'original_job_completed',false);END IF;
 SELECT * INTO d FROM reality_internal.final_loop_parent_deliveries_v1
 WHERE shift_id=p_shift_id AND status='POST_RESERVED_RECONCILE_ONLY'
 AND (NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_verifier_worker_run_id AND e.parent_continuation_stage IS NOT NULL)
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_verifier_worker_run_id
 AND e.parent_continuation_stage='VERIFY' AND e.owner_id=final_loop_parent_deliveries_v1.owner_id AND e.shift_id=p_shift_id
 AND e.original_work_id=final_loop_parent_deliveries_v1.parent_original_work_id AND e.source_ref=final_loop_parent_deliveries_v1.source_ref AND e.state='SHADOW_PENDING'))
  AND publisher_worker_run_id IS NOT NULL
  AND publisher_worker_run_id<>p_verifier_worker_run_id
  AND publication_claim_id IS NOT NULL
  AND owner_publication_receipt_sha256 IS NOT NULL
  AND EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 r
   WHERE r.original_work_id=
    reality_internal.final_loop_parent_deliveries_v1.parent_original_work_id
    AND r.shift_id=p_shift_id
    AND r.phase='BLOCKED' AND r.provider_comment_id IS NULL
    AND r.settlement_receipt_id IS NULL)
 ORDER BY publication_reserved_at LIMIT 1;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_NO_PENDING_INDEPENDENT_PROVIDER_READBACK',
  'read_only',true,'original_job_completed',false);END IF;
 SELECT * INTO p FROM reality_internal.final_loop_pr_source_plans_v1
 WHERE plan_id=d.plan_id AND owner_id=d.owner_id AND shift_id=d.shift_id
  AND source_head_sha=d.source_head_sha
  AND source_manifest_sha256=d.source_manifest_sha256;
 IF p.plan_id IS NULL THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_PARENT_PROVIDER_SOURCE_PLAN_STALE',
   'read_only',true,'original_job_completed',false);END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_GITHUB_EFFECT_UNCERTAIN_READBACK_ONLY',
  'delivery_id',d.delivery_id,'publication_claim_id',d.publication_claim_id,
  'owner_id',d.owner_id,'shift_id',d.shift_id,
  'parent_original_work_id',d.parent_original_work_id,
  'source_ref',d.source_ref,'source_head_sha',d.source_head_sha,
  'source_base_sha',p.source_base_sha,
  'source_proof_sha256',p.source_proof_sha256,
  'source_manifest_sha256',d.source_manifest_sha256,
  'delivery_body',d.delivery_body,
  'delivery_body_sha256',d.delivery_body_sha256,
  'owner_publication_receipt_sha256',d.owner_publication_receipt_sha256,
  'publisher_worker_run_id',d.publisher_worker_run_id,
  'verifier_worker_run_id',p_verifier_worker_run_id,
  'publication_reserved_at',d.publication_reserved_at,
  'read_only',true,'post_retry_authorized',false,
  'original_job_completed',false,'production_changed',false);
END $function$
;

DROP TRIGGER IF EXISTS final_loop_parent_publication_approval_wake_v1 ON reality_internal.final_loop_parent_deliveries_v1;
CREATE TRIGGER final_loop_parent_publication_approval_wake_v1 AFTER UPDATE OF status
 ON reality_internal.final_loop_parent_deliveries_v1 FOR EACH ROW
 WHEN (OLD.status='AWAITING_EXACT_PUBLICATION_APPROVAL' AND NEW.status='APPROVED_ONCE')
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();

CREATE OR REPLACE FUNCTION public.reality_claim_canonical_governed_wake_v1(p_owner_id uuid, p_shift_id uuid, p_plan_fingerprint text, p_event_id uuid, p_nonce uuid, p_kind text, p_release_sha text, p_worker_run_id uuid, p_lease_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE n int:=0; claimed_event record; investigation_only boolean:=false; independent_review_only boolean:=false; terminal_technical_evidence_only boolean:=false; ledger_return_only boolean:=false; evidence jsonb; ledger_condition jsonb; ledger_context jsonb:='{}'::jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CANONICAL_WAKE_SERVICE_ONLY';END IF;
 IF p_nonce IS NULL OR p_event_id IS NULL OR p_kind IS NULL OR p_kind NOT IN('START','RESUME','RESUME_WITH_LEDGER_RETURN')
 OR coalesce(p_release_sha,'') !~ '^[a-f0-9]{40}$'
 OR coalesce(p_plan_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.owner_id=s.owner_id AND a.shift_id=s.shift_id
 WHERE s.owner_id=p_owner_id AND s.shift_id=p_shift_id AND s.plan_fingerprint=p_plan_fingerprint
 AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.planned_start_at<=pg_catalog.clock_timestamp()
 AND s.planned_end_at>pg_catalog.clock_timestamp() AND w.state='ACTIVE'
 AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.status='STARTED' AND r.finished_at IS NULL
 AND r.started_at>=l.claimed_at AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 AND a.state='CLAIMED_ONCE' AND a.release_sha=p_release_sha
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false'
 AND a.runtime_scope->>'parent_delivery_enabled'='false')
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='START' AND p_event_id=p_shift_id THEN
 UPDATE reality_internal.governed_employee_completion_warrants_v1 w
 SET governed_start_worker_run_id=p_worker_run_id
 WHERE w.owner_id=p_owner_id AND w.shift_id=p_shift_id AND w.plan_fingerprint=p_plan_fingerprint
 AND w.state='ACTIVE' AND w.governed_start_nonce=p_nonce AND w.governed_start_request_id IS NOT NULL
 AND w.governed_start_worker_run_id IS NULL AND w.governed_start_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes';
 GET DIAGNOSTICS n=ROW_COUNT;
 ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id
 WHERE e.owner_id=p_owner_id AND e.shift_id=p_shift_id AND e.event_id=p_event_id
 AND e.state='SHADOW_PENDING' AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
 -- An older worker cannot claim a ledger-only event or fall through to ordinary work.
 AND (e.ledger_return_condition_sha256 IS NULL OR p_kind='RESUME_WITH_LEDGER_RETURN')
 AND (e.release_continuation_claim_id IS NULL OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.claim_id=e.release_continuation_claim_id AND a.release_sha=p_release_sha AND a.state='CLAIMED_ONCE'
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.runtime_scope->>'original_work_id'=e.original_work_id
  AND a.runtime_scope->>'source_ref'=e.source_ref AND a.provider_alias_observed_at>=a.claimed_at))
 AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
 AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
  WHERE c.owner_id=e.owner_id AND c.shift_id=e.shift_id AND c.original_work_id=e.original_work_id AND c.source_ref=e.source_ref
  AND c.condition_kind=e.signal_kind AND c.continuity_revision=e.continuity_revision
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.subscribed_receipt_sha256=e.previous_receipt_sha256);
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n=1 THEN
  SELECT * INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.event_id=p_event_id AND e.governed_wake_worker_run_id=p_worker_run_id;
  IF claimed_event.ledger_return_condition_sha256 IS NOT NULL THEN
   -- An existing release is never a substitute for event-specific proof.
   -- Re-evaluate the verifier condition after the one-use event is claimed.
   ledger_condition:=reality_internal.read_final_loop_ledger_return_condition_v1(
    claimed_event.shift_id,claimed_event.release_continuation_claim_id,
    claimed_event.event_id,p_worker_run_id);
   IF ledger_condition->>'condition_sha256' IS DISTINCT FROM claimed_event.ledger_return_condition_sha256
   THEN RAISE EXCEPTION 'LEDGER_RETURN_CLAIM_PROOF_UNVERIFIED';END IF;
   ledger_return_only:=true;
   ledger_context:=pg_catalog.jsonb_build_object('original_work_id',claimed_event.original_work_id,
    'source_ref',claimed_event.source_ref,'continuity_head_sha256',claimed_event.continuity_head_sha256,
    'continuity_revision',claimed_event.continuity_revision,'observation_sha256',ledger_condition->>'observation_sha256');
  ELSIF claimed_event.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' THEN
   IF claimed_event.signal_next_action<>'INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM (reality_internal.read_final_loop_verified_suspension_v1(
      claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
      claimed_event.continuity_head_sha256,claimed_event.continuity_revision)->>'receipt_sha256')
   THEN RAISE EXCEPTION 'SUSPENSION_INVESTIGATION_CLAIM_PROOF_UNVERIFIED';END IF;
   investigation_only:=true;
  ELSIF claimed_event.signal_kind='VERIFIED_INVESTIGATION_REVIEW' THEN
   evidence:=reality_internal.read_final_loop_verified_investigation_v1(
      claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
      claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   IF claimed_event.signal_next_action<>'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM evidence->>'investigation_receipt_sha256'
    OR claimed_event.previous_receipt_sha256 IS DISTINCT FROM evidence->>'suspension_receipt_sha256'
    OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
   THEN RAISE EXCEPTION 'INDEPENDENT_INVESTIGATION_REVIEW_CLAIM_PROOF_UNVERIFIED';END IF;
   independent_review_only:=true;
  ELSIF claimed_event.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' THEN
   evidence:=reality_internal.read_final_loop_verified_terminal_review_v1(
    claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
    claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   IF claimed_event.signal_next_action<>'READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM evidence->>'review_receipt_sha256'
    OR claimed_event.previous_receipt_sha256 IS DISTINCT FROM evidence->>'investigation_receipt_sha256'
    OR evidence->>'review_worker_run_id'=p_worker_run_id::text
    OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
   THEN RAISE EXCEPTION 'TERMINAL_TECHNICAL_EVIDENCE_CLAIM_PROOF_UNVERIFIED';END IF;
   terminal_technical_evidence_only:=true;
  END IF;
 END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status',CASE WHEN n=1 THEN 'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED' ELSE 'CANONICAL_GOVERNED_WAKE_MISSING_STALE_OR_CONSUMED' END,
 'event_id',p_event_id,'worker_run_id',p_worker_run_id,'shift_id',p_shift_id,
 'investigation_only',investigation_only,'independent_review_only',independent_review_only,'terminal_technical_evidence_only',terminal_technical_evidence_only,
 'parent_continuation_stage',CASE WHEN n=1 AND p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN claimed_event.parent_continuation_stage ELSE NULL END,
 'ledger_return_only',ledger_return_only,
 'execution_authorized',false,'original_job_completed',false,'production_changed',false)||ledger_context;
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_read_final_loop_parent_integration_claim_v1(p_batch_id uuid, p_claim_id uuid, p_worker_run_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v_batch record;v_plan record;v_packet record;v_reviews jsonb;
 v_current text;v_n integer;v_event record;v_guard jsonb;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'FINAL_LOOP_PARENT_INTEGRATION_READ_SERVICE_ONLY';END IF;
 SELECT i.* INTO v_batch FROM reality_internal.final_loop_parent_integration_batches_v1 i
 WHERE i.batch_id=p_batch_id AND i.claim_id=p_claim_id
  AND i.verifier_worker_run_id=p_worker_run_id AND i.phase='CLAIMED';
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM
  reality_internal.signed_worker_actual_runs_v1 r
   WHERE r.run_id=p_worker_run_id AND r.status='STARTED'
    AND r.finished_at IS NULL
    AND r.started_at>=pg_catalog.clock_timestamp()-interval '10 minutes')
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_INTEGRATION_CURRENT_CLAIM_UNVERIFIED',
  'integration_model_authorized',false);END IF;
 SELECT e.* INTO v_event FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.governed_wake_worker_run_id=p_worker_run_id AND e.parent_continuation_stage IS NOT NULL;
 IF FOUND THEN
  v_guard:=public.reality_read_final_loop_shared_continuity_guard_v1(v_batch.shift_id);
  IF v_event.parent_continuation_stage<>'INTEGRATE_PREPARE' OR v_event.state<>'SHADOW_PENDING'
   OR v_event.owner_id<>v_batch.owner_id OR v_event.shift_id<>v_batch.shift_id OR v_event.original_work_id<>v_batch.parent_original_work_id
   OR v_guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
   OR v_guard->>'continuity_head_sha256' IS DISTINCT FROM v_event.continuity_head_sha256
   OR v_guard->>'revision' IS DISTINCT FROM v_event.continuity_revision::text
   OR v_guard->>'worldline_parent_links_verified' IS DISTINCT FROM 'true'
   OR v_guard->>'execution_authorized' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=p_worker_run_id AND w.release_claim_id=v_event.release_continuation_claim_id
    AND w.owner_id=v_batch.owner_id AND w.shift_id=v_batch.shift_id AND w.running_release_sha=a.release_sha
    AND a.state='CLAIMED_ONCE' AND a.provider_alias_observed_at>=a.claimed_at
    AND a.runtime_scope->>'continuity_head_sha256'=v_event.continuity_head_sha256
    AND a.runtime_scope->>'continuity_revision'=v_event.continuity_revision::text
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer WHERE newer.owner_id=a.owner_id
    AND newer.shift_id=a.shift_id AND newer.capability_key=a.capability_key AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>a.provider_alias_observed_at))
   THEN RETURN pg_catalog.jsonb_build_object('status','FINAL_LOOP_PARENT_INTEGRATION_CANONICAL_SCOPE_STALE','integration_model_authorized',false);END IF;
 END IF;
 SELECT * INTO v_plan FROM reality_internal.final_loop_pr_source_plans_v1 p
 WHERE p.plan_id=v_batch.plan_id AND p.shift_id=v_batch.shift_id
  AND p.owner_id=v_batch.owner_id
  AND p.source_manifest_sha256=v_batch.source_manifest_sha256
  AND p.source_head_sha=v_batch.source_head_sha;
 SELECT * INTO v_packet FROM reality_internal.final_loop_child_approval_packets_v1 a
 WHERE a.packet_id=v_batch.packet_id AND a.plan_id=v_batch.plan_id
  AND a.state='EFFECT_RESERVED_RECONCILE_ONLY'
  AND a.source_manifest_sha256=v_batch.source_manifest_sha256
  AND a.acceptance_contract_sha256=v_batch.acceptance_contract_sha256;
 IF v_plan.plan_id IS NULL OR v_packet.packet_id IS NULL OR
  NOT EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 parent
   WHERE parent.original_work_id=v_batch.parent_original_work_id
    AND parent.shift_id=v_batch.shift_id AND parent.owner_id=v_batch.owner_id
    AND parent.phase='BLOCKED' AND parent.review_body IS NULL
    AND parent.provider_comment_id IS NULL
    AND parent.settlement_receipt_id IS NULL)
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_PARENT_INTEGRATION_PARENT_OR_APPROVAL_STALE',
  'integration_model_authorized',false);END IF;
 SELECT pg_catalog.count(*),'sha256:'||pg_catalog.encode(
  pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_agg(
   pg_catalog.jsonb_build_object(
    'index',c.scope_index,'child_work_id',c.child_work_id,
    'review_sha256',c.review_sha256,
    'independent_receipt_sha256',c.independent_review_receipt_sha256
   ) ORDER BY c.scope_index)::text,'UTF8')),'hex'),
  pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
   'index',c.scope_index,'child_work_id',c.child_work_id,
   'review_excerpt',pg_catalog.left(c.review_body,1300),
   'review_sha256',c.review_sha256,
   'independent_receipt_sha256',c.independent_review_receipt_sha256,
   'scope_sha256',c.scope_sha256,
   'files',v_plan.source_plan->'bounded_scopes'->c.scope_index->'files'
  ) ORDER BY c.scope_index)
 INTO v_n,v_current,v_reviews
 FROM reality_internal.final_loop_child_review_work_v1 c
 WHERE c.plan_id=v_batch.plan_id
  AND c.scope_index BETWEEN v_batch.first_scope_index AND v_batch.last_scope_index
  AND c.phase='INDEPENDENTLY_VERIFIED'
  AND c.claimant_worker_run_id<>p_worker_run_id
  AND c.independent_verifier_run_id<>p_worker_run_id;
 IF v_n<>(v_batch.last_scope_index-v_batch.first_scope_index+1) OR
  v_current<>v_batch.verified_child_receipts_sha256 THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_PARENT_INTEGRATION_CHILD_PROOFS_CHANGED',
   'integration_model_authorized',false);END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','CURRENT_INDEPENDENT_PARENT_INTEGRATION_SCOPE',
  'owner_id',v_batch.owner_id,'shift_id',v_batch.shift_id,
  'batch_id',v_batch.batch_id,'claim_id',v_batch.claim_id,
  'worker_run_id',p_worker_run_id,'plan_id',v_batch.plan_id,
  'parent_original_work_id',v_batch.parent_original_work_id,
  'source_ref',v_plan.source_ref,'source_proof_sha256',v_plan.source_proof_sha256,
  'source_head_sha',v_batch.source_head_sha,
  'source_base_sha',v_plan.source_base_sha,
  'source_manifest_sha256',v_batch.source_manifest_sha256,
  'acceptance_contract_sha256',v_batch.acceptance_contract_sha256,
  'batch_index',v_batch.batch_index,
  'first_scope_index',v_batch.first_scope_index,
  'last_scope_index',v_batch.last_scope_index,
  'verified_child_receipts_sha256',v_current,
  'reviews',v_reviews,'read_only',true,'integration_model_authorized',true,
  'original_job_completed',false,'production_changed',false);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_record_final_loop_parent_integration_v1(p_batch_id uuid, p_claim_id uuid, p_worker_run_id uuid, p_evidence jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v_batch record;v_plan record;v_packet record;
 v_children_sha text;v_receipt text;v_count integer;v_valid integer;
 v_readback jsonb;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'FINAL_LOOP_INTEGRATION_VERIFY_SERVICE_ONLY';END IF;
 IF p_batch_id IS NULL OR p_claim_id IS NULL OR p_worker_run_id IS NULL OR
  pg_catalog.jsonb_typeof(p_evidence)<>'object' OR
  p_evidence->>'schema'<>'reality-final-loop-independent-integration-batch-v1' OR
  p_evidence->>'verdict'<>'PASS' OR
  p_evidence->>'source_manifest_complete'<>'true' OR
  p_evidence->>'independent_provider_readback'<>'true' OR
  p_evidence->>'all_child_receipts_verified'<>'true' OR
  p_evidence->>'read_only'<>'true' OR
  p_evidence->>'production_changed'<>'false' OR
  coalesce(p_evidence->>'provider_full_manifest_digest','')
   !~ '^sha256:[a-f0-9]{64}$' OR
  coalesce(p_evidence->>'integration_verdict_sha256','')
   !~ '^sha256:[a-f0-9]{64}$' OR
  coalesce(p_evidence->>'verifier_model_response_id','')
   !~ '^resp_[A-Za-z0-9_-]{4,160}$'
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_INTEGRATION_PROOF_INPUT_INVALID',
  'integration_verified',false,'parent_original_completed',false);END IF;
 SELECT * INTO v_batch
 FROM reality_internal.final_loop_parent_integration_batches_v1 i
 WHERE i.batch_id=p_batch_id AND i.claim_id=p_claim_id
  AND i.verifier_worker_run_id=p_worker_run_id
  AND i.phase='CLAIMED' FOR UPDATE;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM
  reality_internal.signed_worker_actual_runs_v1 r
  WHERE r.run_id=p_worker_run_id AND r.status='STARTED'
   AND r.finished_at IS NULL AND
   r.started_at>=pg_catalog.clock_timestamp()-interval '10 minutes')
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_INTEGRATION_SIGNED_CLAIM_EXPIRED',
  'integration_verified',false,'parent_original_completed',false);END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_worker_run_id AND e.parent_continuation_stage IS NOT NULL)
 AND public.reality_read_final_loop_parent_integration_claim_v1(p_batch_id,p_claim_id,p_worker_run_id)->>'status' IS DISTINCT FROM 'CURRENT_INDEPENDENT_PARENT_INTEGRATION_SCOPE'
 THEN RETURN pg_catalog.jsonb_build_object('status','FINAL_LOOP_INTEGRATION_CANONICAL_PROOF_STALE','integration_verified',false,'parent_original_completed',false);END IF;
 SELECT * INTO v_plan FROM reality_internal.final_loop_pr_source_plans_v1
 WHERE plan_id=v_batch.plan_id AND owner_id=v_batch.owner_id
  AND shift_id=v_batch.shift_id
  AND parent_original_work_id=v_batch.parent_original_work_id
  AND source_manifest_sha256=v_batch.source_manifest_sha256
  AND source_head_sha=v_batch.source_head_sha;
 SELECT * INTO v_packet FROM
  reality_internal.final_loop_child_approval_packets_v1 a
 WHERE a.packet_id=v_batch.packet_id AND a.plan_id=v_batch.plan_id
  AND a.state='EFFECT_RESERVED_RECONCILE_ONLY'
  AND a.acceptance_contract_sha256=v_batch.acceptance_contract_sha256;
 IF v_plan.plan_id IS NULL OR v_packet.packet_id IS NULL OR
  p_evidence->>'source_manifest_sha256'<>v_batch.source_manifest_sha256 OR
  p_evidence->>'source_head_sha'<>v_batch.source_head_sha OR
  p_evidence->>'batch_id'<>v_batch.batch_id::text OR
  p_evidence->>'parent_original_work_id'<>v_batch.parent_original_work_id OR
  p_evidence->>'worker_run_id'<>p_worker_run_id::text OR
  p_evidence->>'verified_child_receipts_sha256'<>
   v_batch.verified_child_receipts_sha256 OR
  p_evidence->>'provider_full_manifest_digest'<>
   v_batch.source_manifest_sha256 OR
  NOT EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 r
   WHERE r.original_work_id=v_batch.parent_original_work_id
    AND r.owner_id=v_batch.owner_id AND r.shift_id=v_batch.shift_id
    AND r.phase='BLOCKED' AND r.provider_comment_id IS NULL
    AND r.settlement_receipt_id IS NULL)
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_INTEGRATION_SOURCE_OR_PARENT_DRIFT',
  'integration_verified',false,'parent_original_completed',false);END IF;
 SELECT pg_catalog.count(*),
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'index',c.scope_index,'child_work_id',c.child_work_id,
    'review_sha256',c.review_sha256,
    'independent_receipt_sha256',c.independent_review_receipt_sha256
   ) ORDER BY c.scope_index)::text,'UTF8')),'hex')
 INTO v_count,v_children_sha
 FROM reality_internal.final_loop_child_review_work_v1 c
 WHERE c.plan_id=v_batch.plan_id
  AND c.scope_index BETWEEN v_batch.first_scope_index AND v_batch.last_scope_index
  AND c.phase='INDEPENDENTLY_VERIFIED'
  AND c.independent_review_receipt_sha256 IS NOT NULL
  AND c.claimant_worker_run_id<>p_worker_run_id
  AND c.independent_verifier_run_id<>p_worker_run_id;
 IF v_count<>(v_batch.last_scope_index-v_batch.first_scope_index+1) OR
  v_children_sha<>v_batch.verified_child_receipts_sha256
 THEN RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_INTEGRATION_CHILD_RECEIPTS_STALE_OR_NOT_INDEPENDENT',
  'integration_verified',false,'parent_original_completed',false);END IF;
 v_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(pg_catalog.jsonb_build_object(
   'plan_id',v_batch.plan_id,'batch_index',v_batch.batch_index,
   'parent_original_work_id',v_batch.parent_original_work_id,
   'source_manifest_sha256',v_batch.source_manifest_sha256,
   'verified_child_receipts_sha256',v_children_sha,
   'verifier_worker_run_id',p_worker_run_id,
   'integration_verdict_sha256',p_evidence->>'integration_verdict_sha256',
   'provider_full_manifest_digest',p_evidence->>'provider_full_manifest_digest'
   )::text,'UTF8')),'hex');
 UPDATE reality_internal.final_loop_parent_integration_batches_v1
 SET phase='VERIFIED',cross_scope_receipt_sha256=v_receipt,
  evidence=p_evidence,verified_at=pg_catalog.clock_timestamp(),
  updated_at=pg_catalog.clock_timestamp()
 WHERE batch_id=p_batch_id AND phase='CLAIMED';
 RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_CROSS_SCOPE_BATCH_INDEPENDENTLY_VERIFIED_PARENT_OPEN',
  'batch_id',p_batch_id,'parent_original_work_id',
   v_batch.parent_original_work_id,
  'receipt_sha256',v_receipt,'integration_verified',true,
  'parent_obligation_remains_open',true,
  'original_job_completed',false,'production_changed',false);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_reconcile_verified_parent_universe_return_v1(p_shift_id uuid, p_worker_run_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 v_shift record; v_proof jsonb; d record; v_tail record;
 v_root uuid; v_head text; v_now timestamptz; v_iso text;
 v_event uuid; v_payload jsonb; v_refs jsonb;v_provenance jsonb;
 v_basis jsonb;v_content_hash text;v_lineage_hash text;
BEGIN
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
   AND s.closed_at IS NULL AND s.planned_end_at='infinity'::timestamptz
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
   AND (NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_worker_run_id AND e.parent_continuation_stage IS NOT NULL)
    OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=p_worker_run_id
     AND e.parent_continuation_stage='RETURN' AND e.state='SHADOW_PENDING' AND e.owner_id=delivery.owner_id
     AND e.shift_id=delivery.shift_id AND e.original_work_id=delivery.parent_original_work_id AND e.source_ref=delivery.source_ref))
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
   'effect_executed_by_this_return',false);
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
  'shift_completed',false);
END $function$
;
