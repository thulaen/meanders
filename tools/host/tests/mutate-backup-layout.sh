#!/usr/bin/env bash
# Deterministic shell mutation harness for setup-backup-layout.sh and
# pgbackrest-ssh-filter.sh (B0.5-15). Fails below 90 percent (ADR-0098).
# REQ: REQ-04-034
# REQ: REQ-04-075
# REQ: REQ-04-077
# REQ: REQ-14-066
set -u
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-bkl.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT
mkdir -p "${WORK}/res"

if ! bash "${HERE}/test-backup-layout.sh" >/dev/null 2>&1; then
  printf 'mutate-backup-layout: ERR baseline test failed\n' >&2
  exit 1
fi

JOBS=6 total=0 running=0
IDS=()

run_one() {
  local idx=$1 id=$2 target=$3 expr=$4 d f out="${WORK}/res/${1}"
  d="${WORK}/m${idx}"
  mkdir -p "${d}/tests"
  cp "${HOST_DIR}/setup-backup-layout.sh" "${d}/setup-backup-layout.sh"
  cp "${HOST_DIR}/pgbackrest-ssh-filter.sh" "${d}/pgbackrest-ssh-filter.sh"
  cp "${HERE}/test-backup-layout.sh" "${d}/tests/test-backup-layout.sh"
  f="${d}/${target}"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id" > "$out"
    rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-backup-layout.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id" > "$out"
  else
    printf 'KILLED   %s\n' "$id" > "$out"
  fi
  rm -rf "$d"
}

mut() {
  local id=$1 target=$2 expr=$3
  total=$((total + 1))
  IDS+=("$total")
  run_one "$total" "$id" "$target" "$expr" &
  running=$((running + 1))
  if [ "$running" -ge "$JOBS" ]; then
    wait -n || true
    running=$((running - 1))
  fi
}

S=setup-backup-layout.sh
F=pgbackrest-ssh-filter.sh
# shellcheck disable=SC2016
{
mut M01 "$S" 's/\[ "\$ROOT" != "\/" \]/true/'
mut M02 "$S" 's/\*\.\.\*\|\*\/\/\*/__never__/'
mut M03 "$S" 's/die "DATA_ROOT cannot be on OS drive/ok "DATA_ROOT ok/'
mut M04 "$S" 's/die "TMPDIR outside DATA_ROOT/ok "TMPDIR ok/'
mut M05 "$S" 's/local\|remote/*/'
mut M06 "$S" 's/die "--mode remote requires concrete/ok "remote ok/'
mut M07 "$S" 's/\[\[ \$h =~ \$h_re \]\]/true/'
mut M08 "$S" 's/\[ "\$RET_FULL" -lt 1 \]/false/'
mut M09 "$S" 's/\[ "\$RET_FULL" -gt 52 \]/false/'
mut M10 "$S" 's/\[\[ \$BK_OWNER =~ \$id_re \]\]/true/'
mut M11 "$S" 's/\[\[ \$BK_GROUP =~ \$id_re \]\]/true/'
mut M12 "$S" 's/die "run as root/ok "run as root/'
mut M13 "$S" 's/die "refusing symlink/ok "refusing symlink/'
m14='s/ensure_dir "\$\{base\}\/config" 0751/'
m14+='ensure_dir "${base}\/config" 0755/'
mut M14 "$S" "$m14"
mut M15 "$S" 's/ensure_dir "\$sdir" 0700/ensure_dir "$sdir" 0755/'
mut M16 "$S" 's/chmod 0600 "\$key"/chmod 0644 "$key"/'
mut M17 "$S" 's/expire-auto=n/expire-auto=y/'
mut M18 "$S" 's/repo1-retention-full-type=count/repo1-retention-full-type=time/'
mut M19 "$S" 's/repo1-cipher-type=aes-256-cbc/repo1-cipher-type=none/'
mut M20 "$S" 's/if \[ "\$MODE" = "remote" \]; then/if false; then/'
m21='s/if \[ "\$DRY_RUN" -eq 1 \]; then dry "write/'
m21+='if false; then dry "write/'
mut M21 "$S" "$m21"
mut M22 "$S" 's/if \[ ! -f "\$key" \]; then/if true; then/'
mut M23 "$S" 's/no-pty,no-user-rc/no-pty/'
mut M24 "$S" 's/fail "conf must not hardcode cipher-pass"/ok "pass ok"/'
mut M25 "$S" 's/fail "local mode must not set repo1-host"/ok "host ok"/'
mut M26 "$S" 's/if \(c == 1 && v == w\)/if (c >= 1)/'
mut M27 "$S" 's/\[ "\$der" = "\$pub_blob" \]/true/'
mut M28 "$S" 's/\[ "\$tdata" = "\$exp_line" \]/true/'
mut M29 "$S" 's/if ! no_symlink_tree "\$p"; then fail/if false; then fail/'
mut M30 "$S" 's/\/images \/sigstore-tuf \/manifests/\/images \/manifests/'
mut M31 "$F" 's/\[\[ \$cmd =~ \^\$\{tok\}\( \$\{tok\}\)\*\$ \]\]/true/'
mut M32 "$F" 's/\[ "\$\{args\[0\]:-\}" = "pgbackrest" \]/true/'
mut M33 "$F" 's/\[ "\$\{args\[\$\(\(n - 1\)\)\]\}" = "remote" \]/true/'
mut M34 "$F" 's/--remote-type=repo\) rt_ok=1/--remote-type=*) rt_ok=1/'
mut M35 "$F" 's/--command=backup/--command=backup|--command=expire/'
mut M36 "$F" 's/\[ "\$st_cnt" -eq 1 \]/\[ "$st_cnt" -ge 1 \]/'
mut M37 "$F" 's/\[ "\$rt_ok" -eq 1 \]/true/'
mut M38 "$F" 's/printf '\''blocked: disallowed arg/true #/'
}
wait

killed=0 survived=0
for idx in "${IDS[@]}"; do
  line=$(cat "${WORK}/res/${idx}")
  printf '%s\n' "$line"
  case "$line" in
    KILLED*) killed=$((killed + 1)) ;;
    *) survived=$((survived + 1)) ;;
  esac
done

score=$((killed * 100 / total))
printf 'mutate-backup-layout: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
