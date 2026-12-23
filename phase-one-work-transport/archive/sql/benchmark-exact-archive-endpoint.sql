-- Narrow read-only Benchmark export. No source/job/settlement writes.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR
  (SELECT encode(sha256(convert_to(system_identifier::text,'UTF8')),'hex') FROM pg_catalog.pg_control_system())
   IS DISTINCT FROM '1a11b3c6f4a0e8035d012588726324a4e7a09192265b11ea8222c90f8af418af'
 OR NOT EXISTS(SELECT FROM pg_catalog.pg_class WHERE oid='reality_internal.employee_discovery_observations_v1'::regclass AND relrowsecurity)
 THEN RAISE EXCEPTION 'FROZEN_WORK_ARCHIVE_SOURCE_MISMATCH'; END IF;
END $guard$;
CREATE ROLE reality_frozen_work_archive_v1 NOLOGIN NOINHERIT NOBYPASSRLS NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION;
GRANT USAGE ON SCHEMA reality_internal,extensions TO reality_frozen_work_archive_v1;
CREATE TABLE reality_internal.frozen_work_archive_source_binding_v1(
 key_id uuid PRIMARY KEY,source_owner_id uuid NOT NULL,owner_id uuid NOT NULL,inventory_sha256 text NOT NULL,
 deployment_id text NOT NULL,manifest_sha256 text NOT NULL,source_scope_sha256 text NOT NULL,
 vault_key_id uuid NOT NULL,opaque_members jsonb NOT NULL,bound_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL,revoked_at timestamptz,
 CHECK(expires_at>bound_at),CHECK(jsonb_typeof(opaque_members)='array' AND jsonb_array_length(opaque_members)=128),
 CHECK(inventory_sha256~'^sha256:[a-f0-9]{64}$' AND manifest_sha256='sha256:'||encode(sha256(convert_to(opaque_members::text,'UTF8')),'hex')
 AND source_scope_sha256~'^sha256:[a-f0-9]{64}$'),CHECK(deployment_id~'^dpl_[a-zA-Z0-9]{8,96}$'));
ALTER TABLE reality_internal.frozen_work_archive_source_binding_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.frozen_work_archive_source_binding_v1 FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON reality_internal.frozen_work_archive_source_binding_v1 TO reality_frozen_work_archive_v1;
CREATE POLICY frozen_work_archive_binding_current_v1 ON reality_internal.frozen_work_archive_source_binding_v1 FOR SELECT TO reality_frozen_work_archive_v1
 USING (revoked_at IS NULL AND bound_at<=clock_timestamp() AND expires_at>clock_timestamp());
GRANT SELECT(owner_id,source_identity,evidence_sha256,source_family,disposition,first_discovered_at,source_observed_at,
 source_ref,employee,title,qualified_job_created,shift_authorized,installation_authorized,production_changed)
 ON reality_internal.employee_discovery_observations_v1 TO reality_frozen_work_archive_v1;
CREATE POLICY frozen_work_archive_members_only_v1 ON reality_internal.employee_discovery_observations_v1 FOR SELECT TO reality_frozen_work_archive_v1 USING (
 NOT(qualified_job_created OR shift_authorized OR installation_authorized OR production_changed) AND EXISTS(
 SELECT FROM reality_internal.frozen_work_archive_source_binding_v1 k CROSS JOIN LATERAL jsonb_array_elements(k.opaque_members) u(x)
 WHERE k.source_owner_id=employee_discovery_observations_v1.owner_id
 AND k.key_id::text=current_setting('reality.frozen_archive_key_id',true)
 AND x->>0='sha256:'||encode(sha256(convert_to(employee_discovery_observations_v1.source_identity,'UTF8')),'hex')
 AND x->>1=employee_discovery_observations_v1.evidence_sha256 AND x->>2=employee_discovery_observations_v1.source_family
 AND x->>3=employee_discovery_observations_v1.disposition
 AND (x->>4)::timestamptz=employee_discovery_observations_v1.first_discovered_at));
