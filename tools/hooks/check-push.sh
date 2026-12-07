#!/usr/bin/env bash
# pre-push hook: every outgoing commit must carry a valid gate trailer.
# Revert and Merge commits are exempt only when a pipeline author wrote them.
# Every outgoing commit also passes the readiness check (--commit), and the
# whole tree passes it once per push (--all), see ADR-0042.
# Fails closed when the range cannot be computed.
# REQ: REQ-15-121
# REQ: REQ-23-070
# REQ: REQ-23-088
# REQ: REQ-23-094
set -eu
here=$(cd "$(dirname "$0")" && pwd)
"${here}/check-heavy-gate.sh" < /dev/null
bad=0
iszero() { case "$1" in *[!0]*) return 1 ;; esac; }
pushed=0
accepted=$(grep -vE '^[[:space:]]*(#|$)' "${here}/GATE_VERSION")
pipeline() {
  grep -vE '^[[:space:]]*(#|$)' "${here}/PIPELINE_AUTHORS" | grep -qxF "$1"
}
while read -r _ local_sha _ remote_sha; do
  iszero "$local_sha" && continue
  pushed=1
  if iszero "$remote_sha"; then
    list=$(git rev-list "$local_sha" --not --remotes) || exit 1
  else
    list=$(git rev-list "${remote_sha}..${local_sha}") || exit 1
  fi
  for c in $list; do
    subject=$(git show -s --format=%s "$c")
    author=$(git show -s --format=%ae "$c")
    parents=$(git rev-list --parents -n 1 "$c" | wc -w)
    exempt=0
    case "$subject" in
      Revert\ \"*) pipeline "$author" && exempt=1 ;;
      Merge\ *) [ "$parents" -ge 3 ] && pipeline "$author" && exempt=1 ;;
    esac
    ver=$(git show -s --format=%B "$c" \
      | sed -n 's/^Gates-Passed: commit@\(.*\)$/\1/p' | head -1)
    if [ "$exempt" -eq 0 ] \
      && { [ -z "$ver" ] || ! printf '%s\n' "$accepted" \
        | grep -qxF "$ver"; }; then
      echo "pre-push: commit $c has no valid Gates-Passed trailer." >&2
      bad=1
    fi
    if ! "${here}/check-readiness.sh" --commit "$c" < /dev/null; then
      echo "pre-push: commit $c fails the readiness check." >&2
      bad=1
    fi
    if ! "${here}/review-receipt.sh" verify-commit "$c" < /dev/null; then
      echo "pre-push: commit $c fails the review receipt check." >&2
      bad=1
    fi
  done
done
if [ "$pushed" -eq 1 ] && ! "${here}/check-readiness.sh" --all < /dev/null
then
  echo "pre-push: the tree fails the readiness check." >&2
  bad=1
fi
top=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
if [ "$pushed" -eq 1 ] && [ -d "$top/backend/src/main/java" ] \
  && [ -n "$(find "$top/backend/src/main/java" -type f -name '*.java' \
    -print -quit)" ]
then
  if ! "${here}/check-infer-racerd.sh" --all < /dev/null; then
    echo "pre-push: Meta Infer Pulse/RacerD check failed." >&2
    bad=1
  fi
fi
exit "$bad"
