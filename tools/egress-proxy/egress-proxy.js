#!/usr/bin/env node
// Host-level allowlist HTTP/CONNECT egress proxy (B0.5-07, Gap 253).
// REQ: REQ-04-045
// REQ: REQ-04-077
// REQ: REQ-13-029
'use strict';
const fs = require('node:fs'), http = require('node:http');
const net = require('node:net'), dns = require('node:dns');
const BAD_TLD = new Set(
  'localhost local internal lan home arpa invalid localdomain'.split(' '));
const HOP = new Set(('connection keep-alive proxy-authenticate te trailers'
  + ' proxy-authorization proxy-connection transfer-encoding upgrade')
  .split(' '));
const LBL = /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/;
const TLD = /^(?:[a-z]{2,63}|xn--[a-z0-9-]{2,59})$/;
const CONN_RE = /^[A-Za-z0-9.-]+:[1-9][0-9]{0,4}$/;
const parseV4 = (ip) => (net.isIPv4(ip) ? ip.split('.').map(Number) : null);
const isBlockedV4 = (ip) => { const p = parseV4(ip);
  if (!p || p.length !== 4) return true; const [a, b, c] = p;
  return a === 0 || a === 10 || a === 127 || a >= 224
    || (a === 169 && b === 254) || (a === 100 && b >= 64 && b <= 127)
    || (a === 172 && b >= 16 && b <= 31) || (a === 203 && b === 0 && c === 113)
    || (a === 192 && (b === 168 || (b === 0 && (c === 0 || c === 2))
      || (b === 88 && c === 99)))
    || (a === 198 && (b === 18 || b === 19 || (b === 51 && c === 100))); };
const expandV6 = (raw) => { let s = raw.toLowerCase();
  if (s.includes('%') || s.split('::').length > 2) return null;
  const lc = s.lastIndexOf(':');
  if (lc >= 0 && s.slice(lc + 1).includes('.')) {
    const v4 = parseV4(s.slice(lc + 1)); if (!v4) return null;
    s = `${s.slice(0, lc)}:${((v4[0] << 8) | v4[1]).toString(16)}:`
      + `${((v4[2] << 8) | v4[3]).toString(16)}`; }
  const [lhs, rhs] = s.split('::'), lp = lhs ? lhs.split(':') : [];
  const rp = rhs !== undefined ? (rhs ? rhs.split(':') : []) : null;
  if (rp && lp.length + rp.length >= 8) return null;
  const ps = rp ? [...lp, ...Array(8 - lp.length - rp.length).fill('0'),
    ...rp] : lp;
  return ps.length === 8 && ps.every((h) => /^[0-9a-f]{1,4}$/.test(h))
    ? ps.map((h) => parseInt(h, 16)) : null; };
const isBlockedV6 = (ip) => { const g = expandV6(ip);
  if (!g || (g[0] & 0xe000) !== 0x2000 || g[0] === 0x2002) return true;
  return g[0] === 0x2001 && (g[1] === 0 || g[1] === 0x0db8
    || (g[1] === 2 && g[2] === 0) || (g[1] & 0xfff0) === 0x10
    || (g[1] & 0xfff0) === 0x20); };
const isBlockedIp = (ip) => ((typeof ip !== 'string' || !ip) ? true
  : (net.isIPv4(ip) ? isBlockedV4(ip)
    : (net.isIPv6(ip) ? isBlockedV6(ip) : true)));
const normalizeHost = (raw) => { if (typeof raw !== 'string') return null;
  const h = raw.toLowerCase(), ls = h.split('.'), tld = ls[ls.length - 1];
  return h && h.length <= 253 && net.isIP(h) === 0 && ls.length >= 2
    && ls.every((l) => LBL.test(l)) && TLD.test(tld) && !BAD_TLD.has(tld)
    ? h : null; };
const parsePort = (raw) => (/^[1-9][0-9]{0,4}$/.test(String(raw))
  && Number(raw) <= 65535) ? Number(raw) : null;
