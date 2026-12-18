\set ON_ERROR_STOP on
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.final_loop_resume_events_v1(event_id uuid,owner_id uuid,shift_id uuid,original_work_id text,
 source_ref text,continuity_head_sha256 text,continuity_revision bigint,governed_wake_worker_run_id uuid,
 release_continuation_claim_id uuid,signal_kind text,signal_next_action text,state text,governed_wake_request_id bigint,
 governed_wake_nonce uuid,source_receipt_sha256 text,previous_receipt_sha256 text,event_causality_sha256 text);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,worker_stage text,status text,started_at timestamptz,finished_at timestamptz);
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id uuid,owner_id uuid,shift_id uuid,
 release_claim_id uuid,operating_lane text,registered_capabilities text[],release_receipt_sha256 text,worker_lease_id uuid,
 running_release_sha text,running_release_ref text,recorded_at timestamptz);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,worker_key text,claimed_at timestamptz,lease_expires_at timestamptz,released_at timestamptz);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(claim_id uuid,release_sha text,release_ref text,
 owner_id uuid,shift_id uuid,state text,capability_key text,approval_receipt_sha256 text,claimed_at timestamptz,
 provider_alias_observed_at timestamptz,provider_alias_observed_deployment_id text,runtime_scope jsonb);
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(incident_id uuid,owner_id uuid,shift_id uuid,
 investigation_receipt_sha256 text,phase text,investigated_at timestamptz);
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(incident_id uuid,owner_id uuid,claimed_shift_id uuid,
 recovery_state text,frozen_test_build jsonb,build_recovery_decisions jsonb);
CREATE TABLE reality_internal.shift_continuity_independent_reviews_v1(incident_id uuid,status text,review_event_id uuid,
 worker_run_id uuid,investigation_receipt_sha256 text,continuity_head_sha256 text);
ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD COLUMN owner_id uuid,ADD COLUMN shift_id uuid,ADD COLUMN original_work_id text,ADD COLUMN source_ref text,
 ADD COLUMN completed_at timestamptz,ADD COLUMN source_head_sha text,ADD COLUMN frozen_source_head_sha text,
 ADD COLUMN current_provider_sha256 text,ADD COLUMN independent_verdict jsonb,ADD COLUMN receipt_sha256 text,ADD COLUMN claim_id uuid;
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(
 owner_id uuid,source_ref text,intake_family text,reconciliation_snapshot jsonb,reconciliation_receipt_sha256 text);
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(uuid) RETURNS jsonb LANGUAGE sql STABLE AS
 $fixture$ SELECT nullif(current_setting('reality.fixture_pinned_review_envelope',true),'')::jsonb $fixture$;
ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN request_id uuid,
 ADD COLUMN scheduled_alias text,ADD COLUMN expires_at timestamptz;
-- Exercise the exact retrofit against harmless stand-ins for the existing
-- signed transport. Neither stub makes a provider request or grants a wake.
CREATE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql AS $fixture_read$
DECLARE a record; w record; g jsonb; d jsonb;
BEGIN
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.state='CLAIMED_ONCE' AND r.provider_alias_observed_at IS NOT NULL;
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT a.runtime_scope->>'plan_fingerprint' AS plan_fingerprint INTO w;
 g:=nullif(current_setting('reality.fixture_active_diagnostic_grant',true),'')::jsonb;
 IF g IS NULL THEN RETURN NULL;END IF;
 IF pg_catalog.to_regprocedure('public.reality_read_current_saved_builder_triage_release_evidence_v1(uuid)') IS NOT NULL THEN
  RETURN NULL;
 END IF;
 RETURN NULL;
END $fixture_read$;
CREATE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(
 p_request_id uuid,p_proposal_fingerprint text,p_intent text,p_issued_at bigint,p_signature text,p_target_commit text,p_target_deployment text)
RETURNS jsonb LANGUAGE plpgsql AS $fixture_auth$
DECLARE evidence_key text:='investigation_receipt_sha256'; d jsonb;
BEGIN
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object(evidence_key,d->>evidence_key,'diagnostic_review_receipt_sha256',d->>'diagnostic_review_receipt_sha256','preparation_only',true);
END $fixture_auth$;

ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 ADD COLUMN evidence_sha256 text;
-- Keep the previously installed gate shape; the test observes the exact packet
-- passed onward instead of calling a real network transport.
CREATE FUNCTION reality_internal.read_final_loop_verified_investigation_v1(uuid,uuid,text,text,text,bigint)
RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
CREATE FUNCTION reality_internal.notify_qualified_benchmark_activation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql AS $fixture$
DECLARE a record; failed_retry_current boolean:=false;
BEGIN
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r WHERE request_id=p_request_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF false
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.incident_id::text=a.runtime_scope->>'diagnostic_incident_id'
 AND i.evidence_sha256=a.runtime_scope->>'diagnostic_evidence_sha256'
 AND (i.phase='DETECTED' OR (i.phase='BLOCKED_NEEDS_EVIDENCE' AND failed_retry_current) OR (i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND a.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND reality_internal.read_final_loop_verified_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',
   a.runtime_scope->>'continuity_head_sha256',(a.runtime_scope->>'continuity_revision')::bigint)->>'evidence_kind'='QUALIFIER_ARCHITECTURE_DIAGNOSTIC')))
 THEN RETURN pg_catalog.jsonb_build_object('state','RECOVERY_DEMAND_NOT_CURRENT');END IF;
 RETURN pg_catalog.jsonb_build_object('state','FIXTURE_CHECKED_BEFORE_TRANSPORT','request_id',p_request_id);
END $fixture$;

ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN independent_isolation_proof_sha256 text;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN observed_at timestamptz, ADD COLUMN governed_wake_queued_at timestamptz;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN event_id SET DEFAULT gen_random_uuid(),
 ALTER COLUMN state SET DEFAULT 'SHADOW_PENDING';
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 shift_id uuid,owner_id uuid,original_work_id text,source_ref text,condition_kind text,subscribed_receipt_sha256 text,
 continuity_head_sha256 text,continuity_revision bigint,next_qualified_action text,
 unresolved_proof_gates jsonb NOT NULL CHECK(jsonb_typeof(unresolved_proof_gates)='array'),proposed_transition text,state text,
 UNIQUE(shift_id,original_work_id,condition_kind));
