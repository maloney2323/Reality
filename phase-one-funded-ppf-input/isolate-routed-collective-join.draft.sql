-- Install only with the separately qualified validator plus exact updated host;
-- old collective request paths fail closed. Member permit API unchanged.
BEGIN;
DO $guard$
DECLARE f regprocedure;
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 OR to_regprocedure('reality_internal.validate_funded_collective_route_sidecar_v1(jsonb,uuid,uuid,text,text,text,text,text,text,text,jsonb)') IS NULL
 THEN RAISE EXCEPTION 'ISOLATE_ROUTED_COLLECTIVE_PASSIVE_INSTALL_REQUIRED'; END IF;
 f:='public.reality_exact_work_batch_model_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb)'::regprocedure;
 IF encode(sha256(convert_to(pg_get_functiondef(f),'UTF8')),'hex') IS DISTINCT FROM
       'e9fbc4691dadb3cd0cc501f25bd80e463cd71fa261d80124e87821a192d788bd'
 THEN RAISE EXCEPTION 'EXACT_METER_SOURCE_DRIFT'; END IF;
END $guard$;

CREATE TABLE reality_internal.isolate_work_funded_collective_route_v1(
 trial_id uuid PRIMARY KEY, event_id uuid NOT NULL, request_sha256 text NOT NULL,
 scope_sha256 text NOT NULL, snapshot_sha256 text NOT NULL, packet_sha256 text NOT NULL,
 archive_receipt_sha256 text NOT NULL, sidecar jsonb NOT NULL,
 CHECK(trial_id=event_id), CHECK(octet_length(sidecar::text)<=30000),
 FOREIGN KEY(trial_id,event_id,request_sha256)
  REFERENCES reality_internal.isolate_work_batch_funded_call_v1(trial_id,event_id,request_sha256)
);
ALTER TABLE reality_internal.isolate_work_funded_collective_route_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_funded_collective_route_v1 FROM PUBLIC,anon,authenticated,service_role;

ALTER FUNCTION public.reality_exact_work_batch_model_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb)
 SET SCHEMA reality_internal;
REVOKE ALL ON FUNCTION reality_internal.reality_exact_work_batch_model_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.reality_exact_work_batch_model_permit_v1(
 p_phase text,p_capability text,p_trial uuid,p_owner uuid,p_deployment text,p_event uuid,p_evidence text,
 p_snapshot text,p_claim uuid,p_attempt uuid,p_request text,p_input integer,p_output integer,p_response jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $existing_member$
BEGIN
 IF p_event IS NULL THEN RETURN NULL; END IF;
 RETURN reality_internal.reality_exact_work_batch_model_permit_v1(p_phase,p_capability,p_trial,p_owner,p_deployment,p_event,p_evidence,
  p_snapshot,p_claim,p_attempt,p_request,p_input,p_output,p_response);
END $existing_member$;
REVOKE ALL ON FUNCTION public.reality_exact_work_batch_model_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_exact_work_batch_model_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb)
 TO service_role;

