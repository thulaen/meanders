# Shared helpers of the readiness check (part 23). Sourced, never run.
# REQ: REQ-23-063
# REQ: REQ-23-072
# REQ: REQ-23-073
# REQ: REQ-23-081
# REQ: REQ-23-091
# REQ: REQ-23-092
# REQ: REQ-23-093
# Reads the staged index (or one commit's tree), never the working tree.
# A violation prints one line: readiness: <rule> <file>:<line> <message>.
# The functions below exit 2 only when called from the main shell; inside
# $(...) callers test the status and call die2 themselves.

FAIL=0
PFX=":"        # ":" reads the index, "<sha>:" reads one commit
SRC=index      # index or commit
SHA=""
OLDREF=""      # the parent tree-ish, empty when there is none
END_MARK=$'\001END'

shown() { printf '%s' "${1//[$'\t\n\r']/?}"; } # a name safe to print
viol() { # RULE FILE LINE MESSAGE
  printf 'readiness: %s %s:%s %s\n' "$1" "$(shown "$2")" "$3" "$4" >&2
  FAIL=1
}
die2() { # MESSAGE [FILE]: the check could not run (fail closed)
  local f=${2:-readiness}
  printf 'readiness: E0 %s:0 %s\n' \
    "$(shown "${f#"${top:-/none}/"}")" "$1" >&2
  exit 2
}
awk_rc() { # STATUS NAME: 0 pass, 1 rule failed, anything else is fatal
  case $1 in
    0) ;;
    1) FAIL=1 ;;
    *) die2 "$2 could not run" "$2" ;;
  esac
}

new_show() { # PATH: content of a file in the checked tree
  git show "${PFX}$1" 2>/dev/null | tr -d '\r'
  return "${PIPESTATUS[0]}"
}
old_show() { # PATH: content of a file in the parent tree
  [ -n "$OLDREF" ] || return 1
  git show "${OLDREF}:$1" 2>/dev/null | tr -d '\r'
  return "${PIPESTATUS[0]}"
}
# read_nul_cmd ARRAY MAX_OK CMD [ARGS...]: run CMD writing NUL-separated output
# to a temp file under ${TMPDIR:-/srv/data/meanders/tmp} (avoids /dev/fd on
# AWS Lambda). Appends END_MARK when exit status <= MAX_OK, then reads ARRAY.
read_nul_cmd() {
  declare -n _rnc_out=$1
  local max_ok=$2 td tf rc=0
  shift 2
  _rnc_out=()
  td=${TMPDIR:-/srv/data/meanders/tmp}
  mkdir -p "$td" 2>/dev/null || return 1
  tf=$(mktemp "${td}/readiness.XXXXXX" 2>/dev/null) || return 1
  "$@" > "$tf" 2>/dev/null || rc=$?
  if [ "$rc" -le "$max_ok" ]; then
    printf '%s\0' "$END_MARK" >> "$tf" || { rm -f "$tf"; return 1; }
  fi
  mapfile -d '' -t _rnc_out < "$tf" || { rm -f "$tf"; return 1; }
  rm -f "$tf"
  return 0
}
# list_into ARRAY DIR: every file below DIR in the checked tree, read
# NUL-separated so that no name is quoted or split. Returns 1 on a git error.
list_into() {
  declare -n _li_out=$1
  local -a raw=()
  local n
  if [ "$SRC" = index ]; then
    read_nul_cmd raw 0 git ls-files -z --cached -- "$2" || return 1
  else
    read_nul_cmd raw 0 git ls-tree -r -z --name-only "$SHA" -- "$2" \
      || return 1
  fi
  n=${#raw[@]}
  { [ "$n" -ge 1 ] && [ "${raw[n-1]}" = "$END_MARK" ]; } || return 1
  _li_out=("${raw[@]:0:n-1}")
}
slurp() { # PATH...: every file behind a marker line; 1 when unreadable
  local f c
  for f in "$@"; do
    case $f in
      *$'\t'*|*$'\n'*)
        printf 'readiness: E0 %s:0 file name is not supported\n' \
          "$(shown "$f")" >&2
        return 1 ;;
    esac
    if ! c=$(new_show "$f"); then
      printf 'readiness: E0 %s:0 file is unreadable\n' "$f" >&2
      return 1
    fi
    printf '\001%s\n%s\n' "$f" "$c"
  done
}
# Messages: comment lines and carriage returns are dropped (git does too).
clean_msg() { tr -d '\r' | grep -v '^#' || true; }

