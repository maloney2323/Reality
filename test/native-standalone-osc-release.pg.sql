\set ON_ERROR_STOP on
-- Run after native-osc-integration.pg.sql in the same disposable PostgreSQL 17 cluster.
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE
 AS $$ SELECT nullif(current_setting('fixture.auth_uid',true),'')::uuid $$;
\ir ../sql/reality-governed-standalone-osc-release-v1.sql
DO $f$
DECLARE o uuid:=gen_random_uuid(); a jsonb; b jsonb; e jsonb; g jsonb; k text;
 pid uuid; fp text; pkt jsonb; c jsonb; seen jsonb; proof jsonb; rb jsonb; d jsonb;
BEGIN
 IF has_function_privilege('service_role','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 OR has_function_privilege('reality_osc_release_verifier','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')
 OR has_function_privilege('reality_osc_preview_installer','public.reality_verify_standalone_osc_install_v1(uuid,uuid,jsonb)','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 THEN RAISE EXCEPTION 'roles not separate'; END IF;
 g:='{}';
 FOREACH k IN ARRAY ARRAY['intelligence_advancement','intelligence_preservation','governance','security','continuity','verified_learning'] LOOP
  g:=g||jsonb_build_object(k,jsonb_build_object('verdict','PASSED','evidence',public.fixture_hash('1')));
 END LOOP;
 e:=jsonb_build_object('scope','STANDALONE_OSC_PASSIVE_PREVIEW','project','txqgqqievsttobujcsli','effect','PASSIVE_INSTALL_ONLY',
 'execution_authorized',false,'model_spend_authorized',false,'new_source_access_authorized',false,
 'target_environment','ISOLATED_PREVIEW','provider_project','prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8',
 'activation_authorized',false,'independent_install_review',true,'owner',o,'alias','reality-preview-fixture.vercel.app',
 'candidate',repeat('a',40),'previous_revision',repeat('b',40),'candidate_deployment','dpl_disposableCandidate','previous_deployment','dpl_disposablePrevious',
 'artifact',public.fixture_hash('2'),'fixture_receipt',public.fixture_hash('3'),'provider_proof',public.fixture_hash('4'),
 'independent_review_receipt',public.fixture_hash('5'),'rollback_plan',public.fixture_hash('6'),'release_gates',g,
 'expires_at',to_char((clock_timestamp()+interval '10 minutes') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'));
 IF public.reality_prepare_standalone_osc_install_v1(e||jsonb_build_object('shift_id',gen_random_uuid())) IS NOT NULL
 OR public.reality_prepare_standalone_osc_install_v1(e||jsonb_build_object('project','wrong_project')) IS NOT NULL
 OR public.reality_prepare_standalone_osc_install_v1(e||jsonb_build_object('model_spend_authorized',true)) IS NOT NULL
 OR public.reality_prepare_standalone_osc_install_v1(jsonb_set(e,'{release_gates,security,verdict}','"FAILED"'::jsonb)) IS NOT NULL
 THEN RAISE EXCEPTION 'wrong boundary admitted'; END IF;
 pkt:=public.reality_prepare_standalone_osc_install_v1(e);
 pid:=(pkt->>'request_id')::uuid;fp:=pkt->>'proposal_fingerprint';
 IF pid IS NULL OR public.reality_prepare_standalone_osc_install_v1(e) IS DISTINCT FROM pkt THEN RAISE EXCEPTION 'unstable packet'; END IF;
 seen:=jsonb_build_object('provider_project',e->'provider_project','preview_only',true,'project',e->'project','alias',e->'alias','deployment',e->'previous_deployment','revision',e->'previous_revision');
 IF public.reality_claim_standalone_osc_install_v1(pid,fp,'install',seen) IS NOT NULL
 THEN RAISE EXCEPTION 'preapproval claim'; END IF;
 PERFORM set_config('fixture.auth_uid',gen_random_uuid()::text,true);
 IF public.reality_owner_standalone_osc_install_v1('approve',pid,fp) IS NOT NULL THEN RAISE EXCEPTION 'wrong owner'; END IF;
 PERFORM set_config('fixture.auth_uid',o::text,true);
 IF public.reality_owner_standalone_osc_install_v1('approve',pid,public.fixture_hash('9')) IS NOT NULL THEN RAISE EXCEPTION 'wrong fingerprint'; END IF;
 a:=public.reality_owner_standalone_osc_install_v1('approve',pid,fp);
 b:=public.reality_owner_standalone_osc_install_v1('approve',pid,fp);
 IF a->>'installation_authorized' IS DISTINCT FROM 'true' OR a->>'model_spend_authorized' IS DISTINCT FROM 'false'
 OR a IS DISTINCT FROM b THEN RAISE EXCEPTION 'bad owner receipt'; END IF;
 IF public.reality_claim_standalone_osc_install_v1(pid,fp,'install',seen||jsonb_build_object('revision',repeat('c',40))) IS NOT NULL
 THEN RAISE EXCEPTION 'drift admitted'; END IF;
 c:=public.reality_claim_standalone_osc_install_v1(pid,fp,'install',seen);
 IF c->>'status' IS DISTINCT FROM 'OSC_EXACT_SWITCH_CLAIMED_ONCE'
 OR (public.reality_claim_standalone_osc_install_v1(pid,fp,'install',seen)->>'status') IS DISTINCT FROM 'OSC_OBSERVE_ONLY_NO_REPLAY'
 OR NOT public.reality_recheck_standalone_osc_install_claim_v1(pid,(c->>'claim')::uuid,'install')
 THEN RAISE EXCEPTION 'one use claim failed'; END IF;
 proof:=jsonb_build_object('provider_project',e->'provider_project','preview_only',true,'project',e->'project','alias',e->'alias','artifact',e->'artifact',
 'deployment',e->'candidate_deployment','revision',e->'candidate','verdict','PASSIVE_INSTALL_VERIFIED',
 'execution_authorized',false,'model_spend_authorized',false,'ledger_bound',true,'separate_roles_verified',true,
 'both_cleaners_verified',true,'interruption_recovery_verified',true,'provider_egress_disabled',true,'independent_receipt',public.fixture_hash('7'));
 IF public.reality_verify_standalone_osc_install_v1(pid,(c->>'claim')::uuid,proof||jsonb_build_object('both_cleaners_verified',false)) IS NOT NULL
 THEN RAISE EXCEPTION 'missing cleaner counted'; END IF;
 d:=public.reality_verify_standalone_osc_install_v1(pid,(c->>'claim')::uuid,proof);
 IF d->>'status' IS DISTINCT FROM 'OSC_VERIFIED_INSTALL_PREPARE_SEPARATE_REASONING_REVIEW'
 OR d->>'model_spend_authorized' IS DISTINCT FROM 'false'
 OR d IS DISTINCT FROM public.reality_verify_standalone_osc_install_v1(pid,(c->>'claim')::uuid,proof)
 THEN RAISE EXCEPTION 'verification or recovery readback failed'; END IF;
 PERFORM public.reality_owner_standalone_osc_install_v1('revoke',pid,fp);
 IF public.reality_recheck_standalone_osc_install_claim_v1(pid,(c->>'claim')::uuid,'install')
 OR public.reality_claim_standalone_osc_install_v1(pid,fp,'rollback',seen) IS NOT NULL THEN RAISE EXCEPTION 'revoked or wrong alias'; END IF;
 seen:=seen||jsonb_build_object('deployment',e->'candidate_deployment','revision',e->'candidate');
 rb:=public.reality_claim_standalone_osc_install_v1(pid,fp,'rollback',seen);
 IF rb->>'status' IS DISTINCT FROM 'OSC_EXACT_SWITCH_CLAIMED_ONCE' OR rb->'target_deployment' IS DISTINCT FROM e->'previous_deployment'
 OR (public.reality_claim_standalone_osc_install_v1(pid,fp,'rollback',seen)->>'status') IS DISTINCT FROM 'OSC_OBSERVE_ONLY_NO_REPLAY'
 THEN RAISE EXCEPTION 'rollback did not preserve exact prior deployment'; END IF;
 IF (public.reality_verify_standalone_osc_install_v1(pid,(rb->>'claim')::uuid,proof||jsonb_build_object(
  'deployment',e->'previous_deployment','revision',e->'previous_revision','verdict','ROLLBACK_VERIFIED'))->>'status')
 IS DISTINCT FROM 'OSC_ROLLBACK_VERIFIED' THEN RAISE EXCEPTION 'independent rollback readback not recorded'; END IF;
END $f$;
