-- Isolate rehearsal candidate only. The owner and service cannot directly
-- insert an approval or change the exact binding after preparation.
CREATE FUNCTION reality_internal.current_isolate_recovery_v1(s jsonb) RETURNS boolean
LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE p jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR NOT coalesce(s @> '{"target_environment":"ISOLATED_PREVIEW","authority_lane":"ISOLATED_EXACT_RECOVERY","runtime_database_project_ref":"txqgqqievsttobujcsli","same_original_recovery_v2":true,"capability_key":"PREPARE_EXACT_SAME_ORIGINAL_RECOVERY","release_ref":"reality/isolated-openai-governance-gateway-20261108","installation_authorized":false,"replay_authorized":false,"production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,"exact_runtime_database_contract_verified":true}'::jsonb,false)
 OR s ?| array['source_check_only','diagnostic_only','private_recovery_failure_v1','execution_authorized']
 OR coalesce(s->>'target_deployment_id','')!~'^dpl_[A-Za-z0-9_-]+$'
 OR coalesce(s->>'scheduled_alias','')!~'^[a-z0-9-]+[.]vercel[.]app$'
 OR coalesce(s->>'release_sha','')!~'^[a-f0-9]{40}$'
 OR coalesce(s->>'source_ref','')!~'^https://github[.]com/maloney2323/Reality/(pull|issues)/[1-9][0-9]*$'
 OR coalesce(s->>'independent_ci_run_id','')!~'^[1-9][0-9]*$'
 OR coalesce(s->>'provider_release_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(s->>'independent_isolation_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN false; END IF;
 PERFORM 1 FROM reality_internal.governed_employee_shifts_v1 x JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.shift_id=x.shift_id AND w.owner_id=x.owner_id AND w.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=(s->>'shift_id')::uuid AND x.owner_id=(s->>'owner_id')::uuid AND w.state='ACTIVE'
 AND x.closed_at IS NULL AND x.planned_end_at>clock_timestamp() FOR UPDATE OF x,w;
 IF NOT FOUND THEN RETURN false; END IF;
 p:=public.reality_read_exact_recovery_release_evidence_v2((s->>'owner_id')::uuid,(s->>'shift_id')::uuid,
 s->>'original_work_id',s->>'source_ref',s->>'source_proof_sha256',(s->>'continuity_root_id')::uuid,
 s->>'continuity_head_sha256',(s->>'continuity_revision')::bigint,s->>'plan_fingerprint');
 RETURN coalesce(p->>'status'='EXACT_RECOVERY_RELEASE_EVIDENCE_READ_ONLY'
 AND p->>'failed_recovery_evidence_sha256'=s->>'failed_recovery_evidence_sha256',false);
END $$;
REVOKE ALL ON FUNCTION reality_internal.current_isolate_recovery_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.reality_prepare_isolate_recovery_release_v1(p_scope jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE fp text; r record;
BEGIN
 IF NOT reality_internal.current_isolate_recovery_v1(p_scope) THEN RETURN NULL; END IF;
 fp:='sha256:'||encode(sha256(convert_to(p_scope::text,'UTF8')),'hex');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(owner_id,shift_id,scheduled_alias,release_sha,release_ref,capability_key,
 previous_release_sha,previous_release_ref,independent_ci_run_id,provider_release_proof_sha256,independent_isolation_proof_sha256,proposal_fingerprint,runtime_scope,expires_at)
 VALUES((p_scope->>'owner_id')::uuid,(p_scope->>'shift_id')::uuid,p_scope->>'scheduled_alias',p_scope->>'release_sha',p_scope->>'release_ref',p_scope->>'capability_key',
 p_scope->>'previous_release_sha',p_scope->>'previous_release_ref',(p_scope->>'independent_ci_run_id')::bigint,p_scope->>'provider_release_proof_sha256',
 p_scope->>'independent_isolation_proof_sha256',fp,p_scope,clock_timestamp()+interval '15 minutes') ON CONFLICT DO NOTHING;
 SELECT * INTO r FROM reality_internal.governed_worker_release_approvals_v1 WHERE proposal_fingerprint=fp AND runtime_scope=p_scope
 AND expires_at>clock_timestamp() AND state IN ('PREPARED','APPROVED_ONCE');
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED','request_id',r.request_id,'proposal_fingerprint',fp,
 'runtime_scope',p_scope,'owner_id',r.owner_id,'shift_id',r.shift_id,'release_sha',r.release_sha,'release_ref',r.release_ref,
 'scheduled_alias',r.scheduled_alias,'capability_key',r.capability_key,'target_environment','ISOLATED_PREVIEW',
 'owner_approval_granted',r.state='APPROVED_ONCE','execution_authorized',false,'production_changed',false,'release_changed',false);
END $$;
REVOKE ALL ON FUNCTION public.reality_prepare_isolate_recovery_release_v1(jsonb) FROM PUBLIC,authenticated,anon;
GRANT EXECUTE ON FUNCTION public.reality_prepare_isolate_recovery_release_v1(jsonb) TO service_role;
CREATE FUNCTION public.reality_claim_isolate_recovery_release_v1(p_request_id uuid,p_receipt text,p_scope jsonb,p_observed_deployment text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE r record; c uuid:=gen_random_uuid(); ev uuid;
BEGIN
 SELECT * INTO r FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=p_request_id
 AND state='APPROVED_ONCE' AND runtime_scope=p_scope AND approval_receipt_sha256=p_receipt
 AND p_observed_deployment=runtime_scope->>'target_deployment_id' AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND OR NOT reality_internal.current_isolate_recovery_v1(p_scope) THEN RETURN NULL; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='CLAIMED_ONCE',claim_id=c,claimed_at=clock_timestamp()
 WHERE request_id=p_request_id AND state='APPROVED_ONCE' AND expires_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_at=clock_timestamp(),provider_alias_observed_deployment_id=p_observed_deployment
 WHERE request_id=p_request_id AND claim_id=c;
 ev:=reality_internal.stage_exact_same_original_recovery_wake_v2(c);
 IF ev IS NULL THEN RAISE EXCEPTION 'NO_EXACT_WAKE'; END IF;
 RETURN jsonb_build_object('claim_id',c,'event_id',ev,'original_work_id',p_scope->>'original_work_id','installation_authorized',false,'replay_authorized',false);
END $$;
REVOKE ALL ON FUNCTION public.reality_claim_isolate_recovery_release_v1(uuid,text,jsonb,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_isolate_recovery_release_v1(uuid,text,jsonb,text) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_owner_approve_governed_signed_worker_release_v1(p_request_id uuid, p_proposal_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE rec record; receipt text; now_at timestamptz :=
 pg_catalog.clock_timestamp();
BEGIN
 IF pg_catalog.current_setting('request.jwt.claim.role',true)<>'authenticated'
    OR auth.uid() IS NULL
    OR p_proposal_fingerprint !~ '^sha256:[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_AUTHENTICATED_OWNER_REQUIRED';
 END IF;
 SELECT * INTO rec
 FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND owner_id=auth.uid()
   AND proposal_fingerprint=p_proposal_fingerprint
   AND state='PREPARED' AND expires_at>now_at FOR UPDATE;
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_OWNER_PACKET_NOT_APPROVABLE',
   'owner_approval_granted',false);
 END IF;
 IF rec.runtime_scope->>'authority_lane'='ISOLATED_HISTORICAL_CHECKPOINT' AND
   (reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
    OR pg_catalog.current_setting('request.jwt.claim.role',true) IS DISTINCT FROM 'authenticated'
    OR rec.runtime_scope->>'runtime_database_project_ref' IS DISTINCT FROM 'txqgqqievsttobujcsli')
 THEN RETURN pg_catalog.jsonb_build_object('status','ISOLATED_CHECKPOINT_APPROVAL_SCOPE_UNVERIFIED','owner_approval_granted',false);
 END IF;
 IF rec.runtime_scope->>'authority_lane'='ISOLATED_EXACT_RECOVERY' AND
  (current_setting('request.jwt.claim.role',true) IS DISTINCT FROM 'authenticated' OR
   NOT reality_internal.current_isolate_recovery_v1(rec.runtime_scope) OR rec.expires_at<=clock_timestamp())
 THEN RETURN NULL; END IF;
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|','APPROVED',p_request_id::text,
   rec.proposal_fingerprint,rec.owner_id::text,now_at::text),'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET state='APPROVED_ONCE',approved_at=now_at,
  approval_receipt_sha256=receipt
 WHERE request_id=rec.request_id AND state='PREPARED';
 -- Only a fresh, exact approval may publish the initial diagnostic
 -- evidence wake. The existing resume trigger owns transport.
 IF rec.runtime_scope->>'authority_lane'='ISOLATED_HISTORICAL_CHECKPOINT'
  AND pg_catalog.current_setting('reality.runtime.isolated_checkpoint_wake_enabled',true)='true'
 THEN
  INSERT INTO reality_internal.final_loop_resume_conditions_v1(
   shift_id,owner_id,original_work_id,source_ref,condition_kind,subscribed_receipt_sha256,
   continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition)
  VALUES(rec.shift_id,rec.owner_id,rec.runtime_scope->>'original_work_id',rec.runtime_scope->>'source_ref',
   'VERIFIED_INVESTIGATION_REVIEW',receipt,rec.runtime_scope->>'continuity_head_sha256',
   (rec.runtime_scope->>'continuity_revision')::bigint,'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',
   '[]'::jsonb,'RECOVER')
  ON CONFLICT DO NOTHING;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
   WHERE c.shift_id=rec.shift_id AND c.owner_id=rec.owner_id AND c.original_work_id=rec.runtime_scope->>'original_work_id'
    AND c.source_ref=rec.runtime_scope->>'source_ref' AND c.condition_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND c.subscribed_receipt_sha256=receipt AND c.continuity_head_sha256=rec.runtime_scope->>'continuity_head_sha256'
    AND c.continuity_revision=(rec.runtime_scope->>'continuity_revision')::bigint)
  THEN RAISE EXCEPTION 'ISOLATED_CHECKPOINT_RESUME_CONDITION_CONFLICT';END IF;
  INSERT INTO reality_internal.final_loop_resume_events_v1(
   event_id,shift_id,owner_id,original_work_id,source_ref,signal_kind,source_receipt_sha256,
   previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,signal_next_action)
  VALUES((rec.runtime_scope->>'event_id')::uuid,rec.shift_id,rec.owner_id,rec.runtime_scope->>'original_work_id',
   rec.runtime_scope->>'source_ref','VERIFIED_INVESTIGATION_REVIEW',rec.runtime_scope->>'investigation_receipt_sha256',receipt,
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.concat_ws('|',rec.shift_id,rec.runtime_scope->>'original_work_id',
     rec.runtime_scope->>'continuity_head_sha256',rec.runtime_scope->>'continuity_revision',
     receipt,rec.runtime_scope->>'investigation_receipt_sha256'),'UTF8')),'hex'),
   rec.runtime_scope->>'continuity_head_sha256',(rec.runtime_scope->>'continuity_revision')::bigint,
   'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY');
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
  'owner_id',rec.owner_id,'shift_id',rec.shift_id,
  'release_sha',rec.release_sha,'release_ref',rec.release_ref,
  'scheduled_alias',rec.scheduled_alias,
  'capability_key',rec.capability_key,'receipt_sha256',receipt,
  'approved_at',now_at,'target_environment','ISOLATED_PREVIEW',
  'production_change_permitted',false,'release_changed',false);
