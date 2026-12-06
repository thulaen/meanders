#!/usr/bin/env bash
# Deterministic shell mutation harness for verify-github-protection.sh.
# Fails below 90 percent killed (ADR-0098).
# REQ: REQ-23-068
# REQ: REQ-23-088
# REQ: REQ-33-001
set -u
export LC_ALL=C.UTF-8

HERE=$(cd -- "$(dirname -- "$0")" && pwd -P)
HOST_DIR=$(cd -- "${HERE}/.." && pwd -P)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-gh-prot.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT

killed=0; survived=0; total=0

mut() {
  local id=$1 expr=$2 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${HOST_DIR}/verify-github-protection.sh" \
    "${d}/verify-github-protection.sh"
  cp "${HERE}/test-github-protection.sh" "${d}/tests/test-github-protection.sh"
  f="${d}/verify-github-protection.sh"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1)); rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-github-protection.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"; survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"; killed=$((killed + 1))
  fi
  rm -rf "$d"
}

# shellcheck disable=SC2016
{
mut M01 's/\[\[ \$REPO =~ \$re_repo \]\]/true/'
mut M02 's/\*\.\.\*/__never__/'
mut M03 's/\[\[ \$RUNNER_NAME =~ \$re_id \]\]/true/'
mut M04 's/\[\[ \$SERVICE =~ \$re_id \]\]/true/'
mut M05 's/\[ -n "\$WORKFLOW" \] && \[ -n "\$CODEOWNERS" \]/true/'
mut M06 's/command -v "\$JQ_BIN"/true/'
mut M07 's/cfg="\$\{HOME\}\/\.config\/gh"/cfg=""/'
mut M08 's/\[ ! -r "\$CODEOWNERS" \]/false/'
mut M09 's/REQ-23-068 REQ-23-088 REQ-33-001/REQ-23-088 REQ-33-001/'
mut M10 's|"tools/hooks/" "\.claude/"|"tools/hooks/"|'
mut M11 's|"pipeline/"||g'
mut M12 's/\[\[ ! \$ref =~ @\[0-9a-f\]\{40\}\$ \]\]/false/'
mut M13 's/\[ "\$total" -eq 0 \]/false/'
mut M14 's/b&&\/-\[\[:space:\]\]\*main/b\&\&\/-\[\[:space:\]\]\*dev/'
mut M15 's/! grep -Eq .write-all\|contents:\[\[:space:\]\]\*write./true/'
mut M16 's/grep -Eq "\$os_re" "\$WORKFLOW"/false/'
mut M17 's/grep -Eq "runs-on:\.\*\$\{RUNNER_NAME\}" "\$WORKFLOW"/true/'
mut M18 's/grep -qF .tier-3-quality. "\$WORKFLOW"/true/'
mut M19 's/grep -qF .ci-failure. "\$WORKFLOW"/true/'
mut M20 's/if \[ "\$nff" -eq 1 \]; then/if true; then/'
mut M21 's/if \[ "\$del" -eq 1 \]; then/if true; then/'
m22='s/if \[ "\$cown" -eq 1 \] \|\| \[ "\$fpr" -eq 1 \]; then/if true; then/'
mut M22 "$m22"
m23='s/if \[ "\$pr_seen" -eq 1 \] && \[ "\$pr_blocked" -eq 1 \]; then/'
m23+='if false; then/'
mut M23 "$m23"
mut M31 's/\(unix:\/\/\)\?//g'
mut M32 's/\.bypass_mode=="always"/true/'
mut M33 's/index\("\.claude"\)!=null/true/'
mut M34 's/\|not\)/|true)/'
mut M24 's/\.status == "online"/true/'
mut M25 's/index\(\$n\) != null/true/'
mut M26 's/\[ "\$st" = "active" \]/true/'
mut M27 's/"User=meanders-ci" "Group=meanders-ci"/"Group=meanders-ci"/'
mut M28 's/grep -Eq .\^Environment=TMPDIR=\/srv\/data\/. "\$UNIT_FILE"/true/'
mut M29 's/\[ "\$FAIL" -eq 0 \]/true/'
mut M30 's/if \[ "\$DRY_RUN" -eq 1 \]; then/if false; then/'
}

score=$((killed * 100 / total))
fmt='mutate-github-protection: %d/%d killed (%d%%), %d survived (min 90%%)\n'
# shellcheck disable=SC2059
printf "$fmt" "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
