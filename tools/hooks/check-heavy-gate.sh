#!/usr/bin/env bash
# Global heavy-run failure and fault blocker (ADR-0100, GATE_VERSION 0.9.0).
# Blocks all commits, pushes, and releases whenever a heavy run fails or leaves
# any open fault, unreviewed finding, or fault_id without an active override.
# REQ: REQ-23-094
set -eu
export LC_ALL=C.UTF-8

sf=${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}
req=${MEANDERS_HEAVY_REQUIRE_STATE:-0}
ts_re='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'

fail() { echo "heavy-gate: $1" >&2; exit 1; }

case "$req" in
  0|1) ;;
  *) fail "invalid MEANDERS_HEAVY_REQUIRE_STATE (must be 0 or 1): $req" ;;
esac

parent_of() {
  local x=$1
  while [ "${#x}" -gt 1 ] && [ "${x%/}" != "$x" ]; do x=${x%/}; done
  case "$x" in
    /*/*) printf '%s\n' "${x%/*}" ;;
    /*) printf '/\n' ;;
    */*) printf '%s\n' "${x%/*}" ;;
    *) printf '.\n' ;;
  esac
}

check_path_access() {
  local p=$1 par
  [ -n "$p" ] && [ "$p" != "-" ] || fail "invalid state file path: $p"
  par=$(parent_of "$p")
  while [ "$par" != "/" ] && [ "$par" != "." ]; do
    if [ -e "$par" ] || [ -L "$par" ]; then
      [ -d "$par" ] && [ -x "$par" ] \
        || fail "inaccessible or non-directory ancestor: $par"
      return 0
    fi
    par=$(parent_of "$par")
  done
  [ -d "$par" ] && [ -x "$par" ] \
    || fail "inaccessible or non-directory ancestor: $par"
}

parse_utc() {
  local ts=$1 ep rt
  [[ "$ts" =~ $ts_re ]] || return 1
  ep=$(date -u -d "$ts" +%s 2>/dev/null) || return 1
  rt=$(date -u -d "@$ep" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null) || return 1
  [ "$rt" = "$ts" ] || return 1
  printf '%s\n' "$ep"
}

if [ -n "${MEANDERS_NOW_UTC+x}" ] && [ -n "$MEANDERS_NOW_UTC" ]; then
  now_ep=$(parse_utc "$MEANDERS_NOW_UTC") \
    || fail "invalid MEANDERS_NOW_UTC: $MEANDERS_NOW_UTC"
elif [ -n "${MEANDERS_NOW_UTC+x}" ]; then
  fail "empty MEANDERS_NOW_UTC is not allowed"
else
  now_ep=$(date -u +%s) || fail "cannot read system UTC clock"
fi

check_path_access "$sf"

if [ ! -e "$sf" ] && [ ! -L "$sf" ]; then
  if [ "$req" = "1" ]; then
    fail "missing required heavy-run state file: $sf"
  fi
  exit 0
fi

[ -f "$sf" ] && [ -r "$sf" ] \
  || fail "state file is unreadable or not a regular file: $sf"

command -v jq >/dev/null 2>&1 \
  || fail "jq is required to validate heavy-run state file"

read -r -d '' jq_prog <<'JQ' || true
def ok_str:
  type == "string"
  and (explode | all((. >= 32 and . != 127) or . == 9))
  and ((gsub("^[ \t]+|[ \t]+$"; "") | length) > 0);
def ok_ts:
  type == "string"
  and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$");
def ok_int:
  type == "number" and isfinite and (. == floor) and (. >= 0);
def ok_ovr:
  . == null or (
    type == "object"
    and (keys | sort == ["expires_at", "owner", "reason"])
    and (.owner | ok_str)
    and (.reason | ok_str)
    and (.expires_at | ok_ts)
  );
if (type == "object")
  and has("owner_override")
  and (.schema_version | (type == "number" and isfinite and . == 1))
  and (.status == "PASS" or .status == "FAIL")
  and (.run_id | ok_str)
  and (.updated_at | ok_ts)
  and (.open_faults | ok_int)
  and (.unreviewed_findings | ok_int)
  and (.fault_ids | (type == "array" and all(.[]; ok_str)))
  and (if (.open_faults == 0 and .unreviewed_findings == 0)
       then (.fault_ids | length == 0) else true end)
  and (.owner_override | ok_ovr)
then
  if (.status == "PASS" and .open_faults == 0
      and .unreviewed_findings == 0 and (.fault_ids | length == 0)) then
    "PASS", .updated_at, .run_id,
    (if .owner_override != null then .owner_override.expires_at else "-" end),
    "-", "-"
  elif (.owner_override != null) then
    "OVERRIDE", .updated_at, .run_id,
    .owner_override.expires_at, .owner_override.owner, "-"
  else
    "BLOCK", .updated_at, .run_id, .status,
    (.open_faults | tostring), (.unreviewed_findings | tostring)
  end
else
  error("invalid schema")
end
JQ

out=$(jq -er "$jq_prog" -- "$sf" 2>/dev/null) \
  || fail "malformed or invalid heavy-run state file: $sf"
mapfile -t res <<< "$out"
[ "${#res[@]}" -eq 6 ] || fail "unexpected parser output for: $sf"

decision=${res[0]}
updated_at=${res[1]}
run_id=${res[2]}

parse_utc "$updated_at" >/dev/null \
  || fail "invalid updated_at timestamp in $sf: $updated_at"

case "$decision" in
  PASS)
    if [ "${res[3]}" != "-" ]; then
      parse_utc "${res[3]}" >/dev/null \
        || fail "invalid owner_override.expires_at in $sf: ${res[3]}"
    fi
    exit 0 ;;
  OVERRIDE)
    exp=${res[3]}
    owner=${res[4]}
    exp_ep=$(parse_utc "$exp") \
      || fail "invalid owner_override.expires_at in $sf: $exp"
    if [ "$exp_ep" -gt "$now_ep" ]; then
      exit 0
    fi
    fail "owner_override by $owner expired at $exp (run $run_id)" ;;
  BLOCK)
    st=${res[3]}
    of=${res[4]}
    uf=${res[5]}
    msg="blocked by run $run_id (status=$st, open_faults=$of,"
    msg="$msg unreviewed_findings=$uf). Fix locally and re-run green"
    msg="$msg or record an unexpired owner_override (ADR-0100)."
    fail "$msg" ;;
  *)
    fail "unknown heavy-gate decision: $decision" ;;
esac
