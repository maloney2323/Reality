#!/usr/bin/env bash
# Invoked only by no-network Docker in the qualification job.
set -euo pipefail
pg_dir=$(mktemp -d /tmp/osc-native.XXXXXX)
mkdir "$pg_dir/data" "$pg_dir/socket"
chown -R postgres:postgres "$pg_dir"
chmod 755 "$pg_dir"
trap 'gosu postgres pg_ctl -D "$pg_dir/data" -m immediate -w stop >/dev/null 2>&1 || true; rm -rf "$pg_dir"' EXIT
gosu postgres initdb -D "$pg_dir/data" -U postgres --auth-local=trust --auth-host=scram-sha-256 >/dev/null
# The superuser is available only in this throwaway container. Each identity
# must authenticate separately via SCRAM; no runtime test uses SET ROLE for login.
printf 'local all postgres trust\nlocal all all scram-sha-256\n' > "$pg_dir/data/pg_hba.conf"
gosu postgres pg_ctl -D "$pg_dir/data" -l "$pg_dir/server.log" \
 -o "-c listen_addresses= -c unix_socket_directories=$pg_dir/socket" -w start >/dev/null
export PGHOST="$pg_dir/socket" PGDATABASE=postgres
export LC_ALL=C
root=/repo
admin(){ psql -X -U postgres -v ON_ERROR_STOP=1 -Atq "$@"; }
admin -c 'SELECT version()'
# Same schema initializers as reviewed authority fixture, omit its old assertions.
sed '$d' "$root/test/native-runtime-principals-bootstrap.pg.sql" > "$pg_dir/bootstrap.sql"
sed -i "s|\\\\ir ../sql/|\\\\i /repo/sql/|" "$pg_dir/bootstrap.sql"
admin -f "$pg_dir/bootstrap.sql"
# Existing provider coverage: exact candidate executed only in the disposable, networkless database.
cat > "$pg_dir/standing-coverage.sql" <<'OSC_COVERAGE_MIGRATION'
-- REVIEW ONLY. Existing native OSC path; no new table, role, source, provider, or billing account.
-- The existing issuer must independently attest actual existing OpenAI coverage and the bound
-- worker gateway must recheck it at dispatch. This SQL creates no coverage or authorization.
-- Apply only after isolated PostgreSQL qualification and authorized installation.
BEGIN;
DO $preflight$
BEGIN
 IF (SELECT pg_catalog.md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=pg_catalog.to_regprocedure('reality_internal.read_current_osc_advisory_basis_v1(jsonb)'))
   IS DISTINCT FROM 'c04fff2fb5e3dfab95499adedc164784' THEN RAISE EXCEPTION 'OSC baseline mismatch: reality_internal.read_current_osc_advisory_basis_v1(jsonb)'; END IF;
 IF (SELECT pg_catalog.md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=pg_catalog.to_regprocedure('public.reality_osc_issuer_register_read_grant_v1(jsonb)'))
   IS DISTINCT FROM 'cebc9f074a985eac505a336f1f666a1b' THEN RAISE EXCEPTION 'OSC baseline mismatch: public.reality_osc_issuer_register_read_grant_v1(jsonb)'; END IF;
 IF (SELECT pg_catalog.md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=pg_catalog.to_regprocedure('public.reality_osc_chat_exact_card_v1(uuid,uuid,uuid)'))
   IS DISTINCT FROM 'b0ad3c6ba5befe96cfc1e832fe139b5f' THEN RAISE EXCEPTION 'OSC baseline mismatch: public.reality_osc_chat_exact_card_v1(uuid,uuid,uuid)'; END IF;
 IF (SELECT pg_catalog.md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=pg_catalog.to_regprocedure('public.reality_osc_issuer_revoke_exact_v1(text,text)'))
   IS DISTINCT FROM '2a8209f35486588e229b4882baa74600' THEN RAISE EXCEPTION 'OSC baseline mismatch: public.reality_osc_issuer_revoke_exact_v1(text,text)'; END IF;
 IF (SELECT pg_catalog.md5(prosrc) FROM pg_catalog.pg_proc WHERE oid=pg_catalog.to_regprocedure('public.reality_osc_exact_advisory_ledger_v1(text,jsonb)'))
   IS DISTINCT FROM '64785a3143bbaf0fccf9b4bf39c35d0c' THEN RAISE EXCEPTION 'OSC baseline mismatch: public.reality_osc_exact_advisory_ledger_v1(text,jsonb)'; END IF;
END $preflight$;
ALTER TABLE reality_internal.osc_current_read_grants_v1
 ALTER COLUMN owner_policy_max_cents DROP NOT NULL,
 ADD COLUMN provider_coverage_revoked_at timestamptz;
ALTER TABLE reality_internal.osc_exact_reasoning_invocations_v1
 ALTER COLUMN reserved_microusd DROP NOT NULL,
 ADD COLUMN provider_coverage_receipt text,
 ADD COLUMN provider_call_bounds jsonb,
 ADD COLUMN provider_dispatch_claimed_at timestamptz,
 ADD CONSTRAINT osc_exact_invocation_existing_coverage_v1 CHECK (
  (reserved_microusd IS NOT NULL AND provider_coverage_receipt IS NULL AND provider_call_bounds IS NULL AND provider_dispatch_claimed_at IS NULL)
  OR (reserved_microusd IS NULL AND provider_coverage_receipt IS NOT NULL
      AND provider_coverage_receipt~'^sha256:[a-f0-9]{64}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'
 AND provider_call_bounds IS NOT NULL));
CREATE FUNCTION reality_internal.osc_existing_provider_coverage_current_v1(g jsonb)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO '' AS $f$
 SELECT COALESCE(
   pg_catalog.jsonb_typeof(g->'providerCoverage')='object'
   AND g->'providerCoverage'->>'status'='CURRENT_EXISTING_OPENAI_PROVIDER_COVERAGE'
   AND g->'providerCoverage'->>'provider'='OPENAI'
   AND g->'providerCoverage'->>'owner'=g->>'owner'
   AND g->'providerCoverage'->>'deployment'=g->>'deployment'
   AND g->'providerCoverage'->>'authorityDoc'=g->>'authorityDoc'
   AND g->'providerCoverage'->>'providerCoverageReceipt'~'^sha256:[a-f0-9]{64}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

   AND g->'providerCoverage'->>'providerProject'~'^proj_[A-Za-z0-9_-]{4,96}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

   AND g->'providerCoverage'->>'model'~'^[A-Za-z0-9][A-Za-z0-9._-]{1,70}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

   AND CASE WHEN g->'providerCoverage'->>'expiresAt'~'^[0-9]{13}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

     THEN (g->'providerCoverage'->>'expiresAt')::bigint>pg_catalog.date_part('epoch',pg_catalog.statement_timestamp())*1000
     ELSE false END
   AND g->'providerCoverage'->>'existingBillingAuthorized'='true'
   AND g->'providerCoverage'->>'independentlyVerified'='true'
   AND g->'providerCoverage'->>'revoked'='false'
   AND g->'providerCoverage'->>'extraBillingAuthorized'='false'
   AND g->'providerCoverage'->>'execution_authorized'='false'
   AND g->'providerCoverage'->>'installation_authorized'='false'
   AND g->'providerCoverage'->>'new_source_access_authorized'='false'
   AND NOT ((g->'providerCoverage') ? 'capCents'),false)
