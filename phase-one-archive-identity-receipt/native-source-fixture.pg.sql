\set ON_ERROR_STOP on
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE SCHEMA extensions;
CREATE SCHEMA vault;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE vault.decrypted_secrets(id uuid PRIMARY KEY,decrypted_secret text NOT NULL);
CREATE TABLE reality_internal.employee_discovery_observations_v1(
 owner_id uuid NOT NULL,source_identity text NOT NULL,employee text NOT NULL,source_ref text NOT NULL,evidence_sha256 text NOT NULL,
 source_family text NOT NULL,disposition text NOT NULL,first_discovered_at timestamptz NOT NULL,source_observed_at timestamptz NOT NULL,
 title text NOT NULL,qualified_job_created boolean NOT NULL DEFAULT false,shift_authorized boolean NOT NULL DEFAULT false,
 installation_authorized boolean NOT NULL DEFAULT false,production_changed boolean NOT NULL DEFAULT false);
ALTER TABLE reality_internal.employee_discovery_observations_v1 ENABLE ROW LEVEL SECURITY;
\ir benchmark-exact-archive-endpoint.sql
\ir ../../../phase-one-adaptive-composition/source-composition.sql
\ir ../../../phase-one-exact-revalidation-draft/source-scope-draft.sql
CREATE TEMP TABLE fixture_locators AS SELECT
 '10000000-0000-0000-8000-000000000001'::uuid AS source_owner,d.gen AS new_owner,
 gen_random_uuid() AS vault_id,gen_random_uuid() AS scope_key,gen_random_uuid() AS nonce,
 'sha256:'||repeat('1',64) AS inventory,'dpl_FrozenSourceFixture'::text AS deployment,
 'sha256:'||repeat('2',64) AS approval,'sha256:'||repeat('3',64) AS source_scope,
 floor(extract(epoch FROM clock_timestamp()))::bigint+40 AS expires
 FROM (SELECT gen_random_uuid() AS gen) d;
INSERT INTO reality_internal.employee_discovery_observations_v1(owner_id,source_identity,employee,source_ref,evidence_sha256,source_family,
 disposition,first_discovered_at,source_observed_at,title)
 SELECT f.source_owner,'fixture:'||x,'Quinn','https://example.test/'||x,'sha256:'||encode(sha256(convert_to(x::text,'UTF8')),'hex'),
 'FIXTURE',CASE WHEN x<=30 THEN 'NEEDS_CURRENT_VALIDATION' WHEN x<=64 THEN 'HISTORICAL_REVALIDATION_REQUIRED'
 WHEN x<=124 THEN 'SOURCE_NO_LONGER_CURRENT' ELSE 'SETTLED_NO_REPLAY' END,
 '2026-12-01 00:00:00Z'::timestamptz,'2026-11-30 22:00:00Z'::timestamptz,'synthetic' FROM fixture_locators f,generate_series(1,129)x;
INSERT INTO vault.decrypted_secrets SELECT vault_id,repeat('a',64) FROM fixture_locators;
WITH exact AS (
 SELECT jsonb_agg(jsonb_build_array('sha256:'||encode(sha256(convert_to(source_identity,'UTF8')),'hex'),
 evidence_sha256,source_family,disposition,first_discovered_at) ORDER BY source_identity) AS members
 FROM reality_internal.employee_discovery_observations_v1 WHERE source_identity<>'fixture:129')
INSERT INTO reality_internal.frozen_work_archive_source_binding_v1
 SELECT scope_key,source_owner,new_owner,inventory,deployment,'sha256:'||encode(sha256(convert_to(members::text,'UTF8')),'hex'),
 source_scope,vault_id,members,clock_timestamp(),clock_timestamp()+interval '15 minutes',NULL FROM fixture_locators,exact;
CREATE FUNCTION pg_temp.fixture_mac(a text,b uuid,c text,d text,e text,f uuid,g text,h uuid,i bigint) RETURNS text
 LANGUAGE sql AS $f$ SELECT encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-archive-request-v1',a,
 'hvkfreoagbrphwghjajw','txqgqqievsttobujcsli',b::text,c,d,e,f::text,coalesce(g,'-'),h::text,i::text),'UTF8'),decode(repeat('a',64),'hex'),'sha256'),'hex') $f$;
