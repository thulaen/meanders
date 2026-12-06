#!/usr/bin/env bash
# Tests for ADR-0085 review receipts, commit/push hooks, and CI verify-commit.
# REQ: REQ-23-084
# REQ: REQ-23-085
# REQ: REQ-23-086
# REQ: REQ-23-087
# REQ: REQ-23-088
# REQ: REQ-23-092
# REQ: REQ-23-099
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/receipt-test.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
export MEANDERS_HEAVY_STATE_FILE="$work/no-hv" MEANDERS_HEAVY_REQUIRE_STATE=0
pass=0; fail=0; fx_n=0
REV="Reviews: code,performance,architecture,security,tdd"
REV="${REV},observability,qa,docs,maintainability,jit-tests,adversarial"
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
new_repo() { # [pipe]
  fx_n=$((fx_n + 1))
  FX="$work/r$fx_n"; RDIR="$work/rcpt$fx_n"; REM="$work/rem$fx_n.git"
  mkdir -p "$FX/tools" "$FX/.claude" "$FX/docs/spec" \
    "$FX/docs/traceability" "$RDIR"
  cp -R "$root/tools/hooks" "$FX/tools/hooks"
  cp -R "$root/.claude/skills" "$FX/.claude/skills"
  [ "${1:-}" = pipe ] && printf 'ci@pipeline.test\n' \
    >> "$FX/tools/hooks/PIPELINE_AUTHORS"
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
  g() { git -C "$FX" "$@"; }
  g init -q -b main
  g config user.name "Test User"
  g config user.email "dev@fixture.test"
  printf 'line1\nline2\nline3\nline4\nline5\n' > "$FX/base.txt"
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

record_all() { # [EXTRA_SKILLS...]
  local s n=0 extra="$*"
  (cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
    MEANDERS_AUTHOR_SESSION="auth-1" \
    tools/hooks/review-receipt.sh init) >/dev/null 2>&1 || return 1
  local req
  req=$(cd "$FX" && tools/hooks/review-receipt.sh required) || return 1
  for s in $req $extra; do
    n=$((n + 1)); local sess="rev-$n"
    [ "$s" = adversarial ] && sess="adv-2"
    (cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
      tools/hooks/review-receipt.sh record \
      --skill "$s" --verdict PASS --session "$sess") >/dev/null 2>&1 \
      || return 1
  done
}

run_cmsg() { # runs check-commit-msg.sh on $MSG
  OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
    tools/hooks/check-commit-msg.sh "$MSG" 2>&1)
  RC=$?
}

commit_ok() { # runs check-commit-msg.sh then commits with updated $MSG
  run_cmsg
  [ "$RC" -eq 0 ] && g commit -q --no-verify -F "$MSG"
}

run_push() { # LOCAL REMOTE
  OUT=$(printf 'refs/heads/main %s refs/heads/main %s\n' "$1" "$2" \
    | (cd "$FX" && tools/hooks/check-push.sh 2>&1))
  RC=$?
}

run_vcommit() { # SHA
  OUT=$(cd "$FX" && tools/hooks/review-receipt.sh verify-commit "$1" 2>&1)
  RC=$?
}

# T1: Valid receipt with all required PASS -> commit succeeds, trailers added.
new_repo
printf 'hello\n' > "$FX/notes.md"; g add notes.md
record_all
write_msg "docs: add notes" "$REV" "$DOM"
commit_ok
check "T1 valid receipt accepted" 0
OUT=$(g log -1 --format=%B); RC=0
check "T1 Review-Receipt added" 0 '^Review-Receipt: '
check "T1 Review-Skills added" 0 '^Review-Skills: '
check "T1 Gates-Passed 0.10.0 added" 0 '^Gates-Passed: commit@0\.10\.0$'
run_push "$(g rev-parse HEAD)" "$(git -C "$REM" rev-parse main)"
check "T1 valid commit passes push" 0
run_vcommit "$(g rev-parse HEAD)"
check "T1 valid commit passes verify-commit" 0

# T2: Missing receipt -> rejected naming missing receipt/skills.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
write_msg "docs: no receipt" "$REV" "$DOM"
run_cmsg
check "T2 missing receipt rejected naming skills" 1 'missing skills:.*code'

