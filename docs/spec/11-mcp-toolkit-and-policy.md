# MCP toolkit and policy

Status: Approved by the owner on 2026-12-03 (ADR-0008, ADR-0017, ADR-0054, ADR-0056, ADR-0063, ADR-0093, ADR-0094, ADR-0096)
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
  show their last use in the dashboard. Each client program (`claude-code`,
  `claude-desktop`, `gemini`, `antigravity`; Gap 258 / ADR-0097) has distinct
  hashed API keys (splitting Read keys from clean-only Tune keys so tainted
  sessions cannot self-mint clean Tune sessions under one key, Gap 248). Every
  MCP session receives a mandatory **server-issued opaque `Mcp-Session-Id`**
  (Streamable HTTP session header; calls missing a valid server session ID are
  rejected, removing any `"none"` fallback, Gap 248); optional `session_label`
  is recorded for human readability in `audit_log` only and never governs taint
  or security boundaries.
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
| Inspect | `settings.get`, `metrics.query`, `runs.list`, `health.status`, `graph.neighbors`, `search.hybrid`, `approvals.get`, `exports.read_chunk` | Read (`search.hybrid` and raw forum/untrusted readers set `untrusted_text_read`, ADR-0094, Gap 248, Gap 258) |
| Observability (ADR-0093) | `observability.logs.search`, `observability.traces.get`, `observability.metrics.query`, `observability.incidents.diagnose`, `observability.profile.jfr_summary`, `observability.slo.status`, `observability.methods.telemetry` | Read (`Redactor`-scrubbed; never sets `untrusted_text_read`) |
| Ledger | `ledger.start_run`, `ledger.get_candidates`, `ledger.check_duplicate`, `ledger.approve_plan`, `ledger.record_article` | Read, then Tune for writes of one's own reservation (backfill-completeness gate refuses/warns if sync < 100%, Gap 121 / #25) |
| Reservations | `reservation.acquire`, `reservation.release`, `reservation.list` | Tune |
| Tune & Remediate (ADR-0094) | `settings.preview`, `settings.set`, `settings.rollback`, `profile.apply`, `observability.remediate.run` | Tune (requires clean non-tainted session or Async Approval Inbox confirmation token; dry-run preview allowed in tainted sessions) |
| Models (ADR-0094) | `models.list`, `models.set_active`, `models.download`, `models.delete`, `reembed.start` | Tune (autonomous under `M1` guardrails, OPA, `ADR-0054` SMT check, memory/window locks, and preserved last-known-good rollback generation) |
| Dangerous (ADR-0094) | `settings.set` on owner-only security/key/site keys, `data.purge`, destructive `restore.start` | Owner approval via Async Approval Inbox (`mcp.approval.inbox_expiry_hours`) |
| Admin | Key management and the owner switch-off (`M1.10`), in the dashboard only | Owner only. Not exposed as MCP tools |

**Autonomous model swaps, re-embedding, and cleanup (ADR-0094).** Under
ADR-0094's Maximum Autonomy policy, `models.set_active` (including embedding-space
swaps that start a vector-versioned blue/green re-embedding job), `reembed.start`,
and `models.delete` (pruning unpinned inactive weights while retaining the last
known good model and checksum for rollback) execute in the `Tune` tier subject
to OPA policy, `ADR-0054` SMT invariants, `M1` guardrails, Part 34 memory/window
locks, clean-session prompt-injection checks, and full `audit_log` recording.

**Feature flag before the approval screen.** The remaining `Dangerous` tools
(`data.purge`, destructive `restore.start`, and owner-only security/key writes)
are registered only when the dashboard Async Approval Inbox screen exists. Until
then they sit behind a feature flag (ADR-0028), are hidden from the tool list
and are refused if called.

Every tool has a typed input and output schema, a description written for an
agent, and a documented error list. Tools return RFC 9457 problem details with
stable codes. Lists are paginated with a bounded size.

### Permission tiers (gap 11)

| Tier | Allows | Needs |
|---|---|---|
| Read | Inspect and search | A valid key |
| Tune | Change bounded settings/weights, reserve work, write ledger entries for one's own reservation (non-live ledger only for coding agents), run `models.set_active`/`models.delete`/`reembed.start` and `observability.remediate.run` (ADR-0094) | A key with the tune scope, passing OPA, `ADR-0054` SMT, `M1` bounds, and clean-session taint check |
| Dangerous | Actions that purge data (`data.purge`), perform destructive `restore.start`, or change owner-only security/key/site settings (ADR-0094) | The owner's approval in the dashboard Async Approval Inbox (`mcp.approval.inbox_expiry_hours`) for that exact request |
| Owner | Key management and switching an item off for safety (M1.10) | The owner's session, never an agent key |

