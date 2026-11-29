-- One owner-scoped projection of the existing qualification, evidence,
-- original, warrant and Universe records. No second job/authority ledger.
-- Install only with the existing signed-worker lease binding release.
BEGIN;
CREATE OR REPLACE FUNCTION public.reality_read_owner_universe_admission_inventory_v1(p_owner_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 v_now timestamptz:=pg_catalog.clock_timestamp(); v_shift record;
 v_shift_count integer; v_shift_id uuid; v_mode text; v_bounded boolean:=false;
 v_rows jsonb; v_total integer; v_missing integer; v_evidence integer;
 v_warrant integer; v_settled integer;
BEGIN
 IF current_user<>'service_role' OR p_owner_id IS NULL THEN
  RAISE EXCEPTION 'UNIVERSE_ADMISSION_OWNER_SERVICE_REQUIRED'; END IF;
 SELECT count(*)::int INTO v_shift_count
 FROM reality_internal.governed_employee_shifts_v1 s
 WHERE s.owner_id=p_owner_id AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=v_now
 AND s.planned_end_at>v_now AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK');
 IF v_shift_count=1 THEN
  SELECT s.shift_id,s.planned_start_at,s.planned_end_at,w.mode,w.state,w.source_scope
  INTO v_shift FROM reality_internal.governed_employee_shifts_v1 s
  LEFT JOIN reality_internal.governed_employee_completion_warrants_v1 w
   ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
  WHERE s.owner_id=p_owner_id AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
  AND s.planned_start_at<=v_now AND s.planned_end_at>v_now
  AND s.status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK');
  v_shift_id:=v_shift.shift_id; v_mode:=v_shift.mode;
  v_bounded:=pg_catalog.isfinite(v_shift.planned_end_at)
   AND v_shift.planned_end_at-v_shift.planned_start_at<=interval '8 hours';
 END IF;
 WITH sources AS MATERIALIZED (
  SELECT i.owner_id,i.intake_family,i.intake_key,i.employee,i.source_ref,
   i.evidence_fingerprint,i.terminal_observation,i.last_seen_at,
   r.continuity_ref,r.original_work_id,r.source_epoch_fingerprint,r.last_checked_at,
   r.route_state,r.governed_next_action,
   (r.continuity_ref IS NOT NULL AND i.last_seen_at BETWEEN v_now-interval '30 minutes' AND v_now
    AND r.last_checked_at BETWEEN v_now-interval '30 minutes' AND v_now) AS fresh,
   (r.source_ref=i.source_ref AND r.source_epoch_fingerprint=i.evidence_fingerprint
    AND i.evidence_fingerprint~'^(sha256:)?[a-f0-9]{64}$') AS epoch_matches,
   EXISTS(SELECT 1 FROM reality_internal.owner_qualified_employee_evidence_jobs_v1 j
    JOIN reality_internal.signed_worker_actual_runs_v1 ex ON ex.run_id=j.execution_worker_run_id
    JOIN reality_internal.signed_worker_actual_runs_v1 rv ON rv.run_id=j.review_worker_run_id
    WHERE j.owner_id=i.owner_id AND j.source_ref=i.source_ref
    AND j.phase='COMPLETED_INDEPENDENTLY_VERIFIED'
    AND j.verified_at BETWEEN v_now-interval '30 minutes' AND v_now
    AND j.execution_worker_run_id<>j.review_worker_run_id
    AND ex.status='COMPLETED' AND rv.status='COMPLETED'
    AND ex.finished_at>=j.execution_completed_at AND rv.finished_at>=j.verified_at
    AND j.reviewed_source_sha256=j.first_source_proof_sha256
    AND j.reviewed_source_sha256~'^sha256:[a-f0-9]{64}$'
    AND j.deliverable_receipt_sha256~'^sha256:[a-f0-9]{64}$'
    AND pg_catalog.replace(j.discovery_evidence_sha256,'sha256:','')=
        pg_catalog.replace(i.evidence_fingerprint,'sha256:','')
    AND j.independent_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
       pg_catalog.convert_to(j.job_id::text||':'||j.deliverable_receipt_sha256||':'||
       j.execution_worker_run_id::text||':'||j.review_worker_run_id::text||':'||
       j.reviewed_source_sha256||':COMPLETED_INDEPENDENTLY_VERIFIED','UTF8')),'hex')
    AND NOT j.original_customer_job_completed AND NOT j.installation_authorized AND NOT j.production_changed) AS source_review_verified,
   EXISTS(SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c
    WHERE c.owner_id=i.owner_id AND c.shift_id=v_shift_id
    AND c.original_work_id=r.original_work_id AND c.source_ref=i.source_ref) AS original_claim_present,
   EXISTS(SELECT 1 FROM reality_internal.governed_original_independent_final_receipts_v1 f
    WHERE f.owner_id=i.owner_id AND f.original_work_id=r.original_work_id
    AND f.source_ref=i.source_ref AND f.outcome='SUCCEEDED'
    AND f.final_evidence_sha256~'^sha256:[a-f0-9]{64}$') AS independently_settled,
   EXISTS(SELECT 1 FROM public.universe_events u
    WHERE u.event_kind='WORK' AND u.epistemic_status='VERIFIED'
    AND u.continuity_root_id IS NOT NULL AND u.worldline_id IS NOT NULL
    AND u.payload->>'original_work_id'=r.original_work_id
    AND u.payload->>'owner_id'=i.owner_id::text
    AND u.payload->>'shift_id'=v_shift_id::text
    AND u.payload->>'source_ref'=i.source_ref
    AND u.payload->>'goal_accepted'='true'
    AND u.payload->>'owner_approval_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
    AND u.payload->>'acceptance_contract_sha256'~'^sha256:[a-f0-9]{64}$'
    AND u.provenance->>'principal_id'=i.owner_id::text
    AND u.lineage_hash~'^[a-f0-9]{64}$'
    AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
      public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
    AND pg_catalog.jsonb_typeof(u.evidence_refs)='array'
    AND pg_catalog.jsonb_array_length(u.evidence_refs)>0) AS accepted_goal_event_present,
   EXISTS(SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1 w
    JOIN reality_internal.governed_employee_shift_steps_v1 st ON st.shift_id=w.shift_id
    WHERE w.owner_id=i.owner_id AND w.shift_id=v_shift_id AND w.state='ACTIVE'
    AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
    AND st.source_ref=i.source_ref AND EXISTS(SELECT 1
     FROM pg_catalog.jsonb_array_elements(w.source_scope) sc
     WHERE sc->>'source_ref'=i.source_ref AND sc->>'step_index'=st.step_index::text)) AS exact_legacy_business_scope_present
  FROM reality_internal.owner_continuous_qualification_inbox_v1 i
  LEFT JOIN reality_internal.owner_continuity_qualification_routes_v1 r
   ON r.owner_id=i.owner_id AND r.intake_family=i.intake_family AND r.intake_key=i.intake_key
  WHERE i.owner_id=p_owner_id
 ), decisions AS MATERIALIZED (
  SELECT s.*, CASE
   WHEN terminal_observation OR independently_settled THEN 'RECONCILE_EXISTING_TERMINAL_EVIDENCE_NO_REPLAY'
   WHEN fresh IS NOT TRUE THEN 'SIGNED_SOURCE_READBACK_REQUIRED'
   WHEN epoch_matches IS NOT TRUE THEN 'SOURCE_EPOCH_REQUALIFICATION_REQUIRED'
   WHEN source_review_verified IS NOT TRUE THEN 'INDEPENDENT_CURRENT_SOURCE_REVIEW_REQUIRED'
   WHEN accepted_goal_event_present IS NOT TRUE THEN 'CANONICAL_OWNER_GOAL_AND_ACCEPTANCE_REQUIRED'
   WHEN original_work_id IS NULL THEN 'CANONICAL_ORIGINAL_ADMISSION_REQUIRED'
   WHEN exact_legacy_business_scope_present IS NOT TRUE THEN 'EXACT_BUSINESS_WARRANT_REQUIRED'
   WHEN v_bounded IS NOT TRUE THEN 'BOUNDED_POLICY_AND_BUDGET_PROOF_REQUIRED'
   WHEN original_claim_present IS NOT TRUE THEN 'RECHECK_EXISTING_ATOMIC_ORIGINAL_ADMISSION_ADAPTER'
   ELSE 'RECHECK_EXISTING_REGISTERED_EXECUTOR_AND_EFFECT_AUTHORITY'
  END AS admission_gate
  FROM sources s
 ), display AS (
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'intake_family',d.intake_family,'intake_key',d.intake_key,'employee',d.employee,
    'continuity_ref',d.continuity_ref,'source_ref',d.source_ref,
    'original_work_id',d.original_work_id,'source_current',COALESCE(d.fresh AND d.epoch_matches,false),
    'independent_source_review_verified',d.source_review_verified,
    'accepted_goal_event_present',d.accepted_goal_event_present,
    'canonical_claim_present',d.original_claim_present,'independently_settled',d.independently_settled,
    'exact_legacy_business_scope_present',d.exact_legacy_business_scope_present,
    'next_admission_gate',d.admission_gate,'approval_ready',false,'execution_authorized',false)
    ORDER BY d.source_review_verified DESC,d.last_seen_at DESC,d.intake_family,d.intake_key),'[]'::jsonb) items
  FROM (SELECT * FROM decisions WHERE NOT terminal_observation
    ORDER BY source_review_verified DESC,last_seen_at DESC,intake_family,intake_key LIMIT 60) d
 )
 SELECT count(*)::int,count(*) FILTER(WHERE NOT terminal_observation AND original_work_id IS NULL)::int,
  count(*) FILTER(WHERE NOT terminal_observation AND fresh AND epoch_matches AND source_review_verified)::int,
  count(*) FILTER(WHERE admission_gate='EXACT_BUSINESS_WARRANT_REQUIRED')::int,
  count(*) FILTER(WHERE independently_settled)::int,(SELECT items FROM display)
 INTO v_total,v_missing,v_evidence,v_warrant,v_settled,v_rows FROM decisions;
 RETURN pg_catalog.jsonb_build_object('status','OWNER_UNIVERSE_ADMISSION_INVENTORY_READ_ONLY',
  'owner_id',p_owner_id,'shift_id',v_shift_id,'observed_at_ms',floor(extract(epoch FROM v_now)*1000)::bigint,
  'active_shift_count',v_shift_count,'warrant_mode',v_mode,'bounded_shift_window_observed',COALESCE(v_bounded,false),
  'route_count',v_total,'unlinked_nonterminal_count',v_missing,'current_independent_source_review_count',v_evidence,
  'exact_business_warrant_gap_count',v_warrant,'linked_independent_settlement_count',v_settled,
  'items',v_rows,'read_only',true,'budget_reservation_verified',false,'canonical_admission_contract_complete',false,
  'original_job_admitted',false,'owner_approval_granted',false,'warrant_granted',false,
  'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_owner_universe_admission_inventory_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_universe_admission_inventory_v1(uuid) TO service_role;

-- The signed worker cannot choose another owner, shift or arbitrary evidence.
CREATE OR REPLACE FUNCTION public.reality_read_signed_universe_admission_inventory_v1(p_worker_run_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE w record; r jsonb;
BEGIN
 IF current_user<>'service_role' OR p_worker_run_id IS NULL THEN
  RAISE EXCEPTION 'UNIVERSE_ADMISSION_SIGNED_WORKER_REQUIRED'; END IF;
 SELECT x.owner_id,x.shift_id INTO w FROM reality_internal.governed_signed_worker_release_wakes_v1 x
 JOIN reality_internal.signed_worker_actual_runs_v1 a ON a.run_id=x.worker_run_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=x.worker_lease_id
 WHERE x.worker_run_id=p_worker_run_id AND x.operating_lane='NORMAL_SIGNED_SHIFT'
 AND x.release_claim_id IS NOT NULL AND x.running_release_sha~'^[a-f0-9]{40}$'
 AND x.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 AND a.status='STARTED' AND a.finished_at IS NULL
 AND a.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 AND l.worker_key='preview-governed-employee-shift-worker'
 AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 AND a.started_at>=l.claimed_at;
 IF NOT FOUND THEN RETURN NULL; END IF;
 r:=public.reality_read_owner_universe_admission_inventory_v1(w.owner_id);
 IF r->>'shift_id' IS DISTINCT FROM w.shift_id::text THEN RETURN NULL; END IF;
 RETURN r||pg_catalog.jsonb_build_object('worker_run_id',p_worker_run_id);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_signed_universe_admission_inventory_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_signed_universe_admission_inventory_v1(uuid) TO service_role;
COMMIT;
