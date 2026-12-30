-- Add the exact maintenance-target lane to the established signed wake.
DO $wiring$
DECLARE n text:=pg_catalog.pg_get_functiondef('reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure);
 c text:=pg_catalog.pg_get_functiondef('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure);
 nh text;ch text;
BEGIN
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT nh
 FROM pg_catalog.pg_proc WHERE oid='reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure AND prosecdef;
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT ch
 FROM pg_catalog.pg_proc WHERE oid='public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure AND NOT prosecdef;
 IF nh='01c72ddc3a2931c04f36a506d765e467916f19e49313d5d3267c1fdd1673a89f' AND ch='a6201a58d4d8b421d6d29af38cb63c9700bc7f56b4a8447511cb78d186104d69' THEN RETURN;END IF;
 IF nh<>'4f46deb10035bd7c73c4d1a418a64a0728b74bfea3b49a0eb18f430e7fedfd6e' OR ch<>'b3e359251b9eabdbe84394815c35ebbb64f188839d3c7096ad6205424921bcb8' THEN RAISE EXCEPTION 'EXACT_MAINTENANCE_TARGET_WAKE_BASELINE_CHANGED';END IF;
 n:=pg_catalog.replace(n,$target_patch$ WHERE a.capability_key IN ('PREPARE_EXACT_SAME_ORIGINAL_RECOVERY','GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE','INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY') AND a.state='CLAIMED_ONCE'$target_patch$,$target_patch$ WHERE (a.capability_key IN ('PREPARE_EXACT_SAME_ORIGINAL_RECOVERY','GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE','INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY')
   OR (a.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW' AND a.runtime_scope->>'maintenance_target_review_only'='true'))
  AND a.state='CLAIMED_ONCE'$target_patch$);
 n:=pg_catalog.replace(n,$target_patch$  IF recovery_release.capability_key='INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY' THEN$target_patch$,$target_patch$  IF recovery_release.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW' THEN
   PERFORM reality_internal.stage_exact_maintenance_target_review_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY' THEN$target_patch$);
 n:=pg_catalog.replace(n,$target_patch$    OR (recovery_release.capability_key='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE' AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$target_patch$,$target_patch$    OR (recovery_release.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'
     AND ev.signal_kind='MAINTENANCE_INSTALL_TARGET_REVIEW'
     AND ev.source_receipt_sha256=recovery_release.runtime_scope->'exact_target_review_artifact'->>'artifact_receipt_sha256'
     AND ev.previous_receipt_sha256=recovery_release.runtime_scope->'exact_target_review_artifact'->>'case_ci_receipt_sha256'
     AND reality_internal.read_exact_maintenance_target_review_release_v1(recovery_release.claim_id) IS NOT NULL)
    OR (recovery_release.capability_key='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE' AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'$target_patch$);
 c:=pg_catalog.replace(c,$target_patch$  ELSIF claimed_event.signal_kind='PREPARED_CI_ASSERTION_REVIEW' THEN$target_patch$,$target_patch$  ELSIF claimed_event.signal_kind='MAINTENANCE_INSTALL_TARGET_REVIEW' THEN
   evidence:=reality_internal.read_exact_maintenance_target_review_release_v1(claimed_event.release_continuation_claim_id);
   IF claimed_event.signal_next_action<>'PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'
    OR NOT coalesce(evidence @> pg_catalog.jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,
     'plan_fingerprint',p_plan_fingerprint,'release_sha',p_release_sha,'original_work_id',claimed_event.original_work_id,
     'source_ref',claimed_event.source_ref,'continuity_head_sha256',claimed_event.continuity_head_sha256,
     'continuity_revision',claimed_event.continuity_revision),false)
    OR evidence->>'artifact_worker_run_id'=p_worker_run_id::text OR evidence->>'target_review_receipt_sha256' IS NOT NULL
    OR evidence->'exact_target_review_artifact'->>'artifact_receipt_sha256' IS DISTINCT FROM claimed_event.source_receipt_sha256
    OR evidence->'exact_target_review_artifact'->>'case_ci_receipt_sha256' IS DISTINCT FROM claimed_event.previous_receipt_sha256
   THEN RAISE EXCEPTION 'EXACT_MAINTENANCE_TARGET_REVIEW_WAKE_UNVERIFIED';END IF;
   ledger_context:=pg_catalog.jsonb_build_object('exact_maintenance_target_review_scope',pg_catalog.jsonb_build_object(
    'event_id',p_event_id,'lease_id',p_lease_id,'worker_run_id',p_worker_run_id,'original_work_id',claimed_event.original_work_id,
    'release_sha',p_release_sha,'exact_target_review_artifact',evidence->'exact_target_review_artifact'));
  ELSIF claimed_event.signal_kind='PREPARED_CI_ASSERTION_REVIEW' THEN$target_patch$);
 EXECUTE n;
 EXECUTE c;
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT nh
 FROM pg_catalog.pg_proc WHERE oid='reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure;
 SELECT pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(prosrc,'UTF8')),'hex') INTO STRICT ch
 FROM pg_catalog.pg_proc WHERE oid='public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure;
 IF nh<>'01c72ddc3a2931c04f36a506d765e467916f19e49313d5d3267c1fdd1673a89f' OR ch<>'a6201a58d4d8b421d6d29af38cb63c9700bc7f56b4a8447511cb78d186104d69' THEN RAISE EXCEPTION 'EXACT_MAINTENANCE_TARGET_WAKE_WIRING_INCOMPLETE';END IF;
END $wiring$;
