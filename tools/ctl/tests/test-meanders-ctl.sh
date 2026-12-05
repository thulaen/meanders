#!/usr/bin/env bash
# Unit & edge-case tests for tools/ctl/meanders-ctl.sh (B0.5-08).
# REQ: REQ-04-001
# REQ: REQ-04-076
# REQ: REQ-04-077
# REQ: REQ-31-001
# REQ: REQ-31-008
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
CTL=$(cd "${HERE}/.." && pwd -P)/meanders-ctl.sh
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-ctl.XXXXXX")
trap 'chmod -R u+rwx "$WORK" 2>/dev/null || true; rm -rf "$WORK"' EXIT
PASS=0 FAIL=0

ok() { PASS=$((PASS + 1)); printf 'test-ctl: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-ctl: FAIL %s\n' "$1" >&2; }
assert_eq() {
  if [ "$2" = "$3" ]; then ok "$1"
  else bad "$1 (got '$2', want '$3')"; fi
}
assert_ne() {
  if [ "$2" != "$3" ]; then ok "$1"
  else bad "$1 (unexpectedly equal to '$3')"; fi
}
assert_rc() {
  local name=$1 want=$2 rc=0; shift 2
  "$@" >/dev/null 2>&1 || rc=$?
  assert_eq "$name" "$rc" "$want"
}
assert_ok() {
  local name=$1; shift
  if "$@"; then ok "$name"; else bad "$name"; fi
}

mk_mocks() {
  local mb="${WORK}/mocks"; mkdir -p "$mb"
  cat > "${mb}/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s|%s|%s\n' "${MEANDERS_WORKER_MODE:-}" \
  "${MEANDERS_SECRETS_DIR:-}" "$*" >> "${MOCK_LOG}"
if [ "${1:-}" = "ps" ]; then
  case "$*" in
    *service=worker*) echo "cid_worker_1" ;;
    *service=crawl*) echo "cid_crawl_1" ;;
    *) [ "${MOCK_RUNNING_PROJ:-0}" = "1" ] && echo "cid_app_1" || true ;;
  esac; exit 0
fi
exit "${MOCK_DOCKER_RC:-0}"
EOF
  cat > "${mb}/systemctl" <<'EOF'
#!/usr/bin/env bash
printf 'systemctl %s\n' "$*" >> "${MOCK_LOG}"
[ "${1:-}" = "is-active" ] && exit "${MOCK_SVC_ACTIVE:-0}"
exit "${MOCK_SVC_RC:-0}"
EOF
  cat > "${mb}/findmnt" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${MOCK_FSTYPE:-tmpfs}"
EOF
  chmod 0755 "${mb}/docker" "${mb}/systemctl" "${mb}/findmnt"
}

test_cli_and_paths() {
  local out
  assert_rc "no args exits 2" 2 bash "$CTL"
  assert_rc "unknown cmd exits 2" 2 bash "$CTL" bogus
  assert_rc "--help exits 0" 0 bash "$CTL" --help
  assert_rc "bad DATA_ROOT .. exits 2" 2 env MEANDERS_DATA_ROOT="/srv/../tmp" \
    bash "$CTL" --help
  assert_rc "bad DATA_ROOT // exits 2" 2 env MEANDERS_DATA_ROOT="/srv//data" \
    bash "$CTL" --help
  assert_rc "relative DATA_ROOT exits 2" 2 env MEANDERS_DATA_ROOT="srv/data" \
    bash "$CTL" --help
  out=$(env MEANDERS_DATA_ROOT="/srv/data/meanders" \
    bash "$CTL" freeze-forum --status)
  if printf '%s\n' "$out" | grep -qF "flag=/srv/data/meanders/state/" \
    && ! printf '%s\n' "$out" | grep -qF "/meanders/meanders/"; then
    ok "DATA_ROOT=/srv/data/meanders avoids double meanders path"
  else bad "double meanders path: $out"; fi
}

