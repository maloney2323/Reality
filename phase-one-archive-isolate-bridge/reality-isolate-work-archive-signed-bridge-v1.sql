-- Passive isolate bridge; no profile, key, consent, or record is created.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regprocedure('extensions.hmac(bytea,bytea,text)') IS NULL
 OR to_regprocedure('reality_internal.ppf_employee_delivery_secret_v1(uuid)') IS NULL
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_ARCHIVE_BRIDGE_PREREQUISITES_REQUIRED'; END IF;
END $guard$;

-- Private dormant binding, registered only under exact owner-authorized setup.
-- key_id selects the approved donor scope and is not a Vault identifier.
CREATE TABLE reality_internal.isolate_work_archive_donor_binding_v1(
 owner_id uuid NOT NULL,inventory_sha256 text NOT NULL,deployment_id text NOT NULL,
 manifest_sha256 text NOT NULL,source_scope_sha256 text NOT NULL CHECK(source_scope_sha256~'^sha256:[0-9a-f]{64}$'),
 key_id uuid NOT NULL,vault_key_id uuid NOT NULL,expires_at timestamptz NOT NULL,revoked_at timestamptz,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id),
 FOREIGN KEY(owner_id,inventory_sha256) REFERENCES reality_internal.isolate_work_backlog_baseline_v1(owner_id,source_inventory_sha256)
);
CREATE TABLE reality_internal.isolate_work_archive_bridge_request_v1(
 owner_id uuid NOT NULL,inventory_sha256 text NOT NULL,deployment_id text NOT NULL,phase text NOT NULL,
 approval_receipt_sha256 text,manifest_sha256 text NOT NULL,source_scope_sha256 text NOT NULL,
 key_id uuid NOT NULL,nonce uuid NOT NULL,expires bigint NOT NULL,
 verified_response_sha256 text,verified_at timestamptz,capability_expires_at timestamptz,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id,phase),
 FOREIGN KEY(owner_id,inventory_sha256,deployment_id)
  REFERENCES reality_internal.isolate_work_archive_donor_binding_v1(owner_id,inventory_sha256,deployment_id),
 CHECK(phase IN ('challenge','export')),
 CHECK((phase='export')=(approval_receipt_sha256 IS NOT NULL))
);
ALTER TABLE reality_internal.isolate_work_archive_donor_binding_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE reality_internal.isolate_work_archive_bridge_request_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_work_archive_donor_binding_v1,
 reality_internal.isolate_work_archive_bridge_request_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.work_archive_bridge_request_text_v1(
 p_phase text,p_owner uuid,p_inventory text,p_deployment text,p_manifest text,p_key_id uuid,p_approval text,p_nonce uuid,p_expires bigint
) RETURNS text LANGUAGE sql IMMUTABLE SET search_path='' AS $canonical$
 SELECT concat_ws(chr(10),'reality-work-archive-request-v1',p_phase,
  'hvkfreoagbrphwghjajw','txqgqqievsttobujcsli',p_owner::text,p_inventory,p_deployment,p_manifest,p_key_id::text,
  coalesce(p_approval,'-'),p_nonce::text,p_expires::text);
$canonical$;
REVOKE ALL ON FUNCTION reality_internal.work_archive_bridge_request_text_v1(text,uuid,text,text,text,uuid,text,uuid,bigint)
 FROM PUBLIC,anon,authenticated,service_role;

