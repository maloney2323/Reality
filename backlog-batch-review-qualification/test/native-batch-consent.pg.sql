\set ON_ERROR_STOP on
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_backlog_baseline_v1 (
 owner_id uuid NOT NULL,source_inventory_sha256 text NOT NULL,manifest_sha256 text NOT NULL,
 finding_count int NOT NULL,source_ref_count int NOT NULL,opaque_members jsonb NOT NULL,captured_at timestamptz NOT NULL,
 PRIMARY KEY(owner_id,source_inventory_sha256));
\ir ../sql/reality-isolate-work-backlog-batch-consent-v1.sql
BEGIN;
DO $test$
DECLARE owner uuid:=gen_random_uuid(); foreign_owner uuid:=gen_random_uuid(); d text:='dpl_BatchProofFixture';
 sess text:='sha256:'||repeat('1',64); inventory text:='sha256:'||repeat('2',64); manifest text:='sha256:'||repeat('3',64);
 ready text:='sha256:'||repeat('4',64); initial jsonb; proposal jsonb; approve jsonb; rejected jsonb;
BEGIN
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1
 SELECT owner,inventory,manifest,128,93,jsonb_agg(jsonb_build_array(i,'opaque-evidence','GITHUB_ISSUE',
  CASE WHEN i<=3 THEN 'SETTLED_NO_REPLAY' ELSE 'NEEDS_CURRENT_VALIDATION' END,clock_timestamp())),
  clock_timestamp() FROM generate_series(1,128) i;
 initial:=public.reality_isolate_work_backlog_batch_consent_v1(owner,d,sess,'read',NULL);
 IF initial->>'status' IS DISTINCT FROM 'BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION'
 OR initial->>'finding_count' IS DISTINCT FROM '128' OR initial->>'source_count' IS DISTINCT FROM '93'
 OR initial->>'settled_no_replay_count' IS DISTINCT FROM '3' OR initial->>'max_read_intents' IS DISTINCT FROM '256'
 OR initial?'opaque_members'
 OR public.reality_isolate_work_backlog_batch_consent_v1(owner,d,sess,'approve',initial->>'scope_fingerprint') IS NOT NULL
 OR public.reality_isolate_work_backlog_batch_consent_v1(foreign_owner,d,sess,'read',NULL) IS NOT NULL
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1)
 OR has_function_privilege('authenticated','public.reality_isolate_work_backlog_batch_consent_v1(uuid,text,text,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'BACKLOG_UNBOUND_OR_FOREIGN_APPROVAL'; END IF;
 -- This receipt is a test input, never produced or activated by the
 -- proposed schema. Production readiness needs its own genuine proof.
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES
 (owner,inventory,manifest,d,ready,clock_timestamp()-interval '1 minute',clock_timestamp()+interval '1 hour',NULL);
 proposal:=public.reality_isolate_work_backlog_batch_consent_v1(owner,d,sess,'read',NULL);
 IF proposal->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_REVIEW_READY'
 OR proposal->>'scope_fingerprint' IS NOT DISTINCT FROM initial->>'scope_fingerprint'
 OR public.reality_isolate_work_backlog_batch_consent_v1(owner,d,sess,'approve',initial->>'scope_fingerprint') IS NOT NULL
 OR public.reality_isolate_work_backlog_batch_consent_v1(owner,d,'sha256:'||repeat('9',64),'approve',proposal->>'scope_fingerprint') IS NOT NULL
 OR public.reality_isolate_work_backlog_batch_consent_v1(owner,'dpl_OtherPreview',sess,'approve',proposal->>'scope_fingerprint') IS NOT NULL
 THEN RAISE EXCEPTION 'BACKLOG_FINGERPRINT_NOT_BOUND'; END IF;
 approve:=public.reality_isolate_work_backlog_batch_consent_v1(owner,d,sess,'approve',proposal->>'scope_fingerprint');
 IF approve->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_CONSENT_RECORDED'
 OR approve->'receipt' IS NULL OR approve->'receipt'='null'::jsonb
 OR (approve->>'consent_expires_at')::timestamptz>(approve->>'binding_expires_at')::timestamptz
 OR NOT approve @> '{"model_spend_authorized":false,"job_started":false,"shift_authorized":false,"installation_authorized":false,"external_writes_authorized":false}'
 OR approve IS DISTINCT FROM public.reality_isolate_work_backlog_batch_consent_v1(owner,d,sess,'approve',proposal->>'scope_fingerprint')
 OR (SELECT count(*) FROM reality_internal.isolate_work_backlog_batch_consent_v1)<>1
 THEN RAISE EXCEPTION 'BACKLOG_APPROVAL_NOT_SINGULAR_BOUNDED_AND_IDEMPOTENT'; END IF;
 rejected:=public.reality_isolate_work_backlog_batch_consent_v1(owner,d,sess,'revoke',proposal->>'scope_fingerprint');
 IF rejected->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_CONSENT_REVOKED'
 OR public.reality_isolate_work_backlog_batch_consent_v1(owner,d,sess,'approve',proposal->>'scope_fingerprint') IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_BACKLOG_APPROVAL_REUSED'; END IF;
 RAISE NOTICE 'PASS one 128-member review, requires exact ready binding, no spend or execution, immutable replay, revocation';
END $test$;
ROLLBACK;
