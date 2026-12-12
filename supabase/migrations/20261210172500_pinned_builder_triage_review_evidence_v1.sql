-- Benchmark candidate: read a completed triage observation by its exact
-- event and signed receipt. This does not claim independent review, verify
-- the provider anew, qualify a correction, or let an older incident win.
CREATE OR REPLACE FUNCTION public.reality_read_pinned_builder_triage_review_evidence_v1(
 p_triage_event_id uuid,p_investigation_receipt_sha256 text,
 p_review_event_id uuid DEFAULT NULL,p_review_worker_run_id uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $review_evidence$
DECLARE result jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_triage_event_id IS NULL
  OR (p_review_event_id IS NULL)<>(p_review_worker_run_id IS NULL)
  OR coalesce(p_investigation_receipt_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL;END IF;
 SELECT pg_catalog.jsonb_build_object(
  'status','EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY',
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
  'source_ref',e.source_ref,'incident_id',i.incident_id,'continuity_root_id',a.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'triage_event_id',e.event_id,'triage_worker_run_id',run.run_id,
  'investigation_receipt_sha256',p_investigation_receipt_sha256,'receipt_rechecked_in_ledger',true,
  'pinned_release_sha',obs->>'pinned_release_sha','source_tree_sha',obs->>'source_tree_sha',
  'worker_source_blob_sha',obs->>'worker_source_blob_sha','source_bytes',obs->'source_bytes',
  'read_only',true,'review_authorized_by_reader',false,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false) INTO STRICT result
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=e.governed_wake_worker_run_id
  AND run.status='COMPLETED' AND run.finished_at IS NOT NULL AND run.worker_stage='BUILDER_FAILURE_TRIAGE_RESPONSE_PUBLICATION'
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=run.run_id
  AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND e.signal_next_action=ANY(w.registered_capabilities)
  AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND run.started_at>=l.claimed_at
  AND l.released_at>=run.finished_at AND run.finished_at<=l.lease_expires_at
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.release_sha=w.running_release_sha AND a.release_ref=w.running_release_ref
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.state='CLAIMED_ONCE'
  AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_at<=w.recorded_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,'builder_failure_triage_v1',true,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'builder_failure_receipt_sha256',e.source_receipt_sha256,
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
  AND a.runtime_scope->>'continuity_root_id'~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.owner_id=e.owner_id AND i.shift_id=e.shift_id
  AND i.incident_id::text=a.runtime_scope->>'builder_failure_incident_id'
  AND i.investigation_receipt_sha256=p_investigation_receipt_sha256
  AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND i.investigated_at BETWEEN run.started_at AND run.finished_at
 JOIN reality_internal.owner_internal_maintenance_jobs_v1 m ON m.owner_id=e.owner_id AND m.claimed_shift_id=e.shift_id
  AND m.recovery_state='FAILED_PENDING_TRIAGE' AND m.frozen_test_build->>'receipt_sha256'=e.source_receipt_sha256
 CROSS JOIN LATERAL pg_catalog.jsonb_array_elements(m.build_recovery_decisions) d(value)
 CROSS JOIN LATERAL (SELECT d.value->'observation' AS obs) src
 WHERE e.event_id=p_triage_event_id AND e.state='SHADOW_OBSERVED'
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND e.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY'
  AND e.governed_wake_request_id IS NOT NULL AND e.governed_wake_nonce IS NOT NULL
  AND d.value @> pg_catalog.jsonb_build_object('incident_id',i.incident_id,'receipt_sha256',p_investigation_receipt_sha256,
   'prior_receipt_sha256',e.source_receipt_sha256,'authority_receipt_sha256',e.previous_receipt_sha256,
   'strategy','INDEPENDENT_SOURCE_PROOF_REVIEW_REQUIRED_NO_REPLAY','state','SOURCE_PROOF_RECORDED',
   'reentry_authorized',false,'original_job_completed',false,'installation_authorized',false,'production_changed',false)
  AND p_investigation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to((d.value-'receipt_sha256')::text,'UTF8')),'hex')
  AND obs @> pg_catalog.jsonb_build_object('event_id',e.event_id,'worker_run_id',run.run_id,'shift_id',e.shift_id,
   'maintenance_id',m.incident_id,'failure_receipt_sha256',e.source_receipt_sha256,
   'source_read_only',true,'execution_authorized',false,'replay_authorized',false,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false)
  AND obs->>'pinned_release_sha'~'^[a-f0-9]{40}$' AND obs->>'source_tree_sha'~'^[a-f0-9]{40}$'
  AND obs->>'worker_source_blob_sha'~'^[a-f0-9]{40}$'
  AND CASE WHEN obs->>'source_bytes'~'^[0-9]{4,6}$' THEN (obs->>'source_bytes')::int BETWEEN 1000 AND 393216 ELSE false END
  AND ((p_review_event_id IS NULL AND NOT EXISTS(
   SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=i.incident_id))
   OR (p_review_event_id IS NOT NULL AND (SELECT count(*) FROM reality_internal.shift_continuity_independent_reviews_v1 r
    JOIN reality_internal.final_loop_resume_events_v1 next ON next.event_id=r.review_event_id
     AND next.owner_id=e.owner_id AND next.shift_id=e.shift_id AND next.original_work_id=e.original_work_id
     AND next.source_ref=e.source_ref AND next.source_receipt_sha256=p_investigation_receipt_sha256
     AND next.continuity_head_sha256=r.continuity_head_sha256 AND next.state='SHADOW_PENDING'
     AND next.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
     AND next.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND next.governed_wake_worker_run_id=p_review_worker_run_id
    JOIN reality_internal.signed_worker_actual_runs_v1 review_run ON review_run.run_id=p_review_worker_run_id
     AND review_run.run_id<>run.run_id AND review_run.status='STARTED' AND review_run.finished_at IS NULL
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 review_wake
     ON review_wake.worker_run_id=review_run.run_id AND review_wake.owner_id=e.owner_id AND review_wake.shift_id=e.shift_id
      AND review_wake.release_claim_id=next.release_continuation_claim_id
      AND review_wake.operating_lane='NORMAL_SIGNED_SHIFT' AND next.signal_next_action=ANY(review_wake.registered_capabilities)
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 review_lease ON review_lease.claim_id=review_wake.worker_lease_id
     AND review_lease.worker_key='preview-governed-employee-shift-worker' AND review_lease.released_at IS NULL
     AND review_lease.lease_expires_at>pg_catalog.statement_timestamp() AND review_run.started_at>=review_lease.claimed_at
    JOIN reality_internal.governed_worker_release_approvals_v1 review_release ON review_release.claim_id=review_wake.release_claim_id
     AND review_release.release_sha=review_wake.running_release_sha AND review_release.release_ref=review_wake.running_release_ref
     AND review_release.owner_id=e.owner_id AND review_release.shift_id=e.shift_id
     AND review_release.state='CLAIMED_ONCE' AND review_release.provider_alias_observed_at>=review_release.claimed_at
     AND review_release.provider_alias_observed_deployment_id=review_release.runtime_scope->>'target_deployment_id'
     AND review_release.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,
      'diagnostic_review_continuation_v1',true,'pinned_builder_triage_event_id',p_triage_event_id,
      'pinned_builder_investigation_receipt_sha256',p_investigation_receipt_sha256,
      'original_work_id',e.original_work_id,'source_ref',e.source_ref,
      'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',next.continuity_head_sha256,
      'continuity_revision',next.continuity_revision,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
    WHERE r.incident_id=i.incident_id AND r.status='REVIEW_CLAIMED' AND r.review_event_id=p_review_event_id
     AND r.worker_run_id=p_review_worker_run_id AND r.investigation_receipt_sha256=p_investigation_receipt_sha256
     AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 other
      WHERE other.incident_id=r.incident_id AND other.status<>'REVIEW_CLAIMED'))=1));
 RETURN result;
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $review_evidence$;
REVOKE ALL ON FUNCTION public.reality_read_pinned_builder_triage_review_evidence_v1(uuid,text,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_pinned_builder_triage_review_evidence_v1(uuid,text,uuid,uuid) TO service_role;

-- Read the terminal form of the existing pinned review into qualification.
-- A historical pin names the diagnosed input, not the current source target.
CREATE OR REPLACE FUNCTION reality_internal.read_completed_pinned_builder_review_input_v1(
 p_owner uuid,p_shift uuid,p_work text,p_source text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $completed_review$
 WITH eligible AS (
  SELECT pg_catalog.jsonb_build_object(
   'schema','reality-qualifier-independent-diagnostic-input-v1',
   'status','PINNED_HISTORICAL_SOURCE_REOBSERVED',
   'owner_id',r.owner_id,'shift_id',r.shift_id,'original_work_id',r.original_work_id,'source_ref',r.source_ref,
   'incident_id',r.incident_id,'review_event_id',e.event_id,'review_worker_run_id',run.run_id,
   'review_receipt_sha256',r.receipt_sha256,'investigation_receipt_sha256',r.investigation_receipt_sha256,
   'historical_source_head_sha',r.source_head_sha,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY',
   'historical_source_verified',true,'current_execution_target_qualified',false,'read_only',true,
   'root_cause_verified',false,'execution_authorized',false,'installation_authorized',false,
   'replay_authorized',false,'original_job_completed',false,'production_changed',false) AS proof
  FROM reality_internal.shift_continuity_independent_reviews_v1 r
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.incident_id=r.incident_id
   AND i.owner_id=r.owner_id AND i.shift_id=r.shift_id AND i.investigation_receipt_sha256=r.investigation_receipt_sha256
  JOIN reality_internal.final_loop_resume_events_v1 e ON e.event_id=r.review_event_id
   AND e.owner_id=r.owner_id AND e.shift_id=r.shift_id AND e.original_work_id=r.original_work_id
   AND e.source_ref=r.source_ref AND e.continuity_head_sha256=r.continuity_head_sha256
   AND e.source_receipt_sha256=r.investigation_receipt_sha256 AND e.previous_receipt_sha256=r.investigation_receipt_sha256
   AND e.state='SHADOW_OBSERVED' AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
   AND e.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
   AND e.governed_wake_worker_run_id=r.worker_run_id AND e.governed_wake_request_id IS NOT NULL AND e.governed_wake_nonce IS NOT NULL
   AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||
    e.continuity_revision::text||'|'||e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
  JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=r.worker_run_id
   AND run.status='COMPLETED' AND run.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION'
   AND run.finished_at>=r.completed_at AND r.completed_at>=run.started_at
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=run.run_id
   AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
   AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND e.signal_next_action=ANY(w.registered_capabilities)
   AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
   AND l.worker_key='preview-governed-employee-shift-worker' AND run.started_at>=l.claimed_at
   AND run.finished_at<=l.lease_expires_at AND (l.released_at IS NULL OR l.released_at>=run.finished_at)
  JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
   AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=w.running_release_sha
   AND a.release_ref=w.running_release_ref AND a.state='CLAIMED_ONCE'
   AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND a.provider_alias_observed_at>=a.claimed_at
   AND a.provider_alias_observed_at<=run.started_at
   AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
   AND a.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,'diagnostic_review_continuation_v1',true,
    'diagnostic_incident_id',r.incident_id,'diagnostic_evidence_sha256',r.investigation_receipt_sha256,
    'pinned_builder_investigation_receipt_sha256',r.investigation_receipt_sha256,
    'original_work_id',e.original_work_id,'source_ref',e.source_ref,
    'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
    'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
  WHERE current_user IN ('postgres','service_role')
   AND r.owner_id=p_owner AND r.shift_id=p_shift AND r.original_work_id=p_work AND r.source_ref=p_source
   AND r.status='PINNED_HISTORICAL_SOURCE_REOBSERVED' AND r.source_head_sha=r.frozen_source_head_sha
   AND r.source_head_sha~'^[a-f0-9]{40}$' AND r.current_provider_sha256~'^sha256:[a-f0-9]{64}$'
   AND r.independent_verdict @> pg_catalog.jsonb_build_object('schema','reality-pinned-builder-triage-review-receipt-v1',
    'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
    'incident_id',r.incident_id,'claim_id',r.claim_id,'review_event_id',e.event_id,'review_worker_run_id',run.run_id,
    'triage_event_id',a.runtime_scope->>'pinned_builder_triage_event_id',
    'investigation_receipt_sha256',r.investigation_receipt_sha256,'pinned_release_sha',r.source_head_sha,
    'provider_proof_sha256',r.current_provider_sha256,'continuity_root_id',a.runtime_scope->>'continuity_root_id',
    'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
    'historical_source_verified',true,'current_execution_target_qualified',false,
    'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
    'original_job_completed',false,'production_changed',false)
   AND r.independent_verdict->>'triage_worker_run_id'<>run.run_id::text
   AND r.receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(r.independent_verdict::text,'UTF8')),'hex')
 )
 SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(proof)->0 ELSE NULL END FROM eligible
