#!/usr/bin/env bash
# Fast-forward trunk and release sync to origin (ADR-0104).
# REQ: REQ-17-068
# REQ: REQ-20-029
# REQ: REQ-23-095
set -eu
export LC_ALL=C.UTF-8
here=$(cd "$(dirname "$0")" && pwd)

mode="post-commit"
tag=""
gh_release="${MEANDERS_SYNC_GH_RELEASE:-0}"

fail() {
  echo "auto-sync: $1" >&2
  exit 1
}

validate_tag() {
  local t=$1 re='^[A-Za-z0-9._/-]+$'
  [ -n "$t" ] || fail "release tag must not be empty"
  case "$t" in
    -*|*..*) fail "invalid release tag: $t" ;;
  esac
  if [[ ! "$t" =~ $re ]]; then
    fail "invalid release tag: $t"
  fi
  git check-ref-format "refs/tags/${t}" >/dev/null 2>&1 \
    || fail "invalid release tag: $t"
}

parse_args() {
  local seen_rel=0 seen_gh=0
  case "$gh_release" in
    0|1) ;;
    *) fail "invalid MEANDERS_SYNC_GH_RELEASE: $gh_release" ;;
  esac
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --release)
        [ "$seen_rel" -eq 0 ] || fail "duplicate --release option"
        [ "$#" -ge 2 ] || fail "--release requires a tag argument"
        tag=$2
        validate_tag "$tag"
        mode="release"
        seen_rel=1
        shift 2
        ;;
      --gh-release)
        gh_release=1
        seen_gh=1
        shift
        ;;
      *)
        fail "unknown argument: $1"
        ;;
    esac
  done
  if [ "$seen_gh" -eq 1 ] && [ "$mode" != "release" ]; then
    fail "--gh-release requires --release <tag>"
  fi
}

is_ci() {
  [ "${MEANDERS_CI:-0}" = "1" ] \
    || [ "${GITHUB_ACTIONS:-false}" = "true" ] \
    || [ "${CI:-false}" = "true" ] \
    || [ "${CI:-0}" = "1" ] \
    || [ -n "${CODEBUILD_BUILD_ID:-}" ]
}

active_git_state() {
  local g p
  for g in rebase-merge rebase-apply MERGE_HEAD CHERRY_PICK_HEAD \
    REVERT_HEAD sequencer; do
    p=$(git rev-parse --git-path "$g" 2>/dev/null || true)
    if [ -n "$p" ] && [ -e "$p" ]; then
      printf '%s\n' "$g"
      return 0
    fi
  done
  return 1
}

guard_post_commit() {
  local br auto="${MEANDERS_AUTO_SYNC:-1}"
  case "$auto" in
    0|1) ;;
    *) fail "invalid MEANDERS_AUTO_SYNC: $auto" ;;
  esac
  [ "$auto" = "0" ] && exit 0
  is_ci && exit 0
  active_git_state >/dev/null && exit 0
  br=$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)
  [ "$br" = "main" ] || exit 0
  git remote get-url origin >/dev/null 2>&1 || exit 0
}

guard_release() {
  local st br
  is_ci && fail "refusing --release in CI environment"
  if st=$(active_git_state); then
    fail "refusing --release during active git state: $st"
  fi
  br=$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)
  [ "$br" = "main" ] \
    || fail "refusing --release off main branch: ${br:-DETACHED}"
  git remote get-url origin >/dev/null 2>&1 \
    || fail "missing git remote 'origin'"
}

check_heavy_gate() {
  local hg="${here}/check-heavy-gate.sh"
  [ -x "$hg" ] || fail "missing heavy gate hook: $hg"
  "$hg" < /dev/null || fail "heavy gate blocked ${mode} sync"
}

run_release_gates() {
  local ir="${here}/check-infer-racerd.sh"
  git rev-parse -q --verify "refs/tags/${tag}" >/dev/null 2>&1 \
    || fail "missing local tag: refs/tags/${tag}"
  git rev-parse -q --verify "refs/tags/${tag}^{commit}" >/dev/null 2>&1 \
    || fail "tag does not resolve to a commit: ${tag}"
  git merge-base --is-ancestor "refs/tags/${tag}^{commit}" HEAD \
    2>/dev/null || fail "release tag is not an ancestor of main: ${tag}"
  check_heavy_gate
  if [ -e "$ir" ] || [ -L "$ir" ]; then
    [ -f "$ir" ] && [ -x "$ir" ] \
      || fail "infer/racerd hook is not executable: $ir"
    "$ir" --all < /dev/null \
      || fail "infer/racerd gate blocked release ${tag}"
  fi
}

stop_gradle_daemon() {
  local gw="${top}/backend/gradlew"
  if [ -x "$gw" ]; then
    "$gw" -p "${top}/backend" --stop >/dev/null 2>&1 || true
  fi
}

fetch_and_check_ff() {
  local rsha
  git fetch --quiet origin refs/heads/main \
    || fail "git fetch origin main failed"
  rsha=$(git rev-parse -q --verify FETCH_HEAD 2>/dev/null) \
    || fail "cannot resolve fetched origin/main commit"
  git fetch --quiet origin --tags \
    || fail "git fetch origin --tags failed"
  if ! git merge-base --is-ancestor "$rsha" HEAD 2>/dev/null; then
    fail "origin/main diverged from HEAD; rebase first"
  fi
}

sync_gh_release() {
  local gh="${MEANDERS_GH_BIN:-gh}"
  case "$gh" in
    */*) ;;
    *) gh=$(command -v "$gh" 2>/dev/null || true) ;;
  esac
  [ -n "$gh" ] && [ -f "$gh" ] && [ -x "$gh" ] \
    || fail "gh CLI not executable or not on PATH: ${MEANDERS_GH_BIN:-gh}"
  if ! "$gh" release view "$tag" >/dev/null 2>&1; then
    "$gh" release create "$tag" --verify-tag --generate-notes \
      || fail "gh release create failed for tag: $tag"
  fi
}

push_sync() {
  local mref="refs/heads/main:refs/heads/main"
  if [ "$mode" = "release" ]; then
    git push --atomic --follow-tags origin "$mref" \
      "refs/tags/${tag}:refs/tags/${tag}" \
      || fail "git push failed for release ${tag}"
    if [ "$gh_release" = "1" ]; then
      sync_gh_release
    fi
  else
    git push --atomic --follow-tags origin "$mref" \
      || fail "git push origin main failed"
  fi
}

parse_args "$@"

top=$(git rev-parse --show-toplevel 2>/dev/null) \
  || fail "not inside a git repository"
cd "$top" || fail "cannot enter repository root: $top"

if [ "$mode" = "release" ]; then
  guard_release
  run_release_gates
else
  guard_post_commit
  check_heavy_gate
fi

stop_gradle_daemon
fetch_and_check_ff
push_sync
