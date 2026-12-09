import {readFileSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import assert from 'node:assert/strict';

// Compile the actual candidate read adapter in an ephemeral database. The
// surrounding proof readers are deliberately bounded fixtures, not live proof.
const candidate=readFileSync(new URL('../sql/reality-final-loop-qualifier-architecture-recovery-connection-v1.sql',import.meta.url),'utf8');
const demand=candidate.match(/CREATE OR REPLACE FUNCTION reality_internal\.read_qualifier_architecture_recovery_demand_v1\(p_shift_id uuid\)[\s\S]+?\$demand\$;/)?.[0];
assert.ok(demand,'candidate diagnostic reader missing');
const fixture=`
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
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES
 (public.fid(2),public.fid(1),public.fhash('f'),now()-interval '1 hour',null,now()-interval '1 hour',now()+interval '1 hour','AWAITING_EXACT_ORIGINAL_WORK');
INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES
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
`;
const diagnosticReader=candidate.match(/CREATE OR REPLACE FUNCTION public\.reality_read_qualifier_architecture_diagnostic_v1\(p_shift_id uuid\)[\s\S]+?\$diagnostic\$;/)?.[0];
assert.ok(diagnosticReader,'candidate release-scope reader missing');
const checks=`
BEGIN;
CREATE TABLE reality_internal.completed_review_fixture(owner_id uuid,shift_id uuid,original_work_id text,source_ref text,proof jsonb);
CREATE FUNCTION reality_internal.read_completed_pinned_builder_review_input_v1(uuid,uuid,text,text)
RETURNS jsonb LANGUAGE sql AS $f$
 SELECT proof FROM reality_internal.completed_review_fixture r
 WHERE r.owner_id=$1 AND r.shift_id=$2 AND r.original_work_id=$3 AND r.source_ref=$4
$f$;
INSERT INTO reality_internal.completed_review_fixture
 SELECT owner_id,shift_id,parent_original_work_id,source_ref,
 jsonb_build_object('status','PINNED_HISTORICAL_SOURCE_REOBSERVED','owner_id',owner_id,'shift_id',shift_id,
  'original_work_id',parent_original_work_id,'source_ref',source_ref,'continuity_root_id',public.fid(4),
  'continuity_head_sha256',public.fhash('b'),'continuity_revision',2,'historical_source_verified',true,
  'current_execution_target_qualified',false,'execution_authorized',false,'replay_authorized',false,
  'review_receipt_sha256',public.fhash('8')) FROM reality_internal.final_loop_pr_source_plans_v1;
UPDATE reality_internal.owner_continuity_qualification_routes_v1 r SET reconciliation_snapshot=r.reconciliation_snapshot||
 jsonb_build_object('historical_diagnostic_review_input',f.proof)
 FROM reality_internal.completed_review_fixture f WHERE f.owner_id=r.owner_id AND f.source_ref=r.source_ref;
SELECT refresh_fixture_digest();
${diagnosticReader}
DO $source_check$ DECLARE p jsonb; receipt jsonb; signed jsonb; BEGIN
 p:=public.reality_read_qualifier_architecture_diagnostic_v1(public.fid(2));
 IF NOT coalesce(p @> jsonb_build_object('status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED',
  'shift_id',public.fid(2),'original_work_id','work:'||repeat('e',32),'historical_review_receipt_sha256',public.fhash('8'),
  'current_execution_target_qualified',false,'investigation_authorized',false,'execution_authorized',false,
  'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY','replay_authorized',false),false)
 THEN RAISE EXCEPTION 'COMPLETED_PINNED_REVIEW_DID_NOT_SELECT_CURRENT_SOURCE_CHECK: %',p;END IF;
 receipt:=jsonb_build_object(
   'status','EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN','canonical_source_receipt_recorded',true,
   'owner_id',p->'owner_id','shift_id',p->'shift_id','original_work_id',p->'original_work_id','source_ref',p->'source_ref',
   'continuity_root_id',p->'continuity_root_id','continuity_head_sha256',p->'continuity_head_sha256',
   'continuity_revision',p->'continuity_revision','target_current_source_head_sha',p->'target_current_source_head_sha',
   'historical_review_receipt_sha256',p->'historical_review_receipt_sha256','observed_source_head_sha',p->'target_current_source_head_sha',
   'current_execution_target_qualified',false,'investigation_authorized',false,'execution_authorized',false,
   'installation_authorized',false,'replay_authorized',false,'original_job_completed',false,'production_changed',false);
 signed:=receipt||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(receipt::text,'UTF8')),'hex'));
 UPDATE reality_internal.owner_continuity_qualification_routes_v1
 SET reconciliation_snapshot=reconciliation_snapshot||jsonb_build_object('current_source_verification_input',signed);
 PERFORM public.refresh_fixture_digest();
 p:=public.reality_read_qualifier_architecture_diagnostic_v1(public.fid(2));
 IF p->'verified_current_source_return' IS DISTINCT FROM signed
 THEN RAISE EXCEPTION 'CURRENT_SOURCE_RETURN_NOT_CONSUMED_BY_RELEASE_DIRECTION: %',p;END IF;
 receipt:=receipt||jsonb_build_object('original_work_id','work:'||repeat('1',32));
 signed:=receipt||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(receipt::text,'UTF8')),'hex'));
 UPDATE reality_internal.owner_continuity_qualification_routes_v1
 SET reconciliation_snapshot=reconciliation_snapshot||jsonb_build_object('current_source_verification_input',signed);
 PERFORM public.refresh_fixture_digest();
 IF public.reality_read_qualifier_architecture_diagnostic_v1(public.fid(2)) ? 'verified_current_source_return'
 THEN RAISE EXCEPTION 'FOREIGN_CURRENT_SOURCE_RETURN_ACCEPTED';END IF;
 UPDATE reality_internal.owner_continuity_qualification_routes_v1
 SET reconciliation_snapshot=jsonb_set(reconciliation_snapshot,'{historical_diagnostic_review_input,continuity_revision}','3');
 PERFORM public.refresh_fixture_digest();
 IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2))
  WHERE source_evidence ? 'historical_diagnostic_review_input')
 THEN RAISE EXCEPTION 'STALE_PINNED_REVIEW_ESCAPED_CURRENT_SOURCE_FENCE';END IF;
END $source_check$;
ROLLBACK;

DO $test$ DECLARE d jsonb; BEGIN
 SELECT source_evidence INTO STRICT d FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2));
 IF d->>'diagnostic_scope' IS DISTINCT FROM 'EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY'
 OR d->>'exact_goal_event_verified' IS DISTINCT FROM 'false'
 OR d->>'exact_acceptance_approval_verified' IS DISTINCT FROM 'false'
 OR d->>'investigation_only' IS DISTINCT FROM 'true'
 OR d->>'execution_authorized' IS DISTINCT FROM 'false'
 OR d->>'installation_authorized' IS DISTINCT FROM 'false'
 OR d->>'replay_authorized' IS DISTINCT FROM 'false'
 OR d->>'original_job_completed' IS DISTINCT FROM 'false'
 OR d->>'signal_integrity_state' IS DISTINCT FROM 'INDETERMINATE_MISSING_EVIDENCE'
 OR d->>'raw_original_intent_preserved' IS NOT NULL
 OR d->'signal_origin_anchor'->>'event_id' IS DISTINCT FROM public.fid(5)::text
 THEN RAISE EXCEPTION 'DIAGNOSTIC_SCOPE_OR_SIGNAL_BOUNDARY_INVALID: %',d; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(99)))
 THEN RAISE EXCEPTION 'FOREIGN_SHIFT_DIAGNOSTIC'; END IF;
END $test$;
BEGIN;
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope='[]';
DO $$BEGIN IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2))) THEN RAISE EXCEPTION 'UNSCOPED_DIAGNOSTIC';END IF;END$$;
ROLLBACK;
BEGIN;
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
DO $$BEGIN IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2))) THEN RAISE EXCEPTION 'REVOKED_DIAGNOSTIC';END IF;END$$;
ROLLBACK;
BEGIN;
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at=now()-interval '1 second';
DO $$BEGIN IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2))) THEN RAISE EXCEPTION 'EXPIRED_SHIFT_DIAGNOSTIC';END IF;END$$;
ROLLBACK;
BEGIN;
UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_snapshot=jsonb_set(reconciliation_snapshot,'{expected_acceptance_contract_sha256}',to_jsonb(public.fhash('0')));
SELECT refresh_fixture_digest();
DO $$BEGIN IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2))) THEN RAISE EXCEPTION 'WRONG_ACCEPTANCE_DIGEST_DIAGNOSTIC';END IF;END$$;
ROLLBACK;
BEGIN;
UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_checked_at=now()-interval '21 minutes';
DO $$BEGIN IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2))) THEN RAISE EXCEPTION 'STALE_DIAGNOSTIC';END IF;END$$;
ROLLBACK;
BEGIN;
UPDATE reality_internal.riley_pr_review_originals_v1 SET settlement_receipt_id=public.fid(8);
DO $$BEGIN IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2))) THEN RAISE EXCEPTION 'SETTLED_DIAGNOSTIC';END IF;END$$;
ROLLBACK;
BEGIN;
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS';
UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_snapshot=jsonb_set(reconciliation_snapshot,'{warrant_mode}','"UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS"');
SELECT refresh_fixture_digest();
DO $$BEGIN IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2))) THEN RAISE EXCEPTION 'UNAPPROVED_BUSINESS_DIAGNOSTIC';END IF;END$$;
UPDATE reality_internal.owner_continuity_qualification_routes_v1
 SET reconciliation_snapshot=reconciliation_snapshot||'{"exact_goal_event_verified":true,"exact_acceptance_approval_verified":true}'::jsonb;
SELECT refresh_fixture_digest();
DO $$DECLARE d jsonb;BEGIN
 SELECT source_evidence INTO STRICT d FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2));
 IF d->>'diagnostic_scope' IS DISTINCT FROM 'EXISTING_ACCEPTED_REVIEW_INVESTIGATION_ONLY'
 OR d->>'execution_authorized' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'ACCEPTED_REVIEW_REGRESSION';END IF;
END$$;
ROLLBACK;

-- An interruption is investigation evidence only, not an execution or replay grant.
BEGIN;
DO $test$ DECLARE base record; detail jsonb; receipt jsonb; src jsonb; d jsonb; n int; BEGIN
 SELECT * INTO STRICT base FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2));
 detail:=jsonb_build_object('run_id',public.fid(60),'event_id',public.fid(61),
 'release_receipt_sha256',public.fhash('7'),'event_causality_sha256',public.fhash('8'));
 receipt:=detail||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(detail::text,'UTF8')),'hex'));
 src:=base.source_evidence||jsonb_build_object('blocker_code','LEASE_EXPIRED_UNSETTLED',
 'prior_qualified_demand_key',base.evidence_key,'interrupted_operation_receipt',receipt,
 'worker_outcome','OUTCOME_UNKNOWN','provider_outcome_verified',false,'provider_nonexecution_verified',false,
 'prior_attempt_cannot_commit',false,'new_attempt_authorized',false);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,worker_stage,started_at,finished_at,interrupted_evidence_failure_v1)
 VALUES(public.fid(60),'FAILED','SHIFT_DB_BOUNDARY',now()-interval '10 minutes',now(),receipt);
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id,owner_id,shift_id,release_claim_id,operating_lane,release_receipt_sha256,worker_lease_id,running_release_sha)
 VALUES(public.fid(60),base.owner_id,base.shift_id,public.fid(62),'NORMAL_SIGNED_SHIFT',public.fhash('7'),public.fid(63),repeat('d',40));
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,shift_id,owner_id,original_work_id,source_ref,event_causality_sha256,governed_wake_worker_run_id,release_continuation_claim_id)
 VALUES(public.fid(61),base.shift_id,base.owner_id,base.source_evidence->>'original_work_id',base.source_evidence->>'source_ref',public.fhash('8'),public.fid(60),public.fid(62));
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(incident_id,owner_id,shift_id,evidence_sha256,phase,investigation_attempts,kind,evidence_key,source_evidence,source_claim_id)
 VALUES(public.fid(64),base.owner_id,base.shift_id,'sha256:'||encode(sha256(convert_to(src::text,'UTF8')),'hex'),'DETECTED',0,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED','fixture-interruption',src,public.fid(63));
 SELECT source_evidence INTO STRICT d FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2)) WHERE evidence_key='fixture-interruption';
 IF d->>'worker_outcome' IS DISTINCT FROM 'OUTCOME_UNKNOWN' OR d->>'execution_authorized' IS DISTINCT FROM 'false' OR d->>'replay_authorized' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'INTERRUPTION_AUTHORITY_LEAK'; END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET interrupted_evidence_failure_v1=receipt||'{"receipt_sha256":"tampered"}'::jsonb WHERE run_id=public.fid(60);
 SELECT count(*) INTO n FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2)) WHERE evidence_key='fixture-interruption';
 IF n<>0 THEN RAISE EXCEPTION 'TAMPERED_INTERRUPTION_ACCEPTED';END IF;
END $test$;
ROLLBACK;

-- Reproduce the observed investigation + expired acknowledgement boundary.
-- The acknowledgement incident remains durable; it must not replace the
-- hash-bound observed investigation with a duplicate diagnostic demand.
BEGIN;
DO $test$ DECLARE base record; detail jsonb; receipt jsonb; src jsonb; investigation_hash text; evidence_hash text; BEGIN
 SELECT * INTO STRICT base FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2));
 evidence_hash:='sha256:'||encode(sha256(convert_to(base.source_evidence::text,'UTF8')),'hex');
 investigation_hash:='sha256:'||encode(sha256(convert_to(jsonb_build_object(
  'owner_id',base.owner_id,'incident_id',public.fid(70),'evidence_sha256',evidence_hash,
  'model_response_id','resp_fixture','assigned_employee','investigator','reviewer','independent-reviewer',
  'diagnosis','fixture diagnosis','proposed_upgrade','fixture correction',
  'required_independent_test','fixture independent test','limitations','no effect inferred',
  'new_original_jobs_created',0,'installation_authorized',false)::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1
 (incident_id,owner_id,shift_id,evidence_sha256,phase,investigation_attempts,investigation_receipt_sha256,
  kind,evidence_key,source_evidence,investigated_at,model_response_id,assigned_employee,independent_reviewer,
  diagnosis,proposed_upgrade,independent_test_requirement,limitations)
 VALUES(public.fid(70),base.owner_id,base.shift_id,evidence_hash,'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',1,
  investigation_hash,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',base.evidence_key,base.source_evidence,
  now()-interval '5 minutes','resp_fixture','investigator','independent-reviewer',
  'fixture diagnosis','fixture correction','fixture independent test','no effect inferred');
 detail:=jsonb_build_object('run_id',public.fid(71),'event_id',public.fid(72),
  'release_receipt_sha256',public.fhash('7'),'event_causality_sha256',public.fhash('8'),
  'event_state','SHADOW_OBSERVED','source_receipt_sha256',evidence_hash,
  'previous_receipt_sha256',base.source_evidence->>'qualifier_receipt_sha256',
  'release_claim_id',public.fid(73),'lease_claim_id',public.fid(74),'lease_expires_at',now()-interval '2 minutes',
  'provider_outcome_verified',false,'replay_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 receipt:=detail||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(detail::text,'UTF8')),'hex'));
 src:=base.source_evidence||jsonb_build_object('blocker_code','LEASE_EXPIRED_UNSETTLED',
  'prior_qualified_demand_key',base.evidence_key,'interrupted_operation_receipt',receipt,
  'worker_outcome','OUTCOME_UNKNOWN','provider_outcome_verified',false,'provider_nonexecution_verified',false,
  'prior_attempt_cannot_commit',false,'new_attempt_authorized',false);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,worker_stage,started_at,finished_at,interrupted_evidence_failure_v1)
 VALUES(public.fid(71),'FAILED','SHIFT_DB_BOUNDARY',now()-interval '6 minutes',now(),receipt);
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1
 (worker_run_id,owner_id,shift_id,release_claim_id,operating_lane,release_receipt_sha256,worker_lease_id,running_release_sha,registered_capabilities)
 VALUES(public.fid(71),base.owner_id,base.shift_id,public.fid(73),'NORMAL_SIGNED_SHIFT',public.fhash('7'),public.fid(74),repeat('d',40),
  ARRAY['REQUALIFY_EXISTING_CONTINUITY_SOURCE']);
 INSERT INTO reality_internal.final_loop_resume_events_v1
 (event_id,shift_id,owner_id,original_work_id,source_ref,event_causality_sha256,governed_wake_worker_run_id,release_continuation_claim_id,
  signal_kind,state,observed_at,source_receipt_sha256,previous_receipt_sha256)
 VALUES(public.fid(72),base.shift_id,base.owner_id,base.source_evidence->>'original_work_id',base.source_evidence->>'source_ref',
  public.fhash('8'),public.fid(71),public.fid(73),'QUALIFIER_DIAGNOSTIC_DEMAND','SHADOW_OBSERVED',now()-interval '4 minutes',
  evidence_hash,base.source_evidence->>'qualifier_receipt_sha256');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1
 (incident_id,owner_id,shift_id,evidence_sha256,phase,investigation_attempts,kind,evidence_key,source_evidence,source_claim_id)
 VALUES(public.fid(75),base.owner_id,base.shift_id,'sha256:'||encode(sha256(convert_to(src::text,'UTF8')),'hex'),
  'DETECTED',0,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED','fixture-ack-only',src,public.fid(74));
 IF EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2)) WHERE evidence_key='fixture-ack-only')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2)) WHERE evidence_key=base.evidence_key)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE incident_id=public.fid(75) AND phase='DETECTED')
 THEN RAISE EXCEPTION 'OBSERVED_ACKNOWLEDGEMENT_LOSS_REPLACED_OR_ERASED_ORIGINAL';END IF;
 -- A tampered investigation must never suppress an actual unresolved incident.
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_receipt_sha256=public.fhash('0') WHERE incident_id=public.fid(70);
 IF NOT EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2)) WHERE evidence_key='fixture-ack-only')
 THEN RAISE EXCEPTION 'TAMPERED_OBSERVED_INVESTIGATION_SUPPRESSED_RECOVERY';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_receipt_sha256=investigation_hash WHERE incident_id=public.fid(70);
 UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET registered_capabilities=ARRAY['UNRELATED_CAPABILITY'] WHERE worker_run_id=public.fid(71);
 IF NOT EXISTS(SELECT 1 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(public.fid(2)) WHERE evidence_key='fixture-ack-only')
 THEN RAISE EXCEPTION 'UNRELATED_CAPABILITY_SUPPRESSED_RECOVERY';END IF;
END $test$;
ROLLBACK;

SELECT 'DIAGNOSTIC_DEMAND_FIXTURE_PASSED' AS result;
`;
const result=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:fixture+'\n'+demand+'\n'+checks,encoding:'utf8'});
if(result.stdout)process.stdout.write(result.stdout);
if(result.stderr)process.stderr.write(result.stderr);
assert.equal(result.status,0,'ephemeral diagnostic demand fixture failed');
assert.match(result.stdout,/DIAGNOSTIC_DEMAND_FIXTURE_PASSED/);

