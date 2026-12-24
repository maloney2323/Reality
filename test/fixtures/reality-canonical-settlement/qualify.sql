\set ON_ERROR_STOP on
-- Offline native fixture, in a fresh local PostgreSQL cluster as postgres.
-- Never run against the isolate or any hosted database.
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role BYPASSRLS;
CREATE SCHEMA reality_internal;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1()
 RETURNS boolean LANGUAGE sql AS 'select true';

CREATE TABLE public.universe_events(
 event_id uuid PRIMARY KEY,event_kind text,entity_type text,entity_id uuid,continuity_root_id uuid,
 worldline_id uuid,parent_event_id uuid REFERENCES public.universe_events(event_id),effective_time timestamptz,
 assertion_time timestamptz,epistemic_status text,payload jsonb,evidence_refs jsonb,provenance jsonb,
 content_hash text,lineage_hash text
);
CREATE TABLE reality_internal.genuine_capability_queue_v1(
 trigger_id uuid PRIMARY KEY,capability_id text,original_work_id text,phase text,owner_id uuid,
 original_work_event_id uuid REFERENCES public.universe_events(event_id),conversation_id uuid
);
CREATE TABLE reality_internal.genuine_original_continuations_v1(
 trigger_id uuid PRIMARY KEY REFERENCES reality_internal.genuine_capability_queue_v1(trigger_id),
 original_work_id text UNIQUE,state text,owner_id uuid,claim_run_id bigint,outcome_receipt jsonb,
 approval_id uuid,installed_commit_sha text,artifact_sha256 text
);
CREATE TABLE reality_internal.genuine_preview_install_approvals_v1(
 trigger_id uuid PRIMARY KEY REFERENCES reality_internal.genuine_capability_queue_v1(trigger_id),
 approval_id uuid NOT NULL,consumed_at timestamptz,target_environment text,probation_status text,
 settlement_receipt jsonb,installed_commit_sha text,owner_id uuid,original_work_id text,artifact_hash text
);
GRANT USAGE ON SCHEMA reality_internal,extensions TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON public.universe_events TO service_role;

\ir ../../../supabase/migrations/20261102_genuine_universe_settlement_atomic_reconciliation_v1.sql
\ir ../../../sql/reality-isolate-canonical-settlement-readiness-v1.sql

DO $permissions$
BEGIN
 IF has_function_privilege('authenticated','public.reality_append_verified_genuine_universe_settlement_v1(uuid,text,bigint)','EXECUTE')
 OR has_function_privilege('anon','public.reality_read_verified_genuine_universe_settlement_v1(text)','EXECUTE')
 OR (SELECT count(*) FROM public.universe_events)<>0
 THEN RAISE EXCEPTION 'passive exact scope not preserved'; END IF;
END $permissions$;

SELECT set_config('fixture.owner','11111111-1111-4111-8111-111111111111',false),
 set_config('fixture.repair','22222222-2222-4222-8222-222222222222',false),
 set_config('fixture.target','33333333-3333-4333-8333-333333333333',false),
 set_config('fixture.original','44444444-4444-4444-8444-444444444444',false),
 set_config('fixture.root','55555555-5555-4555-8555-555555555555',false),
 set_config('fixture.worldline','66666666-6666-4666-8666-666666666666',false),
 set_config('fixture.work','work:'||repeat('1',32),false);

DO $fixture$
DECLARE owner_id uuid:=current_setting('fixture.owner')::uuid;
 repair uuid:=current_setting('fixture.repair')::uuid;
 target uuid:=current_setting('fixture.target')::uuid;
 original uuid:=current_setting('fixture.original')::uuid;
 root_id uuid:=current_setting('fixture.root')::uuid;
 worldline uuid:=current_setting('fixture.worldline')::uuid;
 work_id text:=current_setting('fixture.work');
 repair_work text:='work:'||repeat('2',32);
 rev text:=repeat('a',40); artifact text:=repeat('b',64);
 target_receipt jsonb; repair_receipt jsonb;
 ra uuid:=gen_random_uuid(); ta uuid:=gen_random_uuid();
BEGIN
 target_receipt:=jsonb_build_object('original_job_completed',true,'independent_outcome_verified',true,
  'production_changed',false,'github_run_id',210,'installed_commit_sha',rev,'provider_outcome_digest',repeat('c',64));
 repair_receipt:=target_receipt||jsonb_build_object('github_run_id',211);
 INSERT INTO public.universe_events VALUES(original,'INTENT','fixture',original,root_id,worldline,NULL,now(),now(),'VERIFIED',
  jsonb_build_object('original_work_id',work_id,'original_job_completed',false,'owner_id',owner_id),
  '[]','{}',repeat('d',64),repeat('e',64));
 INSERT INTO reality_internal.genuine_capability_queue_v1 VALUES
  (target,'fixture-original',work_id,'SETTLED_ISOLATED',owner_id,original,gen_random_uuid()),
  (repair,'reality-continuity-settlement-reconciler',repair_work,'SETTLED_ISOLATED',owner_id,original,gen_random_uuid());
 INSERT INTO reality_internal.genuine_original_continuations_v1 VALUES
  (target,work_id,'SETTLED_ISOLATED',owner_id,210,target_receipt,ta,rev,artifact),
  (repair,repair_work,'SETTLED_ISOLATED',owner_id,211,repair_receipt,ra,rev,artifact);
 INSERT INTO reality_internal.genuine_preview_install_approvals_v1 VALUES
  (target,ta,now(),'ISOLATED_PREVIEW','ACTIVE',target_receipt,rev,owner_id,work_id,artifact),
  (repair,ra,now(),'ISOLATED_PREVIEW','ACTIVE',repair_receipt,rev,owner_id,repair_work,artifact);
