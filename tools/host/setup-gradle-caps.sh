#!/usr/bin/env bash
# Writes host-level Gradle fork caps into GRADLE_USER_HOME.
# REQ: REQ-15-113
# REQ: REQ-15-123
#
# The caps live outside the repository on purpose: CodeBuild keeps
# its own sizing and a checked-in value would cripple it. Only the
# managed block is rewritten; every other property is preserved.
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
HEADROOM="${HERE}/memory-headroom.sh"

GUH="${GRADLE_USER_HOME:-${HOME:-/root}/.gradle}"
STACK_MB="${MEANDERS_STACK_RESERVE_MB:-0}"
MEM_MB=""
DRY_RUN=0
PITEST_MAX=16
TEST_MAX=16

die() { printf 'gradle-caps: ERR %s\n' "$1" >&2; exit 2; }

while [ "$#" -gt 0 ]; do
  case "$1" in
    --gradle-user-home) [ "$#" -ge 2 ] || die "needs a value"
      GUH=$2; shift ;;
    --stack-mb) [ "$#" -ge 2 ] || die "needs a value"
      STACK_MB=$2; shift ;;
    --mem-mb) [ "$#" -ge 2 ] || die "needs a value"
      MEM_MB=$2; shift ;;
    --pitest-max) [ "$#" -ge 2 ] || die "needs a value"
      PITEST_MAX=$2; shift ;;
    --test-max) [ "$#" -ge 2 ] || die "needs a value"
      TEST_MAX=$2; shift ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help)
      printf '%s\n' \
        "Usage: setup-gradle-caps.sh [--gradle-user-home DIR]" \
        "  [--stack-mb N] [--pitest-max N] [--test-max N] [--dry-run]"
      exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

case "$GUH" in
  /*) ;;
  *) die "gradle user home must be absolute: ${GUH}" ;;
esac
case "$GUH" in
  *[!A-Za-z0-9_./+-]*) die "gradle user home has unsafe characters" ;;
  *..*) die "gradle user home must not contain .." ;;
esac
[ ! -L "$GUH" ] || die "gradle user home is a symlink"
[[ "$STACK_MB" =~ ^[0-9]+$ ]] || die "bad --stack-mb: ${STACK_MB}"
[[ "$PITEST_MAX" =~ ^[1-9][0-9]*$ ]] || die "bad --pitest-max"
[[ "$TEST_MAX" =~ ^[1-9][0-9]*$ ]] || die "bad --test-max"

mem_args=()
[ -n "$MEM_MB" ] && mem_args=(--mem-mb "$MEM_MB")
PITEST=$(bash "$HEADROOM" --heap-mb 512 --max "$PITEST_MAX" \
  --stack-mb "$STACK_MB" "${mem_args[@]}") || die "headroom failed"
TESTS=$(bash "$HEADROOM" --heap-mb 384 --max "$TEST_MAX" \
  --stack-mb "$STACK_MB" "${mem_args[@]}") || die "headroom failed"

BEGIN='# BEGIN meanders-managed fork caps (REQ-15-113, REQ-15-123)'
END='# END meanders-managed fork caps'
BLOCK=$(printf '%s\n' "$BEGIN" "pitestThreads=${PITEST}" \
  "testForks=${TESTS}" "$END")
DEST="${GUH}/gradle.properties"

build_body() {
  if [ -f "$DEST" ]; then
    awk -v b="$BEGIN" -v e="$END" '
      { sub(/\r$/, "") }
      $0 == b { skip = 1; next }
      $0 == e { skip = 0; next }
      !skip { print }
    ' "$DEST"
  fi
  printf '%s\n' "$BLOCK"
}

. "$(cd "$(dirname "$0")" && pwd -P)/lib-write.sh"
if [ "$DRY_RUN" -eq 1 ]; then
  printf 'dry-run: caps pitestThreads=%s testForks=%s -> %s\n' \
    "$PITEST" "$TESTS" "$DEST"
fi
BODY=$(build_body)
write_host_file "$DEST" 0644 "$DRY_RUN" "$BODY"
