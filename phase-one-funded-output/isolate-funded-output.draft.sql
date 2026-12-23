-- Draft migration. Exact isolate, no live deploy or policy minting.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'ISOLATE_REQUIRED'; END IF;
END $guard$;
CREATE FUNCTION reality_internal.read_funded_work_output_policy_candidate_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_manifest text,p_readiness text,p_probe_by timestamptz)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $policy$
DECLARE p reality_internal.isolate_work_independent_source_policy_v1%ROWTYPE;
 t reality_internal.isolate_work_batch_transport_proof_v1%ROWTYPE;
 h reality_internal.isolate_work_historical_receipt_capability_v1%ROWTYPE;
 d jsonb; s jsonb; packet text; until_at timestamptz; current_at timestamptz:=clock_timestamp();
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_probe_by IS NULL THEN RETURN NULL; END IF;
 until_at:=reality_internal.read_current_work_composite_readiness_v1(p_owner,p_inventory,p_deployment,p_readiness);
 IF until_at IS NULL OR until_at<=current_at THEN RETURN NULL; END IF;
 SELECT * INTO t FROM reality_internal.isolate_work_batch_transport_proof_v1
 WHERE (owner_id,inventory_sha256,deployment_id,manifest_sha256,readiness_sha256)=
 (p_owner,p_inventory,p_deployment,p_manifest,p_readiness)
 AND revoked_at IS NULL AND expires_at>current_at FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO h FROM reality_internal.isolate_work_historical_receipt_capability_v1
 WHERE (owner_id,inventory_sha256,deployment_id,manifest_sha256)=(p_owner,p_inventory,p_deployment,p_manifest)
 AND revoked_at IS NULL AND expires_at>current_at FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 d:=reality_internal.read_exact_work_archive_donor_capability_v1(p_owner,p_inventory,p_deployment,p_manifest);
 IF d->>'status' IS DISTINCT FROM 'SIGNED_ARCHIVE_CAPABILITY_CURRENT' THEN RETURN NULL; END IF;
 SELECT * INTO p FROM reality_internal.isolate_work_independent_source_policy_v1
 WHERE (owner_id,inventory_sha256,deployment_id,manifest_sha256)=(p_owner,p_inventory,p_deployment,p_manifest)
 AND revoked_at IS NULL AND probe_verified_unix<=extract(epoch FROM p_probe_by)
 AND expires_unix>extract(epoch FROM current_at) FOR SHARE NOWAIT;
 IF NOT FOUND OR p.verifier_key_id IN (t.vault_key_id,h.vault_key_id) OR p.verifier_key_id::text=d->>'source_key_id'
 OR p.probe_receipt_sha256 IN (t.receipt_sha256,h.capability_receipt_sha256,d->>'capability_receipt_sha256')
 OR coalesce(p.source_ref,'')!~'^provider:reality-independent-work-review:[a-f0-9]{64}$'
 OR coalesce(p.probe_signature_hex,'')!~'^[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 packet:=concat_ws(chr(10),'reality-work-independent-source-policy-v1',p_owner::text,p_inventory,p_deployment,p_manifest,
  p.source_ref,p.verifier_key_id::text,p.probe_receipt_sha256,p.probe_verified_unix::text,p.expires_unix::text);
 IF p.readiness_sha256 IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to(packet,'UTF8')),'hex') THEN RETURN NULL; END IF;
 s:=reality_internal.ppf_employee_delivery_secret_v1(p.verifier_key_id);
 IF s->>'purpose' IS DISTINCT FROM 'WORK_INDEPENDENT_VERIFIER_V1' OR coalesce(s->>'seed','')!~'^[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 IF extensions.hmac(convert_to(packet,'UTF8'),decode(s->>'seed','hex'),'sha256') IS DISTINCT FROM decode(p.probe_signature_hex,'hex')
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','FUNDED_WORK_OUTPUT_POLICY_CURRENT','receipt_sha256',p.readiness_sha256,
  'source_ref',p.source_ref,'expires_at',least(until_at,to_timestamp(p.expires_unix)),
  'independently_qualified',false,'execution_authorized',false);
END $policy$;
REVOKE ALL ON FUNCTION reality_internal.read_funded_work_output_policy_candidate_v1(uuid,text,text,text,text,timestamptz) FROM public,anon,authenticated,service_role;
CREATE TABLE reality_internal.isolate_work_approved_output_policy_v1 (
 owner_id uuid NOT NULL, inventory_sha256 text NOT NULL, deployment_id text NOT NULL,
 approval_receipt_sha256 text NOT NULL CHECK(approval_receipt_sha256~'^sha256:[a-f0-9]{64}$'),
 manifest_sha256 text NOT NULL CHECK(manifest_sha256~'^sha256:[a-f0-9]{64}$'),
 review_sha256 text NOT NULL CHECK(review_sha256~'^sha256:[a-f0-9]{64}$'),
 policy_sha256 text NOT NULL CHECK(policy_sha256~'^sha256:[a-f0-9]{64}$'),
 policy_source_ref text NOT NULL CHECK(policy_source_ref~'^provider:reality-independent-work-review:[a-f0-9]{64}$'),
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id),
 FOREIGN KEY(owner_id,inventory_sha256,deployment_id) REFERENCES reality_internal.isolate_work_batch_funded_v1
  (owner_id,inventory_sha256,deployment_id)
);
ALTER TABLE reality_internal.isolate_work_approved_output_policy_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE reality_internal.isolate_work_approved_output_policy_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION reality_internal.deny_funded_work_output_policy_pin_rewrite_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path='' AS $a$ BEGIN
 RAISE EXCEPTION 'WORK_OUTPUT_POLICY_PIN_IS_APPEND_ONLY';
END $a$;
REVOKE ALL ON FUNCTION reality_internal.deny_funded_work_output_policy_pin_rewrite_v1() FROM public,anon,authenticated,service_role;
CREATE TRIGGER funded_output_policy_pin_append_only_v1 BEFORE UPDATE OR DELETE
 ON reality_internal.isolate_work_approved_output_policy_v1 FOR EACH ROW
 EXECUTE FUNCTION reality_internal.deny_funded_work_output_policy_pin_rewrite_v1();
