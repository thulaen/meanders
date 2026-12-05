#!/usr/bin/env bash
# Spike 1 (B0.5-09): Verify Amazon Corretto 25 preview and Gradle 9.x on
# /srv/data with zero caches written to OS SSD ($HOME/.gradle or /tmp).
# REQ: REQ-33-001
# REQ: REQ-33-002
set -euo pipefail
export LC_ALL=C.UTF-8

WORK_DIR="" TMP_REPORT="" DRY_RUN=0 FORMAT="text" REPORT_PATH="" ENV_SET=0
[ -n "${SPIKE_ENV_FILE:-}" ] && ENV_SET=1
ENV_FILE="${SPIKE_ENV_FILE-/srv/data/meanders/tools/env.sh}"
JAVA_BIN="${SPIKE_JAVA_BIN:-java}" GRADLE_BIN="${SPIKE_GRADLE_BIN:-gradle}"
JAVA_VER="" GRADLE_VER="" DATA_ROOT="" CANON_ROOT="" HOME_GRADLE=""
OUT_VENDOR="" OUT_SPEC="" OUT_RUNTIME="" OUT_SPECIES="" OUT_LANES=""
OUT_DOT="" OUT_DIFF="" OUT_STRUCT_SUM="" OUT_VTHREAD="" OUT_TMPDIR=""
OUT_JAVA_PASS="" SNAP_BEFORE="" ELAPSED_MS=0 OS_SSD_CLEAN="skipped"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  printf 'Usage: corretto25-spike.sh [--dry-run] [--format text|json|markdown]'
  printf ' [--report <path>] [-h|--help]\n'
}

cleanup() {
  [ -n "$WORK_DIR" ] && [ -d "$WORK_DIR" ] && rm -rf -- "$WORK_DIR"
  [ -n "$TMP_REPORT" ] && [ -f "$TMP_REPORT" ] && rm -f -- "$TMP_REPORT"
  return 0
}
trap cleanup EXIT INT TERM

now_ms() {
  local ms; ms=$(date +%s%3N 2>/dev/null || true)
  [[ "$ms" =~ ^[0-9]+$ ]] && echo "$ms" || printf '%s000\n' "$(date +%s)"
}

json_esc() {
  local s=$1
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/ }
  s=${s//$'\r'/}; s=${s//$'\t'/ }; printf '%s' "$s"
}

strip_slash() {
  local p=$1
  while [[ "$p" == */ && "$p" != "/" ]]; do p=${p%/}; done
  printf '%s' "$p"
}

no_symlink_ancestors() {
  local p; p=$(strip_slash "$1")
  while [ -n "$p" ] && [ "$p" != "/" ] && [ "$p" != "." ]; do
    [ ! -L "$p" ] || die "Symlink in path not allowed: ${1}"
    p=$(dirname -- "$p")
  done
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      --format)
        [ $# -ge 2 ] || { echo "Missing value for --format" >&2; exit 2; }
        FORMAT="$2"; shift 2 ;;
      --report)
        [ $# -ge 2 ] && [ -n "$2" ] || {
          echo "Missing value for --report" >&2; exit 2
        }
        REPORT_PATH="$2"; shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) printf 'ERROR: unknown option: %s\n' "$1" >&2; exit 2 ;;
    esac
  done
  case "$FORMAT" in
    text|json|markdown) ;;
    *) printf 'ERROR: invalid format: %s\n' "$FORMAT" >&2; exit 2 ;;
  esac
  if [ -n "$REPORT_PATH" ]; then
    [[ "$REPORT_PATH" != -* ]] || die "Report starts with '-': $REPORT_PATH"
    [[ "$REPORT_PATH" != */ ]] || die "Report ends with '/': $REPORT_PATH"
    [[ "$REPORT_PATH" != *..* ]] || die "Report has '..': $REPORT_PATH"
    no_symlink_ancestors "$REPORT_PATH"
    [ ! -d "$REPORT_PATH" ] || die "Report path is directory: $REPORT_PATH"
  fi
}

load_env() {
  local ef
  if [ -n "$ENV_FILE" ]; then
    ef=$(strip_slash "$ENV_FILE")
    if [ -e "$ef" ] || [ -L "$ef" ]; then
      no_symlink_ancestors "$ef"
      [ -f "$ef" ] || die "Env path is not a regular file: $ef"
      # shellcheck disable=SC1090
      source "$ef"
    elif [ "$ENV_SET" -eq 1 ]; then
      die "Env file not found: $ef"
    fi
  fi
  DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data}"
  if [ -n "${SPIKE_HOME_GRADLE_DIR:-}" ]; then
    HOME_GRADLE="$SPIKE_HOME_GRADLE_DIR"
  else
    [ -n "${HOME:-}" ] || die "HOME is unset"; HOME_GRADLE="${HOME}/.gradle"
  fi
}

