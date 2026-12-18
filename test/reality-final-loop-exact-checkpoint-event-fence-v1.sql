\set ON_ERROR_STOP on
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,planned_end_at timestamptz,status text);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,started_at timestamptz,finished_at timestamptz);
CREATE TABLE reality_internal.final_loop_resume_events_v1(shift_id uuid,owner_id uuid,state text);
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(shift_id uuid,owner_id uuid,original_work_id text,source_ref text,
 continuity_revision bigint,continuity_head_sha256 text,subscribed_receipt_sha256 text,state text,updated_at timestamptz);
CREATE TABLE reality_internal.final_loop_transition_receipts_v1(receipt_id uuid DEFAULT gen_random_uuid() PRIMARY KEY,shift_id uuid,owner_id uuid,
 original_work_id text,source_ref text,plan_fingerprint text,frozen_shift_scope_sha256 text,continuity_root_id uuid,
 continuity_head_sha256 text,expected_revision bigint,worker_run_id uuid,decision text,reason_code text,receipt_sha256 text);
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(uuid) RETURNS jsonb
 LANGUAGE sql AS $$ SELECT current_setting('reality.fixture_checkpoint_envelope')::jsonb $$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) RETURNS jsonb
 LANGUAGE sql AS $$ SELECT current_setting('reality.fixture_checkpoint_guard')::jsonb $$;
\ir ../supabase/migrations/20261124015400_final_loop_evidence_checkpoint_atomic_resume_rebind_v1.sql
SET LOCAL ROLE service_role;
DO $test$
DECLARE s uuid:=gen_random_uuid();o uuid:=gen_random_uuid();r uuid:=gen_random_uuid();root uuid:=gen_random_uuid();
 w text:='work:'||repeat('a',32);h text:='sha256:'||repeat('b',64);src text:='https://github.com/example/example/issues/17';
 result jsonb;
BEGIN
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(s,o,h,now(),null,'infinity','RUNNING');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(s,o,h,'ACTIVE');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(r,'STARTED',now(),null);
 PERFORM set_config('reality.fixture_checkpoint_envelope',jsonb_build_object(
  'status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING','continuity_root_id',root,
  'continuity_head_sha256',h,'frozen_shift_scope_sha256',h,'revision',1,
  'jobs',jsonb_build_array(jsonb_build_object('original_work_id',w,'source_ref',src,'independent_source_proof_verified',true)))::text,true);
 PERFORM set_config('reality.fixture_checkpoint_guard',jsonb_build_object(
  'status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',o,'shift_id',s,'continuity_root_id',root,
  'continuity_head_sha256',h,'frozen_shift_scope_sha256',h,'revision',1,'handoff_observation_sha256',h,
  'execution_authorized',false,'transition_committed',false,'installation_authorized',false,'original_job_completed',false,
  'obligations',jsonb_build_array(jsonb_build_object('original_work_id',w,'source_ref',src,
   'source_proof_verified',true,'qualifier_digest_verified',true,'continuity_identity_verified',true,
   'execution_permitted_by_handoff',false)))::text,true);
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(s,o,'SHADOW_OBSERVED');
 result:=public.reality_record_final_loop_evidence_checkpoint_v1(s,w,r,1,h,h,'REFRESH','CANONICAL_ACCEPTANCE_PENDING');
 IF result->>'status' IS DISTINCT FROM 'FINAL_LOOP_EVENT_SUBSCRIPTION_CAUSAL_RECONCILIATION_REQUIRED'
  OR EXISTS(SELECT 1 FROM reality_internal.final_loop_transition_receipts_v1)
 THEN RAISE EXCEPTION 'RETAINED_EVENT_NOT_FENCED: %',result;END IF;
 -- A separate pre-event fixture leaves the observed event untouched.
 s:=gen_random_uuid();
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(s,o,h,now(),null,'infinity','RUNNING');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(s,o,h,'ACTIVE');
 PERFORM set_config('reality.fixture_checkpoint_guard',
  (current_setting('reality.fixture_checkpoint_guard')::jsonb||jsonb_build_object('shift_id',s))::text,true);
 result:=public.reality_record_final_loop_evidence_checkpoint_v1(s,w,r,1,h,h,'REFRESH','CANONICAL_ACCEPTANCE_PENDING');
 IF NOT coalesce(result @> '{"status":"FINAL_LOOP_EVIDENCE_ONLY_CHECKPOINT_DURABLY_RECORDED","event_subscriptions_rebound_to_next_revision":0,"next_continuity_revision":2,"execution_authorized":false}',false)
  OR (SELECT count(*) FROM reality_internal.final_loop_transition_receipts_v1)<>1
  OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE shift_id=s)
  OR (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1)<>1
 THEN RAISE EXCEPTION 'ZERO_REBIND_CHECKPOINT_CONFUSED_WITH_WAKE: %',result;END IF;
END $test$;
ROLLBACK;
