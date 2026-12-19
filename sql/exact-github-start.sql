-- Exact GitHub trial authority. No employee delegation, schedule, or provider dispatch.
CREATE OR REPLACE FUNCTION reality_internal.isolate_github_started_event_expiry_v1(p_owner uuid,p_event uuid,p_receipt text,p_grant timestamptz)
RETURNS timestamptz
LANGUAGE sql
SET search_path TO ''
AS $fn$
 SELECT least(r.expires_at,t.expires_at,i.expires_at)
 FROM reality_internal.isolate_github_evidence_capture_intents_v1 i
 JOIN reality_internal.isolate_github_trial_owner_reviews_v1 r
   ON r.trial_id=i.trial_id AND r.owner_id=i.owner_id AND r.startup_capture_id=i.capture_id
 JOIN reality_internal.isolate_ppf_openai_trial_v1 t
   ON t.trial_id=r.trial_id AND t.owner_id=r.owner_id AND t.deployment_id=r.deployment_id
  AND t.approved_at=r.approved_at
 JOIN reality_internal.external_observation_source_scope_v1 s
   ON s.event_id=i.event_id AND s.owner_id=i.owner_id AND s.source_system='github-work'
  AND s.source_ref='provider:github-work:maloney2323/Reality' AND s.evidence_receipt_sha256=p_receipt
  AND s.scope_id=i.scope_id AND s.scope_revision=i.scope_revision AND s.grant_activated_at=p_grant
 WHERE i.owner_id=p_owner AND i.event_id=p_event AND i.repository_id='1388852445'
   AND i.scope_id=r.trial_id AND i.scope_revision=r.approval_receipt_sha256
   AND i.delegation_activated_at=r.approved_at AND r.approved_at=p_grant
   AND r.approved_at<=clock_timestamp() AND r.startup_requested_at IS NOT NULL
   AND i.allowed_from<=clock_timestamp()
   AND r.revoked_at IS NULL AND t.revoked_at IS NULL AND i.revoked_at IS NULL AND s.revoked_at IS NULL
   AND least(r.expires_at,t.expires_at,i.expires_at,s.expires_at)>clock_timestamp()
 FOR SHARE OF r,t,i NOWAIT
