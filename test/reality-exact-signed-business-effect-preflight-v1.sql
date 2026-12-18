\set ON_ERROR_STOP on
-- Provider-free fixture for the actual read-only RPC, not a worker release.
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.owner_business_original_effect_approvals_v1(
 packet_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,
 approval_receipt_sha256 text,continuity_ref text,source_epoch_fingerprint text,authority_state text,
 reserved_worker_run_id uuid,approved_at timestamptz,job_class text,effect_type text,registered_execution_adapter text);
CREATE TABLE reality_internal.final_loop_resume_events_v1(
 event_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,source_receipt_sha256 text,
 release_continuation_claim_id uuid,governed_wake_nonce uuid,state text,parent_continuation_stage text,
 ledger_return_condition_sha256 text,governed_wake_worker_run_id uuid,governed_wake_request_id bigint,
 governed_wake_queued_at timestamptz,signal_next_action text, signal_kind text,continuity_head_sha256 text,
 continuity_revision bigint,previous_receipt_sha256 text,event_causality_sha256 text,governed_wake_requested_at timestamptz);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 claim_id uuid,owner_id uuid,shift_id uuid,release_sha text,state text,capability_key text,
 provider_alias_observed_at timestamptz,claimed_at timestamptz,runtime_scope jsonb,scheduled_alias text,
 expires_at timestamptz,provider_alias_observed_deployment_id text,approval_receipt_sha256 text);
CREATE TABLE reality_internal.governed_employee_shifts_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,status text,
 planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb,mode text);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,worker_key text,released_at timestamptz,
 lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(owner_id uuid,original_work_id text,continuity_ref text,
 source_ref text,source_epoch_fingerprint text);
CREATE OR REPLACE FUNCTION public.reality_read_owner_exact_business_effect_preflight_v1(uuid,text,text,text)
RETURNS jsonb LANGUAGE sql AS $$
 SELECT '{"status":"OWNER_EXACT_BUSINESS_EFFECT_AUTHORITY_PREFLIGHT","shift_id":"00000000-0000-4000-8000-000000000002",
  "canonical_original_admission_verified":true,"canonical_source_current":true,"consented_business_provider_verified":true,
  "registered_executor_independently_verified":true,"independent_final_original_already_present":false,
  "registered_executor_adapter":"reality_demo_v1"}'::jsonb
$$;
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT, UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\i /tmp/reality-exact-business-effect-rpc.sql

CREATE FUNCTION public.effect_fixture_id(integer) RETURNS uuid LANGUAGE sql IMMUTABLE AS
 $$ SELECT ('00000000-0000-4000-8000-'||lpad($1::text,12,'0'))::uuid $$;
INSERT INTO reality_internal.owner_business_original_effect_approvals_v1
 SELECT effect_fixture_id(i),effect_fixture_id(1),effect_fixture_id(2),'work:'||repeat(i::text,32),
 'source:'||i,'sha256:'||repeat(i::text,64),'continuity:'||i,'epoch:'||i,'APPROVED_ONE_USE_NOT_EXECUTED',
 NULL,clock_timestamp()-(case when i=8 then interval '2 minutes' else interval '1 minute' end),'report','INTERNAL_READ','reality_demo_v1'
 FROM (VALUES(7),(8)) AS x(i);
INSERT INTO reality_internal.owner_continuity_qualification_routes_v1
 SELECT owner_id,original_work_id,continuity_ref,source_ref,source_epoch_fingerprint
 FROM reality_internal.owner_business_original_effect_approvals_v1;
INSERT INTO reality_internal.final_loop_resume_events_v1
 SELECT effect_fixture_id(3),owner_id,shift_id,original_work_id,source_ref,approval_receipt_sha256,
 effect_fixture_id(10),effect_fixture_id(4),'SHADOW_PENDING',NULL,NULL,effect_fixture_id(5),1,clock_timestamp(),
 'PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH',NULL,NULL,NULL,NULL,NULL,NULL
 FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=effect_fixture_id(7);
