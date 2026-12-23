-- Passive, operator-only registration for the existing policy issuer.
-- Installing the routine registers nothing and creates no owner/source grant.
BEGIN;
DO $guard$ BEGIN
 IF current_user <> 'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'ISOLATE_OPERATOR_REQUIRED'; END IF;
END $guard$;

CREATE FUNCTION reality_internal.stage_preverified_work_source_policy_v1(
 p_policy reality_internal.isolate_work_independent_source_policy_v1,
 p_batch_readiness text
) RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $stage$
DECLARE v jsonb;
BEGIN
 IF current_user <> 'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_policy.revoked_at IS NOT NULL
 OR coalesce(p_batch_readiness,'') !~ '^sha256:[a-f0-9]{64}$'
 OR coalesce(p_policy.probe_verified_unix,0) <= 0
 OR p_policy.probe_verified_unix>extract(epoch FROM clock_timestamp())
 OR coalesce(p_policy.expires_unix,0)<=extract(epoch FROM clock_timestamp())
 THEN RAISE EXCEPTION 'WORK_SOURCE_POLICY_NOT_STAGED'; END IF;

 -- The existing validator reads the candidate from the same transaction.
 -- Preserve prior rows, even revoked ones. Never replace an approved policy.
 IF NOT EXISTS(SELECT 1 FROM reality_internal.isolate_work_independent_source_policy_v1 AS w
 WHERE w IS NOT DISTINCT FROM p_policy) THEN
  INSERT INTO reality_internal.isolate_work_independent_source_policy_v1
  SELECT (p_policy).*;
 END IF;
 v:=reality_internal.read_funded_work_output_policy_candidate_v1(
  p_policy.owner_id,p_policy.inventory_sha256,p_policy.deployment_id,p_policy.manifest_sha256,
  p_batch_readiness,clock_timestamp());
 IF v->>'status' IS DISTINCT FROM 'FUNDED_WORK_OUTPUT_POLICY_CURRENT'
 OR v->>'receipt_sha256' IS DISTINCT FROM p_policy.readiness_sha256
 OR v->>'source_ref' IS DISTINCT FROM p_policy.source_ref
 OR v->'independently_qualified' IS DISTINCT FROM 'false'::jsonb
 OR v->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'WORK_SOURCE_POLICY_NOT_STAGED'; END IF;
 RETURN v->>'receipt_sha256';
END $stage$;
REVOKE ALL ON FUNCTION reality_internal.stage_preverified_work_source_policy_v1(
 reality_internal.isolate_work_independent_source_policy_v1,text
) FROM public,anon,authenticated,service_role;
COMMIT;
