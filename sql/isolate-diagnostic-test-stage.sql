-- CI-only isolated adaptation of the existing exact diagnostic staging/claim.
-- No release or authority is created here. The already approved, independently
-- observed release and current Start Job scope must independently match.
CREATE UNIQUE INDEX IF NOT EXISTS final_loop_diagnostic_test_preparation_once_v1
 ON reality_internal.final_loop_resume_events_v1(shift_id,original_work_id,source_receipt_sha256)
 WHERE signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION';

CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_test_release_scope_v1(p_release_claim uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $test_release$
DECLARE a record; d jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL;END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 rel
 WHERE rel.claim_id=p_release_claim AND rel.state='CLAIMED_ONCE'
  AND rel.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND rel.approved_at IS NOT NULL AND rel.claimed_at>=rel.approved_at
  AND rel.expires_at>clock_timestamp()
  AND coalesce(rel.runtime_scope->>'grant_receipt_sha256','')~'^sha256:[a-f0-9]{64}$'
  AND rel.provider_alias_observed_at>=rel.claimed_at
  AND rel.provider_alias_observed_deployment_id=rel.runtime_scope->>'target_deployment_id'
  AND rel.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND rel.runtime_scope @> '{"diagnostic_only":true,"diagnostic_test_preparation_v1":true,"target_environment":"ISOLATED_PREVIEW","runtime_database_project_ref":"txqgqqievsttobujcsli","runtime_same_shift_verified":true,"independent_qualification_branch_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
  AND rel.runtime_scope->>'release_sha'=rel.release_sha AND rel.runtime_scope->>'release_ref'=rel.release_ref
  AND rel.runtime_scope->>'owner_id'=rel.owner_id::text AND rel.runtime_scope->>'shift_id'=rel.shift_id::text
  AND rel.runtime_scope->>'scheduled_alias'=rel.scheduled_alias
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=rel.scheduled_alias AND newer.provider_alias_observed_at>rel.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=reality_internal.read_qualified_diagnostic_test_scope_v1(a.shift_id,a.runtime_scope->>'original_work_id',a.runtime_scope->>'diagnostic_review_receipt_sha256');
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object('status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
  'source_ref',a.runtime_scope->>'source_ref','maintenance_id',a.runtime_scope->>'diagnostic_incident_id',
  'diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'review_receipt_sha256',a.runtime_scope->>'diagnostic_review_receipt_sha256',
  'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',a.runtime_scope->'continuity_revision','next_action','QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',
  'read_only',true,'test_preparation_authorized',true,'local_read_only_test_authorized',true,
  'ci_provider_dispatch_authorized',false,'external_publication_authorized',false,
  'execution_authorized',false,'installation_authorized',false,'business_execution_authorized',false,
  'original_job_completed',false,'production_changed',false,'replay_authorized',false,
  'root_cause_verified',false,'frozen_red_verified',false),false)
 OR d->>'authority_basis' IS DISTINCT FROM 'OWNER_EXACT_START_JOB_SCOPE'
 OR d->>'grant_receipt_sha256' IS DISTINCT FROM a.runtime_scope->>'grant_receipt_sha256'
 THEN RETURN NULL;END IF;
 RETURN d;
