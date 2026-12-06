#!/usr/bin/env bash
# Tests for .claude/hooks/block-unsafe-git.sh.
# Usage: tools/hooks/tests/test-block-hook.sh [path-to-hook]
# "no" cases must be blocked (exit 2). "ok" cases must be allowed (exit 0).
# REQ: REQ-23-097
# REQ: REQ-23-100
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
hook=${1:-"$here/../../../.claude/hooks/block-unsafe-git.sh"}
bad=0
total=0
run() {
  local want=$1 cmd=$2 got
  total=$((total + 1))
  printf '{"tool_input":{"command":%s}}' "$(jq -Rn --arg c "$cmd" '$c')" \
    | "$hook" >/dev/null 2>&1
  got=$?
  if [ "$got" != "$want" ]; then
    echo "MISMATCH want $want got $got: $cmd"
    bad=$((bad + 1))
  fi
}
no() { run 2 "$1"; }
ok() { run 0 "$1"; }
NL=$'\n'
T=$'\t'

# --- Hook bypasses: commit flags
no 'git commit -n'
no 'git commit -nm x'
no 'git commit -an -m x'
no 'git commit --no-verify -m x'
no 'git commit --no-verif -m x'
no 'git commit "-n" -m x'
no 'git "commit" -n'
no '"git" commit -n -m x'
no 'git commit -n; ls'
no 'git commit -n&&ls'
no '(git commit -n)'
no 'LEFTHOOK=0 git commit -m x'
no 'git commit -m x --no-verify'
no 'git commit -m "x" -n'
no 'git commit -nm "x"'
no 'git commit -a -m "x" -m "y" -n'
# --- Pushes
no 'git push -f'
no 'git push -f;ls'
no '(git push -f)'
no 'git push --mirror'
no 'git push origin :main'
no 'git push origin --delete main'
no 'git push origin HEAD:refs/heads/x'
no 'git push --force-with-lease'
# --- History, branches, worktrees, hooks
no 'git rebase -i;ls'
no 'git rebase -r'
no 'git reset --hard HEAD~1'
no 'git update-ref -d refs/heads/main'
no 'git switch --create x'
no 'git checkout --orphan x'
no 'git branch foo'
no 'git worktree add x'
no 'rm .git/hooks/pre-commit'
# --- Python and WSL
no '/usr/bin/python3 x'
no 'FOO=1 python3 x'
no 'xargs python3'
no 'sudo pip install x'
no 'wsl.exe ls'
no 'echo hi'$'\n''python3 -V'
no 'ls'$'\n''python3 -V'
# --- Hiding commands
no 'bash -c "git commit -n -m x"'
no "sh -c 'git push -f'"
no 'eval "git commit -n"'
no 'g=git; $g commit -n'
no 'echo "-m" && bash -c "git commit -n" && echo "x"'
no 'echo "a -m " ; bash -c "git push -f" ; echo "x"'
no 'git commit -m "x"; bash -c "git push -f"'
no 'git commit -m "$(git push -f)"'
no 'git commit -m `git push -f`'
no 'git commit -m "$(echo $(date); git push -f)"'
no 'git commit -m "$(cd $(pwd) && git push -f)"'
no 'cat <<EOF | bash'$'\n''git push -f'$'\n''EOF'
no 'git commit -m "x"'$'\n''git push -f'
no 'git commit -m "$(cat <<EOF1'$'\n''x'$'\n''EOF1'$'\n'')" -n'
no 'git commit -m "$(cat <<-EOF'$'\n''x'$'\n\t''EOF'$'\n'')" -n'

# --- Backslash continuations
no 'git commit -m x \'"${NL}"' -n'
no 'git commit \'"${NL}"' --no-verify -m x'
no 'git push \'"${NL}"' -f origin main'
no 'git commit -a \'"${NL}"' -m "x" \'"${NL}"' -n'
no 'git commit -m "x" \'"${NL}"' --no-verify'
# --- Shells fed with text, other branch forms, other launchers
no 'echo "git push -f" | bash'
no 'echo x | sh'
no 'bash <<< "git push -f"'
no 'bash <<EOF'"${NL}"'git push -f'"${NL}"'EOF'
no 'git branch -m x'
no 'git branch -c old new'
no 'git push origin HEAD:other'
no 'git push origin main:other'
no 'echo `python3 -V`'
no '{ python3 x; }'
no 'if true; then python3 x; fi'

# --- Legitimate commands that must pass
ok 'git commit \'"${NL}"' -m "docs: x"'
ok 'git commit -a \'"${NL}"' -m "x" \'"${NL}"' -m "y"'
ok 'git push \'"${NL}"' origin main'
ok 'cat <<EOF | sha256sum'"${NL}"'x'"${NL}"'EOF'
ok 'echo hi | shuf'
ok 'echo hi | shellcheck -'
ok 'git branch -d old'
ok 'git status'
ok 'git diff --cached --stat'
ok 'git pull --rebase'
ok 'git pull --rebase origin fix-issue-12'
ok 'git push origin main'
ok 'git push -u origin main'
ok 'git branch --show-current'
ok 'git worktree list'
ok 'git log -n 5'
ok 'git commit --amend --no-edit'
ok 'git commit -a -m "x" -m "y"'
ok 'git tag -a v1 -m "release"'
ok 'git commit -m "docs: add branch policy"'
ok 'git commit -m "mention python and branch"'
ok 'git commit -m "fix: handle -n flag"'
ok 'git commit -m "docs: block bash -c git commit and eval git push -f"'
ok 'git commit -m "docs: variable $x commit words"'
ok 'git commit -m "docs: use (parentheses) here"'
ok 'git commit -m "x" -m "--no-verify is banned"'
ok 'echo python'
ok 'grep -rn python docs'
ok 'ls .git/hooks'
ok 'echo "-m" && ls'
ok 'git commit -m "$(cat <<EOF'"${NL}"'docs: x'"${NL}${NL}"'python files are'\
"${NL}"'forbidden'"${NL}"'git push -f is banned'"${NL}"'EOF'"${NL}"')"'
ok 'git commit -m "$(cat <<EOF1'"${NL}"'docs: x'"${NL}"'python y'"${NL}"'EOF1'\
"${NL}"')"'
ok 'cat > f <<EOF'$'\n''python x'$'\n''EOF'
ok 'git commit -m "x'$'\n''python y'$'\n''"'

if [ "$bad" = 0 ]; then
  echo "all $total hook tests pass"
else
  echo "$bad of $total hook tests failed"
  exit 1
fi
