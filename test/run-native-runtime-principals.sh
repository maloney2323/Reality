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
psql -X -U postgres -v ON_ERROR_STOP=1 -Atqc 'SELECT version()'
psql -X -U postgres -qf /repo/test/native-runtime-principals-bootstrap.pg.sql
echo 'PASS effective PostgreSQL role and tracked routine privilege matrix'
declare -A pw
logins=(reality_osc_trigger_runtime reality_osc_worker_runtime reality_osc_issuer_runtime reality_osc_verifier_runtime)
caps=(reality_osc_wake_intake reality_osc_worker reality_osc_chat_issuer reality_osc_release_verifier)
# Local-only ephemeral test strings, never displayed, stored as provider
# credentials, or available to the code under test outside this container.
for login in "${logins[@]}"; do
 pw[$login]=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
 printf "ALTER ROLE %s LOGIN PASSWORD '%s';\n" "$login" "${pw[$login]}" |
   psql -X -U postgres -q -v ON_ERROR_STOP=1
done
run(){ PGPASSWORD="${pw[$1]}" psql -X -w -U "$1" -v ON_ERROR_STOP=1 -v VERBOSITY=verbose -Atqc "$2"; }
deny(){
 local err
 if err=$(run "$1" "$2" 2>&1); then echo 'FAIL expected PostgreSQL denial'; exit 1; fi
 if ! grep -q '42501' <<< "$err"; then printf '%s\n' "$err"; exit 1; fi
}
id='11111111-2222-4333-8444-555555555555'
ops=(
 "select public.reality_osc_read_exact_approval_observation_v1('{}'::jsonb) is null"
 "select public.reality_osc_exact_advisory_ledger_v1('scope','{}'::jsonb) is null"
 "select public.reality_osc_chat_exact_card_v1('$id','$id','$id') is null"
 "select public.reality_prepare_standalone_osc_install_v1('{}'::jsonb) is null"
)
for i in "${!logins[@]}"; do
 login=${logins[i]}
 [[ $(run "$login" "select session_user=current_user and current_user='$login'") == t ]]
 [[ $(run "$login" "${ops[i]}") == t ]]
 for j in "${!logins[@]}"; do
  if (( i != j )); then
   deny "$login" "${ops[j]}"
   deny "$login" "set role ${logins[j]}"
   if out=$(PGPASSWORD="${pw[$login]}" psql -X -w -U "${logins[j]}" -Atqc 'select 1' 2>&1); then
    echo 'FAIL cross-identity authentication accepted'; exit 1
   fi
   grep -q 'password authentication failed' <<< "$out"
  fi
 done
 deny "$login" "set role ${caps[i]}"
 deny "$login" "set role postgres"
 deny "$login" "set session authorization postgres"
 deny "$login" "grant reality_osc_preview_installer to $login"
 deny "$login" "select public.reality_owner_standalone_osc_install_v1('read','$id','fixture')"
 deny "$login" "select public.reality_claim_standalone_osc_install_v1('$id','fixture','install','{}'::jsonb)"
 deny "$login" "select * from reality_internal.osc_confirmed_owner_caps_v1 limit 0"
 echo "PASS $login: own operation, cross-role calls, credential substitution, escalation, owner/installer and direct table denials"
done
