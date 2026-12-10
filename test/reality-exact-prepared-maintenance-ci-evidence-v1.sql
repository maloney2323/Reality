BEGIN;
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
 event_id uuid,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,state text,signal_kind text,
 signal_next_action text,source_receipt_sha256 text,previous_receipt_sha256 text,
 governed_wake_worker_run_id uuid,release_continuation_claim_id uuid,observed_at timestamptz,
 continuity_head_sha256 text,continuity_revision bigint);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(
 run_id uuid,status text,worker_stage text,finished_at timestamptz);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid,owner_id uuid,shift_id uuid,release_claim_id uuid,running_release_sha text,
 operating_lane text,registered_capabilities text[],worker_lease_id uuid);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 claim_id uuid,worker_key text,released_at timestamptz);
CREATE TABLE reality_internal.qualification_fixture(scope jsonb);
CREATE FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)
 RETURNS jsonb LANGUAGE sql AS $f$ SELECT scope FROM reality_internal.qualification_fixture $f$;
\ir ../supabase/migrations/20261209221000_exact_prepared_maintenance_ci_evidence_v1.sql
\ir ../supabase/migrations/20261209231800_qualify_closed_prepared_maintenance_ci_v1.sql
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT ALL ON ALL TABLES IN SCHEMA reality_internal TO service_role;
DO $$ BEGIN
 IF has_function_privilege('authenticated','public.reality_read_exact_prepared_maintenance_ci_evidence_v1(uuid,uuid,text,text)','EXECUTE')
 OR has_function_privilege('anon','public.reality_read_exact_prepared_maintenance_ci_evidence_v1(uuid,uuid,text,text)','EXECUTE')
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
 frozen text:=repeat('fixture-only proof source ',5)||chr(10);
 frozen_hash text:='sha256:'||encode(sha256(convert_to(frozen,'UTF8')),'hex');
 target_path text:='src/reality-runtime.js'; target_blob text:=repeat('9',40);
BEGIN
 qualified_scope:=jsonb_build_object('review_receipt_sha256',review,'investigation_receipt_sha256',investigation,
  'continuity_head_sha256',head,'continuity_revision',22,'continuity_root_id',gen_random_uuid(),
  'source_head_sha',repeat('e',40),'source_proof_sha256',head,'ci_provider_dispatch_authorized',false,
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
ROLLBACK;
