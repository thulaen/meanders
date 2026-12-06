#!/usr/bin/env bash
# Runs matching hook test scripts in parallel and prints a sorted summary.
# Usage: tools/hooks/tests/run-all.sh [--jobs N] [readiness|non-readiness]
# REQ: REQ-23-070
# REQ: REQ-23-097
# REQ: REQ-23-100
# REQ: REQ-23-101
set -u
env_jobs=${MEANDERS_HOOK_TEST_JOBS-}
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"

usage() {
  echo "usage: run-all.sh [--jobs N] [readiness|non-readiness]" >&2
  exit 2
}

default_jobs() {
  local cpus=1 mem_kb=0
  if command -v nproc >/dev/null 2>&1; then
    cpus=$(nproc 2>/dev/null || echo 1)
  fi
  case "$cpus" in
    ''|0*|*[!0-9]*) cpus=1 ;;
  esac
  if [ -r /proc/meminfo ]; then
    mem_kb=$(awk '/^MemTotal:/ {print $2; exit}' /proc/meminfo 2>/dev/null)
  fi
  case "$mem_kb" in
    ''|*[!0-9]*) mem_kb=0 ;;
  esac
  if [ "$mem_kb" -gt 33554432 ]; then
    printf '%s\n' "$cpus"
  elif [ "$cpus" -gt 8 ]; then
    printf '8\n'
  else
    printf '%s\n' "$cpus"
  fi
}

filter=""
filter_set=0
cli_jobs=""
cli_jobs_set=0
jobs=""

parse_args() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --jobs)
        [ "$#" -ge 2 ] || usage
        cli_jobs=$2
        cli_jobs_set=1
        shift 2
        ;;
      --jobs=*)
        cli_jobs=${1#--jobs=}
        cli_jobs_set=1
        shift
        ;;
      ''|readiness|non-readiness)
        [ "$filter_set" -eq 0 ] || usage
        filter=$1
        filter_set=1
        shift
        ;;
      *) usage ;;
    esac
  done
  if [ "$cli_jobs_set" -eq 1 ]; then
    jobs=$cli_jobs
  elif [ -n "$env_jobs" ]; then
    jobs=$env_jobs
  else
    jobs=$(default_jobs)
  fi
  case "$jobs" in
    ''|0*|*[!0-9]*)
      echo "run-all: --jobs must be a positive integer" >&2
      usage
      ;;
  esac
}

scripts=()

collect_scripts() {
  local f name raw=()
  for f in "$here"/test-*.sh; do
    [ -f "$f" ] || continue
    name=$(basename "$f")
    case "$filter" in
      readiness)
        case "$name" in test-readiness*.sh) ;; *) continue ;; esac ;;
      non-readiness)
        case "$name" in test-readiness*.sh) continue ;; esac ;;
    esac
    raw+=("$name")
  done
  [ "${#raw[@]}" -gt 0 ] || return 0
  mapfile -t scripts < <(printf '%s\n' "${raw[@]}" | LC_ALL=C sort)
}

work=""
active_pids=()
active_idxs=()

cleanup() {
  [ -n "${work:-}" ] && rm -rf "$work"
}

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
  for p in "${active_pids[@]}"; do
    kill_tree "$p"
  done
  wait 2>/dev/null || true
  cleanup
  exit "$code"
}

reap_finished() {
  local i pid idx rc next_pids=() next_idxs=()
  for i in "${!active_pids[@]}"; do
    pid=${active_pids[i]}
    idx=${active_idxs[i]}
    if [ -f "$work/$idx.rc" ]; then
      wait "$pid" 2>/dev/null || true
    elif ! kill -0 "$pid" 2>/dev/null; then
      wait "$pid" 2>/dev/null
      rc=$?
      [ "$rc" -eq 0 ] && rc=1
      printf '%s\n' "$rc" > "$work/$idx.rc"
    else
      next_pids+=("$pid")
      next_idxs+=("$idx")
    fi
  done
  active_pids=("${next_pids[@]}")
  active_idxs=("${next_idxs[@]}")
}

run_one() {
  local idx=$1 script=$2 rc=0
  "$script" > "$work/$idx.out" 2>&1
  rc=$?
  printf '%s\n' "$rc" > "$work/$idx.rc.tmp" \
    && mv -f "$work/$idx.rc.tmp" "$work/$idx.rc"
}

run_pool() {
  local i name
  for i in "${!scripts[@]}"; do
    while [ "${#active_pids[@]}" -ge "$jobs" ]; do
      wait -n 2>/dev/null || true
      reap_finished
    done
    name=${scripts[i]}
    run_one "$i" "$here/$name" &
    active_pids+=("$!")
    active_idxs+=("$i")
  done
  while [ "${#active_pids[@]}" -gt 0 ]; do
    wait -n 2>/dev/null || true
    reap_finished
  done
}

print_results() {
  local i name out_f rc_f rc last failed=0 total=${#scripts[@]}
  for i in "${!scripts[@]}"; do
    name=${scripts[i]}
    out_f="$work/$i.out"
    rc_f="$work/$i.rc"
    rc=1
    [ -r "$rc_f" ] && rc=$(cat "$rc_f")
    case "$rc" in ''|*[!0-9]*) rc=1 ;; esac
    last=""
    [ -r "$out_f" ] && last=$(tail -1 "$out_f")
    if [ "$rc" -eq 0 ]; then
      printf 'ok    %s: %s\n' "$name" "$last"
    else
      failed=$((failed + 1))
      printf 'FAIL  %s (exit %s)\n' "$name" "$rc"
      if [ -r "$out_f" ]; then
        grep -E '^(FAIL|MISMATCH)' "$out_f" | head -20
      fi
      printf '      %s\n' "$last"
    fi
  done
  printf 'run-all: %s scripts, %s failed\n' "$total" "$failed"
  [ "$failed" -eq 0 ]
}

parse_args "$@"
collect_scripts
if [ "${#scripts[@]}" -eq 0 ]; then
  echo "run-all: no test scripts found" >&2
  exit 1
fi
tmp_root=${TMPDIR:-$(te_default_tmp)}
mkdir -p "$tmp_root" 2>/dev/null || {
  echo "run-all: cannot create temp root" >&2
  exit 2
}
work=$(mktemp -d "$tmp_root/run-all.XXXXXX" 2>/dev/null) || {
  echo "run-all: cannot create temp dir" >&2
  exit 2
}
trap cleanup EXIT
trap 'on_sig 130' INT
trap 'on_sig 143' TERM
run_pool
print_results
