# Readiness test cases for the review findings: revert shape, odd path
# names, amend, case-insensitive paths, anchored ignores, fake merges.
# REQ: REQ-23-073
# REQ: REQ-23-071
# Sourced by test-readiness.sh after readiness-lib.sh and the other cases.

# B1: a revert is a Revert subject plus a This reverts commit line.
new_fx; good; g commit -q -F "$MSG"; orig=$(g rev-parse HEAD)
put src/Gamma.java //
msg "feat(x): sneaky" "This reverts commit $orig."
tm "b1 reverts line on another subject does not exempt" 1 'R7 .*no Spec'
new_fx; good; g commit -q -F "$MSG"; orig=$(g rev-parse HEAD)
put src/Beta2.java // REQ-01-002
msg "feat(x): sneaky" "Spec: REQ-01-002" "This reverts commit $orig."
tm "b1 reverts line on another subject keeps R10" 1 'R10 .*not staged'
new_fx; put src/Beta.java //
msg 'Revert "feat(x): y"'
tm "b1 Revert subject without the line has its own message" 1 \
  'R7 .*Revert.*This reverts commit'
new_fx; good; g commit -q -F "$MSG"; g revert --no-edit HEAD >/dev/null
ready --commit HEAD; expect "b1 a real revert is still exempt" 0

# B2: names that git would quote cannot slip past R7 and R11.
for name in 'src/a"b.java' $'src/a\tb.java' $'src/a\nb.java' 'src/a\b.java'; do
  new_fx; put "$name" //; msg "feat(x): y"
  tm "b2 odd name needs a Spec trailer" 1 'R7 .*no Spec'
  g commit -q -F "$MSG"; ready --commit HEAD
  expect "b2 odd name in --commit" 1 'R7 .*no Spec'
  refute "b2 printed names have no control characters" $'\t'
done
new_fx; put $'tools/hooks/a\tb.sh' '#'; msg "feat(x): y"
tm "b2 hook path with a tab fails R11" 1 'R11 '
new_fx; put 'tools/hooks/a"b.sh' '#'; msg "feat(x): y"
tm "b2 hook path with a quote fails R11" 1 'R11 '
new_fx; good; put 'src/q"x.java' // REQ-01-002
tm "b2 odd name with annotation passes" 0
new_fx; good; g rm -q -f --cached src/test/BetaTest.java
put 'lib/tests/b c[1].sh' '#' REQ-01-002
tm "n1 test path with space and glob characters" 0
new_fx; printf 'x\n' > "$FX/docs/$(printf 'a\tb').md"; g add docs
ta "b2 tab in a docs file name is fine outside the rule dirs" 0
new_fx; printf 'x\n' > "$FX/docs/traceability/$(printf 'a\tb').md"
g add docs; t "b2 tab in a traceability file name stops the check" 2 'E0 '

# B3: an amend is judged against HEAD^.
new_fx; good; g commit -q -F "$MSG"
printf 'more\n' >> "$FX/src/Beta.java"; g add src/Beta.java
ready --message "$MSG"
expect "b3 without amend detection the fix-up lacks its row" 1 'R10 '
tma "b3 fixed-up amend with its updated row passes" 0
g commit -q --amend -F "$MSG"; ready --commit HEAD
expect "b3 --commit agrees with the amend verdict" 0
new_fx; sgood; msg "feat(beta): add queue"; g commit -q -F "$MSG"
ready --message "$MSG"
expect "b3 message-only amend looks like docs without detection" 0
tma "b3 message-only amend is judged on the full change" 1 'R7 .*no Spec'
new_fx; sgood; msg "feat(beta): add queue" "Spec: REQ-01-002"
g commit -q -F "$MSG"; msg "feat(beta): add queue, reworded" "Spec: REQ-01-002"
tma "b3 message-only amend of a traced commit passes" 0
new_fx; good; g commit -q -F "$MSG"; g rm -q -f src/test/BetaTest.java
tma "b3 amend that removes the test fails R9" 1 'R9 '

# B4: paths compare in lower case.
for name in src/web/Foo.JAVA src/web/a.Sql src/web/X.TS web/Foo.JAVA; do
  new_fx; put "$name" //; msg "feat(x): y"
  tm "b4 $name is code" 1 'R7 .*no Spec'
done
new_fx; good; put src/web/Foo.JAVA //
tm "b4 upper-case extension needs an annotation" 1 'R8 .*Foo.JAVA'
new_fx; good; put src/web/Foo.JAVA // REQ-01-002; tm "b4 annotated" 0
new_fx; docs_change; put Src/Main.java //; msg "feat(x): y"
tm "b4 upper-case directory is code" 1 'R7 '
new_fx; hook TOOLS/Hooks/x.sh; tm "b4 upper-case hook path needs approval" 1 \
  'R11 '
new_fx; hook LEFTHOOK.YML; tm "b4 upper-case lefthook.yml needs approval" 1 \
  'R11 '
new_fx; good; g rm -q -f --cached src/test/BetaTest.java
put core/Tests/B.java // REQ-01-002; tm "b4 mixed-case test directory" 0

