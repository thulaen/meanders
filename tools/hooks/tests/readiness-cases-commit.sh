# Readiness test cases 8 to 12: the commit rules R7 to R11.
# REQ: REQ-23-065
# REQ: REQ-23-066
# REQ: REQ-23-067
# REQ: REQ-23-068
# REQ: REQ-23-071
# Sourced by test-readiness.sh after readiness-lib.sh.

good2() { # a change that spans two parts
  good
  put src/Gamma.java // REQ-02-001
  put src/test/GammaTest.java // REQ-02-001
  row_code REQ-02-001 src/Gamma.java
  msg "feat(x): two parts" "Spec: REQ-01-002, REQ-02-001" \
    "GanitEvolve: fx-run"
}
hook() { # PATH [TRAILER...]: a hook change that cites REQ-01-001.
  local p=$1
  shift
  put "$p" '#' REQ-01-001
  row_code REQ-01-001 "src/Alpha.java, $p"
  msg "chore(hooks): change" "Spec: REQ-01-001" "GanitEvolve: fx-run" "$@"
}

# Case 8: R7 spec trailer.
new_fx; good; msg "feat(beta): add queue"
tm "c8 java change without trailer" 1 'R7 message:1 .*no Spec trailer'
new_fx; docs_change; msg "docs: add a note"
tm "c8 docs-only commit passes" 0
new_fx; good; msg "feat(beta): x" "Spec: REQ-01-099"
tm "c8 unknown id" 1 'R7 .*REQ-01-099.*unknown'
new_fx; good; cell 01 REQ-01-002 2 "Withdrawn: dropped."
tm "c8 withdrawn id" 1 'R7 .*REQ-01-002.*withdrawn'
new_fx; good; eds 01 's/^Status: .*/Status: Draft for owner review/'
tm "c8 id in a draft part" 1 'R6 .*REQ-01-002'
new_fx; good; msg "feat(beta): x" "Spec: REQ-01-002" "Spec: REQ-01-002"
tm "c8 two trailers" 1 'R7 .*more than one'
new_fx; good; msg "feat(beta): x" "Spec: REQ-1-2"
tm "c8 malformed id in trailer" 1 'R7 .*malformed'
new_fx; good; msg "feat(beta): x" "Spec:"
tm "c8 empty trailer" 1 'R7 .*no Spec trailer'
new_fx; good2; tm "c8 change spanning two parts" 0
new_fx; good2; eds 02 's/^Status: .*/Status: Draft for owner review/'
tm "c8 each part must pass" 1 'R6 .*REQ-02-001'
new_fx; good2; msg "feat(x): two" "Spec: REQ-01-002"
tm "c8 every part must be cited" 1 'R8 '
new_fx; good; msg "feat(x): y" "# Spec: REQ-01-099" "Spec: REQ-01-002" \
  "GanitEvolve: fx-run"
tm "c8 comment lines in the message are ignored" 0
new_fx; good; sed -i 's/$/\r/' "$MSG"
tm "c8 CRLF message" 0
new_fx; good; msg "feat(x): y" "spec: REQ-01-002"
tm "c8 trailer key is case sensitive" 1 'R7 .*no Spec trailer'
new_fx; docs_change; put gen/out.java //; msg "chore: generated"
tm "c8 ignore list files are not code" 0
new_fx; docs_change; put src/gen2.java //; msg "chore: generated"
tm "c8 files off the ignore list are code" 1 'R7 '
new_fx; docs_change; g rm -q src/Alpha.java; msg "chore: remove"
tm "c8 deleting code needs a trailer" 1 'R7 .*no Spec trailer'
new_fx; docs_change; printf '{}\n' > "$FX/package.json"; g add package.json
msg "build: add package"
tm "c8 package.json is code" 1 'R7 '
new_fx; docs_change; printf 'x\n' > "$FX/README.md"; g add README.md
printf 'x\n' > "$FX/xenforo.txt"; g add xenforo.txt; msg "docs: more"
tm "c8 root markdown and root text are not code" 0
new_fx; docs_change; mkdir -p "$FX/xenforo"; printf 'x\n' > "$FX/xenforo/a.txt"
g add xenforo/a.txt; msg "feat: addon"
tm "c8 xenforo path is code" 1 'R7 '
new_fx; docs_change; printf 'x\n' > "$FX/Dockerfile.dev"; g add Dockerfile.dev
msg "build: image"
tm "c8 Dockerfile is code" 1 'R7 '

# Case 9: R8 annotation.
new_fx; good; put src/Beta.java //; tm "c9 no annotation" 1 \
  'R8 src/Beta.java:[0-9]+ .*no annotation'
