#!/usr/bin/env bash
# Gap 193 encoding-aware ADR-0019 privacy scanner & 40-line function checker.
# REQ: REQ-13-059
# REQ: REQ-13-071
# REQ: REQ-15-019
# REQ: REQ-15-112
set -euo pipefail; export LC_ALL=C.UTF-8
DO_PRIV=1 DO_FNLEN=1 BL_ACTIVE=""
for a in "$@"; do case "$a" in
  --privacy-only) DO_FNLEN=0 ;; --fn-length-only) DO_PRIV=0 ;;
  *) echo "privacy-encoding: unknown option: $a" >&2; exit 2 ;;
esac; done
DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data/meanders}"
BL_EXP="${MEANDERS_PRIVACY_BLOCKLIST+1}"
BL_FILE="${MEANDERS_PRIVACY_BLOCKLIST:-${DATA_ROOT}/private/blocklist.txt}"
BL_REQ="${MEANDERS_PRIVACY_REQUIRE_BLOCKLIST:-0}"
case "$BL_REQ" in 0|1) ;; *) echo "privacy-encoding: bad REQUIRE_BLOCKLIST" >&2
  exit 1 ;; esac
NODE_BIN="${MEANDERS_NODE_BIN:-${DATA_ROOT}/tools/node-24/bin/node}"
[ -x "$NODE_BIN" ] || NODE_BIN=$(command -v node 2>/dev/null || true)
[ -x "$NODE_BIN" ] || { echo "privacy-encoding: node not found" >&2; exit 1; }
chk_anc() {
  local p=$1; while [ "$p" != "/" ] && [ "$p" != "." ]; do
    p=$(dirname "$p")
    if [ -e "$p" ] || [ -L "$p" ]; then
      [ -d "$p" ] && [ -x "$p" ] && return 0
      echo "privacy-encoding: inaccessible dir: $p" >&2; exit 1
    fi
  done
}
if [ "$DO_PRIV" -eq 1 ]; then
  chk_anc "$BL_FILE"
  if [ -e "$BL_FILE" ] || [ -L "$BL_FILE" ]; then
    [ -f "$BL_FILE" ] && [ -r "$BL_FILE" ] || {
      echo "privacy-encoding: unreadable blocklist: $BL_FILE" >&2; exit 1; }
    BL_ACTIVE="$BL_FILE"
  elif [ "$BL_REQ" = "1" ] || [ -n "$BL_EXP" ]; then
    echo "privacy-encoding: missing blocklist: $BL_FILE" >&2; exit 1; fi
