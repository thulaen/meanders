// Unit and live-repo integration tests for Tier 3 readiness and ADR-0100.
// REQ: REQ-15-069
// REQ: REQ-15-110
// REQ: REQ-15-121
// REQ: REQ-23-088
// REQ: REQ-23-089
// REQ: REQ-23-090
// REQ: REQ-23-094
// REQ: REQ-33-001

import { execFile } from "node:child_process";
import { existsSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { expect, test } from "vitest";
import {
  BUILD_STAGES, CI_DEFAULTS, assertTier3Passed, buildHeavyGatePlan,
  buildHookTestsPlan, buildInferPlan, buildReadinessAllPlan,
  buildReadinessCommitPlan, buildReviewReceiptPlan, formatTier3Report,
  requiresHeavyState, runGatePlan, runTier3Readiness, validateBuildStage,
  validateCommitSha, validateSafePath, validateServiceIdentity,
  type GateCommandPlan, type GateExecutor,
} from "../src/readiness.js";

const execFileAsync = promisify(execFile);
function findRepoRoot(start: string): string {
  let cur = start;
  for (let i = 0; i < 8; i++) {
    if (existsSync(path.join(cur, "tools/hooks/check-heavy-gate.sh"))) {
      return cur;
    }
    cur = path.dirname(cur);
  }
  throw new Error("repo root not found");
}
const REPO_ROOT = findRepoRoot(path.dirname(fileURLToPath(import.meta.url)));

test("validateCommitSha accepts HEAD and hex SHAs, rejects invalid", () => {
  expect(validateCommitSha()).toBe("HEAD");
  expect(validateCommitSha("HEAD")).toBe("HEAD");
  expect(validateCommitSha(" 3b44759 ")).toBe("3b44759");
  expect(validateCommitSha("a".repeat(64))).toBe("a".repeat(64));
  expect(() => validateCommitSha("")).toThrow("invalid commit sha: ");
  expect(() => validateCommitSha("abc123")).toThrow("invalid commit sha");
  expect(() => validateCommitSha("a".repeat(65))).toThrow("invalid commit sha");
  expect(() => validateCommitSha("--all")).toThrow("invalid commit sha");
  expect(() => validateCommitSha("deadbee;rm")).toThrow("invalid commit sha");
});

test("validateBuildStage and requiresHeavyState enforce stage list", () => {
  expect(BUILD_STAGES).toEqual(["B0", "B0.5", "B1", "B2", "B3", "B4", "B5"]);
  expect(validateBuildStage()).toBe("B0.5");
  for (const s of ["B0", "B0.5", "B1", "B2", "B3"] as const) {
    expect(validateBuildStage(s)).toBe(s);
    expect(requiresHeavyState(s)).toBe(false);
  }
  for (const s of ["B4", "B5"] as const) {
    expect(validateBuildStage(s)).toBe(s);
    expect(requiresHeavyState(s)).toBe(true);
  }
  expect(() => validateBuildStage("B6")).toThrow("invalid build stage: B6");
  expect(() => validateBuildStage("")).toThrow("invalid build stage: ");
});

test("validateServiceIdentity rejects root and malformed names", () => {
  expect(validateServiceIdentity()).toBe("meanders-ci");
  expect(validateServiceIdentity("ci_runner-1")).toBe("ci_runner-1");
  expect(validateServiceIdentity("_svc")).toBe("_svc");
  expect(() => validateServiceIdentity("root")).toThrow(
    "invalid service user: root");
  expect(() => validateServiceIdentity("0user")).toThrow(
    "invalid service user: 0user");
  expect(() => validateServiceIdentity("BadUser")).toThrow(
    "invalid service user");
  expect(() => validateServiceIdentity("a".repeat(33))).toThrow(
    "invalid service user");
  expect(() => validateServiceIdentity("")).toThrow("invalid service user: ");
});

test("validateSafePath rejects relative, traversal, double-slash, ctrl", () => {
  expect(validateSafePath("/srv/data/x.json", "p")).toBe("/srv/data/x.json");
  expect(() => validateSafePath("rel/path", "p")).toThrow(
    "invalid p: rel/path");
  expect(() => validateSafePath("/srv/../etc", "p")).toThrow("invalid p:");
  expect(() => validateSafePath("/srv//data", "p")).toThrow("invalid p:");
  expect(() => validateSafePath("/srv/a\nb", "p")).toThrow("invalid p:");
  expect(() => validateSafePath("/srv/a\rb", "p")).toThrow("invalid p:");
  expect(() => validateSafePath("/srv/a\0b", "p")).toThrow("invalid p:");
});

test("buildHeavyGatePlan sets ADR-0100 env and mount flags", () => {
  const b05 = buildHeavyGatePlan("B0.5", false);
  expect(b05).toEqual({
    name: "heavy-gate",
    reqIds: ["REQ-23-094", "REQ-33-001"],
    args: ["bash", "tools/hooks/check-heavy-gate.sh"],
    env: {
      LC_ALL: "C.UTF-8",
      MEANDERS_HEAVY_REQUIRE_STATE: "0",
      MEANDERS_HEAVY_STATE_FILE: CI_DEFAULTS.heavyStateContainer,
    },
    mountHeavyState: false,
    p0OnFail: true,
  });
  const b4 = buildHeavyGatePlan("B4", true, CI_DEFAULTS.heavyStateHost);
  expect(b4.env["MEANDERS_HEAVY_REQUIRE_STATE"]).toBe("1");
  expect(b4.env["MEANDERS_HEAVY_STATE_FILE"]).toBe(
    "/srv/data/meanders/heavy-runs/status.json");
  expect(b4.mountHeavyState).toBe(true);
  expect(() => buildHeavyGatePlan("B5", true, "relative")).toThrow(
    "invalid heavy state path: relative");
});

test("other gate plan builders enforce MEANDERS_CI and exact args", () => {
  const rc = buildReadinessCommitPlan("cd679ef");
  expect(rc.name).toBe("readiness-commit");
  expect(rc.reqIds).toEqual(["REQ-15-110", "REQ-23-089", "REQ-33-001"]);
  expect(rc.args).toEqual([
    "bash", "tools/hooks/check-readiness.sh", "--ci", "--commit", "cd679ef"]);
  expect(rc.env).toEqual({ LC_ALL: "C.UTF-8", MEANDERS_CI: "1" });
  expect(rc.mountHeavyState).toBe(false);
  expect(rc.p0OnFail).toBe(true);
  expect(buildReadinessAllPlan()).toEqual({
    name: "readiness-all",
    reqIds: ["REQ-23-090", "REQ-33-001"],
    args: ["bash", "tools/hooks/check-readiness.sh", "--all"],
    env: { LC_ALL: "C.UTF-8", MEANDERS_CI: "1" },
    mountHeavyState: false,
    p0OnFail: true,
  });
  const rr = buildReviewReceiptPlan();
  expect(rr.args).toEqual([
    "bash", "tools/hooks/review-receipt.sh", "verify-commit", "HEAD"]);
  expect(rr.env).toEqual({ LC_ALL: "C.UTF-8" });
  expect(rr.reqIds).toEqual(["REQ-15-110", "REQ-23-088", "REQ-33-001"]);
  const ht = buildHookTestsPlan();
  expect(ht.args).toEqual(["bash", "tools/hooks/tests/run-all.sh"]);
  expect(ht.env).toEqual({ LC_ALL: "C.UTF-8" });
  expect(ht.reqIds).toEqual(["REQ-15-069", "REQ-33-001"]);
  expect(CI_DEFAULTS.inferHome).toBe("/srv/data/meanders/tools/infer-1.3.0");
  expect(CI_DEFAULTS.inferUrl).toBe(
    "https://github.com/facebook/infer/releases/download/v1.3.0/" +
      "infer-linux-x86_64-v1.3.0.tar.xz");
  expect(CI_DEFAULTS.inferSha256).toBe(
    "02be62ba931cb43e2d42bbf7abf4bd9a410cf8464cce5453934e25c90a825850");
  expect(buildInferPlan()).toEqual({
    name: "infer-racerd",
    reqIds: ["REQ-15-121", "REQ-33-001"],
    args: ["bash", "tools/hooks/check-infer-racerd.sh", "--all"],
    env: { LC_ALL: "C.UTF-8", MEANDERS_CI: "1" },
    mountHeavyState: false,
    p0OnFail: true,
  });
});

test("runGatePlan handles pass, failure, Error, and non-Error", async () => {
  const plan = buildReadinessAllPlan();
  const ok = await runGatePlan(plan, async () => ({
    exitCode: 0, output: " ok \n",
  }));
  expect(ok).toEqual({
    name: "readiness-all", reqIds: ["REQ-23-090", "REQ-33-001"],
    passed: true, exitCode: 0, output: "ok", p0Trigger: false,
  });
  const fail = await runGatePlan(plan, async () => ({
    exitCode: 2, output: " bad ",
  }));
  expect(fail.passed).toBe(false);
  expect(fail.exitCode).toBe(2);
  expect(fail.output).toBe("bad");
  expect(fail.p0Trigger).toBe(true);
  const err1 = await runGatePlan(plan, async () => {
    throw new Error("boom");
  });
  expect(err1.passed).toBe(false);
  expect(err1.exitCode).toBe(1);
  expect(err1.output).toBe("boom");
  expect(err1.p0Trigger).toBe(true);
  const err2 = await runGatePlan(plan, async () => { throw "str-boom"; });
  expect(err2.output).toBe("str-boom");
});

test("runTier3Readiness runs 6 steps and formats pass report", async () => {
  const seen: string[] = [];
  const exec: GateExecutor = async (p: GateCommandPlan) => {
    seen.push(p.name);
    return { exitCode: 0, output: "ok" };
  };
  const rep = await runTier3Readiness({}, exec);
  expect(seen).toEqual([
    "heavy-gate", "readiness-commit", "readiness-all",
    "review-receipt", "hook-tests",
  ]);
  expect(rep.passed).toBe(true);
  expect(rep.commitSha).toBe("HEAD");
  expect(rep.stage).toBe("B0.5");
  expect(rep.serviceUser).toBe("meanders-ci");
  expect(rep.p0IssueRequired).toBe(false);
  expect(rep.steps.map((s) => s.name)).toEqual([
    "heavy-gate", "readiness-commit", "readiness-all",
    "review-receipt", "commit-diff", "hook-tests",
  ]);
  const text = assertTier3Passed(rep);
  expect(text).toContain("STATUS=PASS\nCOMMIT=HEAD\nSTAGE=B0.5\n");
  expect(text).toContain("SERVICE_USER=meanders-ci\nP0_ISSUE_REQUIRED=false");
  expect(text).toContain("PASS commit-diff (exit=0)");
  expect(text).not.toContain("PASS heavy-gate (exit=0):");
});

test("runTier3Readiness fails closed on gate or diff failure", async () => {
  const okExec: GateExecutor = async () => ({ exitCode: 0, output: "" });
  const diffOnly = await runTier3Readiness({}, okExec, [
    { path: "bad1.py", content: "x=1\n", addedLines: ["x=1"] },
    { path: "bad2.py", content: "y=2\n", addedLines: ["y=2"] },
  ]);
  expect(diffOnly.passed).toBe(false);
  expect(diffOnly.p0IssueRequired).toBe(true);
  const diffStep = diffOnly.steps.find((s) => s.name === "commit-diff")!;
  expect(diffStep.exitCode).toBe(1);
  expect(diffStep.reqIds).toEqual(["REQ-15-069", "REQ-33-001"]);
  expect(diffStep.output).toBe(
    "python forbidden: bad1.py\npython forbidden: bad2.py");
  const exec: GateExecutor = async (p) =>
    p.name === "review-receipt"
      ? { exitCode: 1, output: "mismatch" }
      : p.name === "hook-tests"
        ? { exitCode: 1, output: "" }
        : { exitCode: 0, output: "" };
  const rep = await runTier3Readiness(
    { commitSha: "3b44759", stage: "B4", hasHeavyState: true }, exec, [],
  );
  expect(rep.passed).toBe(false);
  expect(rep.p0IssueRequired).toBe(true);
  const formatted = formatTier3Report(rep);
  expect(formatted).toContain("STATUS=FAIL");
  expect(formatted).toContain("P0_ISSUE_REQUIRED=true");
  expect(formatted).toContain("FAIL review-receipt (exit=1): mismatch");
  expect(formatted).toContain("FAIL hook-tests (exit=1)");
  expect(formatted).not.toContain("FAIL hook-tests (exit=1):");
  expect(() => assertTier3Passed(rep)).toThrow("STATUS=FAIL");
});

test("runTier3Readiness captures lazy diff collector errors", async () => {
  const okExec: GateExecutor = async () => ({ exitCode: 0, output: "" });
  const r1 = await runTier3Readiness({}, okExec, async () => {
    throw new Error("git diff failed");
  });
  expect(r1.passed).toBe(false);
  expect(r1.p0IssueRequired).toBe(true);
  expect(r1.steps[0]!.name).toBe("heavy-gate");
  expect(r1.steps[0]!.passed).toBe(true);
  expect(r1.steps[4]!.name).toBe("commit-diff");
  expect(r1.steps[4]!.output).toBe("git diff failed");
  const r2 = await runTier3Readiness({}, okExec, async () => { throw "str"; });
  expect(r2.steps[4]!.output).toBe("str");
});

async function runRealPlan(plan: GateCommandPlan) {
  try {
    const { stdout, stderr } = await execFileAsync(
      plan.args[0]!, plan.args.slice(1),
      { cwd: REPO_ROOT, env: { ...process.env, ...plan.env } },
    );
    return { exitCode: 0, output: `${stdout}\n${stderr}`.trim() };
  } catch (e: unknown) {
    const err = e as { code?: number; stdout?: string; stderr?: string };
    return {
      exitCode: typeof err.code === "number" ? err.code : 1,
      output: `${err.stdout ?? ""}\n${err.stderr ?? ""}`.trim(),
    };
  }
}

test("live repo hooks pass for HEAD and check ADR-0100 B4", async () => {
  const tmpBase = process.env["TMPDIR"] ?? "/srv/data/meanders/tmp";
  const dir = mkdtempSync(path.join(tmpBase, "b05-12-test-"));
  try {
    const miss = path.join(dir, "missing.json");
    const r0 = await runGatePlan(
      buildHeavyGatePlan("B0.5", false, miss), runRealPlan);
    expect(r0.passed).toBe(true);
    const rB4 = await runGatePlan(
      buildHeavyGatePlan("B4", false, miss), runRealPlan);
    expect(rB4.passed).toBe(false);
    const failFile = path.join(dir, "fail.json");
    writeFileSync(failFile, JSON.stringify({
      schema_version: 1, status: "FAIL", run_id: "h-1",
      updated_at: "2026-12-05T01:00:00Z", open_faults: 1,
      unreviewed_findings: 0, fault_ids: ["f-1"], owner_override: null,
    }));
    const rFail = await runGatePlan(
      buildHeavyGatePlan("B4", true, failFile), runRealPlan);
    expect(rFail.passed).toBe(false);
    const passFile = path.join(dir, "pass.json");
    writeFileSync(passFile, JSON.stringify({
      schema_version: 1, status: "PASS", run_id: "h-2",
      updated_at: "2026-12-05T02:00:00Z", open_faults: 0,
      unreviewed_findings: 0, fault_ids: [], owner_override: null,
    }));
    const rPass = await runGatePlan(
      buildHeavyGatePlan("B4", true, passFile), runRealPlan);
    expect(rPass.passed).toBe(true);
    const rC = await runGatePlan(
      buildReadinessCommitPlan("HEAD"), runRealPlan);
    expect(rC.passed).toBe(true);
    const rAll = await runGatePlan(buildReadinessAllPlan(), runRealPlan);
    expect(rAll.passed).toBe(true);
    const rR = await runGatePlan(buildReviewReceiptPlan("HEAD"), runRealPlan);
    expect(rR.passed).toBe(true);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}, 30000);
