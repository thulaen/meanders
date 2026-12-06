// Tier 3 changed-module 4-language mutation runner and parsers (ADR-0098).
// REQ: REQ-15-041
// REQ: REQ-15-113
// REQ: REQ-15-114
// REQ: REQ-15-120
// REQ: REQ-29-004
// REQ: REQ-33-001
import {
  buildLangTargets, parseJsonObj, runBudgeted, validateBudgetSeconds,
  type MutationLang, type QualityExecutor, type QualityTarget,
} from "./targets.js";
export {
  TIER3_BUDGET_SECONDS, buildLangTargets, classifyChangedModules, parseJsonObj,
  resolveShellStem, runBudgeted, validateBudgetSeconds, validateRelPath,
  type MutationLang, type QualityExecution, type QualityExecutor,
  type QualityTarget,
} from "./targets.js";

export const DEFAULT_MUTATION_MIN_SCORE = 90;
export type MutationTarget = QualityTarget;
export type MutationCounts = Readonly<{
  total: number; killed: number; survived: number; equivalent: number }>;
export type MutationWaiver = Readonly<{ id: string; target: string;
  ownerApproved: boolean; expiresAtIso: string; reason: string }>;
export type MutationEval = Readonly<{ passed: boolean; scorePct: number;
  minScore: number; counts: MutationCounts; waivedBy?: string;
  reason?: string }>;
export type MutationStepResult = Readonly<{ moduleKey: string;
  lang: MutationLang; passed: boolean; exitCode: number; scorePct: number;
  counts?: MutationCounts; waivedBy?: string; output: string }>;
export type MutationReport = Readonly<{ passed: boolean; minScore: number;
  budgetSeconds: number; elapsedSeconds: number; budgetExceeded: boolean;
  steps: readonly MutationStepResult[] }>;
export type MutationRunConfig = Readonly<{ minScore?: number;
  budgetSeconds?: number; startMs?: number; nowMs?: () => number;
  justification?: string; waivers?: readonly MutationWaiver[] }>;

const pitMap = (): Record<string, 0 | 1 | 2> => ({ KILLED: 0, TIMED_OUT: 0,
  MEMORY_ERROR: 0, RUN_ERROR: 0, SURVIVED: 1, NO_COVERAGE: 1, NON_VIABLE: 2 });
const strMap = (): Record<string, 0 | 1 | 2> => ({ Killed: 0, Timeout: 0,
  Survived: 1, NoCoverage: 1, RuntimeError: 1, Ignored: 2, CompileError: 2 });

export function validateMinMutationScore(raw = DEFAULT_MUTATION_MIN_SCORE) {
  if (!Number.isFinite(raw) || raw < DEFAULT_MUTATION_MIN_SCORE || raw > 100)
    throw new Error(`invalid mutation minScore: ${String(raw)}`);
  return raw;
}
export const classifyMutationTargets = (paths: readonly string[]) =>
  buildLangTargets(paths, "mut");
