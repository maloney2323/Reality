BEGIN;
DO $g$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'EXACT_WORK_BATCH_ISOLATE_REQUIRED'; END IF;
END $g$;
CREATE TABLE reality_internal.isolate_work_batch_funded_v1(
 owner_id uuid NOT NULL,inventory_sha256 text NOT NULL,deployment_id text NOT NULL,
 approval_sha256 text NOT NULL, review_sha256 text NOT NULL,capability_sha256 text NOT NULL,
 trial_id uuid NOT NULL UNIQUE REFERENCES reality_internal.isolate_ppf_openai_trial_v1(trial_id),
 cap_cents integer NOT NULL CHECK(cap_cents BETWEEN 1 AND 10000),
 reserved_microusd bigint NOT NULL DEFAULT 0 CHECK(reserved_microusd>=0 AND reserved_microusd<=10000::bigint*cap_cents),
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id),
 FOREIGN KEY(owner_id,inventory_sha256,deployment_id) REFERENCES reality_internal.isolate_work_backlog_batch_consent_v1(owner_id,inventory_sha256,deployment_id));
CREATE TABLE reality_internal.isolate_work_batch_funded_call_v1(
 trial_id uuid REFERENCES reality_internal.isolate_work_batch_funded_v1(trial_id),
 event_id uuid NOT NULL,attempt_id uuid NOT NULL,claim_id uuid NOT NULL,snapshot_sha256 text NOT NULL,
 evidence_sha256 text NOT NULL,request_sha256 text NOT NULL,reserved_microusd bigint NOT NULL,
 recorded_response jsonb,PRIMARY KEY(trial_id,event_id,request_sha256),UNIQUE(trial_id,attempt_id));
ALTER TABLE reality_internal.isolate_work_batch_funded_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE reality_internal.isolate_work_batch_funded_call_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_batch_funded_v1,reality_internal.isolate_work_batch_funded_call_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_isolate_work_batch_funded_consent_v1(
 p_owner uuid,p_deployment text,p_session text,p_action text,p_cap_cents integer,p_fingerprint text,p_capability_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $f$
DECLARE v jsonb; a jsonb; fp text; t timestamptz:=clock_timestamp(); deadline timestamptz; lease uuid;
 c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 old reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 b reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR coalesce(p_action,'') NOT IN ('prepare','approve') OR p_cap_cents IS NULL OR p_cap_cents NOT BETWEEN 1 AND 10000
 OR coalesce(p_capability_sha256,'')!~'^sha256:[a-f0-9]{64}$' OR (p_action='prepare' AND p_fingerprint IS NOT NULL)
 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 v:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'read',NULL);
 IF v->>'status'='BACKLOG_READ_ONLY_CONSENT_RECORDED' AND p_action='approve' THEN
  SELECT w0.* INTO old FROM reality_internal.isolate_work_batch_funded_v1 w0
  JOIN reality_internal.isolate_ppf_openai_trial_v1 l ON l.trial_id=w0.trial_id
  WHERE w0.owner_id=p_owner AND w0.deployment_id=p_deployment AND w0.approval_sha256=v->>'receipt'
   AND w0.review_sha256=p_fingerprint AND w0.cap_cents=p_cap_cents AND w0.capability_sha256=p_capability_sha256
   AND l.expires_at>t AND l.revoked_at IS NULL FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT expires_at INTO deadline FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE trial_id=old.trial_id;
  RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',old.cap_cents,'trial_id',old.trial_id,
   'approval_receipt_sha256',old.approval_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
 END IF;
 IF v->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_REVIEW_READY' THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND deployment_id=p_deployment AND inventory_sha256=v->>'inventory_sha256'
 AND revoked_at IS NULL AND bound_at<=t AND expires_at>t FOR SHARE NOWAIT;
 IF NOT FOUND OR v->'finding_count' IS DISTINCT FROM '128'::jsonb THEN RETURN NULL; END IF;
 deadline:=least((v->>'binding_expires_at')::timestamptz,b.bound_at+interval '30 minutes');
 IF deadline IS NULL OR deadline<=t THEN RETURN NULL; END IF;
 fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('work-batch-funded-review-v1',
   p_owner,p_deployment,p_session,v->>'scope_fingerprint',b.inventory_sha256,b.manifest_sha256,v->'finding_count',
   extract(epoch FROM deadline),p_cap_cents,p_capability_sha256,'gpt-5.4-2026-03-05',
   'up-to-30-minutes','exact-work-universe-only','no-job-or-execution-authority')::text,'UTF8')),'hex');
 IF p_action='prepare' THEN RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_REVIEW_READY',
  'cap_cents',p_cap_cents,'cap_usd',p_cap_cents::numeric/100,'currency','USD','approval_fingerprint',fp,'expires_at',deadline,
  'finding_count',128,'manifest_sha256',b.manifest_sha256,'inventory_sha256',b.inventory_sha256,'model_spend_authorized',false,'execution_authorized',false); END IF;
 IF p_fingerprint IS DISTINCT FROM fp THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('reality:existing-isolate-ppf-shared-budget-v1',0));
 BEGIN
  a:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'approve',v->>'scope_fingerprint');
  IF a->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_CONSENT_RECORDED' THEN RETURN NULL; END IF;
  SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=p_owner
   AND deployment_id=p_deployment AND approval_receipt_sha256=a->>'receipt' AND revoked_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE SQLSTATE 'P7001'; END IF;
  IF deadline>c.expires_at OR deadline<=t THEN RAISE SQLSTATE 'P7001'; END IF;
  lease:=gen_random_uuid();
  -- Empty lease preserves global mutual exclusion; it has no legacy branch
  -- authority (no GitHub capture or exact individually approved Work event).
  INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at)
  VALUES(lease,p_owner,p_deployment,p_capability_sha256,t,deadline);
  INSERT INTO reality_internal.isolate_work_batch_funded_v1 VALUES(p_owner,c.inventory_sha256,p_deployment,
   c.approval_receipt_sha256,fp,p_capability_sha256,lease,p_cap_cents,0);
 EXCEPTION WHEN exclusion_violation OR unique_violation OR SQLSTATE 'P7001' THEN RETURN NULL;
 END;
 RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',p_cap_cents,'trial_id',lease,
  'approval_receipt_sha256',c.approval_receipt_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