$completed_review$;
REVOKE ALL ON FUNCTION reality_internal.read_completed_pinned_builder_review_input_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_completed_pinned_builder_review_input_v1(uuid,uuid,text,text) TO service_role;

-- Find the one saved triage receipt for the current canonical shift. Reuse
-- the exact reader above; finding a receipt never grants review authority.
CREATE OR REPLACE FUNCTION public.reality_read_current_pinned_builder_triage_review_v1(p_shift_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $current_triage$
DECLARE p jsonb; result jsonb; matches bigint; scanned bigint;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_shift_id IS NULL THEN RETURN NULL; END IF;
 p:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 IF NOT coalesce(p @> '{"status":"FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING",
  "read_only":true,"independent_owner_scope_verified":true,"owner_acceptance_verified":false,
  "execution_authorized":false,"installation_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb,false)
  OR p->>'shift_id' IS DISTINCT FROM p_shift_id::text
  OR pg_catalog.jsonb_typeof(p->'jobs') IS DISTINCT FROM 'array'
 THEN RETURN NULL; END IF;
 WITH saved AS MATERIALIZED (
  SELECT e.event_id,i.investigation_receipt_sha256
  FROM reality_internal.final_loop_resume_events_v1 e
  JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
   AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id
  JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.incident_id::text=a.runtime_scope->>'builder_failure_incident_id'
   AND i.owner_id=e.owner_id AND i.shift_id=e.shift_id
   AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  WHERE e.shift_id=p_shift_id AND e.owner_id::text=p->>'owner_id' AND e.state='SHADOW_OBSERVED'
   AND e.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY'
   AND e.continuity_head_sha256=p->>'continuity_head_sha256' AND e.continuity_revision::text=p->>'revision'
  LIMIT 5
 ), verified AS MATERIALIZED (
  SELECT public.reality_read_pinned_builder_triage_review_evidence_v1(s.event_id,s.investigation_receipt_sha256) AS proof
  FROM saved s WHERE (SELECT count(*) FROM saved)<5
 )
 SELECT count(*),(SELECT count(*) FROM saved),pg_catalog.jsonb_agg(v.proof||pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','diagnostic_only',true,'plan_fingerprint',p->>'plan_fingerprint',
  'diagnostic_incident_id',v.proof->'incident_id','diagnostic_evidence_sha256',v.proof->'investigation_receipt_sha256',
  'qualifier_receipt_sha256',q.reconciliation_receipt_sha256,'pinned_builder_triage_event_id',v.proof->'triage_event_id',
  'pinned_builder_investigation_receipt_sha256',v.proof->'investigation_receipt_sha256',
  'unresolved_proof_gates',q.reconciliation_snapshot->'unsatisfied_gates',
  'signal_integrity_state','INDETERMINATE_MISSING_EVIDENCE'))->0
 INTO matches,scanned,result
 FROM verified v JOIN reality_internal.owner_continuity_qualification_routes_v1 q
  ON q.owner_id::text=v.proof->>'owner_id' AND q.source_ref=v.proof->>'source_ref'
  AND q.intake_family='SIGNED_SHIFT_SOURCE'
  AND q.reconciliation_snapshot->>'shift_id'=p_shift_id::text
  AND q.reconciliation_snapshot->>'original_candidate_work_id'=v.proof->>'original_work_id'
  AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
 WHERE v.proof->>'continuity_root_id'=p->>'continuity_root_id'
  AND (SELECT count(*) FROM pg_catalog.jsonb_array_elements(p->'jobs') j
   WHERE j->>'original_work_id'=v.proof->>'original_work_id' AND j->>'source_ref'=v.proof->>'source_ref'
    AND j @> '{"source_phase":"BLOCKED","independent_source_proof_verified":true}'::jsonb)=1;
 IF matches=1 THEN RETURN result;END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status',CASE WHEN matches=0 AND scanned<5 THEN 'NO_CURRENT_PINNED_TRIAGE_REVIEW' ELSE 'AMBIGUOUS_PINNED_TRIAGE_REVIEW' END,
  'owner_id',p->'owner_id','shift_id',p_shift_id,'read_only',true,'execution_authorized',false);
END $current_triage$;
REVOKE ALL ON FUNCTION public.reality_read_current_pinned_builder_triage_review_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_current_pinned_builder_triage_review_v1(uuid) TO service_role;

