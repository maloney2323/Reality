BEGIN;
DO $guard$
BEGIN
 IF current_user <> 'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR EXISTS (SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1
            WHERE revoked_at IS NULL AND expires_at > clock_timestamp())
 THEN RAISE EXCEPTION 'PASSIVE_ISOLATE_ONLY'; END IF;
END $guard$;

-- An optional exact source candidate, not permission. Contents never pass
-- through this table or the owner review. Empty means no eligible context.
ALTER TABLE reality_internal.isolate_work_backlog_batch_binding_v1
 ADD COLUMN context_candidates jsonb NOT NULL DEFAULT '[]'::jsonb
 CHECK (jsonb_typeof(context_candidates)='array' AND jsonb_array_length(context_candidates)<=4);
ALTER TABLE reality_internal.isolate_work_backlog_batch_consent_v1
 ADD COLUMN approved_context_candidates jsonb NOT NULL DEFAULT '[]'::jsonb
 CHECK (jsonb_typeof(approved_context_candidates)='array' AND jsonb_array_length(approved_context_candidates)<=4);

-- Read-only exact projection of an already persisted, independently verified
-- canonical settlement. The Work consent pins the entire locator. A canonical
-- settlement does not obtain an external outcome allowance or new authority.
CREATE FUNCTION reality_internal.project_work_canonical_settlement_candidate_v1(
 p_owner uuid,p_candidate jsonb,p_before timestamptz
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SET search_path='' AS $canonical$
DECLARE witness jsonb; match_count integer; selected jsonb; known timestamptz; source text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_before IS NULL OR p_before>clock_timestamp()
 OR jsonb_typeof(p_candidate) IS DISTINCT FROM 'object'
 OR (p_candidate - ARRAY['kind','shift','root','head','revision','return_event','settlement_receipt',
     'original_work','source_ref','receipt']) <> '{}'::jsonb
 OR p_candidate->>'kind' IS DISTINCT FROM 'VERIFIED_SETTLEMENT_LESSON'
 OR EXISTS (SELECT FROM unnest(ARRAY['shift','root','return_event','settlement_receipt']) k(key)
  WHERE coalesce(p_candidate->>k.key,'')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')
 OR coalesce(p_candidate->>'head','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_candidate->>'revision','')!~'^[1-9][0-9]{0,14}$'
 OR coalesce(p_candidate->>'receipt','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_candidate->>'original_work','')!~'^work:[a-f0-9]{32}$'
 OR coalesce(p_candidate->>'source_ref','')!~'^(https://github[.]com/maloney2323/Reality/pull/[1-9][0-9]{0,8}|connector:[a-z][a-z0-9_-]{2,63}:[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12})$'
 OR to_regprocedure('reality_internal.read_current_qualification_learning_v1(uuid,uuid,uuid,text,bigint)') IS NULL
 THEN RETURN NULL; END IF;
 source:=p_candidate->>'source_ref';
 -- This existing native reader checks independently settled originals,
 -- persisted delta reconstruction, and exact return membership in the
 -- current canonical owner/shift Continuity lineage.
 witness:=reality_internal.read_current_qualification_learning_v1(
  p_owner,(p_candidate->>'shift')::uuid,(p_candidate->>'root')::uuid,
  p_candidate->>'head',(p_candidate->>'revision')::bigint);
 IF witness->>'status' IS DISTINCT FROM 'VERIFIED_SETTLEMENT_LEARNING_INPUT_READ_ONLY'
 OR witness->>'owner_id' IS DISTINCT FROM p_owner::text
 OR witness->>'shift_id' IS DISTINCT FROM p_candidate->>'shift'
 OR witness->>'continuity_root_id' IS DISTINCT FROM p_candidate->>'root'
 OR witness->>'continuity_head_sha256' IS DISTINCT FROM p_candidate->>'head'
 OR witness->>'continuity_revision' IS DISTINCT FROM p_candidate->>'revision'
 OR witness->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR witness->'policy_mutation_authorized' IS DISTINCT FROM 'false'::jsonb
 OR witness->'capability_improvement_measured' IS DISTINCT FROM 'false'::jsonb
 OR jsonb_typeof(witness->'verified_learning') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 SELECT count(*)::integer, jsonb_agg(v.item)->0 INTO match_count,selected
 FROM jsonb_array_elements(witness->'verified_learning') v(item)
 WHERE v.item->>'original_work_id'=p_candidate->>'original_work'
 AND v.item->>'source_ref'=source
 AND v.item->>'return_event_id'=p_candidate->>'return_event'
 AND v.item->>'independent_settlement_receipt_id'=p_candidate->>'settlement_receipt'
 AND 'sha256:'||(v.item->>'learning_delta_hash')=p_candidate->>'receipt'
 AND v.item->>'disposition'='DO_NOT_REPLAY_SETTLED_ORIGINAL';
 IF match_count<>1 THEN RETURN NULL; END IF;
 -- Use actual ledger record/knowledge time as well as asserted time. No
 -- historical perspective benefits from a late-recorded effective event.
 SELECT greatest(e.created_at,e.assertion_time) INTO STRICT known
 FROM public.universe_events e
 WHERE e.event_id=(selected->>'return_event_id')::uuid
 AND e.continuity_root_id=(p_candidate->>'root')::uuid
 AND e.payload->>'owner_id'=p_owner::text
 AND e.payload->>'shift_id'=p_candidate->>'shift'
 AND e.payload->>'original_work_id'=p_candidate->>'original_work'
 AND e.payload->>'source_ref'=source
 AND e.event_kind='OUTCOME' AND e.epistemic_status='VERIFIED'
 AND e.created_at IS NOT NULL AND e.assertion_time IS NOT NULL;
 IF known>p_before THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('recorded_at',known,'statement',
  'An earlier outcome for '||source||' was independently settled. Applicability to the present case is unverified.');
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $canonical$;
REVOKE ALL ON FUNCTION reality_internal.project_work_canonical_settlement_candidate_v1(uuid,jsonb,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.validate_work_context_candidate_v1(
 p_owner uuid,p_candidate jsonb,p_before timestamptz
) RETURNS boolean LANGUAGE sql VOLATILE SET search_path='' AS $validate$
 SELECT CASE WHEN p_candidate->>'kind'='VERIFIED_SETTLEMENT_LESSON'
 THEN reality_internal.project_work_canonical_settlement_candidate_v1(p_owner,p_candidate,p_before) IS NOT NULL
 ELSE coalesce((
 SELECT (
   jsonb_typeof(p_candidate)='object' AND
   (p_candidate - ARRAY['kind','event','anchor','receipt','source_ref','scope_id','scope_revision','grant_activated_at'])='{}'::jsonb
   AND e.known_at<=p_before
   AND (s.scope_id::text,s.scope_revision,s.grant_activated_at::text)=
       (p_candidate->>'scope_id',p_candidate->>'scope_revision',p_candidate->>'grant_activated_at')
   AND s.expires_at>clock_timestamp()
   AND e.source_provider='reality-employee-work'
   AND p_candidate->>'receipt'~'^sha256:[0-9a-f]{64}$'
   AND CASE p_candidate->>'kind'
   WHEN 'HISTORICAL_JUDGMENT' THEN EXISTS (
    SELECT FROM reality_internal.external_universe_inquiry_v1 i WHERE i.event_id=e.event_id
     AND i.receipt->>'decision_receipt_sha256'=p_candidate->>'receipt'
     AND i.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
     AND (i.source_scope_id,i.source_scope_revision,i.grant_activated_at)=
         (s.scope_id,s.scope_revision,s.grant_activated_at)
     AND CASE WHEN pg_input_is_valid(i.receipt->>'recorded_at','timestamp with time zone')
              THEN (i.receipt->>'recorded_at')::timestamptz<=p_before ELSE false END
     AND i.receipt->>'experience_basis_sha256'='sha256:'||encode(sha256(convert_to(
       reality_internal.read_ppf_verified_experiences_v1(p_owner,e.known_at,s.scope_id,s.scope_revision,
        NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
     AND NOT EXISTS (SELECT FROM reality_internal.external_universe_verdict_reconsideration_v1 x
                       WHERE x.decision_event_id=e.event_id))
   WHEN 'VERIFIED_LESSON' THEN EXISTS (
    SELECT FROM reality_internal.external_universe_verified_readback_v1 v
     JOIN LATERAL (SELECT reality_internal.read_exact_external_outcome_allowance_v1(
       p_owner,e.event_id,e.evidence_receipt_sha256) AS a) a0 ON a0.a IS NOT NULL
    WHERE v.target_event_id=e.event_id AND v.recorded_at<=p_before
      AND v.external_observation->>'owner_id'=p_owner::text
      AND v.external_observation->>'receipt_sha256'=e.evidence_receipt_sha256
      AND v.verifier_readback->>'owner_id'=p_owner::text
      AND v.verifier_readback->>'target_observation_id'=e.event_id::text
      AND v.verifier_readback->>'target_receipt_sha256'=e.evidence_receipt_sha256
      AND v.verifier_readback->>'standing'='CURRENT_VERIFIED'
      AND v.verifier_readback->>'receipt_sha256'=p_candidate->>'receipt'
      AND v.verifier_readback->>'source_ref'=a0.a->>'source_ref'
      AND v.verifier_readback->>'target_claim_sha256'=a0.a->>'target_claim_sha256'
      AND EXISTS (SELECT FROM jsonb_array_elements(reality_internal.read_ppf_verified_experiences_v1(
        p_owner,p_before,s.scope_id,s.scope_revision,NULL,NULL,e.source_provider)) ok(item)
        WHERE ok.item#>>'{observation,observation_id}'=e.event_id::text
        AND ok.item#>>'{verification,receipt_sha256}'=p_candidate->>'receipt')
      AND NOT EXISTS (SELECT FROM reality_internal.external_outcome_verdict_correction_v1 x
                      WHERE x.owner_id=p_owner AND x.target_event_id=e.event_id))
   ELSE false END)
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) s ON true
 WHERE e.event_id=CASE WHEN pg_input_is_valid(p_candidate->>'event','uuid')
                    THEN (p_candidate->>'event')::uuid END
   AND e.owner_id=p_owner AND e.evidence_receipt_sha256=p_candidate->>'anchor'
   AND e.source_ref=p_candidate->>'source_ref'
   AND reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE
 ),false) END;
$validate$;
REVOKE ALL ON FUNCTION reality_internal.validate_work_context_candidate_v1(uuid,jsonb,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

-- Private readback for the existing funded PPF claim. Re-check both the
-- destination consent and the original scope; no fallback to another source.
CREATE FUNCTION reality_internal.read_work_approved_context_candidates_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_as_of timestamptz
) RETURNS jsonb LANGUAGE sql VOLATILE SET search_path='' AS $read$
 SELECT c.approved_context_candidates
 FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
 JOIN reality_internal.isolate_work_backlog_batch_binding_v1 b
   USING (owner_id,inventory_sha256,deployment_id,manifest_sha256,readiness_sha256)
 WHERE (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=
       (p_owner,p_inventory,p_deployment,p_approval)
   AND p_as_of<=clock_timestamp()
   AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
   AND b.revoked_at IS NULL AND b.expires_at>clock_timestamp()
   AND b.context_candidates=c.approved_context_candidates
   AND NOT EXISTS (SELECT FROM jsonb_array_elements(c.approved_context_candidates) x(v)
    WHERE NOT reality_internal.validate_work_context_candidate_v1(p_owner,x.v,least(p_as_of,c.approved_at)));
$read$;
REVOKE ALL ON FUNCTION reality_internal.read_work_approved_context_candidates_v1(uuid,text,text,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolate_work_batch_funded_consent_v1(p_owner uuid, p_deployment text, p_session text, p_action text, p_cap_cents integer, p_fingerprint text, p_capability_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v jsonb; a jsonb; recovery jsonb; output_policy jsonb; fp text; t timestamptz:=clock_timestamp(); deadline timestamptz; lease uuid;
 c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 old reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 b reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR coalesce(p_action,'') NOT IN ('prepare','approve') OR p_cap_cents IS NULL OR p_cap_cents NOT BETWEEN 1 AND 10000
 OR coalesce(p_capability_sha256,'')!~'^sha256:[a-f0-9]{64}$' OR (p_action='prepare' AND p_fingerprint IS NOT NULL)
 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 v:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'read',NULL);
 IF v->>'status'='BACKLOG_READ_ONLY_CONSENT_RECORDED' AND p_action='approve' THEN
  SELECT w0.* INTO old FROM reality_internal.isolate_work_batch_funded_v1 w0
  JOIN reality_internal.isolate_ppf_openai_trial_v1 l ON l.trial_id=w0.trial_id
  WHERE w0.owner_id=p_owner AND w0.deployment_id=p_deployment AND w0.approval_sha256=v->>'receipt'
   AND w0.review_sha256=p_fingerprint AND w0.cap_cents=p_cap_cents AND w0.capability_sha256=p_capability_sha256
   AND l.expires_at>t AND l.revoked_at IS NULL FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT expires_at INTO deadline FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE trial_id=old.trial_id;
  RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',old.cap_cents,'trial_id',old.trial_id,
   'approval_receipt_sha256',old.approval_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
 END IF;
 IF v->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_REVIEW_READY' THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND deployment_id=p_deployment AND inventory_sha256=v->>'inventory_sha256'
 AND revoked_at IS NULL AND bound_at<=t AND expires_at>t FOR SHARE NOWAIT;
 IF NOT FOUND OR v->'finding_count' IS DISTINCT FROM '128'::jsonb THEN RETURN NULL; END IF;
 recovery:=reality_internal.read_exact_signed_work_recovery_review_v1(p_owner,b.inventory_sha256,b.manifest_sha256);
 IF recovery IS NULL OR (recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' AND p_cap_cents<>100) THEN RETURN NULL; END IF;
 output_policy:=reality_internal.read_funded_work_output_policy_candidate_v1(
  p_owner,b.inventory_sha256,p_deployment,b.manifest_sha256,b.readiness_sha256,t);
 deadline:=least((v->>'binding_expires_at')::timestamptz,b.bound_at+interval '30 minutes');
 IF deadline IS NULL OR deadline<=t THEN RETURN NULL; END IF;
 fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('work-batch-funded-review-v1',
   p_owner,p_deployment,p_session,v->>'scope_fingerprint',b.inventory_sha256,b.manifest_sha256,v->'finding_count',
   extract(epoch FROM deadline),p_cap_cents,p_capability_sha256,'gpt-5.4-2026-03-05',
   'up-to-30-minutes','exact-work-universe-only','no-job-or-execution-authority')::text,'UTF8')),'hex');
 IF recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' THEN
  fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('signed-exact-work-recovery-review-v1',fp,
    recovery->>'identity_receipt_sha256',recovery->>'original_approval_sha256')::text,'UTF8')),'hex');
 END IF;
 IF output_policy IS NOT NULL THEN
  deadline:=least(deadline,(output_policy->>'expires_at')::timestamptz);
  IF deadline<=t THEN RETURN NULL; END IF;
  fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('funded-work-independent-output-policy-v1',
   fp,output_policy->>'receipt_sha256',output_policy->>'source_ref',extract(epoch FROM deadline))::text,'UTF8')),'hex');
 END IF;
 IF EXISTS(SELECT FROM jsonb_array_elements(b.context_candidates) x(v)
   WHERE NOT reality_internal.validate_work_context_candidate_v1(p_owner,x.v,t))
   OR (SELECT count(*) FROM jsonb_array_elements(b.context_candidates)) <>
      (SELECT count(DISTINCT x.v->>'receipt') FROM jsonb_array_elements(b.context_candidates) x(v))
 THEN RETURN NULL; END IF;
 fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array(
   'work-batch-optional-context-v1',fp,b.context_candidates)::text,'UTF8')),'hex');
 IF p_action='prepare' THEN RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_REVIEW_READY',
  'cap_cents',p_cap_cents,'cap_usd',p_cap_cents::numeric/100,'currency','USD','approval_fingerprint',fp,'expires_at',deadline,
  'finding_count',128,'optional_context',b.context_candidates,'work_output_policy_in_review',output_policy IS NOT NULL,'manifest_sha256',b.manifest_sha256,'inventory_sha256',b.inventory_sha256,'recovery',CASE WHEN recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' THEN recovery-'original_approval_sha256'-'identity_receipt_sha256' ELSE NULL END,'model_spend_authorized',false,'execution_authorized',false); END IF;
 IF p_fingerprint IS DISTINCT FROM fp THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('reality:existing-isolate-ppf-shared-budget-v1',0));
 BEGIN
  a:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'approve',v->>'scope_fingerprint');
  IF a->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_CONSENT_RECORDED' THEN RETURN NULL; END IF;
  SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=p_owner
   AND deployment_id=p_deployment AND approval_receipt_sha256=a->>'receipt' AND revoked_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE SQLSTATE 'P7001'; END IF;
  IF deadline>c.expires_at OR deadline<=t THEN RAISE SQLSTATE 'P7001'; END IF;
  lease:=gen_random_uuid();
  -- Write the exact owner-approved Work binding first so the trial guard can
  -- check it. Both records and their foreign key still commit atomically.
  SET CONSTRAINTS reality_internal.isolate_work_batch_funded_v1_trial_id_fkey DEFERRED;
  INSERT INTO reality_internal.isolate_work_batch_funded_v1 VALUES(p_owner,c.inventory_sha256,p_deployment,
   c.approval_receipt_sha256,fp,p_capability_sha256,lease,p_cap_cents,0);
  INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at)
  VALUES(lease,p_owner,p_deployment,p_capability_sha256,t,deadline);
  IF output_policy IS NOT NULL THEN
   IF reality_internal.read_funded_work_output_policy_candidate_v1(
    p_owner,c.inventory_sha256,p_deployment,c.manifest_sha256,c.readiness_sha256,c.approved_at)
    IS DISTINCT FROM output_policy THEN RAISE SQLSTATE 'P7001'; END IF;
   INSERT INTO reality_internal.isolate_work_approved_output_policy_v1
    (owner_id,inventory_sha256,deployment_id,approval_receipt_sha256,manifest_sha256,review_sha256,policy_sha256,policy_source_ref)
    VALUES(p_owner,c.inventory_sha256,p_deployment,c.approval_receipt_sha256,c.manifest_sha256,fp,
     output_policy->>'receipt_sha256',output_policy->>'source_ref');
  END IF;
  IF EXISTS(SELECT FROM jsonb_array_elements(b.context_candidates) x(v)
   WHERE NOT reality_internal.validate_work_context_candidate_v1(p_owner,x.v,t))
  THEN RAISE SQLSTATE 'P7001'; END IF;
  UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 z
   SET approved_context_candidates=b.context_candidates
   WHERE (z.owner_id,z.inventory_sha256,z.deployment_id,z.approval_receipt_sha256)=
         (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)
   AND z.revoked_at IS NULL;
  IF NOT FOUND THEN RAISE SQLSTATE 'P7001'; END IF;
  SET CONSTRAINTS reality_internal.isolate_work_batch_funded_v1_trial_id_fkey IMMEDIATE;
 EXCEPTION WHEN exclusion_violation OR unique_violation OR SQLSTATE 'P7001' THEN RETURN NULL;
 END;
 RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',p_cap_cents,'trial_id',lease,
  'approval_receipt_sha256',c.approval_receipt_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
END $function$;
COMMIT;
