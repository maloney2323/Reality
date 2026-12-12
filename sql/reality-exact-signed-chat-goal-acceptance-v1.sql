-- Preserve the existing qualification/owner-approval implementation. The old
-- read API keeps its legacy behavior; the canonical wake supplies an exact
-- already-admitted original and independently quarantined attempt.
DO $baseline$ BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.reality_read_next_signed_chat_recovery_publish_v1()'::regprocedure),'UTF8')),'hex')
  <>'5175dfc8af18cb5ebdc8c6b27003f56f9caefd6808cde963e88da9b5b6080e90' THEN RAISE EXCEPTION 'SIGNED_CHAT_QUARANTINE_BASELINE_CHANGED_OR_ALREADY_APPLIED';END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('public.reality_claim_next_signed_chat_recovery_candidate_v1(text)'::regprocedure),'UTF8')),'hex')
  <>'41efb8a0efbdb223b76df526494e020648d21e7b2613a3add08b4d9a114e1afa' THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOVERY_DRAFT_BASELINE_CHANGED_OR_ALREADY_APPLIED';END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('public.reality_claim_next_signed_chat_recovery_target_review_v1(uuid)'::regprocedure),'UTF8')),'hex')
  <>'96915310a733c9d5952ae34638548da7edad48e45144a399d1a1f3fcb9c88c5b' THEN RAISE EXCEPTION 'SIGNED_CHAT_TARGET_REVIEW_BASELINE_CHANGED_OR_ALREADY_APPLIED';END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('public.reality_record_next_chat_development_goal_gap_v1()'::regprocedure),'UTF8')),'hex')
  <>'6ccf61a2b2d7b3df236167fecc23a3e0712431d33ccc0eb3ea909b512252ffad' THEN RAISE EXCEPTION 'SIGNED_CHAT_GOAL_GAP_BASELINE_CHANGED_OR_ALREADY_APPLIED';END IF;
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

CREATE OR REPLACE FUNCTION reality_internal.read_signed_chat_work_event_binding_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $scope$
DECLARE e record; g jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_GOAL_ACCEPTANCE_SERVICE_ONLY';END IF;
 IF p_key IS NULL OR p_key NOT IN('VERIFY_EXACT_SIGNED_CHAT_FULL_GOAL','RECORD_EXACT_SIGNED_CHAT_GOAL_GAP','INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET','GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT','STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE','RECONCILE_EXACT_EXPIRED_SAVED_CHAT_WORK_NO_REPLAY','GENERATE_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_DRAFT','PUBLISH_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_CANDIDATE','VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI') THEN RETURN NULL;END IF;
 SELECT ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_revision,ev.continuity_head_sha256,
  ev.source_receipt_sha256,a.runtime_scope,a.runtime_scope->>'continuity_root_id' root
 INTO STRICT e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.state='CLAIMED_ONCE' AND a.release_sha=p_sha
  AND a.capability_key=p_key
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
  AND reality_internal.signed_chat_goal_active_shift_v1(ev.owner_id,ev.shift_id)
  AND ev.source_ref~'^supabase:reality_chat_messages:[a-f0-9-]{36}$'
  AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||ev.continuity_revision::text||'|'||
   ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
  AND a.runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","chat_goal_qualification_only":true,
   "production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,
   "independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
   'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision )
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n WHERE n.scheduled_alias=a.scheduled_alias
   AND n.claim_id<>a.claim_id AND n.provider_alias_observed_at>=a.provider_alias_observed_at);
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(e.shift_id);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',e.owner_id,
  'shift_id',e.shift_id,'continuity_root_id',e.root,'continuity_head_sha256',e.continuity_head_sha256,'revision',e.continuity_revision,
  'execution_authorized',false,'worldline_parent_links_verified',true,'unverified_handoffs',0),false)
  OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') o WHERE
   o @> pg_catalog.jsonb_build_object('original_work_id',e.original_work_id,'source_ref',e.source_ref,
   'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,
   'independent_original_outcome_verified',false))<>1 THEN RETURN NULL;END IF;

 RETURN pg_catalog.jsonb_build_object('owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
  'source_ref',e.source_ref,'continuity_root_id',e.root,'continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'source_receipt_sha256',e.source_receipt_sha256,
  'approved_scope',e.runtime_scope,'event_id',p_event,'worker_run_id',p_run,'lease_id',p_lease,'release_sha',p_sha,
  'execution_authorized',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS OR invalid_text_representation THEN RETURN NULL;
END $scope$;
REVOKE ALL ON FUNCTION reality_internal.read_signed_chat_work_event_binding_v1(uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_signed_chat_work_event_binding_v1(uuid,uuid,uuid,text,text) TO service_role;

-- Exact form of the existing expired Chat claim reconciliation. A signed
-- worker may name only the saved request and claim in its approved event;
-- this path never sweeps the shift and never retries an uncertain outcome.
CREATE OR REPLACE FUNCTION public.reality_reconcile_exact_expired_chat_work_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $reconcile$
DECLARE b jsonb; h record; receipt jsonb; checked_at timestamptz;
 action constant text:='RECONCILE_EXACT_EXPIRED_SAVED_CHAT_WORK_NO_REPLAY';
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_WORK_RECONCILIATION_SERVICE_ROLE_ONLY';END IF;
 -- Lock the exact wake/release/work lease before re-reading its authoritative
 -- binding. No caller-provided message, owner, original or claim is trusted.
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
  AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run
  AND e.signal_next_action=action AND e.state='SHADOW_PENDING'
 FOR UPDATE OF e,a,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 b:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,action);
 IF b IS NULL OR coalesce(b->'approved_scope'->>'message_sha256','') !~ '^[a-f0-9]{64}$'
  OR b->>'source_receipt_sha256' IS DISTINCT FROM 'sha256:'||(b->'approved_scope'->>'message_sha256')
 THEN RETURN NULL;END IF;
 SELECT i.* INTO STRICT h FROM reality_internal.chat_work_handoffs_v1 i
 JOIN public.reality_chat_messages m ON m.id=i.message_id AND m.role='user'
  AND m.user_id=i.owner_id AND m.conversation_id=i.conversation_id AND m.request_id=i.request_id
 WHERE i.message_id=pg_catalog.split_part(b->>'source_ref',':',3)::uuid
 AND i.owner_id=(b->>'owner_id')::uuid AND i.shift_id=(b->>'shift_id')::uuid
 AND i.request_id::text=b->'approved_scope'->>'saved_chat_request_id'
 AND i.claim_id::text=b->'approved_scope'->>'saved_chat_claim_id'
 AND i.plan_fingerprint=b->'approved_scope'->>'plan_fingerprint'
 AND (i.development IS NULL OR i.development @> pg_catalog.jsonb_build_object('original_work_id',b->>'original_work_id',
  'source_sha256',b->'approved_scope'->>'message_sha256','original_job_completed',false,
  'installation_authorized',false,'production_changed',false))
 AND i.message_sha256=b->'approved_scope'->>'message_sha256'
 AND i.message_sha256=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(m.content,'UTF8')),'hex')
 AND i.status='CLAIMED' AND i.finalized_at IS NULL AND i.investigation IS NULL
 FOR UPDATE OF i;
 checked_at:=pg_catalog.clock_timestamp();
 IF h.claim_expires_at IS NULL OR h.claim_expires_at>=checked_at THEN RETURN NULL;END IF;
 receipt:=pg_catalog.jsonb_build_object('status','INCOMPLETE_PROVIDER_ATTEMPT_NO_AUTOMATIC_REPLAY',
  'failure_code','LEASE_EXPIRED_WITHOUT_DURABLE_RESULT','original_work_id',b->>'original_work_id',
  'message_id',h.message_id,'request_id',h.request_id,'claim_id',h.claim_id,'shift_id',h.shift_id,
  'event_id',p_event,'execution_authorized_by_chat',false,'installation_authorized',false,
  'independently_verified_code_repair',false,'job_settled',false);
 UPDATE reality_internal.chat_work_handoffs_v1
 SET status='PROVIDER_UNVERIFIED',finalized_at=checked_at,investigation=receipt
 WHERE message_id=h.message_id AND owner_id=h.owner_id AND shift_id=h.shift_id AND claim_id=h.claim_id
  AND status='CLAIMED' AND finalized_at IS NULL AND investigation IS NULL AND claim_expires_at<checked_at;
 IF NOT FOUND THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1
 SET state='SHADOW_OBSERVED',observed_at=checked_at
 WHERE event_id=p_event AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_run;
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_CHAT_RECONCILIATION_EVENT_DRIFT';END IF;
 RETURN receipt||pg_catalog.jsonb_build_object('status','EXACT_EXPIRED_SAVED_CHAT_WORK_RECONCILED_NO_REPLAY',
  'owner_id',h.owner_id,'wake_event_id',p_event,'durable_chat_goal_receipt_reobserved',true,
  'execution_authorized',false,'replay_authorized',false,'original_job_completed',false,
  'production_changed',false,'new_shift_started',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS OR invalid_text_representation THEN RETURN NULL;
END $reconcile$;
REVOKE ALL ON FUNCTION public.reality_reconcile_exact_expired_chat_work_v1(uuid,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_exact_expired_chat_work_v1(uuid,uuid,uuid,text) TO service_role;

-- Marshal an independently qualified, current signed wake into the existing
-- saved Chat draft builder. There is no ordinary shift sweep or provider write.
CREATE OR REPLACE FUNCTION reality_internal.lock_exact_saved_chat_development_action_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,action text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $saved_chat$
DECLARE b jsonb; h record; fence_deadline timestamptz;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 IF action IS NULL OR action NOT IN ('GENERATE_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_DRAFT',
  'PUBLISH_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_CANDIDATE','VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI') THEN RETURN NULL;END IF;
 SELECT least(a.expires_at,l.lease_expires_at) INTO fence_deadline FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run
  AND e.signal_next_action=action AND e.state='SHADOW_PENDING' AND a.expires_at>pg_catalog.clock_timestamp()
 FOR UPDATE OF e,a,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 b:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,action);
 IF b IS NULL OR coalesce(b->'approved_scope'->>'message_sha256','')!~'^[a-f0-9]{64}$'
 OR b->>'source_receipt_sha256' IS DISTINCT FROM 'sha256:'||(b->'approved_scope'->>'message_sha256')
 THEN RETURN NULL;END IF;
 SELECT i.message_id,i.owner_id,i.conversation_id,i.request_id,i.message_sha256,i.development INTO STRICT h
 FROM reality_internal.chat_work_handoffs_v1 i
 JOIN public.reality_chat_messages m ON m.id=i.message_id AND m.role='user'
  AND m.user_id=i.owner_id AND m.conversation_id=i.conversation_id AND m.request_id=i.request_id
 WHERE i.message_id=pg_catalog.split_part(b->>'source_ref',':',3)::uuid
  AND i.owner_id=(b->>'owner_id')::uuid AND i.shift_id=(b->>'shift_id')::uuid
  AND i.conversation_id::text=b->'approved_scope'->>'saved_chat_conversation_id'
  AND i.request_id::text=b->'approved_scope'->>'saved_chat_request_id'
  AND i.plan_fingerprint=b->'approved_scope'->>'plan_fingerprint'
  AND i.message_sha256=b->'approved_scope'->>'message_sha256'
  AND i.message_sha256=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(m.content,'UTF8')),'hex')
  AND i.development @> pg_catalog.jsonb_build_object('original_work_id',b->>'original_work_id',
   'source_ref',b->>'source_ref','source_sha256',i.message_sha256,'release_sha',p_sha,
   'original_job_completed',false,'installation_authorized',false,'production_changed',false)
 FOR UPDATE OF i;
 RETURN b||pg_catalog.jsonb_build_object('message_id',h.message_id,'request_id',h.request_id,
  'conversation_id',h.conversation_id,'message_sha256',h.message_sha256,'signed_expires_at',fence_deadline,'draft',h.development);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $saved_chat$;
