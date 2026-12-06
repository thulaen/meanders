// Unit tests for Tier 3 changed-module 100% coverage runner and aggregator.
// REQ: REQ-15-041
// REQ: REQ-15-113
// REQ: REQ-15-114
// REQ: REQ-15-120
// REQ: REQ-29-004
// REQ: REQ-33-001

import { expect, test } from "vitest";
import {
  assertQualityPassed, assertSuitePassed, classifyCoverageTargets,
  evaluateCoverageMetrics, formatQualityReport, parseCloverXml,
  parseJacocoXml, parseVitestSummary, runCoverageSuite, runTier3Quality,
} from "../src/coverage.js";
import type { QualityExecutor } from "../src/mutation.js";

test("classifyCoverageTargets maps all 4 languages and skips docs", () => {
  expect(classifyCoverageTargets(["docs/ownership.md"])).toEqual([]);
  const tgts = classifyCoverageTargets([
    "backend/aegis/src/main/java/org/meanders/aegis/A.java",
    "backend/src/main/java/org/meanders/B.java",
    "pipeline/src/coverage.ts", "frontend/src/App.tsx",
    "xenforo/src/Bridge.php", "tools/hooks/check-staged.sh",
    "tools/host/setup-toolchains.sh", "tools/spikes/corretto25-spike.sh",
  ]);
  expect(tgts.map((t) => [t.moduleKey, t.plan.args, t.reportPath])).toEqual([
    ["java:aegis", ["./gradlew", "-p", "backend", ":aegis:test",
      ":aegis:jacocoTestReport", ":aegis:jacocoTestCoverageVerification"],
    "backend/aegis/build/reports/jacoco/test/jacocoTestReport.xml"],
    ["java:backend", ["./gradlew", "-p", "backend", ":test",
      ":jacocoTestReport", ":jacocoTestCoverageVerification"],
    "backend/build/reports/jacoco/test/jacocoTestReport.xml"],
    ["ts:pipeline", ["pnpm", "--dir", "pipeline", "test",
      "--coverage.reporter=json-summary"],
    "pipeline/reports/coverage/coverage-summary.json"],
    ["ts:frontend", ["pnpm", "--dir", "frontend", "test",
      "--coverage.reporter=json-summary"],
    "frontend/reports/coverage/coverage-summary.json"],
    ["php:xenforo", ["composer", "--working-dir=xenforo", "test:coverage"],
      "xenforo/reports/clover.xml"],
    ["shell:hooks", ["bash", "tools/hooks/tests/run-all.sh"], undefined],
    ["shell:tools/host/tests/test-toolchains.sh",
      ["bash", "tools/host/tests/test-toolchains.sh"], undefined],
    ["shell:tools/spikes/tests/test-corretto25-spike.sh",
      ["bash", "tools/spikes/tests/test-corretto25-spike.sh"], undefined],
  ]);
});

test("parseJacocoXml reads report counters, MC/DC, and fails closed", () => {
  const xml = [
    "<report><package><counter type='LINE' missed='5' covered='5'/>",
    "<counter type='BRANCH' missed='2' covered='2'/></package>",
    "<counter type='LINE' missed='0' covered='40'/>",
    "<counter type='BRANCH' missed='0' covered='12'/></report>",
  ].join("");
  expect(parseJacocoXml(xml, 100)).toEqual(
    { linePct: 100, branchPct: 100, mcdcPct: 100 });
  const branchless = "<report><counter type='LINE' missed='0' covered='5'/>" +
    "<counter type='BRANCH' missed='0' covered='0'/></report>";
  expect(parseJacocoXml(branchless)).toEqual({ linePct: 100, branchPct: 100 });
  const noBr = "<report><counter type='LINE' missed='0' covered='5'/></report>";
  expect(parseJacocoXml(noBr)).toEqual({ linePct: 100, branchPct: 100 });
  const sub = "<report><counter type='LINE' missed='1' covered='9'/>" +
    "<counter type='BRANCH' missed='0' covered='4'/></report>";
  expect(parseJacocoXml(sub)).toEqual({ linePct: 90, branchPct: 100 });
  expect(() => parseJacocoXml("nope")).toThrow("malformed JaCoCo XML report");
  expect(() => parseJacocoXml("<report><counter type='LINE' missed='0' " +
    "covered='0'/><counter type='BRANCH' missed='0' covered='0'/></report>"))
    .toThrow("missing LINE counter");
});

