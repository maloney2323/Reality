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
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(incident_id uuid PRIMARY KEY,
 owner_id uuid,claimed_shift_id uuid,original_customer_work_id text,source_ref text,original_job_completed boolean,
 production_changed boolean,exact_install_approval_receipt_sha256 text,repaired_capability_receipt_sha256 text);
CREATE TABLE reality_internal.riley_auto_corrective_ci_proofs_v1(
 original_work_id text,owner_id uuid,shift_id uuid,model_response_id text,proposed_sha256 text,
 conclusion text,independent_run_id bigint,independent_run_url text,tested_commit_sha text,checked_at timestamptz);
CREATE TABLE reality_internal.riley_native_model_revisions_v1(
 original_work_id text,owner_id uuid,shift_id uuid,model_response_id text,proposed_source_sha256 text,source_path text);
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,state text,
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
 unresolved_proof_gates jsonb,proposed_transition text,state text,last_signaled_receipt_sha256 text,updated_at timestamptz,
 PRIMARY KEY(shift_id,original_work_id,condition_kind),
 CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check CHECK(condition_kind='QUALIFIER_PROOF_CHANGED'));
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(
 worker_run_id uuid,owner_id uuid,shift_id uuid,release_claim_id uuid,worker_lease_id uuid,
 running_release_sha text,registered_capabilities text[],recorded_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,
 planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb,mode text DEFAULT 'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS');
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 claim_id uuid,owner_id uuid,shift_id uuid,release_sha text,state text,provider_alias_observed_at timestamptz,
 claimed_at timestamptz,capability_key text,runtime_scope jsonb,scheduled_alias text,provider_alias_observed_deployment_id text,approval_receipt_sha256 text);
ALTER TABLE reality_internal.governed_signed_worker_release_wakes_v1 ADD COLUMN operating_lane text, ADD COLUMN running_release_ref text;
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN release_ref text,ADD COLUMN request_id uuid,ADD COLUMN proposal_fingerprint text,ADD COLUMN activation_dispatch jsonb;
ALTER TABLE reality_internal.signed_worker_actual_runs_v1 ADD COLUMN worker_stage text;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
ALTER DEFAULT PRIVILEGES GRANT EXECUTE ON FUNCTIONS TO service_role;
CREATE FUNCTION public.reality_read_current_shift_execution_graph_v1() RETURNS jsonb LANGUAGE sql
 AS $$SELECT current_setting('reality.fixture_recovery_graph')::jsonb$$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) RETURNS jsonb LANGUAGE sql
 AS $$SELECT current_setting('reality.fixture_recovery_guard')::jsonb$$;
\ir ../supabase/migrations/20261114_same_original_evidence_backed_recovery_attempts_v2.sql
\ir ../supabase/migrations/20261210231500_owner_internal_start_job_scope_v1.sql
\ir ../sql/reality-exact-signed-same-original-recovery-v2.sql
\ir ../supabase/migrations/20261211010000_same_original_recovery_attempt_provider_evidence_v1.sql
\ir ../sql/reality-exact-signed-same-original-recovery-wake-stage-v2.sql
\ir ../sql/reality-exact-same-original-recovery-ci-candidate-v2.sql
\if :{?corrective_transport_sql}
-- Use the exact shipped scope/queue/authentication functions while
-- recording the network request locally. There are no provider credentials.
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE SCHEMA vault;
CREATE TABLE vault.decrypted_secrets(name text,decrypted_secret text);
INSERT INTO vault.decrypted_secrets VALUES
 ('reality_final_loop_release_preparation_preview_host_v1','reality-git-transport-fixture-maloney2323-5310s-projects.vercel.app'),
 ('reality_final_loop_release_operator_token_v1',repeat('a',64));
CREATE SCHEMA net;
CREATE TABLE net.corrective_fixture_outbox(id bigint GENERATED ALWAYS AS IDENTITY,url text,body jsonb,headers jsonb);
CREATE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer) RETURNS bigint
 LANGUAGE sql SECURITY INVOKER AS $fixture_net$
  INSERT INTO net.corrective_fixture_outbox(url,body,headers) VALUES($1,$2,$3) RETURNING id
 $fixture_net$;
\i :corrective_transport_sql
\endif
DO $permissions$BEGIN
 IF has_function_privilege('anon','public.reality_claim_exact_same_original_recovery_v2(uuid,uuid,uuid)','EXECUTE')
  OR has_function_privilege('authenticated','public.reality_claim_exact_same_original_recovery_v2(uuid,uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'CLIENT_ROLE_CAN_CLAIM_RECOVERY';END IF;
END $permissions$;
-- The independent private verifier is exercised in its own native test.
-- This fixture supplies its readback to the real signed claim and warrant.
CREATE FUNCTION reality_internal.read_exact_private_recovery_failure_evidence_v1(uuid,uuid,text,text,text,uuid,text,bigint)
 RETURNS jsonb LANGUAGE sql STABLE AS $fixture$
 SELECT nullif(current_setting('reality.fixture_private_failure',true),'')::jsonb
$fixture$;
SET LOCAL ROLE service_role;
DO $case$
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); e uuid:=gen_random_uuid(); r uuid:=gen_random_uuid();
 l uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); root uuid:=gen_random_uuid(); cfg jsonb; guard jsonb; claim jsonb; patch jsonb;
 work text:='work:'||repeat('a',32); other_work text:='work:'||repeat('b',32);
 src text:='https://github.com/maloney2323/Reality/issues/801'; other_src text:='https://github.com/maloney2323/Reality/issues/802';
 head text:='sha256:'||repeat('c',64); proof text:='sha256:'||repeat('d',64); failed text:='sha256:'||repeat('e',64);
 release_sha text:=repeat('1',40); failed_sha text:=repeat('2',40); cap text:='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY';
 path text:='src/reality-riley-service-original-runtime-v1.js'; launch text; bad uuid:=gen_random_uuid(); failure boolean:=false;