const parseAllowlistText = (text) => { const out = new Set();
  for (const line of String(text).split(/\r?\n/)) {
    const t = line.replace(/#.*$/, '').trim(); if (!t) continue;
    const ps = t.split(':'), host = ps.length <= 2 ? normalizeHost(ps[0]) : 0;
    const port = ps.length === 2 ? parsePort(ps[1]) : 443;
    if (!host || !port) throw new Error(`invalid allowlist entry: ${t}`);
    out.add(`${host}:${port}`); } return out; };
const readSafeFile = (p, opt) => {
  let fd; try { fd = fs.openSync(p, fs.constants.O_RDONLY
    | fs.constants.O_NOFOLLOW); } catch (e) {
    if (opt && e && e.code === 'ENOENT') return null;
    if (e && e.code === 'ELOOP') throw new Error(`unsafe allowlist file: ${p}`);
    throw e; }
  try { const st = fs.fstatSync(fd);
    if (!st.isFile() || (st.mode & 0o002) || st.size > 65536)
      throw new Error(`unsafe allowlist file: ${p}`);
    return fs.readFileSync(fd, 'utf8'); } finally { fs.closeSync(fd); } };
const loadAllowlist = (m, x) => {
  const al = parseAllowlistText(readSafeFile(m, false));
  if (!al.size) throw new Error('empty allowlist');
  const t = x ? readSafeFile(x, true) : null;
  if (t) for (const k of parseAllowlistText(t)) al.add(k); return al; };
const validateBind = (h) => { const p = parseV4(h);
  if (h === '127.0.0.1' || h === '::1' || (p && p[0] === 172 && p[1] >= 16
    && p[1] <= 31 && p[3] === 1)) return h;
  throw new Error(`refusing unsafe bind address: ${h}`); };
const cleanHdrs = (src, hv) => { const drop = new Set(HOP), out = {};
  for (const x of String(src.connection || '').split(','))
    if (x.trim()) drop.add(x.trim().toLowerCase());
  for (const [k, v] of Object.entries(src)) { const lk = k.toLowerCase();
    if (!drop.has(lk) && (!hv || lk !== 'host')) out[k] = v; }
  if (hv) out.host = hv; return out; };
const audit = (fn, ev) => fn(JSON.stringify({ ts: new Date().toISOString(),
  ...ev }));
const endSock = (s, c, m) => !s.destroyed && s.end(
  `HTTP/1.1 ${c} ${m}\r\nConnection: close\r\n\r\n`);
const replyErr = (r, c) => { if (!r.headersSent) r.writeHead(c,
  { connection: 'close' }); r.end(c === 403 ? 'Forbidden\n' : 'Bad\n'); };
const logDeny = (o, m, r) => audit(o.log, { method: m, decision: 'DENY',
  reason: r.reason, ...(r.host ? { host: r.host, port: r.port } : {}) });
const logOk = (o, m, r) => audit(o.log, { method: m, host: r.host, port: r.port,
  ip: r.ip, decision: 'ALLOW', reason: 'ok' });
async function evaluateTarget(hostRaw, portRaw, allowSet, lookupFn) {
  const host = normalizeHost(hostRaw), port = parsePort(portRaw);
  if (!host || !port) return { ok: false, code: 403, reason: 'bad_target' };
  if (!allowSet.has(`${host}:${port}`))
    return { ok: false, code: 403, reason: 'not_allowlisted', host, port };
  let a; try { a = await lookupFn(host, { all: true, verbatim: true }); }
  catch { return { ok: false, code: 502, reason: 'dns_error', host, port }; }
  if (!Array.isArray(a) || !a.length)
    return { ok: false, code: 502, reason: 'dns_empty', host, port };
  if (a.some((x) => !x || isBlockedIp(x.address)))
    return { ok: false, code: 403, reason: 'blocked_ip', host, port };
  const c = a.find((x) => x.family === 4) || a[0];
  return { ok: true, host, port, ip: c.address, family: c.family }; }
function handleConnect(req, sock, head, o) {
  let up = null, est = false; const raw = String(req.url || '');
  sock.on('error', () => { if (up) up.destroy(); });
  sock.on('close', () => { if (up) up.destroy(); });
  if (!CONN_RE.test(raw)) { audit(o.log, { method: 'CONNECT', decision: 'DENY',
    reason: 'syntax' }); return endSock(sock, 403, 'Forbidden'); }
  const [h, p] = raw.split(':');
  evaluateTarget(h, p, o.allowSet, o.lookup).then((r) => {
    if (sock.destroyed) return;
    if (!r.ok) { logDeny(o, 'CONNECT', r);
      return endSock(sock, r.code, r.code === 403 ? 'Forbidden' : 'Bad'); }
    logOk(o, 'CONNECT', r);
    up = o.connect({ host: r.ip, port: r.port, family: r.family });
    up.setTimeout(o.timeoutMs, () => up.destroy());
    sock.setTimeout(o.timeoutMs, () => sock.destroy());
    up.on('connect', () => { est = true;
      sock.write('HTTP/1.1 200 Connection Established\r\n\r\n');
      if (head && head.length) up.write(head); up.pipe(sock); sock.pipe(up); });
    up.on('error', () => (est ? sock.destroy() : endSock(sock, 502, 'Bad')));
    up.on('close', () => sock.destroy());
  }).catch(() => endSock(sock, 502, 'Bad Gateway')); }
function handleHttp(req, res, o) {
  if (req.method === 'GET' && req.url === '/healthz') {
    res.writeHead(200); return res.end('ok\n'); }
  const raw = String(req.url || ''); let u, up = null;
  try { u = new URL(raw); } catch { u = null; }
  if (!u || u.protocol !== 'http:' || u.username || u.password
    || /^http:\/\/[^/?#]*@/.test(raw)) { audit(o.log, { method: req.method,
      decision: 'DENY', reason: 'url' }); return replyErr(res, 403); }
  const port = u.port || '80';
  res.on('close', () => { if (up && !res.writableEnded) up.destroy(); });
  evaluateTarget(u.hostname, port, o.allowSet, o.lookup).then((r) => {
    if (res.destroyed) return;
    if (!r.ok) { logDeny(o, req.method, r); return replyErr(res, r.code); }
    logOk(o, req.method, r);
    up = o.request({ host: r.ip, port: r.port, family: r.family,
      method: req.method, path: `${u.pathname}${u.search}`,
      headers: cleanHdrs(req.headers, u.host), timeout: o.timeoutMs,
      createConnection: (c) => o.connect({ host: c.host, port: c.port,
        family: c.family }) },
    (ur) => { res.writeHead(ur.statusCode || 502, cleanHdrs(ur.headers, ''));
      ur.pipe(res); });
    up.on('timeout', () => up.destroy(new Error('timeout')));
    up.on('error', () => replyErr(res, 502)); req.pipe(up);
  }).catch(() => replyErr(res, 502)); }
