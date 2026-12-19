-- Draft only: keep an independently triggered correction visible through the
-- existing owner Chat advisory. No writes to historical receipts, new RPCs,
-- grants, workers, or activation. Fail closed on a mismatched installed base.
BEGIN;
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

COMMIT;
