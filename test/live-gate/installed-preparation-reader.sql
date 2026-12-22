CREATE OR REPLACE FUNCTION reality_internal.read_isolated_diagnostic_preparation_authority_v1(
 p_owner uuid,p_shift uuid,p_plan text,p_maintenance uuid,p_source text,p_review text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $isolated_authority$
DECLARE b jsonb; f jsonb; entry jsonb;
BEGIN
 IF current_user NOT IN ('postgres','service_role')
  OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR coalesce(p_review,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL;END IF;
 -- Both capabilities already belong to the exact Start Job scope. This
 -- reader doesn't grant either or turn a historical checkpoint into consent.
 b:=reality_internal.read_start_job_internal_action_v1(p_owner,p_shift,p_plan,p_maintenance,p_source,'BUILD_PRIVATE_CANDIDATE');
 f:=reality_internal.read_start_job_internal_action_v1(p_owner,p_shift,p_plan,p_maintenance,p_source,'RUN_FROZEN_TEST_IN_ISOLATION');
 IF NOT coalesce(b @> jsonb_build_object('origin','OWNER_EXACT_START_JOB_SCOPE','owner_id',p_owner,
  'shift_id',p_shift,'maintenance_id',p_maintenance,'source_ref',p_source,'action','BUILD_PRIVATE_CANDIDATE',
  'claim_derived',false,'installation_authorized',false),false)
 OR NOT coalesce(f @> jsonb_build_object('origin','OWNER_EXACT_START_JOB_SCOPE','owner_id',p_owner,
  'shift_id',p_shift,'maintenance_id',p_maintenance,'source_ref',p_source,'action','RUN_FROZEN_TEST_IN_ISOLATION',
  'claim_derived',false,'installation_authorized',false),false)
 OR b->>'scope_sha256' IS DISTINCT FROM f->>'scope_sha256'
 OR coalesce(b->>'scope_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR (f->>'frozen_test_window_starts_at')::timestamptz>clock_timestamp()
 OR LEAST((f->>'planned_end_at')::timestamptz,(f->>'frozen_test_window_starts_at')::timestamptz+interval '4 hours')<=clock_timestamp()
 THEN RETURN NULL;END IF;
 SELECT z INTO STRICT entry FROM reality_internal.governed_employee_completion_warrants_v1 w
 CROSS JOIN LATERAL jsonb_array_elements(w.source_scope) z
 WHERE w.owner_id=p_owner AND w.shift_id=p_shift AND w.plan_fingerprint=p_plan AND w.state='ACTIVE'
 AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 AND z->>'maintenance_id'=p_maintenance::text AND z->>'source_ref'=p_source
 AND z->>'origin_shift_id'=p_shift::text AND z->>'independent_review_receipt_sha256'=p_review
 AND z->'internal_start_scope_v1'->>'scope_sha256'=b->>'scope_sha256';
 RETURN jsonb_build_object('grant_receipt_sha256',b->>'scope_sha256','origin','OWNER_EXACT_START_JOB_SCOPE',
  'owner_id',p_owner,'shift_id',p_shift,'maintenance_id',p_maintenance,'source_ref',p_source,
  'review_receipt_sha256',p_review,'read_only',true,'execution_authorized',false,'installation_authorized',false);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END $isolated_authority$;
REVOKE ALL ON FUNCTION reality_internal.read_isolated_diagnostic_preparation_authority_v1(uuid,uuid,text,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_isolated_diagnostic_preparation_authority_v1(uuid,uuid,text,uuid,text,text) TO service_role;