# N2: ignore patterns are anchored.
new_fx; docs_change; put src/main/java/com/x/target/Foo.java //
msg "feat(x): y"
tm "n2 a deep target directory is not ignored" 1 'R7 '
for p in build/out.java backend/build/x.java frontend/dist/a.ts \
  tools/node_modules/x.js backend/target/y.java; do
  new_fx; docs_change; put "$p" //; msg "chore: generated"
  tm "n2 $p is ignored" 0
done

# Gap 1: a Merge subject that is not a merge is judged normally.
new_fx; pipe_author; put src/Beta.java //; msg "Merge x"
GIT_AUTHOR_EMAIL=ci@pipeline.fixture g commit -q -F "$MSG"
ready --commit HEAD; expect "gap1 fake merge by a pipeline author" 1 'R7 '
new_fx; pipe_author; g config user.email ci@pipeline.fixture
put src/Beta.java //; msg "Merge x"
tm "gap1 fake merge in --message" 1 'R7 '
new_fx; pipe_author; g config user.email ci@pipeline.fixture
put src/Beta.java //; msg 'Revert "x"'
tm "gap1 a bare pipeline revert subject is not exempt" 1 'R7 '
new_fx; pipe_author; g config user.email ci@pipeline.fixture
put src/Beta.java //; g commit -q -m "feat(x): earlier"
orig=$(g rev-parse HEAD)
g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat(x): earlier"' "" "This reverts commit $orig."
tm "gap1 a genuine pipeline revert stays exempt" 0

# Round 2, B1: a test counts only if it exists after the change.
new_fx; good; g commit -q -F "$MSG"
printf 'more\n' >> "$FX/src/Beta.java"; g add src/Beta.java
cell 01 REQ-01-002 5 "Another edge text for this row."
g rm -q -f src/test/BetaTest.java; msg "fix(beta): y" "Spec: REQ-01-002"
tm "r2b1 deleting the only test fails R9" 1 'R9 .*REQ-01-002'
tc "r2b1 deleting the only test fails R9 in --commit" 1 'R9 '
new_fx; good; g commit -q -F "$MSG"
printf 'more\n' >> "$FX/src/Beta.java"; g add src/Beta.java
cell 01 REQ-01-002 5 "Another edge text for this row."
g mv src/test/BetaTest.java docs/BetaTest.md; msg "fix(beta): y" \
  "Spec: REQ-01-002"
tm "r2b1 moving the only test out of the test paths fails R9" 1 'R9 '
new_fx; good; g commit -q -F "$MSG"
printf 'more\n' >> "$FX/src/Beta.java"; g add src/Beta.java
cell 01 REQ-01-002 5 "Another edge text for this row."
g mv src/test/BetaTest.java src/test/BetaMovedTest.java
msg "fix(beta): y" "Spec: REQ-01-002" "GanitEvolve: fx-run"
tm "r2b1 moving a test to another test path passes" 0

# Round 2, B2: every hook configuration name is code and a hook file.
for p in lefthook.yaml lefthook-local.yml .lefthook.yml .lefthook-local.yaml \
  sub/dir/Lefthook.YML .githooks/pre-commit .githooks/x/pre-push \
  .claude/settings.json .claude/settings.local.json; do
  new_fx; put "$p" '#'; msg "chore: x"
  tm "r2b2 $p is code" 1 'R7 .*no Spec'
  new_fx; hook "$p"; tm "r2b2 $p is a hook file" 1 'R11 '
  new_fx; hook "$p" "Owner-Approval: ADR-0001"
  tm "r2b2 $p passes with approval" 0
done
new_fx; docs_change; put notes/hookleft.txt '#'; msg "docs: x"
tm "r2b2 a name without lefthook is not a hook file" 0

# Round 2, B3: only a genuine revert is exempt from R8 to R10.
new_fx; good; g commit -q -F "$MSG"; orig=$(g rev-parse HEAD)
g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat(beta): add queue"' "" "This reverts commit $orig."
tm "r2b3 a genuine revert passes" 0
put src/Evil.java //
tm "r2b3 a revert that also adds a file is an ordinary commit" 1 \
  'R7 .*no Spec'
new_fx; good; g commit -q -F "$MSG"; orig=$(g rev-parse HEAD)
g revert --no-commit HEAD >/dev/null 2>&1
g checkout -q HEAD -- src/test/BetaTest.java
msg 'Revert "feat(beta): add queue"' "" "This reverts commit $orig."
tm "r2b3 a partial revert is an ordinary commit" 1 'R7 .*no Spec'
new_fx; good; g commit -q -F "$MSG"; orig=$(g rev-parse HEAD)
g revert --no-commit HEAD >/dev/null 2>&1
printf 'edit\n' >> "$FX/src/Beta.java"; g add src/Beta.java
msg 'Revert "feat(beta): add queue"' "" "This reverts commit $orig."
tm "r2b3 a revert that edits a restored file is ordinary" 1 'R7 .*no Spec'

# Round 2, N3: the override prints a warning.
new_fx; good; g commit -q -F "$MSG"
printf 'more\n' >> "$FX/src/Beta.java"; g add src/Beta.java
tma "r2n3 READINESS_AMEND prints a warning" 0 'READINESS_AMEND'
