\ir ../sql/reality-ppf-employee-change-filter-v1.sql
DO $filter$
DECLARE
 before_row reality_internal.employee_discovery_observations_v1;
 changed reality_internal.employee_discovery_observations_v1;
 a timestamptz:='2026-12-19 12:00:00+00';
BEGIN
 before_row.owner_id:=gen_random_uuid();
 before_row.source_identity:='github:issue:185';
 before_row.source_family:='GITHUB_ISSUE';
 before_row.source_ref:='fixture:issue:185';
 before_row.employee:='Avery';
 before_row.title:='Measure work value';
 before_row.disposition:='NEEDS_CURRENT_VALIDATION';
 before_row.evidence_sha256:='sha256:'||repeat('a',64);
 before_row.source_observed_at:=a;
 before_row.last_reconciled_at:=a;
 before_row.last_scan_id:=gen_random_uuid();
 IF reality_internal.classify_ppf_employee_change_v1(NULL,before_row)<>'CANDIDATE_NEW_EVIDENCE'
 THEN RAISE EXCEPTION 'new current evidence was missed'; END IF;
 changed:=before_row;
 changed.last_reconciled_at:=a+interval '5 minutes';
 changed.last_scan_id:=gen_random_uuid();
 changed.source_observed_at:=a+interval '5 minutes';
 changed.evidence_sha256:='sha256:'||repeat('b',64);
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'IGNORE_UNCHANGED_EVIDENCE'
 THEN RAISE EXCEPTION 'unrelated snapshot change fanned out to unchanged issue'; END IF;
 changed.title:='Confirm actual labor baseline before reporting savings';
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'CANDIDATE_CHANGED_EVIDENCE'
 THEN RAISE EXCEPTION 'changed issue evidence was missed'; END IF;
 changed.disposition:='SOURCE_NO_LONGER_CURRENT';
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'WITHDRAW_PRIOR_EVIDENCE'
 THEN RAISE EXCEPTION 'retirement did not withdraw existing lead'; END IF;
 IF reality_internal.classify_ppf_employee_change_v1(NULL,changed)<>'IGNORE_NO_CURRENT_EVIDENCE'
 THEN RAISE EXCEPTION 'retired evidence made a fresh candidate'; END IF;
 changed:=before_row;
 changed.disposition:='HISTORICAL_REVALIDATION_REQUIRED';
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'RECHECK_FRESHNESS_ONLY'
 THEN RAISE EXCEPTION 'freshness-only change treated as new evidence'; END IF;
 changed.owner_id:=gen_random_uuid();
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'HOLD_IDENTITY_CHANGED'
 THEN RAISE EXCEPTION 'foreign owner treated as continuation'; END IF;
 before_row.source_family:='GITHUB_PULL_REQUEST';
 changed:=before_row;
 changed.evidence_sha256:='sha256:'||repeat('b',64);
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'IGNORE_UNCHANGED_EVIDENCE'
 THEN RAISE EXCEPTION 'unrelated PR batch update started candidate'; END IF;
 changed.source_observed_at:=a+interval '1 minute';
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'CANDIDATE_CHANGED_EVIDENCE'
 THEN RAISE EXCEPTION 'own provider PR revision was missed'; END IF;
 changed.source_observed_at:=a-interval '1 minute';
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'IGNORE_OLDER_SOURCE'
 THEN RAISE EXCEPTION 'provider replay started candidate'; END IF;
 before_row.source_family:='ROI_EVIDENCE_GAP';
 changed:=before_row;
 changed.evidence_sha256:='sha256:'||repeat('b',64);
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'CANDIDATE_CHANGED_EVIDENCE'
 THEN RAISE EXCEPTION 'changed trusted ROI receipt was missed'; END IF;
 changed.production_changed:=true;
 IF reality_internal.classify_ppf_employee_change_v1(before_row,changed)<>'HOLD_NOT_EVIDENCE_ONLY'
 THEN RAISE EXCEPTION 'non-evidence change passed'; END IF;
 IF has_function_privilege('authenticated','reality_internal.classify_ppf_employee_change_v1(reality_internal.employee_discovery_observations_v1,reality_internal.employee_discovery_observations_v1)','EXECUTE')
 OR has_function_privilege('service_role','reality_internal.classify_ppf_employee_change_v1(reality_internal.employee_discovery_observations_v1,reality_internal.employee_discovery_observations_v1)','EXECUTE')
 THEN RAISE EXCEPTION 'classifier became a callable intake path'; END IF;
END $filter$;
