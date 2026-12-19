\set ON_ERROR_STOP on
-- Real PostgreSQL transaction tests with prequeued signed-event fixtures. No provider network or trigger proof.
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
 shift_id uuid PRIMARY KEY,owner_id uuid,plan_fingerprint text,authorized_at timestamptz,closed_at timestamptz,status text,
 planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,state text,source_scope jsonb,mode text);
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(claim_id uuid,worker_key text,released_at timestamptz,
 lease_expires_at timestamptz,claimed_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,finished_at timestamptz,started_at timestamptz);
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(owner_id uuid,original_work_id text,continuity_ref text,
 source_ref text,source_epoch_fingerprint text);
create table if not exists reality_internal.owner_qualified_employee_evidence_jobs_v1(
 job_id uuid primary key default gen_random_uuid(),
 owner_id uuid not null,
 shift_id uuid not null references reality_internal.governed_employee_shifts_v1(shift_id),
 inquiry_claim_id uuid not null,
 employee text not null,
 source_ref text not null,
 discovery_evidence_sha256 text not null check(discovery_evidence_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 inquiry_provider_sha256 text not null check(inquiry_provider_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 objective text not null check(length(objective) between 15 and 1500),
 initial_investigation text not null check(length(initial_investigation) between 20 and 2500),
 qualification_receipt_sha256 text not null check(qualification_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 job_type text not null default 'CURRENT_SOURCE_EVIDENCE_PACK'
  check(job_type='CURRENT_SOURCE_EVIDENCE_PACK'),
 phase text not null default 'QUALIFIED_EXECUTABLE'
 check(phase in ('QUALIFIED_EXECUTABLE','EXECUTION_CLAIMED',
  'SUBMITTED_AWAITING_INDEPENDENT_RECHECK','REVIEW_CLAIMED',
  'COMPLETED_INDEPENDENTLY_VERIFIED','BLOCKED_SOURCE_CHANGED',
  'BLOCKED_PROVIDER_OR_WORKER_EVIDENCE')),
 qualified_at timestamptz not null default clock_timestamp(),
 execution_claim_id uuid,execution_worker_run_id uuid,
 execution_claimed_at timestamptz,execution_completed_at timestamptz,
 first_source_proof_sha256 text check(
  first_source_proof_sha256 is null or first_source_proof_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 first_source_title text,first_source_updated_at timestamptz,
 first_source_checked_at timestamptz,
 deliverable jsonb,deliverable_receipt_sha256 text check(
  deliverable_receipt_sha256 is null or deliverable_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 review_claim_id uuid,review_worker_run_id uuid,review_claimed_at timestamptz,
 reviewed_source_sha256 text check(
  reviewed_source_sha256 is null or reviewed_source_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 verified_at timestamptz,independent_receipt_sha256 text check(
  independent_receipt_sha256 is null or independent_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 blocker text,
 installation_authorized boolean not null default false check(installation_authorized=false),
 production_changed boolean not null default false check(production_changed=false),
 original_customer_job_completed boolean not null default false check(original_customer_job_completed=false),
 unique(owner_id,shift_id,employee,source_ref),
 unique(owner_id,shift_id,inquiry_claim_id)
);
CREATE TABLE reality_internal.owner_employee_operating_schedule_v1(
 owner_id uuid,work_key text,employee text,source_ref text,work_kind text,work_state text,
 source_evidence_sha256 text,last_reconciled_at timestamptz,planned_business_date date);
CREATE TABLE reality_internal.employee_temporal_inquiries_v1(
 owner_id uuid,claim_id uuid,employee text,source_ref text,phase text,recommendation text,
 evidence_sha256 text,provider_proof_sha256 text,question text,model_response_id text,next_proof text);
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
\i /tmp/reality-scheduled-canonical-record.sql
\i sql/reality-exact-scheduled-evidence-broker-v1.sql

CREATE FUNCTION public.scheduled_fixture_id(integer) RETURNS uuid LANGUAGE sql IMMUTABLE AS
 $$ SELECT ('00000000-0000-4000-8000-'||lpad($1::text,12,'0'))::uuid $$;
CREATE FUNCTION public.scheduled_hash(text) RETURNS text LANGUAGE sql IMMUTABLE AS
 $$ SELECT 'sha256:'||repeat($1,64) $$;
CREATE FUNCTION public.scheduled_source(integer) RETURNS text LANGUAGE sql IMMUTABLE AS
 $$ SELECT 'https://github.com/maloney2323/Reality/issues/'||$1::text $$;

INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES
 (scheduled_fixture_id(2),scheduled_fixture_id(1),scheduled_hash('a'),now(),NULL,'RUNNING',
  now()-interval '2 hours',now()+interval '1 hour');
INSERT INTO reality_internal.governed_employee_completion_warrants_v1
 SELECT shift_id,owner_id,plan_fingerprint,'ACTIVE',
 jsonb_build_array(jsonb_build_object('source_ref',scheduled_source(12)),jsonb_build_object('source_ref',scheduled_source(13))),
 'UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' FROM reality_internal.governed_employee_shifts_v1;
INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES
 (scheduled_fixture_id(6),'preview-governed-employee-shift-worker',NULL,now()+interval '4 minutes',now()-interval '5 seconds');
INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES
 (scheduled_fixture_id(5),'STARTED',NULL,now());
INSERT INTO reality_internal.owner_employee_operating_schedule_v1
 SELECT scheduled_fixture_id(1),'schedule:'||repeat('b',64),'Casey',scheduled_source(i),
 'SOURCE_INVESTIGATION','CURRENT_SOURCE_REVIEW_REQUIRED',scheduled_hash('f'),now(),current_date-1
 FROM (VALUES(12),(13)) as x(i);
INSERT INTO reality_internal.employee_temporal_inquiries_v1
 SELECT scheduled_fixture_id(1),scheduled_fixture_id(i+20),'Casey',scheduled_source(i),
 'RECORDED','INVESTIGATE_MORE',scheduled_hash('f'),scheduled_hash('e'),
 'What does the current source establish?', 'resp_fixture', 'Check the current source evidence'
 FROM (VALUES(12),(13)) as x(i);
INSERT INTO reality_internal.owner_qualified_employee_evidence_jobs_v1(
 job_id,owner_id,shift_id,inquiry_claim_id,employee,source_ref,discovery_evidence_sha256,inquiry_provider_sha256,
 objective,initial_investigation,qualification_receipt_sha256,qualified_at)
 SELECT scheduled_fixture_id(i),scheduled_fixture_id(1),scheduled_fixture_id(2),scheduled_fixture_id(i+20),
 'Casey',scheduled_source(i),scheduled_hash('f'),scheduled_hash('e'),'Gather the exact evidence pack',
 'Existing recorded investigation',scheduled_hash('c'),now()-make_interval(mins=>i)
 FROM (VALUES(12),(13)) as x(i);
-- The sibling (13) is older than exact item (12). Same receipt by design:
-- a lookup by shift, priority or receipt alone is insufficient.
INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES
 (scheduled_fixture_id(10),scheduled_fixture_id(1),scheduled_fixture_id(2),repeat('b',40),'CLAIMED_ONCE',
 'EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY',now()-interval '2 seconds',now()-interval '15 seconds',
 jsonb_build_object('plan_fingerprint',scheduled_hash('a'),'scheduled_evidence_event_id',scheduled_fixture_id(3),
 'scheduled_evidence_job_id',scheduled_fixture_id(12),'scheduled_evidence_inquiry_claim_id',scheduled_fixture_id(32),
 'scheduled_evidence_work_key','schedule:'||repeat('b',64),'scheduled_evidence_qualification_receipt_sha256',scheduled_hash('c'),
 'scheduled_evidence_source_epoch_sha256',scheduled_hash('f'),'original_work_id','work:'||repeat('f',32),
 'source_ref',scheduled_source(12),'target_deployment_id','fixture','child_execution_enabled',false,'parent_delivery_enabled',false,
 'production_changed',false),'fixture-alias',now()+interval '5 minutes','fixture',scheduled_hash('d'));
INSERT INTO reality_internal.final_loop_resume_events_v1 VALUES
 (scheduled_fixture_id(3),scheduled_fixture_id(1),scheduled_fixture_id(2),'work:'||repeat('f',32),
 scheduled_source(12),scheduled_hash('c'),scheduled_fixture_id(10),scheduled_fixture_id(4),'SHADOW_PENDING',NULL,NULL,
 scheduled_fixture_id(5),100,now(),'EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY','QUALIFIER_PROOF_CHANGED',
 scheduled_hash('f'),1,scheduled_hash('d'),scheduled_hash('a'),now());

SET ROLE service_role;
CREATE TEMP TABLE scheduled_scope_init(initialized boolean);
CREATE FUNCTION pg_temp.scheduled(phase text,claim uuid DEFAULT NULL,evidence jsonb DEFAULT NULL,
 event_num integer DEFAULT 3,nonce_num integer DEFAULT 4,lease_num integer DEFAULT 6) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.reality_deliver_exact_scheduled_evidence_v1(phase,public.scheduled_fixture_id(1),public.scheduled_fixture_id(2),
 public.scheduled_fixture_id(event_num),public.scheduled_fixture_id(nonce_num),repeat('b',40),
 public.scheduled_hash('a'),public.scheduled_fixture_id(5),public.scheduled_fixture_id(lease_num),claim,evidence);
$$;
DO $fixture$
DECLARE reply jsonb; claim uuid; evidence jsonb; digest text;
BEGIN
 IF (pg_temp.scheduled('claim',event_num=>13)->>'status') IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_WITHHELD'
  OR (pg_temp.scheduled('claim',nonce_num=>13)->>'status') IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_WITHHELD'
  OR (pg_temp.scheduled('claim',lease_num=>13)->>'status') IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_WITHHELD'
 THEN RAISE EXCEPTION 'alternative signed scope was not rejected';END IF;
 reply:=pg_temp.scheduled('claim');
 IF reply->>'status' IS DISTINCT FROM 'QUALIFIED_EVIDENCE_JOB_SIGNED_CLAIMED'
  OR reply->>'job_id' IS DISTINCT FROM public.scheduled_fixture_id(12)::text
  OR pg_temp.scheduled('claim') IS DISTINCT FROM reply
 THEN RAISE EXCEPTION 'exact job claim or idempotency failed: %',reply;END IF;
 claim:=(reply->>'execution_claim_id')::uuid;
 IF (pg_temp.scheduled('read',claim)->>'status') IS DISTINCT FROM 'EXACT_EVIDENCE_PROVIDER_READ_ALLOWED'
 THEN RAISE EXCEPTION 'read refused for exact active scope';END IF;
 evidence:=jsonb_build_object('p_job_id',public.scheduled_fixture_id(12),'p_worker_run_id',public.scheduled_fixture_id(5),
  'p_execution_claim_id',claim,'p_source_ref',public.scheduled_source(12),'p_source_proof_sha256',public.scheduled_hash('e'),
  'p_source_title','Exact source','p_source_updated_at',now()-interval '1 day','p_source_checked_at',now(),
  'p_source_excerpt','Untrusted source snapshot');
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='REVOKED';
 IF (pg_temp.scheduled('record',claim,evidence)->>'status') IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_WITHHELD'
 THEN RAISE EXCEPTION 'revoked permit did not block recording';END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET state='ACTIVE';
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET lease_expires_at=now()-interval '1 second';
 IF (pg_temp.scheduled('read',claim)->>'status') IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_WITHHELD'
 THEN RAISE EXCEPTION 'expired lease permitted a read';END IF;
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET lease_expires_at=now()+interval '2 minutes';
 IF (pg_temp.scheduled('record',claim,evidence||jsonb_build_object('p_job_id',public.scheduled_fixture_id(13)))->>'status')
  IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_WITHHELD' THEN RAISE EXCEPTION 'sibling accepted on record';END IF;
 reply:=pg_temp.scheduled('record',claim,evidence);
 digest:=reply->>'evidence_deliverable_sha256';
 IF reply->>'status' IS DISTINCT FROM 'EXECUTABLE_SOURCE_EVIDENCE_PACK_SUBMITTED'
  OR coalesce(digest,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'exact evidence writer did not submit: %',reply;END IF;
 reply:=pg_temp.scheduled('claim');
 IF reply->>'status' IS DISTINCT FROM 'EXACT_EVIDENCE_DELIVERABLE_READBACK'
  OR reply->>'evidence_deliverable_sha256' IS DISTINCT FROM digest
  OR (pg_temp.scheduled('record',claim,evidence)->>'status') IS DISTINCT FROM 'EXACT_SCHEDULED_EVIDENCE_WITHHELD'
  OR EXISTS(SELECT 1 FROM reality_internal.owner_qualified_employee_evidence_jobs_v1
   WHERE job_id=public.scheduled_fixture_id(13) AND (phase<>'QUALIFIED_EXECUTABLE' OR execution_claim_id IS NOT NULL))
 THEN RAISE EXCEPTION 'lost reply replay or sibling change';END IF;
END $fixture$;
RESET ROLE;
SELECT 'EXACT_SCHEDULED_EVIDENCE_BROKER_FENCED_WRITE_AND_READBACK_FIXTURE' AS result;
