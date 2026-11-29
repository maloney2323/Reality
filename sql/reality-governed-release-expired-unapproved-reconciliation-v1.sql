-- Canonical benchmark only. Existing authority ledger; no new executor.
-- Retire only expired, never-approved and never-claimed proposals, keeping
-- their original identities and evidence. Approved/claimed packets stay fenced.
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 DROP CONSTRAINT governed_worker_release_approvals_v1_state_check,
 DROP CONSTRAINT governed_worker_release_appro_shift_id_release_sha_capabili_key,
 ADD CONSTRAINT governed_worker_release_approvals_v1_state_check
 CHECK(state IN ('PREPARED','APPROVED_ONCE','CLAIMED_ONCE','EXPIRED_UNAPPROVED')),
 ADD CONSTRAINT governed_worker_release_expired_no_effect_v1 CHECK(
 state<>'EXPIRED_UNAPPROVED' OR
 (approved_at IS NULL AND approval_receipt_sha256 IS NULL AND claim_id IS NULL
 AND claimed_at IS NULL AND provider_alias_observed_at IS NULL
 AND provider_alias_observed_deployment_id IS NULL));
CREATE UNIQUE INDEX governed_worker_release_one_active_packet_v1
 ON reality_internal.governed_worker_release_approvals_v1
 (shift_id,release_sha,capability_key,scheduled_alias) WHERE state<>'EXPIRED_UNAPPROVED';

CREATE OR REPLACE FUNCTION public.reality_prepare_governed_signed_worker_release_v1(
 p_owner_id uuid,p_shift_id uuid,
 p_scheduled_alias text,p_release_sha text,p_release_ref text,
 p_capability_key text,p_previous_release_sha text,
 p_previous_release_ref text,p_independent_ci_run_id bigint,
 p_provider_release_proof_sha256 text,
 p_independent_isolation_proof_sha256 text,p_runtime_scope jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
 SET search_path='' AS $fn$
DECLARE existing record; fp text; scope_fp text; new_id uuid;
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
 scope_fp:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|',p_owner_id::text,p_shift_id::text,
    p_scheduled_alias,p_release_sha,p_release_ref,p_capability_key,
    p_previous_release_sha,p_previous_release_ref,
    p_independent_ci_run_id::text,p_provider_release_proof_sha256,
    p_independent_isolation_proof_sha256,p_runtime_scope::text),'UTF8')),'hex');
 -- Lock the active packet before retiring it. The old identity remains durable.
 SELECT * INTO existing FROM reality_internal.governed_worker_release_approvals_v1
 WHERE shift_id=p_shift_id AND release_sha=p_release_sha
   AND capability_key=p_capability_key AND scheduled_alias=p_scheduled_alias
   AND state<>'EXPIRED_UNAPPROVED' FOR UPDATE;
 IF FOUND AND existing.expires_at<=pg_catalog.clock_timestamp() THEN
  IF existing.owner_id IS DISTINCT FROM p_owner_id OR existing.state<>'PREPARED'
    OR existing.approved_at IS NOT NULL OR existing.approval_receipt_sha256 IS NOT NULL
    OR existing.claim_id IS NOT NULL OR existing.claimed_at IS NOT NULL
    OR existing.provider_alias_observed_at IS NOT NULL
    OR existing.provider_alias_observed_deployment_id IS NOT NULL THEN
   RETURN pg_catalog.jsonb_build_object('status','SIGNED_RELEASE_STALE_OR_DIFFERENT_PACKET_NO_REPLAY');
  END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET state='EXPIRED_UNAPPROVED' WHERE request_id=existing.request_id AND state='PREPARED';
 END IF;
 -- Fresh proposal identity; neither an old request ID nor an old fingerprint
 -- can authorize this packet. Unexpired matching prepares remain idempotent.
 new_id:=pg_catalog.gen_random_uuid();
 fp:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|','PREPARED',scope_fp,new_id::text),'UTF8')),'hex');
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(
  request_id,owner_id,shift_id,scheduled_alias,release_sha,release_ref,
  capability_key,previous_release_sha,previous_release_ref,
  independent_ci_run_id,provider_release_proof_sha256,
  independent_isolation_proof_sha256,runtime_scope,proposal_fingerprint,expires_at
 ) VALUES(new_id,p_owner_id,p_shift_id,p_scheduled_alias,p_release_sha,p_release_ref,
  p_capability_key,p_previous_release_sha,p_previous_release_ref,
  p_independent_ci_run_id,p_provider_release_proof_sha256,p_independent_isolation_proof_sha256,
  p_runtime_scope,fp,pg_catalog.clock_timestamp()+interval '30 minutes')
 ON CONFLICT DO NOTHING RETURNING request_id INTO new_id;
 IF new_id IS NULL THEN
  SELECT * INTO existing FROM reality_internal.governed_worker_release_approvals_v1
   WHERE shift_id=p_shift_id AND release_sha=p_release_sha
   AND capability_key=p_capability_key AND scheduled_alias=p_scheduled_alias
   AND state<>'EXPIRED_UNAPPROVED' FOR UPDATE;
  IF NOT FOUND OR existing.state<>'PREPARED'
    OR existing.expires_at<=pg_catalog.clock_timestamp()
    OR existing.approved_at IS NOT NULL OR existing.approval_receipt_sha256 IS NOT NULL
    OR existing.claim_id IS NOT NULL OR existing.claimed_at IS NOT NULL
    OR existing.provider_alias_observed_at IS NOT NULL OR existing.provider_alias_observed_deployment_id IS NOT NULL
    OR (existing.owner_id,existing.release_ref,existing.previous_release_sha,existing.previous_release_ref,
        existing.independent_ci_run_id,existing.provider_release_proof_sha256,
        existing.independent_isolation_proof_sha256,existing.runtime_scope)
      IS DISTINCT FROM (p_owner_id,p_release_ref,p_previous_release_sha,p_previous_release_ref,
        p_independent_ci_run_id,p_provider_release_proof_sha256,p_independent_isolation_proof_sha256,p_runtime_scope)
  THEN RETURN pg_catalog.jsonb_build_object('status','SIGNED_RELEASE_STALE_OR_DIFFERENT_PACKET_NO_REPLAY'); END IF;
  new_id:=existing.request_id; fp:=existing.proposal_fingerprint;
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED',
  'request_id',new_id,'owner_id',p_owner_id,'shift_id',p_shift_id,
  'release_sha',p_release_sha,'release_ref',p_release_ref,
  'scheduled_alias',p_scheduled_alias,'capability_key',p_capability_key,
  'proposal_fingerprint',fp,'runtime_scope',p_runtime_scope,'target_environment','CANONICAL_BENCHMARK_PREVIEW','owner_approval_granted',false,
  'release_changed',false,'original_job_completed',false);
END $fn$;
