\set ON_ERROR_STOP on
\ir native-archived-member.pg.sql
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE reality_internal.isolate_external_outcome_verifier_v1(capability_sha256 text,source_grant_id uuid,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.fixture_clean_qualifier(owner_id uuid,original_id uuid,saved_proposal jsonb,result jsonb);
CREATE FUNCTION reality_internal.read_current_pre_shift_qualification_v1(uuid,uuid,jsonb,uuid) RETURNS jsonb
LANGUAGE sql AS 'SELECT result FROM reality_internal.fixture_clean_qualifier WHERE owner_id=$1 AND original_id=$2 AND saved_proposal=$3 AND $4 IS NULL';
\ir ../verifier-work-handoff/reality-isolate-work-verifier-target-scope-v1.sql
\ir live-exact-publication.fixture.sql
\ir owner-approved-work-source.sql
\ir existing-verifier-target.fixture.sql
\ir ../phase-one-hosted-permissions/src/reality-isolate-work-verifier-explicit-authority-v1.sql
DO $work$
DECLARE
 owner uuid:=gen_random_uuid(); vault_id uuid:=gen_random_uuid();
 inv text:='sha256:'||repeat('1',64); manifest text:='sha256:'||repeat('2',64);
 readiness text:='sha256:'||repeat('3',64); archive text:='sha256:'||repeat('4',64);
 scope_rev text:='sha256:'||repeat('5',64); verified text:='sha256:'||repeat('7',64);
 owner_session text:='sha256:'||repeat('8',64); digest text;
 deployment text:='dpl_ExactOwnerSource'; origin text:='https://phase-one-fixture.vercel.app';
 first_at timestamptz:=clock_timestamp()-interval '30 days';
 now_at timestamptz:=clock_timestamp(); packet text; sig text; member text;
 observed bigint; expires bigint; idem text; approval jsonb; notice jsonb; receipt text;
 n integer;
BEGIN
 observed:=floor(extract(epoch FROM now_at))::bigint;
 expires:=observed+900;
 member:='sha256:'||encode(sha256(convert_to('github:issue:188','UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(owner,inv,manifest,1,1,
 jsonb_build_array(jsonb_build_array(member,archive,'GITHUB_ISSUE','NEEDS_CURRENT_VALIDATION',first_at)),first_at);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(
  owner,inv,manifest,deployment,readiness,now_at-interval '1 minute',to_timestamp(expires),NULL);
 INSERT INTO reality_internal.employee_discovery_observations_v1(
  owner_id,source_identity,employee,source_family,source_ref,evidence_sha256,title,disposition,source_observed_at,first_discovered_at
 ) VALUES(owner,'github:issue:188','Quinn','GITHUB_ISSUE','https://github.com/maloney2323/Reality/issues/188',
  archive,'archived qualification fixture','NEEDS_CURRENT_VALIDATION',now_at,first_at);
 IF public.reality_isolate_work_backlog_batch_consent_v1(owner,deployment,owner_session,'read',NULL)->>'status'
  IS DISTINCT FROM 'BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION'
 THEN RAISE EXCEPTION 'OWNER_REVIEW_READY_WITHOUT_REAL_TRANSPORT_PROOF'; END IF;
 packet:=concat_ws(chr(10),'reality-work-transport-round-trip-v1',owner::text,inv,deployment,manifest,readiness,scope_rev,
  origin,vault_id::text,observed::text,expires::text,verified,'PREVIEW_NATIVE_QUEUE');
 sig:=encode(extensions.hmac(convert_to(packet,'UTF8'),decode(repeat('b',64),'hex'),'sha256'),'hex');
 IF reality_internal.stage_signed_work_batch_transport_proof_v1(owner,inv,deployment,manifest,readiness,scope_rev,origin,
  vault_id,observed,expires,verified,repeat('f',64),'PREVIEW_NATIVE_QUEUE')
 THEN RAISE EXCEPTION 'FORGED_WORK_TRANSPORT_PROOF_ACCEPTED'; END IF;
 IF NOT reality_internal.stage_signed_work_batch_transport_proof_v1(owner,inv,deployment,manifest,readiness,scope_rev,origin,
  vault_id,observed,expires,verified,sig,'PREVIEW_NATIVE_QUEUE')
 THEN RAISE EXCEPTION 'SIGNED_WORK_TRANSPORT_PROOF_NOT_ACCEPTED'; END IF;
 IF EXISTS(SELECT FROM reality_internal.external_observation_source_scope_v1 WHERE owner_id=owner)
 OR reality_internal.issue_exact_archived_work_batch_source_v1(owner,inv,deployment,verified,member) IS NOT NULL
 OR EXISTS(SELECT FROM public.reality_read_approved_archived_work_notices_v1(owner,inv,deployment,verified))
 THEN RAISE EXCEPTION 'PASSIVE_TRANSPORT_MINTED_SOURCE_ACCESS'; END IF;
 idem:=public.reality_isolate_work_backlog_batch_consent_v1(owner,deployment,owner_session,'read',NULL)->>'scope_fingerprint';
 approval:=public.reality_isolate_work_backlog_batch_consent_v1(owner,deployment,owner_session,'approve',idem);
 receipt:=approval->>'receipt';
 IF receipt IS NULL OR EXISTS(SELECT FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=owner)
 OR (SELECT count(*) FROM reality_internal.external_observation_source_scope_v1 WHERE owner_id=owner)<>2
 OR (SELECT count(*) FROM pg_temp.employee_notices m WHERE m.receipt->>'owner_id'=owner::text)<>0
 THEN RAISE EXCEPTION 'OWNER_APPROVAL_DID_NOT_CREATE_EXACT_STAGE_ONLY_SCOPE'; END IF;
 SELECT value INTO STRICT notice FROM public.reality_read_approved_archived_work_notices_v1(owner,inv,deployment,receipt) q(value);
 digest:=encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||(notice->>'event_id'),'UTF8')),'hex');
 IF public.reality_isolated_exact_employee_publication_v1(digest,scope_rev,'publish',notice)->>'status'
    IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PENDING'
 THEN RAISE EXCEPTION 'EXACT_SCOPE_COULD_NOT_PUBLISH_WITHOUT_STANDING_DELEGATION'; END IF;
 BEGIN
  UPDATE reality_internal.isolate_work_batch_transport_proof_v1 SET revoked_at=clock_timestamp() WHERE owner_id=owner;
  IF EXISTS(SELECT FROM public.reality_read_approved_archived_work_notices_v1(owner,inv,deployment,receipt))
  OR public.reality_isolated_exact_employee_publication_v1(digest,scope_rev,'ack',notice) IS NOT NULL
  THEN RAISE EXCEPTION 'REVOKED_WORK_TRANSPORT_PROOF_ACCEPTED'; END IF;
  RAISE SQLSTATE 'ZX321' USING MESSAGE='rollback fixture revocation';
 EXCEPTION WHEN SQLSTATE 'ZX321' THEN NULL;
 END;
 IF public.reality_isolated_exact_employee_publication_v1(digest,scope_rev,'ack',notice)->>'status'
    IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PUBLISHED'
 THEN RAISE EXCEPTION 'NATIVE_WORK_PUBLICATION_NOT_ACKNOWLEDGED'; END IF;
 RAISE NOTICE 'passive signed readiness did not issue authority; actual owner approval staged exact source, no standing delegation or preview bypass, and transport-proof revocation fenced publication';
