#!/usr/bin/env bash
# Hermetic unit + edge tests for tools/weekend/run-stage.sh (B1-14).
# REQ: REQ-29-006
# REQ: REQ-23-078
# REQ: REQ-23-079
# REQ: REQ-23-080
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
RUN=$(cd "${HERE}/.." && pwd -P)/run-stage.sh
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-run-stage.XXXXXX")
trap 'chmod -R u+rwx "$WORK" 2>/dev/null || true; rm -rf "$WORK"' EXIT
PASS=0; FAIL=0; RUN_RC=0

ok() { PASS=$((PASS + 1)); printf 'test-run-stage: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-run-stage: FAIL %s\n' "$1" >&2; }
assert_eq() {
  if [ "$2" = "$3" ]; then ok "$1"
  else bad "$1 (got '$2', want '$3')"; fi
}
assert_rc() {
  local name=$1 want=$2 rc=0; shift 2
  "$@" >/dev/null 2>&1 || rc=$?
  assert_eq "$name" "$rc" "$want"
}
run_cap() {
  local out=$1; shift; RUN_RC=0
  "$@" >"$out" 2>&1 || RUN_RC=$?
}

t_usage_and_bad_stage() {
  assert_rc "no args exits 2" 2 bash "$RUN"
  assert_rc "bad stage exits 2" 2 bash "$RUN" bogus \
    --checkpoint-dir "${WORK}/c1"
  assert_rc "empty stage exits 2" 2 bash "$RUN" "" \
    --checkpoint-dir "${WORK}/c1"
  assert_rc "two stages exits 2" 2 bash "$RUN" s1 s2 \
    --checkpoint-dir "${WORK}/c1"
  assert_rc "unknown flag exits 2" 2 bash "$RUN" s1 \
    --checkpoint-dir "${WORK}/c1" --nope
  assert_rc "bad --now exits 2" 2 bash "$RUN" s1 \
    --checkpoint-dir "${WORK}/c1" --now "yesterday"
  assert_rc "bad --window-end exits 2" 2 bash "$RUN" s1 \
    --checkpoint-dir "${WORK}/c1" --window-end "soon"
  assert_rc "bad --ceiling-gb exits 2" 2 bash "$RUN" s1 \
    --checkpoint-dir "${WORK}/c1" --ceiling-gb "lots"
  assert_rc "upper stage rejected" 2 bash "$RUN" S1 \
    --checkpoint-dir "${WORK}/c1"
}

t_success_report_and_checkpoint() {
  local d="${WORK}/c2" out="${WORK}/o2.log"
  run_cap "$out" bash "$RUN" s1 --checkpoint-dir "$d" \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "success exits 0" "$RUN_RC" "0"
  if grep -qxF "s1" "${d}/checkpoint"; then ok "checkpoint has s1"
  else bad "checkpoint missing s1"; fi
  local rj="${d}/reports.jsonl"
  if grep -q '"stage":"s1"' "$rj" \
    && grep -q '"status":"ok"' "$rj" \
    && grep -q '"started_at":"2026-12-06T10:00:00Z"' "$rj" \
    && grep -q '"finished_at":"2026-12-06T10:00:00Z"' "$rj"; then
    ok "JSONL report fields present"
  else bad "JSONL report fields wrong: $(cat "$rj")"; fi
}

t_resume_skips_finished() {
  local d="${WORK}/c3" out="${WORK}/o3.log" n1 n2
  run_cap "$out" bash "$RUN" s1 --checkpoint-dir "$d" \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "first s1 run exits 0" "$RUN_RC" "0"
  n1=$(wc -l < "${d}/reports.jsonl")
  run_cap "$out" bash "$RUN" s1 --checkpoint-dir "$d" \
    --now "2026-12-06T11:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "resume rerun exits 0" "$RUN_RC" "0"
  n2=$(wc -l < "${d}/reports.jsonl")
  assert_eq "resume adds no report line" "$n2" "$n1"
  if grep -qi "skip" "$out"; then ok "resume prints skip note"
  else bad "resume printed no skip note"; fi
  run_cap "$out" bash "$RUN" s2 --checkpoint-dir "$d" \
    --now "2026-12-06T12:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "next stage still runs" "$RUN_RC" "0"
}

