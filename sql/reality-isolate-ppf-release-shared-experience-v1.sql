-- Reuse the exact evidence rules in the existing shared PPF reader.
BEGIN;
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_verified_experiences_v1(p_owner uuid, p_known_before timestamp with time zone, p_channel uuid, p_revision text, p_chat_source uuid, p_chat_head text, p_provider text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT CASE WHEN p_provider='reality-release' THEN (
  -- A release outcome can only feed a later inquiry in the very same
  -- exact scope; a Chat source, other release or standing grant cannot
  -- select it by substituting for the original one-use consent.
  SELECT CASE WHEN count(*)=1 THEN coalesce(jsonb_agg(r.item) FILTER (WHERE r.item IS NOT NULL),'[]'::jsonb)
              ELSE '[]'::jsonb END
  FROM (
    SELECT reality_internal.read_isolate_ppf_release_verified_experience_v1(
      e.owner_id,e.event_id,e.evidence_receipt_sha256,p_revision,p_known_before) AS item
    FROM reality_internal.external_business_observation_outbox_v1 e
    JOIN reality_internal.external_observation_source_scope_v1 w ON w.event_id=e.event_id
      AND w.owner_id=e.owner_id AND w.evidence_receipt_sha256=e.evidence_receipt_sha256
    WHERE p_channel IS NOT NULL AND p_chat_source IS NULL AND p_chat_head IS NULL
      AND w.scope_id=p_channel AND w.scope_revision=p_revision AND w.source_system='reality-release'
      AND e.owner_id=p_owner AND e.source_provider='reality-release'
      AND pg_catalog.starts_with(e.source_ref,'provider:reality-release:ppf-release-01:')
      AND e.known_at<p_known_before
    LIMIT 2
  ) r
 ) ELSE (
 SELECT coalesce(jsonb_agg(x.item ORDER BY x.known_at DESC,x.event_id),'[]'::jsonb)
 FROM (
  SELECT e.known_at,e.event_id,jsonb_build_object('observation',v.external_observation,
    'verification',v.verifier_readback||jsonb_build_object('known_at',v.recorded_at)) AS item
  FROM reality_internal.external_universe_verified_readback_v1 v
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=v.target_event_id
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=e.owner_id
    AND g.activated_at=w.grant_activated_at AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  WHERE e.owner_id=p_owner AND e.known_at<p_known_before
    AND v.recorded_at<=p_known_before
    AND (v.verifier_readback->>'verified_at')::timestamptz<=p_known_before
    AND w.expires_at>clock_timestamp() AND g.enabled AND g.expires_at>clock_timestamp()
    AND ((p_channel IS NOT NULL AND p_chat_source IS NULL
      AND w.scope_id=p_channel AND w.scope_revision=p_revision
      AND e.source_provider=coalesce(p_provider,'google-calendar'))
     OR (p_channel IS NULL AND p_chat_source IS NOT NULL AND EXISTS(
      SELECT 1 FROM reality_internal.ppf_verified_experience_scope_v1 link
      WHERE link.owner_id=p_owner AND link.chat_source_id=p_chat_source
       AND link.chat_source_head=p_chat_head AND link.target_event_id=e.event_id
       AND link.target_receipt_sha256=e.evidence_receipt_sha256
       AND link.verifier_source_ref=v.verifier_readback->>'source_ref'
       AND link.revoked_at IS NULL AND link.valid_until>clock_timestamp()
       AND link.approved_at<=p_known_before
       AND link.approval_verifier_receipt_sha256=v.verifier_readback->>'receipt_sha256'
       AND link.approval_source_scope_id=w.scope_id
       AND link.approval_source_scope_revision=w.scope_revision
       AND link.approval_grant_activated_at=g.activated_at
      FOR SHARE OF link NOWAIT)))
    AND v.external_observation->>'owner_id'=p_owner::text
    AND v.external_observation->>'source_ref'=e.source_ref
    AND v.external_observation->>'observation_id'=e.event_id::text
    AND v.external_observation->>'receipt_sha256'=e.evidence_receipt_sha256
    AND v.verifier_readback->>'owner_id'=p_owner::text
    AND v.verifier_readback->>'target_observation_id'=e.event_id::text
    AND v.verifier_readback->>'target_receipt_sha256'=e.evidence_receipt_sha256
    AND v.external_observation->>'claim'=e.observation
    AND v.verifier_readback->>'target_claim_sha256'=
      'sha256:'||encode(sha256(convert_to(to_json(e.observation)::text,'UTF8')),'hex')
    AND v.verifier_readback->>'standing'='CURRENT_VERIFIED'
  ORDER BY e.known_at DESC,e.event_id LIMIT 2 FOR SHARE OF v,g NOWAIT
 ) x
 ) END
$function$
;
REVOKE ALL ON FUNCTION reality_internal.read_ppf_verified_experiences_v1(uuid,timestamptz,uuid,text,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
