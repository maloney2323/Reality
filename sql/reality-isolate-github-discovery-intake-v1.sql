-- Draft only. No rows, approved intent, timers, credentials, or wakes are seeded.
BEGIN;
CREATE TABLE reality_internal.isolate_github_evidence_capture_intents_v1 (
 capture_id uuid PRIMARY KEY,
 trial_id uuid NOT NULL REFERENCES reality_internal.isolate_ppf_openai_trial_v1(trial_id),
 owner_id uuid NOT NULL,
 scope_id uuid NOT NULL,
 scope_revision text NOT NULL CHECK(scope_revision ~ '^sha256:[0-9a-f]{64}$'),
 repository_id text NOT NULL CHECK(repository_id='1388852445'),
 delegation_activated_at timestamptz NOT NULL,
 allowed_from timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK(expires_at>allowed_from AND expires_at<=allowed_from+interval '30 minutes'),
 revoked_at timestamptz,
 lease_id uuid,
 lease_until timestamptz,
 event_id uuid REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 checked_at timestamptz,
 no_items_in_window boolean NOT NULL DEFAULT false
);
ALTER TABLE reality_internal.isolate_github_evidence_capture_intents_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_github_evidence_capture_intents_v1 FROM PUBLIC,anon,authenticated,service_role;

-- Withdraw the same immutable evidence receipt in the common native
-- history/Chat scope when its exact capture is revoked. Shared duplicate
-- intents cannot resurrect it. Receipts and observations are not erased.
CREATE FUNCTION reality_internal.revoke_isolated_github_capture_source_v1()
 RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $revoke$
BEGIN
 UPDATE reality_internal.external_observation_source_scope_v1
  SET revoked_at=coalesce(revoked_at,NEW.revoked_at)
  WHERE event_id=OLD.event_id AND owner_id=OLD.owner_id AND source_system='github-work'
   AND source_ref='provider:github-work:maloney2323/Reality' AND scope_id=OLD.scope_id
   AND scope_revision=OLD.scope_revision AND grant_activated_at=OLD.delegation_activated_at;
 RETURN NULL;
END $revoke$;
REVOKE ALL ON FUNCTION reality_internal.revoke_isolated_github_capture_source_v1()
 FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER revoke_isolated_github_capture_source_v1
 AFTER UPDATE OF revoked_at ON reality_internal.isolate_github_evidence_capture_intents_v1
 FOR EACH ROW WHEN (OLD.revoked_at IS NULL AND NEW.revoked_at IS NOT NULL AND OLD.event_id IS NOT NULL)
 EXECUTE FUNCTION reality_internal.revoke_isolated_github_capture_source_v1();

