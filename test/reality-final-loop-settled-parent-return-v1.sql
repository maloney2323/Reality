-- Disposable PostgreSQL regression: exercise the actual continuation reader
-- after original settlement makes the admission-only child digest unavailable.
BEGIN;
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $$;
CREATE SCHEMA reality_internal;
CREATE FUNCTION pg_temp.id(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$SELECT (lpad(n::text,8,'0')||'-1111-4111-8111-111111111111')::uuid$$;
CREATE FUNCTION pg_temp.h(n text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT 'sha256:'||repeat(n,64)$$;
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid,state text,capability_key text,shift_id uuid,owner_id uuid,provider_alias_observed_at timestamptz,claimed_at timestamptz,provider_alias_observed_deployment_id text,runtime_scope jsonb,release_sha text);
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb);
CREATE TABLE reality_internal.final_loop_child_approval_packets_v1(packet_id uuid,plan_id uuid,owner_id uuid,shift_id uuid,parent_original_work_id text,source_ref text,state text,authority_effect text,owner_approval_receipt_sha256 text,source_manifest_sha256 text,acceptance_contract_sha256 text);
CREATE TABLE reality_internal.final_loop_pr_source_plans_v1(plan_id uuid,owner_id uuid,shift_id uuid,parent_original_work_id text,source_ref text,source_manifest_sha256 text,source_head_sha text,proposed_scope_count int);
CREATE TABLE reality_internal.final_loop_child_review_work_v1(plan_id uuid,packet_id uuid,phase text,independent_review_receipt_sha256 text,scope_index int,child_work_id text);
CREATE TABLE reality_internal.final_loop_parent_integration_batches_v1(plan_id uuid,phase text,batch_index int,cross_scope_receipt_sha256 text);
CREATE TABLE reality_internal.final_loop_parent_deliveries_v1(delivery_id uuid,plan_id uuid,packet_id uuid,owner_id uuid,shift_id uuid,parent_original_work_id text,source_ref text,source_manifest_sha256 text,source_head_sha text,acceptance_contract_sha256 text,status text,settled_at timestamptz,original_settlement_receipt_id uuid,provider_comment_id bigint,provider_comment_url text,owner_approved_at timestamptz,owner_publication_receipt_sha256 text,cross_scope_receipt_sha256 text,delivery_body_sha256 text,independent_provider_body_sha256 text,independent_verifier_worker_run_id uuid,publisher_worker_run_id uuid,universe_goal_event_id uuid,universe_outcome_event_id uuid,publication_claim_id uuid);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz);
CREATE TABLE reality_internal.riley_pr_review_originals_v1(shift_id uuid,owner_id uuid,original_work_id text,source_ref text,phase text,settlement_receipt_id uuid,provider_comment_id bigint,provider_comment_url text,independent_provider_digest text);
CREATE TABLE public.universe_events(event_id uuid,continuity_root_id uuid,worldline_id uuid,parent_event_id uuid,event_kind text,entity_type text,epistemic_status text,payload jsonb,content_hash text);
CREATE TABLE reality_internal.fixture_guard(v jsonb);
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT v FROM reality_internal.fixture_guard$$;
CREATE FUNCTION public.reality_read_final_loop_child_recovery_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT jsonb_build_object('status','FINAL_LOOP_PARENT_CHILD_ACCEPTANCE_NOT_VERIFIED','independent_service_readback_verified',false)$$;
CREATE FUNCTION public.reality_continuity_canonical_json_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT $1::text$$;
\ir ../sql/reality-final-loop-settled-parent-return-v1.sql
DO $$
DECLARE w text:='work:'||repeat('a',32);src text:='https://github.com/maloney2323/Reality/pull/99';
 url text:='https://github.com/maloney2323/Reality/pull/99#issuecomment-123';
 goal jsonb; outcome jsonb; g jsonb; scope jsonb; s jsonb;
