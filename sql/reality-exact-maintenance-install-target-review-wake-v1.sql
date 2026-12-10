-- Existing governed notifier and signed review role; no scheduler or install authority.
DO $constraints$
DECLARE x record; prior text;
BEGIN
 FOR x IN SELECT * FROM (VALUES
  ('final_loop_resume_conditions_v1','final_loop_resume_conditions_v1_condition_kind_check','condition_kind','next_qualified_action'),
  ('final_loop_resume_events_v1','final_loop_resume_events_v1_signal_kind_check','signal_kind','signal_next_action')
 ) q(tbl,con,col,action_col) LOOP
  SELECT pg_catalog.pg_get_expr(c.conbin,c.conrelid) INTO STRICT prior FROM pg_catalog.pg_constraint c
  WHERE c.conrelid=pg_catalog.to_regclass('reality_internal.'||x.tbl) AND c.conname=x.con AND c.contype='c';
  IF position('MAINTENANCE_INSTALL_TARGET_REVIEW' in prior)=0 THEN
   EXECUTE pg_catalog.format('ALTER TABLE reality_internal.%I DROP CONSTRAINT %I, ADD CONSTRAINT %I CHECK ((%s) OR (%I=%L AND %I=%L))',
    x.tbl,x.con,x.con,prior,x.col,'MAINTENANCE_INSTALL_TARGET_REVIEW',x.action_col,'PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW');
  END IF;
 END LOOP;
END $constraints$;

