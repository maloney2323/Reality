-- The native CI database must not make network calls. Capture pg_net's
-- exact wire contract; use the real qualifier trigger and advisory receiver.
CREATE SCHEMA net;
CREATE SCHEMA vault;
CREATE TABLE net.fixture_inquiry_posts(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,url text,headers jsonb);
CREATE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer)
RETURNS bigint LANGUAGE sql SET search_path TO '' AS
 'INSERT INTO net.fixture_inquiry_posts(url,headers) VALUES ($1,$3) RETURNING id';
CREATE TABLE vault.decrypted_secrets(name text,decrypted_secret text);
INSERT INTO vault.decrypted_secrets VALUES
 ('reality_riley_preview_worker_token_20261107',repeat('a',64)),
 ('reality_riley_preview_vercel_bypass_20261107','synthetic-bypass-token');
CREATE TABLE reality_internal.governed_employee_completion_warrants_v1(
 shift_id uuid,owner_id uuid,plan_fingerprint text,state text);
CREATE TABLE reality_internal.governed_worker_release_approvals_v1(
 claim_id uuid PRIMARY KEY,owner_id uuid,shift_id uuid,release_sha text,state text,capability_key text,
 scheduled_alias text,runtime_scope jsonb,approval_receipt_sha256 text,claimed_at timestamptz,
 provider_alias_observed_at timestamptz,provider_alias_observed_deployment_id text);
CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1(
 owner_id uuid,source_ref text,original_work_id text,intake_family text,
 reconciliation_receipt_sha256 text,reconciliation_snapshot jsonb,
 reconciliation_next_action text,reconciliation_checked_at timestamptz);
GRANT USAGE ON SCHEMA reality_internal TO service_role;
GRANT SELECT,UPDATE ON reality_internal.owner_continuity_qualification_routes_v1 TO service_role;
