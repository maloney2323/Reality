-- Investigation readiness is source/transport readiness, not evidence that
-- a newly discovered claim is true. This only gates the existing read-only
-- owner batch. No transport binding, owner consent, provider allowance,
-- verifier grant, or proposal is created by installing it.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regprocedure('reality_internal.read_exact_work_archive_donor_capability_v1(uuid,text,text,text)') IS NULL
 OR to_regclass('reality_internal.isolate_work_historical_receipt_capability_v1') IS NULL
 OR to_regclass('reality_internal.isolate_work_transport_probe_v1') IS NULL
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1
  WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'EXACT_INACTIVE_WORK_INVESTIGATION_READINESS_REQUIRED'; END IF;
END $guard$;

-- This name is the installed archive bridge's call contract. The definition
-- here is deliberately independent of policy for future verifier claims.
CREATE OR REPLACE FUNCTION reality_internal.read_current_work_composite_readiness_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_readiness text
) RETURNS timestamptz LANGUAGE plpgsql SET search_path='' AS $ready$
DECLARE b reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 q reality_internal.isolate_work_batch_transport_proof_v1%ROWTYPE;
 h reality_internal.isolate_work_historical_receipt_capability_v1%ROWTYPE;
 donor jsonb; donor_until timestamptz; now_at timestamptz:=clock_timestamp();
 digest text; ends timestamptz;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR coalesce(p_inventory,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_readiness,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_deployment,'')!~'^dpl_[a-zA-Z0-9]{8,96}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE (owner_id,inventory_sha256,deployment_id,readiness_sha256)=(p_owner,p_inventory,p_deployment,p_readiness)
  AND revoked_at IS NULL AND bound_at<=now_at AND expires_at>now_at FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO q FROM reality_internal.isolate_work_batch_transport_proof_v1
 WHERE (owner_id,inventory_sha256,deployment_id,manifest_sha256,readiness_sha256)=
  (p_owner,p_inventory,p_deployment,b.manifest_sha256,p_readiness)
  AND revoked_at IS NULL AND verified_at<=now_at AND expires_at>now_at AND expires_at<=b.expires_at
  AND transport_mode='PREVIEW_NATIVE_QUEUE' AND receipt_sha256~'^sha256:[a-f0-9]{64}$' FOR SHARE NOWAIT;
 IF NOT FOUND OR NOT EXISTS(SELECT FROM reality_internal.isolate_work_transport_probe_v1 v
  WHERE (v.owner_id,v.deployment_id,v.preview_origin,v.vault_key_id,v.receipt_sha256)=
   (q.owner_id,q.deployment_id,q.preview_origin,q.vault_key_id,q.receipt_sha256)
  AND v.confirmed_at<=now_at AND v.revoked_at IS NULL FOR SHARE NOWAIT)
 THEN RETURN NULL; END IF;
 donor:=reality_internal.read_exact_work_archive_donor_capability_v1(p_owner,p_inventory,p_deployment,b.manifest_sha256);
 IF donor->>'status' IS DISTINCT FROM 'SIGNED_ARCHIVE_CAPABILITY_CURRENT'
 OR donor->>'owner_id' IS DISTINCT FROM p_owner::text OR donor->>'inventory_sha256' IS DISTINCT FROM p_inventory
 OR donor->>'deployment_id' IS DISTINCT FROM p_deployment OR donor->>'manifest_sha256' IS DISTINCT FROM b.manifest_sha256
 OR coalesce(donor->>'capability_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(donor->>'source_key_id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 OR donor->>'source_key_id'=q.vault_key_id::text OR donor->>'capability_receipt_sha256'=q.receipt_sha256
 OR donor->'archive_data_read' IS DISTINCT FROM 'false'::jsonb OR donor->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RETURN NULL; END IF;
 donor_until:=(donor->>'expires_at')::timestamptz;
 IF donor_until IS NULL OR NOT isfinite(donor_until) OR donor_until<=now_at THEN RETURN NULL; END IF;
 -- This row is written only when the installed historical source returns a
 -- verified signed zero-data challenge. It is not a claim verification.
 SELECT * INTO h FROM reality_internal.isolate_work_historical_receipt_capability_v1 x
 WHERE (x.owner_id,x.inventory_sha256,x.deployment_id,x.manifest_sha256)=
 (p_owner,p_inventory,p_deployment,b.manifest_sha256)
 AND x.revoked_at IS NULL AND x.expires_at>now_at AND x.verified_at<=now_at
 AND x.verified_at>now_at-interval '20 minutes'
 AND x.capability_receipt_sha256~'^sha256:[a-f0-9]{64}$' FOR SHARE NOWAIT;
 IF NOT FOUND OR h.vault_key_id=q.vault_key_id OR h.vault_key_id::text=donor->>'source_key_id'
 OR h.capability_receipt_sha256 IN (q.receipt_sha256,donor->>'capability_receipt_sha256')
 THEN RETURN NULL; END IF;
 digest:='sha256:'||encode(sha256(convert_to(concat_ws(chr(10),'reality-work-investigation-readiness-v2',
  p_owner::text,p_inventory,p_deployment,b.manifest_sha256,q.receipt_sha256,donor->>'capability_receipt_sha256',
  h.capability_receipt_sha256),'UTF8')),'hex');
 IF digest IS DISTINCT FROM p_readiness THEN RETURN NULL; END IF;
 ends:=least(b.expires_at,q.expires_at,donor_until,h.expires_at,h.verified_at+interval '20 minutes');
 RETURN CASE WHEN ends>clock_timestamp() THEN ends END;
END $ready$;
REVOKE ALL ON FUNCTION reality_internal.read_current_work_composite_readiness_v1(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Fail closed on read/approve without correct source readiness; revocation is
-- intentionally never made dependent on a currently reachable source.
DO $splice$
DECLARE f regprocedure; initial text; old text; updated text;
BEGIN
 f:='public.reality_isolate_work_backlog_batch_consent_v1(uuid,text,text,text,text)'::regprocedure;
 initial:=pg_get_functiondef(f);
 old:=$old$ SELECT count(*) INTO settled_count FROM jsonb_array_elements(b.opaque_members) x(item) WHERE item->>3='SETTLED_NO_REPLAY';$old$;
 IF (length(initial)-length(replace(initial,old,'')))<>length(old) OR strpos(initial,'has_current_work_batch_transport_proof_v1')=0
 THEN RAISE EXCEPTION 'EXACT_WORK_BATCH_REVIEW_SPLICE_NOT_FOUND'; END IF;
 updated:=replace(initial,old,$new$ IF bind.owner_id IS NOT NULL AND p_action='read' AND NOT EXISTS(
  SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 found_consent
  WHERE found_consent.owner_id=p_owner AND found_consent.inventory_sha256=b.source_inventory_sha256 AND found_consent.deployment_id=p_deployment
 ) AND reality_internal.read_current_work_composite_readiness_v1(
  p_owner,b.source_inventory_sha256,p_deployment,bind.readiness_sha256) IS NULL THEN bind:=NULL; END IF;
 IF bind.owner_id IS NOT NULL AND p_action='approve' AND reality_internal.read_current_work_composite_readiness_v1(
  p_owner,b.source_inventory_sha256,p_deployment,bind.readiness_sha256) IS NULL THEN RETURN NULL; END IF;
 SELECT count(*) INTO settled_count FROM jsonb_array_elements(b.opaque_members) x(item) WHERE item->>3='SETTLED_NO_REPLAY';$new$);
 EXECUTE updated;
END $splice$;
COMMIT;
