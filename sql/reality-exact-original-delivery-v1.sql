-- Benchmark candidate. Existing installer/verifier remain responsible for
-- effects and proof. An exact event never supplies owner approval itself.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_general_original_delivery_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_stage text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $binding$
DECLARE x record; g jsonb; action text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_SERVICE_ONLY';END IF;
 action:=CASE p_stage WHEN 'INSTALL' THEN 'INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'
  WHEN 'SETTLE' THEN 'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL' ELSE NULL END;
 IF action IS NULL THEN RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_STAGE_INVALID';END IF;
 SELECT e.owner_id,e.shift_id,e.original_work_id,e.source_ref,e.continuity_head_sha256,e.continuity_revision,
  a.runtime_scope,r.attempt_id,r.approval_receipt_id,r.source_proof_sha256 INTO STRICT x
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.final_loop_resume_conditions_v1 c ON c.owner_id=e.owner_id AND c.shift_id=e.shift_id
  AND c.original_work_id=e.original_work_id AND c.source_ref=e.source_ref AND c.condition_kind=e.signal_kind
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.continuity_revision=e.continuity_revision
  AND c.subscribed_receipt_sha256=e.previous_receipt_sha256 AND c.next_qualified_action=action
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=e.governed_wake_worker_run_id
  AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
  AND w.worker_lease_id=p_lease_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=w.running_release_sha
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.owner_id=e.owner_id AND s.shift_id=e.shift_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 warrant
  ON warrant.owner_id=s.owner_id AND warrant.shift_id=s.shift_id AND warrant.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.governed_original_install_reviews_v1 r ON r.owner_id=e.owner_id AND r.shift_id=e.shift_id
  AND r.original_work_id=e.original_work_id AND r.source_ref=e.source_ref
 JOIN reality_internal.governed_original_install_approvals_v1 approval ON approval.approval_id=r.approval_receipt_id
  AND approval.owner_id=r.owner_id AND approval.shift_id=r.shift_id AND approval.original_work_id=r.original_work_id
  AND approval.attempt_id=r.attempt_id AND approval.candidate_commit_sha=r.candidate_commit_sha
  AND approval.artifact_sha256=r.candidate_artifact_sha256
 WHERE e.event_id=p_event_id AND w.worker_run_id=p_worker_run_id AND e.signal_next_action=action
  AND e.state='SHADOW_PENDING' AND e.governed_wake_request_id IS NOT NULL
  AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.status='STARTED' AND run.finished_at IS NULL
  AND run.started_at>=l.claimed_at AND w.recorded_at>=run.started_at
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND warrant.state='ACTIVE'
  AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND a.state='CLAIMED_ONCE' AND a.capability_key=action AND action=ANY(w.registered_capabilities)
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object(
   'target_environment','CANONICAL_BENCHMARK_PREVIEW','exact_runtime_database_contract_verified',true,
   'exact_original_delivery_stage',p_stage,'owner_id',e.owner_id,'shift_id',e.shift_id,
   'original_work_id',e.original_work_id,'source_ref',e.source_ref,'source_proof_sha256',r.source_proof_sha256,
   'plan_fingerprint',s.plan_fingerprint,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'delivery_evidence_sha256',e.source_receipt_sha256,
   'install_approval_receipt_id',approval.approval_id,'attempt_id',r.attempt_id,
   'candidate_commit_sha',r.candidate_commit_sha,'candidate_artifact_sha256',r.candidate_artifact_sha256,
   'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.claim_id<>a.claim_id
    AND newer.provider_alias_observed_at>=a.provider_alias_observed_at)
 FOR UPDATE OF e,l,a,warrant,r;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(x.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR g->>'owner_id' IS DISTINCT FROM x.owner_id::text OR g->>'shift_id' IS DISTINCT FROM x.shift_id::text
  OR coalesce(g->>'continuity_root_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR g->>'continuity_root_id' IS DISTINCT FROM x.runtime_scope->>'continuity_root_id'
  OR g->>'continuity_head_sha256' IS DISTINCT FROM x.continuity_head_sha256
  OR g->>'revision' IS DISTINCT FROM x.continuity_revision::text
 THEN RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_CONTINUITY_UNVERIFIED';END IF;
 RETURN pg_catalog.jsonb_build_object('owner_id',x.owner_id,'shift_id',x.shift_id,'original_work_id',x.original_work_id,
  'source_ref',x.source_ref,'source_proof_sha256',x.source_proof_sha256,'attempt_id',x.attempt_id,'approval_receipt_id',x.approval_receipt_id);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_SCOPE_UNVERIFIED';
END $binding$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_general_original_delivery_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_general_original_delivery_v1(uuid,uuid,uuid,text) TO service_role;

-- Reuse the audited bodies without altering the historical no-scope entry points.
-- Installation on a different baseline fails closed before any overload exists.
DO $exact_versions$
DECLARE body text;
BEGIN
 body:=pg_catalog.pg_get_functiondef('public.reality_claim_general_original_install_v1(text)'::regprocedure);
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body,'UTF8')),'hex')<>'e612773e2bf9e7e35fd3bfa4a60137bc3a795ad23eb60f68c8da44aa2899cf64' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_BASELINE_CHANGED: reality_claim_general_original_install_v1';END IF;
 body:=pg_catalog.replace(body,$fragment$public.reality_claim_general_original_install_v1(p_expected_head_sha text)$fragment$,$fragment$public.reality_claim_general_original_install_v1(p_expected_head_sha text, p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid)$fragment$);
 body:=pg_catalog.replace(body,'DECLARE ','DECLARE binding jsonb; ');
 body:=pg_catalog.replace(body,$fragment$
BEGIN
$fragment$,$fragment$
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
$fragment$);
 body:=pg_catalog.replace(body,$fragment$ WHERE phase IN ('OWNER_APPROVED','INSTALL_INTENT_FENCED','SOURCE_INSTALLED','DEPLOYMENT_VERIFIED')$fragment$,$fragment$ WHERE owner_id=(binding->>'owner_id')::uuid AND shift_id=(binding->>'shift_id')::uuid
  AND original_work_id=binding->>'original_work_id' AND source_ref=binding->>'source_ref'
  AND source_proof_sha256=binding->>'source_proof_sha256'
  AND attempt_id=(binding->>'attempt_id')::uuid AND approval_receipt_id=(binding->>'approval_receipt_id')::uuid AND phase IN ('OWNER_APPROVED','INSTALL_INTENT_FENCED','SOURCE_INSTALLED','DEPLOYMENT_VERIFIED')$fragment$);
 EXECUTE body;
 EXECUTE 'REVOKE ALL ON FUNCTION public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated';
 EXECUTE 'GRANT EXECUTE ON FUNCTION public.reality_claim_general_original_install_v1(text,uuid,uuid,uuid) TO service_role';
 body:=pg_catalog.pg_get_functiondef('public.reality_read_general_original_install_scope_v1()'::regprocedure);
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body,'UTF8')),'hex')<>'507c29c33ec0ebb4a59a0c08bbc83b1c61a0ad587c23f81ba83c67dfd0d69072' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_BASELINE_CHANGED: reality_read_general_original_install_scope_v1';END IF;
 body:=pg_catalog.replace(body,$fragment$public.reality_read_general_original_install_scope_v1()$fragment$,$fragment$public.reality_read_general_original_install_scope_v1(p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid)$fragment$);
 body:=pg_catalog.replace(body,'DECLARE ','DECLARE binding jsonb; ');
 body:=pg_catalog.replace(body,$fragment$
BEGIN
$fragment$,$fragment$
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
$fragment$);
 body:=pg_catalog.replace(body,$fragment$ WHERE owner_id=(g->>'owner_id')::uuid AND shift_id=(g->>'shift_id')::uuid$fragment$,$fragment$ WHERE owner_id=(binding->>'owner_id')::uuid AND shift_id=(binding->>'shift_id')::uuid
  AND original_work_id=binding->>'original_work_id' AND source_ref=binding->>'source_ref'
  AND source_proof_sha256=binding->>'source_proof_sha256'
  AND attempt_id=(binding->>'attempt_id')::uuid AND approval_receipt_id=(binding->>'approval_receipt_id')::uuid$fragment$);
 EXECUTE body;
 EXECUTE 'REVOKE ALL ON FUNCTION public.reality_read_general_original_install_scope_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated';
 EXECUTE 'GRANT EXECUTE ON FUNCTION public.reality_read_general_original_install_scope_v1(uuid,uuid,uuid) TO service_role';
 body:=pg_catalog.pg_get_functiondef('public.reality_read_general_original_postinstall_scope_v1()'::regprocedure);
 IF pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body,'UTF8')),'hex')<>'075ae4a8347f334551c69a0856312d0bb6cc310c3809cc91ebedb5115617e422' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_BASELINE_CHANGED: reality_read_general_original_postinstall_scope_v1';END IF;
 body:=pg_catalog.replace(body,$fragment$public.reality_read_general_original_postinstall_scope_v1()$fragment$,$fragment$public.reality_read_general_original_postinstall_scope_v1(p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid)$fragment$);
 body:=pg_catalog.replace(body,'DECLARE ','DECLARE binding jsonb; ');
 body:=pg_catalog.replace(body,$fragment$
BEGIN
$fragment$,$fragment$
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'SETTLE');
$fragment$);
 body:=pg_catalog.replace(body,$fragment$ WHERE owner_id=(g->>'owner_id')::uuid AND shift_id=(g->>'shift_id')::uuid$fragment$,$fragment$ WHERE owner_id=(binding->>'owner_id')::uuid AND shift_id=(binding->>'shift_id')::uuid
  AND original_work_id=binding->>'original_work_id' AND source_ref=binding->>'source_ref'
  AND source_proof_sha256=binding->>'source_proof_sha256'
  AND attempt_id=(binding->>'attempt_id')::uuid AND approval_receipt_id=(binding->>'approval_receipt_id')::uuid$fragment$);
 EXECUTE body;
 EXECUTE 'REVOKE ALL ON FUNCTION public.reality_read_general_original_postinstall_scope_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated';
 EXECUTE 'GRANT EXECUTE ON FUNCTION public.reality_read_general_original_postinstall_scope_v1(uuid,uuid,uuid) TO service_role';
