BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regclass('reality_internal.isolate_work_backlog_batch_consent_v1') IS NULL
 THEN RAISE EXCEPTION 'PINNED_ISOLATE_BATCH_REQUIRED'; END IF;
END $guard$;

-- A batch decision narrows, but never replaces, the existing source boundary.
-- Pure readback; it does not schedule work or create an independent allowance.
CREATE FUNCTION reality_internal.read_isolate_backlog_member_scope_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_event uuid,p_receipt text,
 p_verifier_target uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $scope$
DECLARE
 b reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE;
 c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 t reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 e reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 v reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 d reality_internal.employee_discovery_observations_v1%ROWTYPE;
 a reality_internal.external_outcome_source_allowance_v1%ROWTYPE;
 s record; st record; member jsonb; at_time timestamptz; claim jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_event IS NULL
 OR coalesce(p_inventory,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_approval,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_receipt,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_deployment,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 THEN RETURN NULL; END IF;
 at_time:=clock_timestamp();
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_baseline_v1
 WHERE owner_id=p_owner AND source_inventory_sha256=p_inventory FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO t FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
 AND manifest_sha256=b.manifest_sha256 AND bound_at<=at_time AND expires_at>at_time AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
 AND manifest_sha256=b.manifest_sha256 AND readiness_sha256=t.readiness_sha256 AND approval_receipt_sha256=p_approval
 AND approved_at>=t.bound_at AND approved_at<=at_time AND revoked_at IS NULL
 AND expires_at>at_time AND expires_at<=t.expires_at FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO e FROM reality_internal.external_business_observation_outbox_v1
 WHERE event_id=p_event AND owner_id=p_owner AND evidence_receipt_sha256=p_receipt
 AND source_provider='reality-employee-work' AND published_at IS NOT NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO s FROM reality_internal.read_external_observation_source_scope_v1(e.event_id,p_owner,p_receipt);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO d FROM reality_internal.employee_discovery_observations_v1
 WHERE owner_id=p_owner AND disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
 AND e.source_ref='provider:reality-employee-work:'||encode(sha256(convert_to(source_identity,'UTF8')),'hex')
 AND e.provider_revision_sha256=reality_internal.ppf_employee_material_revision_v1(employee_discovery_observations_v1)
 AND NOT(qualified_job_created OR shift_authorized OR installation_authorized OR production_changed) FOR SHARE NOWAIT;
 IF NOT FOUND OR e.observation IS DISTINCT FROM
 reality_internal.read_ppf_exact_employee_evidence_v1(e.event_id,p_owner,e.source_ref,e.provider_revision_sha256,e.known_at)
 THEN RETURN NULL; END IF;
 SELECT value INTO member FROM jsonb_array_elements(b.opaque_members) q(value)
 WHERE value->>0='sha256:'||encode(sha256(convert_to(d.source_identity,'UTF8')),'hex')
 AND value->>1=d.evidence_sha256 AND value->>2=d.source_family AND value->>3=d.disposition
 AND (value->>4)::timestamptz=d.first_discovered_at;
 IF NOT FOUND THEN RETURN NULL; END IF;

 IF p_verifier_target IS NOT NULL THEN
  IF p_verifier_target=p_event THEN RETURN NULL; END IF;
  SELECT * INTO v FROM reality_internal.external_business_observation_outbox_v1
  WHERE event_id=p_verifier_target AND owner_id=p_owner AND source_provider='reality-qualification' FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT * INTO st FROM reality_internal.read_external_observation_source_scope_v1(v.event_id,p_owner,v.evidence_receipt_sha256);
  IF NOT FOUND THEN RETURN NULL; END IF;
  BEGIN claim:=v.observation::jsonb;
  EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
  IF claim->>'schema' IS DISTINCT FROM 'pre-shift-qualification-claim-v1'
   OR claim->>'inquiry_event_id' IS DISTINCT FROM p_event::text
   OR claim->>'basis_sha256' IS DISTINCT FROM v.provider_revision_sha256
   OR NOT EXISTS (SELECT FROM reality_internal.external_universe_inquiry_v1 u
    WHERE u.event_id=p_event AND u.pre_shift_decision_history->-1->>'qualification_target_claim'=v.observation
    AND u.pre_shift_decision_history->-1->>'status'='PRE_SHIFT_PENDING_VERIFICATION')
  THEN RETURN NULL; END IF;
  SELECT * INTO a FROM reality_internal.external_outcome_source_allowance_v1
  WHERE target_observation_id=v.event_id AND owner_id=p_owner AND target_receipt_sha256=v.evidence_receipt_sha256
   AND target_claim_sha256='sha256:'||encode(sha256(convert_to(to_json(v.observation)::text,'UTF8')),'hex')
   AND source_system NOT IN (e.source_provider,v.source_provider)
   AND source_ref NOT IN (e.source_ref,v.source_ref,d.source_ref)
   AND revoked_at IS NULL AND expires_at>clock_timestamp() AND revalidation_of_receipt_sha256 IS NULL
  FOR SHARE NOWAIT;
  IF NOT FOUND OR (SELECT count(*) FROM reality_internal.external_outcome_source_allowance_v1
    WHERE target_observation_id=v.event_id AND owner_id=p_owner AND revoked_at IS NULL AND expires_at>clock_timestamp())<>1
  THEN RETURN NULL; END IF;
 END IF;
 IF least(c.expires_at,t.expires_at,s.expires_at,coalesce(a.expires_at,c.expires_at))<=clock_timestamp() THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','CURRENT_BACKLOG_MEMBER_SCOPE','owner_id',p_owner,'original_event_id',e.event_id,
  'inventory_sha256',p_inventory,'member_sha256',member->>0,'evidence_receipt_sha256',p_receipt,
  'target_event_id',p_verifier_target,'existing_verifier_source_grant_id',a.source_grant_id,
  'read_only',true,'new_source_access_authorized',false,'model_spend_authorized',false,
  'execution_authorized',false,'installation_authorized',false);
END $scope$;
REVOKE ALL ON FUNCTION reality_internal.read_isolate_backlog_member_scope_v1(uuid,text,text,text,uuid,text,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
