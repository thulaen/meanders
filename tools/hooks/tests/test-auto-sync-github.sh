#!/usr/bin/env bash
# Tests for tools/hooks/auto-sync-github.sh (ADR-0104, ADR-0106).
# REQ: REQ-17-068
# REQ: REQ-20-029
# REQ: REQ-23-095
# REQ: REQ-23-097
# REQ: REQ-23-099
# REQ: REQ-23-100
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
hooks_dir=$(cd "$here/.." && pwd)
tmp=$TMPDIR
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/auto-sync-test.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
unset CI GITHUB_ACTIONS CODEBUILD_BUILD_ID

sf="$work/status.json"
export MEANDERS_HEAVY_STATE_FILE="$sf" MEANDERS_HEAVY_REQUIRE_STATE=0
rt_bin=${RT_BIN:-/srv/data/meanders/tools/node_modules/.bin}
pass=0; fail=0

chk() {
  local name=$1 want=$2 pat=${3:-}
  if [ "$RC" -ne "$want" ]; then
    fail=$((fail + 1))
    printf 'FAIL: %s (rc %s, want %s)\n' "$name" "$RC" "$want"
    printf '%s\n' "$OUT" | head -5 | sed 's/^/    /'
    return
  fi
  if [ -n "$pat" ] && ! printf '%s\n' "$OUT" | grep -Eq "$pat"; then
    fail=$((fail + 1))
    printf 'FAIL: %s (missing /%s/)\n' "$name" "$pat"
    printf '%s\n' "$OUT" | head -5 | sed 's/^/    /'
    return
  fi
  pass=$((pass + 1))
}
truth() {
  local name=$1; shift
  if "$@"; then pass=$((pass + 1)); else
    fail=$((fail + 1)); printf 'FAIL: %s\n' "$name"
  fi
}
write_heavy() {
  cat > "$sf" <<EOF
{"schema_version":1,"status":"$1","run_id":"heavy-01",
 "updated_at":"2026-12-04T05:00:00Z","open_faults":0,
 "unreviewed_findings":0,"fault_ids":[],"owner_override":null}
EOF
}
mk_repo() {
  local r="$work/$1" rem="$work/$1.git"
  git init -q --bare -b main "$rem"; git init -q -b main "$r"
  mkdir -p "$r/.git/info" "$r/.git/hooks" "$r/tools/hooks"
  git -C "$r" config user.name "Fixture User"
  git -C "$r" config user.email "dev@fixture.test"
  cp "$hooks_dir/auto-sync-github.sh" "$hooks_dir/check-heavy-gate.sh" \
    "$r/tools/hooks/"
  printf 'backend/\n*.log\ntools/hooks/check-infer-racerd.sh\nmsg.txt\n' \
    >> "$r/.git/info/exclude"
  printf 'init\n' > "$r/README.md"
  git -C "$r" add README.md tools/hooks
  git -C "$r" -c user.name="Fixture User" -c user.email="dev@fixture.test" \
    commit -q --no-verify -m "chore: init"
  git -C "$r" remote add origin "$rem"
  git -C "$r" push -q origin main
}
add_commit() {
  local r=$1 f=$2 msg=${3:-"feat: change"}
  printf 'line %s\n' "$RANDOM" >> "$r/$f"
  git -C "$r" add "$f"
  git -C "$r" -c user.name="Fixture User" -c user.email="dev@fixture.test" \
    commit -q --no-verify -m "$msg"
}
rsha() {
  git -C "$1" rev-parse -q --verify "${2:-refs/heads/main}" 2>/dev/null || true
}
lsha() {
  git -C "$1" rev-parse -q --verify "${2:-HEAD}" 2>/dev/null || true
}
run_sync() {
  local r=$1; shift
  OUT=$(cd "$r" && tools/hooks/auto-sync-github.sh "$@" 2>&1); RC=$?
}
env_sync() {
  local r=$1 ev=$2; shift 2
  OUT=$(cd "$r" && env "$ev" tools/hooks/auto-sync-github.sh "$@" 2>&1); RC=$?
}
chk_r3() {
  local n=$1 w=$2 p=$3; shift 3
  run_sync "$work/r3" "$@"; chk "$n" "$w" "$p"
}
mk_gradlew() {
  mkdir -p "$1/backend"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s/gradle.log"\n' "$1" \
    > "$1/backend/gradlew"
  chmod +x "$1/backend/gradlew"
}
mk_ir() {
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s/ir.log"\nexit %s\n' \
    "$1" "$2" > "$1/tools/hooks/check-infer-racerd.sh"
  chmod +x "$1/tools/hooks/check-infer-racerd.sh"
}
mk_gh() {
  local log=$1 vrc=${2:-1} p="$work/stub-gh.sh"
  cat > "$p" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$log"
if [ "\${1:-}" = "release" ] && [ "\${2:-}" = "view" ]; then exit $vrc; fi
exit 0
EOF
  chmod +x "$p"
}
mk_lh_repo() {
  local r="$work/r2" rem="$work/r2.git"
  git init -q --bare -b main "$rem"; git init -q -b main "$r"
  mkdir -p "$r/.git/info" "$r/.git/hooks" "$r/tools/hooks" "$r/.claude" \
    "$r/docs/spec" "$r/docs/traceability"
  git -C "$r" config user.name "Fixture User"
  git -C "$r" config user.email "dev@fixture.test"
  cp "$hooks_dir"/check-*.sh "$hooks_dir/auto-sync-github.sh" \
    "$hooks_dir/review-receipt.sh" "$hooks_dir/receipt-helpers.sh" \
    "$hooks_dir/GATE_VERSION" "$hooks_dir/PIPELINE_AUTHORS" "$r/tools/hooks/"
  cp -R "$hooks_dir/readiness" "$r/tools/hooks/"
  cp -R "$root/.claude/skills" "$r/.claude/skills"
  printf '# P1\n\nStatus: Approved\n\n## Rules\n\nOk.\n\n' \
    > "$r/docs/spec/01-x.md"
  printf '## Open questions\n\nOpen questions: none.\n' \
    >> "$r/docs/spec/01-x.md"
  {
    printf '# T\n\nStatus: Approved\n\n'
    printf '| ID | Requirement | Section | Test cases | Edge cases | Code |\n'
    printf '|---|---|---|---|---|---|\n'
    printf '| REQ-01-001 | Rule one. | Rules | T1. | E1. | none yet |\n'
  } > "$r/docs/traceability/01-x.md"
  awk '/^    (hook-tests|readiness-tests):/ { skip = 1; next }
    skip && /^      / { next }
    { skip = 0; print }' "$root/lefthook.yml" > "$r/lefthook.yml"
  printf 'tools/hooks/readiness/BASELINE\nmsg.txt\n' >> "$r/.git/info/exclude"
  git -C "$r" add -A
  git -C "$r" -c user.name="Fixture User" -c user.email="dev@fixture.test" \
    commit -q --no-verify -m "chore: init"
  git -C "$r" rev-parse HEAD > "$r/tools/hooks/readiness/BASELINE"
  git -C "$r" remote add origin "$rem"
  git -C "$r" push -q --no-verify origin main
  (cd "$r" && PATH="$rt_bin:$PATH" lefthook install >/dev/null 2>&1)
}
lh_commit() {
  local r=$1 f=$2 subj=$3 rdir=$4 async=${5:-1} s ss req_skills rev
  printf 'note %s\n' "$RANDOM" > "$r/$f"; git -C "$r" add "$f"
  (cd "$r" && MEANDERS_RECEIPT_DIR="$rdir" MEANDERS_AUTHOR_SESSION="a1" \
    tools/hooks/review-receipt.sh init >/dev/null 2>&1)
  req_skills=$(cd "$r" && tools/hooks/review-receipt.sh required)
  for s in $req_skills; do
    ss="r1"; [ "$s" = adversarial ] && ss="r2"
    (cd "$r" && MEANDERS_RECEIPT_DIR="$rdir" \
      tools/hooks/review-receipt.sh record --skill "$s" \
      --verdict PASS --session "$ss" >/dev/null 2>&1)
  done
  rev="Reviews: code,performance,architecture,security,tdd"
  rev="${rev},observability,qa,docs,maintainability"
  if printf '%s\n' "$req_skills" | grep -qx 'jit-tests'; then
    rev="${rev},jit-tests"
  fi
  rev="${rev},adversarial"
  printf '%s\n\n%s\nDomain-Reviews: privacy-redaction,aegis-lessons\n' \
    "$subj" "$rev" > "$r/msg.txt"
  OUT=$(cd "$r" && PATH="$rt_bin:$PATH" MEANDERS_AUTO_SYNC="$async" \
    MEANDERS_RECEIPT_DIR="$rdir" git -c user.name="Fixture User" \
    -c user.email="dev@fixture.test" commit -q -F "$r/msg.txt" 2>&1); RC=$?
}

