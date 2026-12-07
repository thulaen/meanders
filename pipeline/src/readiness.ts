// Tier 3 Dagger CI readiness, ADR-0100 heavy gate, and orchestration.
// REQ: REQ-15-069
// REQ: REQ-15-110
// REQ: REQ-15-121
// REQ: REQ-23-088
// REQ: REQ-23-089
// REQ: REQ-23-090
// REQ: REQ-23-094
// REQ: REQ-33-001

import { evaluateCommitDiff, type CommitDiffFile } from "./diff-checks.js";
export {
  evaluateCommitDiff, extractAddedLines, isContainerConfig, isTestFile,
  lineLimitFor, parsePrivacyBlocklist, type CommitDiffFile,
} from "./diff-checks.js";

export const BUILD_STAGES = [
  "B0", "B0.5", "B1", "B2", "B3", "B4", "B5",
] as const;
export type BuildStage = (typeof BUILD_STAGES)[number];
export const CI_DEFAULTS = {
  serviceUser: "meanders-ci",
  heavyStateHost: "/srv/data/meanders/heavy-runs/status.json",
  heavyStateContainer: "/run/meanders/heavy-status.json",
  repoDir: "/workspace", homeDir: "/run/meanders/home",
  tmpDir: "/run/meanders/tmp",
  javaHome: "/srv/data/meanders/tools/corretto-25",
  gradleCache: "/srv/data/meanders/cache/gradle",
  correttoUrl: "https://corretto.aws/downloads/resources/25.0.5.1.2/" +
    "amazon-corretto-25.0.5.1.2-linux-x64.tar.gz",
  correttoSha256:
    "8d2be3f035dbdb7f7475e2f7009b7dc20683bfc351ad41064218c8de596c9644",
  inferHome: "/srv/data/meanders/tools/infer-1.3.0",
  inferUrl: "https://github.com/facebook/infer/releases/download/v1.3.0/" +
    "infer-linux-x86_64-v1.3.0.tar.xz",
  inferSha256:
    "02be62ba931cb43e2d42bbf7abf4bd9a410cf8464cce5453934e25c90a825850",
  image: "node:24-trixie-slim@sha256:" +
    "83079001d4ca6bf276035aa1c7b819b9542fc87a858a4fdc52ccc014bbf92143",
} as const;
export type GateCommandPlan = Readonly<{
  name: string; reqIds: readonly string[]; args: readonly string[];
  env: Readonly<Record<string, string>>; mountHeavyState: boolean;
  p0OnFail: boolean;
}>;
export type StepExecution = Readonly<{ exitCode: number; output: string }>;
export type GateExecutor = (plan: GateCommandPlan) => Promise<StepExecution>;
export type DiffInput =
  | readonly CommitDiffFile[]
  | (() => Promise<readonly CommitDiffFile[]>);
export type GateStepResult = Readonly<{
  name: string; reqIds: readonly string[]; passed: boolean;
  exitCode: number; output: string; p0Trigger: boolean;
}>;
export type Tier3Config = Readonly<{
  commitSha?: string; stage?: string; hasHeavyState?: boolean;
  heavyStatePath?: string; serviceUser?: string;
  privacyTerms?: readonly string[];
}>;
export type Tier3Report = Readonly<{
  passed: boolean; commitSha: string; stage: BuildStage;
  serviceUser: string; p0IssueRequired: boolean;
  steps: readonly GateStepResult[];
}>;

const SHA_RE = /^[0-9a-f]{7,64}$/i;
const USER_RE = /^[a-z_][a-z0-9_-]{0,31}$/;
const UTF8_ENV = { LC_ALL: "C.UTF-8" } as const;
const CI_ENV = { LC_ALL: "C.UTF-8", MEANDERS_CI: "1" } as const;

export function validateCommitSha(raw?: string): string {
  const val = raw === undefined ? "HEAD" : raw.trim();
  if (val === "HEAD" || SHA_RE.test(val)) return val;
  throw new Error(`invalid commit sha: ${val}`);
}
export function validateBuildStage(raw?: string): BuildStage {
  const val = raw === undefined ? "B0.5" : raw;
  if ((BUILD_STAGES as readonly string[]).includes(val))
    return val as BuildStage;
  throw new Error(`invalid build stage: ${val}`);
}
export const requiresHeavyState = (s: BuildStage): boolean =>
  s === "B4" || s === "B5";
