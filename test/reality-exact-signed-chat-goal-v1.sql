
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

-- Two expired reviews share an original/source; only the named attempt may reenter.
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
GRANT USAGE ON SCHEMA extensions TO service_role;
CREATE TABLE public.reality_chat_messages(id uuid,role text,user_id uuid,conversation_id uuid,request_id uuid,content text);
CREATE TABLE reality_internal.chat_work_handoffs_v1(message_id uuid,owner_id uuid,conversation_id uuid,request_id uuid,message_sha256 text,development jsonb);
ALTER TABLE reality_internal.genuine_capability_queue_v1 ADD COLUMN quarantine_receipt_sha256 text,
 ADD COLUMN qualified_candidate jsonb,ADD COLUMN recovery_spec jsonb,ADD COLUMN recovery_spec_sha256 text,
 ADD COLUMN blocker_receipt_sha256 text,ADD COLUMN source_message_id uuid,ADD COLUMN conversation_id uuid,
 ADD COLUMN source_sha256 text,ADD COLUMN claim_id uuid,ADD COLUMN frozen_suite_ref text,ADD COLUMN claim_expires_at timestamptz,ADD COLUMN created_at timestamptz DEFAULT clock_timestamp();
GRANT SELECT,INSERT ON public.reality_chat_messages,reality_internal.chat_work_handoffs_v1 TO service_role;

-- Fixture for the already-qualified observer interface. The wrapper still
-- has to read back a matching incident and close the exact claimed event.
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1
 ADD COLUMN evidence_sha256 text, ADD COLUMN source_claim_id uuid, ADD COLUMN kind text;
CREATE FUNCTION reality_internal.observe_signed_chat_review_incident_scoped_v1(
 p_shift uuid,p_run uuid,p_attempt uuid,p_failure text)
 RETURNS jsonb LANGUAGE plpgsql AS $fixture$
 DECLARE g record; e jsonb;
 BEGIN
  SELECT * INTO STRICT g FROM reality_internal.genuine_capability_queue_v1 q
   WHERE q.trigger_id=p_attempt AND q.phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEW_UNVERIFIED'
    AND q.qualification_receipt->>'target_review_failure_receipt_sha256'=p_failure;
  e:=jsonb_build_object('trigger_id',p_attempt,'source_ref',g.source_ref,'original_work_id',g.original_work_id,
   'failure_receipt_sha256',p_failure,'investigation_only',true,'root_cause_verified',false,
   'original_job_completed',false,'installation_authorized',false,'production_changed',false);
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1
   (owner_id,shift_id,incident_id,source_claim_id,kind,source_evidence,evidence_sha256)
   VALUES(g.owner_id,p_shift,gen_random_uuid(),g.claim_id,'SIGNED_CHAT_RECOVERY_REVIEW_STALLED',e,
    'sha256:'||encode(extensions.digest(e::text,'sha256'),'hex'));
  RETURN jsonb_build_object('status','SIGNED_CHAT_REVIEW_INCIDENTS_OBSERVED');
 END $fixture$;

-- Load the actual existing lease callback. Observe the qualifier and
-- notifier boundary without giving this disposable fixture deployment access.
\ir :governed_wake_contract
CREATE TABLE reality_internal.exact_review_successor_calls(kind text,shift_id uuid);
GRANT SELECT ON reality_internal.exact_review_successor_calls TO service_role;
CREATE FUNCTION reality_internal.reconcile_current_qualification_proofs_v1(p_shift_id uuid)
 RETURNS void LANGUAGE sql AS $probe$
 INSERT INTO reality_internal.exact_review_successor_calls VALUES('qualify',p_shift_id)
$probe$;
CREATE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid)
 RETURNS void LANGUAGE sql AS $probe$
 INSERT INTO reality_internal.exact_review_successor_calls VALUES('notify',p_shift_id)
$probe$;
CREATE TRIGGER exact_review_lease_wake AFTER UPDATE OF released_at
 ON reality_internal.governed_preview_shift_worker_leases_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();

SET ROLE service_role;
DO $expired$
DECLARE o uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid(); rt uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid();
 r uuid:=gen_random_uuid(); prev uuid:=gen_random_uuid(); l uuid:=gen_random_uuid(); rel uuid:=gen_random_uuid();
 first_try uuid:=gen_random_uuid(); target uuid:=gen_random_uuid(); message uuid:=gen_random_uuid(); old_review uuid:=gen_random_uuid();
 conv uuid:=gen_random_uuid(); req uuid:=gen_random_uuid(); original text:='work:'||repeat('4',32);
 source text:='supabase:reality_chat_messages:'||message; sha text:=repeat('d',40);
 h text:='sha256:'||repeat('a',64); prior text:='sha256:'||repeat('b',64); gap text:='sha256:'||repeat('c',64);
 content text:='fixture saved owner goal'; mh text; roots jsonb; spec jsonb; spec_hash text; candidate jsonb; candidate_digest text;
 key text:='INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET'; out jsonb;
 current_review uuid; verdict jsonb; digest text;
