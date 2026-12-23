CREATE OR REPLACE FUNCTION public.reality_read_owner_shift_execution_graph_v1(p_owner_id uuid, p_shift_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_shift record;v_step record;v_count int:=0;v_items jsonb:='[]'::jsonb;
 v_source text;v_work text;v_phase text;v_kind text;v_next text;
 v_source_count int;v_matches int;v_verified boolean;
begin
 if current_user<>'service_role' then
  raise exception 'UNIFIED_SHIFT_EXECUTION_SERVICE_ONLY';end if;
 if p_owner_id is null or p_shift_id is null then
  raise exception 'UNIFIED_SHIFT_OWNER_AND_BATCH_REQUIRED';end if;
 select s.*,w.source_scope,w.state as warrant_state into v_shift
 from reality_internal.governed_employee_shifts_v1 s
 join reality_internal.governed_employee_completion_warrants_v1 w
  on w.shift_id=s.shift_id and w.owner_id=s.owner_id
  and w.plan_fingerprint=s.plan_fingerprint
 where s.shift_id=p_shift_id and s.owner_id=p_owner_id
  and s.authorized_at is not null and s.planned_start_at<=clock_timestamp()
  and s.planned_end_at='infinity'::timestamptz
  and s.closed_at is null
  and s.status in ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  and w.state='ACTIVE';
 if not found then return jsonb_build_object(
  'status','NO_ACTIVE_OWNER_BOUND_EXECUTION_GRAPH',
  'shift_id',p_shift_id,'jobs','[]'::jsonb,
  'new_job_created',false,'installation_authorized',false,
  'production_changed',false);end if;
 v_source_count:=jsonb_array_length(v_shift.source_scope);
 if v_source_count<1 or v_source_count>4 then
  raise exception 'UNIFIED_SHIFT_WORK_SCOPE_SIZE_INVALID';end if;
 for v_step in
  select t.step_index,t.source_ref,t.source_status,t.state,
   t.proof_sha256,t.proof
  from reality_internal.governed_employee_shift_steps_v1 t
  where t.shift_id=v_shift.shift_id and t.step_index between 2 and 5
   and t.source_ref is not null
  order by t.step_index
 loop
  v_count:=v_count+1;
  v_source:=v_step.source_ref;
  if not exists(select 1 from jsonb_array_elements(v_shift.source_scope) x
    where (x->>'step_index')::int=v_step.step_index
      and x->>'source_ref'=v_source) then
   raise exception 'UNIFIED_SHIFT_FROZEN_SOURCE_FINGERPRINT_CHANGED';end if;
  v_verified:=v_step.state='SOURCE_CHECKED'
   and v_step.proof_sha256~'^sha256:[a-f0-9]{64}$'
   and v_step.proof->>'kind'='GITHUB_SOURCE_READBACK'
   and v_step.proof->>'source_url'=v_source
   and v_step.proof->>'provider_checked'='true'
   and v_step.proof->>'read_only'='true'
   and v_step.proof->>'production_changed'='false'
   and v_step.proof_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
    pg_catalog.convert_to(v_step.proof::text,'UTF8')),'hex');
  if not v_verified then
   v_kind:='UNVERIFIED_SOURCE';v_work:=null;
   v_phase:=v_step.state;v_next:='VERIFY_SOURCE_BEFORE_ANY_EXECUTION';
  elsif v_source~'^https://github[.]com/maloney2323/Reality/pull/[1-9][0-9]*$' then
   select count(*),min(a.original_work_id),min(a.phase)
   into v_matches,v_work,v_phase
   from reality_internal.riley_pr_review_originals_v1 a
   where a.shift_id=v_shift.shift_id and a.owner_id=v_shift.owner_id
    and a.source_ref=v_source
    and a.source_proof_sha256=v_step.proof_sha256;
   if v_matches>1 then raise exception 'UNIFIED_PR_ORIGINAL_AMBIGUOUS';end if;
   v_kind:='REAL_PR_REVIEW_ORIGINAL';
   v_next:=case when v_matches=0 then 'ADMIT_ONE_VERIFIED_PR_REVIEW'
     when v_phase='SETTLED' then 'INDEPENDENT_FINAL_PR_RECEIPT_READBACK'
     when v_phase='PREPARED' then 'CONTINUE_VERIFIED_PR_REVIEW'
     else 'READ_CURRENT_PR_REVIEW_PROVIDER_EFFECT' end;
  elsif v_source~'^https://github[.]com/maloney2323/Reality/issues/[1-9][0-9]*$' then
   -- A source-checked issue does NOT become a code repair by inference.
   -- Reconcile only an already admitted, exact shift/source-proof original.
   select count(*),min(j.original_work_id),min(j.phase)
   into v_matches,v_work,v_phase
   from reality_internal.riley_unattended_repair_originals_v1 j
   where j.shift_id=v_shift.shift_id and j.owner_id=v_shift.owner_id
    and j.issue_url=v_source
    and j.issue_number=pg_catalog.split_part(v_source,'/issues/',2)::int
    and j.shift_source_proof_sha256=v_step.proof_sha256
    and j.production_changed=false;
   if v_matches>1 then raise exception 'UNIFIED_REPAIR_ORIGINAL_AMBIGUOUS';end if;
   if v_matches=1 or
      v_source='https://github.com/maloney2323/Reality/issues/263' then
    -- Preserve the existing exact #263 admission/settlement path unchanged.
    v_kind:='REAL_ENGINEERING_REPAIR_ORIGINAL';
    v_next:=case when v_matches=0 then 'ADMIT_VERIFIED_CURRENT_REPAIR'
      when v_phase='SOURCE_ADMITTED' then 'GENERATE_AND_INDEPENDENTLY_TEST_SAME_REPAIR'
      when v_phase='CANDIDATE_VERIFIED_AWAITING_EXACT_APPROVAL'
       then 'REQUEST_EXACT_ARTIFACT_INSTALL_APPROVAL_IN_CHAT'
      when v_phase='SETTLED' then 'VERIFY_DURABLE_ORIGINAL_FINAL_RECEIPT'
      else 'RECONCILE_CURRENT_REPAIR_WITHOUT_REPLAY' end;
   else
    -- A separate, evidence-bound commit-reference triage is not a code
    -- repair, a generated capability, or an installation authorization.
    select count(*),min(c.original_work_id),min(c.phase)
    into v_matches,v_work,v_phase
    from reality_internal.riley_commit_reference_triage_originals_v1 c
    where c.shift_id=v_shift.shift_id and c.owner_id=v_shift.owner_id
      and c.source_ref=v_source
      and c.source_proof_sha256=v_step.proof_sha256
      and c.production_changed=false;
    if v_matches>1 then raise exception 'UNIFIED_COMMIT_TRIAGE_ORIGINAL_AMBIGUOUS';end if;
    if v_matches=1 then
     v_kind:='REAL_COMMIT_REFERENCE_TRIAGE_ORIGINAL';
     v_next:=case
       when v_phase='SOURCE_ADMITTED'
        then 'VERIFY_AND_RECORD_COMMIT_ASSOCIATION_EVIDENCE'
       when v_phase='EVIDENCE_VERIFIED'
        then 'AWAIT_INDEPENDENT_COMMIT_TRIAGE_DISPOSITION'
       when v_phase='SETTLED'
        then 'INDEPENDENT_FINAL_COMMIT_TRIAGE_RECEIPT_READBACK'
       else 'RECONCILE_COMMIT_TRIAGE_WITHOUT_REPLAY' end;
    else
     select count(*),min(q.original_work_id),min(q.phase)
     into v_matches,v_work,v_phase
     from reality_internal.genuine_capability_queue_v1 q
     join public.universe_events orig on orig.event_id=q.original_work_event_id
       and orig.epistemic_status='VERIFIED'
       and orig.payload->>'owner_id'=v_shift.owner_id::text
       and orig.payload->>'original_work_id'=q.original_work_id
       and orig.payload->>'issue_number'=pg_catalog.split_part(v_source,'/issues/',2)
     where q.owner_id=v_shift.owner_id;
     if v_matches>1 then raise exception 'UNIFIED_UNIVERSE_ORIGINAL_AMBIGUOUS';end if;
     v_kind:=case when v_matches=1 then 'GENUINE_UNIVERSE_CAPABILITY_ORIGINAL'
       else 'SOURCE_REVIEW_NOT_YET_AN_EXECUTABLE_ORIGINAL' end;
     v_next:=case when v_matches=1 then
       'EXECUTE_ONLY_WITH_CURRENT_UNIVERSE_GOAL_AND_INDEPENDENT_FROZEN_PROOF'
       else 'QUALIFY_DISTINCT_OWNER_WORK_NO_FAKE_JOB' end;
    end if;
   end if;
  end if;
  v_items:=v_items||jsonb_build_array(jsonb_build_object(
   'source_step_index',v_step.step_index,'source_ref',v_source,
   'source_proof_sha256',v_step.proof_sha256,
   'independent_source_proof_verified',v_verified,
   'original_kind',v_kind,'original_work_id',v_work,
   'phase',coalesce(v_phase,'NOT_ADMITTED'),
   'next_governed_action',v_next,
   'provider_final_receipt_ref',case
    when v_kind='REAL_COMMIT_REFERENCE_TRIAGE_ORIGINAL' and v_phase='SETTLED'
    then (select 'supabase:riley_commit_reference_triage_originals_v1:'||c.final_receipt_id::text
     from reality_internal.riley_commit_reference_triage_originals_v1 c
     where c.shift_id=v_shift.shift_id and c.owner_id=v_shift.owner_id
       and c.source_ref=v_source and c.source_proof_sha256=v_step.proof_sha256
       and c.original_work_id=v_work and c.phase='SETTLED'
       and c.execution_origin='OWNER_DIRECTED_CHATGPT_GITHUB_ACTION'
       and c.provider_comment_id>0 and c.final_receipt_id is not null
       and c.production_changed=false) else null end,
   'capability_installation_authorized',false,
   'original_job_completed_by_graph',false,
   'provider_effect_claimed_by_graph',false));
 end loop;
 if v_count<>v_source_count then
  raise exception 'UNIFIED_SHIFT_SELECTED_SOURCE_COUNT_CHANGED';end if;
 return jsonb_build_object(
  'status','OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
  'shift_id',v_shift.shift_id,'owner_id',v_shift.owner_id,
  'plan_fingerprint',v_shift.plan_fingerprint,
  'completion_bound',true,'selected_sources',v_count,
  'jobs',v_items,'execution_scope_from_owner_warrant_only',true,
  'new_job_created',false,'installation_authorized',false,
  'original_job_completed_by_graph',false,
  'production_changed',false);
