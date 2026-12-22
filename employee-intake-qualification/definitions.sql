CREATE OR REPLACE FUNCTION reality_internal.classify_ppf_employee_change_v1(p_before reality_internal.employee_discovery_observations_v1, p_after reality_internal.employee_discovery_observations_v1)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
DECLARE
 old_current boolean:=coalesce((p_before).disposition IN
   ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED'),false);
 new_current boolean:=coalesce((p_after).disposition IN
   ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED'),false);
BEGIN
 IF (p_before).owner_id IS NOT NULL AND (p_after).owner_id IS NOT NULL
  AND ((p_before).owner_id,(p_before).source_identity,(p_before).source_family)
   IS DISTINCT FROM ((p_after).owner_id,(p_after).source_identity,(p_after).source_family)
 THEN RETURN 'HOLD_IDENTITY_CHANGED'; END IF;
 IF coalesce((p_after).qualified_job_created OR (p_after).shift_authorized
  OR (p_after).installation_authorized OR (p_after).production_changed,false)
 THEN RETURN 'HOLD_NOT_EVIDENCE_ONLY'; END IF;
 -- Withdrawal is a continuity signal, not a fresh investigation candidate.
 IF NOT new_current THEN
  RETURN CASE WHEN old_current THEN 'WITHDRAW_PRIOR_EVIDENCE' ELSE 'IGNORE_NO_CURRENT_EVIDENCE' END;
 END IF;
 IF (p_before).owner_id IS NULL THEN RETURN 'CANDIDATE_NEW_EVIDENCE'; END IF;
 IF (p_after).source_observed_at<(p_before).source_observed_at THEN RETURN 'IGNORE_OLDER_SOURCE'; END IF;
 -- Issue and PR inventory digests cover the entire provider snapshot, not
 -- the individual row. Issue observed-at is scan time; PR has provider
 -- updated-at. Never fan out another item's change across unchanged rows.
 IF ((p_after).employee,(p_after).source_ref,btrim((p_after).title))
     IS DISTINCT FROM ((p_before).employee,(p_before).source_ref,btrim((p_before).title))
  OR ((p_after).source_family='GITHUB_PULL_REQUEST'
      AND (p_after).source_observed_at>(p_before).source_observed_at)
  OR ((p_after).source_family NOT IN ('GITHUB_ISSUE','GITHUB_PULL_REQUEST')
      AND (p_after).evidence_sha256 IS DISTINCT FROM (p_before).evidence_sha256)
 THEN RETURN 'CANDIDATE_CHANGED_EVIDENCE'; END IF;
 IF old_current AND (p_after).disposition IS DISTINCT FROM (p_before).disposition
 THEN RETURN 'RECHECK_FRESHNESS_ONLY'; END IF;
 RETURN 'IGNORE_UNCHANGED_EVIDENCE';
END $function$;
CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_material_revision_v1(p_row reality_internal.employee_discovery_observations_v1)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 SELECT CASE WHEN (p_row).owner_id IS NULL THEN NULL ELSE
 'sha256:'||encode(sha256(convert_to(jsonb_build_array(
  'ppf-employee-material-v1',(p_row).owner_id,(p_row).source_identity,
  (p_row).source_family,(p_row).employee,(p_row).source_ref,btrim((p_row).title),
  (p_row).disposition,(p_row).first_discovered_at AT TIME ZONE 'UTC',
  CASE WHEN (p_row).source_family <> 'GITHUB_ISSUE'
    THEN (p_row).source_observed_at AT TIME ZONE 'UTC' END,
  CASE WHEN (p_row).source_family NOT IN ('GITHUB_ISSUE','GITHUB_PULL_REQUEST')
    THEN (p_row).evidence_sha256 END
 )::text,'UTF8')),'hex') END;
$function$;
CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_save_to_external_observation_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  OR coalesce(secret->>'preview_bypass','') !~ '^[A-Za-z0-9._=-]{10,255}$' THEN RETURN NEW; END IF;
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
END $function$;
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(p_event uuid, p_owner uuid, p_ref text, p_revision text, p_known timestamp with time zone)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE input_receipt text; result text;
BEGIN
 SELECT a.evidence_receipt_sha256 INTO input_receipt
 FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE a.event_id=p_event AND a.owner_id=p_owner AND a.source_provider='reality-employee-work'
   AND a.source_ref=p_ref AND a.provider_revision_sha256=p_revision AND a.known_at=p_known;
 IF input_receipt IS NULL OR NOT EXISTS(
  SELECT 1 FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,input_receipt))
 THEN RETURN NULL; END IF;
 SELECT jsonb_build_object(
  'classification','EMPLOYEE_EVIDENCE_LEAD_NOT_INDEPENDENTLY_VERIFIED',
  'existing_source_ref',o.source_ref,
  'source_family',o.source_family,'employee',o.employee,'title',o.title,
  'source_observed_at',CASE WHEN o.source_family='GITHUB_ISSUE'
    AND p_revision=reality_internal.ppf_employee_material_revision_v1(o)
    THEN NULL ELSE o.source_observed_at END,'first_discovered_at',o.first_discovered_at,
  'disposition',o.disposition,'requires_current_validation',true,
  'execution_authorized',false)::text INTO result
 FROM reality_internal.employee_discovery_observations_v1 o
 WHERE o.owner_id=p_owner
  AND p_ref='provider:reality-employee-work:'||encode(sha256(convert_to(o.source_identity,'UTF8')),'hex')
  AND o.first_discovered_at<=p_known
  AND ((o.source_family NOT IN ('GITHUB_ISSUE','GITHUB_PULL_REQUEST')
      AND p_revision=o.evidence_sha256 AND o.source_observed_at<=p_known)
    OR (p_revision=reality_internal.ppf_employee_material_revision_v1(o)
      AND (o.source_family='GITHUB_ISSUE' OR o.source_observed_at<=p_known)))
  AND o.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
  AND NOT(o.qualified_job_created OR o.shift_authorized OR o.installation_authorized OR o.production_changed)
 FOR SHARE OF o NOWAIT;
 RETURN result;
END $function$;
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
END $function$;