CREATE FUNCTION reality_internal.frozen_work_archive_exact_source_v1() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $scope$
 SELECT (SELECT encode(sha256(convert_to(system_identifier::text,'UTF8')),'hex') FROM pg_catalog.pg_control_system())
 ='1a11b3c6f4a0e8035d012588726324a4e7a09192265b11ea8222c90f8af418af'
 $scope$;
CREATE FUNCTION reality_internal.frozen_work_archive_dedicated_key_v1(p_key_id uuid) RETURNS bytea
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $key$
 SELECT decode(s.decrypted_secret,'hex') FROM reality_internal.frozen_work_archive_source_binding_v1 k
 JOIN vault.decrypted_secrets s ON s.id=k.vault_key_id
 WHERE reality_internal.frozen_work_archive_exact_source_v1() AND k.key_id=p_key_id
 AND k.revoked_at IS NULL AND k.bound_at<=clock_timestamp() AND k.expires_at>clock_timestamp()
 AND s.decrypted_secret~'^[a-f0-9]{64}$'
 $key$;
REVOKE ALL ON FUNCTION reality_internal.frozen_work_archive_exact_source_v1(),
 reality_internal.frozen_work_archive_dedicated_key_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION reality_internal.frozen_work_archive_exact_source_v1(),
 reality_internal.frozen_work_archive_dedicated_key_v1(uuid) TO reality_frozen_work_archive_v1;
