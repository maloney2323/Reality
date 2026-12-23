-- Passive isolate migration. This creates no approval, policy row, provider
-- credential, notice, verifier permission, execution, or receipt of outcome.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regprocedure('reality_internal.has_current_work_batch_transport_proof_v1(uuid,text,text,text)') IS NULL
 OR to_regprocedure('extensions.hmac(bytea,bytea,text)') IS NULL
 THEN RAISE EXCEPTION 'EXACT_WORK_VERIFIER_ISSUER_PREREQUISITES_REQUIRED'; END IF;
END $guard$;

-- A trusted operator registers a genuine, separately controlled Work review
-- source in this private table only after verifying its transport and semantic
-- review contract. The exact commitment must be the readiness digest that
-- the existing owner-visible batch fingerprint and approved receipt bind.
-- No generic CI-success adapter may authorize qualification for Work.
CREATE TABLE reality_internal.isolate_work_independent_source_policy_v1(
 owner_id uuid NOT NULL, inventory_sha256 text NOT NULL, deployment_id text NOT NULL,
 manifest_sha256 text NOT NULL, readiness_sha256 text NOT NULL,
 source_ref text NOT NULL CHECK(source_ref~'^provider:reality-independent-work-review:[0-9a-f]{64}$'),
 verifier_key_id uuid NOT NULL, probe_receipt_sha256 text NOT NULL CHECK(probe_receipt_sha256~'^sha256:[0-9a-f]{64}$'),
 probe_verified_unix bigint NOT NULL, expires_unix bigint NOT NULL,
 probe_signature_hex text NOT NULL CHECK(probe_signature_hex~'^[0-9a-f]{64}$'),
 revoked_at timestamptz, CHECK(expires_unix>probe_verified_unix AND expires_unix<=probe_verified_unix+3600),
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id),
 FOREIGN KEY(owner_id,inventory_sha256,deployment_id)
   REFERENCES reality_internal.isolate_work_backlog_batch_binding_v1(owner_id,inventory_sha256,deployment_id)
);
ALTER TABLE reality_internal.isolate_work_independent_source_policy_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_work_independent_source_policy_v1 FROM PUBLIC,anon,authenticated,service_role;

-- Persist the issuer lineage and disallow reissuing a revoked/changed basis.
CREATE TABLE reality_internal.isolate_work_verifier_issued_scope_v1(
 target_event_id uuid PRIMARY KEY REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 owner_id uuid NOT NULL, original_event_id uuid NOT NULL REFERENCES reality_internal.external_business_observation_outbox_v1(event_id),
 target_receipt_sha256 text NOT NULL, readiness_sha256 text NOT NULL, batch_approval_receipt_sha256 text NOT NULL,
 source_grant_id uuid NOT NULL UNIQUE REFERENCES reality_internal.external_outcome_source_allowance_v1(source_grant_id)
);
ALTER TABLE reality_internal.isolate_work_verifier_issued_scope_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_work_verifier_issued_scope_v1 FROM PUBLIC,anon,authenticated,service_role;

