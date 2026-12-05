#!/usr/bin/env bash
# Unit & edge-case tests for tools/host/setup-tier1-tools.sh.
# REQ: REQ-13-013
# REQ: REQ-15-074
# REQ: REQ-15-112
set -euo pipefail
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
SUT="${HERE}/../setup-tier1-tools.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-t1.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); }
bad() { printf 'FAIL: %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
assert_ok() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then ok; else bad "$name (expected 0)"; fi
}
assert_fail() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then bad "$name (expected non-zero)"; else ok; fi
}

ARC="${WORK}/archives"
mkdir -p "$ARC"
mk_stub() {
  mkdir -p "$(dirname "$1")"
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$1"
  chmod 0755 "$1"
}

build_fixtures() {
  local s="${WORK}/build"
  mkdir -p "$s/v" "$s/gs/Google" "$s/l" "$s/g" "$s/m"
  mk_stub "$s/v/vale" 'printf "vale version 3.29.0\n"'
  tar -czf "${ARC}/vale_3.29.0_Linux_64-bit.tar.gz" -C "$s/v" vale
  printf 'extends: existence\n' > "$s/gs/Google/Test.yml"
  (cd "$s/gs" && zip -qr "${ARC}/Google-0.7.2.zip" Google)
  mk_stub "$s/l/lychee" 'printf "lychee 0.24.2\n"'
  tar -czf "${ARC}/lychee-0.24.2-lychee-x86_64-unknown-linux-gnu.tar.gz" \
    -C "$s/l" lychee
  mk_stub "$s/g/gitleaks" 'printf "8.30.1\n"'
  tar -czf "${ARC}/gitleaks_8.30.1_linux_x64.tar.gz" -C "$s/g" gitleaks
  mk_stub "$s/m/markdownlint-cli2" \
    'printf "markdownlint-cli2 v0.24.2 (markdownlint v0.42.2)\n"'
  tar -czf "${ARC}/markdownlint-cli2-0.24.2.tar.gz" -C "$s/m" markdownlint-cli2
  (cd "$ARC" && sha256sum \
    vale_3.29.0_Linux_64-bit.tar.gz Google-0.7.2.zip \
    lychee-0.24.2-lychee-x86_64-unknown-linux-gnu.tar.gz \
    gitleaks_8.30.1_linux_x64.tar.gz \
    markdownlint-cli2-0.24.2.tar.gz > SHA256SUMS)
}
build_fixtures

DATA="${WORK}/data"
BASHRC="${WORK}/bashrc"
PROFD="${WORK}/profile.d/meanders-tier1-tools.sh"
mkdir -p "${WORK}/profile.d"
: > "$BASHRC" && chmod 0644 "$BASHRC"

run_sut() {
  env -i PATH="$PATH" HOME="$WORK" \
    MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
    MEANDERS_ARCHIVE_DIR="$ARC" MEANDERS_BASHRC="$BASHRC" \
    MEANDERS_PROFILE_D="$PROFD" bash "$SUT" "$@"
}

# 1. Provision, canonical files, Google style, symlinks, self-contained profile
assert_ok "provision with fixtures" run_sut --provision
assert_ok "tier1-env.sh created" test -r "${DATA}/tools/tier1-env.sh"
assert_ok "vale.ini created" test -r "${DATA}/tools/tier1/vale/vale.ini"
assert_ok "mdl config created" \
  test -r "${DATA}/tools/tier1/markdownlint/config.json"
assert_ok "profile.d is self-contained" \
  grep -q '^export MEANDERS_TIER1_BIN=' "$PROFD"
assert_fail "profile.d never sources user tier1-env.sh" \
  grep -q '\. ".*/tier1-env\.sh"' "$PROFD"
assert_ok "bashrc block added" grep -q '>>> meanders-tier1-tools >>>' "$BASHRC"
assert_ok "bashrc kept 0644 mode" \
  test "$(stat -c '%a' "$BASHRC")" = "644"

# 2. Idempotent re-provision & empty MEANDERS_BASHRC
assert_ok "idempotent re-provision" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_ARCHIVE_DIR="${WORK}/empty-arc" MEANDERS_BASHRC="$BASHRC" \
  MEANDERS_PROFILE_D="$PROFD" bash "$SUT" --provision
bc=$(grep -c '>>> meanders-tier1-tools >>>' "$BASHRC")
if [ "$bc" -eq 1 ]; then ok; else bad "bashrc block duplicated ($bc)"; fi

rm -f "${WORK}/.bashrc"
assert_ok "empty MEANDERS_BASHRC skips HOME/.bashrc" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_ARCHIVE_DIR="$ARC" MEANDERS_BASHRC="" MEANDERS_PROFILE_D="" \
  bash "$SUT" --provision
assert_fail "HOME/.bashrc untouched when empty" test -e "${WORK}/.bashrc"

