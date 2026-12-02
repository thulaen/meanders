#!/usr/bin/env bash
# Claude Code PreToolUse hook: blocks commands that bypass the gates.
# Reads the tool call JSON on stdin. Exit 2 blocks the call.
# This is a best-effort guardrail for cooperative agents. Tier 3 (the check
# after every push) is the real backstop. Tests: tools/hooks/tests/.
set -u
block() { echo "Blocked by Meanders rules: $1" >&2; exit 2; }
command -v jq >/dev/null || block "jq is missing, so the hook fails closed."
raw=$(jq -r '.tool_input.command // empty') || block "unreadable input."
[ -z "$raw" ] && exit 0

# Heredoc bodies are text, not commands. A <<- terminator may be tab-indented.
drop_heredocs() {
  awk '
    skip {
      line = $0
      if (dash) sub(/^\t+/, "", line)
      if (line == delim) skip = 0
      next
    }
    {
      print
      if (match($0, /<<-?[ ]*["\x27]?[A-Za-z0-9_-]+/)) {
        d = substr($0, RSTART, RLENGTH)
        dash = (d ~ /^<<-/)
        gsub(/<<-?[ ]*["\x27]?/, "", d)
        delim = d; skip = 1
      }
    }'
}

# Only message arguments of git commit or git tag are dropped, so a quoted
# "-m" elsewhere cannot hide a later command.
strip_messages() {
  local seg='git[^|;&"'"'"']*(commit|tag)'
  local item='([^|;&"'"'"']|"[^"]*"|'"'"'[^'"'"']*'"'"')*'
  local arg='(-m|--message|-F)[[:space:]]*("[^"]*"|'"'"'[^'"'"']*'"'"')'
  sed -zE ":a; s/(${seg}${item})${arg}/\\1/; ta"
}

# A backslash at the end of a line continues the command on the next line.
join_lines() { sed -z 's/\\\n/ /g'; }

# Other newlines separate commands, like a semicolon does.
flatten() { tr '\n' ';'; }

inspect() {
  local text=$1 nomsg cmd
  nomsg=$(printf '%s\n' "$text" | drop_heredocs | join_lines \
    | strip_messages | flatten)
  has_raw() { printf '%s' "$nomsg" | grep -Eq "$1"; }
  # Quoted flags or command words are an evasion, not a message.
  local q="[\"'\`]"
  has_raw "git[^|;&]*(commit|push|merge)[^|;&]*${q}-{1,2}[A-Za-z-]+${q}" \
    && block "quoted git flags are forbidden."
  has_raw "git[[:space:]]+${q}[a-z-]+${q}" && block "quoted git subcommand."
  has_raw "${q}git${q}[[:space:]]+[a-z-]" && block "quoted git command word."
  # Nested shells, eval and variable command words hide the real command.
  local sh='(^|[;&|[:space:]])(bash|sh|zsh|dash)[[:space:]]+-[a-z]*c'
  has_raw "${sh}[[:space:]].*git" \
    && block "nested shells that run git are forbidden."
  has_raw '(^|[;&|[:space:]])eval[[:space:]].*git' \
    && block "eval with git is forbidden."
  has_raw '\$\{?[A-Za-z_]+\}?[[:space:]]+(commit|push|merge|rebase)' \
    && block "variable command words are forbidden."
  # Drop all quoted text for the remaining checks.
  cmd=$(printf '%s' "$nomsg" | sed -E "s/\"[^\"]*\"//g; s/'[^']*'//g")
  has() { printf '%s' "$cmd" | grep -Eq "$1"; }
  local g='git[^|;&]*'
  local sp='([[:space:]]|[;&|)`]|$)'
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
  has "${g}push[^|;&]*[[:space:]][A-Za-z0-9_./-]+:[A-Za-z]" \
    && block "pushing to a different ref name is forbidden."
  local rb='[[:space:]]-[ir]'
  has "${g}rebase[^|;&]*(${rb}${sp}|--interactive|--root|--rebase-merges)" \
    && block "interactive, root or merge-preserving rebases are forbidden."
  has "${g}(reset[^|;&]*--hard|filter-branch|filter-repo|update-ref)" \
    && block "history rewrites are forbidden."
  local co='([[:space:]]-[bcBC]'"${sp}"'|--create|--orphan)'
  has "${g}(checkout|switch)[^|;&]*${co}" \
    && block "branches are forbidden (trunk-based development)."
  has "${g}branch[[:space:]]+(-[cCmM]([[:space:]]|\$)|[A-Za-z])" \
    && block "branches are forbidden (trunk-based development)."
  has "${g}worktree[[:space:]]+add" && block "worktrees are forbidden."
  has 'core\.hooksPath|lefthook[[:space:]]+uninstall' \
    && block "do not disable hooks."
  has '(rm|mv|chmod|cp|ln|tee|sed)[^|;&]*\.git/hooks|>[[:space:]]*\.git/hooks' \
    && block "do not edit hooks from the shell."
  local pre='(^|[;&|({`]|(^|[[:space:]])(xargs|nohup|sudo|time|exec|command'
  pre="${pre}|then|do|else)"
  pre="${pre}[[:space:]])[[:space:]]*([A-Za-z_]+=[^[:space:]]*[[:space:]]+)*"
  pre="${pre}(env[[:space:]]+)?(uv[[:space:]]+run[[:space:]]+)?"
  pre="${pre}(pipx[[:space:]]+)?(/[^[:space:]]*/)?"
  has "${pre}(python|pip|wsl)[0-9.]*(\.exe)?([[:space:];&|)]|\$)" \
    && block "Python and WSL are forbidden."
  return 0
}

# Piping text into a shell, or feeding it a heredoc, runs that text as
# commands. Look at the command with heredoc bodies and quoted text removed.
nobody=$(printf '%s\n' "$raw" | drop_heredocs | join_lines | flatten \
  | sed -E "s/\"[^\"]*\"//g; s/'[^']*'//g")
shell='(ba|z|da)?sh([[:space:];&|)]|$)'
printf '%s' "$nobody" | grep -Eq "\\|[[:space:]]*${shell}" \
  && block "piping into a shell is forbidden."
printf '%s' "$nobody" | grep -Eq "(^|[;&|[:space:]])${shell}[^;&|]*<<" \
  && block "feeding a heredoc or text to a shell is forbidden."

inspect "$raw"

# Command substitutions run too, so inspect them. Take the innermost first,
# then repeat, so nested substitutions are not missed.
rest=$(printf '%s\n' "$raw" | drop_heredocs | join_lines | flatten)
pass=0
while [ "$pass" -lt 8 ]; do
  subs=$(printf '%s' "$rest" | grep -oE '\$\([^()]*\)|`[^`]*`' || true)
  [ -n "$subs" ] || break
  while IFS= read -r s; do
    [ -n "$s" ] && inspect "$s"
  done <<< "$subs"
  rest=$(printf '%s' "$rest" | sed -E 's/\$\([^()]*\)/ /g; s/`[^`]*`/ /g')
  pass=$((pass + 1))
done
exit 0
