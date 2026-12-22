-- Pre-shift disposition on the existing Universe inquiry. No job, shift, wake,
-- source grant, provider call, or execution/installation authority is created.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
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
 IF state='HOLD' AND p_verifier_event IS NULL THEN
  RETURN jsonb_build_object('status','PRE_SHIFT_PENDING_VERIFICATION','decision',state,'basis_sha256',basis,
    'source_ref',ref,'proposal',p,'independently_qualified',false,'execution_authorized',false,'installation_authorized',false);
 END IF;
 IF p_verifier_event IS NULL OR p_verifier_event=p_event THEN RETURN NULL; END IF;
 -- A verifier's prior success on the raw discovery is NOT qualification.
 -- Its separately admitted claim must cover the exact proposed disposition.
 verifier_claim:=jsonb_build_object('schema','pre-shift-qualification-claim-v1','basis_sha256',basis,
  'inquiry_event_id',p_event,'decision_receipt_sha256',p->>'decision_receipt_sha256','disposition',state)::text;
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
COMMIT;
