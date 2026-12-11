-- Overload the existing authenticated Start Job transport; the service must
-- supply the matching digest from the actual Chat consent. No backfill.
CREATE OR REPLACE FUNCTION public.reality_authorize_employee_maintenance_continuation_v1(
 p_owner_id uuid,p_fingerprint text,p_source_observed_at timestamptz,
 p_start_at timestamptz,p_steps jsonb,p_expected_internal_scope_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $start$
DECLARE r jsonb; active_scope jsonb; sorted_sources text; computed text; new_shift uuid; test_window_starts timestamptz;
 keys constant text[]:=ARRAY['INVESTIGATE','BUILD_PRIVATE_CANDIDATE','STAGE_PRIVATE_CANDIDATE',
  'VERIFY_INDEPENDENTLY','REFINE_PRIVATE_CANDIDATE','RUN_FROZEN_TEST_IN_ISOLATION','RETEST_IN_ISOLATION'];
BEGIN
 IF current_user<>'service_role' OR p_owner_id IS NULL OR
  coalesce(p_expected_internal_scope_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'EXACT_INTERNAL_START_JOB_CONSENT_REQUIRED';END IF;
 -- Reuse the original atomic start and active-shift exclusion. The existing
 -- warrant is created inside this transaction. Any mismatch rolls it back.
 r:=public.reality_authorize_employee_maintenance_continuation_v1(
  p_owner_id,p_fingerprint,p_source_observed_at,p_start_at,p_steps);
 IF r->>'status' IS DISTINCT FROM 'SHIFT_DURABLY_AUTHORIZED'
  OR r->>'owner_expressed_exact_shift_authority' IS DISTINCT FROM 'true'
 THEN RAISE EXCEPTION 'EXACT_INTERNAL_START_JOB_BASE_SCOPE_UNVERIFIED';END IF;
 new_shift:=(r->>'shift_id')::uuid;
 SELECT w.source_scope,GREATEST(sh.planned_start_at,sh.authorized_at) INTO STRICT active_scope,test_window_starts
 FROM reality_internal.governed_employee_completion_warrants_v1 w
 JOIN reality_internal.governed_employee_shifts_v1 sh USING (owner_id,shift_id,plan_fingerprint)
 WHERE w.owner_id=p_owner_id AND w.shift_id=new_shift AND w.plan_fingerprint=p_fingerprint
  AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND w.state='ACTIVE'
  AND sh.authorized_at IS NOT NULL AND sh.planned_start_at=p_start_at FOR UPDATE OF w;
 IF pg_catalog.jsonb_typeof(active_scope) IS DISTINCT FROM 'array' OR pg_catalog.jsonb_array_length(active_scope) NOT BETWEEN 1 AND 4
  OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(active_scope) z WHERE z ? 'internal_start_scope_v1'
   OR coalesce(z->>'maintenance_id','') !~ '^[a-f0-9-]{36}$' OR coalesce(z->>'origin_shift_id','') !~ '^[a-f0-9-]{36}$'
   OR coalesce(z->>'source_ref','') !~ '^https://github[.]com/maloney2323/Reality/(issues|pull)/[1-9][0-9]*$'
   OR coalesce(z->>'independent_review_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$')
 THEN RAISE EXCEPTION 'EXACT_INTERNAL_START_JOB_BASE_SCOPE_UNVERIFIED';END IF;
 SELECT pg_catalog.string_agg(pg_catalog.concat_ws('|',(z->>'maintenance_id'),(z->>'origin_shift_id'),
  (z->>'source_ref'),(z->>'independent_review_receipt_sha256')),';' ORDER BY (z->>'maintenance_id') COLLATE "C")
 INTO sorted_sources FROM pg_catalog.jsonb_array_elements(active_scope) z;
 computed:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  'EXACT_INTERNAL_MAINTENANCE_START_V2|'||p_owner_id::text||'|'||p_fingerprint||'|'||
  pg_catalog.array_to_string(keys,',')||'|'||sorted_sources,'UTF8')),'hex');
 IF computed IS DISTINCT FROM p_expected_internal_scope_sha256
 THEN RAISE EXCEPTION 'EXACT_INTERNAL_START_JOB_CONSENT_SCOPE_CHANGED'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 w
 SET source_scope=(SELECT pg_catalog.jsonb_agg(a.z||pg_catalog.jsonb_build_object('internal_start_scope_v1',
  pg_catalog.jsonb_build_object('scope_sha256',computed,'actions',pg_catalog.to_jsonb(keys),
   'frozen_test_window_anchor','SCHEDULED_START_OR_AUTHORIZATION','frozen_test_window_starts_at',test_window_starts,
   'private_only',true,'installation_authorized',false,'production_changed',false)) ORDER BY a.ordinality)
  FROM pg_catalog.jsonb_array_elements(active_scope) WITH ORDINALITY AS a(z,ordinality))
 WHERE w.owner_id=p_owner_id AND w.shift_id=new_shift AND w.plan_fingerprint=p_fingerprint
  AND w.state='ACTIVE' AND w.source_scope=active_scope;
 IF NOT FOUND THEN RAISE EXCEPTION 'EXACT_INTERNAL_START_JOB_WARRANT_NOT_BOUND';END IF;
 RETURN r||pg_catalog.jsonb_build_object('internal_scope_sha256',computed,'internal_actions_recorded',true,
  'installation_authorized',false,'production_changed',false);