// Exercise the actual stage adapter against an isolated pre-claim failure.
// The release reader is a fixture; this test grants no runtime authority.
const stage=candidate.match(/CREATE OR REPLACE FUNCTION reality_internal\.stage_qualifier_diagnostic_event_v1\(p_release_claim uuid\)[\s\S]+?\$stage_diagnostic\$;/)?.[0];
assert.ok(stage,'diagnostic continuation adapter missing');
const failedRetryReader=candidate.match(/CREATE OR REPLACE FUNCTION reality_internal\.read_failed_qualifier_diagnostic_retry_v1\(p_release_claim uuid\)[\s\S]+?\$failed_diagnostic_retry\$;/)?.[0];
assert.ok(failedRetryReader,'failed diagnostic retry proof reader missing');
const continuationFixture= 
`
BEGIN;
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 shift_id uuid,owner_id uuid,original_work_id text,source_ref text,condition_kind text,
 subscribed_receipt_sha256 text,continuity_head_sha256 text,continuity_revision bigint,
 next_qualified_action text,unresolved_proof_gates jsonb,proposed_transition text,state text,
 UNIQUE(shift_id,original_work_id,condition_kind));



CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid,owner_id uuid,shift_id uuid,release_sha text,
 state text,capability_key text,runtime_scope jsonb,prepared_at timestamptz,provider_alias_observed_at timestamptz,
 claimed_at timestamptz,independent_ci_run_id bigint,independent_isolation_proof_sha256 text);

CREATE SCHEMA IF NOT EXISTS net;
CREATE TABLE net._http_response(id bigint,status_code integer,timed_out boolean,error_msg text,content text,created timestamptz);
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN release_ref text, ADD COLUMN previous_release_sha text, ADD COLUMN previous_release_ref text,
 ADD COLUMN scheduled_alias text, ADD COLUMN provider_alias_observed_deployment_id text, ADD COLUMN activation_dispatch jsonb;
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 ADD COLUMN investigation_claimed_at timestamptz,
 ADD COLUMN next_investigation_at timestamptz, ADD COLUMN investigation_failure_history jsonb DEFAULT '[]'::jsonb;
CREATE TABLE reality_internal.final_loop_transition_receipts_v1(worker_run_id uuid);
CREATE TABLE reality_internal.final_loop_child_review_work_v1(claimant_worker_run_id uuid,canonical_verify_invocation_run_id uuid,independent_verifier_run_id uuid);
CREATE FUNCTION reality_internal.read_qualifier_diagnostic_release_v1(p uuid) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id','work:'||repeat('e',32),
 'source_ref','https://github.com/example/repo/pull/1','continuity_head_sha256',public.fhash('b'),
 'continuity_revision',2,'qualifier_receipt_sha256',public.fhash('a'),'diagnostic_evidence_sha256',public.fhash('c'),
 'diagnostic_incident_id',public.fid(40),'release_sha',a.release_sha)
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.claim_id=p AND a.state='CLAIMED_ONCE'
$f$;
INSERT INTO reality_internal.governed_worker_release_approvals_v1
 SELECT public.fid(n),public.fid(1),public.fid(2),repeat(ch,40),'CLAIMED_ONCE','REQUALIFY_EXISTING_CONTINUITY_SOURCE',
 jsonb_build_object('diagnostic_incident_id',public.fid(40),'diagnostic_evidence_sha256',public.fhash('c')),
 now()-age,now()-age,now()-age,n,public.fhash('d')
 FROM (VALUES(10,'a',interval '10 minutes'),(11,'b',interval '1 minute'),(12,'c',interval '30 seconds'),(13,'a',interval '30 seconds')) s(n,ch,age);
INSERT INTO reality_internal.owner_shift_continuity_incidents_v1 VALUES(public.fid(40),public.fid(1),public.fid(2),public.fhash('c'),'DETECTED',0,NULL,NULL);
INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(public.fid(30),'FAILED','EXACT_QUALIFIER_DIAGNOSTIC_INVESTIGATION',now()-interval '4 minutes',now()-interval '3 minutes');
INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(public.fid(30),public.fid(1),public.fid(2),public.fid(10),'NORMAL_SIGNED_SHIFT',public.fhash('d'),public.fid(31),repeat('a',40));
INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(public.fid(31),'preview-governed-employee-shift-worker',now()-interval '2 minutes',now()-interval '2 minutes');
`;
const continuationChecks=
`
DO $test$ DECLARE old_id uuid; fresh uuid; third uuid; evidence jsonb; BEGIN
 old_id:=reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(10));
 IF old_id IS NULL THEN RAISE EXCEPTION 'INITIAL_DEMAND_NOT_STAGED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_request_id=90,
  governed_wake_worker_run_id=public.fid(30),governed_wake_queued_at=now()-interval '5 minutes' WHERE event_id=old_id;
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(13)) IS NOT NULL THEN RAISE EXCEPTION 'SAME_ARTIFACT_REPLAY';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_attempts=1;
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'POST_CLAIM_REPLAY';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_attempts=0;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL;
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'ACTIVE_LEASE_REPLAY';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=now()-interval '2 minutes';
 IF (SELECT state FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=old_id)<>'SHADOW_PENDING' THEN RAISE EXCEPTION 'REJECTED_ACTION_MUTATED_HISTORY';END IF;
 fresh:=reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11));
 IF fresh IS NULL OR fresh=old_id THEN RAISE EXCEPTION 'QUALIFIED_SUCCESSOR_MISSING';END IF;
 SELECT predispatch_delivery_recovery_receipt INTO evidence FROM reality_internal.final_loop_resume_events_v1
 WHERE event_id=old_id AND state='SHADOW_STALE' AND governed_wake_worker_run_id=public.fid(30) AND governed_wake_request_id=90;
 IF evidence IS NULL OR evidence->>'failed_run_id'<>public.fid(30)::text OR evidence->>'replay_authorized'<>'false'
  OR evidence->>'new_owner_authority'<>'false' OR evidence->>'original_job_completed'<>'false' THEN RAISE EXCEPTION 'HISTORY_LOST';END IF;
 IF evidence->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((evidence-'receipt_sha256')::text,'UTF8')),'hex')
 THEN RAISE EXCEPTION 'FAILURE_RECEIPT_HASH_INVALID';END IF;
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS DISTINCT FROM fresh THEN RAISE EXCEPTION 'SUCCESSOR_NOT_IDEMPOTENT';END IF;
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(12)) IS NOT NULL THEN RAISE EXCEPTION 'BOUNDED_SUCCESSOR_LIMIT_BYPASSED';END IF;
 IF (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1)<>2 OR (SELECT investigation_attempts FROM reality_internal.owner_shift_continuity_incidents_v1)<>0 THEN RAISE EXCEPTION 'DUPLICATE_OR_RESET';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_request_id=91,
  governed_wake_queued_at=now()-interval '6 minutes' WHERE event_id=fresh;
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(12)) IS NOT NULL THEN RAISE EXCEPTION 'UNKNOWN_HTTP_REPLAY';END IF;
 INSERT INTO net._http_response VALUES(91,503,false,NULL,
  '{"ok":false,"error":"SHIFT_WORKER_PROVIDER_OR_DATABASE_UNVERIFIED","work_completed":false,"production_changed":false,"installation_authorized":false,"registered_capability_checkpoint":null}',
  now()-interval '5 minutes 55 seconds');
 third:=reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(12));
 IF third IS NULL OR third=fresh OR third=old_id THEN RAISE EXCEPTION 'PRECLAIM_HTTP_SUCCESSOR_MISSING';END IF;
 SELECT predispatch_delivery_recovery_receipt INTO evidence FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=fresh AND state='SHADOW_STALE';
 IF evidence->>'delivery_classification' IS DISTINCT FROM 'EXPIRED_UNCLAIMED_DIAGNOSTIC_HTTP_503'
  OR evidence->>'provider_effect_verified' IS DISTINCT FROM 'false' OR evidence->>'previous_nonce_expired' IS DISTINCT FROM 'true'
  OR evidence->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((evidence-'receipt_sha256')::text,'UTF8')),'hex')
  THEN RAISE EXCEPTION 'HTTP_RETURN_EVIDENCE_INVALID';END IF;
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(12)) IS DISTINCT FROM third THEN RAISE EXCEPTION 'HTTP_SUCCESSOR_NOT_IDEMPOTENT';END IF;
 IF (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1)<>3 OR (SELECT investigation_attempts FROM reality_internal.owner_shift_continuity_incidents_v1)<>0 THEN RAISE EXCEPTION 'HTTP_DUPLICATE_OR_RESET';END IF;
END $test$;
ROLLBACK;
SELECT 'DIAGNOSTIC_CONTINUATION_FIXTURE_PASSED' AS result;
`;
const continuationResult=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:continuationFixture+'\n'+failedRetryReader+'\n'+stage+'\n'+continuationChecks,encoding:'utf8'});
if(continuationResult.stdout)process.stdout.write(continuationResult.stdout);
if(continuationResult.stderr)process.stderr.write(continuationResult.stderr);
assert.equal(continuationResult.status,0,'ephemeral diagnostic continuation fixture failed');
assert.match(continuationResult.stdout,/DIAGNOSTIC_CONTINUATION_FIXTURE_PASSED/);

