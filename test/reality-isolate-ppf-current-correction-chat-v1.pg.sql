\set ON_ERROR_STOP on
BEGIN;
DO $corr$
DECLARE
 owner uuid:=gen_random_uuid(); scope uuid:=gen_random_uuid();
 event uuid:=gen_random_uuid(); vgrant uuid:=gen_random_uuid();
 c uuid:=gen_random_uuid(); wake uuid;
 at timestamptz:=clock_timestamp(); activated timestamptz:=at-interval '30 minutes';
 expires timestamptz:=at+interval '30 minutes';
 rev text:='sha256:'||repeat('a',64); evidence text:='sha256:'||repeat('b',64);
 verdict text:='sha256:'||repeat('c',64); older text:='sha256:'||repeat('d',64);
 original text:='sha256:'||repeat('e',64); ref text:='provider:reality-work:correction-fixture';
 input jsonb; request jsonb; out jsonb; projected jsonb; historical jsonb;
 raw text:='{"mode":"suggest","reason":"Reconsider after independent contradiction","evidence_ids":["evidence_1"]}';
BEGIN
 INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at,max_daily_inquiries)
 VALUES(owner,true,activated,expires,2);
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,
  source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(event,evidence,'reality-work',owner,ref,rev,evidence,at-interval '3 minutes','Synthetic original observation');
 INSERT INTO reality_internal.external_observation_source_scope_v1(event_id,owner_id,source_system,
  source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at)
 VALUES(event,owner,'reality-work',ref,evidence,scope,rev,activated,expires);
 historical:=jsonb_build_object('status','UNIVERSE_WAKE_DECISION_RECORDED','owner_id',owner,
  'decision_receipt_sha256',original,'recorded_at',at-interval '2 minutes',
  'decision',jsonb_build_object('mode','suggest','evidence_ids',jsonb_build_array('evidence_1'),'findings',jsonb_build_array()));
 INSERT INTO reality_internal.external_universe_inquiry_v1(event_id,claim_id,claim_until,
  source_scope_id,source_scope_revision,grant_activated_at,basis_verifier_receipts,receipt)
 VALUES(event,gen_random_uuid(),at,scope,rev,activated,ARRAY[older],historical);
 INSERT INTO reality_internal.external_universe_verified_readback_v1(target_event_id,verifier_readback,external_observation)
 VALUES(event,jsonb_build_object('standing','CURRENT_VERIFIED'),'{}');
 INSERT INTO reality_internal.external_outcome_source_allowance_v1(source_grant_id,owner_id,
  target_observation_id,target_receipt_sha256,target_claim_sha256,source_system,source_ref,expires_at)
 VALUES(vgrant,owner,event,evidence,rev,'independent-test','provider:independent-test:outcome',expires);
 INSERT INTO reality_internal.external_outcome_verdict_correction_v1(correction_id,owner_id,target_event_id,
  source_grant_id,prior_verifier_receipt_sha256,receipt_sha256,proof,known_at)
 VALUES(c,owner,event,vgrant,older,verdict,jsonb_build_object('target_receipt_sha256',evidence,
  'target_claim_sha256',rev,'outcome_check','CONTRADICTS','verified_at',at),at);
 INSERT INTO reality_internal.external_universe_verdict_reconsideration_v1(correction_id,decision_event_id,
  decision_receipt_sha256,source_scope_id,source_scope_revision,grant_activated_at)
 VALUES(c,event,original,scope,rev,activated) RETURNING wake_id INTO wake;
 input:=jsonb_build_object('kind','VERIFIED_VERDICT_CORRECTION','event_id',wake,'affected_event_id',event,
  'owner_id',owner,'source_ref',ref,'evidence_receipt_sha256',verdict);
 IF (public.reality_read_owner_external_universe_advisories_v1(owner)->'items')<>'[]'::jsonb
 THEN RAISE EXCEPTION 'earlier statement survived independent contradiction'; END IF;
 out:=reality_internal.external_universe_verdict_wake_v1(owner,scope,rev,'claim',input);
 IF out->>'status' IS DISTINCT FROM 'UNIVERSE_EVIDENCE_WAKE_LEASED'
 THEN RAISE EXCEPTION 'correction claim was not isolated: %',out; END IF;
 input:=input||jsonb_build_object('claim_id',out->>'claim_id');
 out:=reality_internal.external_universe_verdict_wake_v1(owner,scope,rev,'read',input);
 IF out#>>'{observations,0,verdict_correction,disposition}' IS DISTINCT FROM 'DISPROVEN'
 THEN RAISE EXCEPTION 'independent correction did not reach the later inquiry: %',out; END IF;
 request:=input||jsonb_build_object('decision_text',raw,'decision_sha256',
  'sha256:'||encode(sha256(convert_to(raw,'UTF8')),'hex'),'basis_sha256',rev,
  'prior_advisory_receipt_sha256',original);
 IF reality_internal.external_universe_verdict_wake_v1(owner,scope,rev,'record',request) IS NOT NULL
 THEN RAISE EXCEPTION 'unsealed reconsideration consumed the decision'; END IF;
 request:=request||jsonb_build_object('advisory_signal',jsonb_build_object(
  'intake_packet','rsp:'||repeat('1',32),'output_packet','rsp:'||repeat('2',32),
  'intake_transformation','tr:'||repeat('3',32),'output_transformation','tr:'||repeat('4',32),
  'output_sha256','sha256:'||encode(sha256(convert_to(to_json(raw)::text,'UTF8')),'hex')));
 out:=reality_internal.external_universe_verdict_wake_v1(owner,scope,rev,'record',request);
 projected:=public.reality_read_owner_external_universe_advisories_v1(owner);
 IF out->>'status' IS DISTINCT FROM 'UNIVERSE_WAKE_DECISION_RECORDED'
  OR jsonb_array_length(projected->'items')<>1
  OR projected#>>'{items,0,decision_receipt_sha256}' IS DISTINCT FROM out->>'decision_receipt_sha256'
  OR projected#>>'{items,0,evidence_receipt_sha256}' IS DISTINCT FROM verdict
  OR reality_internal.external_universe_verdict_wake_v1(owner,scope,rev,'claim',input-'claim_id') IS DISTINCT FROM out
 THEN RAISE EXCEPTION 'sealed correction not recoverable through owner advisory: % %',out,projected; END IF;
 UPDATE reality_internal.external_outcome_source_allowance_v1 SET revoked_at=clock_timestamp()
  WHERE source_grant_id=vgrant;
 IF public.reality_read_owner_external_universe_advisories_v1(owner)->'items'<>'[]'::jsonb
  OR public.reality_read_owner_external_universe_advisories_v1(gen_random_uuid())->'items'<>'[]'::jsonb
  OR (SELECT receipt FROM reality_internal.external_universe_inquiry_v1 WHERE event_id=event) IS DISTINCT FROM historical
 THEN RAISE EXCEPTION 'revocation, owner isolation, or immutable history failed'; END IF;
END $corr$;
ROLLBACK;
