\set ON_ERROR_STOP on
\ir ../../native-owner-work-source.pg.sql
\ir ../sql/reality-isolate-work-transport-probe-v1.sql
DO $native$
DECLARE
 owner uuid:=gen_random_uuid(); vault_id uuid:=gen_random_uuid(); nonce uuid:=gen_random_uuid();
 deployment text:='dpl_NoEffectFixture'; origin text:='https://reality-fixture-preview.vercel.app';
 at_time timestamptz:=clock_timestamp(); probe_expires bigint; member_expires bigint; observed bigint;
 domain constant text:='reality-work-queue-roundtrip-v1'; key bytea; mac text; launch_mac text; reg_mac text;
 receipt text; result jsonb; booked jsonb; inv text:='sha256:'||repeat('1',64); manifest text:='sha256:'||repeat('2',64);
 ready text:='sha256:'||repeat('3',64); scope text:='sha256:'||repeat('4',64);
BEGIN
 probe_expires:=floor(extract(epoch FROM at_time))::bigint+240;
 member_expires:=probe_expires+900;
 key:=extensions.hmac(convert_to(domain||':probe-key','UTF8'),decode(repeat('b',64),'hex'),'sha256');
 INSERT INTO reality_internal.isolate_work_transport_probe_v1(nonce,owner_id,deployment_id,preview_origin,vault_key_id,opened_at,expires_epoch)
 VALUES(nonce,owner,deployment,origin,vault_id,at_time,probe_expires);
 launch_mac:=encode(extensions.hmac(convert_to(concat_ws(chr(10),domain,'launch','txqgqqievsttobujcsli',deployment,
   origin,nonce::text,probe_expires::text),'UTF8'),key,'sha256'),'hex');
 mac:=encode(extensions.hmac(convert_to(concat_ws(chr(10),domain,'confirm','txqgqqievsttobujcsli',deployment,
   origin,nonce::text,probe_expires::text),'UTF8'),key,'sha256'),'hex');
 IF public.reality_isolate_work_transport_probe_v1('confirm',owner,deployment,origin,nonce,probe_expires,mac) IS NOT NULL
 OR public.reality_isolate_work_transport_probe_v1('launch',owner,deployment,origin,nonce,probe_expires,mac) IS NOT NULL
 OR public.reality_isolate_work_transport_probe_v1('launch',owner,'dpl_ForeignFixture',origin,nonce,probe_expires,launch_mac) IS NOT NULL
 THEN RAISE EXCEPTION 'UNLAUNCHED_WRONG_PURPOSE_OR_PREVIEW_PROBE_ACCEPTED'; END IF;
 result:=public.reality_isolate_work_transport_probe_v1('launch',owner,deployment,origin,nonce,probe_expires,launch_mac);
 IF result->>'status' IS DISTINCT FROM 'WORK_TRANSPORT_PROBE_PENDING' OR result->>'receipt' IS NOT NULL
 THEN RAISE EXCEPTION 'PROBE_LAUNCH_NOT_DURABLE'; END IF;
 result:=public.reality_isolate_work_transport_probe_v1('confirm',owner,deployment,origin,nonce,probe_expires,mac);
 booked:=public.reality_isolate_work_transport_probe_v1('confirm',owner,deployment,origin,nonce,probe_expires,mac);
 receipt:=result->>'receipt'; observed:=(result->>'observed_epoch')::bigint;
 IF result->>'status' IS DISTINCT FROM 'WORK_TRANSPORT_PROBE_CONFIRMED' OR receipt IS NULL OR booked IS DISTINCT FROM result
 OR result->'batch_ready' IS DISTINCT FROM 'false'::jsonb OR result->'backlog_read' IS DISTINCT FROM 'false'::jsonb
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_binding_v1 WHERE owner_id=owner)
 OR EXISTS(SELECT FROM reality_internal.external_observation_source_scope_v1 WHERE owner_id=owner)
 THEN RAISE EXCEPTION 'PROBE_MINTED_AUTHORITY_OR_DUPLICATED_RECEIPT'; END IF;

 -- Separate passive staging (simulated admin and existing readiness, no owner click).
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(
  owner,inv,manifest,1,1,'[]',at_time-interval '1 minute');
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(
  owner,inv,manifest,deployment,ready,at_time-interval '1 minute',to_timestamp(member_expires),NULL);
 reg_mac:=encode(extensions.hmac(convert_to(concat_ws(chr(10),domain,'noop'),'UTF8'),key,'sha256'),'hex');
 IF reality_internal.stage_signed_work_batch_transport_proof_v1(owner,inv,deployment,manifest,ready,scope,origin,
  vault_id,observed,member_expires,receipt,reg_mac,'PREVIEW_NATIVE_QUEUE')
 THEN RAISE EXCEPTION 'PROBE_ALONE_REGISTERED_TRANSPORT_PROOF'; END IF;
 reg_mac:=encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-transport-round-trip-v1',
  owner::text,inv,deployment,manifest,ready,scope,origin,vault_id::text,observed::text,member_expires::text,receipt,'PREVIEW_NATIVE_QUEUE'),
  'UTF8'),decode(repeat('b',64),'hex'),'sha256'),'hex');
 IF NOT reality_internal.stage_signed_work_batch_transport_proof_v1(owner,inv,deployment,manifest,ready,scope,origin,
  vault_id,observed,member_expires,receipt,reg_mac,'PREVIEW_NATIVE_QUEUE')
 THEN RAISE EXCEPTION 'VALID_PROBE_RECEIPT_NOT_ACCEPTED_IN_SEPARATE_STAGE'; END IF;
 IF NOT reality_internal.has_current_work_batch_transport_proof_v1(owner,inv,deployment,ready)
 OR EXISTS(SELECT FROM reality_internal.external_observation_source_scope_v1 WHERE owner_id=owner)
 THEN RAISE EXCEPTION 'VALID_TRANSPORT_PROOF_DID_NOT_REMAIN_PASSIVE'; END IF;
 UPDATE reality_internal.isolate_work_transport_probe_v1 q SET revoked_at=clock_timestamp()
 WHERE q.owner_id=owner;
 IF reality_internal.has_current_work_batch_transport_proof_v1(owner,inv,deployment,ready)
 OR public.reality_isolate_work_transport_probe_v1('confirm',owner,deployment,origin,nonce,probe_expires,mac) IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_PROBE_REUSED'; END IF;
 RAISE NOTICE 'synthetic round-trip confirmation durable and idempotent, separate signed readiness registration, probe revocation fences readiness, no owner grant';
END $native$;
