# Commit rule R13: Foresight OpenEvolve evidence (part 24, ADR-0111, ADR-0112).
# REQ: REQ-23-089
# REQ: REQ-23-093
# Sourced by check-readiness.sh after rules-commit.sh.

r13_is_ge_path() { # PATH: code paths requiring OpenEvolve
  local p=${1,,}
  case "$p" in
    tools/hooks/tests/*) return 1 ;;
    tools/hooks/*.sh|tools/hooks/*/*.sh) return 0 ;;
    *.java|*.ts|*.tsx|*.php) return 0 ;;
  esac
  return 1
}

r13_is_algo_path() { # PATH: segments kept as intent flags (ADR-0112)
  local p="/${1,,}"
  case "$p" in
    */ranking/*|*/retrieval/*|*/embedding/*|*/nlp/*|*/knowledge/*)
      return 0 ;;
    */linkgraph/*|*/searchmodel/*|*/contentmethods/*|*/linkmethods/*)
      return 0 ;;
    */meta/*) return 0 ;;
  esac
  return 1
}

r13_pre_v060() { # On --commit, grandfather historical commits before 0.6.0
  local ver
  [ "$SRC" = commit ] || return 1
  ver=$(printf '%s\n' "$MSG" \
    | sed -n 's/^Gates-Passed: commit@\(.*\)$/\1/p' | head -1)
  case "$ver" in
    0.1.0|0.2.0|0.3.0|0.4.0|0.5.0) return 0 ;;
  esac
  return 1
}

r13_legacy_mut() { # On --commit, allow 0.6.0/0.7.0 surviving_mutants-only
  local ver
  [ "$SRC" = commit ] || return 1
  ver=$(printf '%s\n' "$MSG" \
    | sed -n 's/^Gates-Passed: commit@\(.*\)$/\1/p' | head -1)
  case "$ver" in
    0.6.0|0.7.0) return 0 ;;
  esac
  return 1
}

r13_needs_ultra() { # 1 if a changed path or diff carries intent flags
  local i p diff_out
  local -a ev_paths=()
  for i in "${!CH_P[@]}"; do
    p=${CH_P[i]}
    r13_is_ge_path "$p" || continue
    r13_is_algo_path "$p" && return 0
    case "${p,,}" in
      *.java|*.ts|*.tsx|*.php) ev_paths+=("$p") ;;
    esac
  done
  [ "${#ev_paths[@]}" -gt 0 ] || return 1
  if [ "$SRC" = index ]; then
    diff_out=$(git diff --cached -U0 "${OLDREF:-$EMPTY_TREE}" \
      -- "${ev_paths[@]}" 2>/dev/null || true)
  else
    diff_out=$(git diff -U0 "${OLDREF:-$EMPTY_TREE}" "$SHA" \
      -- "${ev_paths[@]}" 2>/dev/null || true)
  fi
  # Spec allows bare EVOLVE-BLOCK-START or // EVOLVE-BLOCK-START (F7).
  printf '%s\n' "$diff_out" | grep -Ev '^(\+\+\+|---) ' \
    | grep -Eq '^[+-].*EVOLVE-BLOCK-START'
}

r13_claimed_reviews() { # prints newline-separated review tokens from MSG
  local r1 r2
  r1=$(printf '%s\n' "$MSG" | sed -n 's/^Reviews:[[:space:]]*//p' \
    | head -1 | tr -d '[:blank:]')
  r2=$(printf '%s\n' "$MSG" | sed -n 's/^Domain-Reviews:[[:space:]]*//p' \
    | head -1 | tr -d '[:blank:]')
  printf '%s,%s\n' "$r1" "$r2" | tr ',' '\n' | grep -v '^$' | sort -u || true
}

