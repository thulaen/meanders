#!/usr/bin/env bash
# Structural, AST, behavioral, and negative-mutant tests for AWS CodeBuild
# IaC, pre-baked ECR Dockerfile, and buildspecs (ADR-0107).
# REQ: REQ-04-079
# REQ: REQ-04-080
# REQ: REQ-04-081
# REQ: REQ-15-123
# REQ: REQ-15-125
# REQ: REQ-23-099
# REQ: REQ-29-021
# REQ: REQ-29-024
# REQ: REQ-29-025
set -u
export LC_ALL=C.UTF-8
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd)
tmp=$TMPDIR; mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/cb-iac-test.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
CFN="$root/tools/ci/aws-codebuild-stack.yml"
DF="$root/tools/ci/Dockerfile.codebuild"
BS="$root/tools/ci/buildspec.yml"; BSD="$root/tools/ci/buildspec-docs.yml"
pass=0; fail=0

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); printf 'FAIL: %s\n' "$1"; }
assert_re() {
  local name=$1 file=$2 pat=$3
  if grep -Eq -e "$pat" "$file"; then ok
  else bad "$name (missing /$pat/ in ${file##*/})"; fi
}
assert_no_re() {
  local name=$1 file=$2 pat=$3
  if grep -Eq -e "$pat" "$file"; then bad "$name (forbidden /$pat/)"
  else ok; fi
}
assert_lim() {
  local name=$1 file=$2 maxl=$3 skip_from=${4:-0} n long
  n=$(wc -l < "$file")
  if [ "$n" -le "$maxl" ]; then ok; else bad "$name lines $n > $maxl"; fi
  long=$(awk -v s="$skip_from" \
    '(!s || !/^FROM /) && length($0)>80{c++} END{print c+0}' "$file")
  if [ "$long" -eq 0 ]; then ok
  else bad "$name has $long lines > 80 chars"; fi
}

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

