#!/usr/bin/env bash
# Weekend stage runner shell (B1-14): checkpointed S1..S6 stages with
# agent-priority yield/teardown/resume and overdue reporting.
# REQ: REQ-29-006
# REQ: REQ-23-078
# REQ: REQ-23-079
# REQ: REQ-23-080
# Setting names cited only (values owned by part 27 / part 34):
# resources.test_stage_ceiling_gb, weekend.window_end.
set -euo pipefail; export LC_ALL=C.UTF-8

STAGES="s1 s2 s3a s3b s4 s5 s6"
DEF_CKPT_DIR="/srv/data/meanders/weekend-checkpoints"
CKPT_NAME="checkpoint"
REPORT_NAME="reports.jsonl"
ISO_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'

log() { printf 'run-stage: %s\n' "$1"; }
warn() { printf 'run-stage: WARN %s\n' "$1" >&2; }
die() { printf 'run-stage: ERR %s\n' "$1" >&2; exit 2; }
fail() { printf 'run-stage: FAIL %s\n' "$1" >&2; exit 1; }

usage() {
  printf '%s\n' "Usage: run-stage.sh <stage> [options]" \
    "  stage: one of s1 s2 s3a s3b s4 s5 s6" \
    "  --on-demand            weekday on-demand heavy stage request" \
    "                         (weekdays allow only s2 s3a s3b)" \
    "  --checkpoint-dir DIR   dir under /srv/data (created if missing)" \
    "  --resume-from FILE     checkpoint file under /srv/data" \
    "  --ceiling-gb N         enforce resources.test_stage_ceiling_gb" \
    "  --window-end ISO       weekend.window_end (ISO-8601 UTC)" \
    "  --now ISO              fixed clock for tests (ISO-8601 UTC)" \
    "Exit codes: 0 ran (or skipped: already done), 75 yielded to" \
    "  agent work after checkpointing, 1 stage/ceiling failed or" \
    "  checkpoint dir locked, 2 bad usage. Reports append one" \
    "  JSON line per attempt with an overdue true/false flag."
}

