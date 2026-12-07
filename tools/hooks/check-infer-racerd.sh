#!/usr/bin/env bash
# Meta Infer v1.3.0 (Pulse + RacerD) hard-blocking gate (ADR-0104).
# Reads staged blobs via git show in --staged mode so unstaged edits never
# contaminate pre-commit; analyzes full backend/src/main/java in --all mode.
# Serializes local Dell runs under dell-heavy-test.lock unless already held
# or running in CI (ADR-0107).
# REQ: REQ-15-121
set -euo pipefail
export LC_ALL=C.UTF-8

die() {
  printf 'infer-racerd: %s\n' "$*" >&2
  exit 1
}

parse_mode() {
  local mode="all" seen=0
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --staged)
        [ "$seen" -eq 0 ] || { echo "usage: $0 [--staged|--all]" >&2; exit 2; }
        mode="staged"; seen=1; shift ;;
      --all)
        [ "$seen" -eq 0 ] || { echo "usage: $0 [--staged|--all]" >&2; exit 2; }
        mode="all"; seen=1; shift ;;
      *)
        echo "usage: $0 [--staged|--all]" >&2
        exit 2 ;;
    esac
  done
  printf '%s\n' "$mode"
}

is_ci_env() {
  [ "${MEANDERS_CI:-0}" = "1" ] \
    || [ "${GITHUB_ACTIONS:-false}" = "true" ] \
    || [ "${CI:-false}" = "true" ] \
    || [ "${CI:-0}" = "1" ] \
    || [ -n "${CODEBUILD_BUILD_ID:-}" ]
}

