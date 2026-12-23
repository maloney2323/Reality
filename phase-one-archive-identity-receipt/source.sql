-- Private one-time archive attestation. Does not amend the export binding
-- or admit evidence, model spending, or execution.
BEGIN;
DO $$ BEGIN
 IF current_user <> 'postgres' OR NOT reality_internal.frozen_work_archive_exact_source_v1() THEN
  RAISE EXCEPTION 'WORK_ARCHIVE_SOURCE_MISMATCH';
 END IF;
END $$;
CREATE TABLE reality_internal.frozen_work_archive_identity_permit_v1 (
 permit_id uuid PRIMARY KEY,
 key_id uuid NOT NULL REFERENCES reality_internal.frozen_work_archive_source_binding_v1(key_id),
 prior_approval text NOT NULL CHECK (prior_approval ~ '^sha256:[0-9a-f]{64}$'),
 prior_hold text NOT NULL CHECK (prior_hold ~ '^sha256:[0-9a-f]{64}$'),
 member_ids jsonb NOT NULL CHECK (jsonb_typeof(member_ids)='array' AND jsonb_array_length(member_ids) BETWEEN 1 AND 128),
 issued_at timestamptz NOT NULL DEFAULT clock_timestamp(), expires_at timestamptz NOT NULL,
 revoked_at timestamptz, signed_response jsonb,
 CHECK (expires_at > issued_at AND expires_at <= issued_at + interval '15 minutes'),
 UNIQUE (key_id, prior_hold)
);
ALTER TABLE reality_internal.frozen_work_archive_identity_permit_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.frozen_work_archive_identity_permit_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION reality_internal.sign_frozen_work_archive_identities_v1(p_permit uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE
 p reality_internal.frozen_work_archive_identity_permit_v1%ROWTYPE;
 b reality_internal.frozen_work_archive_source_binding_v1%ROWTYPE;
 payload jsonb; receipt text; response jsonb; seed bytea;
 n integer; valid integer; unique_ids integer;
 t timestamptz:=clock_timestamp();
BEGIN
 IF current_user <> 'postgres' OR NOT reality_internal.frozen_work_archive_exact_source_v1() THEN RETURN NULL; END IF;
 SELECT * INTO p FROM reality_internal.frozen_work_archive_identity_permit_v1
 WHERE permit_id=p_permit AND revoked_at IS NULL AND issued_at<=t AND expires_at>t FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO b FROM reality_internal.frozen_work_archive_source_binding_v1
 WHERE key_id=p.key_id AND revoked_at IS NULL AND bound_at<=t FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF p.signed_response IS NOT NULL THEN RETURN p.signed_response; END IF;
 -- Validate only the proposed changed IDs. Never repeat the full comparison
 -- and never project titles, sources, or evidence contents.
 SELECT count(*),count(DISTINCT id),count(*) FILTER (WHERE good)
 INTO n,unique_ids,valid
 FROM (
  SELECT m.id,
    (SELECT count(*)=1 AND bool_and(
      o.source_family=a.pinned->>2 AND o.disposition=a.pinned->>3
      AND o.first_discovered_at=(a.pinned->>4)::timestamptz
      AND o.evidence_sha256 ~ '^sha256:[a-f0-9]{64}$'
      AND o.evidence_sha256 IS DISTINCT FROM a.pinned->>1
      AND NOT(o.qualified_job_created OR o.shift_authorized OR o.installation_authorized OR o.production_changed))
     FROM reality_internal.employee_discovery_observations_v1 o
     WHERE o.owner_id=b.source_owner_id
       AND 'sha256:'||encode(sha256(convert_to(o.source_identity,'UTF8')),'hex')=m.id) AS good
  FROM jsonb_array_elements_text(p.member_ids) m(id)
  JOIN LATERAL jsonb_array_elements(b.opaque_members) a(pinned)
    ON a.pinned->>0=m.id AND a.pinned->>3 IN ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED')
 ) checked;
 IF n<>jsonb_array_length(p.member_ids) OR n<>unique_ids OR n<>valid THEN RETURN NULL; END IF;
 -- Use the previously pinned archive Vault key under the fresh identity-only
 -- permit. The original export key getter still enforces its original expiry.
 SELECT decode(s.decrypted_secret,'hex') INTO seed FROM vault.decrypted_secrets s
 WHERE s.id=b.vault_key_id AND s.decrypted_secret~'^[a-f0-9]{64}$';
 IF seed IS NULL OR clock_timestamp() >= p.expires_at THEN RETURN NULL; END IF;
 payload:=jsonb_build_object(
  'purpose','reality-work-archive-identity-receipt-v1','permit_id',p.permit_id,'key_id',b.key_id,
  'owner_id',b.owner_id,'old_deployment',b.deployment_id,'inventory',b.inventory_sha256,
  'manifest',b.manifest_sha256,'source_scope',b.source_scope_sha256,
  'prior_approval',p.prior_approval,'prior_hold',p.prior_hold,'changed_ids',p.member_ids,
  'expires',floor(extract(epoch FROM p.expires_at))::bigint,
  'evidence_access',false,'spend_authorized',false,'execution_authorized',false);
 receipt:='sha256:'||encode(sha256(convert_to(payload::text,'UTF8')),'hex');
 response:=jsonb_build_object('payload',payload,'receipt_sha256',receipt,'mac',
  encode(extensions.hmac(convert_to('reality-work-archive-identity-receipt-v1'||chr(10)||receipt,'UTF8'),seed,'sha256'),'hex'));
 UPDATE reality_internal.frozen_work_archive_identity_permit_v1 SET signed_response=response WHERE permit_id=p.permit_id;
 RETURN response;
END;
$fn$;
REVOKE ALL ON FUNCTION reality_internal.sign_frozen_work_archive_identities_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
