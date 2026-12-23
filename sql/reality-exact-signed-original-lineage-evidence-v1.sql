-- Freeze the reviewed native definitions. Refuse a different baseline rather
-- than replaying a stale function body. Legacy and exact entrypoints delegate
-- to the same implementations; canonical callers always supply exact scope.
DO $baseline$
BEGIN
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.pg_get_functiondef(
  'public.reality_read_same_original_postmaintenance_gate_v1(uuid)'::regprocedure),'UTF8')),'hex')
  <> '25847b9e04b0d2911b7b00676669a82e4bea04db339bbba810420a26c0917741' THEN RAISE EXCEPTION 'ORIGINAL_LINEAGE_BASELINE_CHANGED_OR_ALREADY_APPLIED'; END IF;
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.pg_get_functiondef(
  'public.reality_stage_signed_original_lineage_packet_v1(uuid,text)'::regprocedure),'UTF8')),'hex')
  <> '339de966df8779c1f29b0d543a91c9d064362f6e0181fa77a6b5c9c04a3d55a6' THEN RAISE EXCEPTION 'ORIGINAL_LINEAGE_BASELINE_CHANGED_OR_ALREADY_APPLIED'; END IF;
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.pg_get_functiondef(
  'public.reality_read_owner_original_lineage_packet_v1(uuid)'::regprocedure),'UTF8')),'hex')
  <> '2ee4432454181997956f5dd014912debb1fe57cde0c7027aab4a5cac454f6f03' THEN RAISE EXCEPTION 'ORIGINAL_LINEAGE_BASELINE_CHANGED_OR_ALREADY_APPLIED'; END IF;
END $baseline$;