has_staged_trigger() { # NUL_LIST_FILE
  local listf=$1 f
  git diff --cached --name-only -z --diff-filter=ACMRD > "$listf" \
    || die "git diff --cached failed"
  while IFS= read -r -d '' f; do
    case "$f" in
      backend/*.java|backend/*.gradle*|backend/*.kts|backend/*.toml|\
        backend/*.properties)
        return 0 ;;
    esac
  done < "$listf"
  return 1
}

collect_staged() { # SRC_DIR FILES_TXT NUL_LIST_FILE
  local src=$1 out=$2 listf=$3 f dest
  : > "$out"
  git ls-files -z --cached -- backend/src/main/java > "$listf" \
    || die "git ls-files --cached failed"
  while IFS= read -r -d '' f; do
    case "$f" in *.java) ;; *) continue ;; esac
    dest="$src/$f"
    mkdir -p "$(dirname "$dest")"
    git show ":$f" > "$dest" || die "cannot read staged blob: $f"
    printf '%s\n' "$dest" >> "$out"
  done < "$listf"
}

collect_all() { # FILES_TXT
  local out=$1
  : > "$out"
  [ -d backend/src/main/java ] || return 0
  find backend/src/main/java -type f -name '*.java' | LC_ALL=C sort > "$out"
}

resolve_infer() {
  local def="/srv/data/meanders/tools/infer-1.3.0/bin/infer" cand
  if [ -n "${MEANDERS_INFER_BIN+x}" ]; then
    cand=$MEANDERS_INFER_BIN
    if [ -n "$cand" ] && [ -f "$cand" ] && [ -x "$cand" ]; then
      printf '%s\n' "$cand"; return 0
    fi
    die "infer binary not found (checked $cand)"
  fi
  if [ -n "${INFER_HOME:-}" ]; then
    cand="${INFER_HOME}/bin/infer"
    if [ -f "$cand" ] && [ -x "$cand" ]; then
      printf '%s\n' "$cand"; return 0
    fi
    die "infer binary not found under INFER_HOME (${INFER_HOME})"
  fi
  for cand in "$def" /opt/meanders/infer/bin/infer \
    /opt/infer-v1.3.0/bin/infer; do
    if [ -f "$cand" ] && [ -x "$cand" ]; then
      printf '%s\n' "$cand"; return 0
    fi
  done
  if cand=$(command -v infer 2>/dev/null); then
    printf '%s\n' "$cand"; return 0
  fi
  die "infer binary not found (checked $def)"
}

resolve_javac() {
  local def="/srv/data/meanders/tools/corretto-25/bin/javac"
  if [ -n "${JAVA_HOME:-}" ]; then
    if [ -x "${JAVA_HOME}/bin/javac" ]; then
      printf '%s\n' "${JAVA_HOME}/bin/javac"
      return 0
    fi
    die "javac binary not found under JAVA_HOME (${JAVA_HOME})"
  fi
  if [ -x "$def" ]; then
    printf '%s\n' "$def"
    return 0
  fi
  command -v javac 2>/dev/null || die "javac binary not found"
}

resolve_classpath() {
  local gw="" out cp
  if [ -x ./gradlew ]; then
    gw=./gradlew
  elif [ -x ./backend/gradlew ]; then
    gw=./backend/gradlew
  else
    die "missing executable ./gradlew"
  fi
  out=$("$gw" --no-daemon -p backend -q printInferCompileClasspath \
    </dev/null 2>&1) \
    || die "gradlew printInferCompileClasspath failed: $out"
  cp=$(printf '%s\n' "$out" | sed -n 's/^INFER_CLASSPATH=//p' | head -1)
  [ -n "$cp" ] || die "empty INFER_CLASSPATH from printInferCompileClasspath"
  printf '%s\n' "$cp"
}

write_opts() { # OPTS_FILE CLASSES_DIR CLASSPATH
  printf '%s\n' \
    --release 25 \
    --enable-preview \
    --add-modules=jdk.incubator.vector \
    -encoding UTF-8 \
    -proc:none \
    -d "$2" \
    -cp "$3" > "$1"
}

run_analysis() { # INFER_BIN JAVAC_BIN WORK_DIR
  local infer_bin=$1 javac_bin=$2 wdir=$3 cp
  cp=$(resolve_classpath)
  write_opts "$wdir/opts.txt" "$wdir/classes" "$cp"
  "$infer_bin" run --results-dir "$wdir/infer-out" \
    --pulse --racerd --fail-on-issue -- \
    "$javac_bin" "@$wdir/opts.txt" "@$wdir/files.txt"
}

run_with_lock() { # INFER_BIN JAVAC_BIN WORK_DIR
  local def_lock="/srv/data/meanders/locks/dell-heavy-test.lock"
  local lock_file lock_dir
  if is_ci_env || [ "${MEANDERS_DELL_HEAVY_LOCK_HELD:-0}" = "1" ]; then
    run_analysis "$@"
    return $?
  fi
  lock_file=${MEANDERS_DELL_HEAVY_LOCK:-$def_lock}
  lock_dir=$(dirname "$lock_file")
  mkdir -p "$lock_dir" || die "cannot create lock dir: $lock_dir"
  (
    flock -x 9 || die "cannot acquire lock: $lock_file"
    MEANDERS_DELL_HEAVY_LOCK_HELD=1 run_analysis "$@" 9>&-
  ) 9>"$lock_file"
}

WORK=""
cleanup_work() { [ -z "$WORK" ] || rm -rf "$WORK"; }
trap cleanup_work EXIT
trap 'cleanup_work; exit 130' INT
trap 'cleanup_work; exit 143' TERM

main() {
  local mode top tmp infer_bin javac_bin
  mode=$(parse_mode "$@")
  top=$(git rev-parse --show-toplevel 2>/dev/null) \
    || die "not inside a git repository"
  cd "$top"
  tmp=${TMPDIR:-/srv/data/meanders/tmp}
  mkdir -p "$tmp" || die "cannot create tmp dir: $tmp"
  WORK=$(mktemp -d "$tmp/infer-racerd.XXXXXX") || die "mktemp failed"
  if [ "$mode" = "staged" ]; then
    has_staged_trigger "$WORK/staged.nul" || exit 0
  fi
  mkdir -p "$WORK/src" "$WORK/classes"
  if [ "$mode" = "staged" ]; then
    collect_staged "$WORK/src" "$WORK/files.txt" "$WORK/ls.nul"
  else
    collect_all "$WORK/files.txt"
  fi
  [ -s "$WORK/files.txt" ] || exit 0
  infer_bin=$(resolve_infer)
  javac_bin=$(resolve_javac)
  if [ -z "${JAVA_HOME:-}" ]; then
    local jdir
    jdir=$(dirname "$(dirname "$javac_bin")")
    [ -d "$jdir" ] && { JAVA_HOME=$jdir; export JAVA_HOME; }
  fi
  run_with_lock "$infer_bin" "$javac_bin" "$WORK"
}

main "$@"
