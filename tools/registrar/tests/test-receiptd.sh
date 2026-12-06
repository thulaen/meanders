#!/usr/bin/env bash
# Unit, socket, SO_PEERCRED, and permission-denial tests for meanders-receiptd.
# REQ: REQ-23-086
# REQ: REQ-23-092
# REQ: REQ-23-095
set -euo pipefail; export LC_ALL=C.UTF-8
unset MEANDERS_DATA_ROOT MEANDERS_REGISTRAR_DIR MEANDERS_SOCKET_PATH \
  MEANDERS_TMPDIR
HERE=$(cd "$(dirname "$0")" && pwd -P)
REG_DIR=$(cd "${HERE}/.." && pwd -P)
SUT="${REG_DIR}/meanders-receiptd.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-rcptd.XXXXXX")
DAEMON_PID=""
cleanup() {
  if [ -n "$DAEMON_PID" ]; then
    kill "$DAEMON_PID" 2>/dev/null || true
    wait "$DAEMON_PID" 2>/dev/null || true
  fi
  chmod -R u+rwX "$WORK" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT
PASS=0 FAIL=0
K1="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
K2="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb-0123456789ab"
K3="nontext-0123456789ab"
SHA1="0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
ok() { PASS=$((PASS + 1)); printf 'test-receiptd: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-receiptd: FAIL %s\n' "$1" >&2; }
assert_ok() {
  local nm=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$nm"; else bad "$nm"; fi
}
assert_fail() {
  local nm=$1; shift
  if "$@" >/dev/null 2>&1; then bad "$nm (expected fail)"; else ok "$nm"; fi
}
assert_out() {
  local nm=$1 want_rc=$2 pat=$3 out rc=0; shift 3
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq "$want_rc" ] && [[ "$out" == *"$pat"* ]]; then ok "$nm"
  else bad "$nm (rc=${rc}/${want_rc}, pat=${pat}, out=${out})"; fi
}
send_pipe() {
  local st=$1 req=$2
  printf '%s\n' "$req" | MEANDERS_DATA_ROOT="$WORK" \
    MEANDERS_REGISTRAR_DIR="$st" \
    MEANDERS_PEERCRED_REQUIRED=0 bash "$SUT" --handle-request
}
start_daemon() {
  local st=$1 sock=$2 uids=$3 i=0
  MEANDERS_DATA_ROOT="$WORK" \
    MEANDERS_REGISTRAR_DIR="$st" MEANDERS_SOCKET_PATH="$sock" \
    MEANDERS_ALLOW_UIDS="$uids" MEANDERS_CLIENT_USER="" \
    bash "$SUT" --serve >/dev/null 2>&1 &
  DAEMON_PID=$!
  while [ "$i" -lt 30 ] && [ ! -S "$sock" ]; do sleep 0.1; i=$((i + 1)); done
  [ -S "$sock" ]
}
stop_daemon() {
  if [ -n "$DAEMON_PID" ]; then
    kill "$DAEMON_PID" 2>/dev/null || true
    wait "$DAEMON_PID" 2>/dev/null || true
    DAEMON_PID=""
  fi
}

