\set ON_ERROR_STOP on
\ir reality-isolate-ppf-release-verifier-consent-v1.pg.sql
CREATE TABLE reality_internal.isolate_external_outcome_verifier_v1 (
 capability_sha256 text PRIMARY KEY, source_grant_id uuid NOT NULL
  REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id),
 expires_at timestamptz NOT NULL, revoked_at timestamptz
);
ALTER TABLE reality_internal.external_business_observation_outbox_v1
 ADD COLUMN private_provider_event_id text;
\ir ../sql/reality-isolate-ppf-release-admission-v1.sql
\ir ../sql/reality-isolate-ppf-release-chat-handoff-v1.sql
CREATE TABLE reality_internal.external_universe_inquiry_v1 (
 event_id uuid PRIMARY KEY REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 claim_id uuid NOT NULL, claim_until timestamptz NOT NULL, source_scope_id uuid,
 source_scope_revision text, grant_activated_at timestamptz, receipt jsonb
);
\ir ../sql/reality-isolate-ppf-release-verifier-experience-return-v1.sql
BEGIN;
CREATE TEMP TABLE proof_experience_export(value jsonb);
DO $test$
DECLARE
 own uuid := '00000000-0000-0000-0000-000000000001';
 other uuid := '00000000-0000-0000-0000-000000000002';
 auth_key text := repeat('a',64);
 key text; first jsonb; again jsonb; ev uuid; rc text; a jsonb;
 proof jsonb; saved jsonb; requested jsonb; projected jsonb; held jsonb;
 cap text:=repeat('b',64);
