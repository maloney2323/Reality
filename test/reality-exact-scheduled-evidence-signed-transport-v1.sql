\set ON_ERROR_STOP on
-- Run after the broker fixture against the real canonical trigger and claim.
CREATE SCHEMA vault;
CREATE SCHEMA net;
CREATE TABLE vault.decrypted_secrets(name text,decrypted_secret text);
INSERT INTO vault.decrypted_secrets VALUES
 ('reality_riley_preview_worker_token_20261107',repeat('f',64)),
 ('reality_riley_preview_vercel_bypass_20261107','fixture-only-bypass');
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 owner_id uuid,shift_id uuid,original_work_id text,source_ref text,condition_kind text,
 continuity_revision bigint,continuity_head_sha256 text,subscribed_receipt_sha256 text);
CREATE TABLE net._http_response(id bigint,created timestamptz,status_code int,timed_out boolean,error_msg text,content text);
CREATE TABLE net.fixture_outbox(id bigint GENERATED ALWAYS AS IDENTITY,url text,body jsonb,wake_headers jsonb);
CREATE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds int)
RETURNS bigint LANGUAGE sql AS $$
 INSERT INTO net.fixture_outbox(url,body,wake_headers)
 VALUES ($1,$2,$3-'Authorization'-'x-vercel-protection-bypass') RETURNING id
$$;
CREATE FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(uuid,text,text)
RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
CREATE FUNCTION reality_internal.read_observed_successor_wake_predecessor_v1(uuid)
RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD request_id uuid, ADD release_ref text, ADD prepared_at timestamptz, ADD independent_ci_run_id bigint,
 ADD independent_isolation_proof_sha256 text, ADD activation_dispatch jsonb;
ALTER TABLE reality_internal.governed_preview_shift_worker_leases_v1 ADD next_wake_at timestamptz;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN state SET DEFAULT 'SHADOW_PENDING';
-- The fixture supplies snapshots that the canonical release gate must verify;
-- neither the gate, alias recording, Auto Trigger nor claim is replaced.
CREATE OR REPLACE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
RETURNS jsonb LANGUAGE sql AS $guard$
 SELECT jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',public.scheduled_fixture_id(1),
  'shift_id',$1,'continuity_head_sha256','sha256:'||repeat('e',64),'continuity_root_id',public.scheduled_fixture_id(9),
  'revision',1,'frozen_shift_scope_sha256','sha256:'||repeat('c',64),'unverified_handoffs',0,
  'first_signal_anchor_verified',true,'worldline_parent_links_verified',true,'shift_scope_authority_event_present',true,
  'read_only',true,'execution_authorized',false,'no_new_executable_authority',true,'original_job_completed',false,
  'production_changed',false,'obligations',jsonb_build_array(jsonb_build_object(
    'original_work_id','work:'||repeat('f',32),'source_ref','https://github.com/maloney2323/Reality/issues/12',
    'qualifier_receipt_sha256','sha256:'||repeat('a',64),'qualifier_digest_verified',true,
    'continuity_identity_verified',true,'source_proof_verified',true,'execution_permitted_by_handoff',false,
    'independent_original_outcome_verified',false)))
$guard$;
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(uuid)
RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.reality_read_final_loop_shared_continuity_guard_v1($1)||
  jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
   'plan_fingerprint','sha256:'||repeat('a',64))
$$;
CREATE FUNCTION public.reality_read_governed_worker_release_schedule_v1(bigint)
RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','GOVERNED_RELEASE_CRON_SCHEDULE_READ_ONLY',
  'host','reality-signed-worker-maloney2323-5310s-projects.vercel.app','active',true,
  'credential_values_exposed',false,'method','POST','endpoint_path','/api/reality/governed-employee-shift-worker','read_only',true)
$$;


CREATE TRIGGER final_loop_governed_release_alias_observed_v1
 AFTER UPDATE OF provider_alias_observed_at ON reality_internal.governed_worker_release_approvals_v1
 FOR EACH ROW WHEN (OLD.provider_alias_observed_at IS NULL AND NEW.provider_alias_observed_at IS NOT NULL)
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
CREATE TRIGGER final_loop_governed_resume_evidence_inserted_v1
 AFTER INSERT ON reality_internal.final_loop_resume_events_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
