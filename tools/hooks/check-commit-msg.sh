#!/usr/bin/env bash
# commit-msg hook: conventional commit, review receipt, gate trailer.
# Revert and Merge subjects skip review only for genuine pipeline commits.
# REQ: REQ-23-087
# REQ: REQ-23-091
# REQ: REQ-23-092
# REQ: REQ-23-094
# REQ: REQ-23-095
# REQ: REQ-23-096
set -eu
msg_file=$1
here=$(cd "$(dirname "$0")" && pwd)
"${here}/check-heavy-gate.sh"
subject=$(head -1 "$msg_file" | tr -d '\r')
email=$(git config user.email || true)
pipeline() {
  [ -n "$email" ] && grep -vE '^[[:space:]]*(#|$)' "${here}/PIPELINE_AUTHORS" \
    | grep -qxF "$email"
}
merging=$(git rev-parse -q --verify MERGE_HEAD || true)
case "$subject" in
  Revert\ \"*)
    pipeline && "${here}/review-receipt.sh" is-genuine-revert "$msg_file" \
      && exit 0 ;;
  Merge\ *) [ -n "$merging" ] && pipeline && exit 0 ;;
esac
types='feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert'
if ! printf '%s' "$subject" | grep -Eq \
  "^(${types})(\([a-z0-9-]+\))?!?: .+"; then
  echo "commit-msg: subject must follow Conventional Commits." >&2
  exit 1
fi
if [ "${#subject}" -gt 72 ]; then
  echo "commit-msg: subject is over 72 characters." >&2
  exit 1
fi
want="code,performance,architecture,security,tdd"
want="${want},observability,qa,docs,maintainability,jit-tests,adversarial"
if ! tr -d '\r' < "$msg_file" | grep -Eq "^Reviews: ${want}[[:space:]]*\$"
then
  echo "commit-msg: missing line 'Reviews: ${want}'" >&2
  echo "(no trailing spaces). Run all eleven core reviews first." >&2
  exit 1
fi
req=$("${here}/review-receipt.sh" required --domain-only)
need_ge=0
base="HEAD"
if [ "${MEANDERS_AMEND:-0}" = "1" ]; then
  if git rev-parse -q --verify 'HEAD^' >/dev/null 2>&1; then base="HEAD^"
  else base=$(git hash-object -t tree /dev/null); fi
elif ! git rev-parse -q --verify HEAD >/dev/null 2>&1; then
  base=$(git hash-object -t tree /dev/null)
fi
while IFS= read -r -d '' f; do
  [ -z "$f" ] && continue
  case "${f,,}" in
    tools/hooks/tests/*) ;;
    *.java|*.ts|*.tsx|*.php|tools/hooks/*.sh|tools/hooks/*/*.sh) need_ge=1 ;;
  esac
done < <(git diff --cached --name-only -z --no-renames "$base" 2>/dev/null \
  || true)
if [ "$need_ge" -eq 1 ]; then
  gn=$(tr -d '\r' < "$msg_file" | grep -c '^GanitEvolve:' || true)
  if [ "$gn" -gt 1 ]; then
    echo "commit-msg: more than one 'GanitEvolve:' line." >&2
    exit 1
  fi
  gline=$(tr -d '\r' < "$msg_file" \
    | sed -n 's/^GanitEvolve:[[:space:]]*//p' | head -1 \
    | sed 's/[[:space:]]*$//')
  if [ -z "$gline" ]; then
    echo "commit-msg: missing 'GanitEvolve: <run-id>' (ADR-0086)." >&2
    exit 1
  fi
  case "${gline,,}" in
    skipped*)
      echo "commit-msg: 'GanitEvolve: skipped (plumbing)' is forbidden." >&2
      exit 1 ;;
  esac
  if ! printf '%s' "$gline" | grep -qE '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$' \
    || [[ "$gline" == *..* ]]; then
    echo "commit-msg: malformed GanitEvolve run id: $gline" >&2
    exit 1
  fi
fi
dline=$(tr -d '\r' < "$msg_file" | sed -n 's/^Domain-Reviews:[[:space:]]*//p' \
  | head -1 | tr -d '[:blank:]')
if [ -z "$dline" ]; then
  echo "commit-msg: missing 'Domain-Reviews:' line (ADR-0039)." >&2
  echo "Required for this diff: $(printf '%s' "$req" | tr '\n' ',' \
    | sed 's/,$//')" >&2
  exit 1
fi
missing=""
for r in $req; do
  case ",${dline}," in
    *",${r},"*) ;;
    *) missing="${missing}${missing:+,}${r}" ;;
  esac
done
if [ -n "$missing" ]; then
  echo "commit-msg: Domain-Reviews missing: ${missing}" >&2
  exit 1
fi
trailers=$("${here}/review-receipt.sh" verify-staged "$dline")
tmpf=$(mktemp "${msg_file}.XXXXXX")
tr -d '\r' < "$msg_file" \
  | grep -vE '^(Review-Receipt|Review-Skills):' > "$tmpf" || true
mv "$tmpf" "$msg_file"
ver=$(grep -vE '^[[:space:]]*(#|$)' "${here}/GATE_VERSION" | tail -1)
if ! grep -q '^Gates-Passed:' "$msg_file"; then
  printf '\nGates-Passed: commit@%s\n' "$ver" >> "$msg_file"
fi
printf '%s\n' "$trailers" >> "$msg_file"