BEGIN
 roots:='["api/reality/governed-employee-shift-worker.js","api/reality/generalized-original-install-review.js","api/reality/generalized-owner-install-approval.js"]';
 spec:=jsonb_build_object('schema','reality-recovery-compiler-capability-spec-v1','source_relevance_roots',roots);
 spec_hash:='sha256:'||encode(extensions.digest(spec::text,'sha256'),'hex');
 mh:=encode(sha256(convert_to(content,'UTF8')),'hex');
 candidate:=jsonb_build_object('spec_sha256',spec_hash,'blocker_receipt_sha256',gap,'original_work_id',original,
 'target_path','src/fixture.js','base_sha',sha,'source_blob_sha',repeat('e',40));
 candidate_digest:='sha256:'||encode(extensions.digest(candidate::text,'sha256'),'hex');
 candidate:=candidate||jsonb_build_object('candidate_sha256',candidate_digest);
 INSERT INTO public.reality_chat_messages VALUES(message,'user',o,conv,req,content);
 INSERT INTO reality_internal.chat_work_handoffs_v1 VALUES(message,o,conv,req,mh,jsonb_build_object(
 'phase','CI_VERIFIED','original_work_id',original,'evidence',jsonb_build_object('goal_gap_receipt_sha256',gap),
 'installation_authorized',false,'original_job_completed',false,'production_changed',false));
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(r,'STARTED',now(),NULL),
 (prev,'FAILED',now()-interval '10 minutes',now()-interval '4 minutes');
 INSERT INTO reality_internal.genuine_capability_queue_v1(trigger_id,owner_id,source_kind,phase,updated_at,qualification_receipt,
 source_ref,original_work_id,qualified_candidate,recovery_spec,recovery_spec_sha256,blocker_receipt_sha256,source_message_id,conversation_id,source_sha256,claim_id)
 SELECT k,o,'SIGNED_CHAT_DEVELOPMENT_RECOVERY','SIGNED_CHAT_RECOVERY_TARGET_REVIEW_CLAIMED',now()-d,
 jsonb_build_object('target_review_lease',jsonb_build_object('review_id',old_review,'signed_worker_run_id',prev,'expires_at',now()-interval '2 minutes')),
 source,original,candidate,spec,spec_hash,gap,message,conv,mh,gen_random_uuid()
 FROM (VALUES(first_try,interval '6 minutes'),(target,interval '5 minutes')) t(k,d);
 INSERT INTO reality_internal.exact_recovery_guard_fixture VALUES(sh,jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
 'owner_id',o,'shift_id',sh,'continuity_root_id',rt,'continuity_head_sha256',h,'revision',2,'execution_authorized',false,
 'worldline_parent_links_verified',true,'unverified_handoffs',0,'obligations',jsonb_build_array(jsonb_build_object(
 'original_work_id',original,'source_ref',source,'continuity_identity_verified',true,'source_proof_verified',true,
 'qualifier_digest_verified',true,'independent_original_outcome_verified',false))));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(rel,o,sh,'CLAIMED_ONCE',sha,'fixture-ref',key,
 jsonb_build_object('attempt_id',target,'candidate_sha256',candidate_digest,'continuity_root_id',rt,'continuity_head_sha256',h,
 'continuity_revision',2,'original_work_id',original,'source_ref',source,'target_deployment_id','fixture')||
 '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","chat_goal_qualification_only":true,"production_changed":false,
 "child_execution_enabled":false,"parent_delivery_enabled":false,"independent_gateway_ci_verified":true,
 "independent_qualification_branch_verified":true}'::jsonb,now()-interval '1 minute',now(),'fixture','fixture-review-alias');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(o,sh,r,sha,l,rel,'NORMAL_SIGNED_SHIFT',ARRAY[key],'fixture-ref');
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(l,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '1 hour');
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(ev,o,sh,original,source,h,2,rel,r,1,gen_random_uuid(),
 key,'QUALIFIER_PROOF_CHANGED','SHADOW_PENDING',candidate_digest,prior,
 'sha256:'||encode(sha256(convert_to(sh::text||'|'||original||'|'||h||'|2|'||prior||'|'||candidate_digest,'UTF8')),'hex'),NULL);
 IF public.reality_claim_exact_signed_chat_target_review_v1(ev,r,gen_random_uuid(),sha) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_CHAT_REENTRY_LEASE_ACCEPTED'; END IF;
 BEGIN
  UPDATE reality_internal.genuine_capability_queue_v1 SET qualification_receipt=qualification_receipt||'{"target_review_retry_count":1}'
   WHERE trigger_id=target;
  out:=public.reality_claim_exact_signed_chat_target_review_v1(ev,r,l,sha);
  IF out->>'status' IS DISTINCT FROM 'SIGNED_CHAT_RECOVERY_REVIEW_ESCALATION_REQUIRED'
   OR out->>'installation_authorized' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.genuine_capability_queue_v1 q WHERE q.trigger_id=target
     AND q.qualification_receipt#>>'{target_review_lease,review_id}'=old_review::text
     AND q.qualification_receipt->>'target_review_retry_count'='2')
   THEN RAISE EXCEPTION 'EXACT_CHAT_REVIEW_RETRY_BUDGET_EXPANDED %',out; END IF;
  IF public.reality_ack_exact_signed_chat_review_escalation_v1(ev,r,l,sha,first_try,out->>'failure_receipt_sha256') IS NOT NULL
  OR public.reality_ack_exact_signed_chat_review_escalation_v1(ev,r,gen_random_uuid(),sha,target,out->>'failure_receipt_sha256') IS NOT NULL
  THEN RAISE EXCEPTION 'WRONG_CHAT_ESCALATION_ATTEMPT_OR_LEASE_ACCEPTED'; END IF;
  out:=public.reality_ack_exact_signed_chat_review_escalation_v1(ev,r,l,sha,target,out->>'failure_receipt_sha256');
  IF NOT coalesce(out @> jsonb_build_object('status','EXACT_SIGNED_CHAT_REVIEW_STALL_OBSERVED',
   'wake_event_id',ev,'original_work_id',original,'durable_chat_goal_receipt_reobserved',true,
   'investigation_only',true,'execution_authorized',false,'installation_authorized',false,'original_job_completed',false),false)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=ev AND state='SHADOW_OBSERVED')
  OR EXISTS (SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE source_evidence->>'trigger_id'=first_try::text)
  THEN RAISE EXCEPTION 'CHAT_REVIEW_FAILURE_NOT_RETURNED_TO_EXACT_INCIDENT %',out; END IF;
  RAISE EXCEPTION 'EXPECTED_FIXTURE_ESCALATION_ROLLBACK';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'EXPECTED_FIXTURE_ESCALATION_ROLLBACK' THEN RAISE; END IF; END;
 out:=public.reality_claim_exact_signed_chat_target_review_v1(ev,r,l,sha);
 IF out->>'status' IS DISTINCT FROM 'SIGNED_CHAT_RECOVERY_INDEPENDENT_TARGET_REVIEW_LEASED'
 OR out->>'trigger_id' IS DISTINCT FROM target::text OR out->>'review_id'=old_review::text
 OR out->>'installation_authorized' IS DISTINCT FROM 'false'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.genuine_capability_queue_v1 q WHERE q.trigger_id=target
    AND q.qualification_receipt->>'target_review_retry_count'='1' AND q.qualified_candidate=candidate
    AND q.qualification_receipt#>>'{target_review_failure_history,0,expired_review_id}'=old_review::text)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.genuine_capability_queue_v1 q WHERE q.trigger_id=first_try
    AND q.qualification_receipt#>>'{target_review_lease,review_id}'=old_review::text)
 THEN RAISE EXCEPTION 'EXACT_CHAT_REVIEW_NOT_REENTERED: %',out; END IF;
 out:=public.reality_claim_exact_signed_chat_target_review_v1(ev,r,l,sha);
 IF out->>'status' IS DISTINCT FROM 'NO_SIGNED_CHAT_RECOVERY_CANDIDATE_TARGET_REVIEW_READY'
 THEN RAISE EXCEPTION 'SAME_CHAT_EVENT_RECLAIMED: %',out; END IF;
 IF public.reality_ack_exact_signed_chat_target_review_v1(ev,r,l,sha,target,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'ACKNOWLEDGED_CHAT_REVIEW_WITHOUT_VERDICT'; END IF;
 SELECT (qualification_receipt#>>'{target_review_lease,review_id}')::uuid INTO current_review
 FROM reality_internal.genuine_capability_queue_v1 WHERE trigger_id=target;
 verdict:=jsonb_build_object('schema','reality-independent-signed-chat-target-review-v1',
  'trigger_id',target,'owner_id',o,'original_work_id',original,'candidate_sha256',candidate_digest,
  'review_id',current_review,'review_worker_run_id',prev,'tree_sha',sha,'target_in_graph',false,
  'target_path','src/fixture.js','spec_sha256',spec_hash,'blocker_receipt_sha256',gap,
  'installation_authorized',false,'production_changed',false,'original_job_completed',false,'full_goal_accepted',false);
 digest:='sha256:'||encode(extensions.digest(verdict::text,'sha256'),'hex');
 UPDATE reality_internal.genuine_capability_queue_v1
 SET phase='SIGNED_CHAT_RECOVERY_RELEVANCE_REJECTED',
  qualification_receipt=qualification_receipt||jsonb_build_object('target_review',verdict,'target_review_receipt_sha256',digest)
 WHERE trigger_id=target;
 IF public.reality_ack_exact_signed_chat_target_review_v1(ev,r,l,sha,target,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'ACKNOWLEDGED_CHAT_VERDICT_FROM_PREVIOUS_RUN'; END IF;
 verdict:=verdict||jsonb_build_object('review_worker_run_id',r);
 digest:='sha256:'||encode(extensions.digest(verdict::text,'sha256'),'hex');
 UPDATE reality_internal.genuine_capability_queue_v1
 SET qualification_receipt=qualification_receipt||jsonb_build_object('target_review',verdict,'target_review_receipt_sha256',digest)
 WHERE trigger_id=target;
 -- An exact publication candidate must carry the independent review
 -- unchanged. A plausible hex digest is not proof of the current record.
 BEGIN
  UPDATE reality_internal.genuine_capability_queue_v1
   SET phase='SIGNED_CHAT_RECOVERY_TARGET_REVIEWED',
    qualification_receipt=qualification_receipt||jsonb_build_object(
      'target_review',verdict||'{"target_in_graph":true}'::jsonb,
      'target_review_receipt_sha256','sha256:'||encode(extensions.digest(
       (verdict||'{"target_in_graph":true}'::jsonb)::text,'sha256'),'hex'))
  WHERE trigger_id=target;
  out:=reality_internal.read_signed_chat_quarantine_scoped_v1(target);
  IF NOT coalesce(out @> jsonb_build_object('status','SIGNED_CHAT_RECOVERY_QUARANTINE_CANDIDATE_READ',
   'trigger_id',target,'original_work_id',original,'independent_target_review_verified',true,
   'installation_authorized',false,'original_job_completed',false),false)
  THEN RAISE EXCEPTION 'SIGNED_REVIEW_NOT_ELIGIBLE_FOR_QUARANTINE_PREFLIGHT: %',out;END IF;
  UPDATE reality_internal.genuine_capability_queue_v1
   SET qualification_receipt=jsonb_set(qualification_receipt,'{target_review,tree_sha}',to_jsonb(repeat('e',40)))
  WHERE trigger_id=target;
  BEGIN
   PERFORM reality_internal.read_signed_chat_quarantine_scoped_v1(target);
   RAISE EXCEPTION 'MODIFIED_SIGNED_REVIEW_ALLOWED_IN_QUARANTINE_PREFLIGHT';
  EXCEPTION WHEN OTHERS THEN
   IF SQLERRM<>'SIGNED_CHAT_RECOVERY_PREPUBLISH_SOURCE_OR_DIGEST_DRIFT' THEN RAISE;END IF;
  END;
  RAISE EXCEPTION 'EXPECTED_QUARANTINE_PREFLIGHT_FIXTURE_ROLLBACK';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM<>'EXPECTED_QUARANTINE_PREFLIGHT_FIXTURE_ROLLBACK' THEN RAISE;END IF;
 END;
 IF public.reality_ack_exact_signed_chat_target_review_v1(ev,r,l,sha,target,prior) IS NOT NULL
 THEN RAISE EXCEPTION 'ACKNOWLEDGED_CHAT_REVIEW_WITH_WRONG_DIGEST'; END IF;
 out:=public.reality_ack_exact_signed_chat_target_review_v1(ev,r,l,sha,target,NULL);
 IF NOT coalesce(out @> jsonb_build_object('status','EXACT_SIGNED_CHAT_TARGET_REVIEW_RECEIPT_REOBSERVED',
  'original_work_id',original,'review_id',current_review,'review_receipt_sha256',digest,
  'target_in_graph',false,'installation_authorized',false,'original_job_completed',false),false)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=ev AND state='SHADOW_OBSERVED')
 THEN RAISE EXCEPTION 'EXACT_CHAT_VERDICT_NOT_REOBSERVED: %',out; END IF;
 IF public.reality_ack_exact_signed_chat_target_review_v1(ev,r,l,sha,target,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'CHAT_VERDICT_ACKNOWLEDGEMENT_REPLAYED'; END IF;
 -- Make the older rejected job share the owner but not the original.
 UPDATE reality_internal.genuine_capability_queue_v1
 SET original_work_id='work:'||repeat('5',32),phase='SIGNED_CHAT_RECOVERY_RELEVANCE_REJECTED'
 WHERE trigger_id=first_try;
 IF reality_internal.recompile_exact_returned_chat_rejection_v1(l) IS NOT NULL
 THEN RAISE EXCEPTION 'CHAT_RECOMPILED_BEFORE_VERIFIER_CLOSED'; END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1
 SET status='COMPLETED',finished_at=clock_timestamp() WHERE run_id=r;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET released_at=clock_timestamp() WHERE claim_id=l;
 IF (SELECT count(*) FROM reality_internal.exact_review_successor_calls WHERE kind='qualify' AND shift_id=sh)<>1
 OR (SELECT count(*) FROM reality_internal.exact_review_successor_calls WHERE kind='notify')<>1
 OR NOT EXISTS(SELECT 1 FROM reality_internal.genuine_capability_queue_v1 WHERE trigger_id=target
    AND phase='SIGNED_CHAT_RECOVERY_SPEC_FROZEN' AND claim_id IS NULL AND qualified_candidate IS NULL
    AND recovery_spec->>'rejected_target_path'='src/fixture.js'
    AND qualification_receipt->>'relevance_revision_count'='1'
    AND qualification_receipt#>>'{prior_review_epoch,prior_qualification_receipt,target_review_receipt_sha256}'=digest)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.genuine_capability_queue_v1 WHERE trigger_id=first_try
    AND phase='SIGNED_CHAT_RECOVERY_RELEVANCE_REJECTED' AND original_work_id='work:'||repeat('5',32))
 THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOMPILE_CHANGED_WRONG_ORIGINAL_OR_LOST_PROOF: %',out; END IF;
 IF reality_internal.recompile_exact_returned_chat_rejection_v1(l) IS NOT NULL
 THEN RAISE EXCEPTION 'SIGNED_CHAT_RECOMPILE_USED_REVISION_BUDGET_TWICE'; END IF;
END $expired$;
RESET ROLE;
SELECT 'EXACT_EXPIRED_CHAT_REVIEW_REENTERED_WITHOUT_OTHER_ATTEMPT';

-- A rejected model response is not replayable work. Only the exact signed
-- attempt may spend its one changed-release allowance, with evidence kept.
ALTER TABLE reality_internal.genuine_capability_queue_v1
 ADD COLUMN IF NOT EXISTS created_at timestamptz DEFAULT clock_timestamp(),
 ADD COLUMN IF NOT EXISTS claim_expires_at timestamptz;
SET ROLE service_role;
DO $revised$
DECLARE o uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid(); rt uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid();
 r uuid:=gen_random_uuid(); l uuid:=gen_random_uuid(); rel uuid:=gen_random_uuid();
 peer uuid:=gen_random_uuid(); target uuid:=gen_random_uuid(); message uuid:=gen_random_uuid();
 conv uuid:=gen_random_uuid(); req uuid:=gen_random_uuid(); original text:='work:'||repeat('6',32);
 src text:='supabase:reality_chat_messages:'||message; sha text:=repeat('e',40);
 h text:='sha256:'||repeat('a',64); prior text:='sha256:'||repeat('b',64); gap text:='sha256:'||repeat('c',64);
 content text:='fixture exact original recovery'; mh text; spec jsonb; spec_hash text; original_memory jsonb;
 key text:='GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT'; out jsonb;
BEGIN
 spec:=jsonb_build_object('field','recovery-fixture');
 spec_hash:='sha256:'||encode(extensions.digest(spec::text,'sha256'),'hex');
 mh:=encode(sha256(convert_to(content,'UTF8')),'hex');
 original_memory:=jsonb_build_object('reason','MODEL_BOUNDED_UNIQUE_CODE_CHANGE_NOT_VERIFIED',
  'spec_sha256',spec_hash,'blocker_receipt_sha256',gap,'source_env_fingerprint',repeat('d',40));
 INSERT INTO public.reality_chat_messages VALUES(message,'user',o,conv,req,content);
 INSERT INTO reality_internal.chat_work_handoffs_v1 VALUES(message,o,conv,req,mh,jsonb_build_object(
  'phase','CI_VERIFIED','original_work_id',original,'source_ref',src,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false,'evidence',jsonb_build_object('goal_gap_receipt_sha256',gap)));
 INSERT INTO reality_internal.genuine_capability_queue_v1(trigger_id,owner_id,source_kind,phase,updated_at,
  qualification_receipt,source_ref,original_work_id,recovery_spec,recovery_spec_sha256,blocker_receipt_sha256,
  source_message_id,conversation_id,source_sha256,created_at)
 VALUES(peer,o,'SIGNED_CHAT_DEVELOPMENT_RECOVERY','SIGNED_CHAT_RECOVERY_MODEL_REJECTED',now(),
   jsonb_build_object('negative_capability_memory',original_memory),src,original,spec,spec_hash,gap,message,conv,mh,now()-interval '1 minute'),
  (target,o,'SIGNED_CHAT_DEVELOPMENT_RECOVERY','SIGNED_CHAT_RECOVERY_MODEL_REJECTED',now(),
   jsonb_build_object('negative_capability_memory',original_memory),src,original,spec,spec_hash,gap,message,conv,mh,now());
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(r,'STARTED',now(),NULL);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(l,'preview-governed-employee-shift-worker',
  NULL,now()-interval '1 minute',now()+interval '1 hour');
 INSERT INTO reality_internal.exact_recovery_guard_fixture VALUES(sh,jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
  'owner_id',o,'shift_id',sh,'continuity_root_id',rt,'continuity_head_sha256',h,'revision',2,'execution_authorized',false,
  'worldline_parent_links_verified',true,'unverified_handoffs',0,'obligations',jsonb_build_array(jsonb_build_object(
   'original_work_id',original,'source_ref',src,'continuity_identity_verified',true,'source_proof_verified',true,
   'qualifier_digest_verified',true,'independent_original_outcome_verified',false))));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(rel,o,sh,'CLAIMED_ONCE',sha,'fixture-ref',key,
  jsonb_build_object('attempt_id',target,'recovery_spec_sha256',spec_hash,'continuity_root_id',rt,'continuity_head_sha256',h,
   'continuity_revision',2,'original_work_id',original,'source_ref',src,'target_deployment_id','fixture')||
  '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","chat_goal_qualification_only":true,"chat_recovery_draft_only":true,
    "production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,
    "independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb,now()-interval '1 minute',now(),'fixture','fixture-revised-alias');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(o,sh,r,sha,l,rel,'NORMAL_SIGNED_SHIFT',ARRAY[key],'fixture-ref');
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(ev,o,sh,original,src,h,2,rel,r,1,gen_random_uuid(),
  key,'QUALIFIER_PROOF_CHANGED','SHADOW_PENDING',spec_hash,prior,
  'sha256:'||encode(sha256(convert_to(sh::text||'|'||original||'|'||h||'|2|'||prior||'|'||spec_hash,'UTF8')),'hex'),NULL);
 IF public.reality_claim_exact_signed_chat_recovery_draft_v1(ev,r,gen_random_uuid(),sha) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_LEASE_ACCEPTED_FOR_CHAT_RETRY'; END IF;
 UPDATE reality_internal.genuine_capability_queue_v1 SET qualification_receipt=jsonb_set(
  qualification_receipt,'{negative_capability_memory,source_env_fingerprint}',to_jsonb(sha)) WHERE trigger_id=target;
 out:=public.reality_claim_exact_signed_chat_recovery_draft_v1(ev,r,l,sha);
 IF out->>'status' IS DISTINCT FROM 'NO_PENDING_SIGNED_CHAT_RECOVERY'
 THEN RAISE EXCEPTION 'SAME_RELEASE_REPLAYED_REJECTED_CHAT_DRAFT: %',out; END IF;
 UPDATE reality_internal.genuine_capability_queue_v1 SET qualification_receipt=jsonb_set(
  qualification_receipt,'{negative_capability_memory}',original_memory) WHERE trigger_id=target;
 out:=public.reality_claim_exact_signed_chat_recovery_draft_v1(ev,r,l,sha);
 IF out->>'status' IS DISTINCT FROM 'SIGNED_CHAT_RECOVERY_SOURCE_LEASED'
  OR out->>'trigger_id' IS DISTINCT FROM target::text OR out->>'installation_authorized' IS DISTINCT FROM 'false'
  OR NOT EXISTS(SELECT 1 FROM reality_internal.genuine_capability_queue_v1 q WHERE trigger_id=target
   AND phase='SIGNED_CHAT_RECOVERY_MODEL_CLAIMED' AND q.qualification_receipt->>'recovery_revision_count'='1'
   AND q.qualification_receipt->'negative_capability_memory'=original_memory)
  OR NOT EXISTS(SELECT 1 FROM reality_internal.genuine_capability_queue_v1 q WHERE trigger_id=peer
   AND phase='SIGNED_CHAT_RECOVERY_MODEL_REJECTED' AND q.claim_id IS NULL)
 THEN RAISE EXCEPTION 'EXACT_CHAT_REJECTION_NOT_REENTERED_WITH_HISTORY: %',out; END IF;
 -- Simulate a second deterministic rejection without altering the proof.
 UPDATE reality_internal.genuine_capability_queue_v1 SET phase='SIGNED_CHAT_RECOVERY_MODEL_REJECTED'
 WHERE trigger_id=target;
 out:=public.reality_claim_exact_signed_chat_recovery_draft_v1(ev,r,l,sha);
 IF out->>'status' IS DISTINCT FROM 'NO_PENDING_SIGNED_CHAT_RECOVERY'
 THEN RAISE EXCEPTION 'EXACT_CHAT_RETRY_BUDGET_REUSED: %',out; END IF;
END $revised$;
RESET ROLE;
SELECT 'EXACT_CHAT_REJECTION_REENTERED_ON_CHANGED_SIGNED_RELEASE_ONLY';
-- Expiry reconciliation may mark one saved request indeterminate. It
-- must not touch a second expired request or requeue an uncertain attempt.
ALTER TABLE reality_internal.chat_work_handoffs_v1 ADD COLUMN shift_id uuid, ADD COLUMN claim_id uuid,
 ADD COLUMN plan_fingerprint text, ADD COLUMN status text, ADD COLUMN finalized_at timestamptz,
 ADD COLUMN investigation jsonb, ADD COLUMN claim_expires_at timestamptz;
-- Mirror the benchmark event receipt format; earlier historical fixtures
-- are not rewritten by this assertion.
ALTER TABLE reality_internal.final_loop_resume_events_v1
 ADD CONSTRAINT fixture_canonical_source_receipt CHECK(source_receipt_sha256~'^sha256:[a-f0-9]{64}$') NOT VALID,
 ADD COLUMN governed_wake_requested_at timestamptz,
 ALTER COLUMN event_id SET DEFAULT gen_random_uuid(), ALTER COLUMN state SET DEFAULT 'SHADOW_PENDING';
GRANT UPDATE ON reality_internal.chat_work_handoffs_v1 TO service_role;
SET ROLE service_role;
DO $reconciled$
DECLARE own uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); root uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid();
 run uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid(); release uuid:=gen_random_uuid(); cl uuid:=gen_random_uuid();
 msg uuid:=gen_random_uuid(); conv uuid:=gen_random_uuid(); req uuid:=gen_random_uuid(); peer uuid:=gen_random_uuid(); peer_req uuid:=gen_random_uuid();
 head text:='sha256:'||repeat('a',64); prior text:='sha256:'||repeat('b',64); plan text:='sha256:'||repeat('c',64);
 sha text:=repeat('a',40); action text:='RECONCILE_EXACT_EXPIRED_SAVED_CHAT_WORK_NO_REPLAY';
 src text:='supabase:reality_chat_messages:'||msg::text; original text:='work:'||repeat('d',32);
 original_text text:='Saved development fixture with an expired provider investigation.';
 body text:=encode(sha256(convert_to(original_text,'UTF8')),'hex');
 out jsonb; runtime jsonb; fixture_dev jsonb; witness text;
BEGIN
 INSERT INTO reality_internal.exact_recovery_guard_fixture VALUES(sid,jsonb_build_object(
  'status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',own,'shift_id',sid,'continuity_root_id',root,
  'continuity_head_sha256',head,'revision',2,'worldline_parent_links_verified',true,'unverified_handoffs',0,'execution_authorized',false,
  'obligations',jsonb_build_array(jsonb_build_object('original_work_id',original,'source_ref',src,
   'continuity_identity_verified',true,'source_proof_verified',true,'qualifier_digest_verified',true,'independent_original_outcome_verified',false))));
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(sid,own);
 INSERT INTO reality_internal.governed_employee_shift_worker_pulses_v1 VALUES(sid,own,'WAKE_RECEIVED',now());
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(run,'STARTED',now(),NULL);
 runtime:=jsonb_build_object('continuity_root_id',root,'continuity_head_sha256',head,'continuity_revision',2,
  'original_work_id',original,'source_ref',src,'message_sha256',body,'saved_chat_request_id',req,
  'saved_chat_claim_id',gen_random_uuid(),'target_deployment_id','exact-chat-fixture','plan_fingerprint',plan)||
  '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","chat_goal_qualification_only":true,"production_changed":false,
    "child_execution_enabled":false,"parent_delivery_enabled":false,"independent_gateway_ci_verified":true,
    "independent_qualification_branch_verified":true}'::jsonb;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(release,own,sid,'CLAIMED_ONCE',sha,'fixture-ref',action,
  runtime,now()-interval '1 minute',now(),'exact-chat-fixture','exact-chat-alias');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(own,sid,run,sha,lease,release,'NORMAL_SIGNED_SHIFT',ARRAY[action],'fixture-ref');
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '1 hour');
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(ev,own,sid,original,src,head,2,release,run,1,gen_random_uuid(),
  action,'QUALIFIER_PROOF_CHANGED','SHADOW_PENDING','sha256:'||body,prior,
  'sha256:'||encode(sha256(convert_to(sid::text||'|'||original||'|'||head||'|2|'||prior||'|sha256:'||body,'UTF8')),'hex'),NULL);
 fixture_dev:=jsonb_build_object('original_work_id',original,'source_sha256',body,'original_job_completed',false,
  'installation_authorized',false,'production_changed',false);
 INSERT INTO public.reality_chat_messages VALUES(msg,'user',own,conv,req,original_text),(peer,'user',own,conv,peer_req,original_text);
 INSERT INTO reality_internal.chat_work_handoffs_v1(message_id,owner_id,conversation_id,request_id,message_sha256,development,
   shift_id,claim_id,plan_fingerprint,status,claim_expires_at) VALUES
  (msg,own,conv,req,body,fixture_dev,sid,cl,plan,'CLAIMED',now()-interval '1 second'),
  (peer,own,conv,peer_req,body,fixture_dev,sid,gen_random_uuid(),plan,'CLAIMED',now()-interval '1 second');
 IF public.reality_reconcile_exact_expired_chat_work_v1(ev,run,lease,sha) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_SAVED_CHAT_CLAIM_RECONCILED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=jsonb_set(runtime,'{saved_chat_claim_id}',to_jsonb(cl)) WHERE claim_id=release;
 IF public.reality_reconcile_exact_expired_chat_work_v1(ev,run,gen_random_uuid(),sha) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_SIGNED_LEASE_RECONCILED';END IF;
 UPDATE reality_internal.chat_work_handoffs_v1 SET claim_expires_at=now()+interval '1 hour' WHERE message_id=msg;
 IF public.reality_reconcile_exact_expired_chat_work_v1(ev,run,lease,sha) IS NOT NULL
 THEN RAISE EXCEPTION 'LIVE_SAVED_CHAT_CLAIM_RECONCILED';END IF;
 UPDATE reality_internal.chat_work_handoffs_v1 SET claim_expires_at=now()-interval '1 second' WHERE message_id=msg;
 out:=public.reality_reconcile_exact_expired_chat_work_v1(ev,run,lease,sha);
 IF NOT coalesce(out @> jsonb_build_object('status','EXACT_EXPIRED_SAVED_CHAT_WORK_RECONCILED_NO_REPLAY',
  'message_id',msg,'request_id',req,'claim_id',cl,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'durable_chat_goal_receipt_reobserved',true),false)
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_CLAIM_NOT_RECONCILED: %',out;END IF;
 SELECT status INTO STRICT witness FROM reality_internal.chat_work_handoffs_v1 WHERE message_id=peer;
 IF witness IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'NEIGHBOR_CHAT_CLAIM_MUTATED';END IF;
 SELECT status INTO STRICT witness FROM reality_internal.chat_work_handoffs_v1 WHERE message_id=msg;
 IF witness IS DISTINCT FROM 'PROVIDER_UNVERIFIED' OR
  public.reality_reconcile_exact_expired_chat_work_v1(ev,run,lease,sha) IS NOT NULL
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_WORK_REPLAYED_OR_NOT_PERSISTED';END IF;
END $reconciled$;
RESET ROLE;
SELECT 'EXACT_EXPIRED_SAVED_CHAT_WORK_RECONCILED_WITHOUT_REPLAY';
-- The production legacy builder owns creation of the ordinary draft
-- lease. This fixture exposes that leaf contract so the native job can
-- exercise the added signed scope, no-duplicate lease and receipt fence.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN expires_at timestamptz DEFAULT now()+interval '1 hour',
 ADD COLUMN approval_receipt_sha256 text DEFAULT 'sha256:'||repeat('5',64);
