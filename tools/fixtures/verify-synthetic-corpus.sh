#!/usr/bin/env bash
# Verify clean-room synthetic bootstrap corpus (ADR-0019, Gap 260 / ADR-0097).
# REQ: REQ-13-059
# REQ: REQ-14-047
# REQ: REQ-29-003
# REQ: REQ-33-005
set -euo pipefail
export LC_ALL=C.UTF-8

HERE=$(cd -- "$(dirname -- "$0")" && pwd -P)
REPO_ROOT=$(cd -- "${HERE}/../.." && pwd -P)
CORPUS_DIR="${REPO_ROOT}/contracts/fixtures/synthetic-forum"
PRIVACY_HOOK="${REPO_ROOT}/tools/hooks/check-privacy-encoding.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
WORK=""
FAIL=0

err() { printf 'verify-synthetic-corpus: FAIL: %s\n' "$1" >&2; FAIL=1; }
ok() { printf 'verify-synthetic-corpus: OK: %s\n' "$1"; }
die() { printf 'verify-synthetic-corpus: ERR: %s\n' "$1" >&2; exit 2; }
cleanup() { if [ -n "$WORK" ]; then rm -rf "$WORK"; fi; }
trap cleanup EXIT

usage() {
  cat <<'EOF'
Usage: verify-synthetic-corpus.sh [--corpus-dir DIR] [--privacy-hook PATH]
EOF
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --corpus-dir)
        [ $# -ge 2 ] || die "missing value for --corpus-dir"
        CORPUS_DIR=$2; shift 2 ;;
      --privacy-hook)
        [ $# -ge 2 ] || die "missing value for --privacy-hook"
        PRIVACY_HOOK=$2; shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) die "unknown option: $1" ;;
    esac
  done
  case "$CORPUS_DIR" in ''|*..* ) die "invalid corpus-dir: $CORPUS_DIR" ;; esac
  case "$PRIVACY_HOOK" in ''|*..* ) die "invalid privacy-hook" ;; esac
  case "$BASE_TMP" in
    /*) ;;
    *) die "TMPDIR must be an absolute path: $BASE_TMP" ;;
  esac
  case "$BASE_TMP" in
    *..*|/tmp|/tmp/*|/var|/var/*|/home|/home/*|/root|/root/*)
      die "TMPDIR must not point at OS drive: $BASE_TMP" ;;
  esac
}

chk_env() {
  local cmd syms hdir
  for cmd in jq sha256sum git wc find; do
    command -v "$cmd" >/dev/null 2>&1 || die "missing required tool: $cmd"
  done
  [ -d "$CORPUS_DIR" ] && [ -r "$CORPUS_DIR" ] && [ ! -L "$CORPUS_DIR" ] \
    || die "corpus dir missing, unreadable, or symlink: $CORPUS_DIR"
  [ -f "$PRIVACY_HOOK" ] && [ -x "$PRIVACY_HOOK" ] && [ ! -L "$PRIVACY_HOOK" ] \
    || die "privacy hook missing or not executable: $PRIVACY_HOOK"
  CORPUS_DIR=$(cd -- "$CORPUS_DIR" && pwd -P)
  hdir=$(cd -- "$(dirname -- "$PRIVACY_HOOK")" && pwd -P)
  PRIVACY_HOOK="${hdir}/$(basename -- "$PRIVACY_HOOK")"
  syms=$(find "$CORPUS_DIR" -maxdepth 2 -type l 2>/dev/null || true)
  [ -z "$syms" ] || die "symlinks forbidden inside corpus dir"
  mkdir -p "$BASE_TMP" || die "cannot create temp root: $BASE_TMP"
  WORK=$(mktemp -d "${BASE_TMP}/verify-corpus.XXXXXX") \
    || die "cannot create temp dir"
}

chk_manifest() {
  local mf="${CORPUS_DIR}/manifest.json" extra want root_dom
  [ -f "$mf" ] && [ -r "$mf" ] || { err "manifest.json missing"; return 0; }
  root_dom=$(jq -r '.site_domain // ""' "$mf" 2>/dev/null || true)
  if ! jq -e --arg rd "$root_dom" '
    type == "object" and .schema_version == 1 and
    .corpus_id == "meanders-synthetic-forum-v1" and
    (.site_id | type == "string" and length > 0) and
    (.site_domain | type == "string" and
      test("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.example$")) and
    (.forum_root | type == "string" and startswith("https://" + $rd + "/")) and
    .clean_room_attestation.contains_real_site_data == false and
    .clean_room_attestation.contains_pii == false and
    .clean_room_attestation.allowed_tld == ".example" and
    ([.files[].path] | sort) == [
      "bing-timeseries.json", "ga4-timeseries.json",
      "golden-ranking-labels.json", "gsc-timeseries.json", "threads.json"
    ]
  ' "$mf" >/dev/null 2>&1; then
    err "manifest.json failed schema or attestation checks"
    return 0
  fi
  extra=$(find "$CORPUS_DIR" -mindepth 1 -maxdepth 1 \
    -printf '%f\n' | LC_ALL=C sort)
  want=$(printf '%s\n' bing-timeseries.json ga4-timeseries.json \
    golden-ranking-labels.json gsc-timeseries.json manifest.json threads.json)
  if [ "$extra" != "$want" ]; then
    err "unexpected or missing json files in corpus directory"
  else
    ok "manifest schema, attestation, and file inventory"
  fi
}

chk_checksums() {
  local mf="${CORPUS_DIR}/manifest.json" p sha bytes sver f got_s got_b got_v
  local checked=0
  [ -r "$mf" ] || return 0
  while IFS=$'\t' read -r p sha bytes sver; do
    case "$p" in ''|*/*|*..*) err "unsafe manifest path: $p"; continue ;; esac
    f="${CORPUS_DIR}/${p}"
    if [ ! -f "$f" ] || [ ! -r "$f" ] || [ -L "$f" ]; then
      err "missing or invalid fixture file: $p"; continue
    fi
    checked=$((checked + 1))
    got_s=$(sha256sum "$f" | awk '{print $1}')
    got_b=$(wc -c < "$f" | tr -d '[:space:]')
    got_v=$(jq -r '.schema_version // ""' "$f" 2>/dev/null || true)
    if [ "$got_s" != "$sha" ]; then
      err "sha256 mismatch for $p"
    elif [ "$got_b" != "$bytes" ]; then
      err "byte size mismatch for $p"
    elif [ "$got_v" != "$sver" ]; then
      err "schema_version mismatch for $p"
    fi
  done < <(jq -r '.files[] | [.path, .sha256, (.bytes|tostring),
    (.schema_version|tostring)] | @tsv' "$mf" 2>/dev/null || true)
  if [ "$checked" -ne 5 ]; then
    err "expected 5 verified fixture files, got $checked"
  elif [ "$FAIL" -eq 0 ]; then
    ok "sha256 checksums and byte sizes"
  fi
}

