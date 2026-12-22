-- Digest-only operational readback. No provider call, wake, job or approval.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_WORK_STATUS_REQUIRED'; END IF;
END $guard$;
-- Private helper can read the existing protected outbox without widening
-- table privileges or exposing evidence. The public RPC checks service role.
CREATE FUNCTION reality_internal.read_owner_work_qualification_counts_v1(p_owner uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $work$
DECLARE result jsonb;
BEGIN
 IF p_owner IS NULL THEN RETURN NULL; END IF;
 WITH pending AS MATERIALIZED(
  SELECT d.owner_id,d.source_identity,d.source_ref,d.evidence_sha256,
   reality_internal.ppf_employee_material_revision_v1(d) AS revision
  FROM reality_internal.employee_discovery_observations_v1 d
  WHERE d.owner_id=p_owner
   AND d.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
   AND NOT(d.qualified_job_created OR d.shift_authorized OR d.installation_authorized OR d.production_changed)
   AND NOT EXISTS(SELECT FROM reality_internal.governed_original_independent_final_receipts_v1 f
    WHERE f.owner_id=d.owner_id AND f.source_ref=d.source_ref AND f.outcome='SUCCEEDED'
      AND f.final_evidence_sha256 ~ '^sha256:[a-f0-9]{64}$' AND f.production_changed=false)
 ), admitted AS(
  SELECT d.source_identity FROM pending d
  WHERE EXISTS(
   SELECT FROM reality_internal.external_business_observation_outbox_v1 e
   JOIN reality_internal.external_observation_source_scope_v1 b ON b.event_id=e.event_id
    AND b.owner_id=e.owner_id AND b.source_system=e.source_provider AND b.source_ref=e.source_ref
    AND b.evidence_receipt_sha256=e.evidence_receipt_sha256
   WHERE e.owner_id=d.owner_id AND e.source_provider='reality-employee-work'
    AND e.source_ref='provider:reality-employee-work:'||encode(sha256(convert_to(d.source_identity,'UTF8')),'hex')
    AND e.provider_revision_sha256=d.revision AND b.revoked_at IS NULL AND b.expires_at>statement_timestamp())
 ), active AS(
  SELECT s.shift_id FROM reality_internal.governed_employee_shifts_v1 s WHERE s.owner_id=p_owner
   AND s.authorized_at<=statement_timestamp() AND s.closed_at IS NULL AND s.planned_start_at<=statement_timestamp()
   AND s.planned_end_at>statement_timestamp() AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
 )
 SELECT jsonb_build_object(
  'status','OWNER_WORK_QUALIFICATION_STATUS_READ_ONLY','owner_id',p_owner,'read_only',true,
  'job_started',false,'installation_authorized',false,'execution_authorized',false,'production_changed',false,
  'pending_discoveries',(SELECT count(*) FROM pending),
  'discoveries_with_current_evidence_binding',(SELECT count(*) FROM admitted),
  'qualified_evidence_jobs',(SELECT count(*) FROM reality_internal.owner_qualified_employee_evidence_jobs_v1 j
   JOIN active s ON s.shift_id=j.shift_id
   WHERE j.owner_id=p_owner AND j.phase='QUALIFIED_EXECUTABLE' AND j.installation_authorized=false
    AND j.production_changed=false AND j.qualification_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
  'active_shifts',(SELECT count(*) FROM active),
  'saved_chat_review_packets',(SELECT count(*) FROM reality_internal.owner_qualified_chat_original_review_packets_v1 r
   WHERE r.owner_id=p_owner AND r.review_state='AWAITING_OWNER_EXACT_APPROVAL'
     AND r.approved_at IS NULL AND r.approval_receipt_sha256 IS NULL AND r.original_work_id IS NULL),
  'verified_original_completions',(SELECT count(DISTINCT f.original_work_id)
   FROM reality_internal.governed_original_independent_final_receipts_v1 f WHERE f.owner_id=p_owner
   AND f.outcome='SUCCEEDED' AND f.production_changed=false
   AND f.final_evidence_sha256 ~ '^sha256:[a-f0-9]{64}$'),
  'qualified_shift_proposals',NULL
 ) INTO result;
 RETURN result;
END $work$;
REVOKE ALL ON FUNCTION reality_internal.read_owner_work_qualification_counts_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION reality_internal.read_owner_work_qualification_counts_v1(uuid) TO service_role;
CREATE FUNCTION public.reality_read_owner_work_qualification_status_v1(p_owner uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $rpc$
BEGIN
 IF current_user<>'service_role' OR p_owner IS NULL THEN RAISE EXCEPTION 'WORK_STATUS_SIGNED_OWNER_SERVICE_REQUIRED'; END IF;
 RETURN reality_internal.read_owner_work_qualification_counts_v1(p_owner);
END $rpc$;
REVOKE ALL ON FUNCTION public.reality_read_owner_work_qualification_status_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_work_qualification_status_v1(uuid) TO service_role;
COMMIT;