-- Extend the existing automatic preparation reader after its standing-grant
-- validation. The existing notifier still owns dispatch, its one-use marker
-- and signed message. No new trigger or activation authority is installed.
DO $wire_saved_triage_preparation$
DECLARE f text; u text;
BEGIN
 IF pg_catalog.to_regprocedure('reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid)'::regprocedure);
  IF strpos(f,'PINNED_TRIAGE_REVIEW_FROM_SAVED_RECEIPT')=0 THEN
   u:=pg_catalog.replace(f,$old$ IF pg_catalog.to_regprocedure('public.reality_read_current_saved_builder_triage_release_evidence_v1(uuid)') IS NOT NULL THEN$old$,
$new$ -- PINNED_TRIAGE_REVIEW_FROM_SAVED_RECEIPT
 IF a.runtime_scope->>'builder_failure_triage_v1'='true' THEN
  d:=public.reality_read_current_pinned_builder_triage_review_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object(
    'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
    'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
    'plan_fingerprint',w.plan_fingerprint,'continuity_root_id',a.runtime_scope->>'continuity_root_id',
    'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
    'diagnostic_incident_id',a.runtime_scope->>'builder_failure_incident_id',
    'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,
    'replay_authorized',false,'original_job_completed',false,'production_changed',false),false)
   OR d->>'pinned_builder_investigation_receipt_sha256' IS DISTINCT FROM d->>'diagnostic_evidence_sha256'
   OR a.runtime_scope->>'builder_failure_authority_sha256' IS DISTINCT FROM g->>'grant_receipt_sha256'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.event_id::text=d->>'pinned_builder_triage_event_id' AND e.release_continuation_claim_id=a.claim_id
     AND e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.state='SHADOW_OBSERVED')
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 r
    WHERE r.owner_id=a.owner_id AND r.shift_id=a.shift_id AND r.scheduled_alias=a.scheduled_alias
     AND r.runtime_scope->>'pinned_builder_triage_event_id'=d->>'pinned_builder_triage_event_id'
     AND r.runtime_scope->>'pinned_builder_investigation_receipt_sha256'=d->>'pinned_builder_investigation_receipt_sha256'
     AND ((r.state='PREPARED' AND r.expires_at>pg_catalog.clock_timestamp()) OR r.state='CLAIMED_ONCE'))
  THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'investigation_receipt_sha256',d->>'pinned_builder_investigation_receipt_sha256',
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 IF pg_catalog.to_regprocedure('public.reality_read_current_saved_builder_triage_release_evidence_v1(uuid)') IS NOT NULL THEN$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_TRIAGE_PREPARATION_BASELINE_CHANGED'; END IF;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text)'::regprocedure);
  IF strpos(f,'''pinned_builder_triage_event_id''')=0 THEN
   -- The existing signature already binds investigation_receipt_sha256.
   -- Forward the exact event identity from the recomputed qualified receipt.
   u:=pg_catalog.replace(f,$old$evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only'$old$,
$new$evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256',
   'pinned_builder_triage_event_id',d->'pinned_builder_triage_event_id',
   'pinned_builder_investigation_receipt_sha256',d->'pinned_builder_investigation_receipt_sha256','preparation_only'$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_TRIAGE_TRANSPORT_BASELINE_CHANGED'; END IF;
   EXECUTE u;
  END IF;
 END IF;
END $wire_saved_triage_preparation$;

-- Restore this review receipt at the older activation notifier's existing
-- evidence gate. The same packet, grant, controller and one-use claim still
-- govern activation; the saved evidence is not an authorization.
DO $wire_saved_triage_activation$
DECLARE f text; u text;
BEGIN
 IF pg_catalog.to_regprocedure('reality_internal.notify_qualified_benchmark_activation_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.notify_qualified_benchmark_activation_v1(uuid)'::regprocedure);
  IF strpos(f,$marker$WHEN a.runtime_scope ? 'pinned_builder_triage_event_id'$marker$)=0 THEN
   u:=pg_catalog.replace(f,$old$ OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
 AND (i.phase='DETECTED' OR (i.phase='BLOCKED_NEEDS_EVIDENCE' AND failed_retry_current) OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint)->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC')))$old$,
$new$ OR NOT (CASE WHEN a.runtime_scope ? 'pinned_builder_triage_event_id' OR a.runtime_scope ? 'pinned_builder_investigation_receipt_sha256'
 THEN a.runtime_scope->>'diagnostic_review_continuation_v1' IS NOT DISTINCT FROM 'true'
  AND a.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND a.runtime_scope->>'builder_failure_triage_v1' IS DISTINCT FROM 'true'
  AND coalesce(public.reality_read_current_pinned_builder_triage_review_v1(a.shift_id) @> pg_catalog.jsonb_build_object(
   'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
   'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
   'plan_fingerprint',a.runtime_scope->>'plan_fingerprint','continuity_root_id',a.runtime_scope->>'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
   'qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256',
   'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
   'pinned_builder_triage_event_id',a.runtime_scope->>'pinned_builder_triage_event_id',
   'pinned_builder_investigation_receipt_sha256',a.runtime_scope->>'pinned_builder_investigation_receipt_sha256',
   'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)

 ELSE EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
 AND (i.phase='DETECTED' OR (i.phase='BLOCKED_NEEDS_EVIDENCE' AND failed_retry_current) OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint)->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC')))
 END)$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_TRIAGE_ACTIVATION_BASELINE_CHANGED'; END IF;
   EXECUTE u;
  END IF;
 END IF;
END $wire_saved_triage_activation$;

-- Restore the deployed predecessors of the canonical signed handoff.
-- Only the pinned-review branch changes; worker selection, provider
-- observation, scope, condition locking and one-use delivery stay in place.
DO $restore_pinned_review_wake$
DECLARE f text; u text; changed text;
BEGIN
 IF pg_catalog.to_regprocedure('reality_internal.read_qualifier_diagnostic_release_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.read_qualifier_diagnostic_release_v1(uuid)'::regprocedure);
  IF strpos(f,$marker$d->>'pinned_builder_triage_event_id'$marker$)=0 THEN
   u:=pg_catalog.replace(f,$old$ d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'plan_fingerprint',a.runtime_scope->>'plan_fingerprint','continuity_root_id',a.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',a.runtime_scope->'continuity_revision',
  'qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 THEN RETURN NULL;END IF;
$old$,$new$ IF a.runtime_scope ? 'pinned_builder_triage_event_id' OR a.runtime_scope ? 'pinned_builder_investigation_receipt_sha256' THEN
  IF a.runtime_scope->>'diagnostic_review_continuation_v1' IS DISTINCT FROM 'true'
   OR a.runtime_scope->>'diagnostic_test_preparation_v1'='true'
   OR a.runtime_scope->>'builder_failure_triage_v1'='true' THEN RETURN NULL;END IF;
  d:=public.reality_read_current_pinned_builder_triage_review_v1(a.shift_id);
 ELSE
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
 END IF;
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'plan_fingerprint',a.runtime_scope->>'plan_fingerprint','continuity_root_id',a.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',a.runtime_scope->'continuity_revision',
  'qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256',
  'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false),false)
 THEN RETURN NULL;END IF;
 IF d->>'pinned_builder_triage_event_id' IS DISTINCT FROM a.runtime_scope->>'pinned_builder_triage_event_id'
  OR d->>'pinned_builder_investigation_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'pinned_builder_investigation_receipt_sha256'
  OR ((d ? 'pinned_builder_triage_event_id') AND a.runtime_scope->>'diagnostic_review_continuation_v1' IS DISTINCT FROM 'true')
 THEN RETURN NULL;END IF;
$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_REVIEW_READ_QUALIFIER_DIAGNOSTIC_RELEASE_V1_BASELINE_CHANGED'; END IF;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('reality_internal.stage_final_loop_independent_investigation_review_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.stage_final_loop_independent_investigation_review_v1(uuid)'::regprocedure);
  IF strpos(f,$marker$PINNED_BUILDER_TRIAGE_DIAGNOSTIC$marker$)=0 THEN
   u:=pg_catalog.replace(f,$old$  IF reality_internal.read_qualifier_diagnostic_release_v1(a.claim_id) IS NULL THEN RETURN NULL;END IF;
  evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
  IF evidence->>'evidence_kind' IS DISTINCT FROM 'QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
   OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
   OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
   THEN RETURN NULL;END IF;
  SELECT c.* INTO sub FROM reality_internal.final_loop_resume_conditions_v1 c
   WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.original_work_id=a.runtime_scope->>'original_work_id' AND c.source_ref=a.runtime_scope->>'source_ref'
    AND c.condition_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
    AND c.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
    AND c.continuity_revision::text=a.runtime_scope->>'continuity_revision' AND c.state='SUSPENDED'
    AND c.subscribed_receipt_sha256=evidence->>'qualifier_receipt_sha256'
$old$,$new$  successor:=reality_internal.read_qualifier_diagnostic_release_v1(a.claim_id);
  IF successor IS NULL THEN RETURN NULL;END IF;
  IF successor ? 'pinned_builder_triage_event_id' THEN
   evidence:=public.reality_read_pinned_builder_triage_review_evidence_v1(
    (successor->>'pinned_builder_triage_event_id')::uuid,successor->>'pinned_builder_investigation_receipt_sha256');
   IF evidence IS NULL OR pg_catalog.jsonb_typeof(successor->'unresolved_proof_gates') IS DISTINCT FROM 'array'
   THEN RETURN NULL;END IF;
   evidence:=evidence||pg_catalog.jsonb_build_object('evidence_kind','PINNED_BUILDER_TRIAGE_DIAGNOSTIC',
    'qualifier_receipt_sha256',successor->'qualifier_receipt_sha256',
    'review_predecessor_receipt_sha256',successor->'diagnostic_evidence_sha256',
    'unresolved_proof_gates',successor->'unresolved_proof_gates');
  ELSE
  evidence:=reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint);
  END IF;
  IF evidence IS NULL OR evidence->>'evidence_kind' NOT IN ('QUALIFIER_ARCHITECTURE_DIAGNOSTIC','PINNED_BUILDER_TRIAGE_DIAGNOSTIC')
   OR evidence->>'incident_id' IS DISTINCT FROM a.runtime_scope->>'diagnostic_incident_id'
   OR evidence->>'review_predecessor_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'diagnostic_evidence_sha256'
   THEN RETURN NULL;END IF;
  SELECT c.* INTO sub FROM reality_internal.final_loop_resume_conditions_v1 c
   WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id
    AND c.original_work_id=a.runtime_scope->>'original_work_id' AND c.source_ref=a.runtime_scope->>'source_ref'
    AND c.condition_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
    AND c.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
    AND c.continuity_revision::text=a.runtime_scope->>'continuity_revision' AND c.state='SUSPENDED'
    AND (c.subscribed_receipt_sha256=evidence->>'qualifier_receipt_sha256'
     OR (evidence->>'evidence_kind'='PINNED_BUILDER_TRIAGE_DIAGNOSTIC'
      -- The fresh signed release and the exact completed triage were already
      -- independently rechecked above. The old condition is only an anchor;
      -- its observed event is not current evidence or proof of execution.
      AND evidence->>'receipt_rechecked_in_ledger'='true'
      AND evidence->>'triage_event_id'=a.runtime_scope->>'pinned_builder_triage_event_id'
      AND evidence->>'investigation_receipt_sha256'=a.runtime_scope->>'pinned_builder_investigation_receipt_sha256'
      AND evidence->>'continuity_root_id'=a.runtime_scope->>'continuity_root_id'
      AND c.next_qualified_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
      AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 old
       WHERE old.owner_id=c.owner_id AND old.shift_id=c.shift_id AND old.original_work_id=c.original_work_id
        AND old.source_ref=c.source_ref AND old.signal_kind=c.condition_kind
        AND old.signal_next_action=c.next_qualified_action AND old.state='SHADOW_OBSERVED' AND old.observed_at IS NOT NULL
        AND old.previous_receipt_sha256=c.subscribed_receipt_sha256 AND old.continuity_revision=c.continuity_revision
        AND old.continuity_head_sha256=c.continuity_head_sha256)
      AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 active
       WHERE active.owner_id=c.owner_id AND active.shift_id=c.shift_id AND active.original_work_id=c.original_work_id
        AND active.signal_kind=c.condition_kind AND active.state='SHADOW_PENDING')))
$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_REVIEW_STAGE_FINAL_LOOP_INDEPENDENT_INVESTIGATION_REVIEW_V1_BASELINE_CHANGED'; END IF;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('reality_internal.notify_final_loop_governed_trigger_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure);
  IF strpos(f,$marker$Consumed triage is not requeued$marker$)=0 THEN
   u:=pg_catalog.replace(f,$old$   diagnostic_event:=reality_internal.stage_watchdog_saved_builder_triage_v1();
   IF diagnostic_event IS NULL THEN RETURN NULL;END IF;
  ELSIF diagnostic.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   diagnostic_event:=reality_internal.stage_diagnostic_test_preparation_v1(release_claim);
  ELSE
   IF diagnostic.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
    diagnostic_event:=reality_internal.stage_final_loop_independent_investigation_review_v1(diagnostic.request_id);
   END IF;
   IF diagnostic_event IS NULL THEN
    diagnostic_event:=reality_internal.stage_qualifier_diagnostic_event_v1(release_claim);
   END IF;
  END IF;
$old$,$new$   diagnostic_event:=reality_internal.stage_watchdog_saved_builder_triage_v1();
   IF diagnostic_event IS NULL THEN
    -- Consumed triage is not requeued. Only the existing exact review
    -- preparation reader and notifier can advance it.
    IF pg_catalog.to_regprocedure('reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL
     AND pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
     triage_review:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(diagnostic.request_id);
     IF coalesce(triage_review @> pg_catalog.jsonb_build_object(
       'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','prior_request_id',diagnostic.request_id,
       'owner_id',diagnostic.owner_id,'shift_id',diagnostic.shift_id,
       'original_work_id',diagnostic.runtime_scope->>'original_work_id','source_ref',diagnostic.runtime_scope->>'source_ref',
       'read_only',true,'replay_authorized',false,'execution_authorized',false,'installation_authorized',false),false)
      AND coalesce(triage_review->>'pinned_builder_triage_event_id','')~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
      AND coalesce(triage_review->>'pinned_builder_investigation_receipt_sha256','')~'^sha256:[a-f0-9]{64}$'
      AND triage_review->>'pinned_builder_investigation_receipt_sha256'=triage_review->>'investigation_receipt_sha256' THEN
      PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(diagnostic.request_id);
     END IF;
    END IF;
    RETURN NULL;
   END IF;
  ELSIF diagnostic.runtime_scope->>'diagnostic_test_preparation_v1'='true' THEN
   diagnostic_event:=reality_internal.stage_diagnostic_test_preparation_v1(release_claim);
  ELSE
   IF diagnostic.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
    diagnostic_event:=reality_internal.stage_final_loop_independent_investigation_review_v1(diagnostic.request_id);
   END IF;
   IF diagnostic_event IS NULL AND NOT (diagnostic.runtime_scope ? 'pinned_builder_triage_event_id') THEN
    diagnostic_event:=reality_internal.stage_qualifier_diagnostic_event_v1(release_claim);
   END IF;
  END IF;
  IF diagnostic_event IS NULL AND diagnostic.runtime_scope ? 'pinned_builder_triage_event_id' THEN RETURN NULL;END IF;
$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_REVIEW_NOTIFY_FINAL_LOOP_GOVERNED_TRIGGER_V1_BASELINE_CHANGED'; END IF;
   changed:=pg_catalog.replace(u,$old$activation_result jsonb; delivery_recovery jsonb;$old$,$new$activation_result jsonb; delivery_recovery jsonb; triage_review jsonb;$new$);
   IF changed=u THEN RAISE EXCEPTION 'PINNED_REVIEW_NOTIFIER_DECLARATION_CHANGED'; END IF;
   u:=changed;
   EXECUTE u;
  END IF;
 END IF;
END $restore_pinned_review_wake$;

-- Carry the same signed wake through the already deployed review RPCs.
-- The verifier is separate from the triage worker and writes only a
-- non-authorizing historical-source verdict for the exact leased review.
DO $restore_pinned_review_worker$
DECLARE f text; u text; changed text; status_guard text;
BEGIN
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_constraint WHERE conrelid=pg_catalog.to_regclass('reality_internal.shift_continuity_independent_reviews_v1')
   AND conname='shift_continuity_independent_reviews_v1_status_check') THEN
  SELECT pg_catalog.pg_get_constraintdef(oid) INTO status_guard FROM pg_catalog.pg_constraint
   WHERE conrelid=pg_catalog.to_regclass('reality_internal.shift_continuity_independent_reviews_v1')
   AND conname='shift_continuity_independent_reviews_v1_status_check';
  IF strpos(status_guard,'''PINNED_HISTORICAL_SOURCE_REOBSERVED''')=0 THEN
   IF status_guard IS DISTINCT FROM $guard$CHECK ((status = ANY (ARRAY['REVIEW_CLAIMED'::text, 'SOURCE_CHANGED_NEEDS_FROZEN_TEST'::text, 'SOURCE_MATCHED_NEEDS_FROZEN_TEST'::text, 'PROVIDER_PROOF_UNAVAILABLE'::text])))$guard$
   THEN RAISE EXCEPTION 'PINNED_REVIEW_STATUS_BASELINE_CHANGED'; END IF;
   ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
    DROP CONSTRAINT shift_continuity_independent_reviews_v1_status_check,
    ADD CONSTRAINT shift_continuity_independent_reviews_v1_status_check CHECK(status IN
      ('REVIEW_CLAIMED','SOURCE_CHANGED_NEEDS_FROZEN_TEST','SOURCE_MATCHED_NEEDS_FROZEN_TEST','PROVIDER_PROOF_UNAVAILABLE','PINNED_HISTORICAL_SOURCE_REOBSERVED'));
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure);
  IF strpos(f,$marker$pinned_builder_review_only$marker$)=0 THEN
   u:=pg_catalog.replace(f,$old$   IF FOUND THEN
    evidence:=reality_internal.read_final_loop_verified_investigation_v1(p_owner_id,p_shift_id,
     claimed_event.original_work_id,claimed_event.source_ref,claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
    IF evidence->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC'
     AND evidence->>'investigation_receipt_sha256'=claimed_event.source_receipt_sha256
     AND evidence->>'review_predecessor_receipt_sha256'=claimed_event.previous_receipt_sha256
     AND evidence->>'investigation_worker_run_id'<>p_worker_run_id::text
     AND reality_internal.read_qualifier_diagnostic_release_v1(claimed_event.release_continuation_claim_id) IS NOT NULL THEN
     UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker_run_id
      WHERE event_id=p_event_id AND governed_wake_worker_run_id IS NULL;
     GET DIAGNOSTICS n=ROW_COUNT;
     IF n=1 THEN independent_review_only:=true;
      ledger_context:=pg_catalog.jsonb_build_object('maintenance_diagnostic_review',true,'owner_id',p_owner_id,
       'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
       'investigation_receipt_sha256',claimed_event.source_receipt_sha256,'replay_authorized',false,'installation_authorized',false);
     END IF;
    END IF;
   END IF;
$old$,$new$   IF FOUND THEN
    evidence:=reality_internal.read_qualifier_diagnostic_release_v1(claimed_event.release_continuation_claim_id);
    IF evidence ? 'pinned_builder_triage_event_id' THEN
     evidence:=public.reality_read_pinned_builder_triage_review_evidence_v1(
      (evidence->>'pinned_builder_triage_event_id')::uuid,evidence->>'pinned_builder_investigation_receipt_sha256');
     evidence:=evidence||pg_catalog.jsonb_build_object('evidence_kind','PINNED_BUILDER_TRIAGE_DIAGNOSTIC',
      'investigation_worker_run_id',evidence->'triage_worker_run_id','review_predecessor_receipt_sha256',evidence->'investigation_receipt_sha256');
    ELSE
     evidence:=reality_internal.read_final_loop_verified_investigation_v1(p_owner_id,p_shift_id,
      claimed_event.original_work_id,claimed_event.source_ref,claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
    END IF;
    IF evidence->>'evidence_kind' IN ('QUALIFIER_ARCHITECTURE_DIAGNOSTIC','PINNED_BUILDER_TRIAGE_DIAGNOSTIC')
     AND evidence->>'investigation_receipt_sha256'=claimed_event.source_receipt_sha256
     AND evidence->>'review_predecessor_receipt_sha256'=claimed_event.previous_receipt_sha256
     AND evidence->>'investigation_worker_run_id'<>p_worker_run_id::text
     AND reality_internal.read_qualifier_diagnostic_release_v1(claimed_event.release_continuation_claim_id) IS NOT NULL THEN
     UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker_run_id
      WHERE event_id=p_event_id AND governed_wake_worker_run_id IS NULL;
     GET DIAGNOSTICS n=ROW_COUNT;
     IF n=1 THEN independent_review_only:=true;
      ledger_context:=pg_catalog.jsonb_build_object('maintenance_diagnostic_review',true,'owner_id',p_owner_id,
       'pinned_builder_review_only',evidence->>'evidence_kind'='PINNED_BUILDER_TRIAGE_DIAGNOSTIC',
       'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
       'investigation_receipt_sha256',claimed_event.source_receipt_sha256,'replay_authorized',false,'installation_authorized',false);
     END IF;
    END IF;
   END IF;
$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_REVIEW_WORKER_BASELINE_CHANGED: reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'; END IF;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('public.reality_claim_shift_continuity_independent_review_v1(uuid,uuid,uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('public.reality_claim_shift_continuity_independent_review_v1(uuid,uuid,uuid)'::regprocedure);
  IF strpos(f,$marker$SIGNED_CONTINUITY_PINNED_BUILDER_REVIEW_CLAIMED$marker$)=0 THEN
   u:=pg_catalog.replace(f,$old$ evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);$old$,$new$ IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.claim_id=e.release_continuation_claim_id AND a.runtime_scope ? 'pinned_builder_triage_event_id') THEN
  s:=reality_internal.read_qualifier_diagnostic_release_v1(e.release_continuation_claim_id);
  IF s IS NULL OR s->>'pinned_builder_investigation_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
   OR e.previous_receipt_sha256 IS DISTINCT FROM s->>'diagnostic_evidence_sha256'
   OR s->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
   OR s->>'continuity_revision' IS DISTINCT FROM e.continuity_revision::text
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
    JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
    WHERE w.worker_run_id=p_worker_run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     AND w.release_claim_id=e.release_continuation_claim_id AND w.running_release_sha=s->>'release_sha'
     AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.started_at>=l.claimed_at)
  THEN RAISE EXCEPTION 'PINNED_TRIAGE_REVIEW_CLAIM_SCOPE_UNVERIFIED';END IF;
  evidence:=public.reality_read_pinned_builder_triage_review_evidence_v1(
   (s->>'pinned_builder_triage_event_id')::uuid,e.source_receipt_sha256);
  IF evidence IS NULL OR evidence->>'triage_worker_run_id'=p_worker_run_id::text
   OR evidence->>'owner_id' IS DISTINCT FROM e.owner_id::text OR evidence->>'shift_id' IS DISTINCT FROM e.shift_id::text
   OR evidence->>'original_work_id' IS DISTINCT FROM e.original_work_id OR evidence->>'source_ref' IS DISTINCT FROM e.source_ref
   OR evidence->>'continuity_root_id' IS DISTINCT FROM s->>'continuity_root_id'
  THEN RAISE EXCEPTION 'PINNED_TRIAGE_REVIEW_LEDGER_SCOPE_UNVERIFIED';END IF;
  SELECT inc.* INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
   WHERE inc.incident_id=(evidence->>'incident_id')::uuid AND inc.owner_id=e.owner_id AND inc.shift_id=e.shift_id
    AND inc.qualified_job_id IS NULL AND inc.independent_reviewer IS NOT NULL AND inc.reviewer_function_id IS NOT NULL
    AND inc.reviewer_function_id<>inc.assigned_function_id
    AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 prior WHERE prior.incident_id=inc.incident_id)
   FOR UPDATE OF inc;
  IF NOT FOUND THEN RAISE EXCEPTION 'PINNED_TRIAGE_REVIEWER_OR_CLAIM_UNAVAILABLE';END IF;
  v_id:=pg_catalog.gen_random_uuid();
  INSERT INTO reality_internal.shift_continuity_independent_reviews_v1(
   incident_id,owner_id,shift_id,qualified_job_id,claim_id,worker_run_id,reviewer,reviewer_function_id,
   source_ref,previously_reviewed_sha256,investigation_receipt_sha256,original_work_id,continuity_head_sha256,review_event_id,frozen_source_head_sha)
  VALUES(i.incident_id,e.owner_id,e.shift_id,NULL,v_id,p_worker_run_id,i.independent_reviewer,i.reviewer_function_id,
   e.source_ref,NULL,e.source_receipt_sha256,e.original_work_id,e.continuity_head_sha256,e.event_id,evidence->>'pinned_release_sha');
  RETURN pg_catalog.jsonb_build_object('status','SIGNED_CONTINUITY_PINNED_BUILDER_REVIEW_CLAIMED',
   'incident_id',i.incident_id,'owner_id',e.owner_id,'shift_id',e.shift_id,'job_id',NULL,'claim_id',v_id,
   'worker_run_id',p_worker_run_id,'investigation_worker_run_id',evidence->'triage_worker_run_id','event_id',e.event_id,
   'reviewer',i.independent_reviewer,'reviewer_function_id',i.reviewer_function_id,'source_ref',e.source_ref,
   'original_work_id',e.original_work_id,'continuity_root_id',evidence->'continuity_root_id',
   'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
   'investigation_receipt_sha256',e.source_receipt_sha256,'pinned_builder_source_review',evidence,
   'installation_authorized',false,'execution_authorized',false,'replay_authorized',false,
   'original_job_completed',false,'production_changed',false);
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_REVIEW_WORKER_BASELINE_CHANGED: reality_claim_shift_continuity_independent_review_v1(uuid,uuid,uuid)'; END IF;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('public.reality_record_shift_continuity_independent_review_v1(uuid,uuid,uuid,text,text,timestamptz,uuid,text)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('public.reality_record_shift_continuity_independent_review_v1(uuid,uuid,uuid,text,text,timestamptz,uuid,text)'::regprocedure);
  IF strpos(f,$marker$PINNED_TRIAGE_REVIEW_OUTCOME_CAS_FAILED$marker$)=0 THEN
   u:=pg_catalog.replace(f,$old$ evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);$old$,$new$ SELECT a.runtime_scope INTO pinned FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.claim_id=e.release_continuation_claim_id AND a.runtime_scope ? 'pinned_builder_triage_event_id';
 IF pinned IS NOT NULL THEN
  evidence:=public.reality_read_pinned_builder_triage_review_evidence_v1(
   (pinned->>'pinned_builder_triage_event_id')::uuid,r.investigation_receipt_sha256,p_event_id,p_worker_run_id);
  IF evidence IS NULL OR p_source_head_sha IS DISTINCT FROM evidence->>'pinned_release_sha'
   OR p_source_head_sha IS DISTINCT FROM r.frozen_source_head_sha
   OR p_provider_sha256 IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.concat_ws('|','PINNED_BUILDER_TRIAGE_SOURCE_V1',p_event_id::text,p_worker_run_id::text,
     r.investigation_receipt_sha256,evidence->>'pinned_release_sha',evidence->>'source_tree_sha',
     evidence->>'worker_source_blob_sha',evidence->>'source_bytes'),'UTF8')),'hex')
  THEN RAISE EXCEPTION 'PINNED_TRIAGE_REVIEW_OUTCOME_UNVERIFIED';END IF;
  verdict:=evidence||pg_catalog.jsonb_build_object('schema','reality-pinned-builder-triage-review-receipt-v1',
   'review_event_id',p_event_id,'review_worker_run_id',p_worker_run_id,'claim_id',r.claim_id,
   'provider_proof_sha256',p_provider_sha256,'provider_checked_at',p_checked_at,
   'historical_source_verified',true,'current_execution_target_qualified',false,
   'replay_authorized',false,'new_attempt_authorized',false);
  v_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(verdict::text,'UTF8')),'hex');
  UPDATE reality_internal.shift_continuity_independent_reviews_v1
   SET status='PINNED_HISTORICAL_SOURCE_REOBSERVED',current_provider_sha256=p_provider_sha256,
    provider_checked_at=p_checked_at,source_head_sha=p_source_head_sha,receipt_sha256=v_receipt,
    independent_verdict=verdict,completed_at=pg_catalog.clock_timestamp()
   WHERE incident_id=r.incident_id AND claim_id=r.claim_id AND status='REVIEW_CLAIMED';
  IF NOT FOUND THEN RAISE EXCEPTION 'PINNED_TRIAGE_REVIEW_OUTCOME_CAS_FAILED';END IF;
  UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
   WHERE event_id=p_event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_worker_run_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'PINNED_TRIAGE_REVIEW_EVENT_CAS_FAILED';END IF;
  RETURN verdict||pg_catalog.jsonb_build_object('status','PINNED_HISTORICAL_SOURCE_REOBSERVED',
   'independent_review_receipt_sha256',v_receipt,'independent_review_receipt_recorded',true);
 END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_REVIEW_WORKER_BASELINE_CHANGED: reality_record_shift_continuity_independent_review_v1(uuid,uuid,uuid,text,text,timestamptz,uuid,text)'; END IF;
   changed:=pg_catalog.replace(u,$old$e record; evidence jsonb; verdict jsonb; v_status text; v_receipt text;$old$,$new$e record; evidence jsonb; verdict jsonb; v_status text; v_receipt text; pinned jsonb;$new$);
   IF changed=u THEN RAISE EXCEPTION 'PINNED_REVIEW_RECORDER_DECLARATION_CHANGED'; END IF;
   u:=changed;
   EXECUTE u;
  END IF;
 END IF;
