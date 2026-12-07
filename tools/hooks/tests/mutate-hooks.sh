#!/usr/bin/env bash
# Deterministic shell mutation harness for tools/hooks/ (ADR-0095, ADR-0098).
# Runs targeted non-equivalent mutations in scratch repo copies on /srv/data
# and fails if the kill score falls below 90 percent (gates.mutation.min_score).
# Usage: tools/hooks/tests/mutate-hooks.sh [--target <rel-path>] [--jobs 1..72]
# REQ: REQ-13-059
# REQ: REQ-13-071
# REQ: REQ-15-019
# REQ: REQ-15-112
# REQ: REQ-17-068
# REQ: REQ-20-029
# REQ: REQ-23-092
# REQ: REQ-23-093
# REQ: REQ-23-094
# REQ: REQ-23-095
# REQ: REQ-23-096
# REQ: REQ-23-099
# REQ: REQ-29-024
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR

default_jobs() {
  local cpus=1 mem_kb=0
  if command -v nproc >/dev/null 2>&1; then
    cpus=$(nproc 2>/dev/null || echo 1)
  fi
  case "$cpus" in ''|0*|*[!0-9]*) cpus=1 ;; esac
  if [ -r /proc/meminfo ]; then
    mem_kb=$(awk '/^MemTotal:/ {print $2; exit}' /proc/meminfo 2>/dev/null)
  fi
  case "$mem_kb" in ''|*[!0-9]*) mem_kb=0 ;; esac
  if [ "$mem_kb" -gt 33554432 ]; then
    [ "$cpus" -gt 72 ] && cpus=72
    printf '%s\n' "$cpus"
  elif [ "$cpus" -gt 4 ]; then
    printf '4\n'
  else
    printf '%s\n' "$cpus"
  fi
}

filter=""
jobs=$(default_jobs)
parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --target)
        [ $# -ge 2 ] || { echo "mutate-hooks: missing --target" >&2; exit 2; }
        filter=$2; shift 2 ;;
      -j|--jobs)
        [ $# -ge 2 ] || { echo "mutate-hooks: missing $1" >&2; exit 2; }
        jobs=$2; shift 2 ;;
      --jobs=*)
        jobs=${1#--jobs=}; shift ;;
      *)
        echo "usage: mutate-hooks.sh [--target <path>] [--jobs 1..72]" >&2
        exit 2 ;;
    esac
  done
  if ! [[ "$jobs" =~ ^[1-9][0-9]*$ ]] || [ "$jobs" -gt 72 ]; then
    echo "mutate-hooks: --jobs must be 1..72 (got '$jobs')" >&2
    exit 2
  fi
}
parse_args "$@"

mkdir -p "$tmp" || { echo "mutate-hooks: cannot create tmp dir" >&2; exit 2; }
work=$(mktemp -d "$tmp/mutate-hooks.XXXXXX") || exit 2
active_pids=()
cleanup() { [ -n "${work:-}" ] && rm -rf "$work"; }
kill_tree() {
  local pid=$1 child
  for child in $(pgrep -P "$pid" 2>/dev/null || true); do
    kill_tree "$child"
  done
  kill -TERM "$pid" 2>/dev/null || true
}
on_sig() {
  local code=$1 p
  trap - INT TERM
  for p in "${active_pids[@]}"; do kill_tree "$p"; done
  wait 2>/dev/null || true
  cleanup
  exit "$code"
}
trap cleanup EXIT
trap 'on_sig 130' INT
trap 'on_sig 143' TERM
te_set_fixture_env "$work" || exit 2

copy_repo() { # DEST
  local d=$1
  mkdir -p "$d/tools" "$d/.claude" "$d/docs"
  cp -R "$root/tools/hooks" "$d/tools/hooks"
  cp -R "$root/.claude/skills" "$d/.claude/skills"
  cp "$root/lefthook.yml" "$d/"
}

killed=0; survived=0; total=0