CREATE FUNCTION public.reality_work_archive_export_v1(p_phase text,p_owner uuid,p_inventory text,p_deployment text,
 p_manifest text,p_key_id uuid,p_approval text,p_nonce uuid,p_expires bigint,p_mac text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $endpoint$
DECLARE k reality_internal.frozen_work_archive_source_binding_v1%ROWTYPE; seed bytea; request_text text;
 payload jsonb; receipt text; members jsonb; n int; nd int; active_n int; stale_n int; settled_n int;
 check_time timestamptz:=clock_timestamp();
BEGIN
 IF reality_internal.frozen_work_archive_exact_source_v1() IS DISTINCT FROM true
 OR NOT row_security_active('reality_internal.employee_discovery_observations_v1'::regclass)
 OR NOT has_column_privilege(current_user,'reality_internal.employee_discovery_observations_v1','source_identity','SELECT')
 OR NOT has_column_privilege(current_user,'reality_internal.employee_discovery_observations_v1','first_discovered_at','SELECT')
 OR has_table_privilege(current_user,'reality_internal.employee_discovery_observations_v1','INSERT,UPDATE,DELETE,TRUNCATE')
 OR NOT EXISTS(SELECT FROM pg_catalog.pg_policy
  WHERE polrelid='reality_internal.employee_discovery_observations_v1'::regclass AND polname='frozen_work_archive_members_only_v1')
 OR coalesce(p_phase,'') NOT IN ('challenge','export') OR p_owner IS NULL OR p_key_id IS NULL OR p_nonce IS NULL
 OR coalesce(p_mac,'')!~'^[a-f0-9]{64}$' OR p_expires IS NULL OR p_expires<=extract(epoch FROM check_time)
 OR p_expires>extract(epoch FROM check_time)+(CASE WHEN p_phase='export' THEN 45 ELSE 120 END)
 OR (p_phase='challenge' AND p_approval IS NOT NULL)
 OR (p_phase='export' AND coalesce(p_approval,'')!~'^sha256:[a-f0-9]{64}$') THEN RETURN NULL; END IF;
 SELECT * INTO k FROM reality_internal.frozen_work_archive_source_binding_v1
 WHERE key_id=p_key_id AND owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment AND manifest_sha256=p_manifest;
 IF NOT FOUND OR k.expires_at<to_timestamp(p_expires) THEN RETURN NULL; END IF;
 seed:=reality_internal.frozen_work_archive_dedicated_key_v1(p_key_id);
 IF seed IS NULL THEN RETURN NULL; END IF;
 request_text:=concat_ws(chr(10),'reality-work-archive-request-v1',p_phase,'hvkfreoagbrphwghjajw','txqgqqievsttobujcsli',
  p_owner::text,p_inventory,p_deployment,p_manifest,p_key_id::text,coalesce(p_approval,'-'),p_nonce::text,p_expires::text);
 IF extensions.hmac(convert_to(request_text,'UTF8'),seed,'sha256')<>decode(p_mac,'hex') THEN RETURN NULL; END IF;
 payload:=jsonb_build_object('status',CASE WHEN p_phase='challenge' THEN 'SIGNED_ARCHIVE_CAPABILITY_CONFIRMED' ELSE 'SIGNED_FROZEN_WORK_ARCHIVE_EXPORTED' END,
  'source_project_ref','hvkfreoagbrphwghjajw','destination_project_ref','txqgqqievsttobujcsli','owner_id',p_owner,'inventory_sha256',p_inventory,
  'deployment_id',p_deployment,'manifest_sha256',p_manifest,'key_id',p_key_id,'approval_receipt_sha256',p_approval,'nonce',p_nonce,
  'expires',p_expires,'source_scope_sha256',k.source_scope_sha256,'archive_data_read',p_phase='export','execution_authorized',false);
 IF p_phase='challenge' THEN
  -- The short request lifetime is for replay protection, not the configured
  -- capability lifetime. Export still rechecks binding/revocation and 45s TTL.
  payload:=payload||jsonb_build_object('capability_valid_until',
   floor(extract(epoch FROM least(k.expires_at,to_timestamp(p_expires)+interval '18 minutes')))::bigint);
 END IF;
 IF p_phase='export' THEN
  PERFORM set_config('reality.frozen_archive_key_id',p_key_id::text,true);
  WITH picked AS (
   SELECT o.source_identity,o.evidence_sha256,o.source_family,o.disposition,
    to_char(o.first_discovered_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') first_discovered_at,
    to_char(o.source_observed_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') source_observed_at,o.source_ref,o.employee,o.title
   FROM reality_internal.employee_discovery_observations_v1 o WHERE o.owner_id=k.source_owner_id LIMIT 129
  ) SELECT jsonb_agg(to_jsonb(picked) ORDER BY source_identity),count(*),count(DISTINCT source_identity),
   count(*) FILTER(WHERE disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')),
   count(*) FILTER(WHERE disposition='SOURCE_NO_LONGER_CURRENT'),count(*) FILTER(WHERE disposition='SETTLED_NO_REPLAY')
  INTO members,n,nd,active_n,stale_n,settled_n FROM picked;
  IF n<>128 OR nd<>128 OR active_n<>65 OR stale_n<>60 OR settled_n<>3 OR octet_length(members::text)>480000 THEN RETURN NULL; END IF;
  payload:=payload||jsonb_build_object('members',members);
 END IF;
 IF extract(epoch FROM clock_timestamp())>=p_expires OR octet_length(payload::text)>480000 THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(payload::text,'UTF8')),'hex');
 RETURN jsonb_build_object('payload',payload,'receipt_sha256',receipt,'mac',
  encode(extensions.hmac(convert_to('reality-work-archive-response-v1'||chr(10)||request_text||chr(10)||receipt,'UTF8'),seed,'sha256'),'hex'));
END $endpoint$;
GRANT CREATE ON SCHEMA public TO reality_frozen_work_archive_v1;
GRANT reality_frozen_work_archive_v1 TO postgres WITH SET TRUE;
ALTER FUNCTION public.reality_work_archive_export_v1(text,uuid,text,text,text,uuid,text,uuid,bigint,text)
 OWNER TO reality_frozen_work_archive_v1;
REVOKE CREATE ON SCHEMA public FROM reality_frozen_work_archive_v1;
REVOKE ALL ON FUNCTION public.reality_work_archive_export_v1(text,uuid,text,text,text,uuid,text,uuid,bigint,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_work_archive_export_v1(text,uuid,text,text,text,uuid,text,uuid,bigint,text) TO anon;
REVOKE SET OPTION FOR reality_frozen_work_archive_v1 FROM postgres;
COMMIT;
