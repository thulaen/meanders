#!/usr/bin/env bash
# Hermetic tests for compose LGTM definitions (B1-16).
# REQ: REQ-04-070
# REQ: REQ-04-074
# REQ: REQ-34-019
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "${HERE}/../.." && pwd -P)
BASE="${ROOT}/compose/base.yml"
LGTM="${ROOT}/compose/lgtm.yml"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-lgtm-compose.XXXXXX")
trap 'chmod -R u+rwx "$WORK" 2>/dev/null || true; rm -rf "$WORK"' EXIT
PASS=0; FAIL=0

ok() { PASS=$((PASS + 1)); printf 'test-lgtm-compose: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-lgtm-compose: FAIL %s\n' "$1" >&2; }
assert_eq() {
  if [ "$2" = "$3" ]; then ok "$1"
  else bad "$1 (got '$2', want '$3')"; fi
}

CFG="${WORK}/config.yml"
SERVICES="${WORK}/services.txt"

t_config_validates() {
  if docker compose -f "$BASE" -f "$LGTM" config -q \
    >"${WORK}/cfg-q.log" 2>&1; then
    ok "compose config validates"
  else bad "compose config failed: $(cat "${WORK}/cfg-q.log")"; fi
  docker compose -f "$BASE" -f "$LGTM" config \
    >"$CFG" 2>"${WORK}/cfg.log" \
    || { bad "compose config render failed"; return; }
  ok "compose config renders"
  docker compose -f "$BASE" -f "$LGTM" config --services \
    | sort >"$SERVICES" 2>/dev/null \
    || { bad "service list failed"; return; }
  assert_eq "five lgtm services" "$(wc -l < "$SERVICES")" "5"
  for s in grafana loki otel-collector prometheus tempo; do
    if grep -qxF "$s" "$SERVICES"; then ok "service $s present"
    else bad "service $s missing"; fi
  done
}

t_no_published_ports() {
  if grep -q "published:" "$CFG"; then
    bad "lgtm slice publishes ports"
  else ok "no published ports in lgtm slice"; fi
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
      otel-collector) assert_eq "otel 0.1g" "$got" "107374182" ;;
      loki) assert_eq "loki 0.2g" "$got" "214748364" ;;
      tempo) assert_eq "tempo 0.2g" "$got" "214748364" ;;
      prometheus) assert_eq "prometheus 0.25g" "$got" "268435456" ;;
      grafana) assert_eq "grafana 0.25g" "$got" "268435456" ;;
    esac
  done < "$SERVICES"
  local sum
  sum=$(grep -o 'mem_limit: "[0-9]*"' "$CFG" \
    | grep -o '[0-9]*' | awk '{ t += $1 } END { print t }')
  # 107374182 + 214748364 + 214748364 + 268435456 + 268435456.
  assert_eq "lgtm slice sums to 1.0g" "$sum" "1073741822"
}

t_images_pinned() {
  local n
  n=$(grep -c "@sha256:[0-9a-f]\\{64\\}" "$CFG")
  assert_eq "four digest-pinned remote images" "$n" "4"
  if grep -q "image: .*:latest" "$CFG"; then
    bad "moving latest tag used"
  else ok "no moving latest tag"; fi
  local builds
  builds=$(grep -c "dockerfile: Dockerfile" "$CFG")
  assert_eq "one local ocb build" "$builds" "1"
  local loki_hash tempo_hash prom_hash graf_hash
  loki_hash=74b8ccbd6e4b4932874742cf3997389592389ea721b3f210aad266486b985a4c
  tempo_hash=f55a8a1937fff0af3a760d376b476c8327fb30e432d5e7630d7938b67691e822
  prom_hash=6559acbd5d770b15bb3c954629ce190ac3cbbdb2b7f1c30f0385c4e05104e218
  graf_hash=d8ea37798ccc41061a62ab080f2676dda6bf7815558499f901bdb0f533a456fb
  for img in \
    "grafana/loki:3.4.0@sha256:${loki_hash}" \
    "grafana/tempo:2.6.0@sha256:${tempo_hash}" \
    "prom/prometheus:v3.1.0@sha256:${prom_hash}" \
    "grafana/grafana:11.4.0@sha256:${graf_hash}"; do
    if grep -qF "$img" "$CFG"; then
      ok "rendered pin intact: ${img%%@*}"
    else bad "rendered pin broken: ${img%%@*}"; fi
  done
}

