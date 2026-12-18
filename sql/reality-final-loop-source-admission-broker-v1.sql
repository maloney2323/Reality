-- Candidate replaces existing canonical broker functions on the reserved-provider lineage.
-- Requires the admission columns, source scope, canonical release scope and internal claim helper.
-- No new scheduler, worker, external write authority, or original-bound behavior removed.
BEGIN;
CREATE OR REPLACE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid DEFAULT NULL::uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w record; l record; e record; target text; token text; bypass text;
        req bigint; now_at timestamptz:=pg_catalog.clock_timestamp(); is_start boolean;
        approved_sha text; nonce uuid; wake_event_id uuid; release_claim uuid; review_release boolean:=false; admission_release boolean:=false; admission record; diagnostic_release boolean:=false; diagnostic record; diagnostic_event uuid; activation_request uuid; activation_result jsonb;
BEGIN
 -- Both existing release activation and Final Loop notifications coordinate
 -- on the same stable worker alias. An unavailable fence is not permission.
 IF NOT pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended(
  'reality:qualified-activation:reality-signed-worker-maloney2323-5310s-projects.vercel.app',0)) THEN RETURN NULL;END IF;
 -- Reuse the existing Vault credentials; never expose or copy their values.
 -- Transport is deliberately inert until an independently qualified canonical
 -- release is activated, its completed signed worker receipt is observed, and
 -- the exact release is pinned in the canonical transport configuration.
 SELECT max(decrypted_secret) FILTER (WHERE name='reality_final_loop_canonical_worker_url_v1'),
        max(decrypted_secret) FILTER (WHERE name='reality_riley_preview_worker_token_20261107'),
        max(decrypted_secret) FILTER (WHERE name='reality_riley_preview_vercel_bypass_20261107'),
        max(decrypted_secret) FILTER (WHERE name='reality_final_loop_canonical_worker_release_sha_v1')
 INTO target,token,bypass,approved_sha FROM vault.decrypted_secrets
 WHERE name IN ('reality_final_loop_canonical_worker_url_v1','reality_riley_preview_worker_token_20261107',
 'reality_riley_preview_vercel_bypass_20261107','reality_final_loop_canonical_worker_release_sha_v1');
 IF token IS NULL OR token !~ '^[a-f0-9]{64}$'
 OR bypass IS NULL OR length(bypass)<10 THEN RETURN NULL; END IF;
 -- Never preempt the actual running worker. The release trigger drains a new
 -- event after its lease is released, not after an arbitrary cooldown.
 BEGIN
  SELECT * INTO l FROM reality_internal.governed_preview_shift_worker_leases_v1
  WHERE worker_key='preview-governed-employee-shift-worker' FOR UPDATE NOWAIT;
  IF FOUND AND l.lease_expires_at>pg_catalog.clock_timestamp() THEN RETURN NULL;END IF;
 EXCEPTION WHEN lock_not_available THEN RETURN NULL;
 END;
 now_at:=pg_catalog.clock_timestamp();
 -- A release switch already queued or uncertain owns the transport boundary.
 -- Never wake the prior alias until its independent provider readback exists.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
   AND a.provider_alias_observed_at IS NULL
   AND pg_catalog.to_jsonb(a)->'activation_dispatch'->>'state' IN
     ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY')) THEN RETURN NULL;END IF;
 -- A released worker can unblock an already-qualified activation. Reuse the
 -- exact packet and its existing independent grant check; no browser, replay,
 -- new trigger, or authority is introduced. Ambiguous packets are not chosen.
 IF pg_catalog.to_regprocedure('reality_internal.notify_qualified_benchmark_activation_v1(uuid)') IS NOT NULL THEN
  SELECT (pg_catalog.array_agg(a.request_id))[1] INTO activation_request
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
    AND (p_shift_id IS NULL OR a.shift_id=p_shift_id) AND a.state='PREPARED'
    AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND a.expires_at>now_at
    AND a.claim_id IS NULL AND a.approval_receipt_sha256 IS NULL
    AND pg_catalog.to_jsonb(a)->>'activation_dispatch' IS NULL
   HAVING count(*)=1;
  IF activation_request IS NOT NULL THEN
   activation_result:=reality_internal.notify_qualified_benchmark_activation_v1(activation_request);
   IF activation_result->>'state' IN ('CLAIMED_FOR_QUEUE','QUEUED','QUEUE_OUTCOME_UNVERIFIED_NO_REPLAY',
      'EARLIER_ACTIVATION_DELIVERY_RECONCILIATION_REQUIRED','ACTIVATION_TRANSPORT_ALREADY_CLAIMED') THEN RETURN NULL;END IF;
  END IF;
 END IF;
 -- Select only the independently observed current alias binding. The same
 -- broker and worker lease are used before or after an original exists.
 -- A diagnostic release has a separate evidence-only event, using the same
 -- single-flight broker, alias, nonce, transport and existing incident.
 SELECT a.* INTO diagnostic FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND a.runtime_scope->>'diagnostic_only'='true'
 AND a.state='CLAIMED_ONCE'
 AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.provider_alias_observed_at>=a.claimed_at
 AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  diagnostic_release:=true;
  IF p_shift_id IS NOT NULL AND p_shift_id<>diagnostic.shift_id THEN RETURN NULL;END IF;
  SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
   WHERE x.owner_id=diagnostic.owner_id AND x.shift_id=diagnostic.shift_id
   AND x.plan_fingerprint=diagnostic.runtime_scope->>'plan_fingerprint'
   AND x.state='ACTIVE' AND x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'
   FOR UPDATE OF x SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  release_claim:=diagnostic.claim_id;
  diagnostic_event:=reality_internal.stage_qualifier_diagnostic_event_v1(release_claim);
  IF diagnostic_event IS NULL THEN RETURN NULL;END IF;
  SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
   WHERE ev.event_id=diagnostic_event AND ev.owner_id=w.owner_id AND ev.shift_id=w.shift_id
   AND ev.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND'
   AND ev.release_continuation_claim_id=release_claim AND ev.state='SHADOW_PENDING'
   AND ev.governed_wake_request_id IS NULL AND ev.governed_wake_worker_run_id IS NULL
   FOR UPDATE OF ev SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  target:='https://'||diagnostic.scheduled_alias||'/api/reality/governed-employee-shift-worker';
  approved_sha:=diagnostic.release_sha;
  is_start:=false;
 ELSE
 SELECT a.* INTO admission FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL' AND a.state='CLAIMED_ONCE'
 AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.provider_alias_observed_at>=a.claimed_at
 AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  admission_release:=true;
  IF p_shift_id IS NOT NULL AND p_shift_id<>admission.shift_id THEN RETURN NULL;END IF;
  IF admission.source_admission_network_request_id IS NOT NULL OR
   NOT coalesce(reality_internal.source_admission_release_authority_current_v1(admission.claim_id),false) THEN RETURN NULL;END IF;
  IF NOT coalesce(reality_internal.source_admission_scope_current_v1(admission.owner_id,admission.shift_id,admission.runtime_scope),false)
  OR admission.runtime_scope->>'runtime_database_project_ref' IS DISTINCT FROM 'hvkfreoagbrphwghjajw'
  OR admission.runtime_scope->>'child_execution_enabled' IS DISTINCT FROM 'false'
  OR admission.runtime_scope->>'parent_delivery_enabled' IS DISTINCT FROM 'false'
  THEN RETURN NULL;END IF;
  SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
  WHERE x.owner_id=admission.owner_id AND x.shift_id=admission.shift_id
  AND x.plan_fingerprint=admission.runtime_scope->>'plan_fingerprint'
  AND x.state='ACTIVE' AND (x.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' OR
   (x.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS' AND (admission.runtime_scope->>'additional_source_authority'='EXACT_SOURCE_ADMISSION_ONLY' AND admission.runtime_scope->>'additional_source_authority_minutes'='480')))
  FOR UPDATE OF x SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  release_claim:=admission.claim_id;
  SELECT a.* INTO admission FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.claim_id=release_claim AND a.source_admission_network_request_id IS NULL
  FOR UPDATE OF a SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
  IF NOT coalesce(reality_internal.source_admission_scope_current_v1(admission.owner_id,admission.shift_id,admission.runtime_scope),false)
   OR NOT coalesce(reality_internal.source_admission_release_authority_current_v1(admission.claim_id),false) THEN RETURN NULL;END IF;
  target:='https://'||admission.scheduled_alias||'/api/reality/governed-employee-shift-worker';
  approved_sha:=admission.release_sha;
  is_start:=false;
 ELSE
 IF (SELECT count(*) FROM reality_internal.governed_employee_shifts_v1 s
     JOIN reality_internal.governed_employee_completion_warrants_v1 x
       ON x.shift_id=s.shift_id AND x.owner_id=s.owner_id AND x.plan_fingerprint=s.plan_fingerprint
     WHERE s.closed_at IS NULL AND s.authorized_at IS NOT NULL
       AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
       AND s.planned_start_at<=now_at AND s.planned_end_at>now_at
       AND (s.planned_end_at='infinity'::timestamptz OR (x.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' AND EXISTS(
        SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
        WHERE a.owner_id=s.owner_id AND a.shift_id=s.shift_id AND a.state='CLAIMED_ONCE'
         AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
         AND a.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
         AND a.provider_alias_observed_at>=a.claimed_at
         AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
         AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
          WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
       AND x.state='ACTIVE')<>1 THEN RETURN NULL; END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE (p_shift_id IS NULL OR x.shift_id=p_shift_id)
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
  AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=now_at AND s.planned_end_at>now_at
  AND (s.planned_end_at='infinity'::timestamptz OR (x.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' AND EXISTS(
   SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=s.owner_id AND a.shift_id=s.shift_id AND a.state='CLAIMED_ONCE'
    AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    AND a.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
    AND a.provider_alias_observed_at>=a.claimed_at
    AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
  AND x.state='ACTIVE' AND x.mode IN ('UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS',
   'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')
  AND x.plan_fingerprint ~ '^sha256:[a-f0-9]{64}$'
 FOR UPDATE OF x SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- A verified one-use review release supplies its own pinned alias/commit.
 -- The provider GET readback is recorded only by the trusted release
 -- controller after delivery. The receiver still must attest before work.
 SELECT a.claim_id,a.release_sha INTO release_claim,approved_sha
 FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=w.owner_id AND a.shift_id=w.shift_id
 AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND a.state='CLAIMED_ONCE' AND a.claim_id IS NOT NULL
 AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.provider_alias_observed_at>=a.claimed_at
 AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
 AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false'
 AND a.runtime_scope->>'parent_delivery_enabled'='false'
 AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  review_release:=true;
  target:='https://'||'reality-signed-worker-maloney2323-5310s-projects.vercel.app'||'/api/reality/governed-employee-shift-worker';
 ELSE
 -- A finite business warrant cannot fall through to the generic legacy wake.
 IF EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 sh
  WHERE sh.shift_id=w.shift_id AND sh.planned_end_at<>'infinity'::timestamptz) THEN RETURN NULL;END IF;
 -- Legacy releases still require their existing Vault pin and completed witness.
 SELECT max(decrypted_secret) FILTER(WHERE name='reality_final_loop_canonical_worker_url_v1'),
        max(decrypted_secret) FILTER(WHERE name='reality_final_loop_canonical_worker_release_sha_v1')
 INTO target,approved_sha FROM vault.decrypted_secrets
 WHERE name IN('reality_final_loop_canonical_worker_url_v1','reality_final_loop_canonical_worker_release_sha_v1');
 IF target IS DISTINCT FROM 'https://reality-signed-worker-maloney2323-5310s-projects.vercel.app/api/reality/governed-employee-shift-worker'
 OR approved_sha IS NULL OR approved_sha !~ '^[a-f0-9]{40}$' THEN RETURN NULL; END IF;
 SELECT a.claim_id INTO release_claim FROM reality_internal.governed_worker_release_approvals_v1 a
 WHERE a.owner_id=w.owner_id AND a.shift_id=w.shift_id AND a.release_sha=approved_sha
 AND a.state='CLAIMED_ONCE' AND a.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 AND EXISTS(SELECT 1 FROM reality_internal.governed_signed_worker_release_wakes_v1 v
   JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=v.worker_run_id
   WHERE v.release_claim_id=a.claim_id AND v.owner_id=w.owner_id AND v.shift_id=w.shift_id
   AND v.running_release_sha=a.release_sha AND v.running_release_ref=a.release_ref
   AND a.capability_key=ANY(v.registered_capabilities) AND run.status='COMPLETED'
   AND run.worker_stage='WORKER_RESPONSE_PUBLICATION' AND run.finished_at IS NOT NULL)
 ORDER BY a.claimed_at DESC LIMIT 1;
 IF NOT FOUND THEN RETURN NULL;END IF;
 END IF;
 is_start:=NOT review_release AND w.governed_start_requested_at IS NOT NULL AND w.governed_start_request_id IS NULL
  AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shift_worker_pulses_v1 p
   WHERE p.shift_id=w.shift_id AND p.owner_id=w.owner_id
    AND p.last_worker_seen_at>=w.governed_start_requested_at);
 IF NOT is_start THEN
  IF review_release AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS' THEN
   PERFORM reality_internal.stage_final_loop_reserved_provider_investigation_v1(release_claim);
  END IF;
  -- Reuse the existing event inbox; one new current source receipt is a hint.
  -- The receiver MUST run the shared Continuity guard and governed policy again.
  SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
  JOIN reality_internal.final_loop_resume_conditions_v1 c
   ON c.owner_id=ev.owner_id AND c.shift_id=ev.shift_id AND c.original_work_id=ev.original_work_id
    AND c.source_ref=ev.source_ref AND c.condition_kind=ev.signal_kind
    AND c.continuity_revision=ev.continuity_revision
    AND c.continuity_head_sha256=ev.continuity_head_sha256
    AND c.subscribed_receipt_sha256=ev.previous_receipt_sha256
  WHERE ev.shift_id=w.shift_id AND ev.owner_id=w.owner_id AND ev.state='SHADOW_PENDING'
   AND ev.governed_wake_requested_at IS NOT NULL AND ev.governed_wake_request_id IS NULL
   AND (ev.release_continuation_claim_id IS NULL OR (review_release AND ev.release_continuation_claim_id=release_claim))
   AND ev.source_receipt_sha256<>ev.previous_receipt_sha256
   AND (NOT review_release OR (
    ((ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM')
     OR (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim)
     OR (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND ev.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
      AND ev.release_continuation_claim_id=release_claim))
    AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
     WHERE a.claim_id=release_claim AND a.runtime_scope->>'original_work_id'=ev.original_work_id
     AND a.runtime_scope->>'source_ref'=ev.source_ref)))
   -- A distinct current qualifier receipt at a terminal boundary can request
   -- evidence-only investigation. The worker MUST preserve the hard budget;
   -- the existing verifier route cannot dispatch old CI for this action.
   AND ((ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND review_release
     AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY' AND ev.release_continuation_claim_id=release_claim) OR
    ev.signal_kind='INDEPENDENT_FROZEN_CI_RECEIPT' OR
    (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND review_release
     AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND review_release
     AND ev.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim) OR
    (ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.signal_next_action IN
     ('VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC',
      'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY',
      'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM')))
   AND ev.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    ev.shift_id::text||'|'||ev.original_work_id||'|'||ev.continuity_head_sha256||'|'||
    ev.continuity_revision::text||'|'||ev.previous_receipt_sha256||'|'||ev.source_receipt_sha256,'UTF8')),'hex')
   AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) item
    WHERE item->>'source_ref'=ev.source_ref)
   -- The settled receipt return is not new review or maintenance authority.
   -- Its exact current proof, not the mutable maintenance qualifier, gates
   -- this one signed delivery. All other routes retain their old predicates.
   AND ((ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND review_release
     AND ev.parent_continuation_stage IS NULL AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
     AND reality_internal.read_final_loop_reserved_provider_investigation_v1(ev.owner_id,ev.shift_id,ev.original_work_id,
       ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision) @>
       pg_catalog.jsonb_build_object('receipt_sha256',ev.source_receipt_sha256,'qualifier_receipt_sha256',ev.previous_receipt_sha256,
        'execution_authorized',false,'new_attempt_authorized',false,'replay_authorized',false))
    OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.parent_continuation_stage IS NULL AND ev.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
     AND ev.release_continuation_claim_id=release_claim AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
     AND ev.source_ref LIKE 'connector:%'
     AND reality_internal.read_final_loop_verified_provider_investigation_v1(ev.owner_id,ev.shift_id,ev.original_work_id,
       ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision) @>
       pg_catalog.jsonb_build_object('investigation_receipt_sha256',ev.source_receipt_sha256,'reservation_receipt_sha256',ev.previous_receipt_sha256,
        'execution_authorized',false,'new_attempt_authorized',false,'replay_authorized',false))
    OR (ev.parent_continuation_stage IN ('INTEGRATE_PREPARE','PUBLISH','VERIFY','RETURN') AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND reality_internal.read_final_loop_parent_continuation_v1(release_claim) @>
       pg_catalog.jsonb_build_object('stage',ev.parent_continuation_stage,'shift_id',ev.shift_id,'owner_id',ev.owner_id,
        'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
        'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision,
        'prior_receipt_sha256',ev.previous_receipt_sha256,'qualifier_receipt_sha256',ev.source_receipt_sha256,
        'new_authority_granted',false,'production_changed',false))
    OR (ev.parent_continuation_stage IS NULL AND ((ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND EXISTS(
     SELECT 1 FROM reality_internal.owner_continuity_qualification_routes_v1 q
     WHERE q.owner_id=ev.owner_id AND q.source_ref=ev.source_ref
      AND q.reconciliation_receipt_sha256=ev.source_receipt_sha256
      AND q.reconciliation_snapshot->>'shift_id'=ev.shift_id::text
      AND q.reconciliation_snapshot->>'original_candidate_work_id'=ev.original_work_id
      AND q.reconciliation_next_action=ev.signal_next_action
      AND (
       (ev.signal_next_action='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'
        AND NOT coalesce(q.reconciliation_snapshot->'unsatisfied_gates' ? 'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED',false))
       OR (ev.signal_next_action='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'
        AND q.reconciliation_snapshot->>'recovery_terminal_boundary'='true'
        AND q.reconciliation_snapshot->'unsatisfied_gates' ? 'TERMINAL_BUILDER_DISTINCT_EVIDENCE_AND_BUDGET_REQUIRED'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'original_work_id'=ev.original_work_id
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'remaining_attempts'='0'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'replay_permitted'='false'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'new_attempt_authorized'='false'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'last_attempt_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
        AND q.reconciliation_snapshot->'recovery_terminal_history'->>'last_decision_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$')
       -- A different, independently accepted review effect may qualify
       -- even when its maintenance strategy is terminal. Do not transport
       -- it through an unqualified maintenance/packet-only release.
       OR (ev.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
        AND q.reconciliation_snapshot->>'review_scope_qualified'='true'
        AND q.reconciliation_snapshot->>'review_authority_scope'='EXACT_ACCEPTED_READ_ONLY_REVIEW'
        AND q.reconciliation_snapshot->>'exact_goal_event_verified'='true'
        AND q.reconciliation_snapshot->>'exact_acceptance_approval_verified'='true'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'effect_type'='READ_ONLY_INTERNAL_PR_REVIEW'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'owner_id'=ev.owner_id::text
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'shift_id'=ev.shift_id::text
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'parent_original_work_id'=ev.original_work_id
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'source_ref'=ev.source_ref
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'plan_fingerprint'=w.plan_fingerprint
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'execution_authorized'='false'
        AND q.reconciliation_snapshot->'accepted_review_scope'->>'owner_approval_receipt_sha256' ~ '^sha256:[a-f0-9]{64}$'
        AND pg_catalog.to_regprocedure('public.reality_claim_final_loop_child_review_v1(uuid,uuid,jsonb)') IS NOT NULL
        AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
         WHERE a.claim_id=release_claim AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id
          AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
          AND a.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
          AND a.runtime_scope->>'original_work_id'=ev.original_work_id
          AND a.runtime_scope->>'source_ref'=ev.source_ref
          AND a.runtime_scope->>'plan_fingerprint'=w.plan_fingerprint
          AND a.runtime_scope->>'independent_qualification_branch_verified'='true'
          AND a.runtime_scope->>'independent_gateway_ci_verified'='true'
          AND a.runtime_scope->>'exact_runtime_database_contract_verified'='true'
          AND a.provider_alias_observed_at>=a.claimed_at
          AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
          AND a.runtime_scope->>'child_execution_enabled'='false'
          AND a.runtime_scope->>'parent_delivery_enabled'='false'
          AND a.runtime_scope->>'production_changed'='false'
          AND a.independent_isolation_proof_sha256 ~ '^sha256:[a-f0-9]{64}$')))
      AND q.reconciliation_receipt_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(
        pg_catalog.convert_to(q.reconciliation_snapshot::text,'UTF8')),'hex')
    )) OR (ev.signal_kind='INDEPENDENT_FROZEN_CI_RECEIPT' AND EXISTS(
     SELECT 1 FROM reality_internal.owner_maintenance_independent_case_ci_v1 ci
     WHERE ci.owner_id=ev.owner_id AND ci.shift_id=ev.shift_id AND ci.source_ref=ev.source_ref
      AND ci.case_specific_ci_receipt_sha256=ev.source_receipt_sha256
      AND ci.source_epoch_frozen_red_verified AND ci.code_correction_green_verified
      AND NOT ci.original_customer_job_completed AND NOT ci.artifact_installation_authorized
      AND NOT ci.production_changed))
    OR (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_suspension_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
        AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))
        AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256))
    OR (ev.signal_kind='VERIFIED_INVESTIGATION_REVIEW' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_investigation_v1(
       ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'investigation_receipt_sha256')
     AND ev.previous_receipt_sha256=(reality_internal.read_final_loop_verified_investigation_v1(
       ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'suspension_receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
      WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
       AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))))
    OR (ev.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND ev.source_receipt_sha256=(reality_internal.read_final_loop_verified_terminal_review_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'review_receipt_sha256')
     AND ev.previous_receipt_sha256=(reality_internal.read_final_loop_verified_terminal_review_v1(
      ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision)->>'investigation_receipt_sha256')
     AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.claim_id=release_claim AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
        AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))))
   )))
  ORDER BY ev.created_at,ev.event_id LIMIT 1 FOR UPDATE OF ev SKIP LOCKED;
  IF NOT FOUND THEN RETURN NULL;END IF;
 END IF;
 END IF; -- end legacy original-bound selection
 END IF; -- end diagnostic vs existing release selection
 -- A new authorized start or current evidence can clear only the idle cooldown.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET next_wake_at=now_at WHERE worker_key='preview-governed-employee-shift-worker'
  AND lease_expires_at<=now_at;
 nonce:=pg_catalog.gen_random_uuid();
 -- A pre-original event has no legacy resume row. PL/pgSQL must not
 -- resolve fields of an unassigned record in a CASE expression.
 IF admission_release THEN
  wake_event_id:=(admission.runtime_scope->>'source_plan_id')::uuid;
 ELSIF is_start THEN
  wake_event_id:=w.shift_id;
 ELSE
  wake_event_id:=e.event_id;
 END IF;
 req:=net.http_post(url:=target,body:='{}'::jsonb,headers:=pg_catalog.jsonb_build_object(
  'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,
  'Content-Type','application/json','x-reality-governed-owner-id',w.owner_id::text,
  'x-reality-governed-shift-id',w.shift_id::text,'x-reality-governed-plan-fingerprint',w.plan_fingerprint,
  'x-reality-governed-event-id',wake_event_id::text,'x-reality-governed-wake-nonce',nonce::text,
  'x-reality-governed-wake-kind',CASE WHEN diagnostic_release THEN 'DIAGNOSTIC' WHEN admission_release THEN 'SOURCE_ADMISSION' WHEN is_start THEN 'START' ELSE 'RESUME' END,
  'x-reality-governed-release-sha',approved_sha),
  timeout_milliseconds:=45000);
 IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'GOVERNED_WAKE_TRANSPORT_UNVERIFIED';END IF;
 IF admission_release THEN
  UPDATE reality_internal.governed_worker_release_approvals_v1
  SET source_admission_event_id=wake_event_id,source_admission_nonce=nonce,
   source_admission_network_request_id=req,source_admission_queued_at=now_at
  WHERE claim_id=admission.claim_id AND source_admission_network_request_id IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SOURCE_ADMISSION_QUEUE_RACE_NO_REPLAY';END IF;
 ELSIF is_start THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_request_id=req,governed_start_queued_at=now_at,governed_start_nonce=nonce WHERE shift_id=w.shift_id;
 ELSE
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_request_id=req,governed_wake_queued_at=now_at,governed_wake_nonce=nonce WHERE event_id=e.event_id;
 END IF;
 RETURN req;
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_claim_canonical_governed_wake_v1(p_owner_id uuid, p_shift_id uuid, p_plan_fingerprint text, p_event_id uuid, p_nonce uuid, p_kind text, p_release_sha text, p_worker_run_id uuid, p_lease_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE n int:=0; claimed_event reality_internal.final_loop_resume_events_v1%ROWTYPE; investigation_only boolean:=false; reserved_provider_investigation boolean:=false; independent_review_only boolean:=false; terminal_technical_evidence_only boolean:=false; ledger_return_only boolean:=false; evidence jsonb; ledger_condition jsonb; ledger_context jsonb:='{}'::jsonb;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CANONICAL_WAKE_SERVICE_ONLY';END IF;
 IF p_kind='SOURCE_ADMISSION' THEN
  RETURN reality_internal.claim_exact_source_admission_event_v1(p_owner_id,p_shift_id,p_plan_fingerprint,p_event_id,p_nonce,p_release_sha,p_worker_run_id,p_lease_id);
 END IF;
 IF p_nonce IS NULL OR p_event_id IS NULL OR p_kind IS NULL OR p_kind NOT IN('START','RESUME','RESUME_WITH_LEDGER_RETURN','DIAGNOSTIC')
 OR coalesce(p_release_sha,'') !~ '^[a-f0-9]{40}$'
 OR coalesce(p_plan_fingerprint,'') !~ '^sha256:[a-f0-9]{64}$'
 OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_employee_completion_warrants_v1 w
 ON w.owner_id=s.owner_id AND w.shift_id=s.shift_id AND w.plan_fingerprint=s.plan_fingerprint
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.owner_id=s.owner_id AND a.shift_id=s.shift_id
 WHERE s.owner_id=p_owner_id AND s.shift_id=p_shift_id AND s.plan_fingerprint=p_plan_fingerprint
 AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL AND s.planned_start_at<=pg_catalog.clock_timestamp()
 AND s.planned_end_at>pg_catalog.clock_timestamp() AND w.state='ACTIVE'
 AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.status='STARTED' AND r.finished_at IS NULL
 AND r.started_at>=l.claimed_at AND r.started_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 AND a.state='CLAIMED_ONCE' AND a.release_sha=p_release_sha
 AND a.capability_key<>'ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'
 AND ((p_kind='DIAGNOSTIC' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
       AND a.runtime_scope->>'diagnostic_only'='true' AND w.mode='UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS')
      OR (p_kind<>'DIAGNOSTIC' AND a.runtime_scope->>'diagnostic_only' IS DISTINCT FROM 'true'))
 AND (s.planned_end_at='infinity'::timestamptz OR (w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
  AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' AND p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN')))
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
 AND a.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND a.runtime_scope->>'child_execution_enabled'='false'
 AND a.runtime_scope->>'parent_delivery_enabled'='false')
 THEN RETURN pg_catalog.jsonb_build_object('status','CANONICAL_GOVERNED_WAKE_SCOPE_UNVERIFIED','execution_authorized',false);END IF;
 IF p_kind='START' AND p_event_id=p_shift_id THEN
 UPDATE reality_internal.governed_employee_completion_warrants_v1 w
 SET governed_start_worker_run_id=p_worker_run_id
 WHERE w.owner_id=p_owner_id AND w.shift_id=p_shift_id AND w.plan_fingerprint=p_plan_fingerprint
 AND w.state='ACTIVE' AND w.governed_start_nonce=p_nonce AND w.governed_start_request_id IS NOT NULL
 AND w.governed_start_worker_run_id IS NULL AND w.governed_start_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes';
 GET DIAGNOSTICS n=ROW_COUNT;
 ELSIF p_kind='DIAGNOSTIC' THEN
  SELECT e.* INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e
   JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=e.release_continuation_claim_id
    AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=p_release_sha
   WHERE e.owner_id=p_owner_id AND e.shift_id=p_shift_id AND e.event_id=p_event_id
    AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.signal_next_action='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'
    AND e.state='SHADOW_PENDING' AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
    AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
    AND e.parent_continuation_stage IS NULL AND e.ledger_return_condition_sha256 IS NULL
    AND e.event_causality_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     e.shift_id::text||'|'||e.original_work_id||'|'||e.continuity_head_sha256||'|'||e.continuity_revision::text||'|'||
     e.previous_receipt_sha256||'|'||e.source_receipt_sha256,'UTF8')),'hex')
    AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 k
     WHERE k.owner_id=e.owner_id AND k.shift_id=e.shift_id AND k.original_work_id=e.original_work_id
     AND k.source_ref=e.source_ref AND k.condition_kind=e.signal_kind AND k.continuity_revision=e.continuity_revision
     AND k.continuity_head_sha256=e.continuity_head_sha256 AND k.subscribed_receipt_sha256=e.previous_receipt_sha256
     AND k.next_qualified_action=e.signal_next_action)
   FOR UPDATE OF e;
  IF FOUND THEN
   evidence:=reality_internal.read_qualifier_diagnostic_release_v1(claimed_event.release_continuation_claim_id);
   IF coalesce(evidence @> pg_catalog.jsonb_build_object('owner_id',p_owner_id,'shift_id',p_shift_id,
    'plan_fingerprint',p_plan_fingerprint,'release_sha',p_release_sha,
    'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
    'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision,
    'qualifier_receipt_sha256',claimed_event.previous_receipt_sha256,'diagnostic_evidence_sha256',claimed_event.source_receipt_sha256,
    'diagnostic_only',true,'execution_authorized',false,'replay_authorized',false),false) THEN
    UPDATE reality_internal.final_loop_resume_events_v1 SET governed_wake_worker_run_id=p_worker_run_id
     WHERE event_id=p_event_id AND governed_wake_worker_run_id IS NULL;
    GET DIAGNOSTICS n=ROW_COUNT;
    IF n=1 THEN ledger_context:=pg_catalog.jsonb_build_object('diagnostic_only',true,
     'diagnostic_incident_id',evidence->>'diagnostic_incident_id','diagnostic_evidence_sha256',claimed_event.source_receipt_sha256,
     'owner_id',p_owner_id,'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
     'replay_authorized',false,'installation_authorized',false);END IF;
   END IF;
  END IF;
 ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id
 WHERE e.owner_id=p_owner_id AND e.shift_id=p_shift_id AND e.event_id=p_event_id
 AND e.state='SHADOW_PENDING' AND e.signal_kind<>'QUALIFIER_DIAGNOSTIC_DEMAND' AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
 -- An older worker cannot claim a ledger-only event or fall through to ordinary work.
 AND (e.ledger_return_condition_sha256 IS NULL OR p_kind='RESUME_WITH_LEDGER_RETURN')
 AND (e.release_continuation_claim_id IS NULL OR EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
  WHERE a.claim_id=e.release_continuation_claim_id AND a.release_sha=p_release_sha AND a.state='CLAIMED_ONCE'
  AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.runtime_scope->>'original_work_id'=e.original_work_id
  AND a.runtime_scope->>'source_ref'=e.source_ref AND a.provider_alias_observed_at>=a.claimed_at))
 AND e.governed_wake_worker_run_id IS NULL AND e.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
 AND EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
  WHERE c.owner_id=e.owner_id AND c.shift_id=e.shift_id AND c.original_work_id=e.original_work_id AND c.source_ref=e.source_ref
  AND c.condition_kind=e.signal_kind AND c.continuity_revision=e.continuity_revision
  AND c.continuity_head_sha256=e.continuity_head_sha256 AND c.subscribed_receipt_sha256=e.previous_receipt_sha256);
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n=1 THEN
  SELECT * INTO claimed_event FROM reality_internal.final_loop_resume_events_v1 e
   WHERE e.event_id=p_event_id AND e.governed_wake_worker_run_id=p_worker_run_id;
  IF claimed_event.parent_continuation_stage IS NOT NULL THEN
   evidence:=reality_internal.read_final_loop_parent_continuation_v1(claimed_event.release_continuation_claim_id);
   IF claimed_event.ledger_return_condition_sha256 IS NOT NULL
    OR claimed_event.signal_kind IS DISTINCT FROM 'QUALIFIER_PROOF_CHANGED'
    OR claimed_event.signal_next_action IS DISTINCT FROM 'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR NOT coalesce(evidence @> pg_catalog.jsonb_build_object(
     'stage',claimed_event.parent_continuation_stage,'owner_id',claimed_event.owner_id,'shift_id',claimed_event.shift_id,
     'original_work_id',claimed_event.original_work_id,'source_ref',claimed_event.source_ref,
     'continuity_head_sha256',claimed_event.continuity_head_sha256,'continuity_revision',claimed_event.continuity_revision,
     'prior_receipt_sha256',claimed_event.previous_receipt_sha256,'qualifier_receipt_sha256',claimed_event.source_receipt_sha256,
     'release_claim_id',claimed_event.release_continuation_claim_id,'release_sha',p_release_sha,
     'new_authority_granted',false,'production_changed',false),false)
   THEN RAISE EXCEPTION 'PARENT_CONTINUATION_CLAIM_PROOF_UNVERIFIED';END IF;
  ELSIF claimed_event.ledger_return_condition_sha256 IS NOT NULL THEN
   -- An existing release is never a substitute for event-specific proof.
   -- Re-evaluate the verifier condition after the one-use event is claimed.
   ledger_condition:=reality_internal.read_final_loop_ledger_return_condition_v1(
    claimed_event.shift_id,claimed_event.release_continuation_claim_id,
    claimed_event.event_id,p_worker_run_id);
   IF ledger_condition->>'condition_sha256' IS DISTINCT FROM claimed_event.ledger_return_condition_sha256
   THEN RAISE EXCEPTION 'LEDGER_RETURN_CLAIM_PROOF_UNVERIFIED';END IF;
   ledger_return_only:=true;
   ledger_context:=pg_catalog.jsonb_build_object('original_work_id',claimed_event.original_work_id,
    'source_ref',claimed_event.source_ref,'continuity_head_sha256',claimed_event.continuity_head_sha256,
    'continuity_revision',claimed_event.continuity_revision,'observation_sha256',ledger_condition->>'observation_sha256');
  ELSIF claimed_event.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' THEN
   evidence:=reality_internal.read_final_loop_reserved_provider_investigation_v1(claimed_event.owner_id,claimed_event.shift_id,
    claimed_event.original_work_id,claimed_event.source_ref,claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   IF claimed_event.signal_next_action IS DISTINCT FROM 'INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM evidence->>'receipt_sha256'
    OR claimed_event.previous_receipt_sha256 IS DISTINCT FROM evidence->>'qualifier_receipt_sha256'
    OR evidence->>'execution_authorized' IS DISTINCT FROM 'false'
    OR evidence->>'new_attempt_authorized' IS DISTINCT FROM 'false'
    OR evidence->>'replay_authorized' IS DISTINCT FROM 'false'
    OR evidence->>'publisher_worker_run_id'=p_worker_run_id::text
   THEN RAISE EXCEPTION 'RESERVED_PROVIDER_INVESTIGATION_CLAIM_PROOF_UNVERIFIED';END IF;
   investigation_only:=true;reserved_provider_investigation:=true;
  ELSIF claimed_event.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' THEN
   IF claimed_event.signal_next_action<>'INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM (reality_internal.read_final_loop_verified_suspension_v1(
      claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
      claimed_event.continuity_head_sha256,claimed_event.continuity_revision)->>'receipt_sha256')
   THEN RAISE EXCEPTION 'SUSPENSION_INVESTIGATION_CLAIM_PROOF_UNVERIFIED';END IF;
   investigation_only:=true;
  ELSIF claimed_event.signal_kind='VERIFIED_INVESTIGATION_REVIEW' THEN
   IF claimed_event.source_ref LIKE 'connector:%' THEN
    evidence:=reality_internal.read_final_loop_verified_provider_investigation_v1(
      claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
      claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   ELSE
    evidence:=reality_internal.read_final_loop_verified_investigation_v1(
      claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
      claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   END IF;
   IF claimed_event.signal_next_action<>'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM evidence->>'investigation_receipt_sha256'
    OR claimed_event.previous_receipt_sha256 IS DISTINCT FROM (CASE WHEN claimed_event.source_ref LIKE 'connector:%' THEN evidence->>'reservation_receipt_sha256' ELSE evidence->>'suspension_receipt_sha256' END)
    OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
   THEN RAISE EXCEPTION 'INDEPENDENT_INVESTIGATION_REVIEW_CLAIM_PROOF_UNVERIFIED';END IF;
   independent_review_only:=true;
  ELSIF claimed_event.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE' THEN
   evidence:=reality_internal.read_final_loop_verified_terminal_review_v1(
    claimed_event.owner_id,claimed_event.shift_id,claimed_event.original_work_id,claimed_event.source_ref,
    claimed_event.continuity_head_sha256,claimed_event.continuity_revision);
   IF claimed_event.signal_next_action<>'READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
    OR claimed_event.release_continuation_claim_id IS NULL
    OR claimed_event.source_receipt_sha256 IS DISTINCT FROM evidence->>'review_receipt_sha256'
    OR claimed_event.previous_receipt_sha256 IS DISTINCT FROM evidence->>'investigation_receipt_sha256'
    OR evidence->>'review_worker_run_id'=p_worker_run_id::text
    OR evidence->>'investigation_worker_run_id'=p_worker_run_id::text
   THEN RAISE EXCEPTION 'TERMINAL_TECHNICAL_EVIDENCE_CLAIM_PROOF_UNVERIFIED';END IF;
   terminal_technical_evidence_only:=true;
  END IF;
 END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('status',CASE WHEN n=1 THEN 'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED' ELSE 'CANONICAL_GOVERNED_WAKE_MISSING_STALE_OR_CONSUMED' END,
 'event_id',p_event_id,'worker_run_id',p_worker_run_id,'shift_id',p_shift_id,
 'investigation_only',investigation_only,'reserved_provider_investigation',reserved_provider_investigation,'independent_review_only',independent_review_only,'terminal_technical_evidence_only',terminal_technical_evidence_only,
 'parent_continuation_stage',CASE WHEN n=1 AND p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN claimed_event.parent_continuation_stage ELSE NULL END,
 'ledger_return_only',ledger_return_only,
 'execution_authorized',false,'original_job_completed',false,'production_changed',false)||ledger_context;
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_record_review_release_alias_observation_v1(
 p_owner_id uuid,p_shift_id uuid,p_release_sha text,p_release_ref text,
 p_scheduled_alias text,p_deployment_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE a record; n int;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'REVIEW_RELEASE_OBSERVATION_SERVICE_ONLY';END IF;
 IF p_scheduled_alias IS DISTINCT FROM 'reality-signed-worker-maloney2323-5310s-projects.vercel.app'
 OR coalesce(p_release_sha,'') !~ '^[a-f0-9]{40}$'
 OR coalesce(p_deployment_id,'') !~ '^dpl_[A-Za-z0-9_-]{8,75}$'
 THEN RETURN jsonb_build_object('status','REVIEW_RELEASE_ALIAS_SCOPE_UNVERIFIED');END IF;
 -- Bind the trusted provider readback to the already claimed exact effect
 -- release. The existing alias-observed trigger owns delivery; this RPC
 -- cannot choose a sibling receipt, execute an effect or produce a settlement.
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.release_sha=p_release_sha
 AND r.release_ref=p_release_ref AND r.scheduled_alias=p_scheduled_alias
 AND r.capability_key='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH'
 AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL AND r.claimed_at IS NOT NULL
 AND r.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 AND r.runtime_scope->>'target_deployment_id'=p_deployment_id
 AND r.approval_receipt_sha256<>r.runtime_scope->>'business_effect_approval_receipt_sha256'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=r.scheduled_alias AND newer.claim_id IS DISTINCT FROM r.claim_id
  AND newer.provider_alias_observed_at>=r.claimed_at)
 FOR UPDATE;
 IF FOUND THEN
  IF a.provider_alias_observed_at IS NOT NULL THEN
   RETURN pg_catalog.jsonb_build_object('status','EXACT_BUSINESS_EFFECT_ALIAS_ALREADY_OBSERVED_NO_REPLAY',
    'original_job_completed',false,'execution_authorized',false);END IF;
  IF a.expires_at<=pg_catalog.clock_timestamp()
   OR NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner_id,p_shift_id,p_scheduled_alias,a.runtime_scope),false)
   THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_BUSINESS_EFFECT_ALIAS_SCOPE_UNVERIFIED');END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 r
  SET provider_alias_observed_at=pg_catalog.clock_timestamp(),provider_alias_observed_deployment_id=p_deployment_id
  WHERE r.request_id=a.request_id AND r.claim_id=a.claim_id AND r.provider_alias_observed_at IS NULL;
  GET DIAGNOSTICS n=ROW_COUNT;
  RETURN pg_catalog.jsonb_build_object('status',CASE WHEN n=1 THEN 'EXACT_BUSINESS_EFFECT_ALIAS_OBSERVED'
    ELSE 'EXACT_BUSINESS_EFFECT_ALIAS_SCOPE_UNVERIFIED' END,
   'wake_queued',EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.release_continuation_claim_id=a.claim_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id
    AND e.event_id::text=a.runtime_scope->>'business_effect_event_id'
    AND e.source_receipt_sha256=a.runtime_scope->>'business_effect_approval_receipt_sha256'
    AND e.signal_next_action='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH' AND e.governed_wake_request_id IS NOT NULL),
   'owner_approval_granted',false,'execution_authorized',false,'original_job_completed',false,'production_changed',false);
 END IF;
 -- Observe only the one already-claimed release and recheck the exact scheduled job
 -- against current Continuity, evidence epoch and scope before waking it.
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.release_sha=p_release_sha
 AND r.release_ref=p_release_ref AND r.scheduled_alias=p_scheduled_alias
 AND r.capability_key='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'
 AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL AND r.claimed_at IS NOT NULL
 AND r.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 AND r.runtime_scope->>'target_deployment_id'=p_deployment_id
 AND r.approval_receipt_sha256<>r.runtime_scope->>'scheduled_evidence_qualification_receipt_sha256'
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
  WHERE newer.scheduled_alias=r.scheduled_alias AND newer.claim_id IS DISTINCT FROM r.claim_id
  AND newer.provider_alias_observed_at>=r.claimed_at)
 FOR UPDATE;
 IF FOUND THEN
  IF a.provider_alias_observed_at IS NOT NULL THEN
   RETURN pg_catalog.jsonb_build_object('status','EXACT_SCHEDULED_EVIDENCE_ALIAS_ALREADY_OBSERVED_NO_REPLAY',
    'original_job_completed',false,'execution_authorized',false);END IF;
  IF a.expires_at<=pg_catalog.clock_timestamp()
   OR NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner_id,p_shift_id,p_scheduled_alias,a.runtime_scope),false)
   THEN RETURN pg_catalog.jsonb_build_object('status','EXACT_SCHEDULED_EVIDENCE_ALIAS_SCOPE_UNVERIFIED');END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1 r
  SET provider_alias_observed_at=pg_catalog.clock_timestamp(),provider_alias_observed_deployment_id=p_deployment_id
  WHERE r.request_id=a.request_id AND r.claim_id=a.claim_id AND r.provider_alias_observed_at IS NULL;
  GET DIAGNOSTICS n=ROW_COUNT;
  RETURN pg_catalog.jsonb_build_object('status',CASE WHEN n=1 THEN 'EXACT_SCHEDULED_EVIDENCE_ALIAS_OBSERVED'
    ELSE 'EXACT_SCHEDULED_EVIDENCE_ALIAS_SCOPE_UNVERIFIED' END,
   'wake_queued',EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.release_continuation_claim_id=a.claim_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id
    AND e.event_id::text=a.runtime_scope->>'scheduled_evidence_event_id'
    AND e.source_receipt_sha256=a.runtime_scope->>'scheduled_evidence_qualification_receipt_sha256'
    AND e.signal_next_action='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY' AND e.governed_wake_request_id IS NOT NULL),
   'owner_approval_granted',false,'execution_authorized',false,'original_job_completed',false,'production_changed',false);
 END IF;
 -- Reuse the same independently observed alias boundary for diagnostics.
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.release_sha=p_release_sha
 AND r.release_ref=p_release_ref AND r.scheduled_alias=p_scheduled_alias
 AND r.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND r.runtime_scope->>'diagnostic_only'='true'
 AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL AND r.approval_receipt_sha256 IS NOT NULL
 AND r.runtime_scope->>'target_deployment_id'=p_deployment_id FOR UPDATE;
 IF FOUND THEN
  IF a.provider_alias_observed_at IS NOT NULL THEN
   RETURN jsonb_build_object('status','DIAGNOSTIC_RELEASE_ALIAS_ALREADY_OBSERVED_NO_REPLAY','original_job_completed',false);END IF;
  IF NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner_id,p_shift_id,p_scheduled_alias,a.runtime_scope),false)
   THEN RETURN jsonb_build_object('status','DIAGNOSTIC_RELEASE_CONTINUITY_DRIFT');END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1
   SET provider_alias_observed_at=pg_catalog.clock_timestamp(),provider_alias_observed_deployment_id=p_deployment_id
   WHERE request_id=a.request_id AND provider_alias_observed_at IS NULL;
  RETURN jsonb_build_object('status','DIAGNOSTIC_RELEASE_ALIAS_OBSERVED_GOVERNED_TRIGGER_NOTIFIED',
   'shift_id',p_shift_id,'release_sha',p_release_sha,'deployment_id',p_deployment_id,
   'wake_queued',EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.shift_id=p_shift_id AND e.owner_id=p_owner_id AND e.release_continuation_claim_id=a.claim_id
    AND e.signal_kind='QUALIFIER_DIAGNOSTIC_DEMAND' AND e.governed_wake_request_id IS NOT NULL),
   'owner_approval_granted',false,'execution_authorized',false,'original_job_completed',false,'production_changed',false);
 END IF;
 -- Same provider observation boundary for the new typed source admission.
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.release_sha=p_release_sha
 AND r.release_ref=p_release_ref AND r.scheduled_alias=p_scheduled_alias
 AND r.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL' AND r.state='CLAIMED_ONCE'
 AND r.claim_id IS NOT NULL AND r.approval_receipt_sha256 IS NOT NULL
 AND r.runtime_scope->>'target_deployment_id'=p_deployment_id FOR UPDATE;
 IF FOUND THEN
  IF a.provider_alias_observed_at IS NOT NULL THEN
   RETURN jsonb_build_object('status','SOURCE_ADMISSION_RELEASE_ALIAS_ALREADY_OBSERVED_NO_REPLAY','original_job_completed',false);END IF;
  IF NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner_id,p_shift_id,p_scheduled_alias,a.runtime_scope),false)
   OR NOT coalesce(reality_internal.source_admission_release_authority_current_v1(a.claim_id),false)
   THEN RETURN jsonb_build_object('status','SOURCE_ADMISSION_RELEASE_CONTINUITY_DRIFT');END IF;
  UPDATE reality_internal.governed_worker_release_approvals_v1
  SET provider_alias_observed_at=pg_catalog.clock_timestamp(),provider_alias_observed_deployment_id=p_deployment_id
  WHERE request_id=a.request_id AND provider_alias_observed_at IS NULL;
  RETURN jsonb_build_object('status','SOURCE_ADMISSION_RELEASE_ALIAS_OBSERVED_GOVERNED_TRIGGER_NOTIFIED',
   'shift_id',p_shift_id,'release_sha',p_release_sha,'deployment_id',p_deployment_id,
   'wake_queued',EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 x WHERE x.claim_id=a.claim_id AND x.source_admission_network_request_id IS NOT NULL),
   'owner_approval_granted',false,'execution_authorized',false,'original_job_completed',false,'production_changed',false);
 END IF;
 SELECT * INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 WHERE r.owner_id=p_owner_id AND r.shift_id=p_shift_id AND r.release_sha=p_release_sha
 AND r.release_ref=p_release_ref AND r.scheduled_alias=p_scheduled_alias
 AND r.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND r.state='CLAIMED_ONCE' AND r.claim_id IS NOT NULL AND r.approval_receipt_sha256 IS NOT NULL
 AND r.runtime_scope->>'target_deployment_id'=p_deployment_id
 AND r.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND r.runtime_scope->>'independent_transport_proof_sha256' ~ '^sha256:[a-f0-9]{64}$'
 FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','REVIEW_RELEASE_ALIAS_CLAIM_UNVERIFIED');END IF;
 IF a.provider_alias_observed_at IS NOT NULL THEN
  RETURN jsonb_build_object('status','REVIEW_RELEASE_ALIAS_ALREADY_OBSERVED_NO_REPLAY','original_job_completed',false);
 END IF;
 IF NOT coalesce(reality_internal.canonical_worker_release_scope_current_v1(p_owner_id,p_shift_id,p_scheduled_alias,a.runtime_scope),false)
 THEN RETURN jsonb_build_object('status','REVIEW_RELEASE_ALIAS_CONTINUITY_DRIFT');END IF;
 UPDATE reality_internal.governed_worker_release_approvals_v1
 SET provider_alias_observed_at=pg_catalog.clock_timestamp(),provider_alias_observed_deployment_id=p_deployment_id
 WHERE request_id=a.request_id AND provider_alias_observed_at IS NULL;
 GET DIAGNOSTICS n=ROW_COUNT;
 RETURN jsonb_build_object('status',CASE WHEN n=1 THEN 'REVIEW_RELEASE_ALIAS_OBSERVED_GOVERNED_TRIGGER_NOTIFIED' ELSE 'REVIEW_RELEASE_ALIAS_OBSERVATION_UNVERIFIED' END,
  'shift_id',p_shift_id,'release_sha',p_release_sha,'deployment_id',p_deployment_id,
  'wake_queued',EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
    WHERE e.shift_id=p_shift_id AND e.owner_id=p_owner_id
    AND e.original_work_id=a.runtime_scope->>'original_work_id'
    AND e.source_ref=a.runtime_scope->>'source_ref' AND e.state='SHADOW_PENDING'
    AND (e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      OR (e.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION'
       AND e.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
       AND e.release_continuation_claim_id=a.claim_id)
      OR (e.signal_kind='VERIFIED_INVESTIGATION_REVIEW'
       AND e.signal_next_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'
       AND e.release_continuation_claim_id=a.claim_id)
      OR (e.signal_kind='VERIFIED_REVIEW_TECHNICAL_EVIDENCE'
       AND e.signal_next_action='READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'
       AND e.release_continuation_claim_id=a.claim_id))
    AND e.governed_wake_request_id IS NOT NULL
    AND e.governed_wake_queued_at>=a.claimed_at
    AND (e.release_continuation_claim_id=a.claim_id OR e.release_continuation_claim_id IS NULL)),
  'owner_approval_granted',false,'execution_authorized',false,'original_job_completed',false,'production_changed',false);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_record_review_release_alias_observation_v1(uuid,uuid,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_record_review_release_alias_observation_v1(uuid,uuid,text,text,text,text) TO service_role;


REVOKE ALL ON FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid) TO service_role;
CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE ledger_stage jsonb; demand record; child_return jsonb;
BEGIN
 -- Preserve reserved provider uncertainty on actual terminal worker records.
 -- No new notification route, no direct HTTP call, no execution grant.
 IF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
  IF OLD.status='STARTED' AND NEW.status IN ('COMPLETED','FAILED') THEN
   -- Retain terminal worker history even if incident projection fails.
   -- The existing lease release retries only this idempotent readback.
   BEGIN
    PERFORM reality_internal.reconcile_terminal_provider_reservation_v1(NEW.run_id);
   EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'PROVIDER_RESERVATION_INCIDENT_PENDING_DURABLE_RESERVATION_RETAINED';
   END;
  END IF;
  -- Preserve the exact legacy trigger admission conditions.
  IF NOT (OLD.status='STARTED' AND NEW.status='COMPLETED'
   AND NEW.worker_stage IN ('SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION',
    'INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION',
    'SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','LEDGER_RETURN_RESPONSE_PUBLICATION',
    'TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION','DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION')) THEN RETURN NEW; END IF;
 END IF;
 -- Reuse the existing governed qualifier on receipt of a saved continuation.
 -- This is not a second executor, a direct HTTP wake, or an authority grant.
 IF TG_TABLE_NAME='owner_chat_existing_shift_wakes_v1' THEN
  BEGIN
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'CHAT_CONTINUATION_QUALIFICATION_PENDING_DURABLE_INTENT_RETAINED';
  END;
  RETURN NEW;
 END IF;
 IF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_requested_at=pg_catalog.clock_timestamp() WHERE shift_id=NEW.shift_id;
 ELSIF TG_TABLE_NAME='final_loop_resume_events_v1' THEN
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_requested_at=pg_catalog.clock_timestamp() WHERE event_id=NEW.event_id;
 END IF;
 -- Notification failures must not roll back durable authorization or evidence.
 BEGIN
  IF TG_TABLE_NAME='final_loop_child_approval_packets_v1' THEN
   -- Exact authenticated approval is a proof demand, never a direct model call.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
    AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
  ELSIF TG_TABLE_NAME='governed_worker_release_approvals_v1' THEN
   IF NEW.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE' AND NEW.runtime_scope->>'diagnostic_only'='true' THEN
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;
   IF NEW.capability_key='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL' THEN
    -- This is not an original-bound continuation. Do not synthesize one.
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
    RETURN NEW;
   END IF;
   -- An exact staged operator witness can be consumed only after the
   -- already-authorized successor release is independently observed.
   -- The existing reconciliation function owns the single notifier call.
   IF reality_internal.try_staged_parent_integration_recovery_v1(NEW.shift_id,NEW.claim_id)
   THEN RETURN NEW;END IF;
   -- A verified release observation is a concrete proof demand. Recompute the
   -- existing source inventory for this shift before either continuation path.
   PERFORM reality_internal.reconcile_current_qualification_proofs_v1(NEW.shift_id);
   IF NEW.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM' THEN
    ledger_stage:=public.reality_stage_final_loop_ledger_return_v1(NEW.shift_id,NEW.claim_id);
   END IF;
   -- The qualified evidence-return route takes precedence. Never create an
   -- ordinary continuation alongside the distinct evidence-only event.
   IF coalesce(ledger_stage->>'status','') NOT IN
    ('LEDGER_RETURN_EVENT_STAGED','LEDGER_RETURN_CONDITION_ALREADY_STAGED_NO_REPLAY') THEN
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(NEW.request_id);
   END IF;
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  ELSIF TG_TABLE_NAME='final_loop_parent_deliveries_v1' THEN
   -- A new external publication approval is a distinct proof demand.
   IF NEW.status='APPROVED_ONCE' AND OLD.status='AWAITING_EXACT_PUBLICATION_APPROVAL' THEN
    PERFORM reality_internal.stage_final_loop_parent_continuation_v1(a.claim_id)
    FROM reality_internal.governed_worker_release_approvals_v1 a
    WHERE a.owner_id=NEW.owner_id AND a.shift_id=NEW.shift_id AND a.state='CLAIMED_ONCE'
     AND a.runtime_scope->>'original_work_id'=NEW.parent_original_work_id AND a.runtime_scope->>'source_ref'=NEW.source_ref;
   END IF;
  ELSIF TG_TABLE_NAME='signed_worker_actual_runs_v1' THEN
   -- Every durably completed signed capability returns to the existing
   -- Qualifier under its witnessed owner/shift. No fixed next action, no
   -- replay of the consumed claim, and no new execution authority.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' THEN
    BEGIN
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
     FROM reality_internal.governed_signed_worker_release_wakes_v1 w
     WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$';
    EXCEPTION WHEN OTHERS THEN
     RAISE WARNING 'COMPLETED_CAPABILITY_QUALIFICATION_RETURN_PENDING';
    END;
   END IF;
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND EXISTS(SELECT 1
     FROM reality_internal.final_loop_resume_events_v1 e WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.parent_continuation_stage IS NOT NULL) THEN
    PERFORM reality_internal.finish_final_loop_parent_continuation_v1(NEW.run_id);
    RETURN NEW;
   END IF;
   -- Restore the previously qualified technical-evidence -> original review return.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
    PERFORM reality_internal.stage_final_loop_verified_review_return_v1(NEW.run_id);
   END IF;
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='LEDGER_RETURN_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.reconcile_current_qualification_proofs_v1(w.shift_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
    PERFORM reality_internal.stage_final_loop_release_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
     AND reality_internal.read_final_loop_release_successor_scope_v1(a.claim_id) IS NOT NULL;
   END IF;
   -- Return the actual independent receipt on the same signed completion.
   -- No model call, worker dispatch, new authority or parent settlement.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED' AND NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' THEN
    FOR demand IN SELECT DISTINCT e.shift_id,e.original_work_id,e.continuity_head_sha256,e.continuity_revision
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.final_loop_child_review_work_v1 c ON c.independent_verifier_run_id=NEW.run_id
      AND c.canonical_verify_invocation_run_id=NEW.run_id AND c.shift_id=e.shift_id
      AND c.parent_original_work_id=e.original_work_id AND c.phase='INDEPENDENTLY_VERIFIED'
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     child_return:=public.reality_return_final_loop_invocation_observations_v1(demand.shift_id,
       demand.original_work_id,NEW.run_id,demand.continuity_head_sha256,demand.continuity_revision);
    END LOOP;
   END IF;
   -- A completed signed worker with an unobserved qualifier event is a
   -- proof demand, not permission to rerun that worker or its provider effect.
   -- Recompute for the exact witnessed shift before trying the existing
   -- evidence-only stage. Its verifier independently checks the complete scope.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('SHARED_CONTINUITY_VERIFIER_RETURN_FENCE','WORKER_RESPONSE_PUBLICATION') THEN
    FOR demand IN
     SELECT DISTINCT e.shift_id,a.claim_id
     FROM reality_internal.final_loop_resume_events_v1 e
     JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
      ON w.worker_run_id=NEW.run_id AND w.owner_id=e.owner_id AND w.shift_id=e.shift_id
     JOIN reality_internal.governed_worker_release_approvals_v1 a
      ON a.claim_id=w.release_claim_id AND a.claim_id=e.release_continuation_claim_id
       AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id AND a.release_sha=w.running_release_sha
     WHERE e.governed_wake_worker_run_id=NEW.run_id AND e.state='SHADOW_PENDING'
      AND e.signal_kind='QUALIFIER_PROOF_CHANGED'
      AND e.ledger_return_condition_sha256 IS NULL
      AND e.signal_next_action='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
      AND w.operating_lane='NORMAL_SIGNED_SHIFT'
      AND a.state='CLAIMED_ONCE' AND a.provider_alias_observed_at IS NOT NULL
      AND a.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
    LOOP
     PERFORM reality_internal.reconcile_current_qualification_proofs_v1(demand.shift_id);
     PERFORM public.reality_stage_final_loop_ledger_return_v1(demand.shift_id,demand.claim_id);
    END LOOP;
   END IF;
   -- A returned preparation or independently verified receipt may
   -- stage exactly one subsequent event; all checks are repeated.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage IN ('LEDGER_RETURN_RESPONSE_PUBLICATION','WORKER_RESPONSE_PUBLICATION') THEN
    PERFORM reality_internal.stage_final_loop_bounded_recovery_continuation_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   END IF;
   -- Only a completed investigation may request a distinct review run.
   IF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND (NEW.worker_stage='SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION'
     OR (NEW.worker_stage='WORKER_RESPONSE_PUBLICATION' AND EXISTS(
       SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
        WHERE i.source_evidence->>'worker_run_id'=NEW.run_id::text
         AND i.source_evidence->>'blocker_code'='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED'
         AND i.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'))) THEN
    PERFORM reality_internal.stage_final_loop_independent_investigation_review_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   ELSIF NEW.status='COMPLETED' AND OLD.status='STARTED'
    AND NEW.worker_stage='INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION' THEN
    PERFORM reality_internal.stage_final_loop_terminal_technical_evidence_v1(a.request_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w
    JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
    WHERE w.worker_run_id=NEW.run_id AND w.operating_lane='NORMAL_SIGNED_SHIFT';
   END IF;
  ELSIF TG_TABLE_NAME='governed_preview_shift_worker_leases_v1' THEN
   IF NEW.claim_id IS DISTINCT FROM OLD.claim_id THEN
    -- The old lease identity remains observable in OLD during replacement.
    PERFORM reality_internal.reconcile_expired_provider_worker_v1(
     OLD.claim_id,OLD.claimed_at,OLD.lease_expires_at,OLD.released_at);
   END IF;
   IF NEW.released_at IS NOT NULL AND OLD.released_at IS DISTINCT FROM NEW.released_at THEN
    PERFORM reality_internal.reconcile_terminal_provider_reservation_v1(w.worker_run_id)
    FROM reality_internal.governed_signed_worker_release_wakes_v1 w WHERE w.worker_lease_id=NEW.claim_id;
    -- A lease-release event is the existing missed-wake recovery boundary.
    -- Never create a second scheduler or repeat a consumed claim.
    IF reality_internal.try_staged_parent_integration_recovery_v1(NULL,NULL)
    THEN RETURN NEW;END IF;
    PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL);
   END IF;
  ELSE
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED SQLSTATE=%',SQLSTATE;
 END;
 RETURN NEW;
END $function$
;
REVOKE ALL ON FUNCTION reality_internal.on_final_loop_governed_wake_v1() FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