-- Returns only signed no-data donor capability, never archived members or the
-- secret. The native queue+verifier composite correlates this exact proof.
CREATE FUNCTION reality_internal.read_exact_work_archive_donor_capability_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_manifest text
) RETURNS jsonb LANGUAGE sql SET search_path='' AS $capability$
 SELECT jsonb_build_object('status','SIGNED_ARCHIVE_CAPABILITY_CURRENT','owner_id',p_owner,
  'inventory_sha256',p_inventory,'deployment_id',p_deployment,'manifest_sha256',p_manifest,
  'source_scope_sha256',d.source_scope_sha256,'capability_receipt_sha256',r.verified_response_sha256,
  'source_key_id',d.vault_key_id,'expires_at',least(d.expires_at,r.capability_expires_at),
  'archive_data_read',false,'execution_authorized',false)
 FROM reality_internal.isolate_work_archive_donor_binding_v1 d
 JOIN reality_internal.isolate_work_archive_bridge_request_v1 r USING(owner_id,inventory_sha256,deployment_id)
 WHERE reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE
  AND d.owner_id=p_owner AND d.inventory_sha256=p_inventory AND d.deployment_id=p_deployment
  AND d.manifest_sha256=p_manifest AND r.manifest_sha256=p_manifest AND d.revoked_at IS NULL
  AND d.key_id=r.key_id AND d.source_scope_sha256=r.source_scope_sha256
  AND r.phase='challenge' AND r.approval_receipt_sha256 IS NULL
  AND r.verified_response_sha256~'^sha256:[0-9a-f]{64}$' AND r.verified_at<=clock_timestamp()
  AND least(d.expires_at,r.capability_expires_at)>clock_timestamp()
 FOR SHARE OF d,r NOWAIT;
