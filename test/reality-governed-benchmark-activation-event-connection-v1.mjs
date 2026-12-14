import {readFileSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import assert from 'node:assert/strict';
const candidate=readFileSync(new URL('../sql/reality-governed-benchmark-activation-event-connection-v1.sql',import.meta.url),'utf8');
const qualifier=readFileSync(new URL('../sql/reality-final-loop-qualifier-architecture-recovery-connection-v1.sql',import.meta.url),'utf8');
const begin=qualifier.indexOf('CREATE OR REPLACE FUNCTION reality_internal.read_observed_successor_wake_predecessor_v1(');
const endToken='END $wake_predecessor_proof$;';
const end=qualifier.indexOf(endToken,begin);
assert(begin>=0&&end>begin);
assert.match(qualifier,/AND reality_internal\.read_observed_successor_wake_predecessor_v1\(a\.request_id\) IS NULL/);
const posture=readFileSync(new URL('../supabase/migrations/20261215001000_project_typed_activation_outcome_v1.sql',import.meta.url),'utf8');
const transport=candidate+'\n'+qualifier.slice(begin,end+endToken.length)+'\n'+posture;
const fixtures=`
CREATE SCHEMA reality_internal; CREATE SCHEMA vault; CREATE SCHEMA net; CREATE SCHEMA auth; CREATE SCHEMA extensions; CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
DO $fixture$BEGIN IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon;END IF; IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated;END IF; IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role;END IF;END$fixture$;
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,state text,mode text,plan_fingerprint text,source_scope jsonb,benchmark_activation_delegation_history jsonb);
CREATE TABLE reality_internal.governed_employee_shifts_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,closed_at timestamptz,authorized_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(request_id uuid primary key,owner_id uuid,shift_id uuid,state text,expires_at timestamptz,approval_receipt_sha256 text,claim_id uuid,capability_key text,runtime_scope jsonb,release_sha text,release_ref text,scheduled_alias text,provider_release_proof_sha256 text,independent_isolation_proof_sha256 text,proposal_fingerprint text,provider_alias_observed_at timestamptz,prepared_at timestamptz DEFAULT clock_timestamp(),previous_release_sha text,previous_release_ref text,provider_alias_observed_deployment_id text,claimed_at timestamptz);
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(owner_id uuid,source_ref text,intake_family text,reconciliation_receipt_sha256 text,reconciliation_next_action text,reconciliation_snapshot jsonb,reconciliation_checked_at timestamptz);
CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1(owner_id uuid,shift_id uuid,incident_id uuid DEFAULT gen_random_uuid(),evidence_sha256 text,phase text DEFAULT 'DETECTED',kind text,evidence_key text,error_summary text,source_evidence jsonb,UNIQUE(owner_id,shift_id,kind,evidence_key));
CREATE TABLE reality_internal.governed_preview_shift_worker_leases_v1(worker_key text,lease_expires_at timestamptz,released_at timestamptz);
INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES('preview-governed-employee-shift-worker',now()+interval '5 minutes',null);
CREATE TABLE vault.decrypted_secrets(name text,decrypted_secret text);
CREATE TABLE public.fixture_network_calls(url text,body jsonb);
CREATE TABLE net._http_response(id bigint,status_code int,timed_out boolean,error_msg text,created timestamptz,content text);
CREATE TABLE net.http_request_queue(id bigint);
ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN activation_authority jsonb;
ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN independent_ci_run_id bigint;
CREATE TABLE reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id uuid,owner_id uuid,shift_id uuid,release_claim_id uuid,running_release_sha text,running_release_ref text,operating_lane text,registered_capabilities text[],release_receipt_sha256 text,recorded_at timestamptz);
CREATE TABLE reality_internal.signed_worker_actual_runs_v1(run_id uuid,status text,worker_stage text,started_at timestamptz,finished_at timestamptz,interrupted_evidence_failure_v1 jsonb);
CREATE TABLE reality_internal.final_loop_resume_events_v1(event_id uuid,owner_id uuid,shift_id uuid,original_work_id text,source_ref text,continuity_head_sha256 text,continuity_revision bigint,state text,signal_kind text,source_receipt_sha256 text,governed_wake_worker_run_id uuid,release_continuation_claim_id uuid);
CREATE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds int) RETURNS bigint LANGUAGE plpgsql AS $f$ BEGIN INSERT INTO public.fixture_network_calls VALUES(url,body); RETURN 122+(SELECT count(*) FROM public.fixture_network_calls);END $f$;
CREATE FUNCTION public.fid(n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $f$ SELECT ('00000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid $f$;
CREATE FUNCTION public.h(c text) RETURNS text LANGUAGE sql IMMUTABLE AS $f$ SELECT 'sha256:'||repeat(c,64) $f$;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $f$ SELECT public.fid(1) $f$;
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $f$ SELECT '{"role":"authenticated"}'::jsonb $f$;
INSERT INTO vault.decrypted_secrets VALUES('reality_final_loop_release_operator_token_v1',repeat('a',64));
INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(fid(2),fid(1),h('a'),null,now(),now()-interval '1 hour','infinity'::timestamptz);
INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(fid(2),fid(1),'ACTIVE','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',h('a'),'[{"source_ref":"https://github.com/example/repo/pull/1"}]','[]');
INSERT INTO reality_internal.owner_continuity_qualification_routes_v1 VALUES(fid(1),'https://github.com/example/repo/pull/1','SIGNED_SHIFT_SOURCE',h('b'),'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY',jsonb_build_object('shift_id',fid(2),'original_candidate_work_id','work:'||repeat('c',32)),now());
INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,incident_id,evidence_sha256,phase) VALUES(fid(1),fid(2),fid(3),h('d'),'DETECTED');
-- This fixture isolates the existing canonical grant reader; the production
-- function independently checks the current source, artifact and raw anchor.
CREATE FUNCTION reality_internal.benchmark_activation_grant_current_v1(p_owner uuid,p_shift uuid,p_scope jsonb)
 RETURNS jsonb LANGUAGE sql AS $g$ SELECT benchmark_activation_delegation_history->-1 FROM reality_internal.governed_employee_completion_warrants_v1
 WHERE owner_id=p_owner AND shift_id=p_shift AND state='ACTIVE' AND benchmark_activation_delegation_history->-1->>'state'='ACTIVE'
 AND benchmark_activation_delegation_history->-1->>'source_ref'=p_scope->>'source_ref'
 AND benchmark_activation_delegation_history->-1->>'original_work_id'=p_scope->>'original_work_id' $g$;
CREATE FUNCTION reality_internal.read_final_loop_verified_investigation_v1(uuid,uuid,text,text,text,bigint)
 RETURNS jsonb LANGUAGE sql AS $f$ SELECT NULL::jsonb $f$;
CREATE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(uuid)
 RETURNS jsonb LANGUAGE sql AS $f$ SELECT NULL::jsonb $f$;
CREATE TABLE reality_internal.shift_continuity_independent_reviews_v1(incident_id uuid,owner_id uuid,shift_id uuid,receipt_sha256 text,completed_at timestamptz,status text,reviewer text,worker_run_id uuid,previously_reviewed_sha256 text,current_provider_sha256 text);
CREATE TABLE reality_internal.shift_business_qualification_reviews_v1(incident_id uuid,owner_id uuid,shift_id uuid,receipt_sha256 text,completed_at timestamptz,status text,reviewer text,worker_run_id uuid,source_ref text,prior_inquiry_count integer,original_claim_count integer,source_epoch_changed boolean,review_attempts integer,review_failure_history jsonb);
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1
 ADD COLUMN investigation_attempts integer DEFAULT 0,ADD COLUMN next_investigation_at timestamptz,
 ADD COLUMN remediation_granted_at timestamptz,ADD COLUMN remediation_used_at timestamptz,
 ADD COLUMN investigation_failure_history jsonb DEFAULT '[]',ADD COLUMN first_detected_at timestamptz,
 ADD COLUMN last_observed_at timestamptz DEFAULT clock_timestamp(),ADD COLUMN assigned_employee text,
 ADD COLUMN independent_reviewer text,ADD COLUMN diagnosis text,ADD COLUMN proposed_upgrade text,
 ADD COLUMN independent_test_requirement text,ADD COLUMN limitations jsonb,
 ADD COLUMN investigation_receipt_sha256 text,ADD COLUMN recovery_receipt_sha256 text,
 ADD COLUMN recovered_at timestamptz,ADD COLUMN resolved_worker_run_id uuid,
 ADD COLUMN resolved_inquiry_claim_id uuid,ADD COLUMN recovery_attribution text,
 ADD COLUMN repair_executed boolean DEFAULT false,ADD COLUMN installation_authorized boolean DEFAULT false,
 ADD COLUMN production_changed boolean DEFAULT false;
GRANT USAGE ON SCHEMA reality_internal,net,extensions TO service_role;
GRANT SELECT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT ON net._http_response,public.fixture_network_calls TO service_role;

`;
const checks=`
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,provider_release_proof_sha256,independent_isolation_proof_sha256,proposal_fingerprint)
VALUES(fid(4),fid(1),fid(2),'PREPARED',now()+interval '30 minutes','REQUALIFY_EXISTING_CONTINUITY_SOURCE',
jsonb_build_object('diagnostic_only',true,'target_environment','CANONICAL_BENCHMARK_PREVIEW','runtime_database_project_ref','hvkfreoagbrphwghjajw','child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,'independent_diagnostic_ci_verified',true,'independent_gateway_ci_verified',true,'runtime_same_shift_verified',true,'independent_qualification_branch_verified',true,'owner_id',fid(1),'shift_id',fid(2),'release_sha',repeat('e',40),'release_ref','fix/example','scheduled_alias','reality-signed-worker-maloney2323-5310s-projects.vercel.app','capability_key','REQUALIFY_EXISTING_CONTINUITY_SOURCE','provider_release_proof_sha256',h('f'),'independent_isolation_proof_sha256',h('1'),'activation_artifact',jsonb_build_object('artifact_kind','GITHUB_CI_SOURCE_BUNDLE','artifact_sha256',h('2'),'release_sha',repeat('e',40),'run_id',123),'diagnostic_ci_run_id',123,'target_deployment_id','dpl_12345678','activation_controller_host','reality-candidate-maloney2323-5310s-projects.vercel.app','plan_fingerprint',h('a'),'source_ref','https://github.com/example/repo/pull/1','original_work_id','work:'||repeat('c',32),'qualifier_receipt_sha256',h('b'),'diagnostic_incident_id',fid(3),'diagnostic_evidence_sha256',h('d')),
repeat('e',40),'fix/example','reality-signed-worker-maloney2323-5310s-projects.vercel.app',h('f'),h('1'),h('3'));
UPDATE reality_internal.governed_worker_release_approvals_v1 SET previous_release_sha=repeat('a',40),previous_release_ref='fix/example',
 runtime_scope=runtime_scope||jsonb_build_object('rollback_previous_deployment_id','dpl_previous123') WHERE request_id=fid(4);
DO $$BEGIN IF EXISTS(SELECT 1 FROM public.fixture_network_calls) THEN RAISE EXCEPTION 'UNAUTHORIZED_QUEUE'; END IF;END$$;
-- Authenticated test consent is isolated to the ephemeral test database.
DO $fixture$DECLARE g jsonb;BEGIN
 g:=public.reality_owner_delegate_benchmark_activation_v1(fid(2),fid(4),h('3'),'AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE');
 IF g->>'status' IS DISTINCT FROM 'OWNER_BENCHMARK_ACTIVATION_DELEGATION_ACTIVE'
 OR g->>'completion_condition' IS DISTINCT FROM 'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 OR g->>'expires_at' IS DISTINCT FROM 'infinity'
 OR g->'activation_dispatch' IS DISTINCT FROM 'null'::jsonb
 THEN RAISE EXCEPTION 'COMPLETION_BOUND_GRANT_OR_DEFER_UNVERIFIED %',g;END IF;
 IF EXISTS(SELECT 1 FROM public.fixture_network_calls) THEN RAISE EXCEPTION 'ACTIVATION_PREEMPTED_SIGNED_WORKER';END IF;
 IF reality_internal.notify_qualified_benchmark_activation_v1(fid(4))->>'state' IS DISTINCT FROM 'EXISTING_SIGNED_WORKER_ACTIVE_DEFER_ACTIVATION' THEN RAISE EXCEPTION 'WORKER_LEASE_NOT_SHARED';END IF;
END$fixture$;
UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=now(),lease_expires_at=now();
SELECT reality_internal.notify_qualified_benchmark_activation_v1(fid(4));
DO $$BEGIN IF (SELECT count(*) FROM public.fixture_network_calls)<>1 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE activation_dispatch->>'state'='QUEUED' AND state='PREPARED' AND claim_id IS NULL) THEN RAISE EXCEPTION 'QUALIFIED_EVENT_NOT_QUEUED_ONCE';END IF;END$$;
UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_checked_at=now();
DO $fixture$BEGIN IF (SELECT count(*) FROM public.fixture_network_calls)<>1 THEN RAISE EXCEPTION 'DUPLICATE_ACTIVATION_TRANSPORT';END IF;END$fixture$;
-- Preserve the original qualified packet after an independently observed
-- restart before authentication. No provider effect is certified.
BEGIN;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=activation_dispatch||jsonb_build_object(
 'network_request_id',99997,'issued_at',floor(extract(epoch FROM pg_postmaster_start_time()-interval '8 minutes'))::bigint,
 'queued_at',pg_postmaster_start_time()-interval '8 minutes','claimed_at',pg_postmaster_start_time()-interval '8 minutes')
 WHERE request_id=fid(4);
DO $fixture$DECLARE old_marker jsonb; fresh jsonb; receipt jsonb; BEGIN
 SELECT activation_dispatch INTO old_marker FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4);
 -- An authenticated transport remains fenced.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=old_marker||jsonb_build_object('authenticated_at',pg_postmaster_start_time()-interval '7 minutes') WHERE request_id=fid(4);
 IF reality_internal.notify_qualified_benchmark_activation_v1(fid(4))->>'state'='QUEUED' THEN RAISE EXCEPTION 'AUTHENTICATED_ACTIVATION_REPLAYED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=old_marker WHERE request_id=fid(4);
 INSERT INTO net.http_request_queue VALUES(99997);
 IF reality_internal.notify_qualified_benchmark_activation_v1(fid(4))->>'state'='QUEUED' THEN RAISE EXCEPTION 'PENDING_ACTIVATION_REPLAYED';END IF;
 DELETE FROM net.http_request_queue WHERE id=99997;
 fresh:=reality_internal.notify_qualified_benchmark_activation_v1(fid(4));
 receipt:=fresh->'preauthentication_restart_history'->0->'restart_observation';
 IF fresh->>'state' IS DISTINCT FROM 'QUEUED' OR fresh->>'network_request_id'='99997'
 OR NOT coalesce(receipt @> '{"authentication_commit_observed_absent":true,"provider_outcome_verified":false,"replay_authorized":false,"execution_authorized":false}'::jsonb,false)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE evidence_sha256=receipt->>'receipt_sha256' AND source_evidence=receipt-'receipt_sha256')
 OR (SELECT count(*) FROM public.fixture_network_calls)<>2
 OR reality_internal.notify_qualified_benchmark_activation_v1(fid(4))->>'state'='QUEUED'
 THEN RAISE EXCEPTION 'PREAUTH_ACTIVATION_RESTART_NOT_RECONCILED_EXACTLY_ONCE %',fresh;END IF;
END$fixture$;
ROLLBACK;

-- A claimed activation interrupted before its terminal observation is not
-- eligible for replay. Return it exactly once to the existing incident ledger,
-- including the original Continuity identity, even if pg_net reused the ID.
BEGIN;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET
 state='CLAIMED_ONCE',claim_id=fid(41),approval_receipt_sha256=h('8'),
 claimed_at=pg_postmaster_start_time()-interval '7 minutes',
 expires_at=pg_postmaster_start_time()-interval '6 minutes',
 runtime_scope=runtime_scope||jsonb_build_object('continuity_head_sha256',h('7'),'continuity_root_id',fid(42),'continuity_revision',22),
 activation_dispatch=activation_dispatch||jsonb_build_object(
 'network_request_id',99996,'queued_at',pg_postmaster_start_time()-interval '8 minutes',
 'authenticated_at',pg_postmaster_start_time()-interval '8 minutes')
 WHERE request_id=fid(4);
INSERT INTO net._http_response VALUES(99996,200,false,null,clock_timestamp(),'{"status":"UNRELATED_RECYCLED_ID"}');
DO $fixture$DECLARE receipt jsonb; BEGIN
 IF reality_internal.observe_qualified_benchmark_activation_returns_v1(fid(2))<>1
 THEN RAISE EXCEPTION 'CLAIMED_ACTIVATION_GAP_NOT_RETURNED';END IF;
 SELECT activation_dispatch->'claimed_activation_gap_observation' INTO receipt
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4);
 IF NOT coalesce(receipt @> jsonb_build_object('claim_id',fid(41),'original_work_id','work:'||repeat('c',32),
  'continuity_root_id',fid(42),'continuity_head_sha256',h('7'),'continuity_revision',22,
  'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY','provider_outcome_verified',false,
  'provider_nonexecution_verified',false,'replay_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false),false)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1
  WHERE evidence_sha256=receipt->>'receipt_sha256' AND source_evidence=receipt-'receipt_sha256')
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4)
  AND state='CLAIMED_ONCE' AND claim_id=fid(41) AND approval_receipt_sha256=h('8')
  AND provider_alias_observed_at IS NULL AND activation_dispatch->>'state'='QUEUED')
 OR reality_internal.observe_qualified_benchmark_activation_returns_v1(fid(2))<>0
 OR (SELECT count(*) FROM public.fixture_network_calls)<>1
 THEN RAISE EXCEPTION 'CLAIMED_ACTIVATION_GAP_LINEAGE_OR_FENCE_FAILED %',receipt;END IF;
END$fixture$;
-- Exercise the *installed readback function* with the actual ledger
-- incident produced above. Wording, a bad digest, and other owners do not
-- participate. No underlying evidence is returned as an execution grant.
INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,error_summary,evidence_sha256)
 VALUES(fid(1),fid(2),'ELIGIBLE_WORK_NO_DISPATCH','fixture-untyped','Claimed activation lost its terminal observation.',h('1'));
UPDATE reality_internal.owner_shift_continuity_incidents_v1
 SET error_summary='L’issue de cette demande reste inconnue.'
 WHERE source_evidence->>'schema'='reality-claimed-activation-continuity-gap-v1';
SET LOCAL ROLE service_role;
DO $readback$DECLARE report jsonb; BEGIN
 report:=public.reality_read_owner_shift_continuity_incidents_v1(fid(1));
 IF (SELECT count(*) FROM jsonb_array_elements(report->'items') j
      WHERE j->>'activation_outcome_posture'='CLAIMED_EFFECT_UNVERIFIED')<>1
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(report->'items') j
      WHERE j->>'error_summary'='Claimed activation lost its terminal observation.' AND j->>'activation_outcome_posture' IS NULL)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(report->'items') j WHERE j ? 'source_evidence')
 OR public.reality_read_owner_shift_continuity_incidents_v1(fid(900))->>'count' IS DISTINCT FROM '0'
 OR report->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'MAINTENANCE_ACTIVATION_READBACK_SCOPE_FAILED';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET source_evidence=source_evidence||'{"provider_outcome_verified":true}'::jsonb
 WHERE source_evidence->>'schema'='reality-claimed-activation-continuity-gap-v1';
 report:=public.reality_read_owner_shift_continuity_incidents_v1(fid(1));
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(report->'items') j WHERE j->>'activation_outcome_posture' IS NOT NULL)
 THEN RAISE EXCEPTION 'MUTATED_ACTIVATION_EVIDENCE_ACCEPTED';END IF;
 UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET source_evidence=source_evidence||'{"provider_outcome_verified":false}'::jsonb
 WHERE source_evidence->>'schema'='reality-claimed-activation-continuity-gap-v1';
END $readback$;
RESET ROLE;
SELECT 'TYPED_MAINTENANCE_ACTIVATION_READBACK_VERIFIED';
-- The already-consumed activation must be independently qualified from its
-- exact continuity receipt, not reclassified as a pre-effect rejection.
DO $fixture$DECLARE q jsonb; original_marker jsonb;BEGIN
 SELECT activation_dispatch INTO original_marker FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4);
 IF reality_internal.qualify_operational_activation_recovery_v1(fid(999))<>0
 THEN RAISE EXCEPTION 'FOREIGN_CLAIMED_GAP_QUALIFIED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET
  activation_dispatch=jsonb_set(activation_dispatch,'{claimed_activation_gap_observation,continuity_revision}','23'::jsonb)
  WHERE request_id=fid(4);
 IF reality_internal.qualify_operational_activation_recovery_v1(fid(2))<>0
 THEN RAISE EXCEPTION 'MISMATCHED_CLAIMED_GAP_QUALIFIED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=original_marker WHERE request_id=fid(4);
 IF reality_internal.qualify_operational_activation_recovery_v1(fid(2))<>1
 THEN RAISE EXCEPTION 'CLAIMED_GAP_NOT_QUALIFIED';END IF;
 IF reality_internal.qualify_operational_activation_recovery_v1(fid(2))<>0
 THEN RAISE EXCEPTION 'CLAIMED_GAP_DUPLICATE_QUALIFICATION';END IF;
 SELECT activation_dispatch->'recovery_qualification' INTO q FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4);
 IF NOT coalesce(q @> jsonb_build_object('classification','CLAIMED_ACTIVATION_OUTCOME_UNKNOWN',
  'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','claim_id',fid(41),
  'approval_receipt_sha256',h('8'),'continuity_root_id',fid(42),'continuity_head_sha256',h('7'),'continuity_revision',22,
  'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY','historical_claim_preserved',true,
  'provider_nonexecution_verified',false,'new_activation_authorized',false,'provider_effect_verified',false,
  'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'original_job_completed',false),false)
 OR q->>'source_evidence_sha256' IS DISTINCT FROM original_marker->'claimed_activation_gap_observation'->>'receipt_sha256'
 OR NOT coalesce(q->>'receipt_sha256'='sha256:'||encode(sha256(convert_to((q-'receipt_sha256'-'qualified_at')::text,'UTF8')),'hex'),false)
 OR reality_internal.benchmark_rejected_delivery_current_v1(fid(4))
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4)
  AND state='CLAIMED_ONCE' AND claim_id=fid(41) AND approval_receipt_sha256=h('8') AND provider_alias_observed_at IS NULL
  AND activation_dispatch-'recovery_qualification'=original_marker)
 OR (SELECT count(*) FROM public.fixture_network_calls)<>1
 THEN RAISE EXCEPTION 'CLAIMED_GAP_QUALIFICATION_OR_REPLAY_FENCE_FAILED %',q;END IF;
END$fixture$;
ROLLBACK;

-- Different original and failure window: a worker can disappear after a
-- possible provider effect without any response row at all. Lack of a row
-- must not create a nonexecution receipt or let another dispatch slip through.
BEGIN;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET
 state='CLAIMED_ONCE',claim_id=fid(241),approval_receipt_sha256=h('9'),
 claimed_at=pg_postmaster_start_time()-interval '7 minutes',
 expires_at=pg_postmaster_start_time()-interval '6 minutes',
 runtime_scope=runtime_scope||jsonb_build_object(
  'source_ref','https://github.com/example/another-original/pull/920',
  'original_work_id','work:'||repeat('e',32),'continuity_head_sha256',h('a'),
  'continuity_root_id',fid(242),'continuity_revision',37),
 activation_dispatch=activation_dispatch||jsonb_build_object(
  'network_request_id',99995,'queued_at',pg_postmaster_start_time()-interval '8 minutes',
  'authenticated_at',pg_postmaster_start_time()-interval '8 minutes')
 WHERE request_id=fid(4);
DO $fixture$DECLARE receipt jsonb; BEGIN
 IF reality_internal.observe_qualified_benchmark_activation_returns_v1(fid(2))<>1
 THEN RAISE EXCEPTION 'SECOND_ORIGINAL_MISSING_RETURN_NOT_RECORDED';END IF;
 SELECT activation_dispatch->'claimed_activation_gap_observation' INTO receipt
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4);
 IF NOT coalesce(receipt @> jsonb_build_object('claim_id',fid(241),
  'original_work_id','work:'||repeat('e',32),'continuity_root_id',fid(242),
  'continuity_revision',37,'next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
  'provider_outcome_verified',false,'provider_nonexecution_verified',false,'replay_authorized',false),false)
 OR (SELECT count(*) FROM reality_internal.owner_shift_continuity_incidents_v1
  WHERE evidence_sha256=receipt->>'receipt_sha256' AND source_evidence=receipt-'receipt_sha256')<>1
 OR reality_internal.observe_qualified_benchmark_activation_returns_v1(fid(2))<>0
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4)
  AND claim_id=fid(241) AND state='CLAIMED_ONCE' AND provider_alias_observed_at IS NULL)
 OR (SELECT count(*) FROM public.fixture_network_calls)<>1
 THEN RAISE EXCEPTION 'SECOND_ORIGINAL_UNKNOWN_EFFECT_WAS_LOST_OR_REPLAYED %',receipt;END IF;
END$fixture$;
ROLLBACK;

INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,provider_release_proof_sha256,independent_isolation_proof_sha256,proposal_fingerprint)
SELECT fid(6),owner_id,shift_id,'PREPARED',expires_at,capability_key,
 runtime_scope||jsonb_build_object('release_sha',repeat('b',40),'target_deployment_id','dpl_successor123',
 'activation_controller_host','reality-successor-maloney2323-5310s-projects.vercel.app',
 'activation_artifact',runtime_scope->'activation_artifact'||jsonb_build_object('release_sha',repeat('b',40))),
 repeat('b',40),release_ref,scheduled_alias,provider_release_proof_sha256,independent_isolation_proof_sha256,h('4')
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4);
DO $fixture$BEGIN IF (SELECT count(*) FROM public.fixture_network_calls)<>1 OR (SELECT activation_dispatch IS NOT NULL FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6)) THEN RAISE EXCEPTION 'UNRECONCILED_PRIOR_ACTIVATION_OVERTAKEN';END IF;END$fixture$;
-- An independently observed, exact pre-authorization rejection must return
-- to the existing continuity ledger exactly once, never replay or clear a fence.
INSERT INTO net._http_response VALUES(123,403,false,null,clock_timestamp(),
 '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","production_changed":false,"original_job_completed":false,"owner_approval_granted_by_controller":false,"new_shift_started":false}');
DO $fixture$BEGIN
 IF reality_internal.observe_qualified_benchmark_activation_returns_v1(fid(2))<>1 THEN RAISE EXCEPTION 'RETURN_NOT_OBSERVED';END IF;
 IF reality_internal.observe_qualified_benchmark_activation_returns_v1(fid(2))<>0 THEN RAISE EXCEPTION 'RETURN_DUPLICATED';END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE source_evidence->>'request_id'=fid(4)::text AND source_evidence->>'provider_http_status'='403' AND source_evidence->>'replay_authorized'='false') THEN RAISE EXCEPTION 'CONTINUITY_RETURN_MISSING';END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4) AND activation_dispatch->>'state'='QUEUED' AND activation_dispatch->'return_observation'->>'blocker_code'='GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED' AND claim_id IS NULL) THEN RAISE EXCEPTION 'RETURN_CHANGED_AUTHORITY_OR_FENCE';END IF;
 IF (SELECT count(*) FROM public.fixture_network_calls)<>1 THEN RAISE EXCEPTION 'RETURN_REPLAYED';END IF;
END$fixture$;
-- Qualification uses the same original/incident and stored evidence, before any
-- worker lease exists; replay and provider effect remain fenced.
DO $fixture$DECLARE q jsonb;BEGIN
 IF reality_internal.qualify_operational_activation_recovery_v1(fid(999))<>0 THEN RAISE EXCEPTION 'FOREIGN_SHIFT_QUALIFIED';END IF;
 IF reality_internal.qualify_operational_activation_recovery_v1(fid(2))<>1 THEN RAISE EXCEPTION 'EXACT_RETURN_NOT_QUALIFIED';END IF;
 IF reality_internal.qualify_operational_activation_recovery_v1(fid(2))<>0 THEN RAISE EXCEPTION 'QUALIFICATION_DUPLICATED';END IF;
 SELECT activation_dispatch->'recovery_qualification' INTO q FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4);
 IF NOT coalesce(q @> '{"status":"QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION","classification":"AUTHENTICATION_REJECTED","next_governed_action":"VERIFY_BOUND_PROVIDER_CREDENTIAL","source_credential_configured":true,"investigation_worker_required":false,"target_credential_binding_verified":false,"provider_effect_verified":false,"root_cause_verified":false,"replay_authorized":false,"execution_authorized":false,"production_changed":false}'::jsonb,false)
 OR q->>'incident_id' IS NULL OR q->>'receipt_sha256'!~'^sha256:[a-f0-9]{64}$' THEN RAISE EXCEPTION 'QUALIFICATION_RECEIPT_UNVERIFIED %',q;END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4) AND (activation_dispatch->>'state'<>'QUEUED' OR claim_id IS NOT NULL OR provider_alias_observed_at IS NOT NULL)) THEN RAISE EXCEPTION 'FENCE_CHANGED_BY_DIAGNOSIS';END IF;
END$fixture$;
-- A fully authenticated recovery can fail at its next independent proof.
-- The return must be consumed, retained and never replayed. A distinct fresh
-- qualified preview can continue that same diagnostic obligation.
UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=now()-interval '1 second',
 activation_dispatch=activation_dispatch||jsonb_build_object('recovery_target',
 jsonb_build_object('benchmark_only',true,'independent_ci_verified',true,'ready_preview_verified',true,
 'host','reality-firstrecovery-maloney2323-5310s-projects.vercel.app','deployment_id','dpl_firstrecovery123',
 'commit',repeat('c',40),'branch','fix/example','verified_at',clock_timestamp())) WHERE request_id=fid(4);
DO $fixture$BEGIN
 IF reality_internal.notify_qualified_benchmark_recovery_v1()<>1 THEN RAISE EXCEPTION 'FIRST_RECOVERY_NOT_DISPATCHED';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls WHERE url LIKE '%reality-firstrecovery-%';
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(4),h('3'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('c',40),'dpl_firstrecovery123');
 IF q->>'status'<>'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED' THEN RAISE EXCEPTION 'FIRST_RECOVERY_AUTH_FAILED %',q;END IF;
END$fixture$;
RESET ROLE;
INSERT INTO net._http_response VALUES(124,409,false,null,clock_timestamp(),
 '{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","qualification_status":"EXISTING_GOVERNED_BROKER_READBACK_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}');
DO $fixture$BEGIN
 IF reality_internal.notify_qualified_benchmark_recovery_v1()<>0 OR (SELECT count(*) FROM public.fixture_network_calls)<>2
 THEN RAISE EXCEPTION 'FAILED_RECOVERY_REPLAYED';END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4)
 AND activation_dispatch->'recovery_transport'->'return_observation'->>'status'='QUALIFICATION_REJECTED_BEFORE_RELEASE_EFFECT'
 AND activation_dispatch->'recovery_transport'->'return_observation'->>'next_governed_action'='REQUALIFY_CORRECTED_EXISTING_PROVIDER_PATH')
 THEN RAISE EXCEPTION 'NEXT_PROOF_FAILURE_NOT_RETURNED';END IF;
END$fixture$;
-- Only a qualified immutable preview can be selected to receive recovery.
-- This pin is an isolated fixture of the separately verified deployment read.
UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=now()-interval '1 second',
 activation_dispatch=activation_dispatch||jsonb_build_object('recovery_target',
 jsonb_build_object('benchmark_only',true,'independent_ci_verified',true,'ready_preview_verified',true,
 'host','reality-successor-maloney2323-5310s-projects.vercel.app','deployment_id','dpl_successor123',
 'commit',repeat('b',40),'branch','fix/example','verified_at',clock_timestamp())) WHERE request_id=fid(4);
DO $fixture$BEGIN
 IF reality_internal.notify_qualified_benchmark_recovery_v1()<>1 OR reality_internal.notify_qualified_benchmark_recovery_v1()<>0
 THEN RAISE EXCEPTION 'RECOVERY_NOT_QUEUED_EXACTLY_ONCE';END IF;
 IF (SELECT count(*) FROM public.fixture_network_calls)<>3 THEN RAISE EXCEPTION 'RECOVERY_DELIVERY_MISSING';END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4) AND jsonb_array_length(activation_dispatch->'recovery_transport_history')=1 AND activation_dispatch->'recovery_transport_history'->0->'return_observation'->>'status'='QUALIFICATION_REJECTED_BEFORE_RELEASE_EFFECT') THEN RAISE EXCEPTION 'PRIOR_RETURN_NOT_PRESERVED';END IF;
 IF (SELECT activation_dispatch->>'state' FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4))<>'QUEUED'
 THEN RAISE EXCEPTION 'RECOVERY_CLEARED_FENCE_BEFORE_PROOF';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb; observed jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls WHERE body->>'intent'='RECOVER_REJECTED_DIAGNOSTIC_RELEASE' AND body->>'signature'<> (SELECT body->>'signature' FROM public.fixture_network_calls WHERE url LIKE '%reality-firstrecovery-%');
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(4),h('3'),b->>'intent',(b->>'issued_at')::bigint,repeat('0',64),repeat('b',40),'dpl_successor123');
 IF q->>'status'<>'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'FORGED_TRANSPORT_ACCEPTED';END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(4),h('3'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('b',40),'dpl_other12345');
 IF q->>'status'<>'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'FOREIGN_DEPLOYMENT_ACCEPTED';END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(4),h('3'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('b',40),'dpl_successor123');
 IF q->>'status'<>'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED' OR q->>'execution_authorized'<>'false'
 THEN RAISE EXCEPTION 'RECOVERY_TRANSPORT_NOT_AUTHENTICATED %',q;END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(4),h('3'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('b',40),'dpl_successor123');
 IF q->>'status'<>'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'RECOVERY_TRANSPORT_REPLAY_ACCEPTED';END IF;
 observed:=jsonb_build_object('provider','VERCEL','independently_observed',true,'project_verified',true,'preview_only',true,
 'alias','reality-signed-worker-maloney2323-5310s-projects.vercel.app','deployment_id','dpl_previous123',
 'resolved_release_sha',repeat('a',40),'resolved_branch','fix/example');
 q:=public.reality_reconcile_rejected_benchmark_release_v1(fid(4),h('3'),observed||jsonb_build_object('deployment_id','dpl_other12345'),repeat('b',40),'dpl_successor123');
 IF q->>'status'<>'REJECTED_RELEASE_RECONCILIATION_UNVERIFIED' THEN RAISE EXCEPTION 'WRONG_ALIAS_CLEARED_FENCE';END IF;
 q:=public.reality_reconcile_rejected_benchmark_release_v1(fid(4),h('3'),observed,repeat('b',40),'dpl_successor123');
 IF q->>'status'<>'PRE_EFFECT_REJECTION_INDEPENDENTLY_RECONCILED' OR q->>'old_request_replay_permitted'<>'false'
 THEN RAISE EXCEPTION 'REJECTED_DELIVERY_NOT_RECONCILED %',q;END IF;
END$fixture$;
RESET ROLE;
DO $fixture$BEGIN
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(4) AND state='EXPIRED_UNAPPROVED'
  AND activation_dispatch->>'state'='RECONCILED_PRE_EFFECT_REJECTION' AND claim_id IS NULL AND provider_alias_observed_at IS NULL)
 THEN RAISE EXCEPTION 'OLD_PACKET_HISTORY_OR_AUTHORITY_CHANGED';END IF;
END$fixture$;
-- The existing event consumes the distinct fresh packet, never the rejected one.
UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_checked_at=now();
DO $fixture$BEGIN
 IF (SELECT count(*) FROM public.fixture_network_calls)<>4 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6) AND activation_dispatch->>'state'='QUEUED')
 THEN RAISE EXCEPTION 'DISTINCT_SUCCESSOR_NOT_QUEUED';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls WHERE body->>'request_id'=fid(6)::text;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('b',40),'dpl_successor123');
 IF q->>'status'<>'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED' OR q->>'execution_authorized'<>'false'
 THEN RAISE EXCEPTION 'SUCCESSOR_TRANSPORT_NOT_AUTHENTICATED %',q;END IF;
END$fixture$;
RESET ROLE;
-- An unrelated provider failure remains uncertain and cannot release a fence.
INSERT INTO net._http_response VALUES(126,503,false,null,clock_timestamp(),'upstream unavailable');
DO $fixture$DECLARE q jsonb;BEGIN
 IF reality_internal.observe_qualified_benchmark_activation_returns_v1(fid(2))<>1 THEN RAISE EXCEPTION 'GENERAL_PROVIDER_RETURN_MISSING';END IF;
 IF reality_internal.qualify_operational_activation_recovery_v1(fid(2))<>1 THEN RAISE EXCEPTION 'GENERAL_PROVIDER_RECOVERY_MISSING';END IF;
 SELECT activation_dispatch->'recovery_qualification' INTO q FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 IF NOT coalesce(q @> '{"classification":"PROVIDER_UNAVAILABLE","next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","provider_effect_verified":false,"replay_authorized":false,"execution_authorized":false}'::jsonb,false)
 THEN RAISE EXCEPTION 'GENERAL_PROVIDER_QUALIFICATION_INVALID %',q;END IF;
 IF (SELECT count(*) FROM public.fixture_network_calls)<>4 THEN RAISE EXCEPTION 'RECOVERY_TRIGGER_REPLAYED_PROVIDER';END IF;
END$fixture$;
-- A preparation request cannot be authenticated against an unclaimed or
-- unrelated release, regardless of a valid-looking signature.
SET ROLE service_role;
DO $fixture$DECLARE q jsonb;BEGIN
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),'PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',floor(extract(epoch FROM clock_timestamp()))::bigint,repeat('a',64),repeat('c',40),'dpl_successor456');
 IF q->>'status' IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'UNCLAIMED_PREPARATION_AUTHENTICATED';END IF;
END$fixture$;
RESET ROLE;
-- Isolate a completed diagnostic with the already-existing owner grant.
-- The fixture adapters represent independent source readers, not invented live proof.
BEGIN;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET state='CLAIMED_ONCE',claim_id=fid(7),
 approval_receipt_sha256=h('5'),claimed_at=clock_timestamp()-interval '2 minutes',
 provider_alias_observed_at=clock_timestamp()-interval '1 minute',
 provider_alias_observed_deployment_id='dpl_successor123',
 runtime_scope=runtime_scope||jsonb_build_object('continuity_head_sha256',h('6'),'continuity_revision',2)
 WHERE request_id=fid(6);
UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
 WHERE incident_id=fid(3);
INSERT INTO vault.decrypted_secrets VALUES('reality_final_loop_release_preparation_preview_host_v1','reality-git-fix-example-maloney2323-5310s-projects.vercel.app');
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_verified_investigation_v1(p_owner uuid,p_shift uuid,p_original text,p_source text,p_head text,p_rev bigint)
 RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('evidence_kind','QUALIFIER_ARCHITECTURE_DIAGNOSTIC','incident_id',public.fid(3),
  'review_predecessor_receipt_sha256',public.h('d'),'investigation_receipt_sha256',public.h('7'),'qualifier_receipt_sha256',public.h('b'))
 WHERE p_owner=public.fid(1) AND p_shift=public.fid(2) AND p_original='work:'||repeat('c',32)
  AND p_source='https://github.com/example/repo/pull/1' AND p_head=public.h('6') AND p_rev=2
  AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE incident_id=public.fid(3) AND phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF')
 $f$;
CREATE OR REPLACE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(p_shift uuid)
 RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',public.fid(1),'shift_id',public.fid(2),
  'original_work_id','work:'||repeat('c',32),'source_ref','https://github.com/example/repo/pull/1',
  'diagnostic_incident_id',public.fid(3),'diagnostic_evidence_sha256',public.h('d'),'qualifier_receipt_sha256',public.h('b'),
  'continuity_head_sha256',public.h('6'),'continuity_revision',2,'diagnostic_only',true,'read_only',true,
  'execution_authorized',false,'installation_authorized',false,'replay_authorized',false,'original_job_completed',false,'production_changed',false)
 WHERE p_shift=public.fid(2) $f$;
DO $fixture$DECLARE q bigint;BEGIN
 q:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6));
 IF q IS NULL OR (SELECT count(*) FROM public.fixture_network_calls)<>5
  OR reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL THEN RAISE EXCEPTION 'EXACT_REVIEW_PREPARATION_NOT_QUEUED_ONCE';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls WHERE body->>'intent'='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR';
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('c',40),'dpl_review123');
 IF NOT coalesce(q @> '{"status":"EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED","preparation_only":true,"execution_authorized":false,"production_changed":false}'::jsonb,false)
 OR q->>'investigation_receipt_sha256'<>h('7') THEN RAISE EXCEPTION 'REVIEW_PREPARATION_AUTHENTICATION_UNVERIFIED %',q;END IF;
 IF public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('c',40),'dpl_review123')->>'status'<>'RELEASE_TRANSPORT_UNVERIFIED'
 THEN RAISE EXCEPTION 'REVIEW_PREPARATION_REPLAY_ACCEPTED';END IF;
 IF public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),'SWITCH_EXACT_APPROVED_RELEASE',(b->>'issued_at')::bigint,b->>'signature',repeat('c',40),'dpl_review123')->>'status'<>'RELEASE_TRANSPORT_UNVERIFIED'
 THEN RAISE EXCEPTION 'PREPARATION_ESCALATED_TO_ACTIVATION';END IF;
END$fixture$;
RESET ROLE;
-- Isolated restart observation: use the real postmaster epoch and an older
-- authenticated marker. Stub only the independently qualified reader, not
-- the notifier, signature authentication or insertion fence under test.
SAVEPOINT restart_preparation_fixture;
CREATE OR REPLACE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p_request_id uuid)
RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',public.h('9'),
  'investigation_receipt_sha256',public.h('7'),'grant_receipt_sha256',w.benchmark_activation_delegation_history->-1->>'grant_receipt_sha256')
 FROM reality_internal.governed_worker_release_approvals_v1 a
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=a.owner_id AND w.shift_id=a.shift_id
 WHERE a.request_id=p_request_id AND a.request_id=public.fid(6)
$f$;
UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=jsonb_set(activation_dispatch,'{review_preparation}',
  (activation_dispatch->'review_preparation')||jsonb_build_object(
   'network_request_id',99999,'issued_at',floor(extract(epoch FROM pg_postmaster_start_time()-interval '11 minutes'))::bigint,
   'queued_at',pg_postmaster_start_time()-interval '11 minutes','authenticated_at',pg_postmaster_start_time()-interval '10 minutes',
   'diagnostic_review_receipt_sha256',h('9')))
 WHERE request_id=fid(6);
DO $fixture$DECLARE marker jsonb; before_count bigint; q bigint;BEGIN
 SELECT count(*) INTO before_count FROM public.fixture_network_calls;
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL THEN
  RAISE EXCEPTION 'RESTART_OBSERVATION_PREMATURELY_DISPATCHED';END IF;
 SELECT activation_dispatch->'review_preparation' INTO marker FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 IF marker->'restart_gap_observation'->>'status' IS DISTINCT FROM 'INTERRUPTED_IN_FLIGHT_OUTCOME_UNKNOWN'
 OR (SELECT count(*) FROM public.fixture_network_calls)<>before_count THEN RAISE EXCEPTION 'RESTART_OBSERVATION_MISSING';END IF;
 -- Tampered receipt must fail closed, then restore exact immutable preimage.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_set(activation_dispatch,'{review_preparation,restart_gap_observation,receipt_sha256}',to_jsonb(h('0'))) WHERE request_id=fid(6);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL THEN RAISE EXCEPTION 'TAMPERED_RESTART_RECEIPT_ACCEPTED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_set(activation_dispatch,'{review_preparation}',marker) WHERE request_id=fid(6);
 -- Late old controller cannot insert a packet after the receipt is observed.
 BEGIN
  INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,previous_release_sha,previous_release_ref)
  SELECT fid(97),owner_id,shift_id,'PREPARED',clock_timestamp()+interval '10 minutes',capability_key,
   runtime_scope||jsonb_build_object('diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',h('9'),'target_deployment_id','dpl_review123'),
   repeat('c',40),release_ref,scheduled_alias,release_sha,release_ref FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
  RAISE EXCEPTION 'STALE_RESTART_TARGET_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'DIAGNOSTIC_RESTART_PREPARATION_FRONTIER_FENCE' THEN RAISE;END IF;END;
 q:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6));
 IF q IS NULL OR (SELECT count(*) FROM public.fixture_network_calls)<>before_count+1
 OR reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6)
  AND activation_dispatch->'review_preparation'->>'restart_reconciliation_receipt_sha256'=marker->'restart_gap_observation'->>'receipt_sha256'
  AND activation_dispatch->'review_preparation_history'->0->'return_observation' @> '{"status":"FRESH_PREPARATION_ONLY_FENCED","provider_outcome_verified":false,"replay_authorized":false,"execution_authorized":false}'::jsonb)
 THEN RAISE EXCEPTION 'RESTART_RECEIPT_NOT_CONSUMED_EXACTLY_ONCE';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls ORDER BY ctid DESC LIMIT 1;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('f',40),'dpl_restart123');
 IF q->>'status' IS DISTINCT FROM 'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED' OR q->>'diagnostic_review_receipt_sha256' IS DISTINCT FROM h('9')
 THEN RAISE EXCEPTION 'FRESH_RESTART_TRANSPORT_NOT_AUTHENTICATED %',q;END IF;
END$fixture$;
RESET ROLE;
SAVEPOINT first_restart_successor;
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,previous_release_sha,previous_release_ref)
 SELECT fid(98),owner_id,shift_id,'PREPARED',clock_timestamp()+interval '10 minutes',capability_key,
 runtime_scope||jsonb_build_object('diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',h('9'),'target_deployment_id','dpl_restart123'),
 repeat('f',40),release_ref,scheduled_alias,release_sha,release_ref FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
DO $fixture$BEGIN
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(98) AND state='PREPARED') THEN RAISE EXCEPTION 'FENCED_RESTART_SUCCESSOR_NOT_PREPARED';END IF;
END$fixture$;
ROLLBACK TO SAVEPOINT first_restart_successor;
-- Independently observed second restart: preserve the consumed first
-- receipt, reject every historical authenticated target, allow exactly one
-- distinct preparation within the existing two-entry history bound.
UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=jsonb_set(activation_dispatch,'{review_preparation}',
  (activation_dispatch->'review_preparation')||jsonb_build_object(
   'network_request_id',99998,'issued_at',floor(extract(epoch FROM pg_postmaster_start_time()-interval '8 minutes'))::bigint,
   'queued_at',pg_postmaster_start_time()-interval '8 minutes','authenticated_at',pg_postmaster_start_time()-interval '7 minutes'))
 WHERE request_id=fid(6);
DO $fixture$DECLARE before_count bigint; marker jsonb; prior_hash text; q bigint;BEGIN
 SELECT count(*) INTO before_count FROM public.fixture_network_calls;
 SELECT activation_dispatch->'review_preparation'->>'restart_reconciliation_receipt_sha256' INTO prior_hash
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL THEN RAISE EXCEPTION 'SECOND_RESTART_PREMATURE_DISPATCH';END IF;
 SELECT activation_dispatch->'review_preparation' INTO marker FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 IF marker->'restart_gap_observation'->>'receipt_sha256' IS NULL OR marker->'restart_gap_observation'->>'receipt_sha256'=prior_hash
 THEN RAISE EXCEPTION 'DISTINCT_SECOND_RESTART_RECEIPT_MISSING';END IF;
 q:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6));
 IF q IS NULL OR (SELECT count(*) FROM public.fixture_network_calls)<>before_count+1
 OR reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6)
  AND jsonb_array_length(activation_dispatch->'review_preparation_history')=2
  AND activation_dispatch->'review_preparation_history'->0->'restart_gap_observation'->>'receipt_sha256'=prior_hash
  AND activation_dispatch->'review_preparation'->>'restart_reconciliation_receipt_sha256'=marker->'restart_gap_observation'->>'receipt_sha256')
 THEN RAISE EXCEPTION 'SECOND_RESTART_NOT_CONSUMED_EXACTLY_ONCE';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls ORDER BY ctid DESC LIMIT 1;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('f',40),'dpl_restart123');
 IF q->>'status' IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'PRIOR_RESTART_TARGET_REACCEPTED';END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('e',40),'dpl_restart456');
 IF q->>'status' IS DISTINCT FROM 'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED' THEN RAISE EXCEPTION 'SECOND_DISTINCT_RESTART_TARGET_NOT_AUTHENTICATED %',q;END IF;
END$fixture$;
RESET ROLE;
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,previous_release_sha,previous_release_ref)
 SELECT fid(99),owner_id,shift_id,'PREPARED',clock_timestamp()+interval '10 minutes',capability_key,
 runtime_scope||jsonb_build_object('diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',h('9'),'target_deployment_id','dpl_restart456'),
 repeat('e',40),release_ref,scheduled_alias,release_sha,release_ref FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
DO $fixture$BEGIN
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(99) AND state='PREPARED') THEN RAISE EXCEPTION 'SECOND_RESTART_SUCCESSOR_NOT_PREPARED';END IF;
END$fixture$;
ROLLBACK TO SAVEPOINT restart_preparation_fixture;
-- A consumed activation is not a consumed preparation-only successor.
-- Exercise the actual recovery qualifier, frozen review reader, signed
-- preparation transport, and insertion fence in the same original shift.
SAVEPOINT claimed_activation_successor_fixture;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET
 runtime_scope=runtime_scope||jsonb_build_object('diagnostic_review_continuation_v1',true,'continuity_root_id',fid(42)),
 provider_alias_observed_at=pg_postmaster_start_time()-interval '12 minutes',
 activation_dispatch=jsonb_set(activation_dispatch,'{review_preparation}',(activation_dispatch->'review_preparation')||
  jsonb_build_object('diagnostic_review_receipt_sha256',h('9'),'restart_gap_observation',jsonb_build_object('receipt_sha256',h('0'))))
 WHERE request_id=fid(6);
CREATE FUNCTION reality_internal.read_qualified_diagnostic_test_scope_v1(p_shift uuid,p_original text,p_filter text)
 RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED','review_receipt_sha256',public.h('9'),
  'investigation_receipt_sha256',public.h('7'),'grant_receipt_sha256',benchmark_activation_delegation_history->-1->>'grant_receipt_sha256')
 FROM reality_internal.governed_employee_completion_warrants_v1 WHERE shift_id=p_shift AND p_original='work:'||repeat('c',32) $f$;
CREATE OR REPLACE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(p_shift uuid)
 RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',public.fid(1),'shift_id',public.fid(2),
  'original_work_id','work:'||repeat('c',32),'source_ref','https://github.com/example/repo/pull/1',
  'diagnostic_incident_id',public.fid(3),'diagnostic_evidence_sha256',public.h('d'),'qualifier_receipt_sha256',public.h('b'),
  'continuity_root_id',public.fid(42),'continuity_head_sha256',public.h('6'),'continuity_revision',2,
  'diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',public.h('9'),
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'installation_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'production_changed',false) WHERE p_shift=public.fid(2) $f$;
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,previous_release_sha,previous_release_ref,claim_id,approval_receipt_sha256,claimed_at,proposal_fingerprint,activation_dispatch)
 SELECT fid(95),owner_id,shift_id,'CLAIMED_ONCE',pg_postmaster_start_time()-interval '7 minutes',capability_key,
 runtime_scope||jsonb_build_object('diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',h('9'),
  'target_deployment_id','dpl_oldclaimed123','rollback_previous_deployment_id',runtime_scope->>'target_deployment_id'),
 repeat('9',40),release_ref,scheduled_alias,release_sha,release_ref,fid(96),h('8'),pg_postmaster_start_time()-interval '8 minutes',h('3'),
 jsonb_build_object('state','QUEUED','request_id',fid(95),'proposal_fingerprint',h('3'),'release_sha',repeat('9',40),
 'network_request_id',99994,'authenticated_at',pg_postmaster_start_time()-interval '9 minutes')
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
DO $fixture$DECLARE q jsonb; d jsonb; before_count bigint; marker jsonb;BEGIN
 SELECT count(*) INTO before_count FROM public.fixture_network_calls;
 IF reality_internal.read_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL THEN RAISE EXCEPTION 'UNQUALIFIED_INTERRUPTION_PREPARATION_ALLOWED';END IF;
 IF reality_internal.observe_qualified_benchmark_activation_returns_v1(fid(2))<>1 OR reality_internal.qualify_operational_activation_recovery_v1(fid(2))<>1 THEN RAISE EXCEPTION 'EXACT_ACTIVATION_GAP_NOT_QUALIFIED';END IF;
 SELECT activation_dispatch->'recovery_qualification' INTO q FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(95);
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(fid(6));
 IF d->>'claimed_activation_recovery_receipt_sha256' IS DISTINCT FROM q->>'receipt_sha256' OR d->>'interrupted_activation_request_id' IS DISTINCT FROM fid(95)::text THEN RAISE EXCEPTION 'QUALIFIED_ACTIVATION_GAP_NOT_BOUND_TO_PREPARATION %',d;END IF;
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NULL THEN RAISE EXCEPTION 'FRESH_ACTIVATION_SUCCESSOR_NOT_QUEUED';END IF;
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL THEN RAISE EXCEPTION 'FRESH_ACTIVATION_SUCCESSOR_REQUEUED';END IF;
 IF (SELECT count(*) FROM public.fixture_network_calls)<>before_count+1 THEN RAISE EXCEPTION 'FRESH_ACTIVATION_SUCCESSOR_NETWORK_COUNT_MISMATCH: before %, after %',before_count,(SELECT count(*) FROM public.fixture_network_calls);END IF;
 SELECT activation_dispatch->'claimed_activation_successor_preparation' INTO marker FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 IF NOT coalesce(marker @> jsonb_build_object('preparation_only',true,'replay_authorized',false,'execution_authorized',false,'claimed_activation_recovery_receipt_sha256',q->>'receipt_sha256'),false) THEN RAISE EXCEPTION 'PREPARATION_RECEIPT_LOST_AUTHORITY_FENCE';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls ORDER BY ctid DESC LIMIT 1;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('9',40),'dpl_oldclaimed123');
 IF q->>'status' IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'CONSUMED_ACTIVATION_TARGET_REACCEPTED';END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('8',40),'dpl_freshclaimed123');
 IF q->>'status' IS DISTINCT FROM 'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED' OR q->>'investigation_receipt_sha256' IS DISTINCT FROM h('7') OR q->>'preparation_only' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'DISTINCT_CLAIMED_GAP_PREPARATION_AUTH_FAILED %',q;END IF;
END$fixture$;
RESET ROLE;
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,previous_release_sha,previous_release_ref)
 SELECT fid(94),owner_id,shift_id,'PREPARED',clock_timestamp()+interval '10 minutes',capability_key,
 runtime_scope||jsonb_build_object('diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',h('9'),'target_deployment_id','dpl_freshclaimed123'),
 repeat('8',40),release_ref,scheduled_alias,release_sha,release_ref FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
DO $fixture$BEGIN
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(94) AND state='PREPARED' AND claim_id IS NULL AND activation_dispatch IS NULL)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(95) AND state='CLAIMED_ONCE' AND claim_id=fid(96) AND provider_alias_observed_at IS NULL)
 THEN RAISE EXCEPTION 'PREPARATION_BYPASSED_EXISTING_ACTIVATION_FENCE';END IF;
END$fixture$;
-- Keep a live, approved, claimed or dispatched successor off the recovery
-- route. Only the expired untouched packet is fenced and replaced.
DO $fixture$DECLARE n bigint; stamp timestamptz:=clock_timestamp(); q jsonb;BEGIN
 SELECT count(*) INTO n FROM public.fixture_network_calls;
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 THEN RAISE EXCEPTION 'LIVE_PREPARATION_WAS_REQUEUED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET activation_dispatch=jsonb_set(activation_dispatch,'{claimed_activation_successor_preparation}',
  activation_dispatch->'claimed_activation_successor_preparation'||jsonb_build_object(
   'issued_at',floor(extract(epoch FROM stamp-interval '14 minutes'))::bigint,
   'queued_at',stamp-interval '14 minutes','authenticated_at',stamp-interval '13 minutes'))
 WHERE request_id=fid(6);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET prepared_at=stamp-interval '12 minutes',
  expires_at=stamp-interval '11 minutes',approval_receipt_sha256=h('f')
 WHERE request_id=fid(94);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 THEN RAISE EXCEPTION 'APPROVED_EXPIRED_PACKET_REPLACED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET approval_receipt_sha256=NULL,
  activation_dispatch=jsonb_build_object('state','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY') WHERE request_id=fid(94);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 THEN RAISE EXCEPTION 'UNVERIFIED_DISPATCH_WAS_REPLAYED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=NULL WHERE request_id=fid(94);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NULL
 THEN RAISE EXCEPTION 'EXPIRED_UNCLAIMED_SUCCESSOR_NOT_REPREPARED';END IF;
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 OR (SELECT count(*) FROM public.fixture_network_calls)<>n+1
 THEN RAISE EXCEPTION 'EXPIRED_SUCCESSOR_REPREPARATION_WAS_DUPLICATED';END IF;
 SELECT activation_dispatch->'claimed_activation_successor_preparation_history'->0->'return_observation' INTO q
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 IF NOT coalesce(q @> jsonb_build_object('status','EXPIRED_UNCLAIMED_PREPARATION_FENCED',
   'expired_successor_request_id',fid(94),'replay_authorized',false,'execution_authorized',false,
   'historical_activation_outcome_verified',false),false)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(94)
  AND state='EXPIRED_UNAPPROVED' AND claim_id IS NULL AND approval_receipt_sha256 IS NULL AND activation_dispatch IS NULL)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(95)
  AND state='CLAIMED_ONCE' AND claim_id=fid(96) AND provider_alias_observed_at IS NULL)
 THEN RAISE EXCEPTION 'HISTORICAL_OR_EXPIRED_PACKET_EVIDENCE_CHANGED';END IF;
END$fixture$;
SAVEPOINT claimed_preauth_timeout_fixture;
DO $fixture$DECLARE n bigint; stamp timestamptz:=clock_timestamp(); m jsonb; ar jsonb; failure jsonb; queued bigint;BEGIN
 SELECT count(*) INTO n FROM public.fixture_network_calls;
 SELECT activation_dispatch->'claimed_activation_successor_preparation',
  activation_dispatch->'claimed_activation_successor_preparation_history' INTO m,ar
  FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 queued:=(m->>'network_request_id')::bigint;
 -- All rows already in the fixture are historical relative to the
 -- simulated timeout. Translate their preparation times as well.
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET prepared_at=least(prepared_at,stamp-interval '7 minutes') WHERE shift_id=fid(2);
 m:=m||jsonb_build_object('issued_at',floor(extract(epoch FROM stamp-interval '6 minutes'))::bigint,
  'queued_at',stamp-interval '6 minutes');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=
  jsonb_set(activation_dispatch,'{claimed_activation_successor_preparation}',m) WHERE request_id=fid(6);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 THEN RAISE EXCEPTION 'MISSING_EXACT_TIMEOUT_RETURN_REQUEUED';END IF;
 failure:='{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_authenticate_benchmark_release_transport_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"next_governed_action":"RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}'::jsonb;
 INSERT INTO net._http_response VALUES(queued,503,false,null,stamp-interval '5 minutes 45 seconds',failure::text);
 INSERT INTO net.http_request_queue VALUES(queued);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 THEN RAISE EXCEPTION 'EXACT_TIMEOUT_STILL_IN_FLIGHT_REQUEUED';END IF;
 DELETE FROM net.http_request_queue WHERE id=queued;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=
  jsonb_set(activation_dispatch,'{claimed_activation_successor_preparation_history,0,return_observation,production_changed}','true'::jsonb)
  WHERE request_id=fid(6);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 THEN RAISE EXCEPTION 'ALTERED_EXPIRY_EVIDENCE_ACCEPTED_FOR_TIMEOUT';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=
  jsonb_set(activation_dispatch,'{claimed_activation_successor_preparation_history}',ar)
  WHERE request_id=fid(6);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NULL
 THEN RAISE EXCEPTION 'EXACT_CLAIMED_SUCCESSOR_PREAUTH_TIMEOUT_NOT_RECOVERED';END IF;
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 OR (SELECT count(*) FROM public.fixture_network_calls)<>n+1
 OR NOT EXISTS (SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6)
  AND activation_dispatch->'claimed_activation_successor_preparation_history'->0=ar->0
  AND activation_dispatch->'claimed_activation_successor_preparation_history'->1->'return_observation' @>
   jsonb_build_object('status','EXACT_SUCCESSOR_PREAUTH_TIMEOUT_FENCED','previous_expiry_receipt_sha256',
    ar->0->'return_observation'->>'receipt_sha256','replay_authorized',false,'execution_authorized',false))
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(95)
  AND claim_id=fid(96) AND state='CLAIMED_ONCE' AND provider_alias_observed_at IS NULL)
 THEN RAISE EXCEPTION 'TIMEOUT_RECOVERY_DUPLICATED_OR_TOUCHED_PRIOR_CLAIM';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; prev jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls ORDER BY ctid DESC LIMIT 1;
 SELECT body INTO prev FROM public.fixture_network_calls ORDER BY ctid DESC OFFSET 1 LIMIT 1;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),prev->>'intent',
  (prev->>'issued_at')::bigint,prev->>'signature',repeat('e',40),'dpl_timeoutrefresh123');
 IF q->>'status' IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
 THEN RAISE EXCEPTION 'SUPERSEDED_TIMEOUT_SIGNATURE_ACCEPTED';END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',
  (b->>'issued_at')::bigint,b->>'signature',repeat('8',40),'dpl_freshclaimed123');
 IF q->>'status' IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
 THEN RAISE EXCEPTION 'EXPIRED_TARGET_ACCEPTED_AFTER_TIMEOUT';END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',
  (b->>'issued_at')::bigint,b->>'signature',repeat('e',40),'dpl_timeoutrefresh123');
 IF NOT coalesce(q @> '{"status":"EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED","preparation_only":true,"execution_authorized":false,"production_changed":false}'::jsonb,false)
 THEN RAISE EXCEPTION 'EXACT_POST_TIMEOUT_PREPARATION_NOT_AUTHENTICATED %',q;END IF;
END$fixture$;
RESET ROLE;
-- A prepared packet after recovery is not durable permission to execute.
-- If it ages out untouched, the same watchdog can renew it once more
-- while preserving the preceding expiry, timeout and unresolved activation.
DO $fixture$DECLARE n bigint; h0 jsonb; h1 jsonb; stamp timestamptz:=clock_timestamp();BEGIN
 SELECT count(*) INTO n FROM public.fixture_network_calls;
 SELECT activation_dispatch->'claimed_activation_successor_preparation_history' INTO h0
  FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=
  jsonb_set(activation_dispatch,'{claimed_activation_successor_preparation}',
   activation_dispatch->'claimed_activation_successor_preparation'||jsonb_build_object(
    'issued_at',floor(extract(epoch FROM stamp-interval '4 minutes'))::bigint,
    'queued_at',stamp-interval '4 minutes','authenticated_at',stamp-interval '3 minutes'))
  WHERE request_id=fid(6);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,prepared_at,
  capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,previous_release_sha,previous_release_ref,proposal_fingerprint)
 SELECT fid(197),owner_id,shift_id,'PREPARED',stamp-interval '1 minute',stamp-interval '2 minutes',capability_key,
  runtime_scope||jsonb_build_object('diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',h('9'),'target_deployment_id','dpl_timeoutrefresh123'),
  repeat('e',40),release_ref,scheduled_alias,release_sha,release_ref,h('f')
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET approval_receipt_sha256=h('d') WHERE request_id=fid(197);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 THEN RAISE EXCEPTION 'POST_TIMEOUT_APPROVED_PACKET_REPLACED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET approval_receipt_sha256=NULL WHERE request_id=fid(197);
 IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NULL
 THEN RAISE EXCEPTION 'EXPIRED_POST_TIMEOUT_PACKET_NOT_RENEWED';END IF;
 SELECT activation_dispatch->'claimed_activation_successor_preparation_history' INTO h1
  FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 IF jsonb_array_length(h1)<>3 OR h1->0 IS DISTINCT FROM h0->0 OR h1->1 IS DISTINCT FROM h0->1
 OR NOT coalesce(h1->2->'return_observation' @> jsonb_build_object('status','EXPIRED_UNCLAIMED_PREPARATION_FENCED',
  'expired_successor_request_id',fid(197),'previous_timeout_receipt_sha256',h0->1->'return_observation'->>'receipt_sha256',
  'historical_activation_outcome_verified',false,'replay_authorized',false,'execution_authorized',false),false)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(197)
  AND state='EXPIRED_UNAPPROVED' AND claim_id IS NULL AND approval_receipt_sha256 IS NULL)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(95)
  AND state='CLAIMED_ONCE' AND claim_id=fid(96) AND provider_alias_observed_at IS NULL)
 OR reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL
 OR (SELECT count(*) FROM public.fixture_network_calls)<>n+1
 THEN RAISE EXCEPTION 'POST_TIMEOUT_RENEWAL_LOST_LINEAGE_OR_DUPLICATED';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls ORDER BY ctid DESC LIMIT 1;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',
  (b->>'issued_at')::bigint,b->>'signature',repeat('e',40),'dpl_timeoutrefresh123');
 IF q->>'status' IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
 THEN RAISE EXCEPTION 'EXPIRED_POST_TIMEOUT_TARGET_ACCEPTED';END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',
  (b->>'issued_at')::bigint,b->>'signature',repeat('f',40),'dpl_postexpiryrefresh123');
 IF NOT coalesce(q @> '{"status":"EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED","preparation_only":true,"execution_authorized":false,"production_changed":false}'::jsonb,false)
 THEN RAISE EXCEPTION 'POST_TIMEOUT_RENEWAL_TRANSPORT_NOT_AUTHENTICATED %',q;END IF;
END$fixture$;
RESET ROLE;
ROLLBACK TO SAVEPOINT claimed_preauth_timeout_fixture;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls ORDER BY ctid DESC LIMIT 1;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',
  (b->>'issued_at')::bigint,b->>'signature',repeat('8',40),'dpl_freshclaimed123');
 IF q->>'status' IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
 THEN RAISE EXCEPTION 'EXPIRED_PREPARATION_TARGET_REAUTHENTICATED';END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',
  (b->>'issued_at')::bigint,b->>'signature',repeat('e',40),'dpl_unclaimedrefresh123');
 IF q->>'status' IS DISTINCT FROM 'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED' OR q->>'preparation_only' IS DISTINCT FROM 'true'
 THEN RAISE EXCEPTION 'EXPIRED_SUCCESSOR_FRESH_FENCED_PREPARATION_AUTH_FAILED %',q;END IF;
END$fixture$;
RESET ROLE;
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,previous_release_sha,previous_release_ref)
 SELECT fid(196),owner_id,shift_id,'PREPARED',clock_timestamp()+interval '10 minutes',capability_key,
 runtime_scope||jsonb_build_object('diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',h('9'),'target_deployment_id','dpl_unclaimedrefresh123'),
 repeat('e',40),release_ref,scheduled_alias,release_sha,release_ref FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
DO $fixture$BEGIN
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(196)
  AND state='PREPARED' AND claim_id IS NULL AND activation_dispatch IS NULL)
 THEN RAISE EXCEPTION 'REPLACEMENT_PREPARATION_BYPASSED_ACTIVATION_RECONCILIATION';END IF;
END$fixture$;
SAVEPOINT present_worker_observation_fixture;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN IF NOT EXISTS governed_wake_request_id bigint;
CREATE TEMP TABLE fixture_observed_wake_calls(shift_id uuid);
CREATE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid)
RETURNS bigint LANGUAGE plpgsql AS $fixture_wake$
BEGIN
 INSERT INTO pg_temp.fixture_observed_wake_calls VALUES(p_shift_id);
 INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,owner_id,shift_id,original_work_id,source_ref,signal_kind,state,release_continuation_claim_id,governed_wake_request_id)
 SELECT public.fid(299),b.owner_id,b.shift_id,b.runtime_scope->>'original_work_id',b.runtime_scope->>'source_ref',
 'VERIFIED_DIAGNOSTIC_TEST_PREPARATION','SHADOW_PENDING',b.claim_id,777
 FROM reality_internal.governed_worker_release_approvals_v1 b WHERE b.request_id=public.fid(196) AND b.shift_id=p_shift_id;
 RETURN 777;
END $fixture_wake$;
DO $fixture$
DECLARE a record; historical record; prior record; marker jsonb; body jsonb; obs jsonb; receipt jsonb; net_id bigint; network_before bigint; queued jsonb; witness jsonb; altered jsonb; witness_clock timestamptz;
BEGIN
 SELECT * INTO historical FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(95);
 SELECT * INTO prior FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 marker:=prior.activation_dispatch->'claimed_activation_successor_preparation';
 net_id:=(marker->>'network_request_id')::bigint;
 UPDATE reality_internal.governed_worker_release_approvals_v1
  SET proposal_fingerprint=h('2'),prepared_at=clock_timestamp(),
   provider_release_proof_sha256=h('f'),independent_isolation_proof_sha256=h('1'),independent_ci_run_id=123,
   runtime_scope=runtime_scope||jsonb_build_object(
    'release_sha',repeat('e',40),'release_ref',prior.release_ref,
    'rollback_previous_deployment_id',prior.provider_alias_observed_deployment_id,
    'provider_release_proof_sha256',h('f'),'independent_isolation_proof_sha256',h('1'),
    'activation_artifact',jsonb_build_object('artifact_kind','GITHUB_CI_SOURCE_BUNDLE','artifact_sha256',h('2'),'release_sha',repeat('e',40),'run_id',123),
    'diagnostic_ci_run_id',123,'activation_controller_host','reality-candidate-maloney2323-5310s-projects.vercel.app',
    'qualifier_receipt_sha256',h('b'),'diagnostic_incident_id',fid(3),'diagnostic_evidence_sha256',h('d'))
  WHERE request_id=fid(196) RETURNING * INTO a;
 IF reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state' IS DISTINCT FROM 'EARLIER_ACTIVATION_DELIVERY_RECONCILIATION_REQUIRED'
 THEN RAISE EXCEPTION 'MISSING_PRESENT_RECEIPT_DID_NOT_KEEP_OLD_CLAIM_FENCE';END IF;
 IF reality_internal.read_benchmark_present_worker_observation_v1(a.request_id,historical.request_id) IS NOT NULL
 THEN RAISE EXCEPTION 'PRESENT_OBSERVATION_FABRICATED_FROM_PREPARED_PACKET';END IF;
 obs:=jsonb_build_object(
  'schema','reality-benchmark-current-worker-provider-observation-v1','status','CURRENT_PREVIOUS_WORKER_INDEPENDENTLY_OBSERVED',
  'provider','VERCEL','owner_id',a.owner_id,'shift_id',a.shift_id,
  'prepared_request_id',a.request_id,'prepared_proposal_fingerprint',a.proposal_fingerprint,
  'source_preparation_request_id',prior.request_id,'source_preparation_fingerprint',prior.proposal_fingerprint,
  'claimed_activation_recovery_receipt_sha256',historical.activation_dispatch#>>'{recovery_qualification,receipt_sha256}',
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
  'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',a.runtime_scope->'continuity_revision','scheduled_alias',a.scheduled_alias,
  'observed_deployment_id',prior.provider_alias_observed_deployment_id,'observed_release_sha',prior.release_sha,
  'observed_release_ref',prior.release_ref,
  'observed_at',to_char((marker->>'authenticated_at')::timestamptz AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'historical_activation_outcome_verified',false,'activation_authorized',false,'execution_authorized',false,
  'replay_authorized',false,'production_changed',false);
 body:=jsonb_build_object('status','DIAGNOSTIC_REVIEW_SUCCESSOR_PACKET_PREPARED','current_worker_observation',obs,
  'release_switch_attempted',false,'production_changed',false,'new_shift_started',false,
  'original_job_completed',false,'owner_approval_granted_by_controller',false,
  'release_preparation',jsonb_build_object('status','SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED',
   'request_id',a.request_id,'proposal_fingerprint',a.proposal_fingerprint,'owner_id',a.owner_id,'shift_id',a.shift_id,
   'release_sha',a.release_sha,'owner_approval_granted',false,'release_changed',false,'original_job_completed',false));
 -- Model pg_net's live transaction-start timestamp, which can
 -- precede authentication, provider observation, and prepared_at.
 INSERT INTO net._http_response VALUES(net_id,200,false,null,(marker->>'queued_at')::timestamptz,body::text);
 receipt:=reality_internal.read_benchmark_present_worker_observation_v1(a.request_id,historical.request_id);
 IF NOT coalesce(receipt @> jsonb_build_object('status','PRESENT_WORKER_EVIDENCE_VERIFIED_NO_ACTIVATION',
  'old_outcome','UNKNOWN','old_write_window_expired',true,'activation_authorized',false,'execution_authorized',false,'replay_authorized',false),false)
 OR receipt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((receipt-'receipt_sha256'::text)::text,'UTF8')),'hex')
 THEN RAISE EXCEPTION 'SIGNED_PREPARATION_RETURN_NOT_VERIFIED %',receipt;END IF;
 UPDATE net._http_response SET created=(marker->>'queued_at')::timestamptz-interval '1 second' WHERE id=net_id;
 IF reality_internal.read_benchmark_present_worker_observation_v1(a.request_id,historical.request_id) IS NOT NULL
 THEN RAISE EXCEPTION 'UNRELATED_RESPONSE_OUTSIDE_EXACT_QUEUE_WINDOW_VERIFIED';END IF;
 UPDATE net._http_response SET created=(marker->>'queued_at')::timestamptz WHERE id=net_id;
 UPDATE net._http_response SET content=jsonb_set(body,'{current_worker_observation,observed_deployment_id}','"dpl_wrong123456"'::jsonb)::text WHERE id=net_id;
 IF reality_internal.read_benchmark_present_worker_observation_v1(a.request_id,historical.request_id) IS NOT NULL
 OR reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state' IS DISTINCT FROM 'EARLIER_ACTIVATION_DELIVERY_RECONCILIATION_REQUIRED'
 THEN RAISE EXCEPTION 'MISMATCHED_CURRENT_WORKER_VERIFIED';END IF;
 UPDATE net._http_response SET content=jsonb_set(body,'{current_worker_observation,activation_authorized}','true'::jsonb)::text WHERE id=net_id;
 IF reality_internal.read_benchmark_present_worker_observation_v1(a.request_id,historical.request_id) IS NOT NULL
 THEN RAISE EXCEPTION 'PROVIDER_OBSERVATION_GRANTED_ACTIVATION';END IF;
 UPDATE net._http_response SET content=body::text WHERE id=net_id;
 INSERT INTO net.http_request_queue VALUES((historical.activation_dispatch->>'network_request_id')::bigint);
 IF reality_internal.read_benchmark_present_worker_observation_v1(a.request_id,historical.request_id) IS NOT NULL
 THEN RAISE EXCEPTION 'PENDING_OLDER_DELIVERY_TREATED_AS_FENCED';END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=a.request_id
  AND state='PREPARED' AND approval_receipt_sha256 IS NULL AND claim_id IS NULL AND activation_dispatch IS NULL)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=historical.request_id
  AND state='CLAIMED_ONCE' AND claim_id=historical.claim_id AND provider_alias_observed_at IS NULL)
 THEN RAISE EXCEPTION 'READ_ONLY_OBSERVATION_CHANGED_ACTIVATION_STATE';END IF;
 DELETE FROM net.http_request_queue WHERE id::text=historical.activation_dispatch->>'network_request_id';
 INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1 VALUES('preview-governed-employee-shift-worker',clock_timestamp()+interval '3 minutes',null);
 IF reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state' IS DISTINCT FROM 'EXISTING_SIGNED_WORKER_ACTIVE_DEFER_ACTIVATION'
 THEN RAISE EXCEPTION 'PRESENT_RECEIPT_BYPASSED_EXISTING_WORKER_CAPACITY_CHECK';END IF;
 DELETE FROM reality_internal.governed_preview_shift_worker_leases_v1 WHERE released_at IS NULL;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=jsonb_set(runtime_scope,'{plan_fingerprint}',to_jsonb(h('6'))) WHERE request_id=a.request_id;
 IF reality_internal.notify_qualified_benchmark_activation_v1(a.request_id)->>'state' IS DISTINCT FROM 'NO_CURRENT_MAINTENANCE_WARRANT'
 THEN RAISE EXCEPTION 'PRESENT_RECEIPT_BYPASSED_EXACT_WARRANT';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=a.runtime_scope WHERE request_id=a.request_id;
 SELECT count(*) INTO network_before FROM public.fixture_network_calls;
 PERFORM reality_internal.notify_qualified_benchmark_recovery_v1();
 SELECT activation_dispatch INTO queued FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=a.request_id;
 IF queued->>'state' IS DISTINCT FROM 'QUEUED'
 OR queued->'present_worker_verification_receipt' IS DISTINCT FROM receipt
 OR (SELECT count(*) FROM public.fixture_network_calls)<>network_before+1
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=a.request_id
   AND state='PREPARED' AND approval_receipt_sha256 IS NULL AND claim_id IS NULL)
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=historical.request_id
   AND state='CLAIMED_ONCE' AND claim_id=historical.claim_id AND provider_alias_observed_at IS NULL)
 THEN RAISE EXCEPTION 'WATCHDOG_DID_NOT_HAND_VERIFIED_RECEIPT_TO_EXISTING_APPROVAL_PATH %',queued;END IF;
 PERFORM reality_internal.notify_qualified_benchmark_recovery_v1();
 IF (SELECT count(*) FROM public.fixture_network_calls)<>network_before+1
 THEN RAISE EXCEPTION 'VERIFIED_RECEIPT_REQUEUED_ACTIVATION';END IF;
 IF reality_internal.read_observed_successor_wake_predecessor_v1(historical.request_id) IS NOT NULL
 THEN RAISE EXCEPTION 'UNOBSERVED_RELEASE_CLEARED_OLD_WORKER_FENCE';END IF;
 -- Use one captured clock across both fixture columns; PostgreSQL does
 -- not promise to evaluate SET expressions in their written order.
 SELECT clock_timestamp() INTO witness_clock;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET state='CLAIMED_ONCE',claim_id=fid(198),approval_receipt_sha256=h('a'),claimed_at=witness_clock,
  provider_alias_observed_at=witness_clock,provider_alias_observed_deployment_id=runtime_scope->>'target_deployment_id'
 WHERE request_id=a.request_id;
 witness:=reality_internal.read_observed_successor_wake_predecessor_v1(historical.request_id);
 IF NOT coalesce(witness @> jsonb_build_object('status','EXACT_OBSERVED_SUCCESSOR_CAN_REENTER_WAKE_CHECKS',
  'prior_claim_id',historical.claim_id,'successor_claim_id',fid(198),'historical_outcome','UNKNOWN',
  'execution_authorized',false,'replay_authorized',false,'production_changed',false),false)
 THEN RAISE EXCEPTION 'EXACT_ACTIVATION_PROOF_NOT_CARRIED_INTO_WAKE %',witness;END IF;
 altered:=(receipt-'receipt_sha256'::text)||jsonb_build_object('prior_claim_id',fid(199));
 altered:=altered||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(altered::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=
  jsonb_set(activation_dispatch,'{present_worker_verification_receipt}',altered) WHERE request_id=a.request_id;
 IF reality_internal.read_observed_successor_wake_predecessor_v1(historical.request_id) IS NOT NULL
 THEN RAISE EXCEPTION 'REHASHED_OTHER_CLAIM_CLEARED_WORKER_FENCE';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=queued WHERE request_id=a.request_id;
 INSERT INTO net.http_request_queue VALUES((historical.activation_dispatch->>'network_request_id')::bigint);
 IF reality_internal.read_observed_successor_wake_predecessor_v1(historical.request_id) IS NOT NULL
 THEN RAISE EXCEPTION 'PENDING_OLD_DELIVERY_CLEARED_WORKER_FENCE';END IF;
 DELETE FROM net.http_request_queue WHERE id::text=historical.activation_dispatch->>'network_request_id';
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=historical.request_id
  AND state='CLAIMED_ONCE' AND claim_id=historical.claim_id AND provider_alias_observed_at IS NULL)
 OR (SELECT count(*) FROM public.fixture_network_calls)<>network_before+1
 THEN RAISE EXCEPTION 'READ_ONLY_WAKE_VERIFICATION_CHANGED_PRIOR_WORK';END IF;
 PERFORM reality_internal.notify_qualified_benchmark_recovery_v1();
 IF (SELECT count(*) FROM pg_temp.fixture_observed_wake_calls)<>1
 OR NOT EXISTS(SELECT 1 FROM pg_temp.fixture_observed_wake_calls WHERE shift_id=a.shift_id)
 THEN RAISE EXCEPTION 'OBSERVED_SUCCESSOR_WAS_NOT_HANDED_TO_EXISTING_WAKE_NOTIFIER';END IF;
 PERFORM reality_internal.notify_qualified_benchmark_recovery_v1();
 IF (SELECT count(*) FROM pg_temp.fixture_observed_wake_calls)<>1
 THEN RAISE EXCEPTION 'ALREADY_QUEUED_WAKE_WAS_REOFFERED';END IF;
END$fixture$;
ROLLBACK TO SAVEPOINT present_worker_observation_fixture;
ROLLBACK TO SAVEPOINT claimed_activation_successor_fixture;
-- A fresh interruption on the same original prepares a separate successor.
UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||'{"diagnostic_test_preparation_v1":true}'::jsonb WHERE request_id=fid(6);
DO $fixture$DECLARE detail jsonb; receipt jsonb; src jsonb;BEGIN
 detail:=jsonb_build_object('run_id',fid(70),'release_claim_id',fid(7),'release_receipt_sha256',h('8'));
 receipt:=detail||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(detail::text,'UTF8')),'hex'));
 src:=jsonb_build_object('blocker_code','LEASE_EXPIRED_UNSETTLED','original_work_id','work:'||repeat('c',32),'source_ref','https://github.com/example/repo/pull/1',
 'interrupted_operation_receipt',receipt,'investigation_only',true,'worker_outcome','OUTCOME_UNKNOWN','provider_outcome_verified',false,'provider_nonexecution_verified',false,
 'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false);
 INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,worker_stage,started_at,finished_at,interrupted_evidence_failure_v1)
 VALUES(fid(70),'FAILED','SHIFT_DB_BOUNDARY',now()-interval '10 minutes',now(),receipt);
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id,owner_id,shift_id,release_claim_id,running_release_sha,release_receipt_sha256)
 SELECT fid(70),owner_id,shift_id,claim_id,release_sha,h('8') FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,incident_id,evidence_sha256,phase,kind,evidence_key,source_evidence)
 VALUES(fid(1),fid(2),fid(71),'sha256:'||encode(sha256(convert_to(src::text,'UTF8')),'hex'),'DETECTED','SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED','fixture-interruption',src);
END$fixture$;
CREATE OR REPLACE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(p_shift uuid)
 RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',i.owner_id,'shift_id',i.shift_id,
  'original_work_id','work:'||repeat('c',32),'source_ref','https://github.com/example/repo/pull/1',
  'diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256,'qualifier_receipt_sha256',public.h('b'),
  'continuity_head_sha256',public.h('6'),'continuity_revision',2,'diagnostic_only',true,'read_only',true,
  'execution_authorized',false,'installation_authorized',false,'replay_authorized',false,'original_job_completed',false,'production_changed',false)
 FROM reality_internal.owner_shift_continuity_incidents_v1 i WHERE i.incident_id=public.fid(71) AND i.shift_id=p_shift $f$;
DO $fixture$DECLARE d jsonb; q bigint;BEGIN
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(fid(6));
 IF d->>'preparation_kind' IS DISTINCT FROM 'INTERRUPTED_DIAGNOSTIC_SUCCESSOR' OR d ? 'investigation_receipt_sha256' THEN RAISE EXCEPTION 'INTERRUPTED_PREPARATION_NOT_QUALIFIED %',d;END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='STARTED' WHERE run_id=fid(70);
 IF reality_internal.read_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL THEN RAISE EXCEPTION 'NONTERMINAL_INTERRUPTION_ACCEPTED';END IF;
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='FAILED' WHERE run_id=fid(70);
 q:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6));
 IF q IS NULL OR reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(6)) IS NOT NULL THEN RAISE EXCEPTION 'INTERRUPTION_PREPARATION_NOT_QUEUED_ONCE';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls ORDER BY ctid DESC LIMIT 1;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('d',40),'dpl_interrupt123');
 IF NOT coalesce(q @> '{"status":"EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED","preparation_kind":"INTERRUPTED_DIAGNOSTIC_SUCCESSOR","preparation_only":true,"execution_authorized":false}'::jsonb,false)
  OR q->>'diagnostic_incident_id' IS DISTINCT FROM fid(71)::text OR q ? 'investigation_receipt_sha256' THEN RAISE EXCEPTION 'INTERRUPTION_PREPARATION_AUTH_UNVERIFIED %',q;END IF;
 IF public.reality_authenticate_benchmark_release_transport_v1(fid(6),h('4'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('d',40),'dpl_interrupt123')->>'status'<>'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'INTERRUPTION_PREPARATION_REPLAY_ACCEPTED';END IF;
END$fixture$;
RESET ROLE;
-- Preserve the historical proof reader contract; this isolated fixture tests
-- the actual present-eligibility chain from an independently verified anchor.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN IF NOT EXISTS independent_ci_run_id bigint;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET independent_ci_run_id=123,
 runtime_scope=runtime_scope||jsonb_build_object('continuity_root_id',fid(72)),
 prepared_at=clock_timestamp()-interval '3 minutes' WHERE request_id=fid(6);
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,approval_receipt_sha256,claim_id,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,provider_release_proof_sha256,independent_isolation_proof_sha256,proposal_fingerprint,prepared_at,previous_release_sha,previous_release_ref,provider_alias_observed_deployment_id,claimed_at,provider_alias_observed_at,independent_ci_run_id)
 SELECT fid(80),owner_id,shift_id,'CLAIMED_ONCE',clock_timestamp()-interval '10 minutes',h('9'),fid(81),capability_key,runtime_scope,
 repeat('9',40),release_ref,scheduled_alias,provider_release_proof_sha256,independent_isolation_proof_sha256,h('9'),
 clock_timestamp()-interval '20 minutes',previous_release_sha,previous_release_ref,NULL,clock_timestamp()-interval '19 minutes',NULL,123
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,approval_receipt_sha256,claim_id,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,provider_release_proof_sha256,independent_isolation_proof_sha256,proposal_fingerprint,prepared_at,previous_release_sha,previous_release_ref,provider_alias_observed_deployment_id,claimed_at,provider_alias_observed_at,independent_ci_run_id)
 SELECT fid(82),a.owner_id,a.shift_id,'CLAIMED_ONCE',clock_timestamp()+interval '10 minutes',h('9'),fid(83),a.capability_key,
 a.runtime_scope||jsonb_build_object('release_sha',repeat('d',40),'target_deployment_id','dpl_interrupt123','rollback_previous_deployment_id','dpl_successor123','diagnostic_incident_id',i.incident_id,'diagnostic_evidence_sha256',i.evidence_sha256),
 repeat('d',40),a.release_ref,a.scheduled_alias,a.provider_release_proof_sha256,a.independent_isolation_proof_sha256,h('8'),
 clock_timestamp(),a.release_sha,a.release_ref,'dpl_interrupt123',clock_timestamp(),clock_timestamp(),123
 FROM reality_internal.governed_worker_release_approvals_v1 a CROSS JOIN reality_internal.owner_shift_continuity_incidents_v1 i
 WHERE a.request_id=fid(6) AND i.incident_id=fid(71);
DO $fixture$DECLARE proof jsonb;BEGIN
 SELECT jsonb_build_object('schema','reality-diagnostic-operational-supersession-v1','status','HISTORICAL_OUTCOME_UNKNOWN_CURRENT_RELEASE_CHAIN_VERIFIED',
  'prior_request_id',a.request_id,'prior_claim_id',a.claim_id,'prior_release_sha',a.release_sha,'owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
  'current_release_sha',repeat('b',40),'current_deployment','dpl_successor123','release_lineage',jsonb_build_array(jsonb_build_object('request_id',fid(6))),
  'historical_outcome_verified',false,'prior_effect_absence_verified',false,'historical_record_preserved',true,'replay_authorized',false,
  'new_authority_granted',false,'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false)
 INTO proof FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=fid(80);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_build_object('operational_supersession',
 proof||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(proof::text,'UTF8')),'hex'))) WHERE request_id=fid(80);
END$fixture$;
CREATE OR REPLACE FUNCTION reality_internal.read_diagnostic_activation_supersession_v1(p_prior_request_id uuid,p_expected_current_sha text DEFAULT NULL,p_expected_current_deployment text DEFAULT NULL)
 RETURNS jsonb LANGUAGE sql AS $f$
 SELECT activation_dispatch->'operational_supersession' FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_prior_request_id AND request_id=public.fid(80) AND p_expected_current_sha=repeat('b',40) AND p_expected_current_deployment='dpl_successor123'
 $f$;
DO $fixture$DECLARE q jsonb; marker jsonb;BEGIN
 q:=reality_internal.read_diagnostic_activation_present_eligibility_v1(fid(80),repeat('d',40),'dpl_interrupt123');
 IF NOT coalesce(q @> jsonb_build_object('status','PAST_PROOF_PRESENT_ACTIVATION_VERIFIED','current_request_id',fid(82),
 'historical_outcome_verified',false,'worker_completion_verified_by_this_receipt',false,'replay_authorized',false,'execution_authorized',false),false)
 THEN RAISE EXCEPTION 'INTERRUPTION_PRESENT_ELIGIBILITY_NOT_CONNECTED %',q;END IF;
 SELECT activation_dispatch->'interruption_preparation' INTO marker FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(6);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_set(activation_dispatch,'{interruption_preparation}',marker-'authenticated_at') WHERE request_id=fid(6);
 IF reality_internal.read_diagnostic_activation_present_eligibility_v1(fid(80),repeat('d',40),'dpl_interrupt123') IS NOT NULL THEN RAISE EXCEPTION 'UNAUTHENTICATED_RELEASE_CHAIN_ACCEPTED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_set(activation_dispatch,'{interruption_preparation}',marker) WHERE request_id=fid(6);
 UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='STARTED' WHERE run_id=fid(70);
 IF reality_internal.read_diagnostic_activation_present_eligibility_v1(fid(80),repeat('d',40),'dpl_interrupt123') IS NOT NULL THEN RAISE EXCEPTION 'NONTERMINAL_RELEASE_CHAIN_ACCEPTED';END IF;
END$fixture$;
-- The canonical proof reader is exercised in the separate diagnostic fixture.
-- Here verify that its exact digest traverses the real one-use preparation
-- transport, not the success-review path or alias-switch authority.
CREATE FUNCTION reality_internal.read_failed_qualifier_diagnostic_retry_v1(p_release_claim uuid)
 RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('receipt_sha256',public.h('5'),'remaining_investigation_attempts',2,
 'diagnostic_incident_id',a.runtime_scope->>'diagnostic_incident_id','diagnostic_evidence_sha256',a.runtime_scope->>'diagnostic_evidence_sha256',
 'original_work_id',a.runtime_scope->>'original_work_id','source_ref',a.runtime_scope->>'source_ref',
 'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
 'last_investigation_failure',jsonb_build_object('failed_at',a.prepared_at),
 'diagnostic_only',true,'execution_authorized',false,'replay_authorized',false,'new_attempt_authorized',false,'production_changed',false)
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.claim_id=p_release_claim AND p_release_claim=public.fid(83)
$f$;
UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope-'diagnostic_test_preparation_v1'-'diagnostic_review_receipt_sha256'
 WHERE request_id=fid(82);
DO $fixture$DECLARE d jsonb; q bigint;BEGIN
 d:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(fid(82));
 IF d->>'preparation_kind' IS DISTINCT FROM 'FAILED_DIAGNOSTIC_INVESTIGATION_RETRY'
 OR d->>'retry_receipt_sha256' IS DISTINCT FROM h('5') OR d ? 'investigation_receipt_sha256'
 THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_PREPARATION_NOT_QUALIFIED %',d;END IF;
 q:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(82));
 IF q IS NULL OR reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(82)) IS NOT NULL
 THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_PREPARATION_NOT_ONCE';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls ORDER BY ctid DESC LIMIT 1;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(82),h('8'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('f',40),'dpl_retry123');
 IF NOT coalesce(q @> '{"status":"EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED","preparation_kind":"FAILED_DIAGNOSTIC_INVESTIGATION_RETRY","preparation_only":true,"execution_authorized":false,"production_changed":false}'::jsonb,false)
 OR q->>'retry_receipt_sha256' IS DISTINCT FROM h('5') OR q->>'diagnostic_incident_id' IS DISTINCT FROM fid(71)::text
 THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_AUTHENTICATION_NOT_BOUND %',q;END IF;
 IF public.reality_authenticate_benchmark_release_transport_v1(fid(82),h('8'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('f',40),'dpl_retry123')->>'status'<>'RELEASE_TRANSPORT_UNVERIFIED'
 THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_PREPARATION_REPLAY';END IF;
END$fixture$;
RESET ROLE;
-- A controller that authenticated the request but refused before preparation
-- cannot consume the standing diagnostic grant indefinitely. Preserve the
-- response and issue a new one-use transport; reject the same candidate.
DO $fixture$DECLARE marker jsonb; q bigint;BEGIN
 SELECT activation_dispatch->'diagnostic_retry_preparation' INTO marker
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(82);
 marker:=marker||jsonb_build_object('queued_at',clock_timestamp()-interval '6 minutes');
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_set(activation_dispatch,'{diagnostic_retry_preparation}',marker) WHERE request_id=fid(82);
 INSERT INTO net._http_response VALUES((marker->>'network_request_id')::bigint,403,false,null,clock_timestamp()-interval '5 minutes',
 '{"status":"GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED","owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}');
 q:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(82));
 IF q IS NULL OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=fid(82) AND activation_dispatch->'diagnostic_retry_preparation_history'->0->'return_observation'->>'http_status'='403')
 THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_PRE_EFFECT_REJECTION_NOT_RECONCILED';END IF;
END$fixture$;
SET ROLE service_role;
DO $fixture$DECLARE b jsonb; q jsonb;BEGIN
 SELECT body INTO b FROM public.fixture_network_calls ORDER BY ctid DESC LIMIT 1;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(82),h('8'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('f',40),'dpl_retry123');
 IF q->>'status'<>'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'REJECTED_CANDIDATE_REPLAY_ACCEPTED';END IF;
 q:=public.reality_authenticate_benchmark_release_transport_v1(fid(82),h('8'),b->>'intent',(b->>'issued_at')::bigint,b->>'signature',repeat('e',40),'dpl_retry456');
 IF q->>'status'<>'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED' OR q->>'retry_receipt_sha256'<>h('5')
 THEN RAISE EXCEPTION 'DISTINCT_DIAGNOSTIC_SUCCESSOR_NOT_AUTHENTICATED %',q;END IF;
END$fixture$;
RESET ROLE;
-- Test the exact failed investigation handoff after signed preparation.
-- Historical activation fence eligibility was tested above; isolate the
-- new gate without changing the persisted failed diagnostic receipt.
UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=NULL WHERE request_id=fid(80);
UPDATE reality_internal.owner_shift_continuity_incidents_v1 SET phase='BLOCKED_NEEDS_EVIDENCE' WHERE incident_id=fid(71);
INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,provider_release_proof_sha256,independent_isolation_proof_sha256,proposal_fingerprint,previous_release_sha,previous_release_ref)
 SELECT fid(84),owner_id,shift_id,'PREPARED',clock_timestamp()+interval '10 minutes',capability_key,
 runtime_scope||jsonb_build_object('release_sha',repeat('e',40),'target_deployment_id','dpl_retry456',
 'rollback_previous_deployment_id','dpl_interrupt123','diagnostic_review_continuation_v1',true,
 'activation_controller_host','reality-retry-maloney2323-5310s-projects.vercel.app',
 'activation_artifact',runtime_scope->'activation_artifact'||jsonb_build_object('release_sha',repeat('e',40))),
 repeat('e',40),release_ref,scheduled_alias,provider_release_proof_sha256,independent_isolation_proof_sha256,h('a'),
 release_sha,release_ref FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(82);
DO $fixture$BEGIN
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=fid(84)
  AND activation_dispatch->>'state'='QUEUED' AND state='PREPARED' AND claim_id IS NULL)
 THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_ACTIVATION_NOT_QUEUED';END IF;
 IF reality_internal.notify_qualified_benchmark_activation_v1(fid(84))->>'state'<>'NO_CURRENT_UNDISPATCHED_QUALIFIED_PACKET'
 THEN RAISE EXCEPTION 'FAILED_DIAGNOSTIC_ACTIVATION_DUPLICATED';END IF;
END$fixture$;
ROLLBACK;
SELECT public.reality_owner_delegate_benchmark_activation_v1(fid(2),fid(4),h('3'),'REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION');
UPDATE reality_internal.owner_continuity_qualification_routes_v1 SET reconciliation_checked_at=now();
DO $fixture$BEGIN IF (SELECT count(*) FROM public.fixture_network_calls)<>4 OR (SELECT benchmark_activation_delegation_history->-1->>'state' FROM reality_internal.governed_employee_completion_warrants_v1)<>'REVOKED' THEN RAISE EXCEPTION 'REVOKED_GRANT_DISPATCHED';END IF;END$fixture$;
`;
const builder=readFileSync(new URL('../sql/reality-signed-maintenance-builder-recovery-v1.sql',import.meta.url),'utf8');
const body=(source,name,endTag)=>{
 const a=source.indexOf('CREATE OR REPLACE FUNCTION '+name+'('),b=source.indexOf(endTag,a+1);
 assert(a>=0&&b>a,name);
 return source.slice(a,b+endTag.length);
};
const savedTriageFns=[
 body(builder,'reality_internal.read_saved_signed_builder_failure_for_triage_v1','$saved_builder_failure_triage$;'),
 body(qualifier,'reality_internal.stage_saved_signed_builder_triage_wake_v1','END $saved_builder_triage_wake$;'),
 body(qualifier,'reality_internal.stage_watchdog_saved_builder_triage_v1','END $watchdog_saved_builder_triage$;'),
 body(qualifier,'reality_internal.claim_saved_signed_builder_triage_wake_v1','END $claim_saved_builder_triage$;'),
 body(builder,'public.reality_read_signed_builder_source_triage_scope_v1','END $source_triage_scope$;'),
 body(builder,'public.reality_record_signed_builder_source_triage_v1','END $source_triage_receipt$;')
].join('\n');

const savedTriageChecks=`
BEGIN;
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 ADD COLUMN investigation_attempts int DEFAULT 0, ADD COLUMN investigation_lease_id uuid;
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 ADD COLUMN diagnosis text,ADD COLUMN proposed_upgrade text,
 ADD COLUMN independent_test_requirement text,ADD COLUMN limitations text,ADD COLUMN investigation_receipt_sha256 text, ADD COLUMN investigated_at timestamptz;
ALTER TABLE reality_internal.governed_preview_shift_worker_leases_v1 ADD COLUMN claim_id uuid, ADD COLUMN claimed_at timestamptz;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN governed_wake_nonce uuid,ADD COLUMN governed_wake_queued_at timestamptz,
 ADD COLUMN parent_continuation_stage text, ADD COLUMN ledger_return_condition_sha256 text;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ALTER COLUMN event_id SET DEFAULT gen_random_uuid(),
 ALTER COLUMN state SET DEFAULT 'SHADOW_PENDING', ADD COLUMN signal_next_action text,
 ADD COLUMN previous_receipt_sha256 text, ADD COLUMN event_causality_sha256 text, ADD COLUMN governed_wake_request_id bigint;
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(
 incident_id uuid,owner_id uuid,claimed_shift_id uuid,origin_shift_id uuid,
 original_customer_work_id text,source_ref text,original_job_completed boolean,production_changed boolean,
 recovery_state text,frozen_test_build jsonb,build_attempt_receipts jsonb,build_recovery_decisions jsonb DEFAULT '[]');
GRANT SELECT,UPDATE ON reality_internal.owner_internal_maintenance_jobs_v1 TO service_role;
${savedTriageFns}
-- Isolate the transport from provider networking; it still checks the
-- actual grant, observed predecessor and signed, single-use marker.
CREATE TABLE public.fixture_saved_preparation_input(shift_id uuid PRIMARY KEY,body jsonb);
GRANT SELECT ON public.fixture_saved_preparation_input TO service_role;
CREATE FUNCTION public.reality_read_current_saved_builder_triage_release_evidence_v1(p_shift_id uuid)
 RETURNS jsonb LANGUAGE sql STABLE AS $fixture_scope$
 SELECT body FROM public.fixture_saved_preparation_input a WHERE a.shift_id=p_shift_id
$fixture_scope$;
DELETE FROM vault.decrypted_secrets WHERE name='reality_final_loop_release_preparation_preview_host_v1';
INSERT INTO vault.decrypted_secrets VALUES ('reality_final_loop_release_preparation_preview_host_v1',
 'reality-git-fixture-maloney2323-5310s-projects.vercel.app');
-- Distinct bound fixtures, invalid cross-receipt substitution and one stage per
-- saved failure. The target release records are synthetic acceptance inputs.
DO $triage_fixture$
DECLARE n int; base int; o uuid; s uuid; oldrun uuid; oldev uuid; oldclaim uuid; newclaim uuid;
 m uuid; incident uuid; orig text; src text; head text; grant_digest text; failure text;
 scope jsonb; attempt jsonb; candidate jsonb; evidence jsonb; route jsonb; event_a uuid; event_b uuid;
 signedrun uuid; lease uuid; nonce uuid; incoming jsonb; permit jsonb; written jsonb; inquiry jsonb;
 prep_grant jsonb; demand jsonb; auth jsonb; req bigint; fresh_req bigint; wire jsonb;
 alias text:='reality-signed-worker-maloney2323-5310s-projects.vercel.app';
BEGIN
 FOR n IN 1..2 LOOP
  base:=300+n*20;
  o:=fid(base);s:=fid(base+1);oldrun:=fid(base+2);oldev:=fid(base+3);oldclaim:=fid(base+4);
  newclaim:=fid(base+5);m:=fid(base+6);incident:=fid(base+7);
  orig:='work:'||repeat(n::text,32);src:='https://github.com/example/fixture/pull/'||(90+n)::text;
  head:=h((n+3)::text);grant_digest:=h((n+5)::text);
  INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(s,o,h('a'),NULL,now(),now()-interval '1 hour','infinity');
  INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(s,o,'ACTIVE',
   'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',h('a'),'[]',
   jsonb_build_array(jsonb_build_object('state','ACTIVE','expires_at','infinity','grant_receipt_sha256',grant_digest)));
  route:=jsonb_build_object('diagnostic_only',true,'owner_id',o,'shift_id',s,'original_work_id',orig,'source_ref',src,
   'continuity_revision',n,'continuity_head_sha256',head,'plan_fingerprint',h('a'),'production_changed',false,
   'child_execution_enabled',false,'parent_delivery_enabled',false,'runtime_database_project_ref','hvkfreoagbrphwghjajw');
  INSERT INTO reality_internal.governed_worker_release_approvals_v1(
   request_id,owner_id,shift_id,state,claim_id,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,
   provider_alias_observed_at,provider_alias_observed_deployment_id,claimed_at)
   VALUES(fid(base+8),o,s,'CLAIMED_ONCE',oldclaim,'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
    route||jsonb_build_object('diagnostic_test_preparation_v1',true,'target_deployment_id','dpl_oldfixture'),
    repeat('a',40),'fix/fixture',alias,now()+interval '1 hour', 'dpl_oldfixture',now());
  INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,started_at,finished_at)
   VALUES(oldrun,'COMPLETED',now()-interval '2 minutes',now()-interval '1 minute');
  INSERT INTO reality_internal.final_loop_resume_events_v1(event_id,owner_id,shift_id,original_work_id,source_ref,
    continuity_head_sha256,continuity_revision,state,signal_kind,signal_next_action,governed_wake_worker_run_id,release_continuation_claim_id)
   VALUES(oldev,o,s,orig,src,head,n,'SHADOW_OBSERVED','VERIFIED_DIAGNOSTIC_TEST_PREPARATION',
    'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',oldrun,oldclaim);
  INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(
    worker_run_id,owner_id,shift_id,release_claim_id,running_release_sha,running_release_ref,operating_lane,registered_capabilities)
   VALUES(oldrun,o,s,oldclaim,repeat('a',40),'fix/fixture','NORMAL_SIGNED_SHIFT',
    ARRAY['QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC']);
  scope:=jsonb_build_object('authority_basis','SIGNED_EXISTING_WARRANT','authority_receipt_sha256',grant_digest,
   'maintenance_id',m,'shift_id',s,'owner_id',o,'source_ref',src,'existing_original_work_id',orig,
   'release_sha',repeat('a',40),'diagnostic_event_id',oldev);
  candidate:=jsonb_build_object('reason','SIGNED_MAINTENANCE_MODEL_SIGNED_SOURCE_BROKER_UNVERIFIED');
  attempt:=jsonb_build_object('scope',scope,'request_id',fid(base+9)::text,'candidate',candidate);
  failure:='sha256:'||encode(sha256(convert_to(attempt::text,'UTF8')),'hex');
  attempt:=attempt||jsonb_build_object('worker_run_id',oldrun,'state','PROVIDER_UNVERIFIED','receipt_sha256',failure);
  INSERT INTO reality_internal.owner_internal_maintenance_jobs_v1 VALUES(m,o,s,s,orig,src,false,false,
   'FAILED_PENDING_TRIAGE',attempt,jsonb_build_array(attempt),'[]');
  evidence:=jsonb_build_object('schema','reality-signed-maintenance-builder-failure-v1','maintenance_id',m,
   'failure_reason','SIGNED_MAINTENANCE_MODEL_SIGNED_SOURCE_BROKER_UNVERIFIED',
   'attempt_id',fid(base+9)::text,'failure_receipt_sha256',failure,'source_ref',src,'investigation_only',true,
   'original_job_completed',false,'installation_authorized',false,'production_changed',false);
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,incident_id,evidence_sha256,kind,evidence_key,source_evidence)
   VALUES(o,s,incident,'sha256:'||encode(sha256(convert_to(evidence::text,'UTF8')),'hex'),
    'SIGNED_MAINTENANCE_BUILDER_FAILED',incident::text,evidence);
  IF NOT coalesce(reality_internal.read_saved_signed_builder_failure_for_triage_v1(s,incident,failure) @>
   jsonb_build_object('original_work_id',orig,'failed_worker_run_id',oldrun,'source_read_authorized',false,'replay_authorized',false),false)
   OR reality_internal.read_saved_signed_builder_failure_for_triage_v1(s,incident,h('f')) IS NOT NULL
   OR reality_internal.stage_saved_signed_builder_triage_wake_v1(oldclaim,s,incident,failure) IS NOT NULL
   THEN RAISE EXCEPTION 'SAVED_TRIAGE_FAILED_TO_REJECT_WRONG_RECEIPT_OR_OLD_RELEASE case %',n;END IF;
  -- Read the current exact saved failure, stage the preparation once,
  -- and verify the controller receives the authenticated evidence only.
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET proposal_fingerprint=h('d'),
   runtime_scope=runtime_scope||'{"target_environment":"CANONICAL_BENCHMARK_PREVIEW"}'
   WHERE claim_id=oldclaim;
  prep_grant:=jsonb_build_object('grant_id',fid(base+16),'state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
   'owner_id',o,'shift_id',s,'plan_fingerprint',h('a'),'source_ref',src,'original_work_id',orig,'expires_at','infinity',
   'consent_request_id',fid(base+8),'consent_proposal_fingerprint',h('d'),'production_permitted',false,
   'installation_permitted',false,'business_execution_permitted',false,'source_scope_sha256',
   'sha256:'||encode(sha256(convert_to(jsonb_build_array(jsonb_build_object('source_ref',src))::text,'UTF8')),'hex'));
  prep_grant:=prep_grant||jsonb_build_object('grant_receipt_sha256','sha256:'||encode(sha256(convert_to(prep_grant::text,'UTF8')),'hex'));
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET
   benchmark_activation_delegation_history=jsonb_build_array(prep_grant),source_scope=jsonb_build_array(jsonb_build_object('source_ref',src))
   WHERE shift_id=s AND owner_id=o;
  demand:=route||jsonb_build_object('status','CURRENT_SAVED_BUILDER_TRIAGE_RELEASE_EVIDENCE_VERIFIED','builder_failure_triage_v1',true,
   'owner_id',o,'shift_id',s,'failed_worker_release_sha',repeat('a',40),
   'builder_failure_authority_sha256',prep_grant->>'grant_receipt_sha256','builder_failure_receipt_sha256',failure,
   'diagnostic_incident_id',incident,'diagnostic_evidence_sha256',h('9'),
   'read_only',true,'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,'original_job_completed',false);
  INSERT INTO public.fixture_saved_preparation_input VALUES(s,demand);
  IF reality_internal.read_benchmark_diagnostic_review_preparation_v1(fid(base+8))->>'preparation_kind' IS DISTINCT FROM 'SIGNED_BUILDER_FAILURE_TRIAGE'
   THEN RAISE EXCEPTION 'WATCHDOG_SAVED_FAILURE_PREPARATION_NOT_READY case %',n;END IF;
  req:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(base+8));
  IF req IS NULL OR reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(base+8)) IS NOT NULL
   THEN RAISE EXCEPTION 'WATCHDOG_SAVED_FAILURE_PREPARATION_NOT_SINGLE_USE case %',n;END IF;
  SELECT body INTO wire FROM public.fixture_network_calls
   WHERE body->>'request_id'=fid(base+8)::text AND body->>'intent'='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR';
  PERFORM set_config('role','service_role',true);
  auth:=public.reality_authenticate_benchmark_release_transport_v1(fid(base+8),h('d'),wire->>'intent',
   (wire->>'issued_at')::bigint,wire->>'signature',repeat('b',40),'dpl_newfixture');
  IF NOT coalesce(auth @> jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED',
   'preparation_kind','SIGNED_BUILDER_FAILURE_TRIAGE','builder_failure_receipt_sha256',failure,
   'diagnostic_incident_id',incident,'preparation_only',true,'execution_authorized',false),false)
   OR public.reality_authenticate_benchmark_release_transport_v1(fid(base+8),h('d'),wire->>'intent',
    (wire->>'issued_at')::bigint,wire->>'signature',repeat('b',40),'dpl_newfixture')->>'status'
    IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
   THEN RAISE EXCEPTION 'WATCHDOG_SIGNED_SAVED_FAILURE_TRANSPORT_UNVERIFIED case %',n;END IF;
  PERFORM set_config('role','none',true);

  -- The clock advances but no verified response is not proof of no effect.
  UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_set(
   activation_dispatch,'{saved_builder_triage_preparation}',
   activation_dispatch->'saved_builder_triage_preparation'||jsonb_build_object(
    'issued_at',extract(epoch FROM clock_timestamp()-interval '4 minutes')::bigint,
    'queued_at',clock_timestamp()-interval '4 minutes','authenticated_at',clock_timestamp()-interval '4 minutes'+interval '1 second'))
   WHERE claim_id=oldclaim;
  IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(base+8)) IS NOT NULL
   THEN RAISE EXCEPTION 'UNCERTAIN_SAVED_FAILURE_PREPARATION_REPLAYED case %',n;END IF;
  INSERT INTO net._http_response(id,status_code,timed_out,error_msg,created,content)
   VALUES(req,409,false,NULL,clock_timestamp()-interval '4 minutes'+interval '2 seconds','{"status":"UNRELATED_RESULT"}');
  IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(base+8)) IS NOT NULL
   THEN RAISE EXCEPTION 'UNRELATED_SAVED_FAILURE_PREPARATION_REPLAYED case %',n;END IF;
  UPDATE net._http_response SET content='{"status":"GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED","qualification_status":"EXISTING_GOVERNED_BROKER_READBACK_BLOCKED","release_switch_attempted":false,"owner_approval_granted_by_controller":false,"original_job_completed":false,"production_changed":false,"new_shift_started":false}' WHERE id=req;
  fresh_req:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(base+8));
  IF fresh_req IS NULL THEN RAISE EXCEPTION 'FRESH_PREPARATION_NOT_QUEUED case %',n;END IF;
  IF reality_internal.notify_benchmark_diagnostic_review_preparation_v1(fid(base+8)) IS NOT NULL
   THEN RAISE EXCEPTION 'MORE_THAN_ONE_FRESH_PREPARATION case %',n;END IF;
  IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 z
    WHERE z.claim_id=oldclaim AND z.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,return_observation,status}'=
     'EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH'
    AND z.activation_dispatch#>>'{saved_builder_triage_preparation_history,0,network_request_id}'=req::text)
   THEN RAISE EXCEPTION 'SAVED_FAILURE_PREPARATION_NOT_REQUALIFIED_EXACTLY_ONCE case %',n;END IF;
  SELECT body INTO wire FROM public.fixture_network_calls
   WHERE body->>'request_id'=fid(base+8)::text AND body->>'intent'='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR'
   ORDER BY ctid DESC LIMIT 1;
  PERFORM set_config('role','service_role',true);
  IF public.reality_authenticate_benchmark_release_transport_v1(fid(base+8),h('d'),wire->>'intent',
   (wire->>'issued_at')::bigint,wire->>'signature',repeat('b',40),'dpl_newfixture')->>'status'
    IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
   THEN RAISE EXCEPTION 'REJECTED_SAVED_FAILURE_PREVIEW_REAUTHORIZED case %',n;END IF;
  auth:=public.reality_authenticate_benchmark_release_transport_v1(fid(base+8),h('d'),wire->>'intent',
   (wire->>'issued_at')::bigint,wire->>'signature',repeat('d',40),'dpl_freshfixture');
  IF NOT coalesce(auth @> jsonb_build_object('status','EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED',
   'preparation_kind','SIGNED_BUILDER_FAILURE_TRIAGE','builder_failure_receipt_sha256',failure,
   'preparation_only',true,'execution_authorized',false),false)
   THEN RAISE EXCEPTION 'FRESH_SAVED_FAILURE_PREPARATION_TRANSPORT_UNVERIFIED case %',n;END IF;
  PERFORM set_config('role','none',true);
  -- Restore the exact historical grant for the separate stage/claim fixture.
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET
   benchmark_activation_delegation_history=jsonb_build_array(jsonb_build_object('state','ACTIVE','expires_at','infinity','grant_receipt_sha256',grant_digest))
   WHERE shift_id=s AND owner_id=o;
  INSERT INTO reality_internal.governed_worker_release_approvals_v1(
   request_id,owner_id,shift_id,state,claim_id,capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,
   independent_ci_run_id,independent_isolation_proof_sha256,provider_alias_observed_at,provider_alias_observed_deployment_id,claimed_at)
   VALUES(fid(base+10),o,s,'CLAIMED_ONCE',newclaim,'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
    route||jsonb_build_object('builder_failure_triage_v1',true,'builder_failure_incident_id',incident,
      'builder_failure_receipt_sha256',failure,'target_deployment_id','dpl_newfixture'),
    repeat('b',40),'fix/fixture',alias,123,h('a'),now()+interval '1 hour'+n*interval '1 second','dpl_newfixture',now());
  event_a:=reality_internal.stage_watchdog_saved_builder_triage_v1();
  event_b:=reality_internal.stage_watchdog_saved_builder_triage_v1();
  IF event_a IS NULL OR event_a IS DISTINCT FROM event_b OR NOT EXISTS(SELECT 1
    FROM reality_internal.final_loop_resume_events_v1 WHERE event_id=event_a AND original_work_id=orig AND shift_id=s
    AND source_receipt_sha256=failure AND release_continuation_claim_id=newclaim AND governed_wake_request_id IS NULL)
   THEN RAISE EXCEPTION 'SAVED_TRIAGE_DID_NOT_STAGE_ONE_EXACT_EVENT case %',n;END IF;

  signedrun:=fid(base+11);lease:=fid(base+12);nonce:=fid(base+13);
  UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_request_id=9000+n,
    governed_wake_nonce=nonce,governed_wake_queued_at=clock_timestamp() WHERE event_id=event_a;
  INSERT INTO reality_internal.governed_preview_shift_worker_leases_v1(worker_key,lease_expires_at,claim_id,claimed_at)
   VALUES('preview-governed-employee-shift-worker',clock_timestamp()+interval '2 minutes',lease,clock_timestamp()-interval '2 seconds');
  INSERT INTO reality_internal.signed_worker_actual_runs_v1(run_id,status,started_at)
   VALUES(signedrun,'STARTED',clock_timestamp());
  ALTER TABLE reality_internal.governed_signed_worker_release_wakes_v1 ADD COLUMN IF NOT EXISTS worker_lease_id uuid;
  PERFORM set_config('role','service_role',true);
  IF reality_internal.claim_saved_signed_builder_triage_wake_v1(o,s,event_a,fid(base+14),repeat('b',40),signedrun,lease,h('a')) IS NOT NULL
   THEN RAISE EXCEPTION 'WRONG_TRIAGE_NONCE_ACCEPTED case %',n;END IF;
  inquiry:=reality_internal.claim_saved_signed_builder_triage_wake_v1(o,s,event_a,nonce,repeat('b',40),signedrun,lease,h('a'));
  IF NOT coalesce(inquiry @> jsonb_build_object('event_id',event_a,'failed_worker_run_id',oldrun,'triage_worker_run_id',signedrun,
    'failure_receipt_sha256',failure,'source_read_authorized',false,'replay_authorized',false),false)
   OR reality_internal.claim_saved_signed_builder_triage_wake_v1(o,s,event_a,nonce,repeat('b',40),signedrun,lease,h('a')) IS NOT NULL
   OR public.reality_read_signed_builder_source_triage_scope_v1(event_a,signedrun,failure) IS NOT NULL
   THEN RAISE EXCEPTION 'TRIAGE_CLAIM_NOT_SINGLE_USE_OR_UNWITNESSED_SOURCE_SCOPE case %',n;END IF;
  PERFORM set_config('role','none',true);
  INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(
   worker_run_id,owner_id,shift_id,release_claim_id,running_release_sha,running_release_ref,operating_lane,
   registered_capabilities,release_receipt_sha256,worker_lease_id)
  VALUES(signedrun,o,s,newclaim,repeat('b',40),'fix/fixture','NORMAL_SIGNED_SHIFT',
   ARRAY['TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY'],h('a'),lease);
  PERFORM set_config('role','service_role',true);
  permit:=public.reality_read_signed_builder_source_triage_scope_v1(event_a,signedrun,failure);
  IF NOT coalesce(permit @> '{"status":"SIGNED_EXACT_BUILDER_SOURCE_TRIAGE_SCOPE_VERIFIED","source_read_authorized":true,"execution_authorized":false,"replay_authorized":false}'::jsonb,false)
   THEN RAISE EXCEPTION 'SIGNED_TRIAGE_SOURCE_SCOPE_UNVERIFIED case %',n;END IF;
  -- Stub provider bytes only. Exercise the production receipt writer and
  -- independent evidence boundaries; this isn't a live GitHub read.
  incoming:=jsonb_build_object('event_id',event_a,'worker_run_id',signedrun,'shift_id',s,'maintenance_id',m,
   'failure_receipt_sha256',failure,'pinned_release_sha',repeat('a',40),'source_tree_sha',repeat('b',40),
   'worker_source_blob_sha',repeat('c',40),'source_bytes',280390,'observed_at',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'source_read_only',true,'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,
   'production_changed',false,'original_job_completed',false);
  IF public.reality_record_signed_builder_source_triage_v1(event_a,signedrun,incoming||'{"replay_authorized":true}') IS NOT NULL
   THEN RAISE EXCEPTION 'TRIAGE_RECEIPT_ACCEPTED_REPLAY_AUTHORITY case %',n;END IF;
  written:=public.reality_record_signed_builder_source_triage_v1(event_a,signedrun,incoming);
  IF NOT coalesce(written @> '{"status":"SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED","reentry_authorized":false}'::jsonb,false)
   OR public.reality_record_signed_builder_source_triage_v1(event_a,signedrun,incoming) IS NOT NULL
   OR NOT EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i WHERE i.incident_id=incident
    AND i.investigation_receipt_sha256=written->>'receipt_sha256' AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF')
   THEN RAISE EXCEPTION 'TRIAGE_RECEIPT_MISSING_OR_DUPLICATED case %',n;END IF;
  PERFORM set_config('role','none',true);
  IF reality_internal.stage_watchdog_saved_builder_triage_v1() IS NOT NULL
   OR (SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 WHERE original_work_id=orig AND source_receipt_sha256=failure)<>1
   OR (SELECT build_attempt_receipts FROM reality_internal.owner_internal_maintenance_jobs_v1 WHERE incident_id=m)<>jsonb_build_array(attempt)
   THEN RAISE EXCEPTION 'SAVED_TRIAGE_REPLAY_OR_ATTEMPT_LEDGER_MUTATION case %',n;END IF;
  UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET released_at=clock_timestamp() WHERE claim_id=lease;
  DELETE FROM reality_internal.governed_worker_release_approvals_v1 WHERE claim_id IN(oldclaim,newclaim);
 END LOOP;
END $triage_fixture$;
ROLLBACK;
`;

const timeoutObservationChecks=`
BEGIN;
INSERT INTO vault.decrypted_secrets VALUES('reality_final_loop_release_preparation_preview_host_v1','reality-git-fix-observe-maloney2323-5310s-projects.vercel.app');
DO $timeout_fixture$
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); req uuid:=gen_random_uuid(); incident uuid:=gen_random_uuid();
 orig text:='work:'||repeat('e',32); source text:='https://github.com/fixture/reality/pull/777'; fp text:='sha256:'||repeat('f',64);
 body jsonb; ev jsonb; q jsonb; sent jsonb; accepted jsonb; marker jsonb; response text; recorded timestamptz:=clock_timestamp()-interval '4 minutes';
 recovery_root uuid:=gen_random_uuid(); recovery_head text:='sha256:'||repeat('4',64); direction jsonb;
 old_id bigint:=98761; preview_id text:='dpl_observationfixture'; before_count int; obs jsonb; bad jsonb; verdict jsonb; halt jsonb; demand jsonb;
BEGIN
 INSERT INTO reality_internal.governed_employee_shifts_v1(shift_id,owner_id,authorized_at,planned_start_at,planned_end_at) VALUES(s,o,recorded,recorded,'infinity');
 body:='{"status":"GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED","provider_failure":{"provider":"SUPABASE","operation":"reality_prepare_governed_signed_worker_release_v1","classification":"TIMEOUT","automatic_replay_permitted":false,"effect_reconciliation_required":true},"owner_approval_granted_by_controller":false,"production_changed":false,"new_shift_started":false,"original_job_completed":false}';
 response:=body::text;
 ev:=jsonb_build_object('request_id',req,'proposal_fingerprint',fp,'original_work_id',orig,'source_ref',source,'observed_at',recorded,
  'owner_id',o,'shift_id',s,'network_request_id',old_id,
  'response_sha256','sha256:'||encode(sha256(convert_to(response,'UTF8')),'hex'));
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,incident_id,evidence_sha256,kind,evidence_key,source_evidence)
  VALUES(o,s,incident,'sha256:'||encode(sha256(convert_to(ev::text,'UTF8')),'hex'),'ELIGIBLE_WORK_NO_DISPATCH','timeout-case',ev);
 ev:=ev||jsonb_build_object('evidence_sha256','sha256:'||encode(sha256(convert_to(ev::text,'UTF8')),'hex'));
 q:=jsonb_build_object('incident_id',incident,'source_evidence_sha256',ev->>'evidence_sha256',
  'status','QUALIFIED_INDEPENDENT_CONTROL_PLANE_INVESTIGATION','next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
  'provider_effect_verified',false,'replay_authorized',false,'execution_authorized',false);
 q:=q||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(q::text,'UTF8')),'hex'),'qualified_at',recorded);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,
  capability_key,runtime_scope,release_sha,release_ref,scheduled_alias,proposal_fingerprint,activation_dispatch)
 VALUES(req,o,s,'PREPARED',clock_timestamp()+interval '10 minutes','REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  jsonb_build_object('target_environment','CANONICAL_BENCHMARK_PREVIEW','runtime_database_project_ref','hvkfreoagbrphwghjajw',
   'diagnostic_only',true,'production_changed',false,'original_work_id',orig,'source_ref',source,'target_deployment_id',preview_id,
   'continuity_root_id',recovery_root,'continuity_head_sha256',recovery_head,'continuity_revision',1),
  repeat('b',40),'fix/fixture','reality-signed-worker-fixture.vercel.app',fp,
  jsonb_build_object('state','QUEUED','issued_at',extract(epoch FROM recorded)::bigint,'network_request_id',old_id,
   'authenticated_at',recorded,'request_id',req,'proposal_fingerprint',fp,'release_sha',repeat('b',40),
   'target_commit',repeat('b',40),'target_deployment',preview_id,'recovery_qualification',q,'return_observation',ev));
 SELECT count(*) INTO before_count FROM public.fixture_network_calls;
 INSERT INTO net._http_response VALUES(old_id,503,false,NULL,recorded,'{"status":"UNRELATED_503"}');
 IF reality_internal.observe_benchmark_activation_timeout_effect_v1()<>0 THEN RAISE EXCEPTION 'UNBOUND_TIMEOUT_DISPATCHED';END IF;
 UPDATE net._http_response SET content=response WHERE id=old_id;
 IF reality_internal.observe_benchmark_activation_timeout_effect_v1()<>1 THEN RAISE EXCEPTION 'QUALIFIED_TIMEOUT_NOT_DISPATCHED';END IF;
 IF reality_internal.observe_benchmark_activation_timeout_effect_v1()<>0 OR
    (SELECT count(*) FROM public.fixture_network_calls)<>before_count+1 THEN RAISE EXCEPTION 'TIMEOUT_OBSERVATION_DUPLICATE';END IF;
 SELECT c.body INTO sent FROM public.fixture_network_calls c WHERE c.body->>'request_id'=req::text;
 IF sent->>'intent' IS DISTINCT FROM 'OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT' THEN RAISE EXCEPTION 'TIMEOUT_REPLAYED_ACTIVATION';END IF;
 PERFORM set_config('role','service_role',true);
 IF public.reality_authenticate_benchmark_release_transport_v1(req,fp,sent->>'intent',(sent->>'issued_at')::bigint,
     repeat('0',64),repeat('c',40),preview_id)->>'status' IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
 THEN RAISE EXCEPTION 'INVALID_OBSERVATION_SIGNATURE_ACCEPTED';END IF;
 accepted:=public.reality_authenticate_benchmark_release_transport_v1(req,fp,sent->>'intent',(sent->>'issued_at')::bigint,sent->>'signature',repeat('c',40),preview_id);
 IF NOT coalesce(accepted @> '{"status":"EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED","read_only":true,"execution_authorized":false,"production_changed":false}',false)
  OR public.reality_authenticate_benchmark_release_transport_v1(req,fp,sent->>'intent',(sent->>'issued_at')::bigint,sent->>'signature',repeat('c',40),preview_id)->>'status' IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED'
 THEN RAISE EXCEPTION 'TIMEOUT_OBSERVATION_AUTH_NOT_ONE_USE';END IF;
 PERFORM set_config('role','none',true);
 SELECT a.activation_dispatch->'timeout_effect_observation' INTO marker FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=req;
 body:=jsonb_build_object('status','BENCHMARK_ACTIVATION_TIMEOUT_CURRENT_ALIAS_OBSERVED','request_id',req,'shift_id',s,
  'recovery_qualification_sha256',q->>'receipt_sha256','alias',accepted->>'scheduled_alias','deployment_id',preview_id,'release_sha',repeat('b',40),
  'historical_provider_effect_verified',false,'read_only',true,'release_switch_attempted',false,'production_changed',false);
 INSERT INTO net._http_response VALUES((marker->>'network_request_id')::bigint,200,false,NULL,(marker->>'queued_at')::timestamptz,body::text);
 IF reality_internal.observe_benchmark_activation_timeout_effect_v1()<>1 THEN RAISE EXCEPTION 'TIMEOUT_OBSERVATION_NOT_RECORDED';END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.request_id=req AND a.state='PREPARED' AND a.claim_id IS NULL AND a.provider_alias_observed_at IS NULL
   AND a.activation_dispatch->'return_observation'=ev
   AND a.activation_dispatch#>'{timeout_effect_observation,return_observation}' @>
   '{"status":"BENCHMARK_ACTIVATION_TIMEOUT_CURRENT_ALIAS_OBSERVED","historical_provider_effect_verified":false,"replay_authorized":false,"execution_authorized":false}'::jsonb)
 THEN RAISE EXCEPTION 'TIMEOUT_OBSERVATION_LOST_HISTORY_OR_ADVANCED_WITHOUT_PROOF';END IF;
 SELECT a.activation_dispatch#>'{timeout_effect_observation,return_observation}' INTO obs
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=req;
 -- A valid checksum on another request is not valid evidence for this request.
 bad:=(obs-'receipt_sha256')||jsonb_build_object('request_id',gen_random_uuid());
 bad:=bad||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(bad::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=
  jsonb_set(activation_dispatch,'{timeout_effect_observation,return_observation}',bad) WHERE request_id=req;
 IF reality_internal.verify_benchmark_activation_timeout_effect_v1()<>0 THEN RAISE EXCEPTION 'CROSS_REQUEST_VERDICT';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=
  jsonb_set(activation_dispatch,'{timeout_effect_observation,return_observation}',obs||'{"receipt_sha256":"invalid"}') WHERE request_id=req;
 IF reality_internal.verify_benchmark_activation_timeout_effect_v1()<>0 THEN RAISE EXCEPTION 'BAD_DIGEST_VERDICT';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=
  jsonb_set(activation_dispatch,'{timeout_effect_observation,return_observation}',obs) WHERE request_id=req;
 IF reality_internal.verify_benchmark_activation_timeout_effect_v1()<>1 THEN RAISE EXCEPTION 'EXACT_TIMEOUT_VERDICT_MISSING';END IF;
 SELECT a.activation_dispatch->'timeout_effect_verifier_receipt' INTO verdict
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=req AND a.state='PREPARED'
  AND a.claim_id IS NULL AND a.activation_dispatch->'return_observation'=ev
  AND a.activation_dispatch#>'{timeout_effect_observation,return_observation}'=obs;
 IF NOT coalesce(verdict @> jsonb_build_object('request_id',req,'owner_id',o,'shift_id',s,'incident_id',incident,
   'observation_receipt_sha256',obs->>'receipt_sha256','verdict','OUTCOME_UNKNOWN','next_governed_action','RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY',
   'historical_provider_effect_verified',false,'provider_nonexecution_verified',false,'replay_authorized',false,'execution_authorized',false),false)
   OR verdict->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((verdict-'receipt_sha256')::text,'UTF8')),'hex')
   OR reality_internal.verify_benchmark_activation_timeout_effect_v1()<>0
   OR (SELECT count(*) FROM public.fixture_network_calls)<>before_count+1
 THEN RAISE EXCEPTION 'TIMEOUT_VERDICT_OVERSTATED_OR_REPLAYED';END IF;
 IF reality_internal.verify_benchmark_pre_switch_timeout_v1()<>0 THEN RAISE EXCEPTION 'UNEXPIRED_TIMEOUT_FENCED';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=recorded+interval '30 seconds' WHERE request_id=req;
 -- The current alias and absent claim alone are never proof of the cutoff.
 UPDATE net._http_response SET content='{"status":"UNRELATED_503"}' WHERE id=old_id;
 IF reality_internal.verify_benchmark_pre_switch_timeout_v1()<>0 THEN RAISE EXCEPTION 'UNBOUND_TIMEOUT_VERDICT';END IF;
 UPDATE net._http_response SET content=response WHERE id=old_id;
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(owner_id,shift_id,running_release_sha,recorded_at)
 VALUES(o,s,repeat('b',40),recorded+interval '1 minute');
 IF reality_internal.verify_benchmark_pre_switch_timeout_v1()<>0 THEN RAISE EXCEPTION 'CONTRADICTED_TIMEOUT_VERDICT';END IF;
 DELETE FROM reality_internal.governed_signed_worker_release_wakes_v1 WHERE owner_id=o AND shift_id=s;
 IF reality_internal.verify_benchmark_pre_switch_timeout_v1()<>1 THEN RAISE EXCEPTION 'PRE_SWITCH_TIMEOUT_VERDICT_MISSING';END IF;
 SELECT a.activation_dispatch->'pre_switch_timeout_verdict' INTO halt
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=req AND a.state='PREPARED'
  AND a.claim_id IS NULL AND a.activation_dispatch->'return_observation'=ev
  AND a.activation_dispatch->'timeout_effect_verifier_receipt'=verdict;
 IF NOT coalesce(halt @> jsonb_build_object('request_id',req,'original_work_id',orig,'verdict','ABORTED_BEFORE_SWITCH',
   'prior_unknown_receipt_sha256',verdict->>'receipt_sha256','successor_requalification_required',true,
   'existing_obligation_budget_required',true,'successor_authorized',false,'replay_authorized',false,'execution_authorized',false),false)
   OR halt->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((halt-'receipt_sha256')::text,'UTF8')),'hex')
   OR reality_internal.verify_benchmark_pre_switch_timeout_v1()<>0
   OR (SELECT count(*) FROM public.fixture_network_calls)<>before_count+1
 THEN RAISE EXCEPTION 'PRE_SWITCH_TIMEOUT_REPLAYED_OR_LOST_HISTORY';END IF;
 -- A copied receipt does not become qualification evidence for a different obligation.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=
  runtime_scope||jsonb_build_object('original_work_id','work:other') WHERE request_id=req;
 IF reality_internal.intake_verified_recovery_qualification_v1(s)<>0 THEN RAISE EXCEPTION 'CROSS_OBLIGATION_DEMAND';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=
  runtime_scope||jsonb_build_object('original_work_id',orig) WHERE request_id=req;
 -- The ordinary wake path consumes the proof exactly once and sends nothing.
 PERFORM reality_internal.notify_qualified_benchmark_recovery_v1();
 SELECT activation_dispatch->'fresh_recovery_qualification_demand' INTO demand
 FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=req AND claim_id IS NULL AND state='PREPARED'
  AND activation_dispatch->'pre_switch_timeout_verdict'=halt;
 IF NOT coalesce(demand @> jsonb_build_object('status','PENDING_FRESH_QUALIFICATION','original_work_id',orig,
  'basis_receipt_sha256',halt->>'receipt_sha256','current_authority_check_required',true,
  'existing_obligation_budget_required',true,'successor_authorized',false,'execution_authorized',false,
  'replay_authorized',false,'material_unknown_effect_reconciliation_required',true),false)
  OR reality_internal.intake_verified_recovery_qualification_v1(s)<>0
  OR (SELECT count(*) FROM public.fixture_network_calls)<>before_count+1
 THEN RAISE EXCEPTION 'DEMAND_NOT_DURABLE_OR_ADVANCED_UNDER_OLD_AUTHORITY';END IF;
 IF reality_internal.read_fresh_recovery_preparation_gate_v1(req)->>'status'
   IS DISTINCT FROM 'EXACT_CURRENT_DIAGNOSTIC_AUTHORITY_NOT_VERIFIED'
 THEN RAISE EXCEPTION 'MISSING_AUTHORITY_NOT_BLOCKED';END IF;
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(owner_id,shift_id,running_release_sha,recorded_at)
 VALUES(o,s,repeat('b',40),clock_timestamp());
 PERFORM reality_internal.notify_qualified_benchmark_recovery_v1();
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 r
  WHERE r.request_id=req AND r.activation_dispatch->'fresh_recovery_qualification_demand'=demand
  AND r.activation_dispatch#>>'{fresh_recovery_preparation_gate,status}'='RECONCILE_CONTRADICTORY_PRIOR_OUTCOME')
 THEN RAISE EXCEPTION 'LATE_WAKE_CONTRADICTION_NOT_SURFACED';END IF;
 DELETE FROM reality_internal.governed_signed_worker_release_wakes_v1 WHERE owner_id=o AND shift_id=s;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(request_id,owner_id,shift_id,state,expires_at,
  runtime_scope,scheduled_alias) VALUES(gen_random_uuid(),o,s,'PREPARED',clock_timestamp()+interval '5 minutes',
  jsonb_build_object('original_work_id',orig,'source_ref',source),'reality-signed-worker-fixture.vercel.app');
 IF reality_internal.read_fresh_recovery_preparation_gate_v1(req)->>'status'
   IS DISTINCT FROM 'FOLLOW_EXISTING_SUCCESSOR_NO_DUPLICATE'
  OR (SELECT count(*) FROM public.fixture_network_calls)<>before_count+1
 THEN RAISE EXCEPTION 'DISTINCT_ACTIVE_SUCCESSOR_NOT_FOLLOWED';END IF;
 direction:=public.reality_read_fresh_recovery_release_direction_v1(o,s,orig,source,recovery_root,recovery_head,1);
 IF NOT coalesce(direction @> jsonb_build_object('status','RECONCILE_CONTRADICTORY_PRIOR_OUTCOME','owner_id',o,
  'original_work_id',orig,'qualification_demand_sha256',demand->>'receipt_sha256','preparation_authorized',false),false)
  OR public.reality_read_fresh_recovery_release_direction_v1(o,s,orig,source,recovery_root,recovery_head,2)->>'status'
      IS DISTINCT FROM 'NO_EXACT_FRESH_RECOVERY_DIRECTION'
  OR public.reality_read_fresh_recovery_release_direction_v1(gen_random_uuid(),s,orig,source,recovery_root,recovery_head,1)->>'status'
      IS DISTINCT FROM 'NO_EXACT_FRESH_RECOVERY_DIRECTION'
  OR NOT has_function_privilege('service_role','public.reality_read_fresh_recovery_release_direction_v1(uuid,uuid,text,text,uuid,text,bigint)','EXECUTE')
  OR has_function_privilege('anon','public.reality_read_fresh_recovery_release_direction_v1(uuid,uuid,text,text,uuid,text,bigint)','EXECUTE')
 THEN RAISE EXCEPTION 'CURRENT_EXACT_RECOVERY_DIRECTION_NOT_SCOPED';END IF;
 -- Inventory-transfer fixtures: an expired attempt is not by itself evidence of no posting.
 IF reality_internal.recovery_qualification_next_action_v1(true,'UNKNOWN')
      IS DISTINCT FROM 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY'
  OR reality_internal.recovery_qualification_next_action_v1(false,'NOT_REACHED')
      IS DISTINCT FROM 'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY'
  OR reality_internal.recovery_qualification_next_action_v1(true,'NOT_REACHED')
      IS DISTINCT FROM 'REQUALIFY_DISTINCT_PREPARATION_ON_EXISTING_OBLIGATION'
 THEN RAISE EXCEPTION 'INVENTORY_POSTING_BOUNDARY_ROUTED_INCORRECTLY';END IF;
END $timeout_fixture$;
ROLLBACK;
`;

const obligationReservationChecks=`
BEGIN;
DO $obligation_fixture$
DECLARE o uuid:=gen_random_uuid(); o2 uuid:=gen_random_uuid(); s uuid:=gen_random_uuid();
 blocked uuid:=gen_random_uuid(); successor uuid:=gen_random_uuid(); i uuid:=gen_random_uuid();
 scope jsonb:=jsonb_build_object('builder_failure_triage_v1',true,'original_work_id','work:warehouse-transfer',
  'builder_failure_incident_id',i); verdict jsonb;
BEGIN
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (request_id,owner_id,shift_id,state,release_sha,runtime_scope,expires_at)
 VALUES(blocked,o,s,'PREPARED',repeat('1',40),scope,clock_timestamp()-interval '5 minutes');
 -- Expiry or a lost response alone cannot let another candidate overtake.
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (request_id,owner_id,shift_id,state,release_sha,runtime_scope)
 VALUES(successor,o,s,'PREPARED',repeat('2',40),scope) ON CONFLICT DO NOTHING;
 IF FOUND THEN RAISE EXCEPTION 'COMPETING_BUILD_BYPASSED_OBLIGATION_SLOT';END IF;
 verdict:=jsonb_build_object('schema','reality-benchmark-pre-switch-timeout-verdict-v1',
  'verdict','ABORTED_BEFORE_SWITCH','old_attempt_actionability','EXPIRED_AND_UNCLAIMED','historical_switch_effect','NOT_REACHED',
  'request_id',blocked,'owner_id',o,'shift_id',s,'original_work_id','work:warehouse-transfer',
  'successor_authorized',false,'replay_authorized',false);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_build_object(
  'pre_switch_timeout_verdict',verdict||'{"receipt_sha256":"sha256:forged"}') WHERE request_id=blocked;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (request_id,owner_id,shift_id,state,release_sha,runtime_scope)
 VALUES(successor,o,s,'PREPARED',repeat('2',40),scope) ON CONFLICT DO NOTHING;
 IF FOUND THEN RAISE EXCEPTION 'UNVERIFIED_VERDICT_RELEASED_SLOT';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=jsonb_build_object(
  'pre_switch_timeout_verdict',verdict||jsonb_build_object('receipt_sha256','sha256:'||
  encode(sha256(convert_to(verdict::text,'UTF8')),'hex'))) WHERE request_id=blocked;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (request_id,owner_id,shift_id,state,release_sha,runtime_scope)
 VALUES(successor,o,s,'PREPARED',repeat('2',40),scope);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (request_id,owner_id,shift_id,state,release_sha,runtime_scope)
 VALUES(gen_random_uuid(),o,gen_random_uuid(),'PREPARED',repeat('3',40),scope) ON CONFLICT DO NOTHING;
 IF FOUND THEN RAISE EXCEPTION 'CROSS_SHIFT_DUPLICATE_RESERVATION';END IF;
 -- The same connector-facing identity for another business is independent.
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (request_id,owner_id,shift_id,state,release_sha,runtime_scope)
 VALUES(gen_random_uuid(),o2,s,'PREPARED',repeat('3',40),scope);
 -- A consumed slot cannot be reset by changing build or expiring it.
 UPDATE reality_internal.governed_worker_release_approvals_v1
  SET state='CLAIMED_ONCE',claim_id=gen_random_uuid(),expires_at=clock_timestamp()-interval '5 minutes'
  WHERE request_id=successor;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
  (request_id,owner_id,shift_id,state,release_sha,runtime_scope)
 VALUES(gen_random_uuid(),o,s,'PREPARED',repeat('4',40),scope) ON CONFLICT DO NOTHING;
 IF FOUND THEN RAISE EXCEPTION 'CONSUMED_RESERVATION_REOPENED';END IF;
END $obligation_fixture$;
ROLLBACK;
`;

const successorPreparationMigration=readFileSync(new URL('../sql/reality-benchmark-exact-successor-release-preparation-v1.sql',import.meta.url),'utf8');
const successorPreparationReader=successorPreparationMigration.match(
 /CREATE OR REPLACE FUNCTION reality_internal\.read_benchmark_diagnostic_review_preparation_v1\(p_request_id uuid\)[\s\S]+?END \$function\$\s*;/)?.[0];
assert.ok(successorPreparationReader,'exact successor preparation reader missing');
const chatPreparationAuthorityChecks=`
BEGIN;
CREATE FUNCTION public.reality_read_current_saved_builder_triage_release_evidence_v1(uuid) RETURNS jsonb LANGUAGE sql AS $fixture_read$ SELECT current_setting('reality.fixture_chat_triage',true)::jsonb $fixture_read$;
INSERT INTO vault.decrypted_secrets VALUES('reality_final_loop_release_preparation_preview_host_v1','reality-git-exact-chat-maloney2323-5310s-projects.vercel.app');
DO $chat_authority_fixture$
DECLARE o uuid:=fid(1); s uuid:=gen_random_uuid(); prior uuid:=gen_random_uuid(); expired uuid:=gen_random_uuid();
 i uuid:=gen_random_uuid(); src text:='inventory://fixture/transfer'; orig text:='work:fixture-transfer'; alias_name text:='reality-signed-fixture.vercel.app';
 sc jsonb; src_scope jsonb; grant_record jsonb; evidence jsonb; d jsonb; hist jsonb; marker jsonb; readback jsonb; result jsonb; before_count integer; verdict jsonb; demand jsonb; binding jsonb; outbound jsonb; signed_return jsonb; send_one bigint; send_two bigint;
BEGIN
 SELECT count(*) INTO before_count FROM public.fixture_network_calls;
 sc:=jsonb_build_object('source_ref',src,'original_work_id',orig,'plan_fingerprint',h('a'),
 'builder_failure_triage_v1',true,'builder_failure_incident_id',i,'builder_failure_receipt_sha256',h('4'),
 'diagnostic_only',true,'target_environment','CANONICAL_BENCHMARK_PREVIEW','production_changed',false,'target_deployment_id','dpl_oldprep123','continuity_head_sha256',h('c'),'continuity_revision',1);
 src_scope:=jsonb_build_array(jsonb_build_object('source_ref',src));
 grant_record:=jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
 'owner_id',o,'shift_id',s,'plan_fingerprint',h('a'),'source_ref',src,'original_work_id',orig,'expires_at','infinity',
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false,
 'consent_request_id',prior,'consent_proposal_fingerprint',h('5'),'source_scope_sha256','sha256:'||encode(sha256(convert_to(src_scope::text,'UTF8')),'hex'));
 grant_record:=grant_record||jsonb_build_object('grant_receipt_sha256','sha256:'||encode(sha256(convert_to(grant_record::text,'UTF8')),'hex'));
 INSERT INTO reality_internal.governed_employee_shifts_v1 VALUES(s,o,h('a'),null,now(),now()-interval '1 hour','infinity');
 INSERT INTO reality_internal.governed_employee_completion_warrants_v1 VALUES(s,o,'ACTIVE','UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',h('a'),src_scope,jsonb_build_array(grant_record));
 evidence:=jsonb_build_object('status','EXACT_SAVED_BUILDER_PREPARATION_REJECTED_BEFORE_RELEASE_SWITCH','prior_request_id',prior,
  'failure_receipt_sha256',h('4'),'old_request_replay_permitted',false,'execution_authorized',false,'production_changed',false);
 hist:=jsonb_build_array(jsonb_build_object('return_observation',evidence||jsonb_build_object('receipt_sha256','sha256:'||
  encode(sha256(convert_to(evidence::text,'UTF8')),'hex'))));
 marker:=jsonb_build_object('state','QUEUED','preparation_kind','SIGNED_BUILDER_FAILURE_TRIAGE','target_commit',repeat('b',40),
  'target_deployment','dpl_oldprep123','builder_failure_receipt_sha256',h('4'),'diagnostic_incident_id',i,
  'execution_authorized',false,'production_changed',false,'queued_at',now()-interval '2 hours','authenticated_at',now()-interval '2 hours',
  'issued_at',extract(epoch from now()-interval '2 hours')::bigint,'network_request_id',999981);
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 (request_id,owner_id,shift_id,state,claim_id,scheduled_alias,release_sha,release_ref,prepared_at,runtime_scope,activation_dispatch)
 VALUES(prior,o,s,'CLAIMED_ONCE',gen_random_uuid(),alias_name,repeat('a',40),'fix/fixture',now()-interval '3 hours',
  sc-'builder_failure_triage_v1'-'builder_failure_incident_id'-'builder_failure_receipt_sha256',jsonb_build_object('saved_builder_triage_preparation',marker,'saved_builder_triage_preparation_history',hist));
 verdict:=jsonb_build_object('verdict','ABORTED_BEFORE_SWITCH','request_id',expired,'original_work_id',orig,'historical_switch_effect','NOT_REACHED','replay_authorized',false);
 verdict:=verdict||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(verdict::text,'UTF8')),'hex'));
 d:=jsonb_build_object('schema','reality-recovery-qualification-demand-v1','status','PENDING_FRESH_QUALIFICATION',
 'owner_id',o,'shift_id',s,'prior_request_id',expired,'original_work_id',orig,'source_ref',src,
 'qualification_only',true,'successor_authorized',false,'execution_authorized',false,'installation_authorized',false,'replay_authorized',false,
 'basis_receipt_sha256',verdict->>'receipt_sha256');
 d:=d||jsonb_build_object('receipt_sha256','sha256:'||encode(sha256(convert_to(d::text,'UTF8')),'hex'));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 (request_id,owner_id,shift_id,state,scheduled_alias,release_sha,release_ref,previous_release_sha,previous_release_ref,prepared_at,expires_at,runtime_scope,activation_dispatch)
 VALUES(expired,o,s,'PREPARED',alias_name,repeat('b',40),'fix/fixture',repeat('a',40),'fix/fixture',now()-interval '1 hour',now()-interval '30 minutes',
  sc,jsonb_build_object('fresh_recovery_qualification_demand',d,'pre_switch_timeout_verdict',verdict));
 readback:=public.reality_chat_fresh_preparation_authority_v1(s);
 IF readback->>'status' IS DISTINCT FROM 'EXACT_RECOVERY_PREPARATION_AUTHORIZATION_REQUIRED'
  OR public.reality_chat_fresh_preparation_authority_v1(s,expired,h('0')) IS NOT NULL
  OR public.reality_chat_fresh_preparation_authority_v1(gen_random_uuid(),expired,d->>'receipt_sha256') IS NOT NULL
 THEN RAISE EXCEPTION 'APPROVAL_NOT_EXACT_OR_NOT_DISCOVERABLE';END IF;
 result:=public.reality_chat_fresh_preparation_authority_v1(s,expired,d->>'receipt_sha256');
 IF result->>'status' IS DISTINCT FROM 'EXACT_RECOVERY_PREPARATION_AUTHORIZATION_RECORDED'
  OR NOT coalesce(result @> '{"additional_preparations":1,"execution_authorized":false,"installation_authorized":false,"replay_authorized":false}',false)
  OR result IS DISTINCT FROM public.reality_chat_fresh_preparation_authority_v1(s,expired,d->>'receipt_sha256')
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 r WHERE r.request_id=expired AND r.claim_id IS NULL
   AND r.activation_dispatch#>>'{owner_fresh_preparation_authority,receipt_sha256}'=result->>'authorization_receipt_sha256')
  OR (SELECT count(*) FROM public.fixture_network_calls)<>before_count
 THEN RAISE EXCEPTION 'AUTHORITY_NOT_DURABLE_OR_EXCEEDS_PREPARATION';END IF;
 demand:=jsonb_build_object('original_work_id',orig,'source_ref',src,'diagnostic_incident_id',i,
  'builder_failure_receipt_sha256',h('4'),'grant_receipt_sha256',grant_record->>'grant_receipt_sha256',
  'continuity_head_sha256',h('c'),'continuity_revision',1);
 binding:=reality_internal.read_owner_fresh_preparation_binding_v1(prior,marker,demand);
 IF NOT coalesce(binding @> jsonb_build_object('expired_request_id',expired,'authority_receipt_sha256',result->>'authorization_receipt_sha256'),false)
  OR reality_internal.read_owner_fresh_preparation_binding_v1(prior,marker||'{"target_deployment":"dpl_wrong"}',demand) IS NOT NULL
  OR reality_internal.read_owner_fresh_preparation_binding_v1(prior,marker,demand||'{"continuity_revision":2}') IS NOT NULL
 THEN RAISE EXCEPTION 'PREPARATION_TRANSPORT_AUTHORITY_NOT_EXACT';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET
  capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE',proposal_fingerprint=h('5'),
  provider_alias_observed_at=now()-interval '3 hours',provider_alias_observed_deployment_id='dpl_fixtureanchor',
  runtime_scope=runtime_scope||jsonb_build_object('runtime_database_project_ref','hvkfreoagbrphwghjajw',
   'child_execution_enabled',false,'parent_delivery_enabled',false,'owner_id',o,'shift_id',s,'target_deployment_id','dpl_fixtureanchor')
  WHERE request_id=prior;
 PERFORM set_config('reality.fixture_chat_triage',(demand||jsonb_build_object(
   'status','CURRENT_SAVED_BUILDER_TRIAGE_RELEASE_EVIDENCE_VERIFIED','builder_failure_triage_v1',true,
   'owner_id',o,'shift_id',s,'plan_fingerprint',h('a'),'diagnostic_evidence_sha256',h('7'),
   'failed_worker_release_sha',repeat('a',40),'builder_failure_authority_sha256',grant_record->>'grant_receipt_sha256',
   'read_only',true,'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
   'original_job_completed',false,'production_changed',false))::text,true);
 demand:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(prior);
 IF demand->>'preparation_kind' IS DISTINCT FROM 'SIGNED_BUILDER_FAILURE_TRIAGE'
 THEN RAISE EXCEPTION 'FIXTURE_NOT_QUALIFIED_FOR_SAVED_BUILDER_PREPARATION: %',demand;END IF;
 IF reality_internal.read_owner_fresh_preparation_binding_v1(prior,marker,demand) IS NULL
 THEN RAISE EXCEPTION 'OWNER_BINDING_DID_NOT_SURVIVE_CURRENT_QUALIFICATION';END IF;
 send_one:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(prior);
 send_two:=reality_internal.notify_benchmark_diagnostic_review_preparation_v1(prior);
 IF send_one IS NULL OR send_two IS NOT NULL OR (SELECT count(*) FROM public.fixture_network_calls)<>before_count+1
 THEN RAISE EXCEPTION 'OWNER_GRANT_DID_NOT_QUEUE_EXACTLY_ONE_PREPARATION: first %, second %, count before %, after %',send_one,send_two,before_count,(SELECT count(*) FROM public.fixture_network_calls);END IF;
 SELECT body INTO outbound FROM public.fixture_network_calls WHERE body->>'request_id'=prior::text;
 PERFORM set_config('role','service_role',true);
 IF public.reality_authenticate_benchmark_release_transport_v1(prior,h('5'),outbound->>'intent',
  (outbound->>'issued_at')::bigint,outbound->>'signature',repeat('b',40),'dpl_oldprep123')->>'status'
   IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'OWNER_GRANT_ALLOWED_OLD_TARGET';END IF;
 signed_return:=public.reality_authenticate_benchmark_release_transport_v1(prior,h('5'),outbound->>'intent',
  (outbound->>'issued_at')::bigint,outbound->>'signature',repeat('c',40),'dpl_fresh123');
 IF NOT coalesce(signed_return @> '{"status":"EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED","preparation_only":true,"execution_authorized":false}',false)
 THEN RAISE EXCEPTION 'OWNER_GRANT_NOT_BOUND_TO_SIGNED_PREPARATION';END IF;
 IF public.reality_authenticate_benchmark_release_transport_v1(prior,h('5'),outbound->>'intent',
  (outbound->>'issued_at')::bigint,outbound->>'signature',repeat('c',40),'dpl_fresh123')->>'status'
   IS DISTINCT FROM 'RELEASE_TRANSPORT_UNVERIFIED' THEN RAISE EXCEPTION 'OWNER_PREPARATION_TRANSPORT_REPLAYED';END IF;
 PERFORM set_config('role','none',true);
END $chat_authority_fixture$;
${successorPreparationReader}
CREATE OR REPLACE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(p_shift uuid)
RETURNS jsonb LANGUAGE sql AS $fixture_read$
 SELECT current_setting('reality.fixture_exact_successor_demand',true)::jsonb
$fixture_read$;
DO $successor_preparation_fixture$
DECLARE prior record; demand jsonb; admitted jsonb; n bigint; negative jsonb;
BEGIN
 SELECT * INTO STRICT prior FROM reality_internal.governed_worker_release_approvals_v1
 WHERE state='CLAIMED_ONCE' AND scheduled_alias='reality-signed-fixture.vercel.app'
 AND runtime_scope->>'source_ref'='inventory://fixture/transfer';
 SELECT count(*) INTO n FROM public.fixture_network_calls;
 -- Model the independently verified exact successor, not a fresh authority.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||
  jsonb_build_object('continuity_root_id',fid(700),'diagnostic_incident_id',fid(701))
 WHERE request_id=prior.request_id;
 PERFORM set_config('reality.fixture_chat_triage','null',true);
 demand:=jsonb_build_object(
  'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','owner_id',prior.owner_id,'shift_id',prior.shift_id,
  'original_work_id',prior.runtime_scope->>'original_work_id','source_ref',prior.runtime_scope->>'source_ref',
  'plan_fingerprint',h('a'),'continuity_root_id',fid(700),'continuity_head_sha256',h('c'),'continuity_revision',1,
  'diagnostic_incident_id',fid(702),'diagnostic_evidence_sha256',h('6'),'qualifier_receipt_sha256',h('7'),
  'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false,
  'installation_authorized',false,'original_job_completed',false,'production_changed',false,
  'maintenance_successor_gap',jsonb_build_object('schema','reality-signed-maintenance-successor-gap-v1',
   'triage_release_claim_id',prior.claim_id,'investigation_receipt_sha256',h('8'),
   'investigation_only',true,'replay_authorized',false,'execution_authorized',false));
 PERFORM set_config('reality.fixture_exact_successor_demand',demand::text,true);
 admitted:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(prior.request_id);
 IF NOT coalesce(admitted @> jsonb_build_object(
  'preparation_kind','EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION','prior_request_id',prior.request_id,
  'successor_gap_receipt_sha256',h('8'),'qualifier_receipt_sha256',h('7'),
  'diagnostic_incident_id',fid(702),'diagnostic_evidence_sha256',h('6'),
  'continuity_revision',1,'execution_authorized',false,'replay_authorized',false,'installation_authorized',false),false)
 THEN RAISE EXCEPTION 'EXACT_SUCCESSOR_PREPARATION_NOT_QUALIFIED: %',admitted;END IF;
 FOR negative IN SELECT value FROM jsonb_array_elements(jsonb_build_array(
  jsonb_build_object('shift_id',fid(703)),jsonb_build_object('owner_id',fid(704)),
  jsonb_build_object('continuity_root_id',fid(705)),jsonb_build_object('continuity_head_sha256',h('9')),
  jsonb_build_object('continuity_revision',2),jsonb_build_object('execution_authorized',true),
  jsonb_build_object('diagnostic_incident_id',fid(701)),jsonb_build_object('diagnostic_incident_id',null),
  jsonb_build_object('qualifier_receipt_sha256',null),
  jsonb_build_object('maintenance_successor_gap',(demand->'maintenance_successor_gap')||jsonb_build_object('triage_release_claim_id',fid(706)))
 )) LOOP
  PERFORM set_config('reality.fixture_exact_successor_demand',(demand||negative)::text,true);
  IF reality_internal.read_benchmark_diagnostic_review_preparation_v1(prior.request_id) IS NOT NULL
  THEN RAISE EXCEPTION 'INEXACT_SUCCESSOR_PREPARATION_ACCEPTED: %',negative;END IF;
 END LOOP;
 PERFORM set_config('reality.fixture_exact_successor_demand',demand::text,true);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET expires_at=now()+interval '10 minutes',
  runtime_scope=runtime_scope||jsonb_build_object('diagnostic_incident_id',fid(702),'diagnostic_evidence_sha256',h('6'))
 WHERE owner_id=prior.owner_id AND shift_id=prior.shift_id AND state='PREPARED';
 IF NOT FOUND OR reality_internal.read_benchmark_diagnostic_review_preparation_v1(prior.request_id) IS NOT NULL
 THEN RAISE EXCEPTION 'EXISTING_SUCCESSOR_PREPARATION_WAS_NOT_FENCED';END IF;
 -- The finalized source-check request uses the same standing grant, not a
 -- recorded investigation retry or the existing frozen-test preparation.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||
  jsonb_build_object('pinned_builder_triage_event_id',fid(708),'pinned_builder_investigation_receipt_sha256',h('6'),
   'diagnostic_incident_id',fid(702),'diagnostic_evidence_sha256',h('6')) WHERE request_id=prior.request_id;
 demand:=(demand-'maintenance_successor_gap')||jsonb_build_object(
  'status','EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED','historical_review_receipt_sha256',h('a'),
  'target_source_proof_sha256',h('b'),'target_current_source_head_sha',repeat('c',40),
  'current_execution_target_qualified',false,'investigation_authorized',false);
 PERFORM set_config('reality.fixture_exact_successor_demand',demand::text,true);
 admitted:=reality_internal.read_benchmark_diagnostic_review_preparation_v1(prior.request_id);
 IF NOT coalesce(admitted @> jsonb_build_object('preparation_kind','EXACT_CURRENT_SOURCE_CHECK_PREPARATION',
  'historical_review_receipt_sha256',h('a'),'qualifier_receipt_sha256',h('7'),
  'target_current_source_head_sha',repeat('c',40),'investigation_authorized',false,'execution_authorized',false),false)
 THEN RAISE EXCEPTION 'EXACT_CURRENT_SOURCE_PREPARATION_NOT_QUALIFIED: %',admitted;END IF;
 FOR negative IN SELECT value FROM jsonb_array_elements(jsonb_build_array(
  jsonb_build_object('continuity_revision',2),jsonb_build_object('investigation_authorized',true),
  jsonb_build_object('historical_review_receipt_sha256',null),jsonb_build_object('target_current_source_head_sha','invalid'),
  jsonb_build_object('diagnostic_evidence_sha256',h('0'))
 )) LOOP
  PERFORM set_config('reality.fixture_exact_successor_demand',(demand||negative)::text,true);
  IF reality_internal.read_benchmark_diagnostic_review_preparation_v1(prior.request_id) IS NOT NULL
  THEN RAISE EXCEPTION 'INEXACT_CURRENT_SOURCE_PREPARATION_ACCEPTED: %',negative;END IF;
 END LOOP;
 PERFORM set_config('reality.fixture_exact_successor_demand',demand::text,true);
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET runtime_scope=runtime_scope||jsonb_build_object(
  'current_source_verification_only_v1',true,'historical_review_receipt_sha256',h('a'),'qualifier_receipt_sha256',h('7'))
 WHERE owner_id=prior.owner_id AND shift_id=prior.shift_id AND state='PREPARED';
 IF NOT FOUND OR reality_internal.read_benchmark_diagnostic_review_preparation_v1(prior.request_id) IS NOT NULL
 THEN RAISE EXCEPTION 'DUPLICATE_CURRENT_SOURCE_PREPARATION_WAS_NOT_FENCED';END IF;
 IF (SELECT count(*) FROM public.fixture_network_calls)<>n
 THEN RAISE EXCEPTION 'READ_ONLY_PREPARATION_CHECK_DISPATCHED';END IF;
END $successor_preparation_fixture$;
ROLLBACK;
`;
const spineStart=qualifier.indexOf('CREATE OR REPLACE FUNCTION reality_internal.read_signed_diagnostic_spine_binding_v1(');
const spineEnd=qualifier.indexOf('END $diagnostic_spine_binding$;',spineStart)+'END $diagnostic_spine_binding$;'.length;
assert(spineStart>=0&&spineEnd>spineStart);
assert.match(qualifier,/verified_diagnostic_spine_binding',spine\.binding/);
const spineFixture=`
BEGIN;
CREATE TABLE public.universe_events(event_id uuid,continuity_root_id uuid,worldline_id uuid,event_kind text,entity_type text,epistemic_status text,payload jsonb,provenance jsonb,content_hash text,lineage_hash text);
CREATE TABLE reality_internal.final_loop_pr_source_plans_v1(plan_id uuid,owner_id uuid,shift_id uuid,parent_original_work_id text,source_ref text,source_proof_sha256 text,plan_fingerprint text,source_head_sha text,source_manifest_sha256 text);
CREATE TABLE reality_internal.riley_pr_review_originals_v1(owner_id uuid,shift_id uuid,original_work_id text,source_ref text,source_proof_sha256 text,claim_id uuid,phase text);
CREATE TABLE reality_internal.final_loop_child_approval_packets_v1(owner_id uuid,shift_id uuid,plan_id uuid,parent_original_work_id text,source_ref text,source_manifest_sha256 text,authority_effect text,state text,approved_at timestamptz,owner_approval_request_id uuid,owner_approval_receipt_sha256 text,acceptance_contract_sha256 text);
CREATE TABLE reality_internal.fixture_active_spine(shift_id uuid,envelope jsonb);
CREATE FUNCTION public.reality_read_current_final_loop_proof_envelope_v1(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $spfixture$ SELECT envelope FROM reality_internal.fixture_active_spine WHERE shift_id=$1 $spfixture$;
CREATE FUNCTION public.reality_continuity_canonical_json_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $spfixture$ SELECT $1::text $spfixture$;
`+qualifier.slice(spineStart,spineEnd)+`
DO $spine_fixture$
DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); root_id uuid:=gen_random_uuid(); plan uuid:=gen_random_uuid(); claim uuid:=gen_random_uuid();
  goal uuid:=gen_random_uuid(); tip uuid:=gen_random_uuid(); request uuid:=gen_random_uuid(); orig text:='work:'||repeat('3',32);
  src text:='https://github.com/fixture/reality/pull/615'; source_proof text:='sha256:'||repeat('a',64);
  plan_hash text:='sha256:'||repeat('b',64); manifest text:='sha256:'||repeat('c',64); review text:='sha256:'||repeat('d',64);
  accept text:='sha256:'||repeat('e',64); h text:='sha256:'||repeat('1',64); p jsonb; observed jsonb;
BEGIN
 INSERT INTO reality_internal.fixture_active_spine VALUES(s,jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
  'owner_id',o,'shift_id',s,'read_only',true,'execution_authorized',false,'production_changed',false,'independent_owner_scope_verified',true,
  'continuity_root_id',root_id,'continuity_head_sha256',h,'revision',9,'plan_fingerprint',plan_hash,
  'jobs',jsonb_build_array(jsonb_build_object('original_work_id',orig,'source_ref',src,'source_proof_sha256',source_proof,'independent_source_proof_verified',true))));
 INSERT INTO reality_internal.final_loop_pr_source_plans_v1 VALUES(plan,o,s,orig,src,source_proof,plan_hash,repeat('a',40),manifest);
 INSERT INTO reality_internal.riley_pr_review_originals_v1 VALUES(o,s,orig,src,source_proof,claim,'BLOCKED');
 INSERT INTO reality_internal.final_loop_child_approval_packets_v1 VALUES(o,s,plan,orig,src,manifest,'READ_ONLY_INTERNAL_PR_REVIEW','APPROVED_ONCE',clock_timestamp(),request,review,accept);
 p:=jsonb_build_object('owner_id',o,'shift_id',s);
 INSERT INTO public.universe_events VALUES(tip,root_id,gen_random_uuid(),'OBSERVATION','spine-head','OBSERVED',p,'{}',encode(sha256(convert_to(p::text,'UTF8')),'hex'),repeat('1',64));
 p:=jsonb_build_object('schema','reality-final-loop-owner-accepted-pr-goal-v1','owner_id',o,'shift_id',s,'original_work_id',orig,'source_ref',src,
  'source_head_sha',repeat('a',40),'source_manifest_sha256',manifest,'owner_approval_request_id',request,
  'owner_approval_receipt_sha256',review,'acceptance_contract_sha256',accept,'goal_accepted',true,'original_job_completed',false,
  'external_effect_performed',false,'production_changed',false);
 INSERT INTO public.universe_events VALUES(goal,s,plan,'WORK','reality_final_loop_owner_accepted_goal_v1','VERIFIED',p,
  jsonb_build_object('source','SIGNED_SHIFT_FROZEN_SOURCE_AND_OWNER_CHAT_APPROVAL','plan_fingerprint',plan_hash,'source_proof_sha256',source_proof),
  encode(sha256(convert_to(p::text,'UTF8')),'hex'),repeat('2',64));
 observed:=reality_internal.read_signed_diagnostic_spine_binding_v1(o,s,orig,src,source_proof);
 IF NOT coalesce(observed @> jsonb_build_object('status','EXACT_SIGNED_DIAGNOSTIC_EVIDENCE_BOUND_TO_SPINE','native_goal_event_id',goal,
  'source_claim_id',claim,'spine_head_event_id',tip,'continuity_head_sha256',h,'canonical_work_event_created',false,
  'canonical_original_admission_verified',false,'execution_authorized',false,'replay_authorized',false),false)
 THEN RAISE EXCEPTION 'EXACT_DIAGNOSTIC_SPINE_BINDING_NOT_OBSERVED %',observed;END IF;
 IF reality_internal.read_signed_diagnostic_spine_binding_v1(o,s,'work:'||repeat('8',32),src,source_proof) IS NOT NULL
  OR reality_internal.read_signed_diagnostic_spine_binding_v1(gen_random_uuid(),s,orig,src,source_proof) IS NOT NULL
  OR reality_internal.read_signed_diagnostic_spine_binding_v1(o,gen_random_uuid(),orig,src,source_proof) IS NOT NULL
  OR reality_internal.read_signed_diagnostic_spine_binding_v1(o,s,orig,src,'sha256:'||repeat('8',64)) IS NOT NULL
 THEN RAISE EXCEPTION 'DIAGNOSTIC_SPINE_BINDING_REUSED_WRONG_SCOPE_PROOF';END IF;
 UPDATE public.universe_events SET payload=payload||'{"original_job_completed":true}'::jsonb WHERE event_id=goal;
 IF reality_internal.read_signed_diagnostic_spine_binding_v1(o,s,orig,src,source_proof) IS NOT NULL OR
  (SELECT count(*) FROM public.universe_events WHERE continuity_root_id=root_id)<>1
 THEN RAISE EXCEPTION 'ALTERED_GOAL_ACCEPTED_OR_CANONICAL_WORK_MINTED';END IF;
END $spine_fixture$;
ROLLBACK;
`;
const result=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:fixtures+'\n'+transport+'\n'+checks+'\n'+savedTriageChecks+'\n'+timeoutObservationChecks+'\n'+obligationReservationChecks+'\n'+chatPreparationAuthorityChecks+'\n'+spineFixture,encoding:'utf8'});
assert.equal(result.status,0,result.stderr+'\n'+result.stdout);
assert.match(result.stdout,/TYPED_MAINTENANCE_ACTIVATION_READBACK_VERIFIED/);
console.log('TYPED_MAINTENANCE_ACTIVATION_READBACK_VERIFIED');
console.log('Qualified activation event, no-grant denial and one-use transport verified against an ephemeral PostgreSQL fixture.');

