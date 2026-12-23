\set ON_ERROR_STOP on
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal; CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_batch_funded_v1(owner_id uuid,inventory_sha256 text,deployment_id text,approval_sha256 text,
 review_sha256 text,capability_sha256 text,trial_id uuid PRIMARY KEY,cap_cents int,reserved_microusd bigint);
CREATE TABLE reality_internal.isolate_work_batch_funded_call_v1(trial_id uuid,event_id uuid,attempt_id uuid,claim_id uuid,
 snapshot_sha256 text,evidence_sha256 text,request_sha256 text,reserved_microusd bigint,recorded_response jsonb,
 PRIMARY KEY(trial_id,event_id,request_sha256));
CREATE TABLE reality_internal.isolate_ppf_openai_trial_v1(trial_id uuid PRIMARY KEY,owner_id uuid,deployment_id text,
 capability_sha256 text,approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 approval_receipt_sha256 text,approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_collective_advisory_v1(trial_id uuid PRIMARY KEY,snapshot_sha256 text,result jsonb,
 saved_at timestamptz DEFAULT clock_timestamp());
CREATE TABLE reality_internal.isolate_work_exact_archive_receipt_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 approval_receipt_sha256 text,manifest_sha256 text,archive_receipt_sha256 text,archived_members jsonb);
CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid PRIMARY KEY,claim_id uuid,claim_until timestamptz,
 snapshot_sha256 text,receipt jsonb,exact_evidence_checkpoint jsonb);
CREATE TABLE reality_internal.fixture_member(owner_id uuid,inventory text,dpl text,approval text,event_id uuid PRIMARY KEY,
 evidence text,member_id text,expiry timestamptz);

-- Stub only input boundaries: exact active consent, an archive snapshot,
-- and exact source admission. Meter, validator, save and claim are real SQL.
CREATE FUNCTION public.reality_read_current_funded_work_wake_v1(uuid,text,text,text,text,text)
RETURNS jsonb LANGUAGE sql STABLE AS $fn$
 SELECT jsonb_build_object('status','CURRENT_FUNDED_WORK_WAKE','trial_id',f.trial_id)
 FROM reality_internal.isolate_work_batch_funded_v1 f JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
 ON (f.owner_id,f.inventory_sha256,f.deployment_id,f.approval_sha256)=(c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)
 JOIN reality_internal.isolate_ppf_openai_trial_v1 l USING(trial_id)
 WHERE (f.owner_id,f.inventory_sha256,f.deployment_id,f.approval_sha256,f.capability_sha256)=($1,$2,$3,$4,$5)
 AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp() AND l.revoked_at IS NULL AND l.expires_at>clock_timestamp()
$fn$;
CREATE FUNCTION public.reality_read_funded_work_collective_snapshot_v1(uuid,text,text,text,text)
RETURNS jsonb LANGUAGE sql STABLE AS $fn$
 SELECT jsonb_build_object('status','EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT',
  'manifest_sha256',a.manifest_sha256,'archive_receipt_sha256',a.archive_receipt_sha256,'snapshot_sha256','sha256:'||repeat('8',64))
 FROM reality_internal.isolate_work_exact_archive_receipt_v1 a
 WHERE (a.owner_id,a.inventory_sha256,a.deployment_id,a.approval_receipt_sha256)=($1,$2,$3,$4)
 AND public.reality_read_current_funded_work_wake_v1($1,$2,$3,$4,$5,NULL) IS NOT NULL
$fn$;
CREATE FUNCTION reality_internal.read_isolate_backlog_member_scope_v1(uuid,text,text,text,uuid,text,uuid)
RETURNS jsonb LANGUAGE sql STABLE AS $fn$
 SELECT jsonb_build_object('status','CURRENT_BACKLOG_MEMBER_SCOPE','original_event_id',m.event_id,
  'evidence_receipt_sha256',m.evidence,'member_sha256',m.member_id)
 FROM reality_internal.fixture_member m
 WHERE (m.owner_id,m.inventory,m.dpl,m.approval,m.event_id,m.evidence)=($1,$2,$3,$4,$5,$6) AND m.expiry>clock_timestamp()
