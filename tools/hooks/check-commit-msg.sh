#!/usr/bin/env bash
# commit-msg hook: conventional commit, review record, gate trailer.
# Git-generated Revert and Merge subjects skip the review record.
set -eu
msg_file=$1
subject=$(head -1 "$msg_file" | tr -d '\r')
merging=$(git rev-parse -q --verify MERGE_HEAD || true)
case "$subject" in
  Revert\ \"*) exit 0 ;;
  Merge\ *) [ -n "$merging" ] && exit 0 ;;
esac
types='feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert'
if ! printf '%s' "$subject" | grep -Eq \
  "^(${types})(\([a-z0-9-]+\))?!?: .+"; then
  echo "commit-msg: subject must follow Conventional Commits." >&2
  exit 1
fi
if [ "${#subject}" -gt 72 ]; then
  echo "commit-msg: subject is over 72 characters." >&2
  exit 1
fi
want="code,performance,architecture,security,tdd"
want="${want},observability,qa,docs,adversarial"
if ! tr -d '\r' < "$msg_file" | grep -Eq "^Reviews: ${want}[[:space:]]*\$"
then
  echo "commit-msg: missing line 'Reviews: ${want}'" >&2
  echo "(no trailing spaces). Run all nine reviews first." >&2
  exit 1
fi
root=$(git rev-parse --show-toplevel)
ver=$(cat "${root}/tools/hooks/GATE_VERSION")
if ! grep -q '^Gates-Passed:' "$msg_file"; then
  printf '\nGates-Passed: commit@%s\n' "$ver" >> "$msg_file"
fi
