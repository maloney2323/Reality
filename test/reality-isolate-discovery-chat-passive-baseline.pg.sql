\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
\ir ../supabase/migrations/20261117_standing_routine_discovery_delegation_v1.sql
\ir ../sql/reality-calendar-evidence-delivery-v1.sql
\ir ../sql/reality-external-universe-inquiry-v1.sql
CREATE TABLE IF NOT EXISTS reality_internal.external_observation_source_scope_v1(
 event_id uuid NOT NULL PRIMARY KEY,
 owner_id uuid NOT NULL,
 source_system text NOT NULL,
 source_ref text NOT NULL,
 evidence_receipt_sha256 text NOT NULL,
 scope_id uuid NOT NULL,
 scope_revision text NOT NULL,
 grant_activated_at timestamp with time zone NOT NULL,
 expires_at timestamp with time zone NOT NULL,
 revoked_at timestamp with time zone,
 release_delivery_capability_sha256 text
);
CREATE TABLE IF NOT EXISTS reality_internal.isolate_external_universe_delivery_v1(
 singleton boolean NOT NULL DEFAULT true PRIMARY KEY,
 capability_sha256 text NOT NULL,
 owner_id uuid NOT NULL,
 channel_id uuid NOT NULL,
 channel_revision text NOT NULL,
 expires_at timestamp with time zone NOT NULL
);
CREATE TABLE IF NOT EXISTS reality_internal.ppf_verified_experience_scope_v1(
 owner_id uuid NOT NULL,
 chat_source_id uuid NOT NULL,
 chat_source_head text NOT NULL,
 target_event_id uuid NOT NULL,
 target_receipt_sha256 text NOT NULL,
 verifier_source_ref text NOT NULL,
 valid_until timestamp with time zone NOT NULL,
 revoked_at timestamp with time zone,
 approval_id uuid,
 approval_verifier_receipt_sha256 text,
 approved_at timestamp with time zone,
 approval_source_scope_id uuid,
 approval_source_scope_revision text,
 approval_grant_activated_at timestamp with time zone
);

ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD COLUMN IF NOT EXISTS source_scope_id uuid,
 ADD COLUMN IF NOT EXISTS source_scope_revision text,
 ADD COLUMN IF NOT EXISTS grant_activated_at timestamptz;
ALTER TABLE reality_internal.external_universe_verified_readback_v1
 ADD COLUMN IF NOT EXISTS recorded_at timestamptz NOT NULL DEFAULT clock_timestamp();
-- The excluded independent-release branch is not exercised by this narrow
-- Calendar case. Raise if it was entered rather than fabricating evidence.
CREATE OR REPLACE FUNCTION reality_internal.read_isolate_ppf_release_verified_experience_v1(uuid,uuid,text,text,timestamptz)
RETURNS jsonb LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'UNEXPECTED_EXCLUDED_RELEASE_OUTCOME_READ'; END $$;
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
   AND b.revoked_at IS NULL AND b.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF b NOWAIT;
 END IF;
END $function$
;
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(p_owner uuid, p_known_before timestamp with time zone, p_channel uuid, p_revision text, p_chat_source uuid, p_chat_head text, p_provider text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT CASE WHEN p_provider='reality-release' THEN (
  -- A release outcome can only feed a later inquiry in the very same
  -- exact scope; a Chat source, other release or standing grant cannot
  -- select it by substituting for the original one-use consent.
  SELECT CASE WHEN count(*)=1 THEN coalesce(jsonb_agg(r.item) FILTER (WHERE r.item IS NOT NULL),'[]'::jsonb)
              ELSE '[]'::jsonb END
  FROM (
    SELECT reality_internal.read_isolate_ppf_release_verified_experience_v1(
      e.owner_id,e.event_id,e.evidence_receipt_sha256,p_revision,p_known_before) AS item
    FROM reality_internal.external_business_observation_outbox_v1 e
    JOIN reality_internal.external_observation_source_scope_v1 w ON w.event_id=e.event_id
      AND w.owner_id=e.owner_id AND w.evidence_receipt_sha256=e.evidence_receipt_sha256
    WHERE p_channel IS NOT NULL AND p_chat_source IS NULL AND p_chat_head IS NULL
      AND w.scope_id=p_channel AND w.scope_revision=p_revision AND w.source_system='reality-release'
      AND e.owner_id=p_owner AND e.source_provider='reality-release'
      AND pg_catalog.starts_with(e.source_ref,'provider:reality-release:ppf-release-01:')
      AND e.known_at<p_known_before
    LIMIT 2
  ) r
 ) ELSE (
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
    AND (v.verifier_readback->>'verified_at')::timestamptz<=p_known_before
    AND w.expires_at>clock_timestamp() AND g.enabled AND g.expires_at>clock_timestamp()
    AND ((p_channel IS NOT NULL AND p_chat_source IS NULL
      AND w.scope_id=p_channel AND w.scope_revision=p_revision
      AND e.source_provider=coalesce(p_provider,'google-calendar'))
     OR (p_channel IS NULL AND p_chat_source IS NOT NULL AND EXISTS(
      SELECT 1 FROM reality_internal.ppf_verified_experience_scope_v1 link
      WHERE link.owner_id=p_owner AND link.chat_source_id=p_chat_source
       AND link.chat_source_head=p_chat_head AND link.target_event_id=e.event_id
       AND link.target_receipt_sha256=e.evidence_receipt_sha256
       AND link.verifier_source_ref=v.verifier_readback->>'source_ref'
       AND link.revoked_at IS NULL AND link.valid_until>clock_timestamp()
       AND link.approved_at<=p_known_before
       AND link.approval_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256'
       AND link.approval_source_scope_id=w.scope_id
       AND link.approval_source_scope_revision=w.scope_revision
       AND link.approval_grant_activated_at=g.activated_at
      FOR SHARE OF link NOWAIT)))
    AND v.external_observation->>'owner_id'=p_owner::text
    AND v.external_observation->>'source_ref'=e.source_ref
    AND v.external_observation->>'observation_id'=e.event_id::text
    AND v.external_observation->>'receipt_sha256'=e.evidence_receipt_sha256
    AND v.verifier_readback->>'owner_id'=p_owner::text
    AND v.verifier_readback->>'target_observation_id'=e.event_id::text
    AND v.verifier_readback->>'target_receipt_sha256'=e.evidence_receipt_sha256
    AND v.external_observation->>'claim'=e.observation
    AND v.verifier_readback->>'target_claim_sha256'=
      'sha256:'||encode(sha256(convert_to(to_json(e.observation)::text,'UTF8')),'hex')
    AND v.verifier_readback->>'standing'='CURRENT_VERIFIED'
  ORDER BY e.known_at DESC,e.event_id LIMIT 2 FOR SHARE OF v,g NOWAIT
 ) x
 ) END
