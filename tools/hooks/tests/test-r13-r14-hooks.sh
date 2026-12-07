#!/usr/bin/env bash
# Tests for R13 (Foresight evidence), R14 (Part 27 SSOT), and ADR-0111/0088
# hook upgrades (300-line classes, zero-skip OpenEvolve, pipeline/*, .kts,
# MEANDERS_AMEND, genuine_revert, and narrowed anti-cheating checks).
# REQ: REQ-23-089 # REQ: REQ-24-001 # REQ: REQ-24-002
# REQ: REQ-23-090 # REQ: REQ-24-008 # REQ: REQ-24-014
# REQ: REQ-23-091
# REQ: REQ-23-092
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/readiness-lib.sh"

REV="Reviews: code,performance,architecture,security,tdd"
REV="${REV},observability,qa,docs,maintainability,jit-tests,adversarial"
DOM="Domain-Reviews: privacy-redaction,aegis-lessons"

mk_ev() { # RUNID MODE EXTRA_JQ
  local rid=$1 mode=$2 jqx=${3:-.} tree
  tree=$(g write-tree)
  mkdir -p "$EDIR/$rid"
  cat <<EOF | jq "$jqx" > "$EDIR/$rid/evidence.json"
{
  "schema_version": 2, "run_id": "$rid", "mode": "$mode",
  "openevolve_version": "1.0", "seed": 42,
  "iterations": 10, "islands": 1, "model_endpoint": "local",
  "tree_hash": "$tree", "tests_passed": true,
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
    "ml-ranking-eval": "PASS", "api-contract": "PASS",
    "container-deploy": "PASS"
  },
  "lessons_checked": ["gate-results-and-issues"],
  "preflight_mutants": [
    {"edge_case": "e1", "expected_mutant": "m1", "test_ref": "t1"}
  ],
  "candidates_evaluated": [{"id": "c1"}, {"id": "c2"}],
  "winning_candidate": "c1",
  "research": [{"source": "doi-1", "clean_room_note": "independent"}],
  "evolution": {
    "islands": 2, "generations": 3, "candidates": 6,
    "baseline": {"metric": 0.70}, "champion": {"metric": 0.75}
  },
  "holdout": {"regressed": false, "kept": "champion"}
}
EOF
}

setup_java() {
  new_fx
  put src/Beta.java // REQ-01-002
  put src/test/BetaTest.java // REQ-01-002
  row_code REQ-01-002 src/Beta.java
}

# --- R13: Foresight OpenEvolve evidence (REQ-23-089) ---
setup_java; mk_ev run-ok ultra
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-ok"
tm "r13 valid Ultra record passes" 0

setup_java
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" \
  "OpenEvolve: skipped (plumbing)"
tm "r13 skipped (plumbing) rejected" 1 'R13 .*forbidden'

setup_java
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: ../evil"
tm "r13 malformed run id rejected" 1 'R13 .*malformed'

setup_java
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: no-file"
tm "r13 missing evidence.json rejected" 1 'R13 .*missing evidence'

setup_java; mk_ev run-dir ultra
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-dir"
OUT=$(cd "$FX" && MEANDERS_EVIDENCE_DIR="$RT_WORK/no-such-ev" \
  "$FX/$RT_SCRIPT" --message "$MSG" 2>&1); RC=$?
expect "r13 missing evidence dir exits 2 fail closed" 2 'E0 .*evidence dir'

setup_java; mk_ev run-stale ultra
printf '// extra\n' >> "$FX/src/Beta.java"; g add src/Beta.java
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-stale"
tm "r13 stale tree_hash rejected" 1 'R13 .*tree_hash'

setup_java; mk_ev run-tf ultra '.tests_passed = false'
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-tf"
tm "r13 tests_passed false rejected" 1 'R13 .*tests_passed'

setup_java; mk_ev run-mut ultra '.surviving_mutants = 1'
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-mut"
tm "r13 surviving mutant rejected" 1 'R13 .*surviving_mutants'