r13_check_identity() { # EFILE RUNID: schema, run id, mode, new fields
  local ef=$1 rid=$2 err
  err=$(jq -r --arg rid "$rid" '
    def fail(m): m;
    def is_nat(x):
      (x | type) == "number" and (x | isfinite) and x >= 0 and (x | floor) == x;
    if type != "object" then fail("evidence.json is not a JSON object")
    # Current schema is 2; pre-0.8.0 records use the --commit path below.
    elif .schema_version != 2 then fail("schema_version must be 2")
    elif .run_id != $rid then fail("run_id does not match trailer")
    elif .mode != "ultra" then
      fail("mode must be ultra")
    elif (.openevolve_version | type != "string") or
         (.openevolve_version | length == 0) then
      fail("openevolve_version must be a non-empty string")
    elif (is_nat(.seed) | not) then
      fail("seed must be an integer >= 0 (openevolve.seed)")
    elif (is_nat(.iterations) | not) or .iterations < 1 then
      fail("iterations must be an integer >= 1")
    elif (is_nat(.islands) | not) or .islands < 1 then
      fail("islands must be an integer >= 1")
    # F14: hook enforces presence; non-local endpoints are
    # authorized in settings-module startup validation.
    elif (.model_endpoint | type != "string") or
         (.model_endpoint | length == 0) then
      fail("model_endpoint must be present and non-empty (F14)")
    else "" end
  ' "$ef" 2>/dev/null) || {
    viol R13 message 1 "evidence.json is invalid JSON"
    return 1
  }
  if [ -n "$err" ]; then
    viol R13 message 1 "$err"
    return 1
  fi
}

