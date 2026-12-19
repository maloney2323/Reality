-- Passive standalone PPF upgrade. Target only the approved test isolate.
-- No source enrolment, credential, Vercel configuration, or model invocation.
-- Apply as one transaction after confirming the application base is 4ae1ff8.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';
LOCK TABLE reality_internal.external_observation_source_scope_v1 IN SHARE ROW EXCLUSIVE MODE;
DO $passive_ppf_guard$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=pg_catalog.to_regprocedure(
    'reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)'))
    IS DISTINCT FROM '43eae7af2dcf0e5bbcdb58e8d7dae435'
  OR pg_catalog.to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
  OR pg_catalog.to_regclass('vault.decrypted_secrets') IS NULL
  OR pg_catalog.to_regclass('reality_internal.employee_discovery_observations_v1') IS NULL
  OR EXISTS (SELECT 1 FROM reality_internal.external_observation_source_scope_v1
     WHERE source_system='reality-employee-work' AND revoked_at IS NULL AND expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'standalone PPF passive isolate prerequisites did not match'; END IF;
END $passive_ppf_guard$;

-- Exact source section: sql/reality-isolate-ppf-current-correction-chat-v1.sql
-- Draft only: keep an independently triggered correction visible through the
-- existing owner Chat advisory. No writes to historical receipts, new RPCs,
-- grants, workers, or activation. Fail closed on a mismatched installed base.
DO $verify$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=
      pg_catalog.to_regprocedure('reality_internal.external_universe_verdict_wake_v1(uuid,uuid,text,text,jsonb)'))
    IS DISTINCT FROM '08b7f1925590711c0df6ca74c326a07e' OR
    (SELECT md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=
      pg_catalog.to_regprocedure('public.reality_read_owner_external_universe_advisories_v1(uuid)'))
    IS DISTINCT FROM '84d09349a7841a48b21631e381b399fe'
 THEN RAISE EXCEPTION 'PPF correction readback requires the exact qualified foundation'; END IF;
END
$verify$;