const interruptionRebindFixture=continuationFixture+`
CREATE OR REPLACE FUNCTION reality_internal.read_qualifier_diagnostic_release_v1(p uuid) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id','work:'||repeat('e',32),
 'source_ref','https://github.com/example/repo/pull/1','continuity_head_sha256',public.fhash('b'),
 'continuity_revision',2,'qualifier_receipt_sha256',CASE WHEN p=public.fid(11) THEN public.fhash('7') ELSE public.fhash('a') END,
 'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
 'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id','release_sha',a.release_sha)
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.claim_id=p AND a.state='CLAIMED_ONCE'
$f$;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET release_ref='fix/example',scheduled_alias='worker.example',
 runtime_scope=runtime_scope||jsonb_build_object('original_work_id','work:'||repeat('e',32),
 'source_ref','https://github.com/example/repo/pull/1','continuity_head_sha256',public.fhash('b'),'continuity_revision',2);
UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_deployment_id='dpl_old123',
 runtime_scope=runtime_scope||jsonb_build_object('target_deployment_id','dpl_old123') WHERE claim_id=public.fid(10);
UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_deployment_id='dpl_new123',
 previous_release_sha=repeat('a',40),previous_release_ref='fix/example',
 runtime_scope=runtime_scope||jsonb_build_object('target_deployment_id','dpl_new123','rollback_previous_deployment_id','dpl_old123') WHERE claim_id=public.fid(11);
`;
const interruptionRebindChecks=`
DO $test$ DECLARE old_id uuid; fresh uuid; detail jsonb; ir jsonb; src jsonb; eh text; marker jsonb; BEGIN
 old_id:=reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(10));
 IF old_id IS NULL THEN RAISE EXCEPTION 'PRIOR_DEMAND_NOT_STAGED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=now()-interval '6 minutes' WHERE event_id=old_id;
 detail:=jsonb_build_object('run_id',public.fid(30),'release_claim_id',public.fid(10),'release_receipt_sha256',public.fhash('d'));
 ir:=detail||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(detail::text,'UTF8')),'hex'));
 src:=jsonb_build_object('blocker_code','LEASE_EXPIRED_UNSETTLED','original_work_id','work:'||repeat('e',32),
 'source_ref','https://github.com/example/repo/pull/1','interrupted_operation_receipt',ir,
 'investigation_only',true,'worker_outcome','OUTCOME_UNKNOWN','replay_authorized',false,'execution_authorized',false);
 eh:='sha256:'||encode(sha256(convert_to(src::text,'UTF8')),'hex');
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET interrupted_evidence_failure_v1=ir WHERE run_id=public.fid(30);
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(incident_id,owner_id,shift_id,evidence_sha256,phase,investigation_attempts,kind,source_evidence)
 VALUES(public.fid(41),public.fid(1),public.fid(2),eh,'DETECTED',0,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',src);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||jsonb_build_object('diagnostic_incident_id',public.fid(41),'diagnostic_evidence_sha256',eh)
 WHERE claim_id=public.fid(11);
 marker:=jsonb_build_object('state','QUEUED','preparation_kind','INTERRUPTED_DIAGNOSTIC_SUCCESSOR','target_commit',repeat('b',40),
 'target_deployment','dpl_new123','diagnostic_incident_id',public.fid(41),'diagnostic_evidence_sha256',eh,
 'interruption_receipt_sha256',ir->>'receipt_sha256','execution_authorized',false,'production_changed',false,'authenticated_at',now()-interval '2 minutes');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_build_object('interruption_preparation',marker-'authenticated_at') WHERE claim_id=public.fid(10);
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'UNAUTHENTICATED_SUBSCRIPTION_REBIND';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_build_object('interruption_preparation',marker) WHERE claim_id=public.fid(10);
 fresh:=reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11));
 IF fresh IS NULL OR fresh=old_id THEN RAISE EXCEPTION 'INTERRUPTION_SUBSCRIPTION_REBIND_FAILED';END IF;
 IF (SELECT subscribed_receipt_sha256 FROM reality_internal.final_loop_resume_conditions_v1)<>public.fhash('7')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=old_id AND state='SHADOW_OBSERVED' AND previous_receipt_sha256=public.fhash('a'))
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=fresh AND previous_receipt_sha256=public.fhash('7') AND source_receipt_sha256=eh)
 OR reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS DISTINCT FROM fresh
 THEN RAISE EXCEPTION 'SUBSCRIPTION_HISTORY_OR_IDEMPOTENCY_LOST';END IF;
END $test$;
ROLLBACK;
SELECT 'INTERRUPTION_SUBSCRIPTION_REBIND_PASSED';
`;
const rebindResult=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:interruptionRebindFixture+'\n'+failedRetryReader+'\n'+stage+'\n'+interruptionRebindChecks,encoding:'utf8'});
if(rebindResult.stdout)process.stdout.write(rebindResult.stdout);
if(rebindResult.stderr)process.stderr.write(rebindResult.stderr);
assert.equal(rebindResult.status,0,'ephemeral interruption subscription rebind failed');
assert.match(rebindResult.stdout,/INTERRUPTION_SUBSCRIPTION_REBIND_PASSED/);

