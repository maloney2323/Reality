BEGIN;
-- The shared external-inquiry Ledger owns continuity; the trial meter only enforces cost.
ALTER TABLE reality_internal.external_universe_inquiry_v1 ADD COLUMN IF NOT EXISTS provider_handoff jsonb NOT NULL DEFAULT '{}'::jsonb;
CREATE OR REPLACE FUNCTION reality_internal.external_universe_provider_checkpoint_v1(
 p_event uuid,p_trial uuid,p_phase text,p jsonb)
 RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE u reality_internal.external_universe_inquiry_v1%ROWTYPE; entry jsonb;
 request_digest text:=p->>'request_sha256'; p_attempt uuid;
 p_state text:=p->>'state'; p_response jsonb:=nullif(p->'response','null'::jsonb);
BEGIN
 IF p_event IS NULL OR p_trial IS NULL OR coalesce(p_phase,'') NOT IN ('provider_checkpoint_read','provider_checkpoint_write')
 OR jsonb_typeof(p) IS DISTINCT FROM 'object' OR coalesce(request_digest,'') !~ '^sha256:[0-9a-f]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO u FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=p_event FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 entry:=u.provider_handoff->request_digest;
 IF p_phase='provider_checkpoint_read' THEN
  IF (p-'request_sha256')<>'{}'::jsonb THEN RETURN NULL; END IF;
  IF entry IS NOT NULL THEN
   IF entry->>'state'='COMPLETED' THEN RETURN jsonb_build_object('state','COMPLETED','response',entry->'response'); END IF;
   RETURN jsonb_build_object('state','HELD');
  END IF;
  IF u.claim_until<=clock_timestamp() OR u.receipt IS NOT NULL OR EXISTS(
   SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_calls_v1 c WHERE c.trial_id=p_trial AND c.lane='universe'
    AND (u.provider_handoff->c.request_sha256->>'attempt_id' IS DISTINCT FROM c.attempt_id::text
      OR u.provider_handoff->c.request_sha256->>'claim_id' IS DISTINCT FROM u.claim_id::text
      OR u.provider_handoff->c.request_sha256->>'state' IS DISTINCT FROM 'COMPLETED'))
  THEN RETURN jsonb_build_object('state','HELD'); END IF;
  RETURN jsonb_build_object('state','NEW');
 END IF;
 IF (p-ARRAY['request_sha256','attempt_id','state','response'])<>'{}'::jsonb OR entry IS NULL
  OR coalesce(p->>'attempt_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' THEN RETURN NULL; END IF;
 p_attempt:=(p->>'attempt_id')::uuid;
 IF p_attempt IS NULL OR coalesce(p_state,'') NOT IN
   ('COMPLETED','PROVIDER_OUTCOME_UNKNOWN','PROVIDER_HTTP_FAILURE','PROVIDER_RESPONSE_NOT_USABLE')
 OR (p_state='COMPLETED' AND (jsonb_typeof(p_response) IS DISTINCT FROM 'object'
   OR (p_response-ARRAY['id','model','status','output'])<>'{}'::jsonb
   OR octet_length(p_response::text)>20000
   OR p_response->>'model' IS DISTINCT FROM 'gpt-5.4-2026-03-05'
   OR p_response->>'status' IS DISTINCT FROM 'completed'
   OR coalesce(p_response->>'id','') !~ '^resp_[A-Za-z0-9_-]{1,120}$'
   OR jsonb_typeof(p_response->'output') IS DISTINCT FROM 'array'))
 OR (p_state<>'COMPLETED' AND p_response IS NOT NULL) THEN RETURN NULL; END IF;

 IF (entry->>'attempt_id') IS DISTINCT FROM p_attempt::text OR NOT EXISTS (
  SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_calls_v1 c WHERE c.trial_id=p_trial AND c.attempt_id=p_attempt
   AND c.lane='universe' AND c.request_sha256=request_digest) THEN RETURN NULL; END IF;
 IF entry->>'state'<>'RESERVED' THEN
  IF entry->>'state'=p_state AND (nullif(entry->'response','null'::jsonb)) IS NOT DISTINCT FROM p_response
  THEN RETURN jsonb_build_object('state',p_state); END IF;
  RETURN NULL;
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET provider_handoff=provider_handoff||
  jsonb_build_object(request_digest,entry||jsonb_build_object('state',p_state,'response',p_response,'recorded_at',clock_timestamp()))
 WHERE event_id=p_event;
 RETURN jsonb_build_object('state',p_state);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.external_universe_provider_checkpoint_v1(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.reality_isolate_github_evidence_intake_v1(p_capability text, p_trial uuid, p_owner uuid, p_deployment text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
 t reality_internal.isolate_ppf_openai_trial_v1%rowtype;
 s reality_internal.isolate_github_evidence_capture_intents_v1%rowtype;
 r reality_internal.isolate_github_trial_owner_reviews_v1%rowtype;
 e reality_internal.external_business_observation_outbox_v1%rowtype;
 dispatch jsonb; cap text; h text; observed timestamptz; effective timestamptz; rev text;
 source constant text:='provider:github-work:maloney2323/Reality';
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$' OR p_trial IS NULL OR p_owner IS NULL OR p_deployment IS NULL
 OR coalesce(p_phase,'') NOT IN ('ready','reserve','access','commit','publish','ack','claim','read','record','reconsider_claim','reconsider_current','reconsider_ready','provider_checkpoint_read','provider_checkpoint_write')
 OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 -- Hold the consent lock first, matching revoke and Start.
 SELECT * INTO r FROM reality_internal.isolate_github_trial_owner_reviews_v1
  WHERE trial_id=p_trial AND owner_id=p_owner AND deployment_id=p_deployment
    AND approved_at<=clock_timestamp() AND expires_at>clock_timestamp() AND revoked_at IS NULL
    AND startup_capture_id IS NOT NULL AND startup_requested_at IS NOT NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO t FROM reality_internal.isolate_ppf_openai_trial_v1
  WHERE trial_id=p_trial AND owner_id=p_owner AND deployment_id=p_deployment
    AND capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
    AND approved_at=r.approved_at AND expires_at>clock_timestamp() AND revoked_at IS NULL
  FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('provider_checkpoint_read','provider_checkpoint_write') THEN
  SELECT * INTO s FROM reality_internal.isolate_github_evidence_capture_intents_v1
   WHERE owner_id=p_owner AND trial_id=p_trial AND capture_id=r.startup_capture_id AND event_id IS NOT NULL
     AND revoked_at IS NULL AND allowed_from<=clock_timestamp() AND expires_at>clock_timestamp() FOR SHARE;
 ELSIF p_phase IN ('claim','read','record','reconsider_claim','reconsider_current','reconsider_ready') THEN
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
 IF NOT FOUND OR s.capture_id<>r.startup_capture_id OR s.repository_id<>'1388852445'
   OR s.scope_id<>r.trial_id OR s.scope_revision IS DISTINCT FROM r.approval_receipt_sha256
   OR s.delegation_activated_at<>r.approved_at THEN RETURN NULL; END IF;
 IF p_phase IN ('provider_checkpoint_read','provider_checkpoint_write') THEN
  SELECT q.* INTO e FROM reality_internal.external_business_observation_outbox_v1 q
  WHERE q.event_id=s.event_id AND q.owner_id=p_owner AND q.source_ref=source AND q.source_provider='github-work';
  IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM reality_internal.read_external_observation_source_scope_v1(
    e.event_id,p_owner,e.evidence_receipt_sha256) s2 WHERE s2.scope_id=s.scope_id AND s2.scope_revision=s.scope_revision
    AND s2.grant_activated_at=s.delegation_activated_at) THEN RETURN NULL; END IF;
  RETURN reality_internal.external_universe_provider_checkpoint_v1(e.event_id,p_trial,p_phase,p_payload);
 END IF;
 IF p_phase IN ('claim','read','record','reconsider_claim','reconsider_current','reconsider_ready') THEN
  SELECT id.* INTO e FROM reality_internal.external_business_observation_outbox_v1 id
   WHERE id.event_id=s.event_id AND id.owner_id=p_owner AND id.source_ref=source AND id.source_provider='github-work'
    AND id.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256';
  IF NOT FOUND THEN RETURN NULL; END IF;
  cap:=encode(sha256(convert_to(p_capability||':'||e.event_id::text,'UTF8')),'hex');
  RETURN public.reality_isolate_exact_release_observation_v1(cap,s.scope_revision,p_phase,p_payload-'fresh_calendar_available');
 END IF;
 IF least(r.expires_at,t.expires_at,s.expires_at)<=clock_timestamp() THEN RETURN NULL; END IF;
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
   s.delegation_activated_at,least(t.expires_at,s.expires_at,r.expires_at),
   'sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'))
 ON CONFLICT(event_id) DO NOTHING;
 UPDATE reality_internal.isolate_github_evidence_capture_intents_v1 SET event_id=e.event_id,checked_at=observed
  WHERE capture_id=s.capture_id;
 RETURN jsonb_build_object('status','GITHUB_CAPTURE_COMMITTED');
