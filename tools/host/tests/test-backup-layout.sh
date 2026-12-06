#!/usr/bin/env bash
# Unit and edge-case tests for setup-backup-layout.sh & ssh filter (B0.5-15).
# REQ: REQ-04-034
# REQ: REQ-04-075
# REQ: REQ-04-077
# REQ: REQ-14-066
set -euo pipefail; export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
SCRIPT="${HOST_DIR}/setup-backup-layout.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-bkl.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); }
bad() { printf 'FAIL: %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
run_s() { env MEANDERS_DATA_ROOT=/srv/data/meanders bash "$SCRIPT" "$@"; }
assert_ok() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then ok; else bad "${name} (want 0)"; fi
}
assert_fail() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then bad "${name} (want non-0)"; else ok; fi
}
assert_eq() {
  local name=$1 got=$2 want=$3
  if [ "$got" = "$want" ]; then ok
  else bad "${name}: got '${got}', want '${want}'"; fi
}
assert_mode() {
  local name=$1 path=$2 want=$3 got
  got=$(stat -c '%04a' "$path" 2>/dev/null || echo "missing")
  assert_eq "$name" "$got" "$want"
}
mk_root() {
  local d="${WORK}/$1"
  mkdir -p "${d}/srv/data/meanders/tmp"
  printf '%s' "$d"
}

test_dry_run_and_norm() {
  local r; r=$(mk_root dry)
  assert_ok "dry-run exits 0" \
    env MEANDERS_DATA_ROOT=/srv/data bash "$SCRIPT" --root "$r" --dry-run
  if [ ! -e "${r}/srv/data/meanders/wal-spool" ] \
    && [ ! -e "${r}/srv/data/meanders/backups" ] \
    && [ ! -e "${r}/srv/data/meanders/offline-cache" ]; then ok
  else bad "dry-run created directories"; fi
}

test_local_modes() {
  local r base cfg tmpl opts
  r=$(mk_root local); base="${r}/srv/data/meanders"
  assert_ok "local provision with /srv/data normalization" \
    env MEANDERS_DATA_ROOT=/srv/data bash "$SCRIPT" --root "$r"
  assert_mode "config 0751" "${base}/config" 0751
  assert_mode "wal-spool 0750" "${base}/wal-spool" 0750
  assert_mode "backups 0750" "${base}/backups" 0750
  assert_mode "backups/pgbackrest 0750" "${base}/backups/pgbackrest" 0750
  assert_mode "backups/ssh 0700" "${base}/backups/ssh" 0700
  assert_mode "id_ed25519 0600" "${base}/backups/ssh/id_ed25519" 0600
  assert_mode "id_ed25519.pub 0644" "${base}/backups/ssh/id_ed25519.pub" 0644
  assert_mode "filter 0750" "${base}/backups/ssh/pgbackrest-ssh-filter.sh" 0750
  assert_mode "tmpl 0640" "${base}/backups/ssh/authorized_keys.template" 0640
  assert_mode "pgbackrest dir 0750" "${base}/config/pgbackrest" 0750
  assert_mode "pgbackrest.conf 0640" \
    "${base}/config/pgbackrest/pgbackrest.conf" 0640
  assert_mode "offline-cache 0750" "${base}/offline-cache" 0750
  assert_mode "images 0750" "${base}/offline-cache/images" 0750
  assert_mode "sigstore-tuf 0750" "${base}/offline-cache/sigstore-tuf" 0750
  assert_mode "manifests 0750" "${base}/offline-cache/manifests" 0750
  assert_ok "local verify passes" run_s --root "$r" --verify
  cfg="${base}/config/pgbackrest/pgbackrest.conf"
  tmpl="${base}/backups/ssh/authorized_keys.template"
  opts="no-port-forwarding,no-X11-forwarding,no-agent-forwarding"
  opts="${opts},no-pty,no-user-rc"
  if grep -qxF "repo1-retention-full-type=count" "$cfg" \
    && grep -qxF "repo1-cipher-type=aes-256-cbc" "$cfg" \
    && grep -qF "$opts" "$tmpl"; then ok
  else bad "missing required conf or ssh restrictions"; fi
}

