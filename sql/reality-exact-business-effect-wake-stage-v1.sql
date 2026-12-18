-- Reuse the canonical resume inbox. The recorded business approval is
-- demand, never release authority; require a separately observed exact release.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_business_effect_wake_scope_v1(p_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $effect_scope$
DECLARE a record; guard jsonb;
 action constant text:='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH';
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_claim IS NULL THEN RETURN NULL; END IF;
 SELECT rel.*,p.packet_id,p.original_work_id,p.source_ref,p.job_class,p.effect_type,p.registered_execution_adapter,
  p.approval_receipt_sha256 AS effect_receipt,p.source_epoch_fingerprint AS effect_epoch,
  s.plan_fingerprint INTO STRICT a
 FROM reality_internal.governed_worker_release_approvals_v1 rel
 JOIN reality_internal.owner_business_original_effect_approvals_v1 p
  ON p.owner_id=rel.owner_id AND p.shift_id=rel.shift_id
  AND p.packet_id::text=rel.runtime_scope->>'business_effect_packet_id'
  AND p.approval_receipt_sha256=rel.runtime_scope->>'business_effect_approval_receipt_sha256'
  AND p.original_work_id=rel.runtime_scope->>'original_work_id'
  AND p.source_ref=rel.runtime_scope->>'source_ref'
 JOIN reality_internal.owner_continuity_qualification_routes_v1 q ON q.owner_id=p.owner_id
  AND q.original_work_id=p.original_work_id AND q.continuity_ref=p.continuity_ref
  AND q.source_ref=p.source_ref AND q.source_epoch_fingerprint=p.source_epoch_fingerprint
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=p.owner_id AND s.shift_id=p.shift_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=s.owner_id
  AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint AND w.state='ACTIVE'
 WHERE rel.claim_id=p_claim AND rel.capability_key=action AND rel.state='CLAIMED_ONCE'
  AND rel.expires_at>pg_catalog.clock_timestamp() AND rel.release_sha~'^[a-f0-9]{40}$'
  AND rel.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.approval_receipt_sha256<>p.approval_receipt_sha256
  AND rel.provider_alias_observed_at>=rel.claimed_at
  AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
  AND rel.runtime_scope @> pg_catalog.jsonb_build_object('plan_fingerprint',s.plan_fingerprint,
   'source_epoch_fingerprint',p.source_epoch_fingerprint,'child_execution_enabled',false,
   'parent_delivery_enabled',false,'production_changed',false)
  AND rel.runtime_scope->>'business_effect_event_id'~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  AND rel.runtime_scope->>'business_effect_event_id'<>p.shift_id::text
  AND rel.runtime_scope->>'continuity_revision'~'^[1-9][0-9]{0,15}$'
  AND rel.runtime_scope->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$'
  AND rel.runtime_scope->>'continuity_root_id'~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  AND p.authority_state='APPROVED_ONE_USE_NOT_EXECUTED' AND p.reserved_worker_run_id IS NULL
  AND p.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND p.approved_at>pg_catalog.clock_timestamp()-interval '30 minutes'
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=p.source_ref)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=rel.scheduled_alias AND newer.claim_id<>rel.claim_id
    AND newer.provider_alias_observed_at>=rel.provider_alias_observed_at)
 FOR SHARE OF rel,p,q,s,w;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(a.shift_id);
 IF NOT coalesce(guard @> pg_catalog.jsonb_build_object(
  'status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',a.owner_id,'shift_id',a.shift_id,
  'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256'),false)
  OR guard->>'revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision' THEN RETURN NULL; END IF;
 -- The service-only provider preflight is rechecked by the claimed worker.
 RETURN pg_catalog.jsonb_build_object('owner_id',a.owner_id,'shift_id',a.shift_id,'plan_fingerprint',a.plan_fingerprint,
  'original_work_id',a.original_work_id,'source_ref',a.source_ref,'release_sha',a.release_sha,'packet_id',a.packet_id,
  'event_id',a.runtime_scope->>'business_effect_event_id','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',(a.runtime_scope->>'continuity_revision')::bigint,'previous_receipt_sha256',a.approval_receipt_sha256,
  'source_receipt_sha256',a.effect_receipt,'execution_authorized',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $effect_scope$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_business_effect_wake_scope_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_business_effect_wake_scope_v1(uuid) TO service_role;

-- Stage the precise signed notification demand, not an execution claim.
-- The notifier owns signing, nonce, dispatch and singleflight.
CREATE OR REPLACE FUNCTION reality_internal.stage_exact_business_effect_wake_v1(p_claim uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $effect_wake$
DECLARE b jsonb; desired uuid; ev uuid; sh uuid; own uuid; work text; src text; head text; rev bigint; prior text; receipt text;
 action constant text:='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH';
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL; END IF;
 b:=reality_internal.read_exact_business_effect_wake_scope_v1(p_claim);
 IF b IS NULL THEN RETURN NULL; END IF;
 desired:=(b->>'event_id')::uuid; sh:=(b->>'shift_id')::uuid; own:=(b->>'owner_id')::uuid;
 work:=b->>'original_work_id';src:=b->>'source_ref';head:=b->>'continuity_head_sha256';
 rev:=(b->>'continuity_revision')::bigint;prior:=b->>'previous_receipt_sha256';receipt:=b->>'source_receipt_sha256';
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('reality:exact-effect-wake:'||receipt,0))
 THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.owner_id=own AND e.shift_id=sh
  AND e.signal_next_action=action AND e.source_receipt_sha256=receipt) THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,owner_id,shift_id,original_work_id,source_ref,
  signal_kind,continuity_head_sha256,continuity_revision,previous_receipt_sha256,source_receipt_sha256,
  event_causality_sha256,signal_next_action,release_continuation_claim_id,governed_wake_requested_at)
 VALUES(desired,own,sh,work,src,'QUALIFIER_PROOF_CHANGED',head,rev,prior,receipt,
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   sh::text||'|'||work||'|'||head||'|'||rev::text||'|'||prior||'|'||receipt,'UTF8')),'hex'),
  action,p_claim,pg_catalog.clock_timestamp()) ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 RETURN ev;
