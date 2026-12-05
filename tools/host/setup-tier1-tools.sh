#!/usr/bin/env bash
# Idempotent Tier 1 lint/secret tool installer & verifier on /srv/data.
# REQ: REQ-13-013
# REQ: REQ-15-074
# REQ: REQ-15-112
set -euo pipefail; export LC_ALL=C.UTF-8
GH="https://github.com"
VALE_VER="3.29.0" GSTYLE_VER="0.7.2" LYCHEE_VER="0.24.2"
GITLEAKS_VER="8.30.1" MDL_VER="0.24.2"
VALE_SHA="00356ae1bacd1160aa415664f3ed0d34ce9ef5319c61d31123a97366ea1a2f64"
GSTYLE_SHA="c1f61ae1c4cee3f2c2ffb2912fbbdff48a02c0e47e114dfd6435b15438171d97"
LYCHEE_SHA="1f4e0ef7f6554a6ed33dd7ac144fb2e1bbed98598e7af973042fc5cd43951c9a"
GITLEAKS_SHA="551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb"
ALLOWED_PREFIX="${MEANDERS_ALLOWED_PREFIX:-/srv/data}"
D="${MEANDERS_DATA_ROOT-/srv/data/meanders}" T="${D}/tools" C="${D}/cache"
TMP="${D}/tmp" DL="${C}/downloads" T1="${T}/tier1" BIN="${T}/bin"
VDIR="${T1}/vale" VST="${VDIR}/styles" VINI="${VDIR}/vale.ini"
MDIR="${T1}/markdownlint" MCFG="${MDIR}/config.json" ENVF="${T}/tier1-env.sh"
ARC_DIR="${MEANDERS_ARCHIVE_DIR:-}" BASHRC="${MEANDERS_BASHRC-${HOME}/.bashrc}"
PROFD="${MEANDERS_PROFILE_D-/etc/profile.d/meanders-tier1-tools.sh}"
SKIP_PROFD="${MEANDERS_SKIP_PROFILE_D:-0}" MODE="provision" WORK="" FAIL=0
trap '[ -z "$WORK" ] || rm -rf "$WORK"' EXIT
ok() { printf 'tier1-tools: OK   %s\n' "$1"; }
fail() { printf 'tier1-tools: FAIL %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
die() { printf 'tier1-tools: ERR  %s\n' "$1" >&2; exit 1; }
rpath() { realpath -m -- "$1" 2>/dev/null || readlink -m -- "$1"; }
inst() {
  [ -f "$1/.meanders-version" ] && [ "$(cat "$1/.meanders-version")" = "$2" ]
}
chk_path() {
  local pfx real re='^[A-Za-z0-9_./+-]+$'
  [ -n "$2" ] && [[ $2 =~ $re ]] || { fail "$1 invalid: $2"; return 1; }
  pfx=$(rpath "$ALLOWED_PREFIX"); real=$(rpath "$2")
  case "$real" in "$pfx"|"$pfx"/*) return 0 ;; esac
  fail "$1 outside ${pfx}: $2 -> ${real}"; return 1
}
chk_paths() {
  local r=0 p
  for p in "DATA:$D" "TOOLS:$T" "CACHE:$C" "TMP:$TMP" "DL:$DL" "T1:$T1" \
    "BIN:$BIN" "VST:$VST" "XDG_CACHE:${XDG_CACHE_HOME:-$C}" \
    "XDG_CFG:${XDG_CONFIG_HOME:-$C/config}" "TMPDIR:${TMPDIR:-$TMP}" \
    "npm_cache:${npm_config_cache:-$C/npm}"; do
    chk_path "${p%%:*}" "${p#*:}" || r=1
  done; return "$r"
}
fetch_art() {
  local url=$1 file=$2 sha=$3 dest="${DL}/$2" tmp sf
  if [ -n "$ARC_DIR" ]; then
    sf="${ARC_DIR}/SHA256SUMS"; [ -r "$sf" ] || die "missing ${sf}"
    sha=$(awk -v f="$file" '$2 == f {print $1; exit}' "$sf")
    [ -n "$sha" ] || die "missing SHA256SUMS for $file"
  fi
  if [ -f "$dest" ] && [ "$(sha256sum "$dest" | awk '{print $1}')" = "$sha" ]
  then printf '%s\n' "$dest"; return 0; fi
  rm -f "$dest"; tmp=$(mktemp "${WORK}/dl.XXXXXX")
  if [ -n "$ARC_DIR" ]; then
    [ -r "${ARC_DIR}/${file}" ] || die "missing fixture: ${file}"
    cp "${ARC_DIR}/${file}" "$tmp"
  else curl -fsSL --retry 3 --connect-timeout 15 --max-time 300 \
    --proto '=https' --tlsv1.2 -o "$tmp" "$url"; fi
  [ "$(sha256sum "$tmp" | awk '{print $1}')" = "$sha" ] \
    || { rm -f "$tmp"; die "sha256 mismatch: $file"; }
  mv "$tmp" "$dest" && printf '%s\n' "$dest"
}
inst_tar() {
  local nm=$1 dir=$2 ver=$3 rel=$4 file=$5 sha=$6 arc st bin
  if ! { [ -x "${dir}/${nm}" ] && inst "$dir" "$ver"; }; then
    arc=$(fetch_art "${GH}/${rel}" "$file" "$sha")
    st=$(mktemp -d "${WORK}/st.XXXXXX"); tar -xzf "$arc" -C "$st"
    bin=$(find "$st" -name "$nm" -type f -print -quit)
    [ -n "$bin" ] || die "${nm} missing"; mkdir -p "$dir"
    chmod 0755 "$bin" && mv "$bin" "${dir}/${nm}"
    printf '%s\n' "$ver" > "${dir}/.meanders-version"; rm -rf "$st"
  fi; ln -sfn "${dir}/${nm}" "${BIN}/${nm}"
}
inst_gstyle() {
  local arc st bak u="${GH}/vale-cli/Google/releases/download/v${GSTYLE_VER}"
  if [ -d "${VST}/Google" ] && inst "$VST" "$GSTYLE_VER"; then return 0; fi
  arc=$(fetch_art "${u}/Google.zip" "Google-${GSTYLE_VER}.zip" "$GSTYLE_SHA")
  st=$(mktemp -d "${WORK}/gs.XXXXXX"); unzip -q "$arc" -d "$st"
  [ -d "${st}/Google" ] || die "Google style missing"; mkdir -p "$VST"
  bak="${WORK}/old-G"; [ ! -e "${VST}/Google" ] || mv "${VST}/Google" "$bak"
  mv "${st}/Google" "${VST}/Google" \
    || { [ ! -e "$bak" ] || mv "$bak" "${VST}/Google"; die "style"; }
  printf '%s\n' "$GSTYLE_VER" > "${VST}/.meanders-version"; rm -rf "$st" "$bak"
}
inst_mdl() {
  local bin="${MDIR}/node_modules/.bin/markdownlint-cli2" arc st
  if ! { [ -x "$bin" ] && inst "$MDIR" "$MDL_VER"; }; then
    mkdir -p "$MDIR"
    if [ -n "$ARC_DIR" ]; then
      arc=$(fetch_art "" "markdownlint-cli2-${MDL_VER}.tar.gz" "")
      st=$(mktemp -d "${WORK}/mdl.XXXXXX"); tar -xzf "$arc" -C "$st"
      mkdir -p "${MDIR}/node_modules/.bin"
      cp "${st}/markdownlint-cli2" "$bin" && chmod 0755 "$bin"; rm -rf "$st"
    else "${T}/node-24/bin/npm" --prefix "$MDIR" install --no-audit --no-fund \
      --ignore-scripts --cache "${C}/npm" "markdownlint-cli2@${MDL_VER}"; fi
    [ -x "$bin" ] || die "markdownlint-cli2 install failed"
    printf '%s\n' "$MDL_VER" > "${MDIR}/.meanders-version"
  fi
  ln -sfn "$bin" "${BIN}/markdownlint-cli2"
  ln -sfn "$bin" "${BIN}/markdownlint"
}
render_cfg() {
  case "$1" in
    vale) printf 'StylesPath = %s\nMinAlertLevel = error\n\n[*.md]\n' "$VST"
      printf 'BasedOnStyles = Google\n' ;;
    mdl) printf '{"config":{"default":true,"MD013":false,"MD033":false,'
      printf '"MD038":false,"MD041":false,"MD060":false}}\n' ;;
    env) printf '# Generated by tools/host/setup-tier1-tools.sh (REQ-15-074)\n'
      printf 'export MEANDERS_TIER1_BIN="%s"\nexport VALE_STYLES_PATH="%s"\n' \
        "$BIN" "$VST"
      cat <<'EOF'
case ":$PATH:" in *":${MEANDERS_TIER1_BIN}:"*) ;;
  *) PATH="${MEANDERS_TIER1_BIN}:${PATH}" ;; esac; export PATH
EOF
      ;;
  esac
}
write_hooks() {
  local t p b="# >>> meanders-tier1-tools >>>"
  local e="# <<< meanders-tier1-tools <<<"
  for p in "vale:${VINI}" "mdl:${MCFG}" "env:${ENVF}"; do
    t=$(mktemp "${WORK}/c.XXXXXX")
    render_cfg "${p%%:*}" > "$t" && chmod 0644 "$t" && mv "$t" "${p#*:}"
  done
  if [ -n "$BASHRC" ]; then
    mkdir -p "$(dirname "$BASHRC")"; [ -f "$BASHRC" ] || : > "$BASHRC"
    t=$(mktemp "${WORK}/rc.XXXXXX")
    awk -v b="$b" -v e="$e" '$0==b{s=1;next} $0==e{s=0;next} !s{print}' \
      "$BASHRC" > "$t"
    printf '%s\n[ -r "%s" ] && . "%s"\n%s\n' "$b" "$ENVF" "$ENVF" "$e" >> "$t"
    chmod --reference="$BASHRC" "$t" 2>/dev/null || chmod 0644 "$t"
    mv "$t" "$BASHRC"
  fi
  if [ "$SKIP_PROFD" != "1" ] && [ -n "$PROFD" ]; then
    t=$(mktemp "${WORK}/pf.XXXXXX"); render_cfg env > "$t"; chmod 0644 "$t"
    if [ -w "$(dirname "$PROFD")" ]; then mv "$t" "$PROFD"
    elif sudo -n true 2>/dev/null; then
      sudo install -m 0644 "$t" "$PROFD" && rm -f "$t"
    else rm -f "$t"; fail "cannot write ${PROFD}"; fi
  fi
}
verify_all() {
  local row c a r out; chk_paths || true
  for row in "env|${ENVF}" "vale|${VINI}" "mdl|${MCFG}"; do
    IFS='|' read -r c a <<< "$row"
    if [ -f "$a" ] && [ ! -L "$a" ] && [ -r "$a" ] && chk_path "$c" "$a" \
      && [ -z "$(find "$a" -perm -0002 2>/dev/null)" ] \
      && cmp -s "$a" <(render_cfg "$c"); then ok "$c verified"
    else fail "$c invalid or modified"; fi
  done
  if [ -d "${VST}/Google" ] \
    && [ -n "$(find "${VST}/Google" -name '*.yml' -print -quit 2>/dev/null)" ]
  then ok "Google style ${GSTYLE_VER}"; else fail "Google style missing"; fi
  local vv=${VALE_VER//./\\.} mv=${MDL_VER//./\\.}
  local lv=${LYCHEE_VER//./\\.} gv=${GITLEAKS_VER//./\\.}
  for row in "vale|--version|^vale version ${vv}\$" \
    "markdownlint-cli2|--version|markdownlint-cli2 v${mv}(\$| )" \
    "markdownlint|--version|markdownlint-cli2 v${mv}(\$| )" \
    "lychee|--version|^lychee ${lv}(\$| )" \
    "gitleaks|version|^v?${gv}\$"; do
    IFS='|' read -r c a r <<< "$row"
    chk_path "$c" "${BIN}/${c}" || continue
    out=$("${BIN}/${c}" "$a" 2>&1 || true)
    if printf '%s' "$out" | grep -Eq "$r"; then ok "$c"; else fail "$c"; fi
  done; [ "$FAIL" -eq 0 ]
}
main() {
  local lu="lychee-x86_64-unknown-linux-gnu.tar.gz"
  local vf="vale_${VALE_VER}_Linux_64-bit.tar.gz"
  local gf="gitleaks_${GITLEAKS_VER}_linux_x64.tar.gz"
  for a in "$@"; do case "$a" in
    --provision|--verify|--print-env) MODE="${a#--}" ;;
    -h|--help) echo "Usage: $0 [--provision|--verify|--print-env]"; exit 0 ;;
    *) die "unknown option: $a" ;;
  esac; done
  [ "$MODE" = "verify" ] || chk_paths || exit 1
  [ "$MODE" != "print-env" ] || { render_cfg env; exit 0; }
  if [ "$MODE" = "provision" ]; then
    mkdir -p "$T" "$DL" "$TMP" "$BIN" "$T1" "${C}/npm" "${C}/config"
    export TMPDIR="$TMP" XDG_CACHE_HOME="$C" XDG_CONFIG_HOME="${C}/config"
    export npm_config_cache="${C}/npm"; WORK=$(mktemp -d "${TMP}/t1.XXXXXX")
    inst_tar vale "$VDIR" "$VALE_VER" \
      "vale-cli/vale/releases/download/v${VALE_VER}/${vf}" "$vf" "$VALE_SHA"
    inst_gstyle
    inst_tar lychee "${T1}/lychee" "$LYCHEE_VER" \
      "lycheeverse/lychee/releases/download/lychee-v${LYCHEE_VER}/${lu}" \
      "lychee-${LYCHEE_VER}-${lu}" "$LYCHEE_SHA"
    inst_tar gitleaks "${T1}/gitleaks" "$GITLEAKS_VER" \
      "gitleaks/gitleaks/releases/download/v${GITLEAKS_VER}/${gf}" \
      "$gf" "$GITLEAKS_SHA"
    inst_mdl; write_hooks
  fi; verify_all
}
main "$@"
