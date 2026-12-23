\set ON_ERROR_STOP on
\ir ../phase-one-work-transport/archive/sql/native-preapproval-archive-dispatch.pg.sql
CREATE TABLE reality_internal.isolate_work_historical_receipt_capability_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,manifest_sha256 text,vault_key_id uuid,
 expires_at timestamptz,revoked_at timestamptz,verified_at timestamptz,capability_receipt_sha256 text,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id));
\ir reality-work-investigation-readiness-v2.sql
BEGIN;
DO $test$
DECLARE own uuid:=gen_random_uuid(); qkey uuid:=gen_random_uuid(); dkey uuid:=gen_random_uuid(); hkey uuid:=gen_random_uuid();
 inv text:='sha256:'||repeat('1',64); m text:='sha256:'||repeat('2',64); sc text:='sha256:'||repeat('3',64);
 qr text:='sha256:'||repeat('4',64); dr text:='sha256:'||repeat('5',64); hr text:='sha256:'||repeat('6',64);
 session_hash text:='sha256:'||repeat('7',64); t timestamptz:=clock_timestamp()-interval '1 minute';
 ends timestamptz:=clock_timestamp()+interval '8 minutes'; r text; status jsonb; f text; result jsonb;
 dep text:='dpl_NativeInvestigationFixture'; origin text:='https://reality-source-fixture.vercel.app';
BEGIN
 r:='sha256:'||encode(sha256(convert_to(concat_ws(chr(10),'reality-work-investigation-readiness-v2',
  own::text,inv,dep,m,qr,dr,hr),'UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(own,inv,m,128,93,'[]'::jsonb,t);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(own,inv,m,dep,r,t,ends,NULL);
 INSERT INTO reality_internal.isolate_work_transport_probe_v1(nonce,owner_id,deployment_id,preview_origin,
  vault_key_id,opened_at,expires_epoch,launched_at,confirmed_at,receipt_sha256)
 VALUES(gen_random_uuid(),own,dep,origin,qkey,t,floor(extract(epoch FROM t))::bigint+240,t,t,qr);
 INSERT INTO reality_internal.isolate_work_batch_transport_proof_v1(owner_id,inventory_sha256,deployment_id,manifest_sha256,
  readiness_sha256,scope_revision,preview_origin,vault_key_id,receipt_sha256,transport_mode,verified_at,expires_at)
 VALUES(own,inv,dep,m,r,sc,origin,qkey,qr,'PREVIEW_NATIVE_QUEUE',t,ends);
 INSERT INTO reality_internal.isolate_work_archive_donor_binding_v1 VALUES(own,inv,dep,m,sc,gen_random_uuid(),dkey,ends,NULL);
 INSERT INTO reality_internal.isolate_work_archive_bridge_request_v1(owner_id,inventory_sha256,deployment_id,phase,manifest_sha256,
  source_scope_sha256,key_id,nonce,expires,verified_response_sha256,verified_at,capability_expires_at)
 SELECT own,inv,dep,'challenge',m,sc,key_id,gen_random_uuid(),floor(extract(epoch FROM t))::bigint+120,dr,t,ends
 FROM reality_internal.isolate_work_archive_donor_binding_v1 WHERE owner_id=own;
 status:=public.reality_isolate_work_backlog_batch_consent_v1(own,dep,session_hash,'read',NULL);
 IF status->>'status' IS DISTINCT FROM 'BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION'
 THEN RAISE EXCEPTION 'review enabled without an authenticated historical connection'; END IF;
 INSERT INTO reality_internal.isolate_work_historical_receipt_capability_v1 VALUES(own,inv,dep,m,qkey,ends,NULL,t,hr);
 status:=public.reality_isolate_work_backlog_batch_consent_v1(own,dep,session_hash,'read',NULL);
 IF status->>'status' IS DISTINCT FROM 'BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION'
 THEN RAISE EXCEPTION 'historical reader reused the queue signing key'; END IF;
 UPDATE reality_internal.isolate_work_historical_receipt_capability_v1 SET vault_key_id=hkey WHERE owner_id=own;
 status:=public.reality_isolate_work_backlog_batch_consent_v1(own,dep,session_hash,'read',NULL);
 f:=status->>'scope_fingerprint';
 IF status->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_REVIEW_READY' OR status->'model_spend_authorized' IS DISTINCT FROM 'false'::jsonb
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=own)
 OR EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1 WHERE owner_id=own)
 THEN RAISE EXCEPTION 'evidence-only review incorrectly depended on, or authorized, a future verifier grant'; END IF;
 BEGIN
  UPDATE reality_internal.isolate_work_historical_receipt_capability_v1 SET revoked_at=clock_timestamp() WHERE owner_id=own;
  IF public.reality_isolate_work_backlog_batch_consent_v1(own,dep,session_hash,'approve',f) IS NOT NULL
  THEN RAISE EXCEPTION 'stale review could approve'; END IF;
  RAISE SQLSTATE 'ZA321' USING MESSAGE='rollback fixture revocation';
 EXCEPTION WHEN SQLSTATE 'ZA321' THEN NULL;
 END;
 result:=public.reality_isolate_work_backlog_batch_consent_v1(own,dep,session_hash,'approve',f);
 IF result->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_CONSENT_RECORDED'
 OR result->'model_spend_authorized' IS DISTINCT FROM 'false'::jsonb OR result->'job_started' IS DISTINCT FROM 'false'::jsonb
 OR EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1 WHERE owner_id=own)
 OR EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own)
 THEN RAISE EXCEPTION 'investigation consent was treated as verification, spending or work approval'; END IF;
END $test$;
ROLLBACK;
