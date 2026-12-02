-- Pure deterministic encoding of the existing Learning Chain record. This
-- runs only inside the existing canonical settlement writers and readback.
-- The experience digest (rather than the containing event hash) avoids a
-- circular hash. No extra event, ledger, claim, permission or policy mutation.
CREATE OR REPLACE FUNCTION reality_internal.build_verified_settlement_learning_v1(
 e jsonb, event_id uuid, root_id uuid, worldline_id uuid, prior_lineage text)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path TO '' AS $learning$
DECLARE refs jsonb; outcome jsonb; delta jsonb; experience_hash text;
BEGIN
 IF e->>'schema' IS DISTINCT FROM 'reality-final-loop-verified-experience-v1'
 OR e->>'verification_status' IS DISTINCT FROM 'VERIFIED'
 OR e->>'observation' IS DISTINCT FROM 'ORIGINAL_INDEPENDENTLY_SETTLED'
 OR e->>'policy_mutation_authorized' IS DISTINCT FROM 'false'
 OR e->>'execution_authorized' IS DISTINCT FROM 'false'
 OR e->>'capability_improvement_measured' IS DISTINCT FROM 'false'
 OR e->>'production_changed' IS DISTINCT FROM 'false'
 OR e->>'original_work_id' !~ '^work:[a-f0-9]{32}$'
 OR event_id IS NULL OR root_id IS NULL OR worldline_id IS NULL
 OR COALESCE(prior_lineage,'') !~ '^[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'LEARNING_REQUIRES_CANONICAL_VERIFIED_EXPERIENCE';
 END IF;
 experience_hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(e),'UTF8')),'hex');
 refs:=pg_catalog.jsonb_build_array(e->>'source_ref','universe-event:'||event_id::text,
  'universe-event:'||(e->>'source_outcome_event_id'),
  'independent-settlement:'||(e->>'parent_settlement_receipt_id'),experience_hash,'sha256:'||prior_lineage);
 outcome:=pg_catalog.jsonb_build_object(
  'chain_version','0.1.1','kind','VERIFIED_OUTCOME','outcome_id',e->>'source_outcome_event_id',
  'execution_receipt_hash',NULL,'verification_basis','CANONICAL_INDEPENDENT_SETTLEMENT_EXPERIENCE',
  'settlement_experience_content_sha256',experience_hash,'settlement_return_event_id',event_id,
  'target_observation_id',e->>'source_outcome_event_id','independent_verification_id',e->>'parent_settlement_receipt_id',
  'verification_result','VERIFIED_INDEPENDENT_SETTLEMENT','evidence_references',refs,
  'prior_state_id','sha256:'||prior_lineage,'prior_state_kind','CANONICAL_CONTINUITY_LEDGER_HEAD_NOT_MODEL_STATE',
  'world_id',e->>'shift_id','world_id_kind','SIGNED_SHIFT_SCOPE','continuity_root_id',root_id,'worldline_id',worldline_id);
 outcome:=outcome||pg_catalog.jsonb_build_object('outcome_hash',pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(outcome),'UTF8')),'hex'));
 delta:=pg_catalog.jsonb_build_object('chain_version','0.1.1','kind','LEARNING_DELTA',
  'learning_delta_id','learning-delta:'||event_id::text,'source_outcome_id',outcome->>'outcome_id',
  'source_outcome_hash',outcome->>'outcome_hash','prior_state_id',outcome->>'prior_state_id',
  'world_id',outcome->>'world_id','continuity_root_id',root_id,'worldline_id',worldline_id,
  'changed_claims',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
    'kind','VERIFIED_ORIGINAL_SETTLEMENT','original_work_id',e->>'original_work_id','source_ref',e->>'source_ref',
    'source_outcome_event_id',e->>'source_outcome_event_id','disposition','DO_NOT_REPLAY_SETTLED_ORIGINAL')),
  'capability_effects','[]'::jsonb,'falsification_results','[]'::jsonb,'evidence_references',refs,'prior_learning_hash',NULL);
 delta:=delta||pg_catalog.jsonb_build_object('learning_delta_hash',pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(delta),'UTF8')),'hex'));
 RETURN pg_catalog.jsonb_build_object('verified_outcome',outcome,'learning_delta',delta);