setup_java; mk_ev run-eqbad ultra '.equivalent_mutants = [{"reason":""}]'
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-eqbad"
tm "r13 empty equivalent mutant reason rejected" 1 'R13 .*equivalent'

setup_java; mk_ev run-eqok ultra \
  '.mutants_total = 11 | .equivalent_mutants = [{"id":"m1","reason":"dead"}]'
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-eqok"
tm "r13 documented equivalent mutant accepted" 0

setup_java; mk_ev run-rev ultra 'del(.reviews.security)'
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-rev"
tm "r13 missing claimed review PASS rejected" 1 'R13 .*claimed review'

setup_java; mk_ev run-les ultra '.lessons_checked = []'
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-les"
tm "r13 empty lessons_checked rejected" 1 'R13 .*lessons_checked'

setup_java; mk_ev run-pre ultra '.preflight_mutants = []'
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-pre"
tm "r13 empty preflight_mutants rejected" 1 'R13 .*preflight_mutants'

setup_java; mk_ev run-1c ultra '.candidates_evaluated = [{"id":"c1"}]'
msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-1c"
tm "r13 Ultra fewer than 2 candidates rejected" 1 'R13 .*Mode B'

# Tier-1-safe: hook minimum matches the Part 27 registry default.
reg_min=$(sed -n 's/.*min_candidates` | 24 | \([0-9]*\) |.*/\1/p' \
  "$RT_ROOT/docs/spec/27-configuration-registry.md" | head -1)
hook_min=$(grep -o 'candidates_evaluated | length) < [0-9]*' \
  "$RT_ROOT/tools/hooks/readiness/rules-r13.sh" | grep -o '[0-9]*$')
truth "r13 hook minimum matches part 27 registry default" \
  bash -c '[ "$1" = 2 ] && [ "$1" = "$2" ]' _ "$reg_min" "$hook_min"

# Rows: rid|mode|jqx|marker|want|match|tail; marker gains "-BLOCK-START".
while IFS='|' read -r rid mode jqx marker want match tail; do
  setup_java
  if [ "$marker" != . ]; then
    printf '%s-BLOCK-START\n' "$marker" >> "$FX/src/Beta.java"
    g add src/Beta.java
  fi
  mk_ev "$rid" "$mode" "$jqx"
  msg "feat(b): q" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: $rid"
  [ -n "$match" ] && re="R13 .*$match" || re=
  tm "r13 $tail" "$want" "$re"
done <<'EOF'
s2|ultra|.|.|0||schema_version 2 accepted
std|standard|.|.|1|ultra|Standard mode retired and refused
s1|ultra|.schema_version = 1|.|1|schema_version|schema_version 1 refused
nep|ultra|del(.model_endpoint)|.|1|endpoint|missing model_endpoint refused
evb|standard|.|// EVOLVE|1|ultra|EVOLVE-BLOCK-START with Standard refused
evb|ultra|.|// EVOLVE|0||EVOLVE-BLOCK-START with Ultra accepted
ebb|standard|.|EVOLVE|1|ultra|bare EVOLVE-BLOCK-START with Standard refused
ebb|ultra|.|EVOLVE|0||bare EVOLVE-BLOCK-START with Ultra accepted
EOF

# Mode B (ultra) triggers: algorithmic path and EVOLVE-BLOCK-START.
new_fx
put backend/ranking/Scorer.java // REQ-01-002
put src/test/ScorerTest.java // REQ-01-002
row_code REQ-01-002 backend/ranking/Scorer.java
mk_ev run-algo standard
msg "feat(r): s" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-algo"
tm "r13 algorithmic path with Standard refused" 1 'R13 .*ultra'
mk_ev run-algo ultra
tm "r13 algorithmic path with Ultra accepted" 0
mk_ev run-algo ultra '.holdout.kept = "baseline"'
tm "r13 Mode B keeping baseline accepted" 0
mk_ev run-algo ultra '.holdout.regressed = true'
tm "r13 Mode B holdout regression rejected" 1 'R13 .*holdout'
mk_ev run-algo ultra '.research = []'
tm "r13 Mode B empty research rejected" 1 'R13 .*research'

