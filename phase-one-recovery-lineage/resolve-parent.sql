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
