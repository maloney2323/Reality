-- Isolate private durable store. Extant live observations (including a
-- refreshed same-source record) never change. Install with signed bridge.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regprocedure('reality_internal.verify_exact_work_archive_bridge_response_v1(text,uuid,text,text,text,jsonb)') IS NULL
 OR to_regprocedure('reality_internal.seal_exact_work_archive_export_response_v1(uuid,text,text,text,jsonb)') IS NULL
 THEN RAISE EXCEPTION 'EXACT_WORK_ARCHIVE_STAGE_PREREQUISITES_REQUIRED'; END IF;
END $guard$;

CREATE TABLE reality_internal.isolate_work_exact_archive_receipt_v1(
 owner_id uuid NOT NULL,inventory_sha256 text NOT NULL,deployment_id text NOT NULL,
 approval_receipt_sha256 text NOT NULL,manifest_sha256 text NOT NULL,
 donor_receipt_sha256 text NOT NULL,archive_receipt_sha256 text NOT NULL UNIQUE,
 archived_members jsonb NOT NULL,work_eligible_count integer NOT NULL,
 staged_at timestamptz NOT NULL,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id),
 FOREIGN KEY(owner_id,inventory_sha256,deployment_id)
 REFERENCES reality_internal.isolate_work_archive_donor_binding_v1(owner_id,inventory_sha256,deployment_id),
 CHECK(jsonb_typeof(archived_members)='array' AND jsonb_array_length(archived_members)=128),
 CHECK(work_eligible_count=65)
);
ALTER TABLE reality_internal.isolate_work_exact_archive_receipt_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_exact_archive_receipt_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_stage_exact_work_archive_response_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_response jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $stage$
DECLARE v jsonb; members jsonb; b reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE;
 saved reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE;
 n int; n_unique int; n_work int; n_stale int; n_settled int; rec text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR jsonb_typeof(p_response) IS DISTINCT FROM 'object' OR octet_length(p_response::text)>524288
 THEN RETURN NULL; END IF;
 -- Verification obtains the same owner/ticket locks used by revocation,
 -- reads current exact readiness, and rechecks the signed donor request.
 v:=reality_internal.verify_exact_work_archive_bridge_response_v1('export',p_owner,p_inventory,p_deployment,p_approval,p_response);
 IF v IS NULL THEN RETURN NULL; END IF;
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
 IF (n,n_unique,n_work,n_stale,n_settled) IS DISTINCT FROM (128,128,65,60,3) THEN RETURN NULL; END IF;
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
  'staged_count',128,'work_eligible_count',n_work,'execution_authorized',false,'provider_fresh_read_authorized',false,
  'model_spend_authorized',false,'shift_authorized',false);
END $stage$;
REVOKE ALL ON FUNCTION public.reality_stage_exact_work_archive_response_v1(uuid,text,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_stage_exact_work_archive_response_v1(uuid,text,text,text,jsonb) TO service_role;
COMMIT;
