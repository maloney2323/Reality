-- Publish an already admitted exact employee event through the existing
-- external evidence outbox. Never create authority or a model reservation.
CREATE OR REPLACE FUNCTION public.reality_isolated_exact_employee_publication_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $publish$
DECLARE e reality_internal.external_business_observation_outbox_v1; w record; t timestamptz;
BEGIN
 IF coalesce(p_capability,'') !~ '^[0-9a-f]{64}$'
    OR coalesce(p_scope_revision,'') !~ '^sha256:[0-9a-f]{64}$'
    OR coalesce(p_phase,'') NOT IN ('publish','ack')
    OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
    OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256'])<>'{}'::jsonb
    OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
    OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE a.event_id=(p_payload->>'event_id')::uuid AND a.owner_id::text=p_payload->>'owner_id'
   AND a.source_provider='reality-employee-work' AND a.source_ref=p_payload->>'source_ref'
   AND a.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
 FOR UPDATE OF a;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
     e.event_id,e.owner_id,e.evidence_receipt_sha256);
 IF NOT FOUND OR w.scope_revision IS DISTINCT FROM p_scope_revision OR NOT EXISTS(
  SELECT 1 FROM reality_internal.external_observation_source_scope_v1 s
  WHERE s.event_id=e.event_id AND s.business_delivery_capability_sha256=
   'sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 ) OR NOT EXISTS(
  SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g
   WHERE g.owner_id=e.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND g.enabled AND g.activated_at=w.grant_activated_at AND g.expires_at>clock_timestamp()
   FOR SHARE OF g
 ) OR e.observation IS DISTINCT FROM reality_internal.read_ppf_exact_employee_evidence_v1(
     e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at)
 THEN RETURN NULL; END IF;
 t:=clock_timestamp();
 IF w.expires_at<=t THEN RETURN NULL; END IF;
 IF p_phase='ack' AND e.published_at IS NULL THEN
  UPDATE reality_internal.external_business_observation_outbox_v1 SET published_at=t WHERE event_id=e.event_id;
 END IF;
 RETURN jsonb_build_object('status',CASE WHEN p_phase='ack' OR e.published_at IS NOT NULL
  THEN 'EXACT_EMPLOYEE_EVENT_PUBLISHED' ELSE 'EXACT_EMPLOYEE_EVENT_PENDING' END,
  'delivery',p_payload,'execution_authorized',false);
END $publish$;
REVOKE ALL ON FUNCTION public.reality_isolated_exact_employee_publication_v1(text,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolated_exact_employee_publication_v1(text,text,text,jsonb) TO service_role;
