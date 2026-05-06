#!/usr/bin/env bash
# MySQL auto-seed: create one DB + user per directory under /sites-mount.
# DB name = user = password = directory name.
#
# Runs in two contexts:
#   1. /docker-entrypoint-initdb.d/ on first MySQL init (auto).
#   2. `make db-sync` against a running MySQL (re-runs to catch new sites).
#
# Idempotent: uses CREATE DATABASE/USER IF NOT EXISTS.

set -euo pipefail

SITES_DIR="${SITES_DIR:-/sites-mount}"
ROOT_PW="${MYSQL_ROOT_PASSWORD:-root}"

if [[ ! -d "$SITES_DIR" ]]; then
    echo "[seed] $SITES_DIR not mounted, nothing to seed"
    exit 0
fi

mysql_cmd() {
    # During first init the MySQL entrypoint provides $MYSQL_PWD-style auth via
    # the `mysql` client picking up root. For db-sync we pass --password.
    if [[ -n "${MYSQL_INITDB:-}" ]]; then
        mysql --protocol=socket -uroot "$@"
    else
        mysql -h"${MYSQL_HOST:-127.0.0.1}" -uroot -p"$ROOT_PW" "$@"
    fi
}

shopt -s nullglob
for dir in "$SITES_DIR"/*/; do
    name="$(basename "$dir")"

    # Skip names that aren't valid MySQL identifiers (no dots/spaces/dashes).
    if ! [[ "$name" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
        echo "[seed] skip '$name' — not a valid MySQL identifier (alnum + underscore only)"
        continue
    fi

    echo "[seed] ensuring db/user '$name'"
    mysql_cmd <<SQL
CREATE DATABASE IF NOT EXISTS \`$name\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '$name'@'%' IDENTIFIED BY '$name';
GRANT ALL PRIVILEGES ON \`$name\`.* TO '$name'@'%';
FLUSH PRIVILEGES;
SQL
done

echo "[seed] done"
