\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_backlog_baseline_v1(owner_id uuid,source_inventory_sha256 text,
 manifest_sha256 text,finding_count int,source_ref_count int,opaque_members jsonb,captured_at timestamptz,
 PRIMARY KEY(owner_id,source_inventory_sha256));
CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid);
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
CREATE TEMP TABLE employee_transport_mode (accept boolean);
INSERT INTO pg_temp.employee_transport_mode VALUES(false);
CREATE FUNCTION reality_internal.ppf_queue_employee_ingress_v1(p_origin text,p_notice jsonb,p_capability text,p_bypass text)
RETURNS boolean LANGUAGE plpgsql AS $only_fixture$
BEGIN
 IF p_capability IS DISTINCT FROM encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||
   (p_notice->>'event_id'),'UTF8')),'hex') THEN RAISE EXCEPTION 'CAPABILITY_NOT_BOUND_TO_EVENT'; END IF;
 INSERT INTO pg_temp.employee_notices VALUES(p_notice);
 RETURN (SELECT accept FROM pg_temp.employee_transport_mode); -- Queue confirmation does not acknowledge publication.
END $only_fixture$;
\ir ../employee-intake-qualification/definitions.sql



\ir ../batch-runtime-bridge/reality-isolate-work-backlog-batch-consent-v1.sql
\ir archived-member-ready.sql
DO $proof$
DECLARE
 own uuid:=gen_random_uuid(); old_event uuid:=gen_random_uuid(); parent uuid:=gen_random_uuid();
 now_at timestamptz:=clock_timestamp(); activated timestamptz:=now_at-interval '1 minute';
 until_at timestamptz:=now_at+interval '1 hour'; first_at timestamptz:=now_at-interval '1 month';
 inv text:='sha256:'||repeat('1',64); manifest text:='sha256:'||repeat('2',64);
 ready text:='sha256:'||repeat('3',64); digest text:='sha256:'||repeat('4',64);
 placeholder text:='sha256:'||repeat('5',64); scope_rev text:='sha256:'||repeat('6',64);
 who text:='sha256:'||repeat('7',64); deploy text:='dpl_PhaseOneFixture';
 ident text:='github:issue:188'; member text; ref text; revision text; appr text; retire_fingerprint text;
 answer jsonb; retry_answer jsonb; publication jsonb; notice jsonb; cap text;
