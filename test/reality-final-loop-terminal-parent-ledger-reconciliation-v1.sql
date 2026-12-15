-- Disposable PostgreSQL regression. Exercise the actual terminal writer and
-- historical reconciler; the fixture guard models independent evidence readback.
BEGIN;
DO $$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END$$;
CREATE SCHEMA reality_internal;
CREATE FUNCTION public.fid(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$SELECT (lpad(n::text,8,'0')||'-1111-4111-8111-111111111111')::uuid$$;
CREATE FUNCTION public.fhash(n text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT 'sha256:'||repeat(n,64)$$;
CREATE FUNCTION public.reality_continuity_canonical_json_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT $1::text$$;
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,planned_end_at timestamptz,status text);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text,authorized_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,started_at timestamptz,finished_at timestamptz,worker_stage text);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid,owner_id uuid,shift_id uuid,state text,capability_key text,release_sha text,release_ref text,approval_receipt_sha256 text,provider_alias_observed_at timestamptz,claimed_at timestamptz,provider_alias_observed_deployment_id text,runtime_scope jsonb);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(release_claim_id uuid,worker_run_id uuid,owner_id uuid,shift_id uuid,operating_lane text,running_release_sha text,running_release_ref text,release_receipt_sha256 text);
CREATE TABLE reality_internal.final_loop_parent_deliveries_v1(delivery_id uuid,plan_id uuid,owner_id uuid,shift_id uuid,parent_original_work_id text,source_ref text,source_manifest_sha256 text,source_head_sha text,acceptance_contract_sha256 text,status text,settled_at timestamptz,original_settlement_receipt_id uuid,provider_comment_id bigint,provider_comment_url text,owner_approved_at timestamptz,owner_publication_receipt_sha256 text,cross_scope_receipt_sha256 text,delivery_body_sha256 text,independent_provider_body_sha256 text,independent_verifier_worker_run_id uuid,publisher_worker_run_id uuid,universe_goal_event_id uuid,universe_outcome_event_id uuid);
CREATE TABLE reality_internal.final_loop_resume_events_v1(event_id uuid PRIMARY KEY,shift_id uuid,owner_id uuid,original_work_id text,source_ref text,signal_kind text,signal_next_action text,source_receipt_sha256 text,previous_receipt_sha256 text,event_causality_sha256 text,continuity_head_sha256 text,continuity_revision bigint,state text,observed_at timestamptz,governed_wake_nonce uuid,governed_wake_request_id bigint,governed_wake_queued_at timestamptz,governed_wake_worker_run_id uuid,release_continuation_claim_id uuid,parent_continuation_stage text);
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(shift_id uuid,owner_id uuid,original_work_id text,source_ref text,condition_kind text,state text,continuity_head_sha256 text,continuity_revision bigint,updated_at timestamptz);
CREATE TABLE reality_internal.final_loop_transition_receipts_v1(receipt_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),shift_id uuid,owner_id uuid,original_work_id text,source_ref text,plan_fingerprint text,frozen_shift_scope_sha256 text,continuity_root_id uuid,continuity_head_sha256 text,expected_revision bigint,worker_run_id uuid,decision text,reason_code text,receipt_sha256 text,
 CONSTRAINT final_loop_transition_receipts_v1_reason_code_check CHECK(reason_code IN ('CANONICAL_ACCEPTANCE_PENDING','EPISTEMIC_PROOF_STALE','AUTHORITY_NOT_VERIFIED','CAPACITY_NOT_VERIFIED','PROVIDER_EFFECT_UNCERTAIN','BLOCKER_ATTESTATION_PENDING','CONTINUITY_REOBSERVATION_REQUIRED')),
 UNIQUE(shift_id,original_work_id,expected_revision));
CREATE TABLE public.universe_events(event_id uuid PRIMARY KEY,event_kind text,entity_type text,entity_id uuid,continuity_root_id uuid,worldline_id uuid,parent_event_id uuid,effective_time timestamptz,assertion_time timestamptz,epistemic_status text,payload jsonb,evidence_refs jsonb,provenance jsonb,content_hash text,lineage_hash text);
CREATE TABLE reality_internal.fixture_scope(shift_id uuid,root uuid,owner_id uuid,work_id text,source_ref text,proof_ok boolean DEFAULT true);
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id uuid) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING','owner_id',f.owner_id,'shift_id',f.shift_id,
 'plan_fingerprint',public.fhash('a'),'execution_authorized',false,'production_changed',false,'continuity_root_id',f.root,
 'read_only',true,'independent_owner_scope_verified',true,
 'continuity_head_sha256','sha256:'||(SELECT lineage_hash FROM public.universe_events u WHERE u.continuity_root_id=f.root ORDER BY assertion_time DESC,event_id DESC LIMIT 1),
 'revision',1+(SELECT count(*) FROM reality_internal.final_loop_transition_receipts_v1 t WHERE t.shift_id=f.shift_id),
 'frozen_shift_scope_sha256',public.fhash('b'),'jobs',jsonb_build_array(jsonb_build_object('source_ref',f.source_ref,'original_work_id',f.work_id,'independent_source_proof_verified',true)))
 FROM reality_internal.fixture_scope f WHERE f.shift_id=p_shift_id