function tally(
  statuses: readonly string[], map: Record<string, 0 | 1 | 2>, label: string,
): MutationCounts {
  const c = [0, 0, 0];
  for (const st of statuses) {
    const i = map[st];
    if (i === undefined) throw new Error(`unknown ${label} status: ${st}`);
    c[i]!++;
  }
  return { total: c[0]! + c[1]! + c[2]!, killed: c[0]!, survived: c[1]!,
    equivalent: c[2]! };
}
export function parsePitestReport(raw: string): MutationCounts {
  const re = new RegExp("<mutation\\b[^>]*\\bstatus=['\"]([A-Z_]+)['\"]", "g");
  const xml = [...raw.matchAll(re)];
  if (xml.length) return tally(xml.map((m) => m[1]!), pitMap(), "PITest");
  if (/<mutations\b[^>]*(?:\/>|>\s*<\/mutations>)/.test(raw))
    return { total: 0, killed: 0, survived: 0, equivalent: 0 };
  const sum = /Generated\s+(\d+)\s+mutations\s+Killed\s+(\d+)/i.exec(raw);
  if (!sum) throw new Error("malformed PITest report");
  const total = Number(sum[1]), killed = Number(sum[2]);
  if (killed > total) throw new Error("inconsistent PITest summary counts");
  return { total, killed, survived: total - killed, equivalent: 0 };
}
export function parseStrykerReport(raw: string): MutationCounts {
  const files = parseJsonObj(raw, "files", "StrykerJS report");
  const st: string[] = [];
  for (const v of Object.values(files)) {
    const ms = (v as { mutants?: unknown })?.mutants;
    if (!Array.isArray(ms)) throw new Error("StrykerJS missing mutants array");
    for (const m of ms) {
      const s = (m as { status?: unknown })?.status;
      if (typeof s !== "string") throw new Error("missing Stryker status");
      st.push(s);
    }
  }
  return tally(st, strMap(), "Stryker");
}
const reqInt = (o: Record<string, unknown>, k: string, opt = false): number => {
  const v = o[k];
  if (v === undefined && opt) return 0;
  if (typeof v !== "number" || !Number.isInteger(v) || v < 0)
    throw new Error(`invalid Infection stat: ${k}`);
  return v;
};
export function parseInfectionReport(raw: string): MutationCounts {
  const o = parseJsonObj(raw, "stats", "Infection report");
  const killed = reqInt(o, "killedCount") + reqInt(o, "timeOutCount", true) +
    reqInt(o, "errorCount", true);
  const survived = reqInt(o, "escapedCount") + reqInt(o, "notCoveredCount");
  const equiv = reqInt(o, "ignoredCount", true) +
    reqInt(o, "syntaxErrorCount", true) + reqInt(o, "skippedCount", true);
  const total = killed + survived + equiv;
  if (o["totalMutantsCount"] !== undefined &&
      reqInt(o, "totalMutantsCount") !== total)
    throw new Error("inconsistent Infection totalMutantsCount");
  return { total, killed, survived, equivalent: equiv };
}
export function parseShellMutationOutput(raw: string): MutationCounts {
  const re = new RegExp("mutate-[a-z0-9-]+:\\s*(\\d+)/(\\d+)\\s+killed\\s+" +
    "\\(\\d+%\\),\\s*(\\d+)\\s+survived", "gi");
  const all = [...raw.matchAll(re)], m = all[all.length - 1];
  if (!m) throw new Error("malformed shell mutation output");
  const k = Number(m[1]), t = Number(m[2]), s = Number(m[3]);
  if (k + s !== t) throw new Error("inconsistent shell mutation counts");
  return { total: t, killed: k, survived: s, equivalent: 0 };
}
export function isValidWaiver(
  w: MutationWaiver | undefined, target?: string, nowMs?: number,
): w is MutationWaiver {
  if (!w || !w.ownerApproved || !w.id.trim() || !w.reason.trim()) return false;
  if (w.target !== target || nowMs === undefined) return false;
  const exp = Date.parse(w.expiresAtIso);
  return Number.isFinite(exp) && exp > nowMs;
}
function assertCounts(c: MutationCounts): void {
  const vals = [c.total, c.killed, c.survived, c.equivalent];
  if (!vals.every((n) => Number.isInteger(n) && n >= 0) ||
      c.killed + c.survived + c.equivalent !== c.total)
    throw new Error("invalid mutation counts");
}
export function evaluateMutationScore(
  counts: MutationCounts, minScore = DEFAULT_MUTATION_MIN_SCORE,
  opts?: Readonly<{ justification?: string; waiver?: MutationWaiver;
    target?: string; nowMs?: number }>,
): MutationEval {
  const bar = validateMinMutationScore(minScore);
  assertCounts(counts);
  const ne = counts.total - counts.equivalent;
  if (ne === 0) {
    const ok = (opts?.justification?.trim().length ?? 0) > 0;
    return { passed: ok, scorePct: ok ? 100 : 0, minScore: bar, counts,
      reason: ok ? undefined
        : "zero non-equivalent mutants without written justification" };
  }
  const scorePct = Math.floor((counts.killed * 10000) / ne) / 100;
  if (counts.killed * 100 >= bar * ne)
    return { passed: true, scorePct, minScore: bar, counts };
  if (isValidWaiver(opts?.waiver, opts?.target, opts?.nowMs))
    return { passed: true, scorePct, minScore: bar, counts,
      waivedBy: opts.waiver.id };
  return { passed: false, scorePct, minScore: bar, counts,
    reason: `mutation score ${scorePct}% below ${bar}%` };
}
const parseMut = (l: MutationLang, t: string): MutationCounts =>
  l === "java" ? parsePitestReport(t) : l === "ts" ? parseStrykerReport(t)
    : l === "php" ? parseInfectionReport(t) : parseShellMutationOutput(t);
export async function runMutationSuite(
  paths: readonly string[], executor: QualityExecutor,
  cfg: MutationRunConfig = {},
): Promise<MutationReport> {
  const minScore = validateMinMutationScore(cfg.minScore);
  const budgetSeconds = validateBudgetSeconds(cfg.budgetSeconds);
  const clock = cfg.nowMs ?? (() => Date.now()), start = cfg.startMs ?? clock();
  const res = await runBudgeted(classifyMutationTargets(paths), budgetSeconds,
    clock, start, async (t): Promise<MutationStepResult> => {
      try {
        const r = await executor(t.plan, t.reportPath);
        const raw = t.reportPath ? r.reportContent : r.output;
        if (!raw?.trim()) throw new Error(`missing mutation report for ` +
          `${t.moduleKey}${r.output.trim() ? `: ${r.output.trim()}` : ""}`);
        const now = clock();
        const waiver = cfg.waivers?.find(
          (w) => isValidWaiver(w, t.moduleKey, now));
        const ev = evaluateMutationScore(parseMut(t.lang, raw), minScore, {
          justification: cfg.justification, target: t.moduleKey, waiver,
          nowMs: now });
        const ok = ev.passed && (r.exitCode === 0 || Boolean(ev.waivedBy));
        return { moduleKey: t.moduleKey, lang: t.lang, passed: ok,
          exitCode: r.exitCode, scorePct: ev.scorePct, counts: ev.counts,
          waivedBy: ev.waivedBy,
          output: ev.reason ?? (r.exitCode !== 0 ? r.output.trim() : "") };
      } catch (err: unknown) {
        return { moduleKey: t.moduleKey, lang: t.lang, passed: false,
          exitCode: 1, scorePct: 0,
          output: err instanceof Error ? err.message : String(err) };
      }
    });
  return { passed: !res.budgetExceeded && res.steps.every((s) => s.passed),
    minScore, budgetSeconds, ...res };
}
