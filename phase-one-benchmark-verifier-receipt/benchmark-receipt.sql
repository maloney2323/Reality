BEGIN;
DO $g$ BEGIN
 IF current_user<>'postgres' OR NOT reality_internal.frozen_work_archive_exact_source_v1()
 OR NOT EXISTS(SELECT FROM pg_class WHERE oid='reality_internal.governed_original_independent_final_receipts_v1'::regclass AND relrowsecurity)
 THEN RAISE EXCEPTION 'EXACT_BENCHMARK_RECEIPT_BOUNDARY_REQUIRED'; END IF;
END $g$;
CREATE ROLE reality_work_historical_receipt_v1 NOLOGIN NOINHERIT NOBYPASSRLS;
GRANT USAGE ON SCHEMA reality_internal,extensions TO reality_work_historical_receipt_v1;
CREATE TABLE reality_internal.work_historical_receipt_scope_v1(
 key_id uuid PRIMARY KEY,archive_key_id uuid NOT NULL REFERENCES reality_internal.frozen_work_archive_source_binding_v1,
 vault_key_id uuid NOT NULL,source_scope_sha256 text NOT NULL CHECK(source_scope_sha256~'^sha256:[a-f0-9]{64}$'),
 expires_at timestamptz NOT NULL,revoked_at timestamptz);
CREATE TABLE reality_internal.work_historical_receipt_member_v1(
 key_id uuid REFERENCES reality_internal.work_historical_receipt_scope_v1,
 member_sha256 text NOT NULL CHECK(member_sha256~'^sha256:[a-f0-9]{64}$'),
 original_work_id text NOT NULL CHECK(original_work_id~'^[[:alnum:]_.:/-]{1,255}$'),
 receipt_id uuid NOT NULL,source_ref text NOT NULL,source_owner_id uuid NOT NULL,
 PRIMARY KEY(key_id,member_sha256,original_work_id,receipt_id));
REVOKE ALL ON TABLE reality_internal.work_historical_receipt_scope_v1,reality_internal.work_historical_receipt_member_v1
 FROM PUBLIC,anon,authenticated,service_role;
ALTER TABLE reality_internal.work_historical_receipt_scope_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE reality_internal.work_historical_receipt_member_v1 ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON reality_internal.work_historical_receipt_member_v1 TO reality_work_historical_receipt_v1;
CREATE POLICY exact_work_historical_member_v1 ON reality_internal.work_historical_receipt_member_v1
 FOR SELECT TO reality_work_historical_receipt_v1 USING (key_id::text=current_setting('reality.work_history_key',true));
GRANT SELECT(owner_id,original_work_id,receipt_id,source_ref,final_evidence_sha256,outcome,recorded_at,production_changed)
 ON reality_internal.governed_original_independent_final_receipts_v1 TO reality_work_historical_receipt_v1;
CREATE POLICY exact_work_historical_receipt_v1 ON reality_internal.governed_original_independent_final_receipts_v1
 FOR SELECT TO reality_work_historical_receipt_v1 USING (EXISTS(
 SELECT FROM reality_internal.work_historical_receipt_member_v1 m WHERE m.receipt_id=governed_original_independent_final_receipts_v1.receipt_id
 AND m.source_owner_id=governed_original_independent_final_receipts_v1.owner_id
 AND m.original_work_id=governed_original_independent_final_receipts_v1.original_work_id
 AND m.source_ref=governed_original_independent_final_receipts_v1.source_ref));
