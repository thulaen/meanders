// Tier 3 commit-diff rules: check-staged, anti-cheat, fn-length, Gap 193.
// REQ: REQ-15-069
// REQ: REQ-33-001

import { domainToUnicode } from "node:url";

export type CommitDiffFile = Readonly<{
  path: string; content: string; addedLines: readonly string[];
}>;

const OS_PATH_RE = new RegExp(
  "(CACHE|TMPDIR|GRADLE_USER_HOME|COMPOSER_HOME|npm_config_cache)" +
    "[A-Z_]*=[\"']?(/tmp|/var|/home|/root|~)");
const TMPFS_RE = new RegExp(
  "(^|[\\s\"'-])TMPDIR=[\"']?/tmp(/[^\\s\"']*)?[\"']?", "g");
const SECRET_RE = new RegExp(
  "BEGIN (RSA|OPENSSH|EC|PGP) PRIVATE KEY" +
    "|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,}");
const CHEAT_RE = new RegExp(
  "[@](Disabled|Ignore)|//\\s*CHECKSTYLE:" +
    "OFF|catch\\s*\\([^)]*\\)\\s*\\{\\s*\\}");
const SUPPRESS_RE = new RegExp("[@]" + "SuppressWarnings");
const APPROVED_RE = /\/\/\s*(APPROVED:|ADR-[0-9]{4})/;
const SLEEP_RE = new RegExp("Thread" + "\\.sleep");
const NON_FN_KW =
  /^\s*(?:\}\s*)?(?:if|else|for|while|switch|catch|try|do|finally)\b/;
