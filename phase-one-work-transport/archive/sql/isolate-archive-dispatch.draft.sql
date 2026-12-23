-- Archive-only native readback and existing signed-queue dispatch. Apply
-- with the exact intent split, archive writer and corresponding hosted app.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR to_regclass('reality_internal.isolate_work_exact_archive_receipt_v1') IS NULL
 OR to_regprocedure('reality_internal.read_current_work_archive_intent_v1(uuid,text,text,text)') IS NULL
 OR EXISTS(SELECT FROM reality_internal.isolate_work_backlog_batch_consent_v1
  WHERE revoked_at IS NULL AND expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'EXACT_INACTIVE_ARCHIVE_DISPATCH_REQUIRED'; END IF;
END $guard$;
CREATE TABLE reality_internal.isolate_work_archive_dispatch_receipt_v1(
 archive_receipt_sha256 text PRIMARY KEY REFERENCES reality_internal.isolate_work_exact_archive_receipt_v1(archive_receipt_sha256),
 dispatch_receipt_sha256 text UNIQUE NOT NULL,prepared_at timestamptz NOT NULL,
 CHECK(dispatch_receipt_sha256~'^sha256:[a-f0-9]{64}$'));
ALTER TABLE reality_internal.isolate_work_archive_dispatch_receipt_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_archive_dispatch_receipt_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.read_work_archive_observations_v1(p_owner uuid,p_inventory text,p_deployment text,p_approval text)
RETURNS SETOF reality_internal.employee_discovery_observations_v1 LANGUAGE plpgsql SET search_path='' AS $read$
DECLARE a reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE; i jsonb;
BEGIN
 i:=reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval);
 IF i->>'status' IS DISTINCT FROM 'CURRENT_EXACT_WORK_ARCHIVE_INTENT' THEN RETURN; END IF;
 SELECT * INTO a FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
 AND approval_receipt_sha256=p_approval AND manifest_sha256=i->>'manifest_sha256' FOR SHARE NOWAIT;
 IF NOT FOUND THEN RETURN; END IF;
 RETURN QUERY SELECT z.* FROM jsonb_array_elements(a.archived_members) q(member)
 CROSS JOIN LATERAL jsonb_populate_record(NULL::reality_internal.employee_discovery_observations_v1,q.member||jsonb_build_object(
  'owner_id',p_owner,'qualified_job_created',false,'shift_authorized',false,'installation_authorized',false,'production_changed',false)) z;
END $read$;

CREATE FUNCTION reality_internal.read_work_projection_rows_v1(p_event uuid,p_owner uuid)
RETURNS SETOF reality_internal.employee_discovery_observations_v1 LANGUAGE plpgsql SET search_path='' AS $read$
DECLARE l reality_internal.archived_work_event_approval_v1%ROWTYPE;
BEGIN
 SELECT * INTO l FROM reality_internal.archived_work_event_approval_v1 WHERE event_id=p_event FOR SHARE NOWAIT;
 IF FOUND THEN
  IF l.owner_id=p_owner THEN
   RETURN QUERY SELECT d.* FROM reality_internal.read_work_archive_observations_v1(l.owner_id,l.inventory_sha256,l.deployment_id,l.approval_receipt_sha256) d;
  END IF;
 ELSE
  RETURN QUERY SELECT d.* FROM reality_internal.employee_discovery_observations_v1 d
  WHERE d.owner_id=p_owner FOR SHARE OF d NOWAIT;
 END IF;
END $read$;
REVOKE ALL ON FUNCTION reality_internal.read_work_archive_observations_v1(uuid,text,text,text),
 reality_internal.read_work_projection_rows_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;

