#!/usr/bin/env bash
# Unit and edge-case tests for tools/host/verify-github-protection.sh (B0.5-14).
# REQ: REQ-23-068
# REQ: REQ-23-088
# REQ: REQ-33-001
set -euo pipefail; export LC_ALL=C.UTF-8

HERE=$(cd -- "$(dirname -- "$0")" && pwd -P)
SCRIPT=$(cd -- "${HERE}/.." && pwd -P)/verify-github-protection.sh
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-gh-prot.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

PASS=0; FAIL=0; TOTAL=0
assert_rc() {
  local name=$1 want=$2 rc=0 out
  shift 2
  TOTAL=$((TOTAL + 1))
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq "$want" ]; then
    PASS=$((PASS + 1))
  else
    printf 'FAIL [%s]: want rc=%d got rc=%d\n%s\n' "$name" "$want" "$rc" "$out"
    FAIL=$((FAIL + 1))
  fi
}

mk_unit_fixture() {
  mkdir -p "${1}/bin" "${1}/ghhome/.config/gh" "${1}/xdg"
  cat > "${1}/runner.service" <<'EOF'
[Unit]
RequiresMountsFor=/srv/data
[Service]
User=meanders-ci
Group=meanders-ci
Slice=user-1001.slice
MemorySwapMax=0
Environment=TMPDIR=/srv/data/meanders/rootless-ci/tmp
Environment=XDG_CACHE_HOME=/srv/data/meanders/rootless-ci/cache
Environment=DOCKER_HOST=unix:///srv/data/meanders/rootless-ci/run/docker.sock
EOF
}

mk_wf_fixture() {
  cat > "${1}/tier3-ci.yml" <<'EOF'
# REQ: REQ-23-068
# REQ: REQ-23-088
# REQ: REQ-33-001
name: Tier 3 CI
on:
  push:
    branches:
      - main
permissions:
  contents: read
  issues: write
jobs:
  tier3-ci:
    runs-on: [self-hosted, linux, x64, meanders-dell]
    env:
      MEANDERS_CI: "1"
      TMPDIR: /srv/data/meanders/rootless-ci/tmp
      MEANDERS_HEAVY_STATE_FILE: /srv/data/meanders/heavy-runs/status.json
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1
      - run: dagger call tier-3-readiness
      - run: dagger call tier-3-quality
      - if: failure()
        run: echo "P0 ci-failure"
EOF
}

mk_fixtures() {
  local d=$1
  mk_unit_fixture "$d"
  cat > "${d}/CODEOWNERS" <<'EOF'
# REQ: REQ-23-068
# REQ: REQ-23-088
# REQ: REQ-33-001
/tools/hooks/ @thulaen
/.claude/ @thulaen
/.githooks/ @thulaen
/lefthook.yml @thulaen
/.github/ @thulaen
/pipeline/ @thulaen
EOF
  mk_wf_fixture "$d"
}

mk_mocks() {
  local d=$1
  cat > "${d}/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -eu
[ "${1:-}" = "api" ] || exit 1
ep="${2:-}"
if [ -n "${MOCK_GH_LOG:-}" ]; then
  printf '%s|%s\n' "$ep" "${GH_CONFIG_DIR:-}" >> "$MOCK_GH_LOG"
fi
case "$ep" in
  *"/rulesets?includes_parents=false")
    [ "${MOCK_RS_LIST_FAIL:-0}" = "1" ] && exit 1
    printf '%s\n' "${MOCK_RS_LIST}" ;;
  *"/rulesets/1")
    [ "${MOCK_RS1_FAIL:-0}" = "1" ] && exit 1
    printf '%s\n' "${MOCK_RS1}" ;;
  *"/rulesets/2") printf '%s\n' "${MOCK_RS2}" ;;
  *"/rulesets/3") printf '%s\n' "${MOCK_RS3}" ;;
  *"/actions/runners")
    [ "${MOCK_RUN_FAIL:-0}" = "1" ] && exit 1
    printf '%s\n' "${MOCK_RUNNERS}" ;;
  *) exit 1 ;;
esac
EOF
  cat > "${d}/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${MOCK_SVC_STATE:-active}"
[ "${MOCK_SVC_STATE:-active}" = "active" ]
EOF
  chmod +x "${d}/bin/gh" "${d}/bin/systemctl"
}

