#!/usr/bin/env bash
# Four-sink redacted defect reporter and ADR-0100 status.json writer.
# Supports live Aegis, pre-B4 Aegis spool, deduplicated [P0] GitHub REST
# issues, and atomic heavy-run state updates (ADR-0019, ADR-0100, ADR-0104).
# REQ: REQ-04-078
# REQ: REQ-23-095
# REQ: REQ-29-022
set -eu
export LC_ALL=C.UTF-8

GH_BIN=${MEANDERS_GH_BIN:-gh}
CURL_BIN=${MEANDERS_CURL_BIN:-curl}
AEGIS_URL=${MEANDERS_AEGIS_URL:-}
DATA_ROOT=${MEANDERS_DATA_ROOT:-/srv/data/meanders}
SPOOL_DIR=${MEANDERS_AEGIS_SPOOL_DIR:-${DATA_ROOT}/aegis-spool}
STATE_FILE=${MEANDERS_HEAVY_STATE_FILE:-${DATA_ROOT}/heavy-runs/status.json}
REPO_PLACEHOLDER='{GITHUB_REPO}'
REPO=${MEANDERS_GITHUB_REPO:-$REPO_PLACEHOLDER}

die() { echo "spot-gate-report: $1" >&2; exit 2; }
req_val() { [ "$1" -ge 2 ] || die "missing $2"; }

valid_str() {
  local s=$1 tr bad
  [ -n "$s" ] || return 1
  bad=$(printf '%s' "$s" | LC_ALL=C tr -d '\011\040-\176\200-\377' | wc -c)
  [ "$bad" -eq 0 ] || return 1
  tr=$(printf '%s' "$s" | tr -d ' \t'); [ -n "$tr" ]
}

now_utc() {
  local ts ep rt re='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
  [ -n "${MEANDERS_NOW_UTC+x}" ] || { date -u +%Y-%m-%dT%H:%M:%SZ; return; }
  ts=$MEANDERS_NOW_UTC
  [[ "$ts" =~ $re ]] || die "invalid MEANDERS_NOW_UTC: $ts"
  ep=$(date -u -d "$ts" +%s 2>/dev/null) || die "bad MEANDERS_NOW_UTC: $ts"
  rt=$(date -u -d "@$ep" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null) || die "bad UTC"
  [ "$rt" = "$ts" ] || die "non-calendar MEANDERS_NOW_UTC: $ts"
  printf '%s\n' "$rt"
}

resolve_blocklist() {
  local def="${DATA_ROOT}/private/blocklist.txt" f
  if [ -n "${MEANDERS_PRIVACY_BLOCKLIST+x}" ]; then
    f=$MEANDERS_PRIVACY_BLOCKLIST
    [ -f "$f" ] && [ -r "$f" ] || die "unreadable blocklist: $f"
    printf '%s\n' "$f"
  elif [ -f "$def" ] && [ -r "$def" ]; then
    printf '%s\n' "$def"
  fi
}

scrub_secrets() {
  local kv1='(token|secret|password|passwd|api_key|apikey)'
  local kv2='(client_secret|access_token|refresh_token)'
  sed -E \
    -e 's/gh[pousr]_[A-Za-z0-9_]{6,}/[REDACTED_TOKEN]/g' \
    -e 's/github_pat_[A-Za-z0-9_]{6,}/[REDACTED_TOKEN]/g' \
    -e 's/AKIA[0-9A-Z]{16}/[REDACTED_KEY]/g' \
    -e 's/AIza[0-9A-Za-z_-]{16,}/[REDACTED_GCP_KEY]/g' \
    -e 's/sk-[A-Za-z0-9_-]{12,}/[REDACTED_SECRET]/g' \
    -e 's/Bearer [A-Za-z0-9._-]+/Bearer [REDACTED_TOKEN]/Ig' \
    -e 's/-----BEGIN [A-Z ]*PRIVATE KEY-----/[REDACTED_KEY]/g' \
    -e "s/${kv1}=[^[:space:]&\"']+/\\1=[REDACTED]/Ig" \
    -e "s/${kv2}=[^[:space:]&\"']+/\\1=[REDACTED]/Ig"
}