CREATE FUNCTION reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id uuid)
RETURNS TABLE(owner_id uuid,shift_id uuid,source_evidence jsonb) LANGUAGE sql AS $fixture$
 SELECT (d->>'owner_id')::uuid,(d->>'shift_id')::uuid,d
 FROM (SELECT nullif(current_setting('reality.fixture_current_source_demand',true),'')::jsonb d) x
 WHERE (d->>'shift_id')::uuid=p_shift_id
$fixture$;
CREATE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(p_shift_id uuid) RETURNS jsonb LANGUAGE plpgsql AS $fixture$
DECLARE result jsonb; n integer;
BEGIN
 SELECT count(*)::integer,pg_catalog.jsonb_agg(
  pg_catalog.jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY', 'execution_authorized',false))->0
 INTO n,result FROM reality_internal.read_qualifier_architecture_recovery_demand_v1(p_shift_id);
 RETURN result;
END $fixture$;
CREATE FUNCTION reality_internal.read_qualifier_diagnostic_release_v1(p_release_claim uuid) RETURNS jsonb
 LANGUAGE plpgsql AS $fixture_release$
DECLARE a record; d jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_release_claim IS NULL THEN RETURN NULL;END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.claim_id=p_release_claim AND r.state='CLAIMED_ONCE'
  AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.runtime_scope->>'diagnostic_only'='true'
  AND r.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  AND r.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
  AND r.release_sha~'^[a-f0-9]{40}$'
  AND r.runtime_scope->>'release_sha'=r.release_sha
  AND r.runtime_scope->>'release_ref'=r.release_ref
  AND r.runtime_scope->>'owner_id'=r.owner_id::text
  AND r.runtime_scope->>'shift_id'=r.shift_id::text
  AND r.runtime_scope->>'capability_key'=r.capability_key
  AND r.scheduled_alias=r.runtime_scope->>'scheduled_alias'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
  AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
  AND r.runtime_scope->>'runtime_same_shift_verified'='true'
  AND r.runtime_scope->>'independent_qualification_branch_verified'='true'
  AND r.runtime_scope->>'independent_gateway_ci_verified'='true'
  AND r.runtime_scope->>'child_execution_enabled'='false'
  AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=public.reality_read_qualifier_architecture_diagnostic_v1(a.shift_id);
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
 RETURN d||pg_catalog.jsonb_build_object('release_claim_id',a.claim_id,'release_sha',a.release_sha,'release_ref',a.release_ref);
END $fixture_release$;
CREATE FUNCTION reality_internal.stage_final_loop_independent_investigation_review_v1(p_request_id uuid) RETURNS uuid
 LANGUAGE plpgsql AS $fixture_stage$
DECLARE successor jsonb; a record; evidence jsonb; sub record; fresh_id uuid; causal text; current_invocation boolean;
 prior record; handoff jsonb; stamp timestamptz;
BEGIN
 -- Diagnostic maintenance reviews reuse the existing independent-review event
 -- and worker, but must never consume business-review authority.
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
  AND r.runtime_scope->>'diagnostic_only'='true'
  AND r.runtime_scope->>'diagnostic_review_continuation_v1'='true'
  AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.runtime_scope->>'child_execution_enabled'='false' AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=r.scheduled_alias AND newer.provider_alias_observed_at>r.provider_alias_observed_at);
 IF FOUND THEN
  IF reality_internal.read_qualifier_diagnostic_release_v1(a.claim_id) IS NULL THEN RETURN NULL;END IF;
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
   FOR UPDATE;
  IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r
    WHERE r.incident_id=(evidence->>'incident_id')::uuid) THEN RETURN NULL;END IF;
  SELECT e.event_id INTO fresh_id FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
    AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND e.source_receipt_sha256=evidence->>'investigation_receipt_sha256'
    AND e.release_continuation_claim_id=a.claim_id AND e.state='SHADOW_PENDING'
    AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL;
  IF FOUND THEN RETURN fresh_id;END IF;
  IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=sub.original_work_id
     AND (e.state='SHADOW_PENDING' OR (e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
      AND e.source_receipt_sha256=evidence->>'investigation_receipt_sha256'))) THEN RETURN NULL;END IF;
  INSERT INTO reality_internal.final_loop_resume_conditions_v1(shift_id,owner_id,original_work_id,source_ref,condition_kind,
   subscribed_receipt_sha256,continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition,state)
  VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
   evidence->>'review_predecessor_receipt_sha256',sub.continuity_head_sha256,sub.continuity_revision,
   'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',evidence->'unresolved_proof_gates','RECOVER','SUSPENDED')
  ON CONFLICT DO NOTHING;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
    WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=sub.original_work_id
     AND c.source_ref=sub.source_ref AND c.condition_kind='VERIFIED_INVESTIGATION_REVIEW'
     AND c.continuity_head_sha256=sub.continuity_head_sha256 AND c.continuity_revision=sub.continuity_revision
     AND c.subscribed_receipt_sha256=evidence->>'review_predecessor_receipt_sha256' AND c.state='SUSPENDED')
    THEN IF handoff IS NOT NULL THEN RAISE EXCEPTION 'INTERRUPTED_TEST_REVIEW_SUBSCRIPTION_UNVERIFIED';END IF;RETURN NULL;END IF;
  causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   a.shift_id::text||'|'||sub.original_work_id||'|'||sub.continuity_head_sha256||'|'||
   sub.continuity_revision::text||'|'||(evidence->>'review_predecessor_receipt_sha256')||'|'||
   (evidence->>'investigation_receipt_sha256'),'UTF8')),'hex');
  INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
   source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
   signal_next_action,release_continuation_claim_id)
  VALUES(a.shift_id,a.owner_id,sub.original_work_id,sub.source_ref,'VERIFIED_INVESTIGATION_REVIEW',
   evidence->>'investigation_receipt_sha256',evidence->>'review_predecessor_receipt_sha256',causal,
   sub.continuity_head_sha256,sub.continuity_revision,'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',a.claim_id)
  ON CONFLICT DO NOTHING RETURNING event_id INTO fresh_id;
  IF handoff IS NOT NULL AND fresh_id IS NULL THEN RAISE EXCEPTION 'INTERRUPTED_TEST_REVIEW_SUCCESSOR_NOT_STAGED';END IF;
  RETURN fresh_id;
 END IF;
 RETURN NULL;
