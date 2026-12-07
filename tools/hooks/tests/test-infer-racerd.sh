#!/usr/bin/env bash
# Tests for Meta Infer v1.3.0 (Pulse + RacerD) gate, flock, and pre-push.
# REQ: REQ-15-121
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
tmp=$TMPDIR
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/infer-racerd-test.XXXXXX") || exit 2
hpid=""; hpid2=""
cleanup() {
  [ -n "${hpid:-}" ] && kill "$hpid" 2>/dev/null || true
  [ -n "${hpid2:-}" ] && kill "$hpid2" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM
te_set_fixture_env "$work" || exit 2

find_infer() {
  local c
  for c in /srv/data/meanders/tools/infer-1.3.0/bin/infer \
    "${INFER_HOME:+${INFER_HOME}/bin/infer}" \
    /opt/meanders/infer/bin/infer /opt/infer-v1.3.0/bin/infer; do
    [ -n "$c" ] && [ -f "$c" ] && [ -x "$c" ] && { printf '%s\n' "$c"; return; }
  done
  command -v infer 2>/dev/null || return 1
}
infer_real=$(find_infer) || {
  echo "test-infer-racerd: missing infer binary" >&2
  exit 2
}
hook="$here/../check-infer-racerd.sh"
push_hook="$here/../check-push.sh"
if [ ! -x "$hook" ] || [ ! -x "$push_hook" ]; then
  echo "test-infer-racerd: missing hooks under $here/.." >&2
  exit 2
fi
export MEANDERS_HEAVY_STATE_FILE="$work/no-heavy-state.json"
export MEANDERS_HEAVY_REQUIRE_STATE=0
export MEANDERS_DELL_HEAVY_LOCK="$work/dell-heavy.lock"
pass=0; fail=0

check() { # NAME WANT_RC [REGEX]
  local name=$1 want=$2 pat=${3:-}
  if [ "$RC" -ne "$want" ]; then
    fail=$((fail + 1))
    printf 'FAIL: %s (rc %s, want %s)\n' "$name" "$RC" "$want"
    printf '%s\n' "$OUT" | head -8 | sed 's/^/    /'
    return
  fi
  if [ -n "$pat" ] && ! printf '%s\n' "$OUT" | grep -Eq "$pat"; then
    fail=$((fail + 1))
    printf 'FAIL: %s (missing /%s/)\n' "$name" "$pat"
    printf '%s\n' "$OUT" | head -8 | sed 's/^/    /'
    return
  fi
  pass=$((pass + 1))
}

check_nz() { # NAME [REGEX]
  local name=$1 pat=${2:-}
  if [ "$RC" -eq 0 ]; then
    fail=$((fail + 1))
    printf 'FAIL: %s (rc 0, want non-zero)\n' "$name"
    printf '%s\n' "$OUT" | head -8 | sed 's/^/    /'
    return
  fi
  if [ -n "$pat" ] && ! printf '%s\n' "$OUT" | grep -Eq "$pat"; then
    fail=$((fail + 1))
    printf 'FAIL: %s (missing /%s/)\n' "$name" "$pat"
    printf '%s\n' "$OUT" | head -8 | sed 's/^/    /'
    return
  fi
  pass=$((pass + 1))
}

wait_flag() { # FLAG_FILE PID
  local flag=$1 pid=$2 i=0
  while [ ! -f "$flag" ]; do
    kill -0 "$pid" 2>/dev/null || return 1
    i=$((i + 1))
    [ "$i" -lt 200 ] || return 1
    sleep 0.02
  done
}

write_gradlew() { # DIR MODE(ok|fail|empty|backend|none)
  local gw="$1/gradlew"
  if [ "$2" = "none" ]; then
    rm -f "$gw" "$1/backend/gradlew"
    return
  fi
  if [ "$2" = "backend" ]; then
    rm -f "$gw"; mkdir -p "$1/backend"; gw="$1/backend/gradlew"
  fi
  case "$2" in
    ok|backend)
      cat > "$gw" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "$(dirname "$0")/.gw-args"
echo "INFER_CLASSPATH=."
EOF
      ;;
    fail) printf '#!/usr/bin/env bash\necho "boom" >&2\nexit 1\n' > "$gw" ;;
    empty) printf '#!/usr/bin/env bash\necho "INFER_CLASSPATH="\n' > "$gw" ;;
  esac
  chmod +x "$gw"
}

