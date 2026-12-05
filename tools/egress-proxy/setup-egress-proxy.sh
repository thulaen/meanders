#!/usr/bin/env bash
# Install and verify Meanders host-level allowlist egress proxy (B0.5-07).
# REQ: REQ-04-045
# REQ: REQ-04-077
# REQ: REQ-13-029
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P); MODE="" ROOT="" DRY_RUN=0 FAIL=0
DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data}" BIND_HP=""
PROXY_USER="${MEANDERS_PROXY_USER:-meanders-proxy}"
PROXY_BIND="${MEANDERS_PROXY_BIND:-127.0.0.1}"
PROXY_PORT="${MEANDERS_PROXY_PORT:-3128}"
NODE_BIN="${MEANDERS_NODE_BIN:-/srv/data/meanders/tools/node-24/bin/node}"
ok() { printf 'egress-proxy: OK   %s\n' "$1"; }
fail() { printf 'egress-proxy: FAIL %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
die() { printf 'egress-proxy: ERR  %s\n' "$1" >&2; exit 2; }
chk() { local m=$1; shift; if "$@" >/dev/null 2>&1; then ok "$m"; else
  fail "$m"; fi; }
safe_path() { local re='^/[A-Za-z0-9_./+-]+$'
  [[ "$1" =~ $re ]] && [[ "$1" != *..* ]] && [[ "$1" != *//* ]]; }
valid_bind() { case "$1" in 127.0.0.1|::1) return 0 ;; esac
  local re='^172\.(1[6-9]|2[0-9]|3[0-1])\.(0|[1-9][0-9]{0,2})\.1$'
  [[ "$1" =~ $re ]] && [ "${BASH_REMATCH[2]}" -le 255 ]; }
parse_args() {
  while [ "$#" -gt 0 ]; do case "$1" in
    --install|--verify) [ -z "$MODE" ] || die "multi mode"; MODE="${1#--}" ;;
    --dry-run) DRY_RUN=1 ;;
    --root) [ "$#" -ge 2 ] && [ -d "$2" ] || die "bad --root"
      ROOT=$(cd -- "$2" && pwd -P); [ "$ROOT" != "/" ] || die "--root != /"
      safe_path "$ROOT" || die "bad root"; shift ;;
    *) die "unknown option: $1" ;;
  esac; shift; done
  [ -n "$MODE" ] || die "usage: $0 --install|--verify [--root DIR] [--dry-run]"
  DATA_ROOT="${DATA_ROOT%/}"; safe_path "$DATA_ROOT" || die "bad DATA_ROOT"
  [[ "$PROXY_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "bad PROXY_USER"
  [[ "$PROXY_PORT" =~ ^[1-9][0-9]{3,4}$ ]] && [ "$PROXY_PORT" -ge 1024 ] \
    && [ "$PROXY_PORT" -le 65535 ] || die "bad PROXY_PORT"
  valid_bind "$PROXY_BIND" || die "unsafe PROXY_BIND"
  BIND_HP="${PROXY_BIND}:${PROXY_PORT}"
  [[ "$PROXY_BIND" != *:* ]] || BIND_HP="[${PROXY_BIND}]:${PROXY_PORT}"
}
write_nft_and_unit() {
  local nf="${1}/egress-proxy.nft" nu="${2}/meanders-egress-proxy-nft.service"
  local sv="${2}/meanders-egress-proxy.service"
  local fa="${DATA_ROOT}/meanders/config/egress-forum-allowlist.conf"
  local js="/usr/local/sbin/meanders-egress-proxy.js"
  cat > "${nf}.tmp.$$" <<EOF
table inet meanders_egress; delete table inet meanders_egress
table inet meanders_egress { chain output {
  type filter hook output priority 0; policy accept;
  meta skuid != "${PROXY_USER}" accept; ct state established,related accept
  ip daddr 127.0.0.53 meta l4proto { tcp, udp } th dport 53 accept
  ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16,
    172.16.0.0/12, 192.168.0.0/16, 224.0.0.0/4, 240.0.0.0/4 } drop
  ip6 daddr != 2000::/3 drop; ip6 daddr { 2001::/32, 2001:2::/48, 2001:10::/28,
    2001:20::/28, 2001:db8::/32, 2002::/16 } drop
}; }
EOF
  printf '%s\n' '[Unit]' 'Description=Meanders egress nftables' \
    'After=network-pre.target' 'Before=meanders-egress-proxy.service' \
    '[Service]' 'Type=oneshot' 'RemainAfterExit=yes' \
    'ExecStart=/usr/sbin/nft -f /etc/meanders/egress-proxy.nft' '[Install]' \
    'WantedBy=multi-user.target' > "${nu}.tmp.$$"
  awk -v u="$PROXY_USER" -v dr="$DATA_ROOT" -v pb="$PROXY_BIND" \
    -v pp="$PROXY_PORT" -v nb="$NODE_BIN" -v fa="$fa" -v js="$js" '
    BEGIN{k["User"]=u;k["Group"]=u;k["RequiresMountsFor"]=dr
      k["ExecStart"]=nb" "js;e["DATA_ROOT"]=dr;e["PROXY_BIND"]=pb
      e["PROXY_PORT"]=pp;e["FORUM_ALLOW"]=fa}
    {i=index($0,"=");a=substr($0,1,i-1);b=substr($0,i+1);if(a in k)$0=a"="k[a]
      else if(a=="Environment"&&sub(/^MEANDERS_/,"",b)){j=index(b,"=")
        c=substr(b,1,j-1);if(c in e)$0=a"=MEANDERS_"c"="e[c]}}1' \
    "${HERE}/meanders-egress-proxy.service" > "${sv}.tmp.$$"
  chmod 0644 "${nf}.tmp.$$" "${nu}.tmp.$$" "${sv}.tmp.$$"
  mv "${nf}.tmp.$$" "$nf"; mv "${nu}.tmp.$$" "$nu"; mv "${sv}.tmp.$$" "$sv"
}
install_proxy() {
  [ -n "$ROOT" ] || [ "$EUID" -eq 0 ] || die "--install requires root"
  local sb="${ROOT}/usr/local/sbin" etc="${ROOT}/etc/meanders" i=0
  local sd="${ROOT}/etc/systemd/system" cfg="${ROOT}${DATA_ROOT}/meanders"
  if [ -z "$ROOT" ]; then
    getent group "$PROXY_USER" >/dev/null || groupadd --system "$PROXY_USER"
    id -u "$PROXY_USER" >/dev/null 2>&1 || useradd --system --no-create-home \
      --gid "$PROXY_USER" --shell /usr/sbin/nologin "$PROXY_USER"
  fi
  install -d -m 0755 "$sb" "$etc" "$sd"; install -d -m 0750 "${cfg}/config"
  [ -n "$ROOT" ] || chown "root:${PROXY_USER}" "${cfg}/config"
  install -m 0755 "${HERE}/egress-proxy.js" "${sb}/meanders-egress-proxy.js"
  install -m 0644 "${HERE}/proxy-allowlist.conf" "${etc}/proxy-allowlist.conf"
  write_nft_and_unit "$etc" "$sd"
  if [ -z "$ROOT" ] && [ "$DRY_RUN" -eq 0 ]; then
    local u1=meanders-egress-proxy-nft.service u2=meanders-egress-proxy.service
    local hz="http://${BIND_HP}/healthz"
    nft -f "${etc}/egress-proxy.nft"; systemctl daemon-reload
    systemctl enable --now "$u1" "$u2"; systemctl restart "$u2"
    while [ "$i" -lt 25 ]; do curl -sf --noproxy '*' "$hz" >/dev/null 2>&1 \
      && break; sleep 0.2; i=$((i + 1)); done
    [ "$i" -lt 25 ] || die "proxy failed healthz readiness check"
  fi; ok "installed egress proxy (root=${ROOT:-/})"
}
chk_files() {
  local e="${ROOT}/etc/meanders" sd="${ROOT}/etc/systemd/system" f p cpfx=()
  local js="${ROOT}/usr/local/sbin/meanders-egress-proxy.js"
  local sv="${sd}/meanders-egress-proxy.service"
  local cfg="${ROOT}${DATA_ROOT}/meanders/config"
  local al="${e}/proxy-allowlist.conf" fa="${cfg}/egress-forum-allowlist.conf"
  if [ ! -d "$cfg" ] || [ -L "$cfg" ]; then fail "bad config dir: $cfg"
  else p=$(stat -c '%a' "$cfg"); [ $((8#$p & 2)) -eq 0 ] || fail "ww cfg"; fi
  for f in "$js" "$al" "${e}/egress-proxy.nft" "$sv" \
    "${sd}/meanders-egress-proxy-nft.service"; do
    if [ ! -f "$f" ] || [ -L "$f" ]; then fail "bad file: $f"; continue; fi
    p=$(stat -c '%a' "$f"); [ $((8#$p & 2)) -eq 0 ] || fail "world-writable: $f"
  done
  [ -n "$ROOT" ] || [ "$EUID" -eq 0 ] || cpfx=(sudo -n)
  chk "allowlist valid" "${cpfx[@]}" env MEANDERS_ALLOWLIST="$al" \
    MEANDERS_FORUM_ALLOW="$fa" "$NODE_BIN" "$js" --check-config
  for p in "User=${PROXY_USER}" Slice=meanders.slice MemorySwapMax=0 \
    NoNewPrivileges=yes ProtectSystem=strict ProtectHome=yes \
    "RequiresMountsFor=${DATA_ROOT}" CapabilityBoundingSet= \
    Requires=meanders-egress-proxy-nft.service \
    "Environment=MEANDERS_PROXY_BIND=${PROXY_BIND}" \
    "Environment=MEANDERS_PROXY_PORT=${PROXY_PORT}"; do grep -qxF "$p" "$sv" \
    || fail "service missing ${p}"; done
  for p in "table inet meanders_egress" 10.0.0.0/8 172.16.0.0/12 \
    192.168.0.0/16 169.254.0.0/16 "ip6 daddr != 2000::/3 drop" 2001::/32 \
    2002::/16; do grep -qF "$p" "${e}/egress-proxy.nft" || fail "nft: $p"; done
  ok "static files, unit hardening, and nft rules"
}
chk_live() {
  local sh grps pfx=() t c w u hp="http://${BIND_HP}/healthz"
  local s=meanders-egress-proxy.service
  sh=$(getent passwd "$PROXY_USER" | cut -d: -f7 || true)
  grps=" $(id -Gn "$PROXY_USER" 2>/dev/null || true) "
  case "$sh" in */nologin|*/false) ok "unpriv user" ;; *) fail "shell" ;; esac
  case "$grps" in *" sudo "*|*" docker "*|*" root "*) fail "priv group" ;; esac
  chk "service active" systemctl is-active --quiet "$s"
  chk "service enabled" systemctl is-enabled --quiet "$s"
  [ "$EUID" -eq 0 ] || pfx=(sudo -n)
  chk "nft active" "${pfx[@]}" nft list table inet meanders_egress
  chk "listen ${BIND_HP}" test "$(ss -H -ltn "sport = :${PROXY_PORT}" \
    | awk '{print $4}')" = "$BIND_HP"
  chk "healthz 200" test "$(curl -sf --noproxy '*' "$hp" || true)" = "ok"
  for t in c:10.0.0.1 c:172.16.0.1 c:192.168.0.1 c:127.0.0.1 "c:[::1]" \
    c:169.254.169.254 "c:[fe80::1]" "c:[fc00::1]" "c:[::ffff:192.168.0.1]" \
    c:100.64.0.1 c:example.com c:api.github.com:22 h:192.168.0.1 h:127.0.0.1 \
    h:169.254.169.254 h:localhost:3128 h:example.com; do w='%{http_code}'
    u="http://${t#*:}/"
    [ "${t%%:*}" != "c" ] || { w='%{http_connect}'; u="https://${t#*:}/"; }
    c=$(curl -sS -o /dev/null --max-time 3 -w "$w" -x "http://${BIND_HP}" "$u" \
      2>/dev/null || true); chk "blocked ${t} (403)" test "$c" = "403"; done
}
main() {
  parse_args "$@"; [ -x "$NODE_BIN" ] || NODE_BIN=$(command -v node || true)
  [ -x "$NODE_BIN" ] || die "node binary not found"
  if [ "$MODE" = "install" ]; then install_proxy; return 0; fi
  chk_files; if [ -z "$ROOT" ] && [ "$DRY_RUN" -eq 0 ]; then chk_live; fi
  [ "$FAIL" -eq 0 ] || { printf 'egress-proxy: %d fail\n' "$FAIL" >&2; exit 1; }
}
main "$@"
