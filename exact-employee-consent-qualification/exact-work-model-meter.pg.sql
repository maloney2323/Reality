\set ON_ERROR_STOP on
CREATE SCHEMA reality_internal;
CREATE TABLE reality_internal.employee_discovery_observations_v1 (
 owner_id uuid,source_identity text,employee text,source_family text,source_ref text,evidence_sha256 text,
 title text,disposition text,source_observed_at timestamptz,first_discovered_at timestamptz,last_reconciled_at timestamptz,
 last_scan_id uuid,qualified_job_created boolean NOT NULL DEFAULT false,shift_authorized boolean NOT NULL DEFAULT false,
 installation_authorized boolean NOT NULL DEFAULT false,production_changed boolean NOT NULL DEFAULT false,PRIMARY KEY(owner_id,source_identity));
CREATE TABLE reality_internal.external_business_observation_outbox_v1 (
 event_id uuid PRIMARY KEY,intake_wake_sha256 text,source_provider text,owner_id uuid,source_ref text,provider_revision_sha256 text,
 evidence_receipt_sha256 text,effective_at timestamptz,known_at timestamptz,observation text,published_at timestamptz,
 UNIQUE(owner_id,source_ref,provider_revision_sha256));
CREATE TABLE reality_internal.external_observation_source_scope_v1 (
 event_id uuid PRIMARY KEY,owner_id uuid,source_system text,source_ref text,evidence_receipt_sha256 text,scope_id uuid,
 scope_revision text,grant_activated_at timestamptz,expires_at timestamptz,revoked_at timestamptz,
 release_delivery_capability_sha256 text,business_delivery_capability_sha256 text,employee_refresh_vault_key_id uuid,employee_refresh_preview_origin text,employee_parent_event_id uuid);
CREATE TABLE reality_internal.owner_routine_delegations_v1 (
 owner_id uuid,scope text,enabled boolean,activated_at timestamptz,expires_at timestamptz);
CREATE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(uuid) RETURNS jsonb LANGUAGE sql AS
 'SELECT jsonb_build_object(''seed'',repeat(''b'',64),''preview_bypass'',''fixture-preview'')';
CREATE TEMP TABLE employee_notices (receipt jsonb);
CREATE FUNCTION reality_internal.ppf_queue_employee_ingress_v1(p_origin text,p_notice jsonb,p_capability text,p_bypass text)
RETURNS boolean LANGUAGE plpgsql AS $only_fixture$
BEGIN
 IF p_capability IS DISTINCT FROM encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||
   (p_notice->>'event_id'),'UTF8')),'hex') THEN RAISE EXCEPTION 'CAPABILITY_NOT_BOUND_TO_EVENT'; END IF;
 INSERT INTO pg_temp.employee_notices VALUES(p_notice);
 RETURN false; -- Simulated lost first send: don't acknowledge the outbox here.
END $only_fixture$;
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
\ir installed-employee-definitions.sql
\ir ../sql/reality-isolate-exact-employee-evidence-consent-v1.sql

CREATE TABLE reality_internal.external_universe_inquiry_v1 (
 event_id uuid PRIMARY KEY,claim_id uuid,claim_until timestamptz,snapshot_sha256 text,receipt jsonb,offered_event_id uuid,
 selected_read_sha256 text,offer_fresh_read boolean,fresh_read_id uuid,fresh_read_observation jsonb,source_scope_id uuid,
 source_scope_revision text,grant_activated_at timestamptz,basis_verifier_receipts text[],provider_handoff jsonb,github_review_hold jsonb);
\ir installed-universe-inquiry-definitions.sql
\ir ../sql/reality-isolate-exact-employee-universe-checkpoint-v1.sql

CREATE TABLE reality_internal.isolate_ppf_openai_trial_v1 (
 trial_id uuid UNIQUE,owner_id uuid,deployment_id text,singleton boolean DEFAULT true,capability_sha256 text,
 approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz,reserved_microusd integer DEFAULT 0,
 reserved_calls integer DEFAULT 0,reserved_input_tokens integer DEFAULT 0,reserved_output_tokens integer DEFAULT 0);
CREATE TABLE reality_internal.isolate_ppf_openai_trial_calls_v1 (
 trial_id uuid,attempt_id uuid,lane text,request_sha256 text,input_tokens integer,max_output_tokens integer,
 reserved_microusd integer,PRIMARY KEY(trial_id,attempt_id));
