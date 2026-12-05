#!/usr/bin/env bash
# Idempotent Dell host toolchain provisioning & verification on /srv/data.
# REQ: REQ-04-002
# REQ: REQ-33-001
# REQ: REQ-33-002
# REQ: REQ-33-005
set -euo pipefail
export LC_ALL=C.UTF-8

# Locked upstream versions and official SHA-256 digests (ADR-0022/0035/0081).
GH="https://github.com"
CORRETTO_VER="25.0.5.1.2"
CORRETTO_URL="https://corretto.aws/downloads/resources/${CORRETTO_VER}"
CORRETTO_URL="${CORRETTO_URL}/amazon-corretto-${CORRETTO_VER}-linux-x64.tar.gz"
CORRETTO_SHA="8d2be3f035dbdb7f7475e2f7009b7dc20683bfc351ad41064218c8de596c9644"
GRADLE_VER="9.9.3"
GRADLE_URL="https://services.gradle.org/distributions"
GRADLE_URL="${GRADLE_URL}/gradle-${GRADLE_VER}-bin.zip"
GRADLE_SHA="4f2135b741f272acc88c168a52202a0a63fceee0cd61ee753da79694cd2b1e4b"
NODE_VER="24.23.0"
NODE_URL="https://nodejs.org/dist/v${NODE_VER}"
NODE_URL="${NODE_URL}/node-v${NODE_VER}-linux-x64.tar.xz"
NODE_SHA="2fc22187ff0f84142061112bb34fa8e1f5161172f0735b8aa98ba45917fa2369"
PNPM_VER="10.34.9" PNPM_FILE="pnpm-linux-x64"
PNPM_URL="${GH}/pnpm/pnpm/releases/download/v${PNPM_VER}/${PNPM_FILE}"
PNPM_SHA="3ec79240658f0ee4e8977f21ee2c598c7a8b8d06b86dc564f2ec6cb099fd8ac2"
DAGGER_VER="0.21.12"
DAGGER_FILE="dagger_v${DAGGER_VER}_linux_amd64.tar.gz"
DAGGER_URL="${GH}/dagger/dagger/releases/download/v${DAGGER_VER}/${DAGGER_FILE}"
DAGGER_SHA="1c8a2949b461c488506e5e668d6e3a0ff3b90ad588fb151f9a8fe77845bc9d7f"
LEFTHOOK_VER="2.2.4"

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_ROOT=$(cd "${SCRIPT_DIR}/../.." && pwd)
ALLOWED_PREFIX="${MEANDERS_ALLOWED_PREFIX:-/srv/data}"
DATA_ROOT="${MEANDERS_DATA_ROOT-/srv/data/meanders}"
TOOLS_ROOT="${DATA_ROOT}/tools" CACHE_ROOT="${DATA_ROOT}/cache"
TMP_ROOT="${DATA_ROOT}/tmp" DL_CACHE="${CACHE_ROOT}/downloads"
FORUM_PHP_EXPLICIT="${MEANDERS_FORUM_PHP_VERSION+1}"
FORUM_PHP_VER="${MEANDERS_FORUM_PHP_VERSION-8.5}"
DEF_ALLOW="esbuild,lefthook,playwright,@dagger.io/dagger"
PNPM_ALLOWLIST="${MEANDERS_PNPM_ALLOWLIST-$DEF_ALLOW}"
PHP_BIN="${MEANDERS_PHP_BIN:-php}"
COMPOSER_BIN="${MEANDERS_COMPOSER_BIN:-composer}"
COMPOSER_JSON="${MEANDERS_COMPOSER_JSON:-}"
ARCHIVE_DIR="${MEANDERS_ARCHIVE_DIR:-}"
BASHRC_FILE="${MEANDERS_BASHRC-${HOME}/.bashrc}"
PROFILE_D="${MEANDERS_PROFILE_D-/etc/profile.d/meanders-toolchains.sh}"
SKIP_PROFILE_D="${MEANDERS_SKIP_PROFILE_D:-0}"
JAVA_HOME="${TOOLS_ROOT}/corretto-25" GRADLE_HOME="${TOOLS_ROOT}/gradle-9"
NODE_HOME="${TOOLS_ROOT}/node-24" PNPM_HOME="${TOOLS_ROOT}/pnpm"
DAGGER_HOME="${TOOLS_ROOT}/dagger"
LEFTHOOK_BIN="${TOOLS_ROOT}/node_modules/.bin/lefthook"
ENV_FILE="${TOOLS_ROOT}/env.sh" PNPM_RC="${CACHE_ROOT}/config/pnpm/rc"
PNPM_ALLOW_JSON="${PNPM_HOME}/only-built-dependencies.json"
MODE="provision" WORK_DIR="" FAIL_COUNT=0

