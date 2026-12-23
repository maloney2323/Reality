\set ON_ERROR_STOP on
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_backlog_batch_binding_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 manifest_sha256 text,readiness_sha256 text,bound_at timestamptz,expires_at timestamptz,revoked_at timestamptz,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id));
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1 (LIKE reality_internal.isolate_work_backlog_batch_binding_v1);
ALTER TABLE reality_internal.isolate_work_backlog_batch_consent_v1 ADD COLUMN approval_receipt_sha256 text, ADD COLUMN approved_at timestamptz;
CREATE TABLE reality_internal.isolate_work_batch_transport_proof_v1 (LIKE reality_internal.isolate_work_backlog_batch_binding_v1);
ALTER TABLE reality_internal.isolate_work_batch_transport_proof_v1 ADD COLUMN vault_key_id uuid, ADD COLUMN receipt_sha256 text;
CREATE TABLE reality_internal.isolate_work_historical_receipt_capability_v1 (LIKE reality_internal.isolate_work_batch_transport_proof_v1);
ALTER TABLE reality_internal.isolate_work_historical_receipt_capability_v1 ADD COLUMN capability_receipt_sha256 text;
CREATE TABLE reality_internal.isolate_work_independent_source_policy_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 manifest_sha256 text,readiness_sha256 text,source_ref text,verifier_key_id uuid,probe_receipt_sha256 text,
 probe_verified_unix bigint,expires_unix bigint,probe_signature_hex text,revoked_at timestamptz);
CREATE TABLE reality_internal.archived_work_event_approval_v1(event_id uuid,owner_id uuid,inventory_sha256 text,
 deployment_id text,approval_receipt_sha256 text);
CREATE TABLE reality_internal.isolate_work_batch_funded_call_v1 (trial_id uuid,event_id uuid,claim_id uuid,
 snapshot_sha256 text,recorded_response jsonb);
CREATE TABLE reality_internal.external_business_observation_outbox_v1(event_id uuid PRIMARY KEY,owner_id uuid,
 evidence_receipt_sha256 text,source_provider text,source_ref text,observation text,provider_revision_sha256 text,
 known_at timestamptz,effective_at timestamptz,published_at timestamptz);
CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid PRIMARY KEY,source_scope_id uuid,source_scope_revision text,
 grant_activated_at timestamptz,claim_id uuid,claim_until timestamptz,snapshot_sha256 text,exact_evidence_checkpoint jsonb,
 selected_read_sha256 text,fresh_read_id uuid,fresh_read_observation jsonb,receipt jsonb,pre_shift_decision_history jsonb);
CREATE TABLE reality_internal.external_universe_verified_readback_v1(target_event_id uuid,recorded_at timestamptz,
 external_observation jsonb,verifier_readback jsonb);
CREATE TABLE reality_internal.external_outcome_source_allowance_v1(source_grant_id uuid PRIMARY KEY,owner_id uuid,
 target_observation_id uuid,target_receipt_sha256 text,target_claim_sha256 text,source_system text,source_ref text,expires_at timestamptz,
 revoked_at timestamptz,revalidation_of_receipt_sha256 text);
