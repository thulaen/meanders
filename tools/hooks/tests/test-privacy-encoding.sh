#!/usr/bin/env bash
# Unit & integration tests for check-privacy-encoding.sh & Tier 1 wiring.
# REQ: REQ-13-013
# REQ: REQ-13-059
# REQ: REQ-13-071
# REQ: REQ-15-019
# REQ: REQ-15-074
# REQ: REQ-15-112
# REQ: REQ-23-099
set -euo pipefail; export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/clean-env.sh"
te_check_temp_root || exit 2
ROOT=$(cd "${HERE}/../../.." && pwd)
SUT="${HERE}/../check-privacy-encoding.sh"
STAGED="${HERE}/../check-staged.sh"
T1BIN="${MEANDERS_TIER1_BIN:-/srv/data/meanders/tools/bin}"
T1DIR="${MEANDERS_TOOLS_ROOT:-/srv/data/meanders/tools}/tier1"
BASE_TMP="$TMPDIR"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-priv.XXXXXX")
cleanup() { chmod -R u+rwx "$WORK" 2>/dev/null || true; rm -rf "$WORK"; }
trap cleanup EXIT
te_set_fixture_env "$WORK" || exit 2

PASS=0 FAIL=0 OUT="" RC=0
ok() { PASS=$((PASS + 1)); }
bad() { printf 'FAIL: %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
expect() {
  local name=$1 want=$2 re=${3:-}
  if [ "$RC" -ne "$want" ]; then bad "$name (rc=$RC want=$want: $OUT)"
  elif [ -n "$re" ] && ! printf '%s\n' "$OUT" | grep -Eq "$re"; then
    bad "$name (no match /$re/ in: $OUT)"
  else ok; fi
}
refute() {
  if printf '%s\n' "$OUT" | grep -Eq "$2"; then bad "$1 (matched /$2/)"
  else ok; fi
}

TOK="example-forbidden-token.test"
UTOK="bücher-secret.test"
MTOK="foo>>>bar-secret.test"
BL="${WORK}/blocklist.txt"
printf '# synthetic test blocklist\n\n%s\n%s\n%s\n' \
  "$TOK" "$UTOK" "$MTOK" > "$BL"

REPO="${WORK}/repo"
new_repo() {
  rm -rf "$REPO"; mkdir -p "$REPO"
  git -C "$REPO" init -q -b main
  git -C "$REPO" config user.name "Test"
  git -C "$REPO" config user.email "t@fixture.test"
  printf '# init\n' > "$REPO/README.md"
  git -C "$REPO" add README.md && git -C "$REPO" commit -q -m "init"
}
run_sut() {
  set +e
  OUT=$(cd "$REPO" && env MEANDERS_HEAVY_REQUIRE_STATE=0 \
    MEANDERS_HEAVY_STATE_FILE="${WORK}/no-heavy.json" "$@" 2>&1)
  RC=$?; set -e
}
stage() {
  mkdir -p "$(dirname "$REPO/$1")"
  printf '%s\n' "$2" > "$REPO/$1"
  git -C "$REPO" add "$1"
}

# 1. Clean commit passes & plain leak blocked without echoing token
new_repo; stage docs/clean.md "Clean placeholder {SITE_DOMAIN} doc."
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "clean file passes" 0

new_repo; stage docs/a.md "Leaks EXAMPLE-FORBIDDEN-TOKEN.TEST here"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "plain leak blocked" 1 'vector: plain'
refute "plain output never leaks token" 'example-forbidden-token'

# 2. Base64: std, url-safe (- and _), offset, glued, indented multiline, nested
new_repo; b64_std=$(printf '%s' "$TOK" | base64 -w0)
stage docs/b1.txt "data=${b64_std}"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "base64 standard blocked" 1 'vector: base64'
refute "base64 output never leaks token" 'example-forbidden-token'

new_repo
b64_m=$(printf '%s' "$MTOK" | base64 -w0 | tr '+/' '-_' | tr -d '=')
stage docs/b2.txt "tok=${b64_m}"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "base64 url-safe with dash blocked" 1 'vector: base64'

new_repo; b64_off=$(printf 'x%s' "$TOK" | base64 -w0)
stage docs/b3.txt "frag=${b64_off:1}"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "base64 1-char offset slice blocked" 1 'vector: base64'

new_repo; stage docs/b4.txt "abc${b64_std}"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "base64 glued prefix blocked" 1 'vector: base64'

new_repo
stage docs/b5.txt "$(printf '  %s\n  %s\n  %s' \
  "${b64_std:0:12}" "${b64_std:12:12}" "${b64_std:24}")"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "base64 indented multiline blocked" 1 'vector: base64'

new_repo
svg_s='<svg><text>example-<tspan>forbidden</tspan>-token.test</text></svg>'
svg_b64=$(printf '%s' "$svg_s" | base64 -w0)
stage docs/b6.txt "data:image/svg+xml;base64,${svg_b64}"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "base64(svg tspan) blocked" 1 'vector: base64'

new_repo
stage img/b7.svg \
  "<svg><text>${b64_std:0:12}<tspan>${b64_std:12}</tspan></text></svg>"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "svg(base64 split across tspan) blocked" 1 'vector: base64'

# 3. URL single/double, HTML/hex/cross-order/double-entity, NFD, Punycode, SVG
for p in \
  "url1|url|https://example-forbidden-token%2Etest/x" \
  "url2|url|https://example-forbidden-token%252Etest/x" \
  "puny-lo|punycode|host=xn--bcher-secret-dlb.test" \
  "puny-hi|punycode|host=XN--BCHER-SECRET-DLB.TEST" \
  "ent-dec|html-hex|&#101;xample-forbidden-token.test" \
  "ent-hex|html-hex|&#x65;xample-forbidden-token.test" \
  "ent-named|html-hex|example-forbidden-token&period;test" \
  "ent-jsh|html-hex|\\x65xample-forbidden-token.test" \
  "ent-jsu|html-hex|\\u0065xample-forbidden-token.test" \
  "ent-jsub|html-hex|\\u{65}xample-forbidden-token.test" \
  "ent-url|html-hex|example-forbidden-token&#37;2Etest" \
  "ent-dbl|html-hex|&amp;#101;xample-forbidden-token.test" \
  "svg-tspan|svg-text|${svg_s}" \
  "svg-cmt|svg-text|<svg><text>example-<!--x-->forbidden-token.test</text>" \
  "svg-cdata|svg-text|<svg><text>example-<![CDATA[forbidden]]>-token.test"; do
  IFS='|' read -r lbl vec body <<< "$p"
  new_repo; stage docs/e.txt "$body"
  run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
  expect "${lbl} blocked" 1 "vector: ${vec}"
done

new_repo; nfd=$(printf 'bu\xcc\x88cher-secret.test')
stage docs/nfd.txt "$nfd"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "unicode NFD blocked" 1 'vector: plain'

# 4. reference/* privacy STILL blocked; filename & git mv rename scanned; index
new_repo; stage reference/plugin/x.txt "$TOK"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "reference/* privacy leak blocked" 1 'vector: plain'

new_repo; stage "docs/${TOK}.md" "benign content"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "staged filename containing token blocked" 1 'vector: plain'

new_repo; stage docs/idx.txt "clean staged content"
printf '%s\n' "$TOK" > "$REPO/docs/idx.txt"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "dirty working tree ignored when index clean" 0

new_repo; stage docs/idx.txt "$TOK"
printf 'cleaned in worktree\n' > "$REPO/docs/idx.txt"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$SUT"
expect "staged leak caught even if worktree cleaned" 1 'vector: plain'

# 5. Blocklist fail-closed, MEANDERS_DATA_ROOT, unreadable ancestor, CLI
new_repo; cp "$BL" "$REPO/my-bl.txt"; git -C "$REPO" add my-bl.txt
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$REPO/my-bl.txt" bash "$SUT"
expect "refuses staging blocklist file itself" 1 'refusing to stage blocklist'

new_repo; stage docs/c.txt "ok"
EMPTY_BL="${WORK}/empty-bl.txt"; printf '# only comments\n\n' > "$EMPTY_BL"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$EMPTY_BL" bash "$SUT"
expect "empty blocklist fails closed" 1 'empty'

run_sut env MEANDERS_PRIVACY_BLOCKLIST="$WORK" bash "$SUT"
expect "directory blocklist fails closed" 1 'unreadable'

run_sut env MEANDERS_PRIVACY_BLOCKLIST="${WORK}/missing-bl.txt" bash "$SUT"
expect "explicit missing blocklist fails closed" 1 'missing blocklist'

EMPTY_DATA="${WORK}/empty-data"; mkdir -p "$EMPTY_DATA"
run_sut env -u MEANDERS_PRIVACY_BLOCKLIST MEANDERS_DATA_ROOT="$EMPTY_DATA" \
  MEANDERS_PRIVACY_REQUIRE_BLOCKLIST=1 bash "$SUT"
expect "require=1 with missing default blocklist fails closed" 1 'missing'

run_sut env -u MEANDERS_PRIVACY_BLOCKLIST MEANDERS_DATA_ROOT="$EMPTY_DATA" \
  MEANDERS_PRIVACY_REQUIRE_BLOCKLIST=0 bash "$SUT"
expect "require=0 with missing default blocklist passes sandbox" 0

NOACC="${WORK}/noacc"; mkdir -p "$NOACC"; chmod 000 "$NOACC"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="${NOACC}/blocklist.txt" \
  MEANDERS_PRIVACY_REQUIRE_BLOCKLIST=0 bash "$SUT"
chmod 700 "$NOACC"
expect "unreadable ancestor dir fails closed" 1 'inaccessible'

run_sut env MEANDERS_PRIVACY_REQUIRE_BLOCKLIST=2 bash "$SUT"
expect "invalid REQUIRE_BLOCKLIST fails closed" 1 'bad REQUIRE_BLOCKLIST'

run_sut bash "$SUT" --bogus-flag
expect "unknown option exits 2" 2 'unknown option'

# 6. Function-length checker (REQ-15-019) across sh/java/ts/tsx/php + renames
mk_sh_fn() {
  local n=$1 i; printf 'my-fn() {\n'
  printf '  echo "a << b" && echo "a # }"\n'
  # shellcheck disable=SC2016
  for ((i = 1; i <= n - 3; i++)); do printf '  x="${y:-%d}"\n' "$i"; done
  printf '}\n'
}
new_repo; stage tools/ok.sh "$(mk_sh_fn 40)"
run_sut bash "$SUT" --fn-length-only
expect "shell 40-line function with quoted << and # passes" 0

new_repo; stage tools/bad.sh "$(mk_sh_fn 41)"
run_sut bash "$SUT" --fn-length-only
expect "shell 41-line function with quoted << and # fails" 1 \
  'fn-length: tools/bad.sh:1 my-fn 41'

mk_java_fn() {
  local n=$1 i
  printf 'class A {\n  @SpecTrace("REQ-01-001")\n  @Test\n  void run() {\n'
  for ((i = 1; i <= n - 2; i++)); do
    printf '    int v%d = %d;\n' "$i" "$i"
  done
  printf '  }\n}\n'
}
new_repo; stage src/Ok.java "$(mk_java_fn 40)"
run_sut bash "$SUT" --fn-length-only
expect "java 40-line @SpecTrace+@Test method passes" 0

new_repo; stage src/Bad.java "$(mk_java_fn 41)"
run_sut bash "$SUT" --fn-length-only
expect "java 41-line method fails" 1 'fn-length: src/Bad.java:4 run 41'

new_repo
j_rec=$(printf 'public record ThreadId(long value) {\n')
for ((i = 1; i <= 43; i++)); do j_rec+=$(printf '  // line %d\n' "$i"); done
j_rec+=$(printf '}\n')
stage src/ThreadId.java "$j_rec"
run_sut bash "$SUT" --fn-length-only
expect "java 25 record > 40 lines passes (type, not function)" 0

mk_ts_cases() {
  local hdr=$1 n=$2 i; printf '%s\n' "$hdr"
  for ((i = 1; i <= n - 2; i++)); do
    printf '  const v%d = %d;\n' "$i" "$i"
  done
  printf '}\n'
}
new_repo
stage frontend/card.tsx "$(mk_ts_cases \
  'export function UserCard({ a, b }: { a: string; b: number }) {' 41)"
run_sut bash "$SUT" --fn-length-only
expect "tsx destructured props 41-line fn fails" 1 'UserCard 41'

new_repo
stage frontend/ret.ts "$(mk_ts_cases \
  'export function calc(x: number): { a: number; b: number } {' 41)"
run_sut bash "$SUT" --fn-length-only
expect "ts inline object return type 41-line fn fails" 1 'calc 41'

new_repo
stage frontend/def.ts "$(mk_ts_cases \
  'export function build(d = new Date()) {' 41)"
run_sut bash "$SUT" --fn-length-only
expect "ts default new Date() 41-line fn fails" 1 'build 41'

new_repo
stage frontend/asi.ts "$(printf 'const m = new Map()\n%s' \
  "$(mk_ts_cases 'export function huge() {' 41)")"
run_sut bash "$SUT" --fn-length-only
expect "ts ASI after new Map() 41-line fn fails" 1 'huge 41'

new_repo
ts_cls=$(printf 'const log = getLogger("app")\nexport class AppService {\n')
for ((i = 1; i <= 43; i++)); do
  ts_cls+=$(printf '  f%d() { return %d; }\n' "$i" "$i")
done
ts_cls+=$(printf '}\n')
stage frontend/cls.ts "$ts_cls"
run_sut bash "$SUT" --fn-length-only
expect "ts ASI call before >40-line class passes" 0

new_repo
stage frontend/gen.ts "$(printf 'const ok = a < b\n%s' \
  "$(mk_ts_cases 'export function mapItems<T>(items: T[]) {' 40)")"
run_sut bash "$SUT" --fn-length-only
expect "ts 40-line generic fn after a < b passes" 0

new_repo
stage frontend/gen2.ts "$(mk_ts_cases \
  'export function mapItems<T>(items: T[]) {' 41)"
run_sut bash "$SUT" --fn-length-only
expect "ts generic function 41-line fn fails" 1 'mapItems 41'

new_repo
j_ga=$(printf 'class A {\n  List<String> l = new ArrayList<String>() {\n')
for ((i = 1; i <= 42; i++)); do j_ga+=$(printf '    // l%d\n' "$i"); done
j_ga+=$(printf '  };\n}\n')
stage src/GenAnon.java "$j_ga"
run_sut bash "$SUT" --fn-length-only
expect "java generic anonymous class passes" 0

new_repo
stage frontend/prom.ts "$(mk_ts_cases \
  'export async function load(id: string): Promise<{ ok: boolean }> {' 41)"
run_sut bash "$SUT" --fn-length-only
expect "ts async Promise<{...}> 41-line fn fails" 1 'load 41'

mk_php_fn() {
  local n=$1 i
  # shellcheck disable=SC2016
  printf '<?php\nfunction handle($x) {\n'
  # shellcheck disable=SC2016
  for ((i = 1; i <= n - 2; i++)); do printf '  $x += %d;\n' "$i"; done
  printf '}\n'
}
new_repo; stage xenforo/ok.php "$(mk_php_fn 40)"
run_sut bash "$SUT" --fn-length-only
expect "php 40-line function passes" 0

new_repo; stage xenforo/bad.php "$(mk_php_fn 41)"
run_sut bash "$SUT" --fn-length-only
expect "php 41-line function fails" 1 'fn-length: xenforo/bad.php:2 handle 41'

# reference/* skipped for fn-length, but git mv out of reference/ is caught (R)
new_repo; stage reference/plugin/long.php "$(mk_php_fn 45)"
run_sut bash "$SUT" --fn-length-only
expect "reference/* long fn skipped" 0
git -C "$REPO" commit -q -m "add ref"
mkdir -p "$REPO/xenforo"
git -C "$REPO" mv reference/plugin/long.php xenforo/long.php
run_sut bash "$SUT" --fn-length-only
expect "git mv out of reference/ (rename R) caught" 1 \
  'xenforo/long.php:2 handle 45'

# 7. Mode flags, check-staged.sh wiring, lefthook.yml globs, Tier 1 tools
new_repo; stage docs/b.txt "d=${b64_std}"
run_sut env MEANDERS_PRIVACY_BLOCKLIST="$BL" bash "$STAGED"
expect "check-staged.sh catches base64 leak" 1 'vector: base64'

if grep -q 'glob: "{\*\.md,\*\*/\*\.md}"' "$ROOT/lefthook.yml" \
  && grep -q 'exclude: "reference/\*\*"' "$ROOT/lefthook.yml"; then ok
else bad "lefthook.yml missing root .md glob or reference/** exclude"; fi

if [ -x "${T1BIN}/gitleaks" ]; then
  new_repo; stage docs/clean.md $'# Clean\n\nAll good.'
  run_sut "${T1BIN}/gitleaks" git --staged --no-banner --redact
  expect "gitleaks passes clean staged diff" 0
  new_repo
  fk="ghp_"; fk+="1234567890abcdefghij1234567890abcdef"
  stage docs/leak.txt "token = \"${fk}\""
  run_sut "${T1BIN}/gitleaks" git --staged --no-banner --redact
  expect "gitleaks blocks staged fake token" 1 'leaks found'
  new_repo
  pk="-----BEGIN RSA "; pk+="PRIVATE KEY-----"
  pe="-----END RSA "; pe+="PRIVATE KEY-----"
  pb="MIIEowIBAAKCAQEA0Z3VS5JJcds3xfn/ygWyF8PbnGy0AHB7Mhgw3cM1l9b8w1yN"
  stage docs/ml.pem "$(printf '%s\n%s\n%s\n%s' "$pk" "$pb" "$pb" "$pe")"
  run_sut "${T1BIN}/gitleaks" git --staged --no-banner --redact
  expect "gitleaks blocks multiline key block" 1 'leaks found'
fi
if [ -x "${T1BIN}/vale" ] && [ -r "${T1DIR}/vale/vale.ini" ]; then
  new_repo; stage docs/bad.md $'# Title\n\nUse e.g. here!'
  run_sut "${T1BIN}/vale" --config "${T1DIR}/vale/vale.ini" docs/bad.md
  expect "vale blocks Google style errors" 1 'Google\.'
fi
if [ -x "${T1BIN}/markdownlint-cli2" ] \
  && [ -r "${T1DIR}/markdownlint/config.json" ]; then
  new_repo; stage docs/bad.md '#NoSpace'
  run_sut "${T1BIN}/markdownlint-cli2" \
    --config "${T1DIR}/markdownlint/config.json" docs/bad.md
  expect "markdownlint blocks MD018 error" 1 'MD018'
fi
if [ -x "${T1BIN}/lychee" ]; then
  new_repo; stage docs/bad.md $'# Links\n\n[x](./missing-file.md)'
  run_sut "${T1BIN}/lychee" --offline --timeout 5 --max-retries 1 \
    --no-progress docs/bad.md
  expect "lychee blocks broken local link" 2 'File not found'
fi

printf 'test-privacy-encoding: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
