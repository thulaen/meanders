#!/usr/bin/env bash
# pre-push hook with SHA-256 repositories: a new branch or a deleted
# branch sends an all-zero id that is 64 characters long, not 40.
# REQ: REQ-20-008
# REQ: REQ-23-099
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/push-sha256.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
export MEANDERS_HEAVY_STATE_FILE="$work/no-heavy-state.json"
export MEANDERS_HEAVY_REQUIRE_STATE=0
pass=0
fail=0
ver=$(grep -vE '^[[:space:]]*(#|$)' "$here/../GATE_VERSION" | tail -1)

mkdir -p "$work/repo/tools" "$work/repo/.claude" "$work/rcpt"
cp -R "$root/tools/hooks" "$work/repo/tools/hooks"
cp -R "$root/.claude/skills" "$work/repo/.claude/skills"
g() { git -C "$work/repo" "$@"; }
g init -q --object-format=sha256 -b main
g config user.name "Fixture User"
g config user.email "dev@fixture.test"
cp -R "$root/docs" "$work/repo/docs"
printf 'one\n' > "$work/repo/a.txt"
g add a.txt docs
(cd "$work/repo" && MEANDERS_RECEIPT_DIR="$work/rcpt" \
  MEANDERS_AUTHOR_SESSION="a1" tools/hooks/review-receipt.sh init >/dev/null
  n=0
  for s in $(tools/hooks/review-receipt.sh required); do
    n=$((n + 1)); ss="r$n"; [ "$s" = adversarial ] && ss="r-adv"
    MEANDERS_RECEIPT_DIR="$work/rcpt" tools/hooks/review-receipt.sh record \
      --skill "$s" --verdict PASS --session "$ss"
  done)
trl=$(cd "$work/repo" && MEANDERS_RECEIPT_DIR="$work/rcpt" \
  tools/hooks/review-receipt.sh verify-staged "")
g commit -q --no-verify -m "docs: one" -m "Gates-Passed: commit@$ver" -m "$trl"
head=$(g rev-parse HEAD)
printf "%s\n" "$head" > "$work/repo/tools/hooks/readiness/BASELINE"
zero=$(printf '0%.0s' $(seq 1 ${#head}))

push() { # LOCAL REMOTE
  OUT=$(printf 'refs/heads/x %s refs/heads/x %s\n' "$1" "$2" \
    | (cd "$work/repo" && tools/hooks/check-push.sh 2>&1))
  RC=$?
}
check() { # NAME WANT_RC
  if [ "$RC" -eq "$2" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL: %s (rc %s, want %s)\n' "$1" "$RC" "$2"
    printf '%s\n' "$OUT" | head -5 | sed 's/^/    /'
  fi
}

check_len() {
  [ "${#head}" -eq 64 ] && pass=$((pass + 1)) || {
    fail=$((fail + 1)); echo "FAIL: fixture is not SHA-256"; }
}
check_len
push "$head" "$zero"
check "new branch with a 64-zero remote id passes" 0
push "$zero" "$head"
check "delete with a 64-zero local id is skipped" 0
# A bad commit is still rejected on a new branch.
printf 'two\n' > "$work/repo/a.txt"
g add a.txt docs
g commit -q --no-verify -m "docs: two"
bad=$(g rev-parse HEAD)
push "$bad" "$zero"
check "new branch with an untrusted commit is rejected" 1
push "$bad" "$head"
check "existing branch with an untrusted commit is rejected" 1

printf 'test-push-sha256: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
