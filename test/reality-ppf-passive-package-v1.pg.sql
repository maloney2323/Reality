\set ON_ERROR_STOP on
\ir ../sql/qualification-employee-source-scope-readback.sql
CREATE TABLE IF NOT EXISTS reality_internal.employee_discovery_observations_v1(
 owner_id uuid NOT NULL,
 source_identity text NOT NULL CHECK(length(source_identity) BETWEEN 10 AND 1024),
 employee text NOT NULL CHECK(employee IN
  ('Avery','Riley','Quinn','Taylor','Casey','Morgan','Jordan','Sage')),
 source_family text NOT NULL CHECK(source_family IN
  ('GITHUB_ISSUE','MARKET_ASSESSMENT','CAPABILITY_AUDIT','GITHUB_PULL_REQUEST','ROI_EVIDENCE_GAP')),
 source_ref text NOT NULL CHECK(length(source_ref) BETWEEN 10 AND 1024),
 evidence_sha256 text NOT NULL CHECK(evidence_sha256~'^sha256:[a-f0-9]{64}$'),
 title text NOT NULL CHECK(length(title) BETWEEN 1 AND 240),
 disposition text NOT NULL CHECK(disposition IN
  ('NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED',
   'SETTLED_NO_REPLAY','SOURCE_NO_LONGER_CURRENT')),
 source_observed_at timestamptz NOT NULL,
 first_discovered_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 last_reconciled_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 last_scan_id uuid NOT NULL,
 qualified_job_created boolean NOT NULL DEFAULT false CHECK(NOT qualified_job_created),
 shift_authorized boolean NOT NULL DEFAULT false CHECK(NOT shift_authorized),
 installation_authorized boolean NOT NULL DEFAULT false CHECK(NOT installation_authorized),
 production_changed boolean NOT NULL DEFAULT false CHECK(NOT production_changed),
 PRIMARY KEY(owner_id,source_identity)
);

-- Reproduce installed extension surfaces without adding any usable outbound transport.
CREATE SCHEMA IF NOT EXISTS net;
CREATE SCHEMA IF NOT EXISTS vault;
CREATE OR REPLACE FUNCTION net.http_post(url text,body jsonb,params jsonb,headers jsonb,timeout_milliseconds integer)
RETURNS bigint LANGUAGE sql AS 'SELECT NULL::bigint';
CREATE OR REPLACE VIEW vault.decrypted_secrets AS
 SELECT NULL::uuid AS id,NULL::text AS decrypted_secret WHERE false;
INSERT INTO reality_internal.external_business_observation_outbox_v1 (
 event_id,owner_id,intake_wake_sha256,source_provider,source_ref,provider_revision_sha256,evidence_receipt_sha256,known_at,observation
) VALUES(
 'e1010000-0000-0000-0000-000000000001','e1010000-0000-0000-0000-000000000002',
 'sha256:'||repeat('9',64),'reality-work','provider:reality-work:passive-rehearsal',
 'sha256:'||repeat('8',64),'sha256:'||repeat('7',64),clock_timestamp(),'Fixture history, not authorized for reasoning');
CREATE TEMP TABLE ppf_receipt_snapshot ON COMMIT PRESERVE ROWS AS
 SELECT 'outbox' AS lane,event_id::text AS key,to_jsonb(a) AS body FROM reality_internal.external_business_observation_outbox_v1 a
 UNION ALL SELECT 'inquiry',event_id::text,to_jsonb(a) FROM reality_internal.external_universe_inquiry_v1 a
 UNION ALL SELECT 'scope',event_id::text,to_jsonb(a) FROM reality_internal.external_observation_source_scope_v1 a;
\ir ../exact-passive-app/release/standalone-ppf-passive-isolate-v1.sql
DO $check$
BEGIN
 IF EXISTS(
   (SELECT * FROM pg_temp.ppf_receipt_snapshot)
   EXCEPT
   (SELECT 'outbox', event_id::text,to_jsonb(a) FROM reality_internal.external_business_observation_outbox_v1 a
    UNION ALL SELECT 'inquiry',event_id::text,to_jsonb(a) FROM reality_internal.external_universe_inquiry_v1 a
    UNION ALL SELECT 'scope',event_id::text,to_jsonb(a)-ARRAY['employee_refresh_vault_key_id','employee_refresh_preview_origin','employee_parent_event_id']
     FROM reality_internal.external_observation_source_scope_v1 a)
 ) OR (SELECT count(*) FROM pg_temp.ppf_receipt_snapshot) <>
   ((SELECT count(*) FROM reality_internal.external_business_observation_outbox_v1)
    +(SELECT count(*) FROM reality_internal.external_universe_inquiry_v1)
    +(SELECT count(*) FROM reality_internal.external_observation_source_scope_v1))
 THEN RAISE EXCEPTION 'passive package changed an existing receipt or grant'; END IF;
END
$check$;
