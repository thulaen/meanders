#!/usr/bin/env bash
# Hermetic tests for compose app and AI definitions (B1-17).
# REQ: REQ-04-007
# REQ: REQ-04-009
# REQ: REQ-34-004
# REQ: REQ-34-017
# REQ: REQ-34-020
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "${HERE}/../.." && pwd -P)
CTL=$(cd "${ROOT}/tools/ctl" && pwd -P)/meanders-ctl.sh
BASE="${ROOT}/compose/base.yml"
DATA="${ROOT}/compose/data.yml"
LGTM="${ROOT}/compose/lgtm.yml"
APP="${ROOT}/compose/app.yml"
HEAVY_JVM="${ROOT}/compose/heavy-jvm.yml"
HEAVY_NATIVE="${ROOT}/compose/heavy-native-ai.yml"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-app-compose.XXXXXX")
trap 'chmod -R u+rwx "$WORK" 2>/dev/null || true; rm -rf "$WORK"' EXIT
PASS=0; FAIL=0

ok() { PASS=$((PASS + 1)); printf 'test-app-compose: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-app-compose: FAIL %s\n' "$1" >&2; }
assert_eq() {
  if [ "$2" = "$3" ]; then ok "$1"
  else bad "$1 (got '$2', want '$3')"; fi
}
assert_rc() {
  local name=$1 want=$2 rc=0; shift 2
  "$@" >/dev/null 2>&1 || rc=$?
  assert_eq "$name" "$rc" "$want"
}

CFG="${WORK}/config.yml"
SERVICES="${WORK}/services.txt"

t_config_validates() {
  # The app slice builds on the data slice: app and worker join
  # postgres, kafka, and temporal after they are healthy.
  if docker compose -f "$BASE" -f "$DATA" -f "$APP" config -q \
    >"${WORK}/cfg-q.log" 2>&1; then
    ok "compose config validates"
  else bad "compose config failed: $(cat "${WORK}/cfg-q.log")"; fi
  docker compose -f "$BASE" -f "$DATA" -f "$APP" config \
    >"$CFG" 2>"${WORK}/cfg.log" \
    || { bad "compose config render failed"; return; }
  ok "compose config renders"
  docker compose -f "$BASE" -f "$DATA" -f "$APP" config --services \
    | sort >"$SERVICES" 2>/dev/null \
    || { bad "service list failed"; return; }
  assert_eq "twelve data plus app services" "$(wc -l < "$SERVICES")" "12"
  for s in aegis app llm-embed llm-rerank onnx worker; do
    if grep -qxF "$s" "$SERVICES"; then ok "service $s present"
    else bad "service $s missing"; fi
  done
}

t_full_stack_merges() {
  if docker compose -f "$BASE" -f "$DATA" -f "$LGTM" -f "$APP" \
    config -q >"${WORK}/full-q.log" 2>&1; then
    ok "full stack merges"
  else bad "full stack failed: $(cat "${WORK}/full-q.log")"; fi
  local n
  n=$(docker compose -f "$BASE" -f "$DATA" -f "$LGTM" -f "$APP" \
    config --services 2>/dev/null | wc -l)
  assert_eq "seventeen day-state services" "$n" "17"
  for ov in "$HEAVY_JVM" "$HEAVY_NATIVE"; do
    local wmem
    wmem=$(docker compose -f "$BASE" -f "$DATA" -f "$LGTM" \
      -f "$APP" -f "$ov" config 2>/dev/null \
      | awk '/^  worker:/{on=1} /^  [a-z]/{if($0!="  worker:")on=0} on' \
      | grep -o 'mem_limit: "[0-9]*"' | head -n 1 \
      | grep -o '[0-9]*' || true)
    assert_eq "heavy worker 3.7g in $ov" "$wmem" "3972844748"
  done
}

# App-slice services only: the data slice has its own suite
# and must not be re-asserted here.
APPS="aegis app llm-embed llm-rerank onnx worker"

