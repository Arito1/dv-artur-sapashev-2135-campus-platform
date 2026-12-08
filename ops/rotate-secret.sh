#!/usr/bin/env bash
# Rotate the app's database password with zero downtime. Runs on the operator's laptop.
# The new value is generated on the DB VM, so it never reaches the laptop.
set -euo pipefail

usage() { echo "usage: $0 prod|staging" >&2; exit 2; }
[ $# -eq 1 ] || usage
case "$1" in prod) user=app_rw ;; staging) user=app_rw_staging ;; *) usage ;; esac
run="$(dirname "$0")/ssm-run.sh"
P=dv-artur-sapashev-2135

echo "1/3 new password -> Parameter Store and MySQL (the old one still works)"
bash "$run" db "bash /opt/campus-platform/db/rotate.sh start $user"

echo "2/3 Parameter Store -> Kubernetes Secret -> app pods"
bash "$run" k3s-server "set -euo pipefail
k='k3s kubectl -n $P-$1'
version() { \$k get secret $P-app -o jsonpath='{.metadata.resourceVersion}'; }
before=\$(version)
\$k annotate externalsecret $P-app force-sync=\$(date +%s) --overwrite
for _ in \$(seq 60); do [ \"\$(version)\" != \"\$before\" ] && break; sleep 2; done
[ \"\$(version)\" != \"\$before\" ] || { echo 'secret was not synced' >&2; exit 1; }
\$k rollout restart deployment/$P-app
\$k rollout status deployment/$P-app --timeout=180s"

echo "3/3 the old password stops working"
bash "$run" db "bash /opt/campus-platform/db/rotate.sh finish $user"
