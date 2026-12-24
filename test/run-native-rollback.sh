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
