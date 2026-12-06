// Unit tests for Tier 3 changed-module 4-language mutation runner (ADR-0098).
// REQ: REQ-15-041
// REQ: REQ-15-113
// REQ: REQ-15-114
// REQ: REQ-15-120
// REQ: REQ-29-004
// REQ: REQ-33-001

import { expect, test } from "vitest";
import {
  DEFAULT_MUTATION_MIN_SCORE, TIER3_BUDGET_SECONDS, classifyMutationTargets,
  evaluateMutationScore, parseInfectionReport, parseJsonObj, parsePitestReport,
  parseShellMutationOutput, parseStrykerReport, resolveShellStem,
  runMutationSuite, validateBudgetSeconds, validateMinMutationScore,
  validateRelPath, type MutationWaiver, type QualityExecutor,
} from "../src/mutation.js";

test("validators enforce path, minScore 90..100, and budget <= 2700s", () => {
  expect(DEFAULT_MUTATION_MIN_SCORE).toBe(90);
  expect(TIER3_BUDGET_SECONDS).toBe(2700);
  expect(validateRelPath(" pipeline/src/a.ts ")).toBe("pipeline/src/a.ts");
  for (const bad of ["", "  ", "/abs.ts", "../x.ts", "a/../b", "a\\b", "a\nb"])
    expect(() => validateRelPath(bad)).toThrow("invalid path");
  expect(validateMinMutationScore()).toBe(90);
  expect(validateMinMutationScore(90)).toBe(90);
  expect(validateMinMutationScore(100)).toBe(100);
  for (const b of [89.9, 0, -5, 100.1, Number.NaN, Number.POSITIVE_INFINITY])
    expect(() => validateMinMutationScore(b)).toThrow("invalid mutation");
  expect(validateBudgetSeconds()).toBe(2700);
  expect(validateBudgetSeconds(1)).toBe(1);
  for (const b of [0, -1, 2701, Number.NaN, Number.POSITIVE_INFINITY])
    expect(() => validateBudgetSeconds(b)).toThrow("invalid runtime budget");
  expect(resolveShellStem("tools/registrar/meanders-receiptd.sh"))
    .toBe("receiptd");
  expect(resolveShellStem("tools/host/meanders-ci-slice-guard.sh"))
    .toBe("docker-cgroups");
  expect(resolveShellStem("tools/host/verify-host.sh")).toBe("harden-os");
  expect(resolveShellStem("tools/host/verify-github-protection.sh"))
    .toBe("github-protection");
  expect(resolveShellStem("tools/host/setup-ups.sh")).toBe("ups");
  expect(resolveShellStem("tools/ctl/tests/test-meanders-ctl.sh"))
    .toBe("meanders-ctl");
});

test("classifyMutationTargets maps Java, TS, PHP and skips docs", () => {
  expect(classifyMutationTargets(["docs/spec/15-quality-gates.md"]))
    .toEqual([]);
  const tgts = classifyMutationTargets([
    "backend/aegis/src/main/java/org/meanders/aegis/App.java",
    "backend/aegis/Root.java",
    "backend/src/main/java/org/meanders/ranking/Scorer.java",
    "backend/src/test/java/org/meanders/core/CoreTest.java",
    "backend/Root.java", "pipeline/src/mutation.ts", "frontend/src/App.tsx",
    "xenforo/src/Bridge.php",
  ]);
  expect(tgts.map((t) => [t.moduleKey, t.plan.args, t.reportPath])).toEqual([
    ["java:aegis", ["./gradlew", "-p", "backend", ":aegis:pitest",
      "-PtargetPackage=org.meanders.aegis.*"],
    "backend/aegis/build/reports/pitest/mutations.xml"],
    ["java:backend", ["./gradlew", "-p", "backend", ":pitest",
      "-PtargetPackage=org.meanders.*,org.meanders.core.*," +
        "org.meanders.ranking.*"],
    "backend/build/reports/pitest/mutations.xml"],
    ["ts:pipeline", ["pnpm", "--dir", "pipeline", "exec", "stryker", "run"],
      "pipeline/reports/mutation.json"],
    ["ts:frontend", ["pnpm", "--dir", "frontend", "exec", "stryker", "run"],
      "frontend/reports/mutation.json"],
    ["php:xenforo", ["composer", "--working-dir=xenforo", "infection"],
      "xenforo/reports/infection-summary.json"],
  ]);
});

