// Tier 3 changed-module 100% coverage runner and quality report aggregator.
// REQ: REQ-15-041
// REQ: REQ-15-113
// REQ: REQ-15-114
// REQ: REQ-15-120
// REQ: REQ-29-004
// REQ: REQ-33-001
import { validateCommitSha, validateServiceIdentity } from "./readiness.js";
import {
  DEFAULT_MUTATION_MIN_SCORE, buildLangTargets, parseJsonObj, runBudgeted,
  runMutationSuite, validateBudgetSeconds, validateMinMutationScore,
  type MutationLang, type MutationReport, type MutationWaiver,
  type QualityExecutor, type QualityTarget,
} from "./mutation.js";

export type CoverageTarget = QualityTarget;
export type CoverageMetrics = Readonly<{ linePct: number; branchPct: number;
  statementPct?: number; functionPct?: number; mcdcPct?: number }>;
export type CoverageEval = Readonly<{
  passed: boolean; metrics: CoverageMetrics; reasons: readonly string[] }>;
export type CoverageStepResult = Readonly<{ moduleKey: string;
  lang: MutationLang; passed: boolean; exitCode: number;
  metrics?: CoverageMetrics; output: string }>;
export type CoverageReport = Readonly<{ passed: boolean; budgetSeconds: number;
  elapsedSeconds: number; budgetExceeded: boolean;
  steps: readonly CoverageStepResult[] }>;
export type CoverageRunConfig = Readonly<{ budgetSeconds?: number;
  startMs?: number; nowMs?: () => number;
  mcdcByModule?: Readonly<Record<string, number>> }>;
export type Tier3QualityConfig = Readonly<{ commitSha?: string;
  serviceUser?: string; minScore?: number; budgetSeconds?: number;
  nowMs?: () => number; justification?: string;
  waivers?: readonly MutationWaiver[];
  mcdcByModule?: Readonly<Record<string, number>> }>;
export type MutationAndCoverageReport = Readonly<{ passed: boolean;
  commitSha: string; serviceUser: string; budgetSeconds: number;
  elapsedSeconds: number; budgetExceeded: boolean; p0IssueRequired: boolean;
  coverage: CoverageReport; mutation: MutationReport }>;

const pctRatio = (covered: number, total: number): number =>
  total === 0 ? 100 : Math.floor((covered * 10000) / total) / 100;

export const classifyCoverageTargets = (
  paths: readonly string[],
): CoverageTarget[] => buildLangTargets(paths, "cov");

