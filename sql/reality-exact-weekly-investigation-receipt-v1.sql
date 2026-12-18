BEGIN;
-- Exact worker path. The transport must authenticate the delivery separately.
-- The same active warrant required by the legacy path is still mandatory.
CREATE OR REPLACE FUNCTION reality_internal.require_exact_weekly_investigation_snapshot_v1(
 p_owner_id uuid,p_shift_id uuid,p_plan_fingerprint text,p_snapshot_sha256 text,
 p_source_ref text,p_employee text
) RETURNS reality_internal.next_week_employee_source_snapshots_v1
LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE v_week reality_internal.next_week_employee_source_snapshots_v1;
 n integer;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'WEEKLY_INVESTIGATION_SERVICE_ONLY';
 END IF;
 IF p_owner_id IS NULL OR p_shift_id IS NULL OR
    coalesce(p_plan_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$' OR
    coalesce(p_snapshot_sha256,'') !~ '^[a-f0-9]{64}$' OR
    coalesce(p_source_ref,'') !~ '^https://github[.]com/maloney2323/Reality/issues/[1-9][0-9]*$' OR
    p_employee IS NULL THEN
  RAISE EXCEPTION 'EXACT_WEEKLY_ASSIGNMENT_SCOPE_UNVERIFIED';
 END IF;
 PERFORM 1 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE s.owner_id=p_owner_id AND s.shift_id=p_shift_id AND s.plan_fingerprint=p_plan_fingerprint
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at='infinity'::timestamptz
  AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
 FOR SHARE OF s,w;
 IF NOT FOUND THEN RAISE EXCEPTION 'WEEKLY_INVESTIGATION_SIGNED_SHIFT_REQUIRED'; END IF;
 SELECT * INTO v_week FROM reality_internal.next_week_employee_source_snapshots_v1 w
 WHERE w.source_scope='maloney2323/Reality'
  AND w.week_start BETWEEN pg_catalog.timezone('America/New_York',pg_catalog.clock_timestamp())::date
                        AND pg_catalog.timezone('America/New_York',pg_catalog.clock_timestamp())::date+9
 ORDER BY w.week_start,w.prepared_at DESC,w.source_sha256 LIMIT 1 FOR SHARE;
 IF NOT FOUND OR v_week.source_sha256 IS DISTINCT FROM p_snapshot_sha256 OR
    v_week.source_complete IS DISTINCT FROM true OR v_week.open_issue_count>30 OR
    v_week.prepared_at<pg_catalog.clock_timestamp()-interval '36 hours' OR
    v_week.shift_execution_authorized IS DISTINCT FROM false OR
    v_week.installation_authorized IS DISTINCT FROM false THEN
  RAISE EXCEPTION 'WEEKLY_INVESTIGATION_SNAPSHOT_SCOPE_UNVERIFIED';
 END IF;
 SELECT count(*) INTO n FROM pg_catalog.jsonb_array_elements(v_week.open_issues) x(value)
 WHERE x.value->>'issue_url'=p_source_ref;
 IF n<>1 OR NOT EXISTS(
  SELECT 1 FROM pg_catalog.jsonb_array_elements(v_week.open_issues) x(value)
  CROSS JOIN LATERAL (SELECT x.value->'qualification' AS q) a
  WHERE x.value->>'issue_url'=p_source_ref
   AND x.value->>'issue_number'=pg_catalog.regexp_replace(p_source_ref,'^.*/','')
   AND a.q->>'employee'=p_employee
   AND a.q->>'evidence'='GITHUB_CURRENT_OPEN_ISSUE_READBACK'
   AND a.q->>'status' IN ('CURRENT_OWNER_OBJECTIVE_NEEDS_EXACT_TASK',
     'CURRENT_FAILURE_REPRODUCTION_REQUIRED','SOURCE_REVIEW_NEEDS_CURRENT_PROOF',
     'EXACT_ORIGINAL_CONTINUATION_REQUIRES_EVIDENCE')
   AND a.q->'executable_original'='false'::jsonb
   AND a.q->'execution_authorized'='false'::jsonb
   AND a.q->'installation_authorized'='false'::jsonb
 ) THEN RAISE EXCEPTION 'WEEKLY_INVESTIGATION_EXACT_UNSETTLED_ASSIGNMENT_REQUIRED'; END IF;
 RETURN v_week;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.require_exact_weekly_investigation_snapshot_v1(uuid,uuid,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.require_exact_weekly_investigation_snapshot_v1(uuid,uuid,text,text,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_exact_shift_weekly_investigation_v1(
 p_owner_id uuid,p_shift_id uuid,p_plan_fingerprint text,p_snapshot_sha256 text,
 p_source_ref text,p_employee text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE v_week reality_internal.next_week_employee_source_snapshots_v1;
BEGIN
 v_week:=reality_internal.require_exact_weekly_investigation_snapshot_v1(
  p_owner_id,p_shift_id,p_plan_fingerprint,p_snapshot_sha256,p_source_ref,p_employee);
 RETURN pg_catalog.jsonb_build_object(
  'status','CURRENT_SIGNED_WEEKLY_INVESTIGATION_READBACK',
  'owner_id',p_owner_id,'shift_id',p_shift_id,'plan_fingerprint',p_plan_fingerprint,
  'snapshot_sha256',v_week.source_sha256,
  'items',coalesce((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
   'source_ref',r.source_ref,'employee',r.employee,'issue_number',r.issue_number,
   'provider_evidence_sha256',r.provider_evidence_sha256,'investigation_status',r.investigation_status,
   'investigation_receipt_ref','supabase:weekly_employee_investigation_receipts_v1:'||r.investigation_receipt_id::text))
   FROM reality_internal.weekly_employee_investigation_receipts_v1 r
   WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.snapshot_sha256=p_snapshot_sha256
    AND r.source_ref=p_source_ref),'[]'::jsonb),
  'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_exact_shift_weekly_investigation_v1(uuid,uuid,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_shift_weekly_investigation_v1(uuid,uuid,text,text,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_exact_shift_weekly_investigation_v1(
 p_owner_id uuid,p_shift_id uuid,p_plan_fingerprint text,p_snapshot_sha256 text,
 p_source_ref text,p_employee text,p_issue_number integer,p_issue_updated_at timestamptz,
 p_issue_body_sha256 text,p_provider_evidence_sha256 text,p_evidence_run_id bigint,
 p_evidence_run_conclusion text,p_investigation_status text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE v_week reality_internal.next_week_employee_source_snapshots_v1;
 q jsonb;
 v_receipt reality_internal.weekly_employee_investigation_receipts_v1%rowtype;
BEGIN
 v_week:=reality_internal.require_exact_weekly_investigation_snapshot_v1(
  p_owner_id,p_shift_id,p_plan_fingerprint,p_snapshot_sha256,p_source_ref,p_employee);
 if p_source_ref is null or
   p_source_ref<>'https://github.com/maloney2323/Reality/issues/'||p_issue_number::text
   or p_issue_number<1 or p_employee not in
    ('Avery','Riley','Quinn','Taylor','Casey','Morgan','Jordan','Sage')
   or p_issue_body_sha256 !~ '^sha256:[a-f0-9]{64}$'
   or p_provider_evidence_sha256 !~ '^sha256:[a-f0-9]{64}$'
   or p_issue_updated_at is null or
   p_issue_updated_at>clock_timestamp()+interval '2 minutes'
   or p_evidence_run_conclusion not in
    ('NO_RUN_LINK','HISTORICAL_FAILURE','HISTORICAL_SUCCESS','HISTORICAL_NONFINAL')
   or p_investigation_status not in
    ('CURRENT_SOURCE_INSPECTED_EXACT_TASK_REQUIRES_TEST',
     'HISTORICAL_PROVIDER_FAILURE_VERIFIED_FRESH_REPRODUCTION_REQUIRED',
     'CURRENT_SOURCE_INSPECTED_NO_INDEPENDENT_DEFECT_PROOF')
   or (p_evidence_run_conclusion='NO_RUN_LINK')<>(p_evidence_run_id is null)
   or (p_evidence_run_id is not null and p_evidence_run_id<1)
 then raise exception 'WEEKLY_INVESTIGATION_PROVIDER_EVIDENCE_INVALID';end if;
 select x.value->'qualification' into q
 from jsonb_array_elements(v_week.open_issues) x(value)
 where x.value->>'issue_url'=p_source_ref
 and x.value->>'issue_number'=p_issue_number::text;
 if q is null or q->>'employee'<>p_employee or
  q->>'evidence'<>'GITHUB_CURRENT_OPEN_ISSUE_READBACK' or
  q->>'status'='PRIOR_ORIGINAL_SETTLED_NO_REPLAY' or
  q->'executable_original' is distinct from 'false'::jsonb or
  q->'execution_authorized' is distinct from 'false'::jsonb or
  q->'installation_authorized' is distinct from 'false'::jsonb
 then raise exception 'WEEKLY_INVESTIGATION_EXACT_UNSETTLED_ASSIGNMENT_REQUIRED';end if;
 insert into reality_internal.weekly_employee_investigation_receipts_v1(
  shift_id,owner_id,week_start,snapshot_sha256,issue_number,source_ref,
  employee,issue_updated_at,issue_body_sha256,provider_evidence_sha256,
  evidence_run_id,evidence_run_conclusion,investigation_status)
 values(p_shift_id,p_owner_id,v_week.week_start,v_week.source_sha256,
  p_issue_number,p_source_ref,p_employee,p_issue_updated_at,
  p_issue_body_sha256,p_provider_evidence_sha256,p_evidence_run_id,
  p_evidence_run_conclusion,p_investigation_status)
 on conflict(shift_id,snapshot_sha256,issue_number) do nothing;
 select * into v_receipt from reality_internal.weekly_employee_investigation_receipts_v1
 where shift_id=p_shift_id and owner_id=p_owner_id and snapshot_sha256=v_week.source_sha256
 and issue_number=p_issue_number;
 if not found then raise exception 'EXACT_WEEKLY_RECEIPT_READBACK_UNVERIFIED';end if;
 if v_receipt.source_ref<>p_source_ref or v_receipt.employee<>p_employee
  or v_receipt.provider_evidence_sha256<>p_provider_evidence_sha256
  or v_receipt.issue_body_sha256<>p_issue_body_sha256
  or v_receipt.investigation_status<>p_investigation_status
 then raise exception 'WEEKLY_INVESTIGATION_REPEAT_EVIDENCE_DRIFT';end if;
 return jsonb_build_object(
  'status','WEEKLY_EMPLOYEE_PROVIDER_INVESTIGATION_DURABLY_RECORDED',
  'shift_id',p_shift_id,'owner_id',p_owner_id,'source_ref',v_receipt.source_ref,
  'issue_number',v_receipt.issue_number,'employee',v_receipt.employee,
  'investigation_status',v_receipt.investigation_status,
  'investigation_receipt_ref',
   'supabase:weekly_employee_investigation_receipts_v1:'||
    v_receipt.investigation_receipt_id::text,
  'source_investigated',true,
  'executable_original_admitted',false,
  'installation_authorized',false,'production_changed',false);
end $fn$;

REVOKE ALL ON FUNCTION public.reality_record_exact_shift_weekly_investigation_v1(uuid,uuid,text,text,text,text,integer,timestamptz,text,text,bigint,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_shift_weekly_investigation_v1(uuid,uuid,text,text,text,text,integer,timestamptz,text,text,bigint,text,text) TO service_role;
COMMIT;