-- Private, exact binding lookup. Challenge reads configuration and key only.
CREATE FUNCTION reality_internal.work_historical_receipt_profile_v1(
 kid uuid,own uuid,inv text,dep text,man text,deadline bigint,member text,orig text,rid uuid
) RETURNS TABLE(seed bytea,scope text) LANGUAGE sql SECURITY DEFINER SET search_path='' AS $profile$
 SELECT decode(v.decrypted_secret::jsonb->>'seed','hex'),s.source_scope_sha256
 FROM reality_internal.work_historical_receipt_scope_v1 s
 JOIN reality_internal.frozen_work_archive_source_binding_v1 a ON a.key_id=s.archive_key_id
 JOIN vault.decrypted_secrets v ON v.id=s.vault_key_id
 WHERE reality_internal.frozen_work_archive_exact_source_v1()
 AND s.key_id=kid AND s.key_id<>a.key_id AND s.vault_key_id<>a.vault_key_id
 AND (a.owner_id,a.inventory_sha256,a.deployment_id,a.manifest_sha256)=(own,inv,dep,man)
 AND a.revoked_at IS NULL AND a.bound_at<=clock_timestamp() AND s.revoked_at IS NULL
 AND least(s.expires_at,a.expires_at)>=to_timestamp(deadline)
 AND v.decrypted_secret::jsonb->>'purpose'='EXACT_BENCHMARK_WORK_VERIFIER_V1'
 AND v.decrypted_secret::jsonb->>'seed'~'^[a-f0-9]{64}$'
 AND CASE WHEN member IS NULL THEN true ELSE EXISTS(
 SELECT FROM reality_internal.work_historical_receipt_member_v1 m
 JOIN reality_internal.employee_discovery_observations_v1 o ON o.owner_id=m.source_owner_id AND o.source_ref=m.source_ref
 CROSS JOIN LATERAL jsonb_array_elements(a.opaque_members) x(item)
 WHERE m.key_id=s.key_id AND m.source_owner_id=a.source_owner_id
 AND (m.member_sha256,m.original_work_id,m.receipt_id)=(member,orig,rid)
 AND x.item->>0=member AND member='sha256:'||encode(sha256(convert_to(o.source_identity,'UTF8')),'hex')
 AND x.item->>1=o.evidence_sha256 AND x.item->>2=o.source_family AND x.item->>3=o.disposition
 AND (x.item->>4)::timestamptz=o.first_discovered_at) END;