CREATE TABLE reality_internal.isolate_external_outcome_verifier_v1(capability_sha256 text,source_grant_id uuid,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_verifier_issued_scope_v1(target_event_id uuid,owner_id uuid,original_event_id uuid,
 target_receipt_sha256 text,readiness_sha256 text,batch_approval_receipt_sha256 text,source_grant_id uuid);
CREATE TABLE reality_internal.external_outcome_verdict_correction_v1(target_event_id uuid);
CREATE TABLE reality_internal.governed_original_independent_final_receipts_v1(owner_id uuid,source_ref text,outcome text,production_changed boolean);
CREATE TABLE reality_internal.employee_discovery_observations_v1(owner_id uuid,source_identity text,source_ref text,
 disposition text,evidence_sha256 text,qualified_job_created boolean DEFAULT false,shift_authorized boolean DEFAULT false,
 installation_authorized boolean DEFAULT false,production_changed boolean DEFAULT false);

-- Stub only the independently qualified intake, storage, and key-access
-- boundaries. The SQL migration's record, proposal validator, and policy
-- gate below run their actual bodies against synthetic data.
CREATE TABLE pg_temp.fixture_context(owner_id uuid,event_id uuid,inventory text,deployment text,approval text,
 capability text,trial uuid,evidence text,scope_id uuid,scope_revision text,activated timestamptz,expires timestamptz,
 donor_key uuid,donor_receipt text);
CREATE TABLE pg_temp.fixture_keys(id uuid,secret jsonb);
CREATE TABLE pg_temp.fixture_archived (LIKE reality_internal.employee_discovery_observations_v1);
CREATE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(uuid) RETURNS jsonb LANGUAGE sql AS
 'SELECT secret FROM pg_temp.fixture_keys WHERE id=$1';
CREATE FUNCTION reality_internal.read_current_work_composite_readiness_v1(uuid,text,text,text) RETURNS timestamptz LANGUAGE sql AS
 'SELECT expires_at FROM reality_internal.isolate_work_backlog_batch_binding_v1 WHERE
 (owner_id,inventory_sha256,deployment_id,readiness_sha256)=($1,$2,$3,$4) AND revoked_at IS NULL AND expires_at>clock_timestamp()';
CREATE FUNCTION reality_internal.read_exact_work_archive_donor_capability_v1(uuid,text,text,text) RETURNS jsonb LANGUAGE sql AS
 'SELECT jsonb_build_object(''status'',''SIGNED_ARCHIVE_CAPABILITY_CURRENT'',''source_key_id'',f.donor_key,
 ''capability_receipt_sha256'',f.donor_receipt) FROM pg_temp.fixture_context f JOIN reality_internal.isolate_work_backlog_batch_binding_v1 b
 ON(b.owner_id,b.inventory_sha256,b.deployment_id)=(f.owner_id,f.inventory,f.deployment)
 WHERE (f.owner_id,f.inventory,f.deployment,b.manifest_sha256)=($1,$2,$3,$4)';
CREATE FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
 RETURNS TABLE(scope_id uuid,scope_revision text,grant_activated_at timestamptz,expires_at timestamptz) LANGUAGE sql AS
 'SELECT scope_id,scope_revision,activated,expires FROM pg_temp.fixture_context WHERE (event_id,owner_id,evidence)=($1,$2,$3) AND expires>clock_timestamp()';
CREATE FUNCTION reality_internal.read_isolate_backlog_member_scope_v1(uuid,text,text,text,uuid,text,uuid)
 RETURNS jsonb LANGUAGE sql AS $member$
 SELECT jsonb_build_object('status','CURRENT_BACKLOG_MEMBER_SCOPE','member_sha256',
 'sha256:'||encode(sha256(convert_to('original-fixture','UTF8')),'hex'))
 FROM pg_temp.fixture_context f WHERE (f.owner_id,f.inventory,f.deployment,f.approval,f.event_id,f.evidence)=($1,$2,$3,$4,$5,$6)
 AND $7 IS NULL AND f.expires>clock_timestamp()
 $member$;
CREATE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamptz) RETURNS text LANGUAGE sql AS
 'SELECT observation FROM reality_internal.external_business_observation_outbox_v1 WHERE (event_id,owner_id,source_ref,provider_revision_sha256,known_at)=($1,$2,$3,$4,$5)';
CREATE FUNCTION reality_internal.ppf_employee_material_revision_v1(reality_internal.employee_discovery_observations_v1) RETURNS text LANGUAGE sql AS
 'SELECT ($1).evidence_sha256';
CREATE FUNCTION reality_internal.read_work_archive_observations_v1(uuid,text,text,text)
 RETURNS SETOF reality_internal.employee_discovery_observations_v1 LANGUAGE sql AS $archive$
 SELECT d.* FROM pg_temp.fixture_archived d JOIN pg_temp.fixture_context f USING(owner_id)
 WHERE (f.owner_id,f.inventory,f.deployment,f.approval)=($1,$2,$3,$4) AND f.expires>clock_timestamp()
 $archive$;
CREATE FUNCTION public.reality_read_current_funded_work_wake_v1(uuid,text,text,text,text,text) RETURNS jsonb LANGUAGE sql AS $wake$
 SELECT jsonb_build_object('status','CURRENT_FUNDED_WORK_WAKE','trial_id',f.trial)
 FROM pg_temp.fixture_context f JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c ON
 (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)=(f.owner_id,f.inventory,f.deployment,f.approval)
 WHERE (f.owner_id,f.inventory,f.deployment,f.approval,f.capability)=($1,$2,$3,$4,$5)
 AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
 $wake$;

