-- Disposable schema plus the real epoch, legacy controller and completion
-- controller. No provider credentials, worker or production transport.
do $$ begin
 if not exists(select 1 from pg_roles where rolname='service_role') then
  create role service_role;
 end if;
 if not exists(select 1 from pg_roles where rolname='anon') then create role anon; end if;
 if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
end $$;
create schema reality_internal;
grant usage on schema reality_internal to service_role;
create schema auth;
create function auth.uid() returns uuid language sql stable as 'select null::uuid';
create table public.universe_events(
 event_id uuid,assertion_time timestamptz,created_at timestamptz,continuity_root_id uuid,payload jsonb,provenance jsonb);
create table public.reality_chat_messages(
 id uuid primary key,user_id uuid not null,conversation_id uuid not null,request_id uuid not null,
 role text not null,content text not null,created_at timestamptz not null default clock_timestamp());
grant select,insert on public.reality_chat_messages to service_role;
\ir ../sql/reality-atomic-goal-publication-v0.1.sql
\ir ../sql/reality-execution-single-use-reservation-v0.1.sql
\ir ../supabase/migrations/20261104_governed_employee_shift_queue_v1.sql
\ir ../supabase/migrations/20261105180000_flexible_governed_employee_shifts_v2.sql
\ir ../supabase/migrations/20261106_adaptive_one_to_twelve_hour_governed_shift_v3.sql
\ir ../supabase/migrations/20261108_completion_bound_employee_work_warrant_v1.sql
\ir ../supabase/migrations/20261214223000_reality_chat_shift_approval_epoch_v1.sql
-- CI's existing shared role intentionally is not BYPASSRLS. Scope its
-- equivalent fixture access to these two disposable real controller tables.
create policy fixture_shift_service on reality_internal.governed_employee_shifts_v1
 for all to service_role using (true) with check (true);
create policy fixture_shift_steps_service on reality_internal.governed_employee_shift_steps_v1
 for all to service_role using (true) with check (true);
create function public.fixture_id(n integer) returns uuid language sql immutable
 as $$select ('d1000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid$$;
create function public.fixture_send(own integer,conv integer,turn integer) returns void language sql
 as $$insert into public.reality_chat_messages(id,user_id,conversation_id,request_id,role,content)
 values(public.fixture_id(turn+500),public.fixture_id(own),public.fixture_id(conv),public.fixture_id(turn),'user','Fixture shift request')$$;
create function public.fixture_steps(h integer) returns jsonb language sql immutable as $$
 select jsonb_agg(jsonb_build_object('sequence',i,
 'id',(array['preflight','issue_validation','failure_reproduction','change_review','additional_triage','governed_execution','independent_acceptance','shift_close'])[i],
 'stage',(array['SOURCE_RECONCILIATION','VERIFY_OPEN_ISSUE','VERIFY_PROVIDER_EVIDENCE','REVIEW_INDEPENDENT_EVIDENCE','QUALIFY_NEXT_WORK','CONDITIONAL_EXECUTION_WINDOW','CONDITIONAL_VERIFICATION_WINDOW','EVIDENCE_AND_VALUE_REPORT'])[i],
 'elapsed_minutes_not_human_labor',true,'offset_start_minutes',(i-1)*h*60/8,
 'offset_end_minutes',i*h*60/8,'planning_minutes',i*h*60/8-(i-1)*h*60/8,
 'required_gate',case when i in (6,7) then 'fixture_gate' end,
 'candidate',case when i=2 then jsonb_build_object('source_url','https://github.com/maloney2323/Reality/issues/812','title','Fixture source') end
 ) order by i) from generate_series(1,8) i
$$;
create function public.fixture_fingerprint(h integer) returns text language sql immutable
 as $$select 'sha256:'||encode(sha256(convert_to(public.fixture_steps(h)::text,'UTF8')),'hex')$$;
create function public.fixture_approve(o integer,c integer,t integer,r bigint,h integer,m integer default null)
 returns text language sql volatile as $$
 select public.reality_authorize_current_chat_employee_shift_v1(public.fixture_id(o),public.fixture_id(c),
 public.fixture_id(t),public.fixture_id(coalesce(m,t+500)),r,0,null,
 public.fixture_fingerprint(h),clock_timestamp(),clock_timestamp(),public.fixture_steps(h))->>'status'
 $$;
create table public.fixture_wakes(shift_id uuid not null references reality_internal.governed_employee_shifts_v1);
create function public.fixture_count_wake() returns trigger language plpgsql security definer set search_path='' as $$
 begin insert into public.fixture_wakes values(new.shift_id); return new;end $$;
create trigger fixture_after_approval after insert on reality_internal.governed_employee_completion_warrants_v1
 for each row execute function public.fixture_count_wake();

select public.fixture_send(1,11,101),public.fixture_send(2,12,201),public.fixture_send(3,13,301),
 public.fixture_send(3,14,401),public.fixture_send(5,15,501);
set role service_role;
do $$ begin
 if public.fixture_approve(5,15,501,null,4) is distinct from 'CHAT_SHIFT_PROPOSAL_BINDING_REQUIRED'
 or public.fixture_approve(5,15,501,2,4) is distinct from 'CHAT_SHIFT_PROPOSAL_SUPERSEDED'
 or public.fixture_approve(5,15,501,1,4,999) is distinct from 'CHAT_SHIFT_PROPOSAL_SUPERSEDED'
 then raise exception 'MISSING_OR_FORGED_CHAT_APPROVAL_TURN_ACCEPTED';end if;
 if (public.reality_authorize_employee_completion_shift_v1(public.fixture_id(4),public.fixture_fingerprint(8),
    clock_timestamp(),clock_timestamp(),public.fixture_steps(8))->>'status') is distinct from 'SHIFT_DURABLY_AUTHORIZED'
 then raise exception 'EXPLICIT_MANUAL_PLANNER_BROKEN';end if;
end $$;
reset role;
do $$ begin
 if has_function_privilege('authenticated','public.reality_authorize_current_chat_employee_shift_v1(uuid,uuid,uuid,uuid,bigint,bigint,uuid,text,timestamptz,timestamptz,jsonb)','EXECUTE')
 or has_function_privilege('anon','public.reality_authorize_current_chat_employee_shift_v1(uuid,uuid,uuid,uuid,bigint,bigint,uuid,text,timestamptz,timestamptz,jsonb)','EXECUTE')
 then raise exception 'BROWSER_ROLE_CAN_AUTHORIZE_DIRECTLY';end if;
end $$;
