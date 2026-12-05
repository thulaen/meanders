#!/usr/bin/env bash
# Deterministic mutation harness for tools/spikes/cgroup-cap-spike.sh.
# Fails if mutation kill score is below 90 percent (ADR-0098).
# REQ: REQ-33-001
# REQ: REQ-34-001
# REQ: REQ-34-021
set -u
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
DIR=$(cd "${HERE}/.." && pwd -P)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-cg.XXXXXX") || exit 2
trap 'rm -rf -- "$WORK"' EXIT
MAX_JOBS=12
total=0

mkdir -p "${WORK}/base/tests"
cp "${DIR}/cgroup-cap-spike.sh" "${WORK}/base/cgroup-cap-spike.sh"
cp "${HERE}/test-cgroup-cap-spike.sh" \
  "${WORK}/base/tests/test-cgroup-cap-spike.sh"
if ! bash "${WORK}/base/tests/test-cgroup-cap-spike.sh" >/dev/null 2>&1; then
  printf 'mutate-cgroup-cap-spike: ERROR baseline failed in sandbox\n' >&2
  exit 2
fi
rm -rf "${WORK}/base"

run_mut() {
  local idx=$1 id=$2 expr=$3 d f out="${WORK}/r_${1}"
  d="${WORK}/m${idx}"
  mkdir -p "${d}/tests"
  cp "${DIR}/cgroup-cap-spike.sh" "${d}/cgroup-cap-spike.sh"
  cp "${HERE}/test-cgroup-cap-spike.sh" "${d}/tests/test-cgroup-cap-spike.sh"
  f="${d}/cgroup-cap-spike.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id" > "$out"
    rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if env SPIKE_TEST_FAILFAST=1 \
    bash "${d}/tests/test-cgroup-cap-spike.sh" >/dev/null 2>&1; then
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
mut M03 's/\[\[ "\$raw" == \/\* \]\]/true/'
mut M04 's/\[\[ "\$raw" != \*\.\.\* \]\]/true/'
mut M05 's/\[\[ "\$raw" != \*\/\/\* \]\]/true/'
mut M06 's/\[ "\$c" -ge 800 \]/true/'
mut M07 's/\[ "\$c" -le 6400 \]/true/'
mut M08 's/\[ "\$PROBE_MB" -ge 16 \]/true/'
mut M09 's/\[ "\$PROBE_MB" -le 256 \]/true/'
mut M10 's/\[ -L "\$ef" \]/false/'
mut M11 's/\[ -f "\$ef" \]/true/'
mut M12 's/\[ "\$ENV_SET" -eq 1 \]/false/'
mut M13 's/\[ "\$ALLOW_C" != "\/" \]/true/'
mut M14 's/\[\[ "\$CANON_ROOT" == "\$ALLOW_C".*\]\]/true/'
mut M15 's/\[\[ "\$tc" == "\$\{CANON_ROOT\}\/"\* \]\]/true/'
mut M16 's/\[ -f "\$SLICE_GUARD" \]/true/'
mut M17 's/\[\[ "\$CI_UID" =~ \^\[1-9\]\[0-9\]\*\$ \]\]/true/'
mut M18 's/\[\[ "\$v" =~ \^\[0-9\]\+\$ \]\]/true/'
mut M19 's/NR>1 && NF>0 && \$1 !~ \/\^\\\/dev\\\/zram\[0-9\]\+\$\//0/'
mut M20 's/\[ "\$fstype" = "cgroup2fs" \]/true/'
mut M21 's/\[ "\$SLICE_MEM_MAX" -le "\$CAP_BYTES" \]/true/'
mut M22 's/\[ "\$SLICE_SWAP_MAX" = "0" \]/true/'
mut M23 's/\[ "\$mmax" = "\$SLICE_MEM_MAX" \]/true/'
mut M24 's/\[ "\$smax" = "0" \]/true/'
mut M25 's/\[ "\$sc" = "0" \]/true/'
mut M26 's/\[ "\$sp" = "0" \]/true/'
mut M27 's/\[ "\$COMBINED_CUR_PRE" -le "\$CAP_BYTES" \]/true/'
mut M28 's/grep -qF "sum<=\$\{CAP_BYTES\}"/cat >\/dev\/null/'
mut M29 's/grep -q '\''OK   idle '\''/cat >\/dev\/null/'
mut M30 's/raw=\$\(cat "\$TMP_MARKERS"\)/raw="$out"/'
mut M31 's/\[ "\$kmm" = "\$mm" \]/true/'
mut M32 's/\[ "\$kms" = "0" \]/true/'
mut M33 's/\[ "\$kcm" = "\$cm" \]/true/'
mut M34 's/\[ "\$kcs" = "0" \]/true/'
mut M35 's/\[ "\$kcsc" = "0" \]/true/'
mut M36 's/SPIKE_ENV_FILE=""/SPIKE_ENV_FILE="$ENV_FILE"/'
mut M37 's/MEANDERS_CGROUP_PARENT="\$SLICE"//g'
mut M38 's/\[ "\$csw" = "0" \]/true/'
mut M39 's/\[ "\$sum" -le "\$CAP_BYTES" \]/true/'
mut M40 's/\[ "\$st" = "active" \]/true/'
mut M41 's/\[ "\$pid" -gt 1 \]/true/'
mut M42 's/\[ -n "\$out" \] \|\| die "No guarded/true || die "No guarded/'
mut M43 's/\[ -z "\$global" \]/true/'
mut M44 's/\[ -n "\$oom_l" \] \|\| die "No kernel/true || die "No kernel/'
mut M45 's/i<=1 \|\| \(b!="," && b!=":" && b!=" "\)/i==0/'
mut M46 's/\(c!="," && c!=""\)/0/'
mut M47 's/\[ "\$PROBE_RESULT" = "oom-kill" \]/true/'
mut M48 's/\[ "\$PROBE_RESULT" != "oom-kill" \]/false/'
mut M49 's/\[ "\$PROBE_SIG" = "9" \]/true/'
mut M50 's/\[ "\$PROBE_PEAK" -le "\$PROBE_BYTES" \]/true/'
mut M51 's/\[ "\$PROBE_SWAP_PEAK" = "0" \]/true/'
mut M52 's/\[ "\$oom_post" -gt "\$oom_pre" \]/true/'
mut M53 's/\[ "\$sw_cur" = "0" \]/true/'
mut M54 's/\[ "\$sw_peak" = "0" \]/true/'
mut M55 's/\[ "\$pre_svcs" = "\$post_svcs" \]/true/'
mut M56 's/\[ -z "\$fu" \]/true/'
mut M57 's/\[ "\$rc" -ne 0 \]/true/'
mut M58 's/\[ -x "\$NODE_BIN" \]/true/'
mut M59 's/chmod 0644 "\$TMP_REPORT"/chmod 0600 "$TMP_REPORT"/'
mut M60 's/\[0-9\]\{1,2\}/[0-9]+/'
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
printf 'mutate-cgroup-cap-spike: %d/%d killed (%d%%), %d survived\n' \
  "$killed" "$total" "$pct" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
