-- A collective, immutable, minimally disclosed archive index for the existing
-- PPF worker. This is not a verification, verdict, or right to call OpenAI.
BEGIN;
DO $g$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regclass('reality_internal.isolate_work_batch_funded_v1') IS NULL
 OR to_regclass('reality_internal.isolate_work_historical_exact_exchange_v1') IS NULL
 THEN RAISE EXCEPTION 'EXACT_FUNDED_WORK_COLLECTIVE_SNAPSHOT_PREREQUISITES_REQUIRED'; END IF;
END $g$;
CREATE FUNCTION public.reality_read_funded_work_collective_snapshot_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $snap$
DECLARE a reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE;
 f reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 i jsonb; b jsonb; digest text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR coalesce(p_capability_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 i:=reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval);
 IF i->>'status' IS DISTINCT FROM 'CURRENT_EXACT_WORK_ARCHIVE_INTENT' THEN RETURN NULL; END IF;
 SELECT fnd.* INTO f FROM reality_internal.isolate_work_batch_funded_v1 fnd
 JOIN reality_internal.isolate_ppf_openai_trial_v1 trial USING(trial_id)
 WHERE fnd.owner_id=p_owner AND fnd.inventory_sha256=p_inventory AND fnd.deployment_id=p_deployment AND fnd.approval_sha256=p_approval
 AND fnd.capability_sha256=p_capability_sha256 AND trial.capability_sha256=p_capability_sha256
 AND trial.owner_id=p_owner AND trial.deployment_id=p_deployment AND trial.revoked_at IS NULL
 AND trial.approved_at<=clock_timestamp() AND trial.expires_at>clock_timestamp() FOR SHARE OF fnd,trial NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE (owner_id,inventory_sha256,deployment_id,approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
 AND manifest_sha256=i->>'manifest_sha256' FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT EXISTS(SELECT FROM reality_internal.isolate_work_archive_dispatch_receipt_v1 d
  WHERE d.archive_receipt_sha256=a.archive_receipt_sha256 FOR SHARE NOWAIT)
 OR (SELECT count(*) FROM reality_internal.isolate_work_historical_exact_exchange_v1 z
  WHERE z.owner_id=p_owner AND z.inventory_sha256=p_inventory AND z.deployment_id=p_deployment
   AND z.archive_sha256=a.archive_receipt_sha256 AND z.approval_sha256=p_approval
   AND z.signed_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND z.result->>'status' IN ('EXACT_HISTORICAL_RECEIPT_RECORDED','HISTORICAL_RECEIPT_HOLD')
   AND z.result->'job_readiness_verified'='false'::jsonb AND z.result->'execution_authorized'='false'::jsonb)<>3
 THEN RETURN NULL; END IF;
 -- Exact closed historical outcomes are cited only against their own
 -- original, never transplanted into another item's verification.
 WITH members AS MATERIALIZED (
  SELECT x,ord,'sha256:'||encode(sha256(convert_to(x->>'source_identity','UTF8')),'hex') member
  FROM jsonb_array_elements(a.archived_members) WITH ORDINALITY u(x,ord)
 )
 SELECT jsonb_agg(jsonb_build_object('member_sha256',m.member,'evidence_sha256',m.x->>'evidence_sha256',
  'title',m.x->>'title','disposition',m.x->>'disposition','source_family',m.x->>'source_family','first_discovered_at',m.x->>'first_discovered_at',
  'historical_receipt_sha256',e.signed_receipt_sha256) ORDER BY m.ord) INTO b
 FROM members m
 LEFT JOIN reality_internal.isolate_work_historical_exact_exchange_v1 e
 ON m.x->>'disposition'='SETTLED_NO_REPLAY' AND e.owner_id=p_owner AND e.inventory_sha256=p_inventory
  AND e.deployment_id=p_deployment AND e.approval_sha256=p_approval AND e.archive_sha256=a.archive_receipt_sha256
  AND e.member_sha256=m.member AND e.result->>'status'='EXACT_HISTORICAL_RECEIPT_RECORDED'
  AND e.result->'execution_authorized'='false'::jsonb AND e.result->'job_readiness_verified'='false'::jsonb
  AND e.signed_receipt_sha256~'^sha256:[a-f0-9]{64}$';
 IF jsonb_typeof(b) IS DISTINCT FROM 'array' OR jsonb_array_length(b)<>128 OR octet_length(b::text)>524288 THEN RETURN NULL; END IF;
 digest:='sha256:'||encode(sha256(convert_to(jsonb_build_array('exact-work-collective-snapshot-v1',p_owner,p_inventory,p_deployment,
  p_approval,a.manifest_sha256,a.archive_receipt_sha256,b)::text,'UTF8')),'hex');
 RETURN jsonb_build_object('status','EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT','manifest_sha256',a.manifest_sha256,
  'archive_receipt_sha256',a.archive_receipt_sha256,'approval_receipt_sha256',p_approval,'snapshot_sha256',digest,
  'observed_at',a.staged_at,'members',b,'execution_authorized',false,'job_readiness_verified',false);
END $snap$;
REVOKE ALL ON FUNCTION public.reality_read_funded_work_collective_snapshot_v1(uuid,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_funded_work_collective_snapshot_v1(uuid,text,text,text,text)
 TO service_role;
COMMIT;