$$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id uuid) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id)||jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','worldline_parent_links_verified',true,'unverified_handoffs',0,
 'obligations',jsonb_build_array(jsonb_build_object('original_work_id',f.work_id,'source_ref',f.source_ref,'status',CASE WHEN f.proof_ok AND u.returned THEN 'INDEPENDENTLY_SETTLED_WITH_UNIVERSE' ELSE 'CONTINUITY_OPEN_PENDING_PROOFS' END,
 'source_proof_verified',true,'continuity_identity_verified',true,'independent_original_outcome_verified',f.proof_ok AND u.returned,'universe_return_verified',f.proof_ok AND u.returned)))
 FROM reality_internal.fixture_scope f CROSS JOIN LATERAL (SELECT EXISTS(SELECT 1 FROM public.universe_events e WHERE e.continuity_root_id=f.root AND e.entity_type='reality_final_loop_verified_cross_worldline_return_v1') AS returned) u WHERE f.shift_id=p_shift_id
$$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal,public TO service_role;
\ir ../sql/reality-final-loop-verified-experience-readback-v1.sql
\ir ../sql/reality-final-loop-terminal-parent-ledger-reconciliation-v1.sql
CREATE FUNCTION public.seed_terminal_fixture(b int,historical boolean) RETURNS void LANGUAGE plpgsql AS $$
DECLARE sh uuid:=public.fid(b+1); ow uuid:=public.fid(b+2); root uuid:=public.fid(b+3); run uuid:=public.fid(b+4);
 claim uuid:=public.fid(b+5); ev uuid:=public.fid(b+6); plan uuid:=public.fid(b+7); delivery uuid:=public.fid(b+8);
 settlement uuid:=public.fid(b+9); publisher uuid:=public.fid(b+10); verifier uuid:=public.fid(b+11);
 goal_id uuid:=public.fid(b+12); outcome_id uuid:=public.fid(b+13); tail_id uuid:=public.fid(b+14); return_id uuid:=public.fid(b+15);
 world uuid:=public.fid(b+16); w text:='work:'||lpad(b::text,32,'a'); src text:='https://github.com/fixture/repo/pull/'||b::text;
 now_at timestamptz:=clock_timestamp(); started timestamptz:=clock_timestamp()-interval '3 seconds';
 prev text; causal text; scope jsonb; goal jsonb; outcome jsonb; returned jsonb; provenance jsonb;
