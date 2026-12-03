# Round 3 cases: marker as text, revert trailer fallback, amend argv.
# REQ: REQ-23-073
# Sourced by test-readiness.sh after readiness-lib.sh.

# B1: the marker of every file type is matched as text, never as an option.
for spec in java:// ts:// tsx:// php:// gradle:// css:/* sql:-- sh:# \
  yml:# yaml:# rego:#; do
  ext=${spec%%:*}; mk=${spec#*:}
  new_fx; put "src/Beta.$ext" "$mk" REQ-01-002
  put "src/test/BetaTest.$ext" "$mk" REQ-01-002
  row_code REQ-01-002 "src/Beta.$ext"
  msg "feat(beta): x" "Spec: REQ-01-002" "GanitEvolve: fx-run"
  tm "r3b1 .$ext marker passes R8 and R9" 0
done
new_fx; put src/Beta.sql -- REQ-01-002; put src/test/BetaTest.sql '#'
row_code REQ-01-002 src/Beta.sql; msg "feat(beta): x" "Spec: REQ-01-002"
tm "r3b1 sql test without its marker fails R9" 1 'R9 '
new_fx; put src/Beta.sql '#' REQ-01-002; put src/test/BetaTest.sql -- REQ-01-002
row_code REQ-01-002 src/Beta.sql; msg "feat(beta): x" "Spec: REQ-01-002"
tm "r3b1 sql code without its marker fails R8" 1 'R8 '
new_fx; put src/Beta.sql -- REQ-01-003; put src/test/BetaTest.sql -- REQ-01-002
row_code REQ-01-002 src/Beta.sql; msg "feat(beta): x" "Spec: REQ-01-002"
tm "r3b1 sql annotation of an uncited ID fails R8" 1 'R8 .*not cited'

# B2: a genuine revert of a commit without a Spec trailer uses its own.
new_fx; put src/Beta.java //; msg "feat: old work"; g commit -q -F "$MSG"
orig=$(g rev-parse HEAD); g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat: old work"' "" "This reverts commit $orig." \
  "Spec: REQ-01-002"
tm "r3b2 revert of an untrailed commit passes with its own trailer" 0
msg 'Revert "feat: old work"' "" "This reverts commit $orig."
tm "r3b2 revert of an untrailed commit needs its own trailer" 1 \
  'R7 .*no Spec trailer'
msg 'Revert "feat: old work"' "" "This reverts commit $orig." \
  "Spec: REQ-99-999"
tm "r3b2 the own trailer is checked (unknown ID)" 1 'R7 .*unknown'
new_fx; sgood; msg "feat(beta): x" "Spec: REQ-01-002"
g commit -q -F "$MSG"; orig=$(g rev-parse HEAD)
g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "feat(beta): x"' "" "This reverts commit $orig."
tm "r3b2 a reverted commit with a trailer still supplies the IDs" 0
g commit -q -F "$MSG"; orig2=$(g rev-parse HEAD)
g revert --no-commit HEAD >/dev/null 2>&1
msg 'Revert "Revert "feat(beta): x""' "" "This reverts commit $orig2."
tm "r3b2 a revert of a revert needs its own trailer" 1 'R7 .*no Spec'
msg 'Revert "Revert "feat(beta): x""' "" "This reverts commit $orig2." \
  "Spec: REQ-01-002"
tm "r3b2 a revert of a revert passes with its own trailer" 0
