#!/usr/bin/env bash
# Forced-command pgBackRest SSH allowlist filter (Gap 240, ADR-0101).
# Permits stanza-scoped pgbackrest remote protocol only; rejects expire/delete.
# REQ: REQ-04-034
# REQ: REQ-04-075
# REQ: REQ-04-077
# REQ: REQ-14-066
set -euo pipefail; export LC_ALL=C.UTF-8
CHECK_ONLY=0 STANZA="meanders"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --check-only) CHECK_ONLY=1; shift ;;
    --stanza=*) STANZA=${1#--stanza=}
      [[ $STANZA =~ ^[a-z0-9_-]+$ ]] || exit 1; shift ;;
    *) printf 'blocked: unsupported filter arg\n' >&2; exit 1 ;;
  esac
done
cmd="${SSH_ORIGINAL_COMMAND:-}"
tok='[A-Za-z0-9_=./:+-]+'
[[ $cmd =~ ^${tok}( ${tok})*$ ]] \
  || { printf 'blocked: unsafe chars or empty\n' >&2; exit 1; }
read -r -a args <<< "$cmd"
[ "${args[0]:-}" = "pgbackrest" ] \
  || { printf 'blocked: only pgbackrest allowed\n' >&2; exit 1; }
n=${#args[@]}
[ "$n" -ge 4 ] && [ "${args[$((n - 1))]}" = "remote" ] \
  || { printf 'blocked: final arg must be remote\n' >&2; exit 1; }
st_cnt=0 cmd_ok=0 rt_ok=0
for ((i = 1; i < n - 1; i++)); do
  a=${args[i]}
  case "$a" in
    --stanza="${STANZA}") st_cnt=$((st_cnt + 1)) ;;
    --remote-type=repo) rt_ok=1 ;;
    --command=archive-push|--command=archive-get|--command=backup|\
    --command=check|--command=info|--command=restore|\
    --command=stanza-create|--command=stanza-upgrade|--command=verify)
      cmd_ok=1 ;;
    --type=full|--type=diff|--type=incr|--log-subprocess|\
    --no-log-timestamp) ;;
    --process=*|--repo=*|--compress-level=*|--io-timeout=*|\
    --protocol-timeout=*) [[ ${a#*=} =~ ^[0-9]+$ ]] || exit 1 ;;
    --buffer-size=*) [[ ${a#*=} =~ ^[0-9]+[kKmM]?$ ]] || exit 1 ;;
    --compress-type=none|--compress-type=gz|--compress-type=lz4|\
    --compress-type=zst|--compress-type=bz2) ;;
    --log-level-console=*|--log-level-file=*|--log-level-stderr=*)
      [[ ${a#*=} =~ ^(off|error|warn|info|detail|debug|trace)$ ]] || exit 1 ;;
    *) printf 'blocked: disallowed arg %s\n' "$a" >&2; exit 1 ;;
  esac
done
[ "$st_cnt" -eq 1 ] && [ "$cmd_ok" -eq 1 ] && [ "$rt_ok" -eq 1 ] \
  || { printf 'blocked: missing required remote args\n' >&2; exit 1; }
[ "$CHECK_ONLY" -eq 1 ] && exit 0
exec /usr/bin/pgbackrest "${args[@]:1}"
