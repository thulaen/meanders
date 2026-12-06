#!/usr/bin/env bash
# Verify GitHub Actions Tier 3 CI, CODEOWNERS, rulesets, and runner (B0.5-14).
# REQ: REQ-23-068
# REQ: REQ-23-088
# REQ: REQ-33-001
set -euo pipefail; export LC_ALL=C.UTF-8

HERE=$(cd -- "$(dirname -- "$0")" && pwd -P)
REPO_ROOT=$(cd -- "${HERE}/../.." && pwd -P)
REPO="${MEANDERS_GH_REPO:-thulaen/meanders}"
WORKFLOW="${REPO_ROOT}/.github/workflows/tier3-ci.yml"
CODEOWNERS="${REPO_ROOT}/.github/CODEOWNERS"
RUNNER_NAME="${MEANDERS_RUNNER_NAME:-meanders-dell}"
SERVICE="${MEANDERS_RUNNER_SERVICE:-meanders-github-runner.service}"
UNIT_FILE="${RUNNER_UNIT_FILE:-}" GH_BIN="${GH_BIN:-gh}"
SYSTEMCTL_BIN="${SYSTEMCTL_BIN:-systemctl}" JQ_BIN="${JQ_BIN:-jq}"
DRY_RUN=0; FAIL=0
ok() { printf 'verify-github-protection: OK   %s\n' "$1"; }
fail() {
  printf 'verify-github-protection: FAIL %s\n' "$1" >&2; FAIL=$((FAIL + 1))
}
die() { printf 'verify-github-protection: ERR  %s\n' "$1" >&2; exit 2; }

parse_args() {
  local re_repo='^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$' re_id='^[A-Za-z0-9._@-]+$'
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      --repo) [ "$#" -ge 2 ] || die "--repo requires owner/repo"; REPO=$2
        shift 2 ;;
      --workflow) [ "$#" -ge 2 ] || die "--workflow requires a path"
        WORKFLOW=$2; shift 2 ;;
      --codeowners) [ "$#" -ge 2 ] || die "--codeowners requires a path"
        CODEOWNERS=$2; shift 2 ;;
      --runner-name) [ "$#" -ge 2 ] || die "--runner-name requires a name"
        RUNNER_NAME=$2; shift 2 ;;
      --service) [ "$#" -ge 2 ] || die "--service requires a unit name"
        SERVICE=$2; shift 2 ;;
      *) die "unknown option: $1" ;;
    esac
  done
  [[ $REPO =~ $re_repo ]] || die "invalid repo: ${REPO}"
  case "$REPO" in *..*) die "repo contains .." ;; esac
  [[ $RUNNER_NAME =~ $re_id ]] || die "invalid runner name"
  [[ $SERVICE =~ $re_id ]] || die "invalid service name"
  [ -n "$WORKFLOW" ] && [ -n "$CODEOWNERS" ] || die "empty file path"
  [ -n "$UNIT_FILE" ] || UNIT_FILE="/etc/systemd/system/${SERVICE}"
  command -v "$JQ_BIN" >/dev/null 2>&1 || die "missing jq: ${JQ_BIN}"
}

gh_api() {
  local cfg="${GH_CONFIG_DIR:-}" xdg="${XDG_CONFIG_HOME:-${HOME}/.config}"
  if [ -z "$cfg" ] && [ -z "${GH_TOKEN:-}" ] && [ -z "${GITHUB_TOKEN:-}" ]; then
    if [ ! -r "${xdg}/gh/hosts.yml" ] && [ -r "${HOME}/.config/gh/hosts.yml" ];
    then cfg="${HOME}/.config/gh"; fi
  fi
  if [ -n "$cfg" ]; then GH_CONFIG_DIR="$cfg" "$GH_BIN" api "$@" < /dev/null
  else "$GH_BIN" api "$@" < /dev/null; fi
}