is_pipeline() { # EMAIL
  local list=${here}/PIPELINE_AUTHORS
  [ -r "$list" ] || die2 "PIPELINE_AUTHORS is unreadable" "$list"
  [ -n "$1" ] || return 1
  grep -vE '^[[:space:]]*(#|$)' "$list" | grep -qxF "$1"
}

read_baseline() { # sets BASE; fails closed on a bad file
  local f=${lib}/BASELINE
  [ -r "$f" ] || die2 "BASELINE is missing or unreadable" "$f"
  BASE=$(tr -d '[:space:]' < "$f")
  case $BASE in
    *[!0-9a-f]*|'') die2 "BASELINE is not a commit id" "$f" ;;
  esac
  case ${#BASE} in
    40|64) ;;
    *) die2 "BASELINE is not a full commit id" "$f" ;;
  esac
  git cat-file -e "${BASE}^{commit}" 2>/dev/null \
    || die2 "BASELINE names a commit that does not exist" "$f"
}

read_ignore() { # fills IGNORE with the globs of ignore.txt
  local f=${lib}/ignore.txt
  [ -r "$f" ] || die2 "ignore.txt is missing or unreadable" "$f"
  IGNORE=$(grep -vE '^[[:space:]]*(#|$)' "$f" | tr -d '\r' || true)
}
is_ignored() { # PATH
  local pat
  while IFS= read -r pat; do
    [ -n "$pat" ] || continue
    # shellcheck disable=SC2254
    case ${1,,} in ${pat,,}) return 0 ;; esac
  done <<< "$IGNORE"
  return 1
}
is_lefthook_cfg() { # PATH: a lefthook configuration file, not a document
  local p=${1,,} b
  b=${p##*/}
  case $b in *lefthook*) ;; *) return 1 ;; esac
  case $p in docs/*) return 1 ;; esac
  case $b in
    *.md) return 1 ;;
    *.yml|*.yaml|*.toml|*.json) return 0 ;;
  esac
  b=${b#"${b%%[!.]*}"}
  case $b in *.*) return 1 ;; esac
  return 0
}
is_code() { # PATH: the R7 definition of code
  local p=${1,,} b=${1,,}
  b=${b##*/}
  case $p in
    src/*|backend/*|frontend/*|xenforo/*|pipeline/*|tools/*) return 0 ;;
    compose/*|contracts/*|.claude/*|.github/*) return 0 ;;
    .githooks|.githooks/*|*/.githooks|*/.githooks/*) return 0 ;;
  esac
  case $b in
    dockerfile*|docker-compose*|build.gradle*|*libs.versions.toml) return 0 ;;
    settings.gradle*|package.json|composer.json) return 0 ;;
    *.java|*.ts|*.tsx|*.php|*.css|*.sql|*.sh|*.rego) return 0 ;;
  esac
  is_lefthook_cfg "$1" && return 0
  return 1
}
is_hook_path() { # PATH: files that need the owner's approval (R11)
  is_lefthook_cfg "$1" && return 0
  case ${1,,} in
    .claude/skills|.claude/skills/*|.claude/hooks|.claude/hooks/*) return 0 ;;
    tools/hooks|tools/hooks/*) return 0 ;;
    .claude/settings.json|.claude/settings.local.json) return 0 ;;
    .githooks|.githooks/*|*/.githooks|*/.githooks/*) return 0 ;;
  esac
  return 1
}
is_test_path() { # PATH: the R9 definition of a test file
  case ${1,,} in
    src/test/*|*/tests/*|*.test.*|*.spec.*) return 0 ;;
  esac
  case $1 in *Test.java) return 0 ;; esac
  return 1
}
marker_of() { # PATH: regex of the comment opener for the file type
  local b=${1,,}
  case ${b##*/} in
    dockerfile*|gate_version) printf '#' ;;
    *.java|*.ts|*.tsx|*.php|*.gradle|*.kts) printf '//' ;;
    *.css) printf '/[*]' ;;
    *.sql) printf '%s' '--' ;;
    *.sh|*.yml|*.yaml|*.rego|*.toml) printf '#' ;;
    *) printf '' ;;
  esac
}
FAM_RE='C([1-9]|1[0-9]|20)|L([1-9]|[12][0-9]|30)|M([1-9]|1[0-9]|20)'
ID_RE="REQ-(([0-9][0-9])|A|${FAM_RE})-[0-9][0-9][0-9]"
