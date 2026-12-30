-- Disposable database only: exercise the actual existing signed incident claim
-- with a reserved parent effect. The parent reader/guard are fixture witnesses.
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

ALTER TABLE reality_internal.final_loop_parent_deliveries_v1 ADD COLUMN publication_claim_id uuid, ADD COLUMN publication_reserved_at timestamptz;
CREATE TABLE reality_internal.riley_pr_review_originals_v1(shift_id uuid,owner_id uuid,original_work_id text,source_ref text,phase text,provider_comment_id bigint,settlement_receipt_id uuid);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(worker_key text,claimed_at timestamptz,lease_expires_at timestamptz,released_at timestamptz);
CREATE TABLE reality_internal.governed_employee_shift_worker_pulses_v1(shift_id uuid,owner_id uuid,last_worker_status text,last_worker_seen_at timestamptz);
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(
 incident_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),owner_id uuid,shift_id uuid,kind text,evidence_key text,evidence_sha256 text,error_summary text,source_evidence jsonb,
 source_claim_id uuid,phase text,investigation_lease_id uuid,investigation_claimed_at timestamptz,investigation_attempts int,first_detected_at timestamptz DEFAULT clock_timestamp(),
 UNIQUE(owner_id,shift_id,kind,evidence_key));
CREATE FUNCTION public.reality_read_final_loop_claimed_parent_continuation_v1(p_shift_id uuid,p_event_id uuid,p_worker_run_id uuid) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','EXACT_PARENT_CONTINUATION_VERIFIED','stage','VERIFY','event_id',ev.event_id,'worker_run_id',ev.governed_wake_worker_run_id,
 'owner_id',ev.owner_id,'shift_id',ev.shift_id,'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_root_id',f.root,
 'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision,'release_claim_id',ev.release_continuation_claim_id,'release_sha',w.running_release_sha,
 'plan_id',d.plan_id,'source_head_sha',d.source_head_sha,'source_manifest_sha256',d.source_manifest_sha256,'acceptance_contract_sha256',d.acceptance_contract_sha256,
 'prior_receipt_sha256',ev.previous_receipt_sha256,'original_job_completed',false,'production_changed',false,'new_authority_granted',false)
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.fixture_scope f ON f.shift_id=ev.shift_id AND f.proof_ok
 JOIN reality_internal.final_loop_parent_deliveries_v1 d ON d.shift_id=ev.shift_id AND d.owner_id=ev.owner_id AND d.parent_original_work_id=ev.original_work_id
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=ev.governed_wake_worker_run_id
 WHERE ev.shift_id=p_shift_id AND ev.event_id=p_event_id AND ev.governed_wake_worker_run_id=p_worker_run_id AND ev.state='SHADOW_PENDING'
$$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id uuid) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',f.owner_id,'shift_id',f.shift_id,'continuity_root_id',f.root,'continuity_head_sha256',public.fhash('1'),'revision',1,
 'unverified_handoffs',0,'execution_authorized',false,'obligations',jsonb_build_array(jsonb_build_object('original_work_id',f.work_id,'source_ref',f.source_ref,
 'source_proof_verified',true,'continuity_identity_verified',true,'qualifier_digest_verified',true,'qualifier_receipt_sha256',public.fhash('2'),'independent_original_outcome_verified',false)))
 FROM reality_internal.fixture_scope f WHERE f.shift_id=p_shift_id
$$;
\ir ../sql/reality-final-loop-parent-uncertainty-investigation-v1.sql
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