# 1. Happy path post-commit + heavy-gate block in post-commit mode.
write_heavy PASS; mk_repo r1; mk_gradlew "$work/r1"
add_commit "$work/r1" a.txt "feat: one"
git -C "$work/r1" tag -a v0.1.0 -m "rel"
run_sync "$work/r1"; chk "A01 post-commit happy path exits 0" 0
truth "A01 origin/main matches HEAD" \
  test "$(rsha "$work/r1.git")" = "$(lsha "$work/r1")"
truth "A01 annotated tag pushed via --follow-tags" \
  test "$(rsha "$work/r1.git" refs/tags/v0.1.0)" \
    = "$(lsha "$work/r1" refs/tags/v0.1.0)"
truth "A01 gradlew invoked with -p ... --stop" \
  grep -qE -- "-p $work/r1/backend --stop" "$work/r1/gradle.log"
rem1_ok=$(rsha "$work/r1.git"); add_commit "$work/r1" a2.txt "feat: blocked"
write_heavy FAIL; run_sync "$work/r1"
chk "A01b post-commit blocks on FAIL heavy gate" 1 'heavy gate blocked'
truth "A01b remote untouched" test "$(rsha "$work/r1.git")" = "$rem1_ok"
write_heavy PASS

# 2. Real lefthook install + git commit post-commit trigger.
if [ ! -x "$rt_bin/lefthook" ]; then
  fail=$((fail + 1)); printf 'FAIL: A02 lefthook missing at %s\n' "$rt_bin"
