BEGIN;
DO $guard$ BEGIN IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RAISE EXCEPTION 'EXACT_ISOLATE_REQUIRED'; END IF; END $guard$;
-- This joins two exact frozen views. A changed hash carries no claim of
-- materiality, work eligibility, or permission to import the revised evidence.
CREATE FUNCTION reality_internal.resolve_work_recovery_parent_v1(
 p_owner uuid,p_inventory text,p_manifest text,p_cutoff timestamptz
) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=''
AS $recovery$
DECLARE child reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE; siblings integer; parent jsonb;
BEGIN
 IF p_owner IS NULL OR p_cutoff IS NULL OR NOT isfinite(p_cutoff)
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL; END IF;
 SELECT * INTO child FROM reality_internal.isolate_work_backlog_baseline_v1
 WHERE owner_id=p_owner AND source_inventory_sha256=p_inventory AND manifest_sha256=p_manifest
 AND captured_at<=p_cutoff;
 IF NOT FOUND OR child.finding_count NOT BETWEEN 1 AND 128 THEN RETURN NULL; END IF;
 WITH matches AS (
 SELECT h.approval_sha256,h.manifest_sha256,h.recorded_at,b.opaque_members,
        (SELECT count(*) FROM jsonb_array_elements(b.opaque_members) x(m)
          JOIN jsonb_array_elements(child.opaque_members) y(v) ON x.m->>0=y.v->>0
          WHERE x.m->>1 IS DISTINCT FROM y.v->>1) changed,
        EXISTS(SELECT FROM jsonb_array_elements(b.opaque_members) x(m)
          JOIN jsonb_array_elements(child.opaque_members) y(v) ON x.m->>0=y.v->>0
          WHERE x.m->>3 IN ('SETTLED_NO_REPLAY','SOURCE_NO_LONGER_CURRENT')
          AND x.m->>3 IS DISTINCT FROM y.v->>3) reopens_excluded
 FROM reality_internal.isolate_work_exact_archive_holds_v1 h
 JOIN reality_internal.isolate_work_backlog_baseline_v1 b
 ON (b.owner_id,b.source_inventory_sha256,b.manifest_sha256)=(h.owner_id,h.inventory_sha256,h.manifest_sha256)
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 consent
 ON (consent.owner_id,consent.inventory_sha256,consent.deployment_id,consent.approval_receipt_sha256,consent.manifest_sha256)=
    (h.owner_id,h.inventory_sha256,h.deployment_id,h.approval_sha256,h.manifest_sha256)
 WHERE h.owner_id=p_owner AND h.manifest_sha256<>child.manifest_sha256
 AND b.captured_at<child.captured_at AND h.recorded_at<child.captured_at AND b.finding_count=child.finding_count
 AND b.finding_count=(SELECT count(DISTINCT x.m->>0) FROM jsonb_array_elements(b.opaque_members) x(m))
 AND child.finding_count=(SELECT count(DISTINCT y.v->>0) FROM jsonb_array_elements(child.opaque_members) y(v))
 AND b.finding_count=(SELECT count(*) FROM jsonb_array_elements(b.opaque_members) x(m)
   JOIN jsonb_array_elements(child.opaque_members) y(v)
   ON x.m->>0=y.v->>0 AND x.m->>2=y.v->>2 AND (x.m->>4)::timestamptz=(y.v->>4)::timestamptz
   WHERE x.m->>1 ~ '^sha256:[0-9a-f]{64}$' AND y.v->>1 ~ '^sha256:[0-9a-f]{64}$'
)
 )
 SELECT count(*)::int, (jsonb_agg(jsonb_build_object('status',CASE WHEN reopens_excluded THEN 'RECOVERY_PARENT_SCOPE_CONFLICT' ELSE 'EXACT_RECOVERY_PARENT' END,
  'parent_manifest_sha256',manifest_sha256,'parent_approval_sha256',approval_sha256,'prior_member_pins',opaque_members,
  'changed_revision_count',changed,'materiality_assessed',false,'execution_authorized',false))->0)
 INTO siblings,parent FROM matches WHERE changed>0 OR reopens_excluded;
 -- Ambiguous history is not evidence. A future explicit predecessor binding
 -- can disambiguate multiple held investigations without guessing.
 RETURN CASE WHEN siblings=1 THEN parent WHEN siblings>1 THEN jsonb_build_object('status','RECOVERY_PARENT_AMBIGUOUS','execution_authorized',false) END;