-- Model the existing native consent receipt and funded meter storage only.
-- The candidate's real funded consent function performs the fingerprint,
-- atomic pin, and funded receipt insert in this disposable database.
CREATE TABLE reality_internal.isolate_ppf_openai_trial_v1(trial_id uuid PRIMARY KEY,owner_id uuid,deployment_id text,
 capability_sha256 text,approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_batch_funded_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 approval_sha256 text,review_sha256 text,capability_sha256 text,trial_id uuid,cap_cents int,reserved_cost int,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id),
 CONSTRAINT isolate_work_batch_funded_v1_trial_id_fkey FOREIGN KEY(trial_id)
  REFERENCES reality_internal.isolate_ppf_openai_trial_v1(trial_id) DEFERRABLE);
CREATE FUNCTION reality_internal.read_exact_signed_work_recovery_review_v1(uuid,text,text)
 RETURNS jsonb LANGUAGE sql AS 'SELECT ''{"status":"NO_SIGNED_RECOVERY_PROPOSED"}''::jsonb';
CREATE FUNCTION public.reality_isolate_work_backlog_batch_consent_v1(
 o uuid,d text,s text,action text,fingerprint text) RETURNS jsonb LANGUAGE plpgsql AS $consent$
DECLARE f pg_temp.fixture_context%ROWTYPE; b reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 expected text:='sha256:'||repeat('a',64);
BEGIN
 SELECT * INTO f FROM pg_temp.fixture_context WHERE owner_id=o AND deployment=d;
 IF NOT FOUND OR s<>'fixture-owner-session' THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_batch_binding_v1
 WHERE (owner_id,inventory_sha256,deployment_id)=(o,f.inventory,d)
 AND revoked_at IS NULL AND expires_at>clock_timestamp();
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1
  WHERE (owner_id,inventory_sha256,deployment_id)=(o,f.inventory,d) AND revoked_at IS NULL)
 THEN RETURN jsonb_build_object('status','BACKLOG_READ_ONLY_CONSENT_RECORDED','receipt',f.approval); END IF;
 IF action='read' THEN RETURN jsonb_build_object('status','BACKLOG_READ_ONLY_REVIEW_READY','scope_fingerprint',expected,
  'inventory_sha256',f.inventory,'finding_count',128,'binding_expires_at',b.expires_at); END IF;
 IF action<>'approve' OR fingerprint IS DISTINCT FROM expected THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1
 VALUES(o,f.inventory,d,b.manifest_sha256,b.readiness_sha256,b.bound_at,b.expires_at,NULL,f.approval,clock_timestamp());
 RETURN jsonb_build_object('status','BACKLOG_READ_ONLY_CONSENT_RECORDED','receipt',f.approval);
END $consent$;
\i /tmp/funded-output-disposable-migration.sql
CREATE FUNCTION pg_temp.record_payload(decision_arg jsonb,basis text,claim uuid,snapshot text)
RETURNS jsonb LANGUAGE sql AS $payload$
 SELECT jsonb_build_object('claim_id',claim,'snapshot_sha256',snapshot,'basis_sha256',basis,'decision_text',decision_arg::text,
 'decision_sha256','sha256:'||encode(sha256(convert_to(decision_arg::text,'UTF8')),'hex'),
 'advisory_signal',jsonb_build_object('intake_packet','rsp:'||repeat('1',32),'output_packet','rsp:'||repeat('2',32),
   'intake_transformation','tr:'||repeat('1',32),'output_transformation','tr:'||repeat('2',32),
   'output_sha256','sha256:'||encode(sha256(convert_to(to_json(decision_arg::text)::text,'UTF8')),'hex')))
 $payload$;
DO $test$
DECLARE f pg_temp.fixture_context%ROWTYPE; k uuid:=gen_random_uuid(); trial uuid:=gen_random_uuid();
 owner0 uuid:=gen_random_uuid(); e uuid:=gen_random_uuid(); cid uuid:=gen_random_uuid(); qk uuid:=gen_random_uuid(); hk uuid:=gen_random_uuid();
 rev text:='sha256:'||repeat('9',64); man text:='sha256:'||repeat('8',64); ready text:='sha256:'||repeat('7',64);
 src text:='provider:reality-independent-work-review:'||repeat('6',64); probe text:='sha256:'||repeat('a',64);
 seed text:=repeat('b',64); packet text; policy_hash text; sig text; decision_arg jsonb; proposal jsonb; p jsonb;
 stamp timestamptz:=clock_timestamp(); ends timestamptz:=stamp+interval '8 minutes'; result jsonb; pending jsonb;
 seen bigint:=floor(extract(epoch FROM stamp))-5; deadline bigint:=floor(extract(epoch FROM ends));
 base_review jsonb; signed_review jsonb; approved jsonb; swap_src text:='provider:reality-independent-work-review:'||repeat('e',64);
 swap_packet text; swap_hash text; swap_sig text; returned_budget int;
 origin text:='provider:reality-employee-work:'||encode(sha256(convert_to('original-fixture','UTF8')),'hex');