END $f$;
REVOKE ALL ON FUNCTION public.reality_isolate_work_batch_funded_consent_v1(uuid,text,text,text,integer,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_work_batch_funded_consent_v1(uuid,text,text,text,integer,text,text) TO service_role;

-- The trusted model host invokes this native permit before contacting the
-- provider; one newly reserved response is the only spend authority. Lost
-- uncheckpointed provider replies fail closed and are never retried blindly.
CREATE FUNCTION public.reality_exact_work_batch_model_permit_v1(
 p_phase text,p_capability text,p_trial uuid,p_owner uuid,p_deployment text,p_event uuid,
 p_evidence text,p_snapshot text,p_claim uuid,p_attempt uuid,p_request text,
 p_input integer,p_output integer,p_response jsonb DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $permit$
DECLARE w reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 u reality_internal.external_universe_inquiry_v1%ROWTYPE;
 x reality_internal.isolate_work_batch_funded_call_v1%ROWTYPE;
 amount bigint; t timestamptz:=clock_timestamp(); eid uuid; basis jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_trial IS NULL OR p_claim IS NULL
 OR coalesce(p_phase,'') NOT IN ('preflight','reserve','record')
 OR coalesce(p_capability,'')!~'^[a-f0-9]{64}$' OR coalesce(p_request,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_evidence,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_snapshot,'')!~'^sha256:[a-f0-9]{64}$'
 OR (p_phase<>'record' AND p_response IS NOT NULL) THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 PERFORM pg_advisory_xact_lock(hashtextextended('reality:existing-isolate-ppf-shared-budget-v1',0));
 SELECT w0.* INTO w FROM reality_internal.isolate_work_batch_funded_v1 w0
 JOIN reality_internal.isolate_ppf_openai_trial_v1 l ON l.trial_id=w0.trial_id
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c ON (c.owner_id,c.inventory_sha256,c.deployment_id)=(w0.owner_id,w0.inventory_sha256,w0.deployment_id)
 WHERE w0.owner_id=p_owner AND w0.deployment_id=p_deployment AND w0.trial_id=p_trial
 AND w0.capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 AND l.owner_id=p_owner AND l.deployment_id=p_deployment AND l.capability_sha256=w0.capability_sha256
 AND l.revoked_at IS NULL AND l.approved_at<=t AND l.expires_at>t
 AND c.approval_receipt_sha256=w0.approval_sha256 AND c.revoked_at IS NULL AND c.approved_at<=t AND c.expires_at>t
 FOR UPDATE OF w0 NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_event IS NULL THEN
  eid:=p_trial;
  basis:=public.reality_read_funded_work_collective_snapshot_v1(
   p_owner,w.inventory_sha256,p_deployment,w.approval_sha256,w.capability_sha256);
  IF p_claim IS DISTINCT FROM p_trial OR basis->>'status' IS DISTINCT FROM 'EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT'
   OR basis->>'archive_receipt_sha256' IS DISTINCT FROM p_evidence
   OR basis->>'snapshot_sha256' IS DISTINCT FROM p_snapshot THEN RETURN NULL; END IF;
 ELSE
  eid:=p_event;
 IF (reality_internal.read_isolate_backlog_member_scope_v1(
  p_owner,w.inventory_sha256,p_deployment,w.approval_sha256,p_event,p_evidence,NULL)->>'status')
 IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE' THEN RETURN NULL; END IF;
 SELECT * INTO u FROM reality_internal.external_universe_inquiry_v1
 WHERE event_id=p_event AND claim_id=p_claim AND claim_until>t AND snapshot_sha256=p_snapshot AND receipt IS NULL
 AND exact_evidence_checkpoint->>'status'='UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
 AND exact_evidence_checkpoint->>'evidence_receipt_sha256'=p_evidence FOR UPDATE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 SELECT * INTO x FROM reality_internal.isolate_work_batch_funded_call_v1
 WHERE trial_id=p_trial AND event_id=eid AND request_sha256=p_request FOR UPDATE NOWAIT;
 IF FOUND THEN
  IF (x.snapshot_sha256,x.evidence_sha256) IS DISTINCT FROM (p_snapshot,p_evidence) THEN RETURN NULL; END IF;
  IF p_phase='record' THEN
   IF x.attempt_id IS DISTINCT FROM p_attempt OR x.claim_id IS DISTINCT FROM p_claim
   OR jsonb_typeof(p_response) IS DISTINCT FROM 'object' OR octet_length(p_response::text)>262144
   OR (x.recorded_response IS NOT NULL AND x.recorded_response IS DISTINCT FROM p_response) THEN RETURN NULL; END IF;
   UPDATE reality_internal.isolate_work_batch_funded_call_v1 SET recorded_response=p_response
   WHERE trial_id=p_trial AND event_id=eid AND request_sha256=p_request;
   RETURN jsonb_build_object('status','WORK_BATCH_MODEL_RESPONSE_SAVED','attempt_id',x.attempt_id,'model_call_allowed',false);
  END IF;
  RETURN CASE WHEN x.recorded_response IS NULL THEN
    jsonb_build_object('status','WORK_BATCH_MODEL_REPLY_UNCERTAIN','model_call_allowed',false)
   ELSE jsonb_build_object('status','WORK_BATCH_MODEL_RESPONSE_RECOVERED','response',x.recorded_response,'model_call_allowed',false) END;
 END IF;
 -- No other request can evade an unresolved reservation on this original.
 IF EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1
  WHERE trial_id=p_trial AND event_id=eid AND (recorded_response IS NULL OR p_event IS NULL)) THEN RETURN NULL; END IF;
 IF p_phase='record' OR p_output IS NULL OR p_output NOT BETWEEN 16 AND 4500 THEN RETURN NULL; END IF;
 IF p_phase='preflight' THEN
  IF p_attempt IS NOT NULL OR p_input IS NOT NULL OR w.reserved_microusd+(55+248*p_output+9)/10>w.cap_cents::bigint*10000 THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('status','WORK_BATCH_TOKEN_COUNT_ONLY','model_call_allowed',false);
 END IF;
 IF p_attempt IS NULL OR p_input IS NULL OR p_input NOT BETWEEN 1 AND 250000 THEN RETURN NULL; END IF;
 amount:=(55*p_input::bigint+248*p_output::bigint+9)/10;
 IF w.reserved_microusd+amount>w.cap_cents::bigint*10000 THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.isolate_work_batch_funded_call_v1 VALUES(
 p_trial,eid,p_attempt,p_claim,p_snapshot,p_evidence,p_request,amount,NULL) ON CONFLICT DO NOTHING;
 IF NOT FOUND THEN RETURN NULL; END IF;
 UPDATE reality_internal.isolate_work_batch_funded_v1 SET reserved_microusd=reserved_microusd+amount WHERE trial_id=p_trial;
 RETURN jsonb_build_object('status','WORK_BATCH_MODEL_CALL_RESERVED','attempt_id',p_attempt,'trial_id',p_trial,
  'event_id',eid,'request_sha256',p_request,'reserved_microusd',amount,'model_call_allowed',true,'execution_authorized',false);
END $permit$;
REVOKE ALL ON FUNCTION public.reality_exact_work_batch_model_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_exact_work_batch_model_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb) TO service_role;
COMMIT;
