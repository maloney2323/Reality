-- Record an inquiry only against its still-current owner objective and
-- discovery observation. This never creates work or confers authority.
alter table reality_internal.employee_temporal_inquiries_v1
 add column if not exists source_head_sha text,
 add column if not exists mission_goal_id text,
 add column if not exists mission_revision bigint,
 add column if not exists mission_receipt_id uuid;

-- Same deterministic UUID normalization as the existing Continuity Spine.
create or replace function reality_internal.employee_inquiry_account_mission_root_v1(p_owner_id uuid)
returns uuid language sql immutable strict set search_path to '' as $fn$
 select pg_catalog.encode(pg_catalog.set_byte(pg_catalog.set_byte(raw,6,(pg_catalog.get_byte(raw,6)&15)|80),
  8,(pg_catalog.get_byte(raw,8)&63)|128),'hex')::uuid
 from (select pg_catalog.substring(pg_catalog.sha256(pg_catalog.convert_to(
  'personal:owner-business-mission:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   'reality:owner-primary-business-mission:v1:'||p_owner_id::text,'UTF8')),'hex'),'UTF8')),1,16) as raw) x
$fn$;
revoke all on function reality_internal.employee_inquiry_account_mission_root_v1(uuid) from public,anon,authenticated;
grant execute on function reality_internal.employee_inquiry_account_mission_root_v1(uuid) to service_role;

-- The authoritative goal writer appends via PostgREST. Share the same scoped
-- transaction lock from the actual append, not from a separate JS preflight.
create or replace function reality_internal.lock_employee_inquiry_mission_append_v1()
returns trigger language plpgsql set search_path to '' as $fn$
begin
 if new.payload->>'event_type'='AUTHORITATIVE_USER_GOAL_TRANSITION' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
   'employee-inquiry-mission:'||new.continuity_root_id::text,0));
 end if;
 return new;
end $fn$;
revoke all on function reality_internal.lock_employee_inquiry_mission_append_v1() from public,anon,authenticated;
drop trigger if exists employee_inquiry_mission_append_fence_v1 on public.universe_events;
create trigger employee_inquiry_mission_append_fence_v1 before insert on public.universe_events
 for each row execute function reality_internal.lock_employee_inquiry_mission_append_v1();

drop function if exists public.reality_record_owner_employee_time_inquiry_v1(uuid,uuid,text,timestamptz,text,text,text,text,text);
create or replace function public.reality_record_owner_employee_time_inquiry_v1(
 p_claim_id uuid,p_owner_id uuid,p_provider_proof_sha256 text,
 p_provider_checked_at timestamptz,p_model_response_id text,
 p_question text,p_investigation text,p_next_proof text,p_recommendation text,
 p_source_head_sha text,p_mission_goal_id text,p_mission_revision bigint,p_mission_receipt_id uuid)
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
declare v reality_internal.employee_temporal_inquiries_v1%rowtype;
 mission_root uuid; mission_count bigint; exact_receipt_count bigint;
begin
 if current_user <> 'service_role' or p_claim_id is null or p_owner_id is null then
  raise exception 'TIME_INQUIRY_RECORD_SERVICE_OWNER_REQUIRED';end if;
 if p_provider_proof_sha256 is null or p_provider_proof_sha256 !~ '^sha256:[a-f0-9]{64}$'
  or p_model_response_id is null or p_model_response_id !~ '^resp_[A-Za-z0-9_-]{4,160}$'
  or p_provider_checked_at is null or
   p_provider_checked_at < clock_timestamp()-interval '15 minutes'
  or p_provider_checked_at > clock_timestamp()+interval '2 minutes'
  or length(trim(coalesce(p_question,''))) not between 15 and 900
  or length(trim(coalesce(p_investigation,''))) not between 20 and 2500
  or length(trim(coalesce(p_next_proof,''))) not between 15 and 1500
  or p_recommendation is null or
   p_recommendation not in ('INVESTIGATE_MORE','OWNER_REVIEW','NO_NEW_WORK')
 then raise exception 'TIME_INQUIRY_MODEL_OR_PROVIDER_RESULT_INVALID';end if;
 if num_nonnulls(p_mission_goal_id,p_mission_revision,p_mission_receipt_id) not in (0,3)
  or (p_mission_goal_id is not null and (p_mission_goal_id !~ '^user-goal:[a-f0-9]{32}$' or p_mission_revision<1))
  or (p_source_head_sha is not null and p_source_head_sha !~ '^[a-f0-9]{40}$')
 then raise exception 'TIME_INQUIRY_RECORD_BASIS_INVALID';end if;

 if p_mission_receipt_id is not null then
  -- Run in the normal PostgREST transaction isolation so the read after the
  -- lock sees appends which committed while this transaction was waiting.
  if current_setting('transaction_isolation') <> 'read committed' then
   raise exception 'TIME_INQUIRY_RECORD_ISOLATION_UNSUPPORTED';end if;
  mission_root:=reality_internal.employee_inquiry_account_mission_root_v1(p_owner_id);
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('employee-inquiry-mission:'||mission_root::text,0));
  select count(*),count(*) filter(where e.event_id=p_mission_receipt_id
   and e.payload->>'goal_id'=p_mission_goal_id
   and e.payload->>'operation' in ('SET_ACTIVE','START_DETOUR','RESUME')
   and e.payload->>'principal_id'=p_owner_id::text)
  into mission_count,exact_receipt_count from public.universe_events e
   where e.continuity_root_id=mission_root and e.worldline_id=mission_root
    and e.payload->>'event_type'='AUTHORITATIVE_USER_GOAL_TRANSITION';
  if mission_count is distinct from p_mission_revision or exact_receipt_count<>1 then
   raise exception 'TIME_INQUIRY_OBJECTIVE_CHANGED_AT_RECORDING';end if;
 end if;

 -- Lock the authoritative, still-fresh inventory rows for this claim while
 -- finalizing. The external read is only an observed basis, not a distributed lock.
 perform 1 from reality_internal.employee_temporal_inquiries_v1 t
  join reality_internal.employee_discovery_observations_v1 o
   on o.owner_id=t.owner_id and o.employee=t.employee
   and o.source_ref=t.source_ref and o.evidence_sha256=t.evidence_sha256
  join reality_internal.employee_discovery_role_coverage_v1 c
   on c.owner_id=t.owner_id and c.employee=t.employee
  where t.claim_id=p_claim_id and t.owner_id=p_owner_id and t.phase='CLAIMED'
   and (t.source_ref like 'https://github.com/%/pull/%')=(p_source_head_sha is not null)
   and o.disposition in ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
   and not o.qualified_job_created and not o.shift_authorized and not o.installation_authorized
   and not o.production_changed and not c.execution_authorized and c.qualified_jobs=0
   and c.checked_at>=clock_timestamp()-interval '12 hours'
   and o.last_reconciled_at>=clock_timestamp()-interval '12 hours'
  for update of t for share of o,c;
 if not found then raise exception 'TIME_INQUIRY_STALE_OR_REPLAYED_CLAIM';end if;

 update reality_internal.employee_temporal_inquiries_v1 t
 set phase='RECORDED',provider_proof_sha256=p_provider_proof_sha256,
     provider_checked_at=p_provider_checked_at,model_response_id=p_model_response_id,
     question=trim(p_question),investigation=trim(p_investigation),
     next_proof=trim(p_next_proof),recommendation=p_recommendation,
     finished_at=clock_timestamp(),source_head_sha=p_source_head_sha,
     mission_goal_id=p_mission_goal_id,mission_revision=p_mission_revision,mission_receipt_id=p_mission_receipt_id
 where t.claim_id=p_claim_id and t.owner_id=p_owner_id and t.phase='CLAIMED'
  and exists (select 1
   from reality_internal.employee_discovery_observations_v1 o
   join reality_internal.employee_discovery_role_coverage_v1 c
    on c.owner_id=o.owner_id and c.employee=o.employee
   where o.owner_id=t.owner_id and o.employee=t.employee
    and o.source_ref=t.source_ref and o.evidence_sha256=t.evidence_sha256
    and o.disposition in ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
    and o.qualified_job_created=false and o.production_changed=false
    and c.checked_at>=clock_timestamp()-interval '12 hours'
    and o.last_reconciled_at>=clock_timestamp()-interval '12 hours')
 returning * into v;
 if not found then raise exception 'TIME_INQUIRY_STALE_OR_REPLAYED_CLAIM';end if;
 return jsonb_build_object('status','EMPLOYEE_INQUIRY_DURABLY_RECORDED',
  'owner_id',v.owner_id,'employee',v.employee,'source_ref',v.source_ref,
  'evidence_sha256',v.evidence_sha256,'claim_id',v.claim_id,
  'provider_proof_sha256',v.provider_proof_sha256,
  'source_head_sha',v.source_head_sha,'mission_revision',v.mission_revision,'mission_receipt_id',v.mission_receipt_id,
  'question',v.question,'investigation',v.investigation,
  'next_proof',v.next_proof,'recommendation',v.recommendation,
  'investigation_only',true,'new_original_jobs_created',0,
  'execution_authorized',false,'installation_authorized',false,
  'production_changed',false);
end $fn$;
revoke all on function public.reality_record_owner_employee_time_inquiry_v1(uuid,uuid,text,timestamptz,text,text,text,text,text,text,text,bigint,uuid) from public,anon,authenticated;
grant execute on function public.reality_record_owner_employee_time_inquiry_v1(uuid,uuid,text,timestamptz,text,text,text,text,text,text,text,bigint,uuid) to service_role;
