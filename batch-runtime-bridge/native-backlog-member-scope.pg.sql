\set ON_ERROR_STOP on
CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_backlog_baseline_v1(owner_id uuid,source_inventory_sha256 text,
 manifest_sha256 text,finding_count int,source_ref_count int,opaque_members jsonb,captured_at timestamptz,
 PRIMARY KEY(owner_id,source_inventory_sha256));
CREATE TABLE reality_internal.employee_discovery_observations_v1(owner_id uuid,source_identity text,
 source_family text,evidence_sha256 text,disposition text,first_discovered_at timestamptz,source_ref text,
 qualified_job_created boolean DEFAULT false,shift_authorized boolean DEFAULT false,
 installation_authorized boolean DEFAULT false,production_changed boolean DEFAULT false);
CREATE TABLE reality_internal.external_business_observation_outbox_v1(event_id uuid primary key,owner_id uuid,
 evidence_receipt_sha256 text,source_provider text,source_ref text,provider_revision_sha256 text,known_at timestamptz,
 published_at timestamptz,observation text);
CREATE TABLE reality_internal.fixture_source_scope(event_id uuid,expires_at timestamptz);
CREATE TABLE reality_internal.external_outcome_source_allowance_v1(target_observation_id uuid,owner_id uuid,
 target_receipt_sha256 text,target_claim_sha256 text,source_system text,source_ref text,revoked_at timestamptz,expires_at timestamptz,
 revalidation_of_receipt_sha256 text,source_grant_id uuid);
CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid,pre_shift_decision_history jsonb);
CREATE FUNCTION reality_internal.ppf_employee_material_revision_v1(d reality_internal.employee_discovery_observations_v1)
RETURNS text LANGUAGE sql AS 'SELECT d.evidence_sha256';
CREATE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamptz)
RETURNS text LANGUAGE sql AS 'SELECT observation FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=$1 AND owner_id=$2';
CREATE FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
RETURNS TABLE(expires_at timestamptz) LANGUAGE sql AS 'SELECT s.expires_at FROM reality_internal.fixture_source_scope s
 JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=s.event_id
 WHERE s.event_id=$1 AND e.owner_id=$2 AND e.evidence_receipt_sha256=$3 AND s.expires_at>clock_timestamp()';
\ir ../sql/reality-isolate-work-backlog-batch-consent-v1.sql
\ir ../sql/reality-isolate-backlog-member-scope-v1.sql
BEGIN;
DO $test$
DECLARE own uuid:=gen_random_uuid(); foreign_owner uuid:=gen_random_uuid(); src_id uuid:=gen_random_uuid(); v_id uuid:=gen_random_uuid();
 d text:='dpl_WorkBatchFixture'; t timestamptz:=clock_timestamp(); future timestamptz:=t+interval '1 hour';
 badge text:='sha256:'||repeat('1',64); m text:='sha256:'||repeat('2',64);
 inv text:='sha256:'||repeat('3',64); e text:='sha256:'||repeat('4',64); vh text:='sha256:'||repeat('5',64);
 sess text:='sha256:'||repeat('6',64); r text:='sha256:'||repeat('7',64);
 src text:='github:issue:fixture'; claim text; readback jsonb; approval text; independent uuid:=gen_random_uuid();
 fp text; ref text;
BEGIN
 ref:='provider:reality-employee-work:'||encode(sha256(convert_to(src,'UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(own,inv,m,1,1,
 jsonb_build_array(jsonb_build_array('sha256:'||encode(sha256(convert_to(src,'UTF8')),'hex'),e,'GITHUB_ISSUE','NEEDS_CURRENT_VALIDATION',t)),t);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(own,inv,m,d,badge,t-interval '1s',future,NULL);
 fp:=public.reality_isolate_work_backlog_batch_consent_v1(own,d,sess,'read',NULL)->>'scope_fingerprint';
 approval:=public.reality_isolate_work_backlog_batch_consent_v1(own,d,sess,'approve',fp)->>'receipt';
 IF approval IS NULL OR reality_internal.read_isolate_backlog_member_scope_v1(own,inv,d,approval,src_id,r) IS NOT NULL
 THEN RAISE EXCEPTION 'APPROVAL_ALONE_MUST_NOT_AUTHORIZE_SOURCE'; END IF;
 INSERT INTO reality_internal.employee_discovery_observations_v1 VALUES(own,src,'GITHUB_ISSUE',e,'NEEDS_CURRENT_VALIDATION',t,'https://github.com/maloney2323/Reality/issues/1');
 INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES(src_id,own,r,'reality-employee-work',ref,e,t,t,'fixture');
 INSERT INTO reality_internal.fixture_source_scope VALUES(src_id,future);
 readback:=reality_internal.read_isolate_backlog_member_scope_v1(own,inv,d,approval,src_id,r);
 IF readback->>'status' IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE'
 OR readback->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR reality_internal.read_isolate_backlog_member_scope_v1(foreign_owner,inv,d,approval,src_id,r) IS NOT NULL
 OR reality_internal.read_isolate_backlog_member_scope_v1(own,inv,d,approval,src_id,r,v_id) IS NOT NULL
 THEN RAISE EXCEPTION 'BACKLOG_WORK_SOURCE_FENCE_FAILED: %',readback; END IF;
 claim:=jsonb_build_object('schema','pre-shift-qualification-claim-v1','inquiry_event_id',src_id,'basis_sha256',vh)::text;
 INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES(v_id,own,vh,'reality-qualification','provider:reality-qualification:fixture',vh,t,t,claim);
 INSERT INTO reality_internal.fixture_source_scope VALUES(v_id,future);
 INSERT INTO reality_internal.external_universe_inquiry_v1 VALUES(src_id,jsonb_build_array(jsonb_build_object('status','PRE_SHIFT_PENDING_VERIFICATION','qualification_target_claim',claim)));
 IF reality_internal.read_isolate_backlog_member_scope_v1(own,inv,d,approval,src_id,r,v_id) IS NOT NULL
 THEN RAISE EXCEPTION 'TARGET_IS_NOT_INDEPENDENT_ALLOWANCE'; END IF;
 INSERT INTO reality_internal.external_outcome_source_allowance_v1 VALUES(v_id,own,vh,
 'sha256:'||encode(sha256(convert_to(to_json(claim)::text,'UTF8')),'hex'),'github-actions','provider:github-actions:fixture',NULL,future,NULL,independent);
 readback:=reality_internal.read_isolate_backlog_member_scope_v1(own,inv,d,approval,src_id,r,v_id);
 IF readback->>'existing_verifier_source_grant_id' IS DISTINCT FROM independent::text
 OR readback->'new_source_access_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'INDEPENDENT_SOURCE_BINDING_FAILED: %',readback; END IF;
 UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp();
 IF reality_internal.read_isolate_backlog_member_scope_v1(own,inv,d,approval,src_id,r,v_id) IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_INDEPENDENT_SOURCE_REUSED'; END IF;
 PERFORM public.reality_isolate_work_backlog_batch_consent_v1(own,d,sess,'revoke',fp);
 IF reality_internal.read_isolate_backlog_member_scope_v1(own,inv,d,approval,src_id,r) IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_BATCH_CONSENT_REUSED'; END IF;
 RAISE NOTICE 'PASS batch, exact published Work and distinct verifier authority must all be current; no access minted';
END $test$;
ROLLBACK;