$f$;
REVOKE ALL ON FUNCTION reality_internal.osc_existing_provider_coverage_current_v1(jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION reality_internal.read_current_osc_advisory_basis_v1(l jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE w record; g record; c record; pending record; s jsonb; signature_scope jsonb; p jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true OR
 pg_catalog.jsonb_typeof(l) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 -- Share locks cover revocation/expiry of both independent authorities.
 -- Writers of the canonical worldline must also honor the stream lock used
 -- by the Ledger before hosted installation; see qualification notes.
 SELECT * INTO w FROM reality_internal.osc_admitted_wakes_v1
 WHERE event_id::text=l->>'eventId' AND nonce::text=l->>'deliveryNonce'
 AND signed_basis->>'deployment'=l->>'deployment' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO g FROM reality_internal.osc_current_read_grants_v1 WHERE id=w.read_grant_id
 AND revoked_at IS NULL AND not_after>pg_catalog.clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 s:=w.signed_basis;
 -- Native tip check also applies to owner card read/approval and quote,
 -- not just the metered worker. Recheck again at provider boundaries.
 PERFORM 1 FROM public.universe_events e
  WHERE e.continuity_root_id=(s->>'root')::uuid AND e.worldline_id=(s->>'worldline')::uuid
    AND 'sha256:'||e.lineage_hash=s->>'head'
    AND NOT EXISTS(SELECT FROM public.universe_events n
     WHERE n.continuity_root_id=e.continuity_root_id AND n.worldline_id=e.worldline_id AND n.parent_event_id=e.event_id)
  FOR SHARE OF e;
 IF NOT FOUND THEN RETURN NULL; END IF;
 signature_scope:=reality_internal.osc_scope_identity_v1(s);
 IF (g.binding->'owner',g.binding->'root',g.binding->'worldline',g.binding->'authorityDoc',g.binding->'ledgerScope',
     g.binding->'channelId',g.binding->'deployment',g.binding->'subjectKind')
  IS DISTINCT FROM (s->'owner',s->'root',s->'worldline',s->'authorityDoc',s->'ledgerScope',
     s->'channelId',s->'deployment',s->'subjectKind') OR
  (s->>'expiresAt')::timestamptz<=pg_catalog.clock_timestamp()
 THEN RETURN NULL; END IF;
 -- A SYSTEM_SCOPE has an owner-approved standing mandate, not an open job.
 -- An obligation scope must still be explicitly tied to the original.
 IF (s->>'subjectKind'='SYSTEM_SCOPE' AND
     (s->>'obligation' IS DISTINCT FROM 'system:'||(s->>'root') OR g.binding->>'standingMandate' IS DISTINCT FROM 'true'))
  OR (s->>'subjectKind'='OPEN_OBLIGATION' AND
     (g.binding->'obligation' IS DISTINCT FROM s->'obligation' OR s->>'obligationOpen' IS DISTINCT FROM 'true'))
  OR coalesce(s->>'subjectKind','') NOT IN ('SYSTEM_SCOPE','OPEN_OBLIGATION') THEN RETURN NULL; END IF;
 SELECT * INTO c FROM reality_internal.osc_confirmed_owner_caps_v1 WHERE event_id=w.event_id
  AND revoked_at IS NULL AND not_after>pg_catalog.clock_timestamp() FOR SHARE;
 IF FOUND THEN
  SELECT * INTO pending FROM reality_internal.osc_exact_reasoning_requests_v1
   WHERE request_id=c.request_id AND fingerprint=c.fingerprint AND binding->'scope'=signature_scope
    AND binding->'loc'=l AND binding->>'projectionDigest'=s->>'projectionDigest'
    AND binding->>'deliveryReceipt'=s->>'deliveryReceipt' FOR SHARE;
  IF FOUND THEN p:=pg_catalog.jsonb_build_object(
   'status','EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT','approved',true,'approval_surface','REALITY_CHAT',
   'provider','OPENAI','effect','READ_ONLY_OPERATIONAL_ADVISORY','read_only',true,'execution_authorized',false,
   'installation_authorized',false,'maximumCalls',1,'fingerprint',c.fingerprint,'requestId',c.request_id,
   'key',pending.request_key,'requestDigest',pending.request_digest,'model',pending.model,'channelId',pending.channel_id,
   'permitReceipt',c.permit_receipt,'capCents',c.cap_cents,'expiresAt',pg_catalog.floor(pg_catalog.date_part('epoch',c.not_after)*1000)::bigint,
   'verified_quote',c.verified_quote); END IF;
 END IF;
 RETURN pg_catalog.jsonb_build_object('signedScope',s,'projection',w.projection,'currentOwnerPermit',p,
   'ownerPolicyMaxCents',g.owner_policy_max_cents,
   'providerCoverageStatus',CASE
     WHEN g.provider_coverage_revoked_at IS NULL AND reality_internal.osc_existing_provider_coverage_current_v1(g.binding)
       THEN 'CURRENT_EXISTING_PROVIDER_COVERAGE'
     WHEN g.binding->>'explicitCappedInquiry'='true' AND g.owner_policy_max_cents IS NOT NULL
       AND NOT (g.binding ? 'providerCoverage') THEN 'EXPLICIT_CAPPED_INQUIRY'
     ELSE 'PROVIDER_COVERAGE_UNAVAILABLE' END,
   'providerCoverage',CASE WHEN g.provider_coverage_revoked_at IS NULL AND
     reality_internal.osc_existing_provider_coverage_current_v1(g.binding) THEN g.binding->'providerCoverage' ELSE NULL END);
END $f$;

CREATE OR REPLACE FUNCTION public.reality_osc_issuer_register_read_grant_v1(p jsonb) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE r record;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR p->>'effect' IS DISTINCT FROM 'READ_ONLY_OPERATIONAL_ADVISORY'
 OR p->>'execution_authorized' IS DISTINCT FROM 'false'
 OR p->>'installation_authorized' IS DISTINCT FROM 'false'
 OR coalesce(p->>'authorityDoc','')!~'^sha256:[a-f0-9]{64}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

 OR coalesce(p->>'ledgerScope','')!~'^sha256:[a-f0-9]{64}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

 OR coalesce(p->>'subjectKind','') NOT IN ('SYSTEM_SCOPE','OPEN_OBLIGATION')
 OR (p->>'subjectKind'='SYSTEM_SCOPE' AND p->>'standingMandate' IS DISTINCT FROM 'true')
 OR (p->>'subjectKind'='OPEN_OBLIGATION' AND coalesce(p->>'obligation','')='')
 OR p->>'owner' IS NULL OR p->>'root' IS NULL OR p->>'worldline' IS NULL OR p->>'channelId' IS NULL
 OR coalesce(p->>'deployment','')!~'^dpl_[a-zA-Z0-9]{8,96}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

 OR (p ? 'providerCoverage' AND (NOT reality_internal.osc_existing_provider_coverage_current_v1(p)
   OR p->>'ownerPolicyMaxCents' IS NOT NULL OR p->>'explicitCappedInquiry'='true'))
 OR (p->>'ownerPolicyMaxCents' IS NOT NULL AND p->>'explicitCappedInquiry' IS DISTINCT FROM 'true')
 OR NOT coalesce((p->>'notAfter')::timestamptz>pg_catalog.clock_timestamp(),false) THEN RETURN false; END IF;
 INSERT INTO reality_internal.osc_current_read_grants_v1(id,binding,owner_policy_max_cents,not_after)
 VALUES((p->>'grantId')::uuid,p,(p->>'ownerPolicyMaxCents')::integer,(p->>'notAfter')::timestamptz)
 ON CONFLICT DO NOTHING;
 SELECT * INTO r FROM reality_internal.osc_current_read_grants_v1 WHERE id::text=p->>'grantId' AND revoked_at IS NULL;
 RETURN FOUND AND r.binding=p;
END $f$;

CREATE OR REPLACE FUNCTION public.reality_osc_chat_exact_card_v1(owner_id uuid,channel_id uuid,request_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
DECLARE r record; b jsonb; s jsonb;
BEGIN
 SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1 q WHERE q.request_id=$3
  AND q.channel_id=$2 AND q.binding->'scope'->>'owner'=$1::text;
 IF NOT FOUND THEN RETURN NULL; END IF;
 b:=reality_internal.read_current_osc_advisory_basis_v1(r.binding->'loc');
 s:=b->'signedScope';
 IF s IS NULL OR (r.binding->'scope',r.binding->>'projectionDigest',r.binding->>'deliveryReceipt')
  IS DISTINCT FROM (reality_internal.osc_scope_identity_v1(s), s->>'projectionDigest',s->>'deliveryReceipt')
  OR b->>'providerCoverageStatus' IS DISTINCT FROM 'EXPLICIT_CAPPED_INQUIRY'
  OR b->'currentOwnerPermit'->>'approved'='true' THEN RETURN NULL; END IF;
 RETURN pg_catalog.jsonb_build_object('status','OSC_EXACT_REASONING_REQUEST_CURRENT','requestId',r.request_id,
  'owner',$1,'channelId',$2,'fingerprint',r.fingerprint,'requestDigest',r.request_digest,'head',s->'head',
  'authorityDoc',s->'authorityDoc','projectionDigest',s->'projectionDigest','deliveryReceipt',s->'deliveryReceipt',
  'ownerPolicyMaxCents',b->'ownerPolicyMaxCents','effect','READ_ONLY_OPERATIONAL_ADVISORY',
  'provider','OPENAI','model',r.model,'maximumCalls',1,'expiresAt',s->'expiresAt',
  'execution_authorized',false,'installation_authorized',false,'new_source_access_authorized',false);
END $f$;

CREATE OR REPLACE FUNCTION public.reality_osc_issuer_revoke_exact_v1(p_kind text,p_id text) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $f$
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true THEN RETURN false; END IF;
 IF p_kind='READ_GRANT' THEN
  UPDATE reality_internal.osc_current_read_grants_v1 SET revoked_at=pg_catalog.clock_timestamp()
   WHERE id::text=p_id AND revoked_at IS NULL;
 ELSIF p_kind='PROVIDER_COVERAGE' THEN
  UPDATE reality_internal.osc_current_read_grants_v1 SET provider_coverage_revoked_at=pg_catalog.clock_timestamp()
   WHERE binding->'providerCoverage'->>'providerCoverageReceipt'=p_id AND provider_coverage_revoked_at IS NULL;
 ELSIF p_kind='CAPPED_PERMIT' THEN
  UPDATE reality_internal.osc_confirmed_owner_caps_v1 SET revoked_at=pg_catalog.clock_timestamp()
   WHERE permit_receipt=p_id AND revoked_at IS NULL;
 ELSE RETURN false; END IF;
 RETURN FOUND;
END $f$;

CREATE OR REPLACE FUNCTION public.reality_osc_exact_advisory_ledger_v1(p_phase text,p jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $body$
DECLARE basis jsonb; s jsonb; l jsonb; sig jsonb; bind jsonb; permit jsonb; req jsonb;
 k text; d text; verification jsonb; amount bigint; a record; r record; invocation record; pkt jsonb; standing boolean; coverage jsonb;
BEGIN
 IF reality_internal.isolated_checkpoint_database_identity_v1() IS DISTINCT FROM true
 OR pg_catalog.jsonb_typeof(p) IS DISTINCT FROM 'object'
 OR pg_catalog.octet_length(p::text)>290000
 OR p_phase IS NULL OR p_phase NOT IN ('scope','projection','read_advisory','append_advisory','prepare_reasoning',
                    'read_permit','reserve','record_response','check_invocation','claim_provider_dispatch') THEN RETURN NULL; END IF;
 l:=CASE WHEN p_phase='scope' THEN p ELSE p->'loc' END;
 IF pg_catalog.jsonb_typeof(l) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 basis:=reality_internal.read_current_osc_advisory_basis_v1(l);
 s:=basis->'signedScope';
 IF s->>'status' IS DISTINCT FROM 'CURRENT_SIGNED_OPERATIONAL_ADVISORY_SCOPE'
 OR s->>'verified_signed_delivery' IS DISTINCT FROM 'true'
 OR s->>'current' IS DISTINCT FROM 'true' OR s->>'scope_verified' IS DISTINCT FROM 'true'
 OR (s->>'obligationOpen' IS DISTINCT FROM 'true' AND s->>'subjectKind' IS DISTINCT FROM 'SYSTEM_SCOPE')
 OR s->>'read_only' IS DISTINCT FROM 'true'
 OR s->>'execution_authorized' IS DISTINCT FROM 'false' OR s->>'installation_authorized' IS DISTINCT FROM 'false'
 OR s->>'effect' IS DISTINCT FROM 'READ_ONLY_OPERATIONAL_ADVISORY'
 OR NOT coalesce((s->>'expiresAt')::timestamptz>pg_catalog.clock_timestamp(),false)
 OR s->>'wake' IS DISTINCT FROM l->>'eventId' OR s->>'eventId' IS DISTINCT FROM l->>'eventId'
 OR s->>'deployment' IS DISTINCT FROM l->>'deployment' OR s->>'deliveryNonce' IS DISTINCT FROM l->>'deliveryNonce'
 THEN RETURN NULL; END IF;
 -- Independently bind the admitted scope to the existing Spine tip.
  PERFORM 1 FROM public.universe_events e
   WHERE e.continuity_root_id=(s->>'root')::uuid AND e.worldline_id=(s->>'worldline')::uuid
     AND 'sha256:'||e.lineage_hash=s->>'head'
     AND NOT EXISTS(SELECT FROM public.universe_events n
      WHERE n.continuity_root_id=e.continuity_root_id AND n.worldline_id=e.worldline_id
      AND n.parent_event_id=e.event_id)
   FOR SHARE OF e;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF p_phase='scope' THEN RETURN s; END IF;
 sig:=pg_catalog.jsonb_build_object('owner',s->'owner','root',s->'root','worldline',s->'worldline',
  'obligation',s->'obligation','head',s->'head','revision',s->'revision','authorityDoc',s->'authorityDoc',
  'ledgerScope',s->'ledgerScope','wake',s->'wake','observedAt',s->'observedAt');
 bind:=pg_catalog.jsonb_build_object('loc',l,'scope',sig,'projectionDigest',s->'projectionDigest',
       'deliveryReceipt',s->'deliveryReceipt');
 IF (p->'scope',p->'projectionDigest',p->'deliveryReceipt') IS DISTINCT FROM
   (sig,s->'projectionDigest',s->'deliveryReceipt') THEN RETURN NULL; END IF;
 IF p_phase='projection' THEN RETURN basis->'projection'; END IF;
 k:=p->>'key'; d:=p->>'requestDigest';
 IF coalesce(k,'')!~'^sha256:[a-f0-9]{64}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'
 THEN RETURN NULL; END IF;
 IF p_phase='read_advisory' THEN
  SELECT * INTO a FROM reality_internal.osc_exact_advisory_receipts_v1 WHERE receipt_key=k AND binding=bind;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN a.record;
 END IF;
 IF p_phase='append_advisory' THEN
  IF p->>'originalRemainsOpen' IS DISTINCT FROM 'true'
  OR p->'first'->>'raw_content_digest' IS DISTINCT FROM p->>'input'
  OR p->'final'->>'raw_content_digest' IS DISTINCT FROM p->>'output'
  OR p->'final'->>'parent_packet_id' IS DISTINCT FROM p->'first'->>'packet_id'
  OR p->'first'->>'source_ref' IS DISTINCT FROM s->>'obligation'
  OR p->'final'->>'source_ref' IS DISTINCT FROM k
  OR p->'first'->>'source' IS DISTINCT FROM 'OPERATIONAL_CONTINUITY_READBACK'
  OR p->'final'->>'source' IS DISTINCT FROM 'MODEL_INVESTIGATION'
  OR p->'first'->>'execution_authorized' IS DISTINCT FROM 'false'
  OR p->'final'->>'execution_authorized' IS DISTINCT FROM 'false'
  OR p->'first'->>'semantic_accuracy_verified' IS DISTINCT FROM 'false'
  OR p->'final'->>'semantic_accuracy_verified' IS DISTINCT FROM 'false'
  OR pg_catalog.jsonb_typeof(p->'advisory') IS DISTINCT FROM 'object'
  THEN RETURN NULL; END IF;
  -- Re-read the metered response and match the actual output, not just its
  -- provider ID. A worker cannot use a real invocation as cover for a
  -- different advisory, an independently verified finding or an action.
  SELECT i.* INTO invocation FROM reality_internal.osc_exact_reasoning_invocations_v1 i
   WHERE i.request_key=k AND i.binding=bind AND i.response->'data'->>'id'=p->>'responseId';
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT pg_catalog.jsonb_agg(c) INTO verification
   FROM pg_catalog.jsonb_array_elements(invocation.response->'data'->'output') m
   CROSS JOIN LATERAL pg_catalog.jsonb_array_elements(
    CASE WHEN m->>'type'='message' THEN m->'content' ELSE '[]'::jsonb END) c;
  IF pg_catalog.jsonb_array_length(verification) IS DISTINCT FROM 1
   OR verification->0->>'type' IS DISTINCT FROM 'output_text'
   OR (verification->0->>'text')::jsonb IS DISTINCT FROM p->'advisory'
   THEN RETURN NULL; END IF;
  pkt:=pg_catalog.jsonb_build_object('key',k,'head',s->'head','obligation',s->'obligation',
        'projectionDigest',s->'projectionDigest','input',p->'input','output',p->'output',
        'advisory',p->'advisory','first',p->'first','final',p->'final',
        'original_job_completed',false,'independently_verified',false,'execution_authorized',false,
        'durable',true);
  verification:=pg_catalog.to_jsonb('sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pkt::text,'UTF8')),'hex'));
  INSERT INTO reality_internal.osc_exact_advisory_receipts_v1
   (receipt_key,binding,input_digest,output_digest,receipt_digest,record)
   VALUES(k,bind,p->>'input',p->>'output',verification#>>'{}',pkt||pg_catalog.jsonb_build_object('receipt',verification))
   ON CONFLICT DO NOTHING;
  SELECT * INTO a FROM reality_internal.osc_exact_advisory_receipts_v1 WHERE receipt_key=k AND binding=bind;
  IF NOT FOUND OR a.record-'receipt' IS DISTINCT FROM pkt THEN RETURN NULL; END IF;
  RETURN a.record;
 END IF;
 IF coalesce(d,'')!~'^sha256:[a-f0-9]{64}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'
 OR coalesce(p->>'model','')!~'^[A-Za-z0-9][A-Za-z0-9._-]{1,70}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

 THEN RETURN NULL; END IF;
 IF p_phase='prepare_reasoning' THEN
  IF (p->>'channelId',p->>'effect',p->>'provider') IS DISTINCT FROM
   (s->>'channelId','READ_ONLY_OPERATIONAL_ADVISORY','OPENAI') THEN RETURN NULL; END IF;
  INSERT INTO reality_internal.osc_exact_reasoning_requests_v1
   (request_key,binding,request_digest,channel_id,fingerprint,model)
   VALUES(k,bind,d,(p->>'channelId')::uuid,
    'sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
     pg_catalog.jsonb_build_array(bind,k,d,p->>'model','OPENAI','READ_ONLY_OPERATIONAL_ADVISORY')::text,'UTF8')),'hex'),p->>'model')
   ON CONFLICT DO NOTHING;
  SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1
   WHERE request_key=k AND request_digest=d AND binding=bind AND channel_id=(s->>'channelId')::uuid
     AND model=p->>'model' FOR SHARE;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN pg_catalog.jsonb_build_object('status','OSC_EXACT_REQUEST_STAGED_NOT_APPROVED',
    'owner',s->'owner','channelId',r.channel_id,'requestId',r.request_id,'requestDigest',r.request_digest,
    'fingerprint',r.fingerprint,'expiresAt',s->'expiresAt',
    'providerCoverageStatus',basis->'providerCoverageStatus','effect','READ_ONLY_OPERATIONAL_ADVISORY',
    'execution_authorized',false,'installation_authorized',false,'new_source_access_authorized',false);
 END IF;
 SELECT * INTO r FROM reality_internal.osc_exact_reasoning_requests_v1
  WHERE request_key=k AND request_digest=d AND binding=bind AND model=p->>'model' FOR SHARE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- This receipt is from the existing authenticated Reality Chat issuer, not
 -- the pending draft, wake, old Work budget or SQL worker.
 coverage:=basis->'providerCoverage';
 standing:=coalesce(basis->>'providerCoverageStatus'='CURRENT_EXISTING_PROVIDER_COVERAGE' AND
   coverage->>'model'=r.model,false);
 IF standing THEN
  permit:=pg_catalog.jsonb_build_object('status','EXACT_EXISTING_OSC_PROVIDER_COVERAGE_CURRENT',
   'approved',true,'approval_surface','EXISTING_PROVIDER_COVERAGE','provider','OPENAI',
   'effect','READ_ONLY_OPERATIONAL_ADVISORY','read_only',true,'execution_authorized',false,
   'installation_authorized',false,'maximumCalls',1,'fingerprint',r.fingerprint,'requestId',r.request_id,
   'key',r.request_key,'requestDigest',r.request_digest,'model',r.model,'channelId',r.channel_id,
   'providerCoverageReceipt',coverage->'providerCoverageReceipt','providerProject',coverage->'providerProject',
   'permitReceipt','sha256:'||pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
    pg_catalog.jsonb_build_array(r.fingerprint,coverage->'providerCoverageReceipt','EXISTING_PROVIDER_COVERAGE')::text,'UTF8')),'hex'),
   'expiresAt',LEAST((coverage->>'expiresAt')::bigint,
    pg_catalog.floor(pg_catalog.date_part('epoch',(s->>'expiresAt')::timestamptz)*1000)::bigint));
 ELSE
  -- Preserve an already explicitly authorized capped inquiry, not a fallback
  -- when an existing provider grant was withdrawn or cannot be proved.
  IF basis->>'providerCoverageStatus' IS DISTINCT FROM 'EXPLICIT_CAPPED_INQUIRY' THEN RETURN NULL; END IF;
  permit:=basis->'currentOwnerPermit';
 END IF;
 IF permit->>'status' IS DISTINCT FROM (CASE WHEN standing THEN 'EXACT_EXISTING_OSC_PROVIDER_COVERAGE_CURRENT'
   ELSE 'EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT' END)
 OR permit->>'approved' IS DISTINCT FROM 'true'
 OR permit->>'approval_surface' IS DISTINCT FROM (CASE WHEN standing THEN 'EXISTING_PROVIDER_COVERAGE' ELSE 'REALITY_CHAT' END)
 OR permit->>'provider' IS DISTINCT FROM 'OPENAI' OR permit->>'effect' IS DISTINCT FROM 'READ_ONLY_OPERATIONAL_ADVISORY'
 OR permit->>'read_only' IS DISTINCT FROM 'true' OR permit->>'execution_authorized' IS DISTINCT FROM 'false'
 OR permit->>'installation_authorized' IS DISTINCT FROM 'false'
 OR permit->>'maximumCalls' IS DISTINCT FROM '1'
 OR permit->>'fingerprint' IS DISTINCT FROM r.fingerprint OR permit->>'requestId' IS DISTINCT FROM r.request_id::text
 OR permit->>'key' IS DISTINCT FROM k OR permit->>'requestDigest' IS DISTINCT FROM d
 OR permit->'model' IS DISTINCT FROM p->'model'
 OR permit->'channelId' IS DISTINCT FROM s->'channelId'
 OR NOT coalesce((permit->>'expiresAt')::bigint>pg_catalog.date_part('epoch',pg_catalog.clock_timestamp())*1000,false)
 OR coalesce(permit->>'permitReceipt','')!~'^sha256:[a-f0-9]{64}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

 OR (NOT standing AND coalesce((permit->>'capCents')::bigint,0) NOT BETWEEN 1 AND 1000000) THEN RETURN NULL; END IF;
 IF p_phase='read_permit' THEN
  RETURN permit||sig||pg_catalog.jsonb_build_object('projectionDigest',s->'projectionDigest',
     'deliveryReceipt',s->'deliveryReceipt','deployment',s->'deployment');
 END IF;
 IF p->>'permitReceipt' IS DISTINCT FROM permit->>'permitReceipt' THEN RETURN NULL; END IF;
 req:=pg_catalog.jsonb_build_object('key',k,'permitReceipt',p->'permitReceipt','requestDigest',d,'binding',bind,
      'model',permit->'model','provider','OPENAI','approval_surface',permit->'approval_surface','read_only',true,
      'execution_authorized',false,'installation_authorized',false);
 IF standing THEN req:=req||pg_catalog.jsonb_build_object('providerCoverageReceipt',permit->'providerCoverageReceipt',
   'providerProject',permit->'providerProject'); END IF;
 IF p_phase='reserve' THEN
  SELECT * INTO invocation FROM reality_internal.osc_exact_reasoning_invocations_v1 WHERE request_key=k;
  IF FOUND THEN
   IF invocation.binding IS DISTINCT FROM bind OR invocation.permit_receipt IS DISTINCT FROM p->>'permitReceipt'
      OR invocation.provider_coverage_receipt IS DISTINCT FROM permit->>'providerCoverageReceipt'
      OR invocation.request_key<>k OR invocation.request_digest<>d
      OR invocation.response IS NULL THEN RETURN NULL; END IF;
   RETURN req||pg_catalog.jsonb_build_object('status','OSC_NATIVE_RESPONSE_RECOVERED','response',invocation.response);
  END IF;
  -- Conservative input bound uses issuer-approved model-specific cost data.
  -- A missing/unverified quote, unknown price or unbounded request fails closed.
  IF coalesce((p->>'requestBytes')::bigint,0) NOT BETWEEN 1 AND 14000
   OR coalesce((p->>'maxOutputTokens')::bigint,0) NOT BETWEEN 1 AND 1200
   THEN RETURN NULL; END IF;
  IF NOT standing THEN
   IF permit->'verified_quote'->>'authority_current' IS DISTINCT FROM 'true'
   OR permit->'verified_quote'->>'model' IS DISTINCT FROM p->>'model'
   OR permit->'verified_quote'->>'requestDigest' IS DISTINCT FROM d
   OR permit->'verified_quote'->'maxOutputTokens' IS DISTINCT FROM p->'maxOutputTokens'
   OR coalesce((permit->'verified_quote'->>'reserved_microusd')::bigint,0)<=0 THEN RETURN NULL; END IF;
  amount:=(permit->'verified_quote'->>'reserved_microusd')::bigint;
   IF amount>(permit->>'capCents')::bigint*10000 THEN RETURN NULL; END IF;
  END IF;
  INSERT INTO reality_internal.osc_exact_reasoning_invocations_v1
    (permit_receipt,binding,request_key,request_digest,reserved_microusd,provider_coverage_receipt,provider_call_bounds)
   VALUES(p->>'permitReceipt',bind,k,d,amount,permit->>'providerCoverageReceipt',
     CASE WHEN standing THEN pg_catalog.jsonb_build_object('requestBytes',p->'requestBytes',
       'maxOutputTokens',p->'maxOutputTokens') ELSE NULL END)
   ON CONFLICT DO NOTHING RETURNING * INTO invocation;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN req||pg_catalog.jsonb_build_object('status','EXACT_NATIVE_METER_INVOKE_ONCE','invocationId',invocation.invocation_id);
 END IF;
 SELECT * INTO invocation FROM reality_internal.osc_exact_reasoning_invocations_v1
 WHERE permit_receipt=p->>'permitReceipt' AND invocation_id::text=p->>'invocationId' AND binding=bind
 AND request_key=k AND request_digest=d FOR UPDATE;
 IF NOT FOUND OR invocation.provider_coverage_receipt IS DISTINCT FROM permit->>'providerCoverageReceipt'
  THEN RETURN NULL; END IF;
 IF p_phase='check_invocation' THEN
  IF invocation.response IS NOT NULL OR (standing AND invocation.provider_dispatch_claimed_at IS NOT NULL) THEN RETURN NULL; END IF;
  RETURN req||pg_catalog.jsonb_build_object('status','OSC_NATIVE_INVOCATION_CURRENT','invocationId',invocation.invocation_id);
 END IF;
 -- Only the bound server-side effect port consumes this one-use claim.
 -- It proves intent to dispatch, not provider receipt or successful charge.
 IF p_phase='claim_provider_dispatch' THEN
  IF NOT standing OR invocation.response IS NOT NULL OR invocation.provider_dispatch_claimed_at IS NOT NULL
   OR invocation.provider_call_bounds IS DISTINCT FROM pg_catalog.jsonb_build_object(
      'requestBytes',p->'requestBytes','maxOutputTokens',p->'maxOutputTokens')
   THEN RETURN NULL; END IF;
  UPDATE reality_internal.osc_exact_reasoning_invocations_v1 SET provider_dispatch_claimed_at=pg_catalog.clock_timestamp()
   WHERE invocation_id=invocation.invocation_id AND provider_dispatch_claimed_at IS NULL;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN req||pg_catalog.jsonb_build_object('status','OSC_NATIVE_PROVIDER_DISPATCH_CLAIMED','invocationId',invocation.invocation_id);
 END IF;
 IF p_phase='record_response' AND (NOT standing OR invocation.provider_dispatch_claimed_at IS NOT NULL)
    AND p->'response'->>'status'='UNTRUSTED_ADVISORY_ONLY'
    AND p->'response'->>'production_changed'='false'
    AND p->'response'->'data'->>'model'=permit->>'model'
    AND p->'response'->'data'->'usage'->>'input_tokens'~'^[0-9]{1,6}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

    AND p->'response'->'data'->'usage'->>'output_tokens'~'^[0-9]{1,6}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

    AND (standing OR (p->'response'->'data'->'usage'->>'input_tokens')::bigint<=(permit->'verified_quote'->>'inputTokens')::bigint)
    AND (p->'response'->'data'->'usage'->>'output_tokens')::bigint<=CASE WHEN standing THEN (invocation.provider_call_bounds->>'maxOutputTokens')::bigint
      ELSE (permit->'verified_quote'->>'maxOutputTokens')::bigint END
    AND p->'response'->'data'->>'id'~'^resp_[A-Za-z0-9_-]{4,160}p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'

    AND (invocation.response IS NULL OR invocation.response=p->'response') THEN
  UPDATE reality_internal.osc_exact_reasoning_invocations_v1 SET response=p->'response'
   WHERE invocation_id=invocation.invocation_id AND response IS NULL;
  RETURN pg_catalog.jsonb_build_object('status','OSC_NATIVE_RESPONSE_RECORDED','invocationId',invocation.invocation_id);
 END IF;
 RETURN NULL;
