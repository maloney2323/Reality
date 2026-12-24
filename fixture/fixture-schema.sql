BEGIN;
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.external_business_observation_outbox_v1(event_id uuid PRIMARY KEY,owner_id uuid,
 evidence_receipt_sha256 text,source_provider text,source_ref text,observation text,provider_revision_sha256 text,known_at timestamptz,effective_at timestamptz);
CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid PRIMARY KEY,claim_id uuid,claim_until timestamptz,
 snapshot_sha256 text,receipt jsonb,exact_evidence_checkpoint jsonb,fresh_read_observation jsonb,fresh_read_id uuid,selected_read_sha256 text);
CREATE TABLE reality_internal.isolate_work_collective_advisory_v1(trial_id uuid PRIMARY KEY,result jsonb);
CREATE TABLE reality_internal.isolate_work_batch_funded_call_v1(trial_id uuid,event_id uuid,claim_id uuid,snapshot_sha256 text,recorded_response jsonb);
CREATE TABLE reality_internal.fixture_authority(owner_id uuid,event_id uuid,trial_id uuid,approval text,allowed boolean,output_allowed boolean);
CREATE TABLE reality_internal.fixture_pending(event_id uuid PRIMARY KEY,target_id uuid,receipt_sha256 text,decision_receipt_sha256 text);
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS $$SELECT true$$;
CREATE FUNCTION public.reality_read_current_funded_work_wake_v1(uuid,text,text,text,text,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','CURRENT_FUNDED_WORK_WAKE','trial_id',trial_id) FROM reality_internal.fixture_authority
 WHERE owner_id=$1 AND approval=$4 AND allowed LIMIT 1$$;
CREATE FUNCTION reality_internal.read_isolate_backlog_member_scope_v1(uuid,text,text,text,uuid,text,uuid) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','CURRENT_BACKLOG_MEMBER_SCOPE','member_sha256','sha256:'||encode(sha256(convert_to('synthetic-member','UTF8')),'hex'))
 FROM reality_internal.fixture_authority g JOIN reality_internal.external_business_observation_outbox_v1 b USING(event_id)
 WHERE g.owner_id=$1 AND g.approval=$4 AND g.event_id=$5 AND b.evidence_receipt_sha256=$6 AND g.allowed$$;
CREATE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamptz) RETURNS text LANGUAGE sql AS $$
 SELECT observation FROM reality_internal.external_business_observation_outbox_v1 WHERE
 (event_id,owner_id,source_ref,provider_revision_sha256,known_at)=($1,$2,$3,$4,$5)$$;
CREATE FUNCTION public.reality_claim_funded_work_member_continuation_v1(uuid,text,text,text,text,uuid,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('fixture_claim',claim_id) FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=$6$$;
CREATE FUNCTION reality_internal.read_work_archive_observations_v1(uuid,text,text,text)
 RETURNS TABLE(source_identity text,source_ref text,disposition text) LANGUAGE sql AS $$
 SELECT 'synthetic-member'::text,'https://github.com/maloney2323/Reality/issues/1'::text,'NEEDS_CURRENT_VALIDATION'::text$$;
CREATE FUNCTION reality_internal.read_funded_work_output_policy_v1(uuid,text,text,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','FUNDED_WORK_OUTPUT_POLICY_CURRENT')
 FROM reality_internal.fixture_authority WHERE owner_id=$1 AND approval=$4 AND allowed AND output_allowed LIMIT 1$$;
-- Independent scope issuance and sources are fixture boundaries; the writer,
-- archive builder and current-question scope check here are the actual candidate bodies.
CREATE FUNCTION reality_internal.read_current_pre_shift_qualification_v1(uuid,uuid,jsonb,text) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE r jsonb;
BEGIN
 SELECT receipt INTO r FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=$2;
 IF r->>'decision_receipt_sha256' IS DISTINCT FROM $3->>'decision_receipt_sha256'
 OR r IS NULL OR $3->>'decision'<>'ACT' THEN RETURN NULL; END IF;
 INSERT INTO reality_internal.fixture_pending VALUES($2,'55555555-5555-4555-8555-555555555555',
  'sha256:'||repeat('9',64),r->>'decision_receipt_sha256');
 RETURN jsonb_build_object('status','PRE_SHIFT_PENDING_VERIFICATION','independently_qualified',false,'execution_authorized',false);
END$$;
