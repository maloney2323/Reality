-- Dedicated event envelope on the existing signed worker transport.
-- Only a trusted DB-owned producer may stage an envelope. The worker
-- credential cannot create, edit, or enumerate staged deliveries.
CREATE TABLE IF NOT EXISTS reality_internal.exact_employee_inquiry_deliveries_v1 (
 event_id uuid PRIMARY KEY,
 nonce uuid NOT NULL UNIQUE,
 release_sha text NOT NULL CHECK(release_sha ~ '^[a-f0-9]{40}$'),
 plan_fingerprint text NOT NULL CHECK(plan_fingerprint ~ '^sha256:[a-f0-9]{64}$'),
 event_scope jsonb NOT NULL CHECK(jsonb_typeof(event_scope)='object'),
 basis_rows_text text NOT NULL CHECK(octet_length(basis_rows_text) BETWEEN 2 AND 80000),
 expires_at timestamptz NOT NULL,
 CHECK(event_scope->>'event_id' IS NOT DISTINCT FROM event_id::text),
 CHECK(NOT event_scope ? 'worker_run_id')
);
ALTER TABLE reality_internal.exact_employee_inquiry_deliveries_v1
 ADD COLUMN IF NOT EXISTS qualifier_event_id uuid UNIQUE,
 ADD COLUMN IF NOT EXISTS release_claim_id uuid,
 ADD COLUMN IF NOT EXISTS queued_request_id bigint;