CREATE TABLE reality_internal.isolate_github_trial_owner_reviews_v1 (
 trial_id uuid,owner_id uuid,deployment_id text,startup_capture_id uuid,approved_at timestamptz,approval_receipt_sha256 text,
 startup_requested_at timestamptz,expires_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_github_evidence_capture_intents_v1 (
 capture_id uuid,trial_id uuid,owner_id uuid,event_id uuid,delegation_activated_at timestamptz,
 scope_id uuid,scope_revision text,repository_id text,allowed_from timestamptz,expires_at timestamptz,revoked_at timestamptz);
\ir installed-existing-model-meter.sql
\ir ../sql/reality-isolate-exact-employee-model-meter-v1.sql
CREATE OR REPLACE FUNCTION reality_internal.read_exact_employee_model_event_v1(p_capability text,p_trial uuid,p_owner uuid,p_deployment text)
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $bound$
DECLARE
 t reality_internal.isolate_ppf_openai_trial_v1%ROWTYPE;
 c reality_internal.isolate_employee_evidence_consent_v1%ROWTYPE;
 a reality_internal.external_business_observation_outbox_v1%ROWTYPE;
 s record;
 at_time timestamptz;
BEGIN
 IF coalesce(p_capability,'') !~ '^[a-f0-9]{64}$' THEN RAISE NOTICE 'meter guard 1'; RETURN NULL; END IF;
 SELECT * INTO t FROM reality_internal.isolate_ppf_openai_trial_v1 WHERE trial_id=p_trial AND owner_id=p_owner
  AND deployment_id=p_deployment AND exact_employee_checkpoint_id IS NOT NULL AND revoked_at IS NULL
  AND capability_sha256='sha256:'||encode(sha256(convert_to(p_capability,'UTF8')),'hex');
 IF NOT FOUND THEN RAISE NOTICE 'meter guard 2'; RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.isolate_employee_evidence_consent_v1
 WHERE checkpoint_id=t.exact_employee_checkpoint_id AND owner_id=p_owner AND deployment_id=p_deployment;
 IF NOT FOUND THEN RAISE NOTICE 'meter guard 3'; RETURN NULL; END IF;
 SELECT * INTO s FROM reality_internal.read_external_observation_source_scope_v1(c.evidence_event_id,p_owner,c.evidence_receipt_sha256);
 IF NOT FOUND THEN RAISE NOTICE 'meter guard 4'; RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.isolate_employee_evidence_consent_v1 WHERE checkpoint_id=c.checkpoint_id
  AND approved_at=s.grant_activated_at AND scope_id=s.scope_id AND scope_revision=s.scope_revision AND withdrawn_at IS NULL
  AND approved_session_sha256 IS NOT NULL AND approval_receipt_sha256 IS NOT NULL FOR SHARE NOWAIT;
 IF NOT FOUND THEN RAISE NOTICE 'meter guard 5'; RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=c.evidence_event_id
  AND owner_id=p_owner AND source_provider='reality-employee-work' AND provider_revision_sha256=c.source_revision
  AND evidence_receipt_sha256=c.evidence_receipt_sha256;
 IF NOT FOUND OR a.observation IS NULL OR a.observation IS DISTINCT FROM
  reality_internal.read_ppf_exact_employee_evidence_v1(a.event_id,p_owner,a.source_ref,a.provider_revision_sha256,a.known_at)
 THEN RAISE NOTICE 'meter guard 6'; RETURN NULL; END IF;
 at_time:=clock_timestamp();
 IF t.approved_at<c.approved_at OR t.approved_at>at_time OR least(t.expires_at,c.expires_at,s.expires_at)<=at_time
  OR t.expires_at>least(c.expires_at,s.expires_at) OR t.exact_employee_reasoning_approval_sha256=c.approval_receipt_sha256
 THEN RAISE NOTICE 'meter guard 7'; RETURN NULL; END IF;
 IF NOT EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1 u WHERE u.event_id=a.event_id
  AND u.source_scope_id=c.scope_id AND u.source_scope_revision=c.scope_revision AND u.grant_activated_at=c.approved_at
  AND u.exact_reasoning_trial_id=t.trial_id AND u.exact_evidence_checkpoint->>'checkpoint_id'=c.checkpoint_id::text
  AND u.exact_evidence_checkpoint->>'evidence_receipt_sha256'=c.evidence_receipt_sha256
  AND u.exact_evidence_checkpoint#>>'{intake_signal,raw_content_digest}'=
    'sha256:'||encode(sha256(convert_to(to_json(a.observation)::text,'UTF8')),'hex')) THEN RAISE NOTICE 'meter guard 8'; RETURN NULL; END IF;
 RETURN a.event_id;
