# ADR-0100: Global zero-exception commit, push, and release blocking on heavy-run failures and flagged findings (`GATE_VERSION` `0.9.0`)

Status: Accepted
Date: 2026-12-04
Decided by: Owner (thulaen), who directed on 2026-12-04 that every failed heavy
run and every fault or finding flagged by a heavy run must block all commits,
pushes, and releases with zero exceptions until fixed and re-run green (or
explicitly cleared by the owner), and approved upgrading the git hooks to
`GATE_VERSION` `0.9.0` immediately. Drafted by an agent.
Amends: [ADR-0030](0030-aegis-defect-and-lessons-system.md),
[ADR-0032](0032-hundred-percent-pass-bar-and-waivers.md),
[ADR-0080](0080-weekend-run-window-on-demand-stages-and-priority.md),
[ADR-0085](0085-review-receipts-and-ci-backstop.md),
[ADR-0095](0095-maintainability-core-review-and-multi-language-mutation-gates.md),
[ADR-0097](0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md),
[ADR-0098](0098-ninety-percent-mutation-bar-hundred-percent-all-other-gates.md)

## Context

Previously, `ADR-0030` and Part 23 blocked commits and pushes only for open
`P0` and `P1` issues in the *same module area*, while allowing commits in other
areas and leaving non-area heavy-run failures or unreviewed heavy-run findings
unblocked at commit time. Furthermore, no local git hook checked heavy-run
status prior to `aegis` shipping in Stage `B4`.

The owner wants an absolute stop-the-line guarantee: whenever any heavy run
fails (overnight `Heavy-JVM` or `Heavy-Native-AI` run, weekday on-demand
`heavy` test stage, or weekend stage `S1` to `S6`) or flags any fault or
finding (including test, fuzz, load, chaos, mutation, restore, model/ranker
regression, drift, RLAIF bias-quarantine, data-integrity, and forum SEO
findings), **all commits, all pushes, and all releases** across the entire
repository must be hard-blocked with zero commit-type exceptions until the
fault is fixed or reviewed and the heavy run passes green again (or the owner
records an explicit time-bound override).

## Decision

1. **Global zero-exception heavy-run stop-the-line rule.**
   Every failed heavy run (crash, OOM, timeout, non-zero exit, stuck window
   transition, or incomplete checkpoint) **and** every open fault or unreviewed
   finding produced by a heavy run (covering both system/test/model/data faults
   and forum SEO findings such as dead links, redirect chains, context rot,
   cannibalization alerts, or safety flags) sets the global heavy-run gate to
   `FAIL` / blocked. While blocked, **every** `git commit`, **every**
   `git push`, and **every** release is refused across the entire repository
   with **zero commit-type exceptions** (including `fix`, `docs`, `chore`, and
   `Revert` commits).

2. **Deadlock-free unblocking rule (local fix + green re-run, or explicit owner override).**
   Because commits are blocked while the heavy gate is red, engineers and
   agents unblock work without deadlocking in one of two strictly audited ways:
   * **Fix and re-run green (default):** Edit code or configuration locally in
     the working tree (and review/resolve any flagged heavy-run findings), then
     re-run the failing heavy job or stage locally until it completes with
     `status: "PASS"`, `open_faults: 0`, and `unreviewed_findings: 0` (at 100
     percent on all non-mutation checks and `>= gates.mutation.min_score` per
     ADR-0098). The green re-run atomically updates the heavy-run state file to
     `PASS`, immediately unlocking `git commit`, `git push`, and release.
   * **Explicit owner override (`ADR-0032`):** Only the human owner may record
     a time-bound `owner_override` (`owner`, `reason`, `expires_at` strictly in
     the future in UTC) in the state file (and in Aegis once Stage `B4` ships).
     No coding agent may ever write or self-grant an `owner_override`.