REVOKE ALL ON FUNCTION reality_internal.lock_exact_saved_chat_development_action_v1(uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.lock_exact_saved_chat_development_action_v1(uuid,uuid,uuid,text,text) TO service_role;
CREATE OR REPLACE FUNCTION reality_internal.lock_exact_saved_chat_development_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $saved_draft$
 SELECT reality_internal.lock_exact_saved_chat_development_action_v1(p_event,p_run,p_lease,p_sha,'GENERATE_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_DRAFT')
$saved_draft$;
REVOKE ALL ON FUNCTION reality_internal.lock_exact_saved_chat_development_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.lock_exact_saved_chat_development_v1(uuid,uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_claim_exact_saved_chat_development_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $saved_claim$
DECLARE b jsonb; c jsonb; bounded_expiry timestamptz;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 b:=reality_internal.lock_exact_saved_chat_development_v1(p_event,p_run,p_lease,p_sha);
 IF b->'draft'->>'phase' IS DISTINCT FROM 'QUEUED' THEN RETURN NULL;END IF;
 c:=public.reality_claim_chat_new_development_signed_v3(p_sha,(b->>'owner_id')::uuid,
  (b->>'conversation_id')::uuid,(b->>'request_id')::uuid);
 IF c->>'status' IS DISTINCT FROM 'SIGNED_NEW_DEVELOPMENT_SOURCE_LEASED' THEN RETURN NULL;END IF;
 IF NOT coalesce(c @> pg_catalog.jsonb_build_object('message_id',b->'message_id','owner_id',b->'owner_id',
  'request_id',b->'request_id','conversation_id',b->'conversation_id','original_work_id',b->'original_work_id',
  'source_ref',b->'source_ref','message_sha256',b->'message_sha256','release_sha',p_sha),false)
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_DEVELOPMENT_CLAIM_SCOPE_DRIFT';END IF;
 bounded_expiry:=least((b->>'signed_expires_at')::timestamptz,(c->>'claim_expires_at')::timestamptz);
 IF c->>'claim_expires_at' IS NULL OR bounded_expiry<=pg_catalog.clock_timestamp()
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_DEVELOPMENT_LEASE_EXPIRED';END IF;
 -- Record the signed event beside the existing lease. The existing draft
 -- recorder retains it while persisting the candidate. No second lease.
 UPDATE reality_internal.chat_work_handoffs_v1 i SET development=i.development||
  pg_catalog.jsonb_build_object('signed_draft_event_id',p_event,'signed_draft_worker_run_id',p_run,
   'signed_draft_worker_lease_id',p_lease,'claim_expires_at',bounded_expiry)
 WHERE i.message_id::text=b->>'message_id' AND i.development->>'phase'='CLAIMED'
  AND i.development->>'claim_id'=c->>'claim_id';
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_DEVELOPMENT_LEASE_BINDING_FAILED';END IF;
 RETURN c||pg_catalog.jsonb_build_object('wake_event_id',p_event,'claim_expires_at',bounded_expiry);
END $saved_claim$;
REVOKE ALL ON FUNCTION public.reality_claim_exact_saved_chat_development_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_exact_saved_chat_development_v1(uuid,uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_ack_exact_saved_chat_development_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_candidate_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $saved_ack$
DECLARE b jsonb; d jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 IF coalesce(p_candidate_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 b:=reality_internal.lock_exact_saved_chat_development_v1(p_event,p_run,p_lease,p_sha);
 d:=b->'draft';
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object('phase','DRAFT_GENERATED','model_generated',true,
  'independent_ci_verified',false,'signed_draft_event_id',p_event,'signed_draft_worker_run_id',p_run,
  'signed_draft_worker_lease_id',p_lease),false)
 OR d->'evidence'->>'candidate_sha256' IS DISTINCT FROM p_candidate_sha256
 OR d->'evidence'->>'result' IS DISTINCT FROM 'MODEL_CANDIDATE_UNTESTED_NO_INSTALLATION'
 OR p_candidate_sha256 IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to((d->'candidate')::text,'UTF8')),'hex')
 THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_run;
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_DEVELOPMENT_EVENT_DRIFT';END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SAVED_CHAT_DEVELOPMENT_DRAFT_REOBSERVED',
  'wake_event_id',p_event,'owner_id',b->'owner_id','shift_id',b->'shift_id','original_work_id',b->'original_work_id',
  'candidate_sha256',p_candidate_sha256,'durable_chat_goal_receipt_reobserved',true,
  'independent_ci_verified',false,'execution_authorized',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false,'replay_authorized',false);
END $saved_ack$;
REVOKE ALL ON FUNCTION public.reality_ack_exact_saved_chat_development_v1(uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_ack_exact_saved_chat_development_v1(uuid,uuid,uuid,text,text) TO service_role;

-- Only a separately signed publication event may access a signed draft's
-- candidate. The draft receipt is lineage evidence, not publication authority.
CREATE OR REPLACE FUNCTION public.reality_read_exact_saved_chat_publish_candidate_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $publish_scope$
DECLARE b jsonb; d jsonb; digest text; expected_draft text;
 denied constant jsonb:='{"status":"NO_EXACT_SAVED_CHAT_PUBLICATION_SCOPE"}'::jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 b:=reality_internal.lock_exact_saved_chat_development_action_v1(p_event,p_run,p_lease,p_sha,
  'PUBLISH_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_CANDIDATE');
 d:=b->'draft';
 digest:=d->'evidence'->>'candidate_sha256';
 expected_draft:=d->>'signed_draft_event_id';
 IF b IS NULL OR b->'approved_scope'->>'candidate_publish_only' IS DISTINCT FROM 'true'
  OR coalesce(d->>'phase','') NOT IN ('DRAFT_GENERATED','PUBLISH_FENCED','CANDIDATE_STAGED')
  OR coalesce(digest,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(expected_draft,'')!~'^[a-f0-9-]{36}$'
  OR b->'approved_scope'->>'saved_chat_draft_event_id' IS DISTINCT FROM expected_draft
  OR b->'approved_scope'->>'saved_chat_candidate_sha256' IS DISTINCT FROM digest
  OR (d->>'phase' IN ('PUBLISH_FENCED','CANDIDATE_STAGED') AND d->>'signed_publish_event_id' IS DISTINCT FROM p_event::text)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=e.governed_wake_worker_run_id AND r.status='COMPLETED'
   WHERE e.event_id=expected_draft::uuid AND e.event_id<>p_event AND e.owner_id::text=b->>'owner_id'
   AND e.shift_id::text=b->>'shift_id' AND e.original_work_id=b->>'original_work_id' AND e.source_ref=b->>'source_ref'
   AND e.source_receipt_sha256='sha256:'||(b->>'message_sha256')
   AND e.signal_next_action='GENERATE_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_DRAFT'
   AND e.state='SHADOW_OBSERVED' AND e.observed_at IS NOT NULL AND r.finished_at>=e.observed_at)
 THEN RETURN denied;END IF;
 IF d->>'phase'<>'CANDIDATE_STAGED' AND digest IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to((d->'candidate')::text,'UTF8')),'hex') THEN RETURN denied;END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SIGNED_CHAT_NEW_DEVELOPMENT_CANDIDATE',
  'message_id',b->'message_id','request_id',b->'request_id','owner_id',b->'owner_id','conversation_id',b->'conversation_id',
  'source_sha256',b->'message_sha256','original_work_id',b->'original_work_id','phase',d->'phase',
  'candidate',d->'candidate','evidence',d->'evidence','release_sha',p_sha,'publish_event_id',p_event,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false,'new_shift_started',false);
EXCEPTION WHEN invalid_text_representation THEN RETURN denied;
END $publish_scope$;
REVOKE ALL ON FUNCTION public.reality_read_exact_saved_chat_publish_candidate_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_saved_chat_publish_candidate_v1(uuid,uuid,uuid,text) TO service_role;

