#!/usr/bin/env bash
# Deterministic mutation harness for lib-write.sh (ADR-0098).
# REQ: REQ-04-076
set -u
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-libwrite.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT
mkdir -p "${WORK}/res"

if ! bash "${HERE}/test-lib-write.sh" >/dev/null 2>&1; then
  printf 'mutate-lib-write: ERR baseline test failed\n' >&2
  exit 1
fi

JOBS=4 total=0 running=0
IDS=()

run_one() {
  local idx=$1 id=$2 expr=$3 d f out="${WORK}/res/${1}"
  d="${WORK}/m${idx}"
  mkdir -p "${d}/tests"
  cp "${HOST_DIR}/lib-write.sh" "${d}/lib-write.sh"
  cp "${HERE}/test-lib-write.sh" "${d}/tests/test-lib-write.sh"
  f="${d}/lib-write.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id" > "$out"
    rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-lib-write.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id" > "$out"
  else
    printf 'KILLED   %s\n' "$id" > "$out"
  fi
  rm -rf "$d"
}

mut() {
  local id=$1 expr=$2
  total=$((total + 1))
  IDS+=("$total")
  run_one "$total" "$id" "$expr" &
  running=$((running + 1))
  if [ "$running" -ge "$JOBS" ]; then
    wait -n || true
    running=$((running - 1))
  fi
}

# shellcheck disable=SC2016
{
mut L01 's/if \[ "\$dry" -eq 1 \]; then/if false; then/'
mut L02 's/if \[ -f "\$dst" \] && printf .*; then/if false; then/'
mut L03 's/chmod "\$mode" "\$tmp"/chmod 0755 "$tmp"/'
mut L04 's/mkdir -p "\$\(dirname "\$dst"\)"/: /'
mut L05 's/printf .%s.n. "/printf %s "/'

mut L06 's/mv -f "\$tmp" "\$dst"/cp -f "$tmp" "$dst"/'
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
printf 'mutate-lib-write: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