CREATE OR REPLACE FUNCTION reality_internal.external_universe_verdict_wake_v1(
 p_owner uuid,p_channel uuid,p_revision text,p_phase text,p jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $wake$
DECLARE pending reality_internal.external_universe_verdict_reconsideration_v1%rowtype;
 c reality_internal.external_outcome_verdict_correction_v1%rowtype;
 original reality_internal.external_business_observation_outbox_v1%rowtype;
 previous reality_internal.external_universe_inquiry_v1%rowtype;
 w record; target record; delegated record; allowed record; stamp timestamptz;
 base jsonb; observed jsonb; advisory jsonb; answer jsonb; signal jsonb; raw text; claim uuid;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('claim','read','record') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
  OR p->>'kind' IS DISTINCT FROM 'VERIFIED_VERDICT_CORRECTION' OR p->>'owner_id' IS DISTINCT FROM p_owner::text
  OR coalesce(p->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1 WHERE wake_id=(p->>'event_id')::uuid;
 IF NOT FOUND OR pending.source_scope_id IS DISTINCT FROM p_channel
  OR pending.source_scope_revision IS DISTINCT FROM p_revision
  OR (p ? 'affected_event_id' AND p->>'affected_event_id' IS DISTINCT FROM pending.decision_event_id::text)
 THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.external_outcome_verdict_correction_v1 WHERE correction_id=pending.correction_id;
 IF NOT FOUND OR c.owner_id IS DISTINCT FROM p_owner OR c.receipt_sha256 IS DISTINCT FROM p->>'evidence_receipt_sha256' THEN RETURN NULL; END IF;
 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=pending.decision_event_id;
 IF NOT FOUND OR original.owner_id IS DISTINCT FROM p_owner OR original.source_ref IS DISTINCT FROM p->>'source_ref' THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
   original.event_id,p_owner,original.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO target FROM reality_internal.read_external_observation_source_scope_v1(
   c.target_event_id,p_owner,c.proof->>'target_receipt_sha256');
 IF NOT FOUND OR w.scope_id IS DISTINCT FROM p_channel OR target.scope_id IS DISTINCT FROM p_channel
  OR w.scope_revision IS DISTINCT FROM p_revision OR target.scope_revision IS DISTINCT FROM p_revision
  OR w.grant_activated_at IS DISTINCT FROM pending.grant_activated_at
  OR target.grant_activated_at IS DISTINCT FROM pending.grant_activated_at THEN RETURN NULL; END IF;
 SELECT * INTO delegated FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND enabled
  AND activated_at=pending.grant_activated_at AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO allowed FROM reality_internal.external_outcome_source_allowance_v1
 WHERE source_grant_id=c.source_grant_id AND owner_id=p_owner AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 superseding
    WHERE superseding.target_event_id=c.target_event_id AND superseding.prior_verifier_receipt_sha256=c.receipt_sha256)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verified_readback_v1 root
    WHERE root.target_event_id=c.target_event_id AND root.verifier_readback->>'standing'='CURRENT_VERIFIED')
 THEN RETURN NULL; END IF;
 SELECT * INTO previous FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=original.event_id;
 IF NOT FOUND OR previous.receipt->>'decision_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR previous.receipt->>'owner_id' IS DISTINCT FROM p_owner::text
  OR previous.receipt->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED' THEN RETURN NULL; END IF;
 SELECT * INTO pending FROM reality_internal.external_universe_verdict_reconsideration_v1
 WHERE correction_id=c.correction_id AND decision_event_id=original.event_id FOR UPDATE;
 stamp:=clock_timestamp();
 IF least(w.expires_at,target.expires_at,delegated.expires_at,allowed.expires_at)<=stamp THEN RETURN NULL; END IF;
 base:=jsonb_build_object('event_id',pending.wake_id,'owner_id',p_owner,'kind','VERIFIED_VERDICT_CORRECTION',
  'source_ref',original.source_ref,'evidence_receipt_sha256',c.receipt_sha256,
  'read_only',true,'installation_authorized',false,'execution_authorized',false,
  'external_actions_authorized',false,'production_changed',false);
 IF p_phase='claim' THEN
  IF pending.receipt IS NOT NULL THEN RETURN pending.receipt; END IF;
  IF pending.claim_until>stamp THEN RETURN base||jsonb_build_object('status','UNIVERSE_EXTERNAL_INQUIRY_BUSY'); END IF;
  -- An interrupted model attempt is not safe to repeat without new authority.
  IF pending.claim_id IS NOT NULL THEN RETURN NULL; END IF;
  UPDATE reality_internal.owner_routine_delegations_v1 SET
   daily_reserved=(CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+1,
   daily_date=current_date,last_reserved_at=stamp,updated_at=stamp
  WHERE owner_id=p_owner AND enabled AND activated_at=delegated.activated_at AND expires_at>stamp
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)<max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
  claim:=pg_catalog.gen_random_uuid();
  UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET claim_id=claim,claim_until=stamp+interval '2 minutes'
   WHERE wake_id=pending.wake_id;
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_LEASED','claim_id',claim,
   'scope','EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1','model_inquiry_authorized',true,'follow_up_model_reserved',false);
 END IF;
 IF pending.receipt IS NOT NULL OR pending.claim_id IS NULL OR pending.claim_until<=stamp
  OR p->>'claim_id' IS DISTINCT FROM pending.claim_id::text THEN RETURN NULL; END IF;
 IF p_phase='read' THEN
  SELECT jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,
    'observation_receipt_sha256',c.receipt_sha256,'evidence_basis_sha256',c.proof->>'target_claim_sha256',
    'source_read_authorized',true,'known_at',c.known_at,
    'verdict_correction',jsonb_build_object('kind','INDEPENDENT_VERDICT_CORRECTION',
     'correction_receipt_sha256',c.receipt_sha256,'superseded_receipt_sha256',c.prior_verifier_receipt_sha256,
     'affected_decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',c.known_at,
     'verified_at',c.proof->>'verified_at','exact_claim',o.observation,
     'disposition',CASE c.proof->>'outcome_check' WHEN 'MATCH' THEN 'CONFIRMED' ELSE 'DISPROVEN' END))
  INTO observed FROM reality_internal.external_business_observation_outbox_v1 o WHERE event_id=c.target_event_id;
  advisory:=jsonb_build_object('owner_id',p_owner,'source_ref',original.source_ref,'read_only',true,
    'execution_authorized',false,'independently_verified',false,'anchor_receipt_sha256',original.evidence_receipt_sha256,
    'decision_receipt_sha256',pending.decision_receipt_sha256,'known_at',previous.receipt->>'recorded_at',
    'findings',previous.receipt#>'{decision,findings}');
  RETURN base||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT','claim_id',pending.claim_id,
   'model_inquiry_authorized',true,'observations',jsonb_build_array(observed),'prior_findings',advisory);
 END IF;
 raw:=p->>'decision_text';
 IF p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM pending.decision_receipt_sha256
  OR coalesce(p->>'basis_sha256','') !~ '^sha256:[a-f0-9]{64}$' OR coalesce(octet_length(raw),0) NOT BETWEEN 2 AND 10000
  OR 'sha256:'||encode(sha256(convert_to(raw,'UTF8')),'hex') IS DISTINCT FROM p->>'decision_sha256' THEN RETURN NULL; END IF;
 BEGIN answer:=raw::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF jsonb_typeof(answer) IS DISTINCT FROM 'object' OR coalesce(answer->>'mode','') NOT IN ('suggest','defer')
  OR jsonb_typeof(answer->'evidence_ids') IS DISTINCT FROM 'array'
  OR NOT (answer->'evidence_ids' @> '["evidence_1"]') THEN RETURN NULL; END IF;
 signal:=CASE WHEN jsonb_typeof(p->'advisory_signal')='object'
   AND p#>>'{advisory_signal,output_sha256}'='sha256:'||encode(sha256(convert_to(to_json(raw)::text,'UTF8')),'hex')
   AND p#>>'{advisory_signal,intake_packet}'~'^rsp:[a-f0-9]{32}$'
   AND p#>>'{advisory_signal,output_packet}'~'^rsp:[a-f0-9]{32}$'
   AND p#>>'{advisory_signal,intake_transformation}'~'^tr:[a-f0-9]{32}$'
   AND p#>>'{advisory_signal,output_transformation}'~'^tr:[a-f0-9]{32}$'
   THEN jsonb_build_object('intake_packet',p#>>'{advisory_signal,intake_packet}',
    'output_packet',p#>>'{advisory_signal,output_packet}',
    'intake_transformation',p#>>'{advisory_signal,intake_transformation}',
    'output_transformation',p#>>'{advisory_signal,output_transformation}',
    'output_sha256',p#>>'{advisory_signal,output_sha256}','exact_decision_sha256',p->>'decision_sha256') END;
 IF signal IS NULL THEN RETURN NULL; END IF;
 base:=base||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','claim_id',pending.claim_id,
  'model_inquiry_authorized',false,'basis_sha256',p->>'basis_sha256','decision_sha256',p->>'decision_sha256',
  'prior_advisory_receipt_sha256',pending.decision_receipt_sha256,'decision',answer,
  'advisory_signal',signal,
  'recorded_at',to_char(stamp AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'decision_receipt_sha256','sha256:'||encode(sha256(convert_to(jsonb_build_array(pending.wake_id,
    c.receipt_sha256,pending.decision_receipt_sha256,p->>'basis_sha256',p->>'decision_sha256')::text,'UTF8')),'hex'));
 UPDATE reality_internal.external_universe_verdict_reconsideration_v1 SET receipt=base WHERE wake_id=pending.wake_id;
 RETURN base;
END $wake$;

CREATE OR REPLACE FUNCTION public.reality_read_owner_external_universe_advisories_v1(p_owner_id uuid)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path TO '' AS $chat_advisory$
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
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=p_owner_id
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
   AND g.activated_at=s.grant_activated_at AND g.expires_at>pg_catalog.clock_timestamp()
  WHERE a.owner_id=p_owner_id AND d.source_scope_id=s.scope_id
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
$chat_advisory$;


-- Exact source section: sql/reality-isolate-ppf-collective-adaptive-read-v1.sql
-- Draft: reuse the installed reserve/read/record and exact shared-scope rule.
-- No migration of actual business records and no new grant, worker or budget.
DO $guard$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=
    pg_catalog.to_regprocedure('reality_internal.external_universe_inquiry_v1(text,jsonb)'))
   IS DISTINCT FROM '06f3a48d51c0e64229da85e8027fbd8c'
 THEN RAISE EXCEPTION 'collective adaptive read requires exact installed inquiry baseline'; END IF;
