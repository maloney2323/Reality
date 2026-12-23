BEGIN;
DO $$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'ISOLATE_REQUIRED'; END IF;
END $$;
CREATE FUNCTION reality_internal.read_exact_signed_work_recovery_review_v1(p_owner uuid,p_inventory text,p_manifest text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE x record; b record; picked int; difference jsonb; invalid int; candidate_count int;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 THEN RETURN NULL; END IF;
 SELECT count(*) INTO candidate_count FROM reality_internal.isolate_work_archive_identity_receipt_v1 r WHERE r.owner_id=p_owner;
 IF candidate_count=0 THEN RETURN jsonb_build_object('status','NO_SIGNED_RECOVERY'); END IF;
 -- The currently supported recovery lane has one held original. Ambiguous
 -- history is not grounds to guess which investigation the owner is approving.
 IF candidate_count<>1 THEN RETURN NULL; END IF;
 SELECT r.receipt_sha256,r.approval_sha256,r.signed_response,prior.opaque_members,prior.finding_count,
  h.manifest_sha256 as prior_manifest,h.revalidation_scope_draft,h.recorded_at
 INTO x FROM reality_internal.isolate_work_archive_identity_receipt_v1 r
 JOIN reality_internal.isolate_work_exact_archive_holds_v1 h USING(owner_id,inventory_sha256,deployment_id,approval_sha256)
 JOIN reality_internal.isolate_work_backlog_baseline_v1 prior
 ON (prior.owner_id,prior.source_inventory_sha256,prior.manifest_sha256)=(h.owner_id,h.inventory_sha256,h.manifest_sha256)
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
 ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256,c.manifest_sha256)
  =(h.owner_id,h.inventory_sha256,h.deployment_id,h.approval_sha256,h.manifest_sha256)
 WHERE r.owner_id=p_owner AND c.revoked_at IS NULL FOR SHARE OF r,h,c;
 IF NOT FOUND OR x.revalidation_scope_draft->>'identity_receipt_sha256' IS DISTINCT FROM x.receipt_sha256
 OR x.revalidation_scope_draft->'member_hashes' IS DISTINCT FROM x.signed_response#>'{payload,changed_ids}'
 OR jsonb_typeof(x.revalidation_scope_draft->'member_hashes') IS DISTINCT FROM 'array'
 OR p_manifest=x.prior_manifest THEN RETURN NULL; END IF;
 SELECT opaque_members,finding_count,captured_at INTO b FROM reality_internal.isolate_work_backlog_baseline_v1
 WHERE owner_id=p_owner AND source_inventory_sha256=p_inventory AND manifest_sha256=p_manifest FOR SHARE;
 IF NOT FOUND OR b.finding_count<>x.finding_count OR b.captured_at<=x.recorded_at THEN RETURN NULL; END IF;
 IF b.finding_count<>(SELECT count(DISTINCT a->>0) FROM jsonb_array_elements(b.opaque_members) a)
 OR x.finding_count<>(SELECT count(DISTINCT a->>0) FROM jsonb_array_elements(x.opaque_members) a) THEN RETURN NULL; END IF;
 SELECT count(*),count(*) FILTER(WHERE (a->>2,a->>3,a->>4) IS DISTINCT FROM (z->>2,z->>3,z->>4)),
  coalesce(jsonb_agg(a->>0 ORDER BY a->>0) FILTER(WHERE a->>1 IS DISTINCT FROM z->>1),'[]'::jsonb)
 INTO picked,invalid,difference
 FROM jsonb_array_elements(x.opaque_members) a JOIN jsonb_array_elements(b.opaque_members) z ON a->>0=z->>0;
 IF picked<>x.finding_count OR invalid<>0 OR jsonb_array_length(difference)<>jsonb_array_length(x.revalidation_scope_draft->'member_hashes')
 OR NOT difference @> (x.revalidation_scope_draft->'member_hashes') THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','EXACT_SIGNED_RECOVERY_REVIEW','identity_receipt_sha256',x.receipt_sha256,
 'original_approval_sha256',x.approval_sha256,'changed_count',jsonb_array_length(difference),
 'execution_authorized',false);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_signed_work_recovery_review_v1(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

DO $guard_drift$ BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.reality_isolate_work_batch_funded_consent_v1(uuid,text,text,text,integer,text,text)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM '3932c39a96fd77a6742e8d4459d80fd481a2b8b800e2ec45775888902c538fe4' THEN RAISE EXCEPTION 'FUNDED_CONSENT_SOURCE_CHANGED'; END IF;
END $guard_drift$;
CREATE OR REPLACE FUNCTION public.reality_isolate_work_batch_funded_consent_v1(p_owner uuid, p_deployment text, p_session text, p_action text, p_cap_cents integer, p_fingerprint text, p_capability_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v jsonb; a jsonb; recovery jsonb; fp text; t timestamptz:=clock_timestamp(); deadline timestamptz; lease uuid;
 c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 old reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 b reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR coalesce(p_action,'') NOT IN ('prepare','approve') OR p_cap_cents IS NULL OR p_cap_cents NOT BETWEEN 1 AND 10000
 OR coalesce(p_capability_sha256,'')!~'^sha256:[a-f0-9]{64}$' OR (p_action='prepare' AND p_fingerprint IS NOT NULL)
 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 v:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'read',NULL);
 IF v->>'status'='BACKLOG_READ_ONLY_CONSENT_RECORDED' AND p_action='approve' THEN
  SELECT w0.* INTO old FROM reality_internal.isolate_work_batch_funded_v1 w0
  JOIN reality_internal.isolate_ppf_openai_trial_v1 l ON l.trial_id=w0.trial_id
  WHERE w0.owner_id=p_owner AND w0.deployment_id=p_deployment AND w0.approval_sha256=v->>'receipt'
   AND w0.review_sha256=p_fingerprint AND w0.cap_cents=p_cap_cents AND w0.capability_sha256=p_capability_sha256
   AND l.expires_at>t AND l.revoked_at IS NULL FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT expires_at INTO deadline FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE trial_id=old.trial_id;
  RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',old.cap_cents,'trial_id',old.trial_id,
   'approval_receipt_sha256',old.approval_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
 END IF;
 IF v->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_REVIEW_READY' THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND deployment_id=p_deployment AND inventory_sha256=v->>'inventory_sha256'
 AND revoked_at IS NULL AND bound_at<=t AND expires_at>t FOR SHARE NOWAIT;
 IF NOT FOUND OR v->'finding_count' IS DISTINCT FROM '128'::jsonb THEN RETURN NULL; END IF;
 recovery:=reality_internal.read_exact_signed_work_recovery_review_v1(p_owner,b.inventory_sha256,b.manifest_sha256);
 IF recovery IS NULL OR (recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' AND p_cap_cents<>100) THEN RETURN NULL; END IF;
 deadline:=least((v->>'binding_expires_at')::timestamptz,b.bound_at+interval '30 minutes');
 IF deadline IS NULL OR deadline<=t THEN RETURN NULL; END IF;
 fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('work-batch-funded-review-v1',
   p_owner,p_deployment,p_session,v->>'scope_fingerprint',b.inventory_sha256,b.manifest_sha256,v->'finding_count',
   extract(epoch FROM deadline),p_cap_cents,p_capability_sha256,'gpt-5.4-2026-03-05',
   'up-to-30-minutes','exact-work-universe-only','no-job-or-execution-authority')::text,'UTF8')),'hex');
 IF recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' THEN
  fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('signed-exact-work-recovery-review-v1',fp,
    recovery->>'identity_receipt_sha256',recovery->>'original_approval_sha256')::text,'UTF8')),'hex');
 END IF;
 IF p_action='prepare' THEN RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_REVIEW_READY',
  'cap_cents',p_cap_cents,'cap_usd',p_cap_cents::numeric/100,'currency','USD','approval_fingerprint',fp,'expires_at',deadline,
  'finding_count',128,'manifest_sha256',b.manifest_sha256,'inventory_sha256',b.inventory_sha256,'recovery',CASE WHEN recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' THEN recovery-'original_approval_sha256'-'identity_receipt_sha256' ELSE NULL END,'model_spend_authorized',false,'execution_authorized',false); END IF;
 IF p_fingerprint IS DISTINCT FROM fp THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('reality:existing-isolate-ppf-shared-budget-v1',0));
 BEGIN
  a:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'approve',v->>'scope_fingerprint');
  IF a->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_CONSENT_RECORDED' THEN RETURN NULL; END IF;
  SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=p_owner
   AND deployment_id=p_deployment AND approval_receipt_sha256=a->>'receipt' AND revoked_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE SQLSTATE 'P7001'; END IF;
  IF deadline>c.expires_at OR deadline<=t THEN RAISE SQLSTATE 'P7001'; END IF;
  lease:=gen_random_uuid();
  -- Write the exact owner-approved Work binding first so the trial guard can
  -- check it. Both records and their foreign key still commit atomically.
  SET CONSTRAINTS reality_internal.isolate_work_batch_funded_v1_trial_id_fkey DEFERRED;
  INSERT INTO reality_internal.isolate_work_batch_funded_v1 VALUES(p_owner,c.inventory_sha256,p_deployment,
   c.approval_receipt_sha256,fp,p_capability_sha256,lease,p_cap_cents,0);
  INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at)
  VALUES(lease,p_owner,p_deployment,p_capability_sha256,t,deadline);
  SET CONSTRAINTS reality_internal.isolate_work_batch_funded_v1_trial_id_fkey IMMEDIATE;
 EXCEPTION WHEN exclusion_violation OR unique_violation OR SQLSTATE 'P7001' THEN RETURN NULL;
 END;
 RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',p_cap_cents,'trial_id',lease,
  'approval_receipt_sha256',c.approval_receipt_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
END $function$;
COMMIT;