new_fx; good; put src/Beta.java // REQ-01-002 REQ-02-001
tm "c9 annotation not in the trailer" 1 'R8 .*REQ-02-001.*not cited'
new_fx; good
printf '// implements REQ-01-002 as described\n' > "$FX/src/Beta.java"
g add src/Beta.java; tm "c9 id in prose is not an annotation" 1 'R8 .*no annot'
new_fx; good; put src/Beta.java '#' REQ-01-002
tm "c9 wrong comment form for the type" 1 'R8 .*no annotation'
new_fx; good; put src/Beta.java '//' REQ-01-002; tm "c9 file with both" 0
new_fx; good; put src/Beta.java '/*' REQ-01-002
tm "c9 block comment is wrong for java" 1 'R8 '
new_fx; good; printf 'x\n' > "$FX/package.json"; g add package.json
tm "c9 package.json needs no annotation" 0
new_fx; good; printf "x\n" > "$FX/src/notes.md"
g add src/notes.md; tm "c9 markdown is exempt from R8" 0
new_fx; good; put gen/out.java //; tm "c9 ignored file needs no annotation" 0
for spec in "a.ts //" "a.tsx //" "a.php //" "a.gradle //" "a.css /*" \
  "a.sql --" "a.sh #" "a.yml #" "a.yaml #" "a.rego #" "Dockerfile #" \
  "GATE_VERSION #"; do
  read -r name mk <<< "$spec"
  new_fx; good; put "src/web/$name" "$mk" REQ-01-002
  tm "c9 type $name passes with its comment form" 0
  new_fx; good; put "src/web/$name" "$mk"
  tm "c9 type $name fails without annotation" 1 'R8 .*no annotation'
done
new_fx; good; put src/web/a.sql '//' REQ-01-002
tm "c9 sql needs dashes" 1 'R8 '
new_fx; good; put src/web/a.css '//' REQ-01-002
tm "c9 css needs block comments" 1 'R8 '

# Case 10: R9 tests exist.
new_fx; put src/Beta.java // REQ-01-002; row_code REQ-01-002 src/Beta.java
msg "feat(x): y" "Spec: REQ-01-002"
tm "c10 no test for the id" 1 'R9 .*REQ-01-002'
new_fx; put src/Alpha.java // REQ-01-001
row_code REQ-01-001 "src/Alpha.java, src/More.java"
msg "fix(x): y" "Spec: REQ-01-001" "GanitEvolve: fx-run"
tm "c10 test in HEAD passes" 0
new_fx; put src/Beta.java // REQ-01-002; put src/Util.java // REQ-01-002
row_code REQ-01-002 src/Beta.java; msg "feat(x): y" "Spec: REQ-01-002"
tm "c10 annotation outside a test path" 1 'R9 '
new_fx; good; put src/test/BetaTest.java '#' REQ-01-002
tm "c10 wrong comment form in a test" 1 'R9 '
for spec in "src/test/B.java //" "lib/tests/b.sh #" "web/b.test.ts //" \
  "core/BTest.java //" "web/b.spec.ts //"; do
  read -r name mk <<< "$spec"
  new_fx; good; g rm -q -f --cached src/test/BetaTest.java
  put "$name" "$mk" REQ-01-002
  tm "c10 test path pattern $name" 0
done
new_fx; good; g rm -q -f --cached src/test/BetaTest.java
put src/testing/B.java // REQ-01-002
tm "c10 path that is not a test pattern" 1 'R9 '

# Case 11: R10 code column.
new_fx; put src/Beta.java // REQ-01-002
put src/test/BetaTest.java // REQ-01-002
msg "feat(x): y" "Spec: REQ-01-002"
tm "c11 code cell says none yet" 1 'R10 .*REQ-01-002.*Code cell'
new_fx; good; tm "c11 updated row passes" 0
new_fx; put src/Alpha.java // REQ-01-001; msg "fix(x): y" "Spec: REQ-01-001"
tm "c11 row not staged in the same commit" 1 'R10 .*REQ-01-001.*not staged'
new_fx; put src/Beta.java // REQ-01-002
put src/test/BetaTest.java // REQ-01-002
cell 01 REQ-01-002 5 "Another edge text for this row."
msg "feat(x): y" "Spec: REQ-01-002"
tm "c11 staged row that still says none yet" 1 'R10 .*Code cell'

# Case 12: R11 hooks and skills.
new_fx; hook tools/hooks/x.sh
tm "c12 hook edit without approval" 1 'R11 .*Owner-Approval'
new_fx; hook tools/hooks/x.sh "Owner-Approval: ADR-0001"
tm "c12 accepted owner adr passes" 0
new_fx; hook tools/hooks/x.sh "Owner-Approval: ADR-0009"
tm "c12 missing adr" 1 'R11 .*ADR-0009.*not found'
new_fx; hook tools/hooks/x.sh "Owner-Approval: ADR-0002"
tm "c12 proposed adr" 1 'R11 .*ADR-0002.*Accepted'
new_fx; hook tools/hooks/x.sh "Owner-Approval: ADR-0003"
tm "c12 agent-decided adr" 1 'R11 .*ADR-0003.*Owner'
new_fx; hook tools/hooks/x.sh "Owner-Approval: ADR-1"
tm "c12 malformed trailer" 1 'R11 .*Owner-Approval'
new_fx; hook tools/hooks/x.sh "Owner-Approval: ADR-0001" \
  "Owner-Approval: ADR-0001"
