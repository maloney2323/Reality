-- Retain the existing service-only reviewer and expose the original already bound
-- to the signed handoff. The caller may not infer an original from a source URL.
create or replace function public.reality_read_signed_existing_maintenance_case_ci_scope_v1(
 p_shift_id uuid,p_worker_run_id uuid
) returns jsonb language plpgsql security invoker set search_path='' as $fn$
declare v record; v_cases jsonb;v_count int;
begin
 if current_user<>'service_role' or p_shift_id is null
  or p_worker_run_id is null then
  raise exception 'SIGNED_CASE_CI_REVIEW_WORKER_REQUIRED';end if;
 select s.shift_id,s.owner_id,w.source_scope
 into v from reality_internal.governed_employee_shifts_v1 s
 join reality_internal.governed_employee_completion_warrants_v1 w
  on w.shift_id=s.shift_id and w.owner_id=s.owner_id
   and w.plan_fingerprint=s.plan_fingerprint
 join reality_internal.governed_employee_shift_worker_pulses_v1 p
  on p.shift_id=s.shift_id and p.owner_id=s.owner_id
 join reality_internal.signed_worker_actual_runs_v1 run
  on run.run_id=p_worker_run_id
 where s.shift_id=p_shift_id and s.closed_at is null
  and s.authorized_at is not null and s.planned_start_at<=clock_timestamp()
  and s.planned_end_at>clock_timestamp()
  and s.status in('RUNNING','QUEUED','AWAITING_EXACT_ORIGINAL_WORK')
  and w.state='ACTIVE'
  and w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  and pg_catalog.jsonb_typeof(w.source_scope)='array'
  and pg_catalog.jsonb_array_length(w.source_scope) between 1 and 4
  and p.last_worker_status='WAKE_RECEIVED'
  and p.last_worker_seen_at>clock_timestamp()-interval '3 minutes'
  and run.status='STARTED'
  and run.started_at>clock_timestamp()-interval '3 minutes';
 if not found then return pg_catalog.jsonb_build_object(
  'status','NO_CURRENT_SIGNED_MAINTENANCE_CASE_CI_REVIEW_WARRANT',
  'cases','[]'::jsonb,'case_count',0,'original_job_completed',false,
  'installation_authorized',false,'production_changed',false,
  'new_shift_started',false);end if;
 select coalesce(pg_catalog.jsonb_agg(
 pg_catalog.jsonb_build_object(
  'maintenance_id',m.incident_id,'owner_id',m.owner_id,
  'shift_id',m.claimed_shift_id,'source_ref',m.source_ref,
  'existing_original_work_id',h.existing_original_work_id,
  'source_epoch_receipt_sha256',h.source_epoch_receipt_sha256,
  'signed_repair_handoff_receipt_sha256',h.handoff_receipt_sha256,
  'historical_failure_kind',m.failure_baseline_kind,
  'independent_failure_baseline_receipt_sha256',m.independent_failure_baseline_receipt_sha256
 ) order by m.incident_id),'[]'::jsonb)
 into v_cases
 from pg_catalog.jsonb_array_elements(v.source_scope) scope(entry)
 join reality_internal.owner_internal_maintenance_jobs_v1 m
  on m.incident_id=(scope.entry->>'maintenance_id')::uuid
   and m.owner_id=v.owner_id and m.claimed_shift_id=p_shift_id
   and m.source_ref=scope.entry->>'source_ref'
   and m.origin_shift_id=(scope.entry->>'origin_shift_id')::uuid
   and m.independent_review_receipt_sha256=
       scope.entry->>'independent_review_receipt_sha256'
 join reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
  on h.maintenance_id=m.incident_id and h.owner_id=m.owner_id
  and h.shift_id=p_shift_id and h.source_ref=m.source_ref
  and h.origin_shift_id=m.origin_shift_id
  and h.independent_baseline_receipt_sha256=m.independent_failure_baseline_receipt_sha256
 where m.independent_frozen_test_receipt_sha256 is null
  and m.exact_install_approval_receipt_sha256 is null
  and m.repaired_capability_receipt_sha256 is null
  and m.original_job_completed=false and m.production_changed=false
  and m.phase in('OPEN_NEEDS_FROZEN_SOURCE_REPRODUCTION',
   'OPEN_NEEDS_BUSINESS_WORK_ROOT_CAUSE')
  and m.failure_baseline_kind in(
   'HISTORICAL_SOURCE_EPOCH_MISMATCH_INDEPENDENTLY_REOBSERVED',
   'HISTORICAL_ZERO_ORIGINAL_CLAIMS_WITH_SIGNED_INQUIRIES')
  and not exists(select 1 from reality_internal.owner_maintenance_independent_case_ci_v1 old
   where old.maintenance_id=m.incident_id);
 v_count:=pg_catalog.jsonb_array_length(v_cases);
 return pg_catalog.jsonb_build_object(
  'status',case when v_count>0 then
   'SIGNED_EXISTING_MAINTENANCE_CASE_CI_INDEPENDENT_REVIEW_READY'
   else 'NO_UNREVIEWED_SIGNED_MAINTENANCE_CASE_CI_SCOPE' end,
  'shift_id',p_shift_id,'owner_id',v.owner_id,
  'case_count',v_count,'cases',v_cases,'case_ci_read_authorized',true,
  'original_job_completed',false,'installation_authorized',false,
  'production_changed',false,'new_shift_started',false);
end $fn$;

revoke all on function public.reality_read_signed_existing_maintenance_case_ci_scope_v1(uuid,uuid) from public,anon,authenticated;
grant execute on function public.reality_read_signed_existing_maintenance_case_ci_scope_v1(uuid,uuid) to service_role;
