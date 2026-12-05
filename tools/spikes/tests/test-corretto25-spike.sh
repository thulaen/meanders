#!/usr/bin/env bash
# Unit and edge-case tests for tools/spikes/corretto25-spike.sh (B0.5-09).
# REQ: REQ-33-001
# REQ: REQ-33-002
set -euo pipefail
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd -P)
SCRIPT=$(cd "${HERE}/.." && pwd -P)/corretto25-spike.sh
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-c25-spike.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
cd "$WORK"

PASS=0 FAIL=0
DATA="${WORK}/data"
MOCK_BIN="${WORK}/bin"
mkdir -p "${DATA}/gradle" "${DATA}/tmp" "${DATA}/cache" "$MOCK_BIN"
mkdir -p "${WORK}/outside/gradle" "${WORK}/outside/tmp" "${WORK}/outside/cache"

ok() { PASS=$((PASS + 1)); }
bad() { printf 'FAIL: %s\n' "$*" >&2; FAIL=$((FAIL + 1)); }

assert_pass() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then ok; else bad "$name (expected pass)"; fi
}

assert_fail() {
  local name=$1 pat=$2; shift 2
  local out="" rc=0
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq 0 ]; then
    bad "$name (expected fail, got 0)"
  elif [ -n "$pat" ] && ! printf '%s\n' "$out" | grep -qE "$pat"; then
    bad "$name (missing '$pat' in: $out)"
  else
    ok
  fi
}

assert_eq() {
  local name=$1 got=$2 want=$3
  if [ "$got" = "$want" ]; then ok
  else bad "$name (got='$got' want='$want')"; fi
}

write_mock_java() {
  local p=$1 mode=${2:-ok}
  cat > "$p" <<EOF
#!/usr/bin/env bash
case "${mode}" in
  ok)
    echo 'openjdk version "25.0.5.1" 2026-11-17 LTS' >&2
    echo 'OpenJDK Runtime Environment Corretto-25.0.5.1.2' >&2 ;;
  quote)
    echo 'openjdk version "25.0.5.1" 2026-11-17 LTS' >&2
    printf 'Corretto "25.0.5.1"\tLTS\n' >&2 ;;
  temurin)
    echo 'openjdk version "25.0.1" 2026-01-01 LTS' >&2
    echo 'OpenJDK Runtime Environment Temurin-25.0.1' >&2 ;;
  java21)
    echo 'openjdk version "21.0.5" 2025-10-15 LTS' >&2
    echo 'OpenJDK Runtime Environment Corretto-21.0.5' >&2 ;;
  java250)
    echo 'openjdk version "250.0.1" 2035-01-01' >&2
    echo 'OpenJDK Runtime Environment Corretto-250.0.1' >&2 ;;
  fail) exit 1 ;;
esac
EOF
  chmod +x "$p"
}

write_mock_gradle() {
  local p=$1 mode=${2:-ok} dirty=${3:-}
  cat > "$p" <<EOF
#!/usr/bin/env bash
[ -n "${dirty}" ] && printf 'dirty\n' >> "${dirty}"
if [ "\${1:-}" = "-v" ]; then
  [ "${mode}" = "v8" ] && { echo "Gradle 8.14.2"; exit 0; }
  [ "${mode}" = "vfail" ] && exit 1; echo "Gradle 9.9.3"; exit 0
fi
[ -n "\${MOCK_LOG:-}" ] && printf '%s\n%s\n' "\$*" "\${GRADLE_OPTS:-}" \
  > "\$MOCK_LOG"
pdir=""; while [ \$# -gt 0 ]; do
  [ "\$1" = "-p" ] && { pdir="\$2"; shift 2; continue; }; shift
done
if [ -n "\${MOCK_CAPTURE:-}" ] && [ -n "\$pdir" ]; then
  cp "\${pdir}/build.gradle" "\${MOCK_CAPTURE}.build"
  cp "\${pdir}/gradle.properties" "\${MOCK_CAPTURE}.props"
  cp "\${pdir}/src/main/java/org/meanders/spike/Corretto25Spike.java" \
    "\${MOCK_CAPTURE}.java"
fi
[ "${mode}" = "runfail" ] && { echo "compile boom" >&2; exit 1; }
v="Amazon.com Inc." s="25" rt="25.0.5.1+2-LTS" td="${DATA}/tmp"
sp="Species[double, 4]" ln="4" dt="-7.875" df="0.0" st="42" vt="true" ok="true"
case "${mode}" in
  nopass) ok="false" ;; badspec) s="21" ;; badrt) rt="21.0.1" ;;
  badvendor) v="Oracle" ;; badtmp) td="${WORK}/outside/tmp" ;;
  nospecies) sp="" ;; badlanes) ln="0" ;; baddot) dt="0.0" ;;
  baddiff) df="1.1E-9" ;; eqdiff) df="1.0E-9" ;; tinydiff) df="1.0E-100" ;;
  badstruct) st="41" ;; badvt) vt="false" ;;
