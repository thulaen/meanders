#!/usr/bin/env bash
# Hermetic tests for compose data and broker definitions (B1-15).
# REQ: REQ-04-075
# REQ: REQ-04-077
# REQ: REQ-34-003
# REQ: REQ-34-021
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "${HERE}/../.." && pwd -P)
BASE="${ROOT}/compose/base.yml"
DATA="${ROOT}/compose/data.yml"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-data-compose.XXXXXX")
trap 'chmod -R u+rwx "$WORK" 2>/dev/null || true; rm -rf "$WORK"' EXIT
PASS=0; FAIL=0

ok() { PASS=$((PASS + 1)); printf 'test-data-compose: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-data-compose: FAIL %s\n' "$1" >&2; }
assert_eq() {
  if [ "$2" = "$3" ]; then ok "$1"
  else bad "$1 (got '$2', want '$3')"; fi
}

CFG="${WORK}/config.yml"
SERVICES="${WORK}/services.txt"
# Compose config needs no secret values: passwords arrive via
# mounted secret files (B1-17 writes them from SOPS).

t_config_validates() {
  if docker compose -f "$BASE" -f "$DATA" config -q \
    >"${WORK}/cfg-q.log" 2>&1; then
    ok "compose config validates"
  else bad "compose config failed: $(cat "${WORK}/cfg-q.log")"; fi
  docker compose -f "$BASE" -f "$DATA" config \
    >"$CFG" 2>"${WORK}/cfg.log" \
    || { bad "compose config render failed"; return; }
  ok "compose config renders"
  docker compose -f "$BASE" -f "$DATA" config --services \
    | sort >"$SERVICES" 2>/dev/null \
    || { bad "service list failed"; return; }
  assert_eq "six data services" "$(wc -l < "$SERVICES")" "6"
  for s in backup kafka opa opensearch postgres temporal; do
    if grep -qxF "$s" "$SERVICES"; then ok "service $s present"
    else bad "service $s missing"; fi
  done
}

t_no_published_ports() {
  if grep -q "published:" "$CFG"; then
    bad "data slice publishes ports"
  else ok "no published ports in data slice"; fi
}

service_block() {
  awk -v s="^  $1:" '
    $0 ~ s { on = 1; next }
    /^  [a-z]/ { on = 0 }
    on { print }' "$CFG"
}

t_hardened_services() {
  local s blk
  while read -r s; do
    blk=$(service_block "$s")
    if printf '%s\n' "$blk" | grep -q "cap_drop:" \
      && printf '%s\n' "$blk" | grep -q "ALL"; then
      ok "$s drops all capabilities"
    else bad "$s missing cap_drop ALL"; fi
    if printf '%s\n' "$blk" | grep -q "read_only: true"; then
      ok "$s is read-only"
    else bad "$s missing read_only"; fi
    if printf '%s\n' "$blk" | grep -q "\- /tmp,size=64m,mode=1777"; then
      ok "$s has tmpfs /tmp"
    else bad "$s missing tmpfs /tmp"; fi
    if printf '%s\n' "$blk" | grep -q "no-new-privileges"; then
      ok "$s blocks privilege gain"
    else bad "$s missing no-new-privileges"; fi
    if printf '%s\n' "$blk" | grep -q "meanders-internal"; then
      ok "$s on internal network"
    else bad "$s missing internal network"; fi
  done < "$SERVICES"
}

t_mem_limits() {
  local s blk got
  while read -r s; do
    blk=$(service_block "$s")
    # Compose canonicalizes mem_limit to bytes; constants are
    # floor(gb * 2^30) for the Part 34 limits.
    got=$(printf '%s\n' "$blk" | grep -o 'mem_limit: "[0-9]*"' \
      | head -n 1 | grep -o '[0-9]*')
    case "$s" in
      postgres) assert_eq "postgres 1.6g" "$got" "1717986918" ;;
      opensearch) assert_eq "opensearch 1.8g" "$got" "1932735283" ;;
      kafka) assert_eq "kafka 0.8g" "$got" "858993459" ;;
      temporal) assert_eq "temporal 0.5g" "$got" "536870912" ;;
      opa) assert_eq "opa 0.15g" "$got" "161061273" ;;
      backup) assert_eq "backup 0.5g" "$got" "536870912" ;;
    esac
  done < "$SERVICES"
  local sum
  sum=$(grep -o 'mem_limit: "[0-9]*"' "$CFG" \
    | grep -o '[0-9]*' | awk '{ t += $1 } END { print t }')
  # 1717986918 + 1932735283 + 858993459 + 536870912 +
  # 161061273 + 536870912 (floored per-service bytes).
  assert_eq "data slice sums to 4.85g" "$sum" "5744518757"
}

