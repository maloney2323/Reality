-- Private evidence-only storage. This module cannot create a watch, grant,
-- provider credential, authorization, shift, or job through any runtime API.
CREATE TABLE IF NOT EXISTS reality_internal.calendar_evidence_watch_v1 (
 channel_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 connection_id uuid NOT NULL,
 resource_id text NOT NULL CHECK (length(resource_id) BETWEEN 1 AND 256),
 channel_revision text NOT NULL CHECK (channel_revision ~ '^sha256:[0-9a-f]{64}$'),
 channel_token_sha256 text NOT NULL CHECK (channel_token_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz,
 grant_activated_at timestamptz NOT NULL,
 sync_token text NOT NULL CHECK (length(sync_token) BETWEEN 1 AND 4096),
 page_token text CHECK (length(page_token) BETWEEN 1 AND 4096),
 active_wake text
);

-- A rejected incremental cursor is a durable hold, not missing business work.
-- A replacement watch and fresh baseline must enter through separate owner controls.
ALTER TABLE reality_internal.calendar_evidence_watch_v1
 ADD COLUMN IF NOT EXISTS baseline_hold_receipt_sha256 text CHECK(baseline_hold_receipt_sha256 ~ '^sha256:[0-9a-f]{64}$');

CREATE UNIQUE INDEX IF NOT EXISTS calendar_evidence_one_current_watch_v1
 ON reality_internal.calendar_evidence_watch_v1(connection_id) WHERE revoked_at IS NULL;

CREATE TABLE IF NOT EXISTS reality_internal.calendar_evidence_wake_v1 (
 wake_sha256 text PRIMARY KEY CHECK (wake_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 channel_id uuid NOT NULL REFERENCES reality_internal.calendar_evidence_watch_v1(channel_id),
 envelope jsonb NOT NULL,
 claim_id uuid,
 claim_until timestamptz,
 page_receipt text,
 completed_at timestamptz
);

-- A row is both evidence and an unpublished durable delivery. The consumer
-- receives only event_id/owner/source/receipt/kind, not the provider cursor.
CREATE TABLE IF NOT EXISTS reality_internal.external_business_observation_outbox_v1 (
 event_id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
 intake_wake_sha256 text NOT NULL CHECK (intake_wake_sha256 ~ '^sha256:[0-9a-f]{64}$'),
 source_provider text NOT NULL,
 owner_id uuid NOT NULL,
 source_ref text NOT NULL,
 provider_revision_sha256 text NOT NULL,
 evidence_receipt_sha256 text NOT NULL UNIQUE,
 effective_at timestamptz,
 known_at timestamptz NOT NULL,
 observation text NOT NULL,
 published_at timestamptz,
 UNIQUE (owner_id,source_ref,provider_revision_sha256)
);

-- Exact locators stay in this private table, not in the queue or model evidence.
ALTER TABLE reality_internal.external_business_observation_outbox_v1
 ADD COLUMN IF NOT EXISTS private_provider_event_id text
 CHECK (private_provider_event_id ~ '^[A-Za-z0-9_-]{1,1024}
 ON reality_internal.external_business_observation_outbox_v1(source_provider,intake_wake_sha256,owner_id,known_at,event_id)
 WHERE published_at IS NULL;

REVOKE ALL ON TABLE reality_internal.calendar_evidence_watch_v1,
 reality_internal.calendar_evidence_wake_v1,reality_internal.external_business_observation_outbox_v1
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.calendar_evidence_delivery_v1(
 p_phase text,p_channel uuid,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 w reality_internal.calendar_evidence_watch_v1%rowtype;
 q reality_internal.calendar_evidence_wake_v1%rowtype;
 e reality_internal.external_business_observation_outbox_v1%rowtype;
 wake jsonb;
 common jsonb:='{"read_only":true,"execution_authorized":false,"installation_authorized":false,"external_actions_authorized":false,"production_changed":false}'::jsonb;
 deliveries jsonb:='[]'::jsonb;
 at_time timestamptz;
 basis text;
 receipt text;
 key text;
 event jsonb;
 next_page text;
 next_sync text;
 previous_page text;
BEGIN
 -- Follow the same lock order on every phase. Revocation and cursor
 -- replacement cannot race a committed provider page.
 IF coalesce(p_phase,'') NOT IN ('read','enqueue','lease','access','commit','dispatch','ack','cursor_expired') OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.calendar_evidence_watch_v1 WHERE channel_id=p_channel FOR UPDATE;
 IF NOT FOUND OR w.revoked_at IS NOT NULL THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=w.owner_id AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>pg_catalog.clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 at_time:=pg_catalog.clock_timestamp();
 IF w.expires_at<=at_time THEN RETURN NULL; END IF;

 IF p_phase='read' THEN
  RETURN common||jsonb_build_object('status','CURRENT_OWNER_CALENDAR_WATCH','provider','google-calendar',
    'owner_id',w.owner_id,'connection_id',w.connection_id,'channel_id',w.channel_id,'resource_id',w.resource_id,
    'channel_revision',w.channel_revision,'channel_token_sha256',w.channel_token_sha256,'expires_at',w.expires_at);
 END IF;

 key:=p_payload->>'wake_sha256';
 IF key IS NULL OR key !~ '^sha256:[0-9a-f]{64}$'
  OR p_payload->>'kind' IS DISTINCT FROM 'GOOGLE_CALENDAR_EVIDENCE_WAKE'
  OR p_payload->>'owner_id' IS DISTINCT FROM w.owner_id::text
  OR p_payload->>'connection_id' IS DISTINCT FROM w.connection_id::text
  OR p_payload->>'channel_id' IS DISTINCT FROM w.channel_id::text
  OR p_payload->>'resource_id' IS DISTINCT FROM w.resource_id
  OR p_payload->>'channel_revision' IS DISTINCT FROM w.channel_revision
  OR jsonb_typeof(p_payload->'message_number') IS DISTINCT FROM 'string'
  OR (p_payload->>'message_number') !~ '^[1-9][0-9]{0,19}$' THEN RETURN NULL; END IF;

 wake:=jsonb_build_object('kind','GOOGLE_CALENDAR_EVIDENCE_WAKE','owner_id',w.owner_id,
  'connection_id',w.connection_id,'channel_id',w.channel_id,'resource_id',w.resource_id,
  'message_number',p_payload->>'message_number','channel_revision',w.channel_revision,'wake_sha256',key);
 common:=common||wake;
 IF p_phase='enqueue' THEN
  IF wake IS DISTINCT FROM p_payload THEN RETURN NULL; END IF;
  IF w.baseline_hold_receipt_sha256 IS NOT NULL THEN RETURN common||jsonb_build_object('status','CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED','baseline_hold_receipt_sha256',w.baseline_hold_receipt_sha256); END IF;
  INSERT INTO reality_internal.calendar_evidence_wake_v1(wake_sha256,channel_id,envelope)
  VALUES(key,p_channel,wake) ON CONFLICT (wake_sha256) DO NOTHING;
  IF FOUND THEN RETURN common||jsonb_build_object('status','CALENDAR_WAKE_RECORDED'); END IF;
  IF EXISTS (SELECT 1 FROM reality_internal.calendar_evidence_wake_v1 WHERE wake_sha256=key AND envelope=wake)
  THEN RETURN common||jsonb_build_object('status','CALENDAR_WAKE_ALREADY_RECORDED'); END IF;
  RETURN NULL;
 END IF;

 SELECT * INTO q FROM reality_internal.calendar_evidence_wake_v1 WHERE wake_sha256=key AND channel_id=p_channel FOR UPDATE;
 IF NOT FOUND OR q.envelope IS DISTINCT FROM wake THEN RETURN NULL; END IF;
 IF p_phase='dispatch' THEN
  SELECT coalesce(jsonb_agg(jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','event_id',d.event_id,
   'owner_id',d.owner_id,'source_ref',d.source_ref,'evidence_receipt_sha256',d.evidence_receipt_sha256)
   ORDER BY d.known_at,d.event_id),'[]'::jsonb) INTO deliveries
  FROM (SELECT o.event_id,o.owner_id,o.source_ref,o.evidence_receipt_sha256,o.known_at
   FROM reality_internal.external_business_observation_outbox_v1 o
   WHERE o.source_provider='google-calendar' AND o.intake_wake_sha256=key AND o.owner_id=w.owner_id AND o.published_at IS NULL
   ORDER BY o.known_at,o.event_id LIMIT 25) d;
  RETURN common||jsonb_build_object('status','CALENDAR_DURABLE_OBSERVATIONS_READY','deliveries',deliveries);
 END IF;
 IF p_phase='ack' THEN
  UPDATE reality_internal.external_business_observation_outbox_v1
  SET published_at=coalesce(published_at,at_time)
  WHERE source_provider='google-calendar' AND intake_wake_sha256=key AND owner_id=w.owner_id
    AND event_id::text=p_payload->>'event_id' AND evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256';
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN common||jsonb_build_object('status','CALENDAR_DURABLE_OBSERVATION_ACKNOWLEDGED',
   'event_id',p_payload->>'event_id','evidence_receipt_sha256',p_payload->>'evidence_receipt_sha256');
 END IF;
 IF w.baseline_hold_receipt_sha256 IS NOT NULL THEN
  IF p_phase='lease' THEN RETURN common||jsonb_build_object('status','CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED','baseline_hold_receipt_sha256',w.baseline_hold_receipt_sha256); END IF;
  RETURN NULL;
 END IF;
 IF q.completed_at IS NOT NULL THEN
  IF p_phase='lease' THEN RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_ALREADY_COMMITTED','page_receipt_sha256',q.page_receipt); END IF;
  RETURN NULL;
 END IF;

 basis:='sha256:'||encode(sha256(convert_to(jsonb_build_array(w.channel_id,w.channel_revision,w.sync_token,w.page_token)::text,'UTF8')),'hex');
 IF p_phase='lease' THEN
  IF (w.active_wake IS NOT NULL AND w.active_wake<>key) OR q.claim_until>at_time
  THEN RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_LEASE_BUSY'); END IF;
  q.claim_id:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_id=q.claim_id,claim_until=at_time+interval '30 seconds' WHERE wake_sha256=key;
  UPDATE reality_internal.calendar_evidence_watch_v1 SET active_wake=key WHERE channel_id=p_channel;
  RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_LEASED','claim_id',q.claim_id,
   'cursor_basis_sha256',basis,'sync_token',w.sync_token,'page_token',w.page_token);
 END IF;

 IF w.active_wake IS DISTINCT FROM key OR q.claim_id IS NULL OR q.claim_until IS NULL OR q.claim_until<=at_time
  OR p_payload->>'claim_id' IS DISTINCT FROM q.claim_id::text OR p_payload->>'cursor_basis_sha256' IS DISTINCT FROM basis
 THEN RETURN NULL; END IF;
 IF p_phase='access' THEN
  RETURN common||jsonb_build_object('status','CALENDAR_PAGE_READ_FENCE_CURRENT','claim_id',q.claim_id,'cursor_basis_sha256',basis);
 END IF;

 IF p_phase='cursor_expired' THEN
  IF p_payload IS DISTINCT FROM (wake||jsonb_build_object('claim_id',q.claim_id,'cursor_basis_sha256',basis)) THEN RETURN NULL; END IF;
  receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-baseline-hold-v1',w.owner_id,
    w.connection_id,w.channel_id,w.channel_revision,key,basis)::text,'UTF8')),'hex');
  UPDATE reality_internal.calendar_evidence_watch_v1 SET baseline_hold_receipt_sha256=receipt,active_wake=NULL WHERE channel_id=p_channel;
  UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_until=NULL WHERE wake_sha256=key;
  RETURN common||jsonb_build_object('status','CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED','baseline_hold_receipt_sha256',receipt,
    'claim_id',q.claim_id,'cursor_basis_sha256',basis);
 END IF;

 next_page:=p_payload->>'next_page_token';
 next_sync:=p_payload->>'next_sync_token';
 previous_page:=p_payload->>'previous_page_token';
 IF previous_page IS DISTINCT FROM w.page_token OR (next_page IS NULL)=(next_sync IS NULL)
  OR (next_page IS NOT NULL AND (length(next_page) NOT BETWEEN 1 AND 4096 OR next_page IS NOT DISTINCT FROM w.page_token))
  OR (next_sync IS NOT NULL AND length(next_sync) NOT BETWEEN 1 AND 4096)
  OR jsonb_typeof(p_payload->'observations') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;

 IF jsonb_array_length(p_payload->'observations')>25 THEN RETURN NULL; END IF;
 FOR event IN SELECT value FROM jsonb_array_elements(p_payload->'observations') LOOP
  -- A malformed event invalidates the WHOLE page. An exception rolls back
  -- earlier inserts in this call rather than committing a partial page.
  IF event->>'owner_id' IS DISTINCT FROM w.owner_id::text
    OR coalesce(event->>'source_ref','') !~ '^provider:google-calendar:[0-9a-f]{64}$'
    OR coalesce(event->>'provider_revision_sha256','') !~ '^sha256:[0-9a-f]{64}$'
    OR coalesce(length(event->>'observation'),0) NOT BETWEEN 1 AND 4096
    OR event->>'known_at' IS NULL THEN RAISE EXCEPTION 'CALENDAR_OBSERVATION_REJECTED'; END IF;
  IF event ? 'private_provider_event_id' AND (
    jsonb_typeof(event->'private_provider_event_id') IS DISTINCT FROM 'string'
    OR (event->>'private_provider_event_id') !~ '^[A-Za-z0-9_-]{1,1024},w.owner_id,
    w.connection_id,event->>'source_ref',event->>'provider_revision_sha256',event->>'observation')::text,'UTF8')),'hex');
  INSERT INTO reality_internal.external_business_observation_outbox_v1(intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,effective_at,known_at,observation,private_provider_event_id)
  VALUES(key,'google-calendar',w.owner_id,event->>'source_ref',event->>'provider_revision_sha256',receipt,
    (event->>'effective_at')::timestamptz,(event->>'known_at')::timestamptz,event->>'observation',event->>'private_provider_event_id')
  ON CONFLICT (owner_id,source_ref,provider_revision_sha256) DO NOTHING RETURNING * INTO e;
  IF FOUND THEN
   deliveries:=deliveries||jsonb_build_array(jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION',
     'event_id',e.event_id,'owner_id',e.owner_id,'source_ref',e.source_ref,'evidence_receipt_sha256',e.evidence_receipt_sha256));
  END IF;
 END LOOP;

 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-page-v1',key,basis,deliveries)::text,'UTF8')),'hex');
 UPDATE reality_internal.calendar_evidence_watch_v1 SET page_token=next_page,sync_token=coalesce(next_sync,w.sync_token),
  active_wake=CASE WHEN next_page IS NOT NULL THEN key ELSE NULL END WHERE channel_id=p_channel;
 -- Keep the exact wake pending for the next page. Only the last page closes
 -- it, so a crash after SQL commit cannot discard remaining pages.
 UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_id=NULL,claim_until=NULL,page_receipt=receipt,
  completed_at=CASE WHEN next_page IS NULL THEN pg_catalog.clock_timestamp() ELSE NULL END WHERE wake_sha256=key;
 RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_COMMITTED','cursor_basis_sha256',basis,
  'page_receipt_sha256',receipt,'more_pages_queued',next_page IS NOT NULL,'deliveries',deliveries);
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.calendar_evidence_delivery_v1(text,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
);

