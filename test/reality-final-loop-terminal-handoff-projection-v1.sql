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

ALTER TABLE reality_internal.governed_employee_shifts_v1 ADD COLUMN planned_start_at timestamptz;
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1 ADD COLUMN mode text, ADD COLUMN source_scope jsonb;
CREATE TABLE reality_internal.riley_pr_review_originals_v1(shift_id uuid,owner_id uuid,original_work_id text,source_ref text,phase text,settlement_receipt_id uuid,provider_comment_id bigint,independent_provider_digest text);
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(owner_id uuid,intake_family text,source_ref text,intake_key text,reconciliation_receipt_sha256 text,reconciliation_checked_at timestamptz,reconciliation_next_action text,reconciliation_snapshot jsonb);
CREATE FUNCTION public.reality_read_owner_shift_execution_graph_v1(p_owner_id uuid,p_shift_id uuid) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED','owner_id',p_owner_id,'shift_id',p_shift_id,
 'plan_fingerprint',public.fhash('a'),'jobs',jsonb_build_array(
 jsonb_build_object('source_ref',f.source_ref,'original_work_id',f.work_id,'source_step_index',1,'original_kind','REAL_PR_REVIEW_ORIGINAL','phase','SETTLED','next_governed_action','INDEPENDENT_FINAL_PR_RECEIPT_READBACK','source_proof_sha256',public.fhash('a'),'independent_source_proof_verified',true),
 jsonb_build_object('source_ref',f.source_ref||'-open','original_work_id','work:'||repeat('9',32),'source_step_index',2,'original_kind','REAL_PR_REVIEW_ORIGINAL','phase','OPEN','next_governed_action','QUALIFY_SOURCE','source_proof_sha256',public.fhash('b'),'independent_source_proof_verified',true)))
 FROM reality_internal.fixture_scope f WHERE f.shift_id=p_shift_id AND f.owner_id=p_owner_id
$$;
-- Use the real envelope and terminal witness. The full shared guard's
-- cross-layer evidence dependencies are covered by existing suites; its
-- new projection is additionally subject to real installed readback.
\ir ../sql/reality-final-loop-terminal-handoff-projection-v1.sql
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
  returned:=jsonb_build_object('schema','reality-final-loop-cross-worldline-verified-return-v1','owner_id',ow,'shift_id',sh,'original_work_id',w,'source_ref',src,'delivery_id',delivery,'source_universe_outcome_event_id',outcome_id,'cross_scope_receipt_sha256',public.fhash('8'),'independent_parent_settlement_receipt_id',settlement,'independent_verifier_worker_run_id',verifier,'independent_outcome_verified',true,'original_job_completed',true,'effect_executed_by_this_return',false,'new_authority_granted',false,'production_changed',false);
  provenance:=jsonb_build_object('source','INDEPENDENT_PARENT_TO_CANONICAL_CONTINUITY_RECONCILIATION','continuity_spine',jsonb_build_object('prior_lineage_hash',repeat('1',64),'source_event_id',tail_id,'transformation_receipt_id',settlement));
  INSERT INTO public.universe_events VALUES(return_id,'OUTCOME','reality_final_loop_verified_cross_worldline_return_v1',plan,root,world,tail_id,started+interval '1 second',started+interval '1 second','VERIFIED',returned,'[]',provenance,encode(sha256(convert_to(returned::text,'UTF8')),'hex'),repeat('f',64));
 END IF;
END $$;

SELECT public.seed_terminal_fixture(100,true);
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_start_at=clock_timestamp()-interval '1 hour';
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',source_scope='[]'::jsonb;
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=clock_timestamp()+interval '7 hours';

