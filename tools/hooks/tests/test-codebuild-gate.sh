#!/usr/bin/env bash
# Tests for tools/ci/run-codebuild-gate.sh (ADR-0107).
# REQ: REQ-04-078
# REQ: REQ-04-079
# REQ: REQ-04-080
# REQ: REQ-04-081
# REQ: REQ-15-123
# REQ: REQ-15-124
# REQ: REQ-20-029
# REQ: REQ-23-095
# REQ: REQ-23-096
# REQ: REQ-23-097
# REQ: REQ-23-099
# REQ: REQ-29-021
# REQ: REQ-29-022
# REQ: REQ-29-024
# REQ: REQ-29-025
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd); mkdir -p "$TMPDIR" || exit 2
work=$(mktemp -d "$TMPDIR/cb-gate-test.XXXXXX") || exit 2
trap 'cd /; rm -rf "$work"' EXIT; te_set_fixture_env "$work" || exit 2
export TMPDIR="$work" MEANDERS_DATA_ROOT="$work/default-data"
fx="$work/fx-repo"
git init -q --object-format=sha256 -b main "$fx" || exit 2
printf 'v1\n' > "$fx/f"
git -C "$fx" add f && git -C "$fx" -c user.name=t -c user.email=t@e \
  commit -qm "c1" || exit 2
FX_PREV=$(git -C "$fx" rev-parse --verify HEAD) || exit 2
printf 'v2\n' > "$fx/f"
git -C "$fx" add f && git -C "$fx" -c user.name=t -c user.email=t@e \
  commit -qm "c2" || exit 2
FX_HEAD=$(git -C "$fx" rev-parse --verify HEAD) || exit 2
[[ "$FX_PREV" =~ ^[0-9a-f]{64}$ ]] && [[ "$FX_HEAD" =~ ^[0-9a-f]{64}$ ]] \
  && [ "$FX_PREV" != "$FX_HEAD" ] || exit 2
cd "$fx" || exit 2
runner="$root/tools/ci/run-codebuild-gate.sh"
hgate="$root/tools/hooks/check-heavy-gate.sh"
NOW="2026-12-06T12:00:00Z"; pass=0; fail=0

check() {
  local name=$1 want=$2 pat=${3:-}
  if [ "$RC" -ne "$want" ]; then
    fail=$((fail + 1)); printf 'FAIL: %s (rc %s, want %s)\n' "$name" "$RC" \
      "$want"; printf '%s\n' "$OUT" | head -8 | sed 's/^/    /'; return
  fi
  if [ -n "$pat" ] && ! printf '%s\n' "$OUT" | grep -Eq -e "$pat"; then
    fail=$((fail + 1)); printf 'FAIL: %s (missing /%s/)\n' "$name" "$pat"
    printf '%s\n' "$OUT" | head -8 | sed 's/^/    /'; return
  fi
  pass=$((pass + 1))
}
assert_grep() {
  if grep -Eq -e "$3" "$2" 2>/dev/null; then pass=$((pass + 1))
  else fail=$((fail + 1)); printf 'FAIL: %s (%s missing /%s/)\n' "$1" "$2" "$3"
  fi
}
assert_absent() {
  if grep -Eq -e "$3" "$2" 2>/dev/null; then
    fail=$((fail + 1)); printf 'FAIL: %s (%s leaked /%s/)\n' "$1" "$2" "$3"
  else pass=$((pass + 1)); fi
}
assert_eq() {
  [ "$2" = "$3" ] && pass=$((pass + 1)) || { fail=$((fail + 1))
    printf 'FAIL: %s (got %s, want %s)\n' "$1" "$2" "$3"; }
}
assert_no_file() {
  [ ! -e "$2" ] && pass=$((pass + 1)) || { fail=$((fail + 1))
    printf 'FAIL: %s (%s exists)\n' "$1" "$2"; }
}

