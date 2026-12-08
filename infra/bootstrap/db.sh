#!/usr/bin/env bash
# Self-hosted MySQL in the private subnet. Called by cloud-init at first boot.
source "$(dirname "$0")/common.sh"

retry apt-get install -y -qq mysql-server prometheus-node-exporter

cat > /etc/mysql/mysql.conf.d/zz-campus.cnf <<'CNF'
[mysqld]
bind-address            = 0.0.0.0   # the security group only lets the k3s nodes in
mysqlx                  = OFF
innodb_buffer_pool_size = 512M
max_connections         = 200
CNF
systemctl enable mysql
systemctl restart mysql

# each value is fetched separately, so a failed read stops the script
ADMIN_PW=$(secret db/admin)
APP_RW_PW=$(secret db/app_rw)
APP_RW_STAGING_PW=$(secret db/app_rw_staging)
APP_RO_PW=$(secret db/app_ro)
EXPORTER_PW=$(secret db/exporter)
export ADMIN_PW APP_RW_PW APP_RW_STAGING_PW APP_RO_PW EXPORTER_PW
bash /opt/campus-platform/db/init.sh

# Variant backup_cron_utc = 36 2 * * *   Output: journalctl -t campus-backup
timedatectl set-timezone UTC
cat > /etc/cron.d/campus-backup <<'CRON'
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
36 2 * * * root bash /opt/campus-platform/ops/backup.sh 2>&1 | logger -t campus-backup
CRON
echo "database VM ready"
