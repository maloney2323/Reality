BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regprocedure('public.reality_record_isolate_pre_shift_disposition_v1(uuid,uuid,jsonb,uuid)') IS NULL
 THEN RAISE EXCEPTION 'ISOLATED_PRE_SHIFT_BASELINE_REQUIRED'; END IF;
END $guard$;

-- Materialize only the private, provisional verification target from the
-- already-saved, typed Universe decision. This gives no source or execution
-- permission; the existing independent verifier still needs its own scope.
CREATE FUNCTION public.reality_stage_isolate_pre_shift_verifier_target_v1(p_owner uuid,p_event uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $stage$
DECLARE
 proposal jsonb; inquiry reality_internal.external_universe_inquiry_v1%ROWTYPE;
 original reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 target reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 pending jsonb; ref text; rev text; wake text; receipt text; at_time timestamptz;
BEGIN
 IF p_owner IS NULL OR p_event IS NULL OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RETURN NULL; END IF;
 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1
 WHERE event_id=p_event AND owner_id=p_owner AND source_provider='reality-employee-work';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO inquiry FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=p_event;
 IF NOT FOUND THEN RETURN NULL; END IF;
 proposal:=inquiry.receipt#>'{decision,pre_shift_proposal}';
 IF jsonb_typeof(proposal) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 -- The receipt is emitted only after both signal boundaries validated the
 -- native decision. Derive its linkage rather than trusting a passed-in ID.
 IF proposal?'decision_receipt_sha256' THEN RETURN NULL; END IF;
 proposal:=proposal||jsonb_build_object('decision_receipt_sha256',inquiry.receipt->>'decision_receipt_sha256');
 pending:=reality_internal.read_current_pre_shift_qualification_v1(p_owner,p_event,proposal,NULL);
 IF pending->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION'
 OR pending->'independently_qualified' IS DISTINCT FROM 'false'::jsonb
 OR pending->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR pending->'installation_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RETURN NULL; END IF;

 PERFORM pg_advisory_xact_lock(hashtextextended('reality:pre-shift-target:'||p_event::text,0));
 SELECT * INTO inquiry FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=p_event FOR UPDATE;
 IF inquiry.receipt#>'{decision,pre_shift_proposal}' IS DISTINCT FROM proposal-'decision_receipt_sha256'
 OR inquiry.receipt->>'decision_receipt_sha256' IS DISTINCT FROM proposal->>'decision_receipt_sha256'
 THEN RETURN NULL; END IF;
 IF inquiry.pre_shift_decision_history->-1->'independently_qualified'='true'::jsonb THEN RETURN NULL; END IF;
 ref:='provider:reality-qualification:'||p_event::text;
 rev:=pending->>'basis_sha256';
 receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('isolate-pre-shift-verifier-target-v1',
  p_owner,p_event,original.evidence_receipt_sha256,rev,pending->>'qualification_target_claim')::text,'UTF8')),'hex');
 wake:='sha256:'||encode(sha256(convert_to(jsonb_build_array('isolate-pre-shift-target-effect-v1',p_event,receipt)::text,'UTF8')),'hex');
 SELECT * INTO target FROM reality_internal.external_business_observation_outbox_v1
 WHERE owner_id=p_owner AND source_ref=ref AND provider_revision_sha256=rev;
 IF FOUND THEN
  IF target.source_provider IS DISTINCT FROM 'reality-qualification'
  OR target.evidence_receipt_sha256 IS DISTINCT FROM receipt
  OR target.observation IS DISTINCT FROM pending->>'qualification_target_claim' THEN RETURN NULL; END IF;
 ELSE
  pending:=public.reality_record_isolate_pre_shift_disposition_v1(p_owner,p_event,proposal,NULL);
  IF pending->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION'
   OR pending->>'basis_sha256' IS DISTINCT FROM rev THEN RETURN NULL; END IF;
  at_time:=clock_timestamp();
  INSERT INTO reality_internal.external_business_observation_outbox_v1
  (intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
   evidence_receipt_sha256,known_at,observation)
  VALUES(wake,'reality-qualification',p_owner,ref,rev,receipt,at_time,pending->>'qualification_target_claim')
  RETURNING * INTO target;
 END IF;
 RETURN jsonb_build_object('status','EXACT_PRE_SHIFT_VERIFIER_TARGET_STAGED','event_id',p_event,
  'target_event_id',target.event_id,'target_evidence_receipt_sha256',target.evidence_receipt_sha256,
  'basis_sha256',rev,'verification_pending',true,'independently_qualified',false,
  'new_source_access_authorized',false,'execution_authorized',false,'installation_authorized',false);
END $stage$;
REVOKE ALL ON FUNCTION public.reality_stage_isolate_pre_shift_verifier_target_v1(uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_stage_isolate_pre_shift_verifier_target_v1(uuid,uuid) TO service_role;
COMMIT;
