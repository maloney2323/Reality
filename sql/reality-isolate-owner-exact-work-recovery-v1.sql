BEGIN;
DO $guard$
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regclass('reality_internal.isolate_work_exact_archive_holds_v1') IS NULL
 THEN RAISE EXCEPTION 'EXACT_DISCOVERY_ISOLATE_REQUIRED'; END IF;
END $guard$;

-- A projection of the existing signed hold, not a new grant, model request,
-- attempt, review card with action, or change to the original consent.
CREATE FUNCTION public.reality_read_owner_exact_work_recovery_v1(p_owner uuid)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $reader$
DECLARE h record;
BEGIN
 IF p_owner IS NULL OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL; END IF;
 SELECT a.matched_count,b.finding_count,a.recorded_at,c.revoked_at,c.expires_at,
  EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1 k WHERE k.trial_id=f.trial_id) reserved
 INTO h
 FROM reality_internal.isolate_work_exact_archive_holds_v1 a
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
 ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256,c.manifest_sha256)=
    (a.owner_id,a.inventory_sha256,a.deployment_id,a.approval_sha256,a.manifest_sha256)
 JOIN reality_internal.isolate_work_backlog_baseline_v1 b
 ON (b.owner_id,b.source_inventory_sha256,b.manifest_sha256)=(a.owner_id,a.inventory_sha256,a.manifest_sha256)
 JOIN reality_internal.isolate_work_batch_funded_v1 f
 ON (f.owner_id,f.inventory_sha256,f.deployment_id,f.approval_sha256)=
    (a.owner_id,a.inventory_sha256,a.deployment_id,a.approval_sha256)
 WHERE a.owner_id=p_owner AND b.finding_count=128 AND a.recorded_at<=clock_timestamp()
 AND NOT EXISTS(SELECT FROM reality_internal.isolate_work_exact_archive_receipt_v1 ar
  WHERE (ar.owner_id,ar.inventory_sha256,ar.deployment_id,ar.approval_receipt_sha256)=
   (a.owner_id,a.inventory_sha256,a.deployment_id,a.approval_sha256))
 ORDER BY a.recorded_at DESC,a.approval_sha256
 LIMIT 1;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','NO_EXACT_WORK_RECOVERY_HOLD','execution_authorized',false); END IF;
 RETURN jsonb_build_object('status','EXACT_WORK_RECOVERY_NEEDS_RECONCILIATION',
  'matched_count',h.matched_count,'unmatched_count',h.finding_count-h.matched_count,'finding_count',h.finding_count,
  'original_approval_recorded',true,'original_approval_current',h.revoked_at IS NULL AND h.expires_at>clock_timestamp(),
  'can_continue_with_updated_evidence',false,'can_split_batch',false,'updated_scope_review_ready',false,
  'next_action','RECONCILE_EXACT_CHANGED_MEMBERS_AND_PREPARE_REVIEW',
  'model_reservation_recorded',h.reserved,'execution_authorized',false);
END $reader$;
REVOKE ALL ON FUNCTION public.reality_read_owner_exact_work_recovery_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_exact_work_recovery_v1(uuid) TO service_role;
DO $check$ BEGIN
 IF has_function_privilege('anon','public.reality_read_owner_exact_work_recovery_v1(uuid)','execute')
 OR has_function_privilege('authenticated','public.reality_read_owner_exact_work_recovery_v1(uuid)','execute')
 OR (public.reality_read_owner_exact_work_recovery_v1(gen_random_uuid())->>'status') IS DISTINCT FROM 'NO_EXACT_WORK_RECOVERY_HOLD'
 THEN RAISE EXCEPTION 'OWNER_RECOVERY_PROJECTION_BOUNDARY_FAILED'; END IF;
END $check$;
COMMIT;