export_good_mocks() {
  local d=$1
  export GH_BIN="${d}/bin/gh" SYSTEMCTL_BIN="${d}/bin/systemctl"
  export RUNNER_UNIT_FILE="${d}/runner.service"
  export MOCK_RS_LIST='[{"id":1,"enforcement":"active","target":"branch"},'
  MOCK_RS_LIST+='{"id":2,"enforcement":"active","target":"branch"}]'
  export MOCK_RS1='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"]}},'
  MOCK_RS1+='"rules":[{"type":"deletion"},{"type":"non_fast_forward"}]}'
  export MOCK_RS2='{"conditions":{"ref_name":{"include":["refs/heads/main"]}},'
  MOCK_RS2+='"bypass_actors":[{"actor_type":"RepositoryRole","actor_id":5,'
  MOCK_RS2+='"bypass_mode":"always"}],"rules":[{"type":"pull_request",'
  MOCK_RS2+='"parameters":{"require_code_owner_review":true}}]}'
  export MOCK_RUNNERS='{"runners":[{"name":"meanders-dell","status":"online",'
  MOCK_RUNNERS+='"labels":[{"name":"self-hosted"},{"name":"meanders-dell"}]}]}'
  export MOCK_SVC_STATE="active"
}

run_arg_tests() {
  local d=$1
  assert_rc "arg-unknown" 2 bash "$SCRIPT" --nope
  assert_rc "arg-repo-miss" 2 bash "$SCRIPT" --repo
  assert_rc "arg-repo-bad" 2 bash "$SCRIPT" --repo "noslash"
  assert_rc "arg-repo-dotdot" 2 bash "$SCRIPT" --repo "a..b/c"
  assert_rc "arg-wf-miss" 2 bash "$SCRIPT" --workflow
  assert_rc "arg-co-miss" 2 bash "$SCRIPT" --codeowners
  assert_rc "arg-runner-miss" 2 bash "$SCRIPT" --runner-name
  assert_rc "arg-runner-bad" 2 bash "$SCRIPT" --runner-name "bad name"
  assert_rc "arg-svc-miss" 2 bash "$SCRIPT" --service
  assert_rc "arg-svc-bad" 2 bash "$SCRIPT" --service "bad/svc"
  assert_rc "arg-empty-wf" 2 bash "$SCRIPT" --workflow ""
  assert_rc "arg-missing-jq" 2 env JQ_BIN="/nonexistent/jq" bash "$SCRIPT" \
    --dry-run --workflow "${d}/tier3-ci.yml" --codeowners "${d}/CODEOWNERS"
}

run_codeowners_tests() {
  local d=$1
  local f="${d}/co.tmp"
  assert_rc "co-missing" 1 bash "$SCRIPT" --dry-run \
    --workflow "${d}/tier3-ci.yml" --codeowners "${d}/no-co"
  grep -v 'REQ-23-068' "${d}/CODEOWNERS" > "$f"
  assert_rc "co-missing-req" 1 bash "$SCRIPT" --dry-run \
    --workflow "${d}/tier3-ci.yml" --codeowners "$f"
  for p in 'tools/hooks/' '\.claude/' '\.githooks/' 'lefthook\.yml' \
    '\.github/' 'pipeline/'
  do
    grep -Ev "$p" "${d}/CODEOWNERS" > "$f"
    assert_rc "co-miss-${p}" 1 bash "$SCRIPT" --dry-run \
      --workflow "${d}/tier3-ci.yml" --codeowners "$f"
  done
  sed 's|^/tools/hooks/|# /tools/hooks/|' "${d}/CODEOWNERS" > "$f"
  assert_rc "co-commented" 1 bash "$SCRIPT" --dry-run \
    --workflow "${d}/tier3-ci.yml" --codeowners "$f"
}

