#!/usr/bin/env bash
# Integration tests: the real hook scripts together in a scratch repository,
# called the way lefthook calls them (commit-msg gets the message file path,
# pre-push gets refs on stdin).
# REQ: REQ-23-063
# REQ: REQ-23-068
# REQ: REQ-23-070
# REQ: REQ-23-073
# REQ: REQ-23-092
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/readiness-lib.sh"

REV="Reviews: code,performance,architecture,security,tdd"
REV="${REV},observability,qa,docs,maintainability,jit-tests,adversarial"
DOM_SH="Domain-Reviews: privacy-redaction,aegis-lessons"
DOM_J="${DOM_SH},spec-compliance,concurrency-idempotency"
DOM_J="${DOM_J},resilience-fault,caching-consistency"
GATE="Gates-Passed: commit@0.10.0"

hmsg() { # SUBJECT LINES...: a message with the review record
  local s=$1
  shift
  msg "$s" "$REV" "$@"
}
cm() {
  rt_make_rcpt
  OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
    tools/hooks/check-commit-msg.sh "$MSG" 2>&1)
  RC=$?
}
rm_() { ready --message "$MSG"; }
both() { # run commit-msg, then readiness on the same message file
  cm; CRC=$RC; COUT=$OUT; rm_
}
jgood() { good; }
push() { # LOCAL REMOTE: feed one ref line to the pre-push hook
  OUT=$(cd "$FX" && printf 'refs/heads/main %s refs/heads/main %s\n' \
    "$1" "$2" | tools/hooks/check-push.sh 2>&1)
  RC=$?
}
commit_with() { # commit the staged change with the current message file
  if grep -q '^Gates-Passed:' "$MSG" && ! grep -q '^Review-Receipt:' "$MSG"
  then
    rt_append_rcpt
  fi
  g commit -q -F "$MSG"
}

# 1. The three trailers and the Spec trailer live together.
new_fx; sgood; hmsg "feat(beta): add queue" "Spec: REQ-01-002" "$DOM_SH"
both
truth "i1 commit-msg passes on a shell change" test "$CRC" -eq 0
expect "i1 readiness passes after commit-msg" 0
truth "i1 commit-msg appended the gate trailer" grep -q "^$GATE\$" "$MSG"
new_fx; jgood; hmsg "feat(beta): add queue" "Spec: REQ-01-002" "$DOM_J" \
  "GanitEvolve: fx-run"
both
truth "i1 java change passes commit-msg" test "$CRC" -eq 0
expect "i1 java change passes readiness" 0
new_fx; jgood; hmsg "feat(beta): add queue" "Spec: REQ-01-002" "$DOM_J" \
  "GanitEvolve: skipped (plumbing)"
both
truth "i1 skipped plumbing fails commit-msg" test "$CRC" -eq 1
expect "i1 skipped plumbing fails readiness R13" 1 'R13 '
new_fx; jgood; hmsg "feat(beta): add queue" "Spec: REQ-01-002" "$DOM_J"
both
truth "i1 missing GanitEvolve fails commit-msg" test "$CRC" -eq 1
expect "i1 missing GanitEvolve fails readiness R13" 1 'R13 '
new_fx; sgood; hmsg "feat(beta): add queue" "$DOM_SH"
both
truth "i1 missing Spec passes commit-msg" test "$CRC" -eq 0
expect "i1 missing Spec fails readiness" 1 'R7 .*no Spec trailer'
new_fx; sgood; msg "feat(beta): add queue" "Spec: REQ-01-002" "$DOM_SH"
both
truth "i1 missing Reviews fails commit-msg" test "$CRC" -eq 1
expect "i1 readiness is independent of Reviews" 0
new_fx; sgood; hmsg "feat(beta): add queue" "Spec: REQ-01-002"
both
truth "i1 missing Domain-Reviews fails commit-msg" test "$CRC" -eq 1
expect "i1 readiness is independent of Domain-Reviews" 0
new_fx; sgood; hmsg "feat(beta): add queue" "$DOM_SH" "Spec: REQ-01-002" \
  "$GATE"