test_local_idempotency() {
  local r="${WORK}/local" base fp1 fp2 out
  base="${r}/srv/data/meanders"
  fp1=$(ssh-keygen -l -f "${base}/backups/ssh/id_ed25519.pub" < /dev/null)
  out=$(run_s --root "$r" 2>&1)
  fp2=$(ssh-keygen -l -f "${base}/backups/ssh/id_ed25519.pub" < /dev/null)
  assert_eq "keypair preserved on rerun" "$fp2" "$fp1"
  if printf '%s\n' "$out" | grep -qF "unchanged "; then ok
  else bad "rerun did not report unchanged files"; fi
  rm -f "${base}/backups/ssh/id_ed25519.pub"
  assert_ok "missing .pub re-derived without destroying key" run_s --root "$r"
  fp2=$(ssh-keygen -l -f "${base}/backups/ssh/id_ed25519.pub" < /dev/null)
  assert_eq "private key preserved when .pub regenerated" \
    "$(printf '%s' "$fp2" | awk '{print $2}')" \
    "$(printf '%s' "$fp1" | awk '{print $2}')"
  assert_ok "dry-run remote does not overwrite local" \
    run_s --root "$r" --mode remote --remote-host b.lan --dry-run
  assert_ok "local verify still passes after remote dry-run" \
    run_s --root "$r" --verify
}

test_ssh_filter_allow() {
  local r flt c1 c2 c3
  r=$(mk_root flt); run_s --root "$r" >/dev/null
  flt="${r}/srv/data/meanders/backups/ssh/pgbackrest-ssh-filter.sh"
  assert_ok "filter syntax" bash -n "$flt"
  c1="pgbackrest --command=archive-push --process=0 --remote-type=repo"
  c1="${c1} --stanza=meanders remote"
  c2="pgbackrest --command=backup --type=full --compress-type=zst"
  c2="${c2} --log-level-console=info --remote-type=repo"
  c2="${c2} --stanza=meanders remote"
  c3="pgbackrest --command=info --remote-type=repo --stanza=custom remote"
  assert_ok "allow archive-push" \
    env SSH_ORIGINAL_COMMAND="$c1" bash "$flt" --stanza=meanders --check-only
  assert_ok "allow backup full" \
    env SSH_ORIGINAL_COMMAND="$c2" bash "$flt" --stanza=meanders --check-only
  assert_ok "allow dynamic stanza" \
    env SSH_ORIGINAL_COMMAND="$c3" bash "$flt" --stanza=custom --check-only
  assert_fail "reject wrong stanza for dynamic filter" \
    env SSH_ORIGINAL_COMMAND="$c1" bash "$flt" --stanza=custom --check-only
}

