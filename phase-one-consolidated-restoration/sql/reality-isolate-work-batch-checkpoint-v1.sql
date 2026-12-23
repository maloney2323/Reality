-- Extend the existing exact evidence-only checkpoint; never lease a model call.
-- The batch ledger and exact source grant still have to agree on every operation.
BEGIN;
DO $patch$
DECLARE f regprocedure; base text; candidate text; old_body text; new_body text;
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regclass('reality_internal.archived_work_event_approval_v1') IS NULL
 THEN RAISE EXCEPTION 'ISOLATE_WORK_BATCH_CHECKPOINT_PREREQUISITES_REQUIRED'; END IF;

 f:='reality_internal.checkpoint_exact_employee_inquiry_v1(text,jsonb,reality_internal.external_business_observation_outbox_v1,uuid,text,timestamptz,timestamptz)'::regprocedure;
 base:=pg_get_functiondef(f);
 IF encode(sha256(convert_to(base,'UTF8')),'hex') IS DISTINCT FROM
 '84e0d3b896b1fb04ed077a7f978bb39eb011dc178d57fc75b92dce86746c93de'
 THEN RAISE EXCEPTION 'ISOLATE_WORK_CHECKPOINT_BASELINE_CHANGED'; END IF;
 old_body:=$old$ IF NOT FOUND THEN RETURN NULL; END IF;
 -- Serialize first claims too, before checking the inquiry row. Scope share lock is$old$;
 new_body:=$new$ IF NOT FOUND THEN
  -- A pinned batch authorizes read-only evidence intake, not standing model
  -- access. Recover the actual owner receipt; do not fabricate item consent.
  SELECT a.event_id, x.approval_receipt_sha256, least(x.expires_at,s_exp)
    INTO c.checkpoint_id,c.approval_receipt_sha256,c.expires_at
  FROM reality_internal.archived_work_event_approval_v1 link
  JOIN reality_internal.isolate_work_backlog_batch_consent_v1 x
   ON (x.owner_id,x.inventory_sha256,x.deployment_id,x.approval_receipt_sha256)=
      (link.owner_id,link.inventory_sha256,link.deployment_id,link.approval_receipt_sha256)
  WHERE link.event_id=a.event_id AND link.owner_id=a.owner_id
   AND reality_internal.read_isolate_backlog_member_scope_v1(
     a.owner_id,link.inventory_sha256,link.deployment_id,link.approval_receipt_sha256,
     a.event_id,a.evidence_receipt_sha256,NULL)->>'status'='CURRENT_BACKLOG_MEMBER_SCOPE'
  FOR SHARE OF link,x NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
 END IF;
 -- Serialize first claims too, before checking the inquiry row. Scope share lock is$new$;
 candidate:=replace(base,old_body,new_body);
 IF candidate=base THEN RAISE EXCEPTION 'ISOLATE_WORK_CHECKPOINT_SPLICE_NOT_FOUND'; END IF;
 EXECUTE candidate;

 f:='reality_internal.external_universe_inquiry_v1(text,jsonb)'::regprocedure;
 base:=pg_get_functiondef(f);
 IF encode(sha256(convert_to(base,'UTF8')),'hex') IS DISTINCT FROM
 '87191fb9839aabcbf8219f7fc1b66e1c3b4a7f470e429ded301ccf42a38a6d99'
 THEN RAISE EXCEPTION 'ISOLATE_WORK_UNIVERSE_BASELINE_CHANGED'; END IF;
 old_body:=$old$ IF anchor.source_provider='reality-employee-work' AND EXISTS(
   SELECT FROM reality_internal.isolate_employee_evidence_consent_v1 WHERE evidence_event_id=id)
 THEN$old$;
 new_body:=$new$ IF anchor.source_provider='reality-employee-work' AND (EXISTS(
   SELECT FROM reality_internal.isolate_employee_evidence_consent_v1 WHERE evidence_event_id=id)
   OR EXISTS(SELECT FROM reality_internal.archived_work_event_approval_v1 WHERE event_id=id))
 THEN$new$;
 candidate:=replace(base,old_body,new_body);
 IF candidate=base THEN RAISE EXCEPTION 'ISOLATE_WORK_UNIVERSE_SPLICE_NOT_FOUND'; END IF;
 EXECUTE candidate;
END $patch$;
COMMIT;