END $bound$;


DO $proof$
DECLARE
 own uuid:=gen_random_uuid(); other uuid:=gen_random_uuid();
 ev uuid:=gen_random_uuid(); stage_id uuid:=gen_random_uuid(); scope_id uuid:=gen_random_uuid(); t timestamptz:=clock_timestamp();
 case_identity text:='github:issue:188'; issue text:='https://github.com/maloney2323/Reality/issues/188';
 dep text:='dpl_ExactPreviewFixture'; sess text:='sha256:'||repeat('1',64); evidence text:='sha256:'||repeat('5',64);
 scope_rev text:='sha256:'||repeat('9',64); ref text;
 trial uuid:=gen_random_uuid(); attempt_one uuid:=gen_random_uuid(); attempt_two uuid:=gen_random_uuid();
 budgetcap text:=repeat('c',64); h_one text:='sha256:'||repeat('1',64); h_two text:='sha256:'||repeat('2',64);
 provider_reply jsonb; reserved jsonb; approval_time timestamptz;
 claim jsonb; current_evidence jsonb; read_request jsonb; record_request jsonb; checkpoint jsonb;
 material text; expected jsonb; approved jsonb; n jsonb; cap text; outcome jsonb; original_at timestamptz:='2026-11-17T01:23:04.157791Z';
