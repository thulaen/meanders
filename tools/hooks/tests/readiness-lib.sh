# Shared helpers for the readiness tests. Sourced, never run alone.
# REQ: REQ-23-063
# REQ: REQ-23-070
# REQ: REQ-23-092
# REQ: REQ-23-097
# REQ: REQ-23-099
# REQ: REQ-23-100
# Every fixture is a small git repository under a scratch directory that
# lives on /srv/data (TMPDIR) and is removed on exit.

RT_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$RT_HERE/clean-env.sh"
RT_ROOT=$(cd "$RT_HERE/../../.." && pwd)
RT_PASS=0
RT_FAIL=0
RT_SCRIPT=tools/hooks/check-readiness.sh
RT_BIN=${RT_BIN:-/srv/data/meanders/tools/node_modules/.bin}

te_check_temp_root || exit 2
RT_TMP=$TMPDIR
mkdir -p "$RT_TMP" || { echo "no scratch directory" >&2; exit 2; }
RT_WORK=$(mktemp -d "$RT_TMP/readiness-test.XXXXXX") || exit 2
trap 'rm -rf "$RT_WORK"' EXIT
te_set_fixture_env "$RT_WORK" || exit 2
export MEANDERS_HEAVY_STATE_FILE="$RT_WORK/no-heavy-state.json"
export MEANDERS_HEAVY_REQUIRE_STATE=0

rt_ok() { RT_PASS=$((RT_PASS + 1)); }
rt_bad() {
  RT_FAIL=$((RT_FAIL + 1))
  printf 'FAIL: %s\n' "$1"
  [ -n "${2:-}" ] && printf '%s\n' "$2" | head -6 | sed 's/^/    /'
  return 0
}
rt_summary() {
  printf '%s: %s passed, %s failed\n' "$1" "$RT_PASS" "$RT_FAIL"
  [ "$RT_FAIL" -eq 0 ]
}

# expect NAME WANT_RC [REGEX]: judge the last run (RC and OUT).
expect() {
  local name=$1 want=$2 re=${3:-}
  if [ "$RC" != "$want" ]; then
    rt_bad "$name (rc $RC, want $want)" "$OUT"
  elif [ -n "$re" ] && ! printf '%s\n' "$OUT" | grep -Eq -- "$re"; then
    rt_bad "$name (no match for: $re)" "$OUT"
  else
    rt_ok
  fi
}
# refute NAME REGEX: the last output must not match.
refute() {
  if printf '%s\n' "$OUT" | grep -Eq -- "$2"; then
    rt_bad "$1 (output has: $2)" "$OUT"
  else
    rt_ok
  fi
}
# truth NAME CMD...: passes when the command succeeds.
truth() {
  local name=$1
  shift
  if "$@"; then rt_ok; else rt_bad "$name"; fi
}

ann() {
  case $1 in
    '/*') printf '/* REQ: %s */\n' "$2" ;;
    *) printf '%s REQ: %s\n' "$1" "$2" ;;
  esac
}

row() { printf '| %s | %s | %s | %s | %s | %s |\n' "$@"; }
trace_head() {
  printf '# Traceability: part %s\n\nStatus: fixture\n\n' "$1"
  printf '## Requirements\n\n'
  printf '| ID | Requirement | Section | Test cases | Edge cases | Code |\n'
  printf '|---|---|---|---|---|---|\n'
}
spec_file() { # NN title status section
  printf '# %s\n\nStatus: %s\nPart: %s\n\n' "$2" "$3" "$1"
  printf '## %s\n\nText of the section.\n\n' "$4"
  printf '## Open questions\n\nOpen questions: none.\n'
}

