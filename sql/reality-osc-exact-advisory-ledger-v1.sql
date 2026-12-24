-- Candidate ONLY. No operational data or authority is installed by this file.
-- Dependency: the existing Governed Auto Trigger / permission issuer binding
-- supplies reality_internal.read_current_osc_advisory_basis_v1(jsonb).
-- It must lock the current exact signed wake and issuer grant while this
-- transaction runs, independently check the canonical open obligation, and
-- produce the scoped projection and (only after owner approval) exact permit.
-- No worker API can populate those inputs or mutate the original.
BEGIN;
CREATE TABLE reality_internal.osc_exact_advisory_receipts_v1 (
  receipt_key text PRIMARY KEY CHECK (receipt_key ~ '^sha256:[a-f0-9]{64}$'),
  binding jsonb NOT NULL,
  input_digest text NOT NULL CHECK (input_digest ~ '^sha256:[a-f0-9]{64}$'),
  output_digest text NOT NULL CHECK (output_digest ~ '^sha256:[a-f0-9]{64}$'),
  receipt_digest text NOT NULL CHECK (receipt_digest ~ '^sha256:[a-f0-9]{64}$'),
  record jsonb NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp()
);
CREATE TABLE reality_internal.osc_exact_reasoning_requests_v1 (
  request_id uuid UNIQUE NOT NULL DEFAULT pg_catalog.gen_random_uuid(),
  request_key text PRIMARY KEY CHECK (request_key ~ '^sha256:[a-f0-9]{64}$'),
  binding jsonb NOT NULL,
  request_digest text NOT NULL CHECK (request_digest ~ '^sha256:[a-f0-9]{64}$'),
  channel_id uuid NOT NULL,
  fingerprint text NOT NULL UNIQUE,
  model text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp()
);
CREATE TABLE reality_internal.osc_exact_reasoning_invocations_v1 (
  permit_receipt text PRIMARY KEY CHECK (permit_receipt ~ '^sha256:[a-f0-9]{64}$'),
  invocation_id uuid NOT NULL UNIQUE DEFAULT pg_catalog.gen_random_uuid(),
  binding jsonb NOT NULL,
  request_key text NOT NULL UNIQUE,
  request_digest text NOT NULL,
  reserved_microusd bigint NOT NULL CHECK (reserved_microusd>0),
  response jsonb,
  reserved_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp()
);
REVOKE ALL ON TABLE reality_internal.osc_exact_advisory_receipts_v1,
 reality_internal.osc_exact_reasoning_requests_v1,reality_internal.osc_exact_reasoning_invocations_v1
 FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.reality_osc_exact_advisory_ledger_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $body$