CREATE INDEX IF NOT EXISTS external_business_observation_unpublished_v1
 ON reality_internal.external_business_observation_outbox_v1(source_provider,intake_wake_sha256,owner_id,known_at,event_id)
 WHERE published_at IS NULL;

REVOKE ALL ON TABLE reality_internal.calendar_evidence_watch_v1,
 reality_internal.calendar_evidence_wake_v1,reality_internal.external_business_observation_outbox_v1
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.calendar_evidence_delivery_v1(
 p_phase text,p_channel uuid,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 w reality_internal.calendar_evidence_watch_v1%rowtype;
 q reality_internal.calendar_evidence_wake_v1%rowtype;
 e reality_internal.external_business_observation_outbox_v1%rowtype;
 wake jsonb;
 common jsonb:='{"read_only":true,"execution_authorized":false,"installation_authorized":false,"external_actions_authorized":false,"production_changed":false}'::jsonb;
 deliveries jsonb:='[]'::jsonb;
 at_time timestamptz;
 basis text;
 receipt text;
 key text;
 event jsonb;
 next_page text;
 next_sync text;
 previous_page text;
BEGIN
 -- Follow the same lock order on every phase. Revocation and cursor
 -- replacement cannot race a committed provider page.
 IF coalesce(p_phase,'') NOT IN ('read','enqueue','lease','access','commit','dispatch','ack','cursor_expired') OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.calendar_evidence_watch_v1 WHERE channel_id=p_channel FOR UPDATE;
 IF NOT FOUND OR w.revoked_at IS NOT NULL THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=w.owner_id AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>pg_catalog.clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 at_time:=pg_catalog.clock_timestamp();
 IF w.expires_at<=at_time THEN RETURN NULL; END IF;

 IF p_phase='read' THEN
  RETURN common||jsonb_build_object('status','CURRENT_OWNER_CALENDAR_WATCH','provider','google-calendar',
    'owner_id',w.owner_id,'connection_id',w.connection_id,'channel_id',w.channel_id,'resource_id',w.resource_id,
    'channel_revision',w.channel_revision,'channel_token_sha256',w.channel_token_sha256,'expires_at',w.expires_at);
 END IF;

 key:=p_payload->>'wake_sha256';
 IF key IS NULL OR key !~ '^sha256:[0-9a-f]{64}$'
  OR p_payload->>'kind' IS DISTINCT FROM 'GOOGLE_CALENDAR_EVIDENCE_WAKE'
  OR p_payload->>'owner_id' IS DISTINCT FROM w.owner_id::text
  OR p_payload->>'connection_id' IS DISTINCT FROM w.connection_id::text
  OR p_payload->>'channel_id' IS DISTINCT FROM w.channel_id::text
  OR p_payload->>'resource_id' IS DISTINCT FROM w.resource_id
  OR p_payload->>'channel_revision' IS DISTINCT FROM w.channel_revision
  OR jsonb_typeof(p_payload->'message_number') IS DISTINCT FROM 'string'
  OR (p_payload->>'message_number') !~ '^[1-9][0-9]{0,19}$' THEN RETURN NULL; END IF;

 wake:=jsonb_build_object('kind','GOOGLE_CALENDAR_EVIDENCE_WAKE','owner_id',w.owner_id,
  'connection_id',w.connection_id,'channel_id',w.channel_id,'resource_id',w.resource_id,
  'message_number',p_payload->>'message_number','channel_revision',w.channel_revision,'wake_sha256',key);
 common:=common||wake;
 IF p_phase='enqueue' THEN
  IF wake IS DISTINCT FROM p_payload THEN RETURN NULL; END IF;
  IF w.baseline_hold_receipt_sha256 IS NOT NULL THEN RETURN common||jsonb_build_object('status','CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED','baseline_hold_receipt_sha256',w.baseline_hold_receipt_sha256); END IF;
  INSERT INTO reality_internal.calendar_evidence_wake_v1(wake_sha256,channel_id,envelope)
  VALUES(key,p_channel,wake) ON CONFLICT (wake_sha256) DO NOTHING;
  IF FOUND THEN RETURN common||jsonb_build_object('status','CALENDAR_WAKE_RECORDED'); END IF;
  IF EXISTS (SELECT 1 FROM reality_internal.calendar_evidence_wake_v1 WHERE wake_sha256=key AND envelope=wake)
  THEN RETURN common||jsonb_build_object('status','CALENDAR_WAKE_ALREADY_RECORDED'); END IF;
  RETURN NULL;
 END IF;

 SELECT * INTO q FROM reality_internal.calendar_evidence_wake_v1 WHERE wake_sha256=key AND channel_id=p_channel FOR UPDATE;
 IF NOT FOUND OR q.envelope IS DISTINCT FROM wake THEN RETURN NULL; END IF;
 IF p_phase='dispatch' THEN
  SELECT coalesce(jsonb_agg(jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','event_id',d.event_id,
   'owner_id',d.owner_id,'source_ref',d.source_ref,'evidence_receipt_sha256',d.evidence_receipt_sha256)
   ORDER BY d.known_at,d.event_id),'[]'::jsonb) INTO deliveries
  FROM (SELECT o.event_id,o.owner_id,o.source_ref,o.evidence_receipt_sha256,o.known_at
   FROM reality_internal.external_business_observation_outbox_v1 o
   WHERE o.source_provider='google-calendar' AND o.intake_wake_sha256=key AND o.owner_id=w.owner_id AND o.published_at IS NULL
   ORDER BY o.known_at,o.event_id LIMIT 25) d;
  RETURN common||jsonb_build_object('status','CALENDAR_DURABLE_OBSERVATIONS_READY','deliveries',deliveries);
 END IF;
 IF p_phase='ack' THEN
  UPDATE reality_internal.external_business_observation_outbox_v1
  SET published_at=coalesce(published_at,at_time)
  WHERE source_provider='google-calendar' AND intake_wake_sha256=key AND owner_id=w.owner_id
    AND event_id::text=p_payload->>'event_id' AND evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256';
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN common||jsonb_build_object('status','CALENDAR_DURABLE_OBSERVATION_ACKNOWLEDGED',
   'event_id',p_payload->>'event_id','evidence_receipt_sha256',p_payload->>'evidence_receipt_sha256');
 END IF;
 IF w.baseline_hold_receipt_sha256 IS NOT NULL THEN
  IF p_phase='lease' THEN RETURN common||jsonb_build_object('status','CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED','baseline_hold_receipt_sha256',w.baseline_hold_receipt_sha256); END IF;
  RETURN NULL;
 END IF;
 IF q.completed_at IS NOT NULL THEN
  IF p_phase='lease' THEN RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_ALREADY_COMMITTED','page_receipt_sha256',q.page_receipt); END IF;
  RETURN NULL;
 END IF;

 basis:='sha256:'||encode(sha256(convert_to(jsonb_build_array(w.channel_id,w.channel_revision,w.sync_token,w.page_token)::text,'UTF8')),'hex');
 IF p_phase='lease' THEN
  IF (w.active_wake IS NOT NULL AND w.active_wake<>key) OR q.claim_until>at_time
  THEN RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_LEASE_BUSY'); END IF;
  q.claim_id:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_id=q.claim_id,claim_until=at_time+interval '30 seconds' WHERE wake_sha256=key;
  UPDATE reality_internal.calendar_evidence_watch_v1 SET active_wake=key WHERE channel_id=p_channel;
  RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_LEASED','claim_id',q.claim_id,
   'cursor_basis_sha256',basis,'sync_token',w.sync_token,'page_token',w.page_token);
 END IF;

 IF w.active_wake IS DISTINCT FROM key OR q.claim_id IS NULL OR q.claim_until IS NULL OR q.claim_until<=at_time
  OR p_payload->>'claim_id' IS DISTINCT FROM q.claim_id::text OR p_payload->>'cursor_basis_sha256' IS DISTINCT FROM basis
 THEN RETURN NULL; END IF;
 IF p_phase='access' THEN
  RETURN common||jsonb_build_object('status','CALENDAR_PAGE_READ_FENCE_CURRENT','claim_id',q.claim_id,'cursor_basis_sha256',basis);
 END IF;

 IF p_phase='cursor_expired' THEN
  IF p_payload IS DISTINCT FROM (wake||jsonb_build_object('claim_id',q.claim_id,'cursor_basis_sha256',basis)) THEN RETURN NULL; END IF;
  receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-baseline-hold-v1',w.owner_id,
    w.connection_id,w.channel_id,w.channel_revision,key,basis)::text,'UTF8')),'hex');
  UPDATE reality_internal.calendar_evidence_watch_v1 SET baseline_hold_receipt_sha256=receipt,active_wake=NULL WHERE channel_id=p_channel;
  UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_until=NULL WHERE wake_sha256=key;
  RETURN common||jsonb_build_object('status','CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED','baseline_hold_receipt_sha256',receipt,
    'claim_id',q.claim_id,'cursor_basis_sha256',basis);
 END IF;

 next_page:=p_payload->>'next_page_token';
 next_sync:=p_payload->>'next_sync_token';
 previous_page:=p_payload->>'previous_page_token';
 IF previous_page IS DISTINCT FROM w.page_token OR (next_page IS NULL)=(next_sync IS NULL)
  OR (next_page IS NOT NULL AND (length(next_page) NOT BETWEEN 1 AND 4096 OR next_page IS NOT DISTINCT FROM w.page_token))
  OR (next_sync IS NOT NULL AND length(next_sync) NOT BETWEEN 1 AND 4096)
  OR jsonb_typeof(p_payload->'observations') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;

 IF jsonb_array_length(p_payload->'observations')>25 THEN RETURN NULL; END IF;
 FOR event IN SELECT value FROM jsonb_array_elements(p_payload->'observations') LOOP
  -- A malformed event invalidates the WHOLE page. An exception rolls back
  -- earlier inserts in this call rather than committing a partial page.
  IF event->>'owner_id' IS DISTINCT FROM w.owner_id::text
    OR coalesce(event->>'source_ref','') !~ '^provider:google-calendar:[0-9a-f]{64}$'
    OR coalesce(event->>'provider_revision_sha256','') !~ '^sha256:[0-9a-f]{64}$'
    OR coalesce(length(event->>'observation'),0) NOT BETWEEN 1 AND 4096
    OR event->>'known_at' IS NULL THEN RAISE EXCEPTION 'CALENDAR_OBSERVATION_REJECTED'; END IF;
  receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-observation-v1',w.owner_id,
    w.connection_id,event->>'source_ref',event->>'provider_revision_sha256',event->>'observation')::text,'UTF8')),'hex');
  INSERT INTO reality_internal.external_business_observation_outbox_v1(intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,effective_at,known_at,observation)
  VALUES(key,'google-calendar',w.owner_id,event->>'source_ref',event->>'provider_revision_sha256',receipt,
    (event->>'effective_at')::timestamptz,(event->>'known_at')::timestamptz,event->>'observation')
  ON CONFLICT (owner_id,source_ref,provider_revision_sha256) DO NOTHING RETURNING * INTO e;
  IF FOUND THEN
   deliveries:=deliveries||jsonb_build_array(jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION',
     'event_id',e.event_id,'owner_id',e.owner_id,'source_ref',e.source_ref,'evidence_receipt_sha256',e.evidence_receipt_sha256));
  END IF;
 END LOOP;

 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-page-v1',key,basis,deliveries)::text,'UTF8')),'hex');
 UPDATE reality_internal.calendar_evidence_watch_v1 SET page_token=next_page,sync_token=coalesce(next_sync,w.sync_token),
  active_wake=CASE WHEN next_page IS NOT NULL THEN key ELSE NULL END WHERE channel_id=p_channel;
 -- Keep the exact wake pending for the next page. Only the last page closes
 -- it, so a crash after SQL commit cannot discard remaining pages.
 UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_id=NULL,claim_until=NULL,page_receipt=receipt,
  completed_at=CASE WHEN next_page IS NULL THEN pg_catalog.clock_timestamp() ELSE NULL END WHERE wake_sha256=key;
 RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_COMMITTED','cursor_basis_sha256',basis,
  'page_receipt_sha256',receipt,'more_pages_queued',next_page IS NOT NULL,'deliveries',deliveries);
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.calendar_evidence_delivery_v1(text,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

    OR event->>'source_ref' IS DISTINCT FROM
      ('provider:google-calendar:'||encode(sha256(convert_to(
       '['||to_json(w.owner_id)::text||','||to_json(w.connection_id)::text||','||
       to_json(event->>'private_provider_event_id')::text||']','UTF8')),'hex')))
  ) THEN RAISE EXCEPTION 'CALENDAR_EXACT_LOCATOR_REJECTED'; END IF;
  receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-observation-v1',w.owner_id,
    w.connection_id,event->>'source_ref',event->>'provider_revision_sha256',event->>'observation')::text,'UTF8')),'hex');
  INSERT INTO reality_internal.external_business_observation_outbox_v1(intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,effective_at,known_at,observation)
  VALUES(key,'google-calendar',w.owner_id,event->>'source_ref',event->>'provider_revision_sha256',receipt,
    (event->>'effective_at')::timestamptz,(event->>'known_at')::timestamptz,event->>'observation')
  ON CONFLICT (owner_id,source_ref,provider_revision_sha256) DO NOTHING RETURNING * INTO e;
  IF FOUND THEN
   deliveries:=deliveries||jsonb_build_array(jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION',
     'event_id',e.event_id,'owner_id',e.owner_id,'source_ref',e.source_ref,'evidence_receipt_sha256',e.evidence_receipt_sha256));
  END IF;
 END LOOP;

 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-page-v1',key,basis,deliveries)::text,'UTF8')),'hex');
 UPDATE reality_internal.calendar_evidence_watch_v1 SET page_token=next_page,sync_token=coalesce(next_sync,w.sync_token),
  active_wake=CASE WHEN next_page IS NOT NULL THEN key ELSE NULL END WHERE channel_id=p_channel;
 -- Keep the exact wake pending for the next page. Only the last page closes
 -- it, so a crash after SQL commit cannot discard remaining pages.
 UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_id=NULL,claim_until=NULL,page_receipt=receipt,
  completed_at=CASE WHEN next_page IS NULL THEN pg_catalog.clock_timestamp() ELSE NULL END WHERE wake_sha256=key;
 RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_COMMITTED','cursor_basis_sha256',basis,
  'page_receipt_sha256',receipt,'more_pages_queued',next_page IS NOT NULL,'deliveries',deliveries);
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.calendar_evidence_delivery_v1(text,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
);