const successorOverlay=readFileSync(new URL('../sql/reality-benchmark-exact-successor-release-preparation-v1.sql',import.meta.url),'utf8');
const missedReviewBlock=successorOverlay.match(/ BEGIN\n  PERFORM reality_internal\.notify_benchmark_diagnostic_review_preparation_v1\(candidate\.request_id\)[\s\S]+?EXACT_REVIEW_OR_SOURCE_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;\n END;/)?.[0];
assert.ok(missedReviewBlock,'effective watchdog does not reach exact saved review preparation');
const missedReviewFixture=`
BEGIN;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 request_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,state text,capability_key text,
 scheduled_alias text,provider_alias_observed_at timestamptz,runtime_scope jsonb,activation_dispatch jsonb);
CREATE TABLE reality_internal.fixture_exact_preparation(request_id uuid PRIMARY KEY, proof jsonb);
CREATE TABLE reality_internal.fixture_exact_sends(request_id uuid);
CREATE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(p uuid) RETURNS jsonb
 LANGUAGE sql AS $read$ SELECT proof FROM reality_internal.fixture_exact_preparation WHERE request_id=p $read$;
CREATE FUNCTION reality_internal.notify_benchmark_diagnostic_review_preparation_v1(p uuid) RETURNS bigint
 LANGUAGE plpgsql AS $send$ BEGIN
 INSERT INTO reality_internal.fixture_exact_sends VALUES(p);
 UPDATE reality_internal.governed_worker_release_approvals_v1 a SET activation_dispatch=jsonb_build_object(
  CASE WHEN a.runtime_scope ? 'pinned_builder_triage_event_id' THEN 'current_source_check_preparation' ELSE 'review_preparation' END,true)
 WHERE a.request_id=p; RETURN 1;
 END $send$;
CREATE FUNCTION reality_internal.fixture_call_watchdog_block() RETURNS void LANGUAGE plpgsql AS $watchdog$
BEGIN
${missedReviewBlock}
END $watchdog$;
DO $missed$ DECLARE prior uuid:=gen_random_uuid(); other uuid:=gen_random_uuid(); second_lane uuid:=gen_random_uuid(); owner_id uuid:=gen_random_uuid();
 sid uuid:=gen_random_uuid(); pinned uuid:=gen_random_uuid(); observed timestamptz:=clock_timestamp();
 work text:='work:'||repeat('a',32); source text:='https://github.com/example/repo/pull/9';
 base jsonb; review jsonb;
BEGIN
 base:=jsonb_build_object('owner_id',owner_id,'shift_id',sid,'original_work_id',work,'source_ref',source,
 'diagnostic_only',true,'read_only',true,'execution_authorized',false,'replay_authorized',false);
 review:=base||jsonb_build_object('prior_request_id',prior,'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
  'pinned_builder_triage_event_id',pinned,'pinned_builder_investigation_receipt_sha256','sha256:'||repeat('b',64));
 INSERT INTO reality_internal.governed_worker_release_approvals_v1 VALUES
 (prior,owner_id,sid,'CLAIMED_ONCE','REQUALIFY_EXISTING_CONTINUITY_SOURCE','exact-alias',observed,
  base||'{"builder_failure_triage_v1":true}',NULL);
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF EXISTS(SELECT 1 FROM reality_internal.fixture_exact_sends) THEN RAISE EXCEPTION 'NO_PROOF_REVIEW_PREPARATION'; END IF;
 INSERT INTO reality_internal.fixture_exact_preparation VALUES(prior,review||'{"execution_authorized":true}');
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF EXISTS(SELECT 1 FROM reality_internal.fixture_exact_sends) THEN RAISE EXCEPTION 'AUTHORIZING_REVIEW_PREPARATION'; END IF;
 UPDATE reality_internal.fixture_exact_preparation SET proof=review;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 SELECT other,a.owner_id,a.shift_id,a.state,a.capability_key,a.scheduled_alias,observed+interval '1 second',a.runtime_scope,NULL
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=prior;
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF EXISTS(SELECT 1 FROM reality_internal.fixture_exact_sends) THEN RAISE EXCEPTION 'SUPERSEDED_REVIEW_PREPARATION'; END IF;
 DELETE FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id=other;
 PERFORM reality_internal.fixture_call_watchdog_block();
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF (SELECT count(*) FROM reality_internal.fixture_exact_sends WHERE request_id=prior)<>1
 THEN RAISE EXCEPTION 'MISSED_OR_DUPLICATE_SAVED_DIAGNOSIS_REVIEW'; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=base||jsonb_build_object('pinned_builder_triage_event_id',pinned),activation_dispatch=NULL;
 UPDATE reality_internal.fixture_exact_preparation SET proof=base||
 jsonb_build_object('prior_request_id',prior,'preparation_kind','EXACT_CURRENT_SOURCE_CHECK_PREPARATION',
  'verified_current_source_return','{}'::jsonb);
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF (SELECT count(*) FROM reality_internal.fixture_exact_sends)<>1
 THEN RAISE EXCEPTION 'ALREADY_COMPLETED_SOURCE_CHECK_REPEATED'; END IF;
 UPDATE reality_internal.fixture_exact_preparation SET proof=proof-'verified_current_source_return';
 PERFORM reality_internal.fixture_call_watchdog_block();
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF (SELECT count(*) FROM reality_internal.fixture_exact_sends WHERE request_id=prior)<>2
 THEN RAISE EXCEPTION 'MISSED_OR_DUPLICATE_EXACT_SOURCE_PREPARATION'; END IF;
 -- Two valid independent aliases can both progress; a single global
 -- cardinality check would incorrectly return neither.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET
 runtime_scope=base||'{"builder_failure_triage_v1":true}',activation_dispatch=NULL;
 UPDATE reality_internal.fixture_exact_preparation SET proof=review WHERE request_id=prior;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 SELECT second_lane,a.owner_id,a.shift_id,a.state,a.capability_key,'second-exact-alias',observed,a.runtime_scope,NULL
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=prior;
 INSERT INTO reality_internal.fixture_exact_preparation VALUES(second_lane,review||jsonb_build_object('prior_request_id',second_lane));
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF (SELECT count(*) FROM reality_internal.fixture_exact_sends)<>4
 THEN RAISE EXCEPTION 'INDEPENDENT_REVIEW_LANES_MUTUALLY_BLOCKED'; END IF;
 -- A tie on a single alias is still unsafe; never choose one of the
 -- tied releases arbitrarily. A separate exact alias can still progress.
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_dispatch=NULL;
 INSERT INTO reality_internal.governed_worker_release_approvals_v1
 SELECT other,a.owner_id,a.shift_id,a.state,a.capability_key,a.scheduled_alias,observed,a.runtime_scope,NULL
 FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=prior;
 INSERT INTO reality_internal.fixture_exact_preparation VALUES(other,review||jsonb_build_object('prior_request_id',other));
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF (SELECT count(*) FROM reality_internal.fixture_exact_sends)<>5
 OR (SELECT count(*) FROM reality_internal.fixture_exact_sends WHERE request_id=second_lane)<>2
 OR EXISTS(SELECT 1 FROM reality_internal.fixture_exact_sends WHERE request_id=other)
 THEN RAISE EXCEPTION 'AMBIGUOUS_ALIAS_ADVANCED_OR_BLOCKED_OTHER_LANE'; END IF;
 DELETE FROM reality_internal.fixture_exact_preparation WHERE request_id IN(other,second_lane);
 DELETE FROM reality_internal.governed_worker_release_approvals_v1 WHERE request_id IN(other,second_lane);
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET runtime_scope=base||'{"current_source_verification_only_v1":true}',activation_dispatch=NULL WHERE request_id=prior;
 UPDATE reality_internal.fixture_exact_preparation SET proof=(review-'pinned_builder_triage_event_id')||
  jsonb_build_object('diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256','sha256:'||repeat('5',64))
 WHERE request_id=prior;
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF (SELECT count(*) FROM reality_internal.fixture_exact_sends)<>5
 THEN RAISE EXCEPTION 'SOURCE_RELEASE_WITHOUT_VERIFIED_RECEIPT_ADVANCED'; END IF;
 UPDATE reality_internal.fixture_exact_preparation SET proof=proof||
 jsonb_build_object('verified_predecessor_current_source',jsonb_build_object('receipt_sha256','sha256:'||repeat('6',64)))
 WHERE request_id=prior;
 PERFORM reality_internal.fixture_call_watchdog_block();
 PERFORM reality_internal.fixture_call_watchdog_block();
 IF (SELECT count(*) FROM reality_internal.fixture_exact_sends)<>6
 THEN RAISE EXCEPTION 'SIGNED_SOURCE_TO_FROZEN_PREPARATION_NOT_SINGLE_FLIGHT'; END IF;
END $missed$;
ROLLBACK;
SELECT 'EXACT_SAVED_REVIEW_WATCHDOG_RECONCILED_ONCE';
`;
const missedReviewResult=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:missedReviewFixture.replaceAll('reality_internal.','watchdog_review_fixture.').replace('CREATE SCHEMA reality_internal;','CREATE SCHEMA watchdog_review_fixture;'),encoding:'utf8'});
assert.equal(missedReviewResult.status,0,missedReviewResult.stderr+'\n'+missedReviewResult.stdout);
assert.match(missedReviewResult.stdout,/EXACT_SAVED_REVIEW_WATCHDOG_RECONCILED_ONCE/);
console.log('EXACT_SAVED_REVIEW_WATCHDOG_RECONCILED_ONCE');

