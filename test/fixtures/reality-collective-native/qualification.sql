\set ON_ERROR_STOP on
-- Fresh disposable fixture DB only. These adapters model the existing native
-- contracts. The new context projection, wrapper, fence and ACL are real SQL.
\ir baseline.sql
\ir ../../../sql/reality-isolate-work-context-consent-v1.sql
CREATE TABLE reality_internal.isolate_work_batch_funded_call_v1(
 trial_id uuid,event_id uuid,attempt_id uuid,claim_id uuid,snapshot_sha256 text,evidence_sha256 text,
 request_sha256 text,amount bigint,recorded_response jsonb);
CREATE TABLE reality_internal.fixture_snapshot(owner_id uuid, inventory text, dep text, approval text, cap text, snapshot jsonb);
CREATE FUNCTION public.reality_read_funded_work_collective_snapshot_v1(
 uuid,text,text,text,text) RETURNS jsonb LANGUAGE sql AS $$
  SELECT snapshot FROM reality_internal.fixture_snapshot WHERE (owner_id,inventory,dep,approval,cap)=($1,$2,$3,$4,$5)
$$;
CREATE FUNCTION public.reality_record_collective_work_advisory_v1(
 uuid,text,text,text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT '{"status":"COLLECTIVE_ADVISORY_DURABLY_SAVED","independently_verified":false,"execution_authorized":false}'::jsonb
$$;
CREATE FUNCTION public.reality_exact_work_batch_model_permit_v1(
 p_phase text,p_cap text,p_trial uuid,p_owner uuid,p_dep text,p_event uuid,p_evidence text,p_snapshot text,
 p_claim uuid,p_attempt uuid,p_request text,p_input integer,p_output integer,p_response jsonb) RETURNS jsonb
LANGUAGE plpgsql AS $fn$
BEGIN
 IF p_phase='reserve' THEN
  INSERT INTO reality_internal.isolate_work_batch_funded_call_v1(
   trial_id,event_id,attempt_id,claim_id,snapshot_sha256,evidence_sha256,request_sha256,amount,recorded_response)
  VALUES (p_trial,p_trial,p_attempt,p_claim,p_snapshot,p_evidence,p_request,1,NULL);
  RETURN '{"status":"WORK_BATCH_MODEL_CALL_RESERVED","model_call_allowed":true}'::jsonb;
 ELSIF p_phase='record' THEN
  UPDATE reality_internal.isolate_work_batch_funded_call_v1 SET recorded_response=p_response
   WHERE (trial_id,event_id,attempt_id,request_sha256)=(p_trial,p_trial,p_attempt,p_request);
  IF FOUND THEN RETURN '{"status":"WORK_BATCH_MODEL_RESPONSE_SAVED","model_call_allowed":false}'::jsonb; END IF;
 ELSIF p_phase='preflight' THEN
  RETURN '{"status":"WORK_BATCH_TOKEN_COUNT_ONLY","model_call_allowed":false}'::jsonb;
 END IF;
 RETURN NULL;
END $fn$;
\ir ../../../sql/reality-isolate-collective-ppf-context-v1.sql
DO $test$
DECLARE o uuid:=gen_random_uuid(); t uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); eid uuid:=gen_random_uuid();
 attempt uuid:=gen_random_uuid(); old_attempt uuid:=gen_random_uuid();
 d text:='dpl_CollectiveFixture'; sig text:=repeat('1',64);
 cap text:='sha256:'||encode(sha256(convert_to(sig,'UTF8')),'hex');
 inv text:='sha256:'||repeat('2',64); man text:='sha256:'||repeat('3',64);
 appr text:='sha256:'||repeat('4',64); ev text:='sha256:'||repeat('5',64);
 snap text:='sha256:'||repeat('6',64); req text:='sha256:'||repeat('7',64);
 legacy text:='sha256:'||repeat('8',64); jreceipt text:='sha256:'||repeat('9',64);
 now0 timestamptz:=clock_timestamp(); past timestamptz:=now0-interval '1 hour';
 ctx text; j jsonb; out jsonb; result jsonb;
