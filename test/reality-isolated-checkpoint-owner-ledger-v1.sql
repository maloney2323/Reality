\set ON_ERROR_STOP on
-- Disposable PostgreSQL fixture only. No deployment or external provider.
BEGIN;
DO $roles$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF;
 -- The disposable PostgreSQL instance must match the managed service role.
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
  CREATE ROLE service_role BYPASSRLS;
 ELSE
  ALTER ROLE service_role BYPASSRLS;
 END IF;
END $roles$;
CREATE SCHEMA reality_internal;
CREATE SCHEMA cron;
CREATE SCHEMA auth;
CREATE SCHEMA vault;
CREATE SCHEMA net;
CREATE TABLE vault.decrypted_secrets(name text PRIMARY KEY,decrypted_secret text);
CREATE TABLE net.fixture_requests(url text,headers jsonb);
CREATE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer)
RETURNS bigint LANGUAGE plpgsql AS $fixture$
BEGIN
 INSERT INTO net.fixture_requests VALUES(url,headers);
 RETURN 1;
END $fixture$;
CREATE TABLE reality_internal.final_loop_resume_conditions_v1(
 shift_id uuid,owner_id uuid,original_work_id text,source_ref text,condition_kind text,
 subscribed_receipt_sha256 text,continuity_head_sha256 text,continuity_revision bigint,
 next_qualified_action text,unresolved_proof_gates jsonb,proposed_transition text,
 PRIMARY KEY(shift_id,original_work_id,condition_kind));
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
 $fn$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $fn$;
GRANT USAGE ON SCHEMA reality_internal,auth TO service_role,authenticated;
CREATE TABLE public.universe_events(event_id uuid PRIMARY KEY,payload jsonb,provenance jsonb);
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid,owner_id uuid,authorized_at timestamptz,closed_at timestamptz);
\ir ../supabase/migrations/20261119040000_bounded_preview_shift_worker_wake.sql
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,started_at timestamptz,finished_at timestamptz,worker_stage text DEFAULT 'ISOLATED_CHECKPOINT_REVIEW');
CREATE TABLE reality_internal.final_loop_resume_events_v1(event_id uuid,owner_id uuid,shift_id uuid,
 original_work_id text,source_ref text,continuity_head_sha256 text,continuity_revision integer,signal_kind text,event_causality_sha256 text,
 signal_next_action text,state text DEFAULT 'SHADOW_PENDING',governed_wake_nonce uuid,governed_wake_request_id bigint,
 created_at timestamptz DEFAULT clock_timestamp(),governed_wake_requested_at timestamptz,
 governed_wake_queued_at timestamptz,governed_wake_worker_run_id uuid,release_continuation_claim_id uuid,
 source_receipt_sha256 text,previous_receipt_sha256 text,observed_at timestamptz);
GRANT SELECT ON public.universe_events,reality_internal.governed_employee_shifts_v1,
 reality_internal.governed_preview_shift_worker_leases_v1,reality_internal.signed_worker_actual_runs_v1 TO service_role;
GRANT UPDATE ON reality_internal.governed_preview_shift_worker_leases_v1,reality_internal.signed_worker_actual_runs_v1 TO service_role;
GRANT SELECT,UPDATE ON reality_internal.final_loop_resume_events_v1 TO service_role;
GRANT SELECT ON reality_internal.final_loop_resume_conditions_v1 TO service_role;
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(
 incident_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 owner_id uuid NOT NULL,shift_id uuid NOT NULL,kind text NOT NULL,evidence_key text NOT NULL,
 error_summary text NOT NULL,evidence_sha256 text NOT NULL,source_evidence jsonb NOT NULL,
 phase text NOT NULL DEFAULT 'DETECTED',
 CONSTRAINT owner_shift_continuity_incidents_v1_kind_check CHECK(kind='ELIGIBLE_WORK_NO_DISPATCH'),
 UNIQUE(owner_id,shift_id,kind,evidence_key));
GRANT SELECT,INSERT ON reality_internal.owner_shift_continuity_incidents_v1 TO service_role;
-- Same callback entry point as the installed existing resume trigger. The
-- transport procedure below is production source; net here is a test double.
CREATE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fixture$
BEGIN
 IF TG_TABLE_NAME='governed_preview_shift_worker_leases_v1' THEN
  PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL); RETURN NEW;
 END IF;
 UPDATE reality_internal.final_loop_resume_events_v1
 SET governed_wake_requested_at=pg_catalog.clock_timestamp() WHERE event_id=NEW.event_id;
 PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
 RETURN NEW;
END $fixture$;
CREATE TRIGGER final_loop_governed_release_v1 AFTER UPDATE OF released_at ON reality_internal.governed_preview_shift_worker_leases_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
CREATE TRIGGER final_loop_governed_resume_v1 AFTER INSERT ON reality_internal.final_loop_resume_events_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
\ir ../sql/reality-governed-signed-worker-release-control-plane-v1.sql
\ir ../sql/reality-isolated-checkpoint-owner-ledger-connection-v1.sql
-- Exercise the shipped identity predicate before replacing it with the
-- private fixture selector. GitHub runners must not impersonate the real DB.
DO $identity$ BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM
  (encode(sha256(convert_to((pg_control_system()).system_identifier::text,'UTF8')),'hex')
   = 'fa3e88b6e23b69a111adcc3229278e1533accae0021123a3c5453126ddf1c6db') THEN
  RAISE EXCEPTION 'NATIVE_ISOLATED_DATABASE_IDENTITY_MISMATCH';
 END IF;
