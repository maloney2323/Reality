-- Draft: durable evidence-only publication state on the existing exact-work Ledger row.
-- No owner approval path currently writes these fields. Neither this migration
-- nor a provider acknowledgement can confirm a business deadline or authorize work.
ALTER TABLE reality_internal.owner_business_original_effect_approvals_v1
 ADD COLUMN IF NOT EXISTS ppf_business_expectation_id uuid,
 ADD COLUMN IF NOT EXISTS ppf_business_due_at timestamptz,
 ADD COLUMN IF NOT EXISTS ppf_business_expectation_receipt_sha256 text,
 ADD COLUMN IF NOT EXISTS ppf_business_wake_publication jsonb;

CREATE UNIQUE INDEX IF NOT EXISTS ppf_business_expectation_id_v1
 ON reality_internal.owner_business_original_effect_approvals_v1(ppf_business_expectation_id)
 WHERE ppf_business_expectation_id IS NOT NULL;

CREATE OR REPLACE FUNCTION reality_internal.protect_ppf_business_deadline_publication_v1()
RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $fn$
BEGIN
 -- Existing table-level grants must not become a way to manufacture a deadline
 -- or a publication. Only the table-owning trusted Ledger writer can set them.
 IF (TG_OP='INSERT' AND (NEW.ppf_business_expectation_id IS NOT NULL
      OR NEW.ppf_business_due_at IS NOT NULL OR NEW.ppf_business_expectation_receipt_sha256 IS NOT NULL
      OR NEW.ppf_business_wake_publication IS NOT NULL))
    OR (TG_OP='UPDATE' AND
      (NEW.ppf_business_expectation_id,NEW.ppf_business_due_at,NEW.ppf_business_expectation_receipt_sha256,
       NEW.ppf_business_wake_publication) IS DISTINCT FROM
      (OLD.ppf_business_expectation_id,OLD.ppf_business_due_at,OLD.ppf_business_expectation_receipt_sha256,
       OLD.ppf_business_wake_publication))
 THEN
  IF current_user IS DISTINCT FROM (SELECT pg_catalog.pg_get_userbyid(c.relowner)
     FROM pg_catalog.pg_class c WHERE c.oid=TG_RELID)
  THEN RAISE EXCEPTION 'PPF_DEADLINE_TRUSTED_LEDGER_WRITER_REQUIRED'; END IF;
 END IF;
 IF NEW.ppf_business_expectation_id IS NULL THEN
  IF NEW.ppf_business_due_at IS NOT NULL OR NEW.ppf_business_expectation_receipt_sha256 IS NOT NULL
   OR NEW.ppf_business_wake_publication IS NOT NULL
  THEN RAISE EXCEPTION 'PPF_DEADLINE_EXPECTATION_INCOMPLETE'; END IF;
 ELSE
  IF NEW.owner_id IS NULL OR NEW.shift_id IS NULL OR NEW.original_work_id IS NULL OR NEW.source_ref IS NULL
   OR NEW.ppf_business_due_at IS NULL OR NOT pg_catalog.isfinite(NEW.ppf_business_due_at)
   OR COALESCE(NEW.ppf_business_expectation_receipt_sha256,'') !~ '^sha256:[0-9a-f]{64}$'
  THEN RAISE EXCEPTION 'PPF_DEADLINE_EXPECTATION_INCOMPLETE'; END IF;
  IF NEW.ppf_business_wake_publication IS NOT NULL AND (
    pg_catalog.jsonb_typeof(NEW.ppf_business_wake_publication) IS DISTINCT FROM 'object'
    OR (NEW.ppf_business_wake_publication->>'expectation_receipt_sha256')
       IS DISTINCT FROM NEW.ppf_business_expectation_receipt_sha256
    OR (NEW.ppf_business_wake_publication->>'expectation_id')
       IS DISTINCT FROM NEW.ppf_business_expectation_id::text
    OR (NEW.ppf_business_wake_publication->>'execution_authorized') IS DISTINCT FROM 'false'
    OR COALESCE(NEW.ppf_business_wake_publication->>'message_id','') !~ '^[[:alnum:]_-]{1,128}$'
  ) THEN RAISE EXCEPTION 'PPF_DEADLINE_PUBLICATION_INVALID'; END IF;
 END IF;
 IF TG_OP='INSERT' THEN
  IF NEW.ppf_business_wake_publication IS NOT NULL THEN
   RAISE EXCEPTION 'PPF_DEADLINE_PUBLICATION_REQUIRES_SAVED_EXPECTATION';
  END IF;
 ELSE
  IF OLD.ppf_business_expectation_id IS NULL AND NEW.ppf_business_wake_publication IS NOT NULL THEN
   RAISE EXCEPTION 'PPF_DEADLINE_PUBLICATION_REQUIRES_SAVED_EXPECTATION';
  END IF;
  IF OLD.ppf_business_expectation_id IS NOT NULL AND (
    (NEW.ppf_business_expectation_id, NEW.ppf_business_due_at, NEW.ppf_business_expectation_receipt_sha256,
     NEW.owner_id, NEW.shift_id, NEW.original_work_id, NEW.source_ref, NEW.packet_id)
    IS DISTINCT FROM
    (OLD.ppf_business_expectation_id, OLD.ppf_business_due_at, OLD.ppf_business_expectation_receipt_sha256,
     OLD.owner_id, OLD.shift_id, OLD.original_work_id, OLD.source_ref, OLD.packet_id)
  ) THEN RAISE EXCEPTION 'PPF_DEADLINE_EXPECTATION_IMMUTABLE'; END IF;
  IF OLD.ppf_business_wake_publication IS NOT NULL AND
     NEW.ppf_business_wake_publication IS DISTINCT FROM OLD.ppf_business_wake_publication
  THEN RAISE EXCEPTION 'PPF_DEADLINE_PUBLICATION_IMMUTABLE'; END IF;
 END IF;
 RETURN NEW;
