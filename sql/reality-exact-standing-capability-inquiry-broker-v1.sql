-- Pin an existing owner-scoped standing inquiry in the same commit as its
-- current schedule row. This is not new authorization or a new queue.
alter table reality_internal.owner_capability_employee_schedule_v1
 add column if not exists exact_event_id uuid unique,
 add column if not exists exact_grant_activated_at timestamptz,
 add column if not exists exact_grant_expires_at timestamptz,
 add column if not exists exact_schedule_binding_sha256 text,
 add column if not exists exact_authority_receipt_sha256 text,
 add column if not exists exact_worker_lease_id uuid,
 add column if not exists exact_model_admitted_at timestamptz;

create or replace function reality_internal.pin_exact_scheduled_capability_inquiry_v1()
returns trigger language plpgsql security invoker set search_path to '' as $fn$
declare
 g reality_internal.owner_routine_delegations_v1%rowtype;
begin
 -- Do not relabel a historical or once-pinned schedule with a new grant.
 if old.phase <> 'CLAIMED_FOR_ROLE_TRIAGE' or
    new.phase <> 'INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF' or
    old.exact_event_id is not null or
    new.owner_id is distinct from old.owner_id or
    new.claim_id is distinct from old.claim_id or
    new.evidence_fingerprint is distinct from old.evidence_fingerprint
 then raise exception 'CAPABILITY_EXACT_SCHEDULE_TRANSITION_REQUIRED'; end if;
 select * into g from reality_internal.owner_routine_delegations_v1
 where owner_id=new.owner_id and enabled is true
  and scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  and activated_at<=old.claimed_at and expires_at>clock_timestamp()
 for update;
 if not found then raise exception 'CAPABILITY_EXACT_SCHEDULE_ORIGINAL_GRANT_REQUIRED';end if;
 new.exact_event_id:=gen_random_uuid();
 new.exact_grant_activated_at:=g.activated_at;
 new.exact_grant_expires_at:=g.expires_at;
 new.exact_schedule_binding_sha256:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(pg_catalog.jsonb_build_array(new.owner_id,new.claim_id,new.exact_event_id,
    new.capability_key,new.evidence_fingerprint,new.source_url,extract(epoch from new.planned_inquiry_at),
    new.assigned_function_id,new.reviewer_function_id,new.model_response_id)::text,'UTF8')),'hex');
 new.exact_authority_receipt_sha256:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(pg_catalog.jsonb_build_array(g.owner_id,g.scope,
    extract(epoch from g.activated_at),extract(epoch from g.expires_at),new.exact_schedule_binding_sha256)::text,'UTF8')),'hex');
 new.exact_worker_lease_id:=null;
 new.exact_model_admitted_at:=null;
 return new;
end $fn$;
revoke all on function reality_internal.pin_exact_scheduled_capability_inquiry_v1() from public,anon,authenticated;
grant execute on function reality_internal.pin_exact_scheduled_capability_inquiry_v1() to service_role;
drop trigger if exists pin_exact_scheduled_capability_inquiry_v1
 on reality_internal.owner_capability_employee_schedule_v1;
