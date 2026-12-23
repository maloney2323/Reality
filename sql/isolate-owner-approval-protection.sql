-- CI-only candidate. In the isolate, several existing service INVOKER RPCs
-- still INSERT PREPARED rows and claim genuine owner approvals. Protect owner
-- approval provenance and the immutable binding without breaking those RPCs.
-- The previously qualified exact recovery trigger remains in place and denies
-- all direct runtime writes to ISOLATED_EXACT_RECOVERY rows.
CREATE OR REPLACE FUNCTION reality_internal.protect_isolate_owner_approval_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $guard$
DECLARE evidence_keys constant text[]:=ARRAY['source_check_scope','independent_review_receipt'];
 claim_keys constant text[]:=ARRAY['execution_wake_claimed','worker_run_id','lease_id'];
 allowed_keys text[];
BEGIN
 IF current_user='postgres' THEN
  IF TG_OP='DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
 END IF;
 -- Keep the previously verified stronger exact-lane behavior; fail closed
 -- even when the companion trigger is absent.
 IF (TG_OP<>'INSERT' AND OLD.runtime_scope->>'authority_lane'='ISOLATED_EXACT_RECOVERY')
 OR (TG_OP<>'DELETE' AND NEW.runtime_scope->>'authority_lane'='ISOLATED_EXACT_RECOVERY')
 THEN RAISE EXCEPTION 'PROTECTED_RECOVERY_RELEASE';END IF;
 IF current_user<>'service_role' OR TG_OP='DELETE' THEN RAISE EXCEPTION 'ISOLATE_OWNER_APPROVAL_PROTECTED'; END IF;
 IF TG_OP='INSERT' THEN
  IF NEW.state IS DISTINCT FROM 'PREPARED' OR NEW.approved_at IS NOT NULL OR NEW.approval_receipt_sha256 IS NOT NULL
   OR NEW.claim_id IS NOT NULL OR NEW.claimed_at IS NOT NULL OR NEW.provider_alias_observed_at IS NOT NULL
   OR NEW.provider_alias_observed_deployment_id IS NOT NULL
   OR coalesce(NEW.runtime_scope ?| evidence_keys,false)
   OR coalesce(NEW.runtime_scope ?| ARRAY['worker_run_id','lease_id'],false)
   OR NEW.runtime_scope->'execution_wake_claimed'='true'::jsonb
  THEN RAISE EXCEPTION 'ISOLATE_OWNER_APPROVAL_PROTECTED'; END IF;
  RETURN NEW;
 END IF;
 -- The row's owner, original packet, approval receipt, expiry, deployment
 -- proofs and fingerprint are immutable to service callers.
 IF (to_jsonb(NEW)-ARRAY['state','claim_id','claimed_at','runtime_scope','provider_alias_observed_at','provider_alias_observed_deployment_id'])
 IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['state','claim_id','claimed_at','runtime_scope','provider_alias_observed_at','provider_alias_observed_deployment_id'])
 THEN RAISE EXCEPTION 'ISOLATE_OWNER_APPROVAL_PROTECTED'; END IF;
 IF OLD.state='APPROVED_ONCE' AND NEW.state='CLAIMED_ONCE' THEN
  IF OLD.approved_at IS NULL OR coalesce(OLD.approval_receipt_sha256,'')!~'^sha256:[a-f0-9]{64}$'
   OR OLD.expires_at<=clock_timestamp() OR OLD.claim_id IS NOT NULL OR OLD.claimed_at IS NOT NULL
   OR NEW.claim_id IS NULL OR NEW.claimed_at IS NULL OR NEW.claimed_at<OLD.approved_at OR NEW.claimed_at>=OLD.expires_at
   OR NEW.claimed_at>clock_timestamp()
  THEN RAISE EXCEPTION 'ISOLATE_OWNER_APPROVAL_PROTECTED'; END IF;
  allowed_keys:=claim_keys;
 ELSIF OLD.state='CLAIMED_ONCE' AND NEW.state='CLAIMED_ONCE' THEN
  IF NEW.claim_id IS DISTINCT FROM OLD.claim_id OR NEW.claimed_at IS DISTINCT FROM OLD.claimed_at
   OR OLD.expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'ISOLATE_OWNER_APPROVAL_PROTECTED'; END IF;
  allowed_keys:=evidence_keys;
 ELSE
  IF NEW IS DISTINCT FROM OLD THEN RAISE EXCEPTION 'ISOLATE_OWNER_APPROVAL_PROTECTED'; END IF;
  RETURN NEW;
 END IF;
 IF (NEW.runtime_scope-allowed_keys) IS DISTINCT FROM (OLD.runtime_scope-allowed_keys)
  OR EXISTS(SELECT 1 FROM unnest(allowed_keys) AS k
   WHERE OLD.runtime_scope ? k AND NEW.runtime_scope->k IS DISTINCT FROM OLD.runtime_scope->k
    AND NOT (k='execution_wake_claimed' AND OLD.state='APPROVED_ONCE'
     AND OLD.runtime_scope->k='false'::jsonb AND NEW.runtime_scope->k='true'::jsonb))
 THEN RAISE EXCEPTION 'ISOLATE_OWNER_APPROVAL_PROTECTED'; END IF;
 -- Permit the existing independent alias observation only once, after a
 -- genuine claim, for the target already binding the approved packet.
 IF NEW.provider_alias_observed_at IS DISTINCT FROM OLD.provider_alias_observed_at
 OR NEW.provider_alias_observed_deployment_id IS DISTINCT FROM OLD.provider_alias_observed_deployment_id THEN
  IF OLD.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   RAISE EXCEPTION 'ISOLATED_TEST_DELIVERY_ATOMIC_RPC_REQUIRED'; END IF;
  IF OLD.provider_alias_observed_at IS NOT NULL OR OLD.provider_alias_observed_deployment_id IS NOT NULL
   OR NEW.state<>'CLAIMED_ONCE' OR NEW.provider_alias_observed_at IS NULL
   OR NEW.provider_alias_observed_at<NEW.claimed_at OR NEW.provider_alias_observed_at>clock_timestamp()
   OR NEW.provider_alias_observed_deployment_id IS NULL
   OR NEW.provider_alias_observed_deployment_id IS DISTINCT FROM NEW.runtime_scope->>'target_deployment_id'
  THEN RAISE EXCEPTION 'ISOLATE_OWNER_APPROVAL_PROTECTED'; END IF;
 END IF;
 RETURN NEW;
END $guard$;
REVOKE ALL ON FUNCTION reality_internal.protect_isolate_owner_approval_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS protect_isolate_owner_approval ON reality_internal.governed_worker_release_approvals_v1;
CREATE TRIGGER protect_isolate_owner_approval BEFORE INSERT OR UPDATE OR DELETE
ON reality_internal.governed_worker_release_approvals_v1 FOR EACH ROW
EXECUTE FUNCTION reality_internal.protect_isolate_owner_approval_v1();
