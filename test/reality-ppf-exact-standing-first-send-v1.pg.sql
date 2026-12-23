-- This file runs only inside the consolidated disposable psql transaction.
do $native$
declare
 own uuid:='7a100000-4801-4000-8000-000000000001'; eid uuid:=gen_random_uuid();
 eid_other uuid:=gen_random_uuid(); sc uuid:=gen_random_uuid(); wid uuid:=gen_random_uuid();
 row_claim uuid; row_claim_other uuid;
 scope_rev text:='sha256:'||repeat('9',64); receipt text:='sha256:'||repeat('8',64);
 alt_receipt text:='sha256:'||repeat('7',64);
 token text:=repeat('a',64); alt_token text:=repeat('b',64);
 source_ref text:='provider:inventory-receiving:standing:first-send';
 fp text; fp_other text; item jsonb; proposal jsonb; parent jsonb; arg jsonb;
 r jsonb; again jsonb; recover jsonb; commit_payload jsonb; prepared jsonb;
begin
 INSERT INTO reality_internal.external_business_observation_outbox_v1
  (event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES (eid,scope_rev,'inventory-receiving',own,source_ref,receipt,receipt,clock_timestamp(),'Original accepted fixture event.'),
        (eid_other,scope_rev,'inventory-receiving',own,source_ref,alt_receipt,alt_receipt,clock_timestamp(),'A distinct fixture event.');
 INSERT INTO reality_internal.external_observation_source_scope_v1
  (event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at,business_delivery_capability_sha256)
 VALUES (eid,own,'inventory-receiving',source_ref,receipt,sc,scope_rev,clock_timestamp()-interval '1 minute',
         clock_timestamp()+interval '10 minutes','sha256:'||encode(sha256(convert_to(token,'UTF8')),'hex')),
        (eid_other,own,'inventory-receiving',source_ref,alt_receipt,sc,scope_rev,clock_timestamp()-interval '1 minute',
         clock_timestamp()+interval '10 minutes','sha256:'||encode(sha256(convert_to(alt_token,'UTF8')),'hex'));
 EXECUTE 'SET LOCAL ROLE service_role';
 PERFORM public.reality_set_owner_routine_delegation_v1(own,true);
 item:=public.reality_read_owner_capability_gap_feed_v1(own)->'items'->0;
 fp:=encode(sha256(convert_to(item::text,'UTF8')),'hex');
 row_claim:=gen_random_uuid();
 item:=public.reality_read_owner_capability_gap_feed_v1(own)->'items'->1;
 fp_other:=encode(sha256(convert_to(item::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_capability_employee_schedule_v1
  (owner_id,capability_key,evidence_fingerprint,source_title,source_url,priority,capability_kind)
 VALUES(own,item->>'key',fp_other,item->>'title',item->>'source_url',1,'RESEARCH_OPPORTUNITY')
 RETURNING claim_id INTO row_claim_other;
 proposal:=jsonb_build_object('p_owner_id',own,'p_claim_id',row_claim,'p_evidence_fingerprint',fp,
  'p_function_id','fixture_investigator','p_employee','Investigator','p_reviewer_function_id','fixture_verified_reader',
  'p_reviewer','Reviewer','p_rationale','Fixture rationale with sufficient detail for the exact inquiry.',
  'p_scope','Fixture scope with no original customer job execution.',
  'p_test_requirement','Fixture independent test requirement for source observations.',
  'p_limitations','Fixture limits preserve uncertainty.','p_estimate_low',30,'p_estimate_high',60,'p_model_response_id','resp_fixture_atomic');
 parent:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',own,'event_id',eid,
  'source_ref',source_ref,'evidence_receipt_sha256',receipt);
 EXECUTE 'RESET ROLE';
 UPDATE reality_internal.external_observation_source_scope_v1
 SET standing_capability_claim_id=row_claim,standing_capability_evidence_fingerprint=fp
 WHERE event_id=eid;
 EXECUTE 'SET LOCAL ROLE service_role';
 IF public.reality_exact_standing_schedule_intent_v1('reserve_parent',parent||jsonb_build_object(
  'scope_revision','sha256:'||repeat('1',64)))->>'status'
    IS DISTINCT FROM 'NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE'
 OR public.reality_exact_standing_schedule_intent_v1('reserve_parent',parent||jsonb_build_object(
  'scope_revision',scope_rev,'event_id',eid_other,'evidence_receipt_sha256',alt_receipt))->>'status'
    IS DISTINCT FROM 'NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE'
 OR public.reality_exact_standing_schedule_intent_v1('reserve_parent',parent||jsonb_build_object(
  'scope_revision',scope_rev,'evidence_receipt_sha256',alt_receipt))->>'status'
    IS DISTINCT FROM 'NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE'
 THEN RAISE EXCEPTION 'wrong scope, unpinned original, or wrong receipt authorized a model pass'; END IF;
 EXECUTE 'RESET ROLE';
 UPDATE reality_internal.external_observation_source_scope_v1
 SET standing_capability_claim_id=row_claim_other,standing_capability_evidence_fingerprint=fp_other
 WHERE event_id=eid_other;
 EXECUTE 'SET LOCAL ROLE service_role';
 IF public.reality_exact_standing_schedule_intent_v1('reserve_parent',parent||jsonb_build_object(
  'scope_revision',scope_rev,'event_id',eid_other,'evidence_receipt_sha256',alt_receipt))->>'status'
    IS DISTINCT FROM 'NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE'
 OR (SELECT standing_parent_event_id FROM reality_internal.owner_capability_employee_schedule_v1
      WHERE claim_id=row_claim_other) IS NOT NULL
 THEN RAISE EXCEPTION 'an authorized exact source adopted a potentially in-flight legacy row'; END IF;
 r:=public.reality_exact_standing_schedule_intent_v1('reserve_parent',parent||jsonb_build_object('scope_revision',scope_rev));
 IF r->>'status' IS DISTINCT FROM 'STANDING_CAPABILITY_ROLE_TRIAGE_CLAIMED'
  OR r->>'claim_id' IS DISTINCT FROM row_claim::text OR r->>'model_triage_authorized' IS DISTINCT FROM 'true'
  OR r->>'evidence_fingerprint' IS DISTINCT FROM fp
  OR r->>'execution_authorized' IS DISTINCT FROM 'false'
  OR public.reality_exact_standing_schedule_intent_v1('reserve_parent',parent||jsonb_build_object('scope_revision',scope_rev))->>'status'
     IS DISTINCT FROM 'NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE'
 THEN RAISE EXCEPTION 'native source reservation substituted or repeated the exact model pass: %',r;END IF;
 IF (SELECT g.daily_reserved FROM reality_internal.owner_routine_delegations_v1 g WHERE g.owner_id=own)
     IS DISTINCT FROM 1
  OR (SELECT g.last_reserved_at FROM reality_internal.owner_routine_delegations_v1 g WHERE g.owner_id=own) IS NULL
 THEN RAISE EXCEPTION 'fresh triage, conflicting legacy claim, and retry should consume exactly one owner allowance'; END IF;
 IF public.reality_isolate_exact_release_observation_v1(token,scope_rev,'standing_recover',parent) IS NOT NULL THEN
  RAISE EXCEPTION 'pre-model reservation alone exposed a publishable intent';
 END IF;
 IF public.reality_exact_standing_schedule_intent_v1('stage', jsonb_build_object(
  'owner_id',own,'claim_id',row_claim,'evidence_fingerprint',fp,'proposal',proposal))->>'status'
  IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_INTENT_HELD'
 THEN RAISE EXCEPTION 'legacy stage could advance a parent-reserved claim'; END IF;
 arg:=parent||jsonb_build_object('proposal',proposal);
 r:=public.reality_exact_standing_schedule_intent_v1('stage_bound',arg);
 IF r->>'status' IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_PARENT_BOUND'
  OR r->>'execution_authorized' IS DISTINCT FROM 'false'
  OR (SELECT exact_event_id FROM reality_internal.owner_capability_employee_schedule_v1 WHERE claim_id=row_claim) IS NOT NULL
 THEN RAISE EXCEPTION 'native standing stage did not atomically bind the exact parent without advancing %',r; END IF;
 again:=public.reality_exact_standing_schedule_intent_v1('stage_bound',arg);
 IF r IS DISTINCT FROM again THEN RAISE EXCEPTION 'native standing stage did not recover same intent %',again; END IF;
 IF public.reality_exact_standing_schedule_intent_v1('stage_bound',arg||jsonb_build_object(
  'proposal',proposal||jsonb_build_object('p_claim_id',row_claim_other,'p_evidence_fingerprint',fp_other)))
    ->>'status' IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_INTENT_HELD'
  OR (SELECT exact_schedule_intent_id FROM reality_internal.owner_capability_employee_schedule_v1 WHERE claim_id=row_claim_other) IS NOT NULL
 THEN RAISE EXCEPTION 'parent collision left an orphan stage or rebound an admitted parent'; END IF;
 IF public.reality_exact_standing_schedule_intent_v1('stage_bound',arg||jsonb_build_object(
  'event_id',eid_other,'evidence_receipt_sha256',alt_receipt))->>'status' IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_INTENT_HELD'
 THEN RAISE EXCEPTION 'another valid parent took an existing inquiry'; END IF;
 recover:=public.reality_isolate_exact_release_observation_v1(token,scope_rev,'standing_recover',parent);
 IF recover->>'intent_id' IS DISTINCT FROM r->>'intent_id'
  OR recover->>'claim_id' IS DISTINCT FROM row_claim::text
  OR recover->>'parent_event_id' IS DISTINCT FROM eid::text
  OR public.reality_isolate_exact_release_observation_v1(token,scope_rev,'standing_recover',
    parent||jsonb_build_object('evidence_receipt_sha256',alt_receipt)) IS NOT NULL
 THEN RAISE EXCEPTION 'native parent lookup did not return only its own persisted intent: %',recover; END IF;
 commit_payload:=jsonb_build_object('owner_id',recover->'owner_id','claim_id',recover->'claim_id',
  'evidence_fingerprint',recover->'evidence_fingerprint','intent_id',recover->'intent_id');
 again:=public.reality_exact_standing_schedule_intent_v1('commit',commit_payload);
 IF again->>'status' IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_COMMITTED'
  OR again IS DISTINCT FROM public.reality_exact_standing_schedule_intent_v1('commit',commit_payload)
 THEN RAISE EXCEPTION 'native recovery did not commit and reconcile one exact inquiry: %',again; END IF;
 prepared:=public.reality_prepare_exact_standing_capability_inquiry_v1(own,row_claim,fp);
 IF prepared->>'event_id' IS DISTINCT FROM again->>'event_id'
  OR prepared->>'status' IS DISTINCT FROM 'EXACT_STANDING_INQUIRY_DELIVERY_READY'
 THEN RAISE EXCEPTION 'native standing recovery lost its exact inquiry identity'; END IF;
 EXECUTE 'RESET ROLE';
 UPDATE reality_internal.external_observation_source_scope_v1 ss
 SET standing_capability_claim_id=row_claim_other,standing_capability_evidence_fingerprint=fp_other WHERE ss.event_id=eid;
 EXECUTE 'SET LOCAL ROLE service_role';
 IF public.reality_isolate_exact_release_observation_v1(token,scope_rev,'standing_recover',parent) IS NOT NULL
  OR public.reality_exact_standing_schedule_intent_v1('commit',commit_payload)->>'status'
       IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_INTENT_HELD'
  OR public.reality_exact_standing_capability_inquiry_v1('claim',prepared||jsonb_build_object('worker_lease_id',wid))->>'status'
       IS DISTINCT FROM 'EXACT_STANDING_INQUIRY_HELD'
 THEN RAISE EXCEPTION 'same-revision pin replacement could advance original work'; END IF;
 EXECUTE 'RESET ROLE';
 UPDATE reality_internal.external_observation_source_scope_v1 s
 SET revoked_at=clock_timestamp(),standing_capability_claim_id=row_claim,
  standing_capability_evidence_fingerprint=fp WHERE s.event_id=eid;
 EXECUTE 'SET LOCAL ROLE service_role';
 IF public.reality_isolate_exact_release_observation_v1(token,scope_rev,'standing_recover',parent) IS NOT NULL
  OR public.reality_exact_standing_schedule_intent_v1('reserve_parent',parent||jsonb_build_object('scope_revision',scope_rev))->>'status'
       IS DISTINCT FROM 'NO_NEW_STANDING_CAPABILITY_REQUIRING_ROLE_TRIAGE'
  OR public.reality_exact_standing_schedule_intent_v1('commit',commit_payload)->>'status'
       IS DISTINCT FROM 'EXACT_STANDING_SCHEDULE_INTENT_HELD'
  OR public.reality_prepare_exact_standing_capability_inquiry_v1(own,row_claim,fp)->>'status'
       IS DISTINCT FROM 'EXACT_STANDING_INQUIRY_HELD'
  OR public.reality_exact_standing_capability_inquiry_v1('claim',prepared||jsonb_build_object('worker_lease_id',wid))->>'status'
       IS DISTINCT FROM 'EXACT_STANDING_INQUIRY_HELD'
  OR (SELECT exact_event_id::text FROM reality_internal.owner_capability_employee_schedule_v1 WHERE claim_id=row_claim)
       IS DISTINCT FROM prepared->>'event_id'
 THEN RAISE EXCEPTION 'a revoked native parent advanced work or lost exact history'; END IF;
 EXECUTE 'RESET ROLE';
end $native$;
\echo PostgreSQL verified atomic parent and intent, exact recovery, duplicate fencing and revoked continuation
