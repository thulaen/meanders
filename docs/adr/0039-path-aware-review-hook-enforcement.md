# ADR-0039: Path-aware hard-blocking commit hook for all 28 review skills

Status: Accepted (amended in part by ADR-0085, ADR-0086, ADR-0095, and ADR-0097)
Date: 2026-12-02
Decided by: Owner

## Context

ADR-0037 expanded `.claude/skills/` to 28 non-overlapping review skills (9
core + 19 domain), and ADR-0038 bound all agents to run them autonomously.
Previously, `tools/hooks/check-commit-msg.sh` mechanically enforced only
the 9 core reviews in `Reviews:`. The owner chose **Option 1**: path-aware
hard-blocking enforcement in `tools/hooks/check-commit-msg.sh` so no agent
can skip any required review skill.

Per ADR-0031, editing a hook file requires a specification, test cases,
edge cases, and owner approval.

## Decision

Update `tools/hooks/check-commit-msg.sh` to require two trailers on every
non-pipeline commit:

1. `Reviews: code,performance,architecture,security,tdd,observability,qa,docs,adversarial`
   (unchanged, all 9 core reviews).
2. `Domain-Reviews: <comma-separated short names>` listing every required
   domain review skill for the staged diff (`git diff --cached --name-only`):
   * **Always required on every commit (2):** `privacy-redaction`,
     `aegis-lessons`.
   * **Auto-required by staged path (remaining 17):**
     - Code, hooks, or skills (`.claude/skills/*`, `tools/hooks/*`,
       `lefthook.yml`, `src/*`, `backend/*`, `frontend/*`, `xenforo/*`):
       `spec-compliance`
     - Method catalog (`docs/methods/*`): `clean-room-ip`,
       `policy-guardrail`
     - Database/migrations (`*.sql`, `*migration*`, `*flyway*`, `*jooq*`):
       `database-rls`
     - Java source (`*.java`): `concurrency-idempotency`,
       `resilience-fault`, `caching-consistency`
     - API/events/MCP (`*controller*`, `*openapi*`, `*kafka*`, `*mcp*`):
       `api-contract`
     - Dependencies/builds (`*build.gradle*`, `*settings.gradle*`,
       `*gradle/*`, `*package.json`, `*pnpm-lock.yaml`, `*composer.json`,
       `*composer.lock`): `supply-chain-license`
     - Frontend (`frontend/*`, `*.tsx`, `*.css`): `frontend-state`,
       `accessibility-i18n`, `operator-ux`
     - XenForo add-on (`xenforo/*`, `*.php`): `xenforo-addon`
     - ML/ranking (`*rank*`, `*feature*`, `*eval*`): `ml-ranking-eval`
     - Policy/guardrails (`*.rego`, `*opa*`, `*policy*`): `policy-guardrail`
     - Storage/backups (`*storage*`, `*backup*`, `*pgbackrest*`):
       `storage-backup`
     - Containers/CI (`*docker-compose*`, `*Dockerfile*`, `*dagger/*`,
       `.github/*`): `container-deploy`
     - External parsers (`*parser*`, `*bbcode*`, `*tika*`, `*fuzz*`):
       `fuzz-parser`

Any commit missing a required token in `Domain-Reviews:` is hard-blocked
with a clear error naming the missing review(s).

### Test cases and edge cases (ADR-0031)

* **Test cases:**
  1. A docs-only commit with `Reviews:` + `Domain-Reviews: privacy-redaction,aegis-lessons` passes.
  2. A commit touching `tools/hooks/check-commit-msg.sh` without `spec-compliance` in `Domain-Reviews:` fails with exit code 1.
  3. A commit touching `docs/methods/C7-*.md` requires `privacy-redaction`, `aegis-lessons`, `clean-room-ip`, and `policy-guardrail`.
* **Edge cases:**
  1. Trailing spaces or `\r` line endings in `Domain-Reviews:` are stripped cleanly before token matching.
  2. Pipeline `Revert` and `Merge` commits remain exempt for `PIPELINE_AUTHORS` only, matching existing behavior.
  3. Extra applicable domain reviews listed beyond the minimum required set are accepted.

## Alternatives considered

* **Requiring all 28 names on every commit (Option 2).** Rejected by the
  owner; adds noise to single-domain documentation commits.

## Consequences

* **Easier:** Mechanical, zero-bypass enforcement of all 28 review skills
  tailored to the exact files touched.
* **Harder:** Agents must include `Domain-Reviews:` on every commit.
* **To revisit:** Mirror the same path-to-skill matrix in Tier 3 CI
  (Dagger, ADR-0033) when Phase 1 code starts.
