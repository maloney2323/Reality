-- Existing maintenance warrant -> explicitly consented standing diagnostic activation.
-- No historical authority is fabricated, no new grant is active by default.
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1
 ADD COLUMN IF NOT EXISTS benchmark_activation_delegation_history jsonb NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE reality_internal.governed_worker_release_approvals_v1
 ADD COLUMN IF NOT EXISTS activation_authority jsonb;
CREATE OR REPLACE FUNCTION public.reality_owner_delegate_benchmark_activation_v1(
 p_shift_id uuid,p_request_id uuid,p_proposal_fingerprint text,p_intent text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE w record; a record; grant_record jsonb; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF auth.jwt()->>'role' IS DISTINCT FROM 'authenticated' OR auth.uid() IS NULL
 OR p_intent NOT IN ('AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_8H','AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE','REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION') THEN
 RAISE EXCEPTION 'BENCHMARK_ACTIVATION_EXPLICIT_AUTHENTICATED_OWNER_REQUIRED';END IF;
 SELECT x.*,s.planned_end_at INTO w
 FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=p_shift_id AND x.owner_id=auth.uid() AND x.state='ACTIVE'
 AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
 AND s.authorized_at IS NOT NULL AND s.planned_start_at<=now_at AND s.planned_end_at>now_at FOR UPDATE OF x;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_PARENT_WARRANT_NOT_CURRENT');END IF;
 IF p_intent='REVOKE_DIAGNOSTIC_BENCHMARK_ACTIVATION' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||
   pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('state','REVOKED','at',now_at,'owner_id',auth.uid()))
  WHERE shift_id=p_shift_id;
  RETURN pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_REVOKED');
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND owner_id=auth.uid() AND shift_id=p_shift_id AND proposal_fingerprint=p_proposal_fingerprint
 AND state='PREPARED' AND expires_at>now_at AND capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND runtime_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb
 AND runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
 AND runtime_scope->'activation_artifact'->>'artifact_sha256'~'^sha256:[a-f0-9]{64}$'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=runtime_scope->>'source_ref');
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','BENCHMARK_ACTIVATION_EXACT_QUALIFIED_PACKET_REQUIRED');END IF;
 grant_record:=pg_catalog.jsonb_build_object('state','ACTIVE','grant_id',pg_catalog.gen_random_uuid(),'owner_id',auth.uid(),
 'shift_id',p_shift_id,'scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY','plan_fingerprint',w.plan_fingerprint,
 'source_scope_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex'),
 'source_ref',a.runtime_scope->>'source_ref','original_work_id',a.runtime_scope->>'original_work_id',
 'issued_at',now_at,'expires_at',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.planned_end_at ELSE LEAST(w.planned_end_at,now_at+interval '8 hours') END,
 'completion_condition',CASE WHEN p_intent='AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE' THEN w.mode ELSE 'LEGACY_FIXED_TIME_DELEGATION' END,
 'consent_request_id',p_request_id,'consent_proposal_fingerprint',p_proposal_fingerprint,
 'production_permitted',false,'installation_permitted',false,'business_execution_permitted',false);
 grant_record:=grant_record||pg_catalog.jsonb_build_object('grant_receipt_sha256','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(grant_record::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_employee_completion_warrants_v1 SET benchmark_activation_delegation_history=benchmark_activation_delegation_history||pg_catalog.jsonb_build_array(grant_record)
 WHERE shift_id=p_shift_id AND owner_id=auth.uid();
 RETURN grant_record||pg_catalog.jsonb_build_object('status','OWNER_BENCHMARK_ACTIVATION_DELEGATION_ACTIVE');
END $fn$;
REVOKE ALL ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_delegate_benchmark_activation_v1(uuid,uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION reality_internal.benchmark_activation_grant_current_v1(p_owner uuid,p_shift uuid,p_scope jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE w record; g jsonb; anchor uuid;
BEGIN
 IF current_user<>'service_role' THEN RETURN NULL;END IF;
 IF NOT coalesce(p_scope @> '{"diagnostic_only":true,"target_environment":"CANONICAL_BENCHMARK_PREVIEW","runtime_database_project_ref":"hvkfreoagbrphwghjajw","capability_key":"REQUALIFY_EXISTING_CONTINUITY_SOURCE","child_execution_enabled":false,"parent_delivery_enabled":false,"production_changed":false}'::jsonb,false)
 OR p_scope ? 'additional_source_authority' OR p_scope ? 'additional_source_authority_minutes'
 OR p_scope->'activation_artifact'->>'artifact_kind' IS DISTINCT FROM 'GITHUB_CI_SOURCE_BUNDLE'
 OR coalesce(p_scope->'activation_artifact'->>'artifact_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_scope->'activation_artifact'->>'artifact_id','')!~'^[1-9][0-9]{0,17}$'
 OR p_scope->'activation_artifact'->>'release_sha' IS DISTINCT FROM p_scope->>'release_sha'
 OR p_scope->'activation_artifact'->>'run_id' IS DISTINCT FROM p_scope->>'diagnostic_ci_run_id'
 OR coalesce(p_scope->>'rollback_previous_deployment_id','')!~'^dpl_[A-Za-z0-9_-]{8,75}$'
 OR p_scope->>'rollback_previous_deployment_id'=p_scope->>'target_deployment_id'
 OR coalesce(p_scope->>'rollback_previous_release_sha','')!~'^[a-f0-9]{40}$'
 OR coalesce(p_scope->>'rollback_previous_release_ref','')!~'^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$'
 THEN RETURN NULL;END IF;
 SELECT * INTO w FROM reality_internal.governed_employee_completion_warrants_v1
 WHERE shift_id=p_shift AND owner_id=p_owner AND state='ACTIVE' AND mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
 AND plan_fingerprint=p_scope->>'plan_fingerprint';
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=w.benchmark_activation_delegation_history->-1;
 IF NOT coalesce(g @> pg_catalog.jsonb_build_object('state','ACTIVE','scope','DIAGNOSTIC_BENCHMARK_ACTIVATION_ONLY',
 'owner_id',p_owner,'shift_id',p_shift,'plan_fingerprint',w.plan_fingerprint,'source_ref',p_scope->>'source_ref',
 'original_work_id',p_scope->>'original_work_id','production_permitted',false,'installation_permitted',false,'business_execution_permitted',false),false)
 OR coalesce(g->>'grant_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
 OR (g->>'expires_at')::timestamptz<=pg_catalog.clock_timestamp()
 OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(w.source_scope::text,'UTF8')),'hex')
 OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=p_scope->>'source_ref')
 OR NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner,p_shift,p_scope->>'scheduled_alias',p_scope),false)
 THEN RETURN NULL;END IF;
 -- Use the immutable canonical RAW_SIGNAL event, never invent a Signal Cleaner packet.
 SELECT u.event_id INTO anchor FROM public.universe_events u
 WHERE u.continuity_root_id::text=p_scope->>'continuity_root_id' AND u.parent_event_id IS NULL
 AND u.event_kind='RAW_SIGNAL' AND u.payload->>'owner_id'=p_owner::text AND u.payload->>'shift_id'=p_shift::text
 AND u.payload->>'source_ref'=p_scope->>'source_ref';
 IF NOT FOUND THEN RETURN NULL;END IF;
 RETURN g||pg_catalog.jsonb_build_object('origin_signal_event_id',anchor);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.benchmark_activation_grant_current_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.benchmark_activation_grant_current_v1(uuid,uuid,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_derive_benchmark_activation_approval_v1(p_request_id uuid,p_proposal_fingerprint text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE a record; g jsonb; authority jsonb; receipt text; now_at timestamptz;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'BENCHMARK_ACTIVATION_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='PREPARED'
 AND expires_at>pg_catalog.clock_timestamp() AND approval_receipt_sha256 IS NULL AND claim_id IS NULL FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','DELEGATED_ACTIVATION_PACKET_NOT_CURRENT_NO_REPLAY');END IF;
 g:=reality_internal.benchmark_activation_grant_current_v1(a.owner_id,a.shift_id,a.runtime_scope);
 IF g IS NULL OR a.previous_release_sha IS DISTINCT FROM a.runtime_scope->>'rollback_previous_release_sha'
 OR a.previous_release_ref IS DISTINCT FROM a.runtime_scope->>'rollback_previous_release_ref'
 THEN RETURN pg_catalog.jsonb_build_object('status','DELEGATED_ACTIVATION_SCOPE_OR_AUTHORITY_GAP','request_id',p_request_id,'proposal_fingerprint',p_proposal_fingerprint,'activation_authorized',false);END IF;
 now_at:=pg_catalog.clock_timestamp();
 authority:=pg_catalog.jsonb_build_object('origin','OWNER_STANDING_BENCHMARK_DELEGATION','grant_id',g->>'grant_id',
 'grant_receipt_sha256',g->>'grant_receipt_sha256','origin_signal_event_id',g->>'origin_signal_event_id',
 'artifact',a.runtime_scope->'activation_artifact','previous_deployment_id',a.runtime_scope->>'rollback_previous_deployment_id',
 'rollback_right','RESTORE_VERIFIED_PREVIOUS_PREVIEW_AFTER_INDEPENDENT_FAILURE_ONLY',
 'issued_at',now_at,'activation_expires_at',LEAST(a.expires_at,(g->>'expires_at')::timestamptz,now_at+interval '60 seconds'));
 receipt:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.concat_ws('|',p_request_id::text,a.proposal_fingerprint,authority::text),'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET state='APPROVED_ONCE',approved_at=now_at,expires_at=(authority->>'activation_expires_at')::timestamptz,
 approval_receipt_sha256=receipt,activation_authority=authority
 WHERE request_id=p_request_id AND state='PREPARED' AND expires_at>now_at AND claim_id IS NULL;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','DELEGATED_ACTIVATION_PACKET_SPENT_NO_REPLAY');END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_BENCHMARK_DELEGATED_RELEASE_APPROVED','owner_id',a.owner_id,'shift_id',a.shift_id,
 'release_sha',a.release_sha,'release_ref',a.release_ref,'scheduled_alias',a.scheduled_alias,'capability_key',a.capability_key,
 'receipt_sha256',receipt,'approved_at',now_at,'runtime_scope',a.runtime_scope,'authority_origin','OWNER_STANDING_BENCHMARK_DELEGATION',
 'production_change_permitted',false,'release_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_derive_benchmark_activation_approval_v1(uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_derive_benchmark_activation_approval_v1(uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION reality_internal.benchmark_derived_authority_current_v1(p_owner uuid,p_shift uuid,p_scope jsonb,p_authority jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE g jsonb;
BEGIN
 -- Even an explicit owner test approval is not a release activation grant.
 IF p_scope->>'capability_key'='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY' THEN RETURN false; END IF;
 IF p_authority IS NULL THEN RETURN true;END IF;
 g:=reality_internal.benchmark_activation_grant_current_v1(p_owner,p_shift,p_scope);
 RETURN coalesce(g IS NOT NULL AND p_authority->>'origin'='OWNER_STANDING_BENCHMARK_DELEGATION'
 AND p_authority->>'grant_id'=g->>'grant_id' AND p_authority->>'grant_receipt_sha256'=g->>'grant_receipt_sha256'
 AND p_authority->>'origin_signal_event_id'=g->>'origin_signal_event_id'
 AND p_authority->'artifact'=p_scope->'activation_artifact'
 AND (p_authority->>'activation_expires_at')::timestamptz>pg_catalog.clock_timestamp(),false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.benchmark_derived_authority_current_v1(uuid,uuid,jsonb,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.benchmark_derived_authority_current_v1(uuid,uuid,jsonb,jsonb) TO service_role;

-- Rollback is a separately consumed compensating right. It survives activation expiry,
-- but never rolls back an uncertain provider effect, a newer release, or an unrelated original.
CREATE OR REPLACE FUNCTION public.reality_claim_benchmark_activation_rollback_v1(p_claim_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE a record; rid uuid:=pg_catalog.gen_random_uuid(); now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'BENCHMARK_ROLLBACK_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.claim_id=p_claim_id AND r.state='CLAIMED_ONCE' AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
 AND r.activation_authority->>'origin'='OWNER_STANDING_BENCHMARK_DELEGATION'
 AND r.activation_authority->>'rollback_right'='RESTORE_VERIFIED_PREVIOUS_PREVIEW_AFTER_INDEPENDENT_FAILURE_ONLY'
 AND NOT r.activation_authority ? 'rollback_claim_id' AND r.runtime_scope->>'diagnostic_only'='true'
 AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW' AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND r.provider_alias_observed_at IS NOT NULL AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
 AND r.claimed_at>now_at-interval '15 minutes'
 AND EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 k JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=k.worker_run_id
 WHERE k.release_claim_id=r.claim_id AND k.owner_id=r.owner_id AND k.shift_id=r.shift_id AND k.running_release_sha=r.release_sha
 AND run.status='FAILED' AND run.finished_at IS NOT NULL AND run.finished_at>=k.recorded_at)
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_original_independent_final_receipts_v1 f WHERE f.owner_id=r.owner_id AND f.shift_id=r.shift_id AND f.original_work_id=r.runtime_scope->>'original_work_id')
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer WHERE newer.scheduled_alias=r.scheduled_alias AND newer.claimed_at>r.claimed_at)
 FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','DELEGATED_ROLLBACK_NOT_REQUIRED');END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_authority=activation_authority||
 pg_catalog.jsonb_build_object('rollback_claim_id',rid,'rollback_claimed_at',now_at)
 WHERE request_id=a.request_id AND NOT activation_authority ? 'rollback_claim_id';
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','DELEGATED_ROLLBACK_NOT_REQUIRED');END IF;
 RETURN pg_catalog.jsonb_build_object('status','DELEGATED_ROLLBACK_CLAIMED_ONCE','rollback_claim_id',rid,'rollback_claimed_at',now_at,
 'previous_deployment_id',a.runtime_scope->>'rollback_previous_deployment_id');
END $fn$;
REVOKE ALL ON FUNCTION public.reality_claim_benchmark_activation_rollback_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_benchmark_activation_rollback_v1(uuid) TO service_role;
CREATE OR REPLACE FUNCTION public.reality_record_benchmark_activation_rollback_v1(p_claim_id uuid,p_rollback_claim_id uuid,p_observed_deployment_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'BENCHMARK_ROLLBACK_SERVICE_ONLY';END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1 SET activation_authority=activation_authority||
 pg_catalog.jsonb_build_object('rollback_observed_at',pg_catalog.clock_timestamp(),'rollback_observed_deployment_id',p_observed_deployment_id)
 WHERE claim_id=p_claim_id AND activation_authority->>'rollback_claim_id'=p_rollback_claim_id::text
 AND runtime_scope->>'rollback_previous_deployment_id'=p_observed_deployment_id AND NOT activation_authority ? 'rollback_observed_at';
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','DELEGATED_ROLLBACK_OBSERVATION_NOT_RECORDED_NO_REPLAY');END IF;
 RETURN pg_catalog.jsonb_build_object('status','DELEGATED_ROLLBACK_PREVIOUS_PREVIEW_INDEPENDENTLY_OBSERVED','production_changed',false,'original_job_completed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_record_benchmark_activation_rollback_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_benchmark_activation_rollback_v1(uuid,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_claim_governed_signed_worker_release_v1(p_owner_id uuid, p_shift_id uuid, p_release_sha text, p_release_ref text, p_capability_key text, p_scheduled_alias text, p_previous_release_sha text, p_previous_release_ref text, p_independent_ci_run_id bigint, p_runtime_scope jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
   AND a.runtime_scope=p_runtime_scope
   AND reality_internal.canonical_worker_release_scope_current_v1(a.owner_id,a.shift_id,a.scheduled_alias,a.runtime_scope)
   AND reality_internal.benchmark_derived_authority_current_v1(a.owner_id,a.shift_id,a.runtime_scope,a.activation_authority)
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
  'independent_ci_run_id',r.independent_ci_run_id,'runtime_scope',r.runtime_scope,
  'target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'one_use_service_claim',true,'owner_approved_exact_release',true,
  'claim_id',r.claim_id,'authority_origin',coalesce(r.activation_authority->>'origin','EXACT_OWNER_APPROVAL'),
  'approval_receipt_sha256',r.approval_receipt_sha256,
  'production_change_permitted',false,'original_job_completed',false);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(p_owner_id uuid, p_shift_id uuid, p_release_sha text, p_scheduled_alias text, p_capability_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE a record;
BEGIN
 IF current_user<>'service_role' THEN
  RAISE EXCEPTION 'SIGNED_RELEASE_APPROVAL_READ_SERVICE_ONLY';
 END IF;
 SELECT * INTO a FROM
  reality_internal.governed_worker_release_approvals_v1
 WHERE owner_id=p_owner_id AND shift_id=p_shift_id
   AND release_sha=p_release_sha AND scheduled_alias=p_scheduled_alias
   AND capability_key=p_capability_key
   AND p_capability_key<>'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
   AND ((state='APPROVED_ONCE' AND expires_at>pg_catalog.clock_timestamp()
    AND reality_internal.canonical_worker_release_scope_current_v1(owner_id,shift_id,scheduled_alias,runtime_scope)
    AND reality_internal.benchmark_derived_authority_current_v1(owner_id,shift_id,runtime_scope,activation_authority))
    OR (state='CLAIMED_ONCE' AND claim_id IS NOT NULL AND claimed_at IS NOT NULL));
 IF NOT FOUND THEN
  RETURN pg_catalog.jsonb_build_object(
   'status','SIGNED_RELEASE_EXACT_OWNER_APPROVAL_NOT_FOUND',
   'owner_approval_granted',false);
 END IF;
 RETURN pg_catalog.jsonb_build_object(
  'status','EXACT_PREVIEW_RELEASE_OWNER_APPROVED',
  'owner_id',a.owner_id,'shift_id',a.shift_id,
  'release_sha',a.release_sha,'release_ref',a.release_ref,
  'scheduled_alias',a.scheduled_alias,
  'capability_key',a.capability_key,
  'receipt_sha256',a.approval_receipt_sha256,
  'approved_at',a.approved_at,'runtime_scope',a.runtime_scope,'claim_id',a.claim_id,'claimed_at',a.claimed_at,'decision_state',a.state,
  -- Historical claimed receipts remain readable after expiry. They are not
  -- reusable activation authority. The provider adapter requires this
  -- separate fresh authorization before the actual external write.
  'activation_expires_at',a.expires_at,
  'authority_origin',coalesce(a.activation_authority->>'origin','EXACT_OWNER_APPROVAL'),
  'activation_claim_current',coalesce(a.state='CLAIMED_ONCE'
    AND a.claim_id IS NOT NULL AND a.claimed_at IS NOT NULL
    AND a.claimed_at>=a.approved_at
    AND a.claimed_at>pg_catalog.clock_timestamp()-interval '60 seconds'
    AND a.claimed_at<=pg_catalog.clock_timestamp()
    AND a.expires_at>pg_catalog.clock_timestamp()
    AND reality_internal.benchmark_derived_authority_current_v1(a.owner_id,a.shift_id,a.runtime_scope,a.activation_authority)
    AND a.provider_alias_observed_at IS NULL
    AND a.provider_alias_observed_deployment_id IS NULL
    AND reality_internal.canonical_worker_release_scope_current_v1(a.owner_id,a.shift_id,a.scheduled_alias,a.runtime_scope),false),
  'target_environment','CANONICAL_BENCHMARK_PREVIEW',
  'production_change_permitted',false);
END $function$
;
REVOKE ALL ON FUNCTION public.reality_claim_governed_signed_worker_release_v1(uuid,uuid,text,text,text,text,text,text,bigint,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_governed_signed_worker_release_v1(uuid,uuid,text,text,text,text,text,text,bigint,jsonb) TO service_role;
REVOKE ALL ON FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(uuid,uuid,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_read_governed_signed_worker_release_approval_v1(uuid,uuid,text,text,text) TO service_role;

-- Separate consent, on the existing shift warrant, for independently
-- qualified frozen tests. No grant is created by installing this code.
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1
 ADD COLUMN IF NOT EXISTS isolated_test_delegation_history jsonb NOT NULL DEFAULT '[]'::jsonb;

CREATE OR REPLACE FUNCTION public.reality_owner_delegate_isolated_maintenance_tests_v1(
 p_shift_id uuid,p_request_id uuid,p_proposal_fingerprint text,p_intent text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $isolated_consent$
DECLARE w record; a record; g jsonb; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF auth.jwt()->>'role' IS DISTINCT FROM 'authenticated' OR auth.uid() IS NULL
  OR coalesce(p_intent,'') NOT IN ('AUTHORIZE_ISOLATED_MAINTENANCE_TESTS_4H_4','REVOKE_ISOLATED_MAINTENANCE_TESTS')
 THEN RAISE EXCEPTION 'ISOLATED_TEST_AUTHENTICATED_OWNER_REQUIRED';END IF;
 SELECT x.*,s.planned_end_at INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id
  AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.shift_id=p_shift_id AND x.owner_id=auth.uid() AND x.state='ACTIVE'
  AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND s.closed_at IS NULL
  AND s.authorized_at IS NOT NULL AND s.planned_start_at<=now_at AND s.planned_end_at>now_at FOR UPDATE OF x;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','ISOLATED_TEST_PARENT_WARRANT_NOT_CURRENT'); END IF;
 IF p_intent='REVOKE_ISOLATED_MAINTENANCE_TESTS' THEN
  IF w.isolated_test_delegation_history->-1->>'state'='ACTIVE' THEN
   UPDATE reality_internal.governed_employee_completion_warrants_v1
    SET isolated_test_delegation_history=isolated_test_delegation_history||jsonb_build_array(jsonb_build_object('state','REVOKED','at',now_at))
    WHERE shift_id=p_shift_id AND owner_id=auth.uid() AND plan_fingerprint=w.plan_fingerprint;
  END IF;
  RETURN jsonb_build_object('status','OWNER_ISOLATED_MAINTENANCE_TEST_DELEGATION_REVOKED');
 END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(w.isolated_test_delegation_history) z
  WHERE z->>'consent_request_id'=p_request_id::text)
 OR (w.isolated_test_delegation_history->-1->>'state'='ACTIVE'
  AND (w.isolated_test_delegation_history->-1->>'expires_at')::timestamptz>now_at)
 THEN RETURN jsonb_build_object('status','ISOLATED_TEST_OWNER_CONSENT_NOT_CURRENT_NO_REPLAY');END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND owner_id=auth.uid() AND shift_id=p_shift_id
  AND proposal_fingerprint=p_proposal_fingerprint AND state='PREPARED' AND expires_at>now_at
  AND capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY' AND runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
  AND runtime_scope->>'prepared_ci_runner_proof_sha256'~'^sha256:[a-f0-9]{64}$'
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=runtime_scope->>'source_ref');
 IF NOT FOUND THEN RETURN jsonb_build_object('status','ISOLATED_TEST_EXACT_QUALIFIED_PACKET_REQUIRED');END IF;
 IF NOT reality_internal.exact_prepared_ci_approval_scope_current_v1(a.owner_id,a.shift_id,a.runtime_scope)
 THEN RETURN jsonb_build_object('status','ISOLATED_TEST_EXACT_QUALIFIED_PACKET_REQUIRED');END IF;
 g:=jsonb_build_object('state','ACTIVE','grant_id',gen_random_uuid(),'scope','EXACT_ISOLATED_MAINTENANCE_TESTS_ONLY',
  'owner_id',auth.uid(),'shift_id',p_shift_id,'plan_fingerprint',w.plan_fingerprint,'max_test_admissions',4,
  'issued_at',now_at,'expires_at',LEAST(w.planned_end_at,now_at+interval '4 hours'),
  'source_scope_sha256','sha256:'||encode(sha256(convert_to(w.source_scope::text,'UTF8')),'hex'),
  'consent_request_id',p_request_id,'installation_permitted',false,'external_publication_permitted',false,
  'production_permitted',false,'governance_modification_permitted',false);
 g:=g||jsonb_build_object('grant_receipt_sha256','sha256:'||encode(sha256(convert_to(g::text,'UTF8')),'hex'));
 UPDATE reality_internal.governed_employee_completion_warrants_v1
 SET isolated_test_delegation_history=isolated_test_delegation_history||jsonb_build_array(g)
 WHERE shift_id=p_shift_id AND owner_id=auth.uid() AND plan_fingerprint=w.plan_fingerprint;
 RETURN g||jsonb_build_object('status','OWNER_ISOLATED_MAINTENANCE_TEST_DELEGATION_ACTIVE');
END $isolated_consent$;
REVOKE ALL ON FUNCTION public.reality_owner_delegate_isolated_maintenance_tests_v1(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_owner_delegate_isolated_maintenance_tests_v1(uuid,uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION reality_internal.current_isolated_maintenance_test_delegation_v1(p_owner uuid,p_shift uuid,p_scope jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $isolated_grant$
DECLARE w record; g jsonb;
BEGIN
 IF current_user<>'service_role' OR p_scope->>'capability_key' IS DISTINCT FROM 'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  OR (p_scope ?| ARRAY['retest_identity_sha256','retest_attempt_id','retest_proposed_sha256','retest_scope_sha256']) THEN RETURN NULL;END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id
  AND s.plan_fingerprint=x.plan_fingerprint
 WHERE x.owner_id=p_owner AND x.shift_id=p_shift AND x.plan_fingerprint=p_scope->>'plan_fingerprint'
  AND x.state='ACTIVE' AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL;END IF;
 g:=w.isolated_test_delegation_history->-1;
 IF NOT coalesce(g @> jsonb_build_object('state','ACTIVE','scope','EXACT_ISOLATED_MAINTENANCE_TESTS_ONLY',
  'owner_id',p_owner,'shift_id',p_shift,'plan_fingerprint',w.plan_fingerprint,'max_test_admissions',4,
  'installation_permitted',false,'production_permitted',false,'external_publication_permitted',false,
  'governance_modification_permitted',false),false)
  OR g->>'grant_receipt_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((g-'grant_receipt_sha256')::text,'UTF8')),'hex')
  OR (g->>'expires_at')::timestamptz<=clock_timestamp()
  OR g->>'source_scope_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(w.source_scope::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(w.source_scope) x WHERE x->>'source_ref'=p_scope->>'source_ref')
 THEN RETURN NULL;END IF;
 RETURN g;
END $isolated_grant$;
REVOKE ALL ON FUNCTION reality_internal.current_isolated_maintenance_test_delegation_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.current_isolated_maintenance_test_delegation_v1(uuid,uuid,jsonb) TO service_role;

-- Adapt explicit Start Job scope to the existing frozen-test approval ledger.
-- A prepared packet still has to pass the independent exact-scope checks.
CREATE OR REPLACE FUNCTION reality_internal.current_start_job_isolated_test_grant_v1(p_owner uuid,p_shift uuid,p_scope jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $start_grant$
DECLARE proof jsonb; expires timestamptz; action text:='RUN_FROZEN_TEST_IN_ISOLATION';
BEGIN
 -- The existing SECURITY DEFINER notifier rechecks this read as postgres.
 IF current_user NOT IN ('service_role','postgres') OR p_scope->>'capability_key' IS DISTINCT FROM 'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'
  OR coalesce(p_scope->>'maintenance_id','') !~ '^[a-f0-9-]{36}$'
  OR NOT coalesce(p_scope @> '{"isolated_frozen_ci_only":true,"external_publication_authorized":false,
   "installation_authorized":false,"production_changed":false,"replay_authorized":false}'::jsonb,false)
  OR pg_catalog.to_regprocedure('reality_internal.read_start_job_internal_action_v1(uuid,uuid,text,uuid,text,text)') IS NULL
  OR EXISTS(SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1 w
    WHERE w.owner_id=p_owner AND w.shift_id=p_shift AND w.plan_fingerprint=p_scope->>'plan_fingerprint'
     AND w.isolated_test_delegation_history->-1->>'state'='REVOKED')
 THEN RETURN NULL;END IF;
 IF p_scope ?| ARRAY['retest_identity_sha256','retest_attempt_id','retest_proposed_sha256','retest_scope_sha256'] THEN
  IF coalesce(p_scope->>'retest_attempt_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
   OR coalesce(p_scope->>'retest_identity_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR coalesce(p_scope->>'retest_proposed_sha256','') !~ '^sha256:[a-f0-9]{64}$'
   OR coalesce(p_scope->>'retest_scope_sha256','') !~ '^sha256:[a-f0-9]{64}$'
  THEN RETURN NULL;END IF;
  action:='RETEST_IN_ISOLATION';
 END IF;
 proof:=reality_internal.read_start_job_internal_action_v1(p_owner,p_shift,p_scope->>'plan_fingerprint',
  (p_scope->>'maintenance_id')::uuid,p_scope->>'source_ref',action);
 IF proof IS NULL THEN RETURN NULL;END IF;
 expires:=LEAST((proof->>'planned_end_at')::timestamptz,(proof->>'frozen_test_window_starts_at')::timestamptz+interval '4 hours');
 IF expires IS NULL OR (proof->>'frozen_test_window_starts_at')::timestamptz>clock_timestamp() OR expires<=clock_timestamp() THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('origin','OWNER_EXACT_START_JOB_SCOPE','grant_id',p_shift,
  'grant_receipt_sha256',proof->>'scope_sha256','expires_at',expires)
  || CASE WHEN action='RETEST_IN_ISOLATION' THEN jsonb_build_object(
   'action',action,'retest_identity_sha256',p_scope->>'retest_identity_sha256') ELSE '{}'::jsonb END;
EXCEPTION WHEN invalid_text_representation THEN RETURN NULL;
END $start_grant$;
REVOKE ALL ON FUNCTION reality_internal.current_start_job_isolated_test_grant_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.current_start_job_isolated_test_grant_v1(uuid,uuid,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_derive_exact_isolated_maintenance_test_approval_v1(p_request_id uuid,p_proposal_fingerprint text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $isolated_derive$
DECLARE a record; g jsonb; authority jsonb; receipt text; now_at timestamptz;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'ISOLATED_TEST_DERIVATION_SERVICE_ONLY';END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1
 WHERE request_id=p_request_id AND proposal_fingerprint=p_proposal_fingerprint AND state='PREPARED'
  AND expires_at>clock_timestamp() AND approval_receipt_sha256 IS NULL AND claim_id IS NULL
  AND capability_key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY' FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','ISOLATED_TEST_PACKET_NOT_CURRENT_NO_REPLAY');END IF;
 PERFORM 1 FROM reality_internal.governed_employee_completion_warrants_v1
 WHERE owner_id=a.owner_id AND shift_id=a.shift_id AND plan_fingerprint=a.runtime_scope->>'plan_fingerprint' FOR UPDATE;
 g:=reality_internal.current_isolated_maintenance_test_delegation_v1(a.owner_id,a.shift_id,a.runtime_scope);
 IF g IS NULL THEN
  g:=reality_internal.current_start_job_isolated_test_grant_v1(a.owner_id,a.shift_id,a.runtime_scope);
 END IF;
 IF g IS NULL OR NOT reality_internal.canonical_worker_release_scope_current_v1(a.owner_id,a.shift_id,a.scheduled_alias,a.runtime_scope)
 THEN RETURN jsonb_build_object('status','ISOLATED_TEST_DELEGATION_OR_SCOPE_NOT_CURRENT');END IF;
 IF (SELECT count(*) FROM reality_internal.governed_worker_release_approvals_v1
  WHERE owner_id=a.owner_id AND shift_id=a.shift_id AND capability_key=a.capability_key
   AND (activation_authority->>'grant_id'=g->>'grant_id' OR
    (g->>'origin'='OWNER_EXACT_START_JOB_SCOPE' AND activation_authority->>'origin'='OWNER_STANDING_ISOLATED_TEST_DELEGATION'
     AND approved_at>clock_timestamp()-interval '4 hours')))>=4
 THEN RETURN jsonb_build_object('status','ISOLATED_TEST_DELEGATION_BUDGET_EXHAUSTED');END IF;
 now_at:=clock_timestamp();
 authority:=jsonb_build_object('origin',coalesce(g->>'origin','OWNER_STANDING_ISOLATED_TEST_DELEGATION'),
  'grant_id',g->>'grant_id','grant_receipt_sha256',g->>'grant_receipt_sha256')
  || CASE WHEN g->>'action'='RETEST_IN_ISOLATION' THEN jsonb_build_object(
   'action',g->>'action','retest_identity_sha256',g->>'retest_identity_sha256') ELSE '{}'::jsonb END;
 receipt:='sha256:'||encode(sha256(convert_to(concat_ws('|','APPROVED_ISOLATED_TEST',a.request_id::text,a.proposal_fingerprint,
  a.owner_id::text,now_at::text,authority::text),'UTF8')),'hex');
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET state='APPROVED_ONCE',approved_at=now_at,approval_receipt_sha256=receipt,
  expires_at=LEAST(a.expires_at,(g->>'expires_at')::timestamptz),activation_authority=authority
 WHERE request_id=p_request_id AND state='PREPARED' AND claim_id IS NULL AND expires_at>now_at;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','ISOLATED_TEST_PACKET_SPENT_NO_REPLAY');END IF;
 RETURN jsonb_build_object('status','EXACT_ISOLATED_TEST_DELEGATED_APPROVAL_RECORDED','request_id',p_request_id,
  'owner_id',a.owner_id,'shift_id',a.shift_id,'receipt_sha256',receipt,'ci_provider_dispatch_authorized',false,
  'installation_authorized',false,'production_changed',false);
END $isolated_derive$;
REVOKE ALL ON FUNCTION public.reality_derive_exact_isolated_maintenance_test_approval_v1(uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_derive_exact_isolated_maintenance_test_approval_v1(uuid,text) TO service_role;
