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
 worker_run_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,release_claim_id uuid,worker_lease_id uuid,
 running_release_sha text,registered_capabilities text[],recorded_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(
 claim_id uuid,worker_key text,released_at timestamptz,lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,
 planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb);
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$SELECT current_setting('fixture.uid')::uuid$$;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS $$SELECT current_setting('fixture.identity')='matched'$$;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT current_setting('fixture.guard')::jsonb$$;
CREATE TABLE reality_internal.riley_same_original_recovery_attempts_v2(owner_id uuid,shift_id uuid,original_work_id text,attempt_number integer,phase text,ci_conclusion text,ci_verified_at timestamptz,ci_run_id bigint,ci_commit_sha text,proposed_source_sha256 text,ci_run_url text);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 request_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),owner_id uuid,shift_id uuid,scheduled_alias text,release_sha text,release_ref text,capability_key text,
 previous_release_sha text,previous_release_ref text, independent_ci_run_id bigint,provider_release_proof_sha256 text,independent_isolation_proof_sha256 text,
 proposal_fingerprint text UNIQUE,state text DEFAULT 'PREPARED',prepared_at timestamptz DEFAULT clock_timestamp(),expires_at timestamptz,approved_at timestamptz,
 approval_receipt_sha256 text,claim_id uuid UNIQUE,claimed_at timestamptz,runtime_scope jsonb,provider_alias_observed_at timestamptz,
 provider_alias_observed_deployment_id text,UNIQUE(shift_id,release_sha,capability_key,scheduled_alias));
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\ir ../sql/isolate-evidence.sql
\ir ../sql/isolate-release.sql
\ir ../sql/isolate-owner-approval-protection.sql
-- Intentionally give the service role broad table DML in this disposable fixture:
-- the protection must deny writes even under an overprivileged runtime grant.
GRANT INSERT,UPDATE,DELETE ON reality_internal.governed_worker_release_approvals_v1 TO service_role;
DO $acl$
BEGIN
 IF NOT has_function_privilege('authenticated','public.reality_owner_approve_governed_signed_worker_release_v1(uuid,text)','EXECUTE')
 OR has_function_privilege('service_role','public.reality_owner_approve_governed_signed_worker_release_v1(uuid,text)','EXECUTE')
 OR has_function_privilege('anon','public.reality_owner_approve_governed_signed_worker_release_v1(uuid,text)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_prepare_isolate_recovery_release_v1(jsonb)','EXECUTE')
 OR has_function_privilege('anon','public.reality_prepare_isolate_recovery_release_v1(jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_claim_isolate_recovery_release_v1(uuid,text,jsonb,text)','EXECUTE')
 OR has_function_privilege('anon','public.reality_claim_isolate_recovery_release_v1(uuid,text,jsonb,text)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.reality_claim_isolate_recovery_release_v1(uuid,text,jsonb,text)','EXECUTE')
 OR has_function_privilege('service_role','reality_internal.current_isolate_recovery_v1(jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'ISOLATE_ROLE_MATRIX_DRIFT'; END IF;
 RAISE NOTICE 'PASS native ACL owner-only approval, service-only prepare/claim, private predicate';
END $acl$;
DO $test$
DECLARE o uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid(); root uuid:=gen_random_uuid();
 h text:='sha256:'||repeat('a',64); work text:='work:'||repeat('b',32);
 src text:='https://github.com/maloney2323/Reality/issues/901'; sha text:=repeat('1',40);
 cap text:='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'; host text:='fixture.vercel.app';
 s jsonb; p jsonb; a jsonb; r jsonb; c jsonb; rid uuid; fp text;
BEGIN
 PERFORM set_config('fixture.identity','matched',true);
 PERFORM set_config('fixture.guard',jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',o,'shift_id',sh,
 'continuity_root_id',root,'continuity_head_sha256',h,'revision',4)::text,true);
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(sh,o,h,now(),null,now()-interval '1 hour',now()+interval '1 hour');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(sh,o,h,'ACTIVE',jsonb_build_array(jsonb_build_object('source_ref',src)));
 INSERT INTO reality_internal.riley_unattended_repair_originals_v1 VALUES(work,o,sh,src,h,'SOURCE_ADMITTED',null,null,false);
 INSERT INTO reality_internal.riley_same_original_recovery_attempts_v2 VALUES(o,sh,work,1,'CI_FAILED','failure',now(),90001,sha,h,'https://github.com/maloney2323/Reality/actions/runs/90001');
 SET LOCAL ROLE service_role;
 r:=public.reality_read_exact_recovery_release_evidence_v2(o,sh,work,src,h,root,h,4,h);
 s:=jsonb_build_object('target_environment','ISOLATED_PREVIEW','authority_lane','ISOLATED_EXACT_RECOVERY','runtime_database_project_ref','txqgqqievsttobujcsli',
 'same_original_recovery_v2',true,'capability_key',cap,'release_ref','reality/isolated-openai-governance-gateway-20261108',
 'previous_release_sha',repeat('2',40),'previous_release_ref','fixture/old',
 'installation_authorized',false,'replay_authorized',false,'production_changed',false,'child_execution_enabled',false,'parent_delivery_enabled',false,
 'exact_runtime_database_contract_verified',true,'target_deployment_id','dpl_fixture','scheduled_alias',host,'release_sha',sha,
 'independent_ci_run_id',91234,'provider_release_proof_sha256',h,'independent_isolation_proof_sha256',h,'owner_id',o,'shift_id',sh,
 'original_work_id',work,'source_ref',src,'source_proof_sha256',h,'continuity_root_id',root,'continuity_head_sha256',h,
 'continuity_revision',4,'plan_fingerprint',h,'failed_recovery_evidence_sha256',r->>'failed_recovery_evidence_sha256');
 IF public.reality_prepare_isolate_recovery_release_v1(s||'{"authority_lane":"ISOLATED_HISTORICAL_CHECKPOINT"}') IS NOT NULL
 OR public.reality_prepare_isolate_recovery_release_v1(s||jsonb_build_object('original_work_id','work:'||repeat('d',32))) IS NOT NULL
 THEN RAISE EXCEPTION 'SCOPE_DRIFT'; END IF;
 IF public.reality_prepare_isolate_recovery_release_v1(s||jsonb_build_object('runtime_database_project_ref','hvkfreoagbrphwghjajw')) IS NOT NULL THEN RAISE EXCEPTION 'BENCHMARK_SCOPE_ACCEPTED'; END IF;
 PERFORM set_config('fixture.identity','wrong',true);
 IF public.reality_prepare_isolate_recovery_release_v1(s) IS NOT NULL THEN RAISE EXCEPTION 'WRONG_DB_PREPARED'; END IF;
 PERFORM set_config('fixture.identity','matched',true);
 p:=public.reality_prepare_isolate_recovery_release_v1(s);
 rid:=(p->>'request_id')::uuid; fp:=p->>'proposal_fingerprint';
 IF rid IS NULL OR p IS DISTINCT FROM public.reality_prepare_isolate_recovery_release_v1(s) THEN RAISE EXCEPTION 'PREPARE_FAILED'; END IF;
 BEGIN
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='APPROVED_ONCE' WHERE request_id=rid;
 RAISE EXCEPTION 'DIRECT_WRITE';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PROTECTED_RECOVERY_RELEASE' THEN RAISE; END IF; END;
 BEGIN
 DELETE FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=rid;
 RAISE EXCEPTION 'DIRECT_DELETE';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PROTECTED_RECOVERY_RELEASE' THEN RAISE; END IF; END;
 BEGIN
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (owner_id,shift_id,scheduled_alias,release_sha,release_ref,capability_key,proposal_fingerprint,runtime_scope,expires_at,state,approval_receipt_sha256)
 VALUES(o,sh,'other.vercel.app',repeat('5',40),'fixture/forged',cap,'sha256:'||repeat('9',64),s,clock_timestamp()+interval '5 minutes','APPROVED_ONCE',h);
 RAISE EXCEPTION 'DIRECT_INSERT';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PROTECTED_RECOVERY_RELEASE' THEN RAISE; END IF; END;
 BEGIN
 PERFORM public.reality_owner_approve_governed_signed_worker_release_v1(rid,fp);
 RAISE EXCEPTION 'SERVICE_APPROVED';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 SET LOCAL ROLE authenticated;
 PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('fixture.uid',gen_random_uuid()::text,true);
 IF public.reality_owner_approve_governed_signed_worker_release_v1(rid,fp)->>'status'='EXACT_PREVIEW_RELEASE_OWNER_APPROVED' THEN RAISE EXCEPTION 'FOREIGN'; END IF;
 PERFORM set_config('fixture.uid',o::text,true);
 a:=public.reality_owner_approve_governed_signed_worker_release_v1(rid,fp);
 SET LOCAL ROLE service_role;
 r:=public.reality_read_governed_signed_worker_release_approval_v1(o,sh,sha,host,cap);
 IF r->>'authority_origin' IS DISTINCT FROM 'EXACT_ISOLATED_RECOVERY_CHAT_APPROVAL' OR r->>'receipt_sha256' IS DISTINCT FROM a->>'receipt_sha256' THEN RAISE EXCEPTION 'APPROVAL_FAILED'; END IF;
 RESET ROLE;
 -- Expired approval must not be consumed; roll back the expiry mutation here.
 BEGIN
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()-interval '1 second' WHERE request_id=rid;
 SET LOCAL ROLE service_role;
 IF public.reality_claim_isolate_recovery_release_v1(rid,r->>'receipt_sha256',s,'dpl_fixture') IS NOT NULL THEN RAISE EXCEPTION 'EXPIRED_CLAIM'; END IF;
 RAISE SQLSTATE 'ZX002';
 EXCEPTION WHEN SQLSTATE 'ZX002' THEN NULL; END;
 RESET ROLE;
 -- Force the real stage function to refuse the successor after the claim UPDATE
 -- has happened: the conflicting conditional subscription must not advance.
 INSERT INTO reality_internal.final_loop_resume_conditions_v1(
  owner_id,shift_id,original_work_id,source_ref,condition_kind,continuity_head_sha256,continuity_revision,
  subscribed_receipt_sha256,next_qualified_action,unresolved_proof_gates,proposed_transition,state)
 VALUES(o,sh,work,src||'0','VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE',h,4,h,cap,'[]','RECOVER','SHADOW_SIGNALED');
 BEGIN
 SET LOCAL ROLE service_role;
 PERFORM public.reality_claim_isolate_recovery_release_v1(rid,r->>'receipt_sha256',s,'dpl_fixture');
 RAISE EXCEPTION 'STAGING_FAILURE_NOT_PROPAGATED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'NO_EXACT_WAKE' THEN RAISE; END IF; END;
 RESET ROLE;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=rid AND state='APPROVED_ONCE'
  AND claim_id IS NULL AND claimed_at IS NULL AND provider_alias_observed_at IS NULL AND provider_alias_observed_deployment_id IS NULL)
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE owner_id=o AND shift_id=sh AND original_work_id=work)
 THEN RAISE EXCEPTION 'PARTIAL_CLAIM_COMMITTED'; END IF;
 DELETE FROM reality_internal.final_loop_resume_conditions_v1 WHERE owner_id=o AND shift_id=sh AND original_work_id=work;
 RAISE NOTICE 'PASS native failed stage rolls claim and provider observation back without losing owner approval';
 SET LOCAL ROLE service_role;
 PERFORM set_config('fixture.identity','wrong',true);
 IF public.reality_claim_isolate_recovery_release_v1(rid,r->>'receipt_sha256',s,'dpl_fixture') IS NOT NULL THEN RAISE EXCEPTION 'WRONG_DB_CLAIM'; END IF;
 PERFORM set_config('fixture.identity','matched',true);
 IF public.reality_claim_isolate_recovery_release_v1(rid,h,s,'dpl_fixture') IS NOT NULL THEN RAISE EXCEPTION 'WRONG_RECEIPT'; END IF;
 RESET ROLE;
 BEGIN
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 SET LOCAL ROLE service_role;
 IF public.reality_claim_isolate_recovery_release_v1(rid,r->>'receipt_sha256',s,'dpl_fixture') IS NOT NULL THEN RAISE EXCEPTION 'REVOKED'; END IF;
 RAISE SQLSTATE 'ZX001';
 EXCEPTION WHEN SQLSTATE 'ZX001' THEN NULL; END;
 SET LOCAL ROLE service_role;
 IF public.reality_claim_isolate_recovery_release_v1(rid,r->>'receipt_sha256',s,'dpl_wrong') IS NOT NULL THEN RAISE EXCEPTION 'DEPLOYMENT'; END IF;
 c:=public.reality_claim_isolate_recovery_release_v1(rid,r->>'receipt_sha256',s,'dpl_fixture');
 IF c->>'event_id' IS NULL OR public.reality_claim_isolate_recovery_release_v1(rid,r->>'receipt_sha256',s,'dpl_fixture') IS NOT NULL
 OR (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 WHERE original_work_id=work AND release_continuation_claim_id=(c->>'claim_id')::uuid AND signal_next_action=cap)<>1
 THEN RAISE EXCEPTION 'CLAIM_OR_WAKE_FAILED'; END IF;
 RAISE NOTICE 'PASS isolate release: one owner approval, one claim, one exact pending recovery event';