3. **Durable out-of-repo heavy-run state file (`ADR-0019` safe).**
   Heavy-run runners (`operations`, weekend stage runner `S1` to `S6`, and
   `aegis`) write an atomic JSON status file outside the repository at
   `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}`
   (zero private site names, URLs, or secrets):
   ```json
   {
     "schema_version": 1,
     "status": "PASS",
     "run_id": "heavy-20261204-0100",
     "updated_at": "2026-12-04T05:12:00Z",
     "open_faults": 0,
     "unreviewed_findings": 0,
     "fault_ids": [],
     "owner_override": null
   }
   ```
   When an override is active, `owner_override` is an object:
   `{"owner": "<owner-id>", "reason": "<why>", "expires_at": "<ISO-8601 UTC>"}`.

4. **Fail-closed hook enforcement and `GATE_VERSION` `0.9.0` (Owner-Approval).**
   The owner explicitly approves editing `lefthook.yml` and `tools/hooks/*`
   (`Owner-Approval: ADR-0100`, readiness rule R11) to install:
   * `tools/hooks/check-heavy-gate.sh` (pure bash + `jq`, zero Python, `<= 400`
     lines, `<= 80` chars/line, `# REQ: REQ-23-094`):
     * If the state file does not exist and `MEANDERS_HEAVY_REQUIRE_STATE` is
       not `1` (pre-runtime Stages `B0` to `B3` before any heavy run has
       executed on the host), exits `0`. If `MEANDERS_HEAVY_REQUIRE_STATE=1`
       (Stage `B4`+ / live production runtime and release gates), a missing
       state file **fails closed (exit 1)**.
     * If the state file exists (and is a readable regular file), it must be
       valid JSON with `schema_version == 1`, `status` in `{"PASS", "FAIL"}`,
       non-blank string `run_id`, strict ISO-8601 UTC `updated_at`
       (`YYYY-MM-DDTHH:MM:SSZ`), non-negative integer `open_faults` and
       `unreviewed_findings`, and string array `fault_ids` (which must be empty
       when `open_faults == 0` and `unreviewed_findings == 0`). Missing `jq`,
       unreadable/non-regular files, malformed JSON, or invalid field types
       **fail closed (exit 1)**.
     * Passes (exit `0`) when `status == "PASS"` AND `open_faults == 0` AND
       `unreviewed_findings == 0` AND `fault_ids` is empty.
     * Otherwise blocks (exit `1`) unless `owner_override` is a valid object
       with non-blank string `owner`, non-blank string `reason`, and a strict
       ISO-8601 UTC `expires_at` (`YYYY-MM-DDTHH:MM:SSZ`) strictly later than
       the current UTC epoch (`MEANDERS_NOW_UTC` strict ISO-8601 UTC override
       for deterministic tests, else `date -u`; malformed `MEANDERS_NOW_UTC`
       fails closed).
   * Wiring `tools/hooks/check-heavy-gate.sh` into `lefthook.yml`
     (`pre-commit`, `commit-msg`, and `pre-push`), `tools/hooks/check-staged.sh`,
     `tools/hooks/check-commit-msg.sh` (before any pipeline exemption),
     `tools/hooks/check-push.sh`, and Tier 3 Dagger CI (`B0.5-12`).
   * Bumping `tools/hooks/GATE_VERSION` to `0.9.0` (preserving historical
     verification of `0.6.0`, `0.7.0`, and `0.8.0` commits).
   * Full unit/edge-case test suite (`tools/hooks/tests/test-heavy-gate.sh`)
     and shell mutants (`M23` to `M27`) in `tools/hooks/tests/mutate-hooks.sh`
     passing at `100` percent tests and `>= 90` percent mutation score
     (`ADR-0098`).

## Consequences

* **Positive:** Impossible for any agent or human to push new code, stack
  unrelated features, or cut a release while any heavy overnight or weekend run
  is red or has unreviewed faults or findings.
* **Positive:** Local working-tree fixes can be tested and re-run against the
  failing heavy stage before committing, avoiding commit-hook deadlock while
  never allowing a broken state into git history.
* **Trade-off:** Normal forum SEO findings flagged by a heavy run also require
  owner review/triage (clearing `unreviewed_findings` to `0`) or an explicit
  owner override before the next code commit or push. The owner explicitly
  chose this stricter stop-the-line policy on 2026-12-04.
