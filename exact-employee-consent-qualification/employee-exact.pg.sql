\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.employee_discovery_observations_v1 (
 owner_id uuid,source_identity text,employee text,source_family text,source_ref text,evidence_sha256 text,
 title text,disposition text,source_observed_at timestamptz,first_discovered_at timestamptz,last_reconciled_at timestamptz,
 last_scan_id uuid,qualified_job_created boolean NOT NULL DEFAULT false,shift_authorized boolean NOT NULL DEFAULT false,
 installation_authorized boolean NOT NULL DEFAULT false,production_changed boolean NOT NULL DEFAULT false,PRIMARY KEY(owner_id,source_identity));
CREATE TABLE reality_internal.external_business_observation_outbox_v1 (
 event_id uuid PRIMARY KEY,intake_wake_sha256 text,source_provider text,owner_id uuid,source_ref text,provider_revision_sha256 text,
 evidence_receipt_sha256 text,effective_at timestamptz,known_at timestamptz,observation text,published_at timestamptz,
 UNIQUE(owner_id,source_ref,provider_revision_sha256));
CREATE TABLE reality_internal.external_observation_source_scope_v1 (
 event_id uuid PRIMARY KEY,owner_id uuid,source_system text,source_ref text,evidence_receipt_sha256 text,scope_id uuid,
 scope_revision text,grant_activated_at timestamptz,expires_at timestamptz,revoked_at timestamptz,
 business_delivery_capability_sha256 text,employee_refresh_vault_key_id uuid,employee_refresh_preview_origin text,employee_parent_event_id uuid);
CREATE TABLE reality_internal.owner_routine_delegations_v1 (
 owner_id uuid,scope text,enabled boolean,activated_at timestamptz,expires_at timestamptz);
CREATE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(uuid) RETURNS jsonb LANGUAGE sql AS
 'SELECT jsonb_build_object(''seed'',repeat(''b'',64),''preview_bypass'',''fixture-preview'')';
CREATE TEMP TABLE employee_notices (receipt jsonb);
CREATE FUNCTION reality_internal.ppf_queue_employee_ingress_v1(p_origin text,p_notice jsonb,p_capability text,p_bypass text)
RETURNS boolean LANGUAGE plpgsql AS $only_fixture$
BEGIN
 IF p_capability IS DISTINCT FROM encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||
   (p_notice->>'event_id'),'UTF8')),'hex') THEN RAISE EXCEPTION 'CAPABILITY_NOT_BOUND_TO_EVENT'; END IF;
 INSERT INTO pg_temp.employee_notices VALUES(p_notice);
 RETURN false; -- Simulated lost first send: don't acknowledge the outbox here.
END $only_fixture$;
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
\ir installed-employee-definitions.sql
\ir ../sql/reality-isolate-exact-employee-evidence-consent-v1.sql

DO $proof$
DECLARE
 own uuid:=gen_random_uuid(); other uuid:=gen_random_uuid();
 ev uuid:=gen_random_uuid(); stage_id uuid:=gen_random_uuid(); scope_id uuid:=gen_random_uuid(); t timestamptz:=clock_timestamp();
 case_identity text:='github:issue:188'; issue text:='https://github.com/maloney2323/Reality/issues/188';
 dep text:='dpl_ExactPreviewFixture'; sess text:='sha256:'||repeat('1',64); evidence text:='sha256:'||repeat('5',64);
 scope_rev text:='sha256:'||repeat('9',64); ref text;
 material text; expected jsonb; approved jsonb; n jsonb; cap text; outcome jsonb; original_at timestamptz:='2026-11-17T01:23:04.157791Z';