test("classifyMutationTargets maps shell hooks and tool areas", () => {
  const tgts = classifyMutationTargets([
    "tools/hooks/check-staged.sh", "tools/host/setup-ups.sh",
    "tools/registrar/meanders-receiptd.sh",
    "tools/egress-proxy/setup-egress-proxy.sh", "tools/ctl/meanders-ctl.sh",
    "tools/spikes/cgroup-cap-spike.sh",
  ]);
  expect(tgts.map((t) => [t.moduleKey, t.plan.args, t.reportPath])).toEqual([
    ["shell:tools/hooks/check-staged.sh",
      ["bash", "tools/hooks/tests/mutate-hooks.sh", "--target",
        "tools/hooks/check-staged.sh"], undefined],
    ["shell:tools/ctl/tests/mutate-meanders-ctl.sh",
      ["bash", "tools/ctl/tests/mutate-meanders-ctl.sh"], undefined],
    ["shell:tools/egress-proxy/tests/mutate-egress-proxy.sh",
      ["bash", "tools/egress-proxy/tests/mutate-egress-proxy.sh"], undefined],
    ["shell:tools/host/tests/mutate-ups.sh",
      ["bash", "tools/host/tests/mutate-ups.sh"], undefined],
    ["shell:tools/registrar/tests/mutate-receiptd.sh",
      ["bash", "tools/registrar/tests/mutate-receiptd.sh"], undefined],
    ["shell:tools/spikes/tests/mutate-cgroup-cap-spike.sh",
      ["bash", "tools/spikes/tests/mutate-cgroup-cap-spike.sh"], undefined],
  ]);
});

test("classifyMutationTargets uses full mutate-hooks on multi/other", () => {
  const multi = classifyMutationTargets([
    "tools/hooks/check-staged.sh", "tools/hooks/check-commit-msg.sh"]);
  expect(multi).toHaveLength(1);
  expect(multi[0]!.moduleKey).toBe("shell:hooks");
  expect(multi[0]!.plan.args).toEqual(
    ["bash", "tools/hooks/tests/mutate-hooks.sh"]);
  expect(multi[0]!.plan.env).toEqual({ LC_ALL: "C.UTF-8", MEANDERS_CI: "1" });
  expect(multi[0]!.plan.p0OnFail).toBe(true);
  expect(multi[0]!.plan.mountHeavyState).toBe(false);
  const other = classifyMutationTargets(["tools/hooks/check-push.sh"]);
  expect(other[0]!.plan.args).toEqual(
    ["bash", "tools/hooks/tests/mutate-hooks.sh"]);
});

test("parsePitestReport handles XML, summary, and rejects bad data", () => {
  const xml = [
    "<mutations>",
    "<mutation status='KILLED'/><mutation status=\"TIMED_OUT\"/>",
    "<mutation status='MEMORY_ERROR'/><mutation status='RUN_ERROR'/>",
    "<mutation status='SURVIVED'/><mutation status='NO_COVERAGE'/>",
    "<mutation status='NON_VIABLE'/></mutations>",
  ].join("");
  expect(parsePitestReport(xml)).toEqual(
    { total: 7, killed: 4, survived: 2, equivalent: 1 });
  expect(parsePitestReport(">> Generated 20 mutations Killed 19 (95%)"))
    .toEqual({ total: 20, killed: 19, survived: 1, equivalent: 0 });
  expect(() => parsePitestReport("<mutation status='WEIRD'/>"))
    .toThrow("unknown PITest status: WEIRD");
  expect(() => parsePitestReport("Generated 5 mutations Killed 6"))
    .toThrow("inconsistent PITest summary counts");
  expect(parsePitestReport("<mutations/>")).toEqual(
    { total: 0, killed: 0, survived: 0, equivalent: 0 });
  expect(parsePitestReport("<mutations partial=\"false\"></mutations>"))
    .toEqual({ total: 0, killed: 0, survived: 0, equivalent: 0 });
  expect(() => parsePitestReport("empty")).toThrow("malformed PITest report");
});