BEGIN
 member:='sha256:'||encode(sha256(convert_to(ident,'UTF8')),'hex');
 ref:='provider:reality-employee-work:'||substring(member from 8);
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(
  own,inv,manifest,1,1,jsonb_build_array(jsonb_build_array(member,digest,'GITHUB_ISSUE',
  'NEEDS_CURRENT_VALIDATION',first_at)),first_at);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(
  own,inv,manifest,deploy,ready,activated,until_at,NULL);
 retire_fingerprint:=public.reality_isolate_work_backlog_batch_consent_v1(own,deploy,who,'read',NULL)->>'scope_fingerprint';
 appr:=public.reality_isolate_work_backlog_batch_consent_v1(own,deploy,who,'approve',retire_fingerprint)->>'receipt';
 IF appr IS NULL THEN RAISE EXCEPTION 'OWNER_APPROVAL_NOT_RECORDED'; END IF;
 -- The refresh deliberately disagrees with the original archived capture.
 INSERT INTO reality_internal.employee_discovery_observations_v1(owner_id,source_identity,employee,
  source_family,source_ref,evidence_sha256,title,disposition,source_observed_at,first_discovered_at)
 VALUES(own,ident,'Quinn','GITHUB_ISSUE','https://github.com/maloney2323/Reality/issues/188',
  placeholder,'archived issue title','NEEDS_CURRENT_VALIDATION',now_at,first_at);
 SELECT reality_internal.ppf_employee_material_revision_v1(o) INTO revision
 FROM reality_internal.employee_discovery_observations_v1 o WHERE owner_id=own;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,
  owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(old_event,placeholder,'reality-employee-work',own,ref,revision,placeholder,now_at,'');
 -- An approved batch alone cannot turn the placeholder into work.
 IF reality_internal.queue_approved_archived_work_member_v1(own,inv,deploy,appr,member) IS NOT NULL
 THEN RAISE EXCEPTION 'UNAUTHORIZED_INTAKE'; END IF;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,
  owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(parent,placeholder,'reality-employee-work',own,ref,placeholder,placeholder,now_at,'EXACT SOURCE GRANT');
 INSERT INTO reality_internal.external_observation_source_scope_v1(event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,
   scope_id,scope_revision,grant_activated_at,expires_at,employee_refresh_vault_key_id,employee_refresh_preview_origin)
 VALUES(parent,own,'reality-employee-work',ref,placeholder,gen_random_uuid(),scope_rev,
  activated,until_at,gen_random_uuid(),'https://phase-one-fixture.vercel.app');
 INSERT INTO reality_internal.owner_routine_delegations_v1 VALUES(
  own,'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',true,activated,until_at);
 IF reality_internal.queue_approved_archived_work_member_v1(own,inv,deploy,appr,member) IS NOT NULL
 THEN RAISE EXCEPTION 'REFRESH_ACCEPTED_AS_ORIGINAL'; END IF;
 -- Represents authenticated archival intake from the original source, not the refresh.
 UPDATE reality_internal.employee_discovery_observations_v1 SET evidence_sha256=digest WHERE owner_id=own;
 IF reality_internal.queue_approved_archived_work_member_v1(own,inv,deploy,placeholder,member) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_APPROVAL_ACCEPTED'; END IF;
 INSERT INTO reality_internal.external_universe_inquiry_v1 VALUES(old_event);
 IF reality_internal.queue_approved_archived_work_member_v1(own,inv,deploy,appr,member) IS NOT NULL
 THEN RAISE EXCEPTION 'ACTIVE_INQUIRY_MUTATED'; END IF;
 DELETE FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=old_event;
 answer:=reality_internal.queue_approved_archived_work_member_v1(own,inv,deploy,appr,member);
 IF answer->>'status' IS DISTINCT FROM 'ARCHIVED_WORK_INGRESS_RETRYABLE'
 OR answer->>'event_id' IS DISTINCT FROM old_event::text
 OR answer->>'evidence_receipt_sha256' IS NULL OR answer->>'evidence_receipt_sha256'=placeholder
 THEN RAISE EXCEPTION 'DID_NOT_RECONCILE_ORPHAN: %',answer; END IF;
 SELECT receipt INTO STRICT notice FROM pg_temp.employee_notices;
 cap:=encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||old_event::text,'UTF8')),'hex');
 retry_answer:=reality_internal.queue_approved_archived_work_member_v1(own,inv,deploy,appr,member);
 publication:=public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',notice);
 IF retry_answer IS DISTINCT FROM answer
 OR (SELECT count(*) FROM pg_temp.employee_notices WHERE receipt=notice)<>2
 OR publication->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PENDING'
 THEN RAISE EXCEPTION 'SIGNED_RETRY_DID_NOT_KEEP_EVENT: original % retry % notices % publication %',
  answer,retry_answer,(SELECT count(*) FROM pg_temp.employee_notices WHERE receipt=notice),publication; END IF;
 IF public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'ack',notice)->>'status'
       IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PUBLISHED' THEN RAISE EXCEPTION 'SIGNED_ACK_FAILED'; END IF;
 IF reality_internal.queue_approved_archived_work_member_v1(own,inv,deploy,appr,member)->>'status'
       IS DISTINCT FROM 'ARCHIVED_WORK_ALREADY_PUBLISHED'
 THEN RAISE EXCEPTION 'DUPLICATE_PUBLISH'; END IF;
 PERFORM public.reality_isolate_work_backlog_batch_consent_v1(own,deploy,who,'revoke',retire_fingerprint);
 IF reality_internal.queue_approved_archived_work_member_v1(own,inv,deploy,appr,member) IS NOT NULL
 OR public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',notice) IS NOT NULL
 THEN RAISE EXCEPTION 'BATCH_REVOCATION_DID_NOT_FENCE_QUEUE'; END IF;
 RAISE NOTICE 'archived exact identity, same signed event, lost wake, idempotent ack, revoked replay';
END $proof$;

