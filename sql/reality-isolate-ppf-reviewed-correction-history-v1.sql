-- Passive isolate draft. No grants, execution, or scope changes.
-- This replaces the existing service-only readback in place. The prior evidence
-- comes only from the exact original decision of a current verified correction.
BEGIN;
-- Refuse fresh creation or replacement of an unexpectedly exposed function.
DO $acl$
DECLARE
 f oid:=pg_catalog.to_regprocedure('public.reality_read_owner_external_universe_advisories_v1(uuid)');
BEGIN
 IF f IS NULL OR NOT EXISTS (
  SELECT FROM pg_catalog.pg_proc p WHERE p.oid=f AND p.prosecdef
   AND p.proconfig=ARRAY['search_path=""']
   AND NOT EXISTS(SELECT FROM pg_catalog.aclexplode(coalesce(p.proacl,pg_catalog.acldefault('f',p.proowner))) a
    WHERE a.privilege_type='EXECUTE' AND a.grantee NOT IN (p.proowner,pg_catalog.to_regrole('service_role')::oid))
 ) OR NOT pg_catalog.has_function_privilege('service_role',f,'EXECUTE')
   OR pg_catalog.has_function_privilege('anon',f,'EXECUTE')
   OR pg_catalog.has_function_privilege('authenticated',f,'EXECUTE')
 THEN RAISE EXCEPTION 'PPF_CORRECTION_REQUIRES_EXISTING_SERVICE_ONLY_READBACK'; END IF;