END$fixture_stage$;
CREATE TABLE reality_internal.fixture_review_preparations(request_id uuid PRIMARY KEY);
CREATE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p_request_id uuid) RETURNS bigint
 LANGUAGE plpgsql AS $$ BEGIN INSERT INTO reality_internal.fixture_review_preparations VALUES(p_request_id)
 ON CONFLICT DO NOTHING; RETURN 1; END $$;
CREATE FUNCTION reality_internal.stage_watchdog_saved_builder_triage_v1() RETURNS uuid LANGUAGE sql AS $$ SELECT NULL::uuid $$;
CREATE FUNCTION reality_internal.stage_diagnostic_test_preparation_v1(uuid) RETURNS uuid LANGUAGE sql AS $$ SELECT NULL::uuid $$;
CREATE FUNCTION reality_internal.stage_qualifier_diagnostic_event_v1(uuid) RETURNS uuid LANGUAGE plpgsql AS $$
 BEGIN RAISE EXCEPTION 'PINNED_REVIEW_FELL_BACK_TO_DIAGNOSIS'; END $$;
CREATE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid) RETURNS uuid LANGUAGE plpgsql AS $fixture_notify$
DECLARE diagnostic record; diagnostic_event uuid; release_claim uuid; triage_release boolean; activation_result jsonb; delivery_recovery jsonb;
BEGIN
 SELECT r.* INTO diagnostic FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.shift_id=p_shift_id AND r.provider_alias_observed_at IS NOT NULL ORDER BY r.provider_alias_observed_at DESC LIMIT 1;
 IF NOT FOUND THEN RETURN NULL; END IF;
 release_claim:=diagnostic.claim_id;
  triage_release:=diagnostic.runtime_scope->>'builder_failure_triage_v1'='true';
  IF triage_release THEN
   diagnostic_event:=reality_internal.stage_watchdog_saved_builder_triage_v1();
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
  RETURN diagnostic_event;
END $fixture_notify$;

ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
 ADD COLUMN qualified_job_id uuid, ADD COLUMN claimed_at timestamptz, ADD COLUMN provider_checked_at timestamptz,
 ADD CONSTRAINT shift_continuity_independent_reviews_v1_status_check CHECK
 (status IN ('REVIEW_CLAIMED','SOURCE_CHANGED_NEEDS_FROZEN_TEST','SOURCE_MATCHED_NEEDS_FROZEN_TEST','PROVIDER_PROOF_UNAVAILABLE'));
CREATE FUNCTION public.reality_record_shift_continuity_independent_review_v1(
 p_incident_id uuid,p_claim_id uuid,p_worker_run_id uuid,p_source_ref text,p_provider_sha256 text,
 p_checked_at timestamptz,p_event_id uuid,p_source_head_sha text)
RETURNS jsonb LANGUAGE plpgsql AS $fixture_record$
DECLARE r reality_internal.shift_continuity_independent_reviews_v1%ROWTYPE;
 e record; evidence jsonb; verdict jsonb; v_status text; v_receipt text;
BEGIN
 IF current_user<>'service_role' OR p_provider_sha256 IS NULL OR p_provider_sha256!~'^sha256:[a-f0-9]{64}$'
 OR p_source_head_sha IS NULL OR p_source_head_sha!~'^[a-f0-9]{40}$'
 OR p_checked_at IS NULL OR p_checked_at<pg_catalog.clock_timestamp()-interval '3 minutes'
 OR p_checked_at>pg_catalog.clock_timestamp()+interval '1 minute'
 THEN RAISE EXCEPTION 'CONTINUITY_PROVIDER_PROOF_REQUIRED';END IF;
 SELECT * INTO r FROM reality_internal.shift_continuity_independent_reviews_v1
 WHERE incident_id=p_incident_id AND claim_id=p_claim_id AND worker_run_id=p_worker_run_id
  AND source_ref=p_source_ref AND review_event_id=p_event_id AND qualified_job_id IS NULL
  AND status='REVIEW_CLAIMED' AND claimed_at>pg_catalog.clock_timestamp()-interval '3 minutes' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_LEASE_INVALID';END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=run.run_id
  AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.started_at>=l.claimed_at
 WHERE ev.event_id=p_event_id AND ev.owner_id=r.owner_id AND ev.shift_id=r.shift_id
  AND ev.original_work_id=r.original_work_id AND ev.source_ref=r.source_ref
  AND ev.continuity_head_sha256=r.continuity_head_sha256 AND ev.state='SHADOW_PENDING'
  AND ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.governed_wake_worker_run_id=p_worker_run_id
 FOR UPDATE OF ev,l,run;
 IF NOT FOUND THEN RAISE EXCEPTION 'CONTINUITY_INDEPENDENT_REVIEW_EVENT_UNVERIFIED';END IF;
 evidence:=reality_internal.read_final_loop_verified_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision);
 RETURN NULL;