t_retention_settings() {
  local pf="${ROOT}/compose/prometheus/prometheus.yml"
  [ -f "$pf" ] || { bad "prometheus.yml missing"; return; }
  ok "prometheus.yml present"
  for job in "prometheus" "otel-collector" "loki" "tempo"; do
    if grep -q "job_name: \"$job\"" "$pf"; then ok "scrapes $job"
    else bad "missing scrape job $job"; fi
  done
  if grep -q "retention.time=15d" "$CFG" \
    && grep -q "retention.size=2GB" "$CFG"; then
    ok "prometheus keeps 15 days and 2 GB"
  else bad "prometheus retention flags wrong"; fi
}

t_otel_config() {
  local bf="${ROOT}/compose/otel/builder-config.yaml"
  local cf="${ROOT}/compose/otel/otel-collector.yaml"
  [ -f "$bf" ] || { bad "builder-config.yaml missing"; return; }
  [ -f "$cf" ] || { bad "otel-collector.yaml missing"; return; }
  ok "otel configs present"
  if grep -q "memory_limiter" "$cf"; then ok "memory limiter set"
  else bad "memory limiter missing"; fi
  if grep -q "GOMEMLIMIT" "$LGTM"; then ok "GOMEMLIMIT set"
  else bad "GOMEMLIMIT missing"; fi
}

t_loki_tempo_configs() {
  local ly="${ROOT}/compose/loki/loki.yaml"
  local ty="${ROOT}/compose/tempo/tempo.yaml"
  [ -f "$ly" ] || { bad "loki.yaml missing"; return; }
  [ -f "$ty" ] || { bad "tempo.yaml missing"; return; }
  ok "loki and tempo configs present"
  if grep -q "retention_period: 336h" "$ly"; then
    ok "loki keeps 14 days"
  else bad "loki retention wrong"; fi
  if grep -q "block-retention: 336h" "$ty"; then
    ok "tempo keeps 14 days"
  else bad "tempo retention wrong"; fi
}

t_grafana_provisioning() {
  local ds="${ROOT}/compose/grafana/provisioning/datasources/datasources.yaml"
  local db="${ROOT}/compose/grafana/dashboards/services.json"
  [ -f "$ds" ] || { bad "datasources missing"; return; }
  [ -f "$db" ] || { bad "dashboard missing"; return; }
  ok "grafana provisioning present"
  for name in "Prometheus" "Loki" "Tempo"; do
    if grep -q "name: $name" "$ds"; then ok "datasource $name"
    else bad "datasource $name missing"; fi
  done
  if jq -e '.panels | length > 0' "$db" >/dev/null 2>&1; then
    ok "dashboard has panels"
  else bad "dashboard has no panels"; fi
}

t_dockerfile_pins() {
  local df="${ROOT}/compose/otel/Dockerfile"
  [ -f "$df" ] || { bad "otel Dockerfile missing"; return; }
  ok "otel Dockerfile present"
  local full_b full_r got_b got_r
  full_b="73f6aac48a16ea2b2858a8620b9dc9bfaabcbf5c4c4055d06cfe272792ee9f02"
  full_r="afa5c872c891853ca7fcf1f12c3edb23f7eeef36189728842dd51042ff57f7ab"
  got_b=$(grep -h "^ARG B[AB]=" "$df" | sort \
    | sed 's/.*=//' | tr -d '\n')
  got_r=$(grep -h "^ARG R[AB]=" "$df" | sort \
    | sed 's/.*=//' | tr -d '\n')
  assert_eq "builder digest halves rebuild" "$got_b" "$full_b"
  assert_eq "runtime digest halves rebuild" "$got_r" "$full_r"
  if grep -q "ocb --config=" "$df" \
    && grep -q "dist:" "${ROOT}/compose/otel/builder-config.yaml" \
    && grep -q "COPY --from=0 /build/otelcol-meanders" "$df"; then
    ok "ocb manifest and output wired"
  else bad "ocb wiring incomplete"; fi
  local first_from arg_after
  first_from=$(grep -n "^FROM " "$df" | head -n 1 | cut -d: -f1)
  arg_after=$(grep -n "^ARG " "$df" | awk -F: -v f="$first_from" \
    '$1 > f' | head -n 1)
  if [ -z "$arg_after" ]; then
    ok "all ARGs precede first FROM"
  else bad "stage-scoped ARG would expand empty: $arg_after"; fi
}

t_no_os_drive_paths() {
  if grep -n "/var/lib/docker\|/home/\|/root/" "$BASE" "$LGTM"; then
    bad "OS-drive path in compose files"
  else ok "no OS-drive paths in compose files"; fi
}

t_config_validates
t_no_published_ports
t_hardened_services
t_mem_limits
t_images_pinned
t_retention_settings
t_otel_config
t_loki_tempo_configs
t_grafana_provisioning
t_dockerfile_pins
t_no_os_drive_paths
printf 'test-lgtm-compose: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
