-- Private, pure validator candidate. Not yet called by reservation/record.
-- Caller must obtain p_archived_members from the exact approved archive, and
-- meter identifiers from the native trial/current request (never a queue body).
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'ISOLATE_SIDE_CAR_PASSIVE_INSTALL_REQUIRED'; END IF;
END $guard$;
CREATE FUNCTION reality_internal.validate_funded_collective_route_sidecar_v1(
 p_sidecar jsonb,p_owner uuid,p_trial uuid,p_deployment text,p_approval text,p_snapshot text,
 p_archive text,p_manifest text,p_packet text,p_request text,p_archived_members jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SET search_path='' AS $body$
DECLARE wanted jsonb; count_rows int; count_ids int; eligible jsonb; wanted_hash text;
 domain constant text:='COLLECTIVE_ARCHIVE_ROUTE_SIDECAR_V1';
BEGIN
 IF p_owner IS NULL OR p_trial IS NULL OR coalesce(p_deployment,'')!~'^dpl_[a-zA-Z0-9]{8,96}$'
 OR EXISTS(SELECT FROM unnest(ARRAY[p_approval,p_snapshot,p_archive,p_manifest,p_packet,p_request]) x(v)
   WHERE coalesce(x.v,'')!~'^sha256:[a-f0-9]{64}$')
 OR jsonb_typeof(p_sidecar) IS DISTINCT FROM 'object' OR octet_length(p_sidecar::text)>30000
 OR jsonb_typeof(p_archived_members) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
 IF jsonb_array_length(p_archived_members)<>128 THEN RETURN false; END IF;
 WITH native_members AS (
  SELECT q.ord,q.row_value->>'source_identity' src,q.row_value->>'evidence_sha256' evidence,q.row_value->>'disposition' state
  FROM jsonb_array_elements(p_archived_members) WITH ORDINALITY q(row_value,ord)
 ), valid_rows AS (
  SELECT n.ord,'sha256:'||encode(sha256(convert_to(n.src,'UTF8')),'hex') member_key,n.evidence,n.state
  FROM native_members n
  WHERE coalesce(length(n.src),0) BETWEEN 1 AND 1024
   AND coalesce(n.evidence,'')~'^sha256:[a-f0-9]{64}$'
   AND n.state IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED','SETTLED_NO_REPLAY','SOURCE_NO_LONGER_CURRENT')
 ), ready AS (
  SELECT v.*,row_number() OVER (ORDER BY v.ord) member_rank,count(*) OVER () total_open
  FROM valid_rows v WHERE v.state IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
 )
 SELECT (SELECT count(*) FROM valid_rows),(SELECT count(DISTINCT member_key) FROM valid_rows),
  jsonb_agg(jsonb_build_array('evidence_'||((8*member_rank+total_open-1)/total_open)::text,member_key,evidence)
            ORDER BY ord)
 INTO count_rows,count_ids,eligible FROM ready;
 IF count_rows<>128 OR count_ids<>128 OR eligible IS NULL THEN RETURN false; END IF;
 -- Canonical array is equivalent to JSON.stringify on the transport because
 -- each input here is constrained to ASCII SHA, UUID, deployment ID, or a
 -- document-defined page label; only JSON separator spaces are stripped.
 wanted_hash:='sha256:'||encode(sha256(convert_to(replace(jsonb_build_array(domain,p_owner,p_trial,p_deployment,
  p_approval,p_snapshot,p_archive,p_manifest,p_packet,p_request,eligible)::text,' ',''),'UTF8')),'hex');
 wanted:=jsonb_build_object('kind',domain,'owner_id',p_owner,'trial_id',p_trial,'deployment_id',p_deployment,
  'approval_receipt_sha256',p_approval,'snapshot_sha256',p_snapshot,'archive_receipt_sha256',p_archive,'manifest_sha256',p_manifest,
  'packet_sha256',p_packet,'request_sha256',p_request,'routes',eligible,'route_sha256',wanted_hash,
  'execution_authorized',false,'job_readiness_verified',false);
 RETURN p_sidecar=wanted;
END $body$;
REVOKE ALL ON FUNCTION reality_internal.validate_funded_collective_route_sidecar_v1(
 jsonb,uuid,uuid,text,text,text,text,text,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