END $exact_versions$;

-- Anchor new exact provider observations on the signed event that recorded
-- them. A reused receipt cannot backfill attribution to a different worker.
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN IF NOT EXISTS exact_original_effect_observation_v1 jsonb;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_independent_settlement_v1(p_attempt_id uuid, p_installed_commit_sha text, p_source_blob_sha text, p_original_acceptance_run_id bigint, p_gateway_run_id bigint, p_vercel_status_id bigint, p_vercel_app_check_id bigint, p_vercel_app_id bigint, p_final_evidence_sha256 text, p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $receipt$
DECLARE scope jsonb; receipt jsonb; observation jsonb;
BEGIN
 scope:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'SETTLE');
 IF p_attempt_id IS DISTINCT FROM (scope->>'attempt_id')::uuid THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_SETTLEMENT_ATTEMPT_MISMATCH';END IF;
 receipt:=public.reality_record_general_original_independent_settlement_v1(
  p_attempt_id,p_installed_commit_sha,p_source_blob_sha,p_original_acceptance_run_id,p_gateway_run_id,
  p_vercel_status_id,p_vercel_app_check_id,p_vercel_app_id,p_final_evidence_sha256);
 IF receipt->>'original_work_id' IS DISTINCT FROM scope->>'original_work_id' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_SETTLEMENT_RECEIPT_MISMATCH';END IF;
 IF receipt->>'status'='GENERAL_ORIGINAL_INDEPENDENTLY_SETTLED_WITH_FINAL_RECEIPT' THEN
  IF coalesce(receipt->>'final_receipt_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}pg_catalog.jsonb_build_object(
   'schema','reality-exact-original-effect-observation-v1','stage','INDEPENDENT_SETTLEMENT',
   'event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
   'owner_id',scope->'owner_id','shift_id',scope->'shift_id','original_work_id',scope->'original_work_id',
   'source_ref',scope->'source_ref','attempt_id',scope->'attempt_id','approval_receipt_id',scope->'approval_receipt_id',
   'installed_commit_sha',p_installed_commit_sha,'source_blob_sha',p_source_blob_sha,'final_receipt_id',receipt->'final_receipt_id',
   'final_receipt_sha256',p_final_evidence_sha256,'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.final_loop_resume_events_v1
  SET exact_original_effect_observation_v1=observation||pg_catalog.jsonb_build_object('observation_sha256',
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(observation),'UTF8')),'hex'))
  WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
   AND exact_original_effect_observation_v1 IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_ORIGINAL_SIGNED_SETTLEMENT_OBSERVATION_UNVERIFIED';END IF;
 END IF;
 RETURN receipt;
