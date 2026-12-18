\set ON_ERROR_STOP on
BEGIN;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA reality_internal;
CREATE TABLE public.reality_chat_messages (
 id uuid primary key,user_id uuid,conversation_id uuid,request_id uuid,
 role text,created_at timestamptz,content text
);
\ir ../sql/reality-ppf-saved-request-deadlines-v1.sql
\ir ../sql/reality-ppf-saved-request-deadlines-v1.sql
DO $test$
DECLARE
 owner_a uuid:='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
 owner_b uuid:='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
 source_a uuid:='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
 source_b uuid:='dddddddd-dddd-4ddd-8ddd-dddddddddddd';
 deadline_a uuid:='eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
 deadline_b uuid:='ffffffff-ffff-4fff-8fff-ffffffffffff';
 before_time timestamptz:=clock_timestamp()-interval '2 hours';
 due_time timestamptz:=clock_timestamp()-interval '1 hour';
 a jsonb; b jsonb; saved jsonb; edition text;
BEGIN
 INSERT INTO public.reality_chat_messages VALUES
 (source_a,owner_a,gen_random_uuid(),gen_random_uuid(),'user',before_time,'private content of A'),
 (source_b,owner_b,gen_random_uuid(),gen_random_uuid(),'user',before_time,'private content of B');
 edition:=reality_internal.ppf_saved_request_deadline_head_v1(owner_a,source_a);
 a:=reality_internal.confirm_ppf_saved_request_deadline_v1(owner_a,source_a,deadline_a,due_time,edition,before_time);
 b:=reality_internal.confirm_ppf_saved_request_deadline_v1(owner_b,source_b,deadline_b,due_time,
  reality_internal.ppf_saved_request_deadline_head_v1(owner_b,source_b),before_time);
 saved:=reality_internal.observe_ppf_saved_request_deadline_v1(deadline_a,a->>'expectation_receipt_sha256');
 IF saved->>'status' IS DISTINCT FROM 'OBSERVATION_RECORDED' OR b IS NULL THEN
  RAISE EXCEPTION 'FIXTURE_DEADLINE_PROOF_MISSING';
 END IF;
 IF has_function_privilege('anon','public.reality_read_owner_universe_time_observations_v1(uuid)','EXECUTE')
  OR has_function_privilege('authenticated','public.reality_read_owner_universe_time_observations_v1(uuid)','EXECUTE')
  OR has_table_privilege('service_role','reality_internal.ppf_saved_request_deadlines_v1','SELECT') THEN
  RAISE EXCEPTION 'OWNER_TIME_READER_TOO_BROAD';
 END IF;
 SET LOCAL ROLE service_role;
 a:=public.reality_read_owner_universe_time_observations_v1(owner_a);
 b:=public.reality_read_owner_universe_time_observations_v1(owner_b);
 RESET ROLE;
 IF jsonb_array_length(a->'observations') IS DISTINCT FROM 1 OR a::text LIKE '%private content%'
  OR a #>> '{observations,0,source_id}' IS DISTINCT FROM source_a::text
  OR a #>> '{observations,0,source_current}' IS DISTINCT FROM 'true'
  OR a #>> '{observations,0,observation_receipt_sha256}' IS DISTINCT FROM saved->>'receipt'
  OR a #>> '{observations,0,known_at}' IS DISTINCT FROM saved->>'observedAt'
  OR a->>'model_inquiry_authorized' IS DISTINCT FROM 'false'
  OR jsonb_array_length(b->'observations') IS DISTINCT FROM 1
  OR b #>> '{observations,0,source_id}' IS DISTINCT FROM source_b::text
  OR b #> '{observations,0,observation_receipt_sha256}' IS DISTINCT FROM 'null'::jsonb
  THEN RAISE EXCEPTION 'OWNER_TIME_SCOPE_OR_OBSERVATION_NOT_PRESERVED'; END IF;
 UPDATE public.reality_chat_messages SET content='corrected source' WHERE id=source_a;
 a:=public.reality_read_owner_universe_time_observations_v1(owner_a);
 IF a #>> '{observations,0,source_current}' IS DISTINCT FROM 'false'
  OR a #>> '{observations,0,observation_receipt_sha256}' IS DISTINCT FROM saved->>'receipt'
  OR a #>> '{observations,0,known_at}' IS DISTINCT FROM saved->>'observedAt'
  THEN RAISE EXCEPTION 'SOURCE_REVISION_REWROTE_PRIOR_TIME_OBSERVATION'; END IF;
END $test$;
ROLLBACK;
