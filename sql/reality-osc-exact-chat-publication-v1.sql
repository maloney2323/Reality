-- Add a Chat projection to the existing exact request row, not a new queue,
-- feed or message engine. It does not store evidence, quote data or authority.
BEGIN;
ALTER TABLE reality_internal.osc_exact_reasoning_requests_v1 ADD COLUMN inline_publication_receipt text;
CREATE FUNCTION public.reality_osc_publish_exact_chat_pointer_v1(p jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE r record; card jsonb; h text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR p->>'kind' IS DISTINCT FROM 'OSC_EXACT_REASONING_APPROVAL' THEN RETURN NULL; END IF;
 SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1 q
  WHERE q.request_id::text=p->>'requestId' AND q.channel_id::text=p->>'channelId'
   AND q.binding->'scope'->>'owner'=p->>'owner' AND q.fingerprint=p->>'fingerprint' FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 card:=public.reality_osc_chat_exact_card_v1((p->>'owner')::uuid,r.channel_id,r.request_id);
 IF card->>'status' IS DISTINCT FROM 'OSC_EXACT_REASONING_REQUEST_CURRENT' THEN RETURN NULL; END IF;
 h:=coalesce(r.inline_publication_receipt,'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.jsonb_build_array('OSC_EXACT_REASONING_APPROVAL',r.request_id,r.fingerprint,r.channel_id,p->>'owner')::text,'UTF8')),'hex'));
 UPDATE reality_internal.osc_exact_reasoning_requests_v1 SET inline_publication_receipt=h
  WHERE request_id=r.request_id AND inline_publication_receipt IS NULL;
 RETURN pg_catalog.jsonb_build_object('status','OSC_EXACT_CHAT_APPROVAL_POSTED_OR_RECOVERED','receipt',h,
  'requestId',r.request_id,'fingerprint',r.fingerprint,'owner',p->'owner','channelId',r.channel_id,'kind',p->'kind',
  'execution_authorized',false,'installation_authorized',false,'new_source_access_authorized',false);
END $f$;
CREATE FUNCTION public.reality_osc_list_exact_chat_pointers_v1(p_owner uuid,p_channel uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE r record; cards jsonb:='[]'::jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL; END IF;
 FOR r IN SELECT request_id FROM reality_internal.osc_exact_reasoning_requests_v1 q
  WHERE q.channel_id=p_channel AND q.binding->'scope'->>'owner'=p_owner::text AND q.inline_publication_receipt IS NOT NULL
  AND EXISTS (
   SELECT FROM reality_internal.osc_admitted_wakes_v1 w
    WHERE w.event_id::text=q.binding->'loc'->>'eventId'
      AND (w.signed_basis->>'expiresAt')::timestamptz>pg_catalog.clock_timestamp()
  )
  AND NOT EXISTS (SELECT FROM reality_internal.osc_confirmed_owner_caps_v1 c WHERE c.request_id=q.request_id)
  ORDER BY q.request_id LIMIT 8
 LOOP
  IF public.reality_osc_chat_exact_card_v1(p_owner,p_channel,r.request_id)->>'status'='OSC_EXACT_REASONING_REQUEST_CURRENT'
  THEN cards:=cards||pg_catalog.jsonb_build_array(r.request_id); END IF;
 END LOOP;
 RETURN cards;
END $f$;
REVOKE ALL ON FUNCTION public.reality_osc_publish_exact_chat_pointer_v1(jsonb),
 public.reality_osc_list_exact_chat_pointers_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_osc_publish_exact_chat_pointer_v1(jsonb) TO reality_osc_worker;
GRANT EXECUTE ON FUNCTION public.reality_osc_list_exact_chat_pointers_v1(uuid,uuid) TO reality_osc_chat_issuer;
COMMIT;