END $restore_pinned_review_worker$;

DO $restore_pinned_review_qualification$
DECLARE f text; u text;
BEGIN
 IF pg_catalog.to_regprocedure('public.reality_read_qualifier_architecture_diagnostic_v1(uuid)') IS NOT NULL
  AND pg_catalog.to_regprocedure('reality_internal.read_qualifier_architecture_recovery_demand_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('public.reality_read_qualifier_architecture_diagnostic_v1(uuid)'::regprocedure);
  IF strpos(f,'EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED')=0 THEN
   u:=pg_catalog.replace(f,$old$ SELECT count(*)::integer,pg_catalog.jsonb_agg(
  pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',$old$,$new$ -- Qualify a source-only successor from a closed, independently verified
 -- review and the already admitted current-source demand. Neither the old
 -- source nor the historical verdict supplies execution authority.
 WITH next_source AS MATERIALIZED (
  SELECT DISTINCT d.owner_id,d.shift_id,d.source_evidence,p.historical
  FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id) d
  CROSS JOIN LATERAL (SELECT reality_internal.read_completed_pinned_builder_review_input_v1(
   d.owner_id,d.shift_id,d.source_evidence->>'original_work_id',d.source_evidence->>'source_ref') historical OFFSET 0) p
  WHERE d.source_evidence->>'diagnostic_scope'='EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY'
   AND d.source_evidence->>'next_qualified_action'='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
   AND p.historical IS NOT NULL
   AND d.source_evidence->>'continuity_root_id'=p.historical->>'continuity_root_id'
   AND d.source_evidence->>'continuity_head_sha256'=p.historical->>'continuity_head_sha256'
   AND d.source_evidence->>'continuity_revision'=p.historical->>'continuity_revision'
   AND d.source_evidence->>'source_head_sha'~'^[a-f0-9]{40}$'
   AND d.source_evidence->>'source_proof_sha256'~'^sha256:[a-f0-9]{64}$'
   AND d.source_evidence->>'qualifier_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
   AND d.source_evidence @> '{"execution_authorized":false,"installation_authorized":false,"replay_authorized":false,"original_job_completed":false,"production_changed":false}'::jsonb
 )
 SELECT count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED',
  'owner_id',owner_id,'shift_id',shift_id,'original_work_id',source_evidence->'original_work_id',
  'source_ref',source_evidence->'source_ref','target_current_source_head_sha',source_evidence->'source_head_sha',
  'target_source_proof_sha256',source_evidence->'source_proof_sha256',
  'continuity_root_id',source_evidence->'continuity_root_id','continuity_head_sha256',source_evidence->'continuity_head_sha256',
  'continuity_revision',historical->'continuity_revision','qualifier_receipt_sha256',source_evidence->'qualifier_receipt_sha256',
  'historical_review_receipt_sha256',historical->'review_receipt_sha256',
  'diagnostic_incident_id',historical->'incident_id','diagnostic_evidence_sha256',historical->'investigation_receipt_sha256',
  'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY','historical_source_verified',true,
  'current_execution_target_qualified',false,'investigation_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'replay_authorized',false,'original_job_completed',false,'production_changed',false,'read_only',true))->0
 INTO n,result FROM next_source;
 IF n=1 THEN RETURN result;END IF;
 IF n>1 THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_PINNED_REVIEW_SCOPE_AMBIGUOUS_NO_REPLAY','execution_authorized',false);END IF;
 SELECT count(*)::integer,pg_catalog.jsonb_agg(
  pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',$new$);
   IF u=f THEN RAISE EXCEPTION 'PINNED_REVIEW_QUALIFIER_BASELINE_CHANGED'; END IF;
   EXECUTE u;
  END IF;
 END IF;
END $restore_pinned_review_qualification$;

ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN IF NOT EXISTS current_source_verification_receipt jsonb;
CREATE OR REPLACE FUNCTION reality_internal.read_exact_current_source_verifier_wake_v1(
 p_event uuid,p_run uuid,p_lease uuid,p_release text,p_claimed boolean)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $source_wake$
 SELECT pg_catalog.jsonb_build_object('event_id',e.event_id,'owner_id',e.owner_id,'shift_id',e.shift_id,
  'original_work_id',e.original_work_id,'source_ref',e.source_ref,
  'continuity_root_id',d.q->>'continuity_root_id','continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'historical_review_receipt_sha256',e.previous_receipt_sha256,
  'historical_review_worker_run_id',h.receipt->>'review_worker_run_id','qualifier_receipt_sha256',e.source_receipt_sha256,
  'target_current_source_head_sha',d.q->>'target_current_source_head_sha','worker_run_id',p_run,
  'worker_lease_id',l.claim_id,'lease_expires_at',l.lease_expires_at,'worker_started_at',r.started_at,
  'source_check_only',true,'investigation_authorized',false,'execution_authorized',false,'replay_authorized',false)
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=p_release AND a.state='CLAIMED_ONCE'
  AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease AND l.released_at IS NULL
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.lease_expires_at>pg_catalog.clock_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_run AND r.status='STARTED' AND r.finished_at IS NULL
  AND r.started_at>=l.claimed_at AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 CROSS JOIN LATERAL (SELECT public.reality_read_qualifier_architecture_diagnostic_v1(e.shift_id) q OFFSET 0) d
 CROSS JOIN LATERAL (SELECT reality_internal.read_completed_pinned_builder_review_input_v1(
  e.owner_id,e.shift_id,e.original_work_id,e.source_ref) receipt OFFSET 0) h
 WHERE current_user='service_role' AND e.event_id=p_event
  AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.signal_next_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'
  AND e.governed_wake_nonce IS NOT NULL AND e.governed_wake_request_id IS NOT NULL
  AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
   e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
  AND h.receipt->>'review_receipt_sha256'=e.previous_receipt_sha256 AND h.receipt->>'review_worker_run_id'<>p_run::text
  AND d.q @> pg_catalog.jsonb_build_object('status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED',
   'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
   'continuity_root_id',h.receipt->>'continuity_root_id','continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'qualifier_receipt_sha256',e.source_receipt_sha256,
   'historical_review_receipt_sha256',e.previous_receipt_sha256,'current_execution_target_qualified',false,
   'investigation_authorized',false,'execution_authorized',false,'installation_authorized',false,'replay_authorized',false)
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('diagnostic_only',true,'current_source_verification_only_v1',true,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'continuity_root_id',d.q->>'continuity_root_id',
   'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
   'qualifier_receipt_sha256',e.source_receipt_sha256,'historical_review_receipt_sha256',e.previous_receipt_sha256,
   'target_current_source_head_sha',d.q->>'target_current_source_head_sha','child_execution_enabled',false,
   'parent_delivery_enabled',false,'production_changed',false)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.claim_id<>a.claim_id AND newer.provider_alias_observed_at>=a.provider_alias_observed_at)
  AND ((NOT p_claimed AND e.state='SHADOW_PENDING' AND e.governed_wake_worker_run_id IS NULL AND e.current_source_verification_receipt IS NULL)
   OR (p_claimed AND e.state IN ('SHADOW_PENDING','SHADOW_OBSERVED') AND e.governed_wake_worker_run_id=p_run AND EXISTS(
    SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    WHERE w.worker_run_id=p_run AND w.worker_lease_id=p_lease AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     AND w.release_claim_id=a.claim_id AND w.running_release_sha=p_release AND w.running_release_ref=a.release_ref
     AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND e.signal_next_action=ANY(w.registered_capabilities)
     AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$')));
$source_wake$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_current_source_verifier_wake_v1(uuid,uuid,uuid,text,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_current_source_verifier_wake_v1(uuid,uuid,uuid,text,boolean) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_settle_exact_current_source_verification_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_release_sha text,p_observation jsonb DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $source_return$
DECLARE ev record; scope jsonb; verdict jsonb; digest text; first_at timestamptz; second_at timestamptz;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SOURCE_VERIFICATION_SERVICE_ONLY';END IF;
 SELECT e.* INTO ev FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event_id AND e.governed_wake_worker_run_id=p_worker_run_id FOR UPDATE OF e,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 scope:=reality_internal.read_exact_current_source_verifier_wake_v1(p_event_id,p_worker_run_id,p_lease_id,p_release_sha,true);
 IF scope IS NULL THEN RETURN NULL;END IF;
 IF p_observation IS NULL THEN
  verdict:=ev.current_source_verification_receipt;
  IF ev.state<>'SHADOW_OBSERVED' OR verdict IS NULL OR verdict->>'receipt_sha256' IS DISTINCT FROM
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((verdict-'receipt_sha256')::text,'UTF8')),'hex')
  THEN RETURN NULL;END IF;
  RETURN verdict||pg_catalog.jsonb_build_object('receipt_independently_reread',true);
 END IF;
 IF ev.state<>'SHADOW_PENDING' OR ev.current_source_verification_receipt IS NOT NULL OR NOT coalesce(
  p_observation @> ((scope-ARRAY['target_current_source_head_sha','lease_expires_at','worker_started_at','source_check_only','event_id','worker_lease_id','historical_review_worker_run_id'])||
   pg_catalog.jsonb_build_object('wake_event_id',p_event_id,'release_sha',p_release_sha,
    'expected_source_head_sha',scope->>'target_current_source_head_sha','independent_source_observation_completed',true,
    'current_execution_target_qualified',false,'canonical_source_receipt_recorded',false,
    'read_only',true,'original_job_completed',false,'installation_authorized',false,'production_changed',false)),false)
  OR coalesce(p_observation->>'observed_source_head_sha','')!~'^[a-f0-9]{40}$'
  OR coalesce(p_observation->>'provider_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR p_observation->>'status' IS DISTINCT FROM (CASE WHEN p_observation->>'observed_source_head_sha'=scope->>'target_current_source_head_sha'
   THEN 'SIGNED_CURRENT_SOURCE_MATCHED_RECEIPT_REQUIRED' ELSE 'SIGNED_CURRENT_SOURCE_CHANGED_RECEIPT_REQUIRED' END)
 THEN RETURN NULL;END IF;
 first_at:=(p_observation->>'first_checked_at')::timestamptz;
 second_at:=(p_observation->>'second_checked_at')::timestamptz;
 IF first_at IS NULL OR second_at IS NULL OR first_at<(scope->>'worker_started_at')::timestamptz
  OR first_at>second_at OR second_at>pg_catalog.clock_timestamp()
  OR pg_catalog.clock_timestamp()>=(scope->>'lease_expires_at')::timestamptz THEN RETURN NULL;END IF;
 verdict:=(scope-ARRAY['lease_expires_at','worker_started_at'])||pg_catalog.jsonb_build_object(
  'status','EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN','release_sha',p_release_sha,
  'observed_source_head_sha',p_observation->>'observed_source_head_sha','provider_proof_sha256',p_observation->>'provider_proof_sha256',
  'first_checked_at',first_at,'second_checked_at',second_at,
  'source_head_matches_qualified_target',p_observation->>'observed_source_head_sha'=scope->>'target_current_source_head_sha',
  'canonical_source_receipt_recorded',true,'current_execution_target_qualified',false,'read_only',true,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(verdict::text,'UTF8')),'hex');
 verdict:=verdict||pg_catalog.jsonb_build_object('receipt_sha256',digest);
 UPDATE reality_internal.final_loop_resume_events_v1 SET current_source_verification_receipt=verdict,
  state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
  AND current_source_verification_receipt IS NULL;
 IF NOT FOUND THEN RETURN NULL;END IF;
 RETURN verdict||pg_catalog.jsonb_build_object('receipt_independently_reread',false);
EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END $source_return$;
REVOKE ALL ON FUNCTION public.reality_settle_exact_current_source_verification_v1(uuid,uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_settle_exact_current_source_verification_v1(uuid,uuid,uuid,text,jsonb) TO service_role;

-- Current-source verification uses the existing leased diagnostic lane.
DO $restore_exact_current_source_wake$
DECLARE f text; u text;
BEGIN
 IF pg_catalog.to_regprocedure('reality_internal.notify_final_loop_governed_trigger_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure);
  IF strpos(f,'VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW')=0 THEN
   u:=pg_catalog.replace(f,$old$  IF triage_release THEN$old$,$new$  IF diagnostic.runtime_scope->>'current_source_verification_only_v1'='true' THEN
   -- This mode is reachable only after separate governed release qualification.
   INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
    source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
    signal_next_action,release_continuation_claim_id)
   SELECT diagnostic.shift_id,diagnostic.owner_id,q.d->>'original_work_id',q.d->>'source_ref','QUALIFIER_DIAGNOSTIC_DEMAND',
    q.d->>'qualifier_receipt_sha256',q.d->>'historical_review_receipt_sha256',
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     diagnostic.shift_id::text||'|'||(q.d->>'original_work_id')||'|'||(q.d->>'continuity_head_sha256')||'|'||
     (q.d->>'continuity_revision')||'|'||(q.d->>'historical_review_receipt_sha256')||'|'||
     (q.d->>'qualifier_receipt_sha256'),'UTF8')),'hex'),
    q.d->>'continuity_head_sha256',(q.d->>'continuity_revision')::bigint,'VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW',release_claim
   FROM (SELECT public.reality_read_qualifier_architecture_diagnostic_v1(diagnostic.shift_id) d OFFSET 0) q
   WHERE q.d @> pg_catalog.jsonb_build_object('status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED',
    'owner_id',diagnostic.owner_id,'shift_id',diagnostic.shift_id,
    'original_work_id',diagnostic.runtime_scope->>'original_work_id','source_ref',diagnostic.runtime_scope->>'source_ref',
    'continuity_root_id',diagnostic.runtime_scope->>'continuity_root_id',
    'continuity_head_sha256',diagnostic.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',diagnostic.runtime_scope->'continuity_revision',
    'qualifier_receipt_sha256',diagnostic.runtime_scope->>'qualifier_receipt_sha256',
    'historical_review_receipt_sha256',diagnostic.runtime_scope->>'historical_review_receipt_sha256',
    'target_current_source_head_sha',diagnostic.runtime_scope->>'target_current_source_head_sha',
    'current_execution_target_qualified',false,'investigation_authorized',false,'execution_authorized',false,
    'installation_authorized',false,'replay_authorized',false)
   AND NOT (q.d ? 'verified_current_source_return')
   AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 prior
    WHERE prior.owner_id=diagnostic.owner_id AND prior.shift_id=diagnostic.shift_id
     AND prior.original_work_id=q.d->>'original_work_id' AND prior.source_ref=q.d->>'source_ref'
     AND (prior.state='SHADOW_PENDING' OR (prior.signal_next_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'
      AND prior.previous_receipt_sha256=q.d->>'historical_review_receipt_sha256'
      AND prior.source_receipt_sha256=q.d->>'qualifier_receipt_sha256')))
   ON CONFLICT DO NOTHING RETURNING event_id INTO diagnostic_event;
   IF diagnostic_event IS NULL THEN RETURN NULL;END IF;
  ELSIF triage_release THEN$new$);
   IF u=f THEN RAISE EXCEPTION 'CURRENT_SOURCE_WAKE_BASELINE_CHANGED';END IF;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'::regprocedure);
  IF strpos(f,'VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW')=0 THEN
   u:=pg_catalog.replace(f,$old$  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
    WHERE ev.event_id=p_event_id AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
      AND ev.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY') THEN$old$,$new$  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
    WHERE ev.event_id=p_event_id AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
     AND ev.signal_next_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW') THEN
   PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 ev
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id AND l.released_at IS NULL
    WHERE ev.event_id=p_event_id AND ev.owner_id=p_owner_id AND ev.shift_id=p_shift_id AND ev.governed_wake_nonce=p_nonce
     AND ev.governed_wake_worker_run_id IS NULL FOR UPDATE OF ev,l;
   IF FOUND THEN
    evidence:=reality_internal.read_exact_current_source_verifier_wake_v1(p_event_id,p_worker_run_id,p_lease_id,p_release_sha,false);
    IF evidence IS NOT NULL THEN
     UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker_run_id
      WHERE event_id=p_event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id IS NULL;
     GET DIAGNOSTICS n=ROW_COUNT;
     IF n=1 THEN ledger_context:=pg_catalog.jsonb_build_object('source_check_only',true,
      'owner_id',p_owner_id,'source_check_scope',evidence,'replay_authorized',false,'installation_authorized',false);END IF;
    END IF;
   END IF;
  ELSIF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 ev
    WHERE ev.event_id=p_event_id AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
      AND ev.signal_next_action='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY') THEN$new$);
   IF u=f THEN RAISE EXCEPTION 'CURRENT_SOURCE_CLAIM_BASELINE_CHANGED';END IF;
   EXECUTE u;
  END IF;
 END IF;
