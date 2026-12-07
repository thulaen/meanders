# Readiness test cases 14 to 17: fail closed, equal verdicts, speed, and
# the script's own Tier 1 compliance.
# REQ: REQ-23-063
# REQ: REQ-23-070
# REQ: REQ-23-072
# Sourced by test-readiness.sh after readiness-lib.sh.

bad_blob() { # PATH: an index entry whose object cannot be read
  local n=$(g rev-parse HEAD); FAKE=$(printf 'a%.0s' $(seq 1 ${#n}))
  g update-index --add --info-only --cacheinfo "100644,$FAKE,$1"
}

# Case 14: fail closed, exit 2.
new_fx; g rm -rqf docs/traceability
t "c14 missing traceability directory" 2 'E0 .*traceability'
new_fx; g rm -rqf docs/traceability; ta "c14 missing directory in --all" 2 'E0 '
new_fx; good; g rm -rqf docs/traceability
tm "c14 missing directory in --message" 2 'E0 '
new_fx; bad_blob docs/traceability/zz-bad.md
t "c14 unreadable traceability file" 2 'E0 .*zz-bad'
new_fx; bad_blob docs/spec/99-bad.md; t "c14 unreadable spec file" 2 'E0 '
new_fx; g rm -rqf docs/spec; t "c14 missing spec directory" 2 'E0 .*spec'
new_fx; good; bad_blob docs/traceability/zz-bad.md
tm "c14 unreadable file in --message" 2 'E0 '
new_fx; ready; expect "c14 no arguments" 2 'usage'
new_fx; ready --bogus; expect "c14 unknown mode" 2 'usage'
new_fx; ready --message; expect "c14 message needs a file" 2 'usage'
new_fx; ready --message "$FX/no-such-file"
expect "c14 unreadable message file" 2 'E0 '
new_fx; ready --commit; expect "c14 commit needs a sha" 2 'usage'
new_fx; ready --commit 1234567890abcdef; expect "c14 unknown sha" 2 'E0 '
new_fx; ready --staged extra; expect "c14 extra argument" 2 'usage'
new_fx; ready --all --staged; expect "c14 two modes" 2 'usage'
new_fx; good; rm "$FX/tools/hooks/readiness/BASELINE"
tm "c14 missing baseline file" 2 'E0 .*BASELINE'
new_fx; good; printf 'not-a-sha\n' > "$FX/tools/hooks/readiness/BASELINE"
tm "c14 malformed baseline" 2 'E0 .*BASELINE'
new_fx; good; printf '%s\n' "$FAKE" > "$FX/tools/hooks/readiness/BASELINE"
tm "c14 baseline commit does not exist" 2 'E0 .*BASELINE'
new_fx; mkdir "$RT_WORK/nogit$RT_N"
OUT=$(cd "$RT_WORK/nogit$RT_N" && GIT_CEILING_DIRECTORIES=$RT_WORK \
  "$FX/$RT_SCRIPT" --staged 2>&1); RC=$?
expect "c14 outside a repository" 2 'E0 '
new_fx; mkdir "$RT_WORK/lone$RT_N"; cp "$FX/$RT_SCRIPT" "$RT_WORK/lone$RT_N/"
OUT=$(cd "$FX" && "$RT_WORK/lone$RT_N/check-readiness.sh" --staged 2>&1)
RC=$?; expect "c14 missing library files" 2 'E0 '
new_fx; printf '| ID | A |\n|---|---|\n| REQ-09-001 | x |\n' \
  > "$FX/docs/traceability/zz.md"; g add -A docs
t "c14 a short row is a rule failure, not a crash" 1 'R1 .*cells'
new_fx; : > "$FX/docs/traceability/zz.md"; g add -A docs
t "c14 an empty traceability file lacks the header" 1 'R1 .*header'

# Case 15: --commit gives the same verdict as --message.
sc_good() { good; }
sc_notrailer() { good; msg "feat(beta): add queue"; }
sc_notest() {
  put src/Beta.java // REQ-01-002; row_code REQ-01-002 src/Beta.java
  msg "feat(x): y" "Spec: REQ-01-002"
}
sc_noann() { good; put src/Beta.java //; }
sc_hook() { hook tools/hooks/x.sh; }
sc_hookok() { hook tools/hooks/x.sh "Owner-Approval: ADR-0001"; }
sc_docs() { docs_change; msg "docs: note"; }
sc_draft() { good; eds 01 's/^Status: .*/Status: Draft for owner review/'; }
sc_two() { good2; }
for sc in good notrailer notest noann hook hookok docs draft two; do
  new_fx; "sc_$sc"
  ready --message "$MSG"; r1=$RC; o1=$OUT
  g commit -q -F "$MSG"; ready --commit HEAD
  if [ "$r1" = "$RC" ] && [ "$o1" = "$OUT" ]; then rt_ok
  else rt_bad "c15 $sc: --message and --commit differ" "$o1
--- vs ---
$OUT"; fi
done

# Case 16: speed on the full tree.
snapshot() {
  local d=$RT_WORK/real
  mkdir -p "$d/tools"
  cp -r "$RT_ROOT/docs" "$d/"
  cp -r "$RT_ROOT/tools/hooks" "$d/tools/"
  git -C "$d" init -q -b main
  git -C "$d" config user.name "Fixture User"
  git -C "$d" config user.email "dev@fixture.test"
  git -C "$d" add -A
  git -C "$d" commit -q -m "chore: snapshot"
}
now_ms() { date +%s%N | cut -c1-13; }
snapshot
FX=$RT_WORK/real
s=$(now_ms); ready --staged; e=$(now_ms)
expect "c16 staged mode on the full tree" 0
truth "c16 staged mode under 10 s ($((e - s)) ms)" test $((e - s)) -lt 10000
s=$(now_ms); ready --all; e=$(now_ms)
expect "c16 all mode on the full tree" 0
truth "c16 all mode under 30 s ($((e - s)) ms)" test $((e - s)) -lt 30000

# Case 17: the script passes the Tier 1 rules and holds no private detail.
pat=py; pat="${pat}thon"
mine=$(ls "$RT_ROOT"/tools/hooks/check-readiness.sh \
  "$RT_ROOT"/tools/hooks/readiness/*.sh 2>/dev/null)
truth "c17 script files exist" test -n "$mine"
for f in $mine "$RT_HERE"/readiness-*.sh "$RT_HERE"/test-readiness*.sh \
  "$RT_HERE"/run-all.sh; do
  [ -f "$f" ] || continue
  n=$(wc -l < "$f"); long=$(awk 'length($0) > 80 {c++} END {print c+0}' "$f")
  truth "c17 $(basename "$f") has $n lines (max 400)" test "$n" -le 400
  truth "c17 $(basename "$f") has $long long lines" test "$long" -eq 0
  truth "c17 $(basename "$f") has no forbidden language" \
    test -z "$(grep -il "$pat" "$f")"
done
for f in $mine; do
  OUT=$(grep -nE '([0-9]{1,3}\.){3}[0-9]{1,3}|https?://' "$f"); RC=0
  refute "c17 $(basename "$f") has no address or url" '.'
  OUT=$(grep -nEi '[a-z0-9-]+\.(com|net|org|io|dev|app|info)\b' "$f"); RC=0
  refute "c17 $(basename "$f") has no domain" '.'
  sec='BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30}'
  OUT=$(grep -nE "$sec" "$f"); RC=0
  refute "c17 $(basename "$f") has no secret" '.'
  OUT=$(grep -nE '<\(|>\(' "$f"); RC=0
  refute "c17 $(basename "$f") has no process substitution" '.'
done
# Fail closed when read_nul_cmd cannot create temp dir under TMPDIR.
new_fx; mkdir -p "$RT_WORK/no-tmp"; chmod 000 "$RT_WORK/no-tmp"
OUT=$(cd "$FX" && TMPDIR="$RT_WORK/no-tmp/sub" "$FX/$RT_SCRIPT" --all 2>&1)
RC=$?; chmod 700 "$RT_WORK/no-tmp"
expect "c17 unwritable TMPDIR fails closed" 2 'E0 '
new_fx
mkdir -p "$FX/tools/hooks/tests"
cp $mine "$FX/tools/hooks/" 2>/dev/null
cp -r "$RT_ROOT/tools/hooks/readiness" "$FX/tools/hooks/" 2>/dev/null
rm -f "$FX/tools/hooks/readiness/BASELINE"
cp "$RT_HERE"/readiness-*.sh "$RT_HERE"/test-readiness*.sh \
  "$RT_HERE"/run-all.sh "$FX/tools/hooks/tests/" 2>/dev/null
g add -f tools; OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "c17 the staged scripts pass check-staged.sh" 0
