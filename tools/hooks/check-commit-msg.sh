#!/usr/bin/env bash
# commit-msg hook: conventional commit, review record, gate trailer.
# Revert and Merge subjects skip the review record only for pipeline authors.
set -eu
msg_file=$1
here=$(dirname "$0")
subject=$(head -1 "$msg_file" | tr -d '\r')
email=$(git config user.email || true)
pipeline() {
  [ -n "$email" ] && grep -vE '^[[:space:]]*(#|$)' "${here}/PIPELINE_AUTHORS" \
    | grep -qxF "$email"
}
merging=$(git rev-parse -q --verify MERGE_HEAD || true)
case "$subject" in
  Revert\ \"*) pipeline && exit 0 ;;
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
want="${want},observability,qa,docs,adversarial"
if ! tr -d '\r' < "$msg_file" | grep -Eq "^Reviews: ${want}[[:space:]]*\$"
then
  echo "commit-msg: missing line 'Reviews: ${want}'" >&2
  echo "(no trailing spaces). Run all nine core reviews first." >&2
  exit 1
fi
req="privacy-redaction aegis-lessons"
add_req() {
  case " $req " in *" $1 "*) ;; *) req="$req $1" ;; esac
}
need_ge=0
while IFS= read -r f; do
  [ -z "$f" ] && continue
  lf=${f,,}
  case "$lf" in
    *.java|*.ts|*.tsx|*.php) need_ge=1 ;;
  esac
  case "$lf" in
    .claude/skills/*|tools/hooks/*|lefthook.yml|src/*|backend/*|\
    frontend/*|xenforo/*)
      add_req spec-compliance ;;&
    docs/methods/*)
      add_req clean-room-ip; add_req policy-guardrail ;;&
    *.sql|*migration*|*flyway*|*jooq*)
      add_req database-rls ;;&
    *.java)
      add_req concurrency-idempotency
      add_req resilience-fault
      add_req caching-consistency ;;&
    *controller*|*openapi*|*kafka*|*mcp*)
      add_req api-contract ;;&
    *build.gradle*|*settings.gradle*|*gradle/*|*package.json|\
    *pnpm-lock.yaml|*composer.json|*composer.lock)
      add_req supply-chain-license ;;&
    frontend/*|*.tsx|*.css)
      add_req frontend-state
      add_req accessibility-i18n
      add_req operator-ux ;;&
    xenforo/*|*.php)
      add_req xenforo-addon ;;&
    *rank*|*feature*|*eval*)
      add_req ml-ranking-eval ;;&
    *.rego|*opa*|*policy*)
      add_req policy-guardrail ;;&
    *storage*|*backup*|*pgbackrest*)
      add_req storage-backup ;;&
    *docker-compose*|*dockerfile*|*dagger/*|.github/*)
      add_req container-deploy ;;&
    *parser*|*bbcode*|*tika*|*fuzz*)
      add_req fuzz-parser ;;
  esac
done < <(git diff --cached --name-only || true)
if [ "$need_ge" -eq 1 ]; then
  gline=$(tr -d '\r' < "$msg_file" \
    | sed -n 's/^GanitEvolve:[[:space:]]*//p' | head -1)
  if [ -z "$gline" ]; then
    echo "commit-msg: missing 'GanitEvolve:' line (ADR-0040)." >&2
    echo "Use 'GanitEvolve: <run-id>' or 'GanitEvolve: skipped (plumbing)'." >&2
    exit 1
  fi
fi
dline=$(tr -d '\r' < "$msg_file" | sed -n 's/^Domain-Reviews:[[:space:]]*//p' \
  | head -1 | tr -d '[:blank:]')
if [ -z "$dline" ]; then
  echo "commit-msg: missing 'Domain-Reviews:' line (ADR-0039)." >&2
  echo "Required for this diff: $(echo "$req" | tr ' ' ',')" >&2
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
ver=$(grep -vE '^[[:space:]]*(#|$)' "${here}/GATE_VERSION" | tail -1)
if ! grep -q '^Gates-Passed:' "$msg_file"; then
  printf '\nGates-Passed: commit@%s\n' "$ver" >> "$msg_file"
fi