END $receipt$;
REVOKE ALL ON FUNCTION public.reality_record_general_original_independent_settlement_v1(uuid,text,text,bigint,bigint,bigint,bigint,bigint,text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_general_original_independent_settlement_v1(uuid,text,text,bigint,bigint,bigint,bigint,bigint,text,uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_installed_source_v1(
 p_attempt_id uuid,p_installed_commit_sha text,p_source_blob_sha text,p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $installed$
DECLARE scope jsonb; receipt jsonb; observation jsonb; fresh boolean;
BEGIN
 scope:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
 IF p_attempt_id IS DISTINCT FROM (scope->>'attempt_id')::uuid THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_INSTALL_ATTEMPT_MISMATCH';END IF;
 SELECT r.phase='INSTALL_INTENT_FENCED' AND r.installed_commit_sha IS NULL INTO fresh
 FROM reality_internal.governed_original_install_reviews_v1 r WHERE r.attempt_id=p_attempt_id;
 receipt:=public.reality_record_general_original_installed_source_v1(p_attempt_id,p_installed_commit_sha,p_source_blob_sha);
 IF receipt->>'original_work_id' IS DISTINCT FROM scope->>'original_work_id' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_INSTALL_RECEIPT_MISMATCH';END IF;
 IF fresh AND receipt @> '{"status":"GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT","source_installed":true,"original_job_completed":false,"production_changed":false}'::jsonb THEN
  observation:=pg_catalog.jsonb_build_object(
   'schema','reality-exact-original-effect-observation-v1','stage','INSTALLED_SOURCE',
   'event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
   'owner_id',scope->'owner_id','shift_id',scope->'shift_id','original_work_id',scope->'original_work_id',
   'source_ref',scope->'source_ref','attempt_id',scope->'attempt_id','approval_receipt_id',scope->'approval_receipt_id',
   'installed_commit_sha',p_installed_commit_sha,'source_blob_sha',p_source_blob_sha,
   'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.final_loop_resume_events_v1
  SET exact_original_effect_observation_v1=observation||pg_catalog.jsonb_build_object('observation_sha256',
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(observation),'UTF8')),'hex'))
  WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
   AND exact_original_effect_observation_v1 IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_ORIGINAL_SIGNED_INSTALL_OBSERVATION_UNVERIFIED';END IF;
 END IF;
 RETURN receipt;
END $installed$;
REVOKE ALL ON FUNCTION public.reality_record_general_original_installed_source_v1(uuid,text,text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_general_original_installed_source_v1(uuid,text,text,uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_fenced_recovery_v1(
 p_attempt_id uuid,p_observed_branch_head text,p_evidence_sha256 text,p_finding text,
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $diagnosis$
DECLARE binding jsonb; receipt jsonb;
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
 IF p_attempt_id IS DISTINCT FROM (binding->>'attempt_id')::uuid THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_RECOVERY_ATTEMPT_MISMATCH';END IF;
 receipt:=public.reality_record_general_original_fenced_recovery_v1(
  p_attempt_id,p_observed_branch_head,p_evidence_sha256,p_finding);
 IF receipt->>'original_work_id' IS DISTINCT FROM binding->>'original_work_id' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_RECOVERY_RECEIPT_MISMATCH';END IF;
 RETURN receipt;
END $diagnosis$;
REVOKE ALL ON FUNCTION public.reality_record_general_original_fenced_recovery_v1(uuid,text,text,text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_general_original_fenced_recovery_v1(uuid,text,text,text,uuid,uuid,uuid) TO service_role;

-- #307's return starts from durable proof, not a response from a worker.
-- This read-only handoff has no permission to mint a final receipt or append
-- a Continuity transition. The existing verifier/return path owns those.
CREATE OR REPLACE FUNCTION public.reality_read_exact_general_original_final_receipt_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_id uuid,p_evidence_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $return$
DECLARE binding jsonb; f record;
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'SETTLE');
 SELECT x.* INTO STRICT f
 FROM reality_internal.governed_original_independent_final_receipts_v1 x
 JOIN reality_internal.governed_original_install_reviews_v1 r
  ON r.original_work_id=x.original_work_id AND r.owner_id=x.owner_id AND r.shift_id=x.shift_id
  AND r.attempt_id=x.attempt_id AND r.approval_receipt_id=x.approval_receipt_id
  AND r.original_final_receipt_id=x.receipt_id AND r.phase='ORIGINAL_SETTLED'
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.owner_id=x.owner_id AND j.shift_id=x.shift_id AND j.original_work_id=x.original_work_id
  AND j.original_settlement_receipt_ref='supabase:governed_original_independent_final_receipts_v1:'||x.receipt_id::text
 WHERE x.receipt_id=p_receipt_id AND (p_evidence_sha256 IS NULL OR x.final_evidence_sha256=p_evidence_sha256)
  AND x.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
  AND x.outcome='SUCCEEDED' AND x.production_changed IS FALSE
  AND x.owner_id=(binding->>'owner_id')::uuid AND x.shift_id=(binding->>'shift_id')::uuid
  AND x.original_work_id=binding->>'original_work_id' AND x.source_ref=binding->>'source_ref'
  AND x.source_proof_sha256=binding->>'source_proof_sha256'
  AND x.attempt_id=(binding->>'attempt_id')::uuid AND x.approval_receipt_id=(binding->>'approval_receipt_id')::uuid;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN',
  'owner_id',f.owner_id,'shift_id',f.shift_id,'original_work_id',f.original_work_id,'source_ref',f.source_ref,
  'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
  'installed_commit_sha',f.installed_commit_sha,'installed_source_blob_sha',f.installed_source_blob_sha,
  'attempt_id',f.attempt_id,'approval_receipt_id',f.approval_receipt_id,'source_proof_sha256',f.source_proof_sha256,
  'original_job_completed',true,'read_only',true,
  'continuity_return_committed',false,'execution_authorized',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
 RETURN '{"status":"EXACT_GENERAL_FINAL_RECEIPT_CONTINUITY_READBACK_UNVERIFIED","read_only":true,"continuity_return_committed":false,"execution_authorized":false,"production_changed":false}'::jsonb;
END $return$;
REVOKE ALL ON FUNCTION public.reality_read_exact_general_original_final_receipt_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_general_original_final_receipt_v1(uuid,uuid,uuid,uuid,text) TO service_role;

-- Reuse the canonical return lock, lineage format and transformation
-- receipt contract used by #307. This is an independently settled
-- engineering original, not a published PR parent or a new effect.
CREATE OR REPLACE FUNCTION public.reality_reconcile_exact_general_original_universe_return_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_id uuid,p_evidence_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $exact_return$
DECLARE proof jsonb; guard jsonb; tail record; receipt_event uuid; prior_count integer;
 root_id uuid; owner_key uuid; shift_key uuid; now_at timestamptz; iso text; payload_json jsonb;
 refs jsonb; provenance_json jsonb; basis jsonb; appended boolean:=false; run_event uuid;
 install_observation jsonb; settle_observation jsonb; expected_identity jsonb; experience jsonb;
 source_fact_id uuid; source_fact_hash text;
BEGIN
 IF coalesce(p_evidence_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'EXACT_GENERAL_RETURN_RECEIPT_DIGEST_REQUIRED';END IF;
 proof:=public.reality_read_exact_general_original_final_receipt_v1(
  p_event_id,p_worker_run_id,p_lease_id,p_receipt_id,p_evidence_sha256);
 IF proof->>'status' IS DISTINCT FROM 'EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN'
  OR proof->>'original_job_completed' IS DISTINCT FROM 'true'
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_DURABLE_RECEIPT_REQUIRED';END IF;
 owner_key:=(proof->>'owner_id')::uuid;shift_key:=(proof->>'shift_id')::uuid;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(shift_key);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR guard->>'owner_id' IS DISTINCT FROM owner_key::text OR guard->>'shift_id' IS DISTINCT FROM shift_key::text
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_CANONICAL_SCOPE_UNVERIFIED';END IF;
 root_id:=(guard->>'continuity_root_id')::uuid;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('reality:canonical-continuity-return:'||root_id::text,0));
 SELECT e.event_id,e.worldline_id,e.lineage_hash,e.assertion_time INTO STRICT tail
 FROM public.universe_events e
 WHERE e.continuity_root_id=root_id AND e.payload->>'owner_id'=owner_key::text
  AND e.payload->>'shift_id'=shift_key::text
 ORDER BY e.assertion_time DESC,e.event_id DESC LIMIT 1 FOR UPDATE;
 IF tail.worldline_id IS NULL OR 'sha256:'||tail.lineage_hash IS DISTINCT FROM guard->>'continuity_head_sha256'
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_HEAD_CHANGED';END IF;
 SELECT count(*)::integer,min(e.event_id::text)::uuid INTO prior_count,receipt_event
 FROM public.universe_events e
 WHERE e.continuity_root_id=root_id AND e.worldline_id=tail.worldline_id
  AND e.entity_type='reality_final_loop_verified_general_original_return_v1'
  AND e.payload->>'final_receipt_id'=p_receipt_id::text;
 IF prior_count>1 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_MULTIPLE_EXISTING';END IF;
 IF prior_count=1 AND NOT EXISTS(
  SELECT 1 FROM public.universe_events e WHERE e.event_id=receipt_event
   AND e.event_kind='OUTCOME' AND e.epistemic_status='VERIFIED'
   AND e.payload @> pg_catalog.jsonb_build_object('owner_id',owner_key,'shift_id',shift_key,
    'original_work_id',proof->>'original_work_id','source_ref',proof->>'source_ref',
    'final_receipt_sha256',p_evidence_sha256,'original_job_completed',true,'effect_executed_by_this_return',false)
   AND e.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    public.reality_continuity_canonical_json_v1(e.payload),'UTF8')),'hex'))
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_EXISTING_RECEIPT_MISMATCH';END IF;
 IF prior_count=0 THEN
  receipt_event:=pg_catalog.gen_random_uuid();
  now_at:=greatest(pg_catalog.clock_timestamp(),tail.assertion_time+interval '1 millisecond');
  iso:=pg_catalog.to_char(now_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
  -- New learning must derive from fresh, independently recorded effects,
  -- not a historical final receipt adopted by this reconciliation worker.
  expected_identity:=pg_catalog.jsonb_build_object(
   'schema','reality-exact-original-effect-observation-v1','owner_id',owner_key,'shift_id',shift_key,
   'original_work_id',proof->'original_work_id','source_ref',proof->'source_ref',
   'attempt_id',proof->'attempt_id','approval_receipt_id',proof->'approval_receipt_id',
   'installed_commit_sha',proof->'installed_commit_sha','source_blob_sha',proof->'installed_source_blob_sha',
   'execution_authorized',false,'production_changed',false);
  SELECT e.exact_original_effect_observation_v1 INTO settle_observation
  FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.event_id=p_event_id AND e.state='SHADOW_PENDING' AND e.governed_wake_worker_run_id=p_worker_run_id
   AND e.exact_original_effect_observation_v1 @> (expected_identity||pg_catalog.jsonb_build_object(
    'stage','INDEPENDENT_SETTLEMENT','event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
    'final_receipt_id',p_receipt_id,'final_receipt_sha256',p_evidence_sha256))
   AND e.exact_original_effect_observation_v1->>'observation_sha256'='sha256:'||
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(
     e.exact_original_effect_observation_v1-'observation_sha256'),'UTF8')),'hex');
  IF settle_observation IS NOT NULL AND
     pg_catalog.to_regprocedure('reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text)') IS NOT NULL THEN
   WITH RECURSIVE ancestry AS (
    SELECT e.event_id,e.parent_event_id,e.lineage_hash,e.provenance,ARRAY[e.event_id] seen
    FROM public.universe_events e WHERE e.event_id=tail.event_id
    UNION ALL
    SELECT e.event_id,e.parent_event_id,e.lineage_hash,e.provenance,a.seen||e.event_id
    FROM ancestry a JOIN public.universe_events e ON e.event_id=a.parent_event_id
     AND e.continuity_root_id=root_id AND e.worldline_id=tail.worldline_id
     AND e.lineage_hash=a.provenance#>>'{continuity_spine,prior_lineage_hash}'
    WHERE NOT e.event_id=ANY(a.seen) AND pg_catalog.cardinality(a.seen)<1024
   )
   SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(e.exact_original_effect_observation_v1)->0 END INTO install_observation
   FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=e.governed_wake_worker_run_id
    AND r.status='COMPLETED' AND r.finished_at IS NOT NULL
   JOIN reality_internal.signed_worker_actual_runs_v1 v ON v.run_id=p_worker_run_id AND v.status='STARTED'
    AND v.started_at>=r.finished_at
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
    AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
    AND 'INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'=ANY(w.registered_capabilities)
   WHERE e.owner_id=owner_key AND e.shift_id=shift_key AND e.original_work_id=proof->>'original_work_id'
    AND e.source_ref=proof->>'source_ref' AND e.signal_next_action='INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'
    AND e.governed_wake_worker_run_id<>p_worker_run_id AND w.worker_lease_id<>p_lease_id
    AND EXISTS(SELECT 1 FROM ancestry a WHERE 'sha256:'||a.lineage_hash=e.continuity_head_sha256)
    AND e.exact_original_effect_observation_v1 @> (expected_identity||pg_catalog.jsonb_build_object(
     'stage','INSTALLED_SOURCE','event_id',e.event_id,'worker_run_id',r.run_id,'lease_id',w.worker_lease_id))
    AND e.exact_original_effect_observation_v1->>'observation_sha256'='sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(
      e.exact_original_effect_observation_v1-'observation_sha256'),'UTF8')),'hex');
  END IF;
  IF install_observation IS NOT NULL THEN
   -- Persist the independent source fact first; the existing Learning
   -- Chain return is its distinct canonical successor, not a renamed fact.
   source_fact_id:=pg_catalog.gen_random_uuid();
   payload_json:=expected_identity||pg_catalog.jsonb_build_object(
    'schema','reality-exact-original-independent-source-outcome-v1','original_job_completed',true,
    'independent_outcome_verified',true,'final_receipt_id',p_receipt_id,'final_receipt_sha256',p_evidence_sha256,
    'install_observation',install_observation,'independent_settlement_observation',settle_observation);
   refs:=pg_catalog.jsonb_build_array(proof->>'source_ref',p_evidence_sha256,
    install_observation->>'observation_sha256',settle_observation->>'observation_sha256');
   provenance_json:=pg_catalog.jsonb_build_object('source','EXACT_SIGNED_INDEPENDENT_ORIGINAL_SETTLEMENT_FACT',
    'principal_id',owner_key,'worker_run_id',p_worker_run_id,
    'continuity_spine',pg_catalog.jsonb_build_object('version','reality-continuity-spine-v2.1',
     'source_event_id',tail.event_id::text,'prior_lineage_hash',tail.lineage_hash,'transformation_receipt_id',p_receipt_id::text));
   basis:=pg_catalog.jsonb_build_object('spine_version','reality-continuity-spine-v2.1',
    'continuity_root_id',root_id::text,'worldline_id',tail.worldline_id::text,
    'parent_event_id',tail.event_id,'prior_lineage_hash',tail.lineage_hash,'stage','OUTCOME','entity_id',p_receipt_id::text,
    'evidence_refs',refs,'transformation_receipt_id',p_receipt_id::text,'effective_time',iso,'assertion_time',iso,
    'epistemic_status','VERIFIED','payload',payload_json,'provenance',provenance_json);
   source_fact_hash:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(basis),'UTF8')),'hex');
   INSERT INTO public.universe_events(event_id,event_kind,entity_type,entity_id,continuity_root_id,worldline_id,parent_event_id,
    effective_time,assertion_time,epistemic_status,payload,evidence_refs,provenance,content_hash,lineage_hash)
   VALUES(source_fact_id,'OUTCOME','reality_exact_general_original_independent_source_outcome_v1',p_receipt_id,root_id,tail.worldline_id,
    tail.event_id,now_at,now_at,'VERIFIED',payload_json,refs,provenance_json,
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(payload_json),'UTF8')),'hex'),source_fact_hash);
   tail.event_id:=source_fact_id;tail.lineage_hash:=source_fact_hash;
   now_at:=greatest(pg_catalog.clock_timestamp(),now_at+interval '1 millisecond');
   iso:=pg_catalog.to_char(now_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
   experience:=pg_catalog.jsonb_build_object('schema','reality-final-loop-verified-experience-v1',
    'owner_id',owner_key,'shift_id',shift_key,'original_work_id',proof->'original_work_id','source_ref',proof->'source_ref',
    'source_outcome_event_id',source_fact_id,'parent_settlement_receipt_id',p_receipt_id,
    'independent_verifier_worker_run_id',p_worker_run_id,'observation','ORIGINAL_INDEPENDENTLY_SETTLED',
    'verification_status','VERIFIED','result','SUCCESS','expected',true,'policy_mutation_authorized',false,
    'capability_improvement_measured',false,'execution_authorized',false,'production_changed',false);
  END IF;
  payload_json:=pg_catalog.jsonb_build_object(
   'schema','reality-final-loop-verified-general-original-return-v1','owner_id',owner_key,'shift_id',shift_key,
   'original_work_id',proof->>'original_work_id','source_ref',proof->>'source_ref','final_receipt_id',p_receipt_id,
   'final_receipt_sha256',p_evidence_sha256,'installed_commit_sha',proof->>'installed_commit_sha',
   'independent_outcome_verified',true,'original_job_completed',true,
   'effect_executed_by_this_return',false,'new_authority_granted',false,'production_changed',false);
  refs:=pg_catalog.jsonb_build_array('supabase:governed_original_independent_final_receipts_v1:'||p_receipt_id::text,
   proof->>'source_ref',p_evidence_sha256);
  IF experience IS NOT NULL THEN
   payload_json:=payload_json||pg_catalog.jsonb_build_object('verified_experience',experience,'learning_chain',
    reality_internal.build_verified_settlement_learning_v1(experience,receipt_event,root_id,tail.worldline_id,tail.lineage_hash));
   refs:=refs||pg_catalog.jsonb_build_array('universe-event:'||source_fact_id::text);
  END IF;
  provenance_json:=pg_catalog.jsonb_build_object('source','INDEPENDENT_GENERAL_SETTLEMENT_TO_CANONICAL_CONTINUITY',
   'principal_id',owner_key,'worker_run_id',p_worker_run_id,
   'continuity_spine',pg_catalog.jsonb_build_object('version','reality-continuity-spine-v2.1',
    'source_event_id',tail.event_id::text,'prior_lineage_hash',tail.lineage_hash,'transformation_receipt_id',p_receipt_id::text));
  basis:=pg_catalog.jsonb_build_object('spine_version','reality-continuity-spine-v2.1',
   'continuity_root_id',root_id::text,'worldline_id',tail.worldline_id::text,
   'parent_event_id',tail.event_id,'prior_lineage_hash',tail.lineage_hash,'stage','OUTCOME','entity_id',p_receipt_id::text,
   'evidence_refs',refs,'transformation_receipt_id',p_receipt_id::text,'effective_time',iso,'assertion_time',iso,
   'epistemic_status','VERIFIED','payload',payload_json,'provenance',provenance_json);
  INSERT INTO public.universe_events(event_id,event_kind,entity_type,entity_id,continuity_root_id,worldline_id,parent_event_id,
   effective_time,assertion_time,epistemic_status,payload,evidence_refs,provenance,content_hash,lineage_hash)
  VALUES(receipt_event,'OUTCOME','reality_final_loop_verified_general_original_return_v1',p_receipt_id,root_id,tail.worldline_id,
   tail.event_id,now_at,now_at,'VERIFIED',payload_json,refs,provenance_json,
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(payload_json),'UTF8')),'hex'),
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(basis),'UTF8')),'hex'));
  appended:=true;
 END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
 RETURNING event_id INTO run_event;
 IF run_event IS NULL THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_WAKE_DRIFT';END IF;
 RETURN proof||pg_catalog.jsonb_build_object(
  'status',CASE WHEN appended THEN 'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED' ELSE 'EXACT_GENERAL_ORIGINAL_RETURN_ALREADY_PRESENT' END,
  'continuity_return_committed',true,'return_appended',appended,'universe_return_event_id',receipt_event,
  'continuity_root_id',root_id,'new_effect_executed',false,'new_authority_granted',false);
