#!/bin/sh
# WAL archiver (B1-15): fixed flags keep postgresql.conf short.
# Container paths come from /etc/pginc (host data-root paths
# would not resolve inside this container).
# REQ: REQ-04-075
set -eu
exec pgbackrest --config-include-path=/etc/pginc \
  --stanza=meanders archive-push "$1"
