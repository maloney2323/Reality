-- Read-only projection of the existing OSC Ledger into the existing signed-in
-- Chat thread. An advisory without an owner-directed message stays off Chat.
BEGIN;
CREATE FUNCTION public.reality_osc_list_current_conversation_v1(p_owner uuid,p_channel uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE a record; b jsonb; s jsonb; m jsonb; results jsonb:='[]'::jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_channel IS NULL THEN RETURN NULL; END IF;
 FOR a IN
  SELECT r.*,w.signed_basis FROM reality_internal.osc_exact_advisory_receipts_v1 r
  JOIN reality_internal.osc_admitted_wakes_v1 w ON w.event_id::text=r.binding->'loc'->>'eventId'
  WHERE r.binding->'scope'->>'owner'=p_owner::text AND w.signed_basis->>'channelId'=p_channel::text
   AND pg_catalog.jsonb_typeof(r.record->'advisory'->'owner_conversation')='object'
   AND (w.signed_basis->>'expiresAt')::timestamptz>pg_catalog.clock_timestamp()
  ORDER BY r.recorded_at DESC,r.receipt_key LIMIT 24
 LOOP
  b:=reality_internal.read_current_osc_advisory_basis_v1(a.binding->'loc');
  s:=b->'signedScope';
  IF s IS NULL
   OR (s->>'owner',s->>'channelId',s->>'projectionDigest',s->>'deliveryReceipt')
   IS DISTINCT FROM (p_owner::text,p_channel::text,a.binding->>'projectionDigest',a.binding->>'deliveryReceipt')
   OR a.binding->'scope' IS DISTINCT FROM reality_internal.osc_scope_identity_v1(s)
   OR a.record->>'key' IS DISTINCT FROM a.receipt_key
   OR a.record->>'receipt' IS DISTINCT FROM a.receipt_digest
   OR a.record->>'durable' IS DISTINCT FROM 'true'
   OR a.record->>'independently_verified' IS DISTINCT FROM 'false'
   OR a.record->>'execution_authorized' IS DISTINCT FROM 'false'
   OR a.record->'first'->>'raw_content_digest' IS DISTINCT FROM a.input_digest
   OR a.record->'final'->>'raw_content_digest' IS DISTINCT FROM a.output_digest
   OR coalesce(a.record->'first'->>'packet_id','')='' 
   OR a.record->'final'->>'parent_packet_id' IS DISTINCT FROM a.record->'first'->>'packet_id'
  THEN CONTINUE; END IF;
  m:=a.record->'advisory'->'owner_conversation';
  IF pg_catalog.jsonb_typeof(m->'message') IS DISTINCT FROM 'string'
   OR pg_catalog.length(pg_catalog.btrim(m->>'message')) NOT BETWEEN 1 AND 2600
   OR pg_catalog.jsonb_typeof(m->'why_contact_now') IS DISTINCT FROM 'string'
   OR pg_catalog.length(pg_catalog.btrim(m->>'why_contact_now')) NOT BETWEEN 1 AND 700
   OR pg_catalog.jsonb_typeof(m->'evidence') IS DISTINCT FROM 'array'
   OR pg_catalog.jsonb_typeof(b->'projection'->'evidence') IS DISTINCT FROM 'array' THEN CONTINUE; END IF;
  IF pg_catalog.jsonb_array_length(m->'evidence') NOT BETWEEN 1 AND 30 OR EXISTS(
   SELECT FROM pg_catalog.jsonb_array_elements(m->'evidence') AS refs(ref)
   WHERE pg_catalog.jsonb_typeof(ref)<>'string' OR NOT EXISTS(
    SELECT FROM pg_catalog.jsonb_array_elements(b->'projection'->'evidence') AS rows(e)
    WHERE e->'id'=ref AND e->>'readAuthorized'='true' AND e->'scopedTo'=s->'ledgerScope'
   )) THEN CONTINUE; END IF;
  results:=results||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
   'kind','OSC_GOVERNED_ADVISORY','owner_id',p_owner,'channel_id',p_channel,
   'receipt',a.receipt_digest,'recorded_at',a.recorded_at,'message',m->'message',
   'why_contact_now',m->'why_contact_now','evidence',m->'evidence',
   'independently_verified',false,'execution_authorized',false,'installation_authorized',false));
  IF pg_catalog.jsonb_array_length(results)>=8 THEN EXIT; END IF;
 END LOOP;
 RETURN results;
END $f$;
REVOKE ALL ON FUNCTION public.reality_osc_list_current_conversation_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role,reality_osc_worker,reality_osc_wake_intake;
GRANT EXECUTE ON FUNCTION public.reality_osc_list_current_conversation_v1(uuid,uuid) TO reality_osc_chat_issuer;
COMMIT;
