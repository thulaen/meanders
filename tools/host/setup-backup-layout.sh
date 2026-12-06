#!/usr/bin/env bash
# Idempotent pgBackRest backup & offline-cache layout provisioning (B0.5-15).
# Supports local Dell-only default (ADR-0101) and remote {BACKUP_HOST} SSH.
# REQ: REQ-04-034
# REQ: REQ-04-075
# REQ: REQ-04-077
# REQ: REQ-14-066
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
FILTER_SRC="${HERE}/pgbackrest-ssh-filter.sh"
DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data/meanders}"
TMP_BASE="${MEANDERS_TMPDIR:-}" MODE="${MEANDERS_BACKUP_MODE:-local}"
REMOTE_HOST="${MEANDERS_BACKUP_HOST:-{BACKUP_HOST}}"
RET_FULL="${MEANDERS_BACKUP_RETENTION_FULL:-4}"
BK_OWNER="${MEANDERS_BACKUP_OWNER:-postgres}"
BK_GROUP="${MEANDERS_BACKUP_GROUP:-backup}"
DRY_RUN=0 VERIFY=0 ROOT="" FAIL=0 TMP_STG=""
PFX=()
cleanup() { rm -f ${TMP_STG:+"$TMP_STG"}; }
trap cleanup EXIT
ok() { printf 'setup-backup-layout: OK   %s\n' "$1"; }
dry() { printf 'setup-backup-layout: DRY  %s\n' "$1"; }
fail() { printf 'setup-backup-layout: FAIL %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
die() { printf 'setup-backup-layout: ERR  %s\n' "$1" >&2; exit 1; }
auth_opts() {
  printf '%s' \
    "no-port-forwarding,no-X11-forwarding,no-agent-forwarding,no-pty,no-user-rc"
}
parse_args() {
  local re='^/[A-Za-z0-9_./+-]+$'
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      --verify) VERIFY=1; shift ;;
      --mode) [ "$#" -ge 2 ] || die "--mode requires value"; MODE=$2; shift 2 ;;
      --remote-host) [ "$#" -ge 2 ] || die "--remote-host needs val"
        REMOTE_HOST=$2; shift 2 ;;
      --retention-full) [ "$#" -ge 2 ] || die "--retention-full needs int"
        RET_FULL=$2; shift 2 ;;
      --owner) [ "$#" -ge 2 ] || die "--owner val"; BK_OWNER=$2; shift 2 ;;
      --group) [ "$#" -ge 2 ] || die "--group val"; BK_GROUP=$2; shift 2 ;;
      --root) [ "$#" -ge 2 ] || die "--root requires a path"
        [ -d "$2" ] || die "missing root: $2"
        ROOT=$(cd -- "$2" && pwd -P)
        [ "$ROOT" != "/" ] || die "--root cannot be /"
        [[ $ROOT =~ $re ]] || die "invalid root: ${ROOT}"; shift 2 ;;
      *) die "unknown option: $1" ;;
    esac
  done
}
chk_os_drive() {
  local p=$1 dev_root dev_p anc=$1
  case "$p" in
    /|/tmp|/tmp/*|/var|/var/*|/home|/home/*|/root|/root/*|/etc|/etc/*|\
    /opt|/opt/*|/usr|/usr/*|/boot|/boot/*|/run|/run/*|/dev|/dev/*|\
    /proc|/proc/*|/sys|/sys/*) die "DATA_ROOT cannot be on OS drive: ${p}" ;;
  esac
  while [ "$anc" != "/" ] && [ ! -e "$anc" ]; do anc=$(dirname "$anc"); done
  dev_root=$(stat -c '%d' / 2>/dev/null || echo "")
  dev_p=$(stat -c '%d' "$anc" 2>/dev/null || echo "")
  if [ -z "$dev_root" ] || [ -z "$dev_p" ] || [ "$dev_p" = "$dev_root" ]; then
    die "DATA_ROOT resolves to OS root device: ${p}"; fi
}
chk_host() {
  local h=$1 h_re='^[A-Za-z0-9]([A-Za-z0-9._-]{0,251}[A-Za-z0-9])?$'
  [[ $h =~ $h_re ]] || die "invalid --remote-host: ${h}"
  case "$h" in *..* ) die "invalid --remote-host: .." ;; esac
}
chk_cfg() {
  local re='^/[A-Za-z0-9_./+-]+$' id_re='^[a-z_][a-z0-9_-]{0,31}$'
  [[ $DATA_ROOT =~ $re ]] || die "invalid DATA_ROOT: ${DATA_ROOT}"
  case "$DATA_ROOT" in *..*|*//* ) die "DATA_ROOT has .. or //" ;; esac
  DATA_ROOT="${DATA_ROOT%/}"
  case "$DATA_ROOT" in */meanders) ;; *) DATA_ROOT="${DATA_ROOT}/meanders" ;;
  esac
  [ -n "$ROOT" ] || chk_os_drive "$DATA_ROOT"
  [ -n "$TMP_BASE" ] || TMP_BASE="${ROOT}${DATA_ROOT}/tmp"
  [[ $TMP_BASE =~ $re ]] || die "invalid TMPDIR: ${TMP_BASE}"
  case "$TMP_BASE" in *..*|*//* ) die "TMPDIR has .. or //" ;; esac
  if [ -z "$ROOT" ]; then
    case "$TMP_BASE" in "$DATA_ROOT"|"$DATA_ROOT"/*) ;;
      *) die "TMPDIR outside DATA_ROOT: ${TMP_BASE}" ;; esac
  fi
  export TMPDIR="$TMP_BASE"
  case "$MODE" in local|remote) ;; *) die "invalid --mode: ${MODE}" ;; esac
  if [ "$MODE" = "remote" ] && [ "$REMOTE_HOST" = "{BACKUP_HOST}" ]; then
    die "--mode remote requires concrete --remote-host"
  fi
  [ "$REMOTE_HOST" = "{BACKUP_HOST}" ] || chk_host "$REMOTE_HOST"
  if ! [[ $RET_FULL =~ ^[0-9]+$ ]] || [ "$RET_FULL" -lt 1 ] \
    || [ "$RET_FULL" -gt 52 ]; then die "invalid --retention-full: ${RET_FULL}"
  fi
  [[ $BK_OWNER =~ $id_re ]] || die "invalid --owner: ${BK_OWNER}"
  [[ $BK_GROUP =~ $id_re ]] || die "invalid --group: ${BK_GROUP}"
  [ -r "$FILTER_SRC" ] || die "missing filter source: ${FILTER_SRC}"
  command -v ssh-keygen >/dev/null || die "ssh-keygen is required"
  command -v stat >/dev/null || die "stat is required"
}
init_privs() {
  if [ "$VERIFY" -eq 1 ]; then
    if [ -z "$ROOT" ] && [ "$EUID" -ne 0 ]; then
      sudo -n true < /dev/null 2>/dev/null && PFX=(sudo -n) || true
    fi; return 0
  fi
  [ "$DRY_RUN" -eq 1 ] || [ -n "$ROOT" ] || [ "$EUID" -eq 0 ] \
    || die "run as root (or use --dry-run / --root / --verify)"
}
no_symlink_tree() {
  local cur=$1 stop="${ROOT:-/}"
  while :; do
    if "${PFX[@]}" test -L "$cur"; then return 1; fi
    [ "$cur" = "$stop" ] || [ "$cur" = "/" ] && break
    cur=$(dirname "$cur")
  done
  return 0
}
reject_symlink() { no_symlink_tree "$1" || die "refusing symlink: $1"; }
set_own() {
  local o=$1; shift
  if [ -z "$ROOT" ] && [ -n "$o" ]; then chown "$o" "$@"; fi
}
ensure_identities() {
  [ -z "$ROOT" ] || return 0
  if ! getent group "$BK_GROUP" >/dev/null 2>&1; then
    if [ "$DRY_RUN" -eq 1 ]; then dry "create group ${BK_GROUP}"
    else groupadd --system "$BK_GROUP" || die "groupadd ${BK_GROUP} failed"
      ok "created group ${BK_GROUP}"; fi
  fi
  if ! id -u "$BK_OWNER" >/dev/null 2>&1; then
    if [ "$DRY_RUN" -eq 1 ]; then dry "verify owner ${BK_OWNER}"
    else die "owner user does not exist: ${BK_OWNER}"; fi
  fi
}
ensure_dir() {
  local d=$1 mode=$2 own=$3
  reject_symlink "$d"
  if [ "$DRY_RUN" -eq 1 ]; then dry "dir ${d} (${mode} ${own})"; return 0; fi
  install -d -m "$mode" "$d"; chmod "$mode" "$d"; set_own "$own" "$d"
  ok "dir ${d} (${mode})"
}
write_atomic() {
  local dst=$1 mode=$2 own=$3 body dir
  reject_symlink "$dst"; body=$(cat)
  if [ -f "$dst" ] && printf '%s\n' "$body" | cmp -s - "$dst"; then
    if [ "$DRY_RUN" -eq 0 ]; then chmod "$mode" "$dst"; set_own "$own" "$dst"
    fi; ok "unchanged ${dst}"; return 0
  fi
  if [ "$DRY_RUN" -eq 1 ]; then dry "write ${dst} (${mode})"; return 0; fi
  dir=$(dirname "$dst"); [ -d "$dir" ] || install -d -m 0750 "$dir"
  TMP_STG=$(mktemp "${dir}/.mnd.XXXXXX")
  printf '%s\n' "$body" > "$TMP_STG"; chmod "$mode" "$TMP_STG"
  set_own "$own" "$TMP_STG"; mv -f "$TMP_STG" "$dst"; TMP_STG=""
  ok "wrote ${dst}"
}
render_pgbackrest_conf() {
  cat <<EOF
# Managed by tools/host/setup-backup-layout.sh (ADR-0101, Gap 240)
# Backup mode: ${MODE}
[global]
repo1-type=posix
repo1-path=${DATA_ROOT}/backups/pgbackrest
repo1-cipher-type=aes-256-cbc
repo1-retention-full-type=count
repo1-retention-full=${RET_FULL}
expire-auto=n
process-max=2
start-fast=y
spool-path=${DATA_ROOT}/wal-spool
log-level-console=info
log-level-file=detail
EOF
  if [ "$MODE" = "remote" ]; then
    cat <<EOF
repo1-host=${REMOTE_HOST}
repo1-host-type=ssh
repo1-host-user=backup
repo1-host-cmd=pgbackrest
# Mount ${DATA_ROOT}/backups/ssh/id_ed25519 into backup container at /run/ssh
EOF
  fi
  printf '\n[meanders]\npg1-path=%s/postgres\n' "$DATA_ROOT"
}
provision_ssh() {
  local base="${ROOT}${DATA_ROOT}" sdir key pub tmpl flt line own
  sdir="${base}/backups/ssh"; key="${sdir}/id_ed25519"; pub="${key}.pub"
  tmpl="${sdir}/authorized_keys.template"
  flt="${sdir}/pgbackrest-ssh-filter.sh"; own="${BK_OWNER}:${BK_GROUP}"
  ensure_dir "$sdir" 0700 "$own"; reject_symlink "$key"; reject_symlink "$pub"
  if [ ! -f "$key" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then dry "generate Ed25519 key ${key}"
    else rm -f "$pub"
      ssh-keygen -q -t ed25519 -N "" -C "meanders-backup" -f "$key" < /dev/null
      chmod 0600 "$key"; chmod 0644 "$pub"; set_own "$own" "$key" "$pub"
      ok "generated Ed25519 keypair ${key}"; fi
  elif [ ! -f "$pub" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then dry "derive pubkey ${pub}"
    else ssh-keygen -y -f "$key" < /dev/null | write_atomic "$pub" 0644 "$own"
    fi
  else
    if [ "$DRY_RUN" -eq 0 ]; then
      chmod 0600 "$key"; chmod 0644 "$pub"; set_own "$own" "$key" "$pub"
    fi; ok "existing Ed25519 keypair ${key}"
  fi
  write_atomic "$flt" 0750 "$own" < "$FILTER_SRC"
  if [ "$DRY_RUN" -eq 1 ] && [ ! -r "$pub" ]; then
    dry "write ${tmpl} (0640)"; return 0; fi
  [ "$(wc -l < "$pub")" -eq 1 ] || die "pubkey must be single line: ${pub}"
  line=$(cat "$pub")
  printf 'command="%s",%s %s\n' \
    "/usr/local/libexec/pgbackrest-ssh-filter.sh --stanza=meanders" \
    "$(auth_opts)" "$line" | write_atomic "$tmpl" 0640 "$own"
}
provision_all() {
  local base="${ROOT}${DATA_ROOT}" own="${BK_OWNER}:${BK_GROUP}" sub
  ensure_identities; reject_symlink "$base"
  if [ ! -d "$base" ] && [ "$DRY_RUN" -eq 0 ]; then
    install -d -m 0755 "$base"
  fi
  ensure_dir "${base}/config" 0751 ""
  for sub in wal-spool backups backups/pgbackrest config/pgbackrest; do
    ensure_dir "${base}/${sub}" 0750 "$own"; done
  render_pgbackrest_conf \
    | write_atomic "${base}/config/pgbackrest/pgbackrest.conf" 0640 "$own"
  provision_ssh
  for sub in "" /images /sigstore-tuf /manifests; do
    ensure_dir "${base}/offline-cache${sub}" 0750 "root:${BK_GROUP}"; done
}
chk_entry() {
  local p=$1 kind=$2 want_m=$3 want_o=$4 m o
  if ! no_symlink_tree "$p"; then fail "symlink disallowed: ${p}"; return; fi
  if [ "$kind" = "d" ]; then
    "${PFX[@]}" test -d "$p" || { fail "missing dir: ${p}"; return; }
  else "${PFX[@]}" test -f "$p" || { fail "missing file: ${p}"; return; }; fi
  m=$("${PFX[@]}" stat -c '%04a' "$p" 2>/dev/null || echo "0000")
  if [ "$m" = "$want_m" ]; then ok "mode ${p} (${m})"
  else fail "mode ${p}: got ${m}, want ${want_m}"; fi
  if [ -z "$ROOT" ] && [ -n "$want_o" ]; then
    o=$("${PFX[@]}" stat -c '%U:%G' "$p" 2>/dev/null || echo "")
    if [ "$o" = "$want_o" ]; then ok "owner ${p} (${o})"
    else fail "owner ${p}: got ${o}, want ${want_o}"; fi
  fi
}
chk_conf_key_once() {
  local txt=$1 k=$2 want=$3 res
  res=$(printf '%s\n' "$txt" | awk -F= -v key="$k" -v w="$want" '
    /^[[:space:]]*(#|$|\[)/ { next }
    { a=$1; gsub(/^[[:space:]]+|[[:space:]]+$/, "", a)
      if (a == key) { c++; v=substr($0, index($0, "=") + 1)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", v) } }
    END { if (c == 1 && v == w) print "OK"; else printf "c=%d v=%s", c+0, v }')
  if [ "$res" = "OK" ]; then ok "conf ${k}=${want}"
  else fail "conf ${k}: ${res} want=${want}"; fi
}
chk_pgbackrest_conf() {
  local cfg=$1 txt kv cpass_re='^[[:space:]]*(repo1-)?cipher-pass[[:space:]]*='
  local host_re='^[[:space:]]*repo1-host[[:space:]]*='
  chk_entry "$cfg" f 0640 "${BK_OWNER}:${BK_GROUP}"
  "${PFX[@]}" test -f "$cfg" || return 0
  txt=$("${PFX[@]}" cat "$cfg" 2>/dev/null) \
    || { fail "unreadable conf: ${cfg}"; return 0; }
  for kv in "repo1-type=posix" "repo1-path=${DATA_ROOT}/backups/pgbackrest" \
    "repo1-cipher-type=aes-256-cbc" "repo1-retention-full-type=count" \
    "repo1-retention-full=${RET_FULL}" "expire-auto=n" \
    "spool-path=${DATA_ROOT}/wal-spool" "pg1-path=${DATA_ROOT}/postgres"; do
    chk_conf_key_once "$txt" "${kv%%=*}" "${kv#*=}"
  done
  if printf '%s\n' "$txt" | grep -qxF "[meanders]"; then ok "conf [meanders]"
  else fail "conf missing [meanders]"; fi
  if printf '%s\n' "$txt" | grep -qE "$cpass_re"; then
    fail "conf must not hardcode cipher-pass"; fi
  if [ "$MODE" = "remote" ]; then
    for kv in "repo1-host=${REMOTE_HOST}" "repo1-host-type=ssh" \
      "repo1-host-user=backup"; do
      chk_conf_key_once "$txt" "${kv%%=*}" "${kv#*=}"; done
  elif printf '%s\n' "$txt" | grep -qE "$host_re"; then
    fail "local mode must not set repo1-host"
  else ok "conf local Dell-only mode"; fi
}
chk_ssh_filter_live() {
  local flt=$1 b ok_c
  ok_c="pgbackrest --command=archive-push --remote-type=repo"
  ok_c="${ok_c} --stanza=meanders remote"
  local bad=(
    "pgbackrest --command=expire --remote-type=repo --stanza=meanders remote"
    "pgbackrest --command=backup --expire-auto=y --remote-type=repo \
--stanza=meanders remote"
    "pgbackrest --stanza=meanders --repo1-path=/home/backup/.ssh \
repo-put authorized_keys"
  )
  if ! "${PFX[@]}" bash -n "$flt" 2>/dev/null \
    || ! "${PFX[@]}" env SSH_ORIGINAL_COMMAND="$ok_c" \
      bash "$flt" --stanza=meanders --check-only >/dev/null 2>&1; then
    fail "ssh filter failed syntax or allow probe"; return 0; fi
  for b in "${bad[@]}"; do
    if "${PFX[@]}" env SSH_ORIGINAL_COMMAND="$b" \
      bash "$flt" --stanza=meanders --check-only >/dev/null 2>&1; then
      fail "ssh filter failed to block: ${b}"; return 0; fi
  done
  ok "ssh filter allowlist probes"
}
chk_ssh_bundle() {
  local sdir=$1 key pub tmpl flt own="${BK_OWNER}:${BK_GROUP}"
  local pdata fp der pub_blob exp_line tdata
  key="${sdir}/id_ed25519"; pub="${key}.pub"
  tmpl="${sdir}/authorized_keys.template"
  flt="${sdir}/pgbackrest-ssh-filter.sh"
  chk_entry "$sdir" d 0700 "$own"; chk_entry "$key" f 0600 "$own"
  chk_entry "$pub" f 0644 "$own"; chk_entry "$flt" f 0750 "$own"
  chk_entry "$tmpl" f 0640 "$own"
  pdata=$("${PFX[@]}" cat "$pub" 2>/dev/null || true)
  fp=$("${PFX[@]}" ssh-keygen -l -f "$pub" < /dev/null 2>/dev/null || true)
  der=$("${PFX[@]}" ssh-keygen -y -f "$key" < /dev/null 2>/dev/null \
    | awk '{print $1" "$2}' || true)
  pub_blob=$(printf '%s\n' "$pdata" | awk '{print $1" "$2}')
  if [ -n "$pdata" ] && [ "$(printf '%s\n' "$pdata" | wc -l)" -eq 1 ] \
    && [[ "$fp" == *"(ED25519)"* ]] && [ -n "$der" ] \
    && [ "$der" = "$pub_blob" ]; then ok "valid matching Ed25519 keypair"
  else fail "invalid or mismatched Ed25519 keypair"; fi
  exp_line=$(printf 'command="%s",%s %s' \
    "/usr/local/libexec/pgbackrest-ssh-filter.sh --stanza=meanders" \
    "$(auth_opts)" "$pdata")
  tdata=$("${PFX[@]}" cat "$tmpl" 2>/dev/null || true)
  if [ -n "$pdata" ] && [ "$tdata" = "$exp_line" ]; then ok "tmpl OK"
  else fail "authorized_keys template mismatch"; fi
  chk_ssh_filter_live "$flt"
}
verify_all() {
  local base="${ROOT}${DATA_ROOT}" own="${BK_OWNER}:${BK_GROUP}" attrs="" sub
  chk_entry "${base}/config" d 0751 ""
  for sub in wal-spool backups backups/pgbackrest config/pgbackrest; do
    chk_entry "${base}/${sub}" d 0750 "$own"; done
  if [ -z "$ROOT" ] && command -v lsattr >/dev/null 2>&1; then
    if attrs=$("${PFX[@]}" lsattr -d "${base}/backups/pgbackrest" 2>/dev/null) \
      && attrs=$(printf '%s\n' "$attrs" | awk '{print $1}') \
      && [ -n "$attrs" ] && [[ "$attrs" != *a* ]]; then
      ok "backups/pgbackrest has no chattr +a"
    else fail "backups/pgbackrest chattr +a check failed (${attrs})"; fi
  fi
  chk_pgbackrest_conf "${base}/config/pgbackrest/pgbackrest.conf"
  chk_ssh_bundle "${base}/backups/ssh"
  for sub in "" /images /sigstore-tuf /manifests; do
    chk_entry "${base}/offline-cache${sub}" d 0750 "root:${BK_GROUP}"; done
}
parse_args "$@"; chk_cfg; init_privs
if [ "$VERIFY" -eq 1 ]; then verify_all; [ "$FAIL" -eq 0 ]
else provision_all; fi
