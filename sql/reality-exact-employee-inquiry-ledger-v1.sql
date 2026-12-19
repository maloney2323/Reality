-- Draft internal Continuity Ledger receipt. Not an event issuer, a model
-- lease, or a public RPC. Only a future exact signed inquiry transaction may
-- call the append routine after rechecking evidence and delegation under lock.
-- Separate from legacy inquiry records that can feed original-work admission.
CREATE TABLE IF NOT EXISTS reality_internal.exact_employee_inquiry_decisions_v1 (
 event_id uuid PRIMARY KEY,
 event_scope jsonb NOT NULL CHECK (jsonb_typeof(event_scope)='object'),
 writer_run_id uuid NOT NULL,
 claim_id uuid NOT NULL UNIQUE,
 basis_sha256 text NOT NULL CHECK (basis_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 decision_sha256 text NOT NULL CHECK (decision_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 decision jsonb NOT NULL CHECK (jsonb_typeof(decision)='object'),
 receipt_sha256 text NOT NULL UNIQUE CHECK (receipt_sha256 ~ '^sha256:[a-f0-9]{64}$'),
 recorded_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp()
);
ALTER TABLE reality_internal.exact_employee_inquiry_decisions_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.exact_employee_inquiry_decisions_v1 FROM public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION reality_internal.append_exact_employee_inquiry_decision_v1(
 p_scope jsonb,p_claim_id uuid,p_basis_sha256 text,p_decision_text text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO '' AS $fn$
DECLARE
 v_scope jsonb;
 v_decision jsonb;
 v_receipt jsonb;
 v_receipt_sha text;
 v_decision_sha text;
 v_event uuid;
 v_run uuid;
BEGIN
 IF jsonb_typeof(p_scope) IS DISTINCT FROM 'object' OR p_claim_id IS NULL
    OR COALESCE(p_basis_sha256,'') !~ '^sha256:[a-f0-9]{64}$'
    OR COALESCE(octet_length(p_decision_text),0) NOT BETWEEN 2 AND 6000 THEN
  RAISE EXCEPTION 'EXACT_INQUIRY_RECEIPT_INPUT_INVALID';
 END IF;
 v_event:=(p_scope->>'event_id')::uuid;
 v_run:=(p_scope->>'worker_run_id')::uuid;
 IF v_event IS NULL OR v_run IS NULL OR (p_scope->>'owner_id')::uuid IS NULL
    OR (p_scope->>'shift_id')::uuid IS NULL
    OR COALESCE(p_scope->>'continuity_revision','') !~ '^[1-9][0-9]{0,15}$'
    OR COALESCE(p_scope->>'continuity_head_sha256','') !~ '^sha256:[a-f0-9]{64}$'
    OR COALESCE(p_scope->>'source_receipt_sha256','') !~ '^sha256:[a-f0-9]{64}$'
    OR length(COALESCE(p_scope->>'employee','')) NOT BETWEEN 1 AND 100
    OR length(COALESCE(p_scope->>'original_work_id','')) NOT BETWEEN 1 AND 240
    OR length(COALESCE(p_scope->>'source_ref','')) NOT BETWEEN 1 AND 1024
    OR (SELECT count(*) FROM jsonb_object_keys(p_scope))<>10 THEN
  RAISE EXCEPTION 'EXACT_INQUIRY_RECEIPT_SCOPE_INVALID';
 END IF;
 v_decision:=p_decision_text::jsonb;
 IF jsonb_typeof(v_decision) IS DISTINCT FROM 'object'
    OR NOT (v_decision ?& ARRAY['mode','reason','next_step','evidence_ids'])
    OR (SELECT count(*) FROM jsonb_object_keys(v_decision))<>4
    OR COALESCE(v_decision->>'mode','') NOT IN ('suggest','defer')
    OR jsonb_typeof(v_decision->'reason') IS DISTINCT FROM 'string'
    OR length(v_decision->>'reason') NOT BETWEEN 1 AND 440
    OR jsonb_typeof(v_decision->'next_step') IS DISTINCT FROM 'string'
    OR (CASE WHEN v_decision->>'mode'='defer' THEN v_decision->>'next_step'<>''
         ELSE length(v_decision->>'next_step') NOT BETWEEN 1 AND 360 END)
    OR jsonb_typeof(v_decision->'evidence_ids') IS DISTINCT FROM 'array' THEN
  RAISE EXCEPTION 'EXACT_INQUIRY_RECEIPT_DECISION_INVALID';
 END IF;
 IF jsonb_array_length(v_decision->'evidence_ids') NOT BETWEEN 1 AND 4 OR
    (SELECT count(DISTINCT id) FROM jsonb_array_elements_text(v_decision->'evidence_ids') AS ids(id))
     <>jsonb_array_length(v_decision->'evidence_ids') OR
    EXISTS (SELECT 1 FROM jsonb_array_elements_text(v_decision->'evidence_ids') AS ids(id)
        WHERE id !~ '^(objective|evidence_[1-8])$') OR
    NOT EXISTS (SELECT 1 FROM jsonb_array_elements_text(v_decision->'evidence_ids') AS ids(id)
        WHERE id ~ '^evidence_[1-8]$') THEN
  RAISE EXCEPTION 'EXACT_INQUIRY_RECEIPT_CITATIONS_INVALID';
 END IF;
 v_scope:=p_scope-'worker_run_id';
 v_decision_sha:='sha256:'||encode(sha256(convert_to(p_decision_text,'UTF8')),'hex');
 v_receipt:=p_scope||jsonb_build_object('claim_id',p_claim_id,
  'basis_sha256',p_basis_sha256,'decision_sha256',v_decision_sha,'decision',v_decision,
  'mode',v_decision->>'mode','status','EXACT_EMPLOYEE_INQUIRY_DURABLY_RECORDED',
  'execution_authorized',false,'installation_authorized',false,'external_actions_authorized',false,
  'production_changed',false);
 v_receipt_sha:='sha256:'||encode(sha256(convert_to(v_receipt::text,'UTF8')),'hex');
 INSERT INTO reality_internal.exact_employee_inquiry_decisions_v1(
  event_id,event_scope,writer_run_id,claim_id,basis_sha256,decision_sha256,decision,receipt_sha256)
 VALUES(v_event,v_scope,v_run,p_claim_id,p_basis_sha256,v_decision_sha,v_decision,v_receipt_sha)
 ON CONFLICT(event_id) DO NOTHING;
 IF NOT FOUND THEN
  RETURN jsonb_build_object('status','EXACT_INQUIRY_ALREADY_RECORDED');
 END IF;
 RETURN v_receipt||jsonb_build_object('receipt_sha256',v_receipt_sha);
END $fn$;

CREATE OR REPLACE FUNCTION reality_internal.read_exact_employee_inquiry_decision_v1(p_scope jsonb)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO '' AS $fn$
 SELECT p_scope||jsonb_build_object(
  'status','EXACT_EMPLOYEE_INQUIRY_LEDGER_READBACK','model_inquiry_authorized',false,
  'execution_authorized',false,'installation_authorized',false,'external_actions_authorized',false,
  'production_changed',false,
  'recorded_receipt',d.event_scope||jsonb_build_object(
   'worker_run_id',d.writer_run_id,'claim_id',d.claim_id,'basis_sha256',d.basis_sha256,
   'decision_sha256',d.decision_sha256,'decision',d.decision,'receipt_sha256',d.receipt_sha256,
   'mode',d.decision->>'mode','status','EXACT_EMPLOYEE_INQUIRY_DURABLY_RECORDED',
   'execution_authorized',false,'installation_authorized',false,'external_actions_authorized',false,
   'production_changed',false))
 FROM reality_internal.exact_employee_inquiry_decisions_v1 AS d
 WHERE d.event_id=(p_scope->>'event_id')::uuid
   AND (p_scope->>'worker_run_id')::uuid IS NOT NULL
   AND d.event_scope=p_scope-'worker_run_id'
$fn$;

REVOKE ALL ON FUNCTION reality_internal.append_exact_employee_inquiry_decision_v1(jsonb,uuid,text,text)
 FROM public,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION reality_internal.read_exact_employee_inquiry_decision_v1(jsonb)
 FROM public,anon,authenticated,service_role;
