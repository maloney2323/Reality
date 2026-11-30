-- Candidate internal branch of the existing canonical wake claim.
-- No new public RPC, transport, scheduler, original, or authority.
CREATE OR REPLACE FUNCTION reality_internal.claim_exact_source_admission_event_v1(
 p_owner_id uuid,p_shift_id uuid,p_plan_fingerprint text,p_event_id uuid,
 p_nonce uuid,p_release_sha text,p_worker_run_id uuid,p_lease_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE a record;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SOURCE_ADMISSION_CLAIM_SERVICE_ONLY';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 x
 SET source_admission_worker_run_id=p_worker_run_id,source_admission_worker_lease_id=p_lease_id
 WHERE x.owner_id=p_owner_id AND x.shift_id=p_shift_id AND x.release_sha=p_release_sha
 AND x.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL' AND x.state='CLAIMED_ONCE'
 AND x.claim_id IS NOT NULL AND x.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 AND x.runtime_scope->>'plan_fingerprint'=p_plan_fingerprint
 AND x.runtime_scope->>'source_plan_id'=p_event_id::text
 AND x.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND x.runtime_scope->>'child_execution_enabled'='false'
 AND x.runtime_scope->>'parent_delivery_enabled'='false'
 AND x.source_admission_event_id=p_event_id AND x.source_admission_nonce=p_nonce
 AND x.source_admission_network_request_id>0 AND x.source_admission_worker_run_id IS NULL
 AND x.source_admission_worker_lease_id IS NULL
 AND x.source_admission_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
 AND x.provider_alias_observed_at>=x.claimed_at
 AND x.provider_alias_observed_deployment_id=x.runtime_scope->>'target_deployment_id'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=x.scheduled_alias AND newer.provider_alias_observed_at>x.provider_alias_observed_at)
 AND coalesce(reality_internal.source_admission_scope_current_v1(p_owner_id,p_shift_id,x.runtime_scope),false)
 AND coalesce(reality_internal.source_admission_release_authority_current_v1(x.claim_id),false)
 AND EXISTS(SELECT 1 FROM reality_internal.signed_worker_actual_runs_v1 r
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
 WHERE r.run_id=p_worker_run_id AND r.status='STARTED' AND r.finished_at IS NULL
 AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.started_at>=l.claimed_at
 AND r.started_at>=x.source_admission_queued_at AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes')
 RETURNING x.* INTO a;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','SOURCE_ADMISSION_EVENT_NOT_CLAIMED_NO_REPLAY','execution_authorized',false);END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_SOURCE_ADMISSION_EVENT_CLAIMED',
  'capability_key',a.capability_key,'event_id',p_event_id,'worker_run_id',p_worker_run_id,
  'release_claim_id',a.claim_id,'release_sha',a.release_sha,'owner_id',a.owner_id,'shift_id',a.shift_id,
  'original_work_id',null,'plan_fingerprint',p_plan_fingerprint,
  'source_plan_id',a.runtime_scope->>'source_plan_id','source_ref',a.runtime_scope->>'source_ref',
  'source_head_sha',a.runtime_scope->>'source_head_sha','source_manifest_sha256',a.runtime_scope->>'source_manifest_sha256',
  'source_plan_digest_sha256',a.runtime_scope->>'source_plan_digest_sha256','source_proof_sha256',a.runtime_scope->>'source_proof_sha256',
  'continuity_root_id',a.runtime_scope->>'continuity_root_id','continuity_head_sha256',a.runtime_scope->>'continuity_head_sha256',
  'continuity_revision',(a.runtime_scope->>'continuity_revision')::integer,
  'execution_authorized',false,'original_job_completed',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.claim_exact_source_admission_event_v1(uuid,uuid,text,uuid,uuid,text,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.claim_exact_source_admission_event_v1(uuid,uuid,text,uuid,uuid,text,uuid,uuid) TO service_role;
