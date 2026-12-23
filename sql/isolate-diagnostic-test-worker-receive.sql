-- Acquire only exact authority and lease locks through a bounded definer;
-- do not grant service_role broad UPDATE on the owner warrant or shift.
CREATE OR REPLACE FUNCTION reality_internal.lock_isolate_diagnostic_test_worker_v1(
 p_owner uuid,p_shift uuid,p_worker uuid,p_lease uuid,p_plan text
) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $lock$
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
 THEN RETURN false;END IF;
 PERFORM 1 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
  ON w.shift_id=s.shift_id AND w.owner_id=s.owner_id AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker
 WHERE s.shift_id=p_shift AND s.owner_id=p_owner AND s.plan_fingerprint=p_plan
  AND w.state='ACTIVE' AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.planned_start_at<=pg_catalog.clock_timestamp() AND s.planned_end_at>pg_catalog.clock_timestamp()
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.status='STARTED' AND r.finished_at IS NULL
  AND r.worker_stage='EXACT_DIAGNOSTIC_FROZEN_TEST_PREPARATION' AND r.started_at>=l.claimed_at
 FOR UPDATE OF s,w,l,r;
 RETURN FOUND;
END $lock$;
REVOKE ALL ON FUNCTION reality_internal.lock_isolate_diagnostic_test_worker_v1(uuid,uuid,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.lock_isolate_diagnostic_test_worker_v1(uuid,uuid,uuid,uuid,text)
 TO service_role;
-- Isolate-only receiver. Runtime flags remain off in a passive package.
-- Claim and existing signed-worker witness are one transaction.
CREATE OR REPLACE FUNCTION public.reality_claim_isolate_diagnostic_test_worker_v1(
 p_owner uuid,p_shift uuid,p_event uuid,p_nonce uuid,p_release_sha text,
 p_worker uuid,p_lease uuid,p_plan text,p_deployment text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $receive$
DECLARE d jsonb; rel record; caps text[]; fingerprint text;
BEGIN
 IF current_user<>'service_role'
  OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
 THEN RETURN NULL;END IF;
 SELECT a.claim_id,a.release_ref INTO STRICT rel
 FROM reality_internal.final_loop_resume_events_v1 e
 JOIN reality_internal.governed_worker_release_approvals_v1 a
  ON a.claim_id=e.release_continuation_claim_id AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id
 WHERE e.event_id=p_event AND e.owner_id=p_owner AND e.shift_id=p_shift
  AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND a.release_sha=p_release_sha
  AND a.provider_alias_observed_deployment_id=p_deployment
  AND a.runtime_scope->>'target_deployment_id'=p_deployment;
 IF reality_internal.lock_isolate_diagnostic_test_worker_v1(p_owner,p_shift,p_worker,p_lease,p_plan)
  IS DISTINCT FROM true THEN RETURN NULL;END IF;
 d:=reality_internal.claim_diagnostic_test_preparation_event_v1(
  p_owner,p_shift,p_event,p_nonce,p_release_sha,p_worker,p_lease,p_plan);
 IF d IS NULL THEN RETURN NULL;END IF;
 caps:=ARRAY['REQUALIFY_EXISTING_CONTINUITY_SOURCE',d->>'next_action'];
 fingerprint:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.concat_ws('|',p_worker::text,p_owner::text,p_shift::text,p_release_sha,rel.release_ref,
   rel.claim_id::text,pg_catalog.array_to_string(caps,',')),'UTF8')),'hex');
 INSERT INTO reality_internal.governed_signed_worker_release_wakes_v1(worker_run_id,owner_id,shift_id,
  running_release_sha,running_release_ref,operating_lane,registered_capabilities,release_receipt_sha256,
  release_claim_id,worker_lease_id)
 VALUES(p_worker,p_owner,p_shift,p_release_sha,rel.release_ref,'NORMAL_SIGNED_SHIFT',
  caps,fingerprint,rel.claim_id,p_lease);
 RETURN pg_catalog.jsonb_build_object('status','ISOLATED_DIAGNOSTIC_TEST_WORKER_CLAIMED',
  'owner_id',p_owner,'shift_id',p_shift,'event_id',p_event,'worker_run_id',p_worker,'lease_id',p_lease,
  'release_sha',p_release_sha,'deployment_id',p_deployment,'claim_id',rel.claim_id,'scope',d,
  'execution_authorized',false,'replay_authorized',false,'installation_authorized',false,
  'original_job_completed',false,'production_changed',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
END $receive$;
REVOKE ALL ON FUNCTION public.reality_claim_isolate_diagnostic_test_worker_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_isolate_diagnostic_test_worker_v1(uuid,uuid,uuid,uuid,text,uuid,uuid,text,text)
 TO service_role;
