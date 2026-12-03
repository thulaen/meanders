# Commit context and rules R6 (cited parts) and R7 (Spec trailer).
# REQ: REQ-23-065
# REQ: REQ-23-071
# REQ: REQ-23-073
# REQ: REQ-23-081
# REQ: REQ-23-091
# Sourced by check-readiness.sh. The checked change is either the staged
# index (--message) or one commit (--commit); both build the same context:
# MSG, EMAIL, MERGING, OLDREF, CH_ST, CH_P, CITED and the loaded tree.

EMPTY_TREE=""

# read_changes DIFFARGS...: name-status pairs, NUL-separated, into the
# arrays CH_ST (status) and CH_P (path). Names are never quoted or split.
read_changes() {
  local -a raw=()
  local n i
  CH_ST=(); CH_P=()
  mapfile -d '' -t raw < <(git diff --name-status -z --no-renames "$@" \
    2>/dev/null && printf '%s\0' "$END_MARK")
  n=${#raw[@]}
  { [ "$n" -ge 1 ] && [ "${raw[n-1]}" = "$END_MARK" ]; } \
    || die2 "cannot read the diff"
  for ((i = 0; i + 2 < n; i += 2)); do
    CH_ST+=("${raw[i]}"); CH_P+=("${raw[i+1]}")
  done
}

# is_amend: does this commit-msg run belong to git commit --amend? The
# nearest git process above the hook is inspected, and only when it works
# in this repository (an outer commit that runs the tests does not count).
# The arguments are read NUL-separated; the value of -m, --message, -F and
# --file is skipped, so a message line --amend never counts, and the
# abbreviations --am to --amend match. READINESS_AMEND=1 is a test-only
# override for hosts without /proc; it always prints a warning.
is_amend() {
  local pid=$$ i cwd n k a skip=0 seen=0
  local -a av=()
  if [ "${MEANDERS_AMEND:-0}" = "1" ]; then return 0; fi
  if [ -n "${READINESS_AMEND:-}" ]; then
    printf 'readiness: warning READINESS_AMEND is set: test-only\n' >&2
    [ "$READINESS_AMEND" = 1 ] && return 0
  fi
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
    pid=$(sed -n 's/^PPid:[[:space:]]*//p' "/proc/${pid}/status" \
      2>/dev/null) || return 1
    [ -n "$pid" ] && [ "$pid" -gt 1 ] || return 1
    mapfile -d '' -t av < "/proc/${pid}/cmdline" 2>/dev/null || return 1
    case ${av[0]:-} in
      git|*/git) ;;
      *) continue ;;
    esac
    cwd=$(readlink "/proc/${pid}/cwd" 2>/dev/null) || return 1
    case $cwd in "$top"|"$top"/*) ;; *) return 1 ;; esac
    n=${#av[@]}
    for ((k = 1; k < n; k++)); do
      a=${av[k]}
      if [ "$skip" -eq 1 ]; then skip=0; continue; fi
      case $a in
        --) break ;;
        commit) seen=1 ;;
        -m|--message|-F|--file) skip=1 ;;
        --am|--ame|--amen|--amend) [ "$seen" -eq 1 ] && return 0 ;;
        -[!-]*[mF]) skip=1 ;;
      esac
    done
    return 1
  done
  return 1
}

# context_staged MSGFILE
context_staged() {
  EMPTY_TREE=$(git hash-object -t tree /dev/null) || die2 "no empty tree"
  [ -r "$1" ] || die2 "message file is unreadable" "$1"
  MSG=$(clean_msg < "$1")
  PFX=":"; SRC=index
  OLDREF=""
  if git rev-parse -q --verify HEAD >/dev/null 2>&1; then
    OLDREF=HEAD
    if is_amend; then
      OLDREF=""
      git rev-parse -q --verify 'HEAD^' >/dev/null 2>&1 && OLDREF='HEAD^'
    fi
  fi
  EMAIL=$(git config user.email || true)
  MERGING=0
  git rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1 && MERGING=1
  read_changes --cached "${OLDREF:-$EMPTY_TREE}"
}

# context_commit SHA
context_commit() {
  local parents
  EMPTY_TREE=$(git hash-object -t tree /dev/null) || die2 "no empty tree"
  SHA=$(git rev-parse -q --verify "${1}^{commit}" 2>/dev/null) \
    || die2 "unknown commit" "$1"
  PFX="${SHA}:"; SRC=commit
  MSG=$(git show -s --format=%B "$SHA" | clean_msg) \
    || die2 "cannot read the commit message" "$SHA"
  EMAIL=$(git show -s --format=%ae "$SHA")
  parents=$(git rev-list --parents -n 1 "$SHA" | wc -w)
  MERGING=0
  [ "$parents" -ge 3 ] && MERGING=1
  OLDREF=""
  [ "$parents" -ge 2 ] && OLDREF="${SHA}^1"
  read_changes "${OLDREF:-$EMPTY_TREE}" "$SHA"
}

# genuine_revert SHA: is the checked change a full revert of commit SHA?
# Every changed path must be a path SHA touched, and every touched path
# must hold in the checked tree its blob in the parent of SHA (absent when the
# parent lacks it). Anything else is judged as an ordinary commit.
genuine_revert() {
  local par="${1}^1" n i p t a b in
  local -a raw=() T=()
  git rev-parse -q --verify "$par" >/dev/null 2>&1 || par=$EMPTY_TREE
  mapfile -d '' -t raw < <(git diff --name-only -z --no-renames \
    "$par" "$1" 2>/dev/null && printf '%s\0' "$END_MARK")
  n=${#raw[@]}
  { [ "$n" -ge 1 ] && [ "${raw[n-1]}" = "$END_MARK" ]; } \
    || die2 "cannot read the reverted commit" "$1"
  T=("${raw[@]:0:n-1}")
  for p in "${CH_P[@]}"; do
    in=0
    for t in "${T[@]}"; do
      if [ "$t" = "$p" ]; then in=1; break; fi
    done
    [ "$in" -eq 1 ] || return 1
  done
  for t in "${T[@]}"; do
    a=$(git rev-parse -q --verify "${PFX}${t}" 2>/dev/null) || a=absent
    b=$(git rev-parse -q --verify "${par}:${t}" 2>/dev/null) || b=absent
    [ "$a" = "$b" ] || return 1
  done
  return 0
}

# revert_sha: prints the full id named by the This reverts line.
revert_sha() {
  local rsha
  rsha=$(printf '%s\n' "$MSG" \
    | sed -n 's/^This reverts commit \([0-9a-f]\{7,64\}\).*$/\1/p' | head -1)
  [ -n "$rsha" ] || return 1
  git rev-parse -q --verify "${rsha}^{commit}" 2>/dev/null
}

# A merge or revert commit by a pipeline author is exempt (return 0). A
# merge needs a real merge, so a Merge subject alone does not exempt.
is_exempt() {
  local subject r
  subject=$(printf '%s\n' "$MSG" | sed -n '1p')
  case $subject in
    Revert\ \"*)
      is_pipeline "$EMAIL" || return 1
      r=$(revert_sha) && genuine_revert "$r" && return 0 ;;
    Merge\ *) [ "$MERGING" = 1 ] && is_pipeline "$EMAIL" && return 0 ;;
  esac
  return 1
}

# classify: fills CODE_ST and CODE_P (R7 and R8), HOOK_P (R11).
classify() {
  local i p
  CODE_ST=(); CODE_P=(); HOOK_P=()
  for i in "${!CH_P[@]}"; do
    p=${CH_P[i]}
    if is_hook_path "$p"; then HOOK_P+=("$p"); fi
    if is_code "$p" && ! is_ignored "$p"; then
      CODE_ST+=("${CH_ST[i]}"); CODE_P+=("$p")
    fi
  done
}

# trailer_ids MESSAGE: prints the IDs of the Spec trailer.
trailer_ids() {
  local raw
  raw=$(printf '%s\n' "$1" | sed -n 's/^Spec:[[:space:]]*//p' | head -1)
  printf '%s\n' "$raw" | tr ',' ' ' | tr -s '[:space:]' '\n' \
    | grep -v '^$' || true
}