write_docs() { # DIR
  mkdir -p "$1/docs/spec" "$1/docs/traceability"
  printf '# P1\n\nStatus: Approved\n\n## Rules\n\nOk.\n\n' \
    > "$1/docs/spec/01-x.md"
  printf '## Open questions\n\nOpen questions: none.\n' \
    >> "$1/docs/spec/01-x.md"
  {
    printf '# Trace\n\nStatus: Approved\n\n'
    printf '| ID | Requirement | Section | Test cases | Edge cases | Code |\n'
    printf '|---|---|---|---|---|---|\n'
    printf '| REQ-01-001 | Rule one. | Rules | T1. | E1. | none yet |\n'
  } > "$1/docs/traceability/01-x.md"
}

write_java() { # KIND(clean|race|null|broken) JAVA_DIR
  local kind=$1 dir=$2
  mkdir -p "$dir"
  case "$kind" in
    clean)
      cat > "$dir/Clean.java" <<'EOF'
public record Clean(int count) {
  public synchronized int value() { return count; }
}
EOF
      ;;
    race)
      cat > "$dir/Race.java" <<'EOF'
public class Race {
  private int count;
  public synchronized void inc() { count++; }
  public int get() { return count; }
}
EOF
      ;;
    null)
      cat > "$dir/NullDeref.java" <<'EOF'
public class NullDeref {
  private static String helper() { return null; }
  public int len() { return helper().length(); }
}
EOF
      ;;
    broken) printf 'this is broken java syntax {{{\n' > "$dir/Clean.java" ;;
  esac
}

init_repo() { # DIR
  mkdir -p "$1"
  git -C "$1" init -q -b main
  git -C "$1" config user.name "Fixture User"
  git -C "$1" config user.email "dev@fixture.test"
  write_gradlew "$1" ok
}

make_receipt() { # REPO RDIR VER
  local repo=$1 rdir=$2 ver=$3 s ss trl
  mkdir -p "$rdir"
  (
    cd "$repo" || exit 1
    MEANDERS_RECEIPT_DIR="$rdir" MEANDERS_AUTHOR_SESSION="a1" \
      tools/hooks/review-receipt.sh init >/dev/null
    for s in $(tools/hooks/review-receipt.sh required); do
      ss="r1"; [ "$s" = adversarial ] && ss="r2"
      MEANDERS_RECEIPT_DIR="$rdir" tools/hooks/review-receipt.sh record \
        --skill "$s" --verdict PASS --session "$ss" >/dev/null
    done
  ) || return 1
  trl=$(cd "$repo" && MEANDERS_RECEIPT_DIR="$rdir" \
    tools/hooks/review-receipt.sh verify-staged "")
  printf 'docs: update notes\n\nGates-Passed: commit@%s\n%s\n' "$ver" "$trl"
}

run_push_case() { # TAG JAVA_KIND
  local tag=$1 kind=$2 d="$work/push-$1" ver base_sha new_sha
  init_repo "$d"
  mkdir -p "$d/tools" "$d/.claude" "$d/backend/src/main/java"
  cp -R "$here/.." "$d/tools/hooks"
  cp -R "$here/../../../.claude/skills" "$d/.claude/skills"
  write_docs "$d"
  write_java "$kind" "$d/backend/src/main/java"
  printf 'base\n' > "$d/notes.md"
  git -C "$d" add .
  git -C "$d" commit -q --no-verify -m "docs: init"
  git -C "$d" rev-parse HEAD > "$d/tools/hooks/readiness/BASELINE"
  git -C "$d" add tools/hooks/readiness/BASELINE
  git -C "$d" commit -q --no-verify --amend --no-edit
  base_sha=$(git -C "$d" rev-parse HEAD)
  printf 'change\n' >> "$d/notes.md"
  git -C "$d" add notes.md
  ver=$(grep -vE '^[[:space:]]*(#|$)' "$d/tools/hooks/GATE_VERSION" | tail -1)
  make_receipt "$d" "$work/rcpt-$tag" "$ver" > "$work/msg-$tag"
  git -C "$d" commit -q --no-verify -F "$work/msg-$tag"
  new_sha=$(git -C "$d" rev-parse HEAD)
  OUT=$(printf 'refs/heads/main %s refs/heads/main %s\n' \
    "$new_sha" "$base_sha" | (cd "$d" && MEANDERS_INFER_BIN="$infer_real" \
    tools/hooks/check-push.sh 2>&1))
  RC=$?
}

run_hook() { # DIR INFER_BIN ARGS...
  local d=$1 ibin=$2
  shift 2
  OUT=$(cd "$d" && MEANDERS_INFER_BIN="$ibin" "$hook" "$@" 2>&1)
  RC=$?
}

# 1. Clean Java 25 class (--staged) passes and ignores broken working tree.
R="$work/repo"; J="$R/backend/src/main/java"
init_repo "$R"; write_java clean "$J"
git -C "$R" add gradlew backend/src/main/java/Clean.java
write_java broken "$J"
run_hook "$R" "$infer_real" --staged
check "I01 clean Java 25 --staged passes ignoring broken worktree" 0