create trigger pin_exact_scheduled_capability_inquiry_v1
 before update of phase on reality_internal.owner_capability_employee_schedule_v1
 for each row when (old.phase='CLAIMED_FOR_ROLE_TRIAGE'
  and new.phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF')
 execute function reality_internal.pin_exact_scheduled_capability_inquiry_v1();

create or replace function public.reality_claim_next_scheduled_capability_inquiry_v1()
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
declare g reality_internal.owner_routine_delegations_v1%rowtype;
 t reality_internal.owner_capability_employee_schedule_v1%rowtype;
 feed jsonb;found_item jsonb;fp text;
begin
 if current_user<>'service_role'
 then raise exception 'SCHEDULED_CAPABILITY_INQUIRY_SERVICE_WORKER_REQUIRED';end if;
 for g in select * from reality_internal.owner_routine_delegations_v1
  where enabled=true and expires_at>clock_timestamp()
  and scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  and (case when daily_date=current_date then daily_reserved else 0 end)
   <max_daily_inquiries
  order by last_reserved_at nulls first,updated_at
  for update skip locked
 loop
  select * into t from reality_internal.owner_capability_employee_schedule_v1
  where owner_id=g.owner_id and exact_event_id is null
   and phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'
   and planned_inquiry_at<=clock_timestamp()
   and assigned_employee is not null and independent_reviewer is not null
   and assigned_employee<>independent_reviewer
   and model_response_id ~ '^resp_[A-Za-z0-9_-]{4,160}$'
   and source_url ~ '^https://'
  order by priority,planned_inquiry_at,claimed_at
  limit 1 for update skip locked;
  if not found then continue;end if;
  feed:=public.reality_read_owner_capability_gap_feed_v1(g.owner_id);
  if feed->>'status'<>'OWNER_GAP_INTAKE_RECONCILED' or
    feed->>'owner_id'<>g.owner_id::text or
    feed->>'ok'<>'true' or feed->>'read_only'<>'true' or
    feed->>'production_changed'<>'false'
  then raise exception 'SCHEDULED_CAPABILITY_CURRENT_FEED_PROOF_UNAVAILABLE';end if;
  select value into found_item from pg_catalog.jsonb_array_elements(feed->'items') value
  where value->>'key'=t.capability_key limit 1;
  if not found or found_item->>'executable_job'<>'false'
    or found_item->>'verified_missing_capability'<>'false'
    or found_item->>'installation_authorized'<>'false'
    or found_item->>'source_url'<>t.source_url
  then
   update reality_internal.owner_capability_employee_schedule_v1
   set phase='INQUIRY_BLOCKED_NEEDS_PROVIDER_PROOF',
    inquiry_block_reason='SOURCE_EPOCH_OR_CURRENT_PROOF_UNVERIFIED',
    inquiry_recorded_at=clock_timestamp()
   where claim_id=t.claim_id and exact_event_id is null;
   continue;
  end if;
  fp:=pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(found_item::text,'UTF8')),'hex');
  if fp<>t.evidence_fingerprint then
   update reality_internal.owner_capability_employee_schedule_v1
   set phase='INQUIRY_BLOCKED_NEEDS_PROVIDER_PROOF',
    inquiry_block_reason='SOURCE_EPOCH_OR_CURRENT_PROOF_UNVERIFIED',
    inquiry_recorded_at=clock_timestamp()
   where claim_id=t.claim_id and exact_event_id is null;
   continue;
  end if;
  update reality_internal.owner_capability_employee_schedule_v1
  set phase='INQUIRY_CLAIMED',inquiry_lease_id=gen_random_uuid(),
   inquiry_claimed_at=clock_timestamp()
  where claim_id=t.claim_id and exact_event_id is null
   and phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'
  returning * into t;
  if not found then continue;end if;
  update reality_internal.owner_routine_delegations_v1
  set daily_reserved=case when daily_date=current_date then daily_reserved+1 else 1 end,
   daily_date=current_date,last_reserved_at=clock_timestamp(),
   updated_at=clock_timestamp()
  where owner_id=g.owner_id;
  return pg_catalog.jsonb_build_object(
   'status','OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED',
   'owner_id',t.owner_id,'claim_id',t.claim_id,'inquiry_lease_id',t.inquiry_lease_id,
   'capability_key',t.capability_key,'evidence_fingerprint',t.evidence_fingerprint,
   'source_url',t.source_url,'source_last_seen_at',t.source_last_seen_at,
   'source_title',t.source_title,'source_kind',t.capability_kind,
   'assigned_employee',t.assigned_employee,
   'independent_reviewer',t.independent_reviewer,
   'investigation_scope',t.investigation_scope,
   'independent_test_requirement',t.independent_test_requirement,
   'source_observation',found_item,
   'scope',g.scope,'model_inquiry_authorized',true,
   'original_job_created',false,'verified_current_gap',false,
   'execution_authorized',false,'installation_authorized',false,
   'production_changed',false);
 end loop;
 return pg_catalog.jsonb_build_object(
  'status','NO_STANDING_SCHEDULED_CAPABILITY_INQUIRY_DUE',
  'model_inquiry_authorized',false,'original_job_created',false,
  'verified_current_gap',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
end $fn$;

create or replace function reality_internal.record_scheduled_capability_inquiry_shared_v1(
 p_owner_id uuid,p_claim_id uuid,p_inquiry_lease_id uuid,
 p_capability_key text,p_evidence_fingerprint text,
 p_inquiry_model_response_id text,p_source_kind text,
 p_source_proof_sha256 text,p_question text,
 p_findings text,p_next_evidence_action text,p_exact boolean)
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
declare t reality_internal.owner_capability_employee_schedule_v1%rowtype;
 proof jsonb;hash text;
begin
 if current_user<>'service_role' or p_owner_id is null or
  p_claim_id is null or p_inquiry_lease_id is null or
  p_capability_key is null or
  coalesce(p_evidence_fingerprint,'') !~ '^[a-f0-9]{64}$' or
  coalesce(p_inquiry_model_response_id,'') !~ '^resp_[A-Za-z0-9_-]{4,160}$' or
  coalesce(p_source_kind,'') not in ('GITHUB_ISSUE_INDEPENDENT_READBACK',
   'HISTORICAL_SOURCE_REQUIRES_CURRENT_PROVIDER_READBACK') or
  (p_source_proof_sha256 is not null and
   p_source_proof_sha256 !~ '^sha256:[a-f0-9]{64}$') or
  length(trim(coalesce(p_question,''))) not between 15 and 1000 or
  length(trim(coalesce(p_findings,''))) not between 30 and 1500 or
  length(trim(coalesce(p_next_evidence_action,''))) not between 30 and 1600
 then raise exception 'SCHEDULED_CAPABILITY_INQUIRY_EXACT_EVIDENCE_REQUIRED';end if;
 select * into t
 from reality_internal.owner_capability_employee_schedule_v1
 where owner_id=p_owner_id and claim_id=p_claim_id
  and capability_key=p_capability_key
  and evidence_fingerprint=p_evidence_fingerprint
  and inquiry_lease_id=p_inquiry_lease_id
  and phase='INQUIRY_CLAIMED'
  and (exact_event_id is not null)=p_exact
 for update;
 if not found then raise exception 'SCHEDULED_CAPABILITY_INQUIRY_LEASE_STALE';end if;
 if not exists(select 1 from reality_internal.owner_routine_delegations_v1 g
  where g.owner_id=p_owner_id and g.enabled=true
   and g.expires_at>clock_timestamp()
   and g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1')
 then raise exception 'SCHEDULED_CAPABILITY_OWNER_GRANT_REVOKED';end if;
 proof:=pg_catalog.jsonb_build_object(
  'owner_id',p_owner_id,'claim_id',p_claim_id,
  'inquiry_lease_id',p_inquiry_lease_id,'capability_key',p_capability_key,
  'source_fingerprint',p_evidence_fingerprint,
  'assigned_employee',t.assigned_employee,
  'independent_reviewer',t.independent_reviewer,
  'model_response_id',p_inquiry_model_response_id,
  'source_kind',p_source_kind,'source_proof_sha256',p_source_proof_sha256,
  'question',p_question,'findings',p_findings,
  'next_evidence_action',p_next_evidence_action,
  'independent_current_gap_verified',false,
  'original_job_created',false,'execution_authorized',false,
  'installation_authorized',false);
 hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(proof::text,'UTF8')),'hex');
 update reality_internal.owner_capability_employee_schedule_v1
 set phase='INQUIRY_RECORDED_NEEDS_INDEPENDENT_GAP_PROOF',
  inquiry_recorded_at=clock_timestamp(),
  inquiry_model_response_id=p_inquiry_model_response_id,
  inquiry_receipt_sha256=hash,
  inquiry_source_proof_sha256=p_source_proof_sha256,
  inquiry_source_kind=p_source_kind,
  inquiry_question=trim(p_question),
  inquiry_findings=trim(p_findings),
  inquiry_next_evidence_action=trim(p_next_evidence_action)
 where owner_id=p_owner_id and claim_id=p_claim_id
  and inquiry_lease_id=p_inquiry_lease_id and phase='INQUIRY_CLAIMED'
  and (exact_event_id is not null)=p_exact
 returning * into t;
 if not found then raise exception 'SCHEDULED_CAPABILITY_INQUIRY_REPLAY';end if;
 return pg_catalog.jsonb_build_object(
  'status','OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED',
  'owner_id',t.owner_id,'claim_id',t.claim_id,
  'capability_key',t.capability_key,
  'assigned_employee',t.assigned_employee,
  'independent_reviewer',t.independent_reviewer,
  'inquiry_receipt_sha256',t.inquiry_receipt_sha256,
  'inquiry_source_kind',t.inquiry_source_kind,
  'model_response_id',t.inquiry_model_response_id,
  'independent_current_gap_verified',false,
  'original_job_created',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
end $fn$;
create or replace function public.reality_block_scheduled_capability_inquiry_v1(
 p_owner_id uuid,p_claim_id uuid,p_inquiry_lease_id uuid,
 p_reason text)
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
begin
 if current_user<>'service_role' or p_owner_id is null or
  p_claim_id is null or p_inquiry_lease_id is null or
  p_reason not in ('SOURCE_PROVIDER_UNAVAILABLE',
   'MODEL_OR_REVIEW_PROOF_UNAVAILABLE','SIGNED_WORKER_INQUIRY_TIMED_OUT')
 then raise exception 'CAPABILITY_INQUIRY_FAILURE_OWNER_SCOPE_REQUIRED';end if;
 update reality_internal.owner_capability_employee_schedule_v1
 set phase='INQUIRY_BLOCKED_NEEDS_PROVIDER_PROOF',
  inquiry_block_reason=p_reason,
  inquiry_recorded_at=clock_timestamp()
 where owner_id=p_owner_id and claim_id=p_claim_id
  and inquiry_lease_id=p_inquiry_lease_id and exact_event_id is null
  and phase='INQUIRY_CLAIMED';
 return pg_catalog.jsonb_build_object(
  'status','OWNER_SCHEDULED_CAPABILITY_INQUIRY_BLOCKED',
  'original_job_created',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
end $fn$;

-- Legacy receipts remain supported for rows never carried by this exact path.
create or replace function public.reality_record_scheduled_capability_inquiry_v1(
 p_owner_id uuid,p_claim_id uuid,p_inquiry_lease_id uuid,
 p_capability_key text,p_evidence_fingerprint text,
 p_inquiry_model_response_id text,p_source_kind text,
 p_source_proof_sha256 text,p_question text,
 p_findings text,p_next_evidence_action text)
returns jsonb language sql security invoker set search_path to '' as $fn$
 select reality_internal.record_scheduled_capability_inquiry_shared_v1(
  p_owner_id,p_claim_id,p_inquiry_lease_id,p_capability_key,p_evidence_fingerprint,
  p_inquiry_model_response_id,p_source_kind,p_source_proof_sha256,
  p_question,p_findings,p_next_evidence_action,false);
$fn$;

revoke all on function reality_internal.record_scheduled_capability_inquiry_shared_v1(
 uuid,uuid,uuid,text,text,text,text,text,text,text,text,boolean) from public,anon,authenticated;
grant execute on function reality_internal.record_scheduled_capability_inquiry_shared_v1(
 uuid,uuid,uuid,text,text,text,text,text,text,text,text,boolean) to service_role;

-- A previously accepted business delivery can be a retry anchor for one
-- explicitly named staged intent. It supplies no schedule/model authority.
ALTER TABLE reality_internal.owner_capability_employee_schedule_v1
 ADD COLUMN IF NOT EXISTS standing_parent_event_id uuid,
 ADD COLUMN IF NOT EXISTS standing_parent_receipt_sha256 text,
 ADD COLUMN IF NOT EXISTS standing_parent_scope_revision text,
 ADD COLUMN IF NOT EXISTS standing_parent_source_ref text,
 ADD COLUMN IF NOT EXISTS standing_parent_triage_reserved_at timestamptz;
CREATE UNIQUE INDEX IF NOT EXISTS standing_schedule_one_per_parent_v1
 ON reality_internal.owner_capability_employee_schedule_v1(standing_parent_event_id)
 WHERE standing_parent_event_id IS NOT NULL;

-- Read-only helper, grants no authority. Do not require a source schema to
-- load the independent broker fixture; relation resolution occurs on use.
CREATE OR REPLACE FUNCTION reality_internal.lock_exact_standing_parent_source_v1(p_parent jsonb)
RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $scope$
DECLARE v_revision text;
BEGIN
 SELECT s.scope_revision INTO v_revision
 FROM reality_internal.external_observation_source_scope_v1 s
 JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=s.event_id
 WHERE s.event_id=(p_parent->>'event_id')::uuid AND s.owner_id=(p_parent->>'owner_id')::uuid
  AND s.owner_id=e.owner_id AND s.source_system=e.source_provider
  AND s.source_system NOT IN ('google-calendar','reality-release')
  AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp()
  AND s.source_ref=p_parent->>'source_ref' AND s.source_ref=e.source_ref
  AND s.evidence_receipt_sha256=p_parent->>'evidence_receipt_sha256'
  AND s.evidence_receipt_sha256=e.evidence_receipt_sha256
  AND s.business_delivery_capability_sha256 IS NOT NULL
 FOR SHARE OF s;
 RETURN v_revision;
END $scope$;
REVOKE ALL ON FUNCTION reality_internal.lock_exact_standing_parent_source_v1(jsonb)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.lock_exact_standing_parent_source_v1(jsonb) TO service_role;

create or replace function public.reality_prepare_exact_standing_capability_inquiry_v1(
 p_owner_id uuid,p_claim_id uuid,p_evidence_fingerprint text)
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
declare t reality_internal.owner_capability_employee_schedule_v1%rowtype;
begin
 if current_user<>'service_role' then
  raise exception 'EXACT_STANDING_INQUIRY_SERVICE_REQUIRED';
 end if;
 select s.* into t from reality_internal.owner_capability_employee_schedule_v1 s
 join reality_internal.owner_routine_delegations_v1 g on g.owner_id=s.owner_id
 where s.owner_id=p_owner_id and s.claim_id=p_claim_id
  and s.evidence_fingerprint=p_evidence_fingerprint
  and s.exact_event_id is not null
  and s.phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'
  and g.enabled and g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  and g.activated_at=s.exact_grant_activated_at and g.expires_at=s.exact_grant_expires_at
  and g.expires_at>clock_timestamp();
 if not found
  or (t.standing_parent_event_id is not null and
      reality_internal.check_exact_standing_parent_claim_v1(pg_catalog.jsonb_build_object(
    'owner_id',t.owner_id,'event_id',t.standing_parent_event_id,
    'source_ref',t.standing_parent_source_ref,'evidence_receipt_sha256',t.standing_parent_receipt_sha256),
    t.claim_id,t.evidence_fingerprint,t.standing_parent_triage_reserved_at IS NOT NULL)
       is distinct from t.standing_parent_scope_revision) then
  return pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_HELD',
   'execution_authorized',false,'installation_authorized',false,'production_changed',false);
 end if;
 return pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_DELIVERY_READY',
  'owner_id',t.owner_id,'event_id',t.exact_event_id,'claim_id',t.claim_id,
  'schedule_binding_sha256',t.exact_schedule_binding_sha256,
  'authority_receipt_sha256',t.exact_authority_receipt_sha256,
  'evidence_fingerprint',t.evidence_fingerprint,
  'verified_current_gap',false,'original_job_created',false,
  'execution_authorized',false,'installation_authorized',false,'production_changed',false);