t_earlier_stage_runs_despite_later_checkpoint() {
  local d="${WORK}/c3c" out="${WORK}/o3c.log"
  mkdir -p "$d"
  printf 's4\n' > "${d}/checkpoint"
  run_cap "$out" bash "$RUN" s2 --checkpoint-dir "$d" \
    --now "2026-12-06T13:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "earlier stage runs despite later checkpoint" \
    "$RUN_RC" "0"
  if grep -q '"stage":"s2"' "${d}/reports.jsonl" \
    && grep -q '"status":"ok"' "${d}/reports.jsonl"; then
    ok "earlier stage wrote ok report"
  else bad "earlier stage wrote no report"; fi
  if grep -qxF "s2" "${d}/checkpoint" \
    && grep -qxF "s4" "${d}/checkpoint"; then
    ok "checkpoint keeps both stages"
  else bad "checkpoint lost a stage"; fi
}

t_corrupt_checkpoint_warns_and_runs() {
  local d="${WORK}/c3d" out="${WORK}/o3d.log"
  mkdir -p "$d"
  printf 's1\n###TORN-BINARY-\x01###\n   \n' > "${d}/checkpoint"
  run_cap "$out" bash "$RUN" s2 --checkpoint-dir "$d" \
    --now "2026-12-06T13:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "corrupt checkpoint still runs stage" "$RUN_RC" "0"
  if grep -qi "unreadable.*checkpoint\|checkpoint.*unreadable" \
    "$out"; then
    ok "corrupt checkpoint warned"
  else bad "corrupt checkpoint gave no warning"; fi
}

t_yield_after_checkpoint() {
  local d="${WORK}/c4" yf="${WORK}/yield.flag"
  : > "$yf"
  run_cap "${WORK}/o4.log" env MEANDERS_YIELD_FILE="$yf" bash "$RUN" s2 \
    --checkpoint-dir "$d" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_eq "yield file exits 75" "$RUN_RC" "75"
  if [ -f "${d}/checkpoint" ] && grep -qxF "s2" "${d}/checkpoint"; then
    ok "yield wrote checkpoint first"
  else bad "yield missing checkpoint"; fi
  if grep -q '"status":"yielded"' "${d}/reports.jsonl"; then
    ok "yield report marked yielded"
  else bad "yield report wrong"; fi
}

t_teardown_after_checkpoint() {
  local d="${WORK}/c5" tf="${WORK}/teardown.flag"
  : > "$tf"
  run_cap "${WORK}/o5.log" env MEANDERS_TEARDOWN_FILE="$tf" \
    bash "$RUN" s3a --checkpoint-dir "$d" \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "teardown file exits 75" "$RUN_RC" "75"
  if [ -f "${d}/checkpoint" ] && grep -qxF "s3a" "${d}/checkpoint"; then
    ok "teardown wrote checkpoint first"
  else bad "teardown missing checkpoint"; fi
}

t_missing_dir_created() {
  local d="${WORK}/c6/deep/nested"
  [ ! -e "$d" ] || rm -rf "$d"
  run_cap "${WORK}/o6.log" bash "$RUN" s1 --checkpoint-dir "$d" \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "missing dir run exits 0" "$RUN_RC" "0"
  if [ -d "$d" ] && [ -f "${d}/checkpoint" ]; then
    ok "missing checkpoint dir created"
  else bad "checkpoint dir not created"; fi
}

t_tmpdir_and_ckpt_rejected() {
  local os_tmp="/tmp" os_var="/var/tmp"
  assert_rc "OS-drive TMPDIR rejected" 2 env TMPDIR="$os_tmp" \
    bash "$RUN" s1 \
    --checkpoint-dir "${WORK}/c7" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_rc "OS TMPDIR rejected" 2 env TMPDIR="$os_var" \
    bash "$RUN" s1 \
    --checkpoint-dir "${WORK}/c7" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_rc "checkpoint outside srv/data rejected" 2 bash "$RUN" s1 \
    --checkpoint-dir "/tmp/evil" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_rc "dotdot checkpoint rejected" 2 bash "$RUN" s1 \
    --checkpoint-dir "/srv/data/../tmp/x" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_rc "srv-data TMPDIR allowed" 0 env TMPDIR="$WORK" bash "$RUN" s1 \
    --checkpoint-dir "${WORK}/c7b" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_rc "dotdot TMPDIR rejected" 2 env TMPDIR="/srv/data/../tmp" \
    bash "$RUN" s1 --checkpoint-dir "${WORK}/c7c" \
    --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_rc "yield flag outside srv/data rejected" 2 \
    env MEANDERS_YIELD_FILE="/tmp/yield.flag" bash "$RUN" s1 \
    --checkpoint-dir "${WORK}/c7d" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_rc "teardown flag outside srv/data rejected" 2 \
    env MEANDERS_TEARDOWN_FILE="/tmp/teardown.flag" bash "$RUN" s1 \
    --checkpoint-dir "${WORK}/c7e" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
}