BEGIN
 launch:='sha256:'||encode(sha256(convert_to(jsonb_build_object(
  'schema','exact-same-original-ci-failure-v2','original_work_id',work,'owner_id',o,'shift_id',s,'source_ref',src,
  'source_proof_sha256',proof,'failed_run_id',80001::bigint,'failed_commit_sha',failed_sha,'failed_candidate_sha256',failed)::text,'UTF8')),'hex');
 guard:=jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',o,'shift_id',s,
  'continuity_root_id',root,'continuity_head_sha256',head,'revision',2);
 PERFORM set_config('reality.fixture_recovery_guard',guard::text,true);
 PERFORM set_config('reality.fixture_recovery_graph',jsonb_build_object('status','OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
  'owner_id',o,'shift_id',s,'completion_bound',true,'installation_authorized',false,'production_changed',false,'jobs',
  (SELECT jsonb_agg(jsonb_build_object('original_work_id',x.w,'source_ref',x.src,'source_proof_sha256',proof,
   'original_kind','REAL_ENGINEERING_REPAIR_ORIGINAL','phase','SOURCE_ADMITTED','independent_source_proof_verified',true))
   FROM (VALUES(work,src),(other_work,other_src)) x(w,src)))::text,true);
 cfg:=jsonb_build_object('same_original_recovery_v2',true,'target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,'original_work_id',work,'exact_runtime_database_contract_verified',true,'target_deployment_id','dpl_fixture',
  'source_ref',src,'plan_fingerprint',head,'continuity_head_sha256',head,'continuity_root_id',root,
  'continuity_revision',2,'failed_recovery_evidence_sha256',launch,'source_proof_sha256',proof);
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(s,o,head,now(),null,now()-interval '1 hour',now()+interval '1 hour');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(s,o,head,'ACTIVE',jsonb_build_array(jsonb_build_object('source_ref',src)));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(c,o,s,release_sha,'CLAIMED_ONCE',now(),now(),cap,cfg,'fixture','dpl_fixture',proof);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(l,'preview-governed-employee-shift-worker',null,now()+interval '1 minute',now());
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(r,'STARTED',null,now());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(r,o,s,c,l,release_sha,ARRAY[cap],now());
 INSERT INTO reality_internal.riley_unattended_repair_originals_v1 VALUES
  (work,o,s,src,proof,'SOURCE_ADMITTED',null,null,false),(other_work,o,s,other_src,proof,'SOURCE_ADMITTED',null,null,false);
 INSERT INTO reality_internal.riley_native_model_revisions_v1 VALUES
  (work,o,s,'r1',failed,path),(other_work,o,s,'r2',failed,path);
 INSERT INTO reality_internal.riley_auto_corrective_ci_proofs_v1 VALUES
  (work,o,s,'r1',failed,'failure',80001,'https://github.com/maloney2323/Reality/actions/runs/80001',failed_sha,now()),
  (other_work,o,s,'r2',failed,'failure',80002,'https://github.com/maloney2323/Reality/actions/runs/80002',failed_sha,now()-interval '1 day');
 PERFORM set_config('reality.fixture_recovery_guard',(guard||'{"revision":3}')::text,true);
 IF reality_internal.stage_exact_same_original_recovery_wake_v2(c) IS NOT NULL
 THEN RAISE EXCEPTION 'STALE_EVIDENCE_CREATED_WAKE';END IF;
 IF public.reality_read_exact_recovery_release_evidence_v2(o,s,work,src,proof,root,head,2,head) IS NOT NULL
 THEN RAISE EXCEPTION 'STALE_RECOVERY_RELEASE_EVIDENCE_ACCEPTED';END IF;
 PERFORM set_config('reality.fixture_recovery_guard',guard::text,true);
 IF NOT coalesce(public.reality_read_exact_recovery_release_evidence_v2(o,s,work,src,proof,root,head,2,head)
  @> jsonb_build_object('failed_recovery_evidence_sha256',launch,'original_work_id',work,'execution_authorized',false,'release_activated',false,
   'failure_evidence',jsonb_build_object('schema','reality-verified-recovery-failure-v1','provider','GITHUB_ACTIONS',
    'evidence_sha256',launch,'tested_commit_sha',failed_sha,'tested_subject_sha256',failed,
    'tested_subject_kind','PROPOSED_SOURCE_BYTES','provider_receipt',jsonb_build_object('run_id',80001))),false)
  OR public.reality_read_exact_recovery_release_evidence_v2(o,s,other_work,src,proof,root,head,2,head) IS NOT NULL
  OR public.reality_read_exact_recovery_release_evidence_v2(o,s,other_work,other_src,proof,root,head,2,head) IS NOT NULL
  OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1)
 THEN RAISE EXCEPTION 'EXACT_RECOVERY_RELEASE_READBACK_NOT_SCOPED_OR_NOT_READ_ONLY';END IF;
 e:=reality_internal.stage_exact_same_original_recovery_wake_v2(c);
 IF e IS NULL OR NOT EXISTS(SELECT FROM reality_internal.final_loop_resume_events_v1 x WHERE x.event_id=e
  AND x.original_work_id=work AND x.source_ref=src AND x.source_receipt_sha256=launch
  AND x.governed_wake_request_id IS NULL AND x.governed_wake_worker_run_id IS NULL)
  OR reality_internal.stage_exact_same_original_recovery_wake_v2(c) IS NOT NULL
 THEN RAISE EXCEPTION 'EXACT_WAKE_NOT_STAGED_ONCE';END IF;
 IF public.reality_read_exact_recovery_release_evidence_v2(o,s,work,src,proof,root,head,2,head) IS NOT NULL
 THEN RAISE EXCEPTION 'PENDING_RECOVERY_WAKE_QUALIFIED_AGAIN';END IF;
 -- The existing transport and canonical claim own these fields.
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_request_id=7,
  governed_wake_worker_run_id=r,governed_wake_queued_at=now() WHERE event_id=e;
 IF (public.reality_claim_exact_same_original_recovery_v2(bad,r,l)->>'model_invocation_authorized') IS DISTINCT FROM 'false'
  OR (public.reality_claim_exact_same_original_recovery_v2(e,bad,l)->>'model_invocation_authorized') IS DISTINCT FROM 'false'
  OR (public.reality_claim_exact_same_original_recovery_v2(e,r,bad)->>'model_invocation_authorized') IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'WRONG_WAKE_ACCEPTED';END IF;
 PERFORM set_config('reality.fixture_recovery_guard',(guard||'{"revision":3}')::text,true);
 IF public.reality_claim_exact_same_original_recovery_v2(e,r,l)->>'model_invocation_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'STALE_CONTINUITY_ACCEPTED';END IF;
 PERFORM set_config('reality.fixture_recovery_guard',guard::text,true);
 UPDATE reality_internal.final_loop_resume_events_v1 SET source_receipt_sha256=failed WHERE event_id=e;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=cfg||jsonb_build_object('failed_recovery_evidence_sha256',failed) WHERE claim_id=c;
 IF public.reality_claim_exact_same_original_recovery_v2(e,r,l)->>'model_invocation_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'WRONG_CI_EVIDENCE_ACCEPTED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET source_receipt_sha256=launch WHERE event_id=e;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=cfg WHERE claim_id=c;
 claim:=public.reality_claim_exact_same_original_recovery_v2(e,r,l);
 IF NOT coalesce(claim @> jsonb_build_object('status','SAME_ORIGINAL_RECOVERY_MODEL_LEASED',
  'canonical_recovery_event_id',e,'original_work_id',work,'failed_run_id',80001,'model_invocation_authorized',true,
  'failure_evidence',jsonb_build_object('schema','reality-verified-recovery-failure-v1','provider','GITHUB_ACTIONS',
   'evidence_sha256',launch,'tested_commit_sha',failed_sha,'tested_subject_sha256',failed,
   'execution_authorized',false,'provider_receipt',jsonb_build_object('run_id',80001))),false)
 THEN RAISE EXCEPTION 'EXACT_RECOVERY_NOT_LEASED: %',claim;END IF;
 IF public.reality_claim_exact_same_original_recovery_v2(e,r,l)->>'status' IS DISTINCT FROM 'EXACT_SAME_ORIGINAL_RECOVERY_EVENT_ALREADY_USED'
  OR (SELECT count(*) FROM reality_internal.riley_same_original_recovery_attempts_v2)<>1
 THEN RAISE EXCEPTION 'CANONICAL_EVENT_REPLAYED';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=now() WHERE claim_id=l;
 BEGIN
  PERFORM public.reality_record_exact_same_original_recovery_patch_v2(e,r,l,(claim->>'attempt_id')::uuid,(claim->>'request_id')::uuid,
   path,release_sha,failed_sha,proof,failed,'resp_fixture_recovery','existing function body old','existing function body new','Fixture evidence only',10);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'RECOVERY_EXACT_WAKE_CHANGED_NO_PATCH' THEN RAISE;END IF;
  failure:=true;
 END;
 IF NOT failure THEN RAISE EXCEPTION 'STALE_WORKER_WROTE_DRAFT';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=null WHERE claim_id=l;
 patch:=public.reality_record_exact_same_original_recovery_patch_v2(e,r,l,(claim->>'attempt_id')::uuid,(claim->>'request_id')::uuid,
  path,release_sha,failed_sha,proof,failed,'resp_fixture_recovery','existing function body old','existing function body new','Fixture evidence only',10);
 IF NOT coalesce(patch @> jsonb_build_object('status','SAME_ORIGINAL_RECOVERY_PATCH_RECORDED','original_work_id',work,
  'installation_authorized',false,'original_job_completed',false),false)
 THEN RAISE EXCEPTION 'EXACT_PATCH_NOT_RECORDED: %',patch;END IF;
 IF NOT EXISTS(SELECT FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=e AND state='SHADOW_OBSERVED')
 THEN RAISE EXCEPTION 'EXACT_DRAFT_NOT_RETURNED_TO_EVENT_LEDGER';END IF;
 IF NOT coalesce(public.reality_read_exact_same_original_recovery_patch_v2(e,r,l,
  (claim->>'attempt_id')::uuid,(claim->>'request_id')::uuid) @> (patch||'{"read_only":true,"model_invocation_authorized":false}'::jsonb),false)
 THEN RAISE EXCEPTION 'EXACT_DRAFT_READBACK_REQUIRED';END IF;
 IF public.reality_read_exact_same_original_recovery_patch_v2(e,r,l,
  (claim->>'attempt_id')::uuid,gen_random_uuid()) IS NOT NULL OR
  public.reality_read_exact_same_original_recovery_patch_v2(e,r,gen_random_uuid(),
  (claim->>'attempt_id')::uuid,(claim->>'request_id')::uuid) IS NOT NULL
 THEN RAISE EXCEPTION 'EXACT_DRAFT_SIBLING_READBACK_ACCEPTED';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=now() WHERE claim_id=l;
 IF public.reality_read_exact_same_original_recovery_patch_v2(e,r,l,
  (claim->>'attempt_id')::uuid,(claim->>'request_id')::uuid) IS NOT NULL
 THEN RAISE EXCEPTION 'EXACT_DRAFT_STALE_LEASE_READBACK_ACCEPTED';END IF;