END $restore_exact_current_source_wake$;

-- Drive the existing signed preparation transport from the completed review.
DO $restore_exact_current_source_preparation$
DECLARE f text; u text; v text;
BEGIN
 IF pg_catalog.to_regprocedure('reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.read_benchmark_diagnostic_review_preparation_v1(uuid)'::regprocedure);
  IF strpos(f,$mark$EXACT_CURRENT_SOURCE_CHECK_PREPARATION$mark$)=0 THEN
   u:=f;
   v:=pg_catalog.replace(u,$old$ IF pg_catalog.to_regprocedure('public.reality_read_current_saved_builder_triage_release_evidence_v1(uuid)') IS NOT NULL THEN$old$,$new$ IF a.runtime_scope ? 'pinned_builder_triage_event_id' AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true' THEN
  d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
  IF NOT coalesce(d @> pg_catalog.jsonb_build_object(
    'status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED','owner_id',a.owner_id,'shift_id',a.shift_id,
    'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
    'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',a.runtime_scope->'continuity_revision','diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id',
    'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
    'read_only',true,'current_execution_target_qualified',false,'investigation_authorized',false,
    'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
    'original_job_completed',false,'production_changed',false),false)
   OR NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 v
    JOIN reality_internal.governed_signed_worker_release_wakes_v1 wake ON wake.worker_run_id=v.worker_run_id AND wake.release_claim_id=a.claim_id
    JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=wake.worker_lease_id AND l.released_at IS NOT NULL
    WHERE v.owner_id=a.owner_id AND v.shift_id=a.shift_id AND v.original_work_id=d->>'original_work_id'
     AND v.source_ref=d->>'source_ref' AND v.receipt_sha256=d->>'historical_review_receipt_sha256'
     AND l.released_at>=v.completed_at AND v.status='PINNED_HISTORICAL_SOURCE_REOBSERVED')
  THEN RETURN NULL;END IF;
  RETURN d||pg_catalog.jsonb_build_object('prior_request_id',a.request_id,'prior_release_sha',a.release_sha,
   'release_ref',a.release_ref,'preparation_kind','EXACT_CURRENT_SOURCE_CHECK_PREPARATION',
   'source_check_preparation_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(d::text,'UTF8')),'hex'),
   'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256');
 END IF;
 IF pg_catalog.to_regprocedure('public.reality_read_current_saved_builder_triage_release_evidence_v1(uuid)') IS NOT NULL THEN$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_PREPARATION_BASELINE_CHANGED';END IF;
   u:=v;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)'::regprocedure);
  IF strpos(f,$mark$reality:benchmark-current-source-check-preparation:v1$mark$)=0 AND strpos(f,'net.http_post')>0 THEN
   u:=f;
   v:=pg_catalog.replace(u,$old$WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' ELSE 'review_preparation'$old$,$new$WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_CURRENT_SOURCE_CHECK_PREPARATION' THEN 'current_source_check_preparation' ELSE 'review_preparation'$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_MARKER_BASELINE_CHANGED';END IF;
   u:=v;
   v:=pg_catalog.replace(u,$old$WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' ELSE 'investigation_receipt_sha256'$old$,$new$WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'current_source_check_preparation' THEN 'source_check_preparation_sha256' ELSE 'investigation_receipt_sha256'$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_DIGEST_BASELINE_CHANGED';END IF;
   u:=v;
   v:=pg_catalog.replace(u,$old$ELSE 'reality:benchmark-review-preparation:v1' END;$old$,$new$WHEN 'current_source_check_preparation' THEN 'reality:benchmark-current-source-check-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_DOMAIN_BASELINE_CHANGED';END IF;
   u:=v;
   v:=pg_catalog.replace(u,$old$ history_key:=marker_key||'_history';$old$,$new$ IF marker_key='current_source_check_preparation' THEN
  IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended(pg_catalog.concat_ws('|',
   'reality:exact-current-source-preparation:v1',a.owner_id::text,a.shift_id::text,d->>'original_work_id',
   d->>'historical_review_receipt_sha256',d->>'target_current_source_head_sha'),0))
   OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 q
    WHERE q.owner_id=a.owner_id AND q.shift_id=a.shift_id AND q.runtime_scope->>'original_work_id'=d->>'original_work_id'
     AND q.activation_dispatch#>>'{current_source_check_preparation,source_check_preparation_sha256}'=d->>'source_check_preparation_sha256')
  THEN RETURN NULL;END IF;
 END IF;
 history_key:=marker_key||'_history';$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_SINGLE_FLIGHT_BASELINE_CHANGED';END IF;
   u:=v;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('public.reality_authenticate_benchmark_release_transport_v1(uuid,text,text,bigint,text,text,text)'::regprocedure);
  IF strpos(f,$mark$reality:benchmark-current-source-check-preparation:v1$mark$)=0 AND strpos(f,'verify_benchmark_release_transport_v1')>0 THEN
   u:=f;
   v:=pg_catalog.replace(u,$old$WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' ELSE 'review_preparation'$old$,$new$WHEN 'SIGNED_BUILDER_FAILURE_TRIAGE' THEN 'saved_builder_triage_preparation' WHEN 'EXACT_CURRENT_SOURCE_CHECK_PREPARATION' THEN 'current_source_check_preparation' ELSE 'review_preparation'$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_MARKER_BASELINE_CHANGED';END IF;
   u:=v;
   v:=pg_catalog.replace(u,$old$WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' ELSE 'investigation_receipt_sha256'$old$,$new$WHEN 'saved_builder_triage_preparation' THEN 'builder_failure_receipt_sha256' WHEN 'current_source_check_preparation' THEN 'source_check_preparation_sha256' ELSE 'investigation_receipt_sha256'$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_DIGEST_BASELINE_CHANGED';END IF;
   u:=v;
   v:=pg_catalog.replace(u,$old$ELSE 'reality:benchmark-review-preparation:v1' END;$old$,$new$WHEN 'current_source_check_preparation' THEN 'reality:benchmark-current-source-check-preparation:v1' ELSE 'reality:benchmark-review-preparation:v1' END;$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_DOMAIN_BASELINE_CHANGED';END IF;
   u:=v;
   v:=pg_catalog.replace(u,$old$ ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1$old$,$new$ ELSE '{}'::jsonb END||CASE WHEN marker_key='current_source_check_preparation' THEN pg_catalog.jsonb_build_object(
   'preparation_kind',d->>'preparation_kind','historical_review_receipt_sha256',d->>'historical_review_receipt_sha256',
   'target_current_source_head_sha',d->>'target_current_source_head_sha','target_source_proof_sha256',d->>'target_source_proof_sha256',
   'qualifier_receipt_sha256',d->>'qualifier_receipt_sha256') ELSE '{}'::jsonb END;
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_AUTH_RETURN_BASELINE_CHANGED';END IF;
   u:=v;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('reality_internal.canonical_worker_release_scope_current_v1(uuid,uuid,text,jsonb)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.canonical_worker_release_scope_current_v1(uuid,uuid,text,jsonb)'::regprocedure);
  IF strpos(f,$mark$EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED$mark$)=0 THEN
   u:=f;
   v:=pg_catalog.replace(u,$old$  IF p_scope->>'builder_failure_triage_v1'='true' THEN$old$,$new$  IF p_scope->>'current_source_verification_only_v1'='true' THEN
   IF p_scope->>'diagnostic_test_preparation_v1'='true' OR p_scope->>'diagnostic_review_continuation_v1'='true'
    OR p_scope->>'builder_failure_triage_v1'='true'
    OR p_scope ? 'pinned_builder_triage_event_id' OR p_scope ? 'additional_source_authority'
    OR NOT coalesce(public.reality_read_qualifier_architecture_diagnostic_v1(p_shift_id) @> pg_catalog.jsonb_build_object(
     'status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED','owner_id',p_owner_id,'shift_id',p_shift_id,
     'original_work_id',p_scope->>'original_work_id','source_ref',p_scope->>'source_ref',
     'continuity_root_id',p_scope->>'continuity_root_id','continuity_head_sha256',p_scope->>'continuity_head_sha256',
     'continuity_revision',(p_scope->>'continuity_revision')::bigint,'qualifier_receipt_sha256',p_scope->>'qualifier_receipt_sha256',
     'historical_review_receipt_sha256',p_scope->>'historical_review_receipt_sha256',
     'diagnostic_incident_id',p_scope->>'diagnostic_incident_id','diagnostic_evidence_sha256',p_scope->>'diagnostic_evidence_sha256',
     'target_current_source_head_sha',p_scope->>'target_current_source_head_sha',
     'target_source_proof_sha256',p_scope->>'target_source_proof_sha256',
     'current_execution_target_qualified',false,'read_only',true,'investigation_authorized',false,
     'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
     'original_job_completed',false,'production_changed',false),false) THEN RETURN false;END IF;
  ELSIF p_scope->>'builder_failure_triage_v1'='true' THEN$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_RELEASE_SCOPE_BASELINE_CHANGED';END IF;
   u:=v;
   v:=pg_catalog.replace(u,$old$  diagnostic:=public.reality_read_qualifier_architecture_diagnostic_v1(p_shift_id);
  IF coalesce(p_scope->>'diagnostic_test_preparation_v1'$old$,$new$  IF p_scope ? 'pinned_builder_triage_event_id' OR p_scope ? 'pinned_builder_investigation_receipt_sha256' THEN
   IF p_scope->>'diagnostic_review_continuation_v1' IS DISTINCT FROM 'true'
    OR p_scope->>'diagnostic_test_preparation_v1'='true' THEN RETURN false;END IF;
   diagnostic:=public.reality_read_current_pinned_builder_triage_review_v1(p_shift_id);
   IF diagnostic IS NULL
    OR diagnostic->>'pinned_builder_triage_event_id' IS DISTINCT FROM p_scope->>'pinned_builder_triage_event_id'
    OR diagnostic->>'pinned_builder_investigation_receipt_sha256' IS DISTINCT FROM p_scope->>'pinned_builder_investigation_receipt_sha256'
   THEN RETURN false;END IF;
  ELSE
   diagnostic:=public.reality_read_qualifier_architecture_diagnostic_v1(p_shift_id);
  END IF;
  IF coalesce(p_scope->>'diagnostic_test_preparation_v1'$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_PINNED_RELEASE_SCOPE_BASELINE_CHANGED';END IF;
   u:=v;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('reality_internal.notify_qualified_benchmark_activation_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.notify_qualified_benchmark_activation_v1(uuid)'::regprocedure);
  IF strpos(f,$mark$EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED$mark$)=0 THEN
   u:=f;
   v:=pg_catalog.replace(u,$old$CASE WHEN a.runtime_scope ? 'pinned_builder_triage_event_id'$old$,$new$CASE WHEN a.runtime_scope->>'current_source_verification_only_v1'='true' THEN
  a.runtime_scope->>'diagnostic_review_continuation_v1' IS DISTINCT FROM 'true'
  AND a.runtime_scope->>'diagnostic_test_preparation_v1' IS DISTINCT FROM 'true'
  AND coalesce(public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id) @> pg_catalog.jsonb_build_object(
   'status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED','owner_id',a.owner_id,'shift_id',a.shift_id,
   'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
   'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
   'continuity_revision',a.runtime_scope->'continuity_revision','qualifier_receipt_sha256',a.runtime_scope->>'qualifier_receipt_sha256',
   'historical_review_receipt_sha256',a.runtime_scope->>'historical_review_receipt_sha256',
   'target_current_source_head_sha',a.runtime_scope->>'target_current_source_head_sha',
   'target_source_proof_sha256',a.runtime_scope->>'target_source_proof_sha256',
   'current_execution_target_qualified',false,'execution_authorized',false,'investigation_authorized',false,
   'installation_authorized',false,'replay_authorized',false),false)
 WHEN a.runtime_scope ? 'pinned_builder_triage_event_id'$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_ACTIVATION_BASELINE_CHANGED';END IF;
   u:=v;
   EXECUTE u;
  END IF;
 END IF;
 IF pg_catalog.to_regprocedure('reality_internal.notify_final_loop_governed_trigger_v1(uuid)') IS NOT NULL THEN
  f:=pg_catalog.pg_get_functiondef('reality_internal.notify_final_loop_governed_trigger_v1(uuid)'::regprocedure);
  IF strpos(f,$mark$CURRENT_SOURCE_PREPARATION_FROM_COMPLETED_REVIEW$mark$)=0 THEN
   u:=f;
   v:=pg_catalog.replace(u,$old$  IF diagnostic_event IS NULL AND diagnostic.runtime_scope ? 'pinned_builder_triage_event_id' THEN RETURN NULL;END IF;$old$,$new$  -- CURRENT_SOURCE_PREPARATION_FROM_COMPLETED_REVIEW
  IF diagnostic_event IS NULL AND diagnostic.runtime_scope ? 'pinned_builder_triage_event_id' THEN
   IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
    PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(diagnostic.request_id);
   END IF;
   RETURN NULL;
  END IF;$new$);
   IF v=u THEN RAISE EXCEPTION 'CURRENT_SOURCE_REVIEW_TO_SOURCE_BASELINE_CHANGED';END IF;
   u:=v;
   EXECUTE u;
  END IF;
 END IF;
END $restore_exact_current_source_preparation$;