$function$
;
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(p_owner uuid, p_known_before timestamp with time zone, p_channel uuid, p_revision text, p_chat_source uuid, p_chat_head text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT reality_internal.read_ppf_verified_experiences_v1(
  p_owner,p_known_before,p_channel,p_revision,p_chat_source,p_chat_head,NULL::text)
$function$
;
CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
 fresh boolean; exact_scope jsonb; exact_observation jsonb; experiences jsonb;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR p->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN RETURN NULL; END IF;
 id:=(p->>'event_id')::uuid;
 SELECT * INTO anchor FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=id;
 IF NOT FOUND OR p->>'owner_id' IS DISTINCT FROM anchor.owner_id::text
  OR p->>'source_ref' IS DISTINCT FROM anchor.source_ref
  OR p->>'evidence_receipt_sha256' IS DISTINCT FROM anchor.evidence_receipt_sha256
   THEN RETURN NULL; END IF;
 -- The same private source boundary validates all admitted adapters.
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
  anchor.event_id,anchor.owner_id,anchor.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;

 SELECT g.max_daily_inquiries-(CASE WHEN g.daily_date=current_date THEN g.daily_reserved ELSE 0 END)
 INTO remaining FROM reality_internal.owner_routine_delegations_v1 g
 WHERE g.owner_id=anchor.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
  AND g.activated_at=w.grant_activated_at AND g.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 at_time:=pg_catalog.clock_timestamp();
 IF w.expires_at<=at_time THEN RETURN NULL; END IF;
 common:=jsonb_build_object('event_id',id,'kind','EXTERNAL_BUSINESS_OBSERVATION',
  'source_ref',anchor.source_ref,'owner_id',anchor.owner_id,'evidence_receipt_sha256',anchor.evidence_receipt_sha256,
  'read_only',true,'execution_authorized',false,'installation_authorized',false,'external_actions_authorized',false,
  'production_changed',false);
 SELECT * INTO review FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=id FOR UPDATE;
 IF review.receipt IS NOT NULL THEN
  IF p_phase='claim' AND review.source_scope_id=w.scope_id
    AND review.source_scope_revision=w.scope_revision AND review.grant_activated_at=w.grant_activated_at
  THEN RETURN review.receipt; END IF;
  RETURN NULL;
 END IF;
 -- An older delivery remains history, not a basis for new current advice.
 IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 e
   JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
     e.event_id,e.owner_id,e.evidence_receipt_sha256) current_scope ON true
   WHERE e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
    AND e.known_at>anchor.known_at AND current_scope.scope_id=w.scope_id
    AND current_scope.scope_revision=w.scope_revision AND current_scope.grant_activated_at=w.grant_activated_at)
 THEN RETURN common||jsonb_build_object('status','UNIVERSE_EXTERNAL_OBSERVATION_SUPERSEDED'); END IF;

 IF p_phase='claim' THEN
  IF review.claim_until>at_time THEN RETURN common||jsonb_build_object('status','UNIVERSE_EXTERNAL_INQUIRY_BUSY'); END IF;
  -- The current and immediately preceding versions are available up front.
  -- At most one older version on this exact watch may be offered separately.
  fresh:=coalesce(remaining>=2 AND anchor.source_provider='google-calendar' AND w.calendar_connection_id IS NOT NULL AND p->'fresh_calendar_available'='true'::jsonb AND anchor.private_provider_event_id IS NOT NULL,false);
  IF remaining>=2 AND NOT fresh THEN
   SELECT e.event_id INTO potentially_useful
   FROM reality_internal.external_business_observation_outbox_v1 e
   JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) e_wake ON true
   WHERE e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref
    AND e.source_provider=anchor.source_provider AND e.known_at<anchor.known_at
    AND e_wake.scope_id=w.scope_id AND e_wake.scope_revision=w.scope_revision
     AND e_wake.grant_activated_at=w.grant_activated_at
   ORDER BY e.known_at DESC,e.event_id OFFSET 1 LIMIT 1;
  END IF;
  reserve_count:=CASE WHEN potentially_useful IS NULL AND NOT fresh THEN 1 ELSE 2 END;
  UPDATE reality_internal.owner_routine_delegations_v1
  SET daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+reserve_count ELSE reserve_count END,
   daily_date=current_date,last_reserved_at=at_time,updated_at=at_time
  WHERE owner_id=anchor.owner_id AND expires_at>at_time
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+reserve_count<=max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  claimed:=pg_catalog.gen_random_uuid();
  INSERT INTO reality_internal.external_universe_inquiry_v1(
   event_id,claim_id,claim_until,offered_event_id,offer_fresh_read,source_scope_id,source_scope_revision,grant_activated_at)
  VALUES(id,claimed,at_time+interval '2 minutes',potentially_useful,fresh,w.scope_id,w.scope_revision,w.grant_activated_at)
  ON CONFLICT (event_id) DO UPDATE SET claim_id=excluded.claim_id,claim_until=excluded.claim_until,
   offered_event_id=excluded.offered_event_id,offer_fresh_read=excluded.offer_fresh_read,
   source_scope_id=excluded.source_scope_id,source_scope_revision=excluded.source_scope_revision,
   grant_activated_at=excluded.grant_activated_at,
   snapshot_sha256=NULL,selected_read_sha256=NULL,fresh_read_id=NULL,fresh_read_observation=NULL;
  RETURN common||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_LEASED','claim_id',claimed,
   'scope','EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1','model_inquiry_authorized',true,
   'follow_up_model_reserved',fresh OR potentially_useful IS NOT NULL);
 END IF;

 IF review.claim_id IS NULL OR p->>'claim_id' IS DISTINCT FROM review.claim_id::text OR review.claim_until<=at_time
   OR review.source_scope_id IS DISTINCT FROM w.scope_id OR review.source_scope_revision IS DISTINCT FROM w.scope_revision
   OR review.grant_activated_at IS DISTINCT FROM w.grant_activated_at
  THEN RETURN NULL; END IF;
 requested_option:=(p ? 'evidence_option_id' OR p ? 'evidence_option_sha256');
 -- Bind to the same source history. Other calendars and sources need their
 -- own scoped read receipts; they are never inferred from this delivery.
 SELECT jsonb_agg(jsonb_build_object('owner_id',o.owner_id,'source_ref',o.source_ref,
  'source_read_authorized',true,'observation_receipt_sha256',o.evidence_receipt_sha256,
  'evidence_basis_sha256',o.provider_revision_sha256,'observation',o.observation,
  'known_at',to_char(o.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'effective_at',to_char(o.effective_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))
  ORDER BY o.known_at DESC,o.event_id) INTO snapshot
 FROM (SELECT e.* FROM reality_internal.external_business_observation_outbox_v1 e
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) e_wake ON true
  WHERE e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
   AND (e.event_id=id OR e.known_at<anchor.known_at)
   AND e_wake.scope_id=w.scope_id AND e_wake.scope_revision=w.scope_revision
     AND e_wake.grant_activated_at=w.grant_activated_at
   AND e.event_id IS DISTINCT FROM review.offered_event_id
  ORDER BY e.known_at DESC,e.event_id LIMIT CASE WHEN review.offer_fresh_read OR review.offered_event_id IS NOT NULL THEN 2 ELSE 4 END) o;
 IF review.offer_fresh_read THEN
  IF anchor.source_provider<>'google-calendar' OR w.calendar_connection_id IS NULL OR anchor.private_provider_event_id IS NULL THEN RETURN NULL; END IF;
  follow_up_sha:='sha256:'||encode(sha256(convert_to(jsonb_build_array('calendar-exact-read-v1',review.claim_id,
   anchor.evidence_receipt_sha256,w.scope_revision,anchor.private_provider_event_id)::text,'UTF8')),'hex');
  listed_option:=jsonb_build_object('id','read_1','owner_id',anchor.owner_id,'source_ref',anchor.source_ref,
   'read_only',true,'exact_read_authorized',true,'basis_sha256',follow_up_sha,'max_cost_units',1,
   'description','Read the current provider record again. Use only if it could change the understanding.');
  follow_up:=review.fresh_read_observation;
 ELSIF review.offered_event_id IS NOT NULL THEN
  SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,'source_read_authorized',true,
   'observation_receipt_sha256',e.evidence_receipt_sha256,'evidence_basis_sha256',e.provider_revision_sha256,
   'observation',e.observation,'known_at',to_char(e.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'effective_at',to_char(e.effective_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))
  INTO follow_up
  FROM reality_internal.external_business_observation_outbox_v1 e
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) e_wake ON true
  WHERE e.event_id=review.offered_event_id AND e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref
    AND e.source_provider=anchor.source_provider AND e.known_at<anchor.known_at
    AND e_wake.scope_id=w.scope_id AND e_wake.scope_revision=w.scope_revision
     AND e_wake.grant_activated_at=w.grant_activated_at;
  IF follow_up IS NULL THEN RETURN NULL; END IF;
  follow_up_sha:='sha256:'||encode(sha256(convert_to(jsonb_build_array(review.claim_id,
   anchor.evidence_receipt_sha256,follow_up)::text,'UTF8')),'hex');
  listed_option:=jsonb_build_object('id','read_1','owner_id',anchor.owner_id,'source_ref',anchor.source_ref,
   'read_only',true,'exact_read_authorized',true,'basis_sha256',follow_up_sha,'max_cost_units',1,
   'description','Earlier stored version of the same source, known at '||(follow_up->>'known_at'));
 END IF;
 IF requested_option AND (follow_up_sha IS NULL OR p->>'evidence_option_id' IS DISTINCT FROM 'read_1'
   OR p->>'evidence_option_sha256' IS DISTINCT FROM follow_up_sha)
 THEN RETURN NULL; END IF;
 -- An earlier model advisory can be reconsidered, not promoted to evidence.
 -- Same live watch revision, exact source and owner, and recorded before the
 -- current observation was known. Untimestamped legacy advisories stay out.
 SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,
  'read_only',true,'execution_authorized',false,'independently_verified',false,
  'anchor_receipt_sha256',e.evidence_receipt_sha256,
  'decision_receipt_sha256',h.receipt->>'decision_receipt_sha256',
  'known_at',h.receipt->>'recorded_at','findings',h.receipt->'decision'->'findings')
 INTO prior
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_universe_inquiry_v1 h ON h.event_id=e.event_id
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) old_wake ON true
 WHERE e.owner_id=anchor.owner_id AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
   AND old_wake.scope_id=w.scope_id AND old_wake.scope_revision=w.scope_revision
     AND old_wake.grant_activated_at=w.grant_activated_at
   AND e.known_at<anchor.known_at
   AND (h.receipt->>'recorded_at')::timestamptz<anchor.known_at
   AND h.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND h.receipt->>'decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array(snapshot,prior,listed_option,experiences)::text,'UTF8')),'hex');

 IF p_phase IN ('fresh_reserve','fresh_current','fresh_access','fresh_commit') THEN
  IF NOT review.offer_fresh_read OR NOT requested_option OR review.snapshot_sha256 IS DISTINCT FROM fingerprint
   OR review.fresh_read_observation IS NOT NULL THEN RETURN NULL; END IF;
  exact_scope:=(common-'kind')||jsonb_build_object('claim_id',review.claim_id,'evidence_option_id','read_1',
   'evidence_option_sha256',follow_up_sha,'connection_id',w.calendar_connection_id,'channel_id',w.scope_id,
   'channel_revision',w.scope_revision);
  IF p_phase='fresh_reserve' THEN
   IF review.fresh_read_id IS NOT NULL OR review.selected_read_sha256 IS NOT NULL THEN RETURN NULL; END IF;
   claimed:=pg_catalog.gen_random_uuid();
   UPDATE reality_internal.external_universe_inquiry_v1 SET fresh_read_id=claimed,selected_read_sha256=follow_up_sha
   WHERE event_id=id;
   RETURN exact_scope||jsonb_build_object('status','CALENDAR_EXACT_READ_RESERVED','read_id',claimed);
  END IF;
  IF review.fresh_read_id IS NULL OR review.selected_read_sha256 IS DISTINCT FROM follow_up_sha
   OR p->>'read_id' IS DISTINCT FROM review.fresh_read_id::text OR p->>'channel_id' IS DISTINCT FROM w.scope_id::text
   OR p->>'connection_id' IS DISTINCT FROM w.calendar_connection_id::text
   OR p->>'channel_revision' IS DISTINCT FROM w.scope_revision THEN RETURN NULL; END IF;
  exact_scope:=exact_scope||jsonb_build_object('read_id',review.fresh_read_id);
  IF p_phase='fresh_current' THEN
   RETURN exact_scope||jsonb_build_object('status','CALENDAR_EXACT_READ_CURRENT');
  ELSIF p_phase='fresh_access' THEN
   RETURN exact_scope||jsonb_build_object('status','CALENDAR_EXACT_PRIVATE_LOCATOR','provider_event_id',anchor.private_provider_event_id);
  END IF;
  exact_observation:=p->'observation';
  IF jsonb_typeof(exact_observation) IS DISTINCT FROM 'object'
   OR exact_observation->>'owner_id' IS DISTINCT FROM anchor.owner_id::text
   OR exact_observation->>'source_ref' IS DISTINCT FROM anchor.source_ref
   OR coalesce(exact_observation->>'provider_revision_sha256','') !~ '^sha256:[0-9a-f]{64}$'
   OR coalesce(length(exact_observation->>'observation'),0) NOT BETWEEN 1 AND 1600
   OR coalesce(exact_observation->>'known_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
   OR (exact_observation->>'known_at')::timestamptz<anchor.known_at
   OR (exact_observation->>'known_at')::timestamptz>at_time+interval '5 seconds' THEN RETURN NULL; END IF;
  receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('fresh-calendar-observation-v1',review.fresh_read_id,exact_observation)::text,'UTF8')),'hex');
  follow_up:=jsonb_build_object('owner_id',anchor.owner_id,'source_ref',anchor.source_ref,'source_read_authorized',true,
   'observation_receipt_sha256',receipt,'evidence_basis_sha256',exact_observation->>'provider_revision_sha256',
   'observation',exact_observation->>'observation','known_at',exact_observation->>'known_at','effective_at',exact_observation->>'effective_at');
  UPDATE reality_internal.external_universe_inquiry_v1 SET fresh_read_observation=follow_up WHERE event_id=id;
  RETURN exact_scope||jsonb_build_object('status','CALENDAR_EXACT_READ_RECORDED','observation_receipt_sha256',receipt,
   'provider_revision_sha256',exact_observation->>'provider_revision_sha256');
 END IF;

 IF p_phase='read' THEN
  IF review.snapshot_sha256 IS NOT NULL AND review.snapshot_sha256<>fingerprint THEN RETURN NULL; END IF;
  IF requested_option AND (review.snapshot_sha256 IS DISTINCT FROM fingerprint OR
      (review.selected_read_sha256 IS NOT NULL AND review.selected_read_sha256<>follow_up_sha))
  THEN RETURN NULL; END IF;
  IF requested_option AND review.offer_fresh_read AND follow_up IS NULL THEN
   RETURN common||jsonb_build_object('status','UNIVERSE_FRESH_READ_REQUIRED','claim_id',review.claim_id);
  END IF;
  UPDATE reality_internal.external_universe_inquiry_v1 SET snapshot_sha256=fingerprint,
   selected_read_sha256=CASE WHEN requested_option THEN follow_up_sha ELSE selected_read_sha256 END WHERE event_id=id;
  RETURN common||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT','claim_id',review.claim_id,
   'model_inquiry_authorized',true,'observations',snapshot,'prior_findings',prior,'external_experiences',experiences,
   'authorized_read_options',CASE WHEN listed_option IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(listed_option) END)
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common WHERE event_id=id;
 RETURN common;
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(p_capability text, p_scope_revision text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE sought_event uuid;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(p_payload->>'event_id')::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 PERFORM 1 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event AND s.source_system='reality-release'
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND s.release_delivery_capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_isolate_external_universe_delivery_v1(p_capability text, p_owner uuid, p_channel uuid, p_path text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE scope reality_internal.isolate_external_universe_delivery_v1%rowtype;
 requested_event uuid;
BEGIN
 IF p_owner IS NULL OR p_channel IS NULL OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR pg_catalog.jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO scope FROM reality_internal.isolate_external_universe_delivery_v1
 WHERE singleton AND owner_id=p_owner AND channel_id=p_channel AND expires_at>pg_catalog.clock_timestamp()
  AND capability_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Use the same lock order as delivery and inquiry; never validate one
 -- revision and then hand off to a replaced or revoked watch.
 PERFORM 1 FROM reality_internal.calendar_evidence_watch_v1 w
 WHERE w.channel_id=scope.channel_id AND w.owner_id=scope.owner_id
  AND w.channel_revision=scope.channel_revision AND w.revoked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_path='calendar' AND p_phase IN ('read','enqueue','lease','access','commit','dispatch','ack','cursor_expired') THEN
  RETURN reality_internal.calendar_evidence_delivery_v1(p_phase,p_channel,p_payload);
 END IF;
 IF p_path='universe' AND p_phase IN ('claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit')
  AND p_payload->>'owner_id'=p_owner::text
  AND coalesce(p_payload->>'event_id','') ~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN
  requested_event:=(p_payload->>'event_id')::uuid;
  IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 o
    JOIN reality_internal.calendar_evidence_wake_v1 w ON w.wake_sha256=o.intake_wake_sha256
    WHERE o.event_id=requested_event AND o.owner_id=p_owner AND w.channel_id=scope.channel_id
     AND w.envelope->>'channel_revision'=scope.channel_revision) THEN
   RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload);
  END IF;
 END IF;
 RETURN NULL;
