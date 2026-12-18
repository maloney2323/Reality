-- Pre-activation revalidation. A candidate is not an approved or observed
-- release. This leaves the existing owner release claim and provider gates intact.
CREATE OR REPLACE FUNCTION reality_internal.exact_business_effect_release_scope_current_v1(
 p_owner uuid,p_shift uuid,p_scope jsonb
) RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $effect_release$
DECLARE p record; proof jsonb; pinned_id uuid;
BEGIN
 IF current_user<>'service_role' OR p_owner IS NULL OR p_shift IS NULL
  OR NOT coalesce(p_scope @> pg_catalog.jsonb_build_object(
   'owner_id',p_owner,'shift_id',p_shift,'capability_key','PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH',
   'business_effect_preflight_only',true,'independent_business_effect_delivery_ci_verified',true,
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false),false)
  OR coalesce(p_scope->>'business_effect_packet_id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR coalesce(p_scope->>'business_effect_event_id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR p_scope->>'business_effect_event_id'=p_shift::text
  OR coalesce(p_scope->>'business_effect_approval_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(p_scope->>'business_effect_delivery_ci_run_id','')!~'^[1-9][0-9]{0,17}$'
  OR p_scope->>'business_effect_delivery_ci_run_id'=p_scope->>'gateway_ci_run_id'
  OR p_scope->>'diagnostic_only'='true' OR p_scope ? 'additional_source_authority'
 THEN RETURN false;END IF;
 pinned_id:=(p_scope->>'business_effect_event_id')::uuid;
 SELECT packet.* INTO STRICT p FROM reality_internal.owner_business_original_effect_approvals_v1 packet
 JOIN reality_internal.governed_employee_shifts_v1 sh
  ON sh.owner_id=packet.owner_id AND sh.shift_id=packet.shift_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.owner_id=sh.owner_id AND w.shift_id=sh.shift_id AND w.plan_fingerprint=sh.plan_fingerprint
 JOIN reality_internal.owner_continuity_qualification_routes_v1 route
  ON route.owner_id=packet.owner_id AND route.original_work_id=packet.original_work_id
  AND route.continuity_ref=packet.continuity_ref AND route.source_ref=packet.source_ref
  AND route.source_epoch_fingerprint=packet.source_epoch_fingerprint
 WHERE packet.packet_id=(p_scope->>'business_effect_packet_id')::uuid
  AND packet.owner_id=p_owner AND packet.shift_id=p_shift
  AND packet.original_work_id=p_scope->>'original_work_id' AND packet.source_ref=p_scope->>'source_ref'
  AND packet.source_epoch_fingerprint=p_scope->>'source_epoch_fingerprint'
  AND packet.approval_receipt_sha256=p_scope->>'business_effect_approval_receipt_sha256'
  AND packet.authority_state='APPROVED_ONE_USE_NOT_EXECUTED' AND packet.reserved_worker_run_id IS NULL
  AND packet.approved_at>pg_catalog.clock_timestamp()-interval '30 minutes'
  AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL AND sh.planned_start_at<=pg_catalog.clock_timestamp()
  AND sh.planned_end_at='infinity'::timestamptz AND sh.status IN('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND sh.plan_fingerprint=p_scope->>'plan_fingerprint' AND w.state='ACTIVE'
  AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) allowed
    WHERE allowed->>'source_ref'=packet.source_ref)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev WHERE ev.event_id=pinned_id
    AND (ev.owner_id IS DISTINCT FROM packet.owner_id OR ev.shift_id IS DISTINCT FROM packet.shift_id
     OR ev.original_work_id IS DISTINCT FROM packet.original_work_id OR ev.source_ref IS DISTINCT FROM packet.source_ref
     OR ev.source_receipt_sha256 IS DISTINCT FROM packet.approval_receipt_sha256
     OR ev.signal_next_action IS DISTINCT FROM 'PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'))
 FOR SHARE OF packet,sh,w,route;
 proof:=public.reality_read_owner_exact_business_effect_preflight_v1(p.owner_id,p.original_work_id,p.job_class,p.effect_type);
 RETURN coalesce(proof @> pg_catalog.jsonb_build_object(
  'status','OWNER_EXACT_BUSINESS_EFFECT_AUTHORITY_PREFLIGHT','shift_id',p.shift_id,
  'canonical_original_admission_verified',true,'canonical_source_current',true,
  'consented_business_provider_verified',true,'registered_executor_independently_verified',true,
  'independent_final_original_already_present',false,'registered_executor_adapter',p.registered_execution_adapter),false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN false;
END $effect_release$;
REVOKE ALL ON FUNCTION reality_internal.exact_business_effect_release_scope_current_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.exact_business_effect_release_scope_current_v1(uuid,uuid,jsonb) TO service_role;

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
   AND a.state='CLAIMED_ONCE' AND a.provider_alias_observed_at>=a.claimed_at
   AND a.expires_at>pg_catalog.clock_timestamp()
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
    WHERE newer.scheduled_alias=a.scheduled_alias AND newer.claim_id IS DISTINCT FROM a.claim_id
    AND newer.provider_alias_observed_at>=a.provider_alias_observed_at)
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

-- Independent qualifier checks the canonical admission predicate, without
-- writing a release packet or claiming the existing approval.
CREATE OR REPLACE FUNCTION public.reality_check_exact_business_effect_release_scope_v1(
 p_owner uuid,p_shift uuid,p_alias text,p_scope jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $check_effect_release$
BEGIN
 IF current_user<>'service_role' OR p_scope->>'capability_key' IS DISTINCT FROM 'PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BUSINESS_EFFECT_RELEASE_SCOPE_UNVERIFIED','read_only',true);
 END IF;
 IF NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner,p_shift,p_alias,p_scope),false) THEN
  RETURN pg_catalog.jsonb_build_object('status','EXACT_BUSINESS_EFFECT_RELEASE_SCOPE_UNVERIFIED','read_only',true);
 END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BUSINESS_EFFECT_RELEASE_SCOPE_CURRENT_READ_ONLY',
  'owner_id',p_owner,'shift_id',p_shift,'runtime_scope',p_scope,
  'read_only',true,'release_activated',false,'execution_authorized',false,'production_changed',false);
END $check_effect_release$;
REVOKE ALL ON FUNCTION public.reality_check_exact_business_effect_release_scope_v1(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_check_exact_business_effect_release_scope_v1(uuid,uuid,text,jsonb) TO service_role;
