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

\ir ../sql/reality-ppf-business-deadline-publication-v1.sql
CREATE TEMP TABLE deadline_publication_fixture AS
 SELECT gen_random_uuid() AS packet_id,gen_random_uuid() AS expectation_id,
  gen_random_uuid() AS owner_id,gen_random_uuid() AS shift_id,
  'sha256:'||repeat('1',64) AS confirmation,now()+interval '1 hour' AS due_at;
-- Autocommitted before the simulated publisher begins. A lease is irrelevant.
INSERT INTO reality_internal.owner_business_original_effect_approvals_v1
 (packet_id,owner_id,shift_id,original_work_id,source_ref,ppf_business_expectation_id,
  ppf_business_due_at,ppf_business_expectation_receipt_sha256)
 SELECT packet_id,owner_id,shift_id,'deadline-work','synthetic:deadline',
  expectation_id,due_at,confirmation FROM deadline_publication_fixture;

DO $fn$
DECLARE f record; r jsonb;
BEGIN
 SELECT * INTO f FROM deadline_publication_fixture;
 r:=reality_internal.read_ppf_business_deadline_publication_v1(f.owner_id,f.shift_id,f.expectation_id);
 IF r->>'status' IS DISTINCT FROM 'PUBLICATION_PENDING' OR (r->>'publication') IS NOT NULL
  OR r->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'SAVED_DEADLINE_NOT_PENDING: %',r; END IF;
 IF reality_internal.read_ppf_business_deadline_publication_v1(gen_random_uuid(),f.shift_id,f.expectation_id) IS NOT NULL
  OR reality_internal.record_ppf_business_deadline_publication_v1(
   f.owner_id,f.shift_id,f.expectation_id,'sha256:'||repeat('2',64),'wrong-binding') IS NOT NULL
 THEN RAISE EXCEPTION 'DEADLINE_SCOPE_OR_RECEIPT_BYPASSED'; END IF;
 BEGIN
  r:=reality_internal.record_ppf_business_deadline_publication_v1(
   f.owner_id,f.shift_id,f.expectation_id,f.confirmation,'provider-message');
  IF r->>'message_id' IS DISTINCT FROM 'provider-message' THEN RAISE EXCEPTION 'MISSING_ACK'; END IF;
  RAISE EXCEPTION USING ERRCODE='PT002',MESSAGE='simulated interruption before ack commit';
 EXCEPTION WHEN SQLSTATE 'PT002' THEN NULL; END;
 IF reality_internal.read_ppf_business_deadline_publication_v1(
   f.owner_id,f.shift_id,f.expectation_id)->>'status' IS DISTINCT FROM 'PUBLICATION_PENDING'
 THEN RAISE EXCEPTION 'DEADLINE_LOST_AFTER_INTERRUPTION'; END IF;
END $fn$;

-- A later worker confirms publication. Its receipt commits before the replay.
CREATE TEMP TABLE deadline_ack_fixture AS
 SELECT reality_internal.record_ppf_business_deadline_publication_v1(
  owner_id,shift_id,expectation_id,confirmation,'provider-message') AS receipt FROM deadline_publication_fixture;