write_aws_mock_head() {
  cat > "$1/aws" <<'EOF'
#!/usr/bin/env bash
printf 'aws %s\n' "$*" >> "$MOCK_AWSLOG"
svc=${1:-}; sub=${2:-}; shift 2 || true
if [ "$svc" = "s3" ] && [ "$sub" = "cp" ]; then
  dst=""; for a in "$@"; do [[ "$a" == /* ]] && dst=$a; done
  if [ -n "$dst" ]; then
    pfx="${MOCK_ART_NEST:+${MOCK_ART_NEST}/}"
    mkdir -p "${dst%/}/${pfx}logs"
    printf '<testsuite tests="1"/>\n' > "${dst%/}/${pfx}junit.xml"
    if [ "${MOCK_STALL_FILE:-0}" = "1" ]; then
      printf 'STALL_TIMEOUT after 305s\n' > "${dst%/}/${pfx}stall-killed"
      printf 'STALL_TIMEOUT ps dump\n' > "${dst%/}/${pfx}logs/stall-dump.txt"
    fi
    if [ -n "${MOCK_SUMMARY_EC:-}" ]; then
      printf '{"status":"FAIL","error_code":"%s"}\n' "$MOCK_SUMMARY_EC" \
        > "${dst%/}/${pfx}build-summary.json"
    fi
  fi; exit 0
fi
[ "$svc" = "codebuild" ] || exit 0
case "$sub" in
  list-builds-for-project)
    [ "${MOCK_HAS_SUPERSEDED:-0}" = "1" ] \
      && printf '{"ids":["old-main-1","old-feat-2"]}\n' \
      || printf '{"ids":[]}\n' ;;
  list-build-batches-for-project)
    [ "${MOCK_HAS_SUPERSEDED:-0}" = "1" ] \
      && printf '{"ids":["old-batch-1"]}\n' || printf '{"ids":[]}\n' ;;
EOF
}

write_aws_mock_tail() {
  cat >> "$1/aws" <<'EOF'
  batch-get-builds)
    if [[ "$*" == *"old-main-1"* ]]; then
      printf '{"builds":[{"id":"old-main-1","buildStatus":"IN_PROGRESS",'
      printf '"environment":{"environmentVariables":[{"name":'
      printf '"MEANDERS_HEAD_REF","value":"refs/heads/main"}]}},{"id":'
      printf '"old-feat-2","buildStatus":"IN_PROGRESS","environment":'
      printf '{"environmentVariables":[{"name":"MEANDERS_HEAD_REF",'
      printf '"value":"refs/heads/feat-x"}]}}]}\n'
      exit 0
    fi
    pf="$MOCK_STATE_DIR/polls"; c=0; [ -f "$pf" ] && c=$(cat "$pf")
    c=$((c + 1)); printf '%s\n' "$c" > "$pf"
    st="${MOCK_FINAL_STATUS:-SUCCEEDED}"
    [ "$c" -le "${MOCK_INPROG_POLLS:-0}" ] && st="IN_PROGRESS"
    jq -n --arg id "${MOCK_BUILD_ID:-cb-build:1}" --arg st "$st" \
      --arg m "${MOCK_PHASE_MSG:-ok}" --argjson el "${MOCK_BUILD_ELAPSED:-95}" \
      '{builds:[{id:$id,buildStatus:$st,startTime:1000,endTime:(1000+$el),
        phases:[{contexts:[{message:""}]},{contexts:[{message:$m}]}]}]}' ;;
  start-build)
    jq -n --arg id "${MOCK_BUILD_ID:-cb-build:1}" '{build:{id:$id}}' ;;
  start-build-batch)
    jq -n --arg id "${MOCK_BUILD_ID:-cb-batch:1}" '{buildBatch:{id:$id}}' ;;
  batch-get-build-batches)
    if [[ "$*" == *"old-batch-1"* ]]; then
      printf '{"buildBatches":[{"id":"old-batch-1","buildBatchStatus":'
      printf '"IN_PROGRESS","environment":{"environmentVariables":'
      printf '[{"name":"MEANDERS_HEAD_REF","value":"main"}]}}]}\n'; exit 0
    fi
    jq -n --arg id "${MOCK_BUILD_ID:-cb-batch:1}" \
      --arg st "${MOCK_FINAL_STATUS:-SUCCEEDED}" \
      --argjson el "${MOCK_BUILD_ELAPSED:-120}" '{buildBatches:[{id:$id,
        buildBatchStatus:$st,startTime:1000,endTime:(1000+$el),
        buildGroups:[{identifier:"g1"},{identifier:"g2"}]}]}' ;;
  stop-build|stop-build-batch) printf '{}\n' ;;
esac
EOF
  chmod +x "$1/aws"
}

write_gh_aux_mocks() {
  local m=$1
  cat > "$m/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh %s\n' "$(printf '%s' "$*" | tr '\n' ' ')" >> "$MOCK_GHLOG"
method="GET"; ep=""; body=""; title=""
while [ $# -gt 0 ]; do case "$1" in
  api|--paginate) shift ;; -X) method=$2; shift 2 ;;
  -f) case "$2" in title=*) title=${2#title=} ;; body=*) body=${2#body=} ;;
      esac; shift 2 ;;
  *) ep=$1; shift ;;
esac; done
issf="$MOCK_GH_DIR/issues.json"; [ -f "$issf" ] || printf '[]\n' > "$issf"
[ "$method" = "GET" ] && { cat "$issf"; exit 0; }
if [[ "$ep" == */comments ]]; then
  printf '%s\n' "$body" >> "$MOCK_GH_DIR/comments.log"; exit 0
fi
n=$(jq 'length + 1' "$issf")
jq --argjson n "$n" --arg t "$title" --arg b "$body" \
  '. + [{number:$n,title:$t,body:$b}]' "$issf" > "$issf.tmp"
mv -f "$issf.tmp" "$issf"
EOF
  printf '#!/usr/bin/env bash\ndata=""\nwhile [ $# -gt 0 ]; do\n' > "$m/curl"
  printf '  [ "$1" = "-d" ] && { data=$2; shift 2; } || shift\ndone\n' \
    >> "$m/curl"
  printf 'printf "%%s\\n" "$data" >> "$MOCK_ALOG"\n' >> "$m/curl"
  printf '#!/usr/bin/env bash\n' > "$m/gradlew"
  printf 'printf "gradlew %%s\\n" "$*" >> "$MOCK_GWLOG"\n' >> "$m/gradlew"
  chmod +x "$m/gh" "$m/curl" "$m/gradlew"
}