DECLARE basis jsonb; s jsonb; l jsonb; sig jsonb; bind jsonb; permit jsonb; req jsonb;
 k text; d text; verification jsonb; amount bigint; a record; r record; invocation record; pkt jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR pg_catalog.jsonb_typeof(p) IS DISTINCT FROM 'object'
 OR pg_catalog.octet_length(p::text)>290000
 OR p_phase IS NULL OR p_phase NOT IN ('scope','projection','read_advisory','append_advisory','prepare_reasoning',
                    'read_permit','reserve','record_response','check_invocation') THEN RETURN NULL; END IF;
 l:=CASE WHEN p_phase='scope' THEN p ELSE p->'loc' END;
 IF pg_catalog.jsonb_typeof(l) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 basis:=reality_internal.read_current_osc_advisory_basis_v1(l);
 s:=basis->'signedScope';
 IF s->>'status' IS DISTINCT FROM 'CURRENT_SIGNED_OPERATIONAL_ADVISORY_SCOPE'
 OR s->>'verified_signed_delivery' IS DISTINCT FROM 'true'
 OR s->>'current' IS DISTINCT FROM 'true' OR s->>'scope_verified' IS DISTINCT FROM 'true'
 OR (s->>'obligationOpen' IS DISTINCT FROM 'true' AND s->>'subjectKind' IS DISTINCT FROM 'SYSTEM_SCOPE')
 OR s->>'read_only' IS DISTINCT FROM 'true'
 OR s->>'execution_authorized' IS DISTINCT FROM 'false' OR s->>'installation_authorized' IS DISTINCT FROM 'false'
 OR s->>'effect' IS DISTINCT FROM 'READ_ONLY_OPERATIONAL_ADVISORY'
 OR NOT coalesce((s->>'expiresAt')::timestamptz>pg_catalog.clock_timestamp(),false)
 OR s->>'wake' IS DISTINCT FROM l->>'eventId' OR s->>'eventId' IS DISTINCT FROM l->>'eventId'
 OR s->>'deployment' IS DISTINCT FROM l->>'deployment' OR s->>'deliveryNonce' IS DISTINCT FROM l->>'deliveryNonce'
 THEN RETURN NULL; END IF;
 -- Independently bind the admitted scope to the existing Spine tip.
  PERFORM 1 FROM public.universe_events e
   WHERE e.continuity_root_id=(s->>'root')::uuid AND e.worldline_id=(s->>'worldline')::uuid
     AND 'sha256:'||e.lineage_hash=s->>'head'
     AND NOT EXISTS(SELECT FROM public.universe_events n
      WHERE n.continuity_root_id=e.continuity_root_id AND n.worldline_id=e.worldline_id
      AND n.parent_event_id=e.event_id)
   FOR SHARE OF e;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF p_phase='scope' THEN RETURN s; END IF;
 sig:=pg_catalog.jsonb_build_object('owner',s->'owner','root',s->'root','worldline',s->'worldline',
  'obligation',s->'obligation','head',s->'head','revision',s->'revision','authorityDoc',s->'authorityDoc',
  'ledgerScope',s->'ledgerScope','wake',s->'wake','observedAt',s->'observedAt');
 bind:=pg_catalog.jsonb_build_object('loc',l,'scope',sig,'projectionDigest',s->'projectionDigest',
       'deliveryReceipt',s->'deliveryReceipt');
 IF (p->'scope',p->'projectionDigest',p->'deliveryReceipt') IS DISTINCT FROM
   (sig,s->'projectionDigest',s->'deliveryReceipt') THEN RETURN NULL; END IF;
 IF p_phase='projection' THEN RETURN basis->'projection'; END IF;
 k:=p->>'key'; d:=p->>'requestDigest';
 IF coalesce(k,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 IF p_phase='read_advisory' THEN
  SELECT * INTO a FROM reality_internal.osc_exact_advisory_receipts_v1 WHERE receipt_key=k AND binding=bind;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN a.record;
 END IF;
 IF p_phase='append_advisory' THEN
  IF p->>'originalRemainsOpen' IS DISTINCT FROM 'true'
  OR p->'first'->>'raw_content_digest' IS DISTINCT FROM p->>'input'
  OR p->'final'->>'raw_content_digest' IS DISTINCT FROM p->>'output'
  OR p->'final'->>'parent_packet_id' IS DISTINCT FROM p->'first'->>'packet_id'
  OR p->'first'->>'source_ref' IS DISTINCT FROM s->>'obligation'
  OR p->'final'->>'source_ref' IS DISTINCT FROM k
  OR p->'first'->>'source' IS DISTINCT FROM 'OPERATIONAL_CONTINUITY_READBACK'
  OR p->'final'->>'source' IS DISTINCT FROM 'MODEL_INVESTIGATION'
  OR p->'first'->>'execution_authorized' IS DISTINCT FROM 'false'
  OR p->'final'->>'execution_authorized' IS DISTINCT FROM 'false'
  OR p->'first'->>'semantic_accuracy_verified' IS DISTINCT FROM 'false'
  OR p->'final'->>'semantic_accuracy_verified' IS DISTINCT FROM 'false'
  OR pg_catalog.jsonb_typeof(p->'advisory') IS DISTINCT FROM 'object'
  THEN RETURN NULL; END IF;
  -- Re-read the metered response and match the actual output, not just its
  -- provider ID. A worker cannot use a real invocation as cover for a
  -- different advisory, an independently verified finding or an action.
  SELECT i.* INTO invocation FROM reality_internal.osc_exact_reasoning_invocations_v1 i
   WHERE i.request_key=k AND i.binding=bind AND i.response->'data'->>'id'=p->>'responseId';
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT pg_catalog.jsonb_agg(c) INTO verification
   FROM pg_catalog.jsonb_array_elements(invocation.response->'data'->'output') m
   CROSS JOIN LATERAL pg_catalog.jsonb_array_elements(
    CASE WHEN m->>'type'='message' THEN m->'content' ELSE '[]'::jsonb END) c;
  IF pg_catalog.jsonb_array_length(verification) IS DISTINCT FROM 1
   OR verification->0->>'type' IS DISTINCT FROM 'output_text'
   OR (verification->0->>'text')::jsonb IS DISTINCT FROM p->'advisory'
   THEN RETURN NULL; END IF;
  pkt:=pg_catalog.jsonb_build_object('key',k,'head',s->'head','obligation',s->'obligation',
        'projectionDigest',s->'projectionDigest','input',p->'input','output',p->'output',
        'advisory',p->'advisory','first',p->'first','final',p->'final',
        'original_job_completed',false,'independently_verified',false,'execution_authorized',false,
        'durable',true);
  verification:=pg_catalog.to_jsonb('sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pkt::text,'UTF8')),'hex'));
  INSERT INTO reality_internal.osc_exact_advisory_receipts_v1
   (receipt_key,binding,input_digest,output_digest,receipt_digest,record)
   VALUES(k,bind,p->>'input',p->>'output',verification#>>'{}',pkt||pg_catalog.jsonb_build_object('receipt',verification))
   ON CONFLICT DO NOTHING;
  SELECT * INTO a FROM reality_internal.osc_exact_advisory_receipts_v1 WHERE receipt_key=k AND binding=bind;
  IF NOT FOUND OR a.record-'receipt' IS DISTINCT FROM pkt THEN RETURN NULL; END IF;
  RETURN a.record;
 END IF;
 IF coalesce(d,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p->>'model','')!~'^[A-Za-z0-9][A-Za-z0-9._-]{1,70}$'
 THEN RETURN NULL; END IF;
 IF p_phase='prepare_reasoning' THEN
  IF (p->>'channelId',p->>'effect',p->>'provider') IS DISTINCT FROM
   (s->>'channelId','READ_ONLY_OPERATIONAL_ADVISORY','OPENAI') THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.osc_exact_reasoning_requests_v1
   (request_key,binding,request_digest,channel_id,fingerprint,model)
   VALUES(k,bind,d,(p->>'channelId')::uuid,
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     pg_catalog.jsonb_build_array(bind,k,d,p->>'model','OPENAI','READ_ONLY_OPERATIONAL_ADVISORY')::text,'UTF8')),'hex'),p->>'model')
   ON CONFLICT DO NOTHING;
  SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1
   WHERE request_key=k AND request_digest=d AND binding=bind AND channel_id=(s->>'channelId')::uuid
     AND model=p->>'model' FOR SHARE;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN pg_catalog.jsonb_build_object('status','OSC_EXACT_REQUEST_STAGED_NOT_APPROVED',
    'owner',s->'owner','channelId',r.channel_id,'requestId',r.request_id,'requestDigest',r.request_digest,
    'fingerprint',r.fingerprint,'expiresAt',s->'expiresAt','effect','READ_ONLY_OPERATIONAL_ADVISORY',
    'execution_authorized',false,'installation_authorized',false,'new_source_access_authorized',false);
 END IF;
 SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1
  WHERE request_key=k AND request_digest=d AND binding=bind AND model=p->>'model' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- This receipt is from the existing authenticated Reality Chat issuer, not
 -- the pending draft, wake, old Work budget or SQL worker.
 permit:=basis->'currentOwnerPermit';
 IF permit->>'status' IS DISTINCT FROM 'EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT'
 OR permit->>'approved' IS DISTINCT FROM 'true' OR permit->>'approval_surface' IS DISTINCT FROM 'REALITY_CHAT'
 OR permit->>'provider' IS DISTINCT FROM 'OPENAI' OR permit->>'effect' IS DISTINCT FROM 'READ_ONLY_OPERATIONAL_ADVISORY'
 OR permit->>'read_only' IS DISTINCT FROM 'true' OR permit->>'execution_authorized' IS DISTINCT FROM 'false'
 OR permit->>'installation_authorized' IS DISTINCT FROM 'false'
 OR permit->>'maximumCalls' IS DISTINCT FROM '1'
 OR permit->>'fingerprint' IS DISTINCT FROM r.fingerprint OR permit->>'requestId' IS DISTINCT FROM r.request_id::text
 OR permit->>'key' IS DISTINCT FROM k OR permit->>'requestDigest' IS DISTINCT FROM d
 OR permit->'model' IS DISTINCT FROM p->'model'
 OR permit->'channelId' IS DISTINCT FROM s->'channelId'
 OR NOT coalesce((permit->>'expiresAt')::bigint>pg_catalog.date_part('epoch',pg_catalog.clock_timestamp())*1000,false)
 OR coalesce(permit->>'permitReceipt','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce((permit->>'capCents')::bigint,0) NOT BETWEEN 1 AND 1000000 THEN RETURN NULL; END IF;
 IF p_phase='read_permit' THEN
  RETURN permit||sig||pg_catalog.jsonb_build_object('projectionDigest',s->'projectionDigest',
     'deliveryReceipt',s->'deliveryReceipt','deployment',s->'deployment');
 END IF;
 IF p->>'permitReceipt' IS DISTINCT FROM permit->>'permitReceipt' THEN RETURN NULL; END IF;
 req:=pg_catalog.jsonb_build_object('key',k,'permitReceipt',p->'permitReceipt','requestDigest',d,'binding',bind,
      'model',permit->'model','provider','OPENAI','approval_surface','REALITY_CHAT','read_only',true,
      'execution_authorized',false,'installation_authorized',false);
 IF p_phase='reserve' THEN
  SELECT * INTO invocation FROM reality_internal.osc_exact_reasoning_invocations_v1 WHERE permit_receipt=p->>'permitReceipt';
  IF FOUND THEN
   IF invocation.binding IS DISTINCT FROM bind OR invocation.request_key<>k OR invocation.request_digest<>d
      OR invocation.response IS NULL THEN RETURN NULL; END IF;
   RETURN req||pg_catalog.jsonb_build_object('status','OSC_NATIVE_RESPONSE_RECOVERED','response',invocation.response);
  END IF;
  -- Conservative input bound uses issuer-approved model-specific cost data.
  -- A missing/unverified quote, unknown price or unbounded request fails closed.
  IF coalesce((p->>'requestBytes')::bigint,0) NOT BETWEEN 1 AND 14000
   OR coalesce((p->>'maxOutputTokens')::bigint,0) NOT BETWEEN 1 AND 1200
   OR permit->'verified_quote'->>'authority_current' IS DISTINCT FROM 'true'
   OR permit->'verified_quote'->>'model' IS DISTINCT FROM p->>'model'
   OR permit->'verified_quote'->>'requestDigest' IS DISTINCT FROM d
   OR permit->'verified_quote'->'maxOutputTokens' IS DISTINCT FROM p->'maxOutputTokens'
   OR coalesce((permit->'verified_quote'->>'reserved_microusd')::bigint,0)<=0 THEN RETURN NULL; END IF;
  amount:=(permit->'verified_quote'->>'reserved_microusd')::bigint;
  IF amount>(permit->>'capCents')::bigint*10000 THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.osc_exact_reasoning_invocations_v1
    (permit_receipt,binding,request_key,request_digest,reserved_microusd)
   VALUES(p->>'permitReceipt',bind,k,d,amount)
   ON CONFLICT DO NOTHING RETURNING * INTO invocation;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN req||pg_catalog.jsonb_build_object('status','EXACT_NATIVE_METER_INVOKE_ONCE','invocationId',invocation.invocation_id);
 END IF;
 SELECT * INTO invocation FROM reality_internal.osc_exact_reasoning_invocations_v1
 WHERE permit_receipt=p->>'permitReceipt' AND invocation_id::text=p->>'invocationId' AND binding=bind
 AND request_key=k AND request_digest=d FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase='check_invocation' THEN
  IF invocation.response IS NOT NULL THEN RETURN NULL; END IF;
  RETURN req||pg_catalog.jsonb_build_object('status','OSC_NATIVE_INVOCATION_CURRENT','invocationId',invocation.invocation_id);
 END IF;
 IF p_phase='record_response' AND p->'response'->>'status'='UNTRUSTED_ADVISORY_ONLY'
    AND p->'response'->>'production_changed'='false'
    AND p->'response'->'data'->>'model'=permit->>'model'
    AND p->'response'->'data'->'usage'->>'input_tokens'~'^[0-9]{1,6}$'
    AND p->'response'->'data'->'usage'->>'output_tokens'~'^[0-9]{1,6}$'
    AND (p->'response'->'data'->'usage'->>'input_tokens')::bigint<=(permit->'verified_quote'->>'inputTokens')::bigint
    AND (p->'response'->'data'->'usage'->>'output_tokens')::bigint<=(permit->'verified_quote'->>'maxOutputTokens')::bigint
    AND p->'response'->'data'->>'id'~'^resp_[A-Za-z0-9_-]{4,160}$'
    AND (invocation.response IS NULL OR invocation.response=p->'response') THEN
  UPDATE reality_internal.osc_exact_reasoning_invocations_v1 SET response=p->'response'
   WHERE invocation_id=invocation.invocation_id AND response IS NULL;
  RETURN pg_catalog.jsonb_build_object('status','OSC_NATIVE_RESPONSE_RECORDED','invocationId',invocation.invocation_id);
 END IF;
 RETURN NULL;
END $body$;
REVOKE ALL ON FUNCTION public.reality_osc_exact_advisory_ledger_v1(text,jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reality_osc_exact_advisory_ledger_v1(text,jsonb) TO reality_osc_worker;
COMMIT;
