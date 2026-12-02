# Readiness test cases 1 to 7 and 13: the tree rules R1 to R6 and R12.
# REQ: REQ-23-064
# REQ: REQ-23-069
# Sourced by test-readiness.sh after readiness-lib.sh.

words() { local i; for i in $(seq "$1" "$2"); do printf 'word%s ' "$i"; done; }
add_text() { printf '%s\n' "$2" >> "$(spf "$1")"; g add -A docs; }
ovl() { # ROW_A ROW_B REASON
  { printf '# Reviewed overlaps\n\n| First row | Second row | Reason |\n'
    printf '|---|---|---|\n| %s | %s | %s |\n' "$1" "$2" "$3"
  } > "$FX/docs/traceability/overlaps-reviewed.md"
  g add -A docs
}

# Case 1: a clean tree passes in every mode.
new_fx; t "c1 staged clean" 0
new_fx; ta "c1 all clean" 0
new_fx; good; tm "c1 message clean" 0
new_fx; good; tc "c1 commit clean" 0
new_fx; good; ready --message "$MSG"; refute "c1 silent on pass" '.'

# Case 2: R1 format, each with its own message.
new_fx; edt 01 '/^| REQ-01-002 /s/ Beta rules |//'
t "c2 five cells" 1 'R1 docs/traceability/01-alpha.md:[0-9]+ .*5 cells'
new_fx; edt 01 's/^| REQ-01-002 /| REQ-1-2 /'
t "c2 malformed id" 1 'R1 .*malformed ID'
new_fx; edt 02 's/REQ-02-001/REQ-01-001/'
t "c2 duplicate id across files" 1 'R1 .*duplicate ID'
new_fx; edt 01 's/REQ-01-002/REQ-01-000/'
t "c2 descending id" 1 'R1 .*not rising'
new_fx; edt 01 's/REQ-01-002/REQ-01-001/'
t "c2 duplicate id in a file" 1 'R1 .*duplicate ID'
new_fx; edt 01 's/^| REQ-01-002 /| REQ-AA-002 /'
t "c2 bad part" 1 'R1 .*malformed ID'
new_fx; edt 01 '/^| REQ-01-002 /s/| The beta/| Withdrawn: The beta/'
t "c2 withdrawn keeps id" 0
new_fx; edt 01 's/^| REQ-01-002 /| REQ-01-0021 /'
t "c2 four digit number" 1 'R1 .*malformed ID'
new_fx; spec_file A "Appendix" "Approved by the owner" "Appendix rules" \
  > "$FX/docs/spec/appendix-a-x.md"
{ trace_head A; row REQ-A-001 "Appendix text on unrelated matters." \
  "Appendix rules" "Do it." "Edge." "none yet"; } \
  > "$FX/docs/traceability/appendix-a-x.md"
g add -A docs; t "c2 appendix id format" 0

# Case 3: R2 completeness.
new_fx; cell 01 REQ-01-002 5 ""
t "c3 empty edge cell" 1 'R2 .*REQ-01-002.*Edge cases'
new_fx; cell 01 REQ-01-002 5 "TBD"
t "c3 TBD edge" 1 'R2 .*Edge cases'
new_fx; cell 01 REQ-01-002 5 "none"
t "c3 none edge" 1 'R2 .*Edge cases'
new_fx; cell 01 REQ-01-002 5 "-"
t "c3 dash edge" 1 'R2 .*Edge cases'
new_fx; cell 01 REQ-01-002 4 ""
t "c3 empty test cell" 1 'R2 .*Test cases'
new_fx; cell 01 REQ-01-002 4 "None"
t "c3 None test cell" 1 'R2 .*Test cases'
new_fx; cell 01 REQ-01-002 2 "Withdrawn: gone"; cell 01 REQ-01-002 5 "none"
cell 01 REQ-01-002 4 "TBD"; t "c3 withdrawn is exempt" 0

# Case 4: R3 open questions.
new_fx; eds 01 's/^Open questions: none\./Open questions: which store?/'
t "c4 open question fails" 1 'R3 docs/spec/01-alpha.md:[0-9]+'
new_fx; eds 01 's/^Open questions: none\./None./'
t "c4 None passes" 0
new_fx; eds 01 's/^Open questions: none\./Open questions: none. Done./'
t "c4 none with text passes" 0
new_fx; eds 01 '/^## Open questions/,$d'
t "c4 missing section fails" 1 'R3 docs/spec/01-alpha.md'
new_fx; eds 01 '/^Open questions: none/d'
t "c4 empty section fails" 1 'R3 docs/spec/01-alpha.md'
new_fx; eds 01 's/^Open questions: none\./Question: none./'
t "c4 wrong first line fails" 1 'R3 '
new_fx; mkdir -p "$FX/docs/methods"; printf '# M\n' > "$FX/docs/methods/m.md"
g add -A docs; t "c4 method files are exempt" 0

