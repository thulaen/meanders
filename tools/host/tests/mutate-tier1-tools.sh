#!/usr/bin/env bash
# Deterministic shell mutation harness for tools/host/setup-tier1-tools.sh.
# Fails if mutation kill score is below 90 percent (ADR-0098).
# REQ: REQ-13-013
# REQ: REQ-15-074
# REQ: REQ-15-112
set -u
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-t1.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT

killed=0 survived=0 total=0

mut() {
  local id=$1 expr=$2 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${HOST_DIR}/setup-tier1-tools.sh" "${d}/setup-tier1-tools.sh"
  cp "${HERE}/test-tier1-tools.sh" "${d}/tests/test-tier1-tools.sh"
  f="${d}/setup-tier1-tools.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1)); rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-tier1-tools.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"; survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"; killed=$((killed + 1))
  fi
  rm -rf "$d"
}

# shellcheck disable=SC2016
{
mut M01 's/"\$pfx"\|"\$pfx"\/\*/\*/'
m02='s/realpath -m -- "\$1" 2>\/dev\/null \|\| '
m02+='readlink -m -- "\$1"/printf "%s" "$1"/'
mut M02 "$m02"
mut M03 's/\[\[ \$2 =~ \$re \]\]/true/'
m04='s/\[ "\$\(sha256sum "\$tmp" \| awk \x27\{print \$1\}\x27\)"'
m04+=' = "\$sha" \]/true/'
mut M04 "$m04"
mut M05 's/-perm -0002/-perm -9999/'
mut M06 's/cmp -s "\$a" <\(render_cfg "\$c"\)/true/'
mut M07 's/\^vale version \$\{vv\}\\\$/^vale version /'
mut M08 's/-name \x27\*\.yml\x27 -print -quit/-print -quit/'
mut M09 's/markdownlint-cli2 v\$\{mv\}\(\\\$\| \)/markdownlint-cli2 v/'
mut M10 's/\^lychee \$\{lv\}\(\\\$\| \)/^lychee /'
mut M11 's/\^v\?\$\{gv\}\\\$/^[0-9]/'
mut M12 's/"\$FAIL" -eq 0/"$FAIL" -ge 0/'
mut M13 's/"\$SKIP_PROFD" != "1"/"$SKIP_PROFD" != "9"/'
mut M14 's/\$0==b\{s=1;next\} \$0==e\{s=0;next\} !s\{print\}/{print}/'
mut M15 's/\*":\$\{MEANDERS_TIER1_BIN\}:"\*\)/never_match)/'
}

score=$((killed * 100 / total))
printf 'mutate-tier1-tools: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
