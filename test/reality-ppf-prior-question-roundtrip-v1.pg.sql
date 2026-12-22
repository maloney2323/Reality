\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA reality_internal;
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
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
 d text; visible_d text; visible_act jsonb; visible_inquiry jsonb; inquiry jsonb; evidence jsonb; previous jsonb; next_event uuid; third_event uuid; option_sha text; before_budget integer; owner uuid:='10000000-0000-0000-0000-000000000001';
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
 d:='{"mode":"defer","reason":"No further read needed.","next_step":"","evidence_ids":["evidence_1"],"findings":[],"inquiry_questions":[{"question":"Which revised arrival window is supported?","distinguishes":"A later arrival versus unchanged arrival","why_now":"Changes the supported timing.","evidence_ids":["evidence_1"]}]}';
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
 -- A genuine finding is visible to its owner, and disappears when authorization is revoked.
 -- Exercise it through the real record/read functions, then roll back this branch of the fixture.
 BEGIN
  visible_d:=(d::jsonb||jsonb_build_object('findings',jsonb_build_array(
    jsonb_build_object('statement','The saved arrival window changed.','evidence_ids',jsonb_build_array('evidence_1')))))::text;
  visible_act:=act||jsonb_build_object('decision_text',visible_d,'decision_sha256',
   'sha256:'||encode(sha256(convert_to(visible_d,'UTF8')),'hex'),'advisory_signal',
    act->'advisory_signal'||jsonb_build_object('output_sha256',
     'sha256:'||encode(sha256(convert_to(to_json(visible_d)::text,'UTF8')),'hex')));
  visible_inquiry:=reality_internal.external_universe_inquiry_v1('record',visible_act);
  IF visible_inquiry->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
   OR (public.reality_read_owner_external_universe_advisories_v1(owner)#>>'{items,0,decision_receipt_sha256}')
      IS DISTINCT FROM visible_inquiry->>'decision_receipt_sha256'
  THEN RAISE EXCEPTION 'authorized owner Chat lost the saved finding'; END IF;
  UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=false WHERE owner_id=owner;
  IF public.reality_read_owner_external_universe_advisories_v1(owner)->'items' IS DISTINCT FROM '[]'::jsonb
  THEN RAISE EXCEPTION 'owner Chat surfaced advice after grant revocation'; END IF;
  RAISE EXCEPTION USING ERRCODE='ZX002', MESSAGE='rollback Chat-finding fixture';
 EXCEPTION WHEN SQLSTATE 'ZX002' THEN NULL;
 END;
 inquiry:=reality_internal.external_universe_inquiry_v1('record',act);
 IF inquiry->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
  OR inquiry->>'execution_authorized' IS DISTINCT FROM 'false'
  OR reality_internal.external_universe_inquiry_v1('claim',delivery) IS DISTINCT FROM inquiry
 THEN RAISE EXCEPTION 'advisory not committed or not recoverable'; END IF;
 IF has_function_privilege('authenticated','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE')
  OR has_function_privilege('anon','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE')
  OR public.reality_read_owner_external_universe_advisories_v1(owner)->'items' IS DISTINCT FROM '[]'::jsonb
  OR public.reality_read_owner_external_universe_advisories_v1(gen_random_uuid())->'items' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'question-only advisory became a Chat finding or crossed owner scope'; END IF;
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
  OR evidence->'prior_findings'->'findings' IS DISTINCT FROM '[]'::jsonb
  OR evidence->'prior_findings'->'inquiry_questions' IS DISTINCT FROM '[{"question":"Which revised arrival window is supported?","distinguishes":"A later arrival versus unchanged arrival","why_now":"Changes the supported timing.","evidence_ids":["evidence_1"]}]'::jsonb
 THEN RAISE EXCEPTION 'earlier question-only advisory missing, unscoped, or promoted'; END IF;
END $$;

-- An installation rehearsal must preserve both completed and still-open exact records.
CREATE TEMP TABLE before_reapply_ppf_observations AS
 SELECT * FROM reality_internal.external_business_observation_outbox_v1;
CREATE TEMP TABLE before_reapply_ppf_inquiries AS
 SELECT * FROM reality_internal.external_universe_inquiry_v1;
\ir ../sql/reality-external-universe-inquiry-v1.sql
\ir ../sql/reality-ppf-saved-request-deadlines-v1.sql
DO $reapply$
BEGIN
 IF NOT EXISTS(SELECT FROM before_reapply_ppf_inquiries
  WHERE receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED')
  OR NOT EXISTS(SELECT FROM before_reapply_ppf_inquiries WHERE receipt IS NULL)
  OR EXISTS(
   (SELECT * FROM before_reapply_ppf_inquiries EXCEPT ALL SELECT * FROM reality_internal.external_universe_inquiry_v1)
   UNION ALL
   (SELECT * FROM reality_internal.external_universe_inquiry_v1 EXCEPT ALL SELECT * FROM before_reapply_ppf_inquiries)
  ) OR EXISTS(
   (SELECT * FROM before_reapply_ppf_observations EXCEPT ALL SELECT * FROM reality_internal.external_business_observation_outbox_v1)
   UNION ALL
   (SELECT * FROM reality_internal.external_business_observation_outbox_v1 EXCEPT ALL SELECT * FROM before_reapply_ppf_observations)
  ) THEN RAISE EXCEPTION 'candidate reapply altered exact persisted work'; END IF;
END $reapply$;
ROLLBACK;
\ir reality-exact-original-delivery-v1.sql
\ir isolate.sql
\ir isolate-diagnostic-test-qualification.sql
\ir isolate-diagnostic-test-produced-release.pg.sql