END $body$;
OSC_COVERAGE_MIGRATION
cat >> "$pg_dir/standing-coverage.sql" <<'OSC_COVERAGE_FIXTURE'
-- Disposable PostgreSQL only. All IDs/project/coverage/response are synthetic.
-- No provider connection, real credentials, or real independent verdict.
DO $test$
DECLARE
 o text:='10000000-0000-4000-8000-000000000001';
 r text:='10000000-0000-4000-8000-000000000002';
 w text:='10000000-0000-4000-8000-000000000003';
 ch text:='10000000-0000-4000-8000-000000000004';
 gid uuid:='10000000-0000-4000-8000-000000000005';
 eid text:='10000000-0000-4000-8000-000000000006';
 nonce text:='10000000-0000-4000-8000-000000000007';
 dep text:='dpl_fixtureOnly123';
 model text:='gpt-fixture';
 h text:='sha256:'||repeat('1',64);
 a text:='sha256:'||repeat('2',64);
 ledger text:='sha256:'||repeat('3',64);
 cov text:='sha256:'||repeat('4',64);
 pd text:='sha256:'||repeat('5',64);
 dr text:='sha256:'||repeat('6',64);
 k text:='sha256:'||repeat('7',64);
 d text:='sha256:'||repeat('8',64);
 now_iso text:=clock_timestamp()::text;
 exp timestamptz:=clock_timestamp()+interval '15 minutes';
 g jsonb; base_g jsonb; c jsonb; s jsonb; l jsonb; b jsonb; p jsonb;
 stage jsonb; permit jsonb; reserve jsonb; rp jsonb; claim jsonb; response jsonb; x jsonb;