validate_cfn_oidc() {
  local f=$1 p="GitHubOidcSubPrefix\}:ref:refs"
  assert_re "cfn oidc provider" "$f" "Type: AWS::IAM::OIDCProvider"
  assert_re "cfn oidc action" "$f" "Action: 'sts:AssumeRoleWithWebIdentity'"
  assert_re "cfn oidc aud" "$f" "githubusercontent\.com:aud': sts\.amazonaws"
  assert_re "cfn oidc sub param" "$f" "^  GitHubOidcSubPrefix:$"
  assert_re "cfn oidc sub cond" "$f" "^  HasCustomOidcSubPrefix:"
  assert_re "cfn oidc sub cust main" "$f" "${p}/heads/main"
  assert_re "cfn oidc sub cust tags" "$f" "${p}/tags/v\*"
  assert_re "cfn oidc sub main" "$f" "GitHubRepoSlug\}:ref:refs/heads/main"
  assert_re "cfn oidc sub tags" "$f" "GitHubRepoSlug\}:ref:refs/tags/v\*"
}
validate_cfn() {
  local f=$1
  assert_lim "cfn limits" "$f" 400
  assert_re "cfn version" "$f" "^AWSTemplateFormatVersion: '2010-09-09'$"
  assert_re "cfn eu-west-1" "$f" "eu-west-1"
  assert_re "cfn cw enum" "$f" "AllowedValues: \[1, 3, 5, 7, 14, 30\]"
  assert_re "cfn digest param" "$f" "ToolchainImageDigest:"
  assert_no_re "cfn no latest" "$f" "Default: latest|:latest"
  assert_re "cfn 2xlarge" "$f" "ComputeType: BUILD_GENERAL1_2XLARGE"
  assert_re "cfn lambda 10gb" "$f" "ComputeType: BUILD_LAMBDA_10GB"
  assert_re "cfn s3 cache" "$f" "Type: S3.*caches/cb-native"
  assert_no_re "cfn no local cache" "$f" "Type: LOCAL|LOCAL_DOCKER_LAYER_CACHE"
  assert_re "cfn s3 aes256" "$f" "SSEAlgorithm: AES256"
  assert_re "cfn s3 public blk" "$f" "RestrictPublicBuckets: true"
  assert_re "cfn s3 getacl" "$f" "s3:GetBucketAcl"
  assert_re "cfn s3 ns buildid" "$f" "NamespaceType: BUILD_ID"
  assert_re "cfn no_source" "$f" "Type: NO_SOURCE"
  assert_no_re "cfn no triggers" "$f" "^      Triggers:|Webhook: true"
  assert_no_re "cfn no github src" "$f" "Type: GITHUB|CODECONNECTIONS"
  validate_cfn_oidc "$f"
  assert_re "cfn repo url env" "$f" "Name: MEANDERS_REPO_URL"
  assert_re "cfn ecr ptc" "$f" "AWS::ECR::PullThroughCacheRule"
  assert_re "cfn report group" "$f" "ci-junit-reports"
  assert_re "cfn budget usd" "$f" "Unit: USD"
  assert_re "cfn budget 95" "$f" "Value: 95"
  assert_re "cfn deny start" "$f" "codebuild:StartBuildBatch"
  assert_re "cfn cb bucket env" "$f" "Name: MEANDERS_CB_BUCKET"
  assert_no_re "cfn no CODEBUILD_ env" "$f" "Name: CODEBUILD_"
  assert_no_re "cfn no real acct" "$f" "[0-9]{12}"
  assert_no_re "cfn no aws key" "$f" "AKIA[0-9A-Z]{16}"
  assert_no_re "cfn no python" "$f" "python3?"
}
load_yaml_json() {
  local f=$1 jsy=$2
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
validate_yaml_ast() {
  local mode=$1 f=$2 jsy="" jf="$work/ast.json"
  jsy=$(find_js_yaml) || { [ "${MEANDERS_CI:-0}" = 1 ] && return 0; return 1; }
  load_yaml_json "$f" "$jsy" > "$jf" || return 1
  node - "$mode" "$jf" <<'EOF'
const fs = require('node:fs'), [, , mode, jf] = process.argv;
const doc = JSON.parse(fs.readFileSync(jf, 'utf8'));
if (mode === 'cfn') {
  const r = doc.Resources || {}, m = r.MainProject?.Properties;
  const d = r.DocsProject?.Properties || {};
  for (const k of ('ToolchainRepo ArtifactBucket MainProject DocsProject ' +
      'JunitReportGroup JacocoReportGroup MonthlyCostBudget ' +
      'BudgetDenyAction').split(' ')) if (!r[k]) process.exit(1);
  if ('TimeoutInMinutes' in d || !('TimeoutInMins' in m.BuildBatchConfig) ||
      'TimeoutInMinutes' in m.BuildBatchConfig || m.Source?.Type !== 'NO_SOURCE'
      || d.Source?.Type !== 'NO_SOURCE' || 'Triggers' in m || 'Triggers' in d ||
      m.Cache?.Type !== 'S3' || m.Cache?.Modes) process.exit(1);
  for (const p of Object.values(r).map((x) => x.Properties))
    if ((p?.Environment?.EnvironmentVariables || []).flatMap(
        (x) => x['Fn::If'] ? x['Fn::If'].slice(1) : [x])
        .some((e) => /^CODEBUILD_/.test(e?.Name || ''))) process.exit(1);
  const t = r.ToolchainRepo.Properties.LifecyclePolicy.LifecyclePolicyText;
  const sp = doc.Parameters?.GitHubOidcSubPrefix, re = sp
    ? new RegExp(sp.AllowedPattern) : null;
  const sl = (r.CodeBuildTriggerRole?.Properties?.AssumeRolePolicyDocument
    ?.Statement || []).find((s) => s.Action === 'sts:AssumeRoleWithWebIdentity')
    ?.Condition?.StringLike?.['token.actions.githubusercontent.com:sub'] || [];
  if (JSON.parse(t).rules.length < 2 || !sp || sp.Default !== '' ||
      !doc.Conditions?.HasCustomOidcSubPrefix || !re.test('') ||
      !re.test('repo:a@1/b@2') || re.test('repo:a/*') || sl.length !== 2 ||
      !sl.every((x) => x['Fn::If']?.[0] === 'HasCustomOidcSubPrefix' &&
        x['Fn::If']?.[1]?.['Fn::Sub'] && x['Fn::If']?.[2]?.['Fn::Sub']))
    process.exit(1);
} else if (mode === 'bs') {
  if (doc.batch['fast-fail'] !== false || 'identifier' in doc.batch[
      'build-fanout'] || !doc.reports['junit-reports'] ||
      !doc.reports['jacoco-reports']) process.exit(1);
} else if (!doc.phases?.build || !doc.phases?.post_build) process.exit(1);
EOF
}
validate_dockerfile() {
  local f=$1 td=/srv/data/meanders/tools
  assert_lim "dockerfile limits" "$f" 400 1
  assert_re "df php 8.5" "$f" "^FROM php:8\.5-cli-trixie@sha256:[0-9a-f]{64}"
  assert_re "df node 24" "$f" "^FROM node:24-trixie-slim@sha256:[0-9a-f]{64}$"
  assert_re "df no python guard" "$f" "! command -v python3"
  assert_no_re "df no python install" "$f" "apt-get.*python"
  assert_re "df corretto 25" "$f" "JDK_VER=25\.0\.5\.1\.2"
  assert_re "df infer 1.3.0" "$f" "INFER_SHA=02be62ba"
  assert_re "df s5cmd" "$f" "S5CMD_SHA=[0-9a-f]{64}"
  assert_re "df ecr helper" "$f" "docker-credential-ecr-login"
  assert_re "df socat" "$f" "[ ]procps socat docker\.io"
  assert_re "df ecr credhelpers" "$f" '"credHelpers":\{"public\.ecr\.aws"'
  assert_no_re "df no global credsStore" "$f" '"credsStore"'
  assert_re "df dockerd" "$f" "docker\.io"
  assert_re "df docker cli" "$f" "docker-cli"
  assert_re "df phpdbg" "$f" "/usr/local/bin/phpdbg"
  assert_re "df pw chromium" "$f" "PLAYWRIGHT_BROWSERS_PATH=/opt/meanders"
  assert_re "df lychee path" "$f" "lychee-x86_64-unknown-linux-gnu/lychee"
  assert_re "df mdl md060" "$f" '"MD060":false'
  assert_re "df lefthook link" "$f" "${td}/node_modules/\.bin/lefthook"
  assert_re "df opt lefthook" "$f" "/opt/meanders/node_modules/\.bin/lefthook"
  assert_re "df bin link" "$f" "ln -sfn /opt/meanders/bin ${td}/bin"
  assert_re "df tier1 link" "$f" "ln -sfn /opt/meanders/tier1 ${td}/tier1"
  assert_re "df nonroot meanders" "$f" "useradd -m -s /bin/bash meanders"
  assert_re "df sha256sum -c" "$f" "sha256sum -c -"
}
validate_buildspec_docs() {
  local fd=$1 os_re=$2
  assert_lim "buildspec-docs limits" "$fd" 400
  assert_no_re "bsd no os-drive paths" "$fd" "$os_re"
  assert_no_re "bsd no python" "$fd" "python3?"
  assert_no_re "bsd no vacuous staged" "$fd" "check-staged\.sh"
  assert_re "bsd prev commit" "$fd" "MEANDERS_PREV_SHA"
  assert_re "bsd sha256 regex" "$fd" "MEANDERS_COMMIT_SHA"
  assert_re "bsd readiness" "$fd" "check-readiness\.sh"
  assert_re "bsd markdownlint" "$fd" "markdownlint-cli2"
  assert_re "bsd vale" "$fd" "vale --config"
  assert_re "bsd lychee offline" "$fd" "lychee --offline"
  assert_re "bsd gitleaks" "$fd" "gitleaks"
}
validate_buildspec() {
  local f=$1 fd=$2 os_re td=/srv/data/meanders/tools
  os_re='(CACHE|TMPDIR|GRADLE_USER_HOME|COMPOSER_HOME|npm_config_cache)'
  os_re="${os_re}[A-Z_]*=[\"']?(/tmp|/var|/home|/root|~)"
  assert_lim "buildspec limits" "$f" 400
  assert_no_re "bs no os-drive paths" "$f" "$os_re"
  assert_no_re "bs no python" "$f" "python3?"
  assert_re "bs fast-fail false" "$f" "fast-fail: false"
  assert_no_re "bs no fanout id" "$f" "identifier: shard"
  assert_no_re "bs no mut jobs" "$f" 'mutate-hooks\.sh.*--jobs'
  assert_re "bs codebuild-tests-run" "$f" "codebuild-tests-run --files-search"
  assert_re "bs prev commit" "$f" "MEANDERS_PREV_SHA"
  assert_re "bs sha256 regex" "$f" "MEANDERS_COMMIT_SHA"
  assert_re "bs head ref" "$f" "MEANDERS_HEAD_REF"
  assert_re "bs gradlew continue" "$f" "--continue"
  assert_re "bs gradlew stop" "$f" "--stop"
  assert_re "bs stryker inc" "$f" "--incrementalFile"
  assert_re "bs pitest hist" "$f" "pitestHistoryDir"
  assert_re "bs kill_tree" "$f" "kill_tree KILL"
  assert_re "bs stall timeout" "$f" "STALL_TIMEOUT"
  assert_re "bs budget exceeded" "$f" "BLOCK_BUDGET_EXCEEDED"
  assert_re "bs s5cmd sync" "$f" "s5cmd --numworkers"
  assert_re "bs cb bucket" "$f" "MEANDERS_CB_BUCKET"
  assert_no_re "bs no CODEBUILD_BUCKET" "$f" "CODEBUILD_BUCKET"
  assert_re "bs report junit" "$f" "^  junit-reports:"
  assert_re "bs report jacoco" "$f" "^  jacoco-reports:"
  assert_re "bs cp parents" "$f" "cp --parents"
  assert_re "bs lefthook link" "$f" "${td}/node_modules/\.bin/lefthook"
  assert_re "bs opt lefthook" "$f" "/opt/meanders/node_modules/\.bin/lefthook"
  assert_re "bs tools loop" "$f" 'for d in bin tier1; do'
  assert_re "bs tools paths" "$f" "${td}/\\\$d.*s=\"/opt/meanders/\\\$d\""
  assert_re "bs tools guard" "$f" '\[ ! -d "\$s" \] \|\| \[ -e "\$t" \] \|\|'
  assert_re "bs tools link" "$f" 'ln -sfn "\$s" "\$t"'
  assert_re "bs nonroot meanders" "$f" "setpriv --reuid="
  assert_re "bs cb mutate" "$f" "mutate-codebuild-gate\.sh"
  assert_re "bs phpdbg inf" "$f" 'phpdbg -qrr "\$\(command -v infection\)"'
  validate_buildspec_docs "$fd" "$os_re"
}
extract_phase_sh() {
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
test_post_build_behavior() {
  local sim="$work/sim" sum="$work/sim/.meanders-reports/build-summary.json"
  mkdir -p "$sim/.meanders-reports/phases" "$sim/.meanders-reports/logs"
  mkdir -p "$sim/.meanders-cache" "$sim/.git"
  if CODEBUILD_SRC_DIR="$sim" bash "$work/bs-pre_build.sh" >/dev/null 2>&1 \
    && grep -Eq '^G_HEAP=(2g|12g)$' "$sim/.meanders-reports/sizing.env"; then
    ok; else bad "bs pre_build sizing"; fi
  printf '{"stack":"java","exit_code":0,"seconds":2,"mutants":"pitest"}\n' \
    > "$sim/.meanders-reports/phases/java.json"
  if CODEBUILD_SRC_DIR="$sim" bash "$work/bs-post_build.sh" >/dev/null 2>&1 \
    && [ "$(jq -r .status "$sum")" = PASS ] \
    && [ "$(jq -r .auto_split_recommended "$sum")" = false ]; then ok
  else bad "bs post_build PASS"; fi
  echo $(( $(date +%s) - 960 )) > "$sim/.meanders-reports/start-epoch"
  if CODEBUILD_SRC_DIR="$sim" bash "$work/bs-post_build.sh" >/dev/null 2>&1 \
    && [ "$(jq -r .auto_split_recommended "$sum")" = true ]; then ok
  else bad "bs post_build 960s auto-split"; fi
  printf 'M01 SURVIVED\n' > "$sim/.meanders-reports/logs/shell.log"
  printf '{"stack":"shell","exit_code":1,"seconds":3,"mutants":"m"}\n' \
    > "$sim/.meanders-reports/phases/shell.json"
  if ! CODEBUILD_SRC_DIR="$sim" bash "$work/bs-post_build.sh" >/dev/null 2>&1 \
    && [ "$(jq -r .error_code "$sum")" = CODEBUILD_GATE_FAILED ] \
    && [ "$(jq '.mutants | length' "$sum")" -eq 1 ]; then ok
  else bad "bs post_build GATE_FAILED + mutant"; fi
  echo $(( $(date +%s) - 1900 )) > "$sim/.meanders-reports/start-epoch"
  if ! CODEBUILD_SRC_DIR="$sim" bash "$work/bs-post_build.sh" >/dev/null 2>&1 \
    && [ "$(jq -r .error_code "$sum")" = BLOCK_BUDGET_EXCEEDED ]; then ok
  else bad "bs post_build BLOCK_BUDGET_EXCEEDED"; fi
  touch "$sim/.meanders-reports/stall-killed"
  if ! CODEBUILD_SRC_DIR="$sim" bash "$work/bs-post_build.sh" >/dev/null 2>&1 \
    && [ "$(jq -r .error_code "$sum")" = STALL_TIMEOUT ]; then ok
  else bad "bs post_build STALL_TIMEOUT"; fi
}
test_build_and_docs_behavior() {
  local p shf
  for p in pre_build build post_build; do
    shf="$work/bs-${p}.sh"; extract_phase_sh "$BS" "$p" "$shf"
    if [ -s "$shf" ] && bash -n "$shf"; then ok; else bad "bs $p syntax"; fi
    shf="$work/bsd-${p}.sh"; extract_phase_sh "$BSD" "$p" "$shf"
    if [ -s "$shf" ] && bash -n "$shf"; then ok; else bad "bsd $p syntax"; fi
  done
  test_post_build_behavior
  local dsim="$work/dsim"
  mkdir -p "$dsim/.meanders-reports" "$dsim/.git"
  CODEBUILD_SRC_DIR="$dsim" bash "$work/bsd-pre_build.sh" >/dev/null 2>&1
  : > "$dsim/.meanders-reports/docs-failures.txt"
  if CODEBUILD_SRC_DIR="$dsim" bash "$work/bsd-post_build.sh" >/dev/null 2>&1 \
    && [ "$(jq -r .status "$dsim/.meanders-reports/docs-summary.json")" = PASS ]
  then ok; else bad "bsd post_build PASS"; fi
  printf 'vale\n' > "$dsim/.meanders-reports/docs-failures.txt"
  if ! CODEBUILD_SRC_DIR="$dsim" bash "$work/bsd-post_build.sh" \
    >/dev/null 2>&1 && [ "$(jq -r .error_code \
      "$dsim/.meanders-reports/docs-summary.json")" = CODEBUILD_GATE_FAILED ]
  then ok; else bad "bsd post_build FAIL"; fi
  test_build_phase_runtime
}
test_build_phase_runtime() {
  local gr="$work/gitrepo" sb="$work/stubbin" c1
  mkdir -p "$gr/tools/hooks/tests" "$sb"
  git -C "$gr" init --object-format=sha256 -q
  git -C "$gr" config user.email t@example.invalid
  git -C "$gr" config user.name test
  printf '#!/usr/bin/env bash\nexit 0\n' > "$gr/tools/hooks/check-readiness.sh"
  printf '#!/usr/bin/env bash\nprintf "ran %%s\\n" "$*"\n' \
    > "$gr/tools/hooks/tests/run-all.sh"
  chmod +x "$gr/tools/hooks/check-readiness.sh" \
    "$gr/tools/hooks/tests/run-all.sh"
  git -C "$gr" add . && git -C "$gr" commit -qm init
  c1=$(git -C "$gr" rev-parse HEAD)
  printf 'x\n' > "$gr/tools/a.txt"
  git -C "$gr" add . && git -C "$gr" commit -qm c2
  printf 'y\n' > "$gr/README.md"
  git -C "$gr" add . && git -C "$gr" commit -qm c3
  printf '#!/usr/bin/env bash\nprintf "ctr %%s\\n" "$*"\n' \
    > "$sb/codebuild-tests-run"
  chmod +x "$sb/codebuild-tests-run"
  CODEBUILD_SRC_DIR="$gr" bash "$work/bs-pre_build.sh" >/dev/null 2>&1
  PATH="$sb:$PATH" CODEBUILD_SRC_DIR="$gr" MEANDERS_PREV_SHA="$c1" \
    CODEBUILD_BATCH_BUILD_IDENTIFIER="BuildFanoutShard0" \
    MEANDERS_WD_POLL_SEC=1 bash "$work/bs-build.sh" >/dev/null 2>&1
  if grep -q 'ctr --files-search' "$gr/.meanders-reports/logs/shell.log" \
    && [ -f "$gr/.meanders-reports/phases/gates.json" ] \
    && [ "$(jq -r .exit_code "$gr/.meanders-reports/phases/shell.json")" -eq 0 ]
  then ok; else bad "bs build BuildFanoutShard0 primary + ctr"; fi
  rm -rf "$gr/.meanders-reports/phases/"* "$gr/.meanders-reports/build-done"
  PATH="$sb:$PATH" CODEBUILD_SRC_DIR="$gr" MEANDERS_PREV_SHA="$c1" \
    CODEBUILD_BATCH_BUILD_IDENTIFIER="BuildFanoutShard1" \
    MEANDERS_WD_POLL_SEC=1 bash "$work/bs-build.sh" >/dev/null 2>&1
  if [ ! -f "$gr/.meanders-reports/phases/gates.json" ] \
    && [ -f "$gr/.meanders-reports/phases/shell.json" ]; then ok
  else bad "bs build BuildFanoutShard1 non-primary skip"; fi
}
assert_validator_catches() {
  local name=$1 fn=$2 f1=$3 f2=${4:-} pp=$pass pf=$fail got=0
  fail=0; "$fn" "$f1" ${f2:+"$f2"} >/dev/null 2>&1; got=$fail
  pass=$pp; fail=$pf
  if [ "$got" -gt 0 ]; then ok; else bad "mutant survived: $name"; fi
}
test_negative_mutants() {
  local mut="$work/mut.yml"
  sed 's/eu-west-1/us-east-1/g' "$CFN" > "$mut"
  assert_validator_catches "cfn region" validate_cfn "$mut"
  sed 's/Value: 95/Value: 99/' "$CFN" > "$mut"
  assert_validator_catches "cfn budget 95" validate_cfn "$mut"
  sed 's/MEANDERS_CB_BUCKET/CODEBUILD_BUCKET/' "$CFN" > "$mut"
  assert_validator_catches "cfn CODEBUILD_ env" validate_cfn "$mut"
  sed 's/Type: S3/Type: LOCAL/' "$CFN" > "$mut"
  assert_validator_catches "cfn local cache" validate_cfn "$mut"
  sed 's/NamespaceType: BUILD_ID/NamespaceType: NONE/' "$CFN" > "$mut"
  assert_validator_catches "cfn ns build_id" validate_cfn "$mut"
  printf '# acct %s%s\n' "123456" "789012" >> "$mut"
  assert_validator_catches "cfn real acct" validate_cfn "$mut"
  sed 's/! command -v python3/apt-get install python3/' "$DF" > "$mut"
  assert_validator_catches "df python" validate_dockerfile "$mut"
  sed 's/MD060/MD999/' "$DF" > "$mut"
  assert_validator_catches "df md060" validate_dockerfile "$mut"
  sed 's/docker-cli//g' "$DF" > "$mut"
  assert_validator_catches "df docker cli" validate_dockerfile "$mut"
  sed 's/ socat//' "$DF" > "$mut"
  assert_validator_catches "df socat" validate_dockerfile "$mut"
  sed 's|/srv/data/meanders/tools/tier1|/tmp/x|' "$DF" > "$mut"
  assert_validator_catches "df tier1 link" validate_dockerfile "$mut"
  sed 's/fast-fail: false/fast-fail: true/' "$BS" > "$mut"
  assert_validator_catches "bs fast-fail" validate_buildspec "$mut" "$BSD"
  sed 's/for d in bin tier1/for d in bin/' "$BS" > "$mut"
  assert_validator_catches "bs tier1 link" validate_buildspec "$mut" "$BSD"
  sed 's/\[ -e "$t" \] || //' "$BS" > "$mut"
  assert_validator_catches "bs tools guard" validate_buildspec "$mut" "$BSD"
  cp "$BS" "$mut"; printf 'export %s=%s/bad\n' "TMPDIR" "/tmp" >> "$mut"
  assert_validator_catches "bs os path" validate_buildspec "$mut" "$BSD"
  sed 's/check-readiness\.sh/check-staged.sh/' "$BSD" > "$mut"
  assert_validator_catches "bsd vacuous staged" validate_buildspec "$BS" "$mut"
}

if [ -f "$CFN" ]; then
  validate_cfn "$CFN"
  if validate_yaml_ast cfn "$CFN"; then ok; else bad "cfn AST"; fi
fi
if [ -f "$DF" ]; then validate_dockerfile "$DF"; fi
if [ -f "$BS" ] && [ -f "$BSD" ]; then
  validate_buildspec "$BS" "$BSD"
  if validate_yaml_ast bs "$BS"; then ok; else bad "bs AST"; fi
  if validate_yaml_ast bsd "$BSD"; then ok; else bad "bsd AST"; fi
  test_build_and_docs_behavior
fi
if [ -f "$CFN" ] && [ -f "$DF" ] && [ -f "$BS" ] && [ -f "$BSD" ]; then
  test_negative_mutants
fi
[ "$pass" -gt 0 ] || bad "zero assertions executed"
printf 'codebuild-iac: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