const actualPreparationNotifier=successorOverlay.match(/CREATE OR REPLACE FUNCTION reality_internal\.notify_benchmark_diagnostic_review_preparation_v1\(p_request_id uuid\)[\s\S]+?END \$function\$\s*;/)?.[0];
assert.ok(actualPreparationNotifier,'effective exact preparation notifier missing');
const crossAliasNotifierFixture=`
BEGIN;
CREATE SCHEMA review_notifier_fixture;
CREATE TABLE review_notifier_fixture.governed_worker_release_approvals_v1(
 request_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,scheduled_alias text,proposal_fingerprint text,
 release_ref text,runtime_scope jsonb,activation_dispatch jsonb,
 state text DEFAULT 'CLAIMED_ONCE',capability_key text DEFAULT 'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
 provider_alias_observed_at timestamptz DEFAULT clock_timestamp());
CREATE TABLE review_notifier_fixture.governed_preview_shift_worker_leases_v1(worker_key text,released_at timestamptz,lease_expires_at timestamptz);
CREATE TABLE review_notifier_fixture.proofs(request_id uuid PRIMARY KEY,proof jsonb);
CREATE TABLE review_notifier_fixture.sends(request_id uuid);
CREATE TABLE review_notifier_fixture.decrypted_secrets(name text,decrypted_secret text);
INSERT INTO review_notifier_fixture.decrypted_secrets VALUES
 ('reality_final_loop_release_preparation_preview_host_v1','reality-git-fixture-maloney2323-5310s-projects.vercel.app'),
 ('reality_final_loop_release_operator_token_v1',repeat('a',64));
CREATE FUNCTION review_notifier_fixture.read_benchmark_diagnostic_review_preparation_v1(p uuid) RETURNS jsonb
 LANGUAGE sql AS $rf$ SELECT proof FROM review_notifier_fixture.proofs WHERE request_id=p $rf$;
CREATE FUNCTION review_notifier_fixture.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer) RETURNS bigint
 LANGUAGE plpgsql AS $rf$ BEGIN INSERT INTO review_notifier_fixture.sends VALUES((body->>'request_id')::uuid);RETURN 99;END $rf$;
${actualPreparationNotifier.replaceAll('reality_internal.','review_notifier_fixture.')
 .replace('vault.decrypted_secrets','review_notifier_fixture.decrypted_secrets')
 .replace('net.http_post','review_notifier_fixture.http_post')}
CREATE FUNCTION review_notifier_fixture.call_effective_watchdog_block() RETURNS void LANGUAGE plpgsql AS $watch$
BEGIN
${missedReviewBlock.replaceAll('reality_internal.','review_notifier_fixture.')}
END $watch$;
DO $cross$ DECLARE first uuid:=gen_random_uuid(); second uuid:=gen_random_uuid(); unrelated uuid:=gen_random_uuid();
 o uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); src text:='https://github.com/example/repo/pull/2';
 work text:='work:'||repeat('a',32); h text:='sha256:'||repeat('b',64); proof jsonb;
BEGIN
 proof:=jsonb_build_object('original_work_id',work,'source_ref',src,'pinned_builder_triage_event_id',gen_random_uuid(),
  'investigation_receipt_sha256',h,'pinned_builder_investigation_receipt_sha256',h,
  'owner_id',o,'shift_id',sid,'diagnostic_only',true,'read_only',true,
  'execution_authorized',false,'replay_authorized',false,'status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY');
 INSERT INTO review_notifier_fixture.governed_worker_release_approvals_v1
 (request_id,owner_id,shift_id,scheduled_alias,proposal_fingerprint,release_ref,runtime_scope,activation_dispatch) VALUES
 (first,o,sid,'first-alias',h,'reality/fixture-ref',proof||'{"builder_failure_triage_v1":true}',NULL),
 (second,o,sid,'second-alias',h,'reality/fixture-ref',proof||'{"builder_failure_triage_v1":true}',NULL),
 (unrelated,o,sid,'third-alias',h,'reality/fixture-ref',proof||jsonb_build_object('original_work_id','work:'||repeat('c',32),'builder_failure_triage_v1',true),NULL);
 INSERT INTO review_notifier_fixture.proofs VALUES(first,proof||jsonb_build_object('prior_request_id',first)),
  (second,proof||jsonb_build_object('prior_request_id',second)),
  (unrelated,proof||jsonb_build_object('prior_request_id',unrelated,'original_work_id','work:'||repeat('c',32)));
 IF review_notifier_fixture.notify_benchmark_diagnostic_review_preparation_v1(first) IS NULL
 THEN RAISE EXCEPTION 'FIRST_OBLIGATION_NOT_PREPARED'; END IF;
 IF review_notifier_fixture.notify_benchmark_diagnostic_review_preparation_v1(second) IS NOT NULL
 THEN RAISE EXCEPTION 'SAME_OBLIGATION_DUPLICATED_ACROSS_ALIASES'; END IF;
 IF review_notifier_fixture.notify_benchmark_diagnostic_review_preparation_v1(unrelated) IS NULL
 THEN RAISE EXCEPTION 'OTHER_OBLIGATION_ERRONEOUSLY_BLOCKED'; END IF;
 IF (SELECT count(*) FROM review_notifier_fixture.sends)<>2
  OR EXISTS(SELECT 1 FROM review_notifier_fixture.sends WHERE request_id=second)
 THEN RAISE EXCEPTION 'CROSS_ALIAS_NOTIFIER_EFFECT_COUNT_WRONG'; END IF;
 -- Replay this synthetic starting state only inside the rolled-back fixture.
 -- The effective watchdog must feed all exact aliases into the real SQL
 -- notifier; only the network transport and trusted proof input are faked.
 DELETE FROM review_notifier_fixture.sends;
 UPDATE review_notifier_fixture.governed_worker_release_approvals_v1 SET activation_dispatch=NULL;
 PERFORM review_notifier_fixture.call_effective_watchdog_block();
 PERFORM review_notifier_fixture.call_effective_watchdog_block();
 IF (SELECT count(*) FROM review_notifier_fixture.sends WHERE request_id IN(first,second))<>1
  OR (SELECT count(*) FROM review_notifier_fixture.sends WHERE request_id=unrelated)<>1
  OR (SELECT count(*) FROM review_notifier_fixture.sends)<>2
 THEN RAISE EXCEPTION 'WATCHDOG_NOTIFIER_COMBINED_ROUTING_OR_SINGLE_FLIGHT_FAILED'; END IF;
END $cross$;
ROLLBACK;
SELECT 'EXACT_WATCHDOG_AND_NOTIFIER_CROSS_ALIAS_SINGLE_FLIGHT';
`;
const crossAliasResult=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:crossAliasNotifierFixture,encoding:'utf8'});
assert.equal(crossAliasResult.status,0,crossAliasResult.stderr+'\n'+crossAliasResult.stdout);
assert.match(crossAliasResult.stdout,/EXACT_WATCHDOG_AND_NOTIFIER_CROSS_ALIAS_SINGLE_FLIGHT/);
console.log('EXACT_WATCHDOG_AND_NOTIFIER_CROSS_ALIAS_SINGLE_FLIGHT');

