\set ON_ERROR_STOP on
\ir reality-isolate-ppf-release-consent-v1.pg.sql

-- Same column contracts as native Ledger. No standing owner grant is seeded.
CREATE TABLE reality_internal.external_business_observation_outbox_v1 (
 event_id uuid PRIMARY KEY, owner_id uuid, evidence_receipt_sha256 text, observation text,
 source_provider text, source_ref text, known_at timestamptz, effective_at timestamptz,
 provider_revision_sha256 text,intake_wake_sha256 text
);
CREATE TABLE reality_internal.external_observation_source_scope_v1 (
 scope_id uuid, scope_revision text, grant_activated_at timestamptz, expires_at timestamptz,
 event_id uuid PRIMARY KEY, owner_id uuid, evidence_receipt_sha256 text,
 source_system text, source_ref text, revoked_at timestamptz
);
CREATE TABLE reality_internal.owner_routine_delegations_v1 (
 owner_id uuid, activated_at timestamptz, scope text, enabled bool, expires_at timestamptz
);
CREATE TABLE reality_internal.calendar_evidence_wake_v1 (
 wake_sha256 text,channel_id uuid,envelope jsonb
);
CREATE TABLE reality_internal.calendar_evidence_watch_v1 (
 channel_id uuid,channel_revision text,grant_activated_at timestamptz,expires_at timestamptz,
 connection_id uuid,owner_id uuid,revoked_at timestamptz
);
CREATE TABLE reality_internal.external_outcome_source_allowance_v1 (
 owner_id uuid,target_observation_id uuid,target_receipt_sha256 text,source_grant_id uuid PRIMARY KEY,
 source_system text,source_ref text,target_claim_sha256 text,expires_at timestamptz,revoked_at timestamptz
);
CREATE TABLE reality_internal.external_universe_verified_readback_v1 (
 target_event_id uuid PRIMARY KEY, external_observation jsonb, verifier_readback jsonb,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE OR REPLACE FUNCTION reality_internal.read_external_observation_source_scope_v1(p_event uuid, p_owner uuid, p_receipt text)
 RETURNS TABLE(scope_id uuid, scope_revision text, grant_activated_at timestamp with time zone, expires_at timestamp with time zone, calendar_connection_id uuid)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a reality_internal.external_business_observation_outbox_v1%rowtype;
BEGIN
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 e
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.evidence_receipt_sha256=p_receipt;
 IF NOT FOUND THEN RETURN; END IF;
 IF a.source_provider='google-calendar' THEN
  RETURN QUERY SELECT w.channel_id,w.channel_revision,w.grant_activated_at,w.expires_at,w.connection_id
  FROM reality_internal.calendar_evidence_wake_v1 q
  JOIN reality_internal.calendar_evidence_watch_v1 w ON w.channel_id=q.channel_id
  WHERE q.wake_sha256=a.intake_wake_sha256 AND w.owner_id=a.owner_id
   AND q.envelope->>'channel_revision'=w.channel_revision AND w.revoked_at IS NULL
   AND w.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF w NOWAIT;
 ELSE
  RETURN QUERY SELECT b.scope_id,b.scope_revision,b.grant_activated_at,b.expires_at,NULL::uuid
  FROM reality_internal.external_observation_source_scope_v1 b
  WHERE b.event_id=a.event_id AND b.owner_id=a.owner_id AND b.source_system=a.source_provider
   AND b.source_ref=a.source_ref AND b.evidence_receipt_sha256=a.evidence_receipt_sha256
   AND pg_catalog.starts_with(a.source_ref,'provider:'||b.source_system||':')
   AND pg_catalog.length(a.source_ref)>pg_catalog.length('provider:'||b.source_system||':')
   AND b.revoked_at IS NULL AND b.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF b NOWAIT;
 END IF;
END $function$;

CREATE OR REPLACE FUNCTION reality_internal.record_external_outcome_under_allowance_v1(p_owner uuid, p_event uuid, p_proof jsonb, p_allowance jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE current_allowance jsonb;
BEGIN
 IF jsonb_typeof(p_proof) IS DISTINCT FROM 'object' OR jsonb_typeof(p_allowance) IS DISTINCT FROM 'object'
 THEN RETURN NULL; END IF;
 current_allowance:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_event,p_proof->>'target_receipt_sha256');
 IF current_allowance IS NULL OR current_allowance IS DISTINCT FROM p_allowance
  OR current_allowance->>'source_system' IS DISTINCT FROM p_proof->>'source_system'
  OR current_allowance->>'source_ref' IS DISTINCT FROM p_proof->>'source_ref'
  OR current_allowance->>'target_claim_sha256' IS DISTINCT FROM p_proof->>'target_claim_sha256'
 THEN RETURN NULL; END IF;
 RETURN reality_internal.record_independent_external_outcome_v1(p_owner,p_event,p_proof);
END $function$;

-- The normal reader's Chat scope is present but empty in this isolate fixture.
CREATE TABLE reality_internal.ppf_verified_experience_scope_v1 (
 owner_id uuid,chat_source_id uuid,chat_source_head text,target_event_id uuid,
 target_receipt_sha256 text,verifier_source_ref text,revoked_at timestamptz,valid_until timestamptz,
 approved_at timestamptz,approval_verifier_receipt_sha256 text,approval_source_scope_id uuid,
 approval_source_scope_revision text,approval_grant_activated_at timestamptz
);
\ir ../sql/reality-isolate-ppf-release-verifier-consent-v1.sql
\ir ../sql/reality-isolate-ppf-release-shared-experience-v1.sql

BEGIN;
DO $test$
DECLARE
 own uuid := '00000000-0000-0000-0000-000000000001';
 ev uuid := '00000000-0000-0000-0000-000000000200';
 grant_id uuid := '00000000-0000-0000-0000-000000000300';
 bind_key text;
 receipt text := 'sha256:'||repeat('a',64);
 preview_ref text := 'provider:reality-release:ppf-release-01:dpl_aBcDeFgHiJkLmNoPqRsTuv';
 check_ref text := 'provider:github-actions:maloney2323/Reality:101:1:103:'||repeat('f',40);
 other_ref text := 'provider:github-actions:maloney2323/Reality:101:2:103:'||repeat('f',40);
 claim text := 'GitHub Actions job 103 in run 101 attempt 1 passed for revision '||repeat('f',40)||'.';
 target jsonb;
 allowance jsonb;
 proof jsonb;
 saved jsonb;
 experience jsonb;
BEGIN
 INSERT INTO auth.users(id) VALUES (own);
 INSERT INTO reality_internal.isolate_ppf_release_source_review_v1 VALUES (
 'PPF-RELEASE-01',encode(sha256(convert_to('reality:rlt-01:scope-owner:v1|'||own::text,'UTF8')),'hex'),
 'dpl_aBcDeFgHiJkLmNoPqRsTuv',repeat('f',40),now()-interval '2 minutes',now()-interval '1 minute','101',1,'103');
 bind_key:=public.reality_read_isolate_ppf_release_source_review_v1(own,'PPF-RELEASE-01')->>'scope_fingerprint';
 INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES (
 ev,own,receipt,claim,'reality-release',preview_ref,now()-interval '1 second',now()-interval '1 minute',bind_key,receipt);
 INSERT INTO reality_internal.external_observation_source_scope_v1 VALUES (
 grant_id,bind_key,now(),now()+interval '30 minutes',ev,own,receipt,'reality-release',preview_ref,NULL);
 -- Standing authority must not override missing exact consent on this path.
 INSERT INTO reality_internal.owner_routine_delegations_v1 VALUES (
 own,now(),'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',true,now()+interval '1 hour');
 IF reality_internal.read_external_outcome_verification_target_v1(own,ev,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'standing permission admitted exact release';
 END IF;
 DELETE FROM reality_internal.owner_routine_delegations_v1;
 PERFORM reality_internal.isolate_ppf_release_consent_v1(own,'PPF-RELEASE-01',bind_key,'approve');
 IF reality_internal.read_external_outcome_verification_target_v1(own,ev,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'pre-consent observation admitted';
 END IF;
 UPDATE reality_internal.external_business_observation_outbox_v1 SET known_at=clock_timestamp(),observation='Vercel preview READY';
 IF reality_internal.read_external_outcome_verification_target_v1(own,ev,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'preview availability silently became an acceptance claim';
 END IF;
 UPDATE reality_internal.external_business_observation_outbox_v1 SET observation=claim;
 target:=reality_internal.read_external_outcome_verification_target_v1(own,ev,receipt);
 IF target IS NULL THEN RAISE EXCEPTION 'exact consent not recognized without standing authority'; END IF;
 INSERT INTO reality_internal.external_outcome_source_allowance_v1 VALUES (
 own,ev,receipt,grant_id,'github-actions',other_ref,target->>'target_claim_sha256',now()+interval '30 minutes',NULL);
 IF reality_internal.read_exact_external_outcome_allowance_v1(own,ev,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'other run attempt admitted';
 END IF;
 UPDATE reality_internal.external_outcome_source_allowance_v1 SET source_ref=check_ref;
 allowance:=reality_internal.read_exact_external_outcome_allowance_v1(own,ev,receipt);
 IF allowance IS NULL THEN RAISE EXCEPTION 'exact GitHub allowance missing'; END IF;
 IF reality_internal.read_isolate_ppf_release_verified_experience_v1(own,ev,receipt,bind_key,clock_timestamp()) IS NOT NULL THEN
  RAISE EXCEPTION 'unverified result was exposed as experience';
 END IF;
 proof:=jsonb_build_object('schema','reality-independent-outcome-source-readback-v1',
  'owner_id',own,'target_observation_id',ev,'target_receipt_sha256',receipt,'source_ref',check_ref,
  'source_system','github-actions','source_receipt_sha256','sha256:'||repeat('b',64),
  'read_only',true,'source_read_authorized',true,'execution_authorized',false,
  'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'target_claim_sha256',target->>'target_claim_sha256','outcome_check','CONTRADICTS');
 saved:=reality_internal.record_external_outcome_under_allowance_v1(own,ev,proof,allowance);
 IF (saved->>'disposition') IS DISTINCT FROM 'DISPROVEN' OR
    saved IS DISTINCT FROM reality_internal.record_external_outcome_under_allowance_v1(own,ev,proof,allowance) THEN
  RAISE EXCEPTION 'existing verifier did not save and replay the exact claim';
 END IF;
 experience:=reality_internal.read_isolate_ppf_release_verified_experience_v1(own,ev,receipt,bind_key,clock_timestamp());
 IF experience IS NULL OR ((experience->'verification')-'known_at'::text) IS DISTINCT FROM saved
    OR experience->'observation'->>'claim' IS DISTINCT FROM claim
    OR reality_internal.read_isolate_ppf_release_verified_experience_v1(own,ev,receipt,bind_key,
       (experience->'verification'->>'known_at')::timestamptz-interval '1 microsecond') IS NOT NULL
    OR reality_internal.read_isolate_ppf_release_verified_experience_v1(own,ev,receipt,repeat('f',64),clock_timestamp()) IS NOT NULL
    OR reality_internal.read_isolate_ppf_release_verified_experience_v1(grant_id,ev,receipt,bind_key,clock_timestamp()) IS NOT NULL
    OR has_function_privilege('service_role',
     'reality_internal.read_isolate_ppf_release_verified_experience_v1(uuid,uuid,text,text,timestamptz)','EXECUTE')
 THEN RAISE EXCEPTION 'experience did not preserve exact claim, authority or knowledge cutoff'; END IF;
 IF reality_internal.read_ppf_verified_experiences_v1(own,clock_timestamp(),grant_id,bind_key,NULL,NULL,'reality-release')
       IS DISTINCT FROM jsonb_build_array(experience)
  OR reality_internal.read_ppf_verified_experiences_v1(own,clock_timestamp(),ev,bind_key,NULL,NULL,'reality-release')<>'[]'
  OR reality_internal.read_ppf_verified_experiences_v1(own,clock_timestamp(),grant_id,bind_key,ev,receipt,'reality-release')<>'[]'
  OR reality_internal.read_ppf_verified_experiences_v1(own,clock_timestamp(),grant_id,bind_key,NULL,NULL,'google-calendar')<>'[]'
 THEN RAISE EXCEPTION 'shared PPF reader did not isolate the exact release experience'; END IF;
 IF reality_internal.record_external_outcome_under_allowance_v1(own,ev,
   jsonb_set(proof,'{source_ref}',to_jsonb(other_ref)),allowance) IS NOT NULL THEN
  RAISE EXCEPTION 'mismatched proof admitted';
 END IF;
 PERFORM reality_internal.isolate_ppf_release_consent_v1(own,'PPF-RELEASE-01',bind_key,'revoke');
 IF reality_internal.read_exact_external_outcome_allowance_v1(own,ev,receipt) IS NOT NULL OR
    reality_internal.read_isolate_ppf_release_verified_experience_v1(own,ev,receipt,bind_key,clock_timestamp()) IS NOT NULL OR
    reality_internal.record_external_outcome_under_allowance_v1(own,ev,proof,allowance) IS NOT NULL OR
    reality_internal.read_ppf_verified_experiences_v1(own,clock_timestamp(),grant_id,bind_key,NULL,NULL,'reality-release')<>'[]' OR
    (SELECT count(*) FROM reality_internal.external_universe_verified_readback_v1)<>1 THEN
  RAISE EXCEPTION 'revocation failed to fence reads and new writes while preserving historical proof';
 END IF;
 -- Existing non-PPF sources continue to use the unchanged standing rule.
 UPDATE reality_internal.external_business_observation_outbox_v1 SET source_ref='provider:reality-release:legacy';
 UPDATE reality_internal.external_observation_source_scope_v1 SET source_ref='provider:reality-release:legacy';
 IF reality_internal.read_external_outcome_verification_target_v1(own,ev,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'non-PPF source bypassed its standing grant';
 END IF;
 INSERT INTO reality_internal.owner_routine_delegations_v1 VALUES (
 own,now(),'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',true,now()+interval '1 hour');
 IF reality_internal.read_external_outcome_verification_target_v1(own,ev,receipt) IS NULL THEN
  RAISE EXCEPTION 'existing source no longer honors its standing grant';
 END IF;
 RAISE NOTICE 'Exact release target, allowance, outcome and revocation verified, with no standing grant';
END;
$test$;
ROLLBACK;