# Regression: EVOLVE-BLOCK-START in docs or non-algo names stay Ultra;
# does NOT trigger Mode B; directory segment backend/meta/ DOES.
setup_java
printf 'Mentions // EVOLVE-BLOCK-START in docs.\n' >> "$FX/docs/note.md"
g add docs/note.md
mk_ev run-doc-evb ultra
msg "feat(b): doc" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-doc-evb"
tm "r13 EVOLVE-BLOCK-START in docs stays Ultra" 0

new_fx
put backend/storage/BackupMetadata.java // REQ-01-002
put frontend/AcknowledgeButton.tsx // REQ-01-002
put src/test/BackupMetaTest.java // REQ-01-002
row_code REQ-01-002 backend/storage/BackupMetadata.java
mk_ev run-seg-ok ultra
msg "feat(s): m" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-seg-ok"
tm "r13 BackupMetadata and AcknowledgeButton stay Ultra" 0

new_fx
put backend/meta/MetaEngine.java // REQ-01-002
put src/test/MetaEngineTest.java // REQ-01-002
row_code REQ-01-002 backend/meta/MetaEngine.java
mk_ev run-meta-dir standard
msg "feat(m): e" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-meta-dir"
tm "r13 backend/meta/ directory commit with Standard refused" 1 'R13 .*ultra'

setup_java
msg "feat(b): dot" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: ."
tm "r13 single-dot run id rejected" 1 'R13 .*malformed'

setup_java; mk_ev run-dup ultra
msg "feat(b): dup" "$REV" "$DOM" "Spec: REQ-01-002" \
  "OpenEvolve: run-dup" "OpenEvolve: run-dup"
tm "r13 duplicate OpenEvolve trailer rejected" 1 'R13 .*more than one'

# Hook script requires OpenEvolve, while tools/hooks/tests/* does not.
new_fx
put tools/hooks/tests/t1.sh '#' REQ-01-001
row_code REQ-01-001 "src/Alpha.java, tools/hooks/tests/t1.sh"
msg "test(h): t1" "$REV" "$DOM" "Spec: REQ-01-001" "Owner-Approval: ADR-0001"
tm "r13 tools/hooks/tests/* exempt from OpenEvolve" 0

# Pre-0.6.0 commit grandfathered on --commit.
setup_java
msg "feat(b): legacy" "$REV" "$DOM" "Spec: REQ-01-002" \
  "Gates-Passed: commit@0.5.0"
tc "r13 pre-0.6.0 commit grandfathered on --commit" 0

# --- R14: Part 27 SSOT compliance (REQ-23-090) ---
setup_r14() {
  new_fx
  cat > "$FX/docs/spec/27-configuration-registry.md" <<'EOF'
# Configuration registry

Status: Approved by the owner on 2026-12-03
Part: 27

## Configuration registry

| Setting | Owner part | Default | Allowed range | Unit |
|---|---|---|---|---|
| `alpha.window_days` | 1 | 30 | 7 to 90 | days |

## Open questions

Open questions: none.
EOF
  {
    trace_head 27
    row REQ-27-001 "Registry lists alpha setting." "Configuration registry" \
      "Load registry." "Missing key fails." "none yet"
  } > "$FX/docs/traceability/27-configuration-registry.md"
  g add -A docs
}

setup_r14
ta "r14 clean tree passes --all" 0

setup_r14
printf '\nUses `alpha.window_days` (default 30 days).\n' \
  >> "$FX/docs/spec/02-gamma.md"; g add -A docs
ta "r14 restated default outside owner fails" 1 'R14 .*alpha\.window_days.*1'

setup_r14
printf '\nUses `alpha.window_days` (30 days).\n' \
  >> "$FX/docs/spec/02-gamma.md"; g add -A docs
ta "r14 restated numeric unit outside owner fails" 1 'R14 .*alpha\.window_days'

setup_r14
printf '\nUses `alpha.window_days` (part 1).\n' \
  >> "$FX/docs/spec/02-gamma.md"; g add -A docs
ta "r14 citing without value outside owner passes" 0

