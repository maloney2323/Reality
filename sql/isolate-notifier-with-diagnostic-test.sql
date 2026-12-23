CREATE OR REPLACE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid DEFAULT NULL)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE a record; target text; pinned_sha text; token text; bypass text;
 req bigint; now_at timestamptz:=pg_catalog.clock_timestamp();
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.current_setting('reality.runtime.isolated_checkpoint_wake_enabled',true) IS DISTINCT FROM 'true'
 THEN RETURN NULL;END IF;
 -- An isolated branch must have its own Vault values. Never fall back to a
 -- shared benchmark host or infer a host from caller-supplied headers.
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_isolated_worker_url_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_isolated_worker_token_v1'),
  max(decrypted_secret) FILTER(WHERE name='reality_final_loop_isolated_worker_bypass_v1')
 INTO target,token,bypass FROM vault.decrypted_secrets
 WHERE name IN ('reality_final_loop_isolated_worker_url_v1','reality_final_loop_isolated_worker_token_v1',
  'reality_final_loop_isolated_worker_bypass_v1');
 pinned_sha:=pg_catalog.current_setting('reality.runtime.isolated_checkpoint_release_sha',true);
 IF coalesce(token,'') !~ '^[a-f0-9]{64}$' OR pg_catalog.length(coalesce(bypass,''))<10
  OR coalesce(pinned_sha,'') !~ '^[a-f0-9]{40}$'
  OR target IS NULL OR target LIKE 'https://reality-signed-worker-maloney2323-5310s-projects.vercel.app/%'
 THEN RETURN NULL;END IF;
 SELECT x.owner_id,x.shift_id,x.release_sha,x.runtime_scope,e.event_id,
  e.signal_kind,e.signal_next_action,
  CASE WHEN e.signal_next_action IN ('INSTALL_EXACT_OWNER_APPROVED_ORIGINAL','VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL')
   THEN e.governed_wake_nonce WHEN e.signal_kind IN ('QUALIFIER_DIAGNOSTIC_DEMAND','VERIFIED_DIAGNOSTIC_TEST_PREPARATION') THEN pg_catalog.gen_random_uuid() ELSE (x.runtime_scope->>'nonce')::uuid END AS wake_nonce
 INTO a FROM reality_internal.governed_worker_release_approvals_v1 x
 JOIN reality_internal.final_loop_resume_events_v1 e
  ON e.shift_id=x.shift_id AND e.owner_id=x.owner_id AND
  (e.event_id::text=x.runtime_scope->>'event_id' OR e.release_continuation_claim_id=x.claim_id)
 JOIN reality_internal.final_loop_resume_conditions_v1 c
  ON c.shift_id=e.shift_id AND c.owner_id=e.owner_id AND c.original_work_id=e.original_work_id
  AND c.source_ref=e.source_ref AND c.condition_kind=e.signal_kind
  AND c.subscribed_receipt_sha256=e.previous_receipt_sha256
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.continuity_revision=e.continuity_revision
 WHERE (p_shift_id IS NULL OR e.shift_id=p_shift_id)
  AND x.approved_at IS NOT NULL AND x.expires_at>now_at
  AND ((x.state='APPROVED_ONCE' AND e.event_id::text=x.runtime_scope->>'event_id'
  AND x.runtime_scope @> '{"authority_lane":"ISOLATED_HISTORICAL_CHECKPOINT","runtime_database_project_ref":"txqgqqievsttobujcsli","execution_wake_claimed":false}'::jsonb

  AND e.previous_receipt_sha256=x.approval_receipt_sha256
  AND e.source_receipt_sha256=x.runtime_scope->>'investigation_receipt_sha256'
  AND e.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND e.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY')
  OR (x.state='CLAIMED_ONCE' AND e.release_continuation_claim_id=x.claim_id
   AND x.runtime_scope @> '{"authority_lane":"ISOLATED_HISTORICAL_CHECKPOINT","runtime_database_project_ref":"txqgqqievsttobujcsli","execution_wake_claimed":true,"source_check_only":true}'::jsonb
   AND NOT (x.runtime_scope ? 'source_check_scope')
   AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.signal_next_action='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'
   AND c.next_qualified_action=e.signal_next_action
   AND e.previous_receipt_sha256=x.runtime_scope->'independent_review_receipt'->>'independent_review_receipt_sha256'
   AND e.source_receipt_sha256=x.runtime_scope->>'qualifier_receipt_sha256'
   AND x.runtime_scope->'isolated_review_lease_closure' @> pg_catalog.jsonb_build_object(
    'lease_id',x.runtime_scope->>'lease_id','review_worker_run_id',x.runtime_scope->>'worker_run_id',
    'review_receipt_sha256',e.previous_receipt_sha256)
   AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 prior
    WHERE prior.claim_id::text=x.runtime_scope->>'lease_id' AND prior.released_at IS NOT NULL))
  OR (x.state='CLAIMED_ONCE' AND e.release_continuation_claim_id=x.claim_id
   AND e.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
   AND e.signal_next_action='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'
   AND c.next_qualified_action=e.signal_next_action AND c.state='SUSPENDED'
   AND pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_delivery_enabled',true)='true'
   AND x.provider_alias_observed_deployment_id=
       pg_catalog.current_setting('reality.runtime.isolated_diagnostic_test_deployment_id',true)
   AND coalesce(x.runtime_scope->>'plan_fingerprint','')~'^sha256:[a-f0-9]{64}$'
   AND coalesce(reality_internal.read_diagnostic_test_release_scope_v1(x.claim_id)
    @> pg_catalog.jsonb_build_object(
     'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
     'source_ref',e.source_ref,'review_receipt_sha256',e.source_receipt_sha256,
     'investigation_receipt_sha256',e.previous_receipt_sha256,
     'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
     'authority_basis','OWNER_EXACT_START_JOB_SCOPE','execution_authorized',false),false)
   AND EXISTS (SELECT 1 FROM reality_internal.governed_employee_completion_warrants_v1 w
    WHERE w.owner_id=e.owner_id AND w.shift_id=e.shift_id AND w.state='ACTIVE'
     AND w.plan_fingerprint=x.runtime_scope->>'plan_fingerprint'))
  OR (x.state='CLAIMED_ONCE' AND e.release_continuation_claim_id=x.claim_id
   AND x.capability_key=e.signal_next_action
   AND e.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION'
   AND e.signal_next_action IN ('INSTALL_EXACT_OWNER_APPROVED_ORIGINAL','VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL')
   AND c.next_qualified_action=e.signal_next_action AND c.unresolved_proof_gates='[]'::jsonb
   AND e.governed_wake_nonce IS NOT NULL
   AND e.previous_receipt_sha256=x.approval_receipt_sha256
   AND x.provider_alias_observed_at>=x.claimed_at
   AND x.provider_alias_observed_deployment_id=x.runtime_scope->>'target_deployment_id'
   AND x.runtime_scope @> pg_catalog.jsonb_build_object(
     'authority_lane','ISOLATED_EXACT_ORIGINAL_DELIVERY','target_environment','ISOLATED_PREVIEW',
     'runtime_database_project_ref','txqgqqievsttobujcsli','exact_original_delivery_stage',CASE WHEN e.signal_next_action='INSTALL_EXACT_OWNER_APPROVED_ORIGINAL' THEN 'INSTALL' ELSE 'SETTLE' END,
     'delivery_evidence_sha256',e.source_receipt_sha256,'owner_id',e.owner_id,'shift_id',e.shift_id,
     'child_execution_enabled',false,'parent_delivery_enabled',false,'production_changed',false)
   AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
    WHERE newer.scheduled_alias=x.scheduled_alias AND newer.claim_id<>x.claim_id
     AND newer.provider_alias_observed_at>=x.provider_alias_observed_at
    AND NOT coalesce(
     x.runtime_scope->>'authority_lane'='ISOLATED_EXACT_ORIGINAL_DELIVERY'
     AND newer.runtime_scope->>'authority_lane'='ISOLATED_EXACT_ORIGINAL_DELIVERY'
     AND x.runtime_scope->>'runtime_database_project_ref'='txqgqqievsttobujcsli'
     AND newer.runtime_scope->>'runtime_database_project_ref'='txqgqqievsttobujcsli'
     AND newer.release_sha=x.release_sha
     AND newer.provider_alias_observed_deployment_id=x.provider_alias_observed_deployment_id
     AND newer.provider_alias_observed_deployment_id=newer.runtime_scope->>'target_deployment_id'
     AND newer.provider_alias_observed_at>=newer.claimed_at
     AND newer.provider_release_proof_sha256=x.provider_release_proof_sha256
     AND newer.independent_isolation_proof_sha256=x.independent_isolation_proof_sha256
     AND x.provider_release_proof_sha256~'^sha256:[a-f0-9]{64}$'
     AND x.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$',
    false))
   AND EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 sh
     JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.owner_id=sh.owner_id AND w.shift_id=sh.shift_id
      AND w.plan_fingerprint=sh.plan_fingerprint
     WHERE sh.owner_id=e.owner_id AND sh.shift_id=e.shift_id AND sh.plan_fingerprint=x.runtime_scope->>'plan_fingerprint'
      AND w.state='ACTIVE' AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL
      AND sh.planned_start_at<=now_at AND sh.planned_end_at>now_at)))
  AND x.release_sha=pinned_sha AND target='https://'||x.scheduled_alias||'/api/reality/governed-employee-shift-worker'
  AND e.original_work_id=x.runtime_scope->>'original_work_id'
  AND e.source_ref=x.runtime_scope->>'source_ref'
  AND e.continuity_head_sha256=x.runtime_scope->>'continuity_head_sha256'
  AND e.continuity_revision::text=x.runtime_scope->>'continuity_revision'

  AND e.state='SHADOW_PENDING' AND e.governed_wake_requested_at IS NOT NULL
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
   WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL AND l.lease_expires_at>now_at)
  AND e.governed_wake_request_id IS NULL AND e.governed_wake_worker_run_id IS NULL
 ORDER BY e.created_at LIMIT 1 FOR UPDATE OF e,x SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL;END IF;
 req:=net.http_post(url:=target,body:='{}'::jsonb,headers:=pg_catalog.jsonb_build_object(
  'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,'Content-Type','application/json',
  'x-reality-governed-owner-id',a.owner_id,'x-reality-governed-shift-id',a.shift_id,
  'x-reality-governed-plan-fingerprint',a.runtime_scope->>'plan_fingerprint',
  'x-reality-governed-event-id',a.event_id,'x-reality-governed-wake-nonce',a.wake_nonce,
  'x-reality-governed-source-check',CASE WHEN a.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' THEN '1' ELSE '0' END,
  'x-reality-governed-wake-kind',CASE WHEN a.signal_next_action IN ('INSTALL_EXACT_OWNER_APPROVED_ORIGINAL','VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL') THEN 'RESUME' ELSE 'DIAGNOSTIC' END,
  'x-reality-governed-release-sha',a.release_sha,
  'x-reality-isolate-delivery-stage',CASE WHEN a.signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION'
    THEN 'DIAGNOSTIC_TEST_PREPARATION' WHEN a.signal_next_action='VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'
    THEN 'SETTLE' WHEN a.signal_next_action='INSTALL_EXACT_OWNER_APPROVED_ORIGINAL' THEN 'INSTALL' ELSE 'NONE' END),
  timeout_milliseconds:=45000);
 IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'ISOLATED_CHECKPOINT_WAKE_TRANSPORT_NOT_QUEUED';END IF;
 UPDATE reality_internal.final_loop_resume_events_v1
 SET governed_wake_request_id=req,governed_wake_queued_at=now_at,
  governed_wake_nonce=a.wake_nonce WHERE event_id=a.event_id;
 RETURN req;
END $fn$;