DO $splice$
DECLARE f regprocedure; base text; swapped text; old_line text; new_line text; old_lock text; new_lock text; x record;
BEGIN
 FOR x IN SELECT * FROM (VALUES
 ('reality_internal.queue_approved_archived_work_member_v1(uuid,text,text,text,text)',
  'FROM reality_internal.employee_discovery_observations_v1'||chr(10),
  'FROM reality_internal.read_work_archive_observations_v1(p_owner,p_inventory,p_deployment,p_approval)'||chr(10),
  'AND NOT(qualified_job_created OR shift_authorized OR installation_authorized OR production_changed)'||chr(10)||' FOR SHARE;',
  'AND NOT(qualified_job_created OR shift_authorized OR installation_authorized OR production_changed);'),
 ('reality_internal.issue_exact_archived_work_batch_source_v1(uuid,text,text,text,text)',
  'FROM reality_internal.employee_discovery_observations_v1 d WHERE d.owner_id=p_owner',
  'FROM reality_internal.read_work_archive_observations_v1(p_owner,p_inventory,p_deployment,p_approval) d WHERE d.owner_id=p_owner',
  'AND NOT(d.qualified_job_created OR d.shift_authorized OR d.installation_authorized OR d.production_changed)'||chr(10)||'  FOR SHARE',
  'AND NOT(d.qualified_job_created OR d.shift_authorized OR d.installation_authorized OR d.production_changed)'),
 ('reality_internal.read_ppf_exact_employee_evidence_v1(uuid,uuid,text,text,timestamp with time zone)',
  'FROM reality_internal.employee_discovery_observations_v1 o'||chr(10),
  'FROM reality_internal.read_work_projection_rows_v1(p_event,p_owner) o'||chr(10),
  'FOR SHARE OF o NOWAIT;', ';'),
 ('reality_internal.read_isolate_backlog_member_scope_v1(uuid,text,text,text,uuid,text,uuid)',
  'FROM reality_internal.employee_discovery_observations_v1'||chr(10),
  'FROM reality_internal.read_work_archive_observations_v1(p_owner,p_inventory,p_deployment,p_approval) employee_discovery_observations_v1'||chr(10),
  'AND NOT(qualified_job_created OR shift_authorized OR installation_authorized OR production_changed) FOR SHARE NOWAIT;',
  'AND NOT(qualified_job_created OR shift_authorized OR installation_authorized OR production_changed);')
 ) AS v(f_name,a,z,b,y) LOOP
  f:=to_regprocedure(x.f_name);
  IF f IS NULL THEN RAISE EXCEPTION 'EXACT_ARCHIVE_SOURCE_DEPENDENCY_MISSING'; END IF;
  base:=pg_get_functiondef(f);
  IF (length(base)-length(replace(base,x.a,'')))<>length(x.a)
   OR (length(base)-length(replace(base,x.b,'')))<>length(x.b)
  THEN RAISE EXCEPTION 'EXACT_ARCHIVE_SOURCE_SPLICE_ANCHOR_INVALID'; END IF;
  swapped:=replace(replace(base,x.a,x.z),x.b,x.y);
  EXECUTE swapped;
 END LOOP;
END $splice$;

CREATE FUNCTION public.reality_read_exact_work_archive_dispatch_v1(p_owner uuid,p_inventory text,p_deployment text,p_approval text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $read$
DECLARE i jsonb; a reality_internal.isolate_work_exact_archive_receipt_v1%ROWTYPE; d text;
BEGIN
 i:=reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval);
 IF i->>'status' IS DISTINCT FROM 'CURRENT_EXACT_WORK_ARCHIVE_INTENT' THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE owner_id=p_owner AND inventory_sha256=p_inventory AND deployment_id=p_deployment
 AND approval_receipt_sha256=p_approval AND manifest_sha256=i->>'manifest_sha256' FOR SHARE NOWAIT;
 IF FOUND THEN SELECT dispatch_receipt_sha256 INTO d FROM reality_internal.isolate_work_archive_dispatch_receipt_v1
  WHERE archive_receipt_sha256=a.archive_receipt_sha256 FOR SHARE NOWAIT; END IF;
 RETURN i||jsonb_build_object('status',CASE WHEN d IS NOT NULL THEN 'ARCHIVE_DISPATCH_PREPARED'
  WHEN a.archive_receipt_sha256 IS NOT NULL THEN 'ARCHIVE_METADATA_STAGED' ELSE 'ARCHIVE_PREPARATION_PENDING' END,
  'archive_receipt_sha256',a.archive_receipt_sha256,'dispatch_receipt_sha256',d);
