// Shared Tier 3 changed-module 4-language target classifier and budget guard.
// REQ: REQ-15-041
// REQ: REQ-15-113
// REQ: REQ-15-114
// REQ: REQ-15-120
// REQ: REQ-29-004
// REQ: REQ-33-001
import { type GateCommandPlan, type StepExecution } from "./readiness.js";

export const TIER3_BUDGET_SECONDS = 2700;
export type MutationLang = "java" | "ts" | "php" | "shell";
export type QualityTarget = Readonly<{ lang: MutationLang; moduleKey: string;
  plan: GateCommandPlan; reportPath?: string }>;
export type QualityExecution = StepExecution & Readonly<{
  reportContent?: string }>;
export type QualityExecutor = (
  plan: GateCommandPlan, reportPath?: string) => Promise<QualityExecution>;

const reqs = () => ["REQ-15-041", "REQ-15-113", "REQ-15-114",
  "REQ-15-120", "REQ-29-004", "REQ-33-001"] as const;
const ciEnv = () => ({ LC_ALL: "C.UTF-8", MEANDERS_CI: "1" } as const);
const hookTgts = () => new Set(["check-commit-msg", "review-receipt",
  "readiness/common", "check-staged", "readiness/rules-r13", "check-readiness",
  "readiness/rules-r14", "check-heavy-gate", "check-privacy-encoding",
].map((s) => `tools/hooks/${s}.sh`));
const shAlias = (b: string) => ({
  "meanders-receiptd": "receiptd",
  "meanders-ci-slice-guard": "docker-cgroups",
  "pgbackrest-ssh-filter": "backup-layout",
  "verify-host": "harden-os",
})[b];

export function validateRelPath(raw: string): string {
  const p = raw.trim();
  if (!p || p.startsWith("/") || p.includes("\\") || /[\r\n\0]/.test(p) ||
      p.split("/").includes("..")) throw new Error(`invalid path: ${raw}`);
  return p;
}
export function validateBudgetSeconds(raw = TIER3_BUDGET_SECONDS) {
  if (!Number.isFinite(raw) || raw <= 0 || raw > TIER3_BUDGET_SECONDS)
    throw new Error(`invalid runtime budget seconds: ${String(raw)}`);
  return raw;
}
export function resolveShellStem(p: string): string {
  const b = p.slice(p.lastIndexOf("/") + 1).replace(/\.sh$/, "");
  return shAlias(b) ?? b.replace(/^(?:setup|verify|test|mutate)-/, "");
}
export function parseJsonObj(
  raw: string, key: string, label: string,
): Record<string, unknown> {
  let doc: unknown;
  try { doc = JSON.parse(raw); }
  catch { throw new Error(`malformed ${label}`); }
  const v = (doc as Record<string, unknown> | null)?.[key];
  if (!v || typeof v !== "object" || Array.isArray(v))
    throw new Error(`${label} missing ${key} object`);
  return v as Record<string, unknown>;
}
export async function runBudgeted<T, R>(
  items: readonly T[], budgetSec: number, clock: () => number,
  startMs: number, runOne: (item: T) => Promise<R>,
) {
  const steps: R[] = [], over = () => (clock() - startMs) / 1000 > budgetSec;
  let budgetExceeded = false;
  for (const item of items) {
    if (over()) { budgetExceeded = true; break; }
    steps.push(await runOne(item));
    if (over()) { budgetExceeded = true; break; }
  }
  return { steps, elapsedSeconds: Math.max(0, (clock() - startMs) / 1000),
    budgetExceeded };
}
const javaPkg = (p: string, fb: string): string => {
  const m = /\/src\/(?:main|test)\/java\/(.+)\/[^/]+\.java$/.exec(p);
  return m?.[1] ? `${m[1].replace(/\//g, ".")}.*` : fb;
};
interface ModAcc {
  jA: Set<string>; jM: Set<string>; hk: Set<string>; sh: Set<string>;
  hasPipe: boolean; hasFront: boolean; hasPhp: boolean;
}
function classifyJavaPath(p: string, a: ModAcc): boolean {
  if (p.startsWith("backend/aegis/") && p.endsWith(".java"))
    return a.jA.add(javaPkg(p, "org.meanders.aegis.*")), true;
  if (p.startsWith("backend/") &&
      (p.endsWith(".java") || p === "backend/build.gradle.kts"))
    return a.jM.add(javaPkg(p, "org.meanders.*")), true;
  return false;
}
function classifyWebPath(p: string, a: ModAcc): boolean {
  if (/^pipeline\/.*(?:\.ts|vitest\.config\.mjs|stryker\.config\.json)$/
    .test(p)) return a.hasPipe = true;
  if (/^frontend\/.*(?:\.tsx?|vitest\.config\.[^/]+|stryker\.config\.[^/]+)$/
    .test(p)) return a.hasFront = true;
  if (/^xenforo\/.*(?:\.php|infection\.json5?|phpunit\.xml(?:\.dist)?)$/
    .test(p)) return a.hasPhp = true;
  return false;
}
function classifyShellPath(p: string, a: ModAcc): void {
  if (p.startsWith("tools/hooks/") && p.endsWith(".sh")) a.hk.add(p);
  else {
    const re =
      /^tools\/(host|registrar|egress-proxy|ctl|spikes|fixtures)\/.*\.sh$/;
    const m = re.exec(p);
    if (m?.[1]) a.sh.add(`${m[1]}/${resolveShellStem(p)}`);
  }
}
export function classifyChangedModules(paths: readonly string[]) {
  const a: ModAcc = { jA: new Set(), jM: new Set(), hk: new Set(),
    sh: new Set(), hasPipe: false, hasFront: false, hasPhp: false };
  for (const raw of paths) {
    const p = validateRelPath(raw);
    if (!classifyJavaPath(p, a) && !classifyWebPath(p, a))
      classifyShellPath(p, a);
  }
  return { javaAegis: [...a.jA].sort(), javaMain: [...a.jM].sort(),
    hasPipe: a.hasPipe, hasFront: a.hasFront, hasPhp: a.hasPhp,
    hooks: [...a.hk].sort(), shellStems: [...a.sh].sort() };
}
type ModSummary = ReturnType<typeof classifyChangedModules>;
type AddTarget = (
  l: MutationLang, k: string, n: string, a: string[], r?: string) => void;
