-- Private bridge only. Install in the isolate as part of the package after
-- qualification. No grant, delegation, consent or provider effect is created.
BEGIN;
DO $guard$
BEGIN
 IF current_user <> 'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex')
      FROM pg_catalog.pg_proc
      WHERE oid='reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)'::regprocedure)
    IS DISTINCT FROM 'a9d438b900f7735c5ea1b0f7eb94aba258c7e5cc35029223f9159009f3be1703'
 THEN RAISE EXCEPTION 'PINNED_ISOLATE_REQUIRED'; END IF;
END $guard$;

CREATE TABLE reality_internal.archived_work_event_approval_v1 (
 event_id uuid PRIMARY KEY REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 owner_id uuid NOT NULL, inventory_sha256 text NOT NULL, deployment_id text NOT NULL,
 approval_receipt_sha256 text NOT NULL,
 FOREIGN KEY(owner_id,inventory_sha256,deployment_id)
  REFERENCES reality_internal.isolate_work_backlog_batch_consent_v1(owner_id,inventory_sha256,deployment_id)
);
ALTER TABLE reality_internal.archived_work_event_approval_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.archived_work_event_approval_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_external_observation_source_scope_v1(p_event uuid, p_owner uuid, p_receipt text)
 RETURNS TABLE(scope_id uuid, scope_revision text, grant_activated_at timestamp with time zone, expires_at timestamp with time zone, calendar_connection_id uuid)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a reality_internal.external_business_observation_outbox_v1%rowtype;
BEGIN
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 e
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.evidence_receipt_sha256=p_receipt;
 IF NOT FOUND THEN RETURN; END IF;
 IF a.source_provider='google-calendar' THEN
  RETURN QUERY SELECT w.channel_id,w.channel_revision,w.grant_activated_at,w.expires_at,w.connection_id
  FROM reality_internal.calendar_evidence_wake_v1 q
  JOIN reality_internal.calendar_evidence_watch_v1 w ON w.channel_id=q.channel_id
  WHERE q.wake_sha256=a.intake_wake_sha256 AND w.owner_id=a.owner_id
   AND q.envelope->>'channel_revision'=w.channel_revision AND w.revoked_at IS NULL
   AND w.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF w NOWAIT;
 ELSE
  RETURN QUERY SELECT b.scope_id,b.scope_revision,b.grant_activated_at,b.expires_at,NULL::uuid
  FROM reality_internal.external_observation_source_scope_v1 b
  WHERE b.event_id=a.event_id AND b.owner_id=a.owner_id AND b.source_system=a.source_provider
   AND b.source_ref=a.source_ref AND b.evidence_receipt_sha256=a.evidence_receipt_sha256
   AND pg_catalog.starts_with(a.source_ref,'provider:'||b.source_system||':')
   AND pg_catalog.length(a.source_ref)>pg_catalog.length('provider:'||b.source_system||':')
   AND b.revoked_at IS NULL AND b.expires_at>pg_catalog.clock_timestamp()
   AND NOT EXISTS (
    SELECT 1 FROM reality_internal.archived_work_event_approval_v1 link
    WHERE link.event_id=b.event_id AND NOT EXISTS (
     SELECT 1 FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
     JOIN reality_internal.isolate_work_backlog_batch_binding_v1 t
      USING(owner_id,inventory_sha256,deployment_id)
     WHERE c.owner_id=b.owner_id AND c.owner_id=link.owner_id
      AND c.inventory_sha256=link.inventory_sha256 AND c.deployment_id=link.deployment_id
      AND c.approval_receipt_sha256=link.approval_receipt_sha256
      AND c.manifest_sha256=t.manifest_sha256 AND c.readiness_sha256=t.readiness_sha256
      AND c.revoked_at IS NULL AND c.approved_at<=pg_catalog.clock_timestamp()
      AND c.expires_at>pg_catalog.clock_timestamp()
      AND t.revoked_at IS NULL AND t.bound_at<=pg_catalog.clock_timestamp()
      AND t.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF c,t NOWAIT
    )
   )
   AND (b.employee_parent_event_id IS NULL OR EXISTS (
    SELECT 1 FROM reality_internal.external_observation_source_scope_v1 parent
    WHERE parent.event_id=b.employee_parent_event_id AND parent.owner_id=b.owner_id
     AND parent.source_system=b.source_system AND parent.source_ref=b.source_ref
     AND parent.scope_id=b.scope_id AND parent.scope_revision=b.scope_revision
     AND parent.grant_activated_at=b.grant_activated_at AND parent.revoked_at IS NULL
     AND parent.employee_refresh_vault_key_id IS NOT NULL
     AND parent.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF parent NOWAIT
   )) FOR SHARE OF b NOWAIT;
 END IF;
