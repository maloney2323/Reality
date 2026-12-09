-- Preserve the existing qualification/owner-approval implementation. The old
-- read API keeps its legacy behavior; the canonical wake supplies an exact
-- already-admitted original and independently quarantined attempt.
DO $baseline$ BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.reality_read_signed_chat_goal_acceptance_scope_v1(uuid,uuid)'::regprocedure),'UTF8')),'hex')
  <>'953974517cb2f8ad7511b019a62ac72ed425ef48e5c87a753824abf599a91c9f'
 OR encode(sha256(convert_to(pg_get_functiondef('public.reality_record_signed_chat_goal_acceptance_v1(uuid,uuid,uuid,jsonb)'::regprocedure),'UTF8')),'hex')
  <>'5f5cb6c0075b93bc8da9ef71cba1fe69dcefd50349d8004aa2a3c660dbe12ca2' THEN RAISE EXCEPTION 'SIGNED_CHAT_GOAL_BASELINE_CHANGED_OR_ALREADY_APPLIED'; END IF;
END $baseline$;

CREATE OR REPLACE FUNCTION reality_internal.read_signed_chat_goal_acceptance_scoped_v1(p_shift_id uuid,p_worker_run_id uuid,p_attempt uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare sh record; q record; context jsonb;
begin
 if current_user<>'service_role' then raise exception 'SIGNED_GOAL_ACCEPTANCE_SERVICE_ONLY';end if;
 select s.owner_id,r.started_at into sh from reality_internal.governed_employee_shifts_v1 s
 join reality_internal.governed_employee_shift_worker_pulses_v1 pulse on pulse.shift_id=s.shift_id and pulse.owner_id=s.owner_id
 join reality_internal.signed_worker_actual_runs_v1 r on r.run_id=p_worker_run_id
 where s.shift_id=p_shift_id and reality_internal.signed_chat_goal_active_shift_v1(s.owner_id,s.shift_id)
  and pulse.last_worker_status='WAKE_RECEIVED' and pulse.last_worker_seen_at>clock_timestamp()-interval '3 minutes'
  and r.status='STARTED' and r.started_at>clock_timestamp()-interval '3 minutes';
 if not found then return pg_catalog.jsonb_build_object('status','SIGNED_GOAL_ACCEPTANCE_NO_CURRENT_SIGNED_WORKER');end if;
 select g.trigger_id into q from reality_internal.genuine_capability_queue_v1 g
 where g.owner_id=sh.owner_id and g.source_kind='SIGNED_CHAT_DEVELOPMENT_RECOVERY'
 and (p_attempt IS NULL OR g.trigger_id=p_attempt)
 and g.phase='SIGNED_CHAT_RECOVERY_CANDIDATE_QUARANTINED' and g.updated_at<sh.started_at
 and not (coalesce(g.qualification_receipt,'{}'::jsonb)?'goal_install')
 order by g.updated_at,g.trigger_id limit 1;
 if not found then return pg_catalog.jsonb_build_object('status','NO_SIGNED_CHAT_FULL_GOAL_ACCEPTANCE_DUE');end if;
 context:=reality_internal.signed_chat_goal_context_v1(q.trigger_id);
 if context is null or context->>'original_job_completed' is distinct from 'false'
 or not reality_internal.signed_chat_goal_shift_lineage_v1(context,p_shift_id) then
  return pg_catalog.jsonb_build_object('status','SIGNED_CHAT_GOAL_ORIGINAL_LINEAGE_UNVERIFIED');end if;
 return context||pg_catalog.jsonb_build_object('status','SIGNED_CHAT_FULL_GOAL_ACCEPTANCE_ELIGIBLE','shift_id',p_shift_id,'worker_run_id',p_worker_run_id);
end $function$;
CREATE OR REPLACE FUNCTION reality_internal.record_signed_chat_goal_acceptance_scoped_v1(p_shift_id uuid,p_worker_run_id uuid,p_attempt_id uuid,p_proof jsonb,p_event uuid,p_lease uuid,p_release_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare ctx jsonb; bound jsonb; q reality_internal.genuine_capability_queue_v1%rowtype; receipt text; event_id uuid; v jsonb; revised jsonb; revised_hash text; ep int;
begin
 if current_user<>'service_role' then raise exception 'SIGNED_GOAL_ACCEPTANCE_SERVICE_ONLY';end if;
 select * into q from reality_internal.genuine_capability_queue_v1 where trigger_id=p_attempt_id for update;
 if p_event is not null or p_lease is not null or p_release_sha is not null then
  bound:=reality_internal.read_signed_chat_goal_event_scope_v1(p_event,p_worker_run_id,p_lease,p_release_sha);
  if bound->>'shift_id' is distinct from p_shift_id::text or bound->>'attempt_id' is distinct from p_attempt_id::text
  then raise exception 'SIGNED_CHAT_EXACT_GOAL_RECEIPT_SCOPE_UNVERIFIED'; end if;
  ctx:=bound;
 else
  ctx:=reality_internal.read_signed_chat_goal_acceptance_scoped_v1(p_shift_id,p_worker_run_id,NULL);
 end if;
 if ctx->>'status' is distinct from 'SIGNED_CHAT_FULL_GOAL_ACCEPTANCE_ELIGIBLE' or ctx->>'attempt_id' is distinct from p_attempt_id::text
 or jsonb_typeof(p_proof) is distinct from 'object'
 or p_proof->>'candidate_sha256' is distinct from ctx->>'candidate_sha256'
 or p_proof->>'candidate_commit_sha' is distinct from ctx->>'candidate_commit_sha'
 or p_proof->>'candidate_artifact_sha256' is distinct from ctx->>'candidate_artifact_sha256'
 or p_proof->>'quarantine_receipt_sha256' is distinct from ctx->>'quarantine_receipt_sha256'
 or p_proof->>'base_sha' is distinct from ctx->>'base_sha'
 or p_proof->>'expected_preinstall_blob_sha' is distinct from ctx->>'expected_preinstall_blob_sha'
 or p_proof->>'expected_installed_blob_sha' is distinct from ctx->>'expected_installed_blob_sha'
 or p_proof->>'original_work_id' is distinct from ctx->>'original_work_id'
 or p_proof->>'workflow' is distinct from '.github/workflows/reality-signed-chat-full-goal-acceptance-v1.yml'
 or p_proof->>'isolation' is distinct from 'DOCKER_NETWORK_NONE_READONLY_NO_SECRETS'
 or coalesce(p_proof->>'workflow_blob_sha','') !~ '^[a-f0-9]{40}$'
 or coalesce(p_proof->>'functional_suite_blob_sha','') !~ '^[a-f0-9]{40}$'
 or coalesce(p_proof->>'functional_run_id','') !~ '^[1-9][0-9]{4,}$'
 or coalesce(p_proof->>'functional_job_id','') !~ '^[1-9][0-9]{4,}$'
 or p_proof->>'original_job_completed' is distinct from 'false'
 or p_proof->>'installation_authorized' is distinct from 'false'
 or p_proof->>'production_changed' is distinct from 'false'
 then raise exception 'SIGNED_GOAL_ACCEPTANCE_EXACT_INDEPENDENT_PROOF_REQUIRED';end if;
 receipt:='sha256:'||pg_catalog.encode(extensions.digest(p_proof::text,'sha256'),'hex');
 if p_proof->>'verdict'='FEATURE_TEST_FAILED' then
  ep:=coalesce((q.recovery_spec->>'feature_revision_epoch')::int,0);
  if ep>=4 then
   update reality_internal.genuine_capability_queue_v1 set qualification_receipt=qualification_receipt||pg_catalog.jsonb_build_object(
    'goal_install',pg_catalog.jsonb_build_object('phase','INDEPENDENT_FEATURE_FAILURE_REQUIRES_REINVESTIGATION','proof',p_proof,'receipt_sha256',receipt,'shift_id',p_shift_id)),updated_at=clock_timestamp()
   where trigger_id=p_attempt_id;
   return pg_catalog.jsonb_build_object('status','SIGNED_CHAT_FEATURE_FAILURE_NEEDS_FRESH_INVESTIGATION','original_work_id',q.original_work_id,'receipt_sha256',receipt,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
  end if;
  -- This candidate was quarantined, never installed; a distinct corrected
  -- candidate can be synthesized from the exact failed functional contract.
  revised:=q.recovery_spec||pg_catalog.jsonb_build_object('feature_revision_epoch',ep+1,'syntax_revision_epoch',0,
   'prior_feature_failure_receipt_sha256',receipt,'prior_feature_failed_candidate_sha256',ctx->>'candidate_sha256',
   'prior_feature_failed_run_id',p_proof->>'functional_run_id','prior_feature_failed_target_path',ctx->>'target_path',
   'prior_feature_test_contract','SIGNED_CHAT_FULL_GOAL_FUNCTIONAL_ACCEPTANCE','full_goal_accepted',false,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false);
  revised_hash:='sha256:'||pg_catalog.encode(extensions.digest(revised::text,'sha256'),'hex');
  update reality_internal.genuine_capability_queue_v1 set phase='SIGNED_CHAT_RECOVERY_SPEC_FROZEN',
   claim_id=null,claim_expires_at=null,qualified_candidate=null,quarantine_receipt_sha256=null,
   recovery_spec=revised,recovery_spec_sha256=revised_hash,frozen_suite_ref='recovery-spec:'||revised_hash,
   qualification_receipt=(qualification_receipt-array['target_review','target_review_receipt_sha256','target_review_lease','target_reviewed_at',
    'target_review_retry_count','target_review_last_failure','target_review_failure_receipt_sha256','target_review_failure_history','target_review_next_action',
    'last_target_rejection','continuity_source_probe','continuity_source_probe_sha256','publish_fenced_at','publish_candidate_sha256','syntax_proof','syntax_receipt_sha256','syntax_next_action','goal_install'])
   ||pg_catalog.jsonb_build_object('prior_feature_attempts',coalesce(qualification_receipt->'prior_feature_attempts','[]'::jsonb)||
    pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('candidate',q.qualified_candidate,'spec',q.recovery_spec,
     'receipt',q.qualification_receipt-'prior_feature_attempts','proof',p_proof,'proof_sha256',receipt,'quarantine_receipt_sha256',q.quarantine_receipt_sha256)),
    'feature_revision_epoch',ep+1,'revised_spec_sha256',revised_hash),
   updated_at=clock_timestamp() where trigger_id=p_attempt_id;
  return pg_catalog.jsonb_build_object('status','SIGNED_CHAT_FULL_GOAL_FAILURE_RECOMPILED_SAME_ORIGINAL','original_work_id',q.original_work_id,'receipt_sha256',receipt,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 end if;
 if p_proof->>'verdict' is distinct from 'FUNCTIONAL_ACCEPTANCE_PASSED'
 or coalesce(p_proof->>'integration_run_id','') !~ '^[1-9][0-9]{4,}$'
 or coalesce(p_proof->>'integration_job_id','') !~ '^[1-9][0-9]{4,}$'
 or p_proof->>'integration_run_id'=p_proof->>'functional_run_id'
 or coalesce(p_proof->>'target_branch','') !~ '^(repair|reality)/[A-Za-z0-9/_-]{10,135}$'
 or p_proof->>'target_branch' like '%..%' or p_proof->>'target_branch' like '%//%'
 or p_proof->>'target_branch' like 'reality/chat-recovery/%' or p_proof->>'target_branch' like 'reality/chat-development/%' or p_proof->>'target_branch' like 'reality/riley/%'
 or p_proof->>'target_base_sha' is distinct from ctx->>'base_sha'
 or coalesce(p_proof->>'vercel_status_id','') !~ '^[1-9][0-9]*$'
 or coalesce(p_proof->>'vercel_app_check_id','') !~ '^[1-9][0-9]*$'
 or coalesce(p_proof->>'vercel_app_id','') !~ '^[1-9][0-9]*$'
 or p_proof->>'independent_transport_verified' is distinct from 'true'
 then raise exception 'SIGNED_GOAL_PREINSTALL_CONTRACT_NOT_VERIFIED';end if;
 event_id:=reality_internal.append_signed_chat_original_event_v1(ctx,null,'OBSERVATION',
  pg_catalog.jsonb_build_object('schema','reality-existing-signed-chat-original-observation-v1',
   'original_work_id',q.original_work_id,'owner_id',q.owner_id,'source_ref',q.source_ref,'source_sha256',q.source_sha256,
   'goal_gap_receipt_sha256',q.blocker_receipt_sha256,'quarantine_receipt_sha256',q.quarantine_receipt_sha256,
   'independent_functional_acceptance_receipt_sha256',receipt,'original_job_completed',false,
   'owner_authorized_installation',false,'production_changed',false),
  pg_catalog.jsonb_build_array(q.source_ref,'github:actions:run:'||(p_proof->>'functional_run_id'),'github:actions:run:'||(p_proof->>'integration_run_id')));
 v:=pg_catalog.jsonb_build_object('phase','READY_FOR_EXACT_OWNER_APPROVAL','shift_id',p_shift_id,'worker_run_id',p_worker_run_id,
  'proof',p_proof,'proof_sha256',receipt,'original_event_id',event_id,'approval_receipt_id',null,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false,'staged_at',clock_timestamp());
 update reality_internal.genuine_capability_queue_v1 set qualification_receipt=qualification_receipt||pg_catalog.jsonb_build_object('goal_install',v),updated_at=clock_timestamp()
 where trigger_id=p_attempt_id;
 return pg_catalog.jsonb_build_object('status','SIGNED_CHAT_FULL_GOAL_FUNCTIONALLY_QUALIFIED_EXACT_OWNER_REVIEW_READY',
  'original_work_id',q.original_work_id,'attempt_id',p_attempt_id,'receipt_sha256',receipt,'universe_original_event_id',event_id,
  'owner_approval_ready',true,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
end $function$;

CREATE OR REPLACE FUNCTION reality_internal.read_signed_chat_goal_event_scope_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $scope$
DECLARE e record; g jsonb; c jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_GOAL_ACCEPTANCE_SERVICE_ONLY';END IF;
 SELECT ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_revision,ev.continuity_head_sha256,
  ev.source_receipt_sha256,(a.runtime_scope->>'attempt_id')::uuid attempt_id,a.runtime_scope->>'continuity_root_id' root
 INTO STRICT e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.state='CLAIMED_ONCE' AND a.release_sha=p_sha
  AND a.capability_key='VERIFY_EXACT_SIGNED_CHAT_FULL_GOAL'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.worker_run_id=p_run AND w.worker_lease_id=p_lease AND w.release_claim_id=a.claim_id AND w.running_release_sha=p_sha
  AND w.running_release_ref=a.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND a.capability_key=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.lease_expires_at>pg_catalog.clock_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_run AND run.status='STARTED'
  AND run.finished_at IS NULL AND run.started_at>=l.claimed_at
 WHERE ev.event_id=p_event AND ev.governed_wake_worker_run_id=p_run AND ev.state='SHADOW_PENDING'
  AND ev.governed_wake_nonce IS NOT NULL AND ev.governed_wake_request_id IS NOT NULL
  AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action=a.capability_key
  AND ev.source_ref~'^supabase:reality_chat_messages:[a-f0-9-]{36}$'
  AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||ev.continuity_revision::text||'|'||
   ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
  AND a.runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","chat_goal_qualification_only":true,
   "production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,
   "independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
   'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision,
   'quarantine_receipt_sha256',ev.source_receipt_sha256)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n WHERE n.scheduled_alias=a.scheduled_alias
   AND n.claim_id<>a.claim_id AND n.provider_alias_observed_at>=a.provider_alias_observed_at);
 IF e.attempt_id IS NULL THEN RETURN NULL; END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(e.shift_id);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',e.owner_id,
  'shift_id',e.shift_id,'continuity_root_id',e.root,'continuity_head_sha256',e.continuity_head_sha256,'revision',e.continuity_revision,
  'execution_authorized',false,'worldline_parent_links_verified',true,'unverified_handoffs',0),false)
  OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') o WHERE
   o @> pg_catalog.jsonb_build_object('original_work_id',e.original_work_id,'source_ref',e.source_ref,
   'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,
   'independent_original_outcome_verified',false))<>1 THEN RETURN NULL;END IF;
 c:=reality_internal.read_signed_chat_goal_acceptance_scoped_v1(e.shift_id,p_run,e.attempt_id);
 IF NOT coalesce(c @> pg_catalog.jsonb_build_object('status','SIGNED_CHAT_FULL_GOAL_ACCEPTANCE_ELIGIBLE',
  'owner_id',e.owner_id,'shift_id',e.shift_id,'attempt_id',e.attempt_id,'original_work_id',e.original_work_id,
  'source_ref',e.source_ref,'quarantine_receipt_sha256',e.source_receipt_sha256,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false),false) THEN RETURN NULL;END IF;
 RETURN c||pg_catalog.jsonb_build_object('event_id',p_event,'worker_run_id',p_run,'lease_id',p_lease,'release_sha',p_sha,
  'continuity_root_id',e.root,'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'execution_authorized',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS OR invalid_text_representation THEN RETURN NULL;
END $scope$;

CREATE OR REPLACE FUNCTION public.reality_read_signed_chat_goal_acceptance_scope_v1(p_shift_id uuid,p_worker_run_id uuid)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $old$
 SELECT reality_internal.read_signed_chat_goal_acceptance_scoped_v1(p_shift_id,p_worker_run_id,NULL)
$old$;
CREATE OR REPLACE FUNCTION public.reality_record_signed_chat_goal_acceptance_v1(p_shift_id uuid,p_worker_run_id uuid,p_attempt_id uuid,p_proof jsonb)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $old$
 SELECT reality_internal.record_signed_chat_goal_acceptance_scoped_v1(p_shift_id,p_worker_run_id,p_attempt_id,p_proof,NULL,NULL,NULL)
$old$;
CREATE OR REPLACE FUNCTION public.reality_read_exact_signed_chat_goal_scope_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $read$
 SELECT reality_internal.read_signed_chat_goal_event_scope_v1(p_event,p_run,p_lease,p_sha)
$read$;
CREATE OR REPLACE FUNCTION public.reality_record_exact_signed_chat_goal_acceptance_v1(
 p_shift uuid,p_attempt uuid,p_proof jsonb,p_event uuid,p_run uuid,p_lease uuid,p_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $write$
DECLARE outcome jsonb; stored jsonb; digest text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_GOAL_ACCEPTANCE_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
  AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.shift_id=p_shift AND e.governed_wake_worker_run_id=p_run
  AND e.signal_next_action='VERIFY_EXACT_SIGNED_CHAT_FULL_GOAL' AND e.state='SHADOW_PENDING'
 FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 outcome:=reality_internal.record_signed_chat_goal_acceptance_scoped_v1(p_shift,p_run,p_attempt,p_proof,p_event,p_lease,p_sha);
 digest:=outcome->>'receipt_sha256';
 IF coalesce(digest,'')!~'^sha256:[a-f0-9]{64}
END $write$;
REVOKE ALL ON FUNCTION reality_internal.read_signed_chat_goal_acceptance_scoped_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_signed_chat_goal_acceptance_scoped_v1(uuid,uuid,uuid) TO service_role;
REVOKE ALL ON FUNCTION reality_internal.record_signed_chat_goal_acceptance_scoped_v1(uuid,uuid,uuid,jsonb,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.record_signed_chat_goal_acceptance_scoped_v1(uuid,uuid,uuid,jsonb,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION reality_internal.read_signed_chat_goal_event_scope_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_signed_chat_goal_event_scope_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_read_exact_signed_chat_goal_scope_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_signed_chat_goal_scope_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_record_exact_signed_chat_goal_acceptance_v1(uuid,uuid,jsonb,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_signed_chat_goal_acceptance_v1(uuid,uuid,jsonb,uuid,uuid,uuid,text) TO service_role;
 THEN RAISE EXCEPTION 'SIGNED_CHAT_EXACT_GOAL_RECEIPT_MISSING';END IF;
 SELECT q.qualification_receipt INTO STRICT stored FROM reality_internal.genuine_capability_queue_v1 q
 JOIN reality_internal.final_loop_resume_events_v1 e ON e.event_id=p_event AND e.owner_id=q.owner_id
  AND e.original_work_id=q.original_work_id AND e.source_ref=q.source_ref
 WHERE q.trigger_id=p_attempt AND e.shift_id=p_shift;
 IF outcome->>'status'='SIGNED_CHAT_FULL_GOAL_FAILURE_RECOMPILED_SAME_ORIGINAL' THEN
  IF (SELECT count(*) FROM pg_catalog.jsonb_array_elements(stored->'prior_feature_attempts') item WHERE item->>'proof_sha256'=digest)<>1
  THEN RAISE EXCEPTION 'SIGNED_CHAT_EXACT_GOAL_FAILURE_RECEIPT_UNVERIFIED';END IF;
 ELSIF (stored->'goal_install'->>'proof_sha256') IS DISTINCT FROM digest
  AND (stored->'goal_install'->>'receipt_sha256') IS DISTINCT FROM digest THEN
  RAISE EXCEPTION 'SIGNED_CHAT_EXACT_GOAL_INSTALL_REVIEW_RECEIPT_UNVERIFIED';
 END IF;
 UPDATE reality_internal.final_loop_resume_events_v1
 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_run;
 IF NOT FOUND THEN RAISE EXCEPTION 'SIGNED_CHAT_EXACT_GOAL_WAKE_DRIFT';END IF;
 RETURN outcome||pg_catalog.jsonb_build_object('durable_chat_goal_receipt_reobserved',true,
  'attempt_id',p_attempt,'wake_event_id',p_event);
END $write$;
REVOKE ALL ON FUNCTION reality_internal.read_signed_chat_goal_acceptance_scoped_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_signed_chat_goal_acceptance_scoped_v1(uuid,uuid,uuid) TO service_role;
REVOKE ALL ON FUNCTION reality_internal.record_signed_chat_goal_acceptance_scoped_v1(uuid,uuid,uuid,jsonb,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.record_signed_chat_goal_acceptance_scoped_v1(uuid,uuid,uuid,jsonb,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION reality_internal.read_signed_chat_goal_event_scope_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_signed_chat_goal_event_scope_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_read_exact_signed_chat_goal_scope_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_signed_chat_goal_scope_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_record_exact_signed_chat_goal_acceptance_v1(uuid,uuid,jsonb,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_signed_chat_goal_acceptance_v1(uuid,uuid,jsonb,uuid,uuid,uuid,text) TO service_role;