end $fn$;

create or replace function reality_internal.reconcile_stalled_scheduled_capability_inquiries_v1()
returns text language plpgsql security invoker set search_path to '' as $fn$
declare n integer;
begin
 update reality_internal.owner_capability_employee_schedule_v1
 set phase='INQUIRY_BLOCKED_NEEDS_PROVIDER_PROOF',
  inquiry_block_reason='SIGNED_WORKER_INQUIRY_TIMED_OUT',
  inquiry_recorded_at=clock_timestamp()
 where phase='INQUIRY_CLAIMED' and exact_event_id is null
 and inquiry_claimed_at<clock_timestamp()-interval '10 minutes';
 get diagnostics n=row_count;
 return 'SCHEDULED_CAPABILITY_INQUIRY_STALE_CLAIMS_FENCED_'||n;
end $fn$;

create or replace function public.reality_exact_standing_capability_inquiry_v1(
 p_operation text,p_payload jsonb)
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
declare
 t reality_internal.owner_capability_employee_schedule_v1%rowtype;
 g reality_internal.owner_routine_delegations_v1%rowtype;
 v_owner uuid; v_claim uuid; v_event uuid; v_worker uuid;
 v_fingerprint text; v_schedule text; v_authority text; v_stage text;
 v_binding jsonb; v_held jsonb; v_result jsonb; v_feed jsonb; v_item jsonb;
 v_reclaim boolean:=false;
 v_parent_revision text;
 v_scope text:='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1';
 v_uuid text:='^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$';
 v_sha text:='^sha256:[a-f0-9]{64}$';
