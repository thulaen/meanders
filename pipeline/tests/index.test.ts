// Unit tests for Dagger SDK MeandersPipeline entrypoint (ADR-0033).
// REQ: REQ-15-041
// REQ: REQ-15-069
// REQ: REQ-15-110
// REQ: REQ-15-113
// REQ: REQ-15-114
// REQ: REQ-15-125
// REQ: REQ-15-120
// REQ: REQ-15-121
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
  mountedCaches: [] as Array<{
    path: string; key: string; owner?: string; sharing?: string }>,
  events: [] as string[], reportFiles: new Map<string, string | Error>(),
  addedFiles: [] as Array<{ path: string; permissions?: number }>,
  dirFileLookups: [] as string[], fromImage: "",
};
const fakeReportFile = (p: string) => ({
  async contents() {
    const v = state.reportFiles.get(p);
    if (v instanceof Error) throw v;
    if (v === undefined) throw "missing file";
    return v;
  },
});
const recCache = (
  p: string, cache: { key: string }, o?: { owner?: string; sharing?: string },
) => {
  state.mountedCaches.push(
    { path: p, key: cache.key, owner: o?.owner, sharing: o?.sharing });
  state.events.push(`cache:${p}`);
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
      state.copiedDirs.push({ path: p, owner: o?.owner });
      state.events.push(`dir:${p}`); return next();
    },
    withMountedCache(p: string, ca: { key: string },
      o?: { owner?: string; sharing?: string }) {
      recCache(p, ca, o); return next();
    },
    file: fakeReportFile,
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
  dag: {
    container: () => makeFakeContainer(),
    cacheVolume: (key: string) => ({ key }),
  },
  CacheSharingMode: { Locked: "LOCKED" },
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
  state.execs = []; state.mountedDirs = []; state.copiedDirs = [];
  state.mountedCaches = []; state.events = []; state.addedFiles = [];
  state.dirFileLookups = []; state.fromImage = "";
  state.nextResults.clear(); state.reportFiles.clear();
});

