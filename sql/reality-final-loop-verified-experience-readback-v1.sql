-- Replace the existing same-owner outcome reader only after the atomic return release.
-- Historical returns lacking an experience payload stay historical; no backfill or new authority.
CREATE OR REPLACE FUNCTION public.reality_read_owner_final_loop_parent_outcomes_v1(
 p_owner_id uuid,p_shift_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE d record;v jsonb;v_entries jsonb:='[]'::jsonb;
 v_verified integer:=0;v_count integer:=0;v_done boolean;v_experience jsonb;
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
  v_experience:=NULL;
  IF v_done THEN
   SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(e.payload->'verified_experience')->0 ELSE NULL END
    INTO v_experience
    FROM public.universe_events e
    WHERE e.event_kind='OUTCOME' AND e.entity_type='reality_final_loop_verified_cross_worldline_return_v1'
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
    'verified_experience',v_experience,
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
    v_count:=v_count+1;v_verified:=v_verified+1;
    v_entries:=v_entries||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'original_work_id',v#>>'{receipt,original_work_id}','source_ref',d.source_ref,
      'source_proof_sha256',v#>>'{receipt,source_proof_sha256}','provider_settlement_sha256',v->>'receipt_sha256',
      'status','INDEPENDENTLY_SETTLED_UNIVERSE_PAST','delivery_phase','SETTLED',
      'verified_experience',v->'verified_experience','original_job_completed',true,'independent_universe_verified',true,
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