test("parseStrykerReport and parseJsonObj parse and fail closed", () => {
  const raw = JSON.stringify({ files: {
    "a.ts": { mutants: [
      { status: "Killed" }, { status: "Timeout" }, { status: "Survived" },
      { status: "NoCoverage" }, { status: "RuntimeError" },
      { status: "Ignored" }, { status: "CompileError" },
    ] },
  } });
  expect(parseStrykerReport(raw)).toEqual(
    { total: 7, killed: 2, survived: 3, equivalent: 2 });
  expect(() => parseJsonObj("{bad", "files", "X")).toThrow("malformed X");
  expect(() => parseJsonObj("{\"files\":[]}", "files", "X"))
    .toThrow("X missing files object");
  expect(() => parseStrykerReport(JSON.stringify({ files: { a: {} } })))
    .toThrow("missing mutants array");
  expect(() => parseStrykerReport(
    JSON.stringify({ files: { a: { mutants: [{}] } } })))
    .toThrow("missing Stryker status");
  expect(() => parseStrykerReport(
    JSON.stringify({ files: { a: { mutants: [{ status: "Pending" }] } } })))
    .toThrow("unknown Stryker status: Pending");
});

test("parseInfectionReport and parseShellMutationOutput validate", () => {
  const inf = JSON.stringify({ stats: {
    killedCount: 7, timeOutCount: 1, errorCount: 1, escapedCount: 1,
    notCoveredCount: 0, ignoredCount: 1, syntaxErrorCount: 1,
    skippedCount: 1, totalMutantsCount: 13,
  } });
  expect(parseInfectionReport(inf)).toEqual(
    { total: 13, killed: 9, survived: 1, equivalent: 3 });
  expect(parseInfectionReport(JSON.stringify({ stats: {
    killedCount: 9, escapedCount: 1, notCoveredCount: 0,
  } }))).toEqual({ total: 10, killed: 9, survived: 1, equivalent: 0 });
  expect(() => parseInfectionReport(JSON.stringify({ stats: {
    killedCount: -1, escapedCount: 0, notCoveredCount: 0,
  } }))).toThrow("invalid Infection stat: killedCount");
  expect(() => parseInfectionReport(JSON.stringify({ stats: {
    killedCount: 9, escapedCount: 1, notCoveredCount: 0, totalMutantsCount: 99,
  } }))).toThrow("inconsistent Infection totalMutantsCount");
  const sh = "KILLED M01\nmutate-hooks: 41/41 killed (100%), 0 survived\n";
  expect(parseShellMutationOutput(sh)).toEqual(
    { total: 41, killed: 41, survived: 0, equivalent: 0 });
  expect(() => parseShellMutationOutput(
    "mutate-ups: 9/10 killed (90%), 2 survived"))
    .toThrow("inconsistent shell mutation counts");
  expect(() => parseShellMutationOutput("no summary"))
    .toThrow("malformed shell mutation output");
});

test("evaluateMutationScore enforces >= 90%, justification, waivers", () => {
  expect(evaluateMutationScore(
    { total: 10, killed: 9, survived: 1, equivalent: 0 })).toMatchObject(
    { passed: true, scorePct: 90, minScore: 90 });
  expect(evaluateMutationScore(
    { total: 100, killed: 89, survived: 11, equivalent: 0 })).toMatchObject(
    { passed: false, scorePct: 89, reason: "mutation score 89% below 90%" });
  expect(evaluateMutationScore(
    { total: 15, killed: 9, survived: 1, equivalent: 5 })).toMatchObject(
    { passed: true, scorePct: 90 });
  expect(evaluateMutationScore(
    { total: 2, killed: 0, survived: 0, equivalent: 2 })).toMatchObject({
    passed: false, scorePct: 0,
    reason: "zero non-equivalent mutants without written justification",
  });
  expect(evaluateMutationScore(
    { total: 0, killed: 0, survived: 0, equivalent: 0 }, 90,
    { justification: "pure type-only constants" })).toMatchObject(
    { passed: true, scorePct: 100, reason: undefined });
  expect(() => evaluateMutationScore(
    { total: 5, killed: 3, survived: 1, equivalent: 0 }))
    .toThrow("invalid mutation counts");
  const now = Date.parse("2026-12-05T12:00:00Z");
  const waiver: MutationWaiver = {
    id: "W-1", target: "ts:pipeline", ownerApproved: true,
    expiresAtIso: "2026-12-06T00:00:00Z", reason: "temporary owner waiver",
  };
  expect(evaluateMutationScore(
    { total: 10, killed: 8, survived: 2, equivalent: 0 }, 90,
    { waiver, target: "ts:pipeline", nowMs: now })).toMatchObject(
    { passed: true, waivedBy: "W-1", scorePct: 80 });
  expect(evaluateMutationScore(
    { total: 10, killed: 8, survived: 2, equivalent: 0 }, 90,
    { waiver: { ...waiver, expiresAtIso: "2026-12-05T12:00:00Z" },
      target: "ts:pipeline", nowMs: now }).passed).toBe(false);
  expect(evaluateMutationScore(
    { total: 10, killed: 8, survived: 2, equivalent: 0 }, 90,
    { waiver: { ...waiver, ownerApproved: false },
      target: "ts:pipeline", nowMs: now }).passed).toBe(false);
});