BEGIN
 IF has_function_privilege('authenticated','public.reality_read_funded_work_collective_context_snapshot_v1(uuid,text,text,text,text)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.reality_read_funded_work_collective_context_snapshot_v1(uuid,text,text,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'Incorrect native caller privilege'; END IF;
 INSERT INTO reality_internal.isolate_ppf_openai_trial_v1 VALUES(t,o,d,cap,past,now0+interval '1 hour',NULL);
 INSERT INTO reality_internal.isolate_work_batch_funded_v1 VALUES(o,inv,d,appr,'review',cap,t,100,0);
 INSERT INTO reality_internal.fixture_snapshot VALUES(o,inv,d,appr,cap,jsonb_build_object(
  'status','EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT','manifest_sha256',man,'archive_receipt_sha256',ev,
  'approval_receipt_sha256',appr,'snapshot_sha256',snap,'observed_at',now0,'execution_authorized',false));
 INSERT INTO reality_internal.external_business_observation_outbox_v1
  VALUES(o,eid,ev,'fixture:work',past,'reality-employee-work');
 INSERT INTO reality_internal.fixture_scope VALUES(o,eid,ev,sid,'v1',past,now0+interval '1 hour');
 INSERT INTO reality_internal.external_universe_inquiry_v1 VALUES(eid,jsonb_build_object(
  'status','UNIVERSE_WAKE_DECISION_RECORDED','decision_receipt_sha256',jreceipt,'recorded_at',past,
  'experience_basis_sha256','sha256:'||encode(sha256(convert_to('[]','UTF8')),'hex'),
  'decision',jsonb_build_object('findings',jsonb_build_array(jsonb_build_object('finding','Fixture historical judgment')))),
  sid,'v1',past);
 j:=jsonb_build_array(jsonb_build_object('kind','HISTORICAL_JUDGMENT','event',eid,'anchor',ev,'receipt',jreceipt,
   'source_ref','fixture:work','scope_id',sid,'scope_revision','v1','grant_activated_at',past::text));
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(o,inv,man,d,'ready',past,now0+interval '1 hour',NULL,j);
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1
  VALUES(o,inv,d,'review','session',man,'ready',appr,past,now0+interval '1 hour',NULL,j);
 out:=public.reality_read_funded_work_collective_context_snapshot_v1(o,inv,d,appr,cap);
 ctx:=out#>>'{ppf_context,context_sha256}';
 IF ctx IS NULL OR out#>>'{ppf_context,entries,0,statement}' IS DISTINCT FROM 'Fixture historical judgment'
 OR out#>'{ppf_context,execution_authorized}' IS DISTINCT FROM 'false'::jsonb
 OR public.reality_read_funded_work_collective_context_snapshot_v1(gen_random_uuid(),inv,d,appr,cap) IS NOT NULL
 THEN RAISE EXCEPTION 'Collective context, lineage, or authority not fenced'; END IF;
 PERFORM public.reality_exact_work_batch_model_permit_v1('reserve',sig,t,o,d,NULL,ev,snap,t,old_attempt,legacy,20,40,NULL);
 IF public.reality_exact_work_collective_context_permit_v1('record',sig,t,o,d,NULL,ev,snap,t,old_attempt,legacy,20,40,ctx,'{}') IS NOT NULL
 THEN RAISE EXCEPTION 'Legacy attempt accepted as context-aware'; END IF;
 out:=public.reality_exact_work_collective_context_permit_v1('reserve',sig,t,o,d,NULL,ev,snap,t,attempt,req,20,40,ctx);
 IF out->>'status' IS DISTINCT FROM 'WORK_BATCH_MODEL_CALL_RESERVED'
 OR (SELECT collective_ppf_context_sha256 FROM reality_internal.isolate_work_batch_funded_call_v1 WHERE attempt_id=attempt)
     IS DISTINCT FROM ctx THEN RAISE EXCEPTION 'No durable context fence'; END IF;
 result:=jsonb_build_object('snapshot_sha256',snap,'ppf_context_sha256',ctx);
 IF public.reality_record_collective_work_context_advisory_v1(o,inv,d,appr,cap,result) IS NOT NULL
 THEN RAISE EXCEPTION 'Response-free advisory advanced'; END IF;
 PERFORM public.reality_exact_work_collective_context_permit_v1('record',sig,t,o,d,NULL,ev,snap,t,attempt,req,20,40,ctx,'{}');
 IF (public.reality_record_collective_work_context_advisory_v1(o,inv,d,appr,cap,result)->>'status')
     IS DISTINCT FROM 'COLLECTIVE_ADVISORY_DURABLY_SAVED' THEN RAISE EXCEPTION 'Fenced advisory not recorded'; END IF;
 UPDATE reality_internal.fixture_scope SET expires_at=past WHERE owner_id=o;
 IF public.reality_read_funded_work_collective_context_snapshot_v1(o,inv,d,appr,cap) IS NOT NULL
 OR public.reality_record_collective_work_context_advisory_v1(o,inv,d,appr,cap,result) IS NOT NULL
 THEN RAISE EXCEPTION 'Withdrawn history continued'; END IF;
END $test$;

DO $canonical_test$
DECLARE o uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid(); root uuid:=gen_random_uuid();
 retid uuid:=gen_random_uuid(); settled uuid:=gen_random_uuid(); t uuid:=gen_random_uuid();
 d text:='dpl_CanonicalContext'; cap text:='sha256:'||repeat('1',64);
 inv text:='sha256:'||repeat('2',64); man text:='sha256:'||repeat('3',64);
 appr text:='sha256:'||repeat('4',64); ev text:='sha256:'||repeat('5',64);
 snap text:='sha256:'||repeat('6',64); head text:='sha256:'||repeat('7',64);
 delta text:=repeat('a',64); work text:='work:'||repeat('b',32);
 source text:='https://github.com/maloney2323/Reality/pull/1';
 now0 timestamptz:=clock_timestamp(); old timestamptz:=now0-interval '10 minutes';
 candidate jsonb; scoped jsonb; result jsonb; first text;
BEGIN
 candidate:=jsonb_build_object('kind','VERIFIED_SETTLEMENT_LESSON','shift',sh,'root',root,
  'head',head,'revision',2,'return_event',retid,'settlement_receipt',settled,'original_work',work,'source_ref',source,
  'receipt','sha256:'||delta);
 IF reality_internal.validate_work_context_candidate_v1(o,candidate,now0)
 OR has_function_privilege('service_role','reality_internal.project_work_canonical_settlement_candidate_v1(uuid,jsonb,timestamptz)','EXECUTE')
 OR has_function_privilege('authenticated','reality_internal.project_work_canonical_settlement_candidate_v1(uuid,jsonb,timestamptz)','EXECUTE')
 THEN RAISE EXCEPTION 'Missing native evidence or wrong caller admitted'; END IF;
 INSERT INTO reality_internal.fixture_canonical_learning VALUES(o,sh,root,head,2,jsonb_build_object(
  'status','VERIFIED_SETTLEMENT_LEARNING_INPUT_READ_ONLY','owner_id',o,'shift_id',sh,'continuity_root_id',root,
  'continuity_head_sha256',head,'continuity_revision',2,'execution_authorized',false,'policy_mutation_authorized',false,
  'capability_improvement_measured',false,'verified_learning',jsonb_build_array(jsonb_build_object(
   'original_work_id',work,'source_ref',source,'return_event_id',retid,'independent_settlement_receipt_id',settled,
   'learning_delta_hash',delta,'disposition','DO_NOT_REPLAY_SETTLED_ORIGINAL'))),true);
 INSERT INTO public.universe_events VALUES(retid,root,jsonb_build_object('owner_id',o,'shift_id',sh,'original_work_id',work,
  'source_ref',source),'OUTCOME','VERIFIED',old,old);
 IF NOT reality_internal.validate_work_context_candidate_v1(o,candidate,now0)
 OR reality_internal.validate_work_context_candidate_v1(gen_random_uuid(),candidate,now0)
 OR reality_internal.validate_work_context_candidate_v1(o,candidate||jsonb_build_object('settlement_receipt',gen_random_uuid()),now0)
 OR reality_internal.validate_work_context_candidate_v1(o,candidate||jsonb_build_object('head','sha256:'||repeat('8',64)),now0)
 OR reality_internal.validate_work_context_candidate_v1(o,candidate||jsonb_build_object('execution_authorized',true),now0)
 THEN RAISE EXCEPTION 'Exact canonical reference was not enforced'; END IF;
 INSERT INTO reality_internal.isolate_ppf_openai_trial_v1 VALUES(t,o,d,cap,old,now0+interval '1 hour',NULL);
 INSERT INTO reality_internal.isolate_work_batch_funded_v1 VALUES(o,inv,d,appr,'review',cap,t,100,0);
 INSERT INTO reality_internal.fixture_snapshot VALUES(o,inv,d,appr,cap,jsonb_build_object(
  'status','EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT','manifest_sha256',man,'archive_receipt_sha256',ev,
  'approval_receipt_sha256',appr,'snapshot_sha256',snap,'observed_at',now0,'execution_authorized',false));
 scoped:=jsonb_build_array(candidate);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(o,inv,man,d,'ready',old,now0+interval '1 hour',NULL,scoped);
 IF public.reality_read_funded_work_collective_context_snapshot_v1(o,inv,d,appr,cap) IS NOT NULL
 THEN RAISE EXCEPTION 'Canonical receipt transferred without Work consent'; END IF;
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1
  VALUES(o,inv,d,'review','session',man,'ready',appr,now0,now0+interval '1 hour',NULL,scoped);
 result:=public.reality_read_funded_work_collective_context_snapshot_v1(o,inv,d,appr,cap);
 first:=result#>>'{ppf_context,context_sha256}';
 IF first IS NULL OR result#>>'{ppf_context,entries,0,kind}' IS DISTINCT FROM 'VERIFIED_EXPERIENCE'
 OR result#>>'{ppf_context,entries,0,record_receipt_sha256}' IS DISTINCT FROM 'sha256:'||delta
 OR result#>'{ppf_context,new_source_access_authorized}' IS DISTINCT FROM 'false'::jsonb
 OR result#>'{ppf_context,execution_authorized}' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'Exact canonical factual learning could not reach funded context'; END IF;
 UPDATE public.universe_events SET created_at=now0+interval '1 second' WHERE event_id=retid;
 IF public.reality_read_funded_work_collective_context_snapshot_v1(o,inv,d,appr,cap) IS NOT NULL
 THEN RAISE EXCEPTION 'Late-recorded outcome contaminated historical snapshot'; END IF;
 UPDATE public.universe_events SET created_at=old WHERE event_id=retid;
 UPDATE reality_internal.fixture_canonical_learning SET active=false WHERE owner_id=o;
 IF public.reality_read_funded_work_collective_context_snapshot_v1(o,inv,d,appr,cap) IS NOT NULL
 THEN RAISE EXCEPTION 'Withdrawn canonical eligibility survived'; END IF;
 UPDATE reality_internal.fixture_canonical_learning SET active=true WHERE owner_id=o;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=now0 WHERE owner_id=o;
 IF public.reality_read_funded_work_collective_context_snapshot_v1(o,inv,d,appr,cap) IS NOT NULL
 THEN RAISE EXCEPTION 'Revoked Work consent survived'; END IF;
END $canonical_test$;

