BEGIN;
DO $splice$
DECLARE base text; candidate text; anchor text; hardened text;
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'EXACT_WORK_VERIFIER_ISSUER_SCOPE_SPLICE_REQUIRED';
 END IF;
 base:=pg_get_functiondef('reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)'::regprocedure);
 anchor:=$old$    WHERE x.source_grant_id=allowance_id AND x.revalidation_of_receipt_sha256 IS NULL
  ) THEN RETURN; END IF;$old$;
 hardened:=$new$    WHERE x.source_grant_id=allowance_id AND x.revalidation_of_receipt_sha256 IS NULL
      AND (x.source_system<>'reality-independent-work-review' OR
       reality_internal.is_current_issued_work_verifier_policy_v1(p_owner,a.event_id,allowance_id))
  ) THEN RETURN; END IF;$new$;
 IF strpos(base,'has_current_work_batch_transport_proof_v1')=0
 OR strpos(base,'read_isolate_backlog_member_scope_v1')=0
 OR strpos(base,'reality-qualification')=0
 OR ((length(base)-length(replace(base,anchor,'')))/length(anchor))<>1
 THEN RAISE EXCEPTION 'EXACT_WORK_VERIFIER_ISSUER_SCOPE_SPLICE_REQUIRED'; END IF;
 candidate:=replace(base,anchor,hardened);
 EXECUTE candidate;
END $splice$;
COMMIT;
