# Agent rules for Meanders

These rules apply to every agent that works in this repository (Claude Code,
Antigravity and others). The source of truth is `docs/handoff-brief.md`.

## Rules

1. Specification first. Write no project code until the owner approves the
   specification. The only exception is ADR-0015 (review skills and hooks).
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
7. Code files have at most 400 lines and 80 characters per line.
   Documentation has no limit.
8. Nothing is hardcoded. Record each significant decision as an ADR in
   `docs/adr/`.

## Mandatory reviews

Before every commit to `main`, including documentation commits, run all nine
reviews in `.claude/skills/`: code-review, performance-review,
architecture-review, security-review, tdd-review, observability-review,
qa-review, documentation-review and adversarial-review. The adversarial
review runs in a subagent that did not write the change. Antigravity reads
the same files as skills.

Record the result in the commit message body:

```
Reviews: code,performance,architecture,security,tdd,observability,qa,docs,adversarial
```

The commit-message hook rejects a commit without this line.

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