esac
printf 'SPIKE_VENDOR=%s\nSPIKE_SPEC_VERSION=%s\n' "\$v" "\$s"
printf 'SPIKE_RUNTIME_VERSION=%s\nSPIKE_JAVA_TMPDIR=%s\n' "\$rt" "\$td"
printf 'SPIKE_VECTOR_SPECIES=%s\nSPIKE_VECTOR_LANES=%s\n' "\$sp" "\$ln"
printf 'SPIKE_VECTOR_DOT=%s\nSPIKE_VECTOR_DIFF=%s\n' "\$dt" "\$df"
printf 'SPIKE_STRUCTURED_SUM=%s\nSPIKE_VTHREAD_OK=%s\n' "\$st" "\$vt"
printf 'SPIKE_JAVA_PASS=%s\n' "\$ok"
[ "${mode}" = "failafter" ] && exit 1; exit 0
EOF
  chmod +x "$p"
}

run_spike() {
  env SPIKE_ENV_FILE="" SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-ok" \
    SPIKE_HOME_GRADLE_DIR="${WORK}/home-gradle-absent" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/gradle" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" \
    bash "$SCRIPT" "$@"
}

setup_mocks() {
  local m
  for m in ok quote temurin java21 java250 fail; do
    write_mock_java "${MOCK_BIN}/java-${m}" "$m"
  done
  for m in ok v8 vfail runfail failafter nopass badspec badrt badvendor \
    badtmp nospecies badlanes baddot baddiff eqdiff tinydiff badstruct badvt; do
    write_mock_gradle "${MOCK_BIN}/gradle-${m}" "$m"
  done
}

test_cli_args() {
  local sdir="${WORK}/symdir"
  ln -s "${WORK}/target" "${WORK}/rep-link"
  ln -s "${WORK}/outside" "$sdir"
  assert_pass "help flag" bash "$SCRIPT" --help
  assert_fail "unknown opt" "unknown option" bash "$SCRIPT" --bogus
  assert_fail "missing format" "Missing value" bash "$SCRIPT" --format
  assert_fail "invalid format" "invalid format" bash "$SCRIPT" --format xml
  assert_fail "missing report" "Missing value" bash "$SCRIPT" --report
  assert_fail "empty report" "Missing value" bash "$SCRIPT" --report ""
  assert_fail "report dash" "starts with" run_spike --dry-run \
    --report "-out.json"
  assert_fail "report slash" "ends with" run_spike --dry-run \
    --report "${WORK}/d/"
  assert_fail "report dotdot" "Report has" run_spike --dry-run \
    --report "../x"
  assert_fail "report symlink" "Symlink" run_spike --dry-run \
    --report "${WORK}/rep-link"
  assert_fail "report symparent" "Symlink" run_spike --dry-run \
    --report "${sdir}/out.json"
  assert_fail "report dir" "Report path is directory" run_spike --dry-run \
    --report "$WORK"
}

test_env_source() {
  local envf="${WORK}/env.sh" sym="${WORK}/env-link" dang="${WORK}/dang-link"
  cat > "$envf" <<EOF
export MEANDERS_DATA_ROOT="${DATA}"
export GRADLE_USER_HOME="${DATA}/gradle"
export TMPDIR="${DATA}/tmp"
export XDG_CACHE_HOME="${DATA}/cache"
EOF
  ln -s "$envf" "$sym"
  ln -s "${WORK}/nonexistent-env" "$dang"
  assert_pass "source env file" env SPIKE_ENV_FILE="$envf" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-ok" bash "$SCRIPT" --dry-run
  assert_fail "symlink env" "Symlink" env SPIKE_ENV_FILE="$sym" \
    bash "$SCRIPT" --dry-run
  assert_fail "dangling env" "Symlink" env SPIKE_ENV_FILE="$dang" \
    bash "$SCRIPT" --dry-run
  assert_fail "missing explicit env" "not found" env \
    SPIKE_ENV_FILE="${WORK}/no-such-env.sh" bash "$SCRIPT" --dry-run
  assert_fail "dir env file" "regular file" env SPIKE_ENV_FILE="$WORK" \
    bash "$SCRIPT" --dry-run
  assert_fail "unset HOME" "HOME is unset" env -u HOME \
    -u SPIKE_HOME_GRADLE_DIR SPIKE_ENV_FILE="" MEANDERS_DATA_ROOT="$DATA" \
    GRADLE_USER_HOME="${DATA}/gradle" TMPDIR="${DATA}/tmp" \
    XDG_CACHE_HOME="${DATA}/cache" bash "$SCRIPT" --dry-run
}