-- One underlying atomic fence for the old and exact entry points. The
-- legacy caller cannot stage a candidate from the new signed-draft lane.
CREATE OR REPLACE FUNCTION reality_internal.fence_chat_new_development_publish_scoped_v1(
 p_message_id uuid,p_candidate_sha256 text,p_publish_event uuid,p_run uuid,p_lease uuid,p_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $publish_fence$
DECLARE i record; candidate jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 IF p_publish_event IS NOT NULL THEN
  candidate:=public.reality_read_exact_saved_chat_publish_candidate_v1(p_publish_event,p_run,p_lease,p_sha);
  IF candidate->>'status' IS DISTINCT FROM 'EXACT_SIGNED_CHAT_NEW_DEVELOPMENT_CANDIDATE'
   OR candidate->>'phase' IS DISTINCT FROM 'DRAFT_GENERATED'
   OR coalesce(p_candidate_sha256,'')!~'^sha256:[a-f0-9]{64}$'
   OR candidate->'evidence'->>'candidate_sha256' IS DISTINCT FROM p_candidate_sha256
  THEN RETURN '{"status":"NO_EXACT_SAVED_CHAT_PUBLICATION_SCOPE"}'::jsonb;END IF;
  p_message_id:=(candidate->>'message_id')::uuid;
 END IF;
 IF p_message_id IS NULL OR coalesce(p_candidate_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'CHAT_DEV_EXACT_CANDIDATE_REQUIRED';END IF;
 SELECT * INTO STRICT i FROM reality_internal.chat_work_handoffs_v1 WHERE message_id=p_message_id FOR UPDATE;
 IF i.development->>'phase' IS DISTINCT FROM 'DRAFT_GENERATED' OR
  i.development->'evidence'->>'candidate_sha256' IS DISTINCT FROM p_candidate_sha256 OR
  i.development->>'source_sha256' IS DISTINCT FROM i.message_sha256 OR
  i.development->'candidate'->>'base_sha' IS DISTINCT FROM i.development->>'release_sha' OR
  i.development->>'installation_authorized' IS DISTINCT FROM 'false' OR
  (i.development ? 'signed_draft_event_id') IS DISTINCT FROM (p_publish_event IS NOT NULL)
 THEN RAISE EXCEPTION 'CHAT_DEV_ONE_USE_PUBLISH_FENCE_DRIFT';END IF;
 UPDATE reality_internal.chat_work_handoffs_v1 SET development=development||pg_catalog.jsonb_build_object(
   'phase','PUBLISH_FENCED','publish_fenced_at',pg_catalog.clock_timestamp())||
   CASE WHEN p_publish_event IS NULL THEN '{}'::jsonb ELSE pg_catalog.jsonb_build_object('signed_publish_event_id',p_publish_event) END
 WHERE message_id=p_message_id AND development->>'phase'='DRAFT_GENERATED';
 IF NOT FOUND THEN RAISE EXCEPTION 'CHAT_DEV_FENCE_ATOMIC_LOST';END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_CHAT_DEVELOPMENT_PUBLISH_FENCED',
  'message_id',p_message_id,'original_work_id',i.development->>'original_work_id','candidate_sha256',p_candidate_sha256,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false,'new_shift_started',false);
END $publish_fence$;
REVOKE ALL ON FUNCTION reality_internal.fence_chat_new_development_publish_scoped_v1(uuid,text,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.fence_chat_new_development_publish_scoped_v1(uuid,text,uuid,uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_fence_chat_new_development_publish_v1(p_message_id uuid,p_candidate_sha256 text)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $legacy_fence$
 SELECT reality_internal.fence_chat_new_development_publish_scoped_v1(p_message_id,p_candidate_sha256,NULL,NULL,NULL,NULL)
$legacy_fence$;
REVOKE ALL ON FUNCTION public.reality_fence_chat_new_development_publish_v1(uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_fence_chat_new_development_publish_v1(uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_fence_exact_saved_chat_publish_candidate_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_candidate_sha256 text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $exact_publish_fence$
DECLARE result jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 IF p_event IS NULL THEN RETURN '{"status":"NO_EXACT_SAVED_CHAT_PUBLICATION_SCOPE"}'::jsonb;END IF;
 result:=reality_internal.fence_chat_new_development_publish_scoped_v1(NULL,p_candidate_sha256,p_event,p_run,p_lease,p_sha);
 RETURN result||pg_catalog.jsonb_build_object('publish_event_id',p_event);
END $exact_publish_fence$;
REVOKE ALL ON FUNCTION public.reality_fence_exact_saved_chat_publish_candidate_v1(uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_fence_exact_saved_chat_publish_candidate_v1(uuid,uuid,uuid,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_next_chat_new_development_candidate_v2()
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $legacy_candidates$
DECLARE i record;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 SELECT * INTO i FROM reality_internal.chat_work_handoffs_v1
 WHERE development->>'phase' IN ('DRAFT_GENERATED','PUBLISH_FENCED','CANDIDATE_STAGED')
  AND NOT(development ? 'signed_draft_event_id')
 ORDER BY created_at,message_id LIMIT 1;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_CHAT_NEW_DEVELOPMENT_CANDIDATE');END IF;
 IF i.development->>'source_sha256' IS DISTINCT FROM i.message_sha256 OR
   i.development->>'original_work_id' !~ '^work:[a-f0-9]{32}$' OR
   i.development->>'installation_authorized'<>'false' OR i.development->>'production_changed'<>'false'
 THEN RAISE EXCEPTION 'CHAT_DEV_STALE_OR_UNSCOPED_SOURCE';END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SIGNED_CHAT_NEW_DEVELOPMENT_CANDIDATE',
  'message_id',i.message_id,'request_id',i.request_id,'owner_id',i.owner_id,'conversation_id',i.conversation_id,
  'source_sha256',i.message_sha256,'original_work_id',i.development->>'original_work_id',
  'phase',i.development->>'phase','candidate',i.development->'candidate','evidence',i.development->'evidence',
  'release_sha',i.development->>'release_sha','installation_authorized',false,
  'original_job_completed',false,'production_changed',false,'new_shift_started',false);
END $legacy_candidates$;
REVOKE ALL ON FUNCTION public.reality_read_next_chat_new_development_candidate_v2() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_next_chat_new_development_candidate_v2() TO service_role;

CREATE OR REPLACE FUNCTION public.reality_ack_exact_saved_chat_candidate_staged_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_artifact_commit_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $publish_ack$
DECLARE c jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 IF coalesce(p_artifact_commit_sha,'')!~'^[a-f0-9]{40}$' THEN RETURN NULL;END IF;
 c:=public.reality_read_exact_saved_chat_publish_candidate_v1(p_event,p_run,p_lease,p_sha);
 IF c->>'status' IS DISTINCT FROM 'EXACT_SIGNED_CHAT_NEW_DEVELOPMENT_CANDIDATE'
  OR c->>'phase' IS DISTINCT FROM 'CANDIDATE_STAGED'
  OR c->'evidence'->>'artifact_commit_sha' IS DISTINCT FROM p_artifact_commit_sha
  OR c->'evidence'->>'provider_verified' IS DISTINCT FROM 'true'
  OR c->'evidence'->>'feature_acceptance_verified' IS DISTINCT FROM 'false'
 THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_run;
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_PUBLICATION_EVENT_DRIFT';END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SAVED_CHAT_CANDIDATE_STAGE_REOBSERVED',
  'wake_event_id',p_event,'owner_id',c->'owner_id','original_work_id',c->'original_work_id',
  'artifact_commit_sha',p_artifact_commit_sha,'durable_chat_goal_receipt_reobserved',true,'independent_ci_verified',false,
  'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
  'production_changed',false,'original_job_completed',false);
END $publish_ack$;
REVOKE ALL ON FUNCTION public.reality_ack_exact_saved_chat_candidate_staged_v1(uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_ack_exact_saved_chat_candidate_staged_v1(uuid,uuid,uuid,text,text) TO service_role;

-- The existing CI verifier may re-observe this staged candidate only when
-- a distinct signed action binds the exact artifact and its publisher.
CREATE OR REPLACE FUNCTION public.reality_read_exact_saved_chat_candidate_ci_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $ci_scope$
DECLARE b jsonb; d jsonb; published text; artifact text;
 denied constant jsonb:='{"status":"NO_EXACT_SAVED_CHAT_CANDIDATE_CI_SCOPE"}'::jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 b:=reality_internal.lock_exact_saved_chat_development_action_v1(p_event,p_run,p_lease,p_sha,
  'VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI');
 d:=b->'draft';
 published:=d->>'signed_publish_event_id';
 artifact:=d->'evidence'->>'artifact_commit_sha';
 IF b IS NULL OR b->'approved_scope'->>'candidate_ci_only' IS DISTINCT FROM 'true'
  OR d->>'phase' IS DISTINCT FROM 'CANDIDATE_STAGED' OR d->>'independent_ci_verified' IS DISTINCT FROM 'false'
  OR d->'evidence'->>'provider_verified' IS DISTINCT FROM 'true' OR d->'evidence'->>'feature_acceptance_verified' IS DISTINCT FROM 'false'
  OR coalesce(published,'')!~'^[a-f0-9-]{36}$' OR coalesce(artifact,'')!~'^[a-f0-9]{40}$'
  OR coalesce(d->'evidence'->>'candidate_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR b->'approved_scope'->>'saved_chat_publish_event_id' IS DISTINCT FROM published
  OR b->'approved_scope'->>'saved_chat_artifact_commit_sha' IS DISTINCT FROM artifact
  OR b->'approved_scope'->>'saved_chat_candidate_sha256' IS DISTINCT FROM d->'evidence'->>'candidate_sha256'
  OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=e.governed_wake_worker_run_id AND r.status='COMPLETED'
   WHERE e.event_id=published::uuid AND e.event_id<>p_event AND r.run_id<>p_run
   AND e.owner_id::text=b->>'owner_id' AND e.shift_id::text=b->>'shift_id'
   AND e.original_work_id=b->>'original_work_id' AND e.source_ref=b->>'source_ref'
   AND e.source_receipt_sha256='sha256:'||(b->>'message_sha256')
   AND e.signal_next_action='PUBLISH_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_CANDIDATE'
   AND e.state='SHADOW_OBSERVED' AND e.observed_at IS NOT NULL AND r.finished_at>=e.observed_at)
 THEN RETURN denied;END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SIGNED_CHAT_NEW_DEVELOPMENT_CANDIDATE',
  'message_id',b->'message_id','request_id',b->'request_id','owner_id',b->'owner_id','conversation_id',b->'conversation_id',
  'source_sha256',b->'message_sha256','original_work_id',b->'original_work_id','phase','CANDIDATE_STAGED',
  'candidate',NULL,'evidence',d->'evidence','release_sha',p_sha,'verification_event_id',p_event,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false,'new_shift_started',false);
EXCEPTION WHEN invalid_text_representation THEN RETURN denied;
END $ci_scope$;
REVOKE ALL ON FUNCTION public.reality_read_exact_saved_chat_candidate_ci_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_saved_chat_candidate_ci_v1(uuid,uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_exact_saved_chat_candidate_ci_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_commit_sha text,p_run_id bigint
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $ci_record$
DECLARE c jsonb; got jsonb; saved jsonb;
 denied constant jsonb:='{"status":"NO_EXACT_SAVED_CHAT_CANDIDATE_CI_SCOPE"}'::jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_DEV_SERVICE_ONLY';END IF;
 IF coalesce(p_commit_sha,'')!~'^[a-f0-9]{40}$' OR coalesce(p_run_id,0)<10000 THEN RETURN denied;END IF;
 c:=public.reality_read_exact_saved_chat_candidate_ci_v1(p_event,p_run,p_lease,p_sha);
 IF c->>'status' IS DISTINCT FROM 'EXACT_SIGNED_CHAT_NEW_DEVELOPMENT_CANDIDATE' OR
  c->'evidence'->>'artifact_commit_sha' IS DISTINCT FROM p_commit_sha THEN RETURN denied;END IF;
 got:=public.reality_record_chat_new_development_ci_v1((c->>'message_id')::uuid,p_commit_sha,p_run_id);
 IF NOT coalesce(got @> pg_catalog.jsonb_build_object(
  'status','CHAT_DEVELOPMENT_INDEPENDENT_SOURCE_SYNTAX_CI_VERIFIED','original_work_id',c->'original_work_id',
  'artifact_commit_sha',p_commit_sha,'ci_run_id',p_run_id,'ci_scope','SYNTAX_AND_SOURCE_IDENTITY_ONLY',
  'feature_acceptance_verified',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_CANDIDATE_CI_RECEIPT_DRIFT';END IF;
 SELECT i.development INTO STRICT saved FROM reality_internal.chat_work_handoffs_v1 i
 WHERE i.message_id::text=c->>'message_id' AND i.owner_id::text=c->>'owner_id'
  AND i.development->>'original_work_id'=c->>'original_work_id';
 IF NOT coalesce(saved @> pg_catalog.jsonb_build_object('phase','CI_VERIFIED','independent_ci_verified',true,
  'evidence',pg_catalog.jsonb_build_object('artifact_commit_sha',p_commit_sha,'independent_ci_run_id',p_run_id,
   'ci_scope','SYNTAX_AND_SOURCE_IDENTITY_ONLY','feature_acceptance_verified',false)),false)
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_CANDIDATE_CI_READBACK_UNVERIFIED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_run;
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_CANDIDATE_CI_EVENT_DRIFT';END IF;
 RETURN got||pg_catalog.jsonb_build_object('verification_event_id',p_event,'owner_id',c->'owner_id',
  'durable_chat_goal_receipt_reobserved',true,'execution_authorized',false,'replay_authorized',false);
END $ci_record$;
REVOKE ALL ON FUNCTION public.reality_record_exact_saved_chat_candidate_ci_v1(uuid,uuid,uuid,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_saved_chat_candidate_ci_v1(uuid,uuid,uuid,text,text,bigint) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_signed_chat_goal_event_scope_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $scope$
DECLARE b jsonb; c jsonb; a uuid;
BEGIN
 b:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,'VERIFY_EXACT_SIGNED_CHAT_FULL_GOAL');
 a:=(b->'approved_scope'->>'attempt_id')::uuid;
 IF a IS NULL OR b->'approved_scope'->>'quarantine_receipt_sha256' IS DISTINCT FROM b->>'source_receipt_sha256' THEN RETURN NULL;END IF;
 c:=reality_internal.read_signed_chat_goal_acceptance_scoped_v1((b->>'shift_id')::uuid,p_run,a);
 IF NOT coalesce(c @> pg_catalog.jsonb_build_object('status','SIGNED_CHAT_FULL_GOAL_ACCEPTANCE_ELIGIBLE',
  'owner_id',b->>'owner_id','shift_id',b->>'shift_id','attempt_id',a,'original_work_id',b->>'original_work_id',
  'source_ref',b->>'source_ref','quarantine_receipt_sha256',b->>'source_receipt_sha256',
  'original_job_completed',false,'installation_authorized',false,'production_changed',false),false) THEN RETURN NULL;END IF;
 RETURN c||(b-'approved_scope'-'source_receipt_sha256');
EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;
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
 IF coalesce(digest,'')!~'^sha256:[a-f0-9]{64}$' THEN RAISE EXCEPTION 'SIGNED_CHAT_EXACT_GOAL_RECEIPT_MISSING';END IF;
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

CREATE OR REPLACE FUNCTION reality_internal.record_chat_development_goal_gap_scoped_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v record; bound jsonb; message_uid uuid; v_receipt text; v_next text; v_compatible boolean;
begin
 if current_user<>'service_role' then
  raise exception 'CHAT_GOAL_GAP_SIGNED_WORKER_SERVICE_ONLY';
 end if;
 if p_event is not null or p_run is not null or p_lease is not null or p_sha is not null then
  bound:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,'RECORD_EXACT_SIGNED_CHAT_GOAL_GAP');
  if bound is null
   or coalesce(bound->'approved_scope'->>'message_sha256','') !~ '^[a-f0-9]{64}$'
   or 'sha256:'||(bound->'approved_scope'->>'message_sha256') is distinct from bound->>'source_receipt_sha256'
   or coalesce(bound->'approved_scope'->>'saved_chat_ci_event_id','') !~ '^[a-f0-9-]{36}$'
   or coalesce(bound->'approved_scope'->>'saved_chat_ci_run_id','') !~ '^[1-9][0-9]{4,}$'
   or coalesce(bound->'approved_scope'->>'saved_chat_artifact_commit_sha','') !~ '^[a-f0-9]{40}$'
  then raise exception 'EXACT_SIGNED_CHAT_GOAL_GAP_SCOPE_REQUIRED';end if;
  message_uid:=pg_catalog.split_part(bound->>'source_ref',':',3)::uuid;
 end if;
 select h.* into v
 from reality_internal.chat_work_handoffs_v1 h
 join public.reality_chat_messages m on
  m.id=h.message_id and m.user_id=h.owner_id and
  m.conversation_id=h.conversation_id and m.request_id=h.request_id
 where m.role='user' and pg_catalog.length(m.content)>=50 and
  (bound IS NULL OR (h.owner_id=(bound->>'owner_id')::uuid AND h.message_id=message_uid
   AND h.development->>'original_work_id'=bound->>'original_work_id'
   AND h.shift_id::text=bound->>'shift_id'
   AND h.plan_fingerprint=bound->'approved_scope'->>'plan_fingerprint'
   AND h.conversation_id::text=bound->'approved_scope'->>'saved_chat_conversation_id'
   AND h.request_id::text=bound->'approved_scope'->>'saved_chat_request_id'
   AND 'sha256:'||h.message_sha256=bound->>'source_receipt_sha256'
   AND h.message_sha256=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(m.content,'UTF8')),'hex')
   AND h.development->'evidence'->>'artifact_commit_sha'=bound->'approved_scope'->>'saved_chat_artifact_commit_sha'
   AND h.development->'evidence'->>'independent_ci_run_id'=bound->'approved_scope'->>'saved_chat_ci_run_id'
   AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ci
    JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=ci.governed_wake_worker_run_id AND r.status='COMPLETED'
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
     AND w.release_claim_id=ci.release_continuation_claim_id AND w.owner_id=ci.owner_id AND w.shift_id=ci.shift_id
     AND ci.signal_next_action=ANY(w.registered_capabilities)
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
     AND l.released_at>=r.finished_at AND r.finished_at<=l.lease_expires_at
    WHERE ci.event_id::text=bound->'approved_scope'->>'saved_chat_ci_event_id'
     AND ci.owner_id=h.owner_id AND ci.shift_id=h.shift_id AND ci.original_work_id=bound->>'original_work_id'
     AND ci.source_ref=bound->>'source_ref' AND ci.source_receipt_sha256=bound->>'source_receipt_sha256'
     AND ci.signal_next_action='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
     AND ci.state='SHADOW_OBSERVED' AND ci.observed_at IS NOT NULL AND r.finished_at>=ci.observed_at
     AND r.run_id<>p_run))) and
  h.development->>'version'='reality-chat-new-development-v1' and
  h.development->>'source_sha256'=h.message_sha256 and
  h.development->>'original_work_id' ~ '^work:[a-f0-9]{32}$' and
  pg_catalog.length(h.development->>'objective')>=8 and
  h.development->>'phase'='CI_VERIFIED' and
  h.development->>'independent_ci_verified'='true' and
  h.development->'evidence'->>'ci_scope'='SYNTAX_AND_SOURCE_IDENTITY_ONLY' and
  h.development->'evidence'->>'independent_ci_run_id' ~ '^[1-9][0-9]{4,}$' and
  h.development->'evidence'->>'artifact_commit_sha' ~ '^[a-f0-9]{40}$' and
  h.development->'evidence'->>'feature_acceptance_verified'='false' and
  h.development->>'installation_authorized'='false' and
  h.development->>'original_job_completed'='false' and
  h.development->>'production_changed'='false' and
  not (h.development->'evidence' ? 'goal_gap_receipt_sha256')
 order by h.created_at,h.message_id limit 1
 for update of h skip locked;
 if not found then
  return pg_catalog.jsonb_build_object(
   'status','NO_UNRECORDED_SIGNED_CHAT_GOAL_ACCEPTANCE_GAP',
   'original_job_completed',false,'installation_authorized',false,
   'production_changed',false,'new_shift_started',false);
 end if;
 select exists(select 1 from reality_internal.riley_unattended_repair_originals_v1 r
  where r.original_work_id=v.development->>'original_work_id' and
   r.owner_id=v.owner_id) into v_compatible;
 v_next:=case when not v_compatible
  then 'INDEPENDENT_FULL_GOAL_FEATURE_TEST_AND_COMPATIBLE_SAME_ORIGINAL_INSTALL_ADAPTER_REQUIRED'
  else 'INDEPENDENT_FULL_GOAL_FEATURE_TEST_REQUIRED_BEFORE_EXACT_OWNER_INSTALL'
  end;
 v_receipt:='sha256:'||pg_catalog.encode(extensions.digest(
  v.message_id::text||':'||v.owner_id::text||':'||
  v.message_sha256||':'||(v.development->>'original_work_id')||':'||
  (v.development->'evidence'->>'artifact_commit_sha')||':'||
  (v.development->'evidence'->>'independent_ci_run_id')||':'||
  'FEATURE_ACCEPTANCE_NOT_YET_PROVEN:'||v_next,'sha256'),'hex');
 update reality_internal.chat_work_handoffs_v1
 set development=pg_catalog.jsonb_set(development,'{evidence}',
   (development->'evidence')||pg_catalog.jsonb_build_object(
    'goal_gap_receipt_sha256',v_receipt,
    'goal_gap_status','FULL_ORIGINAL_GOAL_ACCEPTANCE_PROOF_MISSING',
    'goal_gap_next_action',v_next,
    'goal_gap_recorded_at',clock_timestamp(),
    'goal_gap_same_original_work_id',v.development->>'original_work_id',
    'goal_gap_source_sha256',v.message_sha256,
    'goal_gap_syntax_ci_run_id',
      (v.development->'evidence'->>'independent_ci_run_id')::bigint,
    'goal_gap_independent_feature_test_verified',false,
    'goal_gap_compatible_install_lineage',v_compatible),true)
 where message_id=v.message_id
  and development->>'phase'='CI_VERIFIED'
  and not (development->'evidence' ? 'goal_gap_receipt_sha256');
 if not found then
  raise exception 'CHAT_GOAL_GAP_EXACT_ONCE_RACE';
 end if;
 return pg_catalog.jsonb_build_object(
  'status','CHAT_DEVELOPMENT_GOAL_GAP_SOURCE_BOUND_RECEIPTED',
  'owner_id',v.owner_id,'message_id',v.message_id,
  'original_work_id',v.development->>'original_work_id',
  'receipt_sha256',v_receipt,'next_action',v_next,
  'source_sha256',v.message_sha256,
  'independent_ci_run_id',
    (v.development->'evidence'->>'independent_ci_run_id')::bigint,
  'feature_acceptance_verified',false,
  'original_job_completed',false,'installation_authorized',false,
  'production_changed',false,'new_shift_started',false);
end; $function$;

REVOKE ALL ON FUNCTION reality_internal.record_chat_development_goal_gap_scoped_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.record_chat_development_goal_gap_scoped_v1(uuid,uuid,uuid,text) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_record_next_chat_development_goal_gap_v1()
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $old$
 SELECT reality_internal.record_chat_development_goal_gap_scoped_v1(NULL,NULL,NULL,NULL)
$old$;
CREATE OR REPLACE FUNCTION public.reality_record_exact_signed_chat_goal_gap_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $write$
DECLARE o jsonb; actual text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_GOAL_GAP_SIGNED_WORKER_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
  AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.signal_next_action='RECORD_EXACT_SIGNED_CHAT_GOAL_GAP'
  AND e.state='SHADOW_PENDING' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 o:=reality_internal.record_chat_development_goal_gap_scoped_v1(p_event,p_run,p_lease,p_sha);
 IF o->>'status' IS DISTINCT FROM 'CHAT_DEVELOPMENT_GOAL_GAP_SOURCE_BOUND_RECEIPTED' THEN RETURN o;END IF;
 SELECT h.development->'evidence'->>'goal_gap_receipt_sha256' INTO STRICT actual
 FROM reality_internal.chat_work_handoffs_v1 h WHERE h.message_id=(o->>'message_id')::uuid
  AND h.owner_id=(o->>'owner_id')::uuid AND h.development->>'original_work_id'=o->>'original_work_id';
 IF actual IS NULL OR actual IS DISTINCT FROM o->>'receipt_sha256' THEN RAISE EXCEPTION 'EXACT_CHAT_GOAL_GAP_READBACK_REQUIRED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_CHAT_GOAL_GAP_EVENT_DRIFT';END IF;
 RETURN o||pg_catalog.jsonb_build_object('wake_event_id',p_event,'durable_chat_goal_receipt_reobserved',true);
END $write$;
REVOKE ALL ON FUNCTION public.reality_record_exact_signed_chat_goal_gap_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_signed_chat_goal_gap_v1(uuid,uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.claim_signed_chat_target_review_scoped_v1(p_worker_run_id uuid,p_event uuid,p_lease uuid,p_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare q reality_internal.genuine_capability_queue_v1%rowtype;
 h record; run record; v_review_id uuid;
 expected_roots jsonb; bound jsonb; expired jsonb; failure jsonb; retry_count integer; failure_digest text;
begin
 if current_user<>'service_role' or p_worker_run_id is null then
  raise exception 'CHAT_RECOVERY_INDEPENDENT_SIGNED_REVIEWER_REQUIRED';end if;
 select * into run from reality_internal.signed_worker_actual_runs_v1
 where run_id=p_worker_run_id and status='STARTED'
 and started_at>clock_timestamp()-interval '3 minutes';
 if run.run_id is null then
  raise exception 'CHAT_RECOVERY_INDEPENDENT_WORKER_RUN_UNVERIFIED';end if;
 expected_roots:=pg_catalog.jsonb_build_array(
    'api/reality/governed-employee-shift-worker.js',
    'api/reality/generalized-original-install-review.js',
    'api/reality/generalized-owner-install-approval.js');
 if p_event is not null or p_lease is not null or p_sha is not null then
  bound:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_worker_run_id,p_lease,p_sha,
   'INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET');
  if bound is null or bound->'approved_scope'->>'candidate_sha256' is distinct from bound->>'source_receipt_sha256'
  then raise exception 'EXACT_CHAT_TARGET_REVIEW_SCOPE_UNVERIFIED';end if;
 end if;
 select * into q from reality_internal.genuine_capability_queue_v1
 where source_kind='SIGNED_CHAT_DEVELOPMENT_RECOVERY'
  and (phase='SIGNED_CHAT_RECOVERY_DRAFT_GENERATED' OR (bound IS NOT NULL
   and phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEW_CLAIMED' and quarantine_receipt_sha256 IS NULL
   and (qualification_receipt->'target_review_lease'->>'expires_at')::timestamptz<run.started_at
   and qualification_receipt->'target_review_lease'->>'signed_worker_run_id'<>p_worker_run_id::text
   and qualification_receipt->'target_review_lease'->>'review_id'~'^[a-f0-9-]{36}$'
   and EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 prior_run
    WHERE prior_run.run_id::text=qualification_receipt->'target_review_lease'->>'signed_worker_run_id')))
  and (bound is null or (trigger_id=(bound->'approved_scope'->>'attempt_id')::uuid
   and owner_id=(bound->>'owner_id')::uuid and original_work_id=bound->>'original_work_id'
   and source_ref=bound->>'source_ref' and qualified_candidate->>'candidate_sha256'=bound->>'source_receipt_sha256'))
  and updated_at<run.started_at
  and recovery_spec->'source_relevance_roots'=expected_roots
  and recovery_spec_sha256='sha256:'||
    pg_catalog.encode(extensions.digest(recovery_spec::text,'sha256'),'hex')
  and qualified_candidate->>'spec_sha256'=recovery_spec_sha256
  and qualified_candidate->>'blocker_receipt_sha256'=blocker_receipt_sha256
  and qualified_candidate->>'original_work_id'=original_work_id
  and qualified_candidate->>'candidate_sha256'='sha256:'||
    pg_catalog.encode(extensions.digest(
      (qualified_candidate-'candidate_sha256')::text,'sha256'),'hex')
 order by updated_at,trigger_id limit 1 for update skip locked;
 if q.trigger_id is null then
  return pg_catalog.jsonb_build_object(
  'status','NO_SIGNED_CHAT_RECOVERY_CANDIDATE_TARGET_REVIEW_READY','owner_id',bound->'owner_id',
  'installation_authorized',false,'original_job_completed',false,
  'production_changed',false,'new_shift_started',false);end if;
 select w.* into h from reality_internal.chat_work_handoffs_v1 w
 join public.reality_chat_messages m on m.id=w.message_id
  and m.role='user' and m.user_id=w.owner_id and
  m.conversation_id=w.conversation_id and m.request_id=w.request_id
 where w.message_id=q.source_message_id and w.owner_id=q.owner_id
  and w.conversation_id=q.conversation_id
  and w.message_sha256=q.source_sha256 and
  w.message_sha256=pg_catalog.encode(pg_catalog.sha256(
    pg_catalog.convert_to(m.content,'UTF8')),'hex')
  and w.development->>'phase'='CI_VERIFIED'
  and w.development->>'original_work_id'=q.original_work_id
  and w.development->'evidence'->>'goal_gap_receipt_sha256'=q.blocker_receipt_sha256
  and w.development->>'installation_authorized'='false'
  and w.development->>'original_job_completed'='false'
  and w.development->>'production_changed'='false';
 if h.message_id is null then
  raise exception 'CHAT_RECOVERY_TARGET_REVIEW_ORIGINAL_DRIFT';end if;
 -- A fresh signed wake may take over only the single expired evidence-only
 -- review it names. This leaves the immutable candidate and its history
 -- in place, fences the old review id, and never changes provider authority.
 if q.phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEW_CLAIMED' then
  expired:=q.qualification_receipt->'target_review_lease';
  retry_count:=coalesce((q.qualification_receipt->>'target_review_retry_count')::integer,0)+1;
  failure:=pg_catalog.jsonb_build_object(
   'schema','reality-independent-chat-recovery-review-expiry-v1','original_work_id',q.original_work_id,
   'trigger_id',q.trigger_id,'source_sha256',q.source_sha256,'blocker_receipt_sha256',q.blocker_receipt_sha256,
   'candidate_sha256',q.qualified_candidate->>'candidate_sha256','expired_review_id',expired->'review_id',
   'expired_worker_run_id',expired->'signed_worker_run_id','reconciliation_run_id',p_worker_run_id,
   'wake_event_id',p_event,'failure_code','EXPIRED_PROVIDER_REVIEW_WITHOUT_VERDICT','retry_count',retry_count,
   'next_phase',case when retry_count<2 then 'SIGNED_CHAT_RECOVERY_TARGET_REVIEW_CLAIMED'
    else 'SIGNED_CHAT_RECOVERY_TARGET_REVIEW_UNVERIFIED' end,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false);
  failure_digest:='sha256:'||pg_catalog.encode(extensions.digest(failure::text,'sha256'),'hex');
  q.qualification_receipt:=q.qualification_receipt||pg_catalog.jsonb_build_object(
   'target_review_retry_count',retry_count,'target_review_failure_receipt_sha256',failure_digest,
   'target_review_last_failure',failure,'target_review_failure_history',
   coalesce(q.qualification_receipt->'target_review_failure_history','[]'::jsonb)||pg_catalog.jsonb_build_array(failure),
   'target_review_next_action',case when retry_count<2 then 'INDEPENDENT_REVIEW_ON_CURRENT_EXACT_SIGNED_WAKE'
    else 'STRUCTURED_PROVIDER_OR_SOURCE_ESCALATION_REQUIRED' end);
  if retry_count>=2 then
   update reality_internal.genuine_capability_queue_v1 set phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEW_UNVERIFIED',
    qualification_receipt=q.qualification_receipt,updated_at=clock_timestamp() where trigger_id=q.trigger_id;
   return pg_catalog.jsonb_build_object('status','SIGNED_CHAT_RECOVERY_REVIEW_ESCALATION_REQUIRED',
    'trigger_id',q.trigger_id,'owner_id',q.owner_id,'original_work_id',q.original_work_id,'failure_receipt_sha256',failure_digest,
    'installation_authorized',false,'original_job_completed',false,'production_changed',false);
  end if;
 end if;
 v_review_id:=pg_catalog.gen_random_uuid();
 update reality_internal.genuine_capability_queue_v1
 set phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEW_CLAIMED',
  qualification_receipt=coalesce(q.qualification_receipt,'{}'::jsonb)||
   pg_catalog.jsonb_build_object('target_review_lease',pg_catalog.jsonb_build_object(
    'review_id',v_review_id,'signed_worker_run_id',p_worker_run_id,
    'source_claim_id',q.claim_id,'review_started_at',clock_timestamp(),
    'expires_at',clock_timestamp()+interval '3 minutes')),
  updated_at=clock_timestamp()
 where trigger_id=q.trigger_id
 and phase=q.phase;
 if not found then raise exception 'CHAT_RECOVERY_REVIEW_CONCURRENT_CLAIM_DRIFT';end if;
 return pg_catalog.jsonb_build_object(
  'status','SIGNED_CHAT_RECOVERY_INDEPENDENT_TARGET_REVIEW_LEASED',
  'trigger_id',q.trigger_id,'owner_id',q.owner_id,
  'original_work_id',q.original_work_id,'source_message_id',q.source_message_id,
  'source_ref',q.source_ref,'source_sha256',q.source_sha256,
  'blocker_receipt_sha256',q.blocker_receipt_sha256,
  'spec_sha256',q.recovery_spec_sha256,
  'candidate_sha256',q.qualified_candidate->>'candidate_sha256',
  'target_path',q.qualified_candidate->>'target_path',
  'base_sha',q.qualified_candidate->>'base_sha',
  'source_blob_sha',q.qualified_candidate->>'source_blob_sha',
  'source_entrypoints',expected_roots,
  'review_id',v_review_id,'worker_run_id',p_worker_run_id,
  'source_installed',false,'feature_acceptance_verified',false,
  'installation_authorized',false,'original_job_completed',false,
  'production_changed',false,'new_shift_started',false);
end $function$;

CREATE OR REPLACE FUNCTION public.reality_claim_next_signed_chat_recovery_target_review_v1(p_worker_run_id uuid)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $old$
 SELECT reality_internal.claim_signed_chat_target_review_scoped_v1(p_worker_run_id,NULL,NULL,NULL)
$old$;
CREATE OR REPLACE FUNCTION public.reality_claim_exact_signed_chat_target_review_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $write$
DECLARE o jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_RECOVERY_INDEPENDENT_SIGNED_REVIEWER_REQUIRED';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING'
  AND e.signal_next_action='INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 o:=reality_internal.claim_signed_chat_target_review_scoped_v1(p_run,p_event,p_lease,p_sha);
 RETURN o||pg_catalog.jsonb_build_object('wake_event_id',p_event);
END $write$;
CREATE OR REPLACE FUNCTION public.reality_ack_exact_signed_chat_target_review_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_attempt uuid,p_receipt text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $ack$
DECLARE b jsonb; q record;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_RECOVERY_INDEPENDENT_SIGNED_REVIEWER_REQUIRED';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 b:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,
  'INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET');
 IF b IS NULL OR b->'approved_scope'->>'attempt_id' IS DISTINCT FROM p_attempt::text THEN RETURN NULL;END IF;
 -- A NULL receipt is permitted only for exact reconciliation after a lost
 -- verdict write response. Recompute the stored proof; never repeat the write.
 SELECT trigger_id,original_work_id,qualified_candidate,qualification_receipt INTO STRICT q
 FROM reality_internal.genuine_capability_queue_v1
 WHERE trigger_id=p_attempt AND owner_id=(b->>'owner_id')::uuid AND original_work_id=b->>'original_work_id'
  AND source_ref=b->>'source_ref' AND phase IN ('SIGNED_CHAT_RECOVERY_TARGET_REVIEWED','SIGNED_CHAT_RECOVERY_RELEVANCE_REJECTED')
  AND qualification_receipt->>'target_review_receipt_sha256'=
   'sha256:'||pg_catalog.encode(extensions.digest((qualification_receipt->'target_review')::text,'sha256'),'hex')
  AND (p_receipt IS NULL OR qualification_receipt->>'target_review_receipt_sha256'=p_receipt)
  AND qualification_receipt#>>'{target_review,review_worker_run_id}'=p_run::text
  AND qualification_receipt#>>'{target_review,review_id}'=qualification_receipt#>>'{target_review_lease,review_id}'
  AND qualification_receipt#>>'{target_review,owner_id}'=b->>'owner_id'
  AND qualification_receipt#>>'{target_review,original_work_id}'=b->>'original_work_id'
  AND qualification_receipt#>>'{target_review,trigger_id}'=p_attempt::text
  AND qualification_receipt#>>'{target_review,candidate_sha256}'=b->>'source_receipt_sha256'
  AND qualification_receipt#>>'{target_review,target_in_graph}'=CASE
   WHEN phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEWED' THEN 'true' ELSE 'false' END
  AND qualification_receipt->'target_review' @>
   '{"schema":"reality-independent-signed-chat-target-review-v1","installation_authorized":false,"production_changed":false,"original_job_completed":false,"full_goal_accepted":false}'::jsonb
  AND qualified_candidate->>'candidate_sha256'=b->>'source_receipt_sha256'
 FOR UPDATE;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_SIGNED_CHAT_TARGET_REVIEW_WAKE_DRIFT';END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SIGNED_CHAT_TARGET_REVIEW_RECEIPT_REOBSERVED',
  'wake_event_id',p_event,'trigger_id',q.trigger_id,'original_work_id',q.original_work_id,
  'review_receipt_sha256',q.qualification_receipt->>'target_review_receipt_sha256',
  'candidate_sha256',q.qualified_candidate->>'candidate_sha256',
  'review_id',q.qualification_receipt#>>'{target_review,review_id}',
  'provider_source_tree_sha',q.qualification_receipt#>>'{target_review,tree_sha}',
  'target_in_graph',q.qualification_receipt#>'{target_review,target_in_graph}',
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS THEN RETURN NULL;
END $ack$;
REVOKE ALL ON FUNCTION reality_internal.claim_signed_chat_target_review_scoped_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.claim_signed_chat_target_review_scoped_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_claim_exact_signed_chat_target_review_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_exact_signed_chat_target_review_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_ack_exact_signed_chat_target_review_v1(uuid,uuid,uuid,text,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_ack_exact_signed_chat_target_review_v1(uuid,uuid,uuid,text,uuid,text) TO service_role;

-- The exact signed target review can exhaust its own review budget. Record
-- that failure as an investigation obligation instead of treating it as a
-- successful review or scanning unrelated attempts for work.
CREATE OR REPLACE FUNCTION public.reality_ack_exact_signed_chat_review_escalation_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_attempt uuid,p_failure text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $escalation$
DECLARE b jsonb; o jsonb; incident record; q record;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CHAT_REVIEW_INCIDENT_SIGNED_SERVICE_REQUIRED'; END IF;
 IF p_attempt IS NULL OR coalesce(p_failure,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING'
  AND e.signal_next_action='INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL; END IF;
 b:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,
  'INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET');
 IF b IS NULL OR b->'approved_scope'->>'attempt_id' IS DISTINCT FROM p_attempt::text THEN RETURN NULL; END IF;
 SELECT g.* INTO STRICT q FROM reality_internal.genuine_capability_queue_v1 g
 WHERE g.trigger_id=p_attempt AND g.owner_id::text=b->>'owner_id'
  AND g.original_work_id=b->>'original_work_id' AND g.source_ref=b->>'source_ref'
  AND g.phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEW_UNVERIFIED'
  AND g.qualification_receipt->>'target_review_retry_count'='2'
  AND g.qualification_receipt->>'target_review_failure_receipt_sha256'=p_failure
  AND g.qualified_candidate->>'candidate_sha256'=b->>'source_receipt_sha256'
 FOR UPDATE OF g;
 o:=reality_internal.observe_signed_chat_review_incident_scoped_v1((b->>'shift_id')::uuid,p_run,p_attempt,p_failure);
 IF o->>'status' IS DISTINCT FROM 'SIGNED_CHAT_REVIEW_INCIDENTS_OBSERVED' THEN RETURN NULL; END IF;
 SELECT i.incident_id,i.evidence_sha256,i.shift_id INTO STRICT incident
 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE i.owner_id::text=b->>'owner_id' AND i.shift_id::text=b->>'shift_id'
  AND i.kind='SIGNED_CHAT_RECOVERY_REVIEW_STALLED' AND i.source_claim_id=q.claim_id
  AND i.source_evidence @> pg_catalog.jsonb_build_object('trigger_id',p_attempt,
   'original_work_id',b->>'original_work_id','source_ref',b->>'source_ref','failure_receipt_sha256',p_failure,
   'investigation_only',true,'root_cause_verified',false,'original_job_completed',false,
   'installation_authorized',false,'production_changed',false)
  AND i.evidence_sha256='sha256:'||pg_catalog.encode(extensions.digest(i.source_evidence::text,'sha256'),'hex');
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'SIGNED_CHAT_REVIEW_OBSERVATION_WAKE_DRIFT'; END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SIGNED_CHAT_REVIEW_STALL_OBSERVED',
  'wake_event_id',p_event,'worker_run_id',p_run,'shift_id',incident.shift_id,
  'original_work_id',b->>'original_work_id','source_ref',b->>'source_ref','trigger_id',p_attempt,
  'failure_receipt_sha256',p_failure,'incident_id',incident.incident_id,'evidence_sha256',incident.evidence_sha256,
  'durable_chat_goal_receipt_reobserved',true,'investigation_only',true,'replay_authorized',false,
  'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $escalation$;
REVOKE ALL ON FUNCTION public.reality_ack_exact_signed_chat_review_escalation_v1(uuid,uuid,uuid,text,uuid,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_ack_exact_signed_chat_review_escalation_v1(uuid,uuid,uuid,text,uuid,text)
 TO service_role;


-- Prefer the exact investigated, independently qualified reentry over a
-- generic retry. These wrappers are read/metadata only for one signed event.
CREATE OR REPLACE FUNCTION public.reality_read_exact_signed_chat_model_rejection_reentry_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $reentry_read$
DECLARE b jsonb; q record; source_evidence jsonb; exact_scope jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_REJECTION_REENTRY_SERVICE_ONLY';END IF;
 b:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,
  'GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT');
 IF b IS NULL OR NOT coalesce(b->'approved_scope' @> '{"chat_recovery_draft_only":true}'::jsonb,false)
  OR b->'approved_scope'->>'recovery_spec_sha256' IS DISTINCT FROM b->>'source_receipt_sha256' THEN RETURN NULL;END IF;
 SELECT g.trigger_id,g.phase,g.owner_id,g.original_work_id INTO STRICT q
 FROM reality_internal.genuine_capability_queue_v1 g
 WHERE g.trigger_id::text=b->'approved_scope'->>'attempt_id'
  AND g.owner_id=(b->>'owner_id')::uuid AND g.original_work_id=b->>'original_work_id'
  AND g.source_ref=b->>'source_ref' AND g.recovery_spec_sha256=b->>'source_receipt_sha256'
  AND g.source_kind='SIGNED_CHAT_DEVELOPMENT_RECOVERY';
 IF q.phase<>'SIGNED_CHAT_RECOVERY_MODEL_REJECTED' THEN
  RETURN pg_catalog.jsonb_build_object('status','NO_INDEPENDENTLY_INVESTIGATED_SIGNED_MODEL_REJECTION_DUE');
 END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
  WHERE i.owner_id=q.owner_id AND i.shift_id=(b->>'shift_id')::uuid
   AND i.kind='SIGNED_CHAT_RECOVERY_MODEL_REJECTED'
   AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
   AND i.source_evidence->>'trigger_id'=q.trigger_id::text
   AND i.source_evidence->>'original_work_id'=q.original_work_id)
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_INDEPENDENTLY_INVESTIGATED_SIGNED_MODEL_REJECTION_DUE');END IF;
 source_evidence:=reality_internal.signed_chat_model_rejection_evidence_v1(q.trigger_id,(b->>'shift_id')::uuid);
 IF source_evidence IS NULL THEN
  RETURN pg_catalog.jsonb_build_object('status','EXACT_SIGNED_MODEL_REJECTION_REENTRY_UNVERIFIED_NO_REPLAY');END IF;
 exact_scope:=public.reality_read_signed_chat_model_rejection_reentry_v1((b->>'shift_id')::uuid,p_run,p_sha);
 IF exact_scope->>'status' IS DISTINCT FROM 'SIGNED_CHAT_REJECTED_ORIGINAL_REENTRY_INDEPENDENT_CI_DUE'
  OR exact_scope->>'trigger_id' IS DISTINCT FROM q.trigger_id::text
  OR exact_scope->>'owner_id' IS DISTINCT FROM q.owner_id::text
  OR exact_scope->>'original_work_id' IS DISTINCT FROM q.original_work_id
  OR exact_scope->>'spec_sha256' IS DISTINCT FROM b->>'source_receipt_sha256'
 THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_SIGNED_MODEL_REJECTION_REENTRY_UNVERIFIED_NO_REPLAY');END IF;
 RETURN exact_scope||pg_catalog.jsonb_build_object('wake_event_id',p_event);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS THEN RETURN NULL;
END $reentry_read$;
CREATE OR REPLACE FUNCTION public.reality_reenter_exact_signed_chat_model_rejection_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_trigger_id uuid,p_ci_proof jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $reentry_write$
DECLARE scope jsonb; result jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_REJECTION_REENTRY_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING'
  AND e.signal_next_action='GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 scope:=public.reality_read_exact_signed_chat_model_rejection_reentry_v1(p_event,p_run,p_lease,p_sha);
 IF scope->>'status' IS DISTINCT FROM 'SIGNED_CHAT_REJECTED_ORIGINAL_REENTRY_INDEPENDENT_CI_DUE'
  OR scope->>'trigger_id' IS DISTINCT FROM p_trigger_id::text THEN RETURN NULL;END IF;
 result:=public.reality_reenter_signed_chat_model_rejection_v1(
  (scope->>'shift_id')::uuid,p_run,p_trigger_id,p_sha,p_ci_proof);
 IF result->>'status' IS DISTINCT FROM 'SIGNED_MODEL_REJECTION_INDEPENDENTLY_QUALIFIED_SAME_ORIGINAL_REENTERED'
  OR result->>'original_work_id' IS DISTINCT FROM scope->>'original_work_id'
  OR result->>'trigger_id' IS DISTINCT FROM scope->>'trigger_id'
  OR result->>'investigation_receipt_sha256' IS DISTINCT FROM scope->>'investigation_receipt_sha256'
  OR NOT coalesce(result @> '{"new_original_admitted":false,"new_shift_started":false,
   "installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
 THEN RAISE EXCEPTION 'EXACT_SIGNED_MODEL_REJECTION_REENTRY_RECEIPT_UNVERIFIED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_SIGNED_MODEL_REJECTION_REENTRY_EVENT_DRIFT';END IF;
 RETURN result||pg_catalog.jsonb_build_object('wake_event_id',p_event,'durable_chat_goal_receipt_reobserved',true,
  'execution_authorized',false,'replay_authorized',false);
END $reentry_write$;
REVOKE ALL ON FUNCTION public.reality_read_exact_signed_chat_model_rejection_reentry_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_signed_chat_model_rejection_reentry_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_reenter_exact_signed_chat_model_rejection_v1(uuid,uuid,uuid,text,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reenter_exact_signed_chat_model_rejection_v1(uuid,uuid,uuid,text,uuid,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.claim_signed_chat_recovery_draft_scoped_v1(p_release_sha text,p_event uuid,p_run uuid,p_lease uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare q reality_internal.genuine_capability_queue_v1%rowtype; h record; claim uuid; expires timestamptz; b jsonb; revision_retry boolean; rejection_sha text;
begin
 if current_user<>'service_role' then raise exception 'SIGNED_CHAT_RECOVERY_SERVICE_ONLY';end if;
 if p_release_sha !~ '^[a-f0-9]{40}$' then raise exception 'SIGNED_CHAT_RECOVERY_RELEASE_SHA_INVALID';end if;
 if p_event is not null or p_run is not null or p_lease is not null then
  b:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_release_sha,'GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT');
  if b is null or not coalesce(b->'approved_scope' @> '{"chat_recovery_draft_only":true}'::jsonb,false)
   or b->'approved_scope'->>'recovery_spec_sha256' is distinct from b->>'source_receipt_sha256'
  then raise exception 'SIGNED_CHAT_EXACT_DRAFT_SCOPE_UNVERIFIED';end if;
 end if;
 select * into q from reality_internal.genuine_capability_queue_v1
 where source_kind='SIGNED_CHAT_DEVELOPMENT_RECOVERY'
 and ((phase='SIGNED_CHAT_RECOVERY_SPEC_FROZEN' and claim_id is null)
  OR (b is not null AND phase='SIGNED_CHAT_RECOVERY_MODEL_REJECTED'
   AND qualified_candidate is null AND quarantine_receipt_sha256 is null
   AND qualification_receipt->'negative_capability_memory'->>'reason'='MODEL_BOUNDED_UNIQUE_CODE_CHANGE_NOT_VERIFIED'
   AND qualification_receipt->'negative_capability_memory'->>'spec_sha256'=recovery_spec_sha256
   AND qualification_receipt->'negative_capability_memory'->>'blocker_receipt_sha256'=blocker_receipt_sha256
   AND coalesce(qualification_receipt->'negative_capability_memory'->>'source_env_fingerprint','')~'^[a-f0-9]{40}$'
   AND qualification_receipt->'negative_capability_memory'->>'source_env_fingerprint'<>p_release_sha
   AND coalesce(qualification_receipt->>'recovery_revision_count','0')='0'))
 and (b is null or (trigger_id=(b->'approved_scope'->>'attempt_id')::uuid AND owner_id=(b->>'owner_id')::uuid
  AND original_work_id=b->>'original_work_id' AND source_ref=b->>'source_ref'
  AND recovery_spec_sha256=b->>'source_receipt_sha256'))
 order by created_at,trigger_id limit 1 for update skip locked;
 if q.trigger_id is null then return pg_catalog.jsonb_build_object(
 'status','NO_PENDING_SIGNED_CHAT_RECOVERY'); end if;
 select w.*,m.content as original_instruction into h
 from reality_internal.chat_work_handoffs_v1 w
 join public.reality_chat_messages m on
 m.id=w.message_id and m.user_id=w.owner_id and
 m.conversation_id=w.conversation_id and m.request_id=w.request_id and m.role='user'
 where w.message_id=q.source_message_id
 and w.owner_id=q.owner_id and w.conversation_id=q.conversation_id
 and w.development->>'phase'='CI_VERIFIED'
 and w.development->>'original_work_id'=q.original_work_id
 and w.message_sha256=q.source_sha256
 and w.message_sha256=pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(m.content,'UTF8')),'hex')
 and w.development->'evidence'->>'goal_gap_receipt_sha256'=q.blocker_receipt_sha256
 and w.development->>'installation_authorized'='false'
 and w.development->>'original_job_completed'='false'
 and w.development->>'production_changed'='false';
 if h.message_id is null or q.recovery_spec_sha256 is distinct from
  'sha256:'||pg_catalog.encode(extensions.digest(q.recovery_spec::text,'sha256'),'hex')
  then raise exception 'SIGNED_CHAT_RECOVERY_SOURCE_OR_SPEC_DRIFT';end if;
 -- A signed wake can lease a deterministic rejection once on a changed
 -- independently qualified release. Consume the revision budget atomically
 -- with the new claim; do not reopen the general queue or clear prior proof.
 revision_retry:=q.phase='SIGNED_CHAT_RECOVERY_MODEL_REJECTED';
 IF revision_retry THEN
  rejection_sha:='sha256:'||pg_catalog.encode(extensions.digest(
   (q.qualification_receipt->'negative_capability_memory')::text||':'||q.trigger_id::text,'sha256'),'hex');
 END IF;
 claim:=pg_catalog.gen_random_uuid();
 expires:=clock_timestamp()+interval '3 minutes';
 update reality_internal.genuine_capability_queue_v1
 set phase='SIGNED_CHAT_RECOVERY_MODEL_CLAIMED',claim_id=claim,
  claim_expires_at=expires,updated_at=clock_timestamp(),
  qualification_receipt=coalesce(qualification_receipt,'{}'::jsonb)||pg_catalog.jsonb_build_object(
   'claim_worker_source','existing-signed-worker',
   'claim_release_sha',p_release_sha,
   'source_original_phase','CI_VERIFIED',
   'signed_spec_sha256',q.recovery_spec_sha256,
   'claim_created_at',clock_timestamp())||
   CASE WHEN revision_retry THEN pg_catalog.jsonb_build_object(
    'recovery_revision_count',1,'prior_rejection_sha256',rejection_sha,
    'revised_runtime_source_sha',p_release_sha,'requeued_at',clock_timestamp(),
    'retry_policy','ONE_CHANGED_RELEASE_ONLY_PREVIOUS_REJECTION_RETAINED')
   ELSE '{}'::jsonb END
 where trigger_id=q.trigger_id and phase=q.phase and claim_id is not distinct from q.claim_id;
 if not found then raise exception 'SIGNED_CHAT_RECOVERY_ATOMIC_CLAIM_LOST';end if;
 return pg_catalog.jsonb_build_object(
  'status','SIGNED_CHAT_RECOVERY_SOURCE_LEASED',
  'recovery_mode',true,'trigger_id',q.trigger_id,
  'message_id',h.message_id,'request_id',h.request_id,
  'owner_id',h.owner_id,'conversation_id',h.conversation_id,
  'original_work_id',q.original_work_id,
  'source_ref',h.development->>'source_ref',
  'message_sha256',h.message_sha256,
  'original_instruction',h.original_instruction,
  'objective','Implement a bounded existing-Reality adapter for full original goal feature acceptance and SAME original governed isolated preview installation; preserve all exact owner approval and independent verification boundaries.',
  'recovery_spec_sha256',q.recovery_spec_sha256,
  'recovery_spec',q.recovery_spec,
  'recovery_blocker_receipt_sha256',q.blocker_receipt_sha256,
  'claim_id',claim,'claim_expires_at',expires,
  'release_sha',p_release_sha,
  'installation_authorized',false,'original_job_completed',false,
  'production_changed',false,'new_shift_started',false);
end $function$;

CREATE OR REPLACE FUNCTION public.reality_claim_next_signed_chat_recovery_candidate_v1(p_release_sha text)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $old$
 SELECT reality_internal.claim_signed_chat_recovery_draft_scoped_v1(p_release_sha,NULL,NULL,NULL)
$old$;
CREATE OR REPLACE FUNCTION public.reality_claim_exact_signed_chat_recovery_draft_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $write$
DECLARE o jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOVERY_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING'
  AND e.signal_next_action='GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 o:=reality_internal.claim_signed_chat_recovery_draft_scoped_v1(p_sha,p_event,p_run,p_lease);
 RETURN o||pg_catalog.jsonb_build_object('wake_event_id',p_event);
END $write$;
CREATE OR REPLACE FUNCTION public.reality_ack_exact_signed_chat_recovery_draft_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_attempt uuid,p_candidate_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $ack$
DECLARE b jsonb; q record;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOVERY_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 b:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,'GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT');
 IF b IS NULL OR b->'approved_scope'->>'attempt_id' IS DISTINCT FROM p_attempt::text THEN RETURN NULL;END IF;
 SELECT trigger_id,original_work_id INTO STRICT q FROM reality_internal.genuine_capability_queue_v1
 WHERE trigger_id=p_attempt AND owner_id=(b->>'owner_id')::uuid AND original_work_id=b->>'original_work_id'
  AND source_ref=b->>'source_ref' AND phase='SIGNED_CHAT_RECOVERY_DRAFT_GENERATED'
  AND recovery_spec_sha256=b->>'source_receipt_sha256' AND qualified_candidate->>'candidate_sha256'=p_candidate_sha256
  AND p_candidate_sha256='sha256:'||pg_catalog.encode(extensions.digest((qualified_candidate-'candidate_sha256')::text,'sha256'),'hex');
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_SIGNED_CHAT_DRAFT_WAKE_DRIFT';END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SIGNED_CHAT_RECOVERY_DRAFT_REOBSERVED','trigger_id',q.trigger_id,
  'original_work_id',q.original_work_id,'candidate_sha256',p_candidate_sha256,'wake_event_id',p_event,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS THEN RETURN NULL;
END $ack$;
REVOKE ALL ON FUNCTION reality_internal.claim_signed_chat_recovery_draft_scoped_v1(text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.claim_signed_chat_recovery_draft_scoped_v1(text,uuid,uuid,uuid) TO service_role;
REVOKE ALL ON FUNCTION public.reality_claim_exact_signed_chat_recovery_draft_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_exact_signed_chat_recovery_draft_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_ack_exact_signed_chat_recovery_draft_v1(uuid,uuid,uuid,text,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_ack_exact_signed_chat_recovery_draft_v1(uuid,uuid,uuid,text,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.read_signed_chat_quarantine_scoped_v1(p_attempt uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare q reality_internal.genuine_capability_queue_v1%rowtype; h record;
begin
 if current_user<>'service_role' then raise exception 'SIGNED_CHAT_RECOVERY_SERVICE_ONLY';end if;
 select * into q from reality_internal.genuine_capability_queue_v1
 where source_kind='SIGNED_CHAT_DEVELOPMENT_RECOVERY'
 and (p_attempt IS NULL OR trigger_id=p_attempt)
 and phase in ('SIGNED_CHAT_RECOVERY_TARGET_REVIEWED',
               'SIGNED_CHAT_RECOVERY_PUBLISH_FENCED')
 order by created_at,trigger_id limit 1;
 if q.trigger_id is null then return pg_catalog.jsonb_build_object(
  'status','NO_SIGNED_CHAT_RECOVERY_QUARANTINE_CANDIDATE');end if;
 select w.*,m.content into h from reality_internal.chat_work_handoffs_v1 w
 join public.reality_chat_messages m on m.id=w.message_id and m.role='user'
  and m.user_id=w.owner_id and m.conversation_id=w.conversation_id
  and m.request_id=w.request_id
 where w.message_id=q.source_message_id and w.owner_id=q.owner_id
  and w.conversation_id=q.conversation_id
  and w.development->>'phase'='CI_VERIFIED'
  and w.development->>'original_work_id'=q.original_work_id
  and w.message_sha256=q.source_sha256
  and w.message_sha256=pg_catalog.encode(pg_catalog.sha256(
     pg_catalog.convert_to(m.content,'UTF8')),'hex')
  and w.development->'evidence'->>'goal_gap_receipt_sha256'=
     q.blocker_receipt_sha256
  and w.development->>'installation_authorized'='false'
  and w.development->>'original_job_completed'='false'
  and w.development->>'production_changed'='false';
 if h.message_id is null or
   q.recovery_spec_sha256 is distinct from
    'sha256:'||pg_catalog.encode(extensions.digest(q.recovery_spec::text,'sha256'),'hex')
   or q.qualification_receipt->>'target_review_receipt_sha256' is distinct from
     'sha256:'||pg_catalog.encode(extensions.digest((q.qualification_receipt->'target_review')::text,'sha256'),'hex')
   or not coalesce(q.qualification_receipt->'target_review' @> pg_catalog.jsonb_build_object(
     'schema','reality-independent-signed-chat-target-review-v1','trigger_id',q.trigger_id,'owner_id',q.owner_id,
     'original_work_id',q.original_work_id,'spec_sha256',q.recovery_spec_sha256,
     'blocker_receipt_sha256',q.blocker_receipt_sha256,'target_in_graph',true,
     'installation_authorized',false,'production_changed',false,'original_job_completed',false,
     'full_goal_accepted',false),false)
   or q.qualification_receipt->>'target_review_receipt_sha256' is null
   or q.qualification_receipt->'target_review'->>'candidate_sha256'
     is distinct from q.qualified_candidate->>'candidate_sha256'
   or q.qualified_candidate->>'candidate_sha256' is distinct from
    'sha256:'||pg_catalog.encode(extensions.digest(
     (q.qualified_candidate-'candidate_sha256')::text,'sha256'),'hex')
 then raise exception 'SIGNED_CHAT_RECOVERY_PREPUBLISH_SOURCE_OR_DIGEST_DRIFT';end if;
 return pg_catalog.jsonb_build_object(
  'status','SIGNED_CHAT_RECOVERY_QUARANTINE_CANDIDATE_READ',
  'trigger_id',q.trigger_id,'owner_id',q.owner_id,'message_id',q.source_message_id,
  'original_work_id',q.original_work_id,'source_ref',q.source_ref,
  'source_sha256',q.source_sha256,'blocker_receipt_sha256',q.blocker_receipt_sha256,
  'spec_sha256',q.recovery_spec_sha256,
  'target_review_receipt_sha256',q.qualification_receipt->>'target_review_receipt_sha256',
  'independent_target_review_verified',true,
  'phase',q.phase,'candidate',q.qualified_candidate,
  'quarantine_epoch',coalesce((q.recovery_spec->>'syntax_revision_epoch')::integer,0),
  'feature_epoch',coalesce((q.recovery_spec->>'feature_revision_epoch')::integer,0),
  'syntax_verified',coalesce(q.qualification_receipt->'syntax_proof'->>'candidate'='VALID_SYNTAX'
   and q.qualification_receipt->'syntax_proof'->>'candidate_sha256'=q.qualified_candidate->>'candidate_sha256'
   and q.qualification_receipt->>'syntax_receipt_sha256'='sha256:'||pg_catalog.encode(extensions.digest((q.qualification_receipt->'syntax_proof')::text,'sha256'),'hex'),false),
  'release_sha',q.qualified_candidate->>'base_sha',
  'installation_authorized',false,'original_job_completed',false,
  'production_changed',false,'new_shift_started',false);
end $function$;

CREATE OR REPLACE FUNCTION public.reality_read_next_signed_chat_recovery_publish_v1()
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $old$
 SELECT reality_internal.read_signed_chat_quarantine_scoped_v1(NULL)
$old$;
CREATE OR REPLACE FUNCTION public.reality_read_exact_signed_chat_quarantine_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_base text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $read$
DECLARE b jsonb; q jsonb; a uuid;
BEGIN
 b:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,'STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE');
 IF b IS NULL OR NOT coalesce(b->'approved_scope' @> pg_catalog.jsonb_build_object('quarantine_draft_only',true,
  'external_draft_publication_authorized',true,'quarantine_base_branch',p_base),false) THEN RETURN NULL;END IF;
 a:=(b->'approved_scope'->>'attempt_id')::uuid;
 IF a IS NULL THEN RETURN NULL;END IF;
 q:=reality_internal.read_signed_chat_quarantine_scoped_v1(a);
 IF NOT coalesce(q @> pg_catalog.jsonb_build_object('status','SIGNED_CHAT_RECOVERY_QUARANTINE_CANDIDATE_READ','trigger_id',a,
  'owner_id',b->>'owner_id','original_work_id',b->>'original_work_id','source_ref',b->>'source_ref',
  'target_review_receipt_sha256',b->>'source_receipt_sha256'),false)
  OR q->'candidate'->>'candidate_sha256' IS DISTINCT FROM b->'approved_scope'->>'candidate_sha256' THEN RETURN NULL;END IF;
 RETURN q;
EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;
END $read$;

-- Parse only the candidate in this exact release. The original parser
-- ledger function still owns the independent proof and one revision budget.
CREATE OR REPLACE FUNCTION public.reality_record_exact_signed_chat_recovery_syntax_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_base text,p_trigger_id uuid,
 p_candidate_sha256 text,p_base_sha text,p_source_blob_sha text,p_proof jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $parse$
DECLARE binding jsonb; q jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOVERY_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING'
  AND e.signal_next_action='STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 binding:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,
  'STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE');
 q:=public.reality_read_exact_signed_chat_quarantine_v1(p_event,p_run,p_lease,p_sha,p_base);
 IF binding IS NULL OR q IS NULL OR q->>'phase' IS DISTINCT FROM 'SIGNED_CHAT_RECOVERY_TARGET_REVIEWED'
  OR q->'syntax_verified' IS DISTINCT FROM 'false'::jsonb
  OR q->>'trigger_id' IS DISTINCT FROM p_trigger_id::text
  OR q->'candidate'->>'candidate_sha256' IS DISTINCT FROM p_candidate_sha256
  OR q->'candidate'->>'base_sha' IS DISTINCT FROM p_base_sha
  OR q->'candidate'->>'source_blob_sha' IS DISTINCT FROM p_source_blob_sha THEN RETURN NULL;END IF;
 RETURN public.reality_record_signed_chat_recovery_syntax_v1(
  (binding->>'shift_id')::uuid,p_run,p_trigger_id,p_candidate_sha256,p_base_sha,p_source_blob_sha,p_sha,p_proof);
END $parse$;
REVOKE ALL ON FUNCTION public.reality_record_exact_signed_chat_recovery_syntax_v1(uuid,uuid,uuid,text,text,uuid,text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_signed_chat_recovery_syntax_v1(uuid,uuid,uuid,text,text,uuid,text,text,text,jsonb) TO service_role;

-- A fenced effect can be reconciled or requalified, never replayed. Keep
-- the legacy independent-absence and active-warrant checks on the exact
-- candidate in this signed release, rather than reading the owner's queue.
CREATE OR REPLACE FUNCTION public.reality_requalify_exact_fenced_signed_chat_provider_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_base text,p_trigger_id uuid,
 p_candidate_sha256 text,p_original_branch text,p_old_release_sha text,
 p_public_repo_status integer,p_independent_ref_status integer,p_current_preview_ref_verified boolean
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $requal$
DECLARE binding jsonb; q jsonb; result jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOVERY_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING'
  AND e.signal_next_action='STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 binding:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,
  'STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE');
 q:=public.reality_read_exact_signed_chat_quarantine_v1(p_event,p_run,p_lease,p_sha,p_base);
 IF binding IS NULL OR q IS NULL OR q->>'phase' IS DISTINCT FROM 'SIGNED_CHAT_RECOVERY_PUBLISH_FENCED'
  OR q->>'trigger_id' IS DISTINCT FROM p_trigger_id::text
  OR q->'candidate'->>'candidate_sha256' IS DISTINCT FROM p_candidate_sha256
  OR q->>'release_sha' IS DISTINCT FROM p_old_release_sha
  OR p_old_release_sha IS NOT DISTINCT FROM p_sha THEN RETURN NULL;END IF;
 result:=public.reality_requalify_fenced_signed_chat_provider_v1((binding->>'shift_id')::uuid,p_run,
  p_trigger_id,p_candidate_sha256,p_original_branch,p_old_release_sha,p_sha,
  p_public_repo_status,p_independent_ref_status,p_current_preview_ref_verified);
 IF result->>'status' IS DISTINCT FROM 'SIGNED_FENCED_PROVIDER_NEW_RELEASE_SAME_ORIGINAL_SPEC_FROZEN'
  OR result->>'original_work_id' IS DISTINCT FROM q->>'original_work_id'
  OR result->>'trigger_id' IS DISTINCT FROM p_trigger_id::text
  OR result->>'previous_candidate_sha256' IS DISTINCT FROM p_candidate_sha256
  OR NOT coalesce(result @> '{"full_goal_feature_accepted":false,"installation_authorized":false,
   "original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb,false)
 THEN RAISE EXCEPTION 'EXACT_FENCED_REQUALIFICATION_RECEIPT_UNVERIFIED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_FENCED_REQUALIFICATION_WAKE_DRIFT';END IF;
 RETURN result||pg_catalog.jsonb_build_object('wake_event_id',p_event,'durable_chat_goal_receipt_reobserved',true,
  'execution_authorized',false,'replay_authorized',false);
END $requal$;
REVOKE ALL ON FUNCTION public.reality_requalify_exact_fenced_signed_chat_provider_v1(uuid,uuid,uuid,text,text,uuid,text,text,text,integer,integer,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_requalify_exact_fenced_signed_chat_provider_v1(uuid,uuid,uuid,text,text,uuid,text,text,text,integer,integer,boolean) TO service_role;

-- Preserve one independently readable unresolved provider effect. This
-- does not authorize investigation on a quarantine wake or retry the write.
CREATE OR REPLACE FUNCTION public.reality_observe_exact_fenced_chat_transition_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_base text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $observe$
DECLARE binding jsonb; q jsonb; attempt_id uuid; evidence jsonb; v_evidence_key text; incident uuid;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOVERY_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING'
  AND e.signal_next_action='STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 binding:=reality_internal.read_signed_chat_work_event_binding_v1(p_event,p_run,p_lease,p_sha,
  'STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE');
 q:=public.reality_read_exact_signed_chat_quarantine_v1(p_event,p_run,p_lease,p_sha,p_base);
 IF binding IS NULL OR q IS NULL OR q->>'phase' IS DISTINCT FROM 'SIGNED_CHAT_RECOVERY_PUBLISH_FENCED'
 THEN RETURN NULL;END IF;
 attempt_id:=(q->>'trigger_id')::uuid;
 PERFORM 1 FROM reality_internal.genuine_capability_queue_v1 v WHERE v.trigger_id=attempt_id
  AND v.owner_id=(binding->>'owner_id')::uuid AND v.original_work_id=binding->>'original_work_id'
  AND v.source_ref=binding->>'source_ref' AND v.phase='SIGNED_CHAT_RECOVERY_PUBLISH_FENCED'
  AND v.quarantine_receipt_sha256 IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 evidence:=reality_internal.signed_chat_fenced_transition_evidence_v1(attempt_id,(binding->>'shift_id')::uuid);
 IF evidence IS NULL OR evidence->>'original_work_id' IS DISTINCT FROM binding->>'original_work_id'
  OR evidence->>'trigger_id' IS DISTINCT FROM attempt_id::text
  OR NOT coalesce(evidence @> '{"provider_effect_known":false,"provider_effect_replayed":false,
   "installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
 THEN RETURN NULL;END IF;
 v_evidence_key:=pg_catalog.encode(extensions.digest(evidence::text,'sha256'),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(
  owner_id,shift_id,kind,evidence_key,evidence_sha256,source_claim_id,
  error_summary,observation_count,phase,last_observed_at,source_evidence)
 SELECT (binding->>'owner_id')::uuid,(binding->>'shift_id')::uuid,'SIGNED_GOVERNED_TRANSITION_STALLED',
  v_evidence_key,'sha256:'||v_evidence_key,v.claim_id,
  'The exact fenced provider effect remains unresolved. Reconcile it independently without repeating the write.',
  1,'DETECTED',pg_catalog.clock_timestamp(),evidence
 FROM reality_internal.genuine_capability_queue_v1 v WHERE v.trigger_id=attempt_id
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
 SELECT i.incident_id INTO STRICT incident FROM reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE i.owner_id=(binding->>'owner_id')::uuid AND i.shift_id=(binding->>'shift_id')::uuid
  AND i.kind='SIGNED_GOVERNED_TRANSITION_STALLED' AND i.source_evidence=evidence
  AND i.evidence_sha256='sha256:'||v_evidence_key;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_FENCED_TRANSITION_OBSERVATION_WAKE_DRIFT';END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SIGNED_FENCED_TRANSITION_OBSERVED',
  'wake_event_id',p_event,'incident_id',incident,'original_work_id',binding->>'original_work_id',
  'evidence_sha256','sha256:'||v_evidence_key,'durable_chat_goal_receipt_reobserved',true,
  'provider_effect_known',false,'provider_effect_replayed',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS THEN RETURN NULL;
END $observe$;
REVOKE ALL ON FUNCTION public.reality_observe_exact_fenced_chat_transition_v1(uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_observe_exact_fenced_chat_transition_v1(uuid,uuid,uuid,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_fence_exact_signed_chat_quarantine_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_base text,p_trigger_id uuid,p_candidate_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $write$
DECLARE q jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOVERY_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING'
  AND e.signal_next_action='STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 q:=public.reality_read_exact_signed_chat_quarantine_v1(p_event,p_run,p_lease,p_sha,p_base);
 IF q IS NULL OR q->>'trigger_id' IS DISTINCT FROM p_trigger_id::text
  OR q->'candidate'->>'candidate_sha256' IS DISTINCT FROM p_candidate_sha256
  OR q->>'phase' IS DISTINCT FROM 'SIGNED_CHAT_RECOVERY_TARGET_REVIEWED'
  OR q->'syntax_verified' IS DISTINCT FROM 'true'::jsonb THEN RETURN NULL;END IF;
 RETURN public.reality_fence_signed_chat_recovery_publish_v1(p_trigger_id,p_candidate_sha256);
END $write$;

CREATE OR REPLACE FUNCTION public.reality_record_exact_signed_chat_quarantine_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text,p_base text,p_trigger_id uuid,p_candidate_sha256 text,
 p_commit_sha text,p_source_commit_sha text,p_branch text,p_pr_number bigint,p_artifact_blob_sha text,p_source_blob_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $write$
DECLARE q jsonb; receipt jsonb; actual text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOVERY_SERVICE_ONLY';END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event AND e.governed_wake_worker_run_id=p_run AND e.state='SHADOW_PENDING'
  AND e.signal_next_action='STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE' FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 q:=public.reality_read_exact_signed_chat_quarantine_v1(p_event,p_run,p_lease,p_sha,p_base);
 IF q IS NULL OR q->>'trigger_id' IS DISTINCT FROM p_trigger_id::text
  OR q->'candidate'->>'candidate_sha256' IS DISTINCT FROM p_candidate_sha256
  OR q->>'phase' IS DISTINCT FROM 'SIGNED_CHAT_RECOVERY_PUBLISH_FENCED' THEN RETURN NULL;END IF;
 receipt:=public.reality_record_signed_chat_recovery_quarantine_v1(p_trigger_id,p_candidate_sha256,p_commit_sha,p_source_commit_sha,
  p_branch,p_pr_number,p_artifact_blob_sha,p_source_blob_sha);
 SELECT quarantine_receipt_sha256 INTO STRICT actual FROM reality_internal.genuine_capability_queue_v1
  WHERE trigger_id=p_trigger_id AND original_work_id=q->>'original_work_id' AND phase='SIGNED_CHAT_RECOVERY_CANDIDATE_QUARANTINED';
 IF NOT coalesce(receipt @> '{"status":"SIGNED_CHAT_RECOVERY_QUARANTINE_PROVIDER_RECEIPTED","original_job_completed":false,
  "installation_authorized":false,"production_changed":false,"source_installed":false}'::jsonb,false)
  OR actual IS NULL OR actual IS DISTINCT FROM receipt->>'receipt_sha256' THEN RAISE EXCEPTION 'EXACT_QUARANTINE_RECEIPT_UNVERIFIED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event AND governed_wake_worker_run_id=p_run AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_QUARANTINE_WAKE_DRIFT';END IF;
 RETURN receipt||pg_catalog.jsonb_build_object('wake_event_id',p_event,'durable_quarantine_receipt_reobserved',true);
END $write$;
REVOKE ALL ON FUNCTION reality_internal.read_signed_chat_quarantine_scoped_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_signed_chat_quarantine_scoped_v1(uuid) TO service_role;
REVOKE ALL ON FUNCTION public.reality_read_exact_signed_chat_quarantine_v1(uuid,uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_signed_chat_quarantine_v1(uuid,uuid,uuid,text,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_fence_exact_signed_chat_quarantine_v1(uuid,uuid,uuid,text,text,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_fence_exact_signed_chat_quarantine_v1(uuid,uuid,uuid,text,text,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_record_exact_signed_chat_quarantine_v1(uuid,uuid,uuid,text,text,uuid,text,text,text,text,bigint,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_signed_chat_quarantine_v1(uuid,uuid,uuid,text,text,uuid,text,text,text,text,bigint,text,text) TO service_role;

-- After the existing independent review worker closes, prepare only the
-- rejected attempt named by that signed event. This does not claim a model
-- invocation, activate a release, publish a candidate or mint authority.
CREATE OR REPLACE FUNCTION reality_internal.recompile_exact_returned_chat_rejection_v1(p_lease uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $recompile$
DECLARE e record; q reality_internal.genuine_capability_queue_v1%rowtype;
 g jsonb; old_review jsonb; archive jsonb; spec jsonb; spec_hash text;
BEGIN
 SELECT v.event_id,v.owner_id,v.shift_id,v.original_work_id,v.source_ref,v.continuity_head_sha256,
  v.continuity_revision,v.source_receipt_sha256,w.worker_run_id,a.release_sha,a.runtime_scope
 INTO STRICT e
 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_lease_id=l.claim_id
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
 JOIN reality_internal.final_loop_resume_events_v1 v ON v.governed_wake_worker_run_id=r.run_id
  AND v.release_continuation_claim_id=w.release_claim_id AND v.owner_id=w.owner_id AND v.shift_id=w.shift_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.owner_id=v.owner_id AND a.shift_id=v.shift_id AND a.release_sha=w.running_release_sha
  AND a.release_ref=w.running_release_ref
 WHERE l.claim_id=p_lease AND l.worker_key='preview-governed-employee-shift-worker'
  AND l.released_at>=r.finished_at AND r.finished_at<=l.lease_expires_at AND r.started_at>=l.claimed_at
  AND r.status='COMPLETED' AND w.operating_lane='NORMAL_SIGNED_SHIFT'
  AND v.signal_next_action='INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET'
  AND a.capability_key=v.signal_next_action AND a.capability_key=ANY(w.registered_capabilities)
  AND v.signal_kind='QUALIFIER_PROOF_CHANGED' AND v.state='SHADOW_OBSERVED'
  AND v.governed_wake_nonce IS NOT NULL AND v.governed_wake_request_id IS NOT NULL
  AND v.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   v.shift_id::text||'|'||v.original_work_id||'|'||v.continuity_head_sha256||'|'||v.continuity_revision::text||'|'||
   v.previous_receipt_sha256||'|'||v.source_receipt_sha256,'UTF8')),'hex')
  AND v.observed_at BETWEEN r.started_at AND r.finished_at AND a.state='CLAIMED_ONCE'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_at<=r.started_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","chat_goal_qualification_only":true,
    "production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,
    "independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('original_work_id',v.original_work_id,'source_ref',v.source_ref,
    'candidate_sha256',v.source_receipt_sha256,'continuity_head_sha256',v.continuity_head_sha256,'continuity_revision',v.continuity_revision)
  AND reality_internal.signed_chat_goal_active_shift_v1(v.owner_id,v.shift_id);
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(e.shift_id);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
    'owner_id',e.owner_id,'shift_id',e.shift_id,'continuity_root_id',e.runtime_scope->>'continuity_root_id',
    'continuity_head_sha256',e.continuity_head_sha256,'revision',e.continuity_revision,
    'execution_authorized',false,'worldline_parent_links_verified',true,'unverified_handoffs',0),false)
 OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') item
     WHERE item @> pg_catalog.jsonb_build_object('original_work_id',e.original_work_id,'source_ref',e.source_ref,
      'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,
      'independent_original_outcome_verified',false))<>1 THEN RETURN NULL; END IF;
 SELECT v.* INTO STRICT q FROM reality_internal.genuine_capability_queue_v1 v
 JOIN reality_internal.chat_work_handoffs_v1 w ON w.message_id=v.source_message_id
  AND w.owner_id=v.owner_id AND w.conversation_id=v.conversation_id AND w.message_sha256=v.source_sha256
 JOIN public.reality_chat_messages m ON m.id=w.message_id AND m.role='user'
  AND m.user_id=w.owner_id AND m.conversation_id=w.conversation_id AND m.request_id=w.request_id
 WHERE v.trigger_id::text=e.runtime_scope->>'attempt_id' AND v.owner_id=e.owner_id
  AND v.original_work_id=e.original_work_id AND v.source_ref=e.source_ref
  AND v.source_kind='SIGNED_CHAT_DEVELOPMENT_RECOVERY' AND v.phase='SIGNED_CHAT_RECOVERY_RELEVANCE_REJECTED'
  AND v.quarantine_receipt_sha256 IS NULL AND coalesce(v.qualification_receipt->>'relevance_revision_count','0')='0'
  AND v.recovery_spec->>'schema' IN ('reality-recovery-compiler-capability-spec-v1','reality-recovery-compiler-capability-spec-v2')
  AND v.recovery_spec_sha256='sha256:'||pg_catalog.encode(extensions.digest(v.recovery_spec::text,'sha256'),'hex')
  AND v.qualified_candidate->>'candidate_sha256'=e.source_receipt_sha256
  AND v.qualified_candidate->>'candidate_sha256'='sha256:'||pg_catalog.encode(extensions.digest((v.qualified_candidate-'candidate_sha256')::text,'sha256'),'hex')
  AND v.qualified_candidate @> pg_catalog.jsonb_build_object('original_work_id',v.original_work_id,
     'spec_sha256',v.recovery_spec_sha256,'blocker_receipt_sha256',v.blocker_receipt_sha256)
  AND v.qualification_receipt->>'target_review_receipt_sha256'=
     'sha256:'||pg_catalog.encode(extensions.digest((v.qualification_receipt->'target_review')::text,'sha256'),'hex')
  AND v.qualification_receipt->'target_review' @> pg_catalog.jsonb_build_object(
    'schema','reality-independent-signed-chat-target-review-v1','owner_id',e.owner_id,
    'original_work_id',e.original_work_id,'trigger_id',v.trigger_id,'candidate_sha256',e.source_receipt_sha256,
    'spec_sha256',v.recovery_spec_sha256,'blocker_receipt_sha256',v.blocker_receipt_sha256,
    'review_worker_run_id',e.worker_run_id,'target_in_graph',false,'full_goal_accepted',false,
    'installation_authorized',false,'original_job_completed',false,'production_changed',false)
  AND v.qualification_receipt#>>'{target_review,review_id}'=v.qualification_receipt#>>'{target_review_lease,review_id}'
  AND v.qualification_receipt#>>'{target_review,target_path}'=v.qualified_candidate->>'target_path'
  AND w.message_sha256=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(m.content,'UTF8')),'hex')
  AND w.development @> pg_catalog.jsonb_build_object('phase','CI_VERIFIED','original_work_id',e.original_work_id,
    'installation_authorized',false,'original_job_completed',false,'production_changed',false)
  AND w.development#>>'{evidence,goal_gap_receipt_sha256}'=v.blocker_receipt_sha256
 FOR UPDATE OF v SKIP LOCKED;
 old_review:=q.qualification_receipt->'target_review';
 archive:=pg_catalog.jsonb_build_object('prior_candidate',q.qualified_candidate,
  'prior_spec_sha256',q.recovery_spec_sha256,'prior_claim_id',q.claim_id,
  'prior_qualification_receipt',q.qualification_receipt,'revision_source_review_worker_run_id',e.worker_run_id,'revision_source_review_event_id',e.event_id,
  'revised_at',clock_timestamp(),'revised_release_sha',e.release_sha,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 spec:=q.recovery_spec||pg_catalog.jsonb_build_object(
  'schema','reality-recovery-compiler-capability-spec-v2',
  'patch_strategy','FROZEN_GITHUB_LINE_SPAN_INDEPENDENT_EXACT_ANCHOR',
  'line_span_max_lines',81,'source_size_max_bytes',210000,'source_excerpt_max_chars',36000,
  'target_selection_policy','CURRENT_PINNED_ENTRYPOINT_GRAPH_ONLY',
  'prior_target_rejection_receipt_sha256',q.qualification_receipt->>'target_review_receipt_sha256',
  'rejected_target_path',old_review->>'target_path',
  'full_goal_accepted',false,'installation_authorized',false,'original_job_completed',false,
  'production_changed',false);
 spec_hash:='sha256:'||pg_catalog.encode(extensions.digest(spec::text,'sha256'),'hex');
 -- Preserve the complete rejected epoch. One new candidate has its own
 -- bounded review lease budget; the prior candidate and failures never vanish.
 update reality_internal.genuine_capability_queue_v1 set
  phase='SIGNED_CHAT_RECOVERY_SPEC_FROZEN',claim_id=null,claim_expires_at=null,
  qualified_candidate=null,recovery_spec=spec,recovery_spec_sha256=spec_hash,
  frozen_suite_ref='recovery-spec:'||spec_hash,
  qualification_receipt=(q.qualification_receipt
   -array['target_review','target_review_receipt_sha256','target_review_lease',
    'target_reviewed_at','target_review_retry_count','target_review_last_failure',
    'target_review_failure_receipt_sha256','target_review_failure_history',
    'target_review_next_action','last_target_rejection','continuity_source_probe','continuity_source_probe_sha256'])
   ||pg_catalog.jsonb_build_object('relevance_revision_count',1,
     'prior_review_epoch',archive,'revision_policy','ONE_GRAPH_CONSTRAINED_CANDIDATE_DISTINCT_EPOCH',
     'revised_spec_sha256',spec_hash),
  updated_at=clock_timestamp()
 where trigger_id=q.trigger_id and phase='SIGNED_CHAT_RECOVERY_RELEVANCE_REJECTED';
 if not found then raise exception 'CHAT_TARGET_REVISION_CONCURRENT_DRIFT';end if;
 return pg_catalog.jsonb_build_object('status','SIGNED_CHAT_RECOVERY_SAME_ORIGINAL_GRAPH_CONSTRAINED_SPEC',
  'trigger_id',q.trigger_id,'original_work_id',q.original_work_id,'shift_id',e.shift_id,'prior_spec_sha256',q.recovery_spec_sha256,
  'revised_spec_sha256',spec_hash,'prior_rejection_receipt_sha256',q.qualification_receipt->>'target_review_receipt_sha256',
  'original_job_completed',false,'installation_authorized',false,'production_changed',false,'new_shift_started',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS THEN RETURN NULL;
END $recompile$;
REVOKE ALL ON FUNCTION reality_internal.recompile_exact_returned_chat_rejection_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.recompile_exact_returned_chat_rejection_v1(uuid) TO service_role;
