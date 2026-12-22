-- Existing Start Job scope can fund preparation only, not external CI or install.
-- Call exclusively from the trusted independent qualification adapter.
CREATE OR REPLACE FUNCTION reality_internal.derive_isolate_diagnostic_test_release_v1(
 p_owner uuid,p_shift uuid,p_original text,p_review text,p_target jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $derive$
DECLARE d jsonb; g jsonb; s record; r reality_internal.governed_worker_release_approvals_v1%ROWTYPE;
  binding jsonb; authority jsonb; fp text; approval text; stamp timestamptz; cutoff timestamptz;
  cap constant text:='REQUALIFY_EXISTING_CONTINUITY_SOURCE';
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true) IS DISTINCT FROM 'true'
  OR coalesce(p_original,'')!~'^work:[a-f0-9]{32}$' OR coalesce(p_review,'')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_qualification',true),'')=''
  OR p_target IS DISTINCT FROM pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_qualification',true)::jsonb
  OR NOT coalesce(p_target@>'{"preview_only":true,"independent_ci_verified":true,"independent_gateway_ci_verified":true,"independent_diagnostic_ci_verified":true,"production_changed":false}'::jsonb,false)
  OR p_target->>'release_sha' IS DISTINCT FROM pg_catalog.current_setting('reality.runtime.isolated_checkpoint_release_sha',true)
  OR p_target->>'deployment_id' IS DISTINCT FROM pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_deployment_id',true)
  OR coalesce(p_target->>'release_sha','')!~'^[a-f0-9]{40}$'
  OR coalesce(p_target->>'deployment_id','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
  OR coalesce(p_target->>'release_ref','')!~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
  OR coalesce(p_target->>'scheduled_alias','')!~'^[a-z0-9-]{6,145}[.]vercel[.]app$'
  OR coalesce(p_target->>'provider_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(p_target->>'isolation_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(p_target->>'independent_ci_run_id','')!~'^[1-9][0-9]{0,17}$'
 THEN RETURN NULL;END IF;
 -- The live warrant and shift, not a caller-supplied grant, own expiry.
 SELECT sh.plan_fingerprint,sh.planned_end_at INTO STRICT s
 FROM reality_internal.governed_employee_shifts_v1 sh
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=sh.owner_id
  AND w.shift_id=sh.shift_id AND w.plan_fingerprint=sh.plan_fingerprint
 WHERE sh.owner_id=p_owner AND sh.shift_id=p_shift AND w.state='ACTIVE'
  AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL
  AND sh.planned_start_at<=pg_catalog.clock_timestamp() AND sh.planned_end_at>pg_catalog.clock_timestamp()
 FOR UPDATE OF sh,w;
 d:=reality_internal.read_qualified_diagnostic_test_scope_v1(p_shift,p_original,p_review);
 IF NOT coalesce(d@>pg_catalog.jsonb_build_object('owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_original,
  'review_receipt_sha256',p_review,'authority_basis','OWNER_EXACT_START_JOB_SCOPE',
  'status','EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED','read_only',true,'execution_authorized',false,
  'installation_authorized',false,'ci_provider_dispatch_authorized',false,'external_publication_authorized',false),false)
 THEN RETURN NULL;END IF;
 g:=reality_internal.read_start_job_internal_action_v1(p_owner,p_shift,s.plan_fingerprint,
  (d->>'maintenance_id')::uuid,d->>'source_ref','RUN_FROZEN_TEST_IN_ISOLATION');
 IF g->>'scope_sha256' IS DISTINCT FROM d->>'grant_receipt_sha256'
  OR coalesce(d->>'grant_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR g->>'frozen_test_window_starts_at' IS NULL OR g->>'planned_end_at' IS NULL THEN RETURN NULL;END IF;
 stamp:=pg_catalog.clock_timestamp();
 cutoff:=LEAST(s.planned_end_at,(g->>'planned_end_at')::timestamptz,
  (g->>'frozen_test_window_starts_at')::timestamptz+interval '4 hours',stamp+interval '15 minutes');
 IF cutoff<=stamp THEN RETURN NULL;END IF;
 binding:=pg_catalog.jsonb_build_object(
  'authority_lane','ISOLATED_EXACT_DIAGNOSTIC_TEST_PREPARATION','target_environment','ISOLATED_PREVIEW',
  'runtime_database_project_ref','txqgqqievsttobujcsli','diagnostic_only',true,'diagnostic_test_preparation_v1',true,
  'runtime_same_shift_verified',true,'independent_qualification_branch_verified',true,
  'independent_gateway_ci_verified',true,'independent_diagnostic_ci_verified',true,
  'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false,
  'owner_id',p_owner,'shift_id',p_shift,'plan_fingerprint',s.plan_fingerprint,'original_work_id',p_original,
  'source_ref',d->>'source_ref','diagnostic_review_receipt_sha256',p_review,'diagnostic_incident_id',d->>'maintenance_id',
  'diagnostic_evidence_sha256',d->>'diagnostic_evidence_sha256','continuity_root_id',d->>'continuity_root_id',
  'continuity_head_sha256',d->>'continuity_head_sha256','continuity_revision',d->'continuity_revision',
  'grant_receipt_sha256',d->>'grant_receipt_sha256','release_sha',p_target->>'release_sha',
  'release_ref',p_target->>'release_ref','scheduled_alias',p_target->>'scheduled_alias',
  'target_deployment_id',p_target->>'deployment_id','provider_release_proof_sha256',p_target->>'provider_proof_sha256',
  'independent_isolation_proof_sha256',p_target->>'isolation_proof_sha256','independent_ci_run_id',p_target->'independent_ci_run_id',
  'execution_authorized',false,'replay_authorized',false,'installation_authorized',false);
 fp:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
  pg_catalog.jsonb_build_array('exact-isolate-test-release-v1',binding)::text,'UTF8')),'hex');
 authority:=pg_catalog.jsonb_build_object('origin','OWNER_EXACT_START_JOB_SCOPE',
  'scope_sha256',d->>'grant_receipt_sha256','review_receipt_sha256',p_review,
  'action','RUN_FROZEN_TEST_IN_ISOLATION','preparation_only',true);
 -- Start from durable evidence, not a manually constructed release row.
 -- No alias assignment is allowed: the exact target is already observed.
 INSERT INTO reality_internal.governed_worker_release_approvals_v1(owner_id,shift_id,scheduled_alias,release_sha,release_ref,
  capability_key,previous_release_sha,previous_release_ref,independent_ci_run_id,provider_release_proof_sha256,
  independent_isolation_proof_sha256,proposal_fingerprint,runtime_scope,expires_at)
 VALUES(p_owner,p_shift,binding->>'scheduled_alias',binding->>'release_sha',binding->>'release_ref',cap,
  binding->>'release_sha',binding->>'release_ref',(p_target->>'independent_ci_run_id')::bigint,
  p_target->>'provider_proof_sha256',p_target->>'isolation_proof_sha256',fp,binding,cutoff) ON CONFLICT DO NOTHING;
 SELECT a.* INTO STRICT r FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=p_owner AND a.shift_id=p_shift AND a.proposal_fingerprint=fp AND a.runtime_scope=binding
  AND a.state IN ('PREPARED','APPROVED_ONCE','CLAIMED_ONCE') AND a.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
 IF r.state='PREPARED' THEN
  approval:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   pg_catalog.jsonb_build_array(r.request_id,fp,authority)::text,'UTF8')),'hex');
  UPDATE reality_internal.governed_worker_release_approvals_v1
  SET state='APPROVED_ONCE',approval_receipt_sha256=approval,approved_at=pg_catalog.clock_timestamp()
  WHERE request_id=r.request_id AND state='PREPARED' AND approval_receipt_sha256 IS NULL AND claim_id IS NULL
  RETURNING * INTO STRICT r;
 END IF;
 RETURN pg_catalog.jsonb_build_object('request_id',r.request_id,'state',r.state,'claim_id',r.claim_id,'scope',binding);
