#!/usr/bin/env bash
# End-to-end tests: real git, real lefthook hooks, a local bare remote.
# REQ: REQ-17-068
# REQ: REQ-23-063
# REQ: REQ-23-065
# REQ: REQ-23-068
# REQ: REQ-23-070
# REQ: REQ-23-073
# REQ: REQ-23-092
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/readiness-lib.sh"

if [ ! -x "$RT_BIN/lefthook" ]; then
  echo "FAIL: lefthook is missing at $RT_BIN/lefthook"
  echo "test-readiness-e2e: 0 passed, 1 failed"
  exit 1
fi
export PATH="$RT_BIN:$PATH"
export MEANDERS_AUTO_SYNC=0

REV="Reviews: code,performance,architecture,security,tdd"
REV="${REV},observability,qa,docs,maintainability,jit-tests,adversarial"
DOM="Domain-Reviews: privacy-redaction,aegis-lessons"
DOMH="${DOM},spec-compliance"

# The hook-test commands run from run-all.sh, not inside fixtures.
trim_config() {
  awk '/^    (hook-tests|readiness-tests):/ { skip = 1; next }
    skip && /^      / { next }
    { skip = 0; print }' "$FX/lefthook.yml" > "$FX/lefthook.new"
  mv "$FX/lefthook.new" "$FX/lefthook.yml"
}
e2e_fx() { # [pipe]: real hooks and a bare remote; pipe adds an author
  new_fx
  [ "${1:-}" = pipe ] && pipe_author
  mkdir -p "$FX/.claude" "$RT_WORK/rcpt$RT_N"
  cp -R "$RT_ROOT/.claude/skills" "$FX/.claude/skills"
  cp "$RT_ROOT/tools/hooks/auto-sync-github.sh" "$FX/tools/hooks/"
  RDIR="$RT_WORK/rcpt$RT_N"
  REMOTE=$RT_WORK/remote$RT_N.git
  git init -q --bare -b main "$REMOTE"
  g remote add origin "$REMOTE"
  g push -q origin main
  trim_config
  LOG=$(cd "$FX" && lefthook install 2>&1); LRC=$?
}
make_rcpt() { # [amend]
  local am=0 s ss n=0
  [ "${1:-}" = amend ] && am=1
  (cd "$FX" && MEANDERS_AMEND=$am MEANDERS_RECEIPT_DIR="$RDIR" \
    MEANDERS_AUTHOR_SESSION="e2e-a" \
    tools/hooks/review-receipt.sh init >/dev/null 2>&1) || return 0
  for s in $(cd "$FX" && MEANDERS_AMEND=$am \
    tools/hooks/review-receipt.sh required 2>/dev/null); do
    n=$((n + 1)); ss="e2e-r$n"; [ "$s" = adversarial ] && ss="e2e-adv"
    (cd "$FX" && MEANDERS_AMEND=$am MEANDERS_RECEIPT_DIR="$RDIR" \
      tools/hooks/review-receipt.sh record --skill "$s" \
      --verdict PASS --session "$ss" >/dev/null 2>&1) || true
  done
}
hm() { msg "$1" "$REV" "${@:2}"; }
ec() { # commit the staged change through the real hooks
  make_rcpt
  if grep -q '^GanitEvolve: fx-run$' "$MSG" 2>/dev/null; then
    rt_make_ev fx-run
  fi
  OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
    MEANDERS_EVIDENCE_DIR="$EDIR" git commit -q -F "$MSG" 2>&1); RC=$?
}
ep() { # push through the real pre-push hook
  OUT=$(cd "$FX" && git push origin main 2>&1); RC=$?
}
plain_commit() { # a commit that bypasses hooks by using plumbing
  local tree c
  tree=$(g write-tree)
  c=$(g commit-tree "$tree" -p HEAD -F "$MSG")
  g update-ref refs/heads/main "$c"
}
plain_commit_rcpt() {
  local trl
  make_rcpt
  trl=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
    tools/hooks/review-receipt.sh verify-staged "" 2>/dev/null || true)
  [ -n "$trl" ] && printf '%s\n' "$trl" >> "$MSG"
  plain_commit
}
head_is() { [ "$(g rev-parse HEAD)" = "$1" ]; }

e2e_fx
truth "e1 lefthook install succeeded" test "$LRC" -eq 0
truth "e1 pre-commit hook exists" test -x "$FX/.git/hooks/pre-commit"
truth "e1 commit-msg hook exists" test -x "$FX/.git/hooks/commit-msg"
truth "e1 pre-push hook exists" test -x "$FX/.git/hooks/pre-push"
truth "e1 post-commit hook exists" test -x "$FX/.git/hooks/post-commit"

# A docs-only commit passes.
e2e_fx; before=$(g rev-parse HEAD); docs_change; hm "docs: add a note" "$DOM"
ec; expect "e2 docs-only commit passes" 0
truth "e2 the commit exists" test "$(g rev-list --count HEAD)" -eq 2
truth "e2 the gate trailer was added" \
  sh -c "git -C '$FX' log -1 --format=%B | grep -q '^Gates-Passed:'"

