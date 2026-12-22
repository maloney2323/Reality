-- Add the isolated exact-original receipt handoff only after importing
-- the independently qualified terminal-return reader. No shift or wake is
-- created, and no installed effect or provider call is ever retried here.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR pg_catalog.to_regprocedure('reality_internal.read_exact_general_original_return_for_qualification_v1(uuid,uuid,text,text)') IS NULL
  OR pg_catalog.to_regprocedure('public.reality_reconcile_exact_shift_original_receipt_v1(uuid,text)') IS NOT NULL
  OR encode(sha256(convert_to(pg_get_functiondef('reality_internal.on_final_loop_governed_wake_v1()'::regprocedure),'UTF8')),'hex')
   IS DISTINCT FROM '6e60ff54a3b5f86aeccf62f69a34810e95e626dae15cddc37f133d4265e56b6e'
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_CONTINUATION_BASELINE_NOT_READY'; END IF;
END $guard$;

CREATE FUNCTION reality_internal.reconcile_isolate_shift_receipt_v1(p_shift_id uuid,p_original_work_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $next$
DECLARE sh record; claim reality_internal.governed_employee_original_claims_v1%ROWTYPE;
  r jsonb; f record; at_time timestamptz:=clock_timestamp(); ret uuid; held jsonb; newly boolean:=false;
BEGIN
 IF current_user NOT IN ('service_role','postgres') THEN RAISE EXCEPTION 'SHIFT_MULTI_JOB_RECEIPT_SERVICE_ROLE_REQUIRED'; END IF;
 held:=jsonb_build_object('status','NO_INDEPENDENT_ORIGINAL_RECEIPT_YET','shift_id',p_shift_id,
   'original_work_id',p_original_work_id,'installation_authorized',false,'execution_authorized',false,
   'replay_authorized',false,'production_changed',false,'same_shift_continuation_eligible',false);
 IF p_shift_id IS NULL OR coalesce(p_original_work_id,'')!~'^work:[a-f0-9]{32}$'
   OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN held; END IF;
 SELECT * INTO sh FROM reality_internal.governed_employee_shifts_v1 WHERE shift_id=p_shift_id
  AND status IN ('RUNNING','AWAITING_EXACT_ORIGINAL_WORK') AND closed_at IS NULL
  AND authorized_at<=at_time AND planned_start_at<=at_time AND planned_end_at>at_time FOR SHARE;
 IF NOT FOUND THEN RETURN held; END IF;
 PERFORM 1 FROM reality_internal.governed_employee_completion_warrants_v1 w WHERE w.shift_id=p_shift_id FOR SHARE;
 IF EXISTS(SELECT FROM reality_internal.governed_employee_completion_warrants_v1 w
  WHERE w.shift_id=p_shift_id AND (w.owner_id IS DISTINCT FROM sh.owner_id OR w.plan_fingerprint IS DISTINCT FROM sh.plan_fingerprint
  OR w.state IS DISTINCT FROM 'ACTIVE' OR w.settled_at IS NOT NULL)) THEN RETURN held; END IF;
 SELECT * INTO claim FROM reality_internal.governed_employee_original_claims_v1
 WHERE shift_id=p_shift_id AND original_work_id=p_original_work_id AND owner_id=sh.owner_id FOR UPDATE;
 IF NOT FOUND THEN RETURN held; END IF;

 r:=reality_internal.read_exact_general_original_return_for_qualification_v1(claim.owner_id,claim.shift_id,
  claim.original_work_id,claim.source_ref);
 IF NOT coalesce(r @> jsonb_build_object(
  'status','VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  'receipt_kind','INDEPENDENT_GENERAL_ORIGINAL_FINAL_RECEIPT','owner_id',claim.owner_id,'shift_id',claim.shift_id,
  'original_work_id',claim.original_work_id,'source_ref',claim.source_ref,'source_proof_sha256',claim.source_proof_sha256,
  'read_only',true,'execution_authorized',false,'replay_authorized',false,'production_changed',false),false)
 OR coalesce(r->>'universe_return_event_id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 OR coalesce(r->>'final_receipt_id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 OR coalesce(r->>'final_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(r#>>'{verified_experience_anchor,stored_learning,learning_delta,learning_delta_hash}','')!~'^[a-f0-9]{64}$'
 OR r#>>'{verified_experience_anchor,return_event_id}' IS DISTINCT FROM r->>'universe_return_event_id'
 OR r#>>'{verified_experience_anchor,parent_settlement_receipt_id}' IS DISTINCT FROM r->>'final_receipt_id'
 THEN RETURN held; END IF;
 ret:=(r->>'universe_return_event_id')::uuid;
 SELECT * INTO f FROM reality_internal.governed_original_independent_final_receipts_v1
 WHERE receipt_id=(r->>'final_receipt_id')::uuid AND owner_id=claim.owner_id AND shift_id=claim.shift_id
  AND original_work_id=claim.original_work_id AND source_ref=claim.source_ref
  AND source_proof_sha256=claim.source_proof_sha256 AND final_evidence_sha256=r->>'final_receipt_sha256'
  AND recorded_at>=claim.created_at AND outcome='SUCCEEDED' AND production_changed=false;
 IF NOT FOUND OR sh.planned_end_at<=clock_timestamp() THEN RETURN held; END IF;
 IF claim.phase='RECEIPT_INDEPENDENTLY_RECONCILED' THEN
  IF claim.independent_receipt_event_id IS DISTINCT FROM ret THEN RETURN held; END IF;
 ELSE
  UPDATE reality_internal.governed_employee_original_claims_v1
   SET phase='RECEIPT_INDEPENDENTLY_RECONCILED',independent_receipt_event_id=ret,updated_at=clock_timestamp()
   WHERE shift_id=claim.shift_id AND original_work_id=claim.original_work_id AND claim_id=claim.claim_id
   AND independent_receipt_event_id IS NULL;
  IF NOT FOUND THEN RETURN held; END IF;
  newly:=true;
 END IF;
 RETURN held||jsonb_build_object('status','EXACT_ORIGINAL_RECEIPT_INDEPENDENTLY_RECONCILED',
  'settlement_event_id',ret,'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
  'same_shift_continuation_eligible',true,'receipt_recorded_now',newly,'shift_finished',false,'permission_granted',false);
END $next$;
REVOKE ALL ON FUNCTION reality_internal.reconcile_isolate_shift_receipt_v1(uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION reality_internal.reconcile_isolate_shift_receipt_v1(uuid,text) TO service_role;
CREATE FUNCTION public.reality_reconcile_exact_shift_original_receipt_v1(p_shift_id uuid,p_original_work_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $rpc$
BEGIN
 IF current_user<>'service_role' THEN RAISE EXCEPTION 'SHIFT_MULTI_JOB_RECEIPT_SERVICE_ROLE_REQUIRED'; END IF;
 RETURN reality_internal.reconcile_isolate_shift_receipt_v1(p_shift_id,p_original_work_id);
END $rpc$;
REVOKE ALL ON FUNCTION public.reality_reconcile_exact_shift_original_receipt_v1(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_exact_shift_original_receipt_v1(uuid,text) TO service_role;
CREATE OR REPLACE FUNCTION reality_internal.on_final_loop_governed_wake_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE witness record; settled jsonb; fired boolean:=false;
BEGIN
 IF TG_TABLE_NAME='governed_employee_completion_warrants_v1' THEN
  UPDATE reality_internal.governed_employee_completion_warrants_v1
   SET governed_start_requested_at=pg_catalog.clock_timestamp() WHERE shift_id=NEW.shift_id;
 ELSIF TG_TABLE_NAME='final_loop_resume_events_v1' THEN
  UPDATE reality_internal.final_loop_resume_events_v1
   SET governed_wake_requested_at=pg_catalog.clock_timestamp() WHERE event_id=NEW.event_id;
 END IF;
 -- Notification failures must not roll back durable authorization or evidence.
 BEGIN
  IF TG_TABLE_NAME='governed_preview_shift_worker_leases_v1' THEN
   IF NEW.released_at IS NOT NULL AND OLD.released_at IS DISTINCT FROM NEW.released_at THEN
    FOR witness IN
     SELECT DISTINCT ev.shift_id,ev.original_work_id
     FROM reality_internal.governed_signed_worker_release_wakes_v1 w
     JOIN reality_internal.signed_worker_actual_runs_v1 r ON r.run_id=w.worker_run_id
     JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.governed_wake_worker_run_id=r.run_id
      AND ev.owner_id=w.owner_id AND ev.shift_id=w.shift_id
      AND ev.release_continuation_claim_id=w.release_claim_id
     JOIN LATERAL reality_internal.read_exact_general_original_return_for_qualification_v1(
       ev.owner_id,ev.shift_id,ev.original_work_id,ev.source_ref) AS ret(proof) ON true
     WHERE w.worker_lease_id=NEW.claim_id
      AND 'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'=ANY(w.registered_capabilities)
      AND ev.signal_next_action='VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL' AND ev.state='SHADOW_OBSERVED'
      AND r.status='COMPLETED' AND r.finished_at IS NOT NULL AND r.finished_at<=NEW.released_at
      AND ret.proof->>'status'='VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION'
      AND ret.proof#>>'{verified_experience,independent_verifier_worker_run_id}'=r.run_id::text
    LOOP
     settled:=reality_internal.reconcile_isolate_shift_receipt_v1(witness.shift_id,witness.original_work_id);
     IF settled->'same_shift_continuation_eligible'='true'::jsonb THEN
      IF settled->'receipt_recorded_now'='true'::jsonb THEN
       PERFORM reality_internal.notify_final_loop_governed_trigger_v1(witness.shift_id);
      END IF;
      fired:=true;
     END IF;
    END LOOP;
    IF NOT fired THEN PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NULL); END IF;
   END IF;
  ELSE
   PERFORM reality_internal.notify_final_loop_governed_trigger_v1(NEW.shift_id);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'GOVERNED_WAKE_NOT_QUEUED_DURABLE_STATE_RETAINED';
 END;
 RETURN NEW;
END $function$;
COMMIT;

 OR r#>>'{verified_experience_anchor,return_event_id}' IS DISTINCT FROM r->>'universe_return_event_id'
 OR r#>>'{verified_experience_anchor,parent_settlement_receipt_id}' IS DISTINCT FROM r->>'final_receipt_id'
 THEN RETURN held; END IF;
 ret:=(r->>'universe_return_event_id')::uuid;
 SELECT * INTO f FROM reality_internal.governed_original_independent_final_receipts_v1
 WHERE receipt_id=(r->>'final_receipt_id')::uuid AND owner_id=claim.owner_id AND shift_id=claim.shift_id
  AND original_work_id=claim.original_work_id AND source_ref=claim.source_ref
  AND source_proof_sha256=claim.source_proof_sha256 AND final_evidence_sha256=r->>'final_receipt_sha256'
  AND recorded_at>=claim.created_at AND outcome='SUCCEEDED' AND production_changed=false;
 IF NOT FOUND OR sh.planned_end_at<=clock_timestamp() THEN RETURN held; END IF;
 IF claim.phase='RECEIPT_INDEPENDENTLY_RECONCILED' THEN
  IF claim.independent_receipt_event_id IS DISTINCT FROM ret THEN RETURN held; END IF;
 ELSE
  UPDATE reality_internal.governed_employee_original_claims_v1
   SET phase='RECEIPT_INDEPENDENTLY_RECONCILED',independent_receipt_event_id=ret,updated_at=clock_timestamp()
   WHERE shift_id=claim.shift_id AND original_work_id=claim.original_work_id AND claim_id=claim.claim_id
   AND independent_receipt_event_id IS NULL;
  IF NOT FOUND THEN RETURN held; END IF;
 END IF;
 RETURN held||jsonb_build_object('status','EXACT_ORIGINAL_RECEIPT_INDEPENDENTLY_RECONCILED',
  'settlement_event_id',ret,'final_receipt_id',f.receipt_id,'final_receipt_sha256',f.final_evidence_sha256,
  'same_shift_continuation_eligible',true,'shift_finished',false,'permission_granted',false);
END $next$;
REVOKE ALL ON FUNCTION public.reality_reconcile_exact_shift_original_receipt_v1(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_reconcile_exact_shift_original_receipt_v1(uuid,text) TO service_role;
COMMIT;