END $exact_return$;
REVOKE ALL ON FUNCTION public.reality_reconcile_exact_general_original_universe_return_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_exact_general_original_universe_return_v1(uuid,uuid,uuid,uuid,text) TO service_role;

-- Read the native engineering settlement from the same current Universe
-- ancestry as other terminal returns. This is not a release or replay grant.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(
 p_owner uuid,p_shift uuid,p_work text,p_source text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $qualification_return$
DECLARE g jsonb; proof jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_owner IS NULL OR p_shift IS NULL
  OR coalesce(p_work,'')!~'^work:[a-f0-9]{32}$' OR coalesce(p_source,'')=''
 THEN RETURN NULL;END IF;
 -- Read the governing envelope without calling the guard: the guard
 -- itself also consumes this typed terminal receipt.
 g:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
  'owner_id',p_owner,'shift_id',p_shift,'read_only',true,'independent_owner_scope_verified',true,'execution_authorized',false),false)
  OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'jobs') j
   WHERE j @> pg_catalog.jsonb_build_object('original_work_id',p_work,'source_ref',p_source,'independent_source_proof_verified',true))<>1
  OR coalesce(g->>'continuity_root_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR coalesce(g->>'continuity_head_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(g->>'revision','')!~'^[1-9][0-9]{0,14}$'
 THEN RETURN NULL;END IF;
 WITH RECURSIVE ancestry AS (
  SELECT u.*,ARRAY[u.event_id] AS seen FROM public.universe_events u
  WHERE u.continuity_root_id=(g->>'continuity_root_id')::uuid
   AND u.lineage_hash=substring(g->>'continuity_head_sha256' from 8)
   AND u.payload @> pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift)
  UNION ALL
  SELECT u.*,a.seen||u.event_id FROM ancestry a JOIN public.universe_events u
   ON u.event_id=a.parent_event_id AND u.continuity_root_id=a.continuity_root_id AND u.worldline_id=a.worldline_id
    AND u.lineage_hash=a.provenance#>>'{continuity_spine,prior_lineage_hash}'
   WHERE u.payload @> pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift)
    AND NOT u.event_id=ANY(a.seen) AND pg_catalog.cardinality(a.seen)<1024
 )
 SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'receipt_kind','INDEPENDENT_GENERAL_ORIGINAL_FINAL_RECEIPT',
  'owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
  'continuity_root_id',g->>'continuity_root_id','continuity_head_sha256',g->>'continuity_head_sha256',
  'continuity_revision',(g->>'revision')::bigint,'universe_return_event_id',u.event_id,
  'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
  'source_proof_sha256',f.source_proof_sha256,
  'return_lineage_sha256','sha256:'||u.lineage_hash,'return_content_sha256','sha256:'||u.content_hash,
  'next_action','RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY','read_only',true,'execution_authorized',false,
  'replay_authorized',false,'production_changed',false)||
  CASE WHEN learning.anchor IS NOT NULL THEN pg_catalog.jsonb_build_object(
   'verified_experience',u.payload->'verified_experience','verified_experience_anchor',learning.anchor)
  ELSE '{}'::jsonb END)->0 END INTO proof
 FROM ancestry u
 JOIN reality_internal.governed_original_independent_final_receipts_v1 f
  ON f.receipt_id=u.entity_id AND f.owner_id=p_owner AND f.shift_id=p_shift
   AND f.original_work_id=p_work AND f.source_ref=p_source AND f.outcome='SUCCEEDED' AND f.production_changed IS FALSE
   AND f.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.governed_original_install_reviews_v1 r
  ON r.original_work_id=f.original_work_id AND r.shift_id=f.shift_id AND r.owner_id=f.owner_id
   AND r.source_ref=f.source_ref AND r.source_proof_sha256=f.source_proof_sha256
   AND r.attempt_id=f.attempt_id AND r.approval_receipt_id=f.approval_receipt_id
   AND r.original_final_receipt_id=f.receipt_id AND r.phase='ORIGINAL_SETTLED'
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.original_work_id=f.original_work_id AND j.owner_id=f.owner_id AND j.shift_id=f.shift_id
   AND j.original_settlement_receipt_ref='supabase:governed_original_independent_final_receipts_v1:'||f.receipt_id::text
 LEFT JOIN LATERAL (
  SELECT pg_catalog.jsonb_build_object(
   'schema','reality-verified-experience-anchor-v1','owner_id',p_owner,'shift_id',p_shift,
   'original_work_id',p_work,'source_ref',p_source,'source_outcome_event_id',origin.event_id,
   'parent_settlement_receipt_id',f.receipt_id,'independent_verifier_worker_run_id',v.run_id,
   'return_event_id',u.event_id,'parent_event_id',u.parent_event_id,'continuity_root_id',u.continuity_root_id,
   'worldline_id',u.worldline_id,'content_sha256','sha256:'||u.content_hash,'lineage_sha256','sha256:'||u.lineage_hash,
   'prior_lineage_sha256','sha256:'||origin.lineage_hash,'stored_learning',u.payload->'learning_chain',
   'assertion_time',pg_catalog.to_char(u.assertion_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'effective_time',pg_catalog.to_char(u.effective_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'read_only',true,'execution_authorized',false,'policy_mutation_authorized',false) anchor
  FROM ancestry origin
  JOIN reality_internal.signed_worker_actual_runs_v1 v ON v.run_id::text=origin.payload#>>'{independent_settlement_observation,worker_run_id}'
   AND v.status='COMPLETED' AND v.finished_at>=u.assertion_time
  WHERE origin.event_id=u.parent_event_id AND origin.entity_type='reality_exact_general_original_independent_source_outcome_v1'
   AND origin.event_kind='OUTCOME' AND origin.epistemic_status='VERIFIED'
   AND origin.payload @> pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
    'attempt_id',f.attempt_id,'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
    'installed_commit_sha',f.installed_commit_sha,'source_blob_sha',f.installed_source_blob_sha,'independent_outcome_verified',true)
   AND origin.payload#>>'{install_observation,worker_run_id}'<>v.run_id::text
   AND origin.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    public.reality_continuity_canonical_json_v1(origin.payload),'UTF8')),'hex')
   AND u.payload->'verified_experience' @> pg_catalog.jsonb_build_object(
    'owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
    'source_outcome_event_id',origin.event_id,'parent_settlement_receipt_id',f.receipt_id,'independent_verifier_worker_run_id',v.run_id)
   AND CASE WHEN pg_catalog.to_regprocedure('reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text)') IS NOT NULL
     AND u.payload ? 'learning_chain' THEN u.payload->'learning_chain'=reality_internal.build_verified_settlement_learning_v1(
     u.payload->'verified_experience',u.event_id,u.continuity_root_id,u.worldline_id,origin.lineage_hash) ELSE false END
 ) learning ON true
 WHERE u.entity_type='reality_final_loop_verified_general_original_return_v1'
  AND u.event_kind='OUTCOME' AND u.epistemic_status='VERIFIED'
  AND u.payload @> pg_catalog.jsonb_build_object('original_work_id',p_work,'source_ref',p_source,
   'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,'installed_commit_sha',f.installed_commit_sha,
   'independent_outcome_verified',true,'original_job_completed',true,'new_authority_granted',false,
   'effect_executed_by_this_return',false,'production_changed',false)
  AND u.provenance#>>'{continuity_spine,transformation_receipt_id}'=f.receipt_id::text
  AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
  AND u.lineage_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(pg_catalog.jsonb_build_object(
    'spine_version','reality-continuity-spine-v2.1','continuity_root_id',u.continuity_root_id::text,
    'worldline_id',u.worldline_id::text,'parent_event_id',u.parent_event_id,
    'prior_lineage_hash',u.provenance#>>'{continuity_spine,prior_lineage_hash}','stage','OUTCOME','entity_id',f.receipt_id::text,
    'evidence_refs',u.evidence_refs,'transformation_receipt_id',f.receipt_id::text,
    'effective_time',pg_catalog.to_char(u.effective_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'assertion_time',pg_catalog.to_char(u.assertion_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'epistemic_status','VERIFIED','payload',u.payload,'provenance',u.provenance
   )),'UTF8')),'hex');
 RETURN proof;