CREATE OR REPLACE FUNCTION reality_internal.read_original_postmaintenance_gate_scoped_v1(p_shift_id uuid,p_work text,p_source text,p_maintenance uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v record; v_receipt record; v_warrant record;
 v_review record; v_staged record; v_epoch record; v_diagnostic_test_scope jsonb;
BEGIN
 IF current_user<>'service_role' OR p_shift_id IS NULL
 THEN RAISE EXCEPTION 'SAME_ORIGINAL_GATE_SERVICE_REQUIRED'; END IF;
 -- Resolve the exact reviewed diagnostic before the legacy shift-wide
 -- projection. Never select the oldest settled original or inherit its RED.
 v_diagnostic_test_scope:=CASE WHEN p_work IS NULL THEN reality_internal.read_qualified_diagnostic_test_scope_v1(p_shift_id,NULL,NULL) END;
 IF v_diagnostic_test_scope IS NOT NULL THEN
  RETURN v_diagnostic_test_scope||pg_catalog.jsonb_build_object(
   'status','EXISTING_ORIGINAL_QUALIFIED_DIAGNOSTIC_TEST_PREPARATION',
   'phase','BLOCKED','warrant_mode','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
   'new_job_created',false,'independent_final_receipt_verified',false,
   'case_specific_maintenance_ci_red_attested',false,
   'canonical_owner_business_original_missing',true);
 END IF;
 SELECT s.shift_id,s.owner_id,s.status,
  o.original_work_id,o.source_ref,o.phase,o.attempts,
  o.model_response_id,o.provider_comment_id
 INTO v
 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.riley_pr_review_originals_v1 o
  ON o.shift_id=s.shift_id AND o.owner_id=s.owner_id
 WHERE s.shift_id=p_shift_id
  AND (p_work IS NULL OR (o.original_work_id=p_work AND o.source_ref=p_source
   AND (SELECT count(*) FROM reality_internal.riley_pr_review_originals_v1 exact
    WHERE exact.owner_id=s.owner_id AND exact.shift_id=s.shift_id AND exact.original_work_id=p_work)=1))
 ORDER BY o.created_at LIMIT 1;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object(
   'status','NO_EXISTING_SAME_ORIGINAL_FOR_SHIFT',
   'original_job_completed',false,'independent_final_receipt_verified',false,
   'new_job_created',false,'installation_authorized',false); END IF;
 SELECT w.mode,w.state,w.source_scope INTO v_warrant
 FROM reality_internal.governed_employee_completion_warrants_v1 w
 WHERE w.shift_id=p_shift_id AND w.owner_id=v.owner_id LIMIT 1;
 SELECT f.receipt_id,f.original_work_id,f.outcome,f.final_evidence_sha256
 INTO v_receipt
 FROM reality_internal.governed_original_independent_final_receipts_v1 f
 WHERE f.shift_id=p_shift_id AND f.owner_id=v.owner_id
  AND f.original_work_id=v.original_work_id
  AND f.source_ref=v.source_ref
 ORDER BY f.recorded_at DESC LIMIT 1;
 SELECT x.maintenance_id,x.staging_receipt_sha256
 INTO v_staged
 FROM reality_internal.owner_maintenance_external_regression_evidence_v1 x
 WHERE x.shift_id=p_shift_id AND x.owner_id=v.owner_id
  AND x.source_ref=v.source_ref AND (p_work IS NULL OR x.maintenance_id=p_maintenance) LIMIT 1;
 SELECT r.maintenance_id,r.final_receipt_sha256,r.evidence_verdict
 INTO v_review
 FROM reality_internal.owner_maintenance_external_regression_signed_reviews_v1 r
 WHERE r.shift_id=p_shift_id AND r.owner_id=v.owner_id
  AND r.source_ref=v.source_ref AND (p_work IS NULL OR r.maintenance_id=p_maintenance) LIMIT 1;
 SELECT e.epoch_status,e.receipt_sha256,e.maintenance_id
 INTO v_epoch
 FROM reality_internal.signed_maintenance_ci_source_epochs_v1 e
 JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
  ON m.incident_id=e.maintenance_id AND m.owner_id=e.owner_id
  AND m.source_ref=e.source_ref
 WHERE e.shift_id=p_shift_id AND e.owner_id=v.owner_id
  AND e.source_ref=v.source_ref AND (p_work IS NULL OR e.maintenance_id=p_maintenance)
 ORDER BY e.recorded_at DESC LIMIT 1;
 RETURN pg_catalog.jsonb_build_object(
 'status',CASE
  WHEN v_receipt.outcome='SUCCEEDED' AND
   v_receipt.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
   THEN 'EXISTING_ORIGINAL_HAS_INDEPENDENT_FINAL_RECEIPT'
  WHEN v_warrant.state='ACTIVE' AND EXISTS (
   SELECT 1 FROM pg_catalog.jsonb_array_elements(
    CASE WHEN pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
     THEN v_warrant.source_scope ELSE '[]'::jsonb END
   ) AS scope(entry)
   JOIN reality_internal.owner_internal_maintenance_jobs_v1 m
    ON m.owner_id=v.owner_id AND m.source_ref=v.source_ref AND (p_work IS NULL OR m.incident_id=p_maintenance)
    AND m.incident_id::text=scope.entry->>'maintenance_id'
   WHERE scope.entry->>'source_ref'=v.source_ref
    AND scope.entry->>'origin_shift_id'=m.origin_shift_id::text
    AND scope.entry->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256
    AND m.original_job_completed IS FALSE
    AND m.production_changed IS FALSE
    AND v_warrant.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  ) THEN 'EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE'
  WHEN v_warrant.mode<>'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' OR
   v_warrant.state<>'ACTIVE' OR v_warrant.mode IS NULL
   THEN 'EXISTING_ORIGINAL_NOT_AUTHORIZED_BY_MAINTENANCE_SHIFT'
  WHEN v.phase='BLOCKED'
   THEN 'EXISTING_ORIGINAL_BLOCKED_REQUALIFICATION_REQUIRED'
  ELSE 'EXISTING_ORIGINAL_GOVERNED_EXECUTION_REQUIRES_FRESH_ACCEPTANCE'
 END,
 'shift_id',v.shift_id,'owner_id',v.owner_id,
 'original_work_id',v.original_work_id,'source_ref',v.source_ref,
 'phase',v.phase,'attempts',v.attempts,'warrant_mode',v_warrant.mode,
 'existing_maintenance_id',v_staged.maintenance_id,
 'staged_external_evidence_sha256',v_staged.staging_receipt_sha256,
 'signed_external_review_receipt_sha256',v_review.final_receipt_sha256,
 'canonical_owner_business_original_missing',
 EXISTS (
  SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
  WHERE m.owner_id=v.owner_id AND m.claimed_shift_id=p_shift_id
   AND m.source_ref=v.source_ref AND (p_work IS NULL OR m.incident_id=p_maintenance)
   AND m.maintenance_kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
   AND m.original_customer_work_id IS NULL
   AND m.independent_review_status='NO_ORIGINAL_ADMISSION_CONFIRMED'
   AND NOT EXISTS (
    SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c
    WHERE c.owner_id=m.owner_id AND c.source_ref=m.source_ref
     AND c.shift_id IN(m.origin_shift_id,p_shift_id))
 ),
 'case_specific_maintenance_ci_red_attested',
 coalesce((select count(*)>0
 from reality_internal.owner_maintenance_independent_case_ci_v1 proof
 join reality_internal.owner_internal_maintenance_jobs_v1 m
  on m.incident_id=proof.maintenance_id
  and m.owner_id=proof.owner_id and m.source_ref=proof.source_ref
  and m.independent_frozen_test_receipt_sha256=proof.case_specific_ci_receipt_sha256
 where proof.shift_id=p_shift_id and proof.owner_id=v.owner_id
  and proof.source_ref=v.source_ref),false),
 'scoped_maintenance_case_ci_receipts',
 coalesce((
  select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
   'maintenance_id',proof.maintenance_id,
   'source_ref',proof.source_ref,
   'github_run_id',proof.github_run_id,
   'case_specific_ci_receipt_sha256',proof.case_specific_ci_receipt_sha256,
   'frozen_source_red_verified',true,
   'corrected_code_green_verified',true,
   'repair_installed',false,
   'original_job_completed',false
  ) order by proof.maintenance_id)
  from reality_internal.owner_maintenance_independent_case_ci_v1 proof
  join reality_internal.owner_internal_maintenance_jobs_v1 m
   on m.incident_id=proof.maintenance_id and m.owner_id=proof.owner_id
   and m.source_ref=proof.source_ref and m.claimed_shift_id=p_shift_id
   and m.independent_frozen_test_receipt_sha256=proof.case_specific_ci_receipt_sha256
  where proof.owner_id=v.owner_id and proof.shift_id=p_shift_id
   and v_warrant.state='ACTIVE'
   and exists(select 1 from pg_catalog.jsonb_array_elements(
    case when pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
    then v_warrant.source_scope else '[]'::jsonb end) scope(entry)
    where scope.entry->>'maintenance_id'=proof.maintenance_id::text
     and scope.entry->>'source_ref'=proof.source_ref)
 ),'[]'::jsonb),
 'maintenance_source_epoch_status',v_epoch.epoch_status,
 'maintenance_source_epoch_receipt_sha256',v_epoch.receipt_sha256,
 'next_action',CASE
  WHEN v_epoch.epoch_status='SOURCE_EPOCH_CHANGED_REQUALIFICATION_REQUIRED'
   THEN 'REQUALIFY_CHANGED_MAINTENANCE_SOURCE_BEFORE_CI'
  WHEN v_epoch.epoch_status='SOURCE_EPOCH_ATTESTED_EXECUTABLE_RED_REQUIRED'
   AND EXISTS (
    SELECT 1 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
    JOIN pg_catalog.jsonb_array_elements(
     CASE WHEN pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
      THEN v_warrant.source_scope ELSE '[]'::jsonb END
    ) scope(entry)
     ON scope.entry->>'maintenance_id'=m.incident_id::text
     AND scope.entry->>'source_ref'=m.source_ref
     AND scope.entry->>'origin_shift_id'=m.origin_shift_id::text
     AND scope.entry->>'independent_review_receipt_sha256'=m.independent_review_receipt_sha256
    WHERE m.owner_id=v.owner_id AND m.claimed_shift_id=p_shift_id
     AND m.source_ref=v.source_ref AND (p_work IS NULL OR m.incident_id=p_maintenance)
     AND m.maintenance_kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'
     AND m.independent_review_status='NO_ORIGINAL_ADMISSION_CONFIRMED'
     AND m.original_customer_work_id IS NULL
     AND m.independent_frozen_test_receipt_sha256 IS NULL
     AND m.original_job_completed=false AND m.production_changed=false
     AND NOT EXISTS (
      SELECT 1 FROM reality_internal.governed_employee_original_claims_v1 c
      WHERE c.owner_id=m.owner_id
       AND c.source_ref=m.source_ref
       AND c.shift_id IN(m.origin_shift_id,p_shift_id))
   )
   THEN 'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI'
  WHEN v_epoch.epoch_status='SOURCE_EPOCH_ATTESTED_EXECUTABLE_RED_REQUIRED'
   THEN 'RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED'
  WHEN v_review.final_receipt_sha256 IS NOT NULL THEN
  'CASE_SPECIFIC_CI_RED_AND_EXACT_ORIGINAL_EXECUTION_AUTHORITY_REQUIRED'
  WHEN v_staged.staging_receipt_sha256 IS NOT NULL THEN
  'SIGNED_INDEPENDENT_GITHUB_REVIEW_AND_ORIGINAL_AUTHORITY_REQUIRED'
  ELSE 'ORIGINAL_GOVERNANCE_AND_SOURCE_QUALIFICATION_REQUIRED' END,
 'independent_final_receipt_id',v_receipt.receipt_id,
 'independent_final_receipt_verified',
  coalesce(v_receipt.outcome='SUCCEEDED' AND
   v_receipt.final_evidence_sha256~'^sha256:[a-f0-9]{64}$',false),
 'original_job_completed',coalesce(v_receipt.outcome='SUCCEEDED' AND
   v_receipt.final_evidence_sha256~'^sha256:[a-f0-9]{64}$',false),
 'new_job_created',false,'installation_authorized',false,
 'production_changed',false,'read_only',true);