t_images_pinned() {
  # Effective pins asserted on the rendered config, so line
  # continuations in source cannot silently corrupt a digest.
  # The four remote images pin digests; postgres and backup
  # build locally from the pinned base in their Dockerfiles.
  local n
  n=$(grep -c "@sha256:[0-9a-f]\\{64\\}" "$CFG")
  assert_eq "four digest-pinned remote images" "$n" "4"
  if grep -q "image: .*:latest" "$CFG"; then
    bad "moving latest tag used"
  else ok "no moving latest tag"; fi
  local builds
  builds=$(grep -c "dockerfile: Dockerfile" "$CFG")
  assert_eq "two local builds" "$builds" "2"
  local os_hash kafka_hash temporal_hash opa_hash
  os_hash=23297b8d8545e129dd58c254ed08d786dc552410ba772983ad2af31048d2f04b
  kafka_hash=3f7b939115cd4872e9cee9369d80bd69712fde55f9902f46d793f64848dedc75
  temporal_hash=5606e2ff404293581e80530141ba5a24940a2f8119e15250f90857a8e4c9ccf8
  opa_hash=c0814ce7811ecef8f1297a8e55774a1d5422e5c18b996b665acbc126124fab19
  for img in \
    "opensearchproject/opensearch:3.2.0@sha256:${os_hash}" \
    "apache/kafka:4.0.0@sha256:${kafka_hash}" \
    "temporalio/auto-setup:1.26@sha256:${temporal_hash}" \
    "openpolicyagent/opa:1.10.0@sha256:${opa_hash}"; do
    if grep -qF "$img" "$CFG"; then
      ok "rendered pin intact: ${img%%@*}"
    else bad "rendered pin broken: ${img%%@*}"; fi
  done
}

t_postgres_conf() {
  local cf="${ROOT}/compose/postgres/postgresql.conf"
  [ -f "$cf" ] || { bad "postgresql.conf missing"; return; }
  ok "postgresql.conf present"
  for kv in "shared_buffers = 448MB" "work_mem = 6MB"
  do
    if grep -qF "$kv" "$cf"; then ok "conf has $kv"
    else bad "conf missing $kv"; fi
  done
  for kv in "max_connections = 30" "temp_file_limit = 2GB"
  do
    if grep -qF "$kv" "$cf"; then ok "conf has $kv"
    else bad "conf missing $kv"; fi
  done
  if grep -q "wal-spool" "$cf"; then
    bad "conf hardcodes wal-spool path"
  else ok "conf leaves spool path to pgbackrest.conf"; fi
  if grep -q "listen_addresses = '\\*'" "$cf"; then
    ok "postgres listens on internal network"
  else bad "postgres not listening on internal network"; fi
  if grep -q "archive_command = '/usr/local/bin/archive-push %p'" \
    "$cf"; then
    ok "conf archives via wrapper"
  else bad "conf missing archive wrapper"; fi
  local ap="${ROOT}/compose/postgres/archive-push.sh"
  [ -f "$ap" ] || { bad "archive-push.sh missing"; return; }
  if grep -q "config-include-path=/etc/pginc" "$ap" \
    && grep -q -- "--stanza=meanders archive-push" "$ap"; then
    ok "archive wrapper carries stanza and paths"
  else bad "archive wrapper flags incomplete"; fi
}

t_conf_drops() {
  local pgc="${ROOT}/compose/postgres/conf.d/container.conf"
  local bkc="${ROOT}/compose/backup/conf.d/container.conf"
  [ -f "$pgc" ] && [ -f "$bkc" ] \
    || { bad "container.conf drop-ins missing"; return; }
  ok "container.conf drop-ins present"
  for kv in "repo1-path=/backups/pgbackrest" \
    "spool-path=/wal-spool"; do
    if grep -qF "$kv" "$pgc" && grep -qF "$kv" "$bkc"; then
      ok "drop-ins share $kv"
    else bad "drop-ins disagree on $kv"; fi
  done
  if grep -q "pg1-path=/var/lib/postgresql/data" "$pgc" \
    && grep -q "pg1-path=/pgdata" "$bkc"; then
    ok "drop-ins set per-container pg1-path"
  else bad "drop-in pg1-path wrong"; fi
}

t_pgbackrest_conf_mounted() {
  local n
  n=$(grep -c "target: /etc/pgbackrest" "$DATA")
  assert_eq "pgbackrest config in postgres and backup" "$n" "2"
}

t_pgdata_alignment() {
  # PGDATA env, postgres volume target, and drop-in pg1-path
  # must name the same directory; backup's /pgdata must bind
  # the same host directory (one dir, three views).
  local pgdata pg1 bsrc psrc
  pgdata=$(grep -o "PGDATA: [^ ]*" "$DATA" | awk '{print $2}')
  assert_eq "PGDATA is the volume root" "$pgdata" \
    "/var/lib/postgresql/data"
  if grep -q "target: /var/lib/postgresql/data" "$DATA"; then
    ok "PGDATA has a volume"
  else bad "PGDATA has no volume"; fi
  pg1=$(grep -h "pg1-path=" \
    "${ROOT}/compose/postgres/conf.d/container.conf" \
    | cut -d= -f2)
  assert_eq "PGDATA matches stanza pg1-path" "$pgdata" "$pg1"
  bsrc=$(grep -B1 "target: /pgdata" "$DATA" \
    | grep "source:" | awk '{print $2}')
  psrc=$(grep -B1 "target: /var/lib/postgresql/data" "$DATA" \
    | grep "source:" | awk '{print $2}')
  assert_eq "backup shares postgres host dir" "$bsrc" "$psrc"
}

