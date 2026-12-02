# ADR-0064: LoRA adapter continual learning with model merging and rollback

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 6 (`docs/spec/06-language-and-retrieval.md`) techniques 26 to 28 specify
periodic fine-tuning of local language and reranking models, which currently
implies wholesale model retraining. Full retraining is slow, memory-intensive
under the 13 GB cap (ADR-0034), prone to catastrophic forgetting, and expensive
to roll back. Low-Rank Adaptation (LoRA) adapters with TIES/soup-style merging
provide lightweight continual learning with instant adapter rollback.

## Decision

Replace wholesale retraining in techniques 26 to 28 with **LoRA adapter
continual learning, model merging, and instant rollback** in part 6
(`docs/spec/06-language-and-retrieval.md`) and its traceability matrix
(`docs/traceability/06-language-and-retrieval.md`, `REQ-06-055` and
`REQ-06-056`):

1. **Owning module and lane:** Owned by `retrieval` (no new module). Adapter
   training and merging run exclusively in the **GPU worker** (or optional
   overnight ephemeral worker) lane — never in the core Spring Boot web JVM.
2. **Memory estimate (ADR-0034):** Peak ephemeral worker budget <= 3.5 GB for
   quantized LoRA adapter training/merging (within the 13 GB host cap; zero
   always-on RAM); serving merges or swaps adapters with <= 64 MB incremental
   overhead in the isolated model container.
3. **TIES / soup merging and instant rollback:** Base model weights remain
   immutable and checksummed. Incremental updates train small rank-`r` LoRA
   adapters (`retrieval.lora.rank`, default `16`), merged with prior validated
   adapters via TIES-Merging or linear model-soup averaging to prevent
   catastrophic forgetting. Every adapter version is checksummed and pinned in
   the model registry; rolling back a bad adapter takes < 1 second by switching
   the active adapter pointer back to the previous version.
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `retrieval.lora_continual_learning` (ADR-0028, off by default); once
   shipped, the permanent kill switch lives in dashboard M1.10 (ADR-0028).
   Disabling it reverts serving immediately to the immutable base model.
5. **Evaluation evidence plan:** Every candidate merged adapter must pass the
   golden regression suite and demonstrate statistically significant paired
   bootstrap gain over the incumbent adapter before activation.
6. **Data stored and retention:** Adapter binaries and merge manifests stored
   in the model registry (PostgreSQL metadata + artifact store on `/srv/data`),
   retaining the latest 5 validated adapters per model family (plus 180 days of
   merge audit logs).
7. **Licence check (ADR-0021):** Implemented using `llama.cpp` LoRA tooling
   (MIT) and Apache-2.0 / MIT base models verified from primary sources before
   first use per ADR-0021 (zero Python, per AGENTS.md rule 4).

## Alternatives considered

* **Wholesale full-weight retraining:** High memory/compute cost, catastrophic
  forgetting, and multi-gigabyte rollback artifacts.
* **Python PEFT/HuggingFace training scripts:** Forbidden by AGENTS.md rule 4
  (no Python anywhere).

## Consequences

* Replaces heavy wholesale retraining in techniques 26–28 with compact,
  versioned, instantly reversible LoRA adapters.
* Amends `docs/spec/06-language-and-retrieval.md` and
  `docs/traceability/06-language-and-retrieval.md`.
* Open question: Should the default LoRA adapter rank be `16`
  (`retrieval.lora.rank = 16`) with `TIES` as the default merge strategy
  (proposed: yes, rank `16` + `TIES` merging to balance capacity and anti-
  forgetting; owner to confirm on ADR acceptance)?
