# Loads the traceability rows and the spec parts (part 23).
# REQ: REQ-23-064
# REQ: REQ-23-081
# REQ: REQ-23-082
# REQ: REQ-23-083
# Sourced by check-readiness.sh. Sets SPEC_ARR, TRACE_ARR, TRACE_BUF,
# SPEC_BUF, ROWS and SPECINFO. ROWS has one tab-separated line per row:
# file, line, id, requirement, section, tests, edge cases, code.

read -r -d '' AWK_VIO <<'EOF' || true
function vio(r, f, l, m) {
  if (q) return
  printf "readiness: %s %s:%s %s\n", r, f, l, m > "/dev/stderr"
  viol = 1
}
function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
EOF

# R1 (header and cell count): every file has the exact header HDR; split
# every row of every table whose header starts ID.
read -r -d '' AWK_ROWS <<'EOF' || true
function endf(   b) {
  if (file == "" || hdr) return
  b = file; sub(/^.*\//, "", b)
  if (b ~ /^(README|OWNER-DECISIONS|CROSS-PART|overlaps-reviewed)\.md$/)
    return
  vio("R1", file, 1, "no table header " HDR)
}
/^\001/ { endf(); file = substr($0, 2); ln = 0; intab = 0; hdr = 0; next }
{
  ln++
  line = $0
  sub(/[ \t]+$/, "", line)
  if (line == HDR) hdr = 1
  if (line ~ /^\|[ \t]*ID[ \t]*\|/) { intab = 1; next }
  if (line !~ /^\|/) { intab = 0; next }
  if (!intab) next
  if (line ~ /^\|[ \t:|-]+$/) next
  gsub(/\\\|/, "\002", line)
  sub(/^\|/, "", line)
  sub(/\|$/, "", line)
  n = split(line, c, "|")
  if (n != 6) {
    vio("R1", file, ln, "row has " n " cells (need 6)")
    next
  }
  out = file "\t" ln
  for (i = 1; i <= 6; i++) {
    v = trim(c[i]); gsub(/\002/, "|", v); gsub(/\t/, " ", v)
    out = out "\t" v
  }
  print out
}
END { endf(); exit viol }
EOF

# Spec parts: status line (R6), headings and the open questions (R3).
read -r -d '' AWK_SPEC <<'EOF' || true
function endfile() {
  if (file == "") return
  if (!hasstatus) vio("R6", file, 1, "no Status line")
  if (ismeth) return
  if (!hasoq) vio("R3", file, 1, "no Open questions section")
  else if (pending) vio("R3", file, oqline, "Open questions section is empty")
}
/^\001/ {
  endfile()
  file = substr($0, 2); ln = 0; fence = 0
  ismeth = (file ~ /^docs\/methods\//)
  hasstatus = 0; hasoq = 0; pending = 0
  next
}
{
  ln++
  line = $0
  if (line ~ /^(```|~~~)/) { fence = !fence; next }
  if (fence) next
  if (!hasstatus && line ~ /^Status:/) {
    hasstatus = 1
    s = line; sub(/^Status:[ \t]*/, "", s)
    if (s ~ /^Approved/) cls = "A"
    else if (s ~ /^(Amended, pending owner review|Draft for owner review)/)
      cls = "P"
    else cls = "X"
    print "S\t" file "\t" cls "\t" ln
    if (cls == "X") vio("R6", file, ln, "status is not an allowed status")
    next
  }
  if (line ~ /^#+[ \t]/) {
    h = line; sub(/^#+[ \t]+/, "", h); sub(/[ \t]+$/, "", h)
    if (pending) { vio("R3", file, oqline, "Open questions section is empty") }
    pending = 0
    h = tolower(h)
    print "H\t" file "\t" h
    if (ismeth && line ~ /^###[ \t]+[CLM][0-9]+\.[0-9]+/)
      print "M\t" file "\t" h
    if (!ismeth && line ~ /^## / && h == "open questions") {
      hasoq = 1; pending = 1; oqline = ln
    }
    next
  }
  if (pending && line !~ /^[ \t]*$/) {
    pending = 0
    if (line !~ /^(Open questions: none|None)/)
      vio("R3", file, oqline, "Open questions do not start with none")
  }
}
END { endfile(); exit viol }
EOF

# R1 (ids), R2 and R5 on the rows, with the spec headings as H lines.
read -r -d '' AWK_ROWRULES <<'EOF' || true
function haveheading(sf, item,   k) {
  for (k = 1; k <= nh[sf]; k++) if (index(hd[sf, k], item) > 0) return 1
  return 0
}
$1 == "S" { hs[$2] = 1; next }
$1 == "H" { nh[$2]++; hd[$2, nh[$2]] = $3; hs[$2] = 1; next }
$1 == "M" { nm[$2]++; mh[$2, nm[$2]] = $3; next }
{
  f = $1; l = $2; id = $3
  ism = (f ~ /^docs\/traceability\/methods\//)
  base = f; sub(/^.*\//, "", base)
  if (ism) {
    fam = base; sub(/-.*/, "", fam)
    idok = (fam ~ "^(" famre ")$" && id ~ ("^REQ-" fam "-[0-9][0-9][0-9]$"))
    sf = "docs/methods/" base
  } else {
    idok = (id ~ /^REQ-([0-9][0-9]|A)-[0-9][0-9][0-9]$/)
    sf = "docs/spec/" base
  }
  if (!idok) {
    vio("R1", f, l, "malformed ID")
  } else if (id in first) {
    vio("R1", f, l, "duplicate ID " id " (first at " first[id] ")")
  } else {
    first[id] = f ":" l
    if (f == pf && id < prev) vio("R1", f, l, "ID " id " is not rising")
    pf = f; prev = id
  }
  if ($4 !~ /^Withdrawn:/) {
    t = tolower($6); e = tolower($7)
    if (t ~ /^(|none|-|tbd)$/)
      vio("R2", f, l, id " Test cases cell is empty or a placeholder")
    if (e ~ /^(|none|-|tbd)$/)
      vio("R2", f, l, id " Edge cases cell is empty or a placeholder")
  }
  if (!(sf in hs)) {
    if (!(f in warned)) vio("R5", f, l, "no spec part with this name")
    warned[f] = 1
    next
  }
  if (ism) used_mf[sf] = f
  ns = split($5, items, /[;,]/); okall = 1; any = 0
  for (i = 1; i <= ns; i++) {
    it = tolower(trim(items[i]))
    if (it == "") continue
    any = 1
    if (!haveheading(sf, it)) okall = 0
    if (ism && $4 !~ /^Withdrawn:/) {
      for (k = 1; k <= nm[sf]; k++)
        if (index(mh[sf, k], it) > 0) cov[sf, k] = 1
    }
  }
  if (!any) vio("R5", f, l, id " Section cell is empty")
  else if (!okall) vio("R5", f, l, id " Section is not a heading of the part")
}
END {
  for (sf in used_mf) {
    for (k = 1; k <= nm[sf]; k++) {
      if (!((sf SUBSEP k) in cov))
        vio("R5", used_mf[sf], 1, "method heading not covered: " mh[sf, k])
    }
  }
  exit viol
}
EOF

TRACE_HDR="| ID | Requirement | Section | Test cases | Edge cases | Code |"
load_tree() { # QUIET (1 hides R1, R3 and R6 findings of the status scan)
  local q=$1 f
  local -a all=()
  TRACE_ARR=(); SPEC_ARR=()
  list_into all docs/traceability || die2 "cannot list" docs/traceability
  for f in "${all[@]}"; do
    case ${f,,} in *.md) TRACE_ARR+=("$f") ;; esac
  done
  [ "${#TRACE_ARR[@]}" -gt 0 ] \
    || die2 "docs/traceability has no files" docs/traceability
  list_into all docs/spec || die2 "cannot list" docs/spec
  for f in "${all[@]}"; do
    [[ $f =~ ^docs/spec/([0-9][0-9]-|appendix-a)[^/]*\.md$ ]] \
      && SPEC_ARR+=("$f")
  done
  [ "${#SPEC_ARR[@]}" -gt 0 ] || die2 "docs/spec has no parts" docs/spec
  all=()
  if list_into all docs/methods; then
    for f in "${all[@]}"; do
      [[ $f =~ ^docs/methods/(${FAM_RE})-[^/]*\.md$ ]] && SPEC_ARR+=("$f")
    done
  fi
  TRACE_BUF=$(slurp "${TRACE_ARR[@]}") || exit 2
  SPEC_BUF=$(slurp "${SPEC_ARR[@]}") || exit 2
  ROWS=$(printf '%s\n' "$TRACE_BUF" \
    | awk -v q="$q" -v HDR="$TRACE_HDR" "${AWK_VIO}"$'\n'"${AWK_ROWS}")
  awk_rc $? "traceability rows"
  SPECINFO=$(printf '%s\n' "$SPEC_BUF" \
    | awk -v q="$q" "${AWK_VIO}"$'\n'"${AWK_SPEC}")
  awk_rc $? "spec parts"
}

# R1 ids, R2 and R5 (the spec headings come first in the input).
rule_rows() {
  { printf '%s\n' "$SPECINFO" | grep -E '^[HSM]'
    printf '%s\n' "$ROWS"; } \
    | awk -F'\t' -v q=0 -v famre="$FAM_RE" "${AWK_VIO}"$'\n'"${AWK_ROWRULES}"
  awk_rc $? "row rules"
}
