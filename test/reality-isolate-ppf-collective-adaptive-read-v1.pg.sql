\set ON_ERROR_STOP on
-- Run only in disposable native qualification after applying the exact installed
-- base. Each DO suite is isolated by the final rollback.
BEGIN;
\if :apply_collective_patch
\ir ../sql/reality-isolate-ppf-collective-adaptive-read-v1.sql
\endif
DO $test$
DECLARE
 own uuid:=gen_random_uuid(); foreign_owner uuid:=gen_random_uuid();
 sc uuid:=gen_random_uuid(); other_scope uuid:=gen_random_uuid();
 rev text:='sha256:'||repeat('a',64); anchor uuid; companion uuid; recent uuid; ev uuid;
 stamp timestamptz:=clock_timestamp(); activation timestamptz:=stamp-interval '1 hour';
 rec text; candidate text; ref text; source text; anchor_hash text; companion_hash text;
 notice jsonb; claim jsonb; packet jsonb; opt text; idx integer;
 raw text:='{"mode":"suggest","evidence_ids":["evidence_1","evidence_3"],"findings":[]}';
BEGIN
 INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at)
 VALUES (own,true,activation,stamp+interval '20 minutes'),(foreign_owner,true,activation,stamp+interval '20 minutes');
 FOR idx IN 1..6 LOOP
  ev:=gen_random_uuid();
  source:=(ARRAY['reality-work','reality-economics','reality-research','reality-work','reality-work','reality-work'])[idx];
  ref:='provider:'||source||':'||ev;
  rec:='sha256:'||encode(sha256(convert_to(ev::text,'UTF8')),'hex');
  candidate:='Synthetic authorized business evidence '||idx;
  INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,known_at,observation)
  VALUES(ev,rec,source,CASE WHEN idx=5 THEN foreign_owner ELSE own END,ref,rec,rec,
     stamp-((ARRAY[0,8,5,3,2,1])[idx]*interval '1 minute'),candidate);
  INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
    grant_activated_at,expires_at,revoked_at)
  VALUES(ev,CASE WHEN idx=5 THEN foreign_owner ELSE own END,source,ref,rec,
    CASE WHEN idx=4 THEN other_scope ELSE sc END,rev,activation,stamp+interval '20 minutes',
    CASE WHEN idx=6 THEN stamp END);
  IF idx=1 THEN
   anchor:=ev;anchor_hash:=rec;
   notice:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',own,'event_id',anchor,
    'evidence_receipt_sha256',rec,'source_ref',ref);
  ELSIF idx=2 THEN companion:=ev;companion_hash:=rec;
  ELSIF idx=3 THEN recent:=ev;
  END IF;
 END LOOP;
 claim:=reality_internal.external_universe_inquiry_v1('claim',notice);
 IF claim->>'status' IS DISTINCT FROM 'UNIVERSE_EVIDENCE_WAKE_LEASED'
   OR claim->>'follow_up_model_reserved' IS DISTINCT FROM 'true'
   OR (SELECT daily_reserved FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id=own) IS DISTINCT FROM 2
 THEN RAISE EXCEPTION 'one exact collective follow-up was not reserved under existing budget'; END IF;
 notice:=notice||jsonb_build_object('claim_id',claim->>'claim_id');
 packet:=reality_internal.external_universe_inquiry_v1('read',notice);
 opt:=packet#>>'{authorized_read_options,0,basis_sha256}';
 IF opt IS NULL OR jsonb_array_length(packet->'observations') IS DISTINCT FROM 2
  OR packet#>>'{observations,0,observation_receipt_sha256}' IS DISTINCT FROM anchor_hash
  OR packet#>>'{observations,1,source_ref}' IS DISTINCT FROM 'provider:reality-research:'||recent
  OR packet#>>'{authorized_read_options,0,source_ref}' IS DISTINCT FROM 'provider:reality-economics:'||companion
  OR packet?'selected_observation' OR packet->>'execution_authorized' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'collective option was not kept separate, exact, and read-only'; END IF;
 notice:=notice||jsonb_build_object('evidence_option_id','read_1','evidence_option_sha256',opt);
 packet:=reality_internal.external_universe_inquiry_v1('read',notice);
 IF packet#>>'{selected_observation,observation_receipt_sha256}' IS DISTINCT FROM companion_hash
    OR packet->>'selected_option_sha256' IS DISTINCT FROM opt
 THEN RAISE EXCEPTION 'selected companion did not return its original authorized receipt'; END IF;
 notice:=notice||jsonb_build_object('decision_text',raw,'decision_sha256',
    'sha256:'||encode(sha256(convert_to(raw,'UTF8')),'hex'),'basis_sha256',rev);
 BEGIN
  UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=companion;
  IF reality_internal.external_universe_inquiry_v1('record',notice) IS NOT NULL
  THEN RAISE EXCEPTION 'revoked companion advanced'; END IF;
  RAISE EXCEPTION 'synthetic revocation rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM IS DISTINCT FROM 'synthetic revocation rollback' THEN RAISE; END IF;
 END;
 packet:=reality_internal.external_universe_inquiry_v1('record',notice);
 IF packet->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
  OR packet->>'selected_evidence_receipt_sha256' IS DISTINCT FROM companion_hash
  OR (reality_internal.external_universe_inquiry_v1('claim',notice-'claim_id')->>'decision_receipt_sha256')
      IS DISTINCT FROM packet->>'decision_receipt_sha256'
 THEN RAISE EXCEPTION 'decision did not bind the exact receipt or duplicate delivery reran it'; END IF;
END $test$;
ROLLBACK;