CREATE FUNCTION reality_internal.read_funded_work_output_policy_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $policy$
DECLARE c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 binding reality_internal.isolate_work_approved_output_policy_v1%ROWTYPE; current_policy jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1
 WHERE (owner_id,inventory_sha256,deployment_id,approval_receipt_sha256)=(p_owner,p_inventory,p_deployment,p_approval)
 AND revoked_at IS NULL AND approved_at<=clock_timestamp() AND expires_at>clock_timestamp() FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT k.* INTO binding FROM reality_internal.isolate_work_approved_output_policy_v1 k
 JOIN reality_internal.isolate_work_batch_funded_v1 f USING(owner_id,inventory_sha256,deployment_id)
 WHERE (k.owner_id,k.inventory_sha256,k.deployment_id,k.approval_receipt_sha256,k.manifest_sha256)=
  (p_owner,p_inventory,p_deployment,p_approval,c.manifest_sha256)
 AND k.review_sha256=f.review_sha256 AND f.approval_sha256=p_approval FOR SHARE OF k,f NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 current_policy:=reality_internal.read_funded_work_output_policy_candidate_v1(
  p_owner,p_inventory,p_deployment,c.manifest_sha256,c.readiness_sha256,c.approved_at);
 IF current_policy->>'status' IS DISTINCT FROM 'FUNDED_WORK_OUTPUT_POLICY_CURRENT'
  OR current_policy->>'receipt_sha256' IS DISTINCT FROM binding.policy_sha256
  OR current_policy->>'source_ref' IS DISTINCT FROM binding.policy_source_ref THEN RETURN NULL; END IF;
 RETURN current_policy||jsonb_build_object('expires_at',least(c.expires_at,(current_policy->>'expires_at')::timestamptz));
END $policy$;
REVOKE ALL ON FUNCTION reality_internal.read_funded_work_output_policy_v1(uuid,text,text,text) FROM public,anon,authenticated,service_role;
DO $drift$ BEGIN IF pg_get_functiondef('reality_internal.read_current_pre_shift_qualification_v1(uuid,uuid,jsonb,uuid)'::regprocedure) IS DISTINCT FROM $old_source$CREATE OR REPLACE FUNCTION reality_internal.read_current_pre_shift_qualification_v1(p_owner uuid, p_event uuid, p jsonb, p_verifier_event uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
END $function$
$old_source$ THEN RAISE EXCEPTION 'FUNDED_WORK_OUTPUT_SOURCE_DRIFT'; END IF; END $drift$;
CREATE OR REPLACE FUNCTION reality_internal.read_current_pre_shift_qualification_v1(p_owner uuid, p_event uuid, p jsonb, p_verifier_event uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 a reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 u reality_internal.external_universe_inquiry_v1%ROWTYPE;
 t reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 v reality_internal.external_universe_verified_readback_v1%ROWTYPE;
 w record; ts record; g reality_internal.external_outcome_source_allowance_v1%ROWTYPE;
 ref text; state text; validity timestamptz; now_at timestamptz; basis text; proof text; verifier_claim text;
 signal jsonb; h jsonb; link reality_internal.archived_work_event_approval_v1%ROWTYPE;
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
 SELECT * INTO link FROM reality_internal.archived_work_event_approval_v1 WHERE event_id=p_event AND owner_id=p_owner;
 IF FOUND THEN
  IF reality_internal.read_isolate_backlog_member_scope_v1(p_owner,link.inventory_sha256,link.deployment_id,
   link.approval_receipt_sha256,p_event,a.evidence_receipt_sha256,NULL)->>'status' IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE'
  OR reality_internal.read_funded_work_output_policy_v1(p_owner,link.inventory_sha256,link.deployment_id,
   link.approval_receipt_sha256)->>'status' IS DISTINCT FROM 'FUNDED_WORK_OUTPUT_POLICY_CURRENT' THEN RETURN NULL; END IF;
  SELECT d.source_ref INTO ref FROM reality_internal.read_work_archive_observations_v1(
   p_owner,link.inventory_sha256,link.deployment_id,link.approval_receipt_sha256) d
   WHERE d.owner_id=p_owner AND d.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
   AND a.source_ref='provider:reality-employee-work:'||encode(sha256(convert_to(d.source_identity,'UTF8')),'hex')
   AND a.provider_revision_sha256=reality_internal.ppf_employee_material_revision_v1(d)
   AND NOT(d.qualified_job_created OR d.shift_authorized OR d.installation_authorized OR d.production_changed);
 ELSE
 SELECT d.source_ref INTO ref FROM reality_internal.employee_discovery_observations_v1 d WHERE d.owner_id=p_owner
  AND a.source_ref='provider:reality-employee-work:'||encode(sha256(convert_to(d.source_identity,'UTF8')),'hex')
  AND a.provider_revision_sha256=reality_internal.ppf_employee_material_revision_v1(d)
  AND d.disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
  AND NOT(d.qualified_job_created OR d.shift_authorized OR d.installation_authorized OR d.production_changed)
  FOR SHARE OF d NOWAIT;
 END IF;
 IF ref IS NULL OR a.observation IS NULL OR a.observation IS DISTINCT FROM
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
END $function$;

DO $drift$ BEGIN IF pg_get_functiondef('public.reality_funded_discovery_step_v1(text,uuid,text,text,text,text,uuid,text,jsonb)'::regprocedure) IS DISTINCT FROM $old_source$CREATE OR REPLACE FUNCTION public.reality_funded_discovery_step_v1(p_phase text, p_owner uuid, p_inventory text, p_deployment text, p_approval text, p_capability_sha256 text, p_event uuid, p_evidence text, p jsonb)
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
END $function$
$old_source$ THEN RAISE EXCEPTION 'FUNDED_WORK_OUTPUT_SOURCE_DRIFT'; END IF; END $drift$;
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
 t timestamptz; known timestamptz; picked boolean; out_value jsonb; proposal jsonb; pending jsonb;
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
  v.snapshot_sha256,p->>'basis_sha256',p->>'decision_sha256',v.fresh_read_observation,t)::text,'UTF8')),'hex');
 out_value:=common||jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','model_inquiry_authorized',false,
  'funded_discovery_approval_sha256',p_approval,'independently_verified',false,'basis_sha256',p->>'basis_sha256',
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

