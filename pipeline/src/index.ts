// Dagger TypeScript SDK entrypoint for Tier 3 CI quality gates (ADR-0033).
// REQ: REQ-15-069
// REQ: REQ-15-110
// REQ: REQ-23-088
// REQ: REQ-23-089
// REQ: REQ-23-090
// REQ: REQ-23-094
// REQ: REQ-33-001

import {
  dag, Container, Directory, File, ReturnType, Secret, object, func,
} from "@dagger.io/dagger";
import {
  CI_DEFAULTS, assertTier3Passed, buildHeavyGatePlan, buildHookTestsPlan,
  buildReadinessAllPlan, buildReadinessCommitPlan, buildReviewReceiptPlan,
  evaluateCommitDiff, extractAddedLines, parsePrivacyBlocklist, runGatePlan,
  runTier3Readiness, validateBuildStage, validateCommitSha,
  validateServiceIdentity, type CommitDiffFile, type GateCommandPlan,
  type StepExecution,
} from "./readiness.js";

const DEF_USER = CI_DEFAULTS.serviceUser;

function baseContainer(
  source: Directory, user: string, withTier1 = false,
): Container {
  const { homeDir: home, tmpDir: tmp, repoDir, image } = CI_DEFAULTS;
  const apt = "apt-get update -qq && apt-get install -y -qq " +
    "--no-install-recommends bash git jq gawk curl ca-certificates unzip";
  const mkUser = `{ id -u ${user} >/dev/null 2>&1 || ` +
    `useradd -m -u 1001 -d ${home} ${user}; }`;
  const setup = [
    apt, `mkdir -p ${home} ${tmp}`,
    `printf '[safe]\\n\\tdirectory = *\\n' > ${home}/.gitconfig`,
    mkUser, `chown -R ${user} ${home} ${tmp}`,
  ].join(" && ");
  let ctr = dag.container().from(image).withExec(["sh", "-eu", "-c", setup]);
  if (withTier1) {
    const inst = "/run/meanders/setup-tier1-tools.sh";
    const tRoot = "/srv/data/meanders/tools";
    const tCmd = [
      `mkdir -p ${tRoot}/node-24 /srv/data/meanders/cache`,
      `mkdir -p /srv/data/meanders/tmp && ln -sfn /usr/local/bin ` +
        `${tRoot}/node-24/bin`,
      `MEANDERS_SKIP_PROFILE_D=1 MEANDERS_BASHRC=${home}/.bashrc bash ${inst}`,
      `npm_config_cache=/srv/data/meanders/cache/npm npm --prefix ${tRoot} ` +
        "install --no-save --no-audit --no-fund lefthook@2.2.4",
      `chmod -R a+rX ${tRoot}`,
    ].join(" && ");
    ctr = ctr.withFile(inst, source.file("tools/host/setup-tier1-tools.sh"))
      .withExec(["sh", "-eu", "-c", tCmd]);
  }
  return ctr.withMountedDirectory(repoDir, source, { readOnly: true })
    .withWorkdir(repoDir).withEnvVariable("HOME", home)
    .withEnvVariable("TMPDIR", tmp).withUser(user);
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
async function collectDiff(
  base: Container, sha: string,
): Promise<CommitDiffFile[]> {
  const list = await base.withExec([
    "git", "diff-tree", "--root", "-m", "--first-parent", "--no-commit-id",
    "--name-only", "-r", "--diff-filter=ACM", "-z", sha]).stdout();
  const files: CommitDiffFile[] = [];
  for (const p of list.split("\0").filter((x) => x.length > 0)) {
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
}
