# 0004. Backups: nightly mysqldump to S3

**Status:** accepted

**Context.** The variant asks for backups at `36 2 * * *` UTC, kept 30 days.

**Decision.** A cron job on the DB VM runs `ops/backup.sh`: `mysqldump --single-transaction`, gzip, a completeness check, upload. An S3 lifecycle rule deletes dumps after 30 days. The VM's role can write and read backups but not delete them.

**Alternatives.** EBS snapshots: simpler, but they are not in object storage and restore a whole disk. Binary logs for point-in-time recovery: less data loss, much more to operate.

**Consequences.** Up to 24 hours of data can be lost. Restore is one command and takes seconds at this size.