CREATE INDEX IF NOT EXISTS external_business_observation_unpublished_v1
 ON reality_internal.external_business_observation_outbox_v1(source_provider,intake_wake_sha256,owner_id,known_at,event_id)
 WHERE published_at IS NULL;

REVOKE ALL ON TABLE reality_internal.calendar_evidence_watch_v1,
 reality_internal.calendar_evidence_wake_v1,reality_internal.external_business_observation_outbox_v1
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.calendar_evidence_delivery_v1(
 p_phase text,p_channel uuid,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 w reality_internal.calendar_evidence_watch_v1%rowtype;
 q reality_internal.calendar_evidence_wake_v1%rowtype;
 e reality_internal.external_business_observation_outbox_v1%rowtype;
 wake jsonb;
 common jsonb:='{"read_only":true,"execution_authorized":false,"installation_authorized":false,"external_actions_authorized":false,"production_changed":false}'::jsonb;
 deliveries jsonb:='[]'::jsonb;
 at_time timestamptz;
 basis text;
 receipt text;
 key text;
 event jsonb;
 next_page text;
 next_sync text;
 previous_page text;
BEGIN
 -- Follow the same lock order on every phase. Revocation and cursor
 -- replacement cannot race a committed provider page.
 IF coalesce(p_phase,'') NOT IN ('read','enqueue','lease','access','commit','dispatch','ack','cursor_expired') OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.calendar_evidence_watch_v1 WHERE channel_id=p_channel FOR UPDATE;
 IF NOT FOUND OR w.revoked_at IS NOT NULL THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=w.owner_id AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=w.grant_activated_at AND expires_at>pg_catalog.clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 at_time:=pg_catalog.clock_timestamp();
 IF w.expires_at<=at_time THEN RETURN NULL; END IF;

 IF p_phase='read' THEN
  RETURN common||jsonb_build_object('status','CURRENT_OWNER_CALENDAR_WATCH','provider','google-calendar',
    'owner_id',w.owner_id,'connection_id',w.connection_id,'channel_id',w.channel_id,'resource_id',w.resource_id,
    'channel_revision',w.channel_revision,'channel_token_sha256',w.channel_token_sha256,'expires_at',w.expires_at);
 END IF;

 key:=p_payload->>'wake_sha256';
 IF key IS NULL OR key !~ '^sha256:[0-9a-f]{64}$'
  OR p_payload->>'kind' IS DISTINCT FROM 'GOOGLE_CALENDAR_EVIDENCE_WAKE'
  OR p_payload->>'owner_id' IS DISTINCT FROM w.owner_id::text
  OR p_payload->>'connection_id' IS DISTINCT FROM w.connection_id::text
  OR p_payload->>'channel_id' IS DISTINCT FROM w.channel_id::text
  OR p_payload->>'resource_id' IS DISTINCT FROM w.resource_id
  OR p_payload->>'channel_revision' IS DISTINCT FROM w.channel_revision
  OR jsonb_typeof(p_payload->'message_number') IS DISTINCT FROM 'string'
  OR (p_payload->>'message_number') !~ '^[1-9][0-9]{0,19}$' THEN RETURN NULL; END IF;

 wake:=jsonb_build_object('kind','GOOGLE_CALENDAR_EVIDENCE_WAKE','owner_id',w.owner_id,
  'connection_id',w.connection_id,'channel_id',w.channel_id,'resource_id',w.resource_id,
  'message_number',p_payload->>'message_number','channel_revision',w.channel_revision,'wake_sha256',key);
 common:=common||wake;
 IF p_phase='enqueue' THEN
  IF wake IS DISTINCT FROM p_payload THEN RETURN NULL; END IF;
  IF w.baseline_hold_receipt_sha256 IS NOT NULL THEN RETURN common||jsonb_build_object('status','CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED','baseline_hold_receipt_sha256',w.baseline_hold_receipt_sha256); END IF;
  INSERT INTO reality_internal.calendar_evidence_wake_v1(wake_sha256,channel_id,envelope)
  VALUES(key,p_channel,wake) ON CONFLICT (wake_sha256) DO NOTHING;
  IF FOUND THEN RETURN common||jsonb_build_object('status','CALENDAR_WAKE_RECORDED'); END IF;
  IF EXISTS (SELECT 1 FROM reality_internal.calendar_evidence_wake_v1 WHERE wake_sha256=key AND envelope=wake)
  THEN RETURN common||jsonb_build_object('status','CALENDAR_WAKE_ALREADY_RECORDED'); END IF;
  RETURN NULL;
 END IF;

 SELECT * INTO q FROM reality_internal.calendar_evidence_wake_v1 WHERE wake_sha256=key AND channel_id=p_channel FOR UPDATE;
 IF NOT FOUND OR q.envelope IS DISTINCT FROM wake THEN RETURN NULL; END IF;
 IF p_phase='dispatch' THEN
  SELECT coalesce(jsonb_agg(jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','event_id',d.event_id,
   'owner_id',d.owner_id,'source_ref',d.source_ref,'evidence_receipt_sha256',d.evidence_receipt_sha256)
   ORDER BY d.known_at,d.event_id),'[]'::jsonb) INTO deliveries
  FROM (SELECT o.event_id,o.owner_id,o.source_ref,o.evidence_receipt_sha256,o.known_at
   FROM reality_internal.external_business_observation_outbox_v1 o
   WHERE o.source_provider='google-calendar' AND o.intake_wake_sha256=key AND o.owner_id=w.owner_id AND o.published_at IS NULL
   ORDER BY o.known_at,o.event_id LIMIT 25) d;
  RETURN common||jsonb_build_object('status','CALENDAR_DURABLE_OBSERVATIONS_READY','deliveries',deliveries);
 END IF;
 IF p_phase='ack' THEN
  UPDATE reality_internal.external_business_observation_outbox_v1
  SET published_at=coalesce(published_at,at_time)
  WHERE source_provider='google-calendar' AND intake_wake_sha256=key AND owner_id=w.owner_id
    AND event_id::text=p_payload->>'event_id' AND evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256';
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN common||jsonb_build_object('status','CALENDAR_DURABLE_OBSERVATION_ACKNOWLEDGED',
   'event_id',p_payload->>'event_id','evidence_receipt_sha256',p_payload->>'evidence_receipt_sha256');
 END IF;
 IF w.baseline_hold_receipt_sha256 IS NOT NULL THEN
  IF p_phase='lease' THEN RETURN common||jsonb_build_object('status','CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED','baseline_hold_receipt_sha256',w.baseline_hold_receipt_sha256); END IF;
  RETURN NULL;
 END IF;
 IF q.completed_at IS NOT NULL THEN
  IF p_phase='lease' THEN RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_ALREADY_COMMITTED','page_receipt_sha256',q.page_receipt); END IF;
  RETURN NULL;
 END IF;

 basis:='sha256:'||encode(sha256(convert_to(jsonb_build_array(w.channel_id,w.channel_revision,w.sync_token,w.page_token)::text,'UTF8')),'hex');
 IF p_phase='lease' THEN
  IF (w.active_wake IS NOT NULL AND w.active_wake<>key) OR q.claim_until>at_time
  THEN RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_LEASE_BUSY'); END IF;
  q.claim_id:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_id=q.claim_id,claim_until=at_time+interval '30 seconds' WHERE wake_sha256=key;
  UPDATE reality_internal.calendar_evidence_watch_v1 SET active_wake=key WHERE channel_id=p_channel;
  RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_LEASED','claim_id',q.claim_id,
   'cursor_basis_sha256',basis,'sync_token',w.sync_token,'page_token',w.page_token);
 END IF;

 IF w.active_wake IS DISTINCT FROM key OR q.claim_id IS NULL OR q.claim_until IS NULL OR q.claim_until<=at_time
  OR p_payload->>'claim_id' IS DISTINCT FROM q.claim_id::text OR p_payload->>'cursor_basis_sha256' IS DISTINCT FROM basis
 THEN RETURN NULL; END IF;
 IF p_phase='access' THEN
  RETURN common||jsonb_build_object('status','CALENDAR_PAGE_READ_FENCE_CURRENT','claim_id',q.claim_id,'cursor_basis_sha256',basis);
 END IF;

 IF p_phase='cursor_expired' THEN
  IF p_payload IS DISTINCT FROM (wake||jsonb_build_object('claim_id',q.claim_id,'cursor_basis_sha256',basis)) THEN RETURN NULL; END IF;
  receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-baseline-hold-v1',w.owner_id,
    w.connection_id,w.channel_id,w.channel_revision,key,basis)::text,'UTF8')),'hex');
  UPDATE reality_internal.calendar_evidence_watch_v1 SET baseline_hold_receipt_sha256=receipt,active_wake=NULL WHERE channel_id=p_channel;
  UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_until=NULL WHERE wake_sha256=key;
  RETURN common||jsonb_build_object('status','CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED','baseline_hold_receipt_sha256',receipt,
    'claim_id',q.claim_id,'cursor_basis_sha256',basis);
 END IF;

 next_page:=p_payload->>'next_page_token';
 next_sync:=p_payload->>'next_sync_token';
 previous_page:=p_payload->>'previous_page_token';
 IF previous_page IS DISTINCT FROM w.page_token OR (next_page IS NULL)=(next_sync IS NULL)
  OR (next_page IS NOT NULL AND (length(next_page) NOT BETWEEN 1 AND 4096 OR next_page IS NOT DISTINCT FROM w.page_token))
  OR (next_sync IS NOT NULL AND length(next_sync) NOT BETWEEN 1 AND 4096)
  OR jsonb_typeof(p_payload->'observations') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;

 IF jsonb_array_length(p_payload->'observations')>25 THEN RETURN NULL; END IF;
 FOR event IN SELECT value FROM jsonb_array_elements(p_payload->'observations') LOOP
  -- A malformed event invalidates the WHOLE page. An exception rolls back
  -- earlier inserts in this call rather than committing a partial page.
  IF event->>'owner_id' IS DISTINCT FROM w.owner_id::text
    OR coalesce(event->>'source_ref','') !~ '^provider:google-calendar:[0-9a-f]{64}$'
    OR coalesce(event->>'provider_revision_sha256','') !~ '^sha256:[0-9a-f]{64}$'
    OR coalesce(length(event->>'observation'),0) NOT BETWEEN 1 AND 4096
    OR event->>'known_at' IS NULL THEN RAISE EXCEPTION 'CALENDAR_OBSERVATION_REJECTED'; END IF;
  receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-observation-v1',w.owner_id,
    w.connection_id,event->>'source_ref',event->>'provider_revision_sha256',event->>'observation')::text,'UTF8')),'hex');
  INSERT INTO reality_internal.external_business_observation_outbox_v1(intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,effective_at,known_at,observation)
  VALUES(key,'google-calendar',w.owner_id,event->>'source_ref',event->>'provider_revision_sha256',receipt,
    (event->>'effective_at')::timestamptz,(event->>'known_at')::timestamptz,event->>'observation')
  ON CONFLICT (owner_id,source_ref,provider_revision_sha256) DO NOTHING RETURNING * INTO e;
  IF FOUND THEN
   deliveries:=deliveries||jsonb_build_array(jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION',
     'event_id',e.event_id,'owner_id',e.owner_id,'source_ref',e.source_ref,'evidence_receipt_sha256',e.evidence_receipt_sha256));
  END IF;
 END LOOP;

 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-page-v1',key,basis,deliveries)::text,'UTF8')),'hex');
 UPDATE reality_internal.calendar_evidence_watch_v1 SET page_token=next_page,sync_token=coalesce(next_sync,w.sync_token),
  active_wake=CASE WHEN next_page IS NOT NULL THEN key ELSE NULL END WHERE channel_id=p_channel;
 -- Keep the exact wake pending for the next page. Only the last page closes
 -- it, so a crash after SQL commit cannot discard remaining pages.
 UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_id=NULL,claim_until=NULL,page_receipt=receipt,
  completed_at=CASE WHEN next_page IS NULL THEN pg_catalog.clock_timestamp() ELSE NULL END WHERE wake_sha256=key;
 RETURN common||jsonb_build_object('status','CALENDAR_EVIDENCE_PAGE_COMMITTED','cursor_basis_sha256',basis,
  'page_receipt_sha256',receipt,'more_pages_queued',next_page IS NOT NULL,'deliveries',deliveries);
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.calendar_evidence_delivery_v1(text,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