DO $fn$
DECLARE f record; original jsonb; r jsonb; long_id uuid:=gen_random_uuid();
BEGIN
 SELECT * INTO f FROM deadline_publication_fixture;
 SELECT receipt INTO original FROM deadline_ack_fixture;
 r:=reality_internal.record_ppf_business_deadline_publication_v1(
  f.owner_id,f.shift_id,f.expectation_id,f.confirmation,'duplicate-provider-message');
 IF original IS NULL OR r IS DISTINCT FROM original OR r->>'execution_authorized' IS DISTINCT FROM 'false'
  OR reality_internal.read_ppf_business_deadline_publication_v1(
   f.owner_id,f.shift_id,f.expectation_id)->>'status' IS DISTINCT FROM 'DELIVERY_ACCEPTED_NOT_OBSERVED'
 THEN RAISE EXCEPTION 'COMMITTED_PUBLICATION_REPLACED'; END IF;
 INSERT INTO reality_internal.owner_business_original_effect_approvals_v1
  (packet_id,owner_id,shift_id,original_work_id,source_ref,ppf_business_expectation_id,
   ppf_business_due_at,ppf_business_expectation_receipt_sha256)
  VALUES(gen_random_uuid(),f.owner_id,f.shift_id,'long-work','synthetic:long',
   long_id,now()+interval '7 days',f.confirmation);
 IF reality_internal.read_ppf_business_deadline_publication_v1(
    f.owner_id,f.shift_id,long_id)->>'status' IS DISTINCT FROM 'DEADLINE_BEYOND_DELIVERY_WINDOW'
  OR reality_internal.record_ppf_business_deadline_publication_v1(
    f.owner_id,f.shift_id,long_id,f.confirmation,'unsupported') IS NOT NULL
 THEN RAISE EXCEPTION 'LONG_DEADLINE_DROPPED_OR_FALSE_ACK'; END IF;
 BEGIN
  UPDATE reality_internal.owner_business_original_effect_approvals_v1
   SET ppf_business_due_at=ppf_business_due_at+interval '1 hour' WHERE packet_id=f.packet_id;
  RAISE EXCEPTION 'deadline rewrite accepted';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'PPF_DEADLINE_EXPECTATION_IMMUTABLE' THEN RAISE; END IF;
 END;
 IF has_function_privilege('service_role','reality_internal.record_ppf_business_deadline_publication_v1(uuid,uuid,uuid,text,text)','EXECUTE')
  OR has_function_privilege('authenticated','reality_internal.read_ppf_business_deadline_publication_v1(uuid,uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'DEADLINE_PUBLICATION_AUTHORITY_EXPANDED'; END IF;
END $fn$;

-- Match the hosted guard's effective-role fence, absent from earlier
-- disposable coverage. The old card and writer paths must fail against this.
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT ON reality_internal.current_continuity_fixture_v1 TO service_role;
CREATE OR REPLACE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE AS $fixture$
 BEGIN
  IF current_user <> 'service_role' THEN
   RAISE EXCEPTION 'FINAL_LOOP_SHARED_CONTINUITY_SERVICE_ONLY' USING ERRCODE='42501';
  END IF;
  RETURN (SELECT proof FROM reality_internal.current_continuity_fixture_v1);
 END $fixture$;
REVOKE ALL ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) TO service_role;
\ir ../sql/reality-ppf-business-deadline-recorder-v1.sql
\ir ../sql/reality-ceo-deadline-decision-v1.sql
\ir ../sql/reality-isolate-ceo-deadline-rehearsal-v1.sql
DO $fn$
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); p uuid:=gen_random_uuid();
 e uuid:=gen_random_uuid(); org text:='work:'||repeat('4',32); ref text:='synthetic:confirmed-deadline';
 due timestamptz:=pg_catalog.clock_timestamp()+interval '1 second'; h text:='sha256:'||repeat('8',64);
 g jsonb; confirmed jsonb; r jsonb; event jsonb; first_receipt text; receipt text;
 review_claim uuid; decision jsonb;
 late_p uuid:=gen_random_uuid(); late_e uuid:=gen_random_uuid();
 ceo_p uuid:=gen_random_uuid(); ceo_e uuid:=gen_random_uuid(); ceo_consent text:='sha256:'||repeat('d',64);
 ceo_due timestamptz:=clock_timestamp()+interval '5 minutes';
 ui_packet uuid:=gen_random_uuid(); ui_expectation uuid:=gen_random_uuid();
 cap text:=repeat('a',64); ui_due text; ui_args jsonb;
