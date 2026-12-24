-- Isolated candidate. This does not grant any runtime user membership or
-- authorize installation, spending, a job, a shift, or broader reads.
-- Registry order: authority tables here, existing advisory Ledger migration,
-- then blocked-by-default ingress/issuer functions defined in this file.
BEGIN;
DO $roles$
BEGIN
 IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='reality_osc_wake_intake') THEN CREATE ROLE reality_osc_wake_intake NOLOGIN; END IF;
 IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='reality_osc_chat_issuer') THEN CREATE ROLE reality_osc_chat_issuer NOLOGIN; END IF;
 IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='reality_osc_worker') THEN CREATE ROLE reality_osc_worker NOLOGIN; END IF;
END $roles$;
CREATE TABLE reality_internal.osc_current_read_grants_v1 (
 id uuid PRIMARY KEY, binding jsonb NOT NULL, owner_policy_max_cents integer NOT NULL CHECK(owner_policy_max_cents>0 AND owner_policy_max_cents<=1000000),
 not_after timestamptz NOT NULL, revoked_at timestamptz
);
CREATE TABLE reality_internal.osc_admitted_wakes_v1 (
 event_id uuid PRIMARY KEY, nonce uuid NOT NULL UNIQUE, read_grant_id uuid NOT NULL
 REFERENCES reality_internal.osc_current_read_grants_v1(id), signed_basis jsonb NOT NULL, projection jsonb NOT NULL
);
CREATE TABLE reality_internal.osc_confirmed_owner_caps_v1 (
 event_id uuid PRIMARY KEY REFERENCES reality_internal.osc_admitted_wakes_v1(event_id),
 permit_receipt text NOT NULL UNIQUE, request_id uuid NOT NULL UNIQUE, fingerprint text NOT NULL,
 cap_cents integer NOT NULL CHECK(cap_cents>0), not_after timestamptz NOT NULL,
 verified_quote jsonb, revoked_at timestamptz
);
REVOKE ALL ON TABLE reality_internal.osc_current_read_grants_v1, reality_internal.osc_admitted_wakes_v1,
 reality_internal.osc_confirmed_owner_caps_v1 FROM PUBLIC, anon, authenticated, service_role;
CREATE FUNCTION reality_internal.osc_scope_identity_v1(s jsonb) RETURNS jsonb
 LANGUAGE sql IMMUTABLE SET search_path TO '' AS $f$
 SELECT pg_catalog.jsonb_build_object('owner',s->'owner','root',s->'root','worldline',s->'worldline',
  'obligation',s->'obligation','head',s->'head','revision',s->'revision','authorityDoc',s->'authorityDoc',
  'ledgerScope',s->'ledgerScope','wake',s->'wake','observedAt',s->'observedAt');
$f$;