BEGIN
 INSERT INTO public.universe_events(event_id,continuity_root_id,worldline_id,lineage_hash)
 VALUES(eid::uuid,r::uuid,w::uuid,repeat('1',64));
 base_g:=jsonb_build_object('grantId',gid,'owner',o,'root',r,'worldline',w,'channelId',ch,'deployment',dep,
 'authorityDoc',a,'ledgerScope',ledger,'subjectKind','SYSTEM_SCOPE','standingMandate',true,
 'notAfter',exp,'effect','READ_ONLY_OPERATIONAL_ADVISORY','execution_authorized',false,'installation_authorized',false);
 c:=jsonb_build_object('status','CURRENT_EXISTING_OPENAI_PROVIDER_COVERAGE','provider','OPENAI','owner',o,'deployment',dep,
 'authorityDoc',a,'providerCoverageReceipt',cov,'providerProject','proj_fixtureonly','model',model,
 'expiresAt',floor(extract(epoch from exp)*1000)::bigint,'existingBillingAuthorized',true,'independentlyVerified',true,
 'revoked',false,'extraBillingAuthorized',false,'execution_authorized',false,'installation_authorized',false,'new_source_access_authorized',false);
 g:=base_g||jsonb_build_object('providerCoverage',c);
 -- Native ACL evaluation plus exact grant checks under the existing issuer role.
 EXECUTE 'SET LOCAL ROLE reality_osc_issuer_runtime';
 IF public.reality_osc_issuer_register_read_grant_v1(base_g||jsonb_build_object('providerCoverage',c||'{"provider":"OTHER"}'::jsonb)) IS DISTINCT FROM false THEN RAISE EXCEPTION 'wrong provider accepted'; END IF;
 IF public.reality_osc_issuer_register_read_grant_v1(base_g||jsonb_build_object('providerCoverage',c||'{"independentlyVerified":false}'::jsonb)) IS DISTINCT FROM false THEN RAISE EXCEPTION 'unverified coverage accepted'; END IF;
 IF public.reality_osc_issuer_register_read_grant_v1(base_g||jsonb_build_object('providerCoverage',c||'{"expiresAt":1000000000000}'::jsonb)) IS DISTINCT FROM false THEN RAISE EXCEPTION 'expired coverage accepted'; END IF;
 IF public.reality_osc_issuer_register_read_grant_v1(base_g||jsonb_build_object('providerCoverage',c||'{"extraBillingAuthorized":true}'::jsonb)) IS DISTINCT FROM false THEN RAISE EXCEPTION 'extra billing accepted'; END IF;
 IF public.reality_osc_issuer_register_read_grant_v1(base_g||jsonb_build_object('providerCoverage',c||'{"owner":"10000000-0000-4000-8000-000000000099"}'::jsonb)) IS DISTINCT FROM false THEN RAISE EXCEPTION 'foreign owner accepted'; END IF;
 IF public.reality_osc_issuer_register_read_grant_v1(g||'{"ownerPolicyMaxCents":25}'::jsonb) IS DISTINCT FROM false THEN RAISE EXCEPTION 'standing grant acquired app cap'; END IF;
 IF public.reality_osc_issuer_register_read_grant_v1(g) IS DISTINCT FROM true THEN RAISE EXCEPTION 'standing grant denied'; END IF;
 RAISE NOTICE 'PASS 7 issuer standing coverage and negative checks';
 EXECUTE 'RESET ROLE';
 IF NOT EXISTS(SELECT FROM reality_internal.osc_current_read_grants_v1 WHERE id=gid AND owner_policy_max_cents IS NULL) THEN RAISE EXCEPTION 'no-cap grant not saved'; END IF;
 s:=jsonb_build_object('owner',o,'root',r,'worldline',w,'obligation','system:'||r,'head',h,'revision',1,'authorityDoc',a,
 'ledgerScope',ledger,'wake',eid,'observedAt',now_iso,'expiresAt',exp,'eventId',eid,'deliveryNonce',nonce,'deployment',dep,
 'channelId',ch,'projectionDigest',pd,'deliveryReceipt',dr,'subjectKind','SYSTEM_SCOPE','status','CURRENT_SIGNED_OPERATIONAL_ADVISORY_SCOPE',
 'verified_signed_delivery',true,'current',true,'scope_verified',true,'read_only',true,'effect','READ_ONLY_OPERATIONAL_ADVISORY',
 'execution_authorized',false,'installation_authorized',false);
 EXECUTE 'SET LOCAL ROLE reality_osc_trigger_runtime';
 IF public.reality_osc_ingest_verified_wake_v1(gid,s,'{"fixture":true}'::jsonb) IS DISTINCT FROM true THEN RAISE EXCEPTION 'wake not accepted'; END IF;
 EXECUTE 'RESET ROLE';
 l:=jsonb_build_object('eventId',eid,'deliveryNonce',nonce,'deployment',dep);
 b:=jsonb_build_object('loc',l,'scope',reality_internal.osc_scope_identity_v1(s),'projectionDigest',pd,'deliveryReceipt',dr);
 p:=b||jsonb_build_object('key',k,'requestDigest',d,'model',model,'channelId',ch,'provider','OPENAI','effect','READ_ONLY_OPERATIONAL_ADVISORY');
 EXECUTE 'SET LOCAL ROLE reality_osc_worker_runtime';
 IF public.reality_osc_exact_advisory_ledger_v1('scope',l)->>'owner' IS DISTINCT FROM o THEN RAISE EXCEPTION 'scope failed'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('projection',b) IS DISTINCT FROM '{"fixture":true}'::jsonb THEN RAISE EXCEPTION 'projection missing'; END IF;
 stage:=public.reality_osc_exact_advisory_ledger_v1('prepare_reasoning',p);
 IF stage->>'providerCoverageStatus' IS DISTINCT FROM 'CURRENT_EXISTING_PROVIDER_COVERAGE' THEN RAISE EXCEPTION 'not standing stage: %', stage; END IF;
 permit:=public.reality_osc_exact_advisory_ledger_v1('read_permit',p);
 IF permit->>'status' IS DISTINCT FROM 'EXACT_EXISTING_OSC_PROVIDER_COVERAGE_CURRENT' OR permit ? 'capCents' OR permit->>'providerProject' IS DISTINCT FROM 'proj_fixtureonly' THEN RAISE EXCEPTION 'standing permit missing'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('read_permit',p||'{"model":"gpt-other"}'::jsonb) IS NOT NULL THEN RAISE EXCEPTION 'wrong model'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('read_permit',p||jsonb_build_object('requestDigest',h)) IS NOT NULL THEN RAISE EXCEPTION 'wrong digest'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('read_permit',jsonb_set(p,'{scope,owner}','"10000000-0000-4000-8000-000000000099"')) IS NOT NULL THEN RAISE EXCEPTION 'wrong owner'; END IF;
 rp:=p||jsonb_build_object('permitReceipt',permit->>'permitReceipt','requestBytes',100,'maxOutputTokens',20);
 IF public.reality_osc_exact_advisory_ledger_v1('reserve',rp||'{"maxOutputTokens":1201}'::jsonb) IS NOT NULL THEN RAISE EXCEPTION 'oversized call'; END IF;
 reserve:=public.reality_osc_exact_advisory_ledger_v1('reserve',rp);
 IF reserve->>'status' IS DISTINCT FROM 'EXACT_NATIVE_METER_INVOKE_ONCE' THEN RAISE EXCEPTION 'reserve failed: %', reserve; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('reserve',rp) IS NOT NULL THEN RAISE EXCEPTION 'duplicate reservation'; END IF;
 rp:=rp||jsonb_build_object('invocationId',reserve->>'invocationId');
 IF public.reality_osc_exact_advisory_ledger_v1('check_invocation',rp)->>'status' IS DISTINCT FROM 'OSC_NATIVE_INVOCATION_CURRENT' THEN RAISE EXCEPTION 'invocation not current'; END IF;
 response:=jsonb_build_object('status','UNTRUSTED_ADVISORY_ONLY','production_changed',false,'data',
 jsonb_build_object('id','resp_fixture_advisory','model',model,'status','completed','usage',jsonb_build_object('input_tokens',100,'output_tokens',12),
 'output',jsonb_build_array(jsonb_build_object('type','message','content',jsonb_build_array(jsonb_build_object('type','output_text','text','{"fixture":"advisory"}'))))));
 IF public.reality_osc_exact_advisory_ledger_v1('record_response',rp||jsonb_build_object('response',response)) IS NOT NULL THEN RAISE EXCEPTION 'response before dispatch claim accepted'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('claim_provider_dispatch',rp||'{"requestBytes":101}'::jsonb) IS NOT NULL THEN RAISE EXCEPTION 'wrong call bounds'; END IF;
 claim:=public.reality_osc_exact_advisory_ledger_v1('claim_provider_dispatch',rp);
 IF claim->>'status' IS DISTINCT FROM 'OSC_NATIVE_PROVIDER_DISPATCH_CLAIMED' THEN RAISE EXCEPTION 'dispatch claim missing'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('claim_provider_dispatch',rp) IS NOT NULL THEN RAISE EXCEPTION 'duplicate dispatch'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('check_invocation',rp) IS NOT NULL THEN RAISE EXCEPTION 'claimed invocation still dispatchable'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('record_response',rp||jsonb_build_object('response',jsonb_set(response,'{data,usage,output_tokens}','21'))) IS NOT NULL THEN RAISE EXCEPTION 'excess usage accepted'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('record_response',rp||jsonb_build_object('response',response))->>'status' IS DISTINCT FROM 'OSC_NATIVE_RESPONSE_RECORDED' THEN RAISE EXCEPTION 'receipt not recorded'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('reserve',rp)->'response' IS DISTINCT FROM response THEN RAISE EXCEPTION 'completed reply not recovered'; END IF;
 RAISE NOTICE 'PASS standing grant, scope, projection, exact request, reservation, independent dispatch claim, usage recording and no replay';
 EXECUTE 'RESET ROLE';
 IF NOT EXISTS(SELECT FROM reality_internal.osc_exact_reasoning_invocations_v1 WHERE request_key=k AND reserved_microusd IS NULL AND provider_dispatch_claimed_at IS NOT NULL AND response IS NOT NULL) THEN RAISE EXCEPTION 'expected usage receipt missing'; END IF;
 IF EXISTS(SELECT FROM reality_internal.osc_confirmed_owner_caps_v1) THEN RAISE EXCEPTION 'new cap created'; END IF;
 EXECUTE 'SET LOCAL ROLE reality_osc_issuer_runtime';
 IF public.reality_osc_chat_exact_card_v1(o::uuid,ch::uuid,(stage->>'requestId')::uuid) IS NOT NULL THEN RAISE EXCEPTION 'unneeded owner card'; END IF;
 IF public.reality_osc_issuer_revoke_exact_v1('PROVIDER_COVERAGE',cov) IS DISTINCT FROM true THEN RAISE EXCEPTION 'provider revoke failed'; END IF;
 EXECUTE 'RESET ROLE';
 EXECUTE 'SET LOCAL ROLE reality_osc_worker_runtime';
 IF public.reality_osc_exact_advisory_ledger_v1('read_permit',p) IS NOT NULL THEN RAISE EXCEPTION 'withdrawn permit'; END IF;
 IF public.reality_osc_exact_advisory_ledger_v1('projection',b) IS DISTINCT FROM '{"fixture":true}'::jsonb THEN RAISE EXCEPTION 'revoking billing withdrew memory'; END IF;
 EXECUTE 'RESET ROLE';
 IF EXISTS(SELECT FROM pg_roles z WHERE z.rolname IN ('anon','authenticated','service_role') AND
   (has_function_privilege(z.rolname,'public.reality_osc_exact_advisory_ledger_v1(text,jsonb)','EXECUTE') OR
    has_function_privilege(z.rolname,'public.reality_osc_issuer_register_read_grant_v1(jsonb)','EXECUTE'))) THEN RAISE EXCEPTION 'broad role gained access'; END IF;
 IF has_function_privilege('reality_osc_worker_runtime','public.reality_osc_issuer_register_read_grant_v1(jsonb)','EXECUTE') THEN RAISE EXCEPTION 'worker is issuer'; END IF;
 RAISE NOTICE 'PASS no cap/card, coverage-only revocation, retained read scope, broad role and cross-lane denials';