scrub_blocklist() {
  local bl=$1 proj=${MEANDERS_GCP_PROJECT:-}
  awk -v bl="$bl" -v proj="$proj" '
    BEGIN { n = 0; if (bl != "") {
      while ((getline ln < bl) > 0) {
        gsub(/^[ \t\r]+|[ \t\r]+$/, "", ln)
        if (ln != "" && substr(ln, 1, 1) != "#") terms[++n] = tolower(ln)
      }
      close(bl) } }
    function repl(t, nd, rp,   lo, nl, ix, out) {
      nl = length(nd); if (nl == 0) return t; out = ""
      while (1) { lo = tolower(t); ix = index(lo, nd); if (ix == 0) break
        out = out substr(t, 1, ix - 1) rp; t = substr(t, ix + nl) }
      return out t }
    { s = $0; if (proj != "") s = repl(s, tolower(proj), "[REDACTED_PROJECT]")
      for (i = 1; i <= n; i++) s = repl(s, terms[i], "[REDACTED]")
      print s }'
}

redact_text() {
  local bl; bl=$(resolve_blocklist)
  printf '%s\n' "$1" | tr -d '\000-\010\013-\037\177' \
    | scrub_secrets | scrub_blocklist "$bl" | cut -c1-500
}

norm_fp_pass() {
  local iso='[0-9]{4}-[0-9]{2}-[0-9]{2}[t ][0-9]{2}:[0-9]{2}:[0-9]{2}'
  iso="${iso}(\\.[0-9]+)?(z|[+-][0-9]{2}:?[0-9]{2})?"
  local uid='[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  local hx='(^|[^0-9a-zA-Z_])[0-9a-f]{16,}([^0-9a-zA-Z_]|$)'
  tr '[:upper:]' '[:lower:]' | sed -E \
    -e "s/${iso}/<ts>/g" -e "s/${uid}/<id>/g" -e "s/${hx}/\\1<hex>\\2/g" \
    -e 's/(^|[^0-9a-zA-Z_])[0-9]+([^0-9a-zA-Z_]|$)/\1<n>\2/g' \
    | tr -s '[:space:]' ' ' | sed -E 's/^ //; s/ $//' | cut -c1-128
}

calc_norm_fp() {
  local cur next
  cur=$(printf '%s' "$1" | norm_fp_pass)
  next=$(printf '%s' "$cur" | norm_fp_pass)
  while [ "$next" != "$cur" ]; do
    cur=$next; next=$(printf '%s' "$cur" | norm_fp_pass)
  done
  printf '%s\n' "${cur:-unknown}"
}

calc_incident_digest() {
  local p blen
  { for p in "incident-v1" "$1" "$2" "$3" "$4"; do
      blen=$(LC_ALL=C printf '%s' "$p" | wc -c | tr -d ' ')
      printf '%s:%s' "$blen" "$p"
    done; } | sha256sum | awk '{print $1}'
}