END $start$;
REVOKE ALL ON FUNCTION public.reality_authorize_employee_maintenance_continuation_v1(uuid,text,timestamptz,timestamptz,jsonb,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_authorize_employee_maintenance_continuation_v1(uuid,text,timestamptz,timestamptz,jsonb,text)
 TO service_role;

-- Reusable evidence of exact recorded Start Job consent. An action name is
-- chosen by the trusted caller; no receipt from this reader is a claim.
CREATE OR REPLACE FUNCTION reality_internal.read_start_job_internal_action_v1(
 p_owner uuid,p_shift uuid,p_plan text,p_maintenance uuid,p_source text,p_action text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $action$
DECLARE w record; entry jsonb; authz jsonb; computed text; sorted_sources text; action_list text;
 version text:='EXACT_INTERNAL_MAINTENANCE_START_V1'; test_window_starts timestamptz;
BEGIN
 IF current_user NOT IN ('service_role','postgres') OR p_owner IS NULL OR p_shift IS NULL OR p_maintenance IS NULL
  OR coalesce(p_plan,'') !~ '^sha256:[a-f0-9]{64}$' OR coalesce(p_action,'') NOT IN
  ('INVESTIGATE','BUILD_PRIVATE_CANDIDATE','STAGE_PRIVATE_CANDIDATE','VERIFY_INDEPENDENTLY',
   'REFINE_PRIVATE_CANDIDATE','RUN_FROZEN_TEST_IN_ISOLATION','RETEST_IN_ISOLATION')
 THEN RETURN NULL;END IF;
 SELECT x.source_scope,s.authorized_at,s.planned_start_at,s.planned_end_at INTO STRICT w
 FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s USING (owner_id,shift_id,plan_fingerprint)
 WHERE x.owner_id=p_owner AND x.shift_id=p_shift AND x.plan_fingerprint=p_plan AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.authorized_at IS NOT NULL
  AND s.closed_at IS NULL AND s.planned_start_at<=statement_timestamp() AND s.planned_end_at>statement_timestamp();
 IF jsonb_typeof(w.source_scope) IS DISTINCT FROM 'array' OR jsonb_array_length(w.source_scope) NOT BETWEEN 1 AND 4
 THEN RETURN NULL;END IF;
 SELECT z INTO STRICT entry FROM jsonb_array_elements(w.source_scope) z
 WHERE z->>'maintenance_id'=p_maintenance::text AND z->>'source_ref'=p_source;
 authz:=entry->'internal_start_scope_v1';
 test_window_starts:=w.authorized_at;
 IF authz ? 'frozen_test_window_anchor' OR authz ? 'frozen_test_window_starts_at' THEN
  version:='EXACT_INTERNAL_MAINTENANCE_START_V2';
  test_window_starts:=GREATEST(w.authorized_at,w.planned_start_at);
  IF authz->>'frozen_test_window_anchor' IS DISTINCT FROM 'SCHEDULED_START_OR_AUTHORIZATION'
   OR (authz->>'frozen_test_window_starts_at')::timestamptz IS DISTINCT FROM test_window_starts
  THEN RETURN NULL;END IF;
 END IF;
 IF NOT coalesce(authz @> jsonb_build_object('actions',jsonb_build_array(p_action),'private_only',true,
  'installation_authorized',false,'production_changed',false),false)
  OR coalesce(authz->>'scope_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(w.source_scope) z WHERE z->'internal_start_scope_v1' IS DISTINCT FROM authz
   OR coalesce(z->>'maintenance_id','') !~ '^[a-f0-9-]{36}$' OR coalesce(z->>'origin_shift_id','') !~ '^[a-f0-9-]{36}$'
   OR coalesce(z->>'source_ref','') !~ '^https://github[.]com/maloney2323/Reality/(issues|pull)/[1-9][0-9]*$'
   OR coalesce(z->>'independent_review_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$')
 THEN RETURN NULL;END IF;
 SELECT string_agg(concat_ws('|',z->>'maintenance_id',z->>'origin_shift_id',z->>'source_ref',
  z->>'independent_review_receipt_sha256'),';' ORDER BY (z->>'maintenance_id') COLLATE "C")
 INTO sorted_sources FROM jsonb_array_elements(w.source_scope) z;
 SELECT string_agg(a.key,',' ORDER BY a.n) INTO action_list
 FROM jsonb_array_elements_text(authz->'actions') WITH ORDINALITY a(key,n);
 computed:='sha256:'||encode(sha256(convert_to(version||'|'||p_owner::text||'|'||
  p_plan||'|'||action_list||'|'||sorted_sources,'UTF8')),'hex');
 IF computed IS DISTINCT FROM authz->>'scope_sha256' THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('origin','OWNER_EXACT_START_JOB_SCOPE','scope_sha256',computed,'action',p_action,
  'owner_id',p_owner,'shift_id',p_shift,'maintenance_id',p_maintenance,'source_ref',p_source,
  'authorized_at',w.authorized_at,'planned_end_at',w.planned_end_at,'frozen_test_window_starts_at',test_window_starts,'claim_derived',false,'installation_authorized',false);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END $action$;
REVOKE ALL ON FUNCTION reality_internal.read_start_job_internal_action_v1(uuid,uuid,text,uuid,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_start_job_internal_action_v1(uuid,uuid,text,uuid,text,text)
 TO service_role;