END $test$;
ROLLBACK;
OSC_COVERAGE_FIXTURE
admin -f "$pg_dir/standing-coverage.sql"
[[ $(admin -c "select count(*) from information_schema.columns where table_schema='reality_internal' and table_name='osc_exact_reasoning_invocations_v1' and column_name in ('provider_coverage_receipt','provider_dispatch_claimed_at')") == 0 ]]
echo "PASS existing provider coverage migration transaction rolled back completely; no provider or hosted mutation"
p=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
printf "ALTER ROLE reality_osc_worker_runtime LOGIN PASSWORD '%s';\n" "$p" | admin
admin -c "create table public.fixture_preserved (value text);
insert into public.fixture_preserved values ('pre-existing');
insert into reality_internal.osc_exact_advisory_receipts_v1(receipt_key,binding,input_digest,output_digest,receipt_digest,record)
 values('sha256:'||repeat('1',64),'{}','sha256:'||repeat('2',64),'sha256:'||repeat('3',64),'sha256:'||repeat('4',64),'{\"durable\":true,\"fixture\":true}');"
receipt(){ admin -c "select encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') from reality_internal.osc_exact_advisory_receipts_v1 t"; }
before=$(receipt)
worker(){ PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 "$@"; }
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Exercise the identity guard on the fixture before applying a permitted rollback.
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select false';"
if admin -f "$root/sql/reality-osc-passive-rollback-v1.sql" >"$pg_dir/wrong.log" 2>&1; then exit 1; fi
grep -q 'OSC rollback requires the exact isolated database' "$pg_dir/wrong.log"
admin -c "create or replace function reality_internal.isolated_checkpoint_database_identity_v1() returns boolean language sql as 'select true';"
[[ $(worker -c "select public.reality_osc_exact_advisory_ledger_v1('scope','{}') is null") == t ]]
# Hold a connection open across rollback; it must lose future access too.
mkfifo "$pg_dir/worker.in"
exec 8<>"$pg_dir/worker.in"
PGPASSWORD="$p" psql -X -w -U reality_osc_worker_runtime -Atq -v ON_ERROR_STOP=1 \
 -v VERBOSITY=verbose <"$pg_dir/worker.in" >"$pg_dir/worker.log" 2>&1 & pid=$!
