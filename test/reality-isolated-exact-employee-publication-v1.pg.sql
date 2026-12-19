-- Included in the employee fixture transaction, not a source grant migration.
\ir ../sql/reality-isolated-exact-employee-publication-v1.sql
DO $test$
DECLARE
 employee reality_internal.employee_discovery_observations_v1;
 own uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid(); t timestamptz:=clock_timestamp();
 activated timestamptz:=t-interval '30 minutes'; expires timestamptz:=t+interval '10 minutes';
 locator text; rev text:='sha256:'||repeat('a',64); receipt text:='sha256:'||repeat('f',64);
 cap text; material text; notice jsonb; result jsonb;
BEGIN
 cap:=encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||ev::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at)
  VALUES(own,true,activated,expires);
 INSERT INTO reality_internal.employee_discovery_observations_v1
 (owner_id,source_identity,employee,source_family,source_ref,evidence_sha256,title,
  disposition,source_observed_at,first_discovered_at,last_scan_id)
 VALUES(own,'qualification:employee:publisher','Morgan','MARKET_ASSESSMENT',
 'fixture:market:publisher',receipt,'Independent corroboration is missing',
 'NEEDS_CURRENT_VALIDATION',t-interval '5 minutes',t-interval '6 minutes',gen_random_uuid())
 RETURNING * INTO employee;
 locator:='provider:reality-employee-work:'||encode(sha256(convert_to(employee.source_identity,'UTF8')),'hex');
 material:=reality_internal.ppf_employee_material_revision_v1(employee);
 notice:=jsonb_build_object('kind','EXTERNAL_BUSINESS_OBSERVATION','owner_id',own,'event_id',ev,
    'source_ref',locator,'evidence_receipt_sha256',receipt);
 INSERT INTO reality_internal.external_business_observation_outbox_v1(
  event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
  evidence_receipt_sha256,known_at,observation)
 VALUES(ev,receipt,'reality-employee-work',own,locator,material,receipt,t,'Not yet projected');
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'publish',notice) IS NOT NULL
 THEN RAISE EXCEPTION 'publication invented source authority'; END IF;
 INSERT INTO reality_internal.external_observation_source_scope_v1(
  event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
  grant_activated_at,expires_at,business_delivery_capability_sha256)
 VALUES(ev,own,'reality-employee-work',locator,receipt,gen_random_uuid(),rev,activated,expires,
 'sha256:'||encode(sha256(convert_to(cap,'UTF8')),'hex'));
 UPDATE reality_internal.external_business_observation_outbox_v1
 SET observation=reality_internal.read_ppf_exact_employee_evidence_v1(ev,own,locator,material,t)
 WHERE event_id=ev;
 IF public.reality_isolated_exact_employee_publication_v1(repeat('e',64),rev,'publish',notice) IS NOT NULL
 THEN RAISE EXCEPTION 'publication accepted a wrong delivery capability'; END IF;
 result:=public.reality_isolated_exact_employee_publication_v1(cap,rev,'publish',notice);
 IF result->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PENDING' OR result->'delivery' IS DISTINCT FROM notice
    OR (SELECT published_at FROM reality_internal.external_business_observation_outbox_v1 WHERE event_id=ev) IS NOT NULL
 THEN RAISE EXCEPTION 'expected original pending event until acknowledgement'; END IF;
 result:=public.reality_isolate_exact_release_observation_v1(cap,rev,'claim',notice);
 IF result->>'status' IS DISTINCT FROM 'UNIVERSE_EVIDENCE_WAKE_LEASED'
 THEN RAISE EXCEPTION 'native exact claim did not accept the same employee notice'; END IF;
 result:=public.reality_isolated_exact_employee_publication_v1(cap,rev,'ack',notice);
 IF result->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PUBLISHED'
 THEN RAISE EXCEPTION 'native acknowledgement did not persist'; END IF;
 UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=ev;
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'publish',notice) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(cap,rev,'claim',notice) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked employee evidence advanced'; END IF;
END $test$;
