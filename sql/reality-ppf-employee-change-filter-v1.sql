-- Draft producer predicate only: it neither creates authority nor publishes.
-- The caller must use OLD/NEW from the trusted same-isolate employee writer.
CREATE OR REPLACE FUNCTION reality_internal.classify_ppf_employee_change_v1(
 p_before reality_internal.employee_discovery_observations_v1,
 p_after reality_internal.employee_discovery_observations_v1)
RETURNS text LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path='' AS $change$
DECLARE
 old_current boolean:=coalesce((p_before).disposition IN
   ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED'),false);
 new_current boolean:=coalesce((p_after).disposition IN
   ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED'),false);
BEGIN
 IF (p_before).owner_id IS NOT NULL AND (p_after).owner_id IS NOT NULL
  AND ((p_before).owner_id,(p_before).source_identity,(p_before).source_family)
   IS DISTINCT FROM ((p_after).owner_id,(p_after).source_identity,(p_after).source_family)
 THEN RETURN 'HOLD_IDENTITY_CHANGED'; END IF;
 IF coalesce((p_after).qualified_job_created OR (p_after).shift_authorized
  OR (p_after).installation_authorized OR (p_after).production_changed,false)
 THEN RETURN 'HOLD_NOT_EVIDENCE_ONLY'; END IF;
 -- Withdrawal is a continuity signal, not a fresh investigation candidate.
 IF NOT new_current THEN
  RETURN CASE WHEN old_current THEN 'WITHDRAW_PRIOR_EVIDENCE' ELSE 'IGNORE_NO_CURRENT_EVIDENCE' END;
 END IF;
 IF (p_before).owner_id IS NULL THEN RETURN 'CANDIDATE_NEW_EVIDENCE'; END IF;
 IF (p_after).source_observed_at<(p_before).source_observed_at THEN RETURN 'IGNORE_OLDER_SOURCE'; END IF;
 -- Issue and PR inventory digests cover the entire provider snapshot, not
 -- the individual row. Issue observed-at is scan time; PR has provider
 -- updated-at. Never fan out another item's change across unchanged rows.
 IF ((p_after).employee,(p_after).source_ref,btrim((p_after).title))
     IS DISTINCT FROM ((p_before).employee,(p_before).source_ref,btrim((p_before).title))
  OR ((p_after).source_family='GITHUB_PULL_REQUEST'
      AND (p_after).source_observed_at>(p_before).source_observed_at)
  OR ((p_after).source_family NOT IN ('GITHUB_ISSUE','GITHUB_PULL_REQUEST')
      AND (p_after).evidence_sha256 IS DISTINCT FROM (p_before).evidence_sha256)
 THEN RETURN 'CANDIDATE_CHANGED_EVIDENCE'; END IF;
 IF old_current AND (p_after).disposition IS DISTINCT FROM (p_before).disposition
 THEN RETURN 'RECHECK_FRESHNESS_ONLY'; END IF;
 RETURN 'IGNORE_UNCHANGED_EVIDENCE';
END $change$;
REVOKE ALL ON FUNCTION reality_internal.classify_ppf_employee_change_v1(
 reality_internal.employee_discovery_observations_v1,
 reality_internal.employee_discovery_observations_v1)
 FROM PUBLIC,anon,authenticated,service_role;