$capability$;
REVOKE ALL ON FUNCTION reality_internal.read_exact_work_archive_donor_capability_v1(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.mint_exact_work_archive_bridge_request_v1(
 p_phase text,p_owner uuid,p_inventory text,p_deployment text,p_approval text
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $mint$
DECLARE d reality_internal.isolate_work_archive_donor_binding_v1%ROWTYPE;
 r reality_internal.isolate_work_archive_bridge_request_v1%ROWTYPE;
 at_time timestamptz:=clock_timestamp(); end_time timestamptz; cutoff bigint;
 consent jsonb; readiness_end timestamptz; donor jsonb;
 secret jsonb; request_text text; signature text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
  OR coalesce(p_phase,'') NOT IN ('challenge','export') OR coalesce(p_inventory,'')!~'^sha256:[0-9a-f]{64}$'
  OR coalesce(p_deployment,'')!~'^dpl_[a-zA-Z0-9]{8,96}$'
  OR (p_phase='challenge' AND p_approval IS NOT NULL)
  OR (p_phase='export' AND coalesce(p_approval,'')!~'^sha256:[0-9a-f]{64}$')
 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 SELECT * INTO d FROM reality_internal.isolate_work_archive_donor_binding_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
  AND revoked_at IS NULL AND expires_at>at_time FOR SHARE NOWAIT;
 IF NOT FOUND OR NOT EXISTS(SELECT FROM reality_internal.isolate_work_backlog_baseline_v1 b
  WHERE b.owner_id=p_owner AND b.source_inventory_sha256=p_inventory AND b.manifest_sha256=d.manifest_sha256
   AND b.finding_count=128 FOR SHARE NOWAIT) THEN RETURN NULL; END IF;
 end_time:=d.expires_at;
 IF p_phase='export' THEN
  -- The passive bridge/challenge may be installed before these two functions.
  -- Export remains unavailable until the real owner-intent + composite gate exist.
  IF to_regprocedure('reality_internal.read_current_work_archive_intent_v1(uuid,text,text,text)') IS NULL
    OR to_regprocedure('reality_internal.read_current_work_composite_readiness_v1(uuid,text,text,text)') IS NULL
  THEN RETURN NULL; END IF;
  consent:=reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval);
  IF consent->>'status' IS DISTINCT FROM 'CURRENT_EXACT_WORK_ARCHIVE_INTENT'
    OR consent->>'manifest_sha256' IS DISTINCT FROM d.manifest_sha256
    OR consent->>'approval_receipt_sha256' IS DISTINCT FROM p_approval
    OR consent->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
    OR consent->'provider_fresh_read_authorized' IS DISTINCT FROM 'false'::jsonb
  THEN RETURN NULL; END IF;
  SELECT reality_internal.read_current_work_composite_readiness_v1(p_owner,p_inventory,p_deployment,c.readiness_sha256)
   INTO readiness_end FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
  WHERE c.owner_id=p_owner AND c.inventory_sha256=p_inventory AND c.deployment_id=p_deployment
   AND c.manifest_sha256=d.manifest_sha256 AND c.approval_receipt_sha256=p_approval AND c.revoked_at IS NULL
   AND c.approved_at<=at_time AND c.expires_at>at_time FOR SHARE NOWAIT;
  IF NOT FOUND OR readiness_end IS NULL OR readiness_end<=at_time THEN RETURN NULL; END IF;
  donor:=reality_internal.read_exact_work_archive_donor_capability_v1(p_owner,p_inventory,p_deployment,d.manifest_sha256);
  IF donor->>'status' IS DISTINCT FROM 'SIGNED_ARCHIVE_CAPABILITY_CURRENT' THEN RETURN NULL; END IF;
  end_time:=least(end_time,readiness_end,(consent->>'expires_at')::timestamptz);
 ELSE
  -- Do not rotate a dormant capability committed by an active owner consent.
  IF EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
   WHERE c.owner_id=p_owner AND c.inventory_sha256=p_inventory AND c.deployment_id=p_deployment
   AND c.revoked_at IS NULL AND c.expires_at>at_time FOR SHARE NOWAIT)
  THEN RETURN NULL; END IF;
 END IF;
 secret:=reality_internal.ppf_employee_delivery_secret_v1(d.vault_key_id);
 IF secret->>'purpose' IS DISTINCT FROM 'EXACT_BENCHMARK_WORK_ARCHIVE_V1'
 OR coalesce(secret->>'seed','')!~'^[0-9a-f]{64}$' THEN RETURN NULL; END IF;

 cutoff:=least(floor(extract(epoch FROM end_time))::bigint,
  floor(extract(epoch FROM at_time))::bigint+CASE p_phase WHEN 'export' THEN 45 ELSE 120 END);
 IF cutoff<=ceil(extract(epoch FROM clock_timestamp()))::bigint THEN RETURN NULL; END IF;
 SELECT * INTO r FROM reality_internal.isolate_work_archive_bridge_request_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
  AND phase=p_phase FOR UPDATE;
 IF FOUND AND (r.key_id IS DISTINCT FROM d.key_id OR r.source_scope_sha256 IS DISTINCT FROM d.source_scope_sha256
    OR r.manifest_sha256 IS DISTINCT FROM d.manifest_sha256
    OR r.approval_receipt_sha256 IS DISTINCT FROM p_approval)
 THEN RETURN NULL; END IF;
 IF r.verified_response_sha256 IS NOT NULL AND
  (p_phase='export' OR r.capability_expires_at>clock_timestamp()) THEN RETURN NULL; END IF;
 IF r.nonce IS NULL OR r.expires<=ceil(extract(epoch FROM clock_timestamp()))::bigint OR r.expires>cutoff THEN
  INSERT INTO reality_internal.isolate_work_archive_bridge_request_v1(
   owner_id,inventory_sha256,deployment_id,phase,approval_receipt_sha256,manifest_sha256,source_scope_sha256,key_id,nonce,expires)
  VALUES(p_owner,p_inventory,p_deployment,p_phase,p_approval,d.manifest_sha256,d.source_scope_sha256,d.key_id,gen_random_uuid(),cutoff)
  ON CONFLICT(owner_id,inventory_sha256,deployment_id,phase) DO UPDATE
    SET nonce=EXCLUDED.nonce,expires=EXCLUDED.expires,verified_response_sha256=NULL,verified_at=NULL,capability_expires_at=NULL
  RETURNING * INTO r;
 END IF;
 request_text:=reality_internal.work_archive_bridge_request_text_v1(r.phase,r.owner_id,r.inventory_sha256,
  r.deployment_id,r.manifest_sha256,r.key_id,r.approval_receipt_sha256,r.nonce,r.expires);
 signature:=encode(extensions.hmac(convert_to(request_text,'UTF8'),decode(secret->>'seed','hex'),'sha256'),'hex');
 RETURN jsonb_build_object('status',CASE p_phase WHEN 'export' THEN 'EXACT_WORK_ARCHIVE_EXPORT_REQUEST_READY'
   ELSE 'EXACT_WORK_ARCHIVE_CHALLENGE_READY' END,
  'endpoint','https://hvkfreoagbrphwghjajw.supabase.co/rest/v1/rpc/reality_work_archive_export_v1',
  'rpc_args',jsonb_build_object('p_phase',r.phase,'p_owner',r.owner_id,'p_inventory',r.inventory_sha256,
   'p_deployment',r.deployment_id,'p_manifest',r.manifest_sha256,'p_key_id',r.key_id,'p_approval',r.approval_receipt_sha256,
   'p_nonce',r.nonce,'p_expires',r.expires,'p_mac',signature));
