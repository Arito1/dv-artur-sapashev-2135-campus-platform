#!/usr/bin/env bash
# CI gate: the running app must reject weak passwords and accept strong ones.
# Variant: at least 13 characters, symbol required.
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: $0 BASE_URL" >&2; exit 2; }

failed=0
# expect URL PASSWORD true|false WHY   (examples only, not used anywhere)
expect() {
  got=$(curl -sf -H 'content-type: application/json' -d "{\"password\":\"$2\"}" "$1/api/admin/check-password" |
    grep -o '"ok":[a-z]*' | cut -d: -f2)
  if [ "$got" = "$3" ]; then echo "PASS  ok=$got  $4"; else echo "FAIL  ok=$got  $4"; failed=1; fi
}
expect "$1" 'password' false 'common password'
expect "$1" 'Campus-Jobs1' false '12 characters, one too short'
expect "$1" 'CampusJobs2026x' false 'no symbol'
expect "$1" 'campus-jobs-2026' false 'no upper case'
expect "$1" 'Campus-Jobs12' true '13 characters with a symbol'
expect "$1" 'Str0ng!Passw0rd#2026' true 'long and strong'
exit "$failed"