CREATE FUNCTION reality_internal.read_current_osc_advisory_basis_v1(l jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE w record; g record; c record; pending record; s jsonb; signature_scope jsonb; p jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR
 pg_catalog.jsonb_typeof(l) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 -- Share locks cover revocation/expiry of both independent authorities.
 -- Writers of the canonical worldline must also honor the stream lock used
 -- by the Ledger before hosted installation; see qualification notes.
 SELECT * INTO w FROM reality_internal.osc_admitted_wakes_v1
 WHERE event_id::text=l->>'eventId' AND nonce::text=l->>'deliveryNonce'
 AND signed_basis->>'deployment'=l->>'deployment' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.osc_current_read_grants_v1 WHERE id=w.read_grant_id
 AND revoked_at IS NULL AND not_after>pg_catalog.clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 s:=w.signed_basis;
 -- Native tip check also applies to owner card read/approval and quote,
 -- not just the metered worker. Recheck again at provider boundaries.
 PERFORM 1 FROM public.universe_events e
  WHERE e.continuity_root_id=(s->>'root')::uuid AND e.worldline_id=(s->>'worldline')::uuid
    AND 'sha256:'||e.lineage_hash=s->>'head'
    AND NOT EXISTS(SELECT FROM public.universe_events n
     WHERE n.continuity_root_id=e.continuity_root_id AND n.worldline_id=e.worldline_id AND n.parent_event_id=e.event_id)
  FOR SHARE OF e;
 IF NOT FOUND THEN RETURN NULL; END IF;
 signature_scope:=reality_internal.osc_scope_identity_v1(s);
 IF (g.binding->'owner',g.binding->'root',g.binding->'worldline',g.binding->'authorityDoc',g.binding->'ledgerScope',
     g.binding->'channelId',g.binding->'deployment',g.binding->'subjectKind')
  IS DISTINCT FROM (s->'owner',s->'root',s->'worldline',s->'authorityDoc',s->'ledgerScope',
     s->'channelId',s->'deployment',s->'subjectKind') OR
  (s->>'expiresAt')::timestamptz<=pg_catalog.clock_timestamp()
 THEN RETURN NULL; END IF;
 -- A SYSTEM_SCOPE has an owner-approved standing mandate, not an open job.
 -- An obligation scope must still be explicitly tied to the original.
 IF (s->>'subjectKind'='SYSTEM_SCOPE' AND
     (s->>'obligation' IS DISTINCT FROM 'system:'||(s->>'root') OR g.binding->>'standingMandate' IS DISTINCT FROM 'true'))
  OR (s->>'subjectKind'='OPEN_OBLIGATION' AND
     (g.binding->'obligation' IS DISTINCT FROM s->'obligation' OR s->>'obligationOpen' IS DISTINCT FROM 'true'))
  OR coalesce(s->>'subjectKind','') NOT IN ('SYSTEM_SCOPE','OPEN_OBLIGATION') THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.osc_confirmed_owner_caps_v1 WHERE event_id=w.event_id
  AND revoked_at IS NULL AND not_after>pg_catalog.clock_timestamp() FOR SHARE;
 IF FOUND THEN
  SELECT * INTO pending FROM reality_internal.osc_exact_reasoning_requests_v1
   WHERE request_id=c.request_id AND fingerprint=c.fingerprint AND binding->'scope'=signature_scope
    AND binding->'loc'=l AND binding->>'projectionDigest'=s->>'projectionDigest'
    AND binding->>'deliveryReceipt'=s->>'deliveryReceipt' FOR SHARE;
  IF FOUND THEN p:=pg_catalog.jsonb_build_object(
   'status','EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT','approved',true,'approval_surface','REALITY_CHAT',
   'provider','OPENAI','effect','READ_ONLY_OPERATIONAL_ADVISORY','read_only',true,'execution_authorized',false,
   'installation_authorized',false,'maximumCalls',1,'fingerprint',c.fingerprint,'requestId',c.request_id,
   'key',pending.request_key,'requestDigest',pending.request_digest,'model',pending.model,'channelId',pending.channel_id,
   'permitReceipt',c.permit_receipt,'capCents',c.cap_cents,'expiresAt',pg_catalog.floor(pg_catalog.date_part('epoch',c.not_after)*1000)::bigint,
   'verified_quote',c.verified_quote); END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('signedScope',s,'projection',w.projection,'currentOwnerPermit',p,
   'ownerPolicyMaxCents',g.owner_policy_max_cents);
END $f$;

CREATE FUNCTION public.reality_osc_ingest_verified_wake_v1(grant_id uuid,s jsonb,projection_argument jsonb) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE g record; w record;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR
  pg_catalog.jsonb_typeof(s) IS DISTINCT FROM 'object' OR pg_catalog.jsonb_typeof(projection_argument) IS DISTINCT FROM 'object'
  OR pg_catalog.octet_length(projection_argument::text)>85000 OR
  s->>'verified_signed_delivery' IS DISTINCT FROM 'true' OR
  s->>'effect' IS DISTINCT FROM 'READ_ONLY_OPERATIONAL_ADVISORY' OR
  s->>'execution_authorized' IS DISTINCT FROM 'false' OR s->>'installation_authorized' IS DISTINCT FROM 'false' OR
  coalesce(s->>'deliveryReceipt','')!~'^sha256:[a-f0-9]{64}$' OR
  coalesce(s->>'projectionDigest','')!~'^sha256:[a-f0-9]{64}$' THEN RETURN false; END IF;
 SELECT * INTO g FROM reality_internal.osc_current_read_grants_v1 WHERE id=grant_id AND revoked_at IS NULL
 AND not_after>pg_catalog.clock_timestamp() FOR SHARE;
 IF NOT FOUND OR (g.binding->'owner',g.binding->'root',g.binding->'worldline',g.binding->'authorityDoc',g.binding->'ledgerScope',
     g.binding->'channelId',g.binding->'deployment',g.binding->'subjectKind')
  IS DISTINCT FROM (s->'owner',s->'root',s->'worldline',s->'authorityDoc',s->'ledgerScope',
     s->'channelId',s->'deployment',s->'subjectKind')
  OR (s->>'expiresAt')::timestamptz>g.not_after
  OR (s->>'observedAt')::timestamptz>pg_catalog.clock_timestamp()
  OR (s->>'expiresAt')::timestamptz<=pg_catalog.clock_timestamp()
 THEN RETURN false; END IF;
 INSERT INTO reality_internal.osc_admitted_wakes_v1 (event_id,nonce,read_grant_id,signed_basis,projection)
 VALUES((s->>'eventId')::uuid,(s->>'deliveryNonce')::uuid,grant_id,s,projection_argument) ON CONFLICT DO NOTHING;
 SELECT * INTO w FROM reality_internal.osc_admitted_wakes_v1 WHERE event_id::text=s->>'eventId';
 RETURN FOUND AND w.nonce::text=s->>'deliveryNonce' AND w.read_grant_id=grant_id
    AND w.signed_basis=s AND w.projection=projection_argument;
END $f$;

CREATE FUNCTION public.reality_osc_chat_exact_card_v1(owner_id uuid,channel_id uuid,request_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE r record; b jsonb; s jsonb;
BEGIN
 SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1 q WHERE q.request_id=$3
  AND q.channel_id=$2 AND q.binding->'scope'->>'owner'=$1::text;
 IF NOT FOUND THEN RETURN NULL; END IF;
 b:=reality_internal.read_current_osc_advisory_basis_v1(r.binding->'loc');
 s:=b->'signedScope';
 IF s IS NULL OR (r.binding->'scope',r.binding->>'projectionDigest',r.binding->>'deliveryReceipt')
  IS DISTINCT FROM (reality_internal.osc_scope_identity_v1(s), s->>'projectionDigest',s->>'deliveryReceipt')
  OR b->'currentOwnerPermit'->>'approved'='true' THEN RETURN NULL; END IF;
 RETURN pg_catalog.jsonb_build_object('status','OSC_EXACT_REASONING_REQUEST_CURRENT','requestId',r.request_id,
  'owner',$1,'channelId',$2,'fingerprint',r.fingerprint,'requestDigest',r.request_digest,'head',s->'head',
  'authorityDoc',s->'authorityDoc','projectionDigest',s->'projectionDigest','deliveryReceipt',s->'deliveryReceipt',
  'ownerPolicyMaxCents',b->'ownerPolicyMaxCents','effect','READ_ONLY_OPERATIONAL_ADVISORY',
  'provider','OPENAI','model',r.model,'maximumCalls',1,'expiresAt',s->'expiresAt',
  'execution_authorized',false,'installation_authorized',false,'new_source_access_authorized',false);
END $f$;

-- Must be called by the authenticated existing Reality Chat issuer after its
-- explicit owner decision check. The worker role and ordinary web roles have no
-- execute permission; Chat adapter does not interpret user body as session.
CREATE FUNCTION public.reality_osc_chat_confirm_exact_cap_v1(p jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE r record; card jsonb; saved record; e uuid; n integer; h text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR
  coalesce(p->>'issuerDecisionReceipt','')!~'^sha256:[a-f0-9]{64}$' OR
  p->>'approvalSurface' IS DISTINCT FROM 'REALITY_CHAT' OR
  p->>'explicitOwnerAction' IS DISTINCT FROM 'true' THEN RETURN NULL; END IF;
 SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1 q WHERE q.request_id::text=p->>'requestId'
  AND q.binding->'scope'->>'owner'=p->>'owner' AND q.channel_id::text=p->>'channelId'
  AND q.fingerprint=p->>'fingerprint' FOR SHARE;
 IF NOT FOUND OR p->>'requestDigest' IS DISTINCT FROM r.request_digest THEN RETURN NULL; END IF;
 e:=(r.binding->'loc'->>'eventId')::uuid;
 card:=public.reality_osc_chat_exact_card_v1((p->>'owner')::uuid,(p->>'channelId')::uuid,r.request_id);
 IF card IS NULL THEN
  -- An approval retry may recover the exact existing receipt but is never
  -- permitted after revocation/expiry or for a new cap/fingerprint.
  card:=reality_internal.read_current_osc_advisory_basis_v1(r.binding->'loc')->'currentOwnerPermit';
  IF card->>'requestId' IS DISTINCT FROM r.request_id::text OR card->>'capCents' IS DISTINCT FROM p->>'capCents'
     THEN RETURN NULL; END IF;
 ELSE
  n:=(p->>'capCents')::integer;
  IF n IS NULL OR n NOT BETWEEN 1 AND (card->>'ownerPolicyMaxCents')::integer THEN RETURN NULL; END IF;
  h:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_array(r.fingerprint,n,p->>'issuerDecisionReceipt','REALITY_CHAT')::text,'UTF8')),'hex');
  INSERT INTO reality_internal.osc_confirmed_owner_caps_v1 (event_id,permit_receipt,request_id,fingerprint,cap_cents,not_after)
   VALUES(e,h,r.request_id,r.fingerprint,n,(card->>'expiresAt')::timestamptz) ON CONFLICT DO NOTHING;
 END IF;
 SELECT * INTO saved FROM reality_internal.osc_confirmed_owner_caps_v1 WHERE event_id=e AND request_id=r.request_id
  AND revoked_at IS NULL AND not_after>pg_catalog.clock_timestamp() FOR SHARE;
 IF NOT FOUND OR saved.cap_cents::text IS DISTINCT FROM p->>'capCents' THEN RETURN NULL; END IF;
 RETURN pg_catalog.jsonb_build_object('status','OSC_OWNER_REASONING_APPROVED','owner',p->'owner','channelId',p->'channelId',
  'requestId',r.request_id,'fingerprint',r.fingerprint,'requestDigest',r.request_digest,'capCents',saved.cap_cents,
  'effect','READ_ONLY_OPERATIONAL_ADVISORY','provider','OPENAI','approval_surface','REALITY_CHAT','receipt',saved.permit_receipt,
  'execution_authorized',false,'installation_authorized',false,'new_source_access_authorized',false);