const retryFixture=continuationFixture+`
CREATE OR REPLACE FUNCTION reality_internal.read_qualifier_diagnostic_release_v1(p uuid) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id','work:'||repeat('e',32),
 'source_ref','https://github.com/example/repo/pull/1','continuity_head_sha256',public.fhash('b'),
 'continuity_revision',2,'qualifier_receipt_sha256',public.fhash('a'),
 'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
 'diagnostic_incident_id',public.fid(40),'release_sha',a.release_sha)
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.claim_id=p AND a.state='CLAIMED_ONCE'
$f$;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET release_ref='fix/example',scheduled_alias='worker.example',
 runtime_scope=runtime_scope||jsonb_build_object('original_work_id','work:'||repeat('e',32),
 'source_ref','https://github.com/example/repo/pull/1','continuity_head_sha256',public.fhash('b'),'continuity_revision',2,
 'qualifier_receipt_sha256',public.fhash('a'),'diagnostic_only',true,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false);
UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_deployment_id='dpl_old123',
 runtime_scope=runtime_scope||jsonb_build_object('target_deployment_id','dpl_old123') WHERE claim_id=public.fid(10);
UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_deployment_id='dpl_new123',
 previous_release_sha=repeat('a',40),previous_release_ref='fix/example',
 runtime_scope=runtime_scope||jsonb_build_object('target_deployment_id','dpl_new123','rollback_previous_deployment_id','dpl_old123') WHERE claim_id=public.fid(11);
`;
// Exercise the actual canonical claim SELECT (not a rewritten approximation)
// against the durable predecessor staged by the real retry writer. The
// surrounding service/lease boundary is tested by the existing wake fixture.
const canonicalClaim=candidate.slice(candidate.indexOf('CREATE OR REPLACE FUNCTION public.reality_claim_canonical_governed_wake_v1('));
const diagnosticSelectStart=canonicalClaim.indexOf('  SELECT e.* INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e');
const diagnosticSelectEnd=canonicalClaim.indexOf('   FOR UPDATE OF e;',diagnosticSelectStart);
assert.ok(diagnosticSelectStart>0&&diagnosticSelectEnd>diagnosticSelectStart);
const diagnosticSelect=canonicalClaim.slice(diagnosticSelectStart,diagnosticSelectEnd)
 .replace('SELECT e.* INTO claimed_event','SELECT e.event_id INTO selected');