test("parseVitestSummary and parseCloverXml validate strict metrics", () => {
  const vit = JSON.stringify({ total: {
    lines: { pct: 100 }, branches: { pct: 100 },
    statements: { pct: 100 }, functions: { pct: 100 },
  } });
  expect(parseVitestSummary(vit)).toEqual(
    { linePct: 100, branchPct: 100, statementPct: 100, functionPct: 100 });
  expect(() => parseVitestSummary(JSON.stringify({ total: {
    lines: { pct: 101 }, branches: { pct: 100 },
    statements: { pct: 100 }, functions: { pct: 100 },
  } }))).toThrow("invalid Vitest coverage metric: lines");
  expect(() => parseVitestSummary("{bad")).toThrow("malformed Vitest");
  const clv = [
    "<coverage><project><file><metrics statements='2' coveredstatements='1'",
    " conditionals='0' coveredconditionals='0' methods='1'",
    " coveredmethods='1'/></file><metrics statements='10'",
    " coveredstatements='10' conditionals='0' coveredconditionals='0'",
    " methods='4' coveredmethods='4'/></project></coverage>",
  ].join("");
  expect(parseCloverXml(clv)).toEqual(
    { linePct: 100, branchPct: 100, functionPct: 100 });
  expect(() => parseCloverXml("bad")).toThrow("malformed Clover XML report");
  expect(() => parseCloverXml("<project></project>"))
    .toThrow("Clover XML missing project metrics");
  expect(() => parseCloverXml("<project><file><metrics statements='1' " +
    "coveredstatements='1' conditionals='0' coveredconditionals='0' " +
    "methods='1' coveredmethods='1'/></file></project>"))
    .toThrow("Clover XML missing project metrics");
  expect(() => parseCloverXml("<project><metrics statements='1'/></project>"))
    .toThrow("Clover XML missing coveredstatements");
  expect(() => parseCloverXml("<project><metrics statements='2' " +
    "coveredstatements='3' conditionals='0' coveredconditionals='0' " +
    "methods='1' coveredmethods='1'/></project>"))
    .toThrow("invalid Clover XML metric counts");
});

test("evaluateCoverageMetrics requires strict 100% on every metric", () => {
  expect(evaluateCoverageMetrics({ linePct: 100, branchPct: 100,
    statementPct: 100, functionPct: 100, mcdcPct: 100 }).passed).toBe(true);
  const bad = evaluateCoverageMetrics({ linePct: 99.9, branchPct: 100,
    statementPct: Number.NaN, functionPct: 101, mcdcPct: 95 });
  expect(bad.passed).toBe(false);
  expect(bad.reasons).toEqual([
    "line coverage 99.9% !== 100%", "statement coverage NaN% !== 100%",
    "function coverage 101% !== 100%", "mcdc coverage 95% !== 100%",
  ]);
});

test("runCoverageSuite checks 4 languages, errors, and budget", async () => {
  const reports: Record<string, string> = {
    "backend/build/reports/jacoco/test/jacocoTestReport.xml":
      "<report><counter type='LINE' missed='0' covered='10'/>" +
      "<counter type='BRANCH' missed='0' covered='4'/></report>",
    "pipeline/reports/coverage/coverage-summary.json": JSON.stringify({
      total: { lines: { pct: 100 }, branches: { pct: 100 },
        statements: { pct: 100 }, functions: { pct: 100 } } }),
    "xenforo/reports/clover.xml": "<project><metrics statements='4' " +
      "coveredstatements='4' conditionals='2' coveredconditionals='2' " +
      "methods='1' coveredmethods='1'/></project>",
  };
  const exec: QualityExecutor = async (_p, rp) => ({
    exitCode: 0, output: "ok", reportContent: rp ? reports[rp] : undefined });
  const ok = await runCoverageSuite([
    "backend/src/main/java/org/meanders/A.java", "pipeline/src/a.ts",
    "xenforo/src/B.php", "tools/hooks/check-staged.sh",
  ], exec, { mcdcByModule: { "java:backend": 100 } });
  expect(ok.passed).toBe(true);
  expect(ok.steps).toHaveLength(4);
  const badMcdc = await runCoverageSuite(
    ["backend/src/main/java/org/meanders/A.java"], exec,
    { mcdcByModule: { "java:backend": 90 } });
  expect(badMcdc.passed).toBe(false);
  expect(badMcdc.steps[0]!.output).toContain("mcdc coverage 90% !== 100%");
  const shFail = await runCoverageSuite(["tools/hooks/check-staged.sh"],
    async () => ({ exitCode: 1, output: "  shell fail  " }));
  expect(shFail.passed).toBe(false);
  expect(shFail.steps[0]!.output).toBe("shell fail");
});