END $f$;
-- Existing owner approval service assertion; the receiving database role
-- must be mapped ONLY to the governed issuer, never the advisory worker.
CREATE FUNCTION public.reality_osc_issuer_register_read_grant_v1(p jsonb) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE r record;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p->>'effect' IS DISTINCT FROM 'READ_ONLY_OPERATIONAL_ADVISORY'
 OR p->>'execution_authorized' IS DISTINCT FROM 'false'
 OR p->>'installation_authorized' IS DISTINCT FROM 'false'
 OR coalesce(p->>'authorityDoc','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p->>'ledgerScope','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p->>'subjectKind','') NOT IN ('SYSTEM_SCOPE','OPEN_OBLIGATION')
 OR (p->>'subjectKind'='SYSTEM_SCOPE' AND p->>'standingMandate' IS DISTINCT FROM 'true')
 OR (p->>'subjectKind'='OPEN_OBLIGATION' AND coalesce(p->>'obligation','')='')
 OR p->>'owner' IS NULL OR p->>'root' IS NULL OR p->>'worldline' IS NULL OR p->>'channelId' IS NULL
 OR coalesce(p->>'deployment','')!~'^dpl_[a-zA-Z0-9]{8,96}$'
 OR NOT coalesce((p->>'notAfter')::timestamptz>pg_catalog.clock_timestamp(),false) THEN RETURN false; END IF;
 INSERT INTO reality_internal.osc_current_read_grants_v1(id,binding,owner_policy_max_cents,not_after)
 VALUES((p->>'grantId')::uuid,p,(p->>'ownerPolicyMaxCents')::integer,(p->>'notAfter')::timestamptz)
 ON CONFLICT DO NOTHING;
 SELECT * INTO r FROM reality_internal.osc_current_read_grants_v1 WHERE id::text=p->>'grantId' AND revoked_at IS NULL;
 RETURN FOUND AND r.binding=p;
