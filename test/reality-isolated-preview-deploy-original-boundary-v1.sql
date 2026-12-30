-- Independent disposable database qualification, not a Vercel or benchmark action.
BEGIN;
CREATE SCHEMA reality_internal;
DO $roles$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END$roles$;
ALTER ROLE service_role BYPASSRLS;
CREATE TABLE reality_internal.governed_original_install_reviews_v1(
 original_work_id text PRIMARY KEY,attempt_id uuid UNIQUE,owner_id uuid,shift_id uuid,
 exact_install_target_branch text,source_file_path text,expected_preinstall_blob_sha text,
 phase text,isolated_github_write_verified boolean,preview_auto_deploy_verified boolean,
 approval_receipt_id uuid,installed_commit_sha text,original_final_receipt_id uuid,updated_at timestamptz
);
CREATE TABLE reality_internal.governed_original_source_write_probes_v1(
 original_work_id text,attempt_id uuid,owner_id uuid,shift_id uuid,target_branch text,original_source_path text,
 exact_source_blob_sha text,result_status text,github_http_status integer,provider_commit_sha text,
 inert_probe_path text,provider_probe_blob_sha text
);
CREATE TABLE reality_internal.riley_unattended_repair_originals_v1(
 original_work_id text PRIMARY KEY,owner_id uuid,shift_id uuid,phase text,installed boolean,production_changed boolean,
 exact_approval_receipt_ref text,original_settlement_receipt_ref text
);
CREATE FUNCTION public.reality_read_current_shift_execution_graph_v1() RETURNS jsonb LANGUAGE sql STABLE
 AS $read$ SELECT current_setting('ci.preview_deploy_scope',true)::jsonb $read$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
REVOKE ALL ON FUNCTION public.reality_read_current_shift_execution_graph_v1() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reality_read_current_shift_execution_graph_v1() TO service_role;
\ir ../supabase/migrations/20261114_generalized_original_preview_deployment_receipt_v1.sql
\ir ../supabase/migrations/20261114_generalized_vercel_actor_evidence_label_v2.sql
\ir ../supabase/migrations/20261115_generalized_vercel_app_correlated_deploy_receipt_v2.sql
\ir ../supabase/migrations/20261211210000_pin_preview_deploy_receipt_to_uninstalled_original.sql
INSERT INTO reality_internal.governed_original_install_reviews_v1(
 original_work_id,attempt_id,owner_id,shift_id,exact_install_target_branch,source_file_path,expected_preinstall_blob_sha,
 phase,isolated_github_write_verified,preview_auto_deploy_verified)
 VALUES('work:'||repeat('a',32),'00000000-0000-4000-8000-000000000001',
 '00000000-0000-4000-8000-000000000002','00000000-0000-4000-8000-000000000003',
 'reality/isolated-fixture','src/example.js',repeat('a',40),'REVIEW_STAGED_NOT_INSTALL_READY',true,false);
INSERT INTO reality_internal.governed_original_source_write_probes_v1
 SELECT original_work_id,attempt_id,owner_id,shift_id,exact_install_target_branch,source_file_path,expected_preinstall_blob_sha,
 'GITHUB_WRITE_AND_ORIGINAL_SOURCE_READBACK_VERIFIED',201,repeat('b',40),'evidence/fixture.json',repeat('c',40)
 FROM reality_internal.governed_original_install_reviews_v1;
INSERT INTO reality_internal.riley_unattended_repair_originals_v1
 SELECT original_work_id,owner_id,shift_id,'SOURCE_ADMITTED',false,false,NULL,NULL
 FROM reality_internal.governed_original_install_reviews_v1;
SET LOCAL ROLE service_role;
DO $proof$ DECLARE
 graph jsonb:='{"status":"OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED","owner_id":"00000000-0000-4000-8000-000000000002",
  "shift_id":"00000000-0000-4000-8000-000000000003","installation_authorized":false,"production_changed":false}';
 attempt uuid:='00000000-0000-4000-8000-000000000001'; sha text:=repeat('b',40);
 deploy_url text:='https://vercel.com/test-team/reality/AbCd1234567890';
 receipt jsonb; scenario text; fn integer;