\ir ../phase-one-consolidated-restoration/sql/reality-isolate-approved-work-batch-dispatch-v1.sql
DO $integrated$
DECLARE
 own uuid:=gen_random_uuid(); orphan_id uuid:=gen_random_uuid(); parent_id uuid; other_parent uuid:=gen_random_uuid();
 at_time timestamptz:=clock_timestamp(); activated timestamptz:=at_time-interval '1 minute';
 until_at timestamptz:=at_time+interval '1 hour'; first_at timestamptz:=at_time-interval '1 month';
 inv text:='sha256:'||repeat('1',64); manifest text:='sha256:'||repeat('2',64);
 ready text:='sha256:'||repeat('3',64); original_hash text:='sha256:'||repeat('4',64);
 placeholder text:='sha256:'||repeat('5',64); scope_rev text:='sha256:'||repeat('6',64);
 session_key text:='sha256:'||repeat('7',64); deploy text:='dpl_PhaseOneIntegrated';
 first_identity text; second_identity text; settled_identity text:='settled-source-fixture';
 first_member text; second_member text; settled_member text; first_ref text; second_ref text; rev text;
 fingerprint text; consent jsonb; old_notice_count integer; result jsonb; n jsonb; cap text;
BEGIN
 UPDATE pg_temp.employee_transport_mode SET accept=true;
 SELECT count(*) INTO old_notice_count FROM pg_temp.employee_notices;
 SELECT x.ident,'sha256:'||x.member INTO first_identity,first_member FROM (
  SELECT z.ident,encode(sha256(convert_to(z.ident,'UTF8')),'hex') member
  FROM (VALUES ('github:issue:188'),('github:issue:201')) z(ident)
  ORDER BY 2 LIMIT 1
 ) x;
 second_identity:=CASE WHEN first_identity='github:issue:188' THEN 'github:issue:201' ELSE 'github:issue:188' END;
 second_member:='sha256:'||encode(sha256(convert_to(second_identity,'UTF8')),'hex');
 settled_member:='sha256:'||encode(sha256(convert_to(settled_identity,'UTF8')),'hex');
 first_ref:='provider:reality-employee-work:'||substring(first_member from 8);
 second_ref:='provider:reality-employee-work:'||substring(second_member from 8);
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(
  own,inv,manifest,3,3,jsonb_build_array(
   jsonb_build_array(first_member,original_hash,'GITHUB_ISSUE','NEEDS_CURRENT_VALIDATION',first_at),
   jsonb_build_array(second_member,original_hash,'GITHUB_ISSUE','HISTORICAL_REVALIDATION_REQUIRED',first_at),
   jsonb_build_array(settled_member,original_hash,'GITHUB_ISSUE','SETTLED_NO_REPLAY',first_at)),first_at);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(own,inv,manifest,deploy,ready,activated,until_at,NULL);
 INSERT INTO reality_internal.employee_discovery_observations_v1(owner_id,source_identity,employee,source_family,source_ref,
  evidence_sha256,title,disposition,source_observed_at,first_discovered_at)
 VALUES(own,first_identity,'Quinn','GITHUB_ISSUE','https://github.com/maloney2323/Reality/issues/'||split_part(first_identity,':',3),
  original_hash,'First fixture evidence','NEEDS_CURRENT_VALIDATION',at_time,first_at),
 (own,second_identity,'Quinn','GITHUB_ISSUE','https://github.com/maloney2323/Reality/issues/'||split_part(second_identity,':',3),
  original_hash,'Second fixture evidence','HISTORICAL_REVALIDATION_REQUIRED',at_time,first_at);
 SELECT reality_internal.ppf_employee_material_revision_v1(o) INTO rev
 FROM reality_internal.employee_discovery_observations_v1 o
 WHERE owner_id=own AND source_identity=first_identity;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,
  owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation) VALUES
 (orphan_id,placeholder,'reality-employee-work',own,first_ref,rev,placeholder,at_time,'');
 parent_id:=gen_random_uuid();
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,
  owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation) VALUES
 (parent_id,placeholder,'reality-employee-work',own,first_ref,placeholder,placeholder,at_time,'FIRST SOURCE GRANT');
 INSERT INTO reality_internal.external_observation_source_scope_v1(event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,
   scope_id,scope_revision,grant_activated_at,expires_at,employee_refresh_vault_key_id,employee_refresh_preview_origin)
 VALUES(parent_id,own,'reality-employee-work',first_ref,placeholder,gen_random_uuid(),scope_rev,
  activated,until_at,gen_random_uuid(),'https://phase-one-fixture.vercel.app');
 INSERT INTO reality_internal.owner_routine_delegations_v1 VALUES(
  own,'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',true,activated,until_at);
 fingerprint:=public.reality_isolate_work_backlog_batch_consent_v1(own,deploy,session_key,'read',NULL)->>'scope_fingerprint';
 BEGIN
  -- First has a genuine path; second lacks its exact source scope.
  PERFORM public.reality_isolate_work_backlog_batch_consent_v1(own,deploy,session_key,'approve',fingerprint);
  RAISE EXCEPTION 'MISSING_SOURCE_ALLOWANCE_WAS_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'WORK_BATCH_SIGNED_DISPATCH_NOT_CONFIRMED' THEN RAISE; END IF;
 END;
 IF (SELECT count(*) FROM pg_temp.employee_notices)<>old_notice_count
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=own)
 OR EXISTS(SELECT FROM reality_internal.archived_work_event_approval_v1 WHERE owner_id=own)
 OR NOT EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1
   WHERE event_id=orphan_id AND observation='' AND published_at IS NULL AND evidence_receipt_sha256=placeholder)
 THEN RAISE EXCEPTION 'MISSING_SOURCE_LEFT_ATRIBUTABLE_EFFECT'; END IF;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,
  owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation) VALUES
 (other_parent,placeholder,'reality-employee-work',own,second_ref,placeholder,placeholder,at_time,'SECOND SOURCE GRANT');
 INSERT INTO reality_internal.external_observation_source_scope_v1(event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,
  scope_id,scope_revision,grant_activated_at,expires_at,employee_refresh_vault_key_id,employee_refresh_preview_origin)
 VALUES(other_parent,own,'reality-employee-work',second_ref,placeholder,gen_random_uuid(),scope_rev,
  activated,until_at,gen_random_uuid(),'https://phase-one-fixture.vercel.app');
 consent:=public.reality_isolate_work_backlog_batch_consent_v1(own,deploy,session_key,'approve',fingerprint);
 IF consent->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_CONSENT_RECORDED'
 OR (SELECT count(*) FROM pg_temp.employee_notices)<>old_notice_count+2
 OR (SELECT count(*) FROM reality_internal.archived_work_event_approval_v1 WHERE owner_id=own)<>2
 THEN RAISE EXCEPTION 'OWNER_BATCH_APPROVAL_DID_NOT_PUBLISH_EXACTLY_TWO_CHILDREN: %',consent; END IF;
 FOR n IN SELECT receipt FROM pg_temp.employee_notices WHERE receipt->>'owner_id'=own::text LOOP
  IF n->>'source_ref' NOT IN(first_ref,second_ref)
  OR (n->>'source_ref'=first_ref AND n->>'event_id'<>orphan_id::text)
  THEN RAISE EXCEPTION 'UNKNOWN_REPLAYED_OR_CHANGED_ARCHIVED_IDENTITY'; END IF;
  cap:=encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||(n->>'event_id'),'UTF8')),'hex');
  result:=public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'ack',n);
  IF result->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PUBLISHED'
  THEN RAISE EXCEPTION 'EXACT_BATCH_ACK_FAILED'; END IF;
 END LOOP;
 PERFORM public.reality_isolate_work_backlog_batch_consent_v1(own,deploy,session_key,'approve',fingerprint);
 IF (SELECT count(*) FROM pg_temp.employee_notices)<>old_notice_count+2
 THEN RAISE EXCEPTION 'REPEATED_APPROVAL_DUPLICATED_WAKE'; END IF;
 RAISE NOTICE 'native owner approval → signed dispatch, rollback of partial batch, settled skipped, exact ack, duplicate suppressed';
