-- Review only. Run only within exact separately authorized isolate rollback.
-- Quiesce the candidate ingress before this transaction. Retain every receipt.
BEGIN;
DO $scope$
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'OSC rollback requires the exact isolated database';
 END IF;
END;
$scope$;
ALTER ROLE reality_osc_trigger_runtime NOLOGIN;
ALTER ROLE reality_osc_worker_runtime NOLOGIN;
ALTER ROLE reality_osc_issuer_runtime NOLOGIN;
ALTER ROLE reality_osc_verifier_runtime NOLOGIN;
REVOKE reality_osc_wake_intake FROM reality_osc_trigger_runtime;
REVOKE reality_osc_worker FROM reality_osc_worker_runtime;
REVOKE reality_osc_chat_issuer FROM reality_osc_issuer_runtime;
REVOKE reality_osc_release_verifier FROM reality_osc_verifier_runtime;
-- Stop new owner install decisions and installer claims. Keep old receipt
-- rows and independent readback separate, and do not touch original Work.
REVOKE EXECUTE ON FUNCTION public.reality_owner_standalone_osc_install_v1(text,uuid,text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb),
 public.reality_recheck_standalone_osc_install_claim_v1(uuid,uuid,text) FROM reality_osc_preview_installer;
COMMIT;
