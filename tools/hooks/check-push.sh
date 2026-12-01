#!/usr/bin/env bash
# pre-push hook: every outgoing commit must carry the gate trailer.
# Fails closed when the range cannot be computed.
set -eu
zero=0000000000000000000000000000000000000000
bad=0
while read -r _ local_sha _ remote_sha; do
  [ "$local_sha" = "$zero" ] && continue
  if [ "$remote_sha" = "$zero" ]; then
    list=$(git rev-list "$local_sha" --not --remotes) || exit 1
  else
    list=$(git rev-list "${remote_sha}..${local_sha}") || exit 1
  fi
  for c in $list; do
    subject=$(git show -s --format=%s "$c")
    parents=$(git rev-list --parents -n 1 "$c" | wc -w)
    case "$subject" in
      Revert\ \"*) continue ;;
      Merge\ *) [ "$parents" -ge 3 ] && continue ;;
    esac
    git show -s --format=%B "$c" | grep -q '^Gates-Passed: commit@' || {
      echo "pre-push: commit $c has no Gates-Passed trailer." >&2
      bad=1
    }
  done
done
exit "$bad"