END $function$
;

REVOKE ALL ON FUNCTION reality_internal.external_universe_inquiry_v1(text,jsonb),
 reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb),public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb),public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb) TO service_role;
CREATE TABLE public.reality_chat_messages(
 id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
 user_id uuid NOT NULL,
 conversation_id uuid NOT NULL,
 request_id uuid NOT NULL,
 role text NOT NULL,
 content text NOT NULL,
 created_at timestamp with time zone NOT NULL DEFAULT now()
);
CREATE TABLE reality_internal.ppf_saved_request_deadlines_v1(
 expectation_id uuid NOT NULL PRIMARY KEY,
 owner_id uuid NOT NULL,
 source_id uuid NOT NULL,
 source_head text NOT NULL,
 due_at timestamp with time zone NOT NULL,
 confirmed_at timestamp with time zone NOT NULL,
 receipt text NOT NULL,
 message_id text,
 observation jsonb,
 universe_claim_id uuid,
 universe_claim_until timestamp with time zone,
 universe_claim_grant_activated_at timestamp with time zone,
 universe_decision jsonb
);
CREATE TABLE reality_internal.ppf_saved_work_fresh_approval_v1(
 approval_id uuid NOT NULL PRIMARY KEY,
 owner_id uuid NOT NULL,
 source_id uuid NOT NULL,
 source_head text NOT NULL,
 entry_kind text NOT NULL,
 entry_id uuid NOT NULL,
 target_event_id uuid NOT NULL,
 target_receipt text NOT NULL,
 target_scope_id uuid NOT NULL,
 target_scope_revision text NOT NULL,
 grant_generation timestamp with time zone NOT NULL,
 expires_at timestamp with time zone NOT NULL,
 revoked_at timestamp with time zone,
 claim_id uuid,
 claim_until timestamp with time zone,
 read_id uuid,
 read_receipt jsonb
);
ALTER TABLE reality_internal.ppf_saved_work_fresh_approval_v1
 ADD UNIQUE(owner_id,source_id,source_head,entry_kind,entry_id);