BEGIN
 INSERT INTO reality_internal.employee_discovery_observations_v1
 (owner_id,source_identity,employee,source_family,source_ref,evidence_sha256,title,disposition,source_observed_at,first_discovered_at,last_scan_id)
 VALUES(own,case_identity,'Quinn','GITHUB_ISSUE',issue,evidence,'Receipt verification capability gap',
  'NEEDS_CURRENT_VALIDATION',t-interval '1 hour',original_at,gen_random_uuid());
 SELECT reality_internal.ppf_employee_material_revision_v1(o) INTO material
 FROM reality_internal.employee_discovery_observations_v1 o WHERE owner_id=own;
 ref:='provider:reality-employee-work:'||encode(sha256(convert_to(case_identity,'UTF8')),'hex');
 INSERT INTO reality_internal.external_business_observation_outbox_v1
 (event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(ev,evidence,'reality-employee-work',own,ref,material,evidence,t,'');
 INSERT INTO reality_internal.isolate_employee_evidence_consent_v1
 (checkpoint_id,owner_id,deployment_id,source_identity,source_ref,source_revision,evidence_receipt_sha256,evidence_event_id,
  scope_id,scope_revision,preview_origin,transport_secret_id,transport_verified_until,paused_at,expires_at)
 VALUES(stage_id,own,dep,case_identity,issue,material,evidence,ev,scope_id,scope_rev,
  'https://qualification-employee-scope.vercel.app',gen_random_uuid(),t+interval '30 minutes',t,t+interval '20 minutes');
 expected:=public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'read',NULL);
 n:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',own,'event_id',ev,
  'source_ref',ref,'evidence_receipt_sha256',evidence);
 cap:=encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||ev::text,'UTF8')),'hex');
 IF expected->>'status' IS DISTINCT FROM 'PENDING'
  OR (expected->>'checkpoint_id')::uuid IS DISTINCT FROM stage_id
  OR public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',n) IS NOT NULL
  OR public.reality_isolate_employee_evidence_consent_v1(other,dep,sess,'approve',expected->>'fingerprint') IS NOT NULL
  OR public.reality_isolate_employee_evidence_consent_v1(own,'dpl_ForeignFixture000',sess,'approve',expected->>'fingerprint') IS NOT NULL
  OR public.reality_isolate_employee_evidence_consent_v1(own,dep,'sha256:'||repeat('2',64),'approve',expected->>'fingerprint') IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'claim',n) IS NOT NULL
  OR EXISTS(SELECT FROM reality_internal.external_observation_source_scope_v1)
 THEN RAISE EXCEPTION 'PENDING_OR_FOREIGN_APPROVAL_OPENED_SCOPE'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title='Changed evidence must be freshly reviewed'
  WHERE owner_id=own AND source_identity=case_identity;
 IF public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'approve',expected->>'fingerprint')->>'status'
   IS DISTINCT FROM 'STALE_EVIDENCE' OR EXISTS(SELECT FROM reality_internal.external_observation_source_scope_v1)
 THEN RAISE EXCEPTION 'STALE_REVISION_WAS_APPROVED'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title='Receipt verification capability gap'
  WHERE owner_id=own AND source_identity=case_identity;
 approved:=public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'approve',expected->>'fingerprint');
 IF approved->>'status' IS DISTINCT FROM 'APPROVED_EXACT_SOURCE_PENDING_PUBLICATION'
  OR (approved->>'checkpoint_id')::uuid IS DISTINCT FROM stage_id
  OR approved IS DISTINCT FROM public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'approve',expected->>'fingerprint')
  OR approved->'model_authorized' IS DISTINCT FROM 'false'::jsonb
  OR approved->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  OR EXISTS(SELECT FROM reality_internal.owner_routine_delegations_v1)
  OR EXISTS(SELECT FROM pg_temp.employee_notices)
  OR (SELECT count(*) FROM reality_internal.external_observation_source_scope_v1 WHERE event_id=ev
       AND employee_refresh_vault_key_id IS NULL AND employee_parent_event_id IS NULL)<>1
 THEN RAISE EXCEPTION 'APPROVAL_WIDENED_OR_RESTARTED_SCOPE'; END IF;
 outcome:=public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',n);
 IF outcome->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PENDING'
  OR outcome->'delivery' IS DISTINCT FROM n
  OR public.reality_isolated_exact_employee_publication_v1(repeat('f',64),scope_rev,'publish',n) IS NOT NULL
  OR (SELECT (observation::jsonb->>'first_discovered_at')::timestamptz FROM reality_internal.external_business_observation_outbox_v1
      WHERE event_id=ev) IS DISTINCT FROM original_at
 THEN RAISE EXCEPTION 'EXACT_APPROVAL_DID_NOT_RELEASE_SAME_SAVED_EVIDENCE'; END IF;
 PERFORM public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'ack',n);
 outcome:=public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',n);
 IF outcome->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PUBLISHED' OR outcome->'delivery' IS DISTINCT FROM n
 THEN RAISE EXCEPTION 'LOST_ACK_DID_NOT_RECOVER_ORIGINAL'; END IF;
 IF public.reality_isolate_exact_release_observation_v1(repeat('f',64),scope_rev,'claim',n) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(cap,'sha256:'||repeat('2',64),'claim',n) IS NOT NULL
 THEN RAISE EXCEPTION 'INCORRECT_SIGNED_BINDING_ACCEPTED'; END IF;
 claim:=public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'claim',n);
 IF claim->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_LEASED'
   OR claim->'model_inquiry_authorized' IS DISTINCT FROM 'false'::jsonb
   OR claim->>'checkpoint_id' IS DISTINCT FROM stage_id::text
   OR public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'claim',n)->>'status'
     IS DISTINCT FROM 'UNIVERSE_EXTERNAL_INQUIRY_BUSY'
 THEN RAISE EXCEPTION 'SIGNED_WORKER_CLAIM_DID_NOT_BIND_EXISTING_CHECKPOINT: %',claim; END IF;
 read_request:=n||jsonb_build_object('claim_id',claim->>'claim_id');
 current_evidence:=public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'read',read_request);
 IF current_evidence->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CURRENT'
  OR current_evidence->'model_inquiry_authorized' IS DISTINCT FROM 'false'::jsonb
  OR (current_evidence->>'observation')::jsonb->>'disposition' IS DISTINCT FROM 'NEEDS_CURRENT_VALIDATION'
  OR current_evidence->'authorized_read_options' IS DISTINCT FROM '[]'::jsonb THEN
  RAISE EXCEPTION 'EXACT_READ_DID_NOT_RETURN_AUTHORIZED_ORIGINAL: %',current_evidence; END IF;
 record_request:=read_request||jsonb_build_object('snapshot_sha256',current_evidence->>'snapshot_sha256',
  'intake_signal',jsonb_build_object('packet_id','rsp:'||repeat('1',32),'transformation_receipt_id','tr:'||repeat('2',32),
   'raw_content_digest','sha256:'||encode(sha256(convert_to(to_json(current_evidence->>'observation')::text,'UTF8')),'hex')));
 IF public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'record',record_request-'intake_signal') IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'record',
     jsonb_set(record_request,'{intake_signal,raw_content_digest}',to_jsonb('sha256:'||repeat('9',64)))) IS NOT NULL
 THEN RAISE EXCEPTION 'UNBOUND_EVIDENCE_INTAKE_ACCEPTED'; END IF;
 IF public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'record',
      record_request||jsonb_build_object('decision_text','{}')) IS NOT NULL
   OR public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'record',
      record_request||jsonb_build_object('snapshot_sha256','sha256:'||repeat('f',64))) IS NOT NULL
 THEN RAISE EXCEPTION 'EXACT_EVIDENCE_CHECKPOINT_ACCEPTED_WRONG_RECORD'; END IF;
 checkpoint:=public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'record',record_request);
 IF checkpoint->>'status' IS DISTINCT FROM 'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'
  OR checkpoint->>'reason' IS DISTINCT FROM 'EXACT_REASONING_AUTHORITY_MISSING'
  OR public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'claim',n) IS DISTINCT FROM checkpoint
  OR public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'record',record_request) IS DISTINCT FROM checkpoint
  OR EXISTS(SELECT FROM reality_internal.external_universe_inquiry_v1 WHERE receipt IS NOT NULL)
  OR EXISTS(SELECT FROM reality_internal.owner_routine_delegations_v1)
 THEN RAISE EXCEPTION 'CHECKPOINT_REPLAY_OR_BROADER_AUTHORITY: %',checkpoint; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title='New material since approval'
 WHERE owner_id=own AND source_identity=case_identity;
 IF public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'claim',n) IS NOT NULL
 THEN RAISE EXCEPTION 'STALE_REVISION_REUSED_CHECKPOINT'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title='Receipt verification capability gap'
 WHERE owner_id=own AND source_identity=case_identity;

 -- Native model-admission fixture only: the future signed approval and live
 -- claim are pre-staged here. This test cannot create either in the isolate.
 IF public.reality_isolate_reserve_ppf_openai_trial_v1(budgetcap,trial,own,dep,'universe',NULL,h_one,NULL,100) IS NOT NULL
 THEN RAISE EXCEPTION 'UNAPPROVED_MODEL_PREFLIGHT'; END IF;
 SELECT approved_at+interval '1 microsecond' INTO approval_time FROM reality_internal.isolate_employee_evidence_consent_v1 WHERE checkpoint_id=stage_id;
 INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at,
  reserved_microusd,reserved_calls,reserved_input_tokens,reserved_output_tokens)
 VALUES(gen_random_uuid(),own,dep,evidence,t-interval '25 minutes',t-interval '1 minute',900000,6,2000,2000);
 INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at,
  exact_employee_checkpoint_id,exact_employee_reasoning_approval_sha256)
 VALUES(trial,own,dep,'sha256:'||encode(sha256(convert_to(budgetcap,'UTF8')),'hex'),approval_time,t+interval '15 minutes',stage_id,evidence);
 UPDATE reality_internal.external_universe_inquiry_v1 SET exact_reasoning_trial_id=trial,
  claim_id=gen_random_uuid(),claim_until=clock_timestamp()+interval '1 minute',provider_handoff='{}'::jsonb WHERE event_id=ev;
 IF public.reality_isolate_reserve_ppf_openai_trial_v1(budgetcap,trial,other,dep,'universe',NULL,h_one,NULL,100) IS NOT NULL
  OR public.reality_isolate_reserve_ppf_openai_trial_v1(cap,trial,own,dep,'universe',NULL,h_one,NULL,100) IS NOT NULL
  OR public.reality_isolate_reserve_ppf_openai_trial_v1(budgetcap,trial,own,dep,'chat',NULL,h_one,NULL,100) IS NOT NULL
  OR public.reality_isolate_reserve_ppf_openai_trial_v1(budgetcap,trial,own,dep,'universe',NULL,h_one,NULL,100)->>'status'
   IS DISTINCT FROM 'TOKEN_COUNT_ONLY'
 THEN RAISE EXCEPTION 'EXACT_METER_BOUNDARY_FAILED; target=% preflight=%',
  reality_internal.read_exact_employee_model_event_v1(budgetcap,trial,own,dep),
  public.reality_isolate_reserve_ppf_openai_trial_v1(budgetcap,trial,own,dep,'universe',NULL,h_one,NULL,100); END IF;
 reserved:=public.reality_isolate_reserve_ppf_openai_trial_v1(budgetcap,trial,own,dep,'universe',attempt_one,h_one,100,100);
 IF reserved->>'status' IS DISTINCT FROM 'TRIAL_CALL_RESERVED' OR (reserved->>'total_reserved_microusd')::integer<>903030
  OR public.reality_isolate_reserve_ppf_openai_trial_v1(budgetcap,trial,own,dep,'universe',attempt_two,h_two,100,100) IS NOT NULL
 THEN RAISE EXCEPTION 'REASONING_RESERVATION_OR_UNCERTAIN_REPLAY_FAILED: %',reserved; END IF;
 provider_reply:=jsonb_build_object('id','resp_disposable','model','gpt-5.4-2026-03-05','status','completed','output','[]'::jsonb);
 IF public.reality_isolate_exact_employee_provider_checkpoint_v1(budgetcap,trial,own,dep,'provider_checkpoint_write',
   jsonb_build_object('request_sha256',h_one,'attempt_id',attempt_one,'state','COMPLETED','response',provider_reply))->>'state'
   IS DISTINCT FROM 'COMPLETED'
  OR public.reality_isolate_exact_employee_provider_checkpoint_v1(budgetcap,trial,own,dep,'provider_checkpoint_read',
   jsonb_build_object('request_sha256',h_one))->'response' IS DISTINCT FROM provider_reply
 THEN RAISE EXCEPTION 'PAYLOAD_NOT_REPLAYABLE_WITHOUT_PROVIDER'; END IF;
 reserved:=public.reality_isolate_reserve_ppf_openai_trial_v1(budgetcap,trial,own,dep,'universe',attempt_two,h_two,100,100);
 IF reserved->>'status' IS DISTINCT FROM 'TRIAL_CALL_RESERVED' OR (reserved->>'total_reserved_microusd')::integer<>906060
 THEN RAISE EXCEPTION 'FINAL_REVIEW_DID_NOT_SHARE_EXISTING_CAP: %',reserved; END IF;
 IF public.reality_isolate_reserve_ppf_openai_trial_v1(budgetcap,trial,own,dep,'universe',NULL,'sha256:'||repeat('3',64),NULL,100) IS NOT NULL
 THEN RAISE EXCEPTION 'EXISTING_CAP_WAS_RESET'; END IF;
 PERFORM public.reality_isolate_employee_evidence_consent_v1(own,dep,sess,'withdraw',expected->>'fingerprint');
 IF public.reality_isolate_exact_employee_provider_checkpoint_v1(budgetcap,trial,own,dep,'provider_checkpoint_read',
 jsonb_build_object('request_sha256',h_one)) IS NOT NULL THEN RAISE EXCEPTION 'WITHDRAWN_TRIAL_REPLAYED'; END IF;
 RAISE NOTICE 'PASS exact model and review shared meter, preexisting charges, blocked in-flight repeat, recorded response replay, and withdrawal';
 IF public.reality_isolated_exact_employee_publication_v1(cap,scope_rev,'publish',n) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'claim',n) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'read',read_request) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(cap,scope_rev,'record',record_request) IS NOT NULL
  OR (SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1)<>1
  OR EXISTS(SELECT FROM reality_internal.owner_routine_delegations_v1)
  OR has_function_privilege('authenticated','public.reality_isolate_employee_evidence_consent_v1(uuid,text,text,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'WITHDRAWAL_DID_NOT_FENCE_THE_ORIGINAL'; END IF;
 RAISE NOTICE 'PASS same exact event through approval, native publish, signed claim/read/record, redelivery and revocation; no decision or standing authority';
END $proof$;
