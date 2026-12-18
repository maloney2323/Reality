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


-- Use exactly the persisted proof from an earlier revision, never model
-- text, a different source, or another owner's newer provider observation.
\ir ../supabase/migrations/20261216185500_universe_prior_claim_observation_v1.sql
\ir ../supabase/migrations/20261216185500_universe_prior_claim_observation_v1.sql
INSERT INTO reality_internal.employee_temporal_inquiries_v1
 (owner_id,employee,source_ref,evidence_sha256,claim_id,source_scan_at)
 VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Avery','https://github.com/example/repo/issues/1',
  'sha256:'||repeat('d',64),'cccccccc-cccc-4ccc-8ccc-ccccccccccc4',clock_timestamp());
-- A later same-source proof belongs to a different owner and cannot be used.
INSERT INTO reality_internal.employee_temporal_inquiries_v1
 (owner_id,employee,source_ref,evidence_sha256,source_scan_at,phase,provider_proof_sha256,provider_checked_at,
  finished_at,model_response_id,question,investigation,next_proof,recommendation)
 VALUES ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','Avery','https://github.com/example/repo/issues/1',
  'sha256:'||repeat('e',64),clock_timestamp(),'RECORDED','sha256:'||repeat('e',64),clock_timestamp(),
  clock_timestamp(),'resp_foreign_fixture','Another owner question','Another owner investigation','Another owner next proof','OWNER_REVIEW');

DO $test$
BEGIN
 IF has_function_privilege('anon','public.reality_read_claim_prior_inquiry_observation_v1(uuid,uuid)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_read_claim_prior_inquiry_observation_v1(uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'PRIOR_INQUIRY_INTERNAL_RPC_EXPOSED'; END IF;
END $test$;
SET ROLE service_role;
DO $test$
DECLARE history jsonb;
BEGIN
 history:=public.reality_read_claim_prior_inquiry_observation_v1(
  'cccccccc-cccc-4ccc-8ccc-ccccccccccc4','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
 IF history->>'status' IS DISTINCT FROM 'PRIOR_INQUIRY_PROVIDER_OBSERVATION_READ_ONLY'
 OR history->>'proof_ref' IS DISTINCT FROM 'sha256:'||repeat('b',64)
 OR history->>'prior_claim_id' IS DISTINCT FROM 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'
 OR history->>'execution_authorized' IS DISTINCT FROM 'false'
 OR history ?| array['question','investigation','next_proof']
 THEN RAISE EXCEPTION 'PRIOR_INQUIRY_SCOPE_OR_PROVENANCE_INVALID: %',history; END IF;
 IF public.reality_read_claim_prior_inquiry_observation_v1(
  'cccccccc-cccc-4ccc-8ccc-ccccccccccc4','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee') IS NOT NULL
 OR public.reality_read_claim_prior_inquiry_observation_v1(
  'cccccccc-cccc-4ccc-8ccc-ccccccccccc2','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') IS NOT NULL
 OR public.reality_read_claim_prior_inquiry_observation_v1(
  'cccccccc-cccc-4ccc-8ccc-ccccccccccc1','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') IS NOT NULL
 THEN RAISE EXCEPTION 'PRIOR_INQUIRY_READ_ESCAPED_LIVE_EXACT_SCOPE'; END IF;
END $test$;
RESET ROLE;