begin
 if current_user<>'service_role' then
  raise exception 'EXACT_STANDING_INQUIRY_SERVICE_REQUIRED';
 end if;
 if pg_catalog.jsonb_typeof(p_payload) is distinct from 'object'
  or coalesce(p_operation,'') not in ('readback','claim','authorize','record')
  or coalesce(p_payload->>'owner_id','') !~ v_uuid
  or coalesce(p_payload->>'claim_id','') !~ v_uuid
  or coalesce(p_payload->>'event_id','') !~ v_uuid
  or coalesce(p_payload->>'worker_lease_id','') !~ v_uuid
  or coalesce(p_payload->>'evidence_fingerprint','') !~ '^[a-f0-9]{64}$'
  or coalesce(p_payload->>'schedule_binding_sha256','') !~ v_sha
  or coalesce(p_payload->>'authority_receipt_sha256','') !~ v_sha
 then raise exception 'EXACT_STANDING_INQUIRY_BINDING_REQUIRED'; end if;
 v_owner:=(p_payload->>'owner_id')::uuid;
 v_claim:=(p_payload->>'claim_id')::uuid;
 v_event:=(p_payload->>'event_id')::uuid;
 v_worker:=(p_payload->>'worker_lease_id')::uuid;
 v_fingerprint:=p_payload->>'evidence_fingerprint';
 v_schedule:=p_payload->>'schedule_binding_sha256';
 v_authority:=p_payload->>'authority_receipt_sha256';
 v_binding:=pg_catalog.jsonb_build_object('owner_id',v_owner,'claim_id',v_claim,
  'event_id',v_event,'worker_lease_id',v_worker,
  'schedule_binding_sha256',v_schedule,'authority_receipt_sha256',v_authority,
  'evidence_fingerprint',v_fingerprint,'verified_current_gap',false,
  'original_job_created',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
 v_held:=v_binding||pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_HELD',
  'model_inquiry_authorized',false);
 -- Completed history is read-only. No grant renewal is needed to obtain the
 -- exact historical hash, and a new transport attempt is not a new work lease.
 if p_operation='readback' then
  select * into t from reality_internal.owner_capability_employee_schedule_v1
  where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
   and evidence_fingerprint=v_fingerprint and exact_schedule_binding_sha256=v_schedule
   and exact_authority_receipt_sha256=v_authority;
  if not found then return v_held;end if;
  if t.phase='INQUIRY_RECORDED_NEEDS_INDEPENDENT_GAP_PROOF'
   and t.inquiry_receipt_sha256 ~ v_sha then
   return v_binding||pg_catalog.jsonb_build_object(
    'status','OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED',
    'inquiry_receipt_sha256',t.inquiry_receipt_sha256,'independent_current_gap_verified',false);
  end if;
  return v_held||pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_RECEIPT_NOT_FOUND');
 end if;

 -- Preserve completed history, but check original source authority before every live step.
 select * into t from reality_internal.owner_capability_employee_schedule_v1
 where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
  and evidence_fingerprint=v_fingerprint and exact_schedule_binding_sha256=v_schedule
  and exact_authority_receipt_sha256=v_authority;
 if not found then return v_held;end if;
 if t.standing_parent_event_id is not null then
  v_parent_revision:=reality_internal.check_exact_standing_parent_claim_v1(pg_catalog.jsonb_build_object(
    'owner_id',v_owner,'event_id',t.standing_parent_event_id,
    'source_ref',t.standing_parent_source_ref,'evidence_receipt_sha256',t.standing_parent_receipt_sha256),
    t.claim_id,t.evidence_fingerprint,t.standing_parent_triage_reserved_at IS NOT NULL);
  if v_parent_revision is distinct from t.standing_parent_scope_revision then return v_held;end if;
 end if;
 -- Reserve and inspect exactly one owner/row. Hold the current grant lock
 -- through claim or final write so a concurrent revoke must serialize.
 select * into g from reality_internal.owner_routine_delegations_v1
 where owner_id=v_owner and enabled and scope=v_scope
  and expires_at>clock_timestamp() for update;
 if not found then return v_held;end if;
 select * into t from reality_internal.owner_capability_employee_schedule_v1
 where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
  and evidence_fingerprint=v_fingerprint and exact_schedule_binding_sha256=v_schedule
  and exact_authority_receipt_sha256=v_authority
  and exact_grant_activated_at=g.activated_at and exact_grant_expires_at=g.expires_at
 for update;
 if not found or g.expires_at<=clock_timestamp()
  or (t.standing_parent_event_id is not null and
      v_parent_revision is distinct from t.standing_parent_scope_revision)
 then return v_held;end if;
 if p_operation='claim' then
  if t.phase='INQUIRY_CLAIMED' and
     t.inquiry_claimed_at>clock_timestamp()-interval '10 minutes' then
   return v_held||pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_BUSY');
  end if;
  -- Resume only a claim interrupted before a model attempt was admitted.
  -- Once admitted, an ambiguous external model result must never be replayed.
  v_reclaim:=t.phase='INQUIRY_CLAIMED' and t.inquiry_claimed_at is not null
   and t.inquiry_claimed_at<=clock_timestamp()-interval '10 minutes'
   and t.exact_model_admitted_at is null;
  if not v_reclaim and (t.phase<>'INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'
   or t.exact_worker_lease_id is not null or t.planned_inquiry_at>clock_timestamp()
   or (case when g.daily_date=current_date then g.daily_reserved else 0 end)>=g.max_daily_inquiries)
  then return v_held;end if;
 else
  if t.phase<>'INQUIRY_CLAIMED' or t.exact_worker_lease_id is distinct from v_worker
   or t.inquiry_lease_id is null or t.inquiry_claimed_at is null
   or t.inquiry_claimed_at<=clock_timestamp()-interval '10 minutes'
  then return v_held;end if;
  if p_operation='authorize' then
   v_stage:=p_payload->>'stage';
   if coalesce(v_stage,'') not in ('SOURCE_READBACK','CUSTOMER_MISSION_READ','CONTINUITY_READ','MODEL_INVESTIGATION','RECORD')
    or p_payload->>'inquiry_lease_id' is distinct from t.inquiry_lease_id::text
   then return v_held;end if;
  elsif p_payload->>'p_owner_id' is distinct from v_owner::text
   or p_payload->>'p_claim_id' is distinct from v_claim::text
   or p_payload->>'p_inquiry_lease_id' is distinct from t.inquiry_lease_id::text
   or p_payload->>'p_capability_key' is distinct from t.capability_key
   or p_payload->>'p_evidence_fingerprint' is distinct from v_fingerprint
  then return v_held;end if;
 end if;
 
 -- Check present source validity, never infer current authorization from a
 -- historical digest or a matching signed transport notice alone.
 v_feed:=public.reality_read_owner_capability_gap_feed_v1(v_owner);
 if v_feed->>'status' is distinct from 'OWNER_GAP_INTAKE_RECONCILED'
  or v_feed->>'owner_id' is distinct from v_owner::text
  or v_feed->>'ok' is distinct from 'true' or v_feed->>'read_only' is distinct from 'true'
  or v_feed->>'production_changed' is distinct from 'false'
  or pg_catalog.jsonb_typeof(v_feed->'items') is distinct from 'array'
 then return v_held;end if;
 select value into v_item from pg_catalog.jsonb_array_elements(v_feed->'items') value
 where value->>'key'=t.capability_key
  and value->>'source_url'=t.source_url
  and value->>'executable_job'='false' and value->>'verified_missing_capability'='false'
  and value->>'installation_authorized'='false'
  and pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(value::text,'UTF8')),'hex')=v_fingerprint
 limit 1;
 if not found or g.expires_at<=clock_timestamp() then return v_held;end if;
 if p_operation<>'claim' and t.inquiry_claimed_at<=clock_timestamp()-interval '10 minutes'
 then return v_held;end if;

 if p_operation='authorize' then
  if v_stage='MODEL_INVESTIGATION' then
   update reality_internal.owner_capability_employee_schedule_v1
   set exact_model_admitted_at=clock_timestamp()
   where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
    and exact_worker_lease_id=v_worker and inquiry_lease_id=t.inquiry_lease_id
    and exact_model_admitted_at is null;
   if not found then return v_held;end if;
  elsif v_stage='RECORD' and t.exact_model_admitted_at is null then
   return v_held;
  end if;
  return v_binding||pg_catalog.jsonb_build_object('status','EXACT_STANDING_INQUIRY_STAGE_AUTHORIZED',
   'stage',v_stage,'inquiry_lease_id',t.inquiry_lease_id,'model_inquiry_authorized',true);
 end if;
 if p_operation='record' then
  if t.exact_model_admitted_at is null then return v_held;end if;
  v_result:=reality_internal.record_scheduled_capability_inquiry_shared_v1(
   v_owner,v_claim,t.inquiry_lease_id,t.capability_key,v_fingerprint,
   p_payload->>'p_inquiry_model_response_id',p_payload->>'p_source_kind',
   p_payload->>'p_source_proof_sha256',p_payload->>'p_question',
   p_payload->>'p_findings',p_payload->>'p_next_evidence_action',true);
  return v_result||v_binding;
 end if;

 update reality_internal.owner_capability_employee_schedule_v1
 set phase='INQUIRY_CLAIMED',exact_worker_lease_id=v_worker,
  inquiry_lease_id=gen_random_uuid(),inquiry_claimed_at=clock_timestamp()
 where owner_id=v_owner and claim_id=v_claim and exact_event_id=v_event
  and ((not v_reclaim and phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF')
   or (v_reclaim and phase='INQUIRY_CLAIMED' and exact_model_admitted_at is null))
 returning * into t;
 if not found then return v_held;end if;
 if not v_reclaim then
 update reality_internal.owner_routine_delegations_v1
 set daily_reserved=case when daily_date=current_date then daily_reserved+1 else 1 end,
  daily_date=current_date,last_reserved_at=clock_timestamp(),updated_at=clock_timestamp()
 where owner_id=v_owner;
 end if;
 return v_binding||pg_catalog.jsonb_build_object(
  'status','OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED','inquiry_lease_id',t.inquiry_lease_id,
  'capability_key',t.capability_key,'source_url',t.source_url,'source_last_seen_at',t.source_last_seen_at,
  'source_title',t.source_title,'source_kind',t.capability_kind,'assigned_employee',t.assigned_employee,
  'independent_reviewer',t.independent_reviewer,'investigation_scope',t.investigation_scope,
  'independent_test_requirement',t.independent_test_requirement,'source_observation',v_item,
  'scope',g.scope,'model_inquiry_authorized',true);
end $fn$;

revoke all on function public.reality_prepare_exact_standing_capability_inquiry_v1(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.reality_prepare_exact_standing_capability_inquiry_v1(uuid,uuid,text) to service_role;
revoke all on function public.reality_exact_standing_capability_inquiry_v1(text,jsonb) from public,anon,authenticated;
grant execute on function public.reality_exact_standing_capability_inquiry_v1(text,jsonb) to service_role;

-- In the exact producer path, the already-authenticated queue callback owns
-- the eligible schedule transition. Store the proposal privately first. It
-- is not an eligible schedule and does not grant authority or reserve budget.
alter table reality_internal.owner_capability_employee_schedule_v1
 add column if not exists exact_schedule_intent_id uuid unique,
 add column if not exists exact_schedule_intent_epoch timestamptz,
 add column if not exists exact_schedule_intent_expires_at timestamptz,
 add column if not exists exact_schedule_proposal jsonb;

create or replace function public.reality_exact_standing_schedule_intent_v1(
 p_operation text,p_request jsonb)
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
declare
 t reality_internal.owner_capability_employee_schedule_v1%rowtype;
 g reality_internal.owner_routine_delegations_v1%rowtype;
 v_owner uuid; v_claim uuid; v_intent uuid; v_fp text; v_record jsonb; v_result jsonb;
 v_uuid text:='^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$';
 v_status text; v_parent_scope jsonb; v_evidence jsonb; v_bound_parent jsonb;
 v_held jsonb:=pg_catalog.jsonb_build_object('status','EXACT_STANDING_SCHEDULE_INTENT_HELD',
  'verified_current_gap',false,'original_job_created',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
begin
 if current_user<>'service_role' then raise exception 'EXACT_STANDING_INQUIRY_SERVICE_REQUIRED';end if;
 IF p_operation='reserve_parent' THEN
  v_result:=jsonb_build_object('status','NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE',
    'model_triage_authorized',false,'new_original_jobs_created',0,'execution_authorized',false,
    'installation_authorized',false,'production_changed',false);
  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
   OR octet_length(p_request::text)>4096
   OR p_request->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
   OR (p_request - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','scope_revision'])<>'{}'::jsonb
   OR coalesce(p_request->>'owner_id','') !~ v_uuid OR coalesce(p_request->>'event_id','') !~ v_uuid
   OR coalesce(p_request->>'scope_revision','') !~ '^sha256:[a-f0-9]{64}$'
  THEN RETURN v_result;END IF;
  v_parent_scope:=reality_internal.exact_standing_parent_claim_pin_v1(p_request);
  IF v_parent_scope->>'scope_revision' IS DISTINCT FROM p_request->>'scope_revision'
   OR v_parent_scope->>'claim_id' IS NULL OR v_parent_scope->>'evidence_fingerprint' IS NULL
  THEN RETURN v_result;END IF;
  v_owner:=(p_request->>'owner_id')::uuid;
  v_claim:=(v_parent_scope->>'claim_id')::uuid;
  v_fp:=v_parent_scope->>'evidence_fingerprint';
  SELECT * INTO g FROM reality_internal.owner_routine_delegations_v1
   WHERE owner_id=v_owner AND enabled AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND expires_at>clock_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RETURN v_result;END IF;
  IF (CASE WHEN g.daily_date=current_date THEN g.daily_reserved ELSE 0 END)>=g.max_daily_inquiries THEN RETURN v_result;END IF;
  v_record:=public.reality_read_owner_capability_gap_feed_v1(v_owner);
  IF v_record->>'status' IS DISTINCT FROM 'OWNER_GAP_INTAKE_RECONCILED'
   OR v_record->>'ok' IS DISTINCT FROM 'true' OR v_record->>'read_only' IS DISTINCT FROM 'true'
   OR v_record->>'owner_id' IS DISTINCT FROM v_owner::text
   OR v_record->>'production_changed' IS DISTINCT FROM 'false'
   OR jsonb_typeof(v_record->'items') IS DISTINCT FROM 'array'
  THEN RETURN v_result; END IF;
  IF jsonb_array_length(v_record->'items')>20 THEN RETURN v_result; END IF;
  SELECT item INTO v_evidence FROM jsonb_array_elements(v_record->'items') item
   WHERE length(item->>'key') BETWEEN 3 AND 180 AND length(item->>'title') BETWEEN 8 AND 240
    AND item->>'source_url' ~ '^https://'
    AND item->>'kind' IN ('RESEARCH_OPPORTUNITY','INDEPENDENTLY_TESTED_CANDIDATE','FROZEN_UNBOUND_SOURCE','VERIFIED_SOURCE_CANDIDATE')
    AND item->>'verified_missing_capability'='false' AND item->>'executable_job'='false'
    AND item->>'installation_authorized'='false'
    AND encode(sha256(convert_to(item::text,'UTF8')),'hex')=v_fp LIMIT 1;
  IF NOT FOUND OR g.expires_at<=clock_timestamp() THEN RETURN v_result;END IF;
  BEGIN
   INSERT INTO reality_internal.owner_capability_employee_schedule_v1(
     owner_id,claim_id,capability_key,evidence_fingerprint,source_title,source_url,
     source_last_seen_at,priority,capability_kind,standing_parent_event_id,
     standing_parent_receipt_sha256,standing_parent_source_ref,standing_parent_scope_revision,standing_parent_triage_reserved_at)
   VALUES(v_owner,v_claim,v_evidence->>'key',v_fp,v_evidence->>'title',v_evidence->>'source_url',
    CASE WHEN (v_evidence->>'last_seen_at') ~ '^20[0-9]{2}-'
      THEN (v_evidence->>'last_seen_at')::timestamptz ELSE NULL END,
    CASE WHEN (v_evidence->>'priority') ~ '^[0-9]{1,2}$'
      THEN least((v_evidence->>'priority')::integer,10) ELSE 9 END,
    v_evidence->>'kind',(p_request->>'event_id')::uuid,p_request->>'evidence_receipt_sha256',
    p_request->>'source_ref',v_parent_scope->>'scope_revision',clock_timestamp())
   RETURNING * INTO t;
   UPDATE reality_internal.owner_routine_delegations_v1
   SET daily_reserved=CASE WHEN daily_date=current_date THEN daily_reserved+1 ELSE 1 END,
     daily_date=current_date,last_reserved_at=clock_timestamp(),updated_at=clock_timestamp()
   WHERE owner_id=v_owner;
  EXCEPTION WHEN unique_violation THEN RETURN v_result; END;
  RETURN v_result||jsonb_build_object('status','STANDING_CAPABILITY_ROLE_TRIAGE_CLAIMED',
   'owner_id',v_owner,'claim_id',v_claim,'evidence_fingerprint',v_fp,'capability_key',t.capability_key,
   'source_title',t.source_title,'source_url',t.source_url,'source_last_seen_at',t.source_last_seen_at,
   'capability_kind',t.capability_kind,'priority',t.priority,'source_observation',v_evidence,
   'scope',g.scope,'model_triage_authorized',true);
 END IF;

 IF p_operation='stage_bound' THEN
  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
   OR pg_catalog.octet_length(p_request::text)>12000
   OR p_request->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
   OR (p_request - ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256','proposal'])<>'{}'::jsonb
   OR coalesce(p_request->>'owner_id','') !~ v_uuid OR coalesce(p_request->>'event_id','') !~ v_uuid
  THEN RETURN v_held;END IF;
  v_parent_scope:=reality_internal.exact_standing_parent_claim_pin_v1(p_request);
  v_status:=v_parent_scope->>'scope_revision';
  IF v_status IS NULL THEN RETURN v_held;END IF;
  v_record:=p_request->'proposal';
  IF v_parent_scope->>'claim_id' IS NOT NULL AND (
   v_record->>'p_claim_id' IS DISTINCT FROM v_parent_scope->>'claim_id'
   OR v_record->>'p_evidence_fingerprint' IS DISTINCT FROM v_parent_scope->>'evidence_fingerprint'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_capability_employee_schedule_v1
      WHERE owner_id=(p_request->>'owner_id')::uuid AND claim_id=(v_parent_scope->>'claim_id')::uuid
       AND standing_parent_event_id=(p_request->>'event_id')::uuid
       AND standing_parent_triage_reserved_at IS NOT NULL))
  THEN RETURN v_held;END IF;
  BEGIN
   v_result:=public.reality_exact_standing_schedule_intent_v1('stage',jsonb_build_object(
    'owner_id',p_request->>'owner_id','claim_id',v_record->>'p_claim_id',
    'evidence_fingerprint',v_record->>'p_evidence_fingerprint','proposal',v_record,
    'bound_parent',p_request-'proposal'));
   IF v_result->>'status' IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_INTENT_STAGED' THEN RETURN v_held;END IF;
   UPDATE reality_internal.owner_capability_employee_schedule_v1
   SET standing_parent_event_id=(p_request->>'event_id')::uuid,
     standing_parent_receipt_sha256=p_request->>'evidence_receipt_sha256',
     standing_parent_scope_revision=v_status,standing_parent_source_ref=p_request->>'source_ref'
   WHERE owner_id=(v_result->>'owner_id')::uuid AND claim_id=(v_result->>'claim_id')::uuid
    AND exact_schedule_intent_id=(v_result->>'intent_id')::uuid
    AND ((phase='CLAIMED_FOR_ROLE_TRIAGE' AND standing_parent_event_id IS NULL)
      OR (standing_parent_event_id=(p_request->>'event_id')::uuid
       AND standing_parent_receipt_sha256=p_request->>'evidence_receipt_sha256'
       AND standing_parent_scope_revision=v_status
       AND standing_parent_source_ref=p_request->>'source_ref'));
   IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_STANDING_PARENT_SCOPE_MISMATCH';END IF;
  EXCEPTION WHEN unique_violation THEN RETURN v_held;
   WHEN raise_exception THEN
    IF SQLERRM='EXACT_STANDING_PARENT_SCOPE_MISMATCH' THEN RETURN v_held;END IF;
    RAISE;
  END;
  RETURN v_result||jsonb_build_object('status','EXACT_STANDING_SCHEDULE_PARENT_BOUND',
    'parent_event_id',p_request->>'event_id','parent_evidence_receipt_sha256',p_request->>'evidence_receipt_sha256');
 END IF;
 if pg_catalog.jsonb_typeof(p_request) is distinct from 'object'
  or pg_catalog.octet_length(p_request::text)>12000
  or coalesce(p_operation,'') not in ('stage','commit')
  or coalesce(p_request->>'owner_id','') !~ v_uuid
  or coalesce(p_request->>'claim_id','') !~ v_uuid
  or coalesce(p_request->>'evidence_fingerprint','') !~ '^[a-f0-9]{64}$'
 then return v_held;end if;
 v_owner:=(p_request->>'owner_id')::uuid;
 v_claim:=(p_request->>'claim_id')::uuid;
 v_fp:=p_request->>'evidence_fingerprint';
 IF p_operation='stage' AND p_request?'bound_parent' THEN
  v_bound_parent:=p_request->'bound_parent';
  IF jsonb_typeof(v_bound_parent) IS DISTINCT FROM 'object'
   OR v_bound_parent->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
   OR v_bound_parent->>'owner_id' IS DISTINCT FROM v_owner::text
   OR coalesce(v_bound_parent->>'event_id','') !~ v_uuid
   OR (v_bound_parent-ARRAY['kind','owner_id','event_id','source_ref','evidence_receipt_sha256'])<>'{}'::jsonb
  THEN RETURN v_held; END IF;
  v_parent_scope:=reality_internal.exact_standing_parent_claim_pin_v1(v_bound_parent);
  IF v_parent_scope->>'scope_revision' IS NULL THEN RETURN v_held; END IF;
 END IF;
 IF p_operation='commit' THEN
  -- Locate the associated source without locking the schedule first.
  SELECT * INTO t FROM reality_internal.owner_capability_employee_schedule_v1
  WHERE owner_id=v_owner AND claim_id=v_claim AND evidence_fingerprint=v_fp;
  IF FOUND AND t.standing_parent_event_id IS NOT NULL THEN
   v_status:=reality_internal.check_exact_standing_parent_claim_v1(pg_catalog.jsonb_build_object(
    'owner_id',v_owner,'event_id',t.standing_parent_event_id,
    'source_ref',t.standing_parent_source_ref,'evidence_receipt_sha256',t.standing_parent_receipt_sha256),
    t.claim_id,t.evidence_fingerprint,t.standing_parent_triage_reserved_at IS NOT NULL);
   IF v_status IS DISTINCT FROM t.standing_parent_scope_revision THEN RETURN v_held;END IF;
  END IF;
 END IF;
 select * into g from reality_internal.owner_routine_delegations_v1
  where owner_id=v_owner and enabled and scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
   and expires_at>clock_timestamp() for update;
 if not found then return v_held;end if;
 select * into t from reality_internal.owner_capability_employee_schedule_v1
  where owner_id=v_owner and claim_id=v_claim and evidence_fingerprint=v_fp for update;
 if not found or g.activated_at>t.claimed_at or g.expires_at<=clock_timestamp()
  or (p_operation='commit' and t.standing_parent_event_id is not null
      and v_status is distinct from t.standing_parent_scope_revision)
 then return v_held;end if;
 if t.exact_schedule_intent_id is not null and
  (t.exact_schedule_intent_epoch is distinct from g.activated_at or
   t.exact_schedule_intent_expires_at is distinct from g.expires_at)
 then return v_held;end if;
 if p_operation='stage' then
  IF t.standing_parent_triage_reserved_at IS NOT NULL AND (
   v_parent_scope->>'scope_revision' IS DISTINCT FROM t.standing_parent_scope_revision
   OR v_parent_scope->>'claim_id' IS DISTINCT FROM t.claim_id::text
   OR v_parent_scope->>'evidence_fingerprint' IS DISTINCT FROM t.evidence_fingerprint
   OR v_bound_parent->>'event_id' IS DISTINCT FROM t.standing_parent_event_id::text
   OR v_bound_parent->>'evidence_receipt_sha256' IS DISTINCT FROM t.standing_parent_receipt_sha256
   OR v_bound_parent->>'source_ref' IS DISTINCT FROM t.standing_parent_source_ref)
  THEN RETURN v_held; END IF;
  v_record:=p_request->'proposal';
  if pg_catalog.jsonb_typeof(v_record) is distinct from 'object'
   or v_record->>'p_owner_id' is distinct from v_owner::text
   or v_record->>'p_claim_id' is distinct from v_claim::text
   or v_record->>'p_evidence_fingerprint' is distinct from v_fp
   or (select count(*) from pg_catalog.jsonb_object_keys(v_record))<>14
   or not (v_record ?& array['p_owner_id','p_claim_id','p_evidence_fingerprint','p_function_id','p_employee',
    'p_reviewer_function_id','p_reviewer','p_rationale','p_scope','p_test_requirement','p_limitations',
    'p_estimate_low','p_estimate_high','p_model_response_id'])
   or coalesce(v_record->>'p_model_response_id','') !~ '^resp_[A-Za-z0-9_-]{4,160}$'
   or coalesce(v_record->>'p_estimate_low','') !~ '^[0-9]{1,4}$'
   or coalesce(v_record->>'p_estimate_high','') !~ '^[0-9]{1,4}$'
  then return v_held;end if;
  if t.exact_schedule_intent_id is null then
   if t.phase<>'CLAIMED_FOR_ROLE_TRIAGE' or t.exact_event_id is not null then return v_held;end if;
   update reality_internal.owner_capability_employee_schedule_v1
   set exact_schedule_intent_id=gen_random_uuid(),exact_schedule_intent_epoch=g.activated_at,
    exact_schedule_intent_expires_at=g.expires_at,exact_schedule_proposal=v_record
   where owner_id=v_owner and claim_id=v_claim returning * into t;
  elsif t.exact_schedule_proposal is distinct from v_record then return v_held;
  end if;
  v_status:='EXACT_STANDING_SCHEDULE_INTENT_STAGED';
 else
  if coalesce(p_request->>'intent_id','') !~ v_uuid then return v_held;end if;
  v_intent:=(p_request->>'intent_id')::uuid;
  if t.exact_schedule_intent_id is distinct from v_intent then return v_held;end if;
  if t.phase='CLAIMED_FOR_ROLE_TRIAGE' then
   v_record:=t.exact_schedule_proposal;
   begin
   v_result:=public.reality_record_owner_capability_role_schedule_v1(v_owner,v_claim,v_fp,
    v_record->>'p_function_id',v_record->>'p_employee',v_record->>'p_reviewer_function_id',
    v_record->>'p_reviewer',v_record->>'p_rationale',v_record->>'p_scope',
    v_record->>'p_test_requirement',v_record->>'p_limitations',
    (v_record->>'p_estimate_low')::int,(v_record->>'p_estimate_high')::int,v_record->>'p_model_response_id');
   exception when raise_exception then
    if sqlerrm in ('CAPABILITY_STANDING_OWNER_GRANT_REVOKED','CAPABILITY_ROLE_SOURCE_CHANGED_OR_QUALIFIED_ELSEWHERE',
      'CAPABILITY_ROLE_EVIDENCE_DRIFT_NO_REPLAY','CAPABILITY_ROLE_PROPOSAL_INVALID')
    then return v_held; else raise; end if;
   end;
   if v_result->>'status' is distinct from 'EMPLOYEE_CAPABILITY_INVESTIGATION_SCHEDULED'
   then raise exception 'EXACT_STANDING_SCHEDULE_COMMIT_UNCONFIRMED';end if;
   select * into t from reality_internal.owner_capability_employee_schedule_v1
    where owner_id=v_owner and claim_id=v_claim;
  end if;
  if t.exact_event_id is null then return v_held;end if;
  if t.phase='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF' then
   v_status:='EXACT_STANDING_SCHEDULE_COMMITTED';
  elsif t.phase in ('INQUIRY_CLAIMED','INQUIRY_RECORDED_NEEDS_INDEPENDENT_GAP_PROOF') then
   v_status:='EXACT_STANDING_SCHEDULE_ALREADY_DELIVERED';
  else return v_held;
  end if;
 end if;
 return v_held||pg_catalog.jsonb_build_object('status',v_status,'owner_id',v_owner,
  'claim_id',v_claim,'evidence_fingerprint',v_fp,'intent_id',t.exact_schedule_intent_id,
  'event_id',t.exact_event_id);
end $fn$;
revoke all on function public.reality_exact_standing_schedule_intent_v1(text,jsonb) from public,anon,authenticated;
grant execute on function public.reality_exact_standing_schedule_intent_v1(text,jsonb) to service_role;

CREATE OR REPLACE FUNCTION reality_internal.exact_standing_business_parent_v1(
 p_phase text,p_owner uuid,p_event uuid,p_receipt text,p_revision text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $parent$
DECLARE
 g reality_internal.owner_routine_delegations_v1%rowtype;
 t reality_internal.owner_capability_employee_schedule_v1%rowtype;
 v_pin jsonb;
BEGIN
 IF p_phase IS DISTINCT FROM 'standing_recover' THEN RETURN NULL;END IF;
 -- The capability gateway has already locked the admitted business source.
 v_pin:=reality_internal.exact_standing_parent_claim_pin_v1(p_payload);
 IF v_pin->>'scope_revision' IS DISTINCT FROM p_revision THEN RETURN NULL;END IF;
 SELECT * INTO g FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner AND enabled AND scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT * INTO t FROM reality_internal.owner_capability_employee_schedule_v1
  WHERE owner_id=p_owner AND standing_parent_event_id=p_event
   AND standing_parent_receipt_sha256=p_receipt AND standing_parent_scope_revision=p_revision
   AND exact_schedule_intent_epoch=g.activated_at AND exact_schedule_intent_expires_at=g.expires_at
  FOR SHARE;
  IF NOT FOUND THEN RETURN NULL; END IF;
 IF t.standing_parent_event_id IS DISTINCT FROM p_event
  OR t.standing_parent_receipt_sha256 IS DISTINCT FROM p_receipt
  OR t.standing_parent_scope_revision IS DISTINCT FROM p_revision
  OR ((t.standing_parent_triage_reserved_at IS NOT NULL OR v_pin->>'claim_id' IS NOT NULL)
   AND (v_pin->>'claim_id' IS DISTINCT FROM t.claim_id::text OR
    v_pin->>'evidence_fingerprint' IS DISTINCT FROM t.evidence_fingerprint))
  OR g.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','EXACT_STANDING_SCHEDULE_PARENT_BOUND',
  'owner_id',p_owner,'parent_event_id',p_event,'parent_evidence_receipt_sha256',p_receipt,
  'claim_id',t.claim_id,'evidence_fingerprint',t.evidence_fingerprint,
  'intent_id',t.exact_schedule_intent_id,'verified_current_gap',false,
  'original_job_created',false,'execution_authorized',false,
  'installation_authorized',false,'production_changed',false);
END $parent$;
REVOKE ALL ON FUNCTION reality_internal.exact_standing_business_parent_v1(text,uuid,uuid,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;



CREATE OR REPLACE FUNCTION reality_internal.exact_standing_parent_claim_pin_v1(p_parent jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO '' AS $claimpin$
DECLARE v_revision text; v_result jsonb;
BEGIN
 v_revision:=reality_internal.lock_exact_standing_parent_source_v1(p_parent);
 IF v_revision IS NULL THEN RETURN NULL; END IF;
 SELECT jsonb_build_object('scope_revision',s.scope_revision,'claim_id',s.standing_capability_claim_id,
  'evidence_fingerprint',s.standing_capability_evidence_fingerprint) INTO v_result
 FROM reality_internal.external_observation_source_scope_v1 s
 WHERE s.event_id=(p_parent->>'event_id')::uuid AND s.owner_id=(p_parent->>'owner_id')::uuid
  AND s.scope_revision=v_revision AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp();
 RETURN v_result;
END $claimpin$;
REVOKE ALL ON FUNCTION reality_internal.exact_standing_parent_claim_pin_v1(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.exact_standing_parent_claim_pin_v1(jsonb) TO service_role;

-- Source revisions and exact standing pins must agree for new work.
CREATE OR REPLACE FUNCTION reality_internal.check_exact_standing_parent_claim_v1(
 p_parent jsonb,p_claim uuid,p_fingerprint text,p_requires_pin boolean)
RETURNS text LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path TO '' AS $current$
DECLARE v_pin jsonb;
BEGIN
 v_pin:=reality_internal.exact_standing_parent_claim_pin_v1(p_parent);
 IF v_pin->>'scope_revision' IS NULL THEN RETURN NULL; END IF;
 IF (p_requires_pin OR v_pin->>'claim_id' IS NOT NULL)
  AND (v_pin->>'claim_id' IS DISTINCT FROM p_claim::text OR
       v_pin->>'evidence_fingerprint' IS DISTINCT FROM p_fingerprint)
 THEN RETURN NULL; END IF;
 RETURN v_pin->>'scope_revision';
END $current$;
REVOKE ALL ON FUNCTION reality_internal.check_exact_standing_parent_claim_v1(jsonb,uuid,text,boolean)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.check_exact_standing_parent_claim_v1(jsonb,uuid,text,boolean) TO service_role;
