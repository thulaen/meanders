# Configuration registry

Status: Approved by the owner on 2026-12-03 (ADR-0074)
Part: 27 of the Meanders specification
Related: [part 3](03-architecture.md), [part 4](04-infrastructure.md),
[part 14](14-reliability-and-operations.md), [part 15](15-quality-gates.md),
[part 17](17-process-and-documentation.md),
[part 22](22-operations-and-reliability.md),
[part 23](23-aegis-and-quality-loop.md),
[part 25](25-module-topology-and-drift-control.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0076](../adr/0076-single-balanced-profile-and-budget-decisions.md),
[ADR-0079](../adr/0079-staged-weekend-suites-on-the-dell.md),
[ADR-0080](../adr/0080-weekend-run-window-on-demand-stages-and-priority.md)

## Purpose

This part is the single index of every operational setting and every
specification single-source-of-truth (SSOT) owner (ADR-0074). It collects all
settings owned across the specification into one registry with their owner part,
default, allowed range, unit, who can change them, and restart behavior. It
also defines the SSOT owner table and specifies readiness rule R14 (without
implementing it in hooks).

## Rules

* **Single owner.** Every setting, constraint, budget, schema, state machine,
  and error code has exactly one owning part or ADR listed in the tables below
  (ADR-0074).
* **Cite, never restate.** Non-owning parts cite the owner part or requirement
  ID and setting name, and never restate the numeric value or table. Memory
  numbers live only in part 34.
* **Startup validation.** The `settings` module validates every setting against
  its allowed range on startup. A value outside the allowed range fails startup
  immediately with a typed configuration error naming the setting, the value,
  and the allowed range.
* **Change authority.** Settings marked `Owner (ADR)` require an accepted ADR
  before their default or range changes. Settings marked `Owner` can be changed
  by the owner in the dashboard or environment file. Settings marked `Operator`
  can be changed by the owner or an authorized MCP tool call within the allowed
  range.
* **Restart behavior.** A setting marked `Restart: Yes` is read at process
  start and requires a service restart (or Compose recreate) to take effect. A
  setting marked `Restart: No` reloads dynamically through the `settings`
  module and emits a configuration-change audit event.

## Configuration registry

| Setting | Owner part | Default | Allowed range | Unit | Who can change | Restart |
|---|---|---|---|---|---|---|
| `resources.cap_gb` | 34 | 13.0 | 8.0 to 64.0 | GB | Owner (ADR) | Yes |
| `resources.proof_headroom_gb` | 34 | 0.25 | 0.25 to 2.0 | GB | Owner (ADR) | Yes |
| `resources.day_job_ceiling_gb` | 34 | 1.5 | 0.5 to 4.0 | GB | Owner (ADR) | Yes |
| `resources.heavy_job_ceiling_gb` | 34 | 3.0 | 1.5 to 8.0 | GB | Owner (ADR) | Yes |
| `resources.test_stage_ceiling_gb` | 34 | 2.4 | 1.0 to 6.0 | GB | Owner (ADR) | Yes |
| `scheduler.admission_headroom_pct` | 34 | 10 | 5 to 25 | percent | Owner | No |
| `events.completed_retention_days` | 25 | 30 | 7 to 90 | days | Owner | No |
| `events.resubmit_after_seconds` | 25 | 60 | 15 to 600 | seconds | Operator | No |
| `lifecycle.shutdown_timeout_seconds` | 25 | 30 | 10 to 120 | seconds | Owner | Yes |
| `idempotency.record_retention_days` | 26 | 30 | 7 to 90 | days | Owner | No |
| `lease.claim_batch` | 26 | 1 | 1 to 10 | rows | Operator | No |
| `lease.duration_seconds` | 26 | 60 | 30 to 300 | seconds | Operator | No |
| `lease.heartbeat_seconds` | 26 | 20 | 5 to 100 | seconds | Operator | No |
| `pagination.default_size` | 26 | 100 | 10 to 250 | rows | Operator | No |
| `pagination.max_size` | 26 | 1000 | 100 to 5000 | rows | Owner | No |
| `weekend.window_end` | 23 | Sunday 23:59 | Saturday 22:00 to Monday 04:00 | local wall time | Owner | No |
| `aegis.episodic.retention_days` | 23 | 365 | 30 to 730 | days | Owner | No |
| `aegis.healing.audit_retention_days` | 23 | 365 | 90 to 730 | days | Owner | No |
| `gates.mutation.min_score` | 15 | 100 | 80 to 100 | percent | Owner (ADR) | No |
| `reliability.degradation.thresholds_pct` | 14 | `[75, 82, 88, 93]` | four ascending integers in 50 to 98 | percent | Owner | No |
| `metrics.retention_days` | 4 | 30 | 7 to 90 | days | Owner | Yes |
| `metrics.retention_size_gb` | 4 | 2 | 1 to 10 | GB | Owner | Yes |
| `logs.retention_days` | 14 | 14 | 7 to 90 | days | Owner | No |
| `traces.sampling_rate_pct` | 14 | 10 | 1 to 100 | percent | Operator | No |
| `temporal.closed_workflow_retention_days` | 3 | 14 | 7 to 60 | days | Owner | Yes |
| `checkpoint.retention_days` | 14 | 30 | 7 to 90 | days | Owner | No |
| `checkpoint.hysteresis_minutes` | 14 | 10 | 2 to 60 | minutes | Operator | No |
| `aegis.lessons_cache.ttl_minutes` | 14 | 15 | 1 to 60 | minutes | Operator | No |