END $fn$;

DROP TRIGGER IF EXISTS protect_ppf_business_deadline_publication_v1
 ON reality_internal.owner_business_original_effect_approvals_v1;
CREATE TRIGGER protect_ppf_business_deadline_publication_v1 BEFORE INSERT OR UPDATE
 ON reality_internal.owner_business_original_effect_approvals_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.protect_ppf_business_deadline_publication_v1();

-- Private exact-row projection. Pending is derived from committed Ledger data,
-- not held in a worker. Beyond-window is unresolved, never successful or dropped.
CREATE OR REPLACE FUNCTION reality_internal.read_ppf_business_deadline_publication_v1(
 p_owner_id uuid,p_shift_id uuid,p_expectation_id uuid
) RETURNS jsonb LANGUAGE sql STABLE SET search_path TO '' AS $fn$
 SELECT pg_catalog.jsonb_build_object(
  'expectation_id',a.ppf_business_expectation_id,'due_at',a.ppf_business_due_at,
  'expectation_receipt_sha256',a.ppf_business_expectation_receipt_sha256,
  'status',CASE
   WHEN a.ppf_business_wake_publication IS NOT NULL THEN 'DELIVERY_ACCEPTED_NOT_OBSERVED'
   WHEN a.ppf_business_due_at > pg_catalog.statement_timestamp() + interval '144 hours'
    THEN 'DEADLINE_BEYOND_DELIVERY_WINDOW'
   ELSE 'PUBLICATION_PENDING' END,
  'publication',a.ppf_business_wake_publication,
  'execution_authorized',false)
 FROM reality_internal.owner_business_original_effect_approvals_v1 a
 WHERE a.owner_id=p_owner_id AND a.shift_id=p_shift_id AND a.ppf_business_expectation_id=p_expectation_id
$fn$;

-- Only for a trusted in-database caller with independent provider acceptance.
-- Do not expose this function to a transport, worker, or public RPC.
CREATE OR REPLACE FUNCTION reality_internal.record_ppf_business_deadline_publication_v1(
 p_owner_id uuid,p_shift_id uuid,p_expectation_id uuid,p_expectation_receipt_sha256 text,p_message_id text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO '' AS $fn$
DECLARE a record; ack jsonb;
BEGIN
 IF COALESCE(p_expectation_receipt_sha256,'') !~ '^sha256:[0-9a-f]{64}$'
  OR COALESCE(p_message_id,'') !~ '^[[:alnum:]_-]{1,128}$'
 THEN RETURN NULL; END IF;
 SELECT * INTO a FROM reality_internal.owner_business_original_effect_approvals_v1
 WHERE owner_id=p_owner_id AND shift_id=p_shift_id AND ppf_business_expectation_id=p_expectation_id
  AND ppf_business_expectation_receipt_sha256=p_expectation_receipt_sha256
 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF a.ppf_business_wake_publication IS NOT NULL THEN
  RETURN a.ppf_business_wake_publication;
 END IF;
 IF a.ppf_business_due_at > pg_catalog.statement_timestamp() + interval '144 hours'
 THEN RETURN NULL; END IF;
 ack:=pg_catalog.jsonb_build_object(
  'expectation_id',p_expectation_id,'expectation_receipt_sha256',p_expectation_receipt_sha256,
  'message_id',p_message_id,'acknowledged_at',pg_catalog.statement_timestamp(),'execution_authorized',false);
 UPDATE reality_internal.owner_business_original_effect_approvals_v1 SET ppf_business_wake_publication=ack
  WHERE packet_id=a.packet_id;
 RETURN ack;
END $fn$;

REVOKE ALL ON FUNCTION reality_internal.protect_ppf_business_deadline_publication_v1(),
 reality_internal.read_ppf_business_deadline_publication_v1(uuid,uuid,uuid),
 reality_internal.record_ppf_business_deadline_publication_v1(uuid,uuid,uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