BEGIN
 PERFORM set_config('ci.preview_deploy_scope',graph::text,true);
 receipt:=public.reality_read_generalized_original_auto_deploy_scope_v1();
 IF receipt->>'attempt_id' IS DISTINCT FROM attempt::text OR receipt->>'canary_commit_sha' IS DISTINCT FROM sha
  OR receipt->>'shift_id' IS DISTINCT FROM graph->>'shift_id' OR receipt->>'installation_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'editable target did not match exact uninstalled source'; END IF;
 FOREACH scenario IN ARRAY ARRAY['foreign_shift','missing_authority','installed_after_read','source_drift_after_read'] LOOP
  IF scenario='foreign_shift' THEN
   PERFORM set_config('ci.preview_deploy_scope',(graph||'{"shift_id":"00000000-0000-4000-8000-000000000004"}')::text,true);
  ELSIF scenario='missing_authority' THEN
   PERFORM set_config('ci.preview_deploy_scope',(graph-'installation_authorized')::text,true);
  ELSE
   PERFORM set_config('ci.preview_deploy_scope',graph::text,true);
   IF scenario='installed_after_read' THEN UPDATE reality_internal.riley_unattended_repair_originals_v1 SET installed=true;
   ELSE UPDATE reality_internal.governed_original_source_write_probes_v1 SET original_source_path='src/not-the-tested-file.js'; END IF;
  END IF;
  FOR fn IN 1..2 LOOP
   BEGIN
    IF fn=1 THEN
     PERFORM public.reality_record_generalized_original_auto_deploy_receipt_v1(attempt,sha,17,'vercel[bot]',deploy_url);
    ELSE
     PERFORM public.reality_record_generalized_original_auto_deploy_app_receipt_v2(attempt,sha,17,19,21,deploy_url);
    END IF;
    RAISE EXCEPTION 'out-of-scope deployment proof advanced';
   EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT IN ('GENERALIZED_DEPLOY_SAME_ORIGINAL_OWNER_DRIFT','GENERALIZED_DEPLOY_NO_VERIFIED_GIT_CANARY_COMMIT',
     'GENERALIZED_DEPLOY_ORIGINAL_EXECUTION_DRIFT','GENERALIZED_VERCEL_APP_ORIGINAL_JOB_SCOPE_DRIFT',
     'GENERALIZED_VERCEL_APP_CANARY_SHA_AND_ORIGINAL_SOURCE_NOT_VERIFIED','GENERALIZED_VERCEL_APP_ORIGINAL_UNSETTLED_SCOPE_DRIFT')
    THEN RAISE; END IF;
   END;
  END LOOP;
  IF EXISTS(SELECT 1 FROM reality_internal.governed_original_preview_deploy_receipts_v1)
  THEN RAISE EXCEPTION 'denied proof was recorded'; END IF;
  UPDATE reality_internal.riley_unattended_repair_originals_v1 SET installed=false;
  UPDATE reality_internal.governed_original_source_write_probes_v1 SET original_source_path='src/example.js';
 END LOOP;
 PERFORM set_config('ci.preview_deploy_scope',graph::text,true);
 receipt:=public.reality_record_generalized_original_auto_deploy_receipt_v1(attempt,sha,17,'vercel[bot]',deploy_url);
 IF receipt->>'status' IS DISTINCT FROM 'GENERALIZED_PREVIEW_AUTO_DEPLOY_GITHUB_VERCEL_STATUS_VERIFIED'
  OR receipt->>'shift_id' IS DISTINCT FROM graph->>'shift_id'
  OR receipt->>'installation_authorized' IS DISTINCT FROM 'false'
  OR receipt->>'owner_approval_ready' IS DISTINCT FROM 'false'
  OR receipt->>'original_job_completed' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'matching receipt changed approval, settlement or identity'; END IF;
 IF (SELECT count(*) FROM reality_internal.governed_original_preview_deploy_receipts_v1)<>1
  OR EXISTS(SELECT 1 FROM reality_internal.governed_original_install_reviews_v1
   WHERE phase<>'REVIEW_STAGED_NOT_INSTALL_READY' OR approval_receipt_id IS NOT NULL OR installed_commit_sha IS NOT NULL)
 THEN RAISE EXCEPTION 'receipt is not a preapproval-only disposition'; END IF;
END $proof$;
ROLLBACK;
