-- Draft. Exact source consent only. No standing delegation, model permission,
-- queue call, worker launch, installation, or live seed data in this patch.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_REQUIRED'; END IF;
 IF encode(sha256(convert_to(pg_get_functiondef(
  'public.reality_isolated_exact_employee_publication_v1(text,text,text,jsonb)'::regprocedure),'UTF8')),'hex')
  IS DISTINCT FROM '4746cced43feda658e9e58efff54e8caa8ec676f686e7fa1854f3f9a82a96184'
 THEN RAISE EXCEPTION 'EXACT_PUBLISHER_BASELINE_MISMATCH'; END IF;
END $guard$;

CREATE TABLE reality_internal.isolate_employee_evidence_consent_v1 (
 checkpoint_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 deployment_id text NOT NULL CHECK(deployment_id ~ '^dpl_[A-Za-z0-9]{8,96}$'),
 source_identity text NOT NULL,
 source_ref text NOT NULL,
 source_revision text NOT NULL CHECK(source_revision ~ '^sha256:[a-f0-9]{64}$'),
 evidence_receipt_sha256 text NOT NULL CHECK(evidence_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 evidence_event_id uuid NOT NULL UNIQUE REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 scope_id uuid NOT NULL UNIQUE,
 scope_revision text NOT NULL CHECK(scope_revision ~ '^sha256:[a-f0-9]{64}$'),
 preview_origin text NOT NULL CHECK(preview_origin ~ '^https://[a-z0-9][a-z0-9-]{5,90}[.]vercel[.]app$'),
 transport_secret_id uuid NOT NULL,
 transport_verified_until timestamptz NOT NULL,
 paused_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK(expires_at>paused_at AND expires_at<=paused_at+interval '30 minutes'),
 approved_at timestamptz,
 approved_session_sha256 text,
 approval_receipt_sha256 text,
 withdrawn_at timestamptz,
 CONSTRAINT one_per_checkpoint UNIQUE(owner_id,deployment_id,source_identity,source_revision),
 CHECK((approved_at IS NULL)=(approved_session_sha256 IS NULL)),
 CHECK((approved_at IS NULL)=(approval_receipt_sha256 IS NULL))
);
ALTER TABLE reality_internal.isolate_employee_evidence_consent_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_employee_evidence_consent_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.protect_isolate_employee_evidence_consent_v1()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $protect$
BEGIN
 IF TG_OP='UPDATE' AND
  ((to_jsonb(OLD)-ARRAY['approved_at','approved_session_sha256','approval_receipt_sha256','withdrawn_at'])
   IS DISTINCT FROM
   (to_jsonb(NEW)-ARRAY['approved_at','approved_session_sha256','approval_receipt_sha256','withdrawn_at'])
   OR (OLD.approved_at IS NOT NULL AND (OLD.approved_at,OLD.approved_session_sha256,OLD.approval_receipt_sha256)
    IS DISTINCT FROM (NEW.approved_at,NEW.approved_session_sha256,NEW.approval_receipt_sha256))
   OR (OLD.withdrawn_at IS NOT NULL AND OLD.withdrawn_at IS DISTINCT FROM NEW.withdrawn_at))
 THEN RAISE EXCEPTION 'EXACT_EVIDENCE_CONSENT_IS_IMMUTABLE'; END IF;
 RETURN NEW;
END $protect$;
REVOKE ALL ON FUNCTION reality_internal.protect_isolate_employee_evidence_consent_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER protect_isolate_employee_evidence_consent_v1
 BEFORE UPDATE ON reality_internal.isolate_employee_evidence_consent_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.protect_isolate_employee_evidence_consent_v1();

CREATE FUNCTION public.reality_isolate_employee_evidence_consent_v1(
 p_owner uuid,p_deployment text,p_session_sha256 text,p_action text,p_fingerprint text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $handoff$
DECLARE
 c reality_internal.isolate_employee_evidence_consent_v1%ROWTYPE;
 e reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 o reality_internal.employee_discovery_observations_v1%ROWTYPE;
 current_time_at timestamptz:=clock_timestamp();
 fingerprint text; proof text; ref text; evidence_projection text; server_secret jsonb; delivery_cap text;
 state text;
BEGIN
 IF p_owner IS NULL OR coalesce(p_deployment,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 OR coalesce(p_session_sha256,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_action,'') NOT IN ('read','approve','withdraw')
 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('exact-employee-evidence:'||p_owner::text||':'||p_deployment,0));
 SELECT * INTO c FROM reality_internal.isolate_employee_evidence_consent_v1
 WHERE owner_id=p_owner AND deployment_id=p_deployment AND paused_at<=current_time_at
 ORDER BY paused_at DESC,checkpoint_id LIMIT 1 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.isolate_employee_evidence_consent_v1 other
   WHERE other.owner_id=p_owner AND other.deployment_id=p_deployment AND other.checkpoint_id<>c.checkpoint_id
    AND other.withdrawn_at IS NULL AND other.expires_at>current_time_at) THEN RETURN NULL; END IF;
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array('exact-employee-evidence-consent-v1',
   c.checkpoint_id,p_owner,p_deployment,p_session_sha256,c.source_identity,c.source_ref,c.source_revision,
   c.evidence_receipt_sha256,c.evidence_event_id,c.scope_id,c.scope_revision,c.preview_origin,
   extract(epoch FROM c.paused_at),extract(epoch FROM c.expires_at))::text,'UTF8')),'hex');
 IF p_action<>'read' AND p_fingerprint IS DISTINCT FROM fingerprint THEN RETURN NULL; END IF;
 IF c.approved_session_sha256 IS NOT NULL AND c.approved_session_sha256<>p_session_sha256 THEN RETURN NULL; END IF;
 IF p_action='withdraw' AND c.withdrawn_at IS NULL THEN
  UPDATE reality_internal.isolate_employee_evidence_consent_v1 SET withdrawn_at=current_time_at
   WHERE checkpoint_id=c.checkpoint_id RETURNING * INTO c;
  UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=coalesce(revoked_at,current_time_at)
   WHERE event_id=c.evidence_event_id AND owner_id=p_owner AND scope_id=c.scope_id AND scope_revision=c.scope_revision;
 END IF;
 IF c.withdrawn_at IS NOT NULL THEN state:='WITHDRAWN';
 ELSIF c.expires_at<=current_time_at THEN state:='EXPIRED';
 ELSE
  SELECT * INTO o FROM reality_internal.employee_discovery_observations_v1
   WHERE owner_id=p_owner AND source_identity=c.source_identity AND source_ref=c.source_ref
    AND disposition='NEEDS_CURRENT_VALIDATION'
    AND NOT(qualified_job_created OR shift_authorized OR installation_authorized OR production_changed)
   FOR SHARE;
  IF NOT FOUND OR reality_internal.ppf_employee_material_revision_v1(o) IS DISTINCT FROM c.source_revision THEN
   state:='STALE_EVIDENCE';
  ELSIF c.transport_verified_until<c.expires_at THEN
   state:='TRANSPORT_NOT_READY';
  ELSE
   ref:='provider:reality-employee-work:'||encode(sha256(convert_to(c.source_identity,'UTF8')),'hex');
   SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1
   WHERE event_id=c.evidence_event_id AND owner_id=p_owner AND source_provider='reality-employee-work'
    AND source_ref=ref AND provider_revision_sha256=c.source_revision AND evidence_receipt_sha256=c.evidence_receipt_sha256
   FOR UPDATE;
   IF NOT FOUND THEN RETURN NULL; END IF;
   IF c.approved_at IS NULL AND EXISTS(SELECT 1 FROM reality_internal.external_observation_source_scope_v1 g
      WHERE g.event_id=e.event_id) THEN RETURN NULL; END IF;
   IF p_action='approve' AND c.approved_at IS NULL THEN
    IF e.published_at IS NOT NULL THEN RETURN NULL; END IF;
    server_secret:=reality_internal.ppf_employee_delivery_secret_v1(c.transport_secret_id);
    IF coalesce(server_secret->>'seed','')!~'^[0-9a-f]{64}$' THEN RETURN NULL; END IF;
    current_time_at:=clock_timestamp();
    IF current_time_at>=c.expires_at OR c.transport_verified_until<c.expires_at THEN RETURN NULL; END IF;
    proof:='sha256:'||encode(sha256(convert_to(jsonb_build_array('exact-employee-consent-receipt-v1',fingerprint,
     extract(epoch FROM current_time_at))::text,'UTF8')),'hex');
    delivery_cap:=encode(sha256(convert_to('reality-employee-work:'||(server_secret->>'seed')||':'||e.event_id::text,'UTF8')),'hex');
    INSERT INTO reality_internal.external_observation_source_scope_v1
     (event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
      grant_activated_at,expires_at,business_delivery_capability_sha256)
    VALUES(e.event_id,p_owner,e.source_provider,e.source_ref,e.evidence_receipt_sha256,c.scope_id,c.scope_revision,
      current_time_at,c.expires_at,'sha256:'||encode(sha256(convert_to(delivery_cap,'UTF8')),'hex'));
    -- NULL refresh Vault binding is intentional: this consent cannot enroll
    -- any descendant, start a standing inquiry, or become a reusable grant.
    evidence_projection:=reality_internal.read_ppf_exact_employee_evidence_v1(e.event_id,p_owner,ref,c.source_revision,e.known_at);
    IF evidence_projection IS NULL THEN RAISE EXCEPTION 'APPROVED_EXACT_SOURCE_PROJECTION_UNCONFIRMED'; END IF;
    UPDATE reality_internal.external_business_observation_outbox_v1 SET observation=evidence_projection
    WHERE event_id=e.event_id AND published_at IS NULL;
    UPDATE reality_internal.isolate_employee_evidence_consent_v1
    SET approved_at=current_time_at,approved_session_sha256=p_session_sha256,approval_receipt_sha256=proof
    WHERE checkpoint_id=c.checkpoint_id RETURNING * INTO c;
   END IF;
   IF c.approved_at IS NOT NULL AND NOT EXISTS(
    SELECT 1 FROM reality_internal.external_observation_source_scope_v1 g
    WHERE g.event_id=e.event_id AND g.owner_id=p_owner AND g.scope_id=c.scope_id AND g.scope_revision=c.scope_revision
     AND g.grant_activated_at=c.approved_at AND g.expires_at=c.expires_at AND g.revoked_at IS NULL
   ) THEN RETURN NULL; END IF;
   state:=CASE WHEN c.approved_at IS NULL THEN 'PENDING' ELSE 'APPROVED_EXACT_SOURCE_PENDING_PUBLICATION' END;
  END IF;
 END IF;
 RETURN jsonb_build_object('status',state,'checkpoint_id',c.checkpoint_id,'fingerprint',fingerprint,
  'source_ref',c.source_ref,'expires_at',c.expires_at,'approval_receipt_sha256',c.approval_receipt_sha256,
  'evidence_only',true,'model_authorized',false,'execution_authorized',false,'installation_authorized',false)
 ||CASE WHEN state='APPROVED_EXACT_SOURCE_PENDING_PUBLICATION'
   THEN jsonb_build_object('publication_status',CASE WHEN e.published_at IS NULL THEN 'PENDING' ELSE 'PUBLISHED' END)
    ||CASE WHEN p_action='approve' THEN jsonb_build_object('delivery',jsonb_build_object(
      'kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',p_owner,'source_ref',e.source_ref,
      'event_id',e.event_id,'evidence_receipt_sha256',e.evidence_receipt_sha256)) ELSE '{}'::jsonb END
   ELSE '{}'::jsonb END;
