#!/usr/bin/env bash
# Tests for ADR-0097 hook hardening (Gaps 233-234, REQ-23-093):
# clean-room CI R13 mode, compose/contracts/libs.versions.toml coverage,
# docs/methods R14 checks, pipeline/*.ts 400-line cap, container tmpfs.
# REQ: REQ-23-085
# REQ: REQ-23-089
# REQ: REQ-23-090
# REQ: REQ-23-091
# REQ: REQ-23-093
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/readiness-lib.sh"

REV="Reviews: code,performance,architecture,security,tdd"
REV="${REV},observability,qa,docs,maintainability,jit-tests,adversarial"
DOM="Domain-Reviews: privacy-redaction,aegis-lessons"

setup_java() {
  new_fx
  put src/Beta.java // REQ-01-002
  put src/test/BetaTest.java // REQ-01-002
  row_code REQ-01-002 src/Beta.java
}

# 1. Clean-room CI R13 mode (Gap 233): --ci / MEANDERS_CI=1 on --commit only.
setup_java
msg "feat(b): ci ok" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-ci-1"
g commit -q -F "$MSG"
OUT=$(cd "$FX" && MEANDERS_EVIDENCE_DIR="$RT_WORK/no-ev-dir" \
  "$FX/$RT_SCRIPT" --ci --commit HEAD 2>&1); RC=$?
expect "ci1 --ci --commit passes without local evidence dir" 0

OUT=$(cd "$FX" && MEANDERS_EVIDENCE_DIR="$RT_WORK/no-ev-dir" \
  "$FX/$RT_SCRIPT" --commit HEAD --ci 2>&1); RC=$?
expect "ci1 --commit HEAD --ci passes without local evidence dir" 0

OUT=$(cd "$FX" && MEANDERS_CI=1 MEANDERS_EVIDENCE_DIR="$RT_WORK/no-ev-dir" \
  "$FX/$RT_SCRIPT" --commit HEAD 2>&1); RC=$?
expect "ci1 MEANDERS_CI=1 --commit passes without local dir" 0

setup_java
msg "feat(b): ci skip" "$REV" "$DOM" "Spec: REQ-01-002" \
  "OpenEvolve: skipped (plumbing)"
g commit -q -F "$MSG"
OUT=$(cd "$FX" && MEANDERS_CI=1 MEANDERS_EVIDENCE_DIR="$RT_WORK/no-ev-dir" \
  "$FX/$RT_SCRIPT" --commit HEAD 2>&1); RC=$?
expect "ci1 MEANDERS_CI=1 still rejects skipped (plumbing)" 1 'R13 .*forbidden'

setup_java
msg "feat(b): ci bad" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: ../bad"
g commit -q -F "$MSG"
OUT=$(cd "$FX" && MEANDERS_CI=1 MEANDERS_EVIDENCE_DIR="$RT_WORK/no-ev-dir" \
  "$FX/$RT_SCRIPT" --commit HEAD 2>&1); RC=$?
expect "ci1 MEANDERS_CI=1 still rejects malformed run id" 1 'R13 .*malformed'

setup_java
msg "feat(b): no bypass" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-x"
OUT=$(cd "$FX" && MEANDERS_CI=1 MEANDERS_EVIDENCE_DIR="$RT_WORK/no-ev-dir" \
  "$FX/$RT_SCRIPT" --message "$MSG" 2>&1); RC=$?
expect "ci1 MEANDERS_CI=1 NEVER bypasses --message mode" 2 'E0 .*evidence dir'

OUT=$(cd "$FX" && "$FX/$RT_SCRIPT" --ci --message "$MSG" 2>&1); RC=$?
expect "ci1 --ci --message exits 2 usage error" 2 'usage:'

