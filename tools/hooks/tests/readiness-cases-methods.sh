# Method traceability cases (ADR-0082, part 23 test case 18).
# REQ: REQ-23-081
# REQ: REQ-23-082
# REQ: REQ-23-083
# Sourced by test-readiness.sh.

mfx() {
  new_fx
  mkdir -p "$FX/docs/methods" "$FX/docs/traceability/methods"
  cat > "$FX/docs/methods/M1-guardrails.md" <<'EOF'
# Family M1: guardrails

Status: Approved by the owner on 2026-12-02 (ADR-0029)

## Methods

### M1.1 Hard bounds

Checks bounds.

### M1.2 Step limit

Checks step limit.
EOF
  cat > "$FX/docs/traceability/methods/M1-guardrails.md" <<'EOF'
# Traceability: family M1

Status: Approved with its part (ADR-0082)

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-M1-001 | Bounds ok. | M1.1 Hard bounds | T1. | E1. | none yet |
| REQ-M1-002 | Step clamped. | M1.2 Step limit | T2. | E2. | none yet |
EOF
  g add docs/methods/M1-guardrails.md \
    docs/traceability/methods/M1-guardrails.md
}

mfx; t "ADR-0082 valid method traceability passes" 0

mfx
sed -i 's/REQ-M1-001/REQ-C1-001/' \
  "$FX/docs/traceability/methods/M1-guardrails.md"
g add docs/traceability/methods/M1-guardrails.md
t "ADR-0082 wrong family ID in method file fails R1" 1 'R1 .*malformed ID'

mfx
sed -i 's/M1.1 Hard bounds/Not a heading/' \
  "$FX/docs/traceability/methods/M1-guardrails.md"
g add docs/traceability/methods/M1-guardrails.md
t "ADR-0082 non-heading Section fails R5" 1 'R5 .*Section'

mfx
sed -i 's/REQ-M1-001/REQ-M1-005/' \
  "$FX/docs/traceability/methods/M1-guardrails.md"
g add docs/traceability/methods/M1-guardrails.md
t "ADR-0082 descending ID in method file fails R1" 1 'R1 .*not rising'

mfx
cat > "$FX/docs/methods/M2-tuning.md" <<'EOF'
# Family M2: tuning

Status: Approved by the owner on 2026-12-02 (ADR-0029)

### M2.1 Tuner

Tunes weights.
EOF
cat > "$FX/docs/traceability/methods/M2-tuning.md" <<'EOF'
# Traceability: family M2

Status: Approved with its part (ADR-0082)

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-M1-001 | Dup across families. | M2.1 Tuner | T1. | E1. | none yet |
EOF
g add docs/methods/M2-tuning.md docs/traceability/methods/M2-tuning.md
t "ADR-0082 duplicate ID across families fails R1" 1 'R1 '

mfx
g rm -f -q docs/methods/M1-guardrails.md
t "ADR-0082 missing paired family file fails R5" 1 'R5 '

mfx
sed -i '/REQ-M1-002/d' "$FX/docs/traceability/methods/M1-guardrails.md"
g add docs/traceability/methods/M1-guardrails.md
t "ADR-0082 uncovered method heading fails R5" 1 'R5 .*not covered'

mfx
sed -i 's/Step clamped./Withdrawn: old./' \
  "$FX/docs/traceability/methods/M1-guardrails.md"
g add docs/traceability/methods/M1-guardrails.md
t "ADR-0082 withdrawn row alone does not cover heading" 1 'R5 .*not covered'

mfx
mkdir -p "$FX/src/main/java" "$FX/src/test/java"
printf '// REQ: REQ-M1-001\nclass Guard {}\n' > "$FX/src/main/java/Guard.java"
printf '// REQ: REQ-M1-001\nclass GuardTest {}\n' \
  > "$FX/src/test/java/GuardTest.java"
sed -i 's/none yet/Guard.java/' \
  "$FX/docs/traceability/methods/M1-guardrails.md"
g add src/main/java/Guard.java src/test/java/GuardTest.java \
  docs/traceability/methods/M1-guardrails.md
msg "feat(meta): add guard" "Spec: REQ-M1-001" "GanitEvolve: fx-run"
tm "ADR-0082 citing approved method ID passes R7-R10" 0

sed -i 's/^Status: Approved.*/Status: Draft for owner review/' \
  "$FX/docs/methods/M1-guardrails.md"
g add docs/methods/M1-guardrails.md
tm "ADR-0082 citing draft method file fails R6" 1 'R6 .*not Approved'
