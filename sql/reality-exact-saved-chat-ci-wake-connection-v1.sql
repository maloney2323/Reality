-- Continue on the existing canonical notifier/claim pair. Pin the exact
-- compiled baseline and verify the resulting bodies; never patch drifted SQL.
DO $wiring$
DECLARE n text:=pg_catalog.pg_get_functiondef('reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure);
 c text:=pg_catalog.pg_get_functiondef('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure);
 nh text;ch text;
BEGIN
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT nh
 FROM pg_catalog.pg_proc WHERE oid='reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure AND prosecdef;
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT ch
 FROM pg_catalog.pg_proc WHERE oid='public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure AND NOT prosecdef;
 IF nh='3b281c1cfdc2ed280b34f35ea5d44255d49ee3444ba59028ce42d8b679032752' AND ch='653eb0c45822d1b0a05cc5a887aa2d4ac0d2211d9358b56727a918412f73c463' THEN RETURN;END IF;
 IF nh<>'01c72ddc3a2931c04f36a506d765e467916f19e49313d5d3267c1fdd1673a89f' OR ch<>'a6201a58d4d8b421d6d29af38cb63c9700bc7f56b4a8447511cb78d186104d69'
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_CI_WAKE_BASELINE_CHANGED';END IF;
 n:=pg_catalog.replace(n,$chat_ci_patch$   OR (a.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW' AND a.runtime_scope->>'maintenance_target_review_only'='true'))$chat_ci_patch$,$chat_ci_patch$   OR (a.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW' AND a.runtime_scope->>'maintenance_target_review_only'='true')
   OR (a.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' AND a.runtime_scope->>'candidate_ci_only'='true'))$chat_ci_patch$);
 n:=pg_catalog.replace(n,$chat_ci_patch$  IF recovery_release.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW' THEN$chat_ci_patch$,$chat_ci_patch$  IF recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI' THEN
   PERFORM reality_internal.stage_exact_saved_chat_ci_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW' THEN$chat_ci_patch$);
 n:=pg_catalog.replace(n,$chat_ci_patch$    OR (recovery_release.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'
     AND ev.signal_kind='MAINTENANCE_INSTALL_TARGET_REVIEW'$chat_ci_patch$,$chat_ci_patch$    OR (recovery_release.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'
     AND ev.source_receipt_sha256='sha256:'||(recovery_release.runtime_scope->>'message_sha256')
     AND ev.previous_receipt_sha256=recovery_release.approval_receipt_sha256
     AND ev.original_work_id=recovery_release.runtime_scope->>'original_work_id'
     AND ev.source_ref=recovery_release.runtime_scope->>'source_ref'
     AND ev.continuity_head_sha256=recovery_release.runtime_scope->>'continuity_head_sha256'
     AND ev.continuity_revision::text=recovery_release.runtime_scope->>'continuity_revision'
     AND reality_internal.read_exact_saved_chat_ci_release_v1(recovery_release.claim_id) IS NOT NULL)
    OR (recovery_release.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'
     AND ev.signal_kind='MAINTENANCE_INSTALL_TARGET_REVIEW'$chat_ci_patch$);
 c:=pg_catalog.replace(c,$chat_ci_patch$ ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$chat_ci_patch$,$chat_ci_patch$ ELSIF p_kind='RESUME' AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.event_id=p_event_id AND e.signal_next_action='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI') THEN
  SELECT e.* INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
    AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
  WHERE e.event_id=p_event_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id
   AND e.state='SHADOW_PENDING' AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
   AND e.signal_next_action='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
   AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
   AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
   AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
   AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
    e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
  FOR UPDATE OF e,l;
  IF FOUND THEN
   evidence:=reality_internal.read_exact_saved_chat_ci_release_v1(claimed_event.release_continuation_claim_id);
   IF coalesce(evidence @> pg_catalog.jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,
    'plan_fingerprint',p_plan_fingerprint,'release_sha',p_release_sha,'original_work_id',claimed_event.original_work_id,
    'source_ref',claimed_event.source_ref,'continuity_head_sha256',claimed_event.continuity_head_sha256,
    'continuity_revision',claimed_event.continuity_revision,'source_receipt_sha256',claimed_event.source_receipt_sha256,
    'previous_receipt_sha256',claimed_event.previous_receipt_sha256),false)
    AND evidence->>'publisher_worker_run_id'<>p_worker_run_id::text THEN
     UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker_run_id
      WHERE event_id=p_event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id IS NULL;
     GET DIAGNOSTICS n=ROW_COUNT;
     IF n=1 THEN ledger_context:=pg_catalog.jsonb_build_object('original_work_id',claimed_event.original_work_id,
      'source_ref',claimed_event.source_ref,'exact_saved_chat_candidate_ci_only',true,'replay_authorized',false);END IF;
   END IF;
  END IF;
 ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id$chat_ci_patch$);
 EXECUTE n;EXECUTE c;
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT nh
 FROM pg_catalog.pg_proc WHERE oid='reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure;
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT ch
 FROM pg_catalog.pg_proc WHERE oid='public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure;
 IF nh<>'3b281c1cfdc2ed280b34f35ea5d44255d49ee3444ba59028ce42d8b679032752' OR ch<>'653eb0c45822d1b0a05cc5a887aa2d4ac0d2211d9358b56727a918412f73c463' THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_CI_WAKE_WIRING_INCOMPLETE';END IF;
END $wiring$;