test_ssh_filter_block_1() {
  local flt="${WORK}/flt/srv/data/meanders/backups/ssh/pgbackrest-ssh-filter.sh"
  local rt="--remote-type=repo --stanza=meanders remote" b
  assert_fail "block empty" \
    env SSH_ORIGINAL_COMMAND="" bash "$flt" --stanza=meanders --check-only
  assert_fail "block non-pgbackrest binary" \
    env SSH_ORIGINAL_COMMAND="evil --command=info ${rt}" \
    bash "$flt" --stanza=meanders --check-only
  b=$'pgbackrest\t--command=info '"${rt}"
  assert_fail "block tab injection" \
    env SSH_ORIGINAL_COMMAND="$b" bash "$flt" --stanza=meanders --check-only
  assert_fail "block semicolon" \
    env SSH_ORIGINAL_COMMAND="pgbackrest --command=info ${rt}; id" \
    bash "$flt" --stanza=meanders --check-only
  # shellcheck disable=SC2016
  assert_fail "block dollar" \
    env SSH_ORIGINAL_COMMAND='pgbackrest --command=info $(id) remote' \
    bash "$flt" --stanza=meanders --check-only
  assert_fail "block single backslash" \
    env SSH_ORIGINAL_COMMAND="pgbackrest --command=info \\ ${rt}" \
    bash "$flt" --stanza=meanders --check-only
  assert_fail "block --command=expire" \
    env SSH_ORIGINAL_COMMAND="pgbackrest --command=expire ${rt}" \
    bash "$flt" --stanza=meanders --check-only
  b="pgbackrest --command=backup --expire-auto=y ${rt}"
  assert_fail "block --expire-auto=y smuggling" \
    env SSH_ORIGINAL_COMMAND="$b" bash "$flt" --stanza=meanders --check-only
  b="pgbackrest --command=backup --repo1-retention-full=1 ${rt}"
  assert_fail "block --repo1-retention-full smuggling" \
    env SSH_ORIGINAL_COMMAND="$b" bash "$flt" --stanza=meanders --check-only
}

test_ssh_filter_block_2() {
  local flt="${WORK}/flt/srv/data/meanders/backups/ssh/pgbackrest-ssh-filter.sh"
  local rt="--remote-type=repo --stanza=meanders remote" b
  b="pgbackrest --stanza=meanders --repo1-path=/home/backup/.ssh"
  b="${b} repo-put authorized_keys"
  assert_fail "block repo-put authorized_keys" \
    env SSH_ORIGINAL_COMMAND="$b" bash "$flt" --stanza=meanders --check-only
  b="pgbackrest --command=check --cmd-ssh=/bin/sh ${rt}"
  assert_fail "block --cmd-ssh" \
    env SSH_ORIGINAL_COMMAND="$b" bash "$flt" --stanza=meanders --check-only
  b="pgbackrest --command=info --config=/x.conf ${rt}"
  assert_fail "block --config override" \
    env SSH_ORIGINAL_COMMAND="$b" bash "$flt" --stanza=meanders --check-only
  assert_fail "block space-separated --stanza" \
    env SSH_ORIGINAL_COMMAND="pgbackrest --command=info --stanza other ${rt}" \
    bash "$flt" --stanza=meanders --check-only
  assert_fail "block non-remote subcommand" \
    env SSH_ORIGINAL_COMMAND="pgbackrest --command=info \
--remote-type=repo --stanza=meanders backup" \
    bash "$flt" --stanza=meanders --check-only
  assert_fail "block --remote-type=pg" \
    env SSH_ORIGINAL_COMMAND="pgbackrest --command=info \
--remote-type=pg --stanza=meanders remote" \
    bash "$flt" --stanza=meanders --check-only
  b="pgbackrest --command=info --stanza=meanders remote"
  assert_fail "block missing remote-type" \
    env SSH_ORIGINAL_COMMAND="$b" bash "$flt" --stanza=meanders --check-only
  b="pgbackrest --command=info --stanza=meanders ${rt}"
  assert_fail "block duplicate stanza" \
    env SSH_ORIGINAL_COMMAND="$b" bash "$flt" --stanza=meanders --check-only
  assert_fail "block bad filter cli arg" \
    env SSH_ORIGINAL_COMMAND="pgbackrest --command=info ${rt}" \
    bash "$flt" --evil
}

