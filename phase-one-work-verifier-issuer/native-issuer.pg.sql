\set ON_ERROR_STOP on
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.external_business_observation_outbox_v1(event_id uuid PRIMARY KEY,owner_id uuid,
 source_provider text,source_ref text,evidence_receipt_sha256 text,provider_revision_sha256 text,known_at timestamptz,
 published_at timestamptz,observation text);
CREATE TABLE reality_internal.isolate_work_backlog_batch_binding_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 manifest_sha256 text,readiness_sha256 text,bound_at timestamptz,expires_at timestamptz,revoked_at timestamptz,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id));
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 manifest_sha256 text,readiness_sha256 text,approval_receipt_sha256 text,approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.archived_work_event_approval_v1(event_id uuid PRIMARY KEY,owner_id uuid,inventory_sha256 text,
 deployment_id text,approval_receipt_sha256 text);
CREATE TABLE reality_internal.isolate_work_batch_transport_proof_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 readiness_sha256 text,vault_key_id uuid,receipt_sha256 text,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.external_outcome_source_allowance_v1(source_grant_id uuid PRIMARY KEY,owner_id uuid,
 target_observation_id uuid,target_receipt_sha256 text,target_claim_sha256 text,source_system text,source_ref text,expires_at timestamptz,
 revoked_at timestamptz,revalidation_of_receipt_sha256 text);
CREATE TABLE reality_internal.isolate_external_outcome_verifier_v1(capability_sha256 text PRIMARY KEY,source_grant_id uuid,
 expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid,receipt jsonb,pre_shift_decision_history jsonb);
CREATE TABLE reality_internal.fixture_policy_checks(owner_id uuid,event_id uuid,proposal jsonb,decision jsonb,scope_until timestamptz);
CREATE TABLE reality_internal.fixture_vault(key_id uuid,secret jsonb);
CREATE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(uuid) RETURNS jsonb LANGUAGE sql AS
 'SELECT secret FROM reality_internal.fixture_vault WHERE key_id=$1';
CREATE FUNCTION reality_internal.has_current_work_batch_transport_proof_v1(uuid,text,text,text) RETURNS boolean LANGUAGE sql AS
 'SELECT EXISTS(SELECT FROM reality_internal.isolate_work_batch_transport_proof_v1 WHERE (owner_id,inventory_sha256,deployment_id,readiness_sha256)=($1,$2,$3,$4) AND expires_at>clock_timestamp() AND revoked_at IS NULL)';
CREATE FUNCTION reality_internal.read_isolate_backlog_member_scope_v1(uuid,text,text,text,uuid,text,uuid) RETURNS jsonb LANGUAGE sql AS
 'SELECT jsonb_build_object(''status'',''CURRENT_BACKLOG_MEMBER_SCOPE'') FROM reality_internal.fixture_policy_checks f JOIN reality_internal.external_business_observation_outbox_v1 o ON o.event_id=f.event_id WHERE f.owner_id=$1 AND o.event_id=$5 AND o.evidence_receipt_sha256=$6 AND $7 IS NULL AND f.scope_until>clock_timestamp()';
CREATE FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text) RETURNS TABLE(expires_at timestamptz) LANGUAGE sql AS
 'SELECT f.scope_until FROM reality_internal.fixture_policy_checks f JOIN reality_internal.external_business_observation_outbox_v1 o ON o.event_id=f.event_id WHERE f.owner_id=$2 AND o.event_id=$1 AND o.evidence_receipt_sha256=$3 AND f.scope_until>clock_timestamp()';
CREATE FUNCTION reality_internal.read_current_pre_shift_qualification_v1(uuid,uuid,jsonb,uuid) RETURNS jsonb LANGUAGE sql AS
 'SELECT decision FROM reality_internal.fixture_policy_checks WHERE owner_id=$1 AND event_id=$2 AND proposal=$3 AND $4 IS NULL';
