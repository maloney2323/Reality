-- Extend the existing signed event broker with one typed, evidence-only
-- reserved-provider investigation event. No provider write, new release,
-- successor authority or additional scheduling mechanism is introduced.
BEGIN;
ALTER TABLE reality_internal.final_loop_resume_conditions_v1 DROP CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check;
ALTER TABLE reality_internal.final_loop_resume_conditions_v1 ADD CONSTRAINT final_loop_resume_conditions_v1_condition_kind_check
 CHECK(condition_kind IN ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
 'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION'));
ALTER TABLE reality_internal.final_loop_resume_events_v1 DROP CONSTRAINT final_loop_resume_events_v1_signal_kind_check;
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD CONSTRAINT final_loop_resume_events_v1_signal_kind_check
 CHECK(signal_kind IN ('QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT','VERIFIED_SUSPENSION_INVESTIGATION',
 'VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION'));

-- Preserve the existing GitHub source predicate; accept a connector source
-- only for the two typed evidence-only continuation stages.
ALTER TABLE reality_internal.final_loop_resume_conditions_v1 DROP CONSTRAINT final_loop_resume_conditions_v1_source_ref_check;
ALTER TABLE reality_internal.final_loop_resume_conditions_v1 ADD CONSTRAINT final_loop_resume_conditions_v1_source_ref_check CHECK (
 source_ref~'^https://github[.]com/[^/]+/[^/]+/(pull|issues)/[1-9][0-9]*$'
 OR (source_ref~'^connector:[a-z][a-z0-9_-]{2,63}:[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$'
 AND ((condition_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND next_qualified_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY')
 OR (condition_kind='VERIFIED_INVESTIGATION_REVIEW' AND next_qualified_action='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'))));
-- The existing release/revision unique index continues to gate legacy
-- dispatch. Evidence-only provider investigation has its own once-per-receipt
-- identity, like the existing independent review event.
DROP INDEX reality_internal.final_loop_release_continuation_once_v1;
CREATE UNIQUE INDEX final_loop_release_continuation_once_v1
 ON reality_internal.final_loop_resume_events_v1(release_continuation_claim_id,continuity_revision)
 WHERE release_continuation_claim_id IS NOT NULL AND ledger_return_condition_sha256 IS NULL
 AND parent_continuation_stage IS NULL
 AND signal_kind NOT IN ('VERIFIED_INVESTIGATION_REVIEW','VERIFIED_REVIEW_TECHNICAL_EVIDENCE','VERIFIED_RESERVED_PROVIDER_INVESTIGATION')
 AND NOT (signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND state='SHADOW_STALE');
CREATE UNIQUE INDEX final_loop_reserved_provider_investigation_once_v1
 ON reality_internal.final_loop_resume_events_v1(shift_id,original_work_id,source_receipt_sha256)
 WHERE signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION';
-- A distinct review requires the actual returned investigation and a
-- completed signed worker whose lease is no longer active.
CREATE OR REPLACE FUNCTION reality_internal.read_final_loop_verified_provider_investigation_v1(
 p_owner uuid,p_shift uuid,p_work text,p_source text,p_head text,p_revision bigint
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO '' AS $$
DECLARE g jsonb; r record; i record; b record; w record; s jsonb; initial jsonb; proof jsonb; expected text; n int;
BEGIN
 IF current_user NOT IN ('postgres','service_role') OR p_source IS NULL OR p_source NOT LIKE 'connector:%' THEN RETURN NULL;END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'owner_id' IS DISTINCT FROM p_owner::text OR g->>'shift_id' IS DISTINCT FROM p_shift::text
 OR g->>'continuity_head_sha256' IS DISTINCT FROM p_head OR g->>'revision' IS DISTINCT FROM p_revision::text
 OR g->>'execution_authorized' IS DISTINCT FROM 'false' OR pg_catalog.jsonb_typeof(g->'obligations') IS DISTINCT FROM 'array' THEN RETURN NULL;END IF;
 SELECT count(*) INTO n FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.owner_id=p_owner AND e.shift_id=p_shift AND e.original_work_id=p_work AND e.source_ref=p_source
 AND e.continuity_head_sha256=p_head AND e.continuity_revision=p_revision
 AND e.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND e.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
 AND e.state='SHADOW_OBSERVED' AND e.observed_at IS NOT NULL;
 IF n<>1 THEN RETURN NULL;END IF;
 SELECT e.* INTO r FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.owner_id=p_owner AND e.shift_id=p_shift AND e.original_work_id=p_work AND e.source_ref=p_source
 AND e.continuity_head_sha256=p_head AND e.continuity_revision=p_revision
 AND e.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND e.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
 AND e.state='SHADOW_OBSERVED' AND e.observed_at IS NOT NULL;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(g->'obligations') o
 WHERE o->>'original_work_id'=p_work AND o->>'source_ref'=p_source
 AND o->>'continuity_identity_verified'='true' AND o->>'qualifier_digest_verified'='true'
 AND o->>'source_proof_verified'='true' AND o->>'independent_original_outcome_verified'='false'
 AND o->>'next_qualified_action'='RECONCILE_PROVIDER_EFFECT_WITHOUT_REPLAY'
 AND o->>'qualifier_receipt_sha256'=r.previous_receipt_sha256) THEN RETURN NULL;END IF;
 SELECT inc.* INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
 WHERE inc.owner_id=p_owner AND inc.shift_id=p_shift AND inc.qualified_job_id IS NULL
 AND inc.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED' AND inc.phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
 AND inc.investigation_attempts=1 AND inc.investigated_at<=r.observed_at
 AND inc.assigned_function_id IS NOT NULL AND inc.reviewer_function_id IS NOT NULL
 AND inc.assigned_function_id<>inc.reviewer_function_id AND inc.assigned_employee<>inc.independent_reviewer
 AND inc.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
 AND inc.source_evidence->>'event_id'=r.event_id::text
 AND inc.source_evidence->>'worker_run_id'=r.governed_wake_worker_run_id::text
 AND inc.source_evidence->>'original_work_id'=p_work AND inc.source_evidence->>'source_ref'=p_source
 AND inc.source_evidence->>'continuity_head_sha256'=p_head AND inc.source_evidence->>'continuity_revision'=p_revision::text
 AND inc.source_evidence->>'reserved_provider_investigation_receipt_sha256'=r.source_receipt_sha256
 AND inc.source_evidence->>'qualifier_receipt_sha256'=r.previous_receipt_sha256
 AND inc.source_evidence->>'provider_outcome_verified'='false'
 AND inc.source_evidence->>'provider_nonexecution_verified'='false'
 AND inc.source_evidence->>'execution_authorized'='false'
 AND inc.source_evidence->>'replay_authorized'='false' AND inc.source_evidence->>'new_attempt_authorized'='false'
 AND inc.repair_executed IS FALSE AND inc.installation_authorized IS FALSE AND inc.production_changed IS FALSE
 AND inc.evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(inc.source_evidence::text,'UTF8')),'hex')
 AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 rv WHERE rv.incident_id=inc.incident_id);
 IF NOT FOUND THEN RETURN NULL;END IF;
 initial:=i.source_evidence->'initial_incident_evidence';s:=i.source_evidence->'provider_review_scope';
 IF i.source_evidence->>'initial_incident_evidence_sha256' IS DISTINCT FROM
 'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(initial::text,'UTF8')),'hex')
 OR initial->>'provider_state' IS DISTINCT FROM 'RESERVED_OUTCOME_UNRESOLVED'
 OR initial->>'publisher_worker_run_id' IS DISTINCT FROM s->>'publisher_worker_run_id'
 OR s->>'schema' IS DISTINCT FROM 'reality-canonical-provider-review-scope-v1'
 OR s->>'investigation_worker_run_id' IS DISTINCT FROM r.governed_wake_worker_run_id::text
 OR s->>'continuity_head_sha256' IS DISTINCT FROM p_head OR s->>'continuity_revision' IS DISTINCT FROM p_revision::text
 OR s->'provider_scope' IS DISTINCT FROM initial->'provider_scope'
 THEN RETURN NULL;END IF;
 SELECT p.* INTO b FROM reality_internal.owner_business_original_effect_approvals_v1 p
 WHERE p.packet_id=i.source_claim_id AND p.owner_id=p_owner AND p.shift_id=p_shift
 AND p.original_work_id=p_work AND p.source_ref=p_source AND p.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
 AND p.provider_attempt_scope=s->'provider_scope' AND p.provider_reservation_binding=initial->'provider_reservation_binding'
 AND p.provider_reservation_binding->>'provider_key_sha256'=s->>'provider_key_sha256'
 AND p.provider_reservation_binding->>'release_sha'=s->>'release_sha';
 IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT a.* INTO w FROM reality_internal.governed_signed_worker_release_wakes_v1 a
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=a.worker_run_id
 WHERE a.worker_run_id=r.governed_wake_worker_run_id AND a.owner_id=p_owner AND a.shift_id=p_shift
 AND a.release_claim_id=r.release_continuation_claim_id AND a.operating_lane='NORMAL_SIGNED_SHIFT'
 AND a.running_release_sha=s->>'release_sha' AND a.worker_run_id<>b.reserved_worker_run_id
 AND a.release_receipt_sha256=i.source_evidence->>'release_receipt_sha256'
 AND run.status='COMPLETED' AND run.worker_stage='SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION'
 AND run.finished_at>=r.observed_at;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
 WHERE l.claim_id=w.worker_lease_id AND l.released_at IS NULL AND l.lease_expires_at>pg_catalog.clock_timestamp())
 THEN RETURN NULL;END IF;
 proof:=pg_catalog.jsonb_build_object('owner_id',i.owner_id,'incident_id',i.incident_id,
 'evidence_sha256',i.evidence_sha256,'model_response_id',i.model_response_id,
 'assigned_employee',i.assigned_employee,'reviewer',i.independent_reviewer,
 'diagnosis',i.diagnosis,'proposed_upgrade',i.proposed_upgrade,
 'required_independent_test',i.independent_test_requirement,'limitations',i.limitations,
 'new_original_jobs_created',0,'installation_authorized',false);
 expected:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex');
 IF i.investigation_receipt_sha256 IS DISTINCT FROM expected THEN RETURN NULL;END IF;
 RETURN pg_catalog.jsonb_build_object('status','EXACT_PROVIDER_INVESTIGATION_RECORDED_READ_ONLY','evidence_kind','RESERVED_PROVIDER_INVESTIGATION',
 'incident_id',i.incident_id,'investigation_receipt_sha256',expected,'investigation_worker_run_id',w.worker_run_id,
 'investigation_event_id',r.event_id,'reservation_receipt_sha256',b.provider_attempt_scope->>'reservation_receipt_sha256',
 'owner_id',p_owner,'shift_id',p_shift,'original_work_id',p_work,'source_ref',p_source,
 'continuity_head_sha256',p_head,'continuity_revision',p_revision,'release_sha',w.running_release_sha,
 'unresolved_proof_gates',pg_catalog.jsonb_build_array('INDEPENDENT_PROVIDER_OUTCOME_REQUIRED'),
 'provider_outcome_verified',false,'execution_authorized',false,'replay_authorized',false,
 'new_attempt_authorized',false,'original_job_completed',false,'production_changed',false);