run_mut() { # IDX ID TARGET SED_EXPR TEST_SCRIPT
  local idx=$1 id=$2 target=$3 expr=$4 tscript=$5
  local d="$work/m${idx}" f="$work/m${idx}/$target"
  local rcf="$work/m${idx}.rc" msgf="$work/m${idx}.msg"
  copy_repo "$d"
  if [ ! -f "$f" ]; then
    echo "mutate-hooks: missing target $target" >&2
    printf '2\n' > "$rcf"; rm -rf "$d"; return 2
  fi
  cp "$f" "$f.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "$f.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation on %s)\n' "$id" "$target" > "$msgf"
    printf '1\n' > "$rcf"; rm -rf "$d"; return 0
  fi
  rm -f "$f.orig"
  if "$d/tools/hooks/tests/$tscript" >/dev/null 2>&1; then
    printf 'SURVIVED %s (%s via %s)\n' "$id" "$target" "$tscript" > "$msgf"
    printf '1\n' > "$rcf"
  else
    printf 'KILLED   %s (%s via %s)\n' "$id" "$target" "$tscript" > "$msgf"
    printf '0\n' > "$rcf"
  fi
  rm -rf "$d"
}

reap_mut() {
  local p next=()
  for p in "${active_pids[@]}"; do
    if kill -0 "$p" 2>/dev/null; then
      next+=("$p")
    else
      wait "$p" 2>/dev/null || true
    fi
  done
  active_pids=("${next[@]}")
}

# mut ID TARGET SED_EXPR TEST_SCRIPT
mut() {
  local id=$1 target=$2 expr=$3 tscript=$4
  if [ -n "$filter" ] && [ "$filter" != "$target" ]; then return 0; fi
  total=$((total + 1))
  if [ "$jobs" -le 1 ]; then
    run_mut "$total" "$id" "$target" "$expr" "$tscript"
    return 0
  fi
  while [ "${#active_pids[@]}" -ge "$jobs" ]; do
    wait -n 2>/dev/null || true
    reap_mut
  done
  run_mut "$total" "$id" "$target" "$expr" "$tscript" &
  active_pids+=("$!")
}

mut M01 tools/hooks/check-commit-msg.sh \
  's/,jit-tests//' \
  test-review-receipt.sh
mut M02 tools/hooks/check-commit-msg.sh \
  's/-gt 72/-gt 999/' \
  test-r13-r14-hooks.sh
mut M03 tools/hooks/check-commit-msg.sh \
  's/if \[ -n "\$missing" \]/if [ -z "$missing" ]/' \
  test-r13-r14-hooks.sh
mut M04 tools/hooks/check-commit-msg.sh \
  's/skipped\*\)/never_match_skipped*)/' \
  test-r13-r14-hooks.sh
mut M05 tools/hooks/review-receipt.sh \
  's/maintainability adversarial/adversarial/' \
  test-review-receipt.sh
mut M06 tools/hooks/review-receipt.sh \
  's/0\.\[1-6\]\|0\.\[1-6\]\.0/9.[1-6]|9.[1-6].0/' \
  test-review-receipt.sh
mut M07 tools/hooks/review-receipt.sh \
  's/0\.\[1-6\]\|0\.\[1-6\]\.0/0.[1-7]|0.[1-7].0/' \
  test-review-receipt.sh
mut M08 tools/hooks/review-receipt.sh \
  's/\$\{ssess\[\$s\]\}" = "\$auth"/\${ssess[\$s]}" != "\$auth"/' \
  test-review-receipt.sh
mut M09 tools/hooks/readiness/common.sh \
  's/L\(\[1-9\]\|\[12\]\[0-9\]\|30\)/L([1-9]|1[0-9]|20)/' \
  test-r13-r14-hooks.sh
mut M10 tools/hooks/readiness/common.sh \
  's/M\(\[1-9\]\|1\[0-9\]\|20\)/M[1-5]/' \
  test-r13-r14-hooks.sh
mut M11 tools/hooks/readiness/common.sh \
  's/\|30\)/|31)/' \
  test-r13-r14-hooks.sh
mut M12 tools/hooks/readiness/common.sh \
  's/\|20\)\x27/|21)\x27/' \
  test-r13-r14-hooks.sh
mut M13 tools/hooks/check-staged.sh \
  's/300/999/' \
  test-r13-r14-hooks.sh
mut M14 tools/hooks/readiness/rules-r13.sh \
  's/"\$SRC" = commit/"$SRC" != nope/' \
  test-gate-080-hooks.sh
mut M15 tools/hooks/check-readiness.sh \
  's/--message\) \[ "\$ci_flag" -eq 0 \]/--message) [ "$ci_flag" -ge 0 ]/' \
  test-gate-080-hooks.sh
