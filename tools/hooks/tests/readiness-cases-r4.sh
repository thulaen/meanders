# Round 4 cases: hook config names, bare dirs, header, R10, R9 suffix.
# REQ: REQ-23-073
# REQ: REQ-23-064
# Sourced by test-readiness.sh after readiness-lib.sh.

# Every file whose name contains lefthook is code and a hook file.
for p in lefthook-local.toml lefthook-local.json lefthook.json \
  .lefthook.toml .config/lefthook.json LEFTHOOK.TOML sub/My-Lefthook; do
  new_fx; put "$p" '#'; msg "chore: x"
  tm "r4a $p is code" 1 'R7 .*no Spec'
  new_fx; hook "$p"; tm "r4a $p is a hook file" 1 'R11 '
  new_fx; hook "$p" "Owner-Approval: ADR-0001"
  tm "r4a $p passes with approval" 0
done

# Bare directory paths (a symlink or gitlink) count as the directory.
for p in .githooks .claude/hooks sub/.githooks; do
  new_fx; mkdir -p "$FX/$(dirname "$p")"; ln -s target "$FX/$p"
  g add -f "$p"; msg "chore: x"
  tm "r4b symlink $p is a hook path" 1 'R11 '
  tm "r4b symlink $p is code" 1 'R7 '
done
new_fx; g rm -rq --cached .claude/skills; ln -s target "$FX/.claude/skills"
rm -rf "$FX/.claude/skills.old"; g add -f .claude/skills; msg "chore: x"
tm "r4b symlink .claude/skills is a hook path" 1 'R11 '
for p in tools/hooks .claude/skills .claude/hooks .githooks sub/.githooks \
  lefthook.toml x/docs/lefthook.json; do
  OUT=$(cd "$RT_ROOT" && . tools/hooks/readiness/common.sh \
    && is_hook_path "$p" && echo yes); RC=$?
  expect "r4b is_hook_path $p" 0 'yes'
done
for p in tools/hooksx .githooksx docs/hooks; do
  OUT=$(cd "$RT_ROOT" && . tools/hooks/readiness/common.sh \
    && { is_hook_path "$p" && echo yes || echo no; }); RC=$?
  expect "r4b is_hook_path $p is false" 0 '^no$'
done

# R1: the table header must be exact in every traceability file.
for hd in '| id | Requirement | Section | Test cases | Edge cases | Code |' \
  '| ID | Requirement | Section | Tests | Edge cases | Code |' \
  '| ID | Requirement | Section | Test cases | Edge cases | Code | X |'; do
  new_fx; edt 01 "s/^| ID | Requirement .*/$hd/"
  ta "r4c header [$hd] fails R1" 1 'R1 .*header'
done
new_fx; ta "r4c exact headers pass" 0
new_fx; printf '# Notes\n\nNo table.\n' > "$FX/docs/traceability/README.md"
g add -A docs; ta "r4c README without a table is exempt" 0
new_fx; printf '# Notes\n\nNo table.\n' > "$FX/docs/traceability/notes.md"
g add -A docs; ta "r4c another file without a header fails R1" 1 'R1 .*header'

# R10: none yet compares in lower case, trimmed; empty and - are unset.
for v in "None Yet" "NONE YET" "-" ""; do
  new_fx; good; row_code REQ-01-002 "$v"; msg "feat(beta): x" \
    "Spec: REQ-01-002"
  tm "r4d Code cell [$v] fails R10" 1 'R10 .*Code cell'
done
new_fx; good; row_code REQ-01-002 "none yet but src/Beta.java"
tm "r4d a cell that only starts with none yet passes" 0

# R9: the Test.java suffix is case-sensitive, the directories are not.
for p in src/Latest.java src/Contest.java src/BetaTEST.java; do
  new_fx; put src/Beta.java // REQ-01-002; put "$p" // REQ-01-002
  row_code REQ-01-002 src/Beta.java; msg "feat(beta): x" "Spec: REQ-01-002"
  tm "r4e $p is not a test" 1 'R9 '
done
for p in src/BetaTest.java src/Test.java SRC/TEST/Beta.java \
  docs/Tests/B.java; do
  new_fx; put src/Beta.java // REQ-01-002; put "$p" // REQ-01-002
  row_code REQ-01-002 src/Beta.java
  msg "feat(beta): x" "Spec: REQ-01-002" "GanitEvolve: fx-run"
  tm "r4e $p is a test" 0
done

# R8 skips a deleted code file.
new_fx; good; g commit -q -F "$MSG"; g rm -q -f src/Beta.java
row_code REQ-01-002 "none yet"; msg "fix(beta): drop" "Spec: REQ-01-002"
tm "r4f a deleted code file is not checked for annotations" 1 'R10 '
refute "r4f no R8 for the deleted file" 'R8 '
