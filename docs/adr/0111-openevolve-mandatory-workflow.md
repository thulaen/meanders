# ADR-0111: OpenEvolve is the mandatory evolutionary coding workflow

Status: Accepted
Date: 2026-12-07
Decided by: Owner (thulaen), who directed on 2026-12-07 that the open-source
OpenEvolve framework is the mandatory evolutionary coding workflow and that
the earlier in-house workflow is purged from the repository. Drafted by an
agent.
Supersedes: the four retired in-house workflow ADRs of 2026-12-02 to
2026-12-04 (fully); their files are deleted and their decisions are folded into
this ADR.
Amends: [ADR-0023](0023-docker-compose-deployment.md) (narrow Rule 4 host-only
exception), [ADR-0074](0074-single-source-of-truth-for-specification.md),
[ADR-0085](0085-review-receipts-and-ci-backstop.md),
[ADR-0098](0098-ninety-percent-mutation-bar-hundred-percent-all-other-gates.md)

## Context

In plain words: the repository required an in-house evolutionary coding
workflow on every coding task. It worked, but it was bespoke code maintained by
this project alone. The owner decided on 2026-12-07 to use the open-source
OpenEvolve framework instead, because it is a maintained public implementation
of the same idea (MAP-Elites islands, seeded reproducibility, artifact
feedback), it is cited in published research, and it removes in-house
maintenance.

Example: instead of this project owning an evolution harness, the agent runs
the OpenEvolve CLI against a small task file that wraps the Meanders gate
commands, and reads the winning candidate back into the normal review and
commit flow.

Two constraints shape the decision:

* **OpenEvolve is Python.** It requires Python 3.10 or newer and ships on PyPI
  under Apache-2.0. Repository rule 4 bans Python in repository code, scripts,
  containers, pipelines, and runtime services. A narrow host-only exception is
  therefore required, exactly like the existing host-only AWS CLI v2 exception
  of ADR-0107.
* **OpenEvolve calls an LLM.** It sends candidate code to an OpenAI-compatible
  endpoint, and can also drive the Claude Code, GitHub Copilot, and Codex CLIs.
  Repository rule 1 and ADR-0019 forbid sending private forum text or secrets
  anywhere, so the ADR fixes what may enter a prompt.

## Decision

### 1. OpenEvolve is the mandatory workflow, host-only

* OpenEvolve is installed once as a host-only operator tool under
  `/srv/data/meanders/tools/openevolve` in its own Python virtual environment,
  outside the repository, with caches, workspaces, and archives under
  `/srv/data/meanders/openevolve/`. This is a narrow Rule 4 exception for a
  host-side developer tool. Repository code, `tools/`, `pipeline/`,
  `compose/`, `backend/`, `frontend/`, `xenforo/`, Dockerfiles, and every
  runtime service stay 100% Python-free.
* Agents invoke it; the owner never runs it by hand. Every agent (Claude Code,
  Antigravity, and others) runs OpenEvolve directly on the task it is changing.

### 2. Zero skips, two depth modes

Every commit staging a code file (`*.java`, `*.ts`, `*.tsx`, `*.php`, or
`tools/hooks/**/*.sh` excluding `tools/hooks/tests/*`) must run OpenEvolve and
carry `OpenEvolve: <run-id>` backed by a matching evidence record. Skipping is
rejected.

* **Standard mode (`"mode": "standard"`):** for non-algorithmic code (DTOs,
  Spring configuration beans, SQL migrations, dashboard layout, simple CRUD
  controllers, and hook/tooling shell scripts). Evaluates at least 2 to 3
  distinct candidates with a small iteration budget, reads the recorded lessons,
  declares pre-flight expected mutants per edge case, and records the winning
  candidate.
* **Ultra mode (`"mode": "ultra"`):** mandatory for algorithmic,
  ranking, retrieval, embedding, NLP, knowledge-graph, link-graph,
  search-model, content or link method, meta-algorithm, or
  performance-sensitive code, and whenever a staged diff contains
  `// EVOLVE-BLOCK-START` or `EVOLVE-BLOCK-START`. Runs multi-island MAP-Elites
  with clean-room research notes, a latency and memory evaluation stage that
  enforces `resources.cap_gb` (part 34), and a locked holdout
  non-regression check.