function createProxyServer(cfg) {
  const o = { allowSet: cfg.allowSet, timeoutMs: cfg.timeoutMs || 30000,
    lookup: cfg.lookup || ((h, x) => dns.promises.lookup(h, x)),
    connect: cfg.connect || ((x) => net.connect(x)),
    request: cfg.request || ((x, cb) => http.request(x, cb)),
    log: cfg.log || ((s) => process.stdout.write(`${s}\n`)) };
  const s = http.createServer((q, r) => handleHttp(q, r, o));
  s.on('connect', (q, k, h) => handleConnect(q, k, h, o));
  s.maxConnections = cfg.maxConnections || 128; s.headersTimeout = 10000;
  s.requestTimeout = o.timeoutMs; return s; }
function main() {
  const e = process.env, al = loadAllowlist(e.MEANDERS_ALLOWLIST
    || '/etc/meanders/proxy-allowlist.conf', e.MEANDERS_FORUM_ALLOW || '');
  if (process.argv.includes('--check-config'))
    return process.stdout.write(`allowlist_ok count=${al.size}\n`);
  const b = validateBind(e.MEANDERS_PROXY_BIND || '127.0.0.1');
  const p = parsePort(e.MEANDERS_PROXY_PORT || '3128');
  if (!p) throw new Error('invalid MEANDERS_PROXY_PORT');
  const s = createProxyServer({ allowSet: al }), stop = () => s.close(() =>
    process.exit(0));
  s.listen(p, b, () => audit((x) => process.stdout.write(`${x}\n`),
    { event: 'listen', bind: b, port: p, allow_count: al.size }));
  process.on('SIGTERM', stop); process.on('SIGINT', stop); }
if (require.main === module) main();
module.exports = { isBlockedIp, normalizeHost, parsePort, parseAllowlistText,
  loadAllowlist, validateBind, evaluateTarget, createProxyServer };