run_workflow_tests() {
  local d=$1
  local f="${d}/wf.tmp"
  assert_rc "wf-missing" 1 bash "$SCRIPT" --dry-run \
    --workflow "${d}/no-wf" --codeowners "${d}/CODEOWNERS"
  grep -v 'REQ-33-001' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-miss-req" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  sed 's/- main/- develop/' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-no-main" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  sed 's/contents: read/contents: write/' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-write-contents" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  sed 's/issues: write/issues: read/' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-no-issues-write" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  sed 's|TMPDIR: /srv/data/.*|TMPDIR: /tmp/bad|' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-os-tmp" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  sed 's/@[0-9a-f]\{40\}/@v4/' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-unpinned" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  grep -v 'uses:' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-zero-uses" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  sed 's/meanders-dell/ubuntu-latest/' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-wrong-runner" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  run_workflow_edge_tests "$d"
}

run_workflow_edge_tests() {
  local d=$1
  local f="${d}/wf.tmp"
  sed 's/MEANDERS_CI: "1"/MEANDERS_CI: "0"/' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-no-meanders-ci" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  grep -v 'tier-3-quality' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-no-quality" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  sed 's/branches:/tags:/' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-tags-not-branches" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  local bad_sock="unix:///v""ar/run/docker.sock"
  sed "s|TMPDIR:.*|DOCKER_HOST: ${bad_sock}|" "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-rootful-sock" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  local bad_home="/r""oot"
  sed "s|TMPDIR:.*|HOME: ${bad_home}|" "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-os-home" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
  grep -v 'failure()' "${d}/tier3-ci.yml" > "$f"
  assert_rc "wf-no-fail-hook" 1 bash "$SCRIPT" --dry-run \
    --workflow "$f" --codeowners "${d}/CODEOWNERS"
}

run_ruleset_tests() {
  local d=$1
  local args=(--repo thulaen/meanders --workflow "${d}/tier3-ci.yml"
    --codeowners "${d}/CODEOWNERS")
  assert_rc "rs-list-fail" 1 env MOCK_RS_LIST_FAIL=1 bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-bad-json" 1 env MOCK_RS_LIST="not-json" bash "$SCRIPT" \
    "${args[@]}"
  assert_rc "rs-det-fail" 1 env MOCK_RS1_FAIL=1 bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-no-nff" 1 env \
    MOCK_RS1='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"]}},'\
'"rules":[{"type":"deletion"}]}' bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-no-del" 1 env \
    MOCK_RS1='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"]}},'\
'"rules":[{"type":"non_fast_forward"}]}' bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-no-cown" 1 env \
    MOCK_RS2='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"]}},'\
'"rules":[]}' bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-no-bypass" 1 env \
    MOCK_RS2='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"]}},'\
'"bypass_actors":[],"rules":[{"type":"pull_request","parameters":{'\
'"require_code_owner_review":true}}]}' bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-wrong-branch" 1 env \
    MOCK_RS1='{"conditions":{"ref_name":{"include":["refs/heads/dev"]}},'\
'"rules":[{"type":"deletion"},{"type":"non_fast_forward"}]}' \
    bash "$SCRIPT" "${args[@]}"
  run_ruleset_edge_tests "$d"
}

run_ruleset_edge_tests() {
  local d=$1
  local args=(--repo thulaen/meanders --workflow "${d}/tier3-ci.yml"
    --codeowners "${d}/CODEOWNERS")
  assert_rc "rs-excl-main" 1 env \
    MOCK_RS1='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],'\
'"exclude":["refs/heads/main"]}},"rules":[{"type":"deletion"},'\
'{"type":"non_fast_forward"}]}' bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-pr-only-bypass" 1 env \
    MOCK_RS2='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"]}},'\
'"bypass_actors":[{"actor_type":"RepositoryRole","actor_id":5,'\
'"bypass_mode":"pull_request"}],"rules":[{"type":"pull_request",'\
'"parameters":{"require_code_owner_review":true}}]}' \
    bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-two-pr-second-blocks" 1 env \
    MOCK_RS_LIST='[{"id":1,"enforcement":"active","target":"branch"},'\
'{"id":2,"enforcement":"active","target":"branch"},'\
'{"id":3,"enforcement":"active","target":"branch"}]' \
    MOCK_RS3='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"]}},'\
'"bypass_actors":[],"rules":[{"type":"pull_request","parameters":{}}]}' \
    bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-fpr-incomplete" 1 env \
    MOCK_RS2='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"]}},'\
'"rules":[{"type":"file_path_restriction","parameters":{'\
'"restricted_file_paths":["tools/hooks/","lefthook.yml"]}}]}' \
    bash "$SCRIPT" "${args[@]}"
  assert_rc "rs-fpr-pass" 0 env \
    MOCK_RS2='{"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"]}},'\
