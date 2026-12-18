ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS release_delivery_capability_sha256 text CHECK(
  release_delivery_capability_sha256 IS NULL OR
  (source_system='reality-release' AND release_delivery_capability_sha256 ~ '^sha256:[0-9a-f]{64}$'));

CREATE UNIQUE INDEX IF NOT EXISTS external_observation_release_delivery_capability_v1
 ON reality_internal.external_observation_source_scope_v1(release_delivery_capability_sha256)
 WHERE release_delivery_capability_sha256 IS NOT NULL;

CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $release$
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
END $release$;
REVOKE ALL ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb) TO service_role;