$fn$;
REVOKE ALL ON FUNCTION reality_internal.isolate_github_started_event_expiry_v1(uuid,uuid,text,timestamptz) FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.reality_isolate_github_trial_first_publish_v1(p_owner uuid, p_deployment text, p_trial uuid, p_session_sha256 text, p_fingerprint text, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE authorized jsonb; ready_count integer; chosen uuid;
 review reality_internal.isolate_github_trial_owner_reviews_v1%ROWTYPE;
BEGIN
 IF p_trial IS NULL OR coalesce(p_mode,'') NOT IN ('read','start','confirm')
  OR coalesce(p_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 -- Reuse the original exact session-bound scope validation and its row lock.
 authorized:=public.reality_isolate_github_trial_owner_consent_v1(
  p_owner,p_deployment,p_session_sha256,'read',NULL);
 IF authorized->>'state' IS DISTINCT FROM 'APPROVED'
  OR authorized->>'scope_fingerprint' IS DISTINCT FROM p_fingerprint THEN RETURN NULL; END IF;
 SELECT * INTO review FROM reality_internal.isolate_github_trial_owner_reviews_v1
  WHERE trial_id=p_trial AND owner_id=p_owner AND deployment_id=p_deployment
   AND approved_session_sha256=p_session_sha256 AND revoked_at IS NULL;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF review.startup_queued_at IS NOT NULL THEN
  RETURN jsonb_build_object('status','QUEUED','queued_at',review.startup_queued_at);
 END IF;
 SELECT count(*),(array_agg(i.capture_id))[1] INTO ready_count,chosen
  FROM reality_internal.isolate_github_evidence_capture_intents_v1 i
  JOIN reality_internal.isolate_ppf_openai_trial_v1 t ON t.trial_id=i.trial_id AND t.owner_id=i.owner_id
  WHERE t.trial_id=p_trial AND i.owner_id=p_owner
   AND t.deployment_id=p_deployment AND t.approved_at=review.approved_at
   AND t.revoked_at IS NULL AND t.expires_at>clock_timestamp()
   AND i.repository_id='1388852445' AND i.revoked_at IS NULL
   AND i.scope_id=review.trial_id AND i.scope_revision=review.approval_receipt_sha256
   AND i.delegation_activated_at=review.approved_at
   AND i.allowed_from<=clock_timestamp() AND i.expires_at>clock_timestamp()
   AND (review.startup_capture_id IS NULL OR review.startup_capture_id=i.capture_id);
 IF ready_count<>1 THEN RETURN NULL; END IF;
 IF p_mode='read' THEN RETURN jsonb_build_object('status','READY'); END IF;
 IF p_mode='confirm' THEN
  IF review.startup_capture_id IS DISTINCT FROM chosen THEN RETURN NULL; END IF;
  UPDATE reality_internal.isolate_github_trial_owner_reviews_v1 SET startup_queued_at=clock_timestamp()
   WHERE trial_id=p_trial RETURNING * INTO review;
  RETURN jsonb_build_object('status','QUEUED','queued_at',review.startup_queued_at);
 END IF;
 IF review.startup_capture_id IS NULL THEN
  UPDATE reality_internal.isolate_github_trial_owner_reviews_v1 SET
   startup_capture_id=chosen,startup_requested_at=clock_timestamp() WHERE trial_id=p_trial;
 END IF;
 -- The opaque capture identity stays server-side. Retries use the same idempotency key.
 RETURN jsonb_build_object('status','READY_FOR_SEND','capture_id',chosen);
END $function$;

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
 OR coalesce(p_phase,'') NOT IN ('ready','reserve','access','commit','publish','ack','claim','read','record','reconsider_claim','reconsider_current','reconsider_ready')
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
 IF p_phase IN ('claim','read','record','reconsider_claim','reconsider_current','reconsider_ready') THEN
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

CREATE OR REPLACE FUNCTION reality_internal.external_universe_inquiry_v1(p_phase text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%rowtype;
 w record;
 review reality_internal.external_universe_inquiry_v1%rowtype;
 common jsonb; draft_review jsonb; draft_delegation_expires timestamptz; snapshot jsonb; prior jsonb; fingerprint text; decision_text text; decision jsonb;
 offer jsonb; proposed_forecast jsonb; saved_forecast jsonb; decision_before timestamptz;
 forecast_from timestamptz; forecast_by timestamptz;
 claimed uuid; id uuid; at_time timestamptz; receipt text;
 remaining integer; reserve_count integer; potentially_useful uuid; github_trial boolean;
 follow_up jsonb; listed_option jsonb; follow_up_sha text; requested_option boolean;
 corrected_prior jsonb;
 fresh boolean; exact_scope jsonb; exact_observation jsonb; experiences jsonb;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit','reconsider_claim','reconsider_current','reconsider_ready') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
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
 -- An employee anchor must also match exactly. Preserve its original
 -- observation instead of changing what a signed forecast could cite.
 IF anchor.source_provider='reality-employee-work' AND anchor.observation IS DISTINCT FROM
  reality_internal.read_ppf_exact_employee_evidence_v1(
    anchor.event_id,anchor.owner_id,anchor.source_ref,anchor.provider_revision_sha256,anchor.known_at)
 THEN RETURN NULL; END IF;

 github_trial:=anchor.source_provider='github-work' AND anchor.source_ref='provider:github-work:maloney2323/Reality';
 IF github_trial THEN
  draft_delegation_expires:=reality_internal.isolate_github_started_event_expiry_v1(
    anchor.owner_id,anchor.event_id,anchor.evidence_receipt_sha256,w.grant_activated_at);
  IF draft_delegation_expires IS NULL THEN RETURN NULL; END IF;
  -- One exact capture; the separate shared reservation RPC still caps every model call.
  remaining:=1;
 ELSE
  SELECT g.max_daily_inquiries-(CASE WHEN g.daily_date=current_date THEN g.daily_reserved ELSE 0 END)
  ,g.expires_at INTO remaining,draft_delegation_expires FROM reality_internal.owner_routine_delegations_v1 g
  WHERE g.owner_id=anchor.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
   AND g.activated_at=w.grant_activated_at AND g.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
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
   -- Offer one separately authorized historical companion. Do not create a
   -- source binding, access a remote provider, or spend beyond the old reserve.
   IF potentially_useful IS NULL AND anchor.source_provider<>'google-calendar' THEN
    SELECT e.event_id INTO potentially_useful
    FROM reality_internal.external_business_observation_outbox_v1 e
    WHERE e.owner_id=anchor.owner_id AND e.known_at<anchor.known_at
     AND (e.source_provider<>'reality-employee-work' OR
         reality_internal.read_ppf_exact_employee_evidence_v1(e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at) IS NOT NULL)
     AND reality_internal.read_local_collective_observation_v1(anchor.owner_id,id,anchor.evidence_receipt_sha256,
              e.event_id,e.evidence_receipt_sha256)=e.event_id
    ORDER BY e.known_at DESC,e.event_id OFFSET 1 LIMIT 1;
   END IF;
  END IF;
  reserve_count:=CASE WHEN potentially_useful IS NULL AND NOT fresh THEN 1 ELSE 2 END;
  IF github_trial THEN
   IF reserve_count<>1 THEN RETURN NULL; END IF;
  ELSE
   UPDATE reality_internal.owner_routine_delegations_v1
   SET daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+reserve_count ELSE reserve_count END,
    daily_date=current_date,last_reserved_at=at_time,updated_at=at_time
   WHERE owner_id=anchor.owner_id AND expires_at>at_time
    AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+reserve_count<=max_daily_inquiries;
   IF NOT FOUND THEN RETURN NULL; END IF;
  END IF;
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
 -- Prior local records may accompany the anchor when already independently
 -- admitted into its exact non-Calendar scope. This performs no provider I/O.
 SELECT jsonb_agg(jsonb_build_object('owner_id',o.owner_id,'source_ref',o.source_ref,
  'source_read_authorized',true,'observation_receipt_sha256',o.evidence_receipt_sha256,
  'evidence_basis_sha256',o.provider_revision_sha256,'observation',o.exact_observation,
  'known_at',to_char(o.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'effective_at',to_char(o.effective_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))
  ORDER BY o.known_at DESC,o.event_id) INTO snapshot
 FROM (SELECT e.*,v.exact_observation FROM reality_internal.external_business_observation_outbox_v1 e
  CROSS JOIN LATERAL (SELECT CASE WHEN e.event_id<>id AND e.source_provider='reality-employee-work'
   THEN reality_internal.read_ppf_exact_employee_evidence_v1(e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at)
   ELSE e.observation END AS exact_observation) v
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) e_wake ON true
  WHERE e.owner_id=anchor.owner_id AND v.exact_observation IS NOT NULL AND
    ((e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider)
     OR reality_internal.read_local_collective_observation_v1(anchor.owner_id,id,anchor.evidence_receipt_sha256,
           e.event_id,e.evidence_receipt_sha256)=e.event_id)
   AND (e.event_id=id OR e.known_at<anchor.known_at)
   AND e_wake.scope_id=w.scope_id AND e_wake.scope_revision=w.scope_revision
     AND e_wake.grant_activated_at=w.grant_activated_at
   AND e.event_id IS DISTINCT FROM review.offered_event_id
   AND (e.event_id=id OR e.evidence_receipt_sha256<>anchor.evidence_receipt_sha256)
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
   'observation',CASE WHEN e.source_provider='reality-employee-work'
      THEN reality_internal.read_ppf_exact_employee_evidence_v1(e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at)
      ELSE e.observation END,'known_at',to_char(e.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'effective_at',to_char(e.effective_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))
  INTO follow_up
  FROM reality_internal.external_business_observation_outbox_v1 e
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) e_wake ON true
  WHERE e.event_id=review.offered_event_id AND e.owner_id=anchor.owner_id AND e.known_at<anchor.known_at
    AND ((e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider)
      OR reality_internal.read_local_collective_observation_v1(anchor.owner_id,id,anchor.evidence_receipt_sha256,
        e.event_id,e.evidence_receipt_sha256)=e.event_id)
    AND e_wake.scope_id=w.scope_id AND e_wake.scope_revision=w.scope_revision
     AND e_wake.grant_activated_at=w.grant_activated_at;
  IF follow_up IS NULL OR follow_up->>'observation' IS NULL THEN RETURN NULL; END IF;
  follow_up_sha:='sha256:'||encode(sha256(convert_to(jsonb_build_array(review.claim_id,
   anchor.evidence_receipt_sha256,follow_up)::text,'UTF8')),'hex');
  listed_option:=jsonb_build_object('id','read_1','owner_id',anchor.owner_id,'source_ref',follow_up->>'source_ref',
   'read_only',true,'exact_read_authorized',true,'basis_sha256',follow_up_sha,'max_cost_units',1,
   'description',CASE WHEN follow_up->>'source_ref'=anchor.source_ref
     THEN 'Earlier stored version of the same source, known at '
     ELSE 'An earlier separately admitted observation in this scope, known at ' END||(follow_up->>'known_at'));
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
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verdict_reconsideration_v1 pending
     WHERE pending.decision_event_id=h.event_id)
   -- Do not reuse advice when the verified experience it used is no longer current.
   -- An unstamped legacy advisory has no independently checkable learning basis.
   AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(reality_internal.read_ppf_verified_experiences_v1(
     e.owner_id,e.known_at,old_wake.scope_id,old_wake.scope_revision,NULL,NULL,e.source_provider)::text,'UTF8')),'hex')
   AND CASE WHEN jsonb_typeof(h.receipt->'decision'->'findings')='array'
       THEN jsonb_array_length(h.receipt->'decision'->'findings') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- A newer correction advisory is not the original inquiry and not a new observation.
 -- Reuse it under the same live evidence scope only, after it actually existed.
 SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,
  'read_only',true,'execution_authorized',false,'independently_verified',false,
  'anchor_receipt_sha256',e.evidence_receipt_sha256,
  'decision_receipt_sha256',pnd.receipt->>'decision_receipt_sha256',
  'known_at',pnd.receipt->>'recorded_at','findings',pnd.receipt#>'{decision,findings}',
  'correction_verifier_receipt_sha256',c.receipt_sha256)
 INTO corrected_prior
 FROM reality_internal.external_universe_verdict_reconsideration_v1 pnd
 JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=pnd.decision_event_id
 JOIN reality_internal.external_outcome_verdict_correction_v1 c ON c.correction_id=pnd.correction_id
 JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=c.source_grant_id
 JOIN reality_internal.external_universe_verified_readback_v1 root ON root.target_event_id=c.target_event_id
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  e.event_id,e.owner_id,e.evidence_receipt_sha256) previous_scope ON true
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
  c.target_event_id,c.owner_id,c.proof->>'target_receipt_sha256') target_scope ON true
 WHERE e.owner_id=anchor.owner_id AND c.owner_id=anchor.owner_id
   AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
   AND pnd.source_scope_id=w.scope_id AND previous_scope.scope_id=w.scope_id AND target_scope.scope_id=w.scope_id
   AND pnd.source_scope_revision=w.scope_revision AND previous_scope.scope_revision=w.scope_revision
   AND target_scope.scope_revision=w.scope_revision
   AND pnd.grant_activated_at=w.grant_activated_at AND previous_scope.grant_activated_at=w.grant_activated_at
   AND target_scope.grant_activated_at=w.grant_activated_at
   AND e.known_at<anchor.known_at AND (pnd.receipt->>'recorded_at')::timestamptz<anchor.known_at
   AND pnd.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND a.revoked_at IS NULL AND least(a.expires_at,previous_scope.expires_at,target_scope.expires_at)>clock_timestamp()
   AND root.verifier_readback->>'standing'='CURRENT_VERIFIED'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c2
     WHERE c2.target_event_id=c.target_event_id AND c2.prior_verifier_receipt_sha256=c.receipt_sha256)
   AND CASE WHEN jsonb_typeof(pnd.receipt#>'{decision,findings}')='array'
        THEN jsonb_array_length(pnd.receipt#>'{decision,findings}') BETWEEN 1 AND 2 ELSE false END
 ORDER BY (pnd.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1 FOR SHARE OF a,root;
 IF corrected_prior IS NOT NULL AND (prior IS NULL OR
   (corrected_prior->>'known_at')::timestamptz>(prior->>'known_at')::timestamptz)
 THEN prior:=corrected_prior; END IF;

 -- Only independently written readbacks for earlier, source-scoped events
 -- enter a later inquiry. A withdrawn result changes the recorded basis.
 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  anchor.owner_id,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider);
 offer:=reality_internal.read_ppf_inquiry_forecast_offer_v1(anchor.owner_id,id,anchor.evidence_receipt_sha256);
 fingerprint:='sha256:'||encode(sha256(convert_to(
  (jsonb_build_array(snapshot,prior,listed_option,experiences)||
    CASE WHEN offer IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(offer) END)::text,'UTF8')),'hex');


 IF p_phase IN ('reconsider_claim','reconsider_current','reconsider_ready') THEN
  IF anchor.source_provider<>'github-work' OR review.snapshot_sha256 IS DISTINCT FROM fingerprint THEN RETURN NULL; END IF;
  draft_review:=reality_internal.ppf_draft_reconsideration_step_v1(
   substring(p_phase from 12),p,id,anchor.owner_id,anchor.source_ref,anchor.evidence_receipt_sha256,
   w.scope_id,w.scope_revision,w.grant_activated_at,review.claim_id,fingerprint,review.claim_until,least(w.expires_at,draft_delegation_expires));
  IF draft_review IS NULL THEN RETURN NULL; END IF;
  RETURN common||draft_review;
 END IF;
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
   ||CASE WHEN offer IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('forecast_offer',offer) END
   ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_id','read_1',
     'selected_option_sha256',follow_up_sha,'selected_observation',follow_up) ELSE '{}'::jsonb END;
 END IF;

 -- Historical evidence stays readable as-of, but don't publish new advice
 -- relying on a verdict superseded while this claim was in flight.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(experiences) r(item)
  JOIN reality_internal.external_outcome_verdict_correction_v1 c
   ON c.prior_verifier_receipt_sha256=r.item#>>'{verification,receipt_sha256}'
  WHERE c.owner_id=anchor.owner_id) THEN RETURN NULL; END IF;
 decision_text:=p->>'decision_text';
 IF (requested_option AND (review.selected_read_sha256 IS DISTINCT FROM follow_up_sha OR follow_up IS NULL))
  OR (NOT requested_option AND review.selected_read_sha256 IS NOT NULL)
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM prior->>'decision_receipt_sha256'
  OR review.snapshot_sha256 IS DISTINCT FROM fingerprint OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(octet_length(decision_text),0) NOT BETWEEN 2 AND 10000 THEN RETURN NULL; END IF;
 draft_review:=reality_internal.ppf_draft_reconsideration_step_v1(
  'record',p,id,anchor.owner_id,anchor.source_ref,anchor.evidence_receipt_sha256,
  w.scope_id,w.scope_revision,w.grant_activated_at,review.claim_id,fingerprint,review.claim_until,least(w.expires_at,draft_delegation_expires));
 IF draft_review IS NULL THEN RETURN NULL; END IF;
 decision:=decision_text::jsonb;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('suggest','defer')
  OR 'sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to((jsonb_build_array('external-universe-inquiry-v1',anchor.evidence_receipt_sha256,
  fingerprint,p->>'basis_sha256',p->>'decision_sha256',at_time)||
    CASE WHEN p?'forecast_proposal' THEN jsonb_build_array(p->'forecast_proposal') ELSE '[]'::jsonb END)::text,'UTF8')),'hex');
 common:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',review.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'decision_receipt_sha256',receipt,'decision',decision,
  'advisory_signal',CASE WHEN jsonb_typeof(p->'advisory_signal')='object'
    AND p#>>'{advisory_signal,output_sha256}'='sha256:'||encode(sha256(convert_to(to_json(decision_text)::text,'UTF8')),'hex')
    AND p#>>'{advisory_signal,intake_packet}' ~ '^rsp:[0-9a-f]{32}$'
    AND p#>>'{advisory_signal,output_packet}' ~ '^rsp:[0-9a-f]{32}$'
    AND p#>>'{advisory_signal,intake_transformation}' ~ '^tr:[0-9a-f]{32}$'
    AND p#>>'{advisory_signal,output_transformation}' ~ '^tr:[0-9a-f]{32}$'
    THEN jsonb_build_object('intake_packet',p#>>'{advisory_signal,intake_packet}',
     'output_packet',p#>>'{advisory_signal,output_packet}',
     'intake_transformation',p#>>'{advisory_signal,intake_transformation}',
     'output_transformation',p#>>'{advisory_signal,output_transformation}',
     'output_sha256',p#>>'{advisory_signal,output_sha256}',
     'exact_decision_sha256',p->>'decision_sha256') END,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex'),
  'recorded_at',to_char(at_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'prior_advisory_receipt_sha256',prior->>'decision_receipt_sha256')
  ||CASE WHEN requested_option THEN jsonb_build_object('selected_option_sha256',follow_up_sha,
    'selected_evidence_receipt_sha256',follow_up->>'observation_receipt_sha256') ELSE '{}'::jsonb END;
 -- The proposal is separate from the advisory and cannot change its authority.
 IF p?'forecast_proposal' THEN
  proposed_forecast:=p->'forecast_proposal';
  IF offer IS NULL OR jsonb_typeof(proposed_forecast) IS DISTINCT FROM 'object'
   OR octet_length(proposed_forecast::text)>4096
   OR (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by','decision_before',
      'decision_value','rationale','causal_assumptions','reconsider_when'])<>'{}'::jsonb
   OR proposed_forecast->>'offer_ref' IS DISTINCT FROM offer->>'offer_ref'
   OR jsonb_typeof(proposed_forecast->'success_probability') IS DISTINCT FROM 'number'
   OR jsonb_typeof(proposed_forecast->'decision_value') IS DISTINCT FROM 'string'
   OR length(btrim(proposed_forecast->>'decision_value')) NOT BETWEEN 1 AND 280
   OR NOT (coalesce(decision->'evidence_ids','[]'::jsonb)?'evidence_1')
   OR EXISTS(SELECT 1 FROM unnest(ARRAY['expected_from','expected_by','decision_before']) AS k
      WHERE coalesce(proposed_forecast->>k,'') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$')
  THEN RETURN NULL; END IF;
  BEGIN
   decision_before:=(proposed_forecast->>'decision_before')::timestamptz;
   forecast_from:=(proposed_forecast->>'expected_from')::timestamptz;
   forecast_by:=(proposed_forecast->>'expected_by')::timestamptz;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
  IF decision_before<=clock_timestamp() OR decision_before>forecast_from OR forecast_by>(offer->>'available_until')::timestamptz
  THEN RETURN NULL; END IF;
  saved_forecast:=reality_internal.record_ppf_exact_forecast_v1(review.claim_id,NULL,anchor.owner_id,id,
   anchor.evidence_receipt_sha256,forecast_from,forecast_by,(proposed_forecast->>'success_probability')::numeric,
   (proposed_forecast-ARRAY['offer_ref','success_probability','expected_from','expected_by'])||
   jsonb_build_object('advisory_receipt_sha256',receipt,'snapshot_sha256',fingerprint));
  IF saved_forecast IS NULL THEN RETURN NULL; END IF;
  common:=common||jsonb_build_object('forecast_id',saved_forecast->'forecast_id');
 END IF;

 IF draft_review->>'status'='PPF_REVISED_RECORD_PERMITTED' THEN
  draft_review:=reality_internal.ppf_draft_reconsideration_step_v1(
   'finalize',p,id,anchor.owner_id,anchor.source_ref,anchor.evidence_receipt_sha256,
   w.scope_id,w.scope_revision,w.grant_activated_at,review.claim_id,fingerprint,review.claim_until,least(w.expires_at,draft_delegation_expires));
  IF draft_review IS NULL THEN RAISE EXCEPTION 'PPF_RECONSIDERATION_AUTHORITY_CHANGED_DURING_RECORD'; END IF;
  common:=common||jsonb_build_object('reconsideration_receipt_sha256',draft_review->>'reconsideration_receipt_sha256');
 END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=common,
  basis_verifier_receipts=reality_internal.ppf_inquiry_basis_verifier_receipts_v1(experiences,prior)
 WHERE event_id=id;
 RETURN common;
END $function$;

CREATE OR REPLACE FUNCTION public.reality_read_owner_external_universe_advisories_v1(p_owner_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
 SELECT jsonb_build_object('owner_id',p_owner_id,
  'coverage','CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',
  'items',coalesce(jsonb_agg(projected ORDER BY known_at DESC,event_id),'[]'::jsonb))
 FROM (
  SELECT a.known_at,a.event_id,jsonb_build_object(
   'source_ref',a.source_ref,'known_at',a.known_at,
   'evidence_receipt_sha256',a.evidence_receipt_sha256,
   'decision_receipt_sha256',d.receipt->>'decision_receipt_sha256',
   'decision',d.receipt->'decision','advisory_signal',d.receipt->'advisory_signal') AS projected
  FROM reality_internal.external_business_observation_outbox_v1 a
  JOIN reality_internal.external_universe_inquiry_v1 d ON d.event_id=a.event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
     a.event_id,p_owner_id,a.evidence_receipt_sha256) s ON true
  LEFT JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=p_owner_id
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
   AND g.activated_at=s.grant_activated_at AND g.expires_at>pg_catalog.clock_timestamp()
  WHERE a.owner_id=p_owner_id AND d.source_scope_id=s.scope_id
   AND CASE WHEN a.source_provider='github-work' AND a.source_ref='provider:github-work:maloney2323/Reality'
    THEN reality_internal.isolate_github_started_event_expiry_v1(
     a.owner_id,a.event_id,a.evidence_receipt_sha256,s.grant_activated_at) IS NOT NULL
    ELSE g.owner_id IS NOT NULL END
   AND d.source_scope_revision=s.scope_revision AND d.grant_activated_at=s.grant_activated_at
   AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND (d.receipt#>>'{decision,mode}'='suggest' OR
     (d.receipt#>>'{decision,mode}'='defer' AND jsonb_typeof(d.receipt#>'{decision,findings}')='array'
      AND d.receipt#>'{decision,findings}'<>'[]'::jsonb))
   AND d.receipt#>'{decision,evidence_ids}' ? 'evidence_1'
   AND d.receipt#>>'{advisory_signal,exact_decision_sha256}'=d.receipt->>'decision_sha256'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 newer
     JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
       newer.event_id,p_owner_id,newer.evidence_receipt_sha256) ns ON true
     WHERE newer.owner_id=p_owner_id AND newer.source_ref=a.source_ref
      AND newer.source_provider=a.source_provider AND newer.known_at>a.known_at
      AND ns.scope_id=s.scope_id AND ns.scope_revision=s.scope_revision
      AND ns.grant_activated_at=s.grant_activated_at)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
     WHERE c.owner_id=p_owner_id AND c.prior_verifier_receipt_sha256=ANY(d.basis_verifier_receipts))
  UNION ALL
  -- Current corrected advisory, not a new fact, a restated historical
  -- decision, or a permission. The original and verifier grants must all
  -- remain current; an old or unsealed receipt cannot enter Chat.
  SELECT (pnd.receipt->>'recorded_at')::timestamptz,pnd.wake_id,jsonb_build_object(
   'source_ref',a.source_ref,'known_at',pnd.receipt->>'recorded_at',
   'evidence_receipt_sha256',c.receipt_sha256,
   'decision_receipt_sha256',pnd.receipt->>'decision_receipt_sha256',
   'decision',pnd.receipt->'decision','advisory_signal',pnd.receipt->'advisory_signal')
  FROM reality_internal.external_universe_verdict_reconsideration_v1 pnd
  JOIN reality_internal.external_business_observation_outbox_v1 a ON a.event_id=pnd.decision_event_id
  JOIN reality_internal.external_universe_inquiry_v1 d ON d.event_id=a.event_id
  JOIN reality_internal.external_outcome_verdict_correction_v1 c ON c.correction_id=pnd.correction_id
  JOIN reality_internal.external_outcome_source_allowance_v1 v
    ON v.source_grant_id=c.source_grant_id AND v.owner_id=p_owner_id AND v.revoked_at IS NULL
  JOIN reality_internal.external_universe_verified_readback_v1 root ON root.target_event_id=c.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
     a.event_id,p_owner_id,a.evidence_receipt_sha256) s ON true
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
     c.target_event_id,p_owner_id,c.proof->>'target_receipt_sha256') target ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=p_owner_id
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
   AND g.activated_at=pnd.grant_activated_at
  WHERE a.owner_id=p_owner_id AND c.owner_id=p_owner_id
   AND pnd.source_scope_id=s.scope_id AND pnd.source_scope_id=target.scope_id
   AND pnd.source_scope_revision=s.scope_revision AND pnd.source_scope_revision=target.scope_revision
   AND pnd.grant_activated_at=s.grant_activated_at AND pnd.grant_activated_at=target.grant_activated_at
   AND least(v.expires_at,g.expires_at,s.expires_at,target.expires_at)>pg_catalog.clock_timestamp()
   AND root.verifier_readback->>'standing'='CURRENT_VERIFIED'
   AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND pnd.decision_receipt_sha256=d.receipt->>'decision_receipt_sha256'
   AND pnd.receipt->>'prior_advisory_receipt_sha256'=pnd.decision_receipt_sha256
   AND pnd.receipt->>'kind'='VERIFIED_VERDICT_CORRECTION'
   AND pnd.receipt->>'event_id'=pnd.wake_id::text AND pnd.receipt->>'owner_id'=p_owner_id::text
   AND pnd.receipt->>'source_ref'=a.source_ref AND pnd.receipt->>'evidence_receipt_sha256'=c.receipt_sha256
   AND pnd.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND coalesce(pnd.receipt->>'recorded_at','')~'^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
   AND (pnd.receipt#>>'{decision,mode}'='suggest' OR
     (pnd.receipt#>>'{decision,mode}'='defer' AND jsonb_typeof(pnd.receipt#>'{decision,findings}')='array'
      AND pnd.receipt#>'{decision,findings}'<>'[]'::jsonb))
   AND pnd.receipt#>'{decision,evidence_ids}' ? 'evidence_1'
   AND pnd.receipt#>>'{advisory_signal,exact_decision_sha256}'=pnd.receipt->>'decision_sha256'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 newer
     WHERE newer.target_event_id=c.target_event_id AND newer.prior_verifier_receipt_sha256=c.receipt_sha256)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 newer
     JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
       newer.event_id,p_owner_id,newer.evidence_receipt_sha256) ns ON true
     WHERE newer.owner_id=p_owner_id AND newer.source_ref=a.source_ref
      AND newer.source_provider=a.source_provider AND newer.known_at>a.known_at
      AND ns.scope_id=s.scope_id AND ns.scope_revision=s.scope_revision
      AND ns.grant_activated_at=s.grant_activated_at)
  ORDER BY known_at DESC,event_id LIMIT 5
 ) bounded;
$function$;

CREATE OR REPLACE FUNCTION public.reality_isolate_reserve_ppf_openai_trial_v1(p_capability text, p_trial uuid, p_owner uuid, p_deployment text, p_lane text, p_attempt uuid, p_request_sha256 text, p_input_tokens integer, p_max_output_tokens integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE current_row reality_internal.isolate_ppf_openai_trial_v1%ROWTYPE;
 amount integer; total integer;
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
 RETURN jsonb_build_object('status','TRIAL_CALL_RESERVED','trial_id',p_trial,'attempt_id',p_attempt,
  'request_sha256',p_request_sha256,'reserved_microusd',amount,'total_reserved_microusd',total);
END $function$;
