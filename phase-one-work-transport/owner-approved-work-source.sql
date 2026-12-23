-- Isolate-only passive preparation. No Work source grant exists until the
-- existing exact batch owner consent transaction calls the private issuer.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regprocedure('reality_internal.queue_approved_archived_work_member_v1(uuid,text,text,text,text)') IS NULL
 OR to_regprocedure('extensions.hmac(bytea,bytea,text)') IS NULL
 THEN RAISE EXCEPTION 'EXACT_WORK_PASSIVE_PREPARATION_NOT_AVAILABLE'; END IF;
END $guard$;

CREATE TABLE reality_internal.isolate_work_batch_transport_proof_v1 (
 owner_id uuid NOT NULL,inventory_sha256 text NOT NULL,deployment_id text NOT NULL,
 manifest_sha256 text NOT NULL,readiness_sha256 text NOT NULL,scope_revision text NOT NULL,
 preview_origin text NOT NULL, vault_key_id uuid NOT NULL, receipt_sha256 text NOT NULL,
 transport_mode text NOT NULL CHECK(transport_mode IN ('PG_NET_EXACT_INGRESS','PREVIEW_NATIVE_QUEUE')),
 verified_at timestamptz NOT NULL,expires_at timestamptz NOT NULL,revoked_at timestamptz,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id),
 FOREIGN KEY(owner_id,inventory_sha256,deployment_id)
  REFERENCES reality_internal.isolate_work_backlog_batch_binding_v1(owner_id,inventory_sha256,deployment_id),
 CHECK(expires_at>verified_at)
);
ALTER TABLE reality_internal.isolate_work_batch_transport_proof_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_batch_transport_proof_v1 FROM PUBLIC,anon,authenticated,service_role;

-- Administrative passive registration only. The deployment must authenticate
-- a real transport round-trip and sign this *exact* proof with the preinstalled
-- Work delivery secret. The same key is never returned or read by Chat.
-- Canonical signed UTF-8 string uses newline delimiters and UTC unix seconds.
CREATE FUNCTION reality_internal.stage_signed_work_batch_transport_proof_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_manifest text,p_readiness text,
 p_scope text,p_origin text,p_vault uuid,p_observed bigint,p_expires bigint,p_receipt text,p_signature text,p_mode text
) RETURNS boolean LANGUAGE plpgsql SET search_path='' AS $proof$
DECLARE b reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 sec jsonb; at_time timestamptz:=clock_timestamp(); packet text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL OR p_vault IS NULL
 OR coalesce(p_inventory,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_deployment,'')!~'^dpl_[a-zA-Z0-9]{8,96}$'
 OR coalesce(p_manifest,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_readiness,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_scope,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_receipt,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_signature,'')!~'^[a-f0-9]{64}$'
 OR coalesce(p_mode,'') NOT IN ('PG_NET_EXACT_INGRESS','PREVIEW_NATIVE_QUEUE')
 OR coalesce(p_origin,'')!~'^https://[a-z0-9][a-z0-9-]{5,90}[.]vercel[.]app$'
 OR p_observed IS NULL OR p_expires IS NULL OR p_observed>extract(epoch FROM at_time)
 OR p_observed<extract(epoch FROM at_time)-300 OR p_expires<=extract(epoch FROM at_time)
 OR p_expires>p_observed+3600 THEN RETURN false; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
  'isolate-work-backlog-batch:'||p_owner::text,0));
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
 AND manifest_sha256=p_manifest AND readiness_sha256=p_readiness AND revoked_at IS NULL
 AND bound_at<=at_time AND expires_at>=to_timestamp(p_expires) FOR SHARE;
 IF NOT FOUND THEN RETURN false; END IF;
 sec:=reality_internal.ppf_employee_delivery_secret_v1(p_vault);
 IF coalesce(sec->>'seed','')!~'^[a-f0-9]{64}$' OR (p_mode='PG_NET_EXACT_INGRESS'
 AND coalesce(sec->>'preview_bypass','')!~'^[A-Za-z0-9._=-]{10,255}$')
 THEN RETURN false; END IF;
 packet:=concat_ws(chr(10),'reality-work-transport-round-trip-v1',p_owner::text,p_inventory,p_deployment,
 p_manifest,p_readiness,p_scope,p_origin,p_vault::text,p_observed::text,p_expires::text,p_receipt,p_mode);
 IF extensions.hmac(convert_to(packet,'UTF8'),decode(sec->>'seed','hex'),'sha256')<>decode(p_signature,'hex')
 OR (SELECT COUNT(*) FROM reality_internal.isolate_work_backlog_batch_consent_v1
  WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment)>0
 THEN RETURN false; END IF;
 INSERT INTO reality_internal.isolate_work_batch_transport_proof_v1(
   owner_id,inventory_sha256,deployment_id,manifest_sha256,readiness_sha256,scope_revision,
   preview_origin,vault_key_id,receipt_sha256,transport_mode,verified_at,expires_at)
 VALUES(p_owner,p_inventory,p_deployment,p_manifest,p_readiness,p_scope,p_origin,p_vault,p_receipt,p_mode,
 to_timestamp(p_observed),to_timestamp(p_expires))
 ON CONFLICT(owner_id,inventory_sha256,deployment_id) DO NOTHING;
 RETURN FOUND;
