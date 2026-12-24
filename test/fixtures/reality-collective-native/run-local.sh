#!/usr/bin/env bash
set -euo pipefail
: "${PG_BINDIR:?Set PG_BINDIR to a trusted local PostgreSQL 17 bin directory}"
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
cleanup() { "$PG_BINDIR/pg_ctl" -D "$tmp/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf -- "$tmp"; }
trap cleanup EXIT
chmod 700 "$tmp"
"$PG_BINDIR/initdb" -D "$tmp/data" --username=postgres --auth=trust >/dev/null
"$PG_BINDIR/pg_ctl" -D "$tmp/data" -l "$tmp/native.log" -o "-c listen_addresses='' -c unix_socket_directories=$tmp" -w start >/dev/null
"$PG_BINDIR/psql" -X -h "$tmp" -U postgres -d postgres -v ON_ERROR_STOP=1 -f "$here/qualification.sql"
