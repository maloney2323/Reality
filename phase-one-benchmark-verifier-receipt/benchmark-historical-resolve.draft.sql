BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR NOT reality_internal.frozen_work_archive_exact_source_v1()
 THEN RAISE EXCEPTION 'EXACT_BENCHMARK_REQUIRED'; END IF;
END $guard$;
GRANT reality_work_historical_receipt_v1 TO postgres WITH SET TRUE;
-- Called only after the existing RPC authenticated the full resolve packet.
-- The role cannot log in or execute this through PostgREST. This helper
-- carries no write or enumeration facility and returns at most one receipt.
CREATE FUNCTION reality_internal.resolve_frozen_work_historical_member_v1(
 kid uuid, own uuid, inv text, dep text, man text, member text, deadline bigint
) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' AS $resolve$
 WITH source AS (
  SELECT o.source_ref,o.owner_id
  FROM reality_internal.work_historical_receipt_scope_v1 s
  JOIN reality_internal.frozen_work_archive_source_binding_v1 a ON a.key_id=s.archive_key_id
  JOIN reality_internal.employee_discovery_observations_v1 o ON o.owner_id=a.source_owner_id
  CROSS JOIN LATERAL jsonb_array_elements(a.opaque_members) x(item)
  WHERE reality_internal.frozen_work_archive_exact_source_v1()
   AND s.key_id=kid AND s.revoked_at IS NULL AND a.revoked_at IS NULL AND a.bound_at<=clock_timestamp()
   AND least(s.expires_at,a.expires_at)>=to_timestamp(deadline)
   AND (a.owner_id,a.inventory_sha256,a.deployment_id,a.manifest_sha256)=(own,inv,dep,man)
   AND o.disposition='SETTLED_NO_REPLAY' AND o.production_changed IS FALSE
   AND x.item->>0=member AND member='sha256:'||encode(sha256(convert_to(o.source_identity,'UTF8')),'hex')
   AND x.item->>1=o.evidence_sha256 AND x.item->>2=o.source_family AND x.item->>3=o.disposition
   AND (x.item->>4)::timestamptz=o.first_discovered_at
 ), governed AS (
  SELECT r.original_work_id,r.receipt_id,r.final_evidence_sha256,r.outcome,r.recorded_at
  FROM source s JOIN reality_internal.governed_original_independent_final_receipts_v1 r
    ON r.owner_id=s.owner_id AND r.source_ref=s.source_ref
  WHERE r.outcome='SUCCEEDED' AND r.production_changed IS FALSE AND r.recorded_at<=clock_timestamp()
  LIMIT 2
 )
 SELECT jsonb_build_object('original_work_id',g.original_work_id,'benchmark_receipt_id',g.receipt_id,
  'evidence',jsonb_build_object('final_evidence_sha256',g.final_evidence_sha256,'outcome',g.outcome,'recorded_at',g.recorded_at))
 FROM governed g
 WHERE (SELECT count(*) FROM source)=1 AND (SELECT count(*) FROM governed)=1
 AND NOT EXISTS(SELECT FROM source s JOIN reality_internal.riley_native_independent_final_receipts_v1 r
  ON r.owner_id=s.owner_id AND r.source_ref=s.source_ref WHERE r.production_changed IS FALSE)
 AND g.final_evidence_sha256~'^sha256:[a-f0-9]{64}$';
