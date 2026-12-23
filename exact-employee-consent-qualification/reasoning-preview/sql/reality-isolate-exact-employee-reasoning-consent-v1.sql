-- Draft. No activation, intake, grant, queue, or provider call at migration time.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regprocedure('public.reality_isolate_exact_employee_provider_checkpoint_v1(text,uuid,uuid,text,text,jsonb)') IS NULL
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_MODEL_METER_REQUIRED'; END IF;
END $guard$;
CREATE FUNCTION public.reality_isolate_exact_employee_reasoning_consent_v1(
 p_owner uuid,p_deployment text,p_session_sha256 text,p_action text,p_fingerprint text,p_capability_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $approval$
DECLARE
 c reality_internal.isolate_employee_evidence_consent_v1%ROWTYPE;
 a reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 u reality_internal.external_universe_inquiry_v1%ROWTYPE;
 g record;
 at_time timestamptz;
 until_at timestamptz;
 fingerprint text;
 proof text;
 trial uuid;
 state text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR coalesce(p_deployment,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 OR coalesce(p_session_sha256,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_capability_sha256,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_action,'') NOT IN ('read','approve') OR (p_action='read' AND p_fingerprint IS NOT NULL)
 OR (p_action='approve' AND coalesce(p_fingerprint,'')!~'^sha256:[0-9a-f]{64}$')
 THEN RETURN NULL; END IF;

 PERFORM pg_advisory_xact_lock(hashtextextended('exact-employee-evidence:'||p_owner::text||':'||p_deployment,0));
 at_time:=clock_timestamp();
 SELECT * INTO c FROM reality_internal.isolate_employee_evidence_consent_v1
 WHERE owner_id=p_owner AND deployment_id=p_deployment AND paused_at<=at_time
 ORDER BY paused_at DESC,checkpoint_id LIMIT 1 FOR UPDATE;
 IF NOT FOUND OR c.approved_session_sha256 IS DISTINCT FROM p_session_sha256 OR c.approved_at IS NULL
 OR c.approval_receipt_sha256 IS NULL OR c.withdrawn_at IS NOT NULL OR c.expires_at<=at_time
 OR EXISTS(SELECT 1 FROM reality_internal.isolate_employee_evidence_consent_v1 other
  WHERE other.owner_id=p_owner AND other.deployment_id=p_deployment AND other.checkpoint_id<>c.checkpoint_id
   AND other.withdrawn_at IS NULL AND other.expires_at>at_time)
 THEN RETURN NULL; END IF;

 SELECT * INTO g FROM reality_internal.read_external_observation_source_scope_v1(c.evidence_event_id,p_owner,c.evidence_receipt_sha256);
 IF NOT FOUND OR g.scope_id IS DISTINCT FROM c.scope_id OR g.scope_revision IS DISTINCT FROM c.scope_revision
 OR g.grant_activated_at IS DISTINCT FROM c.approved_at OR g.expires_at<=at_time THEN RETURN NULL; END IF;
 until_at:=least(c.expires_at,g.expires_at);
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=c.evidence_event_id
 AND owner_id=p_owner AND source_provider='reality-employee-work' AND provider_revision_sha256=c.source_revision
 AND evidence_receipt_sha256=c.evidence_receipt_sha256 AND published_at IS NOT NULL FOR SHARE;
 IF NOT FOUND OR a.observation IS NULL OR a.observation IS DISTINCT FROM
 reality_internal.read_ppf_exact_employee_evidence_v1(a.event_id,p_owner,a.source_ref,a.provider_revision_sha256,a.known_at)
 THEN RETURN NULL; END IF;

 SELECT * INTO u FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=a.event_id FOR UPDATE;
 IF NOT FOUND OR u.source_scope_id IS DISTINCT FROM c.scope_id OR u.source_scope_revision IS DISTINCT FROM c.scope_revision
 OR u.grant_activated_at IS DISTINCT FROM c.approved_at OR u.snapshot_sha256 IS NULL
 OR u.exact_evidence_checkpoint->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
 OR u.exact_evidence_checkpoint->>'checkpoint_id' IS DISTINCT FROM c.checkpoint_id::text
 OR u.exact_evidence_checkpoint->>'evidence_receipt_sha256' IS DISTINCT FROM c.evidence_receipt_sha256
 OR u.exact_evidence_checkpoint#>>'{intake_signal,raw_content_digest}' IS DISTINCT FROM
 'sha256:'||encode(sha256(convert_to(to_json(a.observation)::text,'UTF8')),'hex')
 THEN RETURN NULL; END IF;
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array('exact-work-model-consent-v1',
  p_owner,p_deployment,p_session_sha256,c.checkpoint_id,a.event_id,c.source_ref,c.source_revision,c.approval_receipt_sha256,
  c.evidence_receipt_sha256,u.snapshot_sha256,p_capability_sha256,extract(epoch FROM until_at),
  'gpt-5.4-2026-03-05','1000000-microusd','8-calls','80000-input','24000-output','universe-only','no-execution')::text,'UTF8')),'hex');
 IF p_action='approve' AND p_fingerprint IS DISTINCT FROM fingerprint THEN RETURN NULL; END IF;

 at_time:=clock_timestamp();
 IF until_at<=at_time THEN RETURN NULL; END IF;
 IF c.model_trial_id IS NOT NULL THEN
  IF u.exact_reasoning_trial_id IS DISTINCT FROM c.model_trial_id OR NOT EXISTS(
   SELECT FROM reality_internal.isolate_ppf_openai_trial_v1 t
   WHERE t.trial_id=c.model_trial_id AND t.owner_id=p_owner AND t.deployment_id=p_deployment
   AND t.exact_employee_checkpoint_id=c.checkpoint_id AND t.approved_at=c.model_approved_at
   AND t.exact_employee_reasoning_approval_sha256=c.model_approval_receipt_sha256
   AND t.capability_sha256=p_capability_sha256 AND t.expires_at=until_at AND t.revoked_at IS NULL)
  THEN RETURN NULL; END IF;
  state:='APPROVED_EXACT_REASONING';
 ELSIF u.exact_reasoning_trial_id IS NOT NULL OR u.receipt IS NOT NULL THEN RETURN NULL;
 ELSIF p_action='read' THEN
  IF EXISTS (SELECT FROM reality_internal.isolate_ppf_openai_trial_v1 t
            WHERE tstzrange(t.approved_at,t.expires_at,'[)') && tstzrange(at_time,until_at,'[)'))
  THEN RETURN NULL; END IF;
  state:='PENDING_EXACT_REASONING';
 ELSE
  trial:=gen_random_uuid();
  proof:='sha256:'||encode(sha256(convert_to(jsonb_build_array('exact-work-model-consent-receipt-v1',
   fingerprint,trial,extract(epoch FROM at_time))::text,'UTF8')),'hex');
  -- Write the approval, shared meter enrollment and exact inquiry binding together.
  -- Concurrent budget enrollment loses on the existing exclusion constraint.
  BEGIN
   UPDATE reality_internal.isolate_employee_evidence_consent_v1 SET
     model_trial_id=trial,model_approved_at=at_time,model_approval_receipt_sha256=proof
   WHERE checkpoint_id=c.checkpoint_id RETURNING * INTO c;
   INSERT INTO reality_internal.isolate_ppf_openai_trial_v1
     (trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at,
      exact_employee_checkpoint_id,exact_employee_reasoning_approval_sha256)
   VALUES(trial,p_owner,p_deployment,p_capability_sha256,at_time,until_at,c.checkpoint_id,proof);
   UPDATE reality_internal.external_universe_inquiry_v1 SET exact_reasoning_trial_id=trial WHERE event_id=a.event_id;
  EXCEPTION WHEN exclusion_violation THEN RETURN NULL;
  END;
  state:='APPROVED_EXACT_REASONING';
 END IF;
 RETURN jsonb_build_object('status',state,'checkpoint_id',c.checkpoint_id,'source_ref',c.source_ref,
  'fingerprint',fingerprint,'expires_at',until_at,'model_approval_receipt_sha256',c.model_approval_receipt_sha256,
  'model_authorized',state='APPROVED_EXACT_REASONING','execution_authorized',false,'installation_authorized',false);
END $approval$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_employee_reasoning_consent_v1(uuid,text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_employee_reasoning_consent_v1(uuid,text,text,text,text,text) TO service_role;
COMMIT;
