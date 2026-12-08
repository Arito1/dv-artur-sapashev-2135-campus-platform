#!/usr/bin/env bash
# Check a running app from anywhere. Exit code 0 = healthy, 1 = not, 2 = wrong usage.
set -euo pipefail

usage() { echo "usage: $0 BASE_URL   e.g. $0 http://203.0.113.10 or $0 http://203.0.113.10/staging"; }
case "${1:-}" in -h | --help) usage; exit 0 ;; esac
[ $# -eq 1 ] || { usage >&2; exit 2; }

failed=0
for path in /healthz /readyz /info; do
  if body=$(curl --silent --show-error --fail --max-time 5 --retry 2 "${1%/}$path"); then
    echo "OK    $path  $body"
  else
    echo "FAIL  $path" >&2
    failed=1
  fi
done
exit "$failed"