end $function$;

CREATE OR REPLACE FUNCTION public.reality_read_current_shift_execution_graph_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_count int;v_shift uuid;v_owner uuid;
begin
 if current_user<>'service_role' then
  raise exception 'UNIFIED_ACTIVE_EXECUTION_SERVICE_ONLY';end if;
 select count(*),min(s.shift_id::text)::uuid,min(s.owner_id::text)::uuid
 into v_count,v_shift,v_owner
 from reality_internal.governed_employee_shifts_v1 s
 join reality_internal.governed_employee_completion_warrants_v1 w
  on w.shift_id=s.shift_id and w.owner_id=s.owner_id
   and w.plan_fingerprint=s.plan_fingerprint
 where s.authorized_at is not null and s.closed_at is null
  and s.planned_start_at<=clock_timestamp()
  and s.planned_end_at='infinity'::timestamptz
  and s.status in ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  and w.state='ACTIVE';
 if v_count=0 then return jsonb_build_object(
  'status','NO_CURRENT_OWNER_SHIFT_EXECUTION_GRAPH',
  'jobs','[]'::jsonb,'installation_authorized',false,
  'production_changed',false);end if;
 if v_count<>1 then
  raise exception 'UNIFIED_OWNER_EXECUTION_MULTIPLE_SHIFT_AMBIGUITY';end if;
 return public.reality_read_owner_shift_execution_graph_v1(v_owner,v_shift);
end $function$;
