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
 IF current_user NOT IN ('service_role','postgres') OR p_owner_id IS NULL OR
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
 -- Exact engineering settlement has its own typed source event and
 -- independently verified receipt. It is not a PR review comment.
 IF pg_catalog.to_regprocedure('reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text)') IS NOT NULL THEN
  FOR d IN SELECT f.original_work_id,f.source_ref
   FROM reality_internal.governed_original_independent_final_receipts_v1 f
   WHERE f.owner_id=p_owner_id AND f.shift_id=p_shift_id AND f.outcome='SUCCEEDED'
    AND NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_entries) prior
     WHERE prior->>'original_work_id'=f.original_work_id)
   ORDER BY f.recorded_at,f.receipt_id LIMIT 16
  LOOP
   EXIT WHEN v_count>=16;
   v:=reality_internal.read_exact_general_original_return_for_qualification_v1(p_owner_id,p_shift_id,d.original_work_id,d.source_ref);
   IF v->>'receipt_kind'='INDEPENDENT_GENERAL_ORIGINAL_FINAL_RECEIPT' THEN
    v_count:=v_count+1;v_verified:=v_verified+1;
    v_entries:=v_entries||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
     'original_work_id',d.original_work_id,'source_ref',d.source_ref,
     'source_proof_sha256',v->>'source_proof_sha256','general_settlement_sha256',v->>'final_receipt_sha256',
     'general_return_event_id',v->>'universe_return_event_id','status','INDEPENDENTLY_SETTLED_UNIVERSE_PAST',
     'delivery_phase','SETTLED','original_job_completed',true,'independent_universe_verified',true,
     'verified_provider_comment_url',NULL,'parent_settlement_receipt_id',v->>'final_receipt_id',
     'verified_universe_outcome_event_id',coalesce(v#>>'{verified_experience,source_outcome_event_id}',v->>'universe_return_event_id'),
     'verified_experience',v->'verified_experience','verified_experience_anchor',v->'verified_experience_anchor'));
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