rt_build_tpl_docs() {
  local t=$1
  spec_file 01 "Alpha part" "Approved by the owner on 2026-01-01" \
    "Alpha rules" > "$t/docs/spec/01-alpha.md"
  printf '## Beta rules\n\nMore text.\n' >> "$t/docs/spec/01-alpha.md"
  spec_file 02 "Gamma part" "Approved by the owner on 2026-01-01" \
    "Gamma rules" > "$t/docs/spec/02-gamma.md"
  printf '# Parts\n\nNo status line here.\n' > "$t/docs/spec/README.md"
  {
    trace_head 01
    row REQ-01-001 "The alpha service returns the stored alpha value." \
      "Alpha rules" "Call alpha, expect the value." \
      "Empty store returns nothing." "src/Alpha.java"
    row REQ-01-002 "The beta queue drops every message older than the window." \
      "Beta rules" "Send an old message, expect a drop." \
      "A message exactly at the limit stays." "none yet"
  } > "$t/docs/traceability/01-alpha.md"
  {
    trace_head 02
    row REQ-02-001 "The gamma planner schedules the nightly job after backup." \
      "Gamma rules" "Finish a backup, expect the job to start." \
      "Backup that never finishes." "none yet"
    row REQ-02-002 "The delta exporter writes one sorted line per record." \
      "Gamma rules" "Export three records, expect three lines." \
      "Zero records give an empty file." "none yet"
  } > "$t/docs/traceability/02-gamma.md"
  printf '# ADR-0001\n\nStatus: Accepted\nDecided by: Owner (fixture)\n' \
    > "$t/docs/adr/0001-owner-decision.md"
  printf '# ADR-0002\n\nStatus: Proposed\nDecided by: Owner (fixture)\n' \
    > "$t/docs/adr/0002-proposed-thing.md"
  printf '# ADR-0003\n\nStatus: Accepted\nDecided by: Agent\n' \
    > "$t/docs/adr/0003-agent-decision.md"
}

