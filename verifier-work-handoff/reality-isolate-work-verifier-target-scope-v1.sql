BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR pg_get_functiondef('reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)'::regprocedure)
    IS DISTINCT FROM $baseline$CREATE OR REPLACE FUNCTION reality_internal.read_external_observation_source_scope_v1(p_event uuid, p_owner uuid, p_receipt text)
 RETURNS TABLE(scope_id uuid, scope_revision text, grant_activated_at timestamp with time zone, expires_at timestamp with time zone, calendar_connection_id uuid)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a reality_internal.external_business_observation_outbox_v1%rowtype;
BEGIN
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 e
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.evidence_receipt_sha256=p_receipt;
 IF NOT FOUND THEN RETURN; END IF;
 IF a.source_provider='google-calendar' THEN
  RETURN QUERY SELECT w.channel_id,w.channel_revision,w.grant_activated_at,w.expires_at,w.connection_id
  FROM reality_internal.calendar_evidence_wake_v1 q
  JOIN reality_internal.calendar_evidence_watch_v1 w ON w.channel_id=q.channel_id
  WHERE q.wake_sha256=a.intake_wake_sha256 AND w.owner_id=a.owner_id
   AND q.envelope->>'channel_revision'=w.channel_revision AND w.revoked_at IS NULL
   AND w.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF w NOWAIT;
 ELSE
  RETURN QUERY SELECT b.scope_id,b.scope_revision,b.grant_activated_at,b.expires_at,NULL::uuid
  FROM reality_internal.external_observation_source_scope_v1 b
  WHERE b.event_id=a.event_id AND b.owner_id=a.owner_id AND b.source_system=a.source_provider
   AND b.source_ref=a.source_ref AND b.evidence_receipt_sha256=a.evidence_receipt_sha256
   AND pg_catalog.starts_with(a.source_ref,'provider:'||b.source_system||':')
   AND pg_catalog.length(a.source_ref)>pg_catalog.length('provider:'||b.source_system||':')
   AND b.revoked_at IS NULL AND b.expires_at>pg_catalog.clock_timestamp()
   AND NOT EXISTS (
    SELECT 1 FROM reality_internal.archived_work_event_approval_v1 link
    WHERE link.event_id=b.event_id AND NOT EXISTS (
     SELECT 1 FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
     JOIN reality_internal.isolate_work_backlog_batch_binding_v1 t
      USING(owner_id,inventory_sha256,deployment_id)
     WHERE c.owner_id=b.owner_id AND c.owner_id=link.owner_id
      AND c.inventory_sha256=link.inventory_sha256 AND c.deployment_id=link.deployment_id
      AND c.approval_receipt_sha256=link.approval_receipt_sha256
      AND c.manifest_sha256=t.manifest_sha256 AND c.readiness_sha256=t.readiness_sha256
      AND c.revoked_at IS NULL AND c.approved_at<=pg_catalog.clock_timestamp()
      AND c.expires_at>pg_catalog.clock_timestamp()
      AND t.revoked_at IS NULL AND t.bound_at<=pg_catalog.clock_timestamp()
      AND t.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF c,t NOWAIT
    )
   )
   AND (b.employee_parent_event_id IS NULL OR EXISTS (
    SELECT 1 FROM reality_internal.external_observation_source_scope_v1 parent
    WHERE parent.event_id=b.employee_parent_event_id AND parent.owner_id=b.owner_id
     AND parent.source_system=b.source_system AND parent.source_ref=b.source_ref
     AND parent.scope_id=b.scope_id AND parent.scope_revision=b.scope_revision
     AND parent.grant_activated_at=b.grant_activated_at AND parent.revoked_at IS NULL
     AND parent.employee_refresh_vault_key_id IS NOT NULL
     AND parent.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF parent NOWAIT
   )) FOR SHARE OF b NOWAIT;
 END IF;
END $function$
$baseline$
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_WORK_SOURCE_READER_PREDECESSOR_REQUIRED'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION reality_internal.read_external_observation_source_scope_v1(p_event uuid, p_owner uuid, p_receipt text)
 RETURNS TABLE(scope_id uuid, scope_revision text, grant_activated_at timestamp with time zone, expires_at timestamp with time zone, calendar_connection_id uuid)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a reality_internal.external_business_observation_outbox_v1%rowtype;
 original reality_internal.external_business_observation_outbox_v1%rowtype;
 original_scope record; claim jsonb; proposal jsonb; proposal_receipt text; pending jsonb;
 batch record; g record; v record; batch_until timestamptz; allowance_until timestamptz;
 verifier_until timestamptz; delegation_until timestamptz; allowance_id uuid;
