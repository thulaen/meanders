#!/usr/bin/env bash
# Unit and integration tests for host-level allowlist egress proxy (B0.5-07).
# REQ: REQ-04-045
# REQ: REQ-04-077
# REQ: REQ-13-029
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
DIR=$(cd "${HERE}/.." && pwd -P)
NODE_BIN="${MEANDERS_NODE_BIN:-/srv/data/meanders/tools/node-24/bin/node}"
[ -x "$NODE_BIN" ] || NODE_BIN=$(command -v node)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-egress.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); }
bad() { printf 'FAIL: %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
assert_ok() { local m=$1; shift; if "$@" >/dev/null 2>&1; then ok
  else bad "$m"; fi; }
assert_fail() { local m=$1; shift; if "$@" >/dev/null 2>&1; then bad "$m"
  else ok; fi; }
assert_rc() { local exp=$1 m=$2 rc=0; shift 2; "$@" >/dev/null 2>&1 || rc=$?
  if [ "$rc" -eq "$exp" ]; then ok; else bad "${m} (rc=${rc} != ${exp})"; fi; }

"$NODE_BIN" - "${DIR}/egress-proxy.js" "${DIR}/proxy-allowlist.conf" \
  "$WORK" <<'NODE_EOF'
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const http = require('node:http'), net = require('node:net');
const mod = require(process.argv[2]);
const mainConf = process.argv[3], work = process.argv[4];
let n = 0; const t = (fn) => { fn(); n++; };

t(() => {
  const blocked = [
    '0.0.0.0', '0.1.2.3', '10.0.0.1', '10.255.255.254',
    '100.64.0.1', '100.127.255.254', '127.0.0.1', '127.255.255.254',
    '169.254.169.254', '169.254.0.1', '172.16.0.1', '172.31.255.254',
    '192.0.0.1', '192.0.2.1', '192.88.99.1', '192.168.0.1', '192.168.255.254',
    '198.18.0.1', '198.19.255.254', '198.51.100.1', '203.0.113.1',
    '224.0.0.1', '239.255.255.250', '240.0.0.1', '255.255.255.255',
    '::', '::1', 'fc00::1', 'fd12:3456::1', 'fe80::1', 'fe80::1%eth0',
    'fec0::1', 'ff02::1', '::ffff:192.168.0.1', '::ffff:c0a8:0001',
    '::ffff:8.8.8.8', '::ffff:127.0.0.1', '::192.168.0.1',
    '64:ff9b::10.0.0.1', '64:ff9b:1::192.168.0.1', '100::1',
    '2001:db8::1', '2001::1', '2001:2::1', '2001:10::1', '2001:20::1',
    '2002:c0a8:0001::1', '', null, 'not-an-ip', '1:2::3::4',
    '1:2:3:4:5:6:7:8::',
  ];
  for (const ip of blocked) assert.equal(mod.isBlockedIp(ip), true, String(ip));
  const allowed = [
    '1.1.1.1', '8.8.8.8', '9.255.255.254', '11.0.0.1', '93.184.216.34',
    '100.63.255.254', '100.128.0.1', '140.82.121.6', '172.15.255.254',
    '172.32.0.1', '192.167.255.254', '192.169.0.1', '2606:4700:4700::1111',
    '2001:4860:4860::8888', '2a00:1450:4009:815::200e',
  ];
  for (const ip of allowed) assert.equal(mod.isBlockedIp(ip), false, ip);
});
t(() => {
  assert.equal(mod.normalizeHost('API.GitHub.COM'), 'api.github.com');
  assert.equal(mod.normalizeHost('xn--bcher-kva.example'),
    'xn--bcher-kva.example');
  const bad = [
    '', null, 'localhost', 'foo.localhost', 'gw.local', 'db.internal',
    'box.lan', 'r.home', '1.0.168.192.in-addr.arpa', 'x.invalid',
    'a.localdomain', '127.0.0.1', '192.168.0.1', '2130706433', '0x7f000001',
    '0177.0.0.1', '127.1', '::1', '[::1]', 'api.github.com.', 'postgres',
    '*.github.com', 'u@api.github.com', 'a'.repeat(250) + '.com',
  ];
  for (const h of bad) assert.equal(mod.normalizeHost(h), null, String(h));
});
t(() => {
  assert.equal(mod.parsePort('1'), 1);
  assert.equal(mod.parsePort('443'), 443);
  assert.equal(mod.parsePort('65535'), 65535);
  for (const p of ['0', '65536', '0443', '-1', 'abc', '443a', ''])
    assert.equal(mod.parsePort(p), null, p);
});
t(() => {
  for (const b of ['127.0.0.1', '::1', '172.17.0.1', '172.31.5.1'])
    assert.equal(mod.validateBind(b), b);
  for (const b of ['0.0.0.0', '::', '192.168.0.163', '10.0.0.1', '172.15.0.1',
    '172.32.0.1', '172.16.0.2', '172.16.999.1', '172.16.001.1', '8.8.8.8'])
    assert.throws(() => mod.validateBind(b));
});
t(() => {
  const forum = path.join(work, 'forum.conf');
  fs.writeFileSync(forum, '# runtime\nforum.example.org\n', { mode: 0o640 });
  const al = mod.loadAllowlist(mainConf, forum);
  assert.equal(al.has('api.github.com:443'), true);
  assert.equal(al.has('oauth2.googleapis.com:443'), true);
  assert.equal(al.has('ssl.bing.com:443'), true);
  assert.equal(al.has('www.wikidata.org:443'), true);
  assert.equal(al.has('forum.example.org:443'), true);
  assert.equal(mod.loadAllowlist(mainConf, path.join(work, 'no.conf'))
    .has('api.github.com:443'), true);
  const empty = path.join(work, 'empty.conf');
  fs.writeFileSync(empty, '# only comments\n', { mode: 0o640 });
  assert.throws(() => mod.loadAllowlist(empty, ''));
  const big = path.join(work, 'big.conf');
  fs.writeFileSync(big, 'a.example.org\n'.repeat(5000), { mode: 0o640 });
  assert.throws(() => mod.loadAllowlist(big, ''), /unsafe allowlist file/);
  const ww = path.join(work, 'ww.conf');
  fs.writeFileSync(ww, 'api.github.com\n'); fs.chmodSync(ww, 0o666);
  assert.throws(() => mod.loadAllowlist(ww, ''), /unsafe allowlist file/);
  const sym = path.join(work, 'sym.conf'); fs.symlinkSync(mainConf, sym);
  assert.throws(() => mod.loadAllowlist(sym, ''), /unsafe allowlist file/);
  assert.throws(() => mod.loadAllowlist(mainConf, sym), /unsafe allowlist/);
  const ddir = path.join(work, 'dir.conf'); fs.mkdirSync(ddir, { mode: 0o750 });
  assert.throws(() => mod.loadAllowlist(ddir, ''), /unsafe allowlist file/);
  assert.throws(() => mod.parseAllowlistText('api.github.com:443:80'));
  assert.throws(() => mod.parseAllowlistText('*.googleapis.com'));
});
async function runProxyTests() {
  const logs = []; let pinnedConnect = null, slowConnects = 0;
  let releaseSlowDns = null;
  const backend = http.createServer((req, res) => {
    if (req.url.startsWith('/redir')) {
      res.writeHead(302, { location: 'http://127.0.0.1/secret' });
      return res.end('moved');
    }
    res.writeHead(200, {
      connection: 'keep-alive',
      'x-saw-auth': String(req.headers['proxy-authorization'] || 'none'),
      'x-saw-hop': String(req.headers['x-secret-hop'] || 'none'),
      'x-saw-host': String(req.headers.host || ''),
    });
    res.end('backend-ok');
  });
  await new Promise((r) => backend.listen(0, '127.0.0.1', r));
  const bPort = backend.address().port;
  const dnsMap = {
    'api.github.com': [{ address: '140.82.121.6', family: 4 }],
    'http-ok.example.org': [{ address: '93.184.216.34', family: 4 }],
    'rebind-lan.example.org': [{ address: '192.168.0.50', family: 4 }],
    'rebind-dual.example.org': [{ address: '93.184.216.34', family: 4 },
      { address: '127.0.0.1', family: 4 }],
    'rebind-v6.example.org': [{ address: '::ffff:10.0.0.1', family: 6 }],
    'rebind-ula.example.org': [{ address: 'fc00::1', family: 6 }],
    'rebind-ll.example.org': [{ address: 'fe80::1', family: 6 }],
    'rebind-nat64.example.org': [{ address: '64:ff9b::10.0.0.1', family: 6 }],
    'dns-empty.example.org': [],
    'up-err.example.org': [{ address: '93.184.216.34', family: 4 }],
  };
  const allowSet = new Set([
    'api.github.com:443', 'http-ok.example.org:8080', 'slow.example.org:443',
    'rebind-lan.example.org:443', 'rebind-dual.example.org:443',
    'rebind-v6.example.org:443', 'rebind-ula.example.org:443',
    'rebind-ll.example.org:443', 'rebind-nat64.example.org:443',
    'dns-fail.example.org:443', 'dns-empty.example.org:443',
    'up-err.example.org:443',
  ]);
  const srv = mod.createProxyServer({
    allowSet, log: (s) => logs.push(s),
    lookup: async (h) => {
      if (h === 'dns-fail.example.org') throw new Error('ENOTFOUND');
      if (h === 'slow.example.org') {
        await new Promise((r) => { releaseSlowDns = r; });
        return [{ address: '140.82.121.7', family: 4 }];
      }
      return dnsMap[h] || [];
    },
    connect: (o) => {
      if (o.host === '140.82.121.7') slowConnects++;
      pinnedConnect = o;
      if (o.host === '93.184.216.34' && o.port === 443)
        return net.connect({ host: '127.0.0.1', port: 1 });
      return net.connect({ host: '127.0.0.1', port: bPort });
    },
  });
  await new Promise((r) => srv.listen(0, '127.0.0.1', r));
  const pPort = srv.address().port;
  const rawReq = (payload) => new Promise((res) => {
    const s = net.connect(pPort, '127.0.0.1', () => s.write(payload));
    let out = ''; s.on('data', (d) => { out += d.toString('utf8'); });
    s.on('close', () => res(out));
  });
  const hz = await rawReq('GET /healthz HTTP/1.1\r\nHost: 127.0.0.1\r\n'
    + 'Connection: close\r\n\r\n');
  assert.match(hz, /^HTTP\/1\.1 200 /); assert.match(hz, /ok\n/); n++;
  for (const tgt of [
    '10.0.0.1:443', '172.16.0.1:443', '192.168.0.1:443', '127.0.0.1:443',
    '[::1]:443', '169.254.169.254:443', 'localhost:443', 'evil.example.org:443',
    'api.github.com:22', 'api.github.com:80', 'u@api.github.com:443',
    'oauth2.googleapis.com?code=SECRET_OAUTH&state=XYZ:443',
    'rebind-lan.example.org:443', 'rebind-dual.example.org:443',
    'rebind-v6.example.org:443', 'rebind-ula.example.org:443',
    'rebind-ll.example.org:443', 'rebind-nat64.example.org:443',
  ]) {
    const r = await rawReq(`CONNECT ${tgt} HTTP/1.1\r\nHost: ${tgt}\r\n\r\n`);
    assert.match(r, /^HTTP\/1\.1 403 /, `expected 403 for ${tgt}: ${r}`); n++;
  }
  for (const tgt of ['dns-fail.example.org:443', 'dns-empty.example.org:443',
    'up-err.example.org:443']) {
    const r = await rawReq(`CONNECT ${tgt} HTTP/1.1\r\nHost: ${tgt}\r\n\r\n`);
    assert.match(r, /^HTTP\/1\.1 502 /, `expected 502 for ${tgt}: ${r}`); n++;
  }
  const rstSock = net.connect(pPort, '127.0.0.1', () => {
    rstSock.write('CONNECT slow.example.org:443 HTTP/1.1\r\n'
      + 'Host: slow.example.org\r\n\r\n');
  });
  while (!releaseSlowDns) await new Promise((r) => setImmediate(r));
  rstSock.resetAndDestroy();
  await new Promise((r) => setTimeout(r, 30));
  releaseSlowDns();
  await new Promise((r) => setTimeout(r, 30));
  assert.equal(slowConnects, 0); n++;
  const okTun = await new Promise((res) => {
    const s = net.connect(pPort, '127.0.0.1', () => {
      s.write('CONNECT api.github.com:443 HTTP/1.1\r\n'
        + 'Host: api.github.com\r\n\r\n');
    });
    let buf = '', sent = false;
    s.on('data', (d) => {
      buf += d.toString('utf8');
      if (!sent && buf.includes('200 Connection Established')) {
        sent = true;
        s.write('GET /ok HTTP/1.1\r\nHost: api.github.com\r\n'
          + 'Connection: close\r\n\r\n');
      }
    });
    s.on('close', () => res(buf));
  });
  assert.match(okTun, /^HTTP\/1\.1 200 Connection Established/);
  assert.match(okTun, /backend-ok/);
  assert.deepEqual(pinnedConnect,
    { host: '140.82.121.6', port: 443, family: 4 }); n++;
  for (const u of [
    'http://192.168.0.1/', 'http://127.0.0.1:80/', 'http://169.254.169.254/',
    'http://user:pass@http-ok.example.org:8080/',
    'http://:@http-ok.example.org:8080/', 'http://api.github.com/',
    'https://api.github.com/', '/not-healthz',
  ]) {
    const r = await rawReq(`GET ${u} HTTP/1.1\r\nHost: x\r\n\r\n`);
    assert.match(r, /^HTTP\/1\.1 403 /, `expected 403 for ${u}: ${r}`); n++;
  }
  const hOk = await rawReq(
    'GET http://http-ok.example.org:8080/p?code=SECRET_OAUTH HTTP/1.1\r\n'
    + 'Host: evil-fronted.example\r\nConnection: close, X-Secret-Hop\r\n'
    + 'X-Secret-Hop: leaked-val\r\nProxy-Authorization: Basic abc\r\n\r\n');
  assert.match(hOk, /^HTTP\/1\.1 200 /);
  assert.match(hOk, /x-saw-auth: none/i);
  assert.match(hOk, /x-saw-hop: none/i);
  assert.match(hOk, /x-saw-host: http-ok\.example\.org:8080/i);
  assert.equal(/connection:\s*keep-alive/i.test(hOk), false);
  assert.match(hOk, /backend-ok/); n++;
  const hRedir = await rawReq(
    'GET http://http-ok.example.org:8080/redir HTTP/1.1\r\n'
    + 'Host: http-ok.example.org:8080\r\nConnection: close\r\n\r\n');
  assert.match(hRedir, /^HTTP\/1\.1 302 /); n++;
  const joinedLogs = logs.join('\n');
  assert.equal(joinedLogs.includes('SECRET_OAUTH'), false);
  assert.equal(joinedLogs.includes('state=XYZ'), false);
  assert.equal(joinedLogs.includes('Basic abc'), false);
  assert.equal(joinedLogs.includes('"reason":"syntax"'), true); n++;
  await new Promise((r) => srv.close(r));
  await new Promise((r) => backend.close(r));
  console.log(`js-tests: ${n} passed`);
}
runProxyTests().catch((e) => { console.error(e); process.exit(1); });
NODE_EOF

test_setup_args() {
  local s="${DIR}/setup-egress-proxy.sh" r="${WORK}/root"
  assert_rc 2 "no args" bash "$s"
  assert_rc 2 "multi mode" bash "$s" --install --verify --root "$r"
  assert_rc 2 "bad opt" bash "$s" --nope
  assert_rc 2 "root slash" bash "$s" --verify --root /
  assert_rc 2 "bad DATA_ROOT .." env MEANDERS_DATA_ROOT="/srv/../srv/data" \
    bash "$s" --verify --root "$r"
  assert_rc 2 "bad DATA_ROOT //" env MEANDERS_DATA_ROOT="/srv//data" \
    bash "$s" --verify --root "$r"
  assert_rc 2 "bad PROXY_USER" env MEANDERS_PROXY_USER="bad;user" \
    bash "$s" --verify --root "$r"
  assert_rc 2 "bad PROXY_PORT 1023" env MEANDERS_PROXY_PORT=1023 \
    bash "$s" --verify --root "$r"
  assert_rc 2 "bad PROXY_PORT high" env MEANDERS_PROXY_PORT=70000 \
    bash "$s" --verify --root "$r"
  assert_rc 2 "unsafe bind 0.0.0.0" env MEANDERS_PROXY_BIND=0.0.0.0 \
    bash "$s" --verify --root "$r"
  assert_rc 2 "unsafe bind LAN" env MEANDERS_PROXY_BIND=192.168.0.163 \
    bash "$s" --verify --root "$r"
  assert_rc 2 "bad bridge 999" env MEANDERS_PROXY_BIND=172.16.999.1 \
    bash "$s" --verify --root "$r"
}

test_setup_sandbox() {
  local s="${DIR}/setup-egress-proxy.sh" r="${WORK}/root" r2="${WORK}/r2"
  mkdir -p "$r" "$r2"
  assert_ok "sandbox install" bash "$s" --install --root "$r"
  assert_ok "sandbox verify" bash "$s" --verify --root "$r"
  assert_ok "install ::1 override" env MEANDERS_PROXY_BIND=::1 \
    MEANDERS_PROXY_PORT=4128 bash "$s" --install --root "$r2"
  assert_ok "verify ::1 override" env MEANDERS_PROXY_BIND=::1 \
    MEANDERS_PROXY_PORT=4128 bash "$s" --verify --root "$r2"
  local sv="${r}/etc/systemd/system/meanders-egress-proxy.service"
  local nf="${r}/etc/meanders/egress-proxy.nft"
  local cfg="${r}/srv/data/meanders/config"
  local fa="${cfg}/egress-forum-allowlist.conf"
  cp "$sv" "${sv}.bak"; sed -i '/NoNewPrivileges=yes/d' "$sv"
  assert_fail "missing NoNewPrivileges" bash "$s" --verify --root "$r"
  mv "${sv}.bak" "$sv"
  cp "$sv" "${sv}.bak"; sed -i '/Requires=meanders-egress-proxy-nft/d' "$sv"
  assert_fail "missing Requires nft" bash "$s" --verify --root "$r"
  mv "${sv}.bak" "$sv"
  cp "$nf" "${nf}.bak"; sed -i 's/192\.168\.0\.0\/16/198.51.100.0\/24/' "$nf"
  assert_fail "missing RFC1918 in nft" bash "$s" --verify --root "$r"
  mv "${nf}.bak" "$nf"
  cp "$nf" "${nf}.bak"; sed -i 's/ip6 daddr != 2000::\/3 drop//' "$nf"
  assert_fail "missing IPv6 GUA in nft" bash "$s" --verify --root "$r"
  mv "${nf}.bak" "$nf"
  chmod 0666 "$nf"
  assert_fail "world-writable nft" bash "$s" --verify --root "$r"
  chmod 0644 "$nf"
  mv "$nf" "${nf}.orig"; ln -s "${nf}.orig" "$nf"
  local sym_out; sym_out=$(bash "$s" --verify --root "$r" 2>&1 || true)
  if printf '%s\n' "$sym_out" | grep -q 'bad file:'; then ok
  else bad "symlink nft did not trigger bad file"; fi
  rm -f "$nf"; mv "${nf}.orig" "$nf"
  printf '192.168.0.1\n' > "$fa"; chmod 0640 "$fa"
  assert_fail "bad forum allowlist" bash "$s" --verify --root "$r"
  rm -f "$fa"
  assert_ok "sandbox verify restored" bash "$s" --verify --root "$r"
}

test_setup_sandbox
test_setup_args
printf 'test-egress-proxy: %d shell assertions passed, %d failed\n' \
  "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
