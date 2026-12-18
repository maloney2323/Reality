-- A known, durably rejected preparation is neither accepted work nor an
-- unknown effect. It may be left fenced while other approved scopes proceed.
CREATE OR REPLACE FUNCTION reality_internal.final_loop_known_prepare_rejection_returned_v1(
 p_child_work_id text,p_packet_id uuid,p_spine jsonb)
RETURNS boolean LANGUAGE sql SET search_path TO '' AS $fn$
 SELECT EXISTS(
 SELECT 1 FROM reality_internal.final_loop_child_review_work_v1 c
 JOIN reality_internal.final_loop_child_approval_packets_v1 a ON a.packet_id=c.packet_id
  AND a.owner_id=c.owner_id AND a.shift_id=c.shift_id AND a.plan_id=c.plan_id
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=c.claimant_worker_run_id
  AND r.status='COMPLETED' AND r.finished_at IS NOT NULL
 JOIN LATERAL (SELECT c.advisory_rejection_receipts->'PREPARE' AS v) j ON true
 JOIN LATERAL pg_catalog.jsonb_array_elements(coalesce(p_spine->'observations','[]'::jsonb)) o
  ON o->>'child_work_id'=c.child_work_id AND o->>'scope_sha256'=c.scope_sha256
  AND o->>'invocation_id'=c.canonical_prepare_invocation_id::text AND o->>'worker_run_id'=r.run_id::text
  AND o->>'event_head_sha256'=j.v->>'continuity_head_sha256' AND o->>'event_revision'=j.v->>'continuity_revision'
  AND o->>'worker_completed'='true' AND o->>'model_artifact_recorded'='false' AND o->>'replay_authorized'='false'
 WHERE current_user IN ('postgres','service_role')
 AND c.child_work_id=p_child_work_id AND c.packet_id=p_packet_id
 AND c.phase='CLAIMED' AND c.historical_prepare_fence IS NOT NULL
 AND c.historical_prepare_fence->>'continuation_approval_receipt_sha256'=a.same_obligation_recovery_approval->>'approval_receipt_sha256'
 AND c.model_response_id IS NULL AND c.review_body IS NULL AND c.review_sha256 IS NULL
 AND c.canonical_verify_invocation_id IS NULL AND c.independent_review_receipt_sha256 IS NULL
 AND p_spine->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
 AND p_spine->>'canonical_return_committed'='true' AND p_spine->>'replay_authorized'='false'
 AND j.v->>'schema'='reality-final-loop-advisory-rejection-evidence-v1'
 AND j.v->>'reason'='STRUCTURED_FILE_REVIEW_INVALID_OR_INCOMPLETE'
 AND j.v->>'observation_receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((j.v-'observation_receipt_sha256')::text,'UTF8')),'hex')
 AND j.v->>'child_work_id'=c.child_work_id AND j.v->>'parent_original_work_id'=c.parent_original_work_id
 AND j.v->>'owner_id'=c.owner_id::text AND j.v->>'shift_id'=c.shift_id::text
 AND j.v->>'packet_id'=c.packet_id::text AND j.v->>'plan_id'=c.plan_id::text
 AND j.v->>'scope_sha256'=c.scope_sha256 AND j.v->>'source_head_sha'=c.source_head_sha
 AND j.v->>'source_manifest_sha256'=c.source_manifest_sha256
 AND j.v->>'owner_approval_receipt_sha256'=a.owner_approval_receipt_sha256
 AND j.v->>'mode'='PREPARE' AND j.v->>'invocation_id'=c.canonical_prepare_invocation_id::text
 AND j.v->>'worker_run_id'=r.run_id::text AND j.v->>'observation_only'='true'
 AND j.v->>'accepted_artifact'='false' AND j.v->>'independent_recovery_verified'='false'
 AND j.v->>'independent_verification_committed'='false' AND j.v->>'provider_effect_replay_authorized'='false'
 AND j.v->>'original_job_completed'='false' AND j.v->>'production_changed'='false'
 AND j.v->>'candidate_sha256'~'^sha256:[a-f0-9]{64}$'
 AND j.v->>'response_id_sha256'~'^sha256:[a-f0-9]{64}$'
 AND j.v->>'provider_evidence_sha256'~'^sha256:[a-f0-9]{64}$'
 )
$fn$;
REVOKE ALL ON FUNCTION reality_internal.final_loop_known_prepare_rejection_returned_v1(text,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.final_loop_known_prepare_rejection_returned_v1(text,uuid,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_approved_recovery_candidate_v1(p_shift_id uuid, p_plan_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record; g jsonb; ob jsonb; e jsonb; q jsonb; approval jsonb; proposal jsonb; candidate jsonb; c record;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RETURN NULL;END IF;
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
  AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=x.runtime_scope->>'source_ref')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.owner_id=x.owner_id AND newer.shift_id=x.shift_id AND newer.capability_key=x.capability_key
   AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>x.provider_alias_observed_at)
 FOR UPDATE OF s,w;
 IF NOT FOUND THEN RETURN NULL;END IF;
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
   OR candidate->>'continuity_revision' IS DISTINCT FROM g->>'revision' THEN RETURN NULL;END IF;
  IF (chain->>'bounded_chain_steps')::int=0 THEN
   previous_digest:=chain->>'approval_receipt_sha256';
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