EXCEPTION WHEN no_data_found OR too_many_rows OR invalid_text_representation OR invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END $derive$;
REVOKE ALL ON FUNCTION reality_internal.derive_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.derive_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_produce_isolate_diagnostic_test_release_v1(
 p_owner uuid,p_shift uuid,p_original text,p_review text,p_target jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $produce$
DECLARE prepared jsonb; b jsonb; claimed jsonb; delivered jsonb;
BEGIN
 IF current_user<>'service_role' THEN RETURN NULL;END IF;
 prepared:=reality_internal.derive_isolate_diagnostic_test_release_v1(p_owner,p_shift,p_original,p_review,p_target);
 IF prepared IS NULL THEN RETURN NULL;END IF;
 b:=prepared->'scope';
 IF prepared->>'state'='APPROVED_ONCE' THEN
  claimed:=public.reality_claim_governed_signed_worker_release_v1(p_owner,p_shift,b->>'release_sha',b->>'release_ref',
   'REQUALIFY_EXISTING_CONTINUITY_SOURCE',b->>'scheduled_alias',b->>'release_sha',b->>'release_ref',
   (b->>'independent_ci_run_id')::bigint);
  IF claimed->>'status' IS DISTINCT FROM 'EXACT_SIGNED_CAPABILITY_DELIVERY_CLAIMED' THEN
   RAISE EXCEPTION 'ISOLATE_DIAGNOSTIC_TEST_PRODUCED_RELEASE_NOT_CLAIMED';
  END IF;
 END IF;
 delivered:=public.reality_record_isolate_diagnostic_test_delivery_v1(p_owner,p_shift,b->>'release_sha',b->>'release_ref',
  b->>'scheduled_alias',b->>'target_deployment_id');
 IF delivered->>'status' IS DISTINCT FROM 'ISOLATED_DIAGNOSTIC_TEST_DELIVERY_RECORDED'
  OR delivered->>'original_work_id' IS DISTINCT FROM p_original THEN
  RAISE EXCEPTION 'ISOLATE_DIAGNOSTIC_TEST_PRODUCED_RELEASE_NOT_STAGED';
 END IF;
 RETURN delivered;
END $produce$;
REVOKE ALL ON FUNCTION public.reality_produce_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_produce_isolate_diagnostic_test_release_v1(uuid,uuid,text,text,jsonb) TO service_role;
