#!/usr/bin/env bash
# Claude Code PreToolUse hook: blocks commands that bypass the gates.
# Reads the tool call JSON on stdin. Exit 2 blocks the call.
# This is a best-effort guardrail for cooperative agents. Tier 3 (the check
# after every push) is the real backstop.
set -u
block() { echo "Blocked by Meanders rules: $1" >&2; exit 2; }
command -v jq >/dev/null || block "jq is missing, so the hook fails closed."
raw=$(jq -r '.tool_input.command // empty') || block "unreadable input."
[ -z "$raw" ] && exit 0
has_raw() { printf '%s' "$raw" | tr '\n' ' ' | grep -Eq "$1"; }
# Quoted flags or command words are an evasion, not a message.
q="[\"'\`]"
has_raw "git[^|;&]*(commit|push|merge)[^|;&]*${q}-{1,2}[A-Za-z-]+${q}" \
  && block "quoted git flags are forbidden."
has_raw "git[[:space:]]+${q}[a-z-]+${q}" && block "quoted git subcommand."
# Nested shells, eval and variable command words hide the real command.
sh='(^|[;&|[:space:]])(bash|sh|zsh|dash)[[:space:]]+-[a-z]*c'
has_raw "${sh}[[:space:]].*git" \
  && block "nested shells that run git are forbidden."
has_raw '(^|[;&|[:space:]])eval[[:space:]].*git' \
  && block "eval with git is forbidden."
has_raw '\$\{?[A-Za-z_]+\}?[[:space:]]+(commit|push|merge|rebase)' \
  && block "variable command words are forbidden."
# Drop heredoc bodies, then quoted text (commit messages, echo arguments).
cmd=$(printf '%s\n' "$raw" | awk '
  skip { if ($0 == delim) skip = 0; next }
  {
    print
    if (match($0, /<<-?[ ]*["\x27]?[A-Za-z_]+/)) {
      d = substr($0, RSTART, RLENGTH)
      gsub(/<<-?[ ]*["\x27]?/, "", d)
      delim = d; skip = 1
    }
  }' | sed -zE "s/\"[^\"]*\"//g; s/'[^']*'//g" | tr '\n' ' ')
has() { printf '%s' "$cmd" | grep -Eq "$1"; }
g='git[^|;&]*'
sp='([[:space:]]|$)'
has "${g}(commit|push|merge)[^|;&]*--no-v[a-z-]*" \
  && block "--no-verify (or an abbreviation) is forbidden."
has "${g}commit[^|;&]*[[:space:]]-[a-zA-Z]*n[a-zA-Z]*${sp}" \
  && block "-n (no-verify) is forbidden on commit."
has '(LEFTHOOK[A-Z_]*|GIT_CONFIG_[A-Z_0-9]+|HUSKY)=' \
  && block "do not disable hooks through the environment."
has "${g}push[^|;&]*(--force|--delete|--mirror)" \
  && block "force, delete and mirror pushes are forbidden."
has "${g}push[^|;&]*[[:space:]]-[a-zA-Z]*f[a-zA-Z]*${sp}" \
  && block "force-push is forbidden."
has "${g}push[^|;&]*[[:space:]][+:][A-Za-z]" \
  && block "forced or deleting refspecs are forbidden."
has "${g}push[^|;&]*refs/heads/" && block "pushing other branches."
rb='[[:space:]]-[ir]'
has "${g}rebase[^|;&]*(${rb}${sp}|--interactive|--root|--rebase-merges)" \
  && block "interactive, root or merge-preserving rebases are forbidden."
has "${g}(reset[^|;&]*--hard|filter-branch|filter-repo|update-ref)" \
  && block "history rewrites are forbidden."
has "${g}(checkout|switch)[^|;&]*([[:space:]]-[bcBC]${sp}|--create|--orphan)" \
  && block "branches are forbidden (trunk-based development)."
has "${g}(branch|worktree)[[:space:]]+(add[[:space:]]+)?[A-Za-z]" \
  && block "branches and worktrees are forbidden."
has 'core\.hooksPath|lefthook[[:space:]]+uninstall' \
  && block "do not disable hooks."
has '(rm|mv|chmod|cp|ln|tee|sed)[^|;&]*\.git/hooks|>[[:space:]]*\.git/hooks' \
  && block "do not edit hooks from the shell."
pre='(^|[;&|(]|(^|[[:space:]])(xargs|nohup|sudo|time|exec|command)[[:space:]])'
pre="${pre}[[:space:]]*([A-Za-z_]+=[^[:space:]]*[[:space:]]+)*"
pre="${pre}(env[[:space:]]+)?(uv[[:space:]]+run[[:space:]]+|pipx[[:space:]]+)?"
has "${pre}(/[^[:space:]]*/)?(python|pip|wsl)[0-9.]*(\.exe)?([[:space:]]|\$)" \
  && block "Python and WSL are forbidden."
exit 0