**Async Approval Inbox (Gap 196 / #100, Gap 248 / ADR-0097, ADR-0094).** A
`Dangerous` call (or a tainted-session mutation requesting explicit
confirmation) returns `"pending approval"` with a request id stored in the
durable dashboard **Async Approval Inbox** (sealed Part 26 lifecycle: `PENDING`,
`APPROVED`, `REJECTED`, `EXPIRED`, `STALE`, `SUPERSEDED`, `FAILED`, `EXECUTED`).
The owner sees the exact request, its dry-run result, plain-English impact
summary, and limits in the dashboard whenever they next check in, and approves
or rejects. Approval is bound to the exact `request_hash`, re-verifies state
freshness (transitioning cleanly to `STALE` or `SUPERSEDED` on drift/override
or `FAILED` on execution error), and expires after
`mcp.approval.inbox_expiry_hours` (default 72 hours, replacing the legacy
15-minute timeout). For `Dangerous` calls, dashboard Approve executes the
action immediately server-side; for tainted-session confirmations, dashboard
Approve mints a single-use token bound to `(request_hash, client_key_id)`
readable across transport reconnects via `approvals.get`.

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

### Concurrent edits & operational advisory locks (gap 12, Gap 258 / ADR-0097)

Each setting and each profile has a version number. A write carries the version
it read. The server rejects a write with an old version using a conflict error
that includes the current value. Bulk changes use a profile version. The tool
returns the diff, so the agent can retry on purpose. In addition, when multiple
live agent sessions (for example Claude and Gemini simultaneously) invoke
operational mutations, short-lived server-side advisory locks serialize
concurrent `observability.remediate.run` per `incident_key`, model operations
per `model_role`, and multi-setting batches per `settings_profile`, returning a
typed conflict with lock holder/expiry rather than racing.

### Reservations (gap 12)

An agent that wants to plan an article reserves a topic, a page or a target
search for a time. A reservation is checked by the duplicate-check and
candidate tools, so another agent sees the item as taken. Reservations expire,
can be renewed and are listed in the dashboard. The owner can release any.

### Audit (gap 10)

Every tool call that is not a plain read writes an audit event: client,
`client_program`, `server_session_id`, `session_label`, `taint_state`,
`approval_request_id`, tier, tool, arguments (with secrets removed), result,
versions, dry-run flag and request id (part 30, Gap 258 / ADR-0097). Plain
reads are logged as metrics, and reads of restricted or taint-triggering data
are audited too. Audit events are append-only and are exported on a schedule.
The dashboard lists them with filters.

### Meta-algorithm conflicts (gap 13)

Agents and M3 tune the same settings. M5 orders and times the changes, and the
cooldowns of M5.2 apply to agent changes too. A change inside a cooldown is
refused with the time remaining. M1 actions are exempt.

### Noisy data (gap 14)

Tuning tools show the sample size and the interval for any measure they quote.
A setting that M1 guards refuses a change that the evidence does not support
when the tool is asked to "apply recommended" (M2 evidence, part 8).

### Rate limits and bounds (Gap 258 / ADR-0097)

Each client program has its own rate limit and concurrency limit. Tools enforce
timeouts, row pagination, and a strict byte payload cap
`mcp.response.max_bytes` (default `65536` bytes, part 27) alongside summary
filter parameters (`family`, `top_k`, `changed_only`) so querying 700 methods
or Loki logs never blows an agent's context window. A tool whose result exceeds
`mcp.response.max_bytes` returns a bounded summary plus an export-job cursor
readable remotely via `exports.read_chunk` (including over Windows `mcp-remote`).

### Prompt-injection stance & clean-session taint barrier (Gap 182 / #86, Gap 248 / ADR-0097, ADR-0094)

Text from the forum, the web or users is data. It is never passed to a tool as
an instruction (part 22 item 12). Tools never return crawled text inside fields
that an agent might treat as instructions without marking it as quoted data.
`Redactor` scrubs or structurally quarantines all non-body untrusted text
(forum usernames, thread/resource titles, BBCode attributes, and Search Console
query strings) inside `observability.*` diagnostic tools and quoted `ledger.*`
planning scopes (enforced with OPA field-type limits). Any MCP read tool
returning raw untrusted forum text (such as `search.hybrid`) persists a
server-side `untrusted_text_read` taint record keyed strictly on the
server-issued opaque `Mcp-Session-Id` inside PostgreSQL (`mcp` schema,
surviving `app` restarts and unbypassable by changing `session_label`). Split
Read vs clean-only Tune keys prevent tainted sessions from self-minting fresh
clean Tune sessions. A tainted session may continue calling Read/Inspect tools
and dry-run previews (`settings.preview`, `dry_run=true`), but ALL
state-changing `Tune` or remediation calls (`settings.set`,
`settings.rollback`, `profile.apply`, `reservation.acquire`,
`reservation.release`, `models.set_active`, `models.delete`, `reembed.start`,
`observability.remediate.run`) fail closed with typed error
`TAINTED_SESSION_MUTATION_BLOCKED` unless issued from a clean session or
accompanied by a single-use `(request_hash, client_key_id)` confirmation token
from the Async Approval Inbox (fetched via `approvals.get`). Every audited MCP
call (mutations, denials, and restricted or taint-triggering reads; plain reads
remain metrics-only per `Audit` above) logs indexed `client_program`,
`server_session_id`, `session_label`, `taint_state`, and `approval_request_id`
into `audit_log` (part 30, Gap 258).

### Deterministic plain-English translator for Z3 & statistics (Gap 198 / #102)

Every Z3 `UNSAT` / `UNKNOWN` unsat-core rejection (ADR-0054) and statistical
evidence denial (M2/M6–M20) passes through a deterministic plain-English message
catalog that formats the exact rule violated plus a concrete numeric example
before returning to MCP or the dashboard (AGENTS.md rule 13).

### The plugin's use & live supervision boundary (ADR-0094)

The plugin calls the ledger tools of part 9. A fresh run starts with
`ledger.start_run`. Coding agents (Claude Code and Antigravity) never edit the
live ledger or run the SEO autopilot (`AGENTS.md` rule 6) and use `ledger.*`
write tools only against a development or test site. Live Claude/Gemini
supervision sessions connected over MCP with a clean-session `Tune` key may
inspect all live telemetry and call bounded tuning, model management
(`models.set_active`, `models.delete`, `reembed.start`), and
`observability.remediate.run` tools on the live instance under OPA, `ADR-0054`
SMT, `M1` bounds, and automatic rollback (ADR-0094), while `Dangerous` tools
always require owner approval in the Async Approval Inbox.

### SMT-checked policy invariants (ADR-0054)

* Before Temporal schedules a multi-step plan, the `policy` module verifies
  acyclicity, cumulative budget bounds, and policy compliance using **Z3** (MIT
  license, ADR-0021) in an isolated worker process (never in-JVM JNI).
* Verification enforces a per-plan timeout (`policy.smt.timeout_ms`, default
  `2000`) and fails closed on `UNSAT` or `UNKNOWN`, returning an unsat-core
  diagnostic.
* Gated during development by OpenFeature flag `policy.smt_invariants`
  (ADR-0028, default off until graduating at Stage B3 exit per part 27 and
  ADR-0091).

### Owner preference model (ADR-0056)

* Accept, reject (with reason code), and edit history from the dashboard and
  MCP feeds a per-site preference model in the `policy` module.
* After reaching `policy.preference.min_decisions` (default `20`), the model
  proposes updated per-site policy defaults for owner approval; it can never
  weaken hard safety invariants, SMT checks (ADR-0054), or `Dangerous` gates.
* Gated during development by OpenFeature flag `policy.owner_preference_model`
  (ADR-0028, default off until graduating at Stage B3 exit per part 27 and
  ADR-0091).

### Process reward verifier for plans (ADR-0063)

* Owned by `policy`: trained in the long-lived `worker` container during the
  heavy window (within `resources.heavy_job_ceiling_gb`, part 34, ADR-0075) on
  accepted/rejected plan step history and scored online on `worker` behind an
  internal interface (ADR-0076, part 34) alongside Z3 SMT verification
  (ADR-0054).
* The PRV never overrides an `UNSAT`/`UNKNOWN` SMT verdict; on symbolically valid
  plans, any step scoring below `policy.prv.min_step_score` (default `0.40`)
  halts admission and surfaces the flagged step to the owner.
* Gated during development by OpenFeature flag `policy.process_reward_verifier`
  (ADR-0028, default off until graduating at Stage B3 exit per part 27 and
  ADR-0091), with permanent kill switch in dashboard M1.10; step scores
  retained 365 days.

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
* **Rollout.** Read, tune, and Agent Diagnostic MCP tools plus `Dangerous`
  tools and the Async Approval Inbox ship active in Release 1 (`Stage B4`,
  ADR-0089, ADR-0091, ADR-0093, ADR-0094); `Dangerous` tools stay hidden behind
  a development flag until the dashboard Async Approval Inbox screen exists.

## Open questions

Open questions: none. Resolved by ADR-0029.