setup_env() {
  local d="$work/$1"
  mkdir -p "$d/mock" "$d/spool" "$d/state" "$d/logs" "$d/gh" "$d/art" "$d/locks"
  SPEND="$d/logs/aws-spend.json"; STATE="$d/state/status.json"
  SPOOL="$d/spool"; ART="$d/art"; DLOCK="$d/locks/dell.lock"
  AWSLOG="$d/mock/aws.log"; GHLOG="$d/mock/gh.log"; ALOG="$d/mock/aegis.log"
  GWLOG="$d/mock/gradlew.log"; BL="$d/blocklist.txt"; STDIR="$d/mock"
  printf 'canary-forum.invalid\n' > "$BL"
  write_aws_mock_head "$d/mock"; write_aws_mock_tail "$d/mock"
  write_gh_aux_mocks "$d/mock"; MOCK_DIR="$d/mock"; GH_DIR="$d/gh"
}

run_gate() {
  local -a held_env=(-u MEANDERS_DELL_HEAVY_LOCK_HELD)
  [ "${TEST_LOCK_HELD:-0}" = "1" ] && held_env=(MEANDERS_DELL_HEAVY_LOCK_HELD=1)
  OUT=$(env "${held_env[@]}" MEANDERS_SPEND_FILE="$SPEND" \
    MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" \
    MEANDERS_CI_ARTIFACTS_DIR="$ART" MEANDERS_DELL_HEAVY_LOCK="$DLOCK" \
    MEANDERS_NOW_UTC="$NOW" MEANDERS_PRIVACY_BLOCKLIST="$BL" \
    MEANDERS_AEGIS_URL="http://127.0.0.1:9" \
    MEANDERS_GRADLEW_BIN="$MOCK_DIR/gradlew" MOCK_AWSLOG="$AWSLOG" \
    MOCK_GHLOG="$GHLOG" MOCK_GH_DIR="$GH_DIR" MOCK_ALOG="$ALOG" \
    MOCK_GWLOG="$GWLOG" MOCK_STATE_DIR="$STDIR" \
    "$runner" --mock-dir "$MOCK_DIR" --poll-secs 0 "$@" 2>&1)
  RC=$?
}

# 1. Fail closed without project or invalid SHA; dry-run creates zero files.
setup_env t1; run_gate --shard S1
check "C01 missing project fails closed" 2 'MEANDERS_CODEBUILD_PROJECT'
run_gate --project cb-main --sha 0123456789abcdef0123456789abcdef01234567
check "C01b 40-char SHA-1 rejected fail closed" 2 'invalid --sha'
setup_env t1_dry; rm -rf "$work/t1_dry/logs" "$work/t1_dry/art"
run_gate --project cb-main --dry-run
check "C02a dry-run prints defaults (900s/1800s)" 0 \
  'DRY-RUN mode=codebuild compute=2xlarge project=cb-main region=eu-west-1'