BEGIN
 scope:=jsonb_build_object('target_deployment_id','dpl_fixture','target_environment','CANONICAL_BENCHMARK_PREVIEW','exact_runtime_database_contract_verified',true,'independent_gateway_ci_verified',true,'independent_qualification_branch_verified',true,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,'plan_fingerprint','plan','source_ref',src,'original_work_id',w,'continuity_root_id',pg_temp.id(8),'continuity_head_sha256',pg_temp.h('1'),'continuity_revision',21,'qualifier_receipt_sha256',pg_temp.h('2'));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(pg_temp.id(7),'CLAIMED_ONCE','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM',pg_temp.id(2),pg_temp.id(4),clock_timestamp(),clock_timestamp()-interval '1 minute','dpl_fixture',scope,repeat('a',40));
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(pg_temp.id(2),pg_temp.id(4),'plan',clock_timestamp(),NULL,'infinity');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(pg_temp.id(2),pg_temp.id(4),'plan','ACTIVE',jsonb_build_array(jsonb_build_object('source_ref',src)));
 INSERT INTO reality_internal.final_loop_child_approval_packets_v1 VALUES(pg_temp.id(6),pg_temp.id(5),pg_temp.id(4),pg_temp.id(2),w,src,'EFFECT_RESERVED_RECONCILE_ONLY','READ_ONLY_INTERNAL_PR_REVIEW',pg_temp.h('3'),pg_temp.h('4'),pg_temp.h('5'));
 INSERT INTO reality_internal.final_loop_pr_source_plans_v1 VALUES(pg_temp.id(5),pg_temp.id(4),pg_temp.id(2),w,src,pg_temp.h('4'),repeat('b',40),1);
 INSERT INTO reality_internal.final_loop_child_review_work_v1 VALUES(pg_temp.id(5),pg_temp.id(6),'INDEPENDENTLY_VERIFIED',pg_temp.h('6'),0,'work:'||repeat('b',32));
 g:=jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',pg_temp.id(4),'shift_id',pg_temp.id(2),'continuity_root_id',pg_temp.id(8),'continuity_head_sha256',pg_temp.h('1'),'revision',21,'worldline_parent_links_verified',true,'unverified_handoffs',0,'execution_authorized',false,'production_changed',false,'obligations',jsonb_build_array(jsonb_build_object('original_work_id',w,'source_ref',src,'qualifier_receipt_sha256',pg_temp.h('2'),'continuity_identity_verified',true,'qualifier_digest_verified',true,'source_proof_verified',true,'independent_original_outcome_verified',false,'independent_child_receipt_readback',jsonb_build_array(jsonb_build_object('receipt',jsonb_build_object('independent_review_receipt_sha256',pg_temp.h('6')))))));
 INSERT INTO reality_internal.fixture_guard VALUES(g);
 INSERT INTO reality_internal.final_loop_parent_deliveries_v1 VALUES(pg_temp.id(10),pg_temp.id(5),pg_temp.id(6),pg_temp.id(4),pg_temp.id(2),w,src,pg_temp.h('4'),repeat('b',40),pg_temp.h('5'),'SETTLED',clock_timestamp(),pg_temp.id(11),123,url,clock_timestamp(),pg_temp.h('7'),pg_temp.h('8'),pg_temp.h('9'),pg_temp.h('9'),pg_temp.id(12),pg_temp.id(13),pg_temp.id(14),pg_temp.id(15),pg_temp.id(16));
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(pg_temp.id(12),'COMPLETED',clock_timestamp()),(pg_temp.id(13),'COMPLETED',clock_timestamp());
 INSERT INTO reality_internal.riley_pr_review_originals_v1 VALUES(pg_temp.id(2),pg_temp.id(4),w,src,'SETTLED',pg_temp.id(11),123,url,pg_temp.h('9'));
 goal:=jsonb_build_object('owner_id',pg_temp.id(4),'original_work_id',w,'acceptance_contract_sha256',pg_temp.h('5'));
 outcome:=goal||jsonb_build_object('schema','reality-final-loop-verified-pr-review-outcome-v1','shift_id',pg_temp.id(2),'source_ref',src,'source_head_sha',repeat('b',40),'source_manifest_sha256',pg_temp.h('4'),'provider_comment_url',url,'provider_comment_body_sha256',pg_temp.h('9'),'owner_publication_receipt_sha256',pg_temp.h('7'),'independent_cross_scope_receipt_sha256',pg_temp.h('8'),'independent_verifier_worker_run_id',pg_temp.id(12),'independent_outcome_verified',true,'original_job_completed',true,'production_changed',false);
 INSERT INTO public.universe_events VALUES(pg_temp.id(14),pg_temp.id(2),pg_temp.id(5),NULL,'WORK','goal','VERIFIED',goal,'goal'),(pg_temp.id(15),pg_temp.id(2),pg_temp.id(5),pg_temp.id(14),'OUTCOME','reality_final_loop_verified_original_outcome_v1','VERIFIED',outcome,encode(sha256(convert_to(outcome::text,'UTF8')),'hex'));
 s:=reality_internal.read_final_loop_parent_continuation_v1(pg_temp.id(7));
 IF s->>'stage' IS DISTINCT FROM 'RETURN' OR s->>'new_authority_granted' IS DISTINCT FROM 'false' OR s->>'original_job_completed' IS DISTINCT FROM 'false' OR s->>'verified_children' IS DISTINCT FROM '1' THEN RAISE EXCEPTION 'SETTLED_RETURN_NOT_QUALIFIED %',s;END IF;
 UPDATE reality_internal.final_loop_parent_deliveries_v1 SET independent_provider_body_sha256=pg_temp.h('0');
 IF reality_internal.read_final_loop_parent_continuation_v1(pg_temp.id(7)) IS NOT NULL THEN RAISE EXCEPTION 'WRONG_DIGEST_ALLOWED';END IF;
 UPDATE reality_internal.final_loop_parent_deliveries_v1 SET independent_provider_body_sha256=pg_temp.h('9'),independent_verifier_worker_run_id=pg_temp.id(13);
 IF reality_internal.read_final_loop_parent_continuation_v1(pg_temp.id(7)) IS NOT NULL THEN RAISE EXCEPTION 'SELF_VERIFICATION_ALLOWED';END IF;
 UPDATE reality_internal.final_loop_parent_deliveries_v1 SET independent_verifier_worker_run_id=pg_temp.id(12),status='AWAITING_EXACT_PUBLICATION_APPROVAL';
 IF reality_internal.read_final_loop_parent_continuation_v1(pg_temp.id(7)) IS NOT NULL THEN RAISE EXCEPTION 'UNSETTLED_ADMISSION_BYPASSED';END IF;
 UPDATE reality_internal.final_loop_parent_deliveries_v1 SET status='SETTLED';
 UPDATE reality_internal.final_loop_child_review_work_v1 SET phase='CLAIMED';
 IF reality_internal.read_final_loop_parent_continuation_v1(pg_temp.id(7)) IS NOT NULL THEN RAISE EXCEPTION 'MISSING_CHILD_PROOF_ALLOWED';END IF;
 UPDATE reality_internal.final_loop_child_review_work_v1 SET phase='INDEPENDENTLY_VERIFIED';
 INSERT INTO public.universe_events VALUES(pg_temp.id(17),pg_temp.id(8),pg_temp.id(8),pg_temp.id(18),'OUTCOME','reality_final_loop_verified_cross_worldline_return_v1','VERIFIED',jsonb_build_object('delivery_id',pg_temp.id(10)),'returned');
 IF reality_internal.read_final_loop_parent_continuation_v1(pg_temp.id(7)) IS NOT NULL THEN RAISE EXCEPTION 'DUPLICATE_RETURN_ALLOWED';END IF;
END $$;
SELECT 'SETTLED_PARENT_EVIDENCE_RETURN_VERIFIED_NO_REPLAY';
ROLLBACK;
