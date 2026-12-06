#!/usr/bin/env bash
# Four-sink redacted defect reporter & ADR-0100 status.json writer (ADR-0107).
# REQ: REQ-04-078
# REQ: REQ-23-095
# REQ: REQ-29-022
set -eu; export LC_ALL=C.UTF-8
GH_BIN=${MEANDERS_GH_BIN:-gh}; CURL_BIN=${MEANDERS_CURL_BIN:-curl}
AEGIS_URL=${MEANDERS_AEGIS_URL:-}; REPO=${MEANDERS_GITHUB_REPO:-'{GITHUB_REPO}'}
DATA_ROOT=${MEANDERS_DATA_ROOT:-/srv/data/meanders}
SPOOL_DIR=${MEANDERS_AEGIS_SPOOL_DIR:-${DATA_ROOT}/aegis-spool}
STATE_FILE=${MEANDERS_HEAVY_STATE_FILE:-${DATA_ROOT}/heavy-runs/status.json}
die() { echo "codebuild-report: $1" >&2; exit 2; }
rv() { [ "$1" -ge 2 ] || die "missing $2"; }
valid_str() {
  [ -n "$1" ] && [ -n "$(printf '%s' "$1" | tr -d ' \t')" ] \
    && [ "$(printf '%s' "$1" | LC_ALL=C tr -d '\011\040-\176\200-\377' \
      | wc -c)" -eq 0 ]
}
now_utc() {
  local ts ep rt re='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
  [ -n "${MEANDERS_NOW_UTC+x}" ] || { date -u +%Y-%m-%dT%H:%M:%SZ; return; }
  ts=$MEANDERS_NOW_UTC; [[ "$ts" =~ $re ]] || die "invalid MEANDERS_NOW_UTC"
  ep=$(date -u -d "$ts" +%s 2>/dev/null) || die "bad MEANDERS_NOW_UTC"
  rt=$(date -u -d "@$ep" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null) || die "bad UTC"
  [ "$rt" = "$ts" ] || die "non-calendar MEANDERS_NOW_UTC"; printf '%s\n' "$rt"
}
redact_text() {
  local bl="" def="${DATA_ROOT}/private/blocklist.txt"
  local aid=${MEANDERS_AWS_ACCOUNT_ID:-} bkt=${MEANDERS_CODEBUILD_BUCKET:-}
  local kv='([a-z0-9_]*(secret|token|password|passwd|api_key|apikey|access_key)'
  local a1='arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]{12}:[^[:space:]"'\'']+'
  local a2='arn:aws[a-z-]*:s3:::[^[:space:]"'\'']+'
  local s3u='s3://[a-z0-9][a-z0-9.-]{2,62}(/[^[:space:]"'\'']*)?'
  local ecr='[0-9]{12}\.dkr\.ecr\.[a-z0-9-]+\.amazonaws\.com'
  kv="${kv}[a-z0-9_]*)"
  if [ -n "${MEANDERS_PRIVACY_BLOCKLIST+x}" ]; then
    bl=$MEANDERS_PRIVACY_BLOCKLIST
    [ -f "$bl" ] && [ -r "$bl" ] || die "unreadable blocklist: $bl"
  elif [ -f "$def" ] && [ -r "$def" ]; then bl=$def; fi
  printf '%s\n' "$1" | tr -d '\000-\010\013-\037\177' | sed -E \
    -e 's/(gh[pousr]|github_pat)_[A-Za-z0-9_]{6,}/[REDACTED_TOKEN]/g' \
    -e 's/(AKIA|ASIA)[0-9A-Z]{16}/[REDACTED_KEY]/g' \
    -e "s/${a1}/[REDACTED_ARN]/g" -e "s/${a2}/[REDACTED_ARN]/g" \
    -e "s|${s3u}|[REDACTED_S3]|g" -e "s/${ecr}/[REDACTED_ECR]/g" \
    -e 's/sk-[A-Za-z0-9_-]{12,}/[REDACTED_SECRET]/g' \
    -e 's/Bearer [A-Za-z0-9._-]+/Bearer [REDACTED_TOKEN]/Ig' \
    -e 's/-----BEGIN [A-Z ]*PRIVATE KEY-----/[REDACTED_KEY]/g' \
    -e "s/${kv}=[^[:space:]&\"']+/\\1=[REDACTED]/Ig" | awk \
    -v bl="$bl" -v aid="$aid" -v bkt="$bkt" '
    BEGIN { n=0; if (bl!="") { while ((getline ln < bl) > 0) {
      gsub(/^[ \t\r]+|[ \t\r]+$/, "", ln)
      if (ln!="" && substr(ln,1,1)!="#") t[++n]=tolower(ln) } close(bl) } }
    function rep(s, nd, rp,   nl, ix, out) {
      nl=length(nd); if (!nl) return s; out=""
      while ((ix=index(tolower(s), nd)) > 0) {
        out=out substr(s,1,ix-1) rp; s=substr(s,ix+nl) } return out s }
    { s=$0; if (aid!="") s=rep(s, tolower(aid), "[REDACTED_ACCOUNT]")
      if (bkt!="") s=rep(s, tolower(bkt), "[REDACTED_BUCKET]")
      for (i=1; i<=n; i++) s=rep(s, t[i], "[REDACTED]"); print s }' \
    | cut -c1-500
}
calc_norm_fp() {
  local cur=$1 nx iso='[0-9]{4}-[0-9]{2}-[0-9]{2}[t ][0-9]{2}:[0-9]{2}:[0-9]{2}'
  local uid='[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  local hx='(^|[^0-9a-zA-Z_])[0-9a-f]{16,}([^0-9a-zA-Z_]|$)'
  iso="${iso}(\\.[0-9]+)?(z|[+-][0-9]{2}:?[0-9]{2})?"
  while :; do
    nx=$(printf '%s' "$cur" | tr '[:upper:]' '[:lower:]' | sed -E \
      -e "s/${iso}/<ts>/g" -e "s/${uid}/<id>/g" -e "s/${hx}/\\1<hex>\\2/g" \
      -e 's/(^|[^0-9a-zA-Z_])[0-9]+([^0-9a-zA-Z_]|$)/\1<n>\2/g' \
      | tr -s '[:space:]' ' ' | sed -E 's/^ //; s/ $//' | cut -c1-128)
    [ "$nx" = "$cur" ] && break; cur=$nx
  done; printf '%s\n' "${cur:-unknown}"
}
calc_digest() {
  local p b; for p in "incident-v1" "$1" "$2" "$3" "$4"; do
    b=$(LC_ALL=C printf '%s' "$p" | wc -c | tr -d ' '); printf '%s:%s' "$b" "$p"
  done | sha256sum | awk '{print $1}'
}
write_status_atomic() {
  local st=$1 rid=$2 ts=$3 fj=$4 dir tmp cnt mg=$4
  dir=$(dirname "$STATE_FILE"); mkdir -p "$dir"
  ( flock -x 9
    if [ "$st" = "FAIL" ] && [ -f "$STATE_FILE" ]; then
      mg=$(jq -c --arg r "$rid" --argjson nf "$fj" 'if (.status=="FAIL" and
        .run_id==$r) then ((.fault_ids//[])+$nf|unique) else $nf end' \
        "$STATE_FILE" 2>/dev/null || printf '%s' "$fj"); fi
    cnt=$(printf '%s' "$mg" | jq 'length')
    tmp=$(mktemp "${dir}/.status.XXXXXX") || exit 2
    jq -n --arg st "$st" --arg r "$rid" --arg ts "$ts" --argjson c "$cnt" \
      --argjson f "$mg" '{schema_version:1,status:$st,run_id:$r,
        updated_at:$ts,open_faults:$c,unreviewed_findings:$c,fault_ids:$f,
        owner_override:null}' > "$tmp" || { rm -f "$tmp"; exit 2; }
    chmod 0644 "$tmp"; mv -f "$tmp" "$STATE_FILE"
  ) 9>"${STATE_FILE}.lock"
}
sink_all_defects() {
  local pay=$1 ik=$2 src=$3 ttl=$4 bdy=$5 ep sf tmp resp ex rc=0
  local deg="codebuild-report: Sink 3 degraded"
  if [ -n "$AEGIS_URL" ]; then
    ep="${AEGIS_URL%/}/api/v1/defects"
    case "$AEGIS_URL" in */defects) ep=$AEGIS_URL ;; esac
    "$CURL_BIN" -fsS --connect-timeout 3 --max-time 5 -X POST \
      -H "Content-Type: application/json" -d "$pay" "$ep" >/dev/null 2>&1 \
      || echo "codebuild-report: live aegis offline, spooled" >&2; fi
  mkdir -p "$SPOOL_DIR"; sf="${SPOOL_DIR}/defects.jsonl"
  ( flock -x 9; tmp=$(mktemp "${SPOOL_DIR}/.defect.XXXXXX") || exit 1
    printf '%s\n' "$pay" | jq -c . > "$tmp" && chmod 0644 "$tmp" \
      && cat "$tmp" >> "$sf" && chmod 0644 "$sf" || rc=1
    rm -f "$tmp"; exit "$rc" ) 9>"${sf}.lock" || return 1
  resp=$("$GH_BIN" api --paginate \
    "repos/${REPO}/issues?state=open&per_page=100" 2>/dev/null) || {
    echo "$deg" >&2; return 0; }
  ex=$(printf '%s' "$resp" | jq -s -r --arg k "$ik" --arg m "IncidentKey: $ik" \
    '[.[]|if type=="array" then .[] else empty end|select(type=="object" and
      .pull_request==null)|select(((.title//"")|contains($k)) or
      ((.body//"")|contains($m)))][0].number // empty' 2>/dev/null) || {
    echo "$deg" >&2; return 0; }
  if [[ "$ex" =~ ^[0-9]+$ ]]; then
    "$GH_BIN" api -X POST "repos/${REPO}/issues/${ex}/comments" -f "body=$bdy" \
      >/dev/null || echo "$deg" >&2
  else "$GH_BIN" api -X POST "repos/${REPO}/issues" -f "title=$ttl" \
    -f "body=$bdy" -f "labels[]=priority:p0" -f "labels[]=${src}" \
    -f "labels[]=mandatory-fix" >/dev/null || echo "$deg" >&2; fi
}
parse_fail_args() {
  RUN_ID=""; STAGE="B1"; SOURCE="codebuild"; ERR_CODE="CODEBUILD_GATE_FAILED"
  FAIL_CLS="internal_defect"; SHARD="S1"; SUMMARY=""; ART_PATH=""; DRY_RUN=0
  ALL_FAULTS=""
  while [ $# -gt 0 ]; do case "$1" in
    --dry-run) DRY_RUN=1; shift; continue ;;
    --run-id) rv $# "$1"; RUN_ID=$2 ;; --stage) rv $# "$1"; STAGE=$2 ;;
    --source) rv $# "$1"; SOURCE=$2 ;; --shard) rv $# "$1"; SHARD=$2 ;;
    --error-code) rv $# "$1"; ERR_CODE=$2 ;;
    --failure-class) rv $# "$1"; FAIL_CLS=$2 ;;
    --summary) rv $# "$1"; SUMMARY=$2 ;; --repo) rv $# "$1"; REPO=$2 ;;
    --artifact-path) rv $# "$1"; ART_PATH=$2 ;;
    --all-fault-ids) rv $# "$1"; ALL_FAULTS=$2 ;;
    *) die "unknown fail option: $1" ;;
  esac; shift 2; done
  valid_str "$RUN_ID" || die "invalid or missing --run-id"
  case "$SOURCE" in codebuild|dell-ci) ;; *) die "bad --source: $SOURCE" ;; esac
  case "$ERR_CODE" in STALL_TIMEOUT|TIMED_OUT|BLOCK_BUDGET_EXCEEDED|\
    CODEBUILD_GATE_FAILED|DELL_GATE_FAILED) ;; *) die "bad --error-code" ;; esac
  [ -n "$SUMMARY" ] || SUMMARY="Shard ${SHARD} failed (${ERR_CODE})"
}
cmd_fail() {
  local ts rs rr rg rsh ra="" raf="" fp dig ik fid pay fj ttl bdy
  parse_fail_args "$@"; ts=$(now_utc)
  rs=$(redact_text "$SUMMARY"); rr=$(redact_text "$RUN_ID")
  rg=$(redact_text "$STAGE"); rsh=$(redact_text "$SHARD")
  [ -z "$ART_PATH" ] || ra=$(redact_text "$ART_PATH")
  [ -z "$ALL_FAULTS" ] || raf=$(redact_text "$ALL_FAULTS")
  fp=$(calc_norm_fp "${SOURCE}:${rg}:${rsh}:${ERR_CODE}")
  dig=$(calc_digest "$SOURCE" "$ERR_CODE" "$FAIL_CLS" "$fp")
  ik=${dig:0:16}; fid="${ERR_CODE}-${rsh}-${ik:0:8}"
  pay=$(jq -n -c --arg r "$rr" --arg k "$ik" --arg d "$dig" --arg s "$SOURCE" \
    --arg g "$rg" --arg f "$fid" --arg e "$ERR_CODE" --arg c "$FAIL_CLS" \
    --arg p "$fp" --arg m "$rs" --arg a "$ra" --arg t "$ts" '{schema_version:1,
      run_id:$r,incident_key:$k,digest:$d,severity:"P0",source:$s,stage:$g,
      fault_id:$f,error_code:$e,failure_class:$c,normalized_fingerprint:$p,
      summary:$m,artifact_path:$a,created_at:$t}')
  fj=$(jq -n -c --arg f "$fid" --arg csv "$raf" 'if $csv=="" then [$f]
    else ($csv|split(",")|map(gsub("^[ \t]+|[ \t]+$";""))|map(select(length>0))
      |unique|if length>0 then . else [$f] end) end')
  if [ "$DRY_RUN" -eq 1 ]; then printf 'DRY-RUN defect: %s\n' "$pay"; return; fi
  ttl="[P0][${ik}] ${ERR_CODE} on ${SOURCE} (${rg}/${rsh})"
  bdy=$(printf 'IncidentKey: %s\nRun: %s\nFault: %s (%s)\nSummary: %s' \
    "$ik" "$rr" "$fid" "$ERR_CODE" "$rs")
  [ -z "$ra" ] || bdy="${bdy}"$'\n'"Artifact: ${ra}"
  write_status_atomic "FAIL" "$rr" "$ts" "$fj"
  sink_all_defects "$pay" "$ik" "$SOURCE" "$ttl" "$bdy"
}
main() {
  local cmd=${1:-} rid="" ts; [ -n "$cmd" ] || die "usage: codebuild-report.sh"
  shift; case "$cmd" in
    pass) [ "${1:-}" = "--run-id" ] && [ $# -eq 2 ] || die "bad pass args"
      rid=$(redact_text "$2"); valid_str "$rid" || die "invalid --run-id"
      ts=$(now_utc); write_status_atomic "PASS" "$rid" "$ts" '[]' ;;
    fail) cmd_fail "$@" ;; redact) redact_text "${1:-}" ;;
    *) die "unknown subcommand: $cmd" ;;
  esac; }
main "$@"