DO $drift$ BEGIN IF pg_get_functiondef('reality_internal.issue_exact_work_verifier_scope_v1(uuid,uuid,uuid,text)'::regprocedure) IS DISTINCT FROM $old_source$CREATE OR REPLACE FUNCTION reality_internal.issue_exact_work_verifier_scope_v1(p_owner uuid, p_original uuid, p_target uuid, p_target_receipt text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 at_time timestamptz:=clock_timestamp();
 original reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 target reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 link reality_internal.archived_work_event_approval_v1%ROWTYPE;
 consent reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 binding reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 policy reality_internal.isolate_work_independent_source_policy_v1%ROWTYPE;
 transport reality_internal.isolate_work_batch_transport_proof_v1%ROWTYPE;
 prior reality_internal.isolate_work_verifier_issued_scope_v1%ROWTYPE;
 original_scope record;
 prec jsonb; proposition jsonb; proposal jsonb; verdict_plan jsonb; sec jsonb;
 policy_packet text; readiness text; claim_hash text; capability text; capability_hash text; grant_id uuid; deadline timestamptz;
 provider constant text:='reality-independent-work-review';
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR p_owner IS NULL OR p_original IS NULL OR p_target IS NULL OR p_original=p_target
  OR coalesce(p_target_receipt,'')!~'^sha256:[0-9a-f]{64}$'
 THEN RETURN NULL; END IF;

 SELECT * INTO link FROM reality_internal.archived_work_event_approval_v1
 WHERE event_id=p_original AND owner_id=p_owner FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
  'isolate-work-backlog-batch:'||p_owner::text,0));
 SELECT * INTO consent FROM reality_internal.isolate_work_backlog_batch_consent_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND approval_receipt_sha256=link.approval_receipt_sha256
 AND approved_at<=at_time AND expires_at>at_time AND revoked_at IS NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND manifest_sha256=consent.manifest_sha256 AND readiness_sha256=consent.readiness_sha256
 AND bound_at<=consent.approved_at AND expires_at>=consent.expires_at AND revoked_at IS NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT reality_internal.has_current_work_batch_transport_proof_v1(
  p_owner,link.inventory_sha256,link.deployment_id,binding.readiness_sha256) THEN RETURN NULL; END IF;
 SELECT * INTO transport FROM reality_internal.isolate_work_batch_transport_proof_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND readiness_sha256=binding.readiness_sha256 AND expires_at>at_time AND revoked_at IS NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;

 SELECT * INTO policy FROM reality_internal.isolate_work_independent_source_policy_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND manifest_sha256=binding.manifest_sha256 AND readiness_sha256=binding.readiness_sha256
 AND revoked_at IS NULL AND probe_verified_unix<=extract(epoch FROM consent.approved_at)
 AND expires_unix>extract(epoch FROM at_time) FOR SHARE NOWAIT;
 IF NOT FOUND OR policy.verifier_key_id=transport.vault_key_id OR policy.probe_receipt_sha256=transport.receipt_sha256
 THEN RETURN NULL; END IF;
 policy_packet:=concat_ws(chr(10),'reality-work-independent-source-policy-v1',
  p_owner::text,binding.inventory_sha256,binding.deployment_id,binding.manifest_sha256,
  policy.source_ref,policy.verifier_key_id::text,policy.probe_receipt_sha256,
  policy.probe_verified_unix::text,policy.expires_unix::text);
 readiness:='sha256:'||encode(sha256(convert_to(policy_packet,'UTF8')),'hex');
 IF readiness IS DISTINCT FROM binding.readiness_sha256 THEN RETURN NULL; END IF;

 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1
 WHERE event_id=p_original AND owner_id=p_owner AND source_provider='reality-employee-work'
 AND published_at IS NOT NULL FOR SHARE NOWAIT;
 IF NOT FOUND OR (reality_internal.read_isolate_backlog_member_scope_v1(
  p_owner,link.inventory_sha256,link.deployment_id,link.approval_receipt_sha256,p_original,
  original.evidence_receipt_sha256,NULL)->>'status') IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE'
 THEN RETURN NULL; END IF;
 SELECT * INTO original_scope FROM reality_internal.read_external_observation_source_scope_v1(
  p_original,p_owner,original.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO target FROM reality_internal.external_business_observation_outbox_v1
 WHERE event_id=p_target AND owner_id=p_owner AND evidence_receipt_sha256=p_target_receipt
 AND source_provider='reality-qualification' AND source_ref='provider:reality-qualification:'||p_original::text
 AND known_at>=original.known_at AND known_at<=at_time FOR UPDATE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;

 SELECT u.receipt INTO prec FROM reality_internal.external_universe_inquiry_v1 u WHERE u.event_id=p_original;
 proposal:=prec#>'{decision,pre_shift_proposal}';
 IF jsonb_typeof(proposal) IS DISTINCT FROM 'object' OR proposal?'decision_receipt_sha256'
  OR coalesce(prec->>'decision_receipt_sha256','')!~'^sha256:[0-9a-f]{64}$'
 THEN RETURN NULL; END IF;
 verdict_plan:=reality_internal.read_current_pre_shift_qualification_v1(p_owner,p_original,
  proposal||jsonb_build_object('decision_receipt_sha256',prec->>'decision_receipt_sha256'),NULL);
 IF verdict_plan->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION'
  OR verdict_plan->>'qualification_target_claim' IS DISTINCT FROM target.observation
  OR verdict_plan->>'basis_sha256' IS DISTINCT FROM target.provider_revision_sha256
  OR verdict_plan->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  OR policy.source_ref IN (original.source_ref,target.source_ref,verdict_plan->>'source_ref')
 THEN RETURN NULL; END IF;
 BEGIN proposition:=target.observation::jsonb;
 EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF proposition->>'schema' IS DISTINCT FROM 'pre-shift-qualification-claim-v1'
  OR proposition->>'inquiry_event_id' IS DISTINCT FROM p_original::text
  OR proposition->>'basis_sha256' IS DISTINCT FROM target.provider_revision_sha256
  OR NOT EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1 u
   WHERE u.event_id=p_original AND u.pre_shift_decision_history->-1->>'qualification_target_claim'=target.observation
   AND u.pre_shift_decision_history->-1->>'status'='PRE_SHIFT_PENDING_VERIFICATION')
 THEN RETURN NULL; END IF;

 -- Deploy the independently controlled verifier with a distinct root key
 -- under this profile; never use the Work delivery key, URLs or token here.
 sec:=reality_internal.ppf_employee_delivery_secret_v1(policy.verifier_key_id);
 IF coalesce(sec->>'purpose','')<>'WORK_INDEPENDENT_VERIFIER_V1'
  OR coalesce(sec->>'seed','')!~'^[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 IF extensions.hmac(convert_to(policy_packet,'UTF8'),decode(sec->>'seed','hex'),'sha256')
   <>decode(policy.probe_signature_hex,'hex') THEN RETURN NULL; END IF;
 claim_hash:='sha256:'||encode(sha256(convert_to(to_json(target.observation)::text,'UTF8')),'hex');
 deadline:=least(consent.expires_at,binding.expires_at,transport.expires_at,original_scope.expires_at,
  to_timestamp(policy.expires_unix));
 IF deadline<=clock_timestamp() THEN RETURN NULL; END IF;
 grant_id:=substr(encode(sha256(convert_to(concat_ws(chr(10),'reality-work-verifier-grant-v1',
  p_owner::text,p_original::text,p_target::text,p_target_receipt,link.approval_receipt_sha256,readiness),'UTF8')),'hex'),1,32)::uuid;
 capability:=encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-verifier-capability-v1',
  p_owner::text,p_target::text,p_target_receipt,readiness),'UTF8'),decode(sec->>'seed','hex'),'sha256'),'hex');
 capability_hash:='sha256:'||encode(sha256(convert_to(capability,'UTF8')),'hex');

 SELECT * INTO prior FROM reality_internal.isolate_work_verifier_issued_scope_v1
 WHERE target_event_id=p_target FOR SHARE NOWAIT;
 IF NOT FOUND THEN
  IF EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1 WHERE target_observation_id=p_target)
  THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.external_outcome_source_allowance_v1(
   source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at)
  VALUES(grant_id,p_owner,p_target,p_target_receipt,claim_hash,provider,policy.source_ref,deadline);
  INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at)
  VALUES(capability_hash,grant_id,deadline);
  INSERT INTO reality_internal.isolate_work_verifier_issued_scope_v1 VALUES(
   p_target,p_owner,p_original,p_target_receipt,readiness,link.approval_receipt_sha256,grant_id);
 ELSE
  IF prior.owner_id IS DISTINCT FROM p_owner OR prior.original_event_id IS DISTINCT FROM p_original
    OR prior.target_receipt_sha256 IS DISTINCT FROM p_target_receipt OR prior.readiness_sha256 IS DISTINCT FROM readiness
    OR prior.batch_approval_receipt_sha256 IS DISTINCT FROM link.approval_receipt_sha256
    OR prior.source_grant_id IS DISTINCT FROM grant_id
  THEN RETURN NULL; END IF;
 END IF;
 IF (SELECT count(*) FROM reality_internal.external_outcome_source_allowance_v1
  WHERE owner_id=p_owner AND target_observation_id=p_target AND revoked_at IS NULL AND expires_at>clock_timestamp())<>1
 OR NOT EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1
  WHERE source_grant_id=grant_id AND owner_id=p_owner AND target_observation_id=p_target AND target_receipt_sha256=p_target_receipt
    AND target_claim_sha256=claim_hash AND source_system=provider AND source_ref=policy.source_ref
    AND expires_at=deadline AND revoked_at IS NULL AND revalidation_of_receipt_sha256 IS NULL FOR SHARE NOWAIT)
 OR NOT EXISTS(SELECT FROM reality_internal.isolate_external_outcome_verifier_v1 WHERE capability_sha256=capability_hash
  AND source_grant_id=grant_id AND expires_at=deadline AND revoked_at IS NULL FOR SHARE NOWAIT)
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','EXACT_WORK_VERIFIER_SCOPE_RECORDED',
  'owner_id',p_owner,'target_observation_id',p_target,'target_receipt_sha256',p_target_receipt,
  'source_grant_id',grant_id,'source_ref',policy.source_ref,'readiness_sha256',readiness,'expires_at',deadline,
  'read_only',true,'execution_authorized',false,'independently_qualified',false);
