-- Unchanged function bodies from the existing frozen-test builder and journal. Test-only.
CREATE OR REPLACE FUNCTION reality_internal.read_signed_diagnostic_test_build_event_v1(
 p_shift_id uuid,p_worker_run_id uuid,p_release_sha text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $draft_event$
DECLARE e record; d jsonb;
BEGIN
 IF current_user<>'service_role' THEN RETURN NULL;END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=p_worker_run_id
  AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND w.running_release_sha=p_release_sha
  AND 'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'=ANY(w.registered_capabilities)
  AND 'REQUALIFY_EXISTING_CONTINUITY_SOURCE'=ANY(w.registered_capabilities)
  AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.release_sha=w.running_release_sha AND a.release_ref=w.running_release_ref
  AND a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.state='CLAIMED_ONCE'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>clock_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>=l.claimed_at
  AND run.started_at>clock_timestamp()-interval '3 minutes'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.owner_id=w.owner_id AND pulse.shift_id=w.shift_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>clock_timestamp()-interval '3 minutes'
 WHERE ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND ev.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
  AND ev.state='SHADOW_PENDING' AND ev.governed_wake_request_id IS NOT NULL
  AND ev.governed_wake_nonce IS NOT NULL AND ev.parent_continuation_stage IS NULL
  AND ev.ledger_return_condition_sha256 IS NULL;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 ev
   WHERE ev.governed_wake_worker_run_id=p_worker_run_id AND ev.state='SHADOW_PENDING')<>1 THEN RETURN NULL;END IF;
 d:=reality_internal.read_diagnostic_test_release_scope_v1(e.release_continuation_claim_id);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object('owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
  'source_ref',e.source_ref,'review_receipt_sha256',e.source_receipt_sha256,'investigation_receipt_sha256',e.previous_receipt_sha256,
  'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision),false)
 OR d->>'review_worker_run_id'=p_worker_run_id::text THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('action','QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC','authority_basis','SIGNED_EXISTING_WARRANT',
  'authority_receipt_sha256',d->>'grant_receipt_sha256','source_revision',p_release_sha,
  'existing_original_work_id',d->>'original_work_id','maintenance_id',d->>'maintenance_id','owner_id',d->>'owner_id',
  'shift_id',p_shift_id,'source_ref',d->>'source_ref','release_sha',p_release_sha,
  'maintenance_kind','SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED','historical_failure_kind',NULL::text,
  'independent_baseline_receipt_sha256',NULL::text,'independent_diagnostic_receipt_sha256',NULL::text,
  'diagnostic_test_scope',d,'diagnostic_event_id',e.event_id);
END $draft_event$;
REVOKE ALL ON FUNCTION reality_internal.read_signed_diagnostic_test_build_event_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_signed_diagnostic_test_build_event_v1(uuid,uuid,text) TO service_role;


CREATE OR REPLACE FUNCTION reality_internal.signed_frozen_test_build_scope_v1(p_shift_id uuid, p_maintenance_id uuid, p_worker_run_id uuid, p_release_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE m record;s record;h record;a record;i record;b record;r record;d record;
 health jsonb;basis jsonb;facts jsonb;failure_evidence jsonb; diagnostic_scope jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FROZEN_TEST_BUILD_SERVICE_ONLY';END IF;
 IF coalesce(p_release_sha,'') !~ '^[a-f0-9]{40}$' THEN RETURN NULL;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev WHERE ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION') THEN
  diagnostic_scope:=reality_internal.read_signed_diagnostic_test_build_event_v1(p_shift_id,p_worker_run_id,p_release_sha);
  IF diagnostic_scope->>'maintenance_id' IS DISTINCT FROM p_maintenance_id::text THEN RETURN NULL;END IF;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 candidate_job
   WHERE candidate_job.incident_id=p_maintenance_id AND candidate_job.owner_id::text=diagnostic_scope->>'owner_id'
    AND candidate_job.origin_shift_id=p_shift_id AND candidate_job.maintenance_kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    AND candidate_job.source_ref=diagnostic_scope->>'source_ref' AND candidate_job.original_customer_work_id=diagnostic_scope->>'existing_original_work_id'
    AND candidate_job.phase='BLOCKED_NEEDS_OWNER_AUTHORITY' AND candidate_job.original_job_completed=false AND candidate_job.production_changed=false
    AND candidate_job.independent_frozen_test_receipt_sha256 IS NULL AND candidate_job.exact_install_approval_receipt_sha256 IS NULL
    AND candidate_job.repaired_capability_receipt_sha256 IS NULL AND candidate_job.independent_failure_baseline_receipt_sha256 IS NULL
    AND pg_catalog.jsonb_array_length(candidate_job.build_attempt_receipts)=0
    AND ((candidate_job.recovery_state='READY_FOR_BUILD' AND candidate_job.frozen_test_build IS NULL AND candidate_job.claimed_shift_id IS NULL)
      OR (candidate_job.recovery_state='CLAIM_ACTIVE' AND candidate_job.claimed_shift_id=p_shift_id
       AND candidate_job.frozen_test_build->>'state'='CLAIMED' AND candidate_job.frozen_test_build->>'worker_run_id'=p_worker_run_id::text
       AND candidate_job.frozen_test_build->'scope'=diagnostic_scope))) THEN RETURN NULL;END IF;
  RETURN diagnostic_scope;
 END IF;
 SELECT sh.shift_id,sh.owner_id,w.source_scope INTO s
 FROM reality_internal.governed_employee_shifts_v1 sh
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.shift_id=sh.shift_id AND w.owner_id=sh.owner_id AND w.plan_fingerprint=sh.plan_fingerprint
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse
 ON pulse.shift_id=sh.shift_id AND pulse.owner_id=sh.owner_id
 WHERE sh.shift_id=p_shift_id AND sh.closed_at IS NULL AND sh.authorized_at IS NOT NULL
 AND sh.planned_end_at>pg_catalog.clock_timestamp()
 AND sh.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
 AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 AND pulse.last_worker_status='WAKE_RECEIVED'
 AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 actual_run
 WHERE actual_run.run_id=p_worker_run_id AND actual_run.status='STARTED' AND actual_run.finished_at IS NULL
 AND actual_run.started_at>pg_catalog.clock_timestamp()-interval '3 minutes');
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO m FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE incident_id=p_maintenance_id AND owner_id=s.owner_id AND claimed_shift_id=p_shift_id
 AND phase IN ('OPEN_NEEDS_BUSINESS_WORK_ROOT_CAUSE','OPEN_NEEDS_FROZEN_SOURCE_REPRODUCTION')
 AND independent_frozen_test_receipt_sha256 IS NULL AND repaired_capability_receipt_sha256 IS NULL
 AND exact_install_approval_receipt_sha256 IS NULL AND original_job_completed=false
 AND production_changed=false AND independent_failure_baseline_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$';
 IF NOT FOUND THEN RETURN NULL;END IF;
 health:=public.reality_read_owner_shift_handoff_health_v1(s.owner_id);
 IF health->>'status'<>'SIGNED_OWNER_SHIFT_HANDOFF_HEALTH_READ_ONLY'
 OR health->>'shift_id'<>p_shift_id::text THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.owner_repair_scope_handoffs_v1
 WHERE shift_id=p_shift_id AND owner_id=s.owner_id AND source_ref=m.source_ref
 AND state='SOURCE_RECHECKED' AND approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
 AND continued_at IS NOT NULL AND source_file ~ '^src/[A-Za-z0-9_./-]+[.]js$'
 AND candidate_commit_sha ~ '^[a-f0-9]{40}$'
 AND handoff_id::text=health->'repair_scope'->>'handoff_id'
 AND approval_receipt_sha256=health->'repair_scope'->>'owner_approval_receipt'
 AND health->'repair_scope'->>'next_action'='EXECUTE_NEW_INDEPENDENT_CASE_SPECIFIC_FROZEN_CI'
 AND health->'repair_scope'->>'independent_frozen_ci_after_approval_verified'='false'
 AND health->'repair_scope'->>'work_scope_approved'='true';
 IF FOUND THEN
  basis:=pg_catalog.jsonb_build_object('action','EXECUTE_NEW_INDEPENDENT_CASE_SPECIFIC_FROZEN_CI',
   'authority_basis','APPROVED_EXACT_SOURCE_SCOPE','authority_receipt_sha256',a.approval_receipt_sha256,
   'source_revision',a.candidate_commit_sha,'approved_target_path',a.source_file,
   'approved_target_blob_sha',a.candidate_blob_sha,'baseline_run_id',a.baseline_run_id,
   'green_run_id',a.green_run_id,'prior_frozen_test_sha256',a.frozen_test_sha256,
   'work_order_fingerprint',a.work_order_fingerprint);
 ELSE
  SELECT * INTO h FROM reality_internal.owner_maintenance_signed_repair_handoffs_v1
  WHERE maintenance_id=m.incident_id AND owner_id=s.owner_id AND shift_id=p_shift_id
  AND source_ref=m.source_ref AND origin_shift_id=m.origin_shift_id
  AND work_phase='NEEDS_CASE_SPECIFIC_FROZEN_RED'
  AND independent_baseline_receipt_sha256=m.independent_failure_baseline_receipt_sha256
  AND independent_diagnostic_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(s.source_scope) e
    WHERE e->>'maintenance_id'=m.incident_id::text AND e->>'source_ref'=m.source_ref
    AND e->>'origin_shift_id'=m.origin_shift_id::text
    AND e->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256)
  AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(health->'maintenance_handoffs') e
    WHERE e->>'source_ref'=m.source_ref
    AND e->>'next_action'='RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE'
    AND e->>'case_ci_artifact_recorded'='false');
  IF NOT FOUND THEN RETURN NULL;END IF;
  -- Resolve the existing receipt to its exact historical observation and
  -- investigation. A receipt label alone is not a concrete test input.
  SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1
   WHERE incident_id=m.incident_id AND owner_id=m.owner_id
    AND shift_id=m.origin_shift_id
    AND investigation_receipt_sha256=m.investigation_receipt_sha256
    AND investigation_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
    AND investigated_at IS NOT NULL;
  IF NOT FOUND THEN RETURN NULL;END IF;
  IF m.failure_baseline_kind='HISTORICAL_ZERO_ORIGINAL_CLAIMS_WITH_SIGNED_INQUIRIES' THEN
   SELECT * INTO b FROM reality_internal.shift_business_qualification_reviews_v1
    WHERE incident_id=m.incident_id AND owner_id=m.owner_id
     AND shift_id=m.origin_shift_id AND source_ref=m.source_ref
     AND investigation_receipt_sha256=m.investigation_receipt_sha256
     AND receipt_sha256=m.independent_review_receipt_sha256
     AND reviewer=m.independent_reviewer AND status='NO_ORIGINAL_ADMISSION_CONFIRMED'
     AND original_claim_count=0 AND prior_inquiry_count>=2
     AND original_job_completed=false AND repair_executed=false
     AND installation_authorized=false AND production_changed=false
     AND completed_at IS NOT NULL;
   IF NOT FOUND THEN RETURN NULL;END IF;
   facts:=pg_catalog.jsonb_build_object('review_status',b.status,
    'original_claim_count',b.original_claim_count,'prior_inquiry_count',b.prior_inquiry_count,
    'source_claim_id',b.source_claim_id,'source_provider_sha256',b.current_provider_sha256,
    'reviewed_at',b.completed_at);
  ELSIF m.failure_baseline_kind='HISTORICAL_SOURCE_EPOCH_MISMATCH_INDEPENDENTLY_REOBSERVED' THEN
   SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
    WHERE incident_id=m.incident_id AND owner_id=m.owner_id
     AND shift_id=m.origin_shift_id AND source_ref=m.source_ref
     AND investigation_receipt_sha256=m.investigation_receipt_sha256
     AND receipt_sha256=m.independent_review_receipt_sha256
     AND reviewer=m.independent_reviewer AND status='SOURCE_CHANGED_NEEDS_FROZEN_TEST'
     AND previously_reviewed_sha256<>current_provider_sha256
     AND original_job_completed=false AND installation_authorized=false
     AND production_changed=false AND completed_at IS NOT NULL;
   IF NOT FOUND THEN RETURN NULL;END IF;
   facts:=pg_catalog.jsonb_build_object('review_status',r.status,
    'previously_reviewed_sha256',r.previously_reviewed_sha256,
    'source_provider_sha256',r.current_provider_sha256,'reviewed_at',r.completed_at);
  ELSE RETURN NULL;END IF;
  SELECT * INTO d FROM reality_internal.signed_maintenance_executor_claims_v1
   WHERE maintenance_id=m.incident_id AND owner_id=m.owner_id
    AND shift_id=p_shift_id AND source_ref=m.source_ref
    AND source_epoch_receipt_sha256=h.source_epoch_receipt_sha256
    AND ci_independent_diagnostic_receipt_sha256=h.independent_diagnostic_receipt_sha256
    AND ci_independent_verified_at IS NOT NULL
    AND ci_independent_diagnostic_run_id>0 AND ci_independent_diagnostic_artifact_id>0
    AND ci_independent_artifact_digest ~ '^sha256:[a-f0-9]{64}$';
  IF NOT FOUND THEN RETURN NULL;END IF;
  failure_evidence:=pg_catalog.jsonb_build_object(
   'schema','reality-signed-frozen-test-observation-v1',
   'owner_id',m.owner_id,'shift_id',p_shift_id,'origin_shift_id',m.origin_shift_id,
   'maintenance_id',m.incident_id,'source_ref',m.source_ref,
   'existing_original_work_id',h.existing_original_work_id,
   'historical_failure_kind',m.failure_baseline_kind,
   'baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256,
   'independent_review_receipt_sha256',m.independent_review_receipt_sha256,
   'investigation_receipt_sha256',m.investigation_receipt_sha256,
   'source_epoch_receipt_sha256',h.source_epoch_receipt_sha256,
   'diagnostic_receipt_sha256',h.independent_diagnostic_receipt_sha256,
   'diagnostic_run_id',d.ci_independent_diagnostic_run_id,
   'diagnostic_artifact_id',d.ci_independent_diagnostic_artifact_id,
   'diagnostic_artifact_digest',d.ci_independent_artifact_digest,
   'historical_observation',facts,
   'investigation_hypothesis',pg_catalog.jsonb_build_object(
    'diagnosis',pg_catalog.left(i.diagnosis,1500),
    'proposed_upgrade',pg_catalog.left(i.proposed_upgrade,1600),
    'independent_test_requirement',pg_catalog.left(i.independent_test_requirement,1600),
    'limitations',pg_catalog.left(i.limitations,1500)),
   'historical_observation_only',true,'root_cause_verified',false,
   'frozen_red_verified',false,'original_job_completed',false,'installation_authorized',false);
  basis:=pg_catalog.jsonb_build_object('action','RUN_CASE_SPECIFIC_FROZEN_RED_AND_RECHECK_SOURCE',
   'authority_basis','SIGNED_EXISTING_WARRANT','authority_receipt_sha256',h.handoff_receipt_sha256,
   'source_revision',p_release_sha,'existing_original_work_id',h.existing_original_work_id,
   'source_epoch_receipt_sha256',h.source_epoch_receipt_sha256,
   'independent_diagnostic_receipt_sha256',h.independent_diagnostic_receipt_sha256,
   'failure_evidence',failure_evidence);
 END IF;
 RETURN basis||pg_catalog.jsonb_build_object('maintenance_id',m.incident_id,'owner_id',s.owner_id,
  'shift_id',p_shift_id,'source_ref',m.source_ref,'release_sha',p_release_sha,
  'historical_failure_kind',m.failure_baseline_kind,'maintenance_kind',m.maintenance_kind,
  'independent_baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256);
END $function$;

CREATE OR REPLACE FUNCTION public.reality_claim_signed_maintenance_frozen_test_draft_v1(p_shift_id uuid, p_worker_run_id uuid, p_release_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE m record;v jsonb;lease jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FROZEN_TEST_BUILD_SERVICE_ONLY';END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev WHERE ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION') THEN
  v:=reality_internal.read_signed_diagnostic_test_build_event_v1(p_shift_id,p_worker_run_id,p_release_sha);
  IF v IS NOT NULL THEN
   SELECT incident_id INTO m FROM reality_internal.owner_internal_maintenance_jobs_v1
    WHERE incident_id=(v->>'maintenance_id')::uuid AND claimed_shift_id IS NULL AND frozen_test_build IS NULL
     AND recovery_state='READY_FOR_BUILD' AND pg_catalog.jsonb_array_length(build_attempt_receipts)=0
    FOR UPDATE SKIP LOCKED;
   IF FOUND THEN
    v:=reality_internal.signed_frozen_test_build_scope_v1(p_shift_id,m.incident_id,p_worker_run_id,p_release_sha);
    IF v IS NOT NULL THEN
     lease:=pg_catalog.jsonb_build_object('state','CLAIMED','request_id',pg_catalog.gen_random_uuid(),
      'worker_run_id',p_worker_run_id,'scope',v,'claimed_at',clock_timestamp(),'attempt_number',1);
     UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET frozen_test_build=lease,
      claimed_shift_id=p_shift_id,recovery_state='CLAIM_ACTIVE' WHERE incident_id=m.incident_id;
     RETURN v||pg_catalog.jsonb_build_object('status','SIGNED_FROZEN_TEST_DRAFT_LEASED',
      'request_id',lease->>'request_id','model_invocation_authorized',true,
      'independent_ci_verified',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
    END IF;
   END IF;
  END IF;
  RETURN pg_catalog.jsonb_build_object('status','NO_NEW_SIGNED_FROZEN_TEST_DRAFT_READY',
   'model_invocation_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 END IF;
 FOR m IN SELECT incident_id,recovery_state,frozen_test_build,build_attempt_receipts FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE claimed_shift_id=p_shift_id AND recovery_state IN ('READY_FOR_BUILD','REENTRY_AUTHORIZED') AND original_job_completed=false
 AND (build_reentry_not_before IS NULL OR build_reentry_not_before<=pg_catalog.clock_timestamp())
 AND pg_catalog.jsonb_array_length(build_attempt_receipts)<3
 ORDER BY created_at,incident_id FOR UPDATE SKIP LOCKED LOOP
  v:=reality_internal.signed_frozen_test_build_scope_v1(p_shift_id,m.incident_id,p_worker_run_id,p_release_sha);
  IF v IS NULL THEN CONTINUE;END IF;
  IF m.recovery_state='REENTRY_AUTHORIZED' AND (m.frozen_test_build->'scope'->>'authority_receipt_sha256' IS DISTINCT FROM v->>'authority_receipt_sha256' OR m.frozen_test_build->'scope'->>'source_ref' IS DISTINCT FROM v->>'source_ref') THEN CONTINUE;END IF;
  lease:=pg_catalog.jsonb_build_object('state','CLAIMED','request_id',pg_catalog.gen_random_uuid(),
   'worker_run_id',p_worker_run_id,'scope',v,'claimed_at',pg_catalog.clock_timestamp(),'attempt_number',pg_catalog.jsonb_array_length(m.build_attempt_receipts)+1);
  UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET frozen_test_build=lease,recovery_state='CLAIM_ACTIVE',build_reentry_not_before=NULL WHERE incident_id=m.incident_id;
  RETURN v||pg_catalog.jsonb_build_object('status','SIGNED_FROZEN_TEST_DRAFT_LEASED',
   'request_id',lease->>'request_id','model_invocation_authorized',true,
   'independent_ci_verified',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 END LOOP;
 RETURN pg_catalog.jsonb_build_object('status','NO_NEW_SIGNED_FROZEN_TEST_DRAFT_READY',
  'model_invocation_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
END $function$;

CREATE OR REPLACE FUNCTION public.reality_record_signed_maintenance_frozen_test_draft_v1(p_maintenance_id uuid, p_request_id uuid, p_release_sha text, p_candidate jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE l jsonb;v jsonb;h text;n integer;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FROZEN_TEST_BUILD_SERVICE_ONLY';END IF;
 SELECT frozen_test_build INTO l FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE incident_id=p_maintenance_id FOR UPDATE;
 v:=public.reality_read_signed_maintenance_frozen_test_draft_scope_v1(p_maintenance_id,p_request_id,p_release_sha);
 IF v->>'status' IS DISTINCT FROM 'SIGNED_MAINTENANCE_CANDIDATE_SOURCE_BROKER_SCOPE_VERIFIED'
 THEN RETURN pg_catalog.jsonb_build_object('status','FROZEN_TEST_DRAFT_SCOPE_CHANGED_NO_WRITE');END IF;
 IF pg_catalog.jsonb_typeof(p_candidate) IS DISTINCT FROM 'object' OR length(p_candidate::text)>24000
 OR coalesce(p_candidate->>'state','') NOT IN ('DRAFT','PROVIDER_UNVERIFIED','INSUFFICIENT_EVIDENCE')
 OR (p_candidate->>'state'='DRAFT' AND (
 coalesce(p_candidate->>'model_response_id','') !~ '^resp_[A-Za-z0-9_-]{4,160}$'
 OR coalesce(p_candidate->>'target_path','') !~ '^src/[A-Za-z0-9_./-]+[.]js$'
 OR p_candidate->>'target_path' LIKE '%..%'
 OR coalesce(p_candidate->>'target_blob_sha','') !~ '^[a-f0-9]{40}$'
 OR length(coalesce(p_candidate->>'test_source','')) NOT BETWEEN 100 AND 16000
 OR length(coalesce(p_candidate->>'expected_failure','')) NOT BETWEEN 20 AND 1000
 OR (v->>'approved_target_path' IS NOT NULL AND (v->>'approved_target_path'<>p_candidate->>'target_path'
 OR v->>'approved_target_blob_sha'<>p_candidate->>'target_blob_sha'))))
 THEN RAISE EXCEPTION 'FROZEN_TEST_DRAFT_INVALID';END IF;
 h:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.jsonb_build_object(
 'scope',l->'scope','request_id',p_request_id,'candidate',p_candidate)::text,'UTF8')),'hex');
 UPDATE reality_internal.owner_internal_maintenance_jobs_v1
 SET frozen_test_build=l||pg_catalog.jsonb_build_object('state',p_candidate->>'state',
 'candidate',p_candidate,'receipt_sha256',h,'recorded_at',pg_catalog.clock_timestamp())
 WHERE incident_id=p_maintenance_id;
 IF v->>'action'='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC' THEN
  IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
   WHERE m.incident_id=p_maintenance_id AND m.claimed_shift_id::text=v->>'shift_id'
    AND m.frozen_test_build->>'receipt_sha256'=h AND m.frozen_test_build->'scope'=l->'scope'
    AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(m.build_attempt_receipts) b WHERE b->>'receipt_sha256'=h AND b=m.frozen_test_build))
  THEN RAISE EXCEPTION 'DIAGNOSTIC_DRAFT_JOURNAL_READBACK_MISMATCH';END IF;
  UPDATE reality_internal.final_loop_resume_events_v1 e SET state='SHADOW_OBSERVED',observed_at=clock_timestamp()
   WHERE e.event_id=(v->>'diagnostic_event_id')::uuid AND e.state='SHADOW_PENDING' AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
    AND e.governed_wake_worker_run_id::text=l->>'worker_run_id'
    AND e.shift_id::text=v->>'shift_id' AND e.owner_id::text=v->>'owner_id'
    AND e.source_receipt_sha256=v->'diagnostic_test_scope'->>'review_receipt_sha256';
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'DIAGNOSTIC_DRAFT_EVENT_RETURN_CAS_FAILED';END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED',
  'maintenance_id',p_maintenance_id,'request_id',p_request_id,'draft_state',p_candidate->>'state',
  'receipt_sha256',h,'independent_ci_verified',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false);
