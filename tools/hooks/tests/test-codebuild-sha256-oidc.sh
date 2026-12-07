#!/usr/bin/env bash
# Behavioral, AST, and negative-mutant tests for AWS CodeBuild Git SHA-256
# NO_SOURCE bootstrap and GitHub Actions OIDC trust (ADR-0107).
# REQ: REQ-04-079
# REQ: REQ-04-080
# REQ: REQ-04-081
# REQ: REQ-23-099
# REQ: REQ-29-025
set -u
export LC_ALL=C.UTF-8
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/cb-sha256-test.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2

CFN="$root/tools/ci/aws-codebuild-stack.yml"
BS="$root/tools/ci/buildspec.yml"; BSD="$root/tools/ci/buildspec-docs.yml"
WF="$root/.github/workflows/codebuild-ci.yml"; pass=0; fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); printf 'FAIL: %s\n' "$1"; }

find_js_yaml() {
  local p t1="tier1/markdownlint/node_modules/js-yaml"
  for p in \
    "${MEANDERS_TOOLS_ROOT:-/srv/data/meanders/tools}/${t1}" \
    "/srv/data/meanders/tools/${t1}" \
    "/opt/meanders/npm/node_modules/js-yaml"; do
    if [ -d "$p" ]; then printf '%s' "$p"; return 0; fi
  done
  return 1
}

extract_phase() {
  local file=$1 phase=$2 out=$3
  awk -v p="$phase" '
    $0 == "  " p ":" { in_p=1; next }
    in_p && /^  [a-z_]+:/ { in_p=0 }
    in_p && /^      - \|/ { in_b=1; next }
    in_b && /^        / { print substr($0, 9); next }
    in_b && /^$/ { print ""; next }
    in_b { in_b=0 }
  ' "$file" > "$out"
}

parse_cfn_json() {
  local f=$1 jsy=""
  jsy=$(find_js_yaml) || { echo "js-yaml not found" >&2; return 1; }
  node - "$f" "$jsy" <<'EOF'
const fs = require('node:fs'), [, , file, jsy] = process.argv;
const y = require(jsy), tags = 'Ref Sub GetAtt Join Equals If Not'.split(' ');
const ex = tags.flatMap((t) => [
  y.defineScalarTag('!' + t, { resolve: (v) => ({ ['Fn::' + t]: v }) }),
  y.defineSequenceTag('!' + t, { create: () => [],
    addItem: (c, v) => { c.push(v); }, finalize: (c) => ({ ['Fn::'+t]: c }) }),
]);
process.stdout.write(JSON.stringify(y.load(fs.readFileSync(file, 'utf8'),
  { schema: new y.Schema([...y.CORE_SCHEMA.tags, ...ex]) })));
EOF
}

check_cfn_oidc_sub() {
  node - "$1" <<'EOF'
const fs = require('node:fs');
const doc = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const p = doc.Parameters || {}, r = doc.Resources || {};
const sp = p.GitHubOidcSubPrefix;
if (!sp || sp.Default !== '' || !doc.Conditions?.HasCustomOidcSubPrefix)
  process.exit(1);
const re = new RegExp(sp.AllowedPattern);
if (!re.test('') || !re.test('repo:org/app') || !re.test('repo:org@123/app@456')
    || re.test('*') || re.test('repo:org/*') || re.test('repo:org@bad/app@1')
    || re.test('repo:org/app:ref:refs/heads/main')) process.exit(1);
const st = r.CodeBuildTriggerRole?.Properties?.AssumeRolePolicyDocument
  ?.Statement || [];
const oidc = st.find((s) => s.Action === 'sts:AssumeRoleWithWebIdentity');
const raw = oidc?.Condition?.StringLike?.[
  'token.actions.githubusercontent.com:sub'] || [];
if (raw.length !== 2) process.exit(1);
const cust = [], defl = [];
for (const x of raw) {
  const f = x['Fn::If'];
  if (!f || f[0] !== 'HasCustomOidcSubPrefix') process.exit(1);
  cust.push(f[1]?.['Fn::Sub']); defl.push(f[2]?.['Fn::Sub']);
}
if (!cust.includes('${GitHubOidcSubPrefix}:ref:refs/heads/main') ||
    !cust.includes('${GitHubOidcSubPrefix}:ref:refs/tags/v*') ||
    !defl.includes('repo:${GitHubRepoSlug}:ref:refs/heads/main') ||
    !defl.includes('repo:${GitHubRepoSlug}:ref:refs/tags/v*')) process.exit(1);
EOF
}