DELETE FROM reality_internal.final_loop_resume_events_v1;
-- Isolated fixture reset only: start from a new immutable qualification.
UPDATE reality_internal.owner_qualified_employee_evidence_jobs_v1 SET phase='QUALIFIED_EXECUTABLE',
 qualification_receipt_sha256=public.scheduled_hash('9'),execution_claim_id=NULL,execution_worker_run_id=NULL,
 execution_claimed_at=NULL,execution_completed_at=NULL,deliverable=NULL,deliverable_receipt_sha256=NULL,
 first_source_proof_sha256=NULL,first_source_title=NULL,first_source_updated_at=NULL,first_source_checked_at=NULL
 WHERE job_id=public.scheduled_fixture_id(12);
INSERT INTO reality_internal.owner_continuity_qualification_routes_v1 VALUES (
 public.scheduled_fixture_id(1),'work:'||repeat('f',32),'fixture-thread',public.scheduled_source(12),public.scheduled_hash('f'));
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at='infinity';
UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET lease_expires_at=clock_timestamp()-interval '1 second';
UPDATE reality_internal.governed_worker_release_approvals_v1 SET
 request_id=public.scheduled_fixture_id(14),release_ref='fixture-branch',prepared_at=clock_timestamp()-interval '1 minute',
 independent_ci_run_id=22,independent_isolation_proof_sha256=public.scheduled_hash('f'),
 claimed_at=clock_timestamp()-interval '1 second',provider_alias_observed_at=NULL,
 provider_alias_observed_deployment_id=NULL,scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app',
 runtime_scope=runtime_scope||jsonb_build_object('owner_id',scheduled_fixture_id(1),'shift_id',scheduled_fixture_id(2),
  'scheduled_evidence_qualification_receipt_sha256',scheduled_hash('9'),
  'capability_key','EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY','continuity_root_id',scheduled_fixture_id(9),
  'continuity_head_sha256',scheduled_hash('e'),'continuity_revision',1,'gateway_ci_run_id',21,
  'runtime_database_project_ref','hvkfreoagbrphwghjajw','qualification_database_project_ref','aaaaaaaaaaaaaaaaaaaa',
  'target_environment','CANONICAL_BENCHMARK_PREVIEW','scheduled_alias','reality-signed-worker-maloney2323-5310s-projects.vercel.app',
  'cron_job_id',3,'target_deployment_id','dpl_fixturePreview','qualifier_receipt_sha256',scheduled_hash('a'),
  'runtime_same_shift_verified',true,'independent_qualification_branch_verified',true,
  'independent_gateway_ci_verified',true,'exact_runtime_database_contract_verified',true,
  'scheduled_evidence_read_only',true,'independent_scheduled_evidence_delivery_ci_verified',true,
  'scheduled_evidence_delivery_ci_run_id',22);
DO $$ BEGIN
 IF EXISTS(SELECT FROM net.fixture_outbox)
 THEN RAISE EXCEPTION 'staged qualification alone was mistaken for observed release authority'; END IF;
END $$;
-- Only the provider response is a fixture. Actual SQL must independently
-- check scope, record the exact observed alias and queue the existing wake.
SET ROLE service_role;
DO $admission$
DECLARE r jsonb; s jsonb; host text:='reality-signed-worker-maloney2323-5310s-projects.vercel.app';
 own uuid:=public.scheduled_fixture_id(1); sh uuid:=public.scheduled_fixture_id(2);
BEGIN
 SELECT runtime_scope INTO STRICT s FROM reality_internal.governed_worker_release_approvals_v1;
 r:=public.reality_check_exact_scheduled_evidence_release_scope_v1(own,sh,host,s);
 IF r->>'status' IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_CURRENT_READ_ONLY'
  OR r->>'execution_authorized' IS DISTINCT FROM 'false'
  OR r->>'release_activated' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'exact scheduled release check did not qualify read-only: %',r;END IF;
 r:=public.reality_check_exact_scheduled_evidence_release_scope_v1(own,sh,host,
  s||jsonb_build_object('scheduled_evidence_source_epoch_sha256',public.scheduled_hash('2')));
 IF r->>'status' IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_UNVERIFIED'
 THEN RAISE EXCEPTION 'wrong scheduled source epoch was qualified: %',r;END IF;
 r:=public.reality_check_exact_scheduled_evidence_release_scope_v1(own,sh,host,
  s||jsonb_build_object('scheduled_evidence_job_id',public.scheduled_fixture_id(13)));
 IF r->>'status' IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_UNVERIFIED'
 THEN RAISE EXCEPTION 'sibling scheduled job was qualified: %',r;END IF;
 r:=public.reality_record_review_release_alias_observation_v1(own,sh,repeat('b',40),'fixture-branch',host,'dpl_fixturePreview');
 IF r->>'status' IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_ALIAS_OBSERVED'
  OR r->>'wake_queued' IS DISTINCT FROM 'true' OR r->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'exact observed alias did not queue the existing wake: %',r;END IF;
 r:=public.reality_record_review_release_alias_observation_v1(own,sh,repeat('b',40),'fixture-branch',host,'dpl_fixturePreview');
 IF r->>'status' IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_ALIAS_ALREADY_OBSERVED_NO_REPLAY'
 THEN RAISE EXCEPTION 'duplicate alias observation was not fenced: %',r;END IF;