BEGIN
 INSERT INTO reality_internal.employee_discovery_observations_v1
 (owner_id,source_identity,employee,source_family,source_ref,evidence_sha256,title,disposition,source_observed_at,first_discovered_at,last_scan_id)
 VALUES(own,case_identity,'Quinn','GITHUB_ISSUE',issue,evidence,'Receipt verification capability gap',
  'NEEDS_CURRENT_VALIDATION',t-interval '1 hour',original_at,gen_random_uuid());
 SELECT reality_internal.ppf_employee_material_revision_v1(o) INTO material
 FROM reality_internal.employee_discovery_observations_v1 o WHERE owner_id=own;
 ref:='provider:reality-employee-work:'||encode(sha256(convert_to(case_identity,'UTF8')),'hex');
 INSERT INTO reality_internal.external_business_observation_outbox_v1
 (event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(ev,evidence,'reality-employee-work',own,ref,material,evidence,t,'');
 INSERT INTO reality_internal.isolate_employee_evidence_consent_v1
 (checkpoint_id,owner_id,deployment_id,source_identity,source_ref,source_revision,evidence_receipt_sha256,evidence_event_id,
  scope_id,scope_revision,preview_origin,transport_secret_id,transport_verified_until,paused_at,expires_at)
 VALUES(stage_id,own,dep,case_identity,issue,material,evidence,ev,scope_id,scope_rev,
  'https://qualification-employee-scope.vercel.app',gen_random_uuid(),t+interval '30 minutes',t,t+interval '20 minutes');
 expected:=public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'read',NULL);
 n:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',own,'event_id',ev,
  'source_ref',ref,'evidence_receipt_sha256',evidence);
 cap:=encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||ev::text,'UTF8')),'hex');
 IF expected->>'status' IS DISTINCT FROM 'PENDING'
  OR (expected->>'checkpoint_id')::uuid IS DISTINCT FROM stage_id
  OR public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',n) IS NOT NULL
  OR public.reality_isolate_employee_evidence_consent_v1(other,dep,sess,'approve',expected->>'fingerprint') IS NOT NULL
  OR public.reality_isolate_employee_evidence_consent_v1(own,'dpl_ForeignFixture000',sess,'approve',expected->>'fingerprint') IS NOT NULL
  OR public.reality_isolate_employee_evidence_consent_v1(own,dep,'sha256:'||repeat('2',64),'approve',expected->>'fingerprint') IS NOT NULL
  OR EXISTS(SELECT FROM reality_internal.external_observation_source_scope_v1)
 THEN RAISE EXCEPTION 'PENDING_OR_FOREIGN_APPROVAL_OPENED_SCOPE'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title='Changed evidence must be freshly reviewed'
  WHERE owner_id=own AND source_identity=case_identity;
 IF public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'approve',expected->>'fingerprint')->>'status'
   IS DISTINCT FROM 'STALE_EVIDENCE' OR EXISTS(SELECT FROM reality_internal.external_observation_source_scope_v1)
 THEN RAISE EXCEPTION 'STALE_REVISION_WAS_APPROVED'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title='Receipt verification capability gap'
  WHERE owner_id=own AND source_identity=case_identity;
 approved:=public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'approve',expected->>'fingerprint');
 IF approved->>'status' IS DISTINCT FROM 'APPROVED_EXACT_SOURCE_PENDING_PUBLICATION'
  OR (approved->>'checkpoint_id')::uuid IS DISTINCT FROM stage_id
  OR approved IS DISTINCT FROM public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'approve',expected->>'fingerprint')
  OR approved->'model_authorized' IS DISTINCT FROM 'false'::jsonb
  OR approved->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  OR EXISTS(SELECT FROM reality_internal.owner_routine_delegations_v1)
  OR EXISTS(SELECT FROM pg_temp.employee_notices)
  OR (SELECT count(*) FROM reality_internal.external_observation_source_scope_v1 WHERE event_id=ev
       AND employee_refresh_vault_key_id IS NULL AND employee_parent_event_id IS NULL)<>1
 THEN RAISE EXCEPTION 'APPROVAL_WIDENED_OR_RESTARTED_SCOPE'; END IF;
 outcome:=public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',n);
 IF outcome->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PENDING'
  OR outcome->'delivery' IS DISTINCT FROM n
  OR public.reality_isolated_exact_employee_publication_v1(repeat('f',64),scope_rev,'publish',n) IS NOT NULL
  OR (SELECT (observation::jsonb->>'first_discovered_at')::timestamptz FROM reality_internal.external_business_observation_outbox_v1
      WHERE event_id=ev) IS DISTINCT FROM original_at
 THEN RAISE EXCEPTION 'EXACT_APPROVAL_DID_NOT_RELEASE_SAME_SAVED_EVIDENCE'; END IF;
 PERFORM public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'ack',n);
 outcome:=public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',n);
 IF outcome->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PUBLISHED' OR outcome->'delivery' IS DISTINCT FROM n
 THEN RAISE EXCEPTION 'LOST_ACK_DID_NOT_RECOVER_ORIGINAL'; END IF;
 PERFORM public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'withdraw',expected->>'fingerprint');
 IF public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',n) IS NOT NULL
  OR (SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1)<>1
  OR EXISTS(SELECT FROM reality_internal.owner_routine_delegations_v1)
  OR has_function_privilege('authenticated','public.reality_isolate_employee_evidence_consent_v1(uuid,text,text,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'WITHDRAWAL_DID_NOT_FENCE_THE_ORIGINAL'; END IF;
 RAISE NOTICE 'PASS signed-source shape, same checkpoint/evidence and exact publisher, no standing grant, no dispatch or paid call, revoke and lost acknowledgment';
END $proof$;
