-- Draft-only: reuse the signed preview worker, pg_net and lease release.
-- No release is authorized or activated by installing this file.
BEGIN;

CREATE OR REPLACE FUNCTION reality_internal.queue_exact_employee_inquiry_v1(p_event_id uuid)
RETURNS bigint LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $$
DECLARE d record; a record; token text; bypass text; req bigint;
BEGIN
 IF current_user<>'postgres' THEN RETURN NULL; END IF;
 -- Same lease as every signed preview wake. A busy worker's release drains
 -- the same stored envelope rather than making a new event.
 PERFORM 1 FROM reality_internal.governed_preview_shift_worker_leases_v1
 WHERE worker_key='preview-governed-employee-shift-worker'
  AND lease_expires_at>clock_timestamp();
 IF FOUND THEN RETURN NULL; END IF;
 SELECT x.* INTO d FROM reality_internal.exact_employee_inquiry_deliveries_v1 x
 WHERE x.event_id=p_event_id AND x.qualifier_event_id IS NOT NULL
  AND x.queued_request_id IS NULL AND x.expires_at>clock_timestamp()
 FOR UPDATE OF x SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT r.* INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=r.shift_id AND s.owner_id=r.owner_id
 JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=r.owner_id
 JOIN reality_internal.final_loop_resume_events_v1 e ON e.event_id=d.qualifier_event_id
 JOIN reality_internal.owner_continuity_qualification_routes_v1 q
  ON q.owner_id=e.owner_id AND q.source_ref=e.source_ref AND q.original_work_id=e.original_work_id
 WHERE r.claim_id=d.release_claim_id AND r.state='CLAIMED_ONCE' AND r.release_sha=d.release_sha
  AND r.capability_key='EMPLOYEE_INQUIRY_EVIDENCE_ONLY'
  AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
  AND r.runtime_scope->>'independent_qualification_branch_verified'='true'
  AND r.runtime_scope->>'independent_gateway_ci_verified'='true'
  AND r.runtime_scope->>'exact_runtime_database_contract_verified'='true'
  AND r.runtime_scope->>'child_execution_enabled'='false'
  AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND r.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
  AND r.approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND r.owner_id::text=d.event_scope->>'owner_id' AND r.shift_id::text=d.event_scope->>'shift_id'
  AND s.plan_fingerprint=d.plan_fingerprint AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp()
  AND g.enabled AND g.expires_at>clock_timestamp()
  AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  AND (g.daily_date IS DISTINCT FROM current_date OR g.daily_reserved<g.max_daily_inquiries)
  AND q.reconciliation_receipt_sha256=e.source_receipt_sha256;
 IF NOT FOUND OR NOT reality_internal.lock_exact_employee_inquiry_basis_v1(d.event_scope) THEN RETURN NULL; END IF;
 SELECT max(decrypted_secret) FILTER (WHERE name='reality_riley_preview_worker_token_20261107'),
        max(decrypted_secret) FILTER (WHERE name='reality_riley_preview_vercel_bypass_20261107')
 INTO token,bypass FROM vault.decrypted_secrets
 WHERE name IN ('reality_riley_preview_worker_token_20261107','reality_riley_preview_vercel_bypass_20261107');
 IF token IS NULL OR token !~ '^[a-f0-9]{64}$' OR bypass IS NULL OR length(bypass)<10 THEN RETURN NULL; END IF;
 -- Clear only an idle cooldown, never a held lease.
 UPDATE reality_internal.governed_preview_shift_worker_leases_v1 SET next_wake_at=clock_timestamp()
 WHERE worker_key='preview-governed-employee-shift-worker' AND lease_expires_at<=clock_timestamp();
 IF EXISTS(SELECT 1 FROM reality_internal.governed_preview_shift_worker_leases_v1
  WHERE worker_key='preview-governed-employee-shift-worker' AND lease_expires_at>clock_timestamp()) THEN
  RETURN NULL;
 END IF;
 req:=net.http_post(url:='https://'||a.scheduled_alias||'/api/reality/governed-employee-shift-worker',
  body:='{}'::jsonb,headers:=jsonb_build_object(
   'Authorization','Bearer '||token,'x-vercel-protection-bypass',bypass,
   'Content-Type','application/json','x-reality-governed-owner-id',d.event_scope->>'owner_id',
   'x-reality-governed-shift-id',d.event_scope->>'shift_id','x-reality-governed-plan-fingerprint',d.plan_fingerprint,
   'x-reality-governed-event-id',d.event_id::text,'x-reality-governed-wake-nonce',d.nonce::text,
   'x-reality-governed-wake-kind','EMPLOYEE_INQUIRY','x-reality-governed-release-sha',d.release_sha),
  timeout_milliseconds:=45000);
 IF req IS NULL OR req<1 THEN RAISE EXCEPTION 'EXACT_EMPLOYEE_INQUIRY_QUEUE_UNVERIFIED'; END IF;
 UPDATE reality_internal.exact_employee_inquiry_deliveries_v1 SET queued_request_id=req WHERE event_id=d.event_id;
 RETURN req;