END $fixture_record$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT, UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\ir ../supabase/migrations/20261210172500_pinned_builder_triage_review_evidence_v1.sql
DO $case$
DECLARE own uuid:=gen_random_uuid(); shift uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid(); worker uuid:=gen_random_uuid();
 release_id uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid(); incident uuid:=gen_random_uuid(); maint uuid:=gen_random_uuid();root uuid:=gen_random_uuid();
 h text:='sha256:'||repeat('a',64); prior text:='sha256:'||repeat('b',64); release_sha text:=repeat('c',40);
 review_event uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid(); review_release uuid:=gen_random_uuid(); review_lease uuid:=gen_random_uuid();
 work text:='work:'||repeat('e',32); src text:='https://github.com/example/example/pull/71';
 action text:='TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY'; receipt jsonb; digest text; res jsonb;
 verdict jsonb; review_id uuid:=gen_random_uuid(); release_request uuid:=gen_random_uuid();
BEGIN
 INSERT INTO reality_internal.final_loop_resume_events_v1
 VALUES(ev,own,shift,work,src,h,22,worker,release_id,'VERIFIED_DIAGNOSTIC_TEST_PREPARATION',action,'SHADOW_OBSERVED',55,gen_random_uuid(),h,prior);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(worker,'BUILDER_FAILURE_TRIAGE_RESPONSE_PUBLICATION','COMPLETED',now()-interval '3 seconds',now()-interval '1 second');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(worker,own,shift,release_id,'NORMAL_SIGNED_SHIFT',ARRAY[action],h,lease,release_sha,'fixture-ref',now()-interval '2 seconds');
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES(lease,'preview-governed-employee-shift-worker',now()-interval '4 seconds',now()+interval '2 seconds',now());
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(release_id,release_sha,'fixture-ref',own,shift,
 'CLAIMED_ONCE','REQUALIFY_EXISTING_CONTINUITY_SOURCE',h,now()-interval '10 seconds',now()-interval '9 seconds','fixture-preview',
 jsonb_build_object('target_deployment_id','fixture-preview','continuity_root_id',root,'builder_failure_incident_id',incident,
  'original_work_id',work,'source_ref',src,'continuity_head_sha256',h,'continuity_revision',22,'builder_failure_receipt_sha256',h,
  'diagnostic_only',true,'builder_failure_triage_v1',true,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false));
 receipt:=jsonb_build_object('incident_id',incident,'prior_receipt_sha256',h,'authority_receipt_sha256',prior,
  'strategy','INDEPENDENT_SOURCE_PROOF_REVIEW_REQUIRED_NO_REPLAY','state','SOURCE_PROOF_RECORDED','reentry_authorized',false,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false,
  'observation',jsonb_build_object('event_id',ev,'worker_run_id',worker,'shift_id',shift,'maintenance_id',maint,
   'failure_receipt_sha256',h,'source_read_only',true,'execution_authorized',false,'replay_authorized',false,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false,
   'pinned_release_sha',repeat('1',40),'source_tree_sha',repeat('2',40),'worker_source_blob_sha',repeat('3',40),'source_bytes',2240));
 digest:='sha256:'||encode(sha256(convert_to(receipt::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1 VALUES
 (incident,own,shift,digest,'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',now()-interval '2 seconds'),
 (gen_random_uuid(),own,shift,h,'INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF',now()-interval '2 seconds');
 INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1 VALUES(maint,own,shift,'FAILED_PENDING_TRIAGE',jsonb_build_object('receipt_sha256',h),
  jsonb_build_array(receipt||jsonb_build_object('receipt_sha256',digest)));
 res:=public.reality_read_pinned_builder_triage_review_evidence_v1(ev,digest);
 IF NOT coalesce(res @> jsonb_build_object('incident_id',incident,'triage_event_id',ev,'investigation_receipt_sha256',digest,
  'receipt_rechecked_in_ledger',true,'review_authorized_by_reader',false,'execution_authorized',false,'original_job_completed',false),false)
 THEN RAISE EXCEPTION 'EXACT_PINNED_TRIAGE_DURABLE_READBACK_REJECTED %',res;END IF;
 IF public.reality_read_pinned_builder_triage_review_evidence_v1(ev,h) IS NOT NULL
  OR public.reality_read_pinned_builder_triage_review_evidence_v1(gen_random_uuid(),digest) IS NOT NULL
 THEN RAISE EXCEPTION 'ALTERNATE_INCIDENT_OR_EVENT_SUBSTITUTION';END IF;
 PERFORM set_config('reality.fixture_pinned_review_envelope',jsonb_build_object(
  'status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING','owner_id',own,'shift_id',shift,
  'continuity_root_id',root,'continuity_head_sha256',h,'revision',22,'plan_fingerprint',prior,'read_only',true,
  'independent_owner_scope_verified',true,'owner_acceptance_verified',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false,
  'jobs',jsonb_build_array(jsonb_build_object('original_work_id',work,'source_ref',src,'source_phase','BLOCKED',
   'independent_source_proof_verified',true)))::text,true);
 INSERT INTO reality_internal.owner_continuity_qualification_routes_v1
 SELECT own,src,'SIGNED_SHIFT_SOURCE',snapshot,'sha256:'||encode(sha256(convert_to(snapshot::text,'UTF8')),'hex')
 FROM (SELECT jsonb_build_object('shift_id',shift,'original_candidate_work_id',work,'unsatisfied_gates',jsonb_build_array('INDEPENDENT_REVIEW')) AS snapshot) x;
 IF NOT coalesce(public.reality_read_current_pinned_builder_triage_review_v1(shift) @> jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','pinned_builder_triage_event_id',ev,
  'diagnostic_incident_id',incident,'pinned_builder_investigation_receipt_sha256',digest,'execution_authorized',false),false)
  OR public.reality_read_current_pinned_builder_triage_review_v1(gen_random_uuid()) IS NOT NULL
  OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=review_event)
 THEN RAISE EXCEPTION 'SAVED_TRIAGE_WITHOUT_WAKE_NOT_RECOVERED_FOR_QUALIFICATION';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET request_id=release_request,
  scheduled_alias='fixture',runtime_scope=runtime_scope||jsonb_build_object(
   'plan_fingerprint',prior,'builder_failure_authority_sha256',prior) WHERE claim_id=release_id;
 IF reality_internal.read_benchmark_diagnostic_review_preparation_v1(release_request) IS NOT NULL
 THEN RAISE EXCEPTION 'SAVED_TRIAGE_PREPARED_WITHOUT_CURRENT_GRANT';END IF;
 PERFORM set_config('reality.fixture_active_diagnostic_grant',jsonb_build_object(
  'grant_id',gen_random_uuid(),'grant_receipt_sha256',prior)::text,true);
 IF NOT coalesce(reality_internal.read_benchmark_diagnostic_review_preparation_v1(release_request)
  @> jsonb_build_object('investigation_receipt_sha256',digest,'pinned_builder_triage_event_id',ev,
   'grant_receipt_sha256',prior,'execution_authorized',false),false)
 OR NOT coalesce(public.reality_authenticate_benchmark_release_transport_v1(release_request,null,null,null,null,null,null)
  @> jsonb_build_object('investigation_receipt_sha256',digest,'pinned_builder_triage_event_id',ev,
   'pinned_builder_investigation_receipt_sha256',digest,'preparation_only',true),false)
 THEN RAISE EXCEPTION 'SAVED_TRIAGE_NOT_RETURNED_THROUGH_EXISTING_PREPARATION_TRANSPORT';END IF;
 -- Enter through the same trigger with the saved receipt, no prequeued review.
 PERFORM reality_internal.notify_final_loop_governed_trigger_v1(shift);
 PERFORM reality_internal.notify_final_loop_governed_trigger_v1(shift);
 IF (SELECT count(*) FROM reality_internal.fixture_review_preparations WHERE request_id=release_request)<>1
  OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=review_event)
 THEN RAISE EXCEPTION 'SAVED_TRIAGE_NOT_PASSED_TO_EXISTING_REVIEW_PREPARATION'; END IF;
 PERFORM set_config('reality.fixture_active_diagnostic_grant',jsonb_build_object(
  'grant_id',gen_random_uuid(),'grant_receipt_sha256',h)::text,true);
 IF reality_internal.read_benchmark_diagnostic_review_preparation_v1(release_request) IS NOT NULL
 THEN RAISE EXCEPTION 'SAVED_TRIAGE_PREPARED_WITH_MISMATCHED_GRANT';END IF;
 -- Reuse the reader's exact returned scope as the prospective reviewer packet.
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,runtime_scope)
 SELECT review_event,own,shift,public.reality_read_current_pinned_builder_triage_review_v1(shift);
 IF reality_internal.notify_qualified_benchmark_activation_v1(review_event)->>'state'
  IS DISTINCT FROM 'RECOVERY_DEMAND_NOT_CURRENT'
 THEN RAISE EXCEPTION 'PINNED_REVIEW_ACTIVATION_GATE_ACCEPTED_EVIDENCE_AS_REVIEW_PACKET'; END IF;
 -- The release qualifier, not the evidence reader, sets this purpose.
 UPDATE reality_internal.governed_worker_release_approvals_v1
  SET runtime_scope=runtime_scope||'{"diagnostic_review_continuation_v1":true}'::jsonb
  WHERE request_id=review_event;
 IF reality_internal.notify_qualified_benchmark_activation_v1(review_event)->>'state'
  IS DISTINCT FROM 'FIXTURE_CHECKED_BEFORE_TRANSPORT'
 THEN RAISE EXCEPTION 'PINNED_REVIEW_ACTIVATION_GATE_REJECTED_CURRENT_SAVED_RECEIPT'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
  SET runtime_scope=runtime_scope||jsonb_build_object('pinned_builder_investigation_receipt_sha256',h)
  WHERE request_id=review_event;
 IF reality_internal.notify_qualified_benchmark_activation_v1(review_event)->>'state'
  IS DISTINCT FROM 'RECOVERY_DEMAND_NOT_CURRENT'
 THEN RAISE EXCEPTION 'PINNED_REVIEW_ACTIVATION_GATE_ADMITTED_ALTERED_RECEIPT'; END IF;
 -- Emulate the approved controller's independent alias observation only.
 -- The migrated trigger must stage the actual review event from the saved receipt.
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET claim_id=review_release,state='CLAIMED_ONCE',capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  approval_receipt_sha256=h,independent_isolation_proof_sha256=h,release_sha=repeat('d',40),
  release_ref='fixture-ref',scheduled_alias='fixture',claimed_at=now(),provider_alias_observed_at=now()+interval '1 second',
  provider_alias_observed_deployment_id='fixture-review-preview',
  runtime_scope=(public.reality_read_current_pinned_builder_triage_review_v1(shift)||jsonb_build_object(
   'diagnostic_review_continuation_v1',true,'release_sha',repeat('d',40),'release_ref','fixture-ref','scheduled_alias','fixture',
   'capability_key','REQUALIFY_EXISTING_CONTINUITY_SOURCE','target_deployment_id','fixture-review-preview',
   'target_environment','CANONICAL_BENCHMARK_PREVIEW','runtime_database_project_ref','hvkfreoagbrphwghjajw',
   'runtime_same_shift_verified',true,'independent_qualification_branch_verified',true,'independent_gateway_ci_verified',true,
   'child_execution_enabled',false,'parent_delivery_enabled',false))
 WHERE request_id=review_event;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1 VALUES(shift,own,work,src,'QUALIFIER_DIAGNOSTIC_DEMAND',
  public.reality_read_current_pinned_builder_triage_review_v1(shift)->>'qualifier_receipt_sha256',h,22,
  'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY','["INDEPENDENT_REVIEW"]','RECOVER','SUSPENDED');
 res:=to_jsonb(reality_internal.notify_final_loop_governed_trigger_v1(shift));
 IF res IS NULL OR res IS DISTINCT FROM to_jsonb(reality_internal.notify_final_loop_governed_trigger_v1(shift))
  OR (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 WHERE shift_id=shift
   AND signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND source_receipt_sha256=digest AND release_continuation_claim_id=review_release)<>1
 THEN RAISE EXCEPTION 'OBSERVED_REVIEW_RELEASE_DID_NOT_STAGE_ONE_EXACT_EVENT'; END IF;
 -- Remove this isolated qualification scenario before the existing reader tests.
 DELETE FROM reality_internal.final_loop_resume_events_v1 WHERE event_id::text=res#>>'{}';
 DELETE FROM reality_internal.final_loop_resume_conditions_v1 WHERE shift_id=shift;
 DELETE FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=review_event;
 INSERT INTO reality_internal.shift_continuity_independent_reviews_v1 VALUES(incident,'REVIEW_CLAIMED',review_event,reviewer,digest,h);
 IF public.reality_read_pinned_builder_triage_review_evidence_v1(ev,digest) IS NOT NULL
  OR public.reality_read_pinned_builder_triage_review_evidence_v1(ev,digest,review_event,reviewer) IS NOT NULL
 THEN RAISE EXCEPTION 'UNSIGNED_OR_UNLEASED_REVIEW_WAS_ADMITTED';END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1
 VALUES(review_event,own,shift,work,src,h,22,reviewer,review_release,'VERIFIED_INVESTIGATION_REVIEW',
  'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY','SHADOW_PENDING',56,gen_random_uuid(),digest,prior);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(reviewer,'INDEPENDENT_INVESTIGATION_REVIEW','STARTED',now(),NULL);
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1
 VALUES(review_lease,'preview-governed-employee-shift-worker',now()-interval '1 second',now()+interval '2 minutes',NULL);
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1 VALUES(reviewer,own,shift,review_release,'NORMAL_SIGNED_SHIFT',
 ARRAY['INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'],h,review_lease,release_sha,'fixture-ref',now());
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES(review_release,release_sha,'fixture-ref',own,shift,
 'CLAIMED_ONCE','REQUALIFY_EXISTING_CONTINUITY_SOURCE',h,now()-interval '2 seconds',now()-interval '1 second','fixture-review-preview',
 jsonb_build_object('target_deployment_id','fixture-review-preview','continuity_root_id',root,
  'original_work_id',work,'source_ref',src,'continuity_head_sha256',h,'continuity_revision',22,
  'diagnostic_only',true,'diagnostic_review_continuation_v1',true,'pinned_builder_triage_event_id',ev,
  'pinned_builder_investigation_receipt_sha256',digest,'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false));
 res:=public.reality_read_pinned_builder_triage_review_evidence_v1(ev,digest,review_event,reviewer);
 IF NOT coalesce(res @> jsonb_build_object('triage_event_id',ev,'investigation_receipt_sha256',digest,'receipt_rechecked_in_ledger',true,
  'review_authorized_by_reader',false,'execution_authorized',false),false)
  OR public.reality_read_pinned_builder_triage_review_evidence_v1(ev,digest,review_event,worker) IS NOT NULL
 THEN RAISE EXCEPTION 'EXACT_ACTIVE_REVIEW_READBACK_FAILED %',res;END IF;
 IF reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,work,src) IS NOT NULL
 THEN RAISE EXCEPTION 'ACTIVE_REVIEW_FALSELY_REPORTED_COMPLETE'; END IF;
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET
  owner_id=own,shift_id=shift,original_work_id=work,source_ref=src,claim_id=review_id,claimed_at=clock_timestamp(),
  frozen_source_head_sha=res->>'pinned_release_sha' WHERE incident_id=incident;
 UPDATE reality_internal.final_loop_resume_events_v1 SET previous_receipt_sha256=digest,
  event_causality_sha256='sha256:'||encode(sha256(convert_to(shift::text||'|'||work||'|'||h||'|22|'||digest||'|'||digest,'UTF8')),'hex')
  WHERE event_id=review_event;
 PERFORM set_config('role','service_role',true);
 BEGIN
  PERFORM public.reality_record_shift_continuity_independent_review_v1(incident,review_id,reviewer,src,h,
    clock_timestamp(),review_event,res->>'pinned_release_sha');
  RAISE EXCEPTION 'PINNED_REVIEW_ACCEPTED_WRONG_PROOF';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'PINNED_TRIAGE_REVIEW_OUTCOME_UNVERIFIED' THEN RAISE;END IF;
 END;
 verdict:=public.reality_record_shift_continuity_independent_review_v1(incident,review_id,reviewer,src,
  'sha256:'||encode(sha256(convert_to(concat_ws('|','PINNED_BUILDER_TRIAGE_SOURCE_V1',review_event::text,reviewer::text,
   digest,res->>'pinned_release_sha',res->>'source_tree_sha',res->>'worker_source_blob_sha',res->>'source_bytes'),'UTF8')),'hex'),
  clock_timestamp(),review_event,res->>'pinned_release_sha');
 PERFORM set_config('role','none',true);
 IF NOT coalesce(verdict @> '{"status":"PINNED_HISTORICAL_SOURCE_REOBSERVED","historical_source_verified":true,"execution_authorized":false,"independent_review_receipt_recorded":true}'::jsonb,false)
 THEN RAISE EXCEPTION 'PINNED_REVIEW_DID_NOT_RECORD_VERIFIED_VERDICT'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||
  jsonb_build_object('diagnostic_incident_id',incident,'diagnostic_evidence_sha256',digest) WHERE claim_id=review_release;
 IF reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,work,src) IS NOT NULL
 THEN RAISE EXCEPTION 'UNCLOSED_REVIEW_FALSELY_REPORTED_COMPLETE'; END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
  worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION',finished_at=clock_timestamp() WHERE run_id=reviewer;
 res:=reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,work,src);
 IF NOT coalesce(res @> jsonb_build_object('incident_id',incident,'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY',
  'historical_source_verified',true,'current_execution_target_qualified',false,'execution_authorized',false,
  'replay_authorized',false,'original_job_completed',false),false)
 THEN RAISE EXCEPTION 'EXACT_COMPLETED_REVIEW_NOT_RETURNED_TO_QUALIFICATION: %',res; END IF;
 -- The qualifier uses the recorder's verified receipt and the independently
 -- bound current source. The historical commit must not become the target.
 PERFORM set_config('reality.fixture_current_source_demand',jsonb_build_object(
   'owner_id',own,'shift_id',shift,'original_work_id',work,'source_ref',src,
   'source_head_sha',repeat('6',40),'source_proof_sha256',h,'qualifier_receipt_sha256',prior,
   'continuity_root_id',root,'continuity_head_sha256',h,'continuity_revision',22,
   'diagnostic_scope','EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY',
   'next_qualified_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY',
   'execution_authorized',false,'installation_authorized',false,'replay_authorized',false,
   'original_job_completed',false,'production_changed',false)::text,true);
 IF NOT coalesce(public.reality_read_qualifier_architecture_diagnostic_v1(shift) @> jsonb_build_object(
   'status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED',
   'historical_review_receipt_sha256',res->'review_receipt_sha256',
   'target_current_source_head_sha',repeat('6',40),
   'execution_authorized',false,'current_execution_target_qualified',false),false)
 THEN RAISE EXCEPTION 'VERIFIED_REVIEW_NOT_USED_FOR_CURRENT_SOURCE_QUALIFICATION'; END IF;
 -- The same qualifier cannot stage successor preparation until review lease closure.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET request_id=review_event,
  runtime_scope=runtime_scope||jsonb_build_object('plan_fingerprint',prior)
  WHERE claim_id=review_release;
 IF reality_internal.read_benchmark_diagnostic_review_preparation_v1(review_event) IS NOT NULL
 THEN RAISE EXCEPTION 'CURRENT_SOURCE_PREPARED_WHILE_REVIEW_LEASE_STILL_OPEN'; END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1
  SET released_at=clock_timestamp() WHERE claim_id=review_lease;
 IF NOT coalesce(reality_internal.read_benchmark_diagnostic_review_preparation_v1(review_event) @> jsonb_build_object(
  'preparation_kind','EXACT_CURRENT_SOURCE_CHECK_PREPARATION',
  'historical_review_receipt_sha256',res->'review_receipt_sha256',
  'target_current_source_head_sha',repeat('6',40),
  'execution_authorized',false,'installation_authorized',false),false)
 THEN RAISE EXCEPTION 'CURRENT_SOURCE_PREPARATION_DID_NOT_CONSUME_CLOSED_VERDICT'; END IF;
 -- Restore the open-lease scenario after independently exercising the gate.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=NULL WHERE claim_id=review_lease;
 -- Use a distinct observed source-only release in the fixture. The trigger,
 -- not the test, creates the exact source event from the completed verdict.
 DECLARE
  sv_release uuid:=gen_random_uuid(); sv_run uuid:=gen_random_uuid(); sv_lease uuid:=gen_random_uuid();
  sv_event uuid; sv_sha text:=repeat('7',40); sv_scope jsonb; sv_result jsonb; sv_observed jsonb;
 BEGIN
  INSERT INTO reality_internal.governed_worker_release_approvals_v1
   (claim_id,release_sha,release_ref,owner_id,shift_id,state,capability_key,approval_receipt_sha256,claimed_at,
    provider_alias_observed_at,provider_alias_observed_deployment_id,runtime_scope,scheduled_alias)
  SELECT sv_release,sv_sha,'source-fixture',own,shift,'CLAIMED_ONCE','REQUALIFY_EXISTING_CONTINUITY_SOURCE',h,now(),
   clock_timestamp()+interval '1 second','source-preview',q||jsonb_build_object(
    'diagnostic_only',true,'current_source_verification_only_v1',true,'target_deployment_id','source-preview',
    'child_execution_enabled',false,'parent_delivery_enabled',false), 'source-fixture-alias'
  FROM (SELECT public.reality_read_qualifier_architecture_diagnostic_v1(shift) q) d;
  sv_event:=reality_internal.notify_final_loop_governed_trigger_v1(shift);
  IF sv_event IS NULL OR reality_internal.notify_final_loop_governed_trigger_v1(shift) IS NOT NULL
  THEN RAISE EXCEPTION 'VERIFIED_REVIEW_DID_NOT_STAGE_ONE_SOURCE_EVENT'; END IF;
  -- These rows emulate the signed transport and worker lease, not source proof.
  INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1
   VALUES(sv_lease,'preview-governed-employee-shift-worker',now()-interval '1 second',now()+interval '2 minutes',NULL);
  INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(sv_run,'SOURCE_CHECK','STARTED',clock_timestamp(),NULL);
  INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1
   VALUES(sv_run,own,shift,sv_release,'NORMAL_SIGNED_SHIFT',ARRAY['VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'],h,
    sv_lease,sv_sha,'source-fixture',clock_timestamp());
  UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=sv_run,
   governed_wake_request_id=97,governed_wake_nonce=gen_random_uuid(),governed_wake_queued_at=clock_timestamp() WHERE event_id=sv_event;
  PERFORM set_config('role','service_role',true);
  sv_scope:=reality_internal.read_exact_current_source_verifier_wake_v1(sv_event,sv_run,sv_lease,sv_sha,true);
  sv_observed:=(sv_scope-ARRAY['target_current_source_head_sha','lease_expires_at','worker_started_at','source_check_only','event_id','worker_lease_id','historical_review_worker_run_id'])||
   jsonb_build_object('wake_event_id',sv_event,'release_sha',sv_sha,
    'expected_source_head_sha',repeat('6',40),'observed_source_head_sha',repeat('6',40),
    'provider_proof_sha256',h,'first_checked_at',clock_timestamp(),'second_checked_at',clock_timestamp(),
    'status','SIGNED_CURRENT_SOURCE_MATCHED_RECEIPT_REQUIRED','independent_source_observation_completed',true,
    'current_execution_target_qualified',false,'canonical_source_receipt_recorded',false,
    'read_only',true,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
  sv_result:=public.reality_settle_exact_current_source_verification_v1(sv_event,sv_run,sv_lease,sv_sha,sv_observed);
  IF NOT coalesce(sv_result @> '{"source_head_matches_qualified_target":true,"canonical_source_receipt_recorded":true,"execution_authorized":false}'::jsonb,false)
   OR NOT coalesce(public.reality_settle_exact_current_source_verification_v1(sv_event,sv_run,sv_lease,sv_sha,NULL)
     @> jsonb_build_object('receipt_sha256',sv_result->'receipt_sha256','receipt_independently_reread',true),false)
   OR public.reality_settle_exact_current_source_verification_v1(sv_event,sv_run,sv_lease,sv_sha,sv_observed) IS NOT NULL
  THEN RAISE EXCEPTION 'CURRENT_SOURCE_RECEIPT_NOT_RECORDED_READ_BACK_ONCE'; END IF;
  PERFORM set_config('role','none',true);
 END;
 PERFORM set_config('reality.fixture_current_source_demand',
   (current_setting('reality.fixture_current_source_demand')::jsonb||jsonb_build_object('continuity_root_id',gen_random_uuid()))::text,true);
 IF public.reality_read_qualifier_architecture_diagnostic_v1(shift)->>'status'='EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED'
 THEN RAISE EXCEPTION 'REVIEW_QUALIFIED_A_DIFFERENT_CONTINUITY_ROOT'; END IF;
 IF reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,'work:'||repeat('f',32),src) IS NOT NULL
  OR reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,work,src||'0') IS NOT NULL
 THEN RAISE EXCEPTION 'UNRELATED_SOURCE_RECEIVED_PINNED_REVIEW'; END IF;
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET independent_verdict=independent_verdict||
  '{"current_execution_target_qualified":true}'::jsonb WHERE incident_id=incident;
 IF reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,work,src) IS NOT NULL
 THEN RAISE EXCEPTION 'CHANGED_REVIEW_VERDICT_ACCEPTED'; END IF;
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET status='REVIEW_CLAIMED',independent_verdict=verdict-'status'-'independent_review_receipt_sha256'-'independent_review_receipt_recorded' WHERE incident_id=incident;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_PENDING',previous_receipt_sha256=prior WHERE event_id=review_event;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='STARTED',finished_at=NULL WHERE run_id=reviewer;
 UPDATE reality_internal.owner_internal_maintenance_jobs_v1 SET build_recovery_decisions=jsonb_set(
  build_recovery_decisions,'{0,observation,worker_source_blob_sha}',to_jsonb(repeat('4',40)));
 IF public.reality_read_pinned_builder_triage_review_evidence_v1(ev,digest,review_event,reviewer) IS NOT NULL
 THEN RAISE EXCEPTION 'ALTERED_PINNED_SOURCE_ACCEPTED';END IF;
