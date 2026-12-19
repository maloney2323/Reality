\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.riley_unattended_repair_originals_v1(
 shift_id uuid,owner_id uuid,original_work_id text,issue_number int,issue_url text,
 shift_source_proof_sha256 text,requested_at timestamptz,later_settlement text
);
CREATE TABLE reality_internal.governed_original_install_reviews_v1(
 original_work_id text,attempt_id uuid,owner_id uuid,shift_id uuid,source_ref text,
 source_proof_sha256 text,created_at timestamptz,later_installation text
);
\i sql/reality-benchmark-ppf-historical-ledger-source-v1.sql
CREATE FUNCTION public.fixture_owner(n int) RETURNS uuid LANGUAGE sql AS
 $$SELECT ('00000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid$$;
CREATE FUNCTION public.fixture_hash(x text) RETURNS text LANGUAGE sql AS $$SELECT 'sha256:'||repeat(x,64)$$;
INSERT INTO reality_internal.riley_unattended_repair_originals_v1 VALUES
 (fixture_owner(1),fixture_owner(2),'work:'||repeat('3',32),14,'source-exact',fixture_hash('a'),'2025-11-14T00:17Z','outcome-must-not-leak'),
 (fixture_owner(1),fixture_owner(9),'work:'||repeat('3',32),14,'source-exact',fixture_hash('a'),'2025-11-14T00:17Z','other-owner');
INSERT INTO reality_internal.governed_original_install_reviews_v1 VALUES
 ('work:'||repeat('3',32),fixture_owner(4),fixture_owner(2),fixture_owner(1),'source-exact',fixture_hash('a'),'2025-11-15T00:06Z','install-must-not-leak'),
 ('work:'||repeat('3',32),fixture_owner(5),fixture_owner(2),fixture_owner(1),'source-exact',fixture_hash('a'),'2025-11-18T00:06Z','late-review');
INSERT INTO reality_internal.ppf_historical_ledger_pin_v1 VALUES
 (fixture_hash('b'),fixture_owner(2),fixture_owner(1),'work:'||repeat('3',32),fixture_owner(4),'source-exact',
  fixture_hash('a'),'2025-11-14T00:17Z','2025-11-15T00:06Z','2025-11-17T00:06Z',
  'dpl_FixturePinned111',repeat('c',40),clock_timestamp()+interval '5 minutes',NULL);
SET ROLE service_role;
DO $$
DECLARE r jsonb;
BEGIN
 r:=public.reality_read_exact_ppf_historical_ledger_v1(fixture_owner(2),fixture_hash('b'),'dpl_FixturePinned111',repeat('c',40));
 IF r->>'status' IS DISTINCT FROM 'EXACT_HISTORICAL_PPF_LEDGER_READ'
  OR r->'evidence'->>'source_review_attempt_id' IS DISTINCT FROM fixture_owner(4)::text
  OR r::text ~ 'must-not-leak|late-review|github-actions' THEN RAISE EXCEPTION 'incorrect projection';END IF;
 IF r IS DISTINCT FROM public.reality_read_exact_ppf_historical_ledger_v1(fixture_owner(2),fixture_hash('b'),'dpl_FixturePinned111',repeat('c',40))
 THEN RAISE EXCEPTION 'receipt not stable';END IF;
 IF public.reality_read_exact_ppf_historical_ledger_v1(fixture_owner(9),fixture_hash('b'),'dpl_FixturePinned111',repeat('c',40)) IS NOT NULL
  OR public.reality_read_exact_ppf_historical_ledger_v1(fixture_owner(2),fixture_hash('a'),'dpl_FixturePinned111',repeat('c',40)) IS NOT NULL
  OR public.reality_read_exact_ppf_historical_ledger_v1(fixture_owner(2),fixture_hash('b'),'dpl_FixtureSibling111',repeat('c',40)) IS NOT NULL
  OR public.reality_read_exact_ppf_historical_ledger_v1(fixture_owner(2),fixture_hash('b'),'dpl_FixturePinned111',repeat('d',40)) IS NOT NULL
 THEN RAISE EXCEPTION 'scope widened';END IF;
END $$;
RESET ROLE;
DO $$BEGIN
 IF has_function_privilege('authenticated','public.reality_read_exact_ppf_historical_ledger_v1(uuid,text,text,text)','EXECUTE')
  OR has_table_privilege('authenticated','reality_internal.ppf_historical_ledger_pin_v1','SELECT')
 THEN RAISE EXCEPTION 'source not private';END IF;
END $$;
DO $$BEGIN
 BEGIN
  UPDATE reality_internal.ppf_historical_ledger_pin_v1 SET original_work_id='work:'||repeat('4',32);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM='PPF_HISTORICAL_SCOPE_IMMUTABLE' THEN RETURN;END IF;RAISE;
 END;
 RAISE EXCEPTION 'historical source pin changed';
END $$;
UPDATE reality_internal.ppf_historical_ledger_pin_v1 SET revoked_at=clock_timestamp();
DO $$BEGIN
 IF public.reality_read_exact_ppf_historical_ledger_v1(fixture_owner(2),fixture_hash('b'),'dpl_FixturePinned111',repeat('c',40)) IS NOT NULL THEN RAISE EXCEPTION 'revoked source reused';END IF;
END $$;
SELECT 'EXACT_PRE_OUTCOME_LEDGER_PROJECTION_FENCED_NO_WRITES' AS result;