$fn$;
CREATE FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
RETURNS TABLE(expires_at timestamptz) LANGUAGE sql STABLE AS $fn$
 SELECT m.expiry FROM reality_internal.fixture_member m WHERE (m.event_id,m.owner_id,m.evidence)=($1,$2,$3)
$fn$;
\ir native-existing-collective-predecessors.pg.sql
\ir isolate-member-route-sidecar-validator.draft.sql
\ir isolate-routed-collective-join.draft.sql

CREATE FUNCTION pg_temp.fail_sidecar() RETURNS trigger LANGUAGE plpgsql AS $fn$
BEGIN RAISE EXCEPTION 'fixture synthetic sidecar persistence failure' USING ERRCODE='P9876'; END $fn$;
CREATE TRIGGER fixture_fail_sidecar BEFORE INSERT ON reality_internal.isolate_work_funded_collective_route_v1
 FOR EACH ROW EXECUTE FUNCTION pg_temp.fail_sidecar();

DO $test$
DECLARE own uuid:=gen_random_uuid(); trial uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid(); claim uuid:=gen_random_uuid();
 attempt uuid:=gen_random_uuid(); dpl text:='dpl_ArchivedRoutingFixture';
 secret text:=repeat('a',64); cap text:='sha256:'||encode(sha256(convert_to(secret,'UTF8')),'hex');
 inv text:='sha256:'||repeat('1',64); appr text:='sha256:'||repeat('2',64); arch text:='sha256:'||repeat('3',64);
 manifest text:='sha256:'||repeat('4',64); packet text:='sha256:'||repeat('5',64);
 req text:='sha256:'||repeat('6',64); member_evidence text:='sha256:'||repeat('7',64);
 snapshot text:='sha256:'||repeat('8',64); other_req text:='sha256:'||repeat('9',64);
 h text; member_h text; data jsonb; map_rows jsonb; sidecar jsonb; bad jsonb; c jsonb;
 reply jsonb:='{"id":"resp_provider_free_fixture","status":"completed"}'; draft jsonb; expiry timestamptz:=clock_timestamp()+interval '20 minutes';
