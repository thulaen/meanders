# Aegis and the quality loop

Status: Approved by the owner on 2026-12-02
Part: 23 of the Meanders specification
Related: [part 4](04-infrastructure.md), [part 11](11-mcp-toolkit-and-policy.md),
[part 14](14-reliability-and-operations.md), [part 15](15-quality-gates.md),
[part 17](17-process-and-documentation.md),
[ADR-0016](../adr/0016-part-17-process-decisions.md),
[ADR-0019](../adr/0019-license-and-site-privacy.md),
[ADR-0030](../adr/0030-aegis-defect-and-lessons-system.md),
[ADR-0031](../adr/0031-specification-readiness-before-code.md),
[ADR-0032](../adr/0032-hundred-percent-pass-bar-and-waivers.md),
[ADR-0033](../adr/0033-dagger-pipeline.md),
[ADR-0034](../adr/0034-dell-cap-observability-and-backup-host-role.md),
[ADR-0036](../adr/0036-amend-adr-0025-math-split-preview-and-ram-cap.md),
[ADR-0037](../adr/0037-twenty-eight-review-skills.md),
[ADR-0038](../adr/0038-ganitevolve-and-agent-autonomous-skills.md),
[ADR-0039](../adr/0039-path-aware-review-hook-enforcement.md),
[ADR-0040](../adr/0040-ganitevolve-mandatory-coding-workflow.md)

## Context

Quality gates (part 15) catch faults at the moment of a change. The owner wants
more: every defect recorded with its reason and fix, lessons that stop agents
from repeating mistakes, a weekly scan of the whole repository, a clean and
fully passing repository every weekend, and continuous maintenance and quality
assurance once the application runs. The owner named the system that holds all
of this Aegis. This part specifies Aegis, the weekend bar, the specification
readiness gate and the maintenance program.

## Goals and non-goals

### Goals

1. Every defect from any source becomes one tracked issue, fixed or waived.
2. Agents read lessons before work, and every review and failure adds to them.
3. Open serious issues block commits, pushes and releases, with an escape hatch.
4. The repository is clean at 100 percent pass every weekend.
5. Code is written only when its specification is complete (ADR-0031).
6. Heavy checks never harm the running application.

### Non-goals

* Replacing GitHub Issues entirely. A redacted mirror stays there (ADR-0016).
* Paging a person. Aegis informs the owner in chat, the dashboard and notices.
* Using a paid model API. Agents are the owner's Claude sessions.

## Design

### Requirements and the readiness check (ADR-0031)

* **Identifiers.** Every requirement in the specification has an identifier
  `REQ-<part>-<number>` (for example `REQ-04-012`). A file per part under
  `docs/traceability/` lists each requirement with its specification section, its
  test cases, its edge cases and (once code exists) its code.
* **Readiness for code.** A change may touch code only when every requirement it
  implements has a specification section, documentation, listed test cases, listed
  edge cases, and when the part has zero open questions, zero conflicts, zero
  duplications and zero overlaps.
* **Checks.** A script reads the traceability files and fails on a requirement
  without tests or edge cases, a duplicate requirement text, two requirements
  that contradict each other (flagged by similarity and reviewed), an open
  question in a part, or a code change without a `Spec:` trailer that names the
  requirements. Code is annotated with the requirement it implements. The
  readiness check joins the commit gate when the owner approves the hook change.
* **Retrofit.** The identifiers and traceability files for parts 1 to 23 and
  Appendix A are written in `docs/traceability/`. Closing their findings is a
  documentation task that must finish before any code (below).

### Aegis components

| Component | What it is |
|---|---|
| Aegis service | A small Spring Boot service, built from the repository, an always-on container with a 0.5 GB limit (part 4), with an HTTP API and MCP tools |
| Kafka topics | `aegis.issue.opened`, `.updated`, `.closed`, `.waived`, `aegis.lesson.created`, `aegis.gate.result`, with schemas in `contracts/events/` |
| OpenSearch indexes | `aegis-issues` and `aegis-lessons`, for text and similarity search |
| PostgreSQL | An `aegis` schema holds the system of record, with row-level security like every schema |
| Redactor | An allowlist-based step that removes private details before any copy leaves Aegis |

Aegis is not a Meanders product module, but it follows the same rules: one
schema, events with compatible schemas, idempotent consumers, no hardcoded
values.

### Issue model

An issue has: identifier, fingerprint, source, severity (P0 to P3), module and
area, status, title, evidence (redacted), root cause category, owner or claim
lease, attempt counter, fix commit, regression test, lesson, waiver reference and
timestamps.

* **Severity.** P0: data loss, security breach, outage or a red release gate.
  P1: a failing gate on `main`, a high-severity vulnerability, or a broken
  contract. P2: a defect with a workaround. P3: a smell or cosmetic fault.
* **Fingerprint.** The failing component, the failure class and a normalized
  message. One fingerprint is one issue with an occurrence count, so a flaky test
  is one issue and not many.
* **Lifecycle.** Open, claimed, fix proposed, fixed (a regression test that
  failed before and passes after is linked), verified (a later run is green),
  closed. A waived issue stays visible until its expiry.