chk_counts() {
  local d="$CORPUS_DIR"
  if ! jq -n -e \
    --slurpfile m "${d}/manifest.json" \
    --slurpfile t "${d}/threads.json" \
    --slurpfile g "${d}/gsc-timeseries.json" \
    --slurpfile a "${d}/ga4-timeseries.json" \
    --slurpfile b "${d}/bing-timeseries.json" \
    --slurpfile r "${d}/golden-ranking-labels.json" '
    ($m[0].counts) as $c | ($m[0].site_domain) as $sd | ($m[0].site_id) as $si |
    [$t[0], $g[0], $a[0], $b[0], $r[0]] | all(
      .site_domain == $sd and .site_id == $si) and
    $c.nodes == ($t[0].nodes | length) and
    $c.threads == ($t[0].threads | length) and
    $c.posts == ([$t[0].threads[].posts[]] | length) and
    $c.gsc_rows == ($g[0].by_page | length) and
    $c.ga4_rows == ($a[0].daily_rows | length) and
    $c.bing_rows == ($b[0].daily_rows | length) and
    $c.cold_start_days == 60 and $c.active_days == 30 and
    $c.golden_queries == ($r[0].queries | length) and
    $c.golden_candidates == ([$r[0].queries[].candidates[]] | length) and
    $c.golden_candidate_links == ($r[0].candidate_links | length)
  ' >/dev/null 2>&1; then
    err "manifest counts or site metadata mismatch fixture files"
  else
    ok "manifest counts and site metadata match all fixtures"
  fi
}

chk_threads_core() {
  local tf="${CORPUS_DIR}/threads.json"
  if ! jq -e '
    .schema_version == 1 and
    (.nodes | any(.is_restricted == true)) and
    (.threads | length >= 10) and
    ((.threads | map(.thread_id) | unique | length) == (.threads | length)) and
    (([.threads[].posts[].post_id] | unique | length) ==
      ([.threads[].posts[]] | length)) and
    (.threads | any(.page_count >= 3 and
      ([.posts[].page_number] | unique | contains([1, 2, 3])) and
      (.page_urls | any(contains("page-2")) and any(contains("page-3"))) and
      (.posts | any(.anchor_url | contains("#post-"))))) and
    ([.threads[].posts[]] | any(
      (.message_bbcode | index("[QUOTE") != null and
        index("[QUOTE") != rindex("[QUOTE")) and
      (.message_bbcode | contains("[CODE") and contains("[URL=") and
        contains("[IMG]") and contains("[brackets]")) and
      .unclosed_bbcode == true)) and
    ([.threads[].posts[]] | any(
      .has_emoji == true and
      (.message_bbcode | utf8bytelength > length))) and
    ([.threads[].posts[]] | any(
      (.message_bbcode | split("[[:space:]]+"; "") |
        map(select(length > 0)) | length) >= 2000))
  ' "$tf" >/dev/null 2>&1; then
    err "threads.json failed core schema, BBCode, emoji, or mega-post checks"
  else
    ok "threads.json core schema, multi-page, BBCode, emoji, mega-post"
  fi
}

