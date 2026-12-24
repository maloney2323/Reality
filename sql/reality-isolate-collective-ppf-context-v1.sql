-- Review-only candidate. Apply after scoped Work context consent in the isolate,
-- never to Benchmark or as an operational activation.
BEGIN;
DO $guard$
BEGIN
 IF current_user <> 'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR EXISTS (SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1
             WHERE revoked_at IS NULL AND expires_at > clock_timestamp())
 THEN RAISE EXCEPTION 'COLLECTIVE_CONTEXT_PASSIVE_ISOLATE_ONLY'; END IF;
END $guard$;

-- An old context-free reservation is not evidence for a context-aware result.
-- Nullable by design: member and legacy requests retain their existing shape.
ALTER TABLE reality_internal.isolate_work_batch_funded_call_v1
 ADD COLUMN collective_ppf_context_sha256 text CHECK (
   collective_ppf_context_sha256 IS NULL OR collective_ppf_context_sha256~'^sha256:[a-f0-9]{64}$');

CREATE FUNCTION reality_internal.project_funded_collective_ppf_context_v1(
 p_owner uuid, p_inventory text, p_deployment text, p_approval text,
 p_basis jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SET search_path='' AS $fn$
DECLARE approved jsonb; cutoff timestamptz; trial uuid; projected jsonb; digest text;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_basis->>'status' IS DISTINCT FROM 'EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT'
 OR p_basis->>'approval_receipt_sha256' IS DISTINCT FROM p_approval
 OR NOT coalesce(pg_input_is_valid(p_basis->>'observed_at','timestamp with time zone'),false)
 THEN RETURN NULL; END IF;
 cutoff:=(p_basis->>'observed_at')::timestamptz;
 SELECT f.trial_id INTO trial FROM reality_internal.isolate_work_batch_funded_v1 f
 WHERE (f.owner_id,f.inventory_sha256,f.deployment_id,f.approval_sha256)=
       (p_owner,p_inventory,p_deployment,p_approval);
 IF NOT FOUND THEN RETURN NULL; END IF;
 approved:=reality_internal.read_work_approved_context_candidates_v1(
   p_owner,p_inventory,p_deployment,p_approval,cutoff);
 IF jsonb_typeof(approved) IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 -- No new source read: this projects only exact references captured at consent,
 -- using the same scoped readers and temporal eligibility as member inquiry.
 WITH refs AS (
  SELECT x, ord FROM jsonb_array_elements(approved) WITH ORDINALITY p(x,ord)
 ), exact_rows AS (
  SELECT r.ord,r.x->>'receipt' receipt,r.x->>'kind' kind,e.known_at,
   CASE WHEN r.x->>'kind'='HISTORICAL_JUDGMENT' THEN j.statement
        WHEN r.x->>'kind'='VERIFIED_LESSON' THEN v.statement END AS statement,
   CASE WHEN r.x->>'kind'='HISTORICAL_JUDGMENT' THEN j.recorded_at
        WHEN r.x->>'kind'='VERIFIED_LESSON' THEN v.recorded_at END AS recorded_at
  FROM refs r
  JOIN reality_internal.external_business_observation_outbox_v1 e
    ON e.owner_id=p_owner AND e.event_id::text=r.x->>'event'
   AND e.evidence_receipt_sha256=r.x->>'anchor' AND e.source_ref=r.x->>'source_ref'
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(
    e.event_id,e.owner_id,e.evidence_receipt_sha256) s ON true
  LEFT JOIN LATERAL (
    SELECT string_agg(f.x->>'finding','; ' ORDER BY f.o) statement,
           max((i.receipt->>'recorded_at')::timestamptz) recorded_at
    FROM reality_internal.external_universe_inquiry_v1 i
    CROSS JOIN LATERAL jsonb_array_elements(CASE
      WHEN jsonb_typeof(i.receipt#>'{decision,findings}')='array'
      THEN i.receipt#>'{decision,findings}' ELSE '[]'::jsonb END) WITH ORDINALITY f(x,o)
    WHERE r.x->>'kind'='HISTORICAL_JUDGMENT' AND i.event_id=e.event_id
      AND i.receipt->>'decision_receipt_sha256'=r.x->>'receipt'
      AND pg_input_is_valid(i.receipt->>'recorded_at','timestamp with time zone')
  ) j ON true
  LEFT JOIN LATERAL (
    SELECT CASE item#>>'{verification,disposition}'
         WHEN 'CONFIRMED' THEN 'Independently confirmed: '||(item#>>'{observation,claim}')
         WHEN 'DISPROVEN' THEN 'Independently disproven: '||(item#>>'{observation,claim}') END statement,
       CASE WHEN pg_input_is_valid(coalesce(item#>>'{verification,known_at}',item#>>'{verification,verified_at}'),
                                   'timestamp with time zone')
         THEN coalesce(item#>>'{verification,known_at}',item#>>'{verification,verified_at}')::timestamptz END recorded_at
    FROM jsonb_array_elements(reality_internal.read_ppf_verified_experiences_v1(
       p_owner,cutoff,s.scope_id,s.scope_revision,NULL,NULL,e.source_provider)) u(item)
    WHERE r.x->>'kind'='VERIFIED_LESSON' AND item#>>'{observation,observation_id}'=e.event_id::text
      AND item#>>'{verification,receipt_sha256}'=r.x->>'receipt'
  ) v ON true
  UNION ALL
  SELECT r.ord,r.x->>'receipt',r.x->>'kind', (checked.value->>'recorded_at')::timestamptz,
   checked.value->>'statement',(checked.value->>'recorded_at')::timestamptz
  FROM refs r
  CROSS JOIN LATERAL (SELECT reality_internal.project_work_canonical_settlement_candidate_v1(
   p_owner,r.x,cutoff) value WHERE r.x->>'kind'='VERIFIED_SETTLEMENT_LESSON') checked
  WHERE checked.value IS NOT NULL
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'member_sha256',NULL,'kind',CASE WHEN kind IN ('VERIFIED_LESSON','VERIFIED_SETTLEMENT_LESSON')
   THEN 'VERIFIED_EXPERIENCE' ELSE kind END,
  'record_receipt_sha256',receipt,'known_at',to_char(recorded_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'statement',statement) ORDER BY ord),'[]'::jsonb)
 INTO projected FROM exact_rows
 WHERE known_at<=recorded_at AND recorded_at<=cutoff
   AND octet_length(trim(statement)) BETWEEN 1 AND 480;
 -- Do not mislabel a withdrawn/unreadable approved record as an empty grant.
 IF jsonb_array_length(projected)<>jsonb_array_length(approved) THEN RETURN NULL; END IF;
 digest:='sha256:'||encode(sha256(convert_to(jsonb_build_array('collective-ppf-context-v1',
   p_owner,p_inventory,p_deployment,p_approval,trial,
   p_basis->>'manifest_sha256',p_basis->>'archive_receipt_sha256',p_basis->>'snapshot_sha256',
   cutoff,approved,projected)::text,'UTF8')),'hex');
 RETURN jsonb_build_object('status','EXACT_FUNDED_COLLECTIVE_PPF_CONTEXT_CURRENT',
  'owner_id',p_owner,'inventory_sha256',p_inventory,'deployment_id',p_deployment,
  'approval_receipt_sha256',p_approval,'trial_id',trial,'manifest_sha256',p_basis->>'manifest_sha256',
  'archive_receipt_sha256',p_basis->>'archive_receipt_sha256','snapshot_sha256',p_basis->>'snapshot_sha256',
  'context_sha256',digest,'as_known_at',to_char(cutoff AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'read_only',true,'new_source_access_authorized',false,'execution_authorized',false,'entries',projected);
END $fn$;
REVOKE ALL ON FUNCTION reality_internal.project_funded_collective_ppf_context_v1(uuid,text,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_read_funded_work_collective_context_snapshot_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $fn$
DECLARE basis jsonb; ctx jsonb;
BEGIN
 basis:=public.reality_read_funded_work_collective_snapshot_v1(
  p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256);
 ctx:=reality_internal.project_funded_collective_ppf_context_v1(p_owner,p_inventory,p_deployment,p_approval,basis);
 IF ctx IS NULL THEN RETURN NULL; END IF;
 RETURN basis||jsonb_build_object('owner_id',p_owner,'inventory_sha256',p_inventory,
   'deployment_id',p_deployment,'trial_id',ctx->>'trial_id','ppf_context',ctx);
END $fn$;

CREATE FUNCTION public.reality_exact_work_collective_context_permit_v1(
 p_phase text,p_capability text,p_trial uuid,p_owner uuid,p_deployment text,p_event uuid,
 p_evidence text,p_snapshot text,p_claim uuid,p_attempt uuid,p_request text,p_input integer,
 p_output integer,p_ppf_context_sha256 text,p_response jsonb DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $fn$
DECLARE f reality_internal.isolate_work_batch_funded_v1%ROWTYPE; basis jsonb; permit jsonb; existing_context text;
 existing_attempt uuid;
BEGIN
 IF p_owner IS NULL OR p_trial IS NULL OR p_claim IS DISTINCT FROM p_trial OR p_event IS NOT NULL
 OR coalesce(p_capability,'')!~'^[a-f0-9]{64}$'
 OR coalesce(p_ppf_context_sha256,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 SELECT * INTO f FROM reality_internal.isolate_work_batch_funded_v1 w
 WHERE w.trial_id=p_trial AND w.owner_id=p_owner AND w.deployment_id=p_deployment
 AND w.capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex');
 IF NOT FOUND THEN RETURN NULL; END IF;
 basis:=public.reality_read_funded_work_collective_context_snapshot_v1(
  p_owner,f.inventory_sha256,p_deployment,f.approval_sha256,f.capability_sha256);
 IF basis#>>'{ppf_context,context_sha256}' IS DISTINCT FROM p_ppf_context_sha256
 OR basis->>'archive_receipt_sha256' IS DISTINCT FROM p_evidence
 OR basis->>'snapshot_sha256' IS DISTINCT FROM p_snapshot THEN RETURN NULL; END IF;
 SELECT c.collective_ppf_context_sha256,c.attempt_id INTO existing_context,existing_attempt
 FROM reality_internal.isolate_work_batch_funded_call_v1 c
 WHERE (c.trial_id,c.event_id,c.request_sha256)=(p_trial,p_trial,p_request) FOR UPDATE NOWAIT;
 IF FOUND AND existing_context IS DISTINCT FROM p_ppf_context_sha256 THEN RETURN NULL; END IF;
 IF p_phase='record' AND existing_attempt IS DISTINCT FROM p_attempt THEN RETURN NULL; END IF;
 permit:=public.reality_exact_work_batch_model_permit_v1(p_phase,p_capability,p_trial,p_owner,p_deployment,
   p_event,p_evidence,p_snapshot,p_claim,p_attempt,p_request,p_input,p_output,p_response);
 IF permit->>'status'='WORK_BATCH_MODEL_CALL_RESERVED' THEN
  UPDATE reality_internal.isolate_work_batch_funded_call_v1 c
  SET collective_ppf_context_sha256=p_ppf_context_sha256
  WHERE (c.trial_id,c.event_id,c.request_sha256,c.attempt_id)=(p_trial,p_trial,p_request,p_attempt)
    AND c.collective_ppf_context_sha256 IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'COLLECTIVE_CONTEXT_RESERVATION_NOT_PINNED'; END IF;
 END IF;
 RETURN permit;
END $fn$;

CREATE FUNCTION public.reality_record_collective_work_context_advisory_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text,p_result jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='' AS $fn$
DECLARE basis jsonb;
BEGIN
 IF p_owner IS NULL OR coalesce(p_result->>'ppf_context_sha256','')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 basis:=public.reality_read_funded_work_collective_context_snapshot_v1(
  p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256);
 IF basis#>>'{ppf_context,context_sha256}' IS DISTINCT FROM p_result->>'ppf_context_sha256'
 OR basis->>'snapshot_sha256' IS DISTINCT FROM p_result->>'snapshot_sha256'
 OR NOT EXISTS (SELECT FROM reality_internal.isolate_work_batch_funded_call_v1 c
   WHERE c.trial_id::text=basis->>'trial_id' AND c.event_id=c.trial_id
     AND c.snapshot_sha256=basis->>'snapshot_sha256' AND c.recorded_response IS NOT NULL
     AND c.collective_ppf_context_sha256=p_result->>'ppf_context_sha256') THEN RETURN NULL; END IF;
 RETURN public.reality_record_collective_work_advisory_v1(
   p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,p_result);
END $fn$;
REVOKE ALL ON FUNCTION public.reality_read_funded_work_collective_context_snapshot_v1(uuid,text,text,text,text),
 public.reality_exact_work_collective_context_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,text,jsonb),
 public.reality_record_collective_work_context_advisory_v1(uuid,text,text,text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_funded_work_collective_context_snapshot_v1(uuid,text,text,text,text),
 public.reality_exact_work_collective_context_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,text,jsonb),
 public.reality_record_collective_work_context_advisory_v1(uuid,text,text,text,text,jsonb) TO service_role;
COMMIT;