check "C02c dry-run prints 900s/1800s SLA" 0 'warn=900s hard=1800s'
[ ! -e "$AWSLOG" ] && [ ! -e "$SPEND" ] && [ ! -e "$STATE" ] \
  && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL C02b dry wrote"; }
# 2. Accelerator #8 (Lambda docs routing) + Accelerator #7 (batch auto-split).
setup_env t2; run_gate --project meanders-ci --docs-only --dry-run
check "C03z docs project derived from -ci suffix" 0 'project=meanders-docs'
MOCK_BUILD_ELAPSED=30 run_gate --project cb-main --docs-project cb-docs \
  --docs-only --run-id r-docs
check "C03a docs-only Lambda build passes" 0
assert_grep "C03b targeted docs project + buildspec-docs override" "$AWSLOG" \
  '--project-name cb-docs --buildspec-override file://.*buildspec-docs\.yml'
assert_absent "C03b2 zero --source-version on NO_SOURCE" "$AWSLOG" \
  '--source-version'
p_sha="MEANDERS_COMMIT_SHA,value=${FX_HEAD},type=PLAINTEXT"
p_ref="MEANDERS_HEAD_REF,value=refs/heads/"
assert_grep "C03b3 passed FX_HEAD + HEAD_REF" "$AWSLOG" "${p_sha}.*${p_ref}"
assert_eq "C03c lambda billed 30s" \
  "$(jq -r '.billed_seconds_lambda' "$SPEND")" "30"
assert_eq "C03d 2XL mins still 0" \
  "$(jq -r '.billed_minutes_2xl' "$SPEND")" "0"
setup_env t2b
run_gate --project cb-main --modules "m1,m2,m3,m4" --run-id r-batch
check "C04a >3 modules auto-enables batch fanout" 0 'enabling --batch'
assert_grep "C04b called start-build-batch + buildspec override" "$AWSLOG" \
  'start-build-batch .*--buildspec-override file://.*buildspec\.yml'
assert_grep "C04b2 passed FX_PREV" "$AWSLOG" \
  "MEANDERS_PREV_SHA,value=${FX_PREV},type=PLAINTEXT"
assert_grep "C04c called batch-get-build-batches" "$AWSLOG" \
  'batch-get-build-batches'
assert_eq "C04d batch 2 groups * 120s = 4 billed mins" \
  "$(jq -r '.billed_minutes_2xl' "$SPEND")" "4"
setup_env t2c
MOCK_BUILD_ID="cb..escape" run_gate --project cb-main --run-id r-badid
check "C04e malicious build id rejected" 1 'invalid build id'
# 3. Accelerator #5 (auto-cancel) + poller + compact download + dual prune.
setup_env t3
mkdir -p "$ART/expired-9d"; touch -d '9 days ago' "$ART/expired-9d"
MOCK_HAS_SUPERSEDED=1 MOCK_INPROG_POLLS=1 MOCK_BUILD_ELAPSED=95 \
  run_gate --project cb-main --branch main --bucket test-bkt --run-id r-ok
check "C05a build with superseded cancel + poll succeeds" 0
assert_grep "C05b cancelled old main build" "$AWSLOG" \
  'stop-build --region eu-west-1 --id old-main-1'
assert_grep "C05b2 cancelled old main batch" "$AWSLOG" \
  'stop-build-batch --region eu-west-1 --id old-batch-1'
assert_absent "C05c kept feat-x branch build" "$AWSLOG" \
  'stop-build.*old-feat-2'
assert_grep "C05d compact s3 cp filters used" "$AWSLOG" \
  's3 cp --recursive s3://test-bkt/artifacts/cb-build:1/.*--exclude \*'
[ -f "$ART/cb-build_1/junit.xml" ] && [ -f "$ART/cb-build_1/build-meta.json" ] \
  && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL C05e missing art"; }
assert_no_file "C05f expired artifact not pruned" "$ART/expired-9d"
assert_eq "C05g 95s -> 2 billed 2XL mins" \
  "$(jq -r '.billed_minutes_2xl' "$SPEND")" "2"
OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_HEAVY_REQUIRE_STATE=1 \
  MEANDERS_NOW_UTC="$NOW" "$hgate" 2>&1); RC=$?