# 2. compose/*, contracts/*, *libs.versions.toml in R7/R8 and review-receipt.
new_fx
put compose/app.yml '#' REQ-01-002
OUT=$(cd "$FX" && tools/hooks/review-receipt.sh required --domain-only 2>&1)
RC=$?
expect "g234 compose/* triggers container-deploy" 0 'container-deploy'
msg "chore(c): add compose"
tm "g234 compose/* is R7 code" 1 'R7 .*no Spec trailer'
put lib/tests/compose.sh '#' REQ-01-002
row_code REQ-01-002 compose/app.yml
msg "chore(c): add compose" "Spec: REQ-01-002"
tm "g234 compose/*.yml passes R8 with # marker" 0

new_fx
put contracts/api.yaml '#' REQ-01-002
OUT=$(cd "$FX" && tools/hooks/review-receipt.sh required --domain-only 2>&1)
RC=$?
expect "g234 contracts/* triggers api-contract" 0 'api-contract'
msg "chore(c): add contract"
tm "g234 contracts/* is R7 code" 1 'R7 .*no Spec trailer'
put lib/tests/api.sh '#' REQ-01-002
row_code REQ-01-002 contracts/api.yaml
msg "chore(c): add contract" "Spec: REQ-01-002"
tm "g234 contracts/*.yaml passes R8 with # marker" 0

new_fx
put libs.versions.toml '#' REQ-01-002
OUT=$(cd "$FX" && tools/hooks/review-receipt.sh required --domain-only 2>&1)
RC=$?
expect "g234 root libs.versions.toml triggers supply-chain-license" 0 \
  'supply-chain-license'
msg "build(d): pin deps"
tm "g234 libs.versions.toml is R7 code" 1 'R7 .*no Spec trailer'
put lib/tests/deps.sh '#' REQ-01-002
row_code REQ-01-002 libs.versions.toml
msg "build(d): pin deps" "Spec: REQ-01-002"
tm "g234 *.toml passes R8 with # marker" 0
printf '[versions]\nfoo = "1"\n' > "$FX/libs.versions.toml"
g add libs.versions.toml
tm "g234 *.toml missing # REQ: fails R8" 1 'R8 .*no annotation'

# 3. check-staged.sh: pipeline/*.ts 400 lines and container tmpfs exemption.
new_fx
mkdir -p "$FX/pipeline" "$FX/frontend"
awk 'BEGIN{for(i=1;i<=350;i++) print "// l" i}' > "$FX/pipeline/ci.ts"
g add pipeline/ci.ts
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "g234 350-line pipeline/*.ts passes check-staged" 0
awk 'BEGIN{for(i=1;i<=401;i++) print "// l" i}' > "$FX/pipeline/ci.ts"
g add pipeline/ci.ts
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "g234 401-line pipeline/*.ts fails check-staged" 1 'limit 400'
rm -f "$FX/pipeline/ci.ts"; g rm -q pipeline/ci.ts
awk 'BEGIN{for(i=1;i<=301;i++) print "// l" i}' > "$FX/frontend/App.ts"
g add frontend/App.ts
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "g234 301-line non-pipeline *.ts fails at limit 300" 1 'limit 300'

new_fx
mkdir -p "$FX/compose"
tk="TMP"; tk="${tk}DIR"
gk="GRADLE_USER"; gk="${gk}_HOME"
printf 'services:\n  app:\n    environment:\n      - "%s=/tmp"\n' "$tk" \
  > "$FX/compose/base.yml"
g add compose/base.yml
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "g234 quoted container tmpfs temp dir allowed in compose/*.yml" 0

printf '      - %s=/tmp\n' "$gk" >> "$FX/compose/base.yml"
g add compose/base.yml
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "g234 gradle cache=/tmp still fails in compose/*.yml" 1 'OS drive'

new_fx
printf 'FROM scratch\nENV %s=/tmp %s=/tmp/g\n' "$tk" "$gk" > "$FX/Dockerfile"
g add Dockerfile
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "g234 Dockerfile multi-var line with gradle cache fails" 1 'OS drive'

new_fx
mkdir -p "$FX/tools"
printf '#!/usr/bin/env bash\n%s=/tmp\n' "$tk" > "$FX/tools/build-dockerfile.sh"
g add tools/build-dockerfile.sh
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "g234 tools/build-dockerfile.sh is NOT exempted" 1 'OS drive'