check_cfn_oidc_ast() {
  local jf="$work/cfn.json"
  parse_cfn_json "$1" > "$jf" || return 1
  [ -s "$jf" ] || return 1
  node - "$jf" <<'EOF' || return 1
const fs = require('node:fs');
const doc = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const r = doc.Resources || {}, p = doc.Parameters || {};
if (!p.GitHubRepoSlug || !p.GitHubOidcProviderArn ||
    !doc.Conditions?.CreateGitHubOidcProvider) process.exit(1);
const arnRe = new RegExp(p.GitHubOidcProviderArn.AllowedPattern);
const acct = '1'.repeat(12), base = `arn:aws:iam::${acct}:oidc-provider/`;
if (!arnRe.test('') || arnRe.test(`${base}x`) ||
    !arnRe.test(`${base}token.actions.githubusercontent.com`)) process.exit(1);
const op = r.GitHubOidcProvider?.Properties;
if (!op || op.Url !== 'https://token.actions.githubusercontent.com' ||
    !op.ClientIdList?.includes('sts.amazonaws.com') ||
    (op.ThumbprintList || []).length < 2) process.exit(1);
const st = r.CodeBuildTriggerRole?.Properties?.AssumeRolePolicyDocument
  ?.Statement || [];
const rootSt = st.find((s) => s.Action === 'sts:AssumeRole');
const oidc = st.find((s) => s.Action === 'sts:AssumeRoleWithWebIdentity');
if (!rootSt || !oidc ||
    oidc.Principal?.Federated?.['Fn::If']?.[0] !== 'CreateGitHubOidcProvider'
    || oidc.Condition?.StringEquals?.['token.actions.githubusercontent.com:aud']
      !== 'sts.amazonaws.com') process.exit(1);
EOF
  check_cfn_oidc_sub "$jf"
}

check_cfn_nosource_ast() {
  local jf="$work/cfn.json"
  parse_cfn_json "$1" > "$jf" || return 1
  [ -s "$jf" ] || return 1
  node - "$jf" <<'EOF' || return 1
const fs = require('node:fs');
const doc = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const r = doc.Resources || {};
const m = r.MainProject?.Properties || {};
if ('BatchReportMode' in (m.BuildBatchConfig || {})) process.exit(1);
const bRoles = r.BudgetDenyAction?.Properties?.Definition?.IamActionDefinition
  ?.Roles || [];
if (!bRoles.some((x) => x?.['Fn::Ref'] === 'CodeBuildTriggerRole'))
  process.exit(1);
for (const k of ['MainProject', 'DocsProject']) {
  const pr = r[k]?.Properties || {};
  if (pr.Source?.Type !== 'NO_SOURCE' || 'Triggers' in pr) process.exit(1);
  for (const b of ['Location', 'ReportBuildStatus', 'GitCloneDepth', 'Auth'])
    if (b in (pr.Source || {})) process.exit(1);
  if (typeof pr.Source?.BuildSpec !== 'string' ||
      !/exit 1/.test(pr.Source.BuildSpec)) process.exit(1);
  if (!(pr.Environment?.EnvironmentVariables || [])
      .some((e) => e?.Name === 'MEANDERS_REPO_URL')) process.exit(1);
}
EOF
}

wf_commit() {
  git -C "$1" add . && git -C "$1" commit -qm "$2" && git -C "$1" rev-parse HEAD
}

init_sha256_origin() {
  local ori="$work/origin"
  mkdir -p "$ori/docs" "$ori/tools/hooks/tests"
  git -C "$ori" init --object-format=sha256 -q
  git -C "$ori" config user.email t@x.invalid; git -C "$ori" config user.name t
  printf '# init\n' > "$ori/README.md"; C1=$(wf_commit "$ori" c1)
  printf 'updated\n' > "$ori/docs/note.md"; C2=$(wf_commit "$ori" c2)
  ORI_URL="file://${ori}"
}

