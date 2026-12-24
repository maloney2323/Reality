\set ON_ERROR_STOP on
SELECT version();
BEGIN;
CREATE SCHEMA reality_internal;
CREATE ROLE fixture_anon NOLOGIN;
CREATE ROLE fixture_worker NOLOGIN;
CREATE TABLE reality_internal.external_business_observation_outbox_v1(
 event_id uuid primary key,owner_id uuid,source_provider text,source_ref text,evidence_receipt_sha256 text,
 provider_revision_sha256 text,known_at timestamptz,published_at timestamptz,observation text);
CREATE TABLE reality_internal.external_observation_source_scope_v1(
 event_id uuid primary key,owner_id uuid,business_delivery_capability_sha256 text,scope_id uuid,scope_revision text,
 grant_activated_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.archived_work_event_approval_v1(
 event_id uuid,owner_id uuid,inventory_sha256 text,deployment_id text,approval_receipt_sha256 text);
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,approval_receipt_sha256 text,approved_at timestamptz,
 expires_at timestamptz,revoked_at timestamptz,readiness_sha256 text);
CREATE TABLE reality_internal.owner_routine_delegations_v1(
 owner_id uuid primary key,scope text,enabled boolean,activated_at timestamptz,expires_at timestamptz);
CREATE TABLE reality_internal.employee_discovery_observations_v1(
 owner_id uuid,source_identity text,source_ref text,employee text,title text,disposition text,evidence_sha256 text,
 source_family text,source_observed_at timestamptz,first_discovered_at timestamptz,qualified_job_created boolean,
 shift_authorized boolean,installation_authorized boolean,production_changed boolean,primary key(owner_id,source_identity));
CREATE TABLE reality_internal.owner_continuous_qualification_inbox_v1(
 owner_id uuid,intake_family text,intake_key text,source_ref text,employee text,title text,source_state text,
 evidence_fingerprint text,qualification_state text,next_action text,terminal_observation boolean,
 last_seen_at timestamptz,source_observed_at timestamptz,primary key(owner_id,intake_family,intake_key));
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(
 owner_id uuid,intake_family text,intake_key text,continuity_ref text,source_ref text,source_epoch_fingerprint text,
 route_state text,governed_next_action text,last_checked_at timestamptz,original_work_id text,
 qualified_capability_trigger_id uuid,existing_approval_adapter text,primary key(owner_id,intake_family,intake_key));
-- Prerequisites are fixture responses, not claims that upstream signed delivery or the hosted verifier ran.
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS $$SELECT true$$;
CREATE FUNCTION reality_internal.has_current_work_batch_transport_proof_v1(uuid,text,text,text) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
CREATE FUNCTION reality_internal.exact_employee_evidence_event_is_current_v1(uuid,uuid,text,uuid,text,timestamptz) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
CREATE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamptz) RETURNS text LANGUAGE sql AS $$SELECT 'fixture:unverified-saved-observation'::text$$;
CREATE FUNCTION reality_internal.ppf_employee_material_revision_v1(reality_internal.employee_discovery_observations_v1) RETURNS text LANGUAGE sql AS $$SELECT ($1).evidence_sha256$$;
CREATE FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
 RETURNS TABLE(scope_id uuid,scope_revision text,grant_activated_at timestamptz,expires_at timestamptz)
 LANGUAGE sql AS $$
 SELECT s.scope_id,s.scope_revision,s.grant_activated_at,s.expires_at
 FROM reality_internal.external_observation_source_scope_v1 s
 JOIN reality_internal.external_business_observation_outbox_v1 e USING(event_id,owner_id)
 WHERE s.event_id=$1 AND s.owner_id=$2 AND e.evidence_receipt_sha256=$3
 AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp()
 FOR SHARE OF s NOWAIT $$;

CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid primary key, exact_evidence_checkpoint jsonb);
CREATE FUNCTION reality_internal.checkpoint_exact_employee_inquiry_v1(
  text,jsonb,reality_internal.external_business_observation_outbox_v1,uuid,text,timestamptz,timestamptz
) RETURNS jsonb LANGUAGE sql AS $$
 SELECT exact_evidence_checkpoint FROM reality_internal.external_universe_inquiry_v1
 WHERE event_id=($3).event_id AND $1='claim' AND $7>clock_timestamp() $$;