cleanup() { [ -z "$WORK_DIR" ] || rm -rf "$WORK_DIR"; }
trap cleanup EXIT
log_ok() { printf 'toolchains: OK   %s\n' "$1"; }
log_fail() {
  printf 'toolchains: FAIL %s\n' "$1" >&2; FAIL_COUNT=$((FAIL_COUNT + 1))
}
die() { printf 'toolchains: ERR  %s\n' "$1" >&2; exit 1; }
resolve_path() { realpath -m -- "$1" 2>/dev/null || readlink -m -- "$1"; }
validate_php_ver() {
  local re='^[0-9]+\.[0-9]+(\.[0-9]+)?$'
  [[ $1 =~ $re ]]
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --provision|--verify|--print-env) MODE="${1#--}"; shift ;;
      --composer-json)
        [ $# -ge 2 ] || die "missing value for --composer-json"
        COMPOSER_JSON=$2; shift 2 ;;
      -h|--help)
        printf 'Usage: setup-toolchains.sh [--provision|--verify|--print-env]'
        printf ' [--composer-json <path>]\n'; exit 0 ;;
      *) die "unknown option: $1" ;;
    esac
  done
  if [ -z "$COMPOSER_JSON" ] && [ -f "${REPO_ROOT}/xenforo/composer.json" ]
  then COMPOSER_JSON="${REPO_ROOT}/xenforo/composer.json"; fi
}