const unclaimedRecovery=candidate.match(/CREATE OR REPLACE FUNCTION reality_internal\.read_unclaimed_diagnostic_delivery_recovery_v1\(p_release_claim uuid\)[\s\S]+?\$unclaimed_delivery\$;/)?.[0];
assert.ok(unclaimedRecovery,'unclaimed diagnostic delivery reader missing');
const retryChecks=`
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN governed_wake_nonce uuid, ADD COLUMN parent_continuation_stage text, ADD COLUMN ledger_return_condition_sha256 text;
DO $test$ DECLARE old_id uuid; fresh uuid; source jsonb; digest text; proof jsonb; marker jsonb; returned jsonb; history jsonb; selected uuid;
 p_owner_id uuid:=public.fid(1); p_shift_id uuid:=public.fid(2); p_event_id uuid; p_nonce uuid:=public.fid(94); p_release_sha text:=repeat('b',40); BEGIN
 source:=jsonb_build_object('schema','reality-qualifier-architecture-blocker-v1','owner_id',public.fid(1),'shift_id',public.fid(2),
 'original_work_id','work:'||repeat('e',32),'source_ref','https://github.com/example/repo/pull/1','continuity_head_sha256',public.fhash('b'),
 'continuity_revision',2,'qualifier_receipt_sha256',public.fhash('a'),'investigation_only',true,'execution_authorized',false,
 'installation_authorized',false,'replay_authorized',false,'original_job_completed',false,'production_changed',false);
 digest:='sha256:'||encode(sha256(convert_to(source::text,'UTF8')),'hex');
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET source_evidence=source,evidence_sha256=digest,kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED';
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||jsonb_build_object('diagnostic_evidence_sha256',digest);
 old_id:=reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(10));
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_request_id=92,governed_wake_worker_run_id=public.fid(30),
 governed_wake_queued_at=now()-interval '5 minutes' WHERE event_id=old_id;
 history:=jsonb_build_array(jsonb_build_object('attempt',1,'lease_id',public.fid(93),'failed_at',now()-interval '2 minutes',
 'failure_reason','SIGNED_WORKER_OR_MODEL_RECEIPT_MISSING'));
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET phase='BLOCKED_NEEDS_EVIDENCE',investigation_attempts=1,
 investigation_lease_id=public.fid(93),investigation_claimed_at=now()-interval '3 minutes 30 seconds',
 next_investigation_at=now()-interval '90 seconds',investigation_failure_history=history;
 proof:=reality_internal.read_failed_qualifier_diagnostic_retry_v1(public.fid(10));
 IF proof IS NULL OR proof->>'remaining_investigation_attempts'<>'2' OR proof->>'provider_nonexecution_verified'<>'false'
 OR proof->>'investigation_claim_observed_absent'<>'false' THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_NOT_QUALIFIED %',proof;END IF;
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'UNAUTHENTICATED_DIAGNOSTIC_RETRY';END IF;
 marker:=jsonb_build_object('state','QUEUED','preparation_kind','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY','target_commit',repeat('b',40),
 'target_deployment','dpl_new123','diagnostic_incident_id',public.fid(40),'diagnostic_evidence_sha256',digest,
 'retry_receipt_sha256',proof->>'receipt_sha256','execution_authorized',false,'production_changed',false,'authenticated_at',now()-interval '90 seconds');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_build_object('diagnostic_retry_preparation',marker) WHERE claim_id=public.fid(10);
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL;
 IF reality_internal.read_failed_qualifier_diagnostic_retry_v1(public.fid(10)) IS NOT NULL OR reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'ACTIVE_WORKER_RETRY';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=now()-interval '2 minutes';
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_attempts=3;
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'RETRY_BUDGET_BYPASS';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_attempts=1,investigation_receipt_sha256=public.fhash('9');
 IF reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'DURABLE_INVESTIGATION_REPLAY';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_receipt_sha256=NULL;
 fresh:=reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11));
 SELECT predispatch_delivery_recovery_receipt INTO returned FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=old_id AND state='SHADOW_STALE';
 IF fresh IS NULL OR fresh=old_id OR returned->>'investigation_claim_observed_absent' IS DISTINCT FROM 'false'
 OR returned->>'previous_attempt_count_preserved' IS DISTINCT FROM 'true'
 OR returned->'failed_investigation_retry_receipt' IS DISTINCT FROM proof
 OR returned->>'replay_authorized' IS DISTINCT FROM 'false' OR returned->>'execution_authorized' IS DISTINCT FROM 'false'
 OR (SELECT investigation_attempts FROM reality_internal.owner_shift_continuity_incidents_v1)<>1
 OR (SELECT investigation_failure_history FROM reality_internal.owner_shift_continuity_incidents_v1) IS DISTINCT FROM history
 OR reality_internal.stage_qualifier_diagnostic_event_v1(public.fid(11)) IS DISTINCT FROM fresh
 THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_RETRY_NOT_PRESERVED %',returned;END IF;
 p_event_id:=fresh;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_nonce=p_nonce,governed_wake_request_id=93,governed_wake_queued_at=clock_timestamp() WHERE event_id=fresh;
 ${diagnosticSelect};
 IF selected IS DISTINCT FROM fresh THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_SUCCESSOR_NOT_CLAIMABLE';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_attempts=3;
 ${diagnosticSelect};
 IF selected IS NOT NULL THEN RAISE EXCEPTION 'EXHAUSTED_RETRY_CLAIMABLE';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_attempts=1,investigation_receipt_sha256=public.fhash('9');
 ${diagnosticSelect};
 IF selected IS NOT NULL THEN RAISE EXCEPTION 'ALREADY_RECORDED_INVESTIGATION_CLAIMABLE';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_receipt_sha256=NULL;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_queued_at=clock_timestamp()-interval '6 minutes' WHERE event_id=fresh;
 INSERT INTO net._http_response(id,status_code,timed_out,error_msg,content,created)
 VALUES(93,503,false,NULL,'{"ok":false,"error":"SHIFT_WORKER_PROVIDER_OR_DATABASE_UNVERIFIED","work_completed":false,"production_changed":false,"installation_authorized":false,"registered_capability_checkpoint":null}',clock_timestamp()-interval '5 minutes 59 seconds');
 proof:=reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(public.fid(11));
 IF proof IS NULL OR proof->>'event_id' IS DISTINCT FROM fresh::text OR proof->>'previous_network_request_id' IS DISTINCT FROM '93'
 OR proof->>'previous_nonce' IS DISTINCT FROM p_nonce::text OR proof->>'investigation_attempts_preserved' IS DISTINCT FROM '1'
 OR proof->>'canonical_claim_observed_absent' IS DISTINCT FROM 'true' OR proof->>'provider_nonexecution_verified' IS DISTINCT FROM 'false'
 OR proof->>'replay_authorized' IS DISTINCT FROM 'false' OR proof->>'new_attempt_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'UNCLAIMED_DELIVERY_RECOVERY_NOT_QUALIFIED %',proof;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=public.fid(30) WHERE event_id=fresh;
 IF reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'CLAIMED_DELIVERY_REPLAY';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=NULL WHERE event_id=fresh;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_attempts=2;
 IF reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'DRIFTED_ATTEMPT_REPLAY';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET investigation_attempts=1;
 UPDATE net._http_response SET timed_out=true WHERE id=93;
 IF reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'UNKNOWN_TRANSPORT_REPLAY';END IF;
 UPDATE net._http_response SET timed_out=false WHERE id=93;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL,lease_expires_at=clock_timestamp()+interval '1 minute';
 IF reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'ACTIVE_LEASE_REDELIVERY';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp(),lease_expires_at=clock_timestamp();
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_build_object('unclaimed_diagnostic_delivery_recovery',proof) WHERE claim_id=public.fid(11);
 IF reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(public.fid(11)) IS NOT NULL THEN RAISE EXCEPTION 'UNBOUNDED_TRANSPORT_REDELIVERY';END IF;
END $test$;
ROLLBACK;
SELECT 'FAILED_DIAGNOSTIC_RETRY_FIXTURE_PASSED';
`;
const retryResult=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:retryFixture+'\n'+failedRetryReader+'\n'+stage+'\n'+unclaimedRecovery+'\n'+retryChecks,encoding:'utf8'});
if(retryResult.stdout)process.stdout.write(retryResult.stdout);
if(retryResult.stderr)process.stderr.write(retryResult.stderr);
assert.equal(retryResult.status,0,'ephemeral failed diagnostic retry fixture failed');
assert.match(retryResult.stdout,/FAILED_DIAGNOSTIC_RETRY_FIXTURE_PASSED/);


