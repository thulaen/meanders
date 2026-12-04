# ADR-0096: Closing 136 real-world hardening gaps (Gaps 97–232) in Release 1

Status: Accepted (amended in part by ADR-0097: expanded Part 19 register to 261 gaps)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the expansion and hardening plan on
2026-12-03 after the design interview. Drafted by an agent.

## Context

A comprehensive end-to-end audit across all 34 specification parts, the 96
original gaps in Part 19 (`19-gap-traceability.md`), the method catalog, and
ADRs 0001–0090 identified **136 additional real-world gaps** — including 7
pre-coding contradictions (Gap 97 (#1) clean link-click tracking vs. URL query
params, Gap 98 (#2) Java UTF-16 vs. PHP UTF-8 byte offsets, Gap 136 (#40)
`llm-embed` 1k RAM cap vs. 8k late chunking, Gap 147 (#51) PostgreSQL `pg_wal`
disk-full spiral when `{BACKUP_HOST}` is offline, Gap 161 (#65) unmounted
`{DATA_ROOT}` filling the boot SSD, Gap 173 (#77) post-restore Dell <->
`{FORUM_ROOT}` split-brain, and Gap 207 (#111) missing TS/PHP budget wiring &
shell mutation harness). On 2026-12-03 the owner approved incorporating all 136
gaps into Release 1.

## Decision

1. **Extend Part 19 (`19-gap-traceability.md`) from 96 to 232 gaps (`Gaps
   97–232`).** Every one of the 136 new gaps is assigned a stable gap number
   (`97` = Hardening Gap #1 through `232` = Hardening Gap #136), mapped to its
   owning specification part(s) and method family file(s), backed by concrete
   test cases, edge cases, and traceability rows (`230 Covered`, `2 Withdrawn`,
   `0 Open`).
2. **Resolve all 7 critical pre-coding contradictions immediately in specs:**
   * **Gap 97 (#1):** Placed `<a href>` URLs stay 100% clean (never `?meanders=...`);
     human click telemetry uses `data-meanders-id` + a lightweight listener
     (suppressing logged-in staff/admin clicks, Gap 132 (#36)).
   * **Gap 98 (#2):** Java 25 (`bridge`) and PHP 8 (`xenforo/`) standardize on
     UTF-8 byte offsets after `\n` normalization, verified by exact anchor-text
     match and shared cross-language golden vectors (`contracts/xenforo/vectors.json`,
     ADR-0088, Gap 209 (#113)).
   * **Gap 136 (#40):** Resolved by two-speed chunking (`ADR-0092`).
   * **Gap 147 (#51):** Bounded local `pg_wal` spool (`postgres.wal.max_local_gb`)
     plus archive circuit breaker and P1 alert prevent disk-full crashes when
     `{BACKUP_HOST}` is powered off.
   * **Gap 161 (#65):** `RequiresMountsFor={DATA_ROOT}` on `docker.service` plus
     immutable (`chattr +i`) empty mount directory block writes onto the OS boot
     SSD if `{DATA_ROOT}` is unmounted.
   * **Gap 173 (#77):** Mandatory post-restore `bridge <-> add-on` reconciliation
     handshake compares placed-link IDs on Dell and live `{FORUM_ROOT}` before
     resuming link pushes.
   * **Gap 207 (#111):** Resolved by `StrykerJS` / `Infection` budget wiring and
     `tools/hooks/tests/mutate-hooks.sh` (`ADR-0095`).
3. **Cover all 11 hardening domains in Release 1:** Real-world XenForo/BBCode
   traps (Gaps 97–110), forum conversation/content intelligence (111–121),
   technical SEO/GSC/GA4/JSON-LD (122–135), local AI/memory/ML guards (136–146),
   PostgreSQL/OpenSearch/Kafka/Temporal engine hardening (147–160), Dell Linux
   host/storage/power hardening (161–172), disaster recovery/split-brain/3-2-1
   survival (173–181), security/cryptography/networking/agent safety (182–194),
   owner UX/Vacation Mode/Approval Inbox/WCAG 2.2 AA (195–206), build/CI/testing
   gates (207–219), and observability/operations/long-term evolution (220–232).
4. **Preserve all existing non-goals:** Zero paid AI APIs, zero DataForSEO, zero
   auto-publishing (ADR-0006), zero auto-accepting links, zero Python, zero
   public ports, and strict ADR-0019 site privacy.

## Alternatives considered

* **Defer non-critical UX and ops gaps to Release 2:** Rejected by the owner;
  specifying all 136 gaps upfront ensures clean schemas, contracts, and test
  harnesses before coding begins in B0.5/B1.

## Consequences

* All 34 specification parts, affected method records, `docs/traceability/*.md`,
  and Part 19 (`19-gap-traceability.md`) are updated to cover `Gaps 97–232` with
  zero open questions and zero conflicts before code for those requirements is
  written (ADR-0031).