END $integrated$;

-- Continue the same real native-approved event into the existing read-only
-- Universe checkpoint. No model output nor authority is supplied by this test.
ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD UNIQUE (event_id),
 ADD COLUMN source_scope_id uuid, ADD COLUMN source_scope_revision text,
 ADD COLUMN grant_activated_at timestamptz, ADD COLUMN claim_id uuid,
 ADD COLUMN claim_until timestamptz, ADD COLUMN snapshot_sha256 text,
 ADD COLUMN offer_fresh_read boolean, ADD COLUMN exact_evidence_checkpoint jsonb,
 ADD COLUMN receipt jsonb, ADD COLUMN pre_shift_decision_history jsonb;
CREATE TABLE reality_internal.isolate_employee_evidence_consent_v1(
 evidence_event_id uuid,owner_id uuid,evidence_receipt_sha256 text,source_revision text,scope_id uuid,
 scope_revision text,approved_at timestamptz,approved_session_sha256 text,approval_receipt_sha256 text,
 withdrawn_at timestamptz,expires_at timestamptz,transport_verified_until timestamptz,checkpoint_id uuid);
CREATE TABLE reality_internal.external_outcome_source_allowance_v1(target_observation_id uuid,owner_id uuid,
 target_receipt_sha256 text,target_claim_sha256 text,source_system text,source_ref text,revoked_at timestamptz,expires_at timestamptz,
 revalidation_of_receipt_sha256 text,source_grant_id uuid);
