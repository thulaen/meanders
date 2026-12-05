#!/usr/bin/env bash
# Deterministic shell mutation harness for setup-ups.sh (ADR-0098).
# Fails below 90 percent killed.
# REQ: REQ-04-076
# REQ: REQ-14-081
# REQ: REQ-33-005
set -u
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-ups.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT

killed=0 survived=0 total=0

mut() {
  local id=$1 expr=$2 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${HOST_DIR}/setup-ups.sh" "${d}/setup-ups.sh"
  cp "${HERE}/test-ups.sh" "${d}/tests/test-ups.sh"
  f="${d}/setup-ups.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1)); rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-ups.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"; survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"; killed=$((killed + 1))
  fi
  rm -rf "$d"
}

# shellcheck disable=SC2016
{
mut M01 's/\[\[ \$DATA_ROOT =~ \$re \]\]/true/'
mut M02 's/\*\.\.\*/__never__/'
mut M03 's/"\$DATA_ROOT"\|"\$DATA_ROOT"\/\*/\*/'
m04='s/chk_int STOP_SEC "\$STOP_SEC" 10 120/'
m04+='chk_int STOP_SEC "$STOP_SEC" 1 999/'
mut M04 "$m04"
mut M05 's/\[ \$\(\(10#\$TEMP_CRIT\)\) -gt \$\(\(10#\$TEMP_WARN\)\) \]/true/'
mut M06 's/\[ \$\(\(10#\$INODE_CRIT\)\) -gt \$\(\(10#\$INODE_WARN\)\) \]/true/'
mut M07 's/\[ "\$DRY_RUN" -eq 1 \] && \{ dry "write/false \&\& { dry "write/'
m08='s/\[\[ \$p =~ \^\[A-Za-z0-9\._-\]\{8,\}\$ \]\] \|\| die/true || die/'
mut M08 "$m08"
mut M09 's/if \[ -f "\$uf" \]; then/if false; then/'
m10='s/if \[ "\$SIM" -eq 1 \] \|\| \[ "\$DRY" -eq 1 \]; then/if false; then/'
mut M10 "$m10"
mut M11 's/stop -t "\$TIMEOUT" worker/ps worker/'
mut M12 's/down --timeout "\$TIMEOUT"/down -v --timeout "$TIMEOUT"/'
mut M13 's/sync \|\| true/true/'
mut M14 's/LISTEN 127\.0\.0\.1 3493/LISTEN 0.0.0.0 3493/'
m15='s/write_file "\$\{d\}\/upsmon\.conf" 0640/'
m15+='write_file "${d}\/upsmon.conf" 0644/'
mut M15 "$m15"
m16="s/'NOTIFYFLAG LOWBATT SYSLOG\+WALL\+EXEC'/'NOTIFYFLAG LOWBATT IGNORE'/"
mut M16 "$m16"
mut M17 's/exit 99/exit 0/'
mut M18 's/\[ "\$m" = "640" \] \|\| \[ "\$m" = "600" \]/true/'
mut M19 's/! grep -qE .docker compose\.\*down\.\*\(-v\|--volumes\)./true/'
mut M20 's/if \[ "\$raw" -ge "\$cmc" \]; then/if false; then/'
mut M21 's/elif \[ "\$raw" -ge "\$wmc" \]; then/elif false; then/'
mut M22 's/if \[ "\$found" -eq 0 \]; then/if false; then/'
m23='s/if \[ \$\(\(10#\$pct\)\) -ge \$\(\(10#\$INODE_CRIT\)\) \]; then/'
m23+='if false; then/'
mut M23 "$m23"
m24='s/elif \[ \$\(\(10#\$pct\)\) -ge \$\(\(10#\$INODE_WARN\)\) \]; then/'
m24+='elif false; then/'
mut M24 "$m24"
mut M25 's/! \[\[ \$tot =~ \^\[1-9\]\[0-9\]\*\$ \]\]/false/'
}

score=$((killed * 100 / total))
printf 'mutate-ups: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