# 2. Docs-only staged commit skips fast; Gradle/TOML/properties files trigger.
write_java clean "$J"
git -C "$R" commit -q --no-verify -m "add clean"
mkdir -p "$R/docs" "$R/backend/gradle"
printf 'note\n' > "$R/docs/note.md"; git -C "$R" add docs/note.md
write_gradlew "$R" fail
run_hook "$R" /nonexistent/infer --staged
check "I02 docs-only --staged skips before resolving tools" 0
for gf in backend/build.gradle.kts backend/gradle/libs.versions.toml \
  backend/gradle.properties; do
  printf '// trigger\n' > "$R/$gf"; git -C "$R" add "$gf"
  run_hook "$R" /nonexistent/infer --staged
  check "I02b staged $gf triggers Infer" 1 'infer binary not found'
  git -C "$R" reset -q HEAD -- "$gf"; rm -f "$R/$gf"
done
write_gradlew "$R" ok

# 3. Missing infer, missing gradlew, missing javac, bad gradlew fail closed.
run_hook "$R" /nonexistent/infer --all
check "I03 missing infer binary fails closed" 1 'infer binary not found'
write_gradlew "$R" none
run_hook "$R" "$infer_real" --all
check "I03b missing gradlew fails closed" 1 'missing executable \./gradlew'
write_gradlew "$R" ok
OUT=$(cd "$R" && JAVA_HOME="$work/no-jdk" MEANDERS_INFER_BIN="$infer_real" \
  "$hook" --all 2>&1); RC=$?
check "I03c missing javac under JAVA_HOME fails closed" 1 \
  'javac binary not found'
write_gradlew "$R" fail
run_hook "$R" "$infer_real" --all
check "I04 failed gradlew fails closed" 1 'printInferCompileClasspath failed'
write_gradlew "$R" empty
run_hook "$R" "$infer_real" --all
check "I05 empty INFER_CLASSPATH fails closed" 1 'empty INFER_CLASSPATH'
write_gradlew "$R" ok

# 4. Default no-args mode (buildspec.yml path) and INFER_HOME precedence.
run_hook "$R" "$infer_real"
check "I05b default no-args mode passes on clean Java" 0
mkdir -p "$work/ih/bin"
printf '#!/usr/bin/env bash\nprintf "ih\\n" > "%s/ih.ran"\nexit 0\n' "$work" \
  > "$work/ih/bin/infer"
chmod +x "$work/ih/bin/infer"
OUT=$(cd "$R" && env -u MEANDERS_INFER_BIN INFER_HOME="$work/ih" \
  "$hook" --all 2>&1); RC=$?
check "I05c INFER_HOME takes precedence when MEANDERS_INFER_BIN unset" 0
if [ -f "$work/ih.ran" ]; then pass=$((pass + 1))
else fail=$((fail + 1)); printf 'FAIL: I05c INFER_HOME binary did not run\n'; fi
OUT=$(cd "$R" && env -u MEANDERS_INFER_BIN INFER_HOME="$work/no-infer" \
  "$hook" --all 2>&1); RC=$?
check "I05d invalid INFER_HOME fails closed" 1 \
  'infer binary not found under INFER_HOME'

# 5. Seeded RacerD race (--staged) and Pulse null deref (--all / no-args).
git -C "$R" rm -q backend/src/main/java/Clean.java
write_java race "$J"; git -C "$R" add backend/src/main/java/Race.java
run_hook "$R" "$infer_real" --staged
check_nz "I06 seeded RacerD race --staged fails" 'THREAD_SAFETY_VIOLATION'
git -C "$R" rm -qf backend/src/main/java/Race.java; rm -f "$J/Race.java"
write_java null "$J"; git -C "$R" add backend/src/main/java/NullDeref.java
run_hook "$R" "$infer_real" --all
check_nz "I07 seeded Pulse null deref --all fails" 'NULLPTR_DEREFERENCE'
run_hook "$R" "$infer_real"
check_nz "I07b default no-args mode fails on Pulse null deref" \
  'NULLPTR_DEREFERENCE'

# 6. --all with zero Java files exits 0; invalid CLI flags exit 2.
git -C "$R" rm -qf backend/src/main/java/NullDeref.java; rm -rf "$R/backend"
run_hook "$R" /nonexistent/infer --all
check "I08 --all with zero Java files exits 0" 0
run_hook "$R" "$infer_real" --bogus
check "I09 invalid CLI flag exits 2" 2 'usage:'
run_hook "$R" "$infer_real" --staged --all
check "I10 duplicate mode flags exit 2" 2 'usage:'

