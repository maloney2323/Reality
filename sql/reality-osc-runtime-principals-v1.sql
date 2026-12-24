-- Draft migration: installation approval required. No secret, LOGIN grant,
-- predefined password, runtime activation, or existing role is accepted.
BEGIN;
DO $check$
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'OSC isolated project identity required';
 END IF;
END;
$check$;
CREATE ROLE reality_osc_trigger_runtime NOLOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE reality_osc_worker_runtime NOLOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE reality_osc_issuer_runtime NOLOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE reality_osc_verifier_runtime NOLOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;

-- Inherit only the existing capability role (no admin or SET ROLE option).
GRANT reality_osc_wake_intake TO reality_osc_trigger_runtime WITH ADMIN FALSE, INHERIT TRUE, SET FALSE;
GRANT reality_osc_worker TO reality_osc_worker_runtime WITH ADMIN FALSE, INHERIT TRUE, SET FALSE;
GRANT reality_osc_chat_issuer TO reality_osc_issuer_runtime WITH ADMIN FALSE, INHERIT TRUE, SET FALSE;
GRANT reality_osc_release_verifier TO reality_osc_verifier_runtime WITH ADMIN FALSE, INHERIT TRUE, SET FALSE;
COMMIT;
