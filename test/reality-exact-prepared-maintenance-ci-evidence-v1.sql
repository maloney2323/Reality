BEGIN;
\if :{?fixture_claim_out}
SELECT set_config('reality.prepared_fixture_source',convert_from(decode(:'fixture_source_base64','base64'),'UTF8'),true) AS source \gset
SELECT set_config('reality.prepared_fixture_commit',:'fixture_commit',true) AS commit \gset
SELECT set_config('reality.prepared_fixture_source_blob',:'fixture_source_blob',true) AS source_blob \gset
\endif
CREATE SCHEMA reality_internal;
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
END $$;
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(
 incident_id uuid,owner_id uuid,claimed_shift_id uuid,original_customer_work_id text,source_ref text,
 independent_review_receipt_sha256 text,investigation_receipt_sha256 text,
 recovery_state text,frozen_test_build jsonb,build_attempt_receipts jsonb,
 original_job_completed boolean,production_changed boolean,independent_frozen_test_receipt_sha256 text,
 exact_install_approval_receipt_sha256 text,repaired_capability_receipt_sha256 text);
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid DEFAULT gen_random_uuid(),owner_id uuid,shift_id uuid,original_work_id text,source_ref text,state text DEFAULT 'SHADOW_PENDING',signal_kind text,
 signal_next_action text,source_receipt_sha256 text,previous_receipt_sha256 text,
 governed_wake_worker_run_id uuid,release_continuation_claim_id uuid,observed_at timestamptz,
 continuity_head_sha256 text,continuity_revision bigint,
 event_causality_sha256 text,governed_wake_requested_at timestamptz,governed_wake_request_id bigint);
CREATE UNIQUE INDEX fixture_prepared_admission_wake_once ON reality_internal.final_loop_resume_events_v1
 (shift_id,original_work_id,source_receipt_sha256) WHERE signal_kind='PREPARED_CI_ADMISSION_APPROVED';
CREATE UNIQUE INDEX fixture_prepared_verification_wake_once ON reality_internal.final_loop_resume_events_v1
 (shift_id,original_work_id,previous_receipt_sha256) WHERE signal_kind='PREPARED_CI_COMMAND_PINNED';
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,condition_kind text,
 continuity_head_sha256 text,continuity_revision bigint,subscribed_receipt_sha256 text,next_qualified_action text,
 unresolved_proof_gates jsonb,proposed_transition text,state text,last_signaled_receipt_sha256 text,
 updated_at timestamptz DEFAULT now(), UNIQUE(shift_id,original_work_id,condition_kind));
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(
 run_id uuid,status text,worker_stage text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid,owner_id uuid,shift_id uuid,release_claim_id uuid,running_release_sha text,
 operating_lane text,registered_capabilities text[],worker_lease_id uuid,recorded_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 claim_id uuid,worker_key text,released_at timestamptz,claimed_at timestamptz,lease_expires_at timestamptz);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 request_id uuid,owner_id uuid,shift_id uuid,scheduled_alias text,release_sha text,release_ref text,
 capability_key text,previous_release_sha text,previous_release_ref text,independent_ci_run_id bigint,
 provider_release_proof_sha256 text,independent_isolation_proof_sha256 text,runtime_scope jsonb,
 proposal_fingerprint text UNIQUE,state text,prepared_at timestamptz,expires_at timestamptz,
 approved_at timestamptz,approval_receipt_sha256 text,claim_id uuid,claimed_at timestamptz,
 UNIQUE(shift_id,release_sha,capability_key,scheduled_alias));
-- Exercise the real in-place upgrade before the other tests set up their
-- independent cross-release replay fixture. Never modify benchmark rows.
SAVEPOINT approval_packet_smoke;
\ir ../sql/reality-exact-prepared-ci-approval-packet-key-v1.sql
DO $packet_smoke$
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); collided text;
 cap text:='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 rel text:=repeat('d',40); alias text:='fixture-canonical-preview.vercel.app';
 first_scope jsonb:=jsonb_build_object('maintenance_id',gen_random_uuid(),'original_work_id','work:'||repeat('1',32),
  'preparation_receipt_sha256','sha256:'||repeat('a',64));
 second_scope jsonb:=jsonb_build_object('maintenance_id',gen_random_uuid(),'original_work_id','work:'||repeat('2',32),
  'preparation_receipt_sha256','sha256:'||repeat('b',64));
BEGIN
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (owner_id,shift_id,release_sha,capability_key,scheduled_alias,runtime_scope,proposal_fingerprint)
 VALUES (o,s,rel,cap,alias,first_scope,'sha256:'||repeat('1',64)),
        (o,s,rel,cap,alias,second_scope,'sha256:'||repeat('2',64));
 BEGIN
  INSERT INTO reality_internal.governed_worker_release_approvals_v1
   (owner_id,shift_id,release_sha,capability_key,scheduled_alias,runtime_scope,proposal_fingerprint)
  VALUES (o,s,repeat('e',40),cap,alias,first_scope,'sha256:'||repeat('3',64));
  RAISE EXCEPTION 'SECOND_PACKET_FOR_SAME_PREPARATION';
 EXCEPTION WHEN unique_violation THEN NULL;END;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (owner_id,shift_id,release_sha,capability_key,scheduled_alias,runtime_scope,proposal_fingerprint)
 VALUES (o,s,rel,'NORMAL_FIXTURE_RELEASE',alias,first_scope,'sha256:'||repeat('4',64));
 BEGIN
  INSERT INTO reality_internal.governed_worker_release_approvals_v1
   (owner_id,shift_id,release_sha,capability_key,scheduled_alias,runtime_scope,proposal_fingerprint)
  VALUES (o,s,rel,'NORMAL_FIXTURE_RELEASE',alias,second_scope,'sha256:'||repeat('5',64));
  RAISE EXCEPTION 'ORDINARY_RELEASE_SWITCH_LOST_UNIQUENESS';
 EXCEPTION WHEN unique_violation THEN NULL;END;
 -- A correction uses the original preparation but has a separate slot.
 -- Here direct inserts exercise the storage fence, not release eligibility.
 first_scope:=first_scope||jsonb_build_object('retest_attempt_id',gen_random_uuid(),
  'retest_identity_sha256','sha256:'||repeat('6',64));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (owner_id,shift_id,release_sha,capability_key,scheduled_alias,runtime_scope,proposal_fingerprint)
 VALUES (o,s,rel,cap,alias,first_scope,'sha256:'||repeat('7',64));
 BEGIN
  INSERT INTO reality_internal.governed_worker_release_approvals_v1
   (owner_id,shift_id,release_sha,capability_key,scheduled_alias,runtime_scope,proposal_fingerprint)
  VALUES (o,s,repeat('e',40),cap,alias,
   first_scope||jsonb_build_object('retest_identity_sha256','sha256:'||repeat('8',64)),
   'sha256:'||repeat('9',64));
  RAISE EXCEPTION 'SECOND_PACKET_FOR_SAME_CORRECTIVE_ATTEMPT';
 EXCEPTION WHEN unique_violation THEN
  GET STACKED DIAGNOSTICS collided=CONSTRAINT_NAME;
  IF collided<>'governed_exact_prepared_ci_retest_packet_once_v1' THEN RAISE; END IF;
 END;
END $packet_smoke$;
ROLLBACK TO SAVEPOINT approval_packet_smoke;
RELEASE SAVEPOINT approval_packet_smoke;
CREATE TABLE reality_internal.qualification_fixture(scope jsonb);
CREATE FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)
 RETURNS jsonb LANGUAGE sql AS $f$ SELECT scope FROM reality_internal.qualification_fixture $f$;
\ir ../supabase/migrations/20261209221000_exact_prepared_maintenance_ci_evidence_v1.sql
\ir ../supabase/migrations/20261209231800_qualify_closed_prepared_maintenance_ci_v1.sql

SAVEPOINT retest_claim_smoke;
DO $claim_smoke$
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); collided text;
 first_claim uuid:=gen_random_uuid(); second_claim uuid:=gen_random_uuid(); duplicate_request uuid:=gen_random_uuid();
 cap text:='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 scope jsonb:=jsonb_build_object('maintenance_id',gen_random_uuid(),'original_work_id','work:'||repeat('1',32),
  'preparation_receipt_sha256','sha256:'||repeat('a',64));
 corrective jsonb;
BEGIN
 corrective:=scope||jsonb_build_object('retest_attempt_id',gen_random_uuid(),'retest_identity_sha256','sha256:'||repeat('b',64));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (request_id,owner_id,shift_id,release_sha,capability_key,scheduled_alias,runtime_scope,proposal_fingerprint,claim_id,expires_at)
 VALUES (gen_random_uuid(),o,s,repeat('a',40),cap,'fixture.vercel.app',scope,'sha256:'||repeat('1',64),first_claim,now()-interval '1 minute'),
  (gen_random_uuid(),o,s,repeat('b',40),cap,'fixture.vercel.app',corrective,'sha256:'||repeat('2',64),second_claim,now()-interval '1 minute'),
  (duplicate_request,o,s,repeat('c',40),cap,'fixture.vercel.app',corrective||jsonb_build_object('retest_identity_sha256','sha256:'||repeat('c',64)),
   'sha256:'||repeat('3',64),NULL,now()+interval '1 minute');
 BEGIN
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET claim_id=gen_random_uuid() WHERE request_id=duplicate_request;
  RAISE EXCEPTION 'EXPIRED_RETEST_CLAIM_REOPENED';
 EXCEPTION WHEN unique_violation THEN
  GET STACKED DIAGNOSTICS collided=CONSTRAINT_NAME;
  IF collided<>'governed_exact_prepared_ci_retest_one_claim_v1' THEN RAISE; END IF;
 END;