chk_codeowners() {
  local p pat req
  if [ ! -r "$CODEOWNERS" ]; then
    fail "missing or unreadable CODEOWNERS (${CODEOWNERS})"; return 0; fi
  for req in REQ-23-068 REQ-23-088 REQ-33-001; do
    grep -Eq "^#[[:space:]]*REQ:[[:space:]]*${req}([^0-9A-Za-z-]|\$)" \
      "$CODEOWNERS" || fail "CODEOWNERS missing annotation ${req}"
  done
  for p in "tools/hooks/" ".claude/" ".githooks/" "lefthook.yml" ".github/" \
    "pipeline/"; do
    pat="${p//./[.]}"
    if awk -v pat="^/?${pat}[[:space:]]+@[A-Za-z0-9_-]+" '
      /^[[:space:]]*(#|$)/{next} $0 ~ pat {ok=1} END{exit(ok?0:1)}' \
      "$CODEOWNERS"; then ok "CODEOWNERS protects ${p}"
    else fail "CODEOWNERS missing owner rule for ${p}"; fi
  done
}

chk_workflow_pins() {
  local total=0 bad=0 line ref
  local re='^[[:space:]]*-?[[:space:]]*uses:[[:space:]]*([^[:space:]#]+)'
  while IFS= read -r line; do
    [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
    if [[ $line =~ $re ]]; then
      total=$((total + 1)); ref=${BASH_REMATCH[1]}
      if [[ ! $ref =~ @[0-9a-f]{40}$ ]]; then
        fail "unpinned action ref: ${ref}"; bad=$((bad + 1))
      fi
    fi
  done < "$WORKFLOW"
  if [ "$total" -eq 0 ]; then fail "workflow has zero uses: actions"
  elif [ "$bad" -eq 0 ]; then ok "all ${total} action refs SHA-pinned"; fi
}

chk_workflow_meta() {
  local req os_re
  for req in REQ-23-068 REQ-23-088 REQ-33-001; do
    grep -Eq "^#[[:space:]]*REQ:[[:space:]]*${req}([^0-9A-Za-z-]|\$)" \
      "$WORKFLOW" || fail "workflow missing annotation ${req}"
  done
  if awk '/^on:/{s=1;next} s&&/^[^[:space:]]/{s=0;p=0;b=0}
    s&&/^[[:space:]]+push:/{p=1;b=0;next}
    p&&/^[[:space:]]+branches:/{b=1;next}
    p&&/^[[:space:]]+[a-z][a-z-]*:/{b=0}
    b&&/-[[:space:]]*main([[:space:]]|$)/{ok=1} END{exit(ok?0:1)}' "$WORKFLOW"
  then ok "workflow push trigger on main"
  else fail "workflow missing push trigger for main"; fi
  if grep -Eq '^[[:space:]]*contents:[[:space:]]*read([[:space:]]|$)' \
    "$WORKFLOW" && grep -Eq \
    '^[[:space:]]*issues:[[:space:]]*write([[:space:]]|$)' "$WORKFLOW" \
    && ! grep -Eq 'write-all|contents:[[:space:]]*write' "$WORKFLOW"; then
    ok "workflow least-privilege permissions"
  else fail "workflow permissions not least-privilege"; fi
  os_re='(HOME|CACHE|TMPDIR|XDG_[A-Z_]+|DOCKER_HOST)[A-Z_]*:[[:space:]]*'
  os_re="${os_re}[\"']?(unix://)?(/tmp|/var|/home|/root|~)"
  if grep -Eq "$os_re" "$WORKFLOW"; then
    fail "workflow assigns OS-drive cache/tmp/socket path"
  else ok "workflow caches and socket under /srv/data"; fi
}
chk_workflow() {
  if [ ! -r "$WORKFLOW" ]; then
    fail "missing or unreadable workflow (${WORKFLOW})"; return 0; fi
  chk_workflow_meta; chk_workflow_pins
  if grep -Eq "runs-on:.*${RUNNER_NAME}" "$WORKFLOW"; then
    ok "workflow targets runner ${RUNNER_NAME}"
  else fail "workflow missing runner label ${RUNNER_NAME}"; fi
  if grep -Eq 'MEANDERS_CI:[[:space:]]*["'\'']?1["'\'']?' "$WORKFLOW" \
    && grep -qF 'tier-3-readiness' "$WORKFLOW" \
    && grep -qF 'tier-3-quality' "$WORKFLOW" \
    && grep -qF 'heavy-runs/status.json' "$WORKFLOW"; then
    ok "workflow runs Dagger readiness+quality with MEANDERS_CI=1"
  else fail "workflow missing MEANDERS_CI/Dagger/heavy-state wiring"; fi
  if grep -Eq '^[[:space:]]*-?[[:space:]]*if:[[:space:]]*failure\(\)' \
    "$WORKFLOW" && grep -qF 'ci-failure' "$WORKFLOW" \
    && grep -qF 'P0' "$WORKFLOW"; then
    ok "workflow opens P0 ci-failure issue on failure"
  else fail "workflow missing P0 failure issue reporting"; fi
}
report_ruleset_verdict() {
  local nff=$1 del=$2 cown=$3 fpr=$4 pr_seen=$5 pr_blocked=$6
  if [ "$nff" -eq 1 ]; then ok "ruleset blocks force-push (non_fast_forward)"
  else fail "no active ruleset blocks non_fast_forward on main"; fi
  if [ "$del" -eq 1 ]; then ok "ruleset blocks deletion on main"
  else fail "no active ruleset blocks deletion on main"; fi
  if [ "$cown" -eq 1 ] || [ "$fpr" -eq 1 ]; then
    ok "ruleset enforces CODEOWNERS/path protection on main"
  else fail "no active CODEOWNERS/path protection ruleset on main"; fi
  if [ "$pr_seen" -eq 1 ] && [ "$pr_blocked" -eq 1 ]; then
    fail "pull_request ruleset lacks always admin bypass for main pushes"
  elif [ "$pr_seen" -eq 1 ]; then ok "Repository Admin bypass enabled (Rule 2)"
  fi
}

chk_rulesets() {
  if [ "$DRY_RUN" -eq 1 ]; then
    ok "GitHub rulesets (dry-run: skipped live API)"; return 0; fi
  local list ids id det nff=0 del=0 cown=0 fpr=0 pr_s=0 pr_b=0
  local main_f='((.conditions.ref_name.include//[])|any(.=="~DEFAULT_BRANCH"
    or .=="refs/heads/main")) and (((.conditions.ref_name.exclude//[])
    |any(.=="~DEFAULT_BRANCH" or .=="refs/heads/main"))|not)'
  # shellcheck disable=SC2016
  local fpr_f='.rules|any(.type=="file_path_restriction" and (
    ((.parameters.restricted_file_paths//[])|map(gsub("^/+|/+$";""))) as $p
    |($p|index("tools/hooks")!=null) and ($p|index(".claude")!=null)
      and ($p|index("lefthook.yml")!=null)))'
  list=$(gh_api "repos/${REPO}/rulesets?includes_parents=false" 2>/dev/null) \
    || { fail "failed to query rulesets for ${REPO}"; return 0; }
  ids=$(printf '%s' "$list" | "$JQ_BIN" -r \
    '.[]|select(.enforcement=="active" and .target=="branch")|.id' \
    2>/dev/null) || { fail "invalid rulesets JSON"; return 0; }
  for id in $ids; do
    det=$(gh_api "repos/${REPO}/rulesets/${id}" 2>/dev/null) \
      || { fail "failed to read ruleset ${id}"; continue; }
    printf '%s' "$det" | "$JQ_BIN" -e "$main_f" >/dev/null || continue
    printf '%s' "$det" | "$JQ_BIN" -e '.rules|any(.type=="non_fast_forward")' \
      >/dev/null && nff=1
    printf '%s' "$det" | "$JQ_BIN" -e '.rules|any(.type=="deletion")' \
      >/dev/null && del=1
    if printf '%s' "$det" | "$JQ_BIN" -e '.rules|any(.type=="pull_request")' \
      >/dev/null; then
      pr_s=1
      printf '%s' "$det" | "$JQ_BIN" -e '.rules|any(.type=="pull_request" and
        .parameters.require_code_owner_review==true)' >/dev/null && cown=1
      printf '%s' "$det" | "$JQ_BIN" -e '(.bypass_actors//[])|any(
        .actor_type=="RepositoryRole" and .actor_id==5 and
        (.bypass_mode=="always" or .bypass_mode==null))' >/dev/null || pr_b=1
    fi
    printf '%s' "$det" | "$JQ_BIN" -e "$fpr_f" >/dev/null && fpr=1
  done
  report_ruleset_verdict "$nff" "$del" "$cown" "$fpr" "$pr_s" "$pr_b"
}

