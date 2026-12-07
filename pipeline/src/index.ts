// Dagger TypeScript SDK entrypoint for Tier 3 CI quality gates (ADR-0033).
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

import {
  dag, CacheSharingMode, Container, Directory, File, ReturnType, Secret,
  object, func,
} from "@dagger.io/dagger";
import {
  CI_DEFAULTS, assertTier3Passed, buildHeavyGatePlan, buildHookTestsPlan,
  buildInferPlan, buildReadinessAllPlan, buildReadinessCommitPlan,
  buildReviewReceiptPlan, evaluateCommitDiff, extractAddedLines,
  parsePrivacyBlocklist, runGatePlan, runTier3Readiness, validateBuildStage,
  validateCommitSha, validateServiceIdentity, type CommitDiffFile,
  type GateCommandPlan, type StepExecution,
} from "./readiness.js";
import {
  DEFAULT_MUTATION_MIN_SCORE, TIER3_BUDGET_SECONDS, classifyChangedModules,
  runMutationSuite, type QualityExecution,
} from "./mutation.js";
import {
  assertQualityPassed, assertSuitePassed, runCoverageSuite, runTier3Quality,
} from "./coverage.js";

const DEF_USER = CI_DEFAULTS.serviceUser;

function withTier1Tools(
  ctr: Container, source: Directory, home: string, user: string,
  writable: boolean,
): Container {
  const inst = "/run/meanders/setup-tier1-tools.sh";
  const tRoot = "/srv/data/meanders/tools";
  const pkgs = writable ? "lefthook@2.2.4 pnpm@10.34.9" : "lefthook@2.2.4";
  const cacheFix = writable
    ? [`mkdir -p /srv/data/meanders/cache/pnpm/store && ` +
      `chown -R ${user} /srv/data/meanders/cache`] : [];
  const tCmd = [
    `mkdir -p ${tRoot}/node-24 /srv/data/meanders/cache`,
    `mkdir -p /srv/data/meanders/tmp && ln -sfn /usr/local/bin ` +
      `${tRoot}/node-24/bin`,
    `MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC=${home}/.bashrc bash ${inst}`,
    `npm_config_cache=/srv/data/meanders/cache/npm npm --prefix ${tRoot} ` +
      `install --no-save --no-audit --no-fund ${pkgs}`,
    `chmod -R a+rX ${tRoot}`, ...cacheFix,
  ].join(" && ");
  return ctr.withFile(inst, source.file("tools/host/setup-tier1-tools.sh"))
    .withExec(["sh", "-eu", "-c", tCmd]);
}
function withCorretto25(
  ctr: Container, user: string, withCache: boolean,
): Container {
  const { javaHome: jh, gradleCache: gc, correttoUrl: url,
    correttoSha256: sha, tmpDir: tmp } = CI_DEFAULTS;
  const tgz = "/srv/data/meanders/tmp/corretto25.tgz";
  const cmd = [
    `mkdir -p ${jh} ${gc} /srv/data/meanders/tmp`,
    `curl -fsSL --retry 3 --connect-timeout 15 --max-time 300 ` +
      `--proto '=https' --tlsv1.2 -o ${tgz} ${url}`,
    `printf '%s  %s\\n' ${sha} ${tgz} | sha256sum -c -`,
    `tar -xzf ${tgz} -C ${jh} --strip-components=1`,
    `rm -f ${tgz} && chmod -R a+rX ${jh} && chown -R ${user} ${gc}`,
  ].join(" && ");
  let out = ctr.withExec(["sh", "-eu", "-c", cmd]);
  if (withCache) out = out.withMountedCache(
    gc, dag.cacheVolume(`meanders-gradle-${user}`),
    { owner: user, sharing: CacheSharingMode.Locked });
  return out.withEnvVariable("JAVA_HOME", jh)
    .withEnvVariable("GRADLE_USER_HOME", gc)
    .withEnvVariable("GRADLE_OPTS",
      `-Djava.io.tmpdir=${tmp} -Dorg.gradle.daemon=false`);
}
function withInfer(ctr: Container): Container {
  const { inferHome: ih, inferUrl: url, inferSha256: sha } = CI_DEFAULTS;
  const txz = "/srv/data/meanders/tmp/infer.tar.xz";
  const cmd = [
    "apt-get update -qq && apt-get install -y -qq --no-install-recommends " +
      "libffi8 libzstd1 xz-utils debianutils && rm -rf /var/lib/apt/lists/*",
    `mkdir -p ${ih} /srv/data/meanders/tmp`,
    `curl -fsSL --retry 3 --connect-timeout 15 --max-time 300 ` +
      `--proto '=https' --tlsv1.2 -o ${txz} ${url}`,
    `printf '%s  %s\\n' ${sha} ${txz} | sha256sum -c -`,
    `tar -xJf ${txz} -C ${ih} --strip-components=1`,
    `rm -f ${txz} && chmod -R a+rX ${ih}`,
  ].join(" && ");
  return ctr.withExec(["sh", "-eu", "-c", cmd]);
}
function baseContainer(
  source: Directory, user: string, withTier1 = false, writable = false,
  withJava = false,
): Container {
  const {
    homeDir: home, tmpDir: tmp, repoDir, image, javaHome, inferHome,
  } = CI_DEFAULTS;
  const apt = "apt-get update -qq && apt-get install -y -qq " +
    "--no-install-recommends bash git jq gawk curl ca-certificates unzip " +
    "procps openssh-client socat";
  const mkUser = `{ id -u ${user} >/dev/null 2>&1 || ` +
    `useradd -m -u 1001 -d ${home} ${user}; }`;
  const setup = [
    apt, `mkdir -p ${home} ${tmp}`,
    `printf '[safe]\\n\\tdirectory = *\\n' > ${home}/.gitconfig`,
    mkUser, `chown -R ${user} ${home} ${tmp}`,
  ].join(" && ");
  let ctr = dag.container().from(image).withExec(["sh", "-eu", "-c", setup]);
  const needInfer = withJava || withTier1;
  if (withTier1) ctr = withTier1Tools(ctr, source, home, user, writable);
  if (needInfer) ctr = withInfer(withCorretto25(ctr, user, withJava));
  const path = (needInfer ? `${inferHome}/bin:${javaHome}/bin:` : "") +
    "/srv/data/meanders/tools/node_modules/.bin:" +
    "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin";
  const withSrc = writable
    ? ctr.withDirectory(repoDir, source, { owner: user })
      .withEnvVariable("PNPM_STORE_DIR", "/srv/data/meanders/cache/pnpm/store")
      .withEnvVariable("npm_config_cache", "/srv/data/meanders/cache/npm")
    : ctr.withMountedDirectory(repoDir, source, { readOnly: true });
  return withSrc.withWorkdir(repoDir).withEnvVariable("PATH", path)
    .withEnvVariable("HOME", home).withEnvVariable("TMPDIR", tmp)
    .withUser(user);
}
async function execQuality(
  base: Container, plan: GateCommandPlan, reportPath?: string,
): Promise<QualityExecution> {
  let ctr = base;
  for (const [k, v] of Object.entries(plan.env))
    ctr = ctr.withEnvVariable(k, v);
  const ex = ctr.withExec([...plan.args], { expect: ReturnType.Any });
  const [exitCode, o, e] = await Promise.all([
    ex.exitCode(), ex.stdout(), ex.stderr()]);
  let reportContent: string | undefined;
  let reportErr = "";
  if (reportPath !== undefined) {
    try { reportContent = await ex.file(reportPath).contents(); }
    catch (err: unknown) {
      reportErr = err instanceof Error ? err.message : String(err);
    }
  }
  const output = [o.trim(), e.trim(), reportErr].filter(Boolean).join("\n");
  return { exitCode, output, reportContent };
}
async function execPlan(
  base: Container, plan: GateCommandPlan, heavyState?: File,
): Promise<StepExecution> {
  let ctr = base;
  for (const [k, v] of Object.entries(plan.env))
    ctr = ctr.withEnvVariable(k, v);
  if (plan.mountHeavyState && heavyState !== undefined)
    ctr = ctr.withFile(
      CI_DEFAULTS.heavyStateContainer, heavyState, { permissions: 0o444 });
  const ex = ctr.withExec([...plan.args], { expect: ReturnType.Any });
  const [exitCode, o, e] = await Promise.all([
    ex.exitCode(), ex.stdout(), ex.stderr()]);
  return { exitCode, output: [o.trim(), e.trim()].filter(Boolean).join("\n") };
}
async function listChangedPaths(
  base: Container, sha: string, filter = "ACM",
): Promise<string[]> {
  const list = await base.withExec([
    "git", "diff-tree", "--root", "-m", "--first-parent", "--no-commit-id",
    "--name-only", "-r", `--diff-filter=${filter}`, "-z", sha]).stdout();
  return list.split("\0").filter((x) => x.length > 0);
}
async function collectDiff(
  base: Container, sha: string,
): Promise<CommitDiffFile[]> {
  const files: CommitDiffFile[] = [];
  for (const p of await listChangedPaths(base, sha)) {
    const cmd = [
      "git", "diff-tree", "--root", "-m", "--first-parent",
      "-p", "-U0", sha, "--", p];
    const [content, patch] = await Promise.all([
      base.withExec(["git", "show", `${sha}:${p}`]).stdout(),
      base.withExec(cmd).stdout()]);
    files.push({ path: p, content, addedLines: extractAddedLines(patch) });
  }
  return files;
}
async function loadPrivacyTerms(secret?: Secret): Promise<string[]> {
  if (secret === undefined) return [];
  return parsePrivacyBlocklist(await secret.plaintext());
}
async function runSingle(
  src: Directory, plan: GateCommandPlan, userRaw: string,
  heavyState?: File, withTier1 = false,
): Promise<string> {
  const user = validateServiceIdentity(userRaw);
  const base = baseContainer(src, user, withTier1);
  const s = await runGatePlan(plan, (p) => execPlan(base, p, heavyState));
  if (!s.passed)
    throw new Error(`FAIL ${s.name} (exit=${s.exitCode}): ${s.output}`);
  return `PASS ${s.name} (exit=0)`;
}

