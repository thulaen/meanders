// Unit tests for Dagger SDK MeandersPipeline entrypoint (ADR-0033).
// REQ: REQ-15-041
// REQ: REQ-15-069
// REQ: REQ-15-110
// REQ: REQ-15-113
// REQ: REQ-15-114
// REQ: REQ-15-120
// REQ: REQ-23-088
// REQ: REQ-23-089
// REQ: REQ-23-090
// REQ: REQ-23-094
// REQ: REQ-29-004
// REQ: REQ-33-001

import { beforeEach, expect, test, vi } from "vitest";
import type { Directory, File, Secret } from "@dagger.io/dagger";
import { CI_DEFAULTS } from "../src/readiness.js";

interface RecordedExec {
  readonly args: readonly string[];
  readonly opts?: { expect?: string };
  readonly env: Record<string, string>;
  readonly user: string;
  readonly workdir: string;
}

const state = {
  execs: [] as RecordedExec[],
  nextResults: new Map<string, { code: number; out: string; err: string }>(),
  mountedDirs: [] as Array<{ path: string; readOnly?: boolean }>,
  copiedDirs: [] as Array<{ path: string; owner?: string }>,
  reportFiles: new Map<string, string | Error>(),
  addedFiles: [] as Array<{ path: string; permissions?: number }>,
  dirFileLookups: [] as string[],
  fromImage: "",
};

function makeFakeContainer(
  env: Record<string, string> = {}, user = "", workdir = "",
  lastArgs: readonly string[] = [],
) {
  const next = (e = { ...env }, u = user, w = workdir, a = lastArgs) =>
    makeFakeContainer(e, u, w, a);
  const res = () => state.nextResults.get(lastArgs.join(" "));
  const c = {
    from(img: string) { state.fromImage = img; return c; },
    withFile(p: string, _f: File, o?: { permissions?: number }) {
      state.addedFiles.push({ path: p, permissions: o?.permissions });
      return next();
    },
    withMountedDirectory(p: string, _d: Directory, o?: { readOnly?: boolean }) {
      state.mountedDirs.push({ path: p, readOnly: o?.readOnly }); return next();
    },
    withDirectory(p: string, _d: Directory, o?: { owner?: string }) {
      state.copiedDirs.push({ path: p, owner: o?.owner }); return next();
    },
    file(p: string) {
      return { async contents() {
        const v = state.reportFiles.get(p);
        if (v instanceof Error) throw v;
        if (v === undefined) throw "missing file";
        return v;
      } };
    },
    withWorkdir(w: string) { return next({ ...env }, user, w); },
    withEnvVariable(k: string, v: string) { return next({ ...env, [k]: v }); },
    withUser(u: string) { return next({ ...env }, u); },
    withExec(args: string[], opts?: { expect?: string }) {
      state.execs.push({ args, opts, env: { ...env }, user, workdir });
      return next({ ...env }, user, workdir, args);
    },
    async exitCode() { return res()?.code ?? 0; },
    async stdout() { return res()?.out ?? ""; },
    async stderr() { return res()?.err ?? ""; },
  };
  return c;
}

vi.mock("@dagger.io/dagger", () => ({
  dag: { container: () => makeFakeContainer() },
  ReturnType: { Any: "ANY" },
  object: () => (t: unknown) => t,
  func: () => () => undefined,
}));

const { MeandersPipeline } = await import("../src/index.js");
const fakeFile = {} as File;
const fakeDir = {
  file(p: string) { state.dirFileLookups.push(p); return fakeFile; },
} as unknown as Directory;
const makeSecret = (txt: string): Secret =>
  ({ plaintext: async () => txt }) as unknown as Secret;

beforeEach(() => {
  state.execs = [];
  state.nextResults.clear();
  state.mountedDirs = [];
  state.copiedDirs = [];
  state.reportFiles.clear();
  state.addedFiles = [];
  state.dirFileLookups = [];
  state.fromImage = "";
});

test("checkHeavyGate sets up grouped user and 0444 heavy file", async () => {
  const p = new MeandersPipeline();
  expect(await p.checkHeavyGate(fakeDir)).toBe("PASS heavy-gate (exit=0)");
  expect(state.addedFiles).toHaveLength(0);
  const setup = state.execs[0]!;
  expect(setup.args.slice(0, 3)).toEqual(["sh", "-eu", "-c"]);
  expect(setup.args[3]).toBe(
    "apt-get update -qq && apt-get install -y -qq --no-install-recommends" +
      " bash git jq gawk curl ca-certificates unzip procps openssh-client" +
      " && mkdir -p /run/meanders/home /run/meanders/tmp" +
      " && printf '[safe]\\n\\tdirectory = *\\n' > " +
      "/run/meanders/home/.gitconfig" +
      " && { id -u meanders-ci >/dev/null 2>&1 || useradd -m -u 1001" +
      " -d /run/meanders/home meanders-ci; }" +
      " && chown -R meanders-ci /run/meanders/home /run/meanders/tmp");
  const g0 = state.execs[1]!;
  expect(g0.workdir).toBe("/workspace");
  expect(g0.opts).toEqual({ expect: "ANY" });
  expect(g0.env["HOME"]).toBe("/run/meanders/home");
  expect(g0.env["TMPDIR"]).toBe("/run/meanders/tmp");
  expect(g0.env["MEANDERS_HEAVY_REQUIRE_STATE"]).toBe("0");
  expect(await p.checkHeavyGate(fakeDir, "B4", fakeFile)).toBe(
    "PASS heavy-gate (exit=0)");
  expect(state.fromImage).toBe(CI_DEFAULTS.image);
  expect(state.mountedDirs[0]).toEqual({ path: "/workspace", readOnly: true });
  expect(state.addedFiles[0]).toEqual({
    path: "/run/meanders/heavy-status.json", permissions: 0o444,
  });
  expect(state.execs[3]!.user).toBe("meanders-ci");
  expect(state.execs[3]!.env["MEANDERS_HEAVY_REQUIRE_STATE"]).toBe("1");
});

