#!/usr/bin/env bash
# Deterministic shell mutation harness for tools/ci/ (ADR-0095, ADR-0098,
# ADR-0104). Fails if kill score < 90 percent (gates.mutation.min_score).
# Usage: tools/hooks/tests/mutate-spot-gate.sh [--target <rel-path>]
# REQ: REQ-04-078
# REQ: REQ-04-079
# REQ: REQ-15-123
# REQ: REQ-15-124
# REQ: REQ-20-029
# REQ: REQ-23-095
# REQ: REQ-23-096
# REQ: REQ-29-021
# REQ: REQ-29-022
# REQ: REQ-29-024
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
tmp=${TMPDIR:-$root/../tmp}
mkdir -p "$tmp" || {
  echo "mutate-spot-gate: cannot create tmp dir" >&2; exit 2
}
work=$(mktemp -d "$tmp/mutate-spot.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT

filter=""
while [ $# -gt 0 ]; do
  case "$1" in
    --target)
      [ $# -ge 2 ] || { echo "mutate-spot-gate: missing --target" >&2; exit 2; }
      filter=$2; shift 2 ;;
    *) echo "usage: mutate-spot-gate.sh [--target <rel-path>]" >&2; exit 2 ;;
  esac
done

copy_tree() {
  local d=$1
  mkdir -p "$d/tools/ci" "$d/tools/hooks/tests"
  cp -R "$root/tools/ci/." "$d/tools/ci/"
  cp "$root/tools/hooks/check-heavy-gate.sh" "$d/tools/hooks/"
  cp "$root/tools/hooks/tests/clean-env.sh" "$d/tools/hooks/tests/"
  cp "$root/tools/hooks/tests/test-spot-gate.sh" "$d/tools/hooks/tests/"
  cp "$root/tools/hooks/tests/test-spot-gate-helpers.sh" \
    "$d/tools/hooks/tests/"
}

MUT_LIST=()
add_mut() { MUT_LIST+=("$1|$2|$3"); }

run_one_mut() {
  local id=$1 target=$2 expr=$3 d="$work/$1" f="$work/$1/$2"
  copy_tree "$d"
  if [ ! -f "$f" ]; then
    printf 'ERR %s missing %s\n' "$id" "$target" > "$work/res-$id"
    return 0
  fi
  cp "$f" "$f.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "$f.orig" "$f"; then
    printf 'SURVIVED %s (no-op on %s)\n' "$id" "$target" > "$work/res-$id"
    rm -rf "$d"; return 0
  fi
  rm -f "$f.orig"
  if "$d/tools/hooks/tests/test-spot-gate.sh" >/dev/null 2>&1 \
    && "$d/tools/hooks/tests/test-spot-gate-helpers.sh" >/dev/null 2>&1
  then
    printf 'SURVIVED %s (%s)\n' "$id" "$target" > "$work/res-$id"
  else
    printf 'KILLED   %s (%s)\n' "$id" "$target" > "$work/res-$id"
  fi
  rm -rf "$d"
}

register_mutations() {
  local r="tools/ci/run-spot-gate.sh" p="tools/ci/spot-gate-report.sh"
  local s="tools/ci/spot-gate-spend.sh"
  add_mut M01 "$r" 's/"\$SHARD_COUNT" -le 6/"$SHARD_COUNT" -le 99/'
  add_mut M02 "$s" 's/"\$cents" -ge 4500/"$cents" -ge 9900/'
  add_mut M03 "$s" 's/"\$cents" -ge 3500/"$cents" -ge 9900/'
  add_mut M04 "$s" 's/"\$allow_fb" -eq 1/"$allow_fb" -eq 9/'
  add_mut M05 "$r" 's/"\$pct" -lt 80/"$pct" -lt 99/'
  add_mut M06 "$r" 's/action="stop"/action="describe"/'
  add_mut M07 "$r" 's/action="delete"/action="stop"/'
  add_mut M08 "$r" 's/--provisioning-model=SPOT/--provisioning-model=STANDARD/'
  add_mut M09 "$r" 's/--boot-disk-auto-delete/--no-boot-disk-auto-delete/'
  add_mut M10 "$r" 's/--max-run-duration=10m/--max-run-duration=90m/'
  add_mut M11 "$r" 's/"\$rc" -eq 124/"$rc" -eq 999/'
  add_mut M12 "$r" 's/"\$el" -gt "\$WARN_SECS"/"$el" -gt 99999/'
  add_mut M13 "$r" 's/\[ "\$has_budget" -eq 1 \] && return 5/return 1/'
  add_mut M14 "$r" 's/\[ -n "\$GCP_PROJECT" \]/true/'
  add_mut M15 "$s" 's/base_disk_eur: 8\.00/base_disk_eur: 0.00/'
  add_mut M16 "$r" "s/trap 'on_signal 143' TERM/trap 'true' TERM/"
  add_mut M17 "$p" 's/\[ -f "\$f" \] && \[ -r "\$f" \]/true/'
  add_mut M18 "$p" 's/\[REDACTED_TOKEN\]/LEAK_TOKEN/'
  add_mut M19 "$p" 's/s = repl\(s, terms\[i\], "\[REDACTED\]"\)/s = s/'
  add_mut M20 "$p" \
    's/s = repl\(s, tolower\(proj\), "\[REDACTED_PROJECT\]"\)/s = s/'
  add_mut M21 "$p" 's/"\$CURL_BIN"/true/'
  add_mut M22 "$p" 's/cat "\$tmp" >> "\$sf"/true/'
  add_mut M23 "$p" 's/if \[ -n "\$ex" \]/if false/'
  add_mut M24 "$p" 's/open_faults: \$cnt/open_faults: 1/'
  add_mut M25 "$p" 's/write_status_atomic "FAIL"/write_status_atomic "PASS"/'
  add_mut M26 "$s" 's/flock -x 9/true/'
  add_mut M27 "$r" 's/SECS:-300/SECS:-900/'
  add_mut M28 "$r" 's/SECS:-180/SECS:-120/'
  add_mut M29 "$r" 's/\.mods <= \$m/true/'
}

run_all_muts() {
  local entry id target expr killed=0 survived=0 total=0 line
  local max_jobs=${MEANDERS_MUTATE_JOBS:-4}
  local -a pids=()
  for entry in "${MUT_LIST[@]}"; do
    IFS='|' read -r id target expr <<< "$entry"
    [ -n "$filter" ] && [ "$filter" != "$target" ] && continue
    total=$((total + 1))
    run_one_mut "$id" "$target" "$expr" &
    pids+=("$!")
    if [ "${#pids[@]}" -ge "$max_jobs" ]; then
      wait "${pids[0]}" || true
      pids=("${pids[@]:1}")
    fi
  done
  for p in "${pids[@]}"; do wait "$p" || true; done
  if [ "$total" -eq 0 ]; then
    echo "mutate-spot-gate: no mutants matched '$filter'" >&2; exit 2
  fi
  for entry in "${MUT_LIST[@]}"; do
    IFS='|' read -r id target _ <<< "$entry"
    [ -n "$filter" ] && [ "$filter" != "$target" ] && continue
    line=$(cat "$work/res-$id")
    printf '%s\n' "$line"
    case "$line" in
      KILLED*) killed=$((killed + 1)) ;;
      *) survived=$((survived + 1)) ;;
    esac
  done
  local score=$((killed * 100 / total))
  printf 'mutate-spot-gate: %s/%s killed (%s%%), %s survived (min 90%%)\n' \
    "$killed" "$total" "$score" "$survived"
  [ $((killed * 100)) -ge $((90 * total)) ]
}

register_mutations
run_all_muts