END $claim_smoke$;
ROLLBACK TO SAVEPOINT retest_claim_smoke;
RELEASE SAVEPOINT retest_claim_smoke;

-- Separate recovery fixtures exercise the real closed builder query. This
-- fixture substitutes only that query's independently checked row.
CREATE FUNCTION public.reality_read_exact_same_original_recovery_ci_candidate_v2(jsonb)
 RETURNS jsonb LANGUAGE sql AS $f$
  SELECT CASE WHEN $1 @> current_setting('fixture.exact_retest_expected',true)::jsonb
   THEN current_setting('fixture.exact_retest_candidate',true)::jsonb END $f$;
-- Verify the successor writer with a scoped warrant fixture. The separate
-- Start Job fixtures exercise the real consent reader.
CREATE FUNCTION reality_internal.read_start_job_internal_action_v1(uuid,uuid,text,uuid,text,text)
 RETURNS jsonb LANGUAGE sql AS $scope$
  SELECT CASE WHEN $1::text=current_setting('fixture.verdict_owner',true)
   AND $2::text=current_setting('fixture.verdict_shift',true)
   AND $3=current_setting('fixture.verdict_plan',true)
   AND $4::text=current_setting('fixture.verdict_maintenance',true)
   AND $5=current_setting('fixture.verdict_source',true)
   AND ($6='VERIFY_INDEPENDENTLY' OR ($6='STAGE_PRIVATE_CANDIDATE'
     AND current_setting('fixture.verdict_can_stage',true)='true')) THEN '{"read_only":true}'::jsonb END $scope$;
DO $retest_key$
DECLARE ctx jsonb; receipt text:='sha256:'||repeat('a',64); identity text;
BEGIN
 ctx:=jsonb_build_object('owner_id','00000000-0000-4000-8000-000000000001',
  'shift_id','00000000-0000-4000-8000-000000000002','original_work_id','work:'||repeat('b',32),
  'maintenance_id','00000000-0000-4000-8000-000000000003','retest_attempt_id','00000000-0000-4000-8000-000000000004',
  'preparation_receipt_sha256',receipt,'frozen_test_source_sha256','sha256:'||repeat('c',64),
  'retest_proposed_sha256','sha256:'||repeat('d',64),'retest_scope_sha256','sha256:'||repeat('e',64));
 -- Known vector independent of the SQL implementation, matching the JS
 -- sandbox identity format for an exact correction and unchanged test.
 identity:='sha256:'||encode(sha256(convert_to(
  'exact-private-corrective-retest-v1|00000000-0000-4000-8000-000000000001|00000000-0000-4000-8000-000000000002|work:'||
  repeat('b',32)||'|00000000-0000-4000-8000-000000000003|00000000-0000-4000-8000-000000000004|'||
  receipt||'|sha256:'||repeat('c',64)||'|sha256:'||repeat('d',64),'UTF8')),'hex');
 IF reality_internal.prepared_ci_execution_identity_v1(jsonb_build_object('preparation_receipt_sha256',receipt)) IS DISTINCT FROM receipt
  OR reality_internal.prepared_ci_execution_identity_v1(ctx) IS NOT NULL
  OR identity=receipt THEN RAISE EXCEPTION 'RETEST_IDENTITY_DEFAULT_OR_INCOMPLETE_SCOPE_INCORRECT';END IF;
 ctx:=ctx||jsonb_build_object('retest_identity_sha256',identity);
 IF reality_internal.prepared_ci_execution_identity_v1(ctx) IS DISTINCT FROM identity
  OR reality_internal.prepared_ci_execution_identity_v1(ctx||jsonb_build_object('retest_scope_sha256','sha256:'||repeat('f',64))) IS DISTINCT FROM identity
  OR reality_internal.prepared_ci_execution_identity_v1(ctx||jsonb_build_object('frozen_test_source_sha256','sha256:'||repeat('0',64))) IS NOT NULL
  OR reality_internal.prepared_ci_execution_identity_v1(ctx||jsonb_build_object('retest_attempt_id','00000000-0000-4000-8000-000000000005')) IS NOT NULL
 THEN RAISE EXCEPTION 'RETEST_IDENTITY_DRIFT_OR_INVALID_REBIND_ACCEPTED'; END IF;
END $retest_key$;

GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT ALL ON ALL TABLES IN SCHEMA reality_internal TO service_role;
DO $$ BEGIN
 IF has_function_privilege('authenticated','public.reality_read_exact_prepared_maintenance_ci_evidence_v1(uuid,uuid,text,text)','EXECUTE')
 OR has_function_privilege('anon','public.reality_read_exact_prepared_maintenance_ci_evidence_v1(uuid,uuid,text,text)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_read_exact_prepared_maintenance_ci_admission_v1(uuid,uuid,text,text,uuid)','EXECUTE')
 OR has_function_privilege('anon','public.reality_read_exact_prepared_maintenance_ci_admission_v1(uuid,uuid,text,text,uuid)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_claim_exact_prepared_maintenance_ci_admission_v1(uuid,uuid,text,text,uuid,uuid,uuid,text,text,text,text)','EXECUTE')
 OR has_function_privilege('anon','public.reality_claim_exact_prepared_maintenance_ci_admission_v1(uuid,uuid,text,text,uuid,uuid,uuid,text,text,text,text)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_pin_exact_prepared_ci_provider_run_v1(uuid,uuid,uuid,uuid,text,text)','EXECUTE')
 OR has_function_privilege('anon','public.reality_read_exact_prepared_ci_provider_run_v1(uuid,uuid,text,text,uuid)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_read_exact_prepared_maintenance_ci_stage_input_v1(uuid,uuid,uuid,text,text)','EXECUTE')
 OR has_function_privilege('anon','public.reality_read_exact_prepared_maintenance_ci_stage_input_v1(uuid,uuid,uuid,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'CI_PREPARATION_PUBLICLY_READABLE'; END IF;
END $$;
SET LOCAL ROLE service_role;
DO $test$
DECLARE
 o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); m uuid:=gen_random_uuid();
 e uuid:=gen_random_uuid(); r uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
 l uuid:=gen_random_uuid(); request uuid:=gen_random_uuid();
 work text:='work:'||repeat('f',32);
 source text:='https://github.com/example/repo/pull/99';
 action text:='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC';
 review text:='sha256:'||repeat('a',64); investigation text:='sha256:'||repeat('b',64);
 head text:='sha256:'||repeat('c',64); release text:=repeat('d',40);
 qualified_scope jsonb; envelope jsonb; candidate jsonb; draft jsonb; receipt text; proof jsonb;
 frozen text:=coalesce(nullif(current_setting('reality.prepared_fixture_source',true),''),repeat('fixture-only proof source ',5)||chr(10));
 frozen_hash text:='sha256:'||encode(sha256(convert_to(frozen,'UTF8')),'hex');
 target_path text:='src/reality-runtime.js'; target_blob text:=coalesce(nullif(current_setting('reality.prepared_fixture_source_blob',true),''),repeat('9',40));
 approval_request uuid:=gen_random_uuid(); duplicate_approval uuid:=gen_random_uuid(); approval_scope jsonb; approval_fp text; approval_receipt text; duplicate_receipt text;
 duplicate_release text:=repeat('7',40); duplicate_scope jsonb; duplicate_fp text;
 duplicate_worker uuid:=gen_random_uuid(); duplicate_lease uuid:=gen_random_uuid();
 approve_time timestamptz:=now(); admit_action text:='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 alias text:='fixture-canonical-preview.vercel.app'; branch text:='reality/fixture';
 runnable text:=coalesce(nullif(current_setting('reality.prepared_fixture_commit',true),''),repeat('8',40));
 artifact text:='sha256:'||encode(sha256(convert_to(array_to_json(ARRAY[
  'exact-prepared-ci-input-v1',runnable,target_path,target_blob,frozen_hash])::text,'UTF8')),'hex');
 previous text:=repeat('6',40); other_work text:='work:'||repeat('1',32);
 other_maintenance uuid:=gen_random_uuid(); other_event uuid:=gen_random_uuid();
 other_run uuid:=gen_random_uuid(); other_lease uuid:=gen_random_uuid(); other_request uuid:=gen_random_uuid();
 other_envelope jsonb; other_receipt text; other_draft jsonb;
 verify_event uuid; verify_worker uuid:=gen_random_uuid(); verify_lease uuid:=gen_random_uuid();
 dispatch_event uuid; dispatch_worker uuid:=gen_random_uuid(); dispatch_lease uuid:=gen_random_uuid();
 assertion_event uuid:=gen_random_uuid(); assertion_worker uuid:=gen_random_uuid(); assertion_lease uuid:=gen_random_uuid();
 assertion_activation uuid:=gen_random_uuid(); assertion_request uuid:=gen_random_uuid();
 assertion_action text:='INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY';
 assertion_contract jsonb:='{"schema":"reality-reviewed-frozen-assertion-v1","assertion_name":"isolated fixture","expected_failure_message":"ISOLATED_FIXTURE_NOT_READY","expected_value":"ready"}';
 expectation text; review_scope jsonb; published jsonb;
 retest jsonb; retest_key text; attempt uuid:=gen_random_uuid(); correction text:='sha256:'||repeat('e',64);
