\set ON_ERROR_STOP on
-- Run in an empty, disposable PostgreSQL database only.
\if :{?ppf_shared_transaction}
\else
begin;
\endif
do $roles$ begin
 if not exists(select 1 from pg_roles where rolname='anon') then create role anon;end if;
 if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated;end if;
 if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role bypassrls;end if;
 if not exists(select 1 from pg_roles where rolname='service_role' and rolbypassrls)
 then raise exception 'the disposable PostgreSQL fixture requires a Supabase-like service role';end if;
end $roles$;
create schema if not exists reality_internal;
grant usage on schema reality_internal to service_role;
-- The preexisting legacy migration only needs to observe one watchdog config.
-- There is no scheduler, notification, or deployment in this test database.
create schema cron;
create table cron.job(jobid bigint,command text,jobname text,active boolean,schedule text);
insert into cron.job values(1,'SELECT reconcile_incident_existing_original_handoff_v1();
 SELECT reality_internal.reconcile_stalled_scheduled_capability_inquiries_v1();',
 'reality-governed-wake-watchdog-v1',true,'* * * * *');

create function public.reality_read_owner_capability_gap_feed_v1(p_owner_id uuid)
returns jsonb language sql stable as $fn$
 select jsonb_build_object('status','OWNER_GAP_INTAKE_RECONCILED','owner_id',p_owner_id,
  'read_only',true,'production_changed',false,'ok',true,'items',
  (select jsonb_agg(jsonb_build_object('key','fixture-'||i,'title','Standing inquiry fixture '||i,
    'source_url','https://github.com/maloney2323/Reality/issues/'||i,
    'kind','RESEARCH_OPPORTUNITY','priority',i,
    'executable_job',false,'verified_missing_capability',false,'installation_authorized',false))
   from generate_series(1,4) i));
$fn$;
\ir ../supabase/migrations/20261117_standing_routine_discovery_delegation_v1.sql
\ir ../supabase/migrations/20261117_owner_capability_employee_schedule_v1.sql
\ir ../supabase/migrations/20261117_capability_scheduled_inquiry_execution_v1.sql
\if :{?ppf_shared_transaction}
\ir ../sql/reality-ppf-passive-runtime-routines-v1.sql
\ir ../sql/reality-ppf-passive-runtime-routines-v1.sql
\else
\ir ../sql/reality-exact-standing-capability-inquiry-broker-v1.sql
\ir ../sql/reality-exact-standing-capability-inquiry-broker-v1.sql
\endif

do $privileges$ begin
 if has_function_privilege('anon','public.reality_exact_standing_capability_inquiry_v1(text,jsonb)','EXECUTE')
  or has_function_privilege('authenticated','public.reality_prepare_exact_standing_capability_inquiry_v1(uuid,uuid,text)','EXECUTE')
 then raise exception 'standing broker exposed to a customer role';end if;
end $privileges$;

set local role service_role;
\if :{?standing_host_fixture}
 set local reality.exact_standing_parent_fixture = 'on';
\endif
do $seed$
declare
 v_owner uuid:='7a100000-0011-4000-8000-000000000001';
 r jsonb; claim uuid; fp text; v_record jsonb; i integer;
begin
 perform public.reality_set_owner_routine_delegation_v1(v_owner,true);
 for i in 1..4 loop
  v_record:=public.reality_read_owner_capability_gap_feed_v1(v_owner)->'items'->(i-1);
  fp:=encode(sha256(convert_to(v_record::text,'UTF8')),'hex');
  insert into reality_internal.owner_capability_employee_schedule_v1(
   owner_id,capability_key,evidence_fingerprint,source_title,source_url,priority,capability_kind)
  values(v_owner,v_record->>'key',fp,v_record->>'title',v_record->>'source_url',4-i,'RESEARCH_OPPORTUNITY')
  returning claim_id into claim;
  if i in (1,2) and current_setting('reality.exact_standing_parent_fixture',true)='on' then continue;end if;
  r:=public.reality_record_owner_capability_role_schedule_v1(
   v_owner,claim,fp,'fixture_investigator','Investigator','fixture_verified_reader','Reviewer',
   'Fixture rationale with sufficient detail for the exact inquiry.',
   'Fixture scope with no original customer job execution.',
   'Fixture independent test requirement for source observations.',
   'Fixture limits preserve uncertainty.',30,60,'resp_fixture_triage');
  if r->>'status' is distinct from 'EMPLOYEE_CAPABILITY_INVESTIGATION_SCHEDULED'
  then raise exception 'fixture schedule was not saved: %',r; end if;
  r:=public.reality_prepare_exact_standing_capability_inquiry_v1(v_owner,claim,fp);
  if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_DELIVERY_READY'
   or r is distinct from public.reality_prepare_exact_standing_capability_inquiry_v1(v_owner,claim,fp)
  then raise exception 'the schedule did not persist one exact publish notice: %',r;end if;
 end loop;