END $test$;
RESET ROLE;
DO $legacy_guard$
DECLARE o uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid(); rid uuid; h text:='sha256:'||repeat('a',64);
scope jsonb := '{"authority_lane":"ISOLATED_HISTORICAL_CHECKPOINT","runtime_database_project_ref":"txqgqqievsttobujcsli","target_environment":"ISOLATED_PREVIEW","execution_wake_claimed":false,"target_deployment_id":"dpl_fixture","source_check_only":true}'::jsonb;
a jsonb;
BEGIN
 PERFORM set_config('fixture.identity','matched',true);
 SET LOCAL ROLE service_role;
 BEGIN
  INSERT INTO reality_internal.governed_worker_release_approvals_v1
   (owner_id,shift_id,scheduled_alias,release_sha,release_ref,capability_key,proposal_fingerprint,runtime_scope,expires_at,state,approved_at,approval_receipt_sha256)
  VALUES(o,sh,'forged.vercel.app',repeat('f',40),'fixture/forged','REQUALIFY_EXISTING_CONTINUITY_SOURCE',h,scope,clock_timestamp()+interval '10 minutes','APPROVED_ONCE',clock_timestamp(),h);
  RAISE EXCEPTION 'LEGACY_FORGED_APPROVAL';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ISOLATE_OWNER_APPROVAL_PROTECTED' THEN RAISE; END IF; END;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (owner_id,shift_id,scheduled_alias,release_sha,release_ref,capability_key,proposal_fingerprint,runtime_scope,expires_at)
 VALUES(o,sh,'fixture.vercel.app',repeat('e',40),'fixture/prepared','REQUALIFY_EXISTING_CONTINUITY_SOURCE',h,scope,clock_timestamp()+interval '10 minutes') RETURNING request_id INTO rid;
 BEGIN UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='APPROVED_ONCE',approval_receipt_sha256=h,approved_at=clock_timestamp() WHERE request_id=rid;
  RAISE EXCEPTION 'LEGACY_DIRECT_APPROVAL';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ISOLATE_OWNER_APPROVAL_PROTECTED' THEN RAISE; END IF; END;
 BEGIN UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=scope||'{"source_check_only":false}' WHERE request_id=rid;
  RAISE EXCEPTION 'LEGACY_PREPARED_SCOPE_REBIND';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ISOLATE_OWNER_APPROVAL_PROTECTED' THEN RAISE; END IF; END;
 SET LOCAL ROLE authenticated;
 PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('fixture.uid',o::text,true);
 a:=public.reality_owner_approve_governed_signed_worker_release_v1(rid,h);
 IF a->>'status' IS DISTINCT FROM 'EXACT_PREVIEW_RELEASE_OWNER_APPROVED' THEN RAISE EXCEPTION 'LEGACY_OWNER_APPROVAL_FAILED';END IF;
 SET LOCAL ROLE service_role;
 BEGIN UPDATE reality_internal.governed_worker_release_approvals_v1 SET approval_receipt_sha256=h WHERE request_id=rid;
  RAISE EXCEPTION 'LEGACY_DIRECT_RECEIPT_SWAP';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ISOLATE_OWNER_APPROVAL_PROTECTED' THEN RAISE; END IF; END;
 BEGIN UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()+interval '24 hours' WHERE request_id=rid;
  RAISE EXCEPTION 'LEGACY_DIRECT_EXPIRY_EXTENSION';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ISOLATE_OWNER_APPROVAL_PROTECTED' THEN RAISE; END IF; END;
 -- Match the existing signed invoker's permitted update after genuine Chat approval.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='CLAIMED_ONCE',claim_id=gen_random_uuid(),claimed_at=clock_timestamp(),
  runtime_scope=scope||jsonb_build_object('execution_wake_claimed',true,'worker_run_id',gen_random_uuid(),'lease_id',gen_random_uuid())
 WHERE request_id=rid AND state='APPROVED_ONCE';
 IF NOT FOUND THEN RAISE EXCEPTION 'LEGACY_SIGNED_CLAIM_REGRESSION'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||'{"source_check_scope":{"fixture":true}}'
 WHERE request_id=rid;
 BEGIN UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||'{"source_check_scope":{"fixture":false}}' WHERE request_id=rid;
  RAISE EXCEPTION 'LEGACY_EVIDENCE_OVERWRITE';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ISOLATE_OWNER_APPROVAL_PROTECTED' THEN RAISE; END IF; END;
 BEGIN DELETE FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=rid;
  RAISE EXCEPTION 'LEGACY_APPROVAL_DELETE';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ISOLATE_OWNER_APPROVAL_PROTECTED' THEN RAISE; END IF; END;
 RAISE NOTICE 'PASS native legacy approval provenance: no forged approval, expiry or source rebinding, evidence overwrite or deletion; owner approval and existing claim updates remain compatible';
END $legacy_guard$;
RESET ROLE;
ROLLBACK;
