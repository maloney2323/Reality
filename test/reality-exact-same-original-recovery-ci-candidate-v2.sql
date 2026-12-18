\set ON_ERROR_STOP on
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.riley_same_original_recovery_attempts_v2(
 attempt_id uuid,attempt_number integer,phase text,original_work_id text,shift_id uuid,owner_id uuid,
 source_ref text,source_proof_sha256 text,source_path text,source_commit_sha text,source_blob_sha text,model_response_id text,
 proposed_source_sha256 text,replacement_find text,replacement_with text,candidate_staged_branch text,candidate_staged_commit_sha text,
 ci_commit_sha text,ci_run_id bigint,ci_run_url text,ci_conclusion text,ci_verified_at timestamptz,failed_run_id bigint);
CREATE TABLE reality_internal.riley_unattended_repair_originals_v1(
 original_work_id text,shift_id uuid,owner_id uuid,issue_url text,shift_source_proof_sha256 text,
 phase text,production_changed boolean,exact_approval_receipt_ref text,original_settlement_receipt_ref text);
CREATE TABLE reality_internal.exact_ci_graph_fixture(graph jsonb);
CREATE FUNCTION public.reality_read_current_shift_execution_graph_v1() RETURNS jsonb LANGUAGE sql
 AS $f$ SELECT graph FROM reality_internal.exact_ci_graph_fixture $f$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\ir ../sql/reality-exact-same-original-recovery-ci-candidate-v2.sql
SET ROLE service_role;
DO $proof$
DECLARE owner uuid:=gen_random_uuid(); shift uuid:=gen_random_uuid(); first_try uuid:=gen_random_uuid(); target_try uuid:=gen_random_uuid();
 h text:='sha256:'||repeat('1',64); proposal text:='sha256:'||repeat('2',64); source_commit text:=repeat('3',40);
 expected jsonb; out jsonb;
 candidate text:=repeat('6',40); run_url text:='https://github.com/maloney2323/Reality/actions/runs/12345';
