\set ON_ERROR_STOP on
SELECT version();
BEGIN;
CREATE ROLE authenticated;
CREATE SCHEMA auth;
CREATE SCHEMA reality_internal;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$select current_setting('test.uid')::uuid$$;
CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql AS $$select 'authenticated'::text$$;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS $$select true$$;
CREATE FUNCTION reality_internal.is_current_isolate_work_verifier_principal_v1(uuid) RETURNS boolean LANGUAGE sql AS $$select true$$;
CREATE FUNCTION reality_internal.is_current_issued_work_verifier_policy_v1(uuid,uuid,uuid) RETURNS boolean LANGUAGE sql AS $$select true$$;
CREATE TABLE reality_internal.isolate_work_verifier_issued_scope_v1(target_event_id uuid,original_event_id uuid,owner_id uuid,target_receipt_sha256 text,batch_approval_receipt_sha256 text,source_grant_id uuid);
CREATE TABLE reality_internal.isolate_external_outcome_verifier_v1(capability_sha256 text,source_grant_id uuid,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_approved_output_policy_v1(owner_id uuid,inventory_sha256 text,deployment_id text,approval_receipt_sha256 text,manifest_sha256 text,policy_sha256 text);
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(owner_id uuid,inventory_sha256 text,deployment_id text,approval_receipt_sha256 text,manifest_sha256 text,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_work_verifier_ledger_identity_v1(machine_id uuid,owner_id uuid,inventory_sha256 text,manifest_sha256 text,policy_sha256 text,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid primary key);
CREATE TABLE reality_internal.external_business_observation_outbox_v1(event_id uuid primary key,owner_id uuid);
CREATE TABLE reality_internal.fixture_verdict(target uuid primary key);
CREATE FUNCTION public.reality_isolate_external_outcome_verifier_v1(text,uuid,uuid,text,text,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $legacy$
BEGIN
 IF $5='record' THEN INSERT INTO reality_internal.fixture_verdict VALUES($3) ON CONFLICT DO NOTHING; END IF;
 RETURN jsonb_build_object('phase',$5,'receipt',$4);
END $legacy$;
CREATE FUNCTION reality_internal.read_exact_external_outcome_allowance_v1(uuid,uuid,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('source_grant_id',i.source_grant_id,'target_claim_sha256','sha256:'||repeat('c',64),
 'source_system','reality-independent-work-review','source_ref','provider:reality-independent-work-review:fixture',
 'expires_at',k.expires_at) FROM reality_internal.isolate_work_verifier_issued_scope_v1 i
 JOIN reality_internal.isolate_external_outcome_verifier_v1 k USING(source_grant_id)
 WHERE i.owner_id=$1 AND i.target_event_id=$2 AND i.target_receipt_sha256=$3 AND k.revoked_at IS NULL $$;
CREATE FUNCTION reality_internal.read_external_outcome_verifier_replay_v1(uuid,uuid,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status',CASE WHEN EXISTS(SELECT 1 FROM reality_internal.fixture_verdict WHERE target=$2)
 THEN 'EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED' ELSE 'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION' END) $$;
CREATE TABLE reality_internal.isolate_work_independent_source_policy_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 manifest_sha256 text,readiness_sha256 text,source_ref text,probe_receipt_sha256 text,probe_verified_unix bigint,expires_unix bigint,revoked_at timestamptz);
-- Review only: pending policy and native qualification. Adds no grants.
ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD COLUMN IF NOT EXISTS verification_open_obligations jsonb NOT NULL DEFAULT '{}'::jsonb;

-- Add no live binding. An exact approved operator supplies the resulting
-- deployment ID and signed transport proof after passive installation.
ALTER TABLE reality_internal.isolate_work_verifier_ledger_identity_v1
 ADD COLUMN IF NOT EXISTS verifier_deployment_id text,
 ADD COLUMN IF NOT EXISTS verifier_transport_receipt_sha256 text;

CREATE OR REPLACE FUNCTION public.reality_exact_work_verifier_ledger_v1(p_capability text, p_owner uuid, p_target uuid, p_receipt text, p_phase text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE machine uuid:=auth.uid(); scope_id uuid; original_id uuid; a jsonb; prior jsonb; holds jsonb; ident text; hold jsonb; instance jsonb; runtime_id text; readiness text; bound jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR auth.role() IS DISTINCT FROM 'authenticated' OR machine IS NULL OR machine=p_owner
 OR reality_internal.is_current_isolate_work_verifier_principal_v1(machine) IS DISTINCT FROM true
 OR p_owner IS NULL
 OR coalesce(p_phase,'') NOT IN ('binding','target','allowance','replay','record','unresolved')
 OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' OR octet_length(p_payload::text)>262144
 THEN RETURN NULL; END IF;
 instance:=p_payload->'verifier_instance';
 runtime_id:=instance->>'deployment_id';
 readiness:=instance->>'readiness_sha256';
 IF jsonb_typeof(instance) IS DISTINCT FROM 'object' OR coalesce(runtime_id,'')!~'^dpl_[A-Za-z0-9]{8,96}$'
 THEN RETURN NULL; END IF;
 p_payload:=p_payload-'verifier_instance';
 IF p_phase='binding' THEN
  IF p_target IS NOT NULL OR p_receipt IS NOT NULL OR p_capability IS NOT NULL OR p_payload<>'{}'::jsonb
   OR instance-ARRAY['deployment_id','source_ref']<>'{}'::jsonb
   OR coalesce(instance->>'source_ref','')!~'^provider:reality-independent-work-review:[0-9a-f]{64}$'
  THEN RETURN NULL; END IF;
  -- This is pre-existing policy lookup, not authorization for any claim.
  -- Several active policies for the same profile are ambiguous: refuse.
  SELECT CASE WHEN count(*)=1 THEN (jsonb_agg(x.value)->0) END INTO bound
  FROM (
   SELECT jsonb_build_object('status','CURRENT_WORK_VERIFIER_DEPLOYMENT_BINDING',
    'owner_id',p_owner,'deployment_id',runtime_id,'source_ref',s.source_ref,
    'readiness_sha256',s.readiness_sha256,'transport_receipt_sha256',s.probe_receipt_sha256,
    'read_only',true,'source_read_authorized',false,'verification_authorized',false,'execution_authorized',false) value
   FROM reality_internal.isolate_work_verifier_ledger_identity_v1 m
   JOIN reality_internal.isolate_work_independent_source_policy_v1 s ON
    (s.owner_id,s.inventory_sha256,s.manifest_sha256,s.readiness_sha256)=(m.owner_id,m.inventory_sha256,m.manifest_sha256,m.policy_sha256)
   WHERE m.machine_id=machine AND m.owner_id=p_owner AND m.verifier_deployment_id=runtime_id
    AND m.expires_at>clock_timestamp() AND m.revoked_at IS NULL AND s.revoked_at IS NULL AND s.deployment_id<>runtime_id
    AND s.probe_verified_unix<=extract(epoch FROM clock_timestamp()) AND s.expires_unix>extract(epoch FROM clock_timestamp())
    AND s.source_ref=instance->>'source_ref' AND m.verifier_transport_receipt_sha256=s.probe_receipt_sha256
    AND s.probe_receipt_sha256~'^sha256:[0-9a-f]{64}$'
   LIMIT 2
  ) x;
  RETURN bound;
 END IF;
 IF p_target IS NULL OR coalesce(p_receipt,'')!~'^sha256:[0-9a-f]{64}$'
 OR coalesce(p_capability,'')!~'^[0-9a-f]{64}$' OR coalesce(readiness,'')!~'^sha256:[0-9a-f]{64}$'
 OR instance-ARRAY['deployment_id','readiness_sha256']<>'{}'::jsonb
 OR (p_phase IN ('target','allowance') AND p_payload<>'{}'::jsonb)
 THEN RETURN NULL; END IF;

 SELECT i.source_grant_id,i.original_event_id INTO scope_id,original_id
 FROM reality_internal.isolate_work_verifier_issued_scope_v1 i
 JOIN reality_internal.isolate_external_outcome_verifier_v1 k ON k.source_grant_id=i.source_grant_id
 JOIN reality_internal.isolate_work_approved_output_policy_v1 b
  ON b.owner_id=i.owner_id AND b.approval_receipt_sha256=i.batch_approval_receipt_sha256
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
  ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256,c.manifest_sha256)
   =(b.owner_id,b.inventory_sha256,b.deployment_id,b.approval_receipt_sha256,b.manifest_sha256)
 JOIN reality_internal.isolate_work_verifier_ledger_identity_v1 m
  ON (m.owner_id,m.inventory_sha256,m.manifest_sha256,m.policy_sha256)
   =(b.owner_id,b.inventory_sha256,b.manifest_sha256,b.policy_sha256)
 JOIN reality_internal.isolate_work_independent_source_policy_v1 s ON
    (s.owner_id,s.inventory_sha256,s.deployment_id,s.manifest_sha256,s.readiness_sha256)
     =(b.owner_id,b.inventory_sha256,b.deployment_id,b.manifest_sha256,b.policy_sha256)
 WHERE (i.owner_id,i.target_event_id,i.target_receipt_sha256)=(p_owner,p_target,p_receipt)
  AND m.verifier_deployment_id=runtime_id AND s.deployment_id<>runtime_id
  AND s.readiness_sha256=readiness AND s.revoked_at IS NULL
  AND s.probe_verified_unix<=extract(epoch FROM clock_timestamp()) AND s.expires_unix>extract(epoch FROM clock_timestamp())
  AND m.verifier_transport_receipt_sha256=s.probe_receipt_sha256 AND s.probe_receipt_sha256~'^sha256:[0-9a-f]{64}$'
  AND k.capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex')
  AND k.expires_at>clock_timestamp() AND k.revoked_at IS NULL
  AND c.expires_at>clock_timestamp() AND c.revoked_at IS NULL
  AND m.machine_id=machine AND m.expires_at>clock_timestamp() AND m.revoked_at IS NULL
 FOR SHARE OF i,k,b,c,m,s;
 IF NOT FOUND OR reality_internal.is_current_issued_work_verifier_policy_v1(p_owner,p_target,scope_id) IS DISTINCT FROM true
 THEN RETURN NULL; END IF;
 IF p_phase IN ('replay','unresolved') THEN
  a:=reality_internal.read_exact_external_outcome_allowance_v1(p_owner,p_target,p_receipt);
  IF a IS NULL OR a->>'source_grant_id' IS DISTINCT FROM scope_id::text THEN RETURN NULL; END IF;
  IF p_phase='replay' AND p_payload IS DISTINCT FROM a THEN RETURN NULL; END IF;
  IF p_phase='unresolved' AND
    (p_payload->'allowance' IS DISTINCT FROM a OR p_payload-ARRAY['allowance','reason']<>'{}'::jsonb
     OR coalesce(p_payload->>'reason','') NOT IN ('SOURCE_PENDING','SOURCE_INCONCLUSIVE','SOURCE_RECORD_AMBIGUOUS','SOURCE_UNAVAILABLE'))
  THEN RETURN NULL; END IF;
  SELECT q.verification_open_obligations INTO holds
  FROM reality_internal.external_universe_inquiry_v1 q
  JOIN reality_internal.external_business_observation_outbox_v1 original
    ON original.event_id=q.event_id AND original.owner_id=p_owner
  WHERE q.event_id=original_id FOR UPDATE OF q NOWAIT;
  IF NOT FOUND THEN
   IF p_phase='replay' THEN RETURN prior; END IF;
   RETURN NULL;
  END IF;
  prior:=reality_internal.read_external_outcome_verifier_replay_v1(p_owner,p_target,p_receipt,a);
  IF prior->>'status' IS DISTINCT FROM 'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION' THEN
   IF p_phase='replay' THEN RETURN prior; END IF;
   RETURN NULL;
  END IF;
  ident:='sha256:'||encode(sha256(convert_to(jsonb_build_array(
    p_owner,p_target,p_receipt,scope_id,a->>'target_claim_sha256',a->>'expires_at')::text,'UTF8')),'hex');
  IF holds?ident THEN RETURN holds->ident; END IF;
  IF p_phase='replay' THEN RETURN prior; END IF;
  IF (SELECT count(*) FROM jsonb_object_keys(holds))>=32 THEN RETURN NULL; END IF;
  hold:=jsonb_build_object('status','EXTERNAL_OUTCOME_UNRESOLVED_RECORDED','owner_id',p_owner,
    'target_observation_id',p_target,'target_receipt_sha256',p_receipt,'source_grant_id',scope_id,
    'target_claim_sha256',a->>'target_claim_sha256','source_system',a->>'source_system','source_ref',a->>'source_ref',
    'reason',p_payload->>'reason','obligation_id',ident,'known_at',clock_timestamp(),
    'verified',false,'learning_authorized',false,'execution_authorized',false,'model_spend_authorized',false);
  UPDATE reality_internal.external_universe_inquiry_v1
    SET verification_open_obligations=holds||jsonb_build_object(ident,hold) WHERE event_id=original_id;
  RETURN hold;
 END IF;
 IF p_phase='record' THEN
  PERFORM 1 FROM reality_internal.external_universe_inquiry_v1 q
    JOIN reality_internal.external_business_observation_outbox_v1 e ON e.event_id=q.event_id
   WHERE q.event_id=original_id AND e.owner_id=p_owner FOR UPDATE OF q NOWAIT;
 END IF;
 -- Existing native allowance validates the exact source; the sole write
 -- path remains its independent receipt recorder with durable replay rules.
 RETURN public.reality_isolate_external_outcome_verifier_v1(p_capability,p_owner,p_target,p_receipt,p_phase,p_payload);
END $function$;
REVOKE ALL ON FUNCTION public.reality_exact_work_verifier_ledger_v1(text,uuid,uuid,text,text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reality_exact_work_verifier_ledger_v1(text,uuid,uuid,text,text,jsonb) TO authenticated;
DO $test$
DECLARE
 ver uuid:='44444444-4444-4444-8444-444444444444'; own uuid:='11111111-1111-4111-8111-111111111111';
 target uuid:='22222222-2222-4222-8222-222222222222'; gid uuid:='33333333-3333-4333-8333-333333333333';
 original uuid:='55555555-5555-4555-8555-555555555555'; r text:='sha256:'||repeat('a',64);
 probe text:='sha256:'||repeat('b',64); ready text:='sha256:'||repeat('c',64); cap text:=repeat('d',64);
 src text:='provider:reality-independent-work-review:'||repeat('e',64); dep text:='dpl_VerifierFixture';
 p jsonb; call_claim jsonb; result jsonb; expiry timestamptz:=clock_timestamp()+interval '1 minute';
BEGIN
 p:=jsonb_build_object('verifier_instance',jsonb_build_object('deployment_id',dep,'source_ref',src));
 call_claim:=jsonb_build_object('verifier_instance',jsonb_build_object('deployment_id',dep,'readiness_sha256',ready));
 PERFORM set_config('test.uid',ver::text,true);
 SET LOCAL ROLE authenticated;
 IF public.reality_exact_work_verifier_ledger_v1(NULL,own,NULL,NULL,'binding',p) IS NOT NULL
 THEN RAISE EXCEPTION 'PASSIVE_HOST_GOT_A_BINDING'; END IF;
 RESET ROLE;
 INSERT INTO reality_internal.isolate_work_independent_source_policy_v1 VALUES(own,'inventory','dpl_WorkFixture','manifest',ready,src,probe,
  extract(epoch FROM clock_timestamp())::bigint-10,extract(epoch FROM expiry)::bigint,NULL);
 INSERT INTO reality_internal.isolate_work_verifier_ledger_identity_v1 VALUES(ver,own,'inventory','manifest',ready,expiry,NULL,dep,probe);
 SET LOCAL ROLE authenticated;
 result:=public.reality_exact_work_verifier_ledger_v1(NULL,own,NULL,NULL,'binding',p);
 IF result->>'status' IS DISTINCT FROM 'CURRENT_WORK_VERIFIER_DEPLOYMENT_BINDING' OR
  result->>'deployment_id' IS DISTINCT FROM dep OR result->'verification_authorized' IS DISTINCT FROM 'false'::jsonb OR
  result->'source_read_authorized' IS DISTINCT FROM 'false'::jsonb OR result->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'CURRENT_BINDING_NOT_READABLE_OR_GRANTS_AUTHORITY'; END IF;
 IF public.reality_exact_work_verifier_ledger_v1(NULL,own,NULL,NULL,'binding',jsonb_set(p,'{verifier_instance,deployment_id}','"dpl_AnotherFixture"')) IS NOT NULL
 OR public.reality_exact_work_verifier_ledger_v1(cap,own,target,r,'allowance',call_claim) IS NOT NULL
 THEN RAISE EXCEPTION 'WRONG_HOST_OR_UNISSUED_CLAIM_ADMITTED'; END IF;
 PERFORM set_config('test.uid',own::text,true);
 IF public.reality_exact_work_verifier_ledger_v1(NULL,own,NULL,NULL,'binding',p) IS NOT NULL
 THEN RAISE EXCEPTION 'OWNER_IMPERSONATION'; END IF;
 RESET ROLE;
 PERFORM set_config('test.uid',ver::text,true);
 INSERT INTO reality_internal.isolate_work_verifier_issued_scope_v1 VALUES(target,original,own,r,'approval',gid);
 INSERT INTO reality_internal.isolate_external_outcome_verifier_v1 VALUES('sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'),gid,expiry,NULL);
 INSERT INTO reality_internal.isolate_work_approved_output_policy_v1 VALUES(own,'inventory','dpl_WorkFixture','approval','manifest',ready);
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(own,'inventory','dpl_WorkFixture','approval','manifest',expiry,NULL);
 SET LOCAL ROLE authenticated;
 IF public.reality_exact_work_verifier_ledger_v1(cap,own,target,r,'allowance',call_claim)->>'phase' IS DISTINCT FROM 'allowance'
 OR public.reality_exact_work_verifier_ledger_v1(cap,own,target,r,'allowance',jsonb_set(call_claim,'{verifier_instance,deployment_id}','"dpl_AnotherFixture"')) IS NOT NULL
 OR public.reality_exact_work_verifier_ledger_v1(cap,own,target,r,'allowance','{}') IS NOT NULL
 THEN RAISE EXCEPTION 'EXACT_FENCE_OR_ROUTE_FAILED'; END IF;
 RESET ROLE;
 UPDATE reality_internal.isolate_work_verifier_ledger_identity_v1 SET revoked_at=clock_timestamp();
 SET LOCAL ROLE authenticated;
 IF public.reality_exact_work_verifier_ledger_v1(NULL,own,NULL,NULL,'binding',p) IS NOT NULL
 OR public.reality_exact_work_verifier_ledger_v1(cap,own,target,r,'allowance',call_claim) IS NOT NULL
 THEN RAISE EXCEPTION 'REVOKED_DEPLOYMENT_STILL_OPERATES'; END IF;
 RESET ROLE;
 IF EXISTS (SELECT FROM reality_internal.fixture_verdict) THEN RAISE EXCEPTION 'PREFLIGHT_WROTE_VERDICT'; END IF;
END $test$;
ROLLBACK;
SELECT 'REALITY_GIV_POST_INSTALL_BINDING_PASSED' AS result;
