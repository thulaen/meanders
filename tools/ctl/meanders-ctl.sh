#!/usr/bin/env bash
# Meanders local operator CLI: SOPS/age startup, CA renewal, freeze, and GC.
# REQ: REQ-04-001
# REQ: REQ-04-076
# REQ: REQ-04-077
# REQ: REQ-31-001
# REQ: REQ-31-008
set -euo pipefail; export LC_ALL=C.UTF-8

DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data}"; DATA_ROOT="${DATA_ROOT%/}"
case "$DATA_ROOT" in
  */meanders) BASE_DIR="$DATA_ROOT" ;; *) BASE_DIR="${DATA_ROOT}/meanders" ;;
esac
default_secrets_dir() {
  local rt="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  if [ "$EUID" -ne 0 ] && [ -d "$rt" ] && [ -w "$rt" ]; then
    printf '%s/meanders-secrets\n' "${rt%/}"
  else printf '/run/meanders/secrets\n'; fi
}
CFG_DIR="${BASE_DIR}/config"
SECRETS_DIR="${MEANDERS_SECRETS_DIR:-$(default_secrets_dir)}"
AGE_KEY_FILE="${MEANDERS_AGE_KEY_FILE:-${BASE_DIR}/secrets/age.key}"
SOPS_DIR="${MEANDERS_SOPS_DIR:-${BASE_DIR}/secrets}"
TLS_DIR="${MEANDERS_TLS_DIR:-${BASE_DIR}/tls}"
STATE_DIR="${MEANDERS_STATE_DIR:-${BASE_DIR}/state}"
FORUM_ALLOW="${MEANDERS_FORUM_ALLOW:-${CFG_DIR}/egress-forum-allowlist.conf}"
DAGGER_CACHE="${MEANDERS_DAGGER_CACHE_DIR:-${BASE_DIR}/cache/dagger}"
PROXY_SVC="${MEANDERS_PROXY_SERVICE:-meanders-egress-proxy.service}"
PROXY_GRP="${MEANDERS_PROXY_GROUP:-meanders-proxy}"
ALLOW_NON_TMPFS="${MEANDERS_ALLOW_NON_TMPFS_FOR_TEST:-0}"
SOPS_BIN="${MEANDERS_SOPS_BIN:-}" DOCKER_BIN="${MEANDERS_DOCKER_BIN:-docker}"
OPENSSL_BIN="${MEANDERS_OPENSSL_BIN:-openssl}"
SYSTEMCTL_BIN="${MEANDERS_SYSTEMCTL_BIN:-systemctl}"
FINDMNT_BIN="${MEANDERS_FINDMNT_BIN:-findmnt}"
SUDO_BIN="${MEANDERS_SUDO_BIN:-sudo}"
COMPOSE_PROJ="${MEANDERS_COMPOSE_PROJECT:-meanders}" WORK_CLEANUP=""
trap '[ -z "$WORK_CLEANUP" ] || rm -rf "$WORK_CLEANUP"' EXIT INT TERM