END $function$
$old_source$ THEN RAISE EXCEPTION 'FUNDED_WORK_OUTPUT_SOURCE_DRIFT'; END IF; END $drift$;
CREATE OR REPLACE FUNCTION reality_internal.issue_exact_work_verifier_scope_v1(p_owner uuid, p_original uuid, p_target uuid, p_target_receipt text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 at_time timestamptz:=clock_timestamp();
 original reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 target reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 link reality_internal.archived_work_event_approval_v1%ROWTYPE;
 consent reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 binding reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 policy reality_internal.isolate_work_independent_source_policy_v1%ROWTYPE;
 transport reality_internal.isolate_work_batch_transport_proof_v1%ROWTYPE;
 prior reality_internal.isolate_work_verifier_issued_scope_v1%ROWTYPE;
 original_scope record;
 prec jsonb; proposition jsonb; proposal jsonb; verdict_plan jsonb; sec jsonb;
 policy_packet text; readiness text; claim_hash text; capability text; capability_hash text; grant_id uuid; deadline timestamptz;
 provider constant text:='reality-independent-work-review';
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
  OR p_owner IS NULL OR p_original IS NULL OR p_target IS NULL OR p_original=p_target
  OR coalesce(p_target_receipt,'')!~'^sha256:[0-9a-f]{64}$'
 THEN RETURN NULL; END IF;

 SELECT * INTO link FROM reality_internal.archived_work_event_approval_v1
 WHERE event_id=p_original AND owner_id=p_owner FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
  'isolate-work-backlog-batch:'||p_owner::text,0));
 SELECT * INTO consent FROM reality_internal.isolate_work_backlog_batch_consent_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND approval_receipt_sha256=link.approval_receipt_sha256
 AND approved_at<=at_time AND expires_at>at_time AND revoked_at IS NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND manifest_sha256=consent.manifest_sha256 AND readiness_sha256=consent.readiness_sha256
 AND bound_at<=consent.approved_at AND expires_at>=consent.expires_at AND revoked_at IS NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT reality_internal.has_current_work_batch_transport_proof_v1(
  p_owner,link.inventory_sha256,link.deployment_id,binding.readiness_sha256) THEN RETURN NULL; END IF;
 SELECT * INTO transport FROM reality_internal.isolate_work_batch_transport_proof_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND readiness_sha256=binding.readiness_sha256 AND expires_at>at_time AND revoked_at IS NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;

 SELECT * INTO policy FROM reality_internal.isolate_work_independent_source_policy_v1
 WHERE owner_id=p_owner AND inventory_sha256=link.inventory_sha256 AND deployment_id=link.deployment_id
 AND manifest_sha256=binding.manifest_sha256
 AND revoked_at IS NULL AND probe_verified_unix<=extract(epoch FROM consent.approved_at)
 AND expires_unix>extract(epoch FROM at_time) FOR SHARE NOWAIT;
 IF NOT FOUND OR policy.verifier_key_id=transport.vault_key_id OR policy.probe_receipt_sha256=transport.receipt_sha256
 THEN RETURN NULL; END IF;
 policy_packet:=concat_ws(chr(10),'reality-work-independent-source-policy-v1',
  p_owner::text,binding.inventory_sha256,binding.deployment_id,binding.manifest_sha256,
  policy.source_ref,policy.verifier_key_id::text,policy.probe_receipt_sha256,
  policy.probe_verified_unix::text,policy.expires_unix::text);
 readiness:='sha256:'||encode(sha256(convert_to(policy_packet,'UTF8')),'hex');
 IF readiness IS DISTINCT FROM policy.readiness_sha256 OR readiness IS DISTINCT FROM
  reality_internal.read_funded_work_output_policy_v1(p_owner,link.inventory_sha256,link.deployment_id,link.approval_receipt_sha256)->>'receipt_sha256'
 THEN RETURN NULL; END IF;

 SELECT * INTO original FROM reality_internal.external_business_observation_outbox_v1
 WHERE event_id=p_original AND owner_id=p_owner AND source_provider='reality-employee-work'
 AND published_at IS NOT NULL FOR SHARE NOWAIT;
 IF NOT FOUND OR (reality_internal.read_isolate_backlog_member_scope_v1(
  p_owner,link.inventory_sha256,link.deployment_id,link.approval_receipt_sha256,p_original,
  original.evidence_receipt_sha256,NULL)->>'status') IS DISTINCT FROM 'CURRENT_BACKLOG_MEMBER_SCOPE'
 THEN RETURN NULL; END IF;
 SELECT * INTO original_scope FROM reality_internal.read_external_observation_source_scope_v1(
  p_original,p_owner,original.evidence_receipt_sha256);
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO target FROM reality_internal.external_business_observation_outbox_v1
 WHERE event_id=p_target AND owner_id=p_owner AND evidence_receipt_sha256=p_target_receipt
 AND source_provider='reality-qualification' AND source_ref='provider:reality-qualification:'||p_original::text
 AND known_at>=original.known_at AND known_at<=at_time FOR UPDATE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;

 SELECT u.receipt INTO prec FROM reality_internal.external_universe_inquiry_v1 u WHERE u.event_id=p_original;
 proposal:=prec#>'{decision,pre_shift_proposal}';
 IF jsonb_typeof(proposal) IS DISTINCT FROM 'object' OR proposal?'decision_receipt_sha256'
  OR coalesce(prec->>'decision_receipt_sha256','')!~'^sha256:[0-9a-f]{64}$'
 THEN RETURN NULL; END IF;
 verdict_plan:=reality_internal.read_current_pre_shift_qualification_v1(p_owner,p_original,
  proposal||jsonb_build_object('decision_receipt_sha256',prec->>'decision_receipt_sha256'),NULL);
 IF verdict_plan->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION'
  OR verdict_plan->>'qualification_target_claim' IS DISTINCT FROM target.observation
  OR verdict_plan->>'basis_sha256' IS DISTINCT FROM target.provider_revision_sha256
  OR verdict_plan->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  OR policy.source_ref IN (original.source_ref,target.source_ref,verdict_plan->>'source_ref')
 THEN RETURN NULL; END IF;
 BEGIN proposition:=target.observation::jsonb;
 EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF proposition->>'schema' IS DISTINCT FROM 'pre-shift-qualification-claim-v1'
  OR proposition->>'inquiry_event_id' IS DISTINCT FROM p_original::text
  OR proposition->>'basis_sha256' IS DISTINCT FROM target.provider_revision_sha256
  OR NOT EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1 u
   WHERE u.event_id=p_original AND u.pre_shift_decision_history->-1->>'qualification_target_claim'=target.observation
   AND u.pre_shift_decision_history->-1->>'status'='PRE_SHIFT_PENDING_VERIFICATION')
 THEN RETURN NULL; END IF;

 -- Deploy the independently controlled verifier with a distinct root key
 -- under this profile; never use the Work delivery key, URLs or token here.
 sec:=reality_internal.ppf_employee_delivery_secret_v1(policy.verifier_key_id);
 IF coalesce(sec->>'purpose','')<>'WORK_INDEPENDENT_VERIFIER_V1'
  OR coalesce(sec->>'seed','')!~'^[a-f0-9]{64}$'
 THEN RETURN NULL; END IF;
 IF extensions.hmac(convert_to(policy_packet,'UTF8'),decode(sec->>'seed','hex'),'sha256')
   <>decode(policy.probe_signature_hex,'hex') THEN RETURN NULL; END IF;
 claim_hash:='sha256:'||encode(sha256(convert_to(to_json(target.observation)::text,'UTF8')),'hex');
 deadline:=least(consent.expires_at,binding.expires_at,transport.expires_at,original_scope.expires_at,
  to_timestamp(policy.expires_unix));
 IF deadline<=clock_timestamp() THEN RETURN NULL; END IF;
 grant_id:=substr(encode(sha256(convert_to(concat_ws(chr(10),'reality-work-verifier-grant-v1',
  p_owner::text,p_original::text,p_target::text,p_target_receipt,link.approval_receipt_sha256,readiness),'UTF8')),'hex'),1,32)::uuid;
 capability:=encode(extensions.hmac(convert_to(concat_ws(chr(10),'reality-work-verifier-capability-v1',
  p_owner::text,p_target::text,p_target_receipt,readiness),'UTF8'),decode(sec->>'seed','hex'),'sha256'),'hex');
 capability_hash:='sha256:'||encode(sha256(convert_to(capability,'UTF8')),'hex');

 SELECT * INTO prior FROM reality_internal.isolate_work_verifier_issued_scope_v1
 WHERE target_event_id=p_target FOR SHARE NOWAIT;
 IF NOT FOUND THEN
  IF EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1 WHERE target_observation_id=p_target)
  THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.external_outcome_source_allowance_v1(
   source_grant_id,owner_id,target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at)
  VALUES(grant_id,p_owner,p_target,p_target_receipt,claim_hash,provider,policy.source_ref,deadline);
  INSERT INTO reality_internal.isolate_external_outcome_verifier_v1(capability_sha256,source_grant_id,expires_at)
  VALUES(capability_hash,grant_id,deadline);
  INSERT INTO reality_internal.isolate_work_verifier_issued_scope_v1 VALUES(
   p_target,p_owner,p_original,p_target_receipt,readiness,link.approval_receipt_sha256,grant_id);
 ELSE
  IF prior.owner_id IS DISTINCT FROM p_owner OR prior.original_event_id IS DISTINCT FROM p_original
    OR prior.target_receipt_sha256 IS DISTINCT FROM p_target_receipt OR prior.readiness_sha256 IS DISTINCT FROM readiness
    OR prior.batch_approval_receipt_sha256 IS DISTINCT FROM link.approval_receipt_sha256
    OR prior.source_grant_id IS DISTINCT FROM grant_id
  THEN RETURN NULL; END IF;
 END IF;
 IF (SELECT count(*) FROM reality_internal.external_outcome_source_allowance_v1
  WHERE owner_id=p_owner AND target_observation_id=p_target AND revoked_at IS NULL AND expires_at>clock_timestamp())<>1
 OR NOT EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1
  WHERE source_grant_id=grant_id AND owner_id=p_owner AND target_observation_id=p_target AND target_receipt_sha256=p_target_receipt
    AND target_claim_sha256=claim_hash AND source_system=provider AND source_ref=policy.source_ref
    AND expires_at=deadline AND revoked_at IS NULL AND revalidation_of_receipt_sha256 IS NULL FOR SHARE NOWAIT)
 OR NOT EXISTS(SELECT FROM reality_internal.isolate_external_outcome_verifier_v1 WHERE capability_sha256=capability_hash
  AND source_grant_id=grant_id AND expires_at=deadline AND revoked_at IS NULL FOR SHARE NOWAIT)
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('status','EXACT_WORK_VERIFIER_SCOPE_RECORDED',
  'owner_id',p_owner,'target_observation_id',p_target,'target_receipt_sha256',p_target_receipt,
  'source_grant_id',grant_id,'source_ref',policy.source_ref,'readiness_sha256',readiness,'expires_at',deadline,
  'read_only',true,'execution_authorized',false,'independently_qualified',false);