END
$guard$;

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
 remaining integer; reserve_count integer; potentially_useful uuid;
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

 SELECT g.max_daily_inquiries-(CASE WHEN g.daily_date=current_date THEN g.daily_reserved ELSE 0 END)
 ,g.expires_at INTO remaining,draft_delegation_expires FROM reality_internal.owner_routine_delegations_v1 g
 WHERE g.owner_id=anchor.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
  AND g.activated_at=w.grant_activated_at AND g.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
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
     AND reality_internal.read_local_collective_observation_v1(anchor.owner_id,id,anchor.evidence_receipt_sha256,
              e.event_id,e.evidence_receipt_sha256)=e.event_id
    ORDER BY e.known_at DESC,e.event_id OFFSET 1 LIMIT 1;
   END IF;
  END IF;
  reserve_count:=CASE WHEN potentially_useful IS NULL AND NOT fresh THEN 1 ELSE 2 END;
  UPDATE reality_internal.owner_routine_delegations_v1
  SET daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+reserve_count ELSE reserve_count END,
   daily_date=current_date,last_reserved_at=at_time,updated_at=at_time
  WHERE owner_id=anchor.owner_id AND expires_at>at_time
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+reserve_count<=max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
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
  'evidence_basis_sha256',o.provider_revision_sha256,'observation',o.observation,
  'known_at',to_char(o.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'effective_at',to_char(o.effective_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))
  ORDER BY o.known_at DESC,o.event_id) INTO snapshot
 FROM (SELECT e.* FROM reality_internal.external_business_observation_outbox_v1 e
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) e_wake ON true
  WHERE e.owner_id=anchor.owner_id AND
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
   'observation',e.observation,'known_at',to_char(e.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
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
  IF follow_up IS NULL THEN RETURN NULL; END IF;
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

-- Exact source section: employee/reality-ppf-employee-evidence-inquiry-v1.sql
-- Draft only; apply after the qualified collective inquiry in the same test transaction.
DO $guard$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=
    pg_catalog.to_regprocedure('reality_internal.external_universe_inquiry_v1(text,jsonb)'))
   IS DISTINCT FROM '226a481cc6a6d92bedc6c39269b2991e'
  OR to_regclass('reality_internal.employee_discovery_observations_v1') IS NULL
 THEN RAISE EXCEPTION 'employee evidence requires the exact qualified collective read and existing owner inventory'; END IF;
END
$guard$;

-- Draft: make an exactly admitted local employee observation usable in
-- unattended cross-source inquiry without reading a different environment,
-- widening an existing scope, or treating a lead as a verified outcome.
-- A version for the exact material present in this inventory projection,
-- rather than the digest of an entire upstream scan. Admission still checks
-- the persisted event and live grant separately.
CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_material_revision_v1(
 p_row reality_internal.employee_discovery_observations_v1)
RETURNS text LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $revision$
 SELECT CASE WHEN (p_row).owner_id IS NULL THEN NULL ELSE
 'sha256:'||encode(sha256(convert_to(jsonb_build_array(
  'ppf-employee-material-v1',(p_row).owner_id,(p_row).source_identity,
  (p_row).source_family,(p_row).employee,(p_row).source_ref,btrim((p_row).title),
  (p_row).disposition,(p_row).first_discovered_at AT TIME ZONE 'UTC',
  CASE WHEN (p_row).source_family <> 'GITHUB_ISSUE'
    THEN (p_row).source_observed_at AT TIME ZONE 'UTC' END,
  CASE WHEN (p_row).source_family NOT IN ('GITHUB_ISSUE','GITHUB_PULL_REQUEST')
    THEN (p_row).evidence_sha256 END
 )::text,'UTF8')),'hex') END;
$revision$;
REVOKE ALL ON FUNCTION reality_internal.ppf_employee_material_revision_v1(
 reality_internal.employee_discovery_observations_v1) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(
 p_event uuid,p_owner uuid,p_ref text,p_revision text,p_known timestamptz)