test("checkHeavyGate sets up grouped user and 0444 heavy file", async () => {
  const p = new MeandersPipeline();
  expect(await p.checkHeavyGate(fakeDir)).toBe("PASS heavy-gate (exit=0)");
  expect(state.addedFiles).toHaveLength(0);
  const setup = state.execs[0]!;
  expect(setup.args.slice(0, 3)).toEqual(["sh", "-eu", "-c"]);
  expect(setup.args[3]).toBe(
    "apt-get update -qq && apt-get install -y -qq --no-install-recommends" +
      " bash git jq gawk curl ca-certificates unzip procps" +
      " openssh-client socat" +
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
  expect(g0.env["PATH"]).toBe(
    "/srv/data/meanders/tools/node_modules/.bin:" +
      "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin");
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
  expect(state.execs[2]!.args).toEqual(["sh", "-eu", "-c", CORRETTO_CMD]);
  expect(state.execs[3]!.args).toEqual(["sh", "-eu", "-c", INFER_CMD]);
  expect(state.mountedCaches).toEqual([]);
  const htRun = state.execs.find((e) => e.args[1]?.includes("run-all.sh"))!;
  expect(htRun.env["PATH"]).toBe(INFER_PATH);
});

test("checkCommitDiff uses -m --first-parent and privacy secret", async () => {
  const p = new MeandersPipeline();
  const listArgs = [
    "git", "diff-tree", "--root", "-m", "--first-parent", "--no-commit-id",
    "--name-only", "-r", "--diff-filter=ACM", "-z", "HEAD"];
  const patchArgs = [
    "git", "diff-tree", "--root", "-m", "--first-parent",
    "-p", "-U0", "HEAD", "--", "docs/a.md"];
  state.nextResults.set(listArgs.join(" "),
    { code: 0, out: "docs/a.md\0", err: "" });
  state.nextResults.set("git show HEAD:docs/a.md",
    { code: 0, out: "Stryker was here\nclean\n", err: "" });
  state.nextResults.set(patchArgs.join(" "),
    { code: 0, out: "+clean\n", err: "" });
  expect(await p.checkCommitDiff(fakeDir)).toBe("PASS commit-diff (1 files)");
  expect(state.execs[1]!.args).toEqual(listArgs);
  expect(state.execs[2]!.args).toEqual(["git", "show", "HEAD:docs/a.md"]);
  expect(state.execs[3]!.args).toEqual(patchArgs);
  const bl = makeSecret("clean\n");
  await expect(p.checkCommitDiff(fakeDir, "HEAD", bl)).rejects
    .toThrow("FAIL commit-diff: privacy violation: docs/a.md");
  state.nextResults.set(listArgs.join(" "),
    { code: 0, out: "a.py\0b.py\0", err: "" });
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
  const ht = state.execs.find((e) => e.args[1]?.includes("run-all.sh"))!;
  expect(ht.env["PATH"]).toBe(INFER_PATH);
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

const ACMD_CMD = "git diff-tree --root -m --first-parent --no-commit-id " +
  "--name-only -r --diff-filter=ACMD -z HEAD";
const JACOCO_OK = "<report><counter type='LINE' missed='0' covered='5'/>" +
  "<counter type='BRANCH' missed='0' covered='2'/></report>";
const CORRETTO_CMD = "mkdir -p /srv/data/meanders/tools/corretto-25" +
  " /srv/data/meanders/cache/gradle /srv/data/meanders/tmp" +
  " && curl -fsSL --retry 3 --connect-timeout 15 --max-time 300" +
  " --proto '=https' --tlsv1.2 -o /srv/data/meanders/tmp/corretto25.tgz" +
  " https://corretto.aws/downloads/resources/25.0.5.1.2/" +
  "amazon-corretto-25.0.5.1.2-linux-x64.tar.gz" +
  " && printf '%s  %s\\n' 8d2be3f035dbdb7f7475e2f7009b7dc20683bfc351ad" +
  "41064218c8de596c9644 /srv/data/meanders/tmp/corretto25.tgz" +
  " | sha256sum -c - && tar -xzf /srv/data/meanders/tmp/corretto25.tgz" +
  " -C /srv/data/meanders/tools/corretto-25 --strip-components=1" +
  " && rm -f /srv/data/meanders/tmp/corretto25.tgz" +
  " && chmod -R a+rX /srv/data/meanders/tools/corretto-25" +
  " && chown -R meanders-ci /srv/data/meanders/cache/gradle";
const INFER_CMD = "apt-get update -qq && apt-get install -y -qq" +
  " --no-install-recommends libffi8 libzstd1 xz-utils debianutils" +
  " && rm -rf /var/lib/apt/lists/*" +
  " && mkdir -p /srv/data/meanders/tools/infer-1.3.0 /srv/data/meanders/tmp" +
  " && curl -fsSL --retry 3 --connect-timeout 15 --max-time 300" +
  " --proto '=https' --tlsv1.2 -o /srv/data/meanders/tmp/infer.tar.xz" +
  " https://github.com/facebook/infer/releases/download/v1.3.0/" +
  "infer-linux-x86_64-v1.3.0.tar.xz && printf '%s  %s\\n'" +
  " 02be62ba931cb43e2d42bbf7abf4bd9a410cf8464cce5453934e25c90a825850" +
  " /srv/data/meanders/tmp/infer.tar.xz | sha256sum -c -" +
  " && tar -xJf /srv/data/meanders/tmp/infer.tar.xz" +
  " -C /srv/data/meanders/tools/infer-1.3.0 --strip-components=1" +
  " && rm -f /srv/data/meanders/tmp/infer.tar.xz" +
  " && chmod -R a+rX /srv/data/meanders/tools/infer-1.3.0";
const INFER_PATH = "/srv/data/meanders/tools/infer-1.3.0/bin:" +
  "/srv/data/meanders/tools/corretto-25/bin:" +
  "/srv/data/meanders/tools/node_modules/.bin:" +
  "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin";
function seedJava(dir: string, file: string): void {
  state.nextResults.set(ACMD_CMD, { code: 0, out: `${file}\0`, err: "" });
  state.reportFiles.set(
    `${dir}/build/reports/jacoco/test/jacocoTestReport.xml`, JACOCO_OK);
  state.reportFiles.set(
    `${dir}/build/reports/pitest/mutations.xml`,
    "Generated 10 mutations Killed 10");
}
test("checkCoverage, checkMutation, tier3Quality run in writable ctr",
  async () => {
    const p = new MeandersPipeline();
    state.nextResults.set(ACMD_CMD, {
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
    expect(state.mountedCaches).toEqual([]);
    const hasArg = (s: string) =>
      state.execs.some((e) => e.args[3]?.includes(s));
    expect([hasArg("pnpm@10.34.9"), hasArg("corretto25"),
      hasArg("infer-1.3.0")]).toEqual([true, true, true]);
    expect(state.execs.some((e) => e.args.join(" ") ===
      "pnpm --dir pipeline install --frozen-lockfile")).toBe(true);
    const covRun = state.execs.find((e) => e.args[3] === "test")!;
    expect([covRun.env["MEANDERS_CI"], covRun.env["PNPM_STORE_DIR"],
      covRun.env["JAVA_HOME"], covRun.env["PATH"]]).toEqual([
      "1", "/srv/data/meanders/cache/pnpm/store",
      "/srv/data/meanders/tools/corretto-25", INFER_PATH]);
    expect(await p.checkMutation(fakeDir)).toBe(
      "PASS mutation (2 targets, min=90%)");
    const c = new MeandersPipeline("ci_runner");
    expect(await c.tier3Quality(fakeDir, "HEAD", 95, 1800)).toContain(
      "STATUS=PASS\nCOMMIT=HEAD\nSERVICE_USER=ci_runner\n");
    expect(state.execs.some((e) => e.args[1]?.includes("check-infer")))
      .toBe(false);
  });
test("quality gates reject invalid budget/minScore and missing reports",
  async () => {
    const p = new MeandersPipeline();
    state.nextResults.set(ACMD_CMD, {
      code: 0, out: "pipeline/src/mutation.ts\0", err: "" });
    await expect(p.checkCoverage(fakeDir, "HEAD", 0)).rejects.toThrow("budget");
    await expect(p.checkMutation(fakeDir, "HEAD", 80)).rejects.toThrow("min");
    await expect(p.tier3Quality(fakeDir, "HEAD", 80)).rejects.toThrow("min");
    state.reportFiles.set("pipeline/reports/mutation.json", new Error("no"));
    await expect(p.checkMutation(fakeDir)).rejects.toThrow("missing mutation");
    state.reportFiles.delete("pipeline/reports/coverage/coverage-summary.json");
    await expect(p.checkCoverage(fakeDir)).rejects.toThrow("missing coverage");
  });

test("Java backend targets install SHA-256 Corretto 25 and Infer",
  async () => {
    const p = new MeandersPipeline();
    seedJava("backend", "backend/src/main/java/org/meanders/A.java");
    expect(await p.tier3Quality(fakeDir)).toContain("PASS mut:java:backend");
    const jInst = state.execs.find((e) => e.args[3]?.includes("corretto25"))!;
    expect(jInst.args).toEqual(["sh", "-eu", "-c", CORRETTO_CMD]);
    const inf = state.execs.find((e) => e.args[3]?.includes("infer-1.3.0"))!;
    expect(inf.args).toEqual(["sh", "-eu", "-c", INFER_CMD]);
    expect(state.events).toEqual([
      "cache:/srv/data/meanders/cache/gradle", "dir:/workspace"]);
  });

test("Java targets gate RacerD pass/fail and mount locked Gradle cache",
  async () => {
    const p = new MeandersPipeline();
    seedJava("backend/aegis",
      "backend/aegis/src/main/java/org/meanders/aegis/A.java");
    await p.tier3Quality(fakeDir);
    const infRun = state.execs.find(
      (e) => e.args[1] === "tools/hooks/check-infer-racerd.sh")!;
    expect([infRun.args, infRun.env["MEANDERS_CI"]]).toEqual([
      ["bash", "tools/hooks/check-infer-racerd.sh", "--all"], "1"]);
    expect(state.mountedCaches).toEqual([{
      path: "/srv/data/meanders/cache/gradle",
      key: "meanders-gradle-meanders-ci", owner: "meanders-ci",
      sharing: "LOCKED" }]);
    const gRun = state.execs.find((e) => e.args[0] === "./gradlew")!;
    expect([gRun.env["JAVA_HOME"], gRun.env["GRADLE_USER_HOME"],
      gRun.env["GRADLE_OPTS"]]).toEqual([
      "/srv/data/meanders/tools/corretto-25",
      "/srv/data/meanders/cache/gradle",
      "-Djava.io.tmpdir=/run/meanders/tmp -Dorg.gradle.daemon=false"]);
    expect(gRun.env["PATH"]).toBe(INFER_PATH);
    state.execs = [];
    state.nextResults.set("bash tools/hooks/check-infer-racerd.sh --all", {
      code: 1, out: "", err: "racerd race" });
    await expect(p.tier3Quality(fakeDir)).rejects.toThrow(
      "FAIL infer-racerd (exit=1): racerd race");
    expect(state.execs.some((e) => e.args[0] === "./gradlew")).toBe(false);
  });