export function parseJacocoXml(xml: string, mcdcPct?: number): CoverageMetrics {
  const end = xml.lastIndexOf("</report>");
  if (end < 0) throw new Error("malformed JaCoCo XML report");
  const pkgEnd = xml.lastIndexOf("</package>", end);
  const tail = xml.slice(pkgEnd >= 0 ? pkgEnd : 0, end);
  const cs = new Map<string, [number, number]>();
  const re = new RegExp("<counter\\b[^>]*type=['\"]([A-Z]+)['\"][^>]*" +
    "missed=['\"](\\d+)['\"][^>]*covered=['\"](\\d+)['\"]", "g");
  for (const m of tail.matchAll(re))
    cs.set(m[1]!, [Number(m[2]), Number(m[3])]);
  const ln = cs.get("LINE"), br = cs.get("BRANCH");
  if (!ln || ln[0] + ln[1] === 0)
    throw new Error("JaCoCo XML missing LINE counter");
  return { linePct: pctRatio(ln[1], ln[0] + ln[1]),
    branchPct: br ? pctRatio(br[1], br[0] + br[1]) : 100,
    ...(mcdcPct === undefined ? {} : { mcdcPct }) };
}
function reqPct(obj: Record<string, unknown>, key: string): number {
  const pct = (obj[key] as { pct?: unknown })?.pct;
  if (typeof pct !== "number" || !Number.isFinite(pct) || pct < 0 || pct > 100)
    throw new Error(`invalid Vitest coverage metric: ${key}`);
  return pct;
}
export function parseVitestSummary(raw: string): CoverageMetrics {
  const t = parseJsonObj(raw, "total", "Vitest coverage summary");
  return { linePct: reqPct(t, "lines"), branchPct: reqPct(t, "branches"),
    statementPct: reqPct(t, "statements"),
    functionPct: reqPct(t, "functions") };
}
export function parseCloverXml(xml: string): CoverageMetrics {
  const end = xml.lastIndexOf("</project>");
  if (end < 0) throw new Error("malformed Clover XML report");
  const cut = Math.max(xml.lastIndexOf("</file>", end),
    xml.lastIndexOf("</package>", end));
  const tail = xml.slice(cut >= 0 ? cut : 0, end);
  const tags = [...tail.matchAll(/<metrics\b([^>]*)\/>/g)];
  const attrs = tags[tags.length - 1]?.[1];
  if (!attrs) throw new Error("Clover XML missing project metrics");
  const attr = (k: string): number => {
    const m = new RegExp(`\\b${k}=['"](\\d+)['"]`).exec(attrs);
    if (!m) throw new Error(`Clover XML missing ${k}`);
    return Number(m[1]);
  };
  const st = attr("statements"), cst = attr("coveredstatements");
  const cd = attr("conditionals"), ccd = attr("coveredconditionals");
  const mt = attr("methods"), cmt = attr("coveredmethods");
  if (st === 0 || cst > st || ccd > cd || cmt > mt)
    throw new Error("invalid Clover XML metric counts");
  return { linePct: pctRatio(cst, st), branchPct: pctRatio(ccd, cd),
    functionPct: pctRatio(cmt, mt) };
}
export function evaluateCoverageMetrics(m: CoverageMetrics): CoverageEval {
  const pairs: Array<[string, number | undefined]> = [
    ["line", m.linePct], ["branch", m.branchPct],
    ["statement", m.statementPct], ["function", m.functionPct],
    ["mcdc", m.mcdcPct],
  ];
  const reasons: string[] = [];
  for (const [k, v] of pairs)
    if (v !== undefined && (!Number.isFinite(v) || v !== 100))
      reasons.push(`${k} coverage ${String(v)}% !== 100%`);
  return { passed: reasons.length === 0, metrics: m, reasons };
}
const parseCov = (l: MutationLang, raw: string, mcdc?: number) =>
  l === "java" ? parseJacocoXml(raw, mcdc)
    : l === "ts" ? parseVitestSummary(raw) : parseCloverXml(raw);