END $qualification_return$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text) TO service_role;


-- Re-observe a settled result on the current canonical worldline before
-- the original signed worker can acknowledge its wake as complete.
-- This calls the same read-only receipt verifier used by the qualifier.
CREATE OR REPLACE FUNCTION public.reality_read_signed_original_worker_continuity_return_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_id uuid,p_receipt_sha256 text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $worker_continuity_return$
DECLARE e record; verified jsonb;
BEGIN
 IF current_user<>'service_role' OR p_receipt_id IS NULL OR coalesce(p_receipt_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL;END IF;
 SELECT ev.*,a.runtime_scope INTO STRICT e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id=p_worker_run_id AND w.worker_lease_id=p_lease_id
  AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND 'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l
  ON l.claim_id=p_lease_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.statement_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 r
  ON r.run_id=w.worker_run_id AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_worker_release_approvals_v1 a
  ON a.claim_id=w.release_claim_id AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id
  AND a.release_sha=w.running_release_sha AND a.state='CLAIMED_ONCE' AND a.capability_key=ev.signal_next_action
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 WHERE ev.event_id=p_event_id AND ev.governed_wake_worker_run_id=r.run_id AND ev.state='SHADOW_OBSERVED'
  AND ev.signal_next_action='VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('exact_original_delivery_stage','SETTLE',
   'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
   'continuity_revision',ev.continuity_revision,'continuity_head_sha256',ev.continuity_head_sha256)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.claim_id<>a.claim_id
    AND newer.provider_alias_observed_at>=a.provider_alias_observed_at);
 verified:=reality_internal.read_exact_general_original_return_for_qualification_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref);
 IF NOT coalesce(verified @> pg_catalog.jsonb_build_object('status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'final_receipt_id',p_receipt_id,'final_receipt_sha256',p_receipt_sha256,'continuity_root_id',e.runtime_scope->>'continuity_root_id',
  'execution_authorized',false,'replay_authorized',false),false)
  OR (verified->>'continuity_revision')::bigint<e.continuity_revision
  OR ((verified->>'continuity_revision')::bigint=e.continuity_revision
   AND verified->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256)
 THEN RETURN NULL;END IF;
 RETURN verified||pg_catalog.jsonb_build_object('worker_event_id',p_event_id,'worker_run_id',p_worker_run_id);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $worker_continuity_return$;
REVOKE ALL ON FUNCTION public.reality_read_signed_original_worker_continuity_return_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_signed_original_worker_continuity_return_v1(uuid,uuid,uuid,uuid,text) TO service_role;

   OR receipt->>'final_receipt_sha256' IS DISTINCT FROM p_final_evidence_sha256
  THEN RAISE EXCEPTION 'EXACT_ORIGINAL_SIGNED_SETTLEMENT_RECEIPT_REQUIRED';END IF;
  observation:=pg_catalog.jsonb_build_object(
   'schema','reality-exact-original-effect-observation-v1','stage','INDEPENDENT_SETTLEMENT',
   'event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
   'owner_id',scope->'owner_id','shift_id',scope->'shift_id','original_work_id',scope->'original_work_id',
   'source_ref',scope->'source_ref','attempt_id',scope->'attempt_id','approval_receipt_id',scope->'approval_receipt_id',
   'installed_commit_sha',p_installed_commit_sha,'source_blob_sha',p_source_blob_sha,'final_receipt_id',receipt->'final_receipt_id',
   'final_receipt_sha256',p_final_evidence_sha256,'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.final_loop_resume_events_v1
  SET exact_original_effect_observation_v1=observation||pg_catalog.jsonb_build_object('observation_sha256',
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(observation),'UTF8')),'hex'))
  WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
   AND exact_original_effect_observation_v1 IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_ORIGINAL_SIGNED_SETTLEMENT_OBSERVATION_UNVERIFIED';END IF;
 END IF;
 RETURN receipt;
END $receipt$;
REVOKE ALL ON FUNCTION public.reality_record_general_original_independent_settlement_v1(uuid,text,text,bigint,bigint,bigint,bigint,bigint,text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_general_original_independent_settlement_v1(uuid,text,text,bigint,bigint,bigint,bigint,bigint,text,uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_installed_source_v1(
 p_attempt_id uuid,p_installed_commit_sha text,p_source_blob_sha text,p_event_id uuid, p_worker_run_id uuid, p_lease_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $installed$
DECLARE scope jsonb; receipt jsonb; observation jsonb; fresh boolean;
BEGIN
 scope:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
 IF p_attempt_id IS DISTINCT FROM (scope->>'attempt_id')::uuid THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_INSTALL_ATTEMPT_MISMATCH';END IF;
 SELECT r.phase='INSTALL_INTENT_FENCED' AND r.installed_commit_sha IS NULL INTO fresh
 FROM reality_internal.governed_original_install_reviews_v1 r WHERE r.attempt_id=p_attempt_id;
 receipt:=public.reality_record_general_original_installed_source_v1(p_attempt_id,p_installed_commit_sha,p_source_blob_sha);
 IF receipt->>'original_work_id' IS DISTINCT FROM scope->>'original_work_id' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_INSTALL_RECEIPT_MISMATCH';END IF;
 IF fresh AND receipt @> '{"status":"GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT","source_installed":true,"original_job_completed":false,"production_changed":false}'::jsonb THEN
  observation:=pg_catalog.jsonb_build_object(
   'schema','reality-exact-original-effect-observation-v1','stage','INSTALLED_SOURCE',
   'event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
   'owner_id',scope->'owner_id','shift_id',scope->'shift_id','original_work_id',scope->'original_work_id',
   'source_ref',scope->'source_ref','attempt_id',scope->'attempt_id','approval_receipt_id',scope->'approval_receipt_id',
   'installed_commit_sha',p_installed_commit_sha,'source_blob_sha',p_source_blob_sha,
   'execution_authorized',false,'production_changed',false);
  UPDATE reality_internal.final_loop_resume_events_v1
  SET exact_original_effect_observation_v1=observation||pg_catalog.jsonb_build_object('observation_sha256',
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(observation),'UTF8')),'hex'))
  WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
   AND exact_original_effect_observation_v1 IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_ORIGINAL_SIGNED_INSTALL_OBSERVATION_UNVERIFIED';END IF;
 END IF;
 RETURN receipt;