chk_threads_edges() {
  local tf="${CORPUS_DIR}/threads.json"
  if ! jq -e '
    (.threads | map(.thread_id)) as $tids |
    (.link_graph_summary.edges) as $es |
    (.threads | any(.discussion_type == "question" and .solved == true and
      (.solution_post_id as $s | any(.posts[]; .post_id == $s)))) and
    (.threads | any(.guest_visible == true and
      .inbound_internal_links == 0 and .outbound_internal_links == 0)) and
    ([.threads[] | select(.cannibalization_pair_id != null) |
      .cannibalization_pair_id] | group_by(.) | any(length >= 2)) and
    (.threads | any(.discussion_state == "deleted" and
      .http_status_hint == 404 and
      any(.posts[]; .tombstoned == true and .text_purged == true and
        .message_bbcode == ""))) and
    ([.threads[].posts[] | select(.detected_language != "en")] |
      length >= 2) and
    (.threads | any(.guest_visible == false and .http_status_hint == 403)) and
    .link_graph_summary.scale_cap_max_nodes == 500 and
    ($es | length > 0) and
    ($es | all(. as $e |
      ($tids | index($e.source_thread_id) != null) and
      ($tids | index($e.target_thread_id) != null))) and
    (.threads | all(. as $th |
      .inbound_internal_links == ([$es[] |
        select(.target_thread_id == $th.thread_id)] | length) and
      .outbound_internal_links == ([$es[] |
        select(.source_thread_id == $th.thread_id)] | length)))
  ' "$tf" >/dev/null 2>&1; then
    err "threads.json missing Q&A, orphan, graph, or tombstone invariants"
  else
    ok "threads.json Q&A, orphan, graph degrees, tombstone, non-English"
  fi
}

chk_gsc() {
  local gf="${CORPUS_DIR}/gsc-timeseries.json"
  if ! jq -e '
    .schema_version == 1 and .days_total == 90 and
    ([.by_page[].date] | unique | length) == 90 and
    ([.by_page[] | select(.data_provenance == "COLD_START_ZERO_HISTORY" and
      .clicks == 0 and .impressions == 0 and .ctr == null and
      .position == null)] | length) >= 60 and
    ([.by_page[] | select(.data_provenance == "SYNTHETIC_BOOTSTRAP" and
      .impressions > 0 and .clicks >= 0 and
      .clicks <= .impressions)] | length) >= 30 and
    (.by_page | any(.provisional == true and .data_state == "all")) and
    (.by_page | any(.data_state == "final")) and
    (.by_page_query | length > 0) and (.by_country_device | length > 0) and
    (.by_country_device | all(.country_code | test("^X[A-Z]$")))
  ' "$gf" >/dev/null 2>&1; then
    err "gsc-timeseries.json failed schema or cold-start checks"
  else
    ok "gsc-timeseries.json 90-day cold-start and split dimensions"
  fi
}

chk_ga4_bing() {
  local d="$CORPUS_DIR"
  if ! jq -e '
    .schema_version == 1 and .days_total == 90 and
    ([.daily_rows[].date] | unique | length) == 90 and
    ([.daily_rows[] | select(.data_provenance == "COLD_START_ZERO_HISTORY" and
      .sessions == 0 and .engagement_rate == null)] | length) >= 60 and
    ([.daily_rows[] | select(.data_provenance == "SYNTHETIC_BOOTSTRAP" and
      .sessions > 0 and .organic_sessions <= .sessions)] | length) >= 30 and
    (.daily_rows | any(.sampled == true)) and
    (.daily_rows | any(.data_loss_from_other_row_grouping == true)) and
    (.co_visitation_pairs | length > 0 and all(.co_visits > 0))
  ' "${d}/ga4-timeseries.json" >/dev/null 2>&1; then
    err "ga4-timeseries.json failed schema or co-visitation checks"
  fi
  if ! jq -e '
    .schema_version == 1 and .days_total == 90 and
    ([.daily_rows[].date] | unique | length) == 90 and
    ([.daily_rows[] | select(.data_provenance == "COLD_START_ZERO_HISTORY" and
      .clicks == 0 and .impressions == 0 and
      .avg_click_position == null)] | length) >= 60 and
    ([.daily_rows[] | select(.data_provenance == "SYNTHETIC_BOOTSTRAP" and
      .impressions > 0 and .clicks >= 0 and
      .clicks <= .impressions)] | length) >= 30
  ' "${d}/bing-timeseries.json" >/dev/null 2>&1; then
    err "bing-timeseries.json failed schema or cold-start checks"
  elif [ "$FAIL" -eq 0 ]; then
    ok "ga4-timeseries.json and bing-timeseries.json 90-day coverage"
  fi
}