Cross-field invariants validated at startup:

* `lease.heartbeat_seconds` must be strictly less than `lease.duration_seconds`
  divided by 2.
* `pagination.default_size` must be less than or equal to
  `pagination.max_size`.
* For `resources.*`, the arithmetic proof of part 34 (`L + J + H <= C`) must
  hold for every profile state.

## Single source of truth owner table

| Constraint or domain | Owning part | Citing parts |
|---|---|---|
| Memory limits, ceilings, headroom, and profile proof | 34 | 3, 4, 14, 15, 22, 23, 27, 29, 30, 31, 33 |
| Base package, module map, allowed dependencies, and event outbox rules | 25 | 3, 26, 27, 32, 33 |
| Idempotency path matrix, queue scope, locking forms, state machines, and pagination | 26 | 3, 22, 25, 27, 28, 31 |
| Configuration registry, ranges, and R14 specification | 27 | 3, 4, 14, 15, 17, 22, 23, 25, 26, 34 |
| Integration failure modes and pathological edge cases | 28 | 14, 22, 26, 30, 31 |
| Test pyramid, BDD scenarios, mutation/fuzz targets, and weekend stage mapping | 29 | 15, 23, 24, 32, 33 |
| Log fields, metric names, trace spans, probes, JFR, and alert thresholds | 30 | 14, 23, 28, 31 |
| Operational runbooks and Compose host move procedure | 31 | 4, 14, 22, 28, 30 |
| Evolution policy: migrations, index aliases, model registry, upcasters, API versions, flags, golden suite | 32 | 3, 8, 16, 22, 25, 29 |
| Build phase order, stack version table, walking skeleton, and maintenance calendar | 33 | 3, 4, 15, 16, 23, 25, 34 |
| Quality gate tiers, anti-cheating rules, and mutation score bar | 15 | 16, 17, 23, 24, 27, 29 |
| Readiness rules R1 to R13, Aegis lifecycle, and weekend run window | 23 | 15, 17, 27, 29, 34 |
| Trunk rules, mandatory reviews, and documentation standard | 17 | 15, 20, 23, 27 |
| Ledger planning rules and thresholds | 9 | 7, 11, 27 |
| Retry classes, derivation key, fencing token, and degradation ladder | 22 | 3, 14, 25, 26, 28 |

## Readiness rule R14 specification

