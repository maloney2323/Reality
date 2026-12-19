\ir ../sql/reality-isolated-employee-source-admission-v1.sql
CREATE TEMP TABLE employee_test_http_requests(notice jsonb);
CREATE OR REPLACE FUNCTION reality_internal.ppf_employee_delivery_secret_v1(p_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $fixture$
 SELECT jsonb_build_object('seed',repeat('b',64),'preview_bypass','fixture-preview');
$fixture$;
CREATE OR REPLACE FUNCTION reality_internal.ppf_queue_employee_ingress_v1(p_origin text,p_notice jsonb,p_capability text,p_bypass text)
RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path='' AS $fixture$
BEGIN
 IF $3 IS DISTINCT FROM encode(sha256(convert_to(
   'reality-employee-work:'||repeat('b',64)||':'||($2->>'event_id'),'UTF8')),'hex')
 THEN RAISE EXCEPTION 'emitted ingress is not bound to this event'; END IF;
 INSERT INTO pg_temp.employee_test_http_requests VALUES($2);
 RETURN true;
END $fixture$;

DO $test$
DECLARE
 own uuid:=gen_random_uuid(); second_owner uuid:=gen_random_uuid(); parent uuid:=gen_random_uuid();
 t timestamptz:=clock_timestamp(); activation timestamptz:=t-interval '1 hour'; expires timestamptz:=t+interval '1 hour';
 src text:='qualification:employee-upstream:1'; locator text; grant_receipt text:='sha256:'||repeat('9',64);
 rev text:='sha256:'||repeat('a',64); event uuid; current_notice jsonb; cap text;
BEGIN
 locator:='provider:reality-employee-work:'||encode(sha256(convert_to(src,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at)
 VALUES(own,true,activation,expires),(second_owner,true,activation,expires);
 INSERT INTO reality_internal.employee_discovery_observations_v1
 (owner_id,source_identity,employee,source_family,source_ref,evidence_sha256,title,
  disposition,source_observed_at,first_discovered_at,last_scan_id)
 VALUES(own,src,'Morgan','GITHUB_ISSUE','fixture:saved:record',rev,'Existing finding',
      'NEEDS_CURRENT_VALIDATION',t-interval '3 minutes',t-interval '4 minutes',gen_random_uuid()),
       (second_owner,src,'Morgan','GITHUB_ISSUE','fixture:saved:record',rev,'Foreign finding',
      'NEEDS_CURRENT_VALIDATION',t-interval '3 minutes',t-interval '4 minutes',gen_random_uuid());
 IF EXISTS(SELECT 1 FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id IN (own,second_owner))
 THEN RAISE EXCEPTION 'model delegation was improperly treated as source consent'; END IF;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(
    event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
    evidence_receipt_sha256,known_at,observation)
 VALUES(parent,grant_receipt,'reality-employee-work',own,locator,grant_receipt,grant_receipt,t,'Existing proof enrollment fixture');
 INSERT INTO reality_internal.external_observation_source_scope_v1(
    event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
    grant_activated_at,expires_at,employee_refresh_vault_key_id,employee_refresh_preview_origin)
 VALUES(parent,own,'reality-employee-work',locator,grant_receipt,gen_random_uuid(),rev,activation,expires,
        gen_random_uuid(),'https://qualification-employee-scope.vercel.app');
 UPDATE reality_internal.employee_discovery_observations_v1
 SET evidence_sha256=grant_receipt,source_observed_at=t,last_scan_id=gen_random_uuid() WHERE owner_id=own;
 IF EXISTS(SELECT 1 FROM pg_temp.employee_test_http_requests)
 THEN RAISE EXCEPTION 'unchanged whole scan created a new wake'; END IF;
 BEGIN
  UPDATE reality_internal.employee_discovery_observations_v1 SET title='Rolled back material' WHERE owner_id=own;
  RAISE EXCEPTION 'test rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'test rollback' THEN RAISE; END IF;
 END;
 IF EXISTS(SELECT 1 FROM pg_temp.employee_test_http_requests)
 THEN RAISE EXCEPTION 'rolled back employee save produced a wake'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title='Material change worth examining' WHERE owner_id=own;
 SELECT notice INTO STRICT current_notice FROM pg_temp.employee_test_http_requests;
 event:=(current_notice->>'event_id')::uuid;
 cap:=encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||event::text,'UTF8')),'hex');
 IF NOT EXISTS(SELECT 1 FROM reality_internal.external_observation_source_scope_v1 s
  JOIN reality_internal.external_business_observation_outbox_v1 e USING(event_id)
  WHERE s.event_id=event AND s.employee_parent_event_id=parent
   AND s.evidence_receipt_sha256=current_notice->>'evidence_receipt_sha256'
   AND e.observation::jsonb->>'title'='Material change worth examining' AND e.published_at IS NULL)
 THEN RAISE EXCEPTION 'saved employee material was not bound to its original pending notice'; END IF;
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'publish',current_notice)->>'status'
  IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PENDING'
 THEN RAISE EXCEPTION 'produced event was not recognized by exact publisher'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET last_scan_id=gen_random_uuid() WHERE owner_id=own;
 IF (SELECT count(*) FROM pg_temp.employee_test_http_requests WHERE notice=current_notice)<>2
 THEN RAISE EXCEPTION 'unchanged retry did not reuse exact pending notice'; END IF;
 PERFORM public.reality_isolated_exact_employee_publication_v1(cap,rev,'ack',current_notice);
 UPDATE reality_internal.employee_discovery_observations_v1 SET last_scan_id=gen_random_uuid() WHERE owner_id=own;
 IF (SELECT count(*) FROM pg_temp.employee_test_http_requests)<>2
 THEN RAISE EXCEPTION 'confirmed notification was resubmitted'; END IF;
 UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=parent;
 IF public.reality_isolate_exact_release_observation_v1(cap,rev,'claim',current_notice) IS NOT NULL
 THEN RAISE EXCEPTION 'parent grant revocation did not fence the derived event'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title='No permission for this revision'
 WHERE owner_id IN (own,second_owner);
 IF (SELECT count(*) FROM pg_temp.employee_test_http_requests)<>2
 THEN RAISE EXCEPTION 'revoked or foreign source generated a new event'; END IF;
END $test$;
