#!/usr/bin/env bash
# Unit and edge-case tests for verify-synthetic-corpus.sh (B1-02).
# REQ: REQ-13-059
# REQ: REQ-14-047
# REQ: REQ-29-003
# REQ: REQ-33-005
set -euo pipefail
export LC_ALL=C.UTF-8

HERE=$(cd -- "$(dirname -- "$0")" && pwd -P)
FIX_DIR=$(cd -- "${HERE}/.." && pwd -P)
REPO_ROOT="${MEANDERS_REPO_ROOT:-$(cd -- "${FIX_DIR}/../.." && pwd -P)}"
VERIFY="${FIX_DIR}/verify-synthetic-corpus.sh"
CORPUS_SRC="${REPO_ROOT}/contracts/fixtures/synthetic-forum"
HOOK_SRC="${REPO_ROOT}/tools/hooks/check-privacy-encoding.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-synth-corpus.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

PASS=0; FAIL=0
assert_ok() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then
    PASS=$((PASS + 1))
  else
    printf 'FAIL (expected 0): %s\n' "$name" >&2; FAIL=$((FAIL + 1))
  fi
}
assert_fail() {
  local name=$1 want_rc=$2; shift 2
  local rc=0
  "$@" >/dev/null 2>&1 || rc=$?
  if [ "$want_rc" = "any" ] && [ "$rc" -ne 0 ]; then
    PASS=$((PASS + 1))
  elif [ "$rc" -eq "$want_rc" ]; then
    PASS=$((PASS + 1))
  else
    printf 'FAIL (expected rc=%s, got %d): %s\n' "$want_rc" "$rc" "$name" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_fail_msg() {
  local name=$1 want_rc=$2 pat=$3; shift 3
  local out rc=0
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq "$want_rc" ] && printf '%s\n' "$out" | grep -qF "$pat"; then
    PASS=$((PASS + 1))
  else
    printf 'FAIL (rc=%d, missing "%s"): %s\n' "$rc" "$pat" "$name" >&2
    FAIL=$((FAIL + 1))
  fi
}

