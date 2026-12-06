#!/usr/bin/env bash
# Tests for ADR-0100 global heavy-run failure and fault blocker (0.9.0).
# Covers check-heavy-gate.sh, lefthook.yml wiring, and end-to-end blocking
# across check-staged.sh, check-commit-msg.sh (including Revert), check-push.sh.
# REQ: REQ-23-094
# REQ: REQ-23-099
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/heavy-gate.XXXXXX") || exit 2
trap 'chmod 700 "$work/locked" 2>/dev/null || true; rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2

gate="$here/../check-heavy-gate.sh"
sf="$work/status.json"
NOW="2026-12-04T12:00:00Z"
pass=0; fail=0

check() { # NAME WANT_RC [REGEX]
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

run_gate() { # [EXTRA_ENV...]
  OUT=$(env MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="$NOW" \
    "$@" "$gate" 2>&1)
  RC=$?
}

write_sf() { printf '%s\n' "$1" > "$sf"; }

# 1. Missing state file: passes when optional, fails closed when required.
rm -f "$sf"
run_gate MEANDERS_HEAVY_REQUIRE_STATE=0
check "H01 missing file passes when not required" 0

run_gate MEANDERS_HEAVY_REQUIRE_STATE=1
check "H02 missing file fails closed when required" 1 'missing required'

# 2. Non-regular file, broken symlink, and unreadable file fail closed.
mkdir -p "$work/adir"
OUT=$(MEANDERS_HEAVY_STATE_FILE="$work/adir" MEANDERS_NOW_UTC="$NOW" \
  "$gate" 2>&1); RC=$?
check "H03 directory as state file fails closed" 1 'regular file'

ln -s "$work/no-such-target.json" "$work/dangling.json"
OUT=$(MEANDERS_HEAVY_STATE_FILE="$work/dangling.json" MEANDERS_NOW_UTC="$NOW" \
  "$gate" 2>&1); RC=$?
check "H04 dangling symlink fails closed" 1 'regular file'

# 3. Clean PASS state passes.
PASS_JSON='{"schema_version":1,"status":"PASS","run_id":"heavy-01",'
PASS_JSON+='"updated_at":"2026-12-04T05:00:00Z","open_faults":0,'
PASS_JSON+='"unreviewed_findings":0,"fault_ids":[],"owner_override":null}'
write_sf "$PASS_JSON"
run_gate MEANDERS_HEAVY_REQUIRE_STATE=1
check "H05 clean PASS with 0 faults and 0 findings passes" 0

# 4. FAIL status, open_faults > 0, unreviewed_findings > 0 all block.
FAIL_JSON='{"schema_version":1,"status":"FAIL","run_id":"heavy-02",'
FAIL_JSON+='"updated_at":"2026-12-04T05:00:00Z","open_faults":0,'
FAIL_JSON+='"unreviewed_findings":0,"fault_ids":[],"owner_override":null}'
write_sf "$FAIL_JSON"
run_gate
check "H06 FAIL status blocks" 1 'blocked by run heavy-02.*status=FAIL'

OF_JSON='{"schema_version":1,"status":"PASS","run_id":"heavy-03",'
OF_JSON+='"updated_at":"2026-12-04T05:00:00Z","open_faults":1,'
OF_JSON+='"unreviewed_findings":0,"fault_ids":["F-1"],"owner_override":null}'
write_sf "$OF_JSON"
run_gate
check "H07 PASS with open_faults > 0 blocks" 1 'open_faults=1'

UF_JSON='{"schema_version":1,"status":"PASS","run_id":"heavy-04",'
UF_JSON+='"updated_at":"2026-12-04T05:00:00Z","open_faults":0,'
UF_JSON+='"unreviewed_findings":2,"fault_ids":["SEO-1","SEO-2"],'
UF_JSON+='"owner_override":null}'
write_sf "$UF_JSON"
run_gate
check "H08 PASS with unreviewed_findings > 0 blocks" 1 'unreviewed_findings=2'

# 5. Inconsistent fault_ids and schema / type errors fail closed.
BAD_FIDS='{"schema_version":1,"status":"PASS","run_id":"heavy-05",'
BAD_FIDS+='"updated_at":"2026-12-04T05:00:00Z","open_faults":0,'
BAD_FIDS+='"unreviewed_findings":0,"fault_ids":["F-9"],"owner_override":null}'
write_sf "$BAD_FIDS"
run_gate
check "H09 non-empty fault_ids with zero counts fails closed" 1 'invalid'

write_sf '{not json'
run_gate
check "H10 malformed JSON fails closed" 1 'malformed'

write_sf "${PASS_JSON/\"schema_version\":1/\"schema_version\":2}"
run_gate
check "H11 wrong schema_version fails closed" 1 'invalid'

write_sf "${PASS_JSON/\"PASS\"/\"OK\"}"
run_gate
check "H12 invalid status value fails closed" 1 'invalid'

write_sf "${PASS_JSON/\"open_faults\":0/\"open_faults\":-1}"
run_gate
check "H13 negative open_faults fails closed" 1 'invalid'

write_sf "${PASS_JSON/\"open_faults\":0/\"open_faults\":1.5}"
run_gate
check "H14 float open_faults fails closed" 1 'invalid'

write_sf "${PASS_JSON/\"unreviewed_findings\":0/\"unreviewed_findings\":\"0\"}"
run_gate
check "H15 string unreviewed_findings fails closed" 1 'invalid'

write_sf "${PASS_JSON/2026-12-04T05:00:00Z/2026-02-31T00:00:00Z}"
run_gate
check "H16 impossible calendar updated_at fails closed" 1 'invalid updated_at'

write_sf "${PASS_JSON/\"heavy-01\"/\"   \"}"
run_gate
check "H17 whitespace run_id fails closed" 1 'invalid'

# 6. Owner override: unexpired passes; exact-now, expired, malformed fail.
OVR_OK='{"schema_version":1,"status":"FAIL","run_id":"heavy-06",'
OVR_OK+='"updated_at":"2026-12-04T05:00:00Z","open_faults":1,'
OVR_OK+='"unreviewed_findings":1,"fault_ids":["F-1"],'
OVR_OK+='"owner_override":{"owner":"owner","reason":"hotfix window",'
OVR_OK+='"expires_at":"2026-12-04T12:00:01Z"}}'
write_sf "$OVR_OK"
run_gate
check "H18 unexpired owner_override (+1s) unblocks" 0

write_sf "${OVR_OK/12:00:01Z/12:00:00Z}"
run_gate
check "H19 boundary expires_at == now is expired (blocks)" 1 'expired'

write_sf "${OVR_OK/12:00:01Z/11:59:59Z}"
run_gate
check "H20 past owner_override blocks" 1 'expired'

write_sf "${OVR_OK/\"owner\":\"owner\"/\"owner\":\"   \"}"
run_gate
check "H21 blank owner in owner_override fails closed" 1 'invalid'

write_sf "${OVR_OK/\"hotfix window\"/\"\"}"
run_gate
check "H22 empty reason in owner_override fails closed" 1 'invalid'

write_sf "${OVR_OK/2026-12-04T12:00:01Z/next week}"
run_gate
check "H23 fuzzy expires_at fails closed" 1 'invalid'

write_sf "${OVR_OK/2026-12-04T12:00:01Z/2026-02-30T12:00:00Z}"
run_gate
check "H24 impossible date expires_at fails closed" 1 'invalid'

OVR_EXTRA='{"schema_version":1,"status":"FAIL","run_id":"heavy-06",'
OVR_EXTRA+='"updated_at":"2026-12-04T05:00:00Z","open_faults":1,'
OVR_EXTRA+='"unreviewed_findings":0,"fault_ids":["F-1"],'
OVR_EXTRA+='"owner_override":{"owner":"owner","reason":"ok",'
OVR_EXTRA+='"scope":"global","expires_at":"2026-12-04T13:00:00Z"}}'
write_sf "$OVR_EXTRA"
run_gate
check "H25 unexpected extra key in owner_override fails closed" 1 'invalid'

# 7. Invalid MEANDERS_NOW_UTC fails closed even on PASS; missing jq fails.
write_sf "$PASS_JSON"
OUT=$(MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="tomorrow" \
  "$gate" 2>&1); RC=$?
check "H26 fuzzy MEANDERS_NOW_UTC fails closed" 1 'invalid MEANDERS_NOW_UTC'

OUT=$(MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="" \
  "$gate" 2>&1); RC=$?
check "H27 empty MEANDERS_NOW_UTC fails closed" 1 'empty MEANDERS_NOW_UTC'

minbin="$work/minbin"
mkdir -p "$minbin"
ln -s "$(command -v date)" "$minbin/date"
OUT=$(PATH="$minbin" MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="$NOW" \
  "$(command -v bash)" "$gate" 2>&1); RC=$?
check "H28 missing jq fails closed" 1 'jq is required'

# 8. Lefthook wiring check.
OUT=$(grep -c 'tools/hooks/check-heavy-gate.sh' "$root/lefthook.yml" 2>&1)
RC=0
[ "$OUT" = "3" ] || RC=1
check "H29 lefthook.yml wires heavy-gate in all 3 hook stages" 0

# 9. End-to-end integration with check-staged, check-commit-msg, check-push.
FX="$work/repo"; RDIR="$work/rcpt"; REM="$work/rem.git"
mkdir -p "$FX/tools" "$FX/.claude" "$FX/docs/spec" \
  "$FX/docs/traceability" "$RDIR"
cp -R "$root/tools/hooks" "$FX/tools/hooks"
cp -R "$root/.claude/skills" "$FX/.claude/skills"
printf 'ci@pipeline.test\n' >> "$FX/tools/hooks/PIPELINE_AUTHORS"
printf '# P1\n\nStatus: Approved\n\n## Rules\n\nOk.\n\n' \
  > "$FX/docs/spec/01-x.md"
printf '## Open questions\n\nOpen questions: none.\n' \
  >> "$FX/docs/spec/01-x.md"
{
  printf '# Trace\n\nStatus: Approved\n\n'
  printf '| ID | Requirement | Section | Test cases | Edge cases | Code |\n'
  printf '|---|---|---|---|---|---|\n'
  printf '| REQ-01-001 | Rule one. | Rules | T1. | E1. | none yet |\n'
} > "$FX/docs/traceability/01-x.md"
g() { git -C "$FX" "$@"; }
g init -q -b main
g config user.name "Fixture User"
g config user.email "ci@pipeline.test"
printf 'base\n' > "$FX/notes.md"
g add notes.md tools .claude docs
g commit -q --no-verify -m "docs: init"
g rev-parse HEAD > "$FX/tools/hooks/readiness/BASELINE"
g add tools/hooks/readiness/BASELINE
g commit -q --no-verify --amend --no-edit
git init -q --bare -b main "$REM"
g remote add origin "$REM"
g push -q origin main
base_sha=$(g rev-parse HEAD)

printf 'change\n' >> "$FX/notes.md"
g add notes.md

# 9a. Red heavy state blocks check-staged.sh.
write_sf "$FAIL_JSON"
OUT=$(cd "$FX" && MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="$NOW" \
  tools/hooks/check-staged.sh 2>&1); RC=$?
check "H30 check-staged.sh blocks when heavy gate is red" 1 'heavy-gate:'

# 9b. Red heavy state blocks check-commit-msg.sh even for pipeline Revert!
REV="Reviews: code,performance,architecture,security,tdd"
REV="${REV},observability,qa,docs,maintainability,jit-tests,adversarial"
DOM="Domain-Reviews: privacy-redaction,aegis-lessons"
msgf="$work/revert.msg"
printf 'Revert "docs: init"\n\nThis reverts commit %s.\n' "$base_sha" > "$msgf"
OUT=$(cd "$FX" && MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="$NOW" \
  tools/hooks/check-commit-msg.sh "$msgf" 2>&1); RC=$?
check "H31 check-commit-msg.sh blocks pipeline Revert when red" 1 'heavy-gate:'

# 9c. Green heavy state allows check-staged, check-commit-msg, and check-push.
write_sf "$PASS_JSON"
OUT=$(cd "$FX" && MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="$NOW" \
  tools/hooks/check-staged.sh 2>&1); RC=$?
check "H32 check-staged.sh passes when heavy gate is green" 0

(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/review-receipt.sh init --author-session "a1" >/dev/null
  n=0
  for s in $(tools/hooks/review-receipt.sh required); do
    n=$((n + 1)); ss="r$n"; [ "$s" = adversarial ] && ss="r-adv"
    MEANDERS_RECEIPT_DIR="$RDIR" tools/hooks/review-receipt.sh record \
      --skill "$s" --verdict PASS --session "$ss"
  done)
cmsg="$work/commit.msg"
printf 'docs: update notes\n\n%s\n%s\n' "$REV" "$DOM" > "$cmsg"
OUT=$(cd "$FX" && MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="$NOW" \
  MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/check-commit-msg.sh "$cmsg" 2>&1); RC=$?
check "H33 check-commit-msg.sh passes when heavy gate is green" 0

g commit -q --no-verify -F "$cmsg"
new_sha=$(g rev-parse HEAD)

# 9d. Red heavy state blocks check-push.sh on otherwise-valid commit.
write_sf "$UF_JSON"
OUT=$(printf 'refs/heads/main %s refs/heads/main %s\n' \
  "$new_sha" "$base_sha" \
  | (cd "$FX" && MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="$NOW" \
    tools/hooks/check-push.sh 2>&1)); RC=$?
check "H34 check-push.sh blocks when unreviewed_findings > 0" 1 'heavy-gate:'

# 9e. Valid override unblocks check-push.sh.
write_sf "$OVR_OK"
OUT=$(printf 'refs/heads/main %s refs/heads/main %s\n' \
  "$new_sha" "$base_sha" \
  | (cd "$FX" && MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_NOW_UTC="$NOW" \
    tools/hooks/check-push.sh 2>&1)); RC=$?
check "H35 check-push.sh passes with unexpired owner_override" 0

# 10. Hardening: EACCES, ENOTDIR, control chars, missing key, bad req flag.
mkdir -p "$work/locked"
printf '%s\n' "$FAIL_JSON" > "$work/locked/status.json"
chmod 000 "$work/locked"
OUT=$(MEANDERS_HEAVY_STATE_FILE="$work/locked/status.json" \
  MEANDERS_NOW_UTC="$NOW" "$gate" 2>&1); RC=$?
chmod 700 "$work/locked"
check "H36 EACCES parent dir fails closed" 1 'inaccessible'

printf 'not-a-dir\n' > "$work/afile"
OUT=$(MEANDERS_HEAVY_STATE_FILE="$work/afile/status.json" \
  MEANDERS_NOW_UTC="$NOW" "$gate" 2>&1); RC=$?
check "H37 ENOTDIR parent file fails closed" 1 'inaccessible|non-directory'

write_sf "${OVR_OK/\"owner\":\"owner\"/\"owner\":\"\\u0000\"}"
run_gate
check "H38 NUL byte in owner_override fails closed" 1 'invalid'

write_sf "${PASS_JSON/\"heavy-01\"/\"\\u000b\"}"
run_gate
check "H39 vertical tab in run_id fails closed" 1 'invalid'

NO_OVR='{"schema_version":1,"status":"PASS","run_id":"heavy-07",'
NO_OVR+='"updated_at":"2026-12-04T05:00:00Z","open_faults":0,'
NO_OVR+='"unreviewed_findings":0,"fault_ids":[]}'
write_sf "$NO_OVR"
run_gate
check "H40 missing owner_override key fails closed" 1 'invalid'

write_sf "$PASS_JSON"
run_gate MEANDERS_HEAVY_REQUIRE_STATE=true
check "H41 invalid MEANDERS_HEAVY_REQUIRE_STATE fails closed" 1 'must be 0'

OF_EMPTY='{"schema_version":1,"status":"PASS","run_id":"heavy-08",'
OF_EMPTY+='"updated_at":"2026-12-04T05:00:00Z","open_faults":1,'
OF_EMPTY+='"unreviewed_findings":0,"fault_ids":[],"owner_override":null}'
write_sf "$OF_EMPTY"
run_gate
check "H42 PASS with open_faults=1 and empty fault_ids blocks" 1 'open_faults=1'

UF_EMPTY='{"schema_version":1,"status":"PASS","run_id":"heavy-09",'
UF_EMPTY+='"updated_at":"2026-12-04T05:00:00Z","open_faults":0,'
UF_EMPTY+='"unreviewed_findings":1,"fault_ids":[],"owner_override":null}'
write_sf "$UF_EMPTY"
run_gate
check "H43 PASS with unreviewed_findings=1 and empty fault_ids blocks" 1 \
  'unreviewed_findings=1'

printf 'test-heavy-gate: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
