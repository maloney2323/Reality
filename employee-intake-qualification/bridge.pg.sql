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
 business_delivery_capability_sha256 text,employee_refresh_vault_key_id uuid,employee_refresh_preview_origin text,employee_parent_event_id uuid);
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
\ir definitions.sql
CREATE TRIGGER ppf_employee_save_to_external_observation_v1 AFTER INSERT OR UPDATE ON reality_internal.employee_discovery_observations_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.ppf_employee_save_to_external_observation_v1();

DO $proof$
DECLARE this_owner uuid:=gen_random_uuid(); other_owner uuid:=gen_random_uuid(); root uuid:=gen_random_uuid();
 this_case text:='github:issue:188'; src text; frozen text:='https://github.com/maloney2323/Reality/issues/188';
 t timestamptz:=clock_timestamp(); first_seen timestamptz:='2026-11-17T01:23:04.157791Z';
 rev text:='sha256:'||repeat('a',64); hash text:='sha256:'||repeat('d',64);
 n jsonb; e uuid; cap text; history jsonb;
BEGIN
 src:='provider:reality-employee-work:'||encode(sha256(convert_to(this_case,'UTF8')),'hex');
 -- Existing documented identity; owner IDs, scan receipts and grants are
 -- disposable fixtures. No Work record is created on either hosted system.
 INSERT INTO reality_internal.owner_routine_delegations_v1 VALUES(this_owner,'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',true,t-interval '1 minute',t+interval '30 minutes');
 INSERT INTO reality_internal.employee_discovery_observations_v1(owner_id,source_identity,employee,source_family,
  source_ref,evidence_sha256,title,disposition,source_observed_at,first_discovered_at,last_scan_id)
 VALUES(this_owner,this_case,'Quinn','GITHUB_ISSUE',frozen,hash,
  'Reality genuine capability gap: independently verify a completed repair''s exact original-work receipts',
  'NEEDS_CURRENT_VALIDATION',t-interval '5 seconds',first_seen,gen_random_uuid()),
  (other_owner,this_case,'Quinn','GITHUB_ISSUE',frozen,hash,'Same URL but a foreign owner','NEEDS_CURRENT_VALIDATION',t,first_seen,gen_random_uuid());
 IF EXISTS(SELECT FROM reality_internal.external_business_observation_outbox_v1)
 THEN RAISE EXCEPTION 'DELEGATION_ALONE_WIDENED_SCOPE'; END IF;
 INSERT INTO reality_internal.external_business_observation_outbox_v1(event_id,intake_wake_sha256,source_provider,
  owner_id,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation)
 VALUES(root,hash,'reality-employee-work',this_owner,src,hash,hash,t,'Disposable #188 enrollment fixture');
 INSERT INTO reality_internal.external_observation_source_scope_v1(event_id,owner_id,source_system,source_ref,evidence_receipt_sha256,
  scope_id,scope_revision,grant_activated_at,expires_at,employee_refresh_vault_key_id,employee_refresh_preview_origin)
 VALUES(root,this_owner,'reality-employee-work',src,hash,gen_random_uuid(),rev,t-interval '1 minute',t+interval '30 minutes',
  gen_random_uuid(),'https://qualification-employee-scope.vercel.app');
 -- A changed scan timestamp/digest without material is not a new discovery.
 UPDATE reality_internal.employee_discovery_observations_v1 SET evidence_sha256='sha256:'||repeat('c',64),
  source_observed_at=clock_timestamp(),last_scan_id=gen_random_uuid() WHERE owner_id=this_owner;
 IF EXISTS(SELECT FROM pg_temp.employee_notices) THEN RAISE EXCEPTION 'IRRELEVANT_RESCAN_WOKE_UNIVERSE'; END IF;
 -- Disposable update represents new inspected evidence, not a real Work edit.
 UPDATE reality_internal.employee_discovery_observations_v1 SET title=title||' (requalified fixture)'
  WHERE owner_id=this_owner;
 SELECT receipt INTO STRICT n FROM pg_temp.employee_notices;
 e:=(n->>'event_id')::uuid;
 cap:=encode(sha256(convert_to('reality-employee-work:'||repeat('b',64)||':'||e::text,'UTF8')),'hex');
 SELECT observation::jsonb INTO STRICT history FROM reality_internal.external_business_observation_outbox_v1
  WHERE event_id=e AND published_at IS NULL;
 IF history->>'existing_source_ref' IS DISTINCT FROM frozen
 OR (history->>'first_discovered_at')::timestamptz IS DISTINCT FROM first_seen
 OR history->>'employee' IS DISTINCT FROM 'Quinn' OR history->>'classification' IS DISTINCT FROM 'EMPLOYEE_EVIDENCE_LEAD_NOT_INDEPENDENTLY_VERIFIED'
 OR history->>'execution_authorized' IS DISTINCT FROM 'false'
 OR public.reality_isolated_exact_employee_publication_v1(repeat('c',64),rev,'publish',n) IS NOT NULL
 OR public.reality_isolated_exact_employee_publication_v1(cap,rev,'publish',jsonb_set(n,'{owner_id}',to_jsonb(other_owner))) IS NOT NULL
 OR public.reality_isolated_exact_employee_publication_v1(cap,rev,'publish',n)->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PENDING'
 THEN RAISE EXCEPTION 'PENDING_EVENT_NOT_EXACT_OR_SOURCE_HISTORY_LOST'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET last_scan_id=gen_random_uuid() WHERE owner_id=this_owner;
 IF (SELECT count(*) FROM pg_temp.employee_notices WHERE receipt=n)<>2
 THEN RAISE EXCEPTION 'LOST_SEND_DID_NOT_RECOVER_SAME_EVENT'; END IF;
 IF public.reality_isolated_exact_employee_publication_v1(cap,rev,'ack',n)->>'status' IS DISTINCT FROM 'EXACT_EMPLOYEE_EVENT_PUBLISHED'
 THEN RAISE EXCEPTION 'EXACT_ACK_FAILED'; END IF;
 UPDATE reality_internal.employee_discovery_observations_v1 SET last_scan_id=gen_random_uuid() WHERE owner_id=this_owner;
 UPDATE reality_internal.employee_discovery_observations_v1 SET disposition='SETTLED_NO_REPLAY' WHERE owner_id=this_owner;
 UPDATE reality_internal.external_observation_source_scope_v1 SET revoked_at=clock_timestamp() WHERE event_id=root;
 IF (SELECT count(*) FROM pg_temp.employee_notices)<>2
 OR (SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1)<>2
 OR public.reality_isolated_exact_employee_publication_v1(cap,rev,'publish',n) IS NOT NULL
 OR EXISTS(SELECT FROM reality_internal.employee_discovery_observations_v1 WHERE qualified_job_created OR installation_authorized OR shift_authorized OR production_changed)
 THEN RAISE EXCEPTION 'DUPLICATE, SETTLED REPLAY OR REVOCATION ESCAPED GATE'; END IF;
 RAISE NOTICE 'PASS #188 identity/history, exact scope, unchanged scan ignored, lost send recovery, revocation and no work authority';
END $proof$;
