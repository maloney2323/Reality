BEGIN;
DO $guard$ BEGIN IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RAISE EXCEPTION 'ISOLATE_REQUIRED'; END IF; END $guard$;
DO $eligible$
DECLARE c text;
BEGIN
 SELECT conname INTO STRICT c FROM pg_constraint WHERE conrelid='reality_internal.isolate_work_exact_archive_receipt_v1'::regclass
 AND contype='c' AND pg_get_constraintdef(oid)='CHECK ((work_eligible_count = 65))';
 EXECUTE format('ALTER TABLE reality_internal.isolate_work_exact_archive_receipt_v1 DROP CONSTRAINT %I',c);
END $eligible$;
ALTER TABLE reality_internal.isolate_work_exact_archive_receipt_v1 ADD CONSTRAINT work_eligible_count_bounded CHECK(
 work_eligible_count BETWEEN 0 AND jsonb_array_length(archived_members));
CREATE OR REPLACE FUNCTION public.reality_stage_exact_work_archive_response_v1(p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_response jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v jsonb; members jsonb; b reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE;
 saved reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE;
 n int; n_unique int; n_work int; n_stale int; n_settled int; rec text; exp_work int; exp_stale int; exp_settled int;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR jsonb_typeof(p_response) IS DISTINCT FROM 'object' OR octet_length(p_response::text)>524288
 THEN RETURN NULL; END IF;
 -- Verification obtains the same owner/ticket locks used by revocation,
 -- reads current exact readiness, and rechecks the signed donor request.
 v:=reality_internal.verify_exact_work_archive_bridge_response_v1('export',p_owner,p_inventory,p_deployment,p_approval,p_response);
 IF v IS NULL THEN RETURN NULL; END IF;
 IF EXISTS(SELECT FROM reality_internal.isolate_work_exact_archive_holds_v1 h
  WHERE (h.owner_id,h.inventory_sha256,h.deployment_id,h.approval_sha256)=(p_owner,p_inventory,p_deployment,p_approval))
 THEN RETURN jsonb_build_object('status','ARCHIVE_EXACT_SNAPSHOT_HOLD','execution_authorized',false); END IF;
 IF v#>>'{payload,status}'='SIGNED_FROZEN_WORK_ARCHIVE_UNAVAILABLE' THEN
  IF EXISTS(SELECT FROM reality_internal.isolate_work_exact_archive_receipt_v1 a
   WHERE (a.owner_id,a.inventory_sha256,a.deployment_id,a.approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval))
  THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.isolate_work_exact_archive_holds_v1
   (owner_id,inventory_sha256,deployment_id,approval_sha256,manifest_sha256,donor_receipt_sha256,matched_count)
  VALUES(p_owner,p_inventory,p_deployment,p_approval,v#>>'{payload,manifest_sha256}',v->>'receipt_sha256',
   (v#>>'{payload,matched_count}')::integer)
  ON CONFLICT(owner_id,inventory_sha256,deployment_id,approval_sha256) DO NOTHING;
  RETURN jsonb_build_object('status','ARCHIVE_EXACT_SNAPSHOT_HOLD','execution_authorized',false);
 END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_baseline_v1
 WHERE owner_id=p_owner AND source_inventory_sha256=p_inventory
 AND manifest_sha256=v#>>'{payload,manifest_sha256}' AND finding_count=128
 FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 members:=v#>'{payload,members}';
 IF jsonb_typeof(members) IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 IF jsonb_array_length(members)<>128 THEN RETURN NULL; END IF;
 WITH incoming AS (
  SELECT x,'sha256:'||encode(sha256(convert_to(x->>'source_identity','UTF8')),'hex') as member
  FROM jsonb_array_elements(members) q(x)
 ), pins AS (SELECT j FROM jsonb_array_elements(b.opaque_members) q(j))
 SELECT count(*),count(DISTINCT member),
  count(*) FILTER(WHERE x->>'disposition' IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')),
  count(*) FILTER(WHERE x->>'disposition'='SOURCE_NO_LONGER_CURRENT'),
  count(*) FILTER(WHERE x->>'disposition'='SETTLED_NO_REPLAY')
 INTO n,n_unique,n_work,n_stale,n_settled
 FROM incoming i JOIN pins p ON j->>0=i.member AND j->>1=x->>'evidence_sha256'
  AND j->>2=x->>'source_family' AND j->>3=x->>'disposition'
  AND (j->>4)::timestamptz=(x->>'first_discovered_at')::timestamptz
 WHERE jsonb_typeof(x)='object' AND x?&ARRAY['source_identity','evidence_sha256','source_family','disposition',
  'first_discovered_at','source_observed_at','source_ref','employee','title']
 AND x-ARRAY['source_identity','evidence_sha256','source_family','disposition','first_discovered_at','source_observed_at',
  'source_ref','employee','title']='{}'::jsonb
 AND length(x->>'source_identity') BETWEEN 1 AND 512
 AND length(x->>'source_ref') BETWEEN 1 AND 1024
 AND length(x->>'employee') BETWEEN 1 AND 64
 AND length(x->>'title') BETWEEN 1 AND 512
 AND (x->>'first_discovered_at')::timestamptz<=clock_timestamp()
 AND isfinite((x->>'source_observed_at')::timestamptz);
 SELECT count(*) FILTER(WHERE x->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')),
          count(*) FILTER(WHERE x->>3='SOURCE_NO_LONGER_CURRENT'),
          count(*) FILTER(WHERE x->>3='SETTLED_NO_REPLAY')
 INTO exp_work,exp_stale,exp_settled FROM jsonb_array_elements(b.opaque_members) z(x);
 IF exp_work+exp_stale+exp_settled<>b.finding_count
 OR (n,n_unique,n_work,n_stale,n_settled) IS DISTINCT FROM (b.finding_count,b.finding_count,exp_work,exp_stale,exp_settled)
 THEN RETURN NULL; END IF;
 rec:='sha256:'||encode(sha256(convert_to(jsonb_build_array('approved-original-work-archive-v1',
  p_owner,p_inventory,p_deployment,p_approval,b.manifest_sha256,v->>'receipt_sha256')::text,'UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_exact_archive_receipt_v1
 VALUES(p_owner,p_inventory,p_deployment,p_approval,b.manifest_sha256,v->>'receipt_sha256',rec,members,n_work,clock_timestamp())
 ON CONFLICT (owner_id,inventory_sha256,deployment_id) DO NOTHING;
 SELECT * INTO saved FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
 AND approval_receipt_sha256=p_approval AND manifest_sha256=b.manifest_sha256
 AND archive_receipt_sha256=rec AND donor_receipt_sha256=v->>'receipt_sha256' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF reality_internal.seal_exact_work_archive_export_response_v1(p_owner,p_inventory,p_deployment,p_approval,p_response)
  IS DISTINCT FROM true THEN RAISE EXCEPTION 'ARCHIVE_RECEIPT_SEAL_UNCONFIRMED'; END IF;
 RETURN jsonb_build_object('status','ARCHIVE_EXACT_METADATA_STAGED','owner_id',p_owner,'inventory_sha256',p_inventory,
  'deployment_id',p_deployment,'approval_receipt_sha256',p_approval,'manifest_sha256',b.manifest_sha256,
  'donor_receipt_sha256',saved.donor_receipt_sha256,'archive_receipt_sha256',rec,
  'staged_count',b.finding_count,'work_eligible_count',n_work,'execution_authorized',false,'provider_fresh_read_authorized',false,
  'model_spend_authorized',false,'shift_authorized',false);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_prepare_exact_work_archive_dispatch_v1(p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_archive_receipt text, p_manifest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE i jsonb; r jsonb; h text; child uuid; seen uuid[]:='{}'; d text; count_expected int;
BEGIN
 IF p_owner IS NULL OR coalesce(p_archive_receipt,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_manifest,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 i:=public.reality_read_exact_work_archive_dispatch_v1(p_owner,p_inventory,p_deployment,p_approval);
 IF i->>'manifest_sha256' IS DISTINCT FROM p_manifest OR i->>'archive_receipt_sha256' IS DISTINCT FROM p_archive_receipt
 OR coalesce(i->>'status','') NOT IN ('ARCHIVE_METADATA_STAGED','ARCHIVE_DISPATCH_PREPARED') THEN RETURN NULL; END IF;
 IF i->>'status'='ARCHIVE_DISPATCH_PREPARED' THEN RETURN i||jsonb_build_object('status','ARCHIVE_SIGNED_DISPATCH_ALREADY_PREPARED'); END IF;
 SELECT work_eligible_count INTO count_expected FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE archive_receipt_sha256=p_archive_receipt FOR SHARE NOWAIT;
 FOR h IN SELECT 'sha256:'||encode(sha256(convert_to(source_identity,'UTF8')),'hex')
 FROM reality_internal.read_work_archive_observations_v1(p_owner,p_inventory,p_deployment,p_approval)
 WHERE disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED') ORDER BY 1 LOOP
  r:=reality_internal.queue_approved_archived_work_member_v1(p_owner,p_inventory,p_deployment,p_approval,h);
  IF coalesce(r->>'status','') NOT IN ('ARCHIVED_WORK_INGRESS_STAGED','ARCHIVED_WORK_ALREADY_PUBLISHED')
   OR r->'execution_authorized' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'EXACT_ARCHIVE_DISPATCH_STAGE_INCOMPLETE'; END IF;
  child:=(r->>'event_id')::uuid;
  IF child IS NULL OR child=ANY(seen) THEN RAISE EXCEPTION 'EXACT_ARCHIVE_DISPATCH_CHILD_INVALID'; END IF;
  seen:=array_append(seen,child);
 END LOOP;
 IF count_expected IS NULL OR cardinality(seen) IS DISTINCT FROM count_expected
  OR reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval)->>'manifest_sha256' IS DISTINCT FROM p_manifest
 THEN RAISE EXCEPTION 'EXACT_ARCHIVE_DISPATCH_AUTHORITY_OR_COUNT_CHANGED'; END IF;
 d:='sha256:'||encode(sha256(convert_to(jsonb_build_array('exact-work-archive-signed-dispatch-v1',p_approval,p_manifest,p_archive_receipt,seen)::text,'UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_archive_dispatch_receipt_v1 VALUES(p_archive_receipt,d,clock_timestamp());
 RETURN i||jsonb_build_object('status','ARCHIVE_SIGNED_DISPATCH_PREPARED','dispatch_receipt_sha256',d);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_read_exact_work_historical_members_v1(p_owner uuid, p_inventory text, p_deployment text, p_approval text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE a reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE; i jsonb; m jsonb;
BEGIN
 i:=reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval);
 IF i->>'status' IS DISTINCT FROM 'CURRENT_EXACT_WORK_ARCHIVE_INTENT' THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE (owner_id,inventory_sha256,deployment_id,approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
 AND manifest_sha256=i->>'manifest_sha256' FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT jsonb_agg('sha256:'||encode(sha256(convert_to(x->>'source_identity','UTF8')),'hex') ORDER BY x->>'source_identity')
 INTO m FROM jsonb_array_elements(a.archived_members) j(x) WHERE x->>'disposition'='SETTLED_NO_REPLAY';
 m:=coalesce(m,'[]'::jsonb);
 IF jsonb_typeof(m) IS DISTINCT FROM 'array' OR jsonb_array_length(m)>jsonb_array_length(a.archived_members) THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','HISTORICAL_MEMBER_SCOPES_CURRENT','owner_id',p_owner,'inventory_sha256',p_inventory,
  'deployment_id',p_deployment,'approval_receipt_sha256',p_approval,'archive_receipt_sha256',a.archive_receipt_sha256,
  'members',m,'execution_authorized',false,'replay_authorized',false);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_read_funded_work_collective_snapshot_v1(p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_capability_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
   AND z.result->'job_readiness_verified'='false'::jsonb AND z.result->'execution_authorized'='false'::jsonb
   AND EXISTS(SELECT FROM jsonb_array_elements(a.archived_members) m(x)
    WHERE m.x->>'disposition'='SETTLED_NO_REPLAY'
    AND z.member_sha256='sha256:'||encode(sha256(convert_to(m.x->>'source_identity','UTF8')),'hex')))
  <>(SELECT count(*) FROM jsonb_array_elements(a.archived_members) h(x) WHERE h.x->>'disposition'='SETTLED_NO_REPLAY')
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
END $function$
;
COMMIT;
