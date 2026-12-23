\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.employee_discovery_observations_v1 (
 owner_id uuid,source_identity text,source_ref text,evidence_sha256 text,disposition text,
 qualified_job_created boolean DEFAULT false,shift_authorized boolean DEFAULT false,
 installation_authorized boolean DEFAULT false,production_changed boolean DEFAULT false);
CREATE TABLE reality_internal.external_business_observation_outbox_v1 (
 event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),owner_id uuid,source_provider text,source_ref text,provider_revision_sha256 text,
 evidence_receipt_sha256 text,known_at timestamptz,observation text,intake_wake_sha256 text);
CREATE TABLE reality_internal.external_observation_source_scope_v1 (
 event_id uuid PRIMARY KEY,owner_id uuid,evidence_receipt_sha256 text,scope_id uuid,scope_revision text,grant_activated_at timestamptz,
 expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.external_universe_inquiry_v1 (
 event_id uuid PRIMARY KEY,source_scope_id uuid,source_scope_revision text,grant_activated_at timestamptz,receipt jsonb);
CREATE TABLE reality_internal.external_universe_verified_readback_v1 (
 target_event_id uuid PRIMARY KEY,verifier_readback jsonb,external_observation jsonb,recorded_at timestamptz);
CREATE TABLE reality_internal.external_outcome_source_allowance_v1 (
 source_grant_id uuid PRIMARY KEY,owner_id uuid,target_observation_id uuid,target_receipt_sha256 text,target_claim_sha256 text,
 source_system text,source_ref text,expires_at timestamptz,revoked_at timestamptz,revalidation_of_receipt_sha256 text);
CREATE TABLE reality_internal.external_outcome_verdict_correction_v1 (target_event_id uuid);
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1 (owner_id uuid,source_ref text,outcome text,production_changed boolean);
-- Existing source and verifier readback boundaries are represented by disposable
-- fixtures here. These are not any hosted grant, provider result, or model receipt.
CREATE FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
 RETURNS TABLE(scope_id uuid,scope_revision text,grant_activated_at timestamptz,expires_at timestamptz) LANGUAGE sql AS $scope$
 SELECT s.scope_id,s.scope_revision,s.grant_activated_at,s.expires_at FROM reality_internal.external_observation_source_scope_v1 s
 WHERE (s.event_id,s.owner_id,s.evidence_receipt_sha256)=($1,$2,$3) AND s.revoked_at IS NULL AND s.expires_at>clock_timestamp()
 $scope$;
CREATE FUNCTION reality_internal.ppf_employee_material_revision_v1(d reality_internal.employee_discovery_observations_v1) RETURNS text
 LANGUAGE sql AS 'SELECT d.evidence_sha256';
CREATE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamptz) RETURNS text
 LANGUAGE sql AS $obs$
 SELECT observation FROM reality_internal.external_business_observation_outbox_v1 e
 WHERE (e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at)=($1,$2,$3,$4,$5)
 $obs$;
CREATE TABLE reality_internal.isolate_external_outcome_verifier_v1 (
 capability_sha256 text,revoked_at timestamptz,expires_at timestamptz,source_grant_id uuid);
CREATE TABLE reality_internal.isolate_ppf_release_consent_v1 (
 scope_fingerprint text,owner_id uuid,review_id text,revoked_at timestamptz,expires_at timestamptz,approved_at timestamptz);
CREATE TABLE reality_internal.external_verifier_recheck_judgment_v1 (check_source_grant_id uuid);
CREATE FUNCTION reality_internal.read_exact_external_outcome_allowance_v1(uuid,uuid,text) RETURNS jsonb
 LANGUAGE sql AS $allowance$
 SELECT jsonb_build_object('source_grant_id',source_grant_id,'source_system',source_system)
 FROM reality_internal.external_outcome_source_allowance_v1 g
 WHERE (g.owner_id,g.target_observation_id,g.target_receipt_sha256)=($1,$2,$3)
 $allowance$;