END $case$;
-- Storage-only fixture. It exercises the identity constraints, not a claim
-- or authority assertion. The existing GitHub claim was tested above.
DO $private_attempt_storage$
DECLARE m uuid:=gen_random_uuid(); o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid();
  w text:='work:'||repeat('d',32); src text:='https://github.com/maloney2323/Reality/pull/801';
  p text:='src/reality-runtime.js'; h text:='sha256:'||repeat('a',64);
  proof text:='sha256:'||repeat('b',64); frozen text:='sha256:'||repeat('c',64);
  test_commit text:=repeat('d',40); blob text:=repeat('e',40);
  row_evidence jsonb; reserved uuid; bad record;
BEGIN
 INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1(incident_id) VALUES(m);
 row_evidence:=jsonb_build_object(
  'schema','reality-verified-recovery-failure-v1','provider','PRIVATE_FROZEN_CI','result','FAILED',
  'owner_id',o,'shift_id',s,'original_work_id',w,'source_ref',src,'source_proof_sha256',proof,
  'tested_commit_sha',test_commit,'tested_subject_sha256',h,
  'tested_subject_kind','APPROVED_RUNNABLE_ARTIFACT','read_only',true,'execution_authorized',false,
  'evidence_sha256',proof,'editable_source',jsonb_build_object('commit_sha',test_commit,'path',p,
   'blob_sha',blob,'frozen_test_source_sha256',frozen),
  'provider_receipt',jsonb_build_object('assertion_receipt_sha256',proof,'frozen_test_source_sha256',frozen,
   'approval_request_id',gen_random_uuid(),'dispatch_claim_id',gen_random_uuid(),'preparation_receipt_sha256',h,
   'runner_session_id','sbx_fixture_recovery','provider_command_id','cmd_fixture_recovery'));
 INSERT INTO reality_internal.riley_same_original_recovery_attempts_v2(
  original_work_id,owner_id,shift_id,attempt_number,source_ref,source_proof_sha256,source_path,
  failed_commit_sha,failed_candidate_sha256,canonical_recovery_event_id,private_maintenance_id,verified_private_failure)
 VALUES(w,o,s,2,src,proof,p,test_commit,h,gen_random_uuid(),m,row_evidence)
 RETURNING attempt_id INTO reserved;
 IF reserved IS NULL OR EXISTS(SELECT 1 FROM reality_internal.riley_same_original_recovery_attempts_v2
  WHERE attempt_id=reserved AND (failed_run_id IS NOT NULL OR legacy_github_original_work_id IS NOT NULL OR ci_run_id IS NOT NULL))
 THEN RAISE EXCEPTION 'PRIVATE_ATTEMPT_FABRICATED_GITHUB_IDENTITY';END IF;
 FOR bad IN SELECT * FROM (VALUES
  (90001::bigint,row_evidence), (null::bigint,row_evidence||jsonb_build_object('original_work_id','work:'||repeat('f',32))),
  (null::bigint,row_evidence||jsonb_build_object('execution_authorized',true)),
  (null::bigint,row_evidence||jsonb_build_object('provider_receipt','{}'::jsonb)),
  (null::bigint,jsonb_set(row_evidence,'{provider_receipt,run_id}','90001'::jsonb))) z(run_id,evidence)
 LOOP
  BEGIN
   INSERT INTO reality_internal.riley_same_original_recovery_attempts_v2(
    original_work_id,owner_id,shift_id,attempt_number,source_ref,source_proof_sha256,source_path,
    failed_run_id,failed_commit_sha,failed_candidate_sha256,canonical_recovery_event_id,private_maintenance_id,verified_private_failure)
   VALUES(w,o,s,3,src,proof,p,bad.run_id,test_commit,h,gen_random_uuid(),m,bad.evidence);
   RAISE EXCEPTION 'INVALID_PRIVATE_ATTEMPT_ADMITTED';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
 END LOOP;
 BEGIN
  INSERT INTO reality_internal.riley_same_original_recovery_attempts_v2(
   original_work_id,owner_id,shift_id,attempt_number,source_ref,source_proof_sha256,source_path,
   failed_commit_sha,failed_candidate_sha256,canonical_recovery_event_id,private_maintenance_id,verified_private_failure)
  VALUES(w,o,s,3,src,proof,p,test_commit,h,gen_random_uuid(),m,row_evidence);
  RAISE EXCEPTION 'PRIVATE_VERIFIER_RECEIPT_REPLAYED';
 EXCEPTION WHEN unique_violation THEN NULL;
 END;