# 7. check-push.sh integration: clean Java passes, RacerD race blocks.
run_push_case clean clean
check "I11 check-push.sh passes with clean Java file" 0
run_push_case race race
check "I12 check-push.sh blocks on RacerD race" 1 \
  'Meta Infer Pulse/RacerD check failed'

# 8. Dell heavy lock serialization, lock-held bypass, CI bypass, backend/gradlew
LR="$work/lock-repo"; LJ="$LR/backend/src/main/java"
init_repo "$LR"; write_gradlew "$LR" backend; write_java clean "$LJ"
STUB_INF="$work/stub-infer.sh"; LOG_F="$work/lock-order.log"
printf '#!/usr/bin/env bash\nprintf "ran\\n" >> "%s"\nexit 0\n' "$LOG_F" \
  > "$STUB_INF"
chmod +x "$STUB_INF"; LK="$work/ser.lock"; : > "$LOG_F"
(
  flock -x 9
  printf 'held\n' > "$work/held.flag"
  sleep 0.4
  printf 'released\n' >> "$LOG_F"
) 9>"$LK" &
hpid=$!
wait_flag "$work/held.flag" "$hpid" || { fail=$((fail + 1)); }
OUT=$(cd "$LR" && env -u MEANDERS_DELL_HEAVY_LOCK_HELD -u MEANDERS_CI \
  -u CI -u GITHUB_ACTIONS -u CODEBUILD_BUILD_ID \
  MEANDERS_DELL_HEAVY_LOCK="$LK" MEANDERS_INFER_BIN="$STUB_INF" \
  "$hook" --all 2>&1); RC=$?
wait "$hpid"; hpid=""
check "I13a serialized under dell-heavy-test.lock and backend/gradlew" 0
ord=$(tr '\n' ',' < "$LOG_F")
if [ "$ord" = "released,ran," ]; then pass=$((pass + 1))
else fail=$((fail + 1)); printf 'FAIL: I13b lock order (%s)\n' "$ord"; fi
if grep -q -- '--no-daemon' "$LR/backend/.gw-args"; then pass=$((pass + 1))
else fail=$((fail + 1)); printf 'FAIL: I13c missing --no-daemon\n'; fi

(
  flock -x 9 || exit 1
  printf 'held2\n' > "$work/held2.flag"
  i=0
  while [ -d "$work" ] && [ ! -f "$work/done2.flag" ] && [ "$i" -lt 400 ]; do
    sleep 0.05; i=$((i + 1))
  done
) 9>"$LK" &
hpid2=$!
wait_flag "$work/held2.flag" "$hpid2" || { fail=$((fail + 1)); }
OUT=$(cd "$LR" && timeout 5 env -u MEANDERS_CI -u CI -u GITHUB_ACTIONS \
  -u CODEBUILD_BUILD_ID MEANDERS_DELL_HEAVY_LOCK_HELD=1 \
  MEANDERS_DELL_HEAVY_LOCK="$LK" MEANDERS_INFER_BIN="$STUB_INF" \
  "$hook" --all 2>&1); RC=$?
check "I13d MEANDERS_DELL_HEAVY_LOCK_HELD=1 bypasses held lock" 0
for kv in MEANDERS_CI=1 GITHUB_ACTIONS=true CI=true CI=1 \
  CODEBUILD_BUILD_ID=cb-test-1; do
  OUT=$(cd "$LR" && timeout 5 env -u MEANDERS_DELL_HEAVY_LOCK_HELD \
    -u MEANDERS_CI -u CI -u GITHUB_ACTIONS -u CODEBUILD_BUILD_ID "$kv" \
    MEANDERS_DELL_HEAVY_LOCK="$LK" MEANDERS_INFER_BIN="$STUB_INF" \
    "$hook" --all 2>&1); RC=$?
  check "I13e ${kv} bypasses held lock" 0
done
if kill -0 "$hpid2" 2>/dev/null; then pass=$((pass + 1))
else fail=$((fail + 1)); printf 'FAIL: I13f lock holder exited early\n'; fi
printf 'done\n' > "$work/done2.flag"
wait "$hpid2"; hpid2=""

# 9. Verify lefthook.yml infer-racerd glob matches direct & nested backend files
lh_yml="$here/../../../lefthook.yml"
if grep -qE 'glob:.*backend/\*\.\{.*kts.*backend/\*\*/\*\.\{' "$lh_yml"; then
  pass=$((pass + 1))
else
  fail=$((fail + 1))
  printf 'FAIL: I14 lefthook.yml glob misses direct backend files\n'
fi

printf 'test-infer-racerd: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
