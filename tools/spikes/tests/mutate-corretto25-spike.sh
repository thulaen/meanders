#!/usr/bin/env bash
# Deterministic mutation harness for tools/spikes/corretto25-spike.sh (B0.5-09).
# Fails if mutation kill score is below 90 percent (ADR-0098).
# REQ: REQ-33-001
# REQ: REQ-33-002
set -u
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
DIR=$(cd "${HERE}/.." && pwd -P)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-c25.XXXXXX") || exit 2
trap 'rm -rf -- "$WORK"' EXIT
killed=0 survived=0 total=0

mut() {
  local id=$1 expr=$2 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${DIR}/corretto25-spike.sh" "${d}/corretto25-spike.sh"
  cp "${HERE}/test-corretto25-spike.sh" "${d}/tests/test-corretto25-spike.sh"
  f="${d}/corretto25-spike.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1)); rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-corretto25-spike.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"; survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"; killed=$((killed + 1))
  fi
  rm -rf "$d"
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
mut M09 's/\[ "\$CANON_ROOT" != "\/" \]/true/'
mut M10 's/\[\[ "\$CANON_ROOT" == "\$allow_c".*\]\]/true/'
mut M11 's/\[\[ "\$canon" == "\$\{CANON_ROOT\}\/"\* \]\]/true/'
mut M12 's/grep -q '\''Corretto'\''/true/'
mut M13 's/grep -qE '\''version "25.*'\''/grep -qE '\''version "[0-9]+"'\''/'
mut M14 's/\^Gradle 9\\.\[0-9\]\+/^Gradle [0-9]+/'
mut M15 's/find -H "\$HOME_GRADLE"/find "$HOME_GRADLE"/'
mut M16 's/JvmVendorSpec\.AMAZON/JvmVendorSpec.ORACLE/'
mut M17 's/--enable-preview/--disable-preview/g'
mut M18 's/jdk\.incubator\.vector/jdk.base/g'
mut M19 's/-Djava\.io\.tmpdir=/--bad-tmpdir=/g'
mut M20 's/auto-download=false/auto-download=true/'
mut M21 's/--no-daemon/--daemon/'
mut M22 's/--offline/--refresh-dependencies/'
mut M23 's/\[ "\$SNAP_BEFORE" = "\$after" \]/true/'
mut M24 's/\[ "\$rc" -eq 0 \]/true/'
mut M25 's/\[ "\$OUT_JAVA_PASS" = "true" \]/true/'
mut M26 's/\[ "\$OUT_SPEC" = "25" \]/true/'
mut M27 's/\^25\(\[\.\+\]\|\$\)/^[0-9]+/'
mut M28 's/grep -q '\''Amazon'\''/true/'
mut M29 's/\[\[ "\$tmp_c" == "\$\{CANON_ROOT\}\/"\* \]\]/true/'
mut M30 's/\[ -n "\$OUT_SPECIES" \]/true/'
mut M31 's/\*\[!0-9\]\*\|""\|0/never-match/'
mut M32 's/\(\(v \+ 0\) <= 1e-9\)/((v + 0) <= 1.0)/'
mut M33 's/d = \(v \+ 0\) \+ 7\.875/d = 0/'
mut M34 's/\[ "\$OUT_STRUCT_SUM" = "42" \]/true/'
mut M35 's/\[ "\$OUT_VTHREAD" = "true" \]/true/'
mut M36 's/\[\[ "\$REPORT_PATH" != -\* \]\]/true/'
mut M37 's/\[\[ "\$REPORT_PATH" != \*\/ \]\]/true/'
mut M38 's/\[ ! -d "\$REPORT_PATH" \]/true/'
mut M39 's/chmod 0644 "\$TMP_REPORT"/chmod 0600 "$TMP_REPORT"/'
mut M40 's/rm -rf -- "\$WORK_DIR"/true/'
mut M41 's/s=\$\{s\/\/\\"\/\\\\\\"\}/true/'
mut M42 's/s=\$\{s\/\/\$\x27\\t\x27\/ \}/true/'
mut M43 's/ssd_json="null"/ssd_json="true"/'
mut M44 's/\[ -n "\$\{HOME:-\}" \]/true/'
}

pct=$((killed * 100 / total))
printf 'mutate-corretto25-spike: %d/%d killed (%d%%), %d survived\n' \
  "$killed" "$total" "$pct" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