setup_r14
printf '\nOwns `alpha.window_days` (default 30 days).\n' \
  >> "$FX/docs/spec/01-alpha.md"; g add -A docs
ta "r14 stating default inside owner part passes" 0

setup_r14
printf '\nAdds `ghost.knob` (default 42).\n' \
  >> "$FX/docs/spec/02-gamma.md"; g add -A docs
ta "r14 unregistered setting in spec fails" 1 'R14 .*ghost\.knob'

setup_r14
printf '\nAdds `ghost.flag` (default `off`).\n' \
  >> "$FX/docs/spec/02-gamma.md"; g add -A docs
ta "r14 backticked unregistered default fails" 1 'R14 .*ghost\.flag'

setup_r14
printf '\nAdds `aegis.ghost` (default 42).\n' \
  >> "$FX/docs/spec/02-gamma.md"; g add -A docs
ta "r14 unregistered aegis.* setting fails" 1 'R14 .*aegis\.ghost'

setup_r14
printf '\n```json\n{"note": "`alpha.window_days` (default 30 days)"}\n```\n' \
  >> "$FX/docs/spec/02-gamma.md"
printf '\nMentions `llama.cpp` default 1 and `module.feature` default off.\n' \
  >> "$FX/docs/spec/02-gamma.md"; g add -A docs
ta "r14 code blocks and exempt tokens pass" 0

# --- Hook upgrades (REQ-23-091) ---
# 1. check-staged.sh: 300-line class vs 400-line script.
new_fx
awk 'BEGIN{for(i=1;i<=300;i++) print "// l" i}' > "$FX/src/Ok.java"
g add src/Ok.java
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "h1 300-line java class passes check-staged" 0
printf '// l301\n' >> "$FX/src/Ok.java"; g add src/Ok.java
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "h1 301-line java class fails check-staged" 1 'limit 300'

new_fx
awk 'BEGIN{for(i=1;i<=400;i++) print "# l" i}' > "$FX/tools/s.sh"
g add tools/s.sh
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "h1 400-line shell script passes check-staged" 0
printf '# l401\n' >> "$FX/tools/s.sh"; g add tools/s.sh
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "h1 401-line shell script fails check-staged" 1 'limit 400'

# 2. pipeline/* -> container-deploy and R7 code; .kts -> // REQ: marker.
new_fx
mkdir -p "$FX/pipeline"
printf '// REQ: REQ-01-002\nexport const x = 1;\n' > "$FX/pipeline/ci.ts"
g add pipeline/ci.ts
OUT=$(cd "$FX" && tools/hooks/review-receipt.sh required --domain-only 2>&1)
RC=$?
expect "h2 pipeline/* triggers container-deploy" 0 'container-deploy'
msg "ci: add pipeline"
tm "h2 pipeline/* is R7 code" 1 'R7 .*no Spec trailer'

new_fx
put build.gradle.kts // REQ-01-002
put lib/tests/build.sh '#' REQ-01-002
row_code REQ-01-002 build.gradle.kts
msg "build: kts" "Spec: REQ-01-002"
tm "h2 .kts accepts // REQ: marker" 0

# 3. MEANDERS_AMEND=1 works cleanly in readiness without test-only warning.
new_fx; sgood; msg "feat(b): q" "Spec: REQ-01-002"
g commit -q -F "$MSG"; printf 'more\n' >> "$FX/lib/beta.sh"; g add lib/beta.sh
OUT=$(cd "$FX" && MEANDERS_AMEND=1 MEANDERS_EVIDENCE_DIR="$EDIR" \
  "$FX/$RT_SCRIPT" --message "$MSG" 2>&1); RC=$?
expect "h3 MEANDERS_AMEND=1 passes readiness amend" 0
refute "h3 MEANDERS_AMEND=1 prints no test-only warning" 'warning'