BEGIN
 qualified_scope:=jsonb_build_object('review_receipt_sha256',review,'investigation_receipt_sha256',investigation,
  'continuity_head_sha256',head,'continuity_revision',22,'continuity_root_id',gen_random_uuid(),
  'source_head_sha',runnable,'source_proof_sha256',head,'ci_provider_dispatch_authorized',false,
  'external_publication_authorized',false,'execution_authorized',false,'installation_authorized',false);
 envelope:=jsonb_build_object('diagnostic_event_id',e,'release_sha',release,'diagnostic_test_scope',qualified_scope,
  'action',action,'owner_id',o,'shift_id',s,'maintenance_id',m,'existing_original_work_id',work,'source_ref',source);
 candidate:=jsonb_build_object('state','DRAFT','test_source',frozen,'target_path',target_path,'target_blob_sha',target_blob);
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_object(
  'scope',envelope,'request_id',request,'candidate',candidate)::text,'UTF8')),'hex');
 draft:=jsonb_build_object('scope',envelope,'request_id',request,'worker_run_id',r,'state','DRAFT',
  'candidate',candidate,'receipt_sha256',receipt);
 INSERT INTO reality_internal.qualification_fixture VALUES(qualified_scope);
 INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1 VALUES
  (m,o,s,work,source,review,investigation,'CANDIDATE_READY',draft,jsonb_build_array(draft),false,false,NULL,NULL,NULL);
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES
  (e,o,s,work,source,'SHADOW_OBSERVED','VERIFIED_DIAGNOSTIC_TEST_PREPARATION',action,
   review,investigation,r,c,now(),head,22);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
  (r,'COMPLETED','DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION',now());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
  (r,o,s,c,release,'NORMAL_SIGNED_SHIFT',ARRAY[action],l);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
  (l,'preview-governed-employee-shift-worker',now());
 proof:=public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,m,work,receipt);
 IF NOT coalesce(proof @> jsonb_build_object('status','EXACT_FROZEN_CI_PREPARATION_EVIDENCE_VERIFIED',
  'frozen_test_source_sha256',frozen_hash,'target_source_path',target_path,'target_source_blob_sha',target_blob,
  'preparation_receipt_sha256',receipt,'original_work_id',work,'preparation_worker_run_id',r,
  'independent_ci_verified',false,'ci_provider_dispatch_authorized',false,'external_publication_authorized',false,
  'original_job_completed',false,'installation_authorized',false),false)
  OR proof ? 'candidate' OR proof ? 'test_source' THEN
   RAISE EXCEPTION 'EXACT_PREPARATION_NOT_SAFELY_READ_BACK: %',proof; END IF;
 IF public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,m,'work:'||repeat('0',32),receipt) IS NOT NULL
 OR public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,m,work,review) IS NOT NULL THEN
  RAISE EXCEPTION 'FOREIGN_ORIGINAL_OR_RECEIPT_ADMITTED'; END IF;
 IF NOT coalesce(public.reality_read_exact_prepared_maintenance_ci_stage_input_v1(o,s,m,work,receipt)
  @> jsonb_build_object('private_test_bytes',frozen,'private_staging_only',true,'execution_authorized',false),false)
 OR public.reality_read_exact_prepared_maintenance_ci_stage_input_v1(gen_random_uuid(),s,m,work,receipt) IS NOT NULL
 OR public.reality_read_exact_prepared_maintenance_ci_stage_input_v1(o,s,m,work,review) IS NOT NULL
 THEN RAISE EXCEPTION 'PRIVATE_STAGE_INPUT_NOT_EXACT_OWNER_AND_RECEIPT_BOUND';END IF;
 -- Both originals share the same source and have valid preparation.
 -- The signed approval for the first cannot authorize the second.
 other_envelope:=envelope||jsonb_build_object('diagnostic_event_id',other_event,
  'maintenance_id',other_maintenance,'existing_original_work_id',other_work);
 other_receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_object(
  'scope',other_envelope,'request_id',other_request,'candidate',candidate)::text,'UTF8')),'hex');
 other_draft:=draft||jsonb_build_object('scope',other_envelope,'request_id',other_request,
  'worker_run_id',other_run,'receipt_sha256',other_receipt);
 INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1 VALUES
  (other_maintenance,o,s,other_work,source,review,investigation,'CANDIDATE_READY',other_draft,
   jsonb_build_array(other_draft),false,false,NULL,NULL,NULL);
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES
  (other_event,o,s,other_work,source,'SHADOW_OBSERVED','VERIFIED_DIAGNOSTIC_TEST_PREPARATION',
   action,review,investigation,other_run,c,now(),head,22);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
  (other_run,'COMPLETED','DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION',now());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
  (other_run,o,s,c,release,'NORMAL_SIGNED_SHIFT',ARRAY[action],other_lease);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
  (other_lease,'preview-governed-employee-shift-worker',now());
 IF public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,other_maintenance,other_work,other_receipt) IS NULL
 THEN RAISE EXCEPTION 'SECOND_ORIGINAL_FIXTURE_NOT_PREPARED'; END IF;
 IF public.reality_read_exact_prepared_maintenance_ci_admission_v1(s,m,work,receipt,approval_request) IS NOT NULL
 THEN RAISE EXCEPTION 'PREPARATION_MINTED_ITS_OWN_APPROVAL'; END IF;
 SELECT jsonb_object_agg(key,value) INTO approval_scope FROM jsonb_each(proof)
 WHERE key=ANY(ARRAY['owner_id','shift_id','maintenance_id','original_work_id','source_ref','source_head_sha',
  'source_proof_sha256','continuity_root_id','continuity_head_sha256','continuity_revision','preparation_receipt_sha256',
  'independent_review_receipt_sha256','frozen_test_source_sha256','target_source_path','target_source_blob_sha']);
 approval_scope:=approval_scope||jsonb_build_object('capability_key',admit_action,
  'target_environment','CANONICAL_BENCHMARK_PREVIEW','release_sha',release,'release_ref',branch,
  'provider_release_proof_sha256',head,'independent_isolation_proof_sha256',review,
  'plan_fingerprint',review,
  'approved_runnable_commit_sha',runnable,'approved_runnable_artifact_sha256',artifact,
  'prepared_ci_sandbox_session_id','sbx_prepared_fixture','prepared_ci_runner_proof_sha256',review,
  'isolated_frozen_ci_only',true,'assertion_review_required',true,
  'external_publication_authorized',false,'child_execution_enabled',false,
  'parent_delivery_enabled',false,'installation_authorized',false,'replay_authorized',false,'production_changed',false);
 IF NOT reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,approval_scope)
 OR reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,
  approval_scope||jsonb_build_object('original_work_id',other_work))
 OR reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,
  approval_scope||jsonb_build_object('frozen_test_source_sha256',review))
 OR reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,
  approval_scope||'{"activation_artifact":{} }'::jsonb)
 THEN RAISE EXCEPTION 'CONTROLLER_EXACT_FROZEN_SCOPE_NOT_FAIL_CLOSED'; END IF;
 retest_key:='sha256:'||encode(sha256(convert_to(concat_ws('|','exact-private-corrective-retest-v1',
  o,s,work,m,attempt,receipt,frozen_hash,correction),'UTF8')),'hex');
 retest:=approval_scope||jsonb_build_object('retest_identity_sha256',retest_key,'retest_attempt_id',attempt,
  'retest_attempt_number',2,'retest_model_response_id','resp_fixture',
  'retest_proposed_sha256',correction,'retest_scope_sha256',review,
  'prepared_ci_sandbox_name','reality-retest-'||substring(retest_key from 8 for 40),
  'approved_runnable_artifact_sha256','sha256:'||encode(sha256(convert_to(replace(jsonb_build_array(
   'exact-private-corrective-runnable-v1',retest_key,runnable,target_path,correction,frozen_hash)::text,', ',','),'UTF8')),'hex'));
 IF reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,retest)
 THEN RAISE EXCEPTION 'CORRECTIVE_SCOPE_USED_WITHOUT_CLOSED_BUILDER'; END IF;
 PERFORM set_config('fixture.exact_retest_expected',jsonb_build_object(
  'provider','PRIVATE_FROZEN_CI','require_private_stage',true,'owner_id',o,'shift_id',s,
  'attempt_id',attempt,'attempt_number',2,'original_work_id',work,'source_commit_sha',runnable,
  'proposed_sha256',correction,'model_response_id','resp_fixture')::text,true);
 PERFORM set_config('fixture.exact_retest_candidate',jsonb_build_object(
  'status','SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION','private_stage_scope_verified',true,
  'read_only',true,'dispatch_authorized',false,'installation_authorized',false,'original_job_completed',false,
  'production_changed',false,'maintenance_id',m,'source_ref',source,'source_path',target_path,'source_blob_sha',target_blob,
  'preparation_receipt_sha256',receipt,'frozen_test_source_sha256',frozen_hash,'retest_scope_sha256',review,
  'attempt_id',attempt,'attempt_number',2,'proposed_sha256',correction,'model_response_id','resp_fixture')::text,true);
 IF NOT reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,retest)
  OR reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,retest||jsonb_build_object('approved_runnable_artifact_sha256',artifact))
  OR reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,retest||jsonb_build_object('assertion_review_required',false))
  OR reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,retest||jsonb_build_object('retest_scope_sha256',investigation))
  OR reality_internal.exact_prepared_ci_approval_scope_current_v1(o,s,retest||jsonb_build_object('retest_model_response_id','resp_other'))
 THEN RAISE EXCEPTION 'CORRECTIVE_RELEASE_ADMISSION_NOT_BOUND_TO_CLOSED_ATTEMPT'; END IF;
 RAISE NOTICE 'CORRECTIVE_RELEASE_ADMISSION_REQUIRES_EXACT_CLOSED_ATTEMPT_AND_UNCHANGED_TEST';
 approval_fp:='sha256:'||encode(sha256(convert_to(concat_ws('|',o::text,s::text,alias,release,branch,
  admit_action,previous,branch,'12345',head,review,approval_scope::text),'UTF8')),'hex');
 approval_receipt:='sha256:'||encode(sha256(convert_to(concat_ws('|','APPROVED',approval_request::text,
  approval_fp,o::text,approve_time::text),'UTF8')),'hex');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES
  (approval_request,o,s,alias,release,branch,admit_action,previous,branch,12345,head,review,
   approval_scope,approval_fp,'APPROVED_ONCE',now()-interval '1 minute',now()+interval '1 minute',
   approve_time,approval_receipt,NULL,NULL);
 -- A different controller request can have its own valid permission
 -- receipt but it cannot spend the same preparation twice.
 duplicate_scope:=approval_scope||jsonb_build_object('release_sha',duplicate_release);
 duplicate_fp:='sha256:'||encode(sha256(convert_to(concat_ws('|',o::text,s::text,alias,duplicate_release,branch,
  admit_action,previous,branch,'12345',head,review,duplicate_scope::text),'UTF8')),'hex');
 duplicate_receipt:='sha256:'||encode(sha256(convert_to(concat_ws('|','APPROVED',duplicate_approval::text,
  duplicate_fp,o::text,approve_time::text),'UTF8')),'hex');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES
  (duplicate_approval,o,s,alias,duplicate_release,branch,admit_action,previous,branch,12345,head,review,
   duplicate_scope,duplicate_fp,'APPROVED_ONCE',now()-interval '1 minute',now()+interval '1 minute',
   approve_time,duplicate_receipt,NULL,NULL);
 IF public.reality_read_exact_prepared_maintenance_ci_admission_v1(s,m,work,receipt,duplicate_approval) IS NULL
 THEN RAISE EXCEPTION 'DUPLICATE_APPROVAL_FIXTURE_NOT_INDEPENDENTLY_VALID'; END IF;
 proof:=public.reality_read_exact_prepared_maintenance_ci_admission_v1(s,m,work,receipt,approval_request);
 IF NOT coalesce(proof @> jsonb_build_object('status','EXACT_PREPARED_FROZEN_CI_INDEPENDENT_ADMISSION_VERIFIED',
  'approved_runnable_commit_sha',runnable,'approved_runnable_artifact_sha256',artifact,
  'ci_provider_dispatch_authorized',false,'dispatch_claim_required',true,'installation_authorized',false),false)
 THEN RAISE EXCEPTION 'EXACT_AUTHORITY_NOT_RECOGNIZED %',proof; END IF;
 IF public.reality_read_exact_prepared_maintenance_ci_admission_v1(s,other_maintenance,other_work,other_receipt,approval_request) IS NOT NULL
 THEN RAISE EXCEPTION 'SECOND_ORIGINAL_BORROWED_APPROVAL'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=approval_scope||
  jsonb_build_object('approved_runnable_commit_sha',previous) WHERE request_id=approval_request;
 IF public.reality_read_exact_prepared_maintenance_ci_admission_v1(s,m,work,receipt,approval_request) IS NOT NULL
 THEN RAISE EXCEPTION 'CHANGED_ARTIFACT_INHERITED_APPROVAL'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=approval_scope,expires_at=now()-interval '1 second' WHERE request_id=approval_request;
 IF public.reality_read_exact_prepared_maintenance_ci_admission_v1(s,m,work,receipt,approval_request) IS NOT NULL
 THEN RAISE EXCEPTION 'EXPIRED_APPROVAL_READMITTED'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=now()+interval '5 minutes'
 WHERE request_id=approval_request;
 RESET ROLE;
 IF reality_internal.stage_prepared_ci_approval_wake_v1(o,s,release,review) IS NOT NULL
 THEN RAISE EXCEPTION 'DECLARED_ASSERTION_REVIEW_WAS_BYPASSED';END IF;
 SET LOCAL ROLE service_role;
 expectation:='sha256:'||encode(sha256(convert_to(replace(jsonb_build_array(
  assertion_contract->>'schema',work,s::text,receipt,frozen_hash,review,
  assertion_contract->>'assertion_name',assertion_contract->>'expected_failure_message',
  assertion_contract->>'expected_value')::text,', ',','),'UTF8')),'hex');
 review_scope:=approval_scope||jsonb_build_object('approval_request_id',approval_request,
  'reviewed_assertion_sha256',expectation,'independent_review_receipt_sha256',review,
  'assertion_review_only',true,'assertion_review_contract',assertion_contract);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (request_id,owner_id,shift_id,scheduled_alias,release_sha,release_ref,capability_key,runtime_scope,
   proposal_fingerprint,state,prepared_at,expires_at,claim_id,claimed_at)
 VALUES (assertion_request,o,s,alias,release,branch,assertion_action,review_scope,
   'sha256:'||repeat('f',64),'CLAIMED_ONCE',now()-interval '1 minute',now()+interval '5 minutes',assertion_activation,now());
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
  (assertion_worker,'STARTED','EXACT_ASSERTION_REVIEW',NULL,clock_timestamp());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
  (assertion_worker,o,s,assertion_activation,release,'NORMAL_SIGNED_SHIFT',ARRAY[assertion_action],assertion_lease,clock_timestamp());
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
  (assertion_lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '5 minutes');
 RESET ROLE;
 IF reality_internal.stage_exact_prepared_ci_assertion_review_wake_v1(gen_random_uuid()) IS NOT NULL
 THEN RAISE EXCEPTION 'UNAUTHORIZED_ASSERTION_REVIEW_WAKE_STAGED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=review_scope||
  jsonb_build_object('original_work_id',other_work) WHERE request_id=assertion_request;
 IF reality_internal.stage_exact_prepared_ci_assertion_review_wake_v1(assertion_activation) IS NOT NULL
 THEN RAISE EXCEPTION 'FOREIGN_ORIGINAL_ASSERTION_REVIEW_WAKE_STAGED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=review_scope WHERE request_id=assertion_request;
 assertion_event:=reality_internal.stage_exact_prepared_ci_assertion_review_wake_v1(assertion_activation);
 IF assertion_event IS NULL OR reality_internal.stage_exact_prepared_ci_assertion_review_wake_v1(assertion_activation) IS NOT NULL
  OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=assertion_event
   AND original_work_id=work AND previous_receipt_sha256=receipt AND source_receipt_sha256=review
   AND state='SHADOW_PENDING' AND governed_wake_worker_run_id IS NULL)
 THEN RAISE EXCEPTION 'EXACT_PREPARATION_DID_NOT_STAGE_ONE_UNCLAIMED_REVIEW_WAKE';END IF;
 RAISE NOTICE 'EXACT_FROZEN_PREPARATION_STAGED_ONE_INDEPENDENT_ASSERTION_REVIEW_WAKE';
 SET LOCAL ROLE service_role;
 -- Simulate only the existing signed network delivery and claim, not event creation.
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=assertion_worker WHERE event_id=assertion_event;
 IF public.reality_publish_exact_prepared_ci_assertion_review_v1(approval_request,
  assertion_event,assertion_worker,dispatch_lease,assertion_contract) IS NOT NULL
 OR public.reality_publish_exact_prepared_ci_assertion_review_v1(approval_request,
  assertion_event,assertion_worker,assertion_lease,assertion_contract||'{"expected_value":"wrong"}'::jsonb) IS NOT NULL
 THEN RAISE EXCEPTION 'UNAUTHORIZED_FROZEN_ASSERTION_PUBLICATION';END IF;
 published:=public.reality_publish_exact_prepared_ci_assertion_review_v1(approval_request,
  assertion_event,assertion_worker,assertion_lease,assertion_contract);
 IF NOT coalesce(published @> jsonb_build_object('reviewed_assertion_sha256',expectation,
  'read_only',true,'execution_authorized',false,'original_work_id',work),false)
 OR public.reality_publish_exact_prepared_ci_assertion_review_v1(approval_request,
  assertion_event,assertion_worker,assertion_lease,assertion_contract) IS DISTINCT FROM published
 THEN RAISE EXCEPTION 'ASSERTION_REVIEW_NOT_DURABLE';END IF;
 RESET ROLE;
 IF reality_internal.stage_prepared_ci_approval_wake_v1(o,s,release,review) IS NOT NULL
 THEN RAISE EXCEPTION 'DISPATCH_WAKE_STAGED_BEFORE_ASSERTION_REVIEW_LEASE_RELEASE';END IF;
 SET LOCAL ROLE service_role;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp()
 WHERE run_id=assertion_worker;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp()
 WHERE claim_id=assertion_lease;
 RAISE NOTICE 'EXACT_INDEPENDENT_ASSERTION_REVIEW_PUBLISHED_BEFORE_DISPATCH';
 RESET ROLE;
 IF reality_internal.stage_prepared_ci_approval_wake_v1(o,s,previous,review) IS NOT NULL
 THEN RAISE EXCEPTION 'STALE_RELEASE_COULD_STAGE_PREPARED_WAKE'; END IF;
 dispatch_event:=reality_internal.stage_prepared_ci_approval_wake_v1(o,s,release,review);
 IF dispatch_event IS NULL OR reality_internal.stage_prepared_ci_approval_wake_v1(o,s,release,review) IS NOT NULL
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1
  WHERE event_id=dispatch_event AND owner_id=o AND original_work_id=work AND source_receipt_sha256=receipt
   AND previous_receipt_sha256=approval_receipt AND signal_kind='PREPARED_CI_ADMISSION_APPROVED'
   AND state='SHADOW_PENDING' AND governed_wake_requested_at IS NOT NULL AND governed_wake_worker_run_id IS NULL)
 THEN RAISE EXCEPTION 'EXACT_APPROVAL_DID_NOT_STAGE_SINGLE_DURABLE_WAKE'; END IF;
 SET LOCAL ROLE service_role;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=dispatch_worker
 WHERE event_id=dispatch_event;
 IF NOT coalesce(public.reality_resolve_prepared_ci_approval_for_release_v1(
  s,m,work,receipt,release,dispatch_event,dispatch_worker)
  @> jsonb_build_object('approval_request_id',approval_request),false)
 OR public.reality_resolve_prepared_ci_approval_for_release_v1(s,m,work,receipt,release,other_event,dispatch_worker) IS NOT NULL
 OR public.reality_resolve_prepared_ci_approval_for_release_v1(s,m,work,receipt,duplicate_release,dispatch_event,other_run) IS NOT NULL
 THEN RAISE EXCEPTION 'APPROVAL_RESOLVER_ACCEPTED_WRONG_SIGNED_WAKE'; END IF;
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
  (dispatch_worker,'STARTED','EXACT_CI_DISPATCH',NULL,now());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
  (dispatch_worker,o,s,c,release,'NORMAL_SIGNED_SHIFT',ARRAY[admit_action],dispatch_lease,now());
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
  (dispatch_lease,'preview-governed-employee-shift-worker',NULL,now()-interval '2 minutes',now()-interval '1 minute');
 IF public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
  s,m,work,receipt,approval_request,dispatch_worker,dispatch_lease,runnable,artifact,'sbx_prepared_fixture',review) IS NOT NULL
 THEN RAISE EXCEPTION 'EXPIRED_RUNNER_LEASE_SPENT_APPROVAL'; END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET lease_expires_at=now()+interval '5 minutes'
 WHERE claim_id=dispatch_lease;
 IF public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
  s,other_maintenance,other_work,other_receipt,approval_request,dispatch_worker,dispatch_lease,runnable,artifact,'sbx_prepared_fixture',review) IS NOT NULL
 OR public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
  s,m,work,receipt,approval_request,r,l,runnable,artifact,'sbx_prepared_fixture',review) IS NOT NULL
 OR public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
  s,m,work,receipt,approval_request,dispatch_worker,dispatch_lease,previous,artifact,'sbx_prepared_fixture',review) IS NOT NULL
 OR public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
  s,m,work,receipt,approval_request,dispatch_worker,dispatch_lease,runnable,artifact,'sbx_other_fixture',review) IS NOT NULL
 OR public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
  s,m,work,receipt,approval_request,dispatch_worker,dispatch_lease,runnable,artifact,'sbx_prepared_fixture',head) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_ORIGINAL_WORKER_ARTIFACT_OR_SESSION_SPENT_APPROVAL'; END IF;
 RAISE NOTICE 'EXACT_APPROVED_DISPATCH_WAKE_STAGED_ONCE_AFTER_INDEPENDENT_REVIEW_CLOSEOUT';
 proof:=public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
  s,m,work,receipt,approval_request,dispatch_worker,dispatch_lease,runnable,artifact,'sbx_prepared_fixture',review);
 IF NOT coalesce(proof @> jsonb_build_object('status','EXACT_PREPARED_FROZEN_CI_DISPATCH_AUTHORITY_CLAIMED_ONCE',
  'dispatch_worker_run_id',dispatch_worker,'approval_request_id',approval_request,
  'ci_provider_dispatch_authorized',true,'dispatch_attempted',false,'execution_authorized',false,
  'installation_authorized',false,'independent_ci_verified',false),false)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1
   WHERE request_id=approval_request AND state='CLAIMED_ONCE' AND claim_id::text=proof->>'dispatch_claim_id')
 THEN RAISE EXCEPTION 'EXACT_APPROVED_RUNNER_COULD_NOT_CLAIM %',proof; END IF;
 IF public.reality_read_exact_prepared_ci_provider_run_v1(s,m,work,receipt,approval_request) IS NOT NULL
 THEN RAISE EXCEPTION 'UNRESOLVED_CLAIM_READ_AS_PINNED'; END IF;
 IF public.reality_pin_exact_prepared_ci_provider_run_v1(
  approval_request,(proof->>'dispatch_claim_id')::uuid,dispatch_worker,dispatch_lease,
  'sbx_other_fixture','cmd_prepared_fixture') IS NOT NULL
 OR NOT coalesce(public.reality_pin_exact_prepared_ci_provider_run_v1(
  approval_request,(proof->>'dispatch_claim_id')::uuid,dispatch_worker,dispatch_lease,
  'sbx_prepared_fixture','cmd_prepared_fixture') @> jsonb_build_object(
   'original_work_id',work,'preparation_receipt_sha256',receipt,
   'provider_command_id','cmd_prepared_fixture','independent_ci_verified',false),false)
 THEN RAISE EXCEPTION 'EXACT_COMMAND_PIN_NOT_BOUND_TO_CLAIM'; END IF;
 IF public.reality_pin_exact_prepared_ci_provider_run_v1(
  approval_request,(proof->>'dispatch_claim_id')::uuid,dispatch_worker,dispatch_lease,
  'sbx_prepared_fixture','cmd_duplicate_fixture') IS NOT NULL
 OR public.reality_pin_exact_prepared_ci_provider_run_v1(
  approval_request,(proof->>'dispatch_claim_id')::uuid,dispatch_worker,dispatch_lease,
  'sbx_prepared_fixture','cmd_prepared_fixture') IS NULL
 THEN RAISE EXCEPTION 'PROVIDER_PIN_OVERWRITTEN_OR_NOT_IDEMPOTENT'; END IF;
 IF NOT coalesce(public.reality_read_exact_prepared_ci_provider_run_v1(s,m,work,receipt,approval_request)
  @> jsonb_build_object('provider_command_id','cmd_prepared_fixture','independent_ci_verified',false,
   'execution_authorized',false,'continuity_head_sha256',head),false)
 OR public.reality_read_exact_prepared_ci_provider_run_v1(s,other_maintenance,other_work,other_receipt,approval_request) IS NOT NULL
 THEN RAISE EXCEPTION 'INDEPENDENT_READER_NOT_EXACT_ORIGINAL_BOUND'; END IF;
 IF public.reality_record_exact_prepared_ci_exit_observation_v1(approval_request,(proof->>'dispatch_claim_id')::uuid,
  'sbx_prepared_fixture','cmd_prepared_fixture',dispatch_worker,dispatch_lease,1) IS NOT NULL
 THEN RAISE EXCEPTION 'DISPATCH_WORKER_SELF_VERIFIED'; END IF;
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
  (verify_worker,'STARTED','PRIVATE_CI_PROCESS_OBSERVATION',NULL,clock_timestamp());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
  (verify_worker,o,s,c,release,'NORMAL_SIGNED_SHIFT',ARRAY['READ_EXACT_PREPARED_PRIVATE_CI_OUTCOME_NO_REPLAY'],verify_lease,clock_timestamp());
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
  (verify_lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '5 minutes');
 RESET ROLE;
 IF reality_internal.stage_prepared_ci_verification_wake_v1(o,s,release,review) IS NOT NULL
 THEN RAISE EXCEPTION 'VERIFICATION_WOKE_BEFORE_DISPATCH_LEASE_RELEASE'; END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
  finished_at=clock_timestamp(),worker_stage='EXACT_PREPARED_CI_SIGNED_DISPATCH' WHERE run_id=dispatch_worker;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp()
 WHERE claim_id=dispatch_lease;
 verify_event:=reality_internal.stage_prepared_ci_verification_wake_v1(o,s,release,review);
 IF verify_event IS NULL OR reality_internal.stage_prepared_ci_verification_wake_v1(o,s,release,review) IS NOT NULL
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.event_id=verify_event
  AND e.original_work_id=work AND e.previous_receipt_sha256=receipt AND e.continuity_head_sha256=head
  AND e.signal_next_action='READ_EXACT_PREPARED_PRIVATE_CI_OUTCOME_NO_REPLAY')
 THEN RAISE EXCEPTION 'EXACT_PIN_DID_NOT_WAKE_INDEPENDENT_READER_ONCE'; END IF;
 SET LOCAL ROLE service_role;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=verify_worker
 WHERE event_id=verify_event;
 IF NOT coalesce(public.reality_record_exact_prepared_ci_exit_observation_v1(approval_request,(proof->>'dispatch_claim_id')::uuid,
  'sbx_prepared_fixture','cmd_prepared_fixture',verify_worker,verify_lease,1)
  @> jsonb_build_object('test_verdict_verified',false,'replay_authorized',false,'provider_exit_code',1,'original_work_id',work),false)
 THEN RAISE EXCEPTION 'DISTINCT_SIGNED_WORKER_COULD_NOT_RETURN_PROCESS_OBSERVATION'; END IF;
 IF public.reality_record_exact_prepared_ci_exit_observation_v1(approval_request,(proof->>'dispatch_claim_id')::uuid,
  'sbx_prepared_fixture','cmd_prepared_fixture',verify_worker,verify_lease,0) IS NOT NULL
 THEN RAISE EXCEPTION 'RECORDED_EXIT_OBSERVATION_COULD_BE_REWRITTEN'; END IF;
 -- Exercise the assertion published through the separately signed pre-dispatch review.
 <<assertion_receipt_case>>
 DECLARE stored_exit jsonb; saved_assertion jsonb; saved_approval_scope jsonb;
  transcript text:='sha256:'||repeat('b',64);
  dispatch_claim uuid:=(proof->>'dispatch_claim_id')::uuid;
 BEGIN
  stored_exit:=public.reality_record_exact_prepared_ci_exit_observation_v1(approval_request,dispatch_claim,
   'sbx_prepared_fixture','cmd_prepared_fixture',verify_worker,verify_lease,1);
  IF public.reality_publish_exact_prepared_ci_assertion_review_v1(approval_request,
    assertion_event,assertion_worker,assertion_lease,assertion_contract) IS NOT NULL
  THEN RAISE EXCEPTION 'ASSERTION_REVIEW_COULD_BE_PUBLISHED_AFTER_DISPATCH';END IF;
  IF NOT coalesce(public.reality_read_exact_prepared_ci_provider_run_v1(s,m,work,receipt,approval_request)
   #>>'{reviewed_frozen_assertion,reviewed_assertion_sha256}'=expectation,false)
  THEN RAISE EXCEPTION 'EXACT_PIN_DID_NOT_CARRY_ASSERTION_REVIEW';END IF;
  IF public.reality_record_exact_prepared_ci_assertion_evidence_v1(approval_request,dispatch_claim,
    'sbx_prepared_fixture','cmd_prepared_fixture',verify_worker,dispatch_lease,stored_exit->>'receipt_sha256',
    expectation,transcript,'REVIEWED_ASSERTION_REPRODUCED') IS NOT NULL
   OR public.reality_record_exact_prepared_ci_assertion_evidence_v1(approval_request,dispatch_claim,
    'sbx_prepared_fixture','cmd_prepared_fixture',verify_worker,verify_lease,stored_exit->>'receipt_sha256',
    expectation,transcript,'REVIEWED_ASSERTION_PASSED') IS NOT NULL
  THEN RAISE EXCEPTION 'WRONG_LEASE_OR_CONTRADICTORY_ASSERTION_ACCEPTED';END IF;
  saved_assertion:=public.reality_record_exact_prepared_ci_assertion_evidence_v1(approval_request,dispatch_claim,
   'sbx_prepared_fixture','cmd_prepared_fixture',verify_worker,verify_lease,stored_exit->>'receipt_sha256',
   expectation,transcript,'REVIEWED_ASSERTION_REPRODUCED');
  IF NOT coalesce(saved_assertion @> jsonb_build_object('status','EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_RECORDED',
   'asserted_outcome','REVIEWED_ASSERTION_REPRODUCED','original_work_id',work,
   'test_verdict_verified',false,'next_action_authorized',false,'continuity_return_verified',false),false)
   OR public.reality_record_exact_prepared_ci_assertion_evidence_v1(approval_request,dispatch_claim,
    'sbx_prepared_fixture','cmd_prepared_fixture',verify_worker,verify_lease,stored_exit->>'receipt_sha256',
    expectation,transcript,'REVIEWED_ASSERTION_REPRODUCED') IS DISTINCT FROM saved_assertion
   OR public.reality_record_exact_prepared_ci_assertion_evidence_v1(approval_request,dispatch_claim,
    'sbx_prepared_fixture','cmd_prepared_fixture',verify_worker,verify_lease,stored_exit->>'receipt_sha256',
    expectation,'sha256:'||repeat('c',64),'REVIEWED_ASSERTION_REPRODUCED') IS NOT NULL
  THEN RAISE EXCEPTION 'ASSERTION_EVIDENCE_NOT_DURABLE_OR_IMMUTABLE';END IF;
  RAISE NOTICE 'EXACT_ASSERTION_EVIDENCE_APPENDED_WITHOUT_EXECUTION_AUTHORITY';
  RESET ROLE;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(reality_internal.qualify_closed_prepared_maintenance_ci_v1(s)) q
   WHERE q->>'original_work_id'=work AND q ? 'verified_assertion_return')
  THEN RAISE EXCEPTION 'ACTIVE_VERIFIER_RETURN_QUALIFIED_BEFORE_CLOSEOUT';END IF;
  UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
   worker_stage='WORKER_RESPONSE_PUBLICATION',finished_at=clock_timestamp() WHERE run_id=verify_worker;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(reality_internal.qualify_closed_prepared_maintenance_ci_v1(s)) q
   WHERE q->>'original_work_id'=work AND q ? 'verified_assertion_return')
  THEN RAISE EXCEPTION 'VERIFIER_RETURN_QUALIFIED_BEFORE_LEASE_RELEASE';END IF;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=verify_lease;
  IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(reality_internal.qualify_closed_prepared_maintenance_ci_v1(s)) q
   WHERE q->>'original_work_id'=work AND q->'verified_assertion_return' @> jsonb_build_object(
    'assertion_receipt_sha256',saved_assertion->'receipt_sha256',
    'next_qualified_action','QUALIFY_EXACT_PRIVATE_CI_REFINEMENT_NO_REPLAY',
    'execution_authorized',false,'replay_authorized',false,'installation_authorized',false))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(reality_internal.qualify_closed_prepared_maintenance_ci_v1(s)) q
    WHERE q->>'original_work_id'=other_work AND q ? 'verified_assertion_return')
  THEN RAISE EXCEPTION 'CLOSED_ASSERTION_DID_NOT_RETURN_TO_ITS_EXACT_QUALIFIER';END IF;
  RAISE NOTICE 'EXACT_PRIVATE_CI_ASSERTION_RETURNED_TO_QUALIFIER_AFTER_SIGNED_CLOSEOUT';
  IF NOT coalesce(reality_internal.read_exact_private_recovery_failure_evidence_v1(o,s,work,source,
   head,(qualified_scope->>'continuity_root_id')::uuid,head,22) @> jsonb_build_object(
    'schema','reality-verified-recovery-failure-v1','provider','PRIVATE_FROZEN_CI',
    'evidence_sha256',saved_assertion->'receipt_sha256','tested_commit_sha',runnable,
    'tested_subject_sha256',artifact,'tested_subject_kind','APPROVED_RUNNABLE_ARTIFACT',
    'editable_source',jsonb_build_object('commit_sha',runnable,'path',target_path,'blob_sha',target_blob,
     'frozen_test_source_sha256',frozen_hash),
    'execution_authorized',false,'provider_receipt',jsonb_build_object('provider_command_id','cmd_prepared_fixture')),false)
   OR reality_internal.read_exact_private_recovery_failure_evidence_v1(o,s,other_work,source,
    head,(qualified_scope->>'continuity_root_id')::uuid,head,22) IS NOT NULL
   OR reality_internal.read_exact_private_recovery_failure_evidence_v1(o,s,work,source,
    head,(qualified_scope->>'continuity_root_id')::uuid,head,23) IS NOT NULL
  THEN RAISE EXCEPTION 'PRIVATE_FAILURE_CONTRACT_WRONG_ARTIFACT_OR_CONTINUITY';END IF;
  SELECT runtime_scope INTO STRICT saved_approval_scope FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=approval_request;
  UPDATE reality_internal.governed_worker_release_approvals_v1
  SET runtime_scope=runtime_scope||jsonb_build_object('target_source_blob_sha',repeat('0',40))
  WHERE request_id=approval_request;
  IF reality_internal.read_exact_private_recovery_failure_evidence_v1(o,s,work,source,
    head,(qualified_scope->>'continuity_root_id')::uuid,head,22) IS NOT NULL
  THEN RAISE EXCEPTION 'PRIVATE_FAILURE_ACCEPTED_DIFFERENT_EDITABLE_SOURCE'; END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=saved_approval_scope
  WHERE request_id=approval_request;
  RAISE NOTICE 'PRIVATE_FAILURE_ACCEPTED_WITHOUT_GITHUB_IDENTITY_OR_EXECUTION_AUTHORITY';
  <<exact_corrective_return>>
  DECLARE
   retest_request uuid:=gen_random_uuid(); retest_claim uuid:=gen_random_uuid();
   original_dispatch jsonb; corrected_evidence jsonb; actual jsonb; exact_preparation jsonb;
   corrected_exit jsonb; demand jsonb; decision jsonb; successor_event uuid;
   outcome_worker uuid:=gen_random_uuid(); outcome_lease uuid:=gen_random_uuid();
   return_worker uuid:=gen_random_uuid(); return_lease uuid:=gen_random_uuid();
  BEGIN
   SELECT exact_test_dispatch INTO STRICT original_dispatch
    FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=approval_request;
   corrected_exit:=((original_dispatch->'independent_process_observation')-'status'-'receipt_sha256')||
    jsonb_build_object('approval_request_id',retest_request,'dispatch_claim_id',retest_claim,'provider_exit_code',0,
     'independent_worker_run_id',outcome_worker,'provider_command_id','cmd_corrective_return_fixture','runner_session_id','sbx_corrective_return_fixture');
   corrected_exit:=corrected_exit||jsonb_build_object('status','EXACT_PRIVATE_CI_EXIT_OBSERVATION_RECORDED',
    'receipt_sha256','sha256:'||encode(sha256(convert_to(corrected_exit::text,'UTF8')),'hex'));
   corrected_evidence:=((original_dispatch->'independent_assertion_evidence')-'status'-'receipt_sha256')||
    jsonb_build_object('approval_request_id',retest_request,'dispatch_claim_id',retest_claim,
     'execution_identity_sha256',retest_key,'asserted_outcome','REVIEWED_ASSERTION_PASSED',
     'independent_worker_run_id',outcome_worker,'exit_receipt_sha256',corrected_exit->'receipt_sha256',
     'provider_command_id','cmd_corrective_return_fixture','runner_session_id','sbx_corrective_return_fixture');
   corrected_evidence:=corrected_evidence||jsonb_build_object(
    'status','EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_RECORDED',
    'receipt_sha256','sha256:'||encode(sha256(convert_to(corrected_evidence::text,'UTF8')),'hex'));
   -- Direct fixture rows exercise return selection only, not a provider run.
   INSERT INTO reality_internal.governed_worker_release_approvals_v1
    (request_id,owner_id,shift_id,scheduled_alias,release_sha,capability_key,runtime_scope,
     proposal_fingerprint,state,claim_id,exact_test_dispatch)
   VALUES(retest_request,o,s,'fixture-retest.vercel.app',release,admit_action,retest,'sha256:'||repeat('5',64),'CLAIMED_ONCE',retest_claim,
    original_dispatch||jsonb_build_object('execution_identity_sha256',retest_key,'independent_assertion_evidence',corrected_evidence,
     'command_id','cmd_corrective_return_fixture','session_id','sbx_corrective_return_fixture',
     'independent_process_observation',corrected_exit));
   INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
    (outcome_worker,'COMPLETED','EXACT_PREPARED_CI_INDEPENDENT_OBSERVATION',now(),now()-interval '5 seconds');
   INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
    (outcome_worker,o,s,gen_random_uuid(),release,'NORMAL_SIGNED_SHIFT',ARRAY['READ_EXACT_PREPARED_PRIVATE_CI_OUTCOME_NO_REPLAY'],outcome_lease,now());
   INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
    (outcome_lease,'preview-governed-employee-shift-worker',now(),now()-interval '1 minute',now()+interval '5 minutes');
   INSERT INTO reality_internal.final_loop_resume_events_v1(owner_id,shift_id,original_work_id,source_ref,state,signal_kind,
    signal_next_action,source_receipt_sha256,previous_receipt_sha256,governed_wake_worker_run_id)
   VALUES(o,s,work,source,'SHADOW_OBSERVED','PREPARED_CI_COMMAND_PINNED','READ_EXACT_PREPARED_PRIVATE_CI_OUTCOME_NO_REPLAY',
    corrected_exit->>'receipt_sha256',retest_key,outcome_worker);
   exact_preparation:=reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(s,m,work,receipt);
   actual:=reality_internal.read_closed_prepared_ci_assertion_return_v1(exact_preparation);
   IF NOT coalesce(actual @> jsonb_build_object('approval_request_id',retest_request,'execution_identity_sha256',retest_key,
     'corrective_retest',true,'next_qualified_action','VERIFY_EXACT_PRIVATE_CI_CORRECTION_FOR_INSTALL_REVIEW',
     'installation_authorized',false,'execution_authorized',false,'replay_authorized',false),false)
   THEN RAISE EXCEPTION 'CORRECTIVE_RESULT_LOST_BEHIND_ORIGINAL_ASSERTION %',actual;END IF;
   IF reality_internal.stage_private_corrective_verdict_wake_v1(retest_request) IS NOT NULL
   THEN RAISE EXCEPTION 'SUCCESSOR_WOKE_WITHOUT_CURRENT_VERIFIER_WARRANT';END IF;
   PERFORM set_config('fixture.verdict_owner',o::text,true);
   PERFORM set_config('fixture.verdict_shift',s::text,true);
   PERFORM set_config('fixture.verdict_plan',review,true);
   PERFORM set_config('fixture.verdict_maintenance',m::text,true);
   PERFORM set_config('fixture.verdict_source',source,true);
   UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL WHERE claim_id=outcome_lease;
   IF reality_internal.stage_private_corrective_verdict_wake_v1(retest_request) IS NOT NULL
   THEN RAISE EXCEPTION 'SUCCESSOR_WOKE_BEFORE_VERIFIER_LEASE_CLOSED';END IF;
   UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=now() WHERE claim_id=outcome_lease;
   demand:=reality_internal.read_private_corrective_verdict_demand_v1(retest_request);
   successor_event:=reality_internal.stage_private_corrective_verdict_wake_v1(retest_request);
   IF successor_event IS NULL OR reality_internal.stage_private_corrective_verdict_wake_v1(retest_request) IS NOT NULL
    OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=successor_event
     AND signal_kind='PREPARED_CI_CORRECTIVE_VERDICT' AND source_receipt_sha256=demand->>'receipt_sha256')
   THEN RAISE EXCEPTION 'EXACT_CORRECTIVE_VERDICT_DID_NOT_CREATE_ONE_SUCCESSOR'; END IF;
   INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
    (return_worker,'STARTED','EXACT_PREPARED_CI_CORRECTIVE_VERDICT_RETURN',NULL,now());
   INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
    (return_worker,o,s,gen_random_uuid(),release,'NORMAL_SIGNED_SHIFT',ARRAY[admit_action],return_lease,now());
   INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
    (return_lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 second',now()+interval '5 minutes');
   -- Stand in only for the existing signed HTTP delivery and claim.
   UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=return_worker,
    governed_wake_request_id=1 WHERE event_id=successor_event;
   SET LOCAL ROLE service_role;
   IF public.reality_record_private_corrective_verdict_return_v1(retest_request,successor_event,return_worker,verify_lease,demand->>'receipt_sha256') IS NOT NULL
   THEN RAISE EXCEPTION 'SUCCESSOR_ACK_ACCEPTED_FOREIGN_LEASE';END IF;
   BEGIN
    decision:=public.reality_record_private_corrective_verdict_return_v1(retest_request,successor_event,return_worker,return_lease,demand->>'receipt_sha256');
    IF decision ? 'candidate_publication_request' OR NOT coalesce(decision ? 'private_artifact_evidence',false)
    THEN RAISE EXCEPTION 'PUBLICATION_REQUEST_WITHOUT_PRIVATE_STAGE_SCOPE';END IF;
    -- Roll back the test-only acknowledgment before the positive case.
    RAISE EXCEPTION 'FIXTURE_ROLLBACK_VERDICT_WITHOUT_STAGE_SCOPE' USING ERRCODE='P5301';
   EXCEPTION WHEN SQLSTATE 'P5301' THEN NULL;
   END;
   PERFORM set_config('fixture.verdict_can_stage','true',true);
   decision:=public.reality_record_private_corrective_verdict_return_v1(retest_request,successor_event,return_worker,return_lease,demand->>'receipt_sha256');
   IF NOT coalesce(decision->'candidate_publication_request' @> jsonb_build_object(
    'state','PUBLICATION_AUTHORITY_REQUIRED','source_path',target_path,'base_source_sha',runnable,
    'corrected_source_sha256',correction,'plan_fingerprint',review,
    'frozen_test_source_sha256',frozen_hash,'retest_attempt_id',attempt,
    'destination_repository','maloney2323/Reality','destination_visibility','PUBLIC',
    'destination_ref','refs/heads/reality/corrective-candidates/'||substring(retest_key from 8),
    'requested_action','PUBLISH_IMMUTABLE_SOURCE_ONLY_CANDIDATE',
    'merge_permitted',false,'deployment_permitted',false,'publication_authorized',false,'installation_authorized',false),false)
    OR decision#>>'{candidate_publication_request,request_sha256}' IS DISTINCT FROM
      ('sha256:'||encode(sha256(convert_to(((decision->'candidate_publication_request')-'request_sha256')::text,'UTF8')),'hex'))
   THEN RAISE EXCEPTION 'EXACT_CORRECTIVE_PUBLICATION_REQUEST_NOT_BOUND %',decision;END IF;
   IF NOT coalesce(decision @> '{"status":"EXACT_PRIVATE_CORRECTIVE_VERDICT_RETURNED_TO_CONTINUITY",
     "continuity_return_verified":true,"installation_authorized":false,"next_qualified_action":"VERIFY_EXACT_PRIVATE_CI_CORRECTION_FOR_INSTALL_REVIEW"}'::jsonb,false)
   THEN RAISE EXCEPTION 'SIGNED_CORRECTIVE_SUCCESSOR_DID_NOT_RETURN_TO_CONTINUITY %',decision;END IF;
   RESET ROLE;
   IF NOT coalesce(decision->'private_artifact_evidence' @> jsonb_build_object(
    'schema','reality-private-corrective-artifact-evidence-v1','evidence_provider','PRIVATE_FROZEN_CI',
    'owner_id',o,'shift_id',s,'original_work_id',work,'maintenance_id',m,'base_source_sha',runnable,
    'base_source_blob_sha',target_blob,'source_path',target_path,'corrected_source_sha256',correction,
    'frozen_test_source_sha256',frozen_hash,'retest_attempt_id',attempt,'execution_identity_sha256',retest_key,
    'independent_worker_run_id',outcome_worker,'candidate_publication_verified',false,'installation_authorized',false),false)
    OR (decision->'private_artifact_evidence') ?| ARRAY['candidate_commit_sha','github_run_id','github_job_id','github_artifact_id']
    OR (SELECT exact_test_dispatch#>'{corrective_verdict_return,private_artifact_evidence}'
        FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=retest_request)
       IS DISTINCT FROM decision->'private_artifact_evidence'
   THEN RAISE EXCEPTION 'PRIVATE_CORRECTIVE_ARTIFACT_EVIDENCE_NOT_EXACT_OR_NOT_RETAINED %',decision;END IF;
   SET LOCAL ROLE service_role;
   IF public.reality_read_owner_corrective_publication_request_v1(o) IS DISTINCT FROM decision->'candidate_publication_request'
    OR public.reality_read_owner_corrective_publication_request_v1(gen_random_uuid()) IS NOT NULL
   THEN RAISE EXCEPTION 'CHAT_PUBLICATION_REQUEST_UNVERIFIED_OR_CROSS_OWNER';END IF;
   PERFORM set_config('fixture.verdict_can_stage','false',true);
   IF public.reality_read_owner_corrective_publication_request_v1(o) IS NOT NULL
   THEN RAISE EXCEPTION 'CHAT_PUBLICATION_REQUEST_VISIBLE_WITHOUT_CURRENT_SCOPE';END IF;
   PERFORM set_config('fixture.verdict_can_stage','true',true);
   RESET ROLE;
   RAISE NOTICE 'EXACT_CHAT_PUBLICATION_READBACK_OWNER_BOUND_AND_FAILS_CLOSED_WITHOUT_CURRENT_SCOPE';
   UPDATE reality_internal.governed_worker_release_approvals_v1
    SET runtime_scope=runtime_scope||jsonb_build_object('target_source_blob_sha',repeat('0',40))
    WHERE request_id=retest_request;
   IF reality_internal.read_private_corrective_verdict_demand_v1(retest_request) ? 'private_artifact_evidence'
   THEN RAISE EXCEPTION 'PRIVATE_CORRECTIVE_ARTIFACT_EVIDENCE_ACCEPTED_WRONG_SOURCE';END IF;
   IF (SELECT exact_test_dispatch#>'{corrective_verdict_return,candidate_publication_request}'
        FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=retest_request)
       IS DISTINCT FROM decision->'candidate_publication_request'
   THEN RAISE EXCEPTION 'CORRECTIVE_PUBLICATION_REQUEST_NOT_DURABLE_OR_ACCEPTED_SOURCE_DRIFT';END IF;
   RAISE NOTICE 'EXACT_CORRECTIVE_PUBLICATION_REQUEST_RETAINED_WITHOUT_GRANTING_PUBLICATION';
   RAISE NOTICE 'PRIVATE_CORRECTIVE_ARTIFACT_EVIDENCE_RETAINED_WITHOUT_GITHUB_IDS_OR_INSTALL_AUTHORITY';
   RAISE NOTICE 'EXACT_CORRECTIVE_VERDICT_QUEUED_ONCE_AND_RETURNED_THROUGH_SIGNED_SUCCESSOR';
   DELETE FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=retest_request;
   DELETE FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=successor_event OR governed_wake_worker_run_id=outcome_worker;
   DELETE FROM reality_internal.final_loop_resume_conditions_v1 WHERE original_work_id=work AND condition_kind='PREPARED_CI_CORRECTIVE_VERDICT';
   IF (SELECT exact_test_dispatch FROM reality_internal.governed_worker_release_approvals_v1
    WHERE request_id=approval_request) IS DISTINCT FROM original_dispatch
   THEN RAISE EXCEPTION 'CORRECTIVE_RETURN_OVERWROTE_ORIGINAL_ASSERTION';END IF;
  END exact_corrective_return;
  SET LOCAL ROLE service_role;
 END assertion_receipt_case;
 IF nullif(current_setting('reality.prepared_fixture_commit',true),'') IS NOT NULL THEN
  PERFORM set_config('reality.prepared_fixture_claim',(proof||'{"fixture_only":true}'::jsonb)::text,true);
 END IF;
 IF public.reality_read_exact_prepared_maintenance_ci_admission_v1(s,m,work,receipt,approval_request) IS NOT NULL
 OR public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
  s,m,work,receipt,approval_request,dispatch_worker,dispatch_lease,runnable,artifact,'sbx_prepared_fixture',review) IS NOT NULL
 THEN RAISE EXCEPTION 'CLAIMED_APPROVAL_READMITTED_OR_REPLAYED'; END IF;
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
  (duplicate_worker,'STARTED','EXACT_CI_DISPATCH',NULL,now());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES
  (duplicate_worker,o,s,c,duplicate_release,'NORMAL_SIGNED_SHIFT',ARRAY[admit_action],duplicate_lease,now());
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
  (duplicate_lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '5 minutes');
 IF public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
  s,m,work,receipt,duplicate_approval,duplicate_worker,duplicate_lease,runnable,artifact,'sbx_prepared_fixture',review) IS NOT NULL
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=duplicate_approval AND state='APPROVED_ONCE' AND claim_id IS NULL)
 THEN RAISE EXCEPTION 'SECOND_APPROVAL_REPLAYED_SAME_FROZEN_PREPARATION'; END IF;
 -- Leave the existing single-preparation assertions undisturbed.
 DELETE FROM reality_internal.owner_internal_maintenance_jobs_v1 WHERE incident_id=other_maintenance;
 -- The existing qualifier consumes this proof only after lease closeout.
 IF has_function_privilege(current_user,'reality_internal.qualify_closed_prepared_maintenance_ci_v1(uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'PREPARATION_WORKER_COULD_RUN_QUALIFIER';END IF;
 RESET ROLE;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL WHERE claim_id=l;
 IF reality_internal.qualify_closed_prepared_maintenance_ci_v1(s)<>'[]'::jsonb
 THEN RAISE EXCEPTION 'QUALIFIER_CONSUMED_UNRELEASED_PREPARATION';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=now() WHERE claim_id=l;
 proof:=reality_internal.qualify_closed_prepared_maintenance_ci_v1(s)->0;
 IF NOT coalesce(proof @> jsonb_build_object('status','EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED',
  'next_qualified_action','INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY',
  'frozen_test_source_sha256',frozen_hash,'target_source_path',target_path,'target_source_blob_sha',target_blob,
  'preparation_receipt_sha256',receipt,'original_work_id',work,'owner_id',o,'shift_id',s,
  'independent_admission_verified',false,'historical_dispatch_permitted',false,'replay_authorized',false,
  'ci_provider_dispatch_authorized',false,'external_publication_authorized',false,'installation_authorized',false),false)
  OR proof ? 'candidate' OR proof ? 'test_source'
  OR reality_internal.qualify_closed_prepared_maintenance_ci_v1(gen_random_uuid())<>'[]'::jsonb
 THEN RAISE EXCEPTION 'EXACT_PREPARED_ADMISSION_NOT_QUALIFIED_SAFELY: %',proof;END IF;
 UPDATE reality_internal.qualification_fixture SET scope=NULL;
 IF reality_internal.qualify_closed_prepared_maintenance_ci_v1(s)<>'[]'::jsonb
 THEN RAISE EXCEPTION 'QUALIFIER_CONSUMED_REVOKED_PREPARATION';END IF;
 UPDATE reality_internal.qualification_fixture SET scope=qualified_scope;
 SET LOCAL ROLE service_role;
 UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET worker_lease_id=gen_random_uuid();
 IF public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,m,work,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'WRONG_LEASE_ADMITTED'; END IF;
 UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET worker_lease_id=l;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='STARTED';
 IF public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,m,work,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'UNFINISHED_PREPARATION_ADMITTED'; END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED';
 UPDATE reality_internal.qualification_fixture SET scope=NULL;
 IF public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,m,work,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'REVOKED_QUALIFICATION_ADMITTED'; END IF;
 UPDATE reality_internal.qualification_fixture SET scope=qualified_scope||'{"source_head_sha":"different"}'::jsonb;
 IF public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,m,work,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'DRIFTED_QUALIFICATION_ADMITTED'; END IF;
 UPDATE reality_internal.qualification_fixture SET scope=qualified_scope;
 draft:=jsonb_set(draft,'{candidate,test_source}','"tampered"');
 UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET frozen_test_build=draft,build_attempt_receipts=jsonb_build_array(draft);
 IF public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,m,work,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'TAMPERED_DRAFT_ADMITTED'; END IF;
 -- A self-consistent envelope with no executable bytes is still not eligible.
 candidate:=candidate-'test_source';
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_object(
  'scope',envelope,'request_id',request,'candidate',candidate)::text,'UTF8')),'hex');
 draft:=draft||jsonb_build_object('candidate',candidate,'receipt_sha256',receipt);
 UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET frozen_test_build=draft,build_attempt_receipts=jsonb_build_array(draft);
 IF public.reality_read_exact_prepared_maintenance_ci_evidence_v1(s,m,work,receipt) IS NOT NULL THEN
  RAISE EXCEPTION 'PREPARATION_WITHOUT_FROZEN_BYTES_ADMITTED'; END IF;
