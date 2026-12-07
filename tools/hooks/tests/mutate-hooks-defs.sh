# Mutant catalog sourced by tools/hooks/tests/mutate-hooks.sh (ADR-0095).
# REQ: REQ-13-059
# REQ: REQ-13-071
# REQ: REQ-15-019
# REQ: REQ-15-112
# REQ: REQ-15-121
# REQ: REQ-17-068
# REQ: REQ-20-029
# REQ: REQ-23-092
# REQ: REQ-23-093
# REQ: REQ-23-094
# REQ: REQ-23-095
# REQ: REQ-23-096
# REQ: REQ-23-099
# REQ: REQ-29-024
# shellcheck shell=bash
# shellcheck disable=SC2016

mut M01 tools/hooks/check-commit-msg.sh \
  's/,jit-tests//' \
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
mut M42 tools/hooks/review-receipt.sh \
  's/jit-tests adversarial/adversarial/' \
  test-gate-0100-hooks.sh
mut M43 tools/hooks/review-receipt.sh \
  's/0\.\[7-9\]\|0\.\[7-9\]\.0/0.[7-8]|0.[7-8].0/' \
  test-gate-0100-hooks.sh
mut M44 tools/hooks/review-receipt.sh \
  's/0\.\[7-9\]\|0\.\[7-9\]\.0/9.[7-9]|9.[7-9].0/' \
  test-gate-0100-hooks.sh
mut M45 tools/hooks/review-receipt.sh \
  's/maintainability adversarial/jit-tests adversarial/' \
  test-gate-0100-hooks.sh
mut M46 tools/hooks/receipt-helpers.sh \
  's/-ge 2/-ge 1/' \
  test-gate-0100-hooks.sh
mut M47 tools/hooks/receipt-helpers.sh \
  's/0\.\[1-9\]\|0\.\[1-9\]\.0/*/' \
  test-gate-0100-hooks.sh
mut M48 tools/hooks/review-receipt.sh \
  's/"\$auth" "\$req"/"$auth" "$need"/' \
  test-gate-0100-hooks.sh
mut M49 tools/hooks/auto-sync-github.sh \
  's/= "0"/= "9"/' \
  test-auto-sync-github.sh
mut M50 tools/hooks/auto-sync-github.sh \
  's/\$\{MEANDERS_CI:-0\}" = "1"/${MEANDERS_CI:-0}" = "9"/' \
  test-auto-sync-github.sh
mut M51 tools/hooks/auto-sync-github.sh \
  's/-n "\$\{CODEBUILD_BUILD_ID:-\}"/-n ""/' \
  test-auto-sync-github.sh
mut M52 tools/hooks/auto-sync-github.sh \
  's/rebase-merge/rebase-never/' \
  test-auto-sync-github.sh
mut M53 tools/hooks/auto-sync-github.sh \
  's/= "main"/!= "never"/' \
  test-auto-sync-github.sh
mut M54 tools/hooks/auto-sync-github.sh \
  's/! git merge-base/false \&\& ! git merge-base/' \
  test-auto-sync-github.sh
mut M55 tools/hooks/auto-sync-github.sh \
  's/--follow-tags //g' \
  test-auto-sync-github.sh
mut M56 tools/hooks/auto-sync-github.sh \
  's/git push /git push --no-verify /g' \
  test-auto-sync-github.sh
mut M57 tools/hooks/auto-sync-github.sh \
  's/--stop/--version/' \
  test-auto-sync-github.sh
mut M58 tools/hooks/auto-sync-github.sh \
  's/"\$hg" < \/dev\/null/true/' \
  test-auto-sync-github.sh
mut M59 tools/hooks/auto-sync-github.sh \
  's/--atomic //g' \
  test-auto-sync-github.sh
mut M60 tools/hooks/auto-sync-github.sh \
  's/\[ -e "\$ir" \] \|\| \[ -L "\$ir" \]/[ -x "$ir" ]/' \
  test-auto-sync-github.sh
mut M61 tools/hooks/check-infer-racerd.sh \
  's/backend\/\*\.java/backend\/*.nope/' \
  test-infer-racerd.sh
mut M62 tools/hooks/check-infer-racerd.sh \
  's/--pulse --racerd/--pulse-only/' \
  test-infer-racerd.sh
mut M63 tools/hooks/check-infer-racerd.sh \
  's/--pulse --racerd/--racerd-only/' \
  test-infer-racerd.sh
mut M64 tools/hooks/check-infer-racerd.sh \
  's/--fail-on-issue //' \
  test-infer-racerd.sh
mut M65 tools/hooks/check-infer-racerd.sh \
  's/die "infer binary not found.*/return 0/' \
  test-infer-racerd.sh
mut M66 tools/hooks/check-infer-racerd.sh \
  's/git show ":\$f" > "\$dest"/cp "$f" "$dest"/' \
  test-infer-racerd.sh
mut M67 tools/hooks/check-infer-racerd.sh \
  's/\[ -n "\$cp" \] \|\| die "empty INFER_CLASSPATH.*/true/' \
  test-infer-racerd.sh
mut M68 tools/hooks/check-infer-racerd.sh \
  's/has_staged_trigger "\$WORK\/staged\.nul" \|\| exit 0/true/' \
  test-infer-racerd.sh
mut M69 tools/hooks/check-infer-racerd.sh \
  's/flock -x 9/true/' \
  test-infer-racerd.sh
mut M70 tools/hooks/check-infer-racerd.sh \
  's/--no-daemon //' \
  test-infer-racerd.sh
mut M71 tools/hooks/check-push.sh \
  's/"\$\{here\}\/check-infer-racerd\.sh" --all/true/' \
  test-infer-racerd.sh
mut M72 tools/hooks/check-push.sh \
  's/-name '\''\*\.java'\''/-name '\''*.nope'\''/' \
  test-infer-racerd.sh
mut M73 tools/hooks/check-push.sh \
  's/"\$\{here\}\/check-heavy-gate\.sh"/true/' \
  test-heavy-gate.sh
mut M74 tools/hooks/check-push.sh \
  's/"\$\{here\}\/review-receipt\.sh" verify-commit "\$c"/true/' \
  test-review-receipt.sh
mut M75 tools/hooks/check-push.sh \
  's/"\$\{here\}\/check-readiness\.sh" --all/true/' \
  test-readiness-mutants.sh
mut M76 tools/hooks/check-push.sh \
  's/"\$\{here\}\/check-readiness\.sh" --commit "\$c"/true/' \
  test-readiness-integration.sh
