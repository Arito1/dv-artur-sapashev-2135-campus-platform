#!/usr/bin/env bash
# Runs ON THE DB VM. Two-step password rotation without downtime (MySQL dual passwords):
#   rotate.sh start  USER   new password -> Parameter Store + MySQL; the old one still works
#   rotate.sh finish USER   the old password stops working
# ops/rotate-secret.sh drives both steps and restarts the app in between.
set -euo pipefail

usage() { echo "usage: $0 start|finish app_rw|app_rw_staging|app_ro|exporter" >&2; exit 2; }
[ $# -eq 2 ] || usage
case "$2" in app_rw | app_rw_staging | app_ro | exporter) ;; *) usage ;; esac
# shellcheck disable=SC1091
source /etc/campus.env
account="'$2'@'10.46.%'"

case "$1" in
  start)
    umask 077
    tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
    # 32 random hex characters + a suffix that guarantees upper case, digit and symbol
    password="$(openssl rand -hex 16)-Rx7"
    printf '{"Name":"/%s/db/%s","Value":"%s","Type":"SecureString","Overwrite":true}' "$PREFIX" "$2" "$password" > "$tmp"
    echo "ALTER USER $account IDENTIFIED BY '$password' RETAIN CURRENT PASSWORD;" | mysql
    aws ssm put-parameter --cli-input-json "file://$tmp" --query Version --output text | sed 's/^/parameter version: /'
    ;;
  finish)
    mysql -e "ALTER USER $account DISCARD OLD PASSWORD"
    echo "old password of $2 discarded"
    ;;
  *) usage ;;
esac
