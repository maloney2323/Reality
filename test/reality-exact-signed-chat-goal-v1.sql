
SET ROLE service_role;
DO $test$
DECLARE own uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); root uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid();
 run uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid(); release uuid:=gen_random_uuid();
 first uuid:=gen_random_uuid(); second uuid:=gen_random_uuid();
 head text:='sha256:'||repeat('a',64); body text:='sha256:'||repeat('b',64); prior text:='sha256:'||repeat('c',64);
 sha text:=repeat('d',40); action text:='VERIFY_EXACT_SIGNED_CHAT_FULL_GOAL';
 source text:='supabase:reality_chat_messages:'||gen_random_uuid()::text; original text:='work:'||repeat('1',32);
 out jsonb; g jsonb; ctx jsonb;
BEGIN
 g:=jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',own,'shift_id',sid,'continuity_root_id',root,
  'continuity_head_sha256',head,'revision',2,'worldline_parent_links_verified',true,'unverified_handoffs',0,'execution_authorized',false,
  'obligations',jsonb_build_array(jsonb_build_object('original_work_id',original,'source_ref',source,
   'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,'independent_original_outcome_verified',false)));
 INSERT INTO reality_internal.exact_recovery_guard_fixture VALUES(sid,g);
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(sid,own);
 INSERT INTO reality_internal.governed_employee_shift_worker_pulses_v1 VALUES(sid,own,'WAKE_RECEIVED',now());
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(run,'STARTED',now(),NULL);
 INSERT INTO reality_internal.genuine_capability_queue_v1 VALUES
  (first,own,'SIGNED_CHAT_DEVELOPMENT_RECOVERY','SIGNED_CHAT_RECOVERY_CANDIDATE_QUARANTINED',now()-interval '2 minutes','{}',source,original),
  (second,own,'SIGNED_CHAT_DEVELOPMENT_RECOVERY','SIGNED_CHAT_RECOVERY_CANDIDATE_QUARANTINED',now()-interval '1 minute','{}',source,original);
 ctx:=jsonb_build_object('owner_id',own,'original_work_id',original,'source_ref',source,
  'quarantine_receipt_sha256',body,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 INSERT INTO reality_internal.chat_goal_scope_fixture VALUES
  (first,ctx||jsonb_build_object('attempt_id',first)),(second,ctx||jsonb_build_object('attempt_id',second));
 out:=public.reality_read_signed_chat_goal_acceptance_scope_v1(sid,run);
 IF out->>'attempt_id' IS DISTINCT FROM first::text THEN RAISE EXCEPTION 'first eligible fixture missing: %',out;END IF;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(release,own,sid,'CLAIMED_ONCE',sha,'fixture-ref',action,
  jsonb_build_object('attempt_id',second,'continuity_root_id',root,'continuity_head_sha256',head,'continuity_revision',2,
   'quarantine_receipt_sha256',body,'original_work_id',original,'source_ref',source,'target_deployment_id','fixture')||
  '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","chat_goal_qualification_only":true,"production_changed":false,
    "child_execution_enabled":false,"parent_delivery_enabled":false,"independent_gateway_ci_verified":true,
    "independent_qualification_branch_verified":true}'::jsonb,now()-interval '1 minute',now(),'fixture','fixture-alias');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(own,sid,run,sha,lease,release,'NORMAL_SIGNED_SHIFT',ARRAY[action],'fixture-ref');
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '1 hour');
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(ev,own,sid,original,source,head,2,release,run,1,gen_random_uuid(),
  action,'QUALIFIER_PROOF_CHANGED','SHADOW_PENDING',body,prior,
  'sha256:'||encode(sha256(convert_to(sid::text||'|'||original||'|'||head||'|2|'||prior||'|'||body,'UTF8')),'hex'),NULL);
 out:=public.reality_read_exact_signed_chat_goal_scope_v1(ev,run,lease,sha);
 IF out->>'attempt_id' IS DISTINCT FROM second::text OR out->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'signed second attempt not isolated: %',out; END IF;
 IF public.reality_read_exact_signed_chat_goal_scope_v1(ev,run,gen_random_uuid(),sha) IS NOT NULL
 THEN RAISE EXCEPTION 'wrong lease accepted';END IF;
 UPDATE reality_internal.exact_recovery_guard_fixture SET guard=jsonb_set(guard,'{revision}','3');
 IF public.reality_read_exact_signed_chat_goal_scope_v1(ev,run,lease,sha) IS NOT NULL
 THEN RAISE EXCEPTION 'stale signed head accepted';END IF;
END $test$;
RESET ROLE;
ROLLBACK;
