#!/usr/bin/env bash
# Serverless AWS CodeBuild (eu-west-1) gate runner & Dell flock -n overflow.
# Enforces spend guard, auto-cancel, Lambda docs routing, free polling,
# compact download + dual 7d/2GB prune, SLA, stall detection & 4-sink report.
# REQ: REQ-04-078
# REQ: REQ-04-079
# REQ: REQ-04-080
# REQ: REQ-04-081
# REQ: REQ-15-123
# REQ: REQ-15-124
# REQ: REQ-20-029
# REQ: REQ-23-095
# REQ: REQ-23-096
# REQ: REQ-29-021
# REQ: REQ-29-022
# REQ: REQ-29-024
# REQ: REQ-29-025
set -eu; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
REPORT_BIN="${HERE}/codebuild-report.sh"; SPEND_BIN="${HERE}/codebuild-spend.sh"
PRUNE_BIN="${HERE}/codebuild-prune.sh"
DATA_ROOT=${MEANDERS_DATA_ROOT:-/srv/data/meanders}
AWS_BIN=${MEANDERS_AWS_BIN:-/srv/data/meanders/tools/aws-cli/bin/aws}
AWS_REGION=${MEANDERS_AWS_REGION:-eu-west-1}; GH_BIN=${MEANDERS_GH_BIN:-gh}
REPO=${MEANDERS_GITHUB_REPO:-'{GITHUB_REPO}'}
PROJECT=${MEANDERS_CODEBUILD_PROJECT:-}; BUCKET=${MEANDERS_CODEBUILD_BUCKET:-}
DOCS_PROJECT=${MEANDERS_CODEBUILD_DOCS_PROJECT:-}
ART_DIR=${MEANDERS_CI_ARTIFACTS_DIR:-${DATA_ROOT}/ci-artifacts}
DELL_LOCK=${MEANDERS_DELL_HEAVY_LOCK:-${DATA_ROOT}/locks/dell-heavy-test.lock}
WARN_SECS=${MEANDERS_CB_WARN_SECS:-900}
HARD_SECS=${MEANDERS_CB_HARD_SECS:-1800}
POLL_SECS=${MEANDERS_CB_POLL_SECS:-15}; MAX_MODS=${MEANDERS_CB_MAX_MODULES:-3}
STAGE="B1"; SHARD="S1"; BRANCH="main"; HEAD_REF=""; MODULES=""; CMD=""
RUN_ID=""; COMMIT_SHA=${MEANDERS_COMMIT_SHA:-}; PREV_SHA=${MEANDERS_PREV_SHA:-}
BUILDSPEC_FILE=""; MOCK_DIR=""; DRY_RUN=0; ALLOW_FB=0; DOCS_ONLY=0
USE_BATCH=0; DELL_OR_CB=0; DELL_ONLY=0; MODE="codebuild"; COMPUTE="2xlarge"
TARGET_PROJ=""; WORK_DIR=""; STAGING_DIR=""; ACTIVE_ID=""; ACTIVE_BATCH=0
BUILD_DONE=1; CLEANED_UP=0; ELAPSED=0; BUILD_UNITS=1; BUILD_STATUS=""
STALL_HIT=0; FAIL_DETAIL=""; ARTIFACT_OUT=""; DELL_LOCK_HELD_FD=0; SLEEP_PID=""
die() { echo "run-codebuild-gate: $1" >&2; exit "${2:-2}"; }
nv() { [ "$1" -ge 2 ] || die "missing value for $2"; }
usage() {
  printf '%s\n' "Usage: run-codebuild-gate.sh [--project p] [--docs-project d]"
  printf '%s\n' \
    "  [--docs-only] [--batch] [--branch ref] [--sha s] [--prev-sha p]" \
    "  [--modules a,b] [--stage B1..B5] [--shard id] [--bucket b] [--cmd c]" \
    "  [--run-id id] [--dell-or-codebuild] [--dell-only] [--dry-run]" \
    "  [--allow-dell-fallback] [--warn-secs n] [--hard-secs n]" \
    "  [--poll-secs n] [--repo o/r] [--mock-dir d]"
}
parse_args() {
  while [ $# -gt 0 ]; do case "$1" in
    --docs-only) DOCS_ONLY=1; shift; continue ;;
    --batch) USE_BATCH=1; shift; continue ;;
    --dell-or-codebuild) DELL_OR_CB=1; shift; continue ;;
    --dell-only) DELL_ONLY=1; shift; continue ;;
    --allow-dell-fallback) ALLOW_FB=1; shift; continue ;;
    --dry-run) DRY_RUN=1; shift; continue ;; -h|--help) usage; exit 0 ;;
    --project) nv $# "$1"; PROJECT=$2 ;;
    --docs-project) nv $# "$1"; DOCS_PROJECT=$2 ;;
    --branch) nv $# "$1"; BRANCH=$2 ;; --sha) nv $# "$1"; COMMIT_SHA=$2 ;;
    --prev-sha) nv $# "$1"; PREV_SHA=$2 ;; --modules) nv $# "$1"; MODULES=$2 ;;
    --stage) nv $# "$1"; STAGE=$2 ;; --shard) nv $# "$1"; SHARD=$2 ;;
    --bucket) nv $# "$1"; BUCKET=$2 ;; --run-id) nv $# "$1"; RUN_ID=$2 ;;
    --cmd) nv $# "$1"; CMD=$2 ;; --warn-secs) nv $# "$1"; WARN_SECS=$2 ;;
    --hard-secs) nv $# "$1"; HARD_SECS=$2 ;;
    --poll-secs) nv $# "$1"; POLL_SECS=$2 ;;
    --repo) nv $# "$1"; REPO=$2 ;; --mock-dir) nv $# "$1"; MOCK_DIR=$2 ;;
    *) die "unknown option: $1" ;;
  esac; shift 2; done
}
init_env() {
  local tmp_base
  command -v jq >/dev/null 2>&1 || die "jq is required"
  [ -x "$REPORT_BIN" ] && [ -x "$SPEND_BIN" ] && [ -x "$PRUNE_BIN" ] \
    || die "missing CodeBuild helper script"
  case "$STAGE" in B1|B2|B3|B4|B5) ;; *) die "invalid --stage: $STAGE" ;; esac
  [[ "$WARN_SECS" =~ ^[1-9][0-9]*$ ]] || die "invalid --warn-secs"
  [[ "$HARD_SECS" =~ ^[1-9][0-9]*$ ]] || die "invalid --hard-secs"
  [ "$WARN_SECS" -lt "$HARD_SECS" ] || die "warn-secs must be < hard-secs"
  [[ "$POLL_SECS" =~ ^(0|[1-9][0-9]*)$ ]] || die "invalid --poll-secs"
  [[ "$MAX_MODS" =~ ^[1-9][0-9]*$ ]] || die "invalid max modules"
  [[ "$BRANCH" =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ ]] \
    && [[ "$BRANCH" != *".."* ]] || die "invalid --branch"
  [ -z "$COMMIT_SHA" ] || [[ "$COMMIT_SHA" =~ ^[0-9a-f]{64}$ ]] \
    || die "invalid --sha"
  [ -z "$PREV_SHA" ] || [[ "$PREV_SHA" =~ ^(0{40}|[0-9a-f]{64})$ ]] \
    || die "invalid --prev-sha"
  if [ -n "$MOCK_DIR" ]; then
    local md=$MOCK_DIR
    [ -d "$md" ] || die "missing --mock-dir: $md"; export PATH="${md}:${PATH}"
    [ -n "${MEANDERS_AWS_BIN+x}" ] || [ ! -x "$md/aws" ] || AWS_BIN="$md/aws"
    [ -n "${MEANDERS_GH_BIN+x}" ] || [ ! -x "$md/gh" ] || GH_BIN="$md/gh"
    [ -n "${MEANDERS_CURL_BIN+x}" ] || [ ! -x "$md/curl" ] \
      || export MEANDERS_CURL_BIN="$md/curl"
  fi
  export MEANDERS_GH_BIN="$GH_BIN" MEANDERS_GITHUB_REPO="$REPO" \
    MEANDERS_CODEBUILD_BUCKET="$BUCKET"
  [ -n "$RUN_ID" ] \
    || RUN_ID="${MEANDERS_RUN_ID:-cb-$(date -u +%Y%m%dT%H%M%SZ)-$$}"
  if [ "$DRY_RUN" -eq 0 ]; then
    tmp_base=${TMPDIR:-${DATA_ROOT}/tmp}
    mkdir -p "$tmp_base" || die "cannot create tmp dir: $tmp_base"
    WORK_DIR=$(mktemp -d "${tmp_base}/cb-gate.XXXXXX")
    trap 'cleanup_all' EXIT; trap 'on_signal 130' INT; trap 'on_signal 143' TERM
  fi
}
init_routing() {
  local cnt=0
  case "$BRANCH" in
    refs/*) HEAD_REF=$BRANCH ;; v[0-9]*) HEAD_REF="refs/tags/${BRANCH}" ;;
    *) HEAD_REF="refs/heads/${BRANCH}" ;;
  esac
  if [ "$DOCS_ONLY" -eq 1 ]; then
    COMPUTE="lambda"; BUILDSPEC_FILE="${HERE}/buildspec-docs.yml"
    TARGET_PROJ=${DOCS_PROJECT:-${PROJECT:+${PROJECT%-ci}-docs}}
  else COMPUTE="2xlarge"; BUILDSPEC_FILE="${HERE}/buildspec.yml"
    TARGET_PROJ=$PROJECT; fi
  if [ -n "$MODULES" ]; then
    cnt=$(printf '%s\n' "$MODULES" | tr ',' '\n' \
      | sed -E 's/^[ \t]+|[ \t]+$//g' | grep -c -v '^$' || true)
    if [ "$cnt" -gt "$MAX_MODS" ]; then USE_BATCH=1
      echo "WARNING: ${cnt} modules > ${MAX_MODS} max; enabling --batch" >&2
    fi; fi
}
cleanup_all() {
  [ "$CLEANED_UP" -eq 0 ] || return 0; CLEANED_UP=1; trap '' INT TERM
  [ -z "$SLEEP_PID" ] || kill "$SLEEP_PID" 2>/dev/null || true
  if [ "$DRY_RUN" -eq 0 ] && [ "$BUILD_DONE" -eq 0 ] \
      && [ -n "$ACTIVE_ID" ]; then
    local sc="stop-build"; [ "$ACTIVE_BATCH" -eq 1 ] && sc="stop-build-batch"
    "$AWS_BIN" codebuild "$sc" --region "$AWS_REGION" --id "$ACTIVE_ID" \
      >/dev/null 2>&1 || true; BUILD_DONE=1
  fi
  [ "$DELL_LOCK_HELD_FD" -eq 1 ] && { flock -u 8 2>/dev/null || true
    DELL_LOCK_HELD_FD=0; }
  [ -n "$STAGING_DIR" ] && [ -d "$STAGING_DIR" ] && rm -rf -- "$STAGING_DIR" \
    || true
  [ -n "$WORK_DIR" ] && [ -d "$WORK_DIR" ] && rm -rf -- "$WORK_DIR" || true
}
on_signal() { trap '' INT TERM; cleanup_all; exit "$1"; }
stop_dell_gradle() {
  local gb=${MEANDERS_GRADLEW_BIN:-}
  if [ -n "$gb" ] && [ -x "$gb" ]; then "$gb" --stop >/dev/null 2>&1 || true
  elif [ -z "$MOCK_DIR" ] && [ -x "./gradlew" ]; then
    ./gradlew --stop >/dev/null 2>&1 || true; fi
}
run_dell_cmd() {
  local t0 t1 el rc=0 sum=""
  [ -n "$CMD" ] || die "--cmd is required in dell-ci mode" 2
  t0=$(date -u +%s)
  timeout --kill-after=2 "$HARD_SECS" bash -c "$CMD" \
    >"${WORK_DIR}/dell.log" 2>&1 || rc=$?
  t1=$(date -u +%s); el=$((t1 - t0))
  if [ -n "$MOCK_DIR" ] && [ -n "${MEANDERS_MOCK_ELAPSED_SECS:-}" ]; then
    el=$MEANDERS_MOCK_ELAPSED_SECS; fi
  stop_dell_gradle
  if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ] || [ "$el" -gt "$HARD_SECS" ]; then
    "$REPORT_BIN" fail --run-id "$RUN_ID" --stage "$STAGE" --source dell-ci \
      --error-code BLOCK_BUDGET_EXCEEDED --failure-class resource_exhaustion \
      --shard "$SHARD" --repo "$REPO" \
      --summary "Dell shard ${SHARD} hit ${el}s > ${HARD_SECS}s cap"
    return 5
  elif [ "$rc" -ne 0 ]; then
    sum=$(tail -n 5 "${WORK_DIR}/dell.log" | tr '\n' ' ')
    "$REPORT_BIN" fail --run-id "$RUN_ID" --stage "$STAGE" --source dell-ci \
      --error-code DELL_GATE_FAILED --failure-class internal_defect \
      --shard "$SHARD" --repo "$REPO" --summary "${sum:-Dell command failed}"
    return 1
  fi
  if [ "$el" -gt "$WARN_SECS" ]; then
    echo "WARNING: Dell ${SHARD} took ${el}s (> ${WARN_SECS}s target)" >&2; fi
  "$REPORT_BIN" pass --run-id "$RUN_ID"
}
run_dell_locked() {
  local rc=0
  [ -n "$CMD" ] || die "--cmd is required in dell-ci mode" 2
  if [ "$DELL_LOCK_HELD_FD" -eq 1 ] \
      || [ "${MEANDERS_DELL_HEAVY_LOCK_HELD:-0}" = "1" ]; then
    run_dell_cmd || rc=$?; return "$rc"; fi
  mkdir -p "$(dirname "$DELL_LOCK")"; exec 8>"$DELL_LOCK"
  flock -x 8; DELL_LOCK_HELD_FD=1
  MEANDERS_DELL_HEAVY_LOCK_HELD=1 run_dell_cmd || rc=$?
  flock -u 8; DELL_LOCK_HELD_FD=0; return "$rc"
}
resolve_execution_mode() {
  local -a sp_args=(check)
  [ "$ALLOW_FB" -eq 1 ] && sp_args+=(--allow-dell-fallback)
  [ "$DRY_RUN" -eq 1 ] && sp_args+=(--dry-run)
  [ "$DELL_ONLY" -eq 1 ] && { MODE="dell-ci"; return 0; }
  if [ "$DELL_OR_CB" -eq 1 ]; then
    if [ "${MEANDERS_DELL_HEAVY_LOCK_HELD:-0}" = "1" ]; then
      MODE="dell-ci"; return 0; fi
    if [ "$DRY_RUN" -eq 1 ]; then
      MODE=$("$SPEND_BIN" check --allow-dell-fallback --dry-run); return 0; fi
    mkdir -p "$(dirname "$DELL_LOCK")"; exec 8>"$DELL_LOCK"
    if flock -n 8; then
      DELL_LOCK_HELD_FD=1; export MEANDERS_DELL_HEAVY_LOCK_HELD=1
      MODE="dell-ci"; return 0; fi
    exec 8>&-; MODE=$("$SPEND_BIN" check --allow-dell-fallback)
    if [ "$MODE" = "codebuild" ]; then
      echo "run-codebuild-gate: Dell lock busy; overflowing to CodeBuild" >&2
    else echo "run-codebuild-gate: spend cutoff hit; waiting on Dell lock" >&2
    fi; return 0
  fi
  MODE=$("$SPEND_BIN" "${sp_args[@]}")
}
stop_superseded_kind() {
  local lcmd=$1 gcmd=$2 scmd=$3 arr=$4 stf=$5 lj bj old_id
  local -a ids=()
  lj=$("$AWS_BIN" codebuild "$lcmd" --region "$AWS_REGION" \
    --project-name "$TARGET_PROJ" --sort-order DESCENDING --output json \
    2>/dev/null) || return 0
  mapfile -t ids < <(printf '%s' "$lj" | jq -r '.ids[:20][]?' 2>/dev/null)
  [ "${#ids[@]}" -gt 0 ] || return 0
  bj=$("$AWS_BIN" codebuild "$gcmd" --region "$AWS_REGION" --ids "${ids[@]}" \
    --output json 2>/dev/null) || return 0
  while IFS= read -r old_id; do
    [ -n "$old_id" ] || continue
    "$AWS_BIN" codebuild "$scmd" --region "$AWS_REGION" --id "$old_id" \
      >/dev/null 2>&1 || true
  done < <(printf '%s' "$bj" | jq -r --arg br "$BRANCH" --arg hr "$HEAD_REF" \
    --arg a "$arr" --arg s "$stf" '.[$a][]?|select(.[$s]=="IN_PROGRESS" and
      (((.environment.environmentVariables//[])
        |map(select(.name=="MEANDERS_HEAD_REF")|.value)[0]
        //.sourceVersion//"main") as $r | ($r==$br or $r==$hr)))|.id' \
    2>/dev/null)
}
cancel_superseded() {
  stop_superseded_kind list-builds-for-project batch-get-builds stop-build \
    builds buildStatus
  [ "$DOCS_ONLY" -eq 0 ] || return 0
  stop_superseded_kind list-build-batches-for-project batch-get-build-batches \
    stop-build-batch buildBatches buildBatchStatus
}
resolve_git_shas() {
  local gr=""
  if [ -z "$COMMIT_SHA" ]; then
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 && gr="." \
      || { git -C "${HERE}/../.." rev-parse --is-inside-work-tree \
        >/dev/null 2>&1 && gr="${HERE}/../.."; }
    [ -n "$gr" ] || die "MEANDERS_COMMIT_SHA/--sha required outside git" 2
    COMMIT_SHA=$(git -C "$gr" rev-parse --verify "${BRANCH}^{commit}" \
      2>/dev/null || git -C "$gr" rev-parse --verify HEAD 2>/dev/null || true)
    [ -n "$PREV_SHA" ] || PREV_SHA=$(git -C "$gr" rev-parse --verify \
      "${COMMIT_SHA}~1" 2>/dev/null || true)
  fi
  [[ "$COMMIT_SHA" =~ ^[0-9a-f]{64}$ ]] \
    || die "COMMIT_SHA must be 64-char SHA-256 hex" 2
  [ -r "$BUILDSPEC_FILE" ] || die "missing buildspec: $BUILDSPEC_FILE" 2
}
start_build() {
  local sj bid sub="start-build" jqf='.build.id'
  resolve_git_shas
  local -a ov=("name=MEANDERS_COMMIT_SHA,value=${COMMIT_SHA},type=PLAINTEXT"
    "name=MEANDERS_HEAD_REF,value=${HEAD_REF},type=PLAINTEXT")
  [ -z "$PREV_SHA" ] \
    || ov+=("name=MEANDERS_PREV_SHA,value=${PREV_SHA},type=PLAINTEXT")
  cancel_superseded
  [ "$USE_BATCH" -eq 1 ] && { sub="start-build-batch"; jqf='.buildBatch.id'; }
  sj=$("$AWS_BIN" codebuild "$sub" --region "$AWS_REGION" \
    --project-name "$TARGET_PROJ" \
    --buildspec-override "file://${BUILDSPEC_FILE}" \
    --environment-variables-override "${ov[@]}" --output json) \
    || die "${sub} failed" 1
  bid=$(printf '%s' "$sj" | jq -er "$jqf") || die "missing build id" 1
  [[ "$bid" =~ ^[A-Za-z0-9][A-Za-z0-9_.:-]*$ ]] && [[ "$bid" != *".."* ]] \
    || die "invalid build id: $bid" 1
  ACTIVE_BATCH=$USE_BATCH; ACTIVE_ID=$bid; BUILD_DONE=0
}
poll_build() {
  local pj t0 t1 j_el="" empty_n=0 grp_n=1
  t0=$(date -u +%s)
  local gc="batch-get-builds" jqst='.builds[0].buildStatus // ""'
  [ "$ACTIVE_BATCH" -eq 1 ] && { gc="batch-get-build-batches"
    jqst='.buildBatches[0].buildBatchStatus // ""'; }
  while :; do
    pj=$("$AWS_BIN" codebuild "$gc" --region "$AWS_REGION" --ids "$ACTIVE_ID" \
      --output json) || die "${gc} failed" 1
    BUILD_STATUS=$(printf '%s' "$pj" | jq -r "$jqst")
    printf '%s\n' "$pj" > "${WORK_DIR}/poll.json"
    case "$BUILD_STATUS" in
      SUCCEEDED|FAILED|FAULT|TIMED_OUT|STOPPED) BUILD_DONE=1; break ;;
      '') empty_n=$((empty_n + 1))
        [ "$empty_n" -lt 5 ] || die "empty CodeBuild status" 1 ;;
      IN_PROGRESS) empty_n=0 ;; *) BUILD_DONE=1; break ;;
    esac
    if [ "$POLL_SECS" -gt 0 ]; then
      sleep "$POLL_SECS" & SLEEP_PID=$!; wait "$SLEEP_PID" 2>/dev/null || true
      SLEEP_PID=""; fi
  done
  t1=$(date -u +%s); ELAPSED=$((t1 - t0))
  j_el=$(jq -r 'def ts: if type=="number" then . elif type=="string" then
    (sub("\\.[0-9]+";"")|sub("\\+00:00$";"Z")|fromdateiso8601) else empty end;
    (.builds[0]//.buildBatches[0])|if (.startTime and .endTime) then
    (((.endTime|ts)-(.startTime|ts))|floor) else "" end' \
    "${WORK_DIR}/poll.json" 2>/dev/null || true)
  [[ "$j_el" =~ ^[0-9]+$ ]] && ELAPSED=$j_el || true
  if [ "$ACTIVE_BATCH" -eq 1 ]; then
    grp_n=$(jq -r '(.buildBatches[0].buildGroups//[])|length' \
      "${WORK_DIR}/poll.json" 2>/dev/null || echo 1)
    [[ "$grp_n" =~ ^[1-9][0-9]*$ ]] && BUILD_UNITS=$grp_n || BUILD_UNITS=1
  else BUILD_UNITS=1; fi
  [ -n "$MOCK_DIR" ] && [ -n "${MEANDERS_MOCK_ELAPSED_SECS:-}" ] \
    && ELAPSED=$MEANDERS_MOCK_ELAPSED_SECS || true
}
detect_stall() {
  local dst=$1 sf="" bs="" f="" sd=""
  FAIL_DETAIL=$(jq -r '(.builds[0]//.buildBatches[0])|[(.phases[]?.contexts[]?
    .message//empty|select(length>0)),(.exportedEnvironmentVariables[]?
    |"\(.name)=\(.value)")]|join(" ")' "${WORK_DIR}/poll.json" 2>/dev/null \
    || true)
  sf=$(find "$dst" -maxdepth 4 -type f \( -name 'stall-killed' \
    -o -name 'stall-dump.txt' -o -name 'stall.log' \) 2>/dev/null \
    | head -1 || true)
  bs=$(find "$dst" -maxdepth 4 -type f -name 'build-summary.json' \
    2>/dev/null || true)
  if [ -n "$sf" ]; then STALL_HIT=1
  elif [ -n "$bs" ]; then
    while IFS= read -r f; do
      [ -n "$f" ] && jq -e '.error_code == "STALL_TIMEOUT"' "$f" \
        >/dev/null 2>&1 && STALL_HIT=1
    done <<< "$bs"
  elif [[ "$FAIL_DETAIL" != *"Error while executing command:"* ]] \
      && printf '%s' "$FAIL_DETAIL" | grep -q 'STALL_TIMEOUT'; then
    STALL_HIT=1; fi
  if [ "$STALL_HIT" -eq 1 ]; then
    sd=$(find "$dst" -maxdepth 4 -type f \
      \( -name 'stall-dump.txt' -o -name 'stall.log' \) 2>/dev/null \
      | head -1 || true); [ -z "$sd" ] || ARTIFACT_OUT=$sd; fi
}
download_and_prune() {
  local safe_id dst s3_uri="" loc=""
  safe_id=$(printf '%s' "$ACTIVE_ID" \
    | sed -E 's/[^A-Za-z0-9_-]/_/g; s/^\.+/_/; s/\.tmp$/_tmp/')
  [[ "$safe_id" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || die "unsafe build id" 1
  mkdir -p "$ART_DIR"; STAGING_DIR="${ART_DIR}/.staging-${safe_id}.$$"
  mkdir -p "$STAGING_DIR"
  loc=$(jq -r '(.builds[0]//.buildBatches[0]).artifacts.location//""' \
    "${WORK_DIR}/poll.json" 2>/dev/null || true)
  case "$loc" in
    arn:aws*:s3:::*) s3_uri="s3://${loc#arn:aws*:s3:::}" ;;
    s3://*) s3_uri="$loc" ;;
    *) [ -z "$BUCKET" ] || s3_uri="s3://${BUCKET}/artifacts/${ACTIVE_ID}/" ;;
  esac
  if [ -n "$s3_uri" ]; then
    "$AWS_BIN" s3 cp --recursive "${s3_uri%/}/" "$STAGING_DIR/" \
      --region "$AWS_REGION" --exclude "*" --include "*.xml" --include "*.log" \
      --include "*.json" --include "*.txt" --include "stall-killed" \
      --include "*/stall-killed" >/dev/null 2>&1 || true; fi
  jq -n --arg id "$ACTIVE_ID" --arg st "$BUILD_STATUS" --arg c "$COMPUTE" \
    --argjson el "$ELAPSED" --argjson u "$BUILD_UNITS" \
    '{build_id:$id,status:$st,compute:$c,elapsed_secs:$el,units:$u}' \
    > "${STAGING_DIR}/build-meta.json"
  chmod 0644 "${STAGING_DIR}/build-meta.json"
  dst="${ART_DIR}/${safe_id}"; rm -rf -- "$dst"
  mv -f "$STAGING_DIR" "$dst"; STAGING_DIR=""; ARTIFACT_OUT=$dst
  detect_stall "$dst"
  "$PRUNE_BIN" --dir "$ART_DIR" >/dev/null || true
}
evaluate_codebuild() {
  local ec="" fc="resource_exhaustion" rc=5 sum=""
  "$SPEND_BIN" record --compute "$COMPUTE" \
    --seconds "$((ELAPSED * BUILD_UNITS))" || true
  if [ "$STALL_HIT" -eq 1 ]; then
    ec="STALL_TIMEOUT"; rc=6
    sum="CodeBuild ${ACTIVE_ID} STALL_TIMEOUT ${FAIL_DETAIL}"
  elif [ "$BUILD_STATUS" = "TIMED_OUT" ]; then
    ec="TIMED_OUT"; sum="CodeBuild ${ACTIVE_ID} kill timeout (${ELAPSED}s)"
  elif [ "$ELAPSED" -gt "$HARD_SECS" ]; then
    ec="BLOCK_BUDGET_EXCEEDED"
    sum="CodeBuild ${ACTIVE_ID} hit ${ELAPSED}s > ${HARD_SECS}s SLA"
  elif [ "$BUILD_STATUS" != "SUCCEEDED" ]; then
    ec="CODEBUILD_GATE_FAILED"; fc="internal_defect"; rc=1
    sum="CodeBuild ${ACTIVE_ID} ${BUILD_STATUS} ${FAIL_DETAIL}"
  fi
  if [ -n "$ec" ]; then
    "$REPORT_BIN" fail --run-id "$RUN_ID" --stage "$STAGE" --source codebuild \
      --error-code "$ec" --failure-class "$fc" --shard "$SHARD" --repo "$REPO" \
      --artifact-path "$ARTIFACT_OUT" --summary "$sum"; return "$rc"; fi
  if [ "$ELAPSED" -gt "$WARN_SECS" ]; then
    echo "WARNING: CodeBuild ${ACTIVE_ID} took ${ELAPSED}s (> ${WARN_SECS}s" \
      "target); recommend --batch dynamic splitting" >&2; fi
  "$REPORT_BIN" pass --run-id "$RUN_ID"
}
main() {
  parse_args "$@"; init_env; init_routing; resolve_execution_mode
  if [ "$DRY_RUN" -eq 1 ]; then
    printf 'DRY-RUN mode=%s compute=%s project=%s region=%s batch=%s ' \
      "$MODE" "$COMPUTE" "${TARGET_PROJ:-none}" "$AWS_REGION" "$USE_BATCH"
    printf 'warn=%ss hard=%ss\n' "$WARN_SECS" "$HARD_SECS"; return 0; fi
  "$PRUNE_BIN" --dir "$ART_DIR" >/dev/null || true
  if [ "$MODE" = "dell-ci" ]; then run_dell_locked; return $?; fi
  [ -n "$TARGET_PROJ" ] || die "MEANDERS_CODEBUILD_PROJECT/--project required"
  [ -x "$AWS_BIN" ] || command -v "$AWS_BIN" >/dev/null 2>&1 \
    || die "aws CLI not found: $AWS_BIN"
  start_build; poll_build; download_and_prune; evaluate_codebuild
}
main "$@"
