# Agent rules for Meanders

These rules apply to every agent that works in this repository (Claude Code,
Antigravity and others). The source of truth is `docs/handoff-brief.md`.

## Rules

1. Specification first, with no exceptions (ADR-0031). Write or edit no code, hook
   or skill unless what it implements has a specification section, documentation,
   listed test cases and listed edge cases, and its specification has zero open
   questions, conflicts, duplications and overlaps. No specs, docs, test cases or
   edge cases means no code. Hook files and skills are included, and still need
   the owner's approval.
2. Work directly on `main`. No branches and no pull requests. Run
   `git pull --rebase` before starting and before every push.
3. Never force-push. Never use `--no-verify`, `--force`, `-f` on push, or any
   history rewrite of pushed commits. Hooks block these commands.
4. No Python, anywhere. WSL is allowed only as the backend of Docker Desktop
   on a Windows host that the owner sets up (ADR-0023). Agents never invoke
   `wsl` directly.
5. Keep every cache, temp file and package store on `/srv/data`. Run
   `source ~/.bashrc` if the cache variables are missing.
6. Never run the SEO autopilot, connect SEO connectors or edit the live
   ledger.
7. Code files have at most 300 lines per class (400 lines for non-class scripts,
   80 characters per line, cyclomatic complexity <= 10, <= 5 method params;
   ADR-0069). Documentation has no limit. Agent changes stay focused on one
   vertical task (`> 400` non-test changed lines flagged for splitting).
   Anti-cheating gates ban `@Disabled`, `@Ignore`, empty `catch`, `Thread.sleep`
   in tests, `// CHECKSTYLE:OFF`, unapproved `@SuppressWarnings`, and mocking
   PostgreSQL/Flyway/OpenSearch (use Testcontainers + WireMock). Enforce
   `@NullMarked` + NullAway, validated value records, sealed interfaces with
   exhaustive `switch`, schema-first jOOQ/DTO codegen, locked dependencies
   (owner approval for bumps), and canonical exemplar files (established in the
   first vertical slice).
8. Nothing is hardcoded. Record each significant decision as an ADR in
   `docs/adr/`.
9. Fix failed quality gates (ADR-0032). Until Aegis exists, use the latest gate results and GitHub Issues. At the start of every session, before
   every push and in the middle of a task when asked, check Aegis and the latest
   gate results for failures and open P0 and P1 issues in the area you touch, and
   fix them before new work. Never ignore, retry until green, or bypass a gate.
10. Everything passes at 100 percent: every test and quality gate. If you believe
    100 percent is not realistically reachable for the objective, say so with
    evidence. After at most 3 fix attempts you may ask the owner for a waiver. Only
    the owner grants one.
11. Use Aegis (ADR-0030). Read its lessons before work, report every failure and
    review finding to it, record the fix and the lesson, and do not repeat a
    recorded mistake. Aegis data never goes into the repository unredacted.
12. Remind the owner in chat about maintenance and quality assurance when the
    application is running, and whenever a scan, gate run or waiver is overdue
    (part 23).
13. Talk to the owner in basic, plain English, followed by simple plain-English
    examples. Avoid unnecessary jargon, and explain technical terms simply
    whenever you must use them.

## Mandatory reviews and autonomous skills

All skills under `.claude/skills/` (the 28 review skills in ADR-0037 and
`ganitevolve` in ADR-0038) are run autonomously by **every agent** (Claude
Code, Antigravity, and others) — never ask the owner to run them manually.

Before every commit to `main`, including documentation commits, run all nine
core reviews in `.claude/skills/`: code-review, performance-review,
architecture-review, security-review, tdd-review, observability-review,
qa-review, documentation-review and adversarial-review, plus every
applicable domain review skill from ADR-0037 for the files touched. The
adversarial review runs in a subagent that did not write the change.
Antigravity reads the same files as skills.

Record the result in the commit message body:

```
Reviews: code,performance,architecture,security,tdd,observability,qa,docs,adversarial
Domain-Reviews: privacy-redaction,aegis-lessons[,<applicable domain skills>]
```

The commit-message hook rejects a commit without `Reviews:` and every
path-required skill in `Domain-Reviews:` (ADR-0039).

For every code commit (`*.java`, `*.ts`, `*.tsx`, `*.php`), `GanitEvolve` is
also mandatory (ADR-0040): run full Ultra `GanitEvolve` on algorithmic or
performance-sensitive code (`GanitEvolve: <run-id>`), or record
`GanitEvolve: skipped (plumbing)` for pure DTO/config/layout wiring. The
commit-message hook rejects any code commit missing `GanitEvolve:`.

## More rules from the brief

* Every module has a specification before it has code. A behavior change
  starts with a change to the specification.
* Methods inspired by patents or papers follow the clean-room rule: use the
  published idea only, never copy claims, code, formulas or wording, and
  record the source and a clean-room note.
* Unfinished features stay hidden behind feature flags.
* The commit hook adds a `Gates-Passed: commit@<version>` trailer. The push
  hook checks every outgoing commit has it.
* Rewriting pushed history is forbidden. Amending your own unpushed commit is
  allowed.
* Hooks are installed with `lefthook install`. The binary lives under
  `/srv/data/meanders/tools/node_modules/.bin/`. Run the install again after
  a fresh clone.
* Known limits: hooks cannot stop an agent from editing the hook files, so
  tier 3 (the check after every push) is the real backstop. Never edit the
  hook files without the owner's approval.
* After cloning or updating, run `lefthook install` and confirm
  `.git/hooks/pre-commit` exists. If the Lefthook binary cannot be found, the
  generated hooks skip with only a warning, so tier 3 must also check for
  missing trailers.
* Antigravity has no blocking hook. It follows these rules. Every agent runs
  the adversarial review with its own subagent, which receives the staged
  diff and the paths of the brief and ADRs.
* A finding is blocking when it states something false, contradicts the brief
  or an accepted ADR, or makes a common, plausible action fail.
* Never write the owner's site names or identifying details anywhere in the
  repository, in commits, in issues or in published pages. That covers
  domains, subdomains, other owned sites, hosting providers, audience
  countries, audience languages and the forum's topic list. Use placeholders
  such as `{SITE_DOMAIN}` and `{FORUM_ROOT}`. The real values live in
  encrypted settings outside the repository (ADR-0019).
