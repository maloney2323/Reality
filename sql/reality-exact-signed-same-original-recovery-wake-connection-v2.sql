-- Patch the audited benchmark functions without copying unrelated routing.
DO $wiring$
DECLARE n text:=pg_catalog.pg_get_functiondef('reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure);
 c text:=pg_catalog.pg_get_functiondef('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure);
 n_body text;
 c_body text;
BEGIN
 -- Compare native function bodies rather than PostgreSQL's pretty-printed
 -- signatures. Only this qualified base or the exact already-wired pair is valid.
 SELECT prosrc INTO STRICT n_body FROM pg_catalog.pg_proc
 WHERE oid='reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure
  AND prosecdef AND prorettype='pg_catalog.int8'::regtype
  AND EXISTS(SELECT 1 FROM pg_catalog.pg_options_to_table(proconfig) cfg
   WHERE cfg.option_name='search_path' AND cfg.option_value IN ('','""'));
 SELECT prosrc INTO STRICT c_body FROM pg_catalog.pg_proc
 WHERE oid='public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure
  AND NOT prosecdef AND prorettype='pg_catalog.jsonb'::regtype
  AND EXISTS(SELECT 1 FROM pg_catalog.pg_options_to_table(proconfig) cfg
   WHERE cfg.option_name='search_path' AND cfg.option_value IN ('','""'));
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(n_body,'UTF8')),'hex')='7267b737a380b4daf05e0e5b8f10ef1cf60a974c9412c3d5dd84e3c37ba0baef'
  AND pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(c_body,'UTF8')),'hex')='8dbf7e711e3105bc2e13d9981c3f4722e695f5a63b700ed66be7404470478b0e' THEN RETURN;END IF;
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(n_body,'UTF8')),'hex')<>'aa34324bcd198785b86218446c1e18bc956e2504323fa9fc2bffe7e050dc2b7a'
  OR pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(c_body,'UTF8')),'hex')<>'edc25c0c84679cf07ada525ec1d709c174264957ea01e1700a5a21ac023ea067'
 THEN RAISE EXCEPTION 'EXACT_RECOVERY_WAKE_BASELINE_CHANGED';END IF;
 n:=pg_catalog.replace(n,'DECLARE w record;', 'DECLARE recovery_release record; w record;');
 n:=pg_catalog.replace(n,$patch_text$ SELECT a.* INTO diagnostic FROM reality_internal.governed_worker_release_approvals_v1 a$patch_text$,$patch_text$ -- Reuse this notifier, nonce, alias, and network fence for exact recovery.
 SELECT a.* INTO recovery_release FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.capability_key IN ('PREPARE_EXACT_SAME_ORIGINAL_RECOVERY','GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE','INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY') AND a.state='CLAIMED_ONCE'
  AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.claim_id<>a.claim_id
   AND newer.provider_alias_observed_at>=a.provider_alias_observed_at);
 IF FOUND THEN
  IF p_shift_id IS NOT NULL AND p_shift_id<>recovery_release.shift_id THEN RETURN NULL;END IF;
  SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
  WHERE x.owner_id=recovery_release.owner_id AND x.shift_id=recovery_release.shift_id
   AND x.state='ACTIVE' AND x.plan_fingerprint=recovery_release.runtime_scope->>'plan_fingerprint'
  FOR UPDATE OF x SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  IF recovery_release.capability_key='INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY' THEN
   IF pg_catalog.to_regprocedure('reality_internal.stage_exact_prepared_ci_assertion_review_wake_v1(uuid)') IS NULL
   THEN RETURN NULL;END IF;
   PERFORM reality_internal.stage_exact_prepared_ci_assertion_review_wake_v1(recovery_release.claim_id);
  ELSIF recovery_release.capability_key='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE' THEN
   PERFORM reality_internal.stage_exact_signed_maintenance_candidate_wake_v1(recovery_release.claim_id);
  ELSE
   PERFORM reality_internal.stage_exact_same_original_recovery_wake_v2(recovery_release.claim_id);
  END IF;
  SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
  WHERE ev.owner_id=w.owner_id AND ev.shift_id=w.shift_id AND ev.release_continuation_claim_id=recovery_release.claim_id
   AND ev.signal_next_action=recovery_release.capability_key AND ev.state='SHADOW_PENDING'
   AND ((recovery_release.capability_key='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY' AND ev.signal_kind='VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE'
     AND ev.source_receipt_sha256=recovery_release.runtime_scope->>'failed_recovery_evidence_sha256')
    OR (recovery_release.capability_key='INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY' AND ev.signal_kind='PREPARED_CI_ASSERTION_REVIEW'
     AND ev.source_receipt_sha256=recovery_release.runtime_scope->>'independent_review_receipt_sha256'
     AND ev.previous_receipt_sha256=recovery_release.runtime_scope->>'preparation_receipt_sha256')
    OR (recovery_release.capability_key='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE' AND ev.signal_kind='QUALIFIER_PROOF_CHANGED'
     AND ev.source_receipt_sha256=recovery_release.runtime_scope->>'independent_review_receipt_sha256'))
   AND ev.governed_wake_requested_at IS NOT NULL AND ev.governed_wake_worker_run_id IS NULL
   AND ev.governed_wake_request_id IS NULL FOR UPDATE OF ev SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  target:='https://'||recovery_release.scheduled_alias||'/api/reality/governed-employee-shift-worker';
  approved_sha:=recovery_release.release_sha;
  is_start:=false;
 ELSE
 SELECT a.* INTO diagnostic FROM reality_internal.governed_worker_release_approvals_v1 a$patch_text$);
 n:=pg_catalog.replace(n,$patch_text$ END IF; -- end diagnostic vs existing release selection$patch_text$,$patch_text$ END IF; -- end diagnostic vs existing release selection
 END IF; -- end exact recovery vs existing release selection$patch_text$);
 c:=pg_catalog.replace(c,$patch_text$  ELSIF claimed_event.ledger_return_condition_sha256 IS NOT NULL THEN$patch_text$,$patch_text$  ELSIF claimed_event.signal_kind='VERIFIED_EXACT_SAME_ORIGINAL_CI_FAILURE' THEN
   SELECT a.runtime_scope INTO STRICT evidence FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.claim_id=claimed_event.release_continuation_claim_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY' AND a.release_sha=p_release_sha
    AND a.owner_id=claimed_event.owner_id AND a.shift_id=claimed_event.shift_id
    AND a.approval_receipt_sha256=claimed_event.previous_receipt_sha256
    AND a.runtime_scope @> pg_catalog.jsonb_build_object('same_original_recovery_v2',true,
     'failed_recovery_evidence_sha256',claimed_event.source_receipt_sha256,
     'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
     'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision);
   IF claimed_event.signal_next_action<>'PREPARE_EXACT_SAME_ORIGINAL_RECOVERY' THEN
    RAISE EXCEPTION 'EXACT_SAME_ORIGINAL_RECOVERY_WAKE_ACTION_MISMATCH';END IF;
   ledger_context:=pg_catalog.jsonb_build_object('exact_recovery_scope',pg_catalog.jsonb_build_object(
    'event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
    'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',claimed_event.original_work_id,
    'source_ref',claimed_event.source_ref,'source_proof_sha256',evidence->>'source_proof_sha256',
    'continuity_root_id',evidence->>'continuity_root_id','continuity_head_sha256',claimed_event.continuity_head_sha256,
    'continuity_revision',claimed_event.continuity_revision,'failed_recovery_evidence_sha256',claimed_event.source_receipt_sha256));
  ELSIF claimed_event.signal_kind='PREPARED_CI_ASSERTION_REVIEW' THEN
   SELECT a.runtime_scope INTO STRICT evidence FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.claim_id=claimed_event.release_continuation_claim_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key='INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY' AND a.release_sha=p_release_sha
    AND a.expires_at>pg_catalog.clock_timestamp()
    AND a.owner_id=claimed_event.owner_id AND a.shift_id=claimed_event.shift_id
    AND a.provider_alias_observed_at>=a.claimed_at
    AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
    AND a.runtime_scope @> pg_catalog.jsonb_build_object('assertion_review_only',true,
     'independent_review_receipt_sha256',claimed_event.source_receipt_sha256,
     'preparation_receipt_sha256',claimed_event.previous_receipt_sha256,
     'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
     'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision);
   IF claimed_event.signal_next_action<>'INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY'
    OR pg_catalog.jsonb_typeof(evidence->'assertion_review_contract') IS DISTINCT FROM 'object'
   THEN RAISE EXCEPTION 'EXACT_ASSERTION_REVIEW_WAKE_ACTION_MISMATCH';END IF;
   ledger_context:=pg_catalog.jsonb_build_object('exact_prepared_assertion_review_scope',
    pg_catalog.jsonb_build_object('event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
     'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',claimed_event.original_work_id,
     'source_ref',claimed_event.source_ref,'continuity_head_sha256',claimed_event.continuity_head_sha256,
     'continuity_revision',claimed_event.continuity_revision,'continuity_root_id',evidence->'continuity_root_id',
     'approval_request_id',evidence->'approval_request_id','maintenance_id',evidence->'maintenance_id',
     'preparation_receipt_sha256',evidence->'preparation_receipt_sha256','frozen_test_source_sha256',evidence->'frozen_test_source_sha256',
     'reviewed_assertion_sha256',evidence->'reviewed_assertion_sha256','contract',evidence->'assertion_review_contract'));
  ELSIF claimed_event.signal_next_action='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE' THEN
   SELECT a.runtime_scope INTO STRICT evidence FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.claim_id=claimed_event.release_continuation_claim_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key=claimed_event.signal_next_action AND a.release_sha=p_release_sha
    AND a.owner_id=claimed_event.owner_id AND a.shift_id=claimed_event.shift_id
    AND claimed_event.signal_kind='QUALIFIER_PROOF_CHANGED'
    AND a.provider_alias_observed_at>=a.claimed_at
    AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
    AND a.runtime_scope @> pg_catalog.jsonb_build_object(
      'target_environment','CANONICAL_BENCHMARK_PREVIEW','diagnostic_only',false,
      'production_changed',false,'child_execution_enabled',false,'parent_delivery_enabled',false,
      'independent_gateway_ci_verified',true,'independent_qualification_branch_verified',true,
      'owner_id',p_owner_id,'shift_id',p_shift_id,'plan_fingerprint',p_plan_fingerprint,
      'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
      'independent_review_receipt_sha256',claimed_event.source_receipt_sha256,
      'continuity_head_sha256',claimed_event.continuity_head_sha256,
      'continuity_revision',claimed_event.continuity_revision)
    AND a.runtime_scope->>'source_head_sha'~'^[a-f0-9]{40}$'
    AND a.runtime_scope->>'source_epoch_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n
      WHERE n.scheduled_alias=a.scheduled_alias AND n.claim_id<>a.claim_id
       AND n.provider_alias_observed_at>=a.provider_alias_observed_at);
   ledger_context:=pg_catalog.jsonb_build_object('exact_repair_candidate_scope',pg_catalog.jsonb_build_object(
    'event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
    'release_claim_id',claimed_event.release_continuation_claim_id,'release_sha',p_release_sha,
    'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',claimed_event.original_work_id,
    'source_ref',claimed_event.source_ref,'source_head_sha',evidence->>'source_head_sha',
    'source_handoff_sha256',claimed_event.previous_receipt_sha256,
    'source_epoch_receipt_sha256',evidence->>'source_epoch_receipt_sha256',
    'maintenance_id',evidence->>'maintenance_id','continuity_root_id',evidence->>'continuity_root_id',
    'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision,
    'independent_review_receipt_sha256',claimed_event.source_receipt_sha256));
  ELSIF claimed_event.signal_next_action='STAGE_EXACT_SIGNED_CHILD_SOURCE' THEN
   SELECT a.runtime_scope INTO STRICT evidence FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.claim_id=claimed_event.release_continuation_claim_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key=claimed_event.signal_next_action AND a.release_sha=p_release_sha
    AND a.owner_id=claimed_event.owner_id AND a.shift_id=claimed_event.shift_id
    AND a.provider_alias_observed_at>=a.claimed_at
    AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
    AND a.runtime_scope @> pg_catalog.jsonb_build_object(
     'child_source_staging_only',true,'target_environment','CANONICAL_BENCHMARK_PREVIEW',
     'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,
     'child_source_evidence_sha256',claimed_event.source_receipt_sha256,'plan_fingerprint',p_plan_fingerprint,
     'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
     'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision)
    AND a.runtime_scope->>'source_proof_sha256'~'^sha256:[a-f0-9]{64}$'
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n
     WHERE n.scheduled_alias=a.scheduled_alias AND n.claim_id<>a.claim_id
      AND n.provider_alias_observed_at>=a.provider_alias_observed_at);
   ledger_context:=pg_catalog.jsonb_build_object('exact_child_source_staging_scope',pg_catalog.jsonb_build_object(
    'event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
    'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',claimed_event.original_work_id,
    'source_ref',claimed_event.source_ref,'source_proof_sha256',evidence->>'source_proof_sha256',
    'child_source_evidence_sha256',claimed_event.source_receipt_sha256,
    'continuity_root_id',evidence->>'continuity_root_id','continuity_head_sha256',claimed_event.continuity_head_sha256,
    'continuity_revision',claimed_event.continuity_revision));
  ELSIF claimed_event.signal_next_action IN
    ('INSTALL_EXACT_OWNER_APPROVED_ORIGINAL','VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL') THEN
   SELECT a.runtime_scope INTO STRICT evidence FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.claim_id=claimed_event.release_continuation_claim_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key=claimed_event.signal_next_action AND a.release_sha=p_release_sha
    AND a.owner_id=claimed_event.owner_id AND a.shift_id=claimed_event.shift_id
    AND a.provider_alias_observed_at>=a.claimed_at
    AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
    AND a.runtime_scope @> pg_catalog.jsonb_build_object(
     'exact_original_delivery_stage',CASE WHEN claimed_event.signal_next_action='INSTALL_EXACT_OWNER_APPROVED_ORIGINAL' THEN 'INSTALL' ELSE 'SETTLE' END,
     'delivery_evidence_sha256',claimed_event.source_receipt_sha256,
     'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
     'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision);
   ledger_context:=pg_catalog.jsonb_build_object('exact_original_delivery_scope',pg_catalog.jsonb_build_object(
    'stage',evidence->>'exact_original_delivery_stage','event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
    'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',claimed_event.original_work_id,
    'source_ref',claimed_event.source_ref,'continuity_root_id',evidence->>'continuity_root_id',
    'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision));
  ELSIF claimed_event.ledger_return_condition_sha256 IS NOT NULL THEN$patch_text$);
 EXECUTE n;
 EXECUTE c;
 SELECT prosrc INTO STRICT n_body FROM pg_catalog.pg_proc WHERE oid='reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure;
 SELECT prosrc INTO STRICT c_body FROM pg_catalog.pg_proc WHERE oid='public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure;
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(n_body,'UTF8')),'hex')<>'7267b737a380b4daf05e0e5b8f10ef1cf60a974c9412c3d5dd84e3c37ba0baef'
  OR pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(c_body,'UTF8')),'hex')<>'8dbf7e711e3105bc2e13d9981c3f4722e695f5a63b700ed66be7404470478b0e'
 THEN RAISE EXCEPTION 'EXACT_RECOVERY_WAKE_WIRING_INCOMPLETE';END IF;
END $wiring$;
