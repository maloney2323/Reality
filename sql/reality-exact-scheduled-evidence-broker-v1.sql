-- Broker for a scheduled-evidence job named by the existing canonical
-- Governed Auto Trigger. Installation grants no new source or action authority.
CREATE OR REPLACE FUNCTION public.reality_deliver_exact_scheduled_evidence_v1(
 p_phase text,p_owner_id uuid,p_shift_id uuid,p_event_id uuid,p_nonce uuid,
 p_release_sha text,p_plan_fingerprint text,p_worker_run_id uuid,p_lease_id uuid,
 p_execution_claim_id uuid DEFAULT NULL,p_evidence jsonb DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $scheduled$
DECLARE
 j reality_internal.owner_qualified_employee_evidence_jobs_v1%ROWTYPE;
 binding jsonb; result jsonb;
 action constant text:='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY';
 withheld constant jsonb:='{"status":"EXACT_SCHEDULED_EVIDENCE_WITHHELD","execution_authorized":false,"installation_authorized":false,"production_changed":false}';
BEGIN
 IF current_user<>'service_role' OR coalesce(p_phase,'') NOT IN ('describe','claim','read','record')
  OR p_event_id IS NULL OR p_event_id=p_shift_id
  OR coalesce(p_release_sha,'')!~'^[a-f0-9]{40}$'
  OR coalesce(p_plan_fingerprint,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN withheld; END IF;
 -- The signed event identifies the job; the request never supplies a job
 -- selector. Recheck and hold revocable authority through the record commit.
 SELECT q.* INTO STRICT j FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a
  ON a.claim_id=e.release_continuation_claim_id AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=e.owner_id AND s.shift_id=e.shift_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
 JOIN reality_internal.owner_qualified_employee_evidence_jobs_v1 q
  ON q.job_id::text=a.runtime_scope->>'scheduled_evidence_job_id'
  AND q.owner_id=e.owner_id AND q.shift_id=e.shift_id AND q.source_ref=e.source_ref
  AND q.qualification_receipt_sha256=e.source_receipt_sha256
 JOIN reality_internal.owner_employee_operating_schedule_v1 sch
  ON sch.owner_id=q.owner_id AND sch.work_key=a.runtime_scope->>'scheduled_evidence_work_key'
  AND sch.employee=q.employee AND sch.source_ref=q.source_ref AND sch.work_kind='SOURCE_INVESTIGATION'
 JOIN reality_internal.employee_temporal_inquiries_v1 t
  ON t.owner_id=q.owner_id AND t.claim_id=q.inquiry_claim_id AND t.employee=q.employee
  AND t.source_ref=q.source_ref AND t.phase='RECORDED' AND t.recommendation='INVESTIGATE_MORE'
  AND t.evidence_sha256=q.discovery_evidence_sha256 AND t.provider_proof_sha256=q.inquiry_provider_sha256
 WHERE e.event_id=p_event_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id
  AND e.governed_wake_nonce=p_nonce AND e.governed_wake_worker_run_id=p_worker_run_id
  AND e.governed_wake_request_id>0 AND e.governed_wake_queued_at>clock_timestamp()-interval '5 minutes'
  AND e.state='SHADOW_PENDING' AND e.signal_next_action=action
  AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
  AND a.capability_key=action AND a.release_sha=p_release_sha AND a.state='CLAIMED_ONCE'
  AND a.approval_receipt_sha256=e.previous_receipt_sha256
  AND a.expires_at>clock_timestamp() AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> jsonb_build_object(
   'plan_fingerprint',p_plan_fingerprint,'scheduled_evidence_event_id',p_event_id,
   'scheduled_evidence_qualification_receipt_sha256',q.qualification_receipt_sha256,
   'scheduled_evidence_inquiry_claim_id',q.inquiry_claim_id,
   'scheduled_evidence_source_epoch_sha256',sch.source_evidence_sha256,
   'original_work_id',e.original_work_id,'source_ref',q.source_ref,
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n
   WHERE n.scheduled_alias=a.scheduled_alias AND n.claim_id<>a.claim_id
    AND n.provider_alias_observed_at>=a.provider_alias_observed_at)
  AND s.plan_fingerprint=p_plan_fingerprint AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp()
  AND w.state='ACTIVE' AND EXISTS(SELECT 1 FROM jsonb_array_elements(w.source_scope) x
   WHERE x->>'source_ref'=q.source_ref)
  AND sch.last_reconciled_at>clock_timestamp()-interval '24 hours'
  AND sch.planned_business_date<=(clock_timestamp() AT TIME ZONE 'America/New_York')::date
  AND sch.work_state IN ('CURRENT_SOURCE_REVIEW_REQUIRED','SOURCE_EPOCH_REVIEW_REQUIRED','HISTORICAL_REVALIDATION_REQUIRED')
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>clock_timestamp() AND r.status='STARTED' AND r.finished_at IS NULL
  AND r.started_at>=l.claimed_at AND r.started_at>=a.provider_alias_observed_at
 FOR SHARE OF e,a,s,w,l,r,sch,t FOR UPDATE OF q;
 binding:=jsonb_build_object('event_id',p_event_id,'owner_id',j.owner_id,'shift_id',j.shift_id,
  'job_id',j.job_id,'qualification_receipt_sha256',j.qualification_receipt_sha256,'source_ref',j.source_ref,
  'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,'authorized_evidence_only',true,
  'installation_authorized',false,'production_changed',false,'original_customer_job_completed',false);
 IF p_phase='describe' THEN
  RETURN binding||jsonb_build_object('status','EXACT_SCHEDULED_EVIDENCE_DELIVERY_BOUND');
 END IF;
 IF p_phase='claim' THEN
  IF j.deliverable_receipt_sha256 IS NOT NULL THEN
   RETURN binding||jsonb_build_object('status','EXACT_EVIDENCE_DELIVERABLE_READBACK',
    'evidence_deliverable_sha256',j.deliverable_receipt_sha256,'independent_verification_required',true);
  END IF;
  IF j.phase='QUALIFIED_EXECUTABLE' THEN
   UPDATE reality_internal.owner_qualified_employee_evidence_jobs_v1
   SET phase='EXECUTION_CLAIMED',execution_claim_id=gen_random_uuid(),
    execution_worker_run_id=p_worker_run_id,execution_claimed_at=clock_timestamp()
   WHERE job_id=j.job_id RETURNING * INTO j;
  END IF;
  IF j.phase<>'EXECUTION_CLAIMED' OR j.execution_worker_run_id IS DISTINCT FROM p_worker_run_id
   OR j.execution_claim_id IS NULL THEN RETURN withheld; END IF;
  RETURN binding||jsonb_build_object('status','QUALIFIED_EVIDENCE_JOB_SIGNED_CLAIMED',
   'execution_claim_id',j.execution_claim_id,'employee',j.employee,'objective',j.objective,'job_type',j.job_type);
 END IF;
 IF j.phase<>'EXECUTION_CLAIMED' OR j.execution_worker_run_id IS DISTINCT FROM p_worker_run_id
  OR j.execution_claim_id IS NULL OR j.execution_claim_id IS DISTINCT FROM p_execution_claim_id
 THEN RETURN withheld; END IF;
 binding:=binding||jsonb_build_object('execution_claim_id',j.execution_claim_id);
 IF p_phase='read' THEN
  RETURN binding||jsonb_build_object('status','EXACT_EVIDENCE_PROVIDER_READ_ALLOWED');
 END IF;
 IF NOT coalesce(p_evidence @> jsonb_build_object('p_job_id',j.job_id,'p_execution_claim_id',j.execution_claim_id,
  'p_worker_run_id',p_worker_run_id,'p_source_ref',j.source_ref),false)
  OR coalesce(p_evidence->>'p_source_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN withheld; END IF;
 result:=public.reality_record_qualified_employee_evidence_job_v1(
  j.job_id,j.execution_claim_id,p_worker_run_id,j.source_ref,
  p_evidence->>'p_source_title',(p_evidence->>'p_source_updated_at')::timestamptz,
  (p_evidence->>'p_source_checked_at')::timestamptz,p_evidence->>'p_source_proof_sha256',
  p_evidence->>'p_source_excerpt');
 RETURN binding||result;
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN withheld;
END $scheduled$;
REVOKE ALL ON FUNCTION public.reality_deliver_exact_scheduled_evidence_v1(text,uuid,uuid,uuid,uuid,text,text,uuid,uuid,uuid,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_deliver_exact_scheduled_evidence_v1(text,uuid,uuid,uuid,uuid,text,text,uuid,uuid,uuid,jsonb)
 TO service_role;
