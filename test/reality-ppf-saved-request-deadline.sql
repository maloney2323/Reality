\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA reality_internal;
DO $roles$ BEGIN
 IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END $roles$;
CREATE TABLE public.reality_chat_messages (
 id uuid PRIMARY KEY, user_id uuid NOT NULL, conversation_id uuid NOT NULL,
 request_id uuid NOT NULL, role text NOT NULL, content text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE reality_internal.owner_routine_delegations_v1 (
 owner_id uuid PRIMARY KEY, scope text NOT NULL, enabled boolean NOT NULL,
 expires_at timestamptz, activated_at timestamptz NOT NULL DEFAULT clock_timestamp(), daily_date date, daily_reserved integer NOT NULL DEFAULT 0,
 max_daily_inquiries integer NOT NULL DEFAULT 2, last_reserved_at timestamptz,
 updated_at timestamptz NOT NULL DEFAULT now()
);
\ir ../sql/reality-ppf-saved-request-deadlines-v1.sql
INSERT INTO public.reality_chat_messages(id,user_id,conversation_id,request_id,role,content,created_at) VALUES
 ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002',
  '00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000004','user','synthetic saved objective',statement_timestamp()-interval '3 minutes');
DO $check$
DECLARE o uuid:='00000000-0000-0000-0000-000000000002'; s uuid:='00000000-0000-0000-0000-000000000001';
 id uuid:='00000000-0000-0000-0000-000000000005'; stale uuid:='00000000-0000-0000-0000-000000000006';
 later uuid:='00000000-0000-0000-0000-000000000007';
 grant_generation timestamptz;
 h text; p jsonb; r text; first jsonb; replay jsonb; later_obs text; later_claim uuid;
 ref text:='supabase:reality_chat_messages:'||s::text; obs text; claim uuid; out jsonb;
 basis text:='sha256:'||repeat('a',64);
 decision text:='{"mode":"defer","reason":"Outcome unavailable.","next_step":"","evidence_ids":["evidence_1"],"findings":[{"kind":"MATERIAL_UNCERTAINTY","finding":"The outcome remains open.","reconsider_if":"An independently verified outcome becomes available.","temporal_links":[{"from":"PRESENT","to":"FUTURE","assessment":"The overdue expectation leaves a future check unresolved.","evidence_ids":["evidence_1"]}],"evidence_ids":["evidence_1"]}]}';
 t timestamptz:=statement_timestamp()-interval '2 minutes'; due timestamptz:=statement_timestamp()-interval '1 minute';
