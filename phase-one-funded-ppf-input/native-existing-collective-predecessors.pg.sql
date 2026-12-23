CREATE OR REPLACE FUNCTION public.reality_claim_funded_work_member_continuation_v1(p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_capability_sha256 text, p_event uuid, p_evidence text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
 w jsonb; m jsonb; a jsonb; page_id text; questions jsonb; expiry timestamptz; at_time timestamptz;
 v reality_internal.external_universe_inquiry_v1%ROWTYPE;
 t uuid;
BEGIN
 IF p_event IS NULL OR coalesce(p_evidence,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 w:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);
 IF w->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE' THEN RETURN NULL; END IF;
 t:=(w->>'trial_id')::uuid;
 IF t=p_event THEN RETURN NULL; END IF;
 m:=reality_internal.read_isolate_backlog_member_scope_v1(p_owner,p_inventory,p_deployment,p_approval,p_event,p_evidence,NULL);
 IF m->>'status' IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE'
 OR m->>'original_event_id' IS DISTINCT FROM p_event::text
 OR m->>'evidence_receipt_sha256' IS DISTINCT FROM p_evidence THEN RETURN NULL; END IF;

 -- Match buildCollectiveWorkInquiryPacket: filter to unresolved members
 -- first, then map rank to a balanced eight-page slice. Historical rows
 -- retain their archival ordinal but neither consume a slot nor wake.
 WITH unresolved AS (
  SELECT q.x,row_number() OVER (ORDER BY q.ord) n,count(*) OVER () total
  FROM reality_internal.isolate_work_exact_archive_receipt_v1 ar
  CROSS JOIN LATERAL jsonb_array_elements(ar.archived_members) WITH ORDINALITY q(x,ord)
  WHERE (ar.owner_id,ar.inventory_sha256,ar.deployment_id,ar.approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
  AND q.x->>'disposition' IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
 ), exact_member AS (
  SELECT u.n,u.total FROM unresolved u
  WHERE ('sha256:'||encode(sha256(convert_to(u.x->>'source_identity','UTF8')),'hex'))=m->>'member_sha256'
 )
 SELECT CASE WHEN count(*)=1 AND max(total) BETWEEN 1 AND 128
   THEN 'evidence_'||((8*max(n)+max(total)-1)/max(total))::text END
 INTO page_id FROM exact_member;
 IF page_id IS NULL THEN RETURN NULL; END IF;
 SELECT a0.result->'advisory' INTO a FROM reality_internal.isolate_work_collective_advisory_v1 a0
 WHERE a0.trial_id=t AND a0.result->>'status'='COLLECTIVE_INDEX_ADVISORY_UNVERIFIED' FOR SHARE NOWAIT;
 IF a->>'mode' IS DISTINCT FROM 'suggest' OR jsonb_typeof(a->'inquiry_questions') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 SELECT jsonb_agg(q.x- 'evidence_ids' ORDER BY q.ord) INTO questions
 FROM jsonb_array_elements(a->'inquiry_questions') WITH ORDINALITY q(x,ord) WHERE q.x->'evidence_ids' ? page_id;
 IF questions IS NULL OR jsonb_array_length(questions)>4 OR octet_length(questions::text)>4000 THEN RETURN NULL; END IF;

 PERFORM pg_advisory_xact_lock(hashtextextended('exact-employee-inquiry:'||p_event::text,0));
 SELECT * INTO v FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=p_event FOR UPDATE NOWAIT;
 IF NOT FOUND OR v.receipt IS NOT NULL OR v.claim_id IS NULL
 OR v.exact_evidence_checkpoint->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
 OR v.exact_evidence_checkpoint->>'evidence_receipt_sha256' IS DISTINCT FROM p_evidence
 OR v.exact_evidence_checkpoint->>'snapshot_sha256' IS DISTINCT FROM v.snapshot_sha256
 OR coalesce(v.snapshot_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT least(l.expires_at,c.expires_at,s.expires_at) INTO expiry
 FROM reality_internal.isolate_ppf_openai_trial_v1 l
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
  ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_evidence) s ON true
 WHERE l.trial_id=t AND l.revoked_at IS NULL AND c.revoked_at IS NULL;
 at_time:=clock_timestamp();
 IF expiry IS NULL OR expiry<=at_time THEN RETURN NULL; END IF;
 -- Retain the exact same claim ID and response fence on retry.
 IF v.claim_until IS NULL OR v.claim_until<=at_time THEN
  UPDATE reality_internal.external_universe_inquiry_v1
  SET claim_until=least(expiry,at_time+interval '2 minutes') WHERE event_id=p_event
  RETURNING * INTO v;
 END IF;
 IF v.claim_until>expiry THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','EXACT_FUNDED_WORK_MEMBER_CONTINUATION','trial_id',t,
  'owner_id',p_owner,'event_id',p_event,'claim_id',v.claim_id,'evidence_receipt_sha256',p_evidence,
  'snapshot_sha256',v.snapshot_sha256,'collective_questions',questions,'expires_at',v.claim_until,
  'read_only',true,'execution_authorized',false,'independently_verified',false,'new_source_access_authorized',false);
END $function$;
CREATE OR REPLACE FUNCTION public.reality_exact_work_batch_model_permit_v1(p_phase text, p_capability text, p_trial uuid, p_owner uuid, p_deployment text, p_event uuid, p_evidence text, p_snapshot text, p_claim uuid, p_attempt uuid, p_request text, p_input integer, p_output integer, p_response jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
END $function$;
CREATE OR REPLACE FUNCTION public.reality_record_collective_work_advisory_v1(p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_capability_sha256 text, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w jsonb; snap text; lease uuid;
BEGIN
 IF jsonb_typeof(p_result) IS DISTINCT FROM 'object' OR octet_length(p_result::text)>48000
 OR p_result->>'status' IS DISTINCT FROM 'COLLECTIVE_INDEX_ADVISORY_UNVERIFIED'
 OR p_result->'resolved_originals' IS DISTINCT FROM '0'::jsonb
 OR p_result->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR p_result->'job_readiness_verified' IS DISTINCT FROM 'false'::jsonb
 OR jsonb_typeof(p_result->'advisory') IS DISTINCT FROM 'object'
 OR (p_result->'advisory') ?| ARRAY['pre_shift_proposal','execution_authorized','job_readiness_verified']
 OR (p_result->'signal_receipt')->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR (p_result->'signal_receipt')->'semantic_accuracy_verified' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(p_result->>'packet_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_result->>'snapshot_sha256','')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 w:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);
 IF w->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE' THEN RETURN NULL; END IF;
 lease:=(w->>'trial_id')::uuid;
 SELECT c.snapshot_sha256 INTO snap FROM reality_internal.isolate_work_batch_funded_call_v1 c
 WHERE c.trial_id=lease AND c.event_id=lease AND c.claim_id=lease
 AND c.snapshot_sha256=p_result->>'snapshot_sha256' AND c.recorded_response IS NOT NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.isolate_work_collective_advisory_v1(trial_id,snapshot_sha256,result)
 VALUES(lease,snap,p_result) ON CONFLICT (trial_id) DO NOTHING;
 IF NOT EXISTS (SELECT FROM reality_internal.isolate_work_collective_advisory_v1 a
  WHERE a.trial_id=lease AND a.snapshot_sha256=snap AND a.result=p_result)
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','COLLECTIVE_ADVISORY_DURABLY_SAVED','execution_authorized',false,'job_readiness_verified',false);
END $function$;