assert_data_path() {
  local label=$1 raw=$2 pfx real re='^[A-Za-z0-9_./+-]+$'
  [ -n "$raw" ] || { log_fail "${label} is empty"; return 1; }
  [[ $raw =~ $re ]] \
    || { log_fail "${label} has unsafe characters: ${raw}"; return 1; }
  pfx=$(resolve_path "$ALLOWED_PREFIX")
  real=$(resolve_path "$raw")
  case "$real" in
    "$pfx"|"$pfx"/*) return 0 ;;
    *) log_fail "${label} outside ${pfx}: ${raw} -> ${real}"; return 1 ;;
  esac
}
check_all_paths() {
  local ok=0 pair
  for pair in \
    "DATA_ROOT:${DATA_ROOT}" "TOOLS_ROOT:${TOOLS_ROOT}" \
    "CACHE_ROOT:${CACHE_ROOT}" "TMP_ROOT:${TMP_ROOT}" "DL_CACHE:${DL_CACHE}" \
    "JAVA_HOME:${JAVA_HOME}" "GRADLE_HOME:${GRADLE_HOME}" \
    "NODE_HOME:${NODE_HOME}" "PNPM_HOME:${PNPM_HOME}" \
    "DAGGER_HOME:${DAGGER_HOME}" \
    "XDG_CACHE_HOME:${XDG_CACHE_HOME:-$CACHE_ROOT}" \
    "XDG_CONFIG_HOME:${XDG_CONFIG_HOME:-${CACHE_ROOT}/config}" \
    "TMPDIR:${TMPDIR:-$TMP_ROOT}" \
    "GRADLE_USER_HOME:${GRADLE_USER_HOME:-${CACHE_ROOT}/gradle}" \
    "COMPOSER_HOME:${COMPOSER_HOME:-${CACHE_ROOT}/composer}" \
    "COMPOSER_CACHE_DIR:${COMPOSER_CACHE_DIR:-${CACHE_ROOT}/composer/cache}" \
    "npm_config_cache:${npm_config_cache:-${CACHE_ROOT}/npm}" \
    "PNPM_STORE_DIR:${PNPM_STORE_DIR:-${CACHE_ROOT}/pnpm/store}" \
    "DAGGER_CACHE_DIR:${DAGGER_CACHE_DIR:-${CACHE_ROOT}/dagger}"; do
    assert_data_path "${pair%%:*}" "${pair#*:}" || ok=1
  done
  return "$ok"
}
ensure_dirs() {
  mkdir -p "$TOOLS_ROOT" "$DL_CACHE" "$TMP_ROOT" "${CACHE_ROOT}/gradle" \
    "${CACHE_ROOT}/composer/cache" "${CACHE_ROOT}/npm" \
    "${CACHE_ROOT}/pnpm/store" "${CACHE_ROOT}/pnpm/cache" \
    "${CACHE_ROOT}/pnpm/state" "${CACHE_ROOT}/dagger" \
    "${CACHE_ROOT}/config/pnpm" "$PNPM_HOME" "$DAGGER_HOME"
}
verify_sha256() {
  local got
  got=$(sha256sum "$1" | awk '{print $1}')
  [ "$got" = "$2" ] || { rm -f "$1"; die "sha256 mismatch: $1"; }
}
fixture_sha() {
  local sf="${ARCHIVE_DIR}/SHA256SUMS" sha
  [ -r "$sf" ] || die "missing fixture checksum file: ${sf}"
  sha=$(awk -v f="$1" '$2 == f {print $1; exit}' "$sf")
  [ -n "$sha" ] || die "missing SHA256SUMS entry for $1"
  printf '%s' "$sha"
}
fetch_artifact() {
  local url=$1 file=$2 sha=$3 dest="${DL_CACHE}/$2" tmp
  [ -z "$ARCHIVE_DIR" ] || sha=$(fixture_sha "$file")
  if [ -f "$dest" ]; then
    [ "$(sha256sum "$dest" | awk '{print $1}')" = "$sha" ] \
      && { printf '%s\n' "$dest"; return 0; }
    rm -f "$dest"
  fi
  tmp=$(mktemp "${WORK_DIR}/dl.XXXXXX")
  if [ -n "$ARCHIVE_DIR" ]; then
    [ -r "${ARCHIVE_DIR}/${file}" ] || die "missing fixture: ${file}"
    cp "${ARCHIVE_DIR}/${file}" "$tmp"
  else
    curl -fsSL --retry 3 --connect-timeout 15 --max-time 300 \
      --proto '=https' --tlsv1.2 -o "$tmp" "$url"
  fi
  verify_sha256 "$tmp" "$sha" && mv "$tmp" "$dest" && printf '%s\n' "$dest"
}
is_installed() {
  [ -f "${1}/.meanders-version" ] \
    && [ "$(cat "${1}/.meanders-version")" = "$2" ]
}
install_archive_dir() {
  local dest=$1 ver=$2 url=$3 sha=$4 fmt=$5 file="${3##*/}" arc stage top bak
  is_installed "$dest" "$ver" && return 0
  arc=$(fetch_artifact "$url" "$file" "$sha")
  stage=$(mktemp -d "${WORK_DIR}/stage.XXXXXX")
  case "$fmt" in
    tgz) tar -xzf "$arc" -C "$stage" ;;
    txz) tar -xJf "$arc" -C "$stage" ;;
    zip) unzip -q "$arc" -d "$stage" ;;
    *) die "unsupported archive format: $fmt" ;;
  esac
  top=$(find "$stage" -mindepth 1 -maxdepth 1 -type d \
    | awk 'NR==1{print; exit}')
  [ -n "$top" ] || die "archive ${file} had no top-level directory"
  printf '%s\n' "$ver" > "${top}/.meanders-version"
  bak="${WORK_DIR}/old-$(basename "$dest")"
  [ ! -e "$dest" ] || mv "$dest" "$bak"
  mv "$top" "$dest" || { [ ! -e "$bak" ] || mv "$bak" "$dest"; die "install"; }
  rm -rf "$stage" "$bak"
}
install_pnpm() {
  local arc tmp
  [ -x "${PNPM_HOME}/pnpm" ] && is_installed "$PNPM_HOME" "$PNPM_VER" \
    && return 0
  arc=$(fetch_artifact "$PNPM_URL" "$PNPM_FILE" "$PNPM_SHA")
  tmp=$(mktemp "${WORK_DIR}/pnpm.XXXXXX")
  cp "$arc" "$tmp" && chmod 0755 "$tmp" && mv "$tmp" "${PNPM_HOME}/pnpm"
  printf '%s\n' "$PNPM_VER" > "${PNPM_HOME}/.meanders-version"
}
install_dagger() {
  local arc stage bin
  [ -x "${DAGGER_HOME}/dagger" ] && is_installed "$DAGGER_HOME" "$DAGGER_VER" \
    && return 0
  arc=$(fetch_artifact "$DAGGER_URL" "$DAGGER_FILE" "$DAGGER_SHA")
  stage=$(mktemp -d "${WORK_DIR}/dagger.XXXXXX")
  tar -xzf "$arc" -C "$stage"
  bin=$(find "$stage" -name dagger -type f | awk 'NR==1{print; exit}')
  [ -n "$bin" ] || die "dagger binary missing from archive"
  chmod 0755 "$bin" && mv "$bin" "${DAGGER_HOME}/dagger"
  printf '%s\n' "$DAGGER_VER" > "${DAGGER_HOME}/.meanders-version"
  rm -rf "$stage"
}
install_lefthook() {
  [ -x "$LEFTHOOK_BIN" ] || [ -n "$ARCHIVE_DIR" ] && return 0
  "${NODE_HOME}/bin/npm" --prefix "$TOOLS_ROOT" install --no-audit \
    --no-fund --cache "${CACHE_ROOT}/npm" "lefthook@${LEFTHOOK_VER}"
}
write_pnpm_policy() {
  local tmp_rc tmp_json re='^[A-Za-z0-9@_./-]+(,[A-Za-z0-9@_./-]+)*$'
  [[ $PNPM_ALLOWLIST =~ $re ]] \
    || die "invalid PNPM_ALLOWLIST: ${PNPM_ALLOWLIST}"
  tmp_rc=$(mktemp "${WORK_DIR}/pnpmrc.XXXXXX")
  printf 'store-dir=%s\ncache-dir=%s\nstate-dir=%s\n' \
    "${CACHE_ROOT}/pnpm/store" "${CACHE_ROOT}/pnpm/cache" \
    "${CACHE_ROOT}/pnpm/state" > "$tmp_rc"
  chmod 0644 "$tmp_rc" && mv "$tmp_rc" "$PNPM_RC"
  tmp_json=$(mktemp "${WORK_DIR}/pnpmallow.XXXXXX")
  jq -n --arg list "$PNPM_ALLOWLIST" \
    '{onlyBuiltDependencies: ($list | split(","))}' > "$tmp_json"
  chmod 0644 "$tmp_json" && mv "$tmp_json" "$PNPM_ALLOW_JSON"
}
render_env() {
  local kv
  printf '# Generated by tools/host/setup-toolchains.sh (REQ-04-002)\n'
  for kv in \
    "MEANDERS_DATA_ROOT=${DATA_ROOT}" "MEANDERS_TOOLS_ROOT=${TOOLS_ROOT}" \
    "MEANDERS_CACHE_ROOT=${CACHE_ROOT}" \
    "MEANDERS_FORUM_PHP_VERSION=${FORUM_PHP_VER}" "JAVA_HOME=${JAVA_HOME}" \
    "GRADLE_HOME=${GRADLE_HOME}" "NODE_HOME=${NODE_HOME}" \
    "PNPM_HOME=${PNPM_HOME}" "DAGGER_HOME=${DAGGER_HOME}" \
    "XDG_CACHE_HOME=${CACHE_ROOT}" "XDG_CONFIG_HOME=${CACHE_ROOT}/config" \
    "TMPDIR=${TMP_ROOT}" "GRADLE_USER_HOME=${CACHE_ROOT}/gradle" \
    "COMPOSER_HOME=${CACHE_ROOT}/composer" \
    "COMPOSER_CACHE_DIR=${CACHE_ROOT}/composer/cache" \
    "npm_config_cache=${CACHE_ROOT}/npm" \
    "PNPM_STORE_DIR=${CACHE_ROOT}/pnpm/store" \
    "DAGGER_CACHE_DIR=${CACHE_ROOT}/dagger"; do
    printf 'export %s="%s"\n' "${kv%%=*}" "${kv#*=}"
  done
  cat <<'EOF'
for _md in "$JAVA_HOME/bin" "$GRADLE_HOME/bin" "$NODE_HOME/bin" \
  "$PNPM_HOME" "$DAGGER_HOME" "$MEANDERS_TOOLS_ROOT/node_modules/.bin"; do
  case ":$PATH:" in *":${_md}:"*) ;; *) PATH="${_md}:${PATH}" ;; esac
