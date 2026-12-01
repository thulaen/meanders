#!/usr/bin/env bash
# pre-push hook: every outgoing commit must carry a valid gate trailer.
# Revert and Merge commits are exempt only when a pipeline author wrote them.
# Fails closed when the range cannot be computed.
set -eu
here=$(dirname "$0")
zero=0000000000000000000000000000000000000000
bad=0
accepted=$(grep -vE '^[[:space:]]*(#|$)' "${here}/GATE_VERSION")
pipeline() {
  grep -vE '^[[:space:]]*(#|$)' "${here}/PIPELINE_AUTHORS" | grep -qxF "$1"
}
while read -r _ local_sha _ remote_sha; do
  [ "$local_sha" = "$zero" ] && continue
  if [ "$remote_sha" = "$zero" ]; then
    list=$(git rev-list "$local_sha" --not --remotes) || exit 1
  else
    list=$(git rev-list "${remote_sha}..${local_sha}") || exit 1
  fi
  for c in $list; do
    subject=$(git show -s --format=%s "$c")
    author=$(git show -s --format=%ae "$c")
    parents=$(git rev-list --parents -n 1 "$c" | wc -w)
    case "$subject" in
      Revert\ \"*) pipeline "$author" && continue ;;
      Merge\ *) [ "$parents" -ge 3 ] && pipeline "$author" && continue ;;
    esac
    ver=$(git show -s --format=%B "$c" \
      | sed -n 's/^Gates-Passed: commit@\(.*\)$/\1/p' | head -1)
    if [ -z "$ver" ] || ! printf '%s\n' "$accepted" | grep -qxF "$ver"; then
      echo "pre-push: commit $c has no valid Gates-Passed trailer." >&2
      bad=1
    fi
  done
done
exit "$bad"
