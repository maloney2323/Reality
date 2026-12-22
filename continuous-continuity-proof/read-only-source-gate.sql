BEGIN READ ONLY;
WITH candidate AS (
 SELECT 'github:issue:188'::text AS identity,
 'https://github.com/maloney2323/Reality/issues/188'::text AS issue
), case_rows AS (
 SELECT o.* FROM reality_internal.employee_discovery_observations_v1 o JOIN candidate c
  ON o.source_identity=c.identity AND o.source_ref=c.issue
), exact_source AS (
 SELECT s.* FROM reality_internal.external_observation_source_scope_v1 s, candidate c
 WHERE s.source_system='reality-employee-work'
  AND s.source_ref='provider:reality-employee-work:'||encode(sha256(convert_to(c.identity,'UTF8')),'hex')
  AND s.employee_parent_event_id IS NULL
), current_source AS (
 SELECT s.* FROM exact_source s
 WHERE s.revoked_at IS NULL AND s.expires_at>clock_timestamp()
  AND s.employee_refresh_vault_key_id IS NOT NULL AND s.employee_refresh_preview_origin IS NOT NULL
  AND EXISTS (SELECT 1 FROM reality_internal.owner_routine_delegations_v1 d
    WHERE d.owner_id=s.owner_id AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND d.enabled AND d.activated_at=s.grant_activated_at AND d.expires_at>clock_timestamp())
), case_events AS (
 SELECT e.event_id,e.published_at FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_observation_source_scope_v1 g ON g.event_id=e.event_id AND g.owner_id=e.owner_id
 JOIN exact_source s ON s.event_id=g.employee_parent_event_id AND s.owner_id=e.owner_id AND s.scope_id=g.scope_id
 WHERE e.source_provider='reality-employee-work' AND e.source_ref=s.source_ref
), proof_counts AS (
 SELECT
 (SELECT count(*) FROM case_rows) AS saved_exact_observations,
 (SELECT count(*) FROM case_rows WHERE NOT(qualified_job_created OR shift_authorized OR installation_authorized OR production_changed)
  AND disposition='NEEDS_CURRENT_VALIDATION') AS current_validation_observations,
 (SELECT count(*) FROM current_source) AS live_exact_source_and_delegation_pairs,
 (SELECT count(*) FROM case_events WHERE published_at IS NOT NULL) AS published_exact_case_events,
 (SELECT count(*) FROM case_events e JOIN reality_internal.external_universe_inquiry_v1 u USING(event_id)) AS exact_case_inquiries,
 (SELECT count(*) FROM case_events e JOIN reality_internal.external_universe_inquiry_v1 u USING(event_id)
  WHERE u.offered_event_id IS NOT NULL OR u.offer_fresh_read) AS exact_case_read_options,
 (SELECT count(*) FROM case_events e JOIN reality_internal.external_universe_verified_readback_v1 v ON v.target_event_id=e.event_id) AS exact_case_verified_readbacks,
 (SELECT count(*) FROM reality_internal.governed_original_install_reviews_v1 j, candidate c WHERE j.source_ref=c.issue) AS review_records_at_exact_source,
 (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 f,candidate c WHERE f.source_ref=c.issue) AS resume_records_at_exact_source,
 (SELECT count(*) FROM reality_internal.governed_original_independent_final_receipts_v1 f,candidate c WHERE f.source_ref=c.issue) AS final_receipts_at_exact_source
)
SELECT reality_internal.isolated_checkpoint_database_identity_v1() AS correct_isolate, proof_counts.*,
 CASE
 WHEN reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM TRUE THEN 'WRONG_DATABASE'
 WHEN saved_exact_observations=0 AND live_exact_source_and_delegation_pairs=0 THEN 'SOURCE_BINDING_AND_EXACT_OBSERVATION_MISSING'
 WHEN live_exact_source_and_delegation_pairs=0 THEN 'EXACT_EVIDENCE_AUTHORITY_MISSING'
 WHEN current_validation_observations=0 THEN 'NO_EXACT_CURRENT_EVIDENCE_CANDIDATE'
 WHEN published_exact_case_events=0 THEN 'EXACT_SOURCE_PUBLICATION_UNPROVEN'
 WHEN exact_case_inquiries=0 THEN 'INVESTIGATION_NOT_REACHED'
 ELSE 'REVIEW_SAME_EVENT_AND_ORIGINAL_RECEIPTS_MANUALLY'
 END AS first_gate_not_met
FROM proof_counts
WHERE reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE;
ROLLBACK;