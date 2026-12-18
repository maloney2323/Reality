BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.final_loop_resume_events_v1(event_id uuid,owner_id uuid,shift_id uuid,
 original_work_id text,source_ref text,continuity_head_sha256 text,continuity_revision bigint,
 release_continuation_claim_id uuid,governed_wake_worker_run_id uuid,governed_wake_request_id bigint,governed_wake_nonce uuid,
 signal_next_action text,signal_kind text,state text);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(owner_id uuid,shift_id uuid,worker_run_id uuid,
 running_release_sha text,worker_lease_id uuid,release_claim_id uuid,operating_lane text,registered_capabilities text[]);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,worker_key text,
 released_at timestamptz,claimed_at timestamptz,lease_expires_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,started_at timestamptz,finished_at timestamptz);
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(owner_id uuid,shift_id uuid,incident_id uuid,
 phase text,investigation_receipt_sha256 text,source_evidence jsonb,repair_executed boolean,installation_authorized boolean,production_changed boolean);
CREATE TABLE reality_internal.shift_continuity_recovery_actions_v1(owner_id uuid,shift_id uuid,incident_id uuid,
 investigation_receipt_sha256 text,review_worker_run_id uuid,action_worker_run_id uuid,review_recorded_at timestamptz,
 independent_review_receipt_sha256 text);
CREATE TABLE reality_internal.exact_recovery_guard_fixture(shift_id uuid PRIMARY KEY,guard jsonb);
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT guard FROM reality_internal.exact_recovery_guard_fixture WHERE shift_id=$1 $$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\ir ../sql/reality-exact-reviewed-recovery-source-v1.sql
SET ROLE service_role;
DO $test$
DECLARE own uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); root uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid();
 run uuid:=gen_random_uuid(); done_run uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid(); release uuid:=gen_random_uuid();
 first uuid:=gen_random_uuid(); second uuid:=gen_random_uuid(); prior uuid:=gen_random_uuid();
 head text:='sha256:'||repeat('a',64); body text:='sha256:'||repeat('b',64); review text:='sha256:'||repeat('c',64);
 sha text:=repeat('d',40); action text:='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
 source text:='https://github.com/example/project/pull/2'; original text:='work:'||repeat('1',32);
 proof jsonb; out jsonb; g jsonb;
BEGIN
 g:=jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',own,'shift_id',sid,'continuity_root_id',root,
  'continuity_head_sha256',head,'revision',2,'worldline_parent_links_verified',true,'unverified_handoffs',0,'execution_authorized',false,
  'obligations',jsonb_build_array(jsonb_build_object('original_work_id',original,'source_ref',source,
   'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,'independent_original_outcome_verified',false)));
 INSERT INTO reality_internal.exact_recovery_guard_fixture VALUES(sid,g);
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(ev,own,sid,original,source,head,2,release,run,1,gen_random_uuid(),
  action,'QUALIFIER_PROOF_CHANGED','SHADOW_PENDING');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(own,sid,run,sha,lease,release,'NORMAL_SIGNED_SHIFT',ARRAY[action]);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(lease,'preview-governed-employee-shift-worker',NULL,now()-interval '30 seconds',now()+interval '30 minutes');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(run,'STARTED',now(),NULL),(done_run,'COMPLETED',now()-interval '5 minutes',now());
 proof:=jsonb_build_object('original_work_id',original,'source_ref',source,'continuity_root_id',root,'continuity_head_sha256',head,'continuity_revision',2);
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1 VALUES
  (own,sid,first,'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',body,proof||'{"original_work_id":"wrong-original"}'::jsonb,false,false,false),
  (own,sid,second,'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',body,proof,false,false,false);
 INSERT INTO reality_internal.shift_continuity_recovery_actions_v1 VALUES
  (own,sid,first,body,done_run,prior,now(),review),(own,sid,second,body,done_run,prior,now(),review);
 out:=public.reality_read_exact_reviewed_recovery_source_v1(ev,run,lease,sha);
 IF out->>'incident_id' IS DISTINCT FROM second::text OR out->>'original_work_id' IS DISTINCT FROM original
  OR out->'execution_authorized' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'did not read the exact scoped incident: %',out; END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET source_evidence=proof WHERE incident_id=first;
 IF public.reality_read_exact_reviewed_recovery_source_v1(ev,run,lease,sha) IS NOT NULL
 THEN RAISE EXCEPTION 'ambiguous exact recovery accepted'; END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET source_evidence=proof||'{"continuity_revision":1}'::jsonb WHERE incident_id=first;
 IF public.reality_read_exact_reviewed_recovery_source_v1(ev,run,prior,sha) IS NOT NULL THEN RAISE EXCEPTION 'wrong lease accepted'; END IF;
 UPDATE reality_internal.exact_recovery_guard_fixture SET guard=jsonb_set(guard,'{revision}','3');
 IF public.reality_read_exact_reviewed_recovery_source_v1(ev,run,lease,sha) IS NOT NULL THEN RAISE EXCEPTION 'stale signed head accepted'; END IF;
END $test$;
RESET ROLE;
ROLLBACK;