END $identity$;
CREATE OR REPLACE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1()
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $fixture$
 SELECT current_setting('reality.fixture.database_project_ref',true)='txqgqqievsttobujcsli'
$fixture$;
-- Test double for an independently supplied preparation scope. The
-- production closeout must reject authority-bearing or wrong-source scope.
CREATE FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)
RETURNS jsonb LANGUAGE sql STABLE AS $fixture$
 SELECT nullif(current_setting('reality.fixture.qualified_preparation_scope',true),'')::jsonb
 WHERE $1::text=(nullif(current_setting('reality.fixture.qualified_preparation_scope',true),'')::jsonb->>'shift_id')
  AND $2=(nullif(current_setting('reality.fixture.qualified_preparation_scope',true),'')::jsonb->>'original_work_id')
  AND $3=(nullif(current_setting('reality.fixture.qualified_preparation_scope',true),'')::jsonb->>'review_receipt_sha256')
$fixture$;
DO $test$
DECLARE
 own uuid:='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
 sh uuid:='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
 hist uuid:='cccccccc-cccc-4ccc-cccc-cccccccccccc';
 ev uuid:='dddddddd-dddd-4ddd-dddd-dddddddddddd';
 non uuid:='eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee';
 worker uuid:='11111111-1111-4111-8111-111111111111';
 lease uuid:='22222222-2222-4222-8222-222222222222';
 original text:='work:'||repeat('a',32);
 h text:='sha256:'||repeat('b',64);
 release text:=repeat('c',40);
 br text:='reality/isolated-openai-governance-gateway-20261108';
 k text:='REQUALIFY_EXISTING_CONTINUITY_SOURCE';
 target text:='isolated-fixture-only.vercel.app';
 source text:='https://github.com/example/fixture/pull/1';
 data text;
 scope jsonb;
 prepared jsonb;
 approval jsonb;
 readback jsonb;
 claim jsonb;
 review_claim uuid;
 review_scope jsonb;
 review_observation jsonb;
 review_receipt jsonb;
 rid uuid;
 verifier_event uuid:='33333333-3333-4333-8333-333333333333';
 verifier jsonb;
 gap jsonb;
 gap_receipt jsonb;
 gap_key text;
 incident uuid;
 lease_proof jsonb; successor uuid; source_nonce uuid; source_run uuid:=gen_random_uuid(); source_lease uuid:=gen_random_uuid();
 observed jsonb; source_scope jsonb; source_return jsonb;
 qualifier_variant text; qualifier_check jsonb; exact_qualifier_fixture text;
