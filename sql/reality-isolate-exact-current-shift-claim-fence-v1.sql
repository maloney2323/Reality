-- Harden only the existing same-original claim and wake. This patch does not
-- create a shift, queue row, original, notice, or provider call.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR encode(sha256(convert_to(pg_get_functiondef('public.reality_claim_exact_shift_original_v1(uuid,text,uuid)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM '6ee230e73d60fd7690a80adc721e6142f9b95addb1a679dfb0c5ab672165927f'
 OR encode(sha256(convert_to(pg_get_functiondef('public.reality_read_shift_capability_wake_v1(uuid,text,uuid)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM 'bb4f334806f41b79fcd3e96af2e494a928990d761d0bf2ce899e9102079ad5b3'
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_SHIFT_CLAIM_BASELINE_REQUIRED'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.reality_read_shift_capability_wake_v1(p_shift_id uuid, p_original_work_id text, p_trigger_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare v record;v_count integer:=0;v_now timestamptz:=clock_timestamp();
begin
 if current_user<>'service_role' then
  raise exception 'RILEY_WAKE_SERVICE_ROLE_REQUIRED';
 end if;
 if p_shift_id is null or p_trigger_id is null or
    coalesce(p_original_work_id,'') !~ '^work:[a-f0-9]{32}$' then
  return jsonb_build_object('status','NO_ELIGIBLE_SHIFT_CAPABILITY_WAKE');
 end if;
 for v in
  select s.shift_id,q.trigger_id,q.original_work_id,q.gap_event_id,
    t.source_ref,t.proof_sha256
  from reality_internal.governed_employee_shifts_v1 s
  join reality_internal.governed_employee_shift_steps_v1 t
    on t.shift_id=s.shift_id and t.step_index between 2 and 5
  join public.universe_events e
    on e.entity_type='reality_original_source_backed_repair_work'
     and e.epistemic_status='VERIFIED'
     and e.payload->>'owner_id'=s.owner_id::text
     and e.provenance->>'principal_id'=s.owner_id::text
     and e.payload->>'owner_authorized_investigation'='true'
     and e.payload->>'owner_authorized_installation'='false'
     and e.payload->>'original_job_completed'='false'
     and e.payload->>'production_changed'='false'
     and e.payload->>'issue_number'=split_part(t.source_ref,'/issues/',2)
  join reality_internal.genuine_capability_queue_v1 q
    on q.original_work_event_id=e.event_id
     and q.owner_id=s.owner_id
     and q.original_work_id=e.payload->>'original_work_id'
     and q.conversation_id::text=e.provenance->>'conversation_id'
  join reality_internal.goal_publication_epochs epoch
    on epoch.user_id=q.owner_id
     and epoch.conversation_id=q.conversation_id
     and epoch.last_transition_event_id=q.goal_transition_event_id
  join public.universe_events gap
    on gap.event_id=q.gap_event_id and gap.epistemic_status='VERIFIED'
  where s.shift_id=p_shift_id
   and s.status='AWAITING_EXACT_ORIGINAL_WORK'
   and s.closed_at is null and s.authorized_at is not null and s.authorized_at<=v_now
   and s.planned_start_at<=v_now and s.planned_end_at>v_now
   and q.source_ref=t.source_ref
   and q.trigger_id=p_trigger_id
   and q.original_work_id=p_original_work_id
   and q.phase in ('PENDING_FROZEN_REPRODUCTION',
    'EVIDENCE_RECONCILIATION_REQUIRED',
    'FROZEN_REPRODUCED_AWAITING_CANDIDATE')
   and q.claim_id is null
   -- A source-only observation is not enough to allow worker pickup. If this
   -- original is already attributed to another shift, do not rebind it.
   and not exists(select 1 from reality_internal.governed_employee_original_claims_v1 prior
    where prior.original_work_id=q.original_work_id
     and (prior.shift_id is distinct from s.shift_id OR prior.owner_id is distinct from s.owner_id
          OR prior.trigger_id is distinct from q.trigger_id))
   and not exists(select 1 from reality_internal.governed_employee_completion_warrants_v1 w
    where w.shift_id=s.shift_id and (w.owner_id is distinct from s.owner_id OR w.plan_fingerprint is distinct from s.plan_fingerprint
     OR w.state is distinct from 'ACTIVE' OR w.settled_at is not null
     OR not exists(select 1 from jsonb_array_elements(CASE WHEN jsonb_typeof(w.source_scope)='array'
      THEN w.source_scope ELSE '[]'::jsonb END) src WHERE src->>'source_ref'=t.source_ref
      AND src->>'step_index'=t.step_index::text)))
   and t.state='SOURCE_CHECKED' and t.source_status='OPEN_ISSUE'
   and t.source_ref ~
    '^https://github[.]com/maloney2323/Reality/issues/[1-9][0-9]*$'
   and t.proof->>'kind'='GITHUB_SOURCE_READBACK'
   and t.proof->>'source_url'=t.source_ref
   and t.proof->>'provider_status'='OPEN_ISSUE'
   and t.proof->>'provider_checked'='true'
   and t.proof->>'read_only'='true'
   and t.proof->>'production_changed'='false'
   and t.proof_sha256='sha256:'||encode(
     sha256(convert_to(t.proof::text,'UTF8')),'hex')
   and not exists(
    select 1 from reality_internal.genuine_independent_final_receipts_v1 r
    where r.owner_id=q.owner_id
     and r.original_work_id=q.original_work_id)
   and not exists(
    select 1 from public.universe_events settled
    where settled.epistemic_status='VERIFIED'
     and settled.payload->>'owner_id'=s.owner_id::text
     and settled.payload->>'original_work_id'=q.original_work_id
     and settled.payload->>'constitutional_phase'='SETTLED'
     and settled.payload->>'original_job_completed'='true')
 loop
  v_count:=v_count+1;
  if v_count>1 then
   return jsonb_build_object('status','NO_ELIGIBLE_SHIFT_CAPABILITY_WAKE');
  end if;
 end loop;
 if v_count<>1 then
  return jsonb_build_object('status','NO_ELIGIBLE_SHIFT_CAPABILITY_WAKE');
 end if;
 if v.gap_event_id is null then
  return jsonb_build_object('status','NO_ELIGIBLE_SHIFT_CAPABILITY_WAKE');
 end if;
 return jsonb_build_object(
  'status','EXACT_SHIFT_CAPABILITY_WAKE_ELIGIBLE',
  'shift_id',v.shift_id,'original_work_id',v.original_work_id,
  'trigger_id',v.trigger_id,'source_event_id',v.gap_event_id,
  'source_ref',v.source_ref,'source_proof_sha256',v.proof_sha256,
  'existing_job_only',true,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false);
end
$function$;
CREATE OR REPLACE FUNCTION public.reality_claim_exact_shift_original_v1(p_shift_id uuid, p_original_work_id text, p_trigger_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare v_candidate jsonb;v_gate jsonb;v_shift record;v_existing record;
 v_claim uuid:=gen_random_uuid();v_now timestamptz:=clock_timestamp();
begin
 if current_user<>'service_role' then
   raise exception 'SHIFT_ORIGINAL_CLAIM_SERVICE_ROLE_REQUIRED';
 end if;
 if p_shift_id is null or p_trigger_id is null or
    coalesce(p_original_work_id,'') !~ '^work:[a-f0-9]{32}$' then
   return jsonb_build_object('status','EXACT_SHIFT_JOB_CLAIM_DENIED',
    'installation_authorized',false,'production_changed',false);
 end if;
 -- Lock the actual shift before checking the existing queue. A competing
 -- shift claim cannot invent an original work authorization.
 select * into v_shift from reality_internal.governed_employee_shifts_v1
 where shift_id=p_shift_id and status in ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  and planned_start_at<=v_now and planned_end_at>v_now
  and authorized_at is not null and authorized_at<=v_now and closed_at is null
 for update;
 if not found then
  return jsonb_build_object('status','EXACT_SHIFT_JOB_CLAIM_DENIED',
    'installation_authorized',false,'production_changed',false);
 end if;
 -- Serialize with withdrawal of a current completion warrant.
 perform 1 from reality_internal.governed_employee_completion_warrants_v1 w
  where w.shift_id=p_shift_id for share;
 v_gate:=public.reality_read_shift_capability_wake_v1(
   p_shift_id,p_original_work_id,p_trigger_id);
 v_now:=clock_timestamp();
 if v_shift.planned_end_at<=v_now
    or v_gate->>'status' IS DISTINCT FROM 'EXACT_SHIFT_CAPABILITY_WAKE_ELIGIBLE'
    or v_gate->>'shift_id' IS DISTINCT FROM p_shift_id::text
    or v_gate->>'original_work_id' IS DISTINCT FROM p_original_work_id
    or v_gate->>'trigger_id' IS DISTINCT FROM p_trigger_id::text
    or coalesce(v_gate->>'source_event_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
    or coalesce(v_gate->>'source_ref','') !~ '^https://github[.]com/maloney2323/Reality/issues/[1-9][0-9]*$'
    or coalesce(v_gate->>'source_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$' or
    v_gate->>'existing_job_only' IS DISTINCT FROM 'true' or
    v_gate->>'installation_authorized' IS DISTINCT FROM 'false' or
    v_gate->>'original_job_completed' IS DISTINCT FROM 'false' or
    v_gate->>'production_changed' IS DISTINCT FROM 'false' then
   return jsonb_build_object('status','EXACT_SHIFT_JOB_CLAIM_DENIED',
    'installation_authorized',false,'production_changed',false);
 end if;
 -- Global original-work uniqueness guarantees a different shift cannot
 -- consume the same execution claim, even if a worker restarts.
 insert into reality_internal.governed_employee_original_claims_v1(
    shift_id,owner_id,original_work_id,trigger_id,source_event_id,
    source_ref,source_proof_sha256,claim_id,claim_expires_at)
 values (
    p_shift_id,v_shift.owner_id,p_original_work_id,p_trigger_id,
    (v_gate->>'source_event_id')::uuid,
    v_gate->>'source_ref',v_gate->>'source_proof_sha256',
    v_claim,least(v_shift.planned_end_at,v_now+interval '3 minutes'))
 on conflict do nothing;
 if found then
  return jsonb_build_object('status','EXACT_EXISTING_SHIFT_ORIGINAL_CLAIMED',
   'shift_id',p_shift_id,'original_work_id',p_original_work_id,
   'owner_id',v_shift.owner_id,'trigger_id',p_trigger_id,
   'claim_id',v_claim,'claim_expires_at',least(v_shift.planned_end_at,v_now+interval '3 minutes'),
   'original_execution_completed',false,'owner_installation_authorized',false,
   'production_changed',false);
 end if;
 select * into v_existing from reality_internal.governed_employee_original_claims_v1
 where original_work_id=p_original_work_id AND owner_id=v_shift.owner_id
  AND shift_id=p_shift_id AND trigger_id=p_trigger_id
  AND source_event_id::text=v_gate->>'source_event_id'
  AND source_ref=v_gate->>'source_ref' AND source_proof_sha256=v_gate->>'source_proof_sha256';
 if not found then
  return jsonb_build_object('status','EXACT_SHIFT_JOB_CLAIM_DENIED',
    'installation_authorized',false,'production_changed',false);
 end if;
 return jsonb_build_object(
  'status','ORIGINAL_ALREADY_CLAIMED_NO_AUTOMATIC_REPLAY',
  'shift_id',v_existing.shift_id,'original_work_id',p_original_work_id,
  'existing_phase',v_existing.phase,'claim_id',null,
  'original_execution_completed',false,'owner_installation_authorized',false,
  'production_changed',false);
end
$function$;
COMMIT;