END $installed$;
REVOKE ALL ON FUNCTION public.reality_record_general_original_installed_source_v1(uuid,text,text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_general_original_installed_source_v1(uuid,text,text,uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_record_general_original_fenced_recovery_v1(
 p_attempt_id uuid,p_observed_branch_head text,p_evidence_sha256 text,p_finding text,
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $diagnosis$
DECLARE binding jsonb; receipt jsonb;
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'INSTALL');
 IF p_attempt_id IS DISTINCT FROM (binding->>'attempt_id')::uuid THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_RECOVERY_ATTEMPT_MISMATCH';END IF;
 receipt:=public.reality_record_general_original_fenced_recovery_v1(
  p_attempt_id,p_observed_branch_head,p_evidence_sha256,p_finding);
 IF receipt->>'original_work_id' IS DISTINCT FROM binding->>'original_work_id' THEN
  RAISE EXCEPTION 'EXACT_ORIGINAL_DELIVERY_RECOVERY_RECEIPT_MISMATCH';END IF;
 RETURN receipt;
END $diagnosis$;
REVOKE ALL ON FUNCTION public.reality_record_general_original_fenced_recovery_v1(uuid,text,text,text,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_general_original_fenced_recovery_v1(uuid,text,text,text,uuid,uuid,uuid) TO service_role;

-- #307's return starts from durable proof, not a response from a worker.
-- This read-only handoff has no permission to mint a final receipt or append
-- a Continuity transition. The existing verifier/return path owns those.
CREATE OR REPLACE FUNCTION public.reality_read_exact_general_original_final_receipt_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_id uuid,p_evidence_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $return$
DECLARE binding jsonb; f record;
BEGIN
 binding:=reality_internal.read_exact_general_original_delivery_v1(p_event_id,p_worker_run_id,p_lease_id,'SETTLE');
 SELECT x.* INTO STRICT f
 FROM reality_internal.governed_original_independent_final_receipts_v1 x
 JOIN reality_internal.governed_original_install_reviews_v1 r
  ON r.original_work_id=x.original_work_id AND r.owner_id=x.owner_id AND r.shift_id=x.shift_id
  AND r.attempt_id=x.attempt_id AND r.approval_receipt_id=x.approval_receipt_id
  AND r.original_final_receipt_id=x.receipt_id AND r.phase='ORIGINAL_SETTLED'
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.owner_id=x.owner_id AND j.shift_id=x.shift_id AND j.original_work_id=x.original_work_id
  AND j.original_settlement_receipt_ref='supabase:governed_original_independent_final_receipts_v1:'||x.receipt_id::text
 WHERE x.receipt_id=p_receipt_id AND (p_evidence_sha256 IS NULL OR x.final_evidence_sha256=p_evidence_sha256)
  AND x.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
  AND x.outcome='SUCCEEDED' AND x.production_changed IS FALSE
  AND x.owner_id=(binding->>'owner_id')::uuid AND x.shift_id=(binding->>'shift_id')::uuid
  AND x.original_work_id=binding->>'original_work_id' AND x.source_ref=binding->>'source_ref'
  AND x.source_proof_sha256=binding->>'source_proof_sha256'
  AND x.attempt_id=(binding->>'attempt_id')::uuid AND x.approval_receipt_id=(binding->>'approval_receipt_id')::uuid;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN',
  'owner_id',f.owner_id,'shift_id',f.shift_id,'original_work_id',f.original_work_id,'source_ref',f.source_ref,
  'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
  'installed_commit_sha',f.installed_commit_sha,'installed_source_blob_sha',f.installed_source_blob_sha,
  'attempt_id',f.attempt_id,'approval_receipt_id',f.approval_receipt_id,'source_proof_sha256',f.source_proof_sha256,
  'original_job_completed',true,'read_only',true,
  'continuity_return_committed',false,'execution_authorized',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
 RETURN '{"status":"EXACT_GENERAL_FINAL_RECEIPT_CONTINUITY_READBACK_UNVERIFIED","read_only":true,"continuity_return_committed":false,"execution_authorized":false,"production_changed":false}'::jsonb;
END $return$;
REVOKE ALL ON FUNCTION public.reality_read_exact_general_original_final_receipt_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_general_original_final_receipt_v1(uuid,uuid,uuid,uuid,text) TO service_role;

-- Reuse the canonical return lock, lineage format and transformation
-- receipt contract used by #307. This is an independently settled
-- engineering original, not a published PR parent or a new effect.
CREATE OR REPLACE FUNCTION public.reality_reconcile_exact_general_original_universe_return_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_id uuid,p_evidence_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $exact_return$
DECLARE proof jsonb; guard jsonb; tail record; receipt_event uuid; prior_count integer;
 root_id uuid; owner_key uuid; shift_key uuid; now_at timestamptz; iso text; payload_json jsonb;
 refs jsonb; provenance_json jsonb; basis jsonb; appended boolean:=false; run_event uuid;
 install_observation jsonb; settle_observation jsonb; expected_identity jsonb; experience jsonb;
 source_fact_id uuid; source_fact_hash text;
BEGIN
 IF coalesce(p_evidence_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'EXACT_GENERAL_RETURN_RECEIPT_DIGEST_REQUIRED';END IF;
 proof:=public.reality_read_exact_general_original_final_receipt_v1(
  p_event_id,p_worker_run_id,p_lease_id,p_receipt_id,p_evidence_sha256);
 IF proof->>'status' IS DISTINCT FROM 'EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN'
  OR proof->>'original_job_completed' IS DISTINCT FROM 'true'
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_DURABLE_RECEIPT_REQUIRED';END IF;
 owner_key:=(proof->>'owner_id')::uuid;shift_key:=(proof->>'shift_id')::uuid;
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(shift_key);
 IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR guard->>'owner_id' IS DISTINCT FROM owner_key::text OR guard->>'shift_id' IS DISTINCT FROM shift_key::text
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_CANONICAL_SCOPE_UNVERIFIED';END IF;
 root_id:=(guard->>'continuity_root_id')::uuid;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('reality:canonical-continuity-return:'||root_id::text,0));
 SELECT e.event_id,e.worldline_id,e.lineage_hash,e.assertion_time INTO STRICT tail
 FROM public.universe_events e
 WHERE e.continuity_root_id=root_id AND e.payload->>'owner_id'=owner_key::text
  AND e.payload->>'shift_id'=shift_key::text
 ORDER BY e.assertion_time DESC,e.event_id DESC LIMIT 1 FOR UPDATE;
 IF tail.worldline_id IS NULL OR 'sha256:'||tail.lineage_hash IS DISTINCT FROM guard->>'continuity_head_sha256'
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_HEAD_CHANGED';END IF;
 SELECT count(*)::integer,min(e.event_id::text)::uuid INTO prior_count,receipt_event
 FROM public.universe_events e
 WHERE e.continuity_root_id=root_id AND e.worldline_id=tail.worldline_id
  AND e.entity_type='reality_final_loop_verified_general_original_return_v1'
  AND e.payload->>'final_receipt_id'=p_receipt_id::text;
 IF prior_count>1 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_MULTIPLE_EXISTING';END IF;
 IF prior_count=1 AND NOT EXISTS(
  SELECT 1 FROM public.universe_events e WHERE e.event_id=receipt_event
   AND e.event_kind='OUTCOME' AND e.epistemic_status='VERIFIED'
   AND e.payload @> pg_catalog.jsonb_build_object('owner_id',owner_key,'shift_id',shift_key,
    'original_work_id',proof->>'original_work_id','source_ref',proof->>'source_ref',
    'final_receipt_sha256',p_evidence_sha256,'original_job_completed',true,'effect_executed_by_this_return',false)
   AND e.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    public.reality_continuity_canonical_json_v1(e.payload),'UTF8')),'hex'))
 THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_EXISTING_RECEIPT_MISMATCH';END IF;
 IF prior_count=0 THEN
  receipt_event:=pg_catalog.gen_random_uuid();
  now_at:=greatest(pg_catalog.clock_timestamp(),tail.assertion_time+interval '1 millisecond');
  iso:=pg_catalog.to_char(now_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
  -- New learning must derive from fresh, independently recorded effects,
  -- not a historical final receipt adopted by this reconciliation worker.
  expected_identity:=pg_catalog.jsonb_build_object(
   'schema','reality-exact-original-effect-observation-v1','owner_id',owner_key,'shift_id',shift_key,
   'original_work_id',proof->'original_work_id','source_ref',proof->'source_ref',
   'attempt_id',proof->'attempt_id','approval_receipt_id',proof->'approval_receipt_id',
   'installed_commit_sha',proof->'installed_commit_sha','source_blob_sha',proof->'installed_source_blob_sha',
   'execution_authorized',false,'production_changed',false);
  SELECT e.exact_original_effect_observation_v1 INTO settle_observation
  FROM reality_internal.final_loop_resume_events_v1 e
  WHERE e.event_id=p_event_id AND e.state='SHADOW_PENDING' AND e.governed_wake_worker_run_id=p_worker_run_id
   AND e.exact_original_effect_observation_v1 @> (expected_identity||pg_catalog.jsonb_build_object(
    'stage','INDEPENDENT_SETTLEMENT','event_id',p_event_id,'worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
    'final_receipt_id',p_receipt_id,'final_receipt_sha256',p_evidence_sha256))
   AND e.exact_original_effect_observation_v1->>'observation_sha256'='sha256:'||
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(
     e.exact_original_effect_observation_v1-'observation_sha256'),'UTF8')),'hex');
  IF settle_observation IS NOT NULL AND
     pg_catalog.to_regprocedure('reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text)') IS NOT NULL THEN
   WITH RECURSIVE ancestry AS (
    SELECT e.event_id,e.parent_event_id,e.lineage_hash,e.provenance,ARRAY[e.event_id] seen
    FROM public.universe_events e WHERE e.event_id=tail.event_id
    UNION ALL
    SELECT e.event_id,e.parent_event_id,e.lineage_hash,e.provenance,a.seen||e.event_id
    FROM ancestry a JOIN public.universe_events e ON e.event_id=a.parent_event_id
     AND e.continuity_root_id=root_id AND e.worldline_id=tail.worldline_id
     AND e.lineage_hash=a.provenance#>>'{continuity_spine,prior_lineage_hash}'
    WHERE NOT e.event_id=ANY(a.seen) AND pg_catalog.cardinality(a.seen)<1024
   )
   SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(e.exact_original_effect_observation_v1)->0 END INTO install_observation
   FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=e.governed_wake_worker_run_id
    AND r.status='COMPLETED' AND r.finished_at IS NOT NULL
   JOIN reality_internal.signed_worker_actual_runs_v1 v ON v.run_id=p_worker_run_id AND v.status='STARTED'
    AND v.started_at>=r.finished_at
   JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
    AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.release_claim_id=e.release_continuation_claim_id
    AND 'INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'=ANY(w.registered_capabilities)
   WHERE e.owner_id=owner_key AND e.shift_id=shift_key AND e.original_work_id=proof->>'original_work_id'
    AND e.source_ref=proof->>'source_ref' AND e.signal_next_action='INSTALL_EXACT_OWNER_APPROVED_ORIGINAL'
    AND e.governed_wake_worker_run_id<>p_worker_run_id AND w.worker_lease_id<>p_lease_id
    AND EXISTS(SELECT 1 FROM ancestry a WHERE 'sha256:'||a.lineage_hash=e.continuity_head_sha256)
    AND e.exact_original_effect_observation_v1 @> (expected_identity||pg_catalog.jsonb_build_object(
     'stage','INSTALLED_SOURCE','event_id',e.event_id,'worker_run_id',r.run_id,'lease_id',w.worker_lease_id))
    AND e.exact_original_effect_observation_v1->>'observation_sha256'='sha256:'||
     pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(
      e.exact_original_effect_observation_v1-'observation_sha256'),'UTF8')),'hex');
  END IF;
  IF install_observation IS NOT NULL THEN
   -- Persist the independent source fact first; the existing Learning
   -- Chain return is its distinct canonical successor, not a renamed fact.
   source_fact_id:=pg_catalog.gen_random_uuid();
   payload_json:=expected_identity||pg_catalog.jsonb_build_object(
    'schema','reality-exact-original-independent-source-outcome-v1','original_job_completed',true,
    'independent_outcome_verified',true,'final_receipt_id',p_receipt_id,'final_receipt_sha256',p_evidence_sha256,
    'install_observation',install_observation,'independent_settlement_observation',settle_observation);
   refs:=pg_catalog.jsonb_build_array(proof->>'source_ref',p_evidence_sha256,
    install_observation->>'observation_sha256',settle_observation->>'observation_sha256');
   provenance_json:=pg_catalog.jsonb_build_object('source','EXACT_SIGNED_INDEPENDENT_ORIGINAL_SETTLEMENT_FACT',
    'principal_id',owner_key,'worker_run_id',p_worker_run_id,
    'continuity_spine',pg_catalog.jsonb_build_object('version','reality-continuity-spine-v2.1',
     'source_event_id',tail.event_id::text,'prior_lineage_hash',tail.lineage_hash,'transformation_receipt_id',p_receipt_id::text));
   basis:=pg_catalog.jsonb_build_object('spine_version','reality-continuity-spine-v2.1',
    'continuity_root_id',root_id::text,'worldline_id',tail.worldline_id::text,
    'parent_event_id',tail.event_id,'prior_lineage_hash',tail.lineage_hash,'stage','OUTCOME','entity_id',p_receipt_id::text,
    'evidence_refs',refs,'transformation_receipt_id',p_receipt_id::text,'effective_time',iso,'assertion_time',iso,
    'epistemic_status','VERIFIED','payload',payload_json,'provenance',provenance_json);
   source_fact_hash:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(basis),'UTF8')),'hex');
   INSERT INTO public.universe_events(event_id,event_kind,entity_type,entity_id,continuity_root_id,worldline_id,parent_event_id,
    effective_time,assertion_time,epistemic_status,payload,evidence_refs,provenance,content_hash,lineage_hash)
   VALUES(source_fact_id,'OUTCOME','reality_exact_general_original_independent_source_outcome_v1',p_receipt_id,root_id,tail.worldline_id,
    tail.event_id,now_at,now_at,'VERIFIED',payload_json,refs,provenance_json,
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(payload_json),'UTF8')),'hex'),source_fact_hash);
   tail.event_id:=source_fact_id;tail.lineage_hash:=source_fact_hash;
   now_at:=greatest(pg_catalog.clock_timestamp(),now_at+interval '1 millisecond');
   iso:=pg_catalog.to_char(now_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
   experience:=pg_catalog.jsonb_build_object('schema','reality-final-loop-verified-experience-v1',
    'owner_id',owner_key,'shift_id',shift_key,'original_work_id',proof->'original_work_id','source_ref',proof->'source_ref',
    'source_outcome_event_id',source_fact_id,'parent_settlement_receipt_id',p_receipt_id,
    'independent_verifier_worker_run_id',p_worker_run_id,'observation','ORIGINAL_INDEPENDENTLY_SETTLED',
    'verification_status','VERIFIED','result','SUCCESS','expected',true,'policy_mutation_authorized',false,
    'capability_improvement_measured',false,'execution_authorized',false,'production_changed',false);
  END IF;
  payload_json:=pg_catalog.jsonb_build_object(
   'schema','reality-final-loop-verified-general-original-return-v1','owner_id',owner_key,'shift_id',shift_key,
   'original_work_id',proof->>'original_work_id','source_ref',proof->>'source_ref','final_receipt_id',p_receipt_id,
   'final_receipt_sha256',p_evidence_sha256,'installed_commit_sha',proof->>'installed_commit_sha',
   'independent_outcome_verified',true,'original_job_completed',true,
   'effect_executed_by_this_return',false,'new_authority_granted',false,'production_changed',false);
  refs:=pg_catalog.jsonb_build_array('supabase:governed_original_independent_final_receipts_v1:'||p_receipt_id::text,
   proof->>'source_ref',p_evidence_sha256);
  IF experience IS NOT NULL THEN
   payload_json:=payload_json||pg_catalog.jsonb_build_object('verified_experience',experience,'learning_chain',
    reality_internal.build_verified_settlement_learning_v1(experience,receipt_event,root_id,tail.worldline_id,tail.lineage_hash));
   refs:=refs||pg_catalog.jsonb_build_array('universe-event:'||source_fact_id::text);
  END IF;
  provenance_json:=pg_catalog.jsonb_build_object('source','INDEPENDENT_GENERAL_SETTLEMENT_TO_CANONICAL_CONTINUITY',
   'principal_id',owner_key,'worker_run_id',p_worker_run_id,
   'continuity_spine',pg_catalog.jsonb_build_object('version','reality-continuity-spine-v2.1',
    'source_event_id',tail.event_id::text,'prior_lineage_hash',tail.lineage_hash,'transformation_receipt_id',p_receipt_id::text));
  basis:=pg_catalog.jsonb_build_object('spine_version','reality-continuity-spine-v2.1',
   'continuity_root_id',root_id::text,'worldline_id',tail.worldline_id::text,
   'parent_event_id',tail.event_id,'prior_lineage_hash',tail.lineage_hash,'stage','OUTCOME','entity_id',p_receipt_id::text,
   'evidence_refs',refs,'transformation_receipt_id',p_receipt_id::text,'effective_time',iso,'assertion_time',iso,
   'epistemic_status','VERIFIED','payload',payload_json,'provenance',provenance_json);
  INSERT INTO public.universe_events(event_id,event_kind,entity_type,entity_id,continuity_root_id,worldline_id,parent_event_id,
   effective_time,assertion_time,epistemic_status,payload,evidence_refs,provenance,content_hash,lineage_hash)
  VALUES(receipt_event,'OUTCOME','reality_final_loop_verified_general_original_return_v1',p_receipt_id,root_id,tail.worldline_id,
   tail.event_id,now_at,now_at,'VERIFIED',payload_json,refs,provenance_json,
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(payload_json),'UTF8')),'hex'),
   pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(public.reality_continuity_canonical_json_v1(basis),'UTF8')),'hex'));
  appended:=true;
 END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND governed_wake_worker_run_id=p_worker_run_id AND state='SHADOW_PENDING'
 RETURNING event_id INTO run_event;
 IF run_event IS NULL THEN RAISE EXCEPTION 'EXACT_GENERAL_RETURN_WAKE_DRIFT';END IF;
 RETURN proof||pg_catalog.jsonb_build_object(
  'status',CASE WHEN appended THEN 'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED' ELSE 'EXACT_GENERAL_ORIGINAL_RETURN_ALREADY_PRESENT' END,
  'continuity_return_committed',true,'return_appended',appended,'universe_return_event_id',receipt_event,
  'continuity_root_id',root_id,'new_effect_executed',false,'new_authority_granted',false);
