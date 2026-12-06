#!/usr/bin/env bash
# Deterministic shell mutation harness for verify-synthetic-corpus.sh (B1-02).
# Fails below 90 percent killed (ADR-0098).
# REQ: REQ-13-059
# REQ: REQ-14-047
# REQ: REQ-29-003
# REQ: REQ-33-005
set -u
export LC_ALL=C.UTF-8

HERE=$(cd -- "$(dirname -- "$0")" && pwd -P)
FIX_DIR=$(cd -- "${HERE}/.." && pwd -P)
REPO_ROOT=$(cd -- "${FIX_DIR}/../.." && pwd -P)
export MEANDERS_REPO_ROOT="$REPO_ROOT"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-corpus.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT
mkdir -p "${WORK}/res"

if ! bash "${HERE}/test-synthetic-corpus.sh" >/dev/null 2>&1; then
  printf 'mutate-synthetic-corpus: ERR baseline test failed\n' >&2
  exit 1
fi

JOBS=8 total=0 running=0
IDS=()

run_one() {
  local idx=$1 id=$2 expr=$3 d f out="${WORK}/res/${1}"
  d="${WORK}/m${idx}"
  mkdir -p "${d}/tests"
  cp "${FIX_DIR}/verify-synthetic-corpus.sh" "${d}/verify-synthetic-corpus.sh"
  cp "${HERE}/test-synthetic-corpus.sh" "${d}/tests/test-synthetic-corpus.sh"
  f="${d}/verify-synthetic-corpus.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id" > "$out"
    rm -rf "$d"; return 0
  fi
  if ! bash -n "$f" >/dev/null 2>&1; then
    printf 'SURVIVED %s (syntax-broken mutation)\n' "$id" > "$out"
    rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-synthetic-corpus.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id" > "$out"
  else
    printf 'KILLED   %s\n' "$id" > "$out"
  fi
  rm -rf "$d"
}

mut() {
  local id=$1 expr=$2
  total=$((total + 1))
  IDS+=("$total")
  run_one "$total" "$id" "$expr" &
  running=$((running + 1))
  if [ "$running" -ge "$JOBS" ]; then
    wait -n || true
    running=$((running - 1))
  fi
}

# shellcheck disable=SC2016
{
mut M01 's/case "\$CORPUS_DIR" in .*\)/case "$CORPUS_DIR" in "")/'
mut M02 's/case "\$PRIVACY_HOOK" in .*\)/case "$PRIVACY_HOOK" in "")/'
mut M03 's#/tmp\|/tmp/\*\|#/never|/never/*|#'
mut M04 's/&& \[ ! -L "\$CORPUS_DIR" \]/\&\& true/'
mut M05 's/&& \[ -x "\$PRIVACY_HOOK" \]/\&\& true/'
mut M06 's/\[ -z "\$syms" \]/true/'
mut M07 's/\[ -f "\$mf" \] && \[ -r "\$mf" \]/true/'
mut M08 's/contains_real_site_data == false/contains_real_site_data != null/'
mut M09 's/\\\\\.example\$/.*$/'
mut M10 's/if \[ "\$extra" != "\$want" \]; then/if false; then/'
mut M11 's/if \[ "\$got_s" != "\$sha" \]; then/if false; then/'
mut M12 's/elif \[ "\$got_b" != "\$bytes" \]; then/elif false; then/'
mut M13 's/elif \[ "\$got_v" != "\$sver" \]; then/elif false; then/'
mut M14 's/if \[ "\$checked" -ne 5 \]; then/if false; then/'
mut M15 's/\.site_domain == \$sd/true/'
mut M16 's/\$c\.threads == \(\$t\[0\]\.threads \| length\)/true/'
mut M17 's/\.nodes \| any\(\.is_restricted == true\)/true/'
mut M18 's/\.page_count >= 3/.page_count >= 1/'
mut M19 's/contains\("\[brackets\]"\)/true/'
mut M20 's/utf8bytelength > length/utf8bytelength >= length/'
mut M21 's/length\) >= 2000/length) >= 1/'
mut M22 's/\.solved == true/.solved != null/'
mut M23 's/\.inbound_internal_links == 0/.inbound_internal_links >= 0/'
mut M24 's/group_by\(\.\) \| any\(length >= 2\)/group_by(.) | any(length >= 1)/'
mut M25 's/\.message_bbcode == ""/true/'
mut M26 's/detected_language != "en"\)\] \|/detected_language != "xx")] |/'
mut M27 's/\.guest_visible == false/true/'
mut M28 's/scale_cap_max_nodes == 500/scale_cap_max_nodes >= 1/'
m29='s/\.position == null\)\] \| length\) >= 60/'
m29+='.position == null)] | length) >= 1/'
mut M29 "$m29"
mut M30 's/\^X\[A-Z\]\$/^[A-Z]+$/'
m31='s/data_loss_from_other_row_grouping == true/'
m31+='data_loss_from_other_row_grouping != null/'
mut M31 "$m31"
mut M32 's/co_visitation_pairs \| length > 0/co_visitation_pairs | length >= 0/'
mut M33 's/\.avg_click_position == null/true/'
mut M34 's/\. >= 0 and \. <= 3/. >= 0 and . <= 9/g'
mut M35 's/index\(\$id\) != null/true/'
m36='s/exclude_from_live_release_gates == true/'
m36+='exclude_from_live_release_gates != null/'
mut M36 "$m36"
mut M37 's/if grep -Eiq .http:\/\/. "\$strings_file"; then/if false; then/'
mut M38 's/\[ -z "\$bad" \] \|\| err "non-RFC2606/true || err "non-RFC2606/'
mut M39 's/@\(\[a-z0-9-\]\+\\\.\)\*example\$/@.*/'
mut M40 's/if grep -Eiq "\$ip_re" "\$strings_file"; then/if false; then/'
mut M41 's/bash "\$PRIVACY_HOOK" --privacy-only/true/'
mut M42 's/if \[ "\$FAIL" -ne 0 \]; then/if false; then/'
m43='s/PRIVACY_HOOK="\$\{hdir\}\/\$\(basename -- "\$PRIVACY_HOOK"\)"/true/'
mut M43 "$m43"
m44='s/\.inbound_internal_links == /'
m44+='.inbound_internal_links >= 0 or .inbound_internal_links == /'
mut M44 "$m44"
}

wait

killed=0; survived=0
for idx in "${IDS[@]}"; do
  line=$(cat "${WORK}/res/${idx}")
  printf '%s\n' "$line"
  case "$line" in
    KILLED*) killed=$((killed + 1)) ;;
    *) survived=$((survived + 1)) ;;
  esac
done

score=$((killed * 100 / total))
fmt='mutate-synthetic-corpus: %d/%d killed (%d%%), %d survived (min 90%%)\n'
# shellcheck disable=SC2059
printf "$fmt" "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