test("single-gate @func methods delegate and trim stderr/stdout", async () => {
  const p = new MeandersPipeline();
  expect(await p.checkReadinessCommit(fakeDir)).toBe(
    "PASS readiness-commit (exit=0)");
  expect(state.execs[1]!.args).toEqual([
    "bash", "tools/hooks/check-readiness.sh", "--ci", "--commit", "HEAD"]);
  expect(await p.checkReadinessAll(fakeDir)).toBe(
    "PASS readiness-all (exit=0)");
  expect(await p.verifyReviewReceipt(fakeDir)).toBe(
    "PASS review-receipt (exit=0)");
  expect(state.execs[5]!.args).toEqual([
    "bash", "tools/hooks/review-receipt.sh", "verify-commit", "HEAD"]);
  state.nextResults.set("bash tools/hooks/check-readiness.sh --all", {
    code: 1, out: "  out-only  \n", err: "   ",
  });
  await expect(p.checkReadinessAll(fakeDir)).rejects.toThrow(
    /^FAIL readiness-all \(exit=1\): out-only$/);
  state.nextResults.set("bash tools/hooks/check-readiness.sh --all", {
    code: 2, out: "", err: "  err-only  ",
  });
  await expect(p.checkReadinessAll(fakeDir)).rejects.toThrow(
    /^FAIL readiness-all \(exit=2\): err-only$/);
  state.nextResults.set("bash tools/hooks/check-readiness.sh --all", {
    code: 2, out: " a ", err: " b ",
  });
  await expect(p.checkReadinessAll(fakeDir)).rejects.toThrow(
    /^FAIL readiness-all \(exit=2\): a\nb$/);
});

test("runHookTests installs Tier 1 tools without audit/fund", async () => {
  const p = new MeandersPipeline();
  expect(await p.runHookTests(fakeDir)).toBe("PASS hook-tests (exit=0)");
  expect(state.dirFileLookups).toEqual(["tools/host/setup-tier1-tools.sh"]);
  expect(state.addedFiles).toEqual([
    { path: "/run/meanders/setup-tier1-tools.sh", permissions: undefined }]);
  const t1 = state.execs[1]!;
  expect(t1.args.slice(0, 3)).toEqual(["sh", "-eu", "-c"]);
  expect(t1.args[3]).toBe(
    "mkdir -p /srv/data/meanders/tools/node-24 /srv/data/meanders/cache" +
      " && mkdir -p /srv/data/meanders/tmp && ln -sfn /usr/local/bin" +
      " /srv/data/meanders/tools/node-24/bin" +
      " && MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC=" +
      "/run/meanders/home/.bashrc" +
      " bash /run/meanders/setup-tier1-tools.sh" +
      " && npm_config_cache=/srv/data/meanders/cache/npm" +
      " npm --prefix /srv/data/meanders/tools install --no-save" +
      " --no-audit --no-fund lefthook@2.2.4" +
      " && chmod -R a+rX /srv/data/meanders/tools");
});

test("checkCommitDiff uses -m --first-parent and privacy secret", async () => {
  const p = new MeandersPipeline();
  const listArgs = [
    "git", "diff-tree", "--root", "-m", "--first-parent", "--no-commit-id",
    "--name-only", "-r", "--diff-filter=ACM", "-z", "HEAD",
  ];
  const patchArgs = [
    "git", "diff-tree", "--root", "-m", "--first-parent",
    "-p", "-U0", "HEAD", "--", "docs/a.md",
  ];
  state.nextResults.set(listArgs.join(" "), {
    code: 0, out: "docs/a.md\0", err: "",
  });
  state.nextResults.set("git show HEAD:docs/a.md", {
    code: 0, out: "Stryker was here\nclean\n", err: "",
  });
  state.nextResults.set(patchArgs.join(" "), {
    code: 0, out: "+clean\n", err: "",
  });
  expect(await p.checkCommitDiff(fakeDir)).toBe("PASS commit-diff (1 files)");
  expect(state.execs[1]!.args).toEqual(listArgs);
  expect(state.execs[2]!.args).toEqual(["git", "show", "HEAD:docs/a.md"]);
  expect(state.execs[3]!.args).toEqual(patchArgs);
  const bl = makeSecret("clean\n");
  await expect(p.checkCommitDiff(fakeDir, "HEAD", bl)).rejects
    .toThrow("FAIL commit-diff: privacy violation: docs/a.md");
  state.nextResults.set(listArgs.join(" "), {
    code: 0, out: "a.py\0b.py\0", err: "",
  });
  await expect(p.checkCommitDiff(fakeDir)).rejects.toThrow(
    "FAIL commit-diff: python forbidden: a.py\npython forbidden: b.py");
  await expect(p.checkCommitDiff(
    fakeDir, "HEAD", makeSecret("# empty\n"),
  )).rejects.toThrow("empty privacy blocklist");
});