END $exact_return$;
REVOKE ALL ON FUNCTION public.reality_reconcile_exact_general_original_universe_return_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_exact_general_original_universe_return_v1(uuid,uuid,uuid,uuid,text) TO service_role;

-- Read the native engineering settlement from the same current Universe
-- ancestry as other terminal returns. This is not a release or replay grant.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(
 p_owner uuid,p_shift uuid,p_work text,p_source text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $qualification_return$
DECLARE g jsonb; proof jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_owner IS NULL OR p_shift IS NULL
  OR coalesce(p_work,'')!~'^work:[a-f0-9]{32}$' OR coalesce(p_source,'')=''
 THEN RETURN NULL;END IF;
 -- Read the governing envelope without calling the guard: the guard
 -- itself also consumes this typed terminal receipt.
 g:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift);
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('status','FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING',
  'owner_id',p_owner,'shift_id',p_shift,'read_only',true,'independent_owner_scope_verified',true,'execution_authorized',false),false)
  OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(g->'jobs') j
   WHERE j @> pg_catalog.jsonb_build_object('original_work_id',p_work,'source_ref',p_source,'independent_source_proof_verified',true))<>1
  OR coalesce(g->>'continuity_root_id','')!~'^[a-f0-9]{8}-([a-f0-9]{4}-){3}[a-f0-9]{12}$'
  OR coalesce(g->>'continuity_head_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(g->>'revision','')!~'^[1-9][0-9]{0,14}$'
 THEN RETURN NULL;END IF;
 WITH RECURSIVE ancestry AS (
  SELECT u.*,ARRAY[u.event_id] AS seen FROM public.universe_events u
  WHERE u.continuity_root_id=(g->>'continuity_root_id')::uuid
   AND u.lineage_hash=substring(g->>'continuity_head_sha256' from 8)
   AND u.payload @> pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift)
  UNION ALL
  SELECT u.*,a.seen||u.event_id FROM ancestry a JOIN public.universe_events u
   ON u.event_id=a.parent_event_id AND u.continuity_root_id=a.continuity_root_id AND u.worldline_id=a.worldline_id
    AND u.lineage_hash=a.provenance#>>'{continuity_spine,prior_lineage_hash}'
   WHERE u.payload @> pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift)
    AND NOT u.event_id=ANY(a.seen) AND pg_catalog.cardinality(a.seen)<1024
 )
 SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'receipt_kind','INDEPENDENT_GENERAL_ORIGINAL_FINAL_RECEIPT',
  'owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
  'continuity_root_id',g->>'continuity_root_id','continuity_head_sha256',g->>'continuity_head_sha256',
  'continuity_revision',(g->>'revision')::bigint,'universe_return_event_id',u.event_id,
  'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
  'source_proof_sha256',f.source_proof_sha256,
  'return_lineage_sha256','sha256:'||u.lineage_hash,'return_content_sha256','sha256:'||u.content_hash,
  'next_action','RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY','read_only',true,'execution_authorized',false,
  'replay_authorized',false,'production_changed',false)||
  CASE WHEN learning.anchor IS NOT NULL THEN pg_catalog.jsonb_build_object(
   'verified_experience',u.payload->'verified_experience','verified_experience_anchor',learning.anchor)
  ELSE '{}'::jsonb END)->0 END INTO proof
 FROM ancestry u
 JOIN reality_internal.governed_original_independent_final_receipts_v1 f
  ON f.receipt_id=u.entity_id AND f.owner_id=p_owner AND f.shift_id=p_shift
   AND f.original_work_id=p_work AND f.source_ref=p_source AND f.outcome='SUCCEEDED' AND f.production_changed IS FALSE
   AND f.final_evidence_sha256~'^sha256:[a-f0-9]{64}$'
 JOIN reality_internal.governed_original_install_reviews_v1 r
  ON r.original_work_id=f.original_work_id AND r.shift_id=f.shift_id AND r.owner_id=f.owner_id
   AND r.source_ref=f.source_ref AND r.source_proof_sha256=f.source_proof_sha256
   AND r.attempt_id=f.attempt_id AND r.approval_receipt_id=f.approval_receipt_id
   AND r.original_final_receipt_id=f.receipt_id AND r.phase='ORIGINAL_SETTLED'
 JOIN reality_internal.riley_unattended_repair_originals_v1 j
  ON j.original_work_id=f.original_work_id AND j.owner_id=f.owner_id AND j.shift_id=f.shift_id
   AND j.original_settlement_receipt_ref='supabase:governed_original_independent_final_receipts_v1:'||f.receipt_id::text
 LEFT JOIN LATERAL (
  SELECT pg_catalog.jsonb_build_object(
   'schema','reality-verified-experience-anchor-v1','owner_id',p_owner,'shift_id',p_shift,
   'original_work_id',p_work,'source_ref',p_source,'source_outcome_event_id',origin.event_id,
   'parent_settlement_receipt_id',f.receipt_id,'independent_verifier_worker_run_id',v.run_id,
   'return_event_id',u.event_id,'parent_event_id',u.parent_event_id,'continuity_root_id',u.continuity_root_id,
   'worldline_id',u.worldline_id,'content_sha256','sha256:'||u.content_hash,'lineage_sha256','sha256:'||u.lineage_hash,
   'prior_lineage_sha256','sha256:'||origin.lineage_hash,'stored_learning',u.payload->'learning_chain',
   'assertion_time',pg_catalog.to_char(u.assertion_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'effective_time',pg_catalog.to_char(u.effective_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'read_only',true,'execution_authorized',false,'policy_mutation_authorized',false) anchor
  FROM ancestry origin
  JOIN reality_internal.signed_worker_actual_runs_v1 v ON v.run_id::text=origin.payload#>>'{independent_settlement_observation,worker_run_id}'
   AND v.status='COMPLETED' AND v.finished_at>=u.assertion_time
  WHERE origin.event_id=u.parent_event_id AND origin.entity_type='reality_exact_general_original_independent_source_outcome_v1'
   AND origin.event_kind='OUTCOME' AND origin.epistemic_status='VERIFIED'
   AND origin.payload @> pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
    'attempt_id',f.attempt_id,'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
    'installed_commit_sha',f.installed_commit_sha,'source_blob_sha',f.installed_source_blob_sha,'independent_outcome_verified',true)
   AND origin.payload#>>'{install_observation,worker_run_id}'<>v.run_id::text
   AND origin.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    public.reality_continuity_canonical_json_v1(origin.payload),'UTF8')),'hex')
   AND u.payload->'verified_experience' @> pg_catalog.jsonb_build_object(
    'owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
    'source_outcome_event_id',origin.event_id,'parent_settlement_receipt_id',f.receipt_id,'independent_verifier_worker_run_id',v.run_id)
   AND CASE WHEN pg_catalog.to_regprocedure('reality_internal.build_verified_settlement_learning_v1(jsonb,uuid,uuid,uuid,text)') IS NOT NULL
     AND u.payload ? 'learning_chain' THEN u.payload->'learning_chain'=reality_internal.build_verified_settlement_learning_v1(
     u.payload->'verified_experience',u.event_id,u.continuity_root_id,u.worldline_id,origin.lineage_hash) ELSE false END
 ) learning ON true
 WHERE u.entity_type='reality_final_loop_verified_general_original_return_v1'
  AND u.event_kind='OUTCOME' AND u.epistemic_status='VERIFIED'
  AND u.payload @> pg_catalog.jsonb_build_object('original_work_id',p_work,'source_ref',p_source,
   'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,'installed_commit_sha',f.installed_commit_sha,
   'independent_outcome_verified',true,'original_job_completed',true,'new_authority_granted',false,
   'effect_executed_by_this_return',false,'production_changed',false)
  AND u.provenance#>>'{continuity_spine,transformation_receipt_id}'=f.receipt_id::text
  AND u.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(u.payload),'UTF8')),'hex')
  AND u.lineage_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   public.reality_continuity_canonical_json_v1(pg_catalog.jsonb_build_object(
    'spine_version','reality-continuity-spine-v2.1','continuity_root_id',u.continuity_root_id::text,
    'worldline_id',u.worldline_id::text,'parent_event_id',u.parent_event_id,
    'prior_lineage_hash',u.provenance#>>'{continuity_spine,prior_lineage_hash}','stage','OUTCOME','entity_id',f.receipt_id::text,
    'evidence_refs',u.evidence_refs,'transformation_receipt_id',f.receipt_id::text,
    'effective_time',pg_catalog.to_char(u.effective_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'assertion_time',pg_catalog.to_char(u.assertion_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'epistemic_status','VERIFIED','payload',u.payload,'provenance',u.provenance
   )),'UTF8')),'hex');
 RETURN proof;
