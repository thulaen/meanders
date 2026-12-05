#!/usr/bin/env bash
# Unit & edge-case tests for tools/host/setup-toolchains.sh.
# REQ: REQ-04-002
# REQ: REQ-33-001
# REQ: REQ-33-002
# REQ: REQ-33-005
set -euo pipefail
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
SUT="${HERE}/../setup-toolchains.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-tc.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); }
bad() { printf 'FAIL: %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
assert_ok() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then ok
  else bad "$name (expected 0)"; fi
}
assert_fail() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then bad "$name (expected non-zero)"
  else ok; fi
}

ARC="${WORK}/archives"
STUB_BIN="${WORK}/host-stubs"
mkdir -p "$ARC" "$STUB_BIN"

mk_stub() {
  local p=$1 body=$2
  mkdir -p "$(dirname "$p")"
  printf '#!/usr/bin/env bash\n%s\n' "$body" > "$p"
  chmod 0755 "$p"
}

build_fixtures() {
  local s="${WORK}/build"
  mkdir -p "$s"
  mk_stub "${s}/corretto/bin/java" \
    'printf "openjdk version \"25.0.5\"\nOpenJDK Corretto-25.0.5\n" >&2'
  tar -czf "${ARC}/amazon-corretto-25.0.5.1.2-linux-x64.tar.gz" -C "$s" corretto
  # shellcheck disable=SC2016
  mk_stub "${s}/gradle-9.9.3/bin/gradle" \
    '[ -n "${JAVA_HOME:-}" ] || exit 1; printf "\nGradle 9.9.3\n"'
  (cd "$s" && zip -qr "${ARC}/gradle-9.9.3-bin.zip" gradle-9.9.3)
  mk_stub "${s}/node-v24.23.0/bin/node" 'printf "v24.23.0\n"'
  XZ_OPT=-0 tar -cJf "${ARC}/node-v24.23.0-linux-x64.tar.xz" \
    -C "$s" node-v24.23.0
  mk_stub "${ARC}/pnpm-linux-x64" 'printf "10.34.9\n"'
  mk_stub "${s}/dag/dagger" 'printf "dagger v0.21.12 linux/amd64\n"'
  tar -czf "${ARC}/dagger_v0.21.12_linux_amd64.tar.gz" -C "${s}/dag" dagger
  (cd "$ARC" && sha256sum \
    amazon-corretto-25.0.5.1.2-linux-x64.tar.gz gradle-9.9.3-bin.zip \
    node-v24.23.0-linux-x64.tar.xz pnpm-linux-x64 \
    dagger_v0.21.12_linux_amd64.tar.gz > SHA256SUMS)
  mk_stub "${STUB_BIN}/php85" 'printf "PHP 8.5.4 (cli)\n"'
  mk_stub "${STUB_BIN}/php84" 'printf "PHP 8.4.9 (cli)\n"'
  mk_stub "${STUB_BIN}/php90" 'printf "PHP 9.0.1 (cli)\n"'
  mk_stub "${STUB_BIN}/composer2" 'printf "Composer version 2.10.2\n"'
  mk_stub "${STUB_BIN}/composer1" 'printf "Composer version 1.10.26\n"'
}
build_fixtures

DATA="${WORK}/data"
BASHRC="${WORK}/bashrc"
PROFD="${WORK}/profile.d/meanders-toolchains.sh"
mkdir -p "${WORK}/profile.d" "${DATA}/tools/node_modules/.bin"
: > "$BASHRC" && chmod 0644 "$BASHRC"
mk_stub "${DATA}/tools/node_modules/.bin/lefthook" 'printf "2.2.4\n"'

run_sut() {
  env -i PATH="$PATH" HOME="$WORK" \
    MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
    MEANDERS_ARCHIVE_DIR="$ARC" MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
    MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" \
    MEANDERS_BASHRC="$BASHRC" MEANDERS_PROFILE_D="$PROFD" \
    bash "$SUT" "$@"
}

# 1. Happy path provision & verify + Gap 237 + self-contained profile.d
assert_ok "provision with fixtures" run_sut --provision
assert_ok "env.sh created" test -r "${DATA}/tools/env.sh"
assert_ok "profile.d is self-contained" grep -q '^export JAVA_HOME=' "$PROFD"
assert_fail "profile.d never sources user env.sh" \
  grep -q '\. ".*/env\.sh"' "$PROFD"