test_config_guards() {
  assert_fail "missing mode" bash "$SUT"
  assert_fail "unknown option" bash "$SUT" --bogus
  assert_fail "multiple modes" bash "$SUT" --install --verify
  assert_fail "root slash rejected" bash "$SUT" --verify --root /
  assert_fail "missing root dir" bash "$SUT" --verify --root "${WORK}/nope"
  assert_fail "DATA_ROOT traversal" \
    env MEANDERS_DATA_ROOT="/srv/data/../tmp" bash "$SUT" --install --dry-run
  local outside="/opt/outside"
  assert_fail "store outside DATA_ROOT" \
    env MEANDERS_REGISTRAR_DIR="$outside" bash "$SUT" --install --dry-run
  assert_fail "TMPDIR outside DATA_ROOT" \
    env MEANDERS_TMPDIR="$outside" bash "$SUT" --install --dry-run
  assert_out "refuse review-receipts dir" 2 "refusing to manage" \
    env MEANDERS_REGISTRAR_DIR="/srv/data/meanders/review-receipts" \
    bash "$SUT" --install --dry-run
  assert_fail "double-slash review-receipts blocked" \
    env MEANDERS_REGISTRAR_DIR="/srv/data/meanders//review-receipts" \
    bash "$SUT" --install --dry-run
  assert_fail "bad REQ_TIMEOUT" \
    env MEANDERS_REQ_TIMEOUT="0" bash "$SUT" --install --dry-run
  assert_fail "bad ALLOW_UIDS" \
    env MEANDERS_ALLOW_UIDS="abc" bash "$SUT" --install --dry-run
  assert_fail "bad user name" \
    env MEANDERS_REGISTRAR_USER="Bad;User" bash "$SUT" --install --dry-run
  assert_fail "bad client user" \
    env MEANDERS_CLIENT_USER="Bad User" bash "$SUT" --install --dry-run
}

test_protocol_validation() {
  local st="${WORK}/store1" big
  mkdir -p "$st"; chmod 0750 "$st"
  assert_out "pipe PING ok" 0 "OK PONG" send_pipe "$st" "PING"
  assert_out "PING extra arg" 1 "unknown command" send_pipe "$st" "PING extra"
  assert_out "empty request" 1 "malformed request" send_pipe "$st" ""
  assert_out "leading space" 1 "malformed request" send_pipe "$st" " PING"
  assert_out "double space" 1 "malformed request" send_pipe "$st" "GET  ${K1}"
  big=$(printf 'A%.0s' {1..520})
  assert_out "oversized line" 1 "malformed request" send_pipe "$st" "$big"
  assert_out "shell metachar" 1 "malformed request" \
    send_pipe "$st" "INIT ${K1} \$(id)"
  assert_out "path traversal key" 1 "malformed request" \
    send_pipe "$st" "GET ../../etc/passwd"
  assert_out "DELETE blocked" 1 "unknown command" \
    send_pipe "$st" "DELETE ${K1}"
  assert_out "TRUNCATE blocked" 1 "unknown command" \
    send_pipe "$st" "TRUNCATE ${K1}"
  assert_out "bad patch_key" 1 "invalid patch_key" \
    send_pipe "$st" "INIT deadbeef sess1"
  assert_out "bad session .." 1 "invalid author_session" \
    send_pipe "$st" "INIT ${K1} a..b"
  assert_out "bad INIT arity" 1 "bad INIT arity" send_pipe "$st" "INIT ${K1}"
  assert_out "bad GET arity" 1 "bad GET arity" send_pipe "$st" "GET ${K1} x"
  assert_out "bad RECORD arity" 1 "bad arity" send_pipe "$st" "RECORD ${K1}"
}