END $qualification_return$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text) TO service_role;


-- Re-observe a settled result on the current canonical worldline before
-- the original signed worker can acknowledge its wake as complete.
-- This calls the same read-only receipt verifier used by the qualifier.
CREATE OR REPLACE FUNCTION public.reality_read_signed_original_worker_continuity_return_v1(
 p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_id uuid,p_receipt_sha256 text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $worker_continuity_return$
DECLARE e record; verified jsonb;
BEGIN
 IF current_user<>'service_role' OR p_receipt_id IS NULL OR coalesce(p_receipt_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL;END IF;
 SELECT ev.*,a.runtime_scope INTO STRICT e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id=p_worker_run_id AND w.worker_lease_id=p_lease_id
  AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND 'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l
  ON l.claim_id=p_lease_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.statement_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 r
  ON r.run_id=w.worker_run_id AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_worker_release_approvals_v1 a
  ON a.claim_id=w.release_claim_id AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id
  AND a.release_sha=w.running_release_sha AND a.state='CLAIMED_ONCE' AND a.capability_key=ev.signal_next_action
  AND a.provider_alias_observed_at>=a.claimed_at AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 WHERE ev.event_id=p_event_id AND ev.governed_wake_worker_run_id=r.run_id AND ev.state='SHADOW_OBSERVED'
  AND ev.signal_next_action='VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'
  AND a.runtime_scope @> pg_catalog.jsonb_build_object('exact_original_delivery_stage','SETTLE',
   'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
   'continuity_revision',ev.continuity_revision,'continuity_head_sha256',ev.continuity_head_sha256)
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
   WHERE newer.scheduled_alias=a.scheduled_alias AND newer.claim_id<>a.claim_id
    AND newer.provider_alias_observed_at>=a.provider_alias_observed_at);
 verified:=reality_internal.read_exact_general_original_return_for_qualification_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref);
 IF NOT coalesce(verified @> pg_catalog.jsonb_build_object('status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'final_receipt_id',p_receipt_id,'final_receipt_sha256',p_receipt_sha256,'continuity_root_id',e.runtime_scope->>'continuity_root_id',
  'execution_authorized',false,'replay_authorized',false),false)
  OR (verified->>'continuity_revision')::bigint<e.continuity_revision
  OR ((verified->>'continuity_revision')::bigint=e.continuity_revision
   AND verified->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256)
 THEN RETURN NULL;END IF;
 RETURN verified||pg_catalog.jsonb_build_object('worker_event_id',p_event_id,'worker_run_id',p_worker_run_id);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $worker_continuity_return$;
REVOKE ALL ON FUNCTION public.reality_read_signed_original_worker_continuity_return_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_signed_original_worker_continuity_return_v1(uuid,uuid,uuid,uuid,text) TO service_role;