CREATE OR REPLACE FUNCTION public.reality_isolated_exact_employee_publication_v1(p_capability text, p_scope_revision text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE e reality_internal.external_business_observation_outbox_v1; w record; t timestamptz; q jsonb; saved_checkpoint jsonb; f reality_internal.employee_discovery_observations_v1%rowtype;
BEGIN
 IF coalesce(p_capability,'') !~ '^[0-9a-f]{64}$'
    OR coalesce(p_scope_revision,'') !~ '^sha256:[0-9a-f]{64}$'
    OR coalesce(p_phase,'') NOT IN ('publish','ack','qualify_standing')
    OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
    OR (p_payload - (ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256']
      || CASE WHEN p_phase='qualify_standing' THEN ARRAY['qualification_scope'] ELSE ARRAY[]::text[] END))<>'{}'::jsonb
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
 ) OR (CASE WHEN EXISTS(
    SELECT 1 FROM reality_internal.archived_work_event_approval_v1 link WHERE link.event_id=e.event_id
  ) THEN NOT EXISTS (
   SELECT 1 FROM reality_internal.archived_work_event_approval_v1 link
   JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
    ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=
       (link.owner_id,link.inventory_sha256,link.deployment_id,link.approval_receipt_sha256)
   WHERE link.event_id=e.event_id AND link.owner_id=e.owner_id AND c.approved_at=w.grant_activated_at
    AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
    AND reality_internal.has_current_work_batch_transport_proof_v1(
     c.owner_id,c.inventory_sha256,c.deployment_id,c.readiness_sha256)
   FOR SHARE OF c NOWAIT
  ) ELSE (
   NOT EXISTS (
    SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g
    WHERE g.owner_id=e.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
     AND g.enabled AND g.expires_at>clock_timestamp()
    FOR SHARE OF g
   ) AND NOT reality_internal.exact_employee_evidence_event_is_current_v1(e.owner_id,e.event_id,e.evidence_receipt_sha256,
    w.scope_id,w.scope_revision,w.grant_activated_at)
  ) END) OR e.observation IS DISTINCT FROM reality_internal.read_ppf_exact_employee_evidence_v1(
     e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at)
 THEN RETURN NULL; END IF;
 t:=clock_timestamp();
 IF w.expires_at<=t THEN RETURN NULL; END IF;
 -- The existing authenticated publication broker already pinned and locked
 -- the event and current source allowance above. This phase may stage only
 -- an exact unverified qualification input; it cannot issue a verifier scope.
 IF p_phase='qualify_standing' THEN
  IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
   OR e.published_at IS NULL OR e.known_at>t
   OR (p_payload?'qualification_scope' AND pg_catalog.jsonb_typeof(p_payload->'qualification_scope') IS DISTINCT FROM 'object')
   OR EXISTS(SELECT 1 FROM reality_internal.archived_work_event_approval_v1 l WHERE l.event_id=e.event_id)
  THEN RETURN NULL; END IF;
  q:=p_payload->'qualification_scope';
  IF q IS NOT NULL AND (q - ARRAY['owner_id','event_id','source_identity','evidence_sha256'] <> '{}'::jsonb
   OR q->>'owner_id' IS DISTINCT FROM e.owner_id::text
   OR q->>'event_id' IS DISTINCT FROM e.event_id::text
   OR coalesce(q->>'source_identity','') !~ '^[A-Za-z0-9][A-Za-z0-9:._/-]{0,239}$'
   OR coalesce(q->>'evidence_sha256','') !~ '^(sha256:)?[0-9a-f]{64}$')
  THEN RETURN NULL; END IF;
  PERFORM 1 FROM reality_internal.owner_routine_delegations_v1 g
  WHERE g.owner_id=e.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND g.enabled
    AND g.activated_at<=t AND g.expires_at>t FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT * INTO f FROM reality_internal.employee_discovery_observations_v1 o
  WHERE o.owner_id=e.owner_id
    AND (q IS NULL OR (o.source_identity=q->>'source_identity' AND o.evidence_sha256=q->>'evidence_sha256'))
    AND e.source_ref='provider:reality-employee-work:'||
       pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(o.source_identity,'UTF8')),'hex')
    AND (e.provider_revision_sha256=o.evidence_sha256 AND o.source_observed_at<=e.known_at
       OR e.provider_revision_sha256=reality_internal.ppf_employee_material_revision_v1(o)
          AND (o.source_family='GITHUB_ISSUE' OR o.source_observed_at<=e.known_at))
    AND o.first_discovered_at<=e.known_at
    AND o.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
    AND NOT(o.qualified_job_created OR o.shift_authorized OR o.installation_authorized OR o.production_changed)
  FOR SHARE NOWAIT;
  IF NOT FOUND OR w.expires_at<=pg_catalog.clock_timestamp() THEN RETURN NULL; END IF;

  -- Do not claim or manufacture a checkpoint in this phase. Lock an existing
  -- receipt first, then ask the existing checkpoint routine to recheck its
  -- exact consent, source revision, and snapshot before recovering it.
  PERFORM 1 FROM reality_internal.external_universe_inquiry_v1 i
  WHERE i.event_id=e.event_id AND i.exact_evidence_checkpoint IS NOT NULL
  FOR UPDATE NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  saved_checkpoint:=reality_internal.checkpoint_exact_employee_inquiry_v1('claim',
    p_payload-'qualification_scope',e,w.scope_id,w.scope_revision,w.grant_activated_at,w.expires_at);
  IF saved_checkpoint->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
   OR saved_checkpoint->'read_only' IS DISTINCT FROM 'true'::jsonb
   OR saved_checkpoint->'model_inquiry_authorized' IS DISTINCT FROM 'false'::jsonb
   OR saved_checkpoint->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
   OR saved_checkpoint->>'event_id' IS DISTINCT FROM e.event_id::text
   OR saved_checkpoint->>'owner_id' IS DISTINCT FROM e.owner_id::text
   OR saved_checkpoint->>'evidence_receipt_sha256' IS DISTINCT FROM e.evidence_receipt_sha256
   OR coalesce(saved_checkpoint#>>'{intake_signal,packet_id}','') !~ '^rsp:[0-9a-f]{32}$'
   OR coalesce(saved_checkpoint#>>'{intake_signal,transformation_receipt_id}','') !~ '^tr:[0-9a-f]{32}$'
   OR saved_checkpoint#>>'{intake_signal,raw_content_digest}' IS DISTINCT FROM
     'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.to_json(e.observation)::text,'UTF8')),'hex')
   OR w.expires_at<=pg_catalog.clock_timestamp()
   THEN RETURN NULL; END IF;
  q:=pg_catalog.jsonb_build_object('owner_id',f.owner_id,'event_id',e.event_id,
    'source_identity',f.source_identity,'evidence_sha256',f.evidence_sha256);
  INSERT INTO reality_internal.owner_continuous_qualification_inbox_v1
    (owner_id,intake_family,intake_key,source_ref,employee,title,source_state,evidence_fingerprint,
     qualification_state,next_action,terminal_observation,last_seen_at,source_observed_at)
  VALUES (f.owner_id,'EMPLOYEE_DISCOVERY',f.source_identity,f.source_ref,f.employee,
    pg_catalog.left(coalesce(nullif(f.title,''),'Discovered source'),350),f.disposition,f.evidence_sha256,
    'DISCOVERY_CURRENT_SOURCE_QUALIFICATION_REQUIRED','VERIFY_CURRENT_SOURCE_AND_LINK_EXISTING_WORK_CALENDAR',
    false,t,f.source_observed_at)
  ON CONFLICT (owner_id,intake_family,intake_key) DO NOTHING;
  PERFORM 1 FROM reality_internal.owner_continuous_qualification_inbox_v1 i
  WHERE (i.owner_id,i.intake_family,i.intake_key)=(f.owner_id,'EMPLOYEE_DISCOVERY',f.source_identity)
    AND i.source_ref=f.source_ref AND i.evidence_fingerprint=f.evidence_sha256
    AND i.qualification_state='DISCOVERY_CURRENT_SOURCE_QUALIFICATION_REQUIRED'
    AND i.terminal_observation=false FOR SHARE NOWAIT;
  IF NOT FOUND THEN RAISE EXCEPTION 'STANDING_INBOX_SCOPE_OR_STATE_CHANGED'; END IF;

  INSERT INTO reality_internal.owner_continuity_qualification_routes_v1
    (owner_id,intake_family,intake_key,continuity_ref,source_ref,
     source_epoch_fingerprint,route_state,governed_next_action,last_checked_at)
  VALUES (f.owner_id,'EMPLOYEE_DISCOVERY',f.source_identity,'reality:qualification:'||
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
      f.owner_id::text||'|EMPLOYEE_DISCOVERY|'||f.source_identity,'UTF8')),'hex'),
    f.source_ref,f.evidence_sha256,'OWNER_GOAL_ORIGINAL_AND_INDEPENDENT_SOURCE_QUALIFICATION_REQUIRED',
    'INDEPENDENTLY_VERIFY_CURRENT_SOURCE_AND_OWNER_BUSINESS_OBLIGATION',t)
  ON CONFLICT (owner_id,intake_family,intake_key) DO NOTHING;
  PERFORM 1 FROM reality_internal.owner_continuity_qualification_routes_v1 j
   WHERE (j.owner_id,j.intake_family,j.intake_key)=(f.owner_id,'EMPLOYEE_DISCOVERY',f.source_identity)
     AND j.source_ref=f.source_ref AND j.source_epoch_fingerprint=f.evidence_sha256
     AND j.original_work_id IS NULL AND j.qualified_capability_trigger_id IS NULL
     AND j.existing_approval_adapter IS NULL
     AND j.route_state='OWNER_GOAL_ORIGINAL_AND_INDEPENDENT_SOURCE_QUALIFICATION_REQUIRED'
   FOR SHARE NOWAIT;
  IF NOT FOUND THEN RAISE EXCEPTION 'STANDING_CONTINUITY_SCOPE_OR_STATE_CHANGED'; END IF;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_STANDING_QUALIFICATION_INPUT_RECORDED',
    'exact_observation_scope',q,'standing_grant_current',true,'independent_verification',false,
    'model_spend_authorized',false,'execution_authorized',false,
    'installation_authorized',false,'new_shift_started',false,'production_changed',false);
 END IF;
 IF p_phase='ack' AND e.published_at IS NULL THEN
  UPDATE reality_internal.external_business_observation_outbox_v1 SET published_at=t WHERE event_id=e.event_id;
 END IF;
 RETURN jsonb_build_object('status',CASE WHEN p_phase='ack' OR e.published_at IS NOT NULL
  THEN 'EXACT_EMPLOYEE_EVENT_PUBLISHED' ELSE 'EXACT_EMPLOYEE_EVENT_PENDING' END,
  'delivery',p_payload,'execution_authorized',false);