both
truth "i1 an existing gate trailer is kept once" \
  test "$(grep -c '^Gates-Passed:' "$MSG")" -eq 1
expect "i1 readiness ignores the gate trailer" 0
new_fx; sgood; hmsg "feat(beta): add queue" "Spec: REQ-01-002" "$DOM_SH"
cm
printf 'Owner-Approval: ADR-0001\n' >> "$MSG"
rm_; expect "i1 extra trailers do not disturb readiness" 0
new_fx
docs_change; hmsg "docs: note" "$DOM_SH"
both
truth "i1 docs commit passes commit-msg" test "$CRC" -eq 0
expect "i1 docs commit passes readiness without Spec" 0

# 2. Both stages are real hooks: hook edits need the approval trailer.
new_fx; put tools/hooks/x.sh '#' REQ-01-001
row_code REQ-01-001 "src/Alpha.java, tools/hooks/x.sh"
hmsg "chore(hooks): add x" "Spec: REQ-01-001" "$DOM_SH,spec-compliance" \
  "GanitEvolve: fx-run"
both
truth "i2 commit-msg passes a hook edit" test "$CRC" -eq 0
expect "i2 readiness wants the owner approval" 1 'R11 '
printf 'Owner-Approval: ADR-0001\n' >> "$MSG"; rm_
expect "i2 owner approval passes" 0

# 3. Pipeline author exemptions work in both hooks.
new_fx; pipe_author; g config user.email ci@pipeline.fixture
put src/Beta.java //; g commit -q -m "feat(x): earlier"
orig=$(g rev-parse HEAD); g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat(x): earlier"' "" "This reverts commit $orig."
both
truth "i3 pipeline revert skips commit-msg" test "$CRC" -eq 0
expect "i3 pipeline revert skips readiness" 0
new_fx; put src/Beta.java //; msg 'Revert "feat(x): earlier"'
both
truth "i3 other author revert fails commit-msg" test "$CRC" -eq 1
expect "i3 other author revert is judged by readiness" 1 'R7 '
new_fx; pipe_author; g config user.email ci@pipeline.fixture
g checkout -q -b side; put src/Beta.java //; msg "feat(x): bad"; commit_with
g checkout -q main; docs_change; msg "docs: n"; commit_with
g merge --no-ff --no-commit side >/dev/null
msg "Merge branch side"
both
truth "i3 pipeline merge skips commit-msg" test "$CRC" -eq 0
expect "i3 pipeline merge skips readiness" 0
new_fx; g config user.email ci@pipeline.fixture
put src/Beta.java //; msg 'Revert "feat(x): earlier"'
both
truth "i3 an author not in the list is not exempt (commit-msg)" \
  test "$CRC" -eq 1
expect "i3 an author not in the list is not exempt" 1 'R7 '

# 4. Pre-push: gate trailers and readiness on outgoing commits.
new_fx; base=$(g rev-parse HEAD)
sgood; hmsg "feat(beta): add queue" "Spec: REQ-01-002" "$DOM_SH" "$GATE"
commit_with; push "$(g rev-parse HEAD)" "$base"
truth "i4 good outgoing commit passes the push check" test "$RC" -eq 0
new_fx; base=$(g rev-parse HEAD)
sgood; hmsg "feat(beta): add queue" "$DOM_SH" "$GATE"; commit_with
push "$(g rev-parse HEAD)" "$base"
truth "i4 bad outgoing commit is rejected" test "$RC" -eq 1
truth "i4 the rejection comes from readiness" \
  sh -c "printf '%s\n' \"\$1\" | grep -q 'readiness: R7'" _ "$OUT"
new_fx; base=$(g rev-parse HEAD)
sgood; hmsg "feat(beta): add queue" "Spec: REQ-01-002" "$DOM_SH"
commit_with; push "$(g rev-parse HEAD)" "$base"
truth "i4 missing gate trailer is still rejected" test "$RC" -eq 1
truth "i4 the gate trailer message is kept" \
  sh -c "printf '%s\n' \"\$1\" | grep -q 'Gates-Passed'" _ "$OUT"