BEGIN
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 e
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.evidence_receipt_sha256=p_receipt;
 IF NOT FOUND THEN RETURN; END IF;
 IF a.source_provider='google-calendar' THEN
  RETURN QUERY SELECT w.channel_id,w.channel_revision,w.grant_activated_at,w.expires_at,w.connection_id
  FROM reality_internal.calendar_evidence_wake_v1 q
  JOIN reality_internal.calendar_evidence_watch_v1 w ON w.channel_id=q.channel_id
  WHERE q.wake_sha256=a.intake_wake_sha256 AND w.owner_id=a.owner_id
   AND q.envelope->>'channel_revision'=w.channel_revision AND w.revoked_at IS NULL
   AND w.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF w NOWAIT;
 ELSIF a.source_provider='reality-qualification' THEN
  -- An internal proposal target never inherits a static or caller supplied
  -- scope. Rebuild the intersection on every call, including after read I/O.
  IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
   OR a.source_ref !~ '^provider:reality-qualification:[0-9a-f-]{36}$' THEN RETURN; END IF;
  BEGIN
   claim := a.observation::jsonb;
  EXCEPTION WHEN invalid_text_representation THEN RETURN; END;
  IF jsonb_typeof(claim) IS DISTINCT FROM 'object'
   OR claim->>'schema' IS DISTINCT FROM 'pre-shift-qualification-claim-v1'
   OR claim->>'basis_sha256' IS DISTINCT FROM a.provider_revision_sha256
   OR coalesce(claim->>'inquiry_event_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
   OR a.source_ref IS DISTINCT FROM 'provider:reality-qualification:'||(claim->>'inquiry_event_id')
   OR a.event_id::text=claim->>'inquiry_event_id' THEN RETURN; END IF;
  SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1 e
   WHERE e.event_id=(claim->>'inquiry_event_id')::uuid AND e.owner_id=p_owner
    AND e.source_provider='reality-employee-work' AND e.published_at IS NOT NULL
    AND e.known_at<=a.known_at AND a.known_at<=clock_timestamp() FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN; END IF;
  SELECT * INTO original_scope FROM reality_internal.read_external_observation_source_scope_v1(
   original.event_id, p_owner, original.evidence_receipt_sha256);
  IF NOT FOUND THEN RETURN; END IF;
  SELECT d.expires_at INTO delegation_until FROM reality_internal.owner_routine_delegations_v1 d
   WHERE d.owner_id=p_owner AND d.enabled AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND d.activated_at=original_scope.grant_activated_at AND d.expires_at>clock_timestamp()
   FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN; END IF;
  SELECT u.receipt#>'{decision,pre_shift_proposal}', u.receipt->>'decision_receipt_sha256'
   INTO proposal, proposal_receipt FROM reality_internal.external_universe_inquiry_v1 u
   WHERE u.event_id=original.event_id;
  IF jsonb_typeof(proposal) IS DISTINCT FROM 'object' OR proposal?'decision_receipt_sha256'
   OR coalesce(proposal_receipt,'') !~ '^sha256:[0-9a-f]{64}$' THEN RETURN; END IF;
  pending:=reality_internal.read_current_pre_shift_qualification_v1(p_owner,original.event_id,
   proposal||jsonb_build_object('decision_receipt_sha256',proposal_receipt),NULL);
  IF pending->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION'
   OR pending->>'qualification_target_claim' IS DISTINCT FROM a.observation
   OR pending->>'basis_sha256' IS DISTINCT FROM a.provider_revision_sha256
   OR pending->'execution_authorized' IS DISTINCT FROM 'false'::jsonb THEN RETURN; END IF;
  SELECT c.expires_at,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256 INTO batch
   FROM reality_internal.archived_work_event_approval_v1 l
   JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c USING(owner_id,inventory_sha256,deployment_id)
   WHERE l.event_id=original.event_id AND l.owner_id=p_owner
    AND l.approval_receipt_sha256=c.approval_receipt_sha256
    AND c.approved_at<=clock_timestamp() AND c.revoked_at IS NULL
    AND c.expires_at>clock_timestamp() FOR SHARE OF l,c NOWAIT;
  IF NOT FOUND OR (reality_internal.read_isolate_backlog_member_scope_v1(p_owner,batch.inventory_sha256,
   batch.deployment_id,batch.approval_receipt_sha256,original.event_id,original.evidence_receipt_sha256,NULL)
   ->>'status') IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE' THEN RETURN; END IF;
  batch_until:=batch.expires_at;
  FOR g IN SELECT x.source_grant_id,x.source_ref,x.source_system,x.target_receipt_sha256,x.target_claim_sha256,x.expires_at
   FROM reality_internal.external_outcome_source_allowance_v1 x
   WHERE x.owner_id=p_owner AND x.target_observation_id=a.event_id
    AND x.revoked_at IS NULL AND x.expires_at>clock_timestamp() FOR SHARE NOWAIT
  LOOP
   IF allowance_id IS NOT NULL OR g.target_receipt_sha256 IS DISTINCT FROM p_receipt
    OR g.target_claim_sha256 IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(to_json(a.observation)::text,'UTF8')),'hex')
    OR g.source_system IN (a.source_provider,original.source_provider)
    OR g.source_ref IN (a.source_ref,original.source_ref,pending->>'source_ref')
    OR NOT starts_with(g.source_ref,'provider:'||g.source_system||':')
   THEN RETURN; END IF;
   allowance_id:=g.source_grant_id;
   allowance_until:=g.expires_at;
  END LOOP;
  IF allowance_id IS NULL OR NOT EXISTS(
   SELECT FROM reality_internal.external_outcome_source_allowance_v1 x
    WHERE x.source_grant_id=allowance_id AND x.revalidation_of_receipt_sha256 IS NULL
  ) THEN RETURN; END IF;
  FOR v IN SELECT b.expires_at FROM reality_internal.isolate_external_outcome_verifier_v1 b
   WHERE b.source_grant_id=allowance_id AND b.revoked_at IS NULL AND b.expires_at>clock_timestamp()
   FOR SHARE NOWAIT
  LOOP
   IF verifier_until IS NOT NULL THEN RETURN; END IF;
   verifier_until:=v.expires_at;
  END LOOP;
  IF verifier_until IS NULL THEN RETURN; END IF;
  RETURN QUERY SELECT original_scope.scope_id, original_scope.scope_revision, original_scope.grant_activated_at,
   least(original_scope.expires_at,delegation_until,batch_until,allowance_until,verifier_until), NULL::uuid
   WHERE least(original_scope.expires_at,delegation_until,batch_until,allowance_until,verifier_until)>clock_timestamp();
 ELSE
  RETURN QUERY SELECT b.scope_id,b.scope_revision,b.grant_activated_at,b.expires_at,NULL::uuid
  FROM reality_internal.external_observation_source_scope_v1 b
  WHERE b.event_id=a.event_id AND b.owner_id=a.owner_id AND b.source_system=a.source_provider
   AND b.source_ref=a.source_ref AND b.evidence_receipt_sha256=a.evidence_receipt_sha256
   AND pg_catalog.starts_with(a.source_ref,'provider:'||b.source_system||':')
   AND pg_catalog.length(a.source_ref)>pg_catalog.length('provider:'||b.source_system||':')
   AND b.revoked_at IS NULL AND b.expires_at>pg_catalog.clock_timestamp()
   AND NOT EXISTS (
    SELECT 1 FROM reality_internal.archived_work_event_approval_v1 link
    WHERE link.event_id=b.event_id AND NOT EXISTS (
     SELECT 1 FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
     JOIN reality_internal.isolate_work_backlog_batch_binding_v1 t
      USING(owner_id,inventory_sha256,deployment_id)
     WHERE c.owner_id=b.owner_id AND c.owner_id=link.owner_id
      AND c.inventory_sha256=link.inventory_sha256 AND c.deployment_id=link.deployment_id
      AND c.approval_receipt_sha256=link.approval_receipt_sha256
      AND c.manifest_sha256=t.manifest_sha256 AND c.readiness_sha256=t.readiness_sha256
      AND c.revoked_at IS NULL AND c.approved_at<=pg_catalog.clock_timestamp()
      AND c.expires_at>pg_catalog.clock_timestamp()
      AND t.revoked_at IS NULL AND t.bound_at<=pg_catalog.clock_timestamp()
      AND t.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF c,t NOWAIT
    )
   )
   AND (b.employee_parent_event_id IS NULL OR EXISTS (
    SELECT 1 FROM reality_internal.external_observation_source_scope_v1 parent
    WHERE parent.event_id=b.employee_parent_event_id AND parent.owner_id=b.owner_id
     AND parent.source_system=b.source_system AND parent.source_ref=b.source_ref
     AND parent.scope_id=b.scope_id AND parent.scope_revision=b.scope_revision
     AND parent.grant_activated_at=b.grant_activated_at AND parent.revoked_at IS NULL
     AND parent.employee_refresh_vault_key_id IS NOT NULL
     AND parent.expires_at>pg_catalog.clock_timestamp() FOR SHARE OF parent NOWAIT
   )) FOR SHARE OF b NOWAIT;
 END IF;
END $function$
;
COMMIT;