BEGIN
 INSERT INTO auth.users(id) VALUES(own),(other);
 INSERT INTO reality_internal.isolate_ppf_release_source_review_v1
  (review_id,owner_binding_sha256,deployment_id,revision,ready_at,read_at,run_id,run_attempt,job_id)
 VALUES ('PPF-RELEASE-01',encode(sha256(convert_to('reality:rlt-01:scope-owner:v1|'||own::text,'UTF8')),'hex'),
  'dpl_aBcDeFgHiJkLmNoPqRsTuv',repeat('f',40),now()-interval '2 minutes',now()-interval '1 minute','101',1,'103');
 key:=public.reality_read_isolate_ppf_release_source_review_v1(own,'PPF-RELEASE-01')->>'scope_fingerprint';
 IF has_function_privilege('service_role','reality_internal.admit_isolate_ppf_release_consent_v1(uuid,text,text)','EXECUTE')
  OR reality_internal.admit_isolate_ppf_release_consent_v1(own,key,'approve') IS NOT NULL
  OR (SELECT count(*) FROM reality_internal.isolate_ppf_release_consent_v1)<>0 THEN
  RAISE EXCEPTION 'unqualified verifier opened admission';
 END IF;
 UPDATE reality_internal.isolate_ppf_release_source_review_v1
 SET verifier_capability_sha256='sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'),verifier_ready_until=now()+interval '2 hours',
  chat_attestation_sha256='sha256:'||encode(sha256(convert_to(auth_key,'UTF8')),'hex');
 IF has_function_privilege('authenticated','public.reality_isolate_ppf_release_handoff_v1(text,uuid,text,text)','EXECUTE')
  OR public.reality_isolate_ppf_release_handoff_v1(repeat('e',64),own,key,'approve') IS NOT NULL
 THEN RAISE EXCEPTION 'untrusted Chat transport admitted'; END IF;
 IF reality_internal.admit_isolate_ppf_release_consent_v1(other,key,'approve') IS NOT NULL
  OR reality_internal.admit_isolate_ppf_release_consent_v1(own,'sha256:'||repeat('1',64),'approve') IS NOT NULL
  OR reality_internal.admit_isolate_ppf_release_consent_v1(own,key,'read') IS NOT NULL
  OR (SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1)<>0 THEN
  RAISE EXCEPTION 'read, wrong owner or wrong scope opened admission';
 END IF;
 IF public.reality_isolate_ppf_release_handoff_v1(auth_key,own,key,'inspect')->'owner_approval_ready' IS DISTINCT FROM 'true'::jsonb
  OR public.reality_isolate_ppf_release_handoff_v1(auth_key,other,key,'inspect') IS NOT NULL
  OR public.reality_isolate_ppf_release_handoff_v1(auth_key,own,'sha256:'||repeat('0',64),'inspect') IS NOT NULL
  OR EXISTS(SELECT 1 FROM reality_internal.isolate_ppf_release_consent_v1)
  OR EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1) THEN
  RAISE EXCEPTION 'readiness inspection leaked scope or admitted work'; END IF;
 first:=public.reality_isolate_ppf_release_handoff_v1(auth_key,own,key,'approve');
 IF (first->>'status') IS DISTINCT FROM 'EXACT_RELEASE_VERIFIER_HANDOFF_SAVED'
  OR NOT (first @> '{"model_inquiry_authorized":false,"execution_authorized":false,"installation_authorized":false,"shift_started":false,"production_changed":false}') THEN
  RAISE EXCEPTION 'missing or overbroad handoff';
 END IF;
 IF public.reality_isolate_ppf_release_handoff_v1(auth_key,own,key,'inspect')->'owner_approval_ready' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'consumed exact approval was offered again'; END IF;
 ev:=(first->'notice'->>'target_observation_id')::uuid;
 rc:=first->'notice'->>'target_receipt_sha256';
 a:=reality_internal.read_exact_external_outcome_allowance_v1(own,ev,rc);
 IF (a->>'source_ref') IS DISTINCT FROM 'provider:github-actions:maloney2323/Reality:101:1:103:'||repeat('f',40)
  OR (SELECT count(*) FROM reality_internal.owner_routine_delegations_v1)<>0
  OR EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 WHERE effective_at IS NOT NULL)
 THEN RAISE EXCEPTION 'wrong verifier source, effective time, or authority'; END IF;
 again:=reality_internal.admit_isolate_ppf_release_consent_v1(own,key,'read');
 IF first IS DISTINCT FROM again
  OR first IS DISTINCT FROM reality_internal.admit_isolate_ppf_release_consent_v1(own,key,'approve')
  OR (SELECT count(*) FROM reality_internal.external_observation_source_scope_v1)<>1
  OR (SELECT count(*) FROM reality_internal.external_outcome_source_allowance_v1)<>1
  OR (SELECT count(*) FROM reality_internal.isolate_external_outcome_verifier_v1)<>1 THEN
  RAISE EXCEPTION 'recovery changed or duplicated notice';
 END IF;
 proof:=jsonb_build_object('schema','reality-independent-outcome-source-readback-v1',
   'owner_id',own,'target_observation_id',ev,'target_receipt_sha256',rc,'source_ref',a->>'source_ref',
   'source_system','github-actions','source_receipt_sha256','sha256:'||repeat('d',64),
   'read_only',true,'source_read_authorized',true,'execution_authorized',false,
   'verified_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'target_claim_sha256',a->>'target_claim_sha256','outcome_check','CONTRADICTS');
 saved:=public.reality_isolate_external_outcome_verifier_v1(cap,own,ev,rc,'record',jsonb_build_object('proof',proof,'allowance',a));
 requested:=jsonb_build_object('verification_id',saved->'verification_id','receipt_sha256',saved->'receipt_sha256');
 projected:=public.reality_isolate_external_outcome_verifier_v1(cap,own,ev,rc,'ppf_experience',requested);
 IF projected->'verification'->>'disposition' IS DISTINCT FROM 'DISPROVEN'
  OR projected IS DISTINCT FROM public.reality_isolate_external_outcome_verifier_v1(cap,own,ev,rc,'ppf_experience',requested)
  OR public.reality_isolate_external_outcome_verifier_v1(cap,other,ev,rc,'ppf_experience',requested) IS NOT NULL
  OR public.reality_isolate_external_outcome_verifier_v1(cap,own,ev,rc,'ppf_experience',jsonb_set(requested,'{receipt_sha256}',to_jsonb('sha256:'||repeat('0',64)))) IS NOT NULL
  OR has_function_privilege('authenticated','public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'automatic return did not stay bound to the saved receipt'; END IF;
 IF public.reality_isolate_external_outcome_verifier_v1(cap,other,ev,rc,'ppf_reconsideration',requested) IS NOT NULL
  OR public.reality_isolate_external_outcome_verifier_v1(cap,own,ev,rc,'ppf_reconsideration',
   jsonb_set(requested,'{receipt_sha256}',to_jsonb('sha256:'||repeat('0',64)))) IS NOT NULL
  OR EXISTS(SELECT 1 FROM reality_internal.external_universe_inquiry_v1) THEN
  RAISE EXCEPTION 'unverified evidence wrote a decision'; END IF;
 held:=public.reality_isolate_external_outcome_verifier_v1(cap,own,ev,rc,'ppf_reconsideration',requested);
 IF held->>'status' IS DISTINCT FROM 'PPF_EXACT_RELEASE_HOLD_RECORDED'
  OR held->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  OR held IS DISTINCT FROM public.reality_isolate_external_outcome_verifier_v1(cap,own,ev,rc,'ppf_reconsideration',requested)
  OR (SELECT count(*) FROM reality_internal.external_universe_inquiry_v1)<>1 THEN
  RAISE EXCEPTION 'the same verified result must save exactly one HOLD'; END IF;
 INSERT INTO pg_temp.proof_experience_export VALUES(projected);
 a:=reality_internal.admit_isolate_ppf_release_consent_v1(own,key,'revoke');
 IF (a->>'status') IS DISTINCT FROM 'REVOKED'
  OR (reality_internal.admit_isolate_ppf_release_consent_v1(own,key,'approve')->'notice') IS NOT NULL
  OR reality_internal.read_exact_external_outcome_allowance_v1(own,ev,rc) IS NOT NULL
  OR public.reality_isolate_external_outcome_verifier_v1(cap,own,ev,rc,'ppf_experience',requested) IS NOT NULL
  OR public.reality_isolate_external_outcome_verifier_v1(cap,own,ev,rc,'ppf_reconsideration',requested) IS NOT NULL
  OR (SELECT receipt FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=ev) IS DISTINCT FROM held
  OR (SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1)<>1 THEN
  RAISE EXCEPTION 'revoked handoff was replayed or historical record erased';
 END IF;
 RAISE NOTICE 'Exact owner consent atomically admits one existing verifier notice, with deterministic recovery';
END;
$test$;
\pset format unaligned
\pset tuples_only on
\o /output/verified-experience.json
SELECT value::text FROM proof_experience_export;
\o
ROLLBACK;