END $test_release$;
REVOKE ALL ON FUNCTION reality_internal.read_diagnostic_test_release_scope_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_diagnostic_test_release_scope_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_diagnostic_test_preparation_v1(p_release_claim uuid)
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $test_stage$
DECLARE d jsonb; ev uuid; m record; causal text; rebound boolean:=false;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 d:=reality_internal.read_diagnostic_test_release_scope_v1(p_release_claim);
 IF d IS NULL THEN RETURN NULL;END IF;
 SELECT * INTO m FROM reality_internal.owner_internal_maintenance_jobs_v1
 WHERE incident_id=(d->>'maintenance_id')::uuid AND owner_id=(d->>'owner_id')::uuid
  AND origin_shift_id=(d->>'shift_id')::uuid AND phase='BLOCKED_NEEDS_OWNER_AUTHORITY'
  AND recovery_state='READY_FOR_BUILD' AND frozen_test_build IS NULL
  AND claimed_shift_id IS NULL AND pg_catalog.jsonb_array_length(build_attempt_receipts)=0
 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT event_id INTO ev FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.shift_id=m.origin_shift_id AND e.owner_id=m.owner_id AND e.original_work_id=m.original_customer_work_id
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND e.source_receipt_sha256=d->>'review_receipt_sha256'
  AND e.release_continuation_claim_id=p_release_claim AND e.state='SHADOW_PENDING'
  AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL;
 IF FOUND THEN RETURN ev;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.shift_id=m.origin_shift_id AND e.original_work_id=m.original_customer_work_id AND
  (e.state='SHADOW_PENDING' OR (e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND e.source_receipt_sha256=d->>'review_receipt_sha256')))
 THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1(shift_id,owner_id,original_work_id,source_ref,
  condition_kind,subscribed_receipt_sha256,continuity_head_sha256,continuity_revision,next_qualified_action,
  unresolved_proof_gates,proposed_transition,state)
 VALUES(m.origin_shift_id,m.owner_id,m.original_customer_work_id,m.source_ref,'VERIFIED_DIAGNOSTIC_TEST_PREPARATION',
  d->>'investigation_receipt_sha256',d->>'continuity_head_sha256',(d->>'continuity_revision')::bigint,
  'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',d->'unresolved_proof_gates','RECOVER','SUSPENDED') ON CONFLICT DO NOTHING;
 -- The existing condition is a mutable subscription; its historical
 -- delivery and signed interruption remain immutable. Move the frontier
 -- only to the distinctly reviewed successor, never replay the old test.
 UPDATE reality_internal.final_loop_resume_conditions_v1 c
 SET subscribed_receipt_sha256=d->>'investigation_receipt_sha256'
 WHERE c.owner_id=m.owner_id AND c.shift_id=m.origin_shift_id AND c.original_work_id=m.original_customer_work_id
  AND c.source_ref=m.source_ref AND c.condition_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND c.continuity_head_sha256=d->>'continuity_head_sha256' AND c.continuity_revision=(d->>'continuity_revision')::bigint
  AND c.next_qualified_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
  AND c.state='SUSPENDED' AND c.subscribed_receipt_sha256<>d->>'investigation_receipt_sha256'
  AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 old
   JOIN reality_internal.owner_shift_continuity_incidents_v1 i ON i.incident_id=m.incident_id
    AND i.owner_id=m.owner_id AND i.shift_id=m.origin_shift_id
    AND i.source_evidence->'interrupted_operation_receipt'->>'event_id'=old.event_id::text
   JOIN reality_internal.shift_continuity_independent_reviews_v1 ir ON ir.incident_id=i.incident_id
    AND ir.receipt_sha256=d->>'review_receipt_sha256'
    AND ir.investigation_receipt_sha256=d->>'investigation_receipt_sha256'
    AND ir.owner_id=m.owner_id AND ir.shift_id=m.origin_shift_id
   WHERE old.owner_id=c.owner_id AND old.shift_id=c.shift_id AND old.original_work_id=c.original_work_id
    AND old.source_ref=c.source_ref AND old.continuity_head_sha256=c.continuity_head_sha256
    AND old.continuity_revision=c.continuity_revision AND old.previous_receipt_sha256=c.subscribed_receipt_sha256
    AND old.signal_kind=c.condition_kind AND old.state='SHADOW_STALE'
    AND old.predispatch_delivery_recovery_receipt @> pg_catalog.jsonb_build_object(
     'schema','reality-interrupted-test-to-review-handoff-v1','prior_event_id',old.event_id,
     'incident_id',m.incident_id,'investigation_receipt_sha256',d->>'investigation_receipt_sha256',
     'interruption_receipt_sha256',i.source_evidence->'interrupted_operation_receipt'->>'receipt_sha256',
     'replay_authorized',false,'execution_authorized',false,'provider_outcome_verified',false,
     'original_job_completed',false,'production_changed',false)
    AND old.predispatch_delivery_recovery_receipt->>'receipt_sha256'='sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((old.predispatch_delivery_recovery_receipt-'receipt_sha256')::text,'UTF8')),'hex'));
 rebound:=FOUND;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
  WHERE c.shift_id=m.origin_shift_id AND c.owner_id=m.owner_id AND c.original_work_id=m.original_customer_work_id
   AND c.source_ref=m.source_ref AND c.condition_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
   AND c.subscribed_receipt_sha256=d->>'investigation_receipt_sha256'
   AND c.continuity_head_sha256=d->>'continuity_head_sha256' AND c.continuity_revision=(d->>'continuity_revision')::bigint
   AND c.next_qualified_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC' AND c.state='SUSPENDED') THEN
  IF rebound THEN RAISE EXCEPTION 'DIAGNOSTIC_TEST_SUCCESSOR_SUBSCRIPTION_UNVERIFIED';END IF;
  RETURN NULL;END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  m.origin_shift_id::text||'|'||m.original_customer_work_id||'|'||(d->>'continuity_head_sha256')||'|'||
  (d->>'continuity_revision')||'|'||(d->>'investigation_receipt_sha256')||'|'||(d->>'review_receipt_sha256'),'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
  source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
  signal_next_action,release_continuation_claim_id)
 VALUES(m.origin_shift_id,m.owner_id,m.original_customer_work_id,m.source_ref,'VERIFIED_DIAGNOSTIC_TEST_PREPARATION',
  d->>'review_receipt_sha256',d->>'investigation_receipt_sha256',causal,d->>'continuity_head_sha256',
  (d->>'continuity_revision')::bigint,'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',p_release_claim)
 ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 IF rebound AND ev IS NULL THEN RAISE EXCEPTION 'DIAGNOSTIC_TEST_SUCCESSOR_NOT_STAGED';END IF;
 RETURN ev;
