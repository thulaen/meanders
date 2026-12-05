#!/usr/bin/env bash
# Deterministic shell mutation harness for harden-os.sh and verify-host.sh.
# Fails if mutation kill score is below 90 percent (ADR-0098).
# REQ: REQ-04-076
# REQ: REQ-33-005
# REQ: REQ-34-021
set -u
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-host.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT

killed=0 survived=0 total=0

mut() {
  local id=$1 target=$2 expr=$3 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${HOST_DIR}/harden-os.sh" "${d}/harden-os.sh"
  cp "${HOST_DIR}/verify-host.sh" "${d}/verify-host.sh"
  cp "${HERE}/test-harden-os.sh" "${d}/tests/test-harden-os.sh"
  f="${d}/${target}"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1)); rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-harden-os.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"; survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"; killed=$((killed + 1))
  fi
  rm -rf "$d"
}

# shellcheck disable=SC2016
{
mut M01 harden-os.sh 's/\[\[ \$DATA_ROOT =~ \$re \]\]/true/'
mut M02 harden-os.sh 's/\*\.\.\*/__never__/'
mut M03 harden-os.sh 's/"\$DATA_ROOT"\|"\$DATA_ROOT"\/\*/\*/'
m04='s/chk_int ZRAM_MB "\$ZRAM_MB" 1024 2048/'
m04+='chk_int ZRAM_MB "$ZRAM_MB" 1 99999/'
mut M04 harden-os.sh "$m04"
m05='s/chk_int CHRONY_SEC "\$CHRONY_SEC" 1 60/'
m05+='chk_int CHRONY_SEC "$CHRONY_SEC" 1 600/'
mut M05 harden-os.sh "$m05"
m06='s/chk_int MAX_MAP "\$MAX_MAP" 262144 0/chk_int MAX_MAP "$MAX_MAP" 1 0/'
mut M06 harden-os.sh "$m06"
mut M07 harden-os.sh 's/\[ -z "\$\(ls -A "\$tgt"\)" \]/true/'
mut M08 harden-os.sh 's/\[ "\$avail_b" -ge "\$need_b" \]/true/'
mut M09 harden-os.sh 's/MemorySwapMax=0/MemorySwapMax=1G/'
m10='s/\[ "\$DRY_RUN" -eq 1 \] && \{ dry "write/'
m10+='false && { dry "write/'
mut M10 harden-os.sh "$m10"
mut M11 verify-host.sh 's/\[ "\$sm" = "0" \]/true/'
mut M12 verify-host.sh 's/\[\[ "\$attrs" == \*i\* \]\]/true/'
mut M13 verify-host.sh 's/\[\[ ",\$\{opts\}," == \*",noatime,"\* \]\]/true/'
mut M14 verify-host.sh 's/\[ "\$disk" -eq 0 \]/true/'
m15='s/\[ "\$zsum" -ge "\$lo" \] && \[ "\$zsum" -le "\$hi" \]/true/'
mut M15 verify-host.sh "$m15"
mut M16 verify-host.sh 's/\[ "\$mm" -ge "\$MAP_MIN" \]/true/'
mut M17 verify-host.sh 's/\[ "\$ts" -le "\$CHRONY_MAX" \]/true/'
mut M18 verify-host.sh 's/\[ "\$diff" -le "\$RTC_DRIFT" \]/true/'
mut M19 verify-host.sh 's/\[ "\$eff" = '\''"false";'\'' \]/true/'
mut M20 verify-host.sh 's/\[ "\$FAIL" -eq 0 \]/[ "$FAIL" -ge 0 ]/'
}

score=$((killed * 100 / total))
printf 'mutate-harden-os: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