INSERT INTO reality_internal.governed_worker_release_approvals_v1
 SELECT effect_fixture_id(10),owner_id,shift_id,repeat('b',40),'CLAIMED_ONCE','PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH',
 clock_timestamp(),statement_timestamp(),jsonb_build_object(
 'plan_fingerprint','sha256:'||repeat('a',64),'business_effect_event_id',effect_fixture_id(3),'business_effect_packet_id',packet_id,
 'business_effect_approval_receipt_sha256',approval_receipt_sha256,'original_work_id',original_work_id,
 'source_ref',source_ref,'child_execution_enabled',false,'parent_delivery_enabled',false,'target_deployment_id','fixture-preview'),'isolate',
 clock_timestamp()+interval '5 minutes','fixture-preview','sha256:'||repeat('d',64)
 FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE packet_id=effect_fixture_id(7);
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES
 (effect_fixture_id(2),effect_fixture_id(1),'sha256:'||repeat('a',64),now(),NULL,'RUNNING',now()-interval '1 minute',now()+interval '1 hour');
INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 SELECT shift_id,owner_id,plan_fingerprint,'ACTIVE','[{"source_ref":"source:7"}]'::jsonb,'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' FROM reality_internal.governed_employee_shifts_v1;
INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1
 VALUES (effect_fixture_id(6),'preview-governed-employee-shift-worker',NULL,now()+interval '2 minutes',now()-interval '2 seconds');
INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(effect_fixture_id(5),'STARTED',NULL,now());

SET ROLE service_role;
CREATE TEMP TABLE exact_effect_fixture_temp_namespace(init boolean);
CREATE FUNCTION pg_temp.check_exact_effect(ev integer,nonce integer,worker integer,lease integer) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.reality_read_exact_signed_business_effect_preflight_v1(public.effect_fixture_id(1),public.effect_fixture_id(2),
  public.effect_fixture_id(ev),public.effect_fixture_id(nonce),repeat('b',40),'sha256:'||repeat('a',64),
  public.effect_fixture_id(worker),public.effect_fixture_id(lease)) $$;
DO $fixture$
DECLARE proof jsonb;
BEGIN
 proof:=pg_temp.check_exact_effect(3,4,5,6);
 IF NOT coalesce(proof @> jsonb_build_object('packet_id',public.effect_fixture_id(7),
  'status','EXACT_APPROVED_BUSINESS_EFFECT_REGISTERED_HANDLER_REQUIRED','effect_reserved',false,
  'execution_authorized_by_read',false,'original_job_completed',false),false)
  OR pg_temp.check_exact_effect(3,4,5,6) IS DISTINCT FROM proof
  OR pg_temp.check_exact_effect(8,4,5,6) IS NOT NULL OR pg_temp.check_exact_effect(3,8,5,6) IS NOT NULL
  OR pg_temp.check_exact_effect(3,4,8,6) IS NOT NULL OR pg_temp.check_exact_effect(3,4,5,8) IS NOT NULL
 THEN RAISE EXCEPTION 'incorrect exact-effect handoff, sibling substitution, or non-idempotent read'; END IF;
 UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET source_epoch_fingerprint='changed'
  WHERE original_work_id='work:'||repeat('7',32);
 IF pg_temp.check_exact_effect(3,4,5,6) IS NOT NULL THEN RAISE EXCEPTION 'stale source passed preflight'; END IF;
 UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET source_epoch_fingerprint='epoch:7'
  WHERE original_work_id='work:'||repeat('7',32);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()-interval '1 second';
 IF pg_temp.check_exact_effect(3,4,5,6) IS NOT NULL THEN RAISE EXCEPTION 'expired release passed preflight'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()+interval '1 minute',
  provider_alias_observed_deployment_id='another-preview';
 IF pg_temp.check_exact_effect(3,4,5,6) IS NOT NULL THEN RAISE EXCEPTION 'substituted deployment passed preflight'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET provider_alias_observed_deployment_id='fixture-preview';
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope='[{"source_ref":"source:8"}]'::jsonb;
 IF pg_temp.check_exact_effect(3,4,5,6) IS NOT NULL THEN RAISE EXCEPTION 'removed source scope passed preflight'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET source_scope='[{"source_ref":"source:7"}]'::jsonb;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 IF pg_temp.check_exact_effect(3,4,5,6) IS NOT NULL THEN RAISE EXCEPTION 'revoked warrant passed preflight'; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE reserved_worker_run_id IS NOT NULL)
 THEN RAISE EXCEPTION 'read reserved an effect'; END IF;
