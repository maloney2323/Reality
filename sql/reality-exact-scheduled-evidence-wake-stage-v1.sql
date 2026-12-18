-- Check the exact scheduled item before preparing or observing its release.
-- This does not create a release, grant, event, or read permission.
CREATE OR REPLACE FUNCTION reality_internal.exact_scheduled_evidence_release_scope_current_v1(
 p_owner uuid,p_shift uuid,p_scope jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $scheduled_release$
DECLARE selected_job uuid;
BEGIN
 IF current_user<>'service_role' OR p_owner IS NULL OR p_shift IS NULL
  OR p_scope->>'capability_key' IS DISTINCT FROM 'EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
  OR p_scope->>'scheduled_evidence_read_only' IS DISTINCT FROM 'true'
  OR p_scope->>'independent_scheduled_evidence_delivery_ci_verified' IS DISTINCT FROM 'true'
  OR coalesce(p_scope->>'scheduled_evidence_delivery_ci_run_id','') !~ '^[1-9][0-9]{0,17}$'
  OR p_scope->>'scheduled_evidence_delivery_ci_run_id'=p_scope->>'gateway_ci_run_id'
  OR p_scope->>'diagnostic_only'='true' OR p_scope ? 'additional_source_authority'
  OR p_scope ? 'additional_source_authority_minutes'
  OR coalesce(p_scope->>'scheduled_evidence_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR p_scope->>'scheduled_evidence_event_id'=p_shift::text
  OR coalesce(p_scope->>'scheduled_evidence_job_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR coalesce(p_scope->>'scheduled_evidence_inquiry_claim_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR length(coalesce(p_scope->>'scheduled_evidence_work_key','')) NOT BETWEEN 1 AND 200
  OR coalesce(p_scope->>'scheduled_evidence_qualification_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_scope->>'scheduled_evidence_source_epoch_sha256','') !~ '^sha256:[a-f0-9]{64}$'
 THEN RETURN false; END IF;
 SELECT q.job_id INTO STRICT selected_job
 FROM reality_internal.owner_qualified_employee_evidence_jobs_v1 q
 JOIN reality_internal.owner_employee_operating_schedule_v1 s ON s.owner_id=q.owner_id
  AND s.employee=q.employee AND s.source_ref=q.source_ref AND s.work_kind='SOURCE_INVESTIGATION'
  AND s.work_key=p_scope->>'scheduled_evidence_work_key'
  AND s.source_evidence_sha256=p_scope->>'scheduled_evidence_source_epoch_sha256'
 JOIN reality_internal.employee_temporal_inquiries_v1 t ON t.owner_id=q.owner_id
  AND t.claim_id=q.inquiry_claim_id AND t.employee=q.employee AND t.source_ref=q.source_ref
  AND t.phase='RECORDED' AND t.recommendation='INVESTIGATE_MORE'
  AND t.evidence_sha256=q.discovery_evidence_sha256 AND t.provider_proof_sha256=q.inquiry_provider_sha256
 JOIN reality_internal.owner_continuity_qualification_routes_v1 route ON route.owner_id=q.owner_id
  AND route.original_work_id=p_scope->>'original_work_id' AND route.source_ref=q.source_ref
 WHERE q.owner_id=p_owner AND q.shift_id=p_shift
  AND q.job_id=(p_scope->>'scheduled_evidence_job_id')::uuid AND q.source_ref=p_scope->>'source_ref'
  AND q.inquiry_claim_id=(p_scope->>'scheduled_evidence_inquiry_claim_id')::uuid
  AND q.qualification_receipt_sha256=p_scope->>'scheduled_evidence_qualification_receipt_sha256'
  AND q.phase='QUALIFIED_EXECUTABLE' AND q.deliverable_receipt_sha256 IS NULL
  AND s.last_reconciled_at>clock_timestamp()-interval '24 hours'
  AND s.planned_business_date<=(clock_timestamp() AT TIME ZONE 'America/New_York')::date
  AND s.work_state IN ('CURRENT_SOURCE_REVIEW_REQUIRED','SOURCE_EPOCH_REVIEW_REQUIRED','HISTORICAL_REVALIDATION_REQUIRED')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.event_id=(p_scope->>'scheduled_evidence_event_id')::uuid)
 FOR SHARE OF q,s,t,route;
 RETURN selected_job IS NOT NULL;
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN false;
END $scheduled_release$;
REVOKE ALL ON FUNCTION reality_internal.exact_scheduled_evidence_release_scope_current_v1(uuid,uuid,jsonb)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.exact_scheduled_evidence_release_scope_current_v1(uuid,uuid,jsonb)
 TO service_role;

CREATE OR REPLACE FUNCTION public.reality_check_exact_scheduled_evidence_release_scope_v1(
 p_owner uuid,p_shift uuid,p_alias text,p_scope jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $scheduled_preflight$
BEGIN
 IF current_user<>'service_role'
  OR p_scope->>'capability_key' IS DISTINCT FROM 'EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
  OR NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner,p_shift,p_alias,p_scope),false)
 THEN RETURN jsonb_build_object('status','EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_UNVERIFIED');END IF;
 RETURN jsonb_build_object('status','EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_CURRENT_READ_ONLY',
  'owner_id',p_owner,'shift_id',p_shift,'runtime_scope',p_scope,'read_only',true,'release_activated',false,
  'execution_authorized',false,'production_changed',false);
END $scheduled_preflight$;
REVOKE ALL ON FUNCTION public.reality_check_exact_scheduled_evidence_release_scope_v1(uuid,uuid,text,jsonb)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_check_exact_scheduled_evidence_release_scope_v1(uuid,uuid,text,jsonb)
 TO service_role;

-- Stage only an event whose qualified job already exists and whose exact
-- release was independently observed. The canonical notifier owns delivery.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_scheduled_evidence_wake_scope_v1(p_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $schedule_scope$
DECLARE a record; guard jsonb;
 action constant text:='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY';
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_claim IS NULL THEN RETURN NULL; END IF;
 SELECT rel.*,q.job_id,q.source_ref,q.qualification_receipt_sha256,s.plan_fingerprint
 INTO STRICT a
 FROM reality_internal.governed_worker_release_approvals_v1 rel
 JOIN reality_internal.owner_qualified_employee_evidence_jobs_v1 q
  ON q.job_id::text=rel.runtime_scope->>'scheduled_evidence_job_id' AND q.owner_id=rel.owner_id
  AND q.shift_id=rel.shift_id AND q.source_ref=rel.runtime_scope->>'source_ref'
  AND q.qualification_receipt_sha256=rel.runtime_scope->>'scheduled_evidence_qualification_receipt_sha256'
  AND q.inquiry_claim_id::text=rel.runtime_scope->>'scheduled_evidence_inquiry_claim_id'
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=q.owner_id AND s.shift_id=q.shift_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=s.owner_id
  AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint AND w.state='ACTIVE'
 JOIN reality_internal.owner_employee_operating_schedule_v1 sch ON sch.owner_id=q.owner_id
  AND sch.work_key=rel.runtime_scope->>'scheduled_evidence_work_key' AND sch.source_ref=q.source_ref
  AND sch.employee=q.employee AND sch.work_kind='SOURCE_INVESTIGATION'
 JOIN reality_internal.employee_temporal_inquiries_v1 t ON t.owner_id=q.owner_id
  AND t.claim_id=q.inquiry_claim_id AND t.employee=q.employee AND t.source_ref=q.source_ref
  AND t.phase='RECORDED' AND t.recommendation='INVESTIGATE_MORE'
  AND t.evidence_sha256=q.discovery_evidence_sha256 AND t.provider_proof_sha256=q.inquiry_provider_sha256
 JOIN reality_internal.owner_continuity_qualification_routes_v1 route ON route.owner_id=q.owner_id
  AND route.original_work_id=rel.runtime_scope->>'original_work_id' AND route.source_ref=q.source_ref
 WHERE rel.claim_id=p_claim AND rel.state='CLAIMED_ONCE' AND rel.capability_key=action
  AND rel.expires_at>clock_timestamp() AND rel.release_sha~'^[a-f0-9]{40}$'
  AND rel.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.approval_receipt_sha256<>q.qualification_receipt_sha256
  AND rel.provider_alias_observed_at>=rel.claimed_at
  AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
  AND rel.runtime_scope @> jsonb_build_object('plan_fingerprint',s.plan_fingerprint,
   'scheduled_evidence_source_epoch_sha256',sch.source_evidence_sha256,'child_execution_enabled',false,
   'parent_delivery_enabled',false,'production_changed',false)
  AND rel.runtime_scope->>'scheduled_evidence_event_id'~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  AND rel.runtime_scope->>'scheduled_evidence_event_id'<>q.shift_id::text
  AND rel.runtime_scope->>'original_work_id'~'^work:[a-f0-9]{32}$'
  AND rel.runtime_scope->>'continuity_head_sha256'~'^sha256:[a-f0-9]{64}$'
  AND rel.runtime_scope->>'continuity_revision'~'^[1-9][0-9]{0,8}$'
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp()
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(w.source_scope) item WHERE item->>'source_ref'=q.source_ref)
  AND q.phase='QUALIFIED_EXECUTABLE' AND q.deliverable_receipt_sha256 IS NULL
  AND sch.last_reconciled_at>clock_timestamp()-interval '24 hours'
  AND sch.planned_business_date<=(clock_timestamp() AT TIME ZONE 'America/New_York')::date
  AND sch.work_state IN ('CURRENT_SOURCE_REVIEW_REQUIRED','SOURCE_EPOCH_REVIEW_REQUIRED','HISTORICAL_REVALIDATION_REQUIRED')
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n
   WHERE n.scheduled_alias=rel.scheduled_alias AND n.claim_id<>rel.claim_id
    AND n.provider_alias_observed_at>=rel.provider_alias_observed_at)
 FOR SHARE OF rel,q,s,w,sch,t,route;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(a.shift_id);
 IF NOT coalesce(guard @> jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
   'owner_id',a.owner_id,'shift_id',a.shift_id,'continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256'),false)
  OR guard->>'revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('owner_id',a.owner_id,'shift_id',a.shift_id,'release_sha',a.release_sha,
  'plan_fingerprint',a.plan_fingerprint,'event_id',a.runtime_scope->>'scheduled_evidence_event_id',
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.source_ref,'job_id',a.job_id,
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',(a.runtime_scope->>'continuity_revision')::bigint,
  'previous_receipt_sha256',a.approval_receipt_sha256,'source_receipt_sha256',a.qualification_receipt_sha256,
  'execution_authorized',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $schedule_scope$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_scheduled_evidence_wake_scope_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_scheduled_evidence_wake_scope_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_exact_scheduled_evidence_wake_v1(p_claim uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $schedule_wake$
DECLARE
 b jsonb; ev uuid; desired uuid; sh uuid; own uuid; work text; src text;
 head text; rev bigint; prior text; receipt text;
 action constant text:='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY';
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL; END IF;
 b:=reality_internal.read_exact_scheduled_evidence_wake_scope_v1(p_claim);
 IF b IS NULL THEN RETURN NULL; END IF;
 desired:=(b->>'event_id')::uuid; sh:=(b->>'shift_id')::uuid; own:=(b->>'owner_id')::uuid;
 work:=b->>'original_work_id';src:=b->>'source_ref';head:=b->>'continuity_head_sha256';
 rev:=(b->>'continuity_revision')::bigint;prior:=b->>'previous_receipt_sha256';receipt:=b->>'source_receipt_sha256';
 -- The lock is on job identity, not work-priority position or source URL.
 IF NOT pg_try_advisory_xact_lock(hashtextextended('reality:scheduled-evidence:'||(b->>'job_id'),0))
 THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.owner_id=own AND e.shift_id=sh AND e.signal_next_action=action
  AND e.source_receipt_sha256=receipt AND e.source_ref=src) THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,owner_id,shift_id,original_work_id,source_ref,
  signal_kind,continuity_head_sha256,continuity_revision,previous_receipt_sha256,source_receipt_sha256,
  event_causality_sha256,signal_next_action,release_continuation_claim_id,governed_wake_requested_at)
 VALUES(desired,own,sh,work,src,'QUALIFIER_PROOF_CHANGED',head,rev,prior,receipt,
  'sha256:'||encode(sha256(convert_to(sh::text||'|'||work||'|'||head||'|'||rev::text||'|'||prior||'|'||receipt,'UTF8')),'hex'),
  action,p_claim,clock_timestamp()) ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 RETURN ev;
END $schedule_wake$;
REVOKE ALL ON FUNCTION reality_internal.stage_exact_scheduled_evidence_wake_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
