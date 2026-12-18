-- Extend the exact compiled notifier and claim without reviving a shift-wide reader.
DO $wiring$
DECLARE n text:=pg_catalog.pg_get_functiondef('reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure);
 c text:=pg_catalog.pg_get_functiondef('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure);
 nh text;ch text;
BEGIN
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT nh
 FROM pg_catalog.pg_proc WHERE oid='reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure AND prosecdef;
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT ch
 FROM pg_catalog.pg_proc WHERE oid='public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure AND NOT prosecdef;
 IF nh='64d653d67c644e31aa8a167a2e59dcaa03e3cbe26b736957692f9a0eaa6ee808' AND ch='158b7eecc86418bd4e7319fd0c00f9435152282f20a34b1a8e95517803667bb6' THEN RETURN;END IF;
 IF nh<>'3b281c1cfdc2ed280b34f35ea5d44255d49ee3444ba59028ce42d8b679032752' OR ch<>'653eb0c45822d1b0a05cc5a887aa2d4ac0d2211d9358b56727a918412f73c463' THEN RAISE EXCEPTION 'EXACT_BUSINESS_EFFECT_WAKE_BASELINE_CHANGED';END IF;
 n:=pg_catalog.replace(n,$patch_effect$   OR (a.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' AND a.runtime_scope->>'candidate_ci_only'='true'))$patch_effect$,$patch_effect$   OR (a.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' AND a.runtime_scope->>'candidate_ci_only'='true')
   OR (a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
    AND pg_catalog.to_regprocedure('reality_internal.read_exact_business_effect_wake_scope_v1(uuid)') IS NOT NULL))$patch_effect$);
 n:=pg_catalog.replace(n,$patch_effect$  IF recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' THEN$patch_effect$,$patch_effect$  IF recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
   PERFORM reality_internal.stage_exact_business_effect_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' THEN$patch_effect$);
 n:=pg_catalog.replace(n,$patch_effect$    OR (recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$patch_effect$,$patch_effect$    OR (recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.parent_continuation_stage IS NULL
     AND ev.ledger_return_condition_sha256 IS NULL
     AND reality_internal.read_exact_business_effect_wake_scope_v1(recovery_release.claim_id) @>
      pg_catalog.jsonb_build_object('event_id',ev.event_id,'owner_id',ev.owner_id,'shift_id',ev.shift_id,
       'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256))
    OR (recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$patch_effect$);
 c:=pg_catalog.replace(c,$patch_effect$ IF p_kind='SOURCE_ADMISSION' THEN$patch_effect$,$patch_effect$ -- An exact-effect release cannot consume a different event, even one carrying a valid nonce.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.release_sha=p_release_sha
   AND a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
   AND a.state='CLAIMED_ONCE' AND (p_kind IS DISTINCT FROM 'RESUME'
    OR a.runtime_scope->>'business_effect_event_id' IS DISTINCT FROM p_event_id::text))
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='SOURCE_ADMISSION' THEN$patch_effect$);
 c:=pg_catalog.replace(c,$patch_effect$ ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$patch_effect$,$patch_effect$ ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.event_id=p_event_id AND e.signal_next_action='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH') THEN
  IF p_kind='RESUME' THEN
   SELECT e.* INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
     AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
   WHERE e.event_id=p_event_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id
    AND e.state='SHADOW_PENDING' AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
    AND e.signal_next_action='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
    AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
    AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
    AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
    AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
     e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
   FOR UPDATE OF e,l;
   IF FOUND THEN
    evidence:=reality_internal.read_exact_business_effect_wake_scope_v1(claimed_event.release_continuation_claim_id);
    IF coalesce(evidence @> pg_catalog.jsonb_build_object('event_id',p_event_id,'owner_id',p_owner_id,
     'shift_id',p_shift_id,'plan_fingerprint',p_plan_fingerprint,'release_sha',p_release_sha,
     'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
     'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision,
     'previous_receipt_sha256',claimed_event.previous_receipt_sha256,'source_receipt_sha256',claimed_event.source_receipt_sha256,
     'execution_authorized',false),false) THEN
     UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker_run_id
      WHERE event_id=p_event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id IS NULL;
     GET DIAGNOSTICS n=ROW_COUNT;
    END IF;
   END IF;
  END IF;
 ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$patch_effect$);
 EXECUTE n;EXECUTE c;
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT nh
 FROM pg_catalog.pg_proc WHERE oid='reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure;
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT ch
 FROM pg_catalog.pg_proc WHERE oid='public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure;
 IF nh<>'64d653d67c644e31aa8a167a2e59dcaa03e3cbe26b736957692f9a0eaa6ee808' OR ch<>'158b7eecc86418bd4e7319fd0c00f9435152282f20a34b1a8e95517803667bb6' THEN RAISE EXCEPTION 'EXACT_BUSINESS_EFFECT_WAKE_WIRING_INCOMPLETE';END IF;
END $wiring$;
