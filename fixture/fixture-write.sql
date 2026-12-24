CREATE TABLE reality_internal.fixture_handoff(receipt jsonb,owner_id uuid,original_event_id uuid,target_observation_id uuid,target_receipt_sha256 text);
DO $fixture$
DECLARE own constant uuid:='11111111-1111-4111-8111-111111111111'; ev constant uuid:='22222222-2222-4222-8222-222222222222';
 trial constant uuid:='33333333-3333-4333-8333-333333333333'; claim constant uuid:='44444444-4444-4444-8444-444444444444';
 dep constant text:='dpl_Rehearsal123'; h constant text:='sha256:'||repeat('a',64);
 t timestamptz:=clock_timestamp()-interval '2 minutes'; a jsonb; pin jsonb; p jsonb; signals jsonb;
 saved jsonb; recovered jsonb; snap jsonb; opt jsonb; r jsonb; dt text; base jsonb;
BEGIN
 a:='{"mode":"suggest","inquiry_questions":[{"question":"Could current facts change the forecast?"}]}'::jsonb;
 INSERT INTO reality_internal.fixture_authority VALUES(own,ev,trial,h,true,true);
 INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES(ev,own,h,'reality-employee-work',
  'provider:reality-employee-work:'||repeat('a',64),'Fixture: quantity needs confirmation.',h,t,t);
 INSERT INTO reality_internal.isolate_work_collective_advisory_v1 VALUES(trial,jsonb_build_object('status','COLLECTIVE_INDEX_ADVISORY_UNVERIFIED','advisory',a));
 pin:=jsonb_build_object('owner_id',own,'trial_id',trial,'event_id',ev,'evidence_receipt_sha256',h,'snapshot_sha256',h,
  'claim_id',claim,'deployment_id',dep,'approval_receipt_sha256',h,'independently_verified',false,'execution_authorized',false,
  'parent_advisory_sha256','sha256:'||encode(sha256(convert_to(a::text,'UTF8')),'hex'),'collective_questions',a->'inquiry_questions');
 pin:=pin||jsonb_build_object('context_sha256','sha256:'||encode(sha256(convert_to(pin::text,'UTF8')),'hex'));
 INSERT INTO reality_internal.external_universe_inquiry_v1(event_id,claim_id,claim_until,snapshot_sha256,exact_evidence_checkpoint)
 VALUES(ev,claim,t+interval '10 minutes',h,jsonb_build_object('status','UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED',
  'evidence_receipt_sha256',h,'snapshot_sha256',h,'funded_work_question_basis',pin));
 INSERT INTO reality_internal.isolate_work_batch_funded_call_v1 VALUES(trial,ev,claim,h,'{"status":"completed","id":"resp_fixture"}');
 base:=jsonb_build_object('claim_id',claim,'snapshot_sha256',h,'funded_question_basis_sha256',pin->>'context_sha256');
 snap:=public.reality_funded_discovery_step_v1('read',own,h,dep,h,h,ev,h,base);
 opt:=snap#>'{authorized_read_options,0}';
 IF opt IS NULL THEN RAISE EXCEPTION 'NATIVE_READ_MISSING'; END IF;
 base:=base||jsonb_build_object('evidence_option_id','read_1','evidence_option_sha256',opt->>'basis_sha256');
 r:=public.reality_funded_discovery_step_v1('access',own,h,dep,h,h,ev,h,base);
 IF r->>'status' IS DISTINCT FROM 'FUNDED_DISCOVERY_EXACT_SOURCE_CURRENT' THEN RAISE EXCEPTION 'EXACT_READ_NOT_ADMITTED'; END IF;
 r:=public.reality_funded_discovery_step_v1('commit',own,h,dep,h,h,ev,h,base||jsonb_build_object('read_id',r->>'read_id',
  'remote',jsonb_build_object('source_url',r->>'source_url','provider_proof_sha256',h,
   'checked_at',to_char((t+interval '30 seconds') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'effective_at',to_char(t AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'observation','Fixture: current measurement confirms a remaining discrepancy.')));
 IF r->>'status' IS DISTINCT FROM 'FUNDED_DISCOVERY_SOURCE_RECORDED' THEN RAISE EXCEPTION 'EXACT_SOURCE_NOT_RECORDED'; END IF;
 dt:='{"mode":"suggest","reason":"Fixture: the current measurement warrants a bounded check.","next_step":"Verify the discrepancy","advisory_review":{},"evidence_ids":["evidence_2"],"pre_shift_proposal":{"decision":"ACT"}}';
 signals:=jsonb_build_object('intake_packet','rsp:'||repeat('a',32),'output_packet','rsp:'||repeat('b',32),
  'intake_transformation','tr:'||repeat('c',32),'output_transformation','tr:'||repeat('d',32),
  'output_sha256','sha256:'||encode(sha256(convert_to(to_json(dt)::text,'UTF8')),'hex'));
 p:=base||jsonb_build_object('basis_sha256',h,'decision_text',dt,'decision_sha256','sha256:'||encode(sha256(convert_to(dt,'UTF8')),'hex'),'advisory_signal',signals);
 UPDATE reality_internal.fixture_authority SET allowed=false;
 IF public.reality_funded_discovery_step_v1('record',own,h,dep,h,h,ev,h,p) IS NOT NULL THEN RAISE EXCEPTION 'REVOKED_WRITE_ADMITTED'; END IF;
 UPDATE reality_internal.fixture_authority SET allowed=true;
 UPDATE reality_internal.isolate_work_collective_advisory_v1 SET result=jsonb_set(result,'{advisory,inquiry_questions,0,question}','"Changed question"');
 IF public.reality_funded_discovery_step_v1('record',own,h,dep,h,h,ev,h,p) IS NOT NULL THEN RAISE EXCEPTION 'CHANGED_INPUT_ADMITTED'; END IF;
 UPDATE reality_internal.isolate_work_collective_advisory_v1 SET result=jsonb_set(result,'{advisory}',a);
 IF public.reality_funded_discovery_step_v1('record',own,h,dep,h,h,ev,h,p #- '{advisory_signal,output_packet}') IS NOT NULL
 THEN RAISE EXCEPTION 'MISSING_FINAL_SIGNAL_ADMITTED'; END IF;
 saved:=public.reality_funded_discovery_step_v1('record',own,h,dep,h,h,ev,h,p);
 IF saved->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED' OR saved->'independently_verified' IS DISTINCT FROM 'false'::jsonb
 OR NOT EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1 x WHERE x.event_id=ev AND x.receipt=saved
  AND x.decision_basis_archive#>>'{ledger_inputs,selected_observation,observation}'='Fixture: current measurement confirms a remaining discrepancy.'
  AND x.decision_basis_archive->>'archive_sha256'=saved->>'decision_basis_archive_sha256')
 THEN RAISE EXCEPTION 'NATIVE_WRITE_OR_READBACK_FAILED'; END IF;
 recovered:=public.reality_funded_discovery_step_v1('claim',own,h,dep,h,h,ev,h,'{}');
 IF recovered->'receipt' IS DISTINCT FROM saved OR public.reality_funded_discovery_step_v1('record',own,h,dep,h,h,ev,h,p) IS NOT NULL
 OR (SELECT count(*) FROM reality_internal.fixture_pending)<>1 THEN RAISE EXCEPTION 'REPLAY_OR_DUPLICATE'; END IF;
 INSERT INTO reality_internal.fixture_handoff SELECT saved,own,ev,target_id,receipt_sha256 FROM reality_internal.fixture_pending WHERE event_id=ev;
END $fixture$;
SELECT row_to_json(fixture_handoff) FROM reality_internal.fixture_handoff;
ROLLBACK;
