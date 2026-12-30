-- Keep the existing preapproval policy and issuer; the canonical wake may
-- inspect only its exact verified attempt, never the next shift candidate.
DO $baseline$ BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.reality_read_next_generalized_verified_install_review_v1()'::regprocedure),'UTF8')),'hex')<>'5d837eb07fbd9a653b2e83956e132815c231f71dbc3df859a7e8abd6a1307ba3'
 OR encode(sha256(convert_to(pg_get_functiondef('public.reality_stage_generalized_original_install_review_v1(uuid,text,text,text,text,bigint,bigint)'::regprocedure),'UTF8')),'hex')<>'9c3f10315e9f2c185cb28ed6757266309af738ebe40bede1c82b8718108099b6'
 THEN RAISE EXCEPTION 'GENERALIZED_INSTALL_REVIEW_SCOPE_BASELINE_CHANGED';END IF;
END $baseline$;
CREATE OR REPLACE FUNCTION reality_internal.read_generalized_install_review_scoped_v1(p_attempt uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE g jsonb; v_candidate record; v_count integer;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'GENERALIZED_INSTALL_REVIEW_DISCOVERY_SERVICE_ONLY'; END IF;
 g:=public.reality_read_current_shift_execution_graph_v1();
 IF g->>'status'<>'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'
  OR g->>'installation_authorized'<>'false'
  OR g->>'production_changed'<>'false'
 THEN RETURN jsonb_build_object('status','GENERALIZED_INSTALL_NO_CURRENT_AUTHORIZED_SHIFT',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
 SELECT count(*) INTO v_count
 FROM reality_internal.riley_same_original_recovery_attempts_v2 a
 JOIN reality_internal.riley_same_original_frozen_ci_attestations_v1 t
  ON t.attempt_id=a.attempt_id AND t.original_work_id=a.original_work_id
  AND t.candidate_commit_sha=a.candidate_staged_commit_sha
  AND t.independent_run_id=a.ci_run_id
  AND t.independent_run_conclusion='success'
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.original_work_id=a.original_work_id AND j.owner_id=a.owner_id
  AND j.shift_id=a.shift_id AND j.phase='SOURCE_ADMITTED'
  AND j.installed=false AND j.production_changed=false
  AND j.original_settlement_receipt_ref IS NULL
 WHERE a.phase='CI_PASSED' AND a.ci_conclusion='success'
  AND (p_attempt IS NULL OR a.attempt_id=p_attempt)
  AND a.owner_id=(g->>'owner_id')::uuid AND a.shift_id=(g->>'shift_id')::uuid
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_original_install_reviews_v1 r
   WHERE r.original_work_id=a.original_work_id);
 IF v_count=0 THEN RETURN jsonb_build_object('status','NO_UNSTAGED_PASSED_ORIGINAL_INSTALL_REVIEW',
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);END IF;
 IF v_count>1 THEN RAISE EXCEPTION 'GENERALIZED_INSTALL_MULTIPLE_PASSED_ORIGINALS_REQUIRE_SELECTION';END IF;
 SELECT a.*,t.verification_pr_number
 INTO v_candidate
 FROM reality_internal.riley_same_original_recovery_attempts_v2 a
 JOIN reality_internal.riley_same_original_frozen_ci_attestations_v1 t
  ON t.attempt_id=a.attempt_id AND t.original_work_id=a.original_work_id
  AND t.candidate_commit_sha=a.candidate_staged_commit_sha
  AND t.independent_run_id=a.ci_run_id
  AND t.independent_run_conclusion='success'
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.original_work_id=a.original_work_id AND j.owner_id=a.owner_id
  AND j.shift_id=a.shift_id AND j.phase='SOURCE_ADMITTED'
  AND j.installed=false AND j.production_changed=false
  AND j.original_settlement_receipt_ref IS NULL
 WHERE a.phase='CI_PASSED' AND a.ci_conclusion='success'
  AND (p_attempt IS NULL OR a.attempt_id=p_attempt)
  AND a.owner_id=(g->>'owner_id')::uuid AND a.shift_id=(g->>'shift_id')::uuid
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_original_install_reviews_v1 r
   WHERE r.original_work_id=a.original_work_id);
 IF v_candidate.original_work_id IS NULL OR v_candidate.source_path IS NULL OR
   v_candidate.source_commit_sha!~'^[a-f0-9]{40}$' OR
   v_candidate.candidate_staged_commit_sha!~'^[a-f0-9]{40}$' OR
   v_candidate.proposed_source_sha256!~'^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'GENERALIZED_INSTALL_SOURCE_IDENTITY_DRIFT';END IF;
 RETURN jsonb_build_object('status','PASSED_SAME_ORIGINAL_INSTALL_REVIEW_ELIGIBLE',
  'attempt_id',v_candidate.attempt_id,'original_work_id',v_candidate.original_work_id,
  'owner_id',v_candidate.owner_id,'shift_id',v_candidate.shift_id,'source_ref',v_candidate.source_ref,
  'source_path',v_candidate.source_path,'source_commit_sha',v_candidate.source_commit_sha,
  'candidate_commit_sha',v_candidate.candidate_staged_commit_sha,
  'candidate_artifact_sha256',v_candidate.proposed_source_sha256,
  'replacement_find',v_candidate.replacement_find,'replacement_with',v_candidate.replacement_with,
  'independent_frozen_run_id',v_candidate.ci_run_id,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);