END $proof$;

-- This only returns current signed readiness for the already pinned batch.
-- It can be checked by the existing Chat card; it grants nothing.
CREATE FUNCTION reality_internal.has_current_work_batch_transport_proof_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_readiness text
) RETURNS boolean LANGUAGE sql SET search_path='' AS $read$
 SELECT EXISTS(
  SELECT FROM reality_internal.isolate_work_batch_transport_proof_v1 t
  JOIN reality_internal.isolate_work_backlog_batch_binding_v1 b
   USING(owner_id,inventory_sha256,deployment_id)
  WHERE t.owner_id=p_owner AND t.inventory_sha256=p_inventory AND t.deployment_id=p_deployment
  AND t.readiness_sha256=p_readiness AND t.readiness_sha256=b.readiness_sha256
  AND t.manifest_sha256=b.manifest_sha256 AND t.revoked_at IS NULL AND b.revoked_at IS NULL
  AND t.verified_at<=clock_timestamp() AND t.expires_at>clock_timestamp()
  AND b.bound_at<=clock_timestamp() AND b.expires_at>=t.expires_at FOR SHARE OF t,b NOWAIT
 );
$read$;

-- Issue a provider-specific parent scope only while a genuine batch approval
-- and matching original archive row are current. No routine delegation row.
CREATE FUNCTION reality_internal.issue_exact_archived_work_batch_source_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_member text
) RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $issue$
DECLARE
 c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 t reality_internal.isolate_work_batch_transport_proof_v1%ROWTYPE;
 b reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE;
 s reality_internal.external_observation_source_scope_v1%ROWTYPE;
 matched jsonb; ref text; rev text; eid uuid; exact_receipt text; at_time timestamptz:=clock_timestamp();
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_member !~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
 AND approval_receipt_sha256=p_approval AND approved_at<=at_time AND expires_at>at_time AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND OR NOT reality_internal.has_current_work_batch_transport_proof_v1(p_owner,p_inventory,p_deployment,c.readiness_sha256)
 THEN RETURN NULL; END IF;
 SELECT * INTO t FROM reality_internal.isolate_work_batch_transport_proof_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
 AND readiness_sha256=c.readiness_sha256 AND manifest_sha256=c.manifest_sha256
 AND revoked_at IS NULL AND expires_at>at_time FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_baseline_v1
 WHERE owner_id=p_owner AND source_inventory_sha256=p_inventory AND manifest_sha256=c.manifest_sha256 FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT item INTO matched FROM jsonb_array_elements(b.opaque_members) q(item)
 WHERE item->>0=p_member AND item->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED');
 IF NOT FOUND OR NOT EXISTS(
  SELECT FROM reality_internal.employee_discovery_observations_v1 d WHERE d.owner_id=p_owner
   AND 'sha256:'||encode(sha256(convert_to(d.source_identity,'UTF8')),'hex')=p_member
   AND d.evidence_sha256=matched->>1 AND d.source_family=matched->>2 AND d.disposition=matched->>3
   AND d.first_discovered_at=(matched->>4)::timestamptz
   AND NOT(d.qualified_job_created OR d.shift_authorized OR d.installation_authorized OR d.production_changed)
  FOR SHARE
 ) THEN RETURN NULL; END IF;
 ref:='provider:reality-employee-work:'||substring(p_member from 8);
 rev:='sha256:'||encode(sha256(convert_to(jsonb_build_array('work-batch-source-authority-v1',
  p_owner,p_inventory,p_deployment,p_approval,p_member,matched->>1,t.scope_revision,t.receipt_sha256)::text,'UTF8')),'hex');
 exact_receipt:=rev;
 SELECT x.event_id INTO eid FROM reality_internal.external_business_observation_outbox_v1 x
 WHERE x.owner_id=p_owner AND x.source_ref=ref AND x.provider_revision_sha256=rev FOR SHARE;
 IF FOUND THEN
  SELECT * INTO s FROM reality_internal.external_observation_source_scope_v1
   WHERE event_id=eid AND owner_id=p_owner AND source_ref=ref AND source_system='reality-employee-work'
    AND evidence_receipt_sha256=exact_receipt AND scope_revision=t.scope_revision
    AND employee_parent_event_id IS NULL AND grant_activated_at=c.approved_at
    AND employee_refresh_vault_key_id=t.vault_key_id AND employee_refresh_preview_origin=t.preview_origin
    AND revoked_at IS NULL AND expires_at>at_time AND expires_at<=least(c.expires_at,t.expires_at) FOR SHARE;
  RETURN CASE WHEN FOUND THEN eid END;
 END IF;
 eid:=gen_random_uuid();
 INSERT INTO reality_internal.external_business_observation_outbox_v1(
  event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
  evidence_receipt_sha256,known_at,observation
 ) VALUES(eid,exact_receipt,'reality-employee-work',p_owner,ref,rev,exact_receipt,at_time,'')
 ON CONFLICT(owner_id,source_ref,provider_revision_sha256) DO NOTHING;
 IF NOT FOUND THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.external_observation_source_scope_v1(
  event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,
  expires_at,employee_refresh_vault_key_id,employee_refresh_preview_origin)
 VALUES(eid,p_owner,'reality-employee-work',ref,exact_receipt,gen_random_uuid(),t.scope_revision,c.approved_at,
  least(c.expires_at,t.expires_at),t.vault_key_id,t.preview_origin);
 RETURN eid;
