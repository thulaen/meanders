#!/usr/bin/env bash
# Smoke tests for tools/hooks/check-readiness.sh on the real repository tree.
# REQ: REQ-23-063
# REQ: REQ-23-064
# REQ: REQ-23-070
# REQ: REQ-23-072
# REQ: REQ-23-092
# The real tree is copied into a scratch repository first, so the verdict
# does not depend on what is staged in the real repository right now.
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/readiness-lib.sh"
cd "$RT_ROOT" || exit 2

now_ms() { date +%s%N | cut -c1-13; }
timed() { # NAME LIMIT_MS ARGS...: run, then check the time target
  local name=$1 limit=$2 s e
  shift 2
  s=$(now_ms); ready "$@"; e=$(now_ms)
  truth "$name under $((limit / 1000)) s ($((e - s)) ms)" \
    test $((e - s)) -lt "$limit"
}

# The files exist and the script is runnable.
truth "script is executable" test -x "$RT_ROOT/$RT_SCRIPT"
for f in tools/hooks/readiness/ignore.txt tools/hooks/readiness/BASELINE \
  docs/traceability/overlaps-reviewed.md; do
  truth "$f exists" test -s "$RT_ROOT/$f"
done
truth "script has a bash shebang" \
  test "$(head -1 "$RT_ROOT/$RT_SCRIPT")" = '#!/usr/bin/env bash'
base=$(tr -d '[:space:]' < tools/hooks/readiness/BASELINE)
truth "baseline is a full id" test "${#base}" -ge 40
truth "baseline is a commit" git -c safe.directory='*' cat-file -e \
  "${base}^{commit}"
want=$(git -c safe.directory='*' log --format='%H %s' -- \
  docs/adr/0042-readiness-check-and-its-hook-changes.md \
  | grep " docs(adr): accept ADR-0042 and approve part 23$" | cut -d" " -f1)
truth "baseline is the commit that accepted ADR-0042" \
  test "$base" = "$want"
truth "baseline is an ancestor of HEAD" git -c safe.directory='*' \
  merge-base --is-ancestor "$base" HEAD
truth "lefthook.yml has readiness-staged" \
  grep -q '^    readiness-staged:' lefthook.yml
truth "lefthook.yml has readiness-message" \
  grep -q '^    readiness-message:' lefthook.yml
truth "lefthook.yml has readiness-tests" \
  grep -q '^    readiness-tests:' lefthook.yml
truth "GATE_VERSION ends with 0.10.0" \
  test "$(grep -vE '^[[:space:]]*(#|$)' tools/hooks/GATE_VERSION | tail -1)" \
  = 0.10.0
truth "check-push.sh calls --commit and --all" \
  grep -q 'check-readiness.sh" --commit' tools/hooks/check-push.sh
truth "check-push.sh calls --all" \
  grep -q 'check-readiness.sh" --all' tools/hooks/check-push.sh

# Bad arguments exit 2 and print usage.
FX=$RT_ROOT
ready; expect "no arguments" 2 'usage'
ready --help; expect "help" 2 'usage'
ready --nonsense; expect "unknown mode" 2 'usage'
ready --message; expect "message without a file" 2 'usage'
ready --commit; expect "commit without a sha" 2 'usage'

# A copy of the real working tree as a scratch repository.
snap=$RT_WORK/snap
mkdir -p "$snap"
git -c safe.directory='*' ls-files -co --exclude-standard -z \
  | xargs -0 cp --parents -t "$snap"
git -C "$snap" init -q -b main
git -C "$snap" config user.name "Fixture User"
git -C "$snap" config user.email "dev@fixture.test"
git -C "$snap" add -A
git -C "$snap" commit -q -m "chore: snapshot"
git -C "$snap" rev-parse HEAD > "$snap/tools/hooks/readiness/BASELINE"
printf 'smoke\n' > "$snap/docs/smoke-note.md"
git -C "$snap" add docs/smoke-note.md
git -C "$snap" commit -q -m "docs: note"
printf 'chore: nothing\n' > "$RT_WORK/msg.txt"

FX=$snap
timed "--staged on the real tree" 10000 --staged
expect "--staged on the real tree" 0
timed "--all on the real tree" 30000 --all
expect "--all on the real tree" 0
timed "--message on the real tree" 10000 --message "$RT_WORK/msg.txt"
expect "--message on the real tree" 0
timed "--commit on the real tree" 10000 --commit HEAD
expect "--commit on the real tree" 0
timed "--ci --commit HEAD on the real tree" 10000 --ci --commit HEAD
expect "--ci --commit HEAD on the real tree" 0

# The real repository itself (reads its index).
FX=$RT_ROOT
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*' \
  timed "--all in the real repository" 30000 --all
expect "--all in the real repository" 0
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*' \
  timed "--ci --commit HEAD in the real repository" 10000 --ci --commit HEAD
expect "--ci --commit HEAD in the real repository" 0
# Lambda /dev/fd parity: zero process substitutions in readiness scripts.
OUT=$(grep -rnE '<\(|>\(' "$RT_ROOT"/tools/hooks/check-readiness.sh \
  "$RT_ROOT"/tools/hooks/readiness/*.sh 2>/dev/null || true); RC=0
refute "zero process substitutions in readiness scripts" '.'

# Output format, and no private detail in the output.
FX=$snap
f1=$(ls "$snap"/docs/traceability/01-*.md)
awk -F'|' -v OFS='|' '$2 ~ /REQ-01-001 / { $3 = " PRIVMARK "; $6 = " " }
  { print }' "$f1" > "$f1.new"
mv "$f1.new" "$f1"
f2=$(ls "$snap"/docs/traceability/02-*.md)
awk '/^\| REQ-/ && !d { print "| REQ-02-001 | PRIVMARK | b |"; d = 1; next }
  { print }' "$f2" > "$f2.new"
mv "$f2.new" "$f2"
sed -i 's/^Open questions: none\./Open questions: PRIVMARK maybe?/' \
  "$snap"/docs/spec/02-*.md
git -C "$snap" add -A
ready --staged
expect "broken tree fails" 1 '^readiness: '
bad=$(printf '%s\n' "$OUT" \
  | grep -Evc '^readiness: [A-Z][0-9]+ [^ ]+:[0-9]+ .+$')
truth "every output line has the documented format ($bad bad)" test "$bad" -eq 0
refute "no row or part text in the output" 'PRIVMARK'
refute "no scratch path in the output" 'readiness-test'

rt_summary "test-readiness-smoke"
