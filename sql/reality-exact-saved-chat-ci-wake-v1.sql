-- Verify the same closed publication both before release approval and at wake time.
-- This reader does not qualify a worker release or authorize execution.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_saved_chat_ci_publication_v1(p_owner uuid,p_shift uuid,p_release text,x jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $publication$
DECLARE h record; g jsonb; published uuid; previous_run uuid;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_owner IS NULL OR p_shift IS NULL
  OR coalesce(p_release,'')!~'^[a-f0-9]{40}$' OR pg_catalog.jsonb_typeof(x) IS DISTINCT FROM 'object' THEN RETURN NULL;END IF;
 IF NOT reality_internal.signed_chat_goal_active_shift_v1(p_owner,p_shift)
  OR coalesce(x->>'original_work_id','')!~'^work:[a-f0-9]{32}$'
  OR coalesce(x->>'source_ref','')!~'^supabase:reality_chat_messages:[a-f0-9-]{36}$'
  OR coalesce(x->>'message_sha256','')!~'^[a-f0-9]{64}$'
  OR coalesce(x->>'saved_chat_candidate_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(x->>'saved_chat_artifact_commit_sha','')!~'^[a-f0-9]{40}$'
  OR coalesce(x->>'plan_fingerprint','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(x->>'continuity_root_id','')!~'^[a-f0-9-]{36}$'
  OR coalesce(x->>'continuity_head_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(x->>'continuity_revision','')!~'^[1-9][0-9]{0,15}$'
 THEN RETURN NULL;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
   'owner_id',p_owner,'shift_id',p_shift,'continuity_root_id',x->'continuity_root_id',
   'continuity_head_sha256',x->'continuity_head_sha256','revision',(x->>'continuity_revision')::bigint,
   'execution_authorized',false,'worldline_parent_links_verified',true,'unverified_handoffs',0),false)
  OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') o WHERE o @>
   pg_catalog.jsonb_build_object('original_work_id',x->'original_work_id','source_ref',x->'source_ref',
    'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,
    'independent_original_outcome_verified',false))<>1 THEN RETURN NULL;END IF;
 SELECT i.* INTO STRICT h FROM reality_internal.chat_work_handoffs_v1 i
 JOIN public.reality_chat_messages m ON m.id=i.message_id AND m.role='user'
  AND m.user_id=i.owner_id AND m.conversation_id=i.conversation_id AND m.request_id=i.request_id
 WHERE i.message_id=pg_catalog.split_part(x->>'source_ref',':',3)::uuid
  AND i.owner_id=p_owner AND i.shift_id=p_shift AND i.plan_fingerprint=x->>'plan_fingerprint'
  AND i.conversation_id::text=x->>'saved_chat_conversation_id' AND i.request_id::text=x->>'saved_chat_request_id'
  AND i.message_sha256=x->>'message_sha256'
  AND i.message_sha256=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(m.content,'UTF8')),'hex')
  AND i.development @> pg_catalog.jsonb_build_object('original_work_id',x->'original_work_id','source_ref',x->'source_ref',
   'source_sha256',i.message_sha256,'release_sha',p_release,'phase','CANDIDATE_STAGED',
   'independent_ci_verified',false,'original_job_completed',false,'installation_authorized',false,'production_changed',false,
   'signed_publish_event_id',x->'saved_chat_publish_event_id','evidence',pg_catalog.jsonb_build_object(
    'candidate_sha256',x->'saved_chat_candidate_sha256','artifact_commit_sha',x->'saved_chat_artifact_commit_sha',
    'provider_verified',true,'feature_acceptance_verified',false));
 published:=(h.development->>'signed_publish_event_id')::uuid;
 SELECT e.governed_wake_worker_run_id INTO STRICT previous_run
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=e.governed_wake_worker_run_id AND r.status='COMPLETED'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
  AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND w.running_release_sha=p_release
  AND e.signal_next_action=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker'
  AND l.released_at>=r.finished_at AND r.finished_at<=l.lease_expires_at
 WHERE e.event_id=published AND e.owner_id=p_owner AND e.shift_id=p_shift
  AND e.original_work_id=x->>'original_work_id' AND e.source_ref=x->>'source_ref'
  AND e.source_receipt_sha256='sha256:'||h.message_sha256
  AND e.signal_next_action='PUBLISH_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_CANDIDATE'
  AND e.state='SHADOW_OBSERVED' AND e.observed_at IS NOT NULL AND r.finished_at>=e.observed_at;
 RETURN pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift,'original_work_id',x->'original_work_id',
  'source_ref',x->'source_ref','source_receipt_sha256','sha256:'||h.message_sha256,
  'continuity_head_sha256',x->'continuity_head_sha256','continuity_revision',(x->>'continuity_revision')::bigint,
  'plan_fingerprint',x->'plan_fingerprint','release_sha',p_release,'publisher_worker_run_id',previous_run,
  'capability_key','VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI',
  'read_only',true,'execution_authorized',false,'installation_authorized',false);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $publication$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_saved_chat_ci_publication_v1(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_saved_chat_ci_publication_v1(uuid,uuid,text,jsonb) TO service_role;

-- Join the existing owner's exact CI-only release to the finished
-- publisher receipt. Nothing in a provider result grants release authority.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_saved_chat_ci_release_v1(p_claim uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $qualified$
DECLARE a record; x jsonb; b jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_claim IS NULL THEN RETURN NULL;END IF;
 SELECT r.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.claim_id=p_claim AND r.state='CLAIMED_ONCE'
  AND r.capability_key='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'
  AND r.expires_at>pg_catalog.statement_timestamp()
  AND r.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND r.release_sha~'^[a-f0-9]{40}$'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","chat_goal_qualification_only":true,
   "candidate_ci_only":true,"production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,
   "independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n
   WHERE n.scheduled_alias=r.scheduled_alias AND n.claim_id<>r.claim_id
    AND n.provider_alias_observed_at>=r.provider_alias_observed_at);
 x:=a.runtime_scope;
 b:=reality_internal.read_exact_saved_chat_ci_publication_v1(a.owner_id,a.shift_id,a.release_sha,x);
 IF b IS NULL THEN RETURN NULL;END IF;
 RETURN b||pg_catalog.jsonb_build_object('previous_receipt_sha256',a.approval_receipt_sha256);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $qualified$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_saved_chat_ci_release_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_saved_chat_ci_release_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_exact_saved_chat_ci_release_direction_v1(
 p_owner uuid,p_shift uuid,p_release text,p_original text,p_source text,p_root uuid,p_head text,p_revision bigint,p_plan text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $direction$
DECLARE h record; b jsonb; x jsonb;
BEGIN
 IF current_user<>'service_role' OR p_owner IS NULL OR p_shift IS NULL OR p_root IS NULL OR p_revision IS NULL
  OR p_revision<1 OR coalesce(p_source,'')!~'^supabase:reality_chat_messages:[a-f0-9-]{36}$'
  OR coalesce(p_original,'')!~'^work:[a-f0-9]{32}$' OR coalesce(p_head,'')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(p_plan,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 SELECT i.* INTO STRICT h FROM reality_internal.chat_work_handoffs_v1 i
 WHERE i.message_id=pg_catalog.split_part(p_source,':',3)::uuid AND i.owner_id=p_owner
  AND i.shift_id=p_shift AND i.plan_fingerprint=p_plan
  AND i.development->>'phase'='CANDIDATE_STAGED'
  AND i.development->>'original_work_id'=p_original AND i.development->>'source_ref'=p_source;
 x:=pg_catalog.jsonb_build_object('original_work_id',p_original,'source_ref',p_source,
   'continuity_root_id',p_root,'continuity_head_sha256',p_head,'continuity_revision',p_revision,
   'plan_fingerprint',p_plan,'message_sha256',h.message_sha256,'saved_chat_request_id',h.request_id,
   'saved_chat_conversation_id',h.conversation_id,'saved_chat_publish_event_id',h.development->'signed_publish_event_id',
   'saved_chat_candidate_sha256',h.development#>'{evidence,candidate_sha256}',
   'saved_chat_artifact_commit_sha',h.development#>'{evidence,artifact_commit_sha}');
 b:=reality_internal.read_exact_saved_chat_ci_publication_v1(p_owner,p_shift,p_release,x);
 IF b IS NULL THEN RETURN NULL;END IF;
 RETURN b||pg_catalog.jsonb_build_object('status','EXACT_SAVED_CHAT_CI_PUBLICATION_READY_FOR_RELEASE_QUALIFICATION',
  'publication_scope',x,'release_activated',false,'owner_approval_granted',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $direction$;
REVOKE ALL ON FUNCTION public.reality_read_exact_saved_chat_ci_release_direction_v1(uuid,uuid,text,text,text,uuid,text,bigint,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_saved_chat_ci_release_direction_v1(uuid,uuid,text,text,text,uuid,text,bigint,text)
 TO service_role;

-- Invoked by the existing Governed Auto Trigger only after independently
-- observed release activation. Existing notifier still owns nonce and dispatch.
CREATE OR REPLACE FUNCTION reality_internal.stage_exact_saved_chat_ci_wake_v1(p_claim uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $stage$
DECLARE b jsonb; ev uuid; o uuid; sh uuid; original text; src text; head text; rev bigint; prior text; proof text;
 action constant text:='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI';
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_claim IS NULL THEN RETURN NULL;END IF;
 PERFORM 1 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.claim_id=p_claim FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL;END IF;
 b:=reality_internal.read_exact_saved_chat_ci_release_v1(p_claim);
 IF b IS NULL THEN RETURN NULL;END IF;
 o:=(b->>'owner_id')::uuid; sh:=(b->>'shift_id')::uuid; original:=b->>'original_work_id'; src:=b->>'source_ref';
 head:=b->>'continuity_head_sha256'; rev:=(b->>'continuity_revision')::bigint;
 prior:=b->>'previous_receipt_sha256'; proof:=b->>'source_receipt_sha256';
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(sh::text||'|'||original||'|'||action));
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.owner_id=o AND e.shift_id=sh AND e.original_work_id=original AND e.source_ref=src
  AND e.signal_next_action=action AND e.source_receipt_sha256=proof)
 THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1
 (owner_id,shift_id,original_work_id,source_ref,signal_kind,continuity_head_sha256,continuity_revision,
  previous_receipt_sha256,source_receipt_sha256,event_causality_sha256,signal_next_action,
  release_continuation_claim_id,governed_wake_requested_at)
 VALUES(o,sh,original,src,'QUALIFIER_PROOF_CHANGED',head,rev,prior,proof,
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   sh::text||'|'||original||'|'||head||'|'||rev::text||'|'||prior||'|'||proof,'UTF8')),'hex'),
  action,p_claim,pg_catalog.clock_timestamp()) ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 RETURN ev;
END $stage$;
REVOKE ALL ON FUNCTION reality_internal.stage_exact_saved_chat_ci_wake_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.stage_exact_saved_chat_ci_wake_v1(uuid) TO service_role;
