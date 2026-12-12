-- Snapshots of the empty acceptance database's lease and pulse functions.
-- Disposable CI database only. No credentials, worker events or grants of work.
CREATE OR REPLACE FUNCTION public.reality_claim_governed_shift_worker_run_v1(p_claim_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
  v_accepted uuid;
  v_now timestamptz := clock_timestamp();
BEGIN
  IF p_claim_id IS NULL THEN
    RAISE EXCEPTION 'PREVIEW_SHIFT_WAKE_CLAIM_REQUIRED';
  END IF;
  INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 AS current_lease
    (worker_key,claim_id,claimed_at,lease_expires_at,next_wake_at)
  VALUES (
    'preview-governed-employee-shift-worker',p_claim_id,v_now,
    v_now+interval '6 minutes',v_now
  )
  ON CONFLICT (worker_key) DO UPDATE SET
    claim_id=EXCLUDED.claim_id,
    claimed_at=EXCLUDED.claimed_at,
    lease_expires_at=EXCLUDED.lease_expires_at,
    next_wake_at=EXCLUDED.next_wake_at,
    released_at=NULL
  WHERE current_lease.lease_expires_at<=v_now
    AND current_lease.next_wake_at<=v_now
  RETURNING claim_id INTO v_accepted;
  IF v_accepted=p_claim_id THEN
    RETURN pg_catalog.jsonb_build_object(
      'status','WAKE_CLAIMED','claim_id',p_claim_id,
      'original_job_completed',false,'installation_authorized',false
    );
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'status','WAKE_COALESCED_ACTIVE_OR_COOLDOWN',
    'original_job_completed',false,'installation_authorized',false
  );
END
$function$;
REVOKE ALL ON FUNCTION public.reality_claim_governed_shift_worker_run_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_governed_shift_worker_run_v1(uuid) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_record_current_shift_worker_pulse_v1(p_status text, p_safe_result text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_shift_id uuid;v_count int;v_now timestamptz:=clock_timestamp();
begin
 if current_user<>'service_role' then
  raise exception 'SHIFT_CURRENT_WORKER_PULSE_SERVICE_ROLE_REQUIRED';end if;
 select count(*),min(s.shift_id::text)::uuid into v_count,v_shift_id
 from reality_internal.governed_employee_shifts_v1 s
 where s.status in ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  and s.authorized_at is not null and s.closed_at is null
  and s.planned_start_at<=v_now and
  (s.planned_end_at='infinity'::timestamptz or s.planned_end_at>v_now);
 if v_count=0 then
  return jsonb_build_object('status','NO_CURRENT_AUTHORIZED_SHIFT_FOR_WORKER_PULSE',
   'worker_started',false,'installation_authorized',false);end if;
 if v_count<>1 then
  raise exception 'MULTIPLE_OWNER_WORKER_PULSE_SCOPES_AMBIGUOUS';end if;
 return public.reality_record_employee_shift_worker_pulse_v1(
  v_shift_id,p_status,p_safe_result);
end $function$;
REVOKE ALL ON FUNCTION public.reality_record_current_shift_worker_pulse_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_current_shift_worker_pulse_v1(text,text) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_record_employee_shift_worker_pulse_v1(p_shift_id uuid, p_status text, p_safe_result text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_shift record;v_seen timestamptz:=clock_timestamp();v record;
begin
 if current_user<>'service_role' then
  raise exception 'SHIFT_WORKER_PULSE_SERVICE_ROLE_REQUIRED';end if;
 if p_shift_id is null or p_status not in
  ('WAKE_RECEIVED','WAKE_COMPLETED','WAKE_FAILED') or
  (p_safe_result is not null and
   (length(p_safe_result)>100 or p_safe_result !~ '^[A-Z0-9_]+$'))
 then raise exception 'SHIFT_WORKER_PULSE_STATUS_INVALID';end if;
 select s.shift_id,s.owner_id into v_shift
 from reality_internal.governed_employee_shifts_v1 s
 where s.shift_id=p_shift_id
   and s.authorized_at is not null
   and s.planned_start_at<=v_seen
   and (s.planned_end_at='infinity'::timestamptz
    or s.planned_end_at>v_seen)
   and s.closed_at is null
   and s.status in ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
 for update;
 if not found then
  return jsonb_build_object('status','NO_CURRENT_AUTHORIZED_SHIFT_FOR_WORKER_PULSE',
   'worker_started',false,'installation_authorized',false);end if;
 insert into reality_internal.governed_employee_shift_worker_pulses_v1(
  shift_id,owner_id,first_worker_seen_at,last_worker_seen_at,
  last_worker_completed_at,wake_count,last_worker_status,last_worker_safe_result)
 values(v_shift.shift_id,v_shift.owner_id,v_seen,v_seen,
  case when p_status<>'WAKE_RECEIVED' then v_seen else null end,
  1,p_status,p_safe_result)
 on conflict(shift_id) do update
  set last_worker_seen_at=v_seen,
   last_worker_completed_at=case when p_status<>'WAKE_RECEIVED'
    then v_seen else reality_internal.governed_employee_shift_worker_pulses_v1.last_worker_completed_at end,
   wake_count=case when p_status='WAKE_RECEIVED'
    then least(reality_internal.governed_employee_shift_worker_pulses_v1.wake_count+1,2147483647)
    else reality_internal.governed_employee_shift_worker_pulses_v1.wake_count end,
   last_worker_status=p_status,last_worker_safe_result=p_safe_result
 where reality_internal.governed_employee_shift_worker_pulses_v1.owner_id=excluded.owner_id
 returning shift_id,owner_id,first_worker_seen_at,last_worker_seen_at,
  last_worker_completed_at,wake_count,last_worker_status into v;
 if not found then raise exception 'SHIFT_WORKER_PULSE_OWNER_CHANGED';end if;
 return jsonb_build_object(
  'status','SHIFT_WORKER_PULSE_DURABLY_RECORDED',
  'shift_id',v.shift_id,'first_worker_seen_at',v.first_worker_seen_at,
  'last_worker_seen_at',v.last_worker_seen_at,
  'last_worker_completed_at',v.last_worker_completed_at,
  'wake_count',v.wake_count,'worker_status',v.last_worker_status,
  'job_started_by_pulse',false,'original_job_completed',false,
  'installation_authorized',false,'production_changed',false);
end $function$;
REVOKE ALL ON FUNCTION public.reality_record_employee_shift_worker_pulse_v1(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_employee_shift_worker_pulse_v1(uuid,text,text) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_release_governed_shift_worker_run_v1(p_claim_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
  v_released uuid;
  v_now timestamptz:=clock_timestamp();
BEGIN
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 AS claim
  SET lease_expires_at=v_now,
      next_wake_at=v_now+interval '4 minutes',
      released_at=v_now
  WHERE claim.worker_key='preview-governed-employee-shift-worker'
    AND claim.claim_id=p_claim_id
    AND claim.released_at IS NULL
  RETURNING claim_id INTO v_released;
  RETURN pg_catalog.jsonb_build_object(
    'status',CASE WHEN v_released=p_claim_id
      THEN 'WAKE_RELEASED' ELSE 'WAKE_RELEASE_NOT_OWNED' END,
    'original_job_completed',false,'installation_authorized',false
  );
END
$function$;
REVOKE ALL ON FUNCTION public.reality_release_governed_shift_worker_run_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_release_governed_shift_worker_run_v1(uuid) TO service_role;