test_append_only_and_schema() {
  local st="${WORK}/store2" f mod
  mkdir -p "$st"; chmod 0750 "$st"
  assert_out "INIT K1" 0 "OK INIT ${K1}" send_pipe "$st" "INIT ${K1} auth-1"
  assert_out "INIT K2 suffix" 0 "OK INIT ${K2}" \
    send_pipe "$st" "INIT ${K2} auth-2"
  assert_out "INIT K3 nontext" 0 "OK INIT ${K3}" \
    send_pipe "$st" "INIT ${K3} auth-3"
  f="${st}/${K1}.receipt"
  mod=$(stat -c '%a' "$f")
  if [ "$mod" = "640" ]; then ok "receipt mode 640"
  else bad "receipt mode ${mod} != 640"; fi
  assert_out "duplicate INIT rejected" 1 "already initialized" \
    send_pipe "$st" "INIT ${K1} hijack-auth"
  if grep -qxF "author_session=auth-1" "$f"; then ok "INIT preserved"
  else bad "INIT header overwritten"; fi
  assert_out "RECORD invalid skill" 1 "invalid skill" \
    send_pipe "$st" "RECORD ${K1} ganitevolve ${SHA1} PASS s1"
  assert_out "RECORD invalid sha" 1 "invalid sha256" \
    send_pipe "$st" "RECORD ${K1} code deadbeef PASS s1"
  assert_out "RECORD invalid verdict" 1 "invalid verdict" \
    send_pipe "$st" "RECORD ${K1} code ${SHA1} SKIP s1"
  assert_out "RECORD before INIT" 1 "not initialized" \
    send_pipe "$st" "RECORD ${K1/a/c} code ${SHA1} PASS s1"
  assert_out "RECORD code PASS" 0 "OK RECORD ${K1} code" \
    send_pipe "$st" "RECORD ${K1} code ${SHA1} PASS s1"
  assert_out "RECORD jit-tests PASS" 0 "OK RECORD ${K1} jit-tests" \
    send_pipe "$st" "RECORD ${K1} jit-tests ${SHA1} PASS s-jit"
  assert_out "duplicate RECORD rejected" 1 "skill already recorded" \
    send_pipe "$st" "RECORD ${K1} code ${SHA1} FAIL s2"
  assert_out "adversarial same session rejected" 1 "matches author" \
    send_pipe "$st" "RECORD ${K1} adversarial ${SHA1} PASS auth-1"
  assert_out "adversarial distinct session ok" 0 "OK RECORD ${K1} adversarial" \
    send_pipe "$st" "RECORD ${K1} adversarial ${SHA1} PASS adv-9"
  assert_out "GET returns schema=1" 0 "skill=code|${SHA1}|PASS|s1" \
    send_pipe "$st" "GET ${K1}"
  assert_out "GET missing key" 1 "not found" send_pipe "$st" "GET ${K1/a/d}"
  if [ ! -e "${st}/.${K1/a/d}.lock" ]; then ok "GET missing creates no lock"
  else bad "GET missing created lock file"; fi
}

test_tamper_and_symlinks() {
  local -x MEANDERS_DATA_ROOT="$WORK"
  local st="${WORK}/store3" linkst="${WORK}/linkstore"
  mkdir -p "$st"; chmod 0750 "$st"; ln -s "$st" "$linkst"
  assert_out "symlink store rejected" 1 "store unavailable" \
    send_pipe "$linkst" "INIT ${K1} auth-1"
  ln -s /etc/passwd "${st}/${K1}.receipt"
  assert_out "symlink receipt rejected" 1 "already initialized" \
    send_pipe "$st" "INIT ${K1} auth-1"
  rm -f "${st}/${K1}.receipt" "${st}/.${K1}.lock"
  ln -s /dev/null "${st}/.${K1}.lock"
  assert_out "symlink lock rejected" 1 "lock is symlink" \
    send_pipe "$st" "INIT ${K1} auth-1"
  rm -f "${st}/.${K1}.lock"
  printf 'schema=1\npatch_key=%s\nauthor_session=a1\nbad=line\n' "$K1" \
    > "${st}/${K1}.receipt"
  assert_out "corrupt receipt rejected on GET" 1 "not found" \
    send_pipe "$st" "GET ${K1}"
  assert_out "corrupt receipt rejected on RECORD" 1 "corrupt" \
    send_pipe "$st" "RECORD ${K1} code ${SHA1} PASS s1"
  printf 'schema=1\nschema=1\npatch_key=%s\nauthor_session=a1\n' "$K1" \
    > "${st}/${K1}.receipt"
  assert_out "duplicate header rejected" 1 "not found" \
    send_pipe "$st" "GET ${K1}"
  printf 'schema=1\npatch_key=%s\nauthor_session=a1\n' "$K1" \
    > "${st}/${K1}.receipt"
  local stub="${WORK}/uidstub"; mkdir -p "$stub"
  cat > "${stub}/stat" <<'EOF'
#!/usr/bin/env bash
if [ "${2:-}" = "%u" ]; then echo 99999; else /usr/bin/stat "$@"; fi
EOF
  chmod +x "${stub}/stat"
  assert_out "foreign-owned store rejected" 1 "store unavailable" \
    env PATH="${stub}:${PATH}" bash -c "printf 'GET %s\n' '${K1}' \
      | MEANDERS_REGISTRAR_DIR='${st}' MEANDERS_PEERCRED_REQUIRED=0 \
      bash '${SUT}' --handle-request"
  assert_fail "serve rejects foreign-owned store" \
    env PATH="${stub}:${PATH}" MEANDERS_REGISTRAR_DIR="$st" \
    MEANDERS_SOCKET_PATH="${WORK}/run/f.sock" bash "$SUT" --serve --dry-run
}