Readiness rule R14 is a whole-tree rule (planned for `tools/hooks/readiness/`
under ADR-0074; not implemented by this part). When implemented, R14 enforces
two checks across `docs/spec/*.md` and `docs/traceability/*.md`:

1. **No restated value.** If a file other than the owning part (and other than
   the Configuration registry table in part 27) writes a backticked setting name
   from the registry followed within the same sentence or table cell by a
   numeric literal with a unit or an explicit default value, R14 fails with
   `readiness: R14 <file>:<line> <setting> value restated outside owner part <N>`.
2. **No unowned setting.** If any spec file introduces a backticked setting
   name matching `^[a-z][a-z0-9_]*\.[a-z][a-z0-9_.]*$` next to the word
   `default` (using the same token grammar as R12) and that setting does not
   appear in the Configuration registry table of part 27, R14 fails with
   `readiness: R14 <file>:<line> <setting> is not registered in part 27`.

Exemptions for R14:
* Code blocks, example JSON/YAML payloads, and test case inputs that pass a
  deliberately out-of-range test value.
* The Configuration registry table in part 27 itself (which indexes defaults
  owned by each part).
* Historical ADRs under `docs/adr/` (ADR-0074 item 5).

## Test cases

1. Load a valid configuration with all defaults from the registry, expect
   startup validation to pass (REQ-27-001, REQ-27-002).
2. Set `lease.claim_batch` to `0` (below range `1 to 10`), expect startup to
   fail with a typed configuration error naming `lease.claim_batch` (REQ-27-002).
3. Set `lease.heartbeat_seconds` to `35` while `lease.duration_seconds` is
   `60`, expect startup to fail the cross-field invariant (REQ-27-003).
4. Set `pagination.default_size` to `1500` while `pagination.max_size` is
   `1000`, expect startup to fail the cross-field invariant (REQ-27-003).
5. Change a `Restart: No` setting (`events.resubmit_after_seconds`) within its
   allowed range through the `settings` module, expect the new value to apply
   without restart and an audit event to be recorded (REQ-27-004).
6. Attempt to change a `Restart: Yes` setting (`lifecycle.shutdown_timeout_seconds`)
   at runtime, expect the `settings` module to reject live application and
   mark a restart required (REQ-27-004).
7. Attempt to change an `Owner (ADR)` setting (`resources.cap_gb`) from an
   operator MCP tool, expect rejection with an authorization error (REQ-27-004).
8. Run the R14 checker against a fixture where part 14 writes
   `` `events.completed_retention_days` (default 30 days) ``, expect R14 to
   fail naming part 25 as owner (REQ-27-006).
9. Run the R14 checker against a fixture where part 28 introduces
   `` `sync.new_unregistered_flag` (default 5) `` without adding it to part 27,
   expect R14 to fail as unowned (REQ-27-006).
10. Run the R14 checker against a fixture where part 14 cites
    `` `events.completed_retention_days` (part 25) `` with no restated value,
    expect R14 to pass (REQ-27-005, REQ-27-006).

## Edge cases

* A setting is removed or renamed: the old row is marked deprecated for one
  release (ADR-0077) before removal, and startup logs a warning if the old key
  is still present in the environment file.
* Two parts claim ownership of the same setting: R14 and the documentation
  review reject the commit until one owner is chosen.
* A `reliability.degradation.thresholds_pct` value is supplied out of ascending
  order (for example `[82, 75, 88, 93]`): startup validation fails with a typed
  configuration error.
* An environment variable overrides a database setting: precedence is
  environment file for `Restart: Yes` settings and database `settings` table
  for `Restart: No` settings; a conflict logs a warning at startup.

## Module contract

Owned by the `settings` module (`org.meanders.settings`). The `settings` module
exposes typed configuration records in `org.meanders.settings.api` and enforces
all range and cross-field invariants on startup and on dynamic update.

## Open questions

None. All defaults match their owning parts and accepted ADRs (ADR-0074 through
ADR-0080).
