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
\ir ../sql/reality-ppf-saved-request-deadlines-v1.sql
INSERT INTO public.reality_chat_messages(id,user_id,conversation_id,request_id,role,content) VALUES
 ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002',
  '00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000004','user','synthetic saved objective');
DO $check$
DECLARE o uuid:='00000000-0000-0000-0000-000000000002'; s uuid:='00000000-0000-0000-0000-000000000001';
 id uuid:='00000000-0000-0000-0000-000000000005'; stale uuid:='00000000-0000-0000-0000-000000000006';
 h text; p jsonb; r text; first jsonb; replay jsonb;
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
 p:=reality_internal.confirm_ppf_saved_request_deadline_v1(o,s,stale,due,h,t);
 UPDATE public.reality_chat_messages AS m SET content='a revised objective' WHERE m.id=s;
 IF (reality_internal.read_exact_ppf_saved_request_deadline_v1(stale)->>'status') IS DISTINCT FROM 'SUPERSEDED' OR
   (reality_internal.observe_ppf_saved_request_deadline_v1(stale,p->>'expectation_receipt_sha256')->>'status')
     IS DISTINCT FROM 'EXPECTATION_SUPERSEDED' OR
  (SELECT count(*) FROM reality_internal.ppf_saved_request_deadlines_v1 WHERE observation IS NOT NULL)<>1
  THEN RAISE EXCEPTION 'superseded source produced an observation'; END IF;
 IF has_function_privilege('service_role','reality_internal.observe_ppf_saved_request_deadline_v1(uuid,text)','execute')
  OR has_table_privilege('authenticated','reality_internal.ppf_saved_request_deadlines_v1','select')
  THEN RAISE EXCEPTION 'standalone deadline promoted ordinary caller authority'; END IF;
END $check$;
ROLLBACK;
