#!/bin/sh
# Temporal entrypoint (B1-15): single source of truth for the
# database password is the mounted secret file. The image only
# accepts POSTGRES_PWD as an environment value, so this wrapper
# exports it from the file and hands over to the real entrypoint.
# REQ: REQ-04-075
# REQ: REQ-04-077
set -eu
export POSTGRES_PWD="$(cat \
  "${POSTGRES_PASSWORD_FILE:-/run/secrets/pg_password.txt}")"
exec /etc/temporal/entrypoint.sh "$@"