t_no_published_ports() {
  # app.yml alone cannot render (it joins data services), so
  # assert on source instead of on a partial render.
  if grep -q "published:" "$APP"; then
    bad "app slice publishes ports"
  else ok "no published ports in app slice"; fi
}

service_block() {
  awk -v s="^  $1:" '
    $0 ~ s { on = 1; next }
    /^  [a-z]/ { on = 0 }
    on { print }' "$CFG"
}

t_hardened_services() {
  local s blk
  for s in $APPS; do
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
    if printf '%s\n' "$blk" | grep -q "unless-stopped"; then
      ok "$s restarts on failure"
    else bad "$s missing restart policy"; fi
  done
}

t_mem_limits() {
  local s blk got sum=0
  for s in $APPS; do
    blk=$(service_block "$s")
    # Compose canonicalizes mem_limit to bytes; constants are
    # floor(gb * 2^30) for the Part 34 limits.
    got=$(printf '%s\n' "$blk" | grep -o 'mem_limit: "[0-9]*"' \
      | head -n 1 | grep -o '[0-9]*')
    case "$s" in
      app) assert_eq "app 1.5g" "$got" "1610612736" ;;
      worker) assert_eq "worker 1.3g" "$got" "1395864371" ;;
      llm-embed) assert_eq "llm-embed 0.8g" "$got" "858993459" ;;
      llm-rerank) assert_eq "llm-rerank 0.8g" "$got" "858993459" ;;
      onnx) assert_eq "onnx 0.6g" "$got" "644245094" ;;
      aegis) assert_eq "aegis 0.4g" "$got" "429496729" ;;
    esac
    sum=$((sum + got))
  done
  # 1610612736 + 1395864371 + 858993459 + 858993459 +
  # 644245094 + 429496729.
  assert_eq "app slice sums to 5.4g" "$sum" "5798205848"
}

t_images_pinned() {
  # Full-string checks run on the rendered config so split
  # digests cannot silently corrupt; counts stay on source to
  # keep this suite independent of the data slice.
  if grep -q "image: .*:latest" "$APP"; then
    bad "moving latest tag used"
  else ok "no moving latest tag"; fi
  local builds
  builds=$(grep -c "dockerfile: compose/app/Dockerfile" "$APP" || true)
  assert_eq "two local app builds" "$builds" "2"
  local llama_hash onnx_hash bb_hash
  llama_hash=fd349ea1bebb5b2eb1e31987260d955261d6c9f2d72bf7768d7922e76f0dcb1a
  onnx_hash=a23da0977bbc4aca4d3de56ad648ebde86031e61d7a3b7cbe1daaebbc7f6ad3d
  bb_hash=b2e35951f72501f6a99f1bf45bcfe6d4795be08c518c2f97d0ed2fe776958a3b
  for img in \
    "ghcr.io/ggml-org/llama.cpp:server@sha256:${llama_hash}" \
    "ghcr.io/ggml-org/llama.cpp:server@sha256:${llama_hash}" \
    "mcr.microsoft.com/onnxruntime/server:v1.0.0@sha256:${onnx_hash}" \
    "busybox:uclibc@sha256:${bb_hash}"; do
    if grep -qF "$img" "$CFG"; then
      ok "rendered pin intact: ${img%%@*}"
    else bad "rendered pin broken: ${img%%@*}"; fi
  done
}

t_jvm_flags() {
  if grep -q "Xmx1024m" "$CFG" \
    && grep -q "MaxMetaspaceSize=192m" "$CFG"; then
    ok "app heap layout present"
  else bad "app heap layout missing"; fi
  if grep -q "Xmx640m" "$CFG" \
    && grep -q "MaxMetaspaceSize=160m" "$CFG"; then
    ok "worker heap layout present"
  else bad "worker heap layout missing"; fi
}