END $mint$;
REVOKE ALL ON FUNCTION reality_internal.mint_exact_work_archive_bridge_request_v1(text,uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Both paths bind response MAC to the exact issued request. Only private
-- importer may see the export result; it must check/stage the precise signed
-- members and seal receipt in its own same database transaction.
CREATE FUNCTION reality_internal.verify_exact_work_archive_bridge_response_v1(
 p_phase text,p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_response jsonb
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $verify$
DECLARE d reality_internal.isolate_work_archive_donor_binding_v1%ROWTYPE;
 r reality_internal.isolate_work_archive_bridge_request_v1%ROWTYPE;
 approval jsonb; donor jsonb; readiness_end timestamptz;
 at_time timestamptz:=clock_timestamp(); secret jsonb; q jsonb; signature text; receipt text; req text; packet text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
  OR coalesce(p_phase,'') NOT IN ('challenge','export')
  OR coalesce(p_inventory,'')!~'^sha256:[0-9a-f]{64}$' OR coalesce(p_deployment,'')!~'^dpl_[a-zA-Z0-9]{8,96}$'
  OR jsonb_typeof(p_response) IS DISTINCT FROM 'object' OR octet_length(p_response::text)>524288
  OR (p_response-ARRAY['payload','receipt_sha256','mac'])<>'{}'::jsonb
  OR coalesce(p_response->>'receipt_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(p_response->>'mac','')!~'^[a-f0-9]{64}$'
  OR ((p_phase='challenge') IS DISTINCT FROM (p_approval IS NULL)) THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 SELECT * INTO d FROM reality_internal.isolate_work_archive_donor_binding_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
  AND revoked_at IS NULL AND expires_at>at_time FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO r FROM reality_internal.isolate_work_archive_bridge_request_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
  AND phase=p_phase AND approval_receipt_sha256 IS NOT DISTINCT FROM p_approval
  AND manifest_sha256=d.manifest_sha256 AND key_id=d.key_id AND source_scope_sha256=d.source_scope_sha256
 FOR UPDATE NOWAIT;
 IF NOT FOUND OR r.expires<=extract(epoch FROM at_time) THEN RETURN NULL; END IF;

 IF p_phase='export' THEN
  IF to_regprocedure('reality_internal.read_current_work_archive_intent_v1(uuid,text,text,text)') IS NULL
    OR to_regprocedure('reality_internal.read_current_work_composite_readiness_v1(uuid,text,text,text)') IS NULL
  THEN RETURN NULL; END IF;
  approval:=reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval);
  IF approval->>'status' IS DISTINCT FROM 'CURRENT_EXACT_WORK_ARCHIVE_INTENT'
   OR approval->>'manifest_sha256' IS DISTINCT FROM d.manifest_sha256
   OR approval->>'approval_receipt_sha256' IS DISTINCT FROM p_approval
   OR approval->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
   OR approval->'provider_fresh_read_authorized' IS DISTINCT FROM 'false'::jsonb THEN RETURN NULL; END IF;
  SELECT reality_internal.read_current_work_composite_readiness_v1(p_owner,p_inventory,p_deployment,c.readiness_sha256)
   INTO readiness_end FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
  WHERE c.owner_id=p_owner AND c.inventory_sha256=p_inventory AND c.deployment_id=p_deployment
   AND c.manifest_sha256=d.manifest_sha256 AND c.approval_receipt_sha256=p_approval AND c.revoked_at IS NULL
   AND c.approved_at<=at_time AND c.expires_at>at_time FOR SHARE NOWAIT;
  IF NOT FOUND OR readiness_end IS NULL OR readiness_end<=at_time THEN RETURN NULL; END IF;
  donor:=reality_internal.read_exact_work_archive_donor_capability_v1(p_owner,p_inventory,p_deployment,d.manifest_sha256);
  IF donor->>'status' IS DISTINCT FROM 'SIGNED_ARCHIVE_CAPABILITY_CURRENT' THEN RETURN NULL; END IF;
 ELSIF EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
  WHERE c.owner_id=p_owner AND c.inventory_sha256=p_inventory AND c.deployment_id=p_deployment
  AND c.revoked_at IS NULL AND c.expires_at>at_time FOR SHARE NOWAIT)
 THEN RETURN NULL; END IF;

 q:=p_response->'payload';
 IF jsonb_typeof(q) IS DISTINCT FROM 'object'
   OR (q-ARRAY['status','source_project_ref','destination_project_ref','owner_id','inventory_sha256','deployment_id',
      'manifest_sha256','key_id','approval_receipt_sha256','nonce','expires','source_scope_sha256',
      'archive_data_read','execution_authorized','members','capability_valid_until'])<>'{}'::jsonb
   OR NOT(q?&ARRAY['status','source_project_ref','destination_project_ref','owner_id','inventory_sha256','deployment_id',
      'manifest_sha256','key_id','approval_receipt_sha256','nonce','expires','source_scope_sha256',
      'archive_data_read','execution_authorized'])
   OR q->>'source_project_ref' IS DISTINCT FROM 'hvkfreoagbrphwghjajw'
   OR q->>'destination_project_ref' IS DISTINCT FROM 'txqgqqievsttobujcsli'
   OR q->>'owner_id' IS DISTINCT FROM p_owner::text OR q->>'inventory_sha256' IS DISTINCT FROM p_inventory
   OR q->>'deployment_id' IS DISTINCT FROM p_deployment OR q->>'manifest_sha256' IS DISTINCT FROM d.manifest_sha256
   OR q->>'key_id' IS DISTINCT FROM d.key_id::text OR q->>'source_scope_sha256' IS DISTINCT FROM d.source_scope_sha256
   OR q->>'approval_receipt_sha256' IS DISTINCT FROM p_approval OR q->>'nonce' IS DISTINCT FROM r.nonce::text
   OR q->'expires' IS DISTINCT FROM to_jsonb(r.expires) OR q->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RETURN NULL; END IF;
 IF p_phase='challenge' THEN
  IF q->>'status' IS DISTINCT FROM 'SIGNED_ARCHIVE_CAPABILITY_CONFIRMED'
   OR q->'archive_data_read' IS DISTINCT FROM 'false'::jsonb OR q?'members'
   OR jsonb_typeof(q->'capability_valid_until') IS DISTINCT FROM 'number'
   OR coalesce(q->>'capability_valid_until','')!~'^\d{10}$' THEN RETURN NULL; END IF;
  IF (q->>'capability_valid_until')::bigint<r.expires
   OR to_timestamp((q->>'capability_valid_until')::bigint)>least(d.expires_at,at_time+interval '20 minutes')
  THEN RETURN NULL; END IF;
 ELSE
  IF q->>'status' IS DISTINCT FROM 'SIGNED_FROZEN_WORK_ARCHIVE_EXPORTED'
   OR q->'archive_data_read' IS DISTINCT FROM 'true'::jsonb
   OR jsonb_typeof(q->'members') IS DISTINCT FROM 'array' OR q?'capability_valid_until' THEN RETURN NULL; END IF;
  IF jsonb_array_length(q->'members')<>128 THEN RETURN NULL; END IF;
 END IF;
 secret:=reality_internal.ppf_employee_delivery_secret_v1(d.vault_key_id);
 IF secret->>'purpose' IS DISTINCT FROM 'EXACT_BENCHMARK_WORK_ARCHIVE_V1'
 OR coalesce(secret->>'seed','')!~'^[0-9a-f]{64}$' THEN RETURN NULL; END IF;
 receipt:='sha256:'||encode(sha256(convert_to(q::text,'UTF8')),'hex');
 IF receipt IS DISTINCT FROM p_response->>'receipt_sha256' OR
  (r.verified_response_sha256 IS NOT NULL AND r.verified_response_sha256 IS DISTINCT FROM receipt)
 THEN RETURN NULL; END IF;
 req:=reality_internal.work_archive_bridge_request_text_v1(r.phase,r.owner_id,r.inventory_sha256,
  r.deployment_id,r.manifest_sha256,r.key_id,r.approval_receipt_sha256,r.nonce,r.expires);
 packet:=concat_ws(chr(10),'reality-work-archive-response-v1',req,receipt);
 signature:=encode(extensions.hmac(convert_to(packet,'UTF8'),decode(secret->>'seed','hex'),'sha256'),'hex');
 IF signature IS DISTINCT FROM p_response->>'mac' OR r.expires<=extract(epoch FROM clock_timestamp()) THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('payload',q,'receipt_sha256',receipt);
END $verify$;
REVOKE ALL ON FUNCTION reality_internal.verify_exact_work_archive_bridge_response_v1(text,uuid,text,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Called only by the actual private archive writer after exact native stage,
-- inside that transaction; never invoke independently from the application.
CREATE FUNCTION reality_internal.seal_exact_work_archive_export_response_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_response jsonb
) RETURNS boolean LANGUAGE plpgsql SET search_path='' AS $seal$
DECLARE verified jsonb;
BEGIN
 verified:=reality_internal.verify_exact_work_archive_bridge_response_v1(
  'export',p_owner,p_inventory,p_deployment,p_approval,p_response);
 IF verified IS NULL THEN RETURN false; END IF;
 UPDATE reality_internal.isolate_work_archive_bridge_request_v1
  SET verified_response_sha256=verified->>'receipt_sha256',verified_at=coalesce(verified_at,clock_timestamp())
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment AND phase='export'
  AND approval_receipt_sha256=p_approval AND (verified_response_sha256 IS NULL OR verified_response_sha256=verified->>'receipt_sha256');
 RETURN FOUND;
END $seal$;
REVOKE ALL ON FUNCTION reality_internal.seal_exact_work_archive_export_response_v1(uuid,text,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_mint_exact_work_archive_challenge_v1(p_owner uuid,p_inventory text,p_deployment text)
 RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' AS $call$
 SELECT reality_internal.mint_exact_work_archive_bridge_request_v1('challenge',p_owner,p_inventory,p_deployment,NULL);
$call$;

CREATE FUNCTION public.reality_verify_exact_work_archive_challenge_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_response jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $call$
DECLARE verified jsonb;
BEGIN
 verified:=reality_internal.verify_exact_work_archive_bridge_response_v1('challenge',p_owner,p_inventory,p_deployment,NULL,p_response);
 IF verified IS NULL THEN RETURN NULL; END IF;
 UPDATE reality_internal.isolate_work_archive_bridge_request_v1
  SET verified_response_sha256=verified->>'receipt_sha256',verified_at=coalesce(verified_at,clock_timestamp()),
      capability_expires_at=to_timestamp((verified#>>'{payload,capability_valid_until}')::bigint)
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment AND phase='challenge'
  AND (verified_response_sha256 IS NULL OR verified_response_sha256=verified->>'receipt_sha256');
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN reality_internal.read_exact_work_archive_donor_capability_v1(
  p_owner,p_inventory,p_deployment,verified#>>'{payload,manifest_sha256}')-'source_key_id';
END $call$;

CREATE FUNCTION public.reality_mint_exact_work_archive_export_request_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text
) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' AS $call$
 SELECT reality_internal.mint_exact_work_archive_bridge_request_v1('export',p_owner,p_inventory,p_deployment,p_approval);
$call$;
REVOKE ALL ON FUNCTION public.reality_mint_exact_work_archive_challenge_v1(uuid,text,text),
 public.reality_verify_exact_work_archive_challenge_v1(uuid,text,text,jsonb),
 public.reality_mint_exact_work_archive_export_request_v1(uuid,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_mint_exact_work_archive_challenge_v1(uuid,text,text),
 public.reality_verify_exact_work_archive_challenge_v1(uuid,text,text,jsonb),
 public.reality_mint_exact_work_archive_export_request_v1(uuid,text,text,text) TO service_role;
COMMIT;