END $work$;
DO $same_work_verifier$
DECLARE a record; target uuid:=gen_random_uuid(); allowance uuid:=gen_random_uuid();
 basis text:='sha256:'||repeat('e',64); decision text:='sha256:'||repeat('f',64);
 proof text:='sha256:'||repeat('9',64); claim text; target_ref text;
BEGIN
 SELECT e.* INTO STRICT a FROM reality_internal.archived_work_event_approval_v1 l
 JOIN reality_internal.external_business_observation_outbox_v1 e USING(event_id)
 WHERE l.deployment_id='dpl_ExactOwnerSource' AND e.published_at IS NOT NULL;
 target_ref:='provider:reality-qualification:'||a.event_id::text;
 claim:=jsonb_build_object('schema','pre-shift-qualification-claim-v1','basis_sha256',basis,
  'inquiry_event_id',a.event_id,'decision_receipt_sha256',decision,'disposition','HOLD')::text;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,
  owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(target,proof,'reality-qualification',a.owner_id,target_ref,basis,proof,clock_timestamp(),claim);
 INSERT INTO reality_internal.external_universe_inquiry_v1(event_id,receipt) VALUES(a.event_id,jsonb_build_object(
  'decision',jsonb_build_object('pre_shift_proposal',jsonb_build_object('disposition','HOLD')), 'decision_receipt_sha256',decision))
 ON CONFLICT(event_id) DO UPDATE SET receipt=excluded.receipt;
 INSERT INTO reality_internal.fixture_clean_qualifier VALUES(a.owner_id,a.event_id,
  jsonb_build_object('disposition','HOLD','decision_receipt_sha256',decision),
  jsonb_build_object('status','PRE_SHIFT_PENDING_VERIFICATION','qualification_target_claim',claim,'basis_sha256',basis,
   'execution_authorized',false,'source_ref','https://github.com/maloney2323/Reality/issues/188'));
 IF reality_internal.read_external_outcome_verification_target_v1(a.owner_id,target,proof) IS NOT NULL
 THEN RAISE EXCEPTION 'OWNER_WORK_CONSENT_ALONE_OPENED_VERIFIER'; END IF;
 INSERT INTO reality_internal.external_outcome_source_allowance_v1 VALUES
  (target,a.owner_id,proof,'sha256:'||encode(sha256(convert_to(to_json(claim)::text,'UTF8')),'hex'),
   'github-actions','provider:github-actions:fixture',NULL,clock_timestamp()+interval '10 minutes',NULL,allowance);
 IF reality_internal.read_external_outcome_verification_target_v1(a.owner_id,target,proof) IS NOT NULL
 THEN RAISE EXCEPTION 'UNATTESTED_SOURCE_OPENED_VERIFIER'; END IF;
 INSERT INTO reality_internal.isolate_external_outcome_verifier_v1 VALUES(
  'sha256:'||repeat('d',64),allowance,clock_timestamp()+interval '5 minutes',NULL);
 IF reality_internal.read_external_outcome_verification_target_v1(a.owner_id,target,proof)->>'status'
    IS DISTINCT FROM 'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT'
 OR EXISTS(SELECT FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=a.owner_id)
 THEN RAISE EXCEPTION 'INDEPENDENT_REVIEW_BLOCKED_BY_UNRELATED_STANDING_AUTHORITY'; END IF;
 UPDATE reality_internal.isolate_work_batch_transport_proof_v1 SET revoked_at=clock_timestamp() WHERE owner_id=a.owner_id;
 IF reality_internal.read_external_outcome_verification_target_v1(a.owner_id,target,proof) IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_WORK_PROOF_LEFT_VERIFIER_TARGET_OPEN'; END IF;
 RAISE NOTICE 'same owner-approved Work original reaches exact independent target only with separate attested authority';
END $same_work_verifier$;
