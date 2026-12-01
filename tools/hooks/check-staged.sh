#!/usr/bin/env bash
# Tier 1 built-in checks on the staged change. Hard-blocking.
# Reads staged content (the index), not the working tree.
set -eu
export LC_ALL=C.UTF-8
fail=0
err() { echo "tier1: $1" >&2; fail=1; }
files=$(git diff --cached --name-only --diff-filter=ACM)
while IFS= read -r f; do
  case "$f" in
    reference/*) continue ;;
    *.[pP][yY]|*.[pP][yY][wW]) err "Python file not allowed: $f" ;;
  esac
  first=$(git show ":$f" | head -1)
  case "$first" in '#!'*python*) err "Python script not allowed: $f" ;; esac
  case "$f" in
    *.java|*.kt|*.kts|*.gradle|*.ts|*.tsx|*.js|*.css|*.sql|*.php|*.sh)
      n=$(git show ":$f" | wc -l)
      [ "$n" -gt 400 ] && err "$f has $n lines (limit 400)"
      long=$(git show ":$f" | awk 'length($0) > 80 {c++} END {print c+0}')
      [ "$long" -gt 0 ] && err "$f has $long lines over 80 characters"
      ;;
  esac
done <<< "$files"
added=$(git diff --cached -U0 | grep -E '^\+' | grep -Ev '^\+\+\+' || true)
# Build and cache settings must not point at an OS drive.
vars='(CACHE|TMPDIR|GRADLE_USER_HOME|COMPOSER_HOME|npm_config_cache)'
if printf '%s\n' "$added" \
   | grep -Eq "${vars}[A-Z_]*=[\"']?(/tmp|/var|/home|/root|~)"; then
  err "a cache or temp setting points at the OS drive"
fi
# Obvious secrets in the staged diff (full scanning needs gitleaks).
keys='BEGIN (RSA|OPENSSH|EC|PGP) PRIVATE KEY'
keys="${keys}|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,}"
if printf '%s\n' "$added" | grep -Eq "$keys"; then
  err "possible secret in the staged diff"
fi
exit "$fail"