BEGIN
 SELECT jsonb_agg(jsonb_build_object('source_identity','fixture-'||i,'evidence_sha256',
  'sha256:'||encode(sha256(convert_to('evidence-'||i,'UTF8')),'hex'),'disposition',
  CASE WHEN i<=20 OR (i BETWEEN 23 AND 111 AND (i-1)%2=0) THEN 'NEEDS_CURRENT_VALIDATION'
       WHEN i%2=0 THEN 'SETTLED_NO_REPLAY' ELSE 'SOURCE_NO_LONGER_CURRENT' END) ORDER BY i)
 INTO data FROM generate_series(1,128) g(i);
 WITH active AS (
  SELECT m,row_number() OVER(ORDER BY ord) rn,count(*) OVER() n
  FROM jsonb_array_elements(data) WITH ORDINALITY x(m,ord) WHERE m->>'disposition'='NEEDS_CURRENT_VALIDATION')
 SELECT jsonb_agg(jsonb_build_array('evidence_'||((8*rn+n-1)/n)::text,
 'sha256:'||encode(sha256(convert_to(m->>'source_identity','UTF8')),'hex'),m->>'evidence_sha256') ORDER BY rn) INTO map_rows FROM active;
 h:='sha256:'||encode(sha256(convert_to(replace(jsonb_build_array('COLLECTIVE_ARCHIVE_ROUTE_SIDECAR_V1',
  own,trial,dpl,appr,snapshot,arch,manifest,packet,req,map_rows)::text,' ',''),'UTF8')),'hex');
 sidecar:=jsonb_build_object('kind','COLLECTIVE_ARCHIVE_ROUTE_SIDECAR_V1','owner_id',own,'trial_id',trial,
  'deployment_id',dpl,'approval_receipt_sha256',appr,'snapshot_sha256',snapshot,'archive_receipt_sha256',arch,
  'manifest_sha256',manifest,'packet_sha256',packet,'request_sha256',req,'routes',map_rows,'route_sha256',h,
  'execution_authorized',false,'job_readiness_verified',false);
 bad:=jsonb_set(sidecar,'{routes,0,0}','"evidence_8"');
 IF public.reality_exact_routed_work_collective_permit_v1('preflight',secret,trial,own,dpl,NULL,arch,snapshot,trial,NULL,req,NULL,100,NULL,sidecar) IS NOT NULL
 THEN RAISE EXCEPTION 'no approval reached the meter'; END IF;
 INSERT INTO reality_internal.isolate_work_batch_funded_v1 VALUES(own,inv,dpl,appr,appr,cap,trial,100,0);
 INSERT INTO reality_internal.isolate_ppf_openai_trial_v1 VALUES(trial,own,dpl,cap,clock_timestamp(),expiry,NULL);
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(own,inv,dpl,appr,clock_timestamp(),expiry,NULL);
 INSERT INTO reality_internal.isolate_work_exact_archive_receipt_v1 VALUES(own,inv,dpl,appr,manifest,arch,data);
 IF public.reality_exact_work_batch_model_permit_v1('preflight',secret,trial,own,dpl,NULL,arch,snapshot,trial,NULL,req,NULL,100,NULL) IS NOT NULL
 OR public.reality_exact_routed_work_collective_permit_v1('preflight',secret,trial,own,dpl,NULL,arch,snapshot,trial,NULL,req,NULL,100,NULL,bad) IS NOT NULL
 OR public.reality_exact_routed_work_collective_permit_v1('preflight',secret,trial,own,dpl,NULL,arch,snapshot,trial,NULL,other_req,NULL,100,NULL,sidecar) IS NOT NULL
 OR public.reality_exact_routed_work_collective_permit_v1('preflight',secret,trial,own,dpl,NULL,arch,snapshot,trial,NULL,req,NULL,100,NULL,sidecar)->>'status'
    IS DISTINCT FROM 'WORK_BATCH_TOKEN_COUNT_ONLY'
 THEN RAISE EXCEPTION 'wrong scope or missing sidecar not isolated at preflight'; END IF;
 BEGIN
  PERFORM public.reality_exact_routed_work_collective_permit_v1('reserve',secret,trial,own,dpl,NULL,arch,snapshot,trial,attempt,req,100,100,NULL,sidecar);
  RAISE EXCEPTION 'sidecar persistence failure was not raised';
 EXCEPTION WHEN SQLSTATE 'P9876' THEN NULL; END;
 IF EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1) OR
    (SELECT reserved_microusd FROM reality_internal.isolate_work_batch_funded_v1 WHERE trial_id=trial)<>0
 THEN RAISE EXCEPTION 'failed sidecar did not atomically roll back the meter'; END IF;
 DROP TRIGGER fixture_fail_sidecar ON reality_internal.isolate_work_funded_collective_route_v1;
 c:=public.reality_exact_routed_work_collective_permit_v1('reserve',secret,trial,own,dpl,NULL,arch,snapshot,trial,attempt,req,100,100,NULL,sidecar);
 IF c->>'status' IS DISTINCT FROM 'WORK_BATCH_MODEL_CALL_RESERVED' OR c->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR (SELECT count(*) FROM reality_internal.isolate_work_funded_collective_route_v1)<>1
 OR public.reality_exact_routed_work_collective_permit_v1('record',secret,trial,own,dpl,NULL,arch,snapshot,trial,attempt,req,100,100,reply,bad) IS NOT NULL
 OR public.reality_exact_routed_work_collective_permit_v1('record',secret,trial,own,dpl,NULL,arch,snapshot,trial,attempt,req,100,100,reply,sidecar)->>'status'
    IS DISTINCT FROM 'WORK_BATCH_MODEL_RESPONSE_SAVED'
 OR public.reality_exact_routed_work_collective_permit_v1('reserve',secret,trial,own,dpl,NULL,arch,snapshot,trial,attempt,req,100,100,NULL,sidecar)->'response'
    IS DISTINCT FROM reply
 OR (SELECT count(*) FROM reality_internal.isolate_work_batch_funded_call_v1)<>1
 THEN RAISE EXCEPTION 'exact reservation, durability, and replay invariants failed'; END IF;
 draft:=jsonb_build_object('status','COLLECTIVE_INDEX_ADVISORY_UNVERIFIED','resolved_originals',0,
 'execution_authorized',false,'job_readiness_verified',false,'advisory',jsonb_build_object('mode','suggest','inquiry_questions',
 jsonb_build_array(jsonb_build_object('evidence_ids',jsonb_build_array(map_rows->0->>0),'question','Can this be checked?'))),
 'signal_receipt',jsonb_build_object('execution_authorized',false,'semantic_accuracy_verified',false),
 'packet_sha256',packet,'snapshot_sha256',snapshot,'request_sha256',req,'route_sha256',h);
 IF public.reality_record_collective_work_advisory_v1(own,inv,dpl,appr,cap,draft-'request_sha256') IS NOT NULL
 OR public.reality_record_collective_work_advisory_v1(own,inv,dpl,appr,cap,jsonb_set(draft,'{request_sha256}',to_jsonb(other_req))) IS NOT NULL
 OR public.reality_record_collective_work_advisory_v1(own,inv,dpl,appr,cap,draft)->>'status' IS DISTINCT FROM 'COLLECTIVE_ADVISORY_DURABLY_SAVED'
 THEN RAISE EXCEPTION 'advisory did not bind to its sole exact metered request'; END IF;
 member_h:=map_rows->0->>1;
 INSERT INTO reality_internal.fixture_member VALUES(own,inv,dpl,appr,ev,member_evidence,member_h,expiry);
 INSERT INTO reality_internal.external_universe_inquiry_v1 VALUES(ev,claim,expiry,snapshot,NULL,
 jsonb_build_object('status','UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED','evidence_receipt_sha256',member_evidence,'snapshot_sha256',snapshot));
 c:=public.reality_claim_funded_work_member_continuation_v1(own,inv,dpl,appr,cap,ev,member_evidence);
 IF c->>'status' IS DISTINCT FROM 'EXACT_FUNDED_WORK_MEMBER_CONTINUATION' OR c->>'event_id' IS DISTINCT FROM ev::text
 OR c->'execution_authorized' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'exact stable delivery did not claim'; END IF;
 -- Reverse archive order: the hash/version pair still resolves only its
 -- original persisted page, not a position-derived page in the reversed list.
 UPDATE reality_internal.isolate_work_exact_archive_receipt_v1 a0 SET archived_members=(
  SELECT jsonb_agg(m ORDER BY ord DESC) FROM jsonb_array_elements(data) WITH ORDINALITY x(m,ord));
 IF public.reality_claim_funded_work_member_continuation_v1(own,inv,dpl,appr,cap,ev,member_evidence)->'collective_questions'
    IS DISTINCT FROM c->'collective_questions' THEN RAISE EXCEPTION 'reordered archive substituted the old delivery page'; END IF;
 UPDATE reality_internal.isolate_work_exact_archive_receipt_v1
 SET archived_members=jsonb_set(data,'{0,evidence_sha256}',to_jsonb(other_req));
 IF public.reality_claim_funded_work_member_continuation_v1(own,inv,dpl,appr,cap,ev,member_evidence) IS NOT NULL
 THEN RAISE EXCEPTION 'wrong evidence version borrowed the prior paid route'; END IF;
 UPDATE reality_internal.isolate_work_exact_archive_receipt_v1 SET archived_members=data;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp() WHERE owner_id=own;
 IF public.reality_claim_funded_work_member_continuation_v1(own,inv,dpl,appr,cap,ev,member_evidence) IS NOT NULL
 OR public.reality_exact_routed_work_collective_permit_v1('preflight',secret,trial,own,dpl,NULL,arch,snapshot,trial,NULL,req,NULL,100,NULL,sidecar) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked approval could regain route or meter'; END IF;
END $test$;