test_serve_and_peercred() {
  local st="${WORK}/store4" sock="${WORK}/run/receiptd.sock"
  mkdir -p "$st"; chmod 0755 "$st"
  assert_fail "serve rejects world-readable store" \
    env MEANDERS_DATA_ROOT="$WORK" \
    MEANDERS_REGISTRAR_DIR="$st" MEANDERS_SOCKET_PATH="$sock" \
    bash "$SUT" --serve --dry-run
  chmod 0750 "$st"
  assert_out "serve dry-run ok" 0 "mode=0660" \
    env MEANDERS_DATA_ROOT="$WORK" \
    MEANDERS_REGISTRAR_DIR="$st" MEANDERS_SOCKET_PATH="$sock" \
    bash "$SUT" --serve --dry-run
  assert_out "pipe peercred required fails closed" 1 "peercred unavailable" \
    bash -c "printf 'PING\n' | MEANDERS_DATA_ROOT='${WORK}' \
    MEANDERS_REGISTRAR_DIR='${st}' \
      MEANDERS_PEERCRED_REQUIRED=1 bash '${SUT}' --handle-request"
  assert_fail "client missing socket" \
    env MEANDERS_SOCKET_PATH="${WORK}/run/missing.sock" \
    bash "$SUT" --client PING
  start_daemon "$st" "$sock" "65534" || { bad "daemon start deny"; return 0; }
  assert_out "SO_PEERCRED rejects unauthorized UID" 1 "unauthorized peer" \
    env MEANDERS_SOCKET_PATH="$sock" bash "$SUT" --client PING
  stop_daemon
}

test_root_serve_flow() {
  local r="${WORK}/rootserve" i=0
  mkdir -p "${r}/srv/data/meanders/registrar-receipts"
  chmod 0750 "${r}/srv/data/meanders/registrar-receipts"
  MEANDERS_ALLOW_UIDS="$(id -u)" MEANDERS_CLIENT_USER="" \
    bash "$SUT" --root "$r" --serve >/dev/null 2>&1 &
  DAEMON_PID=$!
  local rsock="${r}/run/meanders-receiptd/receiptd.sock"
  while [ "$i" -lt 30 ] && [ ! -S "$rsock" ]; do sleep 0.1; i=$((i + 1)); done
  assert_out "root --serve PING" 0 "OK PONG" \
    bash "$SUT" --root "$r" --client PING
  assert_out "root --serve INIT" 0 "OK INIT ${K1}" \
    bash "$SUT" --root "$r" --client INIT "$K1" root-auth
  assert_out "root --serve GET" 0 "author_session=root-auth" \
    bash "$SUT" --root "$r" --client GET "$K1"
  stop_daemon
}

