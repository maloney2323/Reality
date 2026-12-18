\set ON_ERROR_STOP on
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE SCHEMA reality_internal;
\ir ../supabase/migrations/20261218010329_bind_isolated_ppf_release_source_review.sql
\ir ../sql/reality-isolate-ppf-release-consent-v1.sql

BEGIN;
INSERT INTO auth.users(id) VALUES ('00000000-0000-0000-0000-000000000001'),('00000000-0000-0000-0000-000000000002');
INSERT INTO reality_internal.isolate_ppf_release_source_review_v1 (
 review_id,owner_binding_sha256,deployment_id,revision,ready_at,read_at,run_id,run_attempt,job_id
) VALUES ('PPF-RELEASE-01',encode(sha256(convert_to(
 'reality:rlt-01:scope-owner:v1|00000000-0000-0000-0000-000000000001','UTF8')),'hex'),
 'dpl_aBcDeFgHiJkLmNoPqRsTuv',repeat('f',40),now()-interval '2 minutes',now()-interval '1 minute',
 '101',1,'103');

DO $test$
DECLARE
 owner_id uuid := '00000000-0000-0000-0000-000000000001';
 other_id uuid := '00000000-0000-0000-0000-000000000002';
 review_id text := 'PPF-RELEASE-01';
 action_fn text := 'reality_internal.isolate_ppf_release_consent_v1(uuid,text,text,text)';
 fp text;
 first_result jsonb;
 attempt jsonb;
 role_name text;
BEGIN
 fp:=public.reality_read_isolate_ppf_release_source_review_v1(owner_id,review_id)->>'scope_fingerprint';
 IF fp IS NULL THEN RAISE EXCEPTION 'fixture source was not found'; END IF;
 FOREACH role_name IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
  IF has_function_privilege(role_name,action_fn,'EXECUTE') OR
     has_table_privilege(role_name,'reality_internal.isolate_ppf_release_consent_v1','INSERT,UPDATE') THEN
   RAISE EXCEPTION 'unwired writer exposed to %',role_name;
  END IF;
 END LOOP;
 IF reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,fp,'read') IS NOT NULL OR
    reality_internal.isolate_ppf_release_consent_v1(other_id,review_id,fp,'approve') IS NOT NULL OR
    reality_internal.isolate_ppf_release_consent_v1(owner_id,'RLT-01',fp,'approve') IS NOT NULL OR
    reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,'sha256:'||repeat('0',64),'approve') IS NOT NULL OR
    reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,fp,'execute') IS NOT NULL THEN
  RAISE EXCEPTION 'invalid scope admitted';
 END IF;
 UPDATE reality_internal.isolate_ppf_release_source_review_v1 SET run_attempt=2;
 IF reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,fp,'approve') IS NOT NULL THEN
  RAISE EXCEPTION 'stale reviewed run attempt admitted';
 END IF;
 UPDATE reality_internal.isolate_ppf_release_source_review_v1 SET run_attempt=1;
 first_result:=reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,fp,'approve');
 IF (first_result->>'status') IS DISTINCT FROM 'EXACT_SCOPE_CONSENT_RECORDED'
    OR NOT (first_result @> '{"source_read_authorized":false,"observation_admitted":false,"execution_authorized":false,"installation_authorized":false,"model_inquiry_authorized":false,"shift_started":false,"production_changed":false}') THEN
  RAISE EXCEPTION 'wrong consent result or unexpected authority';
 END IF;
 attempt:=reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,fp,'approve');
 IF attempt IS DISTINCT FROM first_result THEN RAISE EXCEPTION 'replay renewed consent'; END IF;
 UPDATE reality_internal.isolate_ppf_release_consent_v1
   SET approved_at=now()-interval '31 minutes',expires_at=now()-interval '1 minute';
 attempt:=reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,fp,'approve');
 IF (attempt->>'status') IS DISTINCT FROM 'EXPIRED' THEN RAISE EXCEPTION 'expired consent revived'; END IF;
 attempt:=reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,fp,'revoke');
 IF (attempt->>'status') IS DISTINCT FROM 'REVOKED' OR
    attempt IS DISTINCT FROM reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,fp,'approve') OR
    attempt IS DISTINCT FROM reality_internal.isolate_ppf_release_consent_v1(owner_id,review_id,fp,'read') THEN
  RAISE EXCEPTION 'revocation did not survive replay';
 END IF;
 IF (SELECT count(*) FROM reality_internal.isolate_ppf_release_consent_v1)<>1 THEN
  RAISE EXCEPTION 'duplicate consent record';
 END IF;
 RAISE NOTICE 'Exact release consent: owner, current attempt, no side effects, expiry, and revocation verified';
END;
$test$;
ROLLBACK;
