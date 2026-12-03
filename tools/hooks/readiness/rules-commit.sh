# Commit rules R8 to R11 and the commit-mode driver (part 23).
# REQ: REQ-23-066
# REQ: REQ-23-067
# REQ: REQ-23-068
# REQ: REQ-23-071
# REQ: REQ-23-073
# REQ: REQ-23-081
# REQ: REQ-23-089
# Sourced by check-readiness.sh after commit.sh.

# R8 for one file: reads the file on stdin. The file name (for messages)
# comes through the environment so that no backslash is changed.
read -r -d '' AWK_R8 <<'EOF' || true
BEGIN {
  f = ENVIRON["RD_FILE"]
  re = m "[ \t]*REQ: " idre "([^0-9A-Za-z-]|$)"
}
{
  if (match($0, re)) {
    s = substr($0, RSTART, RLENGTH); sub(/^.*REQ: /, "", s)
    match(s, "^" idre)
    id = substr(s, 1, RLENGTH)
    if (index(cited, " " id " ")) ok = 1
    else vio("R8", f, FNR, id " is annotated but not cited in the trailer")
  }
}
END {
  if (!ok) vio("R8", f, 1, "no annotation naming a cited ID")
  exit viol
}
EOF

rule_annotations() {
  local i p m content
  for i in "${!CODE_P[@]}"; do
    p=${CODE_P[i]}
    [ "${CODE_ST[i]}" != D ] || continue
    m=$(marker_of "$p")
    [ -n "$m" ] || continue
    content=$(new_show "$p") || die2 "file is unreadable" "$p"
    printf '%s\n' "$content" | RD_FILE=$(shown "$p") awk -v q=0 -v m="$m" \
      -v idre="$ID_RE" -v cited=" $CITED " "${AWK_VIO}"$'\n'"${AWK_R8}"
    awk_rc $? "$(shown "$p")"
  done
}

# annotated PATH ID: does the file hold an annotation of ID? Reads only the
# checked tree: a test that is deleted or moved away does not count.
annotated() {
  local p=$1 id=$2 m body
  m=$(marker_of "$p")
  [ -n "$m" ] || return 1
  body=$(new_show "$p") || return 1
  printf '%s\n' "$body" \
    | grep -Eq -e "${m}[[:space:]]*REQ: ${id}([^0-9A-Za-z-]|\$)"
}

