#!/usr/bin/env bash
# Tests added after a mutation run: amend argument forms, the outer-git
# case, the first commit, the pre-push edges and the working directory.
# REQ: REQ-23-063
# REQ: REQ-23-070
# REQ: REQ-23-073
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/readiness-lib.sh"

install_msg_hook() {
  printf '#!/bin/sh\nexec tools/hooks/check-readiness.sh --message "$1"\n' \
    > "$FX/.git/hooks/commit-msg"
  chmod +x "$FX/.git/hooks/commit-msg"
}
# amfx: a committed traceable change plus a staged follow-up change.
amfx() {
  new_fx; install_msg_hook; sgood
  msg "feat(beta): add queue" "Spec: REQ-01-002"
  g commit -q -F "$MSG"; printf 'more\n' >> "$FX/lib/beta.sh"
  g add lib/beta.sh
}
run() { OUT=$(cd "$FX" && "$@" 2>&1); RC=$?; }
NOT='R10 .*not staged'

# Every amend form counts, and no message or value ever does.
amfx; run git commit -q --amend -F "$MSG"
expect "m4 --amend first is an amend" 0
amfx; run git commit -q -m "feat(beta): add queue" -m "Spec: REQ-01-002" \
  --message "--amend"
expect "m4 a --message value --amend is not an amend" 1 "$NOT"
amfx; printf 'feat(beta): x\n\nSpec: REQ-01-002\n' > "$FX/--am"
run git commit -q -F --am
expect "m4 a -F value --am is not an amend" 1 "$NOT"
amfx; printf 'feat(beta): x\n\nSpec: REQ-01-002\n' > "$FX/--am"
run git commit -q --file --am
expect "m4 a --file value --am is not an amend" 1 "$NOT"
amfx; run git commit -q -m "feat(beta): x" -m "Spec: REQ-01-002" -qm --amend
expect "m4 a -qm cluster value --amend is not an amend" 1 "$NOT"
amfx; printf 'feat(beta): x\n\nSpec: REQ-01-002\n' > "$FX/--am"
run git commit -q -qF --am
expect "m4 a -qF cluster value --am is not an amend" 1 "$NOT"
amfx; mkdir "$FX/--amend"; printf 'feat(beta): x\n\nSpec: REQ-01-002\n' > "$MSG"
run git -C --amend commit -q -F "$MSG"
expect "m4 --amend before the commit word is not an amend" 1 "$NOT"
amfx; printf 'x\n' > "$FX/--amend"; g add -- --amend; msg "docs: note"
run git commit -q -F "$MSG" -- --amend
expect "m4 --amend after the double dash is not an amend" 0

# An outer git commit --amend in another repository does not count.
amfx; O=$RT_WORK/outer$RT_N; git init -q -b main "$O"
mkdir -p "$O/.git/hooks"
git -C "$O" config user.name Outer; git -C "$O" config user.email o@x.test
git -C "$O" commit -q --allow-empty -m outer
printf '#!/bin/sh\nfor v in $(env | cut -d= -f1 | grep ^GIT_); do\n' \
  > "$O/.git/hooks/commit-msg"
printf 'unset $v\ndone\ncd "%s" && exec tools/hooks/check-readiness.sh' "$FX" \
  >> "$O/.git/hooks/commit-msg"
printf ' --message "%s"\n' "$MSG" >> "$O/.git/hooks/commit-msg"
chmod +x "$O/.git/hooks/commit-msg"
printf 'feat(beta): x\n\nSpec: REQ-01-002\n' > "$MSG"
OUT=$(cd "$O" && git commit -q --allow-empty --amend -F "$MSG" 2>&1); RC=$?
expect "m4 an outer amend elsewhere is not our amend" 1 "$NOT"

# The first commit of a repository and the amend of a root commit.
new_fx; rm -rf "$FX/.git"; git -C "$FX" init -q -b main; g add -A
msg "feat: first"; run tools/hooks/check-readiness.sh --message "$MSG"
expect "m4 a first commit reads the empty tree" 2 'E0 .*BASELINE'
new_fx; msg "chore: reword"; readya --message "$MSG"
expect "m4 the amend of a root commit is judged on all of it" 1 'R7 '

# Pre-push edges. The fixture has no remotes.
pp() { # LOCAL REMOTE: one ref line to the pre-push hook
  OUT=$(cd "$FX" && printf 'refs/heads/main %s refs/heads/main %s\n' \
    "$1" "$2" | tools/hooks/check-push.sh 2>&1)
  RC=$?
}
zero() { printf '0%.0s' $(seq 1 ${#base}); }
new_fx; base=$(g rev-parse HEAD)
sed -i '/REQ-01-002/s/ Beta rules |//' "$FX/docs/traceability/01-alpha.md"
g add -A docs; pp "$(zero)" "$base"
expect "m4 deleting a branch does not run the tree check" 0
pp "$base" "$(zero)"
expect "m4 pushing a branch runs the tree check" 1 'R1 '
new_fx; base=$(g rev-parse HEAD)
pp "$(printf 'a%.0s' $(seq 1 ${#base}))" "$(zero)"
expect "m4 an unknown outgoing commit stops the push" 1
pp "$base" "$(printf 'a%.0s' $(seq 1 ${#base}))"
expect "m4 an unknown remote commit stops the push" 1
new_fx; base=$(g rev-parse HEAD); docs_change; msg 'Revert "docs: x"'
g commit -q -F "$MSG"; pp "$(g rev-parse HEAD)" "$base"
expect "m4 a revert by another author needs the gate trailer" 1 'Gates-Passed'
new_fx; pipe_author; base=$(g rev-parse HEAD); docs_change; msg "Merge x"
GIT_AUTHOR_EMAIL=ci@pipeline.fixture g commit -q -F "$MSG"
pp "$(g rev-parse HEAD)" "$base"
expect "m4 a Merge subject on one parent needs the gate trailer" 1 \
  'Gates-Passed'

# The working directory: outside a repository, and in a subdirectory.
mkdir -p "$RT_WORK/nogit"; new_fx
OUT=$(cd "$RT_WORK/nogit" && "$FX/$RT_SCRIPT" --all 2>&1); RC=$?
expect "m4 outside a work tree fails closed" 2 'not inside a git work tree'
OUT=$(cd "$FX/docs" && "$FX/$RT_SCRIPT" --all 2>&1); RC=$?
expect "m4 a subdirectory works like the top" 0

# A SHA-256 repository: its 64-character BASELINE is accepted.
rm -rf "$RT_WORK/tpl"; export GIT_DEFAULT_HASH=sha256
new_fx; good; truth "m4 the fixture is a SHA-256 repository" \
  test "$(g rev-parse HEAD | tr -d '\n' | wc -c)" -eq 64
truth "m4 its BASELINE has 64 characters" \
  test "$(tr -d '[:space:]' < "$FX/tools/hooks/readiness/BASELINE" | wc -c)" \
  -eq 64
tm "m4 a 64-character BASELINE is read" 0
g commit -q -F "$MSG"; ready --commit HEAD
expect "m4 --commit works with a 64-character BASELINE" 0
unset GIT_DEFAULT_HASH; rm -rf "$RT_WORK/tpl"

rt_summary "test-readiness-mutants"