-- Call from a separately qualified exact verifier dispatch inside the private
-- transaction. No direct service_role/owner-client RPC and no URL/credential
-- or policy selector from a queue notice or model.
CREATE FUNCTION reality_internal.issue_exact_work_verifier_scope_v1(
 p_owner uuid,p_original uuid,p_target uuid,p_target_receipt text
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $issuer$
DECLARE
 at_time timestamptz:=clock_timestamp();
 original reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 target reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 link reality_internal.archived_work_event_approval_v1%ROWTYPE;
 consent reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 binding reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 policy reality_internal.isolate_work_independent_source_policy_v1%ROWTYPE;
 transport reality_internal.isolate_work_batch_transport_proof_v1%ROWTYPE;
 prior reality_internal.isolate_work_verifier_issued_scope_v1%ROWTYPE;
 original_scope record;
 prec jsonb; proposition jsonb; proposal jsonb; verdict_plan jsonb; sec jsonb;
 policy_packet text; readiness text; claim_hash text; capability text; capability_hash text; grant_id uuid; deadline timestamptz;
 provider constant text:='reality-independent-work-review';
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR p_owner IS NULL OR p_original IS NULL OR p_target IS NULL OR p_original=p_target
  OR coalesce(p_target_receipt,'')!~'^sha256:[0-9a-f]{64}$'
 THEN RETURN NULL; END IF;

 SELECT * INTO link FROM reality_internal.archived_work_event_approval_v1
 WHERE event_id=p_original AND owner_id=p_owner FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
  'isolate-work-backlog-batch:'||p_owner::text,0));
 SELECT * INTO consent FROM reality_internal.isolate_work_backlog_batch_consent_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND approval_receipt_sha256=link.approval_receipt_sha256
 AND approved_at<=at_time AND expires_at>at_time AND revoked_at IS NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND manifest_sha256=consent.manifest_sha256 AND readiness_sha256=consent.readiness_sha256
 AND bound_at<=consent.approved_at AND expires_at>=consent.expires_at AND revoked_at IS NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT reality_internal.has_current_work_batch_transport_proof_v1(
  p_owner,link.inventory_sha256,link.deployment_id,binding.readiness_sha256) THEN RETURN NULL; END IF;
 SELECT * INTO transport FROM reality_internal.isolate_work_batch_transport_proof_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND readiness_sha256=binding.readiness_sha256 AND expires_at>at_time AND revoked_at IS NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;

 SELECT * INTO policy FROM reality_internal.isolate_work_independent_source_policy_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND manifest_sha256=binding.manifest_sha256 AND readiness_sha256=binding.readiness_sha256
 AND revoked_at IS NULL AND probe_verified_unix<=extract(epoch FROM consent.approved_at)
 AND expires_unix>extract(epoch FROM at_time) FOR SHARE NOWAIT;
 IF NOT FOUND OR policy.verifier_key_id=transport.vault_key_id OR policy.probe_receipt_sha256=transport.receipt_sha256
 THEN RETURN NULL; END IF;
 policy_packet:=concat_ws(chr(10),'reality-work-independent-source-policy-v1',
  p_owner::text,binding.inventory_sha256,binding.deployment_id,binding.manifest_sha256,
  policy.source_ref,policy.verifier_key_id::text,policy.probe_receipt_sha256,
  policy.probe_verified_unix::text,policy.expires_unix::text);
 readiness:='sha256:'||encode(sha256(convert_to(policy_packet,'UTF8')),'hex');
 IF readiness IS DISTINCT FROM binding.readiness_sha256 THEN RETURN NULL; END IF;

 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1
 WHERE event_id=p_original AND owner_id=p_owner AND source_provider='reality-employee-work'
 AND published_at IS NOT NULL FOR SHARE NOWAIT;
 IF NOT FOUND OR (reality_internal.read_isolate_backlog_member_scope_v1(
  p_owner,link.inventory_sha256,link.deployment_id,link.approval_receipt_sha256,p_original,
  original.evidence_receipt_sha256,NULL)->>'status') IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE'
 THEN RETURN NULL; END IF;
 SELECT * INTO original_scope FROM reality_internal.read_external_observation_source_scope_v1(
  p_original,p_owner,original.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO target FROM reality_internal.external_business_observation_outbox_v1
 WHERE event_id=p_target AND owner_id=p_owner AND evidence_receipt_sha256=p_target_receipt
 AND source_provider='reality-qualification' AND source_ref='provider:reality-qualification:'||p_original::text
 AND known_at>=original.known_at AND known_at<=at_time FOR UPDATE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;

 SELECT u.receipt INTO prec FROM reality_internal.external_universe_inquiry_v1 u WHERE u.event_id=p_original;
 proposal:=prec#>'{decision,pre_shift_proposal}';
 IF jsonb_typeof(proposal) IS DISTINCT FROM 'object' OR proposal?'decision_receipt_sha256'
  OR coalesce(prec->>'decision_receipt_sha256','')!~'^sha256:[0-9a-f]{64}$'
 THEN RETURN NULL; END IF;
 verdict_plan:=reality_internal.read_current_pre_shift_qualification_v1(p_owner,p_original,
  proposal||jsonb_build_object('decision_receipt_sha256',prec->>'decision_receipt_sha256'),NULL);
 IF verdict_plan->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION'
  OR verdict_plan->>'qualification_target_claim' IS DISTINCT FROM target.observation
  OR verdict_plan->>'basis_sha256' IS DISTINCT FROM target.provider_revision_sha256
  OR verdict_plan->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  OR policy.source_ref IN (original.source_ref,target.source_ref,verdict_plan->>'source_ref')
 THEN RETURN NULL; END IF;
 BEGIN proposition:=target.observation::jsonb;
 EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF proposition->>'schema' IS DISTINCT FROM 'pre-shift-qualification-claim-v1'
  OR proposition->>'inquiry_event_id' IS DISTINCT FROM p_original::text
  OR proposition->>'basis_sha256' IS DISTINCT FROM target.provider_revision_sha256
  OR NOT EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1 u
   WHERE u.event_id=p_original AND u.pre_shift_decision_history->-1->>'qualification_target_claim'=target.observation
   AND u.pre_shift_decision_history->-1->>'status'='PRE_SHIFT_PENDING_VERIFICATION')
 THEN RETURN NULL; END IF;

 -- Deploy the independently controlled verifier with a distinct root key
 -- under this profile; never use the Work delivery key, URLs or token here.
 sec:=reality_internal.ppf_employee_delivery_secret_v1(policy.verifier_key_id);
 IF coalesce(sec->>'purpose','')<>'WORK_INDEPENDENT_VERIFIER_V1'
  OR coalesce(sec->>'seed','')!~'^[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 IF extensions.hmac(convert_to(policy_packet,'UTF8'),decode(sec->>'seed','hex'),'sha256')
   <>decode(policy.probe_signature_hex,'hex') THEN RETURN NULL; END IF;
 claim_hash:='sha256:'||encode(sha256(convert_to(to_json(target.observation)::text,'UTF8')),'hex');
 deadline:=least(consent.expires_at,binding.expires_at,transport.expires_at,original_scope.expires_at,
  to_timestamp(policy.expires_unix));
 IF deadline<=clock_timestamp() THEN RETURN NULL; END IF;
 grant_id:=substr(encode(sha256(convert_to(concat_ws(chr(10),'reality-work-verifier-grant-v1',
  p_owner::text,p_original::text,p_target::text,p_target_receipt,link.approval_receipt_sha256,readiness),'UTF8')),'hex'),1,32)::uuid;
 capability:=encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-verifier-capability-v1',
  p_owner::text,p_target::text,p_target_receipt,readiness),'UTF8'),decode(sec->>'seed','hex'),'sha256'),'hex');
 capability_hash:='sha256:'||encode(sha256(convert_to(capability,'UTF8')),'hex');

 SELECT * INTO prior FROM reality_internal.isolate_work_verifier_issued_scope_v1
 WHERE target_event_id=p_target FOR SHARE NOWAIT;
 IF NOT FOUND THEN
  IF EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1 WHERE target_observation_id=p_target)
  THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.external_outcome_source_allowance_v1(
   source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at)
  VALUES(grant_id,p_owner,p_target,p_target_receipt,claim_hash,provider,policy.source_ref,deadline);
  INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at)
  VALUES(capability_hash,grant_id,deadline);
  INSERT INTO reality_internal.isolate_work_verifier_issued_scope_v1 VALUES(
   p_target,p_owner,p_original,p_target_receipt,readiness,link.approval_receipt_sha256,grant_id);
 ELSE
  IF prior.owner_id IS DISTINCT FROM p_owner OR prior.original_event_id IS DISTINCT FROM p_original
    OR prior.target_receipt_sha256 IS DISTINCT FROM p_target_receipt OR prior.readiness_sha256 IS DISTINCT FROM readiness
    OR prior.batch_approval_receipt_sha256 IS DISTINCT FROM link.approval_receipt_sha256
    OR prior.source_grant_id IS DISTINCT FROM grant_id
  THEN RETURN NULL; END IF;
 END IF;
 IF (SELECT count(*) FROM reality_internal.external_outcome_source_allowance_v1
  WHERE owner_id=p_owner AND target_observation_id=p_target AND revoked_at IS NULL AND expires_at>clock_timestamp())<>1
 OR NOT EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1
  WHERE source_grant_id=grant_id AND owner_id=p_owner AND target_observation_id=p_target AND target_receipt_sha256=p_target_receipt
    AND target_claim_sha256=claim_hash AND source_system=provider AND source_ref=policy.source_ref
    AND expires_at=deadline AND revoked_at IS NULL AND revalidation_of_receipt_sha256 IS NULL FOR SHARE NOWAIT)
 OR NOT EXISTS(SELECT FROM reality_internal.isolate_external_outcome_verifier_v1 WHERE capability_sha256=capability_hash
  AND source_grant_id=grant_id AND expires_at=deadline AND revoked_at IS NULL FOR SHARE NOWAIT)
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','EXACT_WORK_VERIFIER_SCOPE_RECORDED',
  'owner_id',p_owner,'target_observation_id',p_target,'target_receipt_sha256',p_target_receipt,
  'source_grant_id',grant_id,'source_ref',policy.source_ref,'readiness_sha256',readiness,'expires_at',deadline,
  'read_only',true,'execution_authorized',false,'independently_qualified',false);