test("runCoverageSuite fails closed on missing report, exit, throw",
  async () => {
    const vit = JSON.stringify({ total: { lines: { pct: 100 },
      branches: { pct: 100 }, statements: { pct: 100 },
      functions: { pct: 100 } } });
    const miss = await runCoverageSuite(["pipeline/src/a.ts"],
      async () => ({ exitCode: 0, output: "", reportContent: "" }));
    expect(miss.steps[0]!.output)
      .toBe("missing coverage report for ts:pipeline");
    const badExit = await runCoverageSuite(["pipeline/src/a.ts"], async () => ({
      exitCode: 1, output: " vitest err ", reportContent: vit }));
    expect(badExit.passed).toBe(false);
    expect(badExit.steps[0]!.output).toBe("vitest err");
    const thrown = await runCoverageSuite(["pipeline/src/a.ts"],
      async () => { throw "boom"; });
    expect(thrown.steps[0]!.output).toBe("boom");
  });

test("runTier3Quality aggregates reports and formats pass/fail", async () => {
  const files: Record<string, string> = {
    "pipeline/reports/coverage/coverage-summary.json": JSON.stringify({
      total: { lines: { pct: 100 }, branches: { pct: 100 },
        statements: { pct: 100 }, functions: { pct: 100 } } }),
    "pipeline/reports/mutation.json": JSON.stringify({ files: {
      a: { mutants: [{ status: "Killed" }] } } }),
  };
  let now = 1000;
  const rep = await runTier3Quality(["pipeline/src/a.ts"], {
    commitSha: "HEAD", serviceUser: "meanders-ci", minScore: 90,
    budgetSeconds: 100, nowMs: () => (now += 1000),
  }, async (_p, rp) => ({
    exitCode: 0, output: "", reportContent: rp ? files[rp] : undefined }));
  expect(rep.passed).toBe(true);
  expect(rep.p0IssueRequired).toBe(false);
  const txt = assertQualityPassed(rep);
  expect(txt).toContain(
    "STATUS=PASS\nCOMMIT=HEAD\nSERVICE_USER=meanders-ci\n");
  expect(txt).toContain("PASS cov:ts:pipeline\nPASS mut:ts:pipeline (100%)");
  expect(assertSuitePassed("cov", true, false, []))
    .toBe("PASS cov (0 targets)");
  expect(() => assertSuitePassed("cov", false, true, [
    { moduleKey: "ts:pipeline", passed: false, output: "low" },
  ])).toThrow("FAIL cov (budgetExceeded=true): ts:pipeline: low");
  const fail = await runTier3Quality(["pipeline/src/a.ts"], {
    commitSha: "HEAD", serviceUser: "meanders-ci",
  }, async () => ({ exitCode: 1, output: "err", reportContent: "" }));
  expect(formatQualityReport(fail)).toContain(
    "FAIL cov:ts:pipeline: missing coverage report for ts:pipeline: err");
  expect(formatQualityReport(fail)).toContain(
    "FAIL mut:ts:pipeline (0%): missing mutation report for ts:pipeline: err");
});

test("runTier3Quality enforces shared Gap 235 runtime budget", async () => {
  let slow = 0;
  const over = await runTier3Quality(["pipeline/src/a.ts"], {
    budgetSeconds: 5, nowMs: () => (slow += 6000),
  }, async () => ({ exitCode: 0, output: "" }));
  expect(over.passed).toBe(false);
  expect(over.budgetExceeded).toBe(true);
  expect(over.mutation.steps).toEqual([]);
  expect(formatQualityReport(over)).toContain("BUDGET_EXCEEDED=true");
  expect(() => assertQualityPassed(over)).toThrow("STATUS=FAIL");
});