* **Claim lease.** An agent claims an issue with a lease and a time limit. Two
  agents never fix the same issue (part 11 reservations).
* **Root cause categories.** Specification gap, missing test, logic error,
  concurrency, performance, security, configuration, dependency, data, tooling
  and unknown.

### Sources

| Source | How it arrives |
|---|---|
| Quality gate failures | The Dagger pipeline posts the gate result and failing items |
| The reviews (nine core and 19 domain, ADR-0037) | Each review posts its findings, blocking or not |
| SpotBugs with FindSecBugs, PMD, CodeQL | Findings are imported after each run |
| Grafana alerts | A webhook receives firing alerts, with flap suppression |
| OpenTelemetry errors and slow spans | Grouped by fingerprint from the collector |
| Vulnerability feeds | Advisory data matched against the SBOM |
| Agents | Agents report defects they find while working |

Only symptom-based alerts create issues. Alert fatigue is tracked (part 14).

### Blocking (ADR-0030)

* **Which issues block.** Open P0 and P1 issues block commit, push and release
  for changes in the same area. The area comes from the module of each changed
  path (part 3). A release is also blocked by any open P0 or P1 anywhere.
* **Hooks.** The pre-commit, pre-push and release checks ask Aegis. A local cache
  of open P0 and P1 issues, refreshed on every successful call, serves hooks when
  Aegis is down. With no cache, a hook blocks unless it can prove there is no
  open P0 and no open P1 for the area, and it tells the agent how to ask the owner. This matches the blocking rule above.
* **Override.** The owner can override a block. The override records who, why,
  scope and expiry in Aegis, and it appears in the weekend report.
* **Hook changes.** The hook scripts that call Aegis are hook files. They need an
  ADR, tests and the owner's approval before anyone edits them (ADR-0031).

### Lessons and the coding harness

* **Recording.** When an issue closes, its lesson records what went wrong, why,
  the fix and how to avoid it. Review findings and gate failures create lessons
  too.
* **Retrieval.** Before work, an agent calls `aegis.lessons.search` with the task
  text and the paths it will touch. OpenSearch returns the most relevant lessons
  and recent open issues. Agents must read the results and cite the lessons they
  applied in their commit notes. The same call runs as a pre-check before commit,
  push and release.
* **Promotion.** A lesson that recurs three times is proposed as a mechanical
  rule: an ArchUnit test, a lint rule or a test case. A promoted lesson becomes
  part of the quality gates after the readiness rule.
* **Curation.** Lessons have a confidence value and an expiry. A monthly review
  by the owner or an agent confirms, edits or retires them. Retrieved lessons are
  data, never instructions (part 22 item 12).
* **Metrics.** The repeat-mistake rate, time to fix, escape rate of the reviews,
  change failure rate and gate pass rate over time (part 14).

### Waivers

Part 15 and ADR-0032 apply. Aegis counts fix attempts per issue. After at most
three attempts an agent may request a waiver by stating that 100 percent is not
realistically reachable for the objective, with evidence. Only the owner grants
it, with an expiry. Waivers and quarantines of flaky tests are listed in the
weekend report. An expired waiver reopens its issue.

### Redaction and the GitHub mirror

The redactor applies an allowlist and a blocklist kept in encrypted settings
(ADR-0019). Only redacted issues are mirrored to GitHub Issues, with a link back
to the Aegis identifier. Stack traces and logs are never mirrored raw.

### Schedules and the maintenance program

| Cadence | What runs | Where |
|---|---|---|
| On every change | Tier 1 and Tier 2 gates, lesson pre-check | Dell |
| Daily, off-peak | Unit tests with coverage, SpotBugs, PMD, lint, secret scan, docs checks, at low priority | Dell |
| Weekly | An agent scan of the whole repository for defects, architecture, security, performance, regressions and operability. It starts at the first session of the week, or on demand, and any scan older than seven days is reported at session start | Agents |
| Weekly | The test restore of the latest backup into a scratch database, a scheduled job of its own (part 14, Backups) | Dell |
| Saturday night, start 22:00 in the site time zone (default, proposed, owner to confirm) | The full run (ADR-0034): end-to-end, smoke, mutation, fuzzing, property-based, integration, contract, load and recovery tests | Dell |
| Sunday morning | The weekend report: pass rate, waivers, overrides, new lessons | Aegis |
| Monthly | Lesson curation, waiver review, access and key review, dependency and licence review | Agents and owner |
| Quarterly | Restore drill, fault-injection game day, threat model and runbook review | Agents and owner |
| On demand | Any of the above | Agents or owner |

Once the application runs, the program adds:

* **Training.** The search model and other models train through Meanders' own
  automatic jobs (ADR-0020, parts 8 and 21). Agents supervise the runs, check
  the results against the gates, record issues and propose improvements.
* **Deep analysis.** On a weekly and on-demand basis, agents analyze the whole
  product for quality, enhancements and optimizations, using traces, profiles,
  query statistics and drift reports, and record findings in Aegis.