t_health_endpoints() {
  if grep -q "actuator/health/readiness" "$CFG"; then
    ok "actuator readiness probed"
  else bad "actuator readiness missing"; fi
  if grep -q "/health" "$CFG"; then
    ok "model /health probed"
  else bad "model health missing"; fi
  if grep -q "/dev/tcp/localhost/8001" "$CFG"; then
    ok "onnx tcp probe present"
  else bad "onnx probe missing"; fi
}

t_llm_ctx() {
  local n
  n=$(grep -c -- "--ctx-size" "$APP" || true)
  if [ "$n" = "2" ]; then ok "both llm services pin ctx-size flag"
  else bad "llm ctx-size flag wrong: $n"; fi
  n=$(grep -c '"1024"' "$APP" || true)
  if [ "$n" = "2" ]; then ok "both llm services cap 1024 tokens"
  else bad "llm ctx-size value wrong: $n"; fi
}

t_onnx_settings() {
  if grep -q "model_path" "$APP" \
    && grep -q "http_port" "$APP"; then
    ok "onnx serving flags present"
  else bad "onnx flags missing"; fi
}

t_aegis_stub() {
  if grep -q "aegis stub" "$APP" \
    && grep -q "restart: unless-stopped" "$CFG"; then
    ok "aegis stub documented and always on"
  else bad "aegis stub incomplete"; fi
}

t_heavy_overrides() {
  for ov in "$HEAVY_JVM" "$HEAVY_NATIVE"; do
    if grep -q "3.7" "$ov" && grep -q "HEAVY_MODE" "$ov"; then
      ok "heavy override pins 3.7g mode in $ov"
    else bad "heavy override incomplete: $ov"; fi
  done
  if grep -q "Heavy-JVM" "$HEAVY_JVM" \
    && grep -q "Heavy-Native-AI" "$HEAVY_NATIVE"; then
    ok "heavy modes named per ADR-0087"
  else bad "heavy mode names missing"; fi
}

t_ctl_fixture() {
  CTL_FX="${WORK}/sops-fx"; CTL_MB="${WORK}/mocks"
  CTL_LOG="${WORK}/ctl.log"
  local sops_b="/srv/data/meanders/tools/bin/sops"
  local akg="/srv/data/meanders/tools/bin/age-keygen"
  [ -x "$sops_b" ] || sops_b=$(command -v sops)
  [ -x "$akg" ] || akg=$(command -v age-keygen)
  mkdir -p "$CTL_MB" "${CTL_FX}/secrets" "${CTL_FX}/runsec"
  chmod 0700 "${CTL_FX}/secrets"
  cat > "${CTL_MB}/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s|%s\n' "${MEANDERS_SECRETS_DIR:-}" "$*" >> "${MOCK_LOG}"
exit 0
EOF
  cat > "${CTL_MB}/findmnt" <<'EOF'
#!/usr/bin/env bash
printf 'tmpfs\n'
EOF
  chmod 0755 "${CTL_MB}/docker" "${CTL_MB}/findmnt"
  CTL_AK="${CTL_FX}/secrets/age.key"
  local pub
  ( umask 077; "$akg" -o "$CTL_AK" >/dev/null 2>&1 )
  chmod 0600 "$CTL_AK"
  pub=$("$akg" -y "$CTL_AK")
  # Raw secret bytes need --input-type text: sops picks the
  # decrypt store by file extension, and dotenv envelopes do
  # not parse as .txt (same rule applies to real secrets).
  printf 'smoke-secret-1' > "${CTL_FX}/plain.txt"
  "$sops_b" --encrypt --age "$pub" --input-type text \
    "${CTL_FX}/plain.txt" > "${CTL_FX}/secrets/pg_password.sops.txt"
  rm -f "${CTL_FX}/plain.txt"
  printf 'creation_rules:\n  - age: %s\n' "$pub" \
    > "${CTL_FX}/secrets/.sops.yaml"
  : > "$CTL_LOG"
}

