-- Scratch candidate: pure, private projection of the existing authorized
-- native PPF context. Does not activate a trial, spend, or grant further reads.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1
            WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'ISOLATE_FUNDED_PPF_CONTEXT_PASSIVE_INSTALL_REQUIRED'; END IF;
END $guard$;
CREATE FUNCTION reality_internal.read_funded_work_exact_ppf_context_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text,
 p_event uuid,p_evidence text,p_claim uuid,p_snapshot text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SET search_path='' AS $context$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 current_scope record; current_wake jsonb; member_scope jsonb; receipt_row reality_internal.external_universe_inquiry_v1%ROWTYPE;
 prior jsonb; experiences jsonb; offer jsonb; context_hash text; basis text; receipt_experience_hash text;
 as_known_at text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_event IS NULL OR p_claim IS NULL
 OR coalesce(p_deployment,'')!~'^dpl_[a-zA-Z0-9]{8,96}$'
 OR EXISTS(SELECT FROM unnest(ARRAY[p_inventory,p_approval,p_capability_sha256,p_evidence,p_snapshot]) x(v)
  WHERE coalesce(x.v,'')!~'^sha256:[a-f0-9]{64}$')
 THEN RETURN NULL; END IF;
 current_wake:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);
 IF current_wake->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE'
 OR current_wake->'execution_authorized' IS DISTINCT FROM 'false'::jsonb THEN RETURN NULL; END IF;
 member_scope:=reality_internal.read_isolate_backlog_member_scope_v1(p_owner,p_inventory,p_deployment,p_approval,p_event,p_evidence,NULL);
 IF member_scope->>'status' IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE'
 OR member_scope->>'original_event_id' IS DISTINCT FROM p_event::text
 OR member_scope->>'evidence_receipt_sha256' IS DISTINCT FROM p_evidence THEN RETURN NULL; END IF;
 SELECT * INTO anchor FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE (a.owner_id,a.event_id,a.evidence_receipt_sha256)=(p_owner,p_event,p_evidence)
  AND a.source_provider='reality-employee-work';
 IF NOT FOUND OR anchor.known_at IS NULL OR anchor.known_at>clock_timestamp() OR anchor.observation IS NULL
 OR anchor.observation IS DISTINCT FROM reality_internal.read_ppf_exact_employee_evidence_v1(
  anchor.event_id,anchor.owner_id,anchor.source_ref,anchor.provider_revision_sha256,anchor.known_at) THEN RETURN NULL; END IF;
 SELECT * INTO receipt_row FROM reality_internal.external_universe_inquiry_v1 i
 WHERE i.event_id=p_event AND i.claim_id=p_claim AND i.snapshot_sha256=p_snapshot AND i.claim_until>clock_timestamp()
 AND i.receipt IS NULL
 AND i.exact_evidence_checkpoint->>'status'='UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
 AND i.exact_evidence_checkpoint->>'snapshot_sha256'=p_snapshot
 AND i.exact_evidence_checkpoint->>'evidence_receipt_sha256'=p_evidence;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO current_scope FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_evidence);
 IF NOT FOUND OR current_scope.scope_id IS NULL OR current_scope.grant_activated_at IS NULL
 OR current_scope.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;

 -- Match the ordinary inquiry's same live source scope and known-before
 -- rules. No lookup across original owners, revision grants, or expired
 -- archival batches. A same-member hash alone never confers old read access.
 SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,
  'read_only',true,'execution_authorized',false,'independently_verified',false,
  'anchor_receipt_sha256',e.evidence_receipt_sha256,
  'decision_receipt_sha256',h.receipt->>'decision_receipt_sha256',
  'known_at',h.receipt->>'recorded_at','findings',h.receipt#>'{decision,findings}')
  ||CASE WHEN CASE WHEN jsonb_typeof(h.receipt#>'{decision,inquiry_questions}')='array'
    THEN jsonb_array_length(h.receipt#>'{decision,inquiry_questions}') BETWEEN 1 AND 4 ELSE false END
  THEN jsonb_build_object('inquiry_questions',h.receipt#>'{decision,inquiry_questions}') ELSE '{}'::jsonb END
 INTO prior
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_universe_inquiry_v1 h ON h.event_id=e.event_id
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) preceding ON true
 CROSS JOIN LATERAL (SELECT CASE WHEN pg_input_is_valid(h.receipt->>'recorded_at','timestamp with time zone')
   THEN (h.receipt->>'recorded_at')::timestamptz END t) recorded
 CROSS JOIN LATERAL (SELECT reality_internal.read_ppf_verified_experiences_v1(e.owner_id,e.known_at,
   preceding.scope_id,preceding.scope_revision,NULL,NULL,e.source_provider) items) used_history
 WHERE e.owner_id=p_owner AND e.event_id<>p_event AND e.evidence_receipt_sha256<>p_evidence
  AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
  AND (preceding.scope_id,preceding.scope_revision,preceding.grant_activated_at)
      =(current_scope.scope_id,current_scope.scope_revision,current_scope.grant_activated_at)
  AND e.known_at<anchor.known_at AND recorded.t<anchor.known_at
  AND h.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
  AND h.receipt->>'decision_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
  AND NOT EXISTS(SELECT FROM reality_internal.external_universe_verdict_reconsideration_v1 w WHERE w.decision_event_id=e.event_id)
  AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(used_history.items::text,'UTF8')),'hex')
  AND NOT EXISTS(SELECT FROM jsonb_array_elements(used_history.items) r(item)
    JOIN reality_internal.external_outcome_verdict_correction_v1 withdrawn
      ON withdrawn.owner_id=e.owner_id AND withdrawn.prior_verifier_receipt_sha256=r.item#>>'{verification,receipt_sha256}')
  AND CASE WHEN jsonb_typeof(h.receipt#>'{decision,findings}')='array' THEN
    jsonb_array_length(h.receipt#>'{decision,findings}') BETWEEN 1 AND 2 OR (
     jsonb_array_length(h.receipt#>'{decision,findings}')=0 AND CASE WHEN jsonb_typeof(h.receipt#>'{decision,inquiry_questions}')='array'
       THEN jsonb_array_length(h.receipt#>'{decision,inquiry_questions}') BETWEEN 1 AND 4 ELSE false END)
    ELSE false END
 ORDER BY recorded.t DESC,e.event_id LIMIT 1;

 experiences:=reality_internal.read_ppf_verified_experiences_v1(
  p_owner,anchor.known_at,current_scope.scope_id,current_scope.scope_revision,NULL,NULL,anchor.source_provider);
 IF jsonb_typeof(experiences) IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 IF jsonb_array_length(experiences)>3 OR EXISTS (
  SELECT FROM jsonb_array_elements(experiences) v(item)
  JOIN reality_internal.external_outcome_verdict_correction_v1 c
   ON c.prior_verifier_receipt_sha256=v.item#>>'{verification,receipt_sha256}' AND c.owner_id=p_owner
 ) THEN RETURN NULL; END IF;
 -- Existing exact source/delegation/verifier eligibility. No offer can be
 -- derived from archive metadata, transport proof, or investigation consent.
 offer:=reality_internal.read_ppf_inquiry_forecast_offer_v1(p_owner,p_event,p_evidence);
 basis:=reality_internal.ppf_experience_basis_v1(experiences);
 receipt_experience_hash:='sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex');
 as_known_at:=to_char(anchor.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"');
 context_hash:='sha256:'||encode(sha256(convert_to(jsonb_build_array(
  'funded-ppf-context-v1',p_owner,p_inventory,p_deployment,p_approval,p_event,p_evidence,p_claim,p_snapshot,
  current_scope.scope_id,current_scope.scope_revision,current_scope.grant_activated_at,as_known_at,prior,experiences,offer)::text,'UTF8')),'hex');
 RETURN jsonb_build_object('status','EXACT_FUNDED_PPF_CONTEXT_CURRENT','owner_id',p_owner,'event_id',p_event,
  'source_ref',anchor.source_ref,'evidence_receipt_sha256',p_evidence,'claim_id',p_claim,'snapshot_sha256',p_snapshot,
  'approval_receipt_sha256',p_approval,'context_sha256',context_hash,'as_known_at',as_known_at,
  'prior_findings',prior,'external_experiences',experiences,'experience_basis_sha256',basis,
  'durable_experience_stamp_sha256',receipt_experience_hash,'forecast_offer',offer,
  'new_source_access_authorized',false,'execution_authorized',false,'read_only',true);
END $context$;
REVOKE ALL ON FUNCTION reality_internal.read_funded_work_exact_ppf_context_v1(
 uuid,text,text,text,text,uuid,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;

-- Internal prepare/check spike tied to the existing exact inquiry checkpoint.
-- Phase checks must be called in the same transaction as permit/record, after
-- existing owner checks. Not a public RPC and not wired by this migration.
CREATE FUNCTION reality_internal.fence_funded_work_exact_ppf_context_v1(
 p_mode text,p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text,
 p_event uuid,p_evidence text,p_claim uuid,p_snapshot text,p_basis text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SET search_path='' AS $fence$
DECLARE
 c jsonb; old_hash text; wake jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_event IS NULL OR coalesce(p_mode,'') NOT IN ('prepare','check')
 OR (p_mode='prepare' AND p_basis IS NOT NULL)
 OR (p_mode='check' AND coalesce(p_basis,'')!~'^sha256:[a-f0-9]{64}$') THEN RETURN NULL; END IF;

 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 PERFORM pg_advisory_xact_lock(hashtextextended('exact-employee-inquiry:'||p_event::text,0));
 c:=reality_internal.read_funded_work_exact_ppf_context_v1(p_owner,p_inventory,p_deployment,p_approval,
  p_capability_sha256,p_event,p_evidence,p_claim,p_snapshot);
 IF c->>'status' IS DISTINCT FROM 'EXACT_FUNDED_PPF_CONTEXT_CURRENT'
 OR coalesce(c->>'context_sha256','')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT i.exact_evidence_checkpoint->>'funded_ppf_context_sha256' INTO old_hash
 FROM reality_internal.external_universe_inquiry_v1 i WHERE i.event_id=p_event
  AND i.claim_id=p_claim AND i.snapshot_sha256=p_snapshot AND i.receipt IS NULL
  AND i.exact_evidence_checkpoint->>'evidence_receipt_sha256'=p_evidence FOR UPDATE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF old_hash IS NOT NULL THEN
  IF old_hash IS DISTINCT FROM c->>'context_sha256'
     OR (p_mode='check' AND old_hash IS DISTINCT FROM p_basis)
  THEN RETURN NULL; END IF;
  RETURN c;
 END IF;
 IF p_mode<>'prepare' THEN RETURN NULL; END IF;
 wake:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);
 IF wake->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE'
 OR EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1 v
   WHERE v.trial_id=(wake->>'trial_id')::uuid AND v.event_id=p_event)
 THEN RETURN NULL; END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 i
 SET exact_evidence_checkpoint=i.exact_evidence_checkpoint||jsonb_build_object('funded_ppf_context_sha256',c->>'context_sha256')
 WHERE i.event_id=p_event;
 RETURN c;
END $fence$;
REVOKE ALL ON FUNCTION reality_internal.fence_funded_work_exact_ppf_context_v1(
 text,uuid,text,text,text,text,uuid,text,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