test_remote_mode() {
  local r cfg
  r=$(mk_root remote)
  cfg="${r}/srv/data/meanders/config/pgbackrest/pgbackrest.conf"
  assert_fail "remote rejects unresolved placeholder" \
    run_s --root "$r" --mode remote
  assert_fail "remote rejects leading hyphen host" \
    run_s --root "$r" --mode remote --remote-host -oProxyCommand=id
  assert_fail "remote rejects dotdot host" \
    run_s --root "$r" --mode remote --remote-host bad..host
  assert_ok "remote provision" run_s --root "$r" --mode remote \
    --remote-host backup.lan --retention-full 8
  assert_ok "remote verify" run_s --root "$r" --mode remote \
    --remote-host backup.lan --retention-full 8 --verify
  assert_fail "local verify rejects remote conf" \
    run_s --root "$r" --mode local --retention-full 8 --verify
  assert_fail "remote verify catches wrong host" run_s --root "$r" \
    --mode remote --remote-host other.lan --retention-full 8 --verify
  assert_fail "remote verify catches wrong retention" run_s --root "$r" \
    --mode remote --remote-host backup.lan --retention-full 4 --verify
  if grep -qxF "repo1-host=backup.lan" "$cfg" \
    && grep -qxF "expire-auto=n" "$cfg"; then ok
  else bad "missing remote conf directives"; fi
}

test_verify_drift_conf() {
  local r base cfg sdir
  r=$(mk_root drift); base="${r}/srv/data/meanders"
  cfg="${base}/config/pgbackrest/pgbackrest.conf"; sdir="${base}/backups/ssh"
  run_s --root "$r" >/dev/null
  chmod 0755 "${base}/config"
  assert_fail "drift: config 0755" run_s --root "$r" --verify
  chmod 0751 "${base}/config"
  chmod 0755 "${base}/wal-spool"
  assert_fail "drift: wal-spool 0755" run_s --root "$r" --verify
  chmod 0750 "${base}/wal-spool"
  chmod 0644 "${sdir}/id_ed25519"
  assert_fail "drift: id_ed25519 0644" run_s --root "$r" --verify
  chmod 0600 "${sdir}/id_ed25519"
  printf '  cipher-pass = leaked\n' >> "$cfg"
  assert_fail "drift: whitespace cipher-pass" run_s --root "$r" --verify
  sed -i '/cipher-pass/d' "$cfg"
  printf 'expire-auto = y\n' >> "$cfg"
  assert_fail "drift: duplicate overriding expire-auto=y" \
    run_s --root "$r" --verify
  sed -i '/expire-auto = y/d' "$cfg"
}

test_verify_drift_ssh() {
  local r="${WORK}/drift" base sdir k2
  base="${r}/srv/data/meanders"; sdir="${base}/backups/ssh"
  printf 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMock extra\n' \
    >> "${sdir}/authorized_keys.template"
  assert_fail "drift: appended second line in template" \
    run_s --root "$r" --verify
  run_s --root "$r" >/dev/null
  k2="${WORK}/k2"
  ssh-keygen -q -t ed25519 -N "" -f "$k2" < /dev/null
  cp "${k2}.pub" "${sdir}/id_ed25519.pub"
  local out
  out=$(run_s --root "$r" --verify 2>&1 || true)
  if printf '%s\n' "$out" | grep -qF "mismatched Ed25519 keypair"; then ok
  else bad "drift: did not report mismatched Ed25519 keypair"; fi
  rm -f "${sdir}/id_ed25519.pub"
  run_s --root "$r" >/dev/null
  sed -i 's/\*) printf/--expire-auto=y) ;;\n    \*) printf/' \
    "${sdir}/pgbackrest-ssh-filter.sh"
  assert_fail "drift: tampered ssh filter allowing --expire-auto=y" \
    run_s --root "$r" --verify
  run_s --root "$r" >/dev/null
  rmdir "${base}/offline-cache/sigstore-tuf"
  assert_fail "drift: missing sigstore-tuf" run_s --root "$r" --verify
}