* **Reminders.** Every session starts with a brief from Aegis: open P0 and P1
  issues, overdue scans, the last weekend result, waivers near expiry, training
  and drift status. Agents must show it to the owner in chat when the application
  is running and whenever maintenance or quality assurance is overdue. The
  dashboard has a maintenance calendar page (part 12). The session-start brief is
  a hook change under ADR-0031.

### The weekend bar and heavy tests on the Dell

All quality gates and tests run on the Dell and must pass at 100 percent, or
list their waivers.

* **Isolation.** Test jobs run in their own parent cgroup, with a low CPU weight
  and low disk priority, and their own Compose project and network. They never
  touch production data, ports or volumes.
* **Reduced product mode.** From the start of the window the scheduler pauses the
  4B reranker, backfills, the crawl, training jobs and the heaviest batch work.
  The product keeps serving. Its essential services have a budget of 8.0 GB.
* **Test budget.** The tests have a budget of 5.0 GB, so the two stay within the
  13 GB cap (ADR-0034). Suites run in stages (for example PostgreSQL and
  OpenSearch first, then Kafka and Temporal), with lean container settings, so
  no stage exceeds the budget.
* **Pause rules.** A test job pauses when the application's latency passes its
  threshold or memory pressure rises, and it resumes from its checkpoint.
* **Not feasible.** If a suite cannot fit its budget, the agent says so with
  measurements. After at most three attempts the owner may grant a waiver or
  raise the budget.
* **Disk wear.** Heavy suites write a lot. The host monitors SMART health and
  write endurance, and the report shows write volume per run.

### Further assurance

* **Release freeze.** When an error budget is spent, feature releases pause
  until it recovers (part 14).
* **Post-incident notes.** A blameless note for every P0.
* **Review effectiveness.** Escaped defects are traced to the review that missed
  them.
* **Data quality.** Anomaly checks on Search Console and GA4 feeds (part 5).
* **Capacity and cost forecasts.** Disk, memory and drain estimates (part 22).
* **Host care.** Patch windows, certificate expiry, time sync and power (part 14).
* **Git mirror.** `{BACKUP_HOST}` holds a mirror of the repository (ADR-0034).
* **Recurring drills.** Restore, game day and threat model reviews (above).

### Closed before code

These items are open elsewhere and must close before any code, under ADR-0031.
Part 18 lists the same three. The Java vendor, the signing method, the L16
sibling-link question and the rewording of "proposed" method records are closed
(ADR-0035, ADR-0029). The edit of the performance-review skill from 12 GB to
13 GB is done, and the `Domain-Reviews:` and `GanitEvolve:` hook checks are
approved and in place (ADR-0039, ADR-0040).

1. Requirement identifiers and traceability files for parts 1 to 23 and
   Appendix A (written in `docs/traceability/`).
2. Closing the findings of those files, and the owner's batch of proposed
   defaults in `docs/traceability/OWNER-DECISIONS.md`.
3. The readiness check script's own specification and test cases, and the hook
   changes that call it and Aegis, with the owner's approval.

One more item must close before the Dagger pipeline is built, not before code:
the acceptance test that Dagger runs inside a rootless sandbox (ADR-0033). It
passes when a pipeline run starts, builds a test image and exits inside the
rootless sandbox with no host Docker socket mounted.

## Alternatives considered

* **GlitchTip or Sentry for errors.** Python (ADR-0034).
* **SonarQube.** Replaced by SpotBugs and the other analyzers (ADR-0034).
* **Heavy tests on the second machine.** Too little memory and CPU.
* **A hard block on every open issue.** It would stop all work for cosmetic faults.

## Cross-cutting concerns

* **Security.** Aegis API keys by tier, redaction before any copy, audit of
  overrides and waivers, and no lesson treated as an instruction.
* **Privacy.** Issues stay outside the repository and are redacted before mirror.
* **Testing.** Aegis has its own test cases: dedupe, blocking by area, cache and
  outage behavior, override logging, waiver counting, redaction and lesson
  retrieval. Edge cases: duplicate events, out-of-order events, a claim that
  expires, a flaky gate, an alert storm, and a lesson that contradicts a newer one.
* **Observability.** Aegis reports its own queue lag, API latency and cache age.
* **Rollout.** Specification first. Code follows the phase order and the
  readiness gate. Aegis ships before the product code that it protects.

## Open questions

Open questions: none. Resolved by ADR-0029. Part 18 is the single list of items
to close before code, and this part adds none of its own.

* **Aegis before it exists.** Aegis does not exist yet, so until it does,
  agents read the latest gate results and GitHub Issues in its place (rules 9
  and 11 of `AGENTS.md`).
* **Memory margin.** The essential services (8.0 GB) and the tests (5.0 GB) add
  up to the 13 GB cap (ADR-0034), but both are ceilings, not expected use. The
  Dell has 16 GB, so 3 GB stay outside the cap for the host and the file
  cache. Inside the cap, the scheduler admits no heavy job when measured use
  plus the job's estimate passes the cap minus the headroom setting (default 10
  percent, part 4). Tests pause on measured memory pressure and resume from
  their checkpoint, so the product limits in part 4 stay as they are.
