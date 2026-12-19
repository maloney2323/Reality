-- Runs in the combined employee/collective regression transaction.
DO $stable$
DECLARE
 e reality_internal.employee_discovery_observations_v1;
 owner uuid:=gen_random_uuid(); ev uuid:=gen_random_uuid();
 t timestamptz:=clock_timestamp(); locator text; material text;
 receipt text:='sha256:'||repeat('2',64);
BEGIN
 INSERT INTO reality_internal.employee_discovery_observations_v1
  (owner_id,source_identity,employee,source_family,source_ref,evidence_sha256,title,
   disposition,source_observed_at,first_discovered_at,last_scan_id)
 VALUES(owner,'qualification:github:issue:stable-material','Avery','GITHUB_ISSUE',
  'fixture:github:issue:stable-material','sha256:'||repeat('a',64),'Measure actual rework',
  'NEEDS_CURRENT_VALIDATION',t-interval '10 minutes',t-interval '11 minutes',gen_random_uuid())
 RETURNING * INTO e;
 material:=reality_internal.ppf_employee_material_revision_v1(e);
 locator:='provider:reality-employee-work:'||encode(sha256(convert_to(e.source_identity,'UTF8')),'hex');
 INSERT INTO reality_internal.external_business_observation_outbox_v1(
  event_id,intake_wake_sha256,source_provider,owner_id,source_ref,provider_revision_sha256,
  evidence_receipt_sha256,known_at,observation)
 VALUES(ev,receipt,'reality-employee-work',owner,locator,material,receipt,t,'Protected employee material');
 IF reality_internal.read_ppf_exact_employee_evidence_v1(ev,owner,locator,material,t) IS NOT NULL
 THEN RAISE EXCEPTION 'material identity alone granted access'; END IF;
 INSERT INTO reality_internal.external_observation_source_scope_v1(
  event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,scope_id,scope_revision,
  grant_activated_at,expires_at)
 VALUES(ev,owner,'reality-employee-work',locator,receipt,gen_random_uuid(),receipt,
  t-interval '15 minutes',t+interval '10 minutes');
 UPDATE reality_internal.employee_discovery_observations_v1
 SET evidence_sha256='sha256:'||repeat('b',64), last_scan_id=gen_random_uuid(),
  last_reconciled_at=t+interval '1 minute',source_observed_at=t+interval '1 minute'
 WHERE owner_id=owner AND source_identity=e.source_identity;
 IF (reality_internal.read_ppf_exact_employee_evidence_v1(ev,owner,locator,material,t)::jsonb
  ->>'title') IS DISTINCT FROM e.title
 THEN RAISE EXCEPTION 'unchanged scoped issue became unreadable after unrelated rescan'; END IF;
 IF (reality_internal.read_ppf_exact_employee_evidence_v1(ev,owner,locator,material,t)::jsonb
  ->>'source_observed_at') IS NOT NULL THEN RAISE EXCEPTION 'scan time represented as issue change'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title='Do not claim savings yet'
 WHERE owner_id=owner AND source_identity=e.source_identity;
 IF reality_internal.read_ppf_exact_employee_evidence_v1(ev,owner,locator,material,t) IS NOT NULL
 THEN RAISE EXCEPTION 'different projected content entered old admitted event'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET title=e.title
 WHERE owner_id=owner AND source_identity=e.source_identity;
 UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=ev;
 IF reality_internal.read_ppf_exact_employee_evidence_v1(ev,owner,locator,material,t) IS NOT NULL
 THEN RAISE EXCEPTION 'revoked exact event still returned stable evidence'; END IF;
END $stable$;
