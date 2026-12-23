BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'ISOLATE_REQUIRED'; END IF;
END $guard$;
CREATE TABLE reality_internal.isolate_work_verifier_ledger_identity_v1 (
 machine_id uuid NOT NULL, owner_id uuid NOT NULL,
 inventory_sha256 text NOT NULL CHECK (inventory_sha256~'^sha256:[0-9a-f]{64}$'),
 manifest_sha256 text NOT NULL CHECK (manifest_sha256~'^sha256:[0-9a-f]{64}$'),
 policy_sha256 text NOT NULL CHECK (policy_sha256~'^sha256:[0-9a-f]{64}$'),
 expires_at timestamptz NOT NULL, revoked_at timestamptz,
 PRIMARY KEY(machine_id,owner_id,inventory_sha256,manifest_sha256,policy_sha256),
 CHECK (machine_id<>owner_id)
);
ALTER TABLE reality_internal.isolate_work_verifier_ledger_identity_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_verifier_ledger_identity_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_exact_work_verifier_ledger_v1(
 p_capability text,p_owner uuid,p_target uuid,p_receipt text,p_phase text,p_payload jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE machine uuid:=auth.uid(); scope_id uuid;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR auth.role() IS DISTINCT FROM 'authenticated' OR machine IS NULL OR machine=p_owner
 OR auth.jwt()->'app_metadata'->>'reality_principal' IS DISTINCT FROM 'exact_work_verifier_v1'
 OR p_owner IS NULL OR p_target IS NULL
 OR coalesce(p_receipt,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_capability,'')!~'^[0-9a-f]{64}$'
 OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record')
 OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' OR octet_length(p_payload::text)>262144
 OR (p_phase IN ('target','allowance') AND p_payload<>'{}'::jsonb)
 THEN RETURN NULL; END IF;

 SELECT i.source_grant_id INTO scope_id
 FROM reality_internal.isolate_work_verifier_issued_scope_v1 i
 JOIN reality_internal.isolate_external_outcome_verifier_v1 k ON k.source_grant_id=i.source_grant_id
 JOIN reality_internal.isolate_work_approved_output_policy_v1 b
  ON b.owner_id=i.owner_id AND b.approval_receipt_sha256=i.batch_approval_receipt_sha256
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
  ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256,c.manifest_sha256)
   =(b.owner_id,b.inventory_sha256,b.deployment_id,b.approval_receipt_sha256,b.manifest_sha256)
 JOIN reality_internal.isolate_work_verifier_ledger_identity_v1 m
  ON (m.owner_id,m.inventory_sha256,m.manifest_sha256,m.policy_sha256)
   =(b.owner_id,b.inventory_sha256,b.manifest_sha256,b.policy_sha256)
 WHERE (i.owner_id,i.target_event_id,i.target_receipt_sha256)=(p_owner,p_target,p_receipt)
  AND k.capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND k.expires_at>clock_timestamp() AND k.revoked_at IS NULL
  AND c.expires_at>clock_timestamp() AND c.revoked_at IS NULL
  AND m.machine_id=machine AND m.expires_at>clock_timestamp() AND m.revoked_at IS NULL
 FOR SHARE OF i,k,b,c,m;
 IF NOT FOUND OR reality_internal.is_current_issued_work_verifier_policy_v1(p_owner,p_target,scope_id) IS DISTINCT FROM true
 THEN RETURN NULL; END IF;
 -- Existing native allowance validates the exact source; the sole write
 -- path remains its independent receipt recorder with durable replay rules.
 RETURN public.reality_isolate_external_outcome_verifier_v1(p_capability,p_owner,p_target,p_receipt,p_phase,p_payload);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_exact_work_verifier_ledger_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_exact_work_verifier_ledger_v1(text,uuid,uuid,text,text,jsonb) TO authenticated;
COMMIT;