async function qualityCtx(
  source: Directory, user: string, commitSha: string,
) {
  const sha = validateCommitSha(commitSha);
  const paths = await listChangedPaths(baseContainer(source, user),
    sha, "ACMD");
  const mods = classifyChangedModules(paths);
  const hasJava = mods.javaMain.length > 0 || mods.javaAegis.length > 0;
  let base = baseContainer(source, user, true, true, hasJava);
  for (const [on, d] of [[mods.hasPipe, "pipeline"],
    [mods.hasFront, "frontend"]] as const) {
    if (on) base = base.withExec(
      ["pnpm", "--dir", d, "install", "--frozen-lockfile"]);
  }
  return { sha, base, paths, hasJava };
}

@object()
export class MeandersPipeline {
  @func() readonly user: string;
  constructor(user: string = DEF_USER) {
    this.user = validateServiceIdentity(user);
  }
  @func() async checkHeavyGate(
    source: Directory, stage: string = "B0.5", heavyState?: File,
  ): Promise<string> {
    return runSingle(source, buildHeavyGatePlan(
      validateBuildStage(stage), heavyState !== undefined),
      this.user, heavyState);
  }
  @func() async checkReadinessCommit(
    source: Directory, commitSha: string = "HEAD",
  ): Promise<string> {
    return runSingle(source, buildReadinessCommitPlan(commitSha), this.user);
  }
  @func() async checkReadinessAll(source: Directory): Promise<string> {
    return runSingle(source, buildReadinessAllPlan(), this.user);
  }
  @func() async verifyReviewReceipt(
    source: Directory, commitSha: string = "HEAD",
  ): Promise<string> {
    return runSingle(source, buildReviewReceiptPlan(commitSha), this.user);
  }
  @func() async checkCommitDiff(
    source: Directory, commitSha: string = "HEAD", privacyBlocklist?: Secret,
  ): Promise<string> {
    const sha = validateCommitSha(commitSha);
    const terms = await loadPrivacyTerms(privacyBlocklist);
    const files = await collectDiff(baseContainer(source, this.user), sha);
    const errs = evaluateCommitDiff(files, terms);
    if (errs.length > 0)
      throw new Error(`FAIL commit-diff: ${errs.join("\n")}`);
    return `PASS commit-diff (${files.length} files)`;
  }
  @func() async runHookTests(source: Directory): Promise<string> {
    return runSingle(source, buildHookTestsPlan(), this.user, undefined, true);
  }
  @func() async tier3Readiness(
    source: Directory, commitSha: string = "HEAD", stage: string = "B0.5",
    heavyState?: File, privacyBlocklist?: Secret,
  ): Promise<string> {
    const sha = validateCommitSha(commitSha);
    const terms = await loadPrivacyTerms(privacyBlocklist);
    const base = baseContainer(source, this.user, true);
    const report = await runTier3Readiness(
      { commitSha: sha, stage, hasHeavyState: heavyState !== undefined,
        serviceUser: this.user, privacyTerms: terms },
      (p) => execPlan(base, p, heavyState), () => collectDiff(base, sha));
    return assertTier3Passed(report);
  }
  @func() async checkCoverage(
    source: Directory, commitSha: string = "HEAD",
    budgetSeconds: number = TIER3_BUDGET_SECONDS,
  ): Promise<string> {
    const { base, paths } = await qualityCtx(source, this.user, commitSha);
    const r = await runCoverageSuite(
      paths, (p, rp) => execQuality(base, p, rp), { budgetSeconds });
    return assertSuitePassed("coverage", r.passed, r.budgetExceeded, r.steps);
  }
  @func() async checkMutation(
    source: Directory, commitSha: string = "HEAD",
    minScore: number = DEFAULT_MUTATION_MIN_SCORE,
    budgetSeconds: number = TIER3_BUDGET_SECONDS,
  ): Promise<string> {
    const { base, paths } = await qualityCtx(source, this.user, commitSha);
    const r = await runMutationSuite(
      paths, (p, rp) => execQuality(base, p, rp), { minScore, budgetSeconds });
    return assertSuitePassed(
      "mutation", r.passed, r.budgetExceeded, r.steps, `, min=${r.minScore}%`);
  }
  @func() async tier3Quality(
    source: Directory, commitSha: string = "HEAD",
    minScore: number = DEFAULT_MUTATION_MIN_SCORE,
    budgetSeconds: number = TIER3_BUDGET_SECONDS,
  ): Promise<string> {
    const { sha, base, paths, hasJava } = await qualityCtx(
      source, this.user, commitSha);
    if (hasJava) {
      const inf = await runGatePlan(
        buildInferPlan(), (p) => execPlan(base, p));
      if (!inf.passed) throw new Error(
        `FAIL ${inf.name} (exit=${inf.exitCode}): ${inf.output}`);
    }
    const report = await runTier3Quality(
      paths, { commitSha: sha, serviceUser: this.user, minScore,
        budgetSeconds }, (p, rp) => execQuality(base, p, rp));
    return assertQualityPassed(report);
  }
}