END $$;
REVOKE ALL ON FUNCTION reality_internal.queue_exact_employee_inquiry_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.stage_exact_employee_inquiry_from_qualifier_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $$
DECLARE b jsonb:=NEW.reconciliation_snapshot; e record; a record; v_id uuid;
 objective text; observation text; prior_observation text; prior_gates jsonb;
BEGIN
 -- The shared API role can update a shadow route. Only the existing
 -- postgres-owned independent qualifier may turn its write into an inquiry.
 IF current_user<>'postgres'
  OR NEW.reconciliation_receipt_sha256 IS NULL
  OR NEW.reconciliation_receipt_sha256 IS NOT DISTINCT FROM OLD.reconciliation_receipt_sha256
  OR NEW.reconciliation_receipt_sha256 IS DISTINCT FROM
    'sha256:'||encode(sha256(convert_to(b::text,'UTF8')),'hex')
  OR NEW.intake_family IS DISTINCT FROM 'SIGNED_SHIFT_SOURCE'
  OR b->>'schema' IS DISTINCT FROM 'reality-governed-qualifier-cross-layer-proof-v1'
  OR b->>'owner_id' IS DISTINCT FROM NEW.owner_id::text
  OR b->>'source_ref' IS DISTINCT FROM NEW.source_ref
  OR b->>'original_candidate_work_id' IS DISTINCT FROM NEW.original_work_id
  OR b->>'source_proof_bound' IS DISTINCT FROM 'true'
  OR b->>'lineage_packet_found' IS DISTINCT FROM 'true'
  OR b->>'original_final_receipt_verified' IS DISTINCT FROM 'false'
  OR b->>'execution_authorized' IS DISTINCT FROM 'false'
  OR b->>'production_changed' IS DISTINCT FROM 'false'
  OR NEW.reconciliation_checked_at IS NULL
  OR NEW.reconciliation_checked_at NOT BETWEEN clock_timestamp()-interval '10 minutes' AND clock_timestamp()+interval '1 minute'
 THEN RETURN NEW; END IF;
 -- Reuse the same exact event that the existing trusted reconciliation
 -- trigger creates. Never repurpose that event as the worker's authority.
 SELECT ev.*,c.unresolved_proof_gates AS prior_unresolved_gates INTO e FROM reality_internal.final_loop_resume_events_v1 ev
 JOIN reality_internal.final_loop_resume_conditions_v1 c
  ON c.owner_id=ev.owner_id AND c.shift_id=ev.shift_id AND c.original_work_id=ev.original_work_id
  AND c.source_ref=ev.source_ref AND c.condition_kind=ev.signal_kind
  AND c.subscribed_receipt_sha256=ev.previous_receipt_sha256
  AND c.continuity_head_sha256=ev.continuity_head_sha256 AND c.continuity_revision=ev.continuity_revision
 WHERE ev.owner_id=NEW.owner_id AND ev.shift_id::text=b->>'shift_id'
  AND ev.original_work_id=NEW.original_work_id AND ev.source_ref=NEW.source_ref
  AND ev.signal_kind='QUALIFIER_PROOF_CHANGED' AND ev.source_receipt_sha256=NEW.reconciliation_receipt_sha256
  AND ev.created_at>=NEW.reconciliation_checked_at-interval '1 second'
  AND c.state IN ('SUSPENDED','SHADOW_SIGNALED')
 FOR SHARE OF c;
 IF NOT FOUND THEN RETURN NEW; END IF;
 SELECT r.*,s.plan_fingerprint AS exact_plan,s.planned_end_at,g.expires_at AS delegation_expires_at
 INTO a FROM reality_internal.governed_worker_release_approvals_v1 r
 JOIN reality_internal.governed_employee_shifts_v1 s ON s.shift_id=r.shift_id AND s.owner_id=r.owner_id
 JOIN reality_internal.owner_routine_delegations_v1 g ON g.owner_id=r.owner_id
 WHERE r.owner_id=e.owner_id AND r.shift_id=e.shift_id AND r.state='CLAIMED_ONCE'
  AND r.capability_key='EMPLOYEE_INQUIRY_EVIDENCE_ONLY'
  AND r.runtime_scope->>'target_environment'='CANONICAL_BENCHMARK_PREVIEW'
  AND r.runtime_scope->>'independent_qualification_branch_verified'='true'
  AND r.runtime_scope->>'independent_gateway_ci_verified'='true'
  AND r.runtime_scope->>'exact_runtime_database_contract_verified'='true'
  AND r.runtime_scope->>'original_work_id'=e.original_work_id AND r.runtime_scope->>'source_ref'=e.source_ref
  AND r.runtime_scope->>'plan_fingerprint'=s.plan_fingerprint
  AND length(coalesce(r.runtime_scope->>'employee','')) BETWEEN 1 AND 100
  AND r.scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app'
  AND r.runtime_scope->>'child_execution_enabled'='false'
  AND r.runtime_scope->>'parent_delivery_enabled'='false'
  AND r.runtime_scope->>'production_changed'='false'
  AND r.approval_receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'
  AND r.provider_alias_observed_at>=r.claimed_at
  AND r.provider_alias_observed_deployment_id=r.runtime_scope->>'target_deployment_id'
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp()
  AND g.enabled AND g.expires_at>clock_timestamp() AND g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
  AND (g.daily_date IS DISTINCT FROM current_date OR g.daily_reserved<g.max_daily_inquiries)
 ORDER BY r.provider_alias_observed_at DESC,r.claim_id LIMIT 1;
 IF NOT FOUND THEN RETURN NEW; END IF;
 objective:='Assess whether the new independently reconciled evidence materially changes what is worth investigating for the existing obligation. Do not authorize or perform work.';
 -- Only receipt-bound fields; never feed a suggested action as the answer.
 observation:=jsonb_build_object('kind','CURRENT_INDEPENDENT_QUALIFIER_OBSERVATION',
  'current_qualifier_receipt',e.source_receipt_sha256,'observed_at',NEW.reconciliation_checked_at,
  'source',NEW.source_ref,'source_head',b->'source_head_sha','unsatisfied_gates',b->'unsatisfied_gates',
  'expected_acceptance_contract_sha256',CASE
    WHEN b->>'expected_acceptance_contract_sha256'~'^sha256:[a-f0-9]{64}$'
    THEN b->>'expected_acceptance_contract_sha256' ELSE NULL END,
  'original_claim_admitted',b->'original_claim_admitted','original_final_receipt_verified',false)::text;
 -- Carry the actual earlier evidence from the already-locked subscription.
 -- A former proof gap is neither a present gap nor a verified historical failure.
 prior_gates:=e.prior_unresolved_gates;
 prior_observation:=jsonb_build_object('kind','PAST_SUBSCRIBED_QUALIFIER_EVIDENCE',
  'subscribed_receipt',e.previous_receipt_sha256,
  'continuity_revision',e.continuity_revision,
  'source',NEW.source_ref,
  'unresolved_gates',CASE WHEN jsonb_typeof(prior_gates)='array' AND length(prior_gates::text)<=1200
   THEN prior_gates ELSE NULL END,
  'proves_job_failed',false,'proves_job_completed',false)::text;
 IF length(observation)>1800 OR length(prior_observation)>1800 THEN RETURN NEW; END IF;
 v_id:=gen_random_uuid();
 INSERT INTO reality_internal.exact_employee_inquiry_deliveries_v1(
  event_id,nonce,release_sha,plan_fingerprint,event_scope,basis_rows_text,expires_at,qualifier_event_id,release_claim_id)
 VALUES(v_id,gen_random_uuid(),a.release_sha,a.exact_plan,jsonb_build_object(
   'event_id',v_id,'owner_id',e.owner_id,'shift_id',e.shift_id,'original_work_id',e.original_work_id,
   'employee',a.runtime_scope->>'employee','source_ref',e.source_ref,'continuity_revision',e.continuity_revision,
   'continuity_head_sha256',e.continuity_head_sha256,'source_receipt_sha256',e.previous_receipt_sha256),
   '[{"id":"objective","observation":'||to_json(objective)::text||
    '},{"id":"evidence_1","observation":'||to_json(observation)::text||
    '},{"id":"evidence_2","observation":'||to_json(prior_observation)::text||'}]',
   least(a.planned_end_at,a.delegation_expires_at,clock_timestamp()+interval '10 minutes'),e.event_id,a.claim_id)
 ON CONFLICT(qualifier_event_id) DO NOTHING RETURNING event_id INTO v_id;
 IF v_id IS NOT NULL THEN
  BEGIN
   PERFORM reality_internal.queue_exact_employee_inquiry_v1(v_id);
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'EXACT_EMPLOYEE_INQUIRY_ENVELOPE_RETAINED_TRANSPORT_UNCONFIRMED';
  END;
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION reality_internal.stage_exact_employee_inquiry_from_qualifier_v1() FROM PUBLIC,anon,authenticated,service_role;
-- PostgreSQL runs same-kind triggers in name order; the existing qualifier
-- trigger must create the exact source event before this trigger reads it.
DROP TRIGGER IF EXISTS zz_exact_employee_inquiry_on_qualifier_v1 ON reality_internal.owner_continuity_qualification_routes_v1;
CREATE TRIGGER zz_exact_employee_inquiry_on_qualifier_v1 AFTER UPDATE OF reconciliation_receipt_sha256
 ON reality_internal.owner_continuity_qualification_routes_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.stage_exact_employee_inquiry_from_qualifier_v1();

