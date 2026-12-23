BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'ISOLATE_REQUIRED'; END IF;
END $guard$;
CREATE TABLE reality_internal.isolate_work_verifier_principal_v1(
 machine_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 hosted_auth_proof_ref text NOT NULL CHECK(hosted_auth_proof_ref~'^dpl_[A-Za-z0-9]{8,96}$'),
 designated_at timestamptz NOT NULL DEFAULT clock_timestamp(), revoked_at timestamptz
);
ALTER TABLE reality_internal.isolate_work_verifier_principal_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reality_internal.isolate_work_verifier_principal_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION reality_internal.is_current_isolate_work_verifier_principal_v1(p_machine uuid)
 RETURNS boolean LANGUAGE sql SECURITY INVOKER SET search_path='' AS $check$
 SELECT EXISTS(
 SELECT 1 FROM reality_internal.isolate_work_verifier_principal_v1 p
 JOIN auth.users u ON u.id=p.machine_id
 WHERE p.machine_id=p_machine AND p.revoked_at IS NULL AND u.email_confirmed_at IS NOT NULL
  AND (u.banned_until IS NULL OR u.banned_until<=clock_timestamp())
 FOR SHARE OF p,u);
$check$;
REVOKE ALL ON FUNCTION reality_internal.is_current_isolate_work_verifier_principal_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
