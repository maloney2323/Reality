BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'FUNDED_WORK_CONTINUATION_ISOLATE_REQUIRED'; END IF;
END $guard$;

-- Complete an existing exact evidence checkpoint under the already funded
-- batch. This adds no independent or external source grant and makes no
-- change to the old isolated GitHub or individually funded reasoning lane.
CREATE FUNCTION public.reality_claim_funded_work_member_continuation_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text,
 p_event uuid,p_evidence text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $member$
DECLARE
 w jsonb; m jsonb; a jsonb; page_id text; questions jsonb; expiry timestamptz; at_time timestamptz;
 v reality_internal.external_universe_inquiry_v1%ROWTYPE;
 t uuid;
BEGIN
 IF p_event IS NULL OR coalesce(p_evidence,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 w:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);
 IF w->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE' THEN RETURN NULL; END IF;
 t:=(w->>'trial_id')::uuid;
 IF t=p_event THEN RETURN NULL; END IF;
 m:=reality_internal.read_isolate_backlog_member_scope_v1(p_owner,p_inventory,p_deployment,p_approval,p_event,p_evidence,NULL);
 IF m->>'status' IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE'
 OR m->>'original_event_id' IS DISTINCT FROM p_event::text
 OR m->>'evidence_receipt_sha256' IS DISTINCT FROM p_evidence THEN RETURN NULL; END IF;

 -- Native archive order is the same order used to construct checked
 -- collective evidence pages. No model text becomes a read locator.
 SELECT 'evidence_'||(((q.ord-1)/16)+1)::text INTO page_id
 FROM reality_internal.isolate_work_exact_archive_receipt_v1 ar
 CROSS JOIN LATERAL jsonb_array_elements(ar.archived_members) WITH ORDINALITY q(x,ord)
 WHERE (ar.owner_id,ar.inventory_sha256,ar.deployment_id,ar.approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
 AND q.x->>'disposition' IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
 AND ('sha256:'||encode(sha256(convert_to(q.x->>'source_identity','UTF8')),'hex'))=m->>'member_sha256';
 IF page_id IS NULL THEN RETURN NULL; END IF;
 SELECT a0.result->'advisory' INTO a FROM reality_internal.isolate_work_collective_advisory_v1 a0
 WHERE a0.trial_id=t AND a0.result->>'status'='COLLECTIVE_INDEX_ADVISORY_UNVERIFIED' FOR SHARE NOWAIT;
 IF a->>'mode' IS DISTINCT FROM 'suggest' OR jsonb_typeof(a->'inquiry_questions') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 SELECT jsonb_agg(q.x- 'evidence_ids' ORDER BY q.ord) INTO questions
 FROM jsonb_array_elements(a->'inquiry_questions') WITH ORDINALITY q(x,ord) WHERE q.x->'evidence_ids' ? page_id;
 IF questions IS NULL OR jsonb_array_length(questions)>4 OR octet_length(questions::text)>4000 THEN RETURN NULL; END IF;

 PERFORM pg_advisory_xact_lock(hashtextextended('exact-employee-inquiry:'||p_event::text,0));
 SELECT * INTO v FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=p_event FOR UPDATE NOWAIT;
 IF NOT FOUND OR v.receipt IS NOT NULL OR v.claim_id IS NULL
 OR v.exact_evidence_checkpoint->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
 OR v.exact_evidence_checkpoint->>'evidence_receipt_sha256' IS DISTINCT FROM p_evidence
 OR v.exact_evidence_checkpoint->>'snapshot_sha256' IS DISTINCT FROM v.snapshot_sha256
 OR coalesce(v.snapshot_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT least(l.expires_at,c.expires_at,s.expires_at) INTO expiry
 FROM reality_internal.isolate_ppf_openai_trial_v1 l
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
  ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_evidence) s ON true
 WHERE l.trial_id=t AND l.revoked_at IS NULL AND c.revoked_at IS NULL;
 at_time:=clock_timestamp();
 IF expiry IS NULL OR expiry<=at_time THEN RETURN NULL; END IF;
 -- Retain the exact same claim ID and response fence on retry.
 IF v.claim_until IS NULL OR v.claim_until<=at_time THEN
  UPDATE reality_internal.external_universe_inquiry_v1
  SET claim_until=least(expiry,at_time+interval '2 minutes') WHERE event_id=p_event
  RETURNING * INTO v;
 END IF;
 IF v.claim_until>expiry THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','EXACT_FUNDED_WORK_MEMBER_CONTINUATION','trial_id',t,
  'owner_id',p_owner,'event_id',p_event,'claim_id',v.claim_id,'evidence_receipt_sha256',p_evidence,
  'snapshot_sha256',v.snapshot_sha256,'collective_questions',questions,'expires_at',v.claim_until,
  'read_only',true,'execution_authorized',false,'independently_verified',false,'new_source_access_authorized',false);
END $member$;
REVOKE ALL ON FUNCTION public.reality_claim_funded_work_member_continuation_v1(uuid,text,text,text,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_claim_funded_work_member_continuation_v1(uuid,text,text,text,text,uuid,text)
 TO service_role;
COMMIT;
