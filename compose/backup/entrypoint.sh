#!/usr/bin/env bash
# Backup entrypoint (B1-15): materialize the database password
# from the mounted secret into a pgpass file, then hand over to
# pgBackRest. The secret value is never logged; only the secret
# path appears in the error message. Runs on the /tmp tmpfs so
# the read-only root stays untouched. Container path settings
# come from /etc/pginc/container.conf (host paths would not
# resolve inside this container).
# REQ: REQ-04-075
# REQ: REQ-04-077
set -euo pipefail
SECRET="${PG_PASSWORD_FILE:-/run/secrets/pg_password.txt}"
[ -r "$SECRET" ] || {
  printf 'backup: password secret unreadable: %s\n' "$SECRET" >&2
  exit 2
}
ESCAPED=$(sed -e 's/\\/&&/g; s/:/\\:/g' "$SECRET")
PASSFILE=/tmp/.pgpass
printf 'postgres:5432:*:postgres:%s\n' "$ESCAPED" > "$PASSFILE"
chmod 600 "$PASSFILE"
export PGPASSFILE="$PASSFILE"
exec pgbackrest --config-include-path=/etc/pginc "$@"
