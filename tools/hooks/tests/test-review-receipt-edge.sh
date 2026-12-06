#!/usr/bin/env bash
# Additional ADR-0085 tests: T14, T19 mode/rename/del, T20 merge, security.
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
work=$(mktemp -d "$tmp/receipt-edge.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
export MEANDERS_HEAVY_STATE_FILE="$work/no-heavy-state.json"
export MEANDERS_HEAVY_REQUIRE_STATE=0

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

new_repo() {
  fx_n=$((fx_n + 1))
  FX="$work/r$fx_n"; RDIR="$work/rcpt$fx_n"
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
  g() { git -C "$FX" "$@"; }
  g init -q -b main
  g config user.name "Test User"
  g config user.email "dev@fixture.test"
  printf 'hello\n' > "$FX/base.txt"
  : > "$FX/empty.keep"
  g add base.txt empty.keep tools .claude docs
  g commit -q --no-verify -m "chore: init"
}

write_msg() {
  MSG="$work/msg$fx_n.txt"
  printf '%s\n\n' "$1" > "$MSG"; shift
  for l in "$@"; do printf '%s\n' "$l" >> "$MSG"; done
}

record_all() {
  (cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" MEANDERS_AUTHOR_SESSION="a1" \
    tools/hooks/review-receipt.sh init) >/dev/null 2>&1 || return 1
  local s ss n=0
  for s in $(cd "$FX" && tools/hooks/review-receipt.sh required); do
    n=$((n + 1)); ss="r$n"; [ "$s" = adversarial ] && ss="adv2"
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

# T14: Domain-Reviews claims an extra skill absent from receipt -> rejected.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
record_all
write_msg "docs: extra claimed" "$REV" "$DOM,clean-room-ip"
run_cmsg
check "T14 extra claimed skill absent from receipt fails" 1 'clean-room-ip'

# T19: Mode-only change, pure rename, deleted empty file.
new_repo
chmod +x "$FX/base.txt"; g add base.txt
record_all
write_msg "chore: chmod" "$REV" "$DOM"
run_cmsg; check "T19 mode-only passes commit-msg" 0
g commit -q --no-verify -F "$MSG"
run_vcommit "$(g rev-parse HEAD)"
check "T19 mode-only passes verify-commit" 0

new_repo
g mv base.txt renamed.txt
record_all
write_msg "chore: rename" "$REV" "$DOM"
run_cmsg; check "T19 pure rename passes commit-msg" 0
g commit -q --no-verify -F "$MSG"
run_vcommit "$(g rev-parse HEAD)"
check "T19 pure rename passes verify-commit" 0

new_repo
g rm -q empty.keep
record_all
write_msg "chore: remove empty" "$REV" "$DOM"
run_cmsg; check "T19 deleted empty file passes commit-msg" 0
g commit -q --no-verify -F "$MSG"
run_vcommit "$(g rev-parse HEAD)"
check "T19 deleted empty file passes verify-commit" 0

# T20: Non-pipeline merge commit needs receipt over first-parent diff.
new_repo
g checkout -q -b side
printf 'side\n' > "$FX/side.md"; g add side.md
g commit -q --no-verify -m "docs: side"
g checkout -q main
printf 'main\n' > "$FX/main.md"; g add main.md
g commit -q --no-verify -m "docs: main"
g merge --no-commit --no-ff side >/dev/null 2>&1
write_msg "chore: merge side" "$REV" "$DOM"
run_cmsg
check "T20 non-pipeline merge without receipt fails" 1 'missing skills'
record_all
write_msg "chore: merge side" "$REV" "$DOM"
run_cmsg
check "T20 non-pipeline merge with receipt passes" 0
g commit -q --no-verify -F "$MSG"
run_vcommit "$(g rev-parse HEAD)"
check "T20 non-pipeline merge passes verify-commit" 0

# Security regressions: newline injection, skill traversal, trailing pipe, glob.
new_repo
printf 'x\n' > "$FX/notes.md"; g add notes.md
OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
  MEANDERS_AUTHOR_SESSION=$'a1\nskill=code|0000|PASS|x' \
  tools/hooks/review-receipt.sh init 2>&1); RC=$?
check "SEC newline injection in author_session rejected" 1
record_all
OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/review-receipt.sh record --skill "../skills/code" \
  --verdict PASS --session r1 2>&1); RC=$?
check "SEC path traversal in skill name rejected" 1
write_msg "docs: glob" "$REV" "$DOM,*"
run_cmsg
check "SEC wildcard glob in Domain-Reviews rejected" 1 'invalid claimed skill'
k=$(cd "$FX" && tools/hooks/review-receipt.sh key)
sed -i 's/^\(skill=code|.*\)/\1|/' "$RDIR/$k.receipt"
write_msg "docs: trailing pipe" "$REV" "$DOM"
run_cmsg
check "SEC trailing pipe in receipt line rejected" 1 'malformed'

printf 'test-review-receipt-edge: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
