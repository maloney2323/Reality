-- In-place benchmark upgrade for the existing release approval ledger.
-- This file is part of governed benchmark qualification; it creates no
-- approval or dispatch. The canonical bootstrap covers fresh installs.
-- Ordinary release switches retain their original unique key. An isolated
-- test packet is unique per exact frozen preparation, not deployment, so two
-- distinct originals can use the same qualified runner without sharing consent.
CREATE UNIQUE INDEX IF NOT EXISTS governed_worker_release_switch_scope_v1
 ON reality_internal.governed_worker_release_approvals_v1(shift_id,release_sha,capability_key,scheduled_alias)
 WHERE capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
-- The original grant and a corrective attempt occupy different one-use
-- slots. A new release, proof timestamp, or sandbox cannot open a second
-- slot for the same recorded corrective attempt. Admission still validates
-- the attempt and its warrant separately.
DO $prepared_packet_fence$
BEGIN
 DROP INDEX IF EXISTS reality_internal.governed_exact_prepared_ci_packet_once_v1;
 CREATE UNIQUE INDEX IF NOT EXISTS governed_exact_prepared_ci_packet_once_v1
 ON reality_internal.governed_worker_release_approvals_v1(owner_id,shift_id,
  (runtime_scope->>'maintenance_id'),(runtime_scope->>'original_work_id'),(runtime_scope->>'preparation_receipt_sha256'))
 WHERE capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  AND NOT (runtime_scope ? 'retest_attempt_id');
 CREATE UNIQUE INDEX IF NOT EXISTS governed_exact_prepared_ci_retest_packet_once_v1
  ON reality_internal.governed_worker_release_approvals_v1(owner_id,shift_id,
   (runtime_scope->>'maintenance_id'),(runtime_scope->>'original_work_id'),(runtime_scope->>'retest_attempt_id'))
  WHERE capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND runtime_scope ? 'retest_attempt_id';
END $prepared_packet_fence$;
DO $exact_packet_key$
DECLARE constraint_name text;
BEGIN
 FOR constraint_name IN SELECT conname FROM pg_catalog.pg_constraint
  WHERE conrelid='reality_internal.governed_worker_release_approvals_v1'::pg_catalog.regclass
   AND contype='u' AND pg_catalog.pg_get_constraintdef(oid)='UNIQUE (shift_id, release_sha, capability_key, scheduled_alias)'
 LOOP
  EXECUTE pg_catalog.format('ALTER TABLE reality_internal.governed_worker_release_approvals_v1 DROP CONSTRAINT %I',constraint_name);
 END LOOP;
END $exact_packet_key$;

CREATE OR REPLACE FUNCTION public.reality_prepare_governed_signed_worker_release_v1(
 p_owner_id uuid,p_shift_id uuid,
 p_scheduled_alias text,p_release_sha text,p_release_ref text,
 p_capability_key text,p_previous_release_sha text,
 p_previous_release_ref text,p_independent_ci_run_id bigint,
 p_provider_release_proof_sha256 text,
 p_independent_isolation_proof_sha256 text,p_runtime_scope jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
 SET search_path='' AS $fn$
DECLARE existing record; fp text; new_id uuid;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_PREPARE_SERVICE_ONLY';
 END IF;
 IF p_scheduled_alias !~ '^[a-z0-9-]{6,145}[.]vercel[.]app$'
    OR p_scheduled_alias ~ '^reality-git-'
    OR p_release_sha !~ '^[a-f0-9]{40}$'
    OR p_release_ref !~ '^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
    OR p_capability_key !~ '^[A-Z][A-Z0-9_]{3,110}$'
    OR p_previous_release_sha !~ '^[a-f0-9]{40}$'
    OR p_previous_release_ref !~ '^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
    OR p_independent_ci_run_id IS NULL OR p_independent_ci_run_id<1
    OR p_provider_release_proof_sha256 !~ '^sha256:[a-f0-9]{64}$'
    OR p_independent_isolation_proof_sha256 !~ '^sha256:[a-f0-9]{64}$' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_EXACT_PROOF_REQUIRED';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
     WHERE s.shift_id=p_shift_id AND s.owner_id=p_owner_id
       AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL) THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_EXISTING_AUTHORIZED_SHIFT_REQUIRED';
 END IF;
 IF NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner_id,p_shift_id,p_scheduled_alias,p_runtime_scope),false)
  OR p_runtime_scope->>'release_sha' IS DISTINCT FROM p_release_sha
  OR p_runtime_scope->>'release_ref' IS DISTINCT FROM p_release_ref
  OR p_runtime_scope->>'capability_key' IS DISTINCT FROM p_capability_key
  OR p_runtime_scope->>'provider_release_proof_sha256' IS DISTINCT FROM p_provider_release_proof_sha256
  OR p_runtime_scope->>'independent_isolation_proof_sha256' IS DISTINCT FROM p_independent_isolation_proof_sha256
 THEN RAISE EXCEPTION 'SIGNED_RELEASE_CANONICAL_RUNTIME_SCOPE_UNVERIFIED';END IF;
 fp:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|',p_owner_id::text,p_shift_id::text,
    p_scheduled_alias,p_release_sha,p_release_ref,p_capability_key,
    p_previous_release_sha,p_previous_release_ref,
    p_independent_ci_run_id::text,p_provider_release_proof_sha256,
    p_independent_isolation_proof_sha256,p_runtime_scope::text),'UTF8')),'hex');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(
  owner_id,shift_id,scheduled_alias,release_sha,release_ref,
  capability_key,previous_release_sha,previous_release_ref,
  independent_ci_run_id,provider_release_proof_sha256,
  independent_isolation_proof_sha256,runtime_scope,proposal_fingerprint,expires_at
 ) VALUES(p_owner_id,p_shift_id,p_scheduled_alias,p_release_sha,p_release_ref,
  p_capability_key,p_previous_release_sha,p_previous_release_ref,
  p_independent_ci_run_id,p_provider_release_proof_sha256,
  p_independent_isolation_proof_sha256,p_runtime_scope,fp,
  pg_catalog.clock_timestamp()+interval '30 minutes')
 ON CONFLICT DO NOTHING RETURNING request_id INTO new_id;
 IF new_id IS NULL THEN
  SELECT * INTO existing
   FROM reality_internal.governed_worker_release_approvals_v1
   WHERE shift_id=p_shift_id AND release_sha=p_release_sha
     AND capability_key=p_capability_key AND scheduled_alias=p_scheduled_alias
     AND (p_capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY' OR
          (owner_id=p_owner_id AND proposal_fingerprint=fp));
  IF NOT FOUND OR existing.proposal_fingerprint<>fp
     OR existing.expires_at<=pg_catalog.clock_timestamp() THEN
   RETURN pg_catalog.jsonb_build_object(
    'status','SIGNED_RELEASE_STALE_OR_DIFFERENT_PACKET_NO_REPLAY');
  END IF;
  new_id:=existing.request_id;
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED',
  'request_id',new_id,'owner_id',p_owner_id,'shift_id',p_shift_id,
  'release_sha',p_release_sha,'release_ref',p_release_ref,
  'scheduled_alias',p_scheduled_alias,'capability_key',p_capability_key,
  'proposal_fingerprint',fp,'runtime_scope',p_runtime_scope,'target_environment','CANONICAL_BENCHMARK_PREVIEW','owner_approval_granted',false,
  'release_changed',false,'original_job_completed',false);
END $fn$;

