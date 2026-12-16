-- Disposable PostgreSQL only. Exercise the real record RPC, not a mock.
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role BYPASSRLS;
CREATE SCHEMA reality_internal;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
CREATE TABLE public.universe_events (
 event_id uuid PRIMARY KEY, continuity_root_id uuid NOT NULL,
 worldline_id uuid NOT NULL, payload jsonb NOT NULL
);
GRANT SELECT ON public.universe_events TO service_role;
CREATE TABLE reality_internal.next_week_employee_source_snapshots_v1(placeholder integer);
\ir ../supabase/migrations/20261116_unified_employee_discovery_observations_v1.sql
\ir ../supabase/migrations/20261117_dynamic_employee_temporal_inquiries_v1.sql
\ir ../supabase/migrations/20261216162100_employee_inquiry_atomic_objective_basis_v1.sql
\ir ../supabase/migrations/20261216162100_employee_inquiry_atomic_objective_basis_v1.sql

INSERT INTO reality_internal.employee_discovery_role_coverage_v1
 (owner_id,employee,last_scan_id,candidate_source_count,historical_source_count,settled_source_count,coverage_state)
 VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Avery',gen_random_uuid(),3,0,0,'CURRENT_PROOF_REQUIRED');
INSERT INTO reality_internal.employee_discovery_observations_v1
 (owner_id,source_identity,employee,source_family,source_ref,evidence_sha256,title,disposition,source_observed_at,last_scan_id)
 SELECT 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','source:fixture:'||id,'Avery','GITHUB_ISSUE',
  'https://github.com/example/repo/issues/'||id,'sha256:'||repeat('a',64),
  'Fixture observation','NEEDS_CURRENT_VALIDATION',clock_timestamp(),gen_random_uuid()
 FROM generate_series(1,3) id;
INSERT INTO reality_internal.employee_temporal_inquiries_v1
 (owner_id,employee,source_ref,evidence_sha256,claim_id,source_scan_at)
 SELECT owner_id,employee,source_ref,evidence_sha256,
 ('cccccccc-cccc-4ccc-8ccc-ccccccccccc'||right(source_ref,1))::uuid,clock_timestamp()
 FROM reality_internal.employee_discovery_observations_v1;
INSERT INTO public.universe_events
 VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', :'mission_root', :'mission_root',
 '{"event_type":"AUTHORITATIVE_USER_GOAL_TRANSITION","goal_id":"user-goal:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","principal_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","operation":"SET_ACTIVE"}');

CREATE FUNCTION public.fixture_record_inquiry(integer) RETURNS jsonb LANGUAGE sql AS $test$
 SELECT public.reality_record_owner_employee_time_inquiry_v1(
  ('cccccccc-cccc-4ccc-8ccc-ccccccccccc'||$1)::uuid,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'sha256:'||repeat('b',64),clock_timestamp(),'resp_fixture',
  'What options does the evidence support?','Source-specific support is still provisional.',
  'Independently confirm the source evidence.','OWNER_REVIEW',NULL,
  'user-goal:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',1,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1')
$test$;

SET ROLE service_role;
DO $test$
DECLARE receipt jsonb;
BEGIN
 receipt:=public.fixture_record_inquiry(1);
 IF receipt->>'status'<>'EMPLOYEE_INQUIRY_DURABLY_RECORDED' OR
   receipt->>'mission_revision'<>'1' OR receipt->>'execution_authorized'<>'false' THEN
  RAISE EXCEPTION 'FRESH_BASIS_NOT_RECORDED: %',receipt;END IF;
 BEGIN
  PERFORM public.fixture_record_inquiry(1);
  RAISE EXCEPTION 'REPLAY_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'TIME_INQUIRY_STALE_OR_REPLAYED_CLAIM' THEN RAISE;END IF;
 END;
END $test$;
RESET ROLE;

UPDATE reality_internal.employee_discovery_observations_v1 SET evidence_sha256='sha256:'||repeat('c',64)
 WHERE source_ref='https://github.com/example/repo/issues/3';
SET ROLE service_role;
DO $test$
BEGIN
 BEGIN
  PERFORM public.fixture_record_inquiry(3);
  RAISE EXCEPTION 'STALE_EVIDENCE_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'TIME_INQUIRY_STALE_OR_REPLAYED_CLAIM' THEN RAISE;END IF;
 END;
END $test$;
RESET ROLE;

INSERT INTO public.universe_events
 VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', :'mission_root', :'mission_root',
 '{"event_type":"AUTHORITATIVE_USER_GOAL_TRANSITION","goal_id":"user-goal:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","principal_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","operation":"PAUSE"}');
SET ROLE service_role;
DO $test$
BEGIN
 BEGIN
  PERFORM public.fixture_record_inquiry(2);
  RAISE EXCEPTION 'SUPERSEDED_MISSION_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'TIME_INQUIRY_OBJECTIVE_CHANGED_AT_RECORDING' THEN RAISE;END IF;
 END;
 IF (SELECT count(*) FROM reality_internal.employee_temporal_inquiries_v1 WHERE phase='RECORDED')<>1
 THEN RAISE EXCEPTION 'WITHHELD_INQUIRY_CHANGED_LEDGER';END IF;
END $test$;
RESET ROLE;
