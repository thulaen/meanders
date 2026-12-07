#!/usr/bin/env bash
# Deterministic shell mutation harness for tools/hooks/ (ADR-0095, ADR-0098).
# Runs targeted non-equivalent mutations in scratch repo copies on /srv/data
# and fails if the kill score falls below 90 percent (gates.mutation.min_score).
# Usage: tools/hooks/tests/mutate-hooks.sh [--target <rel-path>] [--jobs 1..72]
# REQ: REQ-13-059
# REQ: REQ-13-071
# REQ: REQ-15-019
# REQ: REQ-15-112
# REQ: REQ-15-121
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

# shellcheck source=mutate-hooks-defs.sh
. "$here/mutate-hooks-defs.sh"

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
