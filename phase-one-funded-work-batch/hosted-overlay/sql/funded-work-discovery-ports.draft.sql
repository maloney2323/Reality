BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'FUNDED_DISCOVERY_ISOLATE_REQUIRED'; END IF;
END $guard$;

-- Bind an existing batch event to its signed scope. Queue messages carry only
-- the event identity, not source credentials, links or scope.
CREATE FUNCTION public.reality_read_funded_discovery_event_scope_v1(
 p_owner uuid,p_event uuid,p_evidence text,p_deployment text,p_capability_sha256 text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $scope$
DECLARE l reality_internal.archived_work_event_approval_v1%ROWTYPE;
 w jsonb;
BEGIN
 SELECT * INTO l FROM reality_internal.archived_work_event_approval_v1
 WHERE (owner_id,event_id,deployment_id)=(p_owner,p_event,p_deployment) FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 w:=public.reality_read_current_funded_work_wake_v1(p_owner,l.inventory_sha256,p_deployment,l.approval_receipt_sha256,p_capability_sha256,NULL);
 IF w->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE' OR
  reality_internal.read_isolate_backlog_member_scope_v1(p_owner,l.inventory_sha256,p_deployment,l.approval_receipt_sha256,
   p_event,p_evidence,NULL)->>'status' IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE' THEN RETURN NULL; END IF;
 RETURN w||jsonb_build_object('owner_id',p_owner,'inventory_sha256',l.inventory_sha256,'deployment_id',p_deployment);
END $scope$;

-- Read and record ports for the existing Auto Trigger. Reuse the original
-- checkpoint, bounded scope, and durable fresh-read fields. This does not
-- create Work, grant execution, produce verifier evidence, or accept URLs
-- from model output.
CREATE FUNCTION public.reality_funded_discovery_step_v1(
 p_phase text,p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text,
 p_event uuid,p_evidence text,p jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $port$
DECLARE
 w jsonb; m jsonb; c jsonb; common jsonb; row_data jsonb; opt jsonb; remote jsonb;
 a reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 v reality_internal.external_universe_inquiry_v1%ROWTYPE;
 src text; opt_hash text; dt text; decision jsonb; out_receipt text; proof text;
 t timestamptz; known timestamptz; picked boolean; out_value jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL OR p_event IS NULL
 OR coalesce(p_phase,'') NOT IN ('claim','read','access','commit','record') OR jsonb_typeof(p) IS DISTINCT FROM 'object'
 OR octet_length(p::text)>18000 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 w:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);
 IF w->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE' THEN RETURN NULL; END IF;
 m:=reality_internal.read_isolate_backlog_member_scope_v1(p_owner,p_inventory,p_deployment,p_approval,p_event,p_evidence,NULL);
 IF m->>'status' IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE' THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1
 WHERE (event_id,owner_id,evidence_receipt_sha256)=(p_event,p_owner,p_evidence) AND source_provider='reality-employee-work';
 IF NOT FOUND OR a.observation IS NULL OR length(a.observation) NOT BETWEEN 1 AND 1600 OR
  a.observation IS DISTINCT FROM reality_internal.read_ppf_exact_employee_evidence_v1(
   a.event_id,a.owner_id,a.source_ref,a.provider_revision_sha256,a.known_at)
 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('exact-employee-inquiry:'||p_event::text,0));
 SELECT * INTO v FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=p_event FOR UPDATE NOWAIT;
 IF NOT FOUND OR v.exact_evidence_checkpoint->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
 OR v.exact_evidence_checkpoint->>'evidence_receipt_sha256' IS DISTINCT FROM p_evidence
 OR v.exact_evidence_checkpoint->>'snapshot_sha256' IS DISTINCT FROM v.snapshot_sha256 THEN RETURN NULL; END IF;
 IF v.receipt IS NOT NULL THEN
  IF p_phase='claim' AND v.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
   AND v.receipt->>'funded_discovery_approval_sha256'=p_approval
  THEN RETURN jsonb_build_object('status','FUNDED_DISCOVERY_RECOVERED','receipt',v.receipt); END IF;
  RETURN NULL;
 END IF;
 -- Reuse the installed continuation: it admits only original questions from
 -- the collective pass, at the same claim and unchanged meter snapshot.
 IF p_phase='claim' THEN
  RETURN public.reality_claim_funded_work_member_continuation_v1(
   p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,p_event,p_evidence);
 END IF;
 t:=clock_timestamp();
 IF v.claim_id IS NULL OR v.claim_until<=t OR p->>'claim_id' IS DISTINCT FROM v.claim_id::text
 OR p->>'snapshot_sha256' IS DISTINCT FROM v.snapshot_sha256 THEN RETURN NULL; END IF;
 SELECT d.source_ref INTO src FROM reality_internal.read_work_archive_observations_v1(p_owner,p_inventory,p_deployment,p_approval) d
 WHERE 'sha256:'||encode(sha256(convert_to(d.source_identity,'UTF8')),'hex')=m->>'member_sha256'
  AND d.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
  AND d.source_ref ~ '^https://github[.]com/maloney2323/Reality/(issues|pull)/[1-9][0-9]{0,8}$';
 common:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',p_owner,'event_id',p_event,
  'source_ref',a.source_ref,'evidence_receipt_sha256',p_evidence,'claim_id',v.claim_id,
  'read_only',true,'model_inquiry_authorized',true,'execution_authorized',false,
  'external_actions_authorized',false,'installation_authorized',false,'production_changed',false);
 IF src IS NOT NULL THEN
  opt_hash:='sha256:'||encode(sha256(convert_to(jsonb_build_array('funded-discovery-source-v1',
   p_approval,p_event,p_evidence,v.claim_id,v.snapshot_sha256,src)::text,'UTF8')),'hex');
  opt:=jsonb_build_object('id','read_1','owner_id',p_owner,'source_ref',a.source_ref,
    'basis_sha256',opt_hash,'description','Read the current version of this exact authorized repository record.',
    'read_only',true,'exact_read_authorized',true,'max_cost_units',1);
 END IF;
 picked:=p ? 'evidence_option_id' OR p ? 'evidence_option_sha256';
 IF picked AND (opt_hash IS NULL OR p->>'evidence_option_id' IS DISTINCT FROM 'read_1'
  OR p->>'evidence_option_sha256' IS DISTINCT FROM opt_hash) THEN RETURN NULL; END IF;
 IF p_phase IN ('access','commit') AND NOT picked THEN RETURN NULL; END IF;
 IF p_phase='access' THEN
  IF v.selected_read_sha256 IS NOT NULL AND v.selected_read_sha256 IS DISTINCT FROM opt_hash THEN RETURN NULL; END IF;
  IF v.fresh_read_observation IS NOT NULL THEN
   RETURN common||jsonb_build_object('status','FUNDED_DISCOVERY_SOURCE_ALREADY_RECORDED',
     'observation_receipt_sha256',v.fresh_read_observation->>'observation_receipt_sha256'); END IF;
  IF v.fresh_read_id IS NULL THEN
   UPDATE reality_internal.external_universe_inquiry_v1 SET fresh_read_id=gen_random_uuid(),selected_read_sha256=opt_hash
   WHERE event_id=p_event RETURNING * INTO v;
  END IF;
  RETURN common||jsonb_build_object('status','FUNDED_DISCOVERY_EXACT_SOURCE_CURRENT','read_id',v.fresh_read_id,'source_url',src);
 END IF;
 IF p_phase='commit' THEN
  remote:=p->'remote';
  IF v.selected_read_sha256 IS DISTINCT FROM opt_hash OR v.fresh_read_id IS NULL
  OR p->>'read_id' IS DISTINCT FROM v.fresh_read_id::text OR jsonb_typeof(remote) IS DISTINCT FROM 'object'
  OR (remote-ARRAY['source_url','provider_proof_sha256','checked_at','effective_at','observation'])<>'{}'::jsonb
  OR remote->>'source_url' IS DISTINCT FROM src OR coalesce(remote->>'provider_proof_sha256','')!~'^sha256:[a-f0-9]{64}$'
  OR coalesce(length(remote->>'observation'),0) NOT BETWEEN 1 AND 1600 THEN RETURN NULL; END IF;
  BEGIN known:=(remote->>'checked_at')::timestamptz;
  EXCEPTION WHEN datetime_field_overflow OR invalid_datetime_format THEN RETURN NULL; END;
  IF known IS NULL OR known<a.known_at OR known>t THEN RETURN NULL; END IF;
  IF v.fresh_read_observation IS NOT NULL THEN
   RETURN common||jsonb_build_object('status','FUNDED_DISCOVERY_SOURCE_ALREADY_RECORDED',
     'observation_receipt_sha256',v.fresh_read_observation->>'observation_receipt_sha256'); END IF;
  proof:='sha256:'||encode(sha256(convert_to(jsonb_build_array('funded-discovery-receipt-v1',p_approval,p_event,
    v.fresh_read_id,opt_hash,remote)::text,'UTF8')),'hex');
  row_data:=jsonb_build_object('owner_id',p_owner,'source_ref',a.source_ref,'source_read_authorized',true,
   'observation_receipt_sha256',proof,'evidence_basis_sha256',remote->>'provider_proof_sha256',
   'known_at',remote->>'checked_at','effective_at',remote->>'effective_at','observation',remote->>'observation');
  UPDATE reality_internal.external_universe_inquiry_v1 SET fresh_read_observation=row_data WHERE event_id=p_event;
  RETURN common||jsonb_build_object('status','FUNDED_DISCOVERY_SOURCE_RECORDED','observation_receipt_sha256',proof);
 END IF;
 IF p_phase='read' THEN
  IF picked AND v.fresh_read_observation IS NULL THEN RETURN common||jsonb_build_object('status','UNIVERSE_FRESH_READ_REQUIRED'); END IF;
  IF picked AND v.selected_read_sha256 IS DISTINCT FROM opt_hash THEN RETURN NULL; END IF;
  row_data:=jsonb_build_object('owner_id',p_owner,'source_ref',a.source_ref,'source_read_authorized',true,
   'observation_receipt_sha256',p_evidence,'evidence_basis_sha256',a.provider_revision_sha256,'observation',a.observation,
   'known_at',to_char(a.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'effective_at',to_char(a.effective_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'));
  RETURN common||jsonb_build_object('status','UNIVERSE_EVIDENCE_WAKE_CURRENT','observations',jsonb_build_array(row_data),
   'authorized_read_options',CASE WHEN opt IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(opt) END)
   ||CASE WHEN picked THEN jsonb_build_object('selected_option_id','read_1','selected_option_sha256',opt_hash,
    'selected_observation',v.fresh_read_observation) ELSE '{}'::jsonb END;
 END IF;
 IF NOT EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1
   WHERE trial_id=(w->>'trial_id')::uuid AND event_id=p_event AND claim_id=v.claim_id
    AND snapshot_sha256=v.snapshot_sha256 AND recorded_response IS NOT NULL)
 OR (picked AND (v.fresh_read_observation IS NULL OR v.selected_read_sha256 IS DISTINCT FROM opt_hash))
 OR (NOT picked AND v.selected_read_sha256 IS NOT NULL)
 OR p ?| ARRAY['forecast_proposal','draft_reconsideration','prior_advisory_receipt_sha256','experience_basis_sha256']
 OR coalesce(p->>'basis_sha256','')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 dt:=p->>'decision_text';
 IF coalesce(octet_length(dt),0) NOT BETWEEN 2 AND 10000
 OR p->>'decision_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(dt,'UTF8')),'hex')
 THEN RETURN NULL; END IF;
 BEGIN decision:=dt::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('defer','suggest')
 OR decision ?| ARRAY['pre_shift_proposal','work_formation','execute','forecast']
 OR (decision->>'mode'='suggest' AND jsonb_typeof(decision->'advisory_review') IS DISTINCT FROM 'object')
 OR p#>>'{advisory_signal,output_sha256}' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(to_json(dt)::text,'UTF8')),'hex')
 OR coalesce(p#>>'{advisory_signal,intake_packet}','')!~'^rsp:[0-9a-f]{32}$'
 OR coalesce(p#>>'{advisory_signal,output_packet}','')!~'^rsp:[0-9a-f]{32}$'
 OR coalesce(p#>>'{advisory_signal,intake_transformation}','')!~'^tr:[0-9a-f]{32}$'
 OR coalesce(p#>>'{advisory_signal,output_transformation}','')!~'^tr:[0-9a-f]{32}$' THEN RETURN NULL; END IF;
 out_receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('funded-discovery-advisory-v1',p_approval,p_event,p_evidence,
  v.snapshot_sha256,p->>'basis_sha256',p->>'decision_sha256',v.fresh_read_observation,t)::text,'UTF8')),'hex');
 out_value:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','model_inquiry_authorized',false,
  'funded_discovery_approval_sha256',p_approval,'independently_verified',false,'basis_sha256',p->>'basis_sha256',
  'decision_sha256',p->>'decision_sha256','decision_receipt_sha256',out_receipt,'decision',decision,
  'advisory_signal',p->'advisory_signal'||jsonb_build_object('exact_decision_sha256',p->>'decision_sha256'),
  'recorded_at',to_char(t AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
 UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=out_value WHERE event_id=p_event;
 RETURN out_value;
END $port$;
REVOKE ALL ON FUNCTION public.reality_read_funded_discovery_event_scope_v1(uuid,uuid,text,text,text),
 public.reality_funded_discovery_step_v1(text,uuid,text,text,text,text,uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_funded_discovery_event_scope_v1(uuid,uuid,text,text,text),
 public.reality_funded_discovery_step_v1(text,uuid,text,text,text,text,uuid,text,jsonb) TO service_role;
-- Feed the same current authenticated Chat reader without granting standing
-- delegation. Preserve source revision, revocation, and signal receipt filters.
DO $splice$
DECLARE f regprocedure:='public.reality_read_owner_external_universe_advisories_v1(uuid)'::regprocedure;
 base text; old text:='ELSE g.owner_id IS NOT NULL END';
 replacement text:=$new$WHEN d.receipt ? 'funded_discovery_approval_sha256'
    THEN EXISTS(SELECT FROM reality_internal.archived_work_event_approval_v1 l
     JOIN reality_internal.isolate_work_batch_funded_v1 b ON
      (b.owner_id,b.inventory_sha256,b.deployment_id,b.approval_sha256)=
      (l.owner_id,l.inventory_sha256,l.deployment_id,l.approval_receipt_sha256)
     WHERE l.owner_id=p_owner_id AND l.event_id=a.event_id
       AND l.approval_receipt_sha256=d.receipt->>'funded_discovery_approval_sha256'
       AND d.receipt->'independently_verified'='false'::jsonb
       AND public.reality_read_funded_discovery_event_scope_v1(l.owner_id,l.event_id,a.evidence_receipt_sha256,
        l.deployment_id,b.capability_sha256)->>'status'='CURRENT_FUNDED_WORK_WAKE')
    ELSE g.owner_id IS NOT NULL END$new$;
BEGIN
 base:=pg_get_functiondef(f);
 IF length(base)-length(replace(base,old,''))<>length(old) OR
  strpos(base,'CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY')=0 THEN
  RAISE EXCEPTION 'FUNDED_DISCOVERY_CHAT_READER_SHAPE_CHANGED'; END IF;
 EXECUTE replace(base,old,replacement);
END $splice$;
COMMIT;
