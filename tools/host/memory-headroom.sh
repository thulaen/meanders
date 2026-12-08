#!/usr/bin/env bash
# Safe parallel worker count for heap-bound forked JVMs (PITest).
# REQ: REQ-15-113
# REQ: REQ-15-123
#
# Prints how many forked JVMs of a given heap fit beside the OS,
# the Docker daemon, and Gradle itself. Callers pass --stack-mb
# when the Compose stack is up so its memory is reserved too.
# This is the fix for the 2026-12-07 Dell OOM (19 JVMs, 9.1 GiB
# anonymous on a 15 GiB host).
set -euo pipefail; export LC_ALL=C.UTF-8

HEAP_MB=512
BUDGET_PCT=65
BASELINE_MB=3072
STACK_MB=0
MAX_THREADS=16
MEM_MB=""

die() { printf 'memory-headroom: ERR %s\n' "$1" >&2; exit 2; }

while [ "$#" -gt 0 ]; do
  case "$1" in
    --heap-mb) [ "$#" -ge 2 ] || die "--heap-mb needs a value"
      HEAP_MB=$2; shift ;;
    --budget-pct) [ "$#" -ge 2 ] || die "--budget-pct needs a value"
      BUDGET_PCT=$2; shift ;;
    --reserve-pct) [ "$#" -ge 2 ] || die "--reserve-pct needs a value"
      BUDGET_PCT=$2; shift ;;
    --baseline-mb) [ "$#" -ge 2 ] || die "--baseline-mb needs a value"
      BASELINE_MB=$2; shift ;;
    --stack-mb) [ "$#" -ge 2 ] || die "--stack-mb needs a value"
      STACK_MB=$2; shift ;;
    --max) [ "$#" -ge 2 ] || die "--max needs a value"
      MAX_THREADS=$2; shift ;;
    --mem-mb) [ "$#" -ge 2 ] || die "--mem-mb needs a value"
      MEM_MB=$2; shift ;;
    -h|--help)
      printf '%s\n' \
        "Usage: memory-headroom.sh [--heap-mb N] [--budget-pct P]" \
        "  [--baseline-mb N] [--stack-mb N] [--max N] [--mem-mb N]" \
        "Prints a safe forked-JVM count (1..max) for this host."
      exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

for pair in "heap:${HEAP_MB}" "budget:${BUDGET_PCT}" \
  "baseline:${BASELINE_MB}" "max:${MAX_THREADS}"; do
  name=${pair%%:*}; val=${pair#*:}
  [[ "$val" =~ ^[1-9][0-9]*$ ]] || die "bad --${name} value: ${val}"
done
[[ "$STACK_MB" =~ ^[0-9]+$ ]] || die "bad --stack-mb: ${STACK_MB}"
[ "$BUDGET_PCT" -le 95 ] || die "budget pct above 95: ${BUDGET_PCT}"

if [ -z "$MEM_MB" ]; then
  MEMINFO="${MEANDERS_MEMINFO_FILE:-/proc/meminfo}"
  KB=$(awk '/^MemTotal:/{print $2; exit}' "$MEMINFO" 2>/dev/null) \
    || die "cannot read ${MEMINFO} MemTotal"
  [[ "$KB" =~ ^[0-9]+$ ]] || die "unparsable MemTotal: ${KB}"
  MEM_MB=$((KB / 1024))
else
  [[ "$MEM_MB" =~ ^[1-9][0-9]*$ ]] || die "bad --mem-mb: ${MEM_MB}"
fi

# A fork needs its heap plus roughly 40 percent JVM overhead.
PER_FORK=$(( (HEAP_MB * 14 + 9) / 10 ))
BUDGET=$(( MEM_MB * BUDGET_PCT / 100 - BASELINE_MB - STACK_MB ))
if [ "$BUDGET" -le 0 ]; then
  printf 'memory-headroom: WARN reserve exceeds RAM; one fork only\n' >&2
  printf '1\n'
  exit 0
fi
THREADS=$(( BUDGET / PER_FORK ))
[ "$THREADS" -ge 1 ] || THREADS=1
[ "$THREADS" -le "$MAX_THREADS" ] || THREADS=$MAX_THREADS
printf '%s\n' "$THREADS"