END $fixture$;

RESET ROLE;
CREATE FUNCTION public.reality_read_final_loop_shared_continuity_guard_v1(uuid)
RETURNS jsonb LANGUAGE sql AS $guard$
 SELECT jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',public.effect_fixture_id(1),
  'shift_id',$1,'continuity_head_sha256','sha256:'||repeat('e',64),'continuity_root_id',public.effect_fixture_id(9),'revision',1)
$guard$;
\i sql/reality-exact-business-effect-wake-stage-v1.sql
-- Clear the prior consumer's synthetic queued row; test the real staging path
-- against the same packet, release and independently supplied guard.
DELETE FROM reality_internal.final_loop_resume_events_v1;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=clock_timestamp()+interval '5 minutes',
 runtime_scope=runtime_scope||jsonb_build_object('source_epoch_fingerprint','epoch:7','production_changed',false,
 'continuity_head_sha256','sha256:'||repeat('e',64),'continuity_revision',1,'continuity_root_id',effect_fixture_id(9));
DO $wake_fixture$
DECLARE route jsonb; ev uuid;
BEGIN
 IF reality_internal.stage_exact_business_effect_wake_v1(effect_fixture_id(10)) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked owner warrant staged an effect wake'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=
  runtime_scope||jsonb_build_object('business_effect_packet_id',effect_fixture_id(8));
 IF reality_internal.stage_exact_business_effect_wake_v1(effect_fixture_id(10)) IS NOT NULL
 THEN RAISE EXCEPTION 'sibling packet substituted for the approval receipt'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=
  runtime_scope||jsonb_build_object('business_effect_packet_id',effect_fixture_id(7));
 route:=reality_internal.read_exact_business_effect_wake_scope_v1(effect_fixture_id(10));
 IF NOT coalesce(route @> jsonb_build_object('event_id',effect_fixture_id(3),'packet_id',effect_fixture_id(7),
  'source_receipt_sha256','sha256:'||repeat('7',64),'execution_authorized',false),false)
 THEN RAISE EXCEPTION 'exact stored approval scope was not recovered'; END IF;
 ev:=reality_internal.stage_exact_business_effect_wake_v1(effect_fixture_id(10));
 IF ev IS DISTINCT FROM effect_fixture_id(3) OR
    reality_internal.stage_exact_business_effect_wake_v1(effect_fixture_id(10)) IS NOT NULL
 THEN RAISE EXCEPTION 'the exact approval did not stage exactly one event'; END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e WHERE e.event_id=ev
   AND e.release_continuation_claim_id=effect_fixture_id(10) AND e.governed_wake_requested_at IS NOT NULL
   AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL)
 THEN RAISE EXCEPTION 'staging claimed work or lost the approved release'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 IF reality_internal.read_exact_business_effect_wake_scope_v1(effect_fixture_id(10)) IS NOT NULL
  OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=ev)
 THEN RAISE EXCEPTION 'revocation erased knowledge or retained authority'; END IF;
END $wake_fixture$;