END $f$;

CREATE FUNCTION public.reality_osc_issuer_bind_exact_quote_v1(p jsonb) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE r record; c record; q jsonb; input_n bigint; output_n bigint; exact_amount bigint;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
   OR p->>'authority_current' IS DISTINCT FROM 'true'
   OR coalesce(p->>'quoteReceipt','')!~'^sha256:[a-f0-9]{64}$'
   OR p->>'priceBasis' IS DISTINCT FROM 'openai-gpt54-standard-short-regional-ceiling-v1'
   OR p->>'model' IS DISTINCT FROM 'gpt-5.4-2026-03-05'
   OR coalesce(p->>'inputTokens','')!~'^[1-9][0-9]{0,5}$'
   OR coalesce(p->>'maxOutputTokens','')!~'^[1-9][0-9]{0,3}$'
   OR coalesce(p->>'reserved_microusd','')!~'^[1-9][0-9]{0,7}$' THEN RETURN false; END IF;
 input_n:=(p->>'inputTokens')::bigint;
 output_n:=(p->>'maxOutputTokens')::bigint;
 exact_amount:=((25*input_n+150*output_n)*11+99)/100;
 IF input_n>250000 OR output_n>1200 OR (p->>'reserved_microusd')::bigint<>exact_amount
 THEN RETURN false; END IF;
 SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1 WHERE request_id::text=p->>'requestId'
  AND request_digest=p->>'requestDigest' AND model=p->>'model' FOR SHARE;
 IF NOT FOUND THEN RETURN false; END IF;
 q:=reality_internal.read_current_osc_advisory_basis_v1(r.binding->'loc')->'currentOwnerPermit';
 IF q->>'permitReceipt' IS DISTINCT FROM p->>'permitReceipt' OR q->>'requestId' IS DISTINCT FROM r.request_id::text
  OR q->>'status' IS DISTINCT FROM 'EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT'
  OR (p->>'reserved_microusd')::bigint>(q->>'capCents')::bigint*10000 THEN RETURN false; END IF;
 UPDATE reality_internal.osc_confirmed_owner_caps_v1 SET verified_quote=p
 WHERE permit_receipt=p->>'permitReceipt' AND verified_quote IS NULL AND revoked_at IS NULL
   AND not_after>pg_catalog.clock_timestamp();
 SELECT * INTO c FROM reality_internal.osc_confirmed_owner_caps_v1 WHERE permit_receipt=p->>'permitReceipt'
 AND revoked_at IS NULL AND not_after>pg_catalog.clock_timestamp();
 RETURN FOUND AND c.verified_quote=p;
