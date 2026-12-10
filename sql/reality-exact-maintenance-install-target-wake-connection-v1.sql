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
 IF nh='d3ad75c5a54f9f98a655f824823e623b340732d5018410f0e286477858373f7c' AND ch='a97eccefa53596eb80f2e416897a5baf3836449f7fdfebc9877bd2937f7bc7d8' THEN RETURN;END IF;
 IF nh<>'c7e5a59c1a8a2dc086f6459ace30f8ca80074201c35015e03c739a31e5b47db9' OR ch<>'2fc945beb63fefbf9242a8071bffd597ab65f0404355d929423c3e46f7678e9c' THEN RAISE EXCEPTION 'EXACT_MAINTENANCE_TARGET_WAKE_BASELINE_CHANGED';END IF;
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
 IF nh<>'d3ad75c5a54f9f98a655f824823e623b340732d5018410f0e286477858373f7c' OR ch<>'a97eccefa53596eb80f2e416897a5baf3836449f7fdfebc9877bd2937f7bc7d8' THEN RAISE EXCEPTION 'EXACT_MAINTENANCE_TARGET_WAKE_WIRING_INCOMPLETE';END IF;
END $wiring$;
