\set ON_ERROR_STOP on
-- Disposable cluster only. Minimal prerequisites, no protected records.
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'select true';
CREATE TABLE reality_internal.isolate_work_verifier_issued_scope_v1(
 owner_id uuid NOT NULL, original_event_id uuid NOT NULL, target_event_id uuid PRIMARY KEY,
 target_receipt_sha256 text NOT NULL, readiness_sha256 text NOT NULL, batch_approval_receipt_sha256 text NOT NULL,
 source_grant_id uuid UNIQUE NOT NULL);
CREATE TABLE reality_internal.archived_work_event_approval_v1(
 event_id uuid PRIMARY KEY, owner_id uuid NOT NULL, approval_receipt_sha256 text NOT NULL, deployment_id text NOT NULL);
CREATE FUNCTION reality_internal.is_current_issued_work_verifier_policy_v1(uuid,uuid,uuid) RETURNS boolean LANGUAGE sql AS
 'SELECT coalesce(current_setting(''fixture.allow'',true),''off'')=''on''';
\ir ../../sql/reality-isolate-work-verifier-wake-ledger-v1.sql

DO $qualification$
DECLARE
 o constant uuid:='11111111-1111-4111-8111-111111111111';
 e constant uuid:='22222222-2222-4222-8222-222222222222';
 t constant uuid:='33333333-3333-4333-8333-333333333333';
 g constant uuid:='44444444-4444-4444-8444-444444444444';
 x constant uuid:='55555555-5555-4555-8555-555555555555';
 receipt constant text:='sha256:'||repeat('a',64);
 policy constant text:='sha256:'||repeat('b',64);
 approval constant text:='sha256:'||repeat('c',64);
 sender constant text:='dpl_ExactSender';
 recipient constant text:='dpl_ExactVerifier';
 stage jsonb; ack jsonb; fp text;
BEGIN
 IF has_function_privilege('anon','public.reality_exact_work_verifier_wake_delivery_v1(text,uuid,uuid,text,text,text,text,uuid,text)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_exact_work_verifier_wake_delivery_v1(text,uuid,uuid,text,text,text,text,uuid,text)','EXECUTE')
 OR has_table_privilege('service_role','reality_internal.isolate_work_verifier_wake_delivery_v1','UPDATE')
 THEN RAISE EXCEPTION 'leaky transport privilege'; END IF;
 IF (SELECT count(*) FROM reality_internal.isolate_work_verifier_wake_delivery_v1)<>0
 THEN RAISE EXCEPTION 'passive install created a record'; END IF;
 INSERT INTO reality_internal.isolate_work_verifier_issued_scope_v1 VALUES(o,e,t,receipt,policy,approval,g);
 INSERT INTO reality_internal.archived_work_event_approval_v1 VALUES(e,o,approval,sender);
 PERFORM set_config('fixture.allow','on',true);
 IF public.reality_exact_work_verifier_wake_delivery_v1('ack',o,t,receipt,sender,recipient,policy,g,receipt) IS NOT NULL
 OR public.reality_exact_work_verifier_wake_delivery_v1('stage',x,t,receipt,sender,recipient,policy,NULL,NULL) IS NOT NULL
 OR public.reality_exact_work_verifier_wake_delivery_v1('stage',o,t,receipt,'dpl_ForeignSender',recipient,policy,NULL,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'unstaged, foreign or wrong-deployment receipt passed'; END IF;
 stage:=public.reality_exact_work_verifier_wake_delivery_v1('stage',o,t,receipt,sender,recipient,policy,NULL,NULL);
 fp:=stage->>'wake_fingerprint';
 IF stage->>'status' IS DISTINCT FROM 'VERIFIER_WAKE_PENDING'
 OR stage->>'intent_id' IS DISTINCT FROM g::text
 OR stage IS DISTINCT FROM public.reality_exact_work_verifier_wake_delivery_v1('stage',o,t,receipt,sender,recipient,policy,NULL,NULL)
 OR public.reality_exact_work_verifier_wake_delivery_v1('stage',o,t,receipt,sender,'dpl_DifferentVerifier',policy,NULL,NULL) IS NOT NULL
 OR public.reality_exact_work_verifier_wake_delivery_v1('ack',o,t,receipt,sender,recipient,policy,x,fp) IS NOT NULL
 OR public.reality_exact_work_verifier_wake_delivery_v1('ack',o,t,receipt,sender,recipient,policy,g,receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'incorrect staging, scope or ack identity'; END IF;
 ack:=public.reality_exact_work_verifier_wake_delivery_v1('ack',o,t,receipt,sender,recipient,policy,g,fp);
 IF ack->>'status' IS DISTINCT FROM 'VERIFIER_WAKE_ACKNOWLEDGED'
 OR ack->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR ack->'verification_received' IS DISTINCT FROM 'false'::jsonb
 OR ack IS DISTINCT FROM public.reality_exact_work_verifier_wake_delivery_v1('stage',o,t,receipt,sender,recipient,policy,NULL,NULL)
 OR ack IS DISTINCT FROM public.reality_exact_work_verifier_wake_delivery_v1('ack',o,t,receipt,sender,recipient,policy,g,fp)
 OR (SELECT count(*) FROM reality_internal.isolate_work_verifier_wake_delivery_v1)<>1
 THEN RAISE EXCEPTION 'invalid or duplicated transport receipt'; END IF;
 PERFORM set_config('fixture.allow','off',true);
 IF public.reality_exact_work_verifier_wake_delivery_v1('stage',o,t,receipt,sender,recipient,policy,NULL,NULL) IS NOT NULL
 OR public.reality_exact_work_verifier_wake_delivery_v1('ack',o,t,receipt,sender,recipient,policy,g,fp) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked policy reused transport receipt'; END IF;
 RAISE NOTICE 'work verifier wake: exact route, scope, stage, ack, replay and revocation passed';
END $qualification$;