END $handoff$;
REVOKE ALL ON FUNCTION public.reality_isolate_employee_evidence_consent_v1(uuid,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_employee_evidence_consent_v1(uuid,text,text,text,text) TO service_role;

-- Only the single approved root can use this branch. Existing standing
-- publication remains unchanged; no derived/descendant event can inherit it.
CREATE FUNCTION reality_internal.exact_employee_evidence_event_is_current_v1(
 p_owner uuid,p_event uuid,p_receipt text,p_scope uuid,p_revision text,p_activated timestamptz)
RETURNS boolean LANGUAGE plpgsql VOLATILE SET search_path='' AS $exact$
BEGIN
 PERFORM 1 FROM reality_internal.isolate_employee_evidence_consent_v1 c
 WHERE c.owner_id=p_owner AND c.evidence_event_id=p_event AND c.evidence_receipt_sha256=p_receipt
  AND c.scope_id=p_scope AND c.scope_revision=p_revision AND c.approved_at=p_activated
  AND c.approved_session_sha256 IS NOT NULL AND c.approval_receipt_sha256 IS NOT NULL
  AND c.withdrawn_at IS NULL AND c.expires_at>clock_timestamp()
 FOR SHARE OF c NOWAIT;
 RETURN FOUND;
END $exact$;
REVOKE ALL ON FUNCTION reality_internal.exact_employee_evidence_event_is_current_v1(uuid,uuid,text,uuid,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolated_exact_employee_publication_v1(p_capability text, p_scope_revision text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 ) OR (NOT EXISTS(
  SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g
   WHERE g.owner_id=e.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND g.enabled AND g.activated_at=w.grant_activated_at AND g.expires_at>clock_timestamp()
   FOR SHARE OF g
 ) AND NOT reality_internal.exact_employee_evidence_event_is_current_v1(e.owner_id,e.event_id,e.evidence_receipt_sha256,
  w.scope_id,w.scope_revision,w.grant_activated_at)) OR e.observation IS DISTINCT FROM reality_internal.read_ppf_exact_employee_evidence_v1(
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
END $function$;

COMMIT;
