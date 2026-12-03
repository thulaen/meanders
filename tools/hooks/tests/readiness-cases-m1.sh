# Mutation survivors, part 1: tree rules and the cited parts.
# REQ: REQ-23-064
# REQ: REQ-23-065
# Sourced by test-readiness.sh after readiness-cases-tree.sh (words, ovl).

# R2: every placeholder is rejected in both cells, TBD in any case.
for n in 4 5; do
  for v in TBD tbd Tbd none NONE - ""; do
    new_fx; cell 01 REQ-01-002 "$n" "$v"
    t "m1 R2 cell $n [$v] fails" 1 'R2 .*REQ-01-002'
  done
  new_fx; cell 01 REQ-01-002 "$n" "none of the above"
  t "m1 R2 cell $n starting with none passes" 0
done

# R3: an empty last section and an empty section before a heading.
new_fx; eds 02 '/^Open questions: none/d'
t "m1 R3 empty last section fails" 1 'R3 docs/spec/02-gamma.md.*empty'
new_fx; eds 01 '/^Open questions: none/d'
t "m1 R3 empty section before a heading fails" 1 \
  'R3 docs/spec/01-alpha.md.*empty'

# R5: an empty Section cell, and one with only separators.
for v in "" ";" " ; , "; do
  new_fx; cell 01 REQ-01-002 3 "$v"
  t "m1 R5 section [$v] fails" 1 'R5 .*REQ-01-002 Section cell is empty'
done

# R4: the overlap is 0.9 or more, never less.
new_fx; cell 02 REQ-02-001 2 "$(words 1 14)"
cell 02 REQ-02-002 2 "$(words 1 13)"
t "m1 R4 overlap of exactly 0.9 fails" 1 'R4 .*overlap'
new_fx; cell 02 REQ-02-001 2 "$(words 1 14)"
cell 02 REQ-02-002 2 "$(words 1 13)other"
t "m1 R4 overlap of 0.82 passes" 0
new_fx; cell 02 REQ-02-001 2 "$(words 1 24)"
cell 02 REQ-02-002 2 "$(words 1 23)other"
t "m1 R4 overlap of 0.92 fails" 1 'R4 .*overlap'
new_fx; cell 02 REQ-02-001 2 "alpha beta gamma delta"
cell 02 REQ-02-002 2 "alpha beta gamma delta epsilon"
t "m1 R4 short rows compare exactly only" 0

# R12: "off by default" is not a default.
new_fx; add_text 01 'The `opt.x` setting is off by default 5.'
add_text 02 'The `opt.x` setting has default 7.'
ta "m1 R12 by default is ignored" 0
new_fx; add_text 01 'The `opt.x` setting has default 5.'
add_text 02 'The `opt.x` setting has default 7.'
ta "m1 R12 two defaults conflict" 1 'R12 '
new_fx; add_text 01 'The `opt.x` setting has default : 5.'
add_text 02 'The `opt.x` setting has default 5.'
ta "m1 R12 default colon reads the colon" 1 'R12 '

# R7 trailer ids: a malformed token is reported, not matched in part.
for v in REQ-01-0020 xREQ-01-002 REQ-01-002x REQ-1-002; do
  new_fx; good; msg "feat(beta): x" "Spec: $v"
  tm "m1 R7 id [$v] is malformed" 1 'R7 '
done
new_fx; good; msg "feat(beta): x" "Spec: REQ-01-0020"
tm "m1 R7 malformed id says so" 1 'malformed ID'

# R6: a cited ID without a spec part, and the appendix part.
new_fx
{ trace_head 05; row REQ-05-001 "The orphan rule has no part." "Orphan" \
  "Check it." "Edge." "none yet"; } > "$FX/docs/traceability/05-orphan.md"
g add -A docs; put src/Beta.java // REQ-05-001
put src/test/BetaTest.java // REQ-05-001
cell 05 REQ-05-001 6 src/Beta.java; msg "feat(x): y" "Spec: REQ-05-001"
tm "m1 R6 an ID with no spec part fails" 1 'R6 message:1 REQ-05-001 has no'
for st in "Approved by the owner on 2026-01-01" "Draft for owner review"; do
  new_fx
  spec_file A "Appendix" "$st" "Appendix rules" \
    > "$FX/docs/spec/appendix-a-patents.md"
  { trace_head A; row REQ-A-001 "The appendix rule holds." "Appendix rules" \
    "Check it." "Edge." "none yet"; } \
    > "$FX/docs/traceability/appendix-a-patents.md"
  g add -A docs; put src/Beta.java // REQ-A-001
  put src/test/BetaTest.java // REQ-A-001
  cell appendix REQ-A-001 6 src/Beta.java 2>/dev/null \
    || sed -i 's/none yet/src\/Beta.java/' \
      "$FX/docs/traceability/appendix-a-patents.md"
  g add -A docs; msg "feat(x): y" "Spec: REQ-A-001" "GanitEvolve: fx-run"
  case $st in
    Approved*) tm "m1 R6 an appendix ID in an approved part passes" 0 ;;
    *) tm "m1 R6 an appendix ID in a draft part fails" 1 'R6 .*not Approved' ;;
  esac
done

# A repeated ID in the trailer is reported once.
new_fx; good; row_code REQ-01-002 "none yet"
msg "feat(beta): x" "Spec: REQ-01-002, REQ-01-002 REQ-01-002"
ready --message "$MSG"
truth "m1 a repeated ID is reported once" \
  test "$(printf '%s\n' "$OUT" | grep -c "still unset")" -eq 1
