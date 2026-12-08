#!/usr/bin/env bash
# Dump a database and upload it to S3. Runs ON THE DB VM as root, from
# /etc/cron.d/campus-backup at 02:36 UTC (variant: 36 2 * * *).
# The bucket's lifecycle rule deletes backups after 30 days.
set -euo pipefail

usage() { echo "usage: $0 [DATABASE]   (default: campus)"; }
case "${1:-}" in -h | --help) usage; exit 0 ;; -*) usage >&2; exit 2 ;; esac
[ $# -le 1 ] || { usage >&2; exit 2; }

db="${1:-campus}"
# shellcheck disable=SC1091
source /etc/campus.env
: "${BACKUP_BUCKET:?BACKUP_BUCKET is not set in /etc/campus.env}"

umask 077
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
key="mysql/$db/$db-$(date -u +%Y%m%dT%H%M%SZ).sql.gz"

# --single-transaction: a consistent snapshot without locking the app out
mysqldump --single-transaction --quick --routines --triggers --set-gtid-purged=OFF "$db" | gzip > "$tmp"
# mysqldump writes this marker last, so a truncated dump is caught before upload
last_line=$(gunzip -c "$tmp" | tail -n 1)
[[ "$last_line" == *"Dump completed"* ]] || { echo "backup FAILED: dump is incomplete" >&2; exit 1; }

aws s3 cp --only-show-errors "$tmp" "s3://$BACKUP_BUCKET/$key"
echo "backup OK: s3://$BACKUP_BUCKET/$key ($(stat -c %s "$tmp") bytes)"