\ir ../batch-runtime-bridge/reality-isolate-backlog-member-scope-v1.sql
\ir ../phase-one-consolidated-restoration/sql/checkpoint-hosted-baseline.fixture.sql
\ir ../phase-one-consolidated-restoration/sql/reality-isolate-work-batch-checkpoint-v1.sql
DO $checkpoint$
DECLARE a record; locator jsonb; claimed jsonb; active_evidence jsonb; recorded jsonb; packet jsonb;
BEGIN
 SELECT e.*,c.review_session_sha256,c.review_fingerprint,c.deployment_id INTO STRICT a
 FROM reality_internal.archived_work_event_approval_v1 l
 JOIN reality_internal.external_business_observation_outbox_v1 e USING(event_id)
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c ON c.owner_id=l.owner_id
  AND c.approval_receipt_sha256=l.approval_receipt_sha256
 WHERE c.deployment_id='dpl_PhaseOneIntegrated' AND e.published_at IS NOT NULL
 ORDER BY e.event_id LIMIT 1;
 locator:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',a.owner_id,
  'source_ref',a.source_ref,'event_id',a.event_id,'evidence_receipt_sha256',a.evidence_receipt_sha256);
 claimed:=reality_internal.external_universe_inquiry_v1('claim',locator);
 IF claimed->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_LEASED'
 OR claimed->'model_inquiry_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'ARCHIVED_WORK_FELL_OUTSIDE_EXACT_CHECKPOINT: %',claimed; END IF;
 locator:=locator||jsonb_build_object('claim_id',claimed->'claim_id');
 active_evidence:=reality_internal.external_universe_inquiry_v1('read',locator);
 IF active_evidence->>'observation' IS DISTINCT FROM a.observation
 OR active_evidence->'authorized_read_options' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'ARCHIVED_WORK_EVIDENCE_CHANGED: %',active_evidence; END IF;
 packet:=jsonb_build_object('packet_id','rsp:'||repeat('a',32),'transformation_receipt_id','tr:'||repeat('b',32),
  'raw_content_digest','sha256:'||encode(sha256(convert_to(to_json(a.observation)::text,'UTF8')),'hex'));
 recorded:=reality_internal.external_universe_inquiry_v1('record',locator||
  jsonb_build_object('snapshot_sha256',active_evidence->'snapshot_sha256','intake_signal',packet));
 IF recorded->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
 OR recorded->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR reality_internal.external_universe_inquiry_v1('claim',locator-'claim_id') IS DISTINCT FROM recorded
 THEN RAISE EXCEPTION 'DURABLE_READ_ONLY_CHECKPOINT_MISSING: %',recorded; END IF;
 PERFORM public.reality_isolate_work_backlog_batch_consent_v1(a.owner_id,a.deployment_id,
  a.review_session_sha256,'revoke',a.review_fingerprint);
 IF reality_internal.external_universe_inquiry_v1('claim',locator-'claim_id') IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_WORK_CHECKPOINT_REPLAYED'; END IF;
 RAISE NOTICE 'same native-approved original reached the Universe evidence checkpoint; replay and revocation fenced';
END $checkpoint$;