assert_pre_fails() {
  local name=$1 shf=$2 url=$3 sha=$4 psha=$5
  local allow=${ALLOW:-1} cbid=${CBID:-}
  local d; d=$(mktemp -d "$work/fail.XXXXXX")
  if CODEBUILD_SRC_DIR="$d" CODEBUILD_BUILD_ID="$cbid" \
    MEANDERS_ALLOW_LOCAL_REPO="$allow" MEANDERS_REPO_URL="$url" \
    MEANDERS_COMMIT_SHA="$sha" MEANDERS_PREV_SHA="$psha" \
    bash "$shf" >/dev/null 2>&1; then
    bad "$name (unexpectedly passed)"
  else ok; fi
}

test_fail_closed_inputs() {
  local tag=$1 shf=$2
  local sha1="0123456789abcdef0123456789abcdef01234567"
  assert_pre_fails "$tag missing sha" "$shf" "$ORI_URL" "" ""
  assert_pre_fails "$tag sha1 rejected" "$shf" "$ORI_URL" "$sha1" ""
  assert_pre_fails "$tag bad sha chars" "$shf" "$ORI_URL" "main;id" ""
  assert_pre_fails "$tag bad prev sha" "$shf" "$ORI_URL" "$C2" "bad-prev"
  assert_pre_fails "$tag sha1 prev" "$shf" "$ORI_URL" "$C2" "$sha1"
  assert_pre_fails "$tag missing url" "$shf" "" "$C2" ""
  assert_pre_fails "$tag non-gh url" "$shf" "https://evil.invalid/a/b" "$C2" ""
  ALLOW=0 assert_pre_fails "$tag file no allow" "$shf" "$ORI_URL" "$C2" ""
  CBID="cb:1" assert_pre_fails "$tag file in cloud" "$shf" "$ORI_URL" "$C2" ""
  assert_pre_fails "$tag dotdot url" "$shf" "${ORI_URL}/../x" "$C2" ""
}

test_bootstrap_success() {
  local bs_pre="$work/bs-pre.sh" bsd_pre="$work/bsd-pre.sh"
  local z40="0000000000000000000000000000000000000000"
  local z64="0000000000000000000000000000000000000000000000000000000000000000"
  extract_phase "$BS" pre_build "$bs_pre"
  extract_phase "$BSD" pre_build "$bsd_pre"
  test_fail_closed_inputs bs "$bs_pre"
  test_fail_closed_inputs bsd "$bsd_pre"
  local ws1="$work/ws-main" ws2="$work/ws-docs" ws3="$work/ws-z40"
  mkdir -p "$ws1/.meanders-cache" "$ws2" "$ws3"
  printf 'warm-cache\n' > "$ws1/.meanders-cache/kept.txt"
  if env -u CODEBUILD_BUILD_ID CODEBUILD_SRC_DIR="$ws1" \
    MEANDERS_ALLOW_LOCAL_REPO=1 MEANDERS_REPO_URL="$ORI_URL" \
    MEANDERS_COMMIT_SHA="$C2" MEANDERS_PREV_SHA="$C1" \
    MEANDERS_HEAD_REF="refs/tags/v1.0.0" bash "$bs_pre" >/dev/null 2>&1 \
    && [ "$(git -C "$ws1" rev-parse HEAD)" = "$C2" ] \
    && [ "$(cat "$ws1/.meanders-cache/kept.txt")" = "warm-cache" ] \
    && [ "$(cat "$ws1/.meanders-reports/full-sweep")" = "1" ]; then ok
  else bad "bs pre_build SHA-256 bootstrap + warm cache + tag sweep"; fi
  if env -u CODEBUILD_BUILD_ID CODEBUILD_SRC_DIR="$ws2" \
    MEANDERS_ALLOW_LOCAL_REPO=1 MEANDERS_REPO_URL="$ORI_URL" \
    MEANDERS_COMMIT_SHA="$C2" MEANDERS_PREV_SHA="$z64" \
    bash "$bsd_pre" >/dev/null 2>&1 \
    && [ "$(git -C "$ws2" rev-parse HEAD)" = "$C2" ] \
    && [ -f "$ws2/docs/note.md" ]; then ok
  else bad "bsd pre_build SHA-256 bootstrap + 64-zero prev"; fi
  if env -u CODEBUILD_BUILD_ID CODEBUILD_SRC_DIR="$ws3" \
    MEANDERS_ALLOW_LOCAL_REPO=1 MEANDERS_REPO_URL="$ORI_URL" \
    MEANDERS_COMMIT_SHA="$C2" MEANDERS_PREV_SHA="$z40" \
    bash "$bs_pre" >/dev/null 2>&1 \
    && [ "$(git -C "$ws3" rev-parse HEAD)" = "$C2" ]; then ok
  else bad "bs pre_build accepts 40-zero GitHub null prev"; fi
}