CREATE FUNCTION reality_internal.record_external_outcome_under_allowance_v1(uuid,uuid,jsonb,jsonb)
 RETURNS jsonb LANGUAGE sql AS $fixture$
 SELECT v.verifier_readback FROM reality_internal.external_universe_verified_readback_v1 v WHERE v.target_event_id=$2
 $fixture$;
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
  RETURN reality_internal.record_external_outcome_under_allowance_v1(p_owner,p_target,p_payload->'proof',a);
 END IF;
 RETURN NULL;
END $function$;
\ir ../sql/reality-isolate-pre-shift-disposition-v1.sql
\ir ../sql/reality-isolate-pre-shift-verifier-target-v1.sql

BEGIN;
DO $proof$
DECLARE
 own uuid:=gen_random_uuid(); other uuid:=gen_random_uuid(); e uuid; ve uuid; scope uuid; grant_id uuid;
 act_event uuid; act_verifier uuid; rev text; event_receipt text; provider_receipt text; claim_hash text; target text;
 raw text; external text; digest text; sig text; proof text; basis text; state text; i int:=0; proposal jsonb;
 q jsonb; saved jsonb; got jsonb; act_proposal jsonb; valid_time timestamptz:=clock_timestamp()+interval '10 minutes';
 expiry timestamptz:=clock_timestamp()+interval '20 minutes'; at_time timestamptz:=clock_timestamp()-interval '1 second';
