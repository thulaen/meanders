// Edge-case and boundary tests for Tier 3 mutation runner (ADR-0098).
// REQ: REQ-15-041
// REQ: REQ-15-113
// REQ: REQ-15-114
// REQ: REQ-15-120
// REQ: REQ-29-004
// REQ: REQ-33-001

import { expect, test } from "vitest";
import { classifyCoverageTargets } from "../src/coverage.js";
import {
  classifyChangedModules, classifyMutationTargets, evaluateMutationScore,
  parseInfectionReport, parseJsonObj, parsePitestReport,
  parseShellMutationOutput, parseStrykerReport, resolveShellStem,
  runBudgeted, runMutationSuite, type MutationWaiver,
} from "../src/mutation.js";

test("all hook targets use --target and non-matching files are ignored", () => {
  const hookTargets = [
    "check-commit-msg", "review-receipt", "readiness/common", "check-staged",
    "readiness/rules-r13", "check-readiness", "readiness/rules-r14",
    "check-heavy-gate", "check-privacy-encoding",
  ];
  for (const h of hookTargets) {
    const p = `tools/hooks/${h}.sh`;
    const ts = classifyMutationTargets([p]);
    expect(ts).toHaveLength(1);
    expect(ts[0]!.plan.name).toBe("mutate-shell-hooks");
    expect(ts[0]!.plan.args).toEqual(
      ["bash", "tools/hooks/tests/mutate-hooks.sh", "--target", p]);
  }
  const ignored = [
    "backend/aegis/README.md", "backend/README.md", "pipeline/package.json",
    "frontend/index.html", "frontend/src/a.ts.bak", "xenforo/addon.json",
    "tools/hooks/README.md", "other/tools/host/setup-ups.sh",
    "tools/host/setup-ups.sh.bak", "other/a.java", "other/a.ts",
    "other/a.tsx", "other/a.php",
  ];
  expect(classifyMutationTargets(ignored)).toEqual([]);
  const fe = classifyMutationTargets(["frontend/src/main.ts"]);
  expect(fe.map((t) => [t.moduleKey, t.plan.name])).toEqual([
    ["ts:frontend", "mutate-ts-frontend"],
  ]);
  const cfgs = classifyMutationTargets([
    "backend/build.gradle.kts", "pipeline/vitest.config.mjs",
    "frontend/stryker.config.json", "xenforo/infection.json5",
  ]);
  expect(cfgs.map((t) => t.moduleKey)).toEqual([
    "java:backend", "ts:pipeline", "ts:frontend", "php:xenforo",
  ]);
});

test("classifier sorts packages, hooks, and checks plan names", () => {
  const mod = classifyChangedModules([
    "backend/aegis/src/main/java/org/meanders/aegis/z/Z.java",
    "backend/aegis/src/main/java/org/meanders/aegis/a/A.java",
    "tools/hooks/z.sh", "tools/hooks/a.sh",
  ]);
  expect(mod.javaAegis).toEqual(
    ["org.meanders.aegis.a.*", "org.meanders.aegis.z.*"]);
  expect(mod.hooks).toEqual(["tools/hooks/a.sh", "tools/hooks/z.sh"]);
  const all = classifyMutationTargets([
    "backend/aegis/A.java", "backend/B.java", "pipeline/src/a.ts",
    "frontend/src/a.ts", "xenforo/a.php", "tools/host/setup-ups.sh",
  ]);
  expect(all.map((t) => t.plan.name)).toEqual([
    "mutate-java-aegis", "mutate-java-backend", "mutate-ts-pipeline",
    "mutate-ts-frontend", "mutate-php-xenforo", "mutate-shell-ups",
  ]);
  expect(resolveShellStem("tools/host/my-setup-tool.sh")).toBe("my-setup-tool");
  expect(resolveShellStem("tools/host/a.sh.bak")).toBe("a.sh.bak");
  expect(classifyChangedModules(
    ["backend/src/main/java/org/meanders/A.java.bak"]).javaMain).toEqual([]);
});

test("runBudgeted enforces exact > boundary and elapsed math", async () => {
  let now = 5000;
  const exact = await runBudgeted(["a", "b"], 10, () => now, 5000,
    async (x) => { now += 5000; return x; });
  expect(exact).toEqual({
    steps: ["a", "b"], elapsedSeconds: 10, budgetExceeded: false,
  });
  const neg = await runBudgeted([], 10, () => 1000, 5000, async (x) => x);
  expect(neg.elapsedSeconds).toBe(0);
  let t = 1000;
  const postStop = await runBudgeted(["a", "b"], 2, () => t, 1000,
    async (x) => { t += 3000; return x; });
  expect(postStop).toEqual({
    steps: ["a"], elapsedSeconds: 3, budgetExceeded: true,
  });
});

