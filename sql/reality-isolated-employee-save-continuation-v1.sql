-- An intent is not an employee observation. The existing queue processes this
-- immutable, exact write, and the normal inventory trigger admits its result.
CREATE TABLE IF NOT EXISTS reality_internal.employee_save_intents_v1(
 intent_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 parent_event_id uuid NOT NULL REFERENCES reality_internal.external_observation_source_scope_v1(event_id),
 source_ref text NOT NULL,
 scope_revision text NOT NULL,
 intent_receipt text NOT NULL,
 expected_revision text NOT NULL,
 patch jsonb NOT NULL,
 expires_at timestamptz NOT NULL,
 outcome text CHECK(outcome IN ('EMPLOYEE_SAVE_COMMITTED','EMPLOYEE_SAVE_NO_MATERIAL_CHANGE','EMPLOYEE_SAVE_SUPERSEDED')),
 delivery jsonb,
 CHECK((outcome='EMPLOYEE_SAVE_COMMITTED') IS NOT TRUE OR delivery IS NOT NULL)
);
ALTER TABLE reality_internal.employee_save_intents_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.employee_save_intents_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolated_employee_save_continuation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $commit$
DECLARE
 i reality_internal.employee_save_intents_v1; g reality_internal.external_observation_source_scope_v1;
 o reality_internal.employee_discovery_observations_v1; new_o reality_internal.employee_discovery_observations_v1;
 e reality_internal.external_business_observation_outbox_v1; secret jsonb; exact jsonb; patch jsonb;
 t timestamptz; owner uuid; intent uuid; written_revision text; cutoff timestamptz;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('prepare','ready','commit')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'GOVERNED_EMPLOYEE_SAVE_CONTINUATION'
  OR coalesce(p_payload->>'owner_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR coalesce(p_payload->>'intent_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR coalesce(p_payload->>'source_ref','') !~ '^provider:reality-employee-work:[0-9a-f]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[0-9a-f]{64}$'
 THEN RETURN NULL; END IF;
 owner:=(p_payload->>'owner_id')::uuid; intent:=(p_payload->>'intent_id')::uuid;
 -- Serialize prepare and commit by this exact id, including before its row exists.
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ppf-employee-save:'||intent::text,0));
 SELECT * INTO i FROM reality_internal.employee_save_intents_v1 x WHERE x.intent_id=intent;
 IF i.intent_id IS NOT NULL AND (i.owner_id<>owner OR i.source_ref<>p_payload->>'source_ref' OR i.scope_revision<>p_scope_revision)
 THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.external_observation_source_scope_v1 x
 WHERE x.owner_id=owner AND x.source_system='reality-employee-work' AND x.source_ref=p_payload->>'source_ref'
  AND x.scope_revision=p_scope_revision AND x.employee_parent_event_id IS NULL
  AND x.employee_refresh_vault_key_id IS NOT NULL
  AND ((i.intent_id IS NOT NULL AND x.event_id=i.parent_event_id)
     OR (i.intent_id IS NULL AND x.revoked_at IS NULL AND x.expires_at>clock_timestamp()))
 ORDER BY x.grant_activated_at DESC,x.event_id LIMIT 1 FOR SHARE OF x;
 IF NOT FOUND THEN RETURN NULL; END IF;
 secret:=reality_internal.ppf_employee_delivery_secret_v1(g.employee_refresh_vault_key_id);
 IF coalesce(secret->>'seed','') !~ '^[0-9a-f]{64}$' OR p_capability IS DISTINCT FROM
  encode(sha256(convert_to('reality-employee-save:'||(secret->>'seed')||':'||intent::text,'UTF8')),'hex')
 THEN RETURN NULL; END IF;
 IF i.intent_id IS NOT NULL THEN
  exact:=jsonb_build_object('kind','GOVERNED_EMPLOYEE_SAVE_CONTINUATION','owner_id',owner,'intent_id',intent,
    'source_ref',i.source_ref,'intent_receipt_sha256',i.intent_receipt,'execution_authorized',false);
 END IF;
 IF p_phase<>'prepare' AND (i.intent_id IS NULL OR p_payload IS DISTINCT FROM (exact-'execution_authorized'))
 THEN RETURN NULL; END IF;
 t:=clock_timestamp();
 IF g.revoked_at IS NOT NULL THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_REVOKED'); END IF;
 SELECT least(d.expires_at,g.expires_at) INTO cutoff FROM reality_internal.owner_routine_delegations_v1 d
 WHERE d.owner_id=owner AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND d.enabled
  AND d.activated_at=g.grant_activated_at AND d.expires_at>t FOR SHARE OF d;
 IF NOT FOUND THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_REVOKED'); END IF;
 IF least(cutoff,coalesce(i.expires_at,cutoff))<=t THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_EXPIRED'); END IF;

 IF p_phase='prepare' THEN
  patch:=p_payload->'update';
  IF (p_payload-ARRAY['kind','owner_id','intent_id','source_ref','expected_revision','update'])<>'{}'::jsonb
   OR coalesce(p_payload->>'expected_revision','') !~ '^sha256:[0-9a-f]{64}$'
   OR jsonb_typeof(patch) IS DISTINCT FROM 'object'
   OR (patch-ARRAY['title','evidence_sha256','source_observed_at'])<>'{}'::jsonb
   OR jsonb_typeof(patch->'title') IS DISTINCT FROM 'string'
   OR coalesce(length(btrim(patch->>'title')),0) NOT BETWEEN 1 AND 240
   OR coalesce(patch->>'evidence_sha256','') !~ '^sha256:[0-9a-f]{64}$'
   OR coalesce(patch->>'source_observed_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
   OR (patch->>'source_observed_at')::timestamptz>t
  THEN RETURN NULL; END IF;
  IF i.intent_id IS NOT NULL THEN
   IF i.patch IS DISTINCT FROM patch OR i.expected_revision IS DISTINCT FROM p_payload->>'expected_revision'
   THEN RETURN NULL; END IF;
   RETURN exact||jsonb_build_object('status',coalesce(i.outcome,'EMPLOYEE_SAVE_PREPARED'));
  END IF;
  SELECT * INTO o FROM reality_internal.employee_discovery_observations_v1 x
   WHERE x.owner_id=owner AND g.source_ref='provider:reality-employee-work:'||
      encode(sha256(convert_to(x.source_identity,'UTF8')),'hex')
     AND x.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
     AND reality_internal.ppf_employee_material_revision_v1(x)=p_payload->>'expected_revision'
     AND x.source_observed_at<=(patch->>'source_observed_at')::timestamptz FOR SHARE OF x NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.employee_save_intents_v1
   (intent_id,owner_id,parent_event_id,source_ref,scope_revision,intent_receipt,expected_revision,patch,expires_at)
  VALUES(intent,owner,g.event_id,g.source_ref,p_scope_revision,
   'sha256:'||encode(sha256(convert_to(jsonb_build_array(intent,owner,g.event_id,p_scope_revision,p_payload)::text,'UTF8')),'hex'),
   p_payload->>'expected_revision',patch,least(cutoff,t+interval '24 hours')) RETURNING * INTO i;
  RETURN jsonb_build_object('kind','GOVERNED_EMPLOYEE_SAVE_CONTINUATION','owner_id',owner,'intent_id',intent,
   'source_ref',i.source_ref,'intent_receipt_sha256',i.intent_receipt,'execution_authorized',false,'status','EMPLOYEE_SAVE_PREPARED');
 END IF;

 IF i.outcome='EMPLOYEE_SAVE_COMMITTED' THEN
  SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1 a
   WHERE a.event_id=(i.delivery->>'event_id')::uuid AND a.owner_id=owner;
  IF NOT FOUND OR e.observation IS DISTINCT FROM reality_internal.read_ppf_exact_employee_evidence_v1(
    e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at)
  THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_SUPERSEDED'); END IF;
 END IF;
 IF i.outcome IS NOT NULL THEN
  RETURN exact||jsonb_build_object('status',i.outcome,'delivery',i.delivery);
 END IF;
 IF p_phase='ready' THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_PREPARED'); END IF;
 SELECT * INTO o FROM reality_internal.employee_discovery_observations_v1 x
 WHERE x.owner_id=owner AND g.source_ref='provider:reality-employee-work:'||
   encode(sha256(convert_to(x.source_identity,'UTF8')),'hex') FOR UPDATE OF x NOWAIT;
 IF NOT FOUND OR o.disposition NOT IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
   OR reality_internal.ppf_employee_material_revision_v1(o) IS DISTINCT FROM i.expected_revision
   OR o.source_observed_at>(i.patch->>'source_observed_at')::timestamptz THEN
  UPDATE reality_internal.employee_save_intents_v1 SET outcome='EMPLOYEE_SAVE_SUPERSEDED' WHERE intent_id=intent;
  RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_SUPERSEDED');
 END IF;
 new_o:=o;
 new_o.title:=btrim(i.patch->>'title');
 new_o.evidence_sha256:=i.patch->>'evidence_sha256';
 new_o.source_observed_at:=(i.patch->>'source_observed_at')::timestamptz;
 written_revision:=reality_internal.ppf_employee_material_revision_v1(new_o);
 IF written_revision=i.expected_revision THEN
  UPDATE reality_internal.employee_save_intents_v1 SET outcome='EMPLOYEE_SAVE_NO_MATERIAL_CHANGE' WHERE intent_id=intent;
  RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_NO_MATERIAL_CHANGE');
 END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 x SET
  title=new_o.title,evidence_sha256=new_o.evidence_sha256,source_observed_at=new_o.source_observed_at,
  last_reconciled_at=clock_timestamp()
 WHERE x.owner_id=o.owner_id AND x.source_identity=o.source_identity;
 -- Exact outbox admission is produced by the original inventory trigger in
 -- this transaction; if it did not happen, roll back the write as well.
 SELECT a.* INTO e FROM reality_internal.external_business_observation_outbox_v1 a
 JOIN reality_internal.external_observation_source_scope_v1 s ON s.event_id=a.event_id
 WHERE a.owner_id=owner AND a.source_provider='reality-employee-work' AND a.source_ref=g.source_ref
  AND a.provider_revision_sha256=written_revision AND s.employee_parent_event_id=g.event_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_EMPLOYEE_SAVE_OUTBOX_UNCONFIRMED'; END IF;
 i.delivery:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',owner,
  'source_ref',g.source_ref,'event_id',e.event_id,'evidence_receipt_sha256',e.evidence_receipt_sha256);
 UPDATE reality_internal.employee_save_intents_v1 SET outcome='EMPLOYEE_SAVE_COMMITTED',delivery=i.delivery WHERE intent_id=intent;
 RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_COMMITTED','delivery',i.delivery);
END $commit$;
REVOKE ALL ON FUNCTION public.reality_isolated_employee_save_continuation_v1(text,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolated_employee_save_continuation_v1(text,text,text,jsonb) TO service_role;