\ir reality-isolate-work-verifier-issuer-v1.sql
BEGIN;
DO $test$
DECLARE owner_id uuid:=gen_random_uuid(); wrong uuid:=gen_random_uuid(); orig uuid:=gen_random_uuid(); tgt uuid:=gen_random_uuid();
 verifier_key uuid:=gen_random_uuid(); work_key uuid:=gen_random_uuid();
 t timestamptz:=clock_timestamp(); expires_at timestamptz; probe_unix bigint:=floor(extract(epoch FROM t))-2;
 until_unix bigint:=probe_unix+900; seed text:=repeat('1',64); issue text:='provider:reality-employee-work:'||repeat('2',64);
 review text:='provider:reality-independent-work-review:'||repeat('3',64); proof text:='sha256:'||repeat('4',64);
 transport_proof text:='sha256:'||repeat('e',64); website text:='https://github.com/maloney2323/Reality/issues/188';
 inv text:='sha256:'||repeat('5',64); dep text:='dpl_ExactVerifierFixture'; man text:='sha256:'||repeat('6',64);
 ori_receipt text:='sha256:'||repeat('7',64); tgt_receipt text:='sha256:'||repeat('8',64); ad text:='sha256:'||repeat('9',64);
 basis text:='sha256:'||repeat('a',64); pp text:='sha256:'||repeat('b',64);
 prop jsonb:=jsonb_build_object('disposition','HOLD'); target_claim text; claim_hash text; packet text; ready text; signature text;
 good jsonb; expected_capability text; cap_hash text; gid uuid; positive timestamptz;
