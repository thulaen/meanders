#!/usr/bin/env bash
# Deterministic mutation harness for setup-gradle-caps.sh.
# Fails below 90 percent (ADR-0098).
# REQ: REQ-15-113
# REQ: REQ-15-123
set -u
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-gcaps.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT
mkdir -p "${WORK}/res"

if ! bash "${HERE}/test-gradle-caps.sh" >/dev/null 2>&1; then
  printf 'mutate-gradle-caps: ERR baseline test failed\n' >&2
  exit 1
fi

JOBS=4 total=0 running=0
IDS=()

build_fixture() {
  local d=$1
  mkdir -p "${d}/host/tests"
  cp "${HOST_DIR}/setup-gradle-caps.sh" "${d}/host/"
  cp "${HOST_DIR}/memory-headroom.sh" "${d}/host/"
  cp "${HOST_DIR}/lib-write.sh" "${d}/host/"
  cp "${HERE}/test-gradle-caps.sh" "${d}/host/tests/"
}

run_one() {
  local idx=$1 id=$2 target=$3 expr=$4 d f out="${WORK}/res/${1}"
  d="${WORK}/m${idx}"
  build_fixture "$d"
  f="${d}/host/${target}"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id" > "$out"
    rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/host/tests/test-gradle-caps.sh" >/dev/null 2>&1; then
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

S=setup-gradle-caps.sh
# shellcheck disable=SC2016
{
mut C01 "$S" 's/--stack-mb "\$STACK_MB"/--stack-mb 0/'
mut C02 "$S" 's/mem_args=\(--mem-mb "\$MEM_MB"\)/mem_args=()/'
mut C03 "$S" 's/sub\(\/\\r\$\/, ""\)/true/'
mut C04 "$S" 's/!skip \{ print \}/{ }/'
mut C05 "$S" 's/\$0 == b \{ skip = 1; next \}/\$0 == b { next }/'
mut C06 "$S" 's/\[ ! -L "\$GUH" \] \|\| die/\[ true \] || die/'
mut C07 "$S" 's/\*\.\.\*\) die/__none__) die/'
mut C08 lib-write.sh 's/if \[ "\$dry" -eq 1 \]; then/if false; then/'
mut C09 "$S" 's/testForks=\$\{TESTS\}/testForks=\${PITEST}/'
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
printf 'mutate-gradle-caps: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
