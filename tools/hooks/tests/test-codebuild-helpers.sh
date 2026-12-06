#!/usr/bin/env bash
# Unit tests for codebuild-spend.sh, codebuild-prune.sh, codebuild-report.sh.
# REQ: REQ-04-078
# REQ: REQ-04-079
# REQ: REQ-04-080
# REQ: REQ-04-081
# REQ: REQ-23-095
# REQ: REQ-23-099
# REQ: REQ-29-022
# REQ: REQ-29-024
# REQ: REQ-29-025
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/cb-helpers.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
export TMPDIR="$work"
export MEANDERS_DATA_ROOT="$work/default-data"

spend_bin="$root/tools/ci/codebuild-spend.sh"
prune_bin="$root/tools/ci/codebuild-prune.sh"
report_bin="$root/tools/ci/codebuild-report.sh"
hgate="$root/tools/hooks/check-heavy-gate.sh"
NOW="2026-12-06T12:00:00Z"
pass=0; fail=0

check() {
  local name=$1 want=$2 pat=${3:-}
  if [ "$RC" -ne "$want" ]; then
    fail=$((fail + 1))
    printf 'FAIL: %s (rc %s, want %s)\n' "$name" "$RC" "$want"
    printf '%s\n' "$OUT" | head -6 | sed 's/^/    /'
    return
  fi
  if [ -n "$pat" ] && ! printf '%s\n' "$OUT" | grep -Eq -e "$pat"; then
    fail=$((fail + 1))
    printf 'FAIL: %s (missing /%s/)\n' "$name" "$pat"
    printf '%s\n' "$OUT" | head -6 | sed 's/^/    /'
    return
  fi
  pass=$((pass + 1))
}

assert_eq() {
  if [ "$2" = "$3" ]; then pass=$((pass + 1))
  else fail=$((fail + 1)); printf 'FAIL: %s (got %s, want %s)\n' "$1" "$2" "$3"
  fi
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

mkdir -p "$work/mock" "$work/spool" "$work/state" "$work/gh"
SPEND="$work/logs/aws-spend.json"; STATE="$work/state/status.json"
SPOOL="$work/spool"; BL="$work/blocklist.txt"; ALOG="$work/mock/aegis.log"
GHLOG="$work/mock/gh.log"
printf 'canary-forum.invalid\n' > "$BL"

cat > "$work/mock/gh" <<'EOF'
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
cat > "$work/mock/curl" <<'EOF'
#!/usr/bin/env bash
[ "${MOCK_AEGIS_DOWN:-0}" = "1" ] && exit 7
data=""; while [ $# -gt 0 ]; do case "$1" in
  -d) data=$2; shift 2 ;; *) shift ;;
esac; done
printf '%s\n' "$data" >> "$MOCK_ALOG"
EOF
chmod +x "$work/mock/gh" "$work/mock/curl"