# grep_paths ARRAY ID WHERE: paths of one tree whose text names the ID.
# WHERE is --cached (the index) or a commit. Names are NUL-separated.
grep_paths() {
  declare -n _gp_out=$1
  local id=$2 where=$3 n i p
  local -a raw=()
  mapfile -d '' -t raw < <(
    if [ "$where" = --cached ]; then
      git grep --cached -z -l -F -e "REQ: $id" 2>/dev/null
    else
      git grep -z -l -F -e "REQ: $id" "$where" 2>/dev/null
    fi
    [ $? -le 1 ] && printf '%s\0' "$END_MARK")
  n=${#raw[@]}
  { [ "$n" -ge 1 ] && [ "${raw[n-1]}" = "$END_MARK" ]; } || return 2
  for ((i = 0; i < n - 1; i++)); do
    p=${raw[i]}
    [ "$where" = --cached ] || p=${p#"${where}:"}
    _gp_out+=("$p")
  done
}

rule_tests() { # R9
  local id p found where
  local -a paths
  for id in $CITED; do
    found=0; paths=()
    where=--cached
    [ "$SRC" = index ] || where=$SHA
    grep_paths paths "$id" "$where" || die2 "cannot search the tests" "$id"
    for p in "${paths[@]}"; do
      is_test_path "$p" && annotated "$p" "$id" && { found=1; break; }
    done
    [ "$found" -eq 1 ] \
      || viol R9 message 1 "$id has no annotation in a test file"
  done
}

rule_code_column() { # R10
  local id row f l code newrow oldrow
  for id in $CITED; do
    row=$(printf '%s\n' "$ROWS" | awk -F'\t' -v id="$id" \
      '$3 == id { print; exit }')
    [ -n "$row" ] || continue
    f=$(printf '%s' "$row" | cut -f1)
    l=$(printf '%s' "$row" | cut -f2)
    code=$(printf '%s' "$row" | cut -f8)
    case ${code,,} in
      "none yet"|""|"-")
        viol R10 "$f" "$l" "$id Code cell is still unset" ;;
    esac
    newrow=$(new_show "$f" | grep -E "^\|[[:space:]]*${id}[[:space:]]*\|" \
      | head -1 || true)
    oldrow=$(old_show "$f" | grep -E "^\|[[:space:]]*${id}[[:space:]]*\|" \
      | head -1 || true)
    [ "$newrow" != "$oldrow" ] \
      || viol R10 "$f" "$l" "$id traceability row is not staged"
  done
}

rule_approval() { # R11
  local n val num adr body f cnt
  local -a all=()
  n=$(printf '%s\n' "$MSG" | grep -c '^Owner-Approval:' || true)
  if [ "$n" -eq 0 ]; then
    viol R11 message 1 "hook or skill change has no Owner-Approval trailer"
    return 0
  fi
  if [ "$n" -gt 1 ]; then
    viol R11 message 1 "more than one Owner-Approval trailer"; return 0
  fi
  val=$(printf '%s\n' "$MSG" | sed -n 's/^Owner-Approval:[[:space:]]*//p' \
    | head -1 | tr -d '[:space:]')
  if ! printf '%s\n' "$val" | grep -qE '^ADR-[0-9]{4}$'; then
    viol R11 message 1 "Owner-Approval trailer is not of the form ADR-NNNN"
    return 0
  fi
  num=${val#ADR-}
  list_into all docs/adr || die2 "cannot list" docs/adr
  adr=""; cnt=0
  for f in "${all[@]}"; do
    if [[ $f =~ ^docs/adr/${num}-[^/]*\.md$ ]]; then
      adr=$f; cnt=$((cnt + 1))
    fi
  done
  if [ "$cnt" -eq 0 ]; then
    viol R11 message 1 "$val not found (docs/adr/${num}-*.md)"; return 0
  fi
  if [ "$cnt" -gt 1 ]; then
    viol R11 message 1 "$val matches more than one file in docs/adr"
    return 0
  fi
  body=$(old_show "$adr") || {
    viol R11 "$adr" 1 "$val is not in the parent commit"; return 0; }
  if [ "$(new_show "$adr")" != "$body" ]; then
    viol R11 "$adr" 1 "$val is changed by this commit"; return 0
  fi
  if ! printf '%s\n' "$body" | grep -qE '^Status: Accepted[[:space:]]*$'; then
    viol R11 "$adr" 1 "$val does not have the line Status: Accepted"
  elif ! printf '%s\n' "$body" | grep -q '^Decided by: Owner'; then
    viol R11 "$adr" 1 "$val has no line starting Decided by: Owner"
  fi
}

# The commit-mode driver: R6 to R11 on one change and its message.
commit_rules() {
  classify
  if [ "${#CODE_P[@]}" -eq 0 ] && [ "${#HOOK_P[@]}" -eq 0 ]; then
    return 0
  fi
  load_tree 1
  REVERT=0
  cited_ids
  rule_cited
  if [ "$REVERT" -eq 0 ] && [ -n "$CITED" ]; then
    rule_annotations
    rule_tests
    rule_code_column
  fi
  [ "${#HOOK_P[@]}" -eq 0 ] || rule_approval
  rule_r13
}

# commit_exemptions: the baseline check and the exemptions shared by the
# two commit modes. Exits 0 for exempt commits.
commit_exemptions() {
  read_baseline
  read_ignore
  if [ "$SRC" = commit ]; then
    git merge-base --is-ancestor "$SHA" "$BASE" 2>/dev/null
    case $? in
      0) exit 0 ;;
      1) ;;
      *) die2 "cannot compare with the baseline" "$lib/BASELINE" ;;
    esac
  fi
  if is_exempt; then exit 0; fi
}