END $function$;

CREATE OR REPLACE FUNCTION reality_internal.stage_original_lineage_packet_scoped_v1(p_shift_id uuid,p_original_work_id text,p_source text,p_maintenance uuid,p_event uuid,p_run uuid,p_lease uuid,p_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v record;
 v_gate jsonb;
 v_bound jsonb;
 v_evidence jsonb;
 v_sha text;
 v_row reality_internal.signed_original_lineage_packets_v1%rowtype;
 v_count integer;
begin
 if current_user<>'service_role' or p_shift_id is null
    or p_original_work_id is null
    or p_original_work_id !~ '^work:[a-f0-9]{32}$'
 then raise exception 'SIGNED_ORIGINAL_LINEAGE_SIGNED_SERVICE_SCOPE_REQUIRED'; end if;

 IF p_source IS NOT NULL OR p_maintenance IS NOT NULL THEN
  v_bound:=reality_internal.read_signed_original_lineage_wake_scope_v1(p_event,p_run,p_lease,p_sha);
  IF NOT coalesce(v_bound @> pg_catalog.jsonb_build_object('shift_id',p_shift_id,'original_work_id',p_original_work_id,
   'source_ref',p_source,'existing_maintenance_id',p_maintenance),false) THEN RETURN NULL; END IF;
 END IF;
 v_gate:=reality_internal.read_original_postmaintenance_gate_scoped_v1(p_shift_id,
  CASE WHEN p_source IS NOT NULL THEN p_original_work_id END,p_source,p_maintenance);
 if v_gate->>'status'<>'EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE'
   or v_gate->>'warrant_mode'<>'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   or v_gate->>'original_work_id'<>p_original_work_id
   or v_gate->>'next_action'<>'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI'
   or v_gate->>'canonical_owner_business_original_missing'<>'true'
   or v_gate->>'case_specific_maintenance_ci_red_attested'<>'false'
   or v_gate->>'original_job_completed'<>'false'
   or v_gate->>'installation_authorized'<>'false'
   or v_gate->>'production_changed'<>'false'
   or v_gate->>'read_only'<>'true'
 then return jsonb_build_object(
  'status','ORIGINAL_LINEAGE_NOT_ELIGIBLE_FOR_EVIDENCE_ONLY_PACKET',
  'shift_id',p_shift_id,'original_work_id',p_original_work_id,
  'source_bound',false,'customer_original_verified',false,
  'original_job_completed',false,'installation_authorized',false,
  'production_changed',false,'new_shift_started',false);
 end if;

 -- The actual PR-review claim is read directly from the SAME source,
 -- not imported from another incident on this owner's shift.
 select s.owner_id,s.plan_fingerprint,o.original_work_id,o.claim_id,
   o.source_ref,o.source_proof_sha256,o.phase,
   t.proof_sha256 as shift_proof_sha256,t.step_index,
   m.incident_id as maintenance_id,m.origin_shift_id,
   m.independent_review_receipt_sha256,
   m.independent_review_status,m.original_customer_work_id,
   h.handoff_receipt_sha256,
   h.independent_baseline_receipt_sha256,
   h.independent_diagnostic_receipt_sha256,
   h.source_epoch_receipt_sha256,
   w.source_scope
 into v
 from reality_internal.governed_employee_shifts_v1 s
 join reality_internal.governed_employee_completion_warrants_v1 w
   on w.shift_id=s.shift_id and w.owner_id=s.owner_id
   and w.plan_fingerprint=s.plan_fingerprint
 join reality_internal.riley_pr_review_originals_v1 o
   on o.shift_id=s.shift_id and o.owner_id=s.owner_id
 join reality_internal.governed_employee_shift_steps_v1 t
   on t.shift_id=s.shift_id and t.source_ref=o.source_ref
   and t.step_index between 2 and 5
 join reality_internal.owner_internal_maintenance_jobs_v1 m
   on m.owner_id=s.owner_id and m.claimed_shift_id=s.shift_id
   and m.source_ref=o.source_ref
 join reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
   on h.owner_id=s.owner_id and h.shift_id=s.shift_id
   and h.maintenance_id=m.incident_id and h.source_ref=o.source_ref
   and h.existing_original_work_id=o.original_work_id
 where s.shift_id=p_shift_id
   and s.owner_id=(v_gate->>'owner_id')::uuid
   and s.status='AWAITING_EXACT_ORIGINAL_WORK'
   and s.authorized_at is not null and s.closed_at is null
   and s.planned_end_at='infinity'::timestamptz
   and o.original_work_id=p_original_work_id
   and (p_source is null or (o.source_ref=p_source and m.incident_id=p_maintenance
     and m.origin_shift_id=h.origin_shift_id))
   and o.phase='BLOCKED'
   and o.claim_id is not null
   and t.state='SOURCE_CHECKED' and t.source_status='OPEN_PULL_REQUEST'
   and w.state='ACTIVE'
   and w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   and m.independent_review_status='NO_ORIGINAL_ADMISSION_CONFIRMED'
   and m.original_customer_work_id is null
   and m.independent_frozen_test_receipt_sha256 is null
   and m.original_job_completed=false and m.production_changed=false
   and h.original_job_completed=false and h.installation_authorized=false
   and h.production_changed=false
   and o.source_ref=v_gate->>'source_ref'
   and o.source_ref~'^https://github[.]com/[^/]+/[^/]+/pull/[1-9][0-9]*$'
   and o.source_proof_sha256=t.proof_sha256
   and o.source_proof_sha256~'^sha256:[a-f0-9]{64}$'
   and m.independent_review_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   and h.handoff_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   and h.independent_baseline_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   and h.independent_diagnostic_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   and h.source_epoch_receipt_sha256=
       v_gate->>'maintenance_source_epoch_receipt_sha256'
   and exists(
     select 1 from pg_catalog.jsonb_array_elements(
       case when jsonb_typeof(w.source_scope)='array'
        then w.source_scope else '[]'::jsonb end
     ) as scope(entry)
     where scope.entry->>'source_ref'=o.source_ref
       and scope.entry->>'maintenance_id'=m.incident_id::text
       and scope.entry->>'origin_shift_id'=m.origin_shift_id::text
       and scope.entry->>'independent_review_receipt_sha256'=
           m.independent_review_receipt_sha256)
   and not exists (
    select 1 from reality_internal.governed_employee_original_claims_v1 c
    where c.owner_id=s.owner_id and c.source_ref=o.source_ref
      and c.shift_id in(m.origin_shift_id,p_shift_id))
   and not exists(
    select 1 from reality_internal.governed_original_independent_final_receipts_v1 f
    where f.owner_id=s.owner_id and f.shift_id=p_shift_id
      and f.original_work_id=o.original_work_id)
 limit 1;
 if not found then
   return jsonb_build_object(
    'status','ORIGINAL_LINEAGE_INDEPENDENT_SOURCE_JOIN_NOT_VERIFIED',
    'shift_id',p_shift_id,'original_work_id',p_original_work_id,
    'source_bound',false,'customer_original_verified',false,
    'original_job_completed',false,'installation_authorized',false,
    'production_changed',false,'new_shift_started',false);
 end if;
 -- A silently duplicated claim would make the original identity ambiguous.
 select count(*)::int into v_count
 from reality_internal.riley_pr_review_originals_v1 o
 where o.shift_id=p_shift_id and o.owner_id=v.owner_id
   and o.original_work_id=p_original_work_id;
 if v_count<>1 then
   raise exception 'SIGNED_ORIGINAL_LINEAGE_AMBIGUOUS_ORIGINAL_CLAIM';
 end if;
 v_evidence:=jsonb_build_object(
   'schema','reality-signed-original-lineage-packet-v1',
   'owner_id',v.owner_id,'shift_id',p_shift_id,
   'original_work_id',v.original_work_id,'source_ref',v.source_ref,
   'source_claim_id',v.claim_id,
   'source_proof_sha256',v.source_proof_sha256,
   'shift_source_proof_sha256',v.shift_proof_sha256,
   'source_step_index',v.step_index,
   'maintenance_id',v.maintenance_id,'origin_shift_id',v.origin_shift_id,
   'independent_origin_review_receipt_sha256',
     v.independent_review_receipt_sha256,
   'maintenance_handoff_receipt_sha256',v.handoff_receipt_sha256,
   'independent_baseline_receipt_sha256',
     v.independent_baseline_receipt_sha256,
   'independent_diagnostic_receipt_sha256',
     v.independent_diagnostic_receipt_sha256,
   'source_epoch_receipt_sha256',v.source_epoch_receipt_sha256,
   'continuity_event_id',v_gate->>'independent_final_receipt_id',
   'evidence_stage','SOURCE_CLAIM_BOUND_CUSTOMER_ORIGINAL_UNADMITTED',
   'missing_evidence','CANONICAL_CUSTOMER_BUSINESS_ORIGINAL_AND_ACCEPTANCE',
   'required_independent_review',
    'DISTINCT_REVIEWER_CONFIRMS_EXACT_SOURCE_CLAIM_HASH_AND_CUSTOMER_ORIGINAL',
   'next_action','VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI',
   'customer_job_claim_created',false,
   'installation_authorized',false,'original_job_completed',false,
   'production_changed',false,'new_shift_started',false
 );
 v_sha:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
     pg_catalog.convert_to(v_evidence::text,'UTF8')),'hex');
 insert into reality_internal.signed_original_lineage_packets_v1 (
  owner_id,shift_id,original_work_id,source_ref,source_claim_id,
  maintenance_id,evidence,evidence_sha256,state
 ) values(
  v.owner_id,p_shift_id,v.original_work_id,v.source_ref,v.claim_id,
  v.maintenance_id,v_evidence,v_sha,
  'EVIDENCE_BOUND_CUSTOMER_ORIGINAL_UNADMITTED'
 ) on conflict (shift_id,original_work_id,source_ref,source_claim_id)
   do nothing;
 select * into v_row
 from reality_internal.signed_original_lineage_packets_v1
 where shift_id=p_shift_id and original_work_id=p_original_work_id
   and source_ref=v.source_ref and source_claim_id=v.claim_id;
 if v_row.packet_id is null or v_row.owner_id<>v.owner_id
   or v_row.maintenance_id<>v.maintenance_id
   or v_row.evidence_sha256<>v_sha
   or v_row.evidence<>v_evidence
   or v_row.state<>'EVIDENCE_BOUND_CUSTOMER_ORIGINAL_UNADMITTED'
   or v_row.original_customer_claim_admitted
   or v_row.canonical_customer_original_verified
   or v_row.independent_final_receipt_verified
   or v_row.installation_authorized
   or v_row.production_changed
 then raise exception 'SIGNED_ORIGINAL_LINEAGE_IMMUTABLE_RECEIPT_DRIFT'; end if;
 return jsonb_build_object(
  'status','SIGNED_ORIGINAL_LINEAGE_EVIDENCE_PACKET_DURABLE',
  'packet_id',v_row.packet_id,'owner_id',v_row.owner_id,
  'shift_id',v_row.shift_id,'original_work_id',v_row.original_work_id,
  'source_ref',v_row.source_ref,'source_claim_id',v_row.source_claim_id,
  'maintenance_id',v_row.maintenance_id,
  'evidence_sha256',v_row.evidence_sha256,
  'source_bound',true,'customer_original_verified',false,
  'original_claim_admitted',false,'independent_final_receipt_verified',false,
  'next_action','VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI',
  'independent_review_required',true,'read_only_for_execution',true,
  'original_job_completed',false,'installation_authorized',false,
  'production_changed',false,'new_shift_started',false);