# === 1. Spend ledger tests (codebuild-spend.sh) ===
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" check --dry-run 2>&1); RC=$?
check "H01 dry-run check prints codebuild" 0 '^codebuild$'
[ ! -e "$work/logs" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL H01b dry-run created logs dir"; }

OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" record --dry-run \
  --compute 2xlarge --seconds 61 2>&1); RC=$?
check "H02 dry-run record creates no files" 0 'DRY-RUN record'
[ ! -e "$work/logs" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL H02b dry-run record created logs"; }

# 4 concurrent flock records of 61s -> ceil(61/60)=2m each -> 8m * 0.14 = 1.12
pids=()
for _ in 1 2 3 4; do
  MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" record \
    --compute 2xlarge --seconds 61 &
  pids+=("$!")
done
for p in "${pids[@]}"; do wait "$p"; done
assert_eq "H03a flock runs" "$(jq -r '.runs' "$SPEND")" "4"
assert_eq "H03b 2XL billed mins" "$(jq -r '.billed_minutes_2xl' "$SPEND")" "8"
assert_eq "H03c 2XL total EUR" "$(jq -r '.total_eur' "$SPEND")" "1.12"
assert_eq "H03d spend mode 644" "$(stat -c '%a' "$SPEND")" "644"

# Boundary 60s -> 1 min (+0.14), 0s -> no-op, Lambda 40s -> +0.02 EUR
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" record \
  --compute 2xlarge --seconds 60 2>&1); RC=$?
check "H04a exact 60s records 1 min" 0
assert_eq "H04b mins=9" "$(jq -r '.billed_minutes_2xl' "$SPEND")" "9"
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" record \
  --compute lambda --seconds 40 2>&1); RC=$?
check "H05a lambda 40s records per-second" 0
assert_eq "H05b lambda secs=40" \
  "$(jq -r '.billed_seconds_lambda' "$SPEND")" "40"
assert_eq "H05c total EUR=1.28" "$(jq -r '.total_eur' "$SPEND")" "1.28"

# Soft warn (>= 35 EUR) and Hard cutoff (>= 45 EUR) + fallback
jq '.total_eur = 35.00' "$SPEND" > "$SPEND.t" && mv "$SPEND.t" "$SPEND"
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" check 2>&1); RC=$?
check "H06 >= 35 EUR emits WARNING and proceeds" 0 'WARNING:.*35\.00'
check "H06b >= 35 EUR prints codebuild" 0 'codebuild$'

jq '.total_eur = 45.00' "$SPEND" > "$SPEND.t" && mv "$SPEND.t" "$SPEND"
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" check 2>&1); RC=$?
check "H07a >= 45 EUR exits 3 without fallback" 3 'cutoff'
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" check \
  --allow-dell-fallback 2>&1); RC=$?
check "H07b >= 45 EUR with fallback returns dell-ci" 0 'dell-ci$'

OUT=$(MEANDERS_SPEND_FILE="$SPEND" MEANDERS_CODEBUILD_SOFT_WARN_EUR=46 \
  "$spend_bin" check 2>&1); RC=$?
check "H08a invalid thresholds fail closed" 2 'invalid spend thresholds'
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" record --seconds 08 2>&1); RC=$?
check "H08b octal seconds rejected" 2 'invalid --seconds'
printf '{bad' > "$work/bad-spend.json"
OUT=$(MEANDERS_SPEND_FILE="$work/bad-spend.json" "$spend_bin" check 2>&1); RC=$?
check "H08c malformed spend JSON fails closed" 2 'malformed spend'

# === 2. Pruner tests (codebuild-prune.sh) ===
ART="$work/ci-artifacts"
OUT=$("$prune_bin" --dir "$ART" 2>&1); RC=$?
check "P01 missing artifacts dir succeeds" 0 'pruned_age=0 pruned_size=0'

mkdir -p "$ART/old-8d" "$ART/fresh-b1" "$ART/fresh-b2" "$ART/fresh-b3" \
  "$ART/.staging-live" "$ART/partial.tmp"
dd if=/dev/zero of="$ART/old-8d/log.bin" bs=1024k count=1 2>/dev/null
dd if=/dev/zero of="$ART/fresh-b1/log.bin" bs=1024k count=2 2>/dev/null
dd if=/dev/zero of="$ART/fresh-b2/log.bin" bs=1024k count=2 2>/dev/null
dd if=/dev/zero of="$ART/fresh-b3/log.bin" bs=1024k count=2 2>/dev/null
NOW_EP=1796558400
touch -d "@$((NOW_EP - 8 * 86400))" "$ART/old-8d"
touch -d "@$((NOW_EP - 10 * 86400))" "$ART/.staging-live" "$ART/partial.tmp"
touch -d "@$((NOW_EP - 3600 * 3))" "$ART/fresh-b1"
touch -d "@$((NOW_EP - 3600 * 2))" "$ART/fresh-b2"
touch -d "@$((NOW_EP - 3600 * 1))" "$ART/fresh-b3"

OUT=$(MEANDERS_NOW_EPOCH="$NOW_EP" "$prune_bin" --dir "$ART" \
  --max-days 7 --max-mb 3 --dry-run 2>&1); RC=$?
check "P02a dry-run reports age & size prunes" 0 'pruned_age=1 pruned_size=2'
[ -d "$ART/old-8d" ] && [ -d "$ART/fresh-b1" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL P02b dry-run deleted dirs"; }

OUT=$(MEANDERS_NOW_EPOCH="$NOW_EP" "$prune_bin" --dir "$ART" \
  --max-days 7 --max-mb 3 2>&1); RC=$?
check "P03a real prune deletes 1 age + 2 oldest size" 0 \
  'pruned_age=1 pruned_size=2'
[ ! -e "$ART/old-8d" ] && [ ! -e "$ART/fresh-b1" ] \
  && [ ! -e "$ART/fresh-b2" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL P03b expected dirs not pruned"; }
[ -d "$ART/fresh-b3" ] && [ -d "$ART/.staging-live" ] \
  && [ -d "$ART/partial.tmp" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL P03c fresh or staging dir deleted"; }

OUT=$("$prune_bin" --dir "$ART" --max-days 0 2>&1); RC=$?
check "P04a invalid --max-days 0 fails closed" 2 'invalid --max-days'
OUT=$("$prune_bin" --dir / 2>&1); RC=$?
check "P04b root --dir / rejected" 2 'unsafe --dir'
OUT=$(MEANDERS_CB_ARTIFACT_CAP_GB='a[$(echo x)]' "$prune_bin" \
  --dir "$ART" 2>&1); RC=$?
check "P04c bad CAP_GB rejected safely" 2 'invalid CAP_GB'

# === 3. Four-sink reporter & redaction tests (codebuild-report.sh) ===
ak="AKIA"; ak="${ak}0123456789ABCDEF"
as="ASIA"; as="${as}9876543210FEDCBA"
gt="ghp_"; gt="${gt}secret123456"
raw_sum="host=canary-forum.invalid ${ak} ${as} ${gt} Bearer tok999 "
raw_sum+="AWS_SECRET_ACCESS_KEY=superrawsecret42 "
raw_sum+="arn:aws:codebuild:eu-west-1:123456789012:build/proj:1 "
raw_sum+="arn:aws:s3:::priv-bucket/obj s3://priv-bucket/reports/a.xml "
raw_sum+="123456789012.dkr.ecr.eu-west-1.amazonaws.com"
art_p="s3://priv-bucket/ci-artifacts/b1/thread-dump.txt"

run_rep() {
  OUT=$(env MEANDERS_HEAVY_STATE_FILE="$STATE" \
    MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" \
    MEANDERS_PRIVACY_BLOCKLIST="$BL" MEANDERS_GH_BIN="$work/mock/gh" \
    MEANDERS_CURL_BIN="$work/mock/curl" \
    MEANDERS_AEGIS_URL="http://127.0.0.1:9" \
    MOCK_GH_DIR="$work/gh" MOCK_GHLOG="$GHLOG" MOCK_ALOG="$ALOG" \
    MEANDERS_NOW_UTC="$NOW" MEANDERS_AWS_ACCOUNT_ID="999888777666" \
    "$report_bin" "$@" 2>&1)
  RC=$?
}

run_rep fail --run-id r-stall --stage B1 --source codebuild \
  --error-code STALL_TIMEOUT --failure-class resource_exhaustion \
  --shard S1 --summary "$raw_sum 999888777666" --artifact-path "$art_p"
check "R01 STALL_TIMEOUT fail writes all 4 sinks" 0
for f in "$STATE" "$SPOOL/defects.jsonl"; do
  assert_eq "R01b mode 644 ($f)" "$(stat -c '%a' "$f")" "644"
done
for f in "$SPOOL/defects.jsonl" "$ALOG" "$work/gh/issues.json"; do
  assert_absent "R02a no domain ($f)" "$f" 'canary-forum\.invalid'
  assert_absent "R02b no AKIA/ASIA ($f)" "$f" "${ak}|${as}"
  assert_absent "R02c no ghp/Bearer ($f)" "$f" "${gt}|tok999"
  assert_absent "R02d no AWS ARN/S3/ECR/acct ($f)" "$f" \
    '123456789012|priv-bucket|999888777666|superrawsecret42'
done
assert_grep "R03a redacted markers" "$SPOOL/defects.jsonl" '\[REDACTED_ARN\]'
assert_grep "R03b redacted key" "$SPOOL/defects.jsonl" '\[REDACTED_KEY\]'
assert_grep "R03c redacted S3 artifact" "$SPOOL/defects.jsonl" \
  '"artifact_path":"\[REDACTED_S3\]"'
assert_grep "R03d codebuild label" "$GHLOG" 'labels\[\]=codebuild'

# Deduplication + offline Aegis fallback
MOCK_AEGIS_DOWN=1 run_rep fail --run-id r-stall-2 --stage B1 \
  --source codebuild --error-code STALL_TIMEOUT \
  --failure-class resource_exhaustion --shard S1 --summary "hung again"
check "R04a offline Aegis falls back cleanly" 0 'live aegis offline'
assert_eq "R04b dedup keeps 1 issue" "$(jq 'length' "$work/gh/issues.json")" "1"
assert_grep "R04c commented on existing issue" \
  "$work/gh/comments.log" 'r-stall-2'

# Remaining 4 distinct error codes + invalid error code rejection
for ec in TIMED_OUT BLOCK_BUDGET_EXCEEDED CODEBUILD_GATE_FAILED; do
  run_rep fail --run-id "r-${ec}" --stage B1 --source codebuild \
    --error-code "$ec" --shard S2 --summary "err ${ec}"
  check "R05 error code ${ec} accepted" 0
  assert_grep "R05b spool has ${ec}" "$SPOOL/defects.jsonl" \
    "\"error_code\":\"${ec}\""
done
run_rep fail --run-id r-dell --stage B1 --source dell-ci \
  --error-code DELL_GATE_FAILED --shard S1 --summary "dell fail"
check "R06a DELL_GATE_FAILED with dell-ci accepted" 0
assert_grep "R06b dell-ci label" "$GHLOG" 'labels\[\]=dell-ci'

run_rep fail --run-id r-bad --error-code BOGUS_CODE
check "R07a invalid error-code rejected" 2 'bad --error-code'
run_rep fail --run-id r-bad --source unknown-ci
check "R07b unsupported source rejected" 2 'bad --source'

# check-heavy-gate blocks on FAIL and unblocks on PASS
assert_grep "R08a Sink 4 status is FAIL" "$STATE" '"status": "FAIL"'
OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_NOW_UTC="$NOW" \
  "$hgate" 2>&1); RC=$?
check "R08b FAIL blocks check-heavy-gate.sh" 1 'blocked by run r-dell'
run_rep pass --run-id r-green
check "R09 pass succeeds" 0
OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_HEAVY_REQUIRE_STATE=1 \
  MEANDERS_NOW_UTC="$NOW" "$hgate" 2>&1); RC=$?
check "R10 PASS unblocks check-heavy-gate.sh" 0

OUT=$(MEANDERS_PRIVACY_BLOCKLIST="$work/missing.txt" \
  "$report_bin" redact "hi" 2>&1); RC=$?
check "R11 missing blocklist fails closed" 2 'unreadable blocklist'
OUT=$(MEANDERS_NOW_UTC="2026-12-06 12:00:00" \
  MEANDERS_HEAVY_STATE_FILE="$STATE" \
  "$report_bin" pass --run-id r-ts 2>&1); RC=$?
check "R12 non-canonical NOW_UTC rejected" 2 'invalid MEANDERS_NOW_UTC'

# Sink 3 non-array JSON must degrade cleanly and still write Sink 4 FAIL
printf '#!/usr/bin/env bash\nprintf '\''{"message":"Bad"}\\n'\''\n' \
  > "$work/mock/gh-bad"
chmod +x "$work/mock/gh-bad"
OUT=$(env MEANDERS_HEAVY_STATE_FILE="$work/state/bad3.json" \
  MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" MEANDERS_PRIVACY_BLOCKLIST="$BL" \
  MEANDERS_GH_BIN="$work/mock/gh-bad" MEANDERS_NOW_UTC="$NOW" \
  "$report_bin" fail --run-id r-bad3 --error-code CODEBUILD_GATE_FAILED 2>&1)
RC=$?
check "R12b non-array gh degrades cleanly" 0
assert_grep "R12c Sink 4 still FAIL" "$work/state/bad3.json" '"status": "FAIL"'

[ ! -e "$work/default-data" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL R13 leaked to default-data"; }

printf 'test-codebuild-helpers: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