BEGIN
 INSERT INTO reality_internal.owner_business_original_effect_approvals_v1
  (packet_id,owner_id,shift_id,original_work_id,source_ref) VALUES (p,o,s,org,ref);
 g:=pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','execution_authorized',false,
  'owner_id',o,'shift_id',s,'continuity_root_id',gen_random_uuid(),'continuity_head_sha256',h,'revision',3,
  'obligations',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('original_work_id',org,
  'source_ref',ref,'continuity_identity_verified',true)));
 UPDATE reality_internal.current_continuity_fixture_v1 SET proof=g;
 UPDATE reality_internal.independent_verifier_fixture_v1 SET receipt=NULL,reachable=false;
 IF reality_internal.confirm_ppf_business_deadline_v1(gen_random_uuid(),p,e,due,h,NULL) IS NOT NULL
  OR reality_internal.confirm_ppf_business_deadline_v1(o,p,e,due,'sha256:'||repeat('9',64),NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'OWNER_OR_SOURCE_CHECK_BYPASSED'; END IF;
 confirmed:=reality_internal.confirm_ppf_business_deadline_v1(o,p,e,due,h,NULL);
 receipt:=confirmed->>'expectation_receipt_sha256';
 IF receipt IS NULL OR confirmed->>'status' IS DISTINCT FROM 'PUBLICATION_PENDING'
  OR reality_internal.confirm_ppf_business_deadline_v1(o,p,e,due+interval '1 hour',h,NULL) IS NOT NULL
  OR reality_internal.observe_ppf_business_deadline_v1(e,receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'EXPECTATION_CONFIRMATION_OR_PREMATURE_OBSERVATION: %',confirmed; END IF;
 r:=public.reality_read_owner_ppf_expectation_deadlines_v1(o,s);
 IF r#>>'{expectations,0,checkpoint_kind}' IS DISTINCT FROM 'OWNER_CONFIRMED_BUSINESS_DEADLINE'
   OR r#>>'{expectations,0,status}' IS DISTINCT FROM 'INDEPENDENT_VERIFIER_UNAVAILABLE'
   OR (r#>>'{expectations,0,expected_business_completion_at}')::timestamptz IS DISTINCT FROM due
   OR r#>>'{expectations,0,expectation_receipt_sha256}' IS DISTINCT FROM receipt
   OR r#>>'{expectations,0,retry_authorized}' IS DISTINCT FROM 'false'
   OR public.reality_read_owner_ppf_expectation_deadlines_v1(gen_random_uuid(),s)->'expectations' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'BUSINESS_DEADLINE_SCOPE: %',r; END IF;
 PERFORM pg_catalog.pg_sleep(1.1);
 UPDATE reality_internal.current_continuity_fixture_v1 SET proof=g||'{"revision":4}'::jsonb;
 r:=reality_internal.observe_ppf_business_deadline_v1(e,receipt);
 IF r->>'status' IS DISTINCT FROM 'EXPECTATION_SUPERSEDED' THEN RAISE EXCEPTION 'STALE_EXPECTATION: %',r; END IF;
 r:=public.reality_read_owner_ppf_expectation_deadlines_v1(o,s);
 IF r->'expectations' IS DISTINCT FROM '[]'::jsonb OR r->>'coverage_complete' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'CEO_STALE_DEADLINE: %',r; END IF;
 UPDATE reality_internal.current_continuity_fixture_v1 SET proof=g;
 -- Roll back before commit. The same expectation can be re-read and observed.
 BEGIN
  r:=reality_internal.observe_ppf_business_deadline_v1(e,receipt);
  IF r->>'status' IS DISTINCT FROM 'OBSERVATION_RECORDED' THEN RAISE EXCEPTION 'BEFORE_COMMIT: %',r; END IF;
  RAISE EXCEPTION USING ERRCODE='PT003', MESSAGE='simulated interruption';
 EXCEPTION WHEN SQLSTATE 'PT003' THEN NULL; END;
 IF (SELECT ppf_business_deadline_observation FROM reality_internal.owner_business_original_effect_approvals_v1
     WHERE packet_id=p) IS NOT NULL THEN RAISE EXCEPTION 'OBSERVATION_NOT_ROLLED_BACK'; END IF;
 r:=reality_internal.observe_ppf_business_deadline_v1(e,receipt); first_receipt:=r->>'receipt';
 IF r->>'status' IS DISTINCT FROM 'OBSERVATION_RECORDED' OR first_receipt IS NULL
   OR r->>'executionAuthorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'OBSERVATION_MISSING: %',r; END IF;
 -- This statement began before the deadline. The immutable receipt, not
 -- a clock reset or a fresh statement, makes the expectation due.
 IF pg_catalog.statement_timestamp()>=due OR pg_catalog.clock_timestamp()<due
 THEN RAISE EXCEPTION 'CEO_DEADLINE_CLOCK_FIXTURE_DID_NOT_CROSS_DEADLINE'; END IF;
 event:=reality_internal.read_exact_ceo_deadline_review_event_v1(o,s,e,first_receipt);
 IF event->>'status' IS DISTINCT FROM 'CEO_DEADLINE_REVIEW_EVIDENCE_READY'
  OR event->>'observation_sha256' IS DISTINCT FROM first_receipt
  OR event->>'model_inquiry_authorized' IS DISTINCT FROM 'false'
  OR event->>'execution_authorized' IS DISTINCT FROM 'false'
  OR event#>>'{evidence,status}' IS DISTINCT FROM 'INDEPENDENT_VERIFIER_UNAVAILABLE'
  OR event#>>'{evidence,non_occurrence_verified}' IS DISTINCT FROM 'false'
  OR event#>>'{evidence,checkpoint_due}' IS DISTINCT FROM 'true'
  OR reality_internal.read_exact_ceo_deadline_review_event_v1(gen_random_uuid(),s,e,first_receipt) IS NOT NULL
  OR reality_internal.read_exact_ceo_deadline_review_event_v1(o,gen_random_uuid(),e,first_receipt) IS NOT NULL
  OR reality_internal.read_exact_ceo_deadline_review_event_v1(o,s,e,receipt) IS NOT NULL
  OR has_function_privilege('service_role','reality_internal.read_exact_ceo_deadline_review_event_v1(uuid,uuid,uuid,text)','EXECUTE')
 THEN RAISE EXCEPTION 'CEO_DEADLINE_EVENT_BASIS_OR_AUTHORITY_INVALID: %',event; END IF;
 IF reality_internal.claim_exact_ceo_deadline_review_v1(o,s,e,first_receipt) IS NOT NULL
  OR has_function_privilege('service_role','reality_internal.claim_exact_ceo_deadline_review_v1(uuid,uuid,uuid,text)','EXECUTE')
  OR has_table_privilege('service_role','reality_internal.ceo_deadline_review_decisions_v1','INSERT')
 THEN RAISE EXCEPTION 'CEO_MODEL_AUTHORITY_MINTED_FROM_EVIDENCE'; END IF;
 -- Fixture only: production must supply an independently approved exact-review allowance.
 INSERT INTO reality_internal.ceo_deadline_review_decisions_v1(observation_sha256,owner_id,shift_id,expectation_id,
  expectation_receipt_sha256,owner_approval_receipt_sha256,expires_at)
 VALUES(first_receipt,o,s,e,receipt,receipt,clock_timestamp()+interval '1 minute');
 r:=reality_internal.claim_exact_ceo_deadline_review_v1(o,s,e,first_receipt);
 review_claim:=(r->>'claim_id')::uuid;
 IF review_claim IS NULL OR r->>'model_inquiry_authorized' IS DISTINCT FROM 'true'
  OR r->>'execution_authorized' IS DISTINCT FROM 'false'
  OR reality_internal.claim_exact_ceo_deadline_review_v1(o,s,e,first_receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'CEO_REVIEW_NOT_EXACTLY_ONCE: %',r; END IF;
 decision:=jsonb_build_object('disposition','DEFER','reason','The verifier is unavailable.',
  'mission_revision',2,'mission_receipt_id',gen_random_uuid());
 IF reality_internal.record_exact_ceo_deadline_decision_v1(o,s,e,first_receipt,gen_random_uuid(),decision) IS NOT NULL
 THEN RAISE EXCEPTION 'FOREIGN_CEO_CLAIM_ACCEPTED'; END IF;
 UPDATE reality_internal.ceo_deadline_review_decisions_v1 SET revoked_at=clock_timestamp() WHERE observation_sha256=first_receipt;
 IF reality_internal.record_exact_ceo_deadline_decision_v1(o,s,e,first_receipt,review_claim,decision) IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_CEO_CLAIM_ACCEPTED'; END IF;
 UPDATE reality_internal.ceo_deadline_review_decisions_v1 SET revoked_at=NULL WHERE observation_sha256=first_receipt;
 UPDATE reality_internal.current_continuity_fixture_v1 SET proof=g||'{"revision":4}'::jsonb;
 IF reality_internal.read_exact_ceo_deadline_review_event_v1(o,s,e,first_receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'SUPERSEDED_CEO_DEADLINE_EVENT_READ'; END IF;
 IF reality_internal.record_exact_ceo_deadline_decision_v1(o,s,e,first_receipt,review_claim,decision) IS NOT NULL
 THEN RAISE EXCEPTION 'SUPERSEDED_CEO_DECISION_ACCEPTED'; END IF;
 UPDATE reality_internal.current_continuity_fixture_v1 SET proof=g;
 r:=reality_internal.record_exact_ceo_deadline_decision_v1(o,s,e,first_receipt,review_claim,decision);
 IF r->>'status' IS DISTINCT FROM 'CEO_DECISION_RECORDED'
  OR reality_internal.claim_exact_ceo_deadline_review_v1(o,s,e,first_receipt)->'decision' IS DISTINCT FROM decision
  OR reality_internal.record_exact_ceo_deadline_decision_v1(o,s,e,first_receipt,review_claim,
    decision||'{"reason":"overwrite"}'::jsonb) IS NOT NULL
 THEN RAISE EXCEPTION 'CEO_DECISION_NOT_DURABLY_REPLAY_SAFE: %',r; END IF;
 UPDATE reality_internal.independent_verifier_fixture_v1 SET reachable=true;
 r:=reality_internal.observe_ppf_business_deadline_v1(e,receipt);
 IF r->>'status' IS DISTINCT FROM 'OBSERVATION_ALREADY_RECORDED' OR r->>'receipt' IS DISTINCT FROM first_receipt
  OR (SELECT ppf_business_deadline_observation->>'status' FROM reality_internal.owner_business_original_effect_approvals_v1
     WHERE packet_id=p) IS DISTINCT FROM 'INDEPENDENT_VERIFIER_UNAVAILABLE'
 THEN RAISE EXCEPTION 'ORIGINAL_UNCERTAINTY_REWRITTEN: %',r; END IF;
 event:=reality_internal.read_exact_ceo_deadline_review_event_v1(o,s,e,first_receipt);
 IF event#>>'{evidence,status}' IS DISTINCT FROM 'DEADLINE_DUE_OUTCOME_UNVERIFIED'
  OR event#>>'{evidence,recorded_observation_status}' IS DISTINCT FROM 'INDEPENDENT_VERIFIER_UNAVAILABLE'
  OR event#>>'{evidence,checkpoint_observed_at}' IS NULL
  OR event#>>'{evidence,non_occurrence_verified}' IS DISTINCT FROM 'false'
  OR reality_internal.claim_exact_ceo_deadline_review_v1(o,s,e,first_receipt) IS NOT NULL
  OR (SELECT d.decision FROM reality_internal.ceo_deadline_review_decisions_v1 d
      WHERE d.expectation_id=e) IS DISTINCT FROM decision
 THEN RAISE EXCEPTION 'CEO_VERIFIER_RECOVERY_LOST_HISTORY_OR_REPLAYED_ADVICE: %',event; END IF;
 -- A new verification is not the event time and cannot rewrite the missed read.
 UPDATE reality_internal.owner_business_original_effect_approvals_v1
  SET provider_attempt_scope='{"attempt":"first"}'::jsonb WHERE packet_id=p;
 UPDATE reality_internal.independent_verifier_fixture_v1 SET receipt=jsonb_build_object(
  'status','INDEPENDENT_PROVIDER_ORIGINAL_SETTLEMENT_READ_BACK','independent_original_outcome_verified',true,
  'receipt',jsonb_build_object('original_work_id',org,'provider_scope','{"attempt":"another"}'::jsonb),
  'chronology',jsonb_build_object('independent_verification_recorded_at',clock_timestamp()));
 r:=public.reality_read_owner_ppf_expectation_deadlines_v1(o,s);
 IF r#>>'{expectations,0,status}'='INDEPENDENT_OUTCOME_VERIFIED'
 THEN RAISE EXCEPTION 'FOREIGN_ATTEMPT_ADMITTED'; END IF;
 UPDATE reality_internal.independent_verifier_fixture_v1 AS t
 SET receipt=jsonb_set(t.receipt,'{receipt,provider_scope}','{"attempt":"first"}'::jsonb);
 r:=public.reality_read_owner_ppf_expectation_deadlines_v1(o,s);
 IF r#>>'{expectations,0,status}' IS DISTINCT FROM 'INDEPENDENT_OUTCOME_VERIFIED'
   OR r#>>'{expectations,0,receipt_sha256}' IS DISTINCT FROM first_receipt
   OR r#>>'{expectations,0,recorded_observation_status}' IS DISTINCT FROM 'INDEPENDENT_VERIFIER_UNAVAILABLE'
   OR r#>>'{expectations,0,actual_event_at}' IS NOT NULL
   OR r#>>'{expectations,0,independent_verification_recorded_at}' IS NULL
 THEN RAISE EXCEPTION 'BUSINESS_DEADLINE_VERIFICATION_REWROTE_HISTORY: %',r; END IF;
 IF reality_internal.read_exact_ceo_deadline_review_event_v1(o,s,e,first_receipt) IS NOT NULL
 THEN RAISE EXCEPTION 'SETTLED_CEO_DEADLINE_EVENT_READ'; END IF;
 IF reality_internal.claim_exact_ceo_deadline_review_v1(o,s,e,first_receipt) IS NOT NULL
  OR reality_internal.record_exact_ceo_deadline_decision_v1(o,s,e,first_receipt,review_claim,decision) IS NOT NULL
  OR (SELECT d.decision FROM reality_internal.ceo_deadline_review_decisions_v1 d
      WHERE d.expectation_id=e) IS DISTINCT FROM decision
 THEN RAISE EXCEPTION 'SETTLED_CEO_ADVICE_REPLAYED_OR_HISTORY_LOST'; END IF;
 -- The owner confirmation arrived before the deadline; durable queue delivery
 -- was delayed until after it. A late callback must not rewrite that chronology.
 INSERT INTO reality_internal.owner_business_original_effect_approvals_v1
  (packet_id,owner_id,shift_id,original_work_id,source_ref) VALUES (late_p,o,s,org,ref);
 IF reality_internal.confirm_ppf_business_deadline_v1(o,late_p,late_e,now()-interval '1 minute',h,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'UNATTESTED_PAST_DEADLINE_ACCEPTED'; END IF;
 r:=reality_internal.confirm_ppf_business_deadline_v1(
  o,late_p,late_e,now()-interval '1 minute',h,now()-interval '2 minutes');
 IF r->>'status' IS DISTINCT FROM 'PUBLICATION_PENDING'
  OR reality_internal.observe_ppf_business_deadline_v1(late_e,r->>'expectation_receipt_sha256')->>'status'
       IS DISTINCT FROM 'OBSERVATION_RECORDED'
 THEN RAISE EXCEPTION 'ATTESTED_LATE_DELIVERY_WAS_LOST: %',r; END IF;
 -- A separate explicit approval, made before observation, binds only this
 -- deadline. Replaying it does not grant a second review or extend expiry.
 INSERT INTO reality_internal.owner_business_original_effect_approvals_v1
  (packet_id,owner_id,shift_id,original_work_id,source_ref) VALUES (ceo_p,o,s,org,ref);
 IF reality_internal.confirm_deadline_with_exact_ceo_review_v1(
  gen_random_uuid(),ceo_p,ceo_e,ceo_due,h,statement_timestamp(),ceo_consent) IS NOT NULL
 OR has_function_privilege('service_role',
  'reality_internal.confirm_deadline_with_exact_ceo_review_v1(uuid,uuid,uuid,timestamptz,text,timestamptz,text)','EXECUTE')
 THEN RAISE EXCEPTION 'CEO_APPROVAL_OWNER_FENCE_BYPASSED'; END IF;
 r:=reality_internal.confirm_deadline_with_exact_ceo_review_v1(o,ceo_p,ceo_e,ceo_due,h,statement_timestamp(),ceo_consent);
 IF r->>'ceo_review_scope' IS DISTINCT FROM 'ONE_ADVISORY_DEADLINE_REVIEW'
  OR r->>'model_inquiry_authorized' IS DISTINCT FROM 'false'
  OR r->>'execution_authorized' IS DISTINCT FROM 'false'
  OR reality_internal.confirm_deadline_with_exact_ceo_review_v1(
   o,ceo_p,ceo_e,ceo_due,h,statement_timestamp(),ceo_consent) IS DISTINCT FROM r
  OR reality_internal.confirm_deadline_with_exact_ceo_review_v1(
   o,ceo_p,ceo_e,ceo_due,h,statement_timestamp(),'sha256:'||repeat('e',64)) IS NOT NULL
  OR reality_internal.claim_exact_ceo_deadline_review_v1(o,s,ceo_e,ceo_consent) IS NOT NULL
  OR (SELECT count(*) FROM reality_internal.ceo_deadline_review_decisions_v1
   WHERE expectation_id=ceo_e AND observation_sha256 IS NULL AND expires_at=ceo_due+interval '1 day')<>1
 THEN RAISE EXCEPTION 'EXACT_CEO_PREAPPROVAL_INVALID: %',r; END IF;
 INSERT INTO reality_internal.owner_business_original_effect_approvals_v1
  (packet_id,owner_id,shift_id,original_work_id,source_ref) VALUES (ui_packet,o,s,org,ref);
 ui_due:=pg_catalog.to_char(ceo_due AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
 INSERT INTO reality_internal.isolate_ceo_deadline_rehearsal_v1
  (capability_sha256,owner_id,shift_id,packet_id,expectation_id,due_at,continuity_head)
 VALUES('sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(cap,'UTF8')),'hex'),
  o,s,ui_packet,ui_expectation,ui_due::timestamptz,h);
 -- Call the owner ingress under the same effective role as the hosted
 -- database API. Its writer must not inherit the read-only guard's role.
 PERFORM set_config('role','service_role',true);
 r:=public.reality_isolate_ceo_deadline_rehearsal_v1(cap,'card',jsonb_build_array(o));
 PERFORM set_config('role','none',true);
 IF r->>'status' IS DISTINCT FROM 'ONE_REVIEW_READY'
  OR r->>'execution_authorized' IS DISTINCT FROM 'false'
  OR public.reality_isolate_ceo_deadline_rehearsal_v1(cap,'card',jsonb_build_array(gen_random_uuid())) IS NOT NULL
  OR public.reality_isolate_ceo_deadline_rehearsal_v1(repeat('b',64),'card',jsonb_build_array(o)) IS NOT NULL
  OR has_function_privilege('authenticated','public.reality_isolate_ceo_deadline_rehearsal_v1(text,text,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'ISOLATE_CEO_OWNER_CARD_SCOPE_INVALID: %',r; END IF;
 ui_args:=jsonb_build_array(o,ui_packet,ui_expectation,ui_due,h,statement_timestamp(),ceo_consent);
 IF public.reality_isolate_ceo_deadline_rehearsal_v1(cap,'confirm',
    jsonb_set(ui_args,'{2}',to_jsonb(ceo_e))) IS NOT NULL
 THEN RAISE EXCEPTION 'ISOLATE_CEO_WRONG_EXPECTATION_ADMITTED'; END IF;
 PERFORM set_config('role','service_role',true);
 r:=public.reality_isolate_ceo_deadline_rehearsal_v1(cap,'confirm',ui_args);
 PERFORM set_config('role','none',true);
 IF r->>'ceo_review_scope' IS DISTINCT FROM 'ONE_ADVISORY_DEADLINE_REVIEW'
  OR r->>'execution_authorized' IS DISTINCT FROM 'false'
  OR public.reality_isolate_ceo_deadline_rehearsal_v1(cap,'card',jsonb_build_array(o))->>'status'
    IS DISTINCT FROM 'APPROVAL_RECORDED'
 THEN RAISE EXCEPTION 'ISOLATE_CEO_OWNER_APPROVAL_FAILED: %',r; END IF;
 IF has_function_privilege('service_role','reality_internal.observe_ppf_business_deadline_v1(uuid,text)','EXECUTE')
  OR has_schema_privilege('service_role','reality_internal','CREATE')
  OR has_function_privilege('authenticated','reality_internal.read_ppf_business_deadline_continuity_v1(uuid)','EXECUTE')
  OR has_function_privilege('anon','reality_internal.read_ppf_business_deadline_continuity_v1(uuid)','EXECUTE')
  OR (SELECT count(*) FROM reality_internal.ceo_deadline_review_decisions_v1 d
      WHERE d.expectation_id=ui_expectation AND d.claim_id IS NULL AND d.decision IS NULL)<>1
 THEN RAISE EXCEPTION 'DEADLINE_OBSERVER_AUTHORITY_EXPANDED'; END IF;
END $fn$;