END $$;
REVOKE ALL ON FUNCTION reality_internal.read_final_loop_verified_provider_investigation_v1(uuid,uuid,text,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION reality_internal.read_final_loop_verified_provider_investigation_v1(uuid,uuid,text,text,text,bigint) TO service_role;
CREATE OR REPLACE FUNCTION reality_internal.stage_final_loop_reserved_provider_investigation_v1(p_release_claim uuid)
 RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $$
DECLARE a record; g jsonb; evidence jsonb; prev text; current_receipt text; causal text; fresh uuid; kind text; action text;
BEGIN
 IF current_user<>'postgres' OR p_release_claim IS NULL THEN RETURN NULL; END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 JOIN reality_internal.governed_employee_shifts_v1 sh ON sh.shift_id=r.shift_id AND sh.owner_id=r.owner_id
 JOIN reality_internal.governed_employee_completion_warrants_v1 w ON w.shift_id=sh.shift_id AND w.owner_id=sh.owner_id AND w.plan_fingerprint=sh.plan_fingerprint
 WHERE r.claim_id=p_release_claim AND r.state='CLAIMED_ONCE'
 AND r.capability_key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'
 AND r.approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'
 AND r.independent_isolation_proof_sha256~'^sha256:[a-f0-9]{64}$'
 AND r.release_sha~'^[a-f0-9]{40}$' AND r.provider_alias_observed_at>=r.claimed_at
 AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
 AND r.runtime_scope->>'runtime_database_project_ref'='hvkfreoagbrphwghjajw'
 AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
 AND r.runtime_scope->>'exact_runtime_database_contract_verified'='true'
 AND r.runtime_scope->>'independent_gateway_ci_verified'='true'
 AND r.runtime_scope->>'independent_qualification_branch_verified'='true'
 AND r.runtime_scope->>'independent_transport_proof_sha256'~'^sha256:[a-f0-9]{64}$'
 AND r.runtime_scope->>'child_execution_enabled'='false' AND r.runtime_scope->>'parent_delivery_enabled'='false'
 AND r.runtime_scope->>'production_changed'='false'
 AND r.runtime_scope->>'source_ref' LIKE 'connector:%'
 AND r.runtime_scope->>'plan_fingerprint'=sh.plan_fingerprint
 AND sh.authorized_at IS NOT NULL AND sh.closed_at IS NULL
 AND sh.planned_start_at<=pg_catalog.clock_timestamp() AND sh.planned_end_at>pg_catalog.clock_timestamp()
 AND w.state='ACTIVE' AND w.mode='UNTIL_ALL_INDEPENDENT_FINAL_RECEIPTS'
 AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(w.source_scope) z WHERE z->>'source_ref'=r.runtime_scope->>'source_ref')
 AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
 WHERE newer.owner_id=r.owner_id AND newer.shift_id=r.shift_id AND newer.capability_key=r.capability_key
 AND newer.state='CLAIMED_ONCE' AND newer.provider_alias_observed_at>r.provider_alias_observed_at)
 FOR UPDATE OF r;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.shift_id=a.shift_id AND e.owner_id=a.owner_id AND e.original_work_id=a.runtime_scope->>'original_work_id'
 AND e.state='SHADOW_PENDING') THEN RETURN NULL; END IF;
 g:=public.reality_read_final_loop_shared_continuity_guard_v1(a.shift_id);
 IF g->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
 OR g->>'continuity_head_sha256' IS DISTINCT FROM a.runtime_scope->>'continuity_head_sha256'
 OR g->>'revision' IS DISTINCT FROM a.runtime_scope->>'continuity_revision'
 THEN RETURN NULL; END IF;
 evidence:=reality_internal.read_final_loop_verified_provider_investigation_v1(a.owner_id,a.shift_id,
 a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',g->>'continuity_head_sha256',(g->>'revision')::bigint);
 IF evidence IS NOT NULL THEN
  IF evidence->>'release_sha' IS DISTINCT FROM a.release_sha THEN RETURN NULL;END IF;
  kind:='VERIFIED_INVESTIGATION_REVIEW';action:='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY';
  prev:=evidence->>'reservation_receipt_sha256';current_receipt:=evidence->>'investigation_receipt_sha256';
 ELSE
  evidence:=reality_internal.read_final_loop_reserved_provider_investigation_v1(a.owner_id,a.shift_id,
   a.runtime_scope->>'original_work_id',a.runtime_scope->>'source_ref',g->>'continuity_head_sha256',(g->>'revision')::bigint);
  IF evidence->>'status' IS DISTINCT FROM 'EXACT_RESERVED_PROVIDER_INVESTIGATION_EVIDENCE_VERIFIED'
   OR evidence->>'publisher_release_sha' IS DISTINCT FROM a.release_sha
   OR evidence->>'publisher_release_receipt_sha256' IS NULL THEN RETURN NULL;END IF;
  kind:='VERIFIED_RESERVED_PROVIDER_INVESTIGATION';action:='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY';
  prev:=evidence->>'qualifier_receipt_sha256';current_receipt:=evidence->>'receipt_sha256';
 END IF;
 IF evidence->>'execution_authorized' IS DISTINCT FROM 'false'
 OR evidence->>'new_attempt_authorized' IS DISTINCT FROM 'false'
 OR evidence->>'replay_authorized' IS DISTINCT FROM 'false'
 OR EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_events_v1 e
 WHERE e.shift_id=a.shift_id AND e.owner_id=a.owner_id AND e.original_work_id=evidence->>'original_work_id'
 AND e.signal_kind=kind) THEN RETURN NULL;END IF;
 IF prev IS NULL OR current_receipt IS NULL OR prev=current_receipt THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.final_loop_resume_conditions_v1(shift_id,owner_id,original_work_id,source_ref,condition_kind,
 subscribed_receipt_sha256,continuity_head_sha256,continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition,state)
 VALUES(a.shift_id,a.owner_id,evidence->>'original_work_id',evidence->>'source_ref',kind,
 prev,g->>'continuity_head_sha256',(g->>'revision')::bigint,action,
 evidence->'unresolved_proof_gates','RECOVER','SUSPENDED') ON CONFLICT DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM reality_internal.final_loop_resume_conditions_v1 c
 WHERE c.owner_id=a.owner_id AND c.shift_id=a.shift_id AND c.original_work_id=evidence->>'original_work_id'
 AND c.source_ref=evidence->>'source_ref' AND c.condition_kind=kind
 AND c.subscribed_receipt_sha256=prev AND c.continuity_head_sha256=g->>'continuity_head_sha256'
 AND c.continuity_revision=(g->>'revision')::bigint AND c.state='SUSPENDED') THEN RETURN NULL; END IF;
 causal:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
 a.shift_id::text||'|'||(evidence->>'original_work_id')||'|'||(g->>'continuity_head_sha256')||'|'||
 (g->>'revision')||'|'||prev||'|'||current_receipt,'UTF8')),'hex');
 INSERT INTO reality_internal.final_loop_resume_events_v1(shift_id,owner_id,original_work_id,source_ref,signal_kind,
 source_receipt_sha256,previous_receipt_sha256,event_causality_sha256,continuity_head_sha256,continuity_revision,
 signal_next_action,release_continuation_claim_id)
 VALUES(a.shift_id,a.owner_id,evidence->>'original_work_id',evidence->>'source_ref',kind,
 current_receipt,prev,causal,g->>'continuity_head_sha256',(g->>'revision')::bigint,
 action,a.claim_id)
 ON CONFLICT DO NOTHING RETURNING event_id INTO fresh;
 RETURN fresh;