t_ctl_wiring() {
  if MEANDERS_DATA_ROOT="$CTL_FX" \
    MEANDERS_SECRETS_DIR="${CTL_FX}/runsec" \
    MEANDERS_AGE_KEY_FILE="$CTL_AK" \
    MEANDERS_SOPS_DIR="${CTL_FX}/secrets" \
    MEANDERS_DOCKER_BIN="${CTL_MB}/docker" \
    MEANDERS_FINDMNT_BIN="${CTL_MB}/findmnt" MOCK_LOG="$CTL_LOG" \
    bash "$CTL" compose up -d; then
    ok "meanders-ctl compose up decrypts and forwards"
  else bad "meanders-ctl compose up failed"; fi
  if grep -qF "${CTL_FX}/runsec|compose up -d" "$CTL_LOG"; then
    ok "secrets dir forwarded to compose"
  else bad "secrets dir not forwarded"; fi
}

t_ctl_secret_content() {
  if [ -f "${CTL_FX}/runsec/pg_password.txt" ]; then
    ok "secret materialized in tmpfs"
  else bad "secret missing from tmpfs"; fi
  if [ "$(cat "${CTL_FX}/runsec/pg_password.txt")" = "smoke-secret-1" ]; then
    ok "secret content decrypts intact"
  else bad "secret content wrong"; fi
  local tgt
  tgt=$(grep -c "target: pg_password.txt" "$CFG" || true)
  assert_eq "five pg_password mounts land on .txt" "$tgt" "5"
}

t_dockerfile_pins() {
  local df="${ROOT}/compose/app/Dockerfile"
  [ -f "$df" ] || { bad "app Dockerfile missing"; return; }
  ok "app Dockerfile present"
  local full_g full_r got_g got_r
  full_g=d2f954187670397de6dd42c5c3a9d4535409b590059c6dff24e59ba67cecc3
  full_r=ca5000ff757faaa44748b4fa89df65c62b97a1cc0ed9856b39b6e1eda9d8abe
  got_g=$(grep -h "^ARG GRADLE_[AB]=" "$df" | sort \
    | sed 's/.*=//' | tr -d '\n')
  got_r=$(grep -h "^ARG RUNTIME_[AB]=" "$df" | sort \
    | sed 's/.*=//' | tr -d '\n')
  assert_eq "gradle digest halves rebuild" "$got_g" "$full_g"
  assert_eq "corretto digest halves rebuild" "$got_r" "$full_r"
  if grep -q "bootJar" "$df" \
    && grep -q "ENTRYPOINT" "$df" \
    && grep -q "USER 65534" "$df"; then
    ok "app image builds boot jar as nobody"
  else bad "app image wiring incomplete"; fi
  local ep="${ROOT}/compose/app/entrypoint.sh"
  [ -f "$ep" ] || { bad "app entrypoint missing"; return; }
  if grep -q "SPRING_DATASOURCE_PASSWORD" "$ep" \
    && grep -q 'exec java' "$ep"; then
    ok "app entrypoint wires password and runs jar"
  else bad "app entrypoint incomplete"; fi
}

t_no_os_drive_paths() {
  if grep -n "/var/lib/docker\|/home/\|/root/" "$BASE" "$APP" \
    "$HEAVY_JVM" "$HEAVY_NATIVE"; then
    bad "OS-drive path in compose files"
  else ok "no OS-drive paths in compose files"; fi
}

t_config_validates
t_full_stack_merges
t_no_published_ports
t_hardened_services
t_mem_limits
t_images_pinned
t_jvm_flags
t_health_endpoints
t_llm_ctx
t_onnx_settings
t_aegis_stub
t_heavy_overrides
t_ctl_fixture
t_ctl_wiring
t_ctl_secret_content
t_dockerfile_pins
t_no_os_drive_paths
printf 'test-app-compose: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
