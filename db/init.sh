#!/usr/bin/env bash
# Password policy, databases, tables and least-privilege users. Safe to re-run.
# Used by the production DB VM (infra/bootstrap/db.sh) and by compose.yaml.
#
# Environment: ADMIN_PW, APP_RW_PW, APP_RO_PW (required),
#              APP_RW_STAGING_PW, EXPORTER_PW (optional, production only),
#              CLIENT_HOST (where app users may connect from, default 10.46.%)

# The ( ) runs everything in a subshell: the MySQL image may "source" this file
# into its own entrypoint, and our shell options must not leak there.
(
set -euo pipefail

: "${ADMIN_PW:?}" "${APP_RW_PW:?}" "${APP_RO_PW:?}"
HOST="${CLIENT_HOST:-10.46.%}"
SCHEMA="$(dirname "${BASH_SOURCE[0]}")/schema.sql"
[ -f "$SCHEMA" ] || SCHEMA=/db/schema.sql

# On the VM root logs in through the unix socket; in the container it needs a password.
root_sql() { MYSQL_PWD="${MYSQL_ROOT_PASSWORD:-}" mysql --user=root "$@"; }

# user NAME HOST PASSWORD MAX_CONNECTIONS
user() {
  case "$3" in *[\'\\]*) echo "password of $1 contains a quote or a backslash" >&2; return 1 ;; esac
  # the password is given here too: the policy rejects a user without one
  echo "CREATE USER IF NOT EXISTS '$1'@'$2' IDENTIFIED BY '$3';"
  echo "ALTER USER '$1'@'$2' IDENTIFIED BY '$3' WITH MAX_USER_CONNECTIONS $4;"
}

# 1. Server-side password policy (variant: 13+ characters, symbol required).
#    MEDIUM = length + digit + upper/lower case + special character.
if [ -z "$(root_sql -N -e "SELECT 1 FROM mysql.component WHERE component_urn = 'file://component_validate_password'" 2>/dev/null)" ]; then
  root_sql -e "INSTALL COMPONENT 'file://component_validate_password'"
fi
root_sql -e "
  SET PERSIST validate_password.policy = 'MEDIUM';
  SET PERSIST validate_password.length = 13;
  SET PERSIST validate_password.special_char_count = 1;"

# 2. Databases and tables.
for db in campus campus_staging; do
  root_sql -e "CREATE DATABASE IF NOT EXISTS $db CHARACTER SET utf8mb4"
  root_sql "$db" < "$SCHEMA"
done

# 3. Users. SQL goes through stdin, so passwords never show up in the process list.
{
  # admin: DDL, and only from the DB host itself
  user admin localhost "$ADMIN_PW" 5
  echo "GRANT ALL PRIVILEGES ON campus.* TO 'admin'@'localhost';"
  echo "GRANT ALL PRIVILEGES ON campus_staging.* TO 'admin'@'localhost';"

  # app_rw: DML only, no DDL
  user app_rw "$HOST" "$APP_RW_PW" 100
  echo "GRANT SELECT, INSERT, UPDATE, DELETE ON campus.* TO 'app_rw'@'$HOST';"

  # app_ro: reporting (Grafana)
  user app_ro "$HOST" "$APP_RO_PW" 10
  echo "GRANT SELECT ON campus.* TO 'app_ro'@'$HOST';"

  # staging has its own user, so it can never touch production data
  if [ -n "${APP_RW_STAGING_PW:-}" ]; then
    user app_rw_staging "$HOST" "$APP_RW_STAGING_PW" 50
    echo "GRANT SELECT, INSERT, UPDATE, DELETE ON campus_staging.* TO 'app_rw_staging'@'$HOST';"
  fi
  if [ -n "${EXPORTER_PW:-}" ]; then
    user exporter "$HOST" "$EXPORTER_PW" 5
    echo "GRANT PROCESS, REPLICATION CLIENT ON *.* TO 'exporter'@'$HOST';"
    echo "GRANT SELECT ON performance_schema.* TO 'exporter'@'$HOST';"
  fi
} | root_sql

echo "database ready"
)