ALTER TABLE reality_internal.chat_work_handoffs_v1 ADD COLUMN created_at timestamptz NOT NULL DEFAULT now();
CREATE FUNCTION public.reality_claim_chat_new_development_signed_v3(text,uuid,uuid,uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $ordinary_fixture$
DECLARE h record; cid uuid:=gen_random_uuid();
BEGIN
 SELECT i.* INTO STRICT h FROM reality_internal.chat_work_handoffs_v1 i
 WHERE owner_id=$2 AND conversation_id=$3 AND request_id=$4
  AND development->>'phase'='QUEUED' AND development->>'release_sha'=$1 FOR UPDATE;
 UPDATE reality_internal.chat_work_handoffs_v1
 SET development=development||jsonb_build_object('phase','CLAIMED','claim_id',cid,'claim_expires_at',now()+interval '2 hours')
 WHERE message_id=h.message_id;
 RETURN jsonb_build_object('status','SIGNED_NEW_DEVELOPMENT_SOURCE_LEASED','claim_id',cid,'claim_expires_at',now()+interval '2 hours',
  'message_id',h.message_id,'owner_id',h.owner_id,'conversation_id',h.conversation_id,'request_id',h.request_id,
  'original_work_id',h.development->'original_work_id','source_ref',h.development->'source_ref',
  'message_sha256',h.message_sha256,'release_sha',$1);
END $ordinary_fixture$;
CREATE FUNCTION public.reality_record_chat_new_development_ci_v1(uuid,text,bigint)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $ordinary_ci_leaf_fixture$
DECLARE work text;
BEGIN
 UPDATE reality_internal.chat_work_handoffs_v1 SET development=development||
  pg_catalog.jsonb_build_object('phase','CI_VERIFIED','independent_ci_verified',true,
   'evidence',(development->'evidence')||pg_catalog.jsonb_build_object('artifact_commit_sha',$2,
    'independent_ci_run_id',$3,'ci_scope','SYNTAX_AND_SOURCE_IDENTITY_ONLY','feature_acceptance_verified',false))
 WHERE message_id=$1 AND development->>'phase'='CANDIDATE_STAGED'
  AND development->'evidence'->>'artifact_commit_sha'=$2
 RETURNING development->>'original_work_id' INTO STRICT work;
 RETURN pg_catalog.jsonb_build_object('status','CHAT_DEVELOPMENT_INDEPENDENT_SOURCE_SYNTAX_CI_VERIFIED',
  'original_work_id',work,'artifact_commit_sha',$2,'ci_run_id',$3,'ci_scope','SYNTAX_AND_SOURCE_IDENTITY_ONLY',
  'feature_acceptance_verified',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
END $ordinary_ci_leaf_fixture$;
CREATE TABLE IF NOT EXISTS reality_internal.riley_unattended_repair_originals_v1(original_work_id text,owner_id uuid);
GRANT SELECT ON reality_internal.riley_unattended_repair_originals_v1 TO service_role;
SET ROLE service_role;
DO $ordinary$
DECLARE own uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); root uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid();
 run uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid(); rel uuid:=gen_random_uuid();
 msg uuid:=gen_random_uuid(); peer uuid:=gen_random_uuid(); conv uuid:=gen_random_uuid(); req uuid:=gen_random_uuid(); req2 uuid:=gen_random_uuid();
 h text:='sha256:'||repeat('1',64); prior text:='sha256:'||repeat('2',64); plan text:='sha256:'||repeat('3',64);
 src text:='supabase:reality_chat_messages:'||msg::text; original text:='work:'||repeat('a',32);
 sha text:=repeat('b',40); act text:='GENERATE_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_DRAFT';
 body text:='A saved ordinary development instruction with an independently verified source, not functional proof';
 digest text:=encode(sha256(convert_to(body,'UTF8')),'hex');
 rt jsonb; dv jsonb; received jsonb; draft jsonb:=jsonb_build_object('target_path','src/fixture.js','base_sha',sha);
 candidate text:='sha256:'||encode(sha256(convert_to(draft::text,'UTF8')),'hex');
 pub_ev uuid:=gen_random_uuid(); pub_run uuid:=gen_random_uuid(); pub_lease uuid:=gen_random_uuid(); pub_release uuid:=gen_random_uuid();
 pub_cap text:='PUBLISH_EXACT_SIGNED_SAVED_CHAT_DEVELOPMENT_CANDIDATE'; staged_commit text:=repeat('e',40);
 ci_ev uuid:=gen_random_uuid(); ci_run uuid:=gen_random_uuid(); ci_lease uuid:=gen_random_uuid(); ci_release uuid:=gen_random_uuid();
 ci_cap text:='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI';
 gap_ev uuid:=gen_random_uuid(); gap_run uuid:=gen_random_uuid(); gap_lease uuid:=gen_random_uuid(); gap_release uuid:=gen_random_uuid();
 gap_cap text:='RECORD_EXACT_SIGNED_CHAT_GOAL_GAP';
BEGIN
 INSERT INTO reality_internal.exact_recovery_guard_fixture VALUES(sid,jsonb_build_object(
  'status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',own,'shift_id',sid,'continuity_root_id',root,
  'continuity_head_sha256',h,'revision',2,'worldline_parent_links_verified',true,'unverified_handoffs',0,'execution_authorized',false,
  'obligations',jsonb_build_array(jsonb_build_object('original_work_id',original,'source_ref',src,'continuity_identity_verified',true,
   'source_proof_verified',true,'qualifier_digest_verified',true,'independent_original_outcome_verified',false))));
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(sid,own);
 INSERT INTO reality_internal.governed_employee_shift_worker_pulses_v1 VALUES(sid,own,'WAKE_RECEIVED',now());
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(run,'STARTED',now(),NULL);
 rt:=jsonb_build_object('continuity_root_id',root,'continuity_head_sha256',h,'continuity_revision',2,'source_ref',src,
  'original_work_id',original,'message_sha256',digest,'saved_chat_conversation_id',conv,'saved_chat_request_id',req2,
  'plan_fingerprint',plan,'target_deployment_id','ordinary-fixture')||
  '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","chat_goal_qualification_only":true,"production_changed":false,
    "child_execution_enabled":false,"parent_delivery_enabled":false,"independent_gateway_ci_verified":true,
    "independent_qualification_branch_verified":true}'::jsonb;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(rel,own,sid,'CLAIMED_ONCE',sha,'fixture-ref',act,
  rt,now()-interval '1 minute',now(),'ordinary-fixture','ordinary-fixture-alias',now()+interval '50 minutes');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(own,sid,run,sha,lease,rel,'NORMAL_SIGNED_SHIFT',ARRAY[act],'fixture-ref');
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '40 minutes');
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(ev,own,sid,original,src,h,2,rel,run,1,gen_random_uuid(),
  act,'QUALIFIER_PROOF_CHANGED','SHADOW_PENDING','sha256:'||digest,prior,
  'sha256:'||encode(sha256(convert_to(sid::text||'|'||original||'|'||h||'|2|'||prior||'|sha256:'||digest,'UTF8')),'hex'),NULL);
 dv:=jsonb_build_object('version','reality-chat-new-development-v1','objective','fixture feature requirement','phase','QUEUED','original_work_id',original,'source_ref',src,'source_sha256',digest,'release_sha',sha,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 INSERT INTO public.reality_chat_messages VALUES(msg,'user',own,conv,req,body),(peer,'user',own,conv,req2,body);
 INSERT INTO reality_internal.chat_work_handoffs_v1(message_id,owner_id,conversation_id,request_id,message_sha256,development,shift_id,plan_fingerprint)
 VALUES(msg,own,conv,req,digest,dv,sid,plan),(peer,own,conv,req2,digest,dv,sid,plan);
 IF public.reality_claim_exact_saved_chat_development_v1(ev,run,lease,sha) IS NOT NULL
 THEN RAISE EXCEPTION 'DIFFERENT_CHAT_REQUEST_REACHED_BUILDER';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=jsonb_set(rt,'{saved_chat_request_id}',to_jsonb(req)) WHERE claim_id=rel;
 received:=public.reality_claim_exact_saved_chat_development_v1(ev,run,lease,sha);
 IF NOT coalesce(received @> jsonb_build_object('status','SIGNED_NEW_DEVELOPMENT_SOURCE_LEASED','message_id',msg,'wake_event_id',ev),false)
 OR (received->>'claim_expires_at')::timestamptz IS DISTINCT FROM now()+interval '40 minutes'
 OR public.reality_claim_exact_saved_chat_development_v1(ev,run,lease,sha) IS NOT NULL
 THEN RAISE EXCEPTION 'BUILDER_CLAIM_NOT_EXACT_BOUNDED_AND_ONE_USE: %',received;END IF;
 UPDATE reality_internal.chat_work_handoffs_v1 SET development=development||
  jsonb_build_object('phase','DRAFT_GENERATED','model_generated',true,'independent_ci_verified',false,'candidate',draft,
   'evidence',jsonb_build_object('candidate_sha256',candidate,'result','MODEL_CANDIDATE_UNTESTED_NO_INSTALLATION'))
 WHERE message_id=msg;
 IF public.reality_ack_exact_saved_chat_development_v1(ev,run,lease,sha,'sha256:'||repeat('0',64)) IS NOT NULL
 THEN RAISE EXCEPTION 'FOREIGN_DRAFT_ACKNOWLEDGED';END IF;
 received:=public.reality_ack_exact_saved_chat_development_v1(ev,run,lease,sha,candidate);
 IF NOT coalesce(received @> jsonb_build_object('status','EXACT_SAVED_CHAT_DEVELOPMENT_DRAFT_REOBSERVED',
  'original_work_id',original,'installation_authorized',false,'replay_authorized',false),false)
 OR public.reality_ack_exact_saved_chat_development_v1(ev,run,lease,sha,candidate) IS NOT NULL
 OR (SELECT development->>'phase' FROM reality_internal.chat_work_handoffs_v1 WHERE message_id=peer) IS DISTINCT FROM 'QUEUED'
 THEN RAISE EXCEPTION 'DRAFT_RETURN_NOT_EXACT_OR_NEIGHBOR_MUTATED: %',received;END IF;
 IF public.reality_read_next_chat_new_development_candidate_v2()->>'message_id'=msg::text
 THEN RAISE EXCEPTION 'LEGACY_SELECTOR_EXPOSED_SIGNED_DRAFT';END IF;
 BEGIN
  PERFORM public.reality_fence_chat_new_development_publish_v1(msg,candidate);
  RAISE EXCEPTION 'LEGACY_FENCE_ACCEPTED_SIGNED_DRAFT';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'CHAT_DEV_ONE_USE_PUBLISH_FENCE_DRIFT' THEN RAISE;END IF; END;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp() WHERE run_id=run;
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(pub_run,'STARTED',now(),NULL);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(pub_release,own,sid,'CLAIMED_ONCE',sha,'fixture-ref',pub_cap,
  rt||jsonb_build_object('saved_chat_request_id',req,'candidate_publish_only',true,'saved_chat_draft_event_id',ev,
   'saved_chat_candidate_sha256',candidate),now()-interval '1 minute',now(),'ordinary-fixture','publish-fixture-alias',now()+interval '50 minutes');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(own,sid,pub_run,sha,pub_lease,pub_release,'NORMAL_SIGNED_SHIFT',ARRAY[pub_cap],'fixture-ref');
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(pub_lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '30 minutes');
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(pub_ev,own,sid,original,src,h,2,pub_release,pub_run,1,gen_random_uuid(),
  pub_cap,'QUALIFIER_PROOF_CHANGED','SHADOW_PENDING','sha256:'||digest,prior,
  'sha256:'||encode(sha256(convert_to(sid::text||'|'||original||'|'||h||'|2|'||prior||'|sha256:'||digest,'UTF8')),'hex'),NULL);
 IF public.reality_fence_exact_saved_chat_publish_candidate_v1(ev,run,lease,sha,candidate)->>'status'
  IS DISTINCT FROM 'NO_EXACT_SAVED_CHAT_PUBLICATION_SCOPE'
 OR public.reality_fence_exact_saved_chat_publish_candidate_v1(pub_ev,pub_run,lease,sha,candidate)->>'status'
  IS DISTINCT FROM 'NO_EXACT_SAVED_CHAT_PUBLICATION_SCOPE'
 OR public.reality_fence_exact_saved_chat_publish_candidate_v1(pub_ev,pub_run,pub_lease,sha,'sha256:'||repeat('0',64))->>'status'
  IS DISTINCT FROM 'NO_EXACT_SAVED_CHAT_PUBLICATION_SCOPE'
 THEN RAISE EXCEPTION 'DRAFT_AUTHORITY_WRONG_LEASE_OR_WRONG_DIGEST_ALLOWED_PUBLICATION';END IF;
 received:=public.reality_fence_exact_saved_chat_publish_candidate_v1(pub_ev,pub_run,pub_lease,sha,candidate);
 IF NOT coalesce(received @> jsonb_build_object('status','EXACT_CHAT_DEVELOPMENT_PUBLISH_FENCED','message_id',msg,
  'publish_event_id',pub_ev,'installation_authorized',false),false)
 OR public.reality_fence_exact_saved_chat_publish_candidate_v1(pub_ev,pub_run,pub_lease,sha,candidate)->>'status'
  IS DISTINCT FROM 'NO_EXACT_SAVED_CHAT_PUBLICATION_SCOPE'
 THEN RAISE EXCEPTION 'SIGNED_PUBLICATION_FENCE_MISSING_OR_REPLAYED: %',received;END IF;
 -- Fixture for the existing provider recorder's durable stage shape. The test
 -- has no provider traffic; its receipt is used only for native acknowledgement.
 UPDATE reality_internal.chat_work_handoffs_v1
 SET development=(development-'candidate')||jsonb_build_object('phase','CANDIDATE_STAGED',
  'evidence',(development->'evidence')||jsonb_build_object('artifact_commit_sha',staged_commit,
   'provider_verified',true,'feature_acceptance_verified',false))
 WHERE message_id=msg;
 received:=public.reality_ack_exact_saved_chat_candidate_staged_v1(pub_ev,pub_run,pub_lease,sha,staged_commit);
 IF NOT coalesce(received @> jsonb_build_object('status','EXACT_SAVED_CHAT_CANDIDATE_STAGE_REOBSERVED',
  'artifact_commit_sha',staged_commit,'independent_ci_verified',false,'installation_authorized',false,'replay_authorized',false),false)
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_PUBLICATION_ACK_MISSING: %',received;END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp() WHERE run_id=pub_run;
 IF public.reality_read_exact_saved_chat_ci_release_direction_v1(own,sid,sha,original,src,root,h,2,plan) IS NOT NULL
 THEN RAISE EXCEPTION 'CANDIDATE_CI_RELEASE_DIRECTION_BEFORE_PUBLISHER_LEASE_CLOSED'; END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=pub_lease;
 received:=public.reality_read_exact_saved_chat_ci_release_direction_v1(own,sid,sha,original,src,root,h,2,plan);
 IF NOT coalesce(received @> jsonb_build_object(
  'status','EXACT_SAVED_CHAT_CI_PUBLICATION_READY_FOR_RELEASE_QUALIFICATION',
  'source_receipt_sha256','sha256:'||digest,'release_activated',false,'owner_approval_granted',false,
  'execution_authorized',false,'installation_authorized',false,
  'publication_scope',jsonb_build_object('saved_chat_publish_event_id',pub_ev,'saved_chat_artifact_commit_sha',staged_commit)),false)
 OR public.reality_read_exact_saved_chat_ci_release_direction_v1(own,sid,sha,original,src,root,h,3,plan) IS NOT NULL
 OR public.reality_read_exact_saved_chat_ci_release_direction_v1(own,sid,sha,original,'supabase:reality_chat_messages:'||peer::text,root,h,2,plan) IS NOT NULL
 OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE capability_key=ci_cap AND shift_id=sid)
 THEN RAISE EXCEPTION 'CANDIDATE_CI_DIRECTION_NOT_EXACT_PREAPPROVAL_READ: %',received; END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL WHERE claim_id=pub_lease;
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(ci_run,'STARTED',now(),NULL);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(ci_release,own,sid,'CLAIMED_ONCE',sha,'fixture-ref',ci_cap,
  rt||jsonb_build_object('saved_chat_request_id',req,'candidate_ci_only',true,'saved_chat_publish_event_id',pub_ev,
   'saved_chat_candidate_sha256',candidate,'saved_chat_artifact_commit_sha',staged_commit),
  now()-interval '1 minute',now(),'ordinary-fixture','ci-fixture-alias',now()+interval '50 minutes');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(own,sid,ci_run,sha,ci_lease,ci_release,'NORMAL_SIGNED_SHIFT',ARRAY[ci_cap],'fixture-ref');
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(ci_lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '30 minutes');
 UPDATE reality_internal.chat_work_handoffs_v1 SET development=development||
  jsonb_build_object('independent_ci_verified',false) WHERE message_id=msg;
 IF reality_internal.stage_exact_saved_chat_ci_wake_v1(ci_release) IS NOT NULL
 THEN RAISE EXCEPTION 'CANDIDATE_CI_WOKE_BEFORE_PUBLISHER_LEASE_CLOSED'; END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=pub_lease;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_at=NULL WHERE claim_id=ci_release;
 IF reality_internal.stage_exact_saved_chat_ci_wake_v1(ci_release) IS NOT NULL
 THEN RAISE EXCEPTION 'CANDIDATE_CI_WOKE_BEFORE_ALIAS_OBSERVED'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_at=clock_timestamp() WHERE claim_id=ci_release;
 ci_ev:=reality_internal.stage_exact_saved_chat_ci_wake_v1(ci_release);
 IF ci_ev IS NULL OR reality_internal.stage_exact_saved_chat_ci_wake_v1(ci_release) IS NOT NULL
  OR (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 e WHERE e.event_id=ci_ev AND e.owner_id=own
   AND e.shift_id=sid AND e.signal_next_action=ci_cap AND e.source_receipt_sha256='sha256:'||digest
   AND e.governed_wake_requested_at IS NOT NULL AND e.governed_wake_request_id IS NULL)<>1
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_CI_WAKE_NOT_STAGED_ONCE'; END IF;
 -- The existing transport owns nonce and request; this test has no network.
 UPDATE reality_internal.final_loop_resume_events_v1
 SET governed_wake_request_id=1,governed_wake_nonce=gen_random_uuid(),governed_wake_worker_run_id=ci_run WHERE event_id=ci_ev;
 IF public.reality_record_exact_saved_chat_candidate_ci_v1(ci_ev,pub_run,pub_lease,sha,staged_commit,12222)->>'status'
  IS DISTINCT FROM 'NO_EXACT_SAVED_CHAT_CANDIDATE_CI_SCOPE'
 OR public.reality_record_exact_saved_chat_candidate_ci_v1(ci_ev,ci_run,ci_lease,sha,repeat('f',40),12222)->>'status'
  IS DISTINCT FROM 'NO_EXACT_SAVED_CHAT_CANDIDATE_CI_SCOPE'
 THEN RAISE EXCEPTION 'WRONG_VERIFIER_OR_ARTIFACT_ACCEPTED';END IF;
 received:=public.reality_record_exact_saved_chat_candidate_ci_v1(ci_ev,ci_run,ci_lease,sha,staged_commit,12222);
 IF NOT coalesce(received @> jsonb_build_object('status','CHAT_DEVELOPMENT_INDEPENDENT_SOURCE_SYNTAX_CI_VERIFIED',
  'verification_event_id',ci_ev,'artifact_commit_sha',staged_commit,'ci_run_id',12222,
  'execution_authorized',false,'installation_authorized',false,'feature_acceptance_verified',false),false)
 OR public.reality_record_exact_saved_chat_candidate_ci_v1(ci_ev,ci_run,ci_lease,sha,staged_commit,12222)->>'status'
  IS DISTINCT FROM 'NO_EXACT_SAVED_CHAT_CANDIDATE_CI_SCOPE'
 THEN RAISE EXCEPTION 'EXACT_SAVED_CHAT_CI_RETURN_MISSING_OR_REPLAYED: %',received;END IF;
 -- A positive syntax receipt leaves a gap. A distinct signed wake
 -- can record that gap only after the independently signed CI lane closes.
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(gap_run,'STARTED',now(),NULL);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(gap_release,own,sid,'CLAIMED_ONCE',sha,'fixture-ref',gap_cap,
  rt||jsonb_build_object('saved_chat_request_id',req,'saved_chat_ci_event_id',ci_ev,'saved_chat_ci_run_id',12222,
    'saved_chat_artifact_commit_sha',staged_commit),now()-interval '1 minute',now(),'ordinary-fixture','gap-fixture-alias',now()+interval '50 minutes');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(own,sid,gap_run,sha,gap_lease,gap_release,'NORMAL_SIGNED_SHIFT',ARRAY[gap_cap],'fixture-ref');
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(gap_lease,'preview-governed-employee-shift-worker',NULL,now()-interval '1 minute',now()+interval '30 minutes');
 INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES(gap_ev,own,sid,original,src,h,2,gap_release,gap_run,1,gen_random_uuid(),gap_cap,
  'QUALIFIER_PROOF_CHANGED','SHADOW_PENDING','sha256:'||digest,prior,
  'sha256:'||encode(sha256(convert_to(sid::text||'|'||original||'|'||h||'|2|'||prior||'|sha256:'||digest,'UTF8')),'hex'),NULL);
 IF public.reality_record_exact_signed_chat_goal_gap_v1(gap_ev,gap_run,gap_lease,sha)->>'status'
   IS DISTINCT FROM 'NO_UNRECORDED_SIGNED_CHAT_GOAL_ACCEPTANCE_GAP'
 THEN RAISE EXCEPTION 'GOAL_GAP_ADVANCED_BEFORE_CI_WORKER_CLOSED';END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',finished_at=clock_timestamp() WHERE run_id=ci_run;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=ci_lease;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=jsonb_set(runtime_scope,'{saved_chat_ci_run_id}','12223') WHERE claim_id=gap_release;
 IF public.reality_record_exact_signed_chat_goal_gap_v1(gap_ev,gap_run,gap_lease,sha)->>'status'
   IS DISTINCT FROM 'NO_UNRECORDED_SIGNED_CHAT_GOAL_ACCEPTANCE_GAP'
 THEN RAISE EXCEPTION 'WRONG_CI_RUN_REACHED_GOAL_GAP';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=jsonb_set(runtime_scope,'{saved_chat_ci_run_id}','12222') WHERE claim_id=gap_release;
 received:=public.reality_record_exact_signed_chat_goal_gap_v1(gap_ev,gap_run,gap_lease,sha);
 IF NOT coalesce(received @> jsonb_build_object('status','CHAT_DEVELOPMENT_GOAL_GAP_SOURCE_BOUND_RECEIPTED',
   'message_id',msg,'wake_event_id',gap_ev,'durable_chat_goal_receipt_reobserved',true,'source_sha256',digest,
   'installation_authorized',false,'original_job_completed',false,'feature_acceptance_verified',false),false)
  OR public.reality_record_exact_signed_chat_goal_gap_v1(gap_ev,gap_run,gap_lease,sha) IS NOT NULL
  OR (SELECT development->>'phase' FROM reality_internal.chat_work_handoffs_v1 WHERE message_id=peer) IS DISTINCT FROM 'QUEUED'
 THEN RAISE EXCEPTION 'EXACT_GOAL_GAP_HANDOFF_UNVERIFIED: %',received;END IF;
END $ordinary$;
RESET ROLE;
SELECT 'EXACT_ORDINARY_SAVED_CHAT_DRAFT_LEASE_AND_RETURN_NO_REPLAY';
SELECT 'EXACT_SAVED_CHAT_PUBLICATION_FENCE_AND_STAGE_RETURN_NO_REPLAY';
SELECT 'EXACT_SAVED_CHAT_INDEPENDENT_CANDIDATE_CI_RETURN_NO_REPLAY';
SELECT 'EXACT_SAVED_CHAT_CI_DIRECTION_BINDS_CLOSED_PUBLICATION_BEFORE_APPROVAL';
SELECT 'EXACT_SAVED_CHAT_CI_WAKE_STAGED_ONCE_AFTER_SIGNED_PUBLICATION';
SELECT 'EXACT_SAVED_CHAT_SYNTAX_CI_RETURNS_DURABLE_GOAL_GAP_WITHOUT_AUTHORITY';
ROLLBACK;