END $function$;

DO $drift$ BEGIN IF pg_get_functiondef('reality_internal.is_current_issued_work_verifier_policy_v1(uuid,uuid,uuid)'::regprocedure) IS DISTINCT FROM $old_source$CREATE OR REPLACE FUNCTION reality_internal.is_current_issued_work_verifier_policy_v1(p_owner uuid, p_target uuid, p_grant uuid)
 RETURNS boolean
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT EXISTS(SELECT
  FROM reality_internal.isolate_work_verifier_issued_scope_v1 i
  JOIN reality_internal.archived_work_event_approval_v1 l ON l.event_id=i.original_event_id AND l.owner_id=i.owner_id
   AND l.approval_receipt_sha256=i.batch_approval_receipt_sha256
  JOIN reality_internal.isolate_work_independent_source_policy_v1 p ON (p.owner_id,p.inventory_sha256,p.deployment_id)=
   (l.owner_id,l.inventory_sha256,l.deployment_id)
  JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=
   (l.owner_id,l.inventory_sha256,l.deployment_id,l.approval_receipt_sha256)
  JOIN reality_internal.isolate_work_backlog_batch_binding_v1 b ON (b.owner_id,b.inventory_sha256,b.deployment_id)=
   (l.owner_id,l.inventory_sha256,l.deployment_id)
  JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=i.source_grant_id
    AND a.owner_id=i.owner_id AND a.target_observation_id=i.target_event_id AND a.target_receipt_sha256=i.target_receipt_sha256
  WHERE (i.owner_id,i.target_event_id,i.source_grant_id)=(p_owner,p_target,p_grant)
   AND i.readiness_sha256=p.readiness_sha256 AND p.readiness_sha256=c.readiness_sha256 AND c.readiness_sha256=b.readiness_sha256
   AND p.manifest_sha256=c.manifest_sha256 AND c.manifest_sha256=b.manifest_sha256
   AND p.revoked_at IS NULL AND p.expires_unix>extract(epoch FROM clock_timestamp())
   AND i.readiness_sha256='sha256:'||encode(sha256(convert_to(concat_ws(chr(10),'reality-work-independent-source-policy-v1',
    p.owner_id::text,p.inventory_sha256,p.deployment_id,p.manifest_sha256,p.source_ref,p.verifier_key_id::text,
    p.probe_receipt_sha256,p.probe_verified_unix::text,p.expires_unix::text),'UTF8')),'hex')
   AND c.approved_at<=clock_timestamp() AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
   AND b.revoked_at IS NULL AND b.expires_at>=c.expires_at
   AND a.source_system='reality-independent-work-review' AND a.source_ref=p.source_ref AND a.revoked_at IS NULL
   AND a.expires_at>clock_timestamp() AND a.revalidation_of_receipt_sha256 IS NULL
   FOR SHARE OF i,l,p,c,b,a NOWAIT);
