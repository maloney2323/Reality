-- Extend the existing attempt ledger in place. Old GitHub rows retain their
-- original FK, run identity and CI constraints. No claim or wake is granted.
ALTER TABLE reality_internal.riley_same_original_recovery_attempts_v2
 ADD COLUMN IF NOT EXISTS canonical_recovery_event_id uuid,
 ADD COLUMN private_maintenance_id uuid REFERENCES reality_internal.owner_internal_maintenance_jobs_v1(incident_id),
 ADD COLUMN verified_private_failure jsonb,
 ADD COLUMN private_model_claimed_at timestamptz,
 ADD COLUMN legacy_github_original_work_id text GENERATED ALWAYS AS (
  CASE WHEN verified_private_failure IS NULL THEN original_work_id END) STORED,
 ADD CONSTRAINT recovery_attempt_legacy_original_fk
  FOREIGN KEY (legacy_github_original_work_id)
  REFERENCES reality_internal.riley_unattended_repair_originals_v1(original_work_id),
 DROP CONSTRAINT IF EXISTS riley_same_original_recovery_attempts_v2_original_work_id_fkey,
 DROP CONSTRAINT IF EXISTS riley_same_original_recovery_attempts_v2_source_ref_check,
 ALTER COLUMN failed_run_id DROP NOT NULL;