-- One shared evidence-only projection for the existing scheduled qualifier.
-- Project a bounded causal finding from the existing frozen red/green and
-- independently verified installation ledgers. This is a source observation,
-- not a new ledger, a model diagnosis, or authority to reuse the correction.
CREATE OR REPLACE FUNCTION reality_internal.read_verified_recovery_learning_v1(
 p_owner uuid,p_shift uuid,p_jobs jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $recovery_learning$
DECLARE result jsonb;
BEGIN
 IF current_user NOT IN ('service_role','postgres') OR p_owner IS NULL OR p_shift IS NULL
  OR pg_catalog.jsonb_typeof(p_jobs) IS DISTINCT FROM 'array'
  OR pg_catalog.to_regclass('reality_internal.owner_signed_maintenance_install_decisions_v1') IS NULL
  OR pg_catalog.to_regclass('reality_internal.owner_maintenance_independent_case_ci_v1') IS NULL
  OR pg_catalog.to_regclass('reality_internal.owner_internal_maintenance_jobs_v1') IS NULL
 THEN RETURN '[]'::jsonb;END IF;
 SELECT coalesce(pg_catalog.jsonb_agg(x.lesson ORDER BY x.verified_at DESC,x.incident_id),'[]'::jsonb) INTO result
 FROM (
 SELECT m.incident_id,d.independently_verified_at verified_at,
  pg_catalog.jsonb_build_object(
   'kind','VERIFIED_FROZEN_CASE_CORRECTION',
   'owner_id',m.owner_id,'shift_id',m.claimed_shift_id,'origin_incident_id',m.incident_id,
   'original_work_id',m.original_customer_work_id,'source_ref',m.source_ref,
   'historical_failure_kind',ci.historical_failure_kind,
   'failure_baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256,
   'independent_review_receipt_sha256',m.independent_review_receipt_sha256,
   'source_epoch_receipt_sha256',ci.source_epoch_receipt_sha256,
   'case_specific_ci_receipt_sha256',ci.case_specific_ci_receipt_sha256,
   'frozen_test_blob_sha',ci.frozen_test_blob_sha,'signed_case_spec_blob_sha',ci.signed_case_spec_blob_sha,
   'corrected_release_sha',ci.corrected_release_sha,
   'installed_commit_sha',d.installed_commit_sha,'verified_source_blob_sha',d.candidate_source_blob_sha,
   'independent_postinstall_receipt_sha256',d.independent_postinstall_receipt_sha256,
   'independent_ci_run_id',d.independent_ci_run_id,'independent_vercel_check_id',d.independent_vercel_check_id,
   'verified_at',d.independently_verified_at,
   'causal_scope','EXACT_FROZEN_FAILURE_REPRODUCED_AND_CORRECTED',
   'disposition','CONSIDER_VERIFIED_CORRECTION_REQUALIFY_CURRENT_CAUSE_NO_REPLAY',
   'root_cause_generalized',false,'current_applicability_verified',false,
   'original_job_completed',false,'execution_authorized',false,'replay_authorized',false,
   'installation_authorized',false,'policy_mutation_authorized',false,'production_changed',false) lesson
 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
 JOIN reality_internal.owner_maintenance_independent_case_ci_v1 ci
  ON ci.maintenance_id=m.incident_id AND ci.owner_id=m.owner_id AND ci.shift_id=m.claimed_shift_id
   AND ci.source_ref=m.source_ref AND ci.case_specific_ci_receipt_sha256=m.independent_frozen_test_receipt_sha256
 JOIN reality_internal.owner_signed_maintenance_install_decisions_v1 d
  ON d.maintenance_id=m.incident_id AND d.owner_id=m.owner_id AND d.shift_id=m.claimed_shift_id
   AND d.approval_receipt_sha256=m.exact_install_approval_receipt_sha256
   AND d.independent_postinstall_receipt_sha256=m.repaired_capability_receipt_sha256
 WHERE m.owner_id=p_owner AND m.claimed_shift_id=p_shift AND m.phase='INTERNAL_REPAIR_VERIFIED_CLOSED'
  AND m.original_customer_work_id~'^work:[a-f0-9]{32}$'
  AND m.failure_baseline_kind=ci.historical_failure_kind
  AND m.independent_failure_baseline_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND m.independent_review_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND m.original_job_completed=false AND m.production_changed=false
  AND ci.source_epoch_frozen_red_verified AND ci.code_correction_green_verified
  AND NOT ci.original_customer_job_completed AND NOT ci.artifact_installation_authorized AND NOT ci.production_changed
  AND ci.independently_reviewing_worker_run_id IS NOT NULL AND ci.reviewed_at IS NOT NULL
  AND d.state='VERIFIED' AND d.installed_at>=ci.reviewed_at AND d.independently_verified_at>=d.installed_at
  AND d.independently_verified_at<=pg_catalog.clock_timestamp()
  AND d.installed_commit_sha~'^[a-f0-9]{40}$' AND d.candidate_source_blob_sha~'^[a-f0-9]{40}$'
  AND d.independent_ci_run_id>=10000 AND d.independent_vercel_check_id>=10000
  AND ci.case_specific_ci_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   ci.owner_id::text||'|'||ci.shift_id::text||'|'||ci.maintenance_id::text||'|'||ci.source_ref||'|'||
   ci.signed_repair_handoff_receipt_sha256||'|'||ci.source_epoch_receipt_sha256||'|'||ci.historical_failure_kind||'|'||
   ci.corrected_release_sha||'|'||ci.github_run_id::text||'|'||ci.github_job_id::text||'|'||ci.github_artifact_id::text||'|'||
   ci.github_artifact_digest||'|'||ci.frozen_test_blob_sha||'|'||ci.signed_case_spec_blob_sha||'|'||
   ci.signed_trigger_blob_sha||'|'||ci.independent_runner_blob_sha||'|EXACT_FROZEN_SOURCE_RED_GREEN_INDEPENDENTLY_RECHECKED','UTF8')),'hex')
  AND d.independent_postinstall_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   'independent-signed-maintenance-postinstall-v1|'||m.incident_id::text||'|'||d.shift_id::text||'|'||
   d.approval_receipt_sha256||'|'||d.target_review_receipt_sha256||'|'||ci.case_specific_ci_receipt_sha256||'|'||
   d.installed_commit_sha||'|'||d.candidate_source_blob_sha||'|'||d.independent_ci_run_id::text||'|'||d.independent_vercel_check_id::text,'UTF8')),'hex')
  AND (SELECT count(*) FROM pg_catalog.jsonb_array_elements(p_jobs) j
   WHERE j->>'original_work_id'=m.original_customer_work_id AND j->>'source_ref'=m.source_ref
    AND j->>'independent_source_proof_verified'='true')=1
 ORDER BY d.independently_verified_at DESC,m.incident_id LIMIT 8
 ) x;
 RETURN result;