new_fx; base=$(g rev-parse HEAD)
put src/Beta.java //; hmsg "feat(x): bad" "$GATE"; commit_with
g rev-parse HEAD > "$FX/tools/hooks/readiness/BASELINE"
docs_change; hmsg "docs: n" "$GATE"; commit_with
push "$(g rev-parse HEAD)" "$base"
truth "i4 history before the baseline is not judged" test "$RC" -eq 0
new_fx; base=$(g rev-parse HEAD)
sed -i '/REQ-01-002/s/ Beta rules |//' "$FX/docs/traceability/01-alpha.md"
g add -A docs; hmsg "docs: break" "$GATE"; commit_with
push "$(g rev-parse HEAD)" "$base"
truth "i4 a broken tree fails the push through --all" test "$RC" -eq 1
new_fx; pipe_author; base=$(g rev-parse HEAD)
put src/Beta.java //; g commit -q -m "feat(x): e"
orig=$(g rev-parse HEAD); base=$orig
g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat(x): e"' "" "This reverts commit $orig."
GIT_AUTHOR_EMAIL=ci@pipeline.fixture g commit -q -F "$MSG"
push "$(g rev-parse HEAD)" "$base"
truth "i4 pipeline revert is exempt from both push checks" test "$RC" -eq 0
new_fx; base=$(g rev-parse HEAD)
push 0000000000000000000000000000000000000000 "$base"
truth "i4 deleting a ref checks nothing" test "$RC" -eq 0

# 5. Pre-push calls --commit per commit and --all once per push.
new_fx; base=$(g rev-parse HEAD)
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s/calls.log"\n' \
  "$RT_WORK" > "$FX/tools/hooks/check-readiness.sh"
chmod +x "$FX/tools/hooks/check-readiness.sh"
for n in 1 2 3; do
  printf '%s\n' "$n" > "$FX/docs/n$n.md"; g add docs
  hmsg "docs: n$n" "$GATE"; commit_with
done
: > "$RT_WORK/calls.log"
push "$(g rev-parse HEAD)" "$base"
truth "i5 stubbed readiness lets the push through" test "$RC" -eq 0
truth "i5 one --commit call per outgoing commit" \
  test "$(grep -c '^--commit ' "$RT_WORK/calls.log")" -eq 3
truth "i5 one --all call per push" \
  test "$(grep -c '^--all$' "$RT_WORK/calls.log")" -eq 1
for sha in $(g rev-list "$base..HEAD"); do
  truth "i5 --commit names $sha" grep -q "^--commit $sha\$" "$RT_WORK/calls.log"
done
new_fx; base=$(g rev-parse HEAD)
printf '#!/usr/bin/env bash\nexit 2\n' > "$FX/tools/hooks/check-readiness.sh"
chmod +x "$FX/tools/hooks/check-readiness.sh"
docs_change; hmsg "docs: n" "$GATE"; commit_with
push "$(g rev-parse HEAD)" "$base"
truth "i5 exit 2 from the readiness script blocks the push" test "$RC" -eq 1
new_fx; base=$(g rev-parse HEAD)
rm "$FX/tools/hooks/check-readiness.sh"
docs_change; hmsg "docs: n" "$GATE"; commit_with
push "$(g rev-parse HEAD)" "$base"
truth "i5 a missing readiness script blocks the push" test "$RC" -eq 1

# 6. The Tier 1 staged check and readiness are independent.
new_fx; sgood; { printf 'x%.0s' $(seq 1 90); printf '\n'; } >> "$FX/lib/beta.sh"
g add lib/beta.sh
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "i6 Tier 1 rejects a long line" 1 'over 80'
hmsg "feat(beta): add queue" "Spec: REQ-01-002" "$DOM_SH"; rm_
expect "i6 readiness does not judge line length" 0

# 7. The real lefthook.yml names the new commands and keeps the old ones.
for k in staged-checks hook-tests readiness-staged readiness-message \
  readiness-tests message-and-trailer gate-trailers; do
  truth "i7 lefthook.yml has $k" grep -q "^    $k:" "$RT_ROOT/lefthook.yml"