else
  mkdir -p "$work/rcpt2"; mk_lh_repo
  lh_commit "$work/r2" n1.txt "docs: sync one" "$work/rcpt2" 1
  chk "A02 lefthook commit auto-sync exits 0" 0
  sha_after=$(lsha "$work/r2")
  truth "A02 lefthook post-commit pushed main" \
    test "$(rsha "$work/r2.git")" = "$sha_after"
  lh_commit "$work/r2" n2.txt "docs: sync skip" "$work/rcpt2" 0
  chk "A02 lefthook commit MEANDERS_AUTO_SYNC=0 exits 0" 0
  truth "A02 MEANDERS_AUTO_SYNC=0 kept remote" \
    test "$(rsha "$work/r2.git")" = "$sha_after"
fi

# 3. --release <tag> validation, gates, push, and gh release.
mk_repo r3; mk_gradlew "$work/r3"; mk_gh "$work/r3/gh.log"
add_commit "$work/r3" r.txt "feat: rel"
git -C "$work/r3" tag -a v0.2.0 -m "rel 0.2.0"
chk_r3 "A03 missing tag" 1 'requires a tag' --release
chk_r3 "A03 empty tag" 1 'must not be empty' --release ""
for bt in "bad tag" -v1 v1..2 v1.lock v1/; do
  chk_r3 "A03 bad tag $bt" 1 'invalid release tag' --release "$bt"