# 3. Sourcing tier1-env.sh twice does not duplicate PATH
dup_chk=$(bash -c "
  set -e; . '${DATA}/tools/tier1-env.sh'; p1=\$PATH
  . '${DATA}/tools/tier1-env.sh'; [ \"\$p1\" = \"\$PATH\" ]
" 2>&1 && echo OK || echo NO)
if [ "$dup_chk" = "OK" ]; then ok; else bad "tier1-env.sh duplicated PATH"; fi

# 4. --verify, --print-env, --help, unknown flag
assert_ok "verify passes" run_sut --verify
assert_ok "print-env prints VALE_STYLES_PATH" \
  bash -c "MEANDERS_DATA_ROOT='$DATA' bash '$SUT' --print-env \
    | grep -q VALE_STYLES_PATH"
assert_ok "help exits 0" run_sut --help
assert_fail "unknown flag fails" run_sut --unknown-flag

# 5. Checksum tampering & missing SHA256SUMS fail closed
BAD_ARC="${WORK}/bad-arc"; cp -R "$ARC" "$BAD_ARC"
mkdir -p "${WORK}/tamp-g"
mk_stub "${WORK}/tamp-g/gitleaks" 'printf "8.30.1\n"; : tampered'
tar -czf "${BAD_ARC}/gitleaks_8.30.1_linux_x64.tar.gz" -C "${WORK}/tamp-g" \
  gitleaks
BAD_DATA="${WORK}/bad-data"
assert_fail "corrupt sha256 fails" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$BAD_DATA" \
  MEANDERS_ARCHIVE_DIR="$BAD_ARC" MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC="" \
  bash "$SUT" --provision
assert_fail "no partial gitleaks binary left" \
  test -e "${BAD_DATA}/tools/tier1/gitleaks/gitleaks"
rm -f "${BAD_ARC}/SHA256SUMS"
assert_fail "missing SHA256SUMS fails" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$BAD_DATA" \
  MEANDERS_ARCHIVE_DIR="$BAD_ARC" MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC="" \
  bash "$SUT" --provision

# 6. OS-drive rejection, symlink escape, injection, & canonical tamper
os_bad="/tm""p/meanders-os-bad"
assert_fail "reject DATA_ROOT on OS drive" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$os_bad" \
  bash "$SUT" --print-env
# shellcheck disable=SC2016
assert_fail "reject shell metachar in DATA_ROOT" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" \
  MEANDERS_DATA_ROOT='/srv/data/meanders/$(id)' bash "$SUT" --print-env
assert_fail "reject TMPDIR on OS drive" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  TMPDIR="$os_bad" bash "$SUT" --verify
assert_fail "reject npm_config_cache on OS drive" env -i PATH="$PATH" \
  HOME="$WORK" MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  npm_config_cache="$os_bad" bash "$SUT" --verify
ln -s "$os_bad" "${WORK}/sym-escape"
assert_fail "reject symlink escape" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="${WORK}/sym-escape" \
  bash "$SUT" --print-env

for cf in "${DATA}/tools/tier1-env.sh" "${DATA}/tools/tier1/vale/vale.ini" \
  "${DATA}/tools/tier1/markdownlint/config.json"; do
  cp "$cf" "${WORK}/cf.bak"
  printf '# tamper\n' >> "$cf"
  assert_fail "reject tampered $(basename "$cf")" run_sut --verify
  mv "${WORK}/cf.bak" "$cf"
  chmod 0666 "$cf"
  assert_fail "reject world-writable $(basename "$cf")" run_sut --verify
  chmod 0644 "$cf"
done

# 7. Version & style verification failures
cp "${DATA}/tools/tier1/vale/vale" "${WORK}/v.bak"
mk_stub "${DATA}/tools/tier1/vale/vale" 'printf "vale version 2.0.0\n"'
assert_fail "reject wrong vale version" run_sut --verify
mv "${WORK}/v.bak" "${DATA}/tools/tier1/vale/vale"

mv "${DATA}/tools/tier1/vale/styles/Google" "${WORK}/gstyle.bak"
assert_fail "reject missing Google style" run_sut --verify
mkdir -p "${DATA}/tools/tier1/vale/styles/Google"
assert_fail "reject empty Google style dir" run_sut --verify
rmdir "${DATA}/tools/tier1/vale/styles/Google"
mv "${WORK}/gstyle.bak" "${DATA}/tools/tier1/vale/styles/Google"

cp "${DATA}/tools/tier1/lychee/lychee" "${WORK}/l.bak"
mk_stub "${DATA}/tools/tier1/lychee/lychee" 'printf "lychee 0.24.20\n"'
assert_fail "reject prefix-matching lychee 0.24.20" run_sut --verify
mv "${WORK}/l.bak" "${DATA}/tools/tier1/lychee/lychee"

ln -sfn "$os_bad" "${DATA}/tools/bin/lychee"
assert_fail "reject tool symlink escaping /srv/data" run_sut --verify
ln -sfn "${DATA}/tools/tier1/lychee/lychee" "${DATA}/tools/bin/lychee"

cp "${DATA}/tools/tier1/gitleaks/gitleaks" "${WORK}/g.bak"
mk_stub "${DATA}/tools/tier1/gitleaks/gitleaks" 'printf "7.0.0\n"'
assert_fail "reject wrong gitleaks version" run_sut --verify
mv "${WORK}/g.bak" "${DATA}/tools/tier1/gitleaks/gitleaks"

mdl_bin="${DATA}/tools/tier1/markdownlint/node_modules/.bin/markdownlint-cli2"
cp "$mdl_bin" "${WORK}/m.bak"
mk_stub "$mdl_bin" 'printf "markdownlint-cli2 v0.10.0\n"'
assert_fail "reject wrong markdownlint version" run_sut --verify
mv "${WORK}/m.bak" "$mdl_bin"

# 8. SKIP_PROFILE_D=1 leaves profile.d untouched
PROFD2="${WORK}/profile.d/no-write.sh"
assert_ok "skip profile.d flag" env -i PATH="$PATH" HOME="$WORK" \
  MEANDERS_ALLOWED_PREFIX="/srv/data" MEANDERS_DATA_ROOT="$DATA" \
  MEANDERS_ARCHIVE_DIR="$ARC" MEANDERS_BASHRC="$BASHRC" \
  MEANDERS_PROFILE_D="$PROFD2" MEANDERS_SKIP_PROFILE_D=1 bash "$SUT" --provision
assert_fail "profile.d not written when skipped" test -e "$PROFD2"

printf 'test-tier1-tools: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