CREATE OR REPLACE FUNCTION reality_internal.drain_exact_employee_inquiry_after_lease_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
DECLARE v_event uuid;
BEGIN
 IF NEW.worker_key IS DISTINCT FROM 'preview-governed-employee-shift-worker'
  OR NEW.released_at IS NULL OR NEW.released_at IS NOT DISTINCT FROM OLD.released_at
 THEN RETURN NEW; END IF;
 FOR v_event IN SELECT event_id FROM reality_internal.exact_employee_inquiry_deliveries_v1
  WHERE qualifier_event_id IS NOT NULL AND queued_request_id IS NULL AND expires_at>clock_timestamp()
  ORDER BY expires_at,event_id LIMIT 8
 LOOP
  EXIT WHEN reality_internal.queue_exact_employee_inquiry_v1(v_event) IS NOT NULL;
 END LOOP;
 RETURN NEW;
EXCEPTION WHEN OTHERS THEN
 RAISE WARNING 'EXACT_EMPLOYEE_INQUIRY_ENVELOPE_RETAINED_TRANSPORT_UNCONFIRMED';
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION reality_internal.drain_exact_employee_inquiry_after_lease_v1() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS zz_exact_employee_inquiry_on_worker_release_v1 ON reality_internal.governed_preview_shift_worker_leases_v1;
CREATE TRIGGER zz_exact_employee_inquiry_on_worker_release_v1 AFTER UPDATE OF released_at
 ON reality_internal.governed_preview_shift_worker_leases_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.drain_exact_employee_inquiry_after_lease_v1();
COMMIT;
