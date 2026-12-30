-- An unavailable read is supplementary evidence. Only the Qualifier's
-- independently existing, unique maintenance demand can identify the job.
-- A read never supplies a source, authority, release, retry or plan.
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1
 ADD COLUMN IF NOT EXISTS read_failure_observations jsonb NOT NULL DEFAULT '{}'::jsonb,
 ADD COLUMN IF NOT EXISTS read_failure_wake_receipt text;

CREATE OR REPLACE FUNCTION public.reality_record_confirmed_evidence_read_v1(
 p_owner_id uuid,p_shift_id uuid,p_source text,p_failure text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $record$
DECLARE d record; i record; evidence jsonb; h text; observed jsonb;
BEGIN
 IF current_user<>'service_role' OR p_owner_id IS NULL OR p_shift_id IS NULL
  OR coalesce(p_source,'') NOT IN ('CHAT_OPERATIONAL_INCIDENTS','RELEASE_DIAGNOSTIC')
  OR coalesce(p_failure,'') NOT IN ('TIMEOUT','UNAVAILABLE','INVALID_RESPONSE')
 THEN RAISE EXCEPTION 'CONFIRMED_READ_SCOPE_REQUIRED'; END IF;
 -- Do not attribute a shift-level outage to an arbitrary pending original.
 SELECT q.*,count(*) OVER() AS matches INTO d
 FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) q
 WHERE q.owner_id=p_owner_id AND q.shift_id=p_shift_id
  AND q.source_evidence->>'diagnostic_scope'='EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY'
  AND q.source_evidence->>'blocker_code'='QUALIFIER_SOURCE_LINEAGE_CONNECTION_UNVERIFIED'
  AND q.source_evidence @> '{"execution_authorized":false,"investigation_only":true,"replay_authorized":false,"original_job_completed":false,"installation_authorized":false,"production_changed":false}';
 IF NOT FOUND OR d.matches<>1 OR EXISTS(
  SELECT FROM reality_internal.governed_original_independent_final_receipts_v1 f
  WHERE f.owner_id=p_owner_id AND f.shift_id=p_shift_id AND f.original_work_id=d.source_evidence->>'original_work_id')
 THEN RETURN jsonb_build_object('status','EXACT_UNSETTLED_MAINTENANCE_DEMAND_REQUIRED','execution_authorized',false); END IF;
 evidence:=d.source_evidence;
 h:='sha256:'||encode(sha256(convert_to(evidence::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(
  owner_id,shift_id,kind,evidence_key,evidence_sha256,error_summary,source_evidence)
 VALUES(p_owner_id,p_shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',d.evidence_key,h,
  'Unresolved source lineage. Verify the recorded read outage separately before attributing a cause.',evidence)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
 SELECT * INTO STRICT i FROM reality_internal.owner_shift_continuity_incidents_v1
 WHERE owner_id=p_owner_id AND shift_id=p_shift_id AND kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND evidence_key=d.evidence_key FOR UPDATE;
 IF i.phase<>'DETECTED' OR i.investigation_attempts<>0 OR i.investigation_lease_id IS NOT NULL
  OR i.investigation_receipt_sha256 IS NOT NULL OR i.evidence_sha256 IS DISTINCT FROM h
  OR i.source_evidence IS DISTINCT FROM evidence OR i.read_failure_observations ? p_source
 THEN RETURN jsonb_build_object('status','EXISTING_EVIDENCE_RECONCILE_ONLY','execution_authorized',false); END IF;
 observed:=jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,'incident_id',i.incident_id,
  'evidence_sha256',h,'source',p_source,'failure',p_failure,'observed_at',clock_timestamp(),
  'cause_verified',false,'execution_authorized',false,'replay_authorized',false,'installation_authorized',false);
 h:='sha256:'||encode(sha256(convert_to(observed::text,'UTF8')),'hex');
 UPDATE reality_internal.owner_shift_continuity_incidents_v1
 SET read_failure_observations=read_failure_observations||jsonb_build_object(p_source,observed)
 WHERE incident_id=i.incident_id;
 RETURN observed||jsonb_build_object('status','CONFIRMED_EVIDENCE_READ_RECORDED','receipt_sha256',h);
END $record$;
REVOKE ALL ON FUNCTION public.reality_record_confirmed_evidence_read_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_confirmed_evidence_read_v1(uuid,uuid,text,text) TO service_role;

-- Second transaction. Recompute the receipt from the Ledger and require
-- a separately qualified, already activated diagnostic release. Never
-- call the provider, stage an approval or redispatch an existing event.
CREATE OR REPLACE FUNCTION public.reality_return_confirmed_evidence_read_v1(
 p_owner_id uuid,p_shift_id uuid,p_incident_id uuid,p_source text,p_receipt_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $handoff$
DECLARE i record; a record; d jsonb; e uuid;
 hold jsonb:=jsonb_build_object('status','CONFIRMED_READ_RECONCILE_ONLY','execution_authorized',false,'wake_queued',false);
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CONFIRMED_READ_SERVICE_ONLY'; END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1
 WHERE incident_id=p_incident_id AND owner_id=p_owner_id AND shift_id=p_shift_id
  AND kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND phase='DETECTED' AND investigation_attempts=0
  AND investigation_receipt_sha256 IS NULL AND investigation_lease_id IS NULL AND read_failure_wake_receipt IS NULL
  AND read_failure_observations->p_source @> jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,
   'incident_id',p_incident_id,'source',p_source,'evidence_sha256',evidence_sha256,'cause_verified',false,
   'replay_authorized',false,'installation_authorized',false,'execution_authorized',false)
  AND p_receipt_sha256='sha256:'||encode(sha256(convert_to((read_failure_observations->p_source)::text,'UTF8')),'hex')
 FOR UPDATE;
 IF NOT FOUND THEN RETURN hold;END IF;
 SELECT r.*,count(*) OVER() AS matches INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.state='CLAIMED_ONCE'
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.runtime_scope->>'diagnostic_incident_id'=p_incident_id::text
  AND r.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
  AND r.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
  AND r.runtime_scope->>'builder_failure_triage_v1' IS DISTINCT FROM 'true'
  AND r.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND r.runtime_scope->>'current_source_verification_only_v1' IS DISTINCT FROM 'true'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND NOT EXISTS(SELECT FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.claim_id IS DISTINCT FROM r.claim_id
    AND newer.provider_alias_observed_at>=r.provider_alias_observed_at);
 IF NOT FOUND OR a.matches<>1 THEN RETURN hold; END IF;
 d:=reality_internal.read_qualifier_diagnostic_release_v1(a.claim_id);
 IF NOT coalesce(d @> jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,
  'diagnostic_incident_id',p_incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,
  'qualifier_receipt_sha256',i.source_evidence->>'qualifier_receipt_sha256',
  'execution_authorized',false,'replay_authorized',false,'diagnostic_only',true),false)
 OR EXISTS(SELECT FROM reality_internal.final_loop_resume_events_v1 ev
  WHERE ev.shift_id=p_shift_id AND (ev.source_receipt_sha256=i.evidence_sha256 OR ev.state='SHADOW_PENDING'))
 OR EXISTS(SELECT FROM reality_internal.governed_original_independent_final_receipts_v1 f
  WHERE f.owner_id=p_owner_id AND f.shift_id=p_shift_id AND f.original_work_id=d->>'original_work_id')
 THEN RETURN hold; END IF;
 BEGIN
  UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET read_failure_wake_receipt=p_receipt_sha256
   WHERE incident_id=p_incident_id AND read_failure_wake_receipt IS NULL;
  SELECT ev.event_id INTO STRICT e FROM reality_internal.final_loop_resume_events_v1 ev
   WHERE ev.owner_id=p_owner_id AND ev.shift_id=p_shift_id AND ev.release_continuation_claim_id=a.claim_id
    AND ev.original_work_id=d->>'original_work_id' AND ev.source_ref=d->>'source_ref'
    AND ev.continuity_head_sha256=d->>'continuity_head_sha256' AND ev.continuity_revision::text=d->>'continuity_revision'
    AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND ev.state='SHADOW_PENDING'
    AND ev.source_receipt_sha256=i.evidence_sha256 AND ev.previous_receipt_sha256=d->>'qualifier_receipt_sha256'
    AND ev.governed_wake_request_id IS NOT NULL AND ev.governed_wake_nonce IS NOT NULL AND ev.governed_wake_worker_run_id IS NULL;
 EXCEPTION WHEN no_data_found OR too_many_rows THEN
  -- Revert any unrelated transport request in this subtransaction.
  RETURN hold;
 END;
 RETURN jsonb_build_object('status','CONFIRMED_READ_DIAGNOSTIC_QUEUED','event_id',e,'incident_id',p_incident_id,
  'receipt_sha256',p_receipt_sha256,'wake_queued',true,'execution_authorized',false,'replay_authorized',false);
END $handoff$;
REVOKE ALL ON FUNCTION public.reality_return_confirmed_evidence_read_v1(uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_return_confirmed_evidence_read_v1(uuid,uuid,uuid,text,text) TO service_role;
-- Reuse the existing event handler, singleton transport and lease.
DROP TRIGGER IF EXISTS reality_confirmed_read_return_v1 ON reality_internal.owner_shift_continuity_incidents_v1;
CREATE TRIGGER reality_confirmed_read_return_v1 AFTER UPDATE OF read_failure_wake_receipt
 ON reality_internal.owner_shift_continuity_incidents_v1 FOR EACH ROW
 WHEN (OLD.read_failure_wake_receipt IS NULL AND NEW.read_failure_wake_receipt IS NOT NULL AND NEW.phase='DETECTED')
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