BEGIN
 expires_at:=to_timestamp(until_unix);
 packet:=concat_ws(chr(10),'reality-work-independent-source-policy-v1',owner_id::text,inv,dep,man,
 review,verifier_key::text,proof,probe_unix::text,until_unix::text);
 ready:='sha256:'||encode(sha256(convert_to(packet,'UTF8')),'hex');
 signature:=encode(extensions.hmac(convert_to(packet,'UTF8'),decode(seed,'hex'),'sha256'),'hex');
 target_claim:=jsonb_build_object('schema','pre-shift-qualification-claim-v1','inquiry_event_id',orig,
  'basis_sha256',basis,'decision_receipt_sha256',pp,'disposition','HOLD')::text;
 claim_hash:='sha256:'||encode(sha256(convert_to(to_json(target_claim)::text,'UTF8')),'hex');
 INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES
 (orig,owner_id,'reality-employee-work',issue,ori_receipt,basis,t,t,'exact archived evidence'),
 (tgt,owner_id,'reality-qualification','provider:reality-qualification:'||orig::text,tgt_receipt,basis,t,NULL,target_claim);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(owner_id,inv,dep,man,ready,t-interval '30 seconds',expires_at,NULL);
 INSERT INTO reality_internal.archived_work_event_approval_v1 VALUES(orig,owner_id,inv,dep,ad);
 INSERT INTO reality_internal.isolate_work_batch_transport_proof_v1 VALUES(owner_id,inv,dep,ready,work_key,transport_proof,expires_at,NULL);
 INSERT INTO reality_internal.isolate_work_independent_source_policy_v1 VALUES(owner_id,inv,dep,man,ready,
 review,verifier_key,proof,probe_unix,until_unix,signature,NULL);
 INSERT INTO reality_internal.fixture_vault VALUES(verifier_key,jsonb_build_object('purpose','WORK_INDEPENDENT_VERIFIER_V1','seed',seed));
 INSERT INTO reality_internal.external_universe_inquiry_v1 VALUES(orig,
 jsonb_build_object('decision',jsonb_build_object('pre_shift_proposal',prop),'decision_receipt_sha256',pp),
 jsonb_build_array(jsonb_build_object('status','PRE_SHIFT_PENDING_VERIFICATION','qualification_target_claim',target_claim)));
 INSERT INTO reality_internal.fixture_policy_checks VALUES(owner_id,orig,prop||jsonb_build_object('decision_receipt_sha256',pp),
 jsonb_build_object('status','PRE_SHIFT_PENDING_VERIFICATION','qualification_target_claim',target_claim,
 'basis_sha256',basis,'execution_authorized',false,'source_ref',website),expires_at);
 IF reality_internal.issue_exact_work_verifier_scope_v1(owner_id,orig,tgt,tgt_receipt) IS NOT NULL
  OR EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1)
 THEN RAISE EXCEPTION 'no consent minted authority'; END IF;
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(owner_id,inv,dep,man,ready,ad,t,expires_at,NULL);
 UPDATE reality_internal.isolate_work_independent_source_policy_v1 SET probe_signature_hex=repeat('f',64);
 IF reality_internal.issue_exact_work_verifier_scope_v1(owner_id,orig,tgt,tgt_receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'bad verifier proof minted authority'; END IF;
 UPDATE reality_internal.isolate_work_independent_source_policy_v1 SET probe_signature_hex=signature;
 IF reality_internal.issue_exact_work_verifier_scope_v1(wrong,orig,tgt,tgt_receipt) IS NOT NULL
  OR reality_internal.issue_exact_work_verifier_scope_v1(owner_id,orig,tgt,ori_receipt) IS NOT NULL
  OR has_function_privilege('service_role','reality_internal.issue_exact_work_verifier_scope_v1(uuid,uuid,uuid,text)','EXECUTE')
  OR has_function_privilege('authenticated','reality_internal.issue_exact_work_verifier_scope_v1(uuid,uuid,uuid,text)','EXECUTE')
 THEN RAISE EXCEPTION 'scope/actor fence failed'; END IF;
 good:=reality_internal.issue_exact_work_verifier_scope_v1(owner_id,orig,tgt,tgt_receipt);
 gid:=(good->>'source_grant_id')::uuid;
 expected_capability:=encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-verifier-capability-v1',
 owner_id::text,tgt::text,tgt_receipt,ready),'UTF8'),decode(seed,'hex'),'sha256'),'hex');
 cap_hash:='sha256:'||encode(sha256(convert_to(expected_capability,'UTF8')),'hex');
 IF good->>'status' IS DISTINCT FROM 'EXACT_WORK_VERIFIER_SCOPE_RECORDED' OR good->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR good->'independently_qualified' IS DISTINCT FROM 'false'::jsonb
 OR good::text LIKE '%'||expected_capability||'%'
 OR good IS DISTINCT FROM reality_internal.issue_exact_work_verifier_scope_v1(owner_id,orig,tgt,tgt_receipt)
 OR (SELECT count(*) FROM reality_internal.external_outcome_source_allowance_v1)<>1
 OR (SELECT count(*) FROM reality_internal.isolate_external_outcome_verifier_v1)<>1
 OR NOT EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1 g WHERE g.source_grant_id=gid
  AND g.target_claim_sha256=claim_hash AND g.source_ref=review AND g.expires_at=to_timestamp(until_unix))
 OR NOT EXISTS(SELECT FROM reality_internal.isolate_external_outcome_verifier_v1 m WHERE m.source_grant_id=gid
  AND m.capability_sha256=cap_hash AND m.expires_at=to_timestamp(until_unix))
 THEN RAISE EXCEPTION 'exact atomic scope/attestation was not issued'; END IF;
 IF reality_internal.is_current_issued_work_verifier_policy_v1(owner_id,tgt,gid) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'proof lineage cannot be rechecked'; END IF;
 UPDATE reality_internal.isolate_work_independent_source_policy_v1 SET revoked_at=clock_timestamp();
 IF reality_internal.is_current_issued_work_verifier_policy_v1(owner_id,tgt,gid) IS DISTINCT FROM false
 OR reality_internal.issue_exact_work_verifier_scope_v1(owner_id,orig,tgt,tgt_receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked policy remains current'; END IF;
 UPDATE reality_internal.isolate_work_independent_source_policy_v1 SET revoked_at=NULL;
 UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp();
 IF reality_internal.issue_exact_work_verifier_scope_v1(owner_id,orig,tgt,tgt_receipt) IS NOT NULL
 OR (SELECT count(*) FROM reality_internal.external_outcome_source_allowance_v1)<>1
 THEN RAISE EXCEPTION 'revoked grant was replaced'; END IF;
 RAISE NOTICE 'PASS exact approval + signed independent probe, fail-closed actor/target, idempotent and no revoked replay';
END $test$;
ROLLBACK;
