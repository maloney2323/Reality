-- Isolate-only continuation of the existing signed-release observation route.
-- Claim precedes any provider effect. An independent readback and native
-- event staging commit together; this routine never changes a provider alias.
CREATE OR REPLACE FUNCTION reality_internal.record_isolate_diagnostic_test_delivery_v1(
 p_owner_id uuid,p_shift_id uuid,p_release_sha text,p_release_ref text,
 p_scheduled_alias text,p_deployment_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $delivery$
DECLARE a record; e uuid; d jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL;END IF;
 BEGIN
 SELECT * INTO STRICT a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.release_sha=p_release_sha
 AND r.release_ref=p_release_ref AND r.scheduled_alias=p_scheduled_alias
 AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND r.state='CLAIMED_ONCE'
 AND r.claim_id IS NOT NULL AND r.approved_at IS NOT NULL AND r.claimed_at>=r.approved_at
 AND r.expires_at>clock_timestamp()
 AND r.runtime_scope @> '{"target_environment":"ISOLATED_PREVIEW","runtime_database_project_ref":"txqgqqievsttobujcsli","diagnostic_only":true,"diagnostic_test_preparation_v1":true}'::jsonb
 AND r.runtime_scope->>'target_deployment_id'=p_deployment_id
 FOR UPDATE;
 EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
 END;
 -- Serialize with revocation and shift closure. Read the live warrant again
 -- inside the same transaction, not a cached qualification from the route.
 PERFORM 1 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 WHERE s.owner_id=p_owner_id AND s.shift_id=p_shift_id AND s.closed_at IS NULL
 AND s.planned_end_at>clock_timestamp() AND w.state='ACTIVE' FOR UPDATE OF s,w;
 IF NOT FOUND THEN RETURN NULL;END IF;
 IF a.provider_alias_observed_at IS NOT NULL THEN
  -- Lost acknowledgement: recover the same durable event, without a second
  -- write or a new wake. A revoked or superseded approval cannot advance.
  d:=reality_internal.read_diagnostic_test_release_scope_v1(a.claim_id);
  IF d IS NULL OR a.provider_alias_observed_deployment_id IS DISTINCT FROM p_deployment_id THEN RETURN NULL;END IF;
  BEGIN
  SELECT event_id INTO STRICT e FROM reality_internal.final_loop_resume_events_v1
  WHERE release_continuation_claim_id=a.claim_id AND signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
  AND owner_id=p_owner_id AND shift_id=p_shift_id AND original_work_id=d->>'original_work_id'
  AND source_receipt_sha256=d->>'review_receipt_sha256';
  EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN NULL;
  END;
 ELSE
  IF a.provider_alias_observed_deployment_id IS NOT NULL THEN RETURN NULL;END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1
  SET provider_alias_observed_at=clock_timestamp(),provider_alias_observed_deployment_id=p_deployment_id
  WHERE request_id=a.request_id AND provider_alias_observed_at IS NULL;
  IF NOT FOUND THEN RETURN NULL;END IF;
  e:=reality_internal.stage_diagnostic_test_preparation_v1(a.claim_id);
  IF e IS NULL THEN RAISE EXCEPTION 'ISOLATE_DIAGNOSTIC_TEST_DELIVERY_NOT_STAGED';END IF;
 END IF;
 RETURN jsonb_build_object('status','ISOLATED_DIAGNOSTIC_TEST_DELIVERY_RECORDED','claim_id',a.claim_id,
 'event_id',e,'owner_id',p_owner_id,'shift_id',p_shift_id,'original_work_id',a.runtime_scope->>'original_work_id',
 'release_sha',p_release_sha,'release_ref',p_release_ref,'scheduled_alias',p_scheduled_alias,'deployment_id',p_deployment_id,
 'execution_authorized',false,'installation_authorized',false,'original_job_completed',false,'production_changed',false,'replay_authorized',false);
END $delivery$;
REVOKE ALL ON FUNCTION reality_internal.record_isolate_diagnostic_test_delivery_v1(uuid,uuid,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.record_isolate_diagnostic_test_delivery_v1(uuid,uuid,text,text,text,text) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_record_isolate_diagnostic_test_delivery_v1(
 p_owner_id uuid,p_shift_id uuid,p_release_sha text,p_release_ref text,p_scheduled_alias text,p_deployment_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $rpc$
BEGIN
 IF current_user<>'service_role' THEN RETURN NULL;END IF;
 RETURN reality_internal.record_isolate_diagnostic_test_delivery_v1(
 p_owner_id,p_shift_id,p_release_sha,p_release_ref,p_scheduled_alias,p_deployment_id);
END $rpc$;
REVOKE ALL ON FUNCTION public.reality_record_isolate_diagnostic_test_delivery_v1(uuid,uuid,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_isolate_diagnostic_test_delivery_v1(uuid,uuid,text,text,text,text) TO service_role;
