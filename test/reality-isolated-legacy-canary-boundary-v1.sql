-- Disposable qualification database. No provider, real shift, or preview is contacted.
BEGIN;
CREATE SCHEMA reality_internal;
DO $roles$BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END$roles$;
ALTER ROLE service_role BYPASSRLS;
CREATE TABLE reality_internal.riley_unattended_repair_originals_v1(
 original_work_id text PRIMARY KEY, owner_id uuid, shift_id uuid,
 phase text, installed boolean, production_changed boolean,
 exact_approval_receipt_ref text, original_settlement_receipt_ref text,
 candidate_commit_sha text, candidate_artifact_sha256 text
);
CREATE TABLE reality_internal.native263_exact_install_warrants_v1(
 original_work_id text PRIMARY KEY, owner_id uuid, shift_id uuid, state text,
 approval_receipt_id uuid, owner_approved_at timestamptz, installed_commit_sha text,
 deployment_id text, original_final_receipt_id uuid, exact_target_branch text,
 expected_preinstall_blob_sha text
);
CREATE FUNCTION public.reality_read_current_shift_execution_graph_v1() RETURNS jsonb
 LANGUAGE sql STABLE AS $read$ SELECT current_setting('ci.canary_graph',true)::jsonb $read$;
REVOKE ALL ON FUNCTION public.reality_read_current_shift_execution_graph_v1() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reality_read_current_shift_execution_graph_v1() TO service_role;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\ir ../supabase/migrations/20261112000002_native263_contents_probe_v1.sql
\ir ../supabase/migrations/20261112000003_native263_contents_permission_retest_v2.sql
\ir ../supabase/migrations/20261112000006_native263_active_preview_auto_deploy_probe_v1.sql
\ir ../supabase/migrations/20261211205900_require_complete_scope_for_legacy_canary_claims.sql
INSERT INTO reality_internal.riley_unattended_repair_originals_v1 VALUES(
 'work:873a6e74fd14c6beacc9042dd8021dfc','85eeae0b-2988-43c4-b20c-590fb51da70d','9460cfff-937a-4105-9093-2e41ab39a950',
 'CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL',false,false,NULL,NULL,
 'e44ee294f21c73803a2bcdb5a9cb487f0f80fc85',
 'sha256:459e2bbe9a9d9c7037c87542a9cdbebf06f77a6d368d72769c79fdbef7947f48'
);
INSERT INTO reality_internal.native263_exact_install_warrants_v1(
 original_work_id,owner_id,shift_id,state,exact_target_branch,expected_preinstall_blob_sha)
 SELECT original_work_id,owner_id,shift_id,'STAGED_UNAPPROVED',
  'reality/isolated-openai-governance-gateway-20261108','aaf22a1f69a2c3e91e18641cf1ef40d16a563bc0'
 FROM reality_internal.riley_unattended_repair_originals_v1;
DO $permissions$ DECLARE invalid_role text;
BEGIN
 FOREACH invalid_role IN ARRAY ARRAY['anon','authenticated'] LOOP
  IF has_function_privilege(invalid_role,'public.reality_claim_native263_contents_canary_v1()','EXECUTE')
   OR has_function_privilege(invalid_role,'public.reality_claim_native263_contents_canary_v2()','EXECUTE')
   OR has_function_privilege(invalid_role,'public.reality_claim_native263_preview_auto_deploy_probe_v1(text)','EXECUTE')
  THEN RAISE EXCEPTION 'user-facing role acquired canary capability'; END IF;
 END LOOP;
END $permissions$;
SET LOCAL ROLE service_role;
DO $proof$ DECLARE
 graph jsonb := '{
  "status":"OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED",
  "owner_id":"85eeae0b-2988-43c4-b20c-590fb51da70d","shift_id":"9460cfff-937a-4105-9093-2e41ab39a950",
  "completion_bound":true,"execution_scope_from_owner_warrant_only":true,"installation_authorized":false,"production_changed":false,
  "jobs":[{"original_work_id":"work:873a6e74fd14c6beacc9042dd8021dfc","original_kind":"REAL_ENGINEERING_REPAIR_ORIGINAL",
   "source_ref":"https://github.com/maloney2323/Reality/issues/263","phase":"CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL",
   "independent_source_proof_verified":true,"capability_installation_authorized":false}]
 }'::jsonb;
 action text; packet jsonb; bad_graph jsonb; before_sha text:=repeat('c',40);