# 4. Forged pipeline Revert rejected at verify-commit too.
new_fx; pipe_author; g config user.email ci@pipeline.fixture
printf 'a\n' > "$FX/docs/note.md"; g add docs/note.md
g commit -q -m "docs: a"; orig=$(g rev-parse HEAD)
printf 'extra\n' > "$FX/docs/sneaky.md"; g add docs/sneaky.md
g commit -q -m "$(printf 'Revert "docs: a"\n\nThis reverts commit %s.\n' \
  "$orig")"
OUT=$(cd "$FX" && tools/hooks/review-receipt.sh verify-commit HEAD 2>&1); RC=$?
expect "h4 forged pipeline revert rejected by verify-commit" 1

# 5. Narrowed anti-cheating checks: unapproved vs approved @SuppressWarnings
# and Thread.sleep in test vs production code.
new_fx
printf '@SuppressWarnings("rawtypes")\nclass A {}\n' > "$FX/src/A.java"
g add src/A.java
OUT=$(cd "$FX" && git diff --cached -U0 -- src/A.java | grep -E '^\+' \
  | grep -Ev '^\+\+\+' | grep -E '@SuppressWarnings' \
  | grep -Ev '//[[:space:]]*(APPROVED:|ADR-[0-9]{4})' || true)
RC=0; [ -n "$OUT" ] && RC=1
expect "h5 unapproved @SuppressWarnings flagged" 1
printf '@SuppressWarnings("rawtypes") // APPROVED: ADR-0069\nclass A {}\n' \
  > "$FX/src/A.java"
g add src/A.java
OUT=$(cd "$FX" && git diff --cached -U0 -- src/A.java | grep -E '^\+' \
  | grep -Ev '^\+\+\+' | grep -E '@SuppressWarnings' \
  | grep -Ev '//[[:space:]]*(APPROVED:|ADR-[0-9]{4})' || true)
RC=0; [ -n "$OUT" ] && RC=1
expect "h5 approved @SuppressWarnings allowed" 0
truth "h5 anti-cheating-tests scopes Thread.sleep to code extensions" \
  grep -qF 'tests/**/*.{java,ts,tsx,php}' "$FX/lefthook.yml"

# 6. ADR-0095 mutation-killing tests: 73-char subject, single-word skipped,
# missing domain review, and 70-family FAM_RE bounds.
new_fx; printf 'x\n' > "$FX/docs/note.md"; g add docs/note.md; rt_make_rcpt
s73="docs(spec): aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
msg "$s73" "$REV" "$DOM"
OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/check-commit-msg.sh "$MSG" 2>&1); RC=$?
expect "h6 73-char subject rejected" 1 'over 72'
msg "docs: ok" "$REV" "Domain-Reviews: privacy-redaction"
OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/check-commit-msg.sh "$MSG" 2>&1); RC=$?
expect "h6 missing domain review rejected" 1 'Domain-Reviews missing'
setup_java; rt_make_rcpt
msg "feat(b): s" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: skipped"
OUT=$(cd "$FX" && MEANDERS_RECEIPT_DIR="$RDIR" \
  tools/hooks/check-commit-msg.sh "$MSG" 2>&1); RC=$?
expect "h6 single-word OpenEvolve skipped rejected" 1 'forbidden'
( . "$FX/tools/hooks/readiness/common.sh"
  printf '%s' "REQ-L30-001" | grep -Eq "^${ID_RE}\$" ) && RC=0 || RC=1
expect "h6 FAM_RE accepts L30" 0
( . "$FX/tools/hooks/readiness/common.sh"
  printf '%s' "REQ-M20-001" | grep -Eq "^${ID_RE}\$" ) && RC=0 || RC=1
expect "h6 FAM_RE accepts M20" 0
( . "$FX/tools/hooks/readiness/common.sh"
  printf '%s' "REQ-L31-001" | grep -Eq "^${ID_RE}\$" ) && RC=0 || RC=1
expect "h6 FAM_RE rejects L31" 1
( . "$FX/tools/hooks/readiness/common.sh"
  printf '%s' "REQ-M21-001" | grep -Eq "^${ID_RE}\$" ) && RC=0 || RC=1
expect "h6 FAM_RE rejects M21" 1

rt_summary "test-r13-r14-hooks"