test_live_socket_flow() {
  local st="${WORK}/store4" sock="${WORK}/run/receiptd.sock" smod rc=0 sk p
  local -a pids=()
  start_daemon "$st" "$sock" "$(id -u)" || { bad "daemon start"; return 0; }
  smod=$(stat -c '%a' "$sock")
  if [ "$smod" = "660" ]; then ok "socket mode 660"
  else bad "socket mode ${smod} != 660"; fi
  assert_out "client PING" 0 "OK PONG" \
    env MEANDERS_SOCKET_PATH="$sock" bash "$SUT" --client PING
  assert_out "client INIT" 0 "OK INIT ${K1}" \
    env MEANDERS_SOCKET_PATH="$sock" bash "$SUT" --client INIT "$K1" auth-s
  for sk in code security tdd qa; do
    MEANDERS_SOCKET_PATH="$sock" bash "$SUT" --client \
      RECORD "$K1" "$sk" "$SHA1" PASS "s-${sk}" >/dev/null &
    pids+=($!)
  done
  for p in "${pids[@]}"; do wait "$p" || rc=1; done
  if [ "$rc" -eq 0 ] \
    && [ "$(grep -c '^skill=' "${st}/${K1}.receipt")" -eq 4 ]; then
    ok "concurrent flock RECORD 4 skills"
  else bad "concurrent flock RECORD failed"; fi
  assert_out "client GET" 0 "skill=qa|${SHA1}|PASS|s-qa" \
    env MEANDERS_SOCKET_PATH="$sock" bash "$SUT" --client GET "$K1"
  assert_out "client DELETE rejected" 1 "unknown command" \
    env MEANDERS_SOCKET_PATH="$sock" bash "$SUT" --client DELETE "$K1"
  assert_fail "client newline rejected" \
    env MEANDERS_SOCKET_PATH="$sock" bash "$SUT" --client $'PING\nDELETE'
  stop_daemon
}

test_install_verify_and_perms() {
  local root="${WORK}/root" st="${WORK}/rostore" drop
  mkdir -p "$root" "$st"
  assert_out "install dry-run" 0 "dry-run install" \
    bash "$SUT" --install --dry-run
  assert_ok "install into --root" \
    env MEANDERS_CLIENT_USER="agentuser" bash "$SUT" --install --root "$root"
  assert_ok "verify --root passes" bash "$SUT" --verify --root "$root"
  drop="${root}/etc/systemd/system/meanders-receiptd.service.d/10-client.conf"
  if [ -r "$drop" ]; then ok "client drop-in written"
  else bad "missing 10-client.conf drop-in"; fi
  chmod 0755 "${root}/srv/data/meanders/registrar-receipts"
  assert_fail "verify fails on 0755 store" bash "$SUT" --verify --root "$root"
  chmod 0750 "${root}/srv/data/meanders/registrar-receipts"
  sed -i '/^NoNewPrivileges=yes$/d' \
    "${root}/etc/systemd/system/meanders-receiptd.service"
  assert_fail "verify fails without NoNewPrivileges" \
    bash "$SUT" --verify --root "$root"
  chmod 0550 "$st"
  if [ "$EUID" -ne 0 ]; then
    assert_fail "direct write to 0550 store denied" \
      bash -c ": > '${st}/forged.receipt'"
  fi
  chmod 0750 "$st"
}

test_dagger_style_tmp_root() {
  local t out
  # Rule 5: data stays on BASE_TMP; /proc/self/root makes the path text
  # fall outside /srv/data like the Dagger /run/meanders/tmp root.
  t=$(mktemp -d "${BASE_TMP}/rcptd-dg.XXXXXX"); mkdir -p "${t}/run/meanders/tmp"
  t="/proc/self/root${t}"
  if out=$(RCPTD_NESTED=1 TMPDIR="${t}/run/meanders/tmp" \
    bash "${HERE}/test-receiptd.sh" 2>&1); then
    ok "store under /run/meanders-style TMPDIR"
  else bad "dagger-style TMPDIR run: ${out}"; fi
  rm -rf "$t"
}

if [ -n "${RCPTD_NESTED:-}" ]; then
  test_protocol_validation
  test_append_only_and_schema
else
  test_config_guards
  test_protocol_validation
  test_append_only_and_schema
  test_tamper_and_symlinks
  test_serve_and_peercred
  test_root_serve_flow
  test_live_socket_flow
  test_install_verify_and_perms
  test_dagger_style_tmp_root
fi
printf 'test-receiptd: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