is_safe_dir() {
  case "$1" in /srv/data/*) ;; *) return 1 ;; esac
  case "$1" in *..*) return 1 ;; esac
  return 0
}

valid_stage() {
  case " $STAGES " in *" $1 "*) return 0 ;; esac
  return 1
}

write_report() {
  local st=$1 start=$2 fin=$3 rf=$4 cause=$5 overdue=$6
  printf '{"stage":"%s","status":"%s",' "$STAGE" "$st" >> "$rf"
  printf '"started_at":"%s","finished_at":"%s",' \
    "$start" "$fin" >> "$rf"
  printf '"cause":"%s","overdue":%s}\n' \
    "$cause" "$overdue" >> "$rf"
}

mark_completed() {
  local cf=$1 done=0 line
  if [ -f "$cf" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line//[[:space:]]/}"
      [ "$line" = "$STAGE" ] && { done=1; break; }
    done < "$cf"
  fi
  [ "$done" -eq 1 ] || printf '%s\n' "$STAGE" >> "$cf"
}

STAGE=""; ONDEMAND=0; CKPT_DIR=""; RESUME_FROM=""
CEIL=""; WIN=""; NOW_ARG=""
while [ "$#" -gt 0 ]; do case "$1" in
  --on-demand) ONDEMAND=1 ;;
  --checkpoint-dir)
    [ "$#" -ge 2 ] || die "missing value for --checkpoint-dir"
    CKPT_DIR=$2; shift ;;
  --resume-from)
    [ "$#" -ge 2 ] || die "missing value for --resume-from"
    RESUME_FROM=$2; shift ;;
  --ceiling-gb)
    [ "$#" -ge 2 ] || die "missing value for --ceiling-gb"
    CEIL=$2; shift ;;
  --window-end)
    [ "$#" -ge 2 ] || die "missing value for --window-end"
    WIN=$2; shift ;;
  --now)
    [ "$#" -ge 2 ] || die "missing value for --now"
    NOW_ARG=$2; shift ;;
  -h|--help) usage; exit 0 ;;
  --) shift; break ;;
  -*) die "unknown option: $1" ;;
  *) [ -z "$STAGE" ] || die "only one stage per invocation"
    STAGE=$1 ;;
esac; shift; done
if [ "$#" -gt 0 ]; then
  [ -z "$STAGE" ] || die "only one stage per invocation"
  STAGE=$1; shift
  [ "$#" -eq 0 ] || die "only one stage per invocation"
fi
[ -n "$STAGE" ] || { usage >&2; exit 2; }
valid_stage "$STAGE" || die "bad stage: $STAGE (want: $STAGES)"

if [ -n "$NOW_ARG" ]; then
  [[ "$NOW_ARG" =~ $ISO_RE ]] || die "bad --now (want ISO-8601 UTC)"
  NOW="$NOW_ARG"; FIXED=1
else
  NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ); FIXED=0
fi
STARTED="$NOW"

if [ -n "${TMPDIR:-}" ]; then
  case "${TMPDIR%/}" in
    /srv/data|/srv/data/*) ;;
    *) die "TMPDIR outside /srv/data rejected: ${TMPDIR}" ;;
  esac
  case "$TMPDIR" in
    *..*) die "TMPDIR with .. rejected: ${TMPDIR}" ;;
  esac
fi

[ -z "$CKPT_DIR" ] && CKPT_DIR="$DEF_CKPT_DIR"
is_safe_dir "$CKPT_DIR" \
  || die "checkpoint dir must be under /srv/data: $CKPT_DIR"
mkdir -p "$CKPT_DIR"
exec 9>"${CKPT_DIR}/.lock"
flock -n 9 \
  || fail "checkpoint dir locked by another run: $CKPT_DIR"

CKPT_FILE="${CKPT_DIR}/${CKPT_NAME}"
if [ -n "$RESUME_FROM" ]; then
  case "$RESUME_FROM" in /*) ;; *) die "resume path not absolute" ;; esac
  is_safe_dir "$RESUME_FROM" \
    || die "resume file must be under /srv/data: $RESUME_FROM"
  mkdir -p "$(dirname "$RESUME_FROM")"
  CKPT_FILE="$RESUME_FROM"
fi
REPORT_FILE="${CKPT_DIR}/${REPORT_NAME}"
: >> "$REPORT_FILE"

if [ -f "$CKPT_FILE" ]; then
  CORRUPT=0
  while IFS= read -r ln || [ -n "$ln" ]; do
    ln="${ln//[[:space:]]/}"
    [ -n "$ln" ] || continue
    if ! valid_stage "$ln"; then
      CORRUPT=$((CORRUPT + 1))
      continue
    fi
    if [ "$ln" = "$STAGE" ]; then
      log "stage ${STAGE} already completed, skipping (resume)"
      exit 0
    fi
  done < "$CKPT_FILE"
  if [ "$CORRUPT" -gt 0 ]; then
    warn "checkpoint has ${CORRUPT} unreadable line(s);"
    warn "restarting stage ${STAGE} from its beginning"
  fi
fi

WIN="${WIN:-${MEANDERS_WEEKEND_WINDOW_END:-}}"
OVERDUE="false"
if [ -z "$WIN" ]; then
  warn "no window end given; skipping overdue check"
else
  [[ "$WIN" =~ $ISO_RE ]] || die "bad --window-end (want ISO-8601 UTC)"
  if [[ "$NOW" > "$WIN" ]]; then
    warn "OVERDUE: now ${NOW} is past weekend.window_end ${WIN}"
    OVERDUE="true"
  fi
fi

if [ "$ONDEMAND" -eq 1 ]; then
  DOW=$(date -u -d "$NOW" +%u 2>/dev/null) \
    || die "cannot determine weekday for on-demand gate"
  if [ "$DOW" -le 5 ]; then
    case "$STAGE" in
      s2|s3a|s3b)
        log "on-demand weekday heavy stage: ${STAGE}" ;;
      *)
        fail "on-demand weekday runs allow only s2 s3a s3b (got ${STAGE})" ;;
    esac
  else
    log "on-demand request for ${STAGE} runs in weekend state"
  fi
fi

CAUSE="run"
YIELD=0
YF="${MEANDERS_YIELD_FILE:-}"; TF="${MEANDERS_TEARDOWN_FILE:-}"
if [ -n "$YF" ]; then
  is_safe_dir "$YF" \
    || die "yield flag must be under /srv/data: $YF"
fi
if [ -n "$TF" ]; then
  is_safe_dir "$TF" \
    || die "teardown flag must be under /srv/data: $TF"
fi
if [ -n "$TF" ] && [ -e "$TF" ]; then
  YIELD=1; CAUSE="teardown"
elif [ -n "$YF" ] && [ -e "$YF" ]; then
  YIELD=1; CAUSE="yield"
fi

if [ -n "$CEIL" ]; then
  [[ "$CEIL" =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "bad --ceiling-gb: $CEIL"
  MEMF="${MEANDERS_CGROUP_MEM_FILE:-/sys/fs/cgroup/memory.current}"
  if [ -r "$MEMF" ]; then
    CUR=$(cat "$MEMF" 2>/dev/null || printf '')
    if [[ "$CUR" =~ ^[0-9]+$ ]]; then
      if awk -v c="$CUR" -v g="$CEIL" \
        'BEGIN{exit !(c > g * 1073741824)}'; then
        F=""; [ "$FIXED" -eq 1 ] && F="$NOW" \
          || F=$(date -u +%Y-%m-%dT%H:%M:%SZ)
        write_report "failed" "$STARTED" "$F" "$REPORT_FILE" \
          "ceiling" "$OVERDUE"
        fail "cgroup usage ${CUR}B exceeds ceiling ${CEIL}GB"
      fi
    else
      warn "unparsable cgroup reading; proceeding"
    fi
  else
    warn "cgroup memory file unreadable (${MEMF}); proceeding"
  fi
fi

if [ "${MEANDERS_FAIL_STAGE:-}" = "$STAGE" ]; then
  if [ "$FIXED" -eq 1 ]; then F="$NOW"
  else F=$(date -u +%Y-%m-%dT%H:%M:%SZ); fi
  write_report "failed" "$STARTED" "$F" "$REPORT_FILE" \
    "forced" "$OVERDUE"
  fail "stage ${STAGE} failed (MEANDERS_FAIL_STAGE)"
fi

log "running stage ${STAGE}"
mark_completed "$CKPT_FILE"
if [ "$FIXED" -eq 1 ]; then FINISHED="$NOW"
else FINISHED=$(date -u +%Y-%m-%dT%H:%M:%SZ); fi
if [ "$YIELD" -eq 1 ]; then
  write_report "yielded" "$STARTED" "$FINISHED" "$REPORT_FILE" \
    "$CAUSE" "$OVERDUE"
  log "stage ${STAGE} checkpointed; yielding to agent work"
  exit 75
fi
write_report "ok" "$STARTED" "$FINISHED" "$REPORT_FILE" \
  "run" "$OVERDUE"
log "stage ${STAGE} completed"
exit 0