check "C05h green build passes check-heavy-gate" 0
# 4. SIGTERM trap stops active build cleanly.
setup_env t4
(env MEANDERS_SPEND_FILE="$SPEND" MEANDERS_HEAVY_STATE_FILE="$STATE" \
  MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" MEANDERS_CI_ARTIFACTS_DIR="$ART" \
  MEANDERS_DELL_HEAVY_LOCK="$DLOCK" MEANDERS_NOW_UTC="$NOW" \
  MEANDERS_PRIVACY_BLOCKLIST="$BL" MOCK_AWSLOG="$AWSLOG" \
  MOCK_GHLOG="$GHLOG" MOCK_GH_DIR="$GH_DIR" MOCK_ALOG="$ALOG" \
  MOCK_STATE_DIR="$STDIR" MOCK_BUILD_ID="cb-sig-1" MOCK_INPROG_POLLS=20 \
  "$runner" --mock-dir "$MOCK_DIR" --project cb-main --poll-secs 1 \
  >/dev/null 2>&1) &
spid=$!
t_a=$(date +%s); sleep 1; kill -TERM "$spid" 2>/dev/null || true
wait "$spid" 2>/dev/null; src=$?; t_b=$(date +%s)
[ "$src" -eq 143 ] && [ $((t_b - t_a)) -lt 4 ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL C06a SIGTERM rc=$src dt=$((t_b-t_a))"; }
assert_grep "C06b SIGTERM called stop-build" "$AWSLOG" \
  'stop-build --region eu-west-1 --id cb-sig-1'

# 5. SLA 900s warn / 1800s BLOCK_BUDGET_EXCEEDED + STALL_TIMEOUT + TIMED_OUT.
setup_env t5
MOCK_BUILD_ELAPSED=960 run_gate --project cb-main --run-id r-warn
check "C07a >900s warns and passes" 0 'recommend --batch'
MOCK_BUILD_ELAPSED=1830 run_gate --project cb-main --run-id r-sla
check "C07b >=1800s fails SLA with exit 5" 5
assert_grep "C07c BLOCK_BUDGET_EXCEEDED in spool" "$SPOOL/defects.jsonl" \
  '"error_code":"BLOCK_BUDGET_EXCEEDED"'
assert_grep "C07d Sink 4 status is FAIL" "$STATE" '"status": "FAIL"'
OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_NOW_UTC="$NOW" \
  "$hgate" 2>&1); RC=$?
check "C07e SLA failure blocks check-heavy-gate" 1 'blocked by run r-sla'
setup_env t5_stall
MOCK_FINAL_STATUS=FAILED MOCK_STALL_FILE=1 MOCK_ART_NEST="meanders-ci" \
  MOCK_BUILD_ELAPSED=305 run_gate --project meanders-ci --bucket test-bkt \
  --run-id r-stall
check "C08a nested STALL_TIMEOUT fails exit 6" 6
assert_grep "C08b STALL_TIMEOUT + nested stall-dump" "$SPOOL/defects.jsonl" \
  '"error_code":"STALL_TIMEOUT".*meanders-ci/logs/stall-dump\.txt'
setup_env t5_to
MOCK_FINAL_STATUS=TIMED_OUT MOCK_BUILD_ELAPSED=2700 \
  run_gate --project cb-main --run-id r-to
check "C09a TIMED_OUT fails exit 5" 5
assert_grep "C09b TIMED_OUT in spool" "$SPOOL/defects.jsonl" \
  '"error_code":"TIMED_OUT"'
setup_env t5_fail
MOCK_FINAL_STATUS=FAILED \
  MOCK_PHASE_MSG="canary-forum.invalid arn:aws:s3:::priv-b/k" \
  run_gate --project cb-main --run-id r-fail
check "C10a FAILED exits 1" 1
assert_grep "C10b CODEBUILD_GATE_FAILED" "$SPOOL/defects.jsonl" \
  '"error_code":"CODEBUILD_GATE_FAILED"'
assert_absent "C10c secrets redacted in spool" "$SPOOL/defects.jsonl" \
  'canary-forum\.invalid|priv-b'
setup_env t5_echo
MOCK_FINAL_STATUS=FAILED MOCK_SUMMARY_EC=CODEBUILD_GATE_FAILED \
  MOCK_PHASE_MSG='Error while executing command: EC="STALL_TIMEOUT"' \
  run_gate --project cb-main --bucket test-bkt --run-id r-echo
check "C10d POST_BUILD echo + summary GATE_FAILED exits 1" 1
assert_grep "C10d2 GATE_FAILED not STALL_TIMEOUT" "$SPOOL/defects.jsonl" \
  '"error_code":"CODEBUILD_GATE_FAILED"'
setup_env t5_sumstall
MOCK_FINAL_STATUS=FAILED MOCK_SUMMARY_EC=STALL_TIMEOUT MOCK_PHASE_MSG="ok" \
  run_gate --project cb-main --bucket test-bkt --run-id r-sumstall
check "C10e build-summary STALL_TIMEOUT exits 6" 6
assert_grep "C10e2 summary STALL_TIMEOUT" "$SPOOL/defects.jsonl" \
  '"error_code":"STALL_TIMEOUT"'
setup_env t5_echonosum
MOCK_FINAL_STATUS=FAILED \
  MOCK_PHASE_MSG='Error while executing command: EC="STALL_TIMEOUT"' \
  run_gate --project cb-main --run-id r-echonosum
check "C10f echo-only without summary exits 1" 1
assert_grep "C10f2 echo-only GATE_FAILED" "$SPOOL/defects.jsonl" \
  '"error_code":"CODEBUILD_GATE_FAILED"'

# 6. Spend cutoff >= 45 EUR + Dell fallback + Dell flock -n overflow.
setup_env t6; jq -n '{schema_version:1,total_eur:45.00,runs:10}' > "$SPEND"
run_gate --project cb-main --run-id r-cap
check "C11a >=45 EUR blocks without fallback" 3 'cutoff'
assert_no_file "C11b aws called above cutoff" "$AWSLOG"
run_gate --project cb-main --allow-dell-fallback --cmd "echo ok" --run-id r-fb
check "C11c Dell fallback passes locally" 0
assert_grep "C11d Dell fallback stops gradle daemon" "$GWLOG" 'gradlew --stop'
assert_no_file "C11e aws called on Dell fallback" "$AWSLOG"
run_gate --project cb-main --allow-dell-fallback --cmd "exit 1" --run-id r-fbf
check "C11f Dell fallback fail exits 1" 1
assert_grep "C11g DELL_GATE_FAILED in spool" "$SPOOL/defects.jsonl" \
  '"error_code":"DELL_GATE_FAILED"'
# Dell flock -n overflow tests
setup_env t7
run_gate --project cb-main --dell-or-codebuild --cmd "echo local" --run-id r-d1
check "C12a free Dell lock runs on Dell" 0
assert_no_file "C12b aws called when lock free" "$AWSLOG"
# Hold Dell lock externally -> busy below €45 overflows straight to CodeBuild!
(exec 9>"$DLOCK"; flock -x 9; sleep 3) &
hpid=$!; sleep 0.2
run_gate --project cb-main --dell-or-codebuild --cmd "echo x" --run-id r-ovf
check "C12c busy Dell lock overflows to CodeBuild" 0 'overflowing to CodeBuild'
assert_grep "C12d overflow triggered AWS start-build" "$AWSLOG" 'start-build'
# Nested MEANDERS_DELL_HEAVY_LOCK_HELD=1 stays on Dell even while lock held!
: > "$AWSLOG"; TEST_LOCK_HELD=1 \
  run_gate --project cb-main --dell-or-codebuild --cmd "echo in" --run-id r-in
check "C12e re-entrancy guard stays on Dell" 0
[ ! -s "$AWSLOG" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL C12f spurious overflow on HELD=1"; }
wait "$hpid" 2>/dev/null || true
# Busy lock at >= €45 cutoff waits on blocking Dell lock (never calls AWS)
setup_env t7b; jq -n '{schema_version:1,total_eur:46.00,runs:10}' > "$SPEND"
(exec 9>"$DLOCK"; flock -x 9; sleep 1) &
hpid=$!; sleep 0.2
run_gate --project cb-main --dell-or-codebuild --cmd "echo waited" --run-id r-w
check "C12g busy lock at >=45 EUR waits on Dell" 0 'waiting on Dell lock'
assert_no_file "C12h aws called above cutoff" "$AWSLOG"
wait "$hpid" 2>/dev/null || true
# --dell-only without --cmd fails closed (no fail-open PASS)
setup_env t7c
run_gate --project cb-main --dell-only --run-id r-nocmd
check "C12i --dell-only without --cmd fails closed" 2 '--cmd is required'
run_gate --project cb-main --dell-only --cmd "echo dell-only" --run-id r-do
check "C12j --dell-only runs on Dell" 0
assert_no_file "C12k --dell-only called aws" "$AWSLOG"
assert_no_file "C13 leaked to default-data" "$work/default-data"

printf 'test-codebuild-gate: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