$resolve$;
REVOKE ALL ON FUNCTION reality_internal.resolve_frozen_work_historical_member_v1(uuid,uuid,text,text,text,text,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION reality_internal.resolve_frozen_work_historical_member_v1(uuid,uuid,text,text,text,text,bigint)
 TO reality_work_historical_receipt_v1;
CREATE OR REPLACE FUNCTION public.reality_work_verifier_receipt_v1(p_phase text,p_owner uuid,p_inventory text,p_deployment text,
 p_manifest text,p_key_id uuid,p_approval text,p_nonce uuid,p_expires bigint,p_member text,p_original text,p_receipt uuid,p_mac text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $rpc$
DECLARE req text; response jsonb; evidence jsonb; resolved jsonb; digest text; k record; t timestamptz:=clock_timestamp();
BEGIN
 IF NOT row_security_active('reality_internal.governed_original_independent_final_receipts_v1'::regclass)
 OR has_table_privilege(current_user,'reality_internal.governed_original_independent_final_receipts_v1','INSERT,UPDATE,DELETE,TRUNCATE')
 OR coalesce(p_phase,'') NOT IN ('challenge','read','resolve') OR p_owner IS NULL OR p_key_id IS NULL OR p_nonce IS NULL
 OR coalesce(p_mac,'')!~'^[a-f0-9]{64}$' OR p_expires IS NULL OR p_expires<=extract(epoch FROM t)
 OR p_expires>extract(epoch FROM t)+(CASE WHEN p_phase IN ('read','resolve') THEN 45 ELSE 120 END)
 OR (p_phase='challenge' AND NOT(p_approval IS NULL AND p_member IS NULL AND p_original IS NULL AND p_receipt IS NULL))
 OR (p_phase='resolve' AND (coalesce(p_approval,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_member,'')!~'^sha256:[a-f0-9]{64}$' OR p_original IS NOT NULL OR p_receipt IS NOT NULL))
 OR (p_phase='read' AND (coalesce(p_approval,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_member,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_original,'')!~'^[[:alnum:]_.:/-]{1,256}$' OR p_receipt IS NULL)) THEN RETURN NULL; END IF;
 -- Authenticate against the private key slot before any member or receipt lookup.
 SELECT * INTO k FROM reality_internal.work_historical_receipt_profile_v1(p_key_id,p_owner,p_inventory,p_deployment,p_manifest,p_expires,NULL,NULL,NULL);
 IF NOT FOUND THEN RETURN NULL; END IF;
 req:=concat_ws(chr(10),'reality-work-verifier-receipt-request-v1',p_phase,'hvkfreoagbrphwghjajw','txqgqqievsttobujcsli',
 p_owner::text,p_inventory,p_deployment,p_manifest,p_key_id::text,coalesce(p_approval,'-'),p_nonce::text,p_expires::text,
 coalesce(p_member,'-'),coalesce(p_original,'-'),coalesce(p_receipt::text,'-'));
 IF extensions.hmac(convert_to(req,'UTF8'),k.seed,'sha256')<>decode(p_mac,'hex') THEN RETURN NULL; END IF;
 IF p_phase='resolve' THEN
  resolved:=reality_internal.resolve_frozen_work_historical_member_v1(
   p_key_id,p_owner,p_inventory,p_deployment,p_manifest,p_member,p_expires);
  evidence:=resolved->'evidence';
 ELSIF p_phase='read' THEN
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
 response:=jsonb_build_object('status',CASE p_phase WHEN 'challenge' THEN 'SIGNED_WORK_VERIFIER_CAPABILITY_CONFIRMED' ELSE CASE WHEN evidence IS NULL THEN 'HISTORICAL_RECEIPT_HOLD' ELSE 'SIGNED_WORK_HISTORICAL_RECEIPT_READ' END END,
 'source_project_ref','hvkfreoagbrphwghjajw','destination_project_ref','txqgqqievsttobujcsli','owner_id',p_owner,
 'inventory_sha256',p_inventory,'deployment_id',p_deployment,'manifest_sha256',p_manifest,'key_id',p_key_id,
 'approval_receipt_sha256',p_approval,'nonce',p_nonce,'expires',p_expires,'source_scope_sha256',k.scope,
 'member_sha256',p_member,'original_work_id',coalesce(p_original,resolved->>'original_work_id'),'benchmark_receipt_id',coalesce(p_receipt::text,resolved->>'benchmark_receipt_id'),
 'receipt_read',evidence IS NOT NULL,'job_readiness_verified',false,'execution_authorized',false);
 IF evidence IS NOT NULL THEN response:=response||jsonb_build_object('evidence',evidence); END IF;
 digest:='sha256:'||encode(sha256(convert_to(response::text,'UTF8')),'hex');
 RETURN jsonb_build_object('payload',response,'receipt_sha256',digest,'mac',
 encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-verifier-receipt-response-v1',req,digest),'UTF8'),k.seed,'sha256'),'hex'));
END $rpc$;

REVOKE SET OPTION FOR reality_work_historical_receipt_v1 FROM postgres;
COMMIT;