mut M16 tools/hooks/readiness/common.sh \
  's/compose\/\*\|contracts\/\*\|//' \
  test-gate-080-hooks.sh
mut M17 tools/hooks/review-receipt.sh \
  's/contracts\/\*\|//' \
  test-gate-080-hooks.sh
mut M18 tools/hooks/check-staged.sh \
  's/pipeline\/\*\.ts\) lim=400/pipeline\/*.ts) lim=300/' \
  test-gate-080-hooks.sh
mut M19 tools/hooks/readiness/rules-r14.sh \
  's/mdef\[key\] != f/mdef[key] == f/' \
  test-gate-080-hooks.sh
mut M20 tools/hooks/readiness/rules-r13.sh \
  's/\(90 \* \$ne\)/(50 * $ne)/' \
  test-gate-080-hooks.sh
mut M21 tools/hooks/readiness/rules-r13.sh \
  's/\.surviving_mutants\) != \$ne/.surviving_mutants) == $ne/' \
  test-gate-080-hooks.sh
mut M22 tools/hooks/readiness/rules-r13.sh \
  's/elif \$ne == 0 then/elif $ne == -99 then/' \
  test-gate-080-hooks.sh
mut M23 tools/hooks/check-heavy-gate.sh \
  's/\[ "\$req" = "1" \]/[ "$req" = "9" ]/' \
  test-heavy-gate.sh
mut M24 tools/hooks/check-heavy-gate.sh \
  's/\.open_faults == 0/.open_faults >= 0/' \
  test-heavy-gate.sh
mut M25 tools/hooks/check-heavy-gate.sh \
  's/\.unreviewed_findings == 0/.unreviewed_findings >= 0/' \
  test-heavy-gate.sh
mut M26 tools/hooks/check-heavy-gate.sh \
  's/-gt "\$now_ep"/-ge "$now_ep"/' \
  test-heavy-gate.sh
mut M27 tools/hooks/check-commit-msg.sh \
  's/"\$\{here\}\/check-heavy-gate\.sh"/true/' \
  test-heavy-gate.sh
mut M28 tools/hooks/check-staged.sh \
  's/"\$\{here\}\/check-privacy-encoding\.sh" --privacy-only/true/' \
  test-privacy-encoding.sh
mut M29 tools/hooks/check-privacy-encoding.sh \
  's/i < 4/i < 1/' \
  test-privacy-encoding.sh
mut M30 tools/hooks/check-privacy-encoding.sh \
  's/sh < 4/sh < 1/' \
  test-privacy-encoding.sh
mut M31 tools/hooks/check-privacy-encoding.sh \
  's/decEnt1\(decUrl1\(s\)\)/decUrl1(s)/' \
  test-privacy-encoding.sh
mut M32 tools/hooks/check-privacy-encoding.sh \
  's/url\.domainToUnicode\(m\) \|\| m/m/' \
  test-privacy-encoding.sh
mut M33 tools/hooks/check-privacy-encoding.sh \
  's/stripXml = \(s\) => .*/stripXml = (s) => s;/' \
  test-privacy-encoding.sh
mut M34 tools/hooks/check-privacy-encoding.sh \
  's/- st \+ 1 > 40/- st + 1 > 41/' \
  test-privacy-encoding.sh
mut M35 tools/hooks/check-privacy-encoding.sh \
  's/d > 40/d > 41/' \
  test-privacy-encoding.sh
mut M36 tools/hooks/check-privacy-encoding.sh \
  's/!f\.startsWith\(.reference\/.\)/true/' \
  test-privacy-encoding.sh
# shellcheck disable=SC2016
mut M37 tools/hooks/check-privacy-encoding.sh \
  's/"\$BL_REQ" = "1"/"$BL_REQ" = "9"/' \
  test-privacy-encoding.sh
mut M38 tools/hooks/check-privacy-encoding.sh \
  's/if \(!terms\.length\)/if (false)/' \
  test-privacy-encoding.sh
mut M39 tools/hooks/check-privacy-encoding.sh \
  's/fReal === blReal/false/' \
  test-privacy-encoding.sh
