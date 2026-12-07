#!/usr/bin/env bash
# Deterministic shell mutation harness for tools/ci/ CodeBuild scripts
# (ADR-0095, ADR-0098, ADR-0107). Fails if kill score < 90 percent.
# Runs every mutant to completion (full defect-capture mode).
# Usage: tools/hooks/tests/mutate-codebuild-gate.sh [--target <rel-path>]
# REQ: REQ-04-078
# REQ: REQ-04-079
# REQ: REQ-04-080
# REQ: REQ-04-081
# REQ: REQ-15-123
# REQ: REQ-15-124
# REQ: REQ-20-029
# REQ: REQ-23-095
# REQ: REQ-23-096
# REQ: REQ-23-099
# REQ: REQ-29-021
# REQ: REQ-29-022
# REQ: REQ-29-024
# REQ: REQ-29-025
set -u
saved_jobs=${MEANDERS_MUTATE_JOBS:-}
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
[ -n "$saved_jobs" ] && export MEANDERS_MUTATE_JOBS="$saved_jobs"
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR
mkdir -p "$tmp" || {
  echo "mutate-codebuild-gate: cannot create tmp dir" >&2; exit 2
}
work=$(mktemp -d "$tmp/mutate-cb.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT

filter=""
while [ $# -gt 0 ]; do case "$1" in
  --target)
    [ $# -ge 2 ] || { echo "mutate-codebuild-gate: missing --target" >&2
      exit 2; }
    filter=$2; shift 2 ;;
  *) echo "usage: mutate-codebuild-gate.sh [--target <rel-path>]" >&2
    exit 2 ;;
esac; done

copy_tree() {
  local d=$1
  mkdir -p "$d/tools/ci" "$d/tools/hooks/tests"
  cp -R "$root/tools/ci/." "$d/tools/ci/"
  cp "$root/tools/hooks/check-heavy-gate.sh" "$d/tools/hooks/"
  cp "$root/tools/hooks/tests/clean-env.sh" "$d/tools/hooks/tests/"
  cp "$root/tools/hooks/tests/test-codebuild-gate.sh" "$d/tools/hooks/tests/"
  cp "$root/tools/hooks/tests/test-codebuild-helpers.sh" \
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
  if "$d/tools/hooks/tests/test-codebuild-gate.sh" >/dev/null 2>&1 \
    && "$d/tools/hooks/tests/test-codebuild-helpers.sh" >/dev/null 2>&1
  then
    printf 'SURVIVED %s (%s)\n' "$id" "$target" > "$work/res-$id"
  else
    printf 'KILLED   %s (%s)\n' "$id" "$target" > "$work/res-$id"
  fi
  rm -rf "$d"
}

register_helper_muts() {
  local p="tools/ci/codebuild-report.sh" s="tools/ci/codebuild-spend.sh"
  local u="tools/ci/codebuild-prune.sh"
  add_mut M01 "$s" 's/HARD_CUTOFF_EUR:-45/HARD_CUTOFF_EUR:-99/'
  add_mut M02 "$s" 's/SOFT_WARN_EUR:-35/SOFT_WARN_EUR:-44/'
  add_mut M03 "$s" 's/"\$fb" -eq 1/"$fb" -eq 9/'
  add_mut M04 "$s" 's/\(secs \+ 59\) \/ 60/secs \/ 60/'
  add_mut M05 "$s" 's/"\$sc" -lt "\$hc"/true/'
  add_mut M06 "$s" 's/LAMBDA_EUR_PER_SEC:-0\.0005/LAMBDA_EUR_PER_SEC:-0/'
  add_mut M07 "$u" 's/MAX_DAYS \* 86400/MAX_DAYS * 864000/'
  add_mut M08 "$u" 's/"\$total_kb" -gt "\$cap_kb"/"$total_kb" -gt 999999999/'
  add_mut M09 "$u" 's/\.\*\|\*\.tmp/NEVER_MATCH_ZZZ/'
  add_mut M10 "$u" 's/"\$DRY_RUN" -eq 1/"$DRY_RUN" -eq 9/'
  add_mut M11 "$u" 's/-k1,1n/-k1,1rn/'
  add_mut M12 "$p" 's/\[ -f "\$bl" \] && \[ -r "\$bl" \]/true/'
  add_mut M13 "$p" 's/\[REDACTED_ARN\]/LEAK_ARN/g'
  add_mut M14 "$p" 's/\[REDACTED_KEY\]/LEAK_KEY/g'
  add_mut M15 "$p" 's/\[REDACTED_S3\]/LEAK_S3/g'
  add_mut M16 "$p" 's/s=rep\(s, t\[i\], "\[REDACTED\]"\)/s=s/'
  add_mut M17 "$p" 's/if \[\[ "\$ex" =~ \^\[0-9\]\+\$ \]\]/if false/'
  add_mut M18 "$p" 's/write_status_atomic "FAIL"/write_status_atomic "PASS"/'
  add_mut M19 "$p" \
    's/STALL_TIMEOUT\|TIMED_OUT/BOGUS_CODE|STALL_TIMEOUT|TIMED_OUT/'
}