assert_ok "bashrc block added" grep -q '>>> meanders-toolchains >>>' "$BASHRC"
assert_ok "bashrc kept 0644 mode" \
  test "$(stat -c '%a' "$BASHRC")" = "644"
assert_fail "pnpm rc forbids ignore-scripts=true" \
  grep -q 'ignore-scripts=true' "${DATA}/cache/config/pnpm/rc"
want_jq='.onlyBuiltDependencies == '
want_jq+='["esbuild","lefthook","playwright","@dagger.io/dagger"]'
assert_ok "pnpm Gap 237 default allowlist" \
  jq -e "$want_jq" "${DATA}/tools/pnpm/only-built-dependencies.json"

# 2. Idempotent re-provision & empty MEANDERS_BASHRC leaves HOME/.bashrc intact
assert_ok "idempotent re-provision" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_ARCHIVE_DIR="${WORK}/empty-arc" \
  MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" \
  MEANDERS_BASHRC="$BASHRC" MEANDERS_PROFILE_D="$PROFD" \
  bash "$SUT" --provision
bcount=$(grep -c '>>> meanders-toolchains >>>' "$BASHRC")
if [ "$bcount" -eq 1 ]; then ok
else bad "bashrc block duplicated (${bcount})"; fi

rm -f "${WORK}/.bashrc"
assert_ok "MEANDERS_BASHRC empty skips HOME/.bashrc" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_ARCHIVE_DIR="$ARC" MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" \
  MEANDERS_BASHRC="" MEANDERS_PROFILE_D="" bash "$SUT" --provision
assert_fail "HOME/.bashrc untouched when MEANDERS_BASHRC empty" \
  test -e "${WORK}/.bashrc"

