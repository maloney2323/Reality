-- Extend the exact same notifier and claim that serve other signed lanes.
-- The previously qualified gate and all older wake branches stay in place.
DO $wiring$
DECLARE
 n text:=pg_catalog.pg_get_functiondef('reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure);
 c text:=pg_catalog.pg_get_functiondef('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure);
 h text:=pg_catalog.pg_get_functiondef('reality_internal.on_final_loop_governed_wake_v1()'::regprocedure);
 action constant text:='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY';
 installed boolean;
 nh text; ch text;
BEGIN
 installed:=pg_catalog.strpos(n,action)>0;
 IF installed THEN
  IF pg_catalog.strpos(c,action)=0 OR pg_catalog.strpos(h,action)=0 THEN
   RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_PARTIAL_INSTALL';
  END IF;
  h:=pg_catalog.replace(h,$x$
   IF NEW.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY' THEN
    IF NEW.state='CLAIMED_ONCE' AND NEW.provider_alias_observed_at IS DISTINCT FROM OLD.provider_alias_observed_at THEN
     PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    END IF;
    RETURN NEW;
   END IF;
   IF NEW.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;$x$,$x$   IF NEW.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;$x$);
  h:=pg_catalog.replace(h,$x$
  IF NEW.signal_next_action='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY' THEN RETURN NEW;END IF;
  IF NEW.signal_next_action='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN RETURN NEW;END IF;$x$,$x$  IF NEW.signal_next_action='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN RETURN NEW;END IF;$x$);
  c:=pg_catalog.replace(c,$x$ ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.event_id=p_event_id AND e.signal_next_action='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY') THEN
  IF p_kind='RESUME' THEN
   SELECT e.* INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
     AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
   WHERE e.event_id=p_event_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id
    AND e.state='SHADOW_PENDING' AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
    AND e.signal_next_action='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
    AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
    AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
    AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
    AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
     e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
   FOR UPDATE OF e,l;
   IF FOUND THEN
    evidence:=reality_internal.read_exact_scheduled_evidence_wake_scope_v1(claimed_event.release_continuation_claim_id);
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
 ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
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
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$x$,$x$ ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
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
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$x$);
  c:=pg_catalog.replace(c,$x$ -- An exact scheduled-evidence release cannot consume a different event, even one carrying a valid nonce.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.release_sha=p_release_sha
   AND a.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
   AND a.state='CLAIMED_ONCE' AND (p_kind IS DISTINCT FROM 'RESUME'
    OR a.runtime_scope->>'scheduled_evidence_event_id' IS DISTINCT FROM p_event_id::text))
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 -- An exact-effect release cannot consume a different event, even one carrying a valid nonce.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.release_sha=p_release_sha
   AND a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
   AND a.state='CLAIMED_ONCE' AND (p_kind IS DISTINCT FROM 'RESUME'
    OR a.runtime_scope->>'business_effect_event_id' IS DISTINCT FROM p_event_id::text))
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='SOURCE_ADMISSION' THEN$x$,$x$ -- An exact-effect release cannot consume a different event, even one carrying a valid nonce.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.release_sha=p_release_sha
   AND a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
   AND a.state='CLAIMED_ONCE' AND (p_kind IS DISTINCT FROM 'RESUME'
    OR a.runtime_scope->>'business_effect_event_id' IS DISTINCT FROM p_event_id::text))
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='SOURCE_ADMISSION' THEN$x$);
  n:=pg_catalog.replace(n,$x$    OR (recovery_release.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.parent_continuation_stage IS NULL
     AND ev.ledger_return_condition_sha256 IS NULL
     AND reality_internal.read_exact_scheduled_evidence_wake_scope_v1(recovery_release.claim_id) @>
      pg_catalog.jsonb_build_object('event_id',ev.event_id,'owner_id',ev.owner_id,'shift_id',ev.shift_id,
       'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256))
    OR (recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.parent_continuation_stage IS NULL
     AND ev.ledger_return_condition_sha256 IS NULL
     AND reality_internal.read_exact_business_effect_wake_scope_v1(recovery_release.claim_id) @>
      pg_catalog.jsonb_build_object('event_id',ev.event_id,'owner_id',ev.owner_id,'shift_id',ev.shift_id,
       'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256))
    OR (recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$x$,$x$    OR (recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.parent_continuation_stage IS NULL
     AND ev.ledger_return_condition_sha256 IS NULL
     AND reality_internal.read_exact_business_effect_wake_scope_v1(recovery_release.claim_id) @>
      pg_catalog.jsonb_build_object('event_id',ev.event_id,'owner_id',ev.owner_id,'shift_id',ev.shift_id,
       'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256))
    OR (recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$x$);
  n:=pg_catalog.replace(n,$x$  IF recovery_release.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY' THEN
   PERFORM reality_internal.stage_exact_scheduled_evidence_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
   PERFORM reality_internal.stage_exact_business_effect_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' THEN$x$,$x$  IF recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
   PERFORM reality_internal.stage_exact_business_effect_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' THEN$x$);
  n:=pg_catalog.replace(n,$x$   OR (a.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' AND a.runtime_scope->>'candidate_ci_only'='true')
   OR (a.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
    AND pg_catalog.to_regprocedure('reality_internal.read_exact_scheduled_evidence_wake_scope_v1(uuid)') IS NOT NULL)
   OR (a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
    AND pg_catalog.to_regprocedure('reality_internal.read_exact_business_effect_wake_scope_v1(uuid)') IS NOT NULL))$x$,$x$   OR (a.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' AND a.runtime_scope->>'candidate_ci_only'='true')
   OR (a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
    AND pg_catalog.to_regprocedure('reality_internal.read_exact_business_effect_wake_scope_v1(uuid)') IS NOT NULL))$x$);
 ELSE
  IF pg_catalog.strpos(c,action)>0 OR pg_catalog.strpos(h,action)>0 THEN
   RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_PARTIAL_INSTALL';END IF;
 END IF;
 nh:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.split_part(n,'$function$',2),'UTF8')),'hex');
 ch:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.split_part(c,'$function$',2),'UTF8')),'hex');
 IF nh IS DISTINCT FROM '64d653d67c644e31aa8a167a2e59dcaa03e3cbe26b736957692f9a0eaa6ee808'
 OR ch IS DISTINCT FROM '158b7eecc86418bd4e7319fd0c00f9435152282f20a34b1a8e95517803667bb6'
 THEN RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_BASELINE_CHANGED';END IF;
 IF (pg_catalog.length(n)-pg_catalog.length(pg_catalog.replace(n,$x$   OR (a.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' AND a.runtime_scope->>'candidate_ci_only'='true')
   OR (a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
    AND pg_catalog.to_regprocedure('reality_internal.read_exact_business_effect_wake_scope_v1(uuid)') IS NOT NULL))$x$,'')))/pg_catalog.length($x$   OR (a.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' AND a.runtime_scope->>'candidate_ci_only'='true')
   OR (a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
    AND pg_catalog.to_regprocedure('reality_internal.read_exact_business_effect_wake_scope_v1(uuid)') IS NOT NULL))$x$)<>1
 THEN RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_ANCHOR_CHANGED';END IF;
 n:=pg_catalog.replace(n,$x$   OR (a.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' AND a.runtime_scope->>'candidate_ci_only'='true')
   OR (a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
    AND pg_catalog.to_regprocedure('reality_internal.read_exact_business_effect_wake_scope_v1(uuid)') IS NOT NULL))$x$,$x$   OR (a.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' AND a.runtime_scope->>'candidate_ci_only'='true')
   OR (a.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
    AND pg_catalog.to_regprocedure('reality_internal.read_exact_scheduled_evidence_wake_scope_v1(uuid)') IS NOT NULL)
   OR (a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
    AND pg_catalog.to_regprocedure('reality_internal.read_exact_business_effect_wake_scope_v1(uuid)') IS NOT NULL))$x$);
 IF (pg_catalog.length(n)-pg_catalog.length(pg_catalog.replace(n,$x$  IF recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
   PERFORM reality_internal.stage_exact_business_effect_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' THEN$x$,'')))/pg_catalog.length($x$  IF recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
   PERFORM reality_internal.stage_exact_business_effect_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' THEN$x$)<>1
 THEN RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_ANCHOR_CHANGED';END IF;
 n:=pg_catalog.replace(n,$x$  IF recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
   PERFORM reality_internal.stage_exact_business_effect_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' THEN$x$,$x$  IF recovery_release.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY' THEN
   PERFORM reality_internal.stage_exact_scheduled_evidence_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
   PERFORM reality_internal.stage_exact_business_effect_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' THEN$x$);
 IF (pg_catalog.length(n)-pg_catalog.length(pg_catalog.replace(n,$x$    OR (recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.parent_continuation_stage IS NULL
     AND ev.ledger_return_condition_sha256 IS NULL
     AND reality_internal.read_exact_business_effect_wake_scope_v1(recovery_release.claim_id) @>
      pg_catalog.jsonb_build_object('event_id',ev.event_id,'owner_id',ev.owner_id,'shift_id',ev.shift_id,
       'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256))
    OR (recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$x$,'')))/pg_catalog.length($x$    OR (recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.parent_continuation_stage IS NULL
     AND ev.ledger_return_condition_sha256 IS NULL
     AND reality_internal.read_exact_business_effect_wake_scope_v1(recovery_release.claim_id) @>
      pg_catalog.jsonb_build_object('event_id',ev.event_id,'owner_id',ev.owner_id,'shift_id',ev.shift_id,
       'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256))
    OR (recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$x$)<>1
 THEN RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_ANCHOR_CHANGED';END IF;
 n:=pg_catalog.replace(n,$x$    OR (recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.parent_continuation_stage IS NULL
     AND ev.ledger_return_condition_sha256 IS NULL
     AND reality_internal.read_exact_business_effect_wake_scope_v1(recovery_release.claim_id) @>
      pg_catalog.jsonb_build_object('event_id',ev.event_id,'owner_id',ev.owner_id,'shift_id',ev.shift_id,
       'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256))
    OR (recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$x$,$x$    OR (recovery_release.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.parent_continuation_stage IS NULL
     AND ev.ledger_return_condition_sha256 IS NULL
     AND reality_internal.read_exact_scheduled_evidence_wake_scope_v1(recovery_release.claim_id) @>
      pg_catalog.jsonb_build_object('event_id',ev.event_id,'owner_id',ev.owner_id,'shift_id',ev.shift_id,
       'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256))
    OR (recovery_release.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.parent_continuation_stage IS NULL
     AND ev.ledger_return_condition_sha256 IS NULL
     AND reality_internal.read_exact_business_effect_wake_scope_v1(recovery_release.claim_id) @>
      pg_catalog.jsonb_build_object('event_id',ev.event_id,'owner_id',ev.owner_id,'shift_id',ev.shift_id,
       'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'continuity_head_sha256',ev.continuity_head_sha256,
       'continuity_revision',ev.continuity_revision,'previous_receipt_sha256',ev.previous_receipt_sha256,
       'source_receipt_sha256',ev.source_receipt_sha256))
    OR (recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$x$);
 IF (pg_catalog.length(c)-pg_catalog.length(pg_catalog.replace(c,$x$ -- An exact-effect release cannot consume a different event, even one carrying a valid nonce.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.release_sha=p_release_sha
   AND a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
   AND a.state='CLAIMED_ONCE' AND (p_kind IS DISTINCT FROM 'RESUME'
    OR a.runtime_scope->>'business_effect_event_id' IS DISTINCT FROM p_event_id::text))
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='SOURCE_ADMISSION' THEN$x$,'')))/pg_catalog.length($x$ -- An exact-effect release cannot consume a different event, even one carrying a valid nonce.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.release_sha=p_release_sha
   AND a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
   AND a.state='CLAIMED_ONCE' AND (p_kind IS DISTINCT FROM 'RESUME'
    OR a.runtime_scope->>'business_effect_event_id' IS DISTINCT FROM p_event_id::text))
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='SOURCE_ADMISSION' THEN$x$)<>1
 THEN RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_ANCHOR_CHANGED';END IF;
 c:=pg_catalog.replace(c,$x$ -- An exact-effect release cannot consume a different event, even one carrying a valid nonce.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.release_sha=p_release_sha
   AND a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
   AND a.state='CLAIMED_ONCE' AND (p_kind IS DISTINCT FROM 'RESUME'
    OR a.runtime_scope->>'business_effect_event_id' IS DISTINCT FROM p_event_id::text))
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='SOURCE_ADMISSION' THEN$x$,$x$ -- An exact scheduled-evidence release cannot consume a different event, even one carrying a valid nonce.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.release_sha=p_release_sha
   AND a.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
   AND a.state='CLAIMED_ONCE' AND (p_kind IS DISTINCT FROM 'RESUME'
    OR a.runtime_scope->>'scheduled_evidence_event_id' IS DISTINCT FROM p_event_id::text))
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 -- An exact-effect release cannot consume a different event, even one carrying a valid nonce.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.release_sha=p_release_sha
   AND a.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
   AND a.state='CLAIMED_ONCE' AND (p_kind IS DISTINCT FROM 'RESUME'
    OR a.runtime_scope->>'business_effect_event_id' IS DISTINCT FROM p_event_id::text))
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='SOURCE_ADMISSION' THEN$x$);
 IF (pg_catalog.length(c)-pg_catalog.length(pg_catalog.replace(c,$x$ ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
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
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$x$,'')))/pg_catalog.length($x$ ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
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
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$x$)<>1
 THEN RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_ANCHOR_CHANGED';END IF;
 c:=pg_catalog.replace(c,$x$ ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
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
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$x$,$x$ ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.event_id=p_event_id AND e.signal_next_action='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY') THEN
  IF p_kind='RESUME' THEN
   SELECT e.* INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
     AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
   WHERE e.event_id=p_event_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id
    AND e.state='SHADOW_PENDING' AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
    AND e.signal_next_action='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
    AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
    AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
    AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
    AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
     e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
   FOR UPDATE OF e,l;
   IF FOUND THEN
    evidence:=reality_internal.read_exact_scheduled_evidence_wake_scope_v1(claimed_event.release_continuation_claim_id);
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
 ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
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
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$x$);
 IF (pg_catalog.length(h)-pg_catalog.length(pg_catalog.replace(h,$x$  IF NEW.signal_next_action='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN RETURN NEW;END IF;$x$,'')))/pg_catalog.length($x$  IF NEW.signal_next_action='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN RETURN NEW;END IF;$x$)<>1
 THEN RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_ANCHOR_CHANGED';END IF;
 h:=pg_catalog.replace(h,$x$  IF NEW.signal_next_action='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN RETURN NEW;END IF;$x$,$x$
  IF NEW.signal_next_action='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY' THEN RETURN NEW;END IF;
  IF NEW.signal_next_action='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN RETURN NEW;END IF;$x$);
 IF (pg_catalog.length(h)-pg_catalog.length(pg_catalog.replace(h,$x$   IF NEW.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;$x$,'')))/pg_catalog.length($x$   IF NEW.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;$x$)<>1
 THEN RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_ANCHOR_CHANGED';END IF;
 h:=pg_catalog.replace(h,$x$   IF NEW.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;$x$,$x$
   IF NEW.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY' THEN
    IF NEW.state='CLAIMED_ONCE' AND NEW.provider_alias_observed_at IS DISTINCT FROM OLD.provider_alias_observed_at THEN
     PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    END IF;
    RETURN NEW;
   END IF;
   IF NEW.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;$x$);
 IF installed THEN
  IF n IS DISTINCT FROM pg_catalog.pg_get_functiondef('reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure)
   OR c IS DISTINCT FROM pg_catalog.pg_get_functiondef('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure)
   OR h IS DISTINCT FROM pg_catalog.pg_get_functiondef('reality_internal.on_final_loop_governed_wake_v1()'::regprocedure)
  THEN RAISE EXCEPTION 'EXACT_SCHEDULED_EVIDENCE_CANONICAL_INSTALL_DRIFT';END IF;
  RETURN;
 END IF;
 EXECUTE n;EXECUTE c;EXECUTE h;
END $wiring$;