END $function$;

CREATE FUNCTION reality_internal.queue_approved_archived_work_member_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_member text
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $bridge$
DECLARE
 b reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE;
 c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 t reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 d reality_internal.employee_discovery_observations_v1%ROWTYPE;
 g reality_internal.external_observation_source_scope_v1%ROWTYPE;
 e reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 s reality_internal.external_observation_source_scope_v1%ROWTYPE;
 at_time timestamptz; until_time timestamptz; matched jsonb; sec jsonb;
 ref text; rev text; receipt text; cap text; projection text; notice jsonb;
 queued boolean;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR coalesce(p_inventory,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_approval,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_member,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_deployment,'')!~'^dpl_[A-Za-z0-9]{8,96}$' THEN RETURN NULL; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
  'isolate-work-backlog-batch:'||p_owner::text,0));
 at_time:=clock_timestamp();
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_baseline_v1
 WHERE owner_id=p_owner AND source_inventory_sha256=p_inventory FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO t FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
  AND manifest_sha256=b.manifest_sha256 AND bound_at<=at_time AND expires_at>at_time
  AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
  AND manifest_sha256=b.manifest_sha256 AND readiness_sha256=t.readiness_sha256
  AND approval_receipt_sha256=p_approval AND approved_at>=t.bound_at AND approved_at<=at_time
  AND expires_at>at_time AND expires_at<=t.expires_at AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT item INTO matched FROM jsonb_array_elements(b.opaque_members) q(item)
 WHERE item->>0=p_member;
 IF NOT FOUND OR (SELECT count(*) FROM jsonb_array_elements(b.opaque_members) q(item)
 WHERE item->>0=p_member)<>1 THEN RETURN NULL; END IF;
 IF matched->>3 NOT IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
 THEN RETURN NULL; END IF;
 SELECT * INTO d FROM reality_internal.employee_discovery_observations_v1
 WHERE owner_id=p_owner
 AND 'sha256:'||encode(sha256(convert_to(source_identity,'UTF8')),'hex')=p_member
 AND evidence_sha256=matched->>1 AND source_family=matched->>2 AND disposition=matched->>3
 AND first_discovered_at=(matched->>4)::timestamptz AND first_discovered_at<=at_time
 AND (source_family='GITHUB_ISSUE' OR source_observed_at<=at_time)
 AND NOT(qualified_job_created OR shift_authorized OR installation_authorized OR production_changed)
 FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 ref:='provider:reality-employee-work:'||substring(p_member from 8);
 rev:=reality_internal.ppf_employee_material_revision_v1(d);
 SELECT * INTO g FROM reality_internal.external_observation_source_scope_v1 parent
 WHERE parent.owner_id=p_owner AND parent.source_ref=ref AND parent.source_system='reality-employee-work'
 AND parent.employee_parent_event_id IS NULL AND parent.employee_refresh_vault_key_id IS NOT NULL
 AND parent.employee_refresh_preview_origin ~ '^https://[a-z0-9][a-z0-9-]{5,90}[.]vercel[.]app$'
 AND parent.revoked_at IS NULL AND parent.grant_activated_at<=at_time AND parent.expires_at>at_time
 ORDER BY parent.grant_activated_at DESC,parent.event_id LIMIT 1 FOR SHARE OF parent;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT least(c.expires_at,g.expires_at,del.expires_at) INTO until_time
 FROM reality_internal.owner_routine_delegations_v1 del
 WHERE del.owner_id=p_owner AND del.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  AND del.enabled AND del.activated_at=g.grant_activated_at AND del.expires_at>at_time FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 sec:=reality_internal.ppf_employee_delivery_secret_v1(g.employee_refresh_vault_key_id);
 IF coalesce(sec->>'seed','')!~'^[a-f0-9]{64}$'
 OR coalesce(sec->>'preview_bypass','')!~'^[A-Za-z0-9._=-]{10,255}$'
 THEN RETURN NULL; END IF;
 -- The receipt stays native-compatible and exact to the current approved parent.
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array(p_owner,ref,rev,g.event_id)::text,'UTF8')),'hex');
 SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1 x
 WHERE x.owner_id=p_owner AND x.source_ref=ref AND x.provider_revision_sha256=rev FOR UPDATE;
 IF NOT FOUND THEN
  INSERT INTO reality_internal.external_business_observation_outbox_v1(
   event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
   evidence_receipt_sha256,effective_at,known_at,observation)
  VALUES(gen_random_uuid(),receipt,'reality-employee-work',p_owner,ref,rev,receipt,
   CASE WHEN d.source_family<>'GITHUB_ISSUE' THEN d.source_observed_at END,at_time,'')
  ON CONFLICT (owner_id,source_ref,provider_revision_sha256) DO NOTHING RETURNING * INTO e;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 IF e.source_provider<>'reality-employee-work' OR e.event_id=g.event_id THEN RETURN NULL; END IF;
 cap:=encode(sha256(convert_to('reality-employee-work:'||(sec->>'seed')||':'||e.event_id::text,'UTF8')),'hex');
 SELECT * INTO s FROM reality_internal.external_observation_source_scope_v1
 WHERE event_id=e.event_id FOR SHARE;
 IF NOT FOUND THEN
  -- Retain the reserved event identity, but an unpublished, unscoped, empty
  -- reservation is not an evidence packet or an approval receipt.
  IF e.published_at IS NOT NULL OR e.observation IS DISTINCT FROM ''
  OR EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1 u WHERE u.event_id=e.event_id)
  THEN RETURN NULL; END IF;
  UPDATE reality_internal.external_business_observation_outbox_v1
  SET intake_wake_sha256=receipt,evidence_receipt_sha256=receipt,known_at=at_time,
      effective_at=CASE WHEN d.source_family<>'GITHUB_ISSUE' THEN d.source_observed_at END
  WHERE event_id=e.event_id RETURNING * INTO e;
  INSERT INTO reality_internal.external_observation_source_scope_v1(
   event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
   grant_activated_at,expires_at,business_delivery_capability_sha256,employee_parent_event_id)
  VALUES(e.event_id,p_owner,'reality-employee-work',ref,receipt,g.scope_id,g.scope_revision,
   g.grant_activated_at,until_time,'sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'),g.event_id);
  INSERT INTO reality_internal.archived_work_event_approval_v1 VALUES(e.event_id,p_owner,p_inventory,p_deployment,p_approval);
  projection:=reality_internal.read_ppf_exact_employee_evidence_v1(e.event_id,p_owner,ref,rev,at_time);
  IF projection IS NULL THEN RAISE EXCEPTION 'ARCHIVED_WORK_PROJECTION_UNCONFIRMED'; END IF;
  UPDATE reality_internal.external_business_observation_outbox_v1
  SET observation=projection WHERE event_id=e.event_id RETURNING * INTO e;
 ELSE
  -- No mutation to prior admitted evidence or reuse after its authorization changed.
  IF NOT EXISTS (SELECT FROM reality_internal.archived_work_event_approval_v1 link
    WHERE link.event_id=e.event_id AND link.owner_id=p_owner AND link.inventory_sha256=p_inventory
      AND link.deployment_id=p_deployment AND link.approval_receipt_sha256=p_approval)
  OR e.evidence_receipt_sha256 IS DISTINCT FROM receipt OR e.observation IS NULL OR e.observation=''
  OR s.employee_parent_event_id IS DISTINCT FROM g.event_id OR s.owner_id IS DISTINCT FROM p_owner
  OR s.source_ref IS DISTINCT FROM ref OR s.source_system IS DISTINCT FROM 'reality-employee-work'
  OR s.scope_revision IS DISTINCT FROM g.scope_revision OR s.evidence_receipt_sha256 IS DISTINCT FROM receipt
  OR s.revoked_at IS NOT NULL OR s.expires_at<=clock_timestamp()
  OR s.business_delivery_capability_sha256 IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex')
  OR e.observation IS DISTINCT FROM
    reality_internal.read_ppf_exact_employee_evidence_v1(e.event_id,p_owner,ref,rev,e.known_at)
  THEN RETURN NULL; END IF;
 END IF;
 IF until_time<=clock_timestamp() THEN RAISE EXCEPTION 'ARCHIVED_WORK_AUTHORITY_EXPIRED'; END IF;
 IF e.published_at IS NOT NULL THEN
  RETURN jsonb_build_object('status','ARCHIVED_WORK_ALREADY_PUBLISHED','event_id',e.event_id,
   'evidence_receipt_sha256',receipt,'execution_authorized',false);
 END IF;
 notice:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',p_owner,'source_ref',ref,
  'event_id',e.event_id,'evidence_receipt_sha256',receipt);
 BEGIN
  queued:=reality_internal.ppf_queue_employee_ingress_v1(g.employee_refresh_preview_origin,notice,cap,sec->>'preview_bypass');
 EXCEPTION WHEN connection_exception OR external_routine_exception THEN queued:=false;
 END;
 RETURN jsonb_build_object('status',CASE WHEN queued
  THEN 'ARCHIVED_WORK_INGRESS_SUBMITTED' ELSE 'ARCHIVED_WORK_INGRESS_RETRYABLE' END,'event_id',e.event_id,
  'evidence_receipt_sha256',receipt,'execution_authorized',false);
END $bridge$;

REVOKE ALL ON FUNCTION reality_internal.queue_approved_archived_work_member_v1(uuid,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