// Run the actual stager's locked selection against old and current digests.
// The signed-release and pinned-evidence qualifiers remain mandatory before this query.
const reviewStager=candidate.slice(candidate.indexOf('CREATE OR REPLACE FUNCTION reality_internal.stage_final_loop_independent_investigation_review_v1'));
const anchor=reviewStager.match(/SELECT c\.\* INTO sub FROM reality_internal\.final_loop_resume_conditions_v1 c[\s\S]+?FOR UPDATE;/)?.[0];
assert.ok(anchor,'missing locked diagnostic subscription query');
assert.ok(reviewStager.indexOf('read_qualifier_diagnostic_release_v1(a.claim_id)')<reviewStager.indexOf(anchor));
assert.ok(reviewStager.indexOf('reality_read_pinned_builder_triage_review_evidence_v1(')<reviewStager.indexOf(anchor));
const fixtureAnchor=anchor.replaceAll('reality_internal.','pinned_anchor_fixture.');
const pinnedAnchorFixture=`
BEGIN;
CREATE SCHEMA pinned_anchor_fixture;
CREATE TABLE pinned_anchor_fixture.final_loop_resume_conditions_v1(owner_id uuid,shift_id uuid,original_work_id text,source_ref text,
 condition_kind text,continuity_head_sha256 text,continuity_revision bigint,state text,subscribed_receipt_sha256 text,next_qualified_action text);
CREATE TABLE pinned_anchor_fixture.final_loop_resume_events_v1(LIKE pinned_anchor_fixture.final_loop_resume_conditions_v1, signal_kind text,
 signal_next_action text,previous_receipt_sha256 text,observed_at timestamptz);
DO $anchor$
DECLARE a record;sub record;evidence jsonb; t uuid:=gen_random_uuid(); o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid();root uuid:=gen_random_uuid();
 work text:='work:'||repeat('a',32); old_digest text:='sha256:'||repeat('1',64);fresh text:='sha256:'||repeat('2',64);
 proof text:='sha256:'||repeat('3',64);head text:='sha256:'||repeat('4',64); source text:='https://github.com/example/repo/pull/7';
 act text:='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'; ev text:='QUALIFIER_DIAGNOSTIC_DEMAND';
BEGIN
 SELECT o AS owner_id, s AS shift_id,jsonb_build_object('original_work_id',work,'source_ref',source,'continuity_head_sha256',head,
 'continuity_revision',22,'continuity_root_id',root,'pinned_builder_triage_event_id',t,'pinned_builder_investigation_receipt_sha256',proof) AS runtime_scope INTO a;
 evidence:=jsonb_build_object('evidence_kind','PINNED_BUILDER_TRIAGE_DIAGNOSTIC','qualifier_receipt_sha256',fresh,
 'receipt_rechecked_in_ledger',true,'triage_event_id',t,'investigation_receipt_sha256',proof,'continuity_root_id',root);
 INSERT INTO pinned_anchor_fixture.final_loop_resume_conditions_v1 VALUES(o,s,work,source,ev,head,22,'SUSPENDED',old_digest,act);
 INSERT INTO pinned_anchor_fixture.final_loop_resume_events_v1(owner_id,shift_id,original_work_id,source_ref,continuity_head_sha256,
 continuity_revision,state,signal_kind,signal_next_action,previous_receipt_sha256,observed_at)
 VALUES(o,s,work,source,head,22,'SHADOW_OBSERVED',ev,act,old_digest,now());
 ${fixtureAnchor}
 IF NOT FOUND OR sub.subscribed_receipt_sha256<>old_digest THEN RAISE EXCEPTION 'EXACT_PINNED_REVIEW_ANCHOR_NOT_RETAINED';END IF;
 UPDATE pinned_anchor_fixture.final_loop_resume_events_v1 SET state='SHADOW_PENDING';
 ${fixtureAnchor}
 IF FOUND THEN RAISE EXCEPTION 'UNCONSUMED_DIAGNOSTIC_CAN_ADVANCE';END IF;
 UPDATE pinned_anchor_fixture.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',original_work_id='work:'||repeat('f',32);
 ${fixtureAnchor}
 IF FOUND THEN RAISE EXCEPTION 'DIFFERENT_ORIGINAL_CAN_ADVANCE';END IF;
 UPDATE pinned_anchor_fixture.final_loop_resume_events_v1 SET original_work_id=work;
 evidence:=evidence||jsonb_build_object('investigation_receipt_sha256',fresh);
 ${fixtureAnchor}
 IF FOUND THEN RAISE EXCEPTION 'WRONG_TRIAGE_RECEIPT_CAN_ADVANCE';END IF;
 evidence:=evidence||jsonb_build_object('evidence_kind','QUALIFIER_ARCHITECTURE_DIAGNOSTIC','investigation_receipt_sha256',proof);
 ${fixtureAnchor}
 IF FOUND THEN RAISE EXCEPTION 'ORDINARY_DIAGNOSTIC_CAN_SKIP_FRESH_DIGEST';END IF;
 UPDATE pinned_anchor_fixture.final_loop_resume_conditions_v1 SET subscribed_receipt_sha256=fresh;
 ${fixtureAnchor}
 IF NOT FOUND THEN RAISE EXCEPTION 'ORDINARY_EXACT_PATH_REGRESSED';END IF;
END $anchor$;
ROLLBACK;
SELECT 'PINNED_REVIEW_CONSUMED_SUBSCRIPTION_ANCHOR_VERIFIED';
`;
const pinnedAnchorResult=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:pinnedAnchorFixture,encoding:'utf8'});
if(pinnedAnchorResult.stdout)process.stdout.write(pinnedAnchorResult.stdout);
if(pinnedAnchorResult.stderr)process.stderr.write(pinnedAnchorResult.stderr);
assert.equal(pinnedAnchorResult.status,0,'pinned review anchor fixture failed');
assert.match(pinnedAnchorResult.stdout,/PINNED_REVIEW_CONSUMED_SUBSCRIPTION_ANCHOR_VERIFIED/);


