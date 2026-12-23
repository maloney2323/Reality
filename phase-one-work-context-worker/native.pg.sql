\set ON_ERROR_STOP on
\ir ../phase-one-work-context-consent/native.pg.sql
-- This is a disposable, no-egress test DB. Leave no active consent during
-- the passive installation rehearsal.
UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp();
CREATE TABLE reality_internal.isolate_work_batch_funded_call_v1(trial_id uuid,event_id uuid,attempt_id uuid,claim_id uuid,
 snapshot_sha256 text,evidence_sha256 text,request_sha256 text,amount bigint,recorded_response jsonb);
\ir worker.sql
DO $check$
BEGIN
 IF has_function_privilege('authenticated','public.reality_exact_work_member_context_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,text,jsonb)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.reality_exact_work_member_context_permit_v1(text,text,uuid,uuid,text,uuid,text,text,uuid,uuid,text,integer,integer,text,jsonb)','EXECUTE') THEN
 RAISE EXCEPTION 'Unexpected member permission';
 END IF;
 IF public.reality_exact_work_batch_model_permit_v1('preflight',repeat('a',64),gen_random_uuid(),gen_random_uuid(),'dpl_fixture',
  gen_random_uuid(),'sha256:'||repeat('1',64),'sha256:'||repeat('2',64),gen_random_uuid(),NULL,'sha256:'||repeat('3',64),NULL,50) IS NOT NULL
 OR public.reality_exact_work_member_context_permit_v1('preflight',repeat('a',64),gen_random_uuid(),gen_random_uuid(),'dpl_fixture',
  NULL,'sha256:'||repeat('1',64),'sha256:'||repeat('2',64),gen_random_uuid(),NULL,'sha256:'||repeat('3',64),NULL,50,'sha256:'||repeat('4',64)) IS NOT NULL THEN
 RAISE EXCEPTION 'Collective and member lanes are not disjoint';
 END IF;
END $check$;

-- Native authority handoff with synthetic scoped rows, no request to OpenAI
-- or an archive. The real worker step and model meter validate the same pin.
ALTER TABLE reality_internal.external_business_observation_outbox_v1
 ADD COLUMN observation text, ADD COLUMN provider_revision_sha256 text, ADD COLUMN effective_at timestamptz;
ALTER TABLE reality_internal.external_universe_inquiry_v1
 ADD COLUMN snapshot_sha256 text, ADD COLUMN exact_evidence_checkpoint jsonb, ADD COLUMN claim_id uuid,
 ADD COLUMN claim_until timestamptz, ADD COLUMN selected_read_sha256 text, ADD COLUMN fresh_read_id uuid, ADD COLUMN fresh_read_observation jsonb;
ALTER TABLE reality_internal.isolate_work_batch_funded_v1 RENAME COLUMN used TO reserved_microusd;
ALTER TABLE reality_internal.external_outcome_verdict_correction_v1 ADD COLUMN prior_verifier_receipt_sha256 text;
CREATE FUNCTION public.reality_read_current_funded_work_wake_v1(uuid,text,text,text,text,text)
RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','CURRENT_FUNDED_WORK_WAKE','trial_id',w.trial_id,'execution_authorized',false)
 FROM reality_internal.isolate_work_batch_funded_v1 w
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c ON (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256)
   =(w.owner_id,w.inventory_sha256,w.deployment_id,w.approval_sha256)
 WHERE (w.owner_id,w.inventory_sha256,w.deployment_id,w.approval_sha256,w.capability_sha256)=($1,$2,$3,$4,$5)
   AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
$$;
CREATE FUNCTION reality_internal.read_isolate_backlog_member_scope_v1(uuid,text,text,text,uuid,text,uuid)
RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','CURRENT_BACKLOG_MEMBER_SCOPE','original_event_id',$5,'evidence_receipt_sha256',$6)
 FROM reality_internal.fixture_scope s WHERE (s.owner_id,s.event_id,s.evidence)=($1,$5,$6) AND s.expires_at>clock_timestamp()
$$;
CREATE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamptz)
RETURNS text LANGUAGE sql AS $$
 SELECT observation FROM reality_internal.external_business_observation_outbox_v1 e
 WHERE (e.event_id,e.owner_id,e.source_ref,e.provider_revision_sha256,e.known_at)=($1,$2,$3,$4,$5)
