-- Existing verifier preflight only. No receipt selector or input record is
-- accepted. Activation of historical reads requires a separately scoped
-- native target binding and current Reality Chat batch approval.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
 OR to_regprocedure('reality_internal.ppf_employee_delivery_secret_v1(uuid)') IS NULL
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_HISTORICAL_VERIFIER_PROBE_REQUIRED'; END IF;
END $guard$;
CREATE TABLE reality_internal.isolate_work_historical_receipt_capability_v1(
 owner_id uuid NOT NULL,inventory_sha256 text NOT NULL,deployment_id text NOT NULL,
 manifest_sha256 text NOT NULL,source_scope_sha256 text NOT NULL,archive_key_id uuid NOT NULL,
 key_id uuid NOT NULL UNIQUE,vault_key_id uuid NOT NULL UNIQUE,expires_at timestamptz NOT NULL,revoked_at timestamptz,
 nonce uuid,nonce_expires bigint,http_request_id bigint,verified_at timestamptz,capability_receipt_sha256 text,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id),
 FOREIGN KEY(owner_id,inventory_sha256,deployment_id)
  REFERENCES reality_internal.isolate_work_archive_donor_binding_v1(owner_id,inventory_sha256,deployment_id),
 CHECK(key_id<>archive_key_id),
 CHECK(source_scope_sha256~'^sha256:[a-f0-9]{64}$')
);
ALTER TABLE reality_internal.isolate_work_historical_receipt_capability_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_historical_receipt_capability_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.work_historical_receipt_probe_text_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_manifest text,p_key uuid,p_nonce uuid,p_expires bigint)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path='' AS $packet$
 SELECT concat_ws(chr(10),'reality-work-verifier-receipt-request-v1','challenge',
 'hvkfreoagbrphwghjajw','txqgqqievsttobujcsli',p_owner::text,p_inventory,p_deployment,p_manifest,
 p_key::text,'-',p_nonce::text,p_expires::text,'-','-','-');
$packet$;
REVOKE ALL ON FUNCTION reality_internal.work_historical_receipt_probe_text_v1(uuid,text,text,text,uuid,uuid,bigint)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.dispatch_work_historical_receipt_challenge_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_publishable text)
RETURNS bigint LANGUAGE plpgsql SET search_path='' AS $dispatch$
DECLARE b reality_internal.isolate_work_historical_receipt_capability_v1%ROWTYPE;
 sec jsonb; n uuid; until_at bigint; req text; sig text; h bigint;
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR coalesce(p_publishable,'')!~'^sb_publishable_[a-zA-Z0-9_-]{10,180}$' THEN RETURN NULL; END IF;
 SELECT x.* INTO b FROM reality_internal.isolate_work_historical_receipt_capability_v1 x
 JOIN reality_internal.isolate_work_archive_donor_binding_v1 d USING(owner_id,inventory_sha256,deployment_id,manifest_sha256)
 WHERE x.owner_id=p_owner AND x.inventory_sha256=p_inventory AND x.deployment_id=p_deployment
 AND x.revoked_at IS NULL AND d.revoked_at IS NULL AND d.key_id=x.archive_key_id
 AND d.vault_key_id<>x.vault_key_id AND d.source_scope_sha256<>x.source_scope_sha256
 AND least(x.expires_at,d.expires_at)>clock_timestamp()+interval '120 seconds'
 AND NOT EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
  WHERE c.owner_id=p_owner AND c.inventory_sha256=p_inventory AND c.deployment_id=p_deployment
   AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp())
 FOR UPDATE OF x NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF b.http_request_id IS NOT NULL AND b.nonce_expires>extract(epoch FROM clock_timestamp()) THEN RETURN b.http_request_id; END IF;
 sec:=reality_internal.ppf_employee_delivery_secret_v1(b.vault_key_id);
 IF sec->>'purpose' IS DISTINCT FROM 'EXACT_BENCHMARK_WORK_VERIFIER_V1'
 OR coalesce(sec->>'seed','')!~'^[0-9a-f]{64}$' THEN RETURN NULL; END IF;
 n:=gen_random_uuid(); until_at:=floor(extract(epoch FROM clock_timestamp()))::bigint+115;
 req:=reality_internal.work_historical_receipt_probe_text_v1(p_owner,p_inventory,p_deployment,b.manifest_sha256,b.key_id,n,until_at);
 sig:=encode(extensions.hmac(convert_to(req,'UTF8'),decode(sec->>'seed','hex'),'sha256'),'hex');
 SELECT net.http_post(url:='https://hvkfreoagbrphwghjajw.supabase.co/rest/v1/rpc/reality_work_verifier_receipt_v1',
  body:=jsonb_build_object('p_phase','challenge','p_owner',p_owner,'p_inventory',p_inventory,'p_deployment',p_deployment,
  'p_manifest',b.manifest_sha256,'p_key_id',b.key_id,'p_approval',NULL,'p_nonce',n,'p_expires',until_at,
  'p_member',NULL,'p_original',NULL,'p_receipt',NULL,'p_mac',sig),
  headers:=jsonb_build_object('apikey',p_publishable,'content-type','application/json'),timeout_milliseconds:=5500)
 INTO h;
 IF h IS NULL THEN RETURN NULL; END IF;
 UPDATE reality_internal.isolate_work_historical_receipt_capability_v1
 SET nonce=n,nonce_expires=until_at,http_request_id=h,verified_at=NULL,capability_receipt_sha256=NULL
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment;
 RETURN h;
