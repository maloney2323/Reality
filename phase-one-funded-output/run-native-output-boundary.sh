#!/bin/sh
set -eu
# Caller: repository or scratch top level; requires Docker's postgres:17
# image. The database has no network, provider keys, or hosted credentials.
docker run --rm --network none -v "$PWD/phase-one-funded-output:/fixture:ro" --entrypoint bash postgres:17 -ceu '
 install -d -m 700 -o postgres -g postgres /tmp/db /tmp/socket
 gosu postgres initdb -D /tmp/db --auth-local=peer --auth-host=reject -U postgres >/dev/null
 gosu postgres pg_ctl -D /tmp/db -o "-h \"\" -k /tmp/socket" -w start
 # Only for this fixture: omit the production source equality guards because
 # its preceding schema is intentionally synthetic. Test actual new bodies.
 awk "/^DO .drift. BEGIN/{cut=1} !cut {print} /END .drift.;$/{cut=0}" /fixture/isolate-funded-output.draft.sql >/tmp/funded-output-disposable-migration.sql
 gosu postgres psql -X -v ON_ERROR_STOP=1 -h /tmp/socket -U postgres -d postgres -f /fixture/native-output-boundary.pg.sql
'