chk_mut() {
  local expr=$1 src=$2 fn=$3 name=$4 mut="$work/mut.yml"
  sed "$expr" "$src" > "$mut"
  if ! "$fn" "$mut" >/dev/null 2>&1; then ok
  else bad "mutant survived: $name"; fi
}

test_cfn_mutants() {
  local o=check_cfn_oidc_ast n=check_cfn_nosource_ast
  chk_mut 's/Type: NO_SOURCE/Type: GITHUB/' "$CFN" "$n" "NO_SOURCE -> GITHUB"
  chk_mut 's/CombineArtifacts: true/BatchReportMode: REPORT_AGGREGATED_BATCH/' \
    "$CFN" "$n" "BatchReportMode on NO_SOURCE"
  chk_mut 's/sts\.amazonaws\.com/evil.example/' "$CFN" "$o" "OIDC aud"
  chk_mut 's|refs/heads/main|refs/heads/*|' "$CFN" "$o" "OIDC sub wildcard"
  chk_mut 's/HasCustomOidcSubPrefix/OtherCond/g' "$CFN" "$o" "custom sub cond"
  chk_mut 's|GitHubOidcSubPrefix}:ref:refs/tags/v\*|GitHubOidcSubPrefix}:*|' \
    "$CFN" "$o" "custom OIDC sub tags wildcard"
  chk_mut '/ThumbprintList:/,+2d' "$CFN" "$o" "missing OIDC ThumbprintList"
  chk_mut 's/exit 1/exit 0/' "$CFN" "$n" "inline buildspec fail-closed"
}

check_wf_ast() {
  local jf="$work/wf.json"
  parse_cfn_json "$1" > "$jf" || return 1
  [ -s "$jf" ] || return 1
  node - "$jf" <<'EOF' || return 1
const fs = require('node:fs');
const d = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
if (d.permissions?.['id-token'] !== 'write' ||
    d.permissions?.contents !== 'read') process.exit(1);
const br = d.on?.push?.branches || [], tg = d.on?.push?.tags || [];
if (br.length !== 1 || br[0] !== 'main' || tg.length !== 1 || tg[0] !== 'v*')
  process.exit(1);
const j = d.jobs?.codebuild;
if (!j || !/AWS_CODEBUILD_TRIGGER_ROLE_ARN/.test(j.if || '')) process.exit(1);
const uses = (j.steps || []).map((s) => s.uses).filter(Boolean);
if (uses.length < 2 || !uses.every((u) => /@[0-9a-f]{40}$/.test(u)))
  process.exit(1);
const st = (j.steps || []).find((s) => s.id === 'start');
if (!st || !/AWS_CODEBUILD_BATCH_ENABLED \|\| 'false'/.test(
    st.env?.BATCH_ENABLED || '') ||
    !/AWS_CODEBUILD_MAX_MODS \|\| '3'/.test(st.env?.MAX_MODS || ''))
  process.exit(1);
const runs = (j.steps || []).map((s) => s.run || '').join('\n');
if (!/--buildspec-override/.test(runs) || /--source-version/.test(runs) ||
    !/MEANDERS_COMMIT_SHA/.test(runs) || !/MEANDERS_HEAD_REF/.test(runs) ||
    !/MEANDERS_PREV_SHA/.test(runs) || !/empty_n/.test(runs) ||
    !/BATCH_ENABLED/.test(runs) || !/MOD_CNT/.test(runs) ||
    !/list-builds-for-project/.test(runs) ||
    !/list-build-batches-for-project/.test(runs)) process.exit(1);
if (!(j.steps || []).some((s) => /cancelled\(\).*failure\(\)/.test(s.if || '')
    && /poll\.outputs\.done != '1'/.test(s.if || '')
    && /stop-build/.test(s.run || ''))) process.exit(1);
if (/AWS_ACCESS_KEY_ID|AWS_SECRET_ACCESS_KEY|secrets\.AWS_/.test(
    JSON.stringify(d))) process.exit(1);
EOF
}