END $function$
;
REVOKE ALL ON FUNCTION public.reality_owner_approve_governed_signed_worker_release_v1(uuid,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_approve_governed_signed_worker_release_v1(uuid,text) TO authenticated;
CREATE OR REPLACE FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(p_owner_id uuid, p_shift_id uuid, p_release_sha text, p_scheduled_alias text, p_capability_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_APPROVAL_READ_SERVICE_ONLY';
 END IF;
 SELECT * INTO a FROM
  reality_internal.governed_worker_release_approvals_v1
 WHERE owner_id=p_owner_id AND shift_id=p_shift_id
   AND release_sha=p_release_sha AND scheduled_alias=p_scheduled_alias
   AND capability_key=p_capability_key
   AND p_capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND state='APPROVED_ONCE'
   AND expires_at>pg_catalog.clock_timestamp();
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_OWNER_APPROVAL_NOT_FOUND',
   'owner_approval_granted',false);
 END IF;
 IF a.runtime_scope->>'authority_lane'='ISOLATED_EXACT_RECOVERY' THEN
  IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED','authority_origin','EXACT_ISOLATED_RECOVERY_CHAT_APPROVAL',
    'request_id',a.request_id,'receipt_sha256',a.approval_receipt_sha256,'runtime_scope',a.runtime_scope,
    'approved_at',a.approved_at,'expires_at',a.expires_at,'production_change_permitted',false);
 END IF;
 IF a.runtime_scope->>'authority_lane'='ISOLATED_HISTORICAL_CHECKPOINT' THEN
  IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
    OR a.runtime_scope->>'runtime_database_project_ref' IS DISTINCT FROM 'txqgqqievsttobujcsli'
  THEN RETURN pg_catalog.jsonb_build_object('status','SIGNED_RELEASE_EXACT_OWNER_APPROVAL_NOT_FOUND','owner_approval_granted',false);
  END IF;
  RETURN pg_catalog.jsonb_build_object('status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
    'authority_origin','EXACT_ISOLATED_OWNER_CHAT_APPROVAL','target_environment','ISOLATED_PREVIEW',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'release_sha',a.release_sha,'release_ref',a.release_ref,
    'scheduled_alias',a.scheduled_alias,'capability_key',a.capability_key,
    'request_id',a.request_id,'receipt_sha256',a.approval_receipt_sha256,
    'approved_at',a.approved_at,'expires_at',a.expires_at,'runtime_scope',a.runtime_scope,
    'production_change_permitted',false);
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
  'owner_id',a.owner_id,'shift_id',a.shift_id,
  'release_sha',a.release_sha,'release_ref',a.release_ref,
  'scheduled_alias',a.scheduled_alias,
  'capability_key',a.capability_key,
  'receipt_sha256',a.approval_receipt_sha256,
  'approved_at',a.approved_at,
  'target_environment','ISOLATED_PREVIEW',
  'production_change_permitted',false);
END $function$
;
REVOKE ALL ON FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(uuid,uuid,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(uuid,uuid,text,text,text) TO service_role;
CREATE FUNCTION reality_internal.protect_isolate_recovery_v1() RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
 IF current_user<>'postgres' AND ((TG_OP<>'INSERT' AND OLD.runtime_scope->>'authority_lane'='ISOLATED_EXACT_RECOVERY')
 OR (TG_OP<>'DELETE' AND NEW.runtime_scope->>'authority_lane'='ISOLATED_EXACT_RECOVERY'))
 THEN RAISE EXCEPTION 'PROTECTED_RECOVERY_RELEASE'; END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER protect_isolate_recovery BEFORE INSERT OR UPDATE OR DELETE ON reality_internal.governed_worker_release_approvals_v1
FOR EACH ROW EXECUTE FUNCTION reality_internal.protect_isolate_recovery_v1();