test_symlinks_and_args() {
  local r base out
  r=$(mk_root sym); base="${r}/srv/data/meanders"
  mkdir -p "${base}/real/pgbackrest"
  chmod 0750 "${base}/real" "${base}/real/pgbackrest"
  ln -s "${base}/real" "${base}/backups"
  assert_fail "provision rejects ancestor symlink" run_s --root "$r"
  out=$(run_s --root "$r" --verify 2>&1 || true)
  if printf '%s\n' "$out" | grep -qF "symlink disallowed"; then ok
  else bad "verify did not report ancestor symlink disallowed"; fi
  rm -f "${base}/backups"
  assert_fail "unknown option" bash "$SCRIPT" --bogus
  assert_fail "bad mode" bash "$SCRIPT" --root "$r" --mode ftp
  assert_fail "retention 0" bash "$SCRIPT" --root "$r" --retention-full 0
  assert_fail "retention 53" bash "$SCRIPT" --root "$r" --retention-full 53
  assert_fail "bad owner" bash "$SCRIPT" --root "$r" --owner 'Bad User'
  assert_fail "bad group" bash "$SCRIPT" --root "$r" --group '1bad'
  out=$(bash "$SCRIPT" --root / --dry-run 2>&1 || true)
  if printf '%s\n' "$out" | grep -qF -- "--root cannot be /"; then ok
  else bad "root slash missing error"; fi
  assert_fail "double slash data root" \
    env MEANDERS_DATA_ROOT="/srv/data//meanders" bash "$SCRIPT" --root "$r"
  assert_fail "dotdot data root" \
    env MEANDERS_DATA_ROOT="/srv/data/../etc" bash "$SCRIPT" --root "$r"
  out=$(env MEANDERS_DATA_ROOT="/etc/meanders" \
    bash "$SCRIPT" --dry-run 2>&1 || true)
  if printf '%s\n' "$out" | grep -qF "DATA_ROOT cannot be on OS drive"; then ok
  else bad "os drive /etc missing prefix error"; fi
}

mk_stat_shim() {
  local dir="${WORK}/$1" dev_data=$2 real_stat
  real_stat=$(command -v stat)
  mkdir -p "$dir"
  cat > "${dir}/stat" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = "-c" ] && [ "\${2:-}" = "%d" ]; then
  case "\${3:-}" in
    /) printf '1\n'; exit 0 ;;
    /srv/data|/srv/data/*) printf '%s\n' "${dev_data}"; exit 0 ;;
  esac
fi
exec "${real_stat}" "\$@"
EOF
  chmod 0755 "${dir}/stat"
  printf '%s' "$dir"
}

test_os_drive_and_privs() {
  local s_same s_diff out bad_os="/t""mp/evil"
  s_same=$(mk_stat_shim shim-same 1)
  s_diff=$(mk_stat_shim shim-diff 2)
  out=$(env PATH="${s_same}:${PATH}" MEANDERS_DATA_ROOT="/srv/data/meanders" \
    bash "$SCRIPT" --dry-run 2>&1 || true)
  if printf '%s\n' "$out" \
    | grep -qF "DATA_ROOT resolves to OS root device"; then
    ok
  else bad "same-device check missing error"; fi
  out=$(env PATH="${s_diff}:${PATH}" MEANDERS_DATA_ROOT="/srv/data/meanders" \
    MEANDERS_TMPDIR="$bad_os" bash "$SCRIPT" --dry-run 2>&1 || true)
  if printf '%s\n' "$out" | grep -qF "TMPDIR outside DATA_ROOT"; then ok
  else bad "os drive tmpdir missing error"; fi
  out=$(env PATH="${s_diff}:${PATH}" MEANDERS_DATA_ROOT="/srv/data/meanders" \
    bash "$SCRIPT" 2>&1 || true)
  if printf '%s\n' "$out" | grep -qF "ERR  run as root"; then ok
  else bad "non-root live missing ERR run as root"; fi
}

test_dry_run_and_norm
test_local_modes
test_local_idempotency
test_ssh_filter_allow
test_ssh_filter_block_1
test_ssh_filter_block_2
test_remote_mode
test_verify_drift_conf
test_verify_drift_ssh
test_symlinks_and_args
test_os_drive_and_privs

printf 'test-backup-layout: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