$$;
CREATE FUNCTION reality_internal.read_work_archive_observations_v1(uuid,text,text,text)
RETURNS TABLE(source_ref text,source_identity text,disposition text) LANGUAGE sql AS 'SELECT NULL::text,NULL::text,NULL::text WHERE false';
CREATE FUNCTION reality_internal.ppf_experience_basis_v1(jsonb) RETURNS text LANGUAGE sql AS
'SELECT CASE WHEN $1<>''[]''::jsonb THEN ''sha256:''||encode(sha256(convert_to($1::text,''UTF8'')),''hex'') END';
DO $exercise$
DECLARE own uuid:=gen_random_uuid(); eid uuid:=gen_random_uuid(); claim uuid:=gen_random_uuid(); trial uuid:=gen_random_uuid();
 sid uuid:=gen_random_uuid(); t timestamptz:=clock_timestamp()-interval '2 minutes'; exp timestamptz:=clock_timestamp()+interval '1 hour';
 inv text:='sha256:'||repeat('5',64); appr text:='sha256:'||repeat('6',64); dep text:='dpl_WorkerFixture'; cap text:=repeat('a',64); cap_sha text:='sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex');
 ev text:='sha256:'||repeat('1',64); snap text:='sha256:'||repeat('2',64); req text:='sha256:'||repeat('3',64);
 p jsonb; out jsonb; pin text;
BEGIN
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(own,inv,'man',dep,'ready',t,exp,NULL);
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(own,inv,dep,'review','session','man','ready',appr,t,exp,NULL);
 INSERT INTO reality_internal.isolate_ppf_openai_trial_v1 VALUES(trial,own,dep,cap_sha,t,exp,NULL);
 INSERT INTO reality_internal.isolate_work_batch_funded_v1 VALUES(own,inv,dep,appr,'review',cap_sha,trial,100,0);
 INSERT INTO reality_internal.fixture_scope VALUES(own,eid,ev,sid,'scope',t,exp);
 INSERT INTO reality_internal.external_business_observation_outbox_v1(owner_id,event_id,evidence_receipt_sha256,source_ref,known_at,source_provider,observation,provider_revision_sha256,effective_at)
 VALUES(own,eid,ev,'provider:reality-employee-work:fixture',t,'reality-employee-work','Exactly authorized fact.',ev,t);
 INSERT INTO reality_internal.external_universe_inquiry_v1(event_id,snapshot_sha256,claim_id,claim_until,exact_evidence_checkpoint)
 VALUES(eid,snap,claim,exp,jsonb_build_object('status','UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED','evidence_receipt_sha256',ev,'snapshot_sha256',snap));
 p:=jsonb_build_object('claim_id',claim,'snapshot_sha256',snap);
 out:=public.reality_funded_discovery_step_v1('read',own,inv,dep,appr,cap_sha,eid,ev,p);
 pin:=out#>>'{ppf_context,context_sha256}';
 IF pin IS NULL OR out#>'{ppf_context,external_experiences}' IS DISTINCT FROM '[]'::jsonb
 OR out#>'{ppf_context,forecast_offer}' IS DISTINCT FROM 'null'::jsonb
 OR (SELECT exact_evidence_checkpoint->>'funded_ppf_context_sha256' FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=eid)
 IS DISTINCT FROM pin THEN RAISE EXCEPTION 'exact worker readback did not seal empty optional context'; END IF;
 out:=public.reality_exact_work_member_context_permit_v1('preflight',cap,trial,own,dep,eid,ev,snap,claim,NULL,req,NULL,50,pin);
 IF out->>'status' IS DISTINCT FROM 'WORK_BATCH_TOKEN_COUNT_ONLY' OR out->'model_call_allowed' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'exact context did not reach provider preflight'; END IF;
 IF public.reality_exact_work_member_context_permit_v1('preflight',cap,trial,own,dep,eid,ev,snap,claim,NULL,req,NULL,50,req) IS NOT NULL
 OR public.reality_funded_discovery_step_v1('read',own,inv,dep,appr,cap_sha,eid,ev,p||jsonb_build_object('ppf_context_sha256',req)) IS NOT NULL
 THEN RAISE EXCEPTION 'substituted context admitted'; END IF;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp() WHERE owner_id=own;
 IF public.reality_exact_work_member_context_permit_v1('preflight',cap,trial,own,dep,eid,ev,snap,claim,NULL,req,NULL,50,pin) IS NOT NULL
 OR EXISTS(SELECT FROM reality_internal.isolate_work_batch_funded_call_v1) THEN RAISE EXCEPTION 'revoked consent admitted or spent'; END IF;
END $exercise$;