END $dispatch$;
REVOKE ALL ON FUNCTION reality_internal.dispatch_work_historical_receipt_challenge_v1(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.verify_work_historical_receipt_challenge_v1(p_owner uuid,p_inventory text,p_deployment text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $verify$
DECLARE b reality_internal.isolate_work_historical_receipt_capability_v1%ROWTYPE;
 sec jsonb; raw text; q jsonb; message jsonb; expected jsonb; req text; dg text; sig text;
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RETURN NULL; END IF;
 SELECT x.* INTO b FROM reality_internal.isolate_work_historical_receipt_capability_v1 x
 JOIN reality_internal.isolate_work_archive_donor_binding_v1 d USING(owner_id,inventory_sha256,deployment_id,manifest_sha256)
 WHERE x.owner_id=p_owner AND x.inventory_sha256=p_inventory AND x.deployment_id=p_deployment
 AND x.revoked_at IS NULL AND d.revoked_at IS NULL AND d.key_id=x.archive_key_id AND d.vault_key_id<>x.vault_key_id
 AND least(x.expires_at,d.expires_at)>clock_timestamp()
 AND x.nonce_expires>extract(epoch FROM clock_timestamp()) FOR UPDATE OF x NOWAIT;
 IF NOT FOUND OR b.http_request_id IS NULL THEN RETURN NULL; END IF;
 SELECT content INTO raw FROM net._http_response WHERE id=b.http_request_id AND status_code=200
 AND content_type LIKE 'application/json%' AND NOT coalesce(timed_out,false) AND error_msg IS NULL AND octet_length(content)<=16000;
 IF raw IS NULL THEN RETURN NULL; END IF;
 q:=raw::jsonb; message:=q->'payload';
 expected:=jsonb_build_object('status','SIGNED_WORK_VERIFIER_CAPABILITY_CONFIRMED','source_project_ref','hvkfreoagbrphwghjajw',
  'destination_project_ref','txqgqqievsttobujcsli','owner_id',p_owner,'inventory_sha256',p_inventory,'deployment_id',p_deployment,
  'manifest_sha256',b.manifest_sha256,'key_id',b.key_id,'approval_receipt_sha256',NULL,'nonce',b.nonce,'expires',b.nonce_expires,
  'source_scope_sha256',b.source_scope_sha256,'member_sha256',NULL,'original_work_id',NULL,'benchmark_receipt_id',NULL,
  'receipt_read',false,'job_readiness_verified',false,'execution_authorized',false);
 IF message IS DISTINCT FROM expected OR jsonb_typeof(q) IS DISTINCT FROM 'object'
 OR q-ARRAY['payload','receipt_sha256','mac']<>'{}'::jsonb THEN RETURN NULL; END IF;
 dg:='sha256:'||encode(sha256(convert_to(message::text,'UTF8')),'hex');
 IF q->>'receipt_sha256' IS DISTINCT FROM dg THEN RETURN NULL; END IF;
 sec:=reality_internal.ppf_employee_delivery_secret_v1(b.vault_key_id);
 IF sec->>'purpose' IS DISTINCT FROM 'EXACT_BENCHMARK_WORK_VERIFIER_V1'
 OR coalesce(sec->>'seed','')!~'^[0-9a-f]{64}$' THEN RETURN NULL; END IF;
 req:=reality_internal.work_historical_receipt_probe_text_v1(p_owner,p_inventory,p_deployment,b.manifest_sha256,b.key_id,b.nonce,b.nonce_expires);
 sig:=encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-verifier-receipt-response-v1',req,dg),'UTF8'),decode(sec->>'seed','hex'),'sha256'),'hex');
 IF q->>'mac' IS DISTINCT FROM sig OR b.nonce_expires<=extract(epoch FROM clock_timestamp())
 OR (b.capability_receipt_sha256 IS NOT NULL AND b.capability_receipt_sha256<>dg) THEN RETURN NULL; END IF;
 UPDATE reality_internal.isolate_work_historical_receipt_capability_v1
 SET verified_at=coalesce(verified_at,clock_timestamp()),capability_receipt_sha256=dg
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment;
 RETURN jsonb_build_object('status','HISTORICAL_RECEIPT_CAPABILITY_VERIFIED','capability_receipt_sha256',dg,
  'receipt_read',false,'job_readiness_verified',false,'execution_authorized',false);
END $verify$;
REVOKE ALL ON FUNCTION reality_internal.verify_work_historical_receipt_challenge_v1(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
