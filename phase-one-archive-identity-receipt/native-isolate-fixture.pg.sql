\set ON_ERROR_STOP on
\ir ../../roundtrip/test/native-roundtrip-proof.pg.sql
-- Prior fixture cases remain intact; close their authorizations before applying
-- the passive candidate, as the hosted installers also require.
UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp() WHERE revoked_at IS NULL;
CREATE TABLE reality_internal.fixture_archive_install_keys(id uuid PRIMARY KEY,secret jsonb);
CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(uuid) RETURNS jsonb LANGUAGE sql AS
 'SELECT coalesce((SELECT secret FROM reality_internal.fixture_archive_install_keys WHERE id=$1),
  jsonb_build_object(''seed'',repeat(''b'',64),''preview_bypass'',''fixture-preview''))';
\ir ../../../phase-one-archive-isolate-bridge/reality-isolate-work-archive-signed-bridge-v1.sql
\ir split-approved-work-archive-intent.draft.sql
\ir isolate-stage-exact-work-archive.draft.sql
\ir isolate-archive-dispatch.draft.sql
-- The current source authorization is separately exercised in its native
-- suite. This fixture supplies only the extra candidate readiness boundary,
-- not the consent, archive writer, native authorization or dispatch result.
CREATE FUNCTION reality_internal.read_current_work_composite_readiness_v1(uuid,text,text,text)
RETURNS timestamptz LANGUAGE sql AS 'SELECT expires_at FROM reality_internal.isolate_work_batch_transport_proof_v1
 WHERE (owner_id,inventory_sha256,deployment_id,readiness_sha256)=($1,$2,$3,$4) AND revoked_at IS NULL AND expires_at>clock_timestamp()';
