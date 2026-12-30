
CREATE SCHEMA reality_internal;
-- Shared source contracts used by the reader and the continuation fixture.
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),shift_id uuid,owner_id uuid,
 original_work_id text,source_ref text,signal_kind text,source_receipt_sha256 text,
 previous_receipt_sha256 text,event_causality_sha256 text,continuity_head_sha256 text,
 continuity_revision bigint,signal_next_action text,release_continuation_claim_id uuid,
 state text DEFAULT 'SHADOW_PENDING',observed_at timestamptz,governed_wake_request_id bigint,
 governed_wake_worker_run_id uuid,governed_wake_queued_at timestamptz,predispatch_delivery_recovery_receipt jsonb,
 UNIQUE(release_continuation_claim_id,continuity_revision));
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,worker_stage text,started_at timestamptz,finished_at timestamptz,interrupted_evidence_failure_v1 jsonb);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id uuid,owner_id uuid,shift_id uuid,
 release_claim_id uuid,operating_lane text,release_receipt_sha256 text,worker_lease_id uuid,running_release_sha text,registered_capabilities text[]);
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(incident_id uuid,owner_id uuid,shift_id uuid,
 evidence_sha256 text,phase text,investigation_attempts integer,investigation_lease_id uuid,investigation_receipt_sha256 text,kind text,evidence_key text,source_evidence jsonb,source_claim_id uuid,
 investigated_at timestamptz,model_response_id text,assigned_employee text,independent_reviewer text,
 diagnosis text,proposed_upgrade text,independent_test_requirement text,limitations text);
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(
 owner_id uuid,source_ref text,intake_family text,intake_key text,
 reconciliation_checked_at timestamptz,reconciliation_receipt_sha256 text,
 reconciliation_snapshot jsonb,reconciliation_next_action text);
CREATE TABLE reality_internal.final_loop_pr_source_plans_v1(
 plan_id uuid,owner_id uuid,shift_id uuid,source_ref text,source_proof_sha256 text,
 source_head_sha text,parent_original_work_id text,plan_fingerprint text);
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,
 closed_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz,status text);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,state text,mode text,
 authorized_at timestamptz,source_scope jsonb);
CREATE TABLE reality_internal.riley_pr_review_originals_v1(
 shift_id uuid,owner_id uuid,original_work_id text,source_ref text,source_proof_sha256 text,
 phase text,attempts int,model_response_id text,review_body text,provider_comment_id text,settlement_receipt_id uuid);
CREATE TABLE reality_internal.governed_employee_shift_steps_v1(
 shift_id uuid,step_index int,source_ref text,proof_sha256 text,state text);
CREATE FUNCTION public.fid(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $f$
 SELECT ('00000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid
$f$;
CREATE FUNCTION public.fhash(c text) RETURNS text LANGUAGE sql IMMUTABLE AS $f$
 SELECT 'sha256:'||repeat(c,64)
$f$;
CREATE FUNCTION reality_internal.final_loop_pr_review_acceptance_digest_v1(p uuid)
 RETURNS text LANGUAGE sql AS $f$ SELECT public.fhash('a') WHERE p=public.fid(3) $f$;
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(p uuid)
 RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
 'owner_id',public.fid(1),'shift_id',public.fid(2),'continuity_root_id',public.fid(4),
 'continuity_head_sha256',public.fhash('b'),'revision',2,'independent_owner_scope_verified',true,
 'execution_authorized',false,'jobs',jsonb_build_array(jsonb_build_object(
 'source_ref',s.source_ref,'original_work_id',s.parent_original_work_id,
 'source_proof_sha256',s.source_proof_sha256,'independent_source_proof_verified',true,'source_phase','BLOCKED')))
 FROM reality_internal.final_loop_pr_source_plans_v1 s WHERE s.shift_id=p
$f$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(p uuid)
 RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('owner_id',public.fid(1),'shift_id',public.fid(2),'continuity_root_id',public.fid(4),
 'continuity_head_sha256',public.fhash('b'),'revision',2,'first_signal_anchor_verified',true,
 'execution_authorized',false,'shift_signal_anchor',jsonb_build_object('event_id',public.fid(5)))
 WHERE p=public.fid(2)
$f$;
INSERT INTO reality_internal.final_loop_pr_source_plans_v1 VALUES
 (public.fid(3),public.fid(1),public.fid(2),'https://github.com/example/repo/pull/1',public.fhash('c'),repeat('d',40),'work:'||repeat('e',32),public.fhash('f'));
INSERT INTO reality_internal.governed_employee_shifts_v1(shift_id,owner_id,plan_fingerprint,authorized_at,closed_at,planned_start_at,planned_end_at,status) VALUES
 (public.fid(2),public.fid(1),public.fhash('f'),now()-interval '1 hour',null,now()-interval '1 hour',now()+interval '1 hour','AWAITING_EXACT_ORIGINAL_WORK');
INSERT INTO reality_internal.governed_employee_completion_warrants_v1(shift_id,owner_id,plan_fingerprint,state,mode,authorized_at,source_scope) VALUES
 (public.fid(2),public.fid(1),public.fhash('f'),'ACTIVE','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',now()-interval '1 hour',
 '[{"source_ref":"https://github.com/example/repo/pull/1","step_index":2}]');
INSERT INTO reality_internal.riley_pr_review_originals_v1
 SELECT shift_id,owner_id,parent_original_work_id,source_ref,source_proof_sha256,'BLOCKED',0,null,null,null,null
 FROM reality_internal.final_loop_pr_source_plans_v1;
INSERT INTO reality_internal.governed_employee_shift_steps_v1
 SELECT shift_id,2,source_ref,source_proof_sha256,'SOURCE_CHECKED' FROM reality_internal.final_loop_pr_source_plans_v1;
INSERT INTO reality_internal.owner_continuity_qualification_routes_v1
 SELECT owner_id,source_ref,'SIGNED_SHIFT_SOURCE',shift_id::text||':2',now(),null,
 jsonb_build_object('schema','reality-governed-qualifier-cross-layer-proof-v1','owner_id',owner_id,'shift_id',shift_id,
 'plan_id',plan_id,'source_ref',source_ref,'original_candidate_work_id',parent_original_work_id,
 'source_head_sha',source_head_sha,'source_proof_bound',true,'lineage_packet_found',false,
 'expected_acceptance_contract_sha256',public.fhash('a'),'warrant_mode','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
 'exact_goal_event_verified',false,'exact_acceptance_approval_verified',false,'original_final_receipt_verified',false,
 'execution_authorized',false,'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY',
 'unsatisfied_gates',jsonb_build_array('SOURCE_LINEAGE_UNVERIFIED','OWNER_GOAL_ACCEPTANCE_EVENT_MISSING','EXACT_ACCEPTANCE_APPROVAL_MISSING')),
 'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
 FROM reality_internal.final_loop_pr_source_plans_v1;
CREATE FUNCTION public.refresh_fixture_digest() RETURNS void LANGUAGE sql AS $f$
 UPDATE reality_internal.owner_continuity_qualification_routes_v1
 SET reconciliation_receipt_sha256='sha256:'||encode(sha256(convert_to(reconciliation_snapshot::text,'UTF8')),'hex')
$f$;
SELECT refresh_fixture_digest();
