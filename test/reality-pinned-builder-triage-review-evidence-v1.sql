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
 FROM (SELECT jsonb_build_object('shift_id',shift,'original_candidate_work_id',work) AS snapshot) x;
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
 verdict:=res||jsonb_build_object('schema','reality-pinned-builder-triage-review-receipt-v1','claim_id',review_id,
  'review_worker_run_id',reviewer,'review_event_id',review_event,'provider_proof_sha256',h,
  'historical_source_verified',true,'current_execution_target_qualified',false);
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET status='PINNED_HISTORICAL_SOURCE_REOBSERVED',
  owner_id=own,shift_id=shift,original_work_id=work,source_ref=src,claim_id=review_id,completed_at=now(),
  source_head_sha=repeat('1',40),frozen_source_head_sha=repeat('1',40),current_provider_sha256=h,
  independent_verdict=verdict,receipt_sha256='sha256:'||encode(sha256(convert_to(verdict::text,'UTF8')),'hex') WHERE incident_id=incident;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',previous_receipt_sha256=digest,
  event_causality_sha256='sha256:'||encode(sha256(convert_to(shift::text||'|'||work||'|'||h||'|22|'||digest||'|'||digest,'UTF8')),'hex')
  WHERE event_id=review_event;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||
  jsonb_build_object('diagnostic_incident_id',incident,'diagnostic_evidence_sha256',digest) WHERE claim_id=review_release;
 IF reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,work,src) IS NOT NULL
 THEN RAISE EXCEPTION 'UNCLOSED_REVIEW_FALSELY_REPORTED_COMPLETE'; END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
  worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION',finished_at=now() WHERE run_id=reviewer;
 res:=reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,work,src);
 IF NOT coalesce(res @> jsonb_build_object('incident_id',incident,'next_action','REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY',
  'historical_source_verified',true,'current_execution_target_qualified',false,'execution_authorized',false,
  'replay_authorized',false,'original_job_completed',false),false)
 THEN RAISE EXCEPTION 'EXACT_COMPLETED_REVIEW_NOT_RETURNED_TO_QUALIFICATION: %',res; END IF;
 IF reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,'work:'||repeat('f',32),src) IS NOT NULL
  OR reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,work,src||'0') IS NOT NULL
 THEN RAISE EXCEPTION 'UNRELATED_SOURCE_RECEIVED_PINNED_REVIEW'; END IF;
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET independent_verdict=independent_verdict||
  '{"current_execution_target_qualified":true}'::jsonb WHERE incident_id=incident;
 IF reality_internal.read_completed_pinned_builder_review_input_v1(own,shift,work,src) IS NOT NULL
 THEN RAISE EXCEPTION 'CHANGED_REVIEW_VERDICT_ACCEPTED'; END IF;
 UPDATE reality_internal.shift_continuity_independent_reviews_v1 SET status='REVIEW_CLAIMED',independent_verdict=verdict WHERE incident_id=incident;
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
