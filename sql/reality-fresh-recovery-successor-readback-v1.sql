-- Benchmark candidate only. Retain the saved recovery receipt and all
-- one-use, qualification, reconciliation and authority rules. A deadline
-- expiry is not proof that a network request had no effect.
DO $patch$
DECLARE body text:=pg_catalog.pg_get_functiondef(
 'public.reality_read_fresh_recovery_release_direction_v1(uuid,uuid,text,text,uuid,text,bigint)'::regprocedure);
BEGIN
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body,'UTF8')),'hex')<>'276bfcfbdfb422f2d86a17529584d16680cd3e041fc848dd4bf40d19d8e3911f'
 THEN RAISE EXCEPTION 'FRESH_RECOVERY_DIRECTION_BASELINE_CHANGED';END IF;
 body:=pg_catalog.replace(body,$from$DECLARE n integer; v jsonb;$from$,
 $to$DECLARE n integer; v jsonb; expired_preparation boolean; proof jsonb; failure jsonb; unknown_outcome jsonb; demand jsonb; successor_count integer; successor jsonb;$to$);
 body:=pg_catalog.replace(body,
 $from$SELECT count(*)::integer,pg_catalog.jsonb_agg(x.gate)->0 INTO n,v
 FROM (SELECT r.activation_dispatch->'fresh_recovery_preparation_gate' AS gate$from$,
 $to$SELECT count(*)::integer,pg_catalog.jsonb_agg(x.gate)->0,pg_catalog.bool_and(x.expired_preparation) INTO n,v,expired_preparation
 FROM (SELECT r.activation_dispatch->'fresh_recovery_preparation_gate' AS gate,
  (r.state='PREPARED' AND r.expires_at<=pg_catalog.statement_timestamp()
   AND r.approved_at IS NULL AND r.claimed_at IS NULL AND r.provider_alias_observed_at IS NULL) AS expired_preparation$to$);
 body:=pg_catalog.replace(body,$from$ RETURN v||pg_catalog.jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,$from$,
 $to$ IF expired_preparation IS TRUE AND v->>'status'='FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE' THEN
  v:=v||pg_catalog.jsonb_build_object('status','EXPIRED_SUCCESSOR_RECONCILIATION_REQUIRED_NO_REPLAY',
   'retained_gate_status','FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE','successor_deadline_elapsed',true,
   'next_governed_action','INDEPENDENTLY_RECONCILE_EXACT_EXPIRED_SUCCESSOR',
   'provider_effect_absence_verified',false,'read_only',true,'preparation_authorized',false,
   'execution_authorized',false,'installation_authorized',false,'replay_authorized',false);
  -- Consume the existing verifier's exact signed lineage. Never infer
  -- non-occurrence from expiry, a missing transport row or today's alias.
  SELECT r.activation_dispatch->'pre_switch_timeout_verdict',r.activation_dispatch->'return_observation',
   r.activation_dispatch->'timeout_effect_verifier_receipt',r.activation_dispatch->'fresh_recovery_qualification_demand'
  INTO proof,failure,unknown_outcome,demand
  FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.request_id::text=v->>'request_id'
   AND r.runtime_scope @> pg_catalog.jsonb_build_object('original_work_id',p_original_work_id,'source_ref',p_source_ref,
    'continuity_root_id',p_root,'continuity_head_sha256',p_head,'continuity_revision',p_revision)
   AND r.state='PREPARED' AND r.expires_at<=pg_catalog.statement_timestamp()
   AND r.claim_id IS NULL AND r.claimed_at IS NULL AND r.approved_at IS NULL AND r.approval_receipt_sha256 IS NULL
   AND r.provider_alias_observed_at IS NULL
   AND r.activation_dispatch->'pre_switch_timeout_verdict' @> pg_catalog.jsonb_build_object(
    'owner_id',p_owner_id,'shift_id',p_shift_id,'request_id',r.request_id,'release_sha',r.release_sha,
    'proposal_fingerprint',r.proposal_fingerprint,'attempt_expired_at',r.expires_at,
    'original_work_id',p_original_work_id,'source_ref',p_source_ref);
  IF FOUND AND coalesce(proof @> '{"schema":"reality-benchmark-pre-switch-timeout-verdict-v1","verdict":"ABORTED_BEFORE_SWITCH","historical_switch_effect":"NOT_REACHED","old_attempt_actionability":"EXPIRED_AND_UNCLAIMED","preparation_storage_effect_known":false,"successor_requalification_required":true,"execution_authorized":false,"installation_authorized":false,"successor_authorized":false,"replay_authorized":false,"production_changed":false}'::jsonb,false)
   AND coalesce(unknown_outcome @> '{"schema":"reality-benchmark-activation-timeout-verifier-receipt-v1","verdict":"OUTCOME_UNKNOWN","historical_provider_effect_verified":false,"provider_nonexecution_verified":false,"execution_authorized":false,"replay_authorized":false}'::jsonb,false)
   AND coalesce(failure @> '{"schema":"reality-operational-provider-return-v1","activation_proven":false,"execution_authorized":false,"production_changed":false}'::jsonb,false)
   AND proof->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((proof-'receipt_sha256')::text,'UTF8')),'hex')
   AND unknown_outcome->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((unknown_outcome-'receipt_sha256')::text,'UTF8')),'hex')
   AND failure->>'evidence_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((failure-'evidence_sha256')::text,'UTF8')),'hex')
   AND proof->>'prior_unknown_receipt_sha256'=unknown_outcome->>'receipt_sha256'
   AND proof->>'failure_evidence_sha256'=failure->>'evidence_sha256'
   AND proof->>'response_sha256'=failure->>'response_sha256'
   AND unknown_outcome->>'failure_evidence_sha256'=failure->>'evidence_sha256'
   AND unknown_outcome->>'request_id'=v->>'request_id' AND failure->>'request_id'=v->>'request_id'
   AND demand @> pg_catalog.jsonb_build_object('schema','reality-recovery-qualification-demand-v1',
    'status','PENDING_FRESH_QUALIFICATION','prior_request_id',v->>'request_id','original_work_id',p_original_work_id,
    'owner_id',p_owner_id,'shift_id',p_shift_id,'source_ref',p_source_ref,
    'basis_receipt_sha256',proof->>'receipt_sha256','next_governed_action','REQUALIFY_DISTINCT_PREPARATION_ON_EXISTING_OBLIGATION',
    'qualification_only',true,'preparation_effect_unknown',true,'material_unknown_effect_reconciliation_required',true,
    'current_authority_check_required',true,'existing_obligation_budget_required',true,'successor_authorized',false,'replay_authorized',false)
   AND demand->>'receipt_sha256'=v->>'qualification_demand_sha256'
   AND demand->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((demand-'receipt_sha256')::text,'UTF8')),'hex')
  THEN v:=v||pg_catalog.jsonb_build_object('status','EXPIRED_SUCCESSOR_PRE_SWITCH_RECONCILED_PREPARATION_EFFECT_UNKNOWN',
   'next_governed_action',demand->>'next_governed_action','independent_pre_switch_receipt_sha256',proof->>'receipt_sha256',
   'worker_switch_nonoccurrence_verified',true,'preparation_storage_effect_known',false,
   'material_unknown_effect_reconciliation_required',true,'existing_obligation_budget_required',true,
   'provider_effect_absence_verified',false,'preparation_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'replay_authorized',false);
  END IF;
  -- The saved gate may be on the expired predecessor. It can refer to a
  -- different, newer packet. Never confuse the two or drop deduplication.
  SELECT count(*)::integer,pg_catalog.jsonb_agg(c.row_proof)->0 INTO successor_count,successor
  FROM (SELECT pg_catalog.jsonb_build_object('successor_request_id',z.request_id,
    'successor_state',z.state,'successor_release_sha',z.release_sha,
    'successor_provider_alias_observed',z.provider_alias_observed_at IS NOT NULL,
    'successor_continuity_lineage_verified',CASE
     WHEN z.runtime_scope->>'continuity_root_id' IS DISTINCT FROM p_root::text
      OR coalesce(z.runtime_scope->>'continuity_head_sha256','')!~'^sha256:[a-f0-9]{64}$'
      OR coalesce(z.runtime_scope->>'continuity_revision','')!~'^[1-9][0-9]{0,14}$' THEN false
     WHEN (z.runtime_scope->>'continuity_revision')::bigint=p_revision
      THEN z.runtime_scope->>'continuity_head_sha256'=p_head
     WHEN (z.runtime_scope->>'continuity_revision')::bigint<p_revision THEN false
     -- A newer revision is not itself ancestry. Reuse the bounded release
     -- verifier on an observed claim anchored to the exact predecessor head.
     ELSE EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 base
      WHERE base.owner_id=a.owner_id AND base.shift_id=a.shift_id AND base.scheduled_alias=a.scheduled_alias
       AND base.state='CLAIMED_ONCE' AND base.claim_id IS NOT NULL AND base.provider_alias_observed_at>=base.claimed_at
       AND base.provider_alias_observed_deployment_id=base.runtime_scope->>'target_deployment_id'
       AND base.runtime_scope @> pg_catalog.jsonb_build_object('original_work_id',p_original_work_id,'source_ref',p_source_ref,
        'continuity_root_id',p_root,'continuity_head_sha256',p_head,'continuity_revision',p_revision)
       AND reality_internal.read_final_loop_bounded_release_chain_v1(base.claim_id,
        z.runtime_scope->>'continuity_head_sha256',(z.runtime_scope->>'continuity_revision')::bigint) IS NOT NULL)
    END) row_proof
   FROM reality_internal.governed_worker_release_approvals_v1 a
   JOIN reality_internal.governed_worker_release_approvals_v1 z ON z.owner_id=a.owner_id AND z.shift_id=a.shift_id
    AND z.scheduled_alias=a.scheduled_alias AND z.request_id<>a.request_id AND z.prepared_at>=a.prepared_at
    AND z.runtime_scope->>'original_work_id'=p_original_work_id AND z.runtime_scope->>'source_ref'=p_source_ref
    AND (z.state='CLAIMED_ONCE' OR (z.state='PREPARED' AND z.expires_at>pg_catalog.statement_timestamp()))
   WHERE a.request_id::text=v->>'request_id' AND a.owner_id=p_owner_id AND a.shift_id=p_shift_id
   ORDER BY z.prepared_at DESC,z.request_id LIMIT 2)c;
  IF successor_count=1 THEN
   v:=v||successor||CASE WHEN successor->>'successor_continuity_lineage_verified'='true'
    THEN pg_catalog.jsonb_build_object('status','FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE',
     'next_governed_action','RECONCILE_EXACT_EXISTING_SUCCESSOR_WITHOUT_REPLAY')
    ELSE pg_catalog.jsonb_build_object('status','EXISTING_SUCCESSOR_CAUSAL_LINEAGE_UNVERIFIED_NO_DISPATCH',
     'next_governed_action','RECONCILE_EXISTING_SUCCESSOR_IDENTITY_WITHOUT_REPLAY')
   END;
  ELSIF successor_count>1 THEN
   v:=v||pg_catalog.jsonb_build_object('status','AMBIGUOUS_FRESH_RECOVERY_SUCCESSOR_NO_DISPATCH',
    'next_governed_action','RECONCILE_EXISTING_SUCCESSOR_IDENTITY_WITHOUT_REPLAY');
  END IF;
 END IF;
 RETURN v||pg_catalog.jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,$to$);
 IF pg_catalog.strpos(body,'INDEPENDENTLY_RECONCILE_EXACT_EXPIRED_SUCCESSOR')=0
  OR pg_catalog.strpos(body,'pg_catalog.bool_and(x.expired_preparation)')=0
 THEN RAISE EXCEPTION 'FRESH_RECOVERY_DIRECTION_PATCH_INCOMPLETE';END IF;
 EXECUTE body;
END $patch$;
