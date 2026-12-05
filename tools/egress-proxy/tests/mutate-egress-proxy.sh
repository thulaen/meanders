#!/usr/bin/env bash
# Deterministic mutation harness for host-level egress proxy (B0.5-07).
# Fails if mutation kill score is below 90 percent (ADR-0098).
# REQ: REQ-04-045
# REQ: REQ-04-077
# REQ: REQ-13-029
set -u
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
DIR=$(cd "${HERE}/.." && pwd -P)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-egress.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT
killed=0 survived=0 total=0

mut() {
  local id=$1 target=$2 expr=$3 d f
  total=$((total + 1))
  d="${WORK}/m${total}"
  mkdir -p "${d}/tests"
  cp "${DIR}/egress-proxy.js" "${DIR}/setup-egress-proxy.sh" \
    "${DIR}/proxy-allowlist.conf" "${DIR}/meanders-egress-proxy.service" "${d}/"
  cp "${HERE}/test-egress-proxy.sh" "${d}/tests/test-egress-proxy.sh"
  f="${d}/${target}"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id"
    survived=$((survived + 1)); rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-egress-proxy.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id"; survived=$((survived + 1))
  else
    printf 'KILLED   %s\n' "$id"; killed=$((killed + 1))
  fi
  rm -rf "$d"
}

J=egress-proxy.js
S=setup-egress-proxy.sh
# shellcheck disable=SC2016
{
mut M01 "$J" 's/a === 10 \|\|/a === 250 ||/'
mut M02 "$J" 's/a === 127 \|\|/a === 250 ||/'
mut M03 "$J" 's/a === 169 && b === 254/a === 169 \&\& b === 250/'
mut M04 "$J" 's/b >= 16 && b <= 31/b >= 16 \&\& b <= 15/'
mut M05 "$J" 's/b === 168 \|\|/b === 167 ||/'
mut M06 "$J" 's/b >= 64 && b <= 127/b >= 64 \&\& b <= 63/'
mut M07 "$J" 's/\(g\[0\] & 0xe000\) !== 0x2000/false/'
mut M08 "$J" 's/g\[0\] === 0x2002/false/'
mut M09 "$J" 's/g\[1\] === 0x0db8/false/'
mut M10 "$J" 's/a === 0 \|\|/a === 250 ||/'
mut M11 "$J" 's/ls\.length >= 2/ls.length >= 1/'
mut M12 "$J" 's/!BAD_TLD\.has\(tld\)/true/'
mut M13 "$J" 's/Number\(raw\) <= 65535/Number(raw) <= 99999/'
mut M14 "$J" 's/!st\.isFile\(\)/false/'
mut M15 "$J" 's/\(st\.mode & 0o002\)/false/'
mut M16 "$J" 's/st\.size > 65536/false/'
mut M17 "$J" 's/h === .127\.0\.0\.1./true/'
mut M18 "$J" 's/!allowSet\.has\(/false \&\& !allowSet.has(/'
mut M19 "$J" 's/a\.some\(/false \&\& a.some(/'
mut M20 "$J" 's/if \(hv\) out\.host = hv/if (false) out.host = hv/'
mut M21 "$J" 's/!drop\.has\(lk\)/true/'
mut M22 "$J" 's/!CONN_RE\.test\(raw\)/false/'
mut M23 "$J" 's/if \(sock\.destroyed\) return/if (false) return/'
mut M24 "$J" 's/p\[3\] === 1/true/'
mut M25 "$S" 's/&& \[\[ "\$1" != \*\.\.\* \]\]//'
mut M26 "$S" 's/&& \[\[ "\$1" != \*\/\/\* \]\]//'
mut M27 "$S" 's/127\.0\.0\.1\|::1/127.0.0.1|::1|0.0.0.0/'
mut M28 "$S" 's/\[ "\$PROXY_PORT" -ge 1024 \]/true/'
mut M29 "$S" 's/NoNewPrivileges=yes //g'
mut M30 "$S" 's/192\.168\.0\.0\/16 //g'
mut M31 "$S" 's/\[ \$\(\(8#\$p & 2\)\) -eq 0 \]/true/'
mut M32 "$S" 's/\|\| \[ -L "\$f" \]//'
mut M33 "$S" 's/Requires=meanders-egress-proxy-nft\.service //g'
mut M34 "$S" 's/"ip6 daddr != 2000::\/3 drop" //g'
}

pct=$((killed * 100 / total))
printf 'mutate-egress-proxy: %d/%d killed (%d%%), %d survived\n' \
  "$killed" "$total" "$pct" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