RETURNS text LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path='' AS $employee$
DECLARE input_receipt text; result text;
BEGIN
 SELECT a.evidence_receipt_sha256 INTO input_receipt
 FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE a.event_id=p_event AND a.owner_id=p_owner AND a.source_provider='reality-employee-work'
   AND a.source_ref=p_ref AND a.provider_revision_sha256=p_revision AND a.known_at=p_known;
 IF input_receipt IS NULL OR NOT EXISTS(
  SELECT 1 FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,input_receipt))
 THEN RETURN NULL; END IF;
 SELECT jsonb_build_object(
  'classification','EMPLOYEE_EVIDENCE_LEAD_NOT_INDEPENDENTLY_VERIFIED',
  'existing_source_ref',o.source_ref,
  'source_family',o.source_family,'employee',o.employee,'title',o.title,
  'source_observed_at',CASE WHEN o.source_family='GITHUB_ISSUE'
    AND p_revision=reality_internal.ppf_employee_material_revision_v1(o)
    THEN NULL ELSE o.source_observed_at END,'first_discovered_at',o.first_discovered_at,
  'disposition',o.disposition,'requires_current_validation',true,
  'execution_authorized',false)::text INTO result
 FROM reality_internal.employee_discovery_observations_v1 o
 WHERE o.owner_id=p_owner
  AND p_ref='provider:reality-employee-work:'||encode(sha256(convert_to(o.source_identity,'UTF8')),'hex')
  AND o.first_discovered_at<=p_known
  AND ((o.source_family NOT IN ('GITHUB_ISSUE','GITHUB_PULL_REQUEST')
      AND p_revision=o.evidence_sha256 AND o.source_observed_at<=p_known)
    OR (p_revision=reality_internal.ppf_employee_material_revision_v1(o)
      AND (o.source_family='GITHUB_ISSUE' OR o.source_observed_at<=p_known)))
  AND o.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
  AND NOT(o.qualified_job_created OR o.shift_authorized OR o.installation_authorized OR o.production_changed)
 FOR SHARE OF o NOWAIT;
 RETURN result;
END $employee$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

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
 remaining integer; reserve_count integer; potentially_useful uuid;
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

 SELECT g.max_daily_inquiries-(CASE WHEN g.daily_date=current_date THEN g.daily_reserved ELSE 0 END)
 ,g.expires_at INTO remaining,draft_delegation_expires FROM reality_internal.owner_routine_delegations_v1 g
 WHERE g.owner_id=anchor.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
  AND g.activated_at=w.grant_activated_at AND g.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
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
  UPDATE reality_internal.owner_routine_delegations_v1
  SET daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+reserve_count ELSE reserve_count END,
   daily_date=current_date,last_reserved_at=at_time,updated_at=at_time
  WHERE owner_id=anchor.owner_id AND expires_at>at_time
   AND (CASE WHEN daily_date=current_date THEN daily_reserved ELSE 0 END)+reserve_count<=max_daily_inquiries;
  IF NOT FOUND THEN RETURN NULL; END IF;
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

-- Exact source section: employee/reality-ppf-employee-change-filter-v1.sql
-- Draft producer predicate only: it neither creates authority nor publishes.
-- The caller must use OLD/NEW from the trusted same-isolate employee writer.
CREATE OR REPLACE FUNCTION reality_internal.classify_ppf_employee_change_v1(
 p_before reality_internal.employee_discovery_observations_v1,
 p_after reality_internal.employee_discovery_observations_v1)
