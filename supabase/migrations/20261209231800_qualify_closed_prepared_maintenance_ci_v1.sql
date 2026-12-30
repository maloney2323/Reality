-- The assertion readiness routine is parsed at creation, so create the
-- dispatch ledger column before defining any routine that references it.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN IF NOT EXISTS exact_test_dispatch jsonb;

-- Use the original receipt for locating frozen bytes; use the corrective
-- identity for executing those bytes against a new, exact recorded subject.
-- Invalid corrective scope never falls back to the original execution key.
CREATE OR REPLACE FUNCTION reality_internal.prepared_ci_execution_identity_v1(p_scope jsonb)
RETURNS text LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path='' AS $execution_identity$
 SELECT CASE
 WHEN pg_catalog.jsonb_typeof(p_scope) IS DISTINCT FROM 'object' THEN NULL
 WHEN NOT (p_scope ?| ARRAY['retest_identity_sha256','retest_attempt_id','retest_proposed_sha256','retest_scope_sha256'])
  THEN CASE WHEN p_scope->>'preparation_receipt_sha256'~'^sha256:[a-f0-9]{64}$' THEN p_scope->>'preparation_receipt_sha256' END
 WHEN p_scope->>'owner_id'~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  AND p_scope->>'shift_id'~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  AND p_scope->>'maintenance_id'~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  AND p_scope->>'retest_attempt_id'~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  AND p_scope->>'original_work_id'~'^work:[a-f0-9]{32}$'
  AND p_scope->>'preparation_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
  AND p_scope->>'frozen_test_source_sha256'~'^sha256:[a-f0-9]{64}$'
  AND p_scope->>'retest_proposed_sha256'~'^sha256:[a-f0-9]{64}$'
  AND p_scope->>'retest_scope_sha256'~'^sha256:[a-f0-9]{64}$'
  AND p_scope->>'retest_identity_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.concat_ws('|','exact-private-corrective-retest-v1',p_scope->>'owner_id',p_scope->>'shift_id',
    p_scope->>'original_work_id',p_scope->>'maintenance_id',p_scope->>'retest_attempt_id',p_scope->>'preparation_receipt_sha256',
    p_scope->>'frozen_test_source_sha256',p_scope->>'retest_proposed_sha256'),'UTF8')),'hex')
 THEN p_scope->>'retest_identity_sha256'
 END
