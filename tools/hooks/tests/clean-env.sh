# Sourced by hook test entry points only (ADR-0106), never by production
# hooks. Starts the test from a clean git and MEANDERS environment so a
# caller's hidden settings cannot change what a suite tests.
# REQ: REQ-23-097
# REQ: REQ-23-099
# REQ: REQ-23-100
te_default_tmp() {
  local sdir top
  sdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  if [ -d "$sdir/../../../tools/hooks" ]; then
    top=$(cd "$sdir/../../.." && pwd)
    printf '%s' "$(cd "$top/.." && pwd)/tmp"
  else
    printf '%s' "$sdir"
  fi
}
te_clean_env() {
  local v IFS=$'\n'
  for v in $(compgen -v); do
    case "$v" in
      MEANDERS_DELL_HEAVY_LOCK_HELD) ;;
      GIT_*|MEANDERS_*) unset "$v" ;;
    esac
  done
  export GIT_CEILING_DIRECTORIES="${TMPDIR:-$(te_default_tmp)}"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_TEMPLATE_DIR=
}
te_allowed_tmp() {
  local r_tmp=$1 cb_src="" cb_tmp=""
  case "$r_tmp" in
    /srv/data/*|/run/meanders/*) return 0 ;;
  esac
  if [ -n "${CODEBUILD_SRC_DIR:-}" ]; then
    case "$CODEBUILD_SRC_DIR" in /*) ;; *) return 1 ;; esac
    cb_src=$(realpath -m -- "$CODEBUILD_SRC_DIR" 2>/dev/null) || return 1
    case "$cb_src" in /codebuild/*) ;; *) return 1 ;; esac
    cb_tmp="${cb_src}/.meanders-tmp"
    case "$r_tmp" in
      "$cb_tmp"|"$cb_tmp"/*) return 0 ;;
    esac
  fi
  return 1
}
te_check_temp_root() {
  local check_dir=0 dir="" r_tmp="" r_dir=""
  if [ "$#" -ge 1 ]; then check_dir=1; dir=$1; fi
  if [ -z "${TMPDIR:-}" ]; then
    echo "clean-env: refusing fixture: TMPDIR is unset or empty" >&2
    return 2
  fi
  case "$TMPDIR" in
    /*) ;;
    *) echo "clean-env: refusing fixture: TMPDIR must be absolute" >&2
       return 2 ;;
  esac
  r_tmp=$(realpath -m -- "$TMPDIR" 2>/dev/null) || {
    echo "clean-env: refusing fixture: cannot resolve TMPDIR" >&2
    return 2
  }
  if ! te_allowed_tmp "$r_tmp"; then
    echo "clean-env: refusing fixture: TMPDIR outside allowed root" >&2
    return 2
  fi
  if [ "$check_dir" -eq 1 ]; then
    if [ -z "$dir" ]; then
      echo "clean-env: refusing fixture: working dir is empty" >&2
      return 2
    fi
    r_dir=$(realpath -m -- "$dir" 2>/dev/null) || {
      echo "clean-env: refusing fixture: cannot resolve working dir" >&2
      return 2
    }
    case "$r_dir" in
      "$r_tmp"|"$r_tmp"/*) ;;
      *) echo "clean-env: refusing fixture: working dir outside TMPDIR" >&2
         return 2 ;;
    esac
  fi
  return 0
}
te_set_fixture_env() {
  local dir=${1-}
  te_check_temp_root "$dir" || return 2
  mkdir -p "$dir/.config" || return 2
  export HOME="$dir" XDG_CONFIG_HOME="$dir/.config"
  export GIT_CEILING_DIRECTORIES="$dir"
}
te_clean_env