END $function$;

REVOKE ALL ON FUNCTION public.reality_isolated_exact_employee_publication_v1(text,text,text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reality_isolated_exact_employee_publication_v1(text,text,text,jsonb) TO fixture_worker;
DO $fixture$
DECLARE
 actor uuid:='11111111-1111-4111-8111-111111111111';
 other uuid:='22222222-2222-4222-8222-222222222222';
 evt uuid:='33333333-3333-4333-8333-333333333333';
 ver text:=repeat('a',64); cap text:=repeat('b',64);
 rev text:='sha256:'||repeat('c',64); proof text:='sha256:'||repeat('d',64);
 src text:='provider:reality-employee-work:'||encode(sha256(convert_to('fixture:one','UTF8')),'hex');
 st timestamptz:=clock_timestamp()-interval '5 minutes';
 scope jsonb; msg jsonb; got jsonb; collided boolean:=false;
BEGIN
 IF has_function_privilege('fixture_anon','public.reality_isolated_exact_employee_publication_v1(text,text,text,jsonb)','EXECUTE') THEN
  RAISE EXCEPTION 'anonymous execution granted'; END IF;
 INSERT INTO reality_internal.owner_routine_delegations_v1 VALUES
  (actor,'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',true,st,st+interval '1 day'),
  (other,'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',true,st,st+interval '1 day');
 INSERT INTO reality_internal.employee_discovery_observations_v1 VALUES
  (actor,'fixture:one','https://example.invalid/fixture/one','fixture','One','NEEDS_CURRENT_VALIDATION',ver,'GITHUB_ISSUE',st,st,false,false,false,false),
  (actor,'fixture:two','https://example.invalid/fixture/two','fixture','Two','NEEDS_CURRENT_VALIDATION',ver,'GITHUB_ISSUE',st,st,false,false,false,false),
  (other,'fixture:one','https://example.invalid/fixture/other','fixture','Other','NEEDS_CURRENT_VALIDATION',ver,'GITHUB_ISSUE',st,st,false,false,false,false);
 INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES
  (evt,actor,'reality-employee-work',src,proof,ver,st,NULL,'fixture:unverified-saved-observation');
 INSERT INTO reality_internal.external_observation_source_scope_v1 VALUES
  (evt,actor,'sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'),evt,rev,st,st+interval '1 day',NULL);
 scope:=jsonb_build_object('owner_id',actor,'event_id',evt,'source_identity','fixture:one','evidence_sha256',ver);
 msg:=jsonb_build_object('owner_id',actor,'event_id',evt,'source_ref',src,'evidence_receipt_sha256',proof,'kind','EXTERNAL_BUSINESS_OBSERVATION');
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',msg||jsonb_build_object('qualification_scope',scope)) IS NOT NULL
 THEN RAISE EXCEPTION 'unpublished event advanced'; END IF;
 got:=public.reality_isolated_exact_employee_publication_v1(cap,rev,'ack',msg);
 IF got->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PUBLISHED' THEN RAISE EXCEPTION 'legacy ack failed'; END IF;
 msg:=msg||jsonb_build_object('qualification_scope',scope);
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',msg) IS NOT NULL
 THEN RAISE EXCEPTION 'no checkpoint advanced'; END IF;
 INSERT INTO reality_internal.external_universe_inquiry_v1 VALUES(evt,
   jsonb_build_object('status','UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED',
   'owner_id',actor,'event_id',evt,'read_only',true,'execution_authorized',false,
   'model_inquiry_authorized',false,'evidence_receipt_sha256',proof,
   'intake_signal',jsonb_build_object('packet_id','rsp:'||repeat('a',32),
     'transformation_receipt_id','tr:'||repeat('b',32),'raw_content_digest','MISMATCHED')));
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',msg) IS NOT NULL
 THEN RAISE EXCEPTION 'incorrect intake receipt advanced'; END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET exact_evidence_checkpoint=jsonb_set(
   exact_evidence_checkpoint,'{intake_signal,raw_content_digest}',
   to_jsonb('sha256:'||encode(sha256(convert_to(to_json('fixture:unverified-saved-observation'::text)::text,'UTF8')),'hex')));

 IF public.reality_isolated_exact_employee_publication_v1(repeat('e',64),rev,'qualify_standing',msg) IS NOT NULL
 OR public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',jsonb_set(msg,'{qualification_scope,owner_id}',to_jsonb(other))) IS NOT NULL
 OR public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',jsonb_set(msg,'{qualification_scope,event_id}',to_jsonb(other))) IS NOT NULL
 OR public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',jsonb_set(msg,'{qualification_scope,source_identity}',to_jsonb('fixture:two'::text))) IS NOT NULL
 OR public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',jsonb_set(msg,'{qualification_scope,evidence_sha256}',to_jsonb(repeat('f',64)))) IS NOT NULL
 THEN RAISE EXCEPTION 'mismatched scope advanced'; END IF;
 IF (SELECT count(*) FROM reality_internal.owner_continuous_qualification_inbox_v1)<>0
 THEN RAISE EXCEPTION 'rejected request wrote intake'; END IF;
 got:=public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',msg);
 IF got->>'status' IS DISTINCT FROM 'EXACT_STANDING_QUALIFICATION_INPUT_RECORDED'
 OR got->'exact_observation_scope' IS DISTINCT FROM scope
 OR got->'independent_verification' IS DISTINCT FROM 'false'::jsonb
 OR got->'model_spend_authorized' IS DISTINCT FROM 'false'::jsonb
 OR got->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR got->'new_shift_started' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'exact acceptance did not match'; END IF;
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',msg-'qualification_scope') IS DISTINCT FROM got
 OR public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',msg) IS DISTINCT FROM got
 OR (SELECT count(*) FROM reality_internal.owner_continuous_qualification_inbox_v1)<>1
 OR (SELECT count(*) FROM reality_internal.owner_continuity_qualification_routes_v1)<>1
 THEN RAISE EXCEPTION 'duplicate wake changed durable state'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=false WHERE owner_id=actor;
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',msg) IS NOT NULL THEN RAISE EXCEPTION 'revoked standing grant advanced'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=true WHERE owner_id=actor;
 UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=evt;
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',msg) IS NOT NULL THEN RAISE EXCEPTION 'revoked source advanced'; END IF;
 UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=NULL WHERE event_id=evt;
 -- Force a route conflict after the proposed inbox insert. Catching its native exception must find no new inbox row.
 DELETE FROM reality_internal.owner_continuous_qualification_inbox_v1 WHERE owner_id=actor;
 UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET original_work_id='fixture:settled' WHERE owner_id=actor;
 BEGIN
  PERFORM public.reality_isolated_exact_employee_publication_v1(cap,rev,'qualify_standing',msg);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM <> 'STANDING_CONTINUITY_SCOPE_OR_STATE_CHANGED' THEN RAISE; END IF;
  collided:=true;
 END;
 IF NOT collided OR EXISTS(SELECT 1 FROM reality_internal.owner_continuous_qualification_inbox_v1)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 WHERE original_work_id='fixture:settled')
 THEN RAISE EXCEPTION 'conflict failed atomic rollback or touched settled work'; END IF;
END $fixture$;
ROLLBACK;
SELECT 'REALITY_NATIVE_STANDING_CHECKPOINT_FIXTURE_PASSED' AS result;