function pushJvmTargets(m: ModSummary, mut: boolean, add: AddTarget): void {
  const jRep = mut
    ? "pitest/mutations.xml" : "jacoco/test/jacocoTestReport.xml";
  if (m.javaAegis.length) add("java", "java:aegis", "java-aegis", mut
    ? ["./gradlew", "-p", "backend", ":aegis:pitest",
      `-PtargetPackage=${m.javaAegis.join(",")}`]
    : ["./gradlew", "-p", "backend", ":aegis:test", ":aegis:jacocoTestReport",
      ":aegis:jacocoTestCoverageVerification"],
    `backend/aegis/build/reports/${jRep}`);
  if (m.javaMain.length) add("java", "java:backend", "java-backend", mut
    ? ["./gradlew", "-p", "backend", ":pitest",
      `-PtargetPackage=${m.javaMain.join(",")}`]
    : ["./gradlew", "-p", "backend", ":test", ":jacocoTestReport",
      ":jacocoTestCoverageVerification"], `backend/build/reports/${jRep}`);
}
function pushJsPhpTargets(m: ModSummary, mut: boolean, add: AddTarget): void {
  for (const [on, d] of [[m.hasPipe, "pipeline"], [m.hasFront, "frontend"]] as
    const) if (on) add("ts", `ts:${d}`, `ts-${d}`, mut
    ? ["pnpm", "--dir", d, "exec", "stryker", "run"]
    : ["pnpm", "--dir", d, "test", "--coverage.reporter=json-summary"],
    `${d}/reports/${mut ? "mutation.json" : "coverage/coverage-summary.json"}`);
  if (m.hasPhp) add("php", "php:xenforo", "php-xenforo",
    ["composer", "--working-dir=xenforo", mut ? "infection" : "test:coverage"],
    `xenforo/reports/${mut ? "infection-summary.json" : "clover.xml"}`);
}
function pushShellTargets(m: ModSummary, mut: boolean, add: AddTarget): void {
  if (mut && m.hooks.length === 1 && hookTgts().has(m.hooks[0]!))
    add("shell", `shell:${m.hooks[0]!}`, "shell-hooks",
      ["bash", "tools/hooks/tests/mutate-hooks.sh", "--target", m.hooks[0]!]);
  else if (m.hooks.length) add("shell", "shell:hooks", "shell-hooks",
    ["bash", `tools/hooks/tests/${mut ? "mutate-hooks.sh" : "run-all.sh"}`]);
  for (const pair of m.shellStems) {
    const [a, st] = pair.split("/") as [string, string];
    const s = `tools/${a}/tests/${mut ? "mutate" : "test"}-${st}.sh`;
    add("shell", `shell:${s}`, `shell-${st}`, ["bash", s]);
  }
}
export function buildLangTargets(
  paths: readonly string[], mode: "mut" | "cov",
): QualityTarget[] {
  const m = classifyChangedModules(paths), out: QualityTarget[] = [];
  const mut = mode === "mut", pfx = mut ? "mutate" : "cov";
  const add: AddTarget = (lang, k, n, args, rp) => out.push({
    lang, moduleKey: k, ...(rp ? { reportPath: rp } : {}),
    plan: { name: `${pfx}-${n}`, reqIds: reqs(), args, env: ciEnv(),
      mountHeavyState: false, p0OnFail: true } });
  pushJvmTargets(m, mut, add);
  pushJsPhpTargets(m, mut, add);
  pushShellTargets(m, mut, add);
  return out;
}