ALTER TABLE reality_internal.exact_employee_inquiry_deliveries_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.exact_employee_inquiry_deliveries_v1 FROM public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_deliver_exact_employee_inquiry_v1(
 p_phase text,p_owner_id uuid,p_shift_id uuid,p_event_id uuid,p_nonce uuid,
 p_release_sha text,p_plan_fingerprint text,p_worker_run_id uuid,p_lease_id uuid,
 p_claim_id uuid DEFAULT NULL,p_basis_sha256 text DEFAULT NULL,p_decision_text text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE
 d reality_internal.exact_employee_inquiry_deliveries_v1%ROWTYPE;
 c reality_internal.exact_employee_inquiry_claims_v1%ROWTYPE;
 g reality_internal.owner_routine_delegations_v1%ROWTYPE;
 v_scope jsonb; v_rows jsonb; v_basis text; v_obs jsonb;
 v_no constant jsonb:='{"status":"EXACT_EMPLOYEE_INQUIRY_DELIVERY_WITHHELD","execution_authorized":false,"installation_authorized":false,"external_actions_authorized":false,"production_changed":false}';
BEGIN
 IF COALESCE(p_phase,'') NOT IN ('claim','read','record') THEN RETURN v_no; END IF;
 -- Bind the delivery to the exact deployment, request, active shift and
 -- current worker lease. A generic maintenance wake has no such envelope.
 PERFORM 1
 FROM reality_internal.governed_employee_shifts_v1 s
 JOIN reality_internal.governed_preview_shift_worker_leases_v1 l ON l.claim_id=p_lease_id
 JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=p_worker_run_id
 WHERE s.owner_id=p_owner_id AND s.shift_id=p_shift_id AND s.plan_fingerprint=p_plan_fingerprint
  AND s.authorized_at IS NOT NULL AND s.closed_at IS NULL
  AND s.planned_start_at<=clock_timestamp() AND s.planned_end_at>clock_timestamp()
  AND s.status IN ('QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK')
  AND l.worker_key='preview-governed-employee-shift-worker' AND l.released_at IS NULL
  AND l.lease_expires_at>clock_timestamp() AND r.status='STARTED' AND r.finished_at IS NULL
  AND r.started_at>=l.claimed_at
 FOR SHARE OF s,l,r;
 IF NOT FOUND THEN RETURN v_no; END IF;
 SELECT * INTO d FROM reality_internal.exact_employee_inquiry_deliveries_v1 x
 WHERE x.event_id=p_event_id AND x.nonce=p_nonce AND x.release_sha=p_release_sha
  AND x.plan_fingerprint=p_plan_fingerprint AND x.expires_at>clock_timestamp()
  AND x.event_scope->>'owner_id'=p_owner_id::text AND x.event_scope->>'shift_id'=p_shift_id::text
 FOR SHARE OF x;
 IF NOT FOUND THEN RETURN v_no; END IF;
 IF d.qualifier_event_id IS NOT NULL THEN
  -- Newer source evidence and superseded releases invalidate even an
  -- otherwise correct signed envelope. Lock authoritative rows through write.
  PERFORM 1 FROM reality_internal.final_loop_resume_events_v1 e
  JOIN reality_internal.owner_continuity_qualification_routes_v1 q
    ON q.owner_id=e.owner_id AND q.source_ref=e.source_ref AND q.original_work_id=e.original_work_id
  JOIN reality_internal.governed_worker_release_approvals_v1 a
    ON a.claim_id=d.release_claim_id AND a.owner_id=e.owner_id AND a.shift_id=e.shift_id
  WHERE e.event_id=d.qualifier_event_id AND e.owner_id=p_owner_id AND e.shift_id=p_shift_id
   AND d.queued_request_id>0 AND q.reconciliation_receipt_sha256=e.source_receipt_sha256
   AND a.state='CLAIMED_ONCE' AND a.release_sha=d.release_sha
   AND a.capability_key='EMPLOYEE_INQUIRY_EVIDENCE_ONLY'
   AND a.provider_alias_observed_deployment_id=a.runtime_scope->>'target_deployment_id'
   AND a.provider_alias_observed_at>=a.claimed_at
  FOR SHARE OF e,q,a;
  IF NOT FOUND THEN RETURN v_no; END IF;
 END IF;
 v_scope:=d.event_scope||jsonb_build_object('worker_run_id',p_worker_run_id);
 -- Use the same lock order as the delegation gate: grant before revision.
 SELECT * INTO g FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=p_owner_id FOR UPDATE;
 IF NOT FOUND OR NOT g.enabled OR g.expires_at<=clock_timestamp()
    OR g.scope<>'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' THEN RETURN v_no; END IF;
 IF NOT reality_internal.lock_exact_employee_inquiry_basis_v1(v_scope) THEN RETURN v_no; END IF;
 IF p_phase='claim' THEN
  RETURN reality_internal.claim_exact_employee_inquiry_delegation_v1(v_scope,'EMPLOYEE_INQUIRY_EVIDENCE_ONLY');
 END IF;
 SELECT * INTO c FROM reality_internal.exact_employee_inquiry_claims_v1
 WHERE event_id=p_event_id AND claim_id=p_claim_id AND worker_run_id=p_worker_run_id
 AND event_scope=d.event_scope AND lease_until>clock_timestamp()
 AND delegation_activated_at=g.activated_at;
 IF NOT FOUND THEN RETURN v_no; END IF;
 v_rows:=d.basis_rows_text::jsonb;
 IF jsonb_typeof(v_rows) IS DISTINCT FROM 'array' THEN RETURN v_no; END IF;
 IF jsonb_array_length(v_rows) NOT BETWEEN 2 AND 9 OR v_rows->0->>'id' IS DISTINCT FROM 'objective'
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_rows) WITH ORDINALITY AS q(row_value,n)
  WHERE n>1 AND row_value->>'id' IS DISTINCT FROM 'evidence_'||(n-1)::text)
 THEN RETURN v_no; END IF;
 IF p_phase='record' THEN
  v_basis:='sha256:'||encode(sha256(convert_to(d.basis_rows_text,'UTF8')),'hex');
  RETURN reality_internal.record_exact_employee_inquiry_under_delegation_v1(
   v_scope,p_claim_id,p_basis_sha256,v_basis,p_decision_text);
 END IF;
 SELECT jsonb_agg(v_scope||jsonb_build_object('observation',row_value->>'observation') ORDER BY n)
 INTO v_obs FROM jsonb_array_elements(v_rows) WITH ORDINALITY AS q(row_value,n) WHERE n>1;
 RETURN v_scope||v_no||jsonb_build_object('status','EXACT_EMPLOYEE_INQUIRY_EVIDENCE_CURRENT',
  'claim_id',p_claim_id,'model_inquiry_authorized',true,
  'objective',v_rows->0->>'observation','observations',v_obs);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_deliver_exact_employee_inquiry_v1(text,uuid,uuid,uuid,uuid,text,text,uuid,uuid,uuid,text,text)
 FROM public,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_deliver_exact_employee_inquiry_v1(text,uuid,uuid,uuid,uuid,text,text,uuid,uuid,uuid,text,text)
 TO service_role;