END $test$;
-- Replay the schema-only migration over populated state. Preserve exact
-- approvals, pins and observations rather than only checking empty DDL.
RESET ROLE;
SELECT set_config('reality.prepared_upgrade_ledger_before',
 coalesce((SELECT jsonb_agg(to_jsonb(a) ORDER BY a.request_id)::text
  FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.exact_test_dispatch IS NOT NULL),'[]'),true);
\ir ../supabase/migrations/20261209231800_qualify_closed_prepared_maintenance_ci_v1.sql
DO $upgrade$
DECLARE before_rows jsonb:=current_setting('reality.prepared_upgrade_ledger_before')::jsonb;
 after_rows jsonb;
BEGIN
 SELECT jsonb_agg(to_jsonb(a) ORDER BY a.request_id) INTO after_rows
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.exact_test_dispatch IS NOT NULL;
 IF before_rows='[]'::jsonb OR before_rows IS DISTINCT FROM after_rows
 THEN RAISE EXCEPTION 'PREPARED_CI_MIGRATION_UPGRADE_CHANGED_EXISTING_LEDGER';END IF;
 RAISE NOTICE 'PREPARED_CI_MIGRATION_UPGRADE_PRESERVED_EXISTING_LEDGER';
END $upgrade$;
\if :{?fixture_claim_out}
\pset tuples_only on
\pset format unaligned
\o :fixture_claim_out
SELECT current_setting('reality.prepared_fixture_claim');
\o
\endif
ROLLBACK;