done
chk_r3 "A03 missing local tag" 1 'missing local tag' --release v9.9.9
chk_r3 "A03 unknown flag" 1 'unknown argument' --bogus
chk_r3 "A03 dup --release" 1 'duplicate --release' --release v0.2.0 --release x
chk_r3 "A03 --gh-release alone" 1 'requires --release' --gh-release
env_sync "$work/r3" MEANDERS_SYNC_GH_RELEASE=2 --release v0.2.0
chk "A03 bad MEANDERS_SYNC_GH_RELEASE" 1 'invalid MEANDERS_SYNC'
git -C "$work/r3" checkout -q -b side
add_commit "$work/r3" side.txt "feat: side"
git -C "$work/r3" tag -a v0.2.1-side -m "side"
git -C "$work/r3" checkout -q main
chk_r3 "A03 non-ancestor tag" 1 'not an ancestor of main' --release v0.2.1-side

write_heavy FAIL; rem3_before=$(rsha "$work/r3.git")
chk_r3 "A04 --release blocks on FAIL heavy gate" 1 'heavy gate blocked' \
  --release v0.2.0
truth "A04 remote untouched" test "$(rsha "$work/r3.git")" = "$rem3_before"

write_heavy PASS; mk_ir "$work/r3" 0
chmod 0644 "$work/r3/tools/hooks/check-infer-racerd.sh"
chk_r3 "A05a non-executable infer hook fails closed" 1 'not executable' \
  --release v0.2.0
truth "A05a tag not pushed" test -z "$(rsha "$work/r3.git" refs/tags/v0.2.0)"

mk_ir "$work/r3" 1
chk_r3 "A05 --release blocks on infer/racerd fail" 1 'infer/racerd' \
  --release v0.2.0
truth "A05 infer/racerd got --all" grep -qx -- '--all' "$work/r3/ir.log"
truth "A05 tag not pushed" test -z "$(rsha "$work/r3.git" refs/tags/v0.2.0)"

: > "$work/r3/ir.log"; : > "$work/r3/gradle.log"; mk_ir "$work/r3" 0
OUT=$(cd "$work/r3" && MEANDERS_SYNC_GH_RELEASE=1 \
  MEANDERS_GH_BIN="$work/stub-gh.sh" \
  tools/hooks/auto-sync-github.sh --release v0.2.0 2>&1); RC=$?
chk "A06 --release succeeds when gates pass" 0
truth "A06 remote main updated" \
  test "$(rsha "$work/r3.git")" = "$(lsha "$work/r3")"
truth "A06 release tag pushed" \
  test "$(rsha "$work/r3.git" refs/tags/v0.2.0)" \
    = "$(lsha "$work/r3" refs/tags/v0.2.0)"
truth "A06 gradlew --stop called" grep -q -- '--stop' "$work/r3/gradle.log"
truth "A06 gh release create called" \
  grep -q -- 'release create v0.2.0 --verify-tag --generate-notes' \
    "$work/r3/gh.log"
: > "$work/r3/gh.log"
env_sync "$work/r3" MEANDERS_GH_BIN="$work/stub-gh.sh" \
  --release v0.2.0 --gh-release
chk "A06 --release --gh-release succeeds" 0
truth "A06 --gh-release created" \
  grep -q -- 'release create v0.2.0' "$work/r3/gh.log"
: > "$work/r3/gh.log"; mk_gh "$work/r3/gh.log" 0
env_sync "$work/r3" MEANDERS_GH_BIN="$work/stub-gh.sh" \
  --release v0.2.0 --gh-release
chk "A06 existing gh release view=0 succeeds" 0
truth "A06 view=0 skips create" \
  sh -c "! grep -q 'release create' '$work/r3/gh.log'"
