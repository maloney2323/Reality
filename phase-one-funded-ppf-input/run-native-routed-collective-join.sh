#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
docker run --rm --network none -v "$here:/fixture:ro" --entrypoint bash postgres:17 -ceu '
 install -d -m 700 -o postgres -g postgres /tmp/db /tmp/socket
 gosu postgres initdb -D /tmp/db --auth-local=peer --auth-host=reject -U postgres >/dev/null
 gosu postgres pg_ctl -D /tmp/db -o "-h \"\" -k /tmp/socket" -w start >/dev/null
 cd /fixture
 gosu postgres psql -h /tmp/socket -U postgres -d postgres -X -v ON_ERROR_STOP=1 -f native-routed-collective-join.pg.sql
'
