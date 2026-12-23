BEGIN;
DO $guard$ BEGIN IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RAISE EXCEPTION 'ISOLATE_REQUIRED'; END IF; END $guard$;
ALTER TABLE reality_internal.isolate_work_exact_archive_holds_v1 ADD COLUMN revalidation_scope_draft jsonb;
CREATE OR REPLACE FUNCTION reality_internal.verify_exact_work_archive_bridge_response_v1(p_phase text, p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_response jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
      'archive_data_read','execution_authorized','members','capability_valid_until','matched_count','missing_original_member_hashes'])<>'{}'::jsonb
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
   OR q->'archive_data_read' IS DISTINCT FROM 'false'::jsonb OR q?'members' OR q?'matched_count' OR q?'missing_original_member_hashes'
   OR jsonb_typeof(q->'capability_valid_until') IS DISTINCT FROM 'number'
   OR coalesce(q->>'capability_valid_until','')!~'^\d{10}$' THEN RETURN NULL; END IF;
  IF (q->>'capability_valid_until')::bigint<r.expires
   OR to_timestamp((q->>'capability_valid_until')::bigint)>least(d.expires_at,at_time+interval '20 minutes')
  THEN RETURN NULL; END IF;
 ELSIF q->>'status'='SIGNED_FROZEN_WORK_ARCHIVE_UNAVAILABLE' THEN
  IF q->'archive_data_read' IS DISTINCT FROM 'false'::jsonb OR q?'members' OR q?'capability_valid_until'
   OR jsonb_typeof(q->'matched_count') IS DISTINCT FROM 'number'
   OR coalesce(q->>'matched_count','')!~'^(0|[1-9][0-9]{0,2})$' THEN RETURN NULL; END IF;
  IF (q->>'matched_count')::integer NOT BETWEEN 0 AND 127 THEN RETURN NULL; END IF;
  IF q?'missing_original_member_hashes' THEN
   IF jsonb_typeof(q->'missing_original_member_hashes') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
   IF jsonb_array_length(q->'missing_original_member_hashes')<>128-(q->>'matched_count')::integer
    OR EXISTS(SELECT FROM jsonb_array_elements_text(q->'missing_original_member_hashes') z(v)
     WHERE coalesce(z.v,'')!~'^sha256:[a-f0-9]{64}
 ELSE
  IF q?'matched_count' OR q?'missing_original_member_hashes' OR q->>'status' IS DISTINCT FROM 'SIGNED_FROZEN_WORK_ARCHIVE_EXPORTED'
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
END $function$
)
    OR (SELECT count(DISTINCT z.v) FROM jsonb_array_elements_text(q->'missing_original_member_hashes') z(v))
       <>jsonb_array_length(q->'missing_original_member_hashes') THEN RETURN NULL; END IF;
  END IF;
 ELSE
  IF q?'matched_count' OR q->>'status' IS DISTINCT FROM 'SIGNED_FROZEN_WORK_ARCHIVE_EXPORTED'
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
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_stage_exact_work_archive_response_v1(p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_response jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v jsonb; members jsonb; b reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE;
 saved reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE;
 n int; n_unique int; n_work int; n_stale int; n_settled int; rec text; exp_work int; exp_stale int; exp_settled int; missing jsonb; draft jsonb; h_digest text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR jsonb_typeof(p_response) IS DISTINCT FROM 'object' OR octet_length(p_response::text)>524288
 THEN RETURN NULL; END IF;
 -- Verification obtains the same owner/ticket locks used by revocation,
 -- reads current exact readiness, and rechecks the signed donor request.
 v:=reality_internal.verify_exact_work_archive_bridge_response_v1('export',p_owner,p_inventory,p_deployment,p_approval,p_response);
 IF v IS NULL THEN RETURN NULL; END IF;
 IF EXISTS(SELECT FROM reality_internal.isolate_work_exact_archive_holds_v1 h
  WHERE (h.owner_id,h.inventory_sha256,h.deployment_id,h.approval_sha256)=(p_owner,p_inventory,p_deployment,p_approval))
 THEN RETURN jsonb_build_object('status','ARCHIVE_EXACT_SNAPSHOT_HOLD','execution_authorized',false); END IF;
 IF v#>>'{payload,status}'='SIGNED_FROZEN_WORK_ARCHIVE_UNAVAILABLE' THEN
  IF EXISTS(SELECT FROM reality_internal.isolate_work_exact_archive_receipt_v1 a
   WHERE (a.owner_id,a.inventory_sha256,a.deployment_id,a.approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval))
  THEN RETURN NULL; END IF;
  missing:=v#>'{payload,missing_original_member_hashes}';
  IF missing IS NOT NULL THEN
   SELECT * INTO b FROM reality_internal.isolate_work_backlog_baseline_v1
    WHERE owner_id=p_owner AND source_inventory_sha256=p_inventory AND manifest_sha256=v#>>'{payload,manifest_sha256}'
    FOR SHARE NOWAIT;
   IF NOT FOUND OR (SELECT count(*) FROM jsonb_array_elements(b.opaque_members) x(m)
     WHERE missing?(x.m->>0))<>jsonb_array_length(missing) THEN RETURN NULL; END IF;
   SELECT coalesce(jsonb_agg(x.m->>0 ORDER BY x.m->>0),'[]'::jsonb) INTO draft
   FROM jsonb_array_elements(b.opaque_members) x(m)
   WHERE missing?(x.m->>0) AND x.m->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED');
   IF jsonb_array_length(draft)>0 THEN
    h_digest:='sha256:'||encode(sha256(convert_to(jsonb_build_array('work-revalidation-scope-draft-v1',p_owner,p_inventory,p_deployment,
     p_approval,b.manifest_sha256,v->>'receipt_sha256',draft)::text,'UTF8')),'hex');
    draft:=jsonb_build_object('status','EXACT_REVALIDATION_SCOPE_DRAFT',
     'member_hashes',draft,'scope_draft_sha256',h_digest,'same_original_approval_sha256',p_approval,
     'source_read_authorized',false,'model_spend_authorized',false,'execution_authorized',false);
   ELSE draft:=NULL; END IF;
  END IF;
  INSERT INTO reality_internal.isolate_work_exact_archive_holds_v1
   (owner_id,inventory_sha256,deployment_id,approval_sha256,manifest_sha256,donor_receipt_sha256,matched_count,revalidation_scope_draft)
  VALUES(p_owner,p_inventory,p_deployment,p_approval,v#>>'{payload,manifest_sha256}',v->>'receipt_sha256',
   (v#>>'{payload,matched_count}')::integer,draft)
  ON CONFLICT(owner_id,inventory_sha256,deployment_id,approval_sha256) DO NOTHING;
  RETURN jsonb_build_object('status','ARCHIVE_EXACT_SNAPSHOT_HOLD','execution_authorized',false);
 END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_baseline_v1
 WHERE owner_id=p_owner AND source_inventory_sha256=p_inventory
 AND manifest_sha256=v#>>'{payload,manifest_sha256}' AND finding_count=128
 FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 members:=v#>'{payload,members}';
 IF jsonb_typeof(members) IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 IF jsonb_array_length(members)<>128 THEN RETURN NULL; END IF;
 WITH incoming AS (
  SELECT x,'sha256:'||encode(sha256(convert_to(x->>'source_identity','UTF8')),'hex') as member
  FROM jsonb_array_elements(members) q(x)
 ), pins AS (SELECT j FROM jsonb_array_elements(b.opaque_members) q(j))
 SELECT count(*),count(DISTINCT member),
  count(*) FILTER(WHERE x->>'disposition' IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')),
  count(*) FILTER(WHERE x->>'disposition'='SOURCE_NO_LONGER_CURRENT'),
  count(*) FILTER(WHERE x->>'disposition'='SETTLED_NO_REPLAY')
 INTO n,n_unique,n_work,n_stale,n_settled
 FROM incoming i JOIN pins p ON j->>0=i.member AND j->>1=x->>'evidence_sha256'
  AND j->>2=x->>'source_family' AND j->>3=x->>'disposition'
  AND (j->>4)::timestamptz=(x->>'first_discovered_at')::timestamptz
 WHERE jsonb_typeof(x)='object' AND x?&ARRAY['source_identity','evidence_sha256','source_family','disposition',
  'first_discovered_at','source_observed_at','source_ref','employee','title']
 AND x-ARRAY['source_identity','evidence_sha256','source_family','disposition','first_discovered_at','source_observed_at',
  'source_ref','employee','title']='{}'::jsonb
 AND length(x->>'source_identity') BETWEEN 1 AND 512
 AND length(x->>'source_ref') BETWEEN 1 AND 1024
 AND length(x->>'employee') BETWEEN 1 AND 64
 AND length(x->>'title') BETWEEN 1 AND 512
 AND (x->>'first_discovered_at')::timestamptz<=clock_timestamp()
 AND isfinite((x->>'source_observed_at')::timestamptz);
 SELECT count(*) FILTER(WHERE x->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')),
          count(*) FILTER(WHERE x->>3='SOURCE_NO_LONGER_CURRENT'),
          count(*) FILTER(WHERE x->>3='SETTLED_NO_REPLAY')
 INTO exp_work,exp_stale,exp_settled FROM jsonb_array_elements(b.opaque_members) z(x);
 IF exp_work+exp_stale+exp_settled<>b.finding_count
 OR (n,n_unique,n_work,n_stale,n_settled) IS DISTINCT FROM (b.finding_count,b.finding_count,exp_work,exp_stale,exp_settled)
 THEN RETURN NULL; END IF;
 rec:='sha256:'||encode(sha256(convert_to(jsonb_build_array('approved-original-work-archive-v1',
  p_owner,p_inventory,p_deployment,p_approval,b.manifest_sha256,v->>'receipt_sha256')::text,'UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_exact_archive_receipt_v1
 VALUES(p_owner,p_inventory,p_deployment,p_approval,b.manifest_sha256,v->>'receipt_sha256',rec,members,n_work,clock_timestamp())
 ON CONFLICT (owner_id,inventory_sha256,deployment_id) DO NOTHING;
 SELECT * INTO saved FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
 AND approval_receipt_sha256=p_approval AND manifest_sha256=b.manifest_sha256
 AND archive_receipt_sha256=rec AND donor_receipt_sha256=v->>'receipt_sha256' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF reality_internal.seal_exact_work_archive_export_response_v1(p_owner,p_inventory,p_deployment,p_approval,p_response)
  IS DISTINCT FROM true THEN RAISE EXCEPTION 'ARCHIVE_RECEIPT_SEAL_UNCONFIRMED'; END IF;
 RETURN jsonb_build_object('status','ARCHIVE_EXACT_METADATA_STAGED','owner_id',p_owner,'inventory_sha256',p_inventory,
  'deployment_id',p_deployment,'approval_receipt_sha256',p_approval,'manifest_sha256',b.manifest_sha256,
  'donor_receipt_sha256',saved.donor_receipt_sha256,'archive_receipt_sha256',rec,
  'staged_count',b.finding_count,'work_eligible_count',n_work,'execution_authorized',false,'provider_fresh_read_authorized',false,
  'model_spend_authorized',false,'shift_authorized',false);
END $function$
;
CREATE OR REPLACE FUNCTION public.reality_read_owner_exact_work_recovery_v1(p_owner uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE h record;
BEGIN
 IF p_owner IS NULL OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL; END IF;
 SELECT a.matched_count,b.finding_count,a.recorded_at,c.revoked_at,c.expires_at,a.revalidation_scope_draft,
  EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1 k WHERE k.trial_id=f.trial_id) reserved
 INTO h
 FROM reality_internal.isolate_work_exact_archive_holds_v1 a
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
 ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256,c.manifest_sha256)=
    (a.owner_id,a.inventory_sha256,a.deployment_id,a.approval_sha256,a.manifest_sha256)
 JOIN reality_internal.isolate_work_backlog_baseline_v1 b
 ON (b.owner_id,b.source_inventory_sha256,b.manifest_sha256)=(a.owner_id,a.inventory_sha256,a.manifest_sha256)
 JOIN reality_internal.isolate_work_batch_funded_v1 f
 ON (f.owner_id,f.inventory_sha256,f.deployment_id,f.approval_sha256)=
    (a.owner_id,a.inventory_sha256,a.deployment_id,a.approval_sha256)
 WHERE a.owner_id=p_owner AND b.finding_count=128 AND a.recorded_at<=clock_timestamp()
 AND NOT EXISTS(SELECT FROM reality_internal.isolate_work_exact_archive_receipt_v1 ar
  WHERE (ar.owner_id,ar.inventory_sha256,ar.deployment_id,ar.approval_receipt_sha256)=
   (a.owner_id,a.inventory_sha256,a.deployment_id,a.approval_sha256))
 ORDER BY a.recorded_at DESC,a.approval_sha256
 LIMIT 1;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','NO_EXACT_WORK_RECOVERY_HOLD','execution_authorized',false); END IF;
 RETURN jsonb_build_object('status','EXACT_WORK_RECOVERY_NEEDS_RECONCILIATION',
  'matched_count',h.matched_count,'unmatched_count',h.finding_count-h.matched_count,'finding_count',h.finding_count,
  'original_approval_recorded',true,'original_approval_current',h.revoked_at IS NULL AND h.expires_at>clock_timestamp(),
  'can_continue_with_updated_evidence',false,'can_split_batch',false,'updated_scope_review_ready',false,
  'next_action','RECONCILE_EXACT_CHANGED_MEMBERS_AND_PREPARE_REVIEW',
  'revalidation_scope_draft_count',coalesce(jsonb_array_length(h.revalidation_scope_draft->'member_hashes'),0),
  'model_reservation_recorded',h.reserved,'execution_authorized',false);
END $function$
;
COMMIT;