$execution_identity$;
REVOKE ALL ON FUNCTION reality_internal.prepared_ci_execution_identity_v1(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.prepared_ci_execution_identity_v1(jsonb) TO service_role;

-- Read the exact completed preparation into the admission boundary. This
-- evidence is not an external CI warrant and does not expose draft test code.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(
 p_shift_id uuid,p_maintenance_id uuid,p_original_work_id text,p_preparation_receipt_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE v jsonb; n bigint;
BEGIN
 IF current_user NOT IN ('postgres','service_role') THEN
  RAISE EXCEPTION 'EXACT_PREPARED_CI_SERVICE_ONLY';
 END IF;
 IF p_shift_id IS NULL OR p_maintenance_id IS NULL
  OR coalesce(p_original_work_id,'') !~ '^work:[a-f0-9]{32}$'
  OR coalesce(p_preparation_receipt_sha256,'') !~ '^sha256:[a-f0-9]{64}$' THEN
  RETURN NULL;
 END IF;
 SELECT count(*), pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'status','EXACT_FROZEN_CI_PREPARATION_EVIDENCE_VERIFIED',
  'owner_id',m.owner_id,'shift_id',e.shift_id,'maintenance_id',m.incident_id,
  'original_work_id',e.original_work_id,'source_ref',e.source_ref,
  'source_head_sha',d.scope->>'source_head_sha','source_proof_sha256',d.scope->>'source_proof_sha256',
  'continuity_root_id',d.scope->>'continuity_root_id',
  'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
  'preparation_event_id',e.event_id,'preparation_worker_run_id',r.run_id,
  'preparation_receipt_sha256',p_preparation_receipt_sha256,
  -- The receipt binds the whole draft envelope; admission must also match
  -- the exact UTF-8 bytes the isolated runner would be asked to execute.
  'frozen_test_source_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(
   pg_catalog.convert_to(d.b#>>'{candidate,test_source}','UTF8')),'hex'),
  'target_source_path',d.b#>>'{candidate,target_path}',
  'target_source_blob_sha',d.b#>>'{candidate,target_blob_sha}',
  'independent_review_receipt_sha256',e.source_receipt_sha256,
  'read_only',true,'independent_ci_verified',false,'ci_provider_dispatch_authorized',false,
  'external_publication_authorized',false,'execution_authorized',false,
  'installation_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'production_changed',false))->0
 INTO n,v
 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
 CROSS JOIN LATERAL (SELECT m.frozen_test_build AS b,
  m.frozen_test_build->'scope' AS envelope,
  m.frozen_test_build->'scope'->'diagnostic_test_scope' AS scope) d
 JOIN reality_internal.final_loop_resume_events_v1 e
  ON e.event_id::text=d.envelope->>'diagnostic_event_id' AND e.owner_id=m.owner_id
  AND e.shift_id=m.claimed_shift_id AND e.original_work_id=m.original_customer_work_id
  AND e.source_ref=m.source_ref AND e.state='SHADOW_OBSERVED'
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND e.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
  AND e.source_receipt_sha256=m.independent_review_receipt_sha256
  AND e.previous_receipt_sha256=m.investigation_receipt_sha256
  AND e.governed_wake_worker_run_id::text=d.b->>'worker_run_id'
 JOIN reality_internal.signed_worker_actual_runs_v1 r
  ON r.run_id=e.governed_wake_worker_run_id AND r.status='COMPLETED'
  AND r.worker_stage='DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION'
  AND r.finished_at>=e.observed_at
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id=r.run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
  AND w.release_claim_id=e.release_continuation_claim_id
  AND w.running_release_sha=d.envelope->>'release_sha'
  AND w.operating_lane='NORMAL_SIGNED_SHIFT'
  AND e.signal_next_action=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l
  ON l.claim_id=w.worker_lease_id AND l.worker_key='preview-governed-employee-shift-worker'
  AND l.released_at>=r.finished_at
 WHERE m.incident_id=p_maintenance_id AND e.shift_id=p_shift_id
  AND e.original_work_id=p_original_work_id AND m.recovery_state='CANDIDATE_READY'
  AND m.original_job_completed IS FALSE AND m.production_changed IS FALSE
  AND m.independent_frozen_test_receipt_sha256 IS NULL
  AND m.exact_install_approval_receipt_sha256 IS NULL AND m.repaired_capability_receipt_sha256 IS NULL
  AND d.b->>'state'='DRAFT' AND d.b->'candidate'->>'state'='DRAFT'
  AND pg_catalog.jsonb_typeof(d.b#>'{candidate,test_source}')='string'
  AND length(d.b#>>'{candidate,test_source}') BETWEEN 100 AND 16000
  AND (d.b#>>'{candidate,target_path}') ~ '^src/[A-Za-z0-9_./-]+[.]js$'
  AND (d.b#>>'{candidate,target_path}') NOT LIKE '%..%'
  AND (d.b#>>'{candidate,target_blob_sha}') ~ '^[a-f0-9]{40}$'
  AND d.b->>'receipt_sha256'=p_preparation_receipt_sha256
  AND m.build_attempt_receipts->-1=d.b
  AND p_preparation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_object('scope',d.envelope,'request_id',d.b->'request_id','candidate',d.b->'candidate')::text,
   'UTF8')),'hex')
  AND d.envelope @> pg_catalog.jsonb_build_object('action',e.signal_next_action,
   'owner_id',e.owner_id,'shift_id',e.shift_id,'maintenance_id',m.incident_id,
   'existing_original_work_id',e.original_work_id,'source_ref',e.source_ref)
  AND d.scope @> pg_catalog.jsonb_build_object('review_receipt_sha256',e.source_receipt_sha256,
   'investigation_receipt_sha256',e.previous_receipt_sha256,'continuity_head_sha256',e.continuity_head_sha256,
   'continuity_revision',e.continuity_revision,'ci_provider_dispatch_authorized',false,
   'external_publication_authorized',false,'execution_authorized',false,'installation_authorized',false)
  -- Recheck current qualification, including the active diagnostic delegation,
  -- without using that delegation to infer CI permission.
  AND d.scope=reality_internal.read_qualified_diagnostic_test_scope_v1(
   p_shift_id,p_original_work_id,e.source_receipt_sha256);
 RETURN CASE WHEN n=1 THEN v ELSE NULL END;
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(uuid,uuid,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(uuid,uuid,text,text)
 TO postgres,service_role;

CREATE OR REPLACE FUNCTION public.reality_read_exact_prepared_maintenance_ci_evidence_v1(
 p_shift_id uuid,p_maintenance_id uuid,p_original_work_id text,p_preparation_receipt_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
BEGIN
 IF current_user <> 'service_role' THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_SERVICE_ONLY'; END IF;
 RETURN reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(
  p_shift_id,p_maintenance_id,p_original_work_id,p_preparation_receipt_sha256);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_exact_prepared_maintenance_ci_evidence_v1(uuid,uuid,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_prepared_maintenance_ci_evidence_v1(uuid,uuid,text,text)
 TO service_role;

-- Return a durable private test observation only after a different signed
-- verification worker has completed and released its lease. Rehash the
-- stored evidence; a process exit alone cannot become a technical return.
CREATE OR REPLACE FUNCTION reality_internal.read_closed_prepared_ci_assertion_return_v1(p_proof jsonb)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $assertion_return$
 WITH matches AS (
  SELECT a.request_id, a.owner_id, a.shift_id, v.evidence,
   reality_internal.prepared_ci_execution_identity_v1(a.runtime_scope) AS execution_identity,
   a.runtime_scope ? 'retest_identity_sha256' AS corrective
  FROM reality_internal.governed_worker_release_approvals_v1 a
  CROSS JOIN LATERAL (SELECT a.exact_test_dispatch->'independent_assertion_evidence' AS evidence,
   a.exact_test_dispatch->'independent_process_observation' AS process,
   a.exact_test_dispatch->'reviewed_frozen_assertion' AS review) v
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
   ON w.worker_run_id::text=v.evidence->>'independent_worker_run_id'
   AND w.owner_id=a.owner_id AND w.shift_id=a.shift_id AND w.running_release_sha=a.release_sha
   AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND 'READ_EXACT_PREPARED_PRIVATE_CI_OUTCOME_NO_REPLAY'=ANY(w.registered_capabilities)
  JOIN reality_internal.signed_worker_actual_runs_v1 run
   ON run.run_id=w.worker_run_id AND run.status='COMPLETED'
  JOIN reality_internal.governed_preview_shift_worker_leases_v1 lease
   ON lease.claim_id=w.worker_lease_id AND lease.released_at>=run.finished_at
  WHERE current_user IN ('postgres','service_role') AND p_proof->>'status'='EXACT_FROZEN_CI_PREPARATION_EVIDENCE_VERIFIED'
   AND a.owner_id::text=p_proof->>'owner_id' AND a.shift_id::text=p_proof->>'shift_id'
   AND a.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND a.state='CLAIMED_ONCE' AND a.claim_id IS NOT NULL
   AND a.exact_test_dispatch->>'state'='PROVIDER_RUN_PINNED'
   AND a.exact_test_dispatch->>'worker_run_id'<>w.worker_run_id::text
   AND a.runtime_scope @> pg_catalog.jsonb_build_object('maintenance_id',p_proof->'maintenance_id',
    'original_work_id',p_proof->'original_work_id','source_ref',p_proof->'source_ref',
    'source_head_sha',p_proof->'source_head_sha','continuity_root_id',p_proof->'continuity_root_id',
    'continuity_head_sha256',p_proof->'continuity_head_sha256','continuity_revision',p_proof->'continuity_revision',
    'preparation_receipt_sha256',p_proof->'preparation_receipt_sha256','frozen_test_source_sha256',p_proof->'frozen_test_source_sha256')
   AND v.evidence @> pg_catalog.jsonb_build_object('status','EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_RECORDED',
    'approval_request_id',a.request_id,'dispatch_claim_id',a.claim_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
    'original_work_id',p_proof->'original_work_id','continuity_head_sha256',p_proof->'continuity_head_sha256',
    'preparation_receipt_sha256',p_proof->'preparation_receipt_sha256','frozen_test_source_sha256',p_proof->'frozen_test_source_sha256',
    'provider_command_id',a.exact_test_dispatch->'command_id','runner_session_id',a.exact_test_dispatch->'session_id',
    'exit_receipt_sha256',v.process->'receipt_sha256','reviewed_assertion_sha256',v.review->'reviewed_assertion_sha256',
    'independent_review_receipt_sha256',v.review->'independent_review_receipt_sha256',
    'next_action_authorized',false,'execution_authorized',false,'replay_authorized',false,'production_changed',false)
   AND (NOT (a.runtime_scope ? 'retest_identity_sha256') OR (
    reality_internal.prepared_ci_execution_identity_v1(a.runtime_scope)=a.exact_test_dispatch->>'execution_identity_sha256'
    AND v.evidence->>'execution_identity_sha256'=a.exact_test_dispatch->>'execution_identity_sha256'))
   AND v.process->>'status'='EXACT_PRIVATE_CI_EXIT_OBSERVATION_RECORDED'
   AND v.process->>'independent_worker_run_id'=w.worker_run_id::text
   AND v.review->>'status'='EXACT_PREPARED_CI_REVIEWED_ASSERTION_VERIFIED_READ_ONLY'
   AND v.evidence->>'transcript_sha256' ~ '^sha256:[a-f0-9]{64}$'
   AND v.evidence->>'receipt_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    (v.evidence-'status'-'receipt_sha256')::text,'UTF8')),'hex')
   AND ((v.evidence->>'asserted_outcome'='REVIEWED_ASSERTION_REPRODUCED' AND v.process->>'provider_exit_code'='1') OR
        (v.evidence->>'asserted_outcome'='REVIEWED_ASSERTION_PASSED' AND v.process->>'provider_exit_code'='0'))
 ), selected AS (
  -- Keep the original observation immutable. A closed correction belongs to
  -- a different execution and is the relevant result, not an ambiguity
  -- with its predecessor. Multiple corrections remain an explicit hold.
  SELECT * FROM matches
  WHERE corrective OR NOT EXISTS(SELECT 1 FROM matches WHERE corrective)
 )
 SELECT CASE WHEN count(*)=1 THEN pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'status','EXACT_PRIVATE_CI_ASSERTION_RETURN_VERIFIED_FOR_QUALIFICATION',
  'execution_identity_sha256',execution_identity,'corrective_retest',corrective,
  'approval_request_id',request_id,'owner_id',owner_id,'shift_id',shift_id,
  'original_work_id',evidence->'original_work_id','source_ref',p_proof->'source_ref',
  'continuity_head_sha256',evidence->'continuity_head_sha256','continuity_revision',p_proof->'continuity_revision',
  'preparation_receipt_sha256',evidence->'preparation_receipt_sha256','frozen_test_source_sha256',evidence->'frozen_test_source_sha256',
  'assertion_receipt_sha256',evidence->'receipt_sha256','asserted_outcome',evidence->'asserted_outcome',
  'next_qualified_action',CASE WHEN evidence->>'asserted_outcome'='REVIEWED_ASSERTION_REPRODUCED'
    THEN 'QUALIFY_EXACT_PRIVATE_CI_REFINEMENT_NO_REPLAY' ELSE 'VERIFY_EXACT_PRIVATE_CI_CORRECTION_FOR_INSTALL_REVIEW' END,
  'read_only',true,'execution_authorized',false,'installation_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'production_changed',false))->0 END FROM selected
$assertion_return$;
REVOKE ALL ON FUNCTION reality_internal.read_closed_prepared_ci_assertion_return_v1(jsonb)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_closed_prepared_ci_assertion_return_v1(jsonb) TO service_role;

-- The same decision contract used by the GitHub intake, with private
-- command lineage instead of a fabricated external Actions identity.
CREATE OR REPLACE FUNCTION reality_internal.read_exact_private_recovery_failure_evidence_v1(
 p_owner uuid,p_shift uuid,p_work text,p_source text,p_source_proof text,p_root uuid,p_head text,p_revision bigint
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $private_failure$
DECLARE prep jsonb; returned jsonb; a record; proof text;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_owner IS NULL OR p_shift IS NULL
  OR p_root IS NULL OR p_revision IS NULL OR p_revision<1 THEN RETURN NULL;END IF;
 SELECT r.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner AND r.shift_id=p_shift AND r.state='CLAIMED_ONCE'
  AND r.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  AND r.runtime_scope @> pg_catalog.jsonb_build_object('original_work_id',p_work,'source_ref',p_source,
   'source_proof_sha256',p_source_proof,'continuity_root_id',p_root,'continuity_head_sha256',p_head,'continuity_revision',p_revision)
  AND r.exact_test_dispatch#>>'{independent_assertion_evidence,asserted_outcome}'='REVIEWED_ASSERTION_REPRODUCED';
 prep:=reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(p_shift,
  (a.runtime_scope->>'maintenance_id')::uuid,p_work,a.runtime_scope->>'preparation_receipt_sha256');
 returned:=reality_internal.read_closed_prepared_ci_assertion_return_v1(prep);
 proof:=returned->>'assertion_receipt_sha256';
 IF NOT coalesce(returned @> pg_catalog.jsonb_build_object('approval_request_id',a.request_id,
  'next_qualified_action','QUALIFY_EXACT_PRIVATE_CI_REFINEMENT_NO_REPLAY',
  'asserted_outcome','REVIEWED_ASSERTION_REPRODUCED','read_only',true,'execution_authorized',false),false)
  OR coalesce(a.runtime_scope->>'approved_runnable_commit_sha','') !~ '^[a-f0-9]{40}$'
  OR a.runtime_scope->>'approved_runnable_commit_sha' IS DISTINCT FROM prep->>'source_head_sha'
  OR a.runtime_scope->>'target_source_path' IS DISTINCT FROM prep->>'target_source_path'
  OR a.runtime_scope->>'target_source_blob_sha' IS DISTINCT FROM prep->>'target_source_blob_sha'
  OR a.runtime_scope->>'frozen_test_source_sha256' IS DISTINCT FROM prep->>'frozen_test_source_sha256'
  OR a.runtime_scope->>'approved_runnable_artifact_sha256' IS DISTINCT FROM
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.array_to_json(ARRAY[
    'exact-prepared-ci-input-v1',prep->>'source_head_sha',prep->>'target_source_path',
    prep->>'target_source_blob_sha',prep->>'frozen_test_source_sha256'])::text,'UTF8')),'hex')
 THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('schema','reality-verified-recovery-failure-v1',
  'provider','PRIVATE_FROZEN_CI','evidence_sha256',proof,'owner_id',p_owner,'shift_id',p_shift,
  'maintenance_id',prep->'maintenance_id',
  'original_work_id',p_work,'source_ref',p_source,'source_proof_sha256',p_source_proof,
  'tested_commit_sha',a.runtime_scope->'approved_runnable_commit_sha',
  'tested_subject_sha256',a.runtime_scope->'approved_runnable_artifact_sha256',
  'tested_subject_kind','APPROVED_RUNNABLE_ARTIFACT','result','FAILED','read_only',true,'execution_authorized',false,
  'editable_source',pg_catalog.jsonb_build_object('commit_sha',prep->'source_head_sha','path',prep->'target_source_path',
   'blob_sha',prep->'target_source_blob_sha','frozen_test_source_sha256',prep->'frozen_test_source_sha256'),
  'provider_receipt',pg_catalog.jsonb_build_object('approval_request_id',a.request_id,
   'dispatch_claim_id',a.claim_id,'preparation_receipt_sha256',prep->'preparation_receipt_sha256',
   'frozen_test_source_sha256',prep->'frozen_test_source_sha256','runner_session_id',a.exact_test_dispatch->'session_id',
   'provider_command_id',a.exact_test_dispatch->'command_id','assertion_receipt_sha256',proof));
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $private_failure$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_private_recovery_failure_evidence_v1(uuid,uuid,text,text,text,uuid,text,bigint)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_exact_private_recovery_failure_evidence_v1(uuid,uuid,text,text,text,uuid,text,bigint)
 TO service_role;

-- Feed the existing qualifier after lease closeout. Qualification here is
-- the next proof demand, not admission, a provider run, or a publication grant.
CREATE OR REPLACE FUNCTION reality_internal.qualify_closed_prepared_maintenance_ci_v1(p_shift_id uuid)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $fn$
 WITH candidates AS MATERIALIZED (
  SELECT m.incident_id,m.original_customer_work_id,m.frozen_test_build->>'receipt_sha256' AS receipt
  FROM reality_internal.owner_internal_maintenance_jobs_v1 m
  WHERE current_user='postgres' AND p_shift_id IS NOT NULL AND m.claimed_shift_id=p_shift_id
    AND m.recovery_state='CANDIDATE_READY' AND m.frozen_test_build->>'state'='DRAFT'
    AND NOT m.original_job_completed AND NOT m.production_changed
  ORDER BY m.incident_id LIMIT 5
 ), proofs AS MATERIALIZED (
  SELECT reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(
   p_shift_id,c.incident_id,c.original_customer_work_id,c.receipt) AS proof
  FROM candidates c WHERE (SELECT count(*) FROM candidates)<=4
 ), unique_proofs AS (
  SELECT pg_catalog.jsonb_agg(proof)->0 AS proof
  FROM proofs WHERE proof IS NOT NULL
  GROUP BY proof->>'owner_id',proof->>'original_work_id',proof->>'source_ref' HAVING count(*)=1
 )
 SELECT coalesce(pg_catalog.jsonb_agg(proof||pg_catalog.jsonb_build_object(
  'status','EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED',
  'next_qualified_action','INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY',
  'independent_admission_verified',false,'historical_dispatch_permitted',false)||
  CASE WHEN closed.evidence IS NOT NULL THEN pg_catalog.jsonb_build_object('verified_assertion_return',closed.evidence)
   ELSE '{}'::jsonb END
  ORDER BY proof->>'original_work_id',proof->>'source_ref'),'[]'::jsonb) FROM unique_proofs
 CROSS JOIN LATERAL (SELECT reality_internal.read_closed_prepared_ci_assertion_return_v1(proof) AS evidence) closed
$fn$;
REVOKE ALL ON FUNCTION reality_internal.qualify_closed_prepared_maintenance_ci_v1(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION reality_internal.qualify_closed_prepared_maintenance_ci_v1(uuid) TO postgres;

-- Match an already-approved, exact CI request to the closed preparation.

-- Bind an independently qualified test transport to the current private
-- Ledger preparation, before the existing controller can prepare or approve
-- its packet. Admission is not an alias switch or an installation.
CREATE OR REPLACE FUNCTION reality_internal.exact_prepared_ci_approval_scope_current_v1(
 p_owner uuid,p_shift uuid,p_scope jsonb
) RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $scope$
DECLARE e jsonb; correction jsonb; k text; expected_artifact text;
BEGIN
 IF current_user NOT IN ('postgres','service_role')
  OR p_owner IS NULL OR p_shift IS NULL OR jsonb_typeof(p_scope) IS DISTINCT FROM 'object'
  OR p_scope->>'capability_key' IS DISTINCT FROM 'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  OR p_scope->>'target_environment' IS DISTINCT FROM 'CANONICAL_BENCHMARK_PREVIEW'
  OR p_scope->>'owner_id' IS DISTINCT FROM p_owner::text
  OR p_scope->>'shift_id' IS DISTINCT FROM p_shift::text
  OR coalesce(p_scope->>'maintenance_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
  OR coalesce(p_scope->>'provider_release_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_scope->>'independent_isolation_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_scope->>'approved_runnable_artifact_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_scope->>'approved_runnable_commit_sha','') !~ '^[a-f0-9]{40}$'
  OR NOT coalesce(p_scope @> '{"isolated_frozen_ci_only":true,"external_publication_authorized":false,
   "child_execution_enabled":false,"parent_delivery_enabled":false,"installation_authorized":false,
   "replay_authorized":false,"production_changed":false}'::jsonb,false)
  OR p_scope ? 'activation_artifact' OR p_scope->>'diagnostic_only'='true'
  OR reality_internal.prepared_ci_execution_identity_v1(p_scope) IS NULL
 THEN RETURN false; END IF;
 e:=reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(
  p_shift,(p_scope->>'maintenance_id')::uuid,p_scope->>'original_work_id',p_scope->>'preparation_receipt_sha256');
 IF e IS NULL OR e->>'owner_id' IS DISTINCT FROM p_owner::text
  OR e->>'shift_id' IS DISTINCT FROM p_shift::text THEN RETURN false; END IF;
 FOREACH k IN ARRAY ARRAY['owner_id','shift_id','maintenance_id','original_work_id','source_ref',
  'source_head_sha','source_proof_sha256','continuity_root_id','continuity_head_sha256','continuity_revision',
  'preparation_receipt_sha256','independent_review_receipt_sha256','frozen_test_source_sha256',
  'target_source_path','target_source_blob_sha'] LOOP
  IF e->>k IS NULL OR p_scope->k IS DISTINCT FROM e->k THEN RETURN false; END IF;
 END LOOP;
 IF p_scope ? 'retest_identity_sha256' THEN
  IF NOT coalesce(p_scope @> '{"assertion_review_required":true}'::jsonb,false)
   OR coalesce(p_scope->>'prepared_ci_sandbox_session_id','') !~ '^sbx_[A-Za-z0-9_-]{8,110}$'
   OR coalesce(p_scope->>'prepared_ci_runner_proof_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR p_scope->>'prepared_ci_sandbox_name' IS DISTINCT FROM 'reality-retest-'||substring(p_scope->>'retest_identity_sha256' from 8 for 40)
   OR p_scope->>'approved_runnable_commit_sha' IS DISTINCT FROM e->>'source_head_sha'
   OR pg_catalog.to_regprocedure('public.reality_read_exact_same_original_recovery_ci_candidate_v2(jsonb)') IS NULL
  THEN RETURN false;END IF;
  correction:=public.reality_read_exact_same_original_recovery_ci_candidate_v2(
   pg_catalog.jsonb_build_object('provider','PRIVATE_FROZEN_CI','require_private_stage',true,
    'owner_id',p_owner,'shift_id',p_shift,'attempt_id',p_scope->'retest_attempt_id',
    'attempt_number',p_scope->'retest_attempt_number','original_work_id',p_scope->'original_work_id',
    'source_commit_sha',p_scope->'source_head_sha','proposed_sha256',p_scope->'retest_proposed_sha256',
    'model_response_id',p_scope->'retest_model_response_id'));
  IF NOT coalesce(correction @> pg_catalog.jsonb_build_object(
   'status','SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION',
   'private_stage_scope_verified',true,'read_only',true,'dispatch_authorized',false,
   'installation_authorized',false,'original_job_completed',false,'production_changed',false,
   'maintenance_id',e->'maintenance_id','source_ref',e->'source_ref','source_path',e->'target_source_path',
   'source_blob_sha',e->'target_source_blob_sha','preparation_receipt_sha256',e->'preparation_receipt_sha256',
   'frozen_test_source_sha256',e->'frozen_test_source_sha256','retest_scope_sha256',p_scope->'retest_scope_sha256',
   'attempt_id',p_scope->'retest_attempt_id','attempt_number',p_scope->'retest_attempt_number',
   'proposed_sha256',p_scope->'retest_proposed_sha256','model_response_id',p_scope->'retest_model_response_id'),false)
  THEN RETURN false;END IF;
  -- Match the artifact commitment independently recreated by the existing
  -- runner verifier. This never makes the correction builder its verifier.
  expected_artifact:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.replace(pg_catalog.jsonb_build_array(
   'exact-private-corrective-runnable-v1',p_scope->>'retest_identity_sha256',
   e->>'source_head_sha',e->>'target_source_path',correction->>'proposed_sha256',
   e->>'frozen_test_source_sha256')::text,', ',','),'UTF8')),'hex');
  IF expected_artifact IS DISTINCT FROM p_scope->>'approved_runnable_artifact_sha256' THEN RETURN false;END IF;
 END IF;
 RETURN true;
END $scope$;
REVOKE ALL ON FUNCTION reality_internal.exact_prepared_ci_approval_scope_current_v1(uuid,uuid,jsonb)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.exact_prepared_ci_approval_scope_current_v1(uuid,uuid,jsonb)
 TO service_role;

-- This read is not release approval, a lease claim, a runner or dispatch.
-- A separate signed effect claim is still required before provider work.
CREATE OR REPLACE FUNCTION public.reality_read_exact_prepared_maintenance_ci_admission_v1(
 p_shift_id uuid,p_maintenance_id uuid,p_original_work_id text,
 p_preparation_receipt_sha256 text,p_request_id uuid
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $admission$
DECLARE evidence jsonb; a record; bound jsonb; fp text; authority jsonb; current_grant jsonb; expected_receipt text; execution_identity text;
BEGIN
 IF current_user NOT IN ('postgres','service_role') THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_ADMISSION_SERVICE_ONLY'; END IF;
 IF p_request_id IS NULL THEN RETURN NULL; END IF;
 evidence:=reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(
  p_shift_id,p_maintenance_id,p_original_work_id,p_preparation_receipt_sha256);
 IF evidence IS NULL THEN RETURN NULL; END IF;
 SELECT r.* INTO a
 FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.shift_id=p_shift_id
  AND r.owner_id::text=evidence->>'owner_id'
  AND r.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  AND r.state='APPROVED_ONCE' AND r.claim_id IS NULL AND r.claimed_at IS NULL
  AND r.approved_at>=r.prepared_at AND r.approved_at<=pg_catalog.statement_timestamp()
  AND r.expires_at>pg_catalog.statement_timestamp()
  AND r.approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND r.independent_isolation_proof_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND r.independent_ci_run_id>0;
 IF NOT FOUND THEN RETURN NULL; END IF;
 bound:=pg_catalog.jsonb_build_object(
  'capability_key',a.capability_key,'target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'release_sha',a.release_sha,'release_ref',a.release_ref,
  'provider_release_proof_sha256',a.provider_release_proof_sha256,
  'independent_isolation_proof_sha256',a.independent_isolation_proof_sha256,
  'owner_id',evidence->'owner_id','shift_id',evidence->'shift_id',
  'maintenance_id',evidence->'maintenance_id','original_work_id',evidence->'original_work_id',
  'source_ref',evidence->'source_ref','source_head_sha',evidence->'source_head_sha',
  'source_proof_sha256',evidence->'source_proof_sha256',
  'continuity_root_id',evidence->'continuity_root_id','continuity_head_sha256',evidence->'continuity_head_sha256',
  'continuity_revision',evidence->'continuity_revision',
  'preparation_receipt_sha256',evidence->'preparation_receipt_sha256',
  'independent_review_receipt_sha256',evidence->'independent_review_receipt_sha256',
  'frozen_test_source_sha256',evidence->'frozen_test_source_sha256',
  'target_source_path',evidence->'target_source_path','target_source_blob_sha',evidence->'target_source_blob_sha',
  'isolated_frozen_ci_only',true,'external_publication_authorized',false,
  'child_execution_enabled',false,'parent_delivery_enabled',false,
  'installation_authorized',false,'replay_authorized',false,'production_changed',false);
 IF NOT reality_internal.exact_prepared_ci_approval_scope_current_v1(a.owner_id,a.shift_id,a.runtime_scope)
  OR NOT coalesce(a.runtime_scope @> bound,false)
  OR coalesce(a.runtime_scope->>'approved_runnable_commit_sha','') !~ '^[a-f0-9]{40}$'
  OR coalesce(a.runtime_scope->>'approved_runnable_artifact_sha256','') !~ '^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 -- Same canonical scope commitment as the existing signed release authority.
 -- A changed scope cannot inherit the receipt for an earlier approval.
 fp:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|',a.owner_id::text,a.shift_id::text,a.scheduled_alias,a.release_sha,a.release_ref,
   a.capability_key,a.previous_release_sha,a.previous_release_ref,a.independent_ci_run_id::text,
   a.provider_release_proof_sha256,a.independent_isolation_proof_sha256,a.runtime_scope::text),'UTF8')),'hex');
 IF fp IS DISTINCT FROM a.proposal_fingerprint THEN RETURN NULL; END IF;
 authority:=pg_catalog.to_jsonb(a)->'activation_authority';
 -- A corrective scope cannot inherit a manual or standing original test
 -- approval. Its derived receipt must commit to the distinct action/key.
 IF a.runtime_scope ? 'retest_identity_sha256' AND (
  authority->>'origin' IS DISTINCT FROM 'OWNER_EXACT_START_JOB_SCOPE'
  OR authority->>'action' IS DISTINCT FROM 'RETEST_IN_ISOLATION'
  OR authority->>'retest_identity_sha256' IS DISTINCT FROM a.runtime_scope->>'retest_identity_sha256')
 THEN RETURN NULL; END IF;
 IF authority IS NULL OR authority='null'::jsonb THEN
  expected_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.concat_ws('|','APPROVED',a.request_id::text,fp,a.owner_id::text,a.approved_at::text),'UTF8')),'hex');
 ELSE
  IF authority->>'origin'='OWNER_EXACT_START_JOB_SCOPE' THEN
   IF pg_catalog.to_regprocedure('reality_internal.current_start_job_isolated_test_grant_v1(uuid,uuid,jsonb)') IS NULL
   THEN RETURN NULL;END IF;
   current_grant:=reality_internal.current_start_job_isolated_test_grant_v1(a.owner_id,a.shift_id,a.runtime_scope);
  ELSIF authority->>'origin'='OWNER_STANDING_ISOLATED_TEST_DELEGATION' THEN
   IF pg_catalog.to_regprocedure('reality_internal.current_isolated_maintenance_test_delegation_v1(uuid,uuid,jsonb)') IS NULL
   THEN RETURN NULL;END IF;
   current_grant:=reality_internal.current_isolated_maintenance_test_delegation_v1(a.owner_id,a.shift_id,a.runtime_scope);
  ELSE RETURN NULL;END IF;
  IF current_grant IS NULL OR authority->>'grant_id' IS DISTINCT FROM current_grant->>'grant_id'
   OR authority->>'grant_receipt_sha256' IS DISTINCT FROM current_grant->>'grant_receipt_sha256'
   OR authority->>'action' IS DISTINCT FROM current_grant->>'action'
   OR authority->>'retest_identity_sha256' IS DISTINCT FROM current_grant->>'retest_identity_sha256'
  THEN RETURN NULL;END IF;
  expected_receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.concat_ws('|',
   'APPROVED_ISOLATED_TEST',a.request_id::text,fp,a.owner_id::text,a.approved_at::text,authority::text),'UTF8')),'hex');
 END IF;
 execution_identity:=reality_internal.prepared_ci_execution_identity_v1(a.runtime_scope);
 IF execution_identity IS NULL OR a.approval_receipt_sha256 IS DISTINCT FROM expected_receipt THEN RETURN NULL; END IF;
 RETURN evidence||pg_catalog.jsonb_build_object(
  'status','EXACT_PREPARED_FROZEN_CI_INDEPENDENT_ADMISSION_VERIFIED',
  'independent_admission_verified',true,'approval_request_id',p_request_id,
  'approval_receipt_sha256',a.approval_receipt_sha256,'expires_at',a.expires_at,
  'execution_identity_sha256',execution_identity,
  'approved_runnable_commit_sha',a.runtime_scope->>'approved_runnable_commit_sha',
  'approved_runnable_artifact_sha256',a.runtime_scope->>'approved_runnable_artifact_sha256',
  'independent_isolation_proof_sha256',a.independent_isolation_proof_sha256,
  'prepared_ci_sandbox_session_id',a.runtime_scope->>'prepared_ci_sandbox_session_id',
  'prepared_ci_runner_proof_sha256',a.runtime_scope->>'prepared_ci_runner_proof_sha256',
  'dispatch_claim_required',true,'historical_dispatch_permitted',false,
  'ci_provider_dispatch_authorized',false)||CASE WHEN a.runtime_scope ? 'retest_identity_sha256' THEN pg_catalog.jsonb_build_object(
   'private_corrective_retest',pg_catalog.jsonb_build_object('attempt_id',a.runtime_scope->'retest_attempt_id',
    'attempt_number',a.runtime_scope->'retest_attempt_number','proposed_sha256',a.runtime_scope->'retest_proposed_sha256',
    'retest_scope_sha256',a.runtime_scope->'retest_scope_sha256','model_response_id',a.runtime_scope->'retest_model_response_id'))
   ELSE '{}'::jsonb END;