END $learning$;
REVOKE ALL ON FUNCTION reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text) TO service_role;

-- Replace the existing same-owner outcome reader only after the atomic return release.
-- Historical returns lacking an experience payload stay historical; no backfill or new authority.
CREATE OR REPLACE FUNCTION public.reality_read_owner_final_loop_parent_outcomes_v1(
 p_owner_id uuid,p_shift_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE d record;v jsonb;v_entries jsonb:='[]'::jsonb;
 v_verified integer:=0;v_count integer:=0;v_done boolean;v_experience jsonb;v_anchor jsonb;
BEGIN
 IF current_user<>'service_role' OR p_owner_id IS NULL OR
  p_shift_id IS NULL THEN
  RAISE EXCEPTION 'FINAL_LOOP_OWNER_OUTCOMES_SERVICE_ONLY';END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
  WHERE s.shift_id=p_shift_id AND s.owner_id=p_owner_id
   AND s.authorized_at IS NOT NULL) THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','FINAL_LOOP_OWNER_SHIFT_OUTCOME_SCOPE_UNVERIFIED',
   'read_only',true,'owner_scope_verified',false,
   'outcomes','[]'::jsonb,'verified_parent_count',0);
 END IF;
 FOR d IN SELECT p.* FROM reality_internal.final_loop_parent_deliveries_v1 p
  WHERE p.owner_id=p_owner_id AND p.shift_id=p_shift_id
  ORDER BY p.prepared_at,p.delivery_id LIMIT 16 LOOP
  v:=public.reality_read_final_loop_parent_settlement_v1(
    p_owner_id,d.parent_original_work_id);
  v_done:=v->>'status'=
    'FINAL_LOOP_PARENT_AND_UNIVERSE_INDEPENDENT_READBACK_SETTLED' AND
   v->>'independent_database_readback'='true' AND
   v->>'original_job_completed'='true' AND
   v->>'universe_reconciled'='true';
  v_experience:=NULL;v_anchor:=NULL;
  IF v_done THEN
   SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(e.payload->'verified_experience')->0 ELSE NULL END,
    CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'schema','reality-verified-experience-anchor-v1',
      'owner_id',p_owner_id,'shift_id',p_shift_id,
      'original_work_id',e.payload->>'original_work_id','source_ref',e.payload->>'source_ref',
      'source_outcome_event_id',e.payload#>>'{verified_experience,source_outcome_event_id}',
      'parent_settlement_receipt_id',e.payload#>>'{verified_experience,parent_settlement_receipt_id}',
      'independent_verifier_worker_run_id',e.payload#>>'{verified_experience,independent_verifier_worker_run_id}',
      'return_event_id',e.event_id,'parent_event_id',e.parent_event_id,
      'continuity_root_id',e.continuity_root_id,'worldline_id',e.worldline_id,
      'content_sha256','sha256:'||e.content_hash,'lineage_sha256','sha256:'||e.lineage_hash,
      'prior_lineage_sha256','sha256:'||prior.lineage_hash,
      'stored_learning',CASE WHEN e.payload->'learning_chain' IS NOT NULL THEN CASE WHEN e.payload->'learning_chain'=reality_internal.build_verified_settlement_learning_v1(
        e.payload->'verified_experience',e.event_id,e.continuity_root_id,e.worldline_id,prior.lineage_hash)
        THEN e.payload->'learning_chain' ELSE NULL END ELSE NULL END,
      'assertion_time',pg_catalog.to_char(e.assertion_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
      'effective_time',pg_catalog.to_char(e.effective_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
      'read_only',true,'execution_authorized',false,'policy_mutation_authorized',false))->0 ELSE NULL END
    INTO v_experience,v_anchor
    FROM public.universe_events e
    JOIN public.universe_events prior ON prior.event_id=e.parent_event_id
     AND prior.continuity_root_id=e.continuity_root_id AND prior.worldline_id=e.worldline_id
     AND prior.lineage_hash~'^[a-f0-9]{64}$'
     AND e.provenance#>>'{continuity_spine,prior_lineage_hash}'=prior.lineage_hash
    WHERE e.lineage_hash~'^[a-f0-9]{64}$' AND e.event_kind='OUTCOME' AND e.entity_type='reality_final_loop_verified_cross_worldline_return_v1'
     AND e.epistemic_status='VERIFIED'
     AND e.payload->>'owner_id'=p_owner_id::text AND e.payload->>'shift_id'=p_shift_id::text
     AND e.payload->>'original_work_id'=d.parent_original_work_id AND e.payload->>'source_ref'=d.source_ref
     AND e.payload->>'delivery_id'=d.delivery_id::text
     AND e.payload->>'source_universe_outcome_event_id'=d.universe_outcome_event_id::text
     AND e.payload->>'independent_parent_settlement_receipt_id'=d.original_settlement_receipt_id::text
     AND e.payload->>'independent_verifier_worker_run_id'=d.independent_verifier_worker_run_id::text
     AND e.payload->>'independent_outcome_verified'='true' AND e.payload->>'new_authority_granted'='false'
     AND e.payload->>'production_changed'='false'
     AND e.payload->'verified_experience' = pg_catalog.jsonb_build_object(
       'schema','reality-final-loop-verified-experience-v1',
       'owner_id',p_owner_id,'shift_id',p_shift_id,
       'original_work_id',d.parent_original_work_id,'source_ref',d.source_ref,
       'source_outcome_event_id',d.universe_outcome_event_id,
       'parent_settlement_receipt_id',d.original_settlement_receipt_id,
       'independent_verifier_worker_run_id',d.independent_verifier_worker_run_id,
       'observation','ORIGINAL_INDEPENDENTLY_SETTLED',
       'verification_status','VERIFIED','result','SUCCESS','expected',true,
       'policy_mutation_authorized',false,'capability_improvement_measured',false,
       'execution_authorized',false,'production_changed',false)
     AND d.independent_verifier_worker_run_id IS DISTINCT FROM d.publisher_worker_run_id
     AND e.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
       public.reality_continuity_canonical_json_v1(e.payload),'UTF8')),'hex');
  END IF;
  v_count:=v_count+1;
  IF v_done THEN v_verified:=v_verified+1;END IF;
  v_entries:=v_entries||pg_catalog.jsonb_build_array(
   pg_catalog.jsonb_build_object(
    'original_work_id',d.parent_original_work_id,
    'source_ref',d.source_ref,
    'source_manifest_sha256',d.source_manifest_sha256,
    'status',CASE WHEN v_done
     THEN 'INDEPENDENTLY_SETTLED_UNIVERSE_PAST'
     ELSE 'PARENT_DELIVERY_UNFINISHED_PRESENT' END,
    'delivery_phase',d.status,
    'verified_experience',v_experience,'verified_experience_anchor',v_anchor,
    'original_job_completed',v_done,
    'independent_universe_verified',v_done,
    'verified_provider_comment_url',
      CASE WHEN v_done THEN v->>'verified_provider_comment_url'
       ELSE null END,
    'verified_universe_outcome_event_id',
      CASE WHEN v_done THEN v->>'verified_universe_outcome_event_id'
       ELSE null END,
    'parent_settlement_receipt_id',
      CASE WHEN v_done THEN v->>'parent_settlement_receipt_id'
       ELSE null END));
 END LOOP;
 -- Same owner outcome readback, not a second learning store.
 IF pg_catalog.to_regprocedure('reality_internal.read_provider_neutral_original_settlement_v1(uuid,uuid,text)') IS NOT NULL THEN
  FOR d IN SELECT DISTINCT r.source_ref FROM reality_internal.shift_continuity_independent_reviews_v1 r
    WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.source_ref LIKE 'connector:%'
    AND r.provider_original_settlement IS NOT NULL ORDER BY r.source_ref LIMIT 8 LOOP
   v:=reality_internal.read_provider_neutral_original_settlement_v1(p_owner_id,p_shift_id,d.source_ref);
   IF v->>'status'='INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK' THEN
    v_anchor:=NULL;
    SELECT pg_catalog.jsonb_build_object(
      'schema','reality-verified-experience-anchor-v1',
      'owner_id',p_owner_id,'shift_id',p_shift_id,
      'original_work_id',e.payload->>'original_work_id','source_ref',e.payload->>'source_ref',
      'source_outcome_event_id',e.payload#>>'{verified_experience,source_outcome_event_id}',
      'parent_settlement_receipt_id',e.payload#>>'{verified_experience,parent_settlement_receipt_id}',
      'independent_verifier_worker_run_id',e.payload#>>'{verified_experience,independent_verifier_worker_run_id}',
      'return_event_id',e.event_id,'parent_event_id',e.parent_event_id,
      'continuity_root_id',e.continuity_root_id,'worldline_id',e.worldline_id,
      'content_sha256','sha256:'||e.content_hash,'lineage_sha256','sha256:'||e.lineage_hash,
      'prior_lineage_sha256','sha256:'||prior.lineage_hash,
      'stored_learning',CASE WHEN e.payload->'learning_chain' IS NOT NULL THEN CASE WHEN e.payload->'learning_chain'=reality_internal.build_verified_settlement_learning_v1(
        e.payload->'verified_experience',e.event_id,e.continuity_root_id,e.worldline_id,prior.lineage_hash)
        THEN e.payload->'learning_chain' ELSE NULL END ELSE NULL END,
      'assertion_time',pg_catalog.to_char(e.assertion_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
      'effective_time',pg_catalog.to_char(e.effective_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
      'read_only',true,'execution_authorized',false,'policy_mutation_authorized',false) INTO v_anchor
    FROM public.universe_events e JOIN public.universe_events prior ON prior.event_id=e.parent_event_id
     AND prior.continuity_root_id=e.continuity_root_id AND prior.worldline_id=e.worldline_id
     AND prior.lineage_hash~'^[a-f0-9]{64}$'
     AND e.provenance#>>'{continuity_spine,prior_lineage_hash}'=prior.lineage_hash
    WHERE e.event_id::text=v#>>'{receipt,universe_event_id}'
     AND e.epistemic_status='VERIFIED' AND e.event_kind='OUTCOME'
     AND e.entity_type='reality_provider_neutral_original_outcome_v1'
     AND e.continuity_root_id::text=v#>>'{receipt,continuity_root_id}'
     AND e.payload->>'owner_id'=p_owner_id::text AND e.payload->>'shift_id'=p_shift_id::text
     AND e.payload->>'source_ref'=d.source_ref
     AND e.payload->>'original_work_id'=v#>>'{receipt,original_work_id}'
     AND e.payload->'verified_experience'=v->'verified_experience'
     AND e.payload#>>'{verified_experience,parent_settlement_receipt_id}'=v#>>'{receipt,receipt_id}'
     AND e.payload#>>'{verified_experience,independent_verifier_worker_run_id}'=v#>>'{receipt,independent_verifier_worker_run_id}'
     AND 'sha256:'||e.lineage_hash=v->>'return_head_sha256'
     AND e.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
       public.reality_continuity_canonical_json_v1(e.payload),'UTF8')),'hex');
    v_count:=v_count+1;v_verified:=v_verified+1;
    v_entries:=v_entries||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'original_work_id',v#>>'{receipt,original_work_id}','source_ref',d.source_ref,
      'source_proof_sha256',v#>>'{receipt,source_proof_sha256}','provider_settlement_sha256',v->>'receipt_sha256',
      'status','INDEPENDENTLY_SETTLED_UNIVERSE_PAST','delivery_phase','SETTLED',
      'verified_experience',v->'verified_experience','verified_experience_anchor',v_anchor,'original_job_completed',true,'independent_universe_verified',true,
      'verified_provider_comment_url',NULL,'verified_universe_outcome_event_id',v#>>'{receipt,universe_event_id}',
      'parent_settlement_receipt_id',v#>>'{receipt,receipt_id}'));
   END IF;
  END LOOP;
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_OWNER_PARENT_OUTCOMES_READ_ONLY',
  'owner_id',p_owner_id,'shift_id',p_shift_id,
  'read_only',true,'owner_scope_verified',true,
  'outcomes',v_entries,'parent_delivery_count',v_count,
  'verified_parent_count',v_verified,
  'unfinished_parent_count',v_count-v_verified,
  'execution_authorized',false,'shift_completed_by_read',false);
END $fn$;
REVOKE ALL ON FUNCTION
 public.reality_read_owner_final_loop_parent_outcomes_v1(uuid,uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION
 public.reality_read_owner_final_loop_parent_outcomes_v1(uuid,uuid)
 TO service_role;
