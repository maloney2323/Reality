\set ON_ERROR_STOP on
-- New scratch cluster only. The guard and auth UID are fixture-only.
CREATE SCHEMA reality_internal;
CREATE SCHEMA auth;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE FUNCTION reality_internal.isolated_checkpoint_database_identity_v1() RETURNS boolean
 LANGUAGE sql AS 'SELECT true';
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS 'SELECT NULL::uuid';
CREATE TABLE public.universe_events (event_id uuid PRIMARY KEY,continuity_root_id uuid NOT NULL,
 worldline_id uuid NOT NULL,lineage_hash text NOT NULL,parent_event_id uuid);
\ir ../sql/reality-osc-exact-authority-bindings-v1.sql
\ir ../sql/reality-osc-exact-advisory-ledger-v1.sql
\ir ../sql/reality-osc-exact-approval-observation-v1.sql
\ir ../sql/reality-osc-exact-chat-publication-v1.sql
\ir ../sql/reality-osc-current-conversation-v1.sql
\ir ../sql/reality-governed-standalone-osc-release-v1.sql
\ir ../sql/reality-osc-runtime-principals-v1.sql
\ir osc-runtime-identity-matrix.pg.sql