END $recovery$;
REVOKE ALL ON FUNCTION reality_internal.resolve_work_recovery_parent_v1(uuid,text,text,timestamptz)
FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_read_funded_work_collective_snapshot_v1(p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_capability_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE a reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE;
 f reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 i jsonb; b jsonb; parent jsonb; digest text;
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
 parent:=reality_internal.resolve_work_recovery_parent_v1(p_owner,p_inventory,a.manifest_sha256,a.staged_at);
 IF parent IS NOT NULL AND parent->>'status' IS DISTINCT FROM 'EXACT_RECOVERY_PARENT' THEN RETURN NULL; END IF;
 -- Exact closed historical outcomes are cited only against their own
 -- original, never transplanted into another item's verification.
 WITH members AS MATERIALIZED (
  SELECT x,ord,'sha256:'||encode(sha256(convert_to(x->>'source_identity','UTF8')),'hex') member
  FROM jsonb_array_elements(a.archived_members) WITH ORDINALITY u(x,ord)
 )
 SELECT jsonb_agg(jsonb_build_object('member_sha256',m.member,'evidence_sha256',m.x->>'evidence_sha256',
  'title',m.x->>'title','disposition',m.x->>'disposition','source_family',m.x->>'source_family','first_discovered_at',m.x->>'first_discovered_at',
  'historical_receipt_sha256',e.signed_receipt_sha256,
  'revision_relation',CASE WHEN parent IS NULL THEN NULL
   WHEN prior.x->>1=m.x->>'evidence_sha256' THEN 'SAME_PINNED_REVISION'
   WHEN prior.x IS NOT NULL THEN 'DIFFERENT_REVISION_MATERIALITY_UNKNOWN' END) ORDER BY m.ord) INTO b
 FROM members m
 LEFT JOIN LATERAL jsonb_array_elements(parent->'prior_member_pins') prior(x) ON prior.x->>0=m.member
 LEFT JOIN reality_internal.isolate_work_historical_exact_exchange_v1 e
 ON m.x->>'disposition'='SETTLED_NO_REPLAY' AND e.owner_id=p_owner AND e.inventory_sha256=p_inventory
  AND e.deployment_id=p_deployment AND e.approval_sha256=p_approval AND e.archive_sha256=a.archive_receipt_sha256
  AND e.member_sha256=m.member AND e.result->>'status'='EXACT_HISTORICAL_RECEIPT_RECORDED'
  AND e.result->'execution_authorized'='false'::jsonb AND e.result->'job_readiness_verified'='false'::jsonb
  AND e.signed_receipt_sha256~'^sha256:[a-f0-9]{64}$';
 IF jsonb_typeof(b) IS DISTINCT FROM 'array' OR jsonb_array_length(b)<>128 OR octet_length(b::text)>524288 THEN RETURN NULL; END IF;
 digest:='sha256:'||encode(sha256(convert_to(jsonb_build_array('exact-work-collective-snapshot-v1',p_owner,p_inventory,p_deployment,
  p_approval,a.manifest_sha256,a.archive_receipt_sha256,b,coalesce(parent->>'parent_approval_sha256','-'))::text,'UTF8')),'hex');
 RETURN jsonb_build_object('status','EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT','manifest_sha256',a.manifest_sha256,
  'archive_receipt_sha256',a.archive_receipt_sha256,'approval_receipt_sha256',p_approval,'snapshot_sha256',digest,
  'observed_at',a.staged_at,'members',b,'recovery',CASE WHEN parent IS NULL THEN NULL ELSE parent-'prior_member_pins' END,
  'execution_authorized',false,'job_readiness_verified',false);
END $function$
;
COMMIT;
