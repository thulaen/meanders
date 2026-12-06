# Sourced by hook test entry points only (ADR-0106), never by production
# hooks. Starts the test from a clean git and MEANDERS environment so a
# caller's hidden settings cannot change what a suite tests.
# REQ: REQ-23-097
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
te_set_fixture_env() {
  local dir=$1
  mkdir -p "$dir/.config" || return 2
  export HOME="$dir" XDG_CONFIG_HOME="$dir/.config"
  export GIT_CEILING_DIRECTORIES="$dir"
}
te_clean_env