END $case$;

-- Reapplying the installable migration over work already in the Ledger must
-- preserve both receipts and signed execution records as-is.
CREATE TEMP TABLE saved_review_ledger_before ON COMMIT DROP AS
 SELECT 'resume' AS kind, to_jsonb(e) AS row_data FROM reality_internal.final_loop_resume_events_v1 e
 UNION ALL SELECT 'review', to_jsonb(r) FROM reality_internal.shift_continuity_independent_reviews_v1 r
 UNION ALL SELECT 'maintenance', to_jsonb(m) FROM reality_internal.owner_internal_maintenance_jobs_v1 m
 UNION ALL SELECT 'worker', to_jsonb(w) FROM reality_internal.signed_worker_actual_runs_v1 w
 UNION ALL SELECT 'incident', to_jsonb(i) FROM reality_internal.owner_shift_continuity_incidents_v1 i
 UNION ALL SELECT 'release', to_jsonb(a) FROM reality_internal.governed_worker_release_approvals_v1 a;
\ir ../supabase/migrations/20261210172500_pinned_builder_triage_review_evidence_v1.sql
DO $upgrade$
DECLARE
 reader text:='public.reality_read_pinned_builder_triage_review_evidence_v1(uuid,text,uuid,uuid)';
 returned text:='reality_internal.read_completed_pinned_builder_review_input_v1(uuid,uuid,text,text)';