done
truth "i7 lefthook.yml is valid" \
  sh -c "cd '$RT_ROOT' && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory \
    GIT_CONFIG_VALUE_0='*' '$RT_BIN/lefthook' validate >/dev/null 2>&1"
truth "i7 readiness-staged runs --staged" \
  grep -q 'check-readiness.sh --staged' "$RT_ROOT/lefthook.yml"
truth "i7 readiness-message runs --message {1}" \
  grep -q 'check-readiness.sh --message {1}' "$RT_ROOT/lefthook.yml"

# 8. A real git commit --amend (no lefthook): the commit-msg hook finds the
# amend through the parent process and judges the full change (B3).
install_msg_hook() {
  printf '#!/bin/sh\nexec tools/hooks/check-readiness.sh --message "$1"\n' \
    > "$FX/.git/hooks/commit-msg"
  chmod +x "$FX/.git/hooks/commit-msg"
}
amend_msg() { OUT=$(cd "$FX" && git commit -q --amend -F "$MSG" 2>&1); RC=$?; }
new_fx; install_msg_hook; sgood; msg "feat(beta): add queue" "Spec: REQ-01-002"
commit_with
printf 'more\n' >> "$FX/lib/beta.sh"; g add lib/beta.sh
amend_msg; expect "i8 fixed-up amend passes" 0
new_fx; sgood; msg "feat(beta): add queue"; commit_with; install_msg_hook
msg "feat(beta): reworded"; amend_msg
expect "i8 message-only amend of an untraced commit fails" 1 'R7 .*no Spec'
new_fx; install_msg_hook; sgood; msg "feat(beta): add queue" "Spec: REQ-01-002"
commit_with; msg "feat(beta): reworded" "Spec: REQ-01-002"; amend_msg
expect "i8 message-only amend of a traced commit passes" 0
new_fx; install_msg_hook; sgood; msg "feat(beta): add queue" "Spec: REQ-01-002"
commit_with; printf 'more\n' >> "$FX/lib/beta.sh"; g add lib/beta.sh
msg "feat(beta): second" "Spec: REQ-01-002"
OUT=$(cd "$FX" && git commit -q -F "$MSG" 2>&1); RC=$?
expect "i8 a normal commit is not treated as an amend" 1 'R10 .*not staged'

# 9. Abbreviated --amend counts, and a message text never does (N2, N3).
for opt in --am --ame --amen --amend; do
  new_fx; install_msg_hook; sgood
  msg "feat(beta): add queue" "Spec: REQ-01-002"
  commit_with; printf 'more\n' >> "$FX/lib/beta.sh"; g add lib/beta.sh
  OUT=$(cd "$FX" && git commit -q "$opt" -F "$MSG" 2>&1); RC=$?
  expect "i9 git commit $opt is an amend" 0
done
new_fx; install_msg_hook; sgood; msg "feat(beta): add queue" "Spec: REQ-01-002"
commit_with; printf 'more\n' >> "$FX/lib/beta.sh"; g add lib/beta.sh
OUT=$(cd "$FX" && git commit -q -m "feat(beta): second" \
  -m "Spec: REQ-01-002" -m --amend 2>&1); RC=$?
expect "i9 a message text --amend is not an amend" 1 'R10 .*not staged'

# --amend after -m values is still an amend (round 3).
new_fx; install_msg_hook; sgood
msg "feat(beta): add queue" "Spec: REQ-01-002"
commit_with; printf 'more\n' >> "$FX/lib/beta.sh"; g add lib/beta.sh
OUT=$(cd "$FX" && git commit -q -m "feat(beta): add queue" \
  -m "Spec: REQ-01-002" --amend 2>&1); RC=$?
expect "i10 git commit -m x --amend is an amend" 0
new_fx; install_msg_hook; sgood
msg "feat(beta): add queue" "Spec: REQ-01-002"
commit_with; printf 'more\n' >> "$FX/lib/beta.sh"; g add lib/beta.sh
OUT=$(cd "$FX" && git commit -q -am "feat(beta): add queue" \
  -m "Spec: REQ-01-002" --amend 2>&1); RC=$?
expect "i10 a -am cluster takes its value and --amend still counts" 0

rt_summary "test-readiness-integration"
