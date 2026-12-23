-- Read-only: no alteration, data permission, provider read or new work.
WITH expected(signature, fingerprint, service_execute) AS (VALUES
 ('reality_internal.external_universe_inquiry_v1(text,jsonb)','afc90299c2dac6d13889fd23b628fa1e',false),
 ('reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)','c2bfbd01de9f8c2993d50ee29e95eb7d',false),
 ('public.reality_isolate_exact_release_observation_v1(text,text,text,jsonb)','7557b0c009c2c4266fa56ab92dc9535e',true),
 ('public.reality_isolate_external_universe_delivery_v1(text,uuid,uuid,text,text,jsonb)','a3f6384291863feed220c034db46dd14',true),
 ('public.reality_publish_conversational_reply_v1(uuid,uuid,uuid,uuid,text)','b5d561bef5804384991bde585d3759a5',true),
 ('public.reality_read_saved_work_fresh_choices_v1(uuid,uuid,uuid,uuid)','c71bc8074d1c01078e3cf3882ade30e1',true),
 ('public.reality_saved_chat_fresh_read_v1(text,uuid,jsonb)','f7d916442e2e11504f13f000c6f0215b',true),
 ('public.reality_set_saved_work_fresh_approval_v1(uuid,uuid,uuid,uuid,text,text,uuid,uuid,text,uuid,text)','51692cb8888f425b8b2965b7ef4b06f8',true),
 ('reality_internal.ppf_saved_request_deadline_head_v1(uuid,uuid)','711ee084082cb33d879a8dcb8e9a2962',false),
 ('reality_internal.ppf_saved_work_fresh_read_v1(text,jsonb)','0a8a0a277c64ef04b76ea428e7c3173d',false),
 ('public.reality_publish_assistant_if_goal_current(uuid,uuid,uuid,text,bigint,uuid)','f622c9165615202b0f5861ad3dca322c',true),
 ('public.reality_read_execution_epoch(uuid,uuid)','9ee10119edecbb8c0bf7585d89a1945c',true))
SELECT signature, pg_catalog.to_regprocedure(signature) IS NOT NULL AS present,
 pg_catalog.md5(pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure(signature))) IS NOT DISTINCT FROM fingerprint AS definition_matches,
 pg_catalog.has_function_privilege('service_role',pg_catalog.to_regprocedure(signature)::oid,'EXECUTE') IS NOT DISTINCT FROM service_execute AS service_acl_matches,
 NOT pg_catalog.has_function_privilege('authenticated',pg_catalog.to_regprocedure(signature)::oid,'EXECUTE') AS no_authenticated_execute,
 NOT pg_catalog.has_function_privilege('anon',pg_catalog.to_regprocedure(signature)::oid,'EXECUTE') AS no_anon_execute
FROM expected ORDER BY signature;

SELECT pg_catalog.to_regprocedure('public.reality_read_owner_external_universe_advisories_v1(uuid)') IS NULL AS passive_sql_not_installed;
