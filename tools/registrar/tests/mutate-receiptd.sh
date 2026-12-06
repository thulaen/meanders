#!/usr/bin/env bash
# Deterministic shell mutation harness for meanders-receiptd.sh (B0.5-06).
# Fails if mutation kill score is below 90 percent (ADR-0098).
# REQ: REQ-23-086
# REQ: REQ-23-092
# REQ: REQ-23-095
set -u
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd -P)
REG_DIR=$(cd "${HERE}/.." && pwd -P)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-rcptd.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT

killed=0 survived=0 total=0

mut() {
  local id=$1 target=$2 expr=$3 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${REG_DIR}/meanders-receiptd.sh" "${d}/meanders-receiptd.sh"
  cp "${REG_DIR}/meanders-receiptd.service" "${d}/meanders-receiptd.service"
  cp "${HERE}/test-receiptd.sh" "${d}/tests/test-receiptd.sh"
  f="${d}/${target}"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1)); rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-receiptd.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"; survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"; killed=$((killed + 1))
  fi
  rm -rf "$d"
}

S=meanders-receiptd.sh
# shellcheck disable=SC2016
{
mut M01 "$S" 's/&& \[\[ "\$1" != \*\.\.\* \]\]//'
mut M02 "$S" 's/valid_name\(\) \{.*/valid_name() { [ -n "$1" ]; }/'
mut M03 "$S" 's/valid_id\(\) \{.*/valid_id() { [ -n "$1" ]; }/'
mut M04 "$S" 's/valid_sha\(\) \{.*/valid_sha() { [ -n "$1" ]; }/'
mut M05 "$S" 's/\[\[ "\$1" =~ \$r \]\]/[ -n "$1" ]/'
mut M06 "$S" 's/\*\) return 1 ;;/\*) return 0 ;;/'
mut M07 "$S" 's/meanders\/review-receipts/meanders\/__never__/'
mut M08 "$S" 's/"\$DATA_ROOT"\/\*\) ;;/\*\) ;;/'
mut M09 "$S" 's/"\$DATA_ROOT"\|"\$DATA_ROOT"\/\*\) ;;/\*\) ;;/'
mut M10 "$S" 's/\[ "\$PEERCRED_REQ" = "0" \]/true/'
mut M11 "$S" 's/\[\[ "\$ulist" == \*",\$\{uid\},"\* \]\]/true/'
mut M12 "$S" 's/\[ "\$gs" -ne 1 \]/[ "$gs" -lt 1 ]/'
mut M13 "$S" 's/else return 1; fi/else :; fi/'
mut M14 "$S" 's/\[ ! -e "\$f" \] && \[ ! -L "\$f" \]/true/'
m15='s/chmod 0640 "\$tmpf"; mv "\$tmpf" "\$f"; trap - EXIT/'
m15+='chmod 0644 "$tmpf"; mv "$tmpf" "$f"; trap - EXIT/'
mut M15 "$S" "$m15"
mut M16 "$S" 's/\[ ! -L "\$lf" \]/true/'
m17='s/\[ "\$sk" = "adversarial" \] && \[ "\$sess" = "\$auth" \]/false/'
mut M17 "$S" "$m17"
mut M18 "$S" 's/! grep -qE "\^skill=\$\{sk\}\\\|" "\$f"/true/'
mut M19 "$S" 's/case "\$verd" in PASS\|FAIL\) ;;/case "$verd" in *) ;;/'
mut M20 "$S" 's/\[ "\$\{#raw\}" -gt 512 \]/[ "${#raw}" -gt 9999 ]/'
mut M21 "$S" 's/! \[\[ "\$raw" =~ \$re \]\]/false/'
mut M22 "$S" 's/\[ -L "\$STORE_DIR" \]/false/'
mut M23 "$S" 's/\[ \$\(\(8#\$smode & 7\)\) -eq 0 \]/true/'
mut M24 "$S" 's/mode=0660/mode=0666/'
mut M25 "$S" 's/"NoNewPrivileges=yes" //g'
mut M26 "$S" 's/\[ "\$\(stat -c .%u. "\$1".*/true/'
mut M27 "$S" 's/&& \[\[ "\$1" != \*\/\/\* \]\]//'
mut M28 "$S" 's/\[ -z "\$ROOT" \] \|\| hcmd=.*/:/'
mut M29 "$S" 's/jit-tests\|//'
}

pct=$((killed * 100 / total))
printf 'mutate-receiptd: %d/%d killed (%d%%), %d survived\n' \
  "$killed" "$total" "$pct" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