The iteration and island counts are settings owned by Part 27. Standard and
Ultra map to those settings; no numeric value is restated here.

### 3. Evidence record and readiness rule R13

A run writes
`${MEANDERS_EVIDENCE_DIR:-/srv/data/meanders/openevolve}/<run-id>/evidence.json`
outside the repository before the commit. The evidence schema keeps every field
the earlier workflow proved (tree hash, tests, mutation counts, reviews,
lessons, pre-flight mutants, candidates, winner) and adds the OpenEvolve run
metadata (mode, iterations, islands, seed, model endpoint identifier, and the
OpenEvolve version). Readiness rule R13 keeps its number and now validates the
`OpenEvolve:` trailer and this record. Clean-room Tier 3 CI mode still
validates the trailer syntactically and recomputes tests, coverage, and mutation
on the checked-out commit.

### 4. Prompt safety and privacy

* Prompts may contain only repository source, synthetic fixtures from
  `contracts/fixtures/synthetic-forum/`, and redacted error text. Real forum
  text, owner site names, credentials, tokens, and encrypted settings never
  enter a prompt (ADR-0019, Part 13).
* The model endpoint identifier is a setting; the default is a local
  OpenAI-compatible endpoint on the Dell so no code leaves the home network.
  Pointing OpenEvolve at an external endpoint is an owner decision recorded in
  settings, and the allowlist egress proxy of Part 4 governs the traffic.
* API keys live in the encrypted settings and are passed by the host wrapper,
  never written to the repository, logs, or evidence files.

### 5. Gates do not move

OpenEvolve only proposes candidates. Every candidate still passes the tiered
gates of Part 15, the 100% test and coverage bar, the mutation bar of ADR-0098,
all mandatory reviews, the diff-bound review receipt of ADR-0085, and the seven
release gates of Part 16. A candidate that fails any gate is never committed,
and no agent commits mid-evolution.

### 6. Purge and rename

The earlier workflow's name, skill directory, hooks, environment variables,
evidence directory, commit trailer, test fixtures, and documentation references
are replaced throughout the repository by the OpenEvolve equivalents. The four
superseded ADRs are deleted and their decisions are folded into this ADR's
Context and Decision sections, so one owner-approved record describes the
current workflow and no stale file describes a retired one.

## Alternatives considered

* **Keep the in-house workflow and add OpenEvolve beside it.** Rejected: two
  mandatory workflows double the cost and contradict the owner's single
  decision.
* **Port OpenEvolve to Java.** Rejected for now: it is a maintained upstream
  project, and a port would recreate the in-house maintenance burden the owner
  wants to remove. A future ADR may revisit this if the Python exception proves
  costly.
* **Run OpenEvolve inside a container in the repo pipeline.** Rejected: it
  would put Python into repository pipelines and images, which rule 4 bans.

## Consequences

* **Easier:** the evolution tooling is maintained upstream and gains upstream
  improvements. Four ADRs and one bespoke skill collapse into one workflow.
* **Harder:** the Dell host must keep a Python 3.10+ virtual environment and
  dependencies under `/srv/data/meanders/tools/openevolve`, and every hook test
  that referenced the old trailer must change in the same commit series.
* **Risk:** the Python exception is narrow and host-only; any attempt to import
  OpenEvolve into repository code, `tools/`, `pipeline/`, containers, or runtime
  services fails the no-Python gate. Prompt privacy is enforced by Part 13 and
  the allowlist egress proxy.
* Parts 15, 17, 20, 23, 24, 29, 33, `AGENTS.md`, `CLAUDE.md`, `CODEX.md`,
  `.claude/skills/`, `tools/hooks/`, and `lefthook.yml` are updated to name
  OpenEvolve. Commits making those changes carry `Owner-Approval: ADR-0111`.