END $private_attempt_storage$;
DO $private_claim$
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); e uuid:=gen_random_uuid();
 r uuid:=gen_random_uuid(); l uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
 root uuid:=gen_random_uuid(); m uuid:=gen_random_uuid(); orig_shift uuid:=gen_random_uuid();
 w text:='work:'||repeat('9',32); src text:='https://github.com/maloney2323/Reality/pull/801';
 h text:='sha256:'||repeat('c',64); proof text:='sha256:'||repeat('d',64); verdict text:='sha256:'||repeat('f',64);
 art text:='sha256:'||repeat('5',64); frozen text:='sha256:'||repeat('6',64);
 release text:=repeat('a',40); source_rev text:=repeat('b',40); path text:='src/reality-runtime.js';
 cap text:='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'; consent text; authority jsonb; cfg jsonb; signed_claim jsonb; evidence jsonb;
BEGIN
 consent:='sha256:'||encode(sha256(convert_to('EXACT_INTERNAL_MAINTENANCE_START_V1|'||o::text||'|'||h||
  '|REFINE_PRIVATE_CANDIDATE|'||concat_ws('|',m::text,orig_shift::text,src,proof),'UTF8')),'hex');
 authority:=jsonb_build_array(jsonb_build_object('maintenance_id',m,'origin_shift_id',orig_shift,
  'source_ref',src,'independent_review_receipt_sha256',proof,'internal_start_scope_v1',
  jsonb_build_object('scope_sha256',consent,'actions',jsonb_build_array('REFINE_PRIVATE_CANDIDATE'),
   'private_only',true,'installation_authorized',false,'production_changed',false)));
 cfg:=jsonb_build_object('same_original_recovery_v2',true,'private_recovery_failure_v1',true,
  'target_environment','CANONICAL_BENCHMARK_PREVIEW','child_execution_enabled',false,'parent_delivery_enabled',false,
  'production_changed',false,'original_work_id',w,'source_ref',src,'source_proof_sha256',proof,'plan_fingerprint',h,
  'continuity_head_sha256',h,'continuity_root_id',root,'continuity_revision',2,
  'failed_recovery_evidence_sha256',verdict,'maintenance_id',m,'refinement_scope_sha256',consent);
 PERFORM set_config('reality.fixture_recovery_guard',jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
  'owner_id',o,'shift_id',s,'continuity_root_id',root,'continuity_head_sha256',h,'revision',2)::text,true);
 PERFORM set_config('reality.fixture_recovery_graph',jsonb_build_object('status','OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
  'owner_id',o,'shift_id',s,'completion_bound',true,'installation_authorized',false,'production_changed',false,
  'jobs',jsonb_build_array(jsonb_build_object('original_work_id',w,'source_ref',src,
   'source_proof_sha256',proof,'independent_source_proof_verified',true)))::text,true);
 evidence:=jsonb_build_object('schema','reality-verified-recovery-failure-v1','provider','PRIVATE_FROZEN_CI',
  'maintenance_id',m,'evidence_sha256',verdict,'owner_id',o,'shift_id',s,'original_work_id',w,'source_ref',src,
  'source_proof_sha256',proof,'tested_commit_sha',source_rev,'tested_subject_sha256',art,
  'tested_subject_kind','APPROVED_RUNNABLE_ARTIFACT','result','FAILED','read_only',true,'execution_authorized',false,
  'editable_source',jsonb_build_object('commit_sha',source_rev,'path',path,'blob_sha',repeat('7',40),'frozen_test_source_sha256',frozen),
  'provider_receipt',jsonb_build_object('approval_request_id',gen_random_uuid(),'dispatch_claim_id',gen_random_uuid(),
   'preparation_receipt_sha256',proof,'frozen_test_source_sha256',frozen,'runner_session_id','sbx_fixture_private',
   'provider_command_id','cmd_fixture_private','assertion_receipt_sha256',verdict));
 PERFORM set_config('reality.fixture_private_failure',evidence::text,true);
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(s,o,h,now(),null,now()-interval '1 hour',now()+interval '1 hour');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(s,o,h,'ACTIVE',
  jsonb_build_array(jsonb_build_object('source_ref',src)));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 VALUES(c,o,s,release,'CLAIMED_ONCE',now(),now(),cap,cfg,'private-fixture','dpl_fixture',proof);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(l,'preview-governed-employee-shift-worker',null,now()+interval '1 minute',now());
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(r,'STARTED',null,now());
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(r,o,s,c,l,release,ARRAY[cap],now());
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,owner_id,shift_id,original_work_id,source_ref,state,
  signal_next_action,governed_wake_worker_run_id,release_continuation_claim_id,governed_wake_request_id,
  governed_wake_queued_at,source_receipt_sha256,continuity_head_sha256,continuity_revision,signal_kind)
 VALUES(e,o,s,w,src,'SHADOW_PENDING',cap,r,c,8,now(),verdict,h,2,'VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE');
 INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1(incident_id,owner_id,claimed_shift_id,original_customer_work_id,
  source_ref,original_job_completed,production_changed)
 VALUES(m,o,s,'work:'||repeat('8',32),src,false,false);
 IF public.reality_claim_exact_same_original_recovery_v2(e,r,l)->>'status' IS DISTINCT FROM 'EXACT_SAME_ORIGINAL_RECOVERY_SCOPE_UNVERIFIED'
 THEN RAISE EXCEPTION 'PRIVATE_CLAIM_WITHOUT_REFINEMENT_WARRANT';END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope=authority WHERE shift_id=s;
 IF public.reality_claim_exact_same_original_recovery_v2(e,r,l)->>'status' IS DISTINCT FROM 'EXACT_SAME_ORIGINAL_RECOVERY_SCOPE_UNVERIFIED'
 THEN RAISE EXCEPTION 'PRIVATE_CLAIM_REBOUND_TO_DIFFERENT_MAINTENANCE_ORIGINAL';END IF;
 UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET original_customer_work_id=w WHERE incident_id=m;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=now() WHERE claim_id=l;
 IF public.reality_claim_exact_same_original_recovery_v2(e,r,l)->>'status' IS DISTINCT FROM 'EXACT_SAME_ORIGINAL_RECOVERY_SCOPE_UNVERIFIED'
 THEN RAISE EXCEPTION 'PRIVATE_CLAIM_WITH_RELEASED_LEASE';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=null WHERE claim_id=l;
 signed_claim:=public.reality_claim_exact_same_original_recovery_v2(e,r,l);
 IF NOT coalesce(signed_claim @> jsonb_build_object('status','SAME_ORIGINAL_PRIVATE_RECOVERY_ATTEMPT_RESERVED',
  'original_work_id',w,'canonical_recovery_event_id',e,'model_invocation_authorized',false,'dispatch_authorized',false,
  'failure_evidence',jsonb_build_object('evidence_sha256',verdict)),false)
 OR public.reality_claim_exact_same_original_recovery_v2(e,r,l)->>'status' IS DISTINCT FROM 'EXACT_SAME_ORIGINAL_RECOVERY_EVENT_ALREADY_USED'
 OR (SELECT count(*) FROM reality_internal.riley_same_original_recovery_attempts_v2
  WHERE canonical_recovery_event_id=e AND failed_run_id IS NULL AND private_maintenance_id=m)<>1
 THEN RAISE EXCEPTION 'EXACT_PRIVATE_ATTEMPT_NOT_RESERVED_ONCE: %',signed_claim;END IF;
 RAISE NOTICE 'EXACT_PRIVATE_ATTEMPT_RESERVED_WITH_CURRENT_WARRANT_AND_NO_DISPATCH';
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED' WHERE shift_id=s;
 IF public.reality_claim_exact_same_original_recovery_v2(e,r,l,(signed_claim->>'attempt_id')::uuid) IS NOT NULL
 THEN RAISE EXCEPTION 'PRIVATE_MODEL_GRANT_SURVIVED_REVOKED_WARRANT';END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE' WHERE shift_id=s;
 IF NOT coalesce(public.reality_claim_exact_same_original_recovery_v2(e,r,l,(signed_claim->>'attempt_id')::uuid)
  @> '{"status":"SAME_ORIGINAL_PRIVATE_MODEL_INVOCATION_CLAIMED_ONCE","model_invocation_authorized":true,"installation_authorized":false}'::jsonb,false)
 OR public.reality_claim_exact_same_original_recovery_v2(e,r,l,(signed_claim->>'attempt_id')::uuid) IS NOT NULL
 THEN RAISE EXCEPTION 'PRIVATE_MODEL_GRANT_NOT_ONE_USE';END IF;
 BEGIN
  PERFORM public.reality_record_same_original_recovery_patch_v2(
   (signed_claim->>'attempt_id')::uuid,(signed_claim->>'request_id')::uuid,path,source_rev,repeat('7',40),
   proof,art,'resp_private_fixture','the exact original text block','the exact corrected text block','corrected isolated fixture',12);
  RAISE EXCEPTION 'LEGACY_WRITER_CONSUMED_PRIVATE_DRAFT';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'RECOVERY_MODEL_LEASE_CONSUMED_OR_DRIFTED' THEN RAISE; END IF;
 END;
 IF NOT coalesce(public.reality_record_exact_same_original_recovery_patch_v2(e,r,l,
  (signed_claim->>'attempt_id')::uuid,(signed_claim->>'request_id')::uuid,path,source_rev,repeat('7',40),
  proof,art,'resp_private_fixture','the exact original text block','the exact corrected text block','corrected isolated fixture',12)
  @> jsonb_build_object('original_work_id',w,'independent_tests_passed',false,'installation_authorized',false),false)
 THEN RAISE EXCEPTION 'PRIVATE_MODEL_DRAFT_NOT_RETURNED'; END IF;
 DECLARE want jsonb; got jsonb; retest_scope text; signed_request jsonb; transport jsonb; net_id bigint;
 BEGIN
  want:=jsonb_build_object('provider','PRIVATE_FROZEN_CI','attempt_id',signed_claim->'attempt_id',
   'attempt_number',2,'owner_id',o,'shift_id',s,'original_work_id',w,'source_commit_sha',source_rev,
   'proposed_sha256',art,'model_response_id','resp_private_fixture');
  IF public.reality_read_exact_same_original_recovery_ci_candidate_v2(want) IS NOT NULL
  THEN RAISE EXCEPTION 'RETEST_INPUT_VISIBLE_BEFORE_BUILDER_COMPLETION'; END IF;
  IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_corrective_retest_preparation_v1(uuid)') IS NOT NULL THEN
   UPDATE reality_internal.governed_worker_release_approvals_v1 SET request_id=c,proposal_fingerprint=proof WHERE claim_id=c;
   RESET ROLE;
   IF reality_internal.notify_benchmark_corrective_retest_preparation_v1(c) IS NOT NULL
    OR EXISTS(SELECT 1 FROM net.corrective_fixture_outbox)
   THEN RAISE EXCEPTION 'AUTOMATIC_STAGING_QUEUED_WITH_UNRELEASED_BUILDER'; END IF;
   SET LOCAL ROLE service_role;
  END IF;
  UPDATE reality_internal.governed_signed_worker_release_wakes_v1 SET operating_lane='NORMAL_SIGNED_SHIFT',running_release_ref='fixture' WHERE worker_run_id=r;
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET release_ref='fixture' WHERE claim_id=c;
  UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp(),worker_stage='WORKER_RESPONSE_PUBLICATION' WHERE run_id=r;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=l;
  IF public.reality_read_exact_same_original_recovery_ci_candidate_v2(want) IS NOT NULL
  THEN RAISE EXCEPTION 'RETEST_INPUT_ACCEPTED_WITH_REFINEMENT_AUTHORITY_ALONE'; END IF;
  -- A second inert scenario explicitly covers both internal actions.
  retest_scope:='sha256:'||encode(sha256(convert_to('EXACT_INTERNAL_MAINTENANCE_START_V1|'||o::text||'|'||h||
   '|REFINE_PRIVATE_CANDIDATE,RETEST_IN_ISOLATION|'||concat_ws('|',m::text,orig_shift::text,src,proof),'UTF8')),'hex');
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope=jsonb_set(source_scope,'{0,internal_start_scope_v1}',
    jsonb_build_object('scope_sha256',retest_scope,'actions',jsonb_build_array('REFINE_PRIVATE_CANDIDATE','RETEST_IN_ISOLATION'),
     'private_only',true,'installation_authorized',false,'production_changed',false)) WHERE shift_id=s;
  IF public.reality_read_exact_same_original_recovery_ci_candidate_v2(want) IS NOT NULL
  THEN RAISE EXCEPTION 'PRIVATE_RETEST_INPUT_ACCEPTED_WITHOUT_RELEASE_PREDECESSOR'; END IF;
  UPDATE reality_internal.final_loop_resume_events_v1 SET previous_receipt_sha256=proof WHERE event_id=e;
  got:=public.reality_read_exact_same_original_recovery_ci_candidate_v2(want);
  IF NOT coalesce(got @> jsonb_build_object('status','SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION',
   'attempt_id',signed_claim->'attempt_id','frozen_test_source_sha256',frozen,'retest_scope_sha256',retest_scope,
   'read_only',true,'dispatch_authorized',false,'installation_authorized',false),false)
   OR public.reality_read_exact_same_original_recovery_ci_candidate_v2(want||jsonb_build_object('proposed_sha256',proof))
      ->>'status' IS NOT DISTINCT FROM 'SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION'
  THEN RAISE EXCEPTION 'PRIVATE_RETEST_INPUT_NOT_BOUND_TO_ORIGINAL_FROZEN_TEST %',got; END IF;
  want:=jsonb_build_object('provider','PRIVATE_FROZEN_CI','discover_closed_correction',true,
   'owner_id',o,'shift_id',s,'original_work_id',w,'source_ref',src,'maintenance_id',m,'source_commit_sha',source_rev,
   'frozen_test_source_sha256',frozen,'preparation_receipt_sha256',proof,'failure_receipt_sha256',verdict);
  IF public.reality_read_exact_same_original_recovery_ci_candidate_v2(want) IS NOT NULL
  THEN RAISE EXCEPTION 'CORRECTIVE_DIRECTION_ACCEPTED_WITHOUT_PRIVATE_STAGING_SCOPE'; END IF;
  retest_scope:='sha256:'||encode(sha256(convert_to('EXACT_INTERNAL_MAINTENANCE_START_V1|'||o::text||'|'||h||
   '|REFINE_PRIVATE_CANDIDATE,RETEST_IN_ISOLATION,STAGE_PRIVATE_CANDIDATE|'||concat_ws('|',m::text,orig_shift::text,src,proof),'UTF8')),'hex');
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope=jsonb_set(source_scope,'{0,internal_start_scope_v1}',
   jsonb_build_object('scope_sha256',retest_scope,'actions',jsonb_build_array('REFINE_PRIVATE_CANDIDATE','RETEST_IN_ISOLATION','STAGE_PRIVATE_CANDIDATE'),
    'private_only',true,'installation_authorized',false,'production_changed',false)) WHERE shift_id=s;
  got:=public.reality_read_exact_same_original_recovery_ci_candidate_v2(want);
  IF NOT coalesce(got @> jsonb_build_object('attempt_id',signed_claim->'attempt_id','attempt_number',2,
    'frozen_test_source_sha256',frozen,'private_stage_scope_verified',true,'dispatch_authorized',false),false)
   OR got ?| ARRAY['find','replace','source_file_sha256']
   OR public.reality_read_exact_same_original_recovery_ci_candidate_v2(want||jsonb_build_object('failure_receipt_sha256',h)) IS NOT NULL
  THEN RAISE EXCEPTION 'CORRECTIVE_DIRECTION_FAILED_EXACT_EVIDENCE_OR_PRIVACY_FENCE';END IF;
  IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_corrective_retest_preparation_v1(uuid)') IS NOT NULL THEN
   RESET ROLE;
   -- The earlier public-recovery fixture leaves its own lease open. It
   -- must fence this provider handoff until it too is released.
   IF reality_internal.notify_benchmark_corrective_retest_preparation_v1(c) IS NOT NULL
    OR EXISTS(SELECT 1 FROM net.corrective_fixture_outbox)
   THEN RAISE EXCEPTION 'AUTOMATIC_STAGING_BYPASSED_ANOTHER_ACTIVE_LEASE'; END IF;
   UPDATE reality_internal.governed_preview_shift_worker_leases_v1
    SET released_at=clock_timestamp() WHERE claim_id<>l AND released_at IS NULL;
   IF reality_internal.read_benchmark_corrective_retest_preparation_v1(c) IS NOT NULL
   THEN RAISE EXCEPTION 'CLOSED_BUILDER_WITHOUT_PINNED_DEPLOYMENT_ACCEPTED';END IF;
   UPDATE reality_internal.governed_worker_release_approvals_v1
    SET runtime_scope=runtime_scope||jsonb_build_object('target_deployment_id',provider_alias_observed_deployment_id)
    WHERE request_id=c;
   IF reality_internal.read_benchmark_corrective_retest_preparation_v1(c) IS NULL
   THEN RAISE EXCEPTION 'CLOSED_EXACT_BUILDER_SCOPE_NOT_READABLE';END IF;
   -- Same completed correction, exact identities, and no active lease.
   -- An operator revocation, unlike a worker interruption, must block staging.
   UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED' WHERE shift_id=s;
   IF reality_internal.read_benchmark_corrective_retest_preparation_v1(c) IS NOT NULL
    OR reality_internal.notify_benchmark_corrective_retest_preparation_v1(c) IS NOT NULL
    OR EXISTS(SELECT 1 FROM net.corrective_fixture_outbox)
   THEN RAISE EXCEPTION 'REVOKED_WARRANT_ALLOWED_AUTOMATIC_CORRECTIVE_STAGING';END IF;
   -- Fixture-only reset to compare the same evidence with a current warrant.
   UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE' WHERE shift_id=s;
   net_id:=reality_internal.notify_benchmark_corrective_retest_preparation_v1(c);
   IF net_id IS NULL OR reality_internal.notify_benchmark_corrective_retest_preparation_v1(c) IS NOT NULL
    OR (SELECT count(*) FROM net.corrective_fixture_outbox)<>1
   THEN RAISE EXCEPTION 'CLOSED_BUILDER_DID_NOT_QUEUE_EXACTLY_ONE_STAGING_REQUEST';END IF;
   SELECT body INTO STRICT signed_request FROM net.corrective_fixture_outbox WHERE id=net_id;
   IF NOT signed_request @> jsonb_build_object('intent','PREPARE_EXACT_PRIVATE_CORRECTIVE_RETEST','request_id',c,
    'proposal_fingerprint',proof) OR signed_request ?| ARRAY['owner_id','find','replace','private_test_bytes']
   THEN RAISE EXCEPTION 'CORRECTIVE_PREPARATION_TRANSPORT_DISCLOSES_OR_REBINDS_SCOPE';END IF;
   -- Revoke after enqueue, before delivery. Even the genuine signed packet
   -- must not be accepted or consumed, and must not queue another request.
   UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED' WHERE shift_id=s;
   SET LOCAL ROLE service_role;
   IF public.reality_authenticate_benchmark_release_transport_v1(c,proof,signed_request->>'intent',
    (signed_request->>'issued_at')::bigint,signed_request->>'signature',release,'dpl_corrective_fixture')->>'status'
    IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
   THEN RAISE EXCEPTION 'QUEUED_SIGNED_CORRECTIVE_TRANSPORT_ACCEPTED_AFTER_REVOCATION';END IF;
   RESET ROLE;
   IF (SELECT (activation_dispatch->'private_corrective_retest_preparation') ? 'authenticated_at'
       FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=c)
       IS DISTINCT FROM false
    OR reality_internal.notify_benchmark_corrective_retest_preparation_v1(c) IS NOT NULL
    OR (SELECT count(*) FROM net.corrective_fixture_outbox)<>1
   THEN RAISE EXCEPTION 'REVOKED_CORRECTIVE_TRANSPORT_MUTATED_OR_REQUEUED';END IF;
   RAISE NOTICE 'CORRECTIVE_STAGING_AND_QUEUED_SIGNED_TRANSPORT_FAIL_CLOSED_AFTER_REVOCATION';
   -- Reset the rolled-back test fixture only. This is not an owner regrant test.
   UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE' WHERE shift_id=s;
   SET LOCAL ROLE service_role;
   IF public.reality_authenticate_benchmark_release_transport_v1(c,proof,signed_request->>'intent',
    (signed_request->>'issued_at')::bigint,repeat('b',64),release,'dpl_corrective_fixture')->>'status'
    IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
   THEN RAISE EXCEPTION 'WRONG_CORRECTIVE_TRANSPORT_SIGNATURE_AUTHENTICATED';END IF;
   transport:=public.reality_authenticate_benchmark_release_transport_v1(c,proof,signed_request->>'intent',
    (signed_request->>'issued_at')::bigint,signed_request->>'signature',release,'dpl_corrective_fixture');
   IF NOT coalesce(transport @> jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED',
    'owner_id',o,'shift_id',s,'original_work_id',w,'retest_attempt_id',signed_claim->'attempt_id',
    'preparation_receipt_sha256',proof,'frozen_test_source_sha256',frozen,'preparation_only',true,
    'execution_authorized',false,'production_changed',false),false)
    OR public.reality_authenticate_benchmark_release_transport_v1(c,proof,signed_request->>'intent',
     (signed_request->>'issued_at')::bigint,signed_request->>'signature',release,'dpl_corrective_fixture')->>'status'
      IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
   THEN RAISE EXCEPTION 'CORRECTIVE_PREPARATION_RECEIPT_NOT_EXACT_OR_REPLAYABLE %',transport;END IF;
   RAISE NOTICE 'CLOSED_BUILDER_AUTOMATIC_CORRECTIVE_STAGING_TRANSPORT_QUEUED_AND_AUTHENTICATED_ONCE';
  END IF;
 END;
 RAISE NOTICE 'EXACT_PRIVATE_BUILDER_GRANT_ONE_USE_AND_DRAFT_RETURNED';
END $private_claim$;
ROLLBACK;