// Exercise both effective native definitions. Stub their independently checked
// inputs, not the selector or the eligibility/readiness/snapshot fence.
const successor=readFileSync(new URL('../sql/reality-benchmark-exact-successor-release-preparation-v1.sql',import.meta.url),'utf8');
const preflightPrefix='CREATE OR REPLACE FUNCTION public.reality_read_qualifier_architecture_diagnostic_v1(';
const preflightSql=(src)=>{
 const start=src.indexOf(preflightPrefix);
 const after=src.indexOf('RETURN result;\nEND $',start);
 const end=src.indexOf(';',after+'RETURN result;'.length);
 assert(start>=0&&after>start&&end>after);
 return src.slice(start,end+1).replaceAll('reality_internal.','frozen_fixture.')
  .replaceAll('public.reality_read_qualifier_architecture_diagnostic_v1','frozen_fixture.read_direction')
  .replaceAll('public.reality_read_pinned_builder_triage_review_evidence_v1','frozen_fixture.read_unused_triage');
};
const preparationSql=(src)=>{
 const start=src.indexOf('CREATE OR REPLACE FUNCTION reality_internal.read_benchmark_diagnostic_review_preparation_v1(');
 const closing=/END \$(?:function|review_prepare_read)\$\s*;/.exec(src.slice(start));
 assert(start>=0&&closing&&closing.index>0);
 return src.slice(start,start+closing.index+closing[0].length).replaceAll('reality_internal.','frozen_fixture.')
  .replaceAll('public.reality_read_qualifier_architecture_diagnostic_v1','frozen_fixture.read_direction')
  .replaceAll('public.reality_read_current_saved_builder_triage_release_evidence_v1','frozen_fixture.read_unused_triage_release');
};
const frozenFixture=`
 BEGIN;
 CREATE SCHEMA frozen_fixture;
 CREATE TABLE frozen_fixture.input(shift_id uuid,owner_id uuid, demand jsonb,pinned jsonb, separately_qualified jsonb);
 CREATE TABLE frozen_fixture.owner_internal_maintenance_jobs_v1(incident_id uuid,recovery_state text,claimed_shift_id uuid,frozen_test_build jsonb,build_attempt_receipts jsonb);
 CREATE TABLE frozen_fixture.governed_employee_shifts_v1(shift_id uuid,owner_id uuid,plan_fingerprint text,
  closed_at timestamptz,authorized_at timestamptz,planned_start_at timestamptz,planned_end_at timestamptz);
 CREATE TABLE frozen_fixture.governed_employee_completion_warrants_v1(shift_id uuid,owner_id uuid,state text,mode text,plan_fingerprint text,source_scope jsonb,benchmark_activation_delegation_history jsonb);
 CREATE TABLE frozen_fixture.governed_worker_release_approvals_v1(request_id uuid,owner_id uuid,shift_id uuid,state text,claim_id uuid,capability_key text,
  runtime_scope jsonb,provider_alias_observed_at timestamptz,provider_alias_observed_deployment_id text,release_sha text,release_ref text,
  scheduled_alias text,proposal_fingerprint text,prepared_at timestamptz,previous_release_sha text,previous_release_ref text,expires_at timestamptz,
  approval_receipt_sha256 text,activation_dispatch jsonb);
 CREATE TABLE frozen_fixture.owner_shift_continuity_incidents_v1(owner_id uuid,shift_id uuid,incident_id uuid,source_evidence jsonb,evidence_sha256 text);
 CREATE TABLE frozen_fixture.final_loop_resume_events_v1(event_id uuid,owner_id uuid,shift_id uuid,release_continuation_claim_id uuid,
  original_work_id text,source_ref text,continuity_head_sha256 text,continuity_revision bigint,previous_receipt_sha256 text,state text,signal_kind text,
  signal_next_action text,governed_wake_worker_run_id uuid,observed_at timestamptz,current_source_verification_receipt jsonb);
 CREATE TABLE frozen_fixture.signed_worker_actual_runs_v1(run_id uuid,status text,worker_stage text,finished_at timestamptz);
 CREATE TABLE frozen_fixture.governed_signed_worker_release_wakes_v1(worker_run_id uuid,release_claim_id uuid,owner_id uuid,shift_id uuid,
  running_release_sha text,running_release_ref text,registered_capabilities text[],worker_lease_id uuid);
 CREATE TABLE frozen_fixture.owner_continuity_qualification_routes_v1(owner_id uuid,intake_family text,source_ref text,reconciliation_snapshot jsonb,reconciliation_receipt_sha256 text,reconciliation_next_action text);
 CREATE FUNCTION frozen_fixture.read_qualifier_architecture_recovery_demand_v1(uuid)
 RETURNS TABLE(owner_id uuid,shift_id uuid,source_evidence jsonb) LANGUAGE sql AS $f$
 SELECT i.owner_id,i.shift_id,i.demand FROM frozen_fixture.input i WHERE i.shift_id=$1 $f$;
 CREATE FUNCTION frozen_fixture.read_completed_pinned_builder_review_input_v1(uuid,uuid,text,text)
 RETURNS jsonb LANGUAGE sql AS $f$ SELECT pinned FROM frozen_fixture.input WHERE owner_id=$1 AND shift_id=$2 $f$;
 CREATE FUNCTION frozen_fixture.read_qualified_diagnostic_test_scope_v1(uuid,text,text)
 RETURNS jsonb LANGUAGE sql AS $f$ SELECT separately_qualified FROM frozen_fixture.input WHERE shift_id=$1
  AND separately_qualified->>'original_work_id'=$2 $f$;
`;
const frozenChecks=`
 DO $check$
 DECLARE o uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); incident uuid:=gen_random_uuid(); root uuid:=gen_random_uuid();
 src text:='https://github.com/example/repo/pull/308'; w text:='work:'||repeat('a',32); pin jsonb; scope jsonb; same_source jsonb;
 snapshot jsonb; base jsonb; z jsonb; warrant jsonb; allowed jsonb; runtime jsonb;
 consent uuid:=gen_random_uuid(); prior uuid:=gen_random_uuid(); claim uuid:=gen_random_uuid(); event uuid:=gen_random_uuid();
 runner uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid();
 h text:='sha256:'||repeat('b',64); historical text:='sha256:'||repeat('c',64); verified text:='sha256:'||repeat('d',64);
 head text:=repeat('a',40);
 BEGIN
 pin:=jsonb_build_object('review_receipt_sha256',historical,'investigation_receipt_sha256',h,'incident_id',incident);
 base:=jsonb_build_object('owner_id',o,'shift_id',s,'original_work_id',w,'source_ref',src,'continuity_root_id',root,
  'continuity_head_sha256',h,'continuity_revision',22,'read_only',true,'execution_authorized',false,'installation_authorized',false);
 same_source:=base||jsonb_build_object('status','EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN',
  'historical_review_receipt_sha256',historical,'target_current_source_head_sha',head,'observed_source_head_sha',head,
  'source_head_matches_qualified_target',true,'receipt_sha256',h,'canonical_source_receipt_recorded',true,
  'current_execution_target_qualified',false,'replay_authorized',false,'original_job_completed',false,'production_changed',false,
  'event_id',event,'worker_run_id',runner,'worker_lease_id',lease);
 same_source:=(same_source-'receipt_sha256')||jsonb_build_object('receipt_sha256',
  'sha256:'||encode(sha256(convert_to((same_source-'receipt_sha256')::text,'UTF8')),'hex'));
 allowed:=jsonb_build_array(jsonb_build_object('source_ref',src));
 warrant:=jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
  'owner_id',o,'shift_id',s,'source_ref',src,'original_work_id',w,'plan_fingerprint',h,
  'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false,'grant_id',gen_random_uuid(),
  'consent_request_id',consent,'consent_proposal_fingerprint',h,'expires_at','infinity',
  'source_scope_sha256','sha256:'||encode(sha256(convert_to(allowed::text,'UTF8')),'hex'));
 warrant:=warrant||jsonb_build_object('grant_receipt_sha256','sha256:'||encode(sha256(convert_to(warrant::text,'UTF8')),'hex'));
 scope:=base||jsonb_build_object('status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED','maintenance_id',incident,
  'test_preparation_authorized',true,'local_read_only_test_authorized',true,'ci_provider_dispatch_authorized',false,
  'external_publication_authorized',false,'frozen_red_verified',false,'source_head_sha',head,'source_proof_sha256',h,
  'review_receipt_sha256',verified,'diagnostic_evidence_sha256',h,'investigation_receipt_sha256',h,
  'grant_receipt_sha256',warrant->>'grant_receipt_sha256');
 INSERT INTO frozen_fixture.input VALUES(s,o,base||jsonb_build_object(
  'diagnostic_scope','EXISTING_EXACT_MAINTENANCE_SOURCE_INVESTIGATION_ONLY','historical_diagnostic_review_input',pin,
  'current_source_verification_input',same_source,'qualifier_receipt_sha256',h,'source_head_sha',head,'source_proof_sha256',h),pin,scope);
 INSERT INTO frozen_fixture.owner_internal_maintenance_jobs_v1 VALUES(incident,'READY_FOR_BUILD',NULL,NULL,'[]');
 INSERT INTO frozen_fixture.governed_employee_shifts_v1 VALUES(s,o,h,NULL,now(),now()-interval '1 hour',now()+interval '1 hour');
 INSERT INTO frozen_fixture.governed_employee_completion_warrants_v1 VALUES(s,o,'ACTIVE',
  'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',h,allowed,jsonb_build_array(warrant));
 runtime:=base||jsonb_build_object('diagnostic_only',true,'target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'runtime_database_project_ref','hvkfreoagbrphwghjajw','child_execution_enabled',false,'parent_delivery_enabled',false,
  'production_changed',false,'target_deployment_id','dpl_fixture1234','plan_fingerprint',h,
  'historical_review_receipt_sha256',historical,'target_current_source_head_sha',head,'current_source_verification_only_v1',true);
 INSERT INTO frozen_fixture.governed_worker_release_approvals_v1
 (request_id,owner_id,shift_id,state,claim_id,capability_key,runtime_scope,provider_alias_observed_at,release_sha,release_ref,
  scheduled_alias,proposal_fingerprint,prepared_at,expires_at) VALUES
 (consent,o,s,'CLAIMED_ONCE',gen_random_uuid(),'consent','{}',NULL,head,'fix/signed-source','fixture',h,now()-interval '2 minutes',now()+interval '5 minutes'),
 (prior,o,s,'CLAIMED_ONCE',claim,'REQUALIFY_EXISTING_CONTINUITY_SOURCE',runtime,now(),head,'fix/signed-source','fixture',h,now(),now()+interval '5 minutes');
 INSERT INTO frozen_fixture.final_loop_resume_events_v1 VALUES(event,o,s,claim,w,src,h,22,historical,'SHADOW_OBSERVED',
  'QUALIFIER_DIAGNOSTIC_DEMAND','VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW',runner,now(),same_source);
 INSERT INTO frozen_fixture.signed_worker_actual_runs_v1 VALUES(runner,'COMPLETED','CURRENT_SOURCE_VERIFICATION_RESPONSE_PUBLICATION',now());
 INSERT INTO frozen_fixture.governed_signed_worker_release_wakes_v1 VALUES(runner,claim,o,s,head,'fix/signed-source',
  ARRAY['VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'],lease);
 snapshot:=jsonb_build_object('shift_id',s,'original_candidate_work_id',w,'qualified_diagnostic_test_scope',scope);
 INSERT INTO frozen_fixture.owner_continuity_qualification_routes_v1 VALUES(o,'SIGNED_SHIFT_SOURCE',src,snapshot,
  'sha256:'||encode(sha256(convert_to(snapshot::text,'UTF8')),'hex'),'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY');
 z:=frozen_fixture.read_direction(s);
 IF NOT coalesce(z @> jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY',
  'diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',verified,
  'original_work_id',w,'diagnostic_incident_id',incident,'execution_authorized',false,
  'installation_authorized',false,'original_job_completed',false),false)
 THEN RAISE EXCEPTION 'EXACT_EXISTING_FROZEN_PREPARATION_NOT_REACHABLE: %',z;END IF;
 z:=frozen_fixture.read_benchmark_diagnostic_review_preparation_v1(prior);
 IF NOT coalesce(z @> jsonb_build_object('prior_request_id',prior,'prior_release_sha',head,
  'diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',verified,
  'verified_predecessor_current_source',same_source,'execution_authorized',false,'installation_authorized',false),false)
 THEN RAISE EXCEPTION 'EXACT_FROZEN_PREPARATION_NOT_REACHED_FROM_SIGNED_RELEASE: %',z;END IF;
 UPDATE frozen_fixture.governed_signed_worker_release_wakes_v1 SET worker_lease_id=gen_random_uuid();
 IF frozen_fixture.read_benchmark_diagnostic_review_preparation_v1(prior) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_SOURCE_LEASE_ACCEPTED';END IF;
 UPDATE frozen_fixture.governed_signed_worker_release_wakes_v1 SET worker_lease_id=lease;
 UPDATE frozen_fixture.signed_worker_actual_runs_v1 SET status='STARTED';
 IF frozen_fixture.read_benchmark_diagnostic_review_preparation_v1(prior) IS NOT NULL
 THEN RAISE EXCEPTION 'UNFINISHED_SOURCE_WAKE_ACCEPTED';END IF;
 UPDATE frozen_fixture.signed_worker_actual_runs_v1 SET status='COMPLETED';
 INSERT INTO frozen_fixture.governed_worker_release_approvals_v1
 (request_id,owner_id,shift_id,state,runtime_scope,scheduled_alias,expires_at) VALUES(gen_random_uuid(),o,s,'PREPARED',
  jsonb_build_object('diagnostic_test_preparation_v1',true,'diagnostic_review_receipt_sha256',verified),'fixture',now()+interval '5 minutes');
 IF frozen_fixture.read_benchmark_diagnostic_review_preparation_v1(prior) IS NOT NULL
 THEN RAISE EXCEPTION 'FROZEN_PREPARATION_LEASED_TWICE';END IF;
 FOR z IN SELECT x FROM jsonb_array_elements(jsonb_build_array(
  jsonb_build_object('source_head_sha',repeat('e',40)),jsonb_build_object('review_receipt_sha256',historical),
  jsonb_build_object('ci_provider_dispatch_authorized',true),jsonb_build_object('source_proof_sha256',verified),
  jsonb_build_object('original_work_id','work:'||repeat('f',32)))) x
 LOOP
  UPDATE frozen_fixture.input SET separately_qualified=scope||z;
  IF frozen_fixture.read_direction(s)->>'status' IS DISTINCT FROM 'EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED'
  THEN RAISE EXCEPTION 'MISMATCHED_FROZEN_SCOPE_ADVANCED: %',z;END IF;
 END LOOP;
 UPDATE frozen_fixture.input SET separately_qualified=scope,
  demand=jsonb_set(demand,'{current_source_verification_input,source_head_matches_qualified_target}','false');
 IF frozen_fixture.read_direction(s)->>'status' IS DISTINCT FROM 'EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED'
 THEN RAISE EXCEPTION 'DRIFT_ADVANCED_FROZEN_PREPARATION';END IF;
 UPDATE frozen_fixture.input SET demand=jsonb_set(demand,'{current_source_verification_input}',same_source);
 UPDATE frozen_fixture.owner_internal_maintenance_jobs_v1 SET frozen_test_build='{}';
 IF frozen_fixture.read_direction(s)->>'status' IS DISTINCT FROM 'EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED'
 THEN RAISE EXCEPTION 'CONSUMED_FROZEN_DRAFT_REENTERED';END IF;
 DELETE FROM frozen_fixture.governed_worker_release_approvals_v1;
 DELETE FROM frozen_fixture.governed_employee_completion_warrants_v1;
 DELETE FROM frozen_fixture.final_loop_resume_events_v1;
 DELETE FROM frozen_fixture.signed_worker_actual_runs_v1;
 DELETE FROM frozen_fixture.governed_signed_worker_release_wakes_v1;
 DELETE FROM frozen_fixture.input;
 DELETE FROM frozen_fixture.owner_internal_maintenance_jobs_v1;
 DELETE FROM frozen_fixture.governed_employee_shifts_v1;
 DELETE FROM frozen_fixture.owner_continuity_qualification_routes_v1;
 END $check$;
`;
const frozenResult=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{
 input:frozenFixture+preflightSql(qualifier)+preparationSql(candidate)+frozenChecks+
  preflightSql(successor)+preparationSql(successor)+frozenChecks+
 "\nROLLBACK; SELECT 'EXACT_CURRENT_SOURCE_UNMASKS_SEPARATELY_QUALIFIED_FROZEN_PREPARATION';",encoding:'utf8'});
