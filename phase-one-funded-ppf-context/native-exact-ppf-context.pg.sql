\set ON_ERROR_STOP on
CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role;
CREATE SCHEMA reality_internal;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean LANGUAGE sql AS 'SELECT true';
CREATE TABLE reality_internal.isolate_work_backlog_batch_consent_v1(owner_id uuid,inventory_sha256 text,deployment_id text,
 approval_receipt_sha256 text,expires_at timestamptz,revoked_at timestamptz,trial_id uuid,capability_sha256 text);
CREATE TABLE reality_internal.external_business_observation_outbox_v1(owner_id uuid,event_id uuid PRIMARY KEY,
 evidence_receipt_sha256 text,source_provider text,source_ref text,provider_revision_sha256 text,observation text,known_at timestamptz);
CREATE TABLE reality_internal.external_universe_inquiry_v1(event_id uuid PRIMARY KEY,claim_id uuid,claim_until timestamptz,
 snapshot_sha256 text,receipt jsonb,exact_evidence_checkpoint jsonb,fresh_read_observation jsonb);
CREATE TABLE reality_internal.external_universe_verdict_reconsideration_v1(decision_event_id uuid);
CREATE TABLE reality_internal.external_outcome_verdict_correction_v1(owner_id uuid,prior_verifier_receipt_sha256 text);
CREATE TABLE reality_internal.isolate_work_batch_funded_call_v1(trial_id uuid,event_id uuid);
CREATE TABLE reality_internal.fixture_scope(event_id uuid PRIMARY KEY,owner_id uuid,evidence text,
 scope_id uuid,scope_revision text,grant_activated_at timestamptz,expires_at timestamptz);
CREATE TABLE reality_internal.fixture_experience(owner_id uuid,scope_id uuid,scope_revision text,known_at timestamptz,item jsonb);
CREATE TABLE reality_internal.fixture_offer(owner_id uuid,event_id uuid,evidence text,until_at timestamptz,value jsonb);
CREATE FUNCTION public.reality_read_current_funded_work_wake_v1(uuid,text,text,text,text,text)
RETURNS jsonb LANGUAGE sql AS $fn$
 SELECT jsonb_build_object('status','CURRENT_FUNDED_WORK_WAKE','trial_id',trial_id,'execution_authorized',false)
 FROM reality_internal.isolate_work_backlog_batch_consent_v1 c
 WHERE (c.owner_id,c.inventory_sha256,c.deployment_id,c.approval_receipt_sha256,c.capability_sha256)=($1,$2,$3,$4,$5)
 AND revoked_at IS NULL AND expires_at>clock_timestamp()
$fn$;
CREATE FUNCTION reality_internal.read_isolate_backlog_member_scope_v1(uuid,text,text,text,uuid,text,uuid)
RETURNS jsonb LANGUAGE sql AS $fn$
 SELECT jsonb_build_object('status','CURRENT_BACKLOG_MEMBER_SCOPE','original_event_id',$5,'evidence_receipt_sha256',$6)
 FROM reality_internal.fixture_scope r WHERE (r.owner_id,r.event_id,r.evidence)=($1,$5,$6) AND r.expires_at>clock_timestamp()
$fn$;
CREATE FUNCTION reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamptz)
RETURNS text LANGUAGE sql AS $fn$
 SELECT observation FROM reality_internal.external_business_observation_outbox_v1 a
 WHERE (a.event_id,a.owner_id,a.source_ref,a.provider_revision_sha256,a.known_at)=($1,$2,$3,$4,$5)
$fn$;
CREATE FUNCTION reality_internal.read_external_observation_source_scope_v1(uuid,uuid,text)
RETURNS TABLE(scope_id uuid,scope_revision text,grant_activated_at timestamptz,expires_at timestamptz) LANGUAGE sql AS $fn$
 SELECT f.scope_id,f.scope_revision,f.grant_activated_at,f.expires_at FROM reality_internal.fixture_scope f
 WHERE (f.event_id,f.owner_id,f.evidence)=($1,$2,$3) AND f.expires_at>clock_timestamp()
