BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regprocedure('extensions.hmac(bytea,bytea,text)') IS NULL
 THEN RAISE EXCEPTION 'ISOLATED_SIGNED_WORK_PROBE_REQUIRED'; END IF;
END $guard$;

-- A trusted operator may pre-stage exactly one short-lived nonce for this
-- exact Preview. This table is deliberately unrelated to any Work evidence.
CREATE TABLE reality_internal.isolate_work_transport_probe_v1(
 nonce uuid PRIMARY KEY, owner_id uuid NOT NULL, deployment_id text NOT NULL,
 preview_origin text NOT NULL, vault_key_id uuid NOT NULL, opened_at timestamptz NOT NULL,
 expires_epoch bigint NOT NULL, launched_at timestamptz, confirmed_at timestamptz,
 receipt_sha256 text UNIQUE, revoked_at timestamptz,
 CHECK(deployment_id~'^dpl_[a-zA-Z0-9]{8,96}$'),
 CHECK(preview_origin~'^https://[a-z0-9][a-z0-9-]{5,90}[.]vercel[.]app$'),
 CHECK(expires_epoch<=extract(epoch FROM opened_at)+300 AND expires_epoch>extract(epoch FROM opened_at)),
 CHECK(launched_at IS NULL OR launched_at>=opened_at),
 CHECK(confirmed_at IS NULL OR launched_at IS NOT NULL AND confirmed_at>=launched_at),
 CHECK((confirmed_at IS NULL)=(receipt_sha256 IS NULL))
);
ALTER TABLE reality_internal.isolate_work_transport_probe_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_transport_probe_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_isolate_work_transport_probe_v1(
 p_phase text,p_owner uuid,p_deployment text,p_origin text,p_nonce uuid,p_expires bigint,p_mac text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $probe$
DECLARE
 row_data reality_internal.isolate_work_transport_probe_v1%ROWTYPE;
 at_time timestamptz:=clock_timestamp(); secret jsonb; packet text; probe_key bytea;
 domain constant text:='reality-work-queue-roundtrip-v1'; status text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR coalesce(p_phase,'') NOT IN ('launch','read','confirm') OR coalesce(p_mac,'')!~'^[a-f0-9]{64}$'
 OR p_expires IS NULL OR p_expires<=extract(epoch FROM at_time) THEN RETURN NULL; END IF;
 SELECT * INTO row_data FROM reality_internal.isolate_work_transport_probe_v1
 WHERE nonce=p_nonce AND owner_id=p_owner AND deployment_id=p_deployment AND preview_origin=p_origin
 AND expires_epoch=p_expires AND opened_at<=at_time AND revoked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 secret:=reality_internal.ppf_employee_delivery_secret_v1(row_data.vault_key_id);
 IF coalesce(secret->>'seed','')!~'^[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 probe_key:=extensions.hmac(convert_to(domain||':probe-key','UTF8'),decode(secret->>'seed','hex'),'sha256');
 packet:=concat_ws(chr(10),domain,p_phase,'txqgqqievsttobujcsli',p_deployment,p_origin,p_nonce::text,p_expires::text);
 IF extensions.hmac(convert_to(packet,'UTF8'),probe_key,'sha256')<>decode(p_mac,'hex') THEN RETURN NULL; END IF;
 IF p_phase='launch' AND row_data.launched_at IS NULL THEN
  UPDATE reality_internal.isolate_work_transport_probe_v1 SET launched_at=at_time
  WHERE nonce=p_nonce RETURNING * INTO row_data;
 ELSIF p_phase='confirm' THEN
  IF row_data.launched_at IS NULL THEN RETURN NULL; END IF;
  IF row_data.confirmed_at IS NULL THEN
   UPDATE reality_internal.isolate_work_transport_probe_v1 SET confirmed_at=at_time,
    receipt_sha256='sha256:'||encode(sha256(convert_to(jsonb_build_array(domain,'no-effect-callback',
     p_deployment,p_origin,p_nonce,p_expires,row_data.launched_at,at_time)::text,'UTF8')),'hex')
   WHERE nonce=p_nonce RETURNING * INTO row_data;
  END IF;
 END IF;
 status:=CASE WHEN row_data.confirmed_at IS NOT NULL THEN 'WORK_TRANSPORT_PROBE_CONFIRMED'
              WHEN row_data.launched_at IS NOT NULL THEN 'WORK_TRANSPORT_PROBE_PENDING'
              ELSE 'WORK_TRANSPORT_PROBE_STAGED' END;
 RETURN jsonb_build_object('status',status,'receipt',row_data.receipt_sha256,
  'observed_epoch',floor(extract(epoch FROM row_data.confirmed_at)),
  'execution_authorized',false,'approval_activated',false,'backlog_read',false,
  'model_spend_authorized',false,'batch_ready',false);
END $probe$;
REVOKE ALL ON FUNCTION public.reality_isolate_work_transport_probe_v1(text,uuid,text,text,uuid,bigint,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_isolate_work_transport_probe_v1(text,uuid,text,text,uuid,bigint,text) TO service_role;

-- A registration signature proves knowledge of the scoped seed. Also demand
-- an actual separately recorded callback receipt for the direct queue mode.
-- This does not insert a readiness binding or advance any batch.
DO $endorsement$
DECLARE f regprocedure; current_body text; patched text; old_text text; new_text text;
BEGIN
 f:=to_regprocedure('reality_internal.stage_signed_work_batch_transport_proof_v1(uuid,text,text,text,text,text,text,uuid,bigint,bigint,text,text,text)');
 IF f IS NULL THEN RAISE EXCEPTION 'EXACT_WORK_TRANSPORT_PROOF_WRITER_REQUIRED'; END IF;
 current_body:=pg_get_functiondef(f);
 old_text:=$old$ INSERT INTO reality_internal.isolate_work_batch_transport_proof_v1($old$;
 new_text:=$new$ IF p_mode='PREVIEW_NATIVE_QUEUE' AND NOT EXISTS (
  SELECT FROM reality_internal.isolate_work_transport_probe_v1 q
  WHERE q.owner_id=p_owner AND q.deployment_id=p_deployment AND q.preview_origin=p_origin
   AND q.vault_key_id=p_vault AND q.receipt_sha256=p_receipt AND q.confirmed_at IS NOT NULL
   AND floor(extract(epoch FROM q.confirmed_at))=p_observed AND q.revoked_at IS NULL
   AND q.expires_epoch>extract(epoch FROM clock_timestamp()) FOR SHARE
 ) THEN RETURN false; END IF;
 INSERT INTO reality_internal.isolate_work_batch_transport_proof_v1($new$;
 patched:=replace(current_body,old_text,new_text);
 IF patched=current_body THEN RAISE EXCEPTION 'EXACT_WORK_PROBE_ENDORSEMENT_SPLICE_NOT_FOUND'; END IF;
 EXECUTE patched;

 f:='reality_internal.has_current_work_batch_transport_proof_v1(uuid,text,text,text)'::regprocedure;
 current_body:=pg_get_functiondef(f);
 old_text:=$old$  AND b.bound_at<=clock_timestamp() AND b.expires_at>=t.expires_at FOR SHARE OF t,b NOWAIT$old$;
 new_text:=$new$  AND b.bound_at<=clock_timestamp() AND b.expires_at>=t.expires_at
  AND (t.transport_mode<>'PREVIEW_NATIVE_QUEUE' OR EXISTS (
   SELECT FROM reality_internal.isolate_work_transport_probe_v1 q
   WHERE q.owner_id=t.owner_id AND q.deployment_id=t.deployment_id AND q.preview_origin=t.preview_origin
    AND q.vault_key_id=t.vault_key_id AND q.receipt_sha256=t.receipt_sha256
    AND q.confirmed_at IS NOT NULL AND q.revoked_at IS NULL FOR SHARE
  )) FOR SHARE OF t,b NOWAIT$new$;
 patched:=replace(current_body,old_text,new_text);
 IF patched=current_body THEN RAISE EXCEPTION 'EXACT_WORK_PROBE_REVOCATION_SPLICE_NOT_FOUND'; END IF;
 EXECUTE patched;
END $endorsement$;
COMMIT;