end $function$;

CREATE OR REPLACE FUNCTION reality_internal.read_original_lineage_packet_scoped_v1(p_owner_id uuid,p_shift uuid,p_work text,p_source text,p_root uuid,p_maintenance uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v record; v_source record; v_warrant record; v_universe record; v_hash text;
begin
 if current_user<>'service_role' or p_owner_id is null then
   raise exception 'ORIGINAL_LINEAGE_READ_SERVICE_OWNER_REQUIRED'; end if;
 select h.* into v
 from reality_internal.signed_original_lineage_packets_v1 h
 join reality_internal.governed_employee_shifts_v1 s
 on s.shift_id=h.shift_id and s.owner_id=h.owner_id
 where h.owner_id=p_owner_id and s.closed_at is null
   and s.status in ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
   and (p_shift is null or (h.shift_id=p_shift and h.original_work_id=p_work and h.source_ref=p_source
     and h.maintenance_id=p_maintenance
     and (select count(*) from reality_internal.signed_original_lineage_packets_v1 exact
      where exact.owner_id=p_owner_id and exact.shift_id=p_shift and exact.original_work_id=p_work
       and exact.source_ref=p_source and exact.maintenance_id=p_maintenance)=1))
 order by h.created_at desc limit 1;
 if not found then return jsonb_build_object(
   'status','NO_SIGNED_ORIGINAL_LINEAGE_PACKET',
   'owner_id',p_owner_id,'packet_verified',false,
   'original_job_completed',false,'installation_authorized',false,
   'production_changed',false); end if;
 v_hash:='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(v.evidence::text,'UTF8')),'hex');
 -- Revalidate exact original and maintenance source. Evidence is durable,
 -- but the existence of a customer original must be checked separately.
 select o.claim_id,o.source_proof_sha256,m.independent_review_receipt_sha256,
   m.original_customer_work_id,m.origin_shift_id,
   h.handoff_receipt_sha256,h.source_epoch_receipt_sha256,
   t.proof_sha256 as shift_proof_sha256
 into v_source
 from reality_internal.riley_pr_review_originals_v1 o
 join reality_internal.owner_internal_maintenance_jobs_v1 m
   on m.owner_id=o.owner_id and m.claimed_shift_id=o.shift_id
   and m.source_ref=o.source_ref and m.incident_id=v.maintenance_id
 join reality_internal.owner_maintenance_signed_repair_handoffs_v1 h
   on h.maintenance_id=m.incident_id and h.owner_id=o.owner_id
   and h.shift_id=o.shift_id and h.source_ref=o.source_ref
 join reality_internal.governed_employee_shift_steps_v1 t
   on t.shift_id=o.shift_id and t.source_ref=o.source_ref
 where o.owner_id=v.owner_id and o.shift_id=v.shift_id
   and o.original_work_id=v.original_work_id
   and o.source_ref=v.source_ref and o.claim_id=v.source_claim_id
   and h.existing_original_work_id=v.original_work_id
 limit 1;
 select w.source_scope,w.state into v_warrant
 from reality_internal.governed_employee_completion_warrants_v1 w
 where w.shift_id=v.shift_id and w.owner_id=v.owner_id
   and w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS';
 if v_hash<>v.evidence_sha256 or v_source.claim_id is null
  or v_source.source_proof_sha256<>v.evidence->>'source_proof_sha256'
  or v_source.shift_proof_sha256<>v.evidence->>'shift_source_proof_sha256'
  or v_source.handoff_receipt_sha256<>v.evidence->>'maintenance_handoff_receipt_sha256'
  or v_source.source_epoch_receipt_sha256<>v.evidence->>'source_epoch_receipt_sha256'
  or v_source.independent_review_receipt_sha256<>
     v.evidence->>'independent_origin_review_receipt_sha256'
  or v_warrant.state<>'ACTIVE'
  or not exists(
   select 1 from pg_catalog.jsonb_array_elements(
    case when pg_catalog.jsonb_typeof(v_warrant.source_scope)='array'
    then v_warrant.source_scope else '[]'::jsonb end) scope(entry)
   where scope.entry->>'source_ref'=v.source_ref
     and scope.entry->>'maintenance_id'=v.maintenance_id::text
     and scope.entry->>'origin_shift_id'=v_source.origin_shift_id::text
     and scope.entry->>'independent_review_receipt_sha256'=
       v_source.independent_review_receipt_sha256)
 then return jsonb_build_object(
  'status','SIGNED_ORIGINAL_LINEAGE_PACKET_SOURCE_DRIFT',
  'owner_id',p_owner_id,'packet_verified',false,
  'original_job_completed',false,'installation_authorized',false,
  'production_changed',false); end if;
 -- Rejoin the already recorded owner/shift/original Continuity/Universe
 -- observation from the real ledger. This event says the original is
 -- UNFINISHED; it is never accepted as customer business-work authority.
 select e.event_id,e.continuity_root_id,e.worldline_id into v_universe
 from public.universe_events e
 where e.entity_type='work' and e.event_kind='WORK'
  and e.epistemic_status='VERIFIED'
   and (p_shift is null or e.continuity_root_id=p_root)
  and e.payload->>'owner_id'=v.owner_id::text
  and e.payload->>'shift_id'=v.shift_id::text
  and e.payload->>'original_work_id'=v.original_work_id
  and e.payload->>'original_source_ref'=v.source_ref
  and e.payload->>'verified_fact'='CURRENT_ORIGINAL_REMAINS_UNFINISHED'
  and e.payload->>'original_job_completed'='false'
  and e.payload->>'production_changed'='false'
  and e.payload->>'signed_maintenance_step'=
    'NEXT_SIGNED_ORIGINAL_OBLIGATION_RECONCILED'
  and e.provenance->>'authoritative_source'=
    'service_role_existing_signed_shift'
 order by e.created_at desc limit 1;
 if v_universe.event_id is null or v_universe.continuity_root_id is null
 then return jsonb_build_object(
  'status','SIGNED_ORIGINAL_LINEAGE_CONTINUITY_OBSERVATION_UNVERIFIED',
  'owner_id',p_owner_id,'packet_verified',false,
  'original_job_completed',false,'installation_authorized',false,
  'production_changed',false); end if;
 return jsonb_build_object(
  'status','SIGNED_ORIGINAL_LINEAGE_EVIDENCE_INDEPENDENTLY_READ',
  'packet_id',v.packet_id,'owner_id',v.owner_id,
  'shift_id',v.shift_id,'original_work_id',v.original_work_id,
  'source_ref',v.source_ref,'source_claim_id',v.source_claim_id,
  'maintenance_id',v.maintenance_id,
  'evidence_sha256',v.evidence_sha256,
  'packet_verified',true,'customer_original_verified',false,
  'continuity_observation_verified',true,
  'continuity_event_id',v_universe.event_id,
  'continuity_root_id',v_universe.continuity_root_id,
  'continuity_worldline_id',v_universe.worldline_id,
  'continuity_fact','CURRENT_ORIGINAL_REMAINS_UNFINISHED',
  'canonical_customer_original_present',v_source.original_customer_work_id is not null,
  'next_action','VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI',
  'independent_review_required',true,'original_claim_admitted',false,
  'original_job_completed',false,'installation_authorized',false,
  'production_changed',false,'new_shift_started',false);
end $function$;

REVOKE ALL ON FUNCTION reality_internal.read_original_postmaintenance_gate_scoped_v1(uuid,text,text,uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION reality_internal.stage_original_lineage_packet_scoped_v1(uuid,text,text,uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION reality_internal.read_original_lineage_packet_scoped_v1(uuid,uuid,text,text,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_original_postmaintenance_gate_scoped_v1(uuid,text,text,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION reality_internal.stage_original_lineage_packet_scoped_v1(uuid,text,text,uuid,uuid,uuid,uuid,text) TO service_role;
GRANT EXECUTE ON FUNCTION reality_internal.read_original_lineage_packet_scoped_v1(uuid,uuid,text,text,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_same_original_postmaintenance_gate_v1(p_shift_id uuid)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $legacy$
 SELECT reality_internal.read_original_postmaintenance_gate_scoped_v1(p_shift_id,NULL,NULL,NULL)
$legacy$;
CREATE OR REPLACE FUNCTION public.reality_stage_signed_original_lineage_packet_v1(p_shift_id uuid,p_original_work_id text)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $legacy$
 SELECT reality_internal.stage_original_lineage_packet_scoped_v1(p_shift_id,p_original_work_id,NULL,NULL,NULL,NULL,NULL,NULL)
$legacy$;
CREATE OR REPLACE FUNCTION public.reality_read_owner_original_lineage_packet_v1(p_owner_id uuid)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $legacy$
 SELECT reality_internal.read_original_lineage_packet_scoped_v1(p_owner_id,NULL,NULL,NULL,NULL,NULL)
$legacy$;

-- Return only the exact original frozen into a signed event and independently
-- observed preview release. Both public RPCs below recheck this native boundary.
CREATE OR REPLACE FUNCTION reality_internal.read_signed_original_lineage_wake_scope_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_sha text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $scope$
DECLARE e record; g jsonb; gate jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'ORIGINAL_LINEAGE_SERVICE_REQUIRED'; END IF;
 SELECT ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,
  ev.continuity_revision,ev.source_receipt_sha256,a.runtime_scope,
  (a.runtime_scope->>'maintenance_id')::uuid AS maintenance_id,
  (a.runtime_scope->>'continuity_root_id')::uuid AS root_id
 INTO STRICT e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.state='CLAIMED_ONCE' AND a.release_sha=p_sha
  AND a.capability_key='VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI'
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=ev.owner_id AND s.shift_id=ev.shift_id
  AND s.plan_fingerprint=a.runtime_scope->>'plan_fingerprint' AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.worker_run_id=p_run AND w.worker_lease_id=p_lease AND w.release_claim_id=a.claim_id
  AND w.running_release_sha=p_sha AND w.running_release_ref=a.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
  AND a.capability_key=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_run AND run.status='STARTED'
  AND run.finished_at IS NULL AND run.started_at>=l.claimed_at
 WHERE ev.event_id=p_event AND ev.governed_wake_worker_run_id=p_run AND ev.state='SHADOW_PENDING'
  AND ev.governed_wake_nonce IS NOT NULL AND ev.governed_wake_request_id IS NOT NULL
  AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action=a.capability_key
  AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||ev.continuity_revision::text||'|'||
   ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
  AND a.runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW","original_lineage_only":true,"diagnostic_only":false,
   "production_changed":false,"child_execution_enabled":false,"parent_delivery_enabled":false,
   "independent_gateway_ci_verified":true,"independent_qualification_branch_verified":true}'::jsonb
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('owner_id',ev.owner_id,'shift_id',ev.shift_id,
    'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,'qualifier_receipt_sha256',ev.source_receipt_sha256,
    'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 n
   WHERE n.scheduled_alias=a.scheduled_alias AND n.claim_id<>a.claim_id AND n.provider_alias_observed_at>=a.provider_alias_observed_at);
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(e.shift_id);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED',
   'owner_id',e.owner_id,'shift_id',e.shift_id,'continuity_root_id',e.root_id,'continuity_head_sha256',e.continuity_head_sha256,
   'revision',e.continuity_revision,'worldline_parent_links_verified',true,'unverified_handoffs',0,
   'execution_authorized',false,'production_changed',false),false)
 OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'obligations') h WHERE
   h @> pg_catalog.jsonb_build_object('original_work_id',e.original_work_id,'source_ref',e.source_ref,
    'continuity_identity_verified',true,'qualifier_digest_verified',true,'source_proof_verified',true,
    'independent_original_outcome_verified',false))<>1 THEN RETURN NULL;END IF;
 gate:=reality_internal.read_original_postmaintenance_gate_scoped_v1(e.shift_id,e.original_work_id,e.source_ref,e.maintenance_id);
 IF NOT coalesce(gate @> pg_catalog.jsonb_build_object('owner_id',e.owner_id,'shift_id',e.shift_id,
  'original_work_id',e.original_work_id,'source_ref',e.source_ref,'existing_maintenance_id',e.maintenance_id,
  'status','EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE','read_only',true,
  'warrant_mode','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS','canonical_owner_business_original_missing',true,
  'next_action','VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI','case_specific_maintenance_ci_red_attested',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 THEN RETURN NULL;END IF;
 RETURN gate||pg_catalog.jsonb_build_object('event_id',p_event,'worker_run_id',p_run,'lease_id',p_lease,'release_sha',p_sha,
  'continuity_root_id',e.root_id,'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'qualifier_receipt_sha256',e.source_receipt_sha256,'execution_authorized',false);
EXCEPTION WHEN NO_DATA_FOUND OR TOO_MANY_ROWS OR invalid_text_representation THEN RETURN NULL;
END $scope$;
REVOKE ALL ON FUNCTION reality_internal.read_signed_original_lineage_wake_scope_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_signed_original_lineage_wake_scope_v1(uuid,uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_read_exact_signed_original_lineage_scope_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $read$
 SELECT reality_internal.read_signed_original_lineage_wake_scope_v1(p_event,p_run,p_lease,p_sha)
$read$;
CREATE OR REPLACE FUNCTION public.reality_read_exact_signed_original_lineage_packet_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $read$
DECLARE g jsonb;
BEGIN
 g:=reality_internal.read_signed_original_lineage_wake_scope_v1(p_event,p_run,p_lease,p_sha);
 IF g IS NULL OR (SELECT count(*) FROM reality_internal.signed_original_lineage_packets_v1 p
  WHERE p.owner_id=(g->>'owner_id')::uuid AND p.shift_id=(g->>'shift_id')::uuid AND p.original_work_id=g->>'original_work_id'
   AND p.source_ref=g->>'source_ref' AND p.maintenance_id=(g->>'existing_maintenance_id')::uuid)>1 THEN RETURN NULL; END IF;
 RETURN reality_internal.read_original_lineage_packet_scoped_v1((g->>'owner_id')::uuid,(g->>'shift_id')::uuid,
  g->>'original_work_id',g->>'source_ref',(g->>'continuity_root_id')::uuid,(g->>'existing_maintenance_id')::uuid);
END $read$;
CREATE OR REPLACE FUNCTION public.reality_stage_exact_signed_original_lineage_packet_v1(p_event uuid,p_run uuid,p_lease uuid,p_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $write$
DECLARE g jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'ORIGINAL_LINEAGE_SERVICE_REQUIRED'; END IF;
 -- Lock only mutable authority/lease rows; no grant on immutable receipts.
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
 WHERE ev.event_id=p_event AND ev.governed_wake_worker_run_id=p_run AND w.state='ACTIVE'
  AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 FOR UPDATE OF ev,l,w;
 IF NOT FOUND THEN RETURN NULL; END IF;
 g:=reality_internal.read_signed_original_lineage_wake_scope_v1(p_event,p_run,p_lease,p_sha);
 IF g IS NULL THEN RETURN NULL; END IF;
 RETURN reality_internal.stage_original_lineage_packet_scoped_v1((g->>'shift_id')::uuid,g->>'original_work_id',
  g->>'source_ref',(g->>'existing_maintenance_id')::uuid,p_event,p_run,p_lease,p_sha);
END $write$;
REVOKE ALL ON FUNCTION public.reality_read_exact_signed_original_lineage_scope_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_signed_original_lineage_scope_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_read_exact_signed_original_lineage_packet_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_signed_original_lineage_packet_v1(uuid,uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.reality_stage_exact_signed_original_lineage_packet_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_stage_exact_signed_original_lineage_packet_v1(uuid,uuid,uuid,text) TO service_role;