CREATE FUNCTION public.reality_isolate_github_evidence_intake_v1(
 p_capability text,p_trial uuid,p_owner uuid,p_deployment text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER VOLATILE SET search_path='' AS $fn$
DECLARE
 t reality_internal.isolate_ppf_openai_trial_v1%rowtype;
 s reality_internal.isolate_github_evidence_capture_intents_v1%rowtype;
 g reality_internal.owner_routine_delegations_v1%rowtype;
 e reality_internal.external_business_observation_outbox_v1%rowtype;
 dispatch jsonb; cap text; h text; observed timestamptz; effective timestamptz; rev text;
 source constant text:='provider:github-work:maloney2323/Reality';
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$' OR p_trial IS NULL OR p_owner IS NULL OR p_deployment IS NULL
 OR coalesce(p_phase,'') NOT IN ('ready','reserve','access','commit','publish','ack','claim','read','record')
 OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO t FROM reality_internal.isolate_ppf_openai_trial_v1
  WHERE trial_id=p_trial AND owner_id=p_owner AND deployment_id=p_deployment
    AND capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
    AND approved_at<=clock_timestamp() AND expires_at>clock_timestamp() AND revoked_at IS NULL
  FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('claim','read','record') THEN
  IF p_payload->>'owner_id' IS DISTINCT FROM p_owner::text OR p_payload->>'source_ref' IS DISTINCT FROM source
    OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
    OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9-]{36}$' THEN RETURN NULL; END IF;
  SELECT * INTO s FROM reality_internal.isolate_github_evidence_capture_intents_v1
   WHERE owner_id=p_owner AND trial_id=p_trial AND event_id::text=p_payload->>'event_id'
     AND revoked_at IS NULL AND allowed_from<=clock_timestamp() AND expires_at>clock_timestamp()
   ORDER BY checked_at,capture_id LIMIT 1 FOR SHARE;
 ELSE
  IF coalesce(p_payload->>'capture_id','') !~ '^[a-f0-9-]{36}$' THEN RETURN NULL; END IF;
  SELECT * INTO s FROM reality_internal.isolate_github_evidence_capture_intents_v1
   WHERE owner_id=p_owner AND trial_id=p_trial AND capture_id::text=p_payload->>'capture_id'
    AND revoked_at IS NULL AND allowed_from<=clock_timestamp() AND expires_at>clock_timestamp()
   FOR UPDATE;
 END IF;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('claim','read','record') THEN
  -- The existing worker broker rechecks the original evidence-only grant.
  -- Avoid holding the grant while requesting its pre-existing source lock.
  IF s.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
  SELECT id.* INTO e FROM reality_internal.external_business_observation_outbox_v1 id
   WHERE id.event_id=s.event_id AND id.owner_id=p_owner AND id.source_ref=source AND id.source_provider='github-work'
    AND id.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256';
  IF NOT FOUND THEN RETURN NULL; END IF;
  cap:=encode(sha256(convert_to(p_capability||':'||e.event_id::text,'UTF8')),'hex');
  RETURN public.reality_isolate_exact_release_observation_v1(cap,s.scope_revision,p_phase,p_payload-'fresh_calendar_available');
 END IF;
 SELECT * INTO g FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
   AND activated_at=s.delegation_activated_at AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND OR least(t.expires_at,s.expires_at)<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='ready' THEN
  RETURN jsonb_build_object('status','EXACT_GITHUB_CAPTURE_READY','capture_id',s.capture_id);
 END IF;
 IF s.event_id IS NOT NULL THEN
  SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1
  WHERE event_id=s.event_id AND owner_id=p_owner AND source_provider='github-work' AND source_ref=source;
  IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM reality_internal.external_observation_source_scope_v1 w
   WHERE w.event_id=e.event_id AND w.owner_id=e.owner_id AND w.evidence_receipt_sha256=e.evidence_receipt_sha256
     AND w.source_system='github-work' AND w.source_ref=source AND w.scope_id=s.scope_id
     AND w.scope_revision=s.scope_revision AND w.grant_activated_at=s.delegation_activated_at
     AND w.revoked_at IS NULL AND w.expires_at>clock_timestamp()) THEN RETURN NULL; END IF;
  dispatch:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',p_owner,
   'event_id',e.event_id,'source_ref',source,'evidence_receipt_sha256',e.evidence_receipt_sha256);
  IF p_phase='ack' AND p_payload->>'receipt' IS NOT DISTINCT FROM e.evidence_receipt_sha256 THEN
   UPDATE reality_internal.external_business_observation_outbox_v1 SET published_at=coalesce(published_at,clock_timestamp())
    WHERE event_id=e.event_id;
   RETURN jsonb_build_object('status','GITHUB_CAPTURE_PUBLISHED');
  END IF;
  IF p_phase NOT IN ('reserve','publish') THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('status',CASE WHEN e.published_at IS NULL THEN 'GITHUB_CAPTURE_PENDING_PUBLICATION'
     ELSE 'GITHUB_CAPTURE_ALREADY_PUBLISHED' END,'delivery',dispatch);
 END IF;
 IF s.checked_at IS NOT NULL THEN RETURN jsonb_build_object('status','GITHUB_CAPTURE_NO_CHANGE'); END IF;
 IF p_phase='reserve' THEN
  IF s.lease_until>clock_timestamp() THEN RETURN jsonb_build_object('status','GITHUB_CAPTURE_LEASE_BUSY'); END IF;
  UPDATE reality_internal.isolate_github_evidence_capture_intents_v1
   SET lease_id=gen_random_uuid(),lease_until=least(clock_timestamp()+interval '65 seconds',s.expires_at,t.expires_at)
   WHERE capture_id=s.capture_id RETURNING * INTO s;
  RETURN jsonb_build_object('status','GITHUB_CAPTURE_LEASED','lease_id',s.lease_id);
 END IF;
 IF s.lease_id IS NULL OR p_payload->>'lease_id' IS DISTINCT FROM s.lease_id::text OR s.lease_until<=clock_timestamp()
 THEN RETURN NULL; END IF;
 IF p_phase='access' THEN RETURN jsonb_build_object('status','GITHUB_CAPTURE_READ_CURRENT'); END IF;
 IF p_phase<>'commit' THEN RETURN NULL; END IF;
 IF (p_payload - ARRAY['capture_id','lease_id','checked_at','effective_at','source_revision_sha256','observation','record_count'])<>'{}'::jsonb
  OR coalesce(p_payload->>'record_count','') !~ '^([0-9]|[1-3][0-9]|40)$'
  OR coalesce(p_payload->>'source_revision_sha256','') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_payload->>'checked_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T' THEN RETURN NULL; END IF;
 BEGIN
  observed:=(p_payload->>'checked_at')::timestamptz;
  effective:=(p_payload->>'effective_at')::timestamptz;
 EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
 IF observed<s.allowed_from OR observed>clock_timestamp()+interval '2 seconds'
  OR (effective IS NOT NULL AND effective>observed) THEN RETURN NULL; END IF;
 IF p_payload->>'record_count'='0' THEN
  UPDATE reality_internal.isolate_github_evidence_capture_intents_v1 SET checked_at=observed,no_items_in_window=true
   WHERE capture_id=s.capture_id;
  RETURN jsonb_build_object('status','GITHUB_CAPTURE_NO_CHANGE');
 END IF;
 IF length(coalesce(p_payload->>'observation','')) NOT BETWEEN 12 AND 500 THEN RETURN NULL; END IF;
 rev:='sha256:'||encode(sha256(convert_to(jsonb_build_array(s.scope_id,s.scope_revision,
   p_payload->>'source_revision_sha256',p_payload->>'observation')::text,'UTF8')),'hex');
 h:='sha256:'||encode(sha256(convert_to(jsonb_build_array(p_owner,source,rev)::text,'UTF8')),'hex');
 INSERT INTO reality_internal.external_business_observation_outbox_v1
  (intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,
   effective_at,known_at,observation)
 VALUES('sha256:'||encode(sha256(convert_to(s.capture_id::text,'UTF8')),'hex'),'github-work',p_owner,source,rev,h,
   effective,clock_timestamp(),p_payload->>'observation')
 ON CONFLICT(owner_id,source_ref,provider_revision_sha256) DO NOTHING;
 SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1
  WHERE owner_id=p_owner AND source_ref=source AND provider_revision_sha256=rev;
 IF NOT FOUND THEN RETURN NULL; END IF;
 cap:=encode(sha256(convert_to(p_capability||':'||e.event_id::text,'UTF8')),'hex');
 INSERT INTO reality_internal.external_observation_source_scope_v1
  (event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
   grant_activated_at,expires_at,business_delivery_capability_sha256)
 VALUES(e.event_id,p_owner,'github-work',source,e.evidence_receipt_sha256,s.scope_id,s.scope_revision,
   s.delegation_activated_at,least(t.expires_at,s.expires_at,g.expires_at),
   'sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'))
 ON CONFLICT(event_id) DO NOTHING;
 UPDATE reality_internal.isolate_github_evidence_capture_intents_v1 SET event_id=e.event_id,checked_at=observed
  WHERE capture_id=s.capture_id;
 RETURN jsonb_build_object('status','GITHUB_CAPTURE_COMMITTED');
END $fn$;
REVOKE ALL ON FUNCTION public.reality_isolate_github_evidence_intake_v1(text,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_github_evidence_intake_v1(text,uuid,uuid,text,text,jsonb) TO service_role;
COMMIT;