chk_golden() {
  local d="$CORPUS_DIR"
  if ! jq -n -e \
    --slurpfile t "${d}/threads.json" \
    --slurpfile r "${d}/golden-ranking-labels.json" '
    ($t[0].threads | map(.thread_id)) as $tids |
    ([$t[0].threads[].posts[].post_id]) as $pids |
    $r[0] |
    .schema_version == 1 and
    .data_provenance == "SYNTHETIC_COLD_START" and
    .exclude_from_live_release_gates == true and
    .grade_scale.min == 0 and .grade_scale.max == 3 and
    (.queries | length >= 5) and
    ([.queries[].candidates[]] | all(
      (.grade | type == "number" and floor == . and . >= 0 and . <= 3) and
      (.expected_reason_codes | length > 0) and
      (.thread_id as $id | $tids | index($id) != null))) and
    (([.queries[].candidates[].grade] | unique | sort) == [0, 1, 2, 3]) and
    (.candidate_links | length >= 6) and
    (.candidate_links | all(
      (.grade | type == "number" and floor == . and . >= 0 and . <= 3) and
      (.source_thread_id as $s | $tids | index($s) != null) and
      (.target_thread_id as $tg | $tids | index($tg) != null) and
      (.source_post_id as $sp | $pids | index($sp) != null))) and
    ([.candidate_links[].expected_decision] |
      contains(["ACCEPT", "VETO_UNSAFE_BBCODE",
        "VETO_CANNIBALIZATION", "VETO_RESTRICTED_NODE"]))
  ' >/dev/null 2>&1; then
    err "golden-ranking-labels.json failed schema or referential checks"
  else
    ok "golden ranking labels and thread/post references"
  fi
}

chk_domains() {
  local strings_file="${WORK}/strings.txt" urls bad ip_re
  jq -r '.. | strings' "${CORPUS_DIR}"/*.json > "$strings_file" 2>/dev/null \
    || { err "cannot extract strings for domain scan"; return 0; }
  if grep -Eiq 'http://' "$strings_file"; then
    err "plain http:// URL forbidden in synthetic corpus"
  fi
  urls=$(grep -Eoi 'https://[^]/"'\''[:space:])>]+' "$strings_file" || true)
  [ -n "$urls" ] || err "no https:// URLs found in corpus"
  bad=$(printf '%s\n' "$urls" \
    | sed 's|^https://||i; s|:[0-9]*$||' \
    | grep -Eiv '^[a-z0-9-]+(\.[a-z0-9-]+)*\.example$' || true)
  [ -z "$bad" ] || err "non-RFC2606 .example URL host found: $bad"
  bad=$(grep -Eoi '[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}' "$strings_file" \
    | grep -Eiv '@([a-z0-9-]+\.)*example$' || true)
  [ -z "$bad" ] || err "non-.example email found: $bad"
  ip_re='(^|[^0-9A-Za-z._-])(localhost|([0-9]{1,3}\.){3}[0-9]{1,3})([^0-9.]|$)'
  if grep -Eiq "$ip_re" "$strings_file"; then
    err "localhost or IPv4 literal forbidden in corpus"
  fi
  [ "$FAIL" -eq 0 ] && ok "strict RFC 2606 .example domain hygiene" || true
}

chk_privacy_hook() {
  local pdir="${WORK}/priv-repo"
  mkdir -p "$pdir"
  if ! (
    cp "${CORPUS_DIR}"/*.json "$pdir/" \
      && cd "$pdir" \
      && env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE \
        git init -q \
      && env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE \
        git add -A \
      && env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE \
        bash "$PRIVACY_HOOK" --privacy-only
  ); then
    err "check-privacy-encoding.sh rejected synthetic corpus"
  else
    ok "check-privacy-encoding.sh passed on all corpus files"
  fi
}

main() {
  parse_args "$@"
  chk_env
  chk_manifest
  chk_checksums
  chk_counts
  chk_threads_core
  chk_threads_edges
  chk_gsc
  chk_ga4_bing
  chk_golden
  chk_domains
  chk_privacy_hook
  if [ "$FAIL" -ne 0 ]; then
    printf 'verify-synthetic-corpus: FAILED\n' >&2
    exit 1
  fi
  printf 'verify-synthetic-corpus: PASS\n'
}

main "$@"