ALTER TABLE reality_internal.riley_same_original_recovery_attempts_v2
 ADD CONSTRAINT recovery_attempt_exact_provider_identity CHECK (coalesce(
  CASE WHEN verified_private_failure IS NULL THEN
   private_maintenance_id IS NULL AND private_model_claimed_at IS NULL AND failed_run_id IS NOT NULL
   AND source_ref ~ '^https://github[.]com/maloney2323/Reality/issues/[1-9][0-9]*$'
  ELSE
   private_maintenance_id IS NOT NULL AND canonical_recovery_event_id IS NOT NULL
   AND failed_run_id IS NULL AND original_work_id ~ '^work:[a-f0-9]{32}$'
   -- The private builder may record a draft, not use GitHub's CI writer.
   AND phase IN ('MODEL_LEASED','MODEL_PATCH_RECORDED','PROVIDER_UNVERIFIED')
   AND (phase<>'MODEL_PATCH_RECORDED' OR private_model_claimed_at IS NOT NULL)
   AND ci_run_id IS NULL AND ci_run_url IS NULL AND ci_commit_sha IS NULL
   AND ci_conclusion IS NULL AND ci_verified_at IS NULL
   AND verified_private_failure @> jsonb_build_object(
    'schema','reality-verified-recovery-failure-v1','provider','PRIVATE_FROZEN_CI','result','FAILED',
    'owner_id',owner_id,'shift_id',shift_id,'original_work_id',original_work_id,
    'source_ref',source_ref,'source_proof_sha256',source_proof_sha256,
    'tested_commit_sha',failed_commit_sha,'tested_subject_sha256',failed_candidate_sha256,
    'tested_subject_kind','APPROVED_RUNNABLE_ARTIFACT','read_only',true,'execution_authorized',false,
    'editable_source',jsonb_build_object('commit_sha',failed_commit_sha,'path',source_path))
   AND verified_private_failure->>'evidence_sha256' ~ '^sha256:[a-f0-9]{64}$'
   AND NOT ((verified_private_failure->'provider_receipt') ?| ARRAY['run_id','run_url'])
   AND verified_private_failure#>>'{provider_receipt,approval_request_id}' ~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
   AND verified_private_failure#>>'{provider_receipt,dispatch_claim_id}' ~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
   AND verified_private_failure#>>'{provider_receipt,preparation_receipt_sha256}' ~ '^sha256:[a-f0-9]{64}$'
   AND verified_private_failure#>>'{provider_receipt,runner_session_id}' ~ '^sbx_[A-Za-z0-9_-]{8,110}$'
   AND verified_private_failure#>>'{provider_receipt,provider_command_id}' ~ '^cmd_[A-Za-z0-9_-]{8,110}$'
   AND verified_private_failure#>>'{provider_receipt,assertion_receipt_sha256}' =
       verified_private_failure->>'evidence_sha256'
   AND verified_private_failure#>>'{editable_source,blob_sha}' ~ '^[a-f0-9]{40}$'
   AND verified_private_failure#>>'{editable_source,frozen_test_source_sha256}' ~ '^sha256:[a-f0-9]{64}$'
   AND verified_private_failure#>>'{editable_source,frozen_test_source_sha256}' =
       verified_private_failure#>>'{provider_receipt,frozen_test_source_sha256}'
   AND (source_commit_sha IS NULL OR source_commit_sha=failed_commit_sha)
   AND (source_blob_sha IS NULL OR source_blob_sha=verified_private_failure#>>'{editable_source,blob_sha}')
  END,false));
-- Do not let a second wake reserve the same private verifier receipt.
CREATE UNIQUE INDEX IF NOT EXISTS riley_recovery_one_attempt_per_canonical_event_v2
 ON reality_internal.riley_same_original_recovery_attempts_v2(canonical_recovery_event_id)
 WHERE canonical_recovery_event_id IS NOT NULL;
CREATE UNIQUE INDEX recovery_attempt_one_private_failure_receipt
 ON reality_internal.riley_same_original_recovery_attempts_v2
 ((verified_private_failure->>'evidence_sha256')) WHERE verified_private_failure IS NOT NULL;

-- Keep the historical service RPC from writing any newly typed private row.
-- The exact signed RPC owns its private path and rechecks its warrant.
DO $legacy_patch_fence$
DECLARE f text; updated text;
BEGIN
 f:=pg_catalog.pg_get_functiondef('public.reality_record_same_original_recovery_patch_v2(uuid,uuid,text,text,text,text,text,text,text,text,text,integer)'::regprocedure);
 updated:=pg_catalog.replace(f,$before$OR r.phase<>'MODEL_LEASED' OR clock_timestamp()>r.lease_expires_at$before$,
  $after$OR r.failed_run_id IS NULL OR r.phase<>'MODEL_LEASED' OR clock_timestamp()>r.lease_expires_at$after$);
 IF updated=f THEN RAISE EXCEPTION 'LEGACY_RECOVERY_PATCH_WRITER_BASELINE_CHANGED'; END IF;
 EXECUTE updated;
END $legacy_patch_fence$;

-- Keep the existing transition fence. Permit precisely one otherwise
-- unchanged private attempt update to consume its model invocation.
DO $private_invocation_fence$
DECLARE f text; updated text;
BEGIN
 f:=pg_catalog.pg_get_functiondef('reality_internal.guard_same_original_recovery_attempt_v2()'::regprocedure);
 updated:=pg_catalog.replace(f,$before$ IF OLD.phase IN ('CI_FAILED','CI_PASSED','PROVIDER_UNVERIFIED')$before$,$after$
 IF OLD.verified_private_failure IS DISTINCT FROM NEW.verified_private_failure
  OR OLD.private_maintenance_id IS DISTINCT FROM NEW.private_maintenance_id
  OR OLD.canonical_recovery_event_id IS DISTINCT FROM NEW.canonical_recovery_event_id
 THEN RAISE EXCEPTION 'RECOVERY_IMMUTABLE_PRIVATE_EVIDENCE'; END IF;
 IF OLD.private_model_claimed_at IS DISTINCT FROM NEW.private_model_claimed_at THEN
  IF OLD.private_model_claimed_at IS NULL AND NEW.private_model_claimed_at IS NOT NULL
   AND OLD.verified_private_failure IS NOT NULL AND OLD.phase='MODEL_LEASED'
   AND OLD.lease_expires_at>pg_catalog.clock_timestamp()
   AND (pg_catalog.to_jsonb(OLD)-'private_model_claimed_at'-'legacy_github_original_work_id')=
       (pg_catalog.to_jsonb(NEW)-'private_model_claimed_at'-'legacy_github_original_work_id')
  THEN RETURN NEW; END IF;
  RAISE EXCEPTION 'RECOVERY_ONE_USE_PRIVATE_MODEL_CLAIM_IMMUTABLE';
 END IF;
 IF OLD.phase IN ('CI_FAILED','CI_PASSED','PROVIDER_UNVERIFIED')$after$);
 IF updated=f THEN RAISE EXCEPTION 'LEGACY_RECOVERY_PHASE_FENCE_BASELINE_CHANGED'; END IF;
 EXECUTE updated;
END $private_invocation_fence$;
