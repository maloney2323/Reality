-- Ephemeral CI only: no network, real claim and patch RPC definitions.
BEGIN;
CREATE SCHEMA reality_internal;
DO $roles$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END$roles$;
-- This disposable PostgreSQL container is not provisioned by Supabase.
-- Match the server-only built-in role; never grant this to user-facing roles.
ALTER ROLE service_role BYPASSRLS;
CREATE TABLE reality_internal.riley_unattended_repair_originals_v1(
 original_work_id text PRIMARY KEY,owner_id uuid,shift_id uuid,issue_url text,shift_source_proof_sha256 text,
 phase text,exact_approval_receipt_ref text,original_settlement_receipt_ref text,production_changed boolean);
CREATE TABLE reality_internal.riley_auto_corrective_ci_proofs_v1(
 original_work_id text,owner_id uuid,shift_id uuid,model_response_id text,proposed_sha256 text,
 conclusion text,independent_run_id bigint,independent_run_url text,tested_commit_sha text,checked_at timestamptz);
CREATE TABLE reality_internal.riley_native_model_revisions_v1(
 original_work_id text,owner_id uuid,shift_id uuid,model_response_id text,proposed_source_sha256 text,source_path text);
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 governed_wake_nonce uuid,event_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,state text,
 signal_next_action text,governed_wake_worker_run_id uuid,release_continuation_claim_id uuid,
 governed_wake_request_id bigint,governed_wake_queued_at timestamptz,source_receipt_sha256 text,
 continuity_head_sha256 text,continuity_revision bigint,observed_at timestamptz,
 governed_wake_requested_at timestamptz,signal_kind text,previous_receipt_sha256 text,event_causality_sha256 text,
 CONSTRAINT final_loop_resume_events_v1_signal_kind_check CHECK(signal_kind='QUALIFIER_PROOF_CHANGED'));
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN event_id SET DEFAULT gen_random_uuid();
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN state SET DEFAULT 'SHADOW_PENDING';
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,condition_kind text,
 continuity_head_sha256 text,continuity_revision bigint,subscribed_receipt_sha256 text,next_qualified_action text,
 unresolved_proof_gates jsonb,proposed_transition text,state text CHECK(state IN ('SUSPENDED','SHADOW_SIGNALED')),last_signaled_receipt_sha256 text,updated_at timestamptz,
 PRIMARY KEY(shift_id,original_work_id,condition_kind),
 CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind='QUALIFIER_PROOF_CHANGED'));
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid,owner_id uuid,shift_id uuid,release_claim_id uuid,worker_lease_id uuid,
 running_release_sha text,registered_capabilities text[],recorded_at timestamptz,running_release_ref text,operating_lane text);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,
 planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb,authorized_at timestamptz,mode text);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 claim_id uuid,owner_id uuid,shift_id uuid,release_sha text,state text,provider_alias_observed_at timestamptz,
 claimed_at timestamptz,capability_key text,runtime_scope jsonb,scheduled_alias text,provider_alias_observed_deployment_id text,approval_receipt_sha256 text,release_ref text);

CREATE TABLE reality_internal.owner_maintenance_signed_repair_handoffs_v1(
 maintenance_id uuid primary key,owner_id uuid,shift_id uuid,origin_shift_id uuid,source_ref text,
 existing_original_work_id text,source_epoch_receipt_sha256 text,independent_baseline_receipt_sha256 text,
 independent_diagnostic_receipt_sha256 text,work_phase text,handoff_receipt_sha256 text,installation_authorized boolean,
 original_job_completed boolean,production_changed boolean);
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(
 incident_id uuid,owner_id uuid,claimed_shift_id uuid,origin_shift_id uuid,source_ref text,
 independent_review_receipt_sha256 text,independent_failure_baseline_receipt_sha256 text,
 independent_frozen_test_receipt_sha256 text,repaired_capability_receipt_sha256 text,exact_install_approval_receipt_sha256 text,
 original_job_completed boolean,production_changed boolean,maintenance_kind text,failure_baseline_kind text);
CREATE TABLE reality_internal.shift_continuity_independent_reviews_v1(
 receipt_sha256 text,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,status text,
 completed_at timestamptz,worker_run_id uuid,source_head_sha text,independent_verdict jsonb,
 installation_authorized boolean,production_changed boolean,original_job_completed boolean,continuity_head_sha256 text);
