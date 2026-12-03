#!/usr/bin/env bash
# Readiness check (ADR-0031, ADR-0042, part 23): the paper trail of a change.
# Modes: --staged | --message FILE | --commit SHA | --all
# Exit 0 pass, 1 a rule failed, 2 the check could not run (fails closed).
# REQ: REQ-23-063
# REQ: REQ-23-070
# REQ: REQ-23-072
# REQ: REQ-23-089
# REQ: REQ-23-090
set -u
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
lib="${here}/readiness"

usage() {
  echo "usage: check-readiness.sh --staged | --message FILE |" >&2
  echo "       --commit SHA | --all" >&2
  exit 2
}
mode=${1:-}
case "$mode" in
  --staged|--all) [ $# -eq 1 ] || usage ;;
  --message|--commit) [ $# -eq 2 ] || usage ;;
  *) usage ;;
esac

for part in common rows rules-tree rules-r14 commit rules-commit rules-r13; do
  if [ ! -r "${lib}/${part}.sh" ]; then
    printf 'readiness: E0 %s:0 library file is missing\n' \
      "tools/hooks/readiness/${part}.sh" >&2
    exit 2
  fi
  # shellcheck disable=SC1090
  . "${lib}/${part}.sh"
done

top=$(git rev-parse --show-toplevel 2>/dev/null) \
  || die2 "not inside a git work tree" "."
cd "$top" || die2 "cannot enter the repository" "."

case "$mode" in
  --staged) tree_rules 0 ;;
  --all) tree_rules 1 ;;
  --message)
    context_staged "$2"
    commit_exemptions
    commit_rules
    ;;
  --commit)
    context_commit "$2"
    commit_exemptions
    commit_rules
    ;;
esac
[ "$FAIL" -eq 0 ] || exit 1
exit 0
