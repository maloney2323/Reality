#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
bindir="${PG_BINDIR:-$(pg_config --bindir 2>/dev/null || true)}"
[[ -x "$bindir/initdb" && -x "$bindir/pg_ctl" && -x "$bindir/psql" ]] || { echo 'PostgreSQL native binaries unavailable; no database contacted.' >&2; exit 69; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/osc-pg-fixture.XXXXXXXX")"
cleanup() { "$bindir/pg_ctl" -D "$tmp/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$tmp"; }
trap cleanup EXIT
"$bindir/initdb" -D "$tmp/data" -A trust --no-locale -U osc_fixture >/dev/null
"$bindir/pg_ctl" -D "$tmp/data" -l "$tmp/server.log" -o "-c listen_addresses='' -c unix_socket_directories=$tmp" -w start >/dev/null
env -u PGHOST -u PGHOSTADDR -u PGPORT -u PGSERVICE -u PGSERVICEFILE -u PGPASSWORD -u PGOPTIONS "$bindir/psql" \
 -X -h "$tmp" -U osc_fixture -d postgres -f native-osc-integration.pg.sql