$function$
$old_source$ THEN RAISE EXCEPTION 'FUNDED_WORK_OUTPUT_SOURCE_DRIFT'; END IF; END $drift$;
CREATE OR REPLACE FUNCTION reality_internal.is_current_issued_work_verifier_policy_v1(p_owner uuid, p_target uuid, p_grant uuid)
 RETURNS boolean
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 SELECT EXISTS(SELECT
  FROM reality_internal.isolate_work_verifier_issued_scope_v1 i
  JOIN reality_internal.archived_work_event_approval_v1 l ON l.event_id=i.original_event_id AND l.owner_id=i.owner_id
   AND l.approval_receipt_sha256=i.batch_approval_receipt_sha256
  JOIN reality_internal.isolate_work_independent_source_policy_v1 p ON (p.owner_id,p.inventory_sha256,p.deployment_id)=
   (l.owner_id,l.inventory_sha256,l.deployment_id)
  JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=
   (l.owner_id,l.inventory_sha256,l.deployment_id,l.approval_receipt_sha256)
  JOIN reality_internal.isolate_work_backlog_batch_binding_v1 b ON (b.owner_id,b.inventory_sha256,b.deployment_id)=
   (l.owner_id,l.inventory_sha256,l.deployment_id)
  JOIN reality_internal.external_outcome_source_allowance_v1 a ON a.source_grant_id=i.source_grant_id
    AND a.owner_id=i.owner_id AND a.target_observation_id=i.target_event_id AND a.target_receipt_sha256=i.target_receipt_sha256
  WHERE (i.owner_id,i.target_event_id,i.source_grant_id)=(p_owner,p_target,p_grant)
   AND i.readiness_sha256=p.readiness_sha256 AND c.readiness_sha256=b.readiness_sha256
   AND i.readiness_sha256=reality_internal.read_funded_work_output_policy_v1(l.owner_id,l.inventory_sha256,l.deployment_id,l.approval_receipt_sha256)->>'receipt_sha256'
   AND p.manifest_sha256=c.manifest_sha256 AND c.manifest_sha256=b.manifest_sha256
   AND p.revoked_at IS NULL AND p.expires_unix>extract(epoch FROM clock_timestamp())
   AND i.readiness_sha256='sha256:'||encode(sha256(convert_to(concat_ws(chr(10),'reality-work-independent-source-policy-v1',
    p.owner_id::text,p.inventory_sha256,p.deployment_id,p.manifest_sha256,p.source_ref,p.verifier_key_id::text,
    p.probe_receipt_sha256,p.probe_verified_unix::text,p.expires_unix::text),'UTF8')),'hex')
   AND c.approved_at<=clock_timestamp() AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
   AND b.revoked_at IS NULL AND b.expires_at>=c.expires_at
   AND a.source_system='reality-independent-work-review' AND a.source_ref=p.source_ref AND a.revoked_at IS NULL
   AND a.expires_at>clock_timestamp() AND a.revalidation_of_receipt_sha256 IS NULL
   FOR SHARE OF i,l,p,c,b,a NOWAIT);