// Run the actual typed verifier scope and canonical receipt writer. The
// provider and qualifier are fixtures; no remote reads or dispatch occur.
const sourceFns=candidate.match(/ALTER TABLE reality_internal\.final_loop_resume_events_v1 ADD COLUMN IF NOT EXISTS current_source_verification_receipt jsonb;[\s\S]+?GRANT EXECUTE ON FUNCTION public\.reality_settle_exact_current_source_verification_v1\(uuid,uuid,uuid,text,jsonb\) TO service_role;/)?.[0];
assert.ok(sourceFns,'typed source verification SQL missing');
const verificationFixture=`
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
END $roles$;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN governed_wake_nonce uuid;
ALTER TABLE reality_internal.governed_signed_worker_release_wakes_v1 ADD COLUMN running_release_ref text;
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid,owner_id uuid,shift_id uuid,
 release_sha text,release_ref text,state text,capability_key text,claimed_at timestamptz,provider_alias_observed_at timestamptz,
 provider_alias_observed_deployment_id text,runtime_scope jsonb,scheduled_alias text);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,released_at timestamptz,worker_key text,
 lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.source_check_fixture(shift_id uuid,scope jsonb);
CREATE OR REPLACE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(p uuid)
 RETURNS jsonb LANGUAGE sql AS $d$ SELECT scope FROM reality_internal.source_check_fixture WHERE shift_id=p $d$;
CREATE OR REPLACE FUNCTION reality_internal.read_completed_pinned_builder_review_input_v1(uuid,uuid,text,text)
 RETURNS jsonb LANGUAGE sql AS $d$
 SELECT jsonb_build_object('continuity_root_id',scope->>'continuity_root_id',
  'review_receipt_sha256',scope->>'historical_review_receipt_sha256','review_worker_run_id',public.fid(203))
 FROM reality_internal.source_check_fixture WHERE shift_id=$2 AND scope->>'owner_id'=$1::text
  AND scope->>'original_work_id'=$3 AND scope->>'source_ref'=$4
 $d$;
${sourceFns}
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
SET ROLE service_role;
DO $verify$
DECLARE sid uuid:=public.fid(201); owner uuid:=public.fid(202); root uuid:=public.fid(204); run uuid:=public.fid(205);
 ev uuid:=public.fid(206); lease uuid:=public.fid(207); rel uuid:=public.fid(208);
 ref text:='https://github.com/example/repo/pull/5'; work text:='work:'||repeat('4',32);
 sha text:=repeat('5',40); head text:=public.fhash('6'); hist text:=public.fhash('7'); qual text:=public.fhash('8');
 q jsonb; authority jsonb; scope jsonb; observation jsonb; recorded jsonb; reread jsonb; now_at timestamptz:=clock_timestamp();
BEGIN
 q:=jsonb_build_object('status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED','owner_id',owner,'shift_id',sid,
  'original_work_id',work,'source_ref',ref,'continuity_root_id',root,'continuity_head_sha256',head,'continuity_revision',2,
  'qualifier_receipt_sha256',qual,'historical_review_receipt_sha256',hist,'target_current_source_head_sha',repeat('a',40),
  'current_execution_target_qualified',false,'investigation_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'replay_authorized',false);
 authority:=q||jsonb_build_object('diagnostic_only',true,'current_source_verification_only_v1',true,
  'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,'target_deployment_id','fixture');
 INSERT INTO reality_internal.source_check_fixture VALUES(sid,q);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
  (lease,NULL,'preview-governed-employee-shift-worker',now_at+interval '1 minute',now_at-interval '2 seconds');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,worker_stage,started_at) VALUES
  (run,'STARTED','EXACT_SIGNED_CURRENT_SOURCE_VERIFICATION',now_at-interval '1 second');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES
  (rel,owner,sid,sha,'fixture','CLAIMED_ONCE','REQUALIFY_EXISTING_CONTINUITY_SOURCE',now_at-interval '3 seconds',
   now_at-interval '2 seconds','fixture',authority,'fixture');
 INSERT INTO reality_internal.final_loop_resume_events_v1(
  event_id,owner_id,shift_id,original_work_id,source_ref,signal_kind,signal_next_action,state,
  governed_wake_nonce,governed_wake_request_id,governed_wake_queued_at,release_continuation_claim_id,
  continuity_head_sha256,continuity_revision,previous_receipt_sha256,source_receipt_sha256,event_causality_sha256)
 VALUES(ev,owner,sid,work,ref,'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW','SHADOW_PENDING',
  public.fid(209),99,now_at,rel,head,2,hist,qual,
  'sha256:'||encode(sha256(convert_to(sid::text||'|'||work||'|'||head||'|2|'||hist||'|'||qual,'UTF8')),'hex'));
 IF reality_internal.read_exact_current_source_verifier_wake_v1(ev,run,public.fid(999),sha,false) IS NOT NULL
  OR reality_internal.read_exact_current_source_verifier_wake_v1(ev,run,lease,repeat('a',40),false) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_VERIFIER_LEASE_OR_RELEASE';END IF;
 scope:=reality_internal.read_exact_current_source_verifier_wake_v1(ev,run,lease,sha,false);
 IF scope IS NULL OR scope->>'historical_review_receipt_sha256' IS DISTINCT FROM hist
 THEN RAISE EXCEPTION 'EXACT_SOURCE_VERIFIER_SCOPE_MISSING';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=run WHERE event_id=ev;
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(
  worker_run_id,owner_id,shift_id,release_claim_id,operating_lane,release_receipt_sha256,worker_lease_id,running_release_sha,running_release_ref,registered_capabilities)
 VALUES(run,owner,sid,rel,'NORMAL_SIGNED_SHIFT',public.fhash('9'),lease,sha,'fixture',ARRAY['VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW']);
 observation:=(scope-ARRAY['target_current_source_head_sha','lease_expires_at','worker_started_at','source_check_only','event_id','worker_lease_id','historical_review_worker_run_id'])||
  jsonb_build_object('wake_event_id',ev,'release_sha',sha,'expected_source_head_sha',repeat('a',40),
   'observed_source_head_sha',repeat('b',40),'provider_proof_sha256',public.fhash('9'),
   'first_checked_at',now_at,'second_checked_at',now_at,'status','SIGNED_CURRENT_SOURCE_CHANGED_RECEIPT_REQUIRED',
   'independent_source_observation_completed',true,'current_execution_target_qualified',false,'canonical_source_receipt_recorded',false,
   'read_only',true,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 IF public.reality_settle_exact_current_source_verification_v1(ev,run,lease,sha) IS NOT NULL OR
  public.reality_settle_exact_current_source_verification_v1(ev,run,lease,sha,observation||'{"investigation_authorized":true}') IS NOT NULL
 THEN RAISE EXCEPTION 'MISSING_OR_FORGED_CURRENT_SOURCE_RECEIPT_ACCEPTED';END IF;
 recorded:=public.reality_settle_exact_current_source_verification_v1(ev,run,lease,sha,observation);
 reread:=public.reality_settle_exact_current_source_verification_v1(ev,run,lease,sha);
 IF NOT coalesce(recorded @> '{"canonical_source_receipt_recorded":true,"receipt_independently_reread":false,"source_head_matches_qualified_target":false,"current_execution_target_qualified":false}'::jsonb,false)
  OR NOT coalesce(reread @> jsonb_build_object('receipt_independently_reread',true,'receipt_sha256',recorded->>'receipt_sha256'),false)
  OR public.reality_settle_exact_current_source_verification_v1(ev,run,lease,sha,observation) IS NOT NULL
 THEN RAISE EXCEPTION 'SOURCE_RECEIPT_READBACK_OR_REPLAY_FENCE_FAILED % %',recorded,reread;END IF;
END $verify$;
RESET ROLE;
ROLLBACK;
SELECT 'EXACT_SIGNED_CURRENT_SOURCE_RECEIPT_REOBSERVED_NO_REPLAY';
`;
const sourceResult=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:verificationFixture,encoding:'utf8'});
if(sourceResult.stdout)process.stdout.write(sourceResult.stdout);
if(sourceResult.stderr)process.stderr.write(sourceResult.stderr);
assert.equal(sourceResult.status,0,'exact current source receipt fixture failed');
assert.match(sourceResult.stdout,/EXACT_SIGNED_CURRENT_SOURCE_RECEIPT_REOBSERVED_NO_REPLAY/);