END $admission$;
REVOKE ALL ON FUNCTION public.reality_read_exact_prepared_maintenance_ci_admission_v1(uuid,uuid,text,text,uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_prepared_maintenance_ci_admission_v1(uuid,uuid,text,text,uuid)
 TO service_role;


-- A declared or already-selected independent review must not be bypassed
-- because its worker is still running or its release grant later expires.
-- Legacy isolated tests without a review requirement retain their old path.
CREATE OR REPLACE FUNCTION reality_internal.exact_prepared_ci_assertion_dispatch_ready_v1(p_request uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $review_ready$
 SELECT coalesce((
  SELECT CASE WHEN a.exact_test_dispatch ? 'reviewed_frozen_assertion' THEN EXISTS(
   SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 ir
   JOIN reality_internal.governed_preview_shift_worker_leases_v1 il
    ON il.claim_id::text=a.exact_test_dispatch#>>'{reviewed_frozen_assertion,reviewer_lease_id}'
    AND il.released_at>=ir.finished_at
   WHERE ir.run_id::text=a.exact_test_dispatch#>>'{reviewed_frozen_assertion,independent_reviewer_worker_run_id}'
    AND ir.status='COMPLETED' AND ir.finished_at IS NOT NULL)
  ELSE NOT (a.runtime_scope ? 'retest_identity_sha256')
   AND NOT coalesce((a.runtime_scope->'assertion_review_required') IS DISTINCT FROM 'false'::jsonb
    AND a.runtime_scope ? 'assertion_review_required',false)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 rev
    WHERE rev.owner_id=a.owner_id AND rev.shift_id=a.shift_id
    AND rev.capability_key='INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY'
    AND rev.runtime_scope @> pg_catalog.jsonb_build_object('approval_request_id',a.request_id,
     'original_work_id',a.runtime_scope->'original_work_id',
     'preparation_receipt_sha256',a.runtime_scope->'preparation_receipt_sha256',
     'frozen_test_source_sha256',a.runtime_scope->'frozen_test_source_sha256'))
  END
  FROM reality_internal.governed_worker_release_approvals_v1 a WHERE a.request_id=p_request
   AND a.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
 ),false)
$review_ready$;
REVOKE ALL ON FUNCTION reality_internal.exact_prepared_ci_assertion_dispatch_ready_v1(uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.exact_prepared_ci_assertion_dispatch_ready_v1(uuid) TO service_role;

-- Reuse the canonical resume queue. Only the existing notifier calls this
-- after it has chosen a separately authorized and independently observed release.
CREATE OR REPLACE FUNCTION reality_internal.stage_prepared_ci_approval_wake_v1(
 p_owner uuid,p_shift uuid,p_release text,p_plan text
) RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $prepared_wake$
DECLARE a record; e jsonb; original text; source text; h text; rev bigint; prior text; proof text; ev uuid;
 kind constant text:='PREPARED_CI_ADMISSION_APPROVED';
 action constant text:='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL; END IF;
 -- Do not fall back to a prior release or choose one of several candidates.
 SELECT t.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 t
 WHERE t.owner_id=p_owner AND t.shift_id=p_shift AND t.release_sha=p_release
  AND t.capability_key=action AND t.state='APPROVED_ONCE' AND t.claim_id IS NULL
  AND t.expires_at>pg_catalog.clock_timestamp() AND t.runtime_scope->>'plan_fingerprint'=p_plan
  AND coalesce(t.runtime_scope->>'maintenance_id','')~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 x
   WHERE x.shift_id=p_shift AND x.owner_id=p_owner AND x.signal_kind=kind
    AND x.original_work_id=t.runtime_scope->>'original_work_id'
    AND x.source_receipt_sha256=reality_internal.prepared_ci_execution_identity_v1(t.runtime_scope));
 IF NOT reality_internal.exact_prepared_ci_assertion_dispatch_ready_v1(a.request_id) THEN RETURN NULL;END IF;
 original:=a.runtime_scope->>'original_work_id';source:=a.runtime_scope->>'source_ref';
 proof:=reality_internal.prepared_ci_execution_identity_v1(a.runtime_scope);prior:=a.approval_receipt_sha256;
 IF proof IS NULL THEN RETURN NULL;END IF;
 e:=public.reality_read_exact_prepared_maintenance_ci_admission_v1(
  p_shift,(a.runtime_scope->>'maintenance_id')::uuid,original,a.runtime_scope->>'preparation_receipt_sha256',a.request_id);
 IF e IS NULL OR e->>'owner_id' IS DISTINCT FROM p_owner::text OR e->>'source_ref' IS DISTINCT FROM source
  OR coalesce(e->>'continuity_revision','')!~'^[1-9][0-9]{0,15}$'
  OR coalesce(e->>'continuity_head_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(e->>'prepared_ci_sandbox_session_id','')!~'^sbx_[A-Za-z0-9_-]{8,110}$'
  OR coalesce(e->>'prepared_ci_runner_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 h:=e->>'continuity_head_sha256';rev:=(e->>'continuity_revision')::bigint;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1
 (owner_id,shift_id,original_work_id,source_ref,condition_kind,continuity_head_sha256,continuity_revision,
  subscribed_receipt_sha256,next_qualified_action,unresolved_proof_gates,proposed_transition,state,last_signaled_receipt_sha256)
 VALUES(p_owner,p_shift,original,source,kind,h,rev,prior,action,'[]'::jsonb,'RECOVER','SHADOW_SIGNALED',proof)
 ON CONFLICT(shift_id,original_work_id,condition_kind) DO UPDATE
  SET continuity_head_sha256=excluded.continuity_head_sha256,continuity_revision=excluded.continuity_revision,
   subscribed_receipt_sha256=excluded.subscribed_receipt_sha256,last_signaled_receipt_sha256=excluded.last_signaled_receipt_sha256,
   updated_at=pg_catalog.clock_timestamp()
  WHERE final_loop_resume_conditions_v1.owner_id=excluded.owner_id AND final_loop_resume_conditions_v1.source_ref=excluded.source_ref
   AND final_loop_resume_conditions_v1.continuity_revision<=excluded.continuity_revision
   AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 x
    WHERE x.shift_id=p_shift AND x.owner_id=p_owner AND x.original_work_id=original
     AND x.signal_kind=kind AND x.state='SHADOW_PENDING');
 IF NOT FOUND THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1
 (owner_id,shift_id,original_work_id,source_ref,signal_kind,continuity_head_sha256,continuity_revision,
  previous_receipt_sha256,source_receipt_sha256,event_causality_sha256,signal_next_action,governed_wake_requested_at)
 VALUES(p_owner,p_shift,original,source,kind,h,rev,prior,proof,
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   p_shift::text||'|'||original||'|'||h||'|'||rev::text||'|'||prior||'|'||proof,'UTF8')),'hex'),
  action,pg_catalog.clock_timestamp())
 ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 RETURN ev;
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $prepared_wake$;
REVOKE ALL ON FUNCTION reality_internal.stage_prepared_ci_approval_wake_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.exact_prepared_ci_event_approval_current_v1(
 p_owner uuid,p_shift uuid,p_original text,p_source text,p_rev bigint,p_head text,
 p_proof text,p_receipt text,p_release text
) RETURNS boolean LANGUAGE plpgsql STABLE SET search_path='' AS $prepared_event$
DECLARE a record; d jsonb;
BEGIN
 SELECT t.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 t
 WHERE t.owner_id=p_owner AND t.shift_id=p_shift AND t.release_sha=p_release
  AND t.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  AND t.approval_receipt_sha256=p_receipt AND t.runtime_scope->>'original_work_id'=p_original
  AND t.runtime_scope->>'source_ref'=p_source AND reality_internal.prepared_ci_execution_identity_v1(t.runtime_scope)=p_proof
  AND coalesce(t.runtime_scope->>'maintenance_id','')~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$';
 d:=public.reality_read_exact_prepared_maintenance_ci_admission_v1(
  p_shift,(a.runtime_scope->>'maintenance_id')::uuid,p_original,a.runtime_scope->>'preparation_receipt_sha256',a.request_id);
 RETURN coalesce(d->>'continuity_head_sha256'=p_head AND d->>'continuity_revision'=p_rev::text
  AND d->>'source_ref'=p_source AND d->>'owner_id'=p_owner::text,false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN false;
END $prepared_event$;
REVOKE ALL ON FUNCTION reality_internal.exact_prepared_ci_event_approval_current_v1(uuid,uuid,text,text,bigint,text,text,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.exact_prepared_ci_event_approval_current_v1(uuid,uuid,text,text,bigint,text,text,text,text)
 TO service_role;

-- Find approval from the exact current Ledger preparation, never from an
-- HTTP request or a model suggestion. A different release cannot supply it.
CREATE OR REPLACE FUNCTION public.reality_resolve_prepared_ci_approval_for_release_v1(
 p_shift_id uuid,p_maintenance_id uuid,p_original_work_id text,
 p_preparation_receipt_sha256 text,p_release_sha text,p_event_id uuid,p_worker_run_id uuid
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $resolve$
DECLARE row_id uuid; evidence jsonb; matched jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_ADMISSION_SERVICE_ONLY'; END IF;
 IF coalesce(p_release_sha,'') !~ '^[a-f0-9]{40}$' THEN RETURN NULL; END IF;
 FOR row_id IN SELECT a.request_id FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.shift_id=p_shift_id AND a.release_sha=p_release_sha AND a.state='APPROVED_ONCE'
   AND a.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND a.runtime_scope->>'maintenance_id'=p_maintenance_id::text
   AND a.runtime_scope->>'original_work_id'=p_original_work_id
   AND a.runtime_scope->>'preparation_receipt_sha256'=p_preparation_receipt_sha256
 LOOP
  evidence:=public.reality_read_exact_prepared_maintenance_ci_admission_v1(
   p_shift_id,p_maintenance_id,p_original_work_id,p_preparation_receipt_sha256,row_id);
  IF evidence IS NOT NULL THEN
   IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.event_id=p_event_id AND e.governed_wake_worker_run_id=p_worker_run_id
    AND e.event_id::text IS DISTINCT FROM evidence->>'preparation_event_id'
    AND e.owner_id::text=evidence->>'owner_id' AND e.shift_id=p_shift_id
    AND e.original_work_id=p_original_work_id AND e.source_ref=evidence->>'source_ref'
    AND e.signal_kind='PREPARED_CI_ADMISSION_APPROVED'
    AND e.signal_next_action='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
    AND e.source_receipt_sha256=evidence->>'execution_identity_sha256'
    AND e.previous_receipt_sha256=evidence->>'approval_receipt_sha256'
    AND e.continuity_head_sha256=evidence->>'continuity_head_sha256'
    AND e.continuity_revision::text=evidence->>'continuity_revision')
   THEN CONTINUE; END IF;
   IF matched IS NOT NULL THEN RETURN NULL; END IF;
   matched:=evidence;
  END IF;
 END LOOP;
 RETURN matched;
END $resolve$;
REVOKE ALL ON FUNCTION public.reality_resolve_prepared_ci_approval_for_release_v1(uuid,uuid,text,text,text,uuid,uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_resolve_prepared_ci_approval_for_release_v1(uuid,uuid,text,text,text,uuid,uuid)
 TO service_role;

-- Keep dispatch identity outside the signed approval scope.
CREATE UNIQUE INDEX IF NOT EXISTS governed_exact_prepared_ci_provider_command_v1
 ON reality_internal.governed_worker_release_approvals_v1
 ((exact_test_dispatch->>'session_id'),(exact_test_dispatch->>'command_id'))
 WHERE exact_test_dispatch->>'state'='PROVIDER_RUN_PINNED';

-- Reserve exact execution authority once in the existing approval ledger.
-- The runner must call this only after independently matching its immutable
-- runnable artifact and immediately before its provider effect. A lost
-- response or a consumed approval cannot be used to acquire a second claim.
-- Keep both fences after expiry. Neither a new release nor uncertainty
-- about a completed provider effect can authorize another claim.
DO $prepared_claim_fence$
BEGIN
 DROP INDEX IF EXISTS reality_internal.governed_exact_prepared_ci_one_claim_v1;
 CREATE UNIQUE INDEX governed_exact_prepared_ci_one_claim_v1
  ON reality_internal.governed_worker_release_approvals_v1
  (owner_id,shift_id,(runtime_scope->>'maintenance_id'),(runtime_scope->>'original_work_id'),
   (runtime_scope->>'preparation_receipt_sha256'))
  WHERE capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND claim_id IS NOT NULL AND NOT (runtime_scope ? 'retest_attempt_id');
 CREATE UNIQUE INDEX IF NOT EXISTS governed_exact_prepared_ci_retest_one_claim_v1
  ON reality_internal.governed_worker_release_approvals_v1
  (owner_id,shift_id,(runtime_scope->>'maintenance_id'),(runtime_scope->>'original_work_id'),
   (runtime_scope->>'retest_attempt_id'))
  WHERE capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND claim_id IS NOT NULL AND runtime_scope ? 'retest_attempt_id';
END $prepared_claim_fence$;

-- Retire the draft claim that did not bind the approved private session.
DROP FUNCTION IF EXISTS public.reality_claim_exact_prepared_maintenance_ci_admission_v1(uuid,uuid,text,text,uuid,uuid,uuid,text,text);
CREATE OR REPLACE FUNCTION public.reality_claim_exact_prepared_maintenance_ci_admission_v1(
 p_shift_id uuid,p_maintenance_id uuid,p_original_work_id text,p_preparation_receipt_sha256 text,
 p_request_id uuid,p_worker_run_id uuid,p_lease_id uuid,
 p_runnable_commit_sha text,p_runnable_artifact_sha256 text,
 p_runner_session_id text,p_runner_proof_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $claim$
DECLARE admission jsonb; dispatch_claim uuid; t timestamptz; collision_constraint text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_ADMISSION_SERVICE_ONLY'; END IF;
 IF p_request_id IS NULL OR p_worker_run_id IS NULL OR p_lease_id IS NULL
  OR coalesce(p_runnable_commit_sha,'') !~ '^[a-f0-9]{40}$'
  OR coalesce(p_runnable_artifact_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
   OR coalesce(p_runner_session_id,'') !~ '^sbx_[A-Za-z0-9_-]{8,110}$'
   OR coalesce(p_runner_proof_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 -- Serialize the lookup and transition on the existing approval row.
 PERFORM 1 FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.request_id=p_request_id AND a.shift_id=p_shift_id
  AND a.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  AND a.state='APPROVED_ONCE' AND a.claim_id IS NULL
 FOR UPDATE OF a;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Serialize a delegated claim with revocation of its parent warrant.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.request_id=p_request_id
   AND pg_catalog.to_jsonb(a)#>>'{activation_authority,origin}' IN ('OWNER_STANDING_ISOLATED_TEST_DELEGATION','OWNER_EXACT_START_JOB_SCOPE'))
 THEN
  PERFORM 1 FROM reality_internal.governed_employee_completion_warrants_v1 w
  JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.request_id=p_request_id
   AND a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
  FOR UPDATE OF w;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 admission:=public.reality_read_exact_prepared_maintenance_ci_admission_v1(
  p_shift_id,p_maintenance_id,p_original_work_id,p_preparation_receipt_sha256,p_request_id);
 IF admission IS NULL OR p_worker_run_id::text IS NOT DISTINCT FROM admission->>'preparation_worker_run_id'
  OR admission->>'approved_runnable_commit_sha' IS DISTINCT FROM p_runnable_commit_sha
  OR admission->>'approved_runnable_artifact_sha256' IS DISTINCT FROM p_runnable_artifact_sha256
   OR admission->>'prepared_ci_sandbox_session_id' IS DISTINCT FROM p_runner_session_id
   OR admission->>'prepared_ci_runner_proof_sha256' IS DISTINCT FROM p_runner_proof_sha256
 THEN RETURN NULL; END IF;
 -- This lease belongs to the already-running, separately authorized
 -- dispatch worker, not the worker which generated the draft.
 PERFORM 1
 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.request_id=p_request_id
 WHERE w.worker_run_id=p_worker_run_id AND w.worker_lease_id=p_lease_id
  AND w.owner_id=a.owner_id AND w.shift_id=a.shift_id
  AND w.release_claim_id<>p_request_id AND w.running_release_sha=a.release_sha
  AND w.operating_lane='NORMAL_SIGNED_SHIFT'
  AND a.capability_key=ANY(w.registered_capabilities)
  AND r.status='STARTED' AND r.finished_at IS NULL AND r.started_at>=l.claimed_at
  AND w.recorded_at>=r.started_at
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp()
 FOR UPDATE OF w,r,l;
 IF NOT FOUND THEN RETURN NULL; END IF;
 t:=pg_catalog.clock_timestamp();
 dispatch_claim:=pg_catalog.gen_random_uuid();
 UPDATE reality_internal.governed_worker_release_approvals_v1 a
 SET state='CLAIMED_ONCE',claim_id=dispatch_claim,claimed_at=t,
     exact_test_dispatch=pg_catalog.jsonb_build_object(
      'state','CLAIMED_OUTCOME_UNCONFIRMED','worker_run_id',p_worker_run_id,'lease_id',p_lease_id,
      'session_id',p_runner_session_id,'runner_proof_sha256',p_runner_proof_sha256,
      'execution_identity_sha256',admission->>'execution_identity_sha256')||
      CASE WHEN a.exact_test_dispatch ? 'reviewed_frozen_assertion'
       THEN pg_catalog.jsonb_build_object('reviewed_frozen_assertion',a.exact_test_dispatch->'reviewed_frozen_assertion')
       ELSE '{}'::jsonb END
 WHERE a.request_id=p_request_id AND a.shift_id=p_shift_id
  AND a.state='APPROVED_ONCE' AND a.claim_id IS NULL AND a.expires_at>t
  AND a.approval_receipt_sha256=admission->>'approval_receipt_sha256'
  AND reality_internal.exact_prepared_ci_assertion_dispatch_ready_v1(a.request_id)
  AND (a.exact_test_dispatch#>>'{reviewed_frozen_assertion,independent_reviewer_worker_run_id}')
   IS DISTINCT FROM p_worker_run_id::text
  AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
   WHERE l.claim_id=p_lease_id AND l.released_at IS NULL AND l.lease_expires_at>t);
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN admission||pg_catalog.jsonb_build_object(
  'status','EXACT_PREPARED_FROZEN_CI_DISPATCH_AUTHORITY_CLAIMED_ONCE',
  'dispatch_claim_id',dispatch_claim,'dispatch_worker_run_id',p_worker_run_id,
  'dispatch_claim_required',false,'read_only',false,'dispatch_attempted',false,
  'independent_ci_verified',false,'ci_provider_dispatch_authorized',true,
  'execution_authorized',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false);
EXCEPTION WHEN unique_violation THEN
 GET STACKED DIAGNOSTICS collision_constraint=CONSTRAINT_NAME;
 IF collision_constraint IN ('governed_exact_prepared_ci_one_claim_v1','governed_exact_prepared_ci_retest_one_claim_v1') THEN RETURN NULL; END IF;
 RAISE;
END $claim$;
REVOKE ALL ON FUNCTION public.reality_claim_exact_prepared_maintenance_ci_admission_v1(uuid,uuid,text,text,uuid,uuid,uuid,text,text,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_exact_prepared_maintenance_ci_admission_v1(uuid,uuid,text,text,uuid,uuid,uuid,text,text,text,text)
 TO service_role;

-- Called after the provider returns an opaque command identity. A repeated
-- receipt read can recover the same pin; a different command cannot replace
-- it. An absent pin leaves an unresolved claim, never another dispatch.
CREATE OR REPLACE FUNCTION public.reality_pin_exact_prepared_ci_provider_run_v1(
 p_request_id uuid,p_claim_id uuid,p_worker_run_id uuid,p_lease_id uuid,
 p_session_id text,p_command_id text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $pin$
DECLARE a record; scope jsonb; dispatch jsonb; collision_constraint text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_PIN_SERVICE_ONLY'; END IF;
 IF p_request_id IS NULL OR p_claim_id IS NULL OR p_worker_run_id IS NULL OR p_lease_id IS NULL
   OR coalesce(p_session_id,'') !~ '^sbx_[A-Za-z0-9_-]{8,110}$'
   OR coalesce(p_command_id,'') !~ '^cmd_[A-Za-z0-9_-]{8,110}$' THEN RETURN NULL; END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.claim_id=p_claim_id AND r.state='CLAIMED_ONCE'
 AND r.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
 FOR UPDATE OF r;
 IF NOT FOUND THEN RETURN NULL; END IF;
 scope:=a.runtime_scope;
 dispatch:=a.exact_test_dispatch;
 IF dispatch IS NULL OR dispatch->>'worker_run_id' IS DISTINCT FROM p_worker_run_id::text
   OR dispatch->>'lease_id' IS DISTINCT FROM p_lease_id::text
   OR dispatch->>'session_id' IS DISTINCT FROM p_session_id
   OR scope->>'prepared_ci_sandbox_session_id' IS DISTINCT FROM p_session_id
 THEN RETURN NULL; END IF;
 IF dispatch->>'state'='CLAIMED_OUTCOME_UNCONFIRMED' THEN
   PERFORM 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
    WHERE l.claim_id=p_lease_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
    FOR UPDATE OF l;
   IF NOT FOUND THEN RETURN NULL; END IF;
   dispatch:=dispatch||pg_catalog.jsonb_build_object(
    'state','PROVIDER_RUN_PINNED','command_id',p_command_id,'pinned_at',pg_catalog.clock_timestamp());
   UPDATE reality_internal.final_loop_resume_events_v1 ev
   SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
   WHERE ev.owner_id=a.owner_id AND ev.shift_id=a.shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
    AND ev.state='SHADOW_PENDING' AND ev.signal_kind='PREPARED_CI_ADMISSION_APPROVED'
    AND ev.previous_receipt_sha256=a.approval_receipt_sha256
    AND ev.source_receipt_sha256=reality_internal.prepared_ci_execution_identity_v1(scope)
    AND ev.original_work_id=scope->>'original_work_id' AND ev.source_ref=scope->>'source_ref';
   IF NOT FOUND THEN RETURN NULL; END IF;
   UPDATE reality_internal.governed_worker_release_approvals_v1 r SET exact_test_dispatch=dispatch
   WHERE r.request_id=p_request_id AND r.claim_id=p_claim_id;
 ELSIF dispatch->>'state' IS DISTINCT FROM 'PROVIDER_RUN_PINNED'
    OR dispatch->>'command_id' IS DISTINCT FROM p_command_id THEN RETURN NULL;
 END IF;
 RETURN pg_catalog.jsonb_build_object(
   'status','EXACT_PREPARED_CI_PROVIDER_RUN_PINNED_AWAITING_INDEPENDENT_VERIFICATION',
   'approval_request_id',p_request_id,'dispatch_claim_id',p_claim_id,
   'original_work_id',scope->>'original_work_id','shift_id',a.shift_id,
   'maintenance_id',scope->>'maintenance_id','preparation_receipt_sha256',scope->>'preparation_receipt_sha256',
   'frozen_test_source_sha256',scope->>'frozen_test_source_sha256',
   'execution_identity_sha256',reality_internal.prepared_ci_execution_identity_v1(scope),
   'runner_session_id',p_session_id,'provider_command_id',p_command_id,
   'independent_ci_verified',false,'installation_authorized',false,
   'replay_authorized',false,'original_job_completed',false,'production_changed',false);
EXCEPTION WHEN unique_violation THEN
 GET STACKED DIAGNOSTICS collision_constraint=CONSTRAINT_NAME;
 IF collision_constraint='governed_exact_prepared_ci_provider_command_v1' THEN RETURN NULL; END IF;
 RAISE;
END $pin$;
REVOKE ALL ON FUNCTION public.reality_pin_exact_prepared_ci_provider_run_v1(uuid,uuid,uuid,uuid,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_pin_exact_prepared_ci_provider_run_v1(uuid,uuid,uuid,uuid,text,text)
 TO service_role;

-- The independent verifier gets only the exact pinned command, not test bytes
-- or permission to execute. Do not use the historical GitHub run as a fallback.
CREATE OR REPLACE FUNCTION public.reality_read_exact_prepared_ci_provider_run_v1(
 p_shift_id uuid,p_maintenance_id uuid,p_original_work_id text,
 p_preparation_receipt_sha256 text,p_request_id uuid
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $read_run$
DECLARE reply jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_PIN_SERVICE_ONLY'; END IF;
 SELECT pg_catalog.jsonb_build_object(
  'status','EXACT_PREPARED_CI_PROVIDER_RUN_PINNED_AWAITING_INDEPENDENT_VERIFICATION',
  'approval_request_id',a.request_id,'dispatch_claim_id',a.claim_id,'owner_id',a.owner_id,
  'original_work_id',p_original_work_id,'shift_id',a.shift_id,'maintenance_id',p_maintenance_id,
  'preparation_receipt_sha256',p_preparation_receipt_sha256,
  'source_ref',a.runtime_scope->>'source_ref','source_head_sha',a.runtime_scope->>'source_head_sha',
  'continuity_root_id',a.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',a.runtime_scope->'continuity_revision',
  'frozen_test_source_sha256',a.runtime_scope->>'frozen_test_source_sha256',
  'runner_session_id',a.exact_test_dispatch->>'session_id',
  'provider_command_id',a.exact_test_dispatch->>'command_id',
  'runner_proof_sha256',a.exact_test_dispatch->>'runner_proof_sha256',
  'execution_identity_sha256',reality_internal.prepared_ci_execution_identity_v1(a.runtime_scope),
  'dispatch_worker_run_id',a.exact_test_dispatch->>'worker_run_id',
  'independent_ci_verified',false,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false)||
 CASE WHEN a.exact_test_dispatch ? 'reviewed_frozen_assertion' THEN
  pg_catalog.jsonb_build_object('reviewed_frozen_assertion',a.exact_test_dispatch->'reviewed_frozen_assertion')
  ELSE '{}'::jsonb END||CASE WHEN a.runtime_scope ? 'retest_identity_sha256' THEN pg_catalog.jsonb_build_object(
   'private_corrective_retest',pg_catalog.jsonb_build_object('attempt_id',a.runtime_scope->'retest_attempt_id',
    'attempt_number',a.runtime_scope->'retest_attempt_number','proposed_sha256',a.runtime_scope->'retest_proposed_sha256',
    'retest_scope_sha256',a.runtime_scope->'retest_scope_sha256','model_response_id',a.runtime_scope->'retest_model_response_id'))
   ELSE '{}'::jsonb END
 INTO reply FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.request_id=p_request_id AND a.shift_id=p_shift_id AND a.claim_id IS NOT NULL
  AND a.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  AND a.state='CLAIMED_ONCE'
  AND a.runtime_scope->>'maintenance_id'=p_maintenance_id::text
  AND a.runtime_scope->>'original_work_id'=p_original_work_id
  AND a.runtime_scope->>'preparation_receipt_sha256'=p_preparation_receipt_sha256
  AND a.exact_test_dispatch->>'state'='PROVIDER_RUN_PINNED'
  AND a.exact_test_dispatch->>'session_id'=a.runtime_scope->>'prepared_ci_sandbox_session_id'
  AND a.exact_test_dispatch->>'runner_proof_sha256'=a.runtime_scope->>'prepared_ci_runner_proof_sha256';
 RETURN reply;
END $read_run$;
REVOKE ALL ON FUNCTION public.reality_read_exact_prepared_ci_provider_run_v1(uuid,uuid,text,text,uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_prepared_ci_provider_run_v1(uuid,uuid,text,text,uuid)
 TO service_role;

-- A completed and released dispatch with an immutable command pin can
-- request a different signed worker for provider readback. No test command
-- or original operation is authorized by this handoff.
CREATE OR REPLACE FUNCTION reality_internal.read_prepared_ci_verification_demand_v1(
 p_owner uuid,p_shift uuid,p_release text,p_plan text,p_original text DEFAULT NULL,p_pin text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path='' AS $verify_demand$
DECLARE a record; d jsonb; r jsonb; k text;
BEGIN
 SELECT t.* INTO STRICT a
 FROM reality_internal.governed_worker_release_approvals_v1 t
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id::text=t.exact_test_dispatch->>'worker_run_id'
  AND w.worker_lease_id::text=t.exact_test_dispatch->>'lease_id'
  AND w.owner_id=t.owner_id AND w.shift_id=t.shift_id AND w.running_release_sha=t.release_sha
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
 JOIN reality_internal.final_loop_resume_events_v1 ev
  ON ev.governed_wake_worker_run_id=w.worker_run_id AND ev.owner_id=t.owner_id AND ev.shift_id=t.shift_id
  AND ev.original_work_id=t.runtime_scope->>'original_work_id' AND ev.source_ref=t.runtime_scope->>'source_ref'
  AND ev.previous_receipt_sha256=t.approval_receipt_sha256
  AND ev.source_receipt_sha256=reality_internal.prepared_ci_execution_identity_v1(t.runtime_scope)
  AND ev.continuity_revision::text=t.runtime_scope->>'continuity_revision'
  AND ev.continuity_head_sha256=t.runtime_scope->>'continuity_head_sha256'
 WHERE t.owner_id=p_owner AND t.shift_id=p_shift AND t.release_sha=p_release
  AND t.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  AND t.capability_key=ANY(w.registered_capabilities) AND w.operating_lane='NORMAL_SIGNED_SHIFT'
  AND t.runtime_scope->>'plan_fingerprint'=p_plan AND t.state='CLAIMED_ONCE' AND t.claim_id IS NOT NULL
  AND coalesce(t.runtime_scope->>'maintenance_id','')~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  AND t.exact_test_dispatch->>'state'='PROVIDER_RUN_PINNED'
  AND NOT (t.exact_test_dispatch ? 'independent_process_observation')
  AND t.exact_test_dispatch->>'session_id'=t.runtime_scope->>'prepared_ci_sandbox_session_id'
  AND t.exact_test_dispatch->>'runner_proof_sha256'=t.runtime_scope->>'prepared_ci_runner_proof_sha256'
  AND (p_original IS NULL OR t.runtime_scope->>'original_work_id'=p_original)
  AND (p_pin IS NULL OR p_pin='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_object('approval_request_id',t.request_id,'dispatch_claim_id',t.claim_id,
    'command_id',t.exact_test_dispatch->>'command_id','session_id',t.exact_test_dispatch->>'session_id',
    'dispatch_worker_run_id',t.exact_test_dispatch->>'worker_run_id',
    'preparation_receipt_sha256',t.runtime_scope->>'preparation_receipt_sha256',
    'continuity_head_sha256',t.runtime_scope->>'continuity_head_sha256',
    'continuity_revision',t.runtime_scope->'continuity_revision')::text,'UTF8')),'hex'))
  AND ev.state='SHADOW_OBSERVED' AND ev.signal_kind='PREPARED_CI_ADMISSION_APPROVED'
  AND ev.observed_at<=run.finished_at AND run.status='COMPLETED'
  AND run.worker_stage='EXACT_PREPARED_CI_SIGNED_DISPATCH' AND l.released_at>=run.finished_at
  AND (p_pin IS NOT NULL OR NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 prior
   WHERE prior.owner_id=t.owner_id AND prior.shift_id=t.shift_id AND prior.original_work_id=ev.original_work_id
    AND prior.signal_kind='PREPARED_CI_COMMAND_PINNED' AND prior.previous_receipt_sha256=ev.source_receipt_sha256));
 d:=reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(p_shift,
  (a.runtime_scope->>'maintenance_id')::uuid,a.runtime_scope->>'original_work_id',a.runtime_scope->>'preparation_receipt_sha256');
 IF d IS NULL OR d->>'owner_id' IS DISTINCT FROM p_owner::text
  OR d->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
  OR d->>'continuity_revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
  OR d->>'source_ref' IS DISTINCT FROM a.runtime_scope->>'source_ref' THEN RETURN NULL; END IF;
 r:=pg_catalog.jsonb_build_object('approval_request_id',a.request_id,'dispatch_claim_id',a.claim_id,
  'command_id',a.exact_test_dispatch->>'command_id','session_id',a.exact_test_dispatch->>'session_id',
  'dispatch_worker_run_id',a.exact_test_dispatch->>'worker_run_id',
  'preparation_receipt_sha256',d->>'preparation_receipt_sha256',
  'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision');
 k:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(r::text,'UTF8')),'hex');
 IF p_pin IS NOT NULL AND p_pin<>k THEN RETURN NULL; END IF;
 RETURN d||pg_catalog.jsonb_build_object('verification_read_only',true,
  'approval_request_id',a.request_id,'dispatch_worker_run_id',r->>'dispatch_worker_run_id',
  'execution_identity_sha256',reality_internal.prepared_ci_execution_identity_v1(a.runtime_scope),
  'pin_receipt_sha256',k);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $verify_demand$;
REVOKE ALL ON FUNCTION reality_internal.read_prepared_ci_verification_demand_v1(uuid,uuid,text,text,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_prepared_ci_verification_demand_v1(uuid,uuid,text,text,text,text)
 TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_prepared_ci_verification_wake_v1(
 p_owner uuid,p_shift uuid,p_release text,p_plan text
) RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $verify_wake$
DECLARE d jsonb; o text; src text; h text; rev bigint; prior text; proof text; ev uuid;
 kind constant text:='PREPARED_CI_COMMAND_PINNED';
 action constant text:='READ_EXACT_PREPARED_PRIVATE_CI_OUTCOME_NO_REPLAY';
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL; END IF;
 d:=reality_internal.read_prepared_ci_verification_demand_v1(p_owner,p_shift,p_release,p_plan);
 IF d IS NULL OR coalesce(d->>'continuity_revision','')!~'^[1-9][0-9]{0,15}$' THEN RETURN NULL; END IF;
 o:=d->>'original_work_id';src:=d->>'source_ref';h:=d->>'continuity_head_sha256';
 rev:=(d->>'continuity_revision')::bigint;prior:=d->>'execution_identity_sha256';proof:=d->>'pin_receipt_sha256';
 IF prior IS NULL THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1
 (owner_id,shift_id,original_work_id,source_ref,condition_kind,continuity_head_sha256,continuity_revision,
  subscribed_receipt_sha256,next_qualified_action,unresolved_proof_gates,proposed_transition,state,last_signaled_receipt_sha256)
 VALUES(p_owner,p_shift,o,src,kind,h,rev,prior,action,'[]'::jsonb,'RECOVER','SHADOW_SIGNALED',proof)
 ON CONFLICT(shift_id,original_work_id,condition_kind) DO UPDATE
 SET continuity_head_sha256=excluded.continuity_head_sha256,continuity_revision=excluded.continuity_revision,
  subscribed_receipt_sha256=excluded.subscribed_receipt_sha256,last_signaled_receipt_sha256=excluded.last_signaled_receipt_sha256,
  updated_at=pg_catalog.clock_timestamp()
 WHERE final_loop_resume_conditions_v1.owner_id=excluded.owner_id AND final_loop_resume_conditions_v1.source_ref=excluded.source_ref
  AND final_loop_resume_conditions_v1.continuity_revision<=excluded.continuity_revision
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 x
   WHERE x.shift_id=p_shift AND x.owner_id=p_owner AND x.original_work_id=o
    AND x.signal_kind=kind AND x.state='SHADOW_PENDING');
 IF NOT FOUND THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1
 (owner_id,shift_id,original_work_id,source_ref,signal_kind,continuity_head_sha256,continuity_revision,
  previous_receipt_sha256,source_receipt_sha256,event_causality_sha256,signal_next_action,governed_wake_requested_at)
 VALUES(p_owner,p_shift,o,src,kind,h,rev,prior,proof,
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   p_shift::text||'|'||o||'|'||h||'|'||rev::text||'|'||prior||'|'||proof,'UTF8')),'hex'),
  action,pg_catalog.clock_timestamp())
 ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 RETURN ev;
END $verify_wake$;
REVOKE ALL ON FUNCTION reality_internal.stage_prepared_ci_verification_wake_v1(uuid,uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Retain an independent provider observation without manufacturing a test
-- verdict. The dispatch worker cannot write its own observation, and neither
-- a nonzero exit nor an unavailable runner is a confirmed failure of the test.
CREATE OR REPLACE FUNCTION public.reality_record_exact_prepared_ci_exit_observation_v1(
 p_request_id uuid,p_claim_id uuid,p_session_id text,p_command_id text,
 p_verifier_run_id uuid,p_verifier_lease_id uuid,p_exit_code integer
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $observe$
DECLARE a record; d jsonb; evidence jsonb; receipt text; stored jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_OBSERVATION_SERVICE_ONLY'; END IF;
 IF p_verifier_run_id IS NULL OR p_verifier_lease_id IS NULL OR p_exit_code IS NULL
  OR p_exit_code NOT BETWEEN 0 AND 255 THEN RETURN NULL; END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.claim_id=p_claim_id AND r.state='CLAIMED_ONCE'
 AND r.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
 FOR UPDATE OF r;
 IF NOT FOUND THEN RETURN NULL; END IF;
 d:=a.exact_test_dispatch;
 IF d->>'state' IS DISTINCT FROM 'PROVIDER_RUN_PINNED'
  OR d->>'session_id' IS DISTINCT FROM p_session_id OR d->>'command_id' IS DISTINCT FROM p_command_id
  OR d->>'worker_run_id'=p_verifier_run_id::text OR d->>'lease_id'=p_verifier_lease_id::text
  OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
   JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
   JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
   JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=w.worker_run_id
    AND ev.owner_id=a.owner_id AND ev.shift_id=a.shift_id
    AND ev.original_work_id=a.runtime_scope->>'original_work_id' AND ev.source_ref=a.runtime_scope->>'source_ref'
    AND ev.continuity_head_sha256=a.runtime_scope->>'continuity_head_sha256'
    AND ev.continuity_revision::text=a.runtime_scope->>'continuity_revision'
    AND ev.previous_receipt_sha256=reality_internal.prepared_ci_execution_identity_v1(a.runtime_scope)
    AND ev.signal_next_action='READ_EXACT_PREPARED_PRIVATE_CI_OUTCOME_NO_REPLAY'
    AND ev.signal_kind='PREPARED_CI_COMMAND_PINNED' AND ev.state IN ('SHADOW_PENDING','SHADOW_OBSERVED')
    AND (d ? 'independent_process_observation' OR reality_internal.read_prepared_ci_verification_demand_v1(
     a.owner_id,a.shift_id,a.release_sha,a.runtime_scope->>'plan_fingerprint',
     ev.original_work_id,ev.source_receipt_sha256) IS NOT NULL)
   WHERE w.worker_run_id=p_verifier_run_id AND w.worker_lease_id=p_verifier_lease_id
    AND w.owner_id=a.owner_id AND w.shift_id=a.shift_id AND w.running_release_sha=a.release_sha
    AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND ev.governed_wake_requested_at IS NOT NULL
    AND 'READ_EXACT_PREPARED_PRIVATE_CI_OUTCOME_NO_REPLAY'=ANY(w.registered_capabilities)
    AND r.status='STARTED' AND r.started_at>=(d->>'pinned_at')::timestamptz AND r.finished_at IS NULL
    AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
    AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RETURN NULL; END IF;
 evidence:=pg_catalog.jsonb_build_object('evidence_kind','EXACT_PRIVATE_CI_PROVIDER_PROCESS_EXIT_ONLY',
  'approval_request_id',p_request_id,'dispatch_claim_id',p_claim_id,'provider_command_id',p_command_id,
  'runner_session_id',p_session_id,'runner_proof_sha256',d->>'runner_proof_sha256',
  'original_work_id',a.runtime_scope->>'original_work_id','owner_id',a.owner_id,'shift_id',a.shift_id,
  'source_ref',a.runtime_scope->>'source_ref','continuity_root_id',a.runtime_scope->>'continuity_root_id',
  'continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256','continuity_revision',a.runtime_scope->'continuity_revision',
  'preparation_receipt_sha256',a.runtime_scope->>'preparation_receipt_sha256',
  'frozen_test_source_sha256',a.runtime_scope->>'frozen_test_source_sha256',
  'provider_exit_code',p_exit_code,'independent_worker_run_id',p_verifier_run_id,
  'test_verdict_verified',false,'execution_authorized',false,'installation_authorized',false,
  'original_job_completed',false,'replay_authorized',false,'production_changed',false);
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 stored:=d->'independent_process_observation';
 IF stored IS NOT NULL THEN
  RETURN CASE WHEN stored->>'receipt_sha256'=receipt THEN stored ELSE NULL END;
 END IF;
 evidence:=evidence||pg_catalog.jsonb_build_object('status','EXACT_PRIVATE_CI_EXIT_OBSERVATION_RECORDED',
  'receipt_sha256',receipt);
 UPDATE reality_internal.final_loop_resume_events_v1 ev SET state='SHADOW_OBSERVED',observed_at=clock_timestamp()
 WHERE ev.governed_wake_worker_run_id=p_verifier_run_id AND ev.owner_id=a.owner_id AND ev.shift_id=a.shift_id
 AND ev.original_work_id=a.runtime_scope->>'original_work_id'
 AND ev.signal_kind='PREPARED_CI_COMMAND_PINNED' AND ev.state='SHADOW_PENDING';
 IF NOT FOUND THEN RETURN NULL; END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 r
 SET exact_test_dispatch=d||pg_catalog.jsonb_build_object('independent_process_observation',evidence)
 WHERE r.request_id=p_request_id AND r.claim_id=p_claim_id;
 RETURN evidence;
END $observe$;
REVOKE ALL ON FUNCTION public.reality_record_exact_prepared_ci_exit_observation_v1(uuid,uuid,text,text,uuid,uuid,integer)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_prepared_ci_exit_observation_v1(uuid,uuid,text,text,uuid,uuid,integer)
 TO service_role;

-- Stage one review event from a separately activated review release, not
-- from the draft author, a test result, or a generic maintenance warrant.
CREATE OR REPLACE FUNCTION reality_internal.stage_exact_prepared_ci_assertion_review_wake_v1(p_review_claim_id uuid)
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $review_wake$
DECLARE r record; a record; prep jsonb; h text; rev bigint; prior text; proof text; ev uuid;
 action constant text:='INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY';
 kind constant text:='PREPARED_CI_ASSERTION_REVIEW';
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL;END IF;
 SELECT x.* INTO STRICT r FROM reality_internal.governed_worker_release_approvals_v1 x
 WHERE x.claim_id=p_review_claim_id AND x.state='CLAIMED_ONCE' AND x.capability_key=action
  AND x.claimed_at IS NOT NULL AND x.expires_at>pg_catalog.clock_timestamp()
  AND coalesce(x.runtime_scope->>'reviewed_assertion_sha256','') ~ '^sha256:[a-f0-9]{64}$'
  AND coalesce(x.runtime_scope->>'independent_review_receipt_sha256','') ~ '^sha256:[a-f0-9]{64}$'
  AND pg_catalog.jsonb_typeof(x.runtime_scope->'assertion_review_contract')='object'
  AND x.runtime_scope @> '{"target_environment":"CANONICAL_BENCHMARK_PREVIEW",
    "assertion_review_only":true,"child_execution_enabled":false,"parent_delivery_enabled":false,
    "installation_authorized":false,"production_changed":false}'::jsonb
 FOR UPDATE OF x;
 SELECT x.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 x
 WHERE x.request_id::text=r.runtime_scope->>'approval_request_id'
  AND x.owner_id=r.owner_id AND x.shift_id=r.shift_id AND x.state='APPROVED_ONCE'
  AND x.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  AND x.request_id<>r.request_id AND x.claim_id IS NULL AND x.expires_at>pg_catalog.clock_timestamp()
  AND NOT coalesce(x.exact_test_dispatch ? 'reviewed_frozen_assertion',false)
 FOR UPDATE OF x;
 prep:=reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(a.shift_id,
  (a.runtime_scope->>'maintenance_id')::uuid,a.runtime_scope->>'original_work_id',
  a.runtime_scope->>'preparation_receipt_sha256');
 IF NOT reality_internal.exact_prepared_ci_approval_scope_current_v1(a.owner_id,a.shift_id,a.runtime_scope)
  OR NOT coalesce(r.runtime_scope @> pg_catalog.jsonb_build_object(
    'plan_fingerprint',a.runtime_scope->'plan_fingerprint','owner_id',a.owner_id,'shift_id',a.shift_id,
    'maintenance_id',prep->'maintenance_id','original_work_id',prep->'original_work_id',
    'source_ref',prep->'source_ref','source_head_sha',prep->'source_head_sha',
    'continuity_root_id',prep->'continuity_root_id','continuity_head_sha256',prep->'continuity_head_sha256',
    'continuity_revision',prep->'continuity_revision','preparation_receipt_sha256',prep->'preparation_receipt_sha256',
    'frozen_test_source_sha256',prep->'frozen_test_source_sha256'),false)
 THEN RETURN NULL;END IF;
 h:=prep->>'continuity_head_sha256';rev:=(prep->>'continuity_revision')::bigint;
 prior:=prep->>'preparation_receipt_sha256';proof:=r.runtime_scope->>'independent_review_receipt_sha256';
 IF prior IS NULL OR proof=prior OR EXISTS(
  SELECT 1 FROM reality_internal.final_loop_resume_events_v1 x WHERE x.owner_id=a.owner_id AND x.shift_id=a.shift_id
   AND x.original_work_id=prep->>'original_work_id' AND x.signal_kind=kind AND x.previous_receipt_sha256=prior)
 THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1
 (owner_id,shift_id,original_work_id,source_ref,condition_kind,continuity_head_sha256,continuity_revision,
  subscribed_receipt_sha256,next_qualified_action,unresolved_proof_gates,proposed_transition,state,last_signaled_receipt_sha256)
 VALUES(a.owner_id,a.shift_id,prep->>'original_work_id',prep->>'source_ref',kind,h,rev,prior,action,
  '[]'::jsonb,'RECOVER','SHADOW_SIGNALED',proof)
 ON CONFLICT(shift_id,original_work_id,condition_kind) DO UPDATE
 SET continuity_head_sha256=excluded.continuity_head_sha256,continuity_revision=excluded.continuity_revision,
  subscribed_receipt_sha256=excluded.subscribed_receipt_sha256,last_signaled_receipt_sha256=excluded.last_signaled_receipt_sha256,
  updated_at=pg_catalog.clock_timestamp()
 WHERE final_loop_resume_conditions_v1.owner_id=excluded.owner_id AND final_loop_resume_conditions_v1.source_ref=excluded.source_ref
  AND final_loop_resume_conditions_v1.continuity_revision<=excluded.continuity_revision;
 IF NOT FOUND THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1
 (owner_id,shift_id,original_work_id,source_ref,signal_kind,continuity_head_sha256,continuity_revision,
  previous_receipt_sha256,source_receipt_sha256,event_causality_sha256,signal_next_action,
  release_continuation_claim_id,governed_wake_requested_at)
 VALUES(a.owner_id,a.shift_id,prep->>'original_work_id',prep->>'source_ref',kind,h,rev,prior,proof,
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   a.shift_id::text||'|'||(prep->>'original_work_id')||'|'||h||'|'||rev::text||'|'||prior||'|'||proof,'UTF8')),'hex'),
  action,r.claim_id,pg_catalog.clock_timestamp())
 ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 RETURN ev;
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $review_wake$;
REVOKE ALL ON FUNCTION reality_internal.stage_exact_prepared_ci_assertion_review_wake_v1(uuid)
 FROM PUBLIC,anon,authenticated,service_role;

