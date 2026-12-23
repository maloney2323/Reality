-- Keep legacy standing delegates for legacy targets. A genuine Work batch
-- approves individual read-only scopes, never a standing source delegation.
BEGIN;
DO $work_verifier$
DECLARE f regprocedure; base text; candidate text; before_work text; after_work text;
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regclass('reality_internal.isolate_work_batch_transport_proof_v1') IS NULL
 THEN RAISE EXCEPTION 'EXACT_WORK_VERIFIER_PREREQUISITES_REQUIRED'; END IF;

 f:='reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)'::regprocedure;
 base:=pg_get_functiondef(f);
 before_work:=$old$  SELECT d.expires_at INTO delegation_until FROM reality_internal.owner_routine_delegations_v1 d
   WHERE d.owner_id=p_owner AND d.enabled AND d.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'
    AND d.activated_at=original_scope.grant_activated_at AND d.expires_at>clock_timestamp()
   FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN; END IF;$old$;
 after_work:=$new$  -- The original exact source scope already checks the actual archived batch
  -- receipt, approved deployment, and current signed transport. The explicit
  -- member and independent allowance are also checked below.
  delegation_until:=original_scope.expires_at;$new$;
 candidate:=replace(base,before_work,after_work);
 IF candidate=base OR strpos(base,'has_current_work_batch_transport_proof_v1')=0
  OR strpos(base,'read_isolate_backlog_member_scope_v1')=0
  OR strpos(base,'isolate_external_outcome_verifier_v1')=0
 THEN RAISE EXCEPTION 'EXACT_WORK_VERIFIER_SCOPE_SPLICE_NOT_CONFIRMED'; END IF;
 EXECUTE candidate;

 f:='reality_internal.read_external_outcome_verification_target_v1(uuid,uuid,text)'::regprocedure;
 base:=pg_get_functiondef(f);
 IF encode(sha256(convert_to(base,'UTF8')),'hex') IS DISTINCT FROM
 '9d7705e53a2547f4b89f840f3725e1c125bfa5433701ef305ec4fb22e68db420'
 THEN RAISE EXCEPTION 'EXACT_WORK_VERIFIER_TARGET_BASELINE_CHANGED'; END IF;
 before_work:=$old$  ELSE EXISTS (
   SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g WHERE g.owner_id=a.owner_id$old$;
 after_work:=$new$  WHEN a.source_provider='reality-qualification' AND
   pg_catalog.starts_with(a.source_ref,'provider:reality-qualification:') THEN
   -- The mandatory lateral read above derives the Work target only after
   -- the exact approved batch, source, separate allowance and verifier binding.
   true
  ELSE EXISTS (
   SELECT 1 FROM reality_internal.owner_routine_delegations_v1 g WHERE g.owner_id=a.owner_id$new$;
 candidate:=replace(base,before_work,after_work);
 IF candidate=base THEN RAISE EXCEPTION 'EXACT_WORK_VERIFIER_TARGET_SPLICE_NOT_CONFIRMED'; END IF;
 EXECUTE candidate;
END $work_verifier$;
COMMIT;
