# ADR-0094: Maximum autonomy self-healing, prompt-injection barrier, and Async Approval Inbox

Status: Accepted (amended in part by ADR-0097: Approval Inbox STALE/SUPERSEDED/FAILED states and server-bound persistent MCP taint)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the expansion and hardening plan on
2026-12-03 after the design interview. Drafted by an agent.

## Context

ADR-0068 required owner dashboard approval before self-healing playbooks could
restart containers or mutate state, and Part 11 placed `reembed.start`,
embedding-space `models.set_active`, and `models.delete` behind a 15-minute
dashboard approval timeout (`mcp.approval.expiry_minutes`). Meanwhile, Gap 182
(#86) highlighted the indirect prompt-injection risk when an AI agent reads
untrusted public forum text and calls mutating MCP tools in the same session,
and Gap 196 (#100) noted that a 15-minute approval timeout expires whenever the
single owner is away from the desk.

## Decision

This ADR amends ADR-0068, Part 11, Part 12, Part 13, Part 23, and Part 27:

1. **Maximum autonomy for self-healing and live agent supervision.**
   * Automatic self-healing playbooks in `operations` execute autonomously (with
     circuit breakers, backoff, mandatory `ADR-0054` SMT policy invariant
     verification, `M1` guardrails, full `audit_log` entries, and the owner-only
     `M1.10` emergency kill switch remaining permanently active) for crashed
     worker restarts, stuck lease-lock recovery, Temporal workflow auto-resume,
     OpenSearch read-only recovery after disk cleanup, automatic rollback of
     regressed config/weight tweaks, `reembed.start` (respecting Part 34
     memory/window locks), `models.set_active` (including embedding-space swaps,
     which trigger vector-versioned blue/green re-embedding while retaining the
     prior generation for instant rollback), and `models.delete` (pruning
     unpinned inactive weight files while preserving the last known good model
     and checksum for rollback).
   * Live Claude/Gemini supervision sessions connected over MCP (`Tune` tier)
     may inspect all telemetry, tune all bounded settings/weights, and invoke
     `reembed.start`, `models.set_active`, `models.delete`, and
     `observability.remediate.run` automatically, subject to OPA policy,
     `ADR-0054` SMT checks, `M1` hard bounds, idempotency keys, version checks,
     and automatic rollback.
2. **Remaining human approval wall + Async Approval Inbox (Gap 196 (#100)).**
   * Explicit owner dashboard approval remains mandatory **only** for:
     `data.purge`, destructive `restore.start`, and owner-only security/key/site
     configuration changes (and publishing articles or accepting forum links
     remains permanently owner-only under ADR-0006 and Part 10).
   * Replace the 15-minute expiry (`mcp.approval.expiry_minutes`) with a durable
     **Async Approval Inbox** in the dashboard (`mcp.approval.inbox_expiry_hours`,
     default `72` hours, bounded in Part 27). Each pending approval is bound to
     the exact `request_hash` and re-validates state freshness (version and
     staleness check) when the owner clicks Approve hours later.
3. **Clean-session indirect prompt-injection barrier (Gap 182 (#86)).**
   * Every MCP read tool that returns raw untrusted external or forum body
     content (such as `search.hybrid`, raw post readers, or unaggregated text
     extracts) sets a server-side `untrusted_text_read` taint flag on that agent
     session.
   * `Redactor`-sanitized `observability.*` diagnostic tools (`ADR-0093`:
     `observability.logs.search`, `traces.get`, `metrics.query`,
     `incidents.diagnose`, `profile.jfr_summary`, `slo.status`,
     `methods.telemetry`) strip raw forum body text and payloads via Part 30's
     allowlist `Redactor` and therefore do **not** set `untrusted_text_read`,
     allowing live agents to diagnose and call `observability.remediate.run`
     directly.
   * A tainted session may continue calling all Read/Inspect tools and all
     dry-run preview tools (`settings.preview`, `dry_run=true`), but any
     state-changing `Tune` or remediation call (`settings.set`, `reembed.start`,
     `models.set_active`, `models.delete`, `observability.remediate.run`) is
     refused with a typed error (`DomainError.PolicyDenied` /
     `TAINTED_SESSION_MUTATION_BLOCKED`) unless issued from a clean
     (non-tainted) session or accompanied by an explicit owner confirmation
     token issued via the Async Approval Inbox (bound to exact `request_hash`,
     `session_id`, and `mcp.approval.inbox_expiry_hours` with staleness check
     on execution).

## Alternatives considered

* **Keep dashboard approval on worker restarts, re-embeds, and model cleanup:**
  Rejected by the owner in favor of maximum autonomous recovery and tuning.
* **Allow tainted sessions to mutate settings directly:** Rejected; leaves an
  indirect prompt-injection path from public forum posts into live tuning.

## Consequences

* Meanders self-heals, auto-resumes, tunes, swaps/re-embeds models, and prunes
  stale models without waiting for human clicks (while keeping `ADR-0054` SMT
  checks and `M1.10` kill switch intact), destructive purges/restores/keys wait
  safely in an Async Approval Inbox, and public forum text can never hijack live
  agent tuning.