END $read$;

CREATE FUNCTION public.reality_prepare_exact_work_archive_dispatch_v1(p_owner uuid,p_inventory text,p_deployment text,p_approval text,
 p_archive_receipt text,p_manifest text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $dispatch$
DECLARE i jsonb; r jsonb; h text; child uuid; seen uuid[]:='{}'; d text; count_expected int;
BEGIN
 IF p_owner IS NULL OR coalesce(p_archive_receipt,'')!~'^sha256:[a-f0-9]{64}$'
 OR coalesce(p_manifest,'')!~'^sha256:[a-f0-9]{64}$' THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('isolate-work-backlog-batch:'||p_owner::text,0));
 i:=public.reality_read_exact_work_archive_dispatch_v1(p_owner,p_inventory,p_deployment,p_approval);
 IF i->>'manifest_sha256' IS DISTINCT FROM p_manifest OR i->>'archive_receipt_sha256' IS DISTINCT FROM p_archive_receipt
 OR coalesce(i->>'status','') NOT IN ('ARCHIVE_METADATA_STAGED','ARCHIVE_DISPATCH_PREPARED') THEN RETURN NULL; END IF;
 IF i->>'status'='ARCHIVE_DISPATCH_PREPARED' THEN RETURN i||jsonb_build_object('status','ARCHIVE_SIGNED_DISPATCH_ALREADY_PREPARED'); END IF;
 SELECT work_eligible_count INTO count_expected FROM reality_internal.isolate_work_exact_archive_receipt_v1
 WHERE archive_receipt_sha256=p_archive_receipt FOR SHARE NOWAIT;
 FOR h IN SELECT 'sha256:'||encode(sha256(convert_to(source_identity,'UTF8')),'hex')
 FROM reality_internal.read_work_archive_observations_v1(p_owner,p_inventory,p_deployment,p_approval)
 WHERE disposition IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED') ORDER BY 1 LOOP
  r:=reality_internal.queue_approved_archived_work_member_v1(p_owner,p_inventory,p_deployment,p_approval,h);
  IF coalesce(r->>'status','') NOT IN ('ARCHIVED_WORK_INGRESS_STAGED','ARCHIVED_WORK_ALREADY_PUBLISHED')
   OR r->'execution_authorized' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'EXACT_ARCHIVE_DISPATCH_STAGE_INCOMPLETE'; END IF;
  child:=(r->>'event_id')::uuid;
  IF child IS NULL OR child=ANY(seen) THEN RAISE EXCEPTION 'EXACT_ARCHIVE_DISPATCH_CHILD_INVALID'; END IF;
  seen:=array_append(seen,child);
 END LOOP;
 IF count_expected IS DISTINCT FROM 65 OR cardinality(seen)<>65
  OR reality_internal.read_current_work_archive_intent_v1(p_owner,p_inventory,p_deployment,p_approval)->>'manifest_sha256' IS DISTINCT FROM p_manifest
 THEN RAISE EXCEPTION 'EXACT_ARCHIVE_DISPATCH_AUTHORITY_OR_COUNT_CHANGED'; END IF;
 d:='sha256:'||encode(sha256(convert_to(jsonb_build_array('exact-work-archive-signed-dispatch-v1',p_approval,p_manifest,p_archive_receipt,seen)::text,'UTF8')),'hex');
 INSERT INTO reality_internal.isolate_work_archive_dispatch_receipt_v1 VALUES(p_archive_receipt,d,clock_timestamp());
 RETURN i||jsonb_build_object('status','ARCHIVE_SIGNED_DISPATCH_PREPARED','dispatch_receipt_sha256',d);
END $dispatch$;
REVOKE ALL ON FUNCTION public.reality_read_exact_work_archive_dispatch_v1(uuid,text,text,text),
 public.reality_prepare_exact_work_archive_dispatch_v1(uuid,text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reality_read_exact_work_archive_dispatch_v1(uuid,text,text,text),
 public.reality_prepare_exact_work_archive_dispatch_v1(uuid,text,text,text,text,text) TO service_role;
COMMIT;
