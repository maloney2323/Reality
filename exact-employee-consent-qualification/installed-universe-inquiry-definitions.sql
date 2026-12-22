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
  ||CASE WHEN jsonb_typeof(h.receipt#>'{decision,inquiry_questions}')='array' THEN
    CASE WHEN jsonb_array_length(h.receipt#>'{decision,inquiry_questions}') BETWEEN 1 AND 4
    THEN jsonb_build_object('inquiry_questions',h.receipt#>'{decision,inquiry_questions}') ELSE '{}'::jsonb END ELSE '{}'::jsonb END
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
   AND CASE WHEN jsonb_typeof(h.receipt#>'{decision,findings}')='array'
    THEN jsonb_array_length(h.receipt#>'{decision,findings}') BETWEEN 1 AND 2
     OR (jsonb_array_length(h.receipt#>'{decision,findings}')=0
      AND CASE WHEN jsonb_typeof(h.receipt#>'{decision,inquiry_questions}')='array'
        THEN jsonb_array_length(h.receipt#>'{decision,inquiry_questions}') BETWEEN 1 AND 4 ELSE false END)
    ELSE false END
 ORDER BY (h.receipt->>'recorded_at')::timestamptz DESC,e.event_id LIMIT 1;

 -- A newer correction advisory is not the original inquiry and not a new observation.
 -- Reuse it under the same live evidence scope only, after it actually existed.
 SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,
  'read_only',true,'execution_authorized',false,'independently_verified',false,
  'anchor_receipt_sha256',e.evidence_receipt_sha256,
  'decision_receipt_sha256',pnd.receipt->>'decision_receipt_sha256',
  'known_at',pnd.receipt->>'recorded_at','findings',pnd.receipt#>'{decision,findings}',
  'correction_verifier_receipt_sha256',c.receipt_sha256)
  ||CASE WHEN jsonb_typeof(pnd.receipt#>'{decision,inquiry_questions}')='array' THEN
    CASE WHEN jsonb_array_length(pnd.receipt#>'{decision,inquiry_questions}') BETWEEN 1 AND 4
    THEN jsonb_build_object('inquiry_questions',pnd.receipt#>'{decision,inquiry_questions}') ELSE '{}'::jsonb END ELSE '{}'::jsonb END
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
CREATE OR REPLACE FUNCTION public.reality_isolate_exact_release_observation_v1(p_capability text, p_scope_revision text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE sought_event uuid; correction boolean; bound record; recheck boolean; ready jsonb;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('claim','read','record','recheck_ready','recheck_claim','recheck_read','recheck_record','recheck_check_ready','standing_recover','reconsider_claim','reconsider_current','reconsider_ready')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR coalesce(p_payload->>'kind','') NOT IN ('EXTERNAL_BUSINESS_OBSERVATION','VERIFIED_VERDICT_CORRECTION','VERIFIER_RECHECK_CANDIDATE')
  OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 correction:=p_payload->>'kind'='VERIFIED_VERDICT_CORRECTION';
 recheck:=p_payload->>'kind'='VERIFIER_RECHECK_CANDIDATE';
 IF (p_phase='recheck_ready' AND p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION')
  OR ((p_phase IN ('recheck_claim','recheck_read','recheck_record','recheck_check_ready')) IS DISTINCT FROM recheck)
  OR (recheck AND (coalesce(p_payload->>'verdict_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','verdict_receipt_sha256',
     'lease_id','result'])<>'{}'::jsonb
   OR (p_phase='recheck_claim' AND (p_payload?'lease_id' OR p_payload?'result'))
   OR (p_phase IN ('recheck_read','recheck_record') AND coalesce(p_payload->>'lease_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')
   OR (p_phase='recheck_read' AND p_payload?'result')))
 THEN RETURN NULL; END IF;
 IF correction AND coalesce(p_payload->>'affected_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 sought_event:=(CASE WHEN correction THEN p_payload->>'affected_event_id' ELSE p_payload->>'event_id' END)::uuid;
 -- Do not take an owner lock before the source lock: the private reader
 -- takes them in source-to-owner order and rechecks the same live scope.
 SELECT s.scope_id,s.owner_id,s.grant_activated_at INTO bound FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=sought_event
  AND starts_with(s.source_ref,'provider:'||s.source_system||':')
  AND s.source_ref=p_payload->>'source_ref' AND s.owner_id::text=p_payload->>'owner_id'
  AND (correction OR s.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
  AND s.scope_revision=p_scope_revision AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
  AND (CASE WHEN s.source_system='reality-release' THEN s.release_delivery_capability_sha256
            ELSE s.business_delivery_capability_sha256 END)
       ='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_phase IN ('standing_recover') THEN
  IF p_payload->>'kind'<>'EXTERNAL_BUSINESS_OBSERVATION'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 e
    WHERE e.event_id=sought_event AND e.owner_id=bound.owner_id
     AND e.source_provider NOT IN ('reality-release','google-calendar')
     AND e.source_ref=p_payload->>'source_ref'
     AND e.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256')
   OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256',
      'claim_id','intent_id','evidence_fingerprint'])<>'{}'::jsonb
   OR (p_phase='standing_recover' AND
    (p_payload ?| ARRAY['claim_id','intent_id','evidence_fingerprint']))
  THEN RETURN NULL; END IF;
  RETURN reality_internal.exact_standing_business_parent_v1(p_phase,bound.owner_id,sought_event,
   p_payload->>'evidence_receipt_sha256',p_scope_revision,p_payload);
 END IF;
 IF p_phase='recheck_ready' THEN
  SELECT coalesce(jsonb_agg(x.verdict_receipt_sha256 ORDER BY x.verdict_receipt_sha256),'[]'::jsonb)
  INTO ready FROM (
    SELECT c.verdict_receipt_sha256 FROM reality_internal.external_verifier_recheck_candidate_v1 c
    JOIN reality_internal.external_verifier_recheck_judgment_v1 j
     ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
    JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=j.check_source_grant_id
    JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=c.owner_id AND g.enabled
      AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.activated_at=bound.grant_activated_at
    WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
     AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
     AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
     AND j.lease_id IS NULL AND j.revoked_at IS NULL AND j.previous_check_allowance_id IS NULL
     AND j.check_cost_units<=j.read_budget_units
     AND a.owner_id=bound.owner_id AND ((j.mechanism_check_kind IS NULL AND a.target_observation_id=c.previous_event_id
     AND a.revalidation_of_receipt_sha256=c.verdict_receipt_sha256)
      OR reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL) AND a.revoked_at IS NULL
     AND least(j.expires_at,j.useful_until,a.expires_at,g.expires_at)
       >clock_timestamp()+j.check_duration_ms*interval '1 millisecond'
    ORDER BY c.verdict_receipt_sha256 LIMIT 16
  ) x;
  RETURN jsonb_build_object('status','VERIFIER_RECHECK_DELIVERIES_READY','verdict_receipts',ready,'execution_authorized',false);
 END IF;
 IF p_phase='recheck_check_ready' THEN
  RETURN (SELECT jsonb_build_object('status','VERIFIER_ADAPTIVE_CHECK_READY','execution_authorized',false,'notice',
    jsonb_build_object('kind','VERIFIER_ADAPTIVE_EXACT_CHECK','owner_id',c.owner_id,
     'trigger_event_id',c.trigger_event_id,'target_observation_id',g.target_observation_id,
     'target_receipt_sha256',g.target_receipt_sha256,'verdict_receipt_sha256',c.verdict_receipt_sha256))
   FROM reality_internal.external_verifier_recheck_candidate_v1 c
   JOIN reality_internal.external_verifier_recheck_judgment_v1 j
    ON j.trigger_event_id=c.trigger_event_id AND j.verdict_receipt_sha256=c.verdict_receipt_sha256
   JOIN reality_internal.external_outcome_source_allowance_v1 g ON g.source_grant_id=j.check_source_grant_id
   WHERE c.trigger_event_id=sought_event AND c.owner_id=bound.owner_id AND c.source_scope_id=bound.scope_id
    AND c.source_scope_revision=p_scope_revision AND c.grant_activated_at=bound.grant_activated_at
    AND c.verdict_receipt_sha256=p_payload->>'verdict_receipt_sha256'
    AND c.new_evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
    AND j.check_lease_id IS NULL AND j.receipt->>'status'='RECHECK_RECOMMENDED'
    AND (j.previous_check_allowance_id IS NULL OR reality_internal.read_verifier_followup_basis_v1(j.allowance_id) IS NOT NULL)
    AND j.revoked_at IS NULL AND g.revoked_at IS NULL AND g.owner_id=c.owner_id
    AND ((j.mechanism_check_kind IS NULL AND g.target_observation_id=c.previous_event_id
      AND g.revalidation_of_receipt_sha256=c.verdict_receipt_sha256) OR
     (j.receipt#>>'{dependency_hypothesis,kind}'=j.mechanism_check_kind
      AND reality_internal.read_verifier_mechanism_offer_v1(j.allowance_id) IS NOT NULL))
    AND EXISTS(SELECT 1 FROM reality_internal.owner_routine_delegations_v1 own
      WHERE own.owner_id=c.owner_id AND own.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND own.enabled
       AND own.activated_at=c.grant_activated_at AND own.expires_at>clock_timestamp())
    AND least(j.expires_at,j.useful_until,g.expires_at)>clock_timestamp());
 END IF;
 IF recheck THEN
  RETURN reality_internal.external_verifier_recheck_judgment_v1(
   substring(p_phase from 9),bound.owner_id,sought_event,p_payload->>'verdict_receipt_sha256',
   (p_payload->>'lease_id')::uuid,p_payload->'result');
 END IF;
 IF correction THEN RETURN reality_internal.external_universe_verdict_wake_v1(
  bound.owner_id,bound.scope_id,p_scope_revision,p_phase,p_payload); END IF;

 IF p_phase IN ('reconsider_claim','reconsider_current','reconsider_ready') AND
   (p_payload->>'source_ref' IS DISTINCT FROM 'provider:github-work:maloney2323/Reality'
    OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION') THEN RETURN NULL; END IF;
 RETURN reality_internal.external_universe_inquiry_v1(p_phase,p_payload-'fresh_calendar_available');
END $function$;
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
   AND b.revoked_at IS NULL AND b.expires_at>pg_catalog.clock_timestamp()
   AND (b.employee_parent_event_id IS NULL OR EXISTS (
    SELECT 1 FROM reality_internal.external_observation_source_scope_v1 parent
    WHERE parent.event_id=b.employee_parent_event_id AND parent.owner_id=b.owner_id
     AND parent.source_system=b.source_system AND parent.source_ref=b.source_ref
     AND parent.scope_id=b.scope_id AND parent.scope_revision=b.scope_revision
     AND parent.grant_activated_at=b.grant_activated_at AND parent.revoked_at IS NULL
     AND parent.employee_refresh_vault_key_id IS NOT NULL
     AND parent.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF parent NOWAIT
   )) FOR SHARE OF b NOWAIT;
 END IF;
END $function$;