test_runner_ref_edges() {
  local run="$root/tools/ci/run-codebuild-gate.sh" md="$work/rmock"
  local log="$work/r-aws.log" sp="$work/r-sp.json" st="$work/r-st.json"
  mkdir -p "$md" "$work/r-spool" "$work/r-art"
  cat > "$md/aws" <<'EOF'
#!/usr/bin/env bash
printf 'aws %s\n' "$*" >> "$MOCK_AWSLOG"
case "${2:-}" in
  start-build*) printf '{"build":{"id":"cb:1"},"buildBatch":{"id":"cb:1"}}\n' ;;
  batch-get-builds)
    printf '{"builds":[{"id":"cb:1","buildStatus":"SUCCEEDED"}]}\n' ;;
  list-build-batches-for-project)
    printf '{"ids":[%s]}\n' "${MOCK_ACT_BATCH:+\"$MOCK_ACT_BATCH\"}" ;;
  batch-get-build-batches)
    printf '{"buildBatches":[{"id":"%s","buildBatchStatus":"IN_PROGRESS",' \
      "${MOCK_ACT_BATCH:-}"
    printf '"environment":{"environmentVariables":[%s]}}]}\n' \
      '{"name":"MEANDERS_HEAD_REF","value":"refs/heads/main"}' ;;
  *) printf '{"ids":[]}\n' ;;
esac
EOF
  chmod +x "$md/aws"
  if env MEANDERS_SPEND_FILE="$sp" MEANDERS_HEAVY_STATE_FILE="$st" \
    "$run" --project cb --branch -q --dry-run >/dev/null 2>&1; then
    bad "leading-dash --branch -q unexpectedly passed"
  else ok; fi
  if env MOCK_AWSLOG="$log" MEANDERS_SPEND_FILE="$sp" \
    MEANDERS_HEAVY_STATE_FILE="$st" MEANDERS_AEGIS_SPOOL_DIR="$work/r-spool" \
    MEANDERS_CI_ARTIFACTS_DIR="$work/r-art" \
    "$run" --mock-dir "$md" --project cb --branch v1.0.0 --sha "$C2" \
    --prev-sha "$C1" --poll-secs 0 >/dev/null 2>&1 \
    && grep -q 'MEANDERS_HEAD_REF,value=refs/tags/v1.0.0,type=PLAINTEXT' "$log"
  then ok; else bad "runner --branch v1.0.0 -> refs/tags/v1.0.0"; fi
}

run_wf_route() {
  local tag=$1 base=$2 head=$3 wb=$4 wp=${5:-meanders-ci}
  local log="$work/wf-aws.log" out="$work/wf-out.txt" ws=start-build bq=0 eb=1
  [ "$wb" -eq 1 ] && ws=start-build-batch; [ "$wp" = meanders-docs ] && eb=0
  : > "$log"; : > "$out"
  if (cd "$WF_REPO" && git checkout -q "$head" && PATH="$work/rmock:$PATH" \
    MOCK_AWSLOG="$log" MOCK_ACT_BATCH="${ACT_BATCH:-}" GITHUB_OUTPUT="$out" \
    COMMIT_SHA="$head" BEFORE_SHA="$base" HEAD_REF="${REF:-refs/heads/main}" \
    MAIN_PROJ=meanders-ci DOCS_PROJ=meanders-docs \
    BATCH_ENABLED="${BEN:-false}" MAX_MODS="${MM:-3}" \
    bash "$work/wf-start.sh" >/dev/null 2>&1) \
    && grep -qE "^aws codebuild ${ws} " "$log" \
    && grep -qx "is_batch=${wb}" "$out" && grep -qx "project=${wp}" "$out"; then
    grep -qE '^aws codebuild list-build-batches-for-project ' "$log" && bq=1
    if [ "$bq" -ne "$eb" ]; then bad "wf batch-cancel: $tag"
    elif [ -n "${ACT_BATCH:-}" ] && ! grep -qE \
      "^aws codebuild stop-build-batch .*--id ${ACT_BATCH}$" "$log"; then
      bad "wf stop-batch: $tag"
    else ok; fi
  else bad "wf route: $tag"; fi
}

