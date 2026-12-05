#!/usr/bin/env bash
# Deterministic shell mutation harness for setup-docker-cgroups.sh and
# meanders-ci-slice-guard.sh. Fails below 90 percent (ADR-0098).
# REQ: REQ-04-050
# REQ: REQ-04-076
# REQ: REQ-34-021
set -u
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-dcg.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT

killed=0 survived=0 total=0

mut() {
  local id=$1 target=$2 expr=$3 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${HOST_DIR}/setup-docker-cgroups.sh" "${d}/setup-docker-cgroups.sh"
  cp "${HOST_DIR}/meanders-ci-slice-guard.sh" "${d}/meanders-ci-slice-guard.sh"
  cp "${HERE}/test-docker-cgroups.sh" "${d}/tests/test-docker-cgroups.sh"
  f="${d}/${target}"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1)); rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-docker-cgroups.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"; survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"; killed=$((killed + 1))
  fi
  rm -rf "$d"
}

S=setup-docker-cgroups.sh
G=meanders-ci-slice-guard.sh
# shellcheck disable=SC2016
{
mut M01 "$S" 's/\[\[ \$DATA_ROOT =~ \$re \]\]/true/'
mut M02 "$S" 's/\*\.\.\*/__never__/'
mut M03 "$S" 's/"\$DATA_ROOT"\|"\$DATA_ROOT"\/\*/\*/'
m04='s/chk_int LOG_MB "\$LOG_MB" 10 200/chk_int LOG_MB "$LOG_MB" 1 999/'
mut M04 "$S" "$m04"
m05='s/chk_int LOG_FILES "\$LOG_FILES" 2 10/'
m05+='chk_int LOG_FILES "$LOG_FILES" 1 99/'
mut M05 "$S" "$m05"
m06='s/gb_to_cgb CAP_GB "\$CAP_GB" 800 6400/'
m06+='gb_to_cgb CAP_GB "$CAP_GB" 100 9999/'
mut M06 "$S" "$m06"
mut M07 "$S" 's/src=\$\(cat "\$cfg"\)/src="{}"/'
m08='s/data-root outside/data-root ok/; s/die "data-root ok/ok "data-root ok/'
mut M08 "$S" "$m08"
mut M09 "$S" 's/dockerd --validate --config-file "\$TMP_VAL"/true/'
mut M10 "$S" 's/Delegate=memory cpu pids/Delegate=cpu/'
mut M11 "$S" 's/MemorySwapMax=0/MemorySwapMax=1G/'
mut M12 "$S" 's/\[\[ "\$ctrl" == \*" \$\{c\} "\* \]\]/true/'
m13='s/if \[ "\$DRY_RUN" -eq 1 \]; then dry "write/'
m13+='if false; then dry "write/'
mut M13 "$S" "$m13"
mut M14 "$S" 's/\[ "\$cgv" = "2" \]/true/'
mut M15 "$S" 's/\$\{CGROUP_PARENT\}\.d/meanders.slice.d/'
mut M16 "$G" 's/\[\[ \$CI_UID =~ \^\[1-9\]\[0-9\]\*\$ \]\]/true/'
mut M17 "$G" 's/\[ ! -f "\$LEASE_FILE" \]/true/'
mut M18 "$G" 's/CAP_BYTES - CI_BYTES/CAP_BYTES/'
mut M19 "$G" 's/\[ \$\(\(me \+ ce\)\) -gt "\$CAP_BYTES" \]/false/'
mut M20 "$G" 's/\[ "\$M_BYTES" -ge 4294967296 \]/true/'
mut M21 "$G" 's/clear_ctrl "\$SLICE"/true/'
mut M22 "$G" 's/LEASE_HELD=1/LEASE_HELD=0/'
mut M23 "$G" 's/\[ "\$tot" -le "\$CAP_BYTES" \]/true/'
mut M24 "$G" 's/exec 9>&-/true/'
mut M25 "$G" 's/\[ "\$cur" != "\$lb" \]/false/'
}

score=$((killed * 100 / total))
printf 'mutate-docker-cgroups: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