SELECT set_config('test.archive',jsonb_build_object('owner',f.new_owner,'inventory',f.inventory,'deployment',f.deployment,
 'manifest',b.manifest_sha256,'key',f.scope_key,'approval',f.approval,'nonce',f.nonce,'expiry',f.expires,
 'challenge',pg_temp.fixture_mac('challenge',f.new_owner,f.inventory,f.deployment,b.manifest_sha256,f.scope_key,NULL,f.nonce,f.expires),
 'export',pg_temp.fixture_mac('export',f.new_owner,f.inventory,f.deployment,b.manifest_sha256,f.scope_key,f.approval,f.nonce,f.expires))::text,false)
 FROM fixture_locators f,reality_internal.frozen_work_archive_source_binding_v1 b;
DO $acl$
BEGIN
 IF has_schema_privilege('anon','reality_internal','USAGE')
 OR has_column_privilege('anon','reality_internal.employee_discovery_observations_v1','source_identity','SELECT')
 OR has_function_privilege('anon','reality_internal.frozen_work_archive_dedicated_key_v1(uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'anon reached data or key directly'; END IF;
END $acl$;
BEGIN READ ONLY;
SET LOCAL ROLE anon;
DO $test$
DECLARE s jsonb:=current_setting('test.archive')::jsonb; a jsonb; e jsonb; repeat_e jsonb;
 owner uuid:=(s->>'owner')::uuid; key_id uuid:=(s->>'key')::uuid; nonce uuid:=(s->>'nonce')::uuid; expiry bigint:=(s->>'expiry')::bigint;
BEGIN
 a:=public.reality_work_archive_export_v1('challenge',owner,s->>'inventory',s->>'deployment',s->>'manifest',key_id,NULL,nonce,expiry,s->>'challenge');
 IF a#>>'{payload,status}' IS DISTINCT FROM 'SIGNED_ARCHIVE_CAPABILITY_CONFIRMED'
 OR a#>'{payload,archive_data_read}' IS DISTINCT FROM 'false'::jsonb OR a#>'{payload,members}' IS NOT NULL
 THEN RAISE EXCEPTION 'challenge returned data or failed'; END IF;
 IF public.reality_work_archive_export_v1('export',owner,s->>'inventory',s->>'deployment',s->>'manifest',key_id,s->>'approval',nonce,expiry,s->>'challenge') IS NOT NULL
 OR public.reality_work_archive_export_v1('export',owner,s->>'inventory',s->>'deployment',s->>'manifest',key_id,NULL,nonce,expiry,s->>'export') IS NOT NULL
 OR public.reality_work_archive_export_v1('export',owner,s->>'inventory','dpl_ForeignPreview',s->>'manifest',key_id,s->>'approval',nonce,expiry,s->>'export') IS NOT NULL
 OR public.reality_work_archive_export_v1('export',owner,s->>'inventory',s->>'deployment',s->>'manifest',key_id,
    s->>'approval',nonce,expiry+120,s->>'export') IS NOT NULL THEN RAISE EXCEPTION 'out-of-scope export admitted'; END IF;
 e:=public.reality_work_archive_export_v1('export',owner,s->>'inventory',s->>'deployment',s->>'manifest',key_id,s->>'approval',nonce,expiry,s->>'export');
 repeat_e:=public.reality_work_archive_export_v1('export',owner,s->>'inventory',s->>'deployment',s->>'manifest',key_id,s->>'approval',nonce,expiry,s->>'export');
 IF e#>>'{payload,status}' IS DISTINCT FROM 'SIGNED_FROZEN_WORK_ARCHIVE_EXPORTED' OR e IS DISTINCT FROM repeat_e
 OR jsonb_array_length(e#>'{payload,members}') IS DISTINCT FROM 128
 OR EXISTS (SELECT FROM jsonb_array_elements(e#>'{payload,members}') m WHERE m->>'source_identity'='fixture:129')
 THEN RAISE EXCEPTION 'signed export missed exact members or was not idempotent'; END IF;
END $test$;
ROLLBACK;
UPDATE reality_internal.employee_discovery_observations_v1 SET evidence_sha256='sha256:'||repeat('f',64)
 WHERE source_identity='fixture:1';
BEGIN READ ONLY;
SET LOCAL ROLE anon;
DO $drift$
DECLARE s jsonb:=current_setting('test.archive')::jsonb; p jsonb;
BEGIN
 p:=public.reality_work_archive_export_v1('export',(s->>'owner')::uuid,s->>'inventory',s->>'deployment',
     s->>'manifest',(s->>'key')::uuid,s->>'approval',(s->>'nonce')::uuid,(s->>'expiry')::bigint,s->>'export');
 IF p#>>'{payload,status}' IS DISTINCT FROM 'SIGNED_FROZEN_WORK_ARCHIVE_UNAVAILABLE'
 OR p#>'{payload,matched_count}' IS DISTINCT FROM '127'::jsonb OR p#>'{payload,members}' IS NOT NULL
 OR p#>'{payload,missing_original_member_hashes}' IS DISTINCT FROM
  jsonb_build_array('sha256:'||encode(sha256(convert_to('fixture:1','UTF8')),'hex'))
 OR p#>'{payload,execution_authorized}' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'drift not held with zero exported members'; END IF;
END $drift$;
ROLLBACK;
\ir ../../../phase-one-archive-identity-receipt/source.sql
UPDATE reality_internal.frozen_work_archive_source_binding_v1
 SET bound_at=clock_timestamp()-interval '30 minutes',expires_at=clock_timestamp()-interval '10 minutes';
DO $test$
DECLARE f fixture_locators%ROWTYPE; id uuid:=gen_random_uuid(); p jsonb; bad jsonb;
BEGIN
 SELECT * INTO f FROM fixture_locators;
 IF reality_internal.frozen_work_archive_dedicated_key_v1(f.scope_key) IS NOT NULL
  OR reality_internal.sign_frozen_work_archive_identities_v1(id) IS NOT NULL
  OR has_function_privilege('service_role','reality_internal.sign_frozen_work_archive_identities_v1(uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'expired export or unpermitted signer enabled'; END IF;
 INSERT INTO reality_internal.frozen_work_archive_identity_permit_v1
 (permit_id,key_id,prior_approval,prior_hold,member_ids,expires_at)
 VALUES(id,f.scope_key,f.approval,'sha256:'||repeat('b',64),
 jsonb_build_array('sha256:'||encode(sha256(convert_to('fixture:1','UTF8')),'hex')),clock_timestamp()+interval '5 minutes');
 p:=reality_internal.sign_frozen_work_archive_identities_v1(id);
 IF p#>>'{payload,purpose}' IS DISTINCT FROM 'reality-work-archive-identity-receipt-v1'
 OR p#>'{payload,evidence_access}' IS DISTINCT FROM 'false'::jsonb OR p#>'{payload,members}' IS NOT NULL
 OR p IS DISTINCT FROM reality_internal.sign_frozen_work_archive_identities_v1(id)
 OR reality_internal.frozen_work_archive_dedicated_key_v1(f.scope_key) IS NOT NULL
 THEN RAISE EXCEPTION 'identity receipt missing, nonidempotent, or enabled export'; END IF;
 UPDATE reality_internal.frozen_work_archive_identity_permit_v1 SET revoked_at=clock_timestamp() WHERE permit_id=id;
 IF reality_internal.sign_frozen_work_archive_identities_v1(id) IS NOT NULL THEN RAISE EXCEPTION 'revoked permit still signed'; END IF;
END $test$;
UPDATE reality_internal.frozen_work_archive_source_binding_v1 SET revoked_at=clock_timestamp();
BEGIN READ ONLY;
SET LOCAL ROLE anon;
DO $test$
DECLARE s jsonb:=current_setting('test.archive')::jsonb;
BEGIN
 IF public.reality_work_archive_export_v1('challenge',(s->>'owner')::uuid,s->>'inventory',s->>'deployment',s->>'manifest',
 (s->>'key')::uuid,NULL,(s->>'nonce')::uuid,(s->>'expiry')::bigint,s->>'challenge') IS NOT NULL
 THEN RAISE EXCEPTION 'revoked binding admitted'; END IF;
END $test$;
ROLLBACK;