$fn$;
CREATE FUNCTION reality_internal.read_ppf_verified_experiences_v1(uuid,timestamptz,uuid,text,uuid,text,text)
RETURNS jsonb LANGUAGE sql AS $fn$
 SELECT coalesce(jsonb_agg(f.item ORDER BY f.known_at DESC),'[]'::jsonb)
 FROM reality_internal.fixture_experience f
 WHERE (f.owner_id,f.scope_id,f.scope_revision)=($1,$3,$4) AND f.known_at<=$2 AND $7='reality-employee-work'
$fn$;
CREATE FUNCTION reality_internal.read_ppf_inquiry_forecast_offer_v1(uuid,uuid,text)
RETURNS jsonb LANGUAGE sql AS $fn$
 SELECT f.value FROM reality_internal.fixture_offer f
 WHERE (f.owner_id,f.event_id,f.evidence)=($1,$2,$3) AND f.until_at>clock_timestamp()
$fn$;
CREATE FUNCTION reality_internal.ppf_experience_basis_v1(p_items jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $fn$
 SELECT CASE WHEN p_items<>'[]'::jsonb THEN 'sha256:'||encode(sha256(convert_to(p_items::text,'UTF8')),'hex') END
$fn$;
\ir isolate-exact-ppf-context-reader.draft.sql
DO $test$
DECLARE own uuid:=gen_random_uuid(); scope_key uuid:=gen_random_uuid(); another_scope uuid:=gen_random_uuid();
 cur uuid:=gen_random_uuid(); old_event uuid:=gen_random_uuid(); trial uuid:=gen_random_uuid(); claim uuid:=gen_random_uuid();
 dpl text:='dpl_FundedContextFixture'; inv text:='sha256:'||repeat('1',64); appr text:='sha256:'||repeat('2',64);
 cap text:='sha256:'||repeat('3',64); ev text:='sha256:'||repeat('4',64); old_ev text:='sha256:'||repeat('5',64);
 snap text:='sha256:'||repeat('6',64); stamp text:='sha256:'||encode(sha256(convert_to('[]','UTF8')),'hex');
 check_receipt text:='sha256:'||repeat('7',64); decision text:='sha256:'||repeat('8',64);
 at_time timestamptz:=clock_timestamp(); expiry timestamptz:=at_time+interval '1 hour';
 anchor_time timestamptz:=at_time-interval '5 min'; prior_time timestamptz:=at_time-interval '20 min';
 verified_time timestamptz:=at_time-interval '10 min'; source_ref text:='provider:reality-employee-work:fixture';
 c jsonb; readback jsonb; pin text;
BEGIN
 IF reality_internal.fence_funded_work_exact_ppf_context_v1('prepare',own,inv,dpl,appr,cap,cur,ev,claim,snap,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'unapproved context projection'; END IF;
 INSERT INTO reality_internal.isolate_work_backlog_batch_consent_v1 VALUES(own,inv,dpl,appr,expiry,NULL,trial,cap);
 INSERT INTO reality_internal.fixture_scope VALUES(cur,own,ev,scope_key,'one',prior_time,expiry),(old_event,own,old_ev,another_scope,'one',prior_time,expiry);
 INSERT INTO reality_internal.external_business_observation_outbox_v1 VALUES
 (own,cur,ev,'reality-employee-work',source_ref,ev,'current',anchor_time),
 (own,old_event,old_ev,'reality-employee-work',source_ref,old_ev,'prior',prior_time);
 INSERT INTO reality_internal.external_universe_inquiry_v1 VALUES
 (cur,claim,expiry,snap,NULL,jsonb_build_object('status','UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED',
 'evidence_receipt_sha256',ev,'snapshot_sha256',snap),NULL),
 (old_event,gen_random_uuid(),expiry,snap,jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED',
  'decision_receipt_sha256',decision,'experience_basis_sha256',stamp,
  'recorded_at',prior_time+interval '5 minutes','decision',jsonb_build_object('findings',jsonb_build_array(jsonb_build_object('claim','old uncertainty')))),NULL,NULL);
 INSERT INTO reality_internal.fixture_experience VALUES
 (own,scope_key,'one',verified_time,jsonb_build_object('verification',jsonb_build_object('receipt_sha256',check_receipt))),
 (gen_random_uuid(),scope_key,'one',verified_time,'{"verification":{"receipt_sha256":"wrong owner"}}'),
 (own,another_scope,'one',verified_time,'{"verification":{"receipt_sha256":"wrong scope"}}'),
 (own,scope_key,'one',at_time,'{"verification":{"receipt_sha256":"late"}}');
 c:=reality_internal.read_funded_work_exact_ppf_context_v1(own,inv,dpl,appr,cap,cur,ev,claim,snap);
 IF c->'prior_findings' IS DISTINCT FROM 'null'::jsonb OR c->'forecast_offer' IS DISTINCT FROM 'null'::jsonb
 OR jsonb_array_length(c->'external_experiences') IS DISTINCT FROM 1
 THEN RAISE EXCEPTION 'wrong scope, late lesson or absent forecast handling failed'; END IF;
 UPDATE reality_internal.fixture_scope SET scope_id=scope_key WHERE event_id=old_event;
 INSERT INTO reality_internal.fixture_offer VALUES(own,cur,ev,expiry,jsonb_build_object('offer_ref',check_receipt,
  'evidence_id','evidence_1','outcome_claim','current','available_until',expiry,'execution_authorized',false));
 c:=reality_internal.fence_funded_work_exact_ppf_context_v1('prepare',own,inv,dpl,appr,cap,cur,ev,claim,snap,NULL);
 pin:=c->>'context_sha256';
 IF pin IS NULL OR c#>>'{forecast_offer,offer_ref}' IS DISTINCT FROM check_receipt
 OR c#>>'{prior_findings,decision_receipt_sha256}' IS DISTINCT FROM decision THEN RAISE EXCEPTION 'exact native pin failed'; END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET fresh_read_observation='{"observation":"committed scoped follow-up"}' WHERE event_id=cur;
 readback:=reality_internal.fence_funded_work_exact_ppf_context_v1('check',own,inv,dpl,appr,cap,cur,ev,claim,snap,pin);
 IF readback IS DISTINCT FROM c
 OR reality_internal.fence_funded_work_exact_ppf_context_v1('check',own,inv,dpl,appr,cap,cur,ev,claim,old_ev,pin) IS NOT NULL
 THEN RAISE EXCEPTION 'follow-up rebased previously sealed history or approved different snapshot'; END IF;
 INSERT INTO reality_internal.external_outcome_verdict_correction_v1 VALUES(own,check_receipt);
 IF reality_internal.fence_funded_work_exact_ppf_context_v1('check',own,inv,dpl,appr,cap,cur,ev,claim,snap,pin) IS NOT NULL
 OR reality_internal.fence_funded_work_exact_ppf_context_v1('prepare',own,inv,dpl,appr,cap,cur,ev,claim,snap,NULL) IS NOT NULL
 OR (SELECT exact_evidence_checkpoint->>'funded_ppf_context_sha256' FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=cur)
    IS DISTINCT FROM pin THEN RAISE EXCEPTION 'withdrawal did not preserve old basis and hold'; END IF;
 DELETE FROM reality_internal.external_outcome_verdict_correction_v1;
 UPDATE reality_internal.fixture_offer SET until_at=at_time;
 IF reality_internal.fence_funded_work_exact_ppf_context_v1('check',own,inv,dpl,appr,cap,cur,ev,claim,snap,pin) IS NOT NULL
 THEN RAISE EXCEPTION 'expired offer opened a different context'; END IF;
 UPDATE reality_internal.external_universe_inquiry_v1 SET exact_evidence_checkpoint=exact_evidence_checkpoint-'funded_ppf_context_sha256'
 WHERE event_id=cur;
 INSERT INTO reality_internal.isolate_work_batch_funded_call_v1 VALUES(trial,cur);
 IF reality_internal.fence_funded_work_exact_ppf_context_v1('prepare',own,inv,dpl,appr,cap,cur,ev,claim,snap,NULL) IS NOT NULL
 THEN RAISE EXCEPTION 'legacy paid request silently acquired a new context'; END IF;
 UPDATE reality_internal.isolate_work_backlog_batch_consent_v1 SET revoked_at=at_time;
 IF reality_internal.read_funded_work_exact_ppf_context_v1(own,inv,dpl,appr,cap,cur,ev,claim,snap) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked approval regained old context'; END IF;
END $test$;
