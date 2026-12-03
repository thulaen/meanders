# MCP toolkit and policy

Status: Approved by the owner on 2026-12-02
Part: 11 of the Meanders specification
Related: [part 3](03-architecture.md), [part 9](09-ledger-and-planning.md),
[part 13](13-security-and-privacy.md),
[part 22](22-operations-and-reliability.md),
[ADR-0008](../adr/0008-mcp-remote-bridge.md),
[ADR-0017](../adr/0017-method-catalog-approval-and-balance.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
[ADR-0028](../adr/0028-feature-flags.md),
[handoff brief](../handoff-brief.md)

## Context

Claude (the owner's accounts), Claude Code and Antigravity connect to the same
Meanders instance. They inspect, plan and tune while Meanders runs. The brief
requires hard limits, dry-run preview, versioned settings with rollback, an
audit log, permission tiers enforced by Open Policy Agent (OPA), version checks
against concurrent edits, and reservations. This part covers gaps 7 to 14, 55,
68 and 90.

## Goals and non-goals

### Goals

1. Every setting and every action available to agents, with limits no agent can
   bypass.
2. A tier model that makes dangerous actions need the owner.
3. Every change previewable, versioned, audited and reversible.
4. Two agents never pick the same work.

### Non-goals

* Giving agents a way to switch methods off (ADR-0017) or to publish
  (ADR-0006).
* Exposing the database or the shell. Tools are the only surface.

## Design

### Transport and access

* Spring AI's MCP server with the Streamable HTTP transport, on the
  application's TLS port, under its own path.
* The HTTP transports are unauthenticated by default, so Spring Security is
  mandatory: an API key per client, or OAuth where the client supports it. Keys
  are scoped to a tier and to a site, are stored hashed, can be revoked, and
  show their last use in the dashboard. There is one key per client program
  (Claude Code, the Claude desktop app, Antigravity), not one per agent session.
  Each call carries a session label, which the audit log records.
* **Clients.** Claude Code connects directly to the Dell. The Claude desktop
  app connects through the `mcp-remote` bridge on Windows (ADR-0008). Its
  version is pinned and checked, and the bridge's own download is verified by
  checksum. claude.ai in a browser cannot reach the home network, so it is not a
  supported client.
* **Per-call context.** Each call carries `site_id`, the client identity, a
  request id and an idempotency key for changes. The server rejects a call
  without them, except for host-level read tools. Write tools require the
  client-provided key and are idempotent by it. Read tools accept the key and
  ignore it (part 9).

### Tool catalog

Tools are generated from the module declarations (part 3), so every module
contributes its own tools. The groups:

| Group | Examples | Tier |
|---|---|---|
| Inspect | `settings.get`, `metrics.query`, `runs.list`, `health.status`, `graph.neighbors`, `search.hybrid` | Read |
| Ledger | `ledger.start_run`, `ledger.get_candidates`, `ledger.check_duplicate`, `ledger.approve_plan`, `ledger.record_article` | Read, then Tune for writes of one's own reservation |
| Reservations | `reservation.acquire`, `reservation.release`, `reservation.list` | Tune |
| Tune | `settings.preview`, `settings.set`, `settings.rollback`, `profile.apply` | Tune |
| Models | `models.list`, `models.set_active`, `models.download` | Tune. `models.set_active` is Dangerous when the swap changes the embedding space (see below), and `models.delete` is always Dangerous |
| Dangerous | `settings.set` on owner-only keys, `models.delete`, `data.purge`, `reembed.start`, `restore.start` | Owner approval |
| Admin | Key management and the owner switch-off, in the dashboard only | Owner only. Not exposed as MCP tools |

**Model swaps.** A swap of the active model for a role is Tune when the new
model uses the same embedding space as the old one. It is Dangerous, and needs the owner's approval for
that exact request, when the new model changes the embedding space, because it
starts a re-embedding job with vector versioning (part 4). The model record
(the model registry of part 8) declares its embedding space, and the policy compares the old and the new value.
A model without a declared embedding space is treated as changing it. Part 12
(Model hub page) states the same rule.

**Feature flag before the approval screen.** The Dangerous tools are listed in
the catalog, but each one is registered only when the dashboard approval screen
exists. Until then they sit behind a feature flag (ADR-0028), are hidden from
the tool list and are refused if called.

Every tool has a typed input and output schema, a description written for an
agent, and a documented error list. Tools return RFC 9457 problem details with
stable codes. Lists are paginated with a bounded size.

### Permission tiers (gap 11)

| Tier | Allows | Needs |
|---|---|---|
| Read | Inspect and search | A valid key |
| Tune | Change settings inside limits, reserve work, write ledger entries for one's own reservation | A key with the tune scope, passing OPA |
| Dangerous | Actions that delete data, spend resources or change owner-only settings | The owner's approval in the dashboard for that exact request |
| Owner | Key management and switching an item off for safety (M1.10) | The owner's session, never an agent key |

**Approval.** A dangerous call returns "pending approval" with a request id. The
owner sees the exact request, its dry-run result and its limits in the
dashboard, and approves or rejects. Approval is bound to the request hash and
expires, so an agent cannot reuse it for a different request. The approval
expires after 15 minutes by default (`mcp.approval.expiry_minutes`), and the value is a setting.

### Policy with Open Policy Agent (gaps 68 and 90)

* OPA runs as a small `opa` container on the internal network (memory limit in
  [part 34](34-operating-profile-and-resource-budget.md), timeout
  `integration.opa.timeout_ms` in [part 28](28-failure-analysis.md)). It has no
  official embedded Java library, so the application calls its decision API
  with a bounded timeout. Policies are Rego files in `policy/`, tested with
  OPA's own test runner in Tier 2. The container is the chosen placement.
  Compiling policies to WebAssembly for in-process use is not part of this
  design, and adopting it needs a change to this part and an ADR.
* Policy inputs: the caller, tier, tool, arguments, setting metadata, current
  version and site.
* Policy covers: tier checks, M1 hard bounds as a second line of defense, the
  content rules (the exclusions of the plugin), link limits, the "never off"
  rule, and rate limits per client.
* A policy change is a repository change that goes through the gates. Policy
  decisions are logged with the policy version.
* An OPA failure fails closed for changes. Reads that do not touch restricted
  data continue, and the Spring Security key and tier checks still apply.

### Hard limits, dry-run and rollback (gaps 7 to 9)

* **Limits.** Each setting has a minimum and maximum from its declaration (part
  3) and from M1.1. A write outside the limits is rejected with the reason code,
  never clamped silently. M1.2 limits the step size per cycle.
* **Dry-run.** `settings.preview` returns the validation result, the diff, the
  affected components, the policy decision and an estimate of the effect where
  one exists. Every tool that changes state has a dry-run flag that runs the
  same checks without writing.
* **Versions.** Each settings change creates a version with the old and new
  value, who and why. `settings.rollback` restores a version by creating a new
  version, so history is never rewritten.

### Concurrent edits (gap 12)

Each setting and each profile has a version number. A write carries the version
it read. The server rejects a write with an old version using a conflict error
that includes the current value. Bulk changes use a profile version. The tool
returns the diff, so the agent can retry on purpose.

### Reservations (gap 12)

An agent that wants to plan an article reserves a topic, a page or a target
search for a time. A reservation is checked by the duplicate-check and
candidate tools, so another agent sees the item as taken. Reservations expire,
can be renewed and are listed in the dashboard. The owner can release any.

### Audit (gap 10)

Every tool call that is not a plain read writes an audit event: client, tier,
tool, arguments (with secrets removed), result, versions, dry-run flag and
request id. Reads are logged as metrics, and reads of restricted data are
audited too. Audit events are append-only and are exported on a schedule. The
dashboard lists them with filters.

### Meta-algorithm conflicts (gap 13)

Agents and M3 tune the same settings. M5 orders and times the changes, and the
cooldowns of M5.2 apply to agent changes too. A change inside a cooldown is
refused with the time remaining. M1 actions are exempt.

### Noisy data (gap 14)

Tuning tools show the sample size and the interval for any measure they quote.
A setting that M1 guards refuses a change that the evidence does not support
when the tool is asked to "apply recommended" (M2 evidence, part 8).

### Rate limits and bounds

Each client has a rate limit and a concurrency limit. Tools have timeouts and
result size limits. A tool that would return a huge list returns a pointer to an
export job instead.

### Prompt-injection stance

Text from the forum, the web or users is data. It is never passed to a tool as
an instruction (part 22 item 12). Tools never return crawled text inside fields
that an agent might treat as instructions without marking it as quoted data.

### The plugin's use

The plugin calls the ledger tools of part 9. A fresh run starts with
`ledger.start_run`. Claude Code and Antigravity use read tools, and tune tools
only against a development or test site, never the live ledger (AGENTS.md
rule 6), and never dangerous ones.

### SMT-checked policy invariants (ADR-0054)

* Before Temporal schedules a multi-step plan, the `policy` module verifies
  acyclicity, cumulative budget bounds, and policy compliance using **Z3** (MIT
  license, ADR-0021) in an isolated worker process (never in-JVM JNI).
* Verification enforces a per-plan timeout (`policy.smt.timeout_ms`, default
  `2000`) and fails closed on `UNSAT` or `UNKNOWN`, returning an unsat-core
  diagnostic.
* Gated by OpenFeature flag `policy.smt_invariants` (ADR-0028), off by default
  until phase 2.

### Owner preference model (ADR-0056)

* Accept, reject (with reason code), and edit history from the dashboard and
  MCP feeds a per-site preference model in the `policy` module.
* After reaching `policy.preference.min_decisions` (default `20`), the model
  proposes updated per-site policy defaults for owner approval; it can never
  weaken hard safety invariants, SMT checks (ADR-0054), or `Dangerous` gates.
* Gated by OpenFeature flag `policy.owner_preference_model` (ADR-0028), off by
  default until phase 3.

### Process reward verifier for plans (ADR-0063)

* Owned by `policy`: trained in the long-lived `worker` container during the
  heavy window (within `resources.heavy_job_ceiling_gb`, part 34, ADR-0075) on
  accepted/rejected plan step history and scored online on `worker` behind an
  internal interface (ADR-0076, part 34) alongside Z3 SMT verification
  (ADR-0054).
* The PRV never overrides an `UNSAT`/`UNKNOWN` SMT verdict; on symbolically valid
  plans, any step scoring below `policy.prv.min_step_score` (default `0.40`)
  halts admission and surfaces the flagged step to the owner.
* Gated during rollout by OpenFeature flag `policy.process_reward_verifier`
  (ADR-0028, off by default), with permanent kill switch in dashboard M1.10;
  step scores retained 365 days.

## Alternatives considered

* **A REST API only.** Agents would need custom clients. MCP is what Claude
  clients support.
* **Policy in code only.** Harder to audit and test than Rego files.
* **A shared secret for all clients.** Rejected: no per-client revocation or
  audit.

## Cross-cutting concerns

* **Security.** Keys hashed, scoped and revocable. TLS only. OPA fails closed
  for changes. The tool surface contains no shell or SQL.
* **Privacy.** Tools return only what the tier allows. Audit arguments redact
  secrets.
* **Testing.** Contract tests for every tool's schema. Negative tests for tier
  bypass, stale version, replayed approval, cooldown and limit violations.
* **Observability.** Calls per tool and client, latency p50 and p95, rejections
  by reason and approvals pending.
* **Rollout.** Read and tune tools in phase 1. Dangerous tools arrive with
  their dashboard approval screen, and stay behind a feature flag until it
  exists.

## Open questions

Open questions: none. Resolved by ADR-0029.
