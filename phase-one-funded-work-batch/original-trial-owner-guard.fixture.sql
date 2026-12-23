CREATE OR REPLACE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE consent reality_internal.isolate_github_trial_owner_reviews_v1%ROWTYPE;
 exact_consent reality_internal.isolate_employee_evidence_consent_v1%ROWTYPE;
BEGIN
 IF TG_OP='UPDATE' THEN
  IF (OLD.trial_id,OLD.owner_id,OLD.deployment_id,OLD.capability_sha256,OLD.approved_at,OLD.expires_at)
      IS DISTINCT FROM
     (NEW.trial_id,NEW.owner_id,NEW.deployment_id,NEW.capability_sha256,NEW.approved_at,NEW.expires_at)
    OR (OLD.exact_employee_checkpoint_id,OLD.exact_employee_reasoning_approval_sha256)
      IS DISTINCT FROM (NEW.exact_employee_checkpoint_id,NEW.exact_employee_reasoning_approval_sha256)
    OR (OLD.revoked_at IS NOT NULL AND OLD.revoked_at IS DISTINCT FROM NEW.revoked_at) THEN
   RAISE EXCEPTION 'Existing trial authority is immutable';
  END IF;
  RETURN NEW;
 END IF;
 IF NEW.exact_employee_checkpoint_id IS NOT NULL THEN
  SELECT * INTO exact_consent FROM reality_internal.isolate_employee_evidence_consent_v1
  WHERE checkpoint_id=NEW.exact_employee_checkpoint_id AND owner_id=NEW.owner_id AND deployment_id=NEW.deployment_id
   AND withdrawn_at IS NULL AND approved_at IS NOT NULL AND model_trial_id=NEW.trial_id
   AND model_approved_at=NEW.approved_at AND model_approval_receipt_sha256=NEW.exact_employee_reasoning_approval_sha256
   AND model_approval_receipt_sha256 IS DISTINCT FROM approval_receipt_sha256
  FOR SHARE;
  IF NOT FOUND OR NEW.approved_at>clock_timestamp() OR NEW.approved_at<exact_consent.approved_at
    OR exact_consent.expires_at<NEW.expires_at OR NEW.expires_at<=clock_timestamp() OR NEW.revoked_at IS NOT NULL
    OR NEW.reserved_microusd<>0 OR NEW.reserved_calls<>0
    OR NEW.reserved_input_tokens<>0 OR NEW.reserved_output_tokens<>0
  THEN RAISE EXCEPTION 'Exact active Work model approval required'; END IF;
  RETURN NEW;
 END IF;
 -- A concurrent withdrawal serializes with this exact insertion. No authorization
 -- is inherited from named release approval, session state, or an environment flag.
 SELECT * INTO consent FROM reality_internal.isolate_github_trial_owner_reviews_v1
  WHERE trial_id=NEW.trial_id AND owner_id=NEW.owner_id AND deployment_id=NEW.deployment_id
  FOR SHARE;
 IF NOT FOUND OR consent.approval_receipt_sha256 IS NULL OR consent.revoked_at IS NOT NULL
  OR consent.approved_at<>NEW.approved_at OR NEW.approved_at>clock_timestamp()
  OR consent.expires_at<NEW.expires_at OR NEW.expires_at<=clock_timestamp()
  OR NEW.reserved_microusd<>0 OR NEW.reserved_calls<>0
  OR NEW.reserved_input_tokens<>0 OR NEW.reserved_output_tokens<>0 THEN
  RAISE EXCEPTION 'Exact active GitHub trial owner consent required';
 END IF;
 RETURN NEW;
END $function$;