t_runtime_writability() {
  if grep -q -- "--allow-group-access" "$CFG"; then
    ok "initdb allows group access"
  else bad "initdb group access missing"; fi
  if grep -q "var/run/postgresql,uid=70" "$DATA"; then
    ok "postgres socket dir is tmpfs"
  else bad "postgres socket dir not tmpfs"; fi
  if grep -q "opensearch-logs" "$DATA"; then
    ok "opensearch logs have a volume"
  else bad "opensearch logs unmounted"; fi
  if grep -q "PASSFILE=/tmp/.pgpass" \
    "${ROOT}/compose/backup/entrypoint.sh"; then
    ok "pgpass lives on tmpfs"
  else bad "pgpass not on tmpfs"; fi
}

t_secrets_wiring() {
  local n
  n=$(grep -c "source: pg_password\|source: opensearch_password" \
    "$CFG")
  assert_eq "four secret mounts" "$n" "4"
  if grep -q "POSTGRES_PASSWORD_FILE" "$DATA" \
    && grep -q "temporal-entrypoint.sh" "$DATA" \
    && grep -q "opensearch-entrypoint.sh" "$DATA"; then
    ok "single-source secret wiring"
  else bad "secret wiring incomplete"; fi
  if grep -q "POSTGRES_PWD: \|OPENSEARCH_INITIAL_ADMIN_PASSWORD: " \
    "$DATA"; then
    bad "direct password env present"
  else ok "no direct password env"; fi
}

t_wal_spool_shared() {
  local n
  n=$(grep -c "wal-spool" "$DATA")
  if [ "$n" -ge 3 ]; then
    ok "wal-spool shared by postgres and backup"
  else bad "wal-spool sharing incomplete"; fi
}

t_opensearch_yml() {
  local yf="${ROOT}/compose/opensearch/opensearch.yml"
  [ -f "$yf" ] || { bad "opensearch.yml missing"; return; }
  ok "opensearch.yml present"
  if grep -q "discovery.type: single-node" "$yf"; then
    ok "single-node discovery"
  else bad "missing single-node discovery"; fi
  if grep -q "bootstrap.memory_lock: false" "$yf"; then
    ok "memory lock off"
  else bad "missing memory_lock false"; fi
}

t_dockerfile_pins() {
  local df="${ROOT}/compose/postgres/Dockerfile"
  local bf="${ROOT}/compose/backup/Dockerfile"
  local be="${ROOT}/compose/backup/entrypoint.sh"
  [ -f "$df" ] || { bad "postgres Dockerfile missing"; return; }
  [ -f "$bf" ] || { bad "backup Dockerfile missing"; return; }
  [ -f "$be" ] || { bad "backup entrypoint missing"; return; }
  [ -f "${ROOT}/compose/postgres/archive-push.sh" ] \
    || { bad "archive-push.sh missing"; return; }
  ok "both Dockerfiles and entrypoints present"
  if grep -q "FROM postgres:19@sha256:" "$df" \
    && grep -q "FROM postgres:19@sha256:" "$bf"; then
    ok "Dockerfiles pin postgres digest"
  else bad "Dockerfiles lack digest pin"; fi
  local full="4ea94de574c17f0372722806c949757050fbb1cd7648410fe45d6bba275cc00e"
  local rebuilt
  rebuilt=$(grep -h "^ARG PG_DIGEST_" "$df" | sort \
    | sed 's/.*=//' | tr -d '\n')
  assert_eq "postgres digest halves rebuild" "$rebuilt" "$full"
  rebuilt=$(grep -h "^ARG PG_DIGEST_" "$bf" | sort \
    | sed 's/.*=//' | tr -d '\n')
  assert_eq "backup digest halves rebuild" "$rebuilt" "$full"
  if grep -q "AGE_COMMIT=d03d1cb07aab5919bb6b6019863143d0e46db024" \
    "$df"; then
    ok "AGE pinned to PG19 RC0 commit"
  else bad "AGE commit pin missing"; fi
  if grep -q 'chmod 600' "$be" \
    && grep -q 'PGPASSFILE' "$be"; then
    ok "entrypoint uses 600 pgpass file"
  else bad "entrypoint pgpass handling missing"; fi
}

t_no_os_drive_paths() {
  if grep -n "/var/lib/docker\|/home/\|/root/" "$BASE" "$DATA"; then
    bad "OS-drive path in compose files"
  else ok "no OS-drive paths in compose files"; fi
}

t_config_validates
t_no_published_ports
t_hardened_services
t_mem_limits
t_images_pinned
t_postgres_conf
t_opensearch_yml
t_dockerfile_pins
t_no_os_drive_paths
t_wal_spool_shared
t_pgbackrest_conf_mounted
t_pgdata_alignment
t_conf_drops
t_secrets_wiring
t_runtime_writability
printf 'test-data-compose: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