CREATE OR REPLACE FUNCTION reality_internal.read_exact_maintenance_target_review_release_v1(p_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $review_release$
DECLARE a record; x record; p jsonb; scope jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_claim IS NULL THEN RETURN NULL;END IF;
 SELECT r.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 r
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=r.owner_id AND s.shift_id=r.shift_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id
  AND w.plan_fingerprint=s.plan_fingerprint AND w.state='ACTIVE'
  AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 WHERE r.claim_id=p_claim AND r.state='CLAIMED_ONCE' AND r.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'
 AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.planned_start_at<=pg_catalog.clock_timestamp()
 AND s.planned_end_at='infinity'::timestamptz AND r.expires_at>pg_catalog.clock_timestamp()
 AND r.provider_alias_observed_at>=r.claimed_at
 AND r.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=r.scheduled_alias AND newer.claim_id<>r.claim_id
  AND newer.provider_alias_observed_at>=r.provider_alias_observed_at)
 AND r.runtime_scope @> pg_catalog.jsonb_build_object('maintenance_target_review_only',true,
  'target_environment','CANONICAL_BENCHMARK_PREVIEW','runtime_database_project_ref','hvkfreoagbrphwghjajw',
  'owner_id',r.owner_id,'shift_id',r.shift_id,'plan_fingerprint',s.plan_fingerprint,
  'child_execution_enabled',false,'parent_delivery_enabled',false,'installation_authorized',false,'production_changed',false);
 scope:=a.runtime_scope->'exact_target_review_artifact';
 IF pg_catalog.jsonb_typeof(scope) IS DISTINCT FROM 'object'
  OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(scope))<>9
  OR a.runtime_scope->>'original_work_id' IS NULL OR a.runtime_scope->>'original_work_id'!~'^work:[a-f0-9]{32}$'
 THEN RETURN NULL;END IF;
 SELECT h.* INTO STRICT x FROM reality_internal.owner_maintenance_verified_artifact_handoffs_v1 h
 JOIN reality_internal.owner_internal_maintenance_jobs_v1 m ON m.incident_id=h.maintenance_id AND m.owner_id=h.owner_id
  AND m.claimed_shift_id=h.shift_id AND m.source_ref=h.source_ref
 JOIN reality_internal.owner_maintenance_independent_case_ci_v1 c ON c.maintenance_id=h.maintenance_id
  AND c.owner_id=h.owner_id AND c.shift_id=h.shift_id AND c.source_ref=h.source_ref
  AND c.case_specific_ci_receipt_sha256=h.source_case_ci_receipt_sha256
  AND c.source_epoch_frozen_red_verified=true AND c.code_correction_green_verified=true
 JOIN reality_internal.signed_worker_actual_runs_v1 producer ON producer.run_id=h.observed_worker_run_id
  AND producer.status='COMPLETED' AND producer.finished_at IS NOT NULL
 WHERE h.owner_id=a.owner_id AND h.shift_id=a.shift_id
  AND h.source_ref=a.runtime_scope->>'source_ref' AND h.maintenance_id::text=a.runtime_scope->>'maintenance_id'
  AND h.review_receipt_sha256~'^sha256:[a-f0-9]{64}$' AND h.source_case_ci_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND h.review_receipt_sha256<>h.source_case_ci_receipt_sha256
  AND m.independent_frozen_test_receipt_sha256=h.source_case_ci_receipt_sha256
  AND m.original_job_completed=false AND m.production_changed=false AND m.exact_install_approval_receipt_sha256 IS NULL
  AND scope=pg_catalog.jsonb_build_object('owner_id',h.owner_id,'shift_id',h.shift_id,'maintenance_id',h.maintenance_id,
   'source_ref',h.source_ref,'candidate_commit_sha',h.exact_candidate_commit_sha,'candidate_source_blob_sha',h.candidate_source_blob_sha,
   'case_ci_receipt_sha256',h.source_case_ci_receipt_sha256,'artifact_receipt_sha256',h.review_receipt_sha256,
   'github_artifact_digest',h.github_artifact_digest);
 p:=public.reality_read_current_final_loop_proof_envelope_v1(a.shift_id);
 IF NOT coalesce(p @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'continuity_root_id',a.runtime_scope->'continuity_root_id',
  'continuity_head_sha256',a.runtime_scope->'continuity_head_sha256','revision',a.runtime_scope->'continuity_revision',
  'read_only',true,'execution_authorized',false,'installation_authorized',false,'original_job_completed',false),false)
 OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(p->'jobs') j
  WHERE j->>'original_work_id'=a.runtime_scope->>'original_work_id' AND j->>'source_ref'=x.source_ref)
 THEN RETURN NULL;END IF;
 RETURN a.runtime_scope||pg_catalog.jsonb_build_object('artifact_worker_run_id',x.observed_worker_run_id,
  'target_review_worker_run_id',x.target_review_worker_run_id,'target_review_receipt_sha256',x.target_review_receipt_sha256,
  'release_sha',a.release_sha,'release_claim_id',a.claim_id);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $review_release$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_maintenance_target_review_release_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_maintenance_target_review_release_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_exact_maintenance_target_review_wake_v1(p_claim uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $review_wake$
DECLARE p jsonb; a jsonb; ev uuid; oid uuid; sid uuid; h text; rev bigint; original text; src text; prior text; proof text;
 action constant text:='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW';
 kind constant text:='MAINTENANCE_INSTALL_TARGET_REVIEW';
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 PERFORM 1 FROM reality_internal.governed_worker_release_approvals_v1 r WHERE r.claim_id=p_claim FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 p:=reality_internal.read_exact_maintenance_target_review_release_v1(p_claim);
 IF p IS NULL OR p->>'target_review_receipt_sha256' IS NOT NULL THEN RETURN NULL;END IF;
 a:=p->'exact_target_review_artifact'; oid:=(a->>'owner_id')::uuid;sid:=(a->>'shift_id')::uuid;
 h:=p->>'continuity_head_sha256';rev:=(p->>'continuity_revision')::bigint;original:=p->>'original_work_id';
 src:=a->>'source_ref';prior:=a->>'case_ci_receipt_sha256';proof:=a->>'artifact_receipt_sha256';
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.owner_id=oid AND e.shift_id=sid AND e.original_work_id=original AND e.signal_kind=kind
  AND (e.source_receipt_sha256=proof OR e.state='SHADOW_PENDING')) THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1
  (owner_id,shift_id,original_work_id,source_ref,condition_kind,continuity_head_sha256,continuity_revision,
   subscribed_receipt_sha256,next_qualified_action,unresolved_proof_gates,proposed_transition,state,last_signaled_receipt_sha256)
 VALUES(oid,sid,original,src,kind,h,rev,prior,action,'[]'::jsonb,'RECOVER','SHADOW_SIGNALED',proof)
 ON CONFLICT(shift_id,original_work_id,condition_kind) DO UPDATE SET
  continuity_head_sha256=excluded.continuity_head_sha256,continuity_revision=excluded.continuity_revision,
  subscribed_receipt_sha256=excluded.subscribed_receipt_sha256,last_signaled_receipt_sha256=excluded.last_signaled_receipt_sha256,
  updated_at=pg_catalog.clock_timestamp()
 WHERE final_loop_resume_conditions_v1.owner_id=excluded.owner_id AND final_loop_resume_conditions_v1.source_ref=excluded.source_ref
  AND final_loop_resume_conditions_v1.continuity_revision<=excluded.continuity_revision;
 IF NOT FOUND THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1
  (owner_id,shift_id,original_work_id,source_ref,signal_kind,continuity_head_sha256,continuity_revision,
   previous_receipt_sha256,source_receipt_sha256,event_causality_sha256,signal_next_action,release_continuation_claim_id,governed_wake_requested_at)
 VALUES(oid,sid,original,src,kind,h,rev,prior,proof,
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   sid::text||'|'||original||'|'||h||'|'||rev::text||'|'||prior||'|'||proof,'UTF8')),'hex'),action,p_claim,pg_catalog.clock_timestamp())
 ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 RETURN ev;