BEGIN
 IF NOT EXISTS (SELECT FROM saved_review_ledger_before WHERE kind='maintenance')
 OR EXISTS (
  WITH actual(kind,row_data) AS (
   SELECT 'resume', to_jsonb(e) FROM reality_internal.final_loop_resume_events_v1 e
   UNION ALL SELECT 'review', to_jsonb(r) FROM reality_internal.shift_continuity_independent_reviews_v1 r
   UNION ALL SELECT 'maintenance', to_jsonb(m) FROM reality_internal.owner_internal_maintenance_jobs_v1 m
   UNION ALL SELECT 'worker', to_jsonb(w) FROM reality_internal.signed_worker_actual_runs_v1 w
   UNION ALL SELECT 'incident', to_jsonb(i) FROM reality_internal.owner_shift_continuity_incidents_v1 i
   UNION ALL SELECT 'release', to_jsonb(a) FROM reality_internal.governed_worker_release_approvals_v1 a
  )
  (SELECT * FROM actual EXCEPT ALL SELECT * FROM saved_review_ledger_before)
  UNION ALL
  (SELECT * FROM saved_review_ledger_before EXCEPT ALL SELECT * FROM actual)
 ) THEN RAISE EXCEPTION 'PINNED_REVIEW_MIGRATION_ALTERED_EXISTING_LEDGER'; END IF;
 IF has_function_privilege('anon',reader,'EXECUTE') OR has_function_privilege('authenticated',reader,'EXECUTE')
 OR has_function_privilege('anon',returned,'EXECUTE') OR has_function_privilege('authenticated',returned,'EXECUTE')
 OR NOT has_function_privilege('service_role',reader,'EXECUTE')
 OR NOT has_function_privilege('service_role',returned,'EXECUTE')
 THEN RAISE EXCEPTION 'PINNED_REVIEW_MIGRATION_CHANGED_READER_PRIVILEGES'; END IF;
END $upgrade$;
SELECT 'PINNED_REVIEW_MIGRATION_PRESERVES_SAVED_LEDGER' AS qualification;
ROLLBACK;