END $admission$;
RESET ROLE;
DO $$ BEGIN
 IF (SELECT count(*) FROM net.fixture_outbox)<>1 THEN
  RAISE EXCEPTION 'existing trigger did not emit exactly one scheduled evidence wake';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM net.fixture_outbox o
   JOIN reality_internal.final_loop_resume_events_v1 e ON e.governed_wake_request_id=o.id
   WHERE e.event_id=scheduled_fixture_id(3) AND e.source_receipt_sha256=scheduled_hash('9')
    AND o.wake_headers->>'x-reality-governed-event-id'=e.event_id::text
    AND o.wake_headers->>'x-reality-governed-wake-nonce'=e.governed_wake_nonce::text
    AND o.wake_headers->>'x-reality-governed-wake-kind'='RESUME'
    AND e.governed_wake_worker_run_id IS NULL)
 THEN RAISE EXCEPTION 'canonical signed notification did not name the exact qualified item'; END IF;
 PERFORM reality_internal.notify_final_loop_governed_trigger_v1(scheduled_fixture_id(2));
 IF (SELECT count(*) FROM net.fixture_outbox)<>1 THEN RAISE EXCEPTION 'duplicate exact wake'; END IF;
END $$;
UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET claimed_at=clock_timestamp(),
 lease_expires_at=clock_timestamp()+interval '4 minutes' WHERE claim_id=scheduled_fixture_id(6);
UPDATE reality_internal.signed_worker_actual_runs_v1 SET started_at=clock_timestamp() WHERE run_id=scheduled_fixture_id(5);
GRANT USAGE ON SCHEMA net TO service_role;
GRANT SELECT ON net.fixture_outbox,reality_internal.final_loop_resume_conditions_v1 TO service_role;
SET ROLE service_role;
DO $transport$
DECLARE nonce uuid; accepted jsonb; consumed jsonb;
BEGIN
 SELECT governed_wake_nonce INTO STRICT nonce FROM reality_internal.final_loop_resume_events_v1
 WHERE event_id=public.scheduled_fixture_id(3);
 accepted:=public.reality_claim_canonical_governed_wake_v1(public.scheduled_fixture_id(1),public.scheduled_fixture_id(2),
  public.scheduled_hash('a'),public.scheduled_fixture_id(3),nonce,'RESUME',repeat('b',40),
  public.scheduled_fixture_id(5),public.scheduled_fixture_id(6));
 IF accepted->>'status' IS DISTINCT FROM 'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED' THEN
  RAISE EXCEPTION 'canonical worker could not claim exact schedule: %',accepted;
 END IF;
 consumed:=public.reality_deliver_exact_scheduled_evidence_v1('claim',public.scheduled_fixture_id(1),public.scheduled_fixture_id(2),
  public.scheduled_fixture_id(3),nonce,repeat('b',40),public.scheduled_hash('a'),
  public.scheduled_fixture_id(5),public.scheduled_fixture_id(6));
 IF consumed->>'status' IS DISTINCT FROM 'QUALIFIED_EVIDENCE_JOB_SIGNED_CLAIMED'
  OR consumed->>'job_id' IS DISTINCT FROM public.scheduled_fixture_id(12)::text
 THEN RAISE EXCEPTION 'exact signed event did not reach the schedule broker: %',consumed; END IF;
END $transport$;
RESET ROLE;
SELECT 'EXACT_SCHEDULED_EVIDENCE_EXISTING_AUTO_TRIGGER_TO_SIGNED_CLAIM_FIXTURE_NO_NETWORK' AS result;