mut M40 tools/hooks/check-privacy-encoding.sh \
  's/--diff-filter=ACMR/--diff-filter=ACM/' \
  test-privacy-encoding.sh
mut M41 tools/hooks/check-privacy-encoding.sh \
  's/<!\\\[CDATA\\\[/<!\\[NEVER\\[/g' \
  test-privacy-encoding.sh
mut M42 tools/hooks/review-receipt.sh \
  's/jit-tests adversarial/adversarial/' \
  test-gate-0100-hooks.sh
mut M43 tools/hooks/review-receipt.sh \
  's/0\.\[7-9\]\|0\.\[7-9\]\.0/0.[7-8]|0.[7-8].0/' \
  test-gate-0100-hooks.sh
mut M44 tools/hooks/review-receipt.sh \
  's/0\.\[7-9\]\|0\.\[7-9\]\.0/9.[7-9]|9.[7-9].0/' \
  test-gate-0100-hooks.sh
mut M45 tools/hooks/review-receipt.sh \
  's/maintainability adversarial/jit-tests adversarial/' \
  test-gate-0100-hooks.sh
mut M46 tools/hooks/receipt-helpers.sh \
  's/-ge 2/-ge 1/' \
  test-gate-0100-hooks.sh
mut M47 tools/hooks/receipt-helpers.sh \
  's/0\.\[1-9\]\|0\.\[1-9\]\.0/*/' \
  test-gate-0100-hooks.sh
mut M48 tools/hooks/review-receipt.sh \
  's/"\$auth" "\$req"/"$auth" "$need"/' \
  test-gate-0100-hooks.sh
mut M49 tools/hooks/auto-sync-github.sh \
  's/= "0"/= "9"/' \
  test-auto-sync-github.sh
mut M50 tools/hooks/auto-sync-github.sh \
  's/\$\{MEANDERS_CI:-0\}" = "1"/${MEANDERS_CI:-0}" = "9"/' \
  test-auto-sync-github.sh
mut M51 tools/hooks/auto-sync-github.sh \
  's/-n "\$\{CODEBUILD_BUILD_ID:-\}"/-n ""/' \
  test-auto-sync-github.sh
mut M52 tools/hooks/auto-sync-github.sh \
  's/rebase-merge/rebase-never/' \
  test-auto-sync-github.sh
mut M53 tools/hooks/auto-sync-github.sh \
  's/= "main"/!= "never"/' \
  test-auto-sync-github.sh
mut M54 tools/hooks/auto-sync-github.sh \
  's/! git merge-base/false \&\& ! git merge-base/' \
  test-auto-sync-github.sh
mut M55 tools/hooks/auto-sync-github.sh \
  's/--follow-tags //g' \
  test-auto-sync-github.sh
mut M56 tools/hooks/auto-sync-github.sh \
  's/git push /git push --no-verify /g' \
  test-auto-sync-github.sh
mut M57 tools/hooks/auto-sync-github.sh \
  's/--stop/--version/' \
  test-auto-sync-github.sh
mut M58 tools/hooks/auto-sync-github.sh \
  's/"\$hg" < \/dev\/null/true/' \
  test-auto-sync-github.sh
mut M59 tools/hooks/auto-sync-github.sh \
  's/--atomic //g' \
  test-auto-sync-github.sh
mut M60 tools/hooks/auto-sync-github.sh \
  's/\[ -e "\$ir" \] \|\| \[ -L "\$ir" \]/[ -x "$ir" ]/' \
  test-auto-sync-github.sh

finish_mut() {
  local i rc
  wait
  if [ "$total" -eq 0 ]; then
    echo "mutate-hooks: no mutants matched filter '$filter'" >&2
    exit 2
  fi
  for ((i = 1; i <= total; i++)); do
    cat "$work/m${i}.msg" 2>/dev/null || true
    rc=$(cat "$work/m${i}.rc" 2>/dev/null || printf '2')
    case "$rc" in
      0) killed=$((killed + 1)) ;;
      1) survived=$((survived + 1)) ;;
      *) exit 2 ;;
    esac
  done
  score=$((killed * 100 / total))
  printf 'mutate-hooks: %s/%s killed (%s%%), %s survived (min 90%%)\n' \
    "$killed" "$total" "$score" "$survived"
  [ $((killed * 100)) -ge $((90 * total)) ]
}
finish_mut
