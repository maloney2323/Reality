-- The existing one-use approval claim freezes a signed-provider attempt
-- in the SAME transaction as consuming original authority. No network I/O,
-- provider activation, successor authority, or settlement is performed.
-- Apply after the generic provider review claim schema.
BEGIN;
ALTER TABLE reality_internal.owner_business_original_effect_approvals_v1
 ADD COLUMN IF NOT EXISTS provider_reservation_binding jsonb;
ALTER TABLE reality_internal.owner_business_original_effect_approvals_v1
 ADD CONSTRAINT business_provider_reservation_binding_v1 CHECK (
 (provider_attempt_scope IS NULL AND provider_reservation_binding IS NULL)
 OR (
  (provider_attempt_scope IS NOT NULL AND provider_reservation_binding IS NOT NULL
   AND authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
   AND provider_reservation_binding->>'schema'='reality-canonical-provider-reservation-v1'
   AND provider_reservation_binding->>'packet_id'=packet_id::text
   AND provider_reservation_binding->>'owner_id'=owner_id::text
   AND provider_reservation_binding->>'shift_id'=shift_id::text
   AND provider_reservation_binding->>'original_work_id'=original_work_id
   AND provider_reservation_binding->>'source_ref'=source_ref
   AND provider_reservation_binding->>'target_ref'=target_ref
   AND provider_reservation_binding->>'payload_sha256'=payload_sha256
   AND provider_reservation_binding->>'approval_receipt_sha256'=approval_receipt_sha256
   AND provider_reservation_binding->>'publisher_worker_run_id'=reserved_worker_run_id::text
   AND provider_reservation_binding->>'registered_execution_adapter'=registered_execution_adapter
   AND provider_attempt_scope->>'owner_id'=owner_id::text
   AND provider_attempt_scope->>'shift_id'=shift_id::text
   AND provider_attempt_scope->>'original_work_id'=original_work_id
   AND provider_attempt_scope->>'payload_sha256'=payload_sha256
   AND provider_attempt_scope->>'provider_id'=provider_reservation_binding->>'provider_id'
   AND provider_attempt_scope->>'effect_id'=provider_reservation_binding->>'effect_id'
   AND provider_attempt_scope->>'attempt_nonce'=provider_reservation_binding->>'attempt_nonce'
   AND provider_attempt_scope->>'reservation_receipt_sha256'=
     'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(provider_reservation_binding::text,'UTF8')),'hex')
  ) IS TRUE
 ));
CREATE UNIQUE INDEX IF NOT EXISTS business_provider_original_logical_effect_v1
 ON reality_internal.owner_business_original_effect_approvals_v1
 ((provider_attempt_scope->>'provider_id'),(provider_attempt_scope->>'effect_id'))
 WHERE provider_attempt_scope IS NOT NULL;
CREATE OR REPLACE FUNCTION reality_internal.preserve_initial_provider_reservation_v1()
 RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $$
BEGIN
 IF OLD.provider_attempt_scope IS NOT NULL AND
  (NEW.provider_attempt_scope IS DISTINCT FROM OLD.provider_attempt_scope
   OR NEW.provider_reservation_binding IS DISTINCT FROM OLD.provider_reservation_binding)
 THEN RAISE EXCEPTION 'ORIGINAL_PROVIDER_RESERVATION_IMMUTABLE'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER preserve_initial_provider_reservation_v1 BEFORE UPDATE
 ON reality_internal.owner_business_original_effect_approvals_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.preserve_initial_provider_reservation_v1();
