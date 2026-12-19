-- Internal transaction helpers, not worker RPCs. The caller must authenticate
-- the dedicated inquiry delivery and obtain current exact source/evidence in
-- this transaction. No general shift or maintenance event grants inquiry.
CREATE TABLE IF NOT EXISTS reality_internal.exact_employee_inquiry_claims_v1 (
 event_id uuid PRIMARY KEY,
 event_scope jsonb NOT NULL,
 worker_run_id uuid NOT NULL,
 claim_id uuid NOT NULL UNIQUE DEFAULT pg_catalog.gen_random_uuid(),
 delegation_activated_at timestamptz NOT NULL,
 lease_until timestamptz NOT NULL
);
ALTER TABLE reality_internal.exact_employee_inquiry_claims_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.exact_employee_inquiry_claims_v1 FROM public,anon,authenticated,service_role;

-- Use the source-bound Continuity subscription, not a worker-supplied
-- revision comparison. Evidence lookup is not authorization: only a separate
-- authenticated inquiry delivery can enter the delegation boundary.
CREATE OR REPLACE FUNCTION reality_internal.lock_exact_employee_inquiry_basis_v1(p_scope jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
BEGIN
 PERFORM 1 FROM reality_internal.final_loop_resume_conditions_v1 AS c
 WHERE c.shift_id=(p_scope->>'shift_id')::uuid
   AND c.owner_id=(p_scope->>'owner_id')::uuid
   AND c.original_work_id=p_scope->>'original_work_id'
   AND c.source_ref=p_scope->>'source_ref'
   AND c.condition_kind='QUALIFIER_PROOF_CHANGED'
   AND c.state IN ('SUSPENDED','SHADOW_SIGNALED')
   AND c.continuity_revision=(p_scope->>'continuity_revision')::bigint
   AND c.continuity_head_sha256=p_scope->>'continuity_head_sha256'
   AND c.subscribed_receipt_sha256=p_scope->>'source_receipt_sha256'
 FOR SHARE OF c;
 RETURN FOUND;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.lock_exact_employee_inquiry_basis_v1(jsonb)
 FROM public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.claim_exact_employee_inquiry_delegation_v1(
 p_scope jsonb,p_verified_event_kind text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 g reality_internal.owner_routine_delegations_v1%ROWTYPE;
 c reality_internal.exact_employee_inquiry_claims_v1%ROWTYPE;
 v_now timestamptz;
 v_day date;
 v_used int;
 v_readback jsonb;
 v_owner uuid;
 v_event uuid;
 v_run uuid;
 v_no_model constant jsonb:='{"status":"EXACT_INQUIRY_DELEGATION_OR_EVENT_WITHHELD","model_inquiry_authorized":false,"execution_authorized":false,"installation_authorized":false,"external_actions_authorized":false,"production_changed":false}';
BEGIN
 IF p_verified_event_kind IS DISTINCT FROM 'EMPLOYEE_INQUIRY_EVIDENCE_ONLY'
    OR jsonb_typeof(p_scope) IS DISTINCT FROM 'object'
    OR NOT p_scope ?& ARRAY['event_id','owner_id','shift_id','worker_run_id','original_work_id','employee',
      'source_ref','continuity_revision','continuity_head_sha256','source_receipt_sha256']
    OR (SELECT count(*) FROM jsonb_object_keys(p_scope))<>10
    OR (p_scope->>'shift_id')::uuid IS NULL
    OR COALESCE(p_scope->>'continuity_revision','') !~ '^[1-9][0-9]{0,15}$'
    OR COALESCE(p_scope->>'continuity_head_sha256','') !~ '^sha256:[a-f0-9]{64}$'
    OR COALESCE(p_scope->>'source_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
    OR length(COALESCE(p_scope->>'employee','')) NOT BETWEEN 1 AND 100
    OR length(COALESCE(p_scope->>'original_work_id','')) NOT BETWEEN 1 AND 240
    OR length(COALESCE(p_scope->>'source_ref','')) NOT BETWEEN 1 AND 1024
 THEN RETURN v_no_model; END IF;
 v_owner:=(p_scope->>'owner_id')::uuid;
 v_event:=(p_scope->>'event_id')::uuid;
 v_run:=(p_scope->>'worker_run_id')::uuid;
 IF v_owner IS NULL OR v_event IS NULL OR v_run IS NULL THEN RETURN v_no_model; END IF;
 SELECT * INTO g FROM reality_internal.owner_routine_delegations_v1
  WHERE owner_id=v_owner FOR UPDATE;
 v_now:=pg_catalog.clock_timestamp();
 IF NOT FOUND OR NOT g.enabled OR g.expires_at<=v_now
    OR g.scope<>'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1' THEN RETURN v_no_model; END IF;
 IF NOT reality_internal.lock_exact_employee_inquiry_basis_v1(p_scope) THEN RETURN v_no_model; END IF;
 v_readback:=reality_internal.read_exact_employee_inquiry_decision_v1(p_scope);
 IF v_readback IS NOT NULL THEN RETURN v_readback; END IF;
 v_day:=current_date; -- Same daily counter/day boundary as the existing standing grant.
 v_used:=CASE WHEN g.daily_date=v_day THEN g.daily_reserved ELSE 0 END;
 IF v_used>=g.max_daily_inquiries THEN RETURN v_no_model; END IF;
 INSERT INTO reality_internal.exact_employee_inquiry_claims_v1(
  event_id,event_scope,worker_run_id,delegation_activated_at,lease_until)
 VALUES(v_event,p_scope-'worker_run_id',v_run,g.activated_at,
        LEAST(g.expires_at,v_now+interval '3 minutes'))
 ON CONFLICT(event_id) DO NOTHING RETURNING * INTO c;
 IF NOT FOUND THEN RETURN v_no_model; END IF;
 UPDATE reality_internal.owner_routine_delegations_v1
 SET daily_date=v_day,daily_reserved=v_used+1,last_reserved_at=v_now,updated_at=v_now
 WHERE owner_id=v_owner;
 RETURN p_scope||v_no_model||jsonb_build_object('status','EXACT_EMPLOYEE_INQUIRY_LEASED',
  'claim_id',c.claim_id,'model_inquiry_authorized',true);
END $fn$;

-- In addition to comparing the evidence snapshots supplied by the caller,
-- check and lock the native source-bound revision through the receipt write.
CREATE OR REPLACE FUNCTION reality_internal.record_exact_employee_inquiry_under_delegation_v1(
 p_scope jsonb,p_claim_id uuid,p_basis_sha256 text,p_current_basis_sha256 text,p_decision_text text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 g reality_internal.owner_routine_delegations_v1%ROWTYPE;
 c reality_internal.exact_employee_inquiry_claims_v1%ROWTYPE;
 v_now timestamptz;
 v_no_model constant jsonb:='{"status":"EXACT_INQUIRY_WRITE_WITHHELD","execution_authorized":false,"installation_authorized":false,"external_actions_authorized":false,"production_changed":false}';
BEGIN
 IF COALESCE(p_basis_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
    OR p_basis_sha256 IS DISTINCT FROM p_current_basis_sha256 THEN RETURN v_no_model; END IF;
 SELECT * INTO g FROM reality_internal.owner_routine_delegations_v1
 WHERE owner_id=(p_scope->>'owner_id')::uuid FOR UPDATE;
 v_now:=pg_catalog.clock_timestamp();
 IF NOT FOUND OR NOT g.enabled OR g.scope<>'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    OR g.expires_at<=v_now THEN RETURN v_no_model; END IF;
 SELECT * INTO c FROM reality_internal.exact_employee_inquiry_claims_v1
 WHERE event_id=(p_scope->>'event_id')::uuid AND claim_id=p_claim_id
  AND worker_run_id=(p_scope->>'worker_run_id')::uuid
  AND event_scope=p_scope-'worker_run_id' FOR UPDATE;
 IF NOT FOUND OR c.lease_until<=pg_catalog.clock_timestamp()
    OR c.delegation_activated_at IS DISTINCT FROM g.activated_at THEN RETURN v_no_model; END IF;
 IF NOT reality_internal.lock_exact_employee_inquiry_basis_v1(p_scope) THEN RETURN v_no_model; END IF;
 RETURN reality_internal.append_exact_employee_inquiry_decision_v1(p_scope,p_claim_id,p_basis_sha256,p_decision_text);
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.claim_exact_employee_inquiry_delegation_v1(jsonb,text)
 FROM public,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION reality_internal.record_exact_employee_inquiry_under_delegation_v1(jsonb,uuid,text,text,text)
 FROM public,anon,authenticated,service_role;