setup_sops_fixture() {
  local fx="${WORK}/sops-fx" pub ak sops_b="/srv/data/meanders/tools/bin/sops"
  local akg="/srv/data/meanders/tools/bin/age-keygen"
  [ -x "$sops_b" ] || sops_b=$(command -v sops)
  [ -x "$akg" ] || akg=$(command -v age-keygen)
  mkdir -p "${fx}/secrets" "${fx}/runsec" "${fx}/xdg"
  chmod 0700 "${fx}/secrets" "${fx}/xdg"
  ak="${fx}/secrets/age.key"
  ( umask 077; "$akg" -o "$ak" >/dev/null 2>&1 ); chmod 0600 "$ak"
  pub=$("$akg" -y "$ak")
  printf 'APP_TEST_TOKEN=alpha-987654\n' > "${fx}/plain.env"
  "$sops_b" --encrypt --age "$pub" --input-type dotenv --output-type dotenv \
    "${fx}/plain.env" > "${fx}/secrets/app.sops.env"
  rm -f "${fx}/plain.env"
  printf 'creation_rules:\n  - age: %s\n' "$pub" > "${fx}/secrets/.sops.yaml"
}

test_compose_guards() {
  local fx="${WORK}/sops-fx" mb="${WORK}/mocks" log="${WORK}/d1.log"
  local ak="${fx}/secrets/age.key"
  local eb=(env MEANDERS_DATA_ROOT="$fx" MEANDERS_SECRETS_DIR="${fx}/runsec"
    MEANDERS_AGE_KEY_FILE="$ak" MEANDERS_SOPS_DIR="${fx}/secrets"
    MEANDERS_DOCKER_BIN="${mb}/docker" MOCK_LOG="$log")
  assert_rc "compose no sub exits 2" 2 "${eb[@]}" bash "$CTL" compose
  assert_rc "compose bad sub exits 2" 2 "${eb[@]}" bash "$CTL" compose ps
  assert_rc "non-tmpfs fails closed (real)" 1 "${eb[@]}" \
    bash "$CTL" compose up -d
  assert_rc "non-tmpfs fails closed (ext4)" 1 "${eb[@]}" \
    MEANDERS_FINDMNT_BIN="${mb}/findmnt" MOCK_FSTYPE=ext4 \
    bash "$CTL" compose up -d
  printf 'KEEP_ME=1\n' > "${fx}/secrets/keep.txt"
  assert_rc "compose down refuses non-tmpfs wipe" 1 "${eb[@]}" \
    MEANDERS_SECRETS_DIR="${fx}/secrets" bash "$CTL" compose down --dry-run
  assert_ok "non-tmpfs preserved on down" test -f "${fx}/secrets/keep.txt"
  rm -f "${fx}/secrets/keep.txt"
  chmod 0644 "$ak"
  assert_rc "age key 0644 rejected" 1 "${eb[@]}" \
    MEANDERS_FINDMNT_BIN="${mb}/findmnt" bash "$CTL" compose up -d
  chmod 0600 "$ak"; ln -s "$ak" "${fx}/age-link.key"
  assert_rc "age key symlink rejected" 2 "${eb[@]}" \
    MEANDERS_AGE_KEY_FILE="${fx}/age-link.key" \
    MEANDERS_FINDMNT_BIN="${mb}/findmnt" bash "$CTL" compose up -d
  ln -s "${fx}/runsec" "${fx}/runsec-link"
  assert_rc "secrets dir symlink rejected" 2 "${eb[@]}" \
    MEANDERS_SECRETS_DIR="${fx}/runsec-link" \
    MEANDERS_FINDMNT_BIN="${mb}/findmnt" bash "$CTL" compose up -d
  mkdir -p "${fx}/ww"; chmod 0777 "${fx}/ww"
  cp "$ak" "${fx}/ww/age.key"; chmod 0600 "${fx}/ww/age.key"
  assert_rc "world-writable key parent rejected" 1 "${eb[@]}" \
    MEANDERS_AGE_KEY_FILE="${fx}/ww/age.key" \
    MEANDERS_FINDMNT_BIN="${mb}/findmnt" bash "$CTL" compose up -d
  mkdir -p "${fx}/empty-sops"
  assert_rc "empty sops dir rejected" 1 "${eb[@]}" \
    MEANDERS_SOPS_DIR="${fx}/empty-sops" \
    MEANDERS_FINDMNT_BIN="${mb}/findmnt" bash "$CTL" compose up -d
}

