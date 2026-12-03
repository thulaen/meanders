# Mutation survivors, part 3: R8 and R9 boundaries, R9 sources, R11.
# REQ: REQ-23-066
# REQ: REQ-23-067
# REQ: REQ-23-068
# Sourced by test-readiness.sh after readiness-cases-m2.sh.

# R8: the annotated ID ends at a boundary.
for v in REQ-01-0020 REQ-01-002x REQ-01-002-a; do
  new_fx; put src/Beta.java // "$v"; put src/test/BetaTest.java // REQ-01-002
  row_code REQ-01-002 src/Beta.java; msg "feat(x): y" "Spec: REQ-01-002"
  tm "m3 R8 annotation [$v] does not name the ID" 1 'R8 .*no annotation'
done
for tail in '.' ')' ' text' ','; do
  new_fx; put src/test/BetaTest.java // REQ-01-002
  printf 'x\n// REQ: REQ-01-002%s\n' "$tail" > "$FX/src/Beta.java"
  g add src/Beta.java; row_code REQ-01-002 src/Beta.java
  msg "feat(x): y" "Spec: REQ-01-002" "GanitEvolve: fx-run"
  tm "m3 R8 annotation followed by [$tail] counts" 0
done
# R9: the same boundary in test files, and files with no comment marker.
for v in REQ-01-0020 REQ-01-002x REQ-01-002-a; do
  new_fx; put src/Beta.java // REQ-01-002; put src/test/BetaTest.java // "$v"
  row_code REQ-01-002 src/Beta.java; msg "feat(x): y" "Spec: REQ-01-002"
  tm "m3 R9 annotation [$v] does not name the ID" 1 'R9 .*REQ-01-002'
done
new_fx; put src/Beta.java // REQ-01-002; put src/test/data.json '' REQ-01-002
row_code REQ-01-002 src/Beta.java; msg "feat(x): y" "Spec: REQ-01-002"
tm "m3 R9 a test file with no comment marker does not count" 1 'R9 '

# R9 reads the index in --message mode and the commit in --commit mode.
new_fx; good; printf 'class BetaTest {}\n' > "$FX/src/test/BetaTest.java"
tm "m3 R9 reads the staged test, not the working file" 0
new_fx; good; rm "$FX/src/test/BetaTest.java"
tm "m3 R9 passes when only the working file is gone" 0
new_fx; good; g commit -q -F "$MSG"; g rm -q --cached src/test/BetaTest.java
ready --commit HEAD; expect "m3 R9 --commit reads the commit, not the index" 0
new_fx; good; g commit -q -F "$MSG"; rm "$FX/src/test/BetaTest.java"
ready --commit HEAD
expect "m3 R9 --commit reads the commit, not the working file" 0

# R11: the exact message of every failure.
new_fx; hook tools/hooks/x.sh
tm "m3 R11 no trailer" 1 'R11 .*no Owner-Approval trailer'
for v in ADR-00012 ADR-001 adr-0001 ADR-0001x xADR-0001 ADR-12345 0001; do
  new_fx; hook tools/hooks/x.sh "Owner-Approval: $v"
  tm "m3 R11 [$v] is malformed" 1 'R11 .*not of the form'
done
new_fx; hook tools/hooks/x.sh "Owner-Approval:   ADR-0001  "
tm "m3 R11 spaces around the id are trimmed" 0
new_fx; hook tools/hooks/x.sh "Owner-Approval: ADR-0001" \
  "Owner-Approval: ADR-0001"
tm "m3 R11 two trailers fail" 1 'R11 .*more than one'
adr() { # NUM FILE-SUFFIX STATUS DECIDED: stage an ADR
  printf '# ADR\n\n%s\n%s\n' "$3" "$4" > "$FX/docs/adr/$1$2"
  g add -f "docs/adr/$1$2"; g commit -q -m "docs: adr"
}
new_fx; adr 0004 -x.md "Status: Accepted (superseded)" "Decided by: Owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "m3 R11 status needs the exact line" 1 'R11 .*Status: Accepted'
new_fx; adr 0004 -x.md "Status: Acceptedx" "Decided by: Owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "m3 R11 status suffix is refused" 1 'R11 .*Status: Accepted'
new_fx; adr 0004 -x.md "Status: Accepted   " "Decided by: Owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "m3 R11 trailing spaces after Accepted are fine" 0
new_fx; adr 0004 -x.md "Status: Accepted" "Decided by: Agent (Owner away)"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "m3 R11 decided line must start with Owner" 1 'R11 .*Decided by: Owner'
new_fx; adr 0004 -x.md "Status: Accepted" "Decided by: Owner and agent"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "m3 R11 decided line starting with Owner passes" 0
new_fx; adr 00041 -x.md "Status: Accepted" "Decided by: Owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "m3 R11 a longer number is not the ADR" 1 'R11 .*not found'
new_fx; adr 0004 -x.txt "Status: Accepted" "Decided by: Owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "m3 R11 only .md files are ADRs" 1 'R11 .*not found'
new_fx; adr 0004 .md "Status: Accepted" "Decided by: Owner"
hook tools/hooks/x.sh "Owner-Approval: ADR-0004"
tm "m3 R11 the ADR file needs a name after the number" 1 'R11 .*not found'