fi
export DO_PRIV DO_FNLEN BL_ACTIVE
"$NODE_BIN" - <<'NODE_EOF'
'use strict';
const fs = require('node:fs'), path = require('node:path');
const url = require('node:url'), cp = require('node:child_process');
const doPriv = process.env.DO_PRIV === '1', doFn = process.env.DO_FNLEN === '1';
const blPath = process.env.BL_ACTIVE || '';
const NAMED = { period: '.', colon: ':', sol: '/', dash: '-', hyphen: '-',
  lowbar: '_', amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ' };
const KW = new Set(('if else for foreach while switch catch finally try do '
  + 'synchronized match with class interface enum record struct namespace '
  + 'trait static new return typeof throw').split(' '));
const TY = /\b(?:class|interface|enum|record|struct|namespace|trait)\s+$/;
const cpC = (n) => (n >= 0 && n <= 0x10ffff ? String.fromCodePoint(n) : '');
const decUrl1 = (s) => s.replace(/(?:%[0-9a-fA-F]{2})+/g, (m) => Buffer.from(
  m.slice(1).split('%').map((h) => parseInt(h, 16))).toString('utf8'));
const decEnt1 = (s) => s.replace(/&#(\d+);/g, (_, d) => cpC(+d))
  .replace(/&#[xX]([0-9a-fA-F]+);|\\x([0-9a-fA-F]{2})/g,
    (_, a, b) => cpC(parseInt(a || b, 16)))
  .replace(/\\u\{([0-9a-fA-F]{1,6})\}|\\u([0-9a-fA-F]{4})/g,
    (_, a, b) => cpC(parseInt(a || b, 16)))
  .replace(/&([a-z]+);/gi, (m, k) => NAMED[k.toLowerCase()] ?? m);
const decUrlEnt = (s) => {
  for (let i = 0; i < 4; i++) {
    const n = decEnt1(decUrl1(s)); if (n === s) break; else s = n;
  } return s;
};
const decPuny = (s) => s.replace(
  /(?:[a-z0-9-]+\.)*xn--[a-z0-9-]+(?:\.[a-z0-9-]+)*/gi,
  (m) => { try { return url.domainToUnicode(m) || m; } catch { return m; } });
const stripXml = (s) => s.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
  .replace(/<!--[\s\S]*?-->|<[^>]+>/g, '');
const decB64 = (s) => {
  const out = [], re = /[A-Za-z0-9+/_-]{6,}={0,2}/g;
  const j = s.replace(
    /([A-Za-z0-9+/_-]{8,})[ \t]*\r?\n[ \t]*(?=[A-Za-z0-9+/_-])/g, '$1');
  for (let m; (m = re.exec(j)) !== null;) {
    const c = m[0].replace(/-/g, '+').replace(/_/g, '/').replace(/=+$/, '');
    for (let sh = 0; sh < 4; sh++) {
      const r = 'A'.repeat(sh) + c;
      const d = Buffer.from(r + '='.repeat((4 - (r.length % 4)) % 4), 'base64')
        .toString('utf8');
      if (d.length >= 3) out.push(stripXml(decPuny(decUrlEnt(d))));
    }
  } return out.join('\n');
};
const norm = (s) => s.normalize('NFC').toLowerCase();
const hit = (t, ts) => {
  const n = norm(t); return ts.some((x) => n.includes(x));
};
const scanPriv = (text, ts) => {
  if (hit(text, ts)) return 'plain';
  let u = text;
  for (let i = 0; i < 4; i++) {
    const n = decUrl1(u); if (n === u) break; u = n;
  }
  if (u !== text && hit(u, ts)) return 'url';
  const e = decUrlEnt(text); if (e !== u && hit(e, ts)) return 'html-hex';
  const p = decPuny(e); if (p !== e && hit(p, ts)) return 'punycode';
  const sv = stripXml(e);
  if (sv !== e && hit(decPuny(sv), ts)) return 'svg-text';
  return hit([decB64(text), decB64(e), decB64(sv)].join('\n'), ts)
    ? 'base64' : '';
};
const SH_RE = new RegExp('^\\s*(?:function\\s+([A-Za-z_][A-Za-z0-9_-]*)'
  + '(?:\\s*\\(\\s*\\))?|([A-Za-z_][A-Za-z0-9_-]*)\\s*\\(\\s*\\))\\s*(\\{)?');
const scanShLine = (raw) => {
  let out = '', hd = '', q = '';
  for (let i = 0; i < raw.length; i++) {
    const ch = raw[i];
    if (q === "'") { if (ch === "'") q = ''; continue; }
    if (q === '"') {
      if (ch === '\\') i++; else if (ch === '"') q = ''; continue;
    }
    if (ch === '\\') { i++; continue; }
    if (ch === "'" || ch === '"') { q = ch; continue; }
    if (ch === '#' && (i === 0 || /[\s;&|()]/.test(raw[i - 1]))) break;
    if (!hd && ch === '<' && raw[i + 1] === '<' && raw[i + 2] !== '<') {
      const m = raw.slice(i + 2).match(/^-?\s*['"]?([A-Za-z_]\w*)['"]?/);
      if (m) hd = m[1];
    } out += ch;
  }
  out = out.replace(/\$\{[^{}]*\}/g, '').replace(/\$\{[^{}]*\}/g, '');
  return { cl: out, hd };
};
const checkShFn = (f, text, errs) => {
  const ls = text.split(/\r?\n/);
  let hd = '', dep = 0, st = 0, nm = '', pnd = '', pLn = 0;
  for (let i = 0; i < ls.length; i++) {
    if (hd) { if (ls[i].trim() === hd) hd = ''; continue; }
    const r = scanShLine(ls[i]); if (r.hd) hd = r.hd;
    if (dep === 0) {
      const m = r.cl.match(SH_RE);
      if (m && m[3]) { nm = m[1] || m[2]; st = i + 1; pnd = ''; }
      else if (m) { pnd = m[1] || m[2]; pLn = i + 1; continue; }
      else if (pnd && /^\s*\{/.test(r.cl)) { nm = pnd; st = pLn; pnd = ''; }
      else { pnd = ''; continue; }
    }
    for (const ch of r.cl) {
      if (ch === '{') dep++;
      else if (ch === '}' && dep > 0 && --dep === 0 && (i + 1) - st + 1 > 40)
        errs.push(`fn-length: ${f}:${st} ${nm} ${(i + 1) - st + 1} > 40`);
    }
  }
};
const C_STRIP = new RegExp('"""[\\s\\S]*?"""|/\\*[\\s\\S]*?\\*/|//[^\\n]*|'
  + '<\\?(?:php|=)?|\\?>|\'(?:\\\\.|[^\'\\\\])*\'|'
  + '"(?:\\\\.|[^"\\\\])*"|`(?:\\\\.|[^`\\\\])*`', 'g');
const PHP_STRIP = new RegExp('#[^\\n]*|' + C_STRIP.source, 'g');
const fnMatch = (hdr) => {
  const nl = (idx) => (hdr.slice(0, idx).match(/\n/g) || []).length;
  const trim = hdr.trimEnd();
  if (/=>\s*$/.test(trim)) {
    const a = trim.match(
      /([A-Za-z_$]\w*)\s*=\s*(?:async\s+)?(?:\([^)]*\)|\w+)[^;]*=>\s*$/);
    return a ? { nm: a[1], off: nl(a.index) }
      : { nm: '<arrow>', off: nl(trim.lastIndexOf('=>')) };
  }
  const rp = trim.lastIndexOf(')'); if (rp < 0) return null;
  const post = trim.slice(rp + 1).trim();
  if (post && !/^(?::|throws\b)/.test(post)) return null;
  let d = 0, lp = -1;
  for (let i = rp; i >= 0; i--) {
    if (trim[i] === ')') d++;
    else if (trim[i] === '(' && --d === 0) { lp = i; break; }
  }
  if (lp < 0) return null;
  const pre = trim.slice(0, lp).trimEnd();
  if (/\bfunction\s*$/.test(pre))
    return { nm: '<anon>', off: nl(pre.lastIndexOf('function')) };
  let p2 = pre;
  if (p2.endsWith('>')) {
    let ad = 0, i = p2.length - 1;
    for (; i >= 0; i--) {
      if (p2[i] === '>') ad++;
      else if (p2[i] === '<' && --ad === 0) break;
    }
    if (i >= 0 && ad === 0) p2 = p2.slice(0, i).trimEnd();
  }
  const m = p2.match(/([A-Za-z_$]\w*)$/);
  if (!m || KW.has(m[1])) return null;
  const b = p2.slice(0, m.index);
  if (/@\s*$/.test(b) || TY.test(b) || /\bnew\s+[\w.$<>]*$/.test(b))
    return null;
  return { nm: m[1], off: nl(m.index) };
};
const checkCFn = (f, text, errs) => {
  const re = /\.php$/i.test(f) ? PHP_STRIP : C_STRIP;
  const s = text.replace(re, (m) => m.replace(/[^\n]/g, ' ')), stk = [];
  let ln = 1, hSt = 1, hdr = '', pd = 0, td = 0;
  for (const ch of s) {
    if (ch === '\n') {
      ln++; if (!hdr.trim()) { hdr = ''; hSt = ln; } else hdr += ch;
    } else if (ch === '(') { pd++; hdr += ch; }
    else if (ch === ')') { if (pd > 0) pd--; hdr += ch; }
    else if (pd > 0 || td > 0) {
      if (td > 0 && ch === '{') td++; else if (td > 0 && ch === '}') td--;
      hdr += ch;
    } else if (ch === ';') { hdr = ''; hSt = ln; }
    else if (ch === '{') {
      if (/\)\s*(?::\s*|:[^;]*[:|&<,(]\s*)$/.test(hdr) && !/=>\s*$/.test(hdr)) {
        td = 1; hdr += ch; continue;
      }
      const fm = fnMatch(hdr);
      stk.push(fm ? { nm: fm.nm, st: hSt + fm.off } : { nm: '', st: ln });
      hdr = ''; hSt = ln;
    } else if (ch === '}') {
      const t = stk.pop(), d = t ? ln - t.st + 1 : 0;
      if (t && t.nm && d > 40)
        errs.push(`fn-length: ${f}:${t.st} ${t.nm} ${d} > 40`);
      hdr = ''; hSt = ln;
    } else { hdr += ch; }
  }
};
let terms = [], blReal = '';
if (doPriv && blPath) {
  blReal = fs.realpathSync(blPath);
  terms = fs.readFileSync(blPath, 'utf8').split(/\r?\n/).map((l) => l.trim())
    .filter((l) => l && !l.startsWith('#')).map(norm);
  if (!terms.length) {
    console.error('privacy-encoding: empty'); process.exit(1);
  }
}
const top = cp.execFileSync('git', ['rev-parse', '--show-toplevel'])
  .toString('utf8').trim();
const files = cp.execFileSync('git',
  ['diff', '--cached', '--name-only', '-z', '--diff-filter=ACMR']
).toString('utf8').split('\0').filter(Boolean), errs = [];
for (const f of files) {
  const full = path.resolve(top, f);
  const fReal = fs.existsSync(full) ? fs.realpathSync(full) : full;
  if (doPriv && blReal && fReal === blReal) {
    errs.push(`privacy-encoding: refusing to stage blocklist (${f})`); continue;
  }
  const text = cp.execFileSync('git', ['show', ':' + f],
    { maxBuffer: 32e6 }).toString('utf8');
  if (doPriv && terms.length) {
    const pv = scanPriv(f, terms) || scanPriv(text, terms);
    if (pv) errs.push(`privacy-encoding: blocked ${f} (vector: ${pv})`);
  }
  if (doFn && !f.startsWith('reference/')) {
    if (/\.sh$/i.test(f)) checkShFn(f, text, errs);
    else if (/\.(java|ts|tsx|php)$/i.test(f)) checkCFn(f, text, errs);
  }
}
for (const e of errs) console.error(e);
process.exit(errs.length > 0 ? 1 : 0);
NODE_EOF