END $fixture$;

SET ROLE service_role;
DO $fail_closed$
DECLARE repair uuid:=current_setting('fixture.repair')::uuid;
 target uuid:=current_setting('fixture.target')::uuid;
 original uuid:=current_setting('fixture.original')::uuid;
 work_id text:=current_setting('fixture.work');
 fork uuid:=gen_random_uuid();
BEGIN
 IF public.reality_read_verified_genuine_universe_settlement_v1(work_id)->>'status' IS DISTINCT FROM 'UNRECONCILED'
 THEN RAISE EXCEPTION 'an intake is not settlement'; END IF;
 BEGIN
  UPDATE reality_internal.genuine_original_continuations_v1 SET outcome_receipt=outcome_receipt-'independent_outcome_verified' WHERE trigger_id=target;
  UPDATE reality_internal.genuine_preview_install_approvals_v1 SET settlement_receipt=settlement_receipt-'independent_outcome_verified' WHERE trigger_id=target;
  PERFORM public.reality_append_verified_genuine_universe_settlement_v1(repair,work_id,211);
  RAISE EXCEPTION 'missing outcome verification admitted';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'REALITY_UNIVERSE_RECONCILE_SAME_OWNER_APPROVED_PROVIDER_SETTLEMENT_REQUIRED' THEN RAISE; END IF;
 END;
 BEGIN
  UPDATE reality_internal.genuine_preview_install_approvals_v1 SET owner_id=gen_random_uuid() WHERE trigger_id=target;
  PERFORM public.reality_append_verified_genuine_universe_settlement_v1(repair,work_id,211);
  RAISE EXCEPTION 'foreign approval admitted';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'REALITY_UNIVERSE_RECONCILE_SAME_OWNER_APPROVED_PROVIDER_SETTLEMENT_REQUIRED' THEN RAISE; END IF;
 END;
 BEGIN
  UPDATE public.universe_events SET parent_event_id=original WHERE event_id=original;
  INSERT INTO public.universe_events(event_id,continuity_root_id,worldline_id,lineage_hash)
   VALUES(fork,current_setting('fixture.root')::uuid,current_setting('fixture.worldline')::uuid,repeat('a',64));
  PERFORM public.reality_append_verified_genuine_universe_settlement_v1(repair,work_id,211);
  RAISE EXCEPTION 'unrelated sole tip admitted';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'REALITY_UNIVERSE_RECONCILE_ORIGINAL_ANCESTRY_MISSING' THEN RAISE; END IF;
 END;
 IF (SELECT count(*) FROM public.universe_events)<>1
 OR (SELECT count(*) FROM reality_internal.genuine_universe_settlement_reconciliations_v1)<>0
 THEN RAISE EXCEPTION 'rejected attempts left effects'; END IF;
END $fail_closed$;

-- Commit the write before the separately callable readback.
BEGIN;
DO $append$
DECLARE a jsonb;
BEGIN
 a:=public.reality_append_verified_genuine_universe_settlement_v1(
  current_setting('fixture.repair')::uuid,current_setting('fixture.work'),211);
 IF a->>'status' IS DISTINCT FROM 'PERSISTED_AWAITING_INDEPENDENT_READBACK'
 OR a->>'parent_event_id' IS DISTINCT FROM current_setting('fixture.original')
 THEN RAISE EXCEPTION 'append receipt is not exact'; END IF;
END $append$;
COMMIT;

BEGIN;
DO $readback$
DECLARE r jsonb; duplicate jsonb; chosen_event uuid;
BEGIN
 r:=public.reality_read_verified_genuine_universe_settlement_v1(current_setting('fixture.work'));
 chosen_event:=(r->>'verified_event_id')::uuid;
 IF r->>'status' IS DISTINCT FROM 'VERIFIED_UNIVERSE_SETTLED'
 OR r->'independent_database_readback' IS DISTINCT FROM 'true'::jsonb
 OR chosen_event IS NULL OR r->>'root' IS DISTINCT FROM current_setting('fixture.root')
 OR r->>'worldline_id' IS DISTINCT FROM current_setting('fixture.worldline')
 THEN RAISE EXCEPTION 'independent readback failed'; END IF;
 duplicate:=public.reality_append_verified_genuine_universe_settlement_v1(
  current_setting('fixture.repair')::uuid,current_setting('fixture.work'),211);
 IF duplicate->>'status' IS DISTINCT FROM 'PERSISTED_AWAITING_INDEPENDENT_READBACK'
 OR duplicate->>'verified_event_id' IS DISTINCT FROM r->>'verified_event_id'
 OR (SELECT count(*) FROM public.universe_events)<>2
 THEN RAISE EXCEPTION 'replay appended another event'; END IF;
 BEGIN
  UPDATE public.universe_events e SET payload=e.payload||'{"fixture_changed":true}'::jsonb WHERE e.event_id=chosen_event;
  PERFORM public.reality_read_verified_genuine_universe_settlement_v1(current_setting('fixture.work'));
  RAISE EXCEPTION 'readback accepted a mismatched payload';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'REALITY_UNIVERSE_INDEPENDENT_READBACK_HASH_MISMATCH' THEN RAISE; END IF;
 END;
 RAISE NOTICE 'canonical append, independent readback and exact replay passed';
END $readback$;
COMMIT;
RESET ROLE;