mkdir -p "$work/ghdir"
env_sync "$work/r3" MEANDERS_GH_BIN="$work/ghdir" --release v0.2.0 --gh-release
chk "A06 directory MEANDERS_GH_BIN fails" 1 'not executable'

# 4. Skip & invalid guards in post-commit mode.
mk_repo r4; add_commit "$work/r4" s.txt "feat: unpushed"
rem4=$(rsha "$work/r4.git")
env_sync "$work/r4" MEANDERS_AUTO_SYNC=false
chk "A07b invalid MEANDERS_AUTO_SYNC fails" 1 'invalid MEANDERS_AUTO_SYNC'
truth "A07b untouched" test "$(rsha "$work/r4.git")" = "$rem4"
for ev in MEANDERS_AUTO_SYNC=0 MEANDERS_CI=1 GITHUB_ACTIONS=true CI=true \
  CI=1 CODEBUILD_BUILD_ID=meanders-ci:123; do
  env_sync "$work/r4" "$ev"; chk "A07 skip $ev" 0
  truth "A07 $ev untouched" test "$(rsha "$work/r4.git")" = "$rem4"
done
git -C "$work/r4" worktree add -q -b wt-branch "$work/r4_wt" HEAD
add_commit "$work/r4_wt" wt.txt "feat: wt"; run_sync "$work/r4_wt"
chk "A10a skip non-main linked worktree" 0
truth "A10a wt-branch not pushed" \
  test -z "$(rsha "$work/r4.git" refs/heads/wt-branch)"
git -C "$work/r4" worktree remove -f "$work/r4_wt"
git -C "$work/r4" checkout -q -b subagent-x
add_commit "$work/r4" sb.txt "feat: branch"; run_sync "$work/r4"
chk "A10 skip non-main branch" 0
truth "A10 subagent-x not pushed" \
  test -z "$(rsha "$work/r4.git" refs/heads/subagent-x)"
truth "A10 main untouched" test "$(rsha "$work/r4.git")" = "$rem4"
git -C "$work/r4" checkout -q --detach HEAD; run_sync "$work/r4"
chk "A11 skip detached HEAD" 0
truth "A11 untouched" test "$(rsha "$work/r4.git")" = "$rem4"
git -C "$work/r4" checkout -q main
for gf in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD; do
  gp=$(git -C "$work/r4" rev-parse --git-path "$gf")
  lsha "$work/r4" > "$work/r4/$gp"; run_sync "$work/r4"; rm -f "$work/r4/$gp"
  chk "A12 skip active $gf" 0
  truth "A12 $gf untouched" test "$(rsha "$work/r4.git")" = "$rem4"
done
for gd in rebase-merge rebase-apply sequencer; do
  gp=$(git -C "$work/r4" rev-parse --git-path "$gd")
  mkdir -p "$work/r4/$gp"; run_sync "$work/r4"; rmdir "$work/r4/$gp"
  chk "A13 skip active $gd" 0
  truth "A13 $gd untouched" test "$(rsha "$work/r4.git")" = "$rem4"
done
git -C "$work/r4" remote remove origin; run_sync "$work/r4"
chk "A14 skip missing origin remote" 0
truth "A14 untouched" test "$(rsha "$work/r4.git")" = "$rem4"

# 5. Release guard failures in --release <tag> mode (exit 1).
mk_repo r5; add_commit "$work/r5" r5.txt "feat: rel5"
git -C "$work/r5" tag -a v0.3.0 -m "rel 0.3.0"; rem5=$(rsha "$work/r5.git")
for ev in MEANDERS_CI=1 CI=true CODEBUILD_BUILD_ID=cb-99; do
  env_sync "$work/r5" "$ev" --release v0.3.0
  chk "A15 --release rejects $ev" 1 'CI environment'
  truth "A15 $ev untouched" test "$(rsha "$work/r5.git")" = "$rem5"
