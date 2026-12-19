-- Read-only install gate: exact PPF isolate signatures, permissions and minimum version anchors.
-- Version anchors are structural markers, not proofs of behavior. Queue/env, source and recovery checks are separate.
WITH required(stage,signature,body_marker,service_required) AS (
 VALUES ('standing acknowledgement','public.reality_exact_standing_schedule_intent_v1(text,jsonb)',NULL,true),
        ('standing exact claim and receipt','public.reality_exact_standing_capability_inquiry_v1(text,jsonb)',NULL,true),
        ('standing publication locator','public.reality_prepare_exact_standing_capability_inquiry_v1(uuid,uuid,text)',NULL,true),
        ('standing evidence feed','public.reality_read_owner_capability_gap_feed_v1(uuid)',NULL,true),
        ('scoped evidence and correction','public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb)','recheck_ready',true),
        ('forecast verifier','public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)','adaptive_admit',true),
        ('one-time deadline','public.reality_isolate_universe_deadline_delivery_v1(text,uuid,text,jsonb)',NULL,true),
        ('saved work fresh read','public.reality_saved_chat_fresh_read_v1(text,uuid,jsonb)',NULL,true),
        ('correction wake','reality_internal.external_universe_verdict_wake_v1(uuid,uuid,text,text,jsonb)',NULL,false),
        ('forecast persistence','reality_internal.record_ppf_exact_forecast_v1(uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,numeric,jsonb)',NULL,false),
        ('forecast evaluation','reality_internal.evaluate_ppf_exact_forecast_from_verifier_v1()',NULL,false)
), tables(name) AS (
 VALUES ('reality_internal.verified_capability_receipt_releases_v1'),
        ('reality_internal.market_research_receipts_v1'),
        ('reality_internal.market_stage_investigations_v1'),
        ('reality_internal.market_finding_assessments_v1'),
        ('reality_internal.capability_discovery_audit_sightings_v1'),
        ('reality_internal.verified_candidate_handoffs_v1'),
        ('reality_internal.owner_routine_delegation_events_v1'),
        ('reality_internal.external_outcome_verdict_correction_v1'),
        ('reality_internal.external_verifier_recheck_candidate_v1'),
        ('reality_internal.external_verifier_source_challenge_v1'),
        ('reality_internal.external_verifier_recheck_judgment_v1'),
        ('reality_internal.external_verifier_evidence_origin_v1'),
        ('reality_internal.external_verifier_dependency_evidence_v1'),
        ('reality_internal.external_universe_verdict_reconsideration_v1'),
        ('reality_internal.ppf_exact_forecast_v1'),
        ('reality_internal.ppf_exact_forecast_evaluation_v1'),
        ('reality_internal.owner_capability_employee_schedule_v1'),
        ('reality_internal.owner_routine_delegations_v1'),
        ('reality_internal.external_observation_source_scope_v1'),
        ('reality_internal.external_outcome_source_allowance_v1'),
        ('reality_internal.external_universe_inquiry_v1'),
        ('reality_internal.external_universe_verified_readback_v1'),
        ('reality_internal.genuine_capability_queue_v1'),
        ('reality_internal.genuine_preview_install_approvals_v1'),
        ('reality_internal.external_business_observation_outbox_v1'),
        ('reality_internal.ppf_verified_experience_scope_v1')
), routines AS (
 SELECT stage,signature,CASE
  WHEN f.oid IS NULL THEN 'MISSING'
  WHEN has_function_privilege('anon',f.oid,'EXECUTE') OR has_function_privilege('authenticated',f.oid,'EXECUTE') THEN 'UNEXPECTED_CLIENT_EXECUTE'
  WHEN service_required AND NOT has_function_privilege('service_role',f.oid,'EXECUTE') THEN 'NO_SERVICE_EXECUTE'
  WHEN body_marker IS NOT NULL AND strpos(f.prosrc,body_marker)=0 THEN 'OLDER_BEHAVIOR'
  ELSE 'PRESENT' END AS status
 FROM required LEFT JOIN pg_proc f ON f.oid=to_regprocedure(signature)
), private_tables AS (
 SELECT name,CASE WHEN r.oid IS NULL THEN 'MISSING'
 WHEN NOT r.relrowsecurity THEN 'RLS_DISABLED'
 WHEN has_table_privilege('anon',r.oid,'SELECT') OR has_table_privilege('authenticated',r.oid,'SELECT') THEN 'UNEXPECTED_CLIENT_READ'
 ELSE 'PRESENT' END AS status
 FROM tables LEFT JOIN pg_class r ON r.oid=to_regclass(name)
)
 SELECT 'routine' AS kind,signature AS dependency,status FROM routines
 UNION ALL SELECT 'private_table',name,status FROM private_tables
 ORDER BY 1,3,2;