RETURNS text LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path='' AS $change$
DECLARE
 old_current boolean:=coalesce((p_before).disposition IN
   ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED'),false);
 new_current boolean:=coalesce((p_after).disposition IN
   ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED'),false);
BEGIN
 IF (p_before).owner_id IS NOT NULL AND (p_after).owner_id IS NOT NULL
  AND ((p_before).owner_id,(p_before).source_identity,(p_before).source_family)
   IS DISTINCT FROM ((p_after).owner_id,(p_after).source_identity,(p_after).source_family)
 THEN RETURN 'HOLD_IDENTITY_CHANGED'; END IF;
 IF coalesce((p_after).qualified_job_created OR (p_after).shift_authorized
  OR (p_after).installation_authorized OR (p_after).production_changed,false)
 THEN RETURN 'HOLD_NOT_EVIDENCE_ONLY'; END IF;
 -- Withdrawal is a continuity signal, not a fresh investigation candidate.
 IF NOT new_current THEN
  RETURN CASE WHEN old_current THEN 'WITHDRAW_PRIOR_EVIDENCE' ELSE 'IGNORE_NO_CURRENT_EVIDENCE' END;
 END IF;
 IF (p_before).owner_id IS NULL THEN RETURN 'CANDIDATE_NEW_EVIDENCE'; END IF;
 IF (p_after).source_observed_at<(p_before).source_observed_at THEN RETURN 'IGNORE_OLDER_SOURCE'; END IF;
 -- Issue and PR inventory digests cover the entire provider snapshot, not
 -- the individual row. Issue observed-at is scan time; PR has provider
 -- updated-at. Never fan out another item's change across unchanged rows.
 IF ((p_after).employee,(p_after).source_ref,btrim((p_after).title))
     IS DISTINCT FROM ((p_before).employee,(p_before).source_ref,btrim((p_before).title))
  OR ((p_after).source_family='GITHUB_PULL_REQUEST'
      AND (p_after).source_observed_at>(p_before).source_observed_at)
  OR ((p_after).source_family NOT IN ('GITHUB_ISSUE','GITHUB_PULL_REQUEST')
      AND (p_after).evidence_sha256 IS DISTINCT FROM (p_before).evidence_sha256)
 THEN RETURN 'CANDIDATE_CHANGED_EVIDENCE'; END IF;
 IF old_current AND (p_after).disposition IS DISTINCT FROM (p_before).disposition
 THEN RETURN 'RECHECK_FRESHNESS_ONLY'; END IF;
 RETURN 'IGNORE_UNCHANGED_EVIDENCE';
END $change$;
REVOKE ALL ON FUNCTION reality_internal.classify_ppf_employee_change_v1(
 reality_internal.employee_discovery_observations_v1,
 reality_internal.employee_discovery_observations_v1)
 FROM PUBLIC,anon,authenticated,service_role;

-- Exact source section: sql/reality-isolated-exact-employee-publication-v1.sql
-- Publish an already admitted exact employee event through the existing
-- external evidence outbox. Never create authority or a model reservation.
CREATE OR REPLACE FUNCTION public.reality_isolated_exact_employee_publication_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $publish$
DECLARE e reality_internal.external_business_observation_outbox_v1; w record; t timestamptz;
BEGIN
 IF coalesce(p_capability,'') !~ '^[0-9a-f]{64}$'
    OR coalesce(p_scope_revision,'') !~ '^sha256:[0-9a-f]{64}$'
    OR coalesce(p_phase,'') NOT IN ('publish','ack')
    OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
    OR (p_payload - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256'])<>'{}'::jsonb
    OR p_payload->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
    OR coalesce(p_payload->>'event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE a.event_id=(p_payload->>'event_id')::uuid AND a.owner_id::text=p_payload->>'owner_id'
   AND a.source_provider='reality-employee-work' AND a.source_ref=p_payload->>'source_ref'
   AND a.evidence_receipt_sha256=p_payload->>'evidence_receipt_sha256'
 FOR UPDATE OF a;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(
     e.event_id,e.owner_id,e.evidence_receipt_sha256);
 IF NOT FOUND OR w.scope_revision IS DISTINCT FROM p_scope_revision OR NOT EXISTS(
  SELECT 1 FROM reality_internal.external_observation_source_scope_v1 s
  WHERE s.event_id=e.event_id AND s.business_delivery_capability_sha256=
   'sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 ) OR NOT EXISTS(
  SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g
   WHERE g.owner_id=e.owner_id AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND g.enabled AND g.activated_at=w.grant_activated_at AND g.expires_at>clock_timestamp()
   FOR SHARE OF g
 ) OR e.observation IS DISTINCT FROM reality_internal.read_ppf_exact_employee_evidence_v1(
     e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at)
 THEN RETURN NULL; END IF;
 t:=clock_timestamp();
 IF w.expires_at<=t THEN RETURN NULL; END IF;
 IF p_phase='ack' AND e.published_at IS NULL THEN
  UPDATE reality_internal.external_business_observation_outbox_v1 SET published_at=t WHERE event_id=e.event_id;
 END IF;
 RETURN jsonb_build_object('status',CASE WHEN p_phase='ack' OR e.published_at IS NOT NULL
  THEN 'EXACT_EMPLOYEE_EVENT_PUBLISHED' ELSE 'EXACT_EMPLOYEE_EVENT_PENDING' END,
  'delivery',p_payload,'execution_authorized',false);
END $publish$;
REVOKE ALL ON FUNCTION public.reality_isolated_exact_employee_publication_v1(text,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolated_exact_employee_publication_v1(text,text,text,jsonb) TO service_role;

-- Exact source section: sql/reality-isolated-employee-source-admission-v1.sql
-- Extend the existing exact source grant, never the model delegation.
-- No authority, Vault value, preview configuration or publication is installed by this file.
ALTER TABLE reality_internal.external_observation_source_scope_v1
 ADD COLUMN IF NOT EXISTS employee_refresh_vault_key_id uuid,
 ADD COLUMN IF NOT EXISTS employee_refresh_preview_origin text,
 ADD COLUMN IF NOT EXISTS employee_parent_event_id uuid REFERENCES reality_internal.external_observation_source_scope_v1(event_id);

CREATE OR REPLACE FUNCTION reality_internal.read_external_observation_source_scope_v1(
 p_event uuid,p_owner uuid,p_receipt text
) RETURNS TABLE(scope_id uuid,scope_revision text,grant_activated_at timestamptz,
 expires_at timestamptz,calendar_connection_id uuid)
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $src$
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
END $src$;
REVOKE ALL ON FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Private trusted transport. UUID references an existing isolate Vault
-- secret; the value never enters an outbox row, response, model, or log.
CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(p_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $secret$
DECLARE value jsonb;
BEGIN
 SELECT decrypted_secret::jsonb INTO value FROM vault.decrypted_secrets WHERE id=p_id;
 RETURN value;
END $secret$;
REVOKE ALL ON FUNCTION reality_internal.ppf_employee_delivery_secret_v1(uuid)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.ppf_queue_employee_ingress_v1(
 p_origin text,p_notice jsonb,p_capability text,p_bypass text
) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path='' AS $send$
DECLARE request_id bigint;
BEGIN
 IF p_origin IS NULL OR p_origin !~ '^https://[a-z0-9][a-z0-9-]{5,90}[.]vercel[.]app$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_bypass,'') !~ '^[A-Za-z0-9._=-]{10,255}$'
 THEN RETURN false; END IF;
 SELECT net.http_post(url:=p_origin||'/api/reality/isolated-employee-evidence-ingress',
  body:=p_notice,headers:=jsonb_build_object('Authorization','Bearer '||p_capability,
   'Content-Type','application/json','x-vercel-protection-bypass',p_bypass),timeout_milliseconds:=15000)
 INTO request_id;
 RETURN coalesce(request_id>0,false);
END $send$;
REVOKE ALL ON FUNCTION reality_internal.ppf_queue_employee_ingress_v1(text,jsonb,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_save_to_external_observation_v1()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $save$
DECLARE
 before_row reality_internal.employee_discovery_observations_v1;
 g reality_internal.external_observation_source_scope_v1;
 e reality_internal.external_business_observation_outbox_v1;
 change text; ref text; rev text; at_time timestamptz; cap text; secret jsonb; expiry timestamptz;
 r text; projection text; notice jsonb; queued boolean;
BEGIN
 IF TG_OP='UPDATE' THEN before_row:=OLD; END IF;
 change:=reality_internal.classify_ppf_employee_change_v1(before_row,NEW);
 IF change NOT IN ('CANDIDATE_NEW_EVIDENCE','CANDIDATE_CHANGED_EVIDENCE','IGNORE_UNCHANGED_EVIDENCE')
 THEN RETURN NEW; END IF;
 ref:='provider:reality-employee-work:'||encode(sha256(convert_to(NEW.source_identity,'UTF8')),'hex');
 -- Only a separately approved, exact source row may enroll later revisions.
 -- A model allowance, a GitHub grant, and derived child rows cannot do it.
 SELECT * INTO g FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.owner_id=NEW.owner_id AND s.source_ref=ref AND s.source_system='reality-employee-work'
  AND s.employee_refresh_vault_key_id IS NOT NULL
  AND s.employee_refresh_preview_origin ~ '^https://[a-z0-9][a-z0-9-]{5,90}[.]vercel[.]app$'
  AND s.employee_parent_event_id IS NULL AND s.revoked_at IS NULL
  AND s.expires_at>clock_timestamp()
 ORDER BY s.grant_activated_at DESC,s.event_id LIMIT 1 FOR SHARE OF s;
 IF NOT FOUND THEN RETURN NEW; END IF;
 SELECT least(d.expires_at,g.expires_at) INTO expiry FROM reality_internal.owner_routine_delegations_v1 d
 WHERE d.owner_id=g.owner_id AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND d.enabled
  AND d.activated_at=g.grant_activated_at AND d.expires_at>clock_timestamp() FOR SHARE OF d;
 IF NOT FOUND THEN RETURN NEW; END IF;
 secret:=reality_internal.ppf_employee_delivery_secret_v1(g.employee_refresh_vault_key_id);
 IF coalesce(secret->>'seed','') !~ '^[a-f0-9]{64}$'
  OR coalesce(secret->>'preview_bypass','') !~ '^[A-Za-z0-9._=-]{10,255}$' THEN RETURN NEW; END IF;
 rev:=reality_internal.ppf_employee_material_revision_v1(NEW);
 at_time:=clock_timestamp();
 IF expiry<=at_time OR NEW.first_discovered_at>at_time OR
  (NEW.source_family<>'GITHUB_ISSUE' AND NEW.source_observed_at>at_time)
 THEN RETURN NEW; END IF;
 SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE a.owner_id=g.owner_id AND a.source_ref=ref AND a.provider_revision_sha256=rev;
 IF NOT FOUND AND change='IGNORE_UNCHANGED_EVIDENCE' THEN RETURN NEW; END IF;
 IF e.event_id IS NULL THEN
  e.event_id:=gen_random_uuid();
  r:='sha256:'||encode(sha256(convert_to(jsonb_build_array(g.owner_id,ref,rev,g.event_id)::text,'UTF8')),'hex');
  cap:=encode(sha256(convert_to('reality-employee-work:'||(secret->>'seed')||':'||e.event_id::text,'UTF8')),'hex');
  INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,effective_at,known_at,observation)
   VALUES(e.event_id,r,'reality-employee-work',g.owner_id,ref,rev,r,
    CASE WHEN NEW.source_family<>'GITHUB_ISSUE' THEN NEW.source_observed_at END,at_time,'')
   ON CONFLICT(owner_id,source_ref,provider_revision_sha256) DO NOTHING RETURNING * INTO e;
  IF NOT FOUND THEN RETURN NEW; END IF;
  INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
    grant_activated_at,expires_at,business_delivery_capability_sha256,employee_parent_event_id)
   VALUES(e.event_id,g.owner_id,'reality-employee-work',ref,r,g.scope_id,g.scope_revision,
    g.grant_activated_at,expiry,'sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'),g.event_id);
  projection:=reality_internal.read_ppf_exact_employee_evidence_v1(e.event_id,g.owner_id,ref,rev,at_time);
  IF projection IS NULL THEN RAISE EXCEPTION 'EXACT_EMPLOYEE_SAVE_PROJECTION_UNCONFIRMED'; END IF;
  UPDATE reality_internal.external_business_observation_outbox_v1 SET observation=projection WHERE event_id=e.event_id;
 END IF;
 IF e.published_at IS NOT NULL OR NOT EXISTS(
  SELECT 1 FROM reality_internal.external_observation_source_scope_v1 s
  WHERE s.event_id=e.event_id AND s.employee_parent_event_id=g.event_id
   AND s.owner_id=g.owner_id AND s.scope_revision=g.scope_revision AND s.revoked_at IS NULL
   AND s.expires_at>clock_timestamp()
 ) THEN RETURN NEW; END IF;
 cap:=encode(sha256(convert_to('reality-employee-work:'||(secret->>'seed')||':'||e.event_id::text,'UTF8')),'hex');
 notice:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',g.owner_id,
  'source_ref',ref,'event_id',e.event_id,'evidence_receipt_sha256',e.evidence_receipt_sha256);
 -- The outbox is durable even when the HTTP acceptance is not yet known.
 -- No acknowledgement is written here; only the queue publisher can do it.
 BEGIN
  queued:=reality_internal.ppf_queue_employee_ingress_v1(g.employee_refresh_preview_origin,notice,cap,secret->>'preview_bypass');
 EXCEPTION WHEN connection_exception OR external_routine_exception THEN
  -- The employee save and original pending receipt remain available.
  NULL;
 END;
 RETURN NEW;
END $save$;
REVOKE ALL ON FUNCTION reality_internal.ppf_employee_save_to_external_observation_v1()
 FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS ppf_employee_save_to_external_observation_v1 ON reality_internal.employee_discovery_observations_v1;
CREATE TRIGGER ppf_employee_save_to_external_observation_v1
 AFTER INSERT OR UPDATE ON reality_internal.employee_discovery_observations_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.ppf_employee_save_to_external_observation_v1();

-- Exact source section: sql/reality-isolated-employee-save-continuation-v1.sql
-- An intent is not an employee observation. The existing queue processes this
-- immutable, exact write, and the normal inventory trigger admits its result.
CREATE TABLE IF NOT EXISTS reality_internal.employee_save_intents_v1(
 intent_id uuid PRIMARY KEY,
 owner_id uuid NOT NULL,
 parent_event_id uuid NOT NULL REFERENCES reality_internal.external_observation_source_scope_v1(event_id),
 source_ref text NOT NULL,
 scope_revision text NOT NULL,
 intent_receipt text NOT NULL,
 expected_revision text NOT NULL,
 patch jsonb NOT NULL,
 expires_at timestamptz NOT NULL,
 outcome text CHECK(outcome IN ('EMPLOYEE_SAVE_COMMITTED','EMPLOYEE_SAVE_NO_MATERIAL_CHANGE','EMPLOYEE_SAVE_SUPERSEDED')),
 delivery jsonb,
 CHECK((outcome='EMPLOYEE_SAVE_COMMITTED') IS NOT TRUE OR delivery IS NOT NULL)
);
ALTER TABLE reality_internal.employee_save_intents_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.employee_save_intents_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_isolated_employee_save_continuation_v1(
 p_capability text,p_scope_revision text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $commit$
DECLARE
 i reality_internal.employee_save_intents_v1; g reality_internal.external_observation_source_scope_v1;
 o reality_internal.employee_discovery_observations_v1; new_o reality_internal.employee_discovery_observations_v1;
 e reality_internal.external_business_observation_outbox_v1; secret jsonb; exact jsonb; patch jsonb;
 t timestamptz; owner uuid; intent uuid; written_revision text; cutoff timestamptz;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('prepare','ready','commit')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
  OR p_payload->>'kind' IS DISTINCT FROM 'GOVERNED_EMPLOYEE_SAVE_CONTINUATION'
  OR coalesce(p_payload->>'owner_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR coalesce(p_payload->>'intent_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR coalesce(p_payload->>'source_ref','') !~ '^provider:reality-employee-work:[0-9a-f]{64}$'
  OR coalesce(p_scope_revision,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[0-9a-f]{64}$'
 THEN RETURN NULL; END IF;
 owner:=(p_payload->>'owner_id')::uuid; intent:=(p_payload->>'intent_id')::uuid;
 -- Serialize prepare and commit by this exact id, including before its row exists.
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ppf-employee-save:'||intent::text,0));
 SELECT * INTO i FROM reality_internal.employee_save_intents_v1 x WHERE x.intent_id=intent;
 IF i.intent_id IS NOT NULL AND (i.owner_id<>owner OR i.source_ref<>p_payload->>'source_ref' OR i.scope_revision<>p_scope_revision)
 THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.external_observation_source_scope_v1 x
 WHERE x.owner_id=owner AND x.source_system='reality-employee-work' AND x.source_ref=p_payload->>'source_ref'
  AND x.scope_revision=p_scope_revision AND x.employee_parent_event_id IS NULL
  AND x.employee_refresh_vault_key_id IS NOT NULL
  AND ((i.intent_id IS NOT NULL AND x.event_id=i.parent_event_id)
     OR (i.intent_id IS NULL AND x.revoked_at IS NULL AND x.expires_at>clock_timestamp()))
 ORDER BY x.grant_activated_at DESC,x.event_id LIMIT 1 FOR SHARE OF x;
 IF NOT FOUND THEN RETURN NULL; END IF;
 secret:=reality_internal.ppf_employee_delivery_secret_v1(g.employee_refresh_vault_key_id);
 IF coalesce(secret->>'seed','') !~ '^[0-9a-f]{64}$' OR p_capability IS DISTINCT FROM
  encode(sha256(convert_to('reality-employee-save:'||(secret->>'seed')||':'||intent::text,'UTF8')),'hex')
 THEN RETURN NULL; END IF;
 IF i.intent_id IS NOT NULL THEN
  exact:=jsonb_build_object('kind','GOVERNED_EMPLOYEE_SAVE_CONTINUATION','owner_id',owner,'intent_id',intent,
    'source_ref',i.source_ref,'intent_receipt_sha256',i.intent_receipt,'execution_authorized',false);
 END IF;
 IF p_phase<>'prepare' AND (i.intent_id IS NULL OR p_payload IS DISTINCT FROM (exact-'execution_authorized'))
 THEN RETURN NULL; END IF;
 t:=clock_timestamp();
 IF g.revoked_at IS NOT NULL THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_REVOKED'); END IF;
 SELECT least(d.expires_at,g.expires_at) INTO cutoff FROM reality_internal.owner_routine_delegations_v1 d
 WHERE d.owner_id=owner AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND d.enabled
  AND d.activated_at=g.grant_activated_at AND d.expires_at>t FOR SHARE OF d;
 IF NOT FOUND THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_REVOKED'); END IF;
 IF least(cutoff,coalesce(i.expires_at,cutoff))<=t THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_EXPIRED'); END IF;

 IF p_phase='prepare' THEN
  patch:=p_payload->'update';
  IF (p_payload-ARRAY['kind','owner_id','intent_id','source_ref','expected_revision','update'])<>'{}'::jsonb
   OR coalesce(p_payload->>'expected_revision','') !~ '^sha256:[0-9a-f]{64}$'
   OR jsonb_typeof(patch) IS DISTINCT FROM 'object'
   OR (patch-ARRAY['title','evidence_sha256','source_observed_at'])<>'{}'::jsonb
   OR jsonb_typeof(patch->'title') IS DISTINCT FROM 'string'
   OR coalesce(length(btrim(patch->>'title')),0) NOT BETWEEN 1 AND 240
   OR coalesce(patch->>'evidence_sha256','') !~ '^sha256:[0-9a-f]{64}$'
   OR coalesce(patch->>'source_observed_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
   OR (patch->>'source_observed_at')::timestamptz>t
  THEN RETURN NULL; END IF;
  IF i.intent_id IS NOT NULL THEN
   IF i.patch IS DISTINCT FROM patch OR i.expected_revision IS DISTINCT FROM p_payload->>'expected_revision'
   THEN RETURN NULL; END IF;
   RETURN exact||jsonb_build_object('status',coalesce(i.outcome,'EMPLOYEE_SAVE_PREPARED'));
  END IF;
  SELECT * INTO o FROM reality_internal.employee_discovery_observations_v1 x
   WHERE x.owner_id=owner AND g.source_ref='provider:reality-employee-work:'||
      encode(sha256(convert_to(x.source_identity,'UTF8')),'hex')
     AND x.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
     AND reality_internal.ppf_employee_material_revision_v1(x)=p_payload->>'expected_revision'
     AND x.source_observed_at<=(patch->>'source_observed_at')::timestamptz FOR SHARE OF x NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.employee_save_intents_v1
   (intent_id,owner_id,parent_event_id,source_ref,scope_revision,intent_receipt,expected_revision,patch,expires_at)
  VALUES(intent,owner,g.event_id,g.source_ref,p_scope_revision,
   'sha256:'||encode(sha256(convert_to(jsonb_build_array(intent,owner,g.event_id,p_scope_revision,p_payload)::text,'UTF8')),'hex'),
   p_payload->>'expected_revision',patch,least(cutoff,t+interval '24 hours')) RETURNING * INTO i;
  RETURN jsonb_build_object('kind','GOVERNED_EMPLOYEE_SAVE_CONTINUATION','owner_id',owner,'intent_id',intent,
   'source_ref',i.source_ref,'intent_receipt_sha256',i.intent_receipt,'execution_authorized',false,'status','EMPLOYEE_SAVE_PREPARED');
 END IF;

 IF i.outcome='EMPLOYEE_SAVE_COMMITTED' THEN
  SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1 a
   WHERE a.event_id=(i.delivery->>'event_id')::uuid AND a.owner_id=owner;
  IF NOT FOUND OR e.observation IS DISTINCT FROM reality_internal.read_ppf_exact_employee_evidence_v1(
    e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at)
  THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_SUPERSEDED'); END IF;
 END IF;
 IF i.outcome IS NOT NULL THEN
  RETURN exact||jsonb_build_object('status',i.outcome,'delivery',i.delivery);
 END IF;
 IF p_phase='ready' THEN RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_PREPARED'); END IF;
 SELECT * INTO o FROM reality_internal.employee_discovery_observations_v1 x
 WHERE x.owner_id=owner AND g.source_ref='provider:reality-employee-work:'||
   encode(sha256(convert_to(x.source_identity,'UTF8')),'hex') FOR UPDATE OF x NOWAIT;
 IF NOT FOUND OR o.disposition NOT IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
   OR reality_internal.ppf_employee_material_revision_v1(o) IS DISTINCT FROM i.expected_revision
   OR o.source_observed_at>(i.patch->>'source_observed_at')::timestamptz THEN
  UPDATE reality_internal.employee_save_intents_v1 SET outcome='EMPLOYEE_SAVE_SUPERSEDED' WHERE intent_id=intent;
  RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_SUPERSEDED');
 END IF;
 new_o:=o;
 new_o.title:=btrim(i.patch->>'title');
 new_o.evidence_sha256:=i.patch->>'evidence_sha256';
 new_o.source_observed_at:=(i.patch->>'source_observed_at')::timestamptz;
 written_revision:=reality_internal.ppf_employee_material_revision_v1(new_o);
 IF written_revision=i.expected_revision THEN
  UPDATE reality_internal.employee_save_intents_v1 SET outcome='EMPLOYEE_SAVE_NO_MATERIAL_CHANGE' WHERE intent_id=intent;
  RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_NO_MATERIAL_CHANGE');
 END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 x SET
  title=new_o.title,evidence_sha256=new_o.evidence_sha256,source_observed_at=new_o.source_observed_at,
  last_reconciled_at=clock_timestamp()
 WHERE x.owner_id=o.owner_id AND x.source_identity=o.source_identity;
 -- Exact outbox admission is produced by the original inventory trigger in
 -- this transaction; if it did not happen, roll back the write as well.
 SELECT a.* INTO e FROM reality_internal.external_business_observation_outbox_v1 a
 JOIN reality_internal.external_observation_source_scope_v1 s ON s.event_id=a.event_id
 WHERE a.owner_id=owner AND a.source_provider='reality-employee-work' AND a.source_ref=g.source_ref
  AND a.provider_revision_sha256=written_revision AND s.employee_parent_event_id=g.event_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_EMPLOYEE_SAVE_OUTBOX_UNCONFIRMED'; END IF;
 i.delivery:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',owner,
  'source_ref',g.source_ref,'event_id',e.event_id,'evidence_receipt_sha256',e.evidence_receipt_sha256);
 UPDATE reality_internal.employee_save_intents_v1 SET outcome='EMPLOYEE_SAVE_COMMITTED',delivery=i.delivery WHERE intent_id=intent;
 RETURN exact||jsonb_build_object('status','EMPLOYEE_SAVE_COMMITTED','delivery',i.delivery);
END $commit$;
REVOKE ALL ON FUNCTION public.reality_isolated_employee_save_continuation_v1(text,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolated_employee_save_continuation_v1(text,text,text,jsonb) TO service_role;

DO $ppf_postconditions$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_trigger WHERE
   tgrelid='reality_internal.employee_discovery_observations_v1'::regclass
   AND tgname='ppf_employee_save_to_external_observation_v1' AND NOT tgisinternal AND tgenabled='O')
  OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_class WHERE
      oid='reality_internal.employee_save_intents_v1'::regclass AND relrowsecurity)
  OR has_function_privilege('anon','public.reality_isolated_employee_save_continuation_v1(text,text,text,jsonb)','EXECUTE')
  OR has_function_privilege('authenticated','public.reality_isolated_employee_save_continuation_v1(text,text,text,jsonb)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.reality_isolated_employee_save_continuation_v1(text,text,text,jsonb)','EXECUTE')
  OR EXISTS (SELECT 1 FROM reality_internal.employee_save_intents_v1)
  OR EXISTS (SELECT 1 FROM reality_internal.external_observation_source_scope_v1
     WHERE source_system='reality-employee-work' AND revoked_at IS NULL AND expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'standalone PPF passive isolate postconditions failed'; END IF;
END $ppf_postconditions$;
COMMIT;