CREATE OR REPLACE FUNCTION reality_internal.ppf_saved_work_fresh_read_v1(p_phase text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a reality_internal.ppf_saved_work_fresh_approval_v1%rowtype;
 m public.reality_chat_messages%rowtype; d reality_internal.ppf_saved_request_deadlines_v1%rowtype;
 anchor record;
 w record; stamp timestamptz; k text; ref text; event_id uuid; edge text;
 packet jsonb; option jsonb; finding jsonb; result jsonb; read_uuid uuid; read_sha text;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','fresh_reserve','fresh_access','fresh_current','fresh_commit')
  OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR coalesce(p->>'owner_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR coalesce(p->>'source_ref','') !~ '^supabase:reality_chat_messages:[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
 THEN RETURN NULL; END IF;
 IF to_regprocedure('reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)') IS NULL
 THEN RETURN NULL; END IF;
 k:=p->>'kind';
 ref:=p->>'source_ref';
 SELECT * INTO m FROM public.reality_chat_messages
 WHERE id=split_part(ref,':',3)::uuid AND user_id=(p->>'owner_id')::uuid AND role='user' FOR SHARE;
 IF NOT FOUND OR m.request_id IS NULL THEN RETURN NULL; END IF;
 IF k='SAVED_CHAT_INQUIRY' THEN
  event_id:=m.request_id;
  -- This is the JS JSON.stringify tuple of two strings; JSON (not JSONB)
  -- preserves string escapes without inserting whitespace in the tuple.
  edge:='sha256:'||encode(sha256(convert_to(
    '['||to_json(ref)::text||','||to_json(m.content)::text||']','UTF8')),'hex');
  IF p->>'request_id' IS DISTINCT FROM event_id::text OR p->>'source_basis_sha256' IS DISTINCT FROM edge
  THEN RETURN NULL; END IF;
  packet:=jsonb_build_object('request_id',event_id,'source_basis_sha256',edge);
 ELSIF k='TEMPORAL_OBSERVATION' THEN
  IF coalesce(p->>'event_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN RETURN NULL; END IF;
  event_id:=(p->>'event_id')::uuid;
  SELECT * INTO d FROM reality_internal.ppf_saved_request_deadlines_v1
   WHERE expectation_id=event_id AND owner_id=m.user_id AND source_id=m.id
    AND observation->>'receipt_sha256'=p->>'evidence_receipt_sha256'
    AND universe_claim_id::text=p->>'claim_id' AND universe_decision IS NULL
    AND universe_claim_until>clock_timestamp() FOR SHARE;
  IF NOT FOUND THEN RETURN NULL; END IF;
  packet:=jsonb_build_object('event_id',event_id,'evidence_receipt_sha256',p->>'evidence_receipt_sha256');
 ELSE RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.ppf_saved_work_fresh_approval_v1 s
 WHERE s.owner_id=m.user_id AND s.source_id=m.id AND s.entry_kind=k AND s.entry_id=event_id
  AND s.source_head=reality_internal.ppf_saved_request_deadline_head_v1(m.user_id,m.id)
  AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(a.target_event_id,a.owner_id,a.target_receipt);
 IF NOT FOUND OR w.scope_id IS DISTINCT FROM a.target_scope_id OR w.scope_revision IS DISTINCT FROM a.target_scope_revision
    OR w.grant_activated_at IS DISTINCT FROM a.grant_generation THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.owner_routine_delegations_v1 g WHERE g.owner_id=a.owner_id
  AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled AND g.activated_at=a.grant_generation
  AND g.expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND OR (k='TEMPORAL_OBSERVATION' AND (d.source_head IS DISTINCT FROM a.source_head
   OR d.universe_claim_grant_activated_at IS DISTINCT FROM a.grant_generation)) THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.ppf_saved_work_fresh_approval_v1 s
 WHERE s.approval_id=a.approval_id AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO anchor FROM reality_internal.external_business_observation_outbox_v1 o
  WHERE o.event_id=a.target_event_id AND o.owner_id=a.owner_id AND o.evidence_receipt_sha256=a.target_receipt;
 -- Only a transport with an installed exact-record adapter can be offered;
 -- Calendar remains data transport, not the definition of relevance.
 IF NOT FOUND OR anchor.source_provider<>'google-calendar' OR w.calendar_connection_id IS NULL
  OR anchor.private_provider_event_id IS NULL THEN RETURN NULL; END IF;
 stamp:=clock_timestamp();
 packet:=packet||jsonb_build_object('kind',k,'owner_id',a.owner_id,'source_ref',ref,'read_only',true,
  'execution_authorized',false,'installation_authorized',false,'external_actions_authorized',false,'production_changed',false);
 IF p_phase='claim' THEN
  IF a.claim_id IS NOT NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.owner_routine_delegations_v1 SET
   daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+1 ELSE 1 END,
   daily_date=current_date,last_reserved_at=stamp,updated_at=stamp
  WHERE owner_id=m.user_id AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)<max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  a.claim_id:=CASE WHEN k='TEMPORAL_OBSERVATION' THEN d.universe_claim_id ELSE gen_random_uuid() END;
  UPDATE reality_internal.ppf_saved_work_fresh_approval_v1 SET claim_id=a.claim_id,
   claim_until=least(a.expires_at,stamp+interval '2 minutes') WHERE approval_id=a.approval_id;
  RETURN packet||jsonb_build_object('status','SAVED_WORK_FRESH_INQUIRY_RESERVED',
   'claim_id',a.claim_id,'follow_up_model_reserved',true);
 END IF;
 IF a.claim_id IS NULL OR p->>'claim_id' IS DISTINCT FROM a.claim_id::text OR a.claim_until<=stamp THEN RETURN NULL; END IF;
 packet:=packet||jsonb_build_object('claim_id',a.claim_id);
 read_sha:='sha256:'||encode(sha256(convert_to(jsonb_build_array(a.approval_id,a.claim_id,a.source_head,
  a.target_event_id,a.target_receipt,a.target_scope_revision,a.grant_generation)::text,'UTF8')),'hex');
 option:=jsonb_build_object('id','read_1','owner_id',a.owner_id,'source_ref',anchor.source_ref,
  'read_only',true,'exact_read_authorized',true,'basis_sha256',read_sha,'max_cost_units',1,
  'description','Read the latest version of the separately approved provider record.');
 IF p_phase='read' THEN
  IF p ? 'evidence_option_id' OR p ? 'evidence_option_sha256' THEN
   IF p->>'evidence_option_id' IS DISTINCT FROM 'read_1' OR p->>'evidence_option_sha256' IS DISTINCT FROM read_sha
   THEN RETURN NULL; END IF;
   IF a.read_receipt IS NULL THEN RETURN packet||jsonb_build_object('status','UNIVERSE_FRESH_READ_REQUIRED'); END IF;
   packet:=packet||jsonb_build_object('selected_observation',a.read_receipt,
    'selected_option_id','read_1','selected_option_sha256',read_sha);
  END IF;
  RETURN packet||jsonb_build_object('status','SAVED_WORK_FRESH_INQUIRY_CURRENT',
   'snapshot_sha256',read_sha,'authorized_read_options',jsonb_build_array(option));
 END IF;
 IF p->>'evidence_option_id' IS DISTINCT FROM 'read_1' OR p->>'evidence_option_sha256' IS DISTINCT FROM read_sha
  OR a.read_receipt IS NOT NULL THEN RETURN NULL; END IF;
 result:=(packet-'kind'-'source_ref'-'request_id'-'source_basis_sha256')||
  jsonb_build_object('event_id',a.entry_id,'source_ref',anchor.source_ref,'evidence_receipt_sha256',a.target_receipt,
   'channel_id',w.scope_id,'channel_revision',w.scope_revision,'connection_id',w.calendar_connection_id,
   'evidence_option_id','read_1','evidence_option_sha256',read_sha);
 IF p_phase='fresh_reserve' THEN
  IF a.read_id IS NOT NULL THEN RETURN NULL; END IF;
  read_uuid:=gen_random_uuid();
  UPDATE reality_internal.ppf_saved_work_fresh_approval_v1 SET read_id=read_uuid WHERE approval_id=a.approval_id;
  RETURN result||jsonb_build_object('status','CALENDAR_EXACT_READ_RESERVED','read_id',read_uuid);
 END IF;
 IF a.read_id IS NULL OR p->>'read_id' IS DISTINCT FROM a.read_id::text
  OR p->>'connection_id' IS DISTINCT FROM w.calendar_connection_id::text
  OR p->>'channel_id' IS DISTINCT FROM w.scope_id::text OR p->>'channel_revision' IS DISTINCT FROM w.scope_revision
 THEN RETURN NULL; END IF;
 result:=result||jsonb_build_object('read_id',a.read_id);
 IF p_phase='fresh_current' THEN RETURN result||jsonb_build_object('status','CALENDAR_EXACT_READ_CURRENT'); END IF;
 IF p_phase='fresh_access' THEN RETURN result||jsonb_build_object('status','CALENDAR_EXACT_PRIVATE_LOCATOR',
  'provider_event_id',anchor.private_provider_event_id); END IF;
 finding:=p->'observation';
 IF jsonb_typeof(finding) IS DISTINCT FROM 'object' OR finding->>'owner_id' IS DISTINCT FROM a.owner_id::text
  OR finding->>'source_ref' IS DISTINCT FROM anchor.source_ref
  OR coalesce(finding->>'provider_revision_sha256','') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(length(finding->>'observation'),0) NOT BETWEEN 1 AND 1600
  OR coalesce(finding->>'known_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
  OR (finding->>'known_at')::timestamptz<anchor.known_at
  OR (finding->>'known_at')::timestamptz>stamp+interval '5 seconds' THEN RETURN NULL; END IF;
 edge:='sha256:'||encode(sha256(convert_to(jsonb_build_array(a.read_id,finding)::text,'UTF8')),'hex');
 UPDATE reality_internal.ppf_saved_work_fresh_approval_v1 SET read_receipt=jsonb_build_object(
  'owner_id',a.owner_id,'source_ref',anchor.source_ref,'source_read_authorized',true,
  'observation_receipt_sha256',edge,'evidence_basis_sha256',finding->>'provider_revision_sha256',
  'observation',finding->>'observation','known_at',finding->>'known_at','effective_at',finding->>'effective_at')
 WHERE approval_id=a.approval_id;
 RETURN result||jsonb_build_object('status','CALENDAR_EXACT_READ_RECORDED',
  'observation_receipt_sha256',edge,'provider_revision_sha256',finding->>'provider_revision_sha256');
END $function$
;
REVOKE ALL ON FUNCTION reality_internal.ppf_saved_work_fresh_read_v1(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.ppf_saved_request_deadline_head_v1(p_owner uuid, p_source uuid)
 RETURNS text
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.jsonb_build_array('saved-owner-request-v1',m.id,m.user_id,m.conversation_id,
   m.request_id,pg_catalog.date_part('epoch',m.created_at),m.content)::text,'UTF8')),'hex')
 FROM public.reality_chat_messages m
 WHERE m.id=p_source AND m.user_id=p_owner AND m.role='user' AND m.request_id IS NOT NULL
 FOR SHARE OF m
$function$
;
REVOKE ALL ON FUNCTION reality_internal.ppf_saved_request_deadline_head_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.reality_set_saved_work_fresh_approval_v1(p_owner uuid, p_conversation uuid, p_request uuid, p_source uuid, p_head text, p_kind text, p_entry uuid, p_target uuid, p_target_receipt text, p_approval uuid, p_action text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w record; t timestamptz; g record; a reality_internal.ppf_saved_work_fresh_approval_v1%rowtype;
BEGIN
 IF p_owner IS NULL OR p_entry IS NULL OR p_approval IS NULL
  OR coalesce(p_action,'') NOT IN ('approve','revoke')
  OR coalesce(p_kind,'') NOT IN ('SAVED_CHAT_INQUIRY','TEMPORAL_OBSERVATION') THEN RETURN NULL; END IF;
 PERFORM 1 FROM public.reality_chat_messages WHERE id=p_source AND user_id=p_owner
  AND conversation_id=p_conversation AND request_id=p_request AND role='user' FOR SHARE;
 IF NOT FOUND OR coalesce(p_head,'') !~ '^sha256:[0-9a-f]{64}$'
  OR p_head IS DISTINCT FROM reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source)
  OR (p_kind='SAVED_CHAT_INQUIRY' AND p_entry IS DISTINCT FROM p_request) THEN RETURN NULL; END IF;
 IF p_action='approve' THEN
  IF p_kind='TEMPORAL_OBSERVATION' AND NOT EXISTS(
   SELECT FROM reality_internal.ppf_saved_request_deadlines_v1 d WHERE d.expectation_id=p_entry
    AND d.owner_id=p_owner AND d.source_id=p_source AND d.source_head=p_head)
  THEN RETURN NULL; END IF;
  SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(p_target,p_owner,p_target_receipt);
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT activated_at,expires_at INTO g FROM reality_internal.owner_routine_delegations_v1
   WHERE owner_id=p_owner AND enabled AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND activated_at=w.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
  t:=clock_timestamp();
  IF least(g.expires_at,w.expires_at)<=t THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.ppf_saved_work_fresh_approval_v1(
   approval_id,owner_id,source_id,source_head,entry_kind,entry_id,target_event_id,target_receipt,
   target_scope_id,target_scope_revision,grant_generation,expires_at)
  VALUES(p_approval,p_owner,p_source,p_head,p_kind,p_entry,p_target,p_target_receipt,
   w.scope_id,w.scope_revision,g.activated_at,least(g.expires_at,w.expires_at))
  ON CONFLICT DO NOTHING;
 END IF;
 SELECT * INTO a FROM reality_internal.ppf_saved_work_fresh_approval_v1
 WHERE approval_id=p_approval AND owner_id=p_owner AND source_id=p_source AND source_head=p_head
  AND entry_kind=p_kind AND entry_id=p_entry AND target_event_id=p_target AND target_receipt=p_target_receipt
 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_action='revoke' THEN
  UPDATE reality_internal.ppf_saved_work_fresh_approval_v1 SET revoked_at=coalesce(revoked_at,clock_timestamp())
   WHERE approval_id=a.approval_id;
 ELSIF a.revoked_at IS NOT NULL OR a.expires_at<=clock_timestamp()
  OR a.target_scope_id IS DISTINCT FROM w.scope_id OR a.target_scope_revision IS DISTINCT FROM w.scope_revision
  OR a.grant_generation IS DISTINCT FROM g.activated_at THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status',CASE WHEN p_action='approve' THEN 'EXACT_SAVED_WORK_FRESH_APPROVED'
  ELSE 'EXACT_SAVED_WORK_FRESH_REVOKED' END,'approval_id',p_approval,'owner_id',p_owner,
  'source_id',p_source,'source_head',p_head,'entry_kind',p_kind,'entry_id',p_entry,
  'target_event_id',p_target,'target_receipt_sha256',p_target_receipt,'execution_authorized',false);
END $function$
;
REVOKE ALL ON FUNCTION public.reality_set_saved_work_fresh_approval_v1(uuid,uuid,uuid,uuid,text,text,uuid,uuid,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_set_saved_work_fresh_approval_v1(uuid,uuid,uuid,uuid,text,text,uuid,uuid,text,uuid,text) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_saved_chat_fresh_read_v1(p_phase text, p_owner uuid, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
 IF p_owner IS NULL OR p->>'kind' IS DISTINCT FROM 'SAVED_CHAT_INQUIRY'
  OR p->>'owner_id' IS DISTINCT FROM p_owner::text THEN RETURN NULL; END IF;
 RETURN reality_internal.ppf_saved_work_fresh_read_v1(p_phase,p);
END $function$
;
REVOKE ALL ON FUNCTION public.reality_saved_chat_fresh_read_v1(text,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_saved_chat_fresh_read_v1(text,uuid,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_read_saved_work_fresh_choices_v1(p_owner uuid, p_conversation uuid, p_request uuid, p_source uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE h text; entries jsonb; targets jsonb;
BEGIN
 IF NOT EXISTS(SELECT FROM public.reality_chat_messages m WHERE m.id=p_source AND m.user_id=p_owner
  AND m.conversation_id=p_conversation AND m.request_id=p_request AND m.role='user') THEN RETURN NULL; END IF;
 h:=reality_internal.ppf_saved_request_deadline_head_v1(p_owner,p_source);
 IF h IS NULL OR to_regprocedure('reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)') IS NULL
  THEN RETURN NULL; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('entry_kind',p.kind,'entry_id',p.id,'due_at',p.due,
  'approval_id',a.approval_id,'target_event_id',a.target_event_id,'target_receipt_sha256',a.target_receipt,
  'state',CASE WHEN a.revoked_at IS NOT NULL THEN 'REVOKED' WHEN a.approval_id IS NOT NULL THEN 'APPROVED'
   WHEN NOT p.eligible THEN 'CLOSED' ELSE 'AVAILABLE' END) ORDER BY p.due NULLS FIRST,p.id),'[]'::jsonb)
 INTO entries
 FROM (
  SELECT 'SAVED_CHAT_INQUIRY'::text kind,p_request id,NULL::timestamptz due,true eligible
  UNION ALL
  SELECT 'TEMPORAL_OBSERVATION', d.expectation_id,d.due_at,d.observation IS NULL
  FROM (SELECT x.expectation_id,x.due_at,x.observation FROM reality_internal.ppf_saved_request_deadlines_v1 x
   WHERE x.owner_id=p_owner AND x.source_id=p_source AND x.source_head=h
   ORDER BY x.due_at DESC,x.expectation_id LIMIT 5) d
 ) p
 LEFT JOIN reality_internal.ppf_saved_work_fresh_approval_v1 a ON a.owner_id=p_owner AND a.source_id=p_source
  AND a.source_head=h AND a.entry_kind=p.kind AND a.entry_id=p.id;
 SELECT coalesce(jsonb_agg(jsonb_build_object('target_event_id',c.event_id,
  'target_receipt_sha256',c.evidence_receipt_sha256,'observed_at',c.known_at,
  'observation_preview',c.preview) ORDER BY c.known_at DESC,c.event_id),'[]'::jsonb) INTO targets
 FROM (SELECT e.event_id,e.evidence_receipt_sha256,e.known_at,left(e.observation,160) preview
  FROM reality_internal.external_business_observation_outbox_v1 e
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
   e.event_id,p_owner,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=p_owner AND g.enabled
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=w.grant_activated_at
   AND least(g.expires_at,w.expires_at)>clock_timestamp()
  WHERE e.owner_id=p_owner AND e.source_provider='google-calendar' AND e.known_at<=clock_timestamp()
  ORDER BY e.known_at DESC,e.event_id LIMIT 5) c;
 RETURN jsonb_build_object('status','EXACT_SAVED_WORK_FRESH_CHOICES','owner_id',p_owner,'source_id',p_source,
  'source_head_sha256',h,'entries',entries,'targets',targets,'provider_read_authorized',false,'execution_authorized',false);
END $function$
;
REVOKE ALL ON FUNCTION public.reality_read_saved_work_fresh_choices_v1(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_saved_work_fresh_choices_v1(uuid,uuid,uuid,uuid) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_publish_conversational_reply_v1(p_user_id uuid, p_conversation_id uuid, p_request_id uuid, p_user_message_id uuid, p_content text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE latest uuid; existing record; result_id uuid; epoch record;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_CONVERSATION_SERVICE_ONLY'; END IF;
 IF p_user_id IS NULL OR p_conversation_id IS NULL OR p_request_id IS NULL OR p_user_message_id IS NULL
 OR length(btrim(coalesce(p_content,''))) NOT BETWEEN 1 AND 12000 THEN RAISE EXCEPTION 'CHAT_CONVERSATION_INPUT_INVALID';END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('reality-goal-pub-v1:'||p_user_id::text||':'||p_conversation_id::text,0));
 IF NOT EXISTS(SELECT 1 FROM public.reality_chat_messages m WHERE m.id=p_user_message_id AND m.user_id=p_user_id
  AND m.conversation_id=p_conversation_id AND m.request_id=p_request_id AND m.role='user') THEN
  RAISE EXCEPTION 'CHAT_CONVERSATION_USER_MESSAGE_NOT_COMMITTED'; END IF;
 SELECT id,content INTO existing FROM public.reality_chat_messages m WHERE m.user_id=p_user_id
  AND m.conversation_id=p_conversation_id AND m.request_id=p_request_id AND m.role='assistant';
 IF FOUND THEN
  IF existing.content IS DISTINCT FROM p_content THEN RAISE EXCEPTION 'CHAT_ATOMIC_ASSISTANT_ALREADY_PUBLISHED';END IF;
  RETURN existing.id;
 END IF;
 SELECT request_id INTO latest FROM public.reality_chat_messages m WHERE m.user_id=p_user_id
 AND m.conversation_id=p_conversation_id AND m.role='user' ORDER BY created_at DESC,id DESC LIMIT 1;
 IF latest IS DISTINCT FROM p_request_id THEN RAISE EXCEPTION 'CHAT_NEWER_USER_MESSAGE_DURING_COGNITION_RETRY_NEW_TURN';END IF;
 SELECT * INTO epoch FROM public.reality_read_execution_epoch(p_user_id,p_conversation_id);
 IF epoch.latest_user_request_id IS DISTINCT FROM p_request_id THEN
  RAISE EXCEPTION 'CHAT_NEWER_USER_MESSAGE_DURING_COGNITION_RETRY_NEW_TURN';
 END IF;
 result_id := public.reality_publish_assistant_if_goal_current(
   p_user_id,p_conversation_id,p_request_id,p_content,epoch.goal_revision,epoch.goal_transition_event_id);
 RETURN result_id;
END $function$
;
REVOKE ALL ON FUNCTION public.reality_publish_conversational_reply_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_publish_conversational_reply_v1(uuid,uuid,uuid,uuid,text) TO service_role;
-- These two unchanged host goal-epoch dependencies are fixture-only: no
-- goal interpretation, real grant or write to a live project is asserted.
GRANT SELECT,INSERT ON public.reality_chat_messages TO service_role;
CREATE FUNCTION public.reality_read_execution_epoch(p_user_id uuid,p_conversation_id uuid)
RETURNS TABLE(latest_user_request_id uuid,goal_revision bigint,goal_transition_event_id uuid)
LANGUAGE sql AS $fixture$
 SELECT m.request_id,0::bigint,NULL::uuid FROM public.reality_chat_messages m
 WHERE m.user_id=p_user_id AND m.conversation_id=p_conversation_id AND m.role='user'
 ORDER BY m.created_at DESC,m.id DESC LIMIT 1;
$fixture$;
CREATE FUNCTION public.reality_publish_assistant_if_goal_current(p_user_id uuid,p_conversation_id uuid,p_request_id uuid,p_content text,
 p_expected_goal_revision bigint,p_expected_last_goal_event_id uuid)
RETURNS uuid LANGUAGE sql AS $fixture$
 INSERT INTO public.reality_chat_messages(user_id,conversation_id,request_id,role,content)
 SELECT p_user_id,p_conversation_id,p_request_id,'assistant',p_content
 WHERE p_expected_goal_revision=0 AND p_expected_last_goal_event_id IS NULL
 RETURNING id;
$fixture$;
\ir ../sql/reality-isolate-discovery-chat-passive-apply-v1.sql