END $issue$;

REVOKE ALL ON FUNCTION reality_internal.stage_signed_work_batch_transport_proof_v1(
 uuid,text,text,text,text,text,text,uuid,bigint,bigint,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION reality_internal.has_current_work_batch_transport_proof_v1(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION reality_internal.issue_exact_archived_work_batch_source_v1(uuid,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Replace only the archive-specific source-selection stanza. Ordinary Work
-- keeps its standing-delegation checks. The archive event authorization
-- itself remains fenced in the existing source-read + publication paths.
DO $patch$
DECLARE f regprocedure; base text; revised text; before_text text; after_text text;
BEGIN
 f:='reality_internal.queue_approved_archived_work_member_v1(uuid,text,text,text,text)'::regprocedure;
 base:=pg_get_functiondef(f);
 before_text:=$old$ SELECT * INTO g FROM reality_internal.external_observation_source_scope_v1 parent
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
 IF NOT FOUND THEN RETURN NULL; END IF;$old$;
 after_text:=$new$ SELECT * INTO g FROM reality_internal.external_observation_source_scope_v1 parent
 WHERE parent.event_id=reality_internal.issue_exact_archived_work_batch_source_v1(
  p_owner,p_inventory,p_deployment,p_approval,p_member)
 AND parent.owner_id=p_owner AND parent.source_system='reality-employee-work' AND parent.source_ref=ref
 AND parent.employee_parent_event_id IS NULL AND parent.revoked_at IS NULL AND parent.expires_at>clock_timestamp()
 FOR SHARE OF parent;
 IF NOT FOUND THEN RETURN NULL; END IF;
 until_time:=least(c.expires_at,g.expires_at);$new$;
 revised:=replace(base,before_text,after_text);
 IF revised=base THEN RAISE EXCEPTION 'EXACT_WORK_ISSUER_SPLICE_NOT_FOUND'; END IF;
 -- Separate the VOLATILE issuer from the read SQL statement: on the first
 -- approval a read snapshot must see the parent the issuer just inserted.
 revised:=replace(revised,' at_time timestamptz;', ' parent_id uuid; direct_queue boolean; at_time timestamptz;');
 revised:=replace(revised,
  $old$ sec:=reality_internal.ppf_employee_delivery_secret_v1(g.employee_refresh_vault_key_id);
 IF coalesce(sec->>'seed','')!~'^[a-f0-9]{64}$'
 OR coalesce(sec->>'preview_bypass','')!~'^[A-Za-z0-9._=-]{10,255}$'$old$,
  $new$ SELECT transport_mode='PREVIEW_NATIVE_QUEUE' INTO STRICT direct_queue
 FROM reality_internal.isolate_work_batch_transport_proof_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment;
 sec:=reality_internal.ppf_employee_delivery_secret_v1(g.employee_refresh_vault_key_id);
 IF coalesce(sec->>'seed','')!~'^[a-f0-9]{64}$'
 OR (NOT direct_queue AND coalesce(sec->>'preview_bypass','')!~'^[A-Za-z0-9._=-]{10,255}$')$new$);
 revised:=replace(revised,
  $old$ notice:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION'$old$,
  $new$ IF direct_queue THEN
  RETURN jsonb_build_object('status','ARCHIVED_WORK_INGRESS_STAGED','event_id',e.event_id,
   'evidence_receipt_sha256',receipt,'execution_authorized',false);
 END IF;
 notice:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION'$new$);
 IF strpos(revised,'ARCHIVED_WORK_INGRESS_STAGED')=0 OR strpos(revised,'NOT direct_queue')=0
 THEN RAISE EXCEPTION 'EXACT_WORK_DIRECT_QUEUE_SPLICE_NOT_FOUND'; END IF;
 before_text:=$old$ SELECT * INTO g FROM reality_internal.external_observation_source_scope_v1 parent
 WHERE parent.event_id=reality_internal.issue_exact_archived_work_batch_source_v1(
  p_owner,p_inventory,p_deployment,p_approval,p_member)$old$;
 after_text:=$new$ parent_id:=reality_internal.issue_exact_archived_work_batch_source_v1(
  p_owner,p_inventory,p_deployment,p_approval,p_member);
 SELECT * INTO g FROM reality_internal.external_observation_source_scope_v1 parent
 WHERE parent.event_id=parent_id$new$;
 IF strpos(revised,before_text)=0 OR strpos(revised,'parent_id uuid;')=0 THEN RAISE EXCEPTION 'EXACT_WORK_PARENT_SPLICE_NOT_FOUND'; END IF;
 EXECUTE replace(revised,before_text,after_text);
  
 f:='public.reality_isolated_exact_employee_publication_v1(text,text,text,jsonb)'::regprocedure;
 base:=pg_get_functiondef(f);
 before_text:=$old$ ) OR (NOT EXISTS(
  SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g
   WHERE g.owner_id=e.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND g.enabled AND g.activated_at=w.grant_activated_at AND g.expires_at>clock_timestamp()
   FOR SHARE OF g
 ) AND NOT reality_internal.exact_employee_evidence_event_is_current_v1(e.owner_id,e.event_id,e.evidence_receipt_sha256,
  w.scope_id,w.scope_revision,w.grant_activated_at)) OR e.observation$old$;
 after_text:=$new$ ) OR (CASE WHEN EXISTS(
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
     AND g.enabled AND g.activated_at=w.grant_activated_at AND g.expires_at>clock_timestamp()
    FOR SHARE OF g
   ) AND NOT reality_internal.exact_employee_evidence_event_is_current_v1(e.owner_id,e.event_id,e.evidence_receipt_sha256,
    w.scope_id,w.scope_revision,w.grant_activated_at)
  ) END) OR e.observation$new$;
 revised:=replace(base,before_text,after_text);
 IF revised=base THEN RAISE EXCEPTION 'EXACT_ARCHIVED_PUBLICATION_SPLICE_NOT_FOUND'; END IF;
 EXECUTE revised;

 -- Revoking the deployed transport proof also fences checkpoint claim/read,
 -- not just the queue ingress. Non-batch source paths do not consult it.
 f:='reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)'::regprocedure;
 base:=pg_get_functiondef(f);
 before_text:=$old$      AND t.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF c,t NOWAIT$old$;
 after_text:=$new$      AND t.expires_at>pg_catalog.clock_timestamp()
      AND reality_internal.has_current_work_batch_transport_proof_v1(
       c.owner_id,c.inventory_sha256,c.deployment_id,c.readiness_sha256)
      FOR SHARE OF c,t NOWAIT$new$;
 revised:=replace(base,before_text,after_text);
 IF revised=base THEN RAISE EXCEPTION 'EXACT_WORK_SOURCE_PROOF_SPLICE_NOT_FOUND'; END IF;
 EXECUTE revised;

 f:='reality_internal.dispatch_approved_isolate_work_batch_v1()'::regprocedure;
 base:=pg_get_functiondef(f);
 before_text:=$old$('ARCHIVED_WORK_INGRESS_SUBMITTED','ARCHIVED_WORK_ALREADY_PUBLISHED')$old$;
 after_text:=$new$('ARCHIVED_WORK_INGRESS_SUBMITTED','ARCHIVED_WORK_INGRESS_STAGED','ARCHIVED_WORK_ALREADY_PUBLISHED')$new$;
 revised:=replace(base,before_text,after_text);
 IF revised=base THEN RAISE EXCEPTION 'EXACT_WORK_DISPATCH_SPLICE_NOT_FOUND'; END IF;
 EXECUTE revised;

 -- Disable the existing owner card until exact signed Work transport proof
 -- qualifies for the already independently verified batch binding.
 f:='public.reality_isolate_work_backlog_batch_consent_v1(uuid,text,text,text,text)'::regprocedure;
 base:=pg_get_functiondef(f);
 before_text:=$old$ AND deployment_id=p_deployment AND bound_at<=at_time AND expires_at>at_time AND revoked_at IS NULL FOR SHARE;
 SELECT count(*) INTO settled_count$old$;
 after_text:=$new$ AND deployment_id=p_deployment AND bound_at<=at_time AND expires_at>at_time AND revoked_at IS NULL FOR SHARE;
 IF bind.owner_id IS NOT NULL THEN
  IF NOT reality_internal.has_current_work_batch_transport_proof_v1(
   p_owner,b.source_inventory_sha256,p_deployment,bind.readiness_sha256)
  THEN bind:=NULL;
  ELSE
   SELECT least(bind.expires_at,t.expires_at) INTO bind.expires_at
   FROM reality_internal.isolate_work_batch_transport_proof_v1 t
   WHERE t.owner_id=p_owner AND t.inventory_sha256=b.source_inventory_sha256 AND t.deployment_id=p_deployment;
  END IF;
 END IF;
 SELECT count(*) INTO settled_count$new$;
 revised:=replace(base,before_text,after_text);
 IF revised=base THEN RAISE EXCEPTION 'EXACT_WORK_CHAT_PROOF_SPLICE_NOT_FOUND'; END IF;
 EXECUTE revised;
END $patch$;

-- Invite only the authenticated Preview server to dispatch canonical pending
-- notices, not a caller-supplied direct event. No secret leaves the isolate.
CREATE FUNCTION public.reality_read_approved_archived_work_notices_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_after_event uuid DEFAULT NULL
) RETURNS SETOF jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' AS $notices$
 SELECT jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',e.owner_id,
  'source_ref',e.source_ref,'event_id',e.event_id,'evidence_receipt_sha256',e.evidence_receipt_sha256)
 FROM reality_internal.archived_work_event_approval_v1 link
 JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=link.event_id
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
  ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=
     (link.owner_id,link.inventory_sha256,link.deployment_id,link.approval_receipt_sha256)
 JOIN reality_internal.isolate_work_batch_transport_proof_v1 t
  ON (t.owner_id,t.inventory_sha256,t.deployment_id)=
     (c.owner_id,c.inventory_sha256,c.deployment_id)
 WHERE reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE
 AND link.owner_id=p_owner AND link.inventory_sha256=p_inventory AND link.deployment_id=p_deployment
 AND link.approval_receipt_sha256=p_approval AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
 AND t.transport_mode='PREVIEW_NATIVE_QUEUE' AND t.revoked_at IS NULL AND t.expires_at>clock_timestamp()
 AND e.owner_id=p_owner AND e.source_provider='reality-employee-work' AND e.published_at IS NULL
 AND e.event_id>coalesce(p_after_event,'00000000-0000-0000-0000-000000000000'::uuid)
 AND EXISTS(SELECT FROM reality_internal.read_external_observation_source_scope_v1(
  e.event_id,e.owner_id,e.evidence_receipt_sha256))
 ORDER BY e.event_id LIMIT 8 FOR SHARE OF e,c,t NOWAIT;
$notices$;
REVOKE ALL ON FUNCTION public.reality_read_approved_archived_work_notices_v1(uuid,text,text,text,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_approved_archived_work_notices_v1(uuid,text,text,text,uuid) TO service_role;
COMMIT;