BEGIN
 INSERT INTO reality_internal.fixture_scope VALUES(sh,root,ow,w,src,true);
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(sh,ow,public.fhash('a'),now_at-interval '1 hour',NULL,'infinity','AWAITING_EXACT_ORIGINAL_WORK');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(sh,ow,public.fhash('a'),'ACTIVE',now_at-interval '1 hour');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(run,CASE WHEN historical THEN 'FAILED' ELSE 'STARTED' END,started,CASE WHEN historical THEN now_at ELSE NULL END,'EXACT_CLAIMED_REVIEW_CONTINUITY_RETURN_FENCE'),(verifier,'COMPLETED',started-interval '10 seconds',started-interval '5 seconds','WORKER_RESPONSE_PUBLICATION'),(publisher,'COMPLETED',started-interval '20 seconds',started-interval '15 seconds','WORKER_RESPONSE_PUBLICATION');
 scope:=jsonb_build_object('target_deployment_id','fixture-deployment','target_environment','CANONICAL_BENCHMARK_PREVIEW','exact_runtime_database_contract_verified',true,'independent_gateway_ci_verified',true,'independent_qualification_branch_verified',true,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,'plan_fingerprint',public.fhash('a'),'source_ref',src,'original_work_id',w,'continuity_root_id',root,'continuity_head_sha256',public.fhash('1'),'continuity_revision',1,'qualifier_receipt_sha256',public.fhash('2'));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(claim,ow,sh,'CLAIMED_ONCE','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',repeat('a',40),'fixture-release',public.fhash('3'),started-interval '1 minute',started-interval '2 minutes','fixture-deployment',scope);
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(claim,run,ow,sh,'NORMAL_SIGNED_SHIFT',repeat('a',40),'fixture-release',public.fhash('4'));
 INSERT INTO reality_internal.final_loop_parent_deliveries_v1 VALUES(delivery,plan,ow,sh,w,src,public.fhash('5'),repeat('b',40),public.fhash('6'),'SETTLED',started-interval '5 seconds',settlement,123,src||'#issuecomment-123',started-interval '30 seconds',public.fhash('7'),public.fhash('8'),public.fhash('9'),public.fhash('9'),verifier,publisher,goal_id,outcome_id);
 prev:='sha256:'||encode(sha256(convert_to(settlement::text||'|'||public.fhash('8'),'UTF8')),'hex');
 causal:='sha256:'||encode(sha256(convert_to(sh::text||'|'||w||'|'||public.fhash('1')||'|1|'||prev||'|'||public.fhash('2'),'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(ev,sh,ow,w,src,'QUALIFIER_PROOF_CHANGED','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',public.fhash('2'),prev,causal,public.fhash('1'),1,'SHADOW_PENDING',NULL,public.fid(b+17),1,started-interval '1 second',run,claim,'RETURN');
 INSERT INTO reality_internal.final_loop_resume_conditions_v1 VALUES(sh,ow,w,src,'QUALIFIER_PROOF_CHANGED','SUSPENDED',public.fhash('1'),1,now_at),(sh,ow,w,src,'VERIFIED_INVESTIGATION_REVIEW','SUSPENDED',public.fhash('1'),1,now_at);
 goal:=jsonb_build_object('owner_id',ow,'original_work_id',w,'acceptance_contract_sha256',public.fhash('6'));
 outcome:=goal||jsonb_build_object('schema','reality-final-loop-verified-pr-review-outcome-v1','shift_id',sh,'source_ref',src,'source_head_sha',repeat('b',40),'source_manifest_sha256',public.fhash('5'),'provider_comment_url',src||'#issuecomment-123','independent_verifier_worker_run_id',verifier,'independent_outcome_verified',true,'original_job_completed',true,'production_changed',false);
 INSERT INTO public.universe_events VALUES(goal_id,'WORK','goal',plan,sh,plan,NULL,started-interval '10 minutes',started-interval '10 minutes','VERIFIED',goal,'[]','{}',encode(sha256(convert_to(goal::text,'UTF8')),'hex'),repeat('2',64)),(outcome_id,'OUTCOME','reality_final_loop_verified_original_outcome_v1',plan,sh,plan,goal_id,started-interval '5 seconds',started-interval '5 seconds','VERIFIED',outcome,'[]',jsonb_build_object('source','SIGNED_FINAL_LOOP_OWNER_APPROVAL_GITHUB_PROVIDER_READBACK'),encode(sha256(convert_to(outcome::text,'UTF8')),'hex'),repeat('3',64)),(tail_id,'OBSERVATION','fixture-tail',world,root,world,NULL,started-interval '1 minute',started-interval '1 minute','OBSERVED',jsonb_build_object('owner_id',ow,'shift_id',sh),'[]','{}',repeat('4',64),repeat('1',64));
 IF historical THEN
  returned:=jsonb_build_object('schema','reality-final-loop-cross-worldline-verified-return-v1','owner_id',ow,'shift_id',sh,'original_work_id',w,'source_ref',src,'delivery_id',delivery,'source_universe_outcome_event_id',outcome_id,'independent_parent_settlement_receipt_id',settlement,'independent_verifier_worker_run_id',verifier,'independent_outcome_verified',true,'original_job_completed',true,'effect_executed_by_this_return',false,'new_authority_granted',false,'production_changed',false);
  provenance:=jsonb_build_object('source','INDEPENDENT_PARENT_TO_CANONICAL_CONTINUITY_RECONCILIATION','continuity_spine',jsonb_build_object('prior_lineage_hash',repeat('1',64),'source_event_id',tail_id,'transformation_receipt_id',settlement));
  INSERT INTO public.universe_events VALUES(return_id,'OUTCOME','reality_final_loop_verified_cross_worldline_return_v1',plan,root,world,tail_id,started+interval '1 second',started+interval '1 second','VERIFIED',returned,'[]',provenance,encode(sha256(convert_to(returned::text,'UTF8')),'hex'),repeat('f',64));
 END IF;
END $$;
SELECT public.seed_terminal_fixture(100,true),public.seed_terminal_fixture(200,false),public.seed_terminal_fixture(300,false);
ALTER TABLE reality_internal.governed_employee_shifts_v1 ADD COLUMN planned_start_at timestamptz;
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1 ADD COLUMN mode text, ADD COLUMN source_scope jsonb;
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_start_at=clock_timestamp()-interval '1 hour';
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=clock_timestamp()+interval '7 hours' WHERE shift_id IN(public.fid(201),public.fid(301));
UPDATE reality_internal.governed_employee_completion_warrants_v1 w SET mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',source_scope=jsonb_build_array(jsonb_build_object('source_ref',f.source_ref))
 FROM reality_internal.fixture_scope f WHERE f.shift_id=w.shift_id;
DO $$DECLARE result jsonb; rejected boolean:=false; BEGIN
 IF has_function_privilege('anon','public.reality_reconcile_verified_parent_universe_return_v1(uuid,uuid)','EXECUTE')
 OR has_function_privilege('authenticated','reality_internal.reconcile_final_loop_terminal_parent_ledger_v1(uuid,uuid,boolean)','EXECUTE') THEN RAISE EXCEPTION 'UNAUTHORIZED_ACCESS';END IF;
 IF public.reality_read_final_loop_shared_continuity_guard_v1(public.fid(101))->>'revision'<>'1' THEN RAISE EXCEPTION 'FIXTURE_LEGACY_REVISION_NOT_REPRODUCED';END IF;
 UPDATE reality_internal.fixture_scope SET proof_ok=false WHERE shift_id=public.fid(101);
 BEGIN PERFORM public.reality_reconcile_verified_parent_universe_return_v1(public.fid(101),public.fid(104)); EXCEPTION WHEN OTHERS THEN rejected:=true;END;
 IF NOT rejected OR EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 WHERE shift_id=public.fid(101)) THEN RAISE EXCEPTION 'UNVERIFIED_HISTORICAL_RETURN_ACCEPTED';END IF;
 UPDATE reality_internal.fixture_scope SET proof_ok=true WHERE shift_id=public.fid(101);
 result:=public.reality_reconcile_verified_parent_universe_return_v1(public.fid(101),public.fid(104));
 IF result->>'status' IS DISTINCT FROM 'TERMINAL_PARENT_LEDGER_RECONCILED' OR result->>'source_worker_status' IS DISTINCT FROM 'FAILED'
 OR result->>'revision' IS DISTINCT FROM '2' OR result->>'rebound_subscriptions' IS DISTINCT FROM '2'
 OR (SELECT status FROM reality_internal.signed_worker_actual_runs_v1 WHERE run_id=public.fid(104))<>'FAILED'
 OR (SELECT state FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=public.fid(106))<>'SHADOW_OBSERVED'
 OR (SELECT count(*) FROM public.universe_events WHERE continuity_root_id=public.fid(103) AND event_kind='OUTCOME')<>1
 OR public.reality_reconcile_verified_parent_universe_return_v1(public.fid(101),public.fid(104))->>'status' IS DISTINCT FROM 'TERMINAL_PARENT_LEDGER_ALREADY_RECONCILED_NO_REPLAY'
 THEN RAISE EXCEPTION 'HISTORICAL_RECONCILIATION_FAILED %',result;END IF;
END$$;

-- Exercise the existing terminal-ledger reader across the old return format.
-- The fixture supplies the independent terminal verifier's existing verdict
-- from the completed terminal reconciliation above; the production reader
-- verifies Universe owner, original, receipt, content, and causal ancestry.
CREATE FUNCTION reality_internal.has_reconciled_final_loop_terminal_return_v1(p_shift uuid,p_owner uuid,p_work text,p_source text,p_root uuid,p_scope text,p_revision bigint)
RETURNS boolean LANGUAGE sql STABLE AS $terminal_consumer_fixture$
 SELECT EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 t
  WHERE t.shift_id=p_shift AND t.owner_id=p_owner AND t.original_work_id=p_work AND t.source_ref=p_source
   AND t.continuity_root_id=p_root AND t.frozen_shift_scope_sha256=p_scope
   AND t.expected_revision<p_revision AND t.reason_code='VERIFIED_TERMINAL_RETURN_RECONCILED');
$terminal_consumer_fixture$;
DO $terminal_consumer$
DECLARE f record; historical jsonb; original_hash text;
BEGIN
 SELECT * INTO STRICT f FROM reality_internal.fixture_scope WHERE shift_id=public.fid(101);
 historical:=reality_internal.read_terminal_universe_return_for_qualification_v1(f.owner_id,f.shift_id,f.work_id,f.source_ref);
 IF NOT coalesce(historical @> jsonb_build_object(
  'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'universe_return_event_id',public.fid(115),'parent_settlement_receipt_id',public.fid(109),
  'independent_verifier_worker_run_id',public.fid(111),'continuity_revision',2,
  'next_action','RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY','read_only',true,'execution_authorized',false,'replay_authorized',false),false)
 OR reality_internal.read_terminal_universe_return_for_qualification_v1(public.fid(202),f.shift_id,f.work_id,f.source_ref) IS NOT NULL
 OR reality_internal.read_terminal_universe_return_for_qualification_v1(f.owner_id,f.shift_id,'work:'||repeat('f',32),f.source_ref) IS NOT NULL
 OR reality_internal.read_terminal_universe_return_for_qualification_v1(f.owner_id,f.shift_id,f.work_id,'https://github.com/fixture/repo/pull/999') IS NOT NULL
 THEN RAISE EXCEPTION 'HISTORICAL_UNIVERSE_RETURN_NOT_CONSUMED_EXACTLY %',historical;END IF;
 SELECT content_hash INTO original_hash FROM public.universe_events WHERE event_id=public.fid(115);
 UPDATE public.universe_events SET content_hash=repeat('0',64) WHERE event_id=public.fid(115);
 IF reality_internal.read_terminal_universe_return_for_qualification_v1(f.owner_id,f.shift_id,f.work_id,f.source_ref) IS NOT NULL
 THEN RAISE EXCEPTION 'CORRUPTED_HISTORICAL_RETURN_CONSUMED';END IF;
 UPDATE public.universe_events SET content_hash=original_hash WHERE event_id=public.fid(115);
 IF EXISTS(SELECT 1 FROM public.universe_events WHERE event_id=public.fid(115) AND payload ? 'learning_chain')
 THEN RAISE EXCEPTION 'HISTORICAL_LEARNING_FABRICATED';END IF;
END $terminal_consumer$;

SET LOCAL ROLE service_role;
DO $$DECLARE result jsonb; rejected boolean:=false; BEGIN
 -- An expired finite shift must not append a new operational return.
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=clock_timestamp()-interval '1 second' WHERE shift_id=public.fid(201);
 IF public.reality_reconcile_verified_parent_universe_return_v1(public.fid(201),public.fid(204))->>'status' IS DISTINCT FROM 'FINAL_LOOP_VERIFIED_PARENT_RETURN_EXISTING_SHIFT_REQUIRED' THEN RAISE EXCEPTION 'EXPIRED_TERMINAL_RETURN_ALLOWED';END IF;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=clock_timestamp()+interval '7 hours' WHERE shift_id=public.fid(201);
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope='[]' WHERE shift_id=public.fid(201);
 IF public.reality_reconcile_verified_parent_universe_return_v1(public.fid(201),public.fid(204))->>'status' IS DISTINCT FROM 'FINAL_LOOP_NO_NEW_INDEPENDENTLY_SETTLED_PARENT_TO_RETURN' THEN RAISE EXCEPTION 'FOREIGN_TERMINAL_SOURCE_ALLOWED';END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 w SET source_scope=jsonb_build_array(jsonb_build_object('source_ref',f.source_ref))
 FROM reality_internal.fixture_scope f WHERE f.shift_id=w.shift_id AND w.shift_id=public.fid(201);
 -- A real service-role RETURN uses the existing writer; failing its ledger proof
 -- rolls back the Universe append as part of the same transaction.
 UPDATE reality_internal.fixture_scope SET proof_ok=false WHERE shift_id=public.fid(301);
 BEGIN PERFORM public.reality_reconcile_verified_parent_universe_return_v1(public.fid(301),public.fid(304)); EXCEPTION WHEN OTHERS THEN rejected:=true;END;
 IF NOT rejected OR EXISTS(SELECT 1 FROM public.universe_events WHERE continuity_root_id=public.fid(303) AND event_kind='OUTCOME')
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1 WHERE shift_id=public.fid(301))
 THEN RAISE EXCEPTION 'FAILED_PROOF_DID_NOT_ROLL_BACK_ATOMICALLY';END IF;
 result:=public.reality_reconcile_verified_parent_universe_return_v1(public.fid(201),public.fid(204));
 IF result->>'status' IS DISTINCT FROM 'FINAL_LOOP_VERIFIED_PARENT_RETURN_DURABLY_RECONCILED'
 OR result->'terminal_ledger'->>'revision' IS DISTINCT FROM '2'
 OR result->'terminal_ledger'->>'rebound_subscriptions' IS DISTINCT FROM '2'
 OR (SELECT state FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=public.fid(206))<>'SHADOW_OBSERVED'
 OR (SELECT count(*) FROM public.universe_events WHERE continuity_root_id=public.fid(203) AND event_kind='OUTCOME')<>1
 OR (SELECT count(*) FROM reality_internal.final_loop_transition_receipts_v1 WHERE shift_id=public.fid(201))<>1
 OR NOT EXISTS(SELECT 1 FROM public.universe_events e WHERE e.continuity_root_id=public.fid(203)
   AND e.entity_type='reality_final_loop_verified_cross_worldline_return_v1'
   AND e.payload->'verified_experience'->>'source_outcome_event_id'=public.fid(213)::text
   AND e.payload->'verified_experience'->>'parent_settlement_receipt_id'=public.fid(209)::text
   AND e.payload->'verified_experience'->>'independent_verifier_worker_run_id'=public.fid(211)::text
   AND e.payload->'verified_experience'->>'policy_mutation_authorized'='false'
   AND e.payload->'verified_experience'->>'capability_improvement_measured'='false'
   AND e.content_hash=encode(sha256(convert_to(public.reality_continuity_canonical_json_v1(e.payload),'UTF8')),'hex'))
 THEN RAISE EXCEPTION 'FUTURE_RETURN_ATOMICITY_FAILED %',result;END IF;
 IF public.reality_reconcile_verified_parent_universe_return_v1(public.fid(201),public.fid(204))->>'status' IS DISTINCT FROM 'FINAL_LOOP_NO_NEW_INDEPENDENTLY_SETTLED_PARENT_TO_RETURN'
 THEN RAISE EXCEPTION 'DUPLICATE_FUTURE_RETURN_ALLOWED';END IF;