done
unset _md; export PATH
EOF
}
write_shell_hooks() {
  local tmp_env tmp_rc beg="# >>> meanders-toolchains >>>"
  local end="# <<< meanders-toolchains <<<" prof_tmp
  tmp_env=$(mktemp "${WORK_DIR}/env.XXXXXX")
  render_env > "$tmp_env" && chmod 0644 "$tmp_env" && mv "$tmp_env" "$ENV_FILE"
  if [ -n "$BASHRC_FILE" ]; then
    mkdir -p "$(dirname "$BASHRC_FILE")"
    [ -f "$BASHRC_FILE" ] || : > "$BASHRC_FILE"
    tmp_rc=$(mktemp "${WORK_DIR}/bashrc.XXXXXX")
    awk -v b="$beg" -v e="$end" \
      '$0 == b {s=1; next} $0 == e {s=0; next} !s {print}' \
      "$BASHRC_FILE" > "$tmp_rc"
    printf '%s\n[ -r "%s" ] && . "%s"\n%s\n' \
      "$beg" "$ENV_FILE" "$ENV_FILE" "$end" >> "$tmp_rc"
    chmod --reference="$BASHRC_FILE" "$tmp_rc" 2>/dev/null \
      || chmod 0644 "$tmp_rc"
    mv "$tmp_rc" "$BASHRC_FILE"
  fi
  if [ "$SKIP_PROFILE_D" != "1" ] && [ -n "$PROFILE_D" ]; then
    prof_tmp=$(mktemp "${WORK_DIR}/profile.XXXXXX")
    render_env > "$prof_tmp" && chmod 0644 "$prof_tmp"
    if [ -w "$(dirname "$PROFILE_D")" ]; then mv "$prof_tmp" "$PROFILE_D"
    elif sudo -n true 2>/dev/null; then
      sudo install -m 0644 "$prof_tmp" "$PROFILE_D" && rm -f "$prof_tmp"
    else rm -f "$prof_tmp"; log_fail "cannot write ${PROFILE_D}"; fi
  fi
}
read_env_val() {
  awk -v k="$2" '$0 ~ "^export " k "=\"[^\"]*\"$" {
    v=$0; sub("^export " k "=\"", "", v); sub("\"$", "", v)
  } END { if (v != "") print v }' "$1"
}
verify_env_file() {
  local persisted
  [ -f "$ENV_FILE" ] && [ ! -L "$ENV_FILE" ] && [ -r "$ENV_FILE" ] \
    || { log_fail "missing or invalid env file: ${ENV_FILE}"; return 1; }
  assert_data_path "ENV_FILE" "$ENV_FILE" || return 1
  [ -z "$(find "$ENV_FILE" -perm -0002 2>/dev/null)" ] \
    || { log_fail "env file is world-writable: ${ENV_FILE}"; return 1; }
  persisted=$(read_env_val "$ENV_FILE" MEANDERS_FORUM_PHP_VERSION)
  validate_php_ver "$persisted" \
    || { log_fail "invalid MEANDERS_FORUM_PHP_VERSION in env"; return 1; }
  [ -n "$FORUM_PHP_EXPLICIT" ] || FORUM_PHP_VER="$persisted"
  cmp -s "$ENV_FILE" <(FORUM_PHP_VER="$persisted" render_env) \
    || { log_fail "env file modified or non-canonical"; return 1; }
  log_ok "env file verified (${ENV_FILE})"
}
verify_php_parity() {
  local pv maj min cfg
  validate_php_ver "$FORUM_PHP_VER" || {
    log_fail "invalid MEANDERS_FORUM_PHP_VERSION: ${FORUM_PHP_VER}"; return 1; }
  pv=$("$PHP_BIN" -v 2>&1 | awk 'NR==1{print; exit}' || true)
  printf '%s' "$pv" | grep -Eq '^PHP [0-9]+\.[0-9]+' \
    || { log_fail "php missing or invalid: ${PHP_BIN}"; return 1; }
  maj=$(printf '%s' "$pv" | sed -E 's/^PHP ([0-9]+)\.([0-9]+).*/\1/')
  min=$(printf '%s' "$pv" | sed -E 's/^PHP ([0-9]+)\.([0-9]+).*/\2/')
  if [ "$maj" -lt 8 ] || { [ "$maj" -eq 8 ] && [ "$min" -lt 5 ]; }; then
    log_fail "php version below 8.5: ${pv}"; return 1
  fi
  log_ok "php ${maj}.${min} (>= 8.5, target platform ${FORUM_PHP_VER})"
  if [ -n "$COMPOSER_JSON" ]; then
    [ -r "$COMPOSER_JSON" ] || {
      log_fail "composer.json unreadable: ${COMPOSER_JSON}"; return 1; }
    cfg=$(jq -r '.config.platform.php // empty' "$COMPOSER_JSON" 2>/dev/null \
      || true)
    local pre="^${FORUM_PHP_VER//./\\.}(\.[0-9]+)?$"
    [[ $cfg =~ $pre ]] \
      || { log_fail "config.platform.php '${cfg}' != '${FORUM_PHP_VER}'"
           return 1; }
    log_ok "composer config.platform.php=${cfg} matches ${FORUM_PHP_VER}"
  fi
}
verify_pnpm_policy() {
  local k val cnt ok_arr
  [ -r "$PNPM_RC" ] || { log_fail "missing pnpm rc: ${PNPM_RC}"; return 1; }
  for k in store-dir cache-dir state-dir; do
    val=$(awk -F= -v key="$k" '$1 == key {v=$2} END {print v}' "$PNPM_RC")
    assert_data_path "pnpm ${k}" "$val" || return 1
  done
  if grep -Eq '^[[:space:]]*ignore-scripts[[:space:]]*=[[:space:]]*true' \
    "$PNPM_RC"; then
    log_fail "pnpm rc sets forbidden ignore-scripts=true (Gap 237)"; return 1
  fi
  [ -r "$PNPM_ALLOW_JSON" ] \
    || { log_fail "missing ${PNPM_ALLOW_JSON}"; return 1; }
  ok_arr=$(jq -r '(.onlyBuiltDependencies | type == "array" and length >= 1
    and all(type == "string" and test("^[A-Za-z0-9@_./-]+$")))' \
    "$PNPM_ALLOW_JSON" 2>/dev/null || printf 'false')
  [ "$ok_arr" = "true" ] \
    || { log_fail "invalid onlyBuiltDependencies"; return 1; }
  cnt=$(jq -r '.onlyBuiltDependencies | length' "$PNPM_ALLOW_JSON")
  log_ok "pnpm Gap 237 policy (${cnt} allowlisted build deps)"
}
check_match() {
  if printf '%s' "$2" | grep -Eq "$3"; then log_ok "$1"
  else log_fail "$1 mismatch"; fi
}
verify_all() {
  local jv gv
  check_all_paths || true; verify_env_file || true
  jv=$("${JAVA_HOME}/bin/java" -version 2>&1 || true)
  if printf '%s' "$jv" | grep -q 'Corretto' \
    && printf '%s' "$jv" | grep -Eq 'version "25\.'; then
    log_ok "java Corretto 25"
  else log_fail "java is not Amazon Corretto 25"; fi
  gv=$(JAVA_HOME="$JAVA_HOME" GRADLE_USER_HOME="${CACHE_ROOT}/gradle" \
    TMPDIR="$TMP_ROOT" "${GRADLE_HOME}/bin/gradle" -v 2>&1 || true)
  check_match "gradle 9.x" "$gv" '^Gradle 9\.'
  check_match "node 24 LTS" "$("${NODE_HOME}/bin/node" -v 2>&1 || true)" \
    '^v24\.'
  check_match "pnpm 10.x" "$("${PNPM_HOME}/pnpm" -v 2>&1 || true)" '^10\.'
  verify_pnpm_policy || true; verify_php_parity || true
  check_match "composer 2.x" "$("$COMPOSER_BIN" -V 2>&1 || true)" \
    'Composer version 2\.'
  check_match "dagger CLI" "$("${DAGGER_HOME}/dagger" version 2>&1 || true)" \
    '^dagger v[0-9]+\.'
  check_match "lefthook" "$("$LEFTHOOK_BIN" version 2>&1 || true)" \
    '^[0-9]+\.[0-9]+'
  [ "$FAIL_COUNT" -eq 0 ]
}
main() {
  parse_args "$@"
  if [ "$MODE" != "verify" ]; then
    check_all_paths || exit 1
    validate_php_ver "$FORUM_PHP_VER" || die "bad MEANDERS_FORUM_PHP_VERSION"
  fi
  if [ "$MODE" = "print-env" ]; then render_env; exit 0; fi
  if [ "$MODE" = "provision" ]; then
    ensure_dirs
    export TMPDIR="$TMP_ROOT" XDG_CACHE_HOME="$CACHE_ROOT" \
      XDG_CONFIG_HOME="${CACHE_ROOT}/config" \
      npm_config_cache="${CACHE_ROOT}/npm"
    WORK_DIR=$(mktemp -d "${TMP_ROOT}/setup-toolchains.XXXXXX")
    install_archive_dir "$JAVA_HOME" "$CORRETTO_VER" "$CORRETTO_URL" \
      "$CORRETTO_SHA" tgz
    install_archive_dir "$GRADLE_HOME" "$GRADLE_VER" "$GRADLE_URL" \
      "$GRADLE_SHA" zip
    install_archive_dir "$NODE_HOME" "$NODE_VER" "$NODE_URL" "$NODE_SHA" txz
    install_pnpm; install_dagger; install_lefthook
    write_pnpm_policy; write_shell_hooks
  fi
  verify_all
}
main "$@"
