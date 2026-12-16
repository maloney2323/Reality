-- Disposable native fixture. No provider call, grant, scheduler or external work.
DO $$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END$$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.owner_business_original_effect_approvals_v1(
 packet_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,reserved_at timestamptz,original_work_id text,source_ref text,
 provider_reservation_binding jsonb,provider_attempt_scope jsonb);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(
 run_id uuid,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 governed_wake_worker_run_id uuid,owner_id uuid,shift_id uuid);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 governed_start_worker_run_id uuid,owner_id uuid,shift_id uuid);
CREATE TABLE reality_internal.current_continuity_fixture_v1(proof jsonb);
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
 RETURNS jsonb LANGUAGE sql STABLE AS $fixture$SELECT proof FROM reality_internal.current_continuity_fixture_v1$fixture$;
CREATE TABLE reality_internal.independent_verifier_fixture_v1(receipt jsonb, reachable boolean);
INSERT INTO reality_internal.independent_verifier_fixture_v1 VALUES(NULL,true);
CREATE FUNCTION reality_internal.read_provider_neutral_original_settlement_v1(uuid,uuid,text)
 RETURNS jsonb LANGUAGE plpgsql STABLE AS $$
 DECLARE d record;
 BEGIN
  SELECT * INTO d FROM reality_internal.independent_verifier_fixture_v1;
  IF NOT d.reachable THEN RAISE EXCEPTION 'fixture verifier unavailable'; END IF;
  RETURN d.receipt;
 END $$;
\ir ../sql/reality-final-loop-expectation-deadlines-v1.sql
DO $$
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); id uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid();
 worker uuid:=gen_random_uuid(); later uuid:=gen_random_uuid(); r jsonb; b jsonb; sc jsonb;
 old_receipt text; w text:='work:'||repeat('a',32); src text:='connector:fixture:'||id::text;