test("tier3Readiness runs full suite with B4 and blocklist", async () => {
  expect(() => new MeandersPipeline("root")).toThrow("invalid service user");
  const p = new MeandersPipeline();
  const passDefault = await p.tier3Readiness(fakeDir);
  expect(passDefault).toContain("STATUS=PASS\nCOMMIT=HEAD\nSTAGE=B0.5\n");
  expect(state.addedFiles).toHaveLength(1);
  const custom = new MeandersPipeline("ci_runner");
  const passB4 = await custom.tier3Readiness(
    fakeDir, "3b44759", "B4", fakeFile, makeSecret("secret\n"),
  );
  expect(passB4).toContain("SERVICE_USER=ci_runner\n");
  expect(passB4).toContain("STATUS=PASS\nCOMMIT=3b44759\nSTAGE=B4\n");
  expect(state.addedFiles.some((f) => f.permissions === 0o444)).toBe(true);
  const rrCmd = "bash tools/hooks/review-receipt.sh verify-commit HEAD";
  state.nextResults.set(rrCmd, { code: 1, out: "", err: "bad receipt" });
  await expect(p.tier3Readiness(fakeDir, "HEAD", "B0.5")).rejects.toThrow(
    "FAIL review-receipt (exit=1): bad receipt");
});

test("checkCoverage, checkMutation, tier3Quality run in writable ctr",
  async () => {
    const p = new MeandersPipeline();
    const listCmd = "git diff-tree --root -m --first-parent --no-commit-id " +
      "--name-only -r --diff-filter=ACMD -z HEAD";
    state.nextResults.set(listCmd, {
      code: 0, out: "pipeline/src/mutation.ts\0tools/hooks/check-staged.sh\0",
      err: "" });
    state.nextResults.set("bash tools/hooks/tests/mutate-hooks.sh --target " +
      "tools/hooks/check-staged.sh", { code: 0,
      out: "mutate-hooks: 10/10 killed (100%), 0 survived\n", err: "" });
    state.reportFiles.set("pipeline/reports/coverage/coverage-summary.json",
      JSON.stringify({ total: { lines: { pct: 100 }, branches: { pct: 100 },
        statements: { pct: 100 }, functions: { pct: 100 } } }));
    state.reportFiles.set("pipeline/reports/mutation.json",
      JSON.stringify({ files: { a: { mutants: [{ status: "Killed" }] } } }));
    expect(await p.checkCoverage(fakeDir)).toBe("PASS coverage (2 targets)");
    expect(state.copiedDirs[0]).toEqual(
      { path: "/workspace", owner: "meanders-ci" });
    expect(state.execs[1]!.args[3]).toContain("pnpm@10.34.9");
    expect(state.execs.some((e) => e.args.join(" ") ===
      "pnpm --dir pipeline install --frozen-lockfile")).toBe(true);
    const covRun = state.execs.find((e) => e.args[3] === "test")!;
    expect([covRun.env["MEANDERS_CI"], covRun.env["PNPM_STORE_DIR"]]).toEqual(
      ["1", "/srv/data/meanders/cache/pnpm/store"]);
    expect(await p.checkMutation(fakeDir)).toBe(
      "PASS mutation (2 targets, min=90%)");
    const c = new MeandersPipeline("ci_runner");
    expect(await c.tier3Quality(fakeDir, "HEAD", 95, 1800)).toContain(
      "STATUS=PASS\nCOMMIT=HEAD\nSERVICE_USER=ci_runner\n");
    await expect(p.checkCoverage(fakeDir, "HEAD", 0)).rejects.toThrow("budget");
    await expect(p.checkMutation(fakeDir, "HEAD", 80)).rejects.toThrow("min");
    await expect(p.tier3Quality(fakeDir, "HEAD", 80)).rejects.toThrow("min");
    state.reportFiles.set("pipeline/reports/mutation.json", new Error("no"));
    await expect(p.checkMutation(fakeDir)).rejects.toThrow("missing mutation");
    state.reportFiles.delete("pipeline/reports/coverage/coverage-summary.json");
    await expect(p.checkCoverage(fakeDir)).rejects.toThrow("missing coverage");
  });
