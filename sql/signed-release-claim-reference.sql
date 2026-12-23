CREATE OR REPLACE FUNCTION public.reality_claim_governed_signed_worker_release_v1(
 p_owner_id uuid,p_shift_id uuid,p_release_sha text,p_release_ref text,
 p_capability_key text,p_scheduled_alias text,
 p_previous_release_sha text,p_previous_release_ref text,
 p_independent_ci_run_id bigint
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
 SET search_path='' AS $fn$
DECLARE r record; claim uuid:=pg_catalog.gen_random_uuid();
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_CLAIM_SERVICE_ONLY';
 END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 a
 SET state='CLAIMED_ONCE',claim_id=claim,
  claimed_at=pg_catalog.clock_timestamp()
 WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id
   AND a.release_sha=p_release_sha AND a.release_ref=p_release_ref
   AND a.capability_key=p_capability_key
   AND p_capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND a.scheduled_alias=p_scheduled_alias
   AND a.previous_release_sha=p_previous_release_sha
   AND a.previous_release_ref=p_previous_release_ref
   AND a.independent_ci_run_id=p_independent_ci_run_id
   AND a.state='APPROVED_ONCE'
   AND a.expires_at>pg_catalog.clock_timestamp()
   AND a.approval_receipt_sha256 IS NOT NULL
 RETURNING * INTO r;
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_ONE_USE_AUTHORITY_MISSING',
   'one_use_service_claim',false,'owner_approved_exact_release',false,
   'production_change_permitted',false);
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_SIGNED_CAPABILITY_DELIVERY_CLAIMED',
  'owner_id',r.owner_id,'shift_id',r.shift_id,
  'release_sha',r.release_sha,'release_ref',r.release_ref,
  'capability_key',r.capability_key,'scheduled_alias',r.scheduled_alias,
  'previous_release_sha',r.previous_release_sha,
  'previous_release_ref',r.previous_release_ref,
  'independent_ci_run_id',r.independent_ci_run_id,
  'target_environment','ISOLATED_PREVIEW',
  'one_use_service_claim',true,'owner_approved_exact_release',true,
  'claim_id',r.claim_id,
  'approval_receipt_sha256',r.approval_receipt_sha256,
  'production_change_permitted',false,'original_job_completed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_claim_governed_signed_worker_release_v1(uuid,uuid,text,text,text,text,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_governed_signed_worker_release_v1(uuid,uuid,text,text,text,text,text,text,bigint) TO service_role;
