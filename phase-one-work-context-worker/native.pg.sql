\set ON_ERROR_STOP on
\ir ../phase-one-work-context-consent/native.pg.sql
-- This is a disposable, no-egress test DB. Leave no active consent during
-- the passive installation rehearsal.
UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp();
CREATE TABLE reality_internal.isolate_work_batch_funded_call_v1(trial_id uuid,event_id uuid,attempt_id uuid,claim_id uuid,
 snapshot_sha256 text,evidence_sha256 text,request_sha256 text,amount bigint,recorded_response jsonb);
\ir worker.sql
DO $check$
BEGIN
 IF has_function_privilege('authenticated','public.reality_exact_work_member_context_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,text,jsonb)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.reality_exact_work_member_context_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,text,jsonb)','EXECUTE') THEN
 RAISE EXCEPTION 'Unexpected member permission';
 END IF;
 IF public.reality_exact_work_batch_model_permit_v1('preflight',repeat('a',64),gen_random_uuid(),gen_random_uuid(),'dpl_fixture',
  gen_random_uuid(),'sha256:'||repeat('1',64),'sha256:'||repeat('2',64),gen_random_uuid(),NULL,'sha256:'||repeat('3',64),NULL,50) IS NOT NULL
 OR public.reality_exact_work_member_context_permit_v1('preflight',repeat('a',64),gen_random_uuid(),gen_random_uuid(),'dpl_fixture',
  NULL,'sha256:'||repeat('1',64),'sha256:'||repeat('2',64),gen_random_uuid(),NULL,'sha256:'||repeat('3',64),NULL,50,'sha256:'||repeat('4',64)) IS NOT NULL THEN
 RAISE EXCEPTION 'Collective and member lanes are not disjoint';
 END IF;
END $check$;