END $function$;

CREATE OR REPLACE FUNCTION public.reality_read_signed_maintenance_frozen_test_draft_scope_v1(
 p_maintenance_id uuid,p_request_id uuid,p_release_sha text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $fn$
DECLARE l jsonb;v jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'FROZEN_TEST_BUILD_SERVICE_ONLY';END IF;
 SELECT frozen_test_build INTO l FROM reality_internal.owner_internal_maintenance_jobs_v1 WHERE incident_id=p_maintenance_id;
 IF l->>'state'='CLAIMED' AND l->>'request_id'=p_request_id::text
 AND l->'scope'->>'release_sha'=p_release_sha THEN
  v:=reality_internal.signed_frozen_test_build_scope_v1((l->'scope'->>'shift_id')::uuid,p_maintenance_id,(l->>'worker_run_id')::uuid,p_release_sha);
  IF v IS NOT NULL AND v=l->'scope' THEN
   RETURN v||pg_catalog.jsonb_build_object('status','SIGNED_MAINTENANCE_CANDIDATE_SOURCE_BROKER_SCOPE_VERIFIED',
   'request_id',p_request_id,'source_read_authorized',true,'model_candidate_only',true,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false);
  END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_FROZEN_TEST_DRAFT_SCOPE_UNAVAILABLE');
END $fn$;
CREATE OR REPLACE FUNCTION reality_internal.admit_signed_builder_failure_v1()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $fn$
DECLARE b jsonb:=NEW.frozen_test_build;e jsonb;key text;h text;
BEGIN
 IF b IS NULL THEN RETURN NEW;END IF;
 IF b->>'state'='CLAIMED' THEN NEW.recovery_state:='CLAIM_ACTIVE';RETURN NEW;END IF;
 IF b->>'state' NOT IN ('DRAFT','PROVIDER_UNVERIFIED','INSUFFICIENT_EVIDENCE') OR
 coalesce(b->>'receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$' OR
 b->'scope'->>'maintenance_id' IS DISTINCT FROM NEW.incident_id::text OR
 b->'scope'->>'owner_id' IS DISTINCT FROM NEW.owner_id::text OR
 b->'scope'->>'shift_id' IS DISTINCT FROM NEW.claimed_shift_id::text OR
 b->'scope'->>'source_ref' IS DISTINCT FROM NEW.source_ref THEN
 RAISE EXCEPTION 'BUILDER_ATTEMPT_SCOPE_INVALID';END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(NEW.build_attempt_receipts) x WHERE x->>'receipt_sha256'=b->>'receipt_sha256') THEN RETURN NEW;END IF;
 NEW.build_attempt_receipts:=NEW.build_attempt_receipts||pg_catalog.jsonb_build_array(b);
 IF b->>'state'='DRAFT' THEN NEW.recovery_state:='CANDIDATE_READY';RETURN NEW;END IF;
 NEW.recovery_state:='FAILED_PENDING_TRIAGE';
 e:=pg_catalog.jsonb_build_object('schema','reality-signed-maintenance-builder-failure-v1','maintenance_id',NEW.incident_id,
 'attempt_id',b->>'request_id','source_ref',NEW.source_ref,'failure_receipt_sha256',b->>'receipt_sha256',
 'observed_state',b->>'state','error_class',coalesce(b->'candidate'->'provider_diagnostic'->>'error_class','UNKNOWN_PROVIDER_OUTCOME'),
 'failure_reason',b->'candidate'->>'reason','source_release_sha',b->'scope'->>'release_sha','authority_receipt_sha256',b->'scope'->>'authority_receipt_sha256',
 'investigation_only',true,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 key:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(NEW.incident_id::text||':'||coalesce(b->>'request_id','')||':'||(b->>'receipt_sha256'),'UTF8')),'hex');
 h:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(e::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,source_claim_id,error_summary,evidence_sha256,source_evidence)
 VALUES(NEW.owner_id,NEW.claimed_shift_id,'SIGNED_MAINTENANCE_BUILDER_FAILED',key,(b->>'request_id')::uuid,
 'Signed maintenance builder attempt failed; investigate exact provider evidence before governed reentry.',h,e)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING;
 RETURN NEW;
END $fn$;
DROP TRIGGER IF EXISTS signed_builder_failure_receipt_admission_v1 ON reality_internal.owner_internal_maintenance_jobs_v1;
CREATE TRIGGER signed_builder_failure_receipt_admission_v1 BEFORE UPDATE OF frozen_test_build ON reality_internal.owner_internal_maintenance_jobs_v1 FOR EACH ROW EXECUTE FUNCTION reality_internal.admit_signed_builder_failure_v1();