CREATE OR REPLACE FUNCTION public.reality_claim_approved_business_original_effect_v1(p_packet_id uuid, p_worker_run_id uuid, p_registered_execution_adapter text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_p record; v jsonb;v_epoch record;
 v_registered int; v_provider record; v_wake record; v_guard jsonb;
 v_due_at timestamptz;
 v_binding jsonb:=NULL; v_attempt jsonb:=NULL; v_nonce uuid; v_effect uuid; v_provider_id text;
begin
 if current_user<>'service_role' or p_packet_id is null
 or p_worker_run_id is null or
 p_registered_execution_adapter!~'^reality_[a-z0-9_]+_v[0-9]+$'
 then raise exception 'BUSINESS_EFFECT_SIGNED_WORKER_EXACT_ADAPTER_REQUIRED';end if;
 if not exists(select 1
  from reality_internal.governed_preview_shift_worker_leases_v1 l
  where l.worker_key='preview-governed-employee-shift-worker'
    and (l.claim_id=p_worker_run_id OR EXISTS(
      SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 w
      JOIN reality_internal.owner_business_original_effect_approvals_v1 b
       ON b.packet_id=p_packet_id AND b.owner_id=w.owner_id AND b.shift_id=w.shift_id
      JOIN reality_internal.business_original_executor_contracts_v1 a
       ON a.registered_execution_adapter=b.registered_execution_adapter AND a.job_class=b.job_class
       AND a.provider_review_key_sha256 IS NOT NULL
      JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
       AND r.status='STARTED' AND r.finished_at IS NULL AND r.started_at>=l.claimed_at
      WHERE w.worker_run_id=p_worker_run_id AND w.worker_lease_id=l.claim_id
       AND w.operating_lane='NORMAL_SIGNED_SHIFT'))
    and l.released_at is null
    and l.lease_expires_at>clock_timestamp())
 then return pg_catalog.jsonb_build_object(
  'status','EXACT_BUSINESS_EFFECT_SIGNED_WORKER_LEASE_REQUIRED',
  'effect_reserved',false,'execution_authorized',false,
  'original_job_completed',false,'production_changed',false);end if;
 select * into v_p from reality_internal.owner_business_original_effect_approvals_v1
 where packet_id=p_packet_id for update;
 if not found or v_p.authority_state<>'APPROVED_ONE_USE_NOT_EXECUTED'
  or v_p.registered_execution_adapter<>p_registered_execution_adapter
  or v_p.approved_at<clock_timestamp()-interval '30 minutes'
 then return pg_catalog.jsonb_build_object(
  'status','EXACT_BUSINESS_EFFECT_NOT_APPROVED_OR_ALREADY_RESERVED_NO_REPLAY',
  'effect_reserved',false,'execution_authorized',false,
  'original_job_completed',false,'production_changed',false);end if;
 v:=public.reality_read_owner_exact_business_effect_preflight_v1(
  v_p.owner_id,v_p.original_work_id,v_p.job_class,v_p.effect_type);
 select r.source_epoch_fingerprint into v_epoch
 from reality_internal.owner_continuity_qualification_routes_v1 r
 where r.owner_id=v_p.owner_id and r.original_work_id=v_p.original_work_id
  and r.source_ref=v_p.source_ref and r.continuity_ref=v_p.continuity_ref;
 if v->>'status'<>'OWNER_EXACT_BUSINESS_EFFECT_AUTHORITY_PREFLIGHT'
  or v->>'shift_id'<>v_p.shift_id::text
  or v->>'canonical_original_admission_verified'<>'true'
  or v->>'canonical_source_current'<>'true'
  or v->>'consented_business_provider_verified'<>'true'
  or v->>'registered_executor_independently_verified'<>'true'
  or v->>'independent_final_original_already_present'<>'false'
  or v->>'registered_executor_adapter'<>v_p.registered_execution_adapter
  or v_epoch.source_epoch_fingerprint<>v_p.source_epoch_fingerprint
 then return pg_catalog.jsonb_build_object(
  'status','EXACT_BUSINESS_EFFECT_PROVIDER_OR_SOURCE_DRIFT_NO_CLAIM',
  'effect_reserved',false,'execution_authorized',false,
  'original_job_completed',false,'production_changed',false);end if;
 -- Only contracts explicitly opted into signed provider review use this
 -- branch. The legacy one-use claim continues to have its original behavior.
 SELECT count(*)::int INTO v_registered
 FROM reality_internal.business_original_executor_contracts_v1 a
 WHERE a.registered_execution_adapter=v_p.registered_execution_adapter
 AND a.job_class=v_p.job_class AND a.provider_review_key_sha256 IS NOT NULL;
 IF v_registered>0 THEN
  v_provider_id:=pg_catalog.split_part(v_p.source_ref,':',2);
  IF v_registered<>1 OR v_provider_id!~'^[a-z][a-z0-9_-]{2,63}$'
   OR v_p.source_ref!~'^connector:[a-z][a-z0-9_-]{2,63}:[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$'
   OR v_p.provider_attempt_scope IS NOT NULL OR v_p.provider_reservation_binding IS NOT NULL
   OR v_p.owner_id::text!~'^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$'
   OR v_p.shift_id::text!~'^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$'
   OR v_p.approval_receipt_sha256 IS NULL OR v_p.approval_receipt_sha256!~'^sha256:[a-f0-9]{64}$'
   OR v_p.approval_request_id IS NULL
   OR v_p.payload_sha256 IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(v_p.effect_payload,'UTF8')),'hex')
   OR v->>'canonical_original_admission_verified' IS DISTINCT FROM 'true'
   OR v->>'canonical_source_current' IS DISTINCT FROM 'true'
   OR v->>'exact_business_shift_warrant_verified' IS DISTINCT FROM 'true'
   OR v->>'consented_business_provider_verified' IS DISTINCT FROM 'true'
   OR v->>'registered_executor_independently_verified' IS DISTINCT FROM 'true'
   OR v->>'independent_final_original_already_present' IS DISTINCT FROM 'false'
   OR v->>'shift_id' IS DISTINCT FROM v_p.shift_id::text
   OR v->>'registered_executor_adapter' IS DISTINCT FROM v_p.registered_execution_adapter
   OR v_epoch.source_epoch_fingerprint IS DISTINCT FROM v_p.source_epoch_fingerprint
  THEN RAISE EXCEPTION 'EXACT_PROVIDER_ORIGINAL_RESERVATION_SCOPE_REQUIRED'; END IF;
  SELECT a.* INTO v_provider FROM reality_internal.business_original_executor_contracts_v1 a
  WHERE a.registered_execution_adapter=v_p.registered_execution_adapter AND a.job_class=v_p.job_class
   AND a.provider_id=v_provider_id AND a.enabled IS TRUE AND a.supported_effect_types ? v_p.effect_type
   AND a.provider_review_key_sha256~'^sha256:[a-f0-9]{64}$'
   AND a.effect_authority_policy_sha256~'^sha256:[a-f0-9]{64}$'
   AND a.independently_verified_acceptance_sha256~'^sha256:[a-f0-9]{64}$'
   AND a.evidence_checked_at>clock_timestamp()-interval '30 days';
  IF NOT FOUND THEN RAISE EXCEPTION 'QUALIFIED_PROVIDER_RESERVATION_CONTRACT_REQUIRED'; END IF;
  SELECT w.* INTO v_wake FROM reality_internal.governed_signed_worker_release_wakes_v1 w
  JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id
   AND run.status='STARTED' AND run.finished_at IS NULL AND run.started_at>clock_timestamp()-interval '3 minutes'
  WHERE w.worker_run_id=p_worker_run_id AND w.owner_id=v_p.owner_id AND w.shift_id=v_p.shift_id
   AND w.operating_lane='NORMAL_SIGNED_SHIFT' AND w.release_claim_id IS NOT NULL
   AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
    WHERE l.claim_id=w.worker_lease_id AND l.worker_key='preview-governed-employee-shift-worker'
     AND l.released_at IS NULL AND l.lease_expires_at>clock_timestamp() AND run.started_at>=l.claimed_at)
   AND w.running_release_sha~'^[a-f0-9]{40}$' AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$';
  IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_PROVIDER_SIGNED_RELEASE_REQUIRED'; END IF;
  v_guard:=public.reality_read_final_loop_shared_continuity_guard_v1(v_p.shift_id);
  IF v_guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
   OR v_guard->>'owner_id' IS DISTINCT FROM v_p.owner_id::text
   OR v_guard->>'shift_id' IS DISTINCT FROM v_p.shift_id::text
   OR v_guard->>'execution_authorized' IS DISTINCT FROM 'false'
   OR coalesce(v_guard->>'continuity_root_id','')!~'^[a-f0-9-]{36}$'
   OR coalesce(v_guard->>'continuity_head_sha256','')!~'^sha256:[a-f0-9]{64}$'
   OR coalesce(v_guard->>'revision','')!~'^[1-9][0-9]*$'
   OR pg_catalog.jsonb_typeof(v_guard->'obligations') IS DISTINCT FROM 'array'
   OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_guard->'obligations') o
       WHERE o->>'original_work_id'=v_p.original_work_id AND o->>'source_ref'=v_p.source_ref)<>1
   OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_guard->'obligations') o
       WHERE o->>'original_work_id'=v_p.original_work_id AND o->>'source_ref'=v_p.source_ref
       AND o->>'continuity_identity_verified'='true' AND o->>'source_proof_verified'='true'
       AND o->>'qualifier_digest_verified'='true' AND o->>'independent_original_outcome_verified'='false')
  THEN RAISE EXCEPTION 'EXACT_PROVIDER_RESERVATION_CONTINUITY_REQUIRED'; END IF;
  v_nonce:=pg_catalog.gen_random_uuid();v_effect:=pg_catalog.split_part(v_p.source_ref,':',3)::uuid;
  SELECT l.lease_expires_at INTO STRICT v_due_at FROM reality_internal.governed_preview_shift_worker_leases_v1 l
   WHERE l.claim_id=v_wake.worker_lease_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp();
  v_binding:=pg_catalog.jsonb_build_object(
   'schema','reality-canonical-provider-reservation-v1','packet_id',v_p.packet_id,
   'owner_id',v_p.owner_id,'shift_id',v_p.shift_id,'original_work_id',v_p.original_work_id,
   'source_ref',v_p.source_ref,'target_ref',v_p.target_ref,'source_epoch_fingerprint',v_p.source_epoch_fingerprint,
   'approval_request_id',v_p.approval_request_id,'approval_receipt_sha256',v_p.approval_receipt_sha256,
   'provider_id',v_provider_id,'effect_id',v_effect,'attempt_nonce',v_nonce,'payload_sha256',v_p.payload_sha256,
   'provider_key_sha256',v_provider.provider_review_key_sha256,'registered_execution_adapter',v_p.registered_execution_adapter,
   'effect_authority_policy_sha256',v_provider.effect_authority_policy_sha256,
   'adapter_acceptance_sha256',v_provider.independently_verified_acceptance_sha256,
   'publisher_worker_run_id',p_worker_run_id,'publisher_worker_lease_id',v_wake.worker_lease_id,'release_sha',v_wake.running_release_sha,
   'release_receipt_sha256',v_wake.release_receipt_sha256,'release_claim_id',v_wake.release_claim_id,
   'continuity_root_id',v_guard->>'continuity_root_id','continuity_head_sha256',v_guard->>'continuity_head_sha256',
   'continuity_revision',(v_guard->>'revision')::bigint,
   'ppf_deadline',pg_catalog.jsonb_build_object('kind','SIGNED_ATTEMPT_LEASE_CHECKPOINT','due_at',v_due_at),
   -- Hash the expectation in the same one-use receipt, before any effect.
   'ppf_effect_expectation',pg_catalog.jsonb_build_object(
    'schema','reality-frozen-provider-effect-expectation-v1',
    'expected_state','COMMITTED','expected_effect_count',1,
    'condition','EXACT_RESERVED_EFFECT_ON_APPROVED_PAYLOAD',
    'not_a_model_forecast',true));
  v_attempt:=pg_catalog.jsonb_build_object('provider_id',v_provider_id,'owner_id',v_p.owner_id,
   'shift_id',v_p.shift_id,'original_work_id',v_p.original_work_id,'effect_id',v_effect,'attempt_nonce',v_nonce,
   'payload_sha256',v_p.payload_sha256,'reservation_receipt_sha256',
   'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(v_binding::text,'UTF8')),'hex'));
 END IF;
 update reality_internal.owner_business_original_effect_approvals_v1
  set authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY',
   reserved_worker_run_id=p_worker_run_id,reserved_at=clock_timestamp(),
   provider_attempt_scope=v_attempt,provider_reservation_binding=v_binding
 where packet_id=p_packet_id and authority_state='APPROVED_ONE_USE_NOT_EXECUTED';
 if not found then raise exception 'BUSINESS_EFFECT_ATOMIC_RESERVATION_LOST';end if;
 return pg_catalog.jsonb_build_object(
  'status','EXACT_APPROVED_BUSINESS_EFFECT_SINGLE_USE_RESERVED',
  'packet_id',v_p.packet_id,'owner_id',v_p.owner_id,
  'shift_id',v_p.shift_id,'original_work_id',v_p.original_work_id,
  'continuity_ref',v_p.continuity_ref,'source_ref',v_p.source_ref,
  'source_epoch_fingerprint',v_p.source_epoch_fingerprint,
  'job_class',v_p.job_class,'effect_type',v_p.effect_type,
  'target_ref',v_p.target_ref,'payload_sha256',v_p.payload_sha256,
  'registered_execution_adapter',v_p.registered_execution_adapter,
  'approval_receipt_sha256',v_p.approval_receipt_sha256,
  'reserved_worker_run_id',p_worker_run_id,
  'one_use_reserved',true,'provider_effect_performed',false,
  'independent_final_original_verified',false,
  'original_job_completed',false,'installation_authorized',false,
  'new_shift_started',false,'production_changed',false)||
  CASE WHEN v_attempt IS NULL THEN '{}'::jsonb ELSE pg_catalog.jsonb_build_object(
   'provider_attempt_scope',v_attempt,'provider_reservation_binding',v_binding,
   'provider_outcome_verified',false,'provider_registration_verified',false,
   'execution_authorized',false,'replay_authorized',false,'new_attempt_authorized',false,
   'next_action','QUALIFY_EXACT_PROVIDER_REGISTRATION_AND_DISPATCH_NO_REPLAY') END;
end $function$
;
REVOKE ALL ON FUNCTION public.reality_claim_approved_business_original_effect_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_approved_business_original_effect_v1(uuid,uuid,text) TO service_role;
COMMIT;
