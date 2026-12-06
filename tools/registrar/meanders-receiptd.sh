#!/usr/bin/env bash
# Isolated Linux-user review-receipt registrar Unix socket daemon (B0.5-06).
# REQ: REQ-23-086
# REQ: REQ-23-092
# REQ: REQ-23-095
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P); SELF="${HERE}/$(basename "$0")"
DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data}"
REG_USER="${MEANDERS_REGISTRAR_USER:-meanders-registrar}"
REG_GROUP="${MEANDERS_REGISTRAR_GROUP:-meanders-registrar}"
SOCK_GROUP="${MEANDERS_SOCKET_GROUP:-meanders-registrar-client}"
CLIENT_USER="${MEANDERS_CLIENT_USER:-${SUDO_USER:-}}"
REQ_TIMEOUT="${MEANDERS_REQ_TIMEOUT:-5}" ALLOW_UIDS="${MEANDERS_ALLOW_UIDS:-}"
PEERCRED_REQ="${MEANDERS_PEERCRED_REQUIRED:-1}" MODE="" DRY_RUN=0 ROOT=""
FAIL=0 STORE_DIR="" RAW_STORE="" SOCKET_PATH="" TMP_BASE="" CLIENT_ARGS=()
die() { printf 'receiptd: ERR  %s\n' "$1" >&2; exit 2; }
ok() { printf 'receiptd: OK   %s\n' "$1"; }
fail() { printf 'receiptd: FAIL %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
reply_err() { printf 'ERR %s\n' "$1"; }
valid_path() {
  [[ "$1" =~ ^/[A-Za-z0-9_./+-]+$ ]] && [[ "$1" != *..* ]] && [[ "$1" != *//* ]]
}
valid_name() { [[ "$1" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; }
valid_id() { [[ "$1" =~ ^[A-Za-z0-9._-]{1,64}$ ]] && [[ "$1" != *..* ]]; }
valid_sha() { [[ "$1" =~ ^[0-9a-f]{64}$ ]]; }
valid_key() {
  local r='^(([0-9a-f]{40}|[0-9a-f]{64})(-[0-9a-f]{12})?|nontext-[0-9a-f]{12})'
  r="${r}\$"; [[ "$1" =~ $r ]]
}
valid_skill() {
  case "$1" in
    code|performance|architecture|security|tdd|observability|qa|docs|\
    maintainability|jit-tests|adversarial|privacy-redaction|aegis-lessons|\
    accessibility-i18n|api-contract|caching-consistency|clean-room-ip|\
    concurrency-idempotency|container-deploy|database-rls|frontend-state|\
    fuzz-parser|ml-ranking-eval|operator-ux|policy-guardrail|\
    resilience-fault|spec-compliance|storage-backup|\
    supply-chain-license|xenforo-addon) return 0 ;;
    *) return 1 ;;
  esac
}
owned_by_self() {
  [ "$(stat -c '%u' "$1" 2>/dev/null || echo -1)" = "$(id -u)" ]
}
validate_config() {
  local ds="${DATA_ROOT%/}/meanders/registrar-receipts" n p
  local def_sock="/run/meanders-receiptd/receiptd.sock"
  DATA_ROOT="${DATA_ROOT%/}"; valid_path "$DATA_ROOT" || die "bad DATA_ROOT"
  [[ "$REQ_TIMEOUT" =~ ^[1-9][0-9]*$ ]] || die "bad REQ_TIMEOUT"
  [ -z "$ALLOW_UIDS" ] || [[ "$ALLOW_UIDS" =~ ^[0-9]+(,[0-9]+)*$ ]] \
    || die "bad ALLOW_UIDS"
  for n in "$REG_USER" "$REG_GROUP" "$SOCK_GROUP"; do
    valid_name "$n" || die "bad user/group: $n"
  done
  [ -z "$CLIENT_USER" ] || valid_name "$CLIENT_USER" || die "bad client"
  RAW_STORE="${MEANDERS_REGISTRAR_DIR:-$ds}"; RAW_STORE="${RAW_STORE%/}"
  STORE_DIR="${ROOT}${RAW_STORE}"
  SOCKET_PATH="${ROOT}${MEANDERS_SOCKET_PATH:-$def_sock}"
  TMP_BASE="${MEANDERS_TMPDIR:-${ROOT}${DATA_ROOT}/meanders/tmp}"
  for p in "$STORE_DIR" "$SOCKET_PATH" "$TMP_BASE"; do
    valid_path "$p" || die "bad path: $p"
  done
  [ "$STORE_DIR" != "${ROOT}${DATA_ROOT}/meanders/review-receipts" ] \
    || die "refusing to manage review-receipt.sh directory"
  if [ -z "$ROOT" ]; then
    case "$STORE_DIR" in "$DATA_ROOT"/*) ;;
      *) die "store outside DATA_ROOT" ;; esac
    case "$TMP_BASE" in "$DATA_ROOT"|"$DATA_ROOT"/*) ;;
      *) die "TMPDIR outside DATA_ROOT" ;; esac
  fi
}
parse_args() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --install|--serve|--handle-request|--verify)
        [ -z "$MODE" ] || die "multiple modes given"; MODE="${1#--}"; shift ;;
      --client) [ -z "$MODE" ] || die "multiple modes given"
        MODE="client"; shift; CLIENT_ARGS=("$@"); break ;;
      --dry-run) DRY_RUN=1; shift ;;
      --root) [ "$#" -ge 2 ] || die "--root requires a directory"
        [ -d "$2" ] || die "missing --root dir: $2"
        ROOT=$(cd -- "$2" && pwd -P)
        if [ "$ROOT" = "/" ] || ! valid_path "$ROOT"; then
          die "bad --root: $ROOT"
        fi; shift 2 ;;
      *) die "unknown option: $1" ;;
    esac
  done
  [ -n "$MODE" ] || die "usage: meanders-receiptd.sh --install|--serve|..."
  validate_config
}
drain_err() {
  IFS= read -r -n 513 -t 0.05 _ 2>/dev/null || true; reply_err "$1"
}
check_peercred() {
  if [ "$PEERCRED_REQ" = "0" ]; then return 0; fi
  local cred pid uid gid ulist sgid uname gids
  cred=$(perl -MSocket -e '
    my $c=getsockopt(STDIN,SOL_SOCKET,SO_PEERCRED);
    exit 1 unless defined $c && length($c)==12;
    my ($p,$u,$g)=unpack("iII",$c); print "$p $u $g\n";' 2>/dev/null || true)
  [ -n "$cred" ] || { drain_err "peercred unavailable"; return 1; }
  read -r pid uid gid <<< "$cred"
  if ! [[ "$pid" =~ ^[0-9]+$ ]] || [ "$pid" -le 0 ] \
    || ! [[ "$uid" =~ ^[0-9]+$ ]] || ! [[ "$gid" =~ ^[0-9]+$ ]]; then
    drain_err "invalid peercred"; return 1
  fi
  if [ -n "$ALLOW_UIDS" ]; then
    ulist=",${ALLOW_UIDS},"; [[ "$ulist" == *",${uid},"* ]] && return 0
    drain_err "unauthorized peer uid"; return 1
  fi
  [ "$uid" -eq 0 ] || [ "$uid" -eq "$(id -u)" ] && return 0
  sgid=$(getent group "$SOCK_GROUP" 2>/dev/null | cut -d: -f3 || true)
  if [ -n "$sgid" ]; then
    [ "$gid" -eq "$sgid" ] && return 0
    uname=$(getent passwd "$uid" 2>/dev/null | cut -d: -f1 || true)
    gids=" $(id -G "${uname:-_nonexistent}" 2>/dev/null || true) "
    if [ -n "$uname" ] && [[ "$gids" == *" ${sgid} "* ]]; then return 0; fi
  fi
  drain_err "unauthorized peer uid"; return 1
}
read_receipt_auth() {
  local f=$1 want=$2 line gs=0 gk=0 ga=0 got_k="" auth=""
  local re='^skill=([a-z0-9-]+)\|([0-9a-f]{64})\|(PASS|FAIL)\|'
  re="${re}([A-Za-z0-9._-]{1,64})\$"
  [ -f "$f" ] && [ ! -L "$f" ] && [ -r "$f" ] && owned_by_self "$f" || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    [ -n "$line" ] || return 1
    if [ "$line" = "schema=1" ]; then gs=$((gs + 1))
    elif [[ "$line" == patch_key=* ]]; then
      got_k="${line#patch_key=}"; gk=$((gk + 1))
    elif [[ "$line" == author_session=* ]]; then
      auth="${line#author_session=}"; ga=$((ga + 1))
    elif [[ "$line" =~ $re ]] && valid_skill "${BASH_REMATCH[1]}" \
      && valid_id "${BASH_REMATCH[4]}"; then :
    else return 1; fi
  done < "$f"
  if [ "$gs" -ne 1 ] || [ "$gk" -ne 1 ] || [ "$ga" -ne 1 ] \
    || [ "$got_k" != "$want" ] || ! valid_id "$auth"; then return 1; fi
  printf '%s' "$auth"
}
do_init() {
  local key=$1 sess=$2 f lf tmpf=""
  valid_key "$key" || { reply_err "invalid patch_key"; return 1; }
  valid_id "$sess" || { reply_err "invalid author_session"; return 1; }
  f="${STORE_DIR}/${key}.receipt"; lf="${STORE_DIR}/.${key}.lock"
  [ ! -L "$lf" ] || { reply_err "lock is symlink"; return 1; }
  ( flock -x 9
    [ ! -e "$f" ] && [ ! -L "$f" ] \
      || { reply_err "already initialized"; exit 1; }
    tmpf=$(mktemp "${STORE_DIR}/.tmp.XXXXXX"); trap 'rm -f "$tmpf"' EXIT
    printf 'schema=1\npatch_key=%s\nauthor_session=%s\n' "$key" "$sess" \
      > "$tmpf"
    chmod 0640 "$tmpf"; mv "$tmpf" "$f"; trap - EXIT
    printf 'OK INIT %s\n' "$key" ) 9>"$lf"
}
do_record() {
  local key=$1 sk=$2 sha=$3 verd=$4 sess=$5 f lf auth tmpf=""
  valid_key "$key" || { reply_err "invalid patch_key"; return 1; }
  valid_skill "$sk" || { reply_err "invalid skill"; return 1; }
  valid_sha "$sha" || { reply_err "invalid sha256"; return 1; }
  case "$verd" in PASS|FAIL) ;; *) reply_err "invalid verdict"; return 1 ;; esac
  valid_id "$sess" || { reply_err "invalid session"; return 1; }
  f="${STORE_DIR}/${key}.receipt"; lf="${STORE_DIR}/.${key}.lock"
  [ -f "$f" ] && [ ! -L "$f" ] || { reply_err "not initialized"; return 1; }
  [ ! -L "$lf" ] || { reply_err "lock is symlink"; return 1; }
  ( flock -x 9
    auth=$(read_receipt_auth "$f" "$key") \
      || { reply_err "not initialized or corrupt"; exit 1; }
    if [ "$sk" = "adversarial" ] && [ "$sess" = "$auth" ]; then
      reply_err "adversarial session matches author"; exit 1
    fi
    ! grep -qE "^skill=${sk}\|" "$f" \
      || { reply_err "skill already recorded"; exit 1; }
    tmpf=$(mktemp "${STORE_DIR}/.tmp.XXXXXX"); trap 'rm -f "$tmpf"' EXIT
    cat "$f" > "$tmpf"
    printf 'skill=%s|%s|%s|%s\n' "$sk" "$sha" "$verd" "$sess" >> "$tmpf"
    chmod 0640 "$tmpf"; mv "$tmpf" "$f"; trap - EXIT
    printf 'OK RECORD %s %s\n' "$key" "$sk" ) 9>"$lf"
}
do_get() {
  local key=$1 f lf
  valid_key "$key" || { reply_err "invalid patch_key"; return 1; }
  f="${STORE_DIR}/${key}.receipt"; lf="${STORE_DIR}/.${key}.lock"
  [ -f "$f" ] && [ ! -L "$f" ] || { reply_err "not found"; return 1; }
  [ ! -L "$lf" ] || { reply_err "lock is symlink"; return 1; }
  ( flock -s 9
    if ! read_receipt_auth "$f" "$key" >/dev/null; then reply_err "not found"
      exit 1; fi
    printf 'OK GET %s\n' "$key"; cat "$f"; printf 'END\n' ) 9>"$lf"
}
cmd_handle() {
  umask 0027; check_peercred || return 1
  local raw="" re='^[A-Za-z0-9._ -]+$'
  IFS= read -r -n 513 -t "$REQ_TIMEOUT" raw || [ -n "$raw" ] \
    || { reply_err "empty request"; return 1; }
  if [ "${#raw}" -lt 1 ] || [ "${#raw}" -gt 512 ] || ! [[ "$raw" =~ $re ]] \
    || [[ "$raw" == " "* ]] || [[ "$raw" == *" " ]] || [[ "$raw" == *"  "* ]]
  then reply_err "malformed request"; return 1; fi
  local -a tok=(); IFS=' ' read -r -a tok <<< "$raw"
  if [ "${tok[0]}" = "PING" ] && [ "${#tok[@]}" -eq 1 ]; then
    printf 'OK PONG\n'; return 0
  fi
  if [ ! -d "$STORE_DIR" ] || [ -L "$STORE_DIR" ] \
    || ! owned_by_self "$STORE_DIR"; then
    reply_err "store unavailable"; return 1
  fi
  case "${tok[0]}" in
    INIT) [ "${#tok[@]}" -eq 3 ] || { reply_err "bad INIT arity"; return 1; }
      do_init "${tok[1]}" "${tok[2]}" ;;
    RECORD) [ "${#tok[@]}" -eq 6 ] || { reply_err "bad arity"; return 1; }
      do_record "${tok[1]}" "${tok[2]}" "${tok[3]}" "${tok[4]}" "${tok[5]}" ;;
    GET) [ "${#tok[@]}" -eq 2 ] || { reply_err "bad GET arity"; return 1; }
      do_get "${tok[1]}" ;;
    *) reply_err "unknown command"; return 1 ;;
  esac
}
cmd_client() {
  [ "${#CLIENT_ARGS[@]}" -ge 1 ] || die "--client requires command tokens"
  [ -S "$SOCKET_PATH" ] || die "socket missing: ${SOCKET_PATH}"
  local a req="" out first
  for a in "${CLIENT_ARGS[@]}"; do
    case "$a" in *$'\n'*|*$'\r'*) die "newline in client arg" ;; esac
    req="${req}${req:+ }${a}"
  done
  out=$(printf '%s\n' "$req" \
    | socat -t "$REQ_TIMEOUT" - "UNIX-CONNECT:${SOCKET_PATH}") \
    || die "socket request failed"
  printf '%s\n' "$out"; first=$(printf '%s\n' "$out" | head -1)
  case "$first" in "OK "*) return 0 ;; *) return 1 ;; esac
}
cmd_serve() {
  umask 0027; command -v socat >/dev/null 2>&1 || die "socat not installed"
  if [ ! -d "$STORE_DIR" ] || [ -L "$STORE_DIR" ] || [ ! -w "$STORE_DIR" ] \
    || ! owned_by_self "$STORE_DIR"; then die "bad store: ${STORE_DIR}"; fi
  local smode sdir lspec sgid gids hcmd="${SELF} --handle-request"
  smode=$(stat -c '%a' "$STORE_DIR")
  [ $((8#$smode & 7)) -eq 0 ] || die "store is world-accessible (${smode})"
  sdir=$(dirname "$SOCKET_PATH")
  if [ "$DRY_RUN" -eq 0 ]; then
    mkdir -p "$sdir"; chmod 0750 "$sdir"
    getent group "$SOCK_GROUP" >/dev/null 2>&1 \
      && chgrp "$SOCK_GROUP" "$sdir" 2>/dev/null || true
    if [ -n "$CLIENT_USER" ] && command -v setfacl >/dev/null 2>&1; then
      setfacl -m "u:${CLIENT_USER}:rx" "$sdir" 2>/dev/null || true
      setfacl -d -m "u::rw,g::rw,o::---,u:${CLIENT_USER}:rw" "$sdir" \
        2>/dev/null || true
    fi
  fi
  lspec="UNIX-LISTEN:${SOCKET_PATH},fork,max-children=16"
  lspec="${lspec},mode=0660,unlink-early,umask=0027"
  if getent group "$SOCK_GROUP" >/dev/null 2>&1; then
    sgid=$(getent group "$SOCK_GROUP" | cut -d: -f3); gids=" $(id -G) "
    if [ "$EUID" -eq 0 ] || [[ "$gids" == *" ${sgid} "* ]]; then
      lspec="${lspec},group=${SOCK_GROUP}"
    fi
  fi
  [ -z "$ROOT" ] || hcmd="${SELF} --root ${ROOT} --handle-request"
  export MEANDERS_DATA_ROOT="$DATA_ROOT" MEANDERS_REGISTRAR_DIR="$RAW_STORE" \
    MEANDERS_SOCKET_GROUP="$SOCK_GROUP" MEANDERS_ALLOW_UIDS="$ALLOW_UIDS" \
    MEANDERS_PEERCRED_REQUIRED=1 MEANDERS_REQ_TIMEOUT="$REQ_TIMEOUT"
  if [ "$DRY_RUN" -eq 1 ]; then ok "dry-run serve: ${lspec}"; return 0; fi
  exec socat -T 10 "$lspec" "EXEC:${hcmd},nofork"
}
setup_users() {
  getent group "$REG_GROUP" >/dev/null 2>&1 || groupadd --system "$REG_GROUP"
  if ! id -u "$REG_USER" >/dev/null 2>&1; then
    useradd --system --gid "$REG_GROUP" --home-dir /nonexistent \
      --no-create-home --shell /usr/sbin/nologin "$REG_USER"
  else usermod --shell /usr/sbin/nologin --home /nonexistent "$REG_USER"; fi
  passwd -l "$REG_USER" >/dev/null 2>&1 || true
  getent group "$SOCK_GROUP" >/dev/null 2>&1 || groupadd --system "$SOCK_GROUP"
  usermod -aG "$SOCK_GROUP" "$REG_USER"
  if [ -n "$CLIENT_USER" ] && [ "$CLIENT_USER" != "root" ] \
    && [ "$CLIENT_USER" != "$REG_USER" ] && id -u "$CLIENT_USER" >/dev/null 2>&1
  then usermod -aG "$SOCK_GROUP" "$CLIENT_USER"; fi
}
cmd_install() {
  local unit_src="${HERE}/meanders-receiptd.service" dd i=0
  [ -r "$unit_src" ] || die "missing unit template: ${unit_src}"
  if [ "$DRY_RUN" -eq 1 ]; then ok "dry-run install: ${REG_USER}"; return 0; fi
  [ -n "$ROOT" ] || [ "$EUID" -eq 0 ] || die "--install requires root"
  [ -n "$ROOT" ] || setup_users
  mkdir -p "$STORE_DIR" "${ROOT}/usr/local/sbin" "${ROOT}/etc/systemd/system"
  chmod 0750 "$STORE_DIR"
  [ -n "$ROOT" ] || chown "${REG_USER}:${REG_GROUP}" "$STORE_DIR"
  install -m 0755 "$SELF" "${ROOT}/usr/local/sbin/meanders-receiptd.sh"
  install -m 0644 "$unit_src" \
    "${ROOT}/etc/systemd/system/meanders-receiptd.service"
  if [ -n "$CLIENT_USER" ] && [ "$CLIENT_USER" != "root" ] \
    && [ "$CLIENT_USER" != "$REG_USER" ]; then
    dd="${ROOT}/etc/systemd/system/meanders-receiptd.service.d"
    mkdir -p "$dd" "$TMP_BASE"
    ( t=$(mktemp "${TMP_BASE}/rcpt-drop.XXXXXX"); trap 'rm -f "$t"' EXIT
      printf '[Service]\nEnvironment=MEANDERS_CLIENT_USER=%s\n' "$CLIENT_USER" \
        > "$t"; chmod 0644 "$t"; mv "$t" "${dd}/10-client.conf" )
  fi
  if [ -z "$ROOT" ]; then
    systemctl daemon-reload
    systemctl enable meanders-receiptd.service >/dev/null 2>&1 || true
    systemctl restart meanders-receiptd.service
    while [ "$i" -lt 25 ] && [ ! -S "$SOCKET_PATH" ]; do sleep 0.2; i=$((i+1))
    done; [ -S "$SOCKET_PATH" ] || die "socket did not appear: ${SOCKET_PATH}"
  fi
  ok "installed meanders-receiptd (store=${STORE_DIR})"
}
verify_unit() {
  local uf="${ROOT}/etc/systemd/system/meanders-receiptd.service" d
  local -a reqs=("User=${REG_USER}" "Group=${REG_GROUP}"
    "RuntimeDirectory=meanders-receiptd" "RequiresMountsFor=${DATA_ROOT}"
    "NoNewPrivileges=yes" "PrivateTmp=yes" "ProtectSystem=strict"
    "ProtectHome=yes" "MemorySwapMax=0" "Slice=meanders.slice"
    "RestrictAddressFamilies=AF_UNIX")
  [ -r "$uf" ] || { fail "missing unit: ${uf}"; return 0; }
  for d in "${reqs[@]}"; do
    grep -qxF "$d" "$uf" || { fail "unit missing ${d}"; return 0; }
  done
  chk "unit hardening" grep -q '^ReadWritePaths=' "$uf"
}
chk() { local m=$1; shift; if "$@"; then ok "$m"; else fail "$m"; fi; }
verify_live() {
  local shl grps own mod smod probe out
  shl=$(getent passwd "$REG_USER" 2>/dev/null | cut -d: -f7 || true)
  case "$shl" in /usr/sbin/nologin|/bin/false) ok "shell=${shl}" ;;
    *) fail "user ${REG_USER} bad shell (${shl})" ;; esac
  grps=" $(id -nG "$REG_USER" 2>/dev/null || true) "
  if [[ "$grps" != *" sudo "* && "$grps" != *" wheel "* ]]; then ok "non-sudo"
  else fail "user ${REG_USER} has sudo group"; fi
  own=$(stat -c '%U:%G' "$STORE_DIR" 2>/dev/null || true)
  mod=$(stat -c '%a' "$STORE_DIR" 2>/dev/null || true)
  chk "store" test "${own}:${mod}" = "${REG_USER}:${REG_GROUP}:750"
  if [ "$EUID" -ne 0 ] && [ "$(id -un)" != "$REG_USER" ]; then
    probe="${STORE_DIR}/.probe.$$"
    if ( : > "$probe" ) 2>/dev/null; then rm -f "$probe" || true
      fail "direct write succeeded"
    else ok "direct write denied"; fi
  fi
  chk "service active" systemctl is-active --quiet meanders-receiptd.service
  smod=$(stat -c '%a' "$SOCKET_PATH" 2>/dev/null || echo 777)
  chk "socket ${smod}" test -S "$SOCKET_PATH" -a $((8#$smod & 7)) -eq 0
  out=$(CLIENT_ARGS=(PING); cmd_client 2>/dev/null || true)
  chk "live PING" test "$out" = "OK PONG"
}
cmd_verify() {
  verify_unit
  chk "script ok" test -x "${ROOT}/usr/local/sbin/meanders-receiptd.sh"
  chk "store mode 750" test -d "$STORE_DIR" -a ! -L "$STORE_DIR" \
    -a "$(stat -c '%a' "$STORE_DIR" 2>/dev/null || true)" = "750"
  [ -n "$ROOT" ] || [ "$DRY_RUN" -eq 1 ] || verify_live
  [ "$FAIL" -eq 0 ]
}
parse_args "$@"
case "$MODE" in
  install) cmd_install ;; serve) cmd_serve ;; handle-request) cmd_handle ;;
  client) cmd_client ;; verify) cmd_verify ;; *) die "unknown mode: ${MODE}" ;;
esac
