-- Install only with qualified signed Work and independent-verifier bindings.
-- A saved owner approval is the only dispatch parent. No approval is created here.
BEGIN;
DO $guard$
BEGIN
 IF current_user <> 'postgres'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR pg_catalog.to_regprocedure('reality_internal.queue_approved_archived_work_member_v1(uuid,text,text,text,text)') IS NULL
 THEN RAISE EXCEPTION 'ISOLATE_WORK_BATCH_TRANSPORT_REQUIRED'; END IF;
END $guard$;

CREATE FUNCTION reality_internal.dispatch_approved_isolate_work_batch_v1()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $dispatch$
DECLARE b reality_internal.isolate_work_backlog_baseline_v1%ROWTYPE;
 binding reality_internal.isolate_work_backlog_batch_binding_v1%ROWTYPE;
 member jsonb; result jsonb;
 active_count integer; distinct_count integer;
BEGIN
 IF TG_OP<>'INSERT' OR TG_TABLE_SCHEMA<>'reality_internal'
 OR TG_TABLE_NAME<>'isolate_work_backlog_batch_consent_v1'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR NEW.revoked_at IS NOT NULL OR NEW.approved_at>clock_timestamp() OR NEW.expires_at<=clock_timestamp()
 THEN RAISE EXCEPTION 'WORK_BATCH_APPROVAL_NOT_CURRENT'; END IF;

 -- The owner-consent routine holds the owner lock. Read back the exact frozen
 -- manifest and existing qualified binding, never accept members from Chat.
 SELECT * INTO b FROM reality_internal.isolate_work_backlog_baseline_v1
  WHERE owner_id=NEW.owner_id AND source_inventory_sha256=NEW.inventory_sha256
   AND manifest_sha256=NEW.manifest_sha256 FOR SHARE;
 IF NOT FOUND OR b.finding_count<1 OR b.finding_count>128
  OR jsonb_typeof(b.opaque_members) IS DISTINCT FROM 'array'
  OR jsonb_array_length(b.opaque_members)<>b.finding_count
 THEN RAISE EXCEPTION 'WORK_BATCH_MANIFEST_NOT_CURRENT'; END IF;
 SELECT * INTO binding FROM reality_internal.isolate_work_backlog_batch_binding_v1
  WHERE owner_id=NEW.owner_id AND inventory_sha256=NEW.inventory_sha256
  AND deployment_id=NEW.deployment_id AND manifest_sha256=NEW.manifest_sha256
  AND readiness_sha256=NEW.readiness_sha256 AND revoked_at IS NULL
  AND bound_at<=NEW.approved_at AND expires_at>=NEW.expires_at FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'WORK_BATCH_BINDING_NOT_CURRENT'; END IF;

 SELECT count(*) FILTER(WHERE m->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')),
        count(DISTINCT m->>0)
 INTO active_count,distinct_count FROM jsonb_array_elements(b.opaque_members) AS v(m);
 IF distinct_count<>b.finding_count OR active_count<1 OR EXISTS(
  SELECT FROM jsonb_array_elements(b.opaque_members) AS v(m)
  WHERE jsonb_typeof(m) IS DISTINCT FROM 'array'
     OR coalesce(m->>0,'')!~'^sha256:[a-f0-9]{64}$'
     OR coalesce(m->>3,'') NOT IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED',
          'SOURCE_NO_LONGER_CURRENT','SETTLED_NO_REPLAY'))
 THEN RAISE EXCEPTION 'WORK_BATCH_MANIFEST_INVALID'; END IF;

 -- Only archived validation members enter active intake. Settled records
 -- are never replayed. No-longer-current records stay in the pinned manifest;
 -- skipping active intake is not final verification or a disposition receipt.
 FOR member IN SELECT m FROM jsonb_array_elements(b.opaque_members) AS v(m)
  WHERE m->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED') ORDER BY m->>0
 LOOP
  result:=reality_internal.queue_approved_archived_work_member_v1(
   NEW.owner_id,NEW.inventory_sha256,NEW.deployment_id,NEW.approval_receipt_sha256,member->>0);
  IF coalesce(result->>'status','') NOT IN ('ARCHIVED_WORK_INGRESS_SUBMITTED','ARCHIVED_WORK_ALREADY_PUBLISHED')
   OR result->'execution_authorized' IS DISTINCT FROM 'false'::jsonb
  THEN
   -- pg_net schedules only on commit. The attempted approval, changed outbox
   -- rows and every queued request in this attempt roll back together.
   RAISE EXCEPTION 'WORK_BATCH_SIGNED_DISPATCH_NOT_CONFIRMED';
  END IF;
 END LOOP;
 RETURN NEW;
END $dispatch$;
REVOKE ALL ON FUNCTION reality_internal.dispatch_approved_isolate_work_batch_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER isolate_work_batch_dispatch_after_consent_v1
 AFTER INSERT ON reality_internal.isolate_work_backlog_batch_consent_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.dispatch_approved_isolate_work_batch_v1();
COMMIT;