BEGIN
 h:=reality_internal.ppf_saved_request_deadline_head_v1(o,s);
 IF h IS NULL OR reality_internal.confirm_ppf_saved_request_deadline_v1(id,s,id,due,h,t) IS NOT NULL
  OR reality_internal.confirm_ppf_saved_request_deadline_v1(o,s,id,due,'wrong head',t) IS NOT NULL
  THEN RAISE EXCEPTION 'owner or revision validation failed'; END IF;
 p:=reality_internal.confirm_ppf_saved_request_deadline_v1(o,s,id,due,h,t);
 r:=p->>'expectation_receipt_sha256';
 IF p->>'status' IS DISTINCT FROM 'PUBLICATION_PENDING' OR r IS NULL
  OR p IS DISTINCT FROM reality_internal.confirm_ppf_saved_request_deadline_v1(o,s,id,due,h,t)
  OR reality_internal.confirm_ppf_saved_request_deadline_v1(o,s,id,due,t::text,t) IS NOT NULL
  OR reality_internal.confirm_ppf_saved_request_deadline_v1(o,s,id,due+interval '1 second',h,t) IS NOT NULL
  THEN RAISE EXCEPTION 'exact confirmation replay failed'; END IF;
 IF reality_internal.observe_ppf_saved_request_deadline_v1(id,'wrong receipt') IS NOT NULL THEN
  RAISE EXCEPTION 'incorrect evidence commitment accepted'; END IF;
 first:=reality_internal.observe_ppf_saved_request_deadline_v1(id,r);
 replay:=reality_internal.observe_ppf_saved_request_deadline_v1(id,r);
 IF first->>'status' IS DISTINCT FROM 'OBSERVATION_RECORDED'
  OR replay->>'status' IS DISTINCT FROM 'OBSERVATION_ALREADY_RECORDED'
  OR replay->>'receipt' IS DISTINCT FROM first->>'receipt'
  OR first->>'executionAuthorized' IS DISTINCT FROM 'false'
  OR (SELECT observation->>'status' FROM reality_internal.ppf_saved_request_deadlines_v1 WHERE expectation_id=id)
    IS DISTINCT FROM 'DEADLINE_DUE_OUTCOME_UNVERIFIED'
  THEN RAISE EXCEPTION 'exact evidence-only observation failed'; END IF;
 obs:=first->>'receipt';
 IF public.reality_isolate_universe_deadline_delivery_v1(repeat('a',64),o,'read',jsonb_build_array(id)) IS NOT NULL
 THEN RAISE EXCEPTION 'unconfigured isolated consumer was admitted'; END IF;
 INSERT INTO reality_internal.isolate_universe_deadline_delivery_v1(capability_sha256,owner_id,expectation_id,expires_at)
 VALUES('sha256:'||encode(sha256(convert_to(repeat('a',64),'UTF8')),'hex'),o,id,clock_timestamp()+interval '5 minutes');
 IF public.reality_isolate_universe_deadline_delivery_v1(repeat('b',64),o,'read',jsonb_build_array(id)) IS NOT NULL
  OR public.reality_isolate_universe_deadline_delivery_v1(repeat('a',64),stale,'read',jsonb_build_array(id)) IS NOT NULL
  OR public.reality_isolate_universe_deadline_delivery_v1(repeat('a',64),o,'read',jsonb_build_array(stale)) IS NOT NULL
  OR public.reality_isolate_universe_deadline_delivery_v1(repeat('a',64),o,'confirm',jsonb_build_array(id)) IS NOT NULL
  OR has_function_privilege('authenticated',
   'public.reality_isolate_universe_deadline_delivery_v1(text,uuid,text,jsonb)','execute')
 THEN RAISE EXCEPTION 'consumer accepted wrong credentials, identity or operation'; END IF;
 IF public.reality_isolate_universe_deadline_delivery_v1(repeat('a',64),o,'observe',jsonb_build_array(id,r)) IS DISTINCT FROM replay
  OR public.reality_isolate_universe_deadline_delivery_v1(repeat('a',64),o,'universe',
    jsonb_build_array('claim',o,id,ref,obs,NULL,NULL,NULL)) IS NOT NULL
 THEN RAISE EXCEPTION 'consumer did not replay exactly or bypassed model authority'; END IF;
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('claim',o,id,ref,obs,NULL,NULL,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'deadline granted inquiry by itself'; END IF;
 INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,scope,enabled,expires_at)
 VALUES(o,'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',true,clock_timestamp()+interval '5 minutes');
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('claim',stale,id,ref,obs,NULL,NULL,NULL) IS NOT NULL
  OR reality_internal.ppf_saved_request_universe_inquiry_v1('claim',o,id,ref,basis,NULL,NULL,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'mismatched receipt or owner accepted'; END IF;
 p:=reality_internal.ppf_saved_request_universe_inquiry_v1('claim',o,id,ref,obs,NULL,NULL,NULL);
 claim:=(p->>'claim_id')::uuid;
 IF claim IS NULL OR p->>'status' IS DISTINCT FROM 'UNIVERSE_EVIDENCE_WAKE_LEASED'
  OR (reality_internal.ppf_saved_request_universe_inquiry_v1('claim',o,id,ref,obs,NULL,NULL,NULL)->>'status')
   IS DISTINCT FROM 'UNIVERSE_WAKE_LEASE_BUSY'
 THEN RAISE EXCEPTION 'claim not exact'; END IF;
 p:=reality_internal.ppf_saved_request_universe_inquiry_v1('read',o,id,ref,obs,claim,NULL,NULL);
 IF p #>> '{observations,0,temporal,observation_receipt_sha256}' IS DISTINCT FROM obs
  OR p #>> '{observations,0,saved_expectation,untrusted_text}' IS DISTINCT FROM 'synthetic saved objective'
  OR p #>> '{observations,0,saved_expectation,kind}' IS DISTINCT FROM 'OWNER_RECORDED_EXPECTATION'
  OR p->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'read is not exact or read-only'; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1 SET enabled=false WHERE owner_id=o;
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,decision) IS NOT NULL
 THEN RAISE EXCEPTION 'revocation did not block persistence'; END IF;
 SELECT activated_at INTO grant_generation FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=o;
 UPDATE reality_internal.owner_routine_delegations_v1
 SET enabled=true,activated_at=grant_generation+interval '1 microsecond' WHERE owner_id=o;
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('read',o,id,ref,obs,claim,NULL,NULL) IS NOT NULL
  OR reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,decision) IS NOT NULL
 THEN RAISE EXCEPTION 'a replacement grant revived the previous inquiry claim'; END IF;
 -- Restore the fixture generation for remaining assertions about this lease.
 UPDATE reality_internal.owner_routine_delegations_v1 SET activated_at=grant_generation WHERE owner_id=o;
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,
  replace(decision,'evidence_1','evidence_2')) IS NOT NULL
 THEN RAISE EXCEPTION 'unauthorized citation accepted'; END IF;
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,
  replace(decision,'MATERIAL_UNCERTAINTY','INDEPENDENTLY_PROVEN_CAUSE')) IS NOT NULL
  OR reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,
   replace(decision,'"findings":[{','"findings":[{"execution_authorized":true,')) IS NOT NULL
  OR reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,
   replace(decision,'"evidence_ids":["evidence_1"]}]}','"evidence_ids":["evidence_2"]}]}')) IS NOT NULL
 THEN RAISE EXCEPTION 'unqualified finding accepted'; END IF;
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,
  replace(decision,'"to":"FUTURE"','"to":"PRESENT"')) IS NOT NULL
  OR reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,
   replace(decision,'"assessment":','"causation_verified":true,"assessment":')) IS NOT NULL
  OR reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,
   replace(decision,'"evidence_ids":["evidence_1"]}],"evidence_ids"',
    '"evidence_ids":["evidence_2"]}],"evidence_ids"')) IS NOT NULL
 THEN RAISE EXCEPTION 'invalid temporal link accepted'; END IF;
 out:=reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,id,ref,obs,claim,basis,decision);
 IF public.reality_isolate_universe_deadline_delivery_v1(repeat('a',64),o,'universe',
    jsonb_build_array('claim',o,id,ref,obs,NULL,NULL,NULL)) IS DISTINCT FROM out
  OR out->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
  OR out #>> '{decision,findings,0,temporal_links,0,to}' IS DISTINCT FROM 'FUTURE'
  OR out #>> '{decision,findings,0,kind}' IS DISTINCT FROM 'MATERIAL_UNCERTAINTY'
  OR out IS DISTINCT FROM reality_internal.ppf_saved_request_universe_inquiry_v1('claim',o,id,ref,obs,NULL,NULL,NULL)
  OR (SELECT daily_reserved FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=o)<>1
 THEN RAISE EXCEPTION 'decisions are not durable or charged once'; END IF;
 p:=public.reality_read_saved_request_universe_advisories_v1(o,s);
 IF p #>> '{advisories,0,decision_receipt_sha256}' IS DISTINCT FROM out->>'decision_receipt_sha256'
  OR p #>> '{advisories,0,observation_receipt_sha256}' IS DISTINCT FROM obs
  OR p #>> '{advisories,0,findings,0,kind}' IS DISTINCT FROM 'MATERIAL_UNCERTAINTY'
  OR p->>'execution_authorized' IS DISTINCT FROM 'false'
  OR public.reality_read_saved_request_universe_advisories_v1(stale,s)->'advisories' IS DISTINCT FROM '[]'::jsonb
  OR public.reality_read_saved_request_universe_advisories_v1(o,stale)->'advisories' IS DISTINCT FROM '[]'::jsonb
  OR has_function_privilege('authenticated','public.reality_read_saved_request_universe_advisories_v1(uuid,uuid)','execute')
  OR NOT has_function_privilege('service_role','public.reality_read_saved_request_universe_advisories_v1(uuid,uuid)','execute')
 THEN RAISE EXCEPTION 'manual readback was not exact or escaped its owner boundary'; END IF;

 -- Native cross-wake proof: separately delivered later deadline, same exact
 -- source version, prior receipt returned as advisory context, not authority.
 p:=reality_internal.confirm_ppf_saved_request_deadline_v1(o,s,later,due,h,t);
 later_obs:=reality_internal.observe_ppf_saved_request_deadline_v1(later,p->>'expectation_receipt_sha256')->>'receipt';
 p:=reality_internal.ppf_saved_request_universe_inquiry_v1('claim',o,later,ref,later_obs,NULL,NULL,NULL);
 later_claim:=(p->>'claim_id')::uuid;
 p:=reality_internal.ppf_saved_request_universe_inquiry_v1('read',o,later,ref,later_obs,later_claim,NULL,NULL);
 IF p #>> '{prior_findings,decision_receipt_sha256}' IS DISTINCT FROM out->>'decision_receipt_sha256'
  OR p #>> '{prior_findings,findings,0,temporal_links,0,to}' IS DISTINCT FROM 'FUTURE'
  OR p #>> '{prior_findings,findings,0,kind}' IS DISTINCT FROM 'MATERIAL_UNCERTAINTY'
  OR p->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'later observation did not recover exact prior advisory'; END IF;
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,later,ref,later_obs,later_claim,basis,decision) IS NOT NULL
  OR reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,later,ref,later_obs,later_claim,basis||'|'||basis,decision) IS NOT NULL
 THEN RAISE EXCEPTION 'missing or mismatched predecessor accepted'; END IF;
 p:=reality_internal.ppf_saved_request_universe_inquiry_v1('record',o,later,ref,later_obs,later_claim,
  basis||'|'||(out->>'decision_receipt_sha256'),replace(decision,'["evidence_1"]','["evidence_1","evidence_2"]'));
 IF p->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
  OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM out->>'decision_receipt_sha256'
 THEN RAISE EXCEPTION 'later observation did not record against both receipts'; END IF;
 p:=reality_internal.confirm_ppf_saved_request_deadline_v1(o,s,stale,due,h,t);
 UPDATE public.reality_chat_messages AS m SET content='a revised objective' WHERE m.id=s;
 IF public.reality_read_saved_request_universe_advisories_v1(o,s)->'advisories' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'manual path reused an automatic advisory about a superseded revision'; END IF;
 IF (reality_internal.read_exact_ppf_saved_request_deadline_v1(stale)->>'status') IS DISTINCT FROM 'SUPERSEDED' OR
   (reality_internal.observe_ppf_saved_request_deadline_v1(stale,p->>'expectation_receipt_sha256')->>'status')
     IS DISTINCT FROM 'EXPECTATION_SUPERSEDED' OR
  (SELECT count(*) FROM reality_internal.ppf_saved_request_deadlines_v1 WHERE observation IS NOT NULL)<>2
  THEN RAISE EXCEPTION 'superseded source produced an observation'; END IF;
 IF reality_internal.ppf_saved_request_universe_inquiry_v1('claim',o,id,ref,obs,NULL,NULL,NULL) IS NOT NULL
  OR (SELECT universe_decision FROM reality_internal.ppf_saved_request_deadlines_v1 WHERE expectation_id=id)
    IS DISTINCT FROM out
 THEN RAISE EXCEPTION 'stale decision reused or history overwritten'; END IF;
 IF has_function_privilege('service_role',
  'reality_internal.ppf_saved_request_universe_inquiry_v1(text,uuid,uuid,text,text,uuid,text,text)','execute')
 THEN RAISE EXCEPTION 'private model claim unexpectedly exposed'; END IF;
 IF has_function_privilege('service_role','reality_internal.observe_ppf_saved_request_deadline_v1(uuid,text)','execute')
  OR has_table_privilege('authenticated','reality_internal.ppf_saved_request_deadlines_v1','select')
  THEN RAISE EXCEPTION 'standalone deadline promoted ordinary caller authority'; END IF;
END $check$;
ROLLBACK;