CREATE FUNCTION pg_temp.signed_archive_reply(a jsonb,sc text,seed text,members jsonb,missing jsonb DEFAULT NULL) RETURNS jsonb LANGUAGE plpgsql AS $helper$
DECLARE p jsonb; d text; req text;
BEGIN
 p:=jsonb_build_object('status',CASE WHEN a->>'p_phase'='challenge' THEN 'SIGNED_ARCHIVE_CAPABILITY_CONFIRMED' ELSE 'SIGNED_FROZEN_WORK_ARCHIVE_EXPORTED' END,
  'source_project_ref','hvkfreoagbrphwghjajw','destination_project_ref','txqgqqievsttobujcsli',
  'owner_id',a->'p_owner','inventory_sha256',a->'p_inventory','deployment_id',a->'p_deployment','manifest_sha256',a->'p_manifest',
  'key_id',a->'p_key_id','approval_receipt_sha256',a->'p_approval','nonce',a->'p_nonce','expires',a->'p_expires',
  'source_scope_sha256',sc,'archive_data_read',a->>'p_phase'='export','execution_authorized',false);
 IF a->>'p_phase'='challenge' THEN p:=p||jsonb_build_object('capability_valid_until',(a->>'p_expires')::bigint+600);
 ELSIF members IS NULL THEN p:=p||jsonb_build_object('status','SIGNED_FROZEN_WORK_ARCHIVE_UNAVAILABLE',
   'archive_data_read',false,'matched_count',CASE WHEN missing IS NULL THEN 88 ELSE 128-jsonb_array_length(missing) END);
   IF missing IS NOT NULL THEN p:=p||jsonb_build_object('missing_original_member_hashes',missing); END IF;
 ELSE p:=p||jsonb_build_object('members',members); END IF;
 d:='sha256:'||encode(sha256(convert_to(p::text,'UTF8')),'hex');
 req:=reality_internal.work_archive_bridge_request_text_v1(a->>'p_phase',(a->>'p_owner')::uuid,a->>'p_inventory',
  a->>'p_deployment',a->>'p_manifest',(a->>'p_key_id')::uuid,a->>'p_approval',(a->>'p_nonce')::uuid,(a->>'p_expires')::bigint);
 IF a->>'p_mac' IS DISTINCT FROM encode(extensions.hmac(convert_to(req,'UTF8'),decode(seed,'hex'),'sha256'),'hex')
 THEN RAISE EXCEPTION 'archive request did not authenticate'; END IF;
 RETURN jsonb_build_object('payload',p,'receipt_sha256',d,'mac',
  encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-archive-response-v1',req,d),'UTF8'),decode(seed,'hex'),'sha256'),'hex'));
END $helper$;
\ir ../../../phase-one-archive-recovery/isolate-exact-archive-hold.sql
\ir ../../../phase-one-adaptive-composition/isolate-composition-fixture-install.sql
\ir ../../../phase-one-exact-revalidation-draft/isolate-scope-draft-fixture.sql
\ir ../../../phase-one-archive-identity-receipt/isolate.sql
BEGIN;
DO $test$
DECLARE own uuid:=gen_random_uuid(); q_key uuid:=gen_random_uuid(); donor uuid:=gen_random_uuid(); k uuid:=gen_random_uuid();
 dpl text:='dpl_PristineArchive'; origin text:='https://reality-archive-fixture.vercel.app';
 inv text:='sha256:'||repeat('1',64); man text; ready text:='sha256:'||repeat('3',64);
 sc text:='sha256:'||repeat('4',64); session_hash text:='sha256:'||repeat('5',64); proof text:='sha256:'||repeat('6',64);
 sign_seed text:=repeat('7',64); start_at timestamptz:=clock_timestamp()-interval '1 minute';
 end_at timestamptz:=clock_timestamp()+interval '18 minutes'; archived_at timestamptz:=clock_timestamp()-interval '1 day';
 members jsonb; pins jsonb; pkt jsonb; signed jsonb; staged jsonb; dispatched jsonb; again jsonb; appr text; f text;
BEGIN
 WITH rows AS (SELECT jsonb_build_object('source_identity','archive-fixture:'||i,'evidence_sha256',
  'sha256:'||encode(sha256(convert_to(i::text,'UTF8')),'hex'),'source_family','GITHUB_ISSUE',
  'disposition',CASE WHEN i<=30 THEN 'NEEDS_CURRENT_VALIDATION' WHEN i<=64 THEN 'HISTORICAL_REVALIDATION_REQUIRED'
   WHEN i<=124 THEN 'SOURCE_NO_LONGER_CURRENT' ELSE 'SETTLED_NO_REPLAY' END,
  'first_discovered_at',archived_at,'source_observed_at',archived_at,'source_ref','https://example.test/archive/'||i,
  'employee','Quinn','title','fixture original '||i) x FROM generate_series(1,128)i)
 SELECT jsonb_agg(x ORDER BY x->>'source_identity'),jsonb_agg(jsonb_build_array(
  'sha256:'||encode(sha256(convert_to(x->>'source_identity','UTF8')),'hex'),x->>'evidence_sha256',x->>'source_family',
  x->>'disposition',x->'first_discovered_at') ORDER BY x->>'source_identity')
 INTO members,pins FROM rows;
 man:='sha256:'||encode(sha256(convert_to(pins::text,'UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(own,inv,man,128,128,pins,start_at);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(own,inv,man,dpl,ready,start_at,end_at,NULL);
 INSERT INTO reality_internal.isolate_work_transport_probe_v1(nonce,owner_id,deployment_id,preview_origin,vault_key_id,opened_at,
  expires_epoch,launched_at,confirmed_at,receipt_sha256)
 VALUES(gen_random_uuid(),own,dpl,origin,q_key,start_at,floor(extract(epoch FROM start_at))::bigint+240,start_at,start_at,proof);
 INSERT INTO reality_internal.isolate_work_batch_transport_proof_v1(owner_id,inventory_sha256,deployment_id,manifest_sha256,
  readiness_sha256,scope_revision,preview_origin,vault_key_id,receipt_sha256,transport_mode,verified_at,expires_at)
 VALUES(own,inv,dpl,man,ready,sc,origin,q_key,proof,'PREVIEW_NATIVE_QUEUE',start_at,end_at);
 INSERT INTO reality_internal.fixture_archive_install_keys VALUES(donor,jsonb_build_object('purpose','EXACT_BENCHMARK_WORK_ARCHIVE_V1','seed',sign_seed));
 INSERT INTO reality_internal.isolate_work_archive_donor_binding_v1 VALUES(own,inv,dpl,man,sc,k,donor,end_at,NULL);
 IF public.reality_mint_exact_work_archive_export_request_v1(own,inv,dpl,proof) IS NOT NULL
 OR public.reality_stage_exact_work_archive_response_v1(own,inv,dpl,proof,'{}') IS NOT NULL
 OR public.reality_read_exact_work_archive_dispatch_v1(own,inv,dpl,proof) IS NOT NULL
 THEN RAISE EXCEPTION 'preapproval read or work admitted'; END IF;
 pkt:=public.reality_mint_exact_work_archive_challenge_v1(own,inv,dpl);
 IF public.reality_verify_exact_work_archive_challenge_v1(own,inv,dpl,pg_temp.signed_archive_reply(pkt->'rpc_args',sc,sign_seed,NULL))
  ->>'status' IS DISTINCT FROM 'SIGNED_ARCHIVE_CAPABILITY_CURRENT' THEN RAISE EXCEPTION 'fixture donor proof absent'; END IF;
 f:=public.reality_isolate_work_backlog_batch_consent_v1(own,dpl,session_hash,'read',NULL)->>'scope_fingerprint';
 appr:=public.reality_isolate_work_backlog_batch_consent_v1(own,dpl,session_hash,'approve',f)->>'receipt';
 IF appr IS NULL OR public.reality_read_exact_work_archive_dispatch_v1(own,inv,dpl,appr)->>'status'
  IS DISTINCT FROM 'ARCHIVE_PREPARATION_PENDING'
 OR EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own)
 THEN RAISE EXCEPTION 'approval skipped durable archive intent'; END IF;
 pkt:=public.reality_mint_exact_work_archive_export_request_v1(own,inv,dpl,appr);
 signed:=pg_temp.signed_archive_reply(pkt->'rpc_args',sc,sign_seed,members);
 staged:=public.reality_stage_exact_work_archive_response_v1(own,inv,dpl,appr,signed);
 IF staged->>'status' IS DISTINCT FROM 'ARCHIVE_EXACT_METADATA_STAGED' OR staged->'staged_count' IS DISTINCT FROM '128'::jsonb
 OR staged->'work_eligible_count' IS DISTINCT FROM '64'::jsonb
 OR EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own)
 THEN RAISE EXCEPTION 'sealed exact archive not isolated from live work'; END IF;
 dispatched:=public.reality_prepare_exact_work_archive_dispatch_v1(own,inv,dpl,appr,staged->>'archive_receipt_sha256',man);
 again:=public.reality_prepare_exact_work_archive_dispatch_v1(own,inv,dpl,appr,staged->>'archive_receipt_sha256',man);
 IF dispatched->>'status' IS DISTINCT FROM 'ARCHIVE_SIGNED_DISPATCH_PREPARED'
 OR again->>'status' IS DISTINCT FROM 'ARCHIVE_SIGNED_DISPATCH_ALREADY_PREPARED'
 OR dispatched->>'dispatch_receipt_sha256' IS DISTINCT FROM again->>'dispatch_receipt_sha256'
 OR (SELECT count(*) FROM reality_internal.archived_work_event_approval_v1 WHERE owner_id=own)<>64
 OR EXISTS(SELECT FROM reality_internal.employee_discovery_observations_v1 WHERE owner_id=own)
 OR EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own AND published_at IS NOT NULL)
 THEN RAISE EXCEPTION 'exact dispatch was duplicated, published ранly or read the live Work table'; END IF;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp() WHERE owner_id=own;
 IF public.reality_read_exact_work_archive_dispatch_v1(own,inv,dpl,appr) IS NOT NULL
 OR public.reality_prepare_exact_work_archive_dispatch_v1(own,inv,dpl,appr,staged->>'archive_receipt_sha256',man) IS NOT NULL
 THEN RAISE EXCEPTION 'revocation did not fence archive handoff'; END IF;
END $test$;
ROLLBACK;

BEGIN;
DO $test$
DECLARE own uuid:=gen_random_uuid(); q_key uuid:=gen_random_uuid(); donor uuid:=gen_random_uuid(); k uuid:=gen_random_uuid();
 dpl text:='dpl_PristineArchive'; origin text:='https://reality-archive-fixture.vercel.app';
 inv text:='sha256:'||repeat('1',64); man text; ready text:='sha256:'||repeat('3',64);
 sc text:='sha256:'||repeat('4',64); session_hash text:='sha256:'||repeat('5',64); proof text:='sha256:'||repeat('6',64);
 sign_seed text:=repeat('7',64); start_at timestamptz:=clock_timestamp()-interval '1 minute';
 end_at timestamptz:=clock_timestamp()+interval '18 minutes'; archived_at timestamptz:=clock_timestamp()-interval '1 day';
 members jsonb; pins jsonb; pkt jsonb; signed jsonb; staged jsonb; dispatched jsonb; again jsonb; appr text; f text;
BEGIN
 WITH rows AS (SELECT jsonb_build_object('source_identity','archive-fixture:'||i,'evidence_sha256',
  'sha256:'||encode(sha256(convert_to(i::text,'UTF8')),'hex'),'source_family','GITHUB_ISSUE',
  'disposition',CASE WHEN i<=30 THEN 'NEEDS_CURRENT_VALIDATION' WHEN i<=64 THEN 'HISTORICAL_REVALIDATION_REQUIRED'
   WHEN i<=124 THEN 'SOURCE_NO_LONGER_CURRENT' ELSE 'SETTLED_NO_REPLAY' END,
  'first_discovered_at',archived_at,'source_observed_at',archived_at,'source_ref','https://example.test/archive/'||i,
  'employee','Quinn','title','fixture original '||i) x FROM generate_series(1,128)i)
 SELECT jsonb_agg(x ORDER BY x->>'source_identity'),jsonb_agg(jsonb_build_array(
  'sha256:'||encode(sha256(convert_to(x->>'source_identity','UTF8')),'hex'),x->>'evidence_sha256',x->>'source_family',
  x->>'disposition',x->'first_discovered_at') ORDER BY x->>'source_identity')
 INTO members,pins FROM rows;
 man:='sha256:'||encode(sha256(convert_to(pins::text,'UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(own,inv,man,128,128,pins,start_at);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(own,inv,man,dpl,ready,start_at,end_at,NULL);
 INSERT INTO reality_internal.isolate_work_transport_probe_v1(nonce,owner_id,deployment_id,preview_origin,vault_key_id,opened_at,
  expires_epoch,launched_at,confirmed_at,receipt_sha256)
 VALUES(gen_random_uuid(),own,dpl,origin,q_key,start_at,floor(extract(epoch FROM start_at))::bigint+240,start_at,start_at,proof);
 INSERT INTO reality_internal.isolate_work_batch_transport_proof_v1(owner_id,inventory_sha256,deployment_id,manifest_sha256,
  readiness_sha256,scope_revision,preview_origin,vault_key_id,receipt_sha256,transport_mode,verified_at,expires_at)
 VALUES(own,inv,dpl,man,ready,sc,origin,q_key,proof,'PREVIEW_NATIVE_QUEUE',start_at,end_at);
 INSERT INTO reality_internal.fixture_archive_install_keys VALUES(donor,jsonb_build_object('purpose','EXACT_BENCHMARK_WORK_ARCHIVE_V1','seed',sign_seed));
 INSERT INTO reality_internal.isolate_work_archive_donor_binding_v1 VALUES(own,inv,dpl,man,sc,k,donor,end_at,NULL);
 IF public.reality_mint_exact_work_archive_export_request_v1(own,inv,dpl,proof) IS NOT NULL
 OR public.reality_stage_exact_work_archive_response_v1(own,inv,dpl,proof,'{}') IS NOT NULL
 OR public.reality_read_exact_work_archive_dispatch_v1(own,inv,dpl,proof) IS NOT NULL
 THEN RAISE EXCEPTION 'preapproval read or work admitted'; END IF;
 pkt:=public.reality_mint_exact_work_archive_challenge_v1(own,inv,dpl);
 IF public.reality_verify_exact_work_archive_challenge_v1(own,inv,dpl,pg_temp.signed_archive_reply(pkt->'rpc_args',sc,sign_seed,NULL))
  ->>'status' IS DISTINCT FROM 'SIGNED_ARCHIVE_CAPABILITY_CURRENT' THEN RAISE EXCEPTION 'fixture donor proof absent'; END IF;
 f:=public.reality_isolate_work_backlog_batch_consent_v1(own,dpl,session_hash,'read',NULL)->>'scope_fingerprint';
 appr:=public.reality_isolate_work_backlog_batch_consent_v1(own,dpl,session_hash,'approve',f)->>'receipt';
 IF appr IS NULL OR public.reality_read_exact_work_archive_dispatch_v1(own,inv,dpl,appr)->>'status'
  IS DISTINCT FROM 'ARCHIVE_PREPARATION_PENDING'
 OR EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own)
 THEN RAISE EXCEPTION 'approval skipped durable archive intent'; END IF;
 pkt:=public.reality_mint_exact_work_archive_export_request_v1(own,inv,dpl,appr);
 IF public.reality_stage_exact_work_archive_response_v1(own,inv,dpl,appr,pg_temp.signed_archive_reply(
  pkt->'rpc_args',sc,sign_seed,NULL,jsonb_build_array('sha256:'||repeat('e',64)))) IS NOT NULL
 THEN RAISE EXCEPTION 'Changed set included a foreign original'; END IF;
 signed:=pg_temp.signed_archive_reply(pkt->'rpc_args',sc,sign_seed,NULL,jsonb_build_array(
  'sha256:'||encode(sha256(convert_to('archive-fixture:1','UTF8')),'hex'),
  'sha256:'||encode(sha256(convert_to('archive-fixture:125','UTF8')),'hex')));
 IF public.reality_stage_exact_work_archive_response_v1(own,inv,dpl,appr,jsonb_set(signed,'{mac}',to_jsonb(repeat('0',64)))) IS NOT NULL
 THEN RAISE EXCEPTION 'tampered hold accepted'; END IF;
 staged:=public.reality_stage_exact_work_archive_response_v1(own,inv,dpl,appr,signed);
 again:=public.reality_stage_exact_work_archive_response_v1(own,inv,dpl,appr,signed);
 IF staged->>'status' IS DISTINCT FROM 'ARCHIVE_EXACT_SNAPSHOT_HOLD'
 OR staged IS DISTINCT FROM again
 OR public.reality_read_exact_work_archive_dispatch_v1(own,inv,dpl,appr)->>'status' IS DISTINCT FROM 'ARCHIVE_EXACT_SNAPSHOT_HOLD'
 OR (SELECT count(*) FROM reality_internal.isolate_work_exact_archive_holds_v1 WHERE owner_id=own AND matched_count=126 AND revalidation_scope_draft->>'status'='EXACT_REVALIDATION_SCOPE_DRAFT'
   AND revalidation_scope_draft->'member_hashes'=jsonb_build_array('sha256:'||encode(sha256(convert_to('archive-fixture:1','UTF8')),'hex'))
   AND revalidation_scope_draft->'source_read_authorized'='false'::jsonb
   AND revalidation_scope_draft->'model_spend_authorized'='false'::jsonb)<>1
 OR EXISTS(SELECT FROM reality_internal.isolate_work_exact_archive_receipt_v1 WHERE owner_id=own)
 OR EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own)
 THEN RAISE EXCEPTION 'held approval did not recover cleanly'; END IF;
 signed:=pg_temp.signed_archive_reply(pkt->'rpc_args',sc,sign_seed,members);
 IF public.reality_stage_exact_work_archive_response_v1(own,inv,dpl,appr,signed)->>'status' IS DISTINCT FROM 'ARCHIVE_EXACT_SNAPSHOT_HOLD'
 OR public.reality_prepare_exact_work_archive_dispatch_v1(own,inv,dpl,appr,proof,man) IS NOT NULL
 THEN RAISE EXCEPTION 'hold reopened the same approval'; END IF;
 -- Recreate the legacy count-only hold for a separate admission check.
 UPDATE reality_internal.isolate_work_exact_archive_holds_v1 SET revalidation_scope_draft=NULL WHERE owner_id=own;
 DECLARE
  permit uuid:=gen_random_uuid(); body jsonb; response jsonb; digest text; last_hold text; result jsonb;
 BEGIN
  SELECT donor_receipt_sha256 INTO STRICT last_hold FROM reality_internal.isolate_work_exact_archive_holds_v1 WHERE owner_id=own;
  body:=jsonb_build_object('purpose','reality-work-archive-identity-receipt-v1','permit_id',permit,'key_id',k,
   'owner_id',own,'old_deployment',dpl,'inventory',inv,'manifest',man,'source_scope',sc,
   'prior_approval',appr,'prior_hold',last_hold,'changed_ids',
   jsonb_build_array('sha256:'||encode(sha256(convert_to('archive-fixture:1','UTF8')),'hex')),
   'expires',floor(extract(epoch FROM clock_timestamp()))::bigint+60,
   'evidence_access',false,'spend_authorized',false,'execution_authorized',false);
  digest:='sha256:'||encode(sha256(convert_to(body::text,'UTF8')),'hex');
  response:=jsonb_build_object('payload',body,'receipt_sha256',digest,'mac',
    encode(extensions.hmac(convert_to('reality-work-archive-identity-receipt-v1'||chr(10)||digest,'UTF8'),decode(sign_seed,'hex'),'sha256'),'hex'));
  IF reality_internal.stage_work_archive_identity_receipt_v1(own,inv,dpl,appr,permit,
    jsonb_set(response,'{mac}',to_jsonb(repeat('0',64)))) IS NOT NULL
    OR reality_internal.stage_work_archive_identity_receipt_v1(own,inv,dpl,appr,gen_random_uuid(),response) IS NOT NULL
  THEN RAISE EXCEPTION 'forged identity receipt accepted'; END IF;
  result:=reality_internal.stage_work_archive_identity_receipt_v1(own,inv,dpl,appr,permit,response);
  IF result->>'status' IS DISTINCT FROM 'IDENTITY_RECEIPT_RECORDED'
   OR reality_internal.stage_work_archive_identity_receipt_v1(own,inv,dpl,appr,permit,response)->>'status' IS DISTINCT FROM 'IDENTITY_RECEIPT_ALREADY_RECORDED'
   OR (SELECT count(*) FROM reality_internal.isolate_work_archive_identity_receipt_v1 WHERE owner_id=own)<>1
   OR EXISTS(SELECT FROM reality_internal.isolate_work_exact_archive_receipt_v1 WHERE owner_id=own)
   OR EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own)
  THEN RAISE EXCEPTION 'identity receipt did not preserve the hold without side effects'; END IF;
 END;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp() WHERE owner_id=own;
 IF public.reality_stage_exact_work_archive_response_v1(own,inv,dpl,appr,signed) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked approval returned a handoff'; END IF;
END $test$;
ROLLBACK;