CREATE TABLE reality_internal.owner_maintenance_repair_candidates_v1(
 maintenance_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,source_ref text,source_handoff_sha256 text,
 signed_worker_run_id uuid,release_sha text,request_id uuid DEFAULT gen_random_uuid(),state text DEFAULT 'CLAIMED',
 recorded_at timestamptz,installation_authorized boolean DEFAULT false,original_job_completed boolean DEFAULT false,
 production_changed boolean DEFAULT false,candidate_receipt_sha256 text,source_path text,source_blob_sha text,source_file_sha256 text,
 provider_observation_sha256 text,model_response_id text,proposed_source_sha256 text,candidate_patch jsonb);
-- The shared guard is fixture-backed here. Its implementation and source proof
-- are independently qualified in the Continuity suite; this test isolates the actual SQL claimant.
CREATE TABLE reality_internal.guard_fixture(shift_id uuid PRIMARY KEY,guard jsonb);
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(p_shift uuid)
 RETURNS jsonb LANGUAGE sql STABLE AS
 $$ SELECT guard FROM reality_internal.guard_fixture WHERE shift_id=p_shift $$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
REVOKE UPDATE ON reality_internal.owner_maintenance_signed_repair_handoffs_v1 FROM service_role;
\ir ../sql/reality-exact-signed-maintenance-repair-candidate-v1.sql
SET ROLE service_role;
DO $case$
DECLARE
 own uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); origin uuid:=gen_random_uuid(); root uuid:=gen_random_uuid();
 head text:='sha256:'||repeat('a',64); baseline text:='sha256:'||repeat('b',64); sha text:=repeat('c',40);
 action text:='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE';
 obligations jsonb:='[]'; sources jsonb:='[]'; guard jsonb;
 jobs uuid[]:=ARRAY[gen_random_uuid(),gen_random_uuid()];
 events uuid[]:=ARRAY[gen_random_uuid(),gen_random_uuid()];
 workers uuid[]:=ARRAY[gen_random_uuid(),gen_random_uuid()];
 leases uuid[]:=ARRAY[gen_random_uuid(),gen_random_uuid()];
 approvals uuid[]:=ARRAY[gen_random_uuid(),gen_random_uuid()];
 a uuid; reviewer uuid; orig text; src text; prior text; proof jsonb; review text; scope jsonb; out jsonb;