# cited_ids: sets CITED (space-separated, valid format only) and REVERT,
# and reports a missing, repeated or malformed trailer (R7). A revert is a
# commit whose subject starts with Revert " and whose message has the line
# This reverts commit <sha> and whose change is a genuine full revert of it
# (genuine_revert); only then do the IDs come from that commit, and when it
# has no Spec trailer the revert's own single trailer is used.
cited_ids() {
  local ids i reverted rsha body subject
  CITED=""; REVERT=0
  subject=$(printf '%s\n' "$MSG" | sed -n 1p)
  rsha=$(printf '%s\n' "$MSG" \
    | sed -n 's/^This reverts commit \([0-9a-f]\{7,64\}\).*$/\1/p' | head -1)
  case $subject in
    Revert\ \"*)
      if [ -z "$rsha" ]; then
        viol R7 message 1 \
          "Revert subject has no 'This reverts commit <sha>' line"
      else
        reverted=$(git rev-parse -q --verify "${rsha}^{commit}" \
          2>/dev/null) || reverted=""
        if [ -z "$reverted" ]; then
          viol R7 message 1 "the reverted commit cannot be found"
          return 0
        fi
        genuine_revert "$reverted" && REVERT=1
      fi ;;
  esac
  ids=""
  if [ "$REVERT" -eq 1 ]; then
    body=$(git show -s --format=%B "$reverted" | tr -d '\r')
    ids=$(trailer_ids "$body")
  fi
  if [ -z "$ids" ]; then
    SPEC_N=$(printf "%s\n" "$MSG" | grep -c "^Spec:" || true)
    ids=$(trailer_ids "$MSG")
    if [ "$SPEC_N" -eq 0 ] || [ -z "$ids" ]; then
      viol R7 message 1 "no Spec trailer with IDs for a code change"
      return 0
    fi
    if [ "$SPEC_N" -gt 1 ]; then
      viol R7 message 1 "more than one Spec trailer"; return 0
    fi
  fi
  for i in $ids; do
    if printf '%s\n' "$i" | grep -qE "^${ID_RE}\$"; then
      case " $CITED " in *" $i "*) ;; *) CITED="${CITED:+$CITED }$i" ;; esac
    else
      viol R7 message 1 "malformed ID in the Spec trailer"
    fi
  done
}