test_compose_up_down() {
  local fx="${WORK}/sops-fx" mb="${WORK}/mocks" log="${WORK}/d2.log"
  local ak="${fx}/secrets/age.key"
  local eb=(env MEANDERS_DATA_ROOT="$fx" MEANDERS_SECRETS_DIR="${fx}/runsec"
    MEANDERS_AGE_KEY_FILE="$ak" MEANDERS_SOPS_DIR="${fx}/secrets"
    MEANDERS_DOCKER_BIN="${mb}/docker" MEANDERS_FINDMNT_BIN="${mb}/findmnt"
    MOCK_FSTYPE=tmpfs MOCK_LOG="$log")
  : > "$log"
  assert_rc "compose up -d ignores .sops.yaml" 0 "${eb[@]}" \
    bash "$CTL" compose up -d
  assert_eq "secrets dir 700" "$(stat -c '%a' "${fx}/runsec")" "700"
  assert_eq "decrypted file 600" "$(stat -c '%a' "${fx}/runsec/app.env")" "600"
  assert_eq "decrypted plaintext matches" \
    "$(cat "${fx}/runsec/app.env")" "APP_TEST_TOKEN=alpha-987654"
  assert_rc "docker compose up logged" 0 grep -qF \
    "day|${fx}/runsec|compose up -d" "$log"
  assert_rc "compose run succeeds" 0 "${eb[@]}" \
    bash "$CTL" compose run --rm --no-deps app check
  assert_rc "compose down -v rejected" 2 "${eb[@]}" bash "$CTL" compose down -v
  assert_rc "compose down --volumes=true rejected" 2 "${eb[@]}" \
    bash "$CTL" compose down --volumes=true
  assert_rc "compose down -vt 10 rejected" 2 "${eb[@]}" \
    bash "$CTL" compose down -vt 10
  assert_rc "compose down --dry-run keeps secrets" 0 "${eb[@]}" \
    bash "$CTL" compose down --dry-run
  assert_ok "--dry-run preserved secrets" test -f "${fx}/runsec/app.env"
  assert_rc "compose down cleans secrets" 0 "${eb[@]}" bash "$CTL" compose down
  assert_eq "secrets wiped on down" \
    "$(find "${fx}/runsec" -mindepth 1 | wc -l)" "0"
  assert_rc "non-root XDG_RUNTIME_DIR default" 0 env -u MEANDERS_SECRETS_DIR \
    XDG_RUNTIME_DIR="${fx}/xdg" MEANDERS_DATA_ROOT="$fx" \
    MEANDERS_AGE_KEY_FILE="$ak" MEANDERS_SOPS_DIR="${fx}/secrets" \
    MEANDERS_DOCKER_BIN="${mb}/docker" MEANDERS_FINDMNT_BIN="${mb}/findmnt" \
    MOCK_FSTYPE=tmpfs MOCK_LOG="$log" bash "$CTL" compose up -d
  assert_ok "non-root default uses XDG_RUNTIME_DIR" \
    test -f "${fx}/xdg/meanders-secrets/app.env"
}

