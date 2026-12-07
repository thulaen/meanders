#!/bin/sh
# OpenSearch entrypoint (B1-15): single source of truth for the
# bootstrap admin password is the mounted secret file. The image
# only accepts OPENSEARCH_INITIAL_ADMIN_PASSWORD as an
# environment value (env-from-file covers other vars only), so
# this wrapper exports it from the file and hands over.
# REQ: REQ-04-075
# REQ: REQ-04-077
set -eu
export OPENSEARCH_INITIAL_ADMIN_PASSWORD="$(cat \
  "${OPENSEARCH_PASSWORD_FILE:-/run/secrets/opensearch_password.txt}")"
exec /usr/share/opensearch/opensearch-docker-entrypoint.sh "$@"