UPDATE public.universe_events SET event_kind='RAW_SIGNAL' WHERE event_id=public.fid(114);
DO $$DECLARE sh uuid:=public.fid(101);BEGIN
 IF public.reality_read_current_final_loop_proof_envelope_v1(sh)->>'status' IS DISTINCT FROM 'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING' THEN RAISE EXCEPTION 'ACTIVE_FINITE_PROOF_READER_REJECTED';END IF;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=clock_timestamp()-interval '1 second';
 IF public.reality_read_current_final_loop_proof_envelope_v1(sh)->>'status' IS DISTINCT FROM 'FINAL_LOOP_NO_ACTIVE_AUTHORIZED_SHIFT' THEN RAISE EXCEPTION 'EXPIRED_PROOF_SCOPE_ACCEPTED';END IF;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=clock_timestamp()+interval '7 hours',planned_start_at=clock_timestamp()+interval '1 hour';
 IF public.reality_read_current_final_loop_proof_envelope_v1(sh)->>'status' IS DISTINCT FROM 'FINAL_LOOP_NO_ACTIVE_AUTHORIZED_SHIFT' THEN RAISE EXCEPTION 'FUTURE_PROOF_SCOPE_ACCEPTED';END IF;
 UPDATE reality_internal.governed_employee_shifts_v1 SET planned_start_at=clock_timestamp()-interval '1 hour';
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS';
 IF public.reality_read_current_final_loop_proof_envelope_v1(sh)->>'status' IS DISTINCT FROM 'FINAL_LOOP_NO_ACTIVE_AUTHORIZED_SHIFT' THEN RAISE EXCEPTION 'FINITE_MAINTENANCE_SCOPE_WIDENED';END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS';
END$$;
INSERT INTO reality_internal.riley_pr_review_originals_v1
 SELECT shift_id,owner_id,parent_original_work_id,source_ref,'SETTLED',original_settlement_receipt_id,provider_comment_id,delivery_body_sha256 FROM reality_internal.final_loop_parent_deliveries_v1;
INSERT INTO reality_internal.owner_continuity_qualification_routes_v1
 SELECT f.owner_id,'SIGNED_SHIFT_SOURCE',f.source_ref,'a',public.fhash('2'),clock_timestamp(),'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY',
 jsonb_build_object('unsatisfied_gates',jsonb_build_array('BUSINESS_ORIGINAL_WARRANT_MISMATCH')) FROM reality_internal.fixture_scope f
 UNION ALL
 SELECT f.owner_id,'SIGNED_SHIFT_SOURCE',f.source_ref||'-open','b',public.fhash('3'),clock_timestamp(),'QUALIFY_OPEN_WORK','{}'::jsonb FROM reality_internal.fixture_scope f;
