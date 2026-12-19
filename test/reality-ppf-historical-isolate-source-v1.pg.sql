\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)
 RETURNS jsonb LANGUAGE sql AS $$SELECT '{"status":"fixture-native-verifier-only"}'::jsonb$$;
\i sql/reality-isolate-ppf-historical-source-authority-v1.sql
CREATE FUNCTION public.fixture_owner(n int) RETURNS uuid LANGUAGE sql AS
 $$SELECT ('00000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid$$;
CREATE FUNCTION public.fixture_hash(x text) RETURNS text LANGUAGE sql AS $$SELECT 'sha256:'||repeat(x,64)$$;
INSERT INTO reality_internal.isolate_ppf_historical_source_scope_v1
 (scope_fingerprint,review_fingerprint,owner_id,qualification_deployment_id,qualification_revision,
  source_kind,verifier_target,verifier_receipt,verifier_allowance,verifier_source_ref,expires_at)
VALUES (fixture_hash('a'),fixture_hash('b'),fixture_owner(2),'dpl_FixturePinned111',repeat('c',40),'ledger',
  NULL,NULL,NULL,NULL,clock_timestamp()+interval '40 minutes'),
 (fixture_hash('d'),fixture_hash('b'),fixture_owner(2),'dpl_FixturePinned111',repeat('c',40),'acceptance',
  fixture_owner(4),fixture_hash('e'),fixture_owner(5),'provider:github-actions:fixture',clock_timestamp()+interval '40 minutes');
CREATE FUNCTION public.fixture_action(kind text,mode text,owner int DEFAULT 2) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.reality_isolate_ppf_historical_source_grant_v1(fixture_owner(owner),fixture_hash('b'),
  CASE kind WHEN 'ledger' THEN fixture_hash('a') ELSE fixture_hash('d') END,'dpl_FixturePinned111',repeat('c',40),kind,mode)
$$;
SET ROLE service_role;
DO $$
DECLARE a jsonb;v jsonb;
BEGIN
 IF fixture_action('ledger','approve',9) IS NOT NULL THEN RAISE EXCEPTION 'other owner approved';END IF;
 IF fixture_action('ledger','inspect')->>'status' IS DISTINCT FROM 'AVAILABLE' THEN RAISE EXCEPTION 'scope unavailable';END IF;
 a:=fixture_action('ledger','approve');
 IF a->>'status' IS DISTINCT FROM 'CURRENT' OR a->>'performed_source_read' IS DISTINCT FROM 'false'
  OR (a->>'expires_at')::timestamptz>clock_timestamp()+interval '30 minutes'
  OR a IS DISTINCT FROM fixture_action('ledger','approve')
  OR fixture_action('acceptance','read')->>'status' IS DISTINCT FROM 'AVAILABLE' THEN RAISE EXCEPTION 'nonexact consent';END IF;
 v:=fixture_action('acceptance','approve');
 IF (v->>'grant_id') IS NOT DISTINCT FROM (a->>'grant_id') THEN RAISE EXCEPTION 'merged grant';END IF;
 IF public.reality_isolate_ppf_historical_outcome_v1(fixture_owner(2),fixture_hash('b'),fixture_hash('d'),
  'dpl_FixturePinned111',repeat('c',40),(v->>'grant_id')::uuid,'fixture',
  fixture_owner(8),fixture_hash('e'),'target','{}') IS NOT NULL THEN RAISE EXCEPTION 'wrong target admitted';END IF;
 IF public.reality_isolate_ppf_historical_outcome_v1(fixture_owner(2),fixture_hash('b'),fixture_hash('d'),
  'dpl_FixturePinned111',repeat('c',40),(v->>'grant_id')::uuid,'fixture',
  fixture_owner(4),fixture_hash('e'),'target','{}')->>'status' IS DISTINCT FROM 'fixture-native-verifier-only'
 THEN RAISE EXCEPTION 'native verifier not reached';END IF;
 IF fixture_action('acceptance','revoke')->>'status' IS DISTINCT FROM 'REVOKED'
  OR fixture_action('acceptance','approve')->>'status' IS DISTINCT FROM 'REVOKED'
  OR fixture_action('ledger','read')->>'status' IS DISTINCT FROM 'CURRENT'
  OR public.reality_isolate_ppf_historical_outcome_v1(fixture_owner(2),fixture_hash('b'),fixture_hash('d'),
  'dpl_FixturePinned111',repeat('c',40),(v->>'grant_id')::uuid,'fixture',
  fixture_owner(4),fixture_hash('e'),'target','{}') IS NOT NULL THEN RAISE EXCEPTION 'revocation unsafe';END IF;
END $$;
RESET ROLE;
DO $$BEGIN
 IF has_table_privilege('service_role','reality_internal.isolate_ppf_historical_source_choice_v1','UPDATE') THEN
 RAISE EXCEPTION 'grant may not be modified directly';END IF;
END $$;
DO $$BEGIN
 BEGIN
  UPDATE reality_internal.isolate_ppf_historical_source_scope_v1 SET qualification_revision=repeat('f',40);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM='PPF_HISTORICAL_SCOPE_IMMUTABLE' THEN RETURN;END IF;RAISE;
 END;
 RAISE EXCEPTION 'historical isolate scope replaced';
END $$;
UPDATE reality_internal.isolate_ppf_historical_source_choice_v1 SET approved_at=clock_timestamp()-interval '35 minutes',
 expires_at=clock_timestamp()-interval '10 minutes' WHERE scope_fingerprint=fixture_hash('a');
SET ROLE service_role;
DO $$BEGIN
 IF fixture_action('ledger','read')->>'status' IS DISTINCT FROM 'EXPIRED'
  OR fixture_action('ledger','approve')->>'status' IS DISTINCT FROM 'EXPIRED' THEN RAISE EXCEPTION 'expired renewed';END IF;
END $$;
SELECT 'TWO_DISTINCT_EXACT_CHAT_SCOPES_CURRENT_REVOKED_EXPIRED' AS result;