const FN_HDR_RE = /(?:=>|\))\s*(?::[^;]+|throws\b[^;]+)?$/;
const SH_FN_RE = /^\s*(?:function\s+[A-Za-z_]\w*|[A-Za-z_]\w*\s*\(\s*\))\s*\{/;
const STR_CMT_RE = new RegExp(
  "/\\*[\\s\\S]*?\\*/|//[^\\n]*|'(?:\\\\.|[^'\\\\])*'" +
    "|\"(?:\\\\.|[^\"\\\\])*\"|`(?:\\\\.|[^`\\\\])*`", "g");

export function lineLimitFor(filePath: string): number {
  const p = filePath.toLowerCase();
  if (/^pipeline\/.*\.ts$/.test(p)) return 400;
  if (/\.(java|ts|tsx|php)$/.test(p)) return 300;
  return /\.(kt|kts|gradle|js|css|sql|sh)$/.test(p) ? 400 : 0;
}
export function isContainerConfig(filePath: string): boolean {
  const p = filePath.toLowerCase();
  const base = p.slice(p.lastIndexOf("/") + 1);
  return base.startsWith("dockerfile") || base.endsWith(".dockerfile") ||
    /^compose\/.*\.ya?ml$/.test(p) || /docker-compose.*\.ya?ml$/.test(p);
}
export function isTestFile(filePath: string): boolean {
  const p = filePath.toLowerCase();
  return p.startsWith("test/") || p.includes("/test/") ||
    p.includes("/tests/") || p.includes(".test.") || p.includes(".spec.") ||
    filePath.endsWith("Test.java") || filePath.endsWith("Spec.java");
}
export function parsePrivacyBlocklist(raw: string): string[] {
  const terms = raw.split(/\r?\n/).map((l) => l.trim())
    .filter((l) => l.length > 0 && !l.startsWith("#"));
  if (terms.length === 0) throw new Error("empty privacy blocklist");
  return terms;
}

function checkShFnLen(file: CommitDiffFile): string[] {
  const errs: string[] = [];
  let dep = 0, start = 0;
  for (const [i, raw] of file.content.split(/\r?\n/).entries()) {
    const ln = raw.replace(/(?:^|\s)#.*$/, "");
    if (dep === 0 && SH_FN_RE.test(ln)) start = i + 1;
    if (start === 0) continue;
    for (const ch of ln) {
      if (ch === "{") dep++;
      else if (ch === "}" && dep > 0 && --dep === 0) {
        if (i + 1 - start + 1 > 40)
          errs.push(`fn-length > 40 lines: ${file.path}:${start}`);
        start = 0;
      }
    }
  }
  return errs;
}
function checkCFnLen(file: CommitDiffFile): string[] {
  const errs: string[] = [];
  const stripped = file.content.replace(STR_CMT_RE, (m) =>
    m.replace(/[^\n]/g, " "));
  const stk: Array<{ s: number; fn: boolean }> = [];
  for (const [i, ln] of stripped.split(/\r?\n/).entries()) {
    for (let pos = 0; pos < ln.length; pos++) {
      const ch = ln[pos];
      if (ch === "{" ) {
        const pre = ln.slice(0, pos);
        const fn = FN_HDR_RE.test(pre) && !NON_FN_KW.test(pre);
        stk.push({ s: i + 1, fn });
      } else if (ch === "}" && stk.length > 0) {
        const top = stk.pop()!;
        if (top.fn && i + 1 - top.s + 1 > 40)
          errs.push(`fn-length > 40 lines: ${file.path}:${top.s}`);
      }
    }
  }
  return errs;
}
function checkLineRules(
  raw: string, path: string, code: boolean, test: boolean, ctr: boolean,
): string[] {
  const errs: string[] = [];
  const clean = ctr ? raw.replace(TMPFS_RE, "$1") : raw;
  if (OS_PATH_RE.test(clean)) errs.push(`os-drive path: ${path}`);
  if (SECRET_RE.test(raw)) errs.push(`possible secret: ${path}`);
  if (code && CHEAT_RE.test(raw)) errs.push(`anti-cheating: ${path}`);
  if (code && SUPPRESS_RE.test(raw) && !APPROVED_RE.test(raw))
    errs.push(`unapproved suppression: ${path}`);
  if (code && test && SLEEP_RE.test(raw)) errs.push(`sleep in test: ${path}`);
  return errs;
}

function decodeLayers(text: string): string {
  const cp = (n: number): string =>
    n <= 0x10ffff ? String.fromCodePoint(n) : "";
  const decUrl = (s: string): string => s.replace(/(?:%[0-9a-f]{2})+/gi, (m) =>
    Buffer.from(m.slice(1).split("%").map((h) => parseInt(h, 16)))
      .toString("utf8"));
  const decEnt = (s: string): string => s
    .replace(/&#(\d+);/g, (_, d: string) => cp(Number(d)))
    .replace(/&#x([0-9a-f]+);|\\x([0-9a-f]{2})/gi,
      (_, a: string, b: string) => cp(parseInt(a || b, 16)))
    .replace(/\\u\{([0-9a-f]{1,6})\}|\\u([0-9a-f]{4})/gi,
      (_, a: string, b: string) => cp(parseInt(a || b, 16)));
  let cur = text;
  for (let i = 0; i < 4; i++) {
    const nxt = decEnt(decUrl(cur));
    if (nxt === cur) break;
    cur = nxt;
  }
  const puny = cur.replace(
    /(?:[a-z0-9-]+\.)*xn--[a-z0-9-]+(?:\.[a-z0-9-]+)*/gi, domainToUnicode);
  return `${cur}\n${puny}\n${puny.replace(/<[^>]+>/g, "")}`;
}
function decodeB64All(text: string): string {
  const joined = text.replace(
    /([A-Za-z0-9+/_-]{8,})[ \t]*\r?\n[ \t]*(?=[A-Za-z0-9+/_-])/g, "$1");
  const out: string[] = [];
  for (const m of joined.match(/[A-Za-z0-9+/_-]{6,}={0,2}/g) ?? []) {
    const c = m.replace(/-/g, "+").replace(/_/g, "/").replace(/=+$/, "");
    for (let sh = 0; sh < 4; sh++) {
      const r = "A".repeat(sh) + c;
      const pad = "=".repeat((4 - (r.length % 4)) % 4);
      out.push(decodeLayers(Buffer.from(r + pad, "base64").toString("utf8")));
    }
  }
  return out.join("\n");
}
function hasPrivacyHit(text: string, terms: readonly string[]): boolean {
  if (terms.length === 0) return false;
  const norm = (s: string): string => s.normalize("NFC").toLowerCase();
  const layers = decodeLayers(text);
  const hay = norm(`${text}\n${layers}\n${decodeB64All(layers)}`);
  return terms.some((t) => hay.includes(norm(t)));
}

export function evaluateCommitDiff(
  files: readonly CommitDiffFile[], privacyTerms: readonly string[] = [],
): string[] {
  const errs: string[] = [];
  const terms = privacyTerms.filter((t) => t.trim().length > 0);
  for (const f of files) {
    if (f.path.startsWith("reference/")) continue;
    const lines = f.content.split(/\r?\n/);
    if (/\.pyw?$/i.test(f.path) || /^#!.*python/i.test(lines[0]!))
      errs.push(`python forbidden: ${f.path}`);
    const lim = lineLimitFor(f.path);
    if (lim > 0) {
      const n = f.content.endsWith("\n") ? lines.length - 1 : lines.length;
      if (n > lim) errs.push(`line limit ${lim} exceeded: ${f.path}`);
      if (lines.some((l) => l.length > 80))
        errs.push(`line over 80 chars: ${f.path}`);
    }
    if (/\.(java|ts|tsx|php)$/i.test(f.path)) errs.push(...checkCFnLen(f));
    else if (/\.sh$/i.test(f.path)) errs.push(...checkShFnLen(f));
    const code = /\.(java|ts|tsx|php)$/i.test(f.path);
    const test = isTestFile(f.path);
    const ctr = isContainerConfig(f.path);
    for (const raw of f.addedLines)
      errs.push(...checkLineRules(raw, f.path, code, test, ctr));
    if (hasPrivacyHit(`${f.path}\n${f.content}`, terms))
      errs.push(`privacy violation: ${f.path}`);
  }
  return errs;
}
export const extractAddedLines = (diff: string): string[] =>
  diff.split(/\r?\n/).filter((l) => l.startsWith("+") && !l.startsWith("+++"))
    .map((l) => l.slice(1));