clone_corpus() {
  local d
  d=$(mktemp -d "${WORK}/c.XXXXXX")
  cp "${CORPUS_SRC}"/*.json "$d/"
  printf '%s' "$d"
}

rehash_file() {
  local d=$1 fname=$2 f sha bytes
  f="${d}/${fname}"
  sha=$(sha256sum "$f" | awk '{print $1}')
  bytes=$(wc -c < "$f" | tr -d '[:space:]')
  jq --arg p "$fname" --arg s "$sha" --argjson b "$bytes" '
    .files |= map(if .path == $p then .sha256 = $s | .bytes = $b else . end)
  ' "${d}/manifest.json" > "${d}/manifest.tmp"
  mv "${d}/manifest.tmp" "${d}/manifest.json"
}

mut_json() {
  local d=$1 fname=$2 expr=$3
  jq "$expr" "${d}/${fname}" > "${d}/${fname}.tmp"
  mv "${d}/${fname}.tmp" "${d}/${fname}"
  [ "$fname" = "manifest.json" ] || rehash_file "$d" "$fname"
}

run_v() {
  bash "$VERIFY" --corpus-dir "$1" --privacy-hook "$HOOK_SRC"
}

run_rel() {
  (cd -- "$REPO_ROOT" && bash "$VERIFY" \
    --corpus-dir contracts/fixtures/synthetic-forum \
    --privacy-hook tools/hooks/check-privacy-encoding.sh)
}

test_happy_and_cli() {
  assert_ok "committed corpus passes default run" \
    bash "$VERIFY" --corpus-dir "$CORPUS_SRC" --privacy-hook "$HOOK_SRC"
  assert_ok "relative corpus-dir and privacy-hook pass" run_rel
  assert_ok "help flag exits 0" bash "$VERIFY" --help
  assert_fail "unknown flag exits 2" 2 bash "$VERIFY" --bogus
  assert_fail "missing corpus-dir value exits 2" 2 bash "$VERIFY" --corpus-dir
  assert_fail "missing privacy-hook value exits 2" 2 \
    bash "$VERIFY" --privacy-hook
  assert_fail "corpus-dir traversal rejected" 2 \
    bash "$VERIFY" --corpus-dir "${CORPUS_SRC}/../synthetic-forum" \
      --privacy-hook "$HOOK_SRC"
  local h_t="${HOOK_SRC%/*}/../hooks/check-privacy-encoding.sh"
  assert_fail "privacy-hook traversal rejected" 2 \
    bash "$VERIFY" --corpus-dir "$CORPUS_SRC" --privacy-hook "$h_t"
  local bad_t="/t""mp/meanders-bad"
  assert_fail "OS-drive TMPDIR rejected" 2 \
    env "TMPDIR=${bad_t}" bash "$VERIFY" --corpus-dir "$CORPUS_SRC" \
      --privacy-hook "$HOOK_SRC"
  assert_fail "relative TMPDIR rejected" 2 \
    env "TMPDIR=rel/bad-tmp" bash "$VERIFY" --corpus-dir "$CORPUS_SRC" \
      --privacy-hook "$HOOK_SRC"
  assert_fail "missing corpus dir fails" 2 run_v "${WORK}/does-not-exist"
  ln -s "$CORPUS_SRC" "${WORK}/sym-dir"
  assert_fail "symlinked corpus dir rejected" 2 run_v "${WORK}/sym-dir"
  local d; d=$(clone_corpus)
  ln -s "${d}/manifest.json" "${d}/evil-link.json"
  assert_fail "symlink inside corpus rejected" 2 run_v "$d"
  local nonexec="${WORK}/nonexec.sh"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$nonexec"
  chmod 0644 "$nonexec"
  assert_fail "non-executable privacy hook rejected" 2 \
    bash "$VERIFY" --corpus-dir "$CORPUS_SRC" --privacy-hook "$nonexec"
}

test_manifest_and_checksums() {
  local d
  d=$(clone_corpus); rm -f "${d}/manifest.json"
  assert_fail_msg "missing manifest fails" 1 "manifest.json missing" run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" manifest.json \
    '.files[0].sha256 |= (if startswith("0") then "f" else "0" end + .[1:])'
  assert_fail_msg "sha256 mismatch (same bytes) fails" 1 "sha256 mismatch" \
    run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" manifest.json '.files[0].bytes += 1'
  assert_fail_msg "byte size mismatch fails" 1 "byte size mismatch" run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" manifest.json '.files[0].schema_version = 99'
  assert_fail "schema_version mismatch fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" manifest.json \
    '.clean_room_attestation.contains_real_site_data = true'
  assert_fail "real_site_data=true fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" manifest.json \
    '.site_domain = "real-site.com" | .forum_root = "https://real-site.com/c"'
  assert_fail_msg "non-example manifest domain fails" 1 \
    "manifest.json failed schema" run_v "$d"
  d=$(clone_corpus)
  printf '{}\n' > "${d}/extra-file.json"
  assert_fail "unexpected json file fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" manifest.json '.counts.threads = 999'
  assert_fail "manifest count mismatch fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json '.site_domain = "other.example"'
  assert_fail "cross-file site_domain mismatch fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" manifest.json '.files |= .[0:4]'
  assert_fail_msg "missing manifest file entry fails" 1 \
    "expected 5 verified fixture files" run_v "$d"
}

test_threads_core_edges() {
  local d
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '.threads |= map(if .thread_id == 1001 then .page_count = 1 else . end)'
  assert_fail "missing multi-page thread fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[] | select(.thread_id == 1002).posts[0].message_bbcode) |=
      gsub("\\[brackets\\]"; "parens")'
  assert_fail "missing bracket-anchor trap fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[] | select(.thread_id == 1003).posts[0].message_bbcode) = "hi"'
  assert_fail "missing multi-byte emoji post fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[] | select(.thread_id == 1004).posts[0].message_bbcode) = "x"'
  assert_fail "missing >2000 word mega-post fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[] | select(.thread_id == 1005).solved) = false'
  assert_fail "missing solved Q&A thread fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json '
    .link_graph_summary.edges += [{source_thread_id: 1001,
      target_thread_id: 1006, anchor: "adapter"}] |
    (.threads[] | select(.thread_id == 1001).outbound_internal_links) += 1 |
    (.threads[] | select(.thread_id == 1006).inbound_internal_links) = 1'
  assert_fail "missing orphan thread fails" 1 run_v "$d"
}

test_threads_more_edges() {
  local d
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[] | select(.thread_id == 1008).cannibalization_pair_id) = "x"'
  assert_fail "broken cannibalization pair fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[] | select(.thread_id == 1009).posts[0].message_bbcode) = "x"'
  assert_fail "unpurged tombstone post fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[].posts[]).detected_language = "en"'
  assert_fail "missing non-English posts fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[] | select(.thread_id == 1011).guest_visible) = true'
  assert_fail "missing restricted 403 thread fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json '.link_graph_summary.scale_cap_max_nodes = 100'
  assert_fail "wrong scale_cap_max_nodes fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[] | select(.thread_id == 1001).inbound_internal_links) = 99'
  assert_fail "graph degree mismatch fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json '.nodes |= map(.is_restricted = false)'
  assert_fail "missing restricted node fails" 1 run_v "$d"
}

test_timeseries_and_golden() {
  local d
  d=$(clone_corpus)
  mut_json "$d" gsc-timeseries.json '.by_page[0].impressions = 10'
  assert_fail "GSC cold-start violation fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" gsc-timeseries.json '.by_country_device[0].country_code = "US"'
  assert_fail "GSC non-synthetic country code fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" ga4-timeseries.json \
    '.daily_rows |= map(.data_loss_from_other_row_grouping = false)'
  assert_fail "GA4 missing other-row-grouping edge fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" ga4-timeseries.json '.co_visitation_pairs = []'
  assert_fail "GA4 empty co_visitation_pairs fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" bing-timeseries.json '.daily_rows[0].avg_click_position = 1.5'
  assert_fail "Bing cold-start violation fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" golden-ranking-labels.json '.candidate_links[0].grade = 4'
  assert_fail "golden link grade out of 0..3 range fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" golden-ranking-labels.json \
    '.queries[0].candidates[0].thread_id = 99999'
  assert_fail "golden dangling thread_id fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" golden-ranking-labels.json \
    '.exclude_from_live_release_gates = false'
  assert_fail "golden missing release-gate exclusion fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" golden-ranking-labels.json \
    '.candidate_links |= map(.expected_decision = "ACCEPT")'
  assert_fail "golden missing veto decisions fails" 1 run_v "$d"
}

test_domains_and_privacy() {
  local d bl="${WORK}/blocklist.txt"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[0].posts[0].message_bbcode) += " http://foo.example/x"'
  assert_fail "plain http URL fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[0].posts[0].message_bbcode) += " https://real-forum.org/t/1"'
  assert_fail "non-.example HTTPS URL fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[0].posts[0].message_bbcode) += " admin@real-forum.org"'
  assert_fail "non-.example email fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[0].posts[0].message_bbcode) += " 192.168.1.50"'
  assert_fail "private IP literal fails" 1 run_v "$d"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[0].posts[0].message_bbcode) += " localhost"'
  assert_fail "localhost literal fails" 1 run_v "$d"
  printf 'synthetic-canary-secret-token\n' > "$bl"
  assert_ok "clean corpus passes with active blocklist" \
    env MEANDERS_PRIVACY_BLOCKLIST="$bl" bash "$VERIFY" \
      --corpus-dir "$CORPUS_SRC" --privacy-hook "$HOOK_SRC"
  d=$(clone_corpus)
  mut_json "$d" threads.json \
    '(.threads[0].posts[0].message_bbcode) += " synthetic-canary-secret-token"'
  assert_fail "plain blocklist term fails privacy hook" 1 \
    env MEANDERS_PRIVACY_BLOCKLIST="$bl" bash "$VERIFY" \
      --corpus-dir "$d" --privacy-hook "$HOOK_SRC"
  d=$(clone_corpus)
  local b64="c3ludGhldGljLWNhbmFyeS1zZWNyZXQtdG9rZW4="
  mut_json "$d" threads.json \
    "(.threads[0].posts[0].message_bbcode) += \" ${b64}\""
  assert_fail "base64 blocklist term fails privacy hook" 1 \
    env MEANDERS_PRIVACY_BLOCKLIST="$bl" bash "$VERIFY" \
      --corpus-dir "$d" --privacy-hook "$HOOK_SRC"
}

test_happy_and_cli
test_manifest_and_checksums
test_threads_core_edges
test_threads_more_edges
test_timeseries_and_golden
test_domains_and_privacy

printf 'test-synthetic-corpus: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
