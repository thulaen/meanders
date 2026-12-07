#!/usr/bin/env bash
# Tests for GATE_VERSION 0.10.0 (ADR-0104, ADR-0105, ADR-0107, ADR-0109,
# ADR-0110): jit-tests 11th core review, >= 2 distinct subagent sessions,
# runtime-error and test-fixtures skill checklists, 0.6.0-0.10.0 compat, and
# mutate-hooks.sh --jobs 1..72.
# REQ: REQ-17-015
# REQ: REQ-20-012
# REQ: REQ-20-029
# REQ: REQ-23-085
# REQ: REQ-23-087
# REQ: REQ-23-092
# REQ: REQ-23-095
# REQ: REQ-23-096
# REQ: REQ-23-097
# REQ: REQ-23-099
# REQ: REQ-23-100
# REQ: REQ-29-023
# REQ: REQ-29-024
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/gate0100.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
export MEANDERS_HEAVY_STATE_FILE="$work/no-hv" MEANDERS_HEAVY_REQUIRE_STATE=0

pass=0; fail=0; fx_n=0
REV10="Reviews: code,performance,architecture,security,tdd"
REV10="${REV10},observability,qa,docs,maintainability,adversarial"
REV11="Reviews: code,performance,architecture,security,tdd"
REV11="${REV11},observability,qa,docs,maintainability,jit-tests,adversarial"
DOM="Domain-Reviews: privacy-redaction,aegis-lessons"

check() { # NAME WANT_RC [GREP_PAT]
  local name=$1 want=$2 pat=${3:-}
  if [ "$RC" -ne "$want" ]; then
    fail=$((fail + 1))
    printf 'FAIL: %s (rc %s, want %s)\n' "$name" "$RC" "$want"
    printf '%s\n' "$OUT" | head -5 | sed 's/^/    /'
    return
  fi
  if [ -n "$pat" ] && ! printf '%s\n' "$OUT" | grep -Eq "$pat"; then
    fail=$((fail + 1))
    printf 'FAIL: %s (missing /%s/)\n' "$name" "$pat"
    printf '%s\n' "$OUT" | head -5 | sed 's/^/    /'
    return
  fi
  pass=$((pass + 1))
}

new_repo() {
  fx_n=$((fx_n + 1))
  FX="$work/r$fx_n"; RDIR="$work/rcpt$fx_n"; REM="$work/rem$fx_n.git"
  mkdir -p "$FX/tools" "$FX/.claude" "$FX/docs/spec" \
    "$FX/docs/traceability" "$RDIR"
  cp -R "$root/tools/hooks" "$FX/tools/hooks"
  cp -R "$root/.claude/skills" "$FX/.claude/skills"
  printf '# Part 1\n\nStatus: Approved\n\n## Rules\n\nOk.\n\n' \
    > "$FX/docs/spec/01-x.md"
  printf '## Open questions\n\nOpen questions: none.\n' \
    >> "$FX/docs/spec/01-x.md"
  {
    printf '# Traceability\n\nStatus: Approved\n\n'
    printf '| ID | Requirement | Section | Test cases | Edge cases | Code |\n'
    printf '|---|---|---|---|---|---|\n'
    printf '| REQ-01-001 | Rule one. | Rules | T1. | E1. | none yet |\n'
  } > "$FX/docs/traceability/01-x.md"
  g() { git -C "$FX" -c user.name="Test User" -c user.email="dev@fixture.test" \
    -c core.hooksPath=/dev/null "$@"; }
  g init -q -b main
  g config user.name "Test User"
  g config user.email "dev@fixture.test"
  printf 'base\n' > "$FX/base.txt"
  g add base.txt tools .claude docs
  g commit -q --no-verify -m "chore: init"
  g rev-parse HEAD > "$FX/tools/hooks/readiness/BASELINE"
  g add tools/hooks/readiness/BASELINE
  g commit -q --no-verify --amend --no-edit
  git init -q --bare -b main "$REM"
  g remote add origin "$REM"
  g push -q --no-verify origin main
}