$profile$;
REVOKE ALL ON FUNCTION reality_internal.work_historical_receipt_profile_v1(uuid,uuid,text,text,text,bigint,text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION reality_internal.work_historical_receipt_profile_v1(uuid,uuid,text,text,text,bigint,text,text,uuid) TO reality_work_historical_receipt_v1;
CREATE FUNCTION public.reality_work_verifier_receipt_v1(p_phase text,p_owner uuid,p_inventory text,p_deployment text,
 p_manifest text,p_key_id uuid,p_approval text,p_nonce uuid,p_expires bigint,p_member text,p_original text,p_receipt uuid,p_mac text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $rpc$
DECLARE req text; response jsonb; evidence jsonb; digest text; k record; t timestamptz:=clock_timestamp();
BEGIN
 IF NOT row_security_active('reality_internal.governed_original_independent_final_receipts_v1'::regclass)
 OR has_table_privilege(current_user,'reality_internal.governed_original_independent_final_receipts_v1','INSERT,UPDATE,DELETE,TRUNCATE')
 OR coalesce(p_phase,'') NOT IN ('challenge','read') OR p_owner IS NULL OR p_key_id IS NULL OR p_nonce IS NULL
 OR coalesce(p_mac,'')!~'^[a-f0-9]{64}$' OR p_expires IS NULL OR p_expires<=extract(epoch FROM t)
 OR p_expires>extract(epoch FROM t)+(CASE WHEN p_phase='read' THEN 45 ELSE 120 END)
 OR (p_phase='challenge' AND NOT(p_approval IS NULL AND p_member IS NULL AND p_original IS NULL AND p_receipt IS NULL))
 OR (p_phase='read' AND (coalesce(p_approval,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_member,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_original,'')!~'^[[:alnum:]_.:/-]{1,255}$' OR p_receipt IS NULL)) THEN RETURN NULL; END IF;
 -- Authenticate against the private key slot before any member or receipt lookup.
 SELECT * INTO k FROM reality_internal.work_historical_receipt_profile_v1(p_key_id,p_owner,p_inventory,p_deployment,p_manifest,p_expires,NULL,NULL,NULL);
 IF NOT FOUND THEN RETURN NULL; END IF;
 req:=concat_ws(chr(10),'reality-work-verifier-receipt-request-v1',p_phase,'hvkfreoagbrphwghjajw','txqgqqievsttobujcsli',
 p_owner::text,p_inventory,p_deployment,p_manifest,p_key_id::text,coalesce(p_approval,'-'),p_nonce::text,p_expires::text,
 coalesce(p_member,'-'),coalesce(p_original,'-'),coalesce(p_receipt::text,'-'));
 IF extensions.hmac(convert_to(req,'UTF8'),k.seed,'sha256')<>decode(p_mac,'hex') THEN RETURN NULL; END IF;
 IF p_phase='read' THEN
  IF NOT EXISTS(SELECT FROM reality_internal.work_historical_receipt_profile_v1(p_key_id,p_owner,p_inventory,p_deployment,p_manifest,p_expires,p_member,p_original,p_receipt))
  THEN RETURN NULL; END IF;
  PERFORM set_config('reality.work_history_key',p_key_id::text,true);
  SELECT jsonb_build_object('final_evidence_sha256',r.final_evidence_sha256,'outcome',r.outcome,'recorded_at',r.recorded_at)
  INTO evidence FROM reality_internal.governed_original_independent_final_receipts_v1 r
  JOIN reality_internal.work_historical_receipt_member_v1 m ON (m.receipt_id,m.source_owner_id,m.original_work_id,m.source_ref)=(r.receipt_id,r.owner_id,r.original_work_id,r.source_ref)
  WHERE (m.key_id,m.member_sha256,m.original_work_id,m.receipt_id)=(p_key_id,p_member,p_original,p_receipt)
  AND r.outcome='SUCCEEDED' AND r.production_changed IS FALSE AND r.recorded_at<=t
  AND r.final_evidence_sha256~'^sha256:[a-f0-9]{64}$';
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 IF extract(epoch FROM clock_timestamp())>=p_expires THEN RETURN NULL; END IF;
 response:=jsonb_build_object('status',CASE p_phase WHEN 'challenge' THEN 'SIGNED_WORK_VERIFIER_CAPABILITY_CONFIRMED' ELSE 'SIGNED_WORK_HISTORICAL_RECEIPT_READ' END,
 'source_project_ref','hvkfreoagbrphwghjajw','destination_project_ref','txqgqqievsttobujcsli','owner_id',p_owner,
 'inventory_sha256',p_inventory,'deployment_id',p_deployment,'manifest_sha256',p_manifest,'key_id',p_key_id,
 'approval_receipt_sha256',p_approval,'nonce',p_nonce,'expires',p_expires,'source_scope_sha256',k.scope,
 'member_sha256',p_member,'original_work_id',p_original,'benchmark_receipt_id',p_receipt,
 'receipt_read',p_phase='read','job_readiness_verified',false,'execution_authorized',false);
 IF p_phase='read' THEN response:=response||jsonb_build_object('evidence',evidence); END IF;
 digest:='sha256:'||encode(sha256(convert_to(response::text,'UTF8')),'hex');
 RETURN jsonb_build_object('payload',response,'receipt_sha256',digest,'mac',
 encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-verifier-receipt-response-v1',req,digest),'UTF8'),k.seed,'sha256'),'hex'));
END $rpc$;
GRANT CREATE ON SCHEMA public TO reality_work_historical_receipt_v1;
GRANT reality_work_historical_receipt_v1 TO postgres WITH SET TRUE;
ALTER FUNCTION public.reality_work_verifier_receipt_v1(text,uuid,text,text,text,uuid,text,uuid,bigint,text,text,uuid,text) OWNER TO reality_work_historical_receipt_v1;
REVOKE CREATE ON SCHEMA public FROM reality_work_historical_receipt_v1;
REVOKE ALL ON FUNCTION public.reality_work_verifier_receipt_v1(text,uuid,text,text,text,uuid,text,uuid,bigint,text,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_work_verifier_receipt_v1(text,uuid,text,text,text,uuid,text,uuid,bigint,text,text,uuid,text) TO anon;
REVOKE SET OPTION FOR reality_work_historical_receipt_v1 FROM postgres;
COMMIT;
