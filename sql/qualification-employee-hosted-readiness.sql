-- Read-only readiness. Run against the explicitly selected PPF test isolate
-- only. This query does not reveal evidence content or credentials.
SELECT
 (SELECT count(*) FROM reality_internal.employee_discovery_observations_v1) AS employee_records,
 (SELECT count(*) FROM reality_internal.external_observation_source_scope_v1
  WHERE source_system='reality-employee-work' AND revoked_at IS NULL
    AND expires_at>clock_timestamp()) AS active_exact_employee_scopes,
 (SELECT count(*) FROM pg_trigger
  WHERE tgrelid='reality_internal.employee_discovery_observations_v1'::regclass
    AND NOT tgisinternal AND tgenabled IN ('O','A')) AS enabled_employee_triggers,
 (SELECT count(*) FROM pg_publication_tables WHERE schemaname='reality_internal'
  AND tablename IN ('employee_discovery_observations_v1','external_business_observation_outbox_v1'))
  AS employee_publication_memberships,
 (SELECT count(*) FROM pg_replication_slots WHERE slot_type='logical'
    AND database=current_database()) AS logical_slots,
 to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NOT NULL AS pg_net_present,
 COALESCE((SELECT jsonb_agg(n.nspname||'.'||p.proname ORDER BY n.nspname,p.proname)
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE p.proname IN ('reality_refresh_employee_discovery_v1',
    'reality_record_employee_pr_discovery_v1','reality_isolate_github_trial_owner_consent_v1',
    'reality_isolated_exact_employee_publication_v1','ppf_employee_save_to_external_observation_v1')),
  '[]'::jsonb) AS exact_routines;