function evalCoverageStep(
  t: CoverageTarget, r: { exitCode: number; output: string;
    reportContent?: string }, mcdc?: number,
): CoverageStepResult {
  if (t.lang === "shell") {
    const ok = r.exitCode === 0;
    return { moduleKey: t.moduleKey, lang: t.lang, passed: ok,
      exitCode: r.exitCode,
      metrics: ok ? { linePct: 100, branchPct: 100 } : undefined,
      output: ok ? "" : r.output.trim() };
  }
  if (!r.reportContent?.trim())
    throw new Error(`missing coverage report for ${t.moduleKey}` +
      (r.output.trim() ? `: ${r.output.trim()}` : ""));
  const met = parseCov(t.lang, r.reportContent, mcdc);
  const ev = evaluateCoverageMetrics(met);
  const ok = r.exitCode === 0 && ev.passed;
  const msg = ev.reasons.join("; ") ||
    (r.exitCode !== 0 ? r.output.trim() : "");
  return { moduleKey: t.moduleKey, lang: t.lang, passed: ok,
    exitCode: r.exitCode, metrics: met, output: msg };
}
export async function runCoverageSuite(
  changedPaths: readonly string[], executor: QualityExecutor,
  config: CoverageRunConfig = {},
): Promise<CoverageReport> {
  const budgetSeconds = validateBudgetSeconds(config.budgetSeconds);
  const clock = config.nowMs ?? (() => Date.now());
  const start = config.startMs ?? clock();
  const res = await runBudgeted(classifyCoverageTargets(changedPaths),
    budgetSeconds, clock, start, async (t): Promise<CoverageStepResult> => {
      try {
        return evalCoverageStep(t, await executor(t.plan, t.reportPath),
          config.mcdcByModule?.[t.moduleKey]);
      } catch (err: unknown) {
        return { moduleKey: t.moduleKey, lang: t.lang, passed: false,
          exitCode: 1,
          output: err instanceof Error ? err.message : String(err) };
      }
    });
  return { passed: !res.budgetExceeded && res.steps.every((s) => s.passed),
    budgetSeconds, ...res };
}
export async function runTier3Quality(
  changedPaths: readonly string[], config: Tier3QualityConfig,
  covExec: QualityExecutor, mutExec: QualityExecutor = covExec,
): Promise<MutationAndCoverageReport> {
  const commitSha = validateCommitSha(config.commitSha);
  const serviceUser = validateServiceIdentity(config.serviceUser);
  const minScore = validateMinMutationScore(
    config.minScore ?? DEFAULT_MUTATION_MIN_SCORE);
  const budgetSeconds = validateBudgetSeconds(config.budgetSeconds);
  const clock = config.nowMs ?? (() => Date.now());
  const startMs = clock();
  const coverage = await runCoverageSuite(changedPaths, covExec, {
    budgetSeconds, startMs, nowMs: clock, mcdcByModule: config.mcdcByModule });
  const mutation = coverage.budgetExceeded
    ? { passed: false, minScore, budgetSeconds,
      elapsedSeconds: coverage.elapsedSeconds, budgetExceeded: true, steps: [] }
    : await runMutationSuite(changedPaths, mutExec, {
      minScore, budgetSeconds, startMs, nowMs: clock,
      justification: config.justification, waivers: config.waivers });
  const elapsedSeconds = Math.max(0, (clock() - startMs) / 1000);
  const budgetExceeded = coverage.budgetExceeded || mutation.budgetExceeded ||
    elapsedSeconds > budgetSeconds;
  const passed = !budgetExceeded && coverage.passed && mutation.passed;
  return { passed, commitSha, serviceUser, budgetSeconds, elapsedSeconds,
    budgetExceeded, p0IssueRequired: !passed, coverage, mutation };
}
export function assertSuitePassed(
  label: string, passed: boolean, budgetExceeded: boolean,
  steps: readonly { moduleKey: string; passed: boolean; output: string }[],
  suffix = "",
): string {
  if (!passed) throw new Error(
    `FAIL ${label} (budgetExceeded=${String(budgetExceeded)}): ` +
      steps.filter((s) => !s.passed)
        .map((s) => `${s.moduleKey}: ${s.output}`).join("; "));
  return `PASS ${label} (${steps.length} targets${suffix})`;
}
export function formatQualityReport(r: MutationAndCoverageReport): string {
  const head = [
    `STATUS=${r.passed ? "PASS" : "FAIL"}`, `COMMIT=${r.commitSha}`,
    `SERVICE_USER=${r.serviceUser}`,
    `BUDGET_EXCEEDED=${String(r.budgetExceeded)}`,
    `P0_ISSUE_REQUIRED=${String(r.p0IssueRequired)}`,
  ];
  const cRows = r.coverage.steps.map((s) =>
    `${s.passed ? "PASS" : "FAIL"} cov:${s.moduleKey}` +
      (s.output ? `: ${s.output}` : ""));
  const mRows = r.mutation.steps.map((s) =>
    `${s.passed ? "PASS" : "FAIL"} mut:${s.moduleKey} (${s.scorePct}%)` +
      (s.output ? `: ${s.output}` : ""));
  return [...head, ...cRows, ...mRows].join("\n");
}
export function assertQualityPassed(r: MutationAndCoverageReport): string {
  const text = formatQualityReport(r);
  if (!r.passed) throw new Error(text);
  return text;
}