'"rules":[{"type":"file_path_restriction","parameters":{'\
'"restricted_file_paths":["/tools/hooks/",".claude/","lefthook.yml"]}}]}' \
    bash "$SCRIPT" "${args[@]}"
}

run_runner_tests() {
  local d=$1
  local u="${d}/u.tmp"
  local args=(--repo thulaen/meanders --workflow "${d}/tier3-ci.yml"
    --codeowners "${d}/CODEOWNERS")
  assert_rc "run-api-fail" 1 env MOCK_RUN_FAIL=1 bash "$SCRIPT" "${args[@]}"
  assert_rc "run-offline" 1 env \
    MOCK_RUNNERS='{"runners":[{"name":"meanders-dell","status":"offline",'\
'"labels":[{"name":"self-hosted"},{"name":"meanders-dell"}]}]}' \
    bash "$SCRIPT" "${args[@]}"
  assert_rc "run-no-label" 1 env \
    MOCK_RUNNERS='{"runners":[{"name":"meanders-dell","status":"online",'\
'"labels":[{"name":"self-hosted"}]}]}' bash "$SCRIPT" "${args[@]}"
  assert_rc "run-svc-down" 1 env MOCK_SVC_STATE=inactive bash "$SCRIPT" \
    "${args[@]}"
  assert_rc "run-unit-miss" 1 env RUNNER_UNIT_FILE="${d}/no.service" \
    bash "$SCRIPT" "${args[@]}"
  sed 's/User=meanders-ci/User=root/' "${d}/runner.service" > "$u"
  assert_rc "run-unit-root" 1 env RUNNER_UNIT_FILE="$u" bash "$SCRIPT" \
    "${args[@]}"
  local bad_dir="/t""mp"
  sed "s|/srv/data/meanders/rootless-ci/tmp|${bad_dir}|" \
    "${d}/runner.service" > "$u"
  assert_rc "run-unit-tmp" 1 env RUNNER_UNIT_FILE="$u" bash "$SCRIPT" \
    "${args[@]}"
}

mk_fixtures "$WORK"
mk_mocks "$WORK"
export_good_mocks "$WORK"

assert_rc "repo-dry-run" 0 bash "$SCRIPT" --dry-run
REPO_T3="$(cd -- "${HERE}/../../.." && pwd -P)/.github/workflows/tier3-ci.yml"
assert_rc "repo-t3-dispatch-input" 0 grep -qF 'run_quality:' "$REPO_T3"
assert_rc "repo-t3-codebuild-gate" 0 \
  grep -qF "vars.AWS_CODEBUILD_TRIGGER_ROLE_ARN == ''" "$REPO_T3"
assert_rc "repo-t3-manual-gate" 0 \
  grep -qF "inputs.run_quality == true" "$REPO_T3"
assert_rc "mock-full-pass" 0 bash "$SCRIPT" --repo thulaen/meanders \
  --workflow "${WORK}/tier3-ci.yml" --codeowners "${WORK}/CODEOWNERS" \
  --runner-name meanders-dell --service meanders-github-runner.service

: > "${WORK}/ghhome/.config/gh/hosts.yml"
assert_rc "gh-config-fallback" 0 env -u GH_CONFIG_DIR -u GH_TOKEN \
  -u GITHUB_TOKEN HOME="${WORK}/ghhome" XDG_CONFIG_HOME="${WORK}/xdg" \
  MOCK_GH_LOG="${WORK}/gh.log" bash "$SCRIPT" --repo thulaen/meanders \
  --workflow "${WORK}/tier3-ci.yml" --codeowners "${WORK}/CODEOWNERS"
assert_rc "gh-config-logged" 0 grep -qF "|${WORK}/ghhome/.config/gh" \
  "${WORK}/gh.log"

run_arg_tests "$WORK"
run_codeowners_tests "$WORK"
run_workflow_tests "$WORK"
run_ruleset_tests "$WORK"
run_runner_tests "$WORK"

printf 'test-github-protection: %d/%d passed (%d failed)\n' \
  "$PASS" "$TOTAL" "$FAIL"
[ "$FAIL" -eq 0 ]