tm "c12 two trailers fail" 1 'R11 '
for p in .claude/skills/y/SKILL.md lefthook.yml .claude/hooks/h.sh \
  tools/hooks/readiness/ignore.txt tools/hooks/GATE_VERSION; do
  new_fx; hook "$p"; tm "c12 $p needs approval" 1 'R11 '
  new_fx; hook "$p" "Owner-Approval: ADR-0001"; tm "c12 $p approved" 0
done
new_fx; printf 'Status: Accepted\n' > "$FX/docs/adr/0001-owner-decision.md"
g add docs/adr; g commit -q -m "docs: adr without owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0001"
tm "c12 adr without owner line fails" 1 'R11 .*Owner'
new_fx; good; msg "feat(x): y" "Spec: REQ-01-002" "GanitEvolve: fx-run" \
  "Owner-Approval: ADR-0009"
tm "c12 trailer is ignored for non-hook changes" 0

# Merge and revert exemptions and rules.
new_fx; pipe_author
put src/Beta.java //; msg "feat(x): bad"; g commit -q -F "$MSG"
GIT_AUTHOR_EMAIL=ci@pipeline.fixture g revert --no-edit HEAD >/dev/null 2>&1
ready --commit HEAD; expect "rev pipeline revert is exempt" 0
new_fx; put src/Beta.java //; msg "feat(x): bad"; g commit -q -F "$MSG"
g revert --no-edit HEAD >/dev/null; ready --commit HEAD
expect "rev other author reverting an untrailed commit needs a trailer" 1 \
  'R7 .*no Spec trailer'
new_fx; good; g commit -q -F "$MSG"; g revert --no-edit HEAD >/dev/null 2>&1
ready --commit HEAD; expect "rev revert of a traced commit passes" 0
new_fx; good; g commit -q -F "$MSG"; g revert --no-edit HEAD >/dev/null 2>&1
g commit -q --amend -m 'Revert "feat: x"' -m 'This reverts commit 1234abc.'
ready --commit HEAD; expect "rev unknown reverted commit" 1 'R7 .*revert'
new_fx; hook tools/hooks/x.sh "Owner-Approval: ADR-0001"; g commit -q -F "$MSG"
g revert --no-edit HEAD >/dev/null; ready --commit HEAD
expect "rev revert of hook files still needs approval" 1 'R11 '
new_fx; hook tools/hooks/x.sh "Owner-Approval: ADR-0001"; g commit -q -F "$MSG"
g revert --no-commit HEAD >/dev/null 2>&1
{ printf 'Revert "chore(hooks): change"\n\nThis reverts commit %s.\n' \
  "$(g rev-parse HEAD)"; printf 'Owner-Approval: ADR-0001\n'; } > "$MSG"
ready --message "$MSG"; expect "rev revert with approval passes" 0
new_fx; pipe_author
g checkout -q -b side; put src/Beta.java //; msg "feat(x): bad"
g commit -q -F "$MSG"; g checkout -q main; docs_change; msg "docs: n"
g commit -q -F "$MSG"
GIT_AUTHOR_EMAIL=ci@pipeline.fixture g merge -q --no-ff side \
  -m "Merge branch side" >/dev/null 2>&1
ready --commit HEAD; expect "mrg pipeline merge is exempt" 0
new_fx; g checkout -q -b side; put src/Beta.java //; msg "feat(x): bad"
g commit -q -F "$MSG"; g checkout -q main; docs_change; msg "docs: n"
g commit -q -F "$MSG"
g merge -q --no-ff side -m "Merge branch side" >/dev/null 2>&1
ready --commit HEAD; expect "mrg other author merge is judged" 1 'R7 '
new_fx; pipe_author
g config user.email ci@pipeline.fixture
g checkout -q -b side; put src/Beta.java //; msg "feat(x): bad"
g commit -q -F "$MSG"; g checkout -q main; docs_change; msg "docs: n"
g commit -q -F "$MSG"; g merge --no-ff --no-commit side >/dev/null 2>&1
printf 'Merge branch side\n' > "$MSG"
ready --message "$MSG"; expect "mrg pipeline merge message mode" 0
new_fx; g checkout -q -b side; put src/Beta.java //; msg "feat(x): bad"
g commit -q -F "$MSG"; g checkout -q main; docs_change; msg "docs: n"
g commit -q -F "$MSG"; g merge --no-ff --no-commit side >/dev/null 2>&1
printf 'Merge branch side\n' > "$MSG"
ready --message "$MSG"; expect "mrg other author merge message mode" 1 'R7 '

# Baseline: older history is not judged.
new_fx; put src/Beta.java //; msg "feat(x): bad"; g commit -q -F "$MSG"
ready --commit HEAD; expect "base commit after baseline is judged" 1 'R7 '
g rev-parse HEAD > "$FX/tools/hooks/readiness/BASELINE"
ready --commit HEAD; expect "base baseline commit is skipped" 0
ready --commit HEAD~1; expect "base ancestor of baseline is skipped" 0
refute "base skipped commits print nothing" '.'