END;
$acl$;
CREATE OR REPLACE FUNCTION public.reality_read_owner_external_universe_advisories_v1(p_owner_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
 SELECT jsonb_build_object('owner_id',p_owner_id,
  'coverage','CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',
  'items',coalesce(jsonb_agg(projected ORDER BY known_at DESC,event_id),'[]'::jsonb))
 FROM (
  SELECT a.known_at,a.event_id,jsonb_build_object(
   'source_ref',a.source_ref,'known_at',a.known_at,
   'evidence_receipt_sha256',a.evidence_receipt_sha256,
   'decision_receipt_sha256',d.receipt->>'decision_receipt_sha256',
   'decision',d.receipt->'decision','advisory_signal',d.receipt->'advisory_signal') AS projected
  FROM reality_internal.external_business_observation_outbox_v1 a
  JOIN reality_internal.external_universe_inquiry_v1 d ON d.event_id=a.event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
     a.event_id,p_owner_id,a.evidence_receipt_sha256) s ON true
  LEFT JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=p_owner_id
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
   AND g.activated_at=s.grant_activated_at AND g.expires_at>pg_catalog.clock_timestamp()
  WHERE a.owner_id=p_owner_id AND d.source_scope_id=s.scope_id
   AND CASE WHEN a.source_provider='github-work' AND a.source_ref='provider:github-work:maloney2323/Reality'
    THEN reality_internal.isolate_github_started_event_expiry_v1(
     a.owner_id,a.event_id,a.evidence_receipt_sha256,s.grant_activated_at) IS NOT NULL
    ELSE g.owner_id IS NOT NULL END
   AND d.source_scope_revision=s.scope_revision AND d.grant_activated_at=s.grant_activated_at
   AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND (d.receipt#>>'{decision,mode}'='suggest' OR
     (d.receipt#>>'{decision,mode}'='defer' AND jsonb_typeof(d.receipt#>'{decision,findings}')='array'
      AND d.receipt#>'{decision,findings}'<>'[]'::jsonb))
   AND d.receipt#>'{decision,evidence_ids}' ? 'evidence_1'
   AND d.receipt#>>'{advisory_signal,exact_decision_sha256}'=d.receipt->>'decision_sha256'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 newer
     JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
       newer.event_id,p_owner_id,newer.evidence_receipt_sha256) ns ON true
     WHERE newer.owner_id=p_owner_id AND newer.source_ref=a.source_ref
      AND newer.source_provider=a.source_provider AND newer.known_at>a.known_at
      AND ns.scope_id=s.scope_id AND ns.scope_revision=s.scope_revision
      AND ns.grant_activated_at=s.grant_activated_at)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 c
     WHERE c.owner_id=p_owner_id AND c.prior_verifier_receipt_sha256=ANY(d.basis_verifier_receipts))
  UNION ALL
  -- Current corrected advisory, not a new fact, a restated historical
  -- decision, or a permission. The original and verifier grants must all
  -- remain current; an old or unsealed receipt cannot enter Chat.
  SELECT (pnd.receipt->>'recorded_at')::timestamptz,pnd.wake_id,jsonb_build_object(
   'source_ref',a.source_ref,'known_at',pnd.receipt->>'recorded_at',
   'evidence_receipt_sha256',c.receipt_sha256,
   'decision_receipt_sha256',pnd.receipt->>'decision_receipt_sha256',
   'superseded_decision_receipt_sha256',pnd.decision_receipt_sha256,
   'prior_advisory',CASE WHEN d.receipt#>'{decision,evidence_ids}'='["evidence_1"]'::jsonb
    THEN jsonb_build_object(
    'source_ref',a.source_ref,'known_at',a.known_at,
    'evidence_receipt_sha256',a.evidence_receipt_sha256,
    'decision_receipt_sha256',d.receipt->>'decision_receipt_sha256',
    'decision',d.receipt->'decision','advisory_signal',d.receipt->'advisory_signal') END,
   'decision',pnd.receipt->'decision','advisory_signal',pnd.receipt->'advisory_signal')
  FROM reality_internal.external_universe_verdict_reconsideration_v1 pnd
  JOIN reality_internal.external_business_observation_outbox_v1 a ON a.event_id=pnd.decision_event_id
  JOIN reality_internal.external_universe_inquiry_v1 d ON d.event_id=a.event_id
  JOIN reality_internal.external_outcome_verdict_correction_v1 c ON c.correction_id=pnd.correction_id
  JOIN reality_internal.external_outcome_source_allowance_v1 v
    ON v.source_grant_id=c.source_grant_id AND v.owner_id=p_owner_id AND v.revoked_at IS NULL
  JOIN reality_internal.external_universe_verified_readback_v1 root ON root.target_event_id=c.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
     a.event_id,p_owner_id,a.evidence_receipt_sha256) s ON true
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
     c.target_event_id,p_owner_id,c.proof->>'target_receipt_sha256') target ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=p_owner_id
   AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' AND g.enabled
   AND g.activated_at=pnd.grant_activated_at
  WHERE a.owner_id=p_owner_id AND c.owner_id=p_owner_id
   AND pnd.source_scope_id=s.scope_id AND pnd.source_scope_id=target.scope_id
   AND pnd.source_scope_revision=s.scope_revision AND pnd.source_scope_revision=target.scope_revision
   AND pnd.grant_activated_at=s.grant_activated_at AND pnd.grant_activated_at=target.grant_activated_at
   AND least(v.expires_at,g.expires_at,s.expires_at,target.expires_at)>pg_catalog.clock_timestamp()
   AND root.verifier_readback->>'standing'='CURRENT_VERIFIED'
   AND d.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND pnd.decision_receipt_sha256=d.receipt->>'decision_receipt_sha256'
   AND pnd.receipt->>'prior_advisory_receipt_sha256'=pnd.decision_receipt_sha256
   AND pnd.receipt->>'kind'='VERIFIED_VERDICT_CORRECTION'
   AND pnd.receipt->>'event_id'=pnd.wake_id::text AND pnd.receipt->>'owner_id'=p_owner_id::text
   AND pnd.receipt->>'source_ref'=a.source_ref AND pnd.receipt->>'evidence_receipt_sha256'=c.receipt_sha256
   AND pnd.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND coalesce(pnd.receipt->>'recorded_at','')~'^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
   AND (pnd.receipt#>>'{decision,mode}'='suggest' OR
     (pnd.receipt#>>'{decision,mode}'='defer' AND jsonb_typeof(pnd.receipt#>'{decision,findings}')='array'
      AND pnd.receipt#>'{decision,findings}'<>'[]'::jsonb))
   AND pnd.receipt#>'{decision,evidence_ids}' ? 'evidence_1'
   AND pnd.receipt#>>'{advisory_signal,exact_decision_sha256}'=pnd.receipt->>'decision_sha256'
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_outcome_verdict_correction_v1 newer
     WHERE newer.target_event_id=c.target_event_id AND newer.prior_verifier_receipt_sha256=c.receipt_sha256)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 newer
     JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
       newer.event_id,p_owner_id,newer.evidence_receipt_sha256) ns ON true
     WHERE newer.owner_id=p_owner_id AND newer.source_ref=a.source_ref
      AND newer.source_provider=a.source_provider AND newer.known_at>a.known_at
      AND ns.scope_id=s.scope_id AND ns.scope_revision=s.scope_revision
      AND ns.grant_activated_at=s.grant_activated_at)
  ORDER BY known_at DESC,event_id LIMIT 5
 ) bounded;
$function$;


COMMIT;