# Case 5: R4 duplicates and overlaps.
A="$(words 1 29)word30"
B="$(words 1 29)other"
new_fx; cell 02 REQ-02-002 2 "The alpha service returns the stored alpha value."
t "c5 identical text" 1 'R4 .*REQ-02-002.*identical'
new_fx
cell 02 REQ-02-002 2 "THE Alpha service, returns the STORED alpha value!"
t "c5 identical after normalizing" 1 'R4 .*identical'
new_fx; cell 02 REQ-02-001 2 "$A"; cell 02 REQ-02-002 2 "$B"
t "c5 near duplicate" 1 'R4 .*overlap'
new_fx; cell 02 REQ-02-001 2 "$A"; cell 02 REQ-02-002 2 "$B"
ovl REQ-02-001 REQ-02-002 "Same wording by design."
t "c5 reviewed pair passes" 0
new_fx; cell 02 REQ-02-001 2 "$A"; cell 02 REQ-02-002 2 "$B"
ovl REQ-02-002 REQ-02-001 "Reversed order."
t "c5 reviewed pair in reverse order" 0
new_fx; cell 02 REQ-02-001 2 "$A"; cell 02 REQ-02-002 2 "$B"
ovl REQ-02-001 REQ-02-002 ""
t "c5 listing needs a reason" 1 'R4 .*overlap'
new_fx; cell 02 REQ-02-002 2 "The alpha service returns the stored alpha value."
ovl REQ-02-002 REQ-01-001 "Not allowed for identical text."
t "c5 identical text cannot be excused" 1 'R4 .*identical'
new_fx; cell 02 REQ-02-001 2 "$A"
cell 02 REQ-02-002 2 "$(words 1 10)x1 x2 x3 x4 x5 $(words 16 29)word30"
t "c5 below the 0.9 threshold" 0
new_fx; cell 02 REQ-02-001 2 "Alpha beta gamma delta"
cell 02 REQ-02-002 2 "Alpha beta gamma epsilon"
t "c5 short rows compare exactly only" 0
new_fx; cell 02 REQ-02-001 2 "Alpha beta gamma delta"
cell 02 REQ-02-002 2 "alpha, beta; gamma delta"
t "c5 short identical rows fail" 1 'R4 .*identical'
new_fx; cell 01 REQ-01-001 2 "$A"; cell 02 REQ-02-002 2 "$B"
t "c5 overlap across files" 1 'R4 .*overlap'

# Case 6: R5 section link.
new_fx; cell 01 REQ-01-002 3 "No such heading"
t "c6 no matching heading" 1 'R5 .*REQ-01-002'
new_fx; cell 01 REQ-01-002 3 "BETA RULES"
t "c6 case-insensitive match" 0
new_fx; cell 01 REQ-01-002 3 "Alpha; Beta"
t "c6 substring match with semicolon" 0
new_fx; cell 01 REQ-01-002 3 "Alpha rules; Missing part"
t "c6 one bad item fails" 1 'R5 '
new_fx; cell 01 REQ-01-002 3 "Alpha rules, Beta rules"
t "c6 comma separates items" 0
new_fx; cell 01 REQ-01-002 3 "Gamma rules"
t "c6 heading of another part fails" 1 'R5 '
new_fx; cell 01 REQ-01-002 3 "Open questions"
t "c6 open questions heading counts" 0
new_fx; printf '## Fenced\n\n```\n# Fake heading\n```\n' >> "$(spf 01)"
g add -A docs; cell 01 REQ-01-002 3 "Fake heading"
t "c6 fenced lines are not headings" 1 'R5 '
new_fx; { trace_head 09; row REQ-09-001 "Ghost text on nothing in particular." \
  "Alpha rules" "Do it." "Edge." "none yet"; } \
  > "$FX/docs/traceability/09-ghost.md"
g add -A docs; t "c6 traceability file without a spec part" 1 'R5 .*09-ghost'

