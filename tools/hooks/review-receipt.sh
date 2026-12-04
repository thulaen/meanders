#!/usr/bin/env bash
# Review receipt helper for ADR-0085 (patch keys, required skills, receipts).
# REQ: REQ-23-084
# REQ: REQ-23-085
# REQ: REQ-23-086
# REQ: REQ-23-087
# REQ: REQ-23-088
# REQ: REQ-23-091
# REQ: REQ-23-092
# REQ: REQ-23-093
set -eu
here=$(cd "$(dirname "$0")" && pwd)
CORE_06="code performance architecture security tdd observability qa docs"
CORE_06="$CORE_06 adversarial"
CORE="${CORE_06% adversarial} maintainability adversarial"
EMPTY_B1="e69de29bb2d1d6434b8b29ae775ad8c2e48c5391"
EMPTY_B2="473a0f4c3be8a93681a267e3b1e9a7dcda1185436fe141f7749120a303721813"

die() { printf 'review-receipt: %s\n' "$*" >&2; exit 1; }
rdir() {
  local def="/srv/data/meanders/review-receipts"
  printf '%s' "${MEANDERS_RECEIPT_DIR:-$def}"
}
empty_tree() { git hash-object -t tree /dev/null; }
valid_id() { [[ "$1" =~ ^[A-Za-z0-9._-]{1,64}$ ]]; }
valid_skill() { [[ "$1" =~ ^[a-z0-9-]+$ ]]; }

pipeline_author() {
  [ -n "$1" ] && grep -vE '^[[:space:]]*(#|$)' "${here}/PIPELINE_AUTHORS" \
    | grep -qxF "$1"
}

staged_base() {
  if [ "${MEANDERS_AMEND:-0}" = "1" ]; then
    if git rev-parse -q --verify 'HEAD^' >/dev/null 2>&1; then
      printf 'HEAD^'
    else
      empty_tree
    fi
  elif git rev-parse -q --verify HEAD >/dev/null 2>&1; then
    printf 'HEAD'
  else
    empty_tree
  fi
}

commit_base() {
  if git rev-parse -q --verify "${1}^1" >/dev/null 2>&1; then
    printf '%s^1' "$1"
  else
    empty_tree
  fi
}

skill_path() {
  local s=$1 top
  valid_skill "$s" || return 1
  top=$(git rev-parse --show-toplevel 2>/dev/null) || return 1
  if [ "$s" = "docs" ]; then
    printf '%s/.claude/skills/documentation-review/SKILL.md' "$top"
  else
    printf '%s/.claude/skills/%s-review/SKILL.md' "$top" "$s"
  fi
}

skill_hash() {
  local p
  p=$(skill_path "$1") || return 1
  [ -r "$p" ] || return 1
  sha256sum "$p" | awk '{print $1}'
}

