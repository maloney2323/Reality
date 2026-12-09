
SET ROLE service_role;
DO $case$
DECLARE own uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); historical uuid:=gen_random_uuid();
 root uuid:=gen_random_uuid(); world uuid:=gen_random_uuid(); claim uuid:=gen_random_uuid();
 ev uuid:=gen_random_uuid(); run uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid();
 jobs uuid[]:=ARRAY[gen_random_uuid(),gen_random_uuid()];
 h text:='sha256:'||repeat('a',64); proof text:='sha256:'||repeat('b',64);
 prior text:='sha256:'||repeat('d',64); build text:=repeat('c',40); x jsonb; packet jsonb;
 key text:='VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI'; src text; orig text; g jsonb;
 obligations jsonb:='[]'; scope jsonb:='[]';
BEGIN
 INSERT INTO reality_internal.governed_employee_shifts_v1
  (owner_id,shift_id,status,authorized_at,planned_start_at,planned_end_at,plan_fingerprint)
 VALUES(own,sid,'AWAITING_EXACT_ORIGINAL_WORK',now(),now()-interval '1 hour','infinity',h);
 FOR i IN 1..2 LOOP
  orig:='work:'||lpad(i::text,32,'0');src:='https://github.com/example/reality/pull/'||i;
  INSERT INTO reality_internal.riley_pr_review_originals_v1
   (phase,attempts,claim_id,owner_id,shift_id,created_at,source_ref,original_work_id,source_proof_sha256)
   VALUES('BLOCKED',0,gen_random_uuid(),own,sid,now()+i*interval '1 second',src,orig,proof);
  INSERT INTO reality_internal.governed_employee_shift_steps_v1 (state,shift_id,source_ref,step_index,proof_sha256,source_status)
   VALUES('SOURCE_CHECKED',sid,src,2,proof,'OPEN_PULL_REQUEST');
  INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1
   (owner_id,source_ref,incident_id,origin_shift_id,claimed_shift_id,maintenance_kind,production_changed,original_job_completed,
    independent_review_status,independent_review_receipt_sha256)
   VALUES(own,src,jobs[i],historical,sid,'EMPLOYEE_QUALIFICATION_HANDOFF_STALLED',false,false,'NO_ORIGINAL_ADMISSION_CONFIRMED',proof);
  INSERT INTO reality_internal.owner_maintenance_external_regression_evidence_v1
   (owner_id,shift_id,source_ref,maintenance_id,staging_receipt_sha256) VALUES(own,sid,src,jobs[i],proof);
  INSERT INTO reality_internal.owner_maintenance_external_regression_signed_reviews_v1
   (owner_id,shift_id,source_ref,maintenance_id,final_receipt_sha256) VALUES(own,sid,src,jobs[i],proof);
  INSERT INTO reality_internal.signed_maintenance_ci_source_epochs_v1
   (owner_id,shift_id,source_ref,maintenance_id,recorded_at,epoch_status,receipt_sha256)
   VALUES(own,sid,src,jobs[i],now(),'SOURCE_EPOCH_ATTESTED_EXECUTABLE_RED_REQUIRED',proof);
  INSERT INTO reality_internal.owner_maintenance_signed_repair_handoffs_v1
   (owner_id,shift_id,source_ref,maintenance_id,origin_shift_id,production_changed,handoff_receipt_sha256,
    original_job_completed,installation_authorized,existing_original_work_id,source_epoch_receipt_sha256,
    independent_baseline_receipt_sha256,independent_diagnostic_receipt_sha256)
   VALUES(own,sid,src,jobs[i],historical,false,prior,false,false,orig,proof,proof,proof);
  scope:=scope||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('maintenance_id',jobs[i],'source_ref',src,
   'origin_shift_id',historical,'independent_review_receipt_sha256',proof));
  obligations:=obligations||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('original_work_id',orig,
   'source_ref',src,'continuity_identity_verified',true,'qualifier_digest_verified',true,'source_proof_verified',true,
   'independent_original_outcome_verified',false));
  INSERT INTO public.universe_events(entity_type,event_kind,epistemic_status,event_id,created_at,continuity_root_id,worldline_id,payload,provenance)
   VALUES('work','WORK','VERIFIED',gen_random_uuid(),now(),root,world,
    pg_catalog.jsonb_build_object('owner_id',own,'shift_id',sid,'original_work_id',orig,'original_source_ref',src,
     'verified_fact','CURRENT_ORIGINAL_REMAINS_UNFINISHED','original_job_completed',false,'production_changed',false,
     'signed_maintenance_step','NEXT_SIGNED_ORIGINAL_OBLIGATION_RECONCILED'),
    '{"authoritative_source":"service_role_existing_signed_shift"}');
 END LOOP;
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1
  (owner_id,shift_id,plan_fingerprint,mode,state,source_scope,authorized_at)
  VALUES(own,sid,h,'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS','ACTIVE',scope,now());
 x:=public.reality_read_same_original_postmaintenance_gate_v1(sid);
 IF x->>'original_work_id' IS DISTINCT FROM 'work:'||lpad('1',32,'0') OR x->>'next_action' IS DISTINCT FROM key THEN
  RAISE EXCEPTION 'fixture first original is not eligible: %',x;END IF;
 x:=reality_internal.read_original_postmaintenance_gate_scoped_v1(sid,orig,src,jobs[2]);
 IF x->>'original_work_id' IS DISTINCT FROM orig OR x->>'next_action' IS DISTINCT FROM key THEN
  RAISE EXCEPTION 'fixture second original is not eligible: %',x;END IF;
 g:=pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',own,'shift_id',sid,
  'continuity_root_id',root,'continuity_head_sha256',h,'revision',7,'worldline_parent_links_verified',true,'unverified_handoffs',0,
  'execution_authorized',false,'production_changed',false,'obligations',obligations);
 INSERT INTO reality_internal.lineage_shared_guard_fixture VALUES(sid,g);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (state,claim_id,owner_id,shift_id,claimed_at,release_ref,release_sha,runtime_scope,capability_key,scheduled_alias,
   provider_alias_observed_at,provider_alias_observed_deployment_id)
 VALUES('CLAIMED_ONCE',claim,own,sid,now()-interval '1 minute','fixture-release',build,
  '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","original_lineage_only":true,"diagnostic_only":false,
    "production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,
    "independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb||
  pg_catalog.jsonb_build_object('owner_id',own,'shift_id',sid,'maintenance_id',jobs[2],'plan_fingerprint',h,'target_deployment_id','fixture',
   'original_work_id',orig,'source_ref',src,'continuity_root_id',root,'continuity_revision',7,'continuity_head_sha256',h,
   'qualifier_receipt_sha256',proof),key,'fixture-alias',now(),'fixture');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1
  (owner_id,shift_id,worker_run_id,operating_lane,worker_lease_id,release_claim_id,running_release_ref,running_release_sha,registered_capabilities)
 VALUES(own,sid,run,'NORMAL_SIGNED_SHIFT',lease,claim,'fixture-release',build,ARRAY[key]);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1
  (claim_id,claimed_at,worker_key,lease_expires_at)
 VALUES(lease,now()-interval '1 minute','preview-governed-employee-shift-worker',now()+interval '1 hour');
 INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,started_at) VALUES(run,'STARTED',now());
 INSERT INTO reality_internal.final_loop_resume_events_v1
  (state,event_id,owner_id,shift_id,source_ref,signal_kind,original_work_id,signal_next_action,continuity_revision,
   governed_wake_nonce,source_receipt_sha256,continuity_head_sha256,event_causality_sha256,previous_receipt_sha256,
   governed_wake_request_id,governed_wake_worker_run_id,release_continuation_claim_id)
 VALUES('SHADOW_PENDING',ev,own,sid,src,'QUALIFIER_PROOF_CHANGED',orig,key,7,gen_random_uuid(),proof,h,
  'sha256:'||encode(sha256(convert_to(sid::text||'|'||orig||'|'||h||'|7|'||prior||'|'||proof,'UTF8')),'hex'),prior,1,run,claim);
 IF public.reality_stage_exact_signed_original_lineage_packet_v1(ev,gen_random_uuid(),lease,build) IS NOT NULL
  OR reality_internal.stage_original_lineage_packet_scoped_v1(sid,orig,src,jobs[2],NULL,NULL,NULL,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'unclaimed wake wrote a packet';END IF;
 UPDATE reality_internal.lineage_shared_guard_fixture SET guard=jsonb_set(guard,'{revision}','8');
 IF public.reality_stage_exact_signed_original_lineage_packet_v1(ev,run,lease,build) IS NOT NULL
  OR EXISTS(SELECT 1 FROM reality_internal.signed_original_lineage_packets_v1)
 THEN RAISE EXCEPTION 'stale event wrote a packet';END IF;
 UPDATE reality_internal.lineage_shared_guard_fixture SET guard=jsonb_set(guard,'{revision}','7');
 x:=public.reality_read_exact_signed_original_lineage_scope_v1(ev,run,lease,build);
 IF x->>'original_work_id' IS DISTINCT FROM orig THEN RAISE EXCEPTION 'exact scope expected second original: %',x;END IF;
 x:=public.reality_stage_exact_signed_original_lineage_packet_v1(ev,run,lease,build);
 IF x->>'status' IS DISTINCT FROM 'SIGNED_ORIGINAL_LINEAGE_EVIDENCE_PACKET_DURABLE'
  OR x->>'original_work_id' IS DISTINCT FROM orig OR x->'original_claim_admitted' IS DISTINCT FROM 'false'::jsonb
  OR (SELECT array_agg(original_work_id) FROM reality_internal.signed_original_lineage_packets_v1) IS DISTINCT FROM ARRAY[orig]
 THEN RAISE EXCEPTION 'wrong original or missing committed packet: %',x;END IF;
 packet:=public.reality_read_exact_signed_original_lineage_packet_v1(ev,run,lease,build);
 IF packet->>'status' IS DISTINCT FROM 'SIGNED_ORIGINAL_LINEAGE_EVIDENCE_INDEPENDENTLY_READ'
  OR packet->>'packet_id' IS DISTINCT FROM x->>'packet_id' OR packet->>'continuity_root_id' IS DISTINCT FROM root::text
  OR packet->'original_job_completed' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'wrong packet returned: %',packet;END IF;
END $case$;
RESET ROLE;
ROLLBACK;