# T3: Changed line edited after review -> key changes -> rejected.
new_repo
printf 'v1\n' > "$FX/notes.md"; g add notes.md
record_all
printf 'v2\n' > "$FX/notes.md"; g add notes.md
write_msg "docs: edited after review" "$REV" "$DOM"
run_cmsg
check "T3 edit after review rejected" 1 'receipt'

# T4: Required skill FAIL -> rejected.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_all
(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" tools/hooks/review-receipt.sh \
  record --skill security --verdict FAIL --session rev-1) >/dev/null 2>&1
write_msg "docs: fail verdict" "$REV" "$DOM"
run_cmsg
check "T4 FAIL verdict rejected" 1 'security'

# T5: SKILL.md edited after receipt recorded -> hash mismatch -> rejected.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_all
printf '\n# changed\n' >> "$FX/.claude/skills/code-review/SKILL.md"
write_msg "docs: stale skill hash" "$REV" "$DOM"
run_cmsg
check "T5 stale SKILL.md hash rejected" 1 'hash|code'

# T6: adversarial session equals author_session -> rejected.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_all
(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" tools/hooks/review-receipt.sh \
  record --skill adversarial --verdict PASS --session auth-1) >/dev/null 2>&1
write_msg "docs: same session" "$REV" "$DOM"
run_cmsg
check "T6 adversarial same session rejected" 1 'adversarial|session'

# T7: Mismatched Review-Receipt trailer -> push & verify-commit reject.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_all
write_msg "docs: bad trailer" "$REV" "$DOM"
commit_ok
bad_msg="$work/bad7.txt"
g log -1 --format=%B | sed 's/^Review-Receipt: .*/Review-Receipt: deadbeef/' \
  > "$bad_msg"
g commit -q --no-verify --amend -F "$bad_msg"
run_push "$(g rev-parse HEAD)" "$(git -C "$REM" rev-parse main)"
check "T7 mismatched Review-Receipt fails push" 1 'Review-Receipt|patch'
run_vcommit "$(g rev-parse HEAD)"
check "T7 mismatched Review-Receipt fails verify-commit" 1

# T8: docs/methods/* requires all 4 domain skills.
new_repo
mkdir -p "$FX/docs/methods"
printf '# M\n' > "$FX/docs/methods/M1.md"; g add docs/methods/M1.md
record_all
write_msg "docs: method" "$REV" "$DOM"
run_cmsg
check "T8 docs/methods missing domain skills rejected" 1 'clean-room-ip'
write_msg "docs: method" "$REV" \
  "$DOM,clean-room-ip,policy-guardrail"
run_cmsg
check "T8 docs/methods with all 4 passes" 0

# T9 & T18: *.java requires 3 Java skills; unmatched *.ts requires
# spec-compliance and api-contract.
new_repo
mkdir -p "$FX/tools/sub"
printf 'export const x = 1;\n' > "$FX/tools/sub/a.ts"; g add tools/sub/a.ts
OUT=$(cd "$FX" && tools/hooks/review-receipt.sh required); RC=$?
check "T18 unmatched .ts requires spec-compliance" 0 'spec-compliance'
check "T18 unmatched .ts requires api-contract" 0 'api-contract'
new_repo
mkdir -p "$FX/backend/src"
printf 'class A {}\n' > "$FX/backend/src/A.java"; g add backend/src/A.java
OUT=$(cd "$FX" && tools/hooks/review-receipt.sh required); RC=$?
check "T9 .java requires concurrency-idempotency" 0 'concurrency-idempotency'
check "T9 .java requires resilience-fault" 0 'resilience-fault'
check "T9 .java requires caching-consistency" 0 'caching-consistency'

# T10: verify-commit fails when Review-Skills omits a required skill.
new_repo
mkdir -p "$FX/docs/methods"
printf '# M\n' > "$FX/docs/methods/M1.md"; g add docs/methods/M1.md
record_all
write_msg "docs: method" "$REV" "$DOM,clean-room-ip,policy-guardrail"
commit_ok
m10="$work/bad10.txt"
g log -1 --format=%B | sed 's/policy-guardrail:[^,]*,//' > "$m10"
g commit -q --no-verify --amend -F "$m10"
run_vcommit "$(g rev-parse HEAD)"
check "T10 verify-commit rejects missing skill" 1 'policy-guardrail'

# T11 & T12: Conflict-free rebase onto upstream edit near hunk and SKILL.md
# edit keeps zero-context patch key valid and passes push + verify-commit.
new_repo
printf 'line1\nline2\nline3\nline4\nline5-mine\n' > "$FX/base.txt"
g add base.txt
record_all
write_msg "docs: edit line5" "$REV" "$DOM"
commit_ok
mine=$(g rev-parse HEAD)
g checkout -q -b up HEAD~1
printf 'line1-up\nline2\nline3\nline4\nline5\n' > "$FX/base.txt"
printf '\n# upstream skill edit\n' >> "$FX/.claude/skills/code-review/SKILL.md"
g add base.txt .claude/skills/code-review/SKILL.md
g commit -q --no-verify -m "chore: upstream"
up=$(g rev-parse HEAD)
g push -q --no-verify origin up:main
g checkout -q main
g rebase -q up
run_push "$(g rev-parse HEAD)" "$up"
check "T11/T12 rebased commit passes push" 0
run_vcommit "$(g rev-parse HEAD)"
check "T11/T12 rebased commit passes verify-commit" 0

# T13 & T15: MEANDERS_AMEND=1 message-only and diff-changing amends.
new_repo
printf 'a\n' > "$FX/notes.md"; g add notes.md
record_all
write_msg "docs: v1" "$REV" "$DOM"
commit_ok
write_msg "docs: v1 reworded" "$REV" "$DOM"
OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/check-commit-msg.sh "$MSG" 2>&1); RC=$?
check "T13 amend without MEANDERS_AMEND fails closed" 1
OUT=$(cd "$FX" && MEANDERS_AMEND=1 MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/check-commit-msg.sh "$MSG" 2>&1); RC=$?
check "T13 MEANDERS_AMEND=1 message-only amend passes" 0
printf 'b\n' >> "$FX/notes.md"; g add notes.md; n=0
(cd "$FX" && MEANDERS_AMEND=1 MEANDERS_RECEIPT_DIR="$RDIR" \
  MEANDERS_AUTHOR_SESSION="auth-1" \
  tools/hooks/review-receipt.sh init) >/dev/null 2>&1
for s in $(cd "$FX" && MEANDERS_AMEND=1 tools/hooks/review-receipt.sh required)
do
  n=$((n + 1)); sess="rev-$n"; [ "$s" = adversarial ] && sess="adv-2"
  (cd "$FX" && MEANDERS_AMEND=1 MEANDERS_RECEIPT_DIR="$RDIR" \
    tools/hooks/review-receipt.sh record --skill "$s" \
    --verdict PASS --session "$sess") >/dev/null 2>&1
done
write_msg "docs: v2" "$REV" "$DOM"
OUT=$(cd "$FX" && MEANDERS_AMEND=1 MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/check-commit-msg.sh "$MSG" 2>&1); RC=$?
check "T15 MEANDERS_AMEND=1 diff-changing amend passes" 0
g commit -q --no-verify --amend -F "$MSG"
run_vcommit "$(g rev-parse HEAD)"
check "T15 amended commit passes verify-commit" 0

# T14, T16, T17: Disagreeing trailers, duplicate/stale stripping, hand-typed.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_all
write_msg "docs: stale" "$REV" "$DOM" \
  "Review-Receipt: old1" "Review-Receipt: old2" \
  "Review-Skills: code:000000000000"
run_cmsg
check "T16 stale/duplicate trailers cleaned" 0
rc_cnt=$(grep -c '^Review-Receipt:' "$MSG")
rs_cnt=$(grep -c '^Review-Skills:' "$MSG")
RC=0; [ "$rc_cnt" -eq 1 ] && [ "$rs_cnt" -eq 1 ] || RC=1
OUT="rc=$rc_cnt rs=$rs_cnt"
check "T16 exactly one Review-Receipt and Review-Skills" 0
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
write_msg "docs: hand-typed" "$REV" "$DOM" "Review-Receipt: abcdef123456"
run_cmsg
check "T17 hand-typed Review-Receipt without file fails" 1

# T19: Binary-only and empty-file non-empty keys (mode/rename in edge suite).
new_repo
printf '\000\001\002\003' > "$FX/bin.dat"; g add bin.dat
k1=$(cd "$FX" && git config core.abbrev 7 && \
  tools/hooks/review-receipt.sh key)
k2=$(cd "$FX" && git config core.abbrev 12 && \
  tools/hooks/review-receipt.sh key)
RC=0; [ -n "$k1" ] && [ "$k1" = "$k2" ] || RC=1
OUT="k1=$k1 k2=$k2"
check "T19 binary key non-empty and core.abbrev-invariant" 0
record_all
write_msg "chore: add binary" "$REV" "$DOM"
commit_ok
check "T19 binary commit passes" 0
run_vcommit "$(g rev-parse HEAD)"
check "T19 binary commit passes verify-commit" 0

new_repo
: > "$FX/empty.keep"; g add empty.keep
record_all
write_msg "chore: empty file" "$REV" "$DOM"
commit_ok
check "T19 empty new file passes" 0
run_vcommit "$(g rev-parse HEAD)"
check "T19 empty new file passes verify-commit" 0

# T20 & Edge cases: Empty diff, malformed receipt, missing dir, pipeline exempt
new_repo
write_msg "docs: empty" "$REV" "$DOM"
run_cmsg
check "E1 empty staged diff rejected" 1 'empty'
printf 'x\n' > "$FX/notes.md"; g add notes.md
OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$work/no-such-dir" \
  tools/hooks/check-commit-msg.sh "$MSG" 2>&1); RC=$?
check "E5 missing receipt dir fails closed" 1
record_all
k=$(cd "$FX" && tools/hooks/review-receipt.sh key)
printf 'bad_line_here\n' >> "$RDIR/$k.receipt"
run_cmsg
check "E5 malformed receipt fails closed" 1

new_repo pipe
g config user.email "ci@pipeline.test"
printf 'bad\n' > "$FX/notes.md"; g add notes.md
g commit -q --no-verify -m "docs: bad"
orig=$(g rev-parse HEAD)
write_msg 'Revert "docs: bad"'
run_cmsg
check "E3 forged pipeline revert without genuine revert fails" 1
g revert --no-commit HEAD >/dev/null 2>&1
write_msg 'Revert "docs: bad"' "This reverts commit $orig."
run_cmsg
check "E3 genuine pipeline revert exempt at commit" 0

# T22 (ADR-0095): 10th review maintainability and 0.6.0 -> 0.7.0 verify-commit.
new_repo
printf 'm1\n' > "$FX/notes.md"; g add notes.md
record_all
REV9="Reviews: code,performance,architecture,security,tdd"
REV9="${REV9},observability,qa,docs,adversarial"
write_msg "docs: old nine tokens" "$REV9" "$DOM"
run_cmsg
check "T22 missing maintainability rejected at commit" 1 'maintainability'
k=$(cd "$FX" && tools/hooks/review-receipt.sh key)
sk9="code:aaaaaaaaaaaa,performance:bbbbbbbbbbbb,architecture:cccccccccccc"
sk9="${sk9},security:dddddddddddd,tdd:eeeeeeeeeeee,observability:ffffffffffff"
sk9="${sk9},qa:111111111111,docs:222222222222,adversarial:333333333333"
sk9="${sk9},privacy-redaction:444444444444,aegis-lessons:555555555555"
write_msg "docs: legacy 0.6.0 commit" "$REV9" "$DOM" \
  "Gates-Passed: commit@0.6.0" "Review-Receipt: $k" "Review-Skills: $sk9"
g commit -q --no-verify -F "$MSG"
run_vcommit "$(g rev-parse HEAD)"
check "T22 verify-commit accepts commit@0.6.0 with 9 core" 0
printf 'm2\n' > "$FX/notes.md"; g add notes.md
k2=$(cd "$FX" && tools/hooks/review-receipt.sh key)
write_msg "docs: bad 0.7.0 commit" "$REV" "$DOM" \
  "Gates-Passed: commit@0.7.0" "Review-Receipt: $k2" "Review-Skills: $sk9"
g commit -q --no-verify -F "$MSG"; run_vcommit "$(g rev-parse HEAD)"
check "T22 verify-commit rejects 0.7.0 missing maintainability" 1 \
  'maintainability'
write_msg "docs: no gate trailer" "$REV" "$DOM" \
  "Review-Receipt: $k2" "Review-Skills: $sk9,maintainability:666666666666"
g commit -q --amend --no-verify -F "$MSG"; run_vcommit "$(g rev-parse HEAD)"
check "T22 verify-commit rejects missing Gates-Passed" 1 'Gates-Passed'

printf 'test-review-receipt: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
