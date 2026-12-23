-- Isolate-only: validate archive identity attestations and attach the
-- existing non-authorizing revalidation draft to the original held case.
BEGIN;
DO $$ BEGIN
 IF current_user <> 'postgres' OR NOT reality_internal.isolated_checkpoint_database_identity_v1() THEN
  RAISE EXCEPTION 'ISOLATE_REQUIRED';
 END IF;
END $$;
CREATE TABLE reality_internal.isolate_work_archive_identity_receipt_v1 (
 permit_id uuid PRIMARY KEY, receipt_sha256 text UNIQUE NOT NULL,
 owner_id uuid NOT NULL, inventory_sha256 text NOT NULL, deployment_id text NOT NULL,
 approval_sha256 text NOT NULL, signed_response jsonb NOT NULL,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE (owner_id,inventory_sha256,deployment_id,approval_sha256),
 FOREIGN KEY (owner_id,inventory_sha256,deployment_id,approval_sha256) REFERENCES
 reality_internal.isolate_work_exact_archive_holds_v1(owner_id,inventory_sha256,deployment_id,approval_sha256)
);
ALTER TABLE reality_internal.isolate_work_archive_identity_receipt_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_archive_identity_receipt_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.stage_work_archive_identity_receipt_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_prior_approval text,p_permit uuid,p_response jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE
 h reality_internal.isolate_work_exact_archive_holds_v1%ROWTYPE;
 b reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE;
 d reality_internal.isolate_work_archive_donor_binding_v1%ROWTYPE;
 v jsonb; ids jsonb; seed text; receipt text; sig text; draft jsonb; expiry bigint; n integer;
BEGIN
 IF current_user <> 'postgres' OR NOT reality_internal.isolated_checkpoint_database_identity_v1()
  OR p_permit IS NULL OR jsonb_typeof(p_response) IS DISTINCT FROM 'object'
  OR p_response-ARRAY['payload','receipt_sha256','mac']<>'{}'::jsonb
  OR octet_length(p_response::text)>16000 THEN RETURN NULL; END IF;
 SELECT * INTO h FROM reality_internal.isolate_work_exact_archive_holds_v1
 WHERE (owner_id,inventory_sha256,deployment_id,approval_sha256)=(p_owner,p_inventory,p_deployment,p_prior_approval) FOR UPDATE;
 IF NOT FOUND OR NOT EXISTS (SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
  WHERE (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256,c.manifest_sha256)
   =(p_owner,p_inventory,p_deployment,p_prior_approval,h.manifest_sha256) AND c.revoked_at IS NULL) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT FROM reality_internal.isolate_work_archive_identity_receipt_v1 r
  WHERE r.permit_id=p_permit AND r.signed_response=p_response
    AND (r.owner_id,r.inventory_sha256,r.deployment_id,r.approval_sha256)=(p_owner,p_inventory,p_deployment,p_prior_approval))
 THEN RETURN jsonb_build_object('status','IDENTITY_RECEIPT_ALREADY_RECORDED','execution_authorized',false); END IF;
 IF h.revalidation_scope_draft IS NOT NULL THEN RETURN NULL; END IF;
 SELECT * INTO d FROM reality_internal.isolate_work_archive_donor_binding_v1
 WHERE (owner_id,inventory_sha256,deployment_id,manifest_sha256)=(p_owner,p_inventory,p_deployment,h.manifest_sha256)
 AND revoked_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_baseline_v1
 WHERE (owner_id,source_inventory_sha256,manifest_sha256)=(p_owner,p_inventory,h.manifest_sha256) FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 v:=p_response->'payload'; ids:=v->'changed_ids';
 IF jsonb_typeof(v) IS DISTINCT FROM 'object' OR jsonb_typeof(ids) IS DISTINCT FROM 'array'
 OR coalesce(v->>'expires','') !~ '^[0-9]{1,10}$' THEN RETURN NULL; END IF;
 expiry:=(v->>'expires')::bigint;
 IF to_timestamp(expiry)<=clock_timestamp() OR to_timestamp(expiry)>clock_timestamp()+interval '15 minutes' THEN RETURN NULL; END IF;
 IF v IS DISTINCT FROM jsonb_build_object(
  'purpose','reality-work-archive-identity-receipt-v1','permit_id',p_permit,'key_id',d.key_id,
  'owner_id',p_owner,'old_deployment',p_deployment,'inventory',p_inventory,
  'manifest',h.manifest_sha256,'source_scope',d.source_scope_sha256,
  'prior_approval',p_prior_approval,'prior_hold',h.donor_receipt_sha256,'changed_ids',ids,
  'expires',expiry,'evidence_access',false,'spend_authorized',false,'execution_authorized',false)
 THEN RETURN NULL; END IF;
 n:=jsonb_array_length(ids);
 IF n<=0 OR n>b.finding_count OR n<>(SELECT count(DISTINCT i) FROM jsonb_array_elements_text(ids) x(i))
 OR n<>(SELECT count(*) FROM jsonb_array_elements(b.opaque_members) x(m)
     WHERE ids?(m->>0) AND m->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED'))
 THEN RETURN NULL; END IF;
 seed:=reality_internal.ppf_employee_delivery_secret_v1(d.vault_key_id)->>'seed';
 IF coalesce(seed,'')!~'^[0-9a-f]{64}$' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(v::text,'UTF8')),'hex');
 sig:=encode(extensions.hmac(convert_to('reality-work-archive-identity-receipt-v1'||chr(10)||receipt,'UTF8'),
   decode(seed,'hex'),'sha256'),'hex');
 IF receipt IS DISTINCT FROM p_response->>'receipt_sha256' OR sig IS DISTINCT FROM p_response->>'mac'
 OR to_timestamp(expiry)<=clock_timestamp() THEN RETURN NULL; END IF;
 draft:=jsonb_build_object('status','EXACT_REVALIDATION_SCOPE_DRAFT','member_hashes',ids,
  'scope_draft_sha256','sha256:'||encode(sha256(convert_to(jsonb_build_array('work-revalidation-scope-draft-v1',
    p_owner,p_inventory,p_deployment,p_prior_approval,h.manifest_sha256,receipt,ids)::text,'UTF8')),'hex'),
  'same_original_approval_sha256',p_prior_approval,'identity_receipt_sha256',receipt,
  'source_read_authorized',false,'model_spend_authorized',false,'execution_authorized',false);
 INSERT INTO reality_internal.isolate_work_archive_identity_receipt_v1(
  permit_id,receipt_sha256,owner_id,inventory_sha256,deployment_id,approval_sha256,signed_response)
 VALUES(p_permit,receipt,p_owner,p_inventory,p_deployment,p_prior_approval,p_response);
 UPDATE reality_internal.isolate_work_exact_archive_holds_v1
 SET revalidation_scope_draft=draft
 WHERE (owner_id,inventory_sha256,deployment_id,approval_sha256)=(p_owner,p_inventory,p_deployment,p_prior_approval);
 RETURN jsonb_build_object('status','IDENTITY_RECEIPT_RECORDED','changed_count',n,'execution_authorized',false);
END;
$fn$;
REVOKE ALL ON FUNCTION reality_internal.stage_work_archive_identity_receipt_v1(uuid,text,text,text,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