test_cache_paths() {
  local os_d; os_d="/$(printf 'var')/tmp/os-ssd"
  ln -s "${WORK}/outside/gradle" "${DATA}/sym-gradle"
  assert_fail "root slash" "cannot resolve" env SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="/" bash "$SCRIPT" --dry-run
  assert_fail "os-ssd data root" "outside" env SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="$os_d" GRADLE_USER_HOME="${os_d}/g" \
    TMPDIR="${os_d}/t" XDG_CACHE_HOME="${os_d}/c" bash "$SCRIPT" --dry-run
  assert_fail "rel path" "absolute path" env SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="rel/g" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" \
    bash "$SCRIPT" --dry-run
  assert_fail "dotdot path" "\.\." env SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/../outside" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" \
    bash "$SCRIPT" --dry-run
  assert_fail "doubleslash" "//" env SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}//gradle" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" \
    bash "$SCRIPT" --dry-run
  assert_fail "symlink cache" "Symlink" env SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/sym-gradle" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" \
    bash "$SCRIPT" --dry-run
  assert_fail "trailing-slash sym" "Symlink" env SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/sym-gradle/" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" \
    bash "$SCRIPT" --dry-run
  assert_fail "outside gradle" "outside" env SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${WORK}/outside/gradle" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" \
    bash "$SCRIPT" --dry-run
  assert_fail "outside tmpdir" "outside" env SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/gradle" \
    TMPDIR="${WORK}/outside/tmp" XDG_CACHE_HOME="${DATA}/cache" \
    bash "$SCRIPT" --dry-run
  assert_fail "unset xdg" "unset" env -u XDG_CACHE_HOME SPIKE_ENV_FILE="" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/gradle" \
    TMPDIR="${DATA}/tmp" bash "$SCRIPT" --dry-run
}

test_versions() {
  local base_env=(SPIKE_ENV_FILE="" MEANDERS_DATA_ROOT="$DATA"
    GRADLE_USER_HOME="${DATA}/gradle" TMPDIR="${DATA}/tmp"
    XDG_CACHE_HOME="${DATA}/cache")
  assert_fail "missing java" "not found" env "${base_env[@]}" \
    SPIKE_JAVA_BIN="${WORK}/no-java" SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-ok" \
    bash "$SCRIPT" --dry-run
  assert_fail "java fail" "java -version failed" env "${base_env[@]}" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-fail" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-ok" bash "$SCRIPT" --dry-run
  assert_fail "temurin" "not Amazon Corretto" env "${base_env[@]}" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-temurin" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-ok" bash "$SCRIPT" --dry-run
  assert_fail "java 21" "not 25 LTS" env "${base_env[@]}" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-java21" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-ok" bash "$SCRIPT" --dry-run
  assert_fail "java 250" "not 25 LTS" env "${base_env[@]}" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-java250" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-ok" bash "$SCRIPT" --dry-run
  assert_fail "missing gradle" "not found" env "${base_env[@]}" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
    SPIKE_GRADLE_BIN="${WORK}/no-gradle" bash "$SCRIPT" --dry-run
  assert_fail "gradle fail" "gradle -v failed" env "${base_env[@]}" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-vfail" bash "$SCRIPT" --dry-run
  assert_fail "gradle 8" "not 9.x" env "${base_env[@]}" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-v8" bash "$SCRIPT" --dry-run
}