check_safe_path() {
  local label=$1 raw=$2 clean
  [ -n "$raw" ] || die "${label} is unset or empty"
  [[ "$raw" == /* ]] || die "${label} must be an absolute path: ${raw}"
  [[ "$raw" != *..* ]] || die "${label} must not contain '..': ${raw}"
  [[ "$raw" != *//* ]] || die "${label} must not contain '//': ${raw}"
  clean=$(strip_slash "$raw")
  no_symlink_ancestors "$clean"
}

verify_cache_paths() {
  local allow allow_c var val canon
  allow="${MEANDERS_ALLOWED_PREFIX:-/srv/data}"
  check_safe_path "MEANDERS_ALLOWED_PREFIX" "$allow"
  allow_c=$(realpath -m -- "$allow")
  [ -n "$allow_c" ] && [ "$allow_c" != "/" ] \
    || die "Allowed prefix cannot resolve to '/'"
  check_safe_path "MEANDERS_DATA_ROOT" "$DATA_ROOT"
  CANON_ROOT=$(realpath -m -- "$DATA_ROOT")
  [ -n "$CANON_ROOT" ] && [ "$CANON_ROOT" != "/" ] \
    || die "MEANDERS_DATA_ROOT cannot resolve to '/': ${DATA_ROOT}"
  [[ "$CANON_ROOT" == "$allow_c" || "$CANON_ROOT" == "${allow_c}/"* ]] \
    || die "MEANDERS_DATA_ROOT (${CANON_ROOT}) is outside ${allow_c}"
  for var in GRADLE_USER_HOME TMPDIR XDG_CACHE_HOME; do
    val="${!var:-}"
    check_safe_path "$var" "$val"
    canon=$(realpath -m -- "$val")
    [[ "$canon" == "${CANON_ROOT}/"* ]] \
      || die "${var} (${canon}) is outside ${CANON_ROOT}"
  done
}

check_java_version() {
  command -v "$JAVA_BIN" >/dev/null 2>&1 || die "Java not found: ${JAVA_BIN}"
  local out; out=$("$JAVA_BIN" -version 2>&1) || die "java -version failed"
  printf '%s\n' "$out" | grep -q 'Corretto' \
    || die "Java runtime is not Amazon Corretto: ${out}"
  printf '%s\n' "$out" | grep -qE 'version "25(\.|")' \
    || die "Java version is not 25 LTS: ${out}"
  JAVA_VER=$(printf '%s\n' "$out" | grep 'Corretto' | head -n 1)
}

check_gradle_version() {
  command -v "$GRADLE_BIN" >/dev/null 2>&1 \
    || die "Gradle not found: ${GRADLE_BIN}"
  local out gopts
  gopts="${GRADLE_OPTS:+$GRADLE_OPTS }-Djava.io.tmpdir=${TMPDIR}"
  out=$(env GRADLE_USER_HOME="$GRADLE_USER_HOME" GRADLE_OPTS="$gopts" \
    "$GRADLE_BIN" -v 2>&1) || die "gradle -v failed"
  printf '%s\n' "$out" | grep -qE '^Gradle 9\.[0-9]+' \
    || die "Gradle version is not 9.x: ${out}"
  GRADLE_VER=$(printf '%s\n' "$out" | grep -E '^Gradle 9\.' | head -n 1)
}

snapshot_home_gradle() {
  if [ ! -e "$HOME_GRADLE" ] && [ ! -L "$HOME_GRADLE" ]; then
    echo "ABSENT"; return 0; fi
  find -H "$HOME_GRADLE" -printf '%P\t%y\t%s\t%T@\n' | LC_ALL=C sort
}

write_gradle_project() {
  local dir=$1
  mkdir -p "${dir}/src/main/java/org/meanders/spike"
  printf "rootProject.name = 'corretto25-spike'\n" > "${dir}/settings.gradle"
  printf 'org.gradle.daemon=false\norg.gradle.java.installations.' \
    > "${dir}/gradle.properties"
  printf 'auto-download=false\n' >> "${dir}/gradle.properties"
  cat > "${dir}/build.gradle" <<'EOF'
plugins { id 'java' }
java { toolchain { languageVersion = JavaLanguageVersion.of(25)
  vendor = JvmVendorSpec.AMAZON } }
tasks.withType(JavaCompile).configureEach {
  options.compilerArgs += ['--enable-preview',
    '--add-modules', 'jdk.incubator.vector'] }
tasks.register('runSpike', JavaExec) {
  dependsOn tasks.named('classes')
  classpath = sourceSets.main.runtimeClasspath
  mainClass = 'org.meanders.spike.Corretto25Spike'
  jvmArgs = ['--enable-preview', '--add-modules', 'jdk.incubator.vector',
    "-Djava.io.tmpdir=${System.getenv('TMPDIR')}"] }
EOF
}

write_java_head() {
  cat > "$1" <<'EOF'
package org.meanders.spike;
import java.nio.file.Path;
import java.util.concurrent.StructuredTaskScope;
import java.util.concurrent.StructuredTaskScope.*;
import java.util.concurrent.atomic.*;
import jdk.incubator.vector.*;
public final class Corretto25Spike {
  static final VectorSpecies<Double> SP = DoubleVector.SPECIES_PREFERRED;
  public static void main(String[] args) throws Exception {
    String vd = System.getProperty("java.vendor", ""),
      vv = System.getProperty("java.vendor.version", ""),
      sp = System.getProperty("java.specification.version", ""),
      vr = Runtime.version().toString();
    if (!vd.contains("Amazon") || !vv.contains("Corretto")
        || !"25".equals(sp) || Runtime.version().feature() != 25)
      throw new AssertionError("Bad JDK: " + vd + " " + vv);
    Path tmp = Path.of(System.getProperty("java.io.tmpdir", "")).normalize();
    String et = System.getenv("TMPDIR");
    if (et == null || !tmp.startsWith(Path.of(et).normalize()))
      throw new AssertionError("Bad java.io.tmpdir: " + tmp);
    double[] a = {1.5, -2.0, 3.25, 4.0, 0.5, -1.25, 2.75, 6.0,
      -0.5, 1.0, 2.5, -3.0, 4.5, 0.25, -1.5, 3.0, 2.0};
    double[] b = {2.0, 3.5, -1.0, 0.25, 4.0, 2.0, -0.5, 1.5,
      6.0, -2.5, 1.0, 0.5, -1.0, 4.0, 2.0, -0.25, 1.5};
    double sd = dotSimd(a, b), df = Math.abs(sd - dotScalar(a, b));
    if (!(df <= 1e-9) || !(Math.abs(sd + 7.875) <= 1e-9))
      throw new AssertionError("Vector mismatch: " + sd + " d=" + df);
    int st = runStructured(); boolean vt = runVirtualThread();
    if (st != 42 || !vt) throw new AssertionError("Concurrency failed");
    System.out.printf("SPIKE_VENDOR=%s%nSPIKE_SPEC_VERSION=%s%n"
      + "SPIKE_RUNTIME_VERSION=%s%nSPIKE_JAVA_TMPDIR=%s%n"
      + "SPIKE_VECTOR_SPECIES=%s%nSPIKE_VECTOR_LANES=%d%n"
      + "SPIKE_VECTOR_DOT=%s%nSPIKE_VECTOR_DIFF=%s%n"
      + "SPIKE_STRUCTURED_SUM=%d%nSPIKE_VTHREAD_OK=%s%nSPIKE_JAVA_PASS=true%n",
      vd, sp, vr, tmp, SP, SP.length(), sd, df, st, vt);
  }
EOF
}

write_java_tail() {
  cat >> "$1" <<'EOF'
  static double dotSimd(double[] a, double[] b) {
    int i = 0, bound = SP.loopBound(a.length);
    DoubleVector acc = DoubleVector.zero(SP);
    for (; i < bound; i += SP.length())
      acc = DoubleVector.fromArray(SP, a, i)
        .fma(DoubleVector.fromArray(SP, b, i), acc);
    double s = acc.reduceLanes(VectorOperators.ADD);
    for (; i < a.length; i++) s += a[i] * b[i];
    return s;
  }
  static double dotScalar(double[] a, double[] b) {
    double s = 0.0;
    for (int i = 0; i < a.length; i++) s += a[i] * b[i];
    return s;
  }
  static int runStructured() throws Exception {
    try (var sc = StructuredTaskScope.open(
        Joiner.<Integer>allSuccessfulOrThrow())) {
      Subtask<Integer> t1 = sc.fork(() -> {
        if (!Thread.currentThread().isVirtual()) throw new AssertionError();
        return 20;
      });
      Subtask<Integer> t2 = sc.fork(() -> 22);
      var list = sc.join().map(Subtask::get).toList();
      return t1.get() + t2.get() + (list.size() == 2 ? 0 : -100);
    }
  }
  static boolean runVirtualThread() throws Exception {
    var iv = new AtomicBoolean(false); var nm = new AtomicReference<>("");
    Thread t = Thread.ofVirtual().name("spike-vt").start(() -> {
      iv.set(Thread.currentThread().isVirtual());
      nm.set(Thread.currentThread().getName());
    });
    t.join(); return iv.get() && "spike-vt".equals(nm.get());
  }
}
EOF
}

extract_marker() { printf '%s\n' "$1" | sed -n "s/^${2}=//p" | tail -n 1; }

check_num_bound() {
  awk -v v="$1" -v m="$2" 'BEGIN {
    if (m == "diff") {
      if (v !~ /^[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?$/) exit 1
      exit !((v + 0) <= 1e-9)
    }
    if (v !~ /^-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?$/) exit 1
    d = (v + 0) + 7.875; if (d < 0) d = -d; exit !(d <= 1e-9)
  }'
}

verify_java_markers() {
  local raw=$1 tmp_c
  OUT_VENDOR=$(extract_marker "$raw" "SPIKE_VENDOR")
  OUT_SPEC=$(extract_marker "$raw" "SPIKE_SPEC_VERSION")
  OUT_RUNTIME=$(extract_marker "$raw" "SPIKE_RUNTIME_VERSION")
  OUT_TMPDIR=$(extract_marker "$raw" "SPIKE_JAVA_TMPDIR")
  OUT_SPECIES=$(extract_marker "$raw" "SPIKE_VECTOR_SPECIES")
  OUT_LANES=$(extract_marker "$raw" "SPIKE_VECTOR_LANES")
  OUT_DOT=$(extract_marker "$raw" "SPIKE_VECTOR_DOT")
  OUT_DIFF=$(extract_marker "$raw" "SPIKE_VECTOR_DIFF")
  OUT_STRUCT_SUM=$(extract_marker "$raw" "SPIKE_STRUCTURED_SUM")
  OUT_VTHREAD=$(extract_marker "$raw" "SPIKE_VTHREAD_OK")
  OUT_JAVA_PASS=$(extract_marker "$raw" "SPIKE_JAVA_PASS")
  [ "$OUT_JAVA_PASS" = "true" ] || die "Java spike did not report PASS"
  [ "$OUT_SPEC" = "25" ] || die "Unexpected java spec version: ${OUT_SPEC}"
  printf '%s\n' "$OUT_RUNTIME" | grep -qE '^25([.+]|$)' \
    || die "Unexpected java runtime version: ${OUT_RUNTIME}"
  printf '%s\n' "$OUT_VENDOR" | grep -q 'Amazon' || die "Bad vendor"
  check_safe_path "SPIKE_JAVA_TMPDIR" "$OUT_TMPDIR"
  tmp_c=$(realpath -m -- "$OUT_TMPDIR")
  [[ "$tmp_c" == "${CANON_ROOT}/"* ]] || die "tmpdir outside root: $tmp_c"
  [ -n "$OUT_SPECIES" ] || die "Missing Vector API species"
  case "$OUT_LANES" in *[!0-9]*|""|0) die "Invalid lanes: ${OUT_LANES}" ;; esac
  check_num_bound "$OUT_DOT" "dot" || die "Unexpected Vector dot: ${OUT_DOT}"
  check_num_bound "$OUT_DIFF" "diff" || die "Vector diff > 1e-9: ${OUT_DIFF}"
  [ "$OUT_STRUCT_SUM" = "42" ] || die "Bad StructuredTaskScope: $OUT_STRUCT_SUM"
  [ "$OUT_VTHREAD" = "true" ] || die "Virtual thread check failed"
}

run_gradle_spike() {
  local after out rc=0 src_file gopts
  mkdir -p "$TMPDIR" "$GRADLE_USER_HOME" "$XDG_CACHE_HOME"
  WORK_DIR=$(mktemp -d "${TMPDIR}/corretto25-spike.XXXXXX")
  write_gradle_project "$WORK_DIR"
  src_file="${WORK_DIR}/src/main/java/org/meanders/spike/Corretto25Spike.java"
  write_java_head "$src_file"; write_java_tail "$src_file"
  gopts="${GRADLE_OPTS:+$GRADLE_OPTS }-Djava.io.tmpdir=${TMPDIR}"
  out=$(env GRADLE_USER_HOME="$GRADLE_USER_HOME" GRADLE_OPTS="$gopts" \
    TMPDIR="$TMPDIR" "$GRADLE_BIN" --no-daemon --offline --console=plain -q \
    -g "$GRADLE_USER_HOME" -p "$WORK_DIR" runSpike 2>&1) || rc=$?
  after=$(snapshot_home_gradle)
  [ "$SNAP_BEFORE" = "$after" ] \
    || die "OS-SSD cache dirtied in ${HOME_GRADLE} during Gradle run"
  OS_SSD_CLEAN="true"
  [ "$rc" -eq 0 ] || die "Gradle runSpike failed (rc=${rc}): ${out}"
  verify_java_markers "$out"
}

render_json() {
  printf '{"status":"PASS","mode":"%s","java_version":"%s",' \
    "$1" "$(json_esc "$JAVA_VER")"
  printf '"gradle_version":"%s","vendor":"%s","spec_version":"%s",' \
    "$(json_esc "$GRADLE_VER")" "$(json_esc "$OUT_VENDOR")" \
    "$(json_esc "$OUT_SPEC")"
  printf '"runtime_version":"%s","java_tmpdir":"%s","vector_species":"%s",' \
    "$(json_esc "$OUT_RUNTIME")" "$(json_esc "$OUT_TMPDIR")" \
    "$(json_esc "$OUT_SPECIES")"
  printf '"vector_lanes":"%s","vector_dot":"%s","vector_diff":"%s",' \
    "$(json_esc "$OUT_LANES")" "$(json_esc "$OUT_DOT")" \
    "$(json_esc "$OUT_DIFF")"
  printf '"structured_sum":"%s","vthread_ok":"%s",' \
    "$(json_esc "$OUT_STRUCT_SUM")" "$(json_esc "$OUT_VTHREAD")"
  printf '"os_ssd_clean":%s,"elapsed_ms":%s}\n' "$2" "$ELAPSED_MS"
}

render_summary() {
  local mode="live" ssd_json="null"
  [ "$DRY_RUN" -eq 1 ] && mode="dry-run"
  [ "$OS_SSD_CLEAN" = "true" ] && ssd_json="true"
  case "$FORMAT" in
    json) render_json "$mode" "$ssd_json" ;;
    markdown)
      printf '| Metric | Value |\n|---|---|\n| Status | PASS (%s) |\n' "$mode"
      printf "| Corretto 25 | \`%s\` |\n| Gradle 9.x | \`%s\` |\n" \
        "$JAVA_VER" "$GRADLE_VER"
      printf "| Java tmpdir | \`%s\` |\n" "$OUT_TMPDIR"
      printf "| Vector API | \`%s\` (%s lanes, diff \`%s\`) |\n" \
        "$OUT_SPECIES" "$OUT_LANES" "$OUT_DIFF"
      printf "| StructuredTaskScope | sum=\`%s\` |\n" "$OUT_STRUCT_SUM"
      printf "| Virtual Threads | \`%s\` |\n| OS SSD Clean | \`%s\` |\n" \
        "$OUT_VTHREAD" "$OS_SSD_CLEAN"
      printf "| Elapsed (ms) | \`%s\` |\n" "$ELAPSED_MS" ;;
    text)
      printf 'status=PASS mode=%s\njava=%s\ngradle=%s\njava_tmpdir=%s\n' \
        "$mode" "$JAVA_VER" "$GRADLE_VER" "$OUT_TMPDIR"
      printf 'vector_species=%s lanes=%s dot=%s diff=%s\n' \
        "$OUT_SPECIES" "$OUT_LANES" "$OUT_DOT" "$OUT_DIFF"
      printf 'structured_sum=%s vthread_ok=%s\n' \
        "$OUT_STRUCT_SUM" "$OUT_VTHREAD"
      printf 'os_ssd_clean=%s elapsed_ms=%s\n' "$OS_SSD_CLEAN" "$ELAPSED_MS" ;;
  esac
}

write_report_file() {
  local target=$1 content=$2 rdir
  [ -n "$target" ] || return 0
  rdir=$(dirname -- "$target"); no_symlink_ancestors "$target"
  mkdir -p -- "$rdir"; TMP_REPORT=$(mktemp "${rdir}/.spike-report.XXXXXX")
  printf '%s\n' "$content" > "$TMP_REPORT"; chmod 0644 "$TMP_REPORT"
  mv -fT -- "$TMP_REPORT" "$target"; TMP_REPORT=""
}

main() {
  local start_ms end_ms summary
  parse_args "$@"; start_ms=$(now_ms); load_env; verify_cache_paths
  SNAP_BEFORE=$(snapshot_home_gradle)
  check_java_version; check_gradle_version
  [ "$DRY_RUN" -eq 1 ] || run_gradle_spike
  end_ms=$(now_ms); ELAPSED_MS=$((end_ms - start_ms))
  summary=$(render_summary); printf '%s\n' "$summary"
  write_report_file "$REPORT_PATH" "$summary"
}

main "$@"