BEGIN
 b:=jsonb_build_object('packet_id',id,'owner_id',o,'shift_id',s,'source_ref',src,'original_work_id',w,
  'continuity_root_id',gen_random_uuid(),'continuity_revision',3,'continuity_head_sha256','sha256:'||repeat('b',64),
  'ppf_effect_expectation',jsonb_build_object('expected_state','COMMITTED'),
  'ppf_deadline',jsonb_build_object('kind','SIGNED_ATTEMPT_LEASE_CHECKPOINT','due_at',now()-interval '10 minutes'));
 sc:=jsonb_build_object('reservation_receipt_sha256','sha256:'||encode(sha256(convert_to(b::text,'UTF8')),'hex'));
 INSERT INTO reality_internal.owner_business_original_effect_approvals_v1
  VALUES(id,o,s,now()-interval '20 minutes',w,src,b,sc,NULL);
 INSERT INTO reality_internal.current_continuity_fixture_v1 VALUES(jsonb_build_object(
  'status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',o,'shift_id',s,'execution_authorized',false,
  'continuity_root_id',b->'continuity_root_id','continuity_head_sha256',b->'continuity_head_sha256','revision',4,
  'obligations',jsonb_build_array(jsonb_build_object('original_work_id',w,'source_ref',src,'continuity_identity_verified',true))));
 r:=public.reality_read_owner_ppf_expectation_deadlines_v1(o,s);
 IF r#>>'{expectations,0,status}' IS DISTINCT FROM 'CHECKPOINT_DUE_OUTCOME_UNVERIFIED' OR
    r#>>'{expectations,0,non_occurrence_verified}' IS DISTINCT FROM 'false' OR
    r#>>'{expectations,0,receipt_sha256}' IS NOT NULL THEN RAISE EXCEPTION 'DUE_MISCLASSIFIED: %',r; END IF;
 IF jsonb_array_length(public.reality_read_owner_ppf_expectation_deadlines_v1(gen_random_uuid(),s)->'expectations')<>0
  THEN RAISE EXCEPTION 'CROSS_OWNER_READ';END IF;
 UPDATE reality_internal.independent_verifier_fixture_v1 SET reachable=false;
 r:=public.reality_read_owner_ppf_expectation_deadlines_v1(o,s);
 IF r#>>'{expectations,0,status}' IS DISTINCT FROM 'INDEPENDENT_VERIFIER_UNAVAILABLE' THEN RAISE EXCEPTION 'BLIND_SPOT_MISCLASSIFIED'; END IF;
 UPDATE reality_internal.independent_verifier_fixture_v1 SET reachable=true;
 IF public.reality_record_due_ppf_expectations_v1(o,s,worker,lease)->>'status'
  IS DISTINCT FROM 'PPF_DEADLINE_SIGNED_WAKE_SCOPE_UNVERIFIED' THEN RAISE EXCEPTION 'CLAIM_NOT_REQUIRED'; END IF;
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
  (lease,'preview-governed-employee-shift-worker',NULL,now()+interval '1 minute',now()-interval '30 seconds');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(worker,'STARTED',NULL,now());
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(worker,o,s);
 r:=public.reality_record_due_ppf_expectations_v1(o,s,worker,lease);
 IF r->>'new_observations' IS DISTINCT FROM '0' OR r->>'unverified_or_superseded_expectations' IS DISTINCT FROM '1'
  THEN RAISE EXCEPTION 'STALE_REVISION_ACCEPTED: %',r; END IF;
 UPDATE reality_internal.current_continuity_fixture_v1 SET proof=jsonb_set(proof,'{revision}','3'::jsonb);
 BEGIN
  IF public.reality_record_due_ppf_expectations_v1(o,s,worker,lease)->>'new_observations' IS DISTINCT FROM '1'
   THEN RAISE EXCEPTION 'PRECOMMIT_FIXTURE_NOT_RECORDED'; END IF;
  RAISE EXCEPTION USING ERRCODE='PT001', MESSAGE='synthetic interrupted transaction';
 EXCEPTION WHEN SQLSTATE 'PT001' THEN NULL; END;
 IF public.reality_read_owner_ppf_expectation_deadlines_v1(o,s)#>>'{expectations,0,receipt_sha256}' IS NOT NULL
  THEN RAISE EXCEPTION 'ROLLED_BACK_OBSERVATION_LEAKED'; END IF;
 IF public.reality_record_due_ppf_expectations_v1(o,s,worker,lease)->>'new_observations' IS DISTINCT FROM '1'
  THEN RAISE EXCEPTION 'DUE_OBSERVATION_NOT_RECORDED'; END IF;
 old_receipt:=public.reality_read_owner_ppf_expectation_deadlines_v1(o,s)#>>'{expectations,0,receipt_sha256}';
 IF old_receipt !~ '^sha256:[a-f0-9]{64}$' OR old_receipt IS NULL THEN RAISE EXCEPTION 'BAD_RECEIPT'; END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=now() WHERE run_id=worker;
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(later,'STARTED',NULL,now());
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(later,o,s);
 IF public.reality_record_due_ppf_expectations_v1(o,s,later,lease)->>'new_observations' IS DISTINCT FROM '0'
  THEN RAISE EXCEPTION 'DUPLICATE_OBSERVATION'; END IF;
 UPDATE reality_internal.independent_verifier_fixture_v1 SET receipt=jsonb_build_object(
   'status','INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK','independent_original_outcome_verified',true,
   'receipt',jsonb_build_object('original_work_id',w,'provider_scope',sc),
   'chronology',jsonb_build_object('actual_event_at',NULL,'provider_observed_at',now()-interval '5 minutes',
    'independent_verification_recorded_at',now()-interval '1 minute','understanding_asserted_at',now()));
 r:=public.reality_read_owner_ppf_expectation_deadlines_v1(o,s);
 IF r#>>'{expectations,0,status}' IS DISTINCT FROM 'INDEPENDENT_OUTCOME_VERIFIED'
    OR r#>>'{expectations,0,recorded_observation_status}' IS DISTINCT FROM 'CHECKPOINT_DUE_OUTCOME_UNVERIFIED'
    OR r#>>'{expectations,0,receipt_sha256}' IS DISTINCT FROM old_receipt
    OR r#>>'{expectations,0,business_deadline_status}' IS DISTINCT FROM 'BUSINESS_DEADLINE_UNESTABLISHED'
    OR r#>>'{expectations,0,expected_business_completion_at}' IS NOT NULL
    OR r#>>'{expectations,0,actual_event_at}' IS NOT NULL
    OR (r#>>'{expectations,0,provider_observed_at}')::timestamptz IS DISTINCT FROM now()-interval '5 minutes'
    OR (r#>>'{expectations,0,independent_verification_recorded_at}')::timestamptz IS DISTINCT FROM now()-interval '1 minute'
    OR (r#>>'{expectations,0,understanding_asserted_at}')::timestamptz IS DISTINCT FROM now()
  THEN RAISE EXCEPTION 'LATE_PROOF_REWRITES_HISTORY: %',r; END IF;
 IF has_function_privilege('authenticated','public.reality_record_due_ppf_expectations_v1(uuid,uuid,uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'UNAUTHORIZED_DEADLINE_WRITER'; END IF;
END $$;