-- Publish the separately signed review against the exact frozen bytes,
-- after preparation and before the existing provider dispatch claim.
CREATE OR REPLACE FUNCTION public.reality_publish_exact_prepared_ci_assertion_review_v1(
 p_request_id uuid,p_review_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_contract jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $review_publish$
DECLARE a record; e record; prep jsonb; identity jsonb; bound jsonb; stored jsonb; digest text; action constant text:=
 'INDEPENDENTLY_REVIEW_EXACT_PREPARED_CI_ASSERTION_NO_REPLAY';
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_ASSERTION_REVIEW_SERVICE_ONLY';END IF;
 IF pg_catalog.jsonb_typeof(p_contract) IS DISTINCT FROM 'object' OR length(p_contract::text)>600
  OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(p_contract))<>4
  OR NOT coalesce(p_contract @> '{"schema":"reality-reviewed-frozen-assertion-v1"}'::jsonb,false)
  OR coalesce(p_contract->>'assertion_name','') !~ '^[A-Za-z0-9][A-Za-z0-9 _.:()-]{2,99}$'
  OR coalesce(p_contract->>'expected_failure_message','') !~ '^[A-Za-z0-9][A-Za-z0-9 _.:()-]{7,119}$'
  OR coalesce(p_contract->>'expected_value','') !~ '^[A-Za-z0-9][A-Za-z0-9 _.:()-]{0,79}$'
  OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_each(p_contract) x WHERE pg_catalog.jsonb_typeof(x.value)<>'string')
 THEN RETURN NULL;END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.claim_id IS NULL AND r.state='APPROVED_ONCE'
  AND r.expires_at>pg_catalog.clock_timestamp()
  AND r.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
 FOR UPDATE OF r;
 IF NOT FOUND THEN RETURN NULL;END IF;
 prep:=reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(a.shift_id,
  (a.runtime_scope->>'maintenance_id')::uuid,a.runtime_scope->>'original_work_id',
  a.runtime_scope->>'preparation_receipt_sha256');
 IF prep IS NULL OR prep->>'owner_id' IS DISTINCT FROM a.owner_id::text
  OR prep->>'preparation_worker_run_id'=p_worker_run_id::text
  OR NOT reality_internal.exact_prepared_ci_approval_scope_current_v1(a.owner_id,a.shift_id,a.runtime_scope)
 THEN RETURN NULL;END IF;
 identity:=pg_catalog.jsonb_build_object('approval_request_id',p_request_id,'owner_id',a.owner_id,
  'shift_id',a.shift_id,'maintenance_id',prep->'maintenance_id','original_work_id',prep->'original_work_id',
  'source_ref',prep->'source_ref','source_head_sha',prep->'source_head_sha',
  'continuity_root_id',prep->'continuity_root_id','continuity_head_sha256',prep->'continuity_head_sha256',
  'continuity_revision',prep->'continuity_revision','preparation_receipt_sha256',prep->'preparation_receipt_sha256',
  'frozen_test_source_sha256',prep->'frozen_test_source_sha256');
 SELECT ev.source_receipt_sha256, rev.runtime_scope INTO STRICT e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=p_worker_run_id
  AND w.worker_lease_id=p_lease_id AND w.release_claim_id=ev.release_continuation_claim_id
  AND w.owner_id=a.owner_id AND w.shift_id=a.shift_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
  AND action=ANY(w.registered_capabilities)
 JOIN reality_internal.governed_worker_release_approvals_v1 rev ON rev.claim_id=w.release_claim_id
  AND rev.request_id<>a.request_id AND rev.owner_id=w.owner_id AND rev.shift_id=w.shift_id
  AND rev.release_sha=w.running_release_sha AND rev.capability_key=action
  AND rev.state='CLAIMED_ONCE' AND rev.expires_at>pg_catalog.clock_timestamp()
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
  AND l.released_at IS NULL AND l.worker_key='preview-governed-employee-shift-worker'
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.started_at>=l.claimed_at
 WHERE ev.event_id=p_review_event_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.owner_id=a.owner_id AND ev.shift_id=a.shift_id AND ev.original_work_id=prep->>'original_work_id'
  AND ev.source_ref=prep->>'source_ref' AND ev.continuity_head_sha256=prep->>'continuity_head_sha256'
  AND ev.continuity_revision::text=prep->>'continuity_revision'
  AND ev.signal_kind='PREPARED_CI_ASSERTION_REVIEW' AND ev.signal_next_action=action
  AND ev.state IN ('SHADOW_PENDING','SHADOW_OBSERVED') AND ev.governed_wake_requested_at IS NOT NULL
  AND ev.previous_receipt_sha256=prep->>'preparation_receipt_sha256'
  AND ev.source_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND rev.runtime_scope @> identity FOR UPDATE OF ev,l,run;
 -- The restricted strings above contain no commas; compact JSON matches
 -- the verifier's canonical array encoding without altering string bytes.
 digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.replace(
  pg_catalog.jsonb_build_array(p_contract->>'schema',prep->>'original_work_id',a.shift_id::text,
   prep->>'preparation_receipt_sha256',prep->>'frozen_test_source_sha256',e.source_receipt_sha256,
   p_contract->>'assertion_name',p_contract->>'expected_failure_message',p_contract->>'expected_value')::text,
  ', ',','),'UTF8')),'hex');
 IF e.runtime_scope->>'reviewed_assertion_sha256' IS DISTINCT FROM digest
  OR e.runtime_scope->>'independent_review_receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR e.runtime_scope->'assertion_review_contract' IS DISTINCT FROM p_contract
 THEN RETURN NULL;END IF;
 bound:=identity||pg_catalog.jsonb_build_object('status','EXACT_PREPARED_CI_REVIEWED_ASSERTION_VERIFIED_READ_ONLY',
  'review_event_id',p_review_event_id,'independent_reviewer_worker_run_id',p_worker_run_id,'reviewer_lease_id',p_lease_id,
  'independent_review_receipt_sha256',e.source_receipt_sha256,'reviewed_assertion_sha256',digest,
  'contract',p_contract,'read_only',true,'independently_reviewed_assertion_verified',true,
  'execution_authorized',false,'installation_authorized',false);
 stored:=a.exact_test_dispatch->'reviewed_frozen_assertion';
 IF stored IS NOT NULL THEN RETURN CASE WHEN stored=bound THEN stored ELSE NULL END;END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_review_event_id AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RETURN NULL;END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET exact_test_dispatch=coalesce(a.exact_test_dispatch,'{}'::jsonb)||pg_catalog.jsonb_build_object('reviewed_frozen_assertion',bound)
 WHERE request_id=p_request_id;
 RETURN bound;
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $review_publish$;
REVOKE ALL ON FUNCTION public.reality_publish_exact_prepared_ci_assertion_review_v1(uuid,uuid,uuid,uuid,jsonb)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_publish_exact_prepared_ci_assertion_review_v1(uuid,uuid,uuid,uuid,jsonb)
 TO service_role;