end $seed$;
\if :{?standing_host_fixture}
 reset role;
 commit;
 \quit
\endif
do $test$
declare
 v_owner uuid:='7a100000-0011-4000-8000-000000000001';
 worker_a uuid:='7a100000-0022-4000-8000-000000000001';
 worker_b uuid:='7a100000-0022-4000-8000-000000000002';
 v_note jsonb;
 v_other jsonb;
 v_third jsonb;
 v_fourth jsonb;
 v_scope jsonb;
 r jsonb;
 rec jsonb;
 receipt text;
 lease uuid;
 old_lease uuid;
begin
 select public.reality_prepare_exact_standing_capability_inquiry_v1(
  owner_id,claim_id,evidence_fingerprint) into v_note
 from reality_internal.owner_capability_employee_schedule_v1 where owner_id=v_owner and capability_key='fixture-1';
 select public.reality_prepare_exact_standing_capability_inquiry_v1(
  owner_id,claim_id,evidence_fingerprint) into v_other
 from reality_internal.owner_capability_employee_schedule_v1 where owner_id=v_owner and capability_key='fixture-2';
 select public.reality_prepare_exact_standing_capability_inquiry_v1(
  owner_id,claim_id,evidence_fingerprint) into v_third
 from reality_internal.owner_capability_employee_schedule_v1 where owner_id=v_owner and capability_key='fixture-3';
 select public.reality_prepare_exact_standing_capability_inquiry_v1(
  owner_id,claim_id,evidence_fingerprint) into v_fourth
 from reality_internal.owner_capability_employee_schedule_v1 where owner_id=v_owner and capability_key='fixture-4';
 r:=public.reality_claim_next_scheduled_capability_inquiry_v1();
 if r->>'status' is distinct from 'NO_STANDING_SCHEDULED_CAPABILITY_INQUIRY_DUE'
 then raise exception 'legacy claim touched exact pending work: %',r;end if;
 v_scope:=v_note||jsonb_build_object('worker_lease_id',worker_a);
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',
  v_scope||jsonb_build_object('event_id',v_other->>'event_id'));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_HELD'
 then raise exception 'event substitution was accepted: %',r;end if;
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',
  v_scope||jsonb_build_object('owner_id','7a100000-0011-4000-8000-000000000002'));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_HELD'
 then raise exception 'owner substitution was accepted: %',r;end if;
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',v_scope);
 if r->>'status' is distinct from 'OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED'
  or r->>'capability_key' is distinct from 'fixture-1'
 then raise exception 'exact original was not claimed: %',r;end if;
 old_lease:=(r->>'inquiry_lease_id')::uuid;
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',
  v_scope||jsonb_build_object('worker_lease_id',worker_b));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_BUSY'
 then raise exception 'parallel claim was not fenced: %',r;end if;
 update reality_internal.owner_capability_employee_schedule_v1
 set inquiry_claimed_at=clock_timestamp()-interval '11 minutes'
 where claim_id=(v_note->>'claim_id')::uuid;
 v_scope:=v_scope||jsonb_build_object('worker_lease_id',worker_b);
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',v_scope);
 lease:=(r->>'inquiry_lease_id')::uuid;
 if r->>'status' is distinct from 'OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED'
  or lease is null or lease=old_lease
  or (select daily_reserved from reality_internal.owner_routine_delegations_v1 where owner_id=v_owner)<>1
 then raise exception 'a lost claim acknowledgment did not recover without re-reserving: %',r;end if;
 r:=public.reality_exact_standing_capability_inquiry_v1('authorize',v_scope||
  jsonb_build_object('stage','SOURCE_READBACK','worker_lease_id',worker_a,'inquiry_lease_id',old_lease));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_HELD'
 then raise exception 'superseded worker can advance: %',r;end if;
 r:=public.reality_exact_standing_capability_inquiry_v1('authorize',v_scope||
  jsonb_build_object('stage','MODEL_INVESTIGATION','inquiry_lease_id',lease));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_STAGE_AUTHORIZED'
 then raise exception 'exact fresh worker cannot continue: %',r;end if;
 r:=public.reality_exact_standing_capability_inquiry_v1('authorize',v_scope||
  jsonb_build_object('stage','MODEL_INVESTIGATION','inquiry_lease_id',lease));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_HELD'
 then raise exception 'the same lease may admit a second model call: %',r;end if;
 rec:=v_scope||jsonb_build_object('p_owner_id',v_owner,'p_claim_id',v_note->>'claim_id',
  'p_inquiry_lease_id',lease,'p_capability_key','fixture-1','p_evidence_fingerprint',v_note->>'evidence_fingerprint',
  'p_inquiry_model_response_id','resp_fixture_exact','p_source_kind','HISTORICAL_SOURCE_REQUIRES_CURRENT_PROVIDER_READBACK',
  'p_question','Which current independent source can resolve this uncertainty?',
  'p_findings','The evidence by itself does not prove a current capability gap.',
  'p_next_evidence_action','Ask the assigned independent verifier to inspect matching current evidence.');
 r:=public.reality_exact_standing_capability_inquiry_v1('record',rec);
 receipt:=r->>'inquiry_receipt_sha256';
 if r->>'status' is distinct from 'OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED'
  or receipt is null or r->>'independent_current_gap_verified' is distinct from 'false'
 then raise exception 'exact durable inquiry receipt not established: %',r;end if;
 -- Simulate lost model acknowledgment on a different original: time alone
 -- cannot make a known admitted model call safe to repeat.
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',v_other||jsonb_build_object('worker_lease_id',worker_a));
 if r->>'status' is distinct from 'OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED'
 then raise exception 'a separate exact inquiry could not start: %',r;end if;
 r:=public.reality_exact_standing_capability_inquiry_v1('authorize',v_other||
  jsonb_build_object('worker_lease_id',worker_a,'inquiry_lease_id',r->>'inquiry_lease_id','stage','MODEL_INVESTIGATION'));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_STAGE_AUTHORIZED'
 then raise exception 'separate model claim fixture failed: %',r;end if;
 update reality_internal.owner_capability_employee_schedule_v1
 set inquiry_claimed_at=clock_timestamp()-interval '11 minutes'
 where claim_id=(v_other->>'claim_id')::uuid;
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',v_other||jsonb_build_object('worker_lease_id',worker_b));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_HELD'
  or (select daily_reserved from reality_internal.owner_routine_delegations_v1 where owner_id=v_owner)<>2
 then raise exception 'expired uncertain model call replayed or consumed budget twice: %',r;end if;
 -- Revocation between an authorized model stage and record cannot create
 -- a terminal receipt, nor can it erase an unrelated completed receipt.
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',v_third||jsonb_build_object('worker_lease_id',worker_a));
 if r->>'status' is distinct from 'OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED'
 then raise exception 'revocation fixture could not claim its exact original: %',r;end if;
 lease:=(r->>'inquiry_lease_id')::uuid;
 r:=public.reality_exact_standing_capability_inquiry_v1('authorize',v_third||
  jsonb_build_object('worker_lease_id',worker_a,'inquiry_lease_id',lease,'stage','MODEL_INVESTIGATION'));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_STAGE_AUTHORIZED'
 then raise exception 'revocation fixture did not authorize the model stage: %',r;end if;
 perform public.reality_set_owner_routine_delegation_v1(v_owner,false);
 r:=public.reality_exact_standing_capability_inquiry_v1('record',rec||v_third||
  jsonb_build_object('worker_lease_id',worker_a,'p_claim_id',v_third->>'claim_id',
   'p_inquiry_lease_id',lease,'p_capability_key','fixture-3',
   'p_evidence_fingerprint',v_third->>'evidence_fingerprint'));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_HELD'
  or (select inquiry_receipt_sha256 from reality_internal.owner_capability_employee_schedule_v1
      where claim_id=(v_third->>'claim_id')::uuid) is not null
 then raise exception 'continued recording after revocation: %',r;end if;
 -- A freshly renewed grant has no authority over a still-pending old event.
 perform public.reality_set_owner_routine_delegation_v1(v_owner,true);
 r:=public.reality_exact_standing_capability_inquiry_v1('claim',v_fourth||jsonb_build_object('worker_lease_id',worker_b));
 if r->>'status' is distinct from 'EXACT_STANDING_INQUIRY_HELD'
  or (select phase from reality_internal.owner_capability_employee_schedule_v1 where claim_id=(v_fourth->>'claim_id')::uuid)
    is distinct from 'INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'
 then raise exception 'fresh grant revived an old original: %',r;end if;
 -- Simulate a lost successful record reply, recovered under a fresh delivery
 -- correlation and with no authority to perform more work.
 r:=public.reality_exact_standing_capability_inquiry_v1('readback',
  v_scope||jsonb_build_object('worker_lease_id',worker_a));
 if r->>'status' is distinct from 'OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED'
  or r->>'inquiry_receipt_sha256' is distinct from receipt
  or r->>'worker_lease_id' is distinct from worker_a::text
  or r->>'execution_authorized' is distinct from 'false'
 then raise exception 'a retried delivery did not observe the same original receipt: %',r;end if;
end $test$;
reset role;
\if :{?ppf_shared_transaction}
\else
rollback;
\endif
