#!/usr/bin/env bash
# Restore a database from S3. Runs ON THE DB VM as root. Replaces existing tables.
set -euo pipefail

usage() {
  cat <<USAGE
usage: $0 --yes latest|S3_KEY [DATABASE]
  latest     newest backup of DATABASE (default: campus)
  S3_KEY     e.g. mysql/campus/campus-20261208T023600Z.sql.gz
  --yes      required, because current tables are replaced
USAGE
}
case "${1:-}" in -h | --help) usage; exit 0 ;; esac
{ [ "${1:-}" = "--yes" ] && [ $# -ge 2 ] && [ $# -le 3 ]; } || { usage >&2; exit 2; }

key="$2"
db="${3:-campus}"
# shellcheck disable=SC1091
source /etc/campus.env
: "${BACKUP_BUCKET:?BACKUP_BUCKET is not set in /etc/campus.env}"

if [ "$key" = latest ]; then
  key=$(aws s3api list-objects-v2 --bucket "$BACKUP_BUCKET" --prefix "mysql/$db/" \
    --query 'sort_by(Contents || `[]`, &LastModified)[-1].Key' --output text)
  [ "$key" != None ] || { echo "restore FAILED: no backups of $db" >&2; exit 1; }
fi

umask 077
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
aws s3 cp --only-show-errors "s3://$BACKUP_BUCKET/$key" "$tmp"
gunzip -t "$tmp" # check the archive before touching the database
mysql -e "CREATE DATABASE IF NOT EXISTS \`$db\`"
gunzip -c "$tmp" | mysql "$db"
echo "restore OK: $key -> $db ($(mysql -N "$db" -e 'SELECT COUNT(*) FROM items') jobs)"