-- Append corroborating assertion evidence to the existing one-use dispatch.
-- The reviewed assertion is selected from the durable pin, never supplied
-- by the outcome reader. This is not an actionable Continuity verdict.
CREATE OR REPLACE FUNCTION public.reality_record_exact_prepared_ci_assertion_evidence_v1(
 p_request_id uuid,p_claim_id uuid,p_session_id text,p_command_id text,
 p_verifier_run_id uuid,p_verifier_lease_id uuid,p_exit_receipt_sha256 text,
 p_reviewed_assertion_sha256 text,p_transcript_sha256 text,p_asserted_outcome text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $assertion_evidence$
DECLARE a record; x jsonb; d jsonb; review jsonb; stored jsonb; evidence jsonb; receipt text; exit_code integer;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_ASSERTION_SERVICE_ONLY';END IF;
 IF coalesce(p_transcript_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_reviewed_assertion_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(p_exit_receipt_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
  OR p_asserted_outcome IS NULL THEN RETURN NULL;END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.request_id=p_request_id AND r.claim_id=p_claim_id AND r.state='CLAIMED_ONCE'
  AND r.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
 FOR UPDATE OF r;
 IF NOT FOUND THEN RETURN NULL;END IF;
 d:=a.exact_test_dispatch;
 x:=d->'independent_process_observation';
 review:=d->'reviewed_frozen_assertion';
 IF NOT coalesce(x @> pg_catalog.jsonb_build_object(
   'receipt_sha256',p_exit_receipt_sha256,'status','EXACT_PRIVATE_CI_EXIT_OBSERVATION_RECORDED',
   'independent_worker_run_id',p_verifier_run_id,'runner_session_id',p_session_id,
   'provider_command_id',p_command_id,'test_verdict_verified',false),false)
  OR NOT coalesce(review @> pg_catalog.jsonb_build_object(
   'status','EXACT_PREPARED_CI_REVIEWED_ASSERTION_VERIFIED_READ_ONLY','read_only',true,
   'independently_reviewed_assertion_verified',true,'execution_authorized',false,'installation_authorized',false,
   'approval_request_id',p_request_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
   'original_work_id',a.runtime_scope->'original_work_id','source_ref',a.runtime_scope->'source_ref',
   'source_head_sha',a.runtime_scope->'source_head_sha','maintenance_id',a.runtime_scope->'maintenance_id',
   'continuity_root_id',a.runtime_scope->'continuity_root_id',
   'continuity_head_sha256',a.runtime_scope->'continuity_head_sha256',
   'continuity_revision',a.runtime_scope->'continuity_revision',
   'preparation_receipt_sha256',a.runtime_scope->'preparation_receipt_sha256',
   'frozen_test_source_sha256',a.runtime_scope->'frozen_test_source_sha256',
   'reviewed_assertion_sha256',p_reviewed_assertion_sha256),false)
  OR coalesce(review->>'independent_review_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR coalesce(review->>'independent_reviewer_worker_run_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR review->>'independent_reviewer_worker_run_id'=d->>'worker_run_id'
  OR coalesce(x->>'provider_exit_code','') NOT IN ('0','1') THEN RETURN NULL;END IF;
 exit_code:=(x->>'provider_exit_code')::integer;
 IF p_asserted_outcome IS DISTINCT FROM (CASE WHEN exit_code=1 THEN 'REVIEWED_ASSERTION_REPRODUCED'
  ELSE 'REVIEWED_ASSERTION_PASSED' END) THEN RETURN NULL;END IF;
 -- Reuse the exact independently signed wake, live lease and receipt gate.
 -- An exit observation was required above, so this is readback only.
 x:=public.reality_record_exact_prepared_ci_exit_observation_v1(
  p_request_id,p_claim_id,p_session_id,p_command_id,p_verifier_run_id,p_verifier_lease_id,exit_code);
 IF x IS NULL OR x->>'receipt_sha256' IS DISTINCT FROM p_exit_receipt_sha256 THEN RETURN NULL;END IF;
 evidence:=pg_catalog.jsonb_build_object('evidence_kind','EXACT_PRIVATE_CI_REVIEWED_ASSERTION_MATCH_ONLY',
  'exit_receipt_sha256',p_exit_receipt_sha256,'approval_request_id',p_request_id,
  'dispatch_claim_id',p_claim_id,'runner_session_id',p_session_id,'provider_command_id',p_command_id,
  'independent_worker_run_id',p_verifier_run_id,'owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',x->'original_work_id','continuity_head_sha256',x->'continuity_head_sha256',
  'preparation_receipt_sha256',x->'preparation_receipt_sha256','frozen_test_source_sha256',x->'frozen_test_source_sha256',
  'independent_review_receipt_sha256',review->'independent_review_receipt_sha256',
  'reviewed_assertion_sha256',p_reviewed_assertion_sha256,'transcript_sha256',p_transcript_sha256,
  'asserted_outcome',p_asserted_outcome,'test_verdict_verified',false,'continuity_return_verified',false,
  'next_action_authorized',false,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false)
  || CASE WHEN a.runtime_scope ? 'retest_identity_sha256' THEN pg_catalog.jsonb_build_object(
   'execution_identity_sha256',reality_internal.prepared_ci_execution_identity_v1(a.runtime_scope))
   ELSE '{}'::jsonb END;
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 stored:=d->'independent_assertion_evidence';
 IF stored IS NOT NULL THEN RETURN CASE WHEN stored->>'receipt_sha256'=receipt THEN stored ELSE NULL END;END IF;
 evidence:=evidence||pg_catalog.jsonb_build_object('status','EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_RECORDED',
  'receipt_sha256',receipt);
 UPDATE reality_internal.governed_worker_release_approvals_v1 r
 SET exact_test_dispatch=d||pg_catalog.jsonb_build_object('independent_assertion_evidence',evidence)
 WHERE r.request_id=p_request_id AND r.claim_id=p_claim_id;
 RETURN evidence;
END $assertion_evidence$;
REVOKE ALL ON FUNCTION public.reality_record_exact_prepared_ci_assertion_evidence_v1(uuid,uuid,text,text,uuid,uuid,text,text,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_exact_prepared_ci_assertion_evidence_v1(uuid,uuid,text,text,uuid,uuid,text,text,text,text)
 TO service_role;

-- Private staging is not an approval, run, or publication. The caller must
-- have the existing server-only service credential and the current, closed
-- preparation, with owner and all Continuity fields rechecked by the adapter.
CREATE OR REPLACE FUNCTION public.reality_read_exact_prepared_maintenance_ci_stage_input_v1(
 p_owner_id uuid,p_shift_id uuid,p_maintenance_id uuid,p_original_work_id text,p_preparation_receipt_sha256 text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $stage$
DECLARE proof jsonb; body text;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'EXACT_PREPARED_CI_STAGE_SERVICE_ONLY'; END IF;
 proof:=reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(
  p_shift_id,p_maintenance_id,p_original_work_id,p_preparation_receipt_sha256);
 IF proof IS NULL OR proof->>'owner_id' IS DISTINCT FROM p_owner_id::text THEN RETURN NULL; END IF;
 SELECT m.frozen_test_build#>>'{candidate,test_source}' INTO body
 FROM reality_internal.owner_internal_maintenance_jobs_v1 m
 WHERE m.incident_id=p_maintenance_id AND m.owner_id=p_owner_id AND m.claimed_shift_id=p_shift_id
  AND m.original_customer_work_id=p_original_work_id
  AND m.frozen_test_build->>'receipt_sha256'=p_preparation_receipt_sha256;
 IF body IS NULL OR pg_catalog.octet_length(body) NOT BETWEEN 100 AND 64000
  OR proof->>'frozen_test_source_sha256' IS DISTINCT FROM
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(body,'UTF8')),'hex')
 THEN RETURN NULL; END IF;
 RETURN proof||pg_catalog.jsonb_build_object('status','EXACT_PRIVATE_FROZEN_CI_STAGE_INPUT_VERIFIED',
  'private_test_bytes',body,'private_staging_only',true);
END $stage$;
REVOKE ALL ON FUNCTION public.reality_read_exact_prepared_maintenance_ci_stage_input_v1(uuid,uuid,uuid,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_prepared_maintenance_ci_stage_input_v1(uuid,uuid,uuid,text,text)
 TO service_role;

-- An observed corrective exit can only become a successor through the
-- closed independent verifier lease. Unknown outcomes never grant a retry.
CREATE OR REPLACE FUNCTION reality_internal.read_private_corrective_verdict_demand_v1(p_request_id uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $verdict_demand$
DECLARE a record; proof jsonb; verdict jsonb; obs jsonb; identity text; action text; result jsonb;
artifact_input jsonb; source_head text; source_path text; source_blob text; corrected_bytes text; artifact_sha text;

BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_request_id IS NULL THEN RETURN NULL; END IF;
 SELECT t.* INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 t
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
  ON w.worker_run_id::text=t.exact_test_dispatch#>>'{independent_process_observation,independent_worker_run_id}'
  AND w.owner_id=t.owner_id AND w.shift_id=t.shift_id AND w.running_release_sha=t.release_sha
  AND w.operating_lane='NORMAL_SIGNED_SHIFT'
  AND 'READ_EXACT_PREPARED_PRIVATE_CI_OUTCOME_NO_REPLAY'=ANY(w.registered_capabilities)
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
  AND run.status='COMPLETED' AND run.worker_stage='EXACT_PREPARED_CI_INDEPENDENT_OBSERVATION'
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.released_at>=run.finished_at AND run.started_at>=l.claimed_at AND run.finished_at<=l.lease_expires_at
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=w.worker_run_id
  AND ev.owner_id=t.owner_id AND ev.shift_id=t.shift_id AND ev.original_work_id=t.runtime_scope->>'original_work_id'
  AND ev.source_ref=t.runtime_scope->>'source_ref' AND ev.signal_kind='PREPARED_CI_COMMAND_PINNED'
  AND ev.previous_receipt_sha256=reality_internal.prepared_ci_execution_identity_v1(t.runtime_scope)
 WHERE t.request_id=p_request_id AND t.state='CLAIMED_ONCE' AND t.claim_id IS NOT NULL
  AND t.runtime_scope ? 'retest_identity_sha256'
  AND t.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  AND t.exact_test_dispatch->>'state'='PROVIDER_RUN_PINNED'
  AND t.exact_test_dispatch#>>'{independent_process_observation,independent_worker_run_id}'<>
    t.exact_test_dispatch->>'worker_run_id';
 identity:=reality_internal.prepared_ci_execution_identity_v1(a.runtime_scope);
 obs:=a.exact_test_dispatch->'independent_process_observation';
 IF identity IS NULL OR identity IS DISTINCT FROM a.exact_test_dispatch->>'execution_identity_sha256'
  OR NOT coalesce(obs @> pg_catalog.jsonb_build_object('status','EXACT_PRIVATE_CI_EXIT_OBSERVATION_RECORDED',
    'runner_session_id',a.exact_test_dispatch->'session_id','provider_command_id',a.exact_test_dispatch->'command_id',
    'approval_request_id',a.request_id,'dispatch_claim_id',a.claim_id,'test_verdict_verified',false),false)
  OR obs->>'receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    (obs-'status'-'receipt_sha256')::text,'UTF8')),'hex')
 THEN RETURN NULL;END IF;
 IF pg_catalog.to_regprocedure('reality_internal.read_start_job_internal_action_v1(uuid,uuid,text,uuid,text,text)') IS NULL
  OR reality_internal.read_start_job_internal_action_v1(a.owner_id,a.shift_id,a.runtime_scope->>'plan_fingerprint',
   (a.runtime_scope->>'maintenance_id')::uuid,a.runtime_scope->>'source_ref','VERIFY_INDEPENDENTLY') IS NULL
 THEN RETURN NULL; END IF;
 proof:=reality_internal.read_exact_prepared_maintenance_ci_evidence_v1(a.shift_id,
  (a.runtime_scope->>'maintenance_id')::uuid,a.runtime_scope->>'original_work_id',a.runtime_scope->>'preparation_receipt_sha256');
 IF NOT coalesce(proof @> pg_catalog.jsonb_build_object(
  'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',a.runtime_scope->'original_work_id',
  'source_ref',a.runtime_scope->'source_ref','continuity_head_sha256',a.runtime_scope->'continuity_head_sha256',
  'continuity_root_id',a.runtime_scope->'continuity_root_id','continuity_revision',a.runtime_scope->'continuity_revision',
  'frozen_test_source_sha256',a.runtime_scope->'frozen_test_source_sha256'),false)
 THEN RETURN NULL; END IF;
 verdict:=reality_internal.read_closed_prepared_ci_assertion_return_v1(proof);
 IF NOT coalesce(verdict @> pg_catalog.jsonb_build_object('approval_request_id',a.request_id,
  'corrective_retest',true,'execution_identity_sha256',identity,'execution_authorized',false,
  'installation_authorized',false,'replay_authorized',false),false) THEN verdict:=NULL;END IF;
 action:=CASE verdict->>'asserted_outcome'
  WHEN 'REVIEWED_ASSERTION_PASSED' THEN 'VERIFY_EXACT_PRIVATE_CI_CORRECTION_FOR_INSTALL_REVIEW'
  WHEN 'REVIEWED_ASSERTION_REPRODUCED' THEN 'QUALIFY_EXACT_PRIVATE_CI_REFINEMENT_NO_REPLAY'
  ELSE 'RECONCILE_EXACT_PRIVATE_CI_OUTCOME_NO_REPLAY' END;
 result:=pg_catalog.jsonb_build_object('owner_id',a.owner_id,'shift_id',a.shift_id,'release_sha',a.release_sha,
  'plan_fingerprint',a.runtime_scope->'plan_fingerprint','approval_request_id',a.request_id,
  'maintenance_id',proof->'maintenance_id','original_work_id',proof->'original_work_id','source_ref',proof->'source_ref',
  'continuity_root_id',proof->'continuity_root_id','continuity_head_sha256',proof->'continuity_head_sha256',
  'continuity_revision',proof->'continuity_revision','preparation_receipt_sha256',proof->'preparation_receipt_sha256',
  'frozen_test_source_sha256',proof->'frozen_test_source_sha256','execution_identity_sha256',identity,
  'independent_worker_run_id',obs->'independent_worker_run_id','exit_receipt_sha256',obs->'receipt_sha256',
  'assertion_receipt_sha256',verdict->'assertion_receipt_sha256',
  'verdict',coalesce(verdict->>'asserted_outcome','INDETERMINATE'),
  'tested_artifact_sha256',a.runtime_scope->'approved_runnable_artifact_sha256',
  'next_qualified_action',action,'read_only',true,'execution_authorized',false,'installation_authorized',false,
  'replay_authorized',false,'original_job_completed',false,'production_changed',false);
 -- Bind only an independent pass to the exact tested correction. The source
 -- head here is the base revision, never a published installation target.
 IF verdict->>'asserted_outcome'='REVIEWED_ASSERTION_PASSED' THEN
  source_head:=proof->>'source_head_sha'; source_path:=proof->>'target_source_path';
  source_blob:=proof->>'target_source_blob_sha'; corrected_bytes:=a.runtime_scope->>'retest_proposed_sha256';
  artifact_sha:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.replace(pg_catalog.jsonb_build_array('exact-private-corrective-runnable-v1',identity,
    source_head,source_path,corrected_bytes,proof->>'frozen_test_source_sha256')::text,', ',','),'UTF8')),'hex');
  IF coalesce(source_head,'')~'^[a-f0-9]{40}$' AND coalesce(source_blob,'')~'^[a-f0-9]{40}$'
   AND coalesce(source_path,'')~'^src/[a-z0-9_./-]+[.]js$' AND position('..' in source_path)=0
   AND coalesce(corrected_bytes,'')~'^sha256:[a-f0-9]{64}$'
   AND coalesce(verdict->>'assertion_receipt_sha256','')~'^sha256:[a-f0-9]{64}$'
   AND NOT (ARRAY[source_head,source_path,source_blob] IS DISTINCT FROM ARRAY[
    a.runtime_scope->>'approved_runnable_commit_sha',a.runtime_scope->>'target_source_path',
    a.runtime_scope->>'target_source_blob_sha'])
   AND artifact_sha=a.runtime_scope->>'approved_runnable_artifact_sha256' THEN
   artifact_input:=pg_catalog.jsonb_build_object(
    'schema','reality-private-corrective-artifact-evidence-v1','evidence_provider','PRIVATE_FROZEN_CI',
    'owner_id',a.owner_id,'shift_id',a.shift_id,'maintenance_id',proof->'maintenance_id',
    'original_work_id',proof->'original_work_id','source_ref',proof->'source_ref',
    'base_source_sha',source_head,'base_source_blob_sha',source_blob,'source_path',source_path,
    'corrected_source_sha256',corrected_bytes,'tested_artifact_sha256',artifact_sha,
    'execution_identity_sha256',identity,'retest_attempt_id',a.runtime_scope->'retest_attempt_id',
    'preparation_receipt_sha256',proof->'preparation_receipt_sha256',
    'frozen_test_source_sha256',proof->'frozen_test_source_sha256',
    'independent_worker_run_id',obs->'independent_worker_run_id','assertion_receipt_sha256',verdict->'assertion_receipt_sha256',
    'candidate_publication_verified',false,'installation_authorized',false);
   result:=result||pg_catalog.jsonb_build_object('private_artifact_evidence',artifact_input);

  END IF;
 END IF;
 RETURN result||pg_catalog.jsonb_build_object('receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(
  pg_catalog.convert_to(result::text,'UTF8')),'hex'));
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation THEN RETURN NULL;
END $verdict_demand$;
REVOKE ALL ON FUNCTION reality_internal.read_private_corrective_verdict_demand_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_private_corrective_verdict_demand_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_private_corrective_verdict_wake_v1(p_request_id uuid)
 RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $verdict_wake$
DECLARE d jsonb; o uuid; s uuid; w text; src text; head text; rev bigint; prior text; receipt text; ev uuid;
 kind constant text:='PREPARED_CI_CORRECTIVE_VERDICT'; action constant text:='RECONCILE_EXACT_PRIVATE_CI_CORRECTIVE_VERDICT_NO_REPLAY';
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL; END IF;
 d:=reality_internal.read_private_corrective_verdict_demand_v1(p_request_id);
 IF d IS NULL THEN RETURN NULL;END IF;
 o:=(d->>'owner_id')::uuid;s:=(d->>'shift_id')::uuid;w:=d->>'original_work_id';src:=d->>'source_ref';
 head:=d->>'continuity_head_sha256';rev:=(d->>'continuity_revision')::bigint;
 prior:=d->>'execution_identity_sha256';receipt:=d->>'receipt_sha256';
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1
  WHERE owner_id=o AND shift_id=s AND original_work_id=w AND signal_kind=kind AND previous_receipt_sha256=prior)
 THEN RETURN NULL;END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1
 (owner_id,shift_id,original_work_id,source_ref,condition_kind,continuity_head_sha256,continuity_revision,
  subscribed_receipt_sha256,next_qualified_action,unresolved_proof_gates,proposed_transition,state,last_signaled_receipt_sha256)
 VALUES(o,s,w,src,kind,head,rev,prior,action,'[]'::jsonb,'RECOVER','SHADOW_SIGNALED',receipt)
 ON CONFLICT(shift_id,original_work_id,condition_kind) DO UPDATE
 SET continuity_head_sha256=excluded.continuity_head_sha256,continuity_revision=excluded.continuity_revision,
  subscribed_receipt_sha256=excluded.subscribed_receipt_sha256,last_signaled_receipt_sha256=excluded.last_signaled_receipt_sha256,
  updated_at=pg_catalog.clock_timestamp()
 WHERE final_loop_resume_conditions_v1.owner_id=excluded.owner_id AND final_loop_resume_conditions_v1.source_ref=excluded.source_ref
  AND final_loop_resume_conditions_v1.continuity_revision<=excluded.continuity_revision
  AND NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.owner_id=o AND e.shift_id=s AND e.original_work_id=w AND e.signal_kind=kind AND e.state='SHADOW_PENDING');
 IF NOT FOUND THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.final_loop_resume_events_v1
 (owner_id,shift_id,original_work_id,source_ref,signal_kind,continuity_head_sha256,continuity_revision,
  previous_receipt_sha256,source_receipt_sha256,event_causality_sha256,signal_next_action,governed_wake_requested_at)
 VALUES(o,s,w,src,kind,head,rev,prior,receipt,
  'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    s::text||'|'||w||'|'||head||'|'||rev::text||'|'||prior||'|'||receipt,'UTF8')),'hex'),
  action,pg_catalog.clock_timestamp())
 ON CONFLICT DO NOTHING RETURNING event_id INTO ev;
 RETURN ev;