new_fx
mkdir -p "$FX/compose" "$FX/tools"
printf 'environment:\n  - %s=/tmp\n' "$tk" > "$FX/compose/ok.yml"
printf '#!/usr/bin/env bash\n%s=/tmp\n' "$tk" > "$FX/tools/bad.sh"
g add compose/ok.yml tools/bad.sh
OUT=$(cd "$FX" && tools/hooks/check-staged.sh 2>&1); RC=$?
expect "g234 temp dir in tools/*.sh still fails alongside compose" 1 \
  'OS drive'

# 4. R14 on docs/methods/: Part 27 restatement and duplicate method defaults.
setup_r14_spec() {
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
}
setup_r14_meth() {
  new_fx
  setup_r14_spec
  mkdir -p "$FX/docs/methods" "$FX/docs/traceability/methods"
  cat > "$FX/docs/methods/C1-one.md" <<'EOF'
# Family C1: one

Status: Approved

### C1.1 First method

* **Settings:** `c1.knob` (default 5, limits 1 to 10).
EOF
  cat > "$FX/docs/methods/C2-two.md" <<'EOF'
# Family C2: two

Status: Approved

### C2.1 Second method

* **Settings:** uses `c1.knob` (owned by C1), `alpha.window_days` (part 1).
EOF
  g add -A docs
}

setup_r14_meth
ta "g234 docs/methods clean citation passes R14" 0

setup_r14_meth
printf '\n* Restates `alpha.window_days` (default 30 days).\n' \
  >> "$FX/docs/methods/C2-two.md"; g add -A docs
ta "g234 docs/methods restating Part 27 default fails R14" 1 \
  'R14 .*alpha\.window_days.*1'

setup_r14_meth
printf '\n* Duplicates `c1.knob` (default 5, limits 1 to 10).\n' \
  >> "$FX/docs/methods/C2-two.md"; g add -A docs
ta "g234 docs/methods duplicating method default fails R14" 1 \
  'R14 .*c1\.knob.*duplicated'

# 5. ADR-0098: 90 percent mutation score bar in R13 and mutate-hooks.sh.
mk_ev90() { # RUNID EXTRA_JQ
  local rid=$1 jqx=${2:-.} tree
  tree=$(g write-tree)
  mkdir -p "$EDIR/$rid"
  cat <<EOF | jq "$jqx" > "$EDIR/$rid/evidence.json"
{
  "schema_version": 2, "run_id": "$rid", "mode": "ultra",
  "openevolve_version": "1.0", "seed": 42,
  "iterations": 100, "islands": 2, "model_endpoint": "local",
  "tree_hash": "$tree",
  "tests_passed": true,
  "mutants_total": 20,
  "mutants_killed": 18,
  "surviving_mutants": 2,
  "mutation_score_pct": 90,
  "equivalent_mutants": [],
  "reviews": {
    "code": "PASS", "performance": "PASS", "architecture": "PASS",
    "security": "PASS", "tdd": "PASS", "observability": "PASS",
    "qa": "PASS", "docs": "PASS", "maintainability": "PASS",
    "jit-tests": "PASS", "adversarial": "PASS",
    "privacy-redaction": "PASS", "aegis-lessons": "PASS"
  },
  "lessons_checked": ["gate-results-and-issues"],
  "preflight_mutants": [
    {"edge_case": "e1", "expected_mutant": "m1", "test_ref": "t1"}
  ],
  "candidates_evaluated": [{"id": "c1"}, {"id": "c2"}],
  "winning_candidate": "c1",
  "research": [{"source": "doi-1", "clean_room_note": "independent"}],
  "evolution": {
    "islands": 2, "generations": 5, "candidates": 12,
    "baseline": {"metric": 0.70}, "champion": {"metric": 0.75}
  },
  "holdout": {"regressed": false, "kept": "champion"}
}
EOF
}