t_overdue_warning() {
  local d="${WORK}/c8" out="${WORK}/o8.log"
  run_cap "$out" bash "$RUN" s6 --checkpoint-dir "$d" \
    --now "2026-12-08T00:30:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "overdue still runs (exit 0)" "$RUN_RC" "0"
  if grep -q "OVERDUE" "$out"; then ok "overdue warning emitted"
  else bad "no overdue warning: $(cat "$out")"; fi
  out="${WORK}/o8b.log"
  run_cap "$out" bash "$RUN" s5 --checkpoint-dir "${d}-b" \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  if grep -q "OVERDUE" "$out"; then bad "false overdue before window end"
  else ok "no overdue before window end"; fi
  out="${WORK}/o8c.log"
  run_cap "$out" env -u MEANDERS_WEEKEND_WINDOW_END bash "$RUN" s5 \
    --checkpoint-dir "${d}-c" --now "2026-12-06T10:00:00Z"
  if grep -qi "no window end" "$out"; then
    ok "missing window warns without failing"
  else bad "missing window gave no warning"; fi
}

t_ceiling_best_effort() {
  local d="${WORK}/c9" mem="${WORK}/mem.current"
  printf '100\n' > "$mem"
  run_cap "${WORK}/o9a.log" env MEANDERS_CGROUP_MEM_FILE="$mem" \
    bash "$RUN" s1 --checkpoint-dir "${d}-ok" --ceiling-gb 8 \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "usage under ceiling exits 0" "$RUN_RC" "0"
  printf '99999999999\n' > "$mem"
  run_cap "${WORK}/o9b.log" env MEANDERS_CGROUP_MEM_FILE="$mem" \
    bash "$RUN" s4 --checkpoint-dir "$d" --ceiling-gb 1 \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "usage over ceiling exits 1" "$RUN_RC" "1"
  if grep -q '"stage":"s4"' "${d}/reports.jsonl" \
    && grep -q '"status":"failed"' "${d}/reports.jsonl"; then
    ok "ceiling failure wrote failed report"
  else bad "ceiling failure wrote no report"; fi
  run_cap "${WORK}/o9c.log" \
    env MEANDERS_CGROUP_MEM_FILE="${WORK}/no-such-file" bash "$RUN" s1 \
    --checkpoint-dir "${d}-miss" --ceiling-gb 8 \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "missing cgroup file warns and proceeds" "$RUN_RC" "0"
}

t_failure_and_resume_from() {
  local d="${WORK}/c10"
  run_cap "${WORK}/o10.log" env MEANDERS_FAIL_STAGE=s3b bash "$RUN" s3b \
    --checkpoint-dir "$d" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_eq "forced stage failure exits 1" "$RUN_RC" "1"
  if grep -q '"status":"failed"' "${d}/reports.jsonl"; then
    ok "failure wrote failed report"
  else bad "failure wrote no report"; fi
  local rf="${WORK}/custom.ckpt" d2="${WORK}/c10b"
  printf 's2\n' > "$rf"
  run_cap "${WORK}/o10b.log" bash "$RUN" s2 --checkpoint-dir "$d2" \
    --resume-from "$rf" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_eq "resume-from skips finished stage" "$RUN_RC" "0"
  assert_rc "resume outside srv/data rejected" 2 bash "$RUN" s1 \
    --checkpoint-dir "$d2" --resume-from "/tmp/r.ckpt" \
    --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
}

t_on_demand_accepted() {
  assert_rc "on-demand s2 accepted" 0 bash "$RUN" s2 --on-demand \
    --checkpoint-dir "${WORK}/c11" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
  assert_rc "on-demand s5 accepted" 0 bash "$RUN" s5 --on-demand \
    --checkpoint-dir "${WORK}/c11b" --now "2026-12-06T10:00:00Z" \
    --window-end "2026-12-07T23:59:00Z"
}

