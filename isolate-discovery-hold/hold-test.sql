\set ON_ERROR_STOP on
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.external_universe_inquiry_v1(
 event_id uuid PRIMARY KEY, claim_id uuid, claim_until timestamptz, source_scope_id uuid, source_scope_revision text,
 grant_activated_at timestamptz, offered_event_id uuid, offer_fresh_read boolean DEFAULT false,
 fresh_read_id uuid, selected_read_sha256 text,fresh_read_observation jsonb, receipt jsonb, provider_handoff jsonb DEFAULT '{}'::jsonb);
CREATE TABLE reality_internal.external_business_observation_outbox_v1(
 event_id uuid PRIMARY KEY,owner_id uuid,source_ref text,source_provider text,evidence_receipt_sha256 text,published_at timestamptz);
CREATE TABLE reality_internal.isolate_github_evidence_capture_intents_v1(
 event_id uuid,capture_id uuid,trial_id uuid,owner_id uuid,scope_id uuid,scope_revision text,
 delegation_activated_at timestamptz,repository_id text,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_github_trial_owner_reviews_v1(
 trial_id uuid PRIMARY KEY, owner_id uuid,deployment_id text,startup_capture_id uuid,approval_receipt_sha256 text,
 approved_at timestamptz,approved_session_sha256 text,advisory_review_scope text,startup_requested_at timestamptz,revoked_at timestamptz);
CREATE TABLE reality_internal.isolate_ppf_openai_trial_v1(
 trial_id uuid PRIMARY KEY,owner_id uuid,deployment_id text,approved_at timestamptz,expires_at timestamptz,revoked_at timestamptz,reserved_calls integer);
CREATE TABLE reality_internal.isolate_ppf_openai_trial_calls_v1(trial_id uuid,attempt_id uuid,request_sha256 text,lane text);
\ir ../sql/reality-isolate-discovery-review-hold-v1.sql
CREATE FUNCTION pg_temp.id(x integer) RETURNS uuid LANGUAGE sql
 AS 'SELECT (''10000000-0000-4000-8000-''||lpad(x::text,12,''0''))::uuid';
CREATE FUNCTION pg_temp.checkpoint(c uuid,a uuid,at timestamptz,payload jsonb) RETURNS jsonb LANGUAGE sql AS $fixture$
 SELECT jsonb_build_object('claim_id',c,'attempt_id',a,'state','COMPLETED','recorded_at',at,
  'response',jsonb_build_object('model','gpt-5.4-2026-03-05','output',
    jsonb_build_array(jsonb_build_object('content',jsonb_build_array(jsonb_build_object('text',payload::text))))))
$fixture$;

DO $test$
DECLARE
 ev uuid:=pg_temp.id(1); person uuid:=pg_temp.id(2); trial uuid:=pg_temp.id(3); capture uuid:=pg_temp.id(4);
 claim uuid:=pg_temp.id(5); primary_attempt uuid:=pg_temp.id(6); review_attempt uuid:=pg_temp.id(7);
 first_key text:='sha256:'||repeat('a',64); second_key text:='sha256:'||repeat('b',64); rev text:='sha256:'||repeat('c',64);
 evidence text:='sha256:'||repeat('d',64); now_at timestamptz:=clock_timestamp(); body jsonb; reviews jsonb;
 primary_reply jsonb:='{"reason":"PRIVATE MODEL REASON fixture","evidence_ids":["evidence_1"],"materiality":{"significance":"NO_SUPPORTED_OPERATIONAL_IMPLICATION","findings":[]},"check_basis":{"mode":"defer","value":"NO_MATERIAL_CHANGE"}}';
 review_reply jsonb:='{"checks":null,"status":"UNCERTAIN","finding_index":null,"objection":"","evidence_ids":[]}';
BEGIN
 INSERT INTO reality_internal.isolate_github_trial_owner_reviews_v1 VALUES(trial,person,'fixture',capture,rev,
  now_at-interval '30 minutes',rev,'REVIEW_EXACT_CAPTURE_V1',now_at-interval '29 minutes',NULL);
 INSERT INTO reality_internal.isolate_ppf_openai_trial_v1 VALUES(trial,person,'fixture',now_at-interval '30 minutes',
  now_at-interval '1 minute',NULL,2);
 INSERT INTO reality_internal.isolate_github_evidence_capture_intents_v1 VALUES(ev,capture,trial,person,trial,rev,
  now_at-interval '30 minutes','1388852445',NULL);
 INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES(ev,person,
  'provider:github-work:maloney2323/Reality','github-work',evidence,now_at-interval '27 minutes');
 INSERT INTO reality_internal.external_universe_inquiry_v1(event_id,claim_id,claim_until,source_scope_id,
  source_scope_revision,grant_activated_at) VALUES(ev,claim,now_at-interval '25 minutes',trial,rev,now_at-interval '30 minutes');
 INSERT INTO reality_internal.isolate_ppf_openai_trial_calls_v1 VALUES(trial,primary_attempt,first_key,'universe'),
  (trial,review_attempt,second_key,'universe');
 UPDATE reality_internal.external_universe_inquiry_v1
  SET provider_handoff=jsonb_build_object(first_key,pg_temp.checkpoint(claim,primary_attempt,now_at-interval '27 minutes',primary_reply));
 IF EXISTS(SELECT 1 FROM reality_internal.external_universe_inquiry_v1 WHERE github_review_hold IS NOT NULL)
 THEN RAISE EXCEPTION 'A_PRIMARY_REPLY_IS_NOT_A_HOLD'; END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET offer_fresh_read=true,provider_handoff=provider_handoff||
  jsonb_build_object(second_key,pg_temp.checkpoint(claim,review_attempt,now_at-interval '26 minutes',review_reply));
 IF EXISTS(SELECT 1 FROM reality_internal.external_universe_inquiry_v1 WHERE github_review_hold IS NOT NULL)
 THEN RAISE EXCEPTION 'DO_NOT_TERMINALLY_HOLD_AN_ELIGIBLE_FOLLOW_UP'; END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET offer_fresh_read=false;
 -- Original hold reconstructed with no valid current lease or trial window.
 IF NOT reality_internal.record_isolate_github_review_hold_v1(ev)
 OR reality_internal.record_isolate_github_review_hold_v1(ev) THEN RAISE EXCEPTION 'HISTORICAL_BACKFILL_NOT_ONCE'; END IF;
 SELECT github_review_hold INTO body FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=ev AND receipt IS NULL;
 IF body->>'disposition' IS DISTINCT FROM 'NO_SUPPORTED_FINDING'
 OR body->>'primary_reason_private' IS DISTINCT FROM 'PRIVATE MODEL REASON fixture'
 OR body->>'review_status' IS DISTINCT FROM 'UNCERTAIN'
 OR body->>'evidence_receipt_sha256' IS DISTINCT FROM evidence
 OR body->>'independently_verified' IS DISTINCT FROM 'false'
 OR body->>'learning_recorded' IS DISTINCT FROM 'false'
 OR (SELECT sum(reserved_calls) FROM reality_internal.isolate_ppf_openai_trial_v1)<>2
 THEN RAISE EXCEPTION 'HOLD_LINEAGE_OR_FLAGS_INCORRECT'; END IF;
 reviews:=public.reality_read_owner_github_discovery_holds_v1(person)->'holds';
 IF jsonb_array_length(reviews)<>1 OR reviews::text LIKE '%PRIVATE MODEL REASON%'
 OR reviews::text LIKE '%primary_request_sha256%' OR reviews::text LIKE '%review_request_sha256%'
 OR public.reality_read_owner_github_discovery_holds_v1(pg_temp.id(99))->'holds'<>'[]'::jsonb
 THEN RAISE EXCEPTION 'PRIVATE_SOURCE_OR_MODEL_CONTENT_LEAK'; END IF;
 UPDATE reality_internal.isolate_github_trial_owner_reviews_v1 SET revoked_at=now_at WHERE trial_id=pg_temp.id(3);
 IF public.reality_read_owner_github_discovery_holds_v1(person)->'holds'<>'[]'::jsonb
 THEN RAISE EXCEPTION 'REVOKED_NOT_HIDDEN'; END IF;
 IF has_function_privilege('anon','public.reality_read_owner_github_discovery_holds_v1(uuid)','EXECUTE')
 OR has_function_privilege('authenticated','public.reality_read_owner_github_discovery_holds_v1(uuid)','EXECUTE')
 OR has_function_privilege('service_role','reality_internal.record_isolate_github_review_hold_v1(uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'UNSCOPED_RPC'; END IF;
 RAISE NOTICE 'PASS exact hold, private reasoning, no replay, prior reservations intact, authorization and withdrawal boundaries';
 -- A fresh uncertain checkpoint records automatically via the same path.
 UPDATE reality_internal.isolate_github_trial_owner_reviews_v1 SET revoked_at=NULL;
 UPDATE reality_internal.external_universe_inquiry_v1 SET github_review_hold=NULL,provider_handoff=provider_handoff-second_key;
 UPDATE reality_internal.external_universe_inquiry_v1 SET provider_handoff=provider_handoff||
  jsonb_build_object(second_key,pg_temp.checkpoint(claim,review_attempt,now_at-interval '26 minutes',review_reply));
 IF NOT EXISTS(SELECT 1 FROM reality_internal.external_universe_inquiry_v1 WHERE github_review_hold IS NOT NULL AND receipt IS NULL)
 THEN RAISE EXCEPTION 'CHECKPOINT_HOLD_NOT_AUTOMATIC'; END IF;
 RAISE NOTICE 'PASS future checkpoint atomically records hold without an advisory';
END $test$;