END $function$;

REVOKE ALL ON FUNCTION reality_internal.read_generalized_install_review_scoped_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_generalized_install_review_scoped_v1(uuid) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_read_next_generalized_verified_install_review_v1()
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $old$
 SELECT reality_internal.read_generalized_install_review_scoped_v1(NULL)
$old$;

CREATE OR REPLACE FUNCTION public.reality_read_exact_generalized_install_review_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $scope$
DECLARE e record; g jsonb; c jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_INSTALL_REVIEW_SERVICE_REQUIRED';END IF;
 SELECT ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_revision,ev.continuity_head_sha256,
  ev.source_receipt_sha256,(a.runtime_scope->>'attempt_id')::uuid attempt_id,a.runtime_scope->>'continuity_root_id' root
 INTO STRICT e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.state='CLAIMED_ONCE' AND a.release_sha=p_sha
  AND a.capability_key='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW' AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.worker_run_id=p_run AND w.worker_lease_id=p_lease AND w.release_claim_id=a.claim_id AND w.running_release_sha=p_sha
  AND w.running_release_ref=a.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND a.capability_key=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND l.worker_key='preview-governed-employee-shift-worker'
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_run AND run.status='STARTED'
  AND run.finished_at IS NULL AND run.started_at>=l.claimed_at
 WHERE ev.event_id=p_event AND ev.governed_wake_worker_run_id=p_run AND ev.state='SHADOW_PENDING'
  AND ev.governed_wake_nonce IS NOT NULL AND ev.governed_wake_request_id IS NOT NULL
  AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action=a.capability_key
  AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||ev.continuity_revision::text||'|'||
   ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
  AND a.runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","install_review_preparation_only":true,
   "production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,
   "independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
   'candidate_artifact_sha256',ev.source_receipt_sha256,'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n WHERE n.scheduled_alias=a.scheduled_alias
   AND n.claim_id<>a.claim_id AND n.provider_alias_observed_at>=a.provider_alias_observed_at);
 IF e.attempt_id IS NULL THEN RETURN NULL;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(e.shift_id);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
  'owner_id',e.owner_id,'shift_id',e.shift_id,'continuity_root_id',e.root,'continuity_head_sha256',e.continuity_head_sha256,
  'revision',e.continuity_revision,'execution_authorized',false,'worldline_parent_links_verified',true,'unverified_handoffs',0),false)
  OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') i WHERE i @> pg_catalog.jsonb_build_object(
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_identity_verified',true,'source_proof_verified',true,
   'qualifier_digest_verified',true,'independent_original_outcome_verified',false))<>1 THEN RETURN NULL;END IF;
 c:=reality_internal.read_generalized_install_review_scoped_v1(e.attempt_id);
 IF NOT coalesce(c @> pg_catalog.jsonb_build_object('status','PASSED_SAME_ORIGINAL_INSTALL_REVIEW_ELIGIBLE','owner_id',e.owner_id,
  'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,'attempt_id',e.attempt_id,
  'candidate_artifact_sha256',e.source_receipt_sha256,'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 THEN RETURN NULL;END IF;
 RETURN c||pg_catalog.jsonb_build_object('wake_event_id',p_event,'lease_id',p_lease,'worker_run_id',p_run,'release_sha',p_sha,'execution_authorized',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS OR invalid_text_representation THEN RETURN NULL;
END $scope$;
CREATE OR REPLACE FUNCTION public.reality_stage_exact_generalized_install_review_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_attempt_id uuid,p_target_branch text,p_preinstall_blob text,p_installed_blob text,
 p_integration_commit text,p_integration_run_id bigint,p_integration_pr bigint
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $stage$
DECLARE c jsonb; o jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_INSTALL_REVIEW_SERVICE_REQUIRED';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
 AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 c:=public.reality_read_exact_generalized_install_review_v1(p_event,p_run,p_lease,p_sha);
 IF c IS NULL OR c->>'attempt_id' IS DISTINCT FROM p_attempt_id::text THEN RETURN NULL;END IF;
 o:=public.reality_stage_generalized_original_install_review_v1(p_attempt_id,p_target_branch,p_preinstall_blob,p_installed_blob,
  p_integration_commit,p_integration_run_id,p_integration_pr);
 IF NOT coalesce(o @> pg_catalog.jsonb_build_object('status','GENERALIZED_ORIGINAL_EXACT_REVIEW_STAGED_TRANSPORT_NOT_YET_READY',
  'original_work_id',c->>'original_work_id','attempt_id',p_attempt_id,'shift_id',c->>'shift_id',
  'owner_approval_ready',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 THEN RAISE EXCEPTION 'EXACT_INSTALL_REVIEW_RECEIPT_UNVERIFIED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_INSTALL_REVIEW_WAKE_DRIFT';END IF;
 RETURN o||pg_catalog.jsonb_build_object('wake_event_id',p_event,'durable_preapproval_receipt_reobserved',true);
END $stage$;
REVOKE ALL ON FUNCTION public.reality_read_exact_generalized_install_review_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_generalized_install_review_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_stage_exact_generalized_install_review_v1(uuid,uuid,uuid,text,uuid,text,text,text,text,bigint,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_stage_exact_generalized_install_review_v1(uuid,uuid,uuid,text,uuid,text,text,text,text,bigint,bigint) TO service_role;
