-- Apply after the two existing OSC migrations, only in the authorized isolate.
BEGIN;
CREATE FUNCTION public.reality_osc_read_exact_approval_observation_v1(p jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE r record; b jsonb; s jsonb; permit jsonb; locator jsonb; ready boolean;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR pg_catalog.jsonb_typeof(p) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1 q
  WHERE q.request_id::text=p->>'requestId' AND q.channel_id::text=p->>'channelId'
    AND q.request_digest=p->>'requestDigest' AND q.fingerprint=p->>'fingerprint'
    AND q.binding->'scope'->>'owner'=p->>'owner' AND q.binding->'loc'->>'deployment'=p->>'deployment'
 FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 locator:=r.binding->'loc';
 b:=reality_internal.read_current_osc_advisory_basis_v1(locator);
 s:=b->'signedScope';
 IF s IS NULL OR (r.binding->'scope',r.binding->>'projectionDigest',r.binding->>'deliveryReceipt')
  IS DISTINCT FROM (reality_internal.osc_scope_identity_v1(s),s->>'projectionDigest',s->>'deliveryReceipt')
  THEN RETURN NULL; END IF;
 permit:=b->'currentOwnerPermit';
 IF permit IS NULL OR permit='null'::jsonb THEN
  IF EXISTS (SELECT FROM reality_internal.osc_confirmed_owner_caps_v1 c WHERE c.request_id=r.request_id)
   THEN RETURN NULL; END IF;
  RETURN pg_catalog.jsonb_build_object('status','OSC_APPROVAL_OR_QUOTE_PENDING');
 END IF;
 IF permit->>'status' IS DISTINCT FROM 'EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT'
 OR permit->'capCents' IS DISTINCT FROM p->'capCents'
 OR permit->>'approval_surface' IS DISTINCT FROM 'REALITY_CHAT'
 OR permit->>'provider' IS DISTINCT FROM 'OPENAI' THEN RETURN NULL; END IF;
 ready:=permit->'verified_quote' IS NOT NULL AND permit->'verified_quote'<>'null'::jsonb;
 IF ready AND (permit->'verified_quote'->>'permitReceipt' IS DISTINCT FROM permit->>'permitReceipt'
 OR permit->'verified_quote'->>'requestDigest' IS DISTINCT FROM r.request_digest
 OR permit->'verified_quote'->>'model' IS DISTINCT FROM r.model
 OR permit->'verified_quote'->>'authority_current' IS DISTINCT FROM 'true'
 OR coalesce(permit->'verified_quote'->>'quoteReceipt','')!~'^sha256:[a-f0-9]{64}$')
 THEN RETURN NULL; END IF;
 RETURN locator||pg_catalog.jsonb_build_object('status',CASE WHEN ready THEN 'OSC_EXACT_APPROVAL_AND_QUOTE_CURRENT' ELSE 'OSC_EXACT_APPROVAL_AWAITING_QUOTE' END,
  'owner',s->'owner','channelId',r.channel_id,'requestId',r.request_id,'fingerprint',r.fingerprint,
  'requestDigest',r.request_digest,'capCents',permit->'capCents','permitReceipt',permit->'permitReceipt',
  'quoteReceipt',permit->'verified_quote'->'quoteReceipt','expiresAt',s->'expiresAt','approvalSurface','REALITY_CHAT',
  'effect','READ_ONLY_OPERATIONAL_ADVISORY','execution_authorized',false,'installation_authorized',false,
  'new_source_access_authorized',false);
END $f$;
REVOKE ALL ON FUNCTION public.reality_osc_read_exact_approval_observation_v1(jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_osc_read_exact_approval_observation_v1(jsonb) TO reality_osc_wake_intake;
COMMIT;