CREATE FUNCTION public.reality_exact_routed_work_collective_permit_v1(
 p_phase text,p_capability text,p_trial uuid,p_owner uuid,p_deployment text,p_event uuid,p_evidence text,
 p_snapshot text,p_claim uuid,p_attempt uuid,p_request text,p_input integer,p_output integer,p_response jsonb,p_sidecar jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $routed$
DECLARE w reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 a reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE;
 saved reality_internal.isolate_work_funded_collective_route_v1%ROWTYPE;
 decision jsonb; basis jsonb; has_map boolean;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_trial IS NULL OR p_claim IS DISTINCT FROM p_trial OR p_event IS NOT NULL
 OR coalesce(p_phase,'') NOT IN ('preflight','reserve','record')
 OR coalesce(p_capability,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 SELECT * INTO w FROM reality_internal.isolate_work_batch_funded_v1 f
 WHERE (f.trial_id,f.owner_id,f.deployment_id,f.capability_sha256) =
       (p_trial,p_owner,p_deployment,'sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')) FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 basis:=public.reality_read_funded_work_collective_snapshot_v1(p_owner,w.inventory_sha256,p_deployment,w.approval_sha256,w.capability_sha256);
 IF basis->>'status' IS DISTINCT FROM 'EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT' OR
 basis->>'snapshot_sha256' IS DISTINCT FROM p_snapshot OR basis->>'archive_receipt_sha256' IS DISTINCT FROM p_evidence
 THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.isolate_work_exact_archive_receipt_v1 z
 WHERE (z.owner_id,z.inventory_sha256,z.deployment_id,z.approval_receipt_sha256,z.archive_receipt_sha256,z.manifest_sha256)=
 (p_owner,w.inventory_sha256,p_deployment,w.approval_sha256,p_evidence,basis->>'manifest_sha256') FOR SHARE;
 IF NOT FOUND OR reality_internal.validate_funded_collective_route_sidecar_v1(p_sidecar,p_owner,p_trial,p_deployment,w.approval_sha256,
  p_snapshot,p_evidence,a.manifest_sha256,p_sidecar->>'packet_sha256',p_request,a.archived_members) IS DISTINCT FROM true
 THEN RETURN NULL; END IF;
 SELECT * INTO saved FROM reality_internal.isolate_work_funded_collective_route_v1 r WHERE r.trial_id=p_trial FOR UPDATE NOWAIT;
 has_map:=FOUND;
 IF has_map AND (saved.event_id,saved.request_sha256,saved.snapshot_sha256,saved.archive_receipt_sha256,saved.sidecar)
   IS DISTINCT FROM (p_trial,p_request,p_snapshot,p_evidence,p_sidecar) THEN RETURN NULL; END IF;
 IF NOT has_map AND (p_phase='record' OR EXISTS(
  SELECT FROM reality_internal.isolate_work_batch_funded_call_v1 l WHERE l.trial_id=p_trial AND l.event_id=p_trial))
 THEN RETURN NULL; END IF;

 -- The meter reservation and sidecar insert are one native transaction.
 -- No approval/budget validation is copied or relaxed.
 decision:=reality_internal.reality_exact_work_batch_model_permit_v1(p_phase,p_capability,p_trial,p_owner,p_deployment,NULL,p_evidence,
  p_snapshot,p_claim,p_attempt,p_request,p_input,p_output,p_response);
 IF decision->>'status'='WORK_BATCH_MODEL_CALL_RESERVED' THEN
  IF has_map OR p_phase<>'reserve' OR decision->>'request_sha256' IS DISTINCT FROM p_request
  THEN RAISE EXCEPTION 'ROUTED_METER_RESERVATION_UNBOUND'; END IF;
  INSERT INTO reality_internal.isolate_work_funded_collective_route_v1
  (trial_id,event_id,request_sha256,scope_sha256,snapshot_sha256,packet_sha256,archive_receipt_sha256,sidecar)
  VALUES(p_trial,p_trial,p_request,p_sidecar->>'route_sha256',p_snapshot,p_sidecar->>'packet_sha256',p_evidence,p_sidecar);
 ELSIF decision->>'status' IN ('WORK_BATCH_MODEL_RESPONSE_SAVED','WORK_BATCH_MODEL_RESPONSE_RECOVERED') AND NOT has_map THEN
  RAISE EXCEPTION 'ROUTED_METER_REPLAY_UNBOUND';
 END IF;
 RETURN decision;
END $routed$;
REVOKE ALL ON FUNCTION public.reality_exact_routed_work_collective_permit_v1(
 text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_exact_routed_work_collective_permit_v1(
 text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb,jsonb) TO service_role;

DO $join_existing$
DECLARE f regprocedure; body text; old_fragment text; new_fragment text; remainder text;
BEGIN
 f:='public.reality_record_collective_work_advisory_v1(uuid,text,text,text,text,jsonb)'::regprocedure;
 body:=pg_get_functiondef(f);
 IF encode(sha256(convert_to(body,'UTF8')),'hex') IS DISTINCT FROM
  '71054e2d8c92f2bf3cbf0cc410e1f1a1df3a4f1c0c9281354918ab79ebed2822' THEN
  RAISE EXCEPTION 'EXACT_COLLECTIVE_SAVER_SOURCE_DRIFT'; END IF;
 old_fragment:=$old$ SELECT c.snapshot_sha256 INTO snap FROM reality_internal.isolate_work_batch_funded_call_v1 c
 WHERE c.trial_id=lease AND c.event_id=lease AND c.claim_id=lease
 AND c.snapshot_sha256=p_result->>'snapshot_sha256' AND c.recorded_response IS NOT NULL FOR SHARE NOWAIT;$old$;
 new_fragment:=$new$ SELECT c.snapshot_sha256 INTO snap FROM reality_internal.isolate_work_batch_funded_call_v1 c
 JOIN reality_internal.isolate_work_funded_collective_route_v1 r USING(trial_id,event_id,request_sha256)
 WHERE c.trial_id=lease AND c.event_id=lease AND c.claim_id=lease
 AND c.snapshot_sha256=p_result->>'snapshot_sha256' AND c.recorded_response IS NOT NULL
 AND r.snapshot_sha256=c.snapshot_sha256 AND r.archive_receipt_sha256=c.evidence_sha256
 AND r.packet_sha256=p_result->>'packet_sha256' AND r.request_sha256=p_result->>'request_sha256'
 AND r.scope_sha256=p_result->>'route_sha256' FOR SHARE OF c,r NOWAIT;$new$;
 IF strpos(body,old_fragment)=0 THEN RAISE EXCEPTION 'EXACT_COLLECTIVE_SAVER_ANCHOR_MISSING'; END IF;
 body:=replace(body,old_fragment,new_fragment);
 old_fragment:=$wake$ w:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);$wake$;
 IF strpos(body,old_fragment)=0 THEN RAISE EXCEPTION 'EXACT_COLLECTIVE_SAVER_WAKE_ANCHOR_MISSING'; END IF;
 EXECUTE replace(body,old_fragment,$lock$ PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
$lock$||old_fragment);

 f:='public.reality_claim_funded_work_member_continuation_v1(uuid,text,text,text,text,uuid,text)'::regprocedure;
 body:=pg_get_functiondef(f);
 IF encode(sha256(convert_to(body,'UTF8')),'hex') IS DISTINCT FROM
  '19ea09293112660290de990cb45e90aaa230d98d36cdf87d9b06e0b24ea5e135' THEN
  RAISE EXCEPTION 'EXACT_MEMBER_CLAIM_SOURCE_DRIFT'; END IF;
 old_fragment:=split_part(split_part(body,' -- Match buildCollectiveWorkInquiryPacket:',2),' IF a->>''mode''',1);
 IF length(old_fragment)<500 THEN RAISE EXCEPTION 'EXACT_MEMBER_CLAIM_ANCHOR_MISSING'; END IF;
 old_fragment:=' -- Match buildCollectiveWorkInquiryPacket:'||old_fragment;
 new_fragment:=$new$ -- Delivery resolves a stable ID and exact version through the recorded packet.
 SELECT route.x->>0,a0.result->'advisory' INTO page_id,a
 FROM reality_internal.isolate_work_collective_advisory_v1 a0
 JOIN reality_internal.isolate_work_funded_collective_route_v1 r USING(trial_id)
 JOIN reality_internal.isolate_work_batch_funded_call_v1 f USING(trial_id,event_id,request_sha256)
 JOIN reality_internal.isolate_work_exact_archive_receipt_v1 ar
 ON (ar.owner_id,ar.inventory_sha256,ar.deployment_id,ar.approval_receipt_sha256,ar.archive_receipt_sha256)
    =(p_owner,p_inventory,p_deployment,p_approval,r.archive_receipt_sha256)
 CROSS JOIN LATERAL jsonb_array_elements(r.sidecar->'routes') route(x)
 JOIN LATERAL jsonb_array_elements(ar.archived_members) member(m0)
 ON ('sha256:'||encode(sha256(convert_to(member.m0->>'source_identity','UTF8')),'hex'))=route.x->>1
 AND member.m0->>'evidence_sha256'=route.x->>2
 WHERE a0.trial_id=t AND route.x->>1=m->>'member_sha256'
 AND member.m0->>'disposition' IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
 AND f.event_id=t AND f.claim_id=t AND f.recorded_response IS NOT NULL AND f.evidence_sha256=r.archive_receipt_sha256
 AND f.snapshot_sha256=r.snapshot_sha256 AND a0.snapshot_sha256=r.snapshot_sha256
 AND a0.result->>'status'='COLLECTIVE_INDEX_ADVISORY_UNVERIFIED'
 AND a0.result->>'packet_sha256'=r.packet_sha256 AND a0.result->>'request_sha256'=r.request_sha256
 AND a0.result->>'route_sha256'=r.scope_sha256 FOR SHARE OF a0,r,f,ar NOWAIT;
 IF NOT FOUND OR page_id IS NULL THEN RETURN NULL; END IF;
$new$;
 EXECUTE replace(body,old_fragment,new_fragment);
END $join_existing$;
COMMIT;
