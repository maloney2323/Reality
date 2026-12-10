-- Overload the existing authenticated Start Job transport; the service must
-- supply the matching digest from the actual Chat consent. No backfill.
CREATE OR REPLACE FUNCTION public.reality_authorize_employee_maintenance_continuation_v1(
 p_owner_id uuid,p_fingerprint text,p_source_observed_at timestamptz,
 p_start_at timestamptz,p_steps jsonb,p_expected_internal_scope_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $start$
DECLARE r jsonb; active_scope jsonb; sorted_sources text; computed text; new_shift uuid;
 keys constant text[]:=ARRAY['INVESTIGATE','BUILD_PRIVATE_CANDIDATE','STAGE_PRIVATE_CANDIDATE',
  'VERIFY_INDEPENDENTLY','REFINE_PRIVATE_CANDIDATE','RETEST_IN_ISOLATION'];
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
 SELECT w.source_scope INTO STRICT active_scope
 FROM reality_internal.governed_employee_completion_warrants_v1 w
 WHERE w.owner_id=p_owner_id AND w.shift_id=new_shift AND w.plan_fingerprint=p_fingerprint
  AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND w.state='ACTIVE' FOR UPDATE;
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
  'EXACT_INTERNAL_MAINTENANCE_START_V1|'||p_owner_id::text||'|'||p_fingerprint||'|'||
  pg_catalog.array_to_string(keys,',')||'|'||sorted_sources,'UTF8')),'hex');
 IF computed IS DISTINCT FROM p_expected_internal_scope_sha256
 THEN RAISE EXCEPTION 'EXACT_INTERNAL_START_JOB_CONSENT_SCOPE_CHANGED'; END IF;
 UPDATE reality_internal.governed_employee_completion_warrants_v1 w
 SET source_scope=(SELECT pg_catalog.jsonb_agg(a.z||pg_catalog.jsonb_build_object('internal_start_scope_v1',
  pg_catalog.jsonb_build_object('scope_sha256',computed,'actions',pg_catalog.to_jsonb(keys),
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