assert.equal(frozenResult.status,0,frozenResult.stderr+'\n'+frozenResult.stdout);
assert.match(frozenResult.stdout,/EXACT_CURRENT_SOURCE_UNMASKS_SEPARATELY_QUALIFIED_FROZEN_PREPARATION/);
console.log('EXACT_CURRENT_SOURCE_UNMASKS_SEPARATELY_QUALIFIED_FROZEN_PREPARATION');

// Exercise the effective notifier branch, not a substitute decision function.
const triageStart=qualifier.indexOf('  ELSIF triage_release THEN');
const triageEnd=qualifier.indexOf("  ELSIF diagnostic.runtime_scope->>'diagnostic_test_preparation_v1'",triageStart);
assert.ok(triageStart>=0&&triageEnd>triageStart);
const triageBranch=qualifier.slice(triageStart,triageEnd).replaceAll('reality_internal.','triage_fixture.');
const triageReleaseTest=`
 BEGIN;
 CREATE SCHEMA triage_fixture;
 CREATE TABLE triage_fixture.input(request_id uuid,owner_id uuid,shift_id uuid,runtime_scope jsonb,queued_event uuid,review jsonb);
 CREATE TABLE triage_fixture.notified(request_id uuid PRIMARY KEY);
 CREATE FUNCTION triage_fixture.stage_watchdog_saved_builder_triage_v1() RETURNS uuid LANGUAGE sql
 AS $f$ SELECT queued_event FROM triage_fixture.input $f$;
 CREATE FUNCTION triage_fixture.read_benchmark_diagnostic_review_preparation_v1(uuid) RETURNS jsonb LANGUAGE sql
 AS $f$ SELECT review FROM triage_fixture.input WHERE request_id=$1 $f$;
 CREATE FUNCTION triage_fixture.notify_benchmark_diagnostic_review_preparation_v1(uuid) RETURNS bigint LANGUAGE plpgsql
 AS $f$ BEGIN INSERT INTO triage_fixture.notified VALUES($1) ON CONFLICT DO NOTHING; RETURN 1; END $f$;
 CREATE FUNCTION triage_fixture.run() RETURNS uuid LANGUAGE plpgsql AS $f$
 DECLARE diagnostic record; diagnostic_event uuid; triage_review jsonb; triage_release boolean:=true;
 BEGIN SELECT * INTO diagnostic FROM triage_fixture.input;
 IF false THEN NULL;
${triageBranch}
 END IF; RETURN diagnostic_event; END $f$;
 DO $check$ DECLARE r uuid:=gen_random_uuid(); o uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid();
  e uuid:=gen_random_uuid(); h text:='sha256:'||repeat('e',64); w text:='work:'||repeat('a',32);
  src text:='https://github.com/example/repo/pull/99'; proof jsonb;
 BEGIN
  proof:=jsonb_build_object('status','EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY','prior_request_id',r,
   'owner_id',o,'shift_id',sh,'original_work_id',w,'source_ref',src,'read_only',true,
   'replay_authorized',false,'execution_authorized',false,'installation_authorized',false,
   'pinned_builder_triage_event_id',e,'pinned_builder_investigation_receipt_sha256',h,'investigation_receipt_sha256',h);
  INSERT INTO triage_fixture.input VALUES(r,o,sh,jsonb_build_object('original_work_id',w,'source_ref',src,
   'builder_failure_triage_proof_sha256',h),e,proof);
  IF triage_fixture.run() IS DISTINCT FROM e OR EXISTS(SELECT 1 FROM triage_fixture.notified)
   THEN RAISE EXCEPTION 'PENDING_TRIAGE_REPLACED_BY_REVIEW'; END IF;
  UPDATE triage_fixture.input SET queued_event=NULL,review=proof||jsonb_build_object('original_work_id','work:'||repeat('b',32));
  PERFORM triage_fixture.run();
  UPDATE triage_fixture.input SET review=proof||jsonb_build_object('investigation_receipt_sha256','sha256:'||repeat('c',64));
  PERFORM triage_fixture.run();
  UPDATE triage_fixture.input SET review=NULL;
  PERFORM triage_fixture.run();
  IF EXISTS(SELECT 1 FROM triage_fixture.notified) THEN RAISE EXCEPTION 'UNQUALIFIED_TRIAGE_REVIEW_NOTIFIED'; END IF;
  UPDATE triage_fixture.input SET review=proof;
  -- Finish the volatile function before taking the readback snapshot.
  IF triage_fixture.run() IS NOT NULL THEN RAISE EXCEPTION 'SAVED_TRIAGE_REQUEUED_AS_WORKER_EVENT'; END IF;
  IF NOT EXISTS(SELECT 1 FROM triage_fixture.notified WHERE request_id=r)
   THEN RAISE EXCEPTION 'SAVED_TRIAGE_DID_NOT_REACH_REVIEW_PREPARATION'; END IF;
  PERFORM triage_fixture.run();
  IF (SELECT count(*) FROM triage_fixture.notified)<>1 THEN RAISE EXCEPTION 'TRIAGE_REVIEW_DUPLICATED'; END IF;
 END $check$;
 ROLLBACK; SELECT 'EXACT_SAVED_TRIAGE_NOTIFIES_EXISTING_REVIEW_PREPARATION';
`;
const triageResult=spawnSync('psql',['-X','-v','ON_ERROR_STOP=1'],{input:triageReleaseTest,encoding:'utf8'});
assert.equal(triageResult.status,0,triageResult.stderr+'\n'+triageResult.stdout);
assert.match(triageResult.stdout,/EXACT_SAVED_TRIAGE_NOTIFIES_EXISTING_REVIEW_PREPARATION/);
console.log('EXACT_SAVED_TRIAGE_NOTIFIES_EXISTING_REVIEW_PREPARATION');