END$$;
RESET ROLE;
-- Exercise the existing durable return and outcome reader together. The
-- independently settled native readback is a fixture double, not a new
-- settlement implementation. The actual writer above has already executed.
ALTER TABLE reality_internal.final_loop_parent_deliveries_v1 ADD COLUMN prepared_at timestamptz DEFAULT clock_timestamp();
CREATE FUNCTION public.reality_read_final_loop_parent_settlement_v1(p_owner_id uuid,p_original_work_id text)
 RETURNS jsonb LANGUAGE sql AS $native_fixture$
 SELECT jsonb_build_object('status','FINAL_LOOP_PARENT_AND_UNIVERSE_INDEPENDENT_READBACK_SETTLED',
 'independent_database_readback',true,'original_job_completed',true,'universe_reconciled',true,
 'verified_provider_comment_url',d.provider_comment_url,
 'verified_universe_outcome_event_id',d.universe_outcome_event_id,
 'parent_settlement_receipt_id',d.original_settlement_receipt_id)
 FROM reality_internal.final_loop_parent_deliveries_v1 d
 WHERE d.owner_id=p_owner_id AND d.parent_original_work_id=p_original_work_id AND d.status='SETTLED'
$native_fixture$;
\ir ../sql/reality-final-loop-verified-experience-readback-v1.sql
DO $privilege$BEGIN
 IF has_function_privilege('anon','public.reality_read_owner_final_loop_parent_outcomes_v1(uuid,uuid)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_read_owner_final_loop_parent_outcomes_v1(uuid,uuid)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.reality_read_owner_final_loop_parent_outcomes_v1(uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'EXPERIENCE_READER_AUTHORITY_REGRESSION';END IF;
END$privilege$;
SET LOCAL ROLE service_role;
DO $experience$DECLARE fresh jsonb; historical jsonb; foreign_read jsonb; learning jsonb; BEGIN
 fresh:=public.reality_read_owner_final_loop_parent_outcomes_v1(public.fid(202),public.fid(201));
 historical:=public.reality_read_owner_final_loop_parent_outcomes_v1(public.fid(102),public.fid(101));
 foreign_read:=public.reality_read_owner_final_loop_parent_outcomes_v1(public.fid(102),public.fid(201));
 IF fresh->>'verified_parent_count' IS DISTINCT FROM '1'
 OR fresh#>>'{outcomes,0,verified_experience,source_outcome_event_id}' IS DISTINCT FROM public.fid(213)::text
 OR fresh#>>'{outcomes,0,verified_experience,parent_settlement_receipt_id}' IS DISTINCT FROM public.fid(209)::text
 OR fresh#>>'{outcomes,0,verified_experience,execution_authorized}' IS DISTINCT FROM 'false'
 OR fresh#>>'{outcomes,0,verified_experience,capability_improvement_measured}' IS DISTINCT FROM 'false'
 OR fresh#>>'{outcomes,0,verified_experience_anchor,parent_event_id}' IS DISTINCT FROM public.fid(214)::text
 OR fresh#>>'{outcomes,0,verified_experience_anchor,continuity_root_id}' IS DISTINCT FROM public.fid(203)::text
 OR fresh#>>'{outcomes,0,verified_experience_anchor,prior_lineage_sha256}' IS DISTINCT FROM public.fhash('1')
 OR fresh#>>'{outcomes,0,verified_experience_anchor,return_event_id}' IS DISTINCT FROM (SELECT event_id::text FROM public.universe_events WHERE continuity_root_id=public.fid(203) AND entity_type='reality_final_loop_verified_cross_worldline_return_v1')
 OR fresh#>>'{outcomes,0,verified_experience_anchor,content_sha256}' IS DISTINCT FROM (SELECT 'sha256:'||content_hash FROM public.universe_events WHERE continuity_root_id=public.fid(203) AND entity_type='reality_final_loop_verified_cross_worldline_return_v1')
 OR fresh#>>'{outcomes,0,verified_experience_anchor,stored_learning,learning_delta,changed_claims,0,disposition}' IS DISTINCT FROM 'DO_NOT_REPLAY_SETTLED_ORIGINAL'
 OR fresh#>>'{outcomes,0,verified_experience_anchor,stored_learning,learning_delta,source_outcome_hash}' IS DISTINCT FROM fresh#>>'{outcomes,0,verified_experience_anchor,stored_learning,verified_outcome,outcome_hash}'
 OR fresh->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'DURABLE_EXPERIENCE_NOT_RETURNED: %',fresh;END IF;
 IF historical->>'verified_parent_count' IS DISTINCT FROM '1'
 OR historical#>'{outcomes,0,verified_experience}' IS DISTINCT FROM 'null'::jsonb
 OR historical#>'{outcomes,0,verified_experience_anchor}' IS DISTINCT FROM 'null'::jsonb
 THEN RAISE EXCEPTION 'HISTORICAL_EXPERIENCE_FABRICATED: %',historical;END IF;
 IF foreign_read->>'owner_scope_verified' IS DISTINCT FROM 'false' OR foreign_read->'outcomes' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'FOREIGN_EXPERIENCE_LEAK';END IF;
 learning:=reality_internal.read_current_qualification_learning_v1(public.fid(202),public.fid(201),NULL,NULL,NULL);
 IF learning->>'status' IS DISTINCT FROM 'VERIFIED_SETTLEMENT_LEARNING_INPUT_READ_ONLY'
 OR pg_catalog.jsonb_array_length(learning->'verified_learning') IS DISTINCT FROM 1
 OR learning#>>'{verified_learning,0,learning_delta_hash}' IS DISTINCT FROM fresh#>>'{outcomes,0,verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}'
 OR learning#>>'{verified_learning,0,disposition}' IS DISTINCT FROM 'DO_NOT_REPLAY_SETTLED_ORIGINAL'
 OR reality_internal.read_current_qualification_learning_v1(public.fid(102),public.fid(201),NULL,NULL,NULL) IS NOT NULL
 OR reality_internal.read_current_qualification_learning_v1(public.fid(102),public.fid(101),NULL,NULL,NULL) IS NOT NULL
 OR reality_internal.read_current_qualification_learning_v1(public.fid(202),public.fid(201),public.fid(203),public.fhash('0'),2) IS NOT NULL
 THEN RAISE EXCEPTION 'CANONICAL_QUALIFICATION_LEARNING_SCOPE_INVALID %',learning;END IF;
 -- Corrupt only the disposable fixture content digest, retaining the same
 -- settled native receipt. The reader must withhold learning, not invent it.
 UPDATE public.universe_events SET content_hash=repeat('0',64)
 WHERE continuity_root_id=public.fid(203) AND entity_type='reality_final_loop_verified_cross_worldline_return_v1';
 fresh:=public.reality_read_owner_final_loop_parent_outcomes_v1(public.fid(202),public.fid(201));
 IF fresh#>'{outcomes,0,verified_experience}' IS DISTINCT FROM 'null'::jsonb
 OR fresh#>'{outcomes,0,verified_experience_anchor}' IS DISTINCT FROM 'null'::jsonb
 THEN RAISE EXCEPTION 'INVALID_EXPERIENCE_HASH_ACCEPTED';END IF;
 IF reality_internal.read_current_qualification_learning_v1(public.fid(202),public.fid(201),NULL,NULL,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'CORRUPTED_LEARNING_QUALIFICATION_ACCEPTED';END IF;
END$experience$;
RESET ROLE;
-- Existing maintenance ledgers supply independently verified causal evidence.
-- These are disposable fixtures of the exact red/green and postinstall receipts.
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(incident_id uuid,owner_id uuid,claimed_shift_id uuid,original_customer_work_id text,source_ref text,phase text,failure_baseline_kind text,independent_failure_baseline_receipt_sha256 text,independent_review_receipt_sha256 text,independent_frozen_test_receipt_sha256 text,exact_install_approval_receipt_sha256 text,repaired_capability_receipt_sha256 text,original_job_completed boolean,production_changed boolean);
CREATE TABLE reality_internal.owner_maintenance_independent_case_ci_v1(maintenance_id uuid,owner_id uuid,shift_id uuid,source_ref text,signed_repair_handoff_receipt_sha256 text,source_epoch_receipt_sha256 text,historical_failure_kind text,independently_reviewing_worker_run_id uuid,github_run_id bigint,github_job_id bigint,github_artifact_id bigint,github_artifact_digest text,corrected_release_sha text,frozen_test_blob_sha text,signed_case_spec_blob_sha text,signed_trigger_blob_sha text,independent_runner_blob_sha text,case_specific_ci_receipt_sha256 text,source_epoch_frozen_red_verified boolean,code_correction_green_verified boolean,original_customer_job_completed boolean,artifact_installation_authorized boolean,production_changed boolean,reviewed_at timestamptz);
CREATE TABLE reality_internal.owner_signed_maintenance_install_decisions_v1(maintenance_id uuid,owner_id uuid,shift_id uuid,approval_receipt_sha256 text,target_review_receipt_sha256 text,state text,installed_commit_sha text,candidate_source_blob_sha text,independent_postinstall_receipt_sha256 text,installed_at timestamptz,independently_verified_at timestamptz,independent_ci_run_id bigint,independent_vercel_check_id bigint);
INSERT INTO reality_internal.owner_maintenance_independent_case_ci_v1 SELECT public.fid(401),owner_id,shift_id,source_ref,public.fhash('a'),public.fhash('b'),'FROZEN_FAILURE',public.fid(402),10001,10002,10003,public.fhash('c'),repeat('a',40),repeat('b',40),repeat('c',40),repeat('d',40),repeat('e',40),NULL,true,true,false,false,false,clock_timestamp()-interval '3 minutes' FROM reality_internal.fixture_scope WHERE shift_id=public.fid(201);
UPDATE reality_internal.owner_maintenance_independent_case_ci_v1 ci SET case_specific_ci_receipt_sha256='sha256:'||encode(sha256(convert_to(
 ci.owner_id::text||'|'||ci.shift_id::text||'|'||ci.maintenance_id::text||'|'||ci.source_ref||'|'||ci.signed_repair_handoff_receipt_sha256||'|'||ci.source_epoch_receipt_sha256||'|'||ci.historical_failure_kind||'|'||ci.corrected_release_sha||'|'||ci.github_run_id::text||'|'||ci.github_job_id::text||'|'||ci.github_artifact_id::text||'|'||ci.github_artifact_digest||'|'||ci.frozen_test_blob_sha||'|'||ci.signed_case_spec_blob_sha||'|'||ci.signed_trigger_blob_sha||'|'||ci.independent_runner_blob_sha||'|EXACT_FROZEN_SOURCE_RED_GREEN_INDEPENDENTLY_RECHECKED','UTF8')),'hex');
INSERT INTO reality_internal.owner_signed_maintenance_install_decisions_v1 SELECT maintenance_id,owner_id,shift_id,public.fhash('d'),public.fhash('e'),'VERIFIED',repeat('f',40),repeat('1',40),
 'sha256:'||encode(sha256(convert_to('independent-signed-maintenance-postinstall-v1|'||maintenance_id::text||'|'||shift_id::text||'|'||public.fhash('d')||'|'||public.fhash('e')||'|'||case_specific_ci_receipt_sha256||'|'||repeat('f',40)||'|'||repeat('1',40)||'|10004|10005','UTF8')),'hex'),clock_timestamp()-interval '2 minutes',clock_timestamp()-interval '1 minute',10004,10005 FROM reality_internal.owner_maintenance_independent_case_ci_v1;
INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1 SELECT ci.maintenance_id,ci.owner_id,ci.shift_id,f.work_id,ci.source_ref,'INTERNAL_REPAIR_VERIFIED_CLOSED',ci.historical_failure_kind,public.fhash('1'),public.fhash('2'),ci.case_specific_ci_receipt_sha256,d.approval_receipt_sha256,d.independent_postinstall_receipt_sha256,false,false
 FROM reality_internal.owner_maintenance_independent_case_ci_v1 ci JOIN reality_internal.fixture_scope f ON f.shift_id=ci.shift_id JOIN reality_internal.owner_signed_maintenance_install_decisions_v1 d USING(maintenance_id);
GRANT SELECT,UPDATE ON reality_internal.owner_internal_maintenance_jobs_v1,reality_internal.owner_maintenance_independent_case_ci_v1,reality_internal.owner_signed_maintenance_install_decisions_v1 TO service_role;
SET LOCAL ROLE service_role;
DO $causal$DECLARE l jsonb;BEGIN
 l:=reality_internal.read_current_qualification_learning_v1(public.fid(202),public.fid(201),NULL,NULL,NULL);
 IF l#>>'{verified_recovery_learning,0,causal_scope}' IS DISTINCT FROM 'EXACT_FROZEN_FAILURE_REPRODUCED_AND_CORRECTED'
 OR l#>>'{verified_recovery_learning,0,signed_case_spec_blob_sha}' IS DISTINCT FROM repeat('c',40)
 OR l#>>'{verified_recovery_learning,0,current_applicability_verified}' IS DISTINCT FROM 'false'
 OR l#>>'{verified_recovery_learning,0,execution_authorized}' IS DISTINCT FROM 'false'
 OR l->'verified_learning' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'VERIFIED_RECOVERY_LEARNING_NOT_CONNECTED %',l;END IF;
 IF reality_internal.read_current_qualification_learning_v1(public.fid(102),public.fid(201),NULL,NULL,NULL) IS NOT NULL THEN RAISE EXCEPTION 'FOREIGN_RECOVERY_LEARNING';END IF;
 UPDATE reality_internal.owner_maintenance_independent_case_ci_v1 SET signed_case_spec_blob_sha=repeat('0',40);
 IF reality_internal.read_current_qualification_learning_v1(public.fid(202),public.fid(201),NULL,NULL,NULL) IS NOT NULL THEN RAISE EXCEPTION 'MISMATCHED_SIGNED_CASE_SPEC_LEARNED';END IF;
 UPDATE reality_internal.owner_maintenance_independent_case_ci_v1 SET signed_case_spec_blob_sha=repeat('c',40);
 UPDATE reality_internal.owner_signed_maintenance_install_decisions_v1 SET independent_postinstall_receipt_sha256=public.fhash('0');
 IF reality_internal.read_current_qualification_learning_v1(public.fid(202),public.fid(201),NULL,NULL,NULL) IS NOT NULL THEN RAISE EXCEPTION 'CORRUPTED_REPAIR_RECEIPT_LEARNED';END IF;
END $causal$;
RESET ROLE;
SELECT 'TERMINAL_PARENT_LEDGER_HISTORICAL_AND_FUTURE_ATOMICITY_VERIFIED';
ROLLBACK;