test("coverage parsers and runTier3Quality cover boundary cases", async () => {
  expect(() => parseJacocoXml("</report>")).toThrow("missing LINE");
  expect(parseJacocoXml("<package></package>" +
    "<counter type='LINE' missed='0' covered='2'/>" +
    "<counter type='BRANCH' missed='0' covered='2'/></report>"))
    .toEqual({ linePct: 100, branchPct: 100 });
  expect(parseVitestSummary(JSON.stringify({ total: {
    lines: { pct: 0 }, branches: { pct: 100 },
    statements: { pct: 100 }, functions: { pct: 100 },
  } }))).toEqual({ linePct: 0, branchPct: 100,
    statementPct: 100, functionPct: 100 });
  expect(() => parseVitestSummary(JSON.stringify({ total: {
    lines: { pct: -1 }, branches: { pct: 100 },
    statements: { pct: 100 }, functions: { pct: 100 },
  } }))).toThrow("invalid Vitest coverage metric: lines");
  expect(() => parseVitestSummary(JSON.stringify({ total: {
    lines: null, branches: { pct: 100 },
    statements: { pct: 100 }, functions: { pct: 100 },
  } }))).toThrow("invalid Vitest coverage metric: lines");
  expect(() => parseCloverXml("</project>")).toThrow("missing project metrics");
  expect(() => parseCloverXml("<project><metrics statements='0' " +
    "coveredstatements='0' conditionals='0' coveredconditionals='0' " +
    "methods='0' coveredmethods='0'/></project>")).toThrow("invalid Clover");
  expect(() => parseCloverXml("<project><metrics statements='2' " +
    "coveredstatements='2' conditionals='1' coveredconditionals='2' " +
    "methods='1' coveredmethods='1'/></project>")).toThrow("invalid Clover");
  expect(() => parseCloverXml("<project><metrics statements='2' " +
    "coveredstatements='2' conditionals='1' coveredconditionals='1' " +
    "methods='1' coveredmethods='2'/></project>")).toThrow("invalid Clover");
  expect(evaluateCoverageMetrics({ linePct: 100, branchPct: 90 }).reasons)
    .toEqual(["branch coverage 90% !== 100%"]);
});

test("runTier3Quality isolates cov/mut failures and exact budgets",
  async () => {
    const covOk = JSON.stringify({ total: { lines: { pct: 100 },
      branches: { pct: 100 }, statements: { pct: 100 },
      functions: { pct: 100 } } });
    const mutOk = JSON.stringify({ files: { a: { mutants: [
      { status: "Killed" }] } } });
    const mutLow = JSON.stringify({ files: { a: { mutants: [
      { status: "Killed" }, { status: "Survived" }] } } });
    let t = 1000;
    const covPassMutFail = await runTier3Quality(["pipeline/src/a.ts"], {
      budgetSeconds: 10, nowMs: () => t,
    }, async () => ({ exitCode: 0, output: "", reportContent: covOk }),
    async () => { t += 10000; return { exitCode: 0, output: "",
      reportContent: mutLow }; });
    expect(covPassMutFail.passed).toBe(false);
    expect(covPassMutFail.budgetExceeded).toBe(false);
    expect(covPassMutFail.elapsedSeconds).toBe(10);
    expect(formatQualityReport(covPassMutFail))
      .toContain("P0_ISSUE_REQUIRED=true");
    expect(covPassMutFail.coverage.steps[0]!.output).toBe("");
    let t2 = 1000;
    const mutOver = await runTier3Quality(["pipeline/src/a.ts"], {
      budgetSeconds: 5, nowMs: () => t2,
    }, async () => ({ exitCode: 0, output: "", reportContent: covOk }),
    async () => { t2 += 6000; return { exitCode: 0, output: "",
      reportContent: mutOk }; });
    expect(mutOver.budgetExceeded).toBe(true);
    expect(mutOver.passed).toBe(false);
  });

test("runTier3Quality propagates minScore and assertSuitePassed filters",
  async () => {
    const mutOk = JSON.stringify({ files: { a: { mutants: [
      { status: "Killed" }] } } });
    const covFailMutOk = await runTier3Quality(["pipeline/src/a.ts"], {
      minScore: 95, justification: "none", mcdcByModule: {},
    }, async () => ({ exitCode: 0, output: "", reportContent: "  " }),
    async () => ({ exitCode: 0, output: "", reportContent: mutOk }));
    expect(covFailMutOk.passed).toBe(false);
    expect(covFailMutOk.mutation.minScore).toBe(95);
    expect(() => assertSuitePassed("m", false, false, [
      { moduleKey: "ok", passed: true, output: "x" },
      { moduleKey: "bad", passed: false, output: "y" },
    ])).toThrow(/^FAIL m \(budgetExceeded=false\): bad: y$/);
    const shOk = await runCoverageSuite(["tools/hooks/check-staged.sh"],
      async () => ({ exitCode: 0, output: "noisy" }));
    expect(shOk.steps[0]!.output).toBe("");
    const covNames = classifyCoverageTargets(["pipeline/src/a.ts",
      "tools/hooks/check-staged.sh"]);
    expect(covNames.map((c) => c.plan.name)).toEqual(
      ["cov-ts-pipeline", "cov-shell-hooks"]);
  });