# spec_of_id ID: the spec part file of an ID, or nothing.
spec_of_id() {
  local part=${1#REQ-} pat f
  part=${part%%-*}
  case $part in
    A) pat='docs/spec/appendix-a*.md' ;;
    [CLM]*) pat="docs/methods/${part}-*.md" ;;
    *) pat="docs/spec/${part}-*.md" ;;
  esac
  for f in "${SPEC_ARR[@]}"; do
    # shellcheck disable=SC2254
    case $f in $pat) printf '%s' "$f"; return 0 ;; esac
  done
  return 1
}

# rule_cited: every cited ID exists, is not withdrawn and sits in an
# approved part (R7, R6).
rule_cited() {
  local id row sf info cls ln
  for id in $CITED; do
    row=$(printf '%s\n' "$ROWS" | awk -F'\t' -v id="$id" \
      '$3 == id { print; exit }')
    if [ -z "$row" ]; then
      viol R7 message 1 "$id is unknown"; continue
    fi
    case $(printf '%s' "$row" | cut -f4) in
      Withdrawn:*) viol R7 message 1 "$id is withdrawn"; continue ;;
    esac
    sf=$(spec_of_id "$id") || sf=""
    if [ -z "$sf" ]; then
      viol R6 message 1 "$id has no spec part"; continue
    fi
    info=$(printf '%s\n' "$SPECINFO" | awk -F'\t' -v f="$sf" \
      '$1 == "S" && $2 == f { print $3 "\t" $4; exit }')
    cls=${info%%$'\t'*}; ln=${info#*$'\t'}
    if [ "$cls" != A ]; then
      viol R6 "$sf" "${ln:-1}" "$id is cited but its part is not Approved"
    fi
  done
}