test_compose_failures() {
  local fx="${WORK}/sops-fx" mb="${WORK}/mocks" log="${WORK}/d3.log"
  local ak="${fx}/secrets/age.key"
  local eb=(env MEANDERS_DATA_ROOT="$fx" MEANDERS_SECRETS_DIR="${fx}/runsec"
    MEANDERS_AGE_KEY_FILE="$ak" MEANDERS_SOPS_DIR="${fx}/secrets"
    MEANDERS_DOCKER_BIN="${mb}/docker" MEANDERS_FINDMNT_BIN="${mb}/findmnt"
    MOCK_FSTYPE=tmpfs MOCK_LOG="$log")
  assert_rc "cold compose up fail wipes" 1 "${eb[@]}" \
    MOCK_DOCKER_RC=1 bash "$CTL" compose up -d
  assert_eq "wiped when 0 containers running" \
    "$(find "${fx}/runsec" -mindepth 1 | wc -l)" "0"
  assert_rc "running stack preserves secrets on fail" 1 "${eb[@]}" \
    MOCK_DOCKER_RC=1 MOCK_RUNNING_PROJ=1 bash "$CTL" compose up -d
  assert_ok "live secrets kept while stack running" \
    test -f "${fx}/runsec/app.env"
  printf 'CORRUPT_CIPHER\n' > "${fx}/secrets/zbad.sops.env"
  assert_rc "corrupt sops fails without wiping live" 1 "${eb[@]}" \
    bash "$CTL" compose up -d
  assert_ok "atomic staging preserved live app.env" \
    test -f "${fx}/runsec/app.env"
  rm -f "${fx}/secrets/zbad.sops.env"
  ln -s "${fx}/secrets/app.sops.env" "${fx}/secrets/zlink.sops.env"
  assert_rc "symlink secret file fails" 1 "${eb[@]}" bash "$CTL" compose up -d
  rm -f "${fx}/secrets/zlink.sops.env"
  assert_rc "ALLOW_NON_TMPFS=1 override works" 0 "${eb[@]}" \
    MOCK_FSTYPE=ext4 MEANDERS_ALLOW_NON_TMPFS_FOR_TEST=1 \
    bash "$CTL" compose up -d
}

test_ca_args() {
  local td="${WORK}/tls-dry" out want="export NODE_EXTRA_CA_CERTS="
  want="${want}\"${td}/ca.crt\""
  assert_rc "ca no sub exits 2" 2 bash "$CTL" ca
  assert_rc "ca bad sub exits 2" 2 bash "$CTL" ca revoke
  assert_rc "ca bad days 0 exits 2" 2 bash "$CTL" ca renew --days 0
  assert_rc "ca bad days 91 exits 2" 2 bash "$CTL" ca renew --days 91
  assert_rc "ca bad ca-days exits 2" 2 bash "$CTL" ca renew --ca-days 10
  assert_rc "ca bad host exits 2" 2 bash "$CTL" ca renew --host "bad;host"
  assert_rc "ca unknown opt exits 2" 2 bash "$CTL" ca renew --nope
  ln -s "${WORK}" "${WORK}/tls-link"
  assert_rc "ca symlink tls-dir exits 2" 2 bash "$CTL" ca renew \
    --tls-dir "${WORK}/tls-link"
  out=$(bash "$CTL" ca renew --tls-dir "$td" --days 14 --dry-run)
  if printf '%s\n' "$out" | grep -qxF "$want" && [ ! -d "$td" ]; then
    ok "ca --dry-run prints export and writes nothing"
  else bad "ca --dry-run failed: $out"; fi
}