BEGIN
 FOREACH action IN ARRAY ARRAY['v1','v2','preview'] LOOP
  FOR bad_graph IN SELECT v FROM (VALUES
   (graph-'completion_bound'),(graph-'owner_id'),(graph-'installation_authorized'),
   (graph||'{"production_changed":true}'),(graph||'{"shift_id":"00000000-0000-4000-8000-000000000001"}')
  ) x(v) LOOP
   PERFORM set_config('ci.canary_graph',bad_graph::text,true);
   BEGIN
    CASE action
     WHEN 'v1' THEN PERFORM public.reality_claim_native263_contents_canary_v1();
     WHEN 'v2' THEN PERFORM public.reality_claim_native263_contents_canary_v2();
     ELSE PERFORM public.reality_claim_native263_preview_auto_deploy_probe_v1(before_sha);
    END CASE;
    RAISE EXCEPTION 'incomplete canary context was accepted';
   EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT IN ('NATIVE263_CANARY_ORIGINAL_SHIFT_WARRANT_INVALID','NATIVE263_CANARY_SOURCE_OR_OWNER_CONTEXT_CHANGED',
      'AUTO_DEPLOY_ORIGINAL_OWNER_WARRANT_DRIFT','AUTO_DEPLOY_EXACT_UNINSTALLED_ORIGINAL_REQUIRED')
    THEN RAISE; END IF;
   END;
  END LOOP;
 END LOOP;
 IF EXISTS(SELECT 1 FROM reality_internal.native263_contents_canary_probes_v1)
  OR EXISTS(SELECT 1 FROM reality_internal.native263_contents_canary_probes_v2)
  OR EXISTS(SELECT 1 FROM reality_internal.native263_preview_auto_deploy_probes_v1)
 THEN RAISE EXCEPTION 'rejected context left a claim'; END IF;
 PERFORM set_config('ci.canary_graph',graph::text,true);
 packet:=public.reality_claim_native263_contents_canary_v1();
 IF packet->>'status' IS DISTINCT FROM 'ONE_INERT_CANARY_WRITE_PROBE_CLAIMED'
  OR packet->>'installation_authorized' IS DISTINCT FROM 'false'
  OR packet->>'production_changed' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'v1 did not return one inert claim'; END IF;
 packet:=public.reality_claim_native263_contents_canary_v1();
 IF packet->>'status' IS DISTINCT FROM 'ALREADY_CLAIMED_OR_RECORDED_NEVER_REPOST' THEN RAISE EXCEPTION 'v1 repeat'; END IF;
 packet:=public.reality_claim_native263_contents_canary_v2();
 IF packet->>'status' IS DISTINCT FROM 'ONE_INERT_CANARY_WRITE_PROBE_CLAIMED'
  OR packet->>'installation_authorized' IS DISTINCT FROM 'false'
  OR packet->>'production_changed' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'v2 did not return one inert claim'; END IF;
 packet:=public.reality_claim_native263_contents_canary_v2();
 IF packet->>'status' IS DISTINCT FROM 'ALREADY_CLAIMED_OR_RECORDED_NEVER_REPOST' THEN RAISE EXCEPTION 'v2 repeat'; END IF;
 BEGIN
  PERFORM public.reality_claim_native263_preview_auto_deploy_probe_v1(before_sha);
  RAISE EXCEPTION 'preview claim without independently verified provider prerequisite';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'AUTO_DEPLOY_GOVERNED_GITHUB_WRITE_NOT_PROVEN' THEN RAISE; END IF; END;
 PERFORM public.reality_record_native263_contents_canary_v2('WRITE_READBACK_VERIFIED',201,repeat('a',40),repeat('b',40));
 packet:=public.reality_claim_native263_preview_auto_deploy_probe_v1(before_sha);
 IF packet->>'status' IS DISTINCT FROM 'EXACT_INERT_ACTIVE_PREVIEW_DEPLOY_PROBE_CLAIMED'
  OR packet->>'installation_authorized' IS DISTINCT FROM 'false'
  OR packet->>'source_installed' IS DISTINCT FROM 'false'
  OR packet->>'production_changed' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'preview proof crossed install boundary'; END IF;
 packet:=public.reality_claim_native263_preview_auto_deploy_probe_v1(repeat('d',40));
 IF packet->>'status' IS DISTINCT FROM 'EXISTING_ACTIVE_PREVIEW_PROBE_FENCED_NO_REPOST'
  OR packet->>'preview_before_sha' IS DISTINCT FROM before_sha
 THEN RAISE EXCEPTION 'preview no-replay fence changed'; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.riley_unattended_repair_originals_v1
   WHERE installed OR production_changed OR exact_approval_receipt_ref IS NOT NULL OR original_settlement_receipt_ref IS NOT NULL)
 THEN RAISE EXCEPTION 'canary changed original'; END IF;
END $proof$;
ROLLBACK;