BEGIN
 data:=jsonb_build_object('source_project_ref','hvkfreoagbrphwghjajw','proof',jsonb_build_object(
  'status','EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY','shift_id',sh,'original_work_id',original,
  'source_ref',source,'investigation_receipt_sha256',h,'continuity_head_sha256',h,'continuity_revision',1,
  'owner_id','88888888-8888-4888-8888-888888888888','pinned_release_sha',repeat('1',40),
  'source_tree_sha',repeat('2',40),'worker_source_blob_sha',repeat('3',40),'source_bytes',1024,
  'incident_id','44444444-4444-4444-8444-444444444444','triage_event_id','55555555-5555-4555-8555-555555555555',
  'triage_worker_run_id','66666666-6666-4666-8666-666666666666','continuity_root_id','77777777-7777-4777-8777-777777777777',
  'receipt_rechecked_in_ledger',true,'read_only',true,'execution_authorized',false,'review_authorized_by_reader',false,
  'replay_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false))::text;
 INSERT INTO public.universe_events VALUES(hist,jsonb_build_object('original_verified_export',data,
  'isolated_owner_id',own,'isolated_shift_id',sh),jsonb_build_object('source_project_ref','hvkfreoagbrphwghjajw'));
 scope:=jsonb_build_object('authority_lane','ISOLATED_HISTORICAL_CHECKPOINT','runtime_database_project_ref','txqgqqievsttobujcsli',
  'owner_id',own,'shift_id',sh,'release_sha',release,'release_ref',br,'capability_key',k,'scheduled_alias',target,
  'independent_ci_run_id',10,'provider_release_proof_sha256',h,'independent_isolation_proof_sha256',h,
  'execution_wake_claimed',false,'replay_authorized',false,'installation_authorized',false,'production_changed',false,
  'source_check_only',true,'source_baseline_sha256',h,'source_proof_sha256',h,
  'target_current_source_head_sha',repeat('a',40),'qualifier_receipt_sha256','sha256:'||repeat('c',64),
  'event_id',ev,'nonce',non,'archived_evidence_event_id',hist,'verified_export_sha256','sha256:'||encode(sha256(convert_to(data,'UTF8')),'hex'),
  'eligibility_sha256',h,'plan_fingerprint',h,'target_deployment_id','dpl_fixture','original_work_id',original,
  'source_ref',source,'investigation_receipt_sha256',h,'continuity_head_sha256',h,'continuity_revision',1);
 INSERT INTO vault.decrypted_secrets VALUES
  ('reality_final_loop_isolated_worker_url_v1','https://'||target||'/api/reality/governed-employee-shift-worker'),
  ('reality_final_loop_isolated_worker_token_v1',repeat('e',64)),
  ('reality_final_loop_isolated_worker_bypass_v1','fixture-only-token');
 PERFORM set_config('reality.runtime.isolated_checkpoint_wake_enabled','true',true);
 PERFORM set_config('reality.runtime.isolated_checkpoint_release_sha',release,true);
 PERFORM set_config('role','service_role',true);
 PERFORM set_config('reality.fixture.database_project_ref','hvkfreoagbrphwghjajw',true);
 prepared:=public.reality_prepare_governed_signed_worker_release_v1(own,sh,target,release,br,k,repeat('d',40),br,10,h,h,scope);
 IF prepared->>'status' IS DISTINCT FROM 'ISOLATED_CHECKPOINT_PREPARATION_SCOPE_UNVERIFIED' THEN RAISE EXCEPTION 'wrong database accepted: %',prepared;END IF;
 PERFORM set_config('reality.fixture.database_project_ref','txqgqqievsttobujcsli',true);
 prepared:=public.reality_prepare_governed_signed_worker_release_v1(own,sh,target,release,br,k,repeat('d',40),br,10,h,h,scope);
 IF prepared->>'status' IS DISTINCT FROM 'SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'
  OR prepared->>'execution_authorized' IS DISTINCT FROM 'false'
  OR EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1)
 THEN RAISE EXCEPTION 'preparation created authority or failed: %',prepared;END IF;
 IF NOT coalesce(prepared->'runtime_scope'->'reviewer_assignment' @> jsonb_build_object(
  'schema','reality-isolated-checkpoint-independent-reviewer-assignment-v1',
  'reviewer_function_id','quality_security_reliability','review_event_id',ev,
  'shift_id',sh,'original_work_id',original,'investigation_receipt_sha256',h,
  'historical_incident_id','44444444-4444-4444-8444-444444444444',
  'triage_worker_run_id','66666666-6666-4666-8666-666666666666',
  'independent_review_recorded',false,'execution_authorized',false),false)
  OR prepared->'runtime_scope'->'reviewer_assignment'->>'assignment_receipt_sha256' IS DISTINCT FROM
   'sha256:'||encode(sha256(convert_to(((prepared->'runtime_scope'->'reviewer_assignment')-'assignment_receipt_sha256')::text,'UTF8')),'hex')
 THEN RAISE EXCEPTION 'new reviewer assignment not linked to immutable receipt: %',prepared;END IF;
 IF public.reality_prepare_governed_signed_worker_release_v1(own,sh,target,release,br,k,repeat('d',40),br,10,h,h,
  scope||jsonb_build_object('reviewer_assignment',jsonb_build_object('reviewer_function_id','software_engineering')))->>'status'
  IS DISTINCT FROM 'ISOLATED_CHECKPOINT_REVIEWER_ASSIGNMENT_UNVERIFIED'
 THEN RAISE EXCEPTION 'caller supplied reviewer assignment accepted';END IF;
 rid:=(prepared->>'request_id')::uuid;
 IF public.reality_read_governed_signed_worker_release_approval_v1(own,sh,release,target,k)->>'status'
  IS DISTINCT FROM 'SIGNED_RELEASE_EXACT_OWNER_APPROVAL_NOT_FOUND' THEN RAISE EXCEPTION 'pending evidence is not approval';END IF;
 PERFORM set_config('role','authenticated',true);
 PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('request.jwt.claim.sub','99999999-9999-4999-8999-999999999999',true);
 approval:=public.reality_owner_approve_governed_signed_worker_release_v1(rid,prepared->>'proposal_fingerprint');
 IF approval->>'status' IS DISTINCT FROM 'SIGNED_RELEASE_EXACT_OWNER_PACKET_NOT_APPROVABLE' THEN RAISE EXCEPTION 'foreign owner passed';END IF;
 PERFORM set_config('request.jwt.claim.sub',own::text,true);
 approval:=public.reality_owner_approve_governed_signed_worker_release_v1(rid,prepared->>'proposal_fingerprint');
 IF approval->>'status' IS DISTINCT FROM 'EXACT_PREVIEW_RELEASE_OWNER_APPROVED' THEN RAISE EXCEPTION 'approval failed: %',approval;END IF;
 PERFORM set_config('role','service_role',true);
 readback:=public.reality_read_governed_signed_worker_release_approval_v1(own,sh,release,target,k);
 IF readback->>'authority_origin' IS DISTINCT FROM 'EXACT_ISOLATED_OWNER_CHAT_APPROVAL'
  OR readback->>'receipt_sha256' IS DISTINCT FROM approval->>'receipt_sha256' THEN RAISE EXCEPTION 'unverified approval readback';END IF;
 claim:=public.reality_claim_governed_signed_worker_release_v1(own,sh,release,br,k,target,repeat('d',40),br,10);
 IF claim->>'status' IS DISTINCT FROM 'SIGNED_RELEASE_EXACT_ONE_USE_AUTHORITY_MISSING'
 THEN RAISE EXCEPTION 'generic release path consumed isolated authority';END IF;
 PERFORM set_config('role','none',true);
 IF (SELECT count(*) FROM net.fixture_requests)<>1 OR NOT EXISTS(SELECT 1 FROM net.fixture_requests
  WHERE url='https://'||target||'/api/reality/governed-employee-shift-worker'
  AND headers->>'x-reality-governed-event-id'=ev::text AND headers->>'x-reality-governed-wake-nonce'=non::text)
 THEN RAISE EXCEPTION 'existing Auto Trigger did not enqueue the exact authorized wake once';END IF;
 IF (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1
   WHERE event_id=ev AND shift_id=sh AND owner_id=own
    AND original_work_id=original AND source_ref=source
    AND signal_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
    AND source_receipt_sha256=h AND previous_receipt_sha256=approval->>'receipt_sha256')<>1
  OR (SELECT count(*) FROM reality_internal.final_loop_resume_conditions_v1
   WHERE shift_id=sh AND owner_id=own AND original_work_id=original
    AND condition_kind='VERIFIED_INVESTIGATION_REVIEW'
    AND subscribed_receipt_sha256=approval->>'receipt_sha256')<>1
 THEN RAISE EXCEPTION 'review event and condition must match the existing reviewer contract';END IF;
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1
  (claim_id,worker_key,claimed_at,lease_expires_at,next_wake_at,released_at) VALUES
  (lease,'preview-governed-employee-shift-worker',clock_timestamp()-interval '3 seconds',clock_timestamp()+interval '2 minutes',clock_timestamp(),NULL);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(worker,'STARTED',clock_timestamp(),NULL);
 PERFORM set_config('role','service_role',true);
 claim:=public.reality_claim_canonical_governed_wake_v1(own,sh,h,ev,worker,'DIAGNOSTIC',release,worker,lease,approval->>'receipt_sha256');
 IF claim->>'status' IS DISTINCT FROM 'ISOLATED_EXACT_WAKE_MISSING_STALE_OR_CONSUMED'
 THEN RAISE EXCEPTION 'wrong nonce was consumed: %',claim;END IF;
 claim:=public.reality_claim_canonical_governed_wake_v1(own,sh,h,ev,non,'DIAGNOSTIC',release,
 '66666666-6666-4666-8666-666666666666',lease,approval->>'receipt_sha256');
 IF claim->>'status' IS DISTINCT FROM 'ISOLATED_CHECKPOINT_REVIEWER_ASSIGNMENT_UNVERIFIED'
 THEN RAISE EXCEPTION 'historical triage worker accepted as independent reviewer: %',claim;END IF;
 claim:=public.reality_claim_canonical_governed_wake_v1(own,sh,h,ev,non,'DIAGNOSTIC',release,worker,lease,approval->>'receipt_sha256');
 IF claim->>'status' IS DISTINCT FROM 'ISOLATED_EXACT_WAKE_DURABLY_CLAIMED'
  OR claim->>'execution_authorized' IS DISTINCT FROM 'false'
  OR claim->>'reviewer_assignment_receipt_sha256' IS DISTINCT FROM prepared->'runtime_scope'->'reviewer_assignment'->>'assignment_receipt_sha256'
  OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1
   WHERE event_id=ev AND governed_wake_worker_run_id=worker AND release_continuation_claim_id::text=claim->>'claim_id')
 THEN RAISE EXCEPTION 'exact claim failed: %',claim;END IF;
 review_claim:=(claim->>'claim_id')::uuid;
 claim:=public.reality_claim_canonical_governed_wake_v1(own,sh,h,ev,non,'DIAGNOSTIC',release,worker,lease,approval->>'receipt_sha256');
 IF claim->>'status' IS DISTINCT FROM 'ISOLATED_EXACT_WAKE_MISSING_STALE_OR_CONSUMED'
 THEN RAISE EXCEPTION 'replay not rejected: %',claim;END IF;

 IF (SELECT payload->>'original_verified_export' FROM public.universe_events WHERE event_id=hist) IS DISTINCT FROM data
 OR EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1)
 THEN RAISE EXCEPTION 'reviewer assignment rewrote history or fabricated a shift';END IF;

 -- This is Ledger acceptance for an independently supplied verifier event.
 -- It deliberately does not claim operational delivery or recovery.
 PERFORM set_config('role','none',true);
 verifier:=jsonb_build_object('event_type','INDEPENDENT_OPERATIONAL_READBACK_FAILURE_CONFIRMED',
  'owner_id',own,'shift_id',sh,'original_work_id',original,'source_ref',source,
  'runtime_database_project_ref','txqgqqievsttobujcsli','continuity_head_sha256',h,'continuity_revision',1,
  'worker_run_id',worker,'lease_id',lease,'approval_receipt_sha256',approval->>'receipt_sha256',
  'source_id','operational_incidents','classification','READ_UNAVAILABLE','independent_readback_verified',true,
  'observation_receipt_sha256',h,'execution_authorized',false,'production_changed',false);
 INSERT INTO public.universe_events VALUES(verifier_event,verifier,
  jsonb_build_object('source','reality_existing_signed_independent_readback_verifier'));
 gap_key:='sha256:'||encode(sha256(convert_to(concat_ws('|','verified-operational-readback-failure-v1',
  own,sh,original,source,'txqgqqievsttobujcsli',h,1,'operational_incidents'),'UTF8')),'hex');
 gap:=jsonb_build_object('source_id','operational_incidents','classification','READ_UNAVAILABLE','idempotency_key',gap_key,
  'observation_receipt_sha256',h,'verifier_event_id',verifier_event,
  'verifier_receipt_sha256','sha256:'||encode(sha256(convert_to(verifier::text,'UTF8')),'hex'),'execution_authorized',false);
 PERFORM set_config('role','service_role',true);
 gap_receipt:=public.reality_observe_signed_shift_no_progress_v1(sh,worker,verifier_event,gap);
 IF gap_receipt->>'status' IS DISTINCT FROM 'OPERATIONAL_READBACK_INCIDENT_SCOPE_UNVERIFIED'
 THEN RAISE EXCEPTION 'unclaimed lease admitted: %',gap_receipt;END IF;
 gap_receipt:=public.reality_observe_signed_shift_no_progress_v1(sh,worker,lease,
  gap||jsonb_build_object('verifier_receipt_sha256','sha256:'||repeat('f',64)));
 IF gap_receipt->>'status' IS DISTINCT FROM 'OPERATIONAL_READBACK_VERIFIER_RECEIPT_UNVERIFIED'
 THEN RAISE EXCEPTION 'wrong verifier digest admitted: %',gap_receipt;END IF;
 gap_receipt:=public.reality_observe_signed_shift_no_progress_v1(sh,worker,lease,gap);
 IF gap_receipt->>'status' IS DISTINCT FROM 'SIGNED_OPERATIONAL_READBACK_INCIDENT_RECORDED'
  OR gap_receipt->>'execution_authorized' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'incident not admitted: %',gap_receipt;END IF;
 incident:=(gap_receipt->>'event_id')::uuid;
 readback:=public.reality_read_signed_infrastructure_blocker_v1(own,sh,incident,gap_key);
 IF NOT coalesce(readback @> jsonb_build_object('status','SIGNED_OPERATIONAL_READBACK_INCIDENT_READBACK',
  'event_id',incident,'source_evidence_sha256',gap_receipt->>'source_evidence_sha256',
  'idempotency_key',gap_key,'source_id','operational_incidents','classification','READ_UNAVAILABLE',
  'independent_verified',true,'execution_authorized',false,'phase','DETECTED'),false)
 THEN RAISE EXCEPTION 'independent incident readback failed: %',readback;END IF;
 gap_receipt:=public.reality_observe_signed_shift_no_progress_v1(sh,worker,lease,gap);
 IF gap_receipt->>'event_id' IS DISTINCT FROM incident::text
  OR (SELECT count(*) FROM reality_internal.owner_shift_continuity_incidents_v1)<>1
 THEN RAISE EXCEPTION 'duplicate readback incident: %',gap_receipt;END IF;
 review_scope:=public.reality_record_isolated_checkpoint_review_v1(review_claim,worker,ev);
 IF review_scope->>'status' IS DISTINCT FROM 'ISOLATED_INDEPENDENT_REVIEW_SCOPE_VERIFIED'
 OR review_scope->'historical_proof'->>'owner_id' IS DISTINCT FROM '88888888-8888-4888-8888-888888888888'
 OR review_scope->>'owner_id' IS DISTINCT FROM own::text
 THEN RAISE EXCEPTION 'signed historical review scope not independently readable: %',review_scope;END IF;
 review_observation:=jsonb_build_object('status','PINNED_BUILDER_TRIAGE_SOURCE_INDEPENDENTLY_REOBSERVED',
  'owner_id','88888888-8888-4888-8888-888888888888','shift_id',sh,'incident_id','44444444-4444-4444-8444-444444444444',
  'original_work_id',original,'review_event_id',ev,'review_worker_run_id',worker,'investigation_receipt_sha256',h,
  'pinned_release_sha',repeat('1',40),'source_tree_sha',repeat('2',40),'worker_source_blob_sha',repeat('3',40),
  'provider_proof_sha256','sha256:'||encode(sha256(convert_to(concat_ws('|','PINNED_BUILDER_TRIAGE_SOURCE_V1',
    ev::text,worker::text,h,repeat('1',40),repeat('2',40),repeat('3',40),'1024'),'UTF8')),'hex'),
  'historical_source_verified',true,'current_execution_target_qualified',false,'independent_review_receipt_recorded',false,
  'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 IF public.reality_record_isolated_checkpoint_review_v1(review_claim,worker,ev,review_observation||jsonb_build_object('provider_proof_sha256',h))->>'status'
 IS DISTINCT FROM 'ISOLATED_REVIEW_OBSERVATION_UNVERIFIED' THEN RAISE EXCEPTION 'incorrect provider proof recorded';END IF;
 review_receipt:=public.reality_record_isolated_checkpoint_review_v1(review_claim,worker,ev,review_observation);
 IF review_receipt->>'status' IS DISTINCT FROM 'PINNED_HISTORICAL_SOURCE_REOBSERVED'
 OR review_receipt->>'receipt_independently_reread' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'independent review receipt not recorded: %',review_receipt;END IF;
 readback:=public.reality_record_isolated_checkpoint_review_v1(review_claim,worker,ev);
 IF readback->>'receipt_independently_reread' IS DISTINCT FROM 'true'
 OR readback->>'independent_review_receipt_sha256' IS DISTINCT FROM review_receipt->>'independent_review_receipt_sha256'
 THEN RAISE EXCEPTION 'independent review readback failed: %',readback;END IF;
 IF public.reality_record_isolated_checkpoint_review_v1(review_claim,worker,ev,review_observation)->>'status'
 IS DISTINCT FROM 'ISOLATED_REVIEW_ALREADY_RECORDED_NO_REPLAY' THEN RAISE EXCEPTION 'review replay accepted';END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 WHERE condition_kind='QUALIFIER_DIAGNOSTIC_DEMAND')
 THEN RAISE EXCEPTION 'unclosed review staged successor';END IF;
 PERFORM set_config('role','none',true);
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
 worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION',finished_at=clock_timestamp() WHERE run_id=worker;
 PERFORM set_config('role','service_role',true);
 readback:=public.reality_read_isolated_checkpoint_review_continuation_v1(review_claim,worker,ev);
 IF readback->>'status' IS DISTINCT FROM 'ISOLATED_REVIEW_CURRENT_SOURCE_OBLIGATION_RECORDED'
 OR readback->>'independent_review_receipt_sha256' IS DISTINCT FROM review_receipt->>'independent_review_receipt_sha256'
 OR readback->>'current_execution_target_qualified' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'real worker completion trigger did not preserve next obligation: %',readback;END IF;
 PERFORM set_config('role','none',true);
 IF (SELECT count(*) FROM net.fixture_requests)<>1
 THEN RAISE EXCEPTION 'incident admission itself dispatched a new wake';END IF;
 SELECT event_id INTO STRICT successor FROM reality_internal.final_loop_resume_events_v1
 WHERE signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND governed_wake_request_id IS NULL AND shift_id=sh
 AND previous_receipt_sha256=review_receipt->>'independent_review_receipt_sha256';
 PERFORM set_config('role','service_role',true);
 IF public.reality_release_governed_shift_worker_run_v1(lease)->>'status' IS DISTINCT FROM 'WAKE_RELEASED'
 THEN RAISE EXCEPTION 'real review release failed';END IF;
 PERFORM set_config('role','none',true);
 PERFORM reality_internal.notify_final_loop_governed_trigger_v1(sh);
 SELECT governed_wake_nonce INTO STRICT source_nonce FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=successor;
 IF source_nonce IS NULL OR source_nonce=non OR (SELECT count(*) FROM net.fixture_requests)<>2
 OR (SELECT count(*) FROM net.fixture_requests WHERE headers->>'x-reality-governed-event-id'=successor::text
  AND headers->>'x-reality-governed-wake-nonce'=source_nonce::text)<>1
 THEN RAISE EXCEPTION 'source check must be automatically delivered once after review lease closure';END IF;
 PERFORM set_config('role','service_role',true);
 IF public.reality_claim_governed_shift_worker_run_v1(source_lease)->>'status' IS DISTINCT FROM 'WAKE_COALESCED_ACTIVE_OR_COOLDOWN'
 THEN RAISE EXCEPTION 'ordinary lease cooldown was weakened';END IF;
 PERFORM set_config('role','none',true);
 -- Advance the fixture through cooldown without waiting four minutes. The
 -- real claim must overwrite the old singleton row, not keep both leases.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET next_wake_at=clock_timestamp() WHERE claim_id=lease;
 PERFORM set_config('role','service_role',true);
 IF public.reality_claim_governed_shift_worker_run_v1(source_lease)->>'status' IS DISTINCT FROM 'WAKE_CLAIMED'
 THEN RAISE EXCEPTION 'real successor lease claim failed';END IF;
 PERFORM set_config('role','none',true);
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 WHERE claim_id=lease)
 THEN RAISE EXCEPTION 'fixture did not replace the review lease';END IF;
 INSERT INTO reality_internal.signed_worker_actual_runs_v1 VALUES(source_run,'STARTED',clock_timestamp(),NULL,'EXACT_SIGNED_CURRENT_SOURCE_VERIFICATION');
 PERFORM set_config('role','service_role',true);
 IF public.reality_claim_isolated_current_source_v1(own,sh,successor,non,h,release,'dpl_fixture',source_run,source_lease,h) IS NOT NULL
 OR public.reality_claim_isolated_current_source_v1(own,sh,successor,source_nonce,h,release,'dpl_fixture',worker,source_lease,h) IS NOT NULL
 OR public.reality_claim_isolated_current_source_v1(own,sh,successor,source_nonce,h,release,'dpl_fixture',source_run,source_lease,'sha256:'||repeat('f',64)) IS NOT NULL
 THEN RAISE EXCEPTION 'stale or unrelated source wake accepted';END IF;
 PERFORM set_config('role','none',true);
 SELECT runtime_scope->'isolated_review_lease_closure' INTO STRICT lease_proof
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id=review_claim;
 IF lease_proof->>'lease_id' IS DISTINCT FROM lease::text
 OR lease_proof->>'review_receipt_sha256' IS DISTINCT FROM review_receipt->>'independent_review_receipt_sha256'
 THEN RAISE EXCEPTION 'exact review lease closure not preserved';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope-'isolated_review_lease_closure'
 WHERE claim_id=review_claim;
 PERFORM set_config('role','service_role',true);
 IF public.reality_claim_isolated_current_source_v1(own,sh,successor,source_nonce,h,release,'dpl_fixture',source_run,source_lease,h) IS NOT NULL
 THEN RAISE EXCEPTION 'successor accepted without durable review lease closure';END IF;
 PERFORM set_config('role','none',true);
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=runtime_scope||jsonb_build_object('isolated_review_lease_closure',lease_proof)
 WHERE claim_id=review_claim;
 PERFORM set_config('role','service_role',true);
 claim:=public.reality_claim_isolated_current_source_v1(own,sh,successor,source_nonce,h,release,'dpl_fixture',source_run,source_lease,h);
 source_scope:=claim->'source_check_scope';
 IF claim->>'status' IS DISTINCT FROM 'ISOLATED_CURRENT_SOURCE_CLAIMED'
  OR source_scope->>'historical_review_receipt_sha256' IS DISTINCT FROM review_receipt->>'independent_review_receipt_sha256'
  OR public.reality_claim_isolated_current_source_v1(own,sh,successor,source_nonce,h,release,'dpl_fixture',source_run,source_lease,h) IS NOT NULL
 THEN RAISE EXCEPTION 'source claim or replay fence failed: %',claim;END IF;
 observed:=(source_scope-ARRAY['target_current_source_head_sha','lease_expires_at','worker_started_at','source_check_only','event_id','worker_lease_id','historical_review_worker_run_id'])||
  jsonb_build_object('status','SIGNED_CURRENT_SOURCE_CHANGED_RECEIPT_REQUIRED','expected_source_head_sha',repeat('a',40),
   'wake_event_id',successor,'release_sha',release,'observed_source_head_sha',repeat('b',40),'provider_proof_sha256',h,
   'first_checked_at',clock_timestamp(),'second_checked_at',clock_timestamp(),
   'independent_source_observation_completed',true,'current_execution_target_qualified',false,
   'canonical_source_receipt_recorded',false,'read_only',true,'original_job_completed',false,
   'installation_authorized',false,'production_changed',false);
 IF public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release,
  observed||jsonb_build_object('status','SIGNED_CURRENT_SOURCE_MATCHED_RECEIPT_REQUIRED')) IS NOT NULL
 THEN RAISE EXCEPTION 'source drift presented as match';END IF;
 -- Exercise the matched branch in a subtransaction, then roll back only
 -- this fixture branch to test drift from the identical saved checkpoint.
 BEGIN
  PERFORM public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release,
   observed||jsonb_build_object('status','SIGNED_CURRENT_SOURCE_MATCHED_RECEIPT_REQUIRED','observed_source_head_sha',repeat('a',40)));
  source_return:=public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release);
  IF source_return->>'source_head_matches_qualified_target' IS DISTINCT FROM 'true'
   OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 WHERE condition_kind='QUALIFIER_PROOF_CHANGED')
  THEN RAISE EXCEPTION 'premature source qualification';END IF;
  PERFORM set_config('reality.fixture.qualified_preparation_scope',jsonb_build_object(
    'schema','reality-qualified-diagnostic-test-scope-v1','status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED',
    'owner_id',own,'shift_id',sh,'original_work_id',original,'source_ref',source,
    'source_head_sha',source_return->>'observed_source_head_sha',
    'review_receipt_sha256',source_return->>'historical_review_receipt_sha256',
    'continuity_head_sha256',source_return->>'continuity_head_sha256',
    'continuity_revision',source_return->'continuity_revision','grant_receipt_sha256',h,
    'read_only',true,'test_preparation_authorized',true,'ci_provider_dispatch_authorized',false,
    'external_publication_authorized',false,'execution_authorized',false,'installation_authorized',false,
    'business_execution_authorized',false,'replay_authorized',false,'original_job_completed',false,'production_changed',false)::text,true);
  exact_qualifier_fixture:=current_setting('reality.fixture.qualified_preparation_scope');
  FOREACH qualifier_variant IN ARRAY ARRAY['unavailable','authority_drift','source_drift'] LOOP
   BEGIN
    PERFORM set_config('reality.fixture.qualified_preparation_scope',CASE qualifier_variant
     WHEN 'unavailable' THEN ''
     WHEN 'authority_drift' THEN (exact_qualifier_fixture::jsonb||'{"ci_provider_dispatch_authorized":true}'::jsonb)::text
     ELSE (exact_qualifier_fixture::jsonb||jsonb_build_object('source_head_sha',repeat('f',40)))::text END,true);
    UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
     worker_stage='CURRENT_SOURCE_VERIFICATION_RESPONSE_PUBLICATION',finished_at=clock_timestamp() WHERE run_id=source_run;
    qualifier_check:=public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release)
      ->'frozen_preparation_qualification';
    IF NOT coalesce(qualifier_check @> jsonb_build_object(
     'status',CASE WHEN qualifier_variant='unavailable' THEN 'EXISTING_FROZEN_PREPARATION_SCOPE_UNAVAILABLE'
       ELSE 'EXISTING_FROZEN_PREPARATION_SCOPE_MISMATCH' END,
     'qualified_scope_sha256',NULL,'frozen_test_claim_created',false,'execution_authorized',false,'installation_authorized',false),false)
    THEN RAISE EXCEPTION 'invalid independent qualifier advanced: %',qualifier_variant;END IF;
    RAISE EXCEPTION USING ERRCODE='Z0012',MESSAGE='rollback qualifier negative variant';
   EXCEPTION WHEN SQLSTATE 'Z0012' THEN NULL;
   END;
  END LOOP;
  UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
   worker_stage='CURRENT_SOURCE_VERIFICATION_RESPONSE_PUBLICATION',finished_at=clock_timestamp() WHERE run_id=source_run;
  source_return:=public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release);
  IF source_return->>'qualification_obligation_independently_reread' IS DISTINCT FROM 'true'
   OR source_return->>'execution_authorized' IS DISTINCT FROM 'false'
   OR NOT coalesce(source_return->'frozen_preparation_qualification' @> jsonb_build_object(
    'status','EXISTING_FROZEN_PREPARATION_SCOPE_MATCHED_READ_ONLY','source_event_id',successor,
    'source_receipt_sha256',source_return->>'receipt_sha256','frozen_test_claim_created',false,
    'execution_authorized',false,'installation_authorized',false),false)
   OR coalesce(source_return#>>'{frozen_preparation_qualification,qualified_scope_sha256}','')!~'^sha256:[a-f0-9]{64}$'
  THEN RAISE EXCEPTION 'completed match lacked independently readable qualification handoff'; END IF;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1
   WHERE shift_id=sh AND original_work_id=original AND condition_kind='QUALIFIER_PROOF_CHANGED'
    AND subscribed_receipt_sha256=source_return->>'receipt_sha256'
    AND next_qualified_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC')
   OR source_return->>'execution_authorized' IS DISTINCT FROM 'false'
   OR source_return->>'original_job_completed' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'matched receipt did not reach the distinct test qualifier';END IF;
  RAISE EXCEPTION USING ERRCODE='Z0011',MESSAGE='rollback matched fixture branch';
 EXCEPTION WHEN SQLSTATE 'Z0011' THEN NULL;
 END;
 PERFORM public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release,observed);
 source_return:=public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release);
 IF source_return->>'receipt_independently_reread' IS DISTINCT FROM 'true'
 OR source_return->>'source_head_matches_qualified_target' IS DISTINCT FROM 'false'
 OR source_return->>'next_qualified_action' IS DISTINCT FROM 'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
 OR source_return->>'original_job_completed' IS DISTINCT FROM 'false'
 OR public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release,observed) IS NOT NULL
 THEN RAISE EXCEPTION 'source drift receipt not preserved: %',source_return;END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED',
  worker_stage='CURRENT_SOURCE_VERIFICATION_RESPONSE_PUBLICATION',finished_at=clock_timestamp() WHERE run_id=source_run;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1
   WHERE shift_id=sh AND owner_id=own AND original_work_id=original AND condition_kind='QUALIFIER_PROOF_CHANGED'
    AND subscribed_receipt_sha256=source_return->>'receipt_sha256'
    AND next_qualified_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY')
 THEN RAISE EXCEPTION 'drift did not return to the same original';END IF;
 source_return:=public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release);
 IF source_return->>'qualification_obligation_independently_reread' IS DISTINCT FROM 'true'
  OR source_return->>'next_qualified_action' IS DISTINCT FROM 'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
  OR source_return->'frozen_preparation_qualification' IS DISTINCT FROM 'null'::jsonb
 THEN RAISE EXCEPTION 'completed drift lacked independently readable requalification handoff'; END IF;
 IF public.reality_settle_isolated_current_source_verification_v1(successor,source_run,source_lease,release,observed)
  IS NOT NULL THEN RAISE EXCEPTION 'post-completion write accepted'; END IF;
 PERFORM set_config('role','none',true);
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=source_lease;
 IF (SELECT count(*) FROM net.fixture_requests)<>2 OR
  (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1)<>2
 THEN RAISE EXCEPTION 'source closeout replayed a consumed wake or dispatched without authority';END IF;
END $test$;
ROLLBACK;

