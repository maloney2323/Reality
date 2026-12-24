#!/usr/bin/env bash
set -euo pipefail
repo="${1:?path to readonly repository}"
out="${2:?path to disposable output}"
make_read="$repo/sql/reality-isolate-work-context-consent-v1.sql"
frozen="$repo/test/reality-final-loop-terminal-parent-ledger-reconciliation-v1.sql"
regression="$repo/test/fixtures/reality-canonical-settlement/guarded-projection.sql"
# Derive a fixture only; leave both source migration and existing regression
# unchanged. Force exact single insertion before the built-in corrupt-input arm.
anchor='SET LOCAL ROLE service_role;'
grep -qF 'DO $experience$DECLARE' "$frozen"
mkdir -p "$out/test"
ln -s "$repo/sql" "$out/sql"
awk '
 /^CREATE FUNCTION reality_internal.project_work_canonical_settlement_candidate_v1\(/ { p=1 }
 /^CREATE FUNCTION reality_internal.validate_work_context_candidate_v1\(/ { p=0 }
 p { print }
' "$make_read" > "$out/test/private-context.sql"
test -s "$out/test/private-context.sql"
awk -v prefix='https://github.com/maloney2323/Reality/pull/' -v fixture="$regression" '
 {
  gsub(/https:\/\/github.com\/fixture\/repo\/pull\//,prefix)
  if ($0 ~ /^DO \$experience\$DECLARE/) {
   if (last!="SET LOCAL ROLE service_role;") exit 2
   print "RESET ROLE;"
   print "\\ir private-context.sql"
   while ((getline line < fixture)>0) print line
   close(fixture)
   print "SET LOCAL ROLE service_role;"
   found++
  }
  print
  last=$0
 }
 END { if (found!=1) exit 3 }
' "$frozen" > "$out/test/combined.sql"