$function$;
CREATE FUNCTION public.reality_request_exact_work_verifier_scope_v1(
 p_owner uuid,p_original uuid,p_target uuid,p_target_receipt text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $issue$
DECLARE v jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN NULL; END IF;
 v:=reality_internal.issue_exact_work_verifier_scope_v1(p_owner,p_original,p_target,p_target_receipt);
 IF v->>'status' IS DISTINCT FROM 'EXACT_WORK_VERIFIER_SCOPE_RECORDED'
 OR (v->>'owner_id',v->>'target_observation_id',v->>'target_receipt_sha256')
   IS DISTINCT FROM (p_owner::text,p_target::text,p_target_receipt)
 OR (v->'read_only',v->'execution_authorized',v->'independently_qualified')
   IS DISTINCT FROM ('true'::jsonb,'false'::jsonb,'false'::jsonb)
 OR coalesce(v->>'source_grant_id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 THEN RETURN NULL; END IF;
 IF reality_internal.is_current_issued_work_verifier_policy_v1(p_owner,p_target,(v->>'source_grant_id')::uuid)
 IS DISTINCT FROM true THEN RETURN NULL; END IF;
 RETURN v;
END $issue$;
REVOKE ALL ON FUNCTION public.reality_request_exact_work_verifier_scope_v1(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_request_exact_work_verifier_scope_v1(uuid,uuid,uuid,text) TO service_role;

-- Same service-only runtime port as the existing funded discovery adapter.
CREATE FUNCTION public.reality_read_current_funded_work_output_policy_v1(p_owner uuid,p_inventory text,p_deployment text,p_approval text)
RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' AS $read$
 SELECT reality_internal.read_funded_work_output_policy_v1(p_owner,p_inventory,p_deployment,p_approval)
$read$;
REVOKE ALL ON FUNCTION public.reality_read_current_funded_work_output_policy_v1(uuid,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_current_funded_work_output_policy_v1(uuid,text,text,text) TO service_role;
DO $drift$ BEGIN IF pg_get_functiondef('public.reality_isolate_work_batch_funded_consent_v1(uuid,text,text,text,integer,text,text)'::regprocedure) IS DISTINCT FROM $old_source$CREATE OR REPLACE FUNCTION public.reality_isolate_work_batch_funded_consent_v1(p_owner uuid, p_deployment text, p_session text, p_action text, p_cap_cents integer, p_fingerprint text, p_capability_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v jsonb; a jsonb; recovery jsonb; fp text; t timestamptz:=clock_timestamp(); deadline timestamptz; lease uuid;
 c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 old reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 b reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR coalesce(p_action,'') NOT IN ('prepare','approve') OR p_cap_cents IS NULL OR p_cap_cents NOT BETWEEN 1 AND 10000
 OR coalesce(p_capability_sha256,'')!~'^sha256:[a-f0-9]{64}$' OR (p_action='prepare' AND p_fingerprint IS NOT NULL)
 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 v:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'read',NULL);
 IF v->>'status'='BACKLOG_READ_ONLY_CONSENT_RECORDED' AND p_action='approve' THEN
  SELECT w0.* INTO old FROM reality_internal.isolate_work_batch_funded_v1 w0
  JOIN reality_internal.isolate_ppf_openai_trial_v1 l ON l.trial_id=w0.trial_id
  WHERE w0.owner_id=p_owner AND w0.deployment_id=p_deployment AND w0.approval_sha256=v->>'receipt'
   AND w0.review_sha256=p_fingerprint AND w0.cap_cents=p_cap_cents AND w0.capability_sha256=p_capability_sha256
   AND l.expires_at>t AND l.revoked_at IS NULL FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT expires_at INTO deadline FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE trial_id=old.trial_id;
  RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',old.cap_cents,'trial_id',old.trial_id,
   'approval_receipt_sha256',old.approval_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
 END IF;
 IF v->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_REVIEW_READY' THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND deployment_id=p_deployment AND inventory_sha256=v->>'inventory_sha256'
 AND revoked_at IS NULL AND bound_at<=t AND expires_at>t FOR SHARE NOWAIT;
 IF NOT FOUND OR v->'finding_count' IS DISTINCT FROM '128'::jsonb THEN RETURN NULL; END IF;
 recovery:=reality_internal.read_exact_signed_work_recovery_review_v1(p_owner,b.inventory_sha256,b.manifest_sha256);
 IF recovery IS NULL OR (recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' AND p_cap_cents<>100) THEN RETURN NULL; END IF;
 deadline:=least((v->>'binding_expires_at')::timestamptz,b.bound_at+interval '30 minutes');
 IF deadline IS NULL OR deadline<=t THEN RETURN NULL; END IF;
 fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('work-batch-funded-review-v1',
   p_owner,p_deployment,p_session,v->>'scope_fingerprint',b.inventory_sha256,b.manifest_sha256,v->'finding_count',
   extract(epoch FROM deadline),p_cap_cents,p_capability_sha256,'gpt-5.4-2026-03-05',
   'up-to-30-minutes','exact-work-universe-only','no-job-or-execution-authority')::text,'UTF8')),'hex');
 IF recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' THEN
  fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('signed-exact-work-recovery-review-v1',fp,
    recovery->>'identity_receipt_sha256',recovery->>'original_approval_sha256')::text,'UTF8')),'hex');
 END IF;
 IF p_action='prepare' THEN RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_REVIEW_READY',
  'cap_cents',p_cap_cents,'cap_usd',p_cap_cents::numeric/100,'currency','USD','approval_fingerprint',fp,'expires_at',deadline,
  'finding_count',128,'manifest_sha256',b.manifest_sha256,'inventory_sha256',b.inventory_sha256,'recovery',CASE WHEN recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' THEN recovery-'original_approval_sha256'-'identity_receipt_sha256' ELSE NULL END,'model_spend_authorized',false,'execution_authorized',false); END IF;
 IF p_fingerprint IS DISTINCT FROM fp THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('reality:existing-isolate-ppf-shared-budget-v1',0));
 BEGIN
  a:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'approve',v->>'scope_fingerprint');
  IF a->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_CONSENT_RECORDED' THEN RETURN NULL; END IF;
  SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=p_owner
   AND deployment_id=p_deployment AND approval_receipt_sha256=a->>'receipt' AND revoked_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE SQLSTATE 'P7001'; END IF;
  IF deadline>c.expires_at OR deadline<=t THEN RAISE SQLSTATE 'P7001'; END IF;
  lease:=gen_random_uuid();
  -- Write the exact owner-approved Work binding first so the trial guard can
  -- check it. Both records and their foreign key still commit atomically.
  SET CONSTRAINTS reality_internal.isolate_work_batch_funded_v1_trial_id_fkey DEFERRED;
  INSERT INTO reality_internal.isolate_work_batch_funded_v1 VALUES(p_owner,c.inventory_sha256,p_deployment,
   c.approval_receipt_sha256,fp,p_capability_sha256,lease,p_cap_cents,0);
  INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at)
  VALUES(lease,p_owner,p_deployment,p_capability_sha256,t,deadline);
  SET CONSTRAINTS reality_internal.isolate_work_batch_funded_v1_trial_id_fkey IMMEDIATE;
 EXCEPTION WHEN exclusion_violation OR unique_violation OR SQLSTATE 'P7001' THEN RETURN NULL;
 END;
 RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',p_cap_cents,'trial_id',lease,
  'approval_receipt_sha256',c.approval_receipt_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
