#!/usr/bin/env bash
# Tier 1 built-in checks on the staged change. Hard-blocking.
# Reads staged content (the index), not the working tree.
# REQ: REQ-13-059
# REQ: REQ-13-071
# REQ: REQ-15-112
# REQ: REQ-23-091
# REQ: REQ-23-093
# REQ: REQ-23-094
set -eu
export LC_ALL=C.UTF-8
here=$(cd "$(dirname "$0")" && pwd)
"${here}/check-heavy-gate.sh"
"${here}/check-privacy-encoding.sh" --privacy-only
fail=0
err() { echo "tier1: $1" >&2; fail=1; }
vars='(CACHE|TMPDIR|GRADLE_USER_HOME|COMPOSER_HOME|npm_config_cache)'
os_re="${vars}[A-Z_]*=[\"']?(/tmp|/var|/home|/root|~)"
is_ctr_cfg() {
  local lf=${1,,} b
  b=${lf##*/}
  case "$b" in
    dockerfile*|*.dockerfile) return 0 ;;
  esac
  case "$lf" in
    compose/*.yml|compose/*.yaml|*docker-compose*.yml) return 0 ;;
    *docker-compose*.yaml) return 0 ;;
  esac
  return 1
}
files=$(git diff --cached --name-only --diff-filter=ACM)
while IFS= read -r f; do
  [ -z "$f" ] && continue
  case "$f" in
    reference/*) continue ;;
    *.[pP][yY]|*.[pP][yY][wW]) err "Python file not allowed: $f" ;;
  esac
  first=$(git show ":$f" | head -1)
  case "$first" in '#!'*python*) err "Python script not allowed: $f" ;; esac
  lim=0
  case "${f,,}" in
    pipeline/*.ts) lim=400 ;;
    *.java|*.ts|*.tsx|*.php) lim=300 ;;
    *.kt|*.kts|*.gradle|*.js|*.css|*.sql|*.sh) lim=400 ;;
  esac
  if [ "$lim" -gt 0 ]; then
    n=$(git show ":$f" | wc -l)
    [ "$n" -gt "$lim" ] && err "$f has $n lines (limit $lim)"
    long=$(git show ":$f" | awk 'length($0) > 80 {c++} END {print c+0}')
    [ "$long" -gt 0 ] && err "$f has $long lines over 80 characters"
  fi
  fadd=$(git diff --cached -U0 -- "$f" | grep -E '^\+' \
    | grep -Ev '^\+\+\+' || true)
  if is_ctr_cfg "$f"; then
    tmp_s='s/(^|[[:space:]"'\''-])TMPDIR=["'\'']?\/tmp'
    tmp_s="${tmp_s}(\/[^[:space:]\"']*)?[\"']?/\\1/g"
    fadd=$(printf '%s\n' "$fadd" | sed -E "$tmp_s")
  fi
  if printf '%s\n' "$fadd" | grep -Eq "$os_re"; then
    err "a cache or temp setting points at the OS drive ($f)"
  fi
done <<< "$files"
added=$(git diff --cached -U0 | grep -E '^\+' | grep -Ev '^\+\+\+' || true)
# Obvious secrets in the staged diff (full scanning needs gitleaks).
keys='BEGIN (RSA|OPENSSH|EC|PGP) PRIVATE KEY'
keys="${keys}|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,}"
if printf '%s\n' "$added" | grep -Eq "$keys"; then
  err "possible secret in the staged diff"
fi
exit "$fail"