BEGIN
 INSERT INTO reality_internal.riley_same_original_recovery_attempts_v2
 SELECT a,n,'MODEL_PATCH_RECORDED','work:'||repeat(c,32),shift,owner,
  'https://github.com/example/repo/issues/'||n,h,'src/reality-riley-service-original-runtime-v1.js',source_commit,
  repeat('4',40),'resp_test_'||n,proposal,'before','after',NULL,NULL,NULL,NULL,NULL,NULL,NULL,10000+n
 FROM (VALUES(first_try,2,'a'),(target_try,3,'b')) x(a,n,c);
 INSERT INTO reality_internal.riley_unattended_repair_originals_v1
 SELECT original_work_id,shift_id,owner_id,source_ref,h,'SOURCE_ADMITTED',false,NULL,NULL
 FROM reality_internal.riley_same_original_recovery_attempts_v2;
 INSERT INTO reality_internal.exact_ci_graph_fixture SELECT jsonb_build_object(
  'status','OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED','owner_id',owner,'shift_id',shift,
  'installation_authorized',false,'production_changed',false,'jobs',jsonb_agg(jsonb_build_object(
   'original_work_id',j.original_work_id,'source_ref',j.issue_url,'source_proof_sha256',h,
   'original_kind','REAL_ENGINEERING_REPAIR_ORIGINAL','phase','SOURCE_ADMITTED','independent_source_proof_verified',true)))
 FROM reality_internal.riley_unattended_repair_originals_v1 j;
 expected:=jsonb_build_object('attempt_id',target_try,'attempt_number',3,'owner_id',owner,'shift_id',shift,
  'original_work_id','work:'||repeat('b',32),'source_commit_sha',source_commit,'proposed_sha256',proposal,'model_response_id','resp_test_3');
 out:=public.reality_read_exact_same_original_recovery_ci_candidate_v2(expected);
 IF out->>'attempt_id' IS DISTINCT FROM target_try::text OR out->>'installation_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'EXACT_V2_CI_CANDIDATE_NOT_SELECTED %',out;END IF;
 IF public.reality_read_exact_same_original_recovery_ci_candidate_v2(expected||jsonb_build_object('attempt_id',first_try))->>'status'
  IS DISTINCT FROM 'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE'
  OR public.reality_read_exact_same_original_recovery_ci_candidate_v2(expected||jsonb_build_object('source_commit_sha',repeat('5',40)))->>'status'
  IS DISTINCT FROM 'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE'
 THEN RAISE EXCEPTION 'WRONG_ATTEMPT_OR_COMMIT_QUALIFIED';END IF;
 -- The legacy transport must not treat a private attempt as a GitHub candidate.
 UPDATE reality_internal.riley_same_original_recovery_attempts_v2 SET failed_run_id=NULL WHERE attempt_id=target_try;
 IF public.reality_read_exact_same_original_recovery_ci_candidate_v2(expected)->>'status'
  IS DISTINCT FROM 'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE'
 THEN RAISE EXCEPTION 'NON_GITHUB_ATTEMPT_PASSED_GITHUB_CI_INTAKE';END IF;
 UPDATE reality_internal.riley_same_original_recovery_attempts_v2 SET failed_run_id=10003 WHERE attempt_id=target_try;
 -- Compare the same exact lookup after the CI recorder has already
 -- committed a result but the response has been lost.
 UPDATE reality_internal.riley_same_original_recovery_attempts_v2
 SET phase='CI_FAILED',candidate_staged_commit_sha=candidate,ci_commit_sha=candidate,
  ci_run_id=12345,ci_run_url=run_url,ci_conclusion='failure',ci_verified_at=now()
 WHERE attempt_id=target_try;
 out:=public.reality_read_exact_same_original_recovery_ci_candidate_v2(expected);
 IF out->>'status' IS DISTINCT FROM 'SAME_ORIGINAL_RECOVERY_CI_TERMINAL_RECEIPT_READ_ONLY'
  OR out->>'candidate_commit_sha' IS DISTINCT FROM candidate OR out->>'independent_run_url' IS DISTINCT FROM run_url
  OR out->>'ci_conclusion' IS DISTINCT FROM 'failure' OR out->>'read_only' IS DISTINCT FROM 'true'
  OR out->>'installation_authorized' IS DISTINCT FROM 'false' OR out ? 'find' OR out ? 'replace'
 THEN RAISE EXCEPTION 'EXACT_V2_FAILED_RECEIPT_NOT_REOBSERVED %',out;END IF;
 IF public.reality_read_exact_same_original_recovery_ci_candidate_v2(expected||jsonb_build_object('attempt_id',first_try))->>'status'
  IS DISTINCT FROM 'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE'
 THEN RAISE EXCEPTION 'WRONG_ATTEMPT_RETURNED_FOREIGN_TERMINAL_RECEIPT';END IF;
 UPDATE reality_internal.riley_same_original_recovery_attempts_v2 SET phase='CI_PASSED',ci_conclusion='success'
 WHERE attempt_id=target_try;
 out:=public.reality_read_exact_same_original_recovery_ci_candidate_v2(expected);
 IF out->>'ci_conclusion' IS DISTINCT FROM 'success' OR out->>'installation_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'EXACT_V2_SUCCESS_RECEIPT_NOT_REOBSERVED %',out;END IF;
 UPDATE reality_internal.riley_same_original_recovery_attempts_v2 SET ci_commit_sha=repeat('7',40) WHERE attempt_id=target_try;
 BEGIN
  PERFORM public.reality_read_exact_same_original_recovery_ci_candidate_v2(expected);
  RAISE EXCEPTION 'WRONG_STAGED_COMMIT_RETURNED_TERMINAL_RECEIPT';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'RECOVERY_CI_TERMINAL_RECEIPT_MISMATCH' THEN RAISE; END IF;
 END;
 UPDATE reality_internal.riley_same_original_recovery_attempts_v2 SET ci_commit_sha=candidate WHERE attempt_id=target_try;
 UPDATE reality_internal.riley_unattended_repair_originals_v1 SET original_settlement_receipt_ref='already-settled'
 WHERE original_work_id=expected->>'original_work_id';
 IF public.reality_read_exact_same_original_recovery_ci_candidate_v2(expected)->>'status'
  IS DISTINCT FROM 'NO_UNTESTED_SAME_ORIGINAL_RECOVERY_CANDIDATE'
 THEN RAISE EXCEPTION 'SETTLED_ATTEMPT_READMITTED';END IF;
END $proof$;
RESET ROLE;
ROLLBACK;
SELECT 'EXACT_SAME_ORIGINAL_CORRECTIVE_CI_ATTEMPT_ISOLATED';
