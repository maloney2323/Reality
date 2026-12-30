BEGIN;
DO $guard$ BEGIN IF reality_internal.frozen_work_archive_exact_source_v1() IS DISTINCT FROM true THEN RAISE EXCEPTION 'EXACT_SOURCE_REQUIRED'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.reality_work_archive_export_v1(p_phase text, p_owner uuid, p_inventory text, p_deployment text, p_manifest text, p_key_id uuid, p_approval text, p_nonce uuid, p_expires bigint, p_mac text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE k reality_internal.frozen_work_archive_source_binding_v1%ROWTYPE; seed bytea; request_text text;
 payload jsonb; receipt text; members jsonb; delta jsonb; n int; nd int; active_n int; stale_n int; settled_n int; exp_work int; exp_stale int; exp_settled int;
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
  SELECT count(*) FILTER(WHERE x->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')),
          count(*) FILTER(WHERE x->>3='SOURCE_NO_LONGER_CURRENT'),
          count(*) FILTER(WHERE x->>3='SETTLED_NO_REPLAY')
 INTO exp_work,exp_stale,exp_settled FROM jsonb_array_elements(k.opaque_members) z(x);
  IF exp_work+exp_stale+exp_settled<>jsonb_array_length(k.opaque_members) THEN RETURN NULL; END IF;
  IF n<jsonb_array_length(k.opaque_members) AND n=nd THEN
   -- This is a receipt for an unavailable exact snapshot, not a new source grant.
   -- Use only membership of the original authorized pins; no current versions
   -- of unmatched records, title, excerpt or fresh identifier is exported.
   SELECT coalesce(jsonb_agg(x.m->>0 ORDER BY x.m->>0),'[]'::jsonb) INTO delta
   FROM jsonb_array_elements(k.opaque_members) x(m)
   WHERE NOT EXISTS(SELECT FROM jsonb_array_elements(coalesce(members,'[]'::jsonb)) o(v)
     WHERE x.m->>0='sha256:'||encode(sha256(convert_to(o.v->>'source_identity','UTF8')),'hex'));
   IF jsonb_array_length(delta)<>jsonb_array_length(k.opaque_members)-n THEN RETURN NULL; END IF;
   payload:=payload||jsonb_build_object('status','SIGNED_FROZEN_WORK_ARCHIVE_UNAVAILABLE',
     'archive_data_read',false,'matched_count',n,'missing_original_member_hashes',delta);
  ELSIF n=jsonb_array_length(k.opaque_members) AND nd=n AND active_n=exp_work AND stale_n=exp_stale AND settled_n=exp_settled
     AND octet_length(members::text)<=480000 THEN
   payload:=payload||jsonb_build_object('members',members);
  ELSE RETURN NULL;
  END IF;
 END IF;
 IF extract(epoch FROM clock_timestamp())>=p_expires OR octet_length(payload::text)>480000 THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(payload::text,'UTF8')),'hex');
 RETURN jsonb_build_object('payload',payload,'receipt_sha256',receipt,'mac',
  encode(extensions.hmac(convert_to('reality-work-archive-response-v1'||chr(10)||request_text||chr(10)||receipt,'UTF8'),seed,'sha256'),'hex'));
END $function$
;
COMMIT;