write_status_atomic() {
  local st=$1 rid=$2 ts=$3 fj=$4 dir tmp cnt merged=$4
  dir=$(dirname "$STATE_FILE"); mkdir -p "$dir"
  chmod 0755 "$dir" 2>/dev/null || true
  if [ "$st" = "FAIL" ] && [ -f "$STATE_FILE" ]; then
    merged=$(jq -c --arg rid "$rid" --argjson nf "$fj" '
      if (.status == "FAIL" and .run_id == $rid)
      then ((.fault_ids // []) + $nf | unique) else $nf end
    ' "$STATE_FILE" 2>/dev/null || printf '%s' "$fj")
  fi
  cnt=$(printf '%s' "$merged" | jq 'length')
  tmp=$(mktemp "${dir}/.status.XXXXXX")
  jq -n --arg st "$st" --arg rid "$rid" --arg ts "$ts" \
    --argjson cnt "$cnt" --argjson fids "$merged" '{
      schema_version: 1, status: $st, run_id: $rid, updated_at: $ts,
      open_faults: $cnt, unreviewed_findings: $cnt,
      fault_ids: $fids, owner_override: null
    }' > "$tmp"
  chmod 0644 "$tmp"; mv -f "$tmp" "$STATE_FILE"
}

sink_aegis() {
  [ -n "$AEGIS_URL" ] || return 0
  local ep="${AEGIS_URL%/}/api/v1/defects"
  case "$AEGIS_URL" in */defects) ep=$AEGIS_URL ;; esac
  if ! "$CURL_BIN" -fsS --connect-timeout 3 --max-time 5 -X POST \
      -H "Content-Type: application/json" -d "$1" "$ep" >/dev/null 2>&1; then
    echo "spot-gate-report: live aegis offline, spooled" >&2
  fi
}

sink_spool() {
  local sf tmp rc=0
  mkdir -p "$SPOOL_DIR"; chmod 0755 "$SPOOL_DIR" 2>/dev/null || true
  sf="${SPOOL_DIR}/defects.jsonl"; tmp=$(mktemp "${SPOOL_DIR}/.defect.XXXXXX")
  if printf '%s\n' "$1" | jq -c . > "$tmp"; then
    chmod 0644 "$tmp"; cat "$tmp" >> "$sf" || rc=1
    chmod 0644 "$sf" 2>/dev/null || true
  else rc=1; fi
  rm -f "$tmp"; return "$rc"
}

sink_github() {
  local ik=$1 src=$2 ttl=$3 bdy=$4 mk="IncidentKey: ${1}" resp ex
  if ! resp=$("$GH_BIN" api --paginate \
      "repos/${REPO}/issues?state=open&per_page=100" 2>/dev/null); then
    echo "spot-gate-report: gh api unavailable for Sink 3" >&2; return 1
  fi
  ex=$(printf '%s' "$resp" | jq -s -r --arg k "$ik" --arg m "$mk" \
    '[add // [] | .[] | select(.pull_request == null) | select(((.title // "")
      | contains($k)) or ((.body // "") | contains($m)))][0].number // empty')
  if [ -n "$ex" ]; then
    "$GH_BIN" api -X POST "repos/${REPO}/issues/${ex}/comments" \
      -f "body=$bdy" >/dev/null || return 1
  else
    "$GH_BIN" api -X POST "repos/${REPO}/issues" -f "title=$ttl" \
      -f "body=$bdy" -f "labels[]=priority:p0" -f "labels[]=${src}" \
      -f "labels[]=mandatory-fix" >/dev/null || return 1
  fi
}

cmd_pass() {
  local run_id="" ts
  while [ $# -gt 0 ]; do
    case "$1" in
      --run-id) req_val $# "$1"; run_id=$2; shift 2 ;;
      *) die "unknown pass option: $1" ;;
    esac
  done
  valid_str "$run_id" || die "invalid or missing --run-id"
  ts=$(now_utc); write_status_atomic "PASS" "$run_id" "$ts" '[]'
}

parse_fail_args() {
  RUN_ID=""; STAGE="B1"; SOURCE="spot-vm"; ERR_CODE="SPOT_GATE_FAILED"
  FAIL_CLS="internal_defect"; SHARD="S1"; SUMMARY=""; ALL_FAULTS=""; DRY_RUN=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --run-id) req_val $# "$1"; RUN_ID=$2; shift 2 ;;
      --stage) req_val $# "$1"; STAGE=$2; shift 2 ;;
      --source) req_val $# "$1"; SOURCE=$2; shift 2 ;;
      --error-code) req_val $# "$1"; ERR_CODE=$2; shift 2 ;;
      --failure-class) req_val $# "$1"; FAIL_CLS=$2; shift 2 ;;
      --shard) req_val $# "$1"; SHARD=$2; shift 2 ;;
      --summary) req_val $# "$1"; SUMMARY=$2; shift 2 ;;
      --repo) req_val $# "$1"; REPO=$2; shift 2 ;;
      --all-fault-ids) req_val $# "$1"; ALL_FAULTS=$2; shift 2 ;;
      --dry-run) DRY_RUN=1; shift ;;
      *) die "unknown fail option: $1" ;;
    esac
  done
  valid_str "$RUN_ID" || die "invalid or missing --run-id"
  [ -n "$SUMMARY" ] || SUMMARY="Shard ${SHARD} failed (${ERR_CODE})"
}