END $effect_wake$;
REVOKE ALL ON FUNCTION reality_internal.stage_exact_business_effect_wake_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Approval is an event for the existing dispatcher only when the independently
-- observed release already names this exact receipt. Otherwise retain it.
CREATE OR REPLACE FUNCTION reality_internal.on_exact_business_effect_approval_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $effect_approval$
DECLARE release_id uuid;
BEGIN
 BEGIN
  SELECT a.claim_id INTO STRICT release_id FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id
   AND a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
   AND a.runtime_scope @> pg_catalog.jsonb_build_object('business_effect_packet_id',NEW.packet_id,
    'business_effect_approval_receipt_sha256',NEW.approval_receipt_sha256);
  IF reality_internal.read_exact_business_effect_wake_scope_v1(release_id) IS NOT NULL THEN
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN no_data_found OR too_many_rows THEN NULL;
 WHEN query_canceled OR OTHERS THEN RAISE WARNING 'EXACT_BUSINESS_EFFECT_WAKE_PENDING_APPROVAL_RETAINED';
 END;
 RETURN NEW;
END $effect_approval$;
REVOKE ALL ON FUNCTION reality_internal.on_exact_business_effect_approval_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS reality_exact_business_effect_approval_wake_v1
 ON reality_internal.owner_business_original_effect_approvals_v1;
CREATE TRIGGER reality_exact_business_effect_approval_wake_v1
 AFTER UPDATE OF authority_state ON reality_internal.owner_business_original_effect_approvals_v1
 FOR EACH ROW WHEN (OLD.authority_state='AWAITING_EXACT_OWNER_APPROVAL'
  AND NEW.authority_state='APPROVED_ONE_USE_NOT_EXECUTED')
 EXECUTE FUNCTION reality_internal.on_exact_business_effect_approval_v1();
