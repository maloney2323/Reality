-- Pre-shift disposition on the existing Universe inquiry. No job, shift, wake,
-- source grant, provider call, or execution/installation authority is created.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR encode(sha256(convert_to(pg_get_functiondef('public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM '243044556263d6ba4e590da8cb48f976aad570bfd3fa316ba2faaf5b505c6fc0'
 THEN RAISE EXCEPTION 'EXACT_ISOLATE_PRE_SHIFT_REQUIRED'; END IF;
END $guard$;
ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD COLUMN pre_shift_decision_history jsonb NOT NULL DEFAULT '[]'::jsonb
 CHECK(jsonb_typeof(pre_shift_decision_history)='array' AND jsonb_array_length(pre_shift_decision_history)<=8);

CREATE FUNCTION reality_internal.read_current_pre_shift_qualification_v1(p_owner uuid,p_event uuid,p jsonb,p_verifier_event uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $qual$
DECLARE
 a reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 u reality_internal.external_universe_inquiry_v1%ROWTYPE;
 t reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 v reality_internal.external_universe_verified_readback_v1%ROWTYPE;
 w record; ts record; g reality_internal.external_outcome_source_allowance_v1%ROWTYPE;
 ref text; state text; validity timestamptz; now_at timestamptz; basis text; proof text; verifier_claim text;
 signal jsonb; h jsonb;
BEGIN
 IF p_owner IS NULL OR p_event IS NULL OR jsonb_typeof(p) IS DISTINCT FROM 'object' OR octet_length(p::text)>12000
 OR (p-ARRAY['decision','decision_receipt_sha256','evidence_ids','reason','uncertainty','valid_until',
  'reconsider_when','execution_plan','related_hypotheses'])<>'{}'::jsonb THEN RETURN NULL; END IF;
 state:=p->>'decision';
 IF coalesce(state,'') NOT IN ('ACT','DEFER','HOLD','NO_ACTION')
 OR coalesce(p->>'decision_receipt_sha256','')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(length(btrim(p->>'reason')),0) NOT BETWEEN 1 AND 800
 OR coalesce(length(btrim(p->>'uncertainty')),0) NOT BETWEEN 1 AND 800
 OR coalesce(length(btrim(p->>'reconsider_when')),0) NOT BETWEEN 1 AND 650
 OR coalesce(p->>'valid_until','')!~'^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'
 OR jsonb_typeof(p->'evidence_ids') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 IF jsonb_array_length(p->'evidence_ids') NOT BETWEEN 1 AND 8 OR NOT(p->'evidence_ids'?'evidence_1')
  OR EXISTS(SELECT FROM jsonb_array_elements_text(p->'evidence_ids') x(id) WHERE x.id!~'^evidence_[1-8]$')
  OR (SELECT count(DISTINCT x.id) FROM jsonb_array_elements_text(p->'evidence_ids') x(id))<>jsonb_array_length(p->'evidence_ids') THEN RETURN NULL; END IF;
 BEGIN validity:=(p->>'valid_until')::timestamptz;
 EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL; END;
 IF state='ACT' THEN
  IF jsonb_typeof(p->'execution_plan') IS DISTINCT FROM 'object'
   OR ((p->'execution_plan')-ARRAY['success_test','failure_condition','verification_source_ref','authority_required','expected_cost','expected_benefit'])<>'{}'::jsonb
   OR coalesce(length(btrim(p#>>'{execution_plan,success_test}')),0) NOT BETWEEN 1 AND 650
   OR coalesce(length(btrim(p#>>'{execution_plan,failure_condition}')),0) NOT BETWEEN 1 AND 650
   OR coalesce(length(btrim(p#>>'{execution_plan,authority_required}')),0) NOT BETWEEN 1 AND 400
   OR coalesce(length(btrim(p#>>'{execution_plan,expected_cost}')),0) NOT BETWEEN 1 AND 400
   OR coalesce(length(btrim(p#>>'{execution_plan,expected_benefit}')),0) NOT BETWEEN 1 AND 400
   OR coalesce(p#>>'{execution_plan,verification_source_ref}','')!~'^provider:[a-z][a-z0-9-]{1,63}:.{2,200}$'
  THEN RETURN NULL; END IF;
 ELSIF p?'execution_plan' THEN RETURN NULL; END IF;
 IF p?'related_hypotheses' THEN
  IF jsonb_typeof(p->'related_hypotheses') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
  IF jsonb_array_length(p->'related_hypotheses')>4 THEN RETURN NULL; END IF;
  FOR h IN SELECT x.item FROM jsonb_array_elements(p->'related_hypotheses') x(item) LOOP
   IF jsonb_typeof(h) IS DISTINCT FROM 'object' OR (h-ARRAY['status','relationship','evidence_ids'])<>'{}'::jsonb
    OR h->>'status' IS DISTINCT FROM 'HYPOTHESIS_NOT_VERIFIED'
    OR coalesce(length(btrim(h->>'relationship')),0) NOT BETWEEN 1 AND 400
    OR jsonb_typeof(h->'evidence_ids') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
   IF (SELECT count(DISTINCT x.id) FROM jsonb_array_elements_text(h->'evidence_ids') x(id))<2
    OR NOT((p->'evidence_ids') @> (h->'evidence_ids')) THEN RETURN NULL; END IF;
  END LOOP;
 END IF;

 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=p_event
  AND owner_id=p_owner AND source_provider='reality-employee-work';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO w FROM reality_internal.read_external_observation_source_scope_v1(p_event,p_owner,a.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT d.source_ref INTO ref FROM reality_internal.employee_discovery_observations_v1 d WHERE d.owner_id=p_owner
  AND a.source_ref='provider:reality-employee-work:'||encode(sha256(convert_to(d.source_identity,'UTF8')),'hex')
  AND a.provider_revision_sha256=reality_internal.ppf_employee_material_revision_v1(d)
  AND d.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
  AND NOT(d.qualified_job_created OR d.shift_authorized OR d.installation_authorized OR d.production_changed)
  FOR SHARE OF d NOWAIT;
 IF NOT FOUND OR a.observation IS NULL OR a.observation IS DISTINCT FROM
  reality_internal.read_ppf_exact_employee_evidence_v1(a.event_id,a.owner_id,a.source_ref,a.provider_revision_sha256,a.known_at)
  OR EXISTS(SELECT FROM reality_internal.governed_original_independent_final_receipts_v1 f WHERE f.owner_id=p_owner
    AND f.source_ref=ref AND f.outcome='SUCCEEDED' AND f.production_changed=false)
  OR EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1 newer WHERE newer.owner_id=p_owner
    AND newer.source_ref=a.source_ref AND newer.source_provider=a.source_provider AND newer.known_at>a.known_at)
 THEN RETURN NULL; END IF;

 SELECT * INTO u FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=p_event
 AND source_scope_id=w.scope_id AND source_scope_revision=w.scope_revision AND grant_activated_at=w.grant_activated_at;
 IF NOT FOUND OR u.receipt->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
 OR u.receipt->>'decision_receipt_sha256' IS DISTINCT FROM p->>'decision_receipt_sha256'
 OR u.receipt->>'evidence_receipt_sha256' IS DISTINCT FROM a.evidence_receipt_sha256
 OR u.receipt->'execution_authorized' IS DISTINCT FROM 'false'::jsonb THEN RETURN NULL; END IF;
 signal:=u.receipt->'advisory_signal';
 IF coalesce(signal->>'intake_packet','')!~'^rsp:[0-9a-f]{32}$'
 OR coalesce(signal->>'output_packet','')!~'^rsp:[0-9a-f]{32}$'
 OR coalesce(signal->>'intake_transformation','')!~'^tr:[0-9a-f]{32}$'
 OR coalesce(signal->>'output_transformation','')!~'^tr:[0-9a-f]{32}$'
 OR coalesce(signal->>'output_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR signal->>'exact_decision_sha256' IS DISTINCT FROM u.receipt->>'decision_sha256'
 OR coalesce(u.receipt->>'decision_sha256','')!~'^sha256:[a-f0-9]{64}$'
 OR jsonb_typeof(u.receipt#>'{decision,evidence_ids}') IS DISTINCT FROM 'array'
 OR NOT((u.receipt#>'{decision,evidence_ids}') @> (p->'evidence_ids')) THEN RETURN NULL; END IF;

 now_at:=clock_timestamp();
 IF validity<=now_at OR validity> w.expires_at THEN RETURN NULL; END IF;
 basis:='sha256:'||encode(sha256(convert_to(jsonb_build_array('pre-shift-disposition-v1',p_owner,p_event,
  a.evidence_receipt_sha256,a.provider_revision_sha256,w.scope_id,w.scope_revision,p)::text,'UTF8')),'hex');
 verifier_claim:=jsonb_build_object('schema','pre-shift-qualification-claim-v1','basis_sha256',basis,
  'inquiry_event_id',p_event,'decision_receipt_sha256',p->>'decision_receipt_sha256','disposition',state)::text;
 IF p_verifier_event IS NULL THEN
  -- Persist a pending verification without exposing the suggested outcome
  -- as an independently qualified decision or planner input.
  RETURN jsonb_build_object('status','PRE_SHIFT_PENDING_VERIFICATION','decision','HOLD','basis_sha256',basis,
    'source_ref',ref,'proposal',p,'qualification_target_claim',verifier_claim,
    'independently_qualified',false,'execution_authorized',false,'installation_authorized',false);
 END IF;
 IF p_verifier_event=p_event THEN RETURN NULL; END IF;
 SELECT * INTO t FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=p_verifier_event
  AND owner_id=p_owner AND observation=verifier_claim AND known_at>=a.known_at AND known_at<=now_at;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO ts FROM reality_internal.read_external_observation_source_scope_v1(t.event_id,p_owner,t.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO v FROM reality_internal.external_universe_verified_readback_v1 WHERE target_event_id=t.event_id FOR SHARE;
 IF NOT FOUND OR v.recorded_at<t.known_at OR v.recorded_at>now_at OR
    v.external_observation->>'claim' IS DISTINCT FROM verifier_claim OR
    v.external_observation->>'observation_id' IS DISTINCT FROM t.event_id::text OR
    v.external_observation->>'owner_id' IS DISTINCT FROM p_owner::text OR
    v.external_observation->>'receipt_sha256' IS DISTINCT FROM t.evidence_receipt_sha256 OR
    v.verifier_readback->>'owner_id' IS DISTINCT FROM p_owner::text OR
    v.verifier_readback->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED' OR
    v.verifier_readback->>'disposition' IS DISTINCT FROM 'CONFIRMED' OR
    v.verifier_readback->>'target_observation_id' IS DISTINCT FROM t.event_id::text OR
    v.verifier_readback->>'target_receipt_sha256' IS DISTINCT FROM t.evidence_receipt_sha256 OR
    v.verifier_readback->>'target_claim_sha256' IS DISTINCT FROM 'sha256:'||
     encode(sha256(convert_to(to_json(verifier_claim)::text,'UTF8')),'hex') OR
    v.verifier_readback->'source_read_authorized' IS DISTINCT FROM 'true'::jsonb OR
    v.verifier_readback->'execution_authorized' IS DISTINCT FROM 'false'::jsonb OR
    coalesce(v.verifier_readback->>'receipt_sha256','')!~'^sha256:[a-f0-9]{64}$' OR
    coalesce(v.verifier_readback->>'source_receipt_sha256','')!~'^sha256:[a-f0-9]{64}$' OR
    v.verifier_readback->>'source_receipt_sha256' IN (a.evidence_receipt_sha256,t.evidence_receipt_sha256) OR
    EXISTS(SELECT FROM reality_internal.external_outcome_verdict_correction_v1 c WHERE c.target_event_id=t.event_id)
 THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.external_outcome_source_allowance_v1 WHERE owner_id=p_owner
 AND target_observation_id=t.event_id AND target_receipt_sha256=t.evidence_receipt_sha256
 AND target_claim_sha256=v.verifier_readback->>'target_claim_sha256'
 AND source_system=v.verifier_readback->>'source_system' AND source_ref=v.verifier_readback->>'source_ref'
 AND source_system NOT IN (t.source_provider,a.source_provider)
 AND source_ref NOT IN (t.source_ref,a.source_ref,ref)
 AND revalidation_of_receipt_sha256 IS NULL AND revoked_at IS NULL AND expires_at>=validity
 FOR SHARE;
 IF NOT FOUND OR ts.expires_at<validity OR validity<=clock_timestamp()
  OR (SELECT count(*) FROM reality_internal.external_outcome_source_allowance_v1 g2 WHERE g2.owner_id=p_owner
     AND g2.target_observation_id=t.event_id AND g2.target_receipt_sha256=t.evidence_receipt_sha256
     AND g2.target_claim_sha256=g.target_claim_sha256 AND g2.revoked_at IS NULL AND g2.expires_at>clock_timestamp())<>1
  OR (state='ACT' AND (p#>>'{execution_plan,verification_source_ref}' IN (t.source_ref,a.source_ref,ref)
    OR split_part(p#>>'{execution_plan,verification_source_ref}',':',2) IN (a.source_provider,t.source_provider)))
 THEN RETURN NULL; END IF;
 proof:='sha256:'||encode(sha256(convert_to(jsonb_build_array('verified-pre-shift-disposition-v1',basis,
  t.event_id,t.evidence_receipt_sha256,g.source_grant_id,v.verifier_readback->>'receipt_sha256')::text,'UTF8')),'hex');
 RETURN jsonb_build_object('status','PRE_SHIFT_DECISION_INDEPENDENTLY_QUALIFIED','decision',state,'basis_sha256',basis,
  'source_ref',ref,'proposal',p,'qualification_receipt_sha256',proof,'verifier_event_id',t.event_id,
  'independent_verifier_receipt_sha256',v.verifier_readback->>'receipt_sha256','independently_qualified',true,
  'execution_authorized',false,'installation_authorized',false);
END $qual$;
REVOKE ALL ON FUNCTION reality_internal.read_current_pre_shift_qualification_v1(uuid,uuid,jsonb,uuid)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reality_record_isolate_pre_shift_disposition_v1(p_owner uuid,p_event uuid,p_proposal jsonb,p_verifier_event uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $record$
DECLARE q jsonb; existing jsonb; history jsonb;
BEGIN
 q:=reality_internal.read_current_pre_shift_qualification_v1(p_owner,p_event,p_proposal,p_verifier_event);
 IF q IS NULL THEN RETURN NULL; END IF;
 SELECT pre_shift_decision_history INTO history FROM reality_internal.external_universe_inquiry_v1
 WHERE event_id=p_event FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 existing:=history->-1;
 IF existing-'recorded_at'=q THEN RETURN existing; END IF;
 -- Serialize against the actual latest proposal. A verifier can arrive after
 -- a replacement, or before the original pending write becomes visible.
 IF p_verifier_event IS NOT NULL AND (
    existing->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION'
    OR existing->>'basis_sha256' IS DISTINCT FROM q->>'basis_sha256'
    OR existing->'proposal' IS DISTINCT FROM q->'proposal'
 ) THEN RETURN NULL; END IF;
 IF existing->'independently_qualified'='true'::jsonb AND q->'independently_qualified'<>'true'::jsonb THEN RETURN NULL; END IF;
 IF jsonb_array_length(history)>=8 THEN RETURN NULL; END IF;
 q:=q||jsonb_build_object('recorded_at',clock_timestamp());
 UPDATE reality_internal.external_universe_inquiry_v1 SET pre_shift_decision_history=history||jsonb_build_array(q)
 WHERE event_id=p_event;
 RETURN q;
END $record$;
REVOKE ALL ON FUNCTION public.reality_record_isolate_pre_shift_disposition_v1(uuid,uuid,jsonb,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_record_isolate_pre_shift_disposition_v1(uuid,uuid,jsonb,uuid) TO service_role;

CREATE FUNCTION public.reality_read_owner_current_pre_shift_acts_v1(p_owner uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $read$
DECLARE rows jsonb;
BEGIN
 IF p_owner IS NULL THEN RETURN NULL; END IF;
 SELECT coalesce(jsonb_agg(x.result ORDER BY x.ref),'[]'::jsonb) INTO rows
 FROM (
  SELECT q->>'source_ref' ref,jsonb_build_object('source_ref',q->>'source_ref',
   'qualification_receipt_sha256',q->>'qualification_receipt_sha256','execution_authorized',false) result
  FROM reality_internal.external_universe_inquiry_v1 u
  JOIN reality_internal.external_business_observation_outbox_v1 a ON a.event_id=u.event_id AND a.owner_id=p_owner
  JOIN LATERAL (SELECT u.pre_shift_decision_history->-1 AS r) h ON true
  JOIN LATERAL (SELECT reality_internal.read_current_pre_shift_qualification_v1(p_owner,u.event_id,
   CASE WHEN h.r->>'decision'='ACT' THEN h.r->'proposal' END,
   CASE WHEN h.r->>'decision'='ACT' THEN (h.r->>'verifier_event_id')::uuid END) AS q) v ON true
  WHERE a.source_provider='reality-employee-work' AND h.r->>'decision'='ACT'
   AND q=h.r-'recorded_at'
   AND q->>'qualification_receipt_sha256'=h.r->>'qualification_receipt_sha256'
  ORDER BY a.known_at DESC,a.event_id LIMIT 20
 ) x;
 RETURN jsonb_build_object('status','OWNER_PRE_SHIFT_QUALIFIED_ACTS_READ_ONLY','owner_id',p_owner,
 'read_only',true,'execution_authorized',false,'installation_authorized',false,'items',rows);
END $read$;
REVOKE ALL ON FUNCTION public.reality_read_owner_current_pre_shift_acts_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_owner_current_pre_shift_acts_v1(uuid) TO service_role;
-- Only after the existing independent verifier commits its exact result.
-- Ignore all unrelated verified observations and do not turn a failed
-- qualification into a verified no-action decision.
CREATE FUNCTION reality_internal.return_exact_pre_shift_qualification_v1(p_owner uuid,p_target uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $return$
DECLARE a reality_internal.external_business_observation_outbox_v1%ROWTYPE; c jsonb; pending jsonb;
BEGIN
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=p_target AND owner_id=p_owner
  AND source_provider='reality-qualification';
 IF NOT FOUND OR a.observation IS NULL OR left(a.observation,1)<>'{' OR length(a.observation)>500 THEN RETURN NULL; END IF;
 BEGIN c:=a.observation::jsonb;
 EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF c->>'schema' IS DISTINCT FROM 'pre-shift-qualification-claim-v1'
  OR coalesce(c->>'inquiry_event_id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
  OR coalesce(c->>'basis_sha256','')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 SELECT h.item INTO pending FROM reality_internal.external_universe_inquiry_v1 u
  JOIN LATERAL jsonb_array_elements(u.pre_shift_decision_history) WITH ORDINALITY h(item,seq) ON true
  WHERE u.event_id=(c->>'inquiry_event_id')::uuid AND h.item->>'basis_sha256'=c->>'basis_sha256'
   AND h.item->>'qualification_target_claim'=a.observation AND h.item->>'status'='PRE_SHIFT_PENDING_VERIFICATION'
  ORDER BY h.seq DESC LIMIT 1;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN public.reality_record_isolate_pre_shift_disposition_v1(p_owner,(c->>'inquiry_event_id')::uuid,pending->'proposal',p_target);
END $return$;
REVOKE ALL ON FUNCTION reality_internal.return_exact_pre_shift_qualification_v1(uuid,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.reality_isolate_external_outcome_verifier_v1(p_capability text, p_owner uuid, p_target uuid, p_receipt text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE binding reality_internal.isolate_external_outcome_verifier_v1%rowtype; a jsonb;
 scope_rev text; returned jsonb; hold_basis jsonb; sealed_hold jsonb;
 consent reality_internal.isolate_ppf_release_consent_v1%ROWTYPE;
BEGIN
 IF p_owner IS NULL OR p_target IS NULL OR coalesce(p_receipt,'') !~ '^sha256:[0-9a-f]{64}$'
  OR coalesce(p_capability,'') !~ '^[a-f0-9]{64}$'
  OR coalesce(p_phase,'') NOT IN ('target','allowance','replay','record','dispatch','ack','ppf_experience','ppf_reconsideration',
    'forecast_recheck_ready','adaptive_admit','adaptive_target','adaptive_allowance','adaptive_replay','adaptive_record','adaptive_unresolved','adaptive_followup')
  OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_external_outcome_verifier_v1
 WHERE capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF starts_with(p_phase,'adaptive_') THEN
  RETURN reality_internal.isolate_adaptive_verifier_check_v1(
   binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload);
 END IF;
 IF p_phase NOT IN ('dispatch','ack') AND EXISTS(
   SELECT 1 FROM reality_internal.external_verifier_recheck_judgment_v1 j WHERE j.check_source_grant_id=binding.source_grant_id
 ) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM reality_internal.external_outcome_source_allowance_v1 g
  WHERE g.source_grant_id=binding.source_grant_id AND g.revalidation_of_receipt_sha256 IS NOT NULL)
 THEN RETURN reality_internal.isolate_verifier_correction_v1(
  binding.source_grant_id,p_owner,p_target,p_receipt,p_phase,p_payload); END IF;
 IF p_phase IN ('dispatch','ack') THEN RETURN NULL; END IF;
 a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
 IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM binding.source_grant_id::text
  OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
 IF p_phase='target' AND p_payload='{}' THEN
  RETURN reality_internal.read_external_outcome_verification_target_v1(p_owner,p_target,p_receipt);
 ELSIF p_phase='allowance' AND p_payload='{}' THEN
  RETURN a;
 ELSIF p_phase='forecast_recheck_ready' AND a->>'source_system'='github-actions'
  AND p_payload=jsonb_build_object('receipt_sha256',p_payload->>'receipt_sha256')
  AND coalesce(p_payload->>'receipt_sha256','')~'^sha256:[a-f0-9]{64}$' THEN
  RETURN reality_internal.read_ppf_forecast_recheck_delivery_v1(p_owner,p_target,p_payload->>'receipt_sha256');
 ELSIF p_phase='replay' AND p_payload=a THEN
  RETURN reality_internal.read_external_outcome_verifier_replay_v1(p_owner,p_target,p_receipt,a);
 ELSIF p_phase IN ('ppf_experience','ppf_reconsideration') AND
       p_payload=jsonb_build_object('verification_id',p_payload->'verification_id','receipt_sha256',p_payload->'receipt_sha256') THEN
  SELECT w.scope_revision INTO scope_rev FROM reality_internal.read_external_observation_source_scope_v1(
    p_target,p_owner,p_receipt) w WHERE w.scope_id=binding.source_grant_id;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT x.item INTO returned FROM jsonb_array_elements(reality_internal.read_ppf_verified_experiences_v1(
    p_owner,clock_timestamp(),binding.source_grant_id,scope_rev,NULL,NULL,'reality-release')) x(item)
  WHERE x.item->'verification'->>'verification_id'=p_payload->>'verification_id'
    AND x.item->'verification'->>'receipt_sha256'=p_payload->>'receipt_sha256';
  IF p_phase='ppf_experience' THEN RETURN returned; END IF;
  -- Only the existing independent, committed DISPROVEN receipt can trigger
  -- this native PPF hold. An observed pass cannot open governed work.
  IF returned->'verification'->>'disposition' IS DISTINCT FROM 'DISPROVEN' THEN RETURN NULL; END IF;
  SELECT * INTO consent FROM reality_internal.isolate_ppf_release_consent_v1
  WHERE scope_fingerprint=scope_rev AND owner_id=p_owner AND review_id='PPF-RELEASE-01'
    AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR SHARE;
  IF NOT FOUND OR binding.expires_at<=clock_timestamp() THEN RETURN NULL; END IF;
  hold_basis:=jsonb_build_object('status','PPF_EXACT_RELEASE_HOLD_RECORDED',
    'reason','PINNED_ACCEPTANCE_CLAIM_DISPROVEN','target_observation_id',p_target,
    'target_receipt_sha256',p_receipt,'verification_id',p_payload->'verification_id',
    'verification_receipt_sha256',p_payload->'receipt_sha256',
    'verification_known_at',returned->'verification'->'known_at',
    'source_scope_revision',scope_rev,'execution_authorized',false,'installation_authorized',false,
    'original_job_completed',false,'production_changed',false);
  INSERT INTO reality_internal.external_universe_inquiry_v1
   (event_id,claim_id,claim_until,source_scope_id,source_scope_revision,grant_activated_at,receipt)
  VALUES(p_target,gen_random_uuid(),consent.expires_at,binding.source_grant_id,scope_rev,consent.approved_at,
   hold_basis||jsonb_build_object('recorded_at',clock_timestamp(),'decision_receipt_sha256',
    'sha256:'||encode(sha256(convert_to(hold_basis::text,'UTF8')),'hex')))
  ON CONFLICT(event_id) DO NOTHING;
  SELECT i.receipt INTO sealed_hold FROM reality_internal.external_universe_inquiry_v1 i
  WHERE i.event_id=p_target AND i.source_scope_id=binding.source_grant_id
   AND i.source_scope_revision=scope_rev AND i.grant_activated_at=consent.approved_at
   AND i.receipt @> hold_basis
   AND i.receipt->>'decision_receipt_sha256'='sha256:'||encode(sha256(convert_to(hold_basis::text,'UTF8')),'hex');
  RETURN sealed_hold;
 ELSIF p_phase='record' AND p_payload->'allowance'=a
  AND p_payload->'proof'->>'target_receipt_sha256'=p_receipt THEN
  returned:=reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,p_payload->'proof',a);
  IF returned->>'standing'='CURRENT_VERIFIED' AND returned->>'disposition'='CONFIRMED' THEN
   PERFORM reality_internal.return_exact_pre_shift_qualification_v1(p_owner,p_target);
  END IF;
  RETURN returned;
 END IF;
 RETURN NULL;
END $function$;
COMMIT;
