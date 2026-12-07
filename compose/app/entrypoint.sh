#!/bin/sh
# Application entrypoint (B1-17): single source of truth for
# the database password is the mounted secret file. JVM flags
# arrive on JAVA_OPTS per service (app vs worker heaps).
# REQ: REQ-04-007
# REQ: REQ-34-004
set -eu
export SPRING_DATASOURCE_PASSWORD="$(cat \
  "${PG_PASSWORD_FILE:-/run/secrets/pg_password.txt}")"
exec java ${JAVA_OPTS:-} -jar /app/app.jar "$@"