write_msg() { # SUBJECT [LINES...]
  MSG="$work/msg$fx_n.txt"
  printf '%s\n\n' "$1" > "$MSG"
  shift
  for l in "$@"; do printf '%s\n' "$l" >> "$MSG"; done
}

record_nsess() { # N_REVIEWER_SESSIONS [SKIP_SKILL] [REUSE_MODE]
  local n_rev=$1 skip=${2:-} reuse=${3:-0} s i=0 ss
  (cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
    MEANDERS_AUTHOR_SESSION="auth-1" \
    tools/hooks/review-receipt.sh init) >/dev/null 2>&1 || return 1
  for s in $(cd "$FX" && tools/hooks/review-receipt.sh required); do
    [ "$s" = "$skip" ] && continue
    if [ "$reuse" -eq 3 ]; then
      ss="auth-1"
    elif [ "$s" = "adversarial" ]; then
      ss="adv-1"
    elif [ "$n_rev" -eq 0 ]; then
      if [ "$reuse" -eq 2 ]; then ss="adv-1"; else ss="auth-1"; fi
    elif [ "$reuse" -eq 1 ] && [ "$i" -eq 0 ]; then
      i=1; ss="auth-1"
    else
      i=$(( (i % n_rev) + 1 ))
      ss="rev-$i"
    fi
    (cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
      tools/hooks/review-receipt.sh record --skill "$s" \
      --verdict PASS --session "$ss") >/dev/null 2>&1 || return 1
  done
}

run_cmsg() {
  OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
    tools/hooks/check-commit-msg.sh "$MSG" 2>&1); RC=$?
}

run_vcommit() {
  OUT=$(cd "$FX" && tools/hooks/review-receipt.sh verify-commit "$1" 2>&1)
  RC=$?
}

run_push() {
  OUT=$(printf 'refs/heads/main %s refs/heads/main %s\n' "$1" "$2" \
    | (cd "$FX" && tools/hooks/check-push.sh 2>&1)); RC=$?
}

# 1. jit-tests required on 0.10.0.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
OUT=$(cd "$FX" && tools/hooks/review-receipt.sh required); RC=$?
check "G0100 required includes jit-tests" 0 '^jit-tests$'

# 2. Missing jit-tests in Reviews: trailer rejected at commit-msg.
record_nsess 4
write_msg "docs: ten reviews" "$REV10" "$DOM"
run_cmsg
check "G0100 10-skill Reviews line rejected" 1 'jit-tests|eleven'

# 3. Missing jit-tests in receipt rejected by verify-staged.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_nsess 4 jit-tests
write_msg "docs: missing jit-tests receipt" "$REV11" "$DOM"
run_cmsg
check "G0100 missing jit-tests in receipt rejected" 1 \
  'missing required skills:.*jit-tests'