test("runMutationSuite runs 4 languages, waivers, errors, budget",
  async () => {
    const reports: Record<string, string> = {
      "backend/build/reports/pitest/mutations.xml":
        "Generated 10 mutations Killed 9",
    "pipeline/reports/mutation.json": JSON.stringify({ files: { a: {
      mutants: [{ status: "Killed" }, { status: "Survived" }] } } }),
    "xenforo/reports/infection-summary.json": JSON.stringify({ stats: {
      killedCount: 9, escapedCount: 1, notCoveredCount: 0 } }),
  };
  const exec: QualityExecutor = async (_p, rp) => ({
    exitCode: rp === "pipeline/reports/mutation.json" ? 1 : 0,
    output: rp ? "stryker failed"
      : "mutate-hooks: 10/10 killed (100%), 0 survived",
    reportContent: rp ? reports[rp] : undefined,
  });
  let tick = 1000;
  const ok = await runMutationSuite([
    "backend/src/main/java/org/meanders/A.java", "pipeline/src/a.ts",
    "xenforo/src/B.php", "tools/hooks/check-staged.sh",
  ], exec, {
    nowMs: () => (tick += 1000),
    waivers: [
      { id: "W-OLD", target: "ts:pipeline", ownerApproved: true,
        expiresAtIso: "1970-01-01T00:00:00Z", reason: "expired" },
      { id: "W-9", target: "ts:pipeline", ownerApproved: true,
        expiresAtIso: "2099-01-01T00:00:00Z", reason: "approved" },
    ],
  });
  expect(ok.passed).toBe(true);
  expect(ok.steps.map((s) => [s.moduleKey, s.scorePct, s.waivedBy])).toEqual([
    ["java:backend", 90, undefined], ["ts:pipeline", 50, "W-9"],
    ["php:xenforo", 90, undefined],
    ["shell:tools/hooks/check-staged.sh", 100, undefined],
  ]);
});

test("runMutationSuite fails closed on missing report, exit, throw",
  async () => {
    const miss = await runMutationSuite(["pipeline/src/a.ts"], async () => ({
      exitCode: 0, output: " err ", reportContent: "  " }));
    expect(miss.passed).toBe(false);
    expect(miss.steps[0]!.output)
      .toBe("missing mutation report for ts:pipeline: err");
    const m2 = await runMutationSuite(["pipeline/src/a.ts"], async () => ({
      exitCode: 0, output: "", reportContent: "" }));
    expect(m2.steps[0]!.output).toBe("missing mutation report for ts:pipeline");
    const badExit = await runMutationSuite(["tools/hooks/check-staged.sh"],
      async () => ({ exitCode: 1,
        output: "mutate-hooks: 10/10 killed (100%), 0 survived" }));
    expect(badExit.passed).toBe(false);
    const boom = await runMutationSuite(["pipeline/src/a.ts"],
      async () => { throw "crash"; });
    expect(boom.steps[0]!.output).toBe("crash");
  });

test("runMutationSuite enforces Gap 235 runtime budget pre and post",
  async () => {
    let calls = 0, now = 0, t2 = 0;
    const rPre = await runMutationSuite(
      ["pipeline/src/a.ts", "xenforo/src/b.php"], async () => {
        calls++; return { exitCode: 0, output: "" };
      }, { budgetSeconds: 10, startMs: 0, nowMs: () => (now += 11000) });
    expect([rPre.passed, rPre.budgetExceeded, calls]).toEqual([false, true, 0]);
    const rPost = await runMutationSuite(
      ["tools/hooks/check-staged.sh", "tools/ctl/meanders-ctl.sh"],
      async () => {
        calls++; t2 += 12000;
        return { exitCode: 0,
          output: "mutate-hooks: 10/10 killed (100%), 0 survived" };
      }, { budgetSeconds: 10, startMs: 0, nowMs: () => t2 });
    expect([rPost.passed, rPost.budgetExceeded, calls])
      .toEqual([false, true, 1]);
  });
