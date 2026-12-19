-- Extend the existing exact source grant, never the model delegation.
-- No authority, Vault value, preview configuration or publication is installed by this file.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS employee_refresh_vault_key_id uuid,
 ADD COLUMN IF NOT EXISTS employee_refresh_preview_origin text,
 ADD COLUMN IF NOT EXISTS employee_parent_event_id uuid REFERENCES reality_internal.external_observation_source_scope_v1(event_id);

CREATE OR REPLACE FUNCTION reality_internal.read_external_observation_source_scope_v1(
 p_event uuid,p_owner uuid,p_receipt text
) RETURNS TABLE(scope_id uuid,scope_revision text,grant_activated_at timestamptz,
 expires_at timestamptz,calendar_connection_id uuid)
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $src$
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
END $src$;
REVOKE ALL ON FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Private trusted transport. UUID references an existing isolate Vault
-- secret; the value never enters an outbox row, response, model, or log.
CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(p_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $secret$
DECLARE value jsonb;
BEGIN
 SELECT decrypted_secret::jsonb INTO value FROM vault.decrypted_secrets WHERE id=p_id;
 RETURN value;
END $secret$;
REVOKE ALL ON FUNCTION reality_internal.ppf_employee_delivery_secret_v1(uuid)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.ppf_queue_employee_ingress_v1(
 p_origin text,p_notice jsonb,p_capability text,p_bypass text
) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path='' AS $send$
DECLARE request_id bigint;
BEGIN
 IF p_origin IS NULL OR p_origin !~ '^https://[a-z0-9][a-z0-9-]{5,90}[.]vercel[.]app$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_bypass,'') !~ '^[A-Za-z0-9._=-]{10,300}$'
 THEN RETURN false; END IF;
 SELECT net.http_post(url:=p_origin||'/api/reality/isolated-employee-evidence-ingress',
  body:=p_notice,headers:=jsonb_build_object('Authorization','Bearer '||p_capability,
   'Content-Type','application/json','x-vercel-protection-bypass',p_bypass),timeout_milliseconds:=15000)
 INTO request_id;
 RETURN coalesce(request_id>0,false);
END $send$;
REVOKE ALL ON FUNCTION reality_internal.ppf_queue_employee_ingress_v1(text,jsonb,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_save_to_external_observation_v1()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $save$
DECLARE
 before_row reality_internal.employee_discovery_observations_v1;
 g reality_internal.external_observation_source_scope_v1;
 e reality_internal.external_business_observation_outbox_v1;
 change text; ref text; rev text; at_time timestamptz; cap text; secret jsonb; expiry timestamptz;
 r text; projection text; notice jsonb; queued boolean;
BEGIN
 IF TG_OP='UPDATE' THEN before_row:=OLD; END IF;
 change:=reality_internal.classify_ppf_employee_change_v1(before_row,NEW);
 IF change NOT IN ('CANDIDATE_NEW_EVIDENCE','CANDIDATE_CHANGED_EVIDENCE','IGNORE_UNCHANGED_EVIDENCE')
 THEN RETURN NEW; END IF;
 ref:='provider:reality-employee-work:'||encode(sha256(convert_to(NEW.source_identity,'UTF8')),'hex');
 -- Only a separately approved, exact source row may enroll later revisions.
 -- A model allowance, a GitHub grant, and derived child rows cannot do it.
 SELECT * INTO g FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.owner_id=NEW.owner_id AND s.source_ref=ref AND s.source_system='reality-employee-work'
  AND s.employee_refresh_vault_key_id IS NOT NULL
  AND s.employee_refresh_preview_origin ~ '^https://[a-z0-9][a-z0-9-]{5,90}[.]vercel[.]app$'
  AND s.employee_parent_event_id IS NULL AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
 ORDER BY s.grant_activated_at DESC,s.event_id LIMIT 1 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NEW; END IF;
 SELECT least(d.expires_at,g.expires_at) INTO expiry FROM reality_internal.owner_routine_delegations_v1 d
 WHERE d.owner_id=g.owner_id AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND d.enabled
  AND d.activated_at=g.grant_activated_at AND d.expires_at>clock_timestamp() FOR SHARE OF d;
 IF NOT FOUND THEN RETURN NEW; END IF;
 secret:=reality_internal.ppf_employee_delivery_secret_v1(g.employee_refresh_vault_key_id);
 IF coalesce(secret->>'seed','') !~ '^[a-f0-9]{64}$'
  OR coalesce(secret->>'preview_bypass','') !~ '^[A-Za-z0-9._=-]{10,300}$' THEN RETURN NEW; END IF;
 rev:=reality_internal.ppf_employee_material_revision_v1(NEW);
 at_time:=clock_timestamp();
 IF expiry<=at_time OR NEW.first_discovered_at>at_time OR
  (NEW.source_family<>'GITHUB_ISSUE' AND NEW.source_observed_at>at_time)
 THEN RETURN NEW; END IF;
 SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE a.owner_id=g.owner_id AND a.source_ref=ref AND a.provider_revision_sha256=rev;
 IF NOT FOUND AND change='IGNORE_UNCHANGED_EVIDENCE' THEN RETURN NEW; END IF;
 IF e.event_id IS NULL THEN
  e.event_id:=gen_random_uuid();
  r:='sha256:'||encode(sha256(convert_to(jsonb_build_array(g.owner_id,ref,rev,g.event_id)::text,'UTF8')),'hex');
  cap:=encode(sha256(convert_to('reality-employee-work:'||(secret->>'seed')||':'||e.event_id::text,'UTF8')),'hex');
  INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,effective_at,known_at,observation)
   VALUES(e.event_id,r,'reality-employee-work',g.owner_id,ref,rev,r,
    CASE WHEN NEW.source_family<>'GITHUB_ISSUE' THEN NEW.source_observed_at END,at_time,'')
   ON CONFLICT(owner_id,source_ref,provider_revision_sha256) DO NOTHING RETURNING * INTO e;
  IF NOT FOUND THEN RETURN NEW; END IF;
  INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
    grant_activated_at,expires_at,business_delivery_capability_sha256,employee_parent_event_id)
   VALUES(e.event_id,g.owner_id,'reality-employee-work',ref,r,g.scope_id,g.scope_revision,
    g.grant_activated_at,expiry,'sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'),g.event_id);
  projection:=reality_internal.read_ppf_exact_employee_evidence_v1(e.event_id,g.owner_id,ref,rev,at_time);
  IF projection IS NULL THEN RAISE EXCEPTION 'EXACT_EMPLOYEE_SAVE_PROJECTION_UNCONFIRMED'; END IF;
  UPDATE reality_internal.external_business_observation_outbox_v1 SET observation=projection WHERE event_id=e.event_id;
 END IF;
 IF e.published_at IS NOT NULL OR NOT EXISTS(
  SELECT 1 FROM reality_internal.external_observation_source_scope_v1 s
  WHERE s.event_id=e.event_id AND s.employee_parent_event_id=g.event_id
   AND s.owner_id=g.owner_id AND s.scope_revision=g.scope_revision AND s.revoked_at IS NULL
   AND s.expires_at>clock_timestamp()
 ) THEN RETURN NEW; END IF;
 cap:=encode(sha256(convert_to('reality-employee-work:'||(secret->>'seed')||':'||e.event_id::text,'UTF8')),'hex');
 notice:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',g.owner_id,
  'source_ref',ref,'event_id',e.event_id,'evidence_receipt_sha256',e.evidence_receipt_sha256);
 -- The outbox is durable even when the HTTP acceptance is not yet known.
 -- No acknowledgement is written here; only the queue publisher can do it.
 BEGIN
  queued:=reality_internal.ppf_queue_employee_ingress_v1(g.employee_refresh_preview_origin,notice,cap,secret->>'preview_bypass');
 EXCEPTION WHEN connection_exception OR external_routine_exception THEN
  -- The employee save and original pending receipt remain available.
  NULL;
 END;
 RETURN NEW;
END $save$;
REVOKE ALL ON FUNCTION reality_internal.ppf_employee_save_to_external_observation_v1()
 FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS ppf_employee_save_to_external_observation_v1 ON reality_internal.employee_discovery_observations_v1;
CREATE TRIGGER ppf_employee_save_to_external_observation_v1
 AFTER INSERT OR UPDATE ON reality_internal.employee_discovery_observations_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.ppf_employee_save_to_external_observation_v1();