# Case 7: R6 part status.
new_fx; eds 01 's/^Status: .*/Status: Draft for owner review/'
t "c7 draft passes at pre-commit" 0
new_fx; eds 01 's/^Status: .*/Status: Amended, pending owner review/'
t "c7 amended passes at pre-commit" 0
new_fx; eds 01 's/^Status: .*/Status: Rejected/'
t "c7 other status fails" 1 'R6 docs/spec/01-alpha.md:[0-9]+'
new_fx; eds 01 '/^Status:/d'
t "c7 missing status fails" 1 'R6 docs/spec/01-alpha.md'
new_fx; good; eds 01 's/^Status: .*/Status: Draft for owner review/'
tm "c7 draft part fails when cited" 1 'R6 '
new_fx; good; eds 01 's/^Status: .*/Status: Amended, pending owner review/'
tm "c7 amended part fails when cited" 1 'R6 '
new_fx; good; eds 01 's/^Status: .*/Status: Approved with ADR-0001/'
tm "c7 approved part passes when cited" 0

# Case 13: R12 conflicting defaults.
new_fx; add_text 01 'The `cache.size` setting has default 10 entries.'
add_text 02 'The `cache.size` setting has default 20 entries.'
ta "c13 two defaults fail" 1 'R12 '
t "c13 staged mode skips R12" 0
new_fx; add_text 01 'The `cache.size` setting has default 10 entries.'
add_text 02 'The `cache.size` setting has default 10 entries.'
ta "c13 same default twice passes" 0
new_fx; add_text 01 'The `cache.size` setting has default 0.5.'
add_text 02 'The `cache.size` setting has default 0.5, then more.'
ta "c13 trailing dot and comma are removed" 0
new_fx; add_text 01 'The `cache.size` setting is off by default.'
add_text 02 'The `cache.size` setting has default 20 entries.'
ta "c13 off by default is ignored" 0
new_fx; add_text 01 'The `cache.size` setting is described here.'
add_text 02 'The `cache.size` setting has default 20 entries.'
ta "c13 name without default is ignored" 0
new_fx; add_text 01 'Use `cache.size` default 5%.'
add_text 02 'Use `cache.size` default 5.'
ta "c13 percent differs from plain number" 1 'R12 '
new_fx; add_text 01 'Use `cache.size` default 5.'
printf '\nSetting `cache.size` has default 6 here.\n' >> "$(trf 01)"
g add -A docs; ta "c13 spec and traceability conflict" 1 'R12 '
new_fx
add_text 01 'Both `a.b` and `c.d`: `a.b` default 1 and `c.d` default 2.'
ta "c13 two settings in one sentence" 0
new_fx; add_text 01 'The `cache.size` default 10 holds.'
add_text 02 'The `other.size` default 20 holds.'
ta "c13 different settings do not conflict" 0
new_fx; add_text 01 'The `secret.name` default 1 holds.'
add_text 02 'The `secret.name` default 2 holds.'
ta "c13 conflict fails" 1 'R12 '
refute "c13 output has no setting name" 'secret'

# Edge cases of the tree rules.
new_fx; sed -i 's/$/\r/' $(trf 01) $(trf 02) $(spf 01) $(spf 02); g add -A docs
ta "edge CRLF files are normalized" 0
cell 01 REQ-01-002 2 'Use `a\|b` as the separator in every message.'
ta "edge escaped pipe in backticks" 0
new_fx; cell 01 REQ-01-002 2 'Use `a|b` as the separator in every message.'
ta "edge unescaped pipe splits the row" 1 'R1 .*cells'
new_fx; mkdir -p "$FX/docs/traceability/sub"
g mv docs/traceability/02-gamma.md docs/traceability/sub/02-gamma.md
ta "edge moved traceability file keeps ids" 0
new_fx; mkdir -p "$FX/docs/traceability/sub"
cp "$(trf 02)" "$FX/docs/traceability/sub/copy.md"; g add -A docs
ta "edge ids are unique over the whole tree" 1 'R1 .*duplicate ID'
new_fx; cell 01 REQ-01-002 2 "PRIVMARK words repeated for alpha service value."
cell 02 REQ-02-001 2 "PRIVMARK words repeated for alpha service value."
cell 01 REQ-01-002 3 "SECRETSEC"
ta "edge failures print ids and files only" 1 'R4 '
refute "edge no row text in output" 'PRIVMARK|SECRETSEC'
new_fx; mkdir -p "$FX/docs/traceability"
printf '| Part | Other |\n|---|---|\n| 1 | 2 |\n' \
  >> "$FX/docs/traceability/README.md"
g add -A docs; ta "edge tables without an ID header are not rows" 0