faults_to_json() {
  local csv=$1 def=$2 p=""
  if [ -n "$csv" ]; then
    p=$(printf '%s\n' "$csv" | tr ',' '\n' \
      | sed -E 's/^[ \t]+|[ \t]+$//g' | grep -v '^$' | jq -R . \
      | jq -s -c 'unique' 2>/dev/null || true)
  fi
  [ -n "$p" ] && [ "$p" != "[]" ] && { printf '%s\n' "$p"; return 0; }
  jq -n -c --arg f "$def" '[$f]'
}

cmd_fail() {
  local ts rs rr fp dig ik fid pay fj ttl bdy grc=0
  parse_fail_args "$@"
  ts=$(now_utc); rs=$(redact_text "$SUMMARY"); rr=$(redact_text "$RUN_ID")
  fp=$(calc_norm_fp "${SOURCE}:${STAGE}:${SHARD}:${ERR_CODE}")
  dig=$(calc_incident_digest "$SOURCE" "$ERR_CODE" "$FAIL_CLS" "$fp")
  ik=${dig:0:16}; fid="${ERR_CODE}-${SHARD}-${ik:0:8}"
  pay=$(jq -n -c --arg r "$rr" --arg k "$ik" --arg d "$dig" --arg s "$SOURCE" \
    --arg g "$STAGE" --arg f "$fid" --arg e "$ERR_CODE" --arg c "$FAIL_CLS" \
    --arg p "$fp" --arg m "$rs" --arg t "$ts" '{schema_version:1,run_id:$r,
      incident_key:$k,digest:$d,severity:"P0",source:$s,stage:$g,fault_id:$f,
      error_code:$e,failure_class:$c,normalized_fingerprint:$p,summary:$m,
      created_at:$t}')
  fj=$(faults_to_json "$ALL_FAULTS" "$fid")
  [ "$DRY_RUN" -eq 1 ] && { printf 'DRY-RUN defect: %s\n' "$pay"; return 0; }
  sink_aegis "$pay"; sink_spool "$pay"
  ttl="[P0][${ik}] ${ERR_CODE} on ${SOURCE} (${STAGE}/${SHARD})"
  bdy=$(printf '%s\n%s\n%s\n%s\n' "IncidentKey: ${ik}" "Run: ${rr}" \
    "Fault: ${fid} (${ERR_CODE})" "Summary: ${rs}")
  sink_github "$ik" "$SOURCE" "$ttl" "$bdy" || grc=1
  write_status_atomic "FAIL" "$rr" "$ts" "$fj"
  [ "$grc" -eq 0 ] || echo "spot-gate-report: Sink 3 degraded" >&2
}

main() {
  local cmd=${1:-}
  [ -n "$cmd" ] || die "usage: spot-gate-report.sh <pass|fail> ..."
  shift
  case "$cmd" in
    pass) cmd_pass "$@" ;; fail) cmd_fail "$@" ;;
    redact) redact_text "${1:-}" ;; *) die "unknown subcommand: $cmd" ;;
  esac
}

main "$@"
