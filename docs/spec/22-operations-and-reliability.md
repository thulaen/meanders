# Operations and reliability additions

Status: Approved by the owner on 2026-12-06 (ADR-0024, ADR-0029, ADR-0091, ADR-0103, ADR-0107)
Part: 22 of the Meanders specification
Related: [ADR-0024](../adr/0024-ideas-from-the-retired-design-pack.md),
[ADR-0004](../adr/0004-pull-based-forum-sync.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
[ADR-0023](../adr/0023-docker-compose-deployment.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md),
[handoff brief](../handoff-brief.md)

## Context

Some ideas below extend things the brief already names: server-sent events and copy-diagnostics in the dashboard (brief, technology and design sections) and leased, idempotent jobs (brief, scale-out rules). For those, this part adds only the missing detail: event replay, allowlist redaction, derivation keys and fencing.

The brief already fixes the stack: Temporal for workflows, Spring Batch for
chunked work, the Spring Modulith event publication registry as the outbox,
Kafka, PostgreSQL with row-level security, OpenSearch, pgBackRest backups and
Resilience4j fault injection. This part adds 12 ideas, or extensions of ideas, that the brief doesn't fully cover. Each one names the Meanders part that must absorb it.

All settings below are starting values. They are proposals until measured
(ADR-0017 applies the same rule to method weights), and none is hardcoded
(rule 8): each lives in settings with a default, a floor and a ceiling indexed
in [part 27](27-configuration-registry.md) (ADR-0074). Memory limits live only
in [part 34](34-operating-profile-and-resource-budget.md).

## Goals and non-goals

Goals:

* Close reliability, incident, statistics and security gaps with concrete
  Java designs.
* Reuse Temporal, Spring Modulith and Spring Security. Add no second job
  engine.

Non-goals:

* A general job table that replaces Temporal. Temporal owns durable multi-step
  execution. A lease table with `SKIP LOCKED` exists only for claimable worker
  units (ADR-0075, part 26).
* Any Python, Django, Airflow, Optuna, Redis or Forgejo component (host-only
  standalone AWS CLI v2 exception in `ADR-0107`; Angular `22.3.2` adopted for
  the dashboard in `ADR-0103`).
* Any change to the brief's trunk rules (rule 2).

## Design

### 1. Semantic idempotency keys (home: parts 3 and 8)

A derived output (an embedding, a feature row, a score) is keyed by a
`DerivationKey` record: the kind, the source id, the source revision, the
pipeline version, the model version, a digest of the settings that shaped it,
and the scope epoch. A job never reuses a result only because the source id
matches.

* Java: a `record DerivationKey(...)` with a canonical string form and a
  SHA-256 digest. Each output table has a unique constraint on the digest.
* A new model or settings digest creates a new target. Old output stays until
  the new output is complete, then is superseded, never deleted at once.
* Temporal workflow ids are derived from the key (with an `episode_id` suffix
  for owner-triggered retry episodes), using
  `WorkflowIdReusePolicy.ALLOW_DUPLICATE_FAILED_ONLY` (Gap 250 / ADR-0097) so
  a running workflow blocks duplicates while failed/terminated workflows and
  new retry episodes can restart cleanly without waiting out
  `temporal.closed_workflow_retention_days` (PostgreSQL `DerivationKey`
  uniqueness enforces output idempotency).

Tests: same key twice gives one row; a changed settings digest gives a new
row; a replayed Kafka event doesn't create a second output.

### 2. Fencing on promotion (home: part 3)

A worker that lost its Temporal activity lease must not overwrite newer
output. Every write that promotes an output to "current" uses compare-and-set
on a monotonic `revision` column, with the expected revision taken from the
activity input.

* Java: a repository method `promote(key, expectedRevision, output)` that
  returns `PromotionResult.APPLIED`, `STALE` or `SUPERSEDED`. `STALE` is
  logged and dropped; it is not an error.
* Never mark an attempt complete before its output commits.

Tests: two workers race; the late one gets `STALE`; one output is committed.

### 3. Retry classes, dead letters and retry episodes (home: parts 3 and 14)

Errors carry a `FailureClass`: transient network, source gone, permission or
authentication, invalid input, policy mismatch, resource exhaustion, internal
defect, unknown.

* Only transient and resource-exhaustion classes retry automatically. The rest
  stop and open an incident (idea 5).
* Default budget: `retry.max_attempts` 5, `retry.delays_seconds` 5, 15, 45 and 120, `retry.jitter_pct` up to
  20 percent. The budget is one setting per job class. Retries don't multiply
  across layers: Temporal's retry policy is the only retry layer for
  activities, and Resilience4j retries are disabled for those calls.
* An exhausted job is terminal for its retry episode and goes to a visible
  dead-letter list with the final error and every attempt.
* The owner can start a new episode from the dashboard. It gets a new
  identity, a fresh budget and a link to the original failure. History is
  never overwritten.
* A `BLOCKED` state names the missing prerequisite (for example expired
  Google authorization) and an escalation deadline. A blocked job is not
  terminal.

Tests: each failure class maps to the right behavior; an exhausted job never
returns to ready by itself; a new episode keeps the old record.

### 4. Fair scheduling with positive floors (home: part 4)

The brief's resource scheduler keeps heavy-window jobs, tests and builds from
overlapping. Add class shares so live work can't starve slow work.

* Classes and starting shares of worker time (settings `scheduler.share.live_sync_pct`, `scheduler.share.interactive_pct`, `scheduler.share.backfill_pct`, `scheduler.share.training_pct` and `scheduler.share.maintenance_pct`, in this order): live sync and invalidation 35
  percent, interactive dashboard and MCP computation 25 percent, history
  backfill 15 percent, search-model training and evaluation 15 percent,
  maintenance and reconciliation 10 percent. The owner accepted these five
  shares as starting values (ADR-0029). Measurement changes them inside their
  floors and ceilings.
* Deficit round-robin over eligible classes. Unused share is lent to others
  and returned at the next cycle. Every share has a positive floor, so no
  class is ever at zero.
* Aging raises a waiting job's urgency before it passes its class threshold.
  The boost is capped, so resubmitted work can't grow an unbounded score.
* Java: a `FairScheduler` bean that sets per-class worker concurrency and task-queue rate limits. It reads container memory use (ADR-0023) and works with the brief's resource scheduler, not beside it.
  Each class has its own task queue. A Micrometer gauge reports oldest
  eligible age per class.
* Long native model calls run in their own containers (ADR-0023) with
  deadlines, because Java can't safely cancel native code.

Tests: sustained live load plus backfill, and both make progress within the
tested age bound; an invalidation storm shows degraded readiness instead of
silently starving the floors.

### 5. Incidents with stable grouping (home: part 14)

Failures group into incidents with a stable key made of an error code, the
component, a normalized fault location and a cause class. IDs and timestamps
are never part of the key.

* Each incident keeps first and last seen, a count, affected sources and jobs,
  the release, the trace id and a repair status: `FIXED`, `QUIET`,
  `ACKNOWLEDGED` or `OPEN`. Acknowledging never repairs anything.
* Every incident page answers: what happened, the impact, what is known, what
  is unknown, what the system already tried, what the owner can safely do and
  what needs a code fix. Remediation text comes from a versioned runbook
  stored in the repository, not from a guess.
* An unknown cause is labeled unknown.
* Java: an `IncidentKey` record owned by the `observability` module (part 25,
  part 28, ADR-0088) with a Spring Modulith event listener on failure events.

Tests: two similar permission and revision errors stay separate; repeated
occurrences join one incident; a repaired incident that returns is reopened.

### 6. Redacted diagnostic bundle for agents (home: parts 12 and 14)

A "Copy diagnostics" button builds a text and JSON bundle for an agent such as
Claude Code: error code, environment versions, reproducible steps, related
trace ids and settings digests. It never includes tokens, private forum
content or signed payloads. The owner sees a preview before sharing.

* Java: a `Redactor` that works on an allowlist of safe fields, not a
  denylist. Seeded secrets in tests must never appear in the output.

### 7. Dashboard live updates and the console rules (home: part 12)

* Live progress uses server-sent events through Spring MVC `SseEmitter`. Each
  event has a monotonic id. The server sends heartbeats and keeps a bounded
  replay buffer. It honors `Last-Event-ID`. If the buffer has expired, the
  client is told to fetch a fresh snapshot. A lost connection is shown as
  lost, never as a success.
* Unknown, pending, partial, failed and healthy are distinct states. A missing
  sample is shown as unknown, not zero. Every statistic names its unit,
  denominator, range and freshness.
* Repairs are typed operations with permission, preconditions, an idempotency
  key, progress, postconditions and an audit entry. There is no shell, SQL or
  script box. A repair keeps running if the browser disconnects, and it is
  complete only when its postconditions pass.
* Metrics never use source ids, tokens or error text as labels, to keep
  cardinality bounded.
* Acceptance journeys run with browser controls only: find a failed job,
  retry it once, copy diagnostics, find the slow stage, verify a backup, roll
  back a bad profile. A journey that ends with "run this command" fails.

### 8. Honest capacity forecasts (home: parts 4 and 14)

Throughput is measured in weighted work units, not job counts, with p50, p95
and p99 service times. The estimated drain time is remaining work divided by
spare capacity. When arrivals reach or pass capacity, the dashboard shows "No
finite drain estimate at current capacity," names the limiting resource and
recommends a measured change. It never shows an invented countdown.

Candidate generation is bounded. Comparing every page with every other page
is quadratic, so near-duplicate and link candidates come from bounded
neighbor search in OpenSearch, and the report states the coverage reached.

### 9. Index generations and contiguous watermarks (home: parts 5 and 14)

OpenSearch text and metadata are a projection that can be rebuilt from PostgreSQL. Vectors live only in OpenSearch (ADR-0009), so a new generation either copies vectors from the old generation or re-embeds, using a stored vector version. Part 4 and part 14 budget that time and disk. Rebuilds create a new index generation, validate counts and
revisions, then switch a read alias atomically. The previous generation stays
until rollback is no longer needed. Writes carry a generation and are
idempotent. A write for a stale generation is rejected.

Event and indexing watermarks advance only over a contiguous, fully
acknowledged range. The maximum seen id is never proof that earlier
transactions finished. A periodic reconciliation (a Temporal schedule)
compares the authoritative revisions with the index, finds missed deletions
and permission changes, and repairs them. This supplements the pull-based
sync of ADR-0004 and the outbox in the Modulith registry.

Tests: kill the process between commit and index write; replay yields one
correct document; a deleted source disappears after reconciliation.

### 10. Binding a suggestion to what was checked (home: part 10)

A signed suggestion batch to the XenForo add-on carries the post revision and
a SHA-256 of the exact text the link was chosen for. The add-on re-reads the
post before placing the link. A changed hash means the suggestion is stale and
is refused with a stable code, never applied. Any edit to the anchor, the
target page or the post invalidates the old approval. Signing uses an Ed25519 key
(part 18 row R, ADR-0029) from encrypted settings, with a short expiry and a nonce
to stop replay.

Tests: a one-character edit, a swapped target, a changed anchor, an expired
batch and a replayed batch are all rejected.

### 11. Statistics for the autotuner and shadow comparison (home: part 8)

This adds rigor to ADR-0020's fully automatic autotuner. It doesn't add an
approval gate.

* A tolerance for "no worse" is valid only if it exceeds the champion's
  variability against itself. Run the current model against itself over at
  least 30 seeds and use the ninety-ninth percentile of the paired difference as the
  floor for that metric.
* If a labeled set is too small to detect the tolerance with 80 percent power,
  the autotuner's no-worse check reports the result and records the
  shortfall, but does not block. This and the first-baseline case in part 8 are the only cases where it does not
  block. The release gates (part 15, part 16, ADR-0003) stay hard in every
  case, so a weight set that fails a release gate is never published
  (part 21). Part 8 uses the same wording.
* Confidence intervals use a paired bootstrap, stratified by topic group so
  pages from one topic aren't treated as independent. Use Holm correction
  across the protected metrics.
* "Same quality" requires the interval to sit inside the tolerance (an
  equivalence test). No significant difference alone does not prove parity.
* Pareto selection among candidates with a fixed tie-break order. The rule is
  versioned, so changing it is a policy change, not a tuning act.
* A holdout exposure counter in PostgreSQL counts every look at the holdout,
  including failed ones, and survives renames.
* A cooldown limits promotions to one per day. A safety rollback is exempt.
* Meanders doesn't serve live ranking traffic, so no traffic canary applies.
  The shadow comparison in part 8 takes its place.
* Java: Apache Commons Statistics and Numbers for statistical distributions and
  hypothesis tests and Hipparchus strictly for linear algebra and numerical
  optimization (ADR-0036, Gap 237 / ADR-0097). Library choice is subject to
  ADR-0021.

### 12. Threat model rows and a no-socket rule (home: part 13)

Seed part 13 with these threats and negative tests:

| Threat | Control | Negative test |
|---|---|---|
| Forum or web text carries instructions | Treat all crawled and user text as data. Crawled text is never passed to a tool as an instruction. MCP mutation tools stay behind permission tiers and owner approval for dangerous actions (part 11) | Planted instruction text changes nothing |
| SSRF through the crawler | Fixed origin allowlist, no private or loopback addresses, safe redirect handling | Loopback, private range and redirect injection rejected |
| Replay or spoof of a webhook or suggestion | Authentication, body limit, nonce, timestamp window, re-read of committed state | Duplicate and spoofed requests change nothing (webhooks apply only if a relay is approved, ADR-0004) |
| Row-level security bypass | Non-owner roles, no superuser, server-derived scope bound per transaction | Missing scope fails closed, including pooled connections |
| Stale worker overwrite | Fencing (idea 2) | Late worker can't replace a newer result |
| Diagnostic leak | Allowlist redaction (idea 6) | Seeded secret absent from logs and bundle |
| Resource exhaustion | Bounded sizes, fair queues, deadlines | Huge input and retry storm stay bounded |
| Container escape through the CI runner | Never mount the Docker socket into a container that runs untrusted code | Runner has no socket |

The last row answers the CI-runner question in ADR-0023, and the owner accepted
the answer (ADR-0029). It is binding for part 4: tests run in a separate
rootless or isolated Docker daemon, never by mounting the host socket into a
container that runs untrusted code.

Also for part 13: password and multi-factor recovery for the single owner
account use time-limited single-use reset links, answers that don't reveal
whether an account exists, rate limits and audit. A reset never removes
multi-factor authentication. A recovery path must still work when the main
application is down, and it never grants unauthenticated administration. The
independent route is a set of recovery codes that the owner stores offline
(accepted in ADR-0029). Part 13 specifies the codes next to its command on the Dell
that needs SSH access and the age key (see the cross-part list). Each code works once.

## Ideas left out

| Idea | Reason |
|---|---|
| A general PostgreSQL job table with `SKIP LOCKED` polling | Temporal and Spring Batch own multi-step work. Only the worker lease table of ADR-0075 exists |
| Airflow and Optuna | Python, banned (rule 4); Temporal and the autotuner cover the work |
| Kafka plus custom outbox | The Modulith event publication registry is the outbox |
| Django, Redis, Forgejo | Not in the brief's stack; each would add a service or a language (Angular `22.3.2` was later adopted for `frontend/` in `ADR-0103`) |
| Trusted merge admission with a separate verifier | Conflicts with trunk work (rule 2); hooks and the push check cover it |
| Traffic canary for rankings | Meanders serves no live ranking traffic |
| Complete-read receipts for a writing assistant | Meanders never writes articles (ADR-0006) |
| Article validation contract | Same reason; C9 already ports the rule checks |
| Writer-facing MCP tools | Part 11 defines Meanders' own tools |
| 224-method research registry | Replaced by the 700-method catalog (ADR-0017, amended by ADR-0091) |
| Competitor tracking | The owner removed it (ADR-0019) |
| Embedding and reranker model choice | Resolved by part 6 and ADR-0076 (`Qwen3-Embedding-0.6B` and `Qwen3-Reranker-0.6B`) |

## Alternatives considered

* Put these in each target part only. Rejected: the ideas cross several
  parts, and one reviewed document keeps the selection visible.
* Add a second job engine for dead letters. Rejected: Temporal already tracks
  attempts and history.

## Cross-cutting concerns

* **Privacy.** Nothing here names the owner's sites or hosts (ADR-0019).
* **Security.** Ideas 2, 6, 10 and 12 add controls. None adds a new secret
  store: keys come from encrypted settings.
* **Observability.** Ideas 5, 7 and 8 define incidents, live status and
  forecasts. Micrometer and OpenTelemetry carry the data.
* **Cost.** Fair scheduling and generations add small overhead and a second
  index copy during rebuilds. Part 4 budgets the disk space and [part 34](34-operating-profile-and-resource-budget.md)
  budgets RAM for re-embedding (part 32).

## Open questions

Open questions: none. Resolved by ADR-0029, which accepted the proposed answers
of this part:

1. **Share values.** The five starting shares are accepted as starting values
   that measurement will change (idea 4).
2. **Recovery path.** Offline recovery codes, stored by the owner, are the
   independent recovery route (idea 12, part 13).
3. **Rootless daemon.** A separate rootless Docker daemon for tests answers
   ADR-0023's CI-runner question (idea 12, part 4).
