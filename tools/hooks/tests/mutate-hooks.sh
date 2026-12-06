#!/usr/bin/env bash
# Deterministic shell mutation harness for tools/hooks/ (ADR-0095, ADR-0098).
# Runs targeted non-equivalent mutations in a scratch repo copy on /srv/data
# and fails if the kill score falls below 90 percent (gates.mutation.min_score).
# Usage: tools/hooks/tests/mutate-hooks.sh [--target <rel-path>]
# REQ: REQ-13-059
# REQ: REQ-13-071
# REQ: REQ-15-019
# REQ: REQ-15-112
# REQ: REQ-23-092
# REQ: REQ-23-093
# REQ: REQ-23-094
# REQ: REQ-23-099
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR
mkdir -p "$tmp" || { echo "mutate-hooks: cannot create tmp dir" >&2; exit 2; }
work=$(mktemp -d "$tmp/mutate-hooks.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2

filter=""
while [ $# -gt 0 ]; do
  case "$1" in
    --target)
      [ $# -ge 2 ] || { echo "mutate-hooks: missing --target" >&2; exit 2; }
      filter=$2; shift 2 ;;
    *)
      echo "usage: mutate-hooks.sh [--target <rel-path>]" >&2; exit 2 ;;
  esac
done

copy_repo() { # DEST
  local d=$1
  mkdir -p "$d/tools" "$d/.claude" "$d/docs"
  cp -R "$root/tools/hooks" "$d/tools/hooks"
  cp -R "$root/.claude/skills" "$d/.claude/skills"
  cp "$root/lefthook.yml" "$d/"
}

killed=0
survived=0
total=0

# mut ID TARGET SED_EXPR TEST_SCRIPT
mut() {
  local id=$1 target=$2 expr=$3 tscript=$4
  if [ -n "$filter" ] && [ "$filter" != "$target" ]; then return 0; fi
  total=$((total + 1))
  local d="$work/m${total}" f="$work/m${total}/$target"
  copy_repo "$d"
  if [ ! -f "$f" ]; then
    echo "mutate-hooks: missing target $target" >&2; exit 2
  fi
  cp "$f" "$f.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "$f.orig" "$f"; then
    echo "SURVIVED $id (no-op mutation on $target)"
    survived=$((survived + 1))
    rm -rf "$d"
    return 0
  fi
  rm -f "$f.orig"
  if "$d/tools/hooks/tests/$tscript" >/dev/null 2>&1; then
    echo "SURVIVED $id ($target via $tscript)"
    survived=$((survived + 1))
  else
    echo "KILLED   $id ($target via $tscript)"
    killed=$((killed + 1))
  fi
  rm -rf "$d"
}

mut M01 tools/hooks/check-commit-msg.sh \
  's/docs,maintainability,adversarial/docs,adversarial/' \
  test-review-receipt.sh

mut M02 tools/hooks/check-commit-msg.sh \
  's/-gt 72/-gt 999/' \
  test-r13-r14-hooks.sh

mut M03 tools/hooks/check-commit-msg.sh \
  's/if \[ -n "\$missing" \]/if [ -z "$missing" ]/' \
  test-r13-r14-hooks.sh

mut M04 tools/hooks/check-commit-msg.sh \
  's/skipped\*\)/never_match_skipped*)/' \
  test-r13-r14-hooks.sh

mut M05 tools/hooks/review-receipt.sh \
  's/maintainability adversarial/adversarial/' \
  test-review-receipt.sh

mut M06 tools/hooks/review-receipt.sh \
  's/0\.\[1-6\]\|0\.\[1-6\]\.0/9.[1-6]|9.[1-6].0/' \
  test-review-receipt.sh

mut M07 tools/hooks/review-receipt.sh \
  's/0\.\[1-6\]\|0\.\[1-6\]\.0/0.[1-7]|0.[1-7].0/' \
  test-review-receipt.sh

mut M08 tools/hooks/review-receipt.sh \
  's/\$\{ssess\[\$s\]\}" = "\$auth"/\${ssess[\$s]}" != "\$auth"/' \
  test-review-receipt.sh

mut M09 tools/hooks/readiness/common.sh \
  's/L\(\[1-9\]\|\[12\]\[0-9\]\|30\)/L([1-9]|1[0-9]|20)/' \
  test-r13-r14-hooks.sh

mut M10 tools/hooks/readiness/common.sh \
  's/M\(\[1-9\]\|1\[0-9\]\|20\)/M[1-5]/' \
  test-r13-r14-hooks.sh

mut M11 tools/hooks/readiness/common.sh \
  's/\|30\)/|31)/' \
  test-r13-r14-hooks.sh

mut M12 tools/hooks/readiness/common.sh \
  's/\|20\)\x27/|21)\x27/' \
  test-r13-r14-hooks.sh

mut M13 tools/hooks/check-staged.sh \
  's/300/999/' \
  test-r13-r14-hooks.sh

mut M14 tools/hooks/readiness/rules-r13.sh \
  's/"\$SRC" = commit/"$SRC" != nope/' \
  test-gate-080-hooks.sh

mut M15 tools/hooks/check-readiness.sh \
  's/--message\) \[ "\$ci_flag" -eq 0 \]/--message) [ "$ci_flag" -ge 0 ]/' \
  test-gate-080-hooks.sh

mut M16 tools/hooks/readiness/common.sh \
  's/compose\/\*\|contracts\/\*\|//' \
  test-gate-080-hooks.sh

mut M17 tools/hooks/review-receipt.sh \
  's/contracts\/\*\|//' \
  test-gate-080-hooks.sh

mut M18 tools/hooks/check-staged.sh \
  's/pipeline\/\*\.ts\) lim=400/pipeline\/*.ts) lim=300/' \
  test-gate-080-hooks.sh

mut M19 tools/hooks/readiness/rules-r14.sh \
  's/mdef\[key\] != f/mdef[key] == f/' \
  test-gate-080-hooks.sh

mut M20 tools/hooks/readiness/rules-r13.sh \
  's/\(90 \* \$ne\)/(50 * $ne)/' \
  test-gate-080-hooks.sh

mut M21 tools/hooks/readiness/rules-r13.sh \
  's/\.surviving_mutants\) != \$ne/.surviving_mutants) == $ne/' \
  test-gate-080-hooks.sh

mut M22 tools/hooks/readiness/rules-r13.sh \
  's/elif \$ne == 0 then/elif $ne == -99 then/' \
  test-gate-080-hooks.sh

mut M23 tools/hooks/check-heavy-gate.sh \
  's/\[ "\$req" = "1" \]/[ "$req" = "9" ]/' \
  test-heavy-gate.sh

mut M24 tools/hooks/check-heavy-gate.sh \
  's/\.open_faults == 0/.open_faults >= 0/' \
  test-heavy-gate.sh

mut M25 tools/hooks/check-heavy-gate.sh \
  's/\.unreviewed_findings == 0/.unreviewed_findings >= 0/' \
  test-heavy-gate.sh

mut M26 tools/hooks/check-heavy-gate.sh \
  's/-gt "\$now_ep"/-ge "$now_ep"/' \
  test-heavy-gate.sh

mut M27 tools/hooks/check-commit-msg.sh \
  's/"\$\{here\}\/check-heavy-gate\.sh"/true/' \
  test-heavy-gate.sh

mut M28 tools/hooks/check-staged.sh \
  's/"\$\{here\}\/check-privacy-encoding\.sh" --privacy-only/true/' \
  test-privacy-encoding.sh

mut M29 tools/hooks/check-privacy-encoding.sh \
  's/i < 4/i < 1/' \
  test-privacy-encoding.sh

mut M30 tools/hooks/check-privacy-encoding.sh \
  's/sh < 4/sh < 1/' \
  test-privacy-encoding.sh

mut M31 tools/hooks/check-privacy-encoding.sh \
  's/decEnt1\(decUrl1\(s\)\)/decUrl1(s)/' \
  test-privacy-encoding.sh

mut M32 tools/hooks/check-privacy-encoding.sh \
  's/url\.domainToUnicode\(m\) \|\| m/m/' \
  test-privacy-encoding.sh

mut M33 tools/hooks/check-privacy-encoding.sh \
  's/stripXml = \(s\) => .*/stripXml = (s) => s;/' \
  test-privacy-encoding.sh

mut M34 tools/hooks/check-privacy-encoding.sh \
  's/- st \+ 1 > 40/- st + 1 > 41/' \
  test-privacy-encoding.sh

mut M35 tools/hooks/check-privacy-encoding.sh \
  's/d > 40/d > 41/' \
  test-privacy-encoding.sh

mut M36 tools/hooks/check-privacy-encoding.sh \
  's/!f\.startsWith\(.reference\/.\)/true/' \
  test-privacy-encoding.sh

# shellcheck disable=SC2016
mut M37 tools/hooks/check-privacy-encoding.sh \
  's/"\$BL_REQ" = "1"/"$BL_REQ" = "9"/' \
  test-privacy-encoding.sh

mut M38 tools/hooks/check-privacy-encoding.sh \
  's/if \(!terms\.length\)/if (false)/' \
  test-privacy-encoding.sh

mut M39 tools/hooks/check-privacy-encoding.sh \
  's/fReal === blReal/false/' \
  test-privacy-encoding.sh

mut M40 tools/hooks/check-privacy-encoding.sh \
  's/--diff-filter=ACMR/--diff-filter=ACM/' \
  test-privacy-encoding.sh

mut M41 tools/hooks/check-privacy-encoding.sh \
  's/<!\\\[CDATA\\\[/<!\\[NEVER\\[/g' \
  test-privacy-encoding.sh

if [ "$total" -eq 0 ]; then
  echo "mutate-hooks: no mutants matched filter '$filter'" >&2
  exit 2
fi
score=$((killed * 100 / total))
printf 'mutate-hooks: %s/%s killed (%s%%), %s survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