# 4. jit-tests FAIL verdict and stale SKILL.md hash rejected.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_nsess 4
(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" tools/hooks/review-receipt.sh \
  record --skill jit-tests --verdict FAIL --session rev-2) >/dev/null 2>&1
write_msg "docs: fail jit-tests" "$REV11" "$DOM"
run_cmsg
check "G0100 jit-tests FAIL verdict rejected" 1 'jit-tests verdict is FAIL'

new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_nsess 4
printf '\n# stale\n' >> "$FX/.claude/skills/jit-tests-review/SKILL.md"
write_msg "docs: stale jit-tests skill" "$REV11" "$DOM"
run_cmsg
check "G0100 stale jit-tests SKILL.md hash rejected" 1 \
  'hash mismatch.*jit-tests'

# 5. Session count enforcement (>= 2 distinct sessions on 0.10.0, ADR-0109).
# All required skills reusing author_session = 1 distinct session -> rejected.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_nsess 0 "" 3
write_msg "docs: 1 session all-auth" "$REV11" "$DOM"
run_cmsg
check "G0100 1 distinct session rejected" 1 \
  '2 distinct sessions \(got 1\)'

# Padding with an unrequired skill (in receipt OR Domain-Reviews) must NOT
# bypass the >= 2 distinct sessions floor.
(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" tools/hooks/review-receipt.sh \
  record --skill database-rls --verdict PASS --session pad-2) >/dev/null 2>&1
write_msg "docs: 1 session padded" "$REV11" "$DOM"
run_cmsg
check "G0100 1 distinct session (even padded) rejected" 1 \
  '2 distinct sessions \(got 1\)'
write_msg "docs: 1 session domain-padded" "$REV11" "$DOM,database-rls"
run_cmsg
check "G0100 1 distinct session (Domain-Reviews padded) rejected" 1 \
  '2 distinct sessions \(got 1\)'

# 1 independent reviewer (all 11 core + domain incl. adv) + author = 2 -> pass.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_nsess 0 "" 2
write_msg "docs: 2 sessions independent reviewer" "$REV11" "$DOM"
run_cmsg
check "G0100 exact 2 distinct sessions accepted" 0
g commit -q --no-verify -F "$MSG"
run_push "$(g rev-parse HEAD)" "$(git -C "$REM" rev-parse main)"
check "G0100 commit@0.10.0 (2 sessions) passes check-push" 0
run_vcommit "$(g rev-parse HEAD)"
check "G0100 commit@0.10.0 (2 sessions) passes verify-commit" 0

# 1 extra reviewer + 1 adversarial + 1 author = 3 distinct sessions -> pass.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_nsess 1
write_msg "docs: 3 sessions" "$REV11" "$DOM"
run_cmsg
check "G0100 3 distinct sessions still accepted" 0

# Pre-0.10.0 GATE_VERSION (0.9.0) skips check_min_sessions;
# empty GATE_VERSION fails closed and enforces >= 2 distinct sessions.
new_repo
sed -i '/^0\.10\.0$/d' "$FX/tools/hooks/GATE_VERSION"
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_nsess 0 "" 2
OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/review-receipt.sh verify-staged "" 2>&1); RC=$?
check "G0100 GATE_VERSION 0.9.0 allows 2 sessions" 0
OUT=$(bash -c '
  die() { printf "%s\n" "$*" >&2; exit 1; }
  . "$1"
  declare -A ssess=([code]=auth-1 [adversarial]=auth-1)
  check_min_sessions "0.9.0" "auth-1" "$(printf "code\nadversarial")"
' _ "$FX/tools/hooks/receipt-helpers.sh" 2>&1); RC=$?
check "G0100 check_min_sessions 0.9.0 allows 1 session" 0

printf '# empty\n' > "$FX/tools/hooks/GATE_VERSION"
record_nsess 0 "" 3
OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/review-receipt.sh verify-staged "" 2>&1); RC=$?
check "G0100 empty GATE_VERSION fails closed on 1 session" 1 \
  '2 distinct sessions \(got 1\)'

# 6. verify-commit backward compat: 0.6.0 (9), 0.7.0-0.9.0 (10), 0.10.0 (11).
new_repo
sk9="code:aaaaaaaaaaaa,performance:bbbbbbbbbbbb,architecture:cccccccccccc"
sk9="${sk9},security:dddddddddddd,tdd:eeeeeeeeeeee,observability:ffffffffffff"
sk9="${sk9},qa:111111111111,docs:222222222222,adversarial:333333333333"
sk9="${sk9},privacy-redaction:444444444444,aegis-lessons:555555555555"
sk10="${sk9},maintainability:666666666666"
sk11="${sk10},jit-tests:777777777777"

printf 'v6\n' > "$FX/notes.md"; g add notes.md
k=$(cd "$FX" && tools/hooks/review-receipt.sh key)
write_msg "docs: v0.6.0" "$REV10" "$DOM" \
  "Gates-Passed: commit@0.6.0" "Review-Receipt: $k" "Review-Skills: $sk9"
g commit -q --no-verify -F "$MSG"
run_vcommit "$(g rev-parse HEAD)"
check "G0100 verify-commit accepts 0.6.0 with 9 core" 0

for gv in 0.7.0 0.8.0 0.9.0; do
  printf 'v=%s\n' "$gv" > "$FX/notes.md"; g add notes.md
  k=$(cd "$FX" && tools/hooks/review-receipt.sh key)
  write_msg "docs: v$gv ok" "$REV10" "$DOM" \
    "Gates-Passed: commit@$gv" "Review-Receipt: $k" "Review-Skills: $sk10"
  g commit -q --no-verify -F "$MSG"
  run_vcommit "$(g rev-parse HEAD)"
  check "G0100 verify-commit accepts $gv with 10 core" 0

  printf 'vbad=%s\n' "$gv" > "$FX/notes.md"; g add notes.md
  k=$(cd "$FX" && tools/hooks/review-receipt.sh key)
  write_msg "docs: v$gv bad" "$REV10" "$DOM" \
    "Gates-Passed: commit@$gv" "Review-Receipt: $k" "Review-Skills: $sk9"
  g commit -q --no-verify -F "$MSG"
  run_vcommit "$(g rev-parse HEAD)"
  check "G0100 verify-commit rejects $gv missing maintainability" 1 \
    'maintainability'
done

printf 'v10bad\n' > "$FX/notes.md"; g add notes.md
k=$(cd "$FX" && tools/hooks/review-receipt.sh key)
write_msg "docs: v0.10.0 bad" "$REV11" "$DOM" \
  "Gates-Passed: commit@0.10.0" "Review-Receipt: $k" "Review-Skills: $sk10"
g commit -q --no-verify -F "$MSG"
run_vcommit "$(g rev-parse HEAD)"
check "G0100 verify-commit rejects 0.10.0 missing jit-tests" 1 'jit-tests'

printf 'v10ok\n' > "$FX/notes.md"; g add notes.md
k=$(cd "$FX" && tools/hooks/review-receipt.sh key)
write_msg "docs: v0.10.0 ok" "$REV11" "$DOM" \
  "Gates-Passed: commit@0.10.0" "Review-Receipt: $k" "Review-Skills: $sk11"
g commit -q --no-verify -F "$MSG"
run_vcommit "$(g rev-parse HEAD)"
check "G0100 verify-commit accepts 0.10.0 with 11 core" 0

# 7. mutate-hooks.sh --jobs validation (1..72, ADR-0107).
OUT=$(bash "$here/mutate-hooks.sh" --jobs 0 2>&1); RC=$?
check "G0100 mutate-hooks --jobs 0 rejected" 2 '1\.\.72'
OUT=$(bash "$here/mutate-hooks.sh" --jobs=0 2>&1); RC=$?
check "G0100 mutate-hooks --jobs=0 rejected" 2 '1\.\.72'
OUT=$(bash "$here/mutate-hooks.sh" -j 73 2>&1); RC=$?
check "G0100 mutate-hooks -j 73 rejected" 2 '1\.\.72'
OUT=$(bash "$here/mutate-hooks.sh" --jobs abc 2>&1); RC=$?
check "G0100 mutate-hooks --jobs abc rejected" 2 '1\.\.72'
OUT=$(bash "$here/mutate-hooks.sh" --jobs 72 --target no-such 2>&1); RC=$?
check "G0100 mutate-hooks --jobs 72 accepted (filter miss)" 2 'no mutants'

# 8. Runtime errors and crash paths checklist in code-review and qa-review.
for sk in code-review qa-review; do
  OUT=$(cat "$root/.claude/skills/$sk/SKILL.md" 2>&1); RC=$?
  check "G0100 $sk includes runtime errors and crash paths" 0 \
    'Runtime errors and crash paths:'
  check "G0100 $sk covers fail-closed error handling" 0 'fail-closed'
done

# 9. Test fixtures checklist in tdd-review (ADR-0110).
OUT=$(tr '\n' ' ' < "$root/.claude/skills/tdd-review/SKILL.md" 2>&1); RC=$?
check "G0100 tdd-review includes test fixtures checklist" 0 'Test fixtures:'
check "G0100 tdd-review covers hermetic /srv/data cleanup" 0 \
  'hermetic.*/srv/data.*cleanup'
check "G0100 tdd-review covers realistic schema-aligned fixtures" 0 \
  'realistic and schema-aligned.*never mocking PostgreSQL'
check "G0100 tdd-review covers deterministic clocks and seeds" 0 \
  'deterministic.*fixed clocks.*seeds'
check "G0100 tdd-review covers ADR-0019 redaction" 0 'redacted.*ADR-0019'

printf 'test-gate-0100-hooks: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