test_execution_and_markers() {
  local log="${WORK}/gargs.log" cap="${WORK}/cap" out left m
  out=$(MOCK_LOG="$log" MOCK_CAPTURE="$cap" run_spike --format text)
  assert_pass "text PASS" grep -q '^status=PASS mode=live$' <<< "$out"
  assert_pass "text tmpdir" grep -q "^java_tmpdir=${DATA}/tmp$" <<< "$out"
  assert_pass "gradle --no-daemon" grep -q -- '--no-daemon' "$log"
  assert_pass "gradle --offline" grep -q -- '--offline' "$log"
  assert_pass "gradle java.io.tmpdir" grep -q -- \
    "-Djava.io.tmpdir=${DATA}/tmp" "$log"
  assert_pass "build preview" grep -q -- '--enable-preview' "${cap}.build"
  assert_pass "build vector" grep -q 'jdk.incubator.vector' "${cap}.build"
  assert_pass "build vendor" grep -q 'JvmVendorSpec.AMAZON' "${cap}.build"
  assert_pass "build tmpdir" grep -q 'java.io.tmpdir' "${cap}.build"
  assert_pass "props auto-dl" grep -q 'auto-download=false' "${cap}.props"
  assert_pass "java scope" grep -q 'StructuredTaskScope.open' "${cap}.java"
  assert_pass "java vector" grep -q 'DoubleVector' "${cap}.java"
  assert_pass "java vthread" grep -q 'Thread.ofVirtual()' "${cap}.java"
  left=$(find "${DATA}/tmp" -maxdepth 1 -name 'corretto25-spike.*' | wc -l)
  assert_eq "tmpdir cleaned" "$left" "0"
  for m in runfail failafter nopass badspec badrt badvendor badtmp \
    nospecies badlanes baddot baddiff badstruct badvt; do
    assert_fail "marker $m" "ERROR:" env SPIKE_ENV_FILE="" \
      SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
      SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-${m}" \
      SPIKE_HOME_GRADLE_DIR="${WORK}/home-gradle-absent" \
      MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/gradle" \
      TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" bash "$SCRIPT"
  done
  for m in eqdiff tinydiff; do
    assert_pass "valid diff $m" env SPIKE_ENV_FILE="" \
      SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
      SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-${m}" \
      SPIKE_HOME_GRADLE_DIR="${WORK}/home-gradle-absent" \
      MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/gradle" \
      TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" bash "$SCRIPT"
  done
}

test_ssd_and_reports() {
  local hg="${WORK}/hg-exist" hgt="${WORK}/hg-sym-tgt" hgl="${WORK}/hg-sym"
  mkdir -p "$hg" "$hgt"; printf 'pre\n' > "${hg}/existing"; ln -s "$hgt" "$hgl"
  assert_pass "untouched hg" env SPIKE_ENV_FILE="" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-ok" SPIKE_HOME_GRADLE_DIR="$hg" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/gradle" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" bash "$SCRIPT"
  write_mock_gradle "${MOCK_BIN}/gradle-dirty" "ok" "${hg}/newfile"
  assert_fail "dirty hg" "OS-SSD cache dirtied" env SPIKE_ENV_FILE="" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-dirty" SPIKE_HOME_GRADLE_DIR="$hg" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/gradle" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" bash "$SCRIPT"
  write_mock_gradle "${MOCK_BIN}/gradle-dirsym" "ok" "${hgt}/sneaky"
  assert_fail "dirty symlink hg" "OS-SSD cache dirtied" env SPIKE_ENV_FILE="" \
    SPIKE_JAVA_BIN="${MOCK_BIN}/java-ok" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-dirsym" SPIKE_HOME_GRADLE_DIR="$hgl" \
    MEANDERS_DATA_ROOT="$DATA" GRADLE_USER_HOME="${DATA}/gradle" \
    TMPDIR="${DATA}/tmp" XDG_CACHE_HOME="${DATA}/cache" bash "$SCRIPT"
  local repj="${WORK}/rep/out.json" repm="${WORK}/rep/out.md" dryj
  run_spike --format json --report "$repj" >/dev/null
  assert_pass "json report" jq -e \
    '.status=="PASS" and .os_ssd_clean==true and .structured_sum=="42"' "$repj"
  assert_eq "report mode 644" "$(stat -c '%a' "$repj")" "644"
  run_spike --format markdown --report "$repm" >/dev/null
  assert_pass "md report" grep -q '| Java tmpdir |' "$repm"
  dryj=$(env SPIKE_ENV_FILE="" SPIKE_JAVA_BIN="${MOCK_BIN}/java-quote" \
    SPIKE_GRADLE_BIN="${MOCK_BIN}/gradle-ok" MEANDERS_DATA_ROOT="$DATA" \
    GRADLE_USER_HOME="${DATA}/gradle" TMPDIR="${DATA}/tmp" \
    XDG_CACHE_HOME="${DATA}/cache" bash "$SCRIPT" --dry-run --format json)
  assert_pass "dry-run json" jq -e \
    '.mode=="dry-run" and .os_ssd_clean==null' <<< "$dryj"
}

setup_mocks
test_cli_args
test_env_source
test_cache_paths
test_versions
test_execution_and_markers
test_ssd_and_reports

printf 'test-corretto25-spike: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