END $verdict_wake$;
REVOKE ALL ON FUNCTION reality_internal.stage_private_corrective_verdict_wake_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_record_private_corrective_verdict_return_v1(
 p_request_id uuid,p_event_id uuid,p_worker_run_id uuid,p_lease_id uuid,p_receipt_sha256 text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $verdict_ack$
DECLARE a record; d jsonb; returned jsonb;
 artifact_input jsonb; publication jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CORRECTIVE_VERDICT_RETURN_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
  WHERE request_id=p_request_id AND state='CLAIMED_ONCE' AND runtime_scope ? 'retest_identity_sha256' FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 d:=reality_internal.read_private_corrective_verdict_demand_v1(p_request_id);
 IF d IS NULL OR d->>'receipt_sha256' IS DISTINCT FROM p_receipt_sha256
  OR d->>'independent_worker_run_id'=p_worker_run_id::text THEN RETURN NULL;END IF;
 PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=e.governed_wake_worker_run_id
  AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.running_release_sha=a.release_sha
  AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND a.capability_key=ANY(w.registered_capabilities)
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
  AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp()
 WHERE e.event_id=p_event_id AND w.worker_run_id=p_worker_run_id AND w.worker_lease_id=p_lease_id
  AND e.owner_id=a.owner_id AND e.shift_id=a.shift_id AND e.original_work_id=d->>'original_work_id' AND e.source_ref=d->>'source_ref'
  AND e.continuity_head_sha256=d->>'continuity_head_sha256' AND e.continuity_revision::text=d->>'continuity_revision'
  AND e.source_receipt_sha256=p_receipt_sha256 AND e.previous_receipt_sha256=d->>'execution_identity_sha256'
  AND e.signal_kind='PREPARED_CI_CORRECTIVE_VERDICT' AND e.signal_next_action='RECONCILE_EXACT_PRIVATE_CI_CORRECTIVE_VERDICT_NO_REPLAY' AND e.governed_wake_request_id IS NOT NULL
  AND e.state IN ('SHADOW_PENDING','SHADOW_OBSERVED') FOR UPDATE OF e,w,run,l;
 IF NOT FOUND THEN RETURN NULL;END IF;
 returned:=d||pg_catalog.jsonb_build_object('status','EXACT_PRIVATE_CORRECTIVE_VERDICT_RETURNED_TO_CONTINUITY',
  'event_id',p_event_id,'return_worker_run_id',p_worker_run_id,'continuity_return_verified',true);
 IF a.exact_test_dispatch ? 'corrective_verdict_return' THEN
  -- A previously recorded request remains a receipt, never current permission.
  IF ((a.exact_test_dispatch->'corrective_verdict_return')-'candidate_publication_request')=returned
   THEN RETURN a.exact_test_dispatch->'corrective_verdict_return';END IF;
  RETURN NULL;
 END IF;
   -- Prepare a source-only request under the existing private-stage scope.
   -- The canonical Git target is public. Neither this request nor the test
   -- receipt grants authority to create a Git object, ref, or deployment.
   artifact_input:=d->'private_artifact_evidence';
   IF artifact_input IS NOT NULL AND reality_internal.read_start_job_internal_action_v1(a.owner_id,a.shift_id,
      a.runtime_scope->>'plan_fingerprint',(artifact_input->>'maintenance_id')::uuid,
      artifact_input->>'source_ref','STAGE_PRIVATE_CANDIDATE') IS NOT NULL THEN
    publication:=pg_catalog.jsonb_build_object(
     'schema','reality-exact-corrective-publication-request-v1',
     'state','PUBLICATION_AUTHORITY_REQUIRED','requested_action','PUBLISH_IMMUTABLE_SOURCE_ONLY_CANDIDATE',
     'owner_id',a.owner_id,'shift_id',a.shift_id,'original_work_id',artifact_input->'original_work_id',
     'maintenance_id',artifact_input->'maintenance_id','source_ref',artifact_input->'source_ref',
     'source_path',artifact_input->'source_path','base_source_sha',artifact_input->'base_source_sha','base_source_blob_sha',artifact_input->'base_source_blob_sha',
     'corrected_source_sha256',artifact_input->'corrected_source_sha256','frozen_test_source_sha256',artifact_input->'frozen_test_source_sha256',
     'retest_attempt_id',a.runtime_scope->'retest_attempt_id','execution_identity_sha256',artifact_input->'execution_identity_sha256',
     'assertion_receipt_sha256',artifact_input->'assertion_receipt_sha256','plan_fingerprint',a.runtime_scope->'plan_fingerprint',
     'destination_repository','maloney2323/Reality','destination_visibility','PUBLIC',
     'destination_ref','refs/heads/reality/corrective-candidates/'||substring(artifact_input->>'execution_identity_sha256' from 8),
     'merge_permitted',false,'deployment_permitted',false,'publication_authorized',false,
     'installation_authorized',false,'production_changed',false);
    publication:=publication||pg_catalog.jsonb_build_object('request_sha256',
     'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(publication::text,'UTF8')),'hex'));
    returned:=returned||pg_catalog.jsonb_build_object('candidate_publication_request',publication);
   END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND state='SHADOW_PENDING';
 IF NOT FOUND THEN RETURN NULL;END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET exact_test_dispatch=exact_test_dispatch||pg_catalog.jsonb_build_object('corrective_verdict_return',returned)
 WHERE request_id=p_request_id;
 RETURN returned;
END $verdict_ack$;
REVOKE ALL ON FUNCTION public.reality_record_private_corrective_verdict_return_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_private_corrective_verdict_return_v1(uuid,uuid,uuid,uuid,text) TO service_role;

-- Chat may read an exact pending preparation in the authenticated owner's
-- scope. This is not an approval, grant, or provider publication endpoint.
CREATE OR REPLACE FUNCTION public.reality_read_owner_corrective_publication_request_v1(p_owner_id uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $publication_read$
DECLARE a record; stored jsonb; packet jsonb; checked jsonb; result jsonb;
BEGIN
 IF current_user<>'service_role' OR p_owner_id IS NULL THEN RETURN NULL;END IF;
 FOR a IN
  SELECT t.request_id,t.owner_id,t.shift_id,t.runtime_scope,t.exact_test_dispatch
  FROM reality_internal.governed_worker_release_approvals_v1 t
  WHERE t.owner_id=p_owner_id AND t.state='CLAIMED_ONCE'
   AND t.capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND (t.exact_test_dispatch->'corrective_verdict_return') ? 'candidate_publication_request'
 LOOP
  stored:=a.exact_test_dispatch->'corrective_verdict_return';
  packet:=stored->'candidate_publication_request';
  IF NOT coalesce(packet @> pg_catalog.jsonb_build_object(
    'schema','reality-exact-corrective-publication-request-v1','state','PUBLICATION_AUTHORITY_REQUIRED',
    'requested_action','PUBLISH_IMMUTABLE_SOURCE_ONLY_CANDIDATE','owner_id',a.owner_id,'shift_id',a.shift_id,
    'maintenance_id',a.runtime_scope->'maintenance_id','plan_fingerprint',a.runtime_scope->'plan_fingerprint',
    'destination_repository','maloney2323/Reality','destination_visibility','PUBLIC',
    'publication_authorized',false,'merge_permitted',false,'deployment_permitted',false,
    'installation_authorized',false,'production_changed',false),false)
   OR packet->>'request_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(
      pg_catalog.convert_to((packet-'request_sha256')::text,'UTF8')),'hex')
  THEN CONTINUE;END IF;
  checked:=reality_internal.read_private_corrective_verdict_demand_v1(a.request_id);
  IF checked IS NULL OR checked->>'verdict' IS DISTINCT FROM 'REVIEWED_ASSERTION_PASSED'
   OR checked->>'receipt_sha256' IS DISTINCT FROM stored->>'receipt_sha256'
   OR checked->'private_artifact_evidence' IS DISTINCT FROM stored->'private_artifact_evidence'
   OR packet->>'corrected_source_sha256' IS DISTINCT FROM checked#>>'{private_artifact_evidence,corrected_source_sha256}'
   OR packet->>'source_path' IS DISTINCT FROM checked#>>'{private_artifact_evidence,source_path}'
   OR packet->>'destination_ref' IS DISTINCT FROM
      'refs/heads/reality/corrective-candidates/'||substring(checked->>'execution_identity_sha256' from 8)
   OR reality_internal.read_start_job_internal_action_v1(a.owner_id,a.shift_id,
      a.runtime_scope->>'plan_fingerprint',(packet->>'maintenance_id')::uuid,
      checked->>'source_ref','STAGE_PRIVATE_CANDIDATE') IS NULL
  THEN CONTINUE;END IF;
  -- Never pick an arbitrary candidate when multiple exact requests are open.
  IF result IS NOT NULL THEN RETURN NULL;END IF;
  result:=packet;
 END LOOP;
 RETURN result;
EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;
END $publication_read$;
REVOKE ALL ON FUNCTION public.reality_read_owner_corrective_publication_request_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_corrective_publication_request_v1(uuid) TO service_role;