END $function$;
CREATE OR REPLACE FUNCTION public.reality_isolate_reserve_ppf_openai_trial_v1(p_capability text, p_trial uuid, p_owner uuid, p_deployment text, p_lane text, p_attempt uuid, p_request_sha256 text, p_input_tokens integer, p_max_output_tokens integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE current_row reality_internal.isolate_ppf_openai_trial_v1%ROWTYPE;
 amount integer; total integer; inquiry reality_internal.external_universe_inquiry_v1%ROWTYPE;
BEGIN
 IF p_capability IS NULL OR p_capability !~ '^[a-f0-9]{64}$'
  OR p_trial IS NULL OR p_owner IS NULL OR p_deployment IS NULL OR p_lane IS NULL
  OR p_lane NOT IN ('universe','chat') THEN RETURN NULL; END IF;
 -- A staged budget is not permission to contact the provider. Lock owner consent
 -- before the budget, in the same order used by withdrawal.
 PERFORM 1 FROM reality_internal.isolate_github_trial_owner_reviews_v1 r
 JOIN reality_internal.isolate_github_evidence_capture_intents_v1 i
  ON i.capture_id=r.startup_capture_id AND i.trial_id=r.trial_id AND i.owner_id=r.owner_id
 WHERE r.trial_id=p_trial AND r.owner_id=p_owner AND r.deployment_id=p_deployment
   AND r.approved_at<=clock_timestamp() AND r.startup_requested_at IS NOT NULL
   AND r.approved_at=i.delegation_activated_at AND i.scope_id=r.trial_id
   AND i.scope_revision=r.approval_receipt_sha256 AND i.repository_id='1388852445'
   AND r.revoked_at IS NULL AND i.revoked_at IS NULL AND i.allowed_from<=clock_timestamp()
   AND least(r.expires_at,i.expires_at)>clock_timestamp()
 FOR SHARE OF r;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO current_row FROM reality_internal.isolate_ppf_openai_trial_v1
 WHERE singleton AND trial_id=p_trial AND owner_id=p_owner AND deployment_id=p_deployment
  AND capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND approved_at<=clock_timestamp() AND expires_at>clock_timestamp()
 FOR UPDATE;
 IF NOT FOUND OR (current_row.reserved_microusd>=1000000 OR current_row.reserved_calls>=8
  OR current_row.reserved_input_tokens>=80000) THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.isolate_github_evidence_capture_intents_v1 i
 JOIN reality_internal.isolate_github_trial_owner_reviews_v1 r ON r.startup_capture_id=i.capture_id
 WHERE r.trial_id=p_trial AND i.trial_id=p_trial AND i.owner_id=p_owner AND i.revoked_at IS NULL
   AND i.expires_at>clock_timestamp() AND r.expires_at>clock_timestamp()
 FOR SHARE OF i;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_lane='universe' THEN
  SELECT u.* INTO inquiry FROM reality_internal.isolate_github_trial_owner_reviews_v1 r
  JOIN reality_internal.isolate_github_evidence_capture_intents_v1 i ON i.capture_id=r.startup_capture_id
  JOIN reality_internal.external_universe_inquiry_v1 u ON u.event_id=i.event_id
  WHERE r.trial_id=p_trial AND u.claim_until>clock_timestamp() AND u.receipt IS NULL FOR UPDATE OF u;
  IF NOT FOUND OR inquiry.provider_handoff ? p_request_sha256 OR EXISTS (
   SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_calls_v1 c WHERE c.trial_id=p_trial AND c.lane='universe'
   AND (inquiry.provider_handoff->c.request_sha256->>'attempt_id' IS DISTINCT FROM c.attempt_id::text
     OR inquiry.provider_handoff->c.request_sha256->>'claim_id' IS DISTINCT FROM inquiry.claim_id::text
     OR inquiry.provider_handoff->c.request_sha256->>'state' IS DISTINCT FROM 'COMPLETED'))
  THEN RETURN NULL; END IF;
 END IF;
 IF p_request_sha256 IS NULL OR p_request_sha256 !~ '^sha256:[a-f0-9]{64}$'
  OR p_max_output_tokens IS NULL OR p_max_output_tokens NOT BETWEEN 16 AND 4500 THEN RETURN NULL; END IF;
 IF p_attempt IS NULL AND p_input_tokens IS NULL THEN
  -- Free input-token count preflight only; this response cannot authorize generation.
  IF current_row.reserved_microusd+(55+248*p_max_output_tokens+9)/10>1000000
   OR current_row.reserved_output_tokens+p_max_output_tokens>24000 THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('status','TOKEN_COUNT_ONLY','trial_id',p_trial,'request_sha256',p_request_sha256);
 END IF;
 IF p_attempt IS NULL OR p_input_tokens IS NULL OR p_input_tokens NOT BETWEEN 1 AND 250000 THEN RETURN NULL; END IF;
 -- USD per M tokens, including long-context rates and residency uplift:
 -- ceil(5.50 * input + 24.80 * maximum output), in integer microdollars.
 -- Inputs are uncached for reservation purposes and output includes reasoning.
 amount:=(55*p_input_tokens+248*p_max_output_tokens+9)/10;
 IF current_row.reserved_microusd+amount>1000000 OR current_row.expires_at<=clock_timestamp()
  OR current_row.reserved_input_tokens+p_input_tokens>80000
  OR current_row.reserved_output_tokens+p_max_output_tokens>24000
  OR EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_openai_trial_calls_v1
   WHERE trial_id=p_trial AND attempt_id=p_attempt) THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.isolate_ppf_openai_trial_calls_v1
  (trial_id,attempt_id,lane,request_sha256,input_tokens,max_output_tokens,reserved_microusd)
 VALUES(p_trial,p_attempt,p_lane,p_request_sha256,p_input_tokens,p_max_output_tokens,amount);
 UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET reserved_microusd=reserved_microusd+amount,
  reserved_calls=reserved_calls+1,reserved_input_tokens=reserved_input_tokens+p_input_tokens,
  reserved_output_tokens=reserved_output_tokens+p_max_output_tokens
  WHERE trial_id=p_trial RETURNING reserved_microusd INTO total;
 IF p_lane='universe' THEN
  UPDATE reality_internal.external_universe_inquiry_v1 SET provider_handoff=provider_handoff||
   jsonb_build_object(p_request_sha256,jsonb_build_object('state','RESERVED','attempt_id',p_attempt,
    'claim_id',inquiry.claim_id,'reserved_at',clock_timestamp()))
  WHERE event_id=inquiry.event_id AND claim_id=inquiry.claim_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Exact provider checkpoint lost its inquiry claim'; END IF;
 END IF;
 RETURN jsonb_build_object('status','TRIAL_CALL_RESERVED','trial_id',p_trial,'attempt_id',p_attempt,
  'request_sha256',p_request_sha256,'reserved_microusd',amount,'total_reserved_microusd',total);
END $function$;
COMMIT;