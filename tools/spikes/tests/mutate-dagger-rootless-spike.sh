#!/usr/bin/env bash
# Deterministic mutation harness for tools/spikes/dagger-rootless-spike.sh.
# Fails if mutation kill score is below 90 percent (ADR-0098).
# REQ: REQ-18-011
# REQ: REQ-23-060
# REQ: REQ-33-001
set -u
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
DIR=$(cd "${HERE}/.." && pwd -P)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-dgr.XXXXXX") || exit 2
trap 'rm -rf -- "$WORK"' EXIT
MAX_JOBS=12
total=0

run_mut() {
  local idx=$1 id=$2 expr=$3 d f out="${WORK}/r_${1}"
  d="${WORK}/m${idx}"
  mkdir -p "${d}/tests"
  cp "${DIR}/dagger-rootless-spike.sh" "${d}/dagger-rootless-spike.sh"
  cp "${HERE}/test-dagger-rootless-spike.sh" \
    "${d}/tests/test-dagger-rootless-spike.sh"
  f="${d}/dagger-rootless-spike.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id" > "$out"
    rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-dagger-rootless-spike.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id" > "$out"
  else
    printf 'KILLED   %s\n' "$id" > "$out"
  fi
  rm -rf "$d"
}

mut() {
  total=$((total + 1))
  run_mut "$total" "$1" "$2" &
  while [ "$(jobs -rp | wc -l)" -ge "$MAX_JOBS" ]; do sleep 0.1; done
}

# shellcheck disable=SC2016
{
mut M01 's/\[ ! -L "\$p" \]/true/'
mut M02 's/do p=\$\{p%\/\}; done/do break; done/'
mut M03 's/\[ -L "\$ef" \]/false/'
mut M04 's/\[ -f "\$ef" \]/true/'
mut M05 's/\[ "\$ENV_SET" -eq 1 \]/false/'
mut M06 's/\[\[ "\$raw" == \/\* \]\]/true/'
mut M07 's/\[\[ "\$raw" != \*\.\.\* \]\]/true/'
mut M08 's/\[\[ "\$raw" != \*\/\/\* \]\]/true/'
mut M09 's/\[ "\$ALLOW_C" != "\/" \]/true/'
mut M10 's/\[\[ "\$CANON_ROOT" == "\$ALLOW_C".*\]\]/true/'
mut M11 's/\[\[ "\$r_canon" == "\$\{CANON_ROOT\}\/"\* \]\]/true/'
mut M12 's/\[\[ "\$s_canon" == "\$\{ROOTLESS_ROOT\}\/"\* \]\]/true/'
mut M13 's/\[ "\$s_canon" != "\$rf_c" \]/true/'
mut M14 's/\[\[ "\$canon" == "\$\{CANON_ROOT\}\/"\* \]\]/true/'
mut M15 's/\^dagger v0\\\.21\\\.\[0-9\]\+/\^dagger v[0-9.]+/'
mut M16 's/\[\[ "\$CI_UID" =~ \^\[1-9\]\[0-9\]\*\$ \]\]/true/'
mut M17 's/root\|sudo\|wheel\|docker\|lxd\|adm/root|sudo|wheel|lxd|adm/'
mut M18 's/root\|sudo\|wheel\|docker\|lxd\|adm/root|wheel|docker|lxd|adm/'
mut M19 's/\[\[ "\$hc" == "\$\{ROOTLESS_ROOT\}\/"\* \]\]/true/'
mut M20 's/find -H "\$p"/find "$p"/'
mut M21 's/\[ "\$rc" -ne 0 \]/true/'
mut M22 's/grep -qi '\''permission denied'\''/true/'
mut M23 's/grep -q '\''name=rootless'\''/true/'
mut M24 's/\[ "\$cg_ver" = "2" \]/true/'
mut M25 's/\[\[ "\$rc_dir" == "\$\{ROOTLESS_ROOT\}\/"\* \]\]/true/'
mut M26 's/\[ "\$CGROUP_DRIVER" = "systemd" \]/true/'
mut M27 's/\[\[ "\$cid" =~ \^\[0-9a-fA-F\]\{6,64\}\$ \]\]/true/'
m28='s/\[\[ "\$pid" =~ \^\[1-9\]\[0-9\]\*\$ \]\] && \[ "\$pid" -gt 1 \]/true/'
mut M28 "$m28"
mut M29 's/\[ "\$cgn" -eq 1 \]/true/'
mut M30 's/\)b=1/)b=0/'
mut M31 's/print \$2":"\$3":"\$4":"\$5/print $2":"$2":"$2":"$2/'
mut M32 's/\[\[ "\$OUT_MEM_MAX" =~ \^\[1-9\]\[0-9\]\*\$ \]\]/true/'
mut M33 's/\[ "\$OUT_SWAP_MAX" = "0" \]/true/'
mut M34 's/\[\[ "\$OUT_M_MEM" =~ \^\[1-9\]\[0-9\]\*\$ \]\]/true/'
mut M35 's/grep -q '\''DAGGER_ROOTLESS_OK'\''/true/'
mut M36 's/\[ "\$OUT_ENG_UID" = "\$exp_u" \]/true/'
m37='s/\^0::\/user\\\.slice\/user-\$\{CI_UID\}\\\.slice\//'
mut M37 "${m37}user-\${CI_UID}.slice/"
mut M38 's/\[ "\$OUT_ENG_MAP" = "0:\$\{CI_UID\}:1" \]/true/'
mut M39 's/\[\[ "\$mc" == "\$\{ROOTLESS_ROOT\}\/"\* \]\]/true/'
mut M40 's/\[ -z "\$\{OUT_ROOTFUL_PS\/\/ \/\}" \]/true/'
mut M41 's/\[ "\$SNAP_BEFORE" = "\$after" \]/true/'
mut M42 's/grep -q '\''OK   idle '\''/cat >\/dev\/null/'
mut M43 's/\[\[ "\$REPORT_PATH" != -\* \]\]/true/'
mut M44 's/\[\[ "\$REPORT_PATH" != \*\/ \]\]/true/'
mut M45 's/\[ ! -d "\$REPORT_PATH" \]/true/'
mut M46 's/chmod 0644 "\$TMP_REPORT"/chmod 0600 "$TMP_REPORT"/'
mut M47 's/ssd_json="null"/ssd_json="true"/'
mut M48 's/\[ -n "\$\{HOME:-\}" \]/true/'
m49='s/SNAP_BEFORE=\$\(snapshot_os_ssd\); check_dagger_version/'
mut M49 "${m49}check_dagger_version; SNAP_BEFORE=\$(snapshot_os_ssd)/"
mut M50 's/raw=\$\(cat "\$TMP_MARKERS"\)/raw="$out"/'
}

wait
killed=0 survived=0
for i in $(seq 1 "$total"); do
  line=$(cat "${WORK}/r_${i}")
  printf '%s\n' "$line"
  case "$line" in KILLED*) killed=$((killed + 1)) ;;
    *) survived=$((survived + 1)) ;; esac
done
pct=$((killed * 100 / total))
printf 'mutate-dagger-rootless-spike: %d/%d killed (%d%%), %d survived\n' \
  "$killed" "$total" "$pct" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