# A code commit without Spec fails.
e2e_fx; before=$(g rev-parse HEAD); sgood; hm "feat(beta): add queue" "$DOM"
ec; expect "e3 code commit without Spec fails" 1 'readiness: R7'
truth "e3 no commit was made" head_is "$before"

# With Spec but no test it fails.
e2e_fx; before=$(g rev-parse HEAD)
put lib/beta.sh '#' REQ-01-002; row_code REQ-01-002 lib/beta.sh
hm "feat(beta): add queue" "Spec: REQ-01-002" "$DOM"
ec; expect "e4 Spec without a test fails" 1 'readiness: R9 .*REQ-01-002'
truth "e4 no commit was made" head_is "$before"

# A fully traced commit passes.
e2e_fx; before=$(g rev-parse HEAD); sgood
hm "feat(beta): add queue" "Spec: REQ-01-002" "$DOM"
ec; expect "e5 fully traced commit passes" 0
truth "e5 the commit exists" test "$(g rev-list --count HEAD)" -eq 2

# A traceability break is caught before the commit by readiness-staged.
e2e_fx; before=$(g rev-parse HEAD)
edt 01 '/REQ-01-002/s/ Beta rules |//'; hm "docs: break a row" "$DOM"
ec; expect "e6 broken row is blocked at pre-commit" 1 'readiness: R1 '
truth "e6 no commit was made" head_is "$before"
e2e_fx; before=$(g rev-parse HEAD)
eds 01 's/^Open questions: none\./Open questions: which one?/'
hm "docs: open question" "$DOM"
ec; expect "e6 open question is blocked at pre-commit" 1 'readiness: R3 '

# A hook edit needs an accepted owner ADR.
e2e_fx; before=$(g rev-parse HEAD)
put tools/hooks/x.sh '#' REQ-01-001
row_code REQ-01-001 "src/Alpha.java, tools/hooks/x.sh"
hm "chore(hooks): add x" "Spec: REQ-01-001" "GanitEvolve: fx-run" "$DOMH"
ec; expect "e7 hook edit without approval fails" 1 'readiness: R11 '
truth "e7 no commit was made" head_is "$before"
hm "chore(hooks): add x" "Spec: REQ-01-001" "GanitEvolve: fx-run" \
  "Owner-Approval: ADR-0002" "$DOMH"
ec; expect "e7 proposed adr fails" 1 'readiness: R11 '
hm "chore(hooks): add x" "Spec: REQ-01-001" "GanitEvolve: fx-run" \
  "Owner-Approval: ADR-0003" "$DOMH"
ec; expect "e7 agent-decided adr fails" 1 'readiness: R11 '
hm "chore(hooks): add x" "Spec: REQ-01-001" "GanitEvolve: fx-run" \
  "Owner-Approval: ADR-0001" "$DOMH"
ec; expect "e7 accepted owner adr passes" 0
truth "e7 the commit exists" test "$(g rev-list --count HEAD)" -eq 2

# Revert exemptions.
e2e_fx pipe
put lib/bad.sh '#'; hm "feat(x): bad"; plain_commit
bad=$(g rev-parse HEAD)
g config user.email ci@pipeline.fixture
g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat(x): bad"' "" "This reverts commit $bad."; ec
expect "e8 pipeline revert passes both hooks" 0
truth "e8 the revert commit exists" test "$(g rev-list --count HEAD)" -eq 4
e2e_fx
put lib/bad.sh '#'; hm "feat(x): bad"; plain_commit
bad=$(g rev-parse HEAD)
g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat(x): bad"' "" "This reverts commit $bad."; ec
truth "e8 other author revert is stopped by the hooks" test "$RC" -ne 0
truth "e8 no revert commit was made" test "$(g rev-list --count HEAD)" -eq 2
OUT=$(cd "$FX" && tools/hooks/check-readiness.sh --message "$MSG" 2>&1)
RC=$?
expect "e8 a revert of an untrailed commit needs its own trailer" 1 \
  'readiness: R7 .*no Spec trailer'
e2e_fx; sgood; hm "feat(beta): add queue" "Spec: REQ-01-002" "$DOM"; ec
orig=$(g rev-parse HEAD)
g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat(beta): add queue"' "" "This reverts commit $orig."
plain_commit; ready --commit HEAD
expect "e8 revert takes its Spec ids from the reverted commit" 0
truth "e8 the revert exists" test "$(g rev-list --count HEAD)" -eq 3

# An amend through the real hooks is judged against HEAD^ (B3).
e2e_fx; sgood; hm "feat(beta): add queue" "Spec: REQ-01-002" "$DOM"; ec
printf 'more\n' >> "$FX/lib/beta.sh"; g add lib/beta.sh
make_rcpt amend
OUT=$(cd "$FX" && MEANDERS_AMEND=1 MEANDERS_RECEIPT_DIR="$RDIR" \
  git commit -q --amend -F "$MSG" 2>&1); RC=$?
