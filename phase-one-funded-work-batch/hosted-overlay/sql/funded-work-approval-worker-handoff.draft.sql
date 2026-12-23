BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'FUNDED_WORK_HANDOFF_ISOLATE_REQUIRED'; END IF;
END $guard$;

CREATE FUNCTION public.reality_read_current_funded_work_wake_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text,p_fingerprint text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $wake$
DECLARE w reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR coalesce(p_inventory,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_capability_sha256,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_deployment,'')!~'^dpl_[a-zA-Z0-9]{8,96}$'
 OR (p_approval IS NULL)=(p_fingerprint IS NULL)
 THEN RETURN NULL; END IF;
 SELECT f.* INTO w FROM reality_internal.isolate_work_batch_funded_v1 f
 JOIN reality_internal.isolate_ppf_openai_trial_v1 t USING(trial_id)
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
  ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=
     (f.owner_id,f.inventory_sha256,f.deployment_id,f.approval_sha256)
 JOIN reality_internal.isolate_work_backlog_batch_binding_v1 b
  ON (b.owner_id,b.inventory_sha256,b.deployment_id,b.manifest_sha256)=
     (c.owner_id,c.inventory_sha256,c.deployment_id,c.manifest_sha256)
 WHERE (f.owner_id,f.inventory_sha256,f.deployment_id)=(p_owner,p_inventory,p_deployment)
 AND f.capability_sha256=p_capability_sha256 AND t.capability_sha256=p_capability_sha256
 AND (CASE WHEN p_approval IS NULL THEN f.review_sha256=p_fingerprint ELSE f.approval_sha256=p_approval END)
 AND t.owner_id=p_owner AND t.deployment_id=p_deployment
 AND t.revoked_at IS NULL AND t.approved_at<=clock_timestamp() AND t.expires_at>clock_timestamp()
 AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
 AND b.revoked_at IS NULL AND b.expires_at>clock_timestamp()
 AND c.readiness_sha256=b.readiness_sha256 AND b.bound_at<=c.approved_at
 AND reality_internal.has_current_work_batch_transport_proof_v1(c.owner_id,c.inventory_sha256,c.deployment_id,b.readiness_sha256)
 FOR SHARE OF f,t,c,b NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','CURRENT_FUNDED_WORK_WAKE','trial_id',w.trial_id,
  'approval_receipt_sha256',w.approval_sha256,'execution_authorized',false);
END $wake$;

CREATE TABLE reality_internal.isolate_work_collective_advisory_v1(
 trial_id uuid PRIMARY KEY REFERENCES reality_internal.isolate_work_batch_funded_v1(trial_id),
 snapshot_sha256 text NOT NULL, result jsonb NOT NULL, saved_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE reality_internal.isolate_work_collective_advisory_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_collective_advisory_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_record_collective_work_advisory_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text,p_result jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $save$
DECLARE w jsonb; snap text; lease uuid;
BEGIN
 IF jsonb_typeof(p_result) IS DISTINCT FROM 'object' OR octet_length(p_result::text)>48000
 OR p_result->>'status' IS DISTINCT FROM 'COLLECTIVE_INDEX_ADVISORY_UNVERIFIED'
 OR p_result->'resolved_originals' IS DISTINCT FROM '0'::jsonb
 OR p_result->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR p_result->'job_readiness_verified' IS DISTINCT FROM 'false'::jsonb
 OR jsonb_typeof(p_result->'advisory') IS DISTINCT FROM 'object'
 OR (p_result->'advisory') ?| ARRAY['pre_shift_proposal','execution_authorized','job_readiness_verified']
 OR (p_result->'signal_receipt')->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR (p_result->'signal_receipt')->'semantic_accuracy_verified' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(p_result->>'packet_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_result->>'snapshot_sha256','')!~'^sha256:[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 w:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);
 IF w->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE' THEN RETURN NULL; END IF;
 lease:=(w->>'trial_id')::uuid;
 SELECT c.snapshot_sha256 INTO snap FROM reality_internal.isolate_work_batch_funded_call_v1 c
 WHERE c.trial_id=lease AND c.event_id=lease AND c.claim_id=lease
 AND c.snapshot_sha256=p_result->>'snapshot_sha256' AND c.recorded_response IS NOT NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.isolate_work_collective_advisory_v1(trial_id,snapshot_sha256,result)
 VALUES(lease,snap,p_result) ON CONFLICT (trial_id) DO NOTHING;
 IF NOT EXISTS (SELECT FROM reality_internal.isolate_work_collective_advisory_v1 a
  WHERE a.trial_id=lease AND a.snapshot_sha256=snap AND a.result=p_result)
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','COLLECTIVE_ADVISORY_DURABLY_SAVED','execution_authorized',false,'job_readiness_verified',false);
END $save$;
REVOKE ALL ON FUNCTION public.reality_read_current_funded_work_wake_v1(uuid,text,text,text,text,text),
 public.reality_record_collective_work_advisory_v1(uuid,text,text,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_current_funded_work_wake_v1(uuid,text,text,text,text,text),
 public.reality_record_collective_work_advisory_v1(uuid,text,text,text,text,jsonb) TO service_role;
COMMIT;