SELECT public.seed_terminal_fixture(100,false);
UPDATE reality_internal.final_loop_parent_deliveries_v1 SET status='POST_RESERVED_RECONCILE_ONLY',original_settlement_receipt_id=NULL,provider_comment_id=NULL,publication_claim_id=public.fid(118),publication_reserved_at=clock_timestamp()-interval '20 seconds';
UPDATE reality_internal.final_loop_resume_events_v1 SET parent_continuation_stage='VERIFY',previous_receipt_sha256='sha256:'||encode(sha256(convert_to(public.fid(118)::text||'|'||public.fhash('7'),'UTF8')),'hex');
INSERT INTO reality_internal.riley_pr_review_originals_v1 SELECT shift_id,owner_id,parent_original_work_id,source_ref,'BLOCKED',NULL,NULL FROM reality_internal.final_loop_parent_deliveries_v1;
INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES('preview-governed-employee-shift-worker',clock_timestamp()-interval '5 minutes',clock_timestamp()+interval '1 minute',NULL);
INSERT INTO reality_internal.governed_employee_shift_worker_pulses_v1 SELECT shift_id,owner_id,'WAKE_RECEIVED',clock_timestamp() FROM reality_internal.fixture_scope;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal,public TO service_role;
DO $$BEGIN
 IF has_function_privilege('anon','public.reality_claim_next_shift_continuity_investigation_v1(uuid,uuid,uuid)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_claim_next_shift_continuity_investigation_v1(uuid,uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'PARENT_INVESTIGATION_EXPOSED';END IF;
END$$;
SET LOCAL ROLE service_role;
DO $$DECLARE r jsonb; BEGIN
 UPDATE reality_internal.fixture_scope SET proof_ok=false;
 r:=public.reality_claim_next_shift_continuity_investigation_v1(public.fid(101),public.fid(104),public.fid(106));
 IF r->>'status' IS DISTINCT FROM 'NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE' THEN RAISE EXCEPTION 'UNVERIFIED_PARENT_CLAIM_ACCEPTED %',r;END IF;
 UPDATE reality_internal.fixture_scope SET proof_ok=true;
 UPDATE reality_internal.final_loop_parent_deliveries_v1 SET status='SETTLED';
 r:=public.reality_claim_next_shift_continuity_investigation_v1(public.fid(101),public.fid(104),public.fid(106));
 IF r->>'status' IS DISTINCT FROM 'NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE' THEN RAISE EXCEPTION 'SETTLED_PARENT_REOPENED';END IF;
 UPDATE reality_internal.final_loop_parent_deliveries_v1 SET status='POST_RESERVED_RECONCILE_ONLY';
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp();
 r:=public.reality_claim_next_shift_continuity_investigation_v1(public.fid(101),public.fid(104),public.fid(106));
 IF r->>'status' IS DISTINCT FROM 'NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE' THEN RAISE EXCEPTION 'RELEASED_LEASE_ACCEPTED';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL;
 UPDATE reality_internal.final_loop_resume_events_v1 SET previous_receipt_sha256=public.fhash('0');
 r:=public.reality_claim_next_shift_continuity_investigation_v1(public.fid(101),public.fid(104),public.fid(106));
 IF r->>'status' IS DISTINCT FROM 'NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE' THEN RAISE EXCEPTION 'WRONG_RESERVATION_ACCEPTED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET previous_receipt_sha256='sha256:'||encode(sha256(convert_to(public.fid(118)::text||'|'||public.fhash('7'),'UTF8')),'hex');
 r:=public.reality_claim_next_shift_continuity_investigation_v1(public.fid(101),public.fid(104),public.fid(106));
 IF r->>'status' IS DISTINCT FROM 'SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED'
 OR r->>'model_inquiry_authorized' IS DISTINCT FROM 'true' OR r->>'execution_authorized' IS DISTINCT FROM 'false'
 OR r->'source_evidence'->>'publication_claim_id' IS DISTINCT FROM public.fid(118)::text
 OR r->'source_evidence'->>'provider_nonexecution_verified' IS DISTINCT FROM 'false'
 OR r->'source_evidence'->>'replay_authorized' IS DISTINCT FROM 'false'
 OR r->'source_evidence'->>'original_job_completed' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'PARENT_INVESTIGATION_HANDOFF_FAILED %',r;END IF;
 r:=public.reality_claim_next_shift_continuity_investigation_v1(public.fid(101),public.fid(104),public.fid(106));
 IF r->>'status' IS DISTINCT FROM 'NO_DETECTED_SHIFT_CONTINUITY_INCIDENT'
 OR (SELECT count(*) FROM reality_internal.owner_shift_continuity_incidents_v1)<>1
 OR (SELECT status FROM reality_internal.final_loop_parent_deliveries_v1)<>'POST_RESERVED_RECONCILE_ONLY'
 OR (SELECT state FROM reality_internal.final_loop_resume_events_v1)<>'SHADOW_PENDING'
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1)
 THEN RAISE EXCEPTION 'DUPLICATE_LEASE_OR_EFFECT_DRIFT';END IF;
END$$;
RESET ROLE;
SELECT 'PARENT_UNCERTAINTY_SAME_ORIGINAL_INVESTIGATION_NO_REPLAY_VERIFIED';
ROLLBACK;