BEGIN
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(sid,own,'fixture-plan',now(),NULL,now()-interval '1 hour',now()+interval '1 hour');
 FOR i IN 1..2 LOOP
  a:=approvals[i]; reviewer:=gen_random_uuid(); orig:='work:'||lpad(i::text,32,'0');
  src:='https://github.com/example/work/pull/'||i;
  prior:='sha256:'||lpad(i::text,64,'0'); proof:=jsonb_build_object('original_work_id',orig,'provider_source',src);
  review:='sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex');
  sources:=sources||jsonb_build_array(jsonb_build_object('maintenance_id',jobs[i],'origin_shift_id',origin,
   'source_ref',src,'independent_review_receipt_sha256',review));
  obligations:=obligations||jsonb_build_array(jsonb_build_object('original_work_id',orig,'source_ref',src,
   'continuity_identity_verified',true,'qualifier_digest_verified',true,'source_proof_verified',true,'independent_original_outcome_verified',false));
  scope:='{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","diagnostic_only":false,"production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,"independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb
   ||jsonb_build_object('target_deployment_id','fixture-deploy','plan_fingerprint','fixture-plan','maintenance_id',jobs[i],
    'source_head_sha',sha,'owner_id',own,'shift_id',sid,'original_work_id',orig,'source_ref',src,'continuity_head_sha256',head,
    'continuity_root_id',root,'continuity_revision',9,'independent_review_receipt_sha256',review,'source_epoch_receipt_sha256',head);
  INSERT INTO reality_internal.owner_maintenance_signed_repair_handoffs_v1 VALUES
   (jobs[i],own,sid,origin,src,orig,head,baseline,head,'NEEDS_CASE_SPECIFIC_FROZEN_RED',prior,false,false,false);
  INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1 VALUES
   (jobs[i],own,sid,origin,src,review,baseline,NULL,NULL,NULL,false,false,'fixture-kind','fixture-baseline');
  INSERT INTO reality_internal.shift_continuity_independent_reviews_v1 VALUES
   (review,own,sid,orig,src,'SOURCE_MATCHED_NEEDS_FROZEN_TEST',now(),reviewer,sha,proof,false,false,false,head);
  INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
   (workers[i],'STARTED',NULL,now()),(reviewer,'COMPLETED',now(),now()-interval '2 minutes');
  INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
   (leases[i],'preview-governed-employee-shift-worker',NULL,now()+interval '1 hour',now()-interval '2 minutes');
  INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES
   (a,own,sid,sha,'CLAIMED_ONCE',now(),now()-interval '1 minute',action,scope,'fixture-alias-'||i,'fixture-deploy',head,'fixture-ref');
  INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
   (workers[i],own,sid,a,leases[i],sha,ARRAY[action],now(),'fixture-ref','NORMAL_SIGNED_SHIFT');
  INSERT INTO reality_internal.final_loop_resume_conditions_v1
   (owner_id,shift_id,original_work_id,source_ref,condition_kind,continuity_head_sha256,
    continuity_revision,subscribed_receipt_sha256,next_qualified_action,state)
  VALUES(own,sid,orig,src,'QUALIFIER_PROOF_CHANGED',head,9,prior,action,'SUSPENDED');
 END LOOP;
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES
  (sid,own,'fixture-plan','ACTIVE',sources,now(),'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS');
 guard:=jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',own,'shift_id',sid,
  'continuity_root_id',root,'continuity_head_sha256',head,'revision',9,'worldline_parent_links_verified',true,
  'unverified_handoffs',0,'execution_authorized',false,'production_changed',false,'obligations',obligations);
 INSERT INTO reality_internal.guard_fixture VALUES(sid,guard);
 -- The real producer accepts only the already-qualified subscription,
 -- then creates one event under the observed release for that exact original.
 UPDATE reality_internal.final_loop_resume_conditions_v1 SET continuity_revision=8
  WHERE original_work_id='work:'||lpad('2',32,'0');
 IF reality_internal.stage_exact_signed_maintenance_candidate_wake_v1(approvals[2]) IS NOT NULL THEN
  RAISE EXCEPTION 'stale subscription staged a signed wake';
 END IF;
 UPDATE reality_internal.final_loop_resume_conditions_v1 SET continuity_revision=9
  WHERE original_work_id='work:'||lpad('2',32,'0');
 FOR i IN 1..2 LOOP
  events[i]:=reality_internal.stage_exact_signed_maintenance_candidate_wake_v1(approvals[i]);
  IF events[i] IS NULL OR reality_internal.stage_exact_signed_maintenance_candidate_wake_v1(approvals[i]) IS NOT NULL
   OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
    JOIN reality_internal.final_loop_resume_events_v1 e ON e.event_id=events[i] AND e.original_work_id=c.original_work_id
    WHERE c.shift_id=sid AND c.state='SHADOW_SIGNALED' AND c.last_signaled_receipt_sha256=e.source_receipt_sha256) THEN
   RAISE EXCEPTION 'qualified original not staged exactly once: %',i;
  END IF;
  -- Transport and real wake claim have separate nonce/lease qualification.
  UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=workers[i],
   governed_wake_request_id=i,governed_wake_nonce=gen_random_uuid() WHERE event_id=events[i];
 END LOOP;
 -- Confirm the first original really is eligible, then roll back only that dry run.
 BEGIN
  out:=public.reality_claim_exact_signed_maintenance_repair_candidate_v1(events[1],workers[1],leases[1],sha);
  IF out->>'status' IS DISTINCT FROM 'EXISTING_SIGNED_MAINTENANCE_MODEL_CANDIDATE_LEASED'
   OR out->>'maintenance_id' IS DISTINCT FROM jobs[1]::text THEN RAISE EXCEPTION 'first fixture is ineligible: %',out; END IF;
  RAISE SQLSTATE 'P7001' USING MESSAGE='roll back first-candidate dry run';
 EXCEPTION WHEN SQLSTATE 'P7001' THEN NULL;
 END;
 out:=public.reality_claim_exact_signed_maintenance_repair_candidate_v1(events[1],workers[2],leases[2],sha);
 IF out->>'status' IS DISTINCT FROM 'NO_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_READY' THEN RAISE EXCEPTION 'foreign event accepted: %',out; END IF;
 UPDATE reality_internal.guard_fixture SET guard=guard_fixture.guard||'{"revision":10}';
 out:=public.reality_claim_exact_signed_maintenance_repair_candidate_v1(events[2],workers[2],leases[2],sha);
 IF out->>'status' IS DISTINCT FROM 'NO_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_READY' THEN RAISE EXCEPTION 'stale head accepted: %',out; END IF;
 UPDATE reality_internal.guard_fixture SET guard=jsonb_set(guard_fixture.guard,'{revision}','9');
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 out:=public.reality_claim_exact_signed_maintenance_repair_candidate_v1(events[2],workers[2],leases[2],sha);
 IF out->>'status' IS DISTINCT FROM 'NO_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_READY' THEN RAISE EXCEPTION 'revoked warrant accepted: %',out; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET lease_expires_at=now()-interval '1 second' WHERE claim_id=leases[2];
 out:=public.reality_claim_exact_signed_maintenance_repair_candidate_v1(events[2],workers[2],leases[2],sha);
 IF out->>'status' IS DISTINCT FROM 'NO_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE_READY' THEN RAISE EXCEPTION 'expired lease accepted: %',out; END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET lease_expires_at=now()+interval '1 hour' WHERE claim_id=leases[2];
 IF EXISTS(SELECT 1 FROM reality_internal.owner_maintenance_repair_candidates_v1) THEN RAISE EXCEPTION 'rejected case wrote a candidate'; END IF;
 out:=public.reality_claim_exact_signed_maintenance_repair_candidate_v1(events[2],workers[2],leases[2],sha);
 IF out->>'status' IS DISTINCT FROM 'EXISTING_SIGNED_MAINTENANCE_MODEL_CANDIDATE_LEASED'
 OR out->>'maintenance_id' IS DISTINCT FROM jobs[2]::text OR out->'installation_authorized' IS DISTINCT FROM 'false'::jsonb
 OR (SELECT array_agg(maintenance_id) FROM reality_internal.owner_maintenance_repair_candidates_v1) IS DISTINCT FROM ARRAY[jobs[2]]
 THEN RAISE EXCEPTION 'did not exclusively claim second signed obligation: %',out; END IF;
 out:=public.reality_claim_exact_signed_maintenance_repair_candidate_v1(events[2],workers[2],leases[2],sha);
 IF out->>'status' IS DISTINCT FROM 'SIGNED_MAINTENANCE_MODEL_CANDIDATE_ALREADY_CLAIMED_NO_REPLAY'
 OR out->'model_invocation_authorized' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'duplicate allowed: %',out; END IF;
 -- A claimed row alone and provider confirmation are not durable result evidence.
 IF public.reality_read_exact_signed_maintenance_candidate_return_v1(events[2],workers[2],leases[2],
  (SELECT request_id FROM reality_internal.owner_maintenance_repair_candidates_v1 WHERE maintenance_id=jobs[2]),head)
  IS NOT NULL THEN RAISE EXCEPTION 'unrecorded candidate read as complete'; END IF;
 -- The worker passed preflight and already held a claim. Commit-change
 -- scenarios must hit the actual storage trigger, not another client read.
 UPDATE reality_internal.guard_fixture SET guard=guard_fixture.guard||'{"revision":10}';
 BEGIN
  UPDATE reality_internal.owner_maintenance_repair_candidates_v1 SET state='MODEL_CANDIDATE_RECORDED'
   WHERE maintenance_id=jobs[2];
  RAISE EXCEPTION 'candidate was saved after its Continuity revision changed';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_MAINTENANCE_CANDIDATE_SAVE_BASIS_UNVERIFIED' THEN RAISE;END IF;
 END;
 UPDATE reality_internal.guard_fixture SET guard=jsonb_set(guard_fixture.guard,'{revision}','9');
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 BEGIN
  UPDATE reality_internal.owner_maintenance_repair_candidates_v1 SET state='MODEL_CANDIDATE_RECORDED'
   WHERE maintenance_id=jobs[2];
  RAISE EXCEPTION 'candidate was saved after warrant revocation';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_MAINTENANCE_CANDIDATE_SAVE_BASIS_UNVERIFIED' THEN RAISE;END IF;
 END;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';

 -- Ending the exact lease holds only that candidate; it does not stop an
 -- unrelated eligible original on the same shift or settle either one.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=now() WHERE claim_id=leases[2];
 BEGIN
  UPDATE reality_internal.owner_maintenance_repair_candidates_v1 SET state='MODEL_CANDIDATE_RECORDED'
   WHERE maintenance_id=jobs[2];
  RAISE EXCEPTION 'candidate was saved after lease release';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'EXACT_MAINTENANCE_CANDIDATE_SAVE_BASIS_UNVERIFIED' THEN RAISE;END IF;
 END;
 out:=public.reality_claim_exact_signed_maintenance_repair_candidate_v1(events[1],workers[1],leases[1],sha);
 IF out->>'status' IS DISTINCT FROM 'EXISTING_SIGNED_MAINTENANCE_MODEL_CANDIDATE_LEASED'
 THEN RAISE EXCEPTION 'unrelated work stopped: %',out;END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_maintenance_repair_candidates_v1
   WHERE maintenance_id=jobs[2]
    AND exact_candidate_event_id=events[2] AND state='CLAIMED' AND candidate_receipt_sha256 IS NULL
    AND NOT original_job_completed AND NOT installation_authorized)
 THEN RAISE EXCEPTION 'stale save consumed or altered the original claim';END IF;

 -- Restore fixture conditions (not an operational reinstatement), then
 -- prove the same canonical write and its independent receipt still work.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL WHERE claim_id=leases[2];
 UPDATE reality_internal.owner_maintenance_repair_candidates_v1 SET state='MODEL_CANDIDATE_RECORDED',
 recorded_at=now(),source_path='src/fixture.js',source_blob_sha=sha,source_file_sha256=head,provider_observation_sha256=head,
 model_response_id='resp_fixture',proposed_source_sha256=head,candidate_patch='{"find":"before","replace":"after","reason":"fixture"}'
 WHERE maintenance_id=jobs[2];
 UPDATE reality_internal.owner_maintenance_repair_candidates_v1 c SET candidate_receipt_sha256='sha256:'||
  encode(sha256(convert_to(c.shift_id::text||'|'||c.maintenance_id::text||'|'||c.source_handoff_sha256||'|'||c.release_sha||'|'||
   c.source_path||'|'||c.source_blob_sha||'|'||c.source_file_sha256||'|'||c.provider_observation_sha256||'|'||
   c.model_response_id||'|'||c.proposed_source_sha256||'|'||c.candidate_patch::text,'UTF8')),'hex')
 WHERE maintenance_id=jobs[2] RETURNING candidate_receipt_sha256,request_id INTO review,a;
 out:=public.reality_read_exact_signed_maintenance_candidate_return_v1(events[2],workers[2],leases[2],a,review);
 IF out->>'status' IS DISTINCT FROM 'EXACT_SIGNED_MAINTENANCE_CANDIDATE_RETURN_VERIFIED' OR
  out->>'original_work_id' IS DISTINCT FROM 'work:'||lpad('2',32,'0') THEN RAISE EXCEPTION 'exact readback missing: %',out; END IF;
 IF public.reality_read_exact_signed_maintenance_candidate_return_v1(events[1],workers[2],leases[2],a,review) IS NOT NULL
  OR public.reality_read_exact_signed_maintenance_candidate_return_v1(events[2],workers[2],leases[1],a,review) IS NOT NULL
  OR public.reality_read_exact_signed_maintenance_candidate_return_v1(events[2],workers[2],leases[2],a,head) IS NOT NULL
 THEN RAISE EXCEPTION 'mismatched candidate return accepted'; END IF;
 UPDATE reality_internal.owner_maintenance_repair_candidates_v1 SET candidate_patch='{}' WHERE maintenance_id=jobs[2];
 IF public.reality_read_exact_signed_maintenance_candidate_return_v1(events[2],workers[2],leases[2],a,review) IS NOT NULL
 THEN RAISE EXCEPTION 'altered candidate return accepted'; END IF;
END $case$;
RESET ROLE;
SET ROLE authenticated;
DO $acl$ BEGIN
 PERFORM public.reality_claim_exact_signed_maintenance_repair_candidate_v1(NULL,NULL,NULL,NULL);
 RAISE EXCEPTION 'user-facing role ran the claimant';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END $acl$;
RESET ROLE;
ROLLBACK;
