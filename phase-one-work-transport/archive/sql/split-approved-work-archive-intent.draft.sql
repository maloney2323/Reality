-- Draft only; install together with the separately authorized exact donor,
-- signed private archive receipt writer, and existing batch wake overlay.
-- Never apply this alone, manufacture readiness, or pre-transfer evidence.
BEGIN;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR NOT EXISTS(
  SELECT FROM pg_catalog.pg_trigger t
  WHERE t.tgrelid='reality_internal.isolate_work_backlog_batch_consent_v1'::regclass
   AND t.tgname='isolate_work_batch_dispatch_after_consent_v1' AND NOT t.tgisinternal
 ) THEN RAISE EXCEPTION 'INSTALLED_EXACT_BATCH_DISPATCH_REQUIRED'; END IF;
END $guard$;

CREATE TABLE reality_internal.isolate_work_archive_intent_v1 (
 owner_id uuid NOT NULL,inventory_sha256 text NOT NULL,deployment_id text NOT NULL,
 approval_receipt_sha256 text NOT NULL,manifest_sha256 text NOT NULL,
 created_at timestamptz NOT NULL,expires_at timestamptz NOT NULL,
 PRIMARY KEY(owner_id,inventory_sha256,deployment_id),
 FOREIGN KEY(owner_id,inventory_sha256,deployment_id)
  REFERENCES reality_internal.isolate_work_backlog_batch_consent_v1(owner_id,inventory_sha256,deployment_id),
 CHECK(created_at<expires_at),
 CHECK(approval_receipt_sha256~'^sha256:[a-f0-9]{64}$')
);
ALTER TABLE reality_internal.isolate_work_archive_intent_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_archive_intent_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.stage_approved_work_archive_intent_v1()
 RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $intent$
BEGIN
 IF TG_OP<>'INSERT' OR TG_TABLE_SCHEMA<>'reality_internal'
 OR TG_TABLE_NAME<>'isolate_work_backlog_batch_consent_v1'
 OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR NEW.revoked_at IS NOT NULL OR NEW.approved_at>clock_timestamp() OR NEW.expires_at<=clock_timestamp()
 THEN RAISE EXCEPTION 'EXACT_WORK_ARCHIVE_OWNER_APPROVAL_REQUIRED'; END IF;
 -- The OWNER authorization exists now. Do not dispatch, create source grants,
 -- fetch archived data, or write a verified archive receipt in this trigger.
 INSERT INTO reality_internal.isolate_work_archive_intent_v1(
  owner_id,inventory_sha256,deployment_id,approval_receipt_sha256,manifest_sha256,created_at,expires_at)
 VALUES(NEW.owner_id,NEW.inventory_sha256,NEW.deployment_id,NEW.approval_receipt_sha256,
  NEW.manifest_sha256,clock_timestamp(),NEW.expires_at);
 RETURN NEW;
END $intent$;
REVOKE ALL ON FUNCTION reality_internal.stage_approved_work_archive_intent_v1()
 FROM PUBLIC,anon,authenticated,service_role;

-- Use in the donor-scope read and transactional archive receipt writer. It
-- is not sufficient by itself; each port must also check its own exact
-- independently established donor/source authority or receipt provenance.
CREATE FUNCTION reality_internal.read_current_work_archive_intent_v1(
 p_owner uuid,p_inventory text,p_deployment text,p_approval text
) RETURNS jsonb LANGUAGE sql SET search_path='' AS $intent$
 SELECT jsonb_build_object('status','CURRENT_EXACT_WORK_ARCHIVE_INTENT',
  'owner_id',i.owner_id,'inventory_sha256',i.inventory_sha256,'deployment_id',i.deployment_id,
  'approval_receipt_sha256',i.approval_receipt_sha256,'manifest_sha256',i.manifest_sha256,
  'expires_at',i.expires_at,'execution_authorized',false,'model_spend_authorized',false,
  'provider_fresh_read_authorized',false,'shift_authorized',false)
 FROM reality_internal.isolate_work_archive_intent_v1 i
 JOIN reality_internal.isolate_work_backlog_batch_consent_v1 c
  USING(owner_id,inventory_sha256,deployment_id,approval_receipt_sha256,manifest_sha256)
 JOIN reality_internal.isolate_work_backlog_batch_binding_v1 b
  USING(owner_id,inventory_sha256,deployment_id,manifest_sha256)
 WHERE reality_internal.isolated_checkpoint_database_identity_v1() IS TRUE
  AND i.owner_id=p_owner AND i.inventory_sha256=p_inventory AND i.deployment_id=p_deployment
  AND i.approval_receipt_sha256=p_approval
  AND i.created_at>=c.approved_at AND i.created_at<=clock_timestamp() AND i.expires_at=c.expires_at
  AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp() AND c.readiness_sha256=b.readiness_sha256
  AND b.revoked_at IS NULL AND b.bound_at<=c.approved_at AND b.expires_at>=i.expires_at
  AND reality_internal.has_current_work_batch_transport_proof_v1(
   i.owner_id,i.inventory_sha256,i.deployment_id,b.readiness_sha256)
 FOR SHARE OF i,c,b NOWAIT;
$intent$;
REVOKE ALL ON FUNCTION reality_internal.read_current_work_archive_intent_v1(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

DROP TRIGGER isolate_work_batch_dispatch_after_consent_v1
 ON reality_internal.isolate_work_backlog_batch_consent_v1;
CREATE TRIGGER isolate_work_archive_preparation_after_consent_v1
 AFTER INSERT ON reality_internal.isolate_work_backlog_batch_consent_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.stage_approved_work_archive_intent_v1();
COMMIT;