END $recovery_learning$;
REVOKE ALL ON FUNCTION reality_internal.read_verified_recovery_learning_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_verified_recovery_learning_v1(uuid,uuid,jsonb) TO service_role;

-- A learning record is usable only if the original is independently settled,
-- its exact persisted delta was reconstructed by the existing outcome reader,
-- and the return is on the current owner/shift Continuity ancestry. Missing
-- records are not manufactured; no caller supplies a learning assertion.
CREATE OR REPLACE FUNCTION reality_internal.read_current_qualification_learning_v1(
 p_owner uuid,p_shift uuid,p_root uuid,p_head text,p_revision bigint)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $qualification$
DECLARE v jsonb; o jsonb; r jsonb; recovery_learning jsonb; current_root uuid; current_head text; current_revision bigint;
BEGIN
 IF current_user NOT IN ('service_role','postgres') OR p_owner IS NULL OR p_shift IS NULL
 THEN RETURN NULL; END IF;
 v:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift);
 IF v->>'status' IS DISTINCT FROM 'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
 OR v->>'owner_id' IS DISTINCT FROM p_owner::text OR v->>'shift_id' IS DISTINCT FROM p_shift::text
 OR v->>'read_only' IS DISTINCT FROM 'true'
 OR v->>'execution_authorized' IS DISTINCT FROM 'false'
 OR v->>'production_changed' IS DISTINCT FROM 'false'
 OR v->>'independent_owner_scope_verified' IS DISTINCT FROM 'true'
 OR coalesce(v->>'continuity_root_id','') !~ '^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
 OR coalesce(v->>'continuity_head_sha256','') !~ '^sha256:[a-f0-9]{64}$'
 OR coalesce(v->>'revision','') !~ '^[1-9][0-9]{0,14}$'
 OR pg_catalog.jsonb_typeof(v->'jobs') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 current_root:=(v->>'continuity_root_id')::uuid;current_head:=v->>'continuity_head_sha256';
 current_revision:=(v->>'revision')::bigint;
 IF (p_root IS NOT NULL OR p_head IS NOT NULL OR p_revision IS NOT NULL)
 AND (p_root IS DISTINCT FROM current_root OR p_head IS DISTINCT FROM current_head OR p_revision IS DISTINCT FROM current_revision)
 THEN RETURN NULL;END IF;
 o:=public.reality_read_owner_final_loop_parent_outcomes_v1(p_owner,p_shift);
 IF o->>'status' IS DISTINCT FROM 'FINAL_LOOP_OWNER_PARENT_OUTCOMES_READ_ONLY'
 OR o->>'owner_scope_verified' IS DISTINCT FROM 'true' OR o->>'owner_id' IS DISTINCT FROM p_owner::text
 OR o->>'shift_id' IS DISTINCT FROM p_shift::text OR o->>'execution_authorized' IS DISTINCT FROM 'false'
 OR pg_catalog.jsonb_typeof(o->'outcomes') IS DISTINCT FROM 'array' THEN RETURN NULL;END IF;
 -- A disconnected or forked return with a plausible digest is not Past.
 -- Bound ancestry traversal and require exact existing parent links.
 WITH RECURSIVE ancestry AS (
  SELECT e.event_id,e.parent_event_id,e.worldline_id,e.lineage_hash,e.provenance,ARRAY[e.event_id] path
  FROM public.universe_events e
  WHERE e.continuity_root_id=current_root AND 'sha256:'||e.lineage_hash=current_head
   AND e.payload->>'owner_id'=p_owner::text AND e.payload->>'shift_id'=p_shift::text
  UNION ALL
  SELECT e.event_id,e.parent_event_id,e.worldline_id,e.lineage_hash,e.provenance,a.path||e.event_id
  FROM ancestry a JOIN public.universe_events e ON e.event_id=a.parent_event_id
   AND e.continuity_root_id=current_root AND e.worldline_id=a.worldline_id
   AND e.lineage_hash=a.provenance#>>'{continuity_spine,prior_lineage_hash}'
   AND e.payload->>'owner_id'=p_owner::text AND e.payload->>'shift_id'=p_shift::text
  WHERE NOT e.event_id=ANY(a.path) AND pg_catalog.cardinality(a.path)<1024
 ), verified AS (
  SELECT x.value AS item,a.event_id
  FROM pg_catalog.jsonb_array_elements(o->'outcomes') x(value)
  JOIN ancestry a ON a.event_id::text=x.value#>>'{verified_experience_anchor,return_event_id}'
  WHERE x.value->>'original_job_completed'='true' AND x.value->>'independent_universe_verified'='true'
   AND x.value#>>'{verified_experience_anchor,continuity_root_id}'=current_root::text
   AND x.value#>>'{verified_experience_anchor,lineage_sha256}'='sha256:'||a.lineage_hash
   AND x.value#>>'{verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}'~'^[a-f0-9]{64}$'
   AND x.value#>>'{verified_experience_anchor,stored_learning,learning_delta,changed_claims,0,disposition}'='DO_NOT_REPLAY_SETTLED_ORIGINAL'
   AND x.value#>>'{verified_experience_anchor,stored_learning,learning_delta,changed_claims,0,original_work_id}'=x.value->>'original_work_id'
   AND x.value#>>'{verified_experience_anchor,stored_learning,learning_delta,changed_claims,0,source_ref}'=x.value->>'source_ref'
   AND (SELECT count(*) FROM pg_catalog.jsonb_array_elements(v->'jobs') j
    WHERE j->>'original_work_id'=x.value->>'original_work_id' AND j->>'source_ref'=x.value->>'source_ref'
     AND j->>'independent_source_proof_verified'='true')=1
 ), unique_returns AS (
  SELECT item,event_id FROM verified q
  WHERE (SELECT count(*) FROM verified z WHERE z.item->>'original_work_id'=q.item->>'original_work_id')=1
 )
 SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'original_work_id',item->>'original_work_id','source_ref',item->>'source_ref',
  'return_event_id',event_id,'independent_settlement_receipt_id',item->>'parent_settlement_receipt_id',
  'learning_delta_hash',item#>>'{verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}',
  'disposition','DO_NOT_REPLAY_SETTLED_ORIGINAL') ORDER BY event_id),'[]'::jsonb) INTO r FROM unique_returns;
 recovery_learning:=reality_internal.read_verified_recovery_learning_v1(p_owner,p_shift,v->'jobs');
 IF r='[]'::jsonb AND recovery_learning='[]'::jsonb THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('status','VERIFIED_SETTLEMENT_LEARNING_INPUT_READ_ONLY',
  'owner_id',p_owner,'shift_id',p_shift,'continuity_root_id',current_root,
  'continuity_head_sha256',current_head,'continuity_revision',current_revision,'verified_learning',r,
  'verified_recovery_learning',recovery_learning,
  'execution_authorized',false,'policy_mutation_authorized',false,'capability_improvement_measured',false);
END $qualification$;
REVOKE ALL ON FUNCTION reality_internal.read_current_qualification_learning_v1(uuid,uuid,uuid,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_current_qualification_learning_v1(uuid,uuid,uuid,text,bigint) TO service_role;