END $test_stage$;
REVOKE ALL ON FUNCTION reality_internal.stage_diagnostic_test_preparation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Called only after the existing signed isolate claim has validated the live
-- worker lease, active warrant, preview binding and release SHA.
CREATE OR REPLACE FUNCTION reality_internal.claim_diagnostic_test_preparation_event_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,p_worker uuid,p_lease uuid,p_plan text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $test_claim$
DECLARE e record; d jsonb; n integer;
BEGIN
 IF current_user<>'service_role' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR NOT EXISTS(
  SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
  JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
  JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker
  WHERE s.owner_id=p_owner AND s.shift_id=p_shift AND s.plan_fingerprint=p_plan AND s.closed_at IS NULL
   AND s.authorized_at IS NOT NULL AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp()
   AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>clock_timestamp()
   AND r.status='STARTED' AND r.finished_at IS NULL AND r.started_at>=l.claimed_at
   AND r.started_at>clock_timestamp()-interval '3 minutes') THEN RETURN NULL;END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
 WHERE ev.event_id=p_event AND ev.owner_id=p_owner AND ev.shift_id=p_shift AND ev.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND ev.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC' AND ev.state='SHADOW_PENDING'
  AND ev.governed_wake_nonce=p_nonce AND ev.governed_wake_request_id IS NOT NULL AND ev.governed_wake_worker_run_id IS NULL
  AND ev.governed_wake_queued_at>clock_timestamp()-interval '5 minutes'
  AND ev.parent_continuation_stage IS NULL AND ev.ledger_return_condition_sha256 IS NULL
  AND a.owner_id=p_owner AND a.shift_id=p_shift AND a.release_sha=p_release_sha AND a.runtime_scope->>'diagnostic_test_preparation_v1'='true'
  AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||ev.continuity_revision::text||'|'||
    ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
  AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
   WHERE c.shift_id=ev.shift_id AND c.owner_id=ev.owner_id AND c.original_work_id=ev.original_work_id
   AND c.source_ref=ev.source_ref AND c.condition_kind=ev.signal_kind AND c.state='SUSPENDED'
   AND c.continuity_head_sha256=ev.continuity_head_sha256 AND c.continuity_revision=ev.continuity_revision
   AND c.subscribed_receipt_sha256=ev.previous_receipt_sha256 AND c.next_qualified_action=ev.signal_next_action)
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=reality_internal.read_diagnostic_test_release_scope_v1(e.release_continuation_claim_id);
 IF NOT coalesce(d @> pg_catalog.jsonb_build_object('owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
  'source_ref',e.source_ref,'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'review_receipt_sha256',e.source_receipt_sha256,'investigation_receipt_sha256',e.previous_receipt_sha256),false)
  OR d->>'review_worker_run_id'=p_worker::text THEN RETURN NULL;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker
 WHERE event_id=p_event AND governed_wake_worker_run_id IS NULL;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RETURN NULL;END IF;
 RETURN d;
END $test_claim$;
REVOKE ALL ON FUNCTION reality_internal.claim_diagnostic_test_preparation_event_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.claim_diagnostic_test_preparation_event_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text) TO service_role;