r13_check_counts() { # EFILE TREE LMUT: tree, tests, equiv list, counts
  local ef=$1 tree=$2 lmut=$3 err
  err=$(jq -r --arg tree "$tree" --arg lmut "$lmut" '
    def fail(m): m;
    def is_nat(x):
      (x | type) == "number" and (x | isfinite) and x >= 0 and (x | floor) == x;
    ((.equivalent_mutants // []) | length) as $eq |
    if .tree_hash != $tree then fail("tree_hash does not match tree")
    elif .tests_passed != true then fail("tests_passed must be true")
    elif ((.equivalent_mutants // []) | type != "array") then
      fail("equivalent_mutants must be an array")
    elif ((.equivalent_mutants // []) | any(
      (.reason | type != "string") or (.reason | length == 0))) then
      fail("equivalent mutant missing written reason")
    elif ($lmut == "1") and
         ((has("mutants_total") or has("mutants_killed") or
           has("mutation_score_pct")) | not) then
      if .surviving_mutants != 0 then fail("surviving_mutants must be 0")
      else "" end
    elif (is_nat(.mutants_total) | not) or (is_nat(.mutants_killed) | not) or
         (is_nat(.surviving_mutants) | not) or
         (is_nat(.mutation_score_pct) | not) then
      fail("mutation counts and mutation_score_pct must be integers >= 0")
    else "" end
  ' "$ef" 2>/dev/null) || {
    viol R13 message 1 "evidence.json is invalid JSON"
    return 1
  }
  if [ -n "$err" ]; then
    viol R13 message 1 "$err"
    return 1
  fi
}

r13_check_scores() { # EFILE LMUT: F4 bar arithmetic (ADR-0098)
  local ef=$1 lmut=$2 err
  err=$(jq -r --arg lmut "$lmut" '
    def fail(m): m;
    ((.equivalent_mutants // []) | length) as $eq |
    # Legacy --commit records (counts already checked them) skip this part.
    if ((has("mutants_total") or has("mutants_killed") or
         has("mutation_score_pct")) | not) then ""
    else ((.mutants_total - $eq) as $ne |
      if $ne < 0 then fail("equivalent_mutants exceeds mutants_total")
      elif $ne == 0 then
        if (.mutants_total == 0) and (.mutants_killed == 0) and
           (.surviving_mutants == 0) and (.mutation_score_pct == 100) and
           ((.preflight_mutants // []) | length > 0) and
           ((.preflight_mutants // []) | all(
             (.reason_no_mutant | type == "string") and
             (.reason_no_mutant | length > 0))) then ""
        else fail("non-equivalent mutants must be > 0 (or reason_no_mutant)")
        end
      elif (.mutants_killed + .surviving_mutants) != $ne then
        fail("mutants_killed + surviving_mutants must equal non-equivalent")
      elif (.mutants_killed * 100) < (90 * $ne) then
        fail("mutation score below 90 percent minimum (ADR-0098)")
      elif (.mutation_score_pct < 90) or (.mutation_score_pct > 100) or
           (.mutation_score_pct < ((.mutants_killed * 100 / $ne) | floor)) or
           (.mutation_score_pct > (((.mutants_killed * 100 + $ne - 1) / $ne)
             | floor)) then
        fail("mutation_score_pct inconsistent with killed/non-equivalent")
      else "" end) end
  ' "$ef" 2>/dev/null) || {
    viol R13 message 1 "evidence.json is invalid JSON"
    return 1
  }
  if [ -n "$err" ]; then
    viol R13 message 1 "$err"
    return 1
  fi
}

r13_check_reviews() { # EFILE REVS_CSV: F5 reviews object and PASS verdicts
  local ef=$1 rcsv=$2 err
  err=$(jq -r --arg rcsv "$rcsv" '
    def fail(m): m;
    if (.reviews | type != "object") or ((.reviews | length) < 1) then
      fail("reviews object missing or empty")
    elif (($rcsv | split(",") | map(select(length > 0))) as $req |
      ($req | any(. as $k | ($root_revs[$k] // "") != "PASS"))) then
      fail("claimed review missing PASS verdict")
    else "" end
  ' --argjson root_revs "$(jq -c '.reviews // {}' "$ef" 2>/dev/null \
    || printf '{}')" "$ef" 2>/dev/null) || {
    viol R13 message 1 "evidence.json is invalid JSON"
    return 1
  }
  if [ -n "$err" ]; then
    viol R13 message 1 "$err"
    return 1
  fi
}

r13_check_common() { # EFILE ULTRA: lessons, preflight, ultra-only gate
  local ef=$1 ultra=$2 err
  err=$(jq -r --arg ultra "$ultra" '
    if (.lessons_checked | type != "array") or
       ((.lessons_checked | length) < 1) then
      "lessons_checked must be non-empty"
    elif (.preflight_mutants | type != "array") or
         ((.preflight_mutants | length) < 1) then
      "preflight_mutants must be non-empty"
    elif ($ultra == "1" and .mode != "ultra") then
      "Mode B (ultra) is required for algorithmic target"
    elif .mode != "ultra" then
      "Standard mode is retired (ADR-0112); ultra is required"
    # Minimum 2 per openevolve.standard.min_candidates (deprecated, ADR-0112).
    elif (.candidates_evaluated | type != "array") or
      ((.candidates_evaluated | length) < 2) or
      (.winning_candidate | type != "string") or
      ((.winning_candidate | length) < 1) then
      "Mode B requires >= 2 candidates_evaluated and winning_candidate"
    else "" end
  ' "$ef" 2>/dev/null) || {
    viol R13 message 1 "evidence.json failed mode validation"
    return 1
  }
  if [ -n "$err" ]; then
    viol R13 message 1 "$err"
    return 1
  fi
}

r13_check_ultra() { # EFILE: F10-F12 research, evolution, holdout
  local ef=$1 err
  err=$(jq -r '
    if (.mode == "ultra") and (
      (.research | type != "array") or ((.research | length) < 1)) then
      "Mode B requires non-empty research"
    elif (.mode == "ultra") and (
      (.evolution | type != "object") or
      (.evolution.islands | type != "number") or (.evolution.islands < 1) or
      (.evolution.generations | type != "number") or
      (.evolution.generations < 1) or
      (.evolution.candidates | type != "number") or
      (.evolution.candidates < 1) or
      (.evolution.baseline | type != "object") or
      (.evolution.champion | type != "object")) then
      "Mode B requires valid evolution metrics"
    elif (.mode == "ultra") and (
      (.holdout | type != "object") or
      (.holdout.regressed != false) or
      (.holdout.kept != "champion" and .holdout.kept != "baseline")) then
      "Mode B holdout failed or regressed"
    else "" end
  ' "$ef" 2>/dev/null) || {
    viol R13 message 1 "evidence.json failed mode validation"
    return 1
  }
  if [ -n "$err" ]; then
    viol R13 message 1 "$err"
    return 1
  fi
}

r13_check_json() { # EFILE RUNID TREE ULTRA REVS_CSV LEGACY_MUT
  local ef=$1 rid=$2 tree=$3 ultra=$4 rcsv=$5 lmut=${6:-0}
  r13_check_identity "$ef" "$rid" || return 0
  r13_check_counts "$ef" "$tree" "$lmut" || return 0
  r13_check_scores "$ef" "$lmut" || return 0
  r13_check_reviews "$ef" "$rcsv" || return 0
  r13_check_common "$ef" "$ultra" || return 0
  r13_check_ultra "$ef" || return 0
}

r13_read_trailer() { # validates the trailer, sets R13_GLINE
  local gn gline
  gn=$(printf '%s\n' "$MSG" | grep -c '^OpenEvolve:' || true)
  if [ "$gn" -gt 1 ]; then
    viol R13 message 1 "more than one OpenEvolve trailer"
    return 1
  fi
  gline=$(printf '%s\n' "$MSG" | sed -n 's/^OpenEvolve:[[:space:]]*//p' \
    | head -1 | sed 's/[[:space:]]*$//')
  if [ -z "$gline" ]; then
    viol R13 message 1 "missing OpenEvolve trailer (ADR-0111)"
    return 1
  fi
  case "${gline,,}" in
    skipped*)
      viol R13 message 1 "OpenEvolve skipped (plumbing) is forbidden"
      return 1 ;;
  esac
  if ! printf '%s' "$gline" | grep -qE '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$' \
    || [[ "$gline" == *..* ]]; then
    viol R13 message 1 "malformed OpenEvolve run id"
    return 1
  fi
  R13_GLINE="$gline"
}

r13_load_evidence() { # sets R13_EF and R13_TREE (or violates)
  local edir ef tree
  command -v jq >/dev/null 2>&1 || die2 "jq is required for R13" "jq"
  edir=${MEANDERS_EVIDENCE_DIR:-/srv/data/meanders/openevolve}
  [ -d "$edir" ] && [ -r "$edir" ] \
    || die2 "evidence dir missing or unreadable" "$edir"
  ef="${edir}/${R13_GLINE}/evidence.json"
  if [ ! -r "$ef" ]; then
    viol R13 message 1 "missing evidence.json for run $R13_GLINE"
    return 1
  fi
  if [ "$SRC" = index ]; then
    tree=$(git write-tree 2>/dev/null) || die2 "cannot compute tree hash"
  else
    tree=$(git rev-parse "${SHA}^{tree}" 2>/dev/null) \
      || die2 "cannot read commit tree hash" "$SHA"
  fi
  R13_EF="$ef"
  R13_TREE="$tree"
}

rule_r13() {
  local need=0 i p ultra=0 rcsv lmut=0
  [ "$REVERT" -eq 0 ] || return 0
  r13_pre_v060 && return 0
  for i in "${!CH_P[@]}"; do
    p=${CH_P[i]}
    if r13_is_ge_path "$p"; then need=1; break; fi
  done
  [ "$need" -eq 1 ] || return 0
  r13_read_trailer || return 0
  if [ "$SRC" = commit ] && [ "${MEANDERS_CI:-0}" = "1" ]; then
    return 0
  fi
  r13_load_evidence || return 0
  r13_needs_ultra && ultra=1
  r13_legacy_mut && lmut=1
  rcsv=$(r13_claimed_reviews | tr '\n' ',' | sed 's/,$//')
  r13_check_json "$R13_EF" "$R13_GLINE" "$R13_TREE" "$ultra" "$rcsv" "$lmut"
}
