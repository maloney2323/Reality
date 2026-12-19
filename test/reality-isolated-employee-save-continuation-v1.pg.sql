-- Runs inside the disposable employee suite after the real inventory trigger.
\ir ../sql/reality-isolated-employee-save-continuation-v1.sql
-- The legacy first notification never even reaches ingress in this test.
CREATE OR REPLACE FUNCTION reality_internal.ppf_queue_employee_ingress_v1(p_origin text,p_notice jsonb,p_capability text,p_bypass text)
RETURNS boolean LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path='' AS $drop$
 SELECT false;
$drop$;
DO $proof$
DECLARE
 own uuid:=gen_random_uuid(); anchor uuid:=gen_random_uuid(); intent uuid:=gen_random_uuid();
 sourceid text:='qualification:employee:queue-first'; loc text;
 rev text:='sha256:'||repeat('a',64); h text:='sha256:'||repeat('d',64);
 cap text; publish_cap text; setup jsonb; staged jsonb; notice jsonb; r jsonb; child jsonb; duplicate jsonb;
 t timestamptz:=clock_timestamp(); start_at timestamptz:=t-interval '50 minutes'; until_at timestamptz:=t+interval '1 hour';
 original reality_internal.employee_discovery_observations_v1;
BEGIN
 loc:='provider:reality-employee-work:'||encode(sha256(convert_to(sourceid,'UTF8')),'hex');
 cap:=encode(sha256(convert_to('reality-employee-save:'||repeat('b',64)||':'||intent::text,'UTF8')),'hex');
 INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at)
  VALUES(own,true,start_at,until_at);
 INSERT INTO reality_internal.employee_discovery_observations_v1(owner_id,source_identity,employee,source_family,
  source_ref,evidence_sha256,title,disposition,source_observed_at,first_discovered_at,last_scan_id)
 VALUES(own,sourceid,'Morgan','GITHUB_ISSUE','fixture:issuer:existing',h,'Prior evidence',
  'NEEDS_CURRENT_VALIDATION',t-interval '5 minutes',t-interval '10 minutes',gen_random_uuid()) RETURNING * INTO original;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,
  owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(anchor,h,'reality-employee-work',own,loc,h,h,t,'Fixture-only narrow source enrollment');
 INSERT INTO reality_internal.external_observation_source_scope_v1(event_id,owner_id,source_system,source_ref,
  evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,expires_at,
  employee_refresh_vault_key_id,employee_refresh_preview_origin)
 VALUES(anchor,own,'reality-employee-work',loc,h,gen_random_uuid(),rev,start_at,until_at,
  gen_random_uuid(),'https://qualification-employee-scope.vercel.app');
 setup:=jsonb_build_object('kind','GOVERNED_EMPLOYEE_SAVE_CONTINUATION','owner_id',own,
  'intent_id',intent,'source_ref',loc,'expected_revision',reality_internal.ppf_employee_material_revision_v1(original),
  'update',jsonb_build_object('title','Actual revised evidence','evidence_sha256','sha256:'||repeat('c',64),
   'source_observed_at',to_char((t-interval '1 minute') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"')));
 IF public.reality_isolated_employee_save_continuation_v1(repeat('e',64),rev,'prepare',setup) IS NOT NULL
 THEN RAISE EXCEPTION 'unbound producer staged a write'; END IF;
 staged:=public.reality_isolated_employee_save_continuation_v1(cap,rev,'prepare',setup);
 IF staged->>'status' IS DISTINCT FROM 'EMPLOYEE_SAVE_PREPARED'
  OR (SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own)<>1
  OR (SELECT title FROM reality_internal.employee_discovery_observations_v1 WHERE owner_id=own) IS DISTINCT FROM 'Prior evidence'
 THEN RAISE EXCEPTION 'preparation did not preserve unpublished original state'; END IF;
 notice:=staged-ARRAY['status','execution_authorized'];
 IF public.reality_isolated_employee_save_continuation_v1(cap,rev,'commit',
  jsonb_set(notice,'{intent_receipt_sha256}',to_jsonb(h))) IS NOT NULL
 THEN RAISE EXCEPTION 'a mismatched immutable intent committed'; END IF;
 BEGIN
  r:=public.reality_isolated_employee_save_continuation_v1(cap,rev,'commit',notice);
  IF r->>'status' IS DISTINCT FROM 'EMPLOYEE_SAVE_COMMITTED'
  THEN RAISE EXCEPTION 'commit did not bind the real inventory to the native outbox'; END IF;
  RAISE EXCEPTION 'test transaction rollback';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'test transaction rollback' THEN RAISE; END IF;
 END;
 IF (SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own)<>1
  OR (SELECT title FROM reality_internal.employee_discovery_observations_v1 WHERE owner_id=own) IS DISTINCT FROM 'Prior evidence'
 THEN RAISE EXCEPTION 'rolled-back save advanced'; END IF;
 r:=public.reality_isolated_employee_save_continuation_v1(cap,rev,'commit',notice);
 duplicate:=public.reality_isolated_employee_save_continuation_v1(cap,rev,'commit',notice);
 child:=r->'delivery';
 IF r->>'status' IS DISTINCT FROM 'EMPLOYEE_SAVE_COMMITTED' OR duplicate IS DISTINCT FROM r
  OR child->>'kind' IS DISTINCT FROM 'EXTERNAL_BUSINESS_OBSERVATION'
  OR (SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1 WHERE owner_id=own)<>2
  OR (SELECT title FROM reality_internal.employee_discovery_observations_v1 WHERE owner_id=own) IS DISTINCT FROM 'Actual revised evidence'
 THEN RAISE EXCEPTION 'replayed parent did not recover the exact native receipt without another save'; END IF;
 publish_cap:=encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||(child->>'event_id'),'UTF8')),'hex');
 IF public.reality_isolated_exact_employee_publication_v1(publish_cap,rev,'publish',child)->>'status'
  IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PENDING'
 THEN RAISE EXCEPTION 'native publisher cannot recover first notification loss'; END IF;
 UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=anchor;
 IF public.reality_isolated_employee_save_continuation_v1(cap,rev,'commit',notice)->>'status'
  IS DISTINCT FROM 'EMPLOYEE_SAVE_REVOKED'
  OR public.reality_isolated_exact_employee_publication_v1(publish_cap,rev,'publish',child) IS NOT NULL
  OR public.reality_isolate_exact_release_observation_v1(publish_cap,rev,'claim',child) IS NOT NULL
 THEN RAISE EXCEPTION 'revocation allowed release or reasoning'; END IF;
END $proof$;
