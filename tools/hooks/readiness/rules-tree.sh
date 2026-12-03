# Tree rules R4 (duplicates and overlaps) and R12 (conflicting defaults).
# REQ: REQ-23-064
# REQ: REQ-23-069
# REQ: REQ-23-090
# Sourced by check-readiness.sh after rows.sh.

# R4: identical normalized text, or a 5-gram Jaccard overlap of 0.9 or more
# unless the pair is listed with a reason in overlaps-reviewed.md.
read -r -d '' AWK_PAIRS <<'EOF' || true
/^\001/ { isov = ($0 ~ /\/overlaps-reviewed\.md$/); next }
isov && /^\|/ {
  s = $0; sub(/^\|/, "", s)
  n = split(s, c, "|")
  a = trim(c[1]); b = trim(c[2]); why = trim(c[3])
  if (a ~ idre && b ~ idre && why != "") print "P\t" a "\t" b
}
EOF

read -r -d '' AWK_DUPS <<'EOF' || true
function norm(s) {
  s = tolower(s)
  gsub(/[^a-z0-9\200-\377]+/, " ", s)
  gsub(/^ +| +$/, "", s)
  return s
}
$1 == "P" { rev[$2 SUBSEP $3] = 1; rev[$3 SUBSEP $2] = 1; next }
{
  r++; f = $1; l = $2; id[r] = $3
  t = norm($4); nt[r] = t
  if (t == "") next
  if (t in ex) {
    vio("R4", f, l, id[r] " has identical text to " id[ex[t]])
    next
  }
  ex[t] = r
  nw = split(t, w, " ")
  if (nw < 5) next
  delete seen; delete cand; cnt = 0
  for (i = 1; i + 4 <= nw; i++) {
    g = w[i] " " w[i+1] " " w[i+2] " " w[i+3] " " w[i+4]
    if (g in seen) continue
    seen[g] = 1; cnt++
    if (g in idx) {
      m = split(idx[g], ps, " ")
      for (k = 1; k <= m; k++) cand[ps[k]]++
      idx[g] = idx[g] " " r
    } else idx[g] = r
  }
  ng[r] = cnt
  for (p in cand) {
    sh = cand[p]; un = ng[p] + cnt - sh
    if (10 * sh >= 9 * un && !((id[p] SUBSEP id[r]) in rev))
      vio("R4", f, l, id[r] " overlaps " id[p] " (5-gram overlap 0.9 or more)")
  }
}
END { exit viol }
EOF

rule_dups() {
  local pairs
  pairs=$(printf '%s\n' "$TRACE_BUF" \
    | awk -v idre="^${ID_RE}\$" "${AWK_VIO}"$'\n'"${AWK_PAIRS}")
  awk_rc $? "reviewed overlaps"
  { printf '%s\n' "$pairs" | grep '^P' || true
    printf '%s\n' "$ROWS"; } \
    | awk -F'\t' -v q=0 "${AWK_VIO}"$'\n'"${AWK_DUPS}"
  awk_rc $? "duplicate scan"
}

# R12: a setting name in backticks, then the word default, then a value.
read -r -d '' AWK_R12 <<'EOF' || true
function record(name, v, f, l) {
  if (name in val) {
    if (val[name] != v)
      vio("R12", f, l, "conflicting default (first at " loc[name] ")")
  } else { val[name] = v; loc[name] = f ":" l }
}
function scan(u, f, l,   parts, np, k, s, name, acc, pre, rest, tok, v) {
  gsub(/[.!?]+[ \t]+/, "\003", u)
  np = split(u, parts, "\003")
  for (k = 1; k <= np; k++) {
    s = parts[k]; name = ""; acc = ""
    while (match(s, "`[^` \t]+`|(^|[^A-Za-z0-9_])default")) {
      tok = substr(s, RSTART, RLENGTH)
      pre = acc substr(s, 1, RSTART - 1)
      rest = substr(s, RSTART + RLENGTH)
      acc = pre tok; s = rest
      if (substr(tok, 1, 1) == "`") { name = substr(tok, 2, length(tok) - 2)
        continue }
      if (rest ~ /^[A-Za-z0-9_]/) continue
      if (pre ~ /[Bb]y[ \t]*$/) continue
      if (name == "") continue
      sub("^[^A-Za-z0-9._:/%-]*", "", rest)
      if (match(rest, "^[A-Za-z0-9._:/%-]+")) {
        v = substr(rest, 1, RLENGTH); sub(/[.,]+$/, "", v)
        if (v != "") record(name, v, f, l)
      }
      name = ""
    }
  }
}
function flush() { if (para != "") scan(para, pfile, pline); para = "" }
/^\001/ { flush(); file = substr($0, 2); ln = 0; next }
{
  ln++; line = $0
  if (line ~ /^\|/) {
    flush(); s = line; gsub(/\\\|/, "\002", s)
    n = split(s, cells, "|")
    for (i = 1; i <= n; i++) scan(cells[i], file, ln)
    next
  }
  if (line ~ /^[ \t]*$/ || line ~ /^#/) { flush(); next }
  if (line ~ /^[ \t]*([*+-]|[0-9]+\.)[ \t]/) flush()
  if (para == "") { pfile = file; pline = ln }
  para = para " " line
}
END { flush(); exit viol }
EOF

rule_r12() {
  { printf '%s\n' "$SPEC_BUF"; printf '%s\n' "$TRACE_BUF"; } \
    | awk -v q=0 "${AWK_VIO}"$'\n'"${AWK_R12}"
  awk_rc $? "default scan"
}

# The tree rules. ALL=1 adds R12 and R14 (the --all mode).
tree_rules() {
  load_tree 0
  rule_rows
  rule_dups
  if [ "$1" = 1 ]; then
    rule_r12
    rule_r14
  fi
  return 0
}
