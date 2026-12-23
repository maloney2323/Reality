\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA reality_internal;
CREATE ROLE anon;
CREATE ROLE authenticated;
\if :{?ppf_shared_transaction}
CREATE ROLE service_role BYPASSRLS;
\else
CREATE ROLE service_role;
\endif
\ir ../supabase/migrations/20261117_standing_routine_discovery_delegation_v1.sql
\ir ../sql/reality-calendar-evidence-delivery-v1.sql
\ir ../sql/reality-external-universe-inquiry-v1.sql
CREATE TABLE public.reality_chat_messages (
 id uuid PRIMARY KEY, user_id uuid NOT NULL, conversation_id uuid NOT NULL,
 request_id uuid NOT NULL, role text NOT NULL, content text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
\ir ../sql/reality-ppf-saved-request-deadlines-v1.sql

DO $$
DECLARE
 capability text:=repeat('d',64);
 d text; inquiry jsonb; evidence jsonb; previous jsonb; next_event uuid; third_event uuid; option_sha text; before_budget integer; owner uuid:='10000000-0000-0000-0000-000000000001';
 channel uuid:='10000000-0000-0000-0000-000000000002';
 connection uuid:='10000000-0000-0000-0000-000000000003';
 hash text:='sha256:'||repeat('a',64);
 other text:='sha256:'||repeat('b',64);
 proof jsonb; produced jsonb; target uuid;
 chat uuid:=gen_random_uuid(); deadline uuid:=gen_random_uuid();
 head text; expectation jsonb; deadline_receipt text; deadline_claim uuid;
 deadline_basis text; deadline_window jsonb; manual_window jsonb; deadline_ref text;
 wake jsonb; wake2 jsonb; lease jsonb; delivery jsonb; act jsonb; obs jsonb; pag jsonb; result jsonb;
BEGIN
 IF has_function_privilege('service_role','reality_internal.calendar_evidence_delivery_v1(text,uuid,jsonb)','EXECUTE')
  OR has_table_privilege('authenticated','reality_internal.external_business_observation_outbox_v1','SELECT')
 THEN RAISE EXCEPTION 'unscoped access'; END IF;
 INSERT INTO reality_internal.calendar_evidence_watch_v1(channel_id,owner_id,connection_id,resource_id,
  channel_revision,channel_token_sha256,expires_at,grant_activated_at,sync_token)
 VALUES(channel,owner,connection,'resource',hash,hash,now()+interval '1 hour',now(),'baseline');
 IF reality_internal.calendar_evidence_delivery_v1('read',channel,'{}') IS NOT NULL THEN RAISE EXCEPTION 'missing grant accepted'; END IF;
 INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at)
 VALUES(owner,true,now(),now()+interval '1 hour');

 INSERT INTO reality_internal.isolate_external_universe_delivery_v1(capability_sha256,owner_id,channel_id,channel_revision,expires_at)
 VALUES('sha256:'||encode(sha256(convert_to(capability,'UTF8')),'hex'),owner,channel,hash,now()+interval '30 minutes');
 IF has_function_privilege('authenticated','public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb)','EXECUTE')
  OR has_table_privilege('service_role','reality_internal.isolate_external_universe_delivery_v1','SELECT')
  OR NOT has_function_privilege('service_role','public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb)','EXECUTE')
  OR public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'calendar','read','{}')->>'status'
      IS DISTINCT FROM 'CURRENT_OWNER_CALENDAR_WATCH'
  OR public.reality_isolate_external_universe_delivery_v1(repeat('a',64),owner,channel,'calendar','read','{}') IS NOT NULL
  OR public.reality_isolate_external_universe_delivery_v1(capability,connection,channel,'calendar','read','{}') IS NOT NULL
  OR public.reality_isolate_external_universe_delivery_v1(capability,owner,connection,'calendar','read','{}') IS NOT NULL
  OR public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'calendar','register','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'isolated delivery binding failed its least-authority checks'; END IF;

 UPDATE reality_internal.isolate_external_universe_delivery_v1 SET expires_at=now()-interval '1 second';
 IF public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'calendar','read','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'expired isolate capability was reused'; END IF;
 UPDATE reality_internal.isolate_external_universe_delivery_v1
  SET expires_at=now()+interval '30 minutes',channel_revision=other;
 IF public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'calendar','read','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'wrong watch revision was admitted'; END IF;
 UPDATE reality_internal.isolate_external_universe_delivery_v1 SET channel_revision=hash;
 wake:=jsonb_build_object('kind','GOOGLE_CALENDAR_EVIDENCE_WAKE','owner_id',owner,'connection_id',connection,
  'channel_id',channel,'resource_id','resource','message_number','12345678901234567890','channel_revision',hash,'wake_sha256',hash);
 wake2:=wake||jsonb_build_object('message_number','12','wake_sha256',other);
 IF (reality_internal.calendar_evidence_delivery_v1('enqueue',channel,wake||'{"resource_id":"wrong"}')->>'status') IS NOT NULL
 THEN RAISE EXCEPTION 'wrong watch accepted'; END IF;
 IF reality_internal.calendar_evidence_delivery_v1('enqueue',channel,wake)->>'status' IS DISTINCT FROM 'CALENDAR_WAKE_RECORDED'
  OR reality_internal.calendar_evidence_delivery_v1('enqueue',channel,wake)->>'status' IS DISTINCT FROM 'CALENDAR_WAKE_ALREADY_RECORDED'
  OR reality_internal.calendar_evidence_delivery_v1('enqueue',channel,wake2)->>'status' IS DISTINCT FROM 'CALENDAR_WAKE_RECORDED'
 THEN RAISE EXCEPTION 'wake redelivery'; END IF;
 lease:=reality_internal.calendar_evidence_delivery_v1('lease',channel,wake);
 IF lease->>'status' IS DISTINCT FROM 'CALENDAR_EVIDENCE_PAGE_LEASED' OR lease->>'sync_token' IS DISTINCT FROM 'baseline'
  OR reality_internal.calendar_evidence_delivery_v1('lease',channel,wake2)->>'status' IS DISTINCT FROM 'CALENDAR_EVIDENCE_LEASE_BUSY'
 THEN RAISE EXCEPTION 'competing cursor'; END IF;
 act:=wake||jsonb_build_object('claim_id',lease->>'claim_id','cursor_basis_sha256',lease->>'cursor_basis_sha256');
 IF reality_internal.calendar_evidence_delivery_v1('access',channel,act)->>'status' IS DISTINCT FROM 'CALENDAR_PAGE_READ_FENCE_CURRENT'
  OR reality_internal.calendar_evidence_delivery_v1('access',channel,act||jsonb_build_object('cursor_basis_sha256',other)) IS NOT NULL
 THEN RAISE EXCEPTION 'provider read fence'; END IF;
 obs:=jsonb_build_object('owner_id',owner,'source_ref','provider:google-calendar:5669756c98eb25a55ac642819687ae449f01e08d08b71390f84ca239716638f3',
  'private_provider_event_id','business_event-1',
  'provider_revision_sha256',hash,'known_at',now(),'effective_at',NULL,'observation','{"event_status":"confirmed"}');
 pag:=act||jsonb_build_object('previous_page_token',NULL,'next_page_token','page-two','next_sync_token',NULL);
 BEGIN
  PERFORM reality_internal.calendar_evidence_delivery_v1('commit',channel,pag||jsonb_build_object('observations',
   jsonb_build_array(obs,obs||'{"owner_id":"20000000-0000-0000-0000-000000000001"}')));
  RAISE EXCEPTION 'invalid page did not throw';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'CALENDAR_OBSERVATION_REJECTED' THEN RAISE; END IF;
 END;
 BEGIN
  PERFORM reality_internal.calendar_evidence_delivery_v1('commit',channel,pag||jsonb_build_object('observations',
   jsonb_build_array(obs,obs||'{"private_provider_event_id":"another_event"}')));
  RAISE EXCEPTION 'incorrect exact locator accepted';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'CALENDAR_EXACT_LOCATOR_REJECTED' THEN RAISE; END IF;
 END;
 IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1)
  OR EXISTS(SELECT 1 FROM reality_internal.calendar_evidence_watch_v1 WHERE page_token IS NOT NULL)
 THEN RAISE EXCEPTION 'partial commit'; END IF;
 result:=reality_internal.calendar_evidence_delivery_v1('commit',channel,pag||jsonb_build_object('observations',jsonb_build_array(obs)));
 IF result->>'status' IS DISTINCT FROM 'CALENDAR_EVIDENCE_PAGE_COMMITTED'
  OR result->>'more_pages_queued' IS DISTINCT FROM 'true' OR jsonb_array_length(result->'deliveries') IS DISTINCT FROM 1
  OR reality_internal.calendar_evidence_delivery_v1('commit',channel,pag||'{"observations":[]}') IS NOT NULL
 THEN RAISE EXCEPTION 'first page'; END IF;
 delivery:=result->'deliveries'->0;
 IF delivery ? 'private_provider_event_id' OR NOT EXISTS (
  SELECT 1 FROM reality_internal.external_business_observation_outbox_v1
  WHERE event_id=(delivery->>'event_id')::uuid AND private_provider_event_id='business_event-1')
 THEN RAISE EXCEPTION 'exact locator not confined to the private row'; END IF;
 IF reality_internal.calendar_evidence_delivery_v1('dispatch',channel,wake)->'deliveries' IS DISTINCT FROM
    jsonb_build_array(delivery)
  OR reality_internal.calendar_evidence_delivery_v1('dispatch',channel,wake2)->'deliveries' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'durable delivery not scoped to exact wake'; END IF;
 lease:=reality_internal.calendar_evidence_delivery_v1('lease',channel,wake);
 act:=wake||jsonb_build_object('claim_id',lease->>'claim_id','cursor_basis_sha256',lease->>'cursor_basis_sha256',
  'previous_page_token','page-two','next_sync_token','final','observations',jsonb_build_array(obs));
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=false WHERE owner_id=owner;
 IF reality_internal.calendar_evidence_delivery_v1('commit',channel,act) IS NOT NULL
  OR reality_internal.calendar_evidence_delivery_v1('access',channel,act) IS NOT NULL
 THEN RAISE EXCEPTION 'revocation bypass'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=true WHERE owner_id=owner;
 result:=reality_internal.calendar_evidence_delivery_v1('commit',channel,act);
 IF result->>'more_pages_queued' IS DISTINCT FROM 'false' OR jsonb_array_length(result->'deliveries') IS DISTINCT FROM 0
  OR reality_internal.calendar_evidence_delivery_v1('lease',channel,wake)->>'status' IS DISTINCT FROM 'CALENDAR_EVIDENCE_PAGE_ALREADY_COMMITTED'
  OR reality_internal.calendar_evidence_delivery_v1('lease',channel,wake2)->>'sync_token' IS DISTINCT FROM 'final'
 THEN RAISE EXCEPTION 'final page not atomic or deduped'; END IF;
 IF reality_internal.calendar_evidence_delivery_v1('dispatch',channel,wake)->'deliveries' IS DISTINCT FROM
    jsonb_build_array(delivery)
  OR reality_internal.calendar_evidence_delivery_v1('ack',channel,wake||jsonb_build_object('event_id',delivery->>'event_id',
     'evidence_receipt_sha256',other)) IS NOT NULL
 THEN RAISE EXCEPTION 'lost reply discarded outbox or accepted an invalid ack'; END IF;
 act:=wake||jsonb_build_object('event_id',delivery->>'event_id','evidence_receipt_sha256',delivery->>'evidence_receipt_sha256');
 IF reality_internal.calendar_evidence_delivery_v1('ack',channel,act)->>'status' IS DISTINCT FROM 'CALENDAR_DURABLE_OBSERVATION_ACKNOWLEDGED'
  OR reality_internal.calendar_evidence_delivery_v1('ack',channel,act)->>'status' IS DISTINCT FROM 'CALENDAR_DURABLE_OBSERVATION_ACKNOWLEDGED'
  OR reality_internal.calendar_evidence_delivery_v1('dispatch',channel,wake)->'deliveries' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'outbox acknowledgement was not durable and repeatable'; END IF;
 IF reality_internal.external_universe_inquiry_v1('claim',delivery||jsonb_build_object('evidence_receipt_sha256',other)) IS NOT NULL
 THEN RAISE EXCEPTION 'mismatched model evidence was admitted'; END IF;
 IF public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'universe','claim',
     delivery||jsonb_build_object('event_id',connection)) IS NOT NULL
 THEN RAISE EXCEPTION 'foreign observation crossed isolated delivery binding'; END IF;
 inquiry:=public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'universe','claim',delivery);
 IF inquiry->>'status' IS DISTINCT FROM 'UNIVERSE_EVIDENCE_WAKE_LEASED'
  OR reality_internal.external_universe_inquiry_v1('claim',delivery)->>'status' IS DISTINCT FROM 'UNIVERSE_EXTERNAL_INQUIRY_BUSY'
 THEN RAISE EXCEPTION 'concurrent or missing Universe claim'; END IF;
 act:=delivery||jsonb_build_object('claim_id',inquiry->>'claim_id');
 evidence:=reality_internal.external_universe_inquiry_v1('read',act)->'observations';
 IF evidence::text LIKE '%private_provider_event_id%' OR evidence::text LIKE '%business_event-1%'
 THEN RAISE EXCEPTION 'provider locator leaked into Universe evidence'; END IF;
 IF jsonb_array_length(evidence) IS DISTINCT FROM 1 OR evidence->0->>'source_ref' IS DISTINCT FROM delivery->>'source_ref'
  OR evidence->0->>'observation_receipt_sha256' IS DISTINCT FROM delivery->>'evidence_receipt_sha256'
 THEN RAISE EXCEPTION 'source observation not available under lease'; END IF;
 d:='{"mode":"defer","reason":"No further read needed.","next_step":"","evidence_ids":["evidence_1"],"findings":[{"kind":"CONDITIONAL_POSSIBILITY","finding":"The delivery window may change.","reconsider_if":"A revised window is reported.","evidence_ids":["evidence_1"]}]}';
 act:=act||jsonb_build_object('decision_text',d,'basis_sha256',other,'decision_sha256',
  'sha256:'||encode(sha256(convert_to(d,'UTF8')),'hex'));
 BEGIN
  INSERT INTO reality_internal.external_business_observation_outbox_v1
    (intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
     evidence_receipt_sha256,known_at,observation)
  VALUES(hash,'google-calendar',owner,delivery->>'source_ref',other,other,now()+interval '1 second','newer evidence');
  IF reality_internal.external_universe_inquiry_v1('record',act) IS DISTINCT FROM
    (delivery||'{"read_only":true,"execution_authorized":false,"installation_authorized":false,"external_actions_authorized":false,"production_changed":false,"status":"UNIVERSE_EXTERNAL_OBSERVATION_SUPERSEDED"}')
  THEN RAISE EXCEPTION 'stale inquiry recorded'; END IF;
  RAISE EXCEPTION 'synthetic rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic rollback' THEN RAISE; END IF;
 END;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=false WHERE owner_id=owner;
 IF public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'universe','record',act) IS NOT NULL
 THEN RAISE EXCEPTION 'inquiry recorded after revocation'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=true WHERE owner_id=owner;
 act:=act||jsonb_build_object('advisory_signal',jsonb_build_object(
  'intake_packet','rsp:'||repeat('a',32),'output_packet','rsp:'||repeat('b',32),
  'intake_transformation','tr:'||repeat('c',32),'output_transformation','tr:'||repeat('d',32),
  'output_sha256','sha256:'||encode(sha256(convert_to(to_json(d)::text,'UTF8')),'hex')));
 inquiry:=reality_internal.external_universe_inquiry_v1('record',act);
 IF inquiry->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
  OR inquiry->>'execution_authorized' IS DISTINCT FROM 'false'
  OR reality_internal.external_universe_inquiry_v1('claim',delivery) IS DISTINCT FROM inquiry
 THEN RAISE EXCEPTION 'advisory not committed or not recoverable'; END IF;
 IF has_function_privilege('authenticated','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE')
  OR has_function_privilege('anon','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE')
  OR (public.reality_read_owner_external_universe_advisories_v1(owner)#>>'{items,0,decision_receipt_sha256}')
     IS DISTINCT FROM inquiry->>'decision_receipt_sha256'
  OR public.reality_read_owner_external_universe_advisories_v1(gen_random_uuid())->'items'<>'[]'::jsonb
 THEN RAISE EXCEPTION 'owner Chat projection lost exact receipt or crossed owner scope'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=false WHERE owner_id=owner;
 IF public.reality_read_owner_external_universe_advisories_v1(owner)->'items'<>'[]'::jsonb
 THEN RAISE EXCEPTION 'owner Chat surfaced advice after grant revocation'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=true WHERE owner_id=owner;
 previous:=inquiry;
 PERFORM pg_catalog.pg_sleep(0.002);
 INSERT INTO reality_internal.external_business_observation_outbox_v1
   (intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,known_at,observation)
 VALUES(hash,'google-calendar',owner,delivery->>'source_ref','sha256:'||repeat('e',64),
    'sha256:'||repeat('f',64),clock_timestamp(),'A revised arrival window.')
 RETURNING event_id INTO next_event;
 result:=delivery||jsonb_build_object('event_id',next_event,'evidence_receipt_sha256','sha256:'||repeat('f',64));
 inquiry:=reality_internal.external_universe_inquiry_v1('claim',result);
 act:=result||jsonb_build_object('claim_id',inquiry->>'claim_id');
 evidence:=reality_internal.external_universe_inquiry_v1('read',act);
 IF jsonb_array_length(evidence->'observations') IS DISTINCT FROM 2
  OR evidence->'prior_findings'->>'decision_receipt_sha256' IS DISTINCT FROM previous->>'decision_receipt_sha256'
  OR evidence->'prior_findings'->>'independently_verified' IS DISTINCT FROM 'false'
  OR evidence->'prior_findings'->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'earlier advisory missing, unscoped, or promoted'; END IF;
 act:=act||jsonb_build_object('decision_text',d,'basis_sha256',other,'decision_sha256',
  'sha256:'||encode(sha256(convert_to(d,'UTF8')),'hex'));
 IF reality_internal.external_universe_inquiry_v1('record',act) IS NOT NULL
  OR reality_internal.external_universe_inquiry_v1('record',act||jsonb_build_object(
         'prior_advisory_receipt_sha256',other)) IS NOT NULL
 THEN RAISE EXCEPTION 'record accepted absent or wrong prior basis'; END IF;
 act:=act||jsonb_build_object('prior_advisory_receipt_sha256',previous->>'decision_receipt_sha256');
 BEGIN
  UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=jsonb_set(receipt,
    '{decision,findings,0,finding}','"Different stored finding."'::jsonb) WHERE event_id=(delivery->>'event_id')::uuid;
  IF reality_internal.external_universe_inquiry_v1('record',act) IS NOT NULL
  THEN RAISE EXCEPTION 'changed prior basis accepted'; END IF;
  RAISE EXCEPTION 'synthetic prior rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic prior rollback' THEN RAISE; END IF;
 END;
 inquiry:=reality_internal.external_universe_inquiry_v1('record',act);
 IF inquiry->>'prior_advisory_receipt_sha256' IS DISTINCT FROM previous->>'decision_receipt_sha256'
  OR reality_internal.external_universe_inquiry_v1('claim',delivery) IS DISTINCT FROM previous
 THEN RAISE EXCEPTION 'reconsideration did not preserve prior receipt'; END IF;
 previous:=inquiry;
 PERFORM pg_catalog.pg_sleep(0.002);
 INSERT INTO reality_internal.external_business_observation_outbox_v1
   (intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,known_at,observation)
 VALUES(hash,'google-calendar',owner,delivery->>'source_ref','sha256:'||repeat('1',64),
    'sha256:'||repeat('2',64),clock_timestamp(),'Third change.')
 RETURNING event_id INTO third_event;
 result:=delivery||jsonb_build_object('event_id',third_event,'evidence_receipt_sha256','sha256:'||repeat('2',64));
 SELECT daily_reserved INTO before_budget FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=owner;
 BEGIN
  UPDATE reality_internal.owner_routine_delegations_v1 SET max_daily_inquiries=before_budget+1 WHERE owner_id=owner;
  inquiry:=reality_internal.external_universe_inquiry_v1('claim',result);
  act:=result||jsonb_build_object('claim_id',inquiry->>'claim_id');
  evidence:=reality_internal.external_universe_inquiry_v1('read',act);
  IF inquiry->>'follow_up_model_reserved' IS DISTINCT FROM 'false'
   OR jsonb_array_length(evidence->'authorized_read_options') IS DISTINCT FROM 0
  THEN RAISE EXCEPTION 'extra model call offered past the daily cap'; END IF;
  RAISE EXCEPTION 'synthetic budget rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic budget rollback' THEN RAISE; END IF;
 END;
 inquiry:=reality_internal.external_universe_inquiry_v1('claim',result);
 act:=result||jsonb_build_object('claim_id',inquiry->>'claim_id');
 evidence:=reality_internal.external_universe_inquiry_v1('read',act);
 option_sha:=evidence->'authorized_read_options'->0->>'basis_sha256';
 IF inquiry->>'follow_up_model_reserved' IS DISTINCT FROM 'true' OR option_sha IS NULL
  OR (SELECT daily_reserved FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=owner)<>before_budget+2
  OR evidence ? 'selected_observation' OR jsonb_array_length(evidence->'observations') IS DISTINCT FROM 2
  OR reality_internal.external_universe_inquiry_v1('read',act||jsonb_build_object(
     'evidence_option_id','read_2','evidence_option_sha256',option_sha)) IS NOT NULL
  OR reality_internal.external_universe_inquiry_v1('read',act||jsonb_build_object(
     'evidence_option_id','read_1','evidence_option_sha256',other)) IS NOT NULL
 THEN RAISE EXCEPTION 'follow-up not single, exact, held back and budgeted'; END IF;
 act:=act||jsonb_build_object('evidence_option_id','read_1','evidence_option_sha256',option_sha);
 evidence:=reality_internal.external_universe_inquiry_v1('read',act);
 IF evidence->'selected_observation'->>'observation_receipt_sha256' IS DISTINCT FROM delivery->>'evidence_receipt_sha256'
  OR reality_internal.external_universe_inquiry_v1('read',act) IS DISTINCT FROM evidence
  OR (SELECT daily_reserved FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=owner)<>before_budget+2
 THEN RAISE EXCEPTION 'selected read is not exact and idempotent'; END IF;
 act:=act||jsonb_build_object('decision_text',d,'basis_sha256',other,
  'prior_advisory_receipt_sha256',previous->>'decision_receipt_sha256','decision_sha256',
  'sha256:'||encode(sha256(convert_to(d,'UTF8')),'hex'));
 IF reality_internal.external_universe_inquiry_v1('record',act-'evidence_option_id'-'evidence_option_sha256') IS NOT NULL
 THEN RAISE EXCEPTION 'record silently dropped the selected evidence'; END IF;
 BEGIN
  UPDATE reality_internal.external_business_observation_outbox_v1 SET observation='Changed prior evidence'
   WHERE event_id=(delivery->>'event_id')::uuid;
  IF reality_internal.external_universe_inquiry_v1('record',act) IS NOT NULL
  THEN RAISE EXCEPTION 'changed selected evidence reached recording'; END IF;
  RAISE EXCEPTION 'synthetic changed read rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic changed read rollback' THEN RAISE; END IF;
 END;
 IF reality_internal.external_universe_inquiry_v1('record',act)->>'status'
    IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
 THEN RAISE EXCEPTION 'scoped follow-up decision did not record'; END IF;
 DELETE FROM reality_internal.external_universe_inquiry_v1 WHERE event_id IN (next_event,third_event);
 DELETE FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=third_event;
 DELETE FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=next_event;
 -- Produce the receipt from separate source evidence, not a seeded verdict.
 target:=(delivery->>'event_id')::uuid;
 proof:=jsonb_build_object('owner_id',owner,'schema','reality-independent-outcome-source-readback-v1',
  'source_system','receiving-register','source_ref','provider:receiving-register:external-77',
  'source_receipt_sha256',other,'target_observation_id',target,
  'target_receipt_sha256',delivery->>'evidence_receipt_sha256',
  'target_claim_sha256','sha256:'||encode(sha256(convert_to(to_json((SELECT observation FROM
    reality_internal.external_business_observation_outbox_v1 WHERE event_id=target))::text,'UTF8')),'hex'),
  'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'outcome_check','CONTRADICTS','read_only',true,'source_read_authorized',true,'execution_authorized',false);
 IF has_function_privilege('service_role','reality_internal.read_external_outcome_verification_target_v1(uuid,uuid,text)','EXECUTE')
  OR has_function_privilege('authenticated','reality_internal.read_external_outcome_verification_target_v1(uuid,uuid,text)','EXECUTE')
  OR reality_internal.read_external_outcome_verification_target_v1(connection,target,proof->>'target_receipt_sha256') IS NOT NULL
  OR reality_internal.read_external_outcome_verification_target_v1(owner,target,other) IS NOT NULL
  OR reality_internal.read_external_outcome_verification_target_v1(owner,target,proof->>'target_receipt_sha256')->>'target_claim_sha256'
      IS DISTINCT FROM proof->>'target_claim_sha256'
 THEN RAISE EXCEPTION 'independent verifier target is not private and exact'; END IF;
 IF has_function_privilege('service_role','reality_internal.record_independent_external_outcome_v1(uuid,uuid,jsonb)','EXECUTE')
  OR has_function_privilege('authenticated','reality_internal.record_independent_external_outcome_v1(uuid,uuid,jsonb)','EXECUTE')
  OR reality_internal.record_independent_external_outcome_v1(owner,target,proof||'{"source_read_authorized":false}') IS NOT NULL
  OR reality_internal.record_independent_external_outcome_v1(connection,target,proof) IS NOT NULL
  OR reality_internal.record_independent_external_outcome_v1(owner,target,proof||'{"outcome_check":"UNKNOWN"}') IS NOT NULL
  OR reality_internal.record_independent_external_outcome_v1(owner,target,proof||'{"target_claim_sha256":"wrong"}') IS NOT NULL
  OR reality_internal.record_independent_external_outcome_v1(owner,target,proof||
      '{"source_system":"google-calendar","source_ref":"provider:google-calendar:another-observation"}') IS NOT NULL
 THEN RAISE EXCEPTION 'unverified source or target reached verifier'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=false WHERE owner_id=owner;
 IF reality_internal.record_independent_external_outcome_v1(owner,target,proof) IS NOT NULL
  OR reality_internal.read_external_outcome_verification_target_v1(owner,target,proof->>'target_receipt_sha256') IS NOT NULL
 THEN RAISE EXCEPTION 'revoked evidence allowance reached verifier'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=true WHERE owner_id=owner;
 produced:=reality_internal.record_independent_external_outcome_v1(owner,target,proof);
 IF produced->>'disposition' IS DISTINCT FROM 'DISPROVEN'
  OR produced->>'source_receipt_sha256' IS DISTINCT FROM other
  OR reality_internal.record_independent_external_outcome_v1(owner,target,proof) IS DISTINCT FROM produced
  OR reality_internal.record_independent_external_outcome_v1(owner,target,proof||'{"outcome_check":"MATCH"}') IS NOT NULL
 THEN RAISE EXCEPTION 'verifier did not issue one exact immutable receipt'; END IF;
 -- The same independent receipt reaches business, deadline, and manual entry.
 INSERT INTO public.reality_chat_messages VALUES(chat,owner,gen_random_uuid(),gen_random_uuid(),
  'user','A revised expectation for the same arrival.',clock_timestamp()-interval '3 minutes');
 head:=reality_internal.ppf_saved_request_deadline_head_v1(owner,chat);
 IF public.reality_read_saved_request_universe_advisories_v1(owner,chat)->'external_experiences'<>'[]'
 THEN RAISE EXCEPTION 'same owner alone exposed business evidence'; END IF;
 DECLARE conv uuid; req uuid; approval uuid:=gen_random_uuid(); link_result jsonb;
  approved_at timestamptz;
 BEGIN
  SELECT conversation_id,request_id INTO conv,req FROM public.reality_chat_messages WHERE id=chat;
  IF public.reality_read_saved_chat_verified_experience_choices_v1(owner,conv,req,chat)
      #>>'{choices,0,target_event_id}' IS DISTINCT FROM target::text
   OR public.reality_read_saved_chat_verified_experience_choices_v1(connection,conv,req,chat) IS NOT NULL
   OR public.reality_read_saved_chat_verified_experience_choices_v1(owner,conv,gen_random_uuid(),chat) IS NOT NULL
   OR has_function_privilege('authenticated',
    'public.reality_read_saved_chat_verified_experience_choices_v1(uuid,uuid,uuid,uuid)','EXECUTE')
  THEN RAISE EXCEPTION 'authenticated owner did not get an exact separate picker'; END IF;
  IF has_function_privilege('authenticated',
    'public.reality_set_saved_chat_verified_experience_scope_v1(uuid,uuid,uuid,uuid,text,uuid,text,text,uuid,text)','EXECUTE')
   OR public.reality_set_saved_chat_verified_experience_scope_v1(connection,conv,req,chat,head,
      target,proof->>'target_receipt_sha256',produced->>'receipt_sha256',approval,'approve') IS NOT NULL
   OR public.reality_set_saved_chat_verified_experience_scope_v1(owner,gen_random_uuid(),req,chat,head,
      target,proof->>'target_receipt_sha256',produced->>'receipt_sha256',approval,'approve') IS NOT NULL
   OR public.reality_set_saved_chat_verified_experience_scope_v1(owner,conv,req,chat,head,
      target,proof->>'target_receipt_sha256',other,approval,'approve') IS NOT NULL
  THEN RAISE EXCEPTION 'nonowner, foreign conversation or wrong verifier proof authorized a Chat link'; END IF;
  link_result:=public.reality_set_saved_chat_verified_experience_scope_v1(owner,conv,req,chat,head,
      target,proof->>'target_receipt_sha256',produced->>'receipt_sha256',approval,'approve');
  IF link_result->>'status' IS DISTINCT FROM 'EXACT_CHAT_VERIFIED_EXPERIENCE_APPROVED'
   OR link_result->>'provider_read_authorized' IS DISTINCT FROM 'false'
   OR link_result->>'execution_authorized' IS DISTINCT FROM 'false'
   OR link_result IS DISTINCT FROM public.reality_set_saved_chat_verified_experience_scope_v1(owner,conv,req,chat,head,
      target,proof->>'target_receipt_sha256',produced->>'receipt_sha256',approval,'approve')
  THEN RAISE EXCEPTION 'exact evidence link was not non-authorizing and idempotent'; END IF;
  IF public.reality_read_saved_chat_verified_experience_choices_v1(owner,conv,req,chat)
      #>>'{choices,0,approval_id}' IS DISTINCT FROM approval::text
  THEN RAISE EXCEPTION 'Chat picker could not independently read back the exact approval'; END IF;
  SELECT z.approved_at INTO approved_at FROM reality_internal.ppf_verified_experience_scope_v1 z
   WHERE z.approval_id=approval;
  IF reality_internal.read_ppf_saved_request_experiences_v1(owner,chat,head,approved_at-interval '1 microsecond')<>'[]'
   THEN RAISE EXCEPTION 'historical inquiry saw a Chat link that was not yet approved'; END IF;
  BEGIN
   IF public.reality_set_saved_chat_verified_experience_scope_v1(owner,conv,req,chat,head,
       target,proof->>'target_receipt_sha256',produced->>'receipt_sha256',approval,'revoke')->>'status'
        IS DISTINCT FROM 'EXACT_CHAT_VERIFIED_EXPERIENCE_REVOKED'
    OR public.reality_set_saved_chat_verified_experience_scope_v1(owner,conv,req,chat,head,
       target,proof->>'target_receipt_sha256',produced->>'receipt_sha256',approval,'approve') IS NOT NULL
    OR public.reality_read_saved_request_universe_advisories_v1(owner,chat)->'external_experiences'<>'[]'
   THEN RAISE EXCEPTION 'revocation was not durable against approval replay'; END IF;
   RAISE EXCEPTION 'synthetic explicit revocation rollback';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM 'synthetic explicit revocation rollback' THEN RAISE; END IF;
  END;
 END;
 manual_window:=public.reality_read_saved_request_universe_advisories_v1(owner,chat)->'external_experiences';
 IF manual_window #>> '{0,verification,verification_id}' IS DISTINCT FROM produced->>'verification_id'
  OR public.reality_read_saved_request_universe_advisories_v1(connection,chat)->'external_experiences'<>'[]'
  OR reality_internal.read_ppf_saved_request_experiences_v1(owner,chat,head,
    (SELECT recorded_at FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=target)
     -interval '1 microsecond')<>'[]'
 THEN RAISE EXCEPTION 'shared receipt unavailable, foreign, or appeared before verification'; END IF;
 expectation:=reality_internal.confirm_ppf_saved_request_deadline_v1(owner,chat,deadline,
  clock_timestamp()-interval '1 minute',head,clock_timestamp()-interval '2 minutes');
 deadline_receipt:=reality_internal.observe_ppf_saved_request_deadline_v1(deadline,
  expectation->>'expectation_receipt_sha256')->>'receipt';
 deadline_ref:='supabase:reality_chat_messages:'||chat;
 UPDATE reality_internal.owner_routine_delegations_v1 SET max_daily_inquiries=daily_reserved+1 WHERE owner_id=owner;
 deadline_claim:=(reality_internal.ppf_saved_request_universe_inquiry_v1('claim',owner,deadline,deadline_ref,
  deadline_receipt,NULL,NULL,NULL)->>'claim_id')::uuid;
 deadline_window:=reality_internal.ppf_saved_request_universe_inquiry_v1('read',owner,deadline,deadline_ref,
  deadline_receipt,deadline_claim,NULL,NULL);
 deadline_basis:=other||'||'||(deadline_window->>'experience_basis_sha256');
 IF deadline_window->'external_experiences' IS DISTINCT FROM manual_window
  OR reality_internal.ppf_saved_request_universe_inquiry_v1('record',owner,deadline,deadline_ref,
   deadline_receipt,deadline_claim,other,d) IS NOT NULL
 THEN RAISE EXCEPTION 'deadline missed shared verified basis or recorded without it'; END IF;
 BEGIN
  UPDATE reality_internal.ppf_verified_experience_scope_v1 SET revoked_at=clock_timestamp() WHERE chat_source_id=chat;
  IF public.reality_read_saved_request_universe_advisories_v1(owner,chat)->'external_experiences'<>'[]'
   OR reality_internal.ppf_saved_request_universe_inquiry_v1('record',owner,deadline,deadline_ref,
    deadline_receipt,deadline_claim,deadline_basis,d) IS NOT NULL
  THEN RAISE EXCEPTION 'revoked cross-entry link still in use'; END IF;
  RAISE EXCEPTION 'synthetic link rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic link rollback' THEN RAISE; END IF;
 END;
 DECLARE conv uuid; req uuid; approval uuid:=gen_random_uuid(); packet jsonb;
  native jsonb; reserved jsonb; option text; after_read jsonb; scoped_basis text;
 BEGIN
  SELECT conversation_id,request_id INTO conv,req FROM public.reality_chat_messages WHERE id=chat;
  UPDATE reality_internal.owner_routine_delegations_v1 SET max_daily_inquiries=daily_reserved+4 WHERE owner_id=owner;
  packet:=jsonb_build_object('kind','TEMPORAL_OBSERVATION','owner_id',owner,'event_id',deadline,
   'source_ref',deadline_ref,'evidence_receipt_sha256',deadline_receipt,'claim_id',deadline_claim);
  IF reality_internal.ppf_saved_work_fresh_read_v1('claim',packet) IS NOT NULL
  THEN RAISE EXCEPTION 'deadline authority leaked into fresh source approval'; END IF;
  IF public.reality_set_saved_work_fresh_approval_v1(owner,conv,req,chat,head,'TEMPORAL_OBSERVATION',deadline,
   target,proof->>'target_receipt_sha256',approval,'approve')->>'status' IS DISTINCT FROM 'EXACT_SAVED_WORK_FRESH_APPROVED'
  THEN RAISE EXCEPTION 'separate deadline fresh-read approval not saved'; END IF;
  native:=reality_internal.ppf_saved_work_fresh_read_v1('claim',packet);
  IF native->>'status' IS DISTINCT FROM 'SAVED_WORK_FRESH_INQUIRY_RESERVED'
   OR native->>'claim_id' IS DISTINCT FROM deadline_claim::text
  THEN RAISE EXCEPTION 'deadline extra reading budget not attached to the same claim'; END IF;
  option:=reality_internal.ppf_saved_work_fresh_read_v1('read',packet)#>>'{authorized_read_options,0,basis_sha256}';
  packet:=packet||jsonb_build_object('evidence_option_id','read_1','evidence_option_sha256',option);
  reserved:=reality_internal.ppf_saved_work_fresh_read_v1('fresh_reserve',packet);
  IF reserved->>'status' IS DISTINCT FROM 'CALENDAR_EXACT_READ_RESERVED'
  THEN RAISE EXCEPTION 'deadline fresh read could not reserve an exact provider record'; END IF;
  packet:=packet||jsonb_build_object('read_id',reserved->>'read_id','connection_id',reserved->>'connection_id',
   'channel_id',reserved->>'channel_id','channel_revision',reserved->>'channel_revision',
   'observation',jsonb_build_object('owner_id',owner,'source_ref',reserved->>'source_ref',
    'provider_revision_sha256',other,'observation','Provider fixture received after the deadline.',
    'known_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')));
  after_read:=reality_internal.ppf_saved_work_fresh_read_v1('fresh_commit',packet);
  IF after_read->>'status' IS DISTINCT FROM 'CALENDAR_EXACT_READ_RECORDED'
  THEN RAISE EXCEPTION 'deadline fresh receipt failed to commit'; END IF;
  IF reality_internal.ppf_saved_request_universe_inquiry_v1('record',owner,deadline,deadline_ref,
   deadline_receipt,deadline_claim,deadline_basis,d) IS NOT NULL
  THEN RAISE EXCEPTION 'deadline omitted the durable receipt basis'; END IF;
  scoped_basis:=concat(deadline_basis,'|',option);
  native:=reality_internal.ppf_saved_request_universe_inquiry_v1('record',owner,deadline,deadline_ref,
   deadline_receipt,deadline_claim,scoped_basis,replace(d,'["evidence_1"]','["evidence_1","evidence_2"]'));
  IF native->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
   OR native->>'fresh_observation_receipt_sha256' IS DISTINCT FROM after_read->>'observation_receipt_sha256'
  THEN RAISE EXCEPTION 'deadline decision did not retain the exact fresh proof'; END IF;
  PERFORM public.reality_set_saved_work_fresh_approval_v1(owner,conv,req,chat,head,'TEMPORAL_OBSERVATION',deadline,
   target,proof->>'target_receipt_sha256',approval,'revoke');
  IF jsonb_array_length(public.reality_read_saved_request_universe_advisories_v1(owner,chat)->'advisories')<>0
  THEN RAISE EXCEPTION 'revoked fresh evidence leaked through deadline advice'; END IF;
  RAISE EXCEPTION 'synthetic deadline allowance rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic deadline allowance rollback' THEN RAISE; END IF;
 END;
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('record',owner,deadline,deadline_ref,
  deadline_receipt,deadline_claim,deadline_basis,replace(d,'["evidence_1"]','["evidence_1","evidence_2"]'))
  ->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
 THEN RAISE EXCEPTION 'shared receipt could not be cited in deadline decision'; END IF;
 IF jsonb_array_length(public.reality_read_saved_request_universe_advisories_v1(owner,chat)->'advisories')<>1
 THEN RAISE EXCEPTION 'manual could not recover the current deadline advice'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET max_daily_inquiries=daily_reserved+2 WHERE owner_id=owner;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(intake_wake_sha256,source_provider,owner_id,
   source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation,private_provider_event_id)
 VALUES(hash,'google-calendar',owner,delivery->>'source_ref','sha256:'||repeat('5',64),'sha256:'||repeat('6',64),
   clock_timestamp(),'New event update.','business_event-1') RETURNING event_id INTO next_event;
 DECLARE conv uuid; req uuid; approval uuid:=gen_random_uuid(); rq jsonb; selected jsonb;
  provider_req jsonb; committed jsonb; choices jsonb; original_text text; exact_receipt text:='sha256:'||repeat('6',64);
 BEGIN
  SELECT conversation_id,request_id,content INTO conv,req,original_text FROM public.reality_chat_messages WHERE id=chat;
  rq:=jsonb_build_object('kind','SAVED_CHAT_INQUIRY','owner_id',owner,'request_id',req,
   'source_ref',deadline_ref,'source_basis_sha256','sha256:'||encode(sha256(convert_to(
    '['||to_json(deadline_ref)::text||','||to_json(original_text)::text||']','UTF8')),'hex'));
  choices:=public.reality_read_saved_work_fresh_choices_v1(owner,conv,req,chat);
  IF choices->>'status' IS DISTINCT FROM 'EXACT_SAVED_WORK_FRESH_CHOICES'
   OR choices->'provider_read_authorized' IS DISTINCT FROM 'false'::jsonb
   OR choices#>>'{entries,0,entry_id}' IS DISTINCT FROM req::text
   OR choices#>>'{entries,0,state}' IS DISTINCT FROM 'AVAILABLE'
   OR NOT EXISTS(SELECT FROM jsonb_array_elements(choices->'targets') n
       WHERE n->>'target_event_id'=next_event::text AND n->>'target_receipt_sha256'=exact_receipt)
   OR choices::text LIKE '%business_event-1%'
   OR has_function_privilege('authenticated','public.reality_read_saved_work_fresh_choices_v1(uuid,uuid,uuid,uuid)','EXECUTE')
   OR public.reality_read_saved_work_fresh_choices_v1(owner,gen_random_uuid(),req,chat) IS NOT NULL
  THEN RAISE EXCEPTION 'picker omitted or exposed an exact eligible record'; END IF;
  IF public.reality_saved_chat_fresh_read_v1('claim',owner,rq) IS NOT NULL
   OR has_function_privilege('authenticated','public.reality_saved_chat_fresh_read_v1(text,uuid,jsonb)','EXECUTE')
   OR public.reality_set_saved_work_fresh_approval_v1(owner,gen_random_uuid(),req,chat,head,
      'SAVED_CHAT_INQUIRY',req,next_event,exact_receipt,approval,'approve') IS NOT NULL
  THEN RAISE EXCEPTION 'a saved turn or learning share granted a fresh read'; END IF;
  IF public.reality_set_saved_work_fresh_approval_v1(owner,conv,req,chat,head,
     'SAVED_CHAT_INQUIRY',req,next_event,exact_receipt,approval,'approve')->>'status'
      IS DISTINCT FROM 'EXACT_SAVED_WORK_FRESH_APPROVED' THEN RAISE EXCEPTION 'exact fresh approval not saved'; END IF;
  rq:=rq||jsonb_build_object('claim_id',public.reality_saved_chat_fresh_read_v1('claim',owner,rq)->>'claim_id');
  selected:=public.reality_saved_chat_fresh_read_v1('read',owner,rq);
  IF selected->>'status' IS DISTINCT FROM 'SAVED_WORK_FRESH_INQUIRY_CURRENT'
    OR selected::text LIKE '%business_event-1%' OR public.reality_saved_chat_fresh_read_v1('claim',owner,rq) IS NOT NULL
  THEN RAISE EXCEPTION 'fresh option was not exact or it leaked the locator'; END IF;
  rq:=rq||jsonb_build_object('evidence_option_id','read_1',
   'evidence_option_sha256',selected#>>'{authorized_read_options,0,basis_sha256}');
  provider_req:=public.reality_saved_chat_fresh_read_v1('fresh_reserve',owner,rq);
  IF provider_req->>'status' IS DISTINCT FROM 'CALENDAR_EXACT_READ_RESERVED'
   OR public.reality_saved_chat_fresh_read_v1('fresh_reserve',owner,rq) IS NOT NULL
  THEN RAISE EXCEPTION 'saved turn fresh read not reserved exactly once'; END IF;
  rq:=rq||jsonb_build_object('read_id',provider_req->>'read_id','connection_id',provider_req->>'connection_id',
   'channel_id',provider_req->>'channel_id','channel_revision',provider_req->>'channel_revision');
  IF public.reality_saved_chat_fresh_read_v1('fresh_access',owner,rq)->>'provider_event_id' IS DISTINCT FROM 'business_event-1'
   OR public.reality_saved_chat_fresh_read_v1('fresh_access',owner,rq||jsonb_build_object('connection_id',owner)) IS NOT NULL
  THEN RAISE EXCEPTION 'exact source locator or fence incorrect'; END IF;
  rq:=rq||jsonb_build_object('observation',jsonb_build_object('owner_id',owner,'source_ref',delivery->>'source_ref',
    'provider_revision_sha256',other,'observation','Authenticated provider fixture.',
    'known_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')));
  committed:=public.reality_saved_chat_fresh_read_v1('fresh_commit',owner,rq);
  IF committed->>'status' IS DISTINCT FROM 'CALENDAR_EXACT_READ_RECORDED'
   OR public.reality_saved_chat_fresh_read_v1('read',owner,rq)#>>'{selected_observation,observation_receipt_sha256}'
      IS DISTINCT FROM committed->>'observation_receipt_sha256'
  THEN RAISE EXCEPTION 'saved turn fresh evidence was not durable'; END IF;
  PERFORM public.reality_set_saved_work_fresh_approval_v1(owner,conv,req,chat,head,
     'SAVED_CHAT_INQUIRY',req,next_event,exact_receipt,approval,'revoke');
  IF public.reality_read_saved_work_fresh_choices_v1(owner,conv,req,chat)#>>'{entries,0,state}'
     IS DISTINCT FROM 'REVOKED'
  THEN RAISE EXCEPTION 'picker could reoffer a revoked read'; END IF;
  IF public.reality_saved_chat_fresh_read_v1('read',owner,rq) IS NOT NULL
   OR public.reality_saved_chat_fresh_read_v1('claim',owner,rq) IS NOT NULL
  THEN RAISE EXCEPTION 'revoked fresh approval was reusable'; END IF;
  RAISE EXCEPTION 'synthetic fresh allowance rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic fresh allowance rollback' THEN RAISE; END IF;
 END;
 result:=delivery||jsonb_build_object('event_id',next_event,'evidence_receipt_sha256','sha256:'||repeat('6',64));
 inquiry:=public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'universe','claim',
   result||'{"fresh_calendar_available":true}');
 act:=result||jsonb_build_object('claim_id',inquiry->>'claim_id');
 evidence:=reality_internal.external_universe_inquiry_v1('read',act);
 option_sha:=evidence->'authorized_read_options'->0->>'basis_sha256';
 IF option_sha IS NULL OR evidence->'external_experiences' IS DISTINCT FROM manual_window
  OR evidence->'external_experiences'->0->'verification'->>'disposition' IS DISTINCT FROM 'DISPROVEN'
  OR evidence::text LIKE '%business_event-1%' OR has_table_privilege('service_role',
   'reality_internal.external_universe_verified_readback_v1','INSERT')
  OR public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'universe','verify',act) IS NOT NULL
 THEN RAISE EXCEPTION 'fresh offer or independent learning missing, exposed, or forgeable'; END IF;
 act:=act||jsonb_build_object('evidence_option_id','read_1','evidence_option_sha256',option_sha);
 IF reality_internal.external_universe_inquiry_v1('read',act)->>'status' IS DISTINCT FROM 'UNIVERSE_FRESH_READ_REQUIRED'
 THEN RAISE EXCEPTION 'fresh option did not require a provider read'; END IF;
 pag:=reality_internal.external_universe_inquiry_v1('fresh_reserve',act);
 IF pag->>'status' IS DISTINCT FROM 'CALENDAR_EXACT_READ_RESERVED'
  OR reality_internal.external_universe_inquiry_v1('fresh_reserve',act) IS NOT NULL
 THEN RAISE EXCEPTION 'read was not exactly reserved once'; END IF;
 pag:=pag||jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION');
 IF reality_internal.external_universe_inquiry_v1('fresh_current',pag)->>'status' IS DISTINCT FROM 'CALENDAR_EXACT_READ_CURRENT'
  OR reality_internal.external_universe_inquiry_v1('fresh_access',pag)->>'provider_event_id' IS DISTINCT FROM 'business_event-1'
 THEN RAISE EXCEPTION 'private reader cannot resolve the exact current locator'; END IF;
 pag:=pag||jsonb_build_object('observation',jsonb_build_object('owner_id',owner,'source_ref',delivery->>'source_ref',
   'provider_revision_sha256','sha256:'||repeat('7',64),'known_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'effective_at',NULL,'observation','Fresh provider result.'));
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=false WHERE owner_id=owner;
 IF reality_internal.external_universe_inquiry_v1('fresh_commit',pag) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked read reached commit'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=true WHERE owner_id=owner;
 lease:=reality_internal.external_universe_inquiry_v1('fresh_commit',pag);
 evidence:=reality_internal.external_universe_inquiry_v1('read',act);
 IF lease->>'status' IS DISTINCT FROM 'CALENDAR_EXACT_READ_RECORDED' OR reality_internal.external_universe_inquiry_v1('fresh_commit',pag) IS NOT NULL
  OR evidence->'selected_observation'->>'observation_receipt_sha256' IS DISTINCT FROM lease->>'observation_receipt_sha256'
  OR evidence->'selected_observation'->>'observation' IS DISTINCT FROM 'Fresh provider result.'
  OR reality_internal.external_universe_inquiry_v1('read',act) IS DISTINCT FROM evidence
 THEN RAISE EXCEPTION 'fresh evidence was not durable or exact'; END IF;
 act:=act||jsonb_build_object('decision_text',d,'basis_sha256',other,
  'prior_advisory_receipt_sha256',evidence->'prior_findings'->>'decision_receipt_sha256',
  'decision_sha256','sha256:'||encode(sha256(convert_to(d,'UTF8')),'hex'));
 BEGIN
  UPDATE reality_internal.external_universe_verified_readback_v1 SET verifier_readback=jsonb_set(verifier_readback,'{standing}','"WITHDRAWN"');
  IF reality_internal.external_universe_inquiry_v1('record',act) IS NOT NULL
   OR public.reality_read_saved_request_universe_advisories_v1(owner,chat)->'external_experiences'<>'[]'
   OR public.reality_read_saved_request_universe_advisories_v1(owner,chat)->'advisories'<>'[]'
   OR reality_internal.record_independent_external_outcome_v1(owner,target,proof) IS NOT NULL
  THEN RAISE EXCEPTION 'withdrawn learning recorded or reinstated'; END IF;
  RAISE EXCEPTION 'synthetic verification rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic verification rollback' THEN RAISE; END IF;
 END;
 IF reality_internal.external_universe_inquiry_v1('record',act)->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
 THEN RAISE EXCEPTION 'fresh read and independent verification did not reach recording together'; END IF;
 DELETE FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=next_event;
 DELETE FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=next_event;
 -- The earlier fixture already leased this wake, so expire only its synthetic lease.
 UPDATE reality_internal.calendar_evidence_wake_v1 SET claim_until=now()-interval '1 second' WHERE wake_sha256=other;
 lease:=reality_internal.calendar_evidence_delivery_v1('lease',channel,wake2);
 act:=wake2||jsonb_build_object('claim_id',lease->>'claim_id','cursor_basis_sha256',lease->>'cursor_basis_sha256');
 IF public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'calendar','cursor_expired',
     act||jsonb_build_object('claim_id',connection)) IS NOT NULL
 THEN RAISE EXCEPTION 'stale claim created a baseline hold'; END IF;
 result:=public.reality_isolate_external_universe_delivery_v1(capability,owner,channel,'calendar','cursor_expired',act);
 IF result->>'status' IS DISTINCT FROM 'CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED'
  OR result->>'baseline_hold_receipt_sha256' IS NULL
  OR reality_internal.calendar_evidence_delivery_v1('lease',channel,wake2)->>'baseline_hold_receipt_sha256'
    IS DISTINCT FROM result->>'baseline_hold_receipt_sha256'
  OR reality_internal.calendar_evidence_delivery_v1('enqueue',channel,wake2)->>'status'
    IS DISTINCT FROM 'CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED'
  OR (SELECT sync_token FROM reality_internal.calendar_evidence_watch_v1 WHERE channel_id=channel) IS DISTINCT FROM 'final'
  OR (SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1)<>1
 THEN RAISE EXCEPTION 'cursor hold was not durable or altered prior evidence'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET activated_at=now()+interval '1 second' WHERE owner_id=owner;
 IF reality_internal.calendar_evidence_delivery_v1('read',channel,'{}') IS NOT NULL
 THEN RAISE EXCEPTION 'new grant silently revived prior watch'; END IF;
END $$;
-- A different source uses the same durable inquiry and verifier path.
-- Direct inserts represent previously authorized intake in this offline test;
-- no Calendar watch or privileged client RPC admits the generic observation.
DO $$
DECLARE
 own uuid:='20000000-0000-0000-0000-000000000001';
 foreign_owner uuid:='20000000-0000-0000-0000-000000000002';
 prior_id uuid:='20000000-0000-0000-0000-000000000003';
 current_id uuid:='20000000-0000-0000-0000-000000000004';
 source_scope uuid:='20000000-0000-0000-0000-000000000005';
 revision text:='sha256:'||repeat('a',64);
 stored_receipt text:='sha256:'||repeat('b',64);
 current_receipt text:='sha256:'||repeat('c',64);
 scoped_ref text;
 observed_source text;
 verifier_source text;
 capability_digest text:='sha256:'||encode(sha256(convert_to(repeat('d',64),'UTF8')),'hex');
 base_time timestamptz:=clock_timestamp();
 notice jsonb; grant_time timestamptz;
 target jsonb; proof jsonb; claim jsonb; verified jsonb; packet jsonb; allowance jsonb;
 successor_id uuid:='20000000-0000-0000-0000-000000000007';
 successor_receipt text:='sha256:'||repeat('e',64);
 advice jsonb; successor jsonb; decision_text text;
 release_token text:=repeat('d',64);
 independent_grant uuid:='20000000-0000-0000-0000-000000000006';
BEGIN
 FOREACH observed_source IN ARRAY ARRAY['reality-release','inventory-receiving'] LOOP
  BEGIN
   scoped_ref:='provider:'||observed_source||':acceptance-fixture';
   verifier_source:=CASE WHEN observed_source='reality-release' THEN 'github-actions' ELSE 'carrier-receipt' END;
 INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at)
 VALUES(own,true,base_time-interval '2 days',base_time+interval '2 days') RETURNING activated_at INTO grant_time;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(
   event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(prior_id,revision,observed_source,own,scoped_ref,stored_receipt,stored_receipt,base_time-interval '1 day',CASE WHEN observed_source='reality-release' THEN 'Release preparation was recorded; test success was expected.' ELSE 'Receiving dock expected pallet 42 to arrive before noon.' END);
 notice:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',own,'event_id',prior_id,
   'source_ref',scoped_ref,'evidence_receipt_sha256',stored_receipt,'fresh_calendar_available',true);
 IF reality_internal.external_universe_inquiry_v1('claim',notice) IS NOT NULL OR
    reality_internal.read_external_outcome_verification_target_v1(own,prior_id,stored_receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'unbound external event entered inquiry or verification'; END IF;

 INSERT INTO reality_internal.external_observation_source_scope_v1(
   event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
 VALUES(prior_id,own,observed_source,scoped_ref,stored_receipt,source_scope,revision,grant_time,base_time+interval '1 day');
 target:=reality_internal.read_external_outcome_verification_target_v1(own,prior_id,stored_receipt);
 IF target->>'target_source_system' IS DISTINCT FROM observed_source OR
    reality_internal.read_external_outcome_verification_target_v1(foreign_owner,prior_id,stored_receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'generic verifier target did not match exact owner and source'; END IF;
 proof:=jsonb_build_object('schema','reality-independent-outcome-source-readback-v1',
   'owner_id',own,'target_observation_id',prior_id,'target_receipt_sha256',stored_receipt,
   'target_claim_sha256',target->>'target_claim_sha256','outcome_check','MATCH','read_only',true,
   'source_read_authorized',true,'execution_authorized',false,'source_system',verifier_source,
   'source_ref','provider:'||verifier_source||':original-fixture','source_receipt_sha256','sha256:'||repeat('d',64),
   'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
 IF reality_internal.record_independent_external_outcome_v1(own,prior_id,
    proof||jsonb_build_object('source_system',observed_source,'source_ref','provider:operations-log:self')) IS NOT NULL
 THEN RAISE EXCEPTION 'same source was accepted as independent'; END IF;
 IF reality_internal.record_external_outcome_under_allowance_v1(own,prior_id,proof,'{}') IS NOT NULL
 THEN RAISE EXCEPTION 'verifier recorded without a real independent allowance'; END IF;
 INSERT INTO reality_internal.external_outcome_source_allowance_v1(
  source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at)
 VALUES(independent_grant,own,prior_id,stored_receipt,target->>'target_claim_sha256',
   verifier_source,'provider:'||verifier_source||':original-fixture',base_time+interval '1 day');
 allowance:=reality_internal.read_exact_external_outcome_allowance_v1(own,prior_id,stored_receipt);
 IF allowance->>'source_grant_id' IS DISTINCT FROM independent_grant::text OR
   reality_internal.read_exact_external_outcome_allowance_v1(own,prior_id,current_receipt) IS NOT NULL OR
   has_function_privilege('service_role','reality_internal.record_external_outcome_under_allowance_v1(uuid,uuid,jsonb,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'independent source allowance leaked or was not exact'; END IF;
 BEGIN
  UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp()
   WHERE source_grant_id=independent_grant;
  IF reality_internal.record_external_outcome_under_allowance_v1(own,prior_id,proof,allowance) IS NOT NULL
  THEN RAISE EXCEPTION 'verification used an allowance revoked after the provider read'; END IF;
  RAISE EXCEPTION 'synthetic outcome source revocation rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic outcome source revocation rollback' THEN RAISE; END IF;
 END;
 IF verifier_source='github-actions' THEN
  DECLARE
   lease_doc jsonb; current_snapshot jsonb; current_offer jsonb; submission jsonb; forecast_request jsonb; advisory_doc jsonb;
   final_doc jsonb; issue_id uuid; current_date_text text;
  BEGIN
   UPDATE reality_internal.external_observation_source_scope_v1 SET forecast_consideration_enabled=true WHERE event_id=prior_id;
   lease_doc:=reality_internal.external_universe_inquiry_v1('claim',notice);
   issue_id:=(lease_doc->>'claim_id')::uuid;
   forecast_request:=notice||jsonb_build_object('claim_id',issue_id);
   current_snapshot:=reality_internal.external_universe_inquiry_v1('read',forecast_request);
   current_offer:=current_snapshot->'forecast_offer';
   IF current_offer->>'evidence_id' IS DISTINCT FROM 'evidence_1' OR current_offer->>'offer_ref' IS NULL
   THEN RAISE EXCEPTION 'a scoped forecast offer did not reach the Universe snapshot'; END IF;
   advisory_doc:=jsonb_build_object('mode','defer','evidence_ids',jsonb_build_array('evidence_1'),'reason','Preserve a useful expectation.',
    'next_step','');
   submission:=jsonb_build_object('offer_ref',current_offer->>'offer_ref','success_probability',.7,
    'expected_from',to_char((clock_timestamp()+interval '10 minutes') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'expected_by',to_char((clock_timestamp()+interval '20 minutes') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'decision_before',to_char((clock_timestamp()+interval '5 minutes') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'decision_value','Leave time to investigate the release delay.',
    'rationale','The pinned prior observation supports a completion forecast.',
    'causal_assumptions',jsonb_build_array('The test environment remains stable.'),
    'reconsider_when',jsonb_build_array('A scoped dependency changes.'));
   forecast_request:=forecast_request||jsonb_build_object(
    'decision_text',advisory_doc::text,'decision_sha256','sha256:'||encode(sha256(convert_to(advisory_doc::text,'UTF8')),'hex'),
    'basis_sha256',stored_receipt,'forecast_proposal',submission);
   IF reality_internal.external_universe_inquiry_v1('record',forecast_request||jsonb_build_object(
    'forecast_proposal',submission||jsonb_build_object('execution_authorized',true))) IS NOT NULL
   THEN RAISE EXCEPTION 'the forecast manufactured authority'; END IF;
   BEGIN
    UPDATE reality_internal.external_observation_source_scope_v1 SET forecast_consideration_enabled=false WHERE event_id=prior_id;
    IF reality_internal.external_universe_inquiry_v1('record',forecast_request) IS NOT NULL
    THEN RAISE EXCEPTION 'withdrawn forecast offer admitted a stale result'; END IF;
    RAISE EXCEPTION 'rollback forecast offer removal';
   EXCEPTION WHEN raise_exception THEN
    IF SQLERRM IS DISTINCT FROM 'rollback forecast offer removal' THEN RAISE; END IF;
   END;
   final_doc:=reality_internal.external_universe_inquiry_v1('record',forecast_request);
   IF final_doc->>'forecast_id' IS DISTINCT FROM issue_id::text
    OR final_doc->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
    OR NOT EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_v1 z WHERE forecast_id=issue_id
       AND target_event_id=prior_id AND success_probability=.7
       AND basis->>'advisory_receipt_sha256'=final_doc->>'decision_receipt_sha256')
    OR reality_internal.external_universe_inquiry_v1('claim',notice) IS DISTINCT FROM final_doc
   THEN RAISE EXCEPTION 'forecast and advisory were not recorded and recovered together'; END IF;
   RAISE EXCEPTION 'rollback Universe forecast admission fixture';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM 'rollback Universe forecast admission fixture' THEN RAISE; END IF;
  END;
 END IF;
 IF verifier_source='github-actions' THEN
  DECLARE
   f1 uuid:=gen_random_uuid(); f2 uuid:=gen_random_uuid(); hindsight uuid:=gen_random_uuid();
   forecast1 jsonb; forecast2 jsonb; late_submission jsonb; first_score jsonb; revised_score jsonb; late_score jsonb;
   effective timestamptz; inspected timestamptz; from_at timestamptz:=clock_timestamp()+interval '10 minutes';
   by_at timestamptz:=clock_timestamp()+interval '20 minutes';
   assumptions jsonb:='{"rationale":"The pinned job is expected to pass.","causal_assumptions":["The test environment remains stable."],"reconsider_when":["The pinned dependency changes."]}'::jsonb;
   outcome jsonb; checked_proof jsonb;
   recheck_grant uuid:=gen_random_uuid(); recheck_allowance uuid:=gen_random_uuid();
   recheck_status jsonb; scored_verdict text;

  BEGIN
   forecast1:=reality_internal.record_ppf_exact_forecast_v1(f1,NULL,own,prior_id,stored_receipt,from_at,by_at,.8,assumptions);
   forecast2:=reality_internal.record_ppf_exact_forecast_v1(f2,f1,own,prior_id,stored_receipt,from_at,by_at,.6,assumptions);
   IF forecast1->>'forecast_id' IS DISTINCT FROM f1::text OR forecast2->>'previous_forecast_id' IS DISTINCT FROM f1::text
    OR has_function_privilege('service_role','reality_internal.record_ppf_exact_forecast_v1(uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,numeric,jsonb)','EXECUTE')
    OR reality_internal.record_ppf_exact_forecast_v1(f1,NULL,own,prior_id,stored_receipt,from_at,by_at,.2,assumptions) IS NOT NULL
    OR reality_internal.record_ppf_exact_forecast_v1(gen_random_uuid(),f1,own,prior_id,stored_receipt,from_at,by_at,.1,assumptions) IS NOT NULL
    OR reality_internal.record_ppf_exact_forecast_v1(gen_random_uuid(),NULL,foreign_owner,prior_id,stored_receipt,from_at,by_at,.6,assumptions) IS NOT NULL
    OR reality_internal.record_ppf_exact_forecast_v1(gen_random_uuid(),f2,own,prior_id,stored_receipt,from_at,by_at,1.1,assumptions) IS NOT NULL
   THEN RAISE EXCEPTION 'forecast revision rewrote history, forked, or crossed scope'; END IF;
   IF EXISTS(SELECT 1 FROM reality_internal.ppf_exact_forecast_evaluation_v1 WHERE forecast_id IN (f1,f2))
   THEN RAISE EXCEPTION 'missing outcome was scored as non-occurrence'; END IF;
   effective:=clock_timestamp();
   late_submission:=reality_internal.record_ppf_exact_forecast_v1(hindsight,f2,own,prior_id,stored_receipt,from_at,by_at,.2,assumptions);
   inspected:=clock_timestamp();
   checked_proof:=proof||jsonb_build_object('outcome_check','CONTRADICTS',
    'actual_event_at',to_char(effective AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'verified_at',to_char(inspected AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
   IF reality_internal.record_external_outcome_under_allowance_v1(own,prior_id,checked_proof||
    jsonb_build_object('actual_event_at',to_char((inspected+interval '1 second') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')),
    allowance) IS NOT NULL THEN RAISE EXCEPTION 'forecast scorer could accept a future completion'; END IF;
   outcome:=reality_internal.record_external_outcome_under_allowance_v1(own,prior_id,checked_proof,allowance);
   SELECT evaluation INTO first_score FROM reality_internal.ppf_exact_forecast_evaluation_v1 WHERE forecast_id=f1;
   SELECT evaluation INTO revised_score FROM reality_internal.ppf_exact_forecast_evaluation_v1 WHERE forecast_id=f2;
   SELECT evaluation INTO late_score FROM reality_internal.ppf_exact_forecast_evaluation_v1 WHERE forecast_id=hindsight;
   IF outcome->>'disposition' IS DISTINCT FROM 'DISPROVEN'
    OR (outcome->>'actual_event_at')::timestamptz IS DISTINCT FROM effective
    OR first_score->>'status' IS DISTINCT FROM 'SCORED'
    OR first_score->>'completion_timing' IS DISTINCT FROM 'EARLY'
    OR (first_score->>'brier_loss')::numeric IS DISTINCT FROM .64
    OR (revised_score->>'brier_loss')::numeric IS DISTINCT FROM .36
    OR (first_score->>'verified_at')::timestamptz IS DISTINCT FROM inspected
    OR (first_score->>'outcome_known_at')::timestamptz<inspected
    OR first_score->'actual_success' IS DISTINCT FROM 'false'::jsonb
    OR first_score->'causal_assumptions_verified' IS DISTINCT FROM 'false'::jsonb
    OR first_score->'non_occurrence_verified' IS DISTINCT FROM 'false'::jsonb
    OR first_score->'learning_established' IS DISTINCT FROM 'false'::jsonb
    OR late_submission->>'forecast_id' IS DISTINCT FROM hindsight::text
    OR late_score->>'status' IS DISTINCT FROM 'ISSUED_AFTER_OR_AT_EVENT'
    OR late_score->>'brier_loss' IS NOT NULL
    OR reality_internal.record_external_outcome_under_allowance_v1(own,prior_id,checked_proof,allowance) IS DISTINCT FROM outcome
    OR (SELECT count(*) FROM reality_internal.ppf_exact_forecast_evaluation_v1 WHERE forecast_id IN (f1,f2,hindsight))<>3
    OR reality_internal.record_ppf_exact_forecast_v1(gen_random_uuid(),hindsight,own,prior_id,stored_receipt,from_at,by_at,.1,assumptions) IS NOT NULL
   THEN RAISE EXCEPTION 'predictive accountability lost uncertain timing, hindsight, the earlier forecast, or the exact receipt'; END IF;
   IF (reality_internal.read_ppf_recheck_forecast_context_v1(own,prior_id,outcome->>'receipt_sha256',
       clock_timestamp())->>'success_probability')::numeric IS DISTINCT FROM .6
    OR reality_internal.read_ppf_recheck_forecast_context_v1(own,prior_id,outcome->>'receipt_sha256',effective) IS NOT NULL
    OR reality_internal.read_ppf_recheck_forecast_context_v1(foreign_owner,prior_id,outcome->>'receipt_sha256',clock_timestamp()) IS NOT NULL
   THEN RAISE EXCEPTION 'forecast review received hindsight, foreign knowledge, or an ineligible revision'; END IF;
   IF reality_internal.read_current_ppf_forecast_evaluation_v1(own,f1)->'evaluation' IS DISTINCT FROM first_score
    OR reality_internal.read_current_ppf_forecast_evaluation_v1(foreign_owner,f1) IS NOT NULL
   THEN RAISE EXCEPTION 'forecast evaluation leaked or was unavailable in its current scope'; END IF;
   IF (reality_internal.read_ppf_forecast_experience_v1(own,prior_id,outcome->>'receipt_sha256',
     clock_timestamp())->>'success_probability')::numeric IS DISTINCT FROM .6
    OR reality_internal.read_ppf_forecast_experience_v1(own,prior_id,outcome->>'receipt_sha256',
     effective) IS NOT NULL
    OR reality_internal.read_ppf_forecast_experience_v1(own,prior_id,outcome->>'receipt_sha256',
     clock_timestamp()) ? 'causal_assumptions'
    OR reality_internal.read_ppf_forecast_experience_v1(own,prior_id,outcome->>'receipt_sha256',
     clock_timestamp())->'learning_established' IS DISTINCT FROM 'false'::jsonb
    OR reality_internal.read_ppf_forecast_experience_v1(own,prior_id,outcome->>'receipt_sha256',clock_timestamp())
     IS DISTINCT FROM ((reality_internal.read_ppf_recheck_forecast_context_v1(own,prior_id,outcome->>'receipt_sha256',clock_timestamp())
        -ARRAY['decision_value_hypothesis','decision_before','causal_assumptions'])
       ||'{"current_applicability_verified":false,"learning_established":false}'::jsonb)
   THEN RAISE EXCEPTION 'forecast feedback exposed hindsight or promoted speculation into learning'; END IF;
   scored_verdict:=outcome->>'receipt_sha256';
   INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at)
   VALUES('sha256:'||encode(sha256(convert_to(repeat('f',64),'UTF8')),'hex'),independent_grant,base_time+interval '1 day');
   INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
   VALUES(current_id,revision,observed_source,own,scoped_ref,current_receipt,current_receipt,clock_timestamp(),
    'An independent follow-up observation reports a change in the test environment.');
   INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at,
    release_delivery_capability_sha256)
   VALUES(current_id,own,observed_source,scoped_ref,current_receipt,source_scope,revision,grant_time,base_time+interval '1 day',
    'sha256:'||encode(sha256(convert_to(release_token,'UTF8')),'hex'));
   IF public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,stored_receipt,
      'forecast_recheck_ready',jsonb_build_object('receipt_sha256',scored_verdict)) IS NOT NULL
   THEN RAISE EXCEPTION 'a forecast score opened a judgment allowance'; END IF;
   INSERT INTO reality_internal.external_outcome_source_allowance_v1(
    source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,
    source_ref,expires_at,revalidation_of_receipt_sha256)
   VALUES(recheck_grant,own,prior_id,stored_receipt,target->>'target_claim_sha256',verifier_source,
    'provider:'||verifier_source||':forecast-recheck',base_time+interval '1 day',scored_verdict);
   INSERT INTO reality_internal.external_verifier_recheck_judgment_v1(
    allowance_id,trigger_event_id,verdict_receipt_sha256,check_source_grant_id,expires_at,
    check_cost_units,read_budget_units,check_duration_ms,useful_until)
   VALUES(recheck_allowance,current_id,scored_verdict,recheck_grant,base_time+interval '10 minutes',
    2,3,50,base_time+interval '10 minutes');
   recheck_status:=public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,stored_receipt,
    'forecast_recheck_ready',jsonb_build_object('receipt_sha256',scored_verdict));
   IF recheck_status->>'status' IS DISTINCT FROM 'VERIFIER_FOLLOWUP_READY'
    OR recheck_status#>>'{notice,event_id}' IS DISTINCT FROM current_id::text
    OR recheck_status#>>'{notice,verdict_receipt_sha256}' IS DISTINCT FROM scored_verdict
    OR recheck_status->>'execution_authorized' IS DISTINCT FROM 'false'
    OR public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),foreign_owner,prior_id,stored_receipt,
         'forecast_recheck_ready',jsonb_build_object('receipt_sha256',scored_verdict)) IS NOT NULL
    OR public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,stored_receipt,
         'forecast_recheck_ready',jsonb_build_object('receipt_sha256',current_receipt)) IS NOT NULL
   THEN RAISE EXCEPTION 'forecast feedback failed to identify only the eligible exact recheck: %',recheck_status; END IF;
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET revoked_at=clock_timestamp()
    WHERE allowance_id=recheck_allowance;
   IF public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,stored_receipt,
      'forecast_recheck_ready',jsonb_build_object('receipt_sha256',scored_verdict)) IS NOT NULL
   THEN RAISE EXCEPTION 'revoked forecast recheck was emitted'; END IF;
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET revoked_at=NULL
    WHERE allowance_id=recheck_allowance;
   UPDATE reality_internal.external_universe_verified_readback_v1 SET
    verifier_readback=verifier_readback||'{"standing":"WITHDRAWN"}'::jsonb WHERE target_event_id=prior_id;
   IF public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,stored_receipt,
      'forecast_recheck_ready',jsonb_build_object('receipt_sha256',scored_verdict)) IS NOT NULL
   THEN RAISE EXCEPTION 'withdrawn forecast outcome emitted a wake'; END IF;

   IF reality_internal.read_ppf_forecast_experience_v1(own,prior_id,outcome->>'receipt_sha256',
    clock_timestamp()) IS NOT NULL
    OR reality_internal.read_current_ppf_forecast_evaluation_v1(own,f1) IS NOT NULL
    OR (SELECT evaluation FROM reality_internal.ppf_exact_forecast_evaluation_v1 WHERE forecast_id=f1) IS DISTINCT FROM first_score
   THEN RAISE EXCEPTION 'withdrawn forecast evidence leaked into current use or rewrote history'; END IF;
   RAISE EXCEPTION 'rollback standalone forecast qualification';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM 'rollback standalone forecast qualification' THEN RAISE; END IF;
  END;
 END IF;
 -- The hosted boundary is distinct from Calendar/Universe credentials and
 -- pinned to this active allowance and exact owner/receipt.
 INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at)
 VALUES('sha256:'||encode(sha256(convert_to(repeat('f',64),'UTF8')),'hex'),independent_grant,
  clock_timestamp()+interval '10 minutes');
 IF has_function_privilege('authenticated','public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)','EXECUTE')
  OR public.reality_isolate_external_outcome_verifier_v1(repeat('e',64),own,prior_id,stored_receipt,'target','{}') IS NOT NULL
  OR public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),foreign_owner,prior_id,stored_receipt,'target','{}') IS NOT NULL
  OR public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,current_receipt,'target','{}') IS NOT NULL
  OR public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,stored_receipt,'allowance','{}') IS DISTINCT FROM allowance
 THEN RAISE EXCEPTION 'host verifier binding not exact and service-only'; END IF;
 BEGIN
  UPDATE reality_internal.isolate_external_outcome_verifier_v1 SET revoked_at=clock_timestamp()
   WHERE source_grant_id=independent_grant;
  IF public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,stored_receipt,'record',
    jsonb_build_object('allowance',allowance,'proof',proof)) IS NOT NULL
  THEN RAISE EXCEPTION 'revoked verifier host wrote a receipt'; END IF;
  RAISE EXCEPTION 'synthetic verifier host revocation rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic verifier host revocation rollback' THEN RAISE; END IF;
 END;
 verified:=public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,stored_receipt,'record',
  jsonb_build_object('allowance',allowance,'proof',proof));
 IF verified->>'disposition' IS DISTINCT FROM 'CONFIRMED'
 THEN RAISE EXCEPTION 'generic external outcome not independently recorded'; END IF;
 IF reality_internal.read_external_outcome_verifier_replay_v1(own,prior_id,stored_receipt,allowance)->>'receipt_sha256'
    IS DISTINCT FROM verified->>'receipt_sha256'
  OR reality_internal.read_external_outcome_verifier_replay_v1(own,prior_id,stored_receipt,allowance||
      jsonb_build_object('source_grant_id',gen_random_uuid())) IS NOT NULL
 THEN RAISE EXCEPTION 'verifier replay did not recover the exact authorized receipt'; END IF;
 BEGIN
  UPDATE reality_internal.external_universe_verified_readback_v1
   SET verifier_readback=verifier_readback||'{"standing":"WITHDRAWN"}'::jsonb WHERE target_event_id=prior_id;
  IF reality_internal.read_external_outcome_verifier_replay_v1(own,prior_id,stored_receipt,allowance) IS NOT NULL
  THEN RAISE EXCEPTION 'the withdrawn outcome qualified for replay'; END IF;
  RAISE EXCEPTION 'synthetic terminal-outcome rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic terminal-outcome rollback' THEN RAISE; END IF;
 END;

 INSERT INTO reality_internal.external_business_observation_outbox_v1(
   event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(current_id,revision,observed_source,own,scoped_ref,current_receipt,current_receipt,clock_timestamp(),CASE WHEN observed_source='reality-release' THEN 'A separate release is now expected.' ELSE 'Receiving dock amended the delivery report for pallet 42.' END);
 INSERT INTO reality_internal.external_observation_source_scope_v1(
   event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
 VALUES(current_id,own,observed_source,scoped_ref,current_receipt,source_scope,revision,grant_time,base_time+interval '1 day');
 -- Discovery is driven by the actual scope admission, not by a hand-picked verdict.
 IF (SELECT count(*) FROM reality_internal.external_verifier_recheck_candidate_v1 WHERE trigger_event_id=current_id)<>1
  OR NOT EXISTS(SELECT 1 FROM reality_internal.external_verifier_recheck_candidate_v1
   WHERE trigger_event_id=current_id AND previous_event_id=prior_id AND owner_id=own
    AND new_evidence_receipt_sha256=current_receipt AND verdict_receipt_sha256=verified->>'receipt_sha256'
    AND source_scope_revision=revision AND grant_activated_at=grant_time)
  OR has_table_privilege('service_role','reality_internal.external_verifier_recheck_candidate_v1','SELECT')
  OR has_table_privilege('authenticated','reality_internal.external_verifier_source_challenge_v1','INSERT')
 THEN RAISE EXCEPTION 'admitted observation did not discover only the exact prior candidate'; END IF;
 DECLARE other_event uuid:=gen_random_uuid(); other_receipt text:='sha256:'||repeat('3',64);
 BEGIN
  INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
   VALUES(other_event,revision,observed_source,own,scoped_ref,other_receipt,other_receipt,clock_timestamp(),'Different scope cannot question the old verdict.');
  INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
   VALUES(other_event,own,observed_source,scoped_ref,other_receipt,source_scope,other_receipt,grant_time,base_time+interval '1 day');
  IF EXISTS(SELECT 1 FROM reality_internal.external_verifier_recheck_candidate_v1 WHERE trigger_event_id=other_event)
  THEN RAISE EXCEPTION 'recheck discovery leaked across a changed scope revision'; END IF;
  RAISE EXCEPTION 'synthetic recheck isolation rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic recheck isolation rollback' THEN RAISE; END IF;
 END;

 DECLARE check_grant uuid:=gen_random_uuid(); model_allowance uuid:=gen_random_uuid();
  lease uuid; review jsonb; rec jsonb; reply jsonb; ev jsonb; wake_request jsonb; basis text:=verified->>'receipt_sha256';
 BEGIN
  IF reality_internal.external_verifier_recheck_judgment_v1('claim',own,current_id,basis,NULL,NULL) IS NOT NULL
  THEN RAISE EXCEPTION 'candidate alone acquired a judgment lease'; END IF;
  INSERT INTO reality_internal.external_outcome_source_allowance_v1(
    source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,
    source_ref,expires_at,revalidation_of_receipt_sha256)
   VALUES(check_grant,own,prior_id,stored_receipt,target->>'target_claim_sha256',verifier_source,
    'provider:'||verifier_source||':judgment-fixture',base_time+interval '1 day',basis);
  INSERT INTO reality_internal.external_verifier_recheck_judgment_v1(
    allowance_id,trigger_event_id,verdict_receipt_sha256,check_source_grant_id,expires_at,
    check_cost_units,read_budget_units,check_duration_ms,useful_until)
   VALUES(model_allowance,current_id,basis,check_grant,base_time+interval '10 minutes',
    2,3,50,base_time+interval '10 minutes');
  IF reality_internal.external_verifier_recheck_judgment_v1('claim',foreign_owner,current_id,basis,NULL,NULL) IS NOT NULL
   OR has_function_privilege('service_role','reality_internal.external_verifier_recheck_judgment_v1(text,uuid,uuid,text,uuid,jsonb)','EXECUTE')
  THEN RAISE EXCEPTION 'a foreign owner or untrusted client could acquire the judgment'; END IF;

  ev:=notice||jsonb_build_object('event_id',current_id,'evidence_receipt_sha256',current_receipt);
  wake_request:=(ev-'fresh_calendar_available')||jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','verdict_receipt_sha256',basis);
  IF public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_ready',ev) IS NOT NULL
  THEN RAISE EXCEPTION 'unattested event was allowed to publish rechecks'; END IF;
  UPDATE reality_internal.external_observation_source_scope_v1
    SET release_delivery_capability_sha256=CASE WHEN observed_source='reality-release' THEN capability_digest END,
     business_delivery_capability_sha256=CASE WHEN observed_source='inventory-receiving' THEN capability_digest END WHERE event_id=current_id;
  IF public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_ready',ev)->'verdict_receipts'
     IS DISTINCT FROM jsonb_build_array(basis)
   OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_claim',
      wake_request||jsonb_build_object('verdict_receipt_sha256',current_receipt)) IS NOT NULL
   OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'claim',wake_request) IS NOT NULL
   OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_claim',
      wake_request||jsonb_build_object('owner_id',foreign_owner)) IS NOT NULL
  THEN RAISE EXCEPTION 'automatic readback lost candidate scope or admitted the wrong notice'; END IF;
  DECLARE mech uuid:=gen_random_uuid(); mech_grant uuid:=gen_random_uuid();
   mech_receipt text:='sha256:'||repeat('6',64); mech_source_receipt text:='sha256:'||repeat('7',64);
   mech_ref text:='provider:'||verifier_source||':scoped-method';
   child_event uuid:=gen_random_uuid(); child_allowance uuid:=gen_random_uuid(); child_grant uuid:=gen_random_uuid();
   child_receipt text:='sha256:'||repeat('9',64); child_token text:=repeat('a',64);
   child_ref text:='provider:'||verifier_source||':method-followup'; child_wake jsonb; child_packet jsonb; child_lease text;
   mech_token text:=repeat('b',64);
   review_lease text; mech_target jsonb; mech_review jsonb; mech_rec jsonb; check_notice jsonb;
   me jsonb; grant_packet jsonb; method_proof jsonb; terminal jsonb; original jsonb;
  BEGIN
   INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
   VALUES(mech,revision,observed_source,own,scoped_ref,mech_receipt,mech_receipt,clock_timestamp(),
    'Both recorded decisions applied the same approved calculation method.');
   INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
   VALUES(mech,own,observed_source,scoped_ref,mech_receipt,source_scope,revision,grant_time,base_time+interval '1 day');
   mech_target:=reality_internal.read_external_outcome_verification_target_v1(own,mech,mech_receipt);
   INSERT INTO reality_internal.external_outcome_source_allowance_v1(
    source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at)
   VALUES(mech_grant,own,mech,mech_receipt,mech_target->>'target_claim_sha256',verifier_source,mech_ref,base_time+interval '1 day');
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET
    check_source_grant_id=mech_grant,mechanism_check_kind='METHOD' WHERE allowance_id=model_allowance;
   INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at)
   VALUES('sha256:'||encode(sha256(convert_to(mech_token,'UTF8')),'hex'),mech_grant,base_time+interval '10 minutes');
   IF public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_ready',ev)->'verdict_receipts'
      IS DISTINCT FROM jsonb_build_array(basis)
    OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_check_ready',wake_request) IS NOT NULL
   THEN RAISE EXCEPTION 'a mechanism check was missing or commissioned before a recommendation'; END IF;
   review_lease:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_claim',wake_request)->>'lease_id';
   mech_review:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_read',
    wake_request||jsonb_build_object('lease_id',review_lease));
   IF coalesce(mech_review#>>'{checks,0,description}','') NOT LIKE '%Both recorded decisions applied%'
   THEN RAISE EXCEPTION 'the offered check did not disclose the exact mechanism claim'; END IF;
   mech_rec:=jsonb_build_object('status','RECHECK_RECOMMENDED','verdict_ref',basis,'check_ref',mech_review#>>'{checks,0,ref}',
    'signal_refs',jsonb_build_array(current_receipt),'dependency_refs','[]'::jsonb,'why_now','Check the method before relying on the result.',
    'resolving_evidence','Compare the actual calculation logs.','execution_authorized',false,'external_read_authorized',false,
    'verdict_changed',false,'learning_established',false,
    'dependency_hypothesis',jsonb_build_object('kind','METHOD','verdict_ref',basis,
     'signal_refs',jsonb_build_array(current_receipt),'suspected_dependency','Both records may share a calculation method.',
     'competing_explanation','Each system may use a different method.',
     'distinguishing_evidence','Compare calculations rather than the answers.','standing','UNVERIFIED_HYPOTHESIS'));
   IF public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_record',
       wake_request||jsonb_build_object('lease_id',review_lease,'result',mech_rec-'dependency_hypothesis')) IS NOT NULL
   THEN RAISE EXCEPTION 'a recommendation without a matching hypothesis commissioned mechanism evidence'; END IF;
   check_notice:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_record',
       wake_request||jsonb_build_object('lease_id',review_lease,'result',mech_rec));
   IF check_notice->>'status' IS DISTINCT FROM 'JUDGMENT_RECORDED'
   THEN RAISE EXCEPTION 'the scoped mechanism recommendation was not saved'; END IF;
   check_notice:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_check_ready',wake_request);
   IF check_notice#>>'{notice,target_observation_id}' IS DISTINCT FROM mech::text
    OR check_notice#>>'{notice,target_receipt_sha256}' IS DISTINCT FROM mech_receipt
   THEN RAISE EXCEPTION 'Auto Trigger did not receive the mechanism target'; END IF;
   me:=jsonb_build_object('trigger_event_id',current_id,'verdict_receipt_sha256',basis);
   IF public.reality_isolate_external_outcome_verifier_v1(mech_token,own,prior_id,stored_receipt,'adaptive_admit',me) IS NOT NULL
    OR public.reality_isolate_external_outcome_verifier_v1(mech_token,own,mech,mech_receipt,'allowance','{}') IS NOT NULL
   THEN RAISE EXCEPTION 'mechanism binding permitted the wrong target or an ordinary read'; END IF;
   terminal:=public.reality_isolate_external_outcome_verifier_v1(mech_token,own,mech,mech_receipt,'adaptive_admit',me);
   IF terminal->>'status' IS DISTINCT FROM 'ADAPTIVE_CHECK_LEASED'
    OR public.reality_isolate_external_outcome_verifier_v1(mech_token,own,mech,mech_receipt,'adaptive_admit',me) IS NOT NULL
   THEN RAISE EXCEPTION 'one mechanism read failed to lease or leased twice'; END IF;
   me:=me||jsonb_build_object('check_lease_id',terminal->>'check_lease_id');
   grant_packet:=public.reality_isolate_external_outcome_verifier_v1(mech_token,own,mech,mech_receipt,'adaptive_allowance',
    me||jsonb_build_object('operation','{}'::jsonb));
   IF grant_packet->>'source_grant_id' IS DISTINCT FROM mech_grant::text
   THEN RAISE EXCEPTION 'mechanism did not receive its exact provider allowance'; END IF;
   method_proof:=proof||jsonb_build_object('target_observation_id',mech,'target_receipt_sha256',mech_receipt,
    'target_claim_sha256',mech_target->>'target_claim_sha256','source_ref',mech_ref,'source_receipt_sha256',mech_source_receipt,
    'outcome_check','CONTRADICTS','verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
   BEGIN
    UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp() WHERE source_grant_id=mech_grant;
    IF public.reality_isolate_external_outcome_verifier_v1(mech_token,own,mech,mech_receipt,'adaptive_record',
      me||jsonb_build_object('operation',jsonb_build_object('proof',method_proof,'allowance',grant_packet))) IS NOT NULL
    THEN RAISE EXCEPTION 'revoked mechanism authority wrote a result'; END IF;
    RAISE EXCEPTION 'rollback mechanism revocation';
   EXCEPTION WHEN raise_exception THEN
    IF SQLERRM IS DISTINCT FROM 'rollback mechanism revocation' THEN RAISE; END IF;
   END;
   INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
   VALUES(child_event,revision,observed_source,own,scoped_ref,child_receipt,child_receipt,clock_timestamp(),
    'Reconsider after the mechanism check.');
   INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at,
    release_delivery_capability_sha256,business_delivery_capability_sha256)
   VALUES(child_event,own,observed_source,scoped_ref,child_receipt,source_scope,revision,grant_time,base_time+interval '1 day',
    CASE WHEN observed_source='reality-release' THEN 'sha256:'||encode(sha256(convert_to(child_token,'UTF8')),'hex') END,
    CASE WHEN observed_source='inventory-receiving' THEN 'sha256:'||encode(sha256(convert_to(child_token,'UTF8')),'hex') END);
   INSERT INTO reality_internal.external_outcome_source_allowance_v1(
    source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at,
    revalidation_of_receipt_sha256)
   VALUES(child_grant,own,prior_id,stored_receipt,target->>'target_claim_sha256',verifier_source,child_ref,base_time+interval '1 day',basis);
   INSERT INTO reality_internal.external_verifier_recheck_judgment_v1(
    allowance_id,trigger_event_id,verdict_receipt_sha256,check_source_grant_id,expires_at,check_cost_units,read_budget_units,
    check_duration_ms,useful_until,previous_check_allowance_id)
   VALUES(child_allowance,child_event,basis,child_grant,base_time+interval '10 minutes',1,1,1,base_time+interval '10 minutes',model_allowance);
   terminal:=public.reality_isolate_external_outcome_verifier_v1(mech_token,own,mech,mech_receipt,'adaptive_record',
    me||jsonb_build_object('operation',jsonb_build_object('proof',method_proof,'allowance',grant_packet)));
   SELECT verifier_readback INTO original FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=prior_id;
   IF terminal#>>'{result,source_assessment_reason}' IS DISTINCT FROM 'DEPENDENCY_CLAIM_CHECKED'
    OR original IS DISTINCT FROM verified
    OR (SELECT verifier_readback->>'disposition' FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=mech)
        IS DISTINCT FROM 'DISPROVEN'
    OR public.reality_isolate_external_outcome_verifier_v1(mech_token,own,mech,mech_receipt,'adaptive_admit',me-'check_lease_id')->'result'
       IS DISTINCT FROM terminal->'result'
   THEN RAISE EXCEPTION 'mechanism result was lost, replayed, or altered the original claim'; END IF;
   child_wake:=public.reality_isolate_external_outcome_verifier_v1(mech_token,own,mech,mech_receipt,'adaptive_followup',
    me-'check_lease_id')->'notice';
   IF child_wake->>'event_id' IS DISTINCT FROM child_event::text
   THEN RAISE EXCEPTION 'a separate mechanism check did not produce the authorized adaptive wake'; END IF;
   child_lease:=public.reality_isolate_exact_release_observation_v1(child_token,revision,'recheck_claim',child_wake)->>'lease_id';
   child_packet:=public.reality_isolate_exact_release_observation_v1(child_token,revision,'recheck_read',
    child_wake||jsonb_build_object('lease_id',child_lease));
   IF child_packet#>>'{signals,1,dependency_evidence,claim_disposition}' IS DISTINCT FROM 'DISPROVEN'
    OR child_packet#>>'{signals,1,dependency_evidence,verdict_ref}' IS DISTINCT FROM terminal#>>'{result,mechanism_verdict_sha256}'
    OR child_packet#>>'{signals,1,prior_hypothesis,standing}' IS DISTINCT FROM 'UNVERIFIED_HYPOTHESIS'
    OR child_packet#>>'{verdict,ref}' IS DISTINCT FROM basis
   THEN RAISE EXCEPTION 'the exact dependency result did not return to the successor judge'; END IF;
   RAISE EXCEPTION 'rollback commissioned mechanism fixture';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM 'rollback commissioned mechanism fixture' THEN RAISE; END IF;
  END;
  lease:=(public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_claim',wake_request)->>'lease_id')::uuid;
  IF lease IS NULL OR reality_internal.external_verifier_recheck_judgment_v1('claim',own,current_id,basis,NULL,NULL) IS NOT NULL
   OR reality_internal.external_verifier_recheck_judgment_v1('read',own,current_id,basis,gen_random_uuid(),NULL) IS NOT NULL
  THEN RAISE EXCEPTION 'one-use claim allowed replay or mismatched lease'; END IF;
  IF public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_ready',ev)->'verdict_receipts'
     IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'claimed verifier work was republished'; END IF;
  review:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_read',
   wake_request||jsonb_build_object('lease_id',lease));
  IF review#>>'{verdict,ref}' IS DISTINCT FROM basis
    OR review#>>'{signals,0,ref}' IS DISTINCT FROM current_receipt
    OR review#>>'{checks,0,ref}' IS NULL
   THEN RAISE EXCEPTION 'durable candidate did not yield its exact judgment packet'; END IF;
  rec:=jsonb_build_object('status','RECHECK_RECOMMENDED','verdict_ref',basis,'check_ref',review#>>'{checks,0,ref}',
   'signal_refs',jsonb_build_array(current_receipt),'dependency_refs','[]'::jsonb,'why_now','The new observation may matter.',
   'resolving_evidence','Independent result for the exact claim.',
   'execution_authorized',false,'external_read_authorized',false,'verdict_changed',false,'learning_established',false,
   'dependency_hypothesis',jsonb_build_object('kind','CAUSAL','verdict_ref',basis,
    'signal_refs',jsonb_build_array(current_receipt),'suspected_dependency','Both reports may rely on the same expectation.',
    'competing_explanation','The reports may reflect separate actual observations.',
    'distinguishing_evidence','Look for the original independent read showing what happened.',
    'standing','UNVERIFIED_HYPOTHESIS'));
  IF reality_internal.external_verifier_recheck_judgment_v1('record',own,current_id,basis,lease,rec||
       jsonb_build_object('dependency_hypothesis',rec->'dependency_hypothesis'||'{"standing":"VERIFIED"}'::jsonb)) IS NOT NULL
   OR reality_internal.external_verifier_recheck_judgment_v1('record',own,current_id,basis,lease,rec||
       jsonb_build_object('dependency_hypothesis',rec->'dependency_hypothesis'||
         jsonb_build_object('signal_refs',jsonb_build_array(stored_receipt)))) IS NOT NULL
   OR reality_internal.external_verifier_recheck_judgment_v1('record',own,current_id,basis,lease,rec||
       jsonb_build_object('dependency_hypothesis',rec->'dependency_hypothesis'||
         '{"execution_authorized":true}'::jsonb)) IS NOT NULL
  THEN RAISE EXCEPTION 'hypothesis fabricated evidence, authority or established knowledge'; END IF;
  IF reality_internal.external_verifier_recheck_judgment_v1('record',own,current_id,basis,lease,rec||
      '{"external_read_authorized":true}'::jsonb) IS NOT NULL
   OR reality_internal.external_verifier_recheck_judgment_v1('record',own,current_id,basis,lease,rec||
      jsonb_build_object('signal_refs',jsonb_build_array(stored_receipt))) IS NOT NULL
  THEN RAISE EXCEPTION 'the judgment changed scope or manufactured permission'; END IF;
  BEGIN
   UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp() WHERE source_grant_id=check_grant;
   IF reality_internal.external_verifier_recheck_judgment_v1('record',own,current_id,basis,lease,rec) IS NOT NULL
   THEN RAISE EXCEPTION 'lost source authority allowed publishing a judgment'; END IF;
   RAISE EXCEPTION 'rollback source revocation during judgment';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM 'rollback source revocation during judgment' THEN RAISE; END IF;
  END;
  BEGIN
   UPDATE reality_internal.external_verifier_recheck_judgment_v1 SET lease_until=clock_timestamp()-interval '1 second'
    WHERE allowance_id=model_allowance;
   IF reality_internal.external_verifier_recheck_judgment_v1('claim',own,current_id,basis,NULL,NULL) IS NOT NULL
    OR reality_internal.external_verifier_recheck_judgment_v1('record',own,current_id,basis,lease,rec) IS NOT NULL
   THEN RAISE EXCEPTION 'expired lease revived the one-use allowance'; END IF;
   RAISE EXCEPTION 'rollback elapsed judgment lease';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM 'rollback elapsed judgment lease' THEN RAISE; END IF;
  END;
  DECLARE marker jsonb:=jsonb_build_object('input_digest',current_receipt,
     'output_digest','sha256:'||encode(sha256(convert_to(rec::text,'UTF8')),'hex'),'output_text',rec::text,
     'input_packet','rsp:'||repeat('a',32),'output_packet','rsp:'||repeat('b',32),'parent_packet','rsp:'||repeat('a',32),
     'semantic_accuracy_verified',false,'execution_authorized',false);
  BEGIN
   IF public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_record',
    wake_request||jsonb_build_object('lease_id',lease,'result',rec||jsonb_build_object('signal_checkpoint',
     marker||jsonb_build_object('output_text','{"status":"VERIFIED"}')))) IS NOT NULL
    OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_record',
     wake_request||jsonb_build_object('lease_id',lease,'result',rec||jsonb_build_object('signal_checkpoint',
     marker||'{"semantic_accuracy_verified":true}'::jsonb))) IS NOT NULL
   THEN RAISE EXCEPTION 'altered output or manufactured truth passed signal checkpoint'; END IF;
   reply:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_record',
     wake_request||jsonb_build_object('lease_id',lease,'result',rec||jsonb_build_object('signal_checkpoint',marker)));
   IF NOT EXISTS(SELECT 1 FROM reality_internal.external_verifier_recheck_judgment_v1 j WHERE j.allowance_id=model_allowance
      AND j.signal_checkpoint->>'output_digest'=marker->>'output_digest'
      AND j.signal_checkpoint->>'ledger_basis_sha256' ~ '^sha256:[0-9a-f]{64}$'
      AND NOT (j.signal_checkpoint?'output_text'))
   THEN RAISE EXCEPTION 'cleaner checkpoint was not stored separately from original evidence'; END IF;
  END;
  IF reply->>'status' IS DISTINCT FROM 'JUDGMENT_RECORDED'
   OR reply->'receipt' IS DISTINCT FROM rec
   OR reality_internal.external_verifier_recheck_judgment_v1('claim',own,current_id,basis,NULL,NULL) IS DISTINCT FROM reply
   OR reality_internal.external_verifier_recheck_judgment_v1('record',own,current_id,basis,lease,rec) IS DISTINCT FROM reply
   OR (SELECT verifier_readback FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=prior_id)
    IS DISTINCT FROM verified
  THEN RAISE EXCEPTION 'judgment lost its durable exact receipt or changed the verdict'; END IF;

  DECLARE a jsonb; check_identity jsonb; exact_allowance jsonb; check_proof jsonb; same jsonb;
   a_token text:=repeat('8',64);
  BEGIN
   a:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_check_ready',wake_request);
   IF a#>>'{notice,target_observation_id}' IS DISTINCT FROM prior_id::text
    OR a#>>'{notice,target_receipt_sha256}' IS DISTINCT FROM stored_receipt
    OR a#>>'{notice,verdict_receipt_sha256}' IS DISTINCT FROM basis
   THEN RAISE EXCEPTION 'judgment did not select the existing exact verifier check'; END IF;
   INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at)
   VALUES('sha256:'||encode(sha256(convert_to(a_token,'UTF8')),'hex'),check_grant,base_time+interval '10 minutes');
   check_identity:=jsonb_build_object('trigger_event_id',current_id,'verdict_receipt_sha256',basis);
   IF public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'allowance','{}') IS NOT NULL
    OR public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_admit',
       check_identity||jsonb_build_object('trigger_event_id',prior_id)) IS NOT NULL
   THEN RAISE EXCEPTION 'ordinary or mismatched delivery bypassed adaptive admission'; END IF;
   a:=public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_admit',check_identity);
   IF a->>'status' IS DISTINCT FROM 'ADAPTIVE_CHECK_LEASED'
    OR public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_admit',check_identity) IS NOT NULL
   THEN RAISE EXCEPTION 'adaptive check was missing or consumed twice'; END IF;
   check_identity:=check_identity||jsonb_build_object('check_lease_id',a->>'check_lease_id');
   exact_allowance:=public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_allowance',
      check_identity||jsonb_build_object('operation','{}'::jsonb));
   IF exact_allowance->>'source_grant_id' IS DISTINCT FROM check_grant::text
    OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'recheck_check_ready',wake_request) IS NOT NULL
   THEN RAISE EXCEPTION 'adaptive allowance differs from the original approved evidence read'; END IF;
   check_proof:=proof||jsonb_build_object('source_ref','provider:'||verifier_source||':judgment-fixture',
      'source_receipt_sha256','sha256:'||repeat('5',64),
      'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
   BEGIN
    UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=current_id;
    IF public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_record',
       check_identity||jsonb_build_object('operation',jsonb_build_object('allowance',exact_allowance,'proof',check_proof))) IS NOT NULL
    THEN RAISE EXCEPTION 'revoked triggering evidence permitted recording the source read'; END IF;
    RAISE EXCEPTION 'rollback adaptive scope revocation';
   EXCEPTION WHEN raise_exception THEN
    IF SQLERRM IS DISTINCT FROM 'rollback adaptive scope revocation' THEN RAISE; END IF;
   END;
   BEGIN
    same:=public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_record',
      check_identity||jsonb_build_object('operation',jsonb_build_object('allowance',exact_allowance,'proof',check_proof)));
    IF same->>'status' IS DISTINCT FROM 'ADAPTIVE_CHECK_SAME_VERDICT'
     OR same#>>'{result,evidence_origin_status}' IS DISTINCT FROM 'INDEPENDENCE_NOT_ESTABLISHED'
     OR EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 WHERE source_grant_id=check_grant)
     OR public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_admit',
        check_identity-'check_lease_id')->'result' IS DISTINCT FROM same->'result'
    THEN RAISE EXCEPTION 'agreement either rewrote the verdict or was not recovered'; END IF;
    DECLARE
     next_event uuid:=gen_random_uuid(); next_allowance uuid:=gen_random_uuid(); next_grant uuid:=gen_random_uuid();
     next_receipt text:='sha256:'||repeat('8',64);
     next_token text:=repeat('1',64); next_host text:=repeat('2',64);
     nw jsonb; n_packet jsonb; n_lease text; n_ready jsonb; n_result jsonb; follow_ref text;
     next_ref text:='provider:'||verifier_source||':followup-fixture';
    BEGIN
     INSERT INTO reality_internal.external_business_observation_outbox_v1(
      event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
     VALUES(next_event,revision,observed_source,own,scoped_ref,next_receipt,next_receipt,clock_timestamp(),
      'A second observation warrants reconsideration only after the first check.');
     INSERT INTO reality_internal.external_observation_source_scope_v1(
      event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at,
      release_delivery_capability_sha256,business_delivery_capability_sha256)
     VALUES(next_event,own,observed_source,scoped_ref,next_receipt,source_scope,revision,grant_time,base_time+interval '1 day',
      CASE WHEN observed_source='reality-release' THEN 'sha256:'||encode(sha256(convert_to(next_token,'UTF8')),'hex') END,
      CASE WHEN observed_source='inventory-receiving' THEN 'sha256:'||encode(sha256(convert_to(next_token,'UTF8')),'hex') END);
     INSERT INTO reality_internal.external_outcome_source_allowance_v1(
      source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,
      source_ref,expires_at,revalidation_of_receipt_sha256)
     VALUES(next_grant,own,prior_id,stored_receipt,target->>'target_claim_sha256',verifier_source,
      next_ref,base_time+interval '1 day',basis);
     INSERT INTO reality_internal.external_verifier_recheck_judgment_v1(
      allowance_id,trigger_event_id,verdict_receipt_sha256,check_source_grant_id,expires_at,check_cost_units,
      read_budget_units,check_duration_ms,useful_until,previous_check_allowance_id)
     SELECT next_allowance,next_event,basis,next_grant,expires_at,1,read_budget_units,1,useful_until,allowance_id
      FROM reality_internal.external_verifier_recheck_judgment_v1 WHERE allowance_id=model_allowance;
     IF public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_followup',
         check_identity-'check_lease_id') IS NOT NULL
     THEN RAISE EXCEPTION 'followup reset the investigation budget'; END IF;
     UPDATE reality_internal.external_verifier_recheck_judgment_v1 n1 SET read_budget_units=
       (SELECT p1.read_budget_units-p1.check_cost_units FROM reality_internal.external_verifier_recheck_judgment_v1 p1
        WHERE p1.allowance_id=model_allowance) WHERE n1.allowance_id=next_allowance;
     nw:=jsonb_build_object('kind','VERIFIER_RECHECK_CANDIDATE','owner_id',own,'event_id',next_event,'source_ref',scoped_ref,
      'evidence_receipt_sha256',next_receipt,'verdict_receipt_sha256',basis);
     n_ready:=public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_followup',
         check_identity-'check_lease_id');
     IF n_ready->'notice' IS DISTINCT FROM nw OR n_ready->>'status' IS DISTINCT FROM 'VERIFIER_FOLLOWUP_READY'
      OR n_ready IS DISTINCT FROM public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,
        'adaptive_followup',check_identity-'check_lease_id') THEN RAISE EXCEPTION 'followup wake was missing or unstable'; END IF;
     IF public.reality_isolate_exact_release_observation_v1(next_token,revision,'recheck_ready',
       nw-'verdict_receipt_sha256'||'{"kind":"EXTERNAL_BUSINESS_OBSERVATION"}'::jsonb)->'verdict_receipts' IS DISTINCT FROM '[]'::jsonb
     THEN RAISE EXCEPTION 'linked followup was also dispatched as ordinary evidence'; END IF;
     UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp() WHERE source_grant_id=check_grant;
     IF public.reality_isolate_exact_release_observation_v1(next_token,revision,'recheck_claim',nw) IS NOT NULL
     THEN RAISE EXCEPTION 'revoked prior evidence revived followup'; END IF;
     UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=NULL WHERE source_grant_id=check_grant;
     DECLARE
      mechanism uuid:=gen_random_uuid(); mechanism_grant uuid:=gen_random_uuid();
      mechanism_receipt text:='sha256:'||repeat('5',64);
      source_receipt text:='sha256:'||repeat('6',64);
      mechanism_ref text:='provider:'||verifier_source||':mechanism-test';
      mechanism_claim text:='Both records used the same effective conversion rule.';
      mechanism_target jsonb; mechanism_proof jsonb; mechanism_verdict jsonb; linked jsonb;
      premises jsonb; known_before_mechanism timestamptz:=clock_timestamp();
      origin_ref text:='sha256:'||repeat('9',64); origin_attestation text:='sha256:'||repeat('a',64);
      recorded_origin_at timestamptz; original_source_receipt text;
     BEGIN
      INSERT INTO reality_internal.external_business_observation_outbox_v1(
       event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
      VALUES(mechanism,revision,observed_source,own,scoped_ref,mechanism_receipt,mechanism_receipt,clock_timestamp(),mechanism_claim);
      INSERT INTO reality_internal.external_observation_source_scope_v1(
       event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
      VALUES(mechanism,own,observed_source,scoped_ref,mechanism_receipt,source_scope,revision,grant_time,base_time+interval '1 day');
      mechanism_target:=reality_internal.read_external_outcome_verification_target_v1(own,mechanism,mechanism_receipt);
      INSERT INTO reality_internal.external_outcome_source_allowance_v1(
       source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at)
      VALUES(mechanism_grant,own,mechanism,mechanism_receipt,mechanism_target->>'target_claim_sha256',
       verifier_source,mechanism_ref,base_time+interval '1 day');
      mechanism_proof:=proof||jsonb_build_object('target_observation_id',mechanism,'target_receipt_sha256',mechanism_receipt,
       'target_claim_sha256',mechanism_target->>'target_claim_sha256','outcome_check','CONTRADICTS','source_ref',mechanism_ref,
       'source_receipt_sha256',source_receipt,'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
      mechanism_verdict:=reality_internal.record_external_outcome_under_allowance_v1(own,mechanism,mechanism_proof,
       reality_internal.read_exact_external_outcome_allowance_v1(own,mechanism,mechanism_receipt));
      IF mechanism_verdict->>'disposition' IS DISTINCT FROM 'DISPROVEN' OR
       has_table_privilege('service_role','reality_internal.external_verifier_dependency_evidence_v1','INSERT')
      THEN RAISE EXCEPTION 'dependency proof was not separately verified'; END IF;
      IF reality_internal.read_verifier_followup_basis_v1(next_allowance)->>'dependency_evidence' IS NOT NULL
      THEN RAISE EXCEPTION 'an unlinked mechanism verdict was reused'; END IF;
      INSERT INTO reality_internal.external_verifier_dependency_evidence_v1(
       successor_allowance_id,hypothesis_sha256,mechanism_event_id,mechanism_verdict_sha256,mechanism_source_grant_id)
      VALUES(next_allowance,'sha256:'||encode(sha256(convert_to((rec->'dependency_hypothesis')::text,'UTF8')),'hex'),
       mechanism,mechanism_verdict->>'receipt_sha256',mechanism_grant);
      linked:=reality_internal.read_verifier_followup_basis_v1(next_allowance)->'dependency_evidence';
      IF linked->>'claim' IS DISTINCT FROM mechanism_claim OR linked->>'claim_disposition' IS DISTINCT FROM 'DISPROVEN'
       OR linked->>'verdict_ref' IS DISTINCT FROM mechanism_verdict->>'receipt_sha256'
       OR linked->>'source_receipt_sha256' IS DISTINCT FROM source_receipt
       OR (SELECT verifier_readback FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=prior_id)
          ->>'receipt_sha256' IS DISTINCT FROM basis
      THEN RAISE EXCEPTION 'the exact mechanism result did not reach reconsideration separately from the original verdict'; END IF;
      premises:=reality_internal.read_ppf_checked_causal_premises_v1(own,prior_id,basis,clock_timestamp());
      IF jsonb_array_length(premises) IS DISTINCT FROM 1
       OR premises#>>'{0,verdict_ref}' IS DISTINCT FROM mechanism_verdict->>'receipt_sha256'
       OR premises#>>'{0,claim}' IS DISTINCT FROM mechanism_claim
       OR premises#>>'{0,claim_disposition}' IS DISTINCT FROM 'DISPROVEN'
       OR premises#>>'{0,scope}' IS DISTINCT FROM 'EXACT_CHECKED_PREMISE_ONLY'
       OR premises#>>'{0,evidence_origin_relationship}' IS DISTINCT FROM 'ORIGIN_RELATION_UNKNOWN'
       OR premises#>'{0,origin_independence_established}' IS DISTINCT FROM 'false'::jsonb
       OR reality_internal.read_ppf_checked_causal_premises_v1(own,prior_id,basis,known_before_mechanism) IS DISTINCT FROM '[]'::jsonb
       OR reality_internal.read_ppf_checked_causal_premises_v1(foreign_owner,prior_id,basis,clock_timestamp()) IS DISTINCT FROM '[]'::jsonb
       OR reality_internal.read_ppf_checked_causal_premises_v1(own,prior_id,stored_receipt,clock_timestamp()) IS DISTINCT FROM '[]'::jsonb
       OR has_function_privilege('service_role','reality_internal.read_ppf_checked_causal_premises_v1(uuid,uuid,text,timestamptz)','EXECUTE')
      THEN RAISE EXCEPTION 'causal premise widened scope, leaked hindsight, or lost its independent result: %',premises; END IF;
      DECLARE mapped jsonb; unlinked jsonb;
      BEGIN
       mapped:=reality_internal.link_ppf_checked_forecast_assumptions_v1(jsonb_build_array(mechanism_claim),premises);
       unlinked:=reality_internal.link_ppf_checked_forecast_assumptions_v1(
        jsonb_build_array('Both teams independently chose the conversion rule.'),mapped);
       IF mapped#>>'{0,original_forecast_assumption_match}' IS DISTINCT FROM 'EXACT_STATEMENT_ONLY'
        OR mapped#>>'{0,claim_disposition}' IS DISTINCT FROM 'DISPROVEN'
        OR ((mapped->0)-'original_forecast_assumption_match') IS DISTINCT FROM (premises->0)
        OR unlinked IS DISTINCT FROM premises
        OR has_function_privilege('service_role','reality_internal.link_ppf_checked_forecast_assumptions_v1(jsonb,jsonb)','EXECUTE')
       THEN RAISE EXCEPTION 'claim matching changed the exact verdict or attached an unsupported assumption'; END IF;
      END;
      SELECT verifier_readback->>'source_receipt_sha256' INTO original_source_receipt
       FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=prior_id;
      recorded_origin_at:=clock_timestamp();
      INSERT INTO reality_internal.external_verifier_evidence_origin_v1(
       owner_id,target_event_id,source_scope_revision,grant_activated_at,evidence_receipt_sha256,
       upstream_receipt_sha256,primary_origin,provenance_attestation_sha256,learned_at)
      VALUES
       (own,prior_id,revision,grant_time,origin_ref,NULL,true,origin_attestation,recorded_origin_at),
       (own,prior_id,revision,grant_time,original_source_receipt,origin_ref,false,origin_attestation,recorded_origin_at),
       (own,mechanism,revision,grant_time,origin_ref,NULL,true,origin_attestation,recorded_origin_at),
       (own,mechanism,revision,grant_time,source_receipt,origin_ref,false,origin_attestation,recorded_origin_at);
      premises:=reality_internal.read_ppf_checked_causal_premises_v1(own,prior_id,basis,clock_timestamp());
      IF premises#>>'{0,evidence_origin_relationship}' IS DISTINCT FROM 'COMMON_RECORDED_ORIGIN'
       OR premises#>'{0,origin_independence_established}' IS DISTINCT FROM 'false'::jsonb
       OR premises#>>'{0,claim_disposition}' IS DISTINCT FROM 'DISPROVEN'
       OR reality_internal.read_ppf_checked_causal_premises_v1(own,prior_id,basis,recorded_origin_at-interval '1 microsecond')
        #>>'{0,evidence_origin_relationship}' IS DISTINCT FROM 'ORIGIN_RELATION_UNKNOWN'
      THEN RAISE EXCEPTION 'causal check mistook an upstream copy for independent corroboration or backdated lineage'; END IF;
      -- An independent correction to the premise reopens only a decision
      -- that received the exact premise, not all decisions on the outcome.
      DECLARE premise_correction_grant uuid:=gen_random_uuid();
       premise_correction jsonb; changed_proof jsonb; exposed jsonb;
       seen_receipts text[]; unchanged_receipts text[];
       expected_wake text:='sha256:'||repeat('b',64);
      BEGIN
       exposed:=jsonb_build_array(jsonb_build_object('verification',jsonb_build_object('receipt_sha256',basis),
        'forecastComparison',jsonb_build_object('independently_checked_causal_premises',premises)));
       seen_receipts:=reality_internal.ppf_inquiry_basis_verifier_receipts_v1(exposed,NULL);
       unchanged_receipts:=reality_internal.ppf_inquiry_basis_verifier_receipts_v1(jsonb_build_array(
         jsonb_build_object('verification',jsonb_build_object('receipt_sha256',basis))),NULL);
       IF NOT seen_receipts @> ARRAY[basis,mechanism_verdict->>'receipt_sha256'] OR cardinality(seen_receipts)<>2
        OR unchanged_receipts IS DISTINCT FROM ARRAY[basis]
        OR has_function_privilege('service_role','reality_internal.ppf_inquiry_basis_verifier_receipts_v1(jsonb,jsonb)','EXECUTE')
       THEN RAISE EXCEPTION 'the sealed experience did not retain exactly its independent verifier dependencies'; END IF;
       INSERT INTO reality_internal.external_universe_inquiry_v1(event_id,claim_id,claim_until,source_scope_id,
        source_scope_revision,grant_activated_at,receipt,basis_verifier_receipts)
       VALUES(current_id,gen_random_uuid(),clock_timestamp(),source_scope,revision,grant_time,
        jsonb_build_object('owner_id',own,'status','UNIVERSE_WAKE_DECISION_RECORDED','decision_receipt_sha256',expected_wake),seen_receipts);
       changed_proof:=mechanism_proof||jsonb_build_object('outcome_check','MATCH','source_ref',
        'provider:'||verifier_source||':separate-mechanism-correction','source_receipt_sha256','sha256:'||repeat('1',64),
        'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
       INSERT INTO reality_internal.external_outcome_source_allowance_v1(source_grant_id,owner_id,target_observation_id,
        target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at,revalidation_of_receipt_sha256)
       VALUES(premise_correction_grant,own,mechanism,mechanism_receipt,mechanism_target->>'target_claim_sha256',
        verifier_source,changed_proof->>'source_ref',base_time+interval '1 day',mechanism_verdict->>'receipt_sha256');
       premise_correction:=reality_internal.append_external_outcome_correction_v1(own,mechanism,premise_correction_grant,changed_proof);
       IF premise_correction->>'status' IS DISTINCT FROM 'INDEPENDENT_VERDICT_CORRECTION_RECORDED'
        OR premise_correction->>'prior_verifier_receipt_sha256' IS DISTINCT FROM mechanism_verdict->>'receipt_sha256'
        OR premise_correction->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
        OR (SELECT saved.proof FROM reality_internal.external_outcome_verdict_correction_v1 saved
             WHERE saved.receipt_sha256=premise_correction->>'receipt_sha256') IS DISTINCT FROM changed_proof
        OR NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verdict_reconsideration_v1 wake
         JOIN reality_internal.external_outcome_verdict_correction_v1 rev ON rev.correction_id=wake.correction_id
         WHERE rev.receipt_sha256=premise_correction->>'receipt_sha256'
          AND wake.decision_event_id=current_id AND wake.decision_receipt_sha256=expected_wake)
        OR reality_internal.read_ppf_checked_causal_premises_v1(own,prior_id,basis,clock_timestamp()) IS DISTINCT FROM '[]'::jsonb
        OR (SELECT verifier_readback->>'receipt_sha256' FROM reality_internal.external_universe_verified_readback_v1
         WHERE target_event_id=prior_id) IS DISTINCT FROM basis
       THEN RAISE EXCEPTION 'verifier correction did not invalidate only the checked premise and wake its dependent decision: %',premise_correction; END IF;
       RAISE EXCEPTION 'rollback causal premise correction fixture';
      EXCEPTION WHEN raise_exception THEN
       IF SQLERRM IS DISTINCT FROM 'rollback causal premise correction fixture' THEN RAISE; END IF;
      END;
      UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp() WHERE source_grant_id=mechanism_grant;
      IF reality_internal.read_verifier_followup_basis_v1(next_allowance)->>'dependency_evidence' IS NOT NULL
       OR reality_internal.read_ppf_checked_causal_premises_v1(own,prior_id,basis,clock_timestamp()) IS DISTINCT FROM '[]'::jsonb
      THEN RAISE EXCEPTION 'revoked mechanism evidence reached the judge'; END IF;
      RAISE EXCEPTION 'rollback separate mechanism result fixture';
     EXCEPTION WHEN raise_exception THEN
      IF SQLERRM IS DISTINCT FROM 'rollback separate mechanism result fixture' THEN RAISE; END IF;
     END;
     n_lease:=public.reality_isolate_exact_release_observation_v1(next_token,revision,'recheck_claim',nw)->>'lease_id';
     n_packet:=public.reality_isolate_exact_release_observation_v1(next_token,revision,'recheck_read',nw||jsonb_build_object('lease_id',n_lease));
     follow_ref:=n_packet#>>'{signals,1,ref}';
     IF follow_ref IS NULL OR n_packet#>>'{signals,1,source_receipt_sha256}' IS DISTINCT FROM check_proof->>'source_receipt_sha256'
      OR n_packet#>'{signals,1,prior_hypothesis}' IS DISTINCT FROM rec->'dependency_hypothesis'
      OR n_packet#>>'{signals,1,prior_hypothesis,standing}' IS DISTINCT FROM 'UNVERIFIED_HYPOTHESIS'
     THEN RAISE EXCEPTION 'durable prior evidence and unverified hypothesis did not reach the same judgment path'; END IF;
     nw:=nw||jsonb_build_object('lease_id',n_lease);
     BEGIN
      n_result:=public.reality_isolate_exact_release_observation_v1(next_token,revision,'recheck_record',nw||jsonb_build_object(
       'result',(rec-ARRAY['check_ref','signal_refs','dependency_refs','resolving_evidence','dependency_hypothesis'])||'{"status":"WAIT"}'::jsonb));
      IF n_result#>>'{receipt,status}' IS DISTINCT FROM 'WAIT' OR
       public.reality_isolate_exact_release_observation_v1(next_token,revision,'recheck_check_ready',nw-'lease_id') IS NOT NULL
      THEN RAISE EXCEPTION 'stopping judgment issued a read'; END IF;
      RAISE EXCEPTION 'rollback wait decision';
     EXCEPTION WHEN raise_exception THEN
      IF SQLERRM IS DISTINCT FROM 'rollback wait decision' THEN RAISE; END IF;
     END;
     n_result:=public.reality_isolate_exact_release_observation_v1(next_token,revision,'recheck_record',nw||jsonb_build_object(
      'result',(rec-'dependency_hypothesis')||jsonb_build_object('check_ref',n_packet#>>'{checks,0,ref}','signal_refs',jsonb_build_array(next_receipt))));
     IF n_result IS NOT NULL THEN RAISE EXCEPTION 'a followup recommendation ignored the preceding result'; END IF;
     n_result:=public.reality_isolate_exact_release_observation_v1(next_token,revision,'recheck_record',nw||jsonb_build_object(
      'result',(rec-'dependency_hypothesis')||jsonb_build_object('check_ref',n_packet#>>'{checks,0,ref}','signal_refs',jsonb_build_array(follow_ref))));
     nw:=jsonb_build_object('trigger_event_id',next_event,'verdict_receipt_sha256',basis);
     INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at)
     VALUES('sha256:'||encode(sha256(convert_to(next_host,'UTF8')),'hex'),next_grant,base_time+interval '10 minutes');
     n_ready:=public.reality_isolate_external_outcome_verifier_v1(next_host,own,prior_id,stored_receipt,'adaptive_admit',nw);
     IF n_result#>>'{receipt,status}' IS DISTINCT FROM 'RECHECK_RECOMMENDED' OR
      public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_admit',nw) IS NOT NULL OR
      n_ready->>'status' IS DISTINCT FROM 'ADAPTIVE_CHECK_LEASED' OR
      public.reality_isolate_external_outcome_verifier_v1(next_host,own,prior_id,stored_receipt,'adaptive_admit',nw) IS NOT NULL
     THEN RAISE EXCEPTION 'second check did not enforce separate single-use authority'; END IF;
     nw:=nw||jsonb_build_object('check_lease_id',n_ready->>'check_lease_id');
     n_packet:=public.reality_isolate_external_outcome_verifier_v1(next_host,own,prior_id,stored_receipt,'adaptive_allowance',
         nw||jsonb_build_object('operation','{}'::jsonb));
     DECLARE
      root text:='sha256:'||repeat('a',64);
      middle text:='sha256:'||repeat('e',64);
      copy_receipt text:='sha256:'||repeat('7',64);
      cycle_a text:='sha256:'||repeat('0',64);
      cycle_b text:='sha256:'||repeat('9',64);
      claim_receipt text:=check_proof->>'source_receipt_sha256';
      attestation text:='sha256:'||repeat('2',64);
      learned timestamptz:=clock_timestamp();
     BEGIN
      INSERT INTO reality_internal.external_verifier_evidence_origin_v1(
       owner_id,target_event_id,source_scope_revision,grant_activated_at,evidence_receipt_sha256,
       upstream_receipt_sha256,primary_origin,provenance_attestation_sha256,learned_at)
      VALUES
       (own,prior_id,revision,grant_time,root,NULL,true,attestation,learned),
       (own,prior_id,revision,grant_time,claim_receipt,root,false,attestation,learned),
       (own,prior_id,revision,grant_time,middle,root,false,attestation,learned),
       (own,prior_id,revision,grant_time,copy_receipt,middle,false,attestation,learned),
       (own,prior_id,revision,grant_time,cycle_a,cycle_b,false,attestation,learned),
       (own,prior_id,revision,grant_time,cycle_b,cycle_a,false,attestation,learned);
      IF has_table_privilege('service_role','reality_internal.external_verifier_evidence_origin_v1','INSERT') OR
        has_function_privilege('authenticated','reality_internal.read_verifier_evidence_origin_v1(uuid,uuid,text,timestamptz,text,timestamptz)','EXECUTE') OR
        reality_internal.read_verifier_evidence_origin_v1(own,prior_id,revision,grant_time,copy_receipt,learned) IS DISTINCT FROM root OR
        reality_internal.read_verifier_evidence_origin_v1(own,prior_id,revision,grant_time,copy_receipt,learned-interval '1 microsecond') IS NOT NULL OR
        reality_internal.read_verifier_evidence_origin_v1(foreign_owner,prior_id,revision,grant_time,copy_receipt,learned) IS NOT NULL OR
        reality_internal.read_verifier_evidence_origin_v1(own,prior_id,revision,grant_time,cycle_a,learned) IS NOT NULL OR
        reality_internal.read_verifier_evidence_origin_v1(own,prior_id,stored_receipt,grant_time,copy_receipt,learned) IS NOT NULL
      THEN RAISE EXCEPTION 'provenance resolution skipped a scope, time, cycle, or private-writer guard'; END IF;
      UPDATE reality_internal.external_verifier_evidence_origin_v1 SET revoked_at=clock_timestamp() WHERE evidence_receipt_sha256=middle;
      IF reality_internal.read_verifier_evidence_origin_v1(own,prior_id,revision,grant_time,copy_receipt,clock_timestamp()) IS NOT NULL
      THEN RAISE EXCEPTION 'revoked intermediate edge still counted as origin proof'; END IF;
      UPDATE reality_internal.external_verifier_evidence_origin_v1 SET revoked_at=NULL WHERE evidence_receipt_sha256=middle;
      n_result:=public.reality_isolate_external_outcome_verifier_v1(next_host,own,prior_id,stored_receipt,'adaptive_record',
       nw||jsonb_build_object('operation',jsonb_build_object('allowance',n_packet,'proof',
        check_proof||jsonb_build_object('source_ref',next_ref,'outcome_check','CONTRADICTS','source_receipt_sha256',copy_receipt,
         'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')))));
      IF n_result#>>'{result,source_assessment_reason}' IS DISTINCT FROM 'SOURCE_COMMON_ORIGIN' OR
       n_result#>>'{result,evidence_origin_status}' IS DISTINCT FROM 'COMMON_RECORDED_ORIGIN' OR
       n_result#>>'{result,origin_receipt_sha256}' IS DISTINCT FROM root OR
       n_result#>>'{result,reported_outcome_check}' IS DISTINCT FROM 'CONTRADICTS' OR
       EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 WHERE source_grant_id=next_grant)
      THEN RAISE EXCEPTION 'different receipts with the same recorded origin inflated evidence or lost disagreement'; END IF;
      RAISE EXCEPTION 'rollback common origin fixture';
     EXCEPTION WHEN raise_exception THEN
      IF SQLERRM IS DISTINCT FROM 'rollback common origin fixture' THEN RAISE; END IF;
     END;
     n_result:=public.reality_isolate_external_outcome_verifier_v1(next_host,own,prior_id,stored_receipt,'adaptive_record',
      nw||jsonb_build_object('operation',jsonb_build_object('allowance',n_packet,'proof',
       check_proof||jsonb_build_object('source_ref',next_ref,'outcome_check','CONTRADICTS','verified_at',
        to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')))));
     IF n_result#>>'{result,source_assessment_reason}' IS DISTINCT FROM 'SOURCE_RECEIPT_REUSED' OR
      n_result#>>'{result,reported_outcome_check}' IS DISTINCT FROM 'CONTRADICTS' OR
      EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 WHERE source_grant_id=next_grant) OR
      public.reality_isolate_external_outcome_verifier_v1(next_host,own,prior_id,stored_receipt,'adaptive_admit',
       nw-'check_lease_id')->'result' IS DISTINCT FROM n_result->'result'
     THEN RAISE EXCEPTION 'an echoed receipt became new evidence, lost its contradiction, or was reread'; END IF;
    END;
    RAISE EXCEPTION 'rollback agreement fixture';
   EXCEPTION WHEN raise_exception THEN
    IF SQLERRM IS DISTINCT FROM 'rollback agreement fixture' THEN RAISE; END IF;
   END;
   same:=public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_record',
    check_identity||jsonb_build_object('operation',jsonb_build_object('allowance',exact_allowance,
     'proof',check_proof||jsonb_build_object('outcome_check','CONTRADICTS'))));
   IF same->>'disposition' IS DISTINCT FROM 'DISPROVEN'
    OR public.reality_isolate_external_outcome_verifier_v1(a_token,own,prior_id,stored_receipt,'adaptive_admit',
       check_identity-'check_lease_id')#>>'{result,receipt_sha256}' IS DISTINCT FROM same->>'receipt_sha256'
   THEN RAISE EXCEPTION 'independent contradiction did not reach the existing correction path'; END IF;
  END;
  RAISE EXCEPTION 'rollback advisory judgment fixture';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'rollback advisory judgment fixture' THEN RAISE; END IF;
 END;
 notice:=notice||jsonb_build_object('event_id',current_id,'evidence_receipt_sha256',current_receipt);
 IF public.reality_isolate_exact_release_observation_v1(release_token,revision,'claim',notice) IS NOT NULL
 THEN RAISE EXCEPTION 'unbound release host entered inquiry'; END IF;
 UPDATE reality_internal.external_observation_source_scope_v1
 SET release_delivery_capability_sha256=CASE WHEN observed_source='reality-release' THEN capability_digest END,
     business_delivery_capability_sha256=CASE WHEN observed_source='inventory-receiving' THEN capability_digest END
 WHERE event_id=current_id;
 IF has_function_privilege('authenticated','public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb)','EXECUTE')
  OR public.reality_isolate_exact_release_observation_v1(repeat('e',64),revision,'claim',notice) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(release_token,current_receipt,'claim',notice) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'claim',
       notice||jsonb_build_object('owner_id',foreign_owner)) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'claim',
       notice||jsonb_build_object('event_id',prior_id,'evidence_receipt_sha256',stored_receipt)) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'fresh_access',notice) IS NOT NULL
 THEN RAISE EXCEPTION 'release host widened identity, role, or phase'; END IF;
 claim:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'claim',notice);
 IF claim->>'status' IS DISTINCT FROM 'UNIVERSE_EVIDENCE_WAKE_LEASED' OR
    (claim->>'follow_up_model_reserved')::boolean IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'authorized non-Calendar event did not enter the existing inquiry'; END IF;
 notice:=notice||jsonb_build_object('claim_id',claim->>'claim_id');
 BEGIN
  UPDATE reality_internal.external_observation_source_scope_v1 SET scope_revision=current_receipt WHERE event_id=current_id;
  IF public.reality_isolate_exact_release_observation_v1(release_token,revision,'read',notice) IS NOT NULL
  THEN RAISE EXCEPTION 'the existing claim silently switched source scope revision'; END IF;
  RAISE EXCEPTION 'synthetic scope rotation rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic scope rotation rollback' THEN RAISE; END IF;
 END;
 -- An earlier exact, independently scoped local observation may join the
 -- packet. It remains reported evidence, never a verifier experience.
 IF observed_source='inventory-receiving' THEN
  DECLARE
   companion uuid:=pg_catalog.gen_random_uuid();
   companion_receipt text:='sha256:'||repeat('f',64);
   companion_ref constant text:='provider:local-warehouse:fixture';
   collected jsonb;
  BEGIN
   INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,known_at,observation)
   VALUES(companion,companion_receipt,'local-warehouse',own,companion_ref,companion_receipt,
    companion_receipt,base_time-interval '12 hours','A previous exact stock observation is available.');
   IF reality_internal.read_local_collective_observation_v1(own,current_id,current_receipt,companion,companion_receipt) IS NOT NULL
   THEN RAISE EXCEPTION 'unadmitted local companion joined the collective read'; END IF;
   INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
   VALUES(companion,own,'local-warehouse',companion_ref,companion_receipt,source_scope,revision,grant_time,base_time+interval '1 day');
   collected:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'read',notice);
   IF collected#>>'{observations,0,observation_receipt_sha256}' IS DISTINCT FROM current_receipt
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(collected->'observations') x
      WHERE x->>'observation_receipt_sha256'=companion_receipt AND x->>'source_ref'=companion_ref)
    OR EXISTS(SELECT 1 FROM jsonb_array_elements(collected->'external_experiences') x
      WHERE x#>>'{observation,receipt_sha256}'=companion_receipt)
    OR reality_internal.read_local_collective_observation_v1(foreign_owner,current_id,current_receipt,companion,companion_receipt) IS NOT NULL
    OR has_function_privilege('service_role','reality_internal.read_local_collective_observation_v1(uuid,uuid,text,uuid,text)','EXECUTE')
   THEN RAISE EXCEPTION 'local companion lost its anchor, provenance, ACL, or verifier separation'; END IF;
   UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=companion;
   IF reality_internal.read_local_collective_observation_v1(own,current_id,current_receipt,companion,companion_receipt) IS NOT NULL
    OR public.reality_isolate_exact_release_observation_v1(release_token,revision,'read',notice) IS NOT NULL
   THEN RAISE EXCEPTION 'revoked companion did not invalidate a sealed snapshot'; END IF;
   RAISE EXCEPTION 'rollback local collective evidence fixture';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM 'rollback local collective evidence fixture' THEN RAISE; END IF;
  END;
 END IF;
 packet:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'read',notice);
 IF packet->>'status' IS DISTINCT FROM 'UNIVERSE_EVIDENCE_WAKE_CURRENT' OR
    packet#>>'{external_experiences,0,verification,receipt_sha256}' IS DISTINCT FROM verified->>'receipt_sha256'
 THEN RAISE EXCEPTION 'non-Calendar inquiry lost an independently verified experience'; END IF;
 IF has_table_privilege('service_role','reality_internal.external_observation_source_scope_v1','INSERT') OR
    has_function_privilege('authenticated','reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)','EXECUTE')
 THEN RAISE EXCEPTION 'shared external source scope was exposed to client writers'; END IF;
 -- Preserve the previous advisory, but withhold it from later reasoning
 -- if the previously verified experience behind it is withdrawn.
 decision_text:='{"mode":"defer","reason":"Wait for current evidence.","next_step":"","evidence_ids":["evidence_1"],"findings":[{"kind":"MATERIAL_UNCERTAINTY","finding":"The next release outcome is not yet established.","reconsider_if":"A new independently verified receipt appears.","evidence_ids":["evidence_1"]}]}';
 advice:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'record',notice||
  jsonb_build_object('basis_sha256',revision,'decision_sha256','sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex'),
   'decision_text',decision_text));
 IF advice->>'experience_basis_sha256' IS NULL THEN RAISE EXCEPTION 'derived advice not sealed to experience'; END IF;
 -- This rollback exercises an independent correction without changing the
 -- existing withdrawal test below or dispatching any model.
 DECLARE recheck_grant uuid:=gen_random_uuid(); correction jsonb; new_proof jsonb; known_before timestamptz;
  indirect_id uuid:=gen_random_uuid(); unrelated_id uuid:=gen_random_uuid(); different_scope uuid:=gen_random_uuid();
  wake jsonb; wake_row uuid; lease jsonb; saved jsonb; reserved integer; dispatched jsonb; correction_access jsonb;
 BEGIN
  -- Model-free descendants represent decisions that used a stored advisory
  -- rather than the original verifier receipt. A different scope cannot follow it.
  INSERT INTO reality_internal.external_business_observation_outbox_v1(
   event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
  SELECT id,revision,observed_source,own,scoped_ref,
   'sha256:'||encode(sha256(convert_to(id::text||':fixture-revision','UTF8')),'hex'),
   'sha256:'||encode(sha256(convert_to(id::text,'UTF8')),'hex'),clock_timestamp(),'Qualification fixture only'
  FROM unnest(ARRAY[indirect_id,unrelated_id,different_scope]) AS fixture(id);
  INSERT INTO reality_internal.external_universe_inquiry_v1(
   event_id,claim_id,claim_until,source_scope_id,source_scope_revision,grant_activated_at,receipt)
  SELECT id,gen_random_uuid(),clock_timestamp(),source_scope,
   CASE WHEN id=different_scope THEN current_receipt ELSE revision END,grant_time,
   jsonb_build_object('owner_id',own,'status','UNIVERSE_WAKE_DECISION_RECORDED',
    'decision_receipt_sha256','sha256:'||encode(sha256(convert_to(id::text,'UTF8')),'hex'),
    'prior_advisory_receipt_sha256',CASE WHEN id<>unrelated_id THEN advice->>'decision_receipt_sha256' END)
  FROM unnest(ARRAY[indirect_id,unrelated_id,different_scope]) AS fixture(id);
  known_before:=clock_timestamp();
  new_proof:=proof||jsonb_build_object('outcome_check','CONTRADICTS',
   'source_ref','provider:'||verifier_source||':separate-correction-fixture','source_receipt_sha256','sha256:'||repeat('f',64),
   'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
  IF reality_internal.append_external_outcome_correction_v1(own,prior_id,independent_grant,new_proof) IS NOT NULL
  THEN RAISE EXCEPTION 'ordinary source allowance authorized correction'; END IF;
  INSERT INTO reality_internal.external_outcome_source_allowance_v1(
   source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,
   source_ref,expires_at,revalidation_of_receipt_sha256)
  VALUES(recheck_grant,own,prior_id,stored_receipt,target->>'target_claim_sha256',verifier_source,
   new_proof->>'source_ref',base_time+interval '1 day',verified->>'receipt_sha256');
  IF reality_internal.read_exact_external_outcome_allowance_v1(own,prior_id,stored_receipt) IS DISTINCT FROM allowance
   OR reality_internal.append_external_outcome_correction_v1(foreign_owner,prior_id,recheck_grant,new_proof) IS NOT NULL
   OR reality_internal.append_external_outcome_correction_v1(own,prior_id,recheck_grant,
       new_proof||jsonb_build_object('target_claim_sha256',repeat('9',64))) IS NOT NULL
   OR has_function_privilege('service_role','reality_internal.append_external_outcome_correction_v1(uuid,uuid,uuid,jsonb)','EXECUTE')
  THEN RAISE EXCEPTION 'correction crossed allowance, owner or claim boundary'; END IF;
  UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp() WHERE source_grant_id=recheck_grant;
  IF reality_internal.append_external_outcome_correction_v1(own,prior_id,recheck_grant,new_proof) IS NOT NULL
  THEN RAISE EXCEPTION 'revoked correction grant recorded an outcome'; END IF;
  UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=NULL WHERE source_grant_id=recheck_grant;
  INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at)
   VALUES('sha256:'||encode(sha256(convert_to(repeat('e',64),'UTF8')),'hex'),recheck_grant,base_time+interval '10 minutes');
  correction_access:=public.reality_isolate_external_outcome_verifier_v1(repeat('e',64),own,prior_id,stored_receipt,'allowance','{}');
  IF correction_access->>'source_grant_id' IS DISTINCT FROM recheck_grant::text
   OR public.reality_isolate_external_outcome_verifier_v1(repeat('f',64),own,prior_id,stored_receipt,'dispatch','{}') IS NOT NULL
  THEN RAISE EXCEPTION 'ordinary verifier scope could publish correction work'; END IF;
  saved:=public.reality_isolate_external_outcome_verifier_v1(repeat('e',64),own,prior_id,stored_receipt,'record',
   jsonb_build_object('allowance',correction_access,'proof',new_proof));
  correction:=reality_internal.append_external_outcome_correction_v1(own,prior_id,recheck_grant,new_proof);
  IF saved->>'receipt_sha256' IS DISTINCT FROM correction->>'receipt_sha256' OR saved->>'disposition' IS DISTINCT FROM 'DISPROVEN'
  THEN RAISE EXCEPTION 'attested correction callback did not record the same proof'; END IF;
  IF correction->>'status' IS DISTINCT FROM 'INDEPENDENT_VERDICT_CORRECTION_RECORDED'
   OR correction->>'prior_verifier_receipt_sha256' IS DISTINCT FROM verified->>'receipt_sha256'
   OR correction IS DISTINCT FROM reality_internal.append_external_outcome_correction_v1(own,prior_id,recheck_grant,new_proof)
   OR correction->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
   OR reality_internal.read_external_outcome_verifier_replay_v1(own,prior_id,stored_receipt,allowance)->>'status'
        IS DISTINCT FROM 'EXTERNAL_OUTCOME_VERDICT_SUPERSEDED'
   OR (SELECT count(*) FROM reality_internal.external_universe_verdict_reconsideration_v1)<>2
   OR NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_verdict_reconsideration_v1 WHERE decision_event_id=indirect_id)
   OR EXISTS(SELECT 1 FROM reality_internal.external_universe_verdict_reconsideration_v1 WHERE decision_event_id IN (unrelated_id,different_scope))
   OR (SELECT d.decision_receipt_sha256 FROM reality_internal.external_universe_verdict_reconsideration_v1 d
        WHERE d.decision_event_id=current_id) IS DISTINCT FROM advice->>'decision_receipt_sha256'
   OR (SELECT r.verifier_readback FROM reality_internal.external_universe_verified_readback_v1 r
        WHERE target_event_id=prior_id) IS DISTINCT FROM verified
   OR (SELECT receipt FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=current_id) IS DISTINCT FROM advice
   OR reality_internal.read_ppf_verified_experiences_v1(own,clock_timestamp(),source_scope,revision,NULL,NULL,observed_source) IS DISTINCT FROM '[]'::jsonb
   OR reality_internal.read_ppf_verified_experiences_v1(own,known_before,source_scope,revision,NULL,NULL,observed_source)
        #>>'{0,verification,receipt_sha256}' IS DISTINCT FROM verified->>'receipt_sha256'
  THEN RAISE EXCEPTION 'correction lost lineage or targeted reconsideration, rewrote history, or leaked superseded evidence'; END IF;
  IF (SELECT count(*) FROM reality_internal.external_verifier_source_challenge_v1)<>1
   OR EXISTS(SELECT 1 FROM reality_internal.external_verifier_source_challenge_v1 WHERE prior_distinct_correction_id IS NOT NULL)
  THEN RAISE EXCEPTION 'one reversal or replay was counted as a systemic pattern'; END IF;
  DECLARE other_event uuid:=gen_random_uuid(); other_receipt text:='sha256:'||repeat('5',64);
   other_target jsonb; other_first jsonb; other_proof jsonb; other_result jsonb; other_grant uuid:=gen_random_uuid();
  BEGIN
   INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
   VALUES(other_event,revision,observed_source,own,scoped_ref,other_receipt,other_receipt,clock_timestamp(),'A distinct prior release claim.');
   INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
   VALUES(other_event,own,observed_source,scoped_ref,other_receipt,source_scope,revision,grant_time,base_time+interval '1 day');
   IF EXISTS(SELECT 1 FROM reality_internal.external_verifier_recheck_candidate_v1
     WHERE trigger_event_id=other_event AND previous_event_id=prior_id)
   THEN RAISE EXCEPTION 'a superseded verdict was newly nominated'; END IF;
   other_target:=reality_internal.read_external_outcome_verification_target_v1(own,other_event,other_receipt);
   other_proof:=proof||jsonb_build_object('target_observation_id',other_event,'target_receipt_sha256',other_receipt,
     'target_claim_sha256',other_target->>'target_claim_sha256','source_receipt_sha256','sha256:'||repeat('6',64),
     'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
   other_first:=reality_internal.record_independent_external_outcome_v1(own,other_event,other_proof);
   IF other_first->>'disposition' IS DISTINCT FROM 'CONFIRMED' THEN RAISE EXCEPTION 'second fixture could not record original'; END IF;
   other_proof:=other_proof||jsonb_build_object('outcome_check','CONTRADICTS','source_ref',new_proof->>'source_ref',
     'source_receipt_sha256','sha256:'||repeat('7',64),
     'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
   INSERT INTO reality_internal.external_outcome_source_allowance_v1(
    source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,
    source_ref,expires_at,revalidation_of_receipt_sha256)
   VALUES(other_grant,own,other_event,other_receipt,other_target->>'target_claim_sha256',verifier_source,
    other_proof->>'source_ref',base_time+interval '1 day',other_first->>'receipt_sha256');
   other_result:=reality_internal.append_external_outcome_correction_v1(own,other_event,other_grant,other_proof);
   IF other_result->>'status' IS DISTINCT FROM 'INDEPENDENT_VERDICT_CORRECTION_RECORDED'
    OR NOT EXISTS(SELECT 1 FROM reality_internal.external_verifier_source_challenge_v1 latest
       JOIN reality_internal.external_verifier_source_challenge_v1 previous
        ON previous.correction_id=latest.prior_distinct_correction_id
       JOIN reality_internal.external_outcome_verdict_correction_v1 newer ON newer.correction_id=latest.correction_id
       JOIN reality_internal.external_outcome_verdict_correction_v1 older ON older.correction_id=previous.correction_id
       WHERE newer.receipt_sha256=other_result->>'receipt_sha256' AND older.receipt_sha256=correction->>'receipt_sha256')
   THEN RAISE EXCEPTION 'distinct reversals of a shared source were not linked'; END IF;
   RAISE EXCEPTION 'synthetic source pattern rollback';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM 'synthetic source pattern rollback' THEN RAISE; END IF;
  END;
  SELECT wake_id INTO wake_row FROM reality_internal.external_universe_verdict_reconsideration_v1 WHERE decision_event_id=current_id;
  dispatched:=public.reality_isolate_external_outcome_verifier_v1(repeat('e',64),own,prior_id,stored_receipt,'dispatch',
    jsonb_build_object('receipt_sha256',correction->>'receipt_sha256'));
  SELECT item INTO wake FROM jsonb_array_elements(dispatched->'wakes') q(item) WHERE item->>'event_id'=wake_row::text;
  IF wake->>'affected_event_id' IS DISTINCT FROM current_id::text
   OR public.reality_isolate_external_outcome_verifier_v1(repeat('e',64),own,prior_id,stored_receipt,'ack',
    jsonb_build_object('receipt_sha256',correction->>'receipt_sha256','wake_id',wake_row))->>'status'
       IS DISTINCT FROM 'CORRECTION_WAKE_PUBLISHED'
   OR jsonb_array_length(public.reality_isolate_external_outcome_verifier_v1(repeat('e',64),own,prior_id,stored_receipt,'dispatch',
      jsonb_build_object('receipt_sha256',correction->>'receipt_sha256'))->'wakes') IS DISTINCT FROM 1
  THEN RAISE EXCEPTION 'scoped publication failed or repeated an acknowledged wake'; END IF;
  IF reality_internal.external_universe_verdict_wake_v1(own,source_scope,current_receipt,'claim',wake) IS NOT NULL
   OR reality_internal.external_universe_verdict_wake_v1(own,source_scope,revision,'claim',
     wake||jsonb_build_object('evidence_receipt_sha256',current_receipt)) IS NOT NULL
  THEN RAISE EXCEPTION 'correction wake was admitted outside its scope'; END IF;
  SELECT daily_reserved INTO reserved FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=own;
  lease:=public.reality_isolate_exact_release_observation_v1(release_token,revision,'claim',wake);
  IF lease->>'status' IS DISTINCT FROM 'UNIVERSE_EVIDENCE_WAKE_LEASED'
   OR lease->'follow_up_model_reserved' IS DISTINCT FROM 'false'::jsonb
   OR reality_internal.external_universe_verdict_wake_v1(own,source_scope,revision,'claim',wake)->>'status'
       IS DISTINCT FROM 'UNIVERSE_EXTERNAL_INQUIRY_BUSY'
  THEN RAISE EXCEPTION 'correction wake missing or duplicate model allowance created'; END IF;
  wake:=wake||jsonb_build_object('claim_id',lease->>'claim_id');
  packet:=reality_internal.external_universe_verdict_wake_v1(own,source_scope,revision,'read',wake);
  IF packet#>>'{observations,0,verdict_correction,disposition}' IS DISTINCT FROM 'DISPROVEN'
   OR packet#>>'{prior_findings,decision_receipt_sha256}' IS DISTINCT FROM advice->>'decision_receipt_sha256'
   OR packet->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'new evidence did not reach its own readonly wake'; END IF;
  wake:=wake||jsonb_build_object('basis_sha256',revision,'decision_text',decision_text,
   'decision_sha256','sha256:'||encode(sha256(convert_to(decision_text,'UTF8')),'hex'),
   'prior_advisory_receipt_sha256',advice->>'decision_receipt_sha256');
  UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp() WHERE source_grant_id=recheck_grant;
  IF reality_internal.external_universe_verdict_wake_v1(own,source_scope,revision,'record',wake) IS NOT NULL
  THEN RAISE EXCEPTION 'correction recorded after evidence authority revoked'; END IF;
  UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=NULL WHERE source_grant_id=recheck_grant;
  saved:=reality_internal.external_universe_verdict_wake_v1(own,source_scope,revision,'record',wake);
  IF saved->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
   OR (saved->>'decision_receipt_sha256') IS NOT DISTINCT FROM advice->>'decision_receipt_sha256'
   OR saved IS DISTINCT FROM reality_internal.external_universe_verdict_wake_v1(own,source_scope,revision,'claim',wake)
   OR (SELECT daily_reserved FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=own)<>reserved+1
   OR (SELECT receipt FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=current_id) IS DISTINCT FROM advice
  THEN RAISE EXCEPTION 'new wake was not settled once or changed the historical decision'; END IF;
  INSERT INTO reality_internal.external_business_observation_outbox_v1(
   event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
  VALUES(successor_id,revision,observed_source,own,scoped_ref,successor_receipt,successor_receipt,clock_timestamp(),
   'Test a later understanding without replaying the original.');
  INSERT INTO reality_internal.external_observation_source_scope_v1(
   event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
  VALUES(successor_id,own,observed_source,scoped_ref,successor_receipt,source_scope,revision,grant_time,base_time+interval '1 day');
  successor:=(notice-'claim_id')||jsonb_build_object('event_id',successor_id,'evidence_receipt_sha256',successor_receipt);
  lease:=reality_internal.external_universe_inquiry_v1('claim',successor);
  successor:=successor||jsonb_build_object('claim_id',lease->>'claim_id');
  packet:=reality_internal.external_universe_inquiry_v1('read',successor);
  IF packet#>>'{prior_findings,decision_receipt_sha256}' IS DISTINCT FROM saved->>'decision_receipt_sha256'
   OR packet->'external_experiences' IS DISTINCT FROM '[]'::jsonb
  THEN RAISE EXCEPTION 'later inquiry did not receive corrected understanding as a scoped advisory'; END IF;
  RAISE EXCEPTION 'synthetic correction rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic correction rollback' THEN RAISE; END IF;
 END;

 INSERT INTO reality_internal.external_business_observation_outbox_v1(
   event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(successor_id,revision,observed_source,own,scoped_ref,successor_receipt,successor_receipt,clock_timestamp(),
  'The next release is being discussed.');
 INSERT INTO reality_internal.external_observation_source_scope_v1(
   event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
 VALUES(successor_id,own,observed_source,scoped_ref,successor_receipt,source_scope,revision,grant_time,base_time+interval '1 day');
 successor:=(notice-'claim_id')||jsonb_build_object('event_id',successor_id,'evidence_receipt_sha256',successor_receipt);
 claim:=reality_internal.external_universe_inquiry_v1('claim',successor);
 successor:=successor||jsonb_build_object('claim_id',claim->>'claim_id');
 BEGIN
  packet:=reality_internal.external_universe_inquiry_v1('read',successor);
  IF packet#>>'{prior_findings,decision_receipt_sha256}' IS DISTINCT FROM advice->>'decision_receipt_sha256'
  THEN RAISE EXCEPTION 'current prior advice did not reach a subsequent inquiry'; END IF;
  RAISE EXCEPTION 'synthetic control read rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic control read rollback' THEN RAISE; END IF;
 END;
 UPDATE reality_internal.external_universe_verified_readback_v1
 SET verifier_readback=verifier_readback||'{"standing":"WITHDRAWN"}'::jsonb WHERE target_event_id=prior_id;
 packet:=reality_internal.external_universe_inquiry_v1('read',successor);
 IF packet->>'status' IS DISTINCT FROM 'UNIVERSE_EVIDENCE_WAKE_CURRENT' OR
    packet->'prior_findings' IS DISTINCT FROM 'null'::jsonb OR packet->'external_experiences' IS DISTINCT FROM '[]'::jsonb
    OR (SELECT x.receipt FROM reality_internal.external_universe_inquiry_v1 x WHERE x.event_id=current_id) IS DISTINCT FROM advice
 THEN RAISE EXCEPTION 'withdrawal leaked derived findings into current reasoning or altered history'; END IF;
 UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=current_id;
 IF public.reality_isolate_exact_release_observation_v1(release_token,revision,'read',notice) IS NOT NULL OR
    reality_internal.read_external_outcome_verification_target_v1(own,current_id,current_receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked provider scope remained usable'; END IF;
   RAISE EXCEPTION 'isolated provider variant verified';
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM IS DISTINCT FROM 'isolated provider variant verified' THEN RAISE; END IF;
  END;
 END LOOP;
END $$;
\if :{?ppf_shared_transaction}
\ir reality-exact-standing-capability-inquiry-broker-v1.sql
\ir reality-ppf-exact-standing-first-send-v1.pg.sql
\ir reality-ppf-isolate-host-style-feed-v1.pg.sql
\endif
ROLLBACK;
