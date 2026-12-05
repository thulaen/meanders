#!/usr/bin/env bash
# Deterministic shell mutation harness for tools/host/setup-toolchains.sh.
# Fails if mutation kill score is below 90 percent (ADR-0098).
# REQ: REQ-04-002
# REQ: REQ-33-001
# REQ: REQ-33-002
# REQ: REQ-33-005
set -u
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-tc.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT

killed=0
survived=0
total=0

mut() {
  local id=$1 expr=$2 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${HOST_DIR}/setup-toolchains.sh" "${d}/setup-toolchains.sh"
  cp "${HERE}/test-toolchains.sh" "${d}/tests/test-toolchains.sh"
  f="${d}/setup-toolchains.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1))
    rm -rf "$d"
    return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-toolchains.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"
    survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"
    killed=$((killed + 1))
  fi
  rm -rf "$d"
}

# shellcheck disable=SC2016
{
mut M01 's/"\$pfx"\|"\$pfx"\/\*/\*/'
m02='s/realpath -m -- "\$1" 2>\/dev\/null \|\| '
m02+='readlink -m -- "\$1"/printf "%s" "$1"/'
mut M02 "$m02"
mut M03 's/\[ "\$got" = "\$2" \]/true/'
mut M04 's/verify_env_file \|\| true/true/'
mut M05 's/grep -q \x27Corretto\x27/true/'
mut M06 's/version "25\\\./version "2[15]\\./'
mut M07 's/\^Gradle 9\\\./^Gradle [89]\\./'
mut M08 's/\^v24\\\./^v2[24]\\./'
mut M09 's/\^10\\\./^[19]/'
mut M10 's/\[\[ \$PNPM_ALLOWLIST =~ \$re \]\]/true/'
mut M11 's/ignore-scripts\[/NEVER_MATCH_IGNORE[/'
mut M12 's/length >= 1/length >= 0/'
mut M13 's/test\("\^[^"]+"\)/test("^.+$")/'
mut M14 's/"\$min" -lt 5/"$min" -lt 4/'
mut M15 's/\[\[ \$cfg =~ \$pre \]\]/true/'
mut M16 's/Composer version 2\\\./Composer version [12]\\./'
mut M17 's/\^dagger v\[0-9\]\+\\\./.*/'
mut M18 's/"\$FAIL_COUNT" -eq 0/"$FAIL_COUNT" -ge 0/'
mut M19 's/-perm -0002/-perm -9999/'
mut M20 's/\[\[ \$raw =~ \$re \]\]/true/'
mut M21 \
  's/cmp -s "\$ENV_FILE" <\(FORUM_PHP_VER="\$persisted" render_env\)/true/'
mut M22 's/JAVA_HOME="\$JAVA_HOME" //'
}

score=$((killed * 100 / total))
printf 'mutate-toolchains: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