register_runner_muts() {
  local r="tools/ci/run-codebuild-gate.sh"
  add_mut M20 "$r" 's/WARN_SECS:-900/WARN_SECS:-180/'
  add_mut M21 "$r" 's/HARD_SECS:-1800/HARD_SECS:-300/'
  add_mut M22 "$r" 's/"\$cnt" -gt "\$MAX_MODS"/"$cnt" -gt 99/'
  add_mut M23 "$r" 's/COMPUTE="lambda"/COMPUTE="2xlarge"/'
  add_mut M24 "$r" 's/^[[:space:]]*cancel_superseded$/  true/'
  add_mut M25 "$r" 's/\$r==\$br or \$r==\$hr/$r!="NEVER_BRANCH"/g'
  add_mut M26 "$r" "s/trap 'on_signal 143' TERM/trap 'true' TERM/"
  add_mut M27 "$r" \
    's/HEAVY_LOCK_HELD:-0\}" = "1"/HEAVY_LOCK_HELD:-0}" = "9"/g'
  add_mut M28 "$r" 's/if flock -n 8;/if true;/'
  add_mut M29 "$r" 's/STALL_HIT=1/STALL_HIT=0/'
  add_mut M30 "$r" 's/"\$BUILD_STATUS" = "TIMED_OUT"/"$BUILD_STATUS" = "NEVER"/'
  add_mut M31 "$r" 's/"\$ELAPSED" -gt "\$HARD_SECS"/"$ELAPSED" -gt 999999/'
  add_mut M32 "$r" 's/"\$PRUNE_BIN" --dir "\$ART_DIR"/true/g'
  add_mut M33 "$r" 's/\[ -n "\$CMD" \] \|\| die/true || die/g'
  add_mut M34 "$r" 's/\[\[ "\$bid" != \*"\.\."\* \]\]/true/'
  add_mut M35 "$r" 's/buildspec-docs\.yml/buildspec.yml/'
  add_mut M36 "$r" 's/\[0-9a-f\]\{64\}/[0-9a-f]{40}/g'
  add_mut M37 "$r" 's/MEANDERS_HEAD_REF,value=/MEANDERS_DROP_REF,value=/'
  add_mut M38 "$r" 's/MEANDERS_PREV_SHA,value=/MEANDERS_DROP_PREV,value=/'
  add_mut M39 "$r" \
    's/\.error_code == "STALL_TIMEOUT"/.error_code != "STALL_TIMEOUT"/'
  add_mut M40 "$r" 's/Error while executing command:/NEVER_MATCH_CMD_ECHO:/'
  add_mut M41 "$r" 's/elif \[ -n "\$bs" \]; then/elif false; then/'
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
    echo "mutate-codebuild-gate: no mutants matched '$filter'" >&2; exit 2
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
  printf 'mutate-codebuild-gate: %s/%s killed (%s%%), %s survived (>=90%%)\n' \
    "$killed" "$total" "$score" "$survived"
  [ $((killed * 100)) -ge $((90 * total)) ]
}

register_helper_muts
register_runner_muts
run_all_muts
