#!/usr/bin/env bash
# Runs matching hook test scripts in parallel and prints a sorted summary.
# Usage: tools/hooks/tests/run-all.sh [--jobs N] [readiness|non-readiness]
# REQ: REQ-23-070
# REQ: REQ-23-097
# REQ: REQ-23-098
# REQ: REQ-23-100
# REQ: REQ-23-101
set -u
env_jobs=${MEANDERS_HOOK_TEST_JOBS-}
env_spool=${MEANDERS_AEGIS_SPOOL_DIR-}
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

guard_active=0
guard_gdir=""
guard_cdir=""
guard_before=()

guard_abs_path() {
  case "$1" in
    /*) printf '%s' "$1" ;;
    *) printf '%s/%s' "$here" "$1" ;;
  esac
}
guard_hash_file() {
  local f=$1 out=""
  if [ ! -e "$f" ] && [ ! -L "$f" ]; then printf '<absent>'; return 0; fi
  out=$(sha256sum "$f" 2>/dev/null) || return 1
  printf '%s' "${out%% *}"
}
guard_hash_hooks() {
  local hdir=$1 f base out="" h="" m=""
  if [ ! -d "$hdir" ]; then printf '<absent>'; return 0; fi
  out=$(
    set -o pipefail
    shopt -s nullglob dotglob
    for f in "$hdir"/*; do
      base=${f##*/}
      if [ -L "$f" ]; then
        printf 'L %s -> %s\n' "$base" "$(readlink "$f" 2>/dev/null || true)"
      elif [ -f "$f" ]; then
        h=$(sha256sum "$f" 2>/dev/null) || exit 1
        m=$(stat -c '%a' "$f" 2>/dev/null || printf '?')
        printf 'F %s %s %s\n' "$base" "$m" "${h%% *}"
      elif [ -d "$f" ]; then printf 'D %s\n' "$base"
      else printf 'O %s\n' "$base"
      fi
    done | LC_ALL=C sort | sha256sum
  ) || return 1
  printf '%s' "${out%% *}"
}
guard_init() {
  local raw_gd="" raw_cd="" must=0
  case "$here" in
    */tools/hooks/tests) [ -e "$here/../../../.git" ] && must=1 ;;
  esac
  if ! command -v git >/dev/null 2>&1; then
    [ "$must" -eq 0 ] && return 0
    echo "run-all: tamper guard requires git" >&2; return 2
  fi
  raw_gd=$(git -c safe.directory='*' -C "$here" \
    rev-parse --git-dir 2>/dev/null || true)
  raw_cd=$(git -c safe.directory='*' -C "$here" \
    rev-parse --git-common-dir 2>/dev/null || true)
  if [ -z "$raw_gd" ] || [ -z "$raw_cd" ]; then
    [ "$must" -eq 0 ] && return 0
    echo "run-all: tamper guard failed to resolve repo" >&2; return 2
  fi
  guard_gdir=$(guard_abs_path "$raw_gd")
  guard_cdir=$(guard_abs_path "$raw_cd")
  guard_active=1
}
guard_snapshot() {
  local cfg wt idx hks hd bref bsha br
  cfg=$(guard_hash_file "$guard_cdir/config") || return 1
  wt=$(guard_hash_file "$guard_gdir/config.worktree") || return 1
  idx=$(guard_hash_file "$guard_gdir/index") || return 1
  hks=$(guard_hash_hooks "$guard_cdir/hooks") || return 1
  hd=$(git -c safe.directory='*' -C "$here" \
    rev-parse --verify HEAD 2>/dev/null || printf '<unborn>')
  bref=$(git -c safe.directory='*' -C "$here" \
    symbolic-ref -q HEAD 2>/dev/null || true)
  if [ -z "$bref" ]; then br="<detached>"
  else
    bsha=$(git -c safe.directory='*' -C "$here" \
      rev-parse --verify "$bref" 2>/dev/null || printf '<unborn>')
    br="${bref}:${bsha}"
  fi
  printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$cfg" "$wt" "$idx" "$hks" "$hd" "$br"
}
guard_report_spool() {
  local summary=$1 sdir sf ts fp ik pay tmp s_esc rc=0
  sdir=${env_spool:-/srv/data/meanders/aegis-spool}; sf="${sdir}/defects.jsonl"
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || printf '1970-01-01T00:00:00Z')
  fp="hook-test-tamper:${summary}"
  ik=$(printf '%s' "$fp" | sha256sum 2>/dev/null | cut -c1-16)
  mkdir -p "$sdir" 2>/dev/null || {
    echo "run-all: tamper guard spool unavailable" >&2; return 0
  }
  if command -v jq >/dev/null 2>&1; then
    pay=$(jq -n -c --arg k "$ik" --arg s "$summary" --arg t "$ts" \
      '{schema_version:1,incident_key:$k,severity:"P0",source:"hook-tests",
        error_code:"REPO_TAMPER_DETECTED",
        failure_class:"test_isolation_defect",summary:$s,
        created_at:$t}') || return 0
  else
    s_esc=${summary//\\/\\\\}; s_esc=${s_esc//\"/\\\"}
    pay=$(printf '{"schema_version":1,"incident_key":"%s","severity":"P0",' \
      "$ik")
    pay="${pay}\"source\":\"hook-tests\",\"error_code\":"
    pay="${pay}\"REPO_TAMPER_DETECTED\",\"failure_class\":"
    pay="${pay}\"test_isolation_defect\",\"summary\":\"${s_esc}\","
    pay="${pay}\"created_at\":\"${ts}\"}"
  fi
  (
    flock -x 9 2>/dev/null || true
    tmp=$(mktemp "${sdir}/.tamper.XXXXXX" 2>/dev/null) || exit 1
    printf '%s\n' "$pay" > "$tmp" && chmod 0644 "$tmp" \
      && cat "$tmp" >> "$sf" && chmod 0644 "$sf" || rc=1
    rm -f "$tmp"; exit "$rc"
  ) 9>"${sf}.lock" 2>/dev/null || {
    echo "run-all: tamper guard spool write failed" >&2
  }
}
guard_check() {
  [ "$guard_active" -eq 1 ] || return 0
  local snap="" after=() i changed=0 summary="" msg=""
  local names=(git-config config.worktree git-index git-hooks HEAD branch-ref)
  if ! snap=$(guard_snapshot); then
    echo "run-all: TAMPER GUARD FAILED: post-run snapshot failed" >&2
    guard_report_spool "post-run snapshot failed"; return 1
  fi
  mapfile -t after <<< "$snap"
  if [ "${#after[@]}" -ne 6 ]; then
    echo "run-all: TAMPER GUARD FAILED: incomplete post-run snapshot" >&2
    guard_report_spool "incomplete post-run snapshot"; return 1
  fi
  for i in "${!names[@]}"; do
    if [ "${guard_before[i]-}" != "${after[i]-}" ]; then
      changed=1
      msg="${names[i]} changed (before=${guard_before[i]-}, "
      msg="${msg}after=${after[i]-})"
      echo "run-all: TAMPER GUARD FAILED: $msg" >&2
      summary="${summary}${summary:+; }${msg}"
    fi
  done
  [ "$changed" -ne 0 ] && { guard_report_spool "$summary"; return 1; }
  return 0
}

parse_args "$@"
collect_scripts
if [ "${#scripts[@]}" -eq 0 ]; then
  echo "run-all: no test scripts found" >&2
  exit 1
fi
guard_init || exit $?
if [ "$guard_active" -eq 1 ]; then
  snap_b=$(guard_snapshot) || {
    echo "run-all: tamper guard pre-run snapshot failed" >&2
    exit 2
  }
  mapfile -t guard_before <<< "$snap_b"
  if [ "${#guard_before[@]}" -ne 6 ]; then
    echo "run-all: tamper guard incomplete pre-run snapshot" >&2
    exit 2
  fi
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
suite_rc=0
print_results || suite_rc=$?
guard_rc=0
guard_check || guard_rc=$?
[ "$suite_rc" -eq 0 ] && [ "$guard_rc" -eq 0 ]