test("parsers reject null values, extra whitespace, and bad counts", () => {
  expect(() => parseJsonObj("null", "a", "L")).toThrow("L missing a object");
  expect(() => parseJsonObj("{\"a\":null}", "a", "L"))
    .toThrow("L missing a object");
  expect(() => parseJsonObj("{\"a\":5}", "a", "L"))
    .toThrow("L missing a object");
  expect(parsePitestReport("Generated  10  mutations  Killed  10"))
    .toEqual({ total: 10, killed: 10, survived: 0, equivalent: 0 });
  expect(() => parseStrykerReport("{\"files\":{\"a\":null}}"))
    .toThrow("missing mutants array");
  expect(() => parseStrykerReport("{\"files\":{\"a\":{\"mutants\":[null]}}}"))
    .toThrow("missing Stryker status");
  expect(parseInfectionReport(JSON.stringify({ stats: {
    killedCount: 8, escapedCount: 1, notCoveredCount: 1,
  } }))).toEqual({ total: 10, killed: 8, survived: 2, equivalent: 0 });
  expect(() => parseInfectionReport(JSON.stringify({ stats: {
    escapedCount: 0, notCoveredCount: 0,
  } }))).toThrow("invalid Infection stat: killedCount");
  expect(parseShellMutationOutput("mutate-ups: 9/10 killed (90%), 1 survived"))
    .toEqual({ total: 10, killed: 9, survived: 1, equivalent: 0 });
});

test("evaluateMutationScore and runMutationSuite edge cases", async () => {
  expect(() => evaluateMutationScore(
    { total: 0, killed: 1, survived: -1, equivalent: 0 }))
    .toThrow("invalid mutation counts");
  expect(() => evaluateMutationScore(
    { total: 2, killed: 1.5, survived: 0.5, equivalent: 0 }))
    .toThrow("invalid mutation counts");
  const now = Date.parse("2026-12-05T12:00:00Z");
  const base: MutationWaiver = {
    id: "W-2", target: "ts:pipeline", ownerApproved: true,
    expiresAtIso: "2026-12-06T00:00:00Z", reason: "ok",
  };
  const low = { total: 10, killed: 8, survived: 2, equivalent: 0 };
  for (const w of [
    { ...base, id: "   " }, { ...base, reason: "  " },
    { ...base, target: "php:xenforo" }, { ...base, expiresAtIso: "not-a-date" },
  ]) {
    expect(evaluateMutationScore(low, 90,
      { waiver: w, target: "ts:pipeline", nowMs: now }).passed).toBe(false);
  }
  expect(evaluateMutationScore(low, 90,
    { waiver: base, target: "ts:pipeline" }).passed).toBe(false);
  const okStep = await runMutationSuite(["tools/hooks/check-staged.sh"],
    async () => ({ exitCode: 0,
      output: "mutate-hooks: 10/10 killed (100%), 0 survived" }));
  expect(okStep.steps[0]!.output).toBe("");
  const failExit = await runMutationSuite(["tools/hooks/check-staged.sh"],
    async () => ({ exitCode: 1,
      output: "  mutate-hooks: 10/10 killed (100%), 0 survived  " }));
  expect(failExit.steps[0]!.output)
    .toBe("mutate-hooks: 10/10 killed (100%), 0 survived");
  const wPick = await runMutationSuite(["pipeline/src/a.ts"], async () => ({
    exitCode: 1, output: "low",
    reportContent: JSON.stringify({ files: { a: { mutants: [
      { status: "Killed" }, { status: "Survived" }] } } }),
  }), { nowMs: () => now, waivers: [{ ...base, target: "php:xenforo" }] });
  expect(wPick.passed).toBe(false);
});

test("pgbackrest-ssh-filter.sh aliases cleanly to backup-layout suite", () => {
  expect(resolveShellStem("tools/host/pgbackrest-ssh-filter.sh"))
    .toBe("backup-layout");
  const tgts = classifyMutationTargets([
    "tools/host/setup-backup-layout.sh",
    "tools/host/pgbackrest-ssh-filter.sh",
  ]);
  expect(tgts.map((t) => [t.moduleKey, t.plan.args])).toEqual([
    ["shell:tools/host/tests/mutate-backup-layout.sh",
      ["bash", "tools/host/tests/mutate-backup-layout.sh"]],
  ]);
});

test("tools/fixtures scripts map to synthetic-corpus test and mutation", () => {
  expect(resolveShellStem("tools/fixtures/verify-synthetic-corpus.sh"))
    .toBe("synthetic-corpus");
  const files = [
    "tools/fixtures/verify-synthetic-corpus.sh",
    "tools/fixtures/tests/test-synthetic-corpus.sh",
  ];
  expect(classifyCoverageTargets(files).map((t) => [t.moduleKey, t.plan.args]))
    .toEqual([["shell:tools/fixtures/tests/test-synthetic-corpus.sh",
      ["bash", "tools/fixtures/tests/test-synthetic-corpus.sh"]]]);
  expect(classifyMutationTargets(files).map((t) => [t.moduleKey, t.plan.args]))
    .toEqual([["shell:tools/fixtures/tests/mutate-synthetic-corpus.sh",
      ["bash", "tools/fixtures/tests/mutate-synthetic-corpus.sh"]]]);
});
