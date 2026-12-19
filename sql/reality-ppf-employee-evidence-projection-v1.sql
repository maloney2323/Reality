-- A version for the exact material present in this inventory projection,
-- rather than the digest of an entire upstream scan. Admission still checks
-- the persisted event and live grant separately.
CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_material_revision_v1(
 p_row reality_internal.employee_discovery_observations_v1)
RETURNS text LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $revision$
 SELECT CASE WHEN (p_row).owner_id IS NULL THEN NULL ELSE
 'sha256:'||encode(sha256(convert_to(jsonb_build_array(
  'ppf-employee-material-v1',(p_row).owner_id,(p_row).source_identity,
  (p_row).source_family,(p_row).employee,(p_row).source_ref,btrim((p_row).title),
  (p_row).disposition,(p_row).first_discovered_at AT TIME ZONE 'UTC',
  CASE WHEN (p_row).source_family <> 'GITHUB_ISSUE'
    THEN (p_row).source_observed_at AT TIME ZONE 'UTC' END,
  CASE WHEN (p_row).source_family NOT IN ('GITHUB_ISSUE','GITHUB_PULL_REQUEST')
    THEN (p_row).evidence_sha256 END
 )::text,'UTF8')),'hex') END;
$revision$;
REVOKE ALL ON FUNCTION reality_internal.ppf_employee_material_revision_v1(
 reality_internal.employee_discovery_observations_v1) FROM PUBLIC,anon,authenticated,service_role;

-- Draft: make an exactly admitted local employee observation usable in
-- unattended cross-source inquiry without reading a different environment,
-- widening an existing scope, or treating a lead as a verified outcome.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(
 p_event uuid,p_owner uuid,p_ref text,p_revision text,p_known timestamptz)
RETURNS text LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path='' AS $employee$
DECLARE input_receipt text; result text;
BEGIN
 SELECT a.evidence_receipt_sha256 INTO input_receipt
 FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE a.event_id=p_event AND a.owner_id=p_owner AND a.source_provider='reality-employee-work'
   AND a.source_ref=p_ref AND a.provider_revision_sha256=p_revision AND a.known_at=p_known;
 IF input_receipt IS NULL OR NOT EXISTS(
  SELECT 1 FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,input_receipt))
 THEN RETURN NULL; END IF;
 SELECT jsonb_build_object(
  'classification','EMPLOYEE_EVIDENCE_LEAD_NOT_INDEPENDENTLY_VERIFIED',
  'existing_source_ref',o.source_ref,
  'source_family',o.source_family,'employee',o.employee,'title',o.title,
  'source_observed_at',CASE WHEN o.source_family='GITHUB_ISSUE'
    AND p_revision=reality_internal.ppf_employee_material_revision_v1(o)
    THEN NULL ELSE o.source_observed_at END,'first_discovered_at',o.first_discovered_at,
  'disposition',o.disposition,'requires_current_validation',true,
  'execution_authorized',false)::text INTO result
 FROM reality_internal.employee_discovery_observations_v1 o
 WHERE o.owner_id=p_owner
  AND p_ref='provider:reality-employee-work:'||encode(sha256(convert_to(o.source_identity,'UTF8')),'hex')
  AND o.first_discovered_at<=p_known
  AND ((o.source_family NOT IN ('GITHUB_ISSUE','GITHUB_PULL_REQUEST')
      AND p_revision=o.evidence_sha256 AND o.source_observed_at<=p_known)
    OR (p_revision=reality_internal.ppf_employee_material_revision_v1(o)
      AND (o.source_family='GITHUB_ISSUE' OR o.source_observed_at<=p_known)))
  AND o.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
  AND NOT(o.qualified_job_created OR o.shift_authorized OR o.installation_authorized OR o.production_changed)
 FOR SHARE OF o NOWAIT;
 RETURN result;
END $employee$;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;
