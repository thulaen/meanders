#!/usr/bin/env bash
# Deterministic mutation harness for setup-gc-units.sh.
# Fails below 90 percent (ADR-0098).
# REQ: REQ-04-076
set -u
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-gc.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT
mkdir -p "${WORK}/res"

if ! bash "${HERE}/test-gc-units.sh" >/dev/null 2>&1; then
  printf 'mutate-gc-units: ERR baseline test failed\n' >&2
  exit 1
fi

JOBS=4 total=0 running=0
IDS=()

build_fixture() {
  local d=$1
  mkdir -p "${d}/host/tests" "${d}/ctl"
  cp "${HOST_DIR}/setup-gc-units.sh" "${d}/host/"
  cp "${HOST_DIR}/harden-os.sh" "${d}/host/"
  cp "${HOST_DIR}/lib-write.sh" "${d}/host/"
  cp "${HOST_DIR}/../ctl/meanders-ctl.sh" "${d}/ctl/"
  cp "${HERE}/test-gc-units.sh" "${d}/host/tests/"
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
  if bash "${d}/host/tests/test-gc-units.sh" >/dev/null 2>&1; then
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

S=setup-gc-units.sh
# shellcheck disable=SC2016
{
mut G01 "$S" "s/OnCalendar=Wed \\*-\\*-\\* 03:00:00/OnCalendar=daily/"
mut G02 "$S" "s/'Persistent=true' //"
mut G03 "$S" "s/'RandomizedDelaySec=1h' //"
mut G04 lib-write.sh 's/if \[ "\$dry" -eq 1 \]; then/if false; then/'
mut G05 lib-write.sh "s/printf 'unchanged %s/printf 'wrote %s/"
mut G06 "$S" 's/"RequiresMountsFor=\$\{DATA_ROOT\}" //'
mut G07 "$S" 's/Type=oneshot/Type=simple/'
mut G08 "$S" 's/exit 2/exit 0/g'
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
printf 'mutate-gc-units: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
