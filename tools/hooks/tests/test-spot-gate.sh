#!/usr/bin/env bash
# Tests for tools/ci/run-spot-gate.sh, spot-gate-report.sh, and
# spot-gate-spend.sh (ADR-0104).
# REQ: REQ-04-078
# REQ: REQ-04-079
# REQ: REQ-15-123
# REQ: REQ-15-124
# REQ: REQ-20-029
# REQ: REQ-23-095
# REQ: REQ-23-096
# REQ: REQ-29-021
# REQ: REQ-29-022
# REQ: REQ-29-024
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
root=$(cd "$here/../../.." && pwd)
tmp=${TMPDIR:-$root/../tmp}
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/spot-gate-test.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
export MEANDERS_DATA_ROOT="$work/default-data"

runner="$root/tools/ci/run-spot-gate.sh"
reporter="$root/tools/ci/spot-gate-report.sh"
hgate="$root/tools/hooks/check-heavy-gate.sh"
NOW="2026-12-06T12:00:00Z"
pass=0; fail=0

check() {
  local name=$1 want=$2 pat=${3:-}
  if [ "$RC" -ne "$want" ]; then
    fail=$((fail + 1))
    printf 'FAIL: %s (rc %s, want %s)\n' "$name" "$RC" "$want"
    printf '%s\n' "$OUT" | head -8 | sed 's/^/    /'
    return
  fi
  if [ -n "$pat" ] && ! printf '%s\n' "$OUT" | grep -Eq -e "$pat"; then
    fail=$((fail + 1))
    printf 'FAIL: %s (missing /%s/)\n' "$name" "$pat"
    printf '%s\n' "$OUT" | head -8 | sed 's/^/    /'
    return
  fi
  pass=$((pass + 1))
}

assert_grep() {
  local name=$1 file=$2 pat=$3
  if grep -Eq -e "$pat" "$file" 2>/dev/null; then pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL: %s (%s missing /%s/)\n' "$name" "$file" "$pat"
  fi
}

assert_absent() {
  local name=$1 file=$2 pat=$3
  if grep -Eq -e "$pat" "$file" 2>/dev/null; then
    fail=$((fail + 1))
    printf 'FAIL: %s (%s leaked /%s/)\n' "$name" "$file" "$pat"
  else pass=$((pass + 1)); fi
}

write_mock_gcloud() {
  cat > "$1/gcloud" <<'EOF'
#!/usr/bin/env bash
printf 'gcloud %s\n' "$*" >> "$MOCK_GLOG"
if [ "${1:-}" = "compute" ] && [ "${2:-}" = "ssh" ]; then
  cmd=""
  for a in "$@"; do case "$a" in --command=*) cmd=${a#--command=} ;; esac; done
  [ -n "${MOCK_FAIL_SSH:-}" ] && exit 1
  exec bash -c "$cmd"
fi
exit 0
EOF
  chmod +x "$1/gcloud"
}

write_mock_gh() {
  cat > "$1/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh %s\n' "$(printf '%s' "$*" | tr '\n' ' ')" >> "$MOCK_GHLOG"
method="GET"; ep=""; body=""; title=""
while [ $# -gt 0 ]; do
  case "$1" in
    api|--paginate) shift ;; -X) method=$2; shift 2 ;;
    -f) case "$2" in
          title=*) title=${2#title=} ;; body=*) body=${2#body=} ;;
        esac; shift 2 ;;
    *) ep=$1; shift ;;
  esac
done
issf="$MOCK_GH_DIR/issues.json"
[ -f "$issf" ] || printf '[]\n' > "$issf"
[ "$method" = "GET" ] && { cat "$issf"; exit 0; }
if [[ "$ep" == */comments ]]; then
  printf 'comment:%s:%s\n' "$ep" "$body" >> "$MOCK_GH_DIR/comments.log"
  exit 0
fi
n=$(jq 'length + 1' "$issf")
jq --argjson n "$n" --arg t "$title" --arg b "$body" \
  '. + [{number:$n,title:$t,body:$b}]' "$issf" > "$issf.tmp"
mv -f "$issf.tmp" "$issf"
EOF
  chmod +x "$1/gh"
}

write_mock_curl() {
  cat > "$1/curl" <<'EOF'
#!/usr/bin/env bash
[ "${MOCK_AEGIS_DOWN:-0}" = "1" ] && exit 7
data=""
while [ $# -gt 0 ]; do
  case "$1" in -d) data=$2; shift 2 ;; *) shift ;; esac