test_ca_renew() {
  local td="${WORK}/tls" out s1 s2 ca1 ca2 ca3 want
  want="export NODE_EXTRA_CA_CERTS=\"${td}/ca.crt\""
  out=$(bash "$CTL" ca renew --tls-dir "$td" --days 14 --host meanders.local)
  assert_eq "ca renew export line" "$out" "$want"
  assert_eq "ca.key 600" "$(stat -c '%a' "${td}/ca.key")" "600"
  assert_eq "server.key 600" "$(stat -c '%a' "${td}/server.key")" "600"
  assert_eq "ca.crt 644" "$(stat -c '%a' "${td}/ca.crt")" "644"
  assert_eq "server.crt 644" "$(stat -c '%a' "${td}/server.crt")" "644"
  assert_rc "openssl verify chain" 0 openssl verify -CAfile "${td}/ca.crt" \
    "${td}/server.crt"
  assert_rc "SAN has meanders.local" 0 grep -qF "DNS:meanders.local" \
    < <(openssl x509 -in "${td}/server.crt" -noout -ext subjectAltName)
  assert_rc "ca --verify ok" 0 bash "$CTL" ca renew --tls-dir "$td" --verify
  ca1=$(openssl x509 -in "${td}/ca.crt" -noout -serial)
  s1=$(openssl x509 -in "${td}/server.crt" -noout -serial)
  cp "${td}/server.key" "${WORK}/old-srv.key"
  bash "$CTL" ca renew --tls-dir "$td" --days 14 >/dev/null
  ca2=$(openssl x509 -in "${td}/ca.crt" -noout -serial)
  s2=$(openssl x509 -in "${td}/server.crt" -noout -serial)
  assert_eq "CA reused on leaf renewal" "$ca2" "$ca1"
  assert_ne "leaf serial rotated" "$s1" "$s2"
  cp "${td}/server.key" "${WORK}/cur-srv.key"
  cp "${WORK}/old-srv.key" "${td}/server.key"; chmod 0600 "${td}/server.key"
  assert_rc "verify rejects mismatch" 1 bash "$CTL" ca renew --tls-dir "$td" \
    --verify
  cp "${WORK}/cur-srv.key" "${td}/server.key"; chmod 0600 "${td}/server.key"
  bash "$CTL" ca renew --tls-dir "$td" --days 14 --force-ca >/dev/null
  ca3=$(openssl x509 -in "${td}/ca.crt" -noout -serial)
  assert_ne "--force-ca rotated CA" "$ca3" "$ca1"
  chmod 0644 "${td}/server.key"
  assert_rc "verify rejects 0644 key" 1 bash "$CTL" ca renew --tls-dir "$td" \
    --verify
  chmod 0600 "${td}/server.key"; chmod 0600 "${td}/ca.crt"
  assert_rc "verify rejects 0600 ca.crt" 1 bash "$CTL" ca renew \
    --tls-dir "$td" --verify
  chmod 0644 "${td}/ca.crt"; echo "bad" > "${td}/node-extra-ca.env"
  assert_rc "verify rejects bad env" 1 bash "$CTL" ca renew --tls-dir "$td" \
    --verify
}

test_freeze_forum() {
  local fx="${WORK}/frz" mb="${WORK}/mocks" log="${WORK}/f.log" out
  mkdir -p "${fx}/cfg" "${fx}/state" "${fx}/noaccess"
  printf 'forum.example.invalid:443\n' > "${fx}/cfg/forum.conf"
  local ef=(env MEANDERS_DATA_ROOT="$fx" MEANDERS_STATE_DIR="${fx}/state"
    MEANDERS_FORUM_ALLOW="${fx}/cfg/forum.conf"
    MEANDERS_DOCKER_BIN="${mb}/docker" MEANDERS_SYSTEMCTL_BIN="${mb}/systemctl"
    MEANDERS_SUDO_BIN=/bin/false MOCK_LOG="$log")
  : > "$log"
  assert_rc "conflicting freeze flags" 2 "${ef[@]}" \
    bash "$CTL" freeze-forum --unfreeze --status
  assert_rc "bad freeze reason" 2 "${ef[@]}" \
    bash "$CTL" freeze-forum --reason $'bad\nline'
  assert_rc "unknown freeze opt" 2 "${ef[@]}" bash "$CTL" freeze-forum --nope
  chmod 0000 "${fx}/noaccess"
  assert_rc "unreadable allowlist fails status" 1 "${ef[@]}" \
    MEANDERS_FORUM_ALLOW="${fx}/noaccess/forum.conf" \
    bash "$CTL" freeze-forum --status
  assert_rc "unreadable allowlist fails freeze" 1 "${ef[@]}" \
    MEANDERS_FORUM_ALLOW="${fx}/noaccess/forum.conf" bash "$CTL" freeze-forum
  chmod 0755 "${fx}/noaccess"
  assert_rc "proxy reload failure skips flag" 1 "${ef[@]}" \
    MOCK_SVC_RC=1 bash "$CTL" freeze-forum
  assert_ok "flag not written on fail" test ! -e "${fx}/state/forum-frozen.flag"
  [ ! -f "${fx}/state/egress-forum-allowlist.frozen.bak" ] \
    || mv "${fx}/state/egress-forum-allowlist.frozen.bak" "${fx}/cfg/forum.conf"
  out=$("${ef[@]}" bash "$CTL" freeze-forum --status)
  assert_rc "initial status ACTIVE" 0 grep -qF "status=ACTIVE" <<< "$out"
  assert_rc "freeze-forum executes" 0 "${ef[@]}" \
    bash "$CTL" freeze-forum --reason "emergency-test"
  if [ -f "${fx}/state/forum-frozen.flag" ] && [ ! -e "${fx}/cfg/forum.conf" ] \
    && grep -qF "reason=emergency-test" "${fx}/state/forum-frozen.flag" \
    && grep -qF "stop --time 15 cid_worker_1 cid_crawl_1" "$log"; then
    ok "freeze enforced allowlist, proxy, workers, and flag"
  else bad "freeze state wrong: $(cat "$log")"; fi
  assert_rc "unfreeze executes" 0 "${ef[@]}" bash "$CTL" freeze-forum --unfreeze
  if [ ! -e "${fx}/state/forum-frozen.flag" ] && [ -f "${fx}/cfg/forum.conf" ]
  then ok "unfreeze restored allowlist and cleared flag"
  else bad "unfreeze state wrong"; fi
}

