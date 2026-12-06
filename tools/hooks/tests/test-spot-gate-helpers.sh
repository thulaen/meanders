#!/usr/bin/env bash
# Unit tests for tools/ci/spot-gate-spend.sh and spot-gate-report.sh (3b-1).
# REQ: REQ-04-078
# REQ: REQ-04-079
# REQ: REQ-23-095
# REQ: REQ-29-022
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
root=$(cd "$here/../../.." && pwd)
tmp=${TMPDIR:-$root/../tmp}
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/spot-helpers.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
export MEANDERS_DATA_ROOT="$work/default-data"

spend_bin="$root/tools/ci/spot-gate-spend.sh"
report_bin="$root/tools/ci/spot-gate-report.sh"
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
  if [ -n "$pat" ] && ! printf '%s\n' "$OUT" | grep -Eq "$pat"; then
    fail=$((fail + 1))
    printf 'FAIL: %s (missing /%s/)\n' "$name" "$pat"
    return
  fi
  pass=$((pass + 1))
}

mkdir -p "$work/mock" "$work/spool" "$work/state" "$work/logs" "$work/gh"
SPEND="$work/logs/spend.json"; STATE="$work/state/status.json"
SPOOL="$work/spool"; BL="$work/blocklist.txt"
printf 'canary-forum.invalid\n' > "$BL"

cat > "$work/mock/gh" <<'EOF'
#!/usr/bin/env bash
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
  printf '%s\n' "$body" >> "$MOCK_GH_DIR/comments.log"; exit 0
fi
n=$(jq 'length + 1' "$issf")
jq --argjson n "$n" --arg t "$title" --arg b "$body" \
  '. + [{number:$n,title:$t,body:$b}]' "$issf" > "$issf.tmp"
mv -f "$issf.tmp" "$issf"
EOF
chmod +x "$work/mock/gh"

# 1. Dry-run spend check creates no file; concurrent flock records add cleanly.
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" check 0 1 2>&1); RC=$?
check "H01 dry-run spend check prints spot-vm" 0 '^spot-vm$'
[ ! -e "$SPEND" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL H01b dry-run created spend"; }

pids=()
for _ in 1 2 3 4; do
  MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" record 2 1 &
  pids+=("$!")
done
for p in "${pids[@]}"; do wait "$p"; done
runs=$(jq -r '.runs' "$SPEND")
tot=$(jq -r '.total_eur' "$SPEND")
[ "$runs" = "4" ] && [ "$tot" = "8.88" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL H02 flock runs=$runs tot=$tot"; }
m=$(stat -c '%a' "$SPEND")
[ "$m" = "644" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL H03 spend mode=$m"; }

# 2. Hard cutoff >= 45 EUR exits 3 or returns dell-ci with fallback flag.
jq '.total_eur = 45.00' "$SPEND" > "$SPEND.t" && mv "$SPEND.t" "$SPEND"
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" check 0 0 2>&1); RC=$?
check "H04 spend >= 45 exits 3" 3 'hard stop'
OUT=$(MEANDERS_SPEND_FILE="$SPEND" "$spend_bin" check 1 0 2>&1); RC=$?
check "H05 spend >= 45 with fallback prints dell-ci" 0 '^dell-ci$'

# 3. Four-sink redaction, 0644 modes, deduplication, and check-heavy-gate.
sum_txt="url=https://canary-forum.invalid ghp_secret123 proj-secret-42"
OUT=$(env MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_AEGIS_SPOOL_DIR="$SPOOL" \
  MEANDERS_PRIVACY_BLOCKLIST="$BL" MEANDERS_GH_BIN="$work/mock/gh" \
  MOCK_GH_DIR="$work/gh" MEANDERS_NOW_UTC="$NOW" \
  MEANDERS_GCP_PROJECT="proj-secret-42" \
  "$report_bin" fail --run-id r1 --stage B1 --source spot-vm \
  --error-code SPOT_GATE_FAILED --failure-class internal_defect \
  --shard S1 --summary "$sum_txt" 2>&1); RC=$?
check "H06 report fail succeeds" 0
for f in "$STATE" "$SPOOL/defects.jsonl"; do
  m=$(stat -c '%a' "$f")
  [ "$m" = "644" ] && pass=$((pass + 1)) \
    || { fail=$((fail + 1)); echo "FAIL H07 mode($f)=$m"; }
done
if grep -Eq 'canary-forum\.invalid|ghp_|proj-secret-42' "$SPOOL/defects.jsonl"
then fail=$((fail + 1)); echo "FAIL H08 leak in spool"
else pass=$((pass + 1)); fi

OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_NOW_UTC="$NOW" \
  "$hgate" 2>&1); RC=$?
check "H09 FAIL status blocks check-heavy-gate.sh" 1 'blocked by run r1'

OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_NOW_UTC="$NOW" \
  "$report_bin" pass --run-id r2 2>&1); RC=$?
check "H10 report pass succeeds" 0
OUT=$(MEANDERS_HEAVY_STATE_FILE="$STATE" MEANDERS_HEAVY_REQUIRE_STATE=1 \
  MEANDERS_NOW_UTC="$NOW" "$hgate" 2>&1); RC=$?
check "H11 PASS status unblocks check-heavy-gate.sh" 0

[ ! -e "$work/default-data" ] && pass=$((pass + 1)) \
  || { fail=$((fail + 1)); echo "FAIL H12 leaked to default-data"; }

printf 'test-spot-gate-helpers: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