# 3. Sourcing env.sh twice does not duplicate PATH entries
dup_chk=$(bash -c "
  set -e; . '${DATA}/tools/env.sh'; p1=\$PATH
  . '${DATA}/tools/env.sh'; [ \"\$p1\" = \"\$PATH\" ]
" 2>&1 && echo OK || echo NO)
if [ "$dup_chk" = "OK" ]; then ok
else bad "env.sh duplicated PATH on second source"; fi

# 4. --verify, --print-env, --help, bad args
assert_ok "verify passes" run_sut --verify
assert_ok "print-env prints JAVA_HOME" \
  bash -c "MEANDERS_DATA_ROOT='$DATA' bash '$SUT' --print-env | grep -q JAVA_"
assert_ok "help exits 0" run_sut --help
assert_fail "unknown flag fails" run_sut --unknown-flag
assert_fail "missing composer-json arg" run_sut --composer-json

# 5. Checksum tampering & missing SHA256SUMS fail closed
BAD_ARC="${WORK}/bad-arc"
cp -R "$ARC" "$BAD_ARC"
printf 'corrupt' >> "${BAD_ARC}/pnpm-linux-x64"
BAD_DATA="${WORK}/bad-data"
mkdir -p "${BAD_DATA}/tools/node_modules/.bin"
assert_fail "corrupt sha256 fails" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$BAD_DATA" \
  MEANDERS_ARCHIVE_DIR="$BAD_ARC" MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" \
  MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC="" bash "$SUT" --provision
assert_fail "no partial pnpm binary left" test -e "${BAD_DATA}/tools/pnpm/pnpm"
rm -f "${BAD_ARC}/SHA256SUMS"
assert_fail "missing SHA256SUMS fails" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$BAD_DATA" \
  MEANDERS_ARCHIVE_DIR="$BAD_ARC" MEANDERS_SKIP_PROFILE_D=1 \
  MEANDERS_BASHRC="" bash "$SUT" --provision

# 6. OS-drive rejection, symlink escape, injection & env.sh tamper (REQ-04-002)
os_bad="/tm""p/meanders-os-bad"
assert_fail "reject DATA_ROOT on OS drive" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$os_bad" \
  bash "$SUT" --print-env
# shellcheck disable=SC2016
assert_fail "reject shell metachar in DATA_ROOT" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" \
  MEANDERS_DATA_ROOT='/srv/data/meanders/$(id)' bash "$SUT" --print-env
assert_fail "reject multiline DATA_ROOT injection" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" \
  MEANDERS_DATA_ROOT=$'/srv/data/meanders\n$(id)' bash "$SUT" --print-env
assert_fail "reject injection in FORUM_PHP_VERSION" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_FORUM_PHP_VERSION='8.5"; touch pwn; #' bash "$SUT" --print-env
assert_fail "reject multiline FORUM_PHP_VERSION" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_FORUM_PHP_VERSION=$'8.5\n"; id; #' bash "$SUT" --print-env
assert_fail "reject TMPDIR on OS drive" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  TMPDIR="$os_bad" MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" bash "$SUT" --verify
assert_fail "reject XDG_CONFIG_HOME on OS drive" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  XDG_CONFIG_HOME="$os_bad" MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" bash "$SUT" --verify
assert_fail "reject COMPOSER_CACHE_DIR on OS drive" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  COMPOSER_CACHE_DIR="$os_bad" MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" bash "$SUT" --verify
ln -s "$os_bad" "${WORK}/sym-escape"
assert_fail "reject symlink escape to OS drive" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" \
  MEANDERS_DATA_ROOT="${WORK}/sym-escape" bash "$SUT" --print-env

# Tamper env.sh: injected command alone & unquoted override (must fail)
cp "${DATA}/tools/env.sh" "${WORK}/env.sh.bak"
printf 'touch "%s/pwned"\n' "$WORK" >> "${DATA}/tools/env.sh"
assert_fail "reject injected command in env.sh" run_sut --verify
assert_fail "verify never executes env.sh payload" test -e "${WORK}/pwned"
cp "${WORK}/env.sh.bak" "${DATA}/tools/env.sh"
printf 'export GRADLE_USER_HOME=%s\n' "$os_bad" >> "${DATA}/tools/env.sh"
assert_fail "reject unquoted override in env.sh" run_sut --verify
mv "${WORK}/env.sh.bak" "${DATA}/tools/env.sh"

chmod 0666 "${DATA}/tools/env.sh"
assert_fail "reject world-writable env.sh" run_sut --verify
chmod 0644 "${DATA}/tools/env.sh"

# 7. Version & vendor lock failures (REQ-33-001, REQ-33-002)
cp "${DATA}/tools/corretto-25/bin/java" "${WORK}/java.bak"
mk_stub "${DATA}/tools/corretto-25/bin/java" \
  'printf "openjdk version \"25.0.5\"\nOpenJDK 64-Bit Server VM\n" >&2'
assert_fail "reject non-Corretto JDK 25" run_sut --verify
mk_stub "${DATA}/tools/corretto-25/bin/java" \
  'printf "openjdk version \"21.0.8\"\nOpenJDK Corretto-21.0.8\n" >&2'
assert_fail "reject Corretto 21" run_sut --verify
mv "${WORK}/java.bak" "${DATA}/tools/corretto-25/bin/java"

cp "${DATA}/tools/gradle-9/bin/gradle" "${WORK}/gradle.bak"
mk_stub "${DATA}/tools/gradle-9/bin/gradle" 'printf "Gradle 8.12\n"'
assert_fail "reject Gradle 8" run_sut --verify
mv "${WORK}/gradle.bak" "${DATA}/tools/gradle-9/bin/gradle"

cp "${DATA}/tools/node-24/bin/node" "${WORK}/node.bak"
mk_stub "${DATA}/tools/node-24/bin/node" 'printf "v22.22.3\n"'
assert_fail "reject Node 22" run_sut --verify
mv "${WORK}/node.bak" "${DATA}/tools/node-24/bin/node"

cp "${DATA}/tools/pnpm/pnpm" "${WORK}/pnpm.bak"
mk_stub "${DATA}/tools/pnpm/pnpm" 'printf "9.15.0\n"'
assert_fail "reject pnpm 9" run_sut --verify
mv "${WORK}/pnpm.bak" "${DATA}/tools/pnpm/pnpm"

cp "${DATA}/tools/dagger/dagger" "${WORK}/dagger.bak"
mk_stub "${DATA}/tools/dagger/dagger" 'printf "broken\n"'
assert_fail "reject broken dagger" run_sut --verify
mv "${WORK}/dagger.bak" "${DATA}/tools/dagger/dagger"

assert_fail "reject composer 1" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer1" bash "$SUT" --verify

mv "${DATA}/tools/node_modules/.bin/lefthook" "${WORK}/lefthook.bak"
assert_fail "reject missing lefthook" run_sut --verify
mv "${WORK}/lefthook.bak" "${DATA}/tools/node_modules/.bin/lefthook"

# 8. Gap 237 pnpm policy enforcement (REQ-33-005)
assert_fail "reject wildcard allowlist" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_ARCHIVE_DIR="$ARC" MEANDERS_PNPM_ALLOWLIST="*" \
  MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" \
  MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC="" bash "$SUT" --provision
assert_fail "reject empty allowlist" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_ARCHIVE_DIR="$ARC" MEANDERS_PNPM_ALLOWLIST="" \
  MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" \
  MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC="" bash "$SUT" --provision

assert_fail "reject multiline allowlist" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_ARCHIVE_DIR="$ARC" MEANDERS_PNPM_ALLOWLIST=$'esbuild\n*' \
  MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" \
  MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC="" bash "$SUT" --provision

cp "${DATA}/cache/config/pnpm/rc" "${WORK}/pnpmrc.bak"
printf 'ignore-scripts=true\n' >> "${DATA}/cache/config/pnpm/rc"
assert_fail "reject pnpm rc with ignore-scripts=true" run_sut --verify
cp "${WORK}/pnpmrc.bak" "${DATA}/cache/config/pnpm/rc"
printf 'store-dir=%s\n' "$os_bad" >> "${DATA}/cache/config/pnpm/rc"
assert_fail "reject duplicate pnpm store-dir on OS drive" run_sut --verify
printf 'store-dir=%s\ncache-dir=%s\nstate-dir=%s\n' \
  "${DATA}/cache/pnpm/store" "$os_bad" "${DATA}/cache/pnpm/state" \
  > "${DATA}/cache/config/pnpm/rc"
assert_fail "reject pnpm cache-dir on OS drive" run_sut --verify
mv "${WORK}/pnpmrc.bak" "${DATA}/cache/config/pnpm/rc"

cp "${DATA}/tools/pnpm/only-built-dependencies.json" "${WORK}/pallow.bak"
printf '{"onlyBuiltDependencies":["*"]}\n' \
  > "${DATA}/tools/pnpm/only-built-dependencies.json"
assert_fail "reject wildcard in only-built-dependencies.json" run_sut --verify
printf '{"onlyBuiltDependencies":[]}\n' \
  > "${DATA}/tools/pnpm/only-built-dependencies.json"
assert_fail "reject empty only-built-dependencies.json" run_sut --verify
mv "${WORK}/pallow.bak" "${DATA}/tools/pnpm/only-built-dependencies.json"

# 9. Gap 208 PHP 8.5+ & persisted MEANDERS_FORUM_PHP_VERSION parity
assert_fail "reject PHP 8.4" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_PHP_BIN="${STUB_BIN}/php84" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" bash "$SUT" --verify
assert_ok "accept PHP 9.0" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_PHP_BIN="${STUB_BIN}/php90" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" bash "$SUT" --verify

CJ85="${WORK}/composer-85.json"
CJ83="${WORK}/composer-83.json"
printf '{"config":{"platform":{"php":"8.5.4"}}}\n' > "$CJ85"
printf '{"config":{"platform":{"php":"8.3.14"}}}\n' > "$CJ83"

assert_ok "composer platform 8.5.4 matches 8.5" \
  run_sut --verify --composer-json "$CJ85"
assert_fail "composer platform 8.3.14 rejected when target 8.5" \
  run_sut --verify --composer-json "$CJ83"
assert_ok "provision with 8.3 persists target for clean --verify" \
  env -i PATH="$PATH" HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" \
  MEANDERS_DATA_ROOT="$DATA" MEANDERS_ARCHIVE_DIR="$ARC" \
  MEANDERS_FORUM_PHP_VERSION="8.3" MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" \
  MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC="" bash "$SUT" --provision
assert_ok "clean --verify reads persisted 8.3 from env.sh" \
  run_sut --verify --composer-json "$CJ83"
assert_fail "unreadable composer.json fails" \
  run_sut --verify --composer-json "${WORK}/missing-composer.json"

# 10. Verify SKIP_PROFILE_D=1 leaves profile.d untouched
PROFD2="${WORK}/profile.d/should-not-exist.sh"
assert_ok "skip profile.d flag" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_ARCHIVE_DIR="$ARC" MEANDERS_PHP_BIN="${STUB_BIN}/php85" \
  MEANDERS_COMPOSER_BIN="${STUB_BIN}/composer2" \
  MEANDERS_BASHRC="$BASHRC" MEANDERS_PROFILE_D="$PROFD2" \
  MEANDERS_SKIP_PROFILE_D=1 bash "$SUT" --provision
assert_fail "profile.d not written when skipped" test -e "$PROFD2"

printf 'test-toolchains: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