-- The release gate reads but does not grant authority or claim the staged row.
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at='infinity';
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';
SET ROLE service_role;
DO $admission_fixture$
DECLARE s jsonb;
BEGIN
 SELECT runtime_scope INTO STRICT s FROM reality_internal.governed_worker_release_approvals_v1
 WHERE claim_id=public.effect_fixture_id(10);
 s:=s||jsonb_build_object('owner_id',public.effect_fixture_id(1),'shift_id',public.effect_fixture_id(2),
  'capability_key','PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH',
  'business_effect_preflight_only',true,'independent_business_effect_delivery_ci_verified',true,
  'business_effect_delivery_ci_run_id',22,'gateway_ci_run_id',21);
 IF NOT reality_internal.exact_business_effect_release_scope_current_v1(public.effect_fixture_id(1),public.effect_fixture_id(2),s)
 THEN RAISE EXCEPTION 'exact approval could not qualify for the read-only release'; END IF;
 IF reality_internal.exact_business_effect_release_scope_current_v1(public.effect_fixture_id(1),public.effect_fixture_id(2),
    s||jsonb_build_object('business_effect_packet_id',public.effect_fixture_id(8))) OR
    reality_internal.exact_business_effect_release_scope_current_v1(public.effect_fixture_id(1),public.effect_fixture_id(2),
    s||jsonb_build_object('business_effect_approval_receipt_sha256','sha256:'||repeat('9',64))) OR
    reality_internal.exact_business_effect_release_scope_current_v1(public.effect_fixture_id(1),public.effect_fixture_id(2),
    s||jsonb_build_object('parent_delivery_enabled',true))
 THEN RAISE EXCEPTION 'substitution or broader execution entered release admission'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 IF reality_internal.exact_business_effect_release_scope_current_v1(public.effect_fixture_id(1),public.effect_fixture_id(2),s)
 THEN RAISE EXCEPTION 'revoked warrant still qualified the release'; END IF;
END $admission_fixture$;
RESET ROLE;

