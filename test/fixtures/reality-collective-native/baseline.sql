\set ON_ERROR_STOP on
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_backlog_batch_binding_v1(owner_id uuid,inventory_sha256 text,manifest_sha256 text,deployment_id text,readiness_sha256 text,bound_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(owner_id uuid,inventory_sha256 text,deployment_id text,review_fingerprint text,review_session_sha256 text,manifest_sha256 text,readiness_sha256 text,approval_receipt_sha256 text,approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_batch_funded_v1(owner_id uuid,inventory_sha256 text,deployment_id text,approval_sha256 text,review_sha256 text,capability_sha256 text,trial_id uuid,cap_cents integer,used integer);
CREATE TABLE reality_internal.isolate_ppf_openai_trial_v1(trial_id uuid PRIMARY KEY,owner_id uuid,deployment_id text,capability_sha256 text,approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
ALTER TABLE reality_internal.isolate_work_batch_funded_v1 ADD CONSTRAINT isolate_work_batch_funded_v1_trial_id_fkey FOREIGN KEY(trial_id) REFERENCES reality_internal.isolate_ppf_openai_trial_v1(trial_id) DEFERRABLE;
CREATE TABLE reality_internal.isolate_work_approved_output_policy_v1(owner_id uuid,inventory_sha256 text,deployment_id text,approval_receipt_sha256 text,manifest_sha256 text,review_sha256 text,policy_sha256 text,policy_source_ref text);
CREATE TABLE reality_internal.external_business_observation_outbox_v1(owner_id uuid,event_id uuid PRIMARY KEY,evidence_receipt_sha256 text,source_ref text,known_at timestamptz,source_provider text);
CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid PRIMARY KEY,receipt jsonb,source_scope_id uuid,source_scope_revision text,grant_activated_at timestamptz);
CREATE TABLE reality_internal.external_universe_verdict_reconsideration_v1(decision_event_id uuid);
CREATE TABLE reality_internal.external_outcome_verdict_correction_v1(owner_id uuid,target_event_id uuid);
CREATE TABLE reality_internal.external_universe_verified_readback_v1(target_event_id uuid,external_observation jsonb,verifier_readback jsonb,recorded_at timestamptz);
CREATE TABLE reality_internal.fixture_scope(owner_id uuid,event_id uuid,evidence text,scope_id uuid,scope_revision text,grant_activated_at timestamptz,expires_at timestamptz);
CREATE FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
RETURNS TABLE (scope_id uuid,scope_revision text,grant_activated_at timestamptz,expires_at timestamptz) LANGUAGE sql AS $$
 SELECT s.scope_id,s.scope_revision,s.grant_activated_at,s.expires_at FROM reality_internal.fixture_scope s
 WHERE (s.event_id,s.owner_id,s.evidence)=($1,$2,$3) AND s.expires_at>clock_timestamp()
$$;
CREATE FUNCTION reality_internal.read_ppf_verified_experiences_v1(uuid,timestamptz,uuid,text,uuid,text,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT coalesce(jsonb_agg(jsonb_build_object('observation',v.external_observation,'verification',v.verifier_readback)),'[]'::jsonb)
 FROM reality_internal.external_universe_verified_readback_v1 v JOIN reality_internal.fixture_scope s ON s.event_id=v.target_event_id
 WHERE s.owner_id=$1 AND s.scope_id=$3 AND s.scope_revision=$4 AND v.recorded_at<$2 AND s.expires_at>clock_timestamp()
$$;
CREATE FUNCTION reality_internal.read_exact_external_outcome_allowance_v1(uuid,uuid,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT '{"source_ref":"fixture:independent","target_claim_sha256":"claim"}'::jsonb
$$;
CREATE FUNCTION reality_internal.read_funded_work_output_policy_candidate_v1(uuid,text,text,text,text,timestamptz) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
CREATE FUNCTION reality_internal.read_exact_signed_work_recovery_review_v1(uuid,text,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','EXACT_SIGNED_RECOVERY_REVIEW','original_approval_sha256','old','identity_receipt_sha256','exact')
$$;
CREATE FUNCTION public.reality_isolate_work_backlog_batch_consent_v1(p_owner uuid,p_dep text,p_session text,p_action text,p_fp text)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE b reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
BEGIN
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_batch_binding_v1 WHERE owner_id=p_owner AND deployment_id=p_dep;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=p_owner AND deployment_id=p_dep)
 THEN RETURN jsonb_build_object('status','BACKLOG_READ_ONLY_CONSENT_RECORDED','receipt','approved'); END IF;
 IF p_action='approve' AND p_fp='exact' THEN
  INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(p_owner,b.inventory_sha256,p_dep,p_fp,p_session,b.manifest_sha256,b.readiness_sha256,'approved',clock_timestamp(),b.expires_at,NULL);
  RETURN jsonb_build_object('status','BACKLOG_READ_ONLY_CONSENT_RECORDED','receipt','approved');
 END IF;
 RETURN jsonb_build_object('status','BACKLOG_READ_ONLY_REVIEW_READY','inventory_sha256',b.inventory_sha256,
  'binding_expires_at',b.expires_at,'scope_fingerprint','exact','finding_count',128);
END $$;

-- Synthetic witness at the interface of the installed native canonical reader.
-- This fixture does not create an external outcome allowance or real settlement.
CREATE TABLE public.universe_events(event_id uuid PRIMARY KEY,continuity_root_id uuid,payload jsonb,
 event_kind text,epistemic_status text,created_at timestamptz,assertion_time timestamptz);
CREATE TABLE reality_internal.fixture_canonical_learning(owner_id uuid,shift_id uuid,root_id uuid,head text,revision bigint,witness jsonb,active boolean);
CREATE FUNCTION reality_internal.read_current_qualification_learning_v1(uuid,uuid,uuid,text,bigint) RETURNS jsonb LANGUAGE sql AS $$
 SELECT witness FROM reality_internal.fixture_canonical_learning
 WHERE (owner_id,shift_id,root_id,head,revision)=($1,$2,$3,$4,$5) AND active
$$;