chk_runner_unit() {
  if [ ! -r "$UNIT_FILE" ]; then
    fail "runner unit file unreadable (${UNIT_FILE})"; return 0; fi
  local k sock="unix:///srv/data/meanders/rootless-ci/run/docker.sock"
  for k in "User=meanders-ci" "Group=meanders-ci" "Slice=user-1001.slice" \
    "RequiresMountsFor=/srv/data" "MemorySwapMax=0" \
    "Environment=DOCKER_HOST=${sock}"; do
    grep -qxF "$k" "$UNIT_FILE" || fail "runner unit missing: ${k}"
  done
  if grep -Eq '^Environment=TMPDIR=/srv/data/' "$UNIT_FILE" \
    && grep -Eq '^Environment=XDG_CACHE_HOME=/srv/data/' "$UNIT_FILE"; then
    ok "runner systemd unit hardened on /srv/data"
  else fail "runner unit TMPDIR/XDG_CACHE_HOME not under /srv/data"; fi
}

chk_runner() {
  if [ "$DRY_RUN" -eq 1 ]; then
    ok "self-hosted runner ${RUNNER_NAME} (dry-run: skipped live check)"
    return 0; fi
  local js st jq_run
  js=$(gh_api "repos/${REPO}/actions/runners" 2>/dev/null) \
    || { fail "failed to query actions runners for ${REPO}"; return 0; }
  # shellcheck disable=SC2016
  jq_run='(.runners // []) | any(.name == $n and .status == "online"'
  # shellcheck disable=SC2016
  jq_run+=' and ((.labels // []) | map(.name) | index("self-hosted") != null)'
  # shellcheck disable=SC2016
  jq_run+=' and ((.labels // []) | map(.name) | index($n) != null))'
  if printf '%s' "$js" | "$JQ_BIN" -e --arg n "$RUNNER_NAME" "$jq_run" \
    >/dev/null; then ok "self-hosted runner ${RUNNER_NAME} online"
  else fail "runner ${RUNNER_NAME} not registered, missing label, or offline"
  fi
  st=$("$SYSTEMCTL_BIN" is-active "$SERVICE" 2>/dev/null || true)
  if [ "$st" = "active" ]; then ok "systemd ${SERVICE} active"
  else fail "systemd ${SERVICE} not active (${st:-unknown})"; fi
  chk_runner_unit
}

parse_args "$@"; chk_codeowners; chk_workflow; chk_rulesets; chk_runner
[ "$FAIL" -eq 0 ]