END $review_wake$;
REVOKE ALL ON FUNCTION reality_internal.stage_exact_maintenance_target_review_wake_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_ack_exact_maintenance_target_review_wake_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_review_receipt text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $review_ack$
DECLARE e record;p jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'MAINTENANCE_TARGET_REVIEW_ACK_SERVICE_ONLY';END IF;
 SELECT ev.* INTO STRICT e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=p_run
  AND w.worker_lease_id=l.claim_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.running_release_sha=p_sha
  AND ev.signal_next_action=ANY(w.registered_capabilities)
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_run AND run.status='STARTED' AND run.finished_at IS NULL
 WHERE ev.event_id=p_event AND ev.governed_wake_worker_run_id=p_run AND ev.state='SHADOW_PENDING'
  AND ev.signal_kind='MAINTENANCE_INSTALL_TARGET_REVIEW' AND ev.signal_next_action='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'
  AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp() FOR UPDATE OF ev;
 p:=reality_internal.read_exact_maintenance_target_review_release_v1(e.release_continuation_claim_id);
 IF NOT coalesce(p @> pg_catalog.jsonb_build_object('target_review_worker_run_id',p_run,
  'target_review_receipt_sha256',p_review_receipt,'continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'release_sha',p_sha,'original_work_id',e.original_work_id),false)
 OR coalesce(p_review_receipt,'')!~'^sha256:[a-f0-9]{64}$'
 OR p->'exact_target_review_artifact'->>'artifact_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
 OR p->'exact_target_review_artifact'->>'case_ci_receipt_sha256' IS DISTINCT FROM e.previous_receipt_sha256
 OR p->>'artifact_worker_run_id'=p_run::text THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=e.event_id AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_MAINTENANCE_TARGET_REVIEW_RECEIPT_REOBSERVED','wake_event_id',p_event,
  'worker_run_id',p_run,'target_review_receipt_sha256',p_review_receipt,'durable_maintenance_target_review_reobserved',true,
  'installation_authorized',false,'owner_approval_ready',false,'execution_authorized',false,
  'original_job_completed',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $review_ack$;
REVOKE ALL ON FUNCTION public.reality_ack_exact_maintenance_target_review_wake_v1(uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_ack_exact_maintenance_target_review_wake_v1(uuid,uuid,uuid,text,text) TO service_role;

-- Called after the controller independently re-observes the alias switched by
-- the exact one-use owner-approved claim. The existing row trigger sends the wake.
CREATE OR REPLACE FUNCTION public.reality_record_exact_target_reviewer_alias_v1(
 p_owner uuid,p_shift uuid,p_sha text,p_ref text,p_alias text,p_deployment text,p_approval text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $review_observation$
DECLARE r record; n int; observation_status text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_TARGET_REVIEWER_ALIAS_SERVICE_ONLY';END IF;
 SELECT a.* INTO STRICT r FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=p_owner AND a.shift_id=p_shift AND a.release_sha=p_sha AND a.release_ref=p_ref
  AND a.scheduled_alias=p_alias AND a.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'
  AND a.state='CLAIMED_ONCE' AND a.claim_id IS NOT NULL AND a.approval_receipt_sha256=p_approval
  AND p_approval~'^sha256:[a-f0-9]{64}$' AND a.claimed_at>=a.approved_at
  AND a.claimed_at>pg_catalog.clock_timestamp()-interval '60 seconds' AND a.expires_at>pg_catalog.clock_timestamp()
  AND a.runtime_scope->>'target_deployment_id'=p_deployment
  AND a.runtime_scope->>'maintenance_target_review_only'='true'
 FOR UPDATE;
 IF NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner,p_shift,p_alias,r.runtime_scope),false)
 THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_TARGET_REVIEWER_ALIAS_SCOPE_DRIFT_NO_REPLAY');END IF;
 -- An ambiguous acknowledgement may arrive after this independent
 -- observation committed. Return the exact durable state without updating
 -- it again: the UPDATE is what notifies the existing governed trigger.
 IF r.provider_alias_observed_at IS NOT NULL OR r.provider_alias_observed_deployment_id IS NOT NULL THEN
  IF r.provider_alias_observed_at IS NULL OR r.provider_alias_observed_at<r.claimed_at
   OR r.provider_alias_observed_deployment_id IS DISTINCT FROM p_deployment
  THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_TARGET_REVIEWER_ALIAS_SCOPE_DRIFT_NO_REPLAY','wake_queued',false);END IF;
  observation_status:='EXACT_TARGET_REVIEWER_ALIAS_ALREADY_OBSERVED_NO_REPLAY';
 ELSE
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_at=pg_catalog.clock_timestamp(),
   provider_alias_observed_deployment_id=p_deployment WHERE request_id=r.request_id
   AND provider_alias_observed_at IS NULL AND provider_alias_observed_deployment_id IS NULL;
  GET DIAGNOSTICS n=ROW_COUNT;
  observation_status:=CASE WHEN n=1 THEN 'EXACT_TARGET_REVIEWER_ALIAS_OBSERVED' ELSE 'EXACT_TARGET_REVIEWER_ALIAS_UNVERIFIED' END;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status',observation_status,
  'wake_queued',EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.release_continuation_claim_id=r.claim_id
   AND e.signal_kind='MAINTENANCE_INSTALL_TARGET_REVIEW' AND e.governed_wake_request_id IS NOT NULL),
  'owner_approval_granted',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
 RETURN pg_catalog.jsonb_build_object('status','EXACT_TARGET_REVIEWER_ALIAS_CLAIM_UNVERIFIED_NO_REPLAY','wake_queued',false);
END $review_observation$;
REVOKE ALL ON FUNCTION public.reality_record_exact_target_reviewer_alias_v1(uuid,uuid,text,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_target_reviewer_alias_v1(uuid,uuid,text,text,text,text,text) TO service_role;
