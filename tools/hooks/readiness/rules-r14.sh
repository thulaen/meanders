# Tree rule R14: Part 27 SSOT compliance (ADR-0074, ADR-0111, part 27).
# REQ: REQ-23-090
# REQ: REQ-23-093
# Sourced by check-readiness.sh after rules-tree.sh.

read -r -d '' AWK_R14_REG <<'EOF' || true
/^\001/ {
  is27 = ($0 ~ /\/27-configuration-registry\.md$/)
  in_tbl = 0
  next
}
is27 && /^## / { in_tbl = ($0 ~ /^## Configuration registry/); next }
is27 && in_tbl && /^\| `/ {
  s = $0; sub(/^\|/, "", s)
  n = split(s, c, "|")
  k = trim(c[1]); gsub(/^`|`$/, "", k)
  op = trim(c[2])
  if (k ~ /^[a-z][a-z0-9_]*\.[a-z][a-z0-9_.]*$/ && op ~ /^[0-9]+$/)
    print "REG\t" k "\t" op
}
EOF

read -r -d '' AWK_R14 <<'EOF' || true
function fpart(f,   b, p) {
  b = f; sub(/^.*\//, "", b)
  if (match(b, /^[0-9]+-/)) {
    p = substr(b, 1, RLENGTH - 1); sub(/^0+/, "", p)
    return (p == "" ? "0" : p)
  }
  return ""
}
function is_exempt_tok(k) {
  if (k == "llama.cpp" || k == "module.feature") return 1
  if (k ~ /^methods\./ || k ~ /^org\./ || k ~ /^java\./) return 1
  if (k ~ /^app\./ || k ~ /^meanders\./) return 1
  if (k ~ /^spring\./ || k ~ /^http\./ || k ~ /^otel\./) return 1
  if (k ~ /\.(md|sh|yml|yaml|json|java|ts|tsx|php|sql|xml|toml)$/) return 1
  if (k ~ /\.(kts|gradle|log|conf|service|timer|env|txt|csv)$/) return 1
  if (k ~ /\.(parquet|gguf|onnx|safetensors|lock|jar|png|svg)$/) return 1
  return 0
}
function is_prose_word(w,   lw) {
  lw = tolower(w)
  return (lw ~ /^(is|are|of|to|in|for|at|as|the|a|an|and|or|by|be|on)$/) ||
    (lw ~ /^(when|if|from|with|that|which|only|not|no|value|values)$/) ||
    (lw ~ /^(setting|settings|range|limit|limits|per|within|above|below)$/)
}
function scan_r14(u, f, l, fp, is_spec, is_meth,   segs, ns, k, s, tok, rest,
  pre, key, v, units) {
  units = "(days|hours|minutes|seconds|weeks|gb|mb|kib|ms|percent|%)"
  gsub(/[.!?]+[ \t]+/, "\003", u)
  ns = split(u, segs, "\003")
  for (k = 1; k <= ns; k++) {
    s = segs[k]
    while (match(s, /`[a-z][a-z0-9_]*\.[a-z][a-z0-9_.]*`/)) {
      tok = substr(s, RSTART, RLENGTH)
      key = substr(tok, 2, length(tok) - 2)
      rest = substr(s, RSTART + RLENGTH)
      s = rest
      pre = rest
      if (match(pre, /`[a-z][a-z0-9_]*\.[a-z][a-z0-9_.]*`/))
        pre = substr(pre, 1, RSTART - 1)
      if (key in owner) {
        if (fp != owner[key]) {
          if (match(pre, /^[ \t]*\([ \t]*default[ \t]+([^ \t,);]+)/)) {
            v = substr(pre, RSTART, RLENGTH)
            sub(/^.*default[ \t]+/, "", v)
            if (!is_prose_word(v))
              vio("R14", f, l, key " value restated outside owner part " \
                owner[key])
          } else if (match(pre,
            /^[ \t]*\([ \t]*[0-9][0-9.,]*[ \t]+[A-Za-z%]+/)) {
            v = tolower(substr(pre, RSTART, RLENGTH))
            if (v ~ ("[ \t]" units "$"))
              vio("R14", f, l, key " value restated outside owner part " \
                owner[key])
          } else if (match(pre, /^[ \t]+default[ \t]+([^ \t,);]+)/)) {
            v = substr(pre, RSTART, RLENGTH)
            sub(/^.*default[ \t]+/, "", v)
            if (!is_prose_word(v))
              vio("R14", f, l, key " value restated outside owner part " \
                owner[key])
          }
        }
      } else if (is_meth && !is_exempt_tok(key)) {
        if (match(pre, /^[ \t]*\([ \t]*default[ \t]+([^ \t,);]+)/)) {
          v = substr(pre, RSTART, RLENGTH)
          sub(/^.*default[ \t]+/, "", v)
          if (!is_prose_word(v)) {
            if ((key in mdef) && mdef[key] != f)
              vio("R14", f, l, key " method default duplicated (first in " \
                mdef[key] ")")
            else mdef[key] = f
          }
        }
      } else if (is_spec && !is_exempt_tok(key)) {
        if (match(pre, /^[ \t]*(\([ \t]*)?default[ \t]+([^ \t,);]+)/)) {
          v = substr(pre, RSTART, RLENGTH)
          sub(/^.*default[ \t]+/, "", v)
          gsub(/^`|`$/, "", v)
          sub(/[.,]+$/, "", v)
          if (v != "" && !is_prose_word(v) &&
            v ~ /^[0-9]|^(on|off|true|false)$/)
            vio("R14", f, l, key " is not registered in part 27")
        }
      }
    }
  }
}
$1 == "REG" { owner[$2] = $3; has_reg = 1; next }
/^\001/ {
  file = substr($0, 2); ln = 0; in_code = 0
  skip_file = (file ~ /\/27-configuration-registry\.md$/ ||
    file ~ /\/OWNER-DECISIONS\.md$/ ||
    file ~ /\/README\.md$/ ||
    file ~ /\/CROSS-PART\.md$/ ||
    file ~ /\/overlaps-reviewed\.md$/)
  is_spec = (file ~ /^docs\/spec\//)
  is_meth = (file ~ /^docs\/methods\//)
  fp = fpart(file)
  next
}
!has_reg || skip_file { next }
{
  ln++; line = $0
  if (line ~ /^[ \t]*```/) { in_code = !in_code; next }
  if (in_code) next
  if (line ~ /^\|/) {
    s = line; gsub(/\\\|/, "\002", s)
    nc = split(s, cells, "|")
    for (i = 1; i <= nc; i++)
      scan_r14(cells[i], file, ln, fp, is_spec, is_meth)
    next
  }
  scan_r14(line, file, ln, fp, is_spec, is_meth)
}
END { exit viol }
EOF

rule_r14() {
  local reg
  reg=$(printf '%s\n' "$SPEC_BUF" \
    | awk "${AWK_VIO}"$'\n'"${AWK_R14_REG}")
  awk_rc $? "part 27 registry"
  [ -n "$reg" ] || return 0
  { printf '%s\n' "$reg"
    printf '%s\n' "$SPEC_BUF"
    printf '%s\n' "$TRACE_BUF"; } \
    | awk -F'\t' -v q=0 "${AWK_VIO}"$'\n'"${AWK_R14}"
  awk_rc $? "R14 SSOT scan"
}