printf "select 'pre-existing-session-attached';\n" >&8
for i in $(seq 1 40); do grep -q pre-existing-session-attached "$pg_dir/worker.log" && break; sleep .1; done
grep -q pre-existing-session-attached "$pg_dir/worker.log"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
admin -f "$root/sql/reality-osc-passive-rollback-v1.sql"
printf "select public.reality_osc_exact_advisory_ledger_v1('scope','{}');\n" >&8
if wait "$pid"; then exit 1; fi
grep -q 42501 "$pg_dir/worker.log"
if worker -c 'select 1' >"$pg_dir/new.log" 2>&1; then exit 1; fi
grep -q 'not permitted to log in' "$pg_dir/new.log"
[[ $(receipt) == "$before" ]]
[[ $(admin -c "select value from public.fixture_preserved") == pre-existing ]]
[[ $(admin -c "select count(*) from pg_roles where rolcanlogin and rolname in
 ('reality_osc_trigger_runtime','reality_osc_worker_runtime','reality_osc_issuer_runtime','reality_osc_verifier_runtime')") == 0 ]]
[[ $(admin -c "select has_function_privilege('authenticated','public.reality_owner_standalone_osc_install_v1(text,uuid,text)','EXECUTE')
 or has_function_privilege('reality_osc_preview_installer','public.reality_claim_standalone_osc_install_v1(uuid,text,text,jsonb)','EXECUTE')") == f ]]
echo 'PASS native passive rollback: wrong isolate refused, repeat safe, new and active sessions fenced, owner and installer RPCs withdrawn, durable receipt and pre-existing data preserved'