END $issuer$;
REVOKE ALL ON FUNCTION reality_internal.issue_exact_work_verifier_scope_v1(uuid,uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
-- Recheck the policy and batch after issue, not just once at dispatch.
CREATE FUNCTION reality_internal.is_current_issued_work_verifier_policy_v1(
 p_owner uuid,p_target uuid,p_grant uuid
) RETURNS boolean LANGUAGE sql SET search_path='' AS $current$
 SELECT EXISTS(SELECT
  FROM reality_internal.isolate_work_verifier_issued_scope_v1 i
  JOIN reality_internal.archived_work_event_approval_v1 l ON l.event_id=i.original_event_id AND l.owner_id=i.owner_id
   AND l.approval_receipt_sha256=i.batch_approval_receipt_sha256
  JOIN reality_internal.isolate_work_independent_source_policy_v1 p ON (p.owner_id,p.inventory_sha256,p.deployment_id)=
   (l.owner_id,l.inventory_sha256,l.deployment_id)
  JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=
   (l.owner_id,l.inventory_sha256,l.deployment_id,l.approval_receipt_sha256)
  JOIN reality_internal.isolate_work_backlog_batch_binding_v1 b ON (b.owner_id,b.inventory_sha256,b.deployment_id)=
   (l.owner_id,l.inventory_sha256,l.deployment_id)
  JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=i.source_grant_id
    AND a.owner_id=i.owner_id AND a.target_observation_id=i.target_event_id AND a.target_receipt_sha256=i.target_receipt_sha256
  WHERE (i.owner_id,i.target_event_id,i.source_grant_id)=(p_owner,p_target,p_grant)
   AND i.readiness_sha256=p.readiness_sha256 AND p.readiness_sha256=c.readiness_sha256 AND c.readiness_sha256=b.readiness_sha256
   AND p.manifest_sha256=c.manifest_sha256 AND c.manifest_sha256=b.manifest_sha256
   AND p.revoked_at IS NULL AND p.expires_unix>extract(epoch FROM clock_timestamp())
   AND i.readiness_sha256='sha256:'||encode(sha256(convert_to(concat_ws(chr(10),'reality-work-independent-source-policy-v1',
    p.owner_id::text,p.inventory_sha256,p.deployment_id,p.manifest_sha256,p.source_ref,p.verifier_key_id::text,
    p.probe_receipt_sha256,p.probe_verified_unix::text,p.expires_unix::text),'UTF8')),'hex')
   AND c.approved_at<=clock_timestamp() AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
   AND b.revoked_at IS NULL AND b.expires_at>=c.expires_at
   AND a.source_system='reality-independent-work-review' AND a.source_ref=p.source_ref AND a.revoked_at IS NULL
   AND a.expires_at>clock_timestamp() AND a.revalidation_of_receipt_sha256 IS NULL
   FOR SHARE OF i,l,p,c,b,a NOWAIT);
$current$;
REVOKE ALL ON FUNCTION reality_internal.is_current_issued_work_verifier_policy_v1(uuid,uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