END $function$
$old_source$ THEN RAISE EXCEPTION 'FUNDED_WORK_OUTPUT_SOURCE_DRIFT'; END IF; END $drift$;
CREATE OR REPLACE FUNCTION public.reality_isolate_work_batch_funded_consent_v1(p_owner uuid, p_deployment text, p_session text, p_action text, p_cap_cents integer, p_fingerprint text, p_capability_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v jsonb; a jsonb; recovery jsonb; output_policy jsonb; fp text; t timestamptz:=clock_timestamp(); deadline timestamptz; lease uuid;
 c reality_internal.isolate_work_backlog_batch_consent_v1%ROWTYPE;
 old reality_internal.isolate_work_batch_funded_v1%ROWTYPE;
 b reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR p_owner IS NULL
 OR coalesce(p_action,'') NOT IN ('prepare','approve') OR p_cap_cents IS NULL OR p_cap_cents NOT BETWEEN 1 AND 10000
 OR coalesce(p_capability_sha256,'')!~'^sha256:[a-f0-9]{64}$' OR (p_action='prepare' AND p_fingerprint IS NOT NULL)
 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 v:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'read',NULL);
 IF v->>'status'='BACKLOG_READ_ONLY_CONSENT_RECORDED' AND p_action='approve' THEN
  SELECT w0.* INTO old FROM reality_internal.isolate_work_batch_funded_v1 w0
  JOIN reality_internal.isolate_ppf_openai_trial_v1 l ON l.trial_id=w0.trial_id
  WHERE w0.owner_id=p_owner AND w0.deployment_id=p_deployment AND w0.approval_sha256=v->>'receipt'
   AND w0.review_sha256=p_fingerprint AND w0.cap_cents=p_cap_cents AND w0.capability_sha256=p_capability_sha256
   AND l.expires_at>t AND l.revoked_at IS NULL FOR SHARE NOWAIT;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT expires_at INTO deadline FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE trial_id=old.trial_id;
  RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',old.cap_cents,'trial_id',old.trial_id,
   'approval_receipt_sha256',old.approval_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
 END IF;
 IF v->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_REVIEW_READY' THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE owner_id=p_owner AND deployment_id=p_deployment AND inventory_sha256=v->>'inventory_sha256'
 AND revoked_at IS NULL AND bound_at<=t AND expires_at>t FOR SHARE NOWAIT;
 IF NOT FOUND OR v->'finding_count' IS DISTINCT FROM '128'::jsonb THEN RETURN NULL; END IF;
 recovery:=reality_internal.read_exact_signed_work_recovery_review_v1(p_owner,b.inventory_sha256,b.manifest_sha256);
 IF recovery IS NULL OR (recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' AND p_cap_cents<>100) THEN RETURN NULL; END IF;
 output_policy:=reality_internal.read_funded_work_output_policy_candidate_v1(
  p_owner,b.inventory_sha256,p_deployment,b.manifest_sha256,b.readiness_sha256,t);
 deadline:=least((v->>'binding_expires_at')::timestamptz,b.bound_at+interval '30 minutes');
 IF deadline IS NULL OR deadline<=t THEN RETURN NULL; END IF;
 fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('work-batch-funded-review-v1',
   p_owner,p_deployment,p_session,v->>'scope_fingerprint',b.inventory_sha256,b.manifest_sha256,v->'finding_count',
   extract(epoch FROM deadline),p_cap_cents,p_capability_sha256,'gpt-5.4-2026-03-05',
   'up-to-30-minutes','exact-work-universe-only','no-job-or-execution-authority')::text,'UTF8')),'hex');
 IF recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' THEN
  fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('signed-exact-work-recovery-review-v1',fp,
    recovery->>'identity_receipt_sha256',recovery->>'original_approval_sha256')::text,'UTF8')),'hex');
 END IF;
 IF output_policy IS NOT NULL THEN
  deadline:=least(deadline,(output_policy->>'expires_at')::timestamptz);
  IF deadline<=t THEN RETURN NULL; END IF;
  fp:='sha256:'||encode(sha256(convert_to(jsonb_build_array('funded-work-independent-output-policy-v1',
   fp,output_policy->>'receipt_sha256',output_policy->>'source_ref',extract(epoch FROM deadline))::text,'UTF8')),'hex');
 END IF;
 IF p_action='prepare' THEN RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_REVIEW_READY',
  'cap_cents',p_cap_cents,'cap_usd',p_cap_cents::numeric/100,'currency','USD','approval_fingerprint',fp,'expires_at',deadline,
  'finding_count',128,'work_output_policy_in_review',output_policy IS NOT NULL,'manifest_sha256',b.manifest_sha256,'inventory_sha256',b.inventory_sha256,'recovery',CASE WHEN recovery->>'status'='EXACT_SIGNED_RECOVERY_REVIEW' THEN recovery-'original_approval_sha256'-'identity_receipt_sha256' ELSE NULL END,'model_spend_authorized',false,'execution_authorized',false); END IF;
 IF p_fingerprint IS DISTINCT FROM fp THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('reality:existing-isolate-ppf-shared-budget-v1',0));
 BEGIN
  a:=public.reality_isolate_work_backlog_batch_consent_v1(p_owner,p_deployment,p_session,'approve',v->>'scope_fingerprint');
  IF a->>'status' IS DISTINCT FROM 'BACKLOG_READ_ONLY_CONSENT_RECORDED' THEN RETURN NULL; END IF;
  SELECT * INTO c FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=p_owner
   AND deployment_id=p_deployment AND approval_receipt_sha256=a->>'receipt' AND revoked_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE SQLSTATE 'P7001'; END IF;
  IF deadline>c.expires_at OR deadline<=t THEN RAISE SQLSTATE 'P7001'; END IF;
  lease:=gen_random_uuid();
  -- Write the exact owner-approved Work binding first so the trial guard can
  -- check it. Both records and their foreign key still commit atomically.
  SET CONSTRAINTS reality_internal.isolate_work_batch_funded_v1_trial_id_fkey DEFERRED;
  INSERT INTO reality_internal.isolate_work_batch_funded_v1 VALUES(p_owner,c.inventory_sha256,p_deployment,
   c.approval_receipt_sha256,fp,p_capability_sha256,lease,p_cap_cents,0);
  INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at)
  VALUES(lease,p_owner,p_deployment,p_capability_sha256,t,deadline);
  IF output_policy IS NOT NULL THEN
   IF reality_internal.read_funded_work_output_policy_candidate_v1(
    p_owner,c.inventory_sha256,p_deployment,c.manifest_sha256,c.readiness_sha256,c.approved_at)
    IS DISTINCT FROM output_policy THEN RAISE SQLSTATE 'P7001'; END IF;
   INSERT INTO reality_internal.isolate_work_approved_output_policy_v1
    (owner_id,inventory_sha256,deployment_id,approval_receipt_sha256,manifest_sha256,review_sha256,policy_sha256,policy_source_ref)
    VALUES(p_owner,c.inventory_sha256,p_deployment,c.approval_receipt_sha256,c.manifest_sha256,fp,
     output_policy->>'receipt_sha256',output_policy->>'source_ref');
  END IF;
  SET CONSTRAINTS reality_internal.isolate_work_batch_funded_v1_trial_id_fkey IMMEDIATE;
 EXCEPTION WHEN exclusion_violation OR unique_violation OR SQLSTATE 'P7001' THEN RETURN NULL;
 END;
 RETURN jsonb_build_object('status','WORK_BATCH_FUNDED_CONSENT_RECORDED','cap_cents',p_cap_cents,'trial_id',lease,
  'approval_receipt_sha256',c.approval_receipt_sha256,'expires_at',deadline,'model_spend_authorized',true,'execution_authorized',false);
END $function$;
COMMIT;
