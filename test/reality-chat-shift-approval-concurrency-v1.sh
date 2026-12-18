#!/usr/bin/env bash
set -euo pipefail
: "${PGDATABASE:?Run only in the dedicated disposable database}"
[[ "$PGDATABASE" == reality_chat_shift_approval_epoch_v1 ]] || exit 2
cd "$(dirname "$0")/.."
psql -X -q -v ON_ERROR_STOP=1 -f test/reality-chat-shift-approval-epoch-v1.sql
scratch=$(mktemp -d)
trap 'touch "$scratch/release"; wait || true; rm -rf "$scratch"' EXIT
run() { psql -X -qAt -v ON_ERROR_STOP=1 "$@"; }
race() {
 local first=$1 second=$2 mode=$3 a b found=0
 rm -f "$scratch/ready" "$scratch/release"
 PGAPPNAME=reality-fence-primary run >"$scratch/first" 2>&1 <<PSQL &
begin;
set local role service_role;
$first;
\! touch "$scratch/ready"; timeout 20 sh -c 'while test ! -e "$scratch/release"; do sleep 0.1; done'
commit;
PSQL
 a=$!
 for i in $(seq 1 100); do [[ -e "$scratch/ready" ]] && break; sleep .05; done
 [[ -e "$scratch/ready" ]] || { cat "$scratch/first"; return 1; }
 PGAPPNAME=reality-fence-contender run -c "set role service_role; $second" >"$scratch/second" 2>&1 &
 b=$!
 for i in $(seq 1 100); do
  if [[ $(run -c "select count(*) from pg_stat_activity where application_name='reality-fence-contender' and wait_event_type='Lock' and wait_event='advisory'") == 1 ]]; then
   found=1
   break
  fi
  sleep .05
 done
 touch "$scratch/release"
 wait "$a"
 if [[ $mode == duplicate ]]; then
  if wait "$b"; then echo "DUPLICATE_ACCEPTED"; return 1; fi
  grep -q 'CURRENT_OWNER_SHIFT_ALREADY_ACTIVE_NO_DUPLICATE' "$scratch/second"
 else
  wait "$b"
 fi
 [[ $found == 1 ]] || { cat "$scratch/first" "$scratch/second"; echo "DB_TRANSACTIONS_DID_NOT_CONTEND"; return 1; }
}
race 'select public.fixture_send(1,11,102)' 'select public.fixture_approve(1,11,101,1,4)' correction-first
grep -qx 'CHAT_SHIFT_PROPOSAL_SUPERSEDED' "$scratch/second"
echo 'CORRECTION_COMMITTED_FIRST_STALE_APPROVAL_REJECTED'
race 'select public.fixture_approve(2,12,201,1,4)' 'select public.fixture_send(2,12,202)' approval-first
grep -qx 'SHIFT_DURABLY_AUTHORIZED' "$scratch/first"
echo 'APPROVAL_COMMITTED_FIRST_LATER_CORRECTION_DID_NOT_REWRITE'
race 'select public.fixture_approve(3,13,301,1,4)' 'select public.fixture_approve(3,14,401,1,6)' duplicate
grep -qx 'SHIFT_DURABLY_AUTHORIZED' "$scratch/first"
echo 'SIMULTANEOUS_APPROVALS_SHARE_EXISTING_OWNER_LOCK'
run <<'PSQL'
do $$ begin
 if (select count(*) from reality_internal.governed_employee_shifts_v1)<>3
 or (select count(*) from reality_internal.governed_employee_completion_warrants_v1)<>3
 or (select count(*) from public.fixture_wakes)<>3
 or exists(select 1 from reality_internal.governed_employee_shifts_v1 where owner_id in (public.fixture_id(1),public.fixture_id(5)))
 or not exists(select 1 from reality_internal.governed_employee_shifts_v1 where owner_id=public.fixture_id(2)
  and plan_fingerprint=public.fixture_fingerprint(4) and planned_end_at='infinity')
 or not exists(select 1 from public.reality_read_execution_epoch(public.fixture_id(2),public.fixture_id(12))
  where latest_user_request_id=public.fixture_id(202) and user_message_revision=2)
 then raise exception 'WRONG_SHIFT_OR_WAKE_OUTCOME';end if;
end $$;
PSQL
echo 'EXACT_EXISTING_WARRANTS_AND_ZERO_STALE_WAKE_RECORDS'