log() { printf 'meanders-ctl: %s\n' "$1"; }
die() { printf 'meanders-ctl: ERR %s\n' "$1" >&2; exit 2; }
fail() { printf 'meanders-ctl: FAIL %s\n' "$1" >&2; exit 1; }
safe_path() {
  local re='^/[A-Za-z0-9_./+-]+$'
  [ -n "${1:-}" ] && [[ "$1" =~ $re ]] \
    && [[ "$1" != *..* ]] && [[ "$1" != *//* ]]
}
no_symlink_ancestors() {
  local p="${1%/}"; safe_path "$p" || die "unsafe path: $1"
  while [ "$p" != "/" ] && [ -n "$p" ]; do
    [ ! -L "$p" ] || die "symlink forbidden: $p"
    p="${p%/*}"; [ -n "$p" ] || p="/"
  done
}
resolve_sops() {
  if [ -n "$SOPS_BIN" ]; then
    [ -x "$SOPS_BIN" ] || die "sops binary not executable: $SOPS_BIN"
    return 0; fi
  local p
  for p in "${BASE_DIR}/tools/bin/sops" /srv/data/meanders/tools/bin/sops; do
    [ -x "$p" ] && { SOPS_BIN="$p"; return 0; }
  done
  SOPS_BIN=$(command -v sops 2>/dev/null || true)
  [ -x "$SOPS_BIN" ] || die "sops binary not found"
}
check_tmpfs_dir() {
  local d="${1%/}" probe fs; no_symlink_ancestors "$d"
  [ "$ALLOW_NON_TMPFS" != "1" ] || return 0
  probe="$d"
  while [ ! -e "$probe" ] && [ "$probe" != "/" ]; do
    probe="${probe%/*}"; [ -n "$probe" ] || probe="/"
  done
  fs=$("$FINDMNT_BIN" -n -o FSTYPE --target "$probe" 2>/dev/null || true)
  [ -n "$fs" ] || fs=$(stat -f -c '%T' "$probe" 2>/dev/null || true)
  case "$fs" in tmpfs|ramfs) return 0 ;; esac
  fail "secrets dir must be on tmpfs (got '${fs:-unknown}' at $probe)"
}
check_age_key() {
  local kf=$1 mode pdir pmode; no_symlink_ancestors "$kf"
  [ -f "$kf" ] && [ -r "$kf" ] && [ -s "$kf" ] \
    || fail "age key missing or unreadable: $kf"
  mode=$(stat -c '%a' "$kf")
  [ "$mode" = "600" ] || fail "age key mode must be 0600 (got $mode): $kf"
  pdir=$(dirname "$kf"); pmode=$(stat -c '%a' "$pdir")
  [ $((8#$pmode & 2)) -eq 0 ] || fail "age key parent world-writable: $pdir"
}
wipe_secrets_dir() {
  local d="${1%/}"; check_tmpfs_dir "$d"
  [ -d "$d" ] && [ ! -L "$d" ] \
    && find "$d" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + || true
}
has_running_proj() {
  command -v "$DOCKER_BIN" >/dev/null 2>&1 || return 1
  local ids; ids=$("$DOCKER_BIN" ps -q \
    --filter "label=com.docker.compose.project=${COMPOSE_PROJ}" \
    2>/dev/null || true)
  [ -n "${ids// /}" ]
}
decrypt_secrets() {
  local f bn out st cnt=0 dm du d="${SECRETS_DIR%/}" sd="${SOPS_DIR%/}"
  resolve_sops; check_age_key "$AGE_KEY_FILE"; check_tmpfs_dir "$d"
  no_symlink_ancestors "$sd"; [ -d "$sd" ] || fail "sops dir missing: $sd"
  ( umask 077; mkdir -p "$d"; chmod 0700 "$d" )
  check_tmpfs_dir "$d"; dm=$(stat -c '%a' "$d"); du=$(stat -c '%u' "$d")
  [ "$dm" = "700" ] && [ "$du" = "$(id -u)" ] || fail "bad secrets dir: $d"
  st=$(umask 077 && mktemp -d "${d}/.stage.XXXXXX"); WORK_CLEANUP="$st"
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    [ ! -L "$f" ] && [ -f "$f" ] || fail "invalid secret file: $f"
    bn=$(basename "$f"); out="${bn/.sops./.}"
    [ "$out" != "$bn" ] && [ ! -e "${st}/${out}" ] \
      || fail "secret target collision: $out"
    ( umask 077; SOPS_AGE_KEY_FILE="$AGE_KEY_FILE" "$SOPS_BIN" --decrypt "$f" \
      > "${st}/${out}" ) || fail "sops decrypt failed: $bn"
    chmod 0600 "${st}/${out}"; cnt=$((cnt + 1))
  done < <(find "$sd" -maxdepth 1 ! -name '.*' -name '?*.sops.?*' | sort)
  [ "$cnt" -gt 0 ] || fail "no *.sops.* secret files found in $sd"
  while IFS= read -r f; do
    [ -n "$f" ] || continue; bn=$(basename "$f")
    [ -e "${st}/${bn}" ] || rm -rf -- "$f"
  done < <(find "$d" -mindepth 1 -maxdepth 1 ! -name '.stage.*')
  find "$st" -mindepth 1 -maxdepth 1 -exec mv -f -- {} "$d/" \;
  rm -rf "$st"; WORK_CLEANUP=""
  log "decrypted ${cnt} secret file(s) into tmpfs ${d} (mode 0600)"
}
cmd_compose() {
  [ "$#" -ge 1 ] || die "usage: meanders-ctl compose up|down|run [args...]"
  local sub=$1 a rc=0 dry=0; shift
  case "$sub" in
    up)
      decrypt_secrets
      if ! MEANDERS_SECRETS_DIR="$SECRETS_DIR" MEANDERS_WORKER_MODE=day \
        "$DOCKER_BIN" compose up "$@"; then
        has_running_proj || wipe_secrets_dir "$SECRETS_DIR"
        fail "docker compose up failed"
      fi ;;
    run)
      decrypt_secrets
      MEANDERS_SECRETS_DIR="$SECRETS_DIR" MEANDERS_WORKER_MODE=day \
        "$DOCKER_BIN" compose run "$@" ;;
    down)
      for a in "$@"; do case "$a" in
        --) break ;; --dry-run) dry=1 ;;
        -v*|--volumes|--volumes=*|-[!-]*v*)
          die "compose down -v/--volumes is forbidden" ;;
      esac; done
      check_tmpfs_dir "$SECRETS_DIR"
      "$DOCKER_BIN" compose down "$@" || rc=$?
      [ "$dry" -eq 1 ] || { wipe_secrets_dir "$SECRETS_DIR"
        log "wiped decrypted secrets in ${SECRETS_DIR}"; }
      return "$rc" ;;
    *) die "unsupported compose subcommand: $sub" ;;
  esac
}
chk_key_pair() {
  local kp cp
  kp=$("$OPENSSL_BIN" pkey -in "$1" -pubout 2>/dev/null) || return 1
  cp=$("$OPENSSL_BIN" x509 -in "$2" -pubkey -noout 2>/dev/null) || return 1
  [ -n "$kp" ] && [ "$kp" = "$cp" ]
}
verify_ca_files() {
  local td="${1%/}" f envf="${1%/}/node-extra-ca.env"
  local want="export NODE_EXTRA_CA_CERTS=\"${1%/}/ca.crt\""
  no_symlink_ancestors "$td"
  for f in "${td}/ca.key" "${td}/server.key"; do
    [ -f "$f" ] && [ ! -L "$f" ] && [ "$(stat -c '%a' "$f")" = "600" ] \
      || fail "invalid key or mode (!=0600): $f"
  done
  for f in "${td}/ca.crt" "${td}/server.crt"; do
    [ -f "$f" ] && [ ! -L "$f" ] && [ "$(stat -c '%a' "$f")" = "644" ] \
      || fail "invalid cert or mode (!=0644): $f"
  done
  chk_key_pair "${td}/ca.key" "${td}/ca.crt" || fail "ca key/cert mismatch"
  chk_key_pair "${td}/server.key" "${td}/server.crt" \
    || fail "server key/cert mismatch"
  "$OPENSSL_BIN" verify -CAfile "${td}/ca.crt" "${td}/server.crt" >/dev/null \
    || fail "server cert verification against CA failed"
  "$OPENSSL_BIN" x509 -in "${td}/ca.crt" -noout -checkend 86400 >/dev/null \
    || fail "CA cert expires within 24h"
  "$OPENSSL_BIN" x509 -in "${td}/server.crt" -noout -checkend 86400 >/dev/null \
    || fail "server cert expires within 24h"
  if [ ! -f "$envf" ] || [ -L "$envf" ] || ! grep -qxF "$want" "$envf"; then
    fail "missing or invalid ${envf}"
  fi; log "ca verify OK (${td})"
}
gen_ca_and_leaf() {
  local td="${1%/}" days=$2 cadays=$3 host=$4 fca=$5 wk ext rot=0
  local cacrt="${1%/}/ca.crt" cakey="${1%/}/ca.key"
  local ca_bc="basicConstraints=critical,CA:TRUE,pathlen:0"
  mkdir -p "$td"; chmod 0750 "$td"
  wk=$(umask 077 && mktemp -d "${td}/.work.XXXXXX"); WORK_CLEANUP="$wk"
  if [ "$fca" -eq 1 ] || [ ! -f "$cacrt" ] || [ ! -f "$cakey" ] \
    || [ -L "$cacrt" ] || [ -L "$cakey" ] \
    || ! "$OPENSSL_BIN" x509 -in "$cacrt" -noout -checkend 2592000 \
      >/dev/null 2>&1; then
    rot=1; cakey="${wk}/ca.key"; cacrt="${wk}/ca.crt"
    ( umask 077; "$OPENSSL_BIN" genpkey -algorithm EC \
      -pkeyopt ec_paramgen_curve:P-256 -out "$cakey" 2>/dev/null )
    "$OPENSSL_BIN" req -x509 -new -key "$cakey" -sha256 -days "$cadays" \
      -subj "/CN=Meanders Local CA" -addext "$ca_bc" \
      -addext "keyUsage=critical,keyCertSign,cRLSign" -out "$cacrt" 2>/dev/null
    chmod 0600 "$cakey"; chmod 0644 "$cacrt"
  fi
  ext="${wk}/ext.cnf"
  printf '%s\n' "basicConstraints=critical,CA:FALSE" \
    "keyUsage=critical,digitalSignature" "extendedKeyUsage=serverAuth" \
    "subjectAltName=DNS:${host},DNS:localhost,IP:127.0.0.1,IP:::1" > "$ext"
  ( umask 077; "$OPENSSL_BIN" genpkey -algorithm EC \
    -pkeyopt ec_paramgen_curve:P-256 -out "${wk}/server.key" 2>/dev/null )
  "$OPENSSL_BIN" req -new -key "${wk}/server.key" -subj "/CN=${host}" \
    -out "${wk}/server.csr" 2>/dev/null
  "$OPENSSL_BIN" x509 -req -in "${wk}/server.csr" -CA "$cacrt" \
    -CAkey "$cakey" -CAcreateserial -CAserial "${wk}/ca.srl" \
    -out "${wk}/server.crt" -days "$days" -sha256 -extfile "$ext" 2>/dev/null
  chmod 0600 "${wk}/server.key"; chmod 0644 "${wk}/server.crt"
  if [ "$rot" -eq 1 ]; then mv "$cakey" "${td}/ca.key"
    mv "$cacrt" "${td}/ca.crt"; fi
  mv "${wk}/server.key" "${td}/server.key"
  mv "${wk}/server.crt" "${td}/server.crt"
  printf 'export NODE_EXTRA_CA_CERTS="%s/ca.crt"\n' "$td" > "${wk}/env"
  chmod 0644 "${wk}/env"; mv "${wk}/env" "${td}/node-extra-ca.env"
  rm -rf "$wk"; WORK_CLEANUP=""; cat "${td}/node-extra-ca.env"
}
cmd_ca() {
  [ "$#" -ge 1 ] && [ "$1" = "renew" ] \
    || die "usage: meanders-ctl ca renew [--tls-dir D] [--days N] ..."
  shift; local td="$TLS_DIR" days=30 cadays=365 host="meanders.local"
  local dry=0 ver=0 fca=0 hre='^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$'
  while [ "$#" -gt 0 ]; do case "$1" in
    --tls-dir) [ "$#" -ge 2 ] || die "missing --tls-dir"; td=$2; shift ;;
    --days) [ "$#" -ge 2 ] || die "missing --days"; days=$2; shift ;;
    --ca-days) [ "$#" -ge 2 ] || die "missing --ca-days"; cadays=$2; shift ;;
    --host) [ "$#" -ge 2 ] || die "missing --host"; host=$2; shift ;;
    --dry-run) dry=1 ;; --verify) ver=1 ;; --force-ca) fca=1 ;;
    *) die "unknown ca renew option: $1" ;;
  esac; shift; done
  td="${td%/}"; no_symlink_ancestors "$td"
  [[ "$days" =~ ^[1-9][0-9]*$ ]] && [ "$days" -ge 1 ] && [ "$days" -le 90 ] \
    || die "bad --days (1..90): $days"
  [[ "$cadays" =~ ^[1-9][0-9]*$ ]] && [ "$cadays" -ge 30 ] \
    && [ "$cadays" -le 3650 ] || die "bad --ca-days (30..3650): $cadays"
  [[ "$host" =~ $hre ]] || die "bad --host: $host"
  if [ "$ver" -eq 1 ]; then verify_ca_files "$td"; return 0; fi
  if [ "$dry" -eq 1 ]; then
    log "dry-run: renew TLS certs in ${td} (days=${days}, host=${host})"
    printf 'export NODE_EXTRA_CA_CERTS="%s/ca.crt"\n' "$td"; return 0; fi
  gen_ca_and_leaf "$td" "$days" "$cadays" "$host" "$fca"
}
run_priv_svc() {
  case "$1" in
    systemctl|/usr/bin/systemctl|/bin/systemctl)
      if [ "$EUID" -eq 0 ]; then "$@"
      elif "$SUDO_BIN" -n true 2>/dev/null; then "$SUDO_BIN" -n "$@"
      else "$@"; fi ;;
    *) "$@" ;;
  esac
}
reload_egress_proxy() {
  command -v "$SYSTEMCTL_BIN" >/dev/null 2>&1 || return 0
  if "$SYSTEMCTL_BIN" is-active --quiet "$PROXY_SVC" 2>/dev/null; then
    run_priv_svc "$SYSTEMCTL_BIN" restart "$PROXY_SVC" \
      || fail "failed to reload ${PROXY_SVC}"
    "$SYSTEMCTL_BIN" is-active --quiet "$PROXY_SVC" \
      || fail "${PROXY_SVC} not active after reload"
    log "reloaded ${PROXY_SVC}"
  fi
}
stop_forum_workers() {
  command -v "$DOCKER_BIN" >/dev/null 2>&1 || return 0
  local ids="" s cid
  for s in worker crawl; do
    cid=$("$DOCKER_BIN" ps -q \
      --filter "label=com.docker.compose.project=${COMPOSE_PROJ}" \
      --filter "label=com.docker.compose.service=${s}" 2>/dev/null || true)
    [ -z "$cid" ] || ids="${ids} ${cid}"
  done
  if [ -n "${ids// /}" ]; then
    # shellcheck disable=SC2086
    "$DOCKER_BIN" stop --time 15 $ids >/dev/null
    log "stopped forum sync worker containers (volumes untouched)"
  fi
}
file_exists_priv() {
  local f=$1 pd; pd=$(dirname "$f")
  [ -e "$pd" ] || return 1
  if [ -x "$pd" ]; then
    [ ! -L "$f" ] || die "symlink forbidden: $f"
    if [ -f "$f" ]; then return 0; else return 1; fi
  elif "$SUDO_BIN" -n true 2>/dev/null; then
    ! "$SUDO_BIN" -n test -L "$f" || die "symlink forbidden: $f"
    if "$SUDO_BIN" -n test -f "$f"; then return 0; else return 1; fi
  else return 2; fi
}
freeze_move_file() {
  local src=$1 dst=$2 mode=$3 grp=${4:-} pd sd gopt=()
  pd=$(dirname "$dst"); sd=$(dirname "$src")
  [ -n "$grp" ] && getent group "$grp" >/dev/null 2>&1 && gopt=(-g "$grp")
  if [ "$EUID" -eq 0 ]; then
    install -m "$mode" "${gopt[@]}" "$src" "$dst" && rm -f "$src"
  elif [ -w "$pd" ] && [ -w "$sd" ] && [ -r "$src" ]; then
    install -m "$mode" "$src" "$dst" && rm -f "$src"
  elif "$SUDO_BIN" -n true 2>/dev/null; then
    "$SUDO_BIN" -n install -m "$mode" "${gopt[@]}" "$src" "$dst" \
      && "$SUDO_BIN" -n rm -f "$src"
  else fail "insufficient permission to move $src -> $dst"; fi
}
cmd_freeze() {
  local mode="freeze" reason="manual-emergency-freeze" arc=0
  local sd="${STATE_DIR%/}" flg="${STATE_DIR%/}/forum-frozen.flag"
  local bak="${STATE_DIR%/}/egress-forum-allowlist.frozen.bak"
  local rre='^[A-Za-z0-9._/: -]{1,120}$'
  while [ "$#" -gt 0 ]; do case "$1" in
    --unfreeze) [ "$mode" = "freeze" ] || die "conflicting freeze flags"
      mode="unfreeze" ;;
    --status) [ "$mode" = "freeze" ] || die "conflicting freeze flags"
      mode="status" ;;
    --reason) [ "$#" -ge 2 ] || die "missing --reason"; reason=$2; shift ;;
    *) die "unknown freeze-forum option: $1" ;;
  esac; shift; done
  [[ "$reason" =~ $rre ]] || die "bad --reason: $reason"
  no_symlink_ancestors "$sd"; no_symlink_ancestors "$FORUM_ALLOW"
  [ ! -L "$flg" ] && [ ! -L "$bak" ] || die "symlink in freeze state"
  file_exists_priv "$FORUM_ALLOW" || arc=$?
  if [ "$mode" = "status" ]; then
    local st="ACTIVE" al="absent"; [ -f "$flg" ] && st="FROZEN"
    [ "$arc" -eq 0 ] && al="present"; [ "$arc" -eq 2 ] && al="unreadable"
    log "freeze-forum status=${st} flag=${flg} allowlist=${al}"
    [ "$arc" -ne 2 ] || fail "cannot inspect allowlist (permission denied)"
    return 0
  fi
  mkdir -p "$sd"; chmod 0750 "$sd"
  if [ "$mode" = "freeze" ]; then
    [ "$arc" -ne 2 ] || fail "cannot inspect allowlist (permission denied)"
    [ "$arc" -ne 0 ] || freeze_move_file "$FORUM_ALLOW" "$bak" 0640
    reload_egress_proxy; stop_forum_workers
    local tmp; tmp=$(mktemp "${sd}/.freeze.XXXXXX")
    printf 'frozen_at=%s\nreason=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      "$reason" > "$tmp"
    chmod 0644 "$tmp"; mv "$tmp" "$flg"; log "forum FROZEN (${flg})"
  else
    [ ! -f "$bak" ] || freeze_move_file "$bak" "$FORUM_ALLOW" 0640 "$PROXY_GRP"
    reload_egress_proxy; rm -f "$flg"; log "forum UNFROZEN (${flg} removed)"
  fi
}
cmd_gc() {
  local dry=0 until="168h" keep="2GB" ddays=7 dc="${DAGGER_CACHE%/}"
  local tc="label=org.testcontainers=true"
  while [ "$#" -gt 0 ]; do case "$1" in
    --dry-run) dry=1 ;;
    --until) [ "$#" -ge 2 ] || die "missing --until"; until=$2; shift ;;
    --keep-storage) [ "$#" -ge 2 ] || die "missing --keep"; keep=$2; shift ;;
    --dagger-days) [ "$#" -ge 2 ] || die "missing --days"; ddays=$2; shift ;;
    *) die "unknown gc option: $1" ;;
  esac; shift; done
  [[ "$until" =~ ^[1-9][0-9]*h$ ]] || die "bad --until: $until"
  [[ "$keep" =~ ^[1-9][0-9]*(MB|GB)$ ]] || die "bad --keep-storage: $keep"
  [[ "$ddays" =~ ^[1-9][0-9]*$ ]] || die "bad --dagger-days: $ddays"
  no_symlink_ancestors "$DATA_ROOT"; no_symlink_ancestors "$dc"
  [[ "$dc" == "${BASE_DIR}/cache/"?* ]] || die "bad dagger cache: $dc"
  if [ "$dry" -eq 1 ]; then
    log "dry-run: builder prune --filter until=${until} --keep-storage ${keep}"
    log "dry-run: dagger cache prune (${dc}, >${ddays}d)"
    log "dry-run: image prune -a --filter ${tc} --filter until=${until}"
    log "dry-run: dangling image + container/volume prune --filter ${tc}"
    return 0; fi
  "$DOCKER_BIN" builder prune --force --filter "until=${until}" \
    --keep-storage "$keep"
  if [ -d "$dc" ]; then
    find "$dc" -mindepth 1 ! -type d -mtime "+${ddays}" -delete
    find "$dc" -mindepth 1 -type d -empty -mtime "+${ddays}" -delete
  fi
  "$DOCKER_BIN" image prune -a --force --filter "$tc" --filter "until=${until}"
  "$DOCKER_BIN" image prune --force --filter "until=${until}"
  "$DOCKER_BIN" container prune --force --filter "$tc" --filter "until=${until}"
  "$DOCKER_BIN" volume prune --force --filter "$tc"
  log "gc complete (named Meanders data volumes untouched)"
}
usage() {
  printf '%s\n' "Usage: meanders-ctl <command> [options]" \
    "  compose up|down|run [args...]  Decrypt SOPS/age to tmpfs & run compose" \
    "  ca renew [--tls-dir D] ...     Renew local CA/TLS + NODE_EXTRA_CA" \
    "  freeze-forum [--unfreeze|--status]  Emergency forum kill switch" \
    "  gc [--dry-run] [--until 168h]  Weekly BuildKit/Dagger/image/TC GC"
}
main() {
  safe_path "$DATA_ROOT" || die "bad DATA_ROOT"
  [ "$#" -ge 1 ] || { usage >&2; exit 2; }
  local cmd=$1; shift
  case "$cmd" in
    compose) cmd_compose "$@" ;; ca) cmd_ca "$@" ;;
    freeze-forum) cmd_freeze "$@" ;; gc) cmd_gc "$@" ;;
    -h|--help|help) usage ;; *) die "unknown command: $cmd" ;;
  esac
}
main "$@"
