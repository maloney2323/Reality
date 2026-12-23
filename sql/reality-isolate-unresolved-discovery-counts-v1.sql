BEGIN;
DO $guard$ BEGIN
IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RAISE EXCEPTION 'EXACT_DISCOVERY_ISOLATE_REQUIRED'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.reality_isolate_work_backlog_batch_consent_v1(p_owner uuid, p_deployment text, p_session text, p_action text, p_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE b reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE;
 bind reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 at_time timestamptz; deadline timestamptz; fingerprint text; receipt text; state text;
 max_reads integer; settled_count integer; not_current_count integer; unresolved_count integer;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR coalesce(p_deployment,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 OR coalesce(p_session,'')!~'^sha256:[0-9a-f]{64}$' OR coalesce(p_action,'') NOT IN ('read','approve','revoke')
 OR (p_action='read' AND p_fingerprint IS NOT NULL)
 OR (p_action<>'read' AND coalesce(p_fingerprint,'')!~'^sha256:[0-9a-f]{64}$')
 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_baseline_v1 WHERE owner_id=p_owner
 ORDER BY captured_at DESC,source_inventory_sha256 LIMIT 1 FOR SHARE;
 IF NOT FOUND OR b.finding_count<1 OR b.source_ref_count<1 THEN RETURN NULL; END IF;
 at_time:=clock_timestamp();
 SELECT * INTO bind FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND inventory_sha256=b.source_inventory_sha256 AND manifest_sha256=b.manifest_sha256
 AND deployment_id=p_deployment AND bound_at<=at_time AND expires_at>at_time AND revoked_at IS NULL FOR SHARE;
 IF bind.owner_id IS NOT NULL THEN
  IF NOT reality_internal.has_current_work_batch_transport_proof_v1(
   p_owner,b.source_inventory_sha256,p_deployment,bind.readiness_sha256)
  THEN bind:=NULL;
  ELSE
   SELECT least(bind.expires_at,t.expires_at) INTO bind.expires_at
   FROM reality_internal.isolate_work_batch_transport_proof_v1 t
   WHERE t.owner_id=p_owner AND t.inventory_sha256=b.source_inventory_sha256 AND t.deployment_id=p_deployment;
  END IF;
 END IF;
 IF bind.owner_id IS NOT NULL AND p_action='read' AND NOT EXISTS(
  SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 found_consent
  WHERE found_consent.owner_id=p_owner AND found_consent.inventory_sha256=b.source_inventory_sha256 AND found_consent.deployment_id=p_deployment
 ) AND reality_internal.read_current_work_composite_readiness_v1(
  p_owner,b.source_inventory_sha256,p_deployment,bind.readiness_sha256) IS NULL THEN bind:=NULL; END IF;
 IF bind.owner_id IS NOT NULL AND p_action='approve' AND reality_internal.read_current_work_composite_readiness_v1(
  p_owner,b.source_inventory_sha256,p_deployment,bind.readiness_sha256) IS NULL THEN RETURN NULL; END IF;
 SELECT count(*) FILTER(WHERE item->>3='SETTLED_NO_REPLAY'),
        count(*) FILTER(WHERE item->>3='SOURCE_NO_LONGER_CURRENT'),
        count(*) FILTER(WHERE item->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED'))
 INTO settled_count,not_current_count,unresolved_count
 FROM jsonb_array_elements(b.opaque_members) x(item);
 IF settled_count+not_current_count+unresolved_count<>b.finding_count THEN RETURN NULL; END IF;
 -- One read intent and one independent verification intent per member.
 -- This stores consent only. The separately qualified worker must enforce
 -- the per-member dedupe/limit before performing each external read.
 max_reads:=b.finding_count*2;
 fingerprint:='sha256:'||encode(sha256(convert_to(jsonb_build_array('backlog-read-only-investigation-v1',
  p_owner,p_deployment,p_session,b.source_inventory_sha256,b.manifest_sha256,b.finding_count,b.source_ref_count,
  'pinned-repository-and-owner-receipts-only','independent-read-only-verification',max_reads,'no-model-spend-no-execution',
  bind.readiness_sha256,extract(epoch FROM bind.expires_at))::text,'UTF8')),'hex');
 IF p_action<>'read' AND p_fingerprint IS DISTINCT FROM fingerprint THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1
 WHERE owner_id=p_owner AND inventory_sha256=b.source_inventory_sha256 AND deployment_id=p_deployment FOR UPDATE;
 IF c.owner_id IS NOT NULL AND c.review_session_sha256 IS DISTINCT FROM p_session THEN RETURN NULL; END IF;
 IF c.owner_id IS NOT NULL AND p_action='revoke' AND c.revoked_at IS NULL AND
   c.review_fingerprint=fingerprint THEN
   UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=at_time
    WHERE owner_id=p_owner AND inventory_sha256=b.source_inventory_sha256 AND deployment_id=p_deployment RETURNING * INTO c;
 END IF;
 IF bind.owner_id IS NULL THEN
  IF p_action<>'read' THEN RETURN NULL; END IF;
  state:='BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION';
 ELSIF c.owner_id IS NOT NULL THEN
  IF c.review_fingerprint IS DISTINCT FROM fingerprint OR c.expires_at<=at_time THEN RETURN NULL; END IF;
  IF p_action='approve' AND c.revoked_at IS NOT NULL THEN RETURN NULL; END IF;
  state:=CASE WHEN c.revoked_at IS NULL THEN 'BACKLOG_READ_ONLY_CONSENT_RECORDED' ELSE 'BACKLOG_READ_ONLY_CONSENT_REVOKED' END;
 ELSIF p_action='read' THEN
  state:='BACKLOG_READ_ONLY_REVIEW_READY';
 ELSIF p_action='approve' THEN
  at_time:=clock_timestamp();
  deadline:=least(bind.expires_at,at_time+interval '12 hours');
  IF deadline<=at_time THEN RETURN NULL; END IF;
  receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('backlog-investigation-consent-receipt-v1',
   fingerprint,extract(epoch FROM at_time),extract(epoch FROM deadline))::text,'UTF8')),'hex');
  INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1
   (owner_id,inventory_sha256,deployment_id,review_fingerprint,review_session_sha256,manifest_sha256,readiness_sha256,
    approval_receipt_sha256,approved_at,expires_at)
  VALUES(p_owner,b.source_inventory_sha256,p_deployment,fingerprint,p_session,b.manifest_sha256,bind.readiness_sha256,receipt,at_time,deadline)
  RETURNING * INTO c;
  state:='BACKLOG_READ_ONLY_CONSENT_RECORDED';
 ELSE RETURN NULL;
 END IF;
 RETURN jsonb_build_object('status',state,'inventory_sha256',b.source_inventory_sha256,
  'scope_fingerprint',fingerprint,'manifest_sha256',b.manifest_sha256,'finding_count',b.finding_count,'source_count',b.source_ref_count,
  'settled_no_replay_count',settled_count,'not_current_count',not_current_count,'unresolved_count',unresolved_count,'max_read_intents',max_reads,
  'binding_expires_at',bind.expires_at,'consent_expires_at',c.expires_at,
  'receipt',CASE WHEN state='BACKLOG_READ_ONLY_CONSENT_RECORDED' THEN c.approval_receipt_sha256 END,
  'read_only',true,'independent_verification_in_scope',true,'model_spend_authorized',false,
  'job_started',false,'shift_authorized',false,'installation_authorized',false,'external_writes_authorized',false);
END $function$
;
COMMIT;