BEGIN
 INSERT INTO pg_temp.fixture_context VALUES(owner0,e,'sha256:'||repeat('1',64),'dpl_FundedOutputFixture','sha256:'||repeat('2',64),
  'sha256:'||repeat('3',64),trial,'sha256:'||repeat('4',64),gen_random_uuid(),'sha256:'||repeat('5',64),
  stamp-interval '1 minute',ends,gen_random_uuid(),'sha256:'||repeat('6',64)) RETURNING * INTO f;
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(f.owner_id,f.inventory,f.deployment,man,ready,f.activated,ends,NULL);
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(f.owner_id,f.inventory,f.deployment,man,ready,f.activated,ends,NULL,f.approval,stamp);
 INSERT INTO reality_internal.isolate_work_batch_transport_proof_v1 VALUES(f.owner_id,f.inventory,f.deployment,man,ready,f.activated,ends,NULL,qk,'sha256:'||repeat('d',64));
 INSERT INTO reality_internal.isolate_work_historical_receipt_capability_v1 VALUES(f.owner_id,f.inventory,f.deployment,man,ready,
  f.activated,ends,NULL,hk,'sha256:'||repeat('1',64),'sha256:'||repeat('e',64));
 INSERT INTO reality_internal.archived_work_event_approval_v1 VALUES(e,f.owner_id,f.inventory,f.deployment,f.approval);
 INSERT INTO pg_temp.fixture_archived VALUES(f.owner_id,'original-fixture','https://github.com/maloney2323/Reality/issues/1',
  'NEEDS_CURRENT_VALIDATION',rev,false,false,false,false);
 INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES(e,f.owner_id,f.evidence,'reality-employee-work',
  origin,'A synthetic observation for qualification.',rev,f.activated,f.activated,f.activated);
 INSERT INTO reality_internal.external_universe_inquiry_v1 VALUES(e,f.scope_id,f.scope_revision,f.activated,
  cid,ends,man,jsonb_build_object('status','UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED',
   'evidence_receipt_sha256',f.evidence,'snapshot_sha256',man),NULL,NULL,NULL,NULL,'[]'::jsonb);
 proposal:='{"decision":"ACT","reason":"Independent confirmation is necessary.","uncertainty":"Current provider records may differ.",
 "reconsider_when":"Reconsider when the underlying evidence changes.","evidence_ids":["evidence_1"],
 "execution_plan":{"success_test":"An independently checkable condition is satisfied.","failure_condition":"Stop when scope changes.",
 "verification_source_ref":"provider:separate-source:check","authority_required":"Owner approval",
 "expected_cost":"One bounded check.","expected_benefit":"Avoid rework."}}'::jsonb||
 jsonb_build_object('valid_until',to_char((stamp+interval '2 minutes') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'));
 decision_arg:='{"mode":"suggest","advisory_review":{},"evidence_ids":["evidence_1"],"findings":[]}'::jsonb||jsonb_build_object('pre_shift_proposal',proposal);
 p:=pg_temp.record_payload(decision_arg,rev,cid,man);
 IF public.reality_funded_discovery_step_v1('record',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,p) IS NOT NULL
 THEN RAISE EXCEPTION 'an unmetered proposal was recorded'; END IF;
 INSERT INTO reality_internal.isolate_work_batch_funded_call_v1 VALUES(trial,e,cid,man,NULL);
 IF public.reality_funded_discovery_step_v1('record',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,p) IS NOT NULL
 THEN RAISE EXCEPTION 'an uncertain provider reply created a proposal'; END IF;
 UPDATE reality_internal.isolate_work_batch_funded_call_v1 SET recorded_response='{"synthetic":true}' WHERE event_id=e;
 IF public.reality_funded_discovery_step_v1('record',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,p) IS NOT NULL
 THEN RAISE EXCEPTION 'no independent verifier policy yet a proposal was recorded'; END IF;
 -- Remove the pre-consent boundary fixture. The actual funded consent
 -- function under test now prepares and captures the owner-visible review.
 DELETE FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=f.owner_id;
 base_review:=public.reality_isolate_work_batch_funded_consent_v1(f.owner_id,f.deployment,'fixture-owner-session',
  'prepare',100,NULL,f.capability);
 IF base_review->>'status' IS DISTINCT FROM 'WORK_BATCH_FUNDED_REVIEW_READY'
 OR base_review->'work_output_policy_in_review' IS DISTINCT FROM 'false'::jsonb
 OR EXISTS(SELECT FROM reality_internal.isolate_work_approved_output_policy_v1)
 THEN RAISE EXCEPTION 'discovery-only review was weakened or pinned a policy'; END IF;
 packet:=concat_ws(chr(10),'reality-work-independent-source-policy-v1',f.owner_id::text,f.inventory,f.deployment,man,src,k::text,
  probe,seen::text,deadline::text);
 policy_hash:='sha256:'||encode(sha256(convert_to(packet,'UTF8')),'hex');
 sig:=encode(extensions.hmac(convert_to(packet,'UTF8'),decode(seed,'hex'),'sha256'),'hex');
 INSERT INTO pg_temp.fixture_keys VALUES(k,jsonb_build_object('purpose','WORK_INDEPENDENT_VERIFIER_V1','seed',seed));
 INSERT INTO reality_internal.isolate_work_independent_source_policy_v1 VALUES(f.owner_id,f.inventory,f.deployment,man,
  policy_hash,src,k,probe,seen,deadline,repeat('0',64),NULL);
 IF reality_internal.read_funded_work_output_policy_v1(f.owner_id,f.inventory,f.deployment,f.approval) IS NOT NULL
 THEN RAISE EXCEPTION 'invalid policy signature admitted'; END IF;
 UPDATE reality_internal.isolate_work_independent_source_policy_v1 SET probe_signature_hex=sig WHERE owner_id=f.owner_id;
 signed_review:=public.reality_isolate_work_batch_funded_consent_v1(f.owner_id,f.deployment,'fixture-owner-session',
  'prepare',100,NULL,f.capability);
 IF policy_hash=ready OR signed_review->'work_output_policy_in_review' IS DISTINCT FROM 'true'::jsonb
 OR signed_review->>'approval_fingerprint' IS NOT DISTINCT FROM base_review->>'approval_fingerprint'
 OR public.reality_isolate_work_batch_funded_consent_v1(f.owner_id,f.deployment,'fixture-owner-session',
    'approve',100,base_review->>'approval_fingerprint',f.capability) IS NOT NULL
 OR EXISTS(SELECT FROM reality_internal.isolate_work_approved_output_policy_v1)
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1)
 THEN RAISE EXCEPTION 'exact signed policy was not reviewed; stale discovery fingerprint or premature pin admitted'; END IF;
 approved:=public.reality_isolate_work_batch_funded_consent_v1(f.owner_id,f.deployment,'fixture-owner-session',
  'approve',100,signed_review->>'approval_fingerprint',f.capability);
 IF approved->>'status' IS DISTINCT FROM 'WORK_BATCH_FUNDED_CONSENT_RECORDED'
 OR approved->>'approval_receipt_sha256' IS DISTINCT FROM f.approval
 OR NOT EXISTS(SELECT FROM reality_internal.isolate_work_approved_output_policy_v1 a
  WHERE a.policy_sha256=policy_hash AND a.review_sha256=signed_review->>'approval_fingerprint'
    AND a.approval_receipt_sha256=f.approval)
 OR reality_internal.read_funded_work_output_policy_v1(f.owner_id,f.inventory,f.deployment,f.approval)->>'receipt_sha256'
  IS DISTINCT FROM policy_hash THEN RAISE EXCEPTION 'owner click did not atomically pin the signed independent policy'; END IF;
 -- Tie the synthetic paid response and wake to the trial ID actually
 -- returned by this fixture's owner approval, not the pre-consent ID.
 trial:=(approved->>'trial_id')::uuid;
 UPDATE pg_temp.fixture_context SET trial=(approved->>'trial_id')::uuid WHERE event_id=e;
 UPDATE reality_internal.isolate_work_batch_funded_call_v1 SET trial_id=(approved->>'trial_id')::uuid WHERE event_id=e;
 BEGIN
  UPDATE reality_internal.isolate_work_approved_output_policy_v1 SET policy_sha256=ready WHERE owner_id=f.owner_id;
  RAISE EXCEPTION 'immutable policy pin could be rewritten';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'WORK_OUTPUT_POLICY_PIN_IS_APPEND_ONLY' THEN RAISE; END IF;
 END;
 -- Re-sign an otherwise eligible replacement with the same authorized
 -- verifier key, same exact batch scope and original probe timestamp.
 -- Ordinary policy validation must pass while owner-approved output fails.
 swap_packet:=concat_ws(chr(10),'reality-work-independent-source-policy-v1',f.owner_id::text,
  f.inventory,f.deployment,man,swap_src,k::text,probe,seen::text,deadline::text);
 swap_hash:='sha256:'||encode(sha256(convert_to(swap_packet,'UTF8')),'hex');
 swap_sig:=encode(extensions.hmac(convert_to(swap_packet,'UTF8'),decode(seed,'hex'),'sha256'),'hex');
 UPDATE reality_internal.isolate_work_independent_source_policy_v1 SET source_ref=swap_src,
  readiness_sha256=swap_hash,probe_signature_hex=swap_sig WHERE owner_id=f.owner_id;
 IF reality_internal.read_funded_work_output_policy_candidate_v1(f.owner_id,f.inventory,f.deployment,man,ready,clock_timestamp())->>'receipt_sha256'
   IS DISTINCT FROM swap_hash
 OR reality_internal.read_funded_work_output_policy_v1(f.owner_id,f.inventory,f.deployment,f.approval) IS NOT NULL
 OR public.reality_funded_discovery_step_v1('record',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,p) IS NOT NULL
 OR EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1)
 THEN RAISE EXCEPTION 'a validly signed policy swap widened owner-approved Work qualification'; END IF;
 UPDATE reality_internal.isolate_work_independent_source_policy_v1 SET source_ref=src,
  readiness_sha256=policy_hash,probe_signature_hex=sig WHERE owner_id=f.owner_id;

 IF public.reality_funded_discovery_step_v1('record',f.owner_id,f.inventory,'dpl_WrongFixture',f.approval,f.capability,e,f.evidence,p) IS NOT NULL
  OR public.reality_funded_discovery_step_v1('record',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,
   p#-'{advisory_signal,output_packet}') IS NOT NULL
  OR public.reality_funded_discovery_step_v1('record',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,
   pg_temp.record_payload(jsonb_set(decision_arg,'{pre_shift_proposal,evidence_ids}','["unbound"]'),rev,cid,man)) IS NOT NULL
  OR EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=e AND receipt IS NOT NULL)
 THEN RAISE EXCEPTION 'wrong scope, missing signal boundary, or unbound proposal was recorded'; END IF;
 result:=public.reality_funded_discovery_step_v1('record',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,p);
 IF result->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
  OR result#>'{decision,pre_shift_proposal}' IS DISTINCT FROM proposal
  OR result->'independently_verified' IS DISTINCT FROM 'false'::jsonb
  OR result->'execution_authorized' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'eligible proposal was not durably retained'; END IF;
 pending:=reality_internal.read_current_pre_shift_qualification_v1(f.owner_id,e,
  proposal||jsonb_build_object('decision_receipt_sha256',result->>'decision_receipt_sha256'),NULL);
 IF pending->>'status' IS DISTINCT FROM 'PRE_SHIFT_PENDING_VERIFICATION'
  OR pending->>'decision' IS DISTINCT FROM 'HOLD' OR pending->'independently_qualified' IS DISTINCT FROM 'false'::jsonb
  OR public.reality_funded_discovery_step_v1('claim',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,'{}')->'receipt'
   IS DISTINCT FROM result
  OR public.reality_funded_discovery_step_v1('record',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,p) IS NOT NULL
  OR EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1)
 THEN RAISE EXCEPTION 'pending verifier admission, saved recovery, or no-effect invariant failed'; END IF;
 UPDATE reality_internal.isolate_work_independent_source_policy_v1 SET revoked_at=clock_timestamp() WHERE owner_id=f.owner_id;
 IF reality_internal.read_current_pre_shift_qualification_v1(f.owner_id,e,
  proposal||jsonb_build_object('decision_receipt_sha256',result->>'decision_receipt_sha256'),NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked verifier policy still permits qualification'; END IF;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp() WHERE owner_id=f.owner_id;
 IF public.reality_funded_discovery_step_v1('claim',f.owner_id,f.inventory,f.deployment,f.approval,f.capability,e,f.evidence,'{}') IS NOT NULL
 THEN RAISE EXCEPTION 'withdrawn investigation authority could recover material'; END IF;
END $test$;