setup_java; mk_ev90 run-90
msg "feat(b): 90" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-90"
tm "m90 18/20 (90%) mutation score passes R13" 0

setup_java
mk_ev90 run-90eq '.mutants_total=21 | .equivalent_mutants=[{"reason":"eq"}]'
msg "feat(b): eq" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-90eq"
tm "m90 18/20 non-equiv (1 equiv of 21) passes R13" 0

setup_java
q89='.mutants_total=100 | .mutants_killed=89 | .surviving_mutants=11'
q89="${q89} | .mutation_score_pct=89"
mk_ev90 run-89 "$q89"
msg "feat(b): 89" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-89"
tm "m90 89/100 (89%) mutation score fails R13" 1 'R13 .*90 percent'

setup_java
qf1='.mutants_killed=17 | .surviving_mutants=3 | .mutation_score_pct=95'
mk_ev90 run-forge "$qf1"
msg "feat(b): f1" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-forge"
tm "m90 forged 95% on 17/20 fails R13" 1 'R13 .*90 percent'

setup_java
mk_ev90 run-forge2 '.mutation_score_pct=99'
msg "feat(b): f2" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-forge2"
tm "m90 inconsistent mutation_score_pct (99 vs 18/20) fails R13" 1 \
  'R13 .*inconsistent'

setup_java
mk_ev90 run-sum '.surviving_mutants=1'
msg "feat(b): s1" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-sum"
tm "m90 killed+surviving != non_equiv fails R13" 1 'R13 .*non-equivalent'

setup_java
qn0='.mutants_total=1 | .mutants_killed=0 | .surviving_mutants=0'
qn0="${qn0} | .mutation_score_pct=100"
qn0="${qn0} | .equivalent_mutants=[{\"reason\":\"eq\"}]"
mk_ev90 run-ne0 "$qn0"
msg "feat(b): ne0" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-ne0"
tm "m90 non_equiv==0 with mutants_total>0 fails R13" 1 'R13 .*non-equivalent'

setup_java
qz0='.mutants_total=0 | .mutants_killed=0 | .surviving_mutants=0'
qz0="${qz0} | .mutation_score_pct=100"
qz0="${qz0} | .preflight_mutants=[{\"edge_case\":\"c\","
qz0="${qz0}\"reason_no_mutant\":\"constants\"}]"
mk_ev90 run-z0 "$qz0"
msg "feat(b): z0" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-z0"
tm "m90 mutants_total==0 with reason_no_mutant passes R13" 0

setup_java
qzb='.mutants_total=0 | .mutants_killed=0 | .surviving_mutants=0'
qzb="${qzb} | .mutation_score_pct=100"
mk_ev90 run-zbad "$qzb"
msg "feat(b): zb" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-zbad"
tm "m90 mutants_total==0 without reason_no_mutant fails R13" 1 \
  'R13 .*reason_no_mutant'

setup_java
ql0='del(.mutants_total,.mutants_killed,.mutation_score_pct)'
ql0="${ql0} | .surviving_mutants=0"
mk_ev90 run-nomt "$ql0"
msg "feat(b): no08" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-nomt"
tm "m90 omitting mutants_total fails on 0.8.0 --message" 1 'R13 .*integers'

setup_java
qp1='del(.mutants_total,.mutants_killed) | .surviving_mutants=0'
qp1="${qp1} | .mutation_score_pct=50"
mk_ev90 run-part "$qp1"
msg "feat(b): p1" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-part" \
  "Gates-Passed: commit@0.7.0"
tc "m90 partial fields bypass rejected even on 0.7.0 --commit" 1 \
  'R13 .*integers'

setup_java
mk_ev90 run-leg7 "$ql0"
msg "feat(b): leg7" "$REV" "$DOM" "Spec: REQ-01-002" "OpenEvolve: run-leg7" \
  "Gates-Passed: commit@0.7.0"
tc "m90 historical 0.7.0 surviving_mutants=0 passes --commit" 0

rt_summary "test-gate-080-hooks"