rt_build_tpl() {
  local t=$RT_WORK/tpl h=$RT_ROOT/tools/hooks
  mkdir -p "$t/docs/spec" "$t/docs/traceability" "$t/docs/adr" \
    "$t/src/test" "$t/tools/hooks" "$t/.claude/skills/x"
  git -C "$t" init -q -b main
  mkdir -p "$t/.git/info" "$t/.git/hooks"
  git -C "$t" config user.name "Fixture User"
  git -C "$t" config user.email "dev@fixture.test"
  rt_build_tpl_docs "$t"
  { printf 'class Alpha {}\n'; ann // REQ-01-001; } > "$t/src/Alpha.java"
  { printf 'class AlphaTest {}\n'; ann // REQ-01-001; } \
    > "$t/src/test/AlphaTest.java"
  cp -R "$RT_ROOT/.claude/skills/." "$t/.claude/skills/" 2>/dev/null
  printf '# Skill\n' > "$t/.claude/skills/x/SKILL.md"
  cp "$h"/check-*.sh "$h/review-receipt.sh" "$h/receipt-helpers.sh" \
    "$h/GATE_VERSION" "$h/PIPELINE_AUTHORS" "$t/tools/hooks/" 2>/dev/null
  cp -r "$h/readiness" "$t/tools/hooks/" 2>/dev/null
  rm -f "$t/tools/hooks/readiness/BASELINE"
  mkdir -p "$t/tools/hooks/readiness"
  printf 'gen/*\n' >> "$t/tools/hooks/readiness/ignore.txt"
  cp "$RT_ROOT/lefthook.yml" "$t/"
  printf 'tools/hooks/readiness/BASELINE\nmsg.txt\n' \
    >> "$t/.git/info/exclude"
  git -C "$t" add -A
  git -C "$t" -c user.name="Fixture User" -c user.email="dev@fixture.test" \
    -c core.hooksPath=/dev/null commit -q -m "chore: fixture base"
  git -C "$t" rev-parse HEAD > "$t/tools/hooks/readiness/BASELINE"
}

RT_N=0
new_fx() {
  [ -d "$RT_WORK/tpl" ] || rt_build_tpl
  RT_N=$((RT_N + 1))
  FX=$RT_WORK/fx$RT_N
  RDIR=$RT_WORK/rcpt$RT_N
  EDIR=$RT_WORK/ev$RT_N
  mkdir -p "$RDIR" "$EDIR"
  cp -a "$RT_WORK/tpl" "$FX"
  MSG=$FX/msg.txt
}
rt_make_ev() { # [RUN_ID] [TREE_REF]
  local rid=${1:-fx-run} ref=${2:-} tree
  if [ -n "$ref" ]; then tree=$(g rev-parse "${ref}^{tree}" 2>/dev/null) \
    || return 0
  else tree=$(g write-tree 2>/dev/null) || return 0; fi
  mkdir -p "$EDIR/$rid"
  cat > "$EDIR/$rid/evidence.json" <<EOF
{
  "schema_version": 2, "run_id": "$rid", "mode": "ultra",
  "openevolve_version": "1.0", "seed": 42,
  "iterations": 10, "islands": 2, "model_endpoint": "local",
  "tree_hash": "$tree",
  "tests_passed": true,
  "mutants_total": 10, "mutants_killed": 10,
  "surviving_mutants": 0, "mutation_score_pct": 100,
  "equivalent_mutants": [],
  "reviews": {
    "code": "PASS", "performance": "PASS", "architecture": "PASS",
    "security": "PASS", "tdd": "PASS", "observability": "PASS",
    "qa": "PASS", "docs": "PASS", "maintainability": "PASS",
    "jit-tests": "PASS", "adversarial": "PASS",
    "privacy-redaction": "PASS", "aegis-lessons": "PASS",
    "spec-compliance": "PASS", "concurrency-idempotency": "PASS",
    "resilience-fault": "PASS", "caching-consistency": "PASS",
    "api-contract": "PASS", "container-deploy": "PASS"
  },
  "lessons_checked": ["gate-results-and-issues"],
  "preflight_mutants": [
    {"edge_case": "fx", "expected_mutant": "m1", "test_ref": "t1"}],
  "candidates_evaluated": [{"id": "c1"}, {"id": "c2"}],
  "winning_candidate": "c1",
  "research": [{"none_found": true, "reason": "fixture scope"}],
  "evolution": {"islands": 2, "generations": 3, "candidates": 6,
    "baseline": {"metric": 0.70}, "champion": {"metric": 0.75}},
  "holdout": {"regressed": false, "kept": "champion"}
}
EOF
}
rt_make_rcpt() { # [amend]
  local am=0 s ss n=0
  [ "${1:-}" = amend ] && am=1
  (cd "$FX" && MEANDERS_AMEND=$am MEANDERS_RECEIPT_DIR="$RDIR" \
    MEANDERS_AUTHOR_SESSION="fx-a" \
    tools/hooks/review-receipt.sh init >/dev/null 2>&1) || return 0
  for s in $(cd "$FX" && MEANDERS_AMEND=$am \
    tools/hooks/review-receipt.sh required 2>/dev/null); do
    n=$((n + 1)); ss="fx-r$n"
    [ "$s" = adversarial ] && ss="fx-adv"
    (cd "$FX" && MEANDERS_AMEND=$am MEANDERS_RECEIPT_DIR="$RDIR" \
      tools/hooks/review-receipt.sh record --skill "$s" \
      --verdict PASS --session "$ss" >/dev/null 2>&1) || true
  done
}
rt_append_rcpt() {
  local trl
  rt_make_rcpt
  trl=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
    tools/hooks/review-receipt.sh verify-staged "" 2>/dev/null || true)
  [ -n "$trl" ] && printf '%s\n' "$trl" >> "$MSG"
}
g() {
  local em
  em=$(git -C "$FX" config --local --get user.email 2>/dev/null) \
    || em="dev@fixture.test"
  git -C "$FX" -c user.name="Fixture User" -c user.email="$em" "$@"
}

ready() {
  local ed=${EDIR:-$RT_WORK/ev0}
  mkdir -p "$ed"
  if [ "${1:-}" = "--message" ] && [ -r "${2:-}" ] \
    && tr -d '\r' < "$2" | grep -q '^OpenEvolve: fx-run$' 2>/dev/null; then
    EDIR=$ed; rt_make_ev fx-run
  elif [ "${1:-}" = "--commit" ] && [ -n "${2:-}" ] \
    && g show -s --format=%B "$2" 2>/dev/null | tr -d '\r' \
      | grep -q '^OpenEvolve: fx-run$' 2>/dev/null; then
    EDIR=$ed; rt_make_ev fx-run "$2"
  fi
  OUT=$(cd "$FX" && MEANDERS_EVIDENCE_DIR="$ed" \
    "$FX/$RT_SCRIPT" "$@" 2>&1)
  RC=$?
}
t() { ready --staged; expect "$@"; }
ta() { ready --all; expect "$@"; }
tm() { ready --message "$MSG"; expect "$@"; }
# tc NAME RC RE: commit the staged change without hooks, then --commit.
tc() { g commit -q -F "$MSG"; ready --commit HEAD; expect "$@"; }

trf() { printf '%s' "$FX"/docs/traceability/"$1"-*.md; }
spf() { printf '%s' "$FX"/docs/spec/"$1"-*.md; }
# edt NN SEDEXPR: edit and stage a traceability file. eds: a spec part.
edt() { sed -i "$2" $(trf "$1"); g add -A docs; }
eds() { sed -i "$2" $(spf "$1"); g add -A docs; }
# cell NN ID N VALUE: replace cell N (2 = Requirement ... 6 = Code).
cell() {
  local f
  f=$(trf "$1")
  CELLV=" $4 " awk -F'|' -v OFS='|' -v id=" $2 " -v n="$3" \
    '$2 == id { $(n + 1) = ENVIRON["CELLV"] } { print }' "$f" > "$f.new"
  mv "$f.new" "$f"
  g add -A docs
}
row_code() { # ID VALUE
  local part=${1#REQ-}
  cell "${part%%-*}" "$1" 6 "$2"
}

put() { # PATH MARKER ID...: write a code file with annotations, stage it.
  local p=$1 m=$2
  shift 2
  mkdir -p "$(dirname "$FX/$p")"
  { printf 'body of %s\n' "$(basename "$p")"
    for i in "$@"; do ann "$m" "$i"; done; } > "$FX/$p"
  g add -f "$p"
}
msg() { # SUBJECT [LINE...]
  { printf '%s\n' "$1"; shift
    [ $# -gt 0 ] && printf '\n'
    for l in "$@"; do printf '%s\n' "$l"; done; } > "$MSG"
}
# good BETA-ID: a fully traced change for REQ-01-002 (code, test, row).
good() {
  put src/Beta.java // REQ-01-002
  put src/test/BetaTest.java // REQ-01-002
  row_code REQ-01-002 src/Beta.java
  msg "feat(beta): add queue" "Spec: REQ-01-002" "OpenEvolve: fx-run"
}
pipe_author() { # make ci@pipeline.fixture a pipeline author (committed)
  printf 'ci@pipeline.fixture\n' >> "$FX/tools/hooks/PIPELINE_AUTHORS"
  g add tools/hooks/PIPELINE_AUTHORS
  g commit -q -m "chore: authors"
}
docs_change() { printf 'more\n' > "$FX/docs/note.md"; g add docs/note.md; }
# readya: like ready, but tells the script that the message belongs to an
# amend (the unit tests have no parent process to inspect).
readya() {
  local ed=${EDIR:-$RT_WORK/ev0}
  mkdir -p "$ed"
  if [ "${1:-}" = "--message" ] && [ -r "${2:-}" ] \
    && tr -d '\r' < "$2" | grep -q '^OpenEvolve: fx-run$' 2>/dev/null; then
    EDIR=$ed; rt_make_ev fx-run
  fi
  OUT=$(cd "$FX" && READINESS_AMEND=1 MEANDERS_EVIDENCE_DIR="$ed" \
    "$FX/$RT_SCRIPT" "$@" 2>&1)
  RC=$?
}
tma() { readya --message "$MSG"; expect "$@"; }
sgood() { # a fully traced change in shell files
  put lib/beta.sh '#' REQ-01-002
  put lib/tests/beta.sh '#' REQ-01-002
  row_code REQ-01-002 lib/beta.sh
}
