\set ON_ERROR_STOP on
\ir ../phase-one-work-verifier-runtime/native-investigation-before-verification.pg.sql
-- Use the same columns and overlapping-live-lease exclusion as the real
-- existing meter; no provider or real funds exist in this disposable test.
CREATE TABLE reality_internal.isolate_ppf_openai_trial_v1(
 trial_id uuid PRIMARY KEY,owner_id uuid,deployment_id text,capability_sha256 text,
 approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz,
 reserved_microusd integer DEFAULT 0,reserved_calls integer DEFAULT 0,
 exact_employee_checkpoint_id uuid,exact_employee_reasoning_approval_sha256 text,
 reserved_input_tokens integer DEFAULT 0,reserved_output_tokens integer DEFAULT 0,
 EXCLUDE USING gist (tstzrange(approved_at,expires_at,'[)') WITH &&) WHERE (revoked_at IS NULL)
);
CREATE TABLE reality_internal.isolate_work_historical_exact_exchange_v1(
 owner_id uuid,inventory_sha256 text,deployment_id text,member_sha256 text,approval_sha256 text,archive_sha256 text,
 request jsonb,signed_receipt_sha256 text,result jsonb,PRIMARY KEY(owner_id,inventory_sha256,deployment_id,member_sha256));
CREATE TABLE reality_internal.isolate_github_trial_owner_reviews_v1(
 trial_id uuid PRIMARY KEY,owner_id uuid,deployment_id text,approval_receipt_sha256 text,
 approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_employee_evidence_consent_v1(
 checkpoint_id uuid PRIMARY KEY,owner_id uuid,deployment_id text,withdrawn_at timestamptz,
 approved_at timestamptz,model_trial_id uuid,model_approved_at timestamptz,model_approval_receipt_sha256 text,
 approval_receipt_sha256 text,expires_at timestamptz);
\ir native-funded-work-batch.draft.sql
\ir original-trial-owner-guard.fixture.sql
CREATE TRIGGER exact_installed_trial_guard
 BEFORE INSERT OR UPDATE ON reality_internal.isolate_ppf_openai_trial_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.enforce_isolate_github_trial_owner_binding_v1();
\ir funded-owner-consent-binding.draft.sql
\ir ../phase-one-work-transport/archive/sql/read-funded-work-collective-snapshot.draft.sql
\ir hosted-overlay/sql/funded-work-approval-worker-handoff.draft.sql
\ir hosted-overlay/sql/funded-work-member-continuation.draft.sql
-- Stage the exact existing optional-read columns in this combined fixture.
ALTER TABLE reality_internal.external_business_observation_outbox_v1 ADD COLUMN IF NOT EXISTS effective_at timestamptz;
ALTER TABLE reality_internal.external_universe_inquiry_v1 ADD COLUMN IF NOT EXISTS selected_read_sha256 text,
 ADD COLUMN IF NOT EXISTS fresh_read_id uuid, ADD COLUMN IF NOT EXISTS fresh_read_observation jsonb;
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(p_event uuid,p_owner uuid,p_ref text,p_revision text,p_known timestamptz)
RETURNS text LANGUAGE sql AS 'SELECT observation FROM reality_internal.external_business_observation_outbox_v1
 WHERE (event_id,owner_id,source_ref,provider_revision_sha256,known_at)=($1,$2,$3,$4,$5)';
CREATE FUNCTION public.reality_read_owner_external_universe_advisories_v1(p_owner_id uuid) RETURNS jsonb LANGUAGE sql AS $fixture$
 SELECT jsonb_build_object('coverage','CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY','items',coalesce(jsonb_agg(d.receipt),'[]'::jsonb))
 FROM reality_internal.external_business_observation_outbox_v1 a JOIN reality_internal.external_universe_inquiry_v1 d ON d.event_id=a.event_id
 CROSS JOIN (SELECT NULL::uuid AS owner_id) g
 WHERE a.owner_id=p_owner_id AND CASE WHEN a.source_provider='github-work' THEN false ELSE g.owner_id IS NOT NULL END
$fixture$;
\ir hosted-overlay/sql/funded-work-discovery-ports.draft.sql
CREATE FUNCTION pg_temp.h_dummy() RETURNS text LANGUAGE sql AS 'SELECT ''sha256:''||repeat(''f'',64)';
BEGIN;
-- The existing archive/source suite covers exact owner binding. Supply one
-- isolated source-scope adapter fixture here to exercise native continuation.
CREATE OR REPLACE FUNCTION reality_internal.read_isolate_backlog_member_scope_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text,p_event uuid,p_receipt text,p_verifier_target uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE sql AS $fixture$
 SELECT jsonb_build_object('status','CURRENT_BACKLOG_MEMBER_SCOPE','original_event_id',p_event,
  'evidence_receipt_sha256',p_receipt,'member_sha256','sha256:'||encode(sha256(convert_to('orig-1','UTF8')),'hex'))
 WHERE p_receipt='sha256:'||repeat('f',64) AND p_verifier_target IS NULL
$fixture$;
DO $test$
DECLARE own uuid:=gen_random_uuid(); qkey uuid:=gen_random_uuid(); dkey uuid:=gen_random_uuid(); hkey uuid:=gen_random_uuid();
 inv text:='sha256:'||repeat('1',64); m text:='sha256:'||repeat('2',64); sc text:='sha256:'||repeat('3',64);
 qr text:='sha256:'||repeat('4',64); dr text:='sha256:'||repeat('5',64); hr text:='sha256:'||repeat('6',64);
 session_hash text:='sha256:'||repeat('7',64); t timestamptz:=clock_timestamp()-interval '1 minute';
 ends timestamptz:=clock_timestamp()+interval '8 minutes'; r text; review jsonb; approval jsonb; app text;
 dep text:='dpl_FundedWorkFixture'; origin text:='https://reality-funded-fixture.vercel.app';
 secret text:=repeat('a',64); cap_hash text; fixture_archive text:='sha256:'||repeat('b',64);
 model_request text:='sha256:'||repeat('c',64); snapshot jsonb; s text; model_reply jsonb:='{"status":"completed","id":"resp_fixture"}';
 attempt uuid:=gen_random_uuid(); trial uuid; advisory jsonb; event0 uuid:=gen_random_uuid(); claim0 uuid:=gen_random_uuid(); continuation jsonb; probe jsonb; opt jsonb; input jsonb; fresh jsonb; saved jsonb; dt text; prior_legacy uuid:=gen_random_uuid();
BEGIN
 cap_hash:='sha256:'||encode(sha256(convert_to(secret,'UTF8')),'hex');
 r:='sha256:'||encode(sha256(convert_to(concat_ws(chr(10),'reality-work-investigation-readiness-v2',
  own::text,inv,dep,m,qr,dr,hr),'UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_backlog_baseline_v1 VALUES(own,inv,m,128,93,'[]'::jsonb,t);
 INSERT INTO reality_internal.isolate_work_backlog_batch_binding_v1 VALUES(own,inv,m,dep,r,t,ends,NULL);
 INSERT INTO reality_internal.isolate_work_transport_probe_v1(nonce,owner_id,deployment_id,preview_origin,
  vault_key_id,opened_at,expires_epoch,launched_at,confirmed_at,receipt_sha256)
 VALUES(gen_random_uuid(),own,dep,origin,qkey,t,floor(extract(epoch FROM t))::bigint+240,t,t,qr);
 INSERT INTO reality_internal.isolate_work_batch_transport_proof_v1(owner_id,inventory_sha256,deployment_id,manifest_sha256,
  readiness_sha256,scope_revision,preview_origin,vault_key_id,receipt_sha256,transport_mode,verified_at,expires_at)
 VALUES(own,inv,dep,m,r,sc,origin,qkey,qr,'PREVIEW_NATIVE_QUEUE',t,ends);
 INSERT INTO reality_internal.isolate_work_archive_donor_binding_v1 VALUES(own,inv,dep,m,sc,gen_random_uuid(),dkey,ends,NULL);
 INSERT INTO reality_internal.isolate_work_archive_bridge_request_v1(owner_id,inventory_sha256,deployment_id,phase,manifest_sha256,
  source_scope_sha256,key_id,nonce,expires,verified_response_sha256,verified_at,capability_expires_at)
 SELECT own,inv,dep,'challenge',m,sc,key_id,gen_random_uuid(),floor(extract(epoch FROM t))::bigint+120,dr,t,ends
 FROM reality_internal.isolate_work_archive_donor_binding_v1 WHERE owner_id=own;
 INSERT INTO reality_internal.isolate_work_historical_receipt_capability_v1 VALUES(own,inv,dep,m,hkey,ends,NULL,t,hr);
 review:=public.reality_isolate_work_batch_funded_consent_v1(own,dep,session_hash,'prepare',100,NULL,cap_hash);
 IF review->>'status' IS DISTINCT FROM 'WORK_BATCH_FUNDED_REVIEW_READY'
 OR review->'model_spend_authorized' IS DISTINCT FROM 'false'::jsonb
 OR review->'cap_cents' IS DISTINCT FROM '100'::jsonb OR review->'finding_count' IS DISTINCT FROM '128'::jsonb
 OR review->>'currency' IS DISTINCT FROM 'USD'
 OR public.reality_read_current_funded_work_wake_v1(own,inv,dep,NULL,cap_hash,review->>'approval_fingerprint') IS NOT NULL
 OR EXISTS(SELECT FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE owner_id=own)
 THEN RAISE EXCEPTION 'cap review is not exact or it created a trial early'; END IF;
 IF public.reality_isolate_work_batch_funded_consent_v1(own,dep,session_hash,'approve',101,review->>'approval_fingerprint',cap_hash) IS NOT NULL
 THEN RAISE EXCEPTION 'cap switch accepted'; END IF;
 -- The live guard must still reject a naked lease and require legacy consent.
 BEGIN
  INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at)
  VALUES(gen_random_uuid(),own,dep,cap_hash,t,ends);
  RAISE SQLSTATE 'P7999';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'Exact active GitHub trial owner consent required' THEN RAISE; END IF;
 END;
 INSERT INTO reality_internal.isolate_github_trial_owner_reviews_v1
 VALUES(prior_legacy,own,dep,pg_temp.h_dummy(),t,ends,NULL);
 INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at)
 VALUES(prior_legacy,own,dep,pg_temp.h_dummy(),t,ends);
 UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET reserved_microusd=123,reserved_calls=1 WHERE trial_id=prior_legacy;
 IF public.reality_isolate_work_batch_funded_consent_v1(own,dep,session_hash,'approve',100,review->>'approval_fingerprint',cap_hash) IS NOT NULL
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1 WHERE owner_id=own)
 THEN RAISE EXCEPTION 'legacy overlapping budget reused or consent did not roll back'; END IF;
 UPDATE reality_internal.isolate_ppf_openai_trial_v1 SET revoked_at=clock_timestamp() WHERE trial_id=prior_legacy;
 approval:=public.reality_isolate_work_batch_funded_consent_v1(own,dep,session_hash,'approve',100,review->>'approval_fingerprint',cap_hash);
 app:=approval->>'approval_receipt_sha256'; trial:=(approval->>'trial_id')::uuid;
 IF app IS NULL OR trial IS NULL OR approval->'cap_cents' IS DISTINCT FROM '100'::jsonb
 OR public.reality_isolate_work_batch_funded_consent_v1(own,dep,session_hash,'approve',100,review->>'approval_fingerprint',cap_hash) IS DISTINCT FROM approval
 THEN RAISE EXCEPTION 'funded approval did not save exactly once'; END IF;
 IF public.reality_read_current_funded_work_wake_v1(own,inv,dep,NULL,cap_hash,review->>'approval_fingerprint')
      ->>'approval_receipt_sha256' IS DISTINCT FROM app
 OR public.reality_read_current_funded_work_wake_v1(own,inv,dep,app,cap_hash,NULL)->>'trial_id' IS DISTINCT FROM trial::text
 OR public.reality_read_current_funded_work_wake_v1(own,inv,dep,app,pg_temp.h_dummy(),NULL) IS NOT NULL
 OR public.reality_read_current_funded_work_wake_v1(own,inv,'dpl_FixtureWrong',app,cap_hash,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'exact prearmed approval did not resolve or admitted wrong scope'; END IF;
 IF public.reality_read_funded_work_collective_snapshot_v1(own,inv,dep,app,cap_hash) IS NOT NULL
 THEN RAISE EXCEPTION 'missing archive or history was fabricated'; END IF;
 -- Archive, resolver and dispatch have independent real native tests above;
 -- only this budget fixture inserts their durable receipts without network.
 INSERT INTO reality_internal.isolate_work_exact_archive_receipt_v1
 SELECT own,inv,dep,app,m,pg_temp.h_dummy(),fixture_archive,
  jsonb_agg(jsonb_build_object('source_identity','orig-'||i,'evidence_sha256',pg_temp.h_dummy(),'title','fixture '||i,
  'disposition',CASE WHEN i<=125 THEN 'NEEDS_CURRENT_VALIDATION' ELSE 'SETTLED_NO_REPLAY' END,
  'source_family','GITHUB_ISSUE','first_discovered_at',t,'source_ref','https://github.com/maloney2323/Reality/issues/'||i) ORDER BY i),65,t FROM generate_series(1,128)i;
 INSERT INTO reality_internal.isolate_work_archive_dispatch_receipt_v1 VALUES(fixture_archive,'sha256:'||repeat('d',64),t);
 INSERT INTO reality_internal.isolate_work_historical_exact_exchange_v1
 SELECT own,inv,dep,'sha256:'||encode(sha256(convert_to('orig-'||i,'UTF8')),'hex'),app,fixture_archive,
  '{}'::jsonb,pg_temp.h_dummy(),jsonb_build_object('status','HISTORICAL_RECEIPT_HOLD',
   'job_readiness_verified',false,'execution_authorized',false) FROM generate_series(126,128)i;
 snapshot:=public.reality_read_funded_work_collective_snapshot_v1(own,inv,dep,app,cap_hash);
 s:=snapshot->>'snapshot_sha256';
 IF s IS NULL OR jsonb_array_length(snapshot->'members') IS DISTINCT FROM 128 THEN RAISE EXCEPTION 'collective snapshot absent'; END IF;
 advisory:=jsonb_build_object('status','COLLECTIVE_INDEX_ADVISORY_UNVERIFIED','resolved_originals',0,
  'execution_authorized',false,'job_readiness_verified',false,'advisory',jsonb_build_object('mode','suggest','inquiry_questions',jsonb_build_array(
   jsonb_build_object('question','Did the source change?','distinguishes','old versus current','why_now','decision open',
    'evidence_ids',jsonb_build_array('evidence_1')))),'snapshot_sha256',s,
  'packet_sha256',pg_temp.h_dummy(),'signal_receipt','{"execution_authorized":false,"semantic_accuracy_verified":false}'::jsonb);
 IF public.reality_record_collective_work_advisory_v1(own,inv,dep,app,cap_hash,advisory) IS NOT NULL
 THEN RAISE EXCEPTION 'advisory accepted without a stored provider reply'; END IF;
 IF public.reality_exact_work_batch_model_permit_v1('preflight',secret,trial,own,dep,NULL,fixture_archive,pg_temp.h_dummy(),trial,NULL,model_request,NULL,100,NULL) IS NOT NULL
 OR public.reality_exact_work_batch_model_permit_v1('reserve',secret,trial,own,dep,NULL,fixture_archive,s,trial,attempt,model_request,2500000,4500,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'snapshot substitution or cap overshoot admitted'; END IF;
 probe:=public.reality_exact_work_batch_model_permit_v1('reserve',secret,trial,own,dep,NULL,fixture_archive,s,trial,attempt,model_request,100,100,NULL);
 IF probe->>'status' IS DISTINCT FROM 'WORK_BATCH_MODEL_CALL_RESERVED'
 OR public.reality_exact_work_batch_model_permit_v1('preflight',secret,trial,own,dep,NULL,fixture_archive,s,trial,NULL,model_request,NULL,100,NULL)->>'status'
 IS DISTINCT FROM 'WORK_BATCH_MODEL_REPLY_UNCERTAIN' THEN RAISE EXCEPTION 'uncertain provider reply could be duplicated'; END IF;
 IF public.reality_exact_work_batch_model_permit_v1('record',secret,trial,own,dep,NULL,fixture_archive,s,trial,attempt,model_request,100,100,model_reply)->>'status'
 IS DISTINCT FROM 'WORK_BATCH_MODEL_RESPONSE_SAVED'
 OR public.reality_exact_work_batch_model_permit_v1('preflight',secret,trial,own,dep,NULL,fixture_archive,s,trial,NULL,model_request,NULL,100,NULL)->'response'
 IS DISTINCT FROM model_reply OR (SELECT reserved_microusd FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE trial_id=prior_legacy)<>123
 THEN RAISE EXCEPTION 'saved reply lost or legacy meter modified'; END IF;
 IF public.reality_record_collective_work_advisory_v1(own,inv,dep,app,cap_hash,advisory)->>'status'
  IS DISTINCT FROM 'COLLECTIVE_ADVISORY_DURABLY_SAVED'
 OR public.reality_record_collective_work_advisory_v1(own,inv,dep,app,cap_hash,advisory)->>'status'
  IS DISTINCT FROM 'COLLECTIVE_ADVISORY_DURABLY_SAVED'
 OR public.reality_record_collective_work_advisory_v1(own,inv,dep,app,cap_hash,advisory||'{"resolved_originals":1}'::jsonb) IS NOT NULL
 THEN RAISE EXCEPTION 'advisory save did not recover exactly or accepted a resolution'; END IF;
 INSERT INTO reality_internal.external_universe_inquiry_v1(event_id,claim_id,claim_until,snapshot_sha256,exact_evidence_checkpoint)
 VALUES(event0,claim0,t,s,jsonb_build_object('status','UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED',
  'evidence_receipt_sha256',pg_temp.h_dummy(),'snapshot_sha256',s));
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,owner_id,evidence_receipt_sha256,source_ref,source_provider,published_at,known_at,provider_revision_sha256,observation)
 VALUES(event0,own,pg_temp.h_dummy(),'provider:reality-employee-work:fixture','reality-employee-work',t,t,pg_temp.h_dummy(),'This archived statement is only a fixture.');
 INSERT INTO reality_internal.external_observation_source_scope_v1(event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,
  scope_id,scope_revision,grant_activated_at,expires_at)
 VALUES(event0,own,'reality-employee-work','provider:reality-employee-work:fixture',pg_temp.h_dummy(),gen_random_uuid(),sc,t,ends);
 INSERT INTO reality_internal.archived_work_event_approval_v1(event_id,owner_id,inventory_sha256,deployment_id,approval_receipt_sha256)
 VALUES(event0,own,inv,dep,app);
 continuation:=public.reality_claim_funded_work_member_continuation_v1(own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy());
 IF continuation->>'claim_id' IS DISTINCT FROM claim0::text OR continuation->>'trial_id' IS DISTINCT FROM trial::text
 OR continuation->'new_source_access_authorized' IS DISTINCT FROM 'false'::jsonb
 OR continuation->'collective_questions'->0->>'question' IS DISTINCT FROM 'Did the source change?'
 THEN RAISE EXCEPTION 'exact funded continuation did not preserve first question and claim'; END IF;
 IF public.reality_claim_funded_work_member_continuation_v1(own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy())
  IS DISTINCT FROM continuation THEN RAISE EXCEPTION 'duplicate changed claim or deadline'; END IF;

 IF public.reality_read_funded_discovery_event_scope_v1(own,event0,pg_temp.h_dummy(),dep,cap_hash)->>'owner_id' IS DISTINCT FROM own::text
 OR public.reality_funded_discovery_step_v1('claim',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),'{}')->>'claim_id' IS DISTINCT FROM claim0::text
 OR public.reality_read_funded_discovery_event_scope_v1(own,event0,pg_temp.h_dummy(),'dpl_WrongFixture',cap_hash) IS NOT NULL
 THEN RAISE EXCEPTION 'discovery exact event scope rejected good case or accepted wrong deployment'; END IF;
 input:=jsonb_build_object('claim_id',claim0,'snapshot_sha256',s);
 opt:=public.reality_funded_discovery_step_v1('read',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),input)->'authorized_read_options'->0;
 IF opt->>'id' IS DISTINCT FROM 'read_1' OR public.reality_funded_discovery_step_v1('access',
  own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),input) IS NOT NULL
 THEN RAISE EXCEPTION 'unselected or missing exact fresh read'; END IF;
 input:=input||jsonb_build_object('evidence_option_id',opt->>'id','evidence_option_sha256',opt->>'basis_sha256');
 fresh:=public.reality_funded_discovery_step_v1('access',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),input);
 IF fresh->>'source_url' IS DISTINCT FROM 'https://github.com/maloney2323/Reality/issues/1'
 OR fresh->>'read_id' IS NULL THEN RAISE EXCEPTION 'exact archive locator was not selected'; END IF;
 IF public.reality_funded_discovery_step_v1('read',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),input)->>'status'
 IS DISTINCT FROM 'UNIVERSE_FRESH_READ_REQUIRED' THEN RAISE EXCEPTION 'unsaved live data was read'; END IF;
 saved:=public.reality_funded_discovery_step_v1('commit',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),input||
  jsonb_build_object('read_id',fresh->>'read_id','remote',jsonb_build_object(
   'source_url',fresh->>'source_url','provider_proof_sha256',pg_temp.h_dummy(),'checked_at',clock_timestamp(),
   'effective_at',t,'observation','This current fixture uses a separate source read.')));
 IF saved->>'status' IS DISTINCT FROM 'FUNDED_DISCOVERY_SOURCE_RECORDED'
 OR public.reality_funded_discovery_step_v1('read',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),input)
 ->'selected_observation'->>'observation_receipt_sha256' IS DISTINCT FROM saved->>'observation_receipt_sha256'
 THEN RAISE EXCEPTION 'current follow-up was not durably recovered'; END IF;
 dt:='{"mode":"defer","reason":"No intervention justified by evidence.","evidence_ids":["evidence_1"],"findings":[]}';
 input:=input||jsonb_build_object('basis_sha256',pg_temp.h_dummy(),'decision_text',dt,
  'decision_sha256','sha256:'||encode(sha256(convert_to(dt,'UTF8')),'hex'),
  'advisory_signal',jsonb_build_object('intake_packet','rsp:'||repeat('1',32),'output_packet','rsp:'||repeat('2',32),
   'intake_transformation','tr:'||repeat('1',32),'output_transformation','tr:'||repeat('2',32),
   'output_sha256','sha256:'||encode(sha256(convert_to(to_json(dt)::text,'UTF8')),'hex')));
 IF public.reality_funded_discovery_step_v1('record',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),input)
 IS NOT NULL THEN RAISE EXCEPTION 'unmetered member advisory was saved'; END IF;
 attempt:=gen_random_uuid();
 IF public.reality_exact_work_batch_model_permit_v1('reserve',secret,trial,own,dep,event0,pg_temp.h_dummy(),s,claim0,attempt,model_request,100,100,NULL)->>'status'
 IS DISTINCT FROM 'WORK_BATCH_MODEL_CALL_RESERVED' THEN RAISE EXCEPTION 'same batch could not meter the member'; END IF;
 IF public.reality_exact_work_batch_model_permit_v1('record',secret,trial,own,dep,event0,pg_temp.h_dummy(),s,claim0,attempt,model_request,100,100,model_reply)->>'status'
 IS DISTINCT FROM 'WORK_BATCH_MODEL_RESPONSE_SAVED' THEN RAISE EXCEPTION 'meter did not save the member reply'; END IF;
 saved:=public.reality_funded_discovery_step_v1('record',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),input);
 IF saved->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
 OR saved->'independently_verified' IS DISTINCT FROM 'false'::jsonb
 OR public.reality_funded_discovery_step_v1('claim',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),'{}')->'receipt' IS DISTINCT FROM saved
 OR (public.reality_read_owner_external_universe_advisories_v1(own)->'items'->0) IS DISTINCT FROM saved
 OR jsonb_array_length(public.reality_read_owner_external_universe_advisories_v1(gen_random_uuid())->'items')<>0
 OR EXISTS(SELECT FROM reality_internal.external_outcome_source_allowance_v1 WHERE owner_id=own)
 THEN RAISE EXCEPTION 'recorded discovery depended on verifier, lost receipt, or widened scope'; END IF;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=clock_timestamp() WHERE owner_id=own;
 IF public.reality_read_current_funded_work_wake_v1(own,inv,dep,app,cap_hash,NULL) IS NOT NULL
 OR public.reality_record_collective_work_advisory_v1(own,inv,dep,app,cap_hash,advisory) IS NOT NULL
 OR public.reality_claim_funded_work_member_continuation_v1(own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy()) IS NOT NULL
 OR public.reality_funded_discovery_step_v1('claim',own,inv,dep,app,cap_hash,event0,pg_temp.h_dummy(),'{}') IS NOT NULL
 OR jsonb_array_length(public.reality_read_owner_external_universe_advisories_v1(own)->'items')<>0
 THEN RAISE EXCEPTION 'revoked consent could continue'; END IF;
END $test$;
ROLLBACK;