END $f$;
CREATE FUNCTION public.reality_osc_issuer_revoke_exact_v1(p_kind text,p_id text) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN false; END IF;
 IF p_kind='READ_GRANT' THEN
  UPDATE reality_internal.osc_current_read_grants_v1 SET revoked_at=pg_catalog.clock_timestamp()
   WHERE id::text=p_id AND revoked_at IS NULL;
 ELSIF p_kind='CAPPED_PERMIT' THEN
  UPDATE reality_internal.osc_confirmed_owner_caps_v1 SET revoked_at=pg_catalog.clock_timestamp()
   WHERE permit_receipt=p_id AND revoked_at IS NULL;
 ELSE RETURN false; END IF;
 RETURN FOUND;
END $f$;
REVOKE ALL ON FUNCTION public.reality_osc_issuer_register_read_grant_v1(jsonb),public.reality_osc_issuer_bind_exact_quote_v1(jsonb),
 public.reality_osc_issuer_revoke_exact_v1(text,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reality_osc_issuer_register_read_grant_v1(jsonb),
 public.reality_osc_issuer_revoke_exact_v1(text,text) TO reality_osc_chat_issuer;
GRANT EXECUTE ON FUNCTION public.reality_osc_issuer_bind_exact_quote_v1(jsonb) TO reality_osc_worker;
REVOKE ALL ON FUNCTION reality_internal.osc_scope_identity_v1(jsonb),reality_internal.read_current_osc_advisory_basis_v1(jsonb),
 public.reality_osc_ingest_verified_wake_v1(uuid,jsonb,jsonb),public.reality_osc_chat_exact_card_v1(uuid,uuid,uuid),
 public.reality_osc_chat_confirm_exact_cap_v1(jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reality_osc_ingest_verified_wake_v1(uuid,jsonb,jsonb) TO reality_osc_wake_intake;
GRANT EXECUTE ON FUNCTION public.reality_osc_chat_exact_card_v1(uuid,uuid,uuid),
 public.reality_osc_chat_confirm_exact_cap_v1(jsonb) TO reality_osc_chat_issuer;
COMMIT;