done
printf '%s\n' "$data" >> "$MOCK_ALOG"
EOF
  chmod +x "$1/curl"
}

setup_env() {
  local d="$work/$1"
  mkdir -p "$d/mock" "$d/spool" "$d/state" "$d/logs" "$d/gh"
  SPEND="$d/logs/spend.json"; STATE="$d/state/status.json"
  SPOOL="$d/spool"; GLOG="$d/mock/gcloud.log"; GHLOG="$d/mock/gh.log"
  ALOG="$d/mock/aegis.log"; BL="$d/blocklist.txt"
  printf 'canary-forum.invalid\nsecret-topic-alpha\n' > "$BL"
  write_mock_gcloud "$d/mock"
  write_mock_gh "$d/mock"
  write_mock_curl "$d/mock"
  MOCK_DIR="$d/mock"; GH_DIR="$d/gh"
}

run_gate() {
  OUT=$(env MEANDERS_SPEND_FILE="$SPEND" MEANDERS_HEAVY_STATE_FILE="$STATE" \
    MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" MEANDERS_NOW_UTC="$NOW" \
    MEANDERS_PRIVACY_BLOCKLIST="$BL" MEANDERS_CURL_BIN="$MOCK_DIR/curl" \
    MEANDERS_DISK_USED_PCT="${DISK_PCT:-40}" MOCK_GLOG="$GLOG" \
    MOCK_GHLOG="$GHLOG" MOCK_GH_DIR="$GH_DIR" MOCK_ALOG="$ALOG" \
    MEANDERS_GCLOUD_RAW_CMD=1 \
    "$runner" --mock-dir "$MOCK_DIR" "$@" 2>&1)
  RC=$?
}

# 1. Fail closed when project missing, N > 6, or dry-run.
setup_env t1
OUT=$(env -u MEANDERS_GCP_PROJECT MEANDERS_SPEND_FILE="$SPEND" \
  MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" \
  MEANDERS_PRIVACY_BLOCKLIST="$BL" MEANDERS_DISK_USED_PCT=40 \
  "$runner" --mock-dir "$MOCK_DIR" --shard S1 2>&1)
RC=$?
check "S01 missing project fails closed" 2 'MEANDERS_GCP_PROJECT'

run_gate --project p1 --shards-json '["S1","S2","S3","S4","S5","S6","S7"]'
check "S02 N > 6 shards rejected" 2 'exceeds N <= 6'
run_gate --project p1 --dry-run \
  --shards-json '[{"id":"S1","modules":["a","b","c","d"]}]'
check "S02b >3 modules per VM rejected" 2 'max modules per VM'
run_gate --project p1 --dry-run \
  --shards-json '[{"id":"S1","modules":["a","b","c"]}]'
check "S02c 3 modules per VM accepted" 0 'DRY-RUN'

setup_env t1_dry
run_gate --project p1 --dry-run --shards-json '["S1","S2","S3"]'
check "S03 dry-run plans 3 Spot VMs" 0 'meanders-spot-shard-3'
check "S03d default budgets 180s warn and 300s hard" 0 'warn=180s hard=300s'
[ ! -f "$GLOG" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S03b dry-run wrote glog"; }
[ ! -e "$SPEND" ] && [ ! -e "$STATE" ] && [ ! -e "$SPOOL/defects.jsonl" ] \
  && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S03c dry-run wrote state"; }

# 2. Spend guard: base 8.00, warn >= 35, hard stop >= 45, Dell fallback.
setup_env t2
printf '{bad' > "$SPEND"
run_gate --project test-proj --shard S1
check "S04 malformed spend ledger fails closed" 2 'malformed spend'

rm -f "$SPEND"
run_gate --project test-proj --shards-json '["S1","S2"]'
check "S05 initial run updates spend from 8.00 base" 0
tot=$(jq -r '.total_eur' "$SPEND")
[ "$tot" = "8.22" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S05b total=$tot"; }
m=$(stat -c '%a' "$SPEND" 2>/dev/null || echo 000)
[ "$m" = "644" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S05c spend mode=$m want 644"; }

jq '.total_eur = 35.00' "$SPEND" > "$SPEND.t" && mv "$SPEND.t" "$SPEND"
run_gate --project test-proj --shard S1
check "S06 spend >= 35.00 warns and proceeds" 0 'WARNING:.*35\.00'

jq '.total_eur = 45.00' "$SPEND" > "$SPEND.t" && mv "$SPEND.t" "$SPEND"
: > "$GLOG"
run_gate --project test-proj --shard S1
check "S07 spend >= 45.00 hard stops exit 3" 3 'allow-dell-fallback'
[ ! -s "$GLOG" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S07b gcloud called"; }

run_gate --project test-proj --shard S1 --allow-dell-fallback --cmd "echo ok"
check "S08 --allow-dell-fallback executes locally" 0
[ ! -s "$GLOG" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S08b gcloud called"; }
OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_HEAVY_REQUIRE_STATE=1 \
  MEANDERS_NOW_UTC="$NOW" "$hgate" 2>&1); RC=$?
check "S09 Dell fallback green state passes check-heavy-gate" 0

# Dell fallback failure writes DELL_GATE_FAILED across 4 sinks.
run_gate --project test-proj --shard S1 --allow-dell-fallback --cmd "exit 1"
check "S09b Dell fallback failure exits 1" 1
assert_grep "S09c Dell failure uses DELL_GATE_FAILED" \
  "$SPOOL/defects.jsonl" '"error_code":"DELL_GATE_FAILED"'
for f in "$STATE" "$SPOOL/defects.jsonl"; do
  m=$(stat -c '%a' "$f" 2>/dev/null || echo 000)
  [ "$m" = "644" ] && pass=$((pass + 1)) \
    || { fail=$((fail + 1)); echo "FAIL S09d mode($f)=$m want 644"; }
done

# 3. Disk guard: >= 80% blocks, pruner recovery from 85% -> 40% proceeds.
setup_env t3
DISK_PCT=80 run_gate --project test-proj --shard S1
check "S10 disk == 80% blocks before provisioning" 4 'meanders-disk-guard'
DISK_PCT=""
df_state="$work/t3/df_pct"; printf '85\n' > "$df_state"
cat > "$work/t3/mock/df" <<EOF
#!/usr/bin/env bash
p=\$(cat "$df_state")
printf 'Filesystem 1K-blocks Used Available Use%% Mounted\n'
printf '/dev/sda1 100 85 15 %s%% /srv/data\n' "\$p"
EOF
cat > "$work/t3/mock/pruner" <<EOF
#!/usr/bin/env bash
printf '40\n' > "$df_state"
EOF
chmod +x "$work/t3/mock/df" "$work/t3/mock/pruner"
OUT=$(MEANDERS_SPEND_FILE="$SPEND" MEANDERS_HEAVY_STATE_FILE="$STATE" \
  MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" MEANDERS_PRIVACY_BLOCKLIST="$BL" \
  MEANDERS_NOW_UTC="$NOW" MEANDERS_DISK_GUARD_BIN="$work/t3/mock/pruner" \
  MOCK_GLOG="$GLOG" \
  "$runner" --mock-dir "$MOCK_DIR" --project test-proj --shard S1 2>&1)
RC=$?
check "S11 pruner drops 85% -> 40% and proceeds" 0
assert_grep "S11b 32-vCPU multi-core flags passed" "$GLOG" \
  '-PtestForks=4 -PjunitThreads=8 -PpitestThreads=32.*--concurrency 24'
assert_grep "S11c Spot warm cache paths exported" "$GLOG" \
  '/var/cache/meanders.*GRADLE_USER_HOME=.*/gradle.*PLAYWRIGHT_BROWSERS_PATH'

# 4. Horizontal parallel shards, Spot flags, cleanup trap, and SIGTERM.
setup_env t4
sfile="$work/t4/shards.json"
printf '[{"id":"S1","cmd":"sleep 2"},{"id":"S2","cmd":"sleep 2"},' > "$sfile"
printf '{"id":"S3","cmd":"sleep 2"}]\n' >> "$sfile"
t_a=$(date +%s)
run_gate --project proj-secret-99 --shards-json "$sfile" --run-id r-par
t_b=$(date +%s)
check "S12 parallel 3-shard run passes" 0
[ $((t_b - t_a)) -lt 5 ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S12b sequential"; }
assert_grep "S13 primary started & stopped" "$GLOG" \
  'instances stop meanders-spot-bench'
assert_grep "S14 shard-2 SPOT+DELETE+auto-delete" "$GLOG" \
  'create meanders-spot-shard-2.*SPOT.*action=DELETE.*--boot-disk-auto-delete'
assert_grep "S15 shard-3 max-run-duration=10m" "$GLOG" \
  'create meanders-spot-shard-3.*--max-run-duration=10m'
assert_grep "S16a shard-2 deleted" "$GLOG" 'delete meanders-spot-shard-2'
assert_grep "S16b shard-3 deleted" "$GLOG" 'delete meanders-spot-shard-3'

setup_env t4sig
sig_s='[{"id":"S1","cmd":"sleep 5"},{"id":"S2","cmd":"sleep 5"}]'
(MEANDERS_SPEND_FILE="$SPEND" MEANDERS_HEAVY_STATE_FILE="$STATE" \
  MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" MEANDERS_NOW_UTC="$NOW" \
  MEANDERS_PRIVACY_BLOCKLIST="$BL" MEANDERS_DISK_USED_PCT=40 \
  MOCK_GLOG="$GLOG" MEANDERS_GCLOUD_RAW_CMD=1 \
  "$runner" --mock-dir "$MOCK_DIR" --project p1 \
  --shards-json "$sig_s" >/dev/null 2>&1) &
spid=$!
t_s1=$(date +%s); sleep 1; kill -TERM "$spid" 2>/dev/null || true
wait "$spid" 2>/dev/null; src=$?; t_s2=$(date +%s)
[ "$src" -eq 143 ] && [ $((t_s2 - t_s1)) -lt 4 ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S16c TERM rc=$src dt=$((t_s2-t_s1))"; }
assert_grep "S17 SIGTERM stops primary" "$GLOG" 'stop meanders-spot-bench'
assert_grep "S18 SIGTERM deletes shard-2" "$GLOG" \
  'delete meanders-spot-shard-2'

# 5. Latency warning, rc=124 (M11), BLOCK_BUDGET_EXCEEDED, and 4 sinks.
setup_env t5
MEANDERS_MOCK_ELAPSED_SECS=2 \
  run_gate --project proj-p --shard S1 --warn-secs 1 --hard-secs 5 --cmd "true"
check "S19 > warn-secs warns and passes" 0 'recommend splitting another shard'

setup_env t5b
MEANDERS_MOCK_ELAPSED_SECS=1 \
  run_gate --project proj-p --shard S1 --warn-secs 2 --hard-secs 5 \
  --run-id r-rc124 --cmd "exit 124"
check "S19b isolated rc=124 triggers BLOCK_BUDGET_EXCEEDED" 5
setup_env t5

OUT=$(env MEANDERS_SPEND_FILE="$SPEND" MEANDERS_HEAVY_STATE_FILE="$STATE" \
  MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" MEANDERS_NOW_UTC="$NOW" \
  MEANDERS_PRIVACY_BLOCKLIST="$BL" MEANDERS_CURL_BIN="$MOCK_DIR/curl" \
  MEANDERS_AEGIS_URL="http://127.0.0.1:9999" MOCK_AEGIS_DOWN=0 \
  MEANDERS_DISK_USED_PCT=40 MOCK_GLOG="$GLOG" MOCK_GHLOG="$GHLOG" \
  MOCK_GH_DIR="$GH_DIR" MOCK_ALOG="$ALOG" MEANDERS_GCLOUD_RAW_CMD=1 \
  "$runner" --mock-dir "$MOCK_DIR" --project secret-proj-id \
  --shard S2 --warn-secs 1 --hard-secs 2 --run-id r-timeout \
  --cmd "sleep 5" 2>&1); RC=$?
check "S20 timeout >= hard-secs fails exit 5" 5
assert_grep "S21 cleanup ran on timeout" "$GLOG" 'stop meanders-spot-bench'
assert_grep "S22 Sink 1 live Aegis payload" "$ALOG" 'BLOCK_BUDGET_EXCEEDED'
assert_grep "S23 Sink 2 spool IncidentKey" "$SPOOL/defects.jsonl" \
  '"severity":"P0".*"error_code":"BLOCK_BUDGET_EXCEEDED"'
assert_grep "S24 Sink 3 REST [P0] issue" "$GH_DIR/issues.json" '\[P0\]\['
assert_grep "S25 Sink 3 REST labels" "$GHLOG" \
  'gh api -X POST repos/\{GITHUB_REPO\}/issues .*labels\[\]=priority:p0'
OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_NOW_UTC="$NOW" \
  "$hgate" 2>&1); RC=$?
check "S26 Sink 4 blocks check-heavy-gate.sh" 1 'blocked by run r-timeout'
assert_grep "S26b Sink 4 status is FAIL" "$STATE" '"status": "FAIL"'

# 6. Deduplication + offline Aegis fallback + ADR-0019 redaction.
OUT=$(env MEANDERS_SPEND_FILE="$SPEND" MEANDERS_HEAVY_STATE_FILE="$STATE" \
  MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" MEANDERS_NOW_UTC="$NOW" \
  MEANDERS_PRIVACY_BLOCKLIST="$BL" MEANDERS_CURL_BIN="$MOCK_DIR/curl" \
  MEANDERS_AEGIS_URL="http://127.0.0.1:9999" MOCK_AEGIS_DOWN=1 \
  MEANDERS_DISK_USED_PCT=40 MOCK_GLOG="$GLOG" MOCK_GHLOG="$GHLOG" \
  MOCK_GH_DIR="$GH_DIR" MOCK_ALOG="$ALOG" MEANDERS_GCLOUD_RAW_CMD=1 \
  "$runner" --mock-dir "$MOCK_DIR" --project secret-proj-id \
  --shard S2 --warn-secs 1 --hard-secs 2 --run-id r-timeout-2 \
  --cmd "sleep 5" 2>&1); RC=$?
check "S27 offline Aegis falls back cleanly" 5 'live aegis offline'
icnt=$(jq 'length' "$GH_DIR/issues.json")
[ "$icnt" -eq 1 ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S28 duplicate issues=$icnt"; }
assert_grep "S29 Sink 3 commented on existing [P0]" "$GH_DIR/comments.log" \
  'r-timeout-2'
scnt=$(wc -l < "$SPOOL/defects.jsonl")
[ "$scnt" -eq 2 ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S30 spool lines=$scnt"; }

leak_cmd="echo 'url=https://canary-forum.invalid bearer rawsecret999 "
leak_cmd+="ghp_abc123456789 proj=secret-proj-id'; exit 1"
OUT=$(env MEANDERS_SPEND_FILE="$SPEND" MEANDERS_HEAVY_STATE_FILE="$STATE" \
  MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" MEANDERS_NOW_UTC="$NOW" \
  MEANDERS_PRIVACY_BLOCKLIST="$BL" MEANDERS_CURL_BIN="$MOCK_DIR/curl" \
  MEANDERS_AEGIS_URL="http://127.0.0.1:9999" MOCK_AEGIS_DOWN=0 \
  MEANDERS_DISK_USED_PCT=40 MOCK_GLOG="$GLOG" MOCK_GHLOG="$GHLOG" \
  MOCK_GH_DIR="$GH_DIR" MOCK_ALOG="$ALOG" MEANDERS_GCLOUD_RAW_CMD=1 \
  "$runner" --mock-dir "$MOCK_DIR" --project secret-proj-id \
  --shard S3 --run-id r-leak --cmd "$leak_cmd" 2>&1); RC=$?
check "S31 failing shard with secrets fails exit 1" 1
assert_absent "S32 blocklist redacted" "$SPOOL/defects.jsonl" \
  'canary-forum\.invalid'
assert_absent "S33 token redacted" "$SPOOL/defects.jsonl" 'ghp_|rawsecret999'
assert_absent "S34 project redacted" "$GH_DIR/issues.json" 'secret-proj-id'
assert_absent "S35 domain redacted in issue" "$GH_DIR/issues.json" \
  'canary-forum\.invalid'
assert_grep "S36 redacted marker" "$SPOOL/defects.jsonl" '\[REDACTED'
assert_grep "S36b token marker" "$SPOOL/defects.jsonl" '\[REDACTED_TOKEN\]'

# Green rerun clears block; invalid blocklist or timestamp fails closed.
run_gate --project secret-proj-id --shard S3 --run-id r-green --cmd "true"
check "S37 green rerun exits 0" 0
OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_HEAVY_REQUIRE_STATE=1 \
  MEANDERS_NOW_UTC="$NOW" "$hgate" 2>&1); RC=$?
check "S38 green rerun unblocks check-heavy-gate.sh" 0

OUT=$(MEANDERS_PRIVACY_BLOCKLIST="$work/missing-bl.txt" \
  "$reporter" redact "hello" 2>&1); RC=$?
check "S39 missing explicit blocklist fails closed" 2 'unreadable blocklist'

OUT=$(MEANDERS_NOW_UTC="2026-12-06 12:00:00" \
  MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" \
  "$reporter" pass --run-id r-bad-ts 2>&1)
RC=$?
check "S40 non-canonical MEANDERS_NOW_UTC rejected" 2 'invalid MEANDERS_NOW_UTC'

[ ! -e "$work/default-data" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL S41 leaked to default-data"; }

printf 'test-spot-gate: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