-- Compose the real transport and claim with fixture-only provider boundaries.
-- No hosted HTTP calls or worker secret values enter this test.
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
 SELECT jsonb_build_object('status','FINAL_LOOP_SHARED_CONTINUITY_CHECKED','owner_id',public.effect_fixture_id(1),
  'shift_id',$1,'continuity_head_sha256','sha256:'||repeat('e',64),'continuity_root_id',public.effect_fixture_id(9),
  'revision',1,'frozen_shift_scope_sha256','sha256:'||repeat('c',64),'unverified_handoffs',0,
  'first_signal_anchor_verified',true,'worldline_parent_links_verified',true,'shift_scope_authority_event_present',true,
  'read_only',true,'execution_authorized',false,'no_new_executable_authority',true,'original_job_completed',false,
  'production_changed',false,'obligations',jsonb_build_array(jsonb_build_object(
    'original_work_id','work:'||repeat('7',32),'source_ref','https://github.com/maloney2323/Reality/issues/7',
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

\i /tmp/reality-effect-transport-functions.sql
\i sql/reality-exact-signed-same-original-recovery-wake-connection-v2.sql
\i sql/reality-exact-maintenance-install-target-wake-connection-v1.sql
\i sql/reality-exact-saved-chat-ci-wake-connection-v1.sql
\i sql/reality-exact-business-effect-wake-connection-v1.sql
\i /tmp/reality-effect-alias-observation.sql

-- These are the production event hooks, copied from the same pinned source.
CREATE TRIGGER final_loop_governed_release_alias_observed_v1
 AFTER UPDATE OF provider_alias_observed_at ON reality_internal.governed_worker_release_approvals_v1
 FOR EACH ROW WHEN (OLD.provider_alias_observed_at IS NULL AND NEW.provider_alias_observed_at IS NOT NULL)
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
CREATE TRIGGER final_loop_governed_resume_evidence_inserted_v1
 AFTER INSERT ON reality_internal.final_loop_resume_events_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();

DELETE FROM reality_internal.final_loop_resume_events_v1;
UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET lease_expires_at=clock_timestamp()-interval '1 second';
UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE',
 source_scope='[{"source_ref":"https://github.com/maloney2323/Reality/issues/7"}]'::jsonb;
UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET source_ref='https://github.com/maloney2323/Reality/issues/7'
 WHERE original_work_id='work:'||repeat('7',32);
UPDATE reality_internal.owner_business_original_effect_approvals_v1
 SET source_ref='https://github.com/maloney2323/Reality/issues/7',authority_state='AWAITING_EXACT_OWNER_APPROVAL'
 WHERE packet_id=effect_fixture_id(7);
UPDATE reality_internal.governed_worker_release_approvals_v1 SET
 request_id=effect_fixture_id(12),release_ref='fixture-branch',prepared_at=clock_timestamp()-interval '1 minute',
 independent_ci_run_id=22,independent_isolation_proof_sha256='sha256:'||repeat('f',64),
 claimed_at=clock_timestamp()-interval '1 second',provider_alias_observed_at=NULL,
 provider_alias_observed_deployment_id=NULL,scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app',
 runtime_scope=runtime_scope||jsonb_build_object('owner_id',effect_fixture_id(1),'shift_id',effect_fixture_id(2),
  'capability_key','PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH','source_ref','https://github.com/maloney2323/Reality/issues/7',
  'business_effect_preflight_only',true,'independent_business_effect_delivery_ci_verified',true,
  'business_effect_delivery_ci_run_id',22,'gateway_ci_run_id',21,'runtime_database_project_ref','hvkfreoagbrphwghjajw',
  'qualification_database_project_ref','aaaaaaaaaaaaaaaaaaaa','target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'scheduled_alias','reality-signed-worker-maloney2323-5310s-projects.vercel.app','cron_job_id',3,
  'target_deployment_id','dpl_fixturePreview','qualifier_receipt_sha256','sha256:'||repeat('a',64),
  'runtime_same_shift_verified',true,'independent_qualification_branch_verified',true,'independent_gateway_ci_verified',true);
UPDATE reality_internal.owner_business_original_effect_approvals_v1
 SET authority_state='APPROVED_ONE_USE_NOT_EXECUTED' WHERE packet_id=effect_fixture_id(7);
DO $$ BEGIN
 IF EXISTS(SELECT FROM net.fixture_outbox) OR EXISTS(SELECT FROM reality_internal.final_loop_resume_events_v1)
 THEN RAISE EXCEPTION 'owner approval was mistaken for independently observed release authority';END IF;
END $$;

GRANT USAGE ON SCHEMA net TO service_role;
GRANT SELECT ON net.fixture_outbox,reality_internal.final_loop_resume_conditions_v1 TO service_role;
SET ROLE service_role;
CREATE FUNCTION pg_temp.observe_effect_alias(deployment text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.reality_record_review_release_alias_observation_v1(public.effect_fixture_id(1),public.effect_fixture_id(2),
  repeat('b',40),'fixture-branch','reality-signed-worker-maloney2323-5310s-projects.vercel.app',deployment)
$$;
DO $delivery$
DECLARE proof jsonb;
BEGIN
 proof:=pg_temp.observe_effect_alias('dpl_wrongDeployment');
 IF EXISTS(SELECT FROM net.fixture_outbox) THEN RAISE EXCEPTION 'wrong deployment queued a signed worker';END IF;
 proof:=pg_temp.observe_effect_alias('dpl_fixturePreview');
 IF NOT coalesce(proof @> '{"status":"EXACT_BUSINESS_EFFECT_ALIAS_OBSERVED","wake_queued":true,"execution_authorized":false}'::jsonb,false)
 THEN RAISE EXCEPTION 'recorded provider observation did not queue exact wake: %',proof;END IF;
 IF pg_temp.observe_effect_alias('dpl_fixturePreview')->>'status' IS DISTINCT FROM 'EXACT_BUSINESS_EFFECT_ALIAS_ALREADY_OBSERVED_NO_REPLAY'
  OR (SELECT count(*) FROM net.fixture_outbox)<>1
 THEN RAISE EXCEPTION 'duplicate provider readback redelivered work';END IF;
END $delivery$;
RESET ROLE;

-- A sibling that would otherwise satisfy the legacy RESUME claim. The exact
-- release must not take it, even though the sibling's nonce is valid.
INSERT INTO reality_internal.final_loop_resume_events_v1
 (event_id,owner_id,shift_id,original_work_id,source_ref,source_receipt_sha256,governed_wake_nonce,
  governed_wake_request_id,governed_wake_queued_at,signal_next_action,signal_kind,
  continuity_head_sha256,continuity_revision,previous_receipt_sha256)
 VALUES(effect_fixture_id(8),effect_fixture_id(1),effect_fixture_id(2),'work:'||repeat('8',32),
 'https://github.com/maloney2323/Reality/issues/8','sha256:'||repeat('8',64),effect_fixture_id(13),
 123,clock_timestamp(),'SEPARATE_AUTHORIZED_WORK','OTHER_SOURCE_CHANGE','sha256:'||repeat('e',64),1,'sha256:'||repeat('c',64));
INSERT INTO reality_internal.final_loop_resume_conditions_v1
 SELECT owner_id,shift_id,original_work_id,source_ref,signal_kind,continuity_revision,continuity_head_sha256,previous_receipt_sha256
 FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=effect_fixture_id(8);

UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET claimed_at=clock_timestamp(),lease_expires_at=clock_timestamp()+interval '2 minutes';
UPDATE reality_internal.signed_worker_actual_runs_v1 SET started_at=clock_timestamp();

SET ROLE service_role;
CREATE FUNCTION pg_temp.claim_exact_effect(h jsonb,ev uuid,nonce uuid) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.reality_claim_canonical_governed_wake_v1(
  (h->>'x-reality-governed-owner-id')::uuid,(h->>'x-reality-governed-shift-id')::uuid,h->>'x-reality-governed-plan-fingerprint',
  ev,nonce,h->>'x-reality-governed-wake-kind',h->>'x-reality-governed-release-sha',public.effect_fixture_id(5),public.effect_fixture_id(6))
$$;
DO $claim_fixture$
DECLARE h jsonb; eid uuid; nonce uuid; a jsonb; p jsonb;
BEGIN
 SELECT wake_headers INTO STRICT h FROM net.fixture_outbox;
 eid:=(h->>'x-reality-governed-event-id')::uuid;
 nonce:=(h->>'x-reality-governed-wake-nonce')::uuid;
 IF eid IS DISTINCT FROM public.effect_fixture_id(3) OR h->>'x-reality-governed-wake-kind' IS DISTINCT FROM 'RESUME'
  OR pg_temp.claim_exact_effect(h,public.effect_fixture_id(8),public.effect_fixture_id(13))->>'status'='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'
  OR pg_temp.claim_exact_effect(h,eid,public.effect_fixture_id(8))->>'status'='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'
  OR pg_temp.claim_exact_effect(h||'{"x-reality-governed-wake-kind":"RESUME_WITH_LEDGER_RETURN"}'::jsonb,
      eid,nonce)->>'status'='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'
 THEN RAISE EXCEPTION 'wrong signed event or nonce was accepted';END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 IF pg_temp.claim_exact_effect(h,eid,nonce)->>'status'='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'
 THEN RAISE EXCEPTION 'revoked claim advanced';END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';
 a:=pg_temp.claim_exact_effect(h,eid,nonce);
 IF NOT coalesce(a @> '{"status":"CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED","execution_authorized":false}'::jsonb,false)
 THEN RAISE EXCEPTION 'signed worker cannot consume exact wake: %',a;END IF;
 p:=public.reality_read_exact_signed_business_effect_preflight_v1(public.effect_fixture_id(1),public.effect_fixture_id(2),
  eid,nonce,repeat('b',40),'sha256:'||repeat('a',64),public.effect_fixture_id(5),public.effect_fixture_id(6));
 IF NOT coalesce(p @> jsonb_build_object('packet_id',public.effect_fixture_id(7),
  'status','EXACT_APPROVED_BUSINESS_EFFECT_REGISTERED_HANDLER_REQUIRED','effect_reserved',false,'original_job_completed',false),false)
  OR pg_temp.claim_exact_effect(h,eid,nonce)->>'status'='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'
 THEN RAISE EXCEPTION 'wrong read-only result or replay: %',p;END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 IF public.reality_read_exact_signed_business_effect_preflight_v1(public.effect_fixture_id(1),public.effect_fixture_id(2),
  eid,nonce,repeat('b',40),'sha256:'||repeat('a',64),public.effect_fixture_id(5),public.effect_fixture_id(6)) IS NOT NULL
 THEN RAISE EXCEPTION 'revocation after signed claim did not stop readback';END IF;
 IF (SELECT count(*) FROM net.fixture_outbox)<>1
  OR EXISTS(SELECT FROM reality_internal.owner_business_original_effect_approvals_v1 WHERE reserved_worker_run_id IS NOT NULL)
 THEN RAISE EXCEPTION 'read-only worker queued a replay or reserved an effect';END IF;
END $claim_fixture$;
RESET ROLE;
\echo EXACT_APPROVAL_SIGNED_TRANSPORT_READBACK_PASS_FIXTURE_NO_HOSTED_NETWORK
