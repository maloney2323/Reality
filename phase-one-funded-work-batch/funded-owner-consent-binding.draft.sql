BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR NOT reality_internal.isolated_checkpoint_database_identity_v1()
 THEN RAISE EXCEPTION 'EXACT_DISCOVERY_ISOLATE_ONLY'; END IF;
END $guard$;
ALTER TABLE reality_internal.isolate_work_batch_funded_v1
 ALTER CONSTRAINT isolate_work_batch_funded_v1_trial_id_fkey DEFERRABLE INITIALLY IMMEDIATE;
CREATE OR REPLACE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE consent reality_internal.isolate_github_trial_owner_reviews_v1%ROWTYPE;
 exact_consent reality_internal.isolate_employee_evidence_consent_v1%ROWTYPE;
BEGIN
 IF TG_OP='UPDATE' THEN
  IF (OLD.trial_id,OLD.owner_id,OLD.deployment_id,OLD.capability_sha256,OLD.approved_at,OLD.expires_at)
      IS DISTINCT FROM
     (NEW.trial_id,NEW.owner_id,NEW.deployment_id,NEW.capability_sha256,NEW.approved_at,NEW.expires_at)
    OR (OLD.exact_employee_checkpoint_id,OLD.exact_employee_reasoning_approval_sha256)
      IS DISTINCT FROM (NEW.exact_employee_checkpoint_id,NEW.exact_employee_reasoning_approval_sha256)
    OR (OLD.revoked_at IS NOT NULL AND OLD.revoked_at IS DISTINCT FROM NEW.revoked_at) THEN
   RAISE EXCEPTION 'Existing trial authority is immutable';
  END IF;
  RETURN NEW;
 END IF;
 -- A batch cannot inherit the legacy GitHub or single-observation grant.
 -- Only the existing capped approval function creates this exact Work row.
 IF NEW.exact_employee_checkpoint_id IS NULL AND NEW.exact_employee_reasoning_approval_sha256 IS NULL AND EXISTS (
  SELECT 1
  FROM reality_internal.isolate_work_batch_funded_v1 w
  JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
   USING(owner_id,inventory_sha256,deployment_id)
  WHERE w.trial_id=NEW.trial_id AND w.owner_id=NEW.owner_id AND w.deployment_id=NEW.deployment_id
   AND w.capability_sha256=NEW.capability_sha256 AND w.approval_sha256=c.approval_receipt_sha256
   AND w.cap_cents BETWEEN 1 AND 10000 AND w.reserved_microusd=0
   AND c.revoked_at IS NULL AND c.approved_at>=NEW.approved_at AND c.approved_at<=clock_timestamp()
   AND NEW.approved_at<=clock_timestamp() AND c.expires_at>=NEW.expires_at
   AND NEW.expires_at>clock_timestamp() AND NEW.revoked_at IS NULL
   AND NEW.reserved_microusd=0 AND NEW.reserved_calls=0
   AND NEW.reserved_input_tokens=0 AND NEW.reserved_output_tokens=0
   AND reality_internal.read_current_work_composite_readiness_v1(c.owner_id,c.inventory_sha256,c.deployment_id,c.readiness_sha256)>=NEW.expires_at
  FOR SHARE OF w,c
 ) THEN RETURN NEW; END IF;
 IF NEW.exact_employee_checkpoint_id IS NOT NULL THEN
  SELECT * INTO exact_consent FROM reality_internal.isolate_employee_evidence_consent_v1
  WHERE checkpoint_id=NEW.exact_employee_checkpoint_id AND owner_id=NEW.owner_id AND deployment_id=NEW.deployment_id
   AND withdrawn_at IS NULL AND approved_at IS NOT NULL AND model_trial_id=NEW.trial_id
   AND model_approved_at=NEW.approved_at AND model_approval_receipt_sha256=NEW.exact_employee_reasoning_approval_sha256
   AND model_approval_receipt_sha256 IS DISTINCT FROM approval_receipt_sha256
  FOR SHARE;
  IF NOT FOUND OR NEW.approved_at>clock_timestamp() OR NEW.approved_at<exact_consent.approved_at
    OR exact_consent.expires_at<NEW.expires_at OR NEW.expires_at<=clock_timestamp() OR NEW.revoked_at IS NOT NULL
    OR NEW.reserved_microusd<>0 OR NEW.reserved_calls<>0
    OR NEW.reserved_input_tokens<>0 OR NEW.reserved_output_tokens<>0
  THEN RAISE EXCEPTION 'Exact active Work model approval required'; END IF;
  RETURN NEW;
 END IF;
 -- A concurrent withdrawal serializes with this exact insertion. No authorization
 -- is inherited from named release approval, session state, or an environment flag.
 SELECT * INTO consent FROM reality_internal.isolate_github_trial_owner_reviews_v1
  WHERE trial_id=NEW.trial_id AND owner_id=NEW.owner_id AND deployment_id=NEW.deployment_id
  FOR SHARE;
 IF NOT FOUND OR consent.approval_receipt_sha256 IS NULL OR consent.revoked_at IS NOT NULL
  OR consent.approved_at<>NEW.approved_at OR NEW.approved_at>clock_timestamp()
  OR consent.expires_at<NEW.expires_at OR NEW.expires_at<=clock_timestamp()
  OR NEW.reserved_microusd<>0 OR NEW.reserved_calls<>0
  OR NEW.reserved_input_tokens<>0 OR NEW.reserved_output_tokens<>0 THEN
  RAISE EXCEPTION 'Exact active GitHub trial owner consent required';
 END IF;
 RETURN NEW;
END $function$;
CREATE OR REPLACE FUNCTION public.reality_isolate_work_batch_funded_consent_v1(p_owner uuid, p_deployment text, p_session text, p_action text, p_cap_cents integer, p_fingerprint text, p_capability_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v jsonb; a jsonb; fp text; t timestamptz:=clock_timestamp(); deadline timestamptz; lease uuid;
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
 deadline:=least((v->>'binding_expires_at')::timestamptz,b.bound_at+interval '30 minutes');
 IF deadline IS NULL OR deadline<=t THEN RETURN NULL; END IF;
 fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('work-batch-funded-review-v1',
   p_owner,p_deployment,p_session,v->>'scope_fingerprint',b.inventory_sha256,b.manifest_sha256,v->'finding_count',
   extract(epoch FROM deadline),p_cap_cents,p_capability_sha256,'gpt-5.4-2026-03-05',
   'up-to-30-minutes','exact-work-universe-only','no-job-or-execution-authority')::text,'UTF8')),'hex');
 IF p_action='prepare' THEN RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_REVIEW_READY',
  'cap_cents',p_cap_cents,'cap_usd',p_cap_cents::numeric/100,'currency','USD','approval_fingerprint',fp,'expires_at',deadline,
  'finding_count',128,'manifest_sha256',b.manifest_sha256,'inventory_sha256',b.inventory_sha256,'model_spend_authorized',false,'execution_authorized',false); END IF;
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