END $$;
REVOKE ALL ON FUNCTION reality_internal.stage_final_loop_reserved_provider_investigation_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.notify_final_loop_governed_trigger_v1(p_shift_id uuid DEFAULT NULL::uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w record; l record; e record; target text; token text; bypass text;
        req bigint; now_at timestamptz:=pg_catalog.clock_timestamp(); is_start boolean;
        approved_sha text; nonce uuid; wake_event_id uuid; release_claim uuid; review_release boolean:=false;
BEGIN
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
 SELECT * INTO l FROM reality_internal.governed_preview_shift_worker_leases_v1
 WHERE worker_key='preview-governed-employee-shift-worker' FOR UPDATE;
 -- Refresh the clock after waiting for the lease row: a release may have
 -- committed while this notifier was waiting for that same row lock.
 IF FOUND AND l.lease_expires_at>pg_catalog.clock_timestamp() THEN RETURN NULL;END IF;
 now_at:=pg_catalog.clock_timestamp();
 IF (SELECT count(*) FROM reality_internal.governed_employee_shifts_v1 s
     JOIN reality_internal.governed_employee_completion_warrants_v1 x
       ON x.shift_id=s.shift_id AND x.owner_id=s.owner_id AND x.plan_fingerprint=s.plan_fingerprint
     WHERE s.closed_at IS NULL AND s.authorized_at IS NOT NULL
       AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
       AND s.planned_start_at<=now_at AND s.planned_end_at='infinity'::timestamptz
       AND x.state='ACTIVE')<>1 THEN RETURN NULL; END IF;
 SELECT x.* INTO w FROM reality_internal.governed_employee_completion_warrants_v1 x
 JOIN reality_internal.governed_employee_shifts_v1 s
  ON s.shift_id=x.shift_id AND s.owner_id=x.owner_id AND s.plan_fingerprint=x.plan_fingerprint
 WHERE (p_shift_id IS NULL OR x.shift_id=p_shift_id)
  AND s.closed_at IS NULL AND s.authorized_at IS NOT NULL
  AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=now_at AND s.planned_end_at='infinity'::timestamptz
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
 ORDER BY a.provider_alias_observed_at DESC LIMIT 1;
 IF FOUND THEN
  review_release:=true;
  target:='https://'||'reality-signed-worker-maloney2323-5310s-projects.vercel.app'||'/api/reality/governed-employee-shift-worker';
 ELSE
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
    OR (ev.parent_continuation_stage='RETURN' AND review_release
     AND ev.release_continuation_claim_id=release_claim
     AND reality_internal.read_final_loop_parent_continuation_v1(release_claim) @>
       pg_catalog.jsonb_build_object('stage','RETURN','shift_id',ev.shift_id,'owner_id',ev.owner_id,
        'original_work_id',ev.original_work_id,'source_ref',ev.source_ref,
        'continuity_head_sha256',ev.continuity_head_sha256,'continuity_revision',ev.continuity_revision,
        'prior_receipt_sha256',ev.previous_receipt_sha256,'qualifier_receipt_sha256',ev.source_receipt_sha256,
        'new_authority_granted',false,'production_changed',false))
    OR (ev.parent_continuation_stage IS DISTINCT FROM 'RETURN' AND ((ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND EXISTS(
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
 -- A new authorized start or current evidence can clear only the idle cooldown.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1
 SET next_wake_at=now_at WHERE worker_key='preview-governed-employee-shift-worker'
  AND lease_expires_at<=now_at;
 nonce:=pg_catalog.gen_random_uuid();
 wake_event_id:=CASE WHEN is_start THEN w.shift_id ELSE e.event_id END;
 req:=net.http_post(url:=target,body:='{}'::jsonb,headers:=pg_catalog.jsonb_build_object(
  'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,
  'Content-Type','application/json','x-reality-governed-owner-id',w.owner_id::text,
  'x-reality-governed-shift-id',w.shift_id::text,'x-reality-governed-plan-fingerprint',w.plan_fingerprint,
  'x-reality-governed-event-id',wake_event_id::text,'x-reality-governed-wake-nonce',nonce::text,
  'x-reality-governed-wake-kind',CASE WHEN is_start THEN 'START' ELSE 'RESUME' END,
  'x-reality-governed-release-sha',approved_sha),
  timeout_milliseconds:=45000);
 IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'GOVERNED_WAKE_TRANSPORT_UNVERIFIED';END IF;
 IF is_start THEN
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
 IF p_nonce IS NULL OR p_event_id IS NULL OR p_kind IS NULL OR p_kind NOT IN('START','RESUME','RESUME_WITH_LEDGER_RETURN')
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
 ELSIF p_kind IN ('RESUME','RESUME_WITH_LEDGER_RETURN') THEN
 UPDATE reality_internal.final_loop_resume_events_v1 e SET governed_wake_worker_run_id=p_worker_run_id
 WHERE e.owner_id=p_owner_id AND e.shift_id=p_shift_id AND e.event_id=p_event_id
 AND e.state='SHADOW_PENDING' AND e.governed_wake_nonce=p_nonce AND e.governed_wake_request_id IS NOT NULL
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
  IF claimed_event.ledger_return_condition_sha256 IS NOT NULL THEN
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
REVOKE ALL ON FUNCTION public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid) TO service_role;
-- Existing signed investigation claimant: preserve the legacy suspension route; bind parent uncertainty to its original publication reservation.
CREATE OR REPLACE FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(p_shift_id uuid, p_worker_run_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE e record; proof jsonb; guard jsonb; suspension jsonb; evidence jsonb; digest text;
 parent_event record; parent_scope jsonb; delivery record; reservation_digest text;
 i reality_internal.owner_shift_continuity_incidents_v1%ROWTYPE;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'CONTINUITY_INVESTIGATION_SIGNED_SERVICE_REQUIRED';END IF;
 -- Claim the existing incident in place: retain its initial evidence as a
 -- nested immutable witness and bind the current actual investigation run.
 SELECT ev.*,w.running_release_sha,w.release_receipt_sha256 INTO e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=p_worker_run_id
 AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id AND w.release_claim_id=ev.release_continuation_claim_id
 AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=w.release_claim_id
 AND a.release_sha=w.running_release_sha AND a.state='CLAIMED_ONCE'
 AND a.runtime_scope->>'source_ref'=ev.source_ref AND a.runtime_scope->>'original_work_id'=ev.original_work_id
 AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=w.worker_run_id AND run.status='STARTED' AND run.finished_at IS NULL
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=w.worker_lease_id
 AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
 AND l.lease_expires_at>pg_catalog.clock_timestamp() AND run.started_at>=l.claimed_at
 WHERE ev.shift_id=p_shift_id AND ev.event_id=p_event_id AND ev.governed_wake_worker_run_id=p_worker_run_id
 AND ev.state='SHADOW_PENDING' AND ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION'
 AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'
 AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
 FOR UPDATE OF ev;
 IF FOUND THEN
  proof:=reality_internal.read_final_loop_reserved_provider_investigation_v1(e.owner_id,e.shift_id,e.original_work_id,
   e.source_ref,e.continuity_head_sha256,e.continuity_revision);
  IF proof->>'receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR proof->>'qualifier_receipt_sha256' IS DISTINCT FROM e.previous_receipt_sha256
  OR proof->>'publisher_worker_run_id'=p_worker_run_id::text
  OR proof->>'execution_authorized' IS DISTINCT FROM 'false'
  OR proof->>'new_attempt_authorized' IS DISTINCT FROM 'false'
  OR proof->>'replay_authorized' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'RESERVED_PROVIDER_INVESTIGATION_PROOF_CHANGED'; END IF;
  SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1 inc
  WHERE inc.incident_id::text=proof->>'incident_id' AND inc.owner_id=e.owner_id AND inc.shift_id=e.shift_id
  AND inc.phase='DETECTED' AND inc.investigation_attempts=0 AND inc.evidence_sha256=proof->>'incident_evidence_sha256'
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'RESERVED_PROVIDER_INVESTIGATION_ALREADY_CLAIMED'; END IF;
  evidence:=i.source_evidence||pg_catalog.jsonb_build_object(
   'initial_incident_evidence',i.source_evidence,'initial_incident_evidence_sha256',i.evidence_sha256,
   'event_id',e.event_id,'worker_run_id',p_worker_run_id,'release_sha',e.running_release_sha,
   'release_receipt_sha256',e.release_receipt_sha256,'continuity_root_id',proof->>'continuity_root_id',
   'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
   'reserved_provider_investigation_receipt_sha256',e.source_receipt_sha256,
   'qualifier_receipt_sha256',e.previous_receipt_sha256,'investigation_only',true,
   'root_cause_verified',false,'previous_attempt_budget_preserved',true,
   'provider_review_scope',pg_catalog.jsonb_build_object('schema','reality-canonical-provider-review-scope-v1',
    'provider_scope',proof->'provider_scope','provider_key_sha256',proof->>'provider_key_sha256',
    'publisher_worker_run_id',proof->>'publisher_worker_run_id','investigation_worker_run_id',p_worker_run_id,
    'continuity_head_sha256',e.continuity_head_sha256,'continuity_revision',e.continuity_revision,
    'release_sha',e.running_release_sha));
  digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
  UPDATE reality_internal.owner_shift_continuity_incidents_v1 inc
  SET phase='INVESTIGATION_CLAIMED',investigation_lease_id=pg_catalog.gen_random_uuid(),
   investigation_claimed_at=pg_catalog.clock_timestamp(),investigation_attempts=1,
   source_evidence=evidence,evidence_sha256=digest
  WHERE inc.incident_id=i.incident_id AND inc.phase='DETECTED' AND inc.investigation_attempts=0
  RETURNING * INTO i;
  IF NOT FOUND THEN RAISE EXCEPTION 'RESERVED_PROVIDER_INVESTIGATION_CLAIM_CAS_FAILED'; END IF;
  RETURN pg_catalog.jsonb_build_object('status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
   'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
   'kind',i.kind,'source_claim_id',i.source_claim_id,'source_evidence',i.source_evidence,'error_summary',i.error_summary,
   'evidence_sha256',i.evidence_sha256,'first_detected_at',i.first_detected_at,'investigation_attempt',i.investigation_attempts,
   'failed_source_ref',e.source_ref,'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY','model_inquiry_authorized',true,
   'new_original_jobs_created',0,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
 END IF;
 -- Reuse the exact-event investigation claimant for an unresolved parent
 -- publication. A reservation is evidence of uncertainty, not of absence.
 -- No provider write or retry permission is issued here.
 SELECT ev.* INTO parent_event
 FROM reality_internal.final_loop_resume_events_v1 ev
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id
  AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.parent_continuation_stage='VERIFY'
 FOR UPDATE OF ev;
 IF FOUND THEN
  parent_scope:=public.reality_read_final_loop_claimed_parent_continuation_v1(
    p_shift_id,p_event_id,p_worker_run_id);
  IF parent_scope->>'status' IS DISTINCT FROM 'EXACT_PARENT_CONTINUATION_VERIFIED'
   OR parent_scope->>'stage' IS DISTINCT FROM 'VERIFY'
   OR parent_scope->>'event_id' IS DISTINCT FROM p_event_id::text
   OR parent_scope->>'worker_run_id' IS DISTINCT FROM p_worker_run_id::text
   OR parent_scope->>'owner_id' IS DISTINCT FROM parent_event.owner_id::text
   OR parent_scope->>'shift_id' IS DISTINCT FROM p_shift_id::text
   OR parent_scope->>'original_work_id' IS DISTINCT FROM parent_event.original_work_id
   OR parent_scope->>'source_ref' IS DISTINCT FROM parent_event.source_ref
   OR parent_scope->>'continuity_head_sha256' IS DISTINCT FROM parent_event.continuity_head_sha256
   OR parent_scope->>'continuity_revision' IS DISTINCT FROM parent_event.continuity_revision::text
   OR parent_scope->>'release_claim_id' IS DISTINCT FROM parent_event.release_continuation_claim_id::text
   OR parent_scope->>'original_job_completed' IS DISTINCT FROM 'false'
   OR parent_scope->>'production_changed' IS DISTINCT FROM 'false'
   OR parent_scope->>'new_authority_granted' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
      JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
       AND run.status='STARTED' AND run.finished_at IS NULL
       AND run.started_at>=l.claimed_at
      JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse
       ON pulse.shift_id=p_shift_id AND pulse.owner_id=parent_event.owner_id
       AND pulse.last_worker_status='WAKE_RECEIVED'
       AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
      WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
       AND l.lease_expires_at>pg_catalog.clock_timestamp())
  THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  SELECT d.*,w.running_release_sha,w.release_receipt_sha256 INTO delivery
  FROM reality_internal.final_loop_parent_deliveries_v1 d
  JOIN reality_internal.governed_signed_worker_release_wakes_v1 w
   ON w.worker_run_id=p_worker_run_id AND w.owner_id=d.owner_id AND w.shift_id=d.shift_id
   AND w.release_claim_id=parent_event.release_continuation_claim_id AND w.operating_lane='NORMAL_SIGNED_SHIFT'
   AND w.running_release_sha=parent_scope->>'release_sha' AND w.release_receipt_sha256~'^sha256:[a-f0-9]{64}$'
  JOIN reality_internal.signed_worker_actual_runs_v1 pub ON pub.run_id=d.publisher_worker_run_id
   AND pub.status IN ('COMPLETED','FAILED') AND pub.finished_at IS NOT NULL
  WHERE d.shift_id=p_shift_id AND d.owner_id=parent_event.owner_id
   AND d.parent_original_work_id=parent_event.original_work_id AND d.source_ref=parent_event.source_ref
   AND d.plan_id::text=parent_scope->>'plan_id'
   AND d.source_head_sha=parent_scope->>'source_head_sha'
   AND d.source_manifest_sha256=parent_scope->>'source_manifest_sha256'
   AND d.acceptance_contract_sha256=parent_scope->>'acceptance_contract_sha256'
   AND d.status='POST_RESERVED_RECONCILE_ONLY' AND d.publication_claim_id IS NOT NULL
   AND d.publisher_worker_run_id<>p_worker_run_id AND d.publication_reserved_at IS NOT NULL
   AND d.owner_approved_at IS NOT NULL AND d.owner_publication_receipt_sha256~'^sha256:[a-f0-9]{64}$'
   AND d.delivery_body_sha256~'^sha256:[a-f0-9]{64}$'
   AND d.original_settlement_receipt_id IS NULL AND d.provider_comment_id IS NULL
   AND EXISTS(SELECT 1 FROM reality_internal.riley_pr_review_originals_v1 o
     WHERE o.shift_id=d.shift_id AND o.owner_id=d.owner_id AND o.original_work_id=d.parent_original_work_id
      AND o.source_ref=d.source_ref AND o.phase='BLOCKED' AND o.provider_comment_id IS NULL AND o.settlement_receipt_id IS NULL)
  FOR UPDATE OF d;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  reservation_digest:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
   delivery.publication_claim_id::text||'|'||delivery.owner_publication_receipt_sha256,'UTF8')),'hex');
  IF reservation_digest IS DISTINCT FROM parent_event.previous_receipt_sha256
   OR reservation_digest IS DISTINCT FROM parent_scope->>'prior_receipt_sha256'
  THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
  IF guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
   OR guard->>'owner_id' IS DISTINCT FROM parent_event.owner_id::text
   OR guard->>'shift_id' IS DISTINCT FROM p_shift_id::text
   OR guard->>'continuity_root_id' IS DISTINCT FROM parent_scope->>'continuity_root_id'
   OR guard->>'continuity_head_sha256' IS DISTINCT FROM parent_event.continuity_head_sha256
   OR guard->>'revision' IS DISTINCT FROM parent_event.continuity_revision::text
   OR guard->>'unverified_handoffs' IS DISTINCT FROM '0'
   OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(coalesce(guard->'obligations','[]'::jsonb)) x
      WHERE x->>'original_work_id'=parent_event.original_work_id AND x->>'source_ref'=parent_event.source_ref
       AND x->>'source_proof_verified'='true' AND x->>'continuity_identity_verified'='true'
       AND x->>'qualifier_digest_verified'='true'
       AND x->>'qualifier_receipt_sha256'=parent_event.source_receipt_sha256
       AND x->>'independent_original_outcome_verified'='false')
  THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  -- One investigation per original reserved publication. Keep evidence of
  -- earlier uncertain attempts instead of issuing a duplicate model lease.
  IF EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 prior
    WHERE prior.owner_id=parent_event.owner_id AND prior.shift_id=p_shift_id
     AND prior.source_evidence->>'original_work_id'=parent_event.original_work_id
     AND prior.source_evidence->>'publication_claim_id'=delivery.publication_claim_id::text)
  THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  evidence:=pg_catalog.jsonb_build_object('schema','reality-signed-final-loop-blocker-v1',
   'owner_id',parent_event.owner_id,'shift_id',p_shift_id,'original_work_id',parent_event.original_work_id,'source_ref',parent_event.source_ref,
   'continuity_root_id',guard->>'continuity_root_id','continuity_head_sha256',parent_event.continuity_head_sha256,
   'continuity_revision',parent_event.continuity_revision,'event_id',p_event_id,'worker_run_id',p_worker_run_id,
   'release_sha',delivery.running_release_sha,'release_receipt_sha256',delivery.release_receipt_sha256,
   'blocker_code','FINAL_LOOP_PARENT_PROVIDER_OUTCOME_INVESTIGATION_REQUIRED',
   'delivery_id',delivery.delivery_id,'publication_claim_id',delivery.publication_claim_id,
   'publisher_worker_run_id',delivery.publisher_worker_run_id,'reservation_receipt_sha256',reservation_digest,
   'source_head_sha',delivery.source_head_sha,'delivery_body_sha256',delivery.delivery_body_sha256,
   'provider_state','RESERVED_OUTCOME_UNRESOLVED','provider_nonexecution_verified',false,
   'investigation_only',true,'root_cause_verified',false,'provider_outcome_verified',false,
   'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'replay_authorized',false,
   'original_job_completed',false,'installation_authorized',false,'production_changed',false);
  digest:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
  INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,evidence_sha256,
   error_summary,source_evidence,phase,investigation_lease_id,investigation_claimed_at,investigation_attempts)
  VALUES(parent_event.owner_id,p_shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',digest,'sha256:'||digest,
   'Reserved provider effect is unresolved. Investigate exact source and independently observable outcome; no effect replay or new authority.',
   evidence,'INVESTIGATION_CLAIMED',pg_catalog.gen_random_uuid(),pg_catalog.clock_timestamp(),1)
  ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING RETURNING * INTO i;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
   'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
  RETURN pg_catalog.jsonb_build_object('status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
   'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
   'kind',i.kind,'source_claim_id',i.source_claim_id,'source_evidence',i.source_evidence,
   'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,'first_detected_at',i.first_detected_at,
   'investigation_attempt',i.investigation_attempts,'failed_source_ref',parent_event.source_ref,
   'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY','model_inquiry_authorized',true,
   'new_original_jobs_created',0,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
 END IF;
 SELECT ev.*,a.release_sha,a.release_ref,w.release_receipt_sha256 INTO e
 FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.governed_worker_release_approvals_v1 a ON a.claim_id=ev.release_continuation_claim_id
  AND a.owner_id=ev.owner_id AND a.shift_id=ev.shift_id AND a.state='CLAIMED_ONCE'
  AND a.runtime_scope->>'original_work_id'=ev.original_work_id AND a.runtime_scope->>'source_ref'=ev.source_ref
  AND ((a.runtime_scope->>'continuity_head_sha256'=ev.continuity_head_sha256
  AND a.runtime_scope->>'continuity_revision'=ev.continuity_revision::text) OR reality_internal.final_loop_release_successor_matches_v1(a.claim_id,ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref,ev.continuity_head_sha256,ev.continuity_revision))
  AND a.runtime_scope->>'qualifier_receipt_sha256'=ev.previous_receipt_sha256
  AND a.provider_alias_observed_at>=a.claimed_at
  AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
  AND a.runtime_scope->>'child_execution_enabled'='false' AND a.runtime_scope->>'parent_delivery_enabled'='false'
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
  AND r.status='STARTED' AND r.finished_at IS NULL
 JOIN reality_internal.governed_signed_worker_release_wakes_v1 w ON w.worker_run_id=r.run_id
  AND w.release_claim_id=a.claim_id AND w.owner_id=ev.owner_id AND w.shift_id=ev.shift_id
  AND w.running_release_sha=a.release_sha AND w.running_release_ref=a.release_ref AND w.operating_lane='NORMAL_SIGNED_SHIFT'
 JOIN reality_internal.governed_employee_shift_worker_pulses_v1 pulse ON pulse.shift_id=ev.shift_id AND pulse.owner_id=ev.owner_id
  AND pulse.last_worker_status='WAKE_RECEIVED' AND pulse.last_worker_seen_at>pg_catalog.clock_timestamp()-interval '3 minutes'
 WHERE ev.event_id=p_event_id AND ev.shift_id=p_shift_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.state='SHADOW_PENDING' AND ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION'
  AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY'
  AND ev.governed_wake_queued_at>pg_catalog.clock_timestamp()-interval '5 minutes'
  AND EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
    WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp() AND r.started_at>=l.claimed_at)
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 suspension:=reality_internal.read_final_loop_verified_suspension_v1(e.owner_id,e.shift_id,e.original_work_id,e.source_ref,
  e.continuity_head_sha256,e.continuity_revision);
 proof:=public.reality_read_current_final_loop_proof_envelope_v1(p_shift_id);
 guard:=public.reality_read_final_loop_shared_continuity_guard_v1(p_shift_id);
 IF suspension IS NULL OR suspension->>'receipt_sha256' IS DISTINCT FROM e.source_receipt_sha256
  OR proof->>'status' IS DISTINCT FROM 'FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'
  OR proof->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR proof->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'status' IS DISTINCT FROM 'FINAL_LOOP_SHARED_CONTINUITY_CHECKED'
  OR guard->>'continuity_head_sha256' IS DISTINCT FROM e.continuity_head_sha256
  OR guard->>'revision' IS DISTINCT FROM e.continuity_revision::text
  OR guard->>'execution_authorized' IS DISTINCT FROM 'false'
  OR guard->>'original_job_completed' IS DISTINCT FROM 'false'
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(guard->'obligations') x
   WHERE x->>'original_work_id'=e.original_work_id AND x->>'source_ref'=e.source_ref
    AND x->>'continuity_identity_verified'='true' AND x->>'qualifier_digest_verified'='true'
    AND x->>'source_proof_verified'='true' AND x->>'independent_original_outcome_verified'='false'
    AND x->'execution_spine_readback'->>'status'='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'
    AND x->'execution_spine_readback'->>'canonical_return_event_id'=suspension->>'event_id'
    AND x->'execution_spine_readback'->>'replay_authorized'='false')
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_CURRENT_SIGNED_SHIFT_CONTINUITY_SCOPE',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 -- One investigation identity per suspension receipt, including any earlier
 -- same-wake incident; a new release or worker must never reset it.
 IF EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 prior
  WHERE prior.owner_id=e.owner_id AND prior.shift_id=e.shift_id
   AND prior.source_evidence->>'original_work_id'=e.original_work_id
   AND prior.source_evidence->>'verified_suspension_receipt_sha256'=e.source_receipt_sha256)
 THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 evidence:=pg_catalog.jsonb_build_object('schema','reality-signed-final-loop-blocker-v1',
  'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,'source_ref',e.source_ref,
  'continuity_root_id',suspension->>'root_id','continuity_head_sha256',e.continuity_head_sha256,
  'continuity_revision',e.continuity_revision,'event_id',e.event_id,'worker_run_id',p_worker_run_id,
  'release_sha',e.release_sha,'release_receipt_sha256',e.release_receipt_sha256,
  'blocker_code','FINAL_LOOP_VERIFIED_SUSPENSION_INVESTIGATION_REQUIRED',
  'verified_suspension_event_id',suspension->>'event_id','verified_suspension_receipt_id',suspension->>'receipt_id',
  'verified_suspension_receipt_sha256',suspension->>'receipt_sha256',
  'prior_continuity_head_sha256',suspension->>'prior_head_sha256',
  'unresolved_proof_gates',suspension->'unresolved_proof_gates',
  'investigation_only',true,'root_cause_verified',false,'provider_outcome_verified',false,
  'previous_attempt_budget_preserved',true,'new_attempt_authorized',false,'replay_authorized',false,
  'original_job_completed',false,'installation_authorized',false,'production_changed',false);
 digest:=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(evidence::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_shift_continuity_incidents_v1(owner_id,shift_id,kind,evidence_key,evidence_sha256,
  error_summary,source_evidence,phase,investigation_lease_id,investigation_claimed_at,investigation_attempts)
 VALUES(e.owner_id,e.shift_id,'SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED',digest,'sha256:'||digest,
  'Verified suspension: independently investigate distinct evidence; preserve original obligation and exhausted recovery budget. No effect replay.',
  evidence,'INVESTIGATION_CLAIMED',pg_catalog.gen_random_uuid(),pg_catalog.clock_timestamp(),1)
 ON CONFLICT(owner_id,shift_id,kind,evidence_key) DO NOTHING RETURNING * INTO i;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','NO_DETECTED_SHIFT_CONTINUITY_INCIDENT',
  'model_inquiry_authorized',false,'execution_authorized',false,'installation_authorized',false,'production_changed',false);END IF;
 RETURN pg_catalog.jsonb_build_object('status','SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED',
  'owner_id',i.owner_id,'shift_id',i.shift_id,'incident_id',i.incident_id,'lease_id',i.investigation_lease_id,
  'kind',i.kind,'source_claim_id',i.source_claim_id,'source_evidence',i.source_evidence,
  'error_summary',i.error_summary,'evidence_sha256',i.evidence_sha256,'first_detected_at',i.first_detected_at,
  'investigation_attempt',i.investigation_attempts,'failed_source_ref',e.source_ref,
  'scope','SOURCE_BACKED_SHIFT_FAILURE_INVESTIGATION_ONLY','model_inquiry_authorized',true,
  'new_original_jobs_created',0,'execution_authorized',false,'installation_authorized',false,'production_changed',false);