done
git -C "$work/r5" checkout -q -b subagent-x
run_sync "$work/r5" --release v0.3.0
chk "A16 --release rejects non-main" 1 'off main branch'
truth "A16 untouched" test "$(rsha "$work/r5.git")" = "$rem5"
git -C "$work/r5" checkout -q main
rb5=$(git -C "$work/r5" rev-parse --git-path rebase-merge)
mkdir -p "$work/r5/$rb5"
run_sync "$work/r5" --release v0.3.0; rmdir "$work/r5/$rb5"
chk "A17 --release rejects rebase-merge" 1 'active git state'
truth "A17 untouched" test "$(rsha "$work/r5.git")" = "$rem5"
git -C "$work/r5" remote remove origin; run_sync "$work/r5" --release v0.3.0
chk "A18 --release rejects missing origin" 1 "missing git remote"
truth "A18 untouched" test "$(rsha "$work/r5.git")" = "$rem5"

# 6. Diverged origin/main (default refspec AND unset remote.origin.fetch).
mk_repo r6; git clone -q "$work/r6.git" "$work/r6_other"
git -C "$work/r6_other" config user.name "Other"
git -C "$work/r6_other" config user.email "other@fixture.test"
add_commit "$work/r6_other" other.txt "feat: remote ahead"
git -C "$work/r6_other" push -q origin main; rem6=$(rsha "$work/r6.git")
add_commit "$work/r6" local.txt "feat: local diverged"
git -C "$work/r6" tag -a v0.4.0 -m "rel 0.4.0"
run_sync "$work/r6"; chk "A19 post-commit diverged" 1 'diverged'
truth "A19 remote unchanged" test "$(rsha "$work/r6.git")" = "$rem6"
run_sync "$work/r6" --release v0.4.0; chk "A20 --release diverged" 1 'diverged'
truth "A20 tag not pushed" test -z "$(rsha "$work/r6.git" refs/tags/v0.4.0)"
git -C "$work/r6" config --unset-all remote.origin.fetch
git -C "$work/r6" update-ref -d refs/remotes/origin/main
run_sync "$work/r6" --release v0.4.0
chk "A20b diverged with unset remote.origin.fetch fails" 1 'diverged'
truth "A20b tag not pushed" test -z "$(rsha "$work/r6.git" refs/tags/v0.4.0)"

# 7. No --no-verify bypass & --atomic prevents orphan tags on rejected main.
mk_repo r7; add_commit "$work/r7" np.txt "feat: pre-push"
git -C "$work/r7" tag -a v0.5.0 -m "rel 0.5.0"; rem7=$(rsha "$work/r7.git")
printf '#!/usr/bin/env bash\nexit 1\n' > "$work/r7/.git/hooks/pre-push"
chmod +x "$work/r7/.git/hooks/pre-push"
run_sync "$work/r7"; chk "A21 post-commit pre-push fail" 1 'git push'
truth "A21 untouched" test "$(rsha "$work/r7.git")" = "$rem7"
run_sync "$work/r7" --release v0.5.0
chk "A22 --release pre-push fail" 1 'git push'
truth "A22 untouched" test "$(rsha "$work/r7.git")" = "$rem7"
rm -f "$work/r7/.git/hooks/pre-push"
mkdir -p "$work/r7.git/hooks"
printf '#!/usr/bin/env bash\n[ "$1" = "refs/heads/main" ] && exit 1\nexit 0\n' \
  > "$work/r7.git/hooks/update"
chmod +x "$work/r7.git/hooks/update"
run_sync "$work/r7" --release v0.5.0
chk "A23 --atomic rejects release when remote rejects main" 1 'git push'
truth "A23 --atomic prevented orphan tag" \
  test -z "$(rsha "$work/r7.git" refs/tags/v0.5.0)"

printf 'test-auto-sync-github: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
