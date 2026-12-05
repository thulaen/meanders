#!/usr/bin/env bash
# Deterministic mutation harness for tools/ctl/meanders-ctl.sh (B0.5-08).
# Fails if mutation kill score is below 90 percent (ADR-0098).
# REQ: REQ-04-001
# REQ: REQ-04-076
# REQ: REQ-04-077
# REQ: REQ-31-001
# REQ: REQ-31-008
set -u
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
DIR=$(cd "${HERE}/.." && pwd -P)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-ctl.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT
killed=0 survived=0 total=0

mut() {
  local id=$1 expr=$2 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${DIR}/meanders-ctl.sh" "${d}/meanders-ctl.sh"
  cp "${HERE}/test-meanders-ctl.sh" "${d}/tests/test-meanders-ctl.sh"
  f="${d}/meanders-ctl.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1)); rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-meanders-ctl.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"; survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"; killed=$((killed + 1))
  fi
  rm -rf "$d"
}

# shellcheck disable=SC2016
{
mut M01 's/&& \[\[ "\$1" != \*\.\.\* \]\]//'
mut M02 's/&& \[\[ "\$1" != \*\/\/\* \]\]//'
mut M03 's/\[ ! -L "\$p" \]/true/'
mut M04 's/tmpfs\|ramfs/tmpfs|ramfs|ext4/'
mut M05 's/\[ "\$mode" = "600" \]/true/'
mut M06 's/\[ \$\(\(8#\$pmode & 2\)\) -eq 0 \]/true/'
mut M07 's/chmod 0700 "\$d"/chmod 0755 "$d"/'
mut M08 's/\[ ! -L "\$f" \] && \[ -f "\$f" \]/true/'
mut M09 's/chmod 0600 "\$\{st\}\/\$\{out\}"/chmod 0644 "${st}\/${out}"/'
mut M10 's/\[ "\$cnt" -gt 0 \]/true/'
mut M11 's/MEANDERS_WORKER_MODE=day/MEANDERS_WORKER_MODE=heavy/'
mut M12 's/has_running_proj \|\| wipe_secrets_dir/true || wipe_secrets_dir/'
mut M13 's/-v\*\|--volumes\|--volumes=\*\|-\[!-]\*v\*/--never-match/'
mut M14 's/\[ "\$days" -le 90 \]/true/'
mut M15 's/\[ "\$cadays" -ge 30 \]/true/'
mut M16 's/"644"/"999"/'
mut M17 's/chmod 0600 "\$cakey"/chmod 0644 "$cakey"/'
mut M18 's/chmod 0600 "\$\{wk\}\/server\.key"/chmod 0644 "${wk}\/server.key"/'
mut M19 's/\[ "\$fca" -eq 1 \]/true/'
mut M20 's/DNS:\$\{host\},/DNS:wrong.invalid,/'
mut M21 's/\[ "\$mode" = "freeze" \]/true/'
mut M22 's/reload_egress_proxy; stop_forum_workers/true/'
mut M23 's/freeze_move_file "\$FORUM_ALLOW" "\$bak" 0640/true/'
mut M24 's/freeze_move_file "\$bak" "\$FORUM_ALLOW" 0640/true/'
mut M25 's/\[\[ "\$dc" == "\$\{BASE_DIR\}\/cache\/"\?\* \]\]/true/'
mut M26 's/until="168h"/until="24h"/'
mut M27 's/label=org\.testcontainers=true/label=other=true/'
mut M28 's/-mtime "\+\$\{ddays\}"/-mtime "+999"/'
mut M29 's/keep="2GB"/keep="99GB"/'
mut M30 's/\[ "\$ALLOW_NON_TMPFS" != "1" \]/false/'
mut M31 's/\*\/meanders\) BASE_DIR/never) BASE_DIR/'
mut M32 's/! -name .\.\*. -name .\?\*\.sops\.\?\*./-name "*.sops.*"/'
mut M33 's/check_tmpfs_dir "\$SECRETS_DIR"/true/'
mut M34 's/\[ "\$dry" -eq 1 \]/false/'
mut M35 's/\[ "\$arc" -ne 2 \]/true/'
mut M36 's/chk_key_pair "\$\{td\}\/server\.key"/true #/'
}

pct=$((killed * 100 / total))
printf 'mutate-meanders-ctl: %d/%d killed (%d%%), %d survived\n' \
  "$killed" "$total" "$pct" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
