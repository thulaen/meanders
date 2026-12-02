# ADR-0071: Hardening plan for agent-written code

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "Accept ADR-0071" on 2026-12-02.
Drafted by an agent after the owner asked which weaknesses a project written
by agents must cover.

## Context

Agents write the code, and agents also run the checks that judge it. A review
of the current gates found nine weaknesses (W1 to W9 below). The Tier 3
pipeline, the Java toolchain and the mutation tooling do not exist yet, so
today only Tier 1 and the push hook run.

## Decision

Each weakness gets a control and an order. Each control that touches a hook,
a skill or CI waits for its own specification section and the owner's approval
(ADR-0031).

| ID | Weakness | Control | Step |
|---|---|---|---|
| W1 | Agents can edit hooks, skills and `lefthook.yml` | Build the Tier 3 pipeline under a service identity no agent holds. Protect `tools/hooks/`, `.claude/` and `lefthook.yml` with server-side rules, so a change there needs the owner. | 1 |
| W2 | Review and GanitEvolve trailers are self-reported | Evidence records and rule R13 (ADR-0070), recomputed in Tier 3. | 4 |
| W3 | The adversarial reviewer shares the author's blind spots | Prefer deterministic proof over opinion: mutation, property tests, contract tests, golden snapshots. The reviewer must run attack inputs, not only read the diff. | 3 |
| W4 | Weak tests that pass | PITest in the first vertical slice, incremental in Tier 2, full in Tier 3, at the 100 percent floor (ADR-0049). | 3 |
| W5 | The specification itself can be wrong | The owner reviews requirements in small batches. Each requirement needs one runnable example in its test cases before approval. | 3 |
| W6 | Text heuristics miss paraphrased conflicts | Keep the 5-gram check as a floor. Add a periodic reviewer pass over each part for contradictions, recorded in Aegis. | 5 |
| W7 | Untested assumptions | Run a spike for each: Corretto 25 on the Dell, Dagger rootless sandbox, and the 13 GB cap on a real build. Record each result in an ADR. | 2 |
| W8 | Single points of failure | Run a full restore drill early and weekly (part 14). Keep the encrypted settings backed up on the backup host. | 2 |
| W9 | Missing Tier 1 tools | Install gitleaks first (privacy and secrets), then Vale, markdownlint, lychee and the function-length rule. | 2 |

Order: 1 Tier 3 and path protection, 2 spikes and tools (W7 to W9),
3 first vertical slice with PITest, 4 ADR-0070 evidence check, 5 periodic
contradiction pass. No feature work starts before step 1 is accepted.

## Alternatives considered

* Add more review skills: the same model family reviews its own work, so it
  adds opinion and not proof.
* Wait for Tier 3 until the application exists: leaves W1 open for the whole
  early build, when the hooks matter most.

## Consequences

* The first weeks produce infrastructure and one thin slice, not features.
* Step 1 needs the owner to create the service identity and the server rules.
* Residual risk stays: a wrong specification and a dishonest agent can still
  pass every automatic check, so the owner's review of requirements remains
  the final control.