END $function$;
REVOKE ALL ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_claim_next_shift_continuity_investigation_v1(uuid,uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.reality_observe_final_loop_suspension_investigation_v1(p_shift_id uuid, p_event_id uuid, p_worker_run_id uuid, p_incident_id uuid, p_receipt_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE e record; i reality_internal.owner_shift_continuity_incidents_v1%ROWTYPE;
 proof jsonb; computed text; n int;
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SUSPENSION_INVESTIGATION_OBSERVATION_SERVICE_ONLY';END IF;
 SELECT ev.* INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.signed_worker_actual_runs_v1 run ON run.run_id=p_worker_run_id
  AND run.status='STARTED' AND run.finished_at IS NULL
 WHERE ev.shift_id=p_shift_id AND ev.event_id=p_event_id AND ev.governed_wake_worker_run_id=p_worker_run_id
  AND ev.state='SHADOW_PENDING' AND (
   (ev.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY')
   OR (ev.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION' AND ev.signal_next_action='INVESTIGATE_RESERVED_PROVIDER_OUTCOME_NO_REPLAY'))
 FOR UPDATE OF ev;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','SUSPENSION_INVESTIGATION_EVENT_UNVERIFIED','execution_authorized',false);END IF;
 SELECT * INTO i FROM reality_internal.owner_shift_continuity_incidents_v1
 WHERE incident_id=p_incident_id AND owner_id=e.owner_id AND shift_id=e.shift_id
  AND kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
  AND phase='INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF'
  AND investigation_receipt_sha256=p_receipt_sha256
  AND source_evidence->>'event_id'=e.event_id::text
  AND source_evidence->>'worker_run_id'=p_worker_run_id::text
  AND source_evidence->>'original_work_id'=e.original_work_id
  AND source_evidence->>'continuity_head_sha256'=e.continuity_head_sha256
  AND ((e.signal_kind='VERIFIED_SUSPENSION_INVESTIGATION' AND source_evidence->>'verified_suspension_receipt_sha256'=e.source_receipt_sha256)
  OR (e.signal_kind='VERIFIED_RESERVED_PROVIDER_INVESTIGATION'
   AND source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
   AND source_evidence->>'reserved_provider_investigation_receipt_sha256'=e.source_receipt_sha256
   AND source_evidence->>'qualifier_receipt_sha256'=e.previous_receipt_sha256
   AND source_evidence->>'initial_incident_evidence_sha256'='sha256:'||pg_catalog.encode(pg_catalog.sha256(
    pg_catalog.convert_to((source_evidence->'initial_incident_evidence')::text,'UTF8')),'hex')
   AND source_evidence->>'provider_outcome_verified'='false'
   AND source_evidence->>'provider_nonexecution_verified'='false'
   AND EXISTS(SELECT 1 FROM reality_internal.owner_business_original_effect_approvals_v1 b
    WHERE b.packet_id=source_claim_id AND b.owner_id=e.owner_id AND b.shift_id=e.shift_id
     AND b.original_work_id=e.original_work_id AND b.source_ref=e.source_ref
     AND b.authority_state='PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY'
     AND b.provider_attempt_scope=source_evidence->'provider_scope'
     AND b.provider_reservation_binding=source_evidence->'provider_reservation_binding')))
  AND source_evidence->>'replay_authorized'='false'
  AND source_evidence->>'new_attempt_authorized'='false'
  AND evidence_sha256='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(source_evidence::text,'UTF8')),'hex')
 FOR UPDATE;
 IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','SUSPENSION_INVESTIGATION_RECEIPT_UNVERIFIED','execution_authorized',false);END IF;
 proof:=pg_catalog.jsonb_build_object('owner_id',i.owner_id,'incident_id',i.incident_id,
  'evidence_sha256',i.evidence_sha256,'model_response_id',i.model_response_id,
  'assigned_employee',i.assigned_employee,'reviewer',i.independent_reviewer,
  'diagnosis',i.diagnosis,'proposed_upgrade',i.proposed_upgrade,
  'required_independent_test',i.independent_test_requirement,'limitations',i.limitations,
  'new_original_jobs_created',0,'installation_authorized',false);
 computed:='sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(proof::text,'UTF8')),'hex');
 IF computed IS DISTINCT FROM p_receipt_sha256 THEN RETURN pg_catalog.jsonb_build_object('status','SUSPENSION_INVESTIGATION_RECEIPT_HASH_MISMATCH','execution_authorized',false);END IF;
 UPDATE reality_internal.final_loop_resume_events_v1 SET state='SHADOW_OBSERVED',observed_at=pg_catalog.clock_timestamp()
 WHERE event_id=p_event_id AND state='SHADOW_PENDING' AND governed_wake_worker_run_id=p_worker_run_id;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'SUSPENSION_INVESTIGATION_OBSERVATION_CAS_FAILED';END IF;
 RETURN pg_catalog.jsonb_build_object('status','SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK',
  'event_id',p_event_id,'incident_id',p_incident_id,'worker_run_id',p_worker_run_id,
  'investigation_receipt_sha256',computed,'continuity_revision',e.continuity_revision,
  'previous_attempt_budget_preserved',true,'replay_authorized',false,'new_attempt_authorized',false,
  'execution_authorized',false,'original_job_completed',false,'installation_authorized',false,'production_changed',false);
END $function$
;
REVOKE ALL ON FUNCTION public.reality_observe_final_loop_suspension_investigation_v1(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reality_observe_final_loop_suspension_investigation_v1(uuid,uuid,uuid,uuid,text) TO service_role;
CREATE OR REPLACE FUNCTION reality_internal.watch_governed_wake_outbox_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE stalled reality_internal.governed_execution_wake_outbox_v1%rowtype;
        count_stalled integer:=0;
BEGIN
 -- Existing watchdog observes only expired reserved-provider worker leases.
 -- No provider mutation or new scheduled execution is introduced.
 BEGIN
  PERFORM reality_internal.reconcile_expired_provider_worker_v1(
   l.claim_id,l.claimed_at,l.lease_expires_at,l.released_at)
  FROM reality_internal.governed_preview_shift_worker_leases_v1 l
  WHERE l.worker_key='preview-governed-employee-shift-worker'
   AND l.released_at IS NULL AND l.lease_expires_at<=pg_catalog.clock_timestamp()
  FOR UPDATE OF l SKIP LOCKED;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'EXPIRED_PROVIDER_RESERVATION_RECONCILIATION_PENDING';
 END;
 -- The existing watchdog may requalify a durable evidence demand after
 -- expiry. It never issues a provider operation or resets a consumed event.
 BEGIN
  PERFORM reality_internal.notify_final_loop_governed_trigger_v1(d.shift_id)
  FROM (SELECT DISTINCT i.shift_id FROM reality_internal.owner_shift_continuity_incidents_v1 i
   WHERE i.kind='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'
    AND (i.source_evidence->>'blocker_code'='FINAL_LOOP_RESERVED_PROVIDER_OUTCOME_RECONCILIATION_REQUIRED'
     OR (i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 a
       WHERE a.owner_id=i.owner_id AND a.shift_id=i.shift_id AND a.state='CLAIMED_ONCE'
        AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
        AND a.runtime_scope->>'diagnostic_only'='true'
        AND a.runtime_scope->>'diagnostic_incident_id'=i.incident_id::text
        AND a.runtime_scope->>'diagnostic_evidence_sha256'=i.evidence_sha256
        AND a.provider_alias_observed_at>=a.claimed_at
        AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
        AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
         WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at))))
    AND i.phase IN ('DETECTED','INVESTIGATION_RECORDED_NEEDS_INDEPENDENT_PROOF')
    AND NOT EXISTS(SELECT 1 FROM reality_internal.shift_continuity_independent_reviews_v1 r WHERE r.incident_id=i.incident_id)
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1 l
     WHERE l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
     AND l.lease_expires_at>pg_catalog.clock_timestamp())) d;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'RESERVED_PROVIDER_INVESTIGATION_WAKE_PENDING_DURABLE_EVIDENCE_RETAINED';
 END;
 -- Reuse the existing preparation controller for a durably observed interruption.
 BEGIN
  IF pg_catalog.to_regprocedure('reality_internal.notify_benchmark_diagnostic_review_preparation_v1(uuid)') IS NOT NULL THEN
   PERFORM reality_internal.notify_benchmark_diagnostic_review_preparation_v1(a.request_id)
   FROM reality_internal.governed_worker_release_approvals_v1 a
   WHERE a.state='CLAIMED_ONCE' AND a.capability_key='REQUALIFY_EXISTING_CONTINUITY_SOURCE'
    AND a.runtime_scope->>'diagnostic_only'='true' AND a.provider_alias_observed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM reality_internal.governed_worker_release_approvals_v1 newer
     WHERE newer.scheduled_alias=a.scheduled_alias AND newer.provider_alias_observed_at>a.provider_alias_observed_at)
    AND EXISTS(SELECT 1 FROM reality_internal.owner_shift_continuity_incidents_v1 i
     WHERE i.owner_id=a.owner_id AND i.shift_id=a.shift_id AND i.phase='DETECTED'
      AND i.source_evidence->>'blocker_code'='LEASE_EXPIRED_UNSETTLED'
      AND i.source_evidence->'interrupted_operation_receipt'->>'release_claim_id'=a.claim_id::text);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'INTERRUPTION_PREPARATION_PENDING_DURABLE_EVIDENCE_RETAINED SQLSTATE=%',SQLSTATE;
 END;
 FOR stalled IN SELECT * FROM reality_internal.governed_execution_wake_outbox_v1
 WHERE wake_state IN ('WORKER_ALIVE','GOVERNANCE_READY','EXECUTING')
   AND dispatch_lease_expires_at<clock_timestamp()
 FOR UPDATE SKIP LOCKED LOOP
  UPDATE reality_internal.governed_execution_wake_outbox_v1
  SET wake_state='ESCALATED',updated_at=clock_timestamp()
  WHERE approval_id=stalled.approval_id;
  INSERT INTO reality_internal.governed_execution_wake_events_v1
   (approval_id,dispatch_fence,wake_state,detail)
  VALUES(stalled.approval_id,stalled.dispatch_fence,'ESCALATED',
   jsonb_build_object('reason','SIGNED_WORKER_STALLED_EFFECTS_UNKNOWN',
    'automatic_execution_retry',false));
  count_stalled:=count_stalled+1;
 END LOOP;
 IF EXISTS (SELECT 1 FROM reality_internal.governed_execution_wake_outbox_v1
   WHERE (wake_state IN ('WAKE_PENDING','RETRY_PENDING')
      AND next_attempt_at<=now())
    OR (wake_state IN ('DISPATCH_CLAIMED','DISPATCH_ACCEPTED')
      AND dispatch_lease_expires_at<=now())) THEN
  BEGIN
   PERFORM reality_internal.send_governed_wake_hint_v1('watchdog');
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'REALITY_WAKE_WATCHDOG_NOTIFICATION_FAILED_RETRY_PERSISTED';
  END;
  RETURN 'WAKE_HINT_REQUESTED_STALLED_'||count_stalled;
 END IF;
 IF count_stalled>0 THEN RETURN 'STALE_WORKERS_ESCALATED_'||count_stalled; END IF;
 RETURN 'NO_WAKE_DUE';
END $function$
;
COMMIT;
