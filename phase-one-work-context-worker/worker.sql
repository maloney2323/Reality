-- Scratch candidate: pure, private projection of the existing authorized
-- native PPF context. Does not activate a trial, spend, or grant further reads.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1
            WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'ISOLATE_FUNDED_PPF_CONTEXT_PASSIVE_INSTALL_REQUIRED'; END IF;
END $guard$;
CREATE FUNCTION reality_internal.read_funded_work_exact_ppf_context_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text,
 p_event uuid,p_evidence text,p_claim uuid,p_snapshot text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SET search_path='' AS $context$
DECLARE
 anchor reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 current_scope record; current_wake jsonb; member_scope jsonb; receipt_row reality_internal.external_universe_inquiry_v1%ROWTYPE;
 prior jsonb; experiences jsonb; offer jsonb; context_hash text; basis text; receipt_experience_hash text;
 as_known_at text; approved jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_event IS NULL OR p_claim IS NULL
 OR coalesce(p_deployment,'')!~'^dpl_[a-zA-Z0-9]{8,96}$'
 OR EXISTS(SELECT FROM unnest(ARRAY[p_inventory,p_approval,p_capability_sha256,p_evidence,p_snapshot]) x(v)
  WHERE coalesce(x.v,'')!~'^sha256:[a-f0-9]{64}$')
 THEN RETURN NULL; END IF;
 current_wake:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);
 IF current_wake->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE'
 OR current_wake->'execution_authorized' IS DISTINCT FROM 'false'::jsonb THEN RETURN NULL; END IF;
 member_scope:=reality_internal.read_isolate_backlog_member_scope_v1(p_owner,p_inventory,p_deployment,p_approval,p_event,p_evidence,NULL);
 IF member_scope->>'status' IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE'
 OR member_scope->>'original_event_id' IS DISTINCT FROM p_event::text
 OR member_scope->>'evidence_receipt_sha256' IS DISTINCT FROM p_evidence THEN RETURN NULL; END IF;
 SELECT * INTO anchor FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE (a.owner_id,a.event_id,a.evidence_receipt_sha256)=(p_owner,p_event,p_evidence)
  AND a.source_provider='reality-employee-work';
 IF NOT FOUND OR anchor.known_at IS NULL OR anchor.known_at>clock_timestamp() OR anchor.observation IS NULL
 OR anchor.observation IS DISTINCT FROM reality_internal.read_ppf_exact_employee_evidence_v1(
  anchor.event_id,anchor.owner_id,anchor.source_ref,anchor.provider_revision_sha256,anchor.known_at) THEN RETURN NULL; END IF;
 SELECT * INTO receipt_row FROM reality_internal.external_universe_inquiry_v1 i
 WHERE i.event_id=p_event AND i.claim_id=p_claim AND i.snapshot_sha256=p_snapshot AND i.claim_until>clock_timestamp()
 AND i.receipt IS NULL
 AND i.exact_evidence_checkpoint->>'status'='UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
 AND i.exact_evidence_checkpoint->>'snapshot_sha256'=p_snapshot
 AND i.exact_evidence_checkpoint->>'evidence_receipt_sha256'=p_evidence;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO current_scope FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,p_evidence);
 IF NOT FOUND OR current_scope.scope_id IS NULL OR current_scope.grant_activated_at IS NULL
 OR current_scope.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;

 approved:=reality_internal.read_work_approved_context_candidates_v1(
  p_owner,p_inventory,p_deployment,p_approval,clock_timestamp());
 IF approved IS NULL THEN RETURN NULL; END IF;
 -- Match the ordinary inquiry's same live source scope and known-before
 -- rules. No lookup across original owners, revision grants, or expired
 -- archival batches. A same-member hash alone never confers old read access.
 SELECT jsonb_build_object('owner_id',e.owner_id,'source_ref',e.source_ref,
  'read_only',true,'execution_authorized',false,'independently_verified',false,
  'anchor_receipt_sha256',e.evidence_receipt_sha256,
  'decision_receipt_sha256',h.receipt->>'decision_receipt_sha256',
  'known_at',h.receipt->>'recorded_at','findings',h.receipt#>'{decision,findings}')
  ||CASE WHEN CASE WHEN jsonb_typeof(h.receipt#>'{decision,inquiry_questions}')='array'
    THEN jsonb_array_length(h.receipt#>'{decision,inquiry_questions}') BETWEEN 1 AND 4 ELSE false END
  THEN jsonb_build_object('inquiry_questions',h.receipt#>'{decision,inquiry_questions}') ELSE '{}'::jsonb END
 INTO prior
 FROM reality_internal.external_business_observation_outbox_v1 e
 JOIN reality_internal.external_universe_inquiry_v1 h ON h.event_id=e.event_id
 JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) preceding ON true
 CROSS JOIN LATERAL (SELECT CASE WHEN pg_input_is_valid(h.receipt->>'recorded_at','timestamp with time zone')
   THEN (h.receipt->>'recorded_at')::timestamptz END t) recorded
 CROSS JOIN LATERAL (SELECT reality_internal.read_ppf_verified_experiences_v1(e.owner_id,e.known_at,
   preceding.scope_id,preceding.scope_revision,NULL,NULL,e.source_provider) items) used_history
 WHERE e.owner_id=p_owner AND e.event_id<>p_event AND e.evidence_receipt_sha256<>p_evidence
  AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
  AND EXISTS(SELECT FROM jsonb_array_elements(approved) p(x)
   WHERE p.x->>'kind'='HISTORICAL_JUDGMENT' AND p.x->>'event'=e.event_id::text
    AND p.x->>'receipt'=h.receipt->>'decision_receipt_sha256')
  AND e.known_at<anchor.known_at AND recorded.t<anchor.known_at
  AND h.receipt->>'status'='UNIVERSE_WAKE_DECISION_RECORDED'
  AND h.receipt->>'decision_receipt_sha256'~'^sha256:[a-f0-9]{64}$'
  AND NOT EXISTS(SELECT FROM reality_internal.external_universe_verdict_reconsideration_v1 w WHERE w.decision_event_id=e.event_id)
  AND h.receipt->>'experience_basis_sha256'=
    'sha256:'||encode(sha256(convert_to(used_history.items::text,'UTF8')),'hex')
  AND NOT EXISTS(SELECT FROM jsonb_array_elements(used_history.items) r(item)
    JOIN reality_internal.external_outcome_verdict_correction_v1 withdrawn
      ON withdrawn.owner_id=e.owner_id AND withdrawn.prior_verifier_receipt_sha256=r.item#>>'{verification,receipt_sha256}')
  AND CASE WHEN jsonb_typeof(h.receipt#>'{decision,findings}')='array' THEN
    jsonb_array_length(h.receipt#>'{decision,findings}') BETWEEN 1 AND 2 OR (
     jsonb_array_length(h.receipt#>'{decision,findings}')=0 AND CASE WHEN jsonb_typeof(h.receipt#>'{decision,inquiry_questions}')='array'
       THEN jsonb_array_length(h.receipt#>'{decision,inquiry_questions}') BETWEEN 1 AND 4 ELSE false END)
    ELSE false END
 ORDER BY recorded.t DESC,e.event_id LIMIT 1;

 SELECT coalesce(jsonb_agg(eligible.item ORDER BY eligible.ref),'[]'::jsonb) INTO experiences
 FROM (
  SELECT p.x->>'receipt' AS ref,i.item
  FROM jsonb_array_elements(approved) p(x)
  JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id::text=p.x->>'event'
   AND e.owner_id=p_owner AND e.source_ref=anchor.source_ref AND e.source_provider=anchor.source_provider
   AND e.event_id<>p_event AND e.evidence_receipt_sha256<>p_evidence
  JOIN LATERAL reality_internal.read_external_observation_source_scope_v1(e.event_id,e.owner_id,e.evidence_receipt_sha256) w ON true
  CROSS JOIN LATERAL jsonb_array_elements(reality_internal.read_ppf_verified_experiences_v1(
   p_owner,anchor.known_at,w.scope_id,w.scope_revision,NULL,NULL,anchor.source_provider)) i(item)
  WHERE p.x->>'kind'='VERIFIED_LESSON' AND i.item#>>'{observation,observation_id}'=e.event_id::text
   AND i.item#>>'{verification,receipt_sha256}'=p.x->>'receipt'
 ) eligible;
 IF jsonb_typeof(experiences) IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 IF jsonb_array_length(experiences)>3 OR EXISTS (
  SELECT FROM jsonb_array_elements(experiences) v(item)
  JOIN reality_internal.external_outcome_verdict_correction_v1 c
   ON c.prior_verifier_receipt_sha256=v.item#>>'{verification,receipt_sha256}' AND c.owner_id=p_owner
 ) THEN RETURN NULL; END IF;
 -- Existing exact source/delegation/verifier eligibility. No offer can be
 -- derived from archive metadata, transport proof, or investigation consent.
 -- Funded discovery compares possible futures from authorized evidence. A
 -- separately persisted forecast still belongs to the ordinary forecast lane.
 offer:=NULL;
 basis:=reality_internal.ppf_experience_basis_v1(experiences);
 receipt_experience_hash:='sha256:'||encode(sha256(convert_to(experiences::text,'UTF8')),'hex');
 as_known_at:=to_char(anchor.known_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"');
 context_hash:='sha256:'||encode(sha256(convert_to(jsonb_build_array(
  'funded-ppf-context-v1',p_owner,p_inventory,p_deployment,p_approval,p_event,p_evidence,p_claim,p_snapshot,
  current_scope.scope_id,current_scope.scope_revision,current_scope.grant_activated_at,as_known_at,approved,prior,experiences,offer)::text,'UTF8')),'hex');
 RETURN jsonb_build_object('status','EXACT_FUNDED_PPF_CONTEXT_CURRENT','owner_id',p_owner,'event_id',p_event,
  'source_ref',anchor.source_ref,'evidence_receipt_sha256',p_evidence,'claim_id',p_claim,'snapshot_sha256',p_snapshot,
  'approval_receipt_sha256',p_approval,'context_sha256',context_hash,'as_known_at',as_known_at,
  'prior_findings',prior,'external_experiences',experiences,'experience_basis_sha256',basis,
  'durable_experience_stamp_sha256',receipt_experience_hash,'forecast_offer',offer,
  'new_source_access_authorized',false,'execution_authorized',false,'read_only',true);
END $context$;
REVOKE ALL ON FUNCTION reality_internal.read_funded_work_exact_ppf_context_v1(
 uuid,text,text,text,text,uuid,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;

-- Internal prepare/check spike tied to the existing exact inquiry checkpoint.
-- Phase checks must be called in the same transaction as permit/record, after
-- existing owner checks. Not a public RPC and not wired by this migration.
CREATE FUNCTION reality_internal.fence_funded_work_exact_ppf_context_v1(
 p_mode text,p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_capability_sha256 text,
 p_event uuid,p_evidence text,p_claim uuid,p_snapshot text,p_basis text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SET search_path='' AS $fence$
DECLARE
 c jsonb; old_hash text; wake jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_event IS NULL OR coalesce(p_mode,'') NOT IN ('prepare','check')
 OR (p_mode='prepare' AND p_basis IS NOT NULL)
 OR (p_mode='check' AND coalesce(p_basis,'')!~'^sha256:[a-f0-9]{64}$') THEN RETURN NULL; END IF;

 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 PERFORM pg_advisory_xact_lock(hashtextextended('exact-employee-inquiry:'||p_event::text,0));
 c:=reality_internal.read_funded_work_exact_ppf_context_v1(p_owner,p_inventory,p_deployment,p_approval,
  p_capability_sha256,p_event,p_evidence,p_claim,p_snapshot);
 IF c->>'status' IS DISTINCT FROM 'EXACT_FUNDED_PPF_CONTEXT_CURRENT'
 OR coalesce(c->>'context_sha256','')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT i.exact_evidence_checkpoint->>'funded_ppf_context_sha256' INTO old_hash
 FROM reality_internal.external_universe_inquiry_v1 i WHERE i.event_id=p_event
  AND i.claim_id=p_claim AND i.snapshot_sha256=p_snapshot AND i.receipt IS NULL
  AND i.exact_evidence_checkpoint->>'evidence_receipt_sha256'=p_evidence FOR UPDATE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF old_hash IS NOT NULL THEN
  IF old_hash IS DISTINCT FROM c->>'context_sha256'
     OR (p_mode='check' AND old_hash IS DISTINCT FROM p_basis)
  THEN RETURN NULL; END IF;
  RETURN c;
 END IF;
 IF p_mode<>'prepare' THEN RETURN NULL; END IF;
 wake:=public.reality_read_current_funded_work_wake_v1(p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,NULL);
 IF wake->>'status' IS DISTINCT FROM 'CURRENT_FUNDED_WORK_WAKE'
 OR EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1 v
   WHERE v.trial_id=(wake->>'trial_id')::uuid AND v.event_id=p_event)
 THEN RETURN NULL; END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 i
 SET exact_evidence_checkpoint=i.exact_evidence_checkpoint||jsonb_build_object('funded_ppf_context_sha256',c->>'context_sha256')
 WHERE i.event_id=p_event;
 RETURN c;
END $fence$;
REVOKE ALL ON FUNCTION reality_internal.fence_funded_work_exact_ppf_context_v1(
 text,uuid,text,text,text,text,uuid,text,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.reality_funded_discovery_step_v1(p_phase text, p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_capability_sha256 text, p_event uuid, p_evidence text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
 w jsonb; m jsonb; c jsonb; common jsonb; row_data jsonb; opt jsonb; remote jsonb;
 a reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 v reality_internal.external_universe_inquiry_v1%ROWTYPE;
 src text; opt_hash text; dt text; decision jsonb; out_receipt text; proof text;
 t timestamptz; known timestamptz; picked boolean; out_value jsonb; proposal jsonb; pending jsonb; ctx jsonb;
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
   AND coalesce(v.receipt->>'ppf_context_sha256','')~'^sha256:[0-9a-f]{64}$'
   AND reality_internal.read_work_approved_context_candidates_v1(p_owner,p_inventory,p_deployment,p_approval,clock_timestamp()) IS NOT NULL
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
 ctx:=reality_internal.fence_funded_work_exact_ppf_context_v1(
  CASE WHEN p_phase='read' AND NOT (p?'ppf_context_sha256') THEN 'prepare' ELSE 'check' END,
  p_owner,p_inventory,p_deployment,p_approval,p_capability_sha256,p_event,p_evidence,v.claim_id,v.snapshot_sha256,p->>'ppf_context_sha256');
 IF ctx IS NULL THEN RETURN NULL; END IF;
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
   'authorized_read_options',CASE WHEN opt IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(opt) END,
   'ppf_context',ctx)
   ||CASE WHEN picked THEN jsonb_build_object('selected_option_id','read_1','selected_option_sha256',opt_hash,
    'selected_observation',v.fresh_read_observation) ELSE '{}'::jsonb END;
 END IF;
 IF NOT EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1
   WHERE trial_id=(w->>'trial_id')::uuid AND event_id=p_event AND claim_id=v.claim_id
    AND snapshot_sha256=v.snapshot_sha256 AND recorded_response IS NOT NULL)
 OR (picked AND (v.fresh_read_observation IS NULL OR v.selected_read_sha256 IS DISTINCT FROM opt_hash))
 OR (NOT picked AND v.selected_read_sha256 IS NOT NULL)
 OR p ?| ARRAY['forecast_proposal','draft_reconsideration']
 OR p->>'prior_advisory_receipt_sha256' IS DISTINCT FROM ctx#>>'{prior_findings,decision_receipt_sha256}'
 OR p->>'experience_basis_sha256' IS DISTINCT FROM ctx->>'experience_basis_sha256'
 OR coalesce(p->>'basis_sha256','')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 dt:=p->>'decision_text';
 IF coalesce(octet_length(dt),0) NOT BETWEEN 2 AND 10000
 OR p->>'decision_sha256' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(dt,'UTF8')),'hex')
 THEN RETURN NULL; END IF;
 BEGIN decision:=dt::jsonb; EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF jsonb_typeof(decision) IS DISTINCT FROM 'object' OR coalesce(decision->>'mode','') NOT IN ('defer','suggest')
 OR decision ?| ARRAY['work_formation','execute','forecast','execution_authorized','job_readiness_verified','independently_qualified']
 OR (decision->>'mode'='suggest' AND jsonb_typeof(decision->'advisory_review') IS DISTINCT FROM 'object')
 OR p#>>'{advisory_signal,output_sha256}' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(to_json(dt)::text,'UTF8')),'hex')
 OR coalesce(p#>>'{advisory_signal,intake_packet}','')!~'^rsp:[0-9a-f]{32}$'
 OR coalesce(p#>>'{advisory_signal,output_packet}','')!~'^rsp:[0-9a-f]{32}$'
 OR coalesce(p#>>'{advisory_signal,intake_transformation}','')!~'^tr:[0-9a-f]{32}$'
 OR coalesce(p#>>'{advisory_signal,output_transformation}','')!~'^tr:[0-9a-f]{32}$' THEN RETURN NULL; END IF;
 IF decision?'pre_shift_proposal' THEN
  proposal:=decision->'pre_shift_proposal';
  IF decision->>'mode' IS DISTINCT FROM 'suggest' OR jsonb_typeof(proposal) IS DISTINCT FROM 'object'
   OR proposal?'decision_receipt_sha256'
   OR reality_internal.read_funded_work_output_policy_v1(p_owner,p_inventory,p_deployment,p_approval)->>'status'
   IS DISTINCT FROM 'FUNDED_WORK_OUTPUT_POLICY_CURRENT' THEN RETURN NULL; END IF;
 END IF;
 out_receipt:='sha256:'||encode(sha256(convert_to(jsonb_build_array('funded-discovery-advisory-v1',p_approval,p_event,p_evidence,
  v.snapshot_sha256,p->>'basis_sha256',p->>'decision_sha256',ctx->>'context_sha256',v.fresh_read_observation,t)::text,'UTF8')),'hex');
 out_value:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','model_inquiry_authorized',false,
  'funded_discovery_approval_sha256',p_approval,'independently_verified',false,'basis_sha256',p->>'basis_sha256',
  'ppf_context_sha256',ctx->>'context_sha256','prior_advisory_receipt_sha256',p->>'prior_advisory_receipt_sha256',
  'experience_basis_sha256',ctx->>'durable_experience_stamp_sha256',
  'decision_sha256',p->>'decision_sha256','decision_receipt_sha256',out_receipt,'decision',decision,
  'advisory_signal',p->'advisory_signal'||jsonb_build_object('exact_decision_sha256',p->>'decision_sha256'),
  'recorded_at',to_char(t AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
 BEGIN
  UPDATE reality_internal.external_universe_inquiry_v1 SET receipt=out_value WHERE event_id=p_event;
  IF proposal IS NOT NULL THEN
   pending:=reality_internal.read_current_pre_shift_qualification_v1(p_owner,p_event,
    proposal||jsonb_build_object('decision_receipt_sha256',out_receipt),NULL);
   IF pending->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION'
    OR pending->'independently_qualified' IS DISTINCT FROM 'false'::jsonb
    OR pending->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
    THEN RAISE SQLSTATE 'P7401'; END IF;
  END IF;
 EXCEPTION WHEN SQLSTATE 'P7401' THEN RETURN NULL;
 END;
 RETURN out_value;
END $function$;
CREATE OR REPLACE FUNCTION reality_internal.funded_work_model_permit_context_impl_v1(p_phase text, p_capability text, p_trial uuid, p_owner uuid, p_deployment text, p_event uuid, p_evidence text, p_snapshot text, p_claim uuid, p_attempt uuid, p_request text, p_input integer, p_output integer, p_response jsonb, p_ppf_context_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE w reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 u reality_internal.external_universe_inquiry_v1%ROWTYPE;
 x reality_internal.isolate_work_batch_funded_call_v1%ROWTYPE;
 amount bigint; t timestamptz:=clock_timestamp(); eid uuid; basis jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p_owner IS NULL OR p_trial IS NULL OR p_claim IS NULL
 OR coalesce(p_phase,'') NOT IN ('preflight','reserve','record')
 OR coalesce(p_capability,'')!~'^[a-f0-9]{64}$' OR coalesce(p_request,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_evidence,'')!~'^sha256:[a-f0-9]{64}$' OR coalesce(p_snapshot,'')!~'^sha256:[a-f0-9]{64}$'
 OR (p_phase<>'record' AND p_response IS NOT NULL) THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 PERFORM pg_advisory_xact_lock(hashtextextended('reality:existing-isolate-ppf-shared-budget-v1',0));
 SELECT w0.* INTO w FROM reality_internal.isolate_work_batch_funded_v1 w0
 JOIN reality_internal.isolate_ppf_openai_trial_v1 l ON l.trial_id=w0.trial_id
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c ON (c.owner_id,c.inventory_sha256,c.deployment_id)=(w0.owner_id,w0.inventory_sha256,w0.deployment_id)
 WHERE w0.owner_id=p_owner AND w0.deployment_id=p_deployment AND w0.trial_id=p_trial
 AND w0.capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
 AND l.owner_id=p_owner AND l.deployment_id=p_deployment AND l.capability_sha256=w0.capability_sha256
 AND l.revoked_at IS NULL AND l.approved_at<=t AND l.expires_at>t
 AND c.approval_receipt_sha256=w0.approval_sha256 AND c.revoked_at IS NULL AND c.approved_at<=t AND c.expires_at>t
 FOR UPDATE OF w0 NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p_event IS NULL THEN
  eid:=p_trial;
  basis:=public.reality_read_funded_work_collective_snapshot_v1(
   p_owner,w.inventory_sha256,p_deployment,w.approval_sha256,w.capability_sha256);
  IF p_claim IS DISTINCT FROM p_trial OR basis->>'status' IS DISTINCT FROM 'EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT'
   OR basis->>'archive_receipt_sha256' IS DISTINCT FROM p_evidence
   OR basis->>'snapshot_sha256' IS DISTINCT FROM p_snapshot THEN RETURN NULL; END IF;
 ELSE
  eid:=p_event;
 IF (reality_internal.read_isolate_backlog_member_scope_v1(
  p_owner,w.inventory_sha256,p_deployment,w.approval_sha256,p_event,p_evidence,NULL)->>'status')
 IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE' THEN RETURN NULL; END IF;
 SELECT * INTO u FROM reality_internal.external_universe_inquiry_v1
 WHERE event_id=p_event AND claim_id=p_claim AND claim_until>t AND snapshot_sha256=p_snapshot AND receipt IS NULL
 AND exact_evidence_checkpoint->>'status'='UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
 AND exact_evidence_checkpoint->>'evidence_receipt_sha256'=p_evidence FOR UPDATE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF reality_internal.fence_funded_work_exact_ppf_context_v1('check',
   p_owner,w.inventory_sha256,p_deployment,w.approval_sha256,w.capability_sha256,p_event,p_evidence,p_claim,p_snapshot,p_ppf_context_sha256)
 IS NULL THEN RETURN NULL; END IF;
 END IF;
 SELECT * INTO x FROM reality_internal.isolate_work_batch_funded_call_v1
 WHERE trial_id=p_trial AND event_id=eid AND request_sha256=p_request FOR UPDATE NOWAIT;
 IF FOUND THEN
  IF (x.snapshot_sha256,x.evidence_sha256) IS DISTINCT FROM (p_snapshot,p_evidence) THEN RETURN NULL; END IF;
  IF p_phase='record' THEN
   IF x.attempt_id IS DISTINCT FROM p_attempt OR x.claim_id IS DISTINCT FROM p_claim
   OR jsonb_typeof(p_response) IS DISTINCT FROM 'object' OR octet_length(p_response::text)>262144
   OR (x.recorded_response IS NOT NULL AND x.recorded_response IS DISTINCT FROM p_response) THEN RETURN NULL; END IF;
   UPDATE reality_internal.isolate_work_batch_funded_call_v1 SET recorded_response=p_response
   WHERE trial_id=p_trial AND event_id=eid AND request_sha256=p_request;
   RETURN jsonb_build_object('status','WORK_BATCH_MODEL_RESPONSE_SAVED','attempt_id',x.attempt_id,'model_call_allowed',false);
  END IF;
  RETURN CASE WHEN x.recorded_response IS NULL THEN
    jsonb_build_object('status','WORK_BATCH_MODEL_REPLY_UNCERTAIN','model_call_allowed',false)
   ELSE jsonb_build_object('status','WORK_BATCH_MODEL_RESPONSE_RECOVERED','response',x.recorded_response,'model_call_allowed',false) END;
 END IF;
 -- No other request can evade an unresolved reservation on this original.
 IF EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1
  WHERE trial_id=p_trial AND event_id=eid AND (recorded_response IS NULL OR p_event IS NULL)) THEN RETURN NULL; END IF;
 IF p_phase='record' OR p_output IS NULL OR p_output NOT BETWEEN 16 AND 4500 THEN RETURN NULL; END IF;
 IF p_phase='preflight' THEN
  IF p_attempt IS NOT NULL OR p_input IS NOT NULL OR w.reserved_microusd+(55+248*p_output+9)/10>w.cap_cents::bigint*10000 THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('status','WORK_BATCH_TOKEN_COUNT_ONLY','model_call_allowed',false);
 END IF;
 IF p_attempt IS NULL OR p_input IS NULL OR p_input NOT BETWEEN 1 AND 250000 THEN RETURN NULL; END IF;
 amount:=(55*p_input::bigint+248*p_output::bigint+9)/10;
 IF w.reserved_microusd+amount>w.cap_cents::bigint*10000 THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.isolate_work_batch_funded_call_v1 VALUES(
 p_trial,eid,p_attempt,p_claim,p_snapshot,p_evidence,p_request,amount,NULL) ON CONFLICT DO NOTHING;
 IF NOT FOUND THEN RETURN NULL; END IF;
 UPDATE reality_internal.isolate_work_batch_funded_v1 SET reserved_microusd=reserved_microusd+amount WHERE trial_id=p_trial;
 RETURN jsonb_build_object('status','WORK_BATCH_MODEL_CALL_RESERVED','attempt_id',p_attempt,'trial_id',p_trial,
  'event_id',eid,'request_sha256',p_request,'reserved_microusd',amount,'model_call_allowed',true,'execution_authorized',false);
END $function$;
CREATE OR REPLACE FUNCTION public.reality_exact_work_batch_model_permit_v1(
 p_phase text,p_capability text,p_trial uuid,p_owner uuid,p_deployment text,p_event uuid,
 p_evidence text,p_snapshot text,p_claim uuid,p_attempt uuid,p_request text,p_input integer,p_output integer,
 p_response jsonb DEFAULT NULL)
 RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' AS $wire$
 SELECT reality_internal.funded_work_model_permit_context_impl_v1(p_phase,p_capability,p_trial,p_owner,p_deployment,
  p_event,p_evidence,p_snapshot,p_claim,p_attempt,p_request,p_input,p_output,p_response,NULL)
 WHERE p_event IS NULL;
 $wire$;
CREATE OR REPLACE FUNCTION public.reality_exact_work_member_context_permit_v1(
 p_phase text,p_capability text,p_trial uuid,p_owner uuid,p_deployment text,p_event uuid,
 p_evidence text,p_snapshot text,p_claim uuid,p_attempt uuid,p_request text,p_input integer,p_output integer,
 p_ppf_context_sha256 text,p_response jsonb DEFAULT NULL)
 RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' AS $wire$
 SELECT reality_internal.funded_work_model_permit_context_impl_v1(p_phase,p_capability,p_trial,p_owner,p_deployment,
  p_event,p_evidence,p_snapshot,p_claim,p_attempt,p_request,p_input,p_output,p_response,p_ppf_context_sha256)
 WHERE p_event IS NOT NULL;
 $wire$;
REVOKE ALL ON FUNCTION reality_internal.funded_work_model_permit_context_impl_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,jsonb,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.reality_exact_work_member_context_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_exact_work_member_context_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,text,jsonb)
 TO service_role;
COMMIT;