ALTER TABLE reality_internal.final_loop_transition_receipts_v1 DROP CONSTRAINT final_loop_transition_receipts_v1_reason_code_check;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT ON ALL TABLES IN SCHEMA reality_internal,public TO service_role;
DO $$DECLARE p jsonb; f reality_internal.fixture_scope%rowtype; t reality_internal.final_loop_transition_receipts_v1%rowtype; h text; old_digest text; BEGIN
 SELECT * INTO f FROM reality_internal.fixture_scope LIMIT 1;
 p:=public.reality_read_current_final_loop_proof_envelope_v1(f.shift_id);
 IF jsonb_array_length(p->'governed_qualification_handoffs')<>2 OR p->>'revision'<>'1' THEN RAISE EXCEPTION 'PRE_TERMINAL_HANDOFF_MISSING %',p; END IF;
 INSERT INTO reality_internal.final_loop_transition_receipts_v1(shift_id,owner_id,original_work_id,source_ref,plan_fingerprint,frozen_shift_scope_sha256,continuity_root_id,continuity_head_sha256,expected_revision,worker_run_id,decision,reason_code,receipt_sha256)
 VALUES(f.shift_id,f.owner_id,f.work_id,f.source_ref,public.fhash('a'),p->>'frozen_shift_scope_sha256',f.root,public.fhash('1'),1,public.fid(104),'REFRESH','VERIFIED_TERMINAL_RETURN_RECONCILED',public.fhash('0')) RETURNING * INTO t;
 old_digest:='sha256:'||encode(sha256(convert_to(jsonb_build_object('shift_id',t.shift_id,'owner_id',t.owner_id,'original_work_id',t.original_work_id,'source_ref',t.source_ref,'plan_fingerprint',t.plan_fingerprint,'frozen_shift_scope_sha256',t.frozen_shift_scope_sha256,'continuity_root_id',t.continuity_root_id,'continuity_head_sha256',t.continuity_head_sha256,'expected_revision',t.expected_revision,'worker_run_id',t.worker_run_id,'decision',t.decision,'reason_code',t.reason_code)::text,'UTF8')),'hex');
 UPDATE reality_internal.final_loop_transition_receipts_v1 SET receipt_sha256=old_digest WHERE receipt_id=t.receipt_id;
 IF reality_internal.has_reconciled_final_loop_terminal_return_v1(f.shift_id,f.owner_id,f.work_id,f.source_ref,f.root,t.frozen_shift_scope_sha256,2) THEN RAISE EXCEPTION 'PENDING_EVENT_ACCEPTED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=clock_timestamp() WHERE event_id=public.fid(106);
 IF NOT reality_internal.has_reconciled_final_loop_terminal_return_v1(f.shift_id,f.owner_id,f.work_id,f.source_ref,f.root,t.frozen_shift_scope_sha256,2)
 THEN RAISE EXCEPTION 'TERMINAL_WITNESS_NOT_RECOGNIZED';END IF;
 p:=public.reality_read_current_final_loop_proof_envelope_v1(f.shift_id);
 IF jsonb_array_length(p->'governed_qualification_handoffs')<>1 OR (p->'governed_qualification_handoffs'->0->>'original_work_id') IS DISTINCT FROM ('work:'||repeat('9',32))
 OR jsonb_array_length(p->'jobs')<>2 OR p->>'revision'<>'2' OR p->>'execution_authorized'<>'false'
 THEN RAISE EXCEPTION 'TERMINAL_PROJECTION_OR_OPEN_HANDOFF_CHANGED %',p;END IF;
 IF reality_internal.has_reconciled_final_loop_terminal_return_v1(f.shift_id,public.fid(999),f.work_id,f.source_ref,f.root,t.frozen_shift_scope_sha256,2)
 OR reality_internal.has_reconciled_final_loop_terminal_return_v1(f.shift_id,f.owner_id,f.work_id,f.source_ref||'-foreign',f.root,t.frozen_shift_scope_sha256,2)
 OR reality_internal.has_reconciled_final_loop_terminal_return_v1(f.shift_id,f.owner_id,f.work_id,f.source_ref,f.root,t.frozen_shift_scope_sha256,1)
 THEN RAISE EXCEPTION 'FOREIGN_OR_UNADVANCED_RECEIPT_ACCEPTED';END IF;
 UPDATE reality_internal.final_loop_transition_receipts_v1 SET receipt_sha256=public.fhash('0') WHERE receipt_id=t.receipt_id;
 IF reality_internal.has_reconciled_final_loop_terminal_return_v1(f.shift_id,f.owner_id,f.work_id,f.source_ref,f.root,t.frozen_shift_scope_sha256,2) THEN RAISE EXCEPTION 'TAMPERED_RECEIPT_ACCEPTED';END IF;
 UPDATE reality_internal.final_loop_transition_receipts_v1 SET receipt_sha256=old_digest WHERE receipt_id=t.receipt_id;
 UPDATE public.universe_events SET epistemic_status='OBSERVED' WHERE event_id=public.fid(115);
 IF reality_internal.has_reconciled_final_loop_terminal_return_v1(f.shift_id,f.owner_id,f.work_id,f.source_ref,f.root,t.frozen_shift_scope_sha256,2) THEN RAISE EXCEPTION 'UNVERIFIED_OUTCOME_ACCEPTED';END IF;
 IF has_function_privilege('anon','reality_internal.has_reconciled_final_loop_terminal_return_v1(uuid,uuid,text,text,uuid,text,bigint)','EXECUTE')
 OR has_function_privilege('authenticated','reality_internal.has_reconciled_final_loop_terminal_return_v1(uuid,uuid,text,text,uuid,text,bigint)','EXECUTE') THEN RAISE EXCEPTION 'UNAUTHORIZED_TERMINAL_WITNESS_ACCESS';END IF;
END$$;
SELECT 'TERMINAL_HANDOFF_PROJECTION_AND_FAIL_CLOSED_WITNESS_VERIFIED';
ROLLBACK;