t_weekday_gate() {
  assert_rc "weekday non-heavy on-demand refused" 1 bash "$RUN" s5 \
    --on-demand --checkpoint-dir "${WORK}/c12" \
    --now "2026-12-07T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_rc "weekday heavy on-demand allowed" 0 bash "$RUN" s2 \
    --on-demand --checkpoint-dir "${WORK}/c12b" \
    --now "2026-12-07T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_rc "weekday s3b on-demand allowed" 0 bash "$RUN" s3b \
    --on-demand --checkpoint-dir "${WORK}/c12c" \
    --now "2026-12-07T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
}

t_lock_contention_fails_closed() {
  local d="${WORK}/c13"
  mkdir -p "$d"
  unset CI GITHUB_ACTIONS CODEBUILD_BUILD_ID
  unset MEANDERS_CI MEANDERS_DELL_HEAVY_LOCK_HELD
  flock "${d}/.lock" sleep 30 &
  local holder=$!
  sleep 1
  run_cap "${WORK}/o13.log" bash "$RUN" s1 --checkpoint-dir "$d" \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  kill "$holder" 2>/dev/null || true
  wait "$holder" 2>/dev/null || true
  assert_eq "locked checkpoint dir exits 1" "$RUN_RC" "1"
  if grep -q "locked by another run" "${WORK}/o13.log"; then
    ok "lock contention message present"
  else bad "lock contention message missing"; fi
}

t_report_fields() {
  local d="${WORK}/c14" out="${WORK}/o14.log"
  run_cap "$out" bash "$RUN" s1 --checkpoint-dir "$d" \
    --now "2026-12-08T00:30:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "overdue run still exits 0" "$RUN_RC" "0"
  if grep -q '"overdue":true' "${d}/reports.jsonl"; then
    ok "overdue recorded in report"
  else bad "overdue missing from report"; fi
  if grep -q '"cause":"run"' "${d}/reports.jsonl"; then
    ok "run cause recorded"
  else bad "cause missing from report"; fi
  run_cap "$out" bash "$RUN" s2 --checkpoint-dir "${d}-b" \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  if grep -q '"overdue":false' "${d}-b/reports.jsonl"; then
    ok "non-overdue recorded in report"
  else bad "overdue:false missing from report"; fi
  if grep -q '"cause":"run"' "${d}-b/reports.jsonl"; then
    ok "run cause recorded for plain run"
  else bad "run cause missing from report"; fi
}

t_usage_documents_exit_codes() {
  local out="${WORK}/o15.log"
  bash "$RUN" --help >"$out" 2>&1
  assert_eq "help exits 0" "$?" "0"
  if grep -q "75" "$out" && grep -q "Exit codes" "$out"; then
    ok "usage documents exit codes"
  else bad "usage missing exit codes"; fi
}

t_teardown_cause_recorded() {
  local d="${WORK}/c16" tf="${WORK}/teardown2.flag"
  : > "$tf"
  run_cap "${WORK}/o16.log" env MEANDERS_TEARDOWN_FILE="$tf" \
    bash "$RUN" s4 --checkpoint-dir "$d" \
    --now "2026-12-06T10:00:00Z" --window-end "2026-12-07T23:59:00Z"
  assert_eq "teardown exits 75" "$RUN_RC" "75"
  if grep -q '"status":"yielded"' "${d}/reports.jsonl" \
    && grep -q '"cause":"teardown"' "${d}/reports.jsonl"; then
    ok "teardown cause distinguished from yield"
  else bad "teardown cause missing"; fi
}

t_usage_and_bad_stage
t_success_report_and_checkpoint
t_resume_skips_finished
t_earlier_stage_runs_despite_later_checkpoint
t_corrupt_checkpoint_warns_and_runs
t_yield_after_checkpoint
t_teardown_after_checkpoint
t_missing_dir_created
t_tmpdir_and_ckpt_rejected
t_overdue_warning
t_ceiling_best_effort
t_failure_and_resume_from
t_on_demand_accepted
t_weekday_gate
t_lock_contention_fails_closed
t_report_fields
t_usage_documents_exit_codes
t_teardown_cause_recorded
printf 'test-run-stage: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
