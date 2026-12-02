# Round 5 cases: R4 bytes, lefthook docs, R11 reads the parent ADR.
# REQ: REQ-23-064
# REQ: REQ-23-068
# REQ: REQ-23-073
# Sourced by test-readiness.sh after readiness-cases-m3.sh.

# B1: ASCII case is folded, other bytes are kept as they are.
new_fx; cell 02 REQ-02-001 2 "The gamma — planner schedules the job."
cell 02 REQ-02-002 2 "The gamma planner schedules the job."
t "r5 an em dash is a word, so these rows differ" 0
new_fx; cell 02 REQ-02-001 2 "The gamma — planner schedules the job."
cell 02 REQ-02-002 2 "The gamma — planner schedules the job."
t "r5 equal rows with an em dash are identical" 1 'R4 .*identical'
new_fx; cell 02 REQ-02-001 2 "The Ünïcode planner schedules the job."
cell 02 REQ-02-002 2 "The ünïcode planner schedules the job."
t "r5 non-ASCII case is not folded" 0
new_fx; cell 02 REQ-02-001 2 "The Ünïcode PLANNER schedules the job."
cell 02 REQ-02-002 2 "The Ünïcode planner schedules the job."
t "r5 ASCII case is folded next to non-ASCII bytes" 1 'R4 .*identical'

# B2: lefthook documents are documentation, not hook files.
for p in docs/lefthook-guide.md docs/adr/0042-lefthook-hooks.md \
  notes/Lefthook.md docs/lefthook.yml sub/lefthook.cfg; do
  new_fx; put "$p" '#'; msg "docs: x"
  tm "r5 $p is documentation" 0
done
new_fx; put sub/My-Lefthook '#'; msg "chore: x"
tm "r5 an extensionless lefthook file is code" 1 'R7 .*no Spec'
new_fx; hook sub/My-Lefthook; tm "r5 an extensionless lefthook is a hook" \
  1 'R11 '

# NB1: R11 reads the ADR from the parent commit, and only one may match.
adr_c() { # NUM SUFFIX STATUS DECIDED: commit an ADR first
  printf '# ADR\n\n%s\n%s\n' "$3" "$4" > "$FX/docs/adr/$1$2"
  g add -f "docs/adr/$1$2"; g commit -q -m "docs: adr $1"
}
new_fx; adr_c 0004 -x.md "Status: Accepted" "Decided by: Owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "r5 R11 an ADR from an earlier commit passes" 0
new_fx; printf '# ADR\n\nStatus: Accepted\nDecided by: Owner\n' \
  > "$FX/docs/adr/0004-x.md"; g add -f docs/adr/0004-x.md
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "r5 R11 an ADR added in the same commit is refused" 1 \
  'R11 .*not in the parent'
new_fx; adr_c 0004 -x.md "Status: Accepted" "Decided by: Agent"
sed -i 's/^Decided by: .*/Decided by: Owner/' "$FX/docs/adr/0004-x.md"
g add docs/adr/0004-x.md; hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "r5 R11 editing Decided by in the same commit is refused" 1 \
  'R11 .*changed'
new_fx; adr_c 0004 -x.md "Status: Accepted" "Decided by: Owner"
adr_c 0004 -y.md "Status: Accepted" "Decided by: Owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "r5 R11 two files with one number are refused" 1 'R11 .*more than one'
new_fx; adr_c 0004 -x.md "Status: Accepted" "Decided by: Owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tc "r5 R11 reads the parent commit in --commit mode" 0
new_fx; printf '# ADR\n\nStatus: Accepted\nDecided by: Owner\n' \
  > "$FX/docs/adr/0004-x.md"; g add -f docs/adr/0004-x.md
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tc "r5 R11 an ADR added in the same commit is refused (commit)" 1 \
  'R11 .*not in the parent'