test_wf_routing() {
  local r="$work/wf-repo" shf="$work/wf-start.sh" tag="refs/tags/v1.0.0"
  local c0 c1 c2 c3 c4 c5; WF_REPO="$r"
  parse_cfn_json "$WF" > "$work/wf-real.json"
  node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[1]));
    process.stdout.write(d.jobs.codebuild.steps.find(x=>x.id==="start").run);' \
    "$work/wf-real.json" > "$shf"
  mkdir -p "$r"/{docs,tools,backend/m1,backend/m2,frontend,pipeline,xenforo}
  git -C "$r" init --object-format=sha256 -q
  git -C "$r" config user.email t@x.invalid; git -C "$r" config user.name t
  printf '0\n' > "$r/README.md"; c0=$(wf_commit "$r" 0)
  printf 'd\n' > "$r/docs/a.md"; c1=$(wf_commit "$r" 1)
  printf 't\n' > "$r/tools/a.sh"; c2=$(wf_commit "$r" 2)
  printf 'x\n' | tee "$r/backend/m1/a" "$r/backend/m2/b" "$r/frontend/c" \
    >/dev/null; c3=$(wf_commit "$r" 3)
  printf 'y\n' | tee "$r/pipeline/p" "$r/xenforo/d" >/dev/null
  c4=$(wf_commit "$r" 4)
  printf 'b\n' | tee "$r"/backend/{a,b,c,d} >/dev/null; c5=$(wf_commit "$r" 5)
  BEN=true run_wf_route docs "$c0" "$c1" 0 meanders-docs
  run_wf_route 1m-off "$c1" "$c2" 0
  BEN=true run_wf_route 3m-on "$c2" "$c3" 0
  run_wf_route 4m-off "$c2" "$c4" 0
  BEN=true run_wf_route 4m-on "$c2" "$c4" 1
  REF="$tag" run_wf_route tag-off "$c1" "$c2" 0
  REF="$tag" BEN=true run_wf_route tag-on "$c1" "$c2" 1
  REF="$tag" run_wf_route tag-docs "$c0" "$c1" 0
  BEN=true run_wf_route be-root "$c4" "$c5" 0
  BEN=true MM=0 run_wf_route zero-mm "$c2" "$c3" 0
  BEN=true MM=2 run_wf_route cust-mm "$c2" "$c3" 1
  BEN=true MM=bad run_wf_route bad-mm3 "$c2" "$c3" 0
  BEN=true MM=bad run_wf_route bad-mm4 "$c2" "$c4" 1
  ACT_BATCH=b:old run_wf_route cancel-b "$c1" "$c2" 0
}

test_wf_and_mutants() {
  local f=check_wf_ast b=BATCH_ENABLED
  if "$f" "$WF"; then ok; else bad "workflow OIDC AST"; fi
  chk_mut 's/id-token: write/id-token: read/' "$WF" "$f" "wf id-token perm"
  chk_mut 's/@7474bc4690e29a8392af63c5b98e7449536d5c3a/@v4/' "$WF" "$f" "wf pin"
  chk_mut 's/cancelled() || failure()/always()/' "$WF" "$f" "wf cancel-stop"
  chk_mut 's/empty_n/spin_forever/g' "$WF" "$f" "wf bounded poll"
  chk_mut "s/${b} || 'false'/${b} || 'true'/" "$WF" "$f" "wf batch default"
  chk_mut "s/MAX_MODS || '3'/MAX_MODS || '0'/" "$WF" "$f" "wf max-mods default"
  test_runner_ref_edges; test_wf_routing
}

if check_cfn_oidc_ast "$CFN"; then ok; else bad "cfn OIDC AST"; fi
if check_cfn_nosource_ast "$CFN"; then ok; else bad "cfn NO_SOURCE AST"; fi
init_sha256_origin
test_bootstrap_success
test_cfn_mutants
[ -f "$WF" ] && test_wf_and_mutants
[ "$pass" -gt 0 ] || bad "zero assertions executed"
printf 'codebuild-sha256-oidc: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