test_gc() {
  local fx="${WORK}/gc" mb="${WORK}/mocks" log="${WORK}/g.log" out
  local dc="${fx}/meanders/cache/dagger" tc="label=org.testcontainers=true"
  mkdir -p "${dc}/olddir" "${dc}/emptyold"
  touch -d '10 days ago' "${dc}/olddir/old.blob"
  touch "${dc}/olddir/new.blob"
  touch -d '10 days ago' "${dc}/olddir" "${dc}/emptyold"
  local eg=(env MEANDERS_DATA_ROOT="$fx" MEANDERS_DAGGER_CACHE_DIR="$dc"
    MEANDERS_DOCKER_BIN="${mb}/docker" MOCK_LOG="$log")
  : > "$log"
  assert_rc "gc bad --until exits 2" 2 "${eg[@]}" bash "$CTL" gc --until 7d
  assert_rc "gc bad --keep exits 2" 2 "${eg[@]}" \
    bash "$CTL" gc --keep-storage 2TB
  assert_rc "gc bad --days exits 2" 2 "${eg[@]}" bash "$CTL" gc --dagger-days 0
  assert_rc "gc unknown opt exits 2" 2 "${eg[@]}" bash "$CTL" gc --nope
  assert_rc "gc rejects DATA_ROOT" 2 "${eg[@]}" \
    MEANDERS_DAGGER_CACHE_DIR="$fx" bash "$CTL" gc --dry-run
  assert_rc "gc rejects secrets dir" 2 "${eg[@]}" \
    MEANDERS_DAGGER_CACHE_DIR="${fx}/meanders/secrets" bash "$CTL" gc --dry-run
  out=$("${eg[@]}" bash "$CTL" gc --dry-run)
  if printf '%s\n' "$out" | grep -qF "image prune -a --filter ${tc}" \
    && [ ! -s "$log" ] && [ -f "${dc}/olddir/old.blob" ]; then
    ok "gc --dry-run made zero mutations"
  else bad "gc --dry-run wrong: $out"; fi
  assert_rc "gc handles nested dagger cache" 0 "${eg[@]}" bash "$CTL" gc
  if [ ! -e "${dc}/olddir/old.blob" ] && [ -f "${dc}/olddir/new.blob" ] \
    && [ ! -e "${dc}/emptyold" ]; then
    ok "gc pruned old files & empty dirs without failing on mixed dir"
  else bad "gc nested dagger prune wrong"; fi
  if grep -qF "builder prune --force --filter until=168h --keep-storage 2GB" \
      "$log" \
    && grep -qF "image prune -a --force --filter ${tc} --filter until=168h" \
      "$log" \
    && grep -qF "image prune --force --filter until=168h" "$log" \
    && grep -qF "container prune --force --filter ${tc} --filter until=168h" \
      "$log" \
    && grep -qF "volume prune --force --filter ${tc}" "$log"; then
    ok "gc ran ADR-0011 label-scoped image/container/volume prune"
  else bad "gc docker log wrong: $(cat "$log")"; fi
}

mk_mocks
setup_sops_fixture
test_cli_and_paths
test_compose_guards
test_compose_up_down
test_compose_failures
test_ca_args
test_ca_renew
test_freeze_forum
test_gc
printf 'test-meanders-ctl: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
