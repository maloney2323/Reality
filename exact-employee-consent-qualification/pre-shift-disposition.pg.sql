\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.employee_discovery_observations_v1 (
 owner_id uuid,source_identity text,source_ref text,evidence_sha256 text,disposition text,
 qualified_job_created boolean DEFAULT false,shift_authorized boolean DEFAULT false,
 installation_authorized boolean DEFAULT false,production_changed boolean DEFAULT false);
CREATE TABLE reality_internal.external_business_observation_outbox_v1 (
 event_id uuid PRIMARY KEY,owner_id uuid,source_provider text,source_ref text,provider_revision_sha256 text,
 evidence_receipt_sha256 text,known_at timestamptz,observation text);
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
\ir ../sql/reality-isolate-pre-shift-disposition-v1.sql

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
  INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES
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
  IF state<>'HOLD' AND public.reality_record_isolate_pre_shift_disposition_v1(own,e,proposal,NULL) IS NOT NULL
  THEN RAISE EXCEPTION 'UNVERIFIED_%_WAS_ACCEPTED',state; END IF;
  IF state='HOLD' THEN
    q:=public.reality_record_isolate_pre_shift_disposition_v1(own,e,proposal,NULL);
    IF q->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION' OR q->'independently_qualified' IS DISTINCT FROM 'false'::jsonb
      THEN RAISE EXCEPTION 'HOLD_WAS_NOT_DURABLE_OR_HONEST: %',q; END IF;
  END IF;
  basis:='sha256:'||encode(sha256(convert_to(jsonb_build_array('pre-shift-disposition-v1',own,e,event_receipt,rev,scope,rev,proposal)::text,'UTF8')),'hex');
  claim_hash:=jsonb_build_object('schema','pre-shift-qualification-claim-v1','basis_sha256',basis,
   'inquiry_event_id',e,'decision_receipt_sha256',digest,'disposition',state)::text;
  INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES
   (ve,own,'reality-qualification',target,rev,proof,at_time,claim_hash);
  INSERT INTO reality_internal.external_observation_source_scope_v1 VALUES(ve,own,proof,scope,rev,at_time,expiry,NULL);
  INSERT INTO reality_internal.external_outcome_source_allowance_v1 VALUES
   (grant_id,own,ve,proof,'sha256:'||encode(sha256(convert_to(to_json(claim_hash)::text,'UTF8')),'hex'),
    'github-actions',external,expiry,NULL,NULL);
  INSERT INTO reality_internal.external_universe_verified_readback_v1 VALUES(ve,jsonb_build_object(
    'owner_id',own,'standing','CURRENT_VERIFIED','disposition','CONFIRMED','source_system','github-actions','source_ref',external,
    'target_observation_id',ve,'target_receipt_sha256',proof,'target_claim_sha256',
    'sha256:'||encode(sha256(convert_to(to_json(claim_hash)::text,'UTF8')),'hex'),
    'source_read_authorized',true,'execution_authorized',false,'receipt_sha256',sig,'source_receipt_sha256',provider_receipt),
   jsonb_build_object('owner_id',own,'observation_id',ve,'receipt_sha256',proof,'claim',claim_hash),at_time);
  IF public.reality_record_isolate_pre_shift_disposition_v1(other,e,proposal,ve) IS NOT NULL OR
    public.reality_record_isolate_pre_shift_disposition_v1(own,e,proposal||jsonb_build_object('reason','Changed claim.'),ve) IS NOT NULL
    THEN RAISE EXCEPTION 'APPROVAL_BOUND_TO_WRONG_OWNER_OR_PROPOSAL'; END IF;
  saved:=public.reality_record_isolate_pre_shift_disposition_v1(own,e,proposal,ve);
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