BEGIN
 FOREACH state IN ARRAY ARRAY['ACT','DEFER','HOLD','NO_ACTION'] LOOP
  i:=i+1;e:=gen_random_uuid();ve:=gen_random_uuid();scope:=gen_random_uuid();grant_id:=gen_random_uuid();
  raw:='https://github.com/maloney2323/Reality/issues/'||(900000+i)::text;
  external:='provider:github-actions:maloney2323/Reality:fixture-'||i::text;
  target:='provider:reality-qualification:fixture-'||i::text;
  rev:='sha256:'||repeat(i::text,64);event_receipt:='sha256:'||repeat('3',64);
  provider_receipt:='sha256:'||repeat('4',64);proof:='sha256:'||repeat('5',64);
  digest:='sha256:'||repeat('6',64);sig:='sha256:'||repeat('7',64);
  INSERT INTO reality_internal.employee_discovery_observations_v1(owner_id,source_identity,source_ref,evidence_sha256,disposition)
   VALUES(own,'github:issue:'||(900000+i)::text,raw,rev,'NEEDS_CURRENT_VALIDATION');
  INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,owner_id,source_provider,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation) VALUES
   (e,own,'reality-employee-work','provider:reality-employee-work:'||encode(sha256(convert_to('github:issue:'||(900000+i)::text,'UTF8')),'hex'),
    rev,event_receipt,at_time,'A neutral operational observation, not a diagnosis');
  INSERT INTO reality_internal.external_observation_source_scope_v1 VALUES (e,own,event_receipt,scope,rev,at_time,expiry,NULL);
  INSERT INTO reality_internal.external_universe_inquiry_v1(event_id,source_scope_id,source_scope_revision,grant_activated_at,receipt)
   VALUES(e,scope,rev,at_time,jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','decision_receipt_sha256',digest,
     'evidence_receipt_sha256',event_receipt,'execution_authorized',false,'decision_sha256',sig,
     'decision',jsonb_build_object('evidence_ids',jsonb_build_array('evidence_1','evidence_2')),
     'advisory_signal',jsonb_build_object('intake_packet','rsp:'||repeat('1',32),'output_packet','rsp:'||repeat('2',32),
       'intake_transformation','tr:'||repeat('3',32),'output_transformation','tr:'||repeat('4',32),
       'output_sha256',sig,'exact_decision_sha256',sig)));
  proposal:=jsonb_build_object('decision',state,'decision_receipt_sha256',digest,
   'evidence_ids',jsonb_build_array('evidence_1','evidence_2'),'reason','Scope and consequence were compared.',
   'uncertainty','Other causes are not established.','valid_until',to_char(valid_time AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
   'reconsider_when','The acceptance evidence changes.','related_hypotheses',jsonb_build_array(
    jsonb_build_object('status','HYPOTHESIS_NOT_VERIFIED','relationship','The observations may be related.',
      'evidence_ids',jsonb_build_array('evidence_1','evidence_2'))));
  IF state='ACT' THEN
   proposal:=proposal||jsonb_build_object('execution_plan',jsonb_build_object('success_test','Check the original acceptance contract.',
    'failure_condition','Stop if evidence cannot identify the exact original.','verification_source_ref','provider:github-actions:fixture-after',
    'authority_required','Separate exact owner start and installation rulings.','expected_cost','Bounded effort, not measured.',
    'expected_benefit','Potential outcome only, not a causal estimate.'));
  END IF;
  -- Without a typed saved decision the stage function cannot invent a proposal.
  IF public.reality_stage_isolate_pre_shift_verifier_target_v1(own,e) IS NOT NULL
  THEN RAISE EXCEPTION 'UNRECORDED_PROPOSAL_STAGED'; END IF;
  UPDATE reality_internal.external_universe_inquiry_v1
  SET receipt=jsonb_set(receipt,'{decision,pre_shift_proposal}',proposal-'decision_receipt_sha256') WHERE event_id=e;
  q:=public.reality_stage_isolate_pre_shift_verifier_target_v1(own,e);
  IF q->>'status' IS DISTINCT FROM 'EXACT_PRE_SHIFT_VERIFIER_TARGET_STAGED'
   OR q->'independently_qualified' IS DISTINCT FROM 'false'::jsonb
   OR q->'new_source_access_authorized' IS DISTINCT FROM 'false'::jsonb
   OR q->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
   OR q IS DISTINCT FROM public.reality_stage_isolate_pre_shift_verifier_target_v1(own,e)
   OR public.reality_stage_isolate_pre_shift_verifier_target_v1(other,e) IS NOT NULL
   OR has_function_privilege('authenticated','public.reality_stage_isolate_pre_shift_verifier_target_v1(uuid,uuid)','EXECUTE')
  THEN RAISE EXCEPTION 'PRE_SHIFT_TARGET_NOT_EXACT_OR_REPLAY_SAFE: %',q; END IF;
  ve:=(q->>'target_event_id')::uuid;
  proof:=q->>'target_evidence_receipt_sha256';
  IF EXISTS(SELECT FROM reality_internal.external_observation_source_scope_v1 WHERE event_id=ve)
   OR EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1 WHERE target_observation_id=ve)
  THEN RAISE EXCEPTION 'TARGET_STAGE_GRANTED_AUTHORITY'; END IF;
  IF jsonb_array_length(public.reality_read_owner_current_pre_shift_acts_v1(own)->'items') IS DISTINCT FROM
   (CASE WHEN i=1 THEN 0 ELSE 1 END) THEN
   RAISE EXCEPTION 'UNVERIFIED_PROPOSAL_REACHED_PLANNER'; END IF;
  basis:='sha256:'||encode(sha256(convert_to(jsonb_build_array('pre-shift-disposition-v1',own,e,event_receipt,rev,scope,rev,proposal)::text,'UTF8')),'hex');
  claim_hash:=jsonb_build_object('schema','pre-shift-qualification-claim-v1','basis_sha256',basis,
   'inquiry_event_id',e,'decision_receipt_sha256',digest,'disposition',state)::text;
  IF NOT EXISTS (SELECT FROM reality_internal.external_business_observation_outbox_v1
   WHERE event_id=ve AND owner_id=own AND observation=claim_hash AND evidence_receipt_sha256=proof
   AND provider_revision_sha256=basis AND source_provider='reality-qualification')
  THEN RAISE EXCEPTION 'NATIVE_TARGET_NOT_BOUND_TO_SAVED_PROPOSAL'; END IF;
  RAISE NOTICE 'PASS exact native % target, no issued source or execution authority',state;
  -- Simulated independently authorized provider and readback in this disposable fixture.
  INSERT INTO reality_internal.external_observation_source_scope_v1 VALUES(ve,own,proof,scope,rev,at_time,expiry,NULL);
  INSERT INTO reality_internal.external_outcome_source_allowance_v1 VALUES
   (grant_id,own,ve,proof,'sha256:'||encode(sha256(convert_to(to_json(claim_hash)::text,'UTF8')),'hex'),
    'github-actions',external,expiry,NULL,NULL);
  INSERT INTO reality_internal.external_universe_verified_readback_v1 VALUES(ve,jsonb_build_object(
    'owner_id',own,'standing','CURRENT_VERIFIED','disposition','CONFIRMED','source_system','github-actions','source_ref',external,
    'target_observation_id',ve,'target_receipt_sha256',proof,'target_claim_sha256',
    'sha256:'||encode(sha256(convert_to(to_json(claim_hash)::text,'UTF8')),'hex'),
    'source_read_authorized',true,'execution_authorized',false,'receipt_sha256',sig,'source_receipt_sha256',provider_receipt),
   jsonb_build_object('owner_id',own,'observation_id',ve,'receipt_sha256',proof,'claim',claim_hash),clock_timestamp());
  IF public.reality_record_isolate_pre_shift_disposition_v1(other,e,proposal,ve) IS NOT NULL OR
    public.reality_record_isolate_pre_shift_disposition_v1(own,e,proposal||jsonb_build_object('reason','Changed claim.'),ve) IS NOT NULL
    THEN RAISE EXCEPTION 'APPROVAL_BOUND_TO_WRONG_OWNER_OR_PROPOSAL'; END IF;
  INSERT INTO reality_internal.isolate_external_outcome_verifier_v1
  VALUES('sha256:'||encode(sha256(convert_to(repeat(i::text,64),'UTF8')),'hex'),NULL,expiry,grant_id);
  q:=public.reality_isolate_external_outcome_verifier_v1(repeat(i::text,64),own,ve,proof,'record',
   jsonb_build_object('proof',jsonb_build_object('target_receipt_sha256',proof),
    'allowance',jsonb_build_object('source_grant_id',grant_id,'source_system','github-actions')));
  IF q->>'standing' IS DISTINCT FROM 'CURRENT_VERIFIED' THEN RAISE EXCEPTION 'VERIFIER_HOST_BOUNDARY_HELD'; END IF;
  SELECT pre_shift_decision_history->-1 INTO saved FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=e;
  IF saved->>'status' IS DISTINCT FROM 'PRE_SHIFT_DECISION_INDEPENDENTLY_QUALIFIED'
   OR saved->>'decision' IS DISTINCT FROM state OR saved->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
   OR public.reality_record_isolate_pre_shift_disposition_v1(own,e,proposal,ve) IS DISTINCT FROM saved
  THEN RAISE EXCEPTION 'NATIVE_DISPOSITION_UNCONFIRMED %: %',state,saved; END IF;
  IF state='ACT' THEN act_event:=e;act_verifier:=ve;act_proposal:=proposal; END IF;
 END LOOP;
 got:=public.reality_read_owner_current_pre_shift_acts_v1(own);
 IF jsonb_array_length(got->'items') IS DISTINCT FROM 1 OR (got#>>'{items,0,source_ref}') IS DISTINCT FROM
 'https://github.com/maloney2323/Reality/issues/900001'
 OR got->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 OR EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1
   WHERE jsonb_array_length(pre_shift_decision_history)>2)
 THEN RAISE EXCEPTION 'PLANNER_ACCEPTED_NON_ACT_OR_REPLAY: %',got; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET evidence_sha256='sha256:'||repeat('f',64)
 WHERE owner_id=own AND source_identity='github:issue:900001';
 IF jsonb_array_length(public.reality_read_owner_current_pre_shift_acts_v1(own)->'items') IS DISTINCT FROM 0
 THEN RAISE EXCEPTION 'STALE_EVIDENCE_REACHED_PLANNER'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET evidence_sha256='sha256:'||repeat('1',64)
 WHERE owner_id=own AND source_identity='github:issue:900001';
 INSERT INTO reality_internal.external_outcome_verdict_correction_v1 VALUES(act_verifier);
 IF jsonb_array_length(public.reality_read_owner_current_pre_shift_acts_v1(own)->'items') IS DISTINCT FROM 0
 OR public.reality_record_isolate_pre_shift_disposition_v1(own,act_event,act_proposal,act_verifier) IS NOT NULL
 THEN RAISE EXCEPTION 'CORRECTED_VERIFICATION_REACHED_PLANNER'; END IF;
 RAISE NOTICE 'PASS four dispositions, exact receipt, future ACT planner only, stale source and correction fences; authority unchanged';
END $proof$;
ROLLBACK;