nontext_suffix() { # DIFF_ARGS...
  local bins="" lines tok a b c
  local -a ntok=()
  mapfile -d '' -t ntok < <(git -c core.quotePath=false diff \
    --numstat -z -M "$@" 2>/dev/null) || true
  local i=0 n=${#ntok[@]}
  while [ "$i" -lt "$n" ]; do
    tok=${ntok[i]}
    if [[ "$tok" == $'-\t-\t'* ]]; then
      c=${tok#$'-\t-\t'}
      if [ -z "$c" ]; then
        b=${ntok[i+2]:-}; bins="${bins}${b}"$'\n'; i=$((i + 3)); continue
      fi
      bins="${bins}${c}"$'\n'
    elif [[ "$tok" == *$'\t' ]]; then
      i=$((i + 3)); continue
    fi
    i=$((i + 1))
  done
  lines=$(BINS_NL="$bins" git -c core.quotePath=false diff \
    --raw --no-abbrev -M "$@" 2>/dev/null | awk \
    -v eb1="$EMPTY_B1" -v eb2="$EMPTY_B2" '
    BEGIN {
      n = split(ENVIRON["BINS_NL"], a, "\n")
      for (i=1; i<=n; i++) if (a[i]!="") b[a[i]]=1
    }
    {
      split($0, h, "\t"); split(h[1], f, " ")
      om=substr(f[1],2); nm=f[2]; ob=f[3]; nb=f[4]; st=f[5]
      p=h[2]; if (h[3]!="") p=h[2] "->" h[3]
      p2=(h[3]!="" ? h[3] : h[2])
      nt=0
      if (b[p2]) nt=1
      if (st=="R100") nt=1
      if (ob==nb && om!=nm) nt=1
      if (st=="A" && (nb==eb1 || nb==eb2)) nt=1
      if (st=="D" && (ob==eb1 || ob==eb2)) nt=1
      if (nt) printf "%s %s %s %s\n", st, nm, nb, p
    }' | LC_ALL=C sort)
  [ -n "$lines" ] || return 0
  printf '%s\n' "$lines" | sha256sum | cut -c1-12
}

compute_key() { # [COMMIT_SHA]
  local sha=${1:-} base pid suf
  local -a dargs=()
  if [ -n "$sha" ]; then
    base=$(commit_base "$sha"); dargs=("$base" "$sha")
  else
    base=$(staged_base); dargs=(--cached "$base")
  fi
  pid=$(git diff -U0 --full-index -M "${dargs[@]}" 2>/dev/null \
    | git patch-id --stable | awk '{print $1}')
  suf=$(nontext_suffix "${dargs[@]}")
  if [ -z "$pid" ] && [ -z "$suf" ]; then return 1; fi
  if [ -n "$pid" ] && [ -n "$suf" ]; then
    printf '%s-%s\n' "$pid" "$suf"
  elif [ -n "$pid" ]; then
    printf '%s\n' "$pid"
  else
    printf 'nontext-%s\n' "$suf"
  fi
}

compute_required() { # [COMMIT_SHA] [domain_only] [core_set]
  local sha=${1:-} dom_only=${2:-0} cset=${3:-$CORE} base f lf req dhit
  local -a dargs=() files=()
  if [ -n "$sha" ]; then
    git rev-parse -q --verify "${sha}^{commit}" >/dev/null 2>&1 \
      || die "unknown commit: $sha"
    base=$(commit_base "$sha"); dargs=("$base" "$sha")
  else
    base=$(staged_base); dargs=(--cached "$base")
  fi
  req="privacy-redaction aegis-lessons"
  add_r() { case " $req " in *" $1 "*) ;; *) req="$req $1" ;; esac; }
  mapfile -d '' -t files < <(git diff --name-only -z --no-renames \
    "${dargs[@]}" 2>/dev/null) || die "cannot read diff paths"
  for f in "${files[@]}"; do
    [ -z "$f" ] && continue
    lf=${f,,}; dhit=0
    case "$lf" in
      .claude/skills/*|tools/hooks/*|lefthook.yml|src/*|backend/*|\
      frontend/*|xenforo/*) add_r spec-compliance; dhit=1 ;;&
      docs/methods/*)
        add_r clean-room-ip; add_r policy-guardrail; dhit=1 ;;&
      *.sql|*migration*|*flyway*|*jooq*)
        add_r database-rls; dhit=1 ;;&
      *.java)
        add_r concurrency-idempotency; add_r resilience-fault
        add_r caching-consistency; dhit=1 ;;&
      contracts/*|*controller*|*openapi*|*kafka*|*mcp*)
        add_r api-contract; dhit=1 ;;&
      *build.gradle*|*settings.gradle*|*gradle/*|*libs.versions.toml|\
      *package.json|*pnpm-lock.yaml|*composer.json|*composer.lock)
        add_r supply-chain-license; dhit=1 ;;&
      frontend/*|*.tsx|*.css)
        add_r frontend-state; add_r accessibility-i18n
        add_r operator-ux; dhit=1 ;;&
      xenforo/*|*.php) add_r xenforo-addon; dhit=1 ;;&
      *rank*|*feature*|*eval*) add_r ml-ranking-eval; dhit=1 ;;&
      *.rego|*opa*|*policy*) add_r policy-guardrail; dhit=1 ;;&
      *storage*|*backup*|*pgbackrest*) add_r storage-backup; dhit=1 ;;&
      compose/*|*docker-compose*|*dockerfile*|*dagger/*|.github/*|pipeline/*)
        add_r container-deploy; dhit=1 ;;&
      *parser*|*bbcode*|*tika*|*fuzz*) add_r fuzz-parser; dhit=1 ;;
    esac
    case "$lf" in
      *.java|*.ts|*.tsx|*.php)
        if [ "$dhit" -eq 0 ]; then
          add_r spec-compliance; add_r api-contract
        fi ;;
    esac
  done
  if [ "$dom_only" = "1" ]; then
    printf '%s\n' $req | LC_ALL=C sort -u
  else
    printf '%s\n' $cset $req | LC_ALL=C sort -u
  fi
}

cmd_init() {
  local sess="${MEANDERS_AUTHOR_SESSION:-}" d key f tmpf
  while [ $# -gt 0 ]; do
    case "$1" in
      --author-session)
        [ $# -ge 2 ] || die "missing value for $1"; sess=$2; shift 2 ;;
      *) die "unknown option: $1" ;;
    esac
  done
  valid_id "$sess" || die "invalid or missing author session id"
  key=$(compute_key) || die "empty staged diff; no receipt issued"
  d=$(rdir)
  [ -d "$d" ] && [ -w "$d" ] || die "receipt dir missing or unwritable: $d"
  f="$d/${key}.receipt"
  (
    flock -x 9
    tmpf=$(mktemp "$d/.tmp.XXXXXX")
    printf 'schema=1\npatch_key=%s\nauthor_session=%s\n' \
      "$key" "$sess" > "$tmpf"
    mv "$tmpf" "$f"
  ) 9>"$d/.${key}.lock"
  printf '%s\n' "$key"
}

cmd_record() {
  local skill="" verd="" sess="" d key f h tmpf
  while [ $# -gt 0 ]; do
    case "$1" in
      --skill) [ $# -ge 2 ] || die "missing value"; skill=$2; shift 2 ;;
      --verdict) [ $# -ge 2 ] || die "missing value"; verd=$2; shift 2 ;;
      --session) [ $# -ge 2 ] || die "missing value"; sess=$2; shift 2 ;;
      *) die "unknown option: $1" ;;
    esac
  done
  valid_skill "$skill" || die "invalid skill name: $skill"
  case "$verd" in PASS|FAIL) ;; *) die "verdict must be PASS or FAIL" ;; esac
  valid_id "$sess" || die "invalid session id"
  h=$(skill_hash "$skill") || die "missing SKILL.md for skill: $skill"
  key=$(compute_key) || die "empty staged diff"
  d=$(rdir)
  f="$d/${key}.receipt"
  [ -r "$f" ] && [ -w "$d" ] || die "receipt not initialized: $f"
  (
    flock -x 9
    tmpf=$(mktemp "$d/.tmp.XXXXXX")
    awk -v p="skill=${skill}|" 'index($0, p) != 1' "$f" > "$tmpf"
    printf 'skill=%s|%s|%s|%s\n' "$skill" "$h" "$verd" "$sess" >> "$tmpf"
    mv "$tmpf" "$f"
  ) 9>"$d/.${key}.lock"
}

cmd_verify_staged() {
  local claimed=${1:-} d key f line auth="" s h verd sess need ctok
  local -A shash=() sverd=() ssess=()
  local sk_re='^skill=([a-z0-9-]+)\|([0-9a-f]{64})\|(PASS|FAIL)\|'
  sk_re="${sk_re}([A-Za-z0-9._-]{1,64})\$"
  d=$(rdir)
  [ -d "$d" ] && [ -r "$d" ] || die "receipt dir missing or unreadable: $d"
  key=$(compute_key) || die "empty staged diff; cannot verify receipt"
  need=$(compute_required "" 0)
  if [ -n "$claimed" ]; then
    while IFS= read -r ctok; do
      [ -z "$ctok" ] && continue
      valid_skill "$ctok" || die "invalid claimed skill: $ctok"
      need=$(printf '%s\n%s\n' "$need" "$ctok")
    done <<< "$(printf '%s' "$claimed" | tr ',' '\n')"
    need=$(printf '%s\n' "$need" | grep -v '^$' | LC_ALL=C sort -u)
  fi
  f="$d/${key}.receipt"
  if [ ! -r "$f" ]; then
    local csv; csv=$(printf '%s' "$need" | tr '\n' ',' | sed 's/,$//')
    die "no receipt for staged patch $key; missing skills: $csv"
  fi
  local got_schema=0 got_key=""
  while IFS= read -r line || [ -n "$line" ]; do
    [ -z "$line" ] && die "blank line in receipt"
    if [ "$line" = "schema=1" ]; then got_schema=1
    elif [[ "$line" == patch_key=* ]]; then got_key=${line#patch_key=}
    elif [[ "$line" == author_session=* ]]; then
      auth=${line#author_session=}
    elif [[ "$line" =~ $sk_re ]]; then
      s=${BASH_REMATCH[1]}; h=${BASH_REMATCH[2]}
      verd=${BASH_REMATCH[3]}; sess=${BASH_REMATCH[4]}
      shash[$s]=$h; sverd[$s]=$verd; ssess[$s]=$sess
    else
      die "unrecognized or malformed line in receipt"
    fi
  done < "$f"
  [ "$got_schema" -eq 1 ] && [ "$got_key" = "$key" ] \
    && valid_id "$auth" || die "invalid receipt header"
  local miss="" pairs="" curh
  while IFS= read -r s; do
    [ -z "$s" ] && continue
    curh=$(skill_hash "$s") || die "missing SKILL.md for $s"
    if [ -z "${sverd[$s]:-}" ]; then
      miss="${miss}${miss:+,}${s}"; continue
    fi
    [ "${sverd[$s]}" = "PASS" ] || die "skill $s verdict is ${sverd[$s]}"
    [ "${shash[$s]}" = "$curh" ] \
      || die "SKILL.md hash mismatch for $s (re-run review)"
    if [ "$s" = "adversarial" ] && [ "${ssess[$s]}" = "$auth" ]; then
      die "adversarial session must differ from author_session"
    fi
    pairs="${pairs}${pairs:+,}${s}:$(printf '%s' "$curh" | cut -c1-12)"
  done <<< "$need"
  [ -z "$miss" ] || die "receipt missing required skills: $miss"
  printf 'Review-Receipt: %s\nReview-Skills: %s\n' "$key" "$pairs"
}

genuine_rev() { # MSG [COMMIT_SHA]
  local msg=$1 sha=${2:-} rsha rev par pfx t a b p in
  local -a ch=() tr=()
  rsha=$(printf '%s\n' "$msg" \
    | sed -n 's/^This reverts commit \([0-9a-f]\{7,64\}\).*$/\1/p' | head -1)
  [ -n "$rsha" ] || return 1
  rev=$(git rev-parse -q --verify "${rsha}^{commit}" 2>/dev/null) || return 1
  par="${rev}^1"
  git rev-parse -q --verify "$par" >/dev/null 2>&1 || par=$(empty_tree)
  if [ -n "$sha" ]; then
    pfx="${sha}:"
    mapfile -d '' -t ch < <(git diff --name-only -z --no-renames \
      "$(commit_base "$sha")" "$sha" 2>/dev/null) || return 1
  else
    pfx=":"
    mapfile -d '' -t ch < <(git diff --cached --name-only -z --no-renames \
      "$(staged_base)" 2>/dev/null) || return 1
  fi
  mapfile -d '' -t tr < <(git diff --name-only -z --no-renames \
    "$par" "$rev" 2>/dev/null) || return 1
  for p in "${ch[@]}"; do
    [ -z "$p" ] && continue; in=0
    for t in "${tr[@]}"; do [ "$t" = "$p" ] && { in=1; break; }; done
    [ "$in" -eq 1 ] || return 1
  done
  for t in "${tr[@]}"; do
    [ -z "$t" ] && continue
    a=$(git rev-parse -q --verify "${pfx}${t}" 2>/dev/null) || a=absent
    b=$(git rev-parse -q --verify "${par}:${t}" 2>/dev/null) || b=absent
    [ "$a" = "$b" ] || return 1
  done
  return 0
}

cmd_verify_commit() {
  local sha=${1:-} subj auth parents msg key rcpt skills need s
  [ -n "$sha" ] || die "missing commit sha"
  subj=$(git show -s --format=%s "$sha")
  auth=$(git show -s --format=%ae "$sha")
  parents=$(git rev-list --parents -n 1 "$sha" | wc -w)
  msg=$(git show -s --format=%B "$sha" | tr -d '\r')
  case "$subj" in
    Revert\ \"*)
      pipeline_author "$auth" && genuine_rev "$msg" "$sha" && return 0 ;;
    Merge\ *) [ "$parents" -ge 3 ] && pipeline_author "$auth" && return 0 ;;
  esac
  key=$(compute_key "$sha") || die "commit $sha has empty diff"
  rcpt=$(printf '%s\n' "$msg" | sed -n 's/^Review-Receipt:[[:space:]]*//p' \
    | head -1)
  [ "$rcpt" = "$key" ] \
    || die "commit $sha Review-Receipt mismatch (got '$rcpt', want '$key')"
  skills=$(printf '%s\n' "$msg" | sed -n 's/^Review-Skills:[[:space:]]*//p' \
    | head -1 | tr -d '[:blank:]')
  [ -n "$skills" ] || die "commit $sha missing Review-Skills trailer"
  local gver cset="$CORE"
  gver=$(printf '%s\n' "$msg" \
    | sed -n 's/^Gates-Passed:[[:space:]]*commit@//p' \
    | head -1 | tr -d '[:blank:]')
  [ -n "$gver" ] || die "commit $sha missing Gates-Passed trailer"
  case "$gver" in
    0.[1-6]|0.[1-6].0) cset="$CORE_06" ;;
  esac
  need=$(compute_required "$sha" 0 "$cset")
  while IFS= read -r s; do
    [ -z "$s" ] && continue
    printf ',%s,' "$skills" | grep -Eq ",${s}:[0-9a-f]{12}," \
      || die "commit $sha Review-Skills missing required skill: $s"
  done <<< "$need"
}

cmd=${1:-}; shift || true
case "$cmd" in
  key)
    if [ "${1:-}" = "--commit" ]; then compute_key "${2:-}"
    else compute_key; fi ;;
  required)
    dom=0; sha=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --commit) [ $# -ge 2 ] || die "missing value"; sha=$2; shift 2 ;;
        --domain-only) dom=1; shift ;;
        *) die "unknown option: $1" ;;
      esac
    done
    compute_required "$sha" "$dom" ;;
  skill-hash) skill_hash "${1:-}" ;;
  is-genuine-revert)
    [ -r "${1:-}" ] && genuine_rev "$(tr -d '\r' < "$1")" ;;
  init) cmd_init "$@" ;;
  record) cmd_record "$@" ;;
  verify-staged) cmd_verify_staged "${1:-}" ;;
  verify-commit) cmd_verify_commit "${1:-}" ;;
  *) die "usage: review-receipt.sh <key|required|init|record|verify-*>" ;;
esac