export function validateServiceIdentity(raw?: string): string {
  const val = raw === undefined ? CI_DEFAULTS.serviceUser : raw;
  if (val !== "root" && USER_RE.test(val)) return val;
  throw new Error(`invalid service user: ${val}`);
}
export function validateSafePath(raw: string, label: string): string {
  if (!raw.startsWith("/") || raw.includes("..") || raw.includes("//") ||
      /[\r\n\0]/.test(raw)) throw new Error(`invalid ${label}: ${raw}`);
  return raw;
}
const makePlan = (
  name: string, reqIds: readonly string[], args: readonly string[],
  env: Readonly<Record<string, string>> = CI_ENV, mountHeavyState = false,
): GateCommandPlan => ({
  name, reqIds, args, env, mountHeavyState, p0OnFail: true,
});
export function buildHeavyGatePlan(
  stage: BuildStage, hasHeavyState: boolean, statePath?: string,
): GateCommandPlan {
  const sf = statePath === undefined ? CI_DEFAULTS.heavyStateContainer
    : validateSafePath(statePath, "heavy state path");
  return makePlan("heavy-gate", ["REQ-23-094", "REQ-33-001"],
    ["bash", "tools/hooks/check-heavy-gate.sh"],
    { ...UTF8_ENV, MEANDERS_HEAVY_REQUIRE_STATE: requiresHeavyState(stage)
      ? "1" : "0", MEANDERS_HEAVY_STATE_FILE: sf }, hasHeavyState);
}
export const buildReadinessCommitPlan = (sha?: string): GateCommandPlan =>
  makePlan("readiness-commit", ["REQ-15-110", "REQ-23-089", "REQ-33-001"],
    ["bash", "tools/hooks/check-readiness.sh", "--ci", "--commit",
      validateCommitSha(sha)]);
export const buildReadinessAllPlan = (): GateCommandPlan =>
  makePlan("readiness-all", ["REQ-23-090", "REQ-33-001"],
    ["bash", "tools/hooks/check-readiness.sh", "--all"]);
export const buildReviewReceiptPlan = (sha?: string): GateCommandPlan =>
  makePlan("review-receipt", ["REQ-15-110", "REQ-23-088", "REQ-33-001"],
    ["bash", "tools/hooks/review-receipt.sh", "verify-commit",
      validateCommitSha(sha)], UTF8_ENV);
export const buildHookTestsPlan = (): GateCommandPlan =>
  makePlan("hook-tests", ["REQ-15-069", "REQ-33-001"],
    ["bash", "tools/hooks/tests/run-all.sh"], UTF8_ENV);
export const buildInferPlan = (): GateCommandPlan =>
  makePlan("infer-racerd", ["REQ-15-121", "REQ-33-001"],
    ["bash", "tools/hooks/check-infer-racerd.sh", "--all"]);

export async function runGatePlan(
  plan: GateCommandPlan, executor: GateExecutor,
): Promise<GateStepResult> {
  try {
    const res = await executor(plan);
    const passed = res.exitCode === 0;
    return { name: plan.name, reqIds: plan.reqIds, passed,
      exitCode: res.exitCode, output: res.output.trim(),
      p0Trigger: !passed && plan.p0OnFail };
  } catch (err: unknown) {
    return { name: plan.name, reqIds: plan.reqIds, passed: false, exitCode: 1,
      output: err instanceof Error ? err.message : String(err),
      p0Trigger: plan.p0OnFail };
  }
}
async function runDiffStep(
  diffInput: DiffInput, privacyTerms?: readonly string[],
): Promise<GateStepResult> {
  const reqIds = ["REQ-15-069", "REQ-33-001"];
  try {
    const files = typeof diffInput === "function" ? await diffInput()
      : diffInput;
    const errs = evaluateCommitDiff(files, privacyTerms);
    return { name: "commit-diff", reqIds, passed: errs.length === 0,
      exitCode: errs.length === 0 ? 0 : 1, output: errs.join("\n"),
      p0Trigger: errs.length > 0 };
  } catch (err: unknown) {
    return { name: "commit-diff", reqIds, passed: false, exitCode: 1,
      output: err instanceof Error ? err.message : String(err),
      p0Trigger: true };
  }
}
export async function runTier3Readiness(
  config: Tier3Config, executor: GateExecutor, diffInput: DiffInput = [],
): Promise<Tier3Report> {
  const commitSha = validateCommitSha(config.commitSha);
  const stage = validateBuildStage(config.stage);
  const serviceUser = validateServiceIdentity(config.serviceUser);
  const plans = [
    buildHeavyGatePlan(stage, Boolean(config.hasHeavyState),
      config.heavyStatePath),
    buildReadinessCommitPlan(commitSha), buildReadinessAllPlan(),
    buildReviewReceiptPlan(commitSha),
  ];
  const steps: GateStepResult[] = [];
  for (const p of plans) steps.push(await runGatePlan(p, executor));
  steps.push(await runDiffStep(diffInput, config.privacyTerms));
  steps.push(await runGatePlan(buildHookTestsPlan(), executor));
  return { passed: steps.every((s) => s.passed), commitSha, stage, serviceUser,
    p0IssueRequired: steps.some((s) => s.p0Trigger), steps };
}
export function formatTier3Report(r: Tier3Report): string {
  const head = [
    `STATUS=${r.passed ? "PASS" : "FAIL"}`, `COMMIT=${r.commitSha}`,
    `STAGE=${r.stage}`, `SERVICE_USER=${r.serviceUser}`,
    `P0_ISSUE_REQUIRED=${String(r.p0IssueRequired)}`,
  ];
  const rows = r.steps.map((s) => {
    const b = `${s.passed ? "PASS" : "FAIL"} ${s.name} (exit=${s.exitCode})`;
    return s.passed || s.output.length === 0 ? b : `${b}: ${s.output}`;
  });
  return [...head, ...rows].join("\n");
}
export function assertTier3Passed(report: Tier3Report): string {
  const text = formatTier3Report(report);
  if (!report.passed) throw new Error(text);
  return text;
}