expect "e13 fixed-up amend with its updated row passes" 0
truth "e13 the amend replaced the commit" \
  test "$(g rev-list --count HEAD)" -eq 2
e2e_fx; sgood; hm "feat(beta): add queue" "$DOM"; plain_commit
before=$(g rev-parse HEAD)
hm "feat(beta): add queue, reworded" "$DOM"
make_rcpt amend
OUT=$(cd "$FX" && MEANDERS_AMEND=1 MEANDERS_RECEIPT_DIR="$RDIR" \
  git commit -q --amend -F "$MSG" 2>&1); RC=$?
expect "e13 message-only amend of an untraced commit is rejected" 1 \
  'readiness: R7'
truth "e13 the commit did not change" head_is "$before"

# Push: a bad outgoing commit is rejected, a good one goes through.
e2e_fx; remote_before=$(git -C "$REMOTE" rev-parse main)
sgood; hm "feat(beta): add queue" "$DOM" "Gates-Passed: commit@0.4.0"
plain_commit; ep
expect "e9 bad outgoing commit is rejected" 1 'readiness: R7'
truth "e9 the remote did not move" \
  test "$(git -C "$REMOTE" rev-parse main)" = "$remote_before"
e2e_fx; sgood; hm "feat(beta): add queue" "Spec: REQ-01-002" "$DOM"; ec
ep; expect "e9 good outgoing commit is pushed" 0
truth "e9 the remote has the commit" \
  test "$(git -C "$REMOTE" rev-parse main)" = "$(g rev-parse HEAD)"
e2e_fx; docs_change; hm "docs: note" "$DOM" "Gates-Passed: commit@9.9.9"
plain_commit; ep; expect "e9 unknown gate version is rejected" 1 'Gates-Passed'
e2e_fx; docs_change; hm "docs: note" "$DOM"; plain_commit
ep; expect "e9 missing gate trailer is rejected" 1 'Gates-Passed'

# Push: a broken tree fails through --all even for a docs-only commit.
e2e_fx
sed -i '/REQ-01-002/s/ Beta rules |//' "$FX/docs/traceability/01-alpha.md"
g add -A docs; hm "docs: break a row" "$DOM" "Gates-Passed: commit@0.4.0"
plain_commit; ep; expect "e10 broken tree fails the push" 1 'readiness: R1 '

# A docs-only commit does not run the staged tree rules (glob).
e2e_fx
sed -i '/REQ-01-002/s/ Beta rules |//' "$FX/docs/traceability/01-alpha.md"
g add -A docs; hm "docs: break a row" "$DOM" "Gates-Passed: commit@0.4.0"
plain_commit
printf 'q\n' > "$FX/docs/other.md"; g add docs/other.md
hm "docs: unrelated" "$DOM"; ec
expect "e11 commit outside spec and traceability is not blocked" 0

# Baseline: older history is not judged on push.
e2e_fx; put src/Beta.java //; hm "feat(x): bad" "$DOM" \
  "Gates-Passed: commit@0.4.0"; plain_commit_rcpt
g rev-parse HEAD > "$FX/tools/hooks/readiness/BASELINE"
docs_change; hm "docs: note" "$DOM"; ec
ep; expect "e12 history before the baseline is skipped" 0
truth "e12 the remote has the new head" \
  test "$(git -C "$REMOTE" rev-parse main)" = "$(g rev-parse HEAD)"
e2e_fx; put src/Beta.java //; hm "feat(x): bad" "$DOM" \
  "Gates-Passed: commit@0.4.0"; plain_commit_rcpt
ep; expect "e12 without the baseline the same push is rejected" 1 'R7 '

# Push: readiness runs on pipeline-author revert commits too (round 3).
e2e_fx pipe; sgood
hm "feat(beta): add queue" "Spec: REQ-01-002" "$DOM" \
  "Gates-Passed: commit@0.4.0"; plain_commit_rcpt; ep
good=$(g rev-parse HEAD)
g config user.email ci@pipeline.fixture
g revert --no-commit HEAD >/dev/null 2>&1
put src/Evil.java //
msg 'Revert "feat(beta): add queue"' "" "This reverts commit $good."
plain_commit; ep
expect "e14 pipeline revert with extra code is rejected at push" 1 \
  'readiness: R7'
e2e_fx pipe; sgood
hm "feat(beta): add queue" "Spec: REQ-01-002" "$DOM" \
  "Gates-Passed: commit@0.4.0"; plain_commit_rcpt; ep
good=$(g rev-parse HEAD)
g config user.email ci@pipeline.fixture
g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat(beta): add queue"' "" "This reverts commit $good."
plain_commit; ep
expect "e14 a genuine pipeline revert passes at push" 0

rt_summary "test-readiness-e2